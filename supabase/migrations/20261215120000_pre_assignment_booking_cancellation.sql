-- Customer cancellation is permitted only while an order is still unassigned.
-- Captured Razorpay payments are refunded through the same provider payment
-- method; late captures are detected and refunded without reopening the booking.

alter table public.orders
  add column if not exists cancellation_refund_status text not null default 'not_requested',
  add column if not exists cancellation_refund_amount_paise bigint,
  add column if not exists cancellation_refund_error text;

alter table public.payment_attempts
  add column if not exists cancellation_refund_idempotency_key text,
  add column if not exists cancellation_refund_amount_paise bigint,
  add column if not exists cancellation_refund_id text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'orders_cancellation_refund_status_check'
      and conrelid = 'public.orders'::regclass
  ) then
    alter table public.orders
      add constraint orders_cancellation_refund_status_check
      check (
        cancellation_refund_status in (
          'not_requested',
          'awaiting_payment_capture',
          'pending',
          'processed',
          'failed'
        )
      );
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'orders_cancellation_refund_amount_check'
      and conrelid = 'public.orders'::regclass
  ) then
    alter table public.orders
      add constraint orders_cancellation_refund_amount_check
      check (
        cancellation_refund_amount_paise is null
        or cancellation_refund_amount_paise >= 0
      );
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname = 'payment_attempts_cancellation_refund_amount_check'
      and conrelid = 'public.payment_attempts'::regclass
  ) then
    alter table public.payment_attempts
      add constraint payment_attempts_cancellation_refund_amount_check
      check (
        cancellation_refund_amount_paise is null
        or cancellation_refund_amount_paise >= 0
      );
  end if;
end;
$$;

create unique index if not exists payment_attempts_cancellation_refund_key_uidx
on public.payment_attempts (cancellation_refund_idempotency_key)
where cancellation_refund_idempotency_key is not null;

create unique index if not exists payment_attempts_cancellation_refund_id_uidx
on public.payment_attempts (cancellation_refund_id)
where cancellation_refund_id is not null;

-- A cancelled booking is terminal. This also closes the assignment/cancellation
-- race: whichever transaction locks and commits first wins.
create or replace function private.guard_cancelled_booking_assignment()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if old.status in ('cancelled', 'canceled')
     and (
       new.status not in ('cancelled', 'canceled')
       or new.agent_id is not null
     ) then
    raise exception 'cancelled_booking_is_terminal'
      using errcode = 'P0001';
  end if;

  if new.status in ('cancelled', 'canceled')
     and new.agent_id is not null then
    raise exception 'an_assigned_booking_cannot_be_cancelled'
      using errcode = 'P0001';
  end if;

  return new;
end;
$$;

revoke all on function private.guard_cancelled_booking_assignment()
  from public, anon, authenticated, service_role;

drop trigger if exists orders_guard_cancelled_booking_assignment
  on public.orders;
create trigger orders_guard_cancelled_booking_assignment
before update of status, agent_id on public.orders
for each row
execute function private.guard_cancelled_booking_assignment();

-- Keep the customer-facing refund state in sync with signed Razorpay refund
-- webhooks. This function only touches refunds tied to a cancellation key.
create or replace function private.sync_cancellation_refund_status()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  target_attempt_id uuid;
  target_order_id bigint;
  target_amount bigint;
  original_amount bigint;
  processed_amount bigint;
  has_failed_refund boolean;
begin
  target_attempt_id := new.payment_attempt_id;

  select
    attempt.order_id,
    attempt.cancellation_refund_amount_paise,
    attempt.amount_paise
  into
    target_order_id,
    target_amount,
    original_amount
  from public.payment_attempts as attempt
  where attempt.id = target_attempt_id;

  if target_order_id is null then
    return new;
  end if;

  select
    coalesce(sum(refund.amount_paise) filter (
      where refund.status = 'processed'
    ), 0),
    coalesce(bool_or(refund.status = 'failed'), false)
  into processed_amount, has_failed_refund
  from public.payment_refunds as refund
  where refund.payment_attempt_id = target_attempt_id;

  update public.orders as customer_order
  set
    cancellation_refund_status = case
      when processed_amount >= original_amount then 'processed'
      when has_failed_refund then 'failed'
      else 'pending'
    end,
    cancellation_refund_error = case
      when processed_amount >= original_amount then null
      else customer_order.cancellation_refund_error
    end,
    cancellation_refund_amount_paise = coalesce(
      customer_order.cancellation_refund_amount_paise,
      target_amount,
      original_amount
    ),
    updated_at = now()
  where customer_order.id = target_order_id
    and customer_order.status in ('cancelled', 'canceled')
    and customer_order.cancellation_refund_status in (
      'awaiting_payment_capture',
      'pending',
      'failed'
    );

  return new;
end;
$$;

revoke all on function private.sync_cancellation_refund_status()
  from public, anon, authenticated, service_role;

drop trigger if exists payment_refunds_sync_cancellation_status
  on public.payment_refunds;
create trigger payment_refunds_sync_cancellation_status
after insert or update of status on public.payment_refunds
for each row
execute function private.sync_cancellation_refund_status();

-- Called only by the authenticated cancel-booking Edge Function. The payment
-- attempt row is locked before the order row, matching the payment finalizer's
-- lock order and preventing payment/cancellation deadlocks.
create or replace function public.cancel_booking_before_agent_assignment(
  p_order_id bigint,
  p_user_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  current_order public.orders;
  payment_attempt public.payment_attempts;
  refunded_amount bigint := 0;
  refundable_amount bigint := 0;
  refund_state text := 'not_requested';
  allowed_statuses constant text[] := array[
    'uploaded',
    'processing',
    'under_review',
    'awaiting_user_approval',
    'booking_requested',
    'booking_confirmed',
    'confirmed',
    'payment_pending'
  ];
begin
  if p_order_id is null or p_order_id <= 0 or p_user_id is null then
    raise exception 'invalid_cancellation_request'
      using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.orders as customer_order
    where customer_order.id = p_order_id
      and customer_order.user_id = p_user_id
  ) then
    raise exception 'booking_not_found'
      using errcode = 'P0002';
  end if;

  select attempt.*
  into payment_attempt
  from public.payment_attempts as attempt
  where attempt.order_id = p_order_id
    and attempt.user_id = p_user_id
  order by attempt.created_at desc
  limit 1
  for update;

  select customer_order.*
  into current_order
  from public.orders as customer_order
  where customer_order.id = p_order_id
    and customer_order.user_id = p_user_id
  for update;

  if current_order.id is null then
    raise exception 'booking_not_found'
      using errcode = 'P0002';
  end if;

  -- A retry after a network interruption must return the same cancellation and
  -- the same refund idempotency key rather than creating another refund.
  if current_order.status in ('cancelled', 'canceled') then
    return jsonb_build_object(
      'order', to_jsonb(current_order),
      'refund', case
        when payment_attempt.id is not null
         and payment_attempt.cancellation_refund_idempotency_key is not null
         and payment_attempt.cancellation_refund_amount_paise > 0
         and payment_attempt.provider_payment_id is not null
        then jsonb_build_object(
          'attempt_id', payment_attempt.id,
          'payment_id', payment_attempt.provider_payment_id,
          'amount_paise', payment_attempt.cancellation_refund_amount_paise,
          'idempotency_key', payment_attempt.cancellation_refund_idempotency_key
        )
        else null
      end
    );
  end if;

  if current_order.agent_id is not null then
    raise exception 'booking_already_assigned'
      using errcode = 'P0001';
  end if;

  if not (current_order.status = any(allowed_statuses)) then
    raise exception 'booking_not_cancellable'
      using errcode = 'P0001';
  end if;

  if current_order.payment_status in ('paid', 'partially_refunded') then
    if payment_attempt.id is null
       or payment_attempt.provider_payment_id is null
       or payment_attempt.status not in (
         'captured',
         'partially_refunded',
         'refunded'
       ) then
      raise exception 'captured_payment_attempt_missing'
        using errcode = 'P0001';
    end if;

    select coalesce(sum(refund.amount_paise), 0)
    into refunded_amount
    from public.payment_refunds as refund
    where refund.payment_attempt_id = payment_attempt.id
      and refund.status = 'processed';

    refundable_amount := greatest(
      payment_attempt.amount_paise - refunded_amount,
      0
    );

    if refundable_amount > 0 then
      update public.payment_attempts
      set
        cancellation_refund_idempotency_key = coalesce(
          cancellation_refund_idempotency_key,
          gen_random_uuid()::text
        ),
        cancellation_refund_amount_paise = refundable_amount,
        updated_at = now()
      where id = payment_attempt.id
      returning * into payment_attempt;

      refund_state := 'pending';
    else
      refund_state := 'processed';
    end if;
  elsif current_order.payment_status = 'refunded' then
    refund_state := 'processed';
  elsif payment_attempt.id is not null
    and payment_attempt.status = 'authorized'
    and payment_attempt.provider_payment_id is not null then
    -- Authorization may still settle after the customer cancels. The payment
    -- finalizer below will create a refund request if capture later succeeds.
    refund_state := 'awaiting_payment_capture';
  elsif payment_attempt.id is not null
    and payment_attempt.status in ('creating', 'created') then
    update public.payment_attempts
    set
      status = 'failed',
      failure_code = 'booking_cancelled',
      failure_description = 'The customer cancelled the booking.',
      updated_at = now()
    where id = payment_attempt.id;
  end if;

  update public.orders as customer_order
  set
    status = 'cancelled',
    cancellation_refund_status = refund_state,
    cancellation_refund_amount_paise = case
      when refund_state in ('pending', 'processed') then refundable_amount
      else null
    end,
    cancellation_refund_error = null,
    updated_at = now(),
    timeline = array_append(
      coalesce(customer_order.timeline, '{}'::jsonb[]),
      jsonb_build_object(
        'status', 'cancelled',
        'message', case
          when refund_state = 'pending'
            then 'You cancelled this booking. Your payment refund is being arranged.'
          when refund_state = 'awaiting_payment_capture'
            then 'You cancelled this booking. Any payment captured afterwards will be refunded automatically.'
          else 'You cancelled this booking before an agent was assigned.'
        end,
        'timestamp', now(),
        'source', 'customer'
      )
    )
  where customer_order.id = p_order_id
  returning customer_order.* into current_order;

  return jsonb_build_object(
    'order', to_jsonb(current_order),
    'refund', case
      when payment_attempt.id is not null
       and payment_attempt.cancellation_refund_idempotency_key is not null
       and payment_attempt.cancellation_refund_amount_paise > 0
       and payment_attempt.provider_payment_id is not null
      then jsonb_build_object(
        'attempt_id', payment_attempt.id,
        'payment_id', payment_attempt.provider_payment_id,
        'amount_paise', payment_attempt.cancellation_refund_amount_paise,
        'idempotency_key', payment_attempt.cancellation_refund_idempotency_key
      )
      else null
    end
  );
end;
$$;

revoke all on function public.cancel_booking_before_agent_assignment(bigint, uuid)
  from public, anon, authenticated;
grant execute on function public.cancel_booking_before_agent_assignment(bigint, uuid)
  to service_role;

-- A payment can be captured in the payment provider after the customer has
-- cancelled the still-unassigned booking. Record the real capture without
-- reopening the booking, then let the authenticated Edge Function request the
-- refund using a stable idempotency key.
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
  refunded_amount bigint := 0;
  refundable_amount bigint := 0;
  resulting_payment_status text;
  resulting_refund_status text;
  confirmation_message text;
begin
  if nullif(trim(p_provider_order_id), '') is null
     or nullif(trim(p_provider_payment_id), '') is null then
    raise exception 'A valid Razorpay order and payment are required.'
      using errcode = '22023';
  end if;

  if p_amount_paise <= 0 or upper(trim(p_currency)) <> 'INR' then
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

  if paid_order.status in ('cancelled', 'canceled') then
    select coalesce(sum(refund.amount_paise), 0)
    into refunded_amount
    from public.payment_refunds as refund
    where refund.payment_attempt_id = payment_attempt.id
      and refund.status = 'processed';

    refundable_amount := greatest(
      payment_attempt.amount_paise - refunded_amount,
      0
    );

    if refundable_amount > 0 then
      update public.payment_attempts
      set
        provider_payment_id = trim(p_provider_payment_id),
        status = case
          when refunded_amount >= payment_attempt.amount_paise then 'refunded'
          when refunded_amount > 0 then 'partially_refunded'
          else 'captured'
        end,
        verification_source = p_verification_source,
        signature_verified_at = case
          when p_verification_source = 'checkout_signature' then now()
          else signature_verified_at
        end,
        failure_code = null,
        failure_description = null,
        captured_at = coalesce(captured_at, now()),
        cancellation_refund_idempotency_key = coalesce(
          cancellation_refund_idempotency_key,
          gen_random_uuid()::text
        ),
        cancellation_refund_amount_paise = refundable_amount,
        updated_at = now()
      where id = payment_attempt.id;
      resulting_refund_status := 'pending';
    else
      update public.payment_attempts
      set
        provider_payment_id = trim(p_provider_payment_id),
        status = case
          when refunded_amount >= payment_attempt.amount_paise then 'refunded'
          else 'partially_refunded'
        end,
        verification_source = p_verification_source,
        signature_verified_at = case
          when p_verification_source = 'checkout_signature' then now()
          else signature_verified_at
        end,
        captured_at = coalesce(captured_at, now()),
        updated_at = now()
      where id = payment_attempt.id;
      resulting_refund_status := 'processed';
    end if;

    resulting_payment_status := case
      when refunded_amount >= payment_attempt.amount_paise then 'refunded'
      when refunded_amount > 0 then 'partially_refunded'
      else 'paid'
    end;

    update public.orders as customer_order
    set
      payment_status = resulting_payment_status,
      payment_provider = 'razorpay',
      paid_at = coalesce(customer_order.paid_at, now()),
      cancellation_refund_status = resulting_refund_status,
      cancellation_refund_amount_paise = refundable_amount,
      cancellation_refund_error = null,
      updated_at = now(),
      timeline = array_append(
        coalesce(customer_order.timeline, '{}'::jsonb[]),
        jsonb_build_object(
          'status', 'cancelled',
          'message', 'Payment was captured after cancellation. The captured amount is being refunded.',
          'timestamp', now(),
          'source', 'razorpay',
          'payment_id', trim(p_provider_payment_id)
        )
      )
    where customer_order.id = paid_order.id
    returning customer_order.* into paid_order;

    return paid_order;
  end if;

  if paid_order.payment_status in (
       'paid',
       'partially_refunded',
       'refunded'
     )
     and payment_attempt.status in (
       'captured',
       'partially_refunded',
       'refunded'
     ) then
    return paid_order;
  end if;

  if paid_order.status <> 'payment_pending'
     or paid_order.payment_status not in ('pending', 'failed') then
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

  confirmation_message := case
    when paid_order.fulfillment_mode = 'lab_visit'
      then 'Payment received. Your lab appointment is confirmed.'
    else 'Payment received. Your home collection booking is confirmed.'
  end;

  update public.orders as customer_order
  set
    status = 'confirmed',
    payment_status = 'paid',
    payment_provider = 'razorpay',
    paid_at = coalesce(customer_order.paid_at, now()),
    updated_at = now(),
    timeline = array_append(
      coalesce(customer_order.timeline, '{}'::jsonb[]),
      jsonb_build_object(
        'status', 'confirmed',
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

revoke all on function public.finalize_razorpay_payment(text, text, bigint, text, text)
  from public, anon, authenticated;
grant execute on function public.finalize_razorpay_payment(text, text, bigint, text, text)
  to service_role;



-- Refund webhooks can also arrive for a late authorization that Razorpay
-- automatically reverses without ever capturing the payment. In that case,
-- keep the booking's financial state pending until the provider confirms the
-- reversal instead of incorrectly marking an authorized payment as paid.
create or replace function public.record_razorpay_refund(
  p_provider_refund_id text,
  p_provider_payment_id text,
  p_amount_paise bigint,
  p_currency text,
  p_status text
)
returns public.orders
language plpgsql
security definer
set search_path = ''
as $$
declare
  payment_attempt public.payment_attempts;
  refunded_order public.orders;
  refunded_total bigint;
  resulting_payment_status text;
begin
  if nullif(trim(p_provider_refund_id), '') is null
     or nullif(trim(p_provider_payment_id), '') is null
     or p_amount_paise <= 0
     or upper(trim(p_currency)) <> 'INR'
     or p_status not in ('pending', 'processed', 'failed') then
    raise exception 'The refund payload is invalid.'
      using errcode = '22023';
  end if;

  select attempt.*
  into payment_attempt
  from public.payment_attempts as attempt
  where attempt.provider_payment_id = trim(p_provider_payment_id)
  for update;

  if payment_attempt.id is null then
    raise exception 'The payment for this refund is unavailable.'
      using errcode = 'P0002';
  end if;

  select customer_order.*
  into refunded_order
  from public.orders as customer_order
  where customer_order.id = payment_attempt.order_id
    and customer_order.user_id = payment_attempt.user_id
  for update;

  if refunded_order.id is null then
    raise exception 'The booking for this refund is unavailable.'
      using errcode = 'P0002';
  end if;

  insert into public.payment_refunds (
    payment_attempt_id,
    order_id,
    user_id,
    provider_refund_id,
    provider_payment_id,
    amount_paise,
    currency,
    status,
    processed_at,
    updated_at
  )
  values (
    payment_attempt.id,
    payment_attempt.order_id,
    payment_attempt.user_id,
    trim(p_provider_refund_id),
    trim(p_provider_payment_id),
    p_amount_paise,
    'INR',
    p_status,
    case when p_status = 'processed' then now() else null end,
    now()
  )
  on conflict (provider_refund_id) do update
  set
    status = excluded.status,
    processed_at = case
      when excluded.status = 'processed'
        then coalesce(public.payment_refunds.processed_at, now())
      else public.payment_refunds.processed_at
    end,
    updated_at = now();

  select coalesce(sum(refund.amount_paise), 0)
  into refunded_total
  from public.payment_refunds as refund
  where refund.payment_attempt_id = payment_attempt.id
    and refund.status = 'processed';

  resulting_payment_status := case
    when refunded_total >= payment_attempt.amount_paise then 'refunded'
    when refunded_total > 0 then 'partially_refunded'
    when payment_attempt.status in (
      'captured',
      'partially_refunded',
      'refunded'
    ) then 'paid'
    else refunded_order.payment_status
  end;

  update public.payment_attempts
  set
    status = case
      when resulting_payment_status = 'refunded' then 'refunded'
      when resulting_payment_status = 'partially_refunded'
        then 'partially_refunded'
      else status
    end,
    updated_at = now()
  where id = payment_attempt.id;

  update public.orders as customer_order
  set
    payment_status = resulting_payment_status,
    updated_at = now(),
    timeline = array_append(
      coalesce(customer_order.timeline, '{}'::jsonb[]),
      jsonb_build_object(
        'status', resulting_payment_status,
        'message', case
          when resulting_payment_status = 'refunded'
            then 'Your payment has been refunded.'
          when resulting_payment_status = 'partially_refunded'
            then 'A partial refund has been processed.'
          else 'Your refund is being processed.'
        end,
        'timestamp', now(),
        'source', 'razorpay',
        'refund_id', trim(p_provider_refund_id)
      )
    )
  where customer_order.id = payment_attempt.order_id
    and customer_order.payment_status is distinct from resulting_payment_status
  returning customer_order.* into refunded_order;

  if refunded_order.id is null then
    select customer_order.*
    into refunded_order
    from public.orders as customer_order
    where customer_order.id = payment_attempt.order_id;
  end if;

  return refunded_order;
end;
$$;

revoke all on function public.record_razorpay_refund(text, text, bigint, text, text)
  from public, anon, authenticated;
grant execute on function public.record_razorpay_refund(text, text, bigint, text, text)
  to service_role;

comment on column public.orders.cancellation_refund_status is
  'Server-managed status of the refund associated with a customer cancellation.';
comment on column public.payment_attempts.cancellation_refund_idempotency_key is
  'Stable Razorpay refund idempotency key for an unassigned customer-cancelled booking.';
