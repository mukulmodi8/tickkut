-- Host tools for events (decided 2026-12-11): "Start next phase now" and a preview before going live.
-- "Start next phase now": a host who sells in phases can end the phase on sale by hand, whenever
-- they like, on top of the automatic switch (sell-out or end time). It works by giving the phase on sale (and any
-- earlier phase still open) an end time of now, so phase_state(), the booking trigger, roll-over and the event page
-- all follow without any change. The end times are a second apart, so the editor's "each phase ends after the one
-- before" check still passes when the host saves again. Acts on all dates of the event (phases belong to the event).
-- Returns the name of the phase now on sale. Style note (see init): no blank lines inside function bodies.

create or replace function public.next_phase(p_event uuid) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_host public.hosts%rowtype;
  v_event public.events%rowtype;
  v_session uuid;
  v_phases jsonb;
  v_cur int;
  v_sort int;
  v_name text;
begin
  select * into v_host from public.hosts where profile_id = auth.uid();
  if not found then raise exception 'not_a_host'; end if;
  if v_host.status in ('paused', 'closed') then raise exception 'host_paused'; end if;
  select * into v_event from public.events where id = p_event and host_id = v_host.id for update;
  if not found then raise exception 'not_found'; end if;
  if v_event.status in ('ended', 'cancelled') then raise exception 'event_closed'; end if;
  if v_event.ticket_mode <> 'phases' then raise exception 'not_phased'; end if;
  -- the next date that still takes bookings decides which phase is on sale
  select s.id into v_session from public.sessions s
  where s.event_id = p_event and s.cancelled_at is null and s.starts_at + make_interval(mins => v_event.late_booking_min) > now()
  order by s.starts_at limit 1;
  if v_session is null then raise exception 'no_live_date'; end if;
  v_phases := public.phase_state(v_session);
  select x.i - 1 into v_cur from jsonb_array_elements(v_phases) with ordinality x(p, i) where x.p ->> 'state' = 'on_sale' limit 1;
  if v_cur is null then raise exception 'no_phase_on_sale'; end if;
  if v_cur >= jsonb_array_length(v_phases) - 1 then raise exception 'last_phase'; end if;
  select sort into v_sort from public.tiers where id = (v_phases -> v_cur ->> 'tier_id')::uuid;
  update public.tiers set ends_at = now() - make_interval(secs => v_sort - sort)
  where event_id = p_event and sort <= v_sort and (ends_at is null or ends_at > now());
  select t.name into v_name from jsonb_array_elements(public.phase_state(v_session)) x join public.tiers t on t.id = (x ->> 'tier_id')::uuid
  where x ->> 'state' = 'on_sale' limit 1;
  return v_name;
end;
$$;

revoke execute on function public.next_phase(uuid) from public, anon;

grant execute on function public.next_phase(uuid) to authenticated;

-- Preview before going live (decided 2026-12-11): the event's host (or the owner) can see any of their events, draft
-- included, exactly as guests will, at /host/events/<id>/preview. Same JSON as event_detail(); the card is built from
-- the event itself because event_cards lists only live events. Dates that have already passed are left out.
create or replace function public.event_preview(p_event uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_e public.events%rowtype;
  v_h public.hosts%rowtype;
begin
  select * into v_e from public.events where id = p_event;
  if not found then return null; end if;
  select * into v_h from public.hosts where id = v_e.host_id;
  if not (v_h.profile_id = auth.uid() or public.is_owner()) then return null; end if;
  return jsonb_build_object(
    'card', jsonb_build_object('id', v_e.id, 'code', v_e.code, 'slug', v_e.slug, 'title', v_e.title, 'tagline', v_e.tagline,
      'kind', v_e.kind, 'category', v_e.category, 'city', v_e.city, 'area', v_e.area, 'status', v_e.status, 'privacy', v_e.privacy,
      'poster_url', v_e.poster_path, 'colors', v_e.colors, 'announce_text', v_e.announce_text, 'duration_min', v_e.duration_min,
      'from_paise', (select min(t.price_paise) from public.tiers t where t.event_id = v_e.id),
      'next_start', (select min(s.starts_at) from public.sessions s where s.event_id = v_e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => v_e.late_booking_min) > now()),
      'host_slug', v_h.slug, 'host_name', v_h.public_name, 'host_verified', v_h.status = 'approved'),
    'host', (select to_jsonb(hc) from public.host_cards hc where hc.slug = v_h.slug),
    'about', v_e.about, 'duration_min', v_e.duration_min, 'language', v_e.language, 'age_limit', v_e.age_limit,
    'learn', to_jsonb(v_e.learn), 'included', to_jsonb(v_e.included), 'venue_name', v_e.venue_name,
    'venue_is_private', v_e.venue_is_private, 'max_per_booking', v_e.max_per_booking,
    'guest_questions', v_e.guest_questions, 'ticket_mode', v_e.ticket_mode, 'phase_rollover', v_e.phase_rollover,
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'starts_at', s.starts_at, 'capacity', s.capacity,
        'left', public.seats_left(s.id), 'sales_end', s.starts_at + make_interval(mins => v_e.late_booking_min),
        'phases', public.phase_state(s.id)) order by s.starts_at)
      from public.sessions s where s.event_id = v_e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => v_e.late_booking_min) > now()), '[]'::jsonb),
    'tiers', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price_paise', t.price_paise, 'note', t.note)
        order by t.sort, t.price_paise) from public.tiers t where t.event_id = v_e.id), '[]'::jsonb));
end;
$$;

revoke execute on function public.event_preview(uuid) from public, anon;

grant execute on function public.event_preview(uuid) to authenticated;
