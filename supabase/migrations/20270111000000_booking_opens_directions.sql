-- New event form (decided 2026-12-12).
--   events.booking_opens_at: when guests can start booking, separate from the event's own date. Null = as soon as it is on
--     sale. Every booking takes a hold first (place_hold), so a trigger on holds refuses early bookings (not_open_yet).
--     Until then the event page shows the opening time (event_detail, event_preview: booking_opens_at).
--   event_secrets.directions: landmark or how to reach. Like the address, shown only on confirmed tickets and in their emails.
--   save_event_form(): save_event_phased() plus these two, in one transaction, so an event never goes on sale early.
-- event_detail, event_preview, my_bookings and queue_booking_email are unchanged otherwise.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

alter table public.events add column booking_opens_at timestamptz;

alter table public.event_secrets add column directions text not null default '' check (length(directions) <= 200);

create function public.check_booking_open() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.sessions s join public.events e on e.id = s.event_id
             where s.id = new.session_id and e.booking_opens_at > now()) then
    raise exception 'not_open_yet';
  end if;
  return new;
end;
$$;

revoke execute on function public.check_booking_open() from public, anon, authenticated;

create trigger holds_booking_open before insert on public.holds
  for each row execute function public.check_booking_open();

-- The editor's save. p.booking_opens_at ('' = as soon as it is on sale) and p.directions; left as they are when not sent.
create function public.save_event_form(p_event uuid, p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_id uuid := public.save_event_phased(p_event, p);
  v_opens timestamptz;
begin
  if p ? 'booking_opens_at' then
    v_opens := nullif(p ->> 'booking_opens_at', '')::timestamptz;
    update public.events set booking_opens_at = v_opens where id = v_id;
  else
    select booking_opens_at into v_opens from public.events where id = v_id;
  end if;
  if v_opens > now() then
    if exists (select 1 from public.sessions s where s.event_id = v_id and s.cancelled_at is null)
       and not exists (select 1 from public.sessions s where s.event_id = v_id and s.cancelled_at is null and s.starts_at > v_opens) then
      raise exception 'bad_booking_open';
    end if;
    -- a phase that ends before booking opens could never be bought
    if exists (select 1 from public.tiers t where t.event_id = v_id and t.ends_at > now() and t.ends_at <= v_opens) then
      raise exception 'phase_before_open';
    end if;
  end if;
  if p ? 'directions' then
    update public.event_secrets set directions = left(trim(coalesce(p ->> 'directions', '')), 200) where event_id = v_id;
  end if;
  return v_id;
end;
$$;

revoke execute on function public.save_event_form(uuid, jsonb) from public, anon;

grant execute on function public.save_event_form(uuid, jsonb) to authenticated;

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
    'booking_opens_at', v_e.booking_opens_at,
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'starts_at', s.starts_at, 'capacity', s.capacity,
        'left', public.seats_left(s.id), 'sales_end', s.starts_at + make_interval(mins => v_e.late_booking_min),
        'phases', public.phase_state(s.id)) order by s.starts_at)
      from public.sessions s where s.event_id = v_e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => v_e.late_booking_min) > now()), '[]'::jsonb),
    'tiers', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price_paise', t.price_paise, 'note', t.note)
        order by t.sort, t.price_paise) from public.tiers t where t.event_id = v_e.id), '[]'::jsonb));
end;
$$;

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
    'booking_opens_at', v_e.booking_opens_at,
    'sessions', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'starts_at', s.starts_at, 'capacity', s.capacity,
        'left', public.seats_left(s.id), 'sales_end', s.starts_at + make_interval(mins => v_e.late_booking_min),
        'phases', public.phase_state(s.id)) order by s.starts_at)
      from public.sessions s where s.event_id = v_e.id and s.cancelled_at is null and s.starts_at + make_interval(mins => v_e.late_booking_min) > now()), '[]'::jsonb),
    'tiers', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price_paise', t.price_paise, 'note', t.note)
        order by t.sort, t.price_paise) from public.tiers t where t.event_id = v_e.id), '[]'::jsonb));
end;
$$;

create or replace function public.my_bookings(p_booking uuid default null) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x ->> 'starts_at' desc), '[]'::jsonb) from (
    select jsonb_build_object(
      'id', b.id, 'entry_code', case when b.status = 'confirmed' then b.entry_code end,
      'state', case when b.status = 'pending' and h.expires_at > now() then 'awaiting_payment'
                    when b.status = 'pending' then 'expired'
                    when b.status = 'cancelled' and b.paid_at is not null then 'refund_due'
                    else b.status::text end,
      'hold_expires_at', case when b.status = 'pending' then h.expires_at end,
      'ticket_paise', b.ticket_paise, 'fee_paise', b.fee_paise, 'total_paise', b.total_paise,
      'answers', b.answers, 'created_at', b.created_at,
      'event', jsonb_build_object('id', e.id, 'title', e.title, 'slug', e.slug, 'code', e.code, 'privacy', e.privacy,
        'kind', e.kind, 'colors', to_jsonb(e.colors), 'area', e.area, 'city', e.city, 'host_name', hs.public_name,
        'venue', case when e.venue_is_private and b.status <> 'confirmed' then e.area else e.venue_name end,
        'address', case when b.status = 'confirmed' then sec.full_address end,
        'directions', case when b.status = 'confirmed' then sec.directions end,
        'questions', e.guest_questions),
      'starts_at', s.starts_at, 'duration_min', e.duration_min, 'session_cancelled', s.cancelled_at is not null,
      'can_rate', b.status = 'confirmed' and b.checked_in_count > 0 and s.cancelled_at is null and now() >= s.starts_at
                  and now() <= s.starts_at + make_interval(days => public.setting_int('rating_days')),
      'rating', (select jsonb_build_object('stars', x.stars, 'tags', to_jsonb(x.tags), 'review', x.review, 'host_reply', x.host_reply)
                 from public.ratings x where x.booking_id = b.id),
      'items', (select jsonb_agg(jsonb_build_object('name', t.name, 'qty', bi.qty, 'unit_paise', bi.unit_paise) order by t.sort)
                from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id)
    ) as x
    from public.bookings b
    join public.events e on e.id = b.event_id
    join public.hosts hs on hs.id = e.host_id
    join public.sessions s on s.id = b.session_id
    left join public.holds h on h.id = b.hold_id
    left join public.event_secrets sec on sec.event_id = e.id
    where b.user_id = auth.uid() and (p_booking is null or b.id = p_booking)
  ) q;
$$;

create or replace function public.queue_booking_email(p_booking uuid, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_site text;
  v_when text;
  v_where text;
  v_lines text[];
  v_subject text;
  v_intro text;
  v_id bigint;
begin
  select b.entry_code, b.total_paise, b.ticket_paise, b.fee_paise, coalesce(nullif(b.guest_email, ''), p.email) as email,
         coalesce(nullif(split_part(trim(coalesce(b.guest_name, p.full_name, '')), ' ', 1), ''), 'there') as first_name,
         e.title, e.venue_name, e.area, e.city, sec.full_address, sec.directions, sec.map_link, s.starts_at,
         (select string_agg(bi.qty || ' × ' || t.name, ', ' order by t.sort) from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id) as items
    into r
  from public.bookings b
  join public.events e on e.id = b.event_id
  join public.sessions s on s.id = b.session_id
  left join public.profiles p on p.id = b.user_id
  left join public.event_secrets sec on sec.event_id = e.id
  where b.id = p_booking;
  if not found or coalesce(r.email, '') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or r.email ~* '\.invalid$' then return; end if;
  select site_url into v_site from public.app_settings limit 1;
  v_when := to_char(r.starts_at at time zone 'Asia/Kolkata', 'FMDay, FMDD FMMonth YYYY, FMHH12:MI AM');
  v_where := concat_ws(', ',
    case when position(lower(trim(coalesce(r.venue_name, ''))) in lower(coalesce(r.full_address, ''))) = 0 or trim(coalesce(r.full_address, '')) = '' then nullif(trim(r.venue_name), '') end,
    nullif(trim(r.full_address), ''),
    case when position(lower(trim(coalesce(r.area, ''))) in lower(concat_ws(', ', r.venue_name, r.full_address))) = 0 then nullif(trim(r.area), '') end,
    case when position(lower(trim(r.city)) in lower(concat_ws(', ', r.venue_name, r.full_address))) = 0 then r.city end);
  if p_kind = 'confirmed' then
    v_subject := 'Your ticket: ' || r.title;
    v_intro := 'You are booked. Show the QR code or entry code at the door.';
  elsif p_kind = 'reminder' then
    v_subject := 'Tomorrow: ' || r.title;
    v_intro := 'A reminder that your event is tomorrow. Show the QR code or entry code at the door.';
  else
    v_subject := 'Called off: ' || r.title || ', ' || to_char(r.starts_at at time zone 'Asia/Kolkata', 'FMDD FMMon');
    v_intro := 'Sorry, the host has called off this date, so your booking is cancelled. Nothing more to do on your side.';
  end if;
  v_lines := array['Event: ' || r.title, 'When: ' || v_when, 'Where: ' || v_where];
  if p_kind <> 'cancelled' then
    if coalesce(r.directions, '') <> '' then v_lines := v_lines || ('How to reach: ' || r.directions); end if;
    if coalesce(r.map_link, '') <> '' then v_lines := v_lines || ('Map: ' || r.map_link); end if;
    v_lines := v_lines || ('Tickets: ' || coalesce(r.items, '')) || ('Entry code: ' || r.entry_code);
    if r.total_paise > 0 then
      v_lines := v_lines || ('Paid: ₹' || to_char(r.total_paise / 100.0, 'FM9999990.00') || ' (tickets ₹' || to_char(r.ticket_paise / 100.0, 'FM9999990.00')
        || ' + convenience fee ₹' || to_char(r.fee_paise / 100.0, 'FM9999990.00') || ')');
    end if;
  end if;
  insert into public.email_outbox (booking_id, kind, to_email, subject, body_text, body_html)
  values (p_booking, p_kind, r.email, v_subject,
    'Hi ' || r.first_name || ',' || chr(10) || chr(10) || v_intro || chr(10) || chr(10) || array_to_string(v_lines, chr(10)) || chr(10) || chr(10)
      || 'Your bookings: ' || v_site || '/bookings' || chr(10) || chr(10) || 'Tickkut',
    '<div style="font-family:Arial,sans-serif;font-size:15px;line-height:1.5;color:#1f1f1f">'
      || '<p>Hi ' || html_escape(r.first_name) || ',</p><p>' || html_escape(v_intro) || '</p>'
      || case when p_kind <> 'cancelled' then '<p style="margin:12px 0 4px"><img src="' || html_escape(v_site) || '/q/' || html_escape(r.entry_code) || '.png" width="180" height="180" alt="QR code for entry code ' || html_escape(r.entry_code) || '" style="display:block;border:0"></p>'
        || '<p style="font-size:26px;font-weight:bold;letter-spacing:3px;margin:4px 0 12px">' || html_escape(r.entry_code) || '</p>' else '' end
      || '<p>' || (select string_agg(html_escape(l), '<br>') from unnest(v_lines) l) || '</p>'
      || '<p><a href="' || html_escape(v_site) || '/bookings" style="color:#e11d48">See your bookings</a></p><p>Tickkut</p></div>')
  on conflict (booking_id, kind) do nothing
  returning id into v_id;
  if v_id is not null then perform public.send_outbox_email(v_id); end if;
end;
$$;
