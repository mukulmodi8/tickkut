-- Phase 5 (2026-12-06): host tools.
-- host_events():     the signed-in host's events with seats sold, money taken and check-ins (host dashboard).
-- host_event():      one of their events with everything the editor needs (dates, tickets, address, invite code set?).
-- save_event():      creates or updates an event with its dates, ticket types, address and invite code in one go.
--                    Checks the rules: dates in the future, capacity never below seats already sold, a date or ticket
--                    type with bookings is never deleted, publishing needs a date and a ticket type, approval events later.
-- cancel_date():     the host calls off one date. Free and unpaid bookings are cancelled; paid ones wait for refunds (phase 4).
-- host_guest_list(): confirmed guests of one event (name, contact, tickets, answers, check-in), for hosts only,
--                    until host_list_days after the date.
-- check_in():        the host enters a guest's entry code at the door. Each ticket is let in only once.
-- undo_check_in():   puts a booking back to "not checked in" (a tap by mistake).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create function public.slugify(p text) returns text
language sql immutable set search_path = public as $$
  select trim(both '-' from left(regexp_replace(regexp_replace(lower(coalesce(p, '')), '[^a-z0-9]+', '-', 'g'), '-+', '-', 'g'), 60));
$$;

-- The signed-in host's events, newest first within: upcoming (soonest first), coming soon, drafts, past and cancelled.
create function public.host_events() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by (x ->> 'rank')::int, x ->> 'next_start', x ->> 'updated_at' desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', e.id, 'code', e.code, 'slug', e.slug, 'title', e.title, 'status', e.status, 'privacy', e.privacy,
      'kind', e.kind, 'category', e.category, 'colors', to_jsonb(e.colors), 'updated_at', e.updated_at,
      'announce_text', e.announce_text,
      'next_start', (select min(s.starts_at) from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()),
      'last_start', (select max(s.starts_at) from public.sessions s where s.event_id = e.id and s.cancelled_at is null),
      'dates', (select count(*) from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()),
      'capacity', coalesce((select sum(s.capacity) from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()), 0),
      'sold', coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                        join public.sessions s on s.id = b.session_id
                        where b.event_id = e.id and b.status = 'confirmed' and s.cancelled_at is null and s.starts_at > now()), 0),
      'sold_total', coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                              where b.event_id = e.id and b.status = 'confirmed'), 0),
      'checked_in', coalesce((select sum(b.checked_in_count) from public.bookings b where b.event_id = e.id and b.status = 'confirmed'), 0),
      'ticket_paise', coalesce((select sum(b.ticket_paise) from public.bookings b where b.event_id = e.id and b.status = 'confirmed'), 0),
      'interest', (select count(*) from public.interest i where i.event_id = e.id),
      'rank', case
        when e.status = 'published' and exists (select 1 from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()) then 1
        when e.status = 'coming_soon' then 2
        when e.status = 'draft' then 3
        else 4 end
    ) as x
    from public.events e
    where e.host_id = public.my_host_id()
  ) q;
$$;

-- One of the host's events, as the editor needs it. Null when it is not theirs.
create function public.host_event(p_event uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', e.id, 'code', e.code, 'slug', e.slug, 'title', e.title, 'tagline', e.tagline, 'about', e.about,
    'kind', e.kind, 'category', e.category, 'city', e.city, 'area', e.area, 'venue_name', e.venue_name,
    'venue_is_private', e.venue_is_private, 'colors', to_jsonb(e.colors), 'duration_min', e.duration_min,
    'language', e.language, 'age_limit', e.age_limit, 'learn', to_jsonb(e.learn), 'included', to_jsonb(e.included),
    'status', e.status, 'privacy', e.privacy, 'max_per_booking', e.max_per_booking, 'guest_questions', e.guest_questions,
    'announce_text', e.announce_text,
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

-- Creates (p_event null) or updates an event. p: the editor's fields, plus
--   "sessions": [{"id"?, "starts_at", "capacity"}], "tiers": [{"id"?, "name", "price_paise", "note"?}],
--   "full_address", "map_link", "invite_code" (null = keep, "" = remove, text = set; link-only events only).
-- Dates or ticket types left out of the lists are deleted, unless someone has booked them. Returns the event id.
create function public.save_event(p_event uuid, p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_host public.hosts%rowtype;
  v_old public.events%rowtype;
  v_id uuid := p_event;
  v_status public.event_status := coalesce(nullif(p ->> 'status', ''), 'draft')::public.event_status;
  v_privacy public.event_privacy := coalesce(nullif(p ->> 'privacy', ''), 'public')::public.event_privacy;
  v_title text := regexp_replace(trim(coalesce(p ->> 'title', '')), '\s+', ' ', 'g');
  v_slug text;
  v_code text := upper(regexp_replace(coalesce(p ->> 'invite_code', ''), '\s', '', 'g'));
  v_learn text[];
  v_included text[];
  v_colors text[];
  x jsonb;
  v_sid uuid;
  v_sold int;
  v_keep_s uuid[] := '{}';
  v_keep_t uuid[] := '{}';
  v_sort int := 0;
begin
  select * into v_host from public.hosts where profile_id = auth.uid();
  if not found then raise exception 'not_a_host'; end if;
  if v_host.status in ('paused', 'closed') then raise exception 'host_paused'; end if;
  if p_event is not null then
    select * into v_old from public.events where id = p_event and host_id = v_host.id for update;
    if not found then raise exception 'not_found'; end if;
    if v_old.status in ('ended', 'cancelled') then raise exception 'event_closed'; end if;
  end if;
  -- what the host may set here (cancelling a whole event and approval events come later)
  if v_status not in ('draft', 'coming_soon', 'published') then raise exception 'bad_status'; end if;
  if v_privacy = 'approval' then raise exception 'approval_later'; end if;
  if length(v_title) not between 3 and 90 then raise exception 'bad_title'; end if;
  if length(coalesce(p ->> 'tagline', '')) > 140 or length(coalesce(p ->> 'about', '')) > 4000 then raise exception 'too_long'; end if;
  if not exists (select 1 from public.categories c where c.name = p ->> 'category' and c.kind::text = p ->> 'kind') then raise exception 'bad_category'; end if;
  if coalesce(length(trim(p ->> 'area')), 0) not between 2 and 60 or length(coalesce(p ->> 'venue_name', '')) > 80 then raise exception 'bad_place'; end if;
  if coalesce((p ->> 'duration_min')::int, 0) not between 15 and 1440 then raise exception 'bad_duration'; end if;
  if coalesce((p ->> 'max_per_booking')::int, 0) not between 1 and 20 then raise exception 'bad_max'; end if;
  select coalesce(array_agg(left(trim(v), 120)) filter (where trim(v) <> ''), '{}') into v_learn from jsonb_array_elements_text(coalesce(p -> 'learn', '[]')) v;
  select coalesce(array_agg(left(trim(v), 120)) filter (where trim(v) <> ''), '{}') into v_included from jsonb_array_elements_text(coalesce(p -> 'included', '[]')) v;
  if cardinality(v_learn) > 8 or cardinality(v_included) > 8 then raise exception 'too_many_points'; end if;
  select array_agg(v) into v_colors from jsonb_array_elements_text(coalesce(p -> 'colors', '[]')) v;
  if v_colors is null or cardinality(v_colors) <> 3 or exists (select 1 from unnest(v_colors) c where c !~ '^#[0-9a-fA-F]{6}$') then
    v_colors := array['#9f1239', '#e11d48', '#ffc21a'];
  end if;
  if not public.valid_guest_questions(coalesce(p -> 'guest_questions', '[]')) then raise exception 'bad_questions'; end if;
  if v_status = 'coming_soon' and coalesce(length(trim(p ->> 'announce_text')), 0) not between 3 and 60 then raise exception 'needs_announce'; end if;
  if v_code <> '' and v_code !~ '^[A-Z0-9]{4,20}$' then raise exception 'bad_invite_code'; end if;
  if jsonb_typeof(coalesce(p -> 'sessions', '[]')) <> 'array' or jsonb_array_length(coalesce(p -> 'sessions', '[]')) > 30
     or jsonb_typeof(coalesce(p -> 'tiers', '[]')) <> 'array' or jsonb_array_length(coalesce(p -> 'tiers', '[]')) > 10 then
    raise exception 'too_many_rows';
  end if;
  if p_event is null then
    v_slug := public.slugify(v_title);
    if length(v_slug) < 3 then v_slug := 'event-' || v_slug; end if;
    v_slug := left(v_slug, 60);
    while exists (select 1 from public.events where slug = v_slug) loop
      v_slug := left(public.slugify(v_title), 60) || '-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 4);
    end loop;
    -- created as a draft first; the status is set at the end, once dates and tickets exist
    insert into public.events (slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private,
      colors, duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text)
    values (v_slug, v_host.id, v_title, trim(coalesce(p ->> 'tagline', '')), trim(coalesce(p ->> 'about', '')),
      (p ->> 'kind')::public.event_kind, p ->> 'category', v_host.city, trim(p ->> 'area'), trim(coalesce(p ->> 'venue_name', '')),
      coalesce((p ->> 'venue_is_private')::boolean, false), v_colors, (p ->> 'duration_min')::int,
      left(trim(coalesce(p ->> 'language', '')), 40), left(trim(coalesce(p ->> 'age_limit', '')), 40), v_learn, v_included,
      'draft', v_privacy, (p ->> 'max_per_booking')::int, coalesce(p -> 'guest_questions', '[]'), nullif(trim(coalesce(p ->> 'announce_text', '')), ''))
    returning id into v_id;
  else
    update public.events set title = v_title, tagline = trim(coalesce(p ->> 'tagline', '')), about = trim(coalesce(p ->> 'about', '')),
      category = p ->> 'category', area = trim(p ->> 'area'), venue_name = trim(coalesce(p ->> 'venue_name', '')),
      venue_is_private = coalesce((p ->> 'venue_is_private')::boolean, false), colors = v_colors, duration_min = (p ->> 'duration_min')::int,
      language = left(trim(coalesce(p ->> 'language', '')), 40), age_limit = left(trim(coalesce(p ->> 'age_limit', '')), 40),
      learn = v_learn, included = v_included, privacy = v_privacy, max_per_booking = (p ->> 'max_per_booking')::int,
      guest_questions = coalesce(p -> 'guest_questions', '[]'), announce_text = nullif(trim(coalesce(p ->> 'announce_text', '')), '')
    where id = v_id;
  end if;
  -- dates
  for x in select * from jsonb_array_elements(coalesce(p -> 'sessions', '[]')) loop
    if coalesce((x ->> 'capacity')::int, 0) not between 1 and 5000 then raise exception 'bad_capacity'; end if;
    v_sid := nullif(x ->> 'id', '')::uuid;
    if v_sid is null then
      if (x ->> 'starts_at')::timestamptz <= now() then raise exception 'date_in_past'; end if;
      insert into public.sessions (event_id, starts_at, capacity) values (v_id, (x ->> 'starts_at')::timestamptz, (x ->> 'capacity')::int)
      returning id into v_sid;
    else
      perform 1 from public.sessions where id = v_sid and event_id = v_id for update;
      if not found then raise exception 'not_found'; end if;
      select coalesce(sum(bi.qty), 0) into v_sold from public.bookings b join public.booking_items bi on bi.booking_id = b.id
      where b.session_id = v_sid and b.status = 'confirmed';
      if (x ->> 'capacity')::int < v_sold then raise exception 'capacity_below_sold'; end if;
      update public.sessions set capacity = (x ->> 'capacity')::int,
        starts_at = case when starts_at > now() and (x ->> 'starts_at')::timestamptz > now() then (x ->> 'starts_at')::timestamptz else starts_at end
      where id = v_sid;
    end if;
    v_keep_s := v_keep_s || v_sid;
  end loop;
  if exists (select 1 from public.sessions s where s.event_id = v_id and s.id <> all (v_keep_s)
             and exists (select 1 from public.bookings b where b.session_id = s.id)) then
    raise exception 'date_has_bookings';
  end if;
  delete from public.sessions s where s.event_id = v_id and s.id <> all (v_keep_s);
  -- ticket types
  for x in select * from jsonb_array_elements(coalesce(p -> 'tiers', '[]')) loop
    if coalesce(length(trim(x ->> 'name')), 0) not between 1 and 40 or coalesce((x ->> 'price_paise')::int, -1) not between 0 and 10000000
       or length(coalesce(x ->> 'note', '')) > 80 then
      raise exception 'bad_ticket';
    end if;
    v_sid := nullif(x ->> 'id', '')::uuid;
    if v_sid is null then
      insert into public.tiers (event_id, name, price_paise, note, sort)
      values (v_id, trim(x ->> 'name'), (x ->> 'price_paise')::int, nullif(trim(coalesce(x ->> 'note', '')), ''), v_sort)
      returning id into v_sid;
    else
      update public.tiers set name = trim(x ->> 'name'), price_paise = (x ->> 'price_paise')::int,
        note = nullif(trim(coalesce(x ->> 'note', '')), ''), sort = v_sort
      where id = v_sid and event_id = v_id;
      if not found then raise exception 'not_found'; end if;
    end if;
    v_keep_t := v_keep_t || v_sid;
    v_sort := v_sort + 1;
  end loop;
  if exists (select 1 from public.tiers t where t.event_id = v_id and t.id <> all (v_keep_t)
             and exists (select 1 from public.booking_items bi where bi.tier_id = t.id)) then
    raise exception 'ticket_has_bookings';
  end if;
  delete from public.tiers t where t.event_id = v_id and t.id <> all (v_keep_t);
  -- address and invite code (the code is kept only as a hash)
  insert into public.event_secrets (event_id, full_address, map_link) values (v_id, '', '') on conflict (event_id) do nothing;
  update public.event_secrets set full_address = left(trim(coalesce(p ->> 'full_address', '')), 300),
    map_link = case when coalesce(p ->> 'map_link', '') ~ '^https://' then left(trim(p ->> 'map_link'), 300) else '' end,
    invite_code_hash = case
      when v_privacy <> 'link_only' or (p ? 'invite_code' and v_code = '') then null
      when v_code <> '' then encode(sha256(convert_to(v_code, 'UTF8')), 'hex')
      else invite_code_hash end
  where event_id = v_id;
  -- status last: publishing needs a future date and a ticket type; the new-host limit trigger runs here
  if v_status = 'published' then
    if not exists (select 1 from public.sessions s where s.event_id = v_id and s.cancelled_at is null and s.starts_at > now()) then raise exception 'needs_date'; end if;
    if not exists (select 1 from public.tiers t where t.event_id = v_id) then raise exception 'needs_ticket'; end if;
  end if;
  if v_status <> 'published' and v_old.status = 'published'
     and exists (select 1 from public.bookings b where b.event_id = v_id and b.status in ('pending', 'confirmed')) then
    raise exception 'has_bookings';
  end if;
  update public.events set status = v_status,
    announced_at = case when v_status = 'published' and v_old.status = 'coming_soon' then now() else announced_at end
  where id = v_id and status is distinct from v_status;
  return v_id;
end;
$$;

-- The host calls off one date. Free tickets and unpaid checkouts are cancelled and their seats freed.
-- Paid tickets need refunds, which arrive with payments (phase 4), so a date with paid tickets cannot be called off yet.
create function public.cancel_date(p_session uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_event uuid;
begin
  select s.event_id into v_event from public.sessions s join public.events e on e.id = s.event_id
  where s.id = p_session and e.host_id = public.my_host_id() and s.cancelled_at is null for update of s;
  if not found then raise exception 'not_found'; end if;
  if exists (select 1 from public.bookings b where b.session_id = p_session and b.status = 'confirmed' and b.ticket_paise > 0) then
    raise exception 'paid_tickets';
  end if;
  update public.sessions set cancelled_at = now() where id = p_session;
  update public.bookings set status = 'cancelled', cancelled_at = now() where session_id = p_session and status in ('pending', 'confirmed');
  delete from public.holds where session_id = p_session;
end;
$$;

-- Confirmed guests of one of the host's events, for dates up to host_list_days ago. Null when it is not theirs.
create function public.host_guest_list(p_event uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'questions', e.guest_questions,
    'guests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'session_id', s.id, 'starts_at', s.starts_at, 'entry_code', b.entry_code,
        'name', coalesce(nullif(b.guest_name, ''), 'Guest'), 'phone', b.guest_phone, 'email', b.guest_email,
        'qty', (select sum(bi.qty) from public.booking_items bi where bi.booking_id = b.id),
        'items', (select string_agg(bi.qty || ' × ' || t.name, ', ' order by t.sort) from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id),
        'answers', b.answers, 'checked_in', b.checked_in_count, 'checked_in_at', b.checked_in_at, 'booked_at', b.created_at)
        order by s.starts_at, b.guest_name)
      from public.bookings b join public.sessions s on s.id = b.session_id
      where b.event_id = e.id and b.status = 'confirmed' and s.cancelled_at is null
        and s.starts_at > now() - make_interval(days => public.setting_int('host_list_days'))), '[]'::jsonb))
  from public.events e
  where e.id = p_event and e.host_id = public.my_host_id();
$$;

-- Door check-in. p_code: the guest's 6-character entry code. p_people: how many came in (default: the whole booking).
-- result: ok | already (every ticket used) | not_found (no such ticket for this event) | date_cancelled | wrong_day.
-- Works from 12 hours before the start until 24 hours after it.
create function public.check_in(p_event uuid, p_code text, p_people int default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_b public.bookings%rowtype;
  v_qty int;
  v_start timestamptz;
  v_cancelled timestamptz;
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if not public.owns_event(p_event) then raise exception 'not_found'; end if;
  select * into v_b from public.bookings where event_id = p_event and entry_code = v_code and status = 'confirmed' for update;
  if not found then return jsonb_build_object('result', 'not_found', 'code', v_code); end if;
  select sum(qty) into v_qty from public.booking_items where booking_id = v_b.id;
  select starts_at, cancelled_at into v_start, v_cancelled from public.sessions where id = v_b.session_id;
  if v_cancelled is not null then return jsonb_build_object('result', 'date_cancelled', 'code', v_code, 'name', v_b.guest_name, 'starts_at', v_start); end if;
  if now() < v_start - interval '12 hours' or now() > v_start + interval '24 hours' then
    return jsonb_build_object('result', 'wrong_day', 'code', v_code, 'name', v_b.guest_name, 'starts_at', v_start);
  end if;
  if v_b.checked_in_count >= v_qty then
    return jsonb_build_object('result', 'already', 'code', v_code, 'name', v_b.guest_name, 'qty', v_qty,
      'checked_in', v_b.checked_in_count, 'checked_in_at', v_b.checked_in_at);
  end if;
  update public.bookings set checked_in_count = least(v_qty, v_b.checked_in_count + greatest(1, coalesce(p_people, v_qty - v_b.checked_in_count))),
    checked_in_at = now()
  where id = v_b.id returning * into v_b;
  return jsonb_build_object('result', 'ok', 'code', v_code, 'name', v_b.guest_name, 'qty', v_qty,
    'checked_in', v_b.checked_in_count, 'checked_in_at', v_b.checked_in_at, 'starts_at', v_start);
end;
$$;

create function public.undo_check_in(p_booking uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.bookings b set checked_in_count = 0, checked_in_at = null
  where b.id = p_booking and public.owns_event(b.event_id);
  if not found then raise exception 'not_found'; end if;
end;
$$;

revoke execute on function public.slugify(text), public.host_events(), public.host_event(uuid), public.save_event(uuid, jsonb),
  public.cancel_date(uuid), public.host_guest_list(uuid), public.check_in(uuid, text, int), public.undo_check_in(uuid) from public, anon;

grant execute on function public.host_events(), public.host_event(uuid), public.save_event(uuid, jsonb), public.cancel_date(uuid),
  public.host_guest_list(uuid), public.check_in(uuid, text, int), public.undo_check_in(uuid) to authenticated;
