-- Ticket phases (decided 2026-12-11): instead of ticket types sold side by side, a host can sell one ticket in phases,
-- e.g. 40 early bird at Rs 299, then 30 at Rs 500, then 30 at Rs 700. Each phase is a row in tiers (in sort order) with
-- a quantity and, optionally, an end time. A phase ends when its quantity is sold or its end time passes, whichever comes
-- first; then the next phase goes on sale. The host decides whether tickets left in a phase that ended by time move on to
-- the next phase (events.phase_rollover) or are dropped. Guests see the current price, how many are left and a countdown
-- to the end time (event_detail sessions[].phases).
-- Pieces:
--   events.ticket_mode ('types' as before, or 'phases'), events.phase_rollover
--   tiers.quantity, tiers.ends_at (used only in phase mode)
--   phase_state(session): every phase of a date with its state (ended, sold_out, on_sale, upcoming) and tickets left
--   booking_items trigger: in phase mode a booking can only take the phase on sale, and no more than it has left
--     (start_booking locks the date first, so two guests cannot both take the last early-bird ticket)
--   save_event_phased(): save_event() plus the phase settings, in one transaction (the editor calls this one now);
--     in phase mode every date's capacity is the sum of the phase quantities
--   event_detail(): adds ticket_mode, phase_rollover and sessions[].phases
-- Unpaid checkouts count while their hold lasts, like seats_left(). Style note (see init): statements separated by a
-- blank line, no blank lines inside function bodies.

alter table public.events
  add column ticket_mode text not null default 'types' check (ticket_mode in ('types', 'phases')),
  add column phase_rollover boolean not null default true;

alter table public.tiers
  add column quantity int check (quantity between 1 and 5000),
  add column ends_at timestamptz;

-- Every phase of one date, in order: tier_id, state, left (tickets still for sale in it), quantity, sold, ends_at.
-- null when the event does not sell in phases.
create function public.phase_state(p_session uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_event public.events%rowtype;
  t record;
  v_carry int := 0;
  v_left int;
  v_state text;
  v_found boolean := false;
  v_out jsonb := '[]'::jsonb;
begin
  select e.* into v_event from public.events e join public.sessions s on s.event_id = e.id where s.id = p_session;
  if not found or v_event.ticket_mode <> 'phases' then return null; end if;
  for t in
    select x.id, coalesce(x.quantity, 0) as quantity, x.ends_at,
      coalesce((select sum(bi.qty) from public.booking_items bi join public.bookings b on b.id = bi.booking_id
                left join public.holds h on h.id = b.hold_id
                where bi.tier_id = x.id and b.session_id = p_session
                  and (b.status = 'confirmed' or (b.status = 'pending' and h.expires_at > now()))), 0)::int as sold
    from public.tiers x where x.event_id = v_event.id order by x.sort, x.price_paise
  loop
    v_left := greatest(0, t.quantity + v_carry - t.sold);
    if v_found then v_state := 'upcoming';
    elsif t.ends_at is not null and t.ends_at <= now() then v_state := 'ended';
    elsif v_left = 0 then v_state := 'sold_out';
    else v_state := 'on_sale'; v_found := true;
    end if;
    -- tickets left in a phase that ended by time move on only if the host chose so
    v_carry := case when v_state = 'ended' and v_event.phase_rollover then v_left else 0 end;
    v_out := v_out || jsonb_build_object('tier_id', t.id, 'state', v_state, 'left', case when v_state = 'ended' then 0 else v_left end,
      'quantity', t.quantity, 'sold', t.sold, 'ends_at', t.ends_at);
  end loop;
  return v_out;
end;
$$;

revoke execute on function public.phase_state(uuid) from public, anon, authenticated;

-- In phase mode a booking line must be the phase on sale, and fit in what it has left.
create function public.check_phase_item() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_phases jsonb;
  v_p jsonb;
begin
  v_phases := public.phase_state((select b.session_id from public.bookings b where b.id = new.booking_id));
  if v_phases is null then return new; end if;
  select x into v_p from jsonb_array_elements(v_phases) x where x ->> 'tier_id' = new.tier_id::text;
  if v_p is null or v_p ->> 'state' <> 'on_sale' then raise exception 'phase_closed'; end if;
  if new.qty > (v_p ->> 'left')::int then raise exception 'phase_sold_out'; end if;
  return new;
end;
$$;

create trigger booking_items_phase before insert on public.booking_items
  for each row execute function public.check_phase_item();

-- The editor's save: save_event() and then the phase settings, all or nothing.
-- p.ticket_mode: 'types' or 'phases'; p.phase_rollover: boolean; p.tiers[i].quantity and p.tiers[i].ends_at (phase mode).
create function public.save_event_phased(p_event uuid, p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_mode text := coalesce(nullif(p ->> 'ticket_mode', ''), 'types');
  v_tiers jsonb := coalesce(p -> 'tiers', '[]'::jsonb);
  v_n int;
  v_qty int;
  v_end timestamptz;
  v_prev timestamptz;
  v_total int := 0;
  v_tier uuid;
  i int;
begin
  if v_mode not in ('types', 'phases') then raise exception 'bad_ticket_mode'; end if;
  v_id := public.save_event(p_event, p);
  if v_mode = 'types' then
    update public.events set ticket_mode = 'types' where id = v_id;
    update public.tiers set quantity = null, ends_at = null where event_id = v_id;
    return v_id;
  end if;
  v_n := jsonb_array_length(v_tiers);
  if v_n not between 2 and 5 then raise exception 'phase_count'; end if;
  for i in 0 .. v_n - 1 loop
    if coalesce(jsonb_typeof(v_tiers -> i -> 'quantity'), '') <> 'number' or (v_tiers -> i ->> 'quantity') !~ '^[0-9]+$'
       or (v_tiers -> i ->> 'quantity')::int not between 1 and 5000 then
      raise exception 'bad_phase_qty';
    end if;
    v_qty := (v_tiers -> i ->> 'quantity')::int;
    -- the last phase runs until booking closes, so only the earlier ones have an end time (optional)
    v_end := case when i < v_n - 1 then nullif(v_tiers -> i ->> 'ends_at', '')::timestamptz end;
    if v_end is not null and v_prev is not null and v_end <= v_prev then raise exception 'bad_phase_time'; end if;
    v_prev := coalesce(v_end, v_prev);
    -- save_event() stored the ticket rows in the order sent (sort 0, 1, 2, ...)
    select id into v_tier from public.tiers where event_id = v_id and sort = i;
    if not found then raise exception 'not_found'; end if;
    update public.tiers set quantity = v_qty, ends_at = v_end where id = v_tier;
    v_total := v_total + v_qty;
  end loop;
  if v_total > 5000 then raise exception 'bad_capacity'; end if;
  if exists (select 1 from public.sessions s where s.event_id = v_id
             and v_total < (select coalesce(sum(bi.qty), 0) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                            where b.session_id = s.id and b.status = 'confirmed')) then
    raise exception 'capacity_below_sold';
  end if;
  update public.sessions set capacity = v_total where event_id = v_id and cancelled_at is null;
  update public.events set ticket_mode = 'phases', phase_rollover = coalesce((p ->> 'phase_rollover')::boolean, true) where id = v_id;
  return v_id;
end;
$$;

revoke execute on function public.save_event_phased(uuid, jsonb) from public, anon;

grant execute on function public.save_event_phased(uuid, jsonb) to authenticated;

-- Same as 20270101000000_late_booking.sql plus ticket_mode, phase_rollover and sessions[].phases.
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
    'guest_questions', v_e.guest_questions, 'ticket_mode', v_e.ticket_mode, 'phase_rollover', v_e.phase_rollover,
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'starts_at', s.starts_at, 'capacity', s.capacity,
        'left', public.seats_left(s.id), 'sales_end', s.starts_at + make_interval(mins => v_e.late_booking_min),
        'phases', public.phase_state(s.id)) order by s.starts_at)
      from public.sessions s where s.event_id = v_e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => v_e.late_booking_min) > now()), '[]'::jsonb),
    'tiers', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price_paise', t.price_paise, 'note', t.note)
        order by t.sort, t.price_paise) from public.tiers t where t.event_id = v_e.id), '[]'::jsonb));
end;
$$;
