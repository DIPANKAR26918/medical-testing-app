-- Fix PL/pgSQL composite row unpacking in payment-timing booking wrapper RPCs.
-- Calling `SELECT public.func(...) INTO record_var` passes the composite row as
-- a single column, which PostgreSQL attempts to cast to `orders.id` (bigint).
-- Selecting from the function in the FROM clause expands its columns into the
-- `public.orders` record variable.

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

  select booking.*
  into created_order
  from public.create_direct_test_booking(
    p_test_ids,
    p_collection_address_id,
    p_slot_start_at,
    p_slot_end_at
  ) as booking;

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

  select booking.*
  into confirmed_order
  from public.confirm_prescription_booking(
    p_order_id,
    p_selected_test_ids,
    p_slot_start_at,
    p_slot_end_at
  ) as booking;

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
