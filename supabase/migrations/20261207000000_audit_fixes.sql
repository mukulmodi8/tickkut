-- Fixes from the code audit (2026-12-07).
-- 1. Hosts change events, dates, ticket types and addresses only through save_event() and cancel_date(), so their rules
--    always run (no calling off a date with paid tickets, no going back to draft with bookings, no past dates...).
--    Before this, the table grants let a signed-in host skip those rules by writing the tables directly.
-- 2. "Tickets per booking" is now a limit per person per date: tickets the guest already has for that date count too.
--    Before this, one account could book a free event again and again until every seat was gone.
-- 3. "I'm interested" works again after "Stop messages": the same record is switched back on with the new consent.
-- 4. app_settings gets a note: lib/site.ts prints the same numbers on the policy pages, so change both together.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

revoke insert, update, delete on public.events, public.sessions, public.tiers, public.event_secrets from authenticated;

create or replace function public.start_booking(p_session uuid, p_items jsonb, p_answers jsonb default '{}'::jsonb,
  p_invite text default null, p_terms_version text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_profile public.profiles%rowtype;
  v_qty int;
  v_paid_qty int;
  v_ticket int;
  v_hold uuid;
  v_id uuid;
  v_answers jsonb;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  if coalesce(length(trim(p_terms_version)), 0) = 0 then raise exception 'terms_required'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'bad_quantity'; end if;
  select e.* into v_event from public.events e join public.sessions s on s.event_id = e.id where s.id = p_session;
  if not found then raise exception 'session_closed'; end if;
  -- every line must be a ticket type of this event, with a positive whole number
  if exists (select 1 from jsonb_array_elements(p_items) i
             where jsonb_typeof(i -> 'qty') <> 'number' or (i ->> 'qty') !~ '^[0-9]+$' or (i ->> 'qty')::int < 1
                or not exists (select 1 from public.tiers t where t.event_id = v_event.id and t.id::text = i ->> 'tier_id'))
     or (select count(distinct i ->> 'tier_id') from jsonb_array_elements(p_items) i) <> jsonb_array_length(p_items) then
    raise exception 'bad_quantity';
  end if;
  select sum((i ->> 'qty')::int), sum((i ->> 'qty')::int) filter (where t.price_paise > 0), sum((i ->> 'qty')::int * t.price_paise)
    into v_qty, v_paid_qty, v_ticket
  from jsonb_array_elements(p_items) i join public.tiers t on t.id::text = i ->> 'tier_id';
  -- the limit is per person per date: tickets this guest already has for the date count too
  if v_qty + coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                       where b.user_id = v_user and b.session_id = p_session and b.status = 'confirmed'), 0) > v_event.max_per_booking then
    raise exception 'over_limit';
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
    v_ticket, coalesce(v_paid_qty, 0) * public.setting_int('booking_fee_paise'), trim(p_terms_version), null)
  returning id into v_id;
  insert into public.booking_items (booking_id, tier_id, qty, unit_paise)
  select v_id, t.id, (i ->> 'qty')::int, t.price_paise
  from jsonb_array_elements(p_items) i join public.tiers t on t.id::text = i ->> 'tier_id';
  -- free: the seats are now taken by the confirmed booking, so the hold is no longer needed
  if v_ticket = 0 then delete from public.holds where id = v_hold; end if;
  return v_id;
end;
$$;

create or replace function public.register_interest(p_event uuid, p_consent_similar boolean, p_consent_text text, p_consent_version text)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_p public.profiles%rowtype;
  v_city text;
  v_id uuid;
begin
  select * into v_p from public.profiles where id = auth.uid();
  if not found then raise exception 'sign_in_required'; end if;
  select city into v_city from public.events where id = p_event and status = 'coming_soon';
  if not found then raise exception 'not_coming_soon'; end if;
  -- tapped again (also after "Stop messages"): switch the same record back on with the consent given now
  update public.interest set opted_out_at = null, consent_similar = coalesce(p_consent_similar, false),
    consent_text = p_consent_text, consent_version = p_consent_version, tapped_at = now()
  where id = (select i.id from public.interest i where i.event_id = p_event and i.user_id = v_p.id order by i.tapped_at desc limit 1)
  returning id into v_id;
  if found then return v_id; end if;
  insert into public.interest (event_id, user_id, name, phone, email, city, consent_similar, consent_text, consent_version)
  values (p_event, v_p.id, v_p.full_name, v_p.phone, v_p.email, v_city, coalesce(p_consent_similar, false), p_consent_text, p_consent_version)
  on conflict do nothing
  returning id into v_id;
  return v_id;
end;
$$;

comment on table public.app_settings is 'The numbers the booking rules use. lib/site.ts prints the same numbers on the policy pages (fee, hold minutes, limits, days): change both together. tests/settings-match.test.mjs checks the defaults match.';
