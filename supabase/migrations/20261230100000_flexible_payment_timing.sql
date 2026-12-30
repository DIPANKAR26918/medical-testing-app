-- Flexible payment timing for home-collection bookings.
-- Customers can pay at booking or settle when the report is delivered.
-- The agent may record cash received; online settlement remains customer-owned
-- and is verified through the existing Razorpay checkout + webhook lifecycle.

alter table public.orders
  add column if not exists payment_timing text not null default 'at_booking';

alter table public.orders
  drop constraint if exists orders_payment_timing_check;

alter table public.orders
  add constraint orders_payment_timing_check
  check (payment_timing in ('at_booking', 'at_report_delivery'));

alter table public.orders
  drop constraint if exists orders_payment_provider_check;

alter table public.orders
  add constraint orders_payment_provider_check
  check (payment_provider is null or payment_provider in ('razorpay', 'cash'));

create or replace function private.enforce_payment_before_confirmation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  gateway_enabled boolean := false;
  last_timeline_index integer;
  last_timeline_status text;
begin
  if new.status not in ('confirmed', 'booking_confirmed') then
    return new;
  end if;

  if coalesce(new.price, 0) <= 0 then
    if new.payment_status not in (
      'paid',
      'partially_refunded',
      'refunded'
    ) then
      new.payment_status := 'not_required';
      new.payment_provider := null;
      new.paid_at := null;
    end if;
    return new;
  end if;

  -- Deferred home-collection payment is intentionally not a booking blocker.
  -- Cash or Razorpay can settle the amount when the report reaches the patient.
  if new.payment_timing = 'at_report_delivery' then
    if new.payment_status not in (
      'paid',
      'partially_refunded',
      'refunded'
    ) then
      new.payment_status := 'not_started';
      new.payment_provider := null;
      new.paid_at := null;
    end if;
    return new;
  end if;

  select settings.enabled
  into gateway_enabled
  from private.payment_gateway_settings as settings
  where settings.singleton = true;

  if not coalesce(gateway_enabled, false) then
    if new.payment_status not in (
      'paid',
      'partially_refunded',
      'refunded'
    ) then
      new.payment_status := 'not_required';
      new.payment_provider := null;
      new.paid_at := null;
    end if;
    return new;
  end if;

  if new.payment_status in ('paid', 'not_required') then
    return new;
  end if;

  new.status := 'payment_pending';
  new.payment_status := 'pending';
  new.payment_provider := 'razorpay';
  new.paid_at := null;

  last_timeline_index := array_upper(new.timeline, 1);
  if last_timeline_index is not null then
    last_timeline_status := lower(
      replace(
        replace(
          coalesce(new.timeline[last_timeline_index] ->> 'status', ''),
          '-',
          '_'
        ),
        ' ',
        '_'
      )
    );
  end if;

  if last_timeline_status in ('confirmed', 'booking_confirmed') then
    new.timeline[last_timeline_index] :=
      (new.timeline[last_timeline_index] - 'status' - 'message')
      || jsonb_build_object(
        'status', 'payment_pending',
        'message', 'Complete payment to confirm this booking.'
      );
  else
    new.timeline := array_append(
      coalesce(new.timeline, '{}'::jsonb[]),
      jsonb_build_object(
        'status', 'payment_pending',
        'message', 'Complete payment to confirm this booking.',
        'timestamp', now(),
        'source', 'razorpay'
      )
    );
  end if;

  return new;
end;
$$;

revoke all on function private.enforce_payment_before_confirmation()
  from public, anon, authenticated, service_role;

drop trigger if exists orders_require_payment_before_confirmation
  on public.orders;

create trigger orders_require_payment_before_confirmation
before insert or update of status, price, payment_status
on public.orders
for each row
execute function private.enforce_payment_before_confirmation();

create or replace function public.is_payment_gateway_enabled()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (
      select settings.enabled
      from private.payment_gateway_settings as settings
      where settings.singleton = true
    ),
    false
  );
$$;

revoke all on function public.is_payment_gateway_enabled()
  from public, anon, authenticated;

grant execute on function public.is_payment_gateway_enabled()
  to service_role;

create or replace function public.reserve_razorpay_payment_attempt(
  p_order_id bigint,
  p_user_id uuid,
  p_attempt_id uuid,
  p_receipt text,
  p_amount_paise bigint
)
returns public.payment_attempts
language plpgsql
security definer
set search_path = ''
as $$
declare
  locked_order public.orders;
  reserved_attempt public.payment_attempts;
  gateway_enabled boolean := false;
  booking_payment_due boolean := false;
  report_delivery_payment_due boolean := false;
begin
  if p_order_id is null
     or p_user_id is null
     or p_attempt_id is null
     or nullif(trim(p_receipt), '') is null
     or p_amount_paise is null
     or p_amount_paise <= 0 then
    raise exception 'Valid booking and payment-attempt details are required.'
      using errcode = '22023';
  end if;

  -- Serialize reservation against the agent's cash-settlement RPC, which
  -- locks this same order row before checking active Razorpay attempts.
  select customer_order.*
  into locked_order
  from public.orders as customer_order
  where customer_order.id = p_order_id
    and customer_order.user_id = p_user_id
  for update;

  if locked_order.id is null then
    raise exception 'The booking is unavailable.'
      using errcode = 'P0002';
  end if;

  if coalesce(locked_order.price, 0) <= 0
     or round(locked_order.price * 100)::bigint <> p_amount_paise then
    raise exception 'The payment amount does not match the booking total.'
      using errcode = '22023';
  end if;

  if locked_order.payment_status in (
    'paid',
    'partially_refunded',
    'refunded'
  ) then
    raise exception 'This booking has already been settled.'
      using errcode = 'P0001';
  end if;

  select settings.enabled
  into gateway_enabled
  from private.payment_gateway_settings as settings
  where settings.singleton = true;

  if not coalesce(gateway_enabled, false) then
    raise exception 'Online payments are temporarily unavailable.'
      using errcode = '55000';
  end if;

  booking_payment_due :=
    locked_order.status = 'payment_pending'
    and locked_order.payment_status in ('pending', 'failed');

  report_delivery_payment_due :=
    locked_order.payment_timing = 'at_report_delivery'
    and locked_order.fulfillment_mode = 'home_collection'
    and locked_order.status in ('report_out_for_delivery', 'report_delivered')
    and locked_order.payment_status in ('not_started', 'failed');

  if not booking_payment_due and not report_delivery_payment_due then
    raise exception 'This booking is not awaiting payment.'
      using errcode = 'P0001';
  end if;

  if exists (
    select 1
    from public.payment_attempts as attempt
    where attempt.order_id = locked_order.id
      and attempt.status in ('creating', 'created', 'authorized', 'captured')
  ) then
    raise exception 'A payment attempt is already active for this booking.'
      using errcode = '23505';
  end if;

  insert into public.payment_attempts (
    id,
    order_id,
    user_id,
    receipt,
    amount_paise,
    currency,
    status
  )
  values (
    p_attempt_id,
    locked_order.id,
    locked_order.user_id,
    trim(p_receipt),
    p_amount_paise,
    'INR',
    'creating'
  )
  returning * into reserved_attempt;

  return reserved_attempt;
end;
$$;

revoke all on function public.reserve_razorpay_payment_attempt(
  bigint, uuid, uuid, text, bigint
) from public, anon, authenticated;

grant execute on function public.reserve_razorpay_payment_attempt(
  bigint, uuid, uuid, text, bigint
) to service_role;

comment on function public.reserve_razorpay_payment_attempt(
  bigint, uuid, uuid, text, bigint
) is
  'Atomically reserves a Razorpay attempt under the order lock, preventing races with report-delivery cash settlement.';

create or replace function public.create_direct_test_booking_with_payment_timing(
  p_test_ids uuid[],
  p_collection_address_id uuid,
  p_slot_start_at timestamp with time zone,
  p_slot_end_at timestamp with time zone,
  p_payment_timing text
)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  acting_user_id uuid := (select auth.uid());
  created_order public.orders;
  last_timeline_index integer;
begin
  if acting_user_id is null then
    raise exception 'Authentication is required to create a booking.'
      using errcode = '42501';
  end if;

  if coalesce(p_payment_timing, '') not in ('at_booking', 'at_report_delivery') then
    raise exception 'Choose a valid payment timing.'
      using errcode = '22023';
  end if;

  select public.create_direct_test_booking(
    p_test_ids,
    p_collection_address_id,
    p_slot_start_at,
    p_slot_end_at
  )
  into created_order;

  if created_order.id is null then
    raise exception 'The booking could not be created.'
      using errcode = 'P0001';
  end if;

  if created_order.user_id is distinct from acting_user_id then
    raise exception 'You cannot create a booking for another patient.'
      using errcode = '42501';
  end if;

  if p_payment_timing = 'at_report_delivery'
     and created_order.fulfillment_mode <> 'home_collection' then
    raise exception 'Pay-at-report-delivery is available only for home collection.'
      using errcode = '22023';
  end if;

  if p_payment_timing = 'at_report_delivery' then
    last_timeline_index := array_upper(created_order.timeline, 1);
    if last_timeline_index is not null then
      created_order.timeline[last_timeline_index] :=
        (created_order.timeline[last_timeline_index] - 'status' - 'message')
        || jsonb_build_object(
          'status', 'confirmed',
          'message', 'Booking confirmed. Payment is due when the report is delivered.'
        );
    end if;
  end if;

  update public.orders as customer_order
  set
    payment_timing = p_payment_timing,
    timeline = created_order.timeline,
    status = case
      when p_payment_timing = 'at_report_delivery' then 'confirmed'
      else customer_order.status
    end,
    payment_status = case
      when p_payment_timing = 'at_report_delivery' then 'not_started'
      else customer_order.payment_status
    end,
    payment_provider = case
      when p_payment_timing = 'at_report_delivery' then null
      else customer_order.payment_provider
    end,
    paid_at = case
      when p_payment_timing = 'at_report_delivery' then null
      else customer_order.paid_at
    end,
    updated_at = now()
  where customer_order.id = created_order.id
  returning customer_order.* into created_order;

  return created_order;
end;
$$;

revoke all on function public.create_direct_test_booking_with_payment_timing(
  uuid[], uuid, timestamp with time zone, timestamp with time zone, text
) from public, anon;

grant execute on function public.create_direct_test_booking_with_payment_timing(
  uuid[], uuid, timestamp with time zone, timestamp with time zone, text
) to authenticated;

create or replace function public.confirm_prescription_booking_with_payment_timing(
  p_order_id bigint,
  p_selected_test_ids uuid[],
  p_slot_start_at timestamp with time zone,
  p_slot_end_at timestamp with time zone,
  p_payment_timing text
)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  acting_user_id uuid := (select auth.uid());
  confirmed_order public.orders;
  last_timeline_index integer;
begin
  if acting_user_id is null then
    raise exception 'Authentication is required to confirm a booking.'
      using errcode = '42501';
  end if;

  if coalesce(p_payment_timing, '') not in ('at_booking', 'at_report_delivery') then
    raise exception 'Choose a valid payment timing.'
      using errcode = '22023';
  end if;

  select public.confirm_prescription_booking(
    p_order_id,
    p_selected_test_ids,
    p_slot_start_at,
    p_slot_end_at
  )
  into confirmed_order;

  if confirmed_order.id is null then
    raise exception 'The booking could not be confirmed.'
      using errcode = 'P0001';
  end if;

  if confirmed_order.user_id is distinct from acting_user_id then
    raise exception 'You cannot confirm another patient''s booking.'
      using errcode = '42501';
  end if;

  if p_payment_timing = 'at_report_delivery'
     and confirmed_order.fulfillment_mode <> 'home_collection' then
    raise exception 'Pay-at-report-delivery is available only for home collection.'
      using errcode = '22023';
  end if;

  if p_payment_timing = 'at_report_delivery' then
    last_timeline_index := array_upper(confirmed_order.timeline, 1);
    if last_timeline_index is not null then
      confirmed_order.timeline[last_timeline_index] :=
        (confirmed_order.timeline[last_timeline_index] - 'status' - 'message')
        || jsonb_build_object(
          'status', 'confirmed',
          'message', 'Booking confirmed. Payment is due when the report is delivered.'
        );
    end if;
  end if;

  update public.orders as customer_order
  set
    payment_timing = p_payment_timing,
    timeline = confirmed_order.timeline,
    status = case
      when p_payment_timing = 'at_report_delivery' then 'confirmed'
      else customer_order.status
    end,
    payment_status = case
      when p_payment_timing = 'at_report_delivery' then 'not_started'
      else customer_order.payment_status
    end,
    payment_provider = case
      when p_payment_timing = 'at_report_delivery' then null
      else customer_order.payment_provider
    end,
    paid_at = case
      when p_payment_timing = 'at_report_delivery' then null
      else customer_order.paid_at
    end,
    updated_at = now()
  where customer_order.id = confirmed_order.id
  returning customer_order.* into confirmed_order;

  return confirmed_order;
end;
$$;

revoke all on function public.confirm_prescription_booking_with_payment_timing(
  bigint, uuid[], timestamp with time zone, timestamp with time zone, text
) from public, anon;

grant execute on function public.confirm_prescription_booking_with_payment_timing(
  bigint, uuid[], timestamp with time zone, timestamp with time zone, text
) to authenticated;

create or replace function public.finalize_razorpay_payment(
  p_provider_order_id text,
  p_provider_payment_id text,
  p_amount_paise bigint,
  p_currency text,
  p_verification_source text
)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  payment_attempt public.payment_attempts;
  paid_order public.orders;
  confirmation_message text;
  resulting_status text;
begin
  if nullif(trim(p_provider_order_id), '') is null
     or nullif(trim(p_provider_payment_id), '') is null then
    raise exception 'A valid Razorpay order and payment are required.'
      using errcode = '22023';
  end if;

  if p_amount_paise is null
     or p_amount_paise <= 0
     or upper(trim(coalesce(p_currency, ''))) <> 'INR' then
    raise exception 'The payment amount or currency is invalid.'
      using errcode = '22023';
  end if;

  if p_verification_source not in ('checkout_signature', 'webhook') then
    raise exception 'The payment verification source is invalid.'
      using errcode = '22023';
  end if;

  select attempt.*
  into payment_attempt
  from public.payment_attempts as attempt
  where attempt.provider_order_id = trim(p_provider_order_id)
  for update;

  if payment_attempt.id is null then
    raise exception 'The Razorpay order is not registered.'
      using errcode = 'P0002';
  end if;

  if payment_attempt.amount_paise <> p_amount_paise
     or payment_attempt.currency <> upper(trim(p_currency)) then
    raise exception 'The captured payment does not match the booking total.'
      using errcode = '22023';
  end if;

  if payment_attempt.provider_payment_id is not null
     and payment_attempt.provider_payment_id <> trim(p_provider_payment_id) then
    raise exception 'This Razorpay order is linked to another payment.'
      using errcode = '23505';
  end if;

  select customer_order.*
  into paid_order
  from public.orders as customer_order
  where customer_order.id = payment_attempt.order_id
    and customer_order.user_id = payment_attempt.user_id
  for update;

  if paid_order.id is null then
    raise exception 'The booking for this payment is unavailable.'
      using errcode = 'P0002';
  end if;

  if paid_order.payment_status = 'paid'
     and paid_order.payment_provider = 'razorpay'
     and payment_attempt.status = 'captured' then
    return paid_order;
  end if;

  if paid_order.payment_status = 'paid'
     and paid_order.payment_provider = 'cash' then
    raise exception 'This booking has already been settled in cash.'
      using errcode = 'P0001';
  end if;

  if not (
    (
      paid_order.status = 'payment_pending'
      and paid_order.payment_status in ('pending', 'failed')
    )
    or (
      paid_order.payment_timing = 'at_report_delivery'
      and paid_order.fulfillment_mode = 'home_collection'
      and paid_order.status in ('report_out_for_delivery', 'report_delivered')
      and paid_order.payment_status in ('not_started', 'failed')
    )
  ) then
    raise exception 'This booking is not awaiting payment.'
      using errcode = 'P0001';
  end if;

  update public.payment_attempts
  set
    provider_payment_id = trim(p_provider_payment_id),
    status = 'captured',
    verification_source = p_verification_source,
    signature_verified_at = case
      when p_verification_source = 'checkout_signature' then now()
      else signature_verified_at
    end,
    failure_code = null,
    failure_description = null,
    captured_at = coalesce(captured_at, now()),
    updated_at = now()
  where id = payment_attempt.id;

  resulting_status := case
    when paid_order.status = 'payment_pending' then 'confirmed'
    else paid_order.status
  end;

  confirmation_message := case
    when paid_order.status = 'payment_pending'
      and paid_order.fulfillment_mode = 'lab_visit'
      then 'Payment received. Your lab appointment is confirmed.'
    when paid_order.status = 'payment_pending'
      then 'Payment received. Your home collection booking is confirmed.'
    else 'Online payment received for your report delivery.'
  end;

  update public.orders as customer_order
  set
    status = resulting_status,
    payment_status = 'paid',
    payment_provider = 'razorpay',
    paid_at = coalesce(customer_order.paid_at, now()),
    updated_at = now(),
    timeline = array_append(
      coalesce(customer_order.timeline, '{}'::jsonb[]),
      jsonb_build_object(
        'status', resulting_status,
        'event', 'payment_received',
        'message', confirmation_message,
        'timestamp', now(),
        'source', 'razorpay',
        'payment_id', trim(p_provider_payment_id)
      )
    )
  where customer_order.id = paid_order.id
  returning customer_order.* into paid_order;

  return paid_order;
end;
$$;

revoke all on function public.finalize_razorpay_payment(
  text, text, bigint, text, text
) from public, anon, authenticated;

grant execute on function public.finalize_razorpay_payment(
  text, text, bigint, text, text
) to service_role;

create or replace function public.collect_order_cash_payment(
  p_order_id bigint
)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  acting_agent_id uuid := (select auth.uid());
  active_order public.orders;
begin
  if acting_agent_id is null or not (select private.is_verified_agent()) then
    raise exception 'Verified agent access is required.'
      using errcode = '42501';
  end if;

  select customer_order.*
  into active_order
  from public.orders as customer_order
  where customer_order.id = p_order_id
    and customer_order.agent_id = acting_agent_id
  for update;

  if active_order.id is null then
    raise exception 'This case is not assigned to you.'
      using errcode = '42501';
  end if;

  if active_order.payment_timing <> 'at_report_delivery'
     or active_order.fulfillment_mode <> 'home_collection'
     or coalesce(active_order.price, 0) <= 0 then
    raise exception 'Cash collection is not available for this booking.'
      using errcode = 'P0001';
  end if;

  if active_order.payment_status = 'paid' then
    if active_order.payment_provider = 'cash' then
      return active_order;
    end if;
    raise exception 'This booking has already been paid online.'
      using errcode = 'P0001';
  end if;

  if active_order.payment_status not in ('not_started', 'failed') then
    raise exception 'This booking cannot be settled in cash in its current payment state.'
      using errcode = 'P0001';
  end if;

  if active_order.status <> 'report_delivered' then
    raise exception 'Cash can be recorded only after the report has been marked as delivered.'
      using errcode = 'P0001';
  end if;

  -- Do not settle in cash while a Razorpay checkout may still be completed.
  if exists (
    select 1
    from public.payment_attempts as attempt
    where attempt.order_id = active_order.id
      and attempt.status in ('creating', 'created', 'authorized', 'captured')
  ) then
    raise exception 'An online payment is already in progress. Refresh the case before collecting cash.'
      using errcode = 'P0001';
  end if;

  update public.orders as customer_order
  set
    payment_status = 'paid',
    payment_provider = 'cash',
    paid_at = coalesce(customer_order.paid_at, now()),
    updated_at = now(),
    timeline = array_append(
      coalesce(customer_order.timeline, '{}'::jsonb[]),
      jsonb_build_object(
        'status', customer_order.status,
        'event', 'payment_received',
        'message', 'Cash payment received by the delivery agent.',
        'timestamp', now(),
        'source', 'cash',
        'amount', customer_order.price
      )
    )
  where customer_order.id = active_order.id
  returning customer_order.* into active_order;

  return active_order;
end;
$$;

revoke all on function public.collect_order_cash_payment(bigint)
  from public, anon;

grant execute on function public.collect_order_cash_payment(bigint)
  to authenticated;

comment on column public.orders.payment_timing is
  'Customer-selected settlement timing: at booking or when the home-collection report is delivered.';
comment on function public.collect_order_cash_payment(bigint) is
  'Allows the assigned verified agent to record cash after report delivery and only when no Razorpay attempt is active.';
