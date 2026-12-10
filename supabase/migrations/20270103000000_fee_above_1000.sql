-- Fee above Rs 1,000 (decided 2026-12-10). Until now the convenience fee stopped at fee_max_paise (Rs 99), so on expensive
-- tickets it shrank to under 2% of the price, too little to pay for the 2% host launch bonus planned for payouts.
-- Now the fee keeps growing a little above fee_above_from_paise (Rs 1,000): Rs 99 + fee_above_percent (3%) of the part of the
-- price above Rs 1,000, rounded to whole rupees. Examples: Rs 2,000 -> Rs 129, Rs 5,000 -> Rs 219, Rs 10,000 -> Rs 369.
-- Tickets up to Rs 1,000 are charged exactly as before. Setting fee_above_percent to 0 brings back the old Rs 99 cap.
-- Razorpay's cut is still added on top by ticket_fee_paise() (unchanged). Bookings already made keep the fee they were made with.
-- admin_update_settings is the same as 20261228000000_admin_settings_fix.sql plus the two new settings.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

alter table public.app_settings
  add column fee_above_from_paise int not null default 100000,
  add column fee_above_percent numeric(5,2) not null default 3;

-- Our convenience fee for one ticket of this price, in paise (whole rupees).
create or replace function public.fee_for_price(p_paise int) returns int
language sql stable security definer set search_path = public as $$
  select case when p_paise <= 0 then 0
    else (round((least(s.fee_max_paise, greatest(p_paise * s.fee_percent / 100,
      least(s.fee_floor_paise, greatest(s.fee_lowest_paise, p_paise * s.fee_cheap_percent / 100))))
      + greatest(0, p_paise - s.fee_above_from_paise) * s.fee_above_percent / 100) / 100.0) * 100)::int end
  from public.app_settings s;
$$;

create or replace function public.admin_update_settings(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  r record;
  v numeric;
  v_before jsonb;
  v_after jsonb;
  v_from text := trim(coalesce(p ->> 'email_from', ''));
  v_site text := rtrim(trim(coalesce(p ->> 'site_url', '')), '/');
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if jsonb_typeof(p) <> 'object' then raise exception 'bad_input'; end if;
  if exists (select 1 from jsonb_object_keys(p) k where k not in ('fee_percent', 'fee_cheap_percent', 'fee_floor_paise', 'fee_lowest_paise',
      'fee_max_paise', 'fee_above_from_paise', 'fee_above_percent', 'gateway_fee_percent', 'host_commission_percent', 'payout_days_after_event', 'hold_minutes', 'new_host_event_limit',
      'new_host_sales_limit_paise', 'rating_days', 'rating_min_show', 'host_list_days', 'personal_data_days', 'interest_keep_days',
      'approval_pay_hours', 'enquiry_keep_days', 'email_from', 'site_url')) then
    raise exception 'unknown_setting';
  end if;
  for r in select * from (values ('fee_percent', 0, 30, false), ('fee_cheap_percent', 0, 30, false), ('fee_floor_paise', 0, 50000, true),
      ('fee_lowest_paise', 0, 50000, true), ('fee_max_paise', 0, 100000, true), ('fee_above_from_paise', 0, 10000000, true),
      ('fee_above_percent', 0, 30, false), ('gateway_fee_percent', 0, 10, false),
      ('host_commission_percent', 0, 30, false), ('payout_days_after_event', 0, 30, true), ('hold_minutes', 5, 60, true),
      ('new_host_event_limit', 0, 50, true), ('new_host_sales_limit_paise', 0, 100000000, true), ('rating_days', 1, 90, true),
      ('rating_min_show', 1, 50, true), ('host_list_days', 1, 90, true), ('personal_data_days', 30, 730, true),
      ('interest_keep_days', 1, 365, true), ('approval_pay_hours', 1, 168, true), ('enquiry_keep_days', 30, 730, true)) t(k, lo, hi, whole)
  loop
    if p ? r.k then
      if coalesce(p ->> r.k, '') !~ '^[0-9]+(\.[0-9]{1,2})?$' then raise exception 'bad_setting:%', r.k; end if;
      v := (p ->> r.k)::numeric;
      if v < r.lo or v > r.hi or (r.whole and v <> trunc(v)) then raise exception 'bad_setting:%', r.k; end if;
    end if;
  end loop;
  if p ? 'email_from' and v_from !~ '^([^<>@]{1,60} <[^@\s<>]+@[^@\s<>]+\.[a-z]{2,}>|[^@\s<>]+@[^@\s<>]+\.[a-z]{2,})$' then raise exception 'bad_setting:email_from'; end if;
  if p ? 'site_url' and v_site !~ '^https://[a-z0-9-]+(\.[a-z0-9-]+)+$' then raise exception 'bad_setting:site_url'; end if;
  select to_jsonb(s) into v_before from public.app_settings s for update;
  update public.app_settings set
    fee_percent = coalesce((p ->> 'fee_percent')::numeric, fee_percent),
    fee_cheap_percent = coalesce((p ->> 'fee_cheap_percent')::numeric, fee_cheap_percent),
    fee_floor_paise = coalesce((p ->> 'fee_floor_paise')::int, fee_floor_paise),
    fee_lowest_paise = coalesce((p ->> 'fee_lowest_paise')::int, fee_lowest_paise),
    fee_max_paise = coalesce((p ->> 'fee_max_paise')::int, fee_max_paise),
    fee_above_from_paise = coalesce((p ->> 'fee_above_from_paise')::int, fee_above_from_paise),
    fee_above_percent = coalesce((p ->> 'fee_above_percent')::numeric, fee_above_percent),
    gateway_fee_percent = coalesce((p ->> 'gateway_fee_percent')::numeric, gateway_fee_percent),
    host_commission_percent = coalesce((p ->> 'host_commission_percent')::numeric, host_commission_percent),
    payout_days_after_event = coalesce((p ->> 'payout_days_after_event')::int, payout_days_after_event),
    hold_minutes = coalesce((p ->> 'hold_minutes')::int, hold_minutes),
    new_host_event_limit = coalesce((p ->> 'new_host_event_limit')::int, new_host_event_limit),
    new_host_sales_limit_paise = coalesce((p ->> 'new_host_sales_limit_paise')::bigint, new_host_sales_limit_paise),
    rating_days = coalesce((p ->> 'rating_days')::int, rating_days),
    rating_min_show = coalesce((p ->> 'rating_min_show')::int, rating_min_show),
    host_list_days = coalesce((p ->> 'host_list_days')::int, host_list_days),
    personal_data_days = coalesce((p ->> 'personal_data_days')::int, personal_data_days),
    interest_keep_days = coalesce((p ->> 'interest_keep_days')::int, interest_keep_days),
    approval_pay_hours = coalesce((p ->> 'approval_pay_hours')::int, approval_pay_hours),
    enquiry_keep_days = coalesce((p ->> 'enquiry_keep_days')::int, enquiry_keep_days),
    email_from = case when p ? 'email_from' then v_from else email_from end,
    site_url = case when p ? 'site_url' then v_site else site_url end
  where id;
  select to_jsonb(s) into v_after from public.app_settings s;
  if not ((v_after ->> 'fee_lowest_paise')::int <= (v_after ->> 'fee_floor_paise')::int
          and (v_after ->> 'fee_floor_paise')::int <= (v_after ->> 'fee_max_paise')::int) then
    raise exception 'bad_setting:fee_order';
  end if;
  if v_after is distinct from v_before then
    perform public.admin_note('settings', 'app_settings', (select jsonb_object_agg(k, jsonb_build_object('from', v_before -> k, 'to', v_after -> k))
      from jsonb_object_keys(v_after) k where v_after -> k is distinct from v_before -> k));
  end if;
end;
$$;
