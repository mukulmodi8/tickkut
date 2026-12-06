-- New fee rules (decided 2026-12-06 after comparing with SortMyScene, which takes 6% from hosts plus a guest fee).
-- Guest side only, per paid ticket (free tickets pay nothing):
--   convenience fee = fee_percent (10%) of the ticket price, never below fee_floor_paise (₹12), never above fee_max_paise (₹99);
--   on very cheap tickets the floor drops to fee_cheap_percent (15%) of the price, but never below fee_lowest_paise (₹10);
--   rounded to whole rupees.
-- The guest also pays Razorpay's cut on top (gateway_fee_percent, grossed up so Razorpay's cut of the whole amount equals
-- the add-on), inside the same "Convenience fee" line. The host gets 100% of their ticket price: no welcome offer, no commission.
-- host_commission_percent (0) is the switch for a later host commission; nothing reads it yet (payouts are not built).
-- Bookings already made keep the ₹35 fee they were made with.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

alter table public.app_settings
  add column fee_percent numeric(5,2) not null default 10,
  add column fee_cheap_percent numeric(5,2) not null default 15,
  add column fee_floor_paise int not null default 1200,
  add column fee_lowest_paise int not null default 1000,
  add column fee_max_paise int not null default 9900,
  add column host_commission_percent numeric(5,2) not null default 0,
  drop column booking_fee_paise,
  drop column host_free_gateway_events;

-- Our convenience fee for one ticket of this price, in paise (whole rupees).
create function public.fee_for_price(p_paise int) returns int
language sql stable security definer set search_path = public as $$
  select case when p_paise <= 0 then 0
    else (round(least(s.fee_max_paise, greatest(p_paise * s.fee_percent / 100,
      least(s.fee_floor_paise, greatest(s.fee_lowest_paise, p_paise * s.fee_cheap_percent / 100)))) / 100.0) * 100)::int end
  from public.app_settings s;
$$;

-- What the guest pays on top of one ticket: our fee plus Razorpay's cut of (ticket + fee + that cut), rounded up to the paise.
create function public.ticket_fee_paise(p_paise int) returns int
language sql stable security definer set search_path = public as $$
  select case when p_paise <= 0 then 0
    else f.v + ceil((p_paise + f.v) * s.gateway_fee_percent / (100 - s.gateway_fee_percent))::int end
  from public.app_settings s, lateral (select public.fee_for_price(p_paise) as v) f;
$$;

revoke execute on function public.fee_for_price(int), public.ticket_fee_paise(int) from public, anon;

grant execute on function public.fee_for_price(int), public.ticket_fee_paise(int) to authenticated;

-- Same as 20261209000000_booking_fixes.sql except the fee: each paid ticket is charged by its own price.
create or replace function public.start_booking(p_session uuid, p_items jsonb, p_answers jsonb default '{}'::jsonb,
  p_invite text default null, p_terms_version text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_profile public.profiles%rowtype;
  v_qty int;
  v_fee int;
  v_ticket int;
  v_hold uuid;
  v_id uuid;
  v_answers jsonb;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  if coalesce(length(trim(p_terms_version)), 0) = 0 then raise exception 'terms_required'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'bad_quantity'; end if;
  -- lock the date first: bookings for the same date now run one after another, so the checks below see each other
  perform 1 from public.sessions where id = p_session for update;
  select e.* into v_event from public.events e join public.sessions s on s.event_id = e.id where s.id = p_session;
  if not found then raise exception 'session_closed'; end if;
  -- every line must be a ticket type of this event, with a positive whole number
  if exists (select 1 from jsonb_array_elements(p_items) i
             where jsonb_typeof(i -> 'qty') <> 'number' or (i ->> 'qty') !~ '^[0-9]+$' or (i ->> 'qty')::int < 1
                or not exists (select 1 from public.tiers t where t.event_id = v_event.id and t.id::text = i ->> 'tier_id'))
     or (select count(distinct i ->> 'tier_id') from jsonb_array_elements(p_items) i) <> jsonb_array_length(p_items) then
    raise exception 'bad_quantity';
  end if;
  select sum((i ->> 'qty')::int), sum((i ->> 'qty')::int * public.ticket_fee_paise(t.price_paise)), sum((i ->> 'qty')::int * t.price_paise)
    into v_qty, v_fee, v_ticket
  from jsonb_array_elements(p_items) i join public.tiers t on t.id::text = i ->> 'tier_id';
  -- the limit is per person per date: tickets this guest already has for the date count too
  if v_qty + coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                       where b.user_id = v_user and b.session_id = p_session and b.status = 'confirmed'), 0) > v_event.max_per_booking then
    raise exception 'over_limit';
  end if;
  -- at most 3 unpaid checkouts holding seats on other dates at once
  if v_ticket > 0 and (select count(*) from public.bookings b join public.holds h on h.id = b.hold_id
                       where b.user_id = v_user and b.status = 'pending' and b.session_id <> p_session and h.expires_at > now()) >= 3 then
    raise exception 'too_many_checkouts';
  end if;
  v_answers := public.clean_answers(v_event.guest_questions, p_answers);
  -- an earlier unpaid checkout for the same date is replaced (place_hold also drops its hold)
  update public.bookings set status = 'cancelled', cancelled_at = now()
  where user_id = v_user and session_id = p_session and status = 'pending';
  v_hold := public.place_hold(p_session, v_qty, p_invite);
  select * into v_profile from public.profiles where id = v_user;
  insert into public.bookings (event_id, session_id, user_id, hold_id, guest_name, guest_phone, guest_email, answers,
    status, ticket_paise, fee_paise, terms_version, paid_at)
  values (v_event.id, p_session, v_user, case when v_ticket > 0 then v_hold end, v_profile.full_name, v_profile.phone,
    v_profile.email, v_answers, case when v_ticket > 0 then 'pending' else 'confirmed' end::public.booking_status,
    v_ticket, coalesce(v_fee, 0), trim(p_terms_version), null)
  returning id into v_id;
  insert into public.booking_items (booking_id, tier_id, qty, unit_paise)
  select v_id, t.id, (i ->> 'qty')::int, t.price_paise
  from jsonb_array_elements(p_items) i join public.tiers t on t.id::text = i ->> 'tier_id';
  -- free: the seats are now taken by the confirmed booking, so the hold is no longer needed
  if v_ticket = 0 then delete from public.holds where id = v_hold; end if;
  return v_id;
end;
$$;
