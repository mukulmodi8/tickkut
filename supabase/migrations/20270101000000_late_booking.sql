-- Late booking: the host keeps online booking open 0 (off), 15, 30 or 60 minutes after a date starts
-- (events.late_booking_min), so a latecomer at the door can scan the event's QR poster, book and pay on their own phone.
-- Every check that said "the date has not started" (starts_at > now()) now says "booking for the date has not closed":
-- event_is_live, event_cards, event_detail (each date also gets sales_end), place_hold and confirm_payment (a payment
-- that finishes after the start is still accepted inside the window). Unchanged otherwise.
-- set_late_booking() saves the setting from the event editor; host_event() returns it.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

alter table public.events add column late_booking_min int not null default 0 check (late_booking_min in (0, 15, 30, 60));

create or replace function public.event_is_live(p_event uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.events e join public.hosts h on h.id = e.host_id
    where e.id = p_event and h.status = 'approved'
      and (e.status = 'coming_soon' or (e.status = 'published' and exists (
        select 1 from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => e.late_booking_min) > now()))));
$$;

create or replace view public.event_cards with (security_invoker = true) as
select e.id, e.code, e.slug, e.title, e.tagline, e.kind, e.category, e.city, e.area, e.status, e.privacy,
  e.poster_path as poster_url, e.colors, e.announce_text, e.duration_min,
  (select min(t.price_paise) from public.tiers t where t.event_id = e.id) as from_paise,
  (select min(s.starts_at) from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => e.late_booking_min) > now()) as next_start,
  h.slug as host_slug, h.public_name as host_name, h.status = 'approved' as host_verified
from public.events e join public.hosts h on h.id = e.host_id
where e.status = 'coming_soon'
   or (e.status = 'published' and exists (select 1 from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => e.late_booking_min) > now()));

create or replace function public.event_detail(p_slug text default null, p_code text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_e public.events%rowtype;
begin
  select * into v_e from public.events e
  where (p_slug is not null and e.slug = p_slug and e.privacy = 'public') or (p_code is not null and e.code = p_code)
  limit 1;
  if not found or not (public.event_is_live(v_e.id)
                       or (public.is_owner() and exists (select 1 from public.event_cards c where c.id = v_e.id))) then
    return null;
  end if;
  return jsonb_build_object(
    'card', (select to_jsonb(c) from public.event_cards c where c.id = v_e.id),
    'host', (select to_jsonb(hc) from public.host_cards hc join public.hosts h on h.slug = hc.slug where h.id = v_e.host_id),
    'about', v_e.about, 'duration_min', v_e.duration_min, 'language', v_e.language, 'age_limit', v_e.age_limit,
    'learn', to_jsonb(v_e.learn), 'included', to_jsonb(v_e.included), 'venue_name', v_e.venue_name,
    'venue_is_private', v_e.venue_is_private, 'max_per_booking', v_e.max_per_booking,
    'guest_questions', v_e.guest_questions,
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'starts_at', s.starts_at, 'capacity', s.capacity,
        'left', public.seats_left(s.id), 'sales_end', s.starts_at + make_interval(mins => v_e.late_booking_min)) order by s.starts_at)
      from public.sessions s where s.event_id = v_e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => v_e.late_booking_min) > now()), '[]'::jsonb),
    'tiers', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price_paise', t.price_paise, 'note', t.note)
        order by t.sort, t.price_paise) from public.tiers t where t.event_id = v_e.id), '[]'::jsonb));
end;
$$;

create or replace function public.place_hold(p_session uuid, p_qty int, p_invite text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_hash text;
  v_try public.invite_attempts.id%type;
  v_id uuid;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  perform 1 from public.sessions s where s.id = p_session and s.cancelled_at is null
    and s.starts_at + make_interval(mins => (select e.late_booking_min from public.events e where e.id = s.event_id)) > now() for update;
  if not found then raise exception 'session_closed'; end if;
  select e.* into v_event from public.events e join public.sessions s on s.event_id = e.id where s.id = p_session;
  if v_event.status <> 'published' or not public.event_is_live(v_event.id) then raise exception 'not_on_sale'; end if;
  if p_qty < 1 or p_qty > v_event.max_per_booking then raise exception 'bad_quantity'; end if;
  if v_event.privacy = 'link_only' and v_event.guest_list_only then
    if not exists (select 1 from public.event_invites i join public.profiles p on p.id = v_user
                   where i.event_id = v_event.id
                     and ((i.phone is not null and i.phone = p.phone) or (i.email is not null and lower(i.email) = lower(p.email)))) then
      raise exception 'not_on_guest_list';
    end if;
  elsif v_event.privacy = 'link_only' then
    select invite_code_hash into v_hash from public.event_secrets where event_id = v_event.id;
    if v_hash is not null then
      select a.id into v_try from public.invite_attempts a
      where a.user_id = v_user and a.event_id = v_event.id and a.ok and a.used_at is null and a.tried_at > now() - interval '10 minutes'
      order by a.tried_at desc limit 1;
      if v_try is null then raise exception 'invite_code_wrong'; end if;
      update public.invite_attempts set used_at = now() where id = v_try;
    end if;
  elsif v_event.privacy = 'approval' then
    if not exists (select 1 from public.join_requests r where r.event_id = v_event.id and r.user_id = v_user
                   and r.status = 'approved' and (r.pay_by is null or r.pay_by > now()))
       and not exists (select 1 from public.event_invites i join public.profiles p on p.id = v_user
                   where i.event_id = v_event.id and (i.phone = p.phone or lower(i.email) = lower(p.email))) then
      raise exception 'approval_required';
    end if;
  end if;
  delete from public.holds where session_id = p_session and user_id = v_user;   -- one hold per person per session
  if public.seats_left(p_session) < p_qty then raise exception 'sold_out'; end if;
  insert into public.holds (session_id, user_id, qty, expires_at)
  values (p_session, v_user, p_qty, now() + make_interval(mins => public.setting_int('hold_minutes')))
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.confirm_payment(p_booking uuid, p_order text, p_payment text, p_signature text) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_b public.bookings%rowtype;
  v_secret text := public.razorpay_secret();
  v_qty int;
begin
  if v_secret is null then raise exception 'payments_off'; end if;
  if coalesce(p_payment, '') !~ '^pay_[A-Za-z0-9]{6,40}$' then raise exception 'bad_signature'; end if;
  if p_signature is distinct from public.hmac_hex(p_order || '|' || p_payment, v_secret) then raise exception 'bad_signature'; end if;
  select * into v_b from public.bookings where id = p_booking and razorpay_order_id = p_order;
  if not found then raise exception 'not_found'; end if;
  -- lock the date first (as place_hold does), so a late payment never takes a seat someone else holds
  perform 1 from public.sessions where id = v_b.session_id for update;
  select * into v_b from public.bookings where id = p_booking for update;
  -- the same payment told twice (page reload): same answer
  if v_b.razorpay_payment_id is not null then
    if v_b.razorpay_payment_id <> p_payment then raise exception 'not_found'; end if;
    return case when v_b.status = 'confirmed' then 'confirmed' else 'refund_due' end;
  end if;
  select sum(qty) into v_qty from public.booking_items where booking_id = p_booking;
  if (v_b.status = 'pending' and exists (select 1 from public.holds h where h.id = v_b.hold_id and h.expires_at > now()))
     or (v_b.status in ('pending', 'cancelled')
         and exists (select 1 from public.sessions s join public.events e on e.id = s.event_id
                     where s.id = v_b.session_id and s.cancelled_at is null and s.starts_at + make_interval(mins => e.late_booking_min) > now())
         and public.seats_left(v_b.session_id) >= v_qty) then
    update public.bookings set status = 'confirmed', razorpay_payment_id = p_payment, paid_at = now(), cancelled_at = null, hold_id = null
    where id = p_booking;
    delete from public.holds where id = v_b.hold_id;
    return 'confirmed';
  end if;
  update public.bookings set status = 'cancelled', razorpay_payment_id = p_payment, paid_at = now(),
    cancelled_at = coalesce(cancelled_at, now()), hold_id = null
  where id = p_booking;
  delete from public.holds where id = v_b.hold_id;
  return 'refund_due';
end;
$$;


create or replace function public.host_event(p_event uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', e.id, 'code', e.code, 'slug', e.slug, 'title', e.title, 'tagline', e.tagline, 'about', e.about,
    'kind', e.kind, 'category', e.category, 'city', e.city, 'area', e.area, 'venue_name', e.venue_name,
    'venue_is_private', e.venue_is_private, 'colors', to_jsonb(e.colors), 'duration_min', e.duration_min,
    'language', e.language, 'age_limit', e.age_limit, 'learn', to_jsonb(e.learn), 'included', to_jsonb(e.included),
    'status', e.status, 'privacy', e.privacy, 'max_per_booking', e.max_per_booking, 'guest_questions', e.guest_questions,
    'announce_text', e.announce_text, 'late_booking_min', e.late_booking_min,
    'full_address', coalesce(sec.full_address, ''), 'map_link', coalesce(sec.map_link, ''),
    'has_invite_code', sec.invite_code_hash is not null,
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'starts_at', s.starts_at, 'capacity', s.capacity,
        'cancelled', s.cancelled_at is not null,
        'sold', coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                          where b.session_id = s.id and b.status = 'confirmed'), 0),
        'booked', exists (select 1 from public.bookings b where b.session_id = s.id and b.status in ('pending', 'confirmed')))
        order by s.starts_at) from public.sessions s where s.event_id = e.id), '[]'::jsonb),
    'tiers', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price_paise', t.price_paise, 'note', t.note,
        'booked', exists (select 1 from public.booking_items bi where bi.tier_id = t.id)) order by t.sort, t.price_paise)
        from public.tiers t where t.event_id = e.id), '[]'::jsonb))
  from public.events e
  left join public.event_secrets sec on sec.event_id = e.id
  where e.id = p_event and e.host_id = public.my_host_id();
$$;
create function public.set_late_booking(p_event uuid, p_min int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_min is null or p_min not in (0, 15, 30, 60) then raise exception 'bad_late_booking'; end if;
  update public.events set late_booking_min = p_min
  where id = p_event and host_id = public.my_host_id() and status not in ('ended', 'cancelled');
  if not found then raise exception 'not_found'; end if;
end;
$$;

revoke execute on function public.set_late_booking(uuid, int) from public, anon;

grant execute on function public.set_late_booking(uuid, int) to authenticated;
