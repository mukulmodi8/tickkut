-- Fixes from the 2026-12-07 ponytail audit.
-- 1. purge_personal_data() also deletes booking emails (email_outbox: email, name, address, entry code) personal_data_days
--    after they were written, as the privacy policy promises for booking details.
-- 2. event_detail(): the owner can open the page of an event whose host is still waiting for a check (on sale or coming
--    soon), to look at it before approving. Booking it stays blocked (start_booking checks event_is_live itself).
-- 3. admin_hosts(): returns each event's code (for /e/<code> links, which also work for link-only events) and keeps
--    pending hosts in the list when there are more than 300 hosts.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create or replace function public.purge_personal_data() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.interest i using public.events e
  where e.id = i.event_id and not i.consent_similar and e.announced_at is not null
    and e.announced_at < now() - make_interval(days => public.setting_int('interest_keep_days'));
  update public.bookings b set guest_name = null, guest_phone = null, guest_email = null, answers = '{}'::jsonb
  from public.sessions s
  where s.id = b.session_id and (b.guest_name is not null or b.answers <> '{}'::jsonb)
    and s.starts_at < now() - make_interval(days => public.setting_int('personal_data_days'));
  update public.join_requests j set answers = '{}'::jsonb
  where j.answers <> '{}'::jsonb
    and coalesce((select max(s.starts_at) from public.sessions s where s.event_id = j.event_id), j.created_at)
        < now() - make_interval(days => public.setting_int('personal_data_days'));
  update public.bookings b set status = 'cancelled', cancelled_at = now()
  where b.status = 'pending' and not exists (select 1 from public.holds h where h.id = b.hold_id and h.expires_at > now());
  delete from public.holds where expires_at < now() - interval '1 hour';
  delete from public.enquiries where created_at < now() - make_interval(days => public.setting_int('enquiry_keep_days'));
  delete from public.invite_attempts where tried_at < now() - interval '1 day';
  delete from public.email_outbox where created_at < now() - make_interval(days => public.setting_int('personal_data_days'));
end;
$$;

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
        'left', public.seats_left(s.id)) order by s.starts_at)
      from public.sessions s where s.event_id = v_e.id and s.cancelled_at is null and s.starts_at > now()), '[]'::jsonb),
    'tiers', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price_paise', t.price_paise, 'note', t.note)
        order by t.sort, t.price_paise) from public.tiers t where t.event_id = v_e.id), '[]'::jsonb));
end;
$$;

create or replace function public.admin_hosts() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when public.is_owner() then coalesce((
    select jsonb_agg(x.j order by x.pending desc, case when x.pending then x.created_at end asc, x.created_at desc)
    from (
      select h.status = 'pending' as pending, h.created_at, jsonb_build_object(
        'id', h.id, 'slug', h.slug, 'name', h.public_name, 'city', h.city, 'about', h.about, 'status', h.status,
        'created_at', h.created_at, 'verified_at', h.verified_at,
        'phone', coalesce(c.phone, p.phone), 'email', p.email, 'account_name', p.full_name,
        'events', coalesce((select jsonb_agg(jsonb_build_object('title', e.title, 'slug', e.slug, 'code', e.code, 'status', e.status) order by e.created_at desc)
                            from public.events e where e.host_id = h.id), '[]'::jsonb)) as j
      from public.hosts h
      join public.profiles p on p.id = h.profile_id
      left join public.host_contacts c on c.host_id = h.id
      order by h.status = 'pending' desc, h.created_at desc
      limit 300
    ) x), '[]'::jsonb) end;
$$;
