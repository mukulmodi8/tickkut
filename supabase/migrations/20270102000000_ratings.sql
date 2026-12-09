-- Guest ratings (phase 6; the ratings table, rating_days and rating_min_show are in init).
-- 1. rate_booking(): a guest rates their own booking, only if the host checked them in at the door, from the start of
--    the date until rating_days (14) after it: 1 to 5 stars, up to 4 quick tags (rating_tags()), an optional review.
--    The name shown is "Priya S.". Rating again inside the window changes it.
-- 2. my_bookings() as in 20261208000000_payments.sql, plus can_rate and the guest's own rating.
-- 3. Hosts: host_ratings() lists every rating of their events with the score; host_reply_rating() adds one public reply;
--    host_report_rating() asks Tickkut to look at one. Hosts can never hide or delete a rating.
-- 4. host_reviews(): a host's visible ratings for their public page. The score itself is in host_cards (from init).
-- 5. Owner: admin_ratings() and admin_set_rating_hidden() (logged); hidden ratings stop counting.
-- 6. Email "rate": the day after a date, queue_reminders() (already run each evening by pg_cron) also asks each
--    checked-in guest who has not rated yet, once (queue_rating_email()).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

alter table public.ratings add column updated_at timestamptz not null default now(),
  add column replied_at timestamptz,
  add column reported_at timestamptz;

alter table public.email_outbox drop constraint email_outbox_kind_check;

alter table public.email_outbox add constraint email_outbox_kind_check check (kind in ('confirmed', 'reminder', 'cancelled', 'rate'));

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

-- The quick tags a guest can tick (up to 4) when rating.
create function public.rating_tags() returns text[]
language sql immutable set search_path = public as $$
  select array['Well organised', 'Friendly host', 'Learned a lot', 'Great venue', 'Worth the price', 'Would go again'];
$$;

-- A guest rates a booking: only their own, only if the host checked them in at the door, from the start of the date
-- until rating_days after it. Rating again inside the window changes their rating (the host's reply stays).
create function public.rate_booking(p_booking uuid, p_stars int, p_tags text[] default '{}', p_review text default '') returns void
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  r record;
  v_tags text[];
  v_review text := trim(coalesce(p_review, ''));
  v_name text;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  select b.id, b.event_id, b.status, b.checked_in_count, s.starts_at, s.cancelled_at, e.host_id, p.full_name into r
  from public.bookings b
  join public.sessions s on s.id = b.session_id
  join public.events e on e.id = b.event_id
  left join public.profiles p on p.id = b.user_id
  where b.id = p_booking and b.user_id = v_user;
  if not found then raise exception 'not_found'; end if;
  if r.status <> 'confirmed' or r.checked_in_count < 1 or r.cancelled_at is not null then raise exception 'not_attended'; end if;
  if now() < r.starts_at then raise exception 'too_early'; end if;
  if now() > r.starts_at + make_interval(days => public.setting_int('rating_days')) then raise exception 'rating_closed'; end if;
  if p_stars is null or p_stars not between 1 and 5 then raise exception 'bad_stars'; end if;
  select coalesce(array_agg(distinct t order by t), '{}') into v_tags from unnest(coalesce(p_tags, '{}')) t;
  if cardinality(v_tags) > 4 or not (v_tags <@ public.rating_tags()) then raise exception 'bad_tags'; end if;
  if char_length(v_review) > 500 then raise exception 'too_long'; end if;
  -- shown as "Priya S.": first name and the first letter of the last name, never the full name
  v_name := split_part(regexp_replace(trim(coalesce(r.full_name, '')), '\s+', ' ', 'g'), ' ', 1);
  if v_name = '' then v_name := 'Guest';
  elsif position(' ' in trim(r.full_name)) > 0 then
    v_name := v_name || ' ' || upper(left(regexp_replace(trim(r.full_name), '^.*\s', ''), 1)) || '.';
  end if;
  insert into public.ratings (booking_id, event_id, host_id, user_id, display_name, stars, tags, review)
  values (p_booking, r.event_id, r.host_id, v_user, left(v_name, 40), p_stars, v_tags, v_review)
  on conflict (booking_id) do update set stars = excluded.stars, tags = excluded.tags, review = excluded.review,
    display_name = excluded.display_name, updated_at = now();
end;
$$;

-- The host's public reply under a rating of one of their events (they can change it; an empty reply removes it).
create function public.host_reply_rating(p_rating uuid, p_reply text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_reply text := nullif(trim(coalesce(p_reply, '')), '');
begin
  if char_length(coalesce(v_reply, '')) > 500 then raise exception 'too_long'; end if;
  update public.ratings set host_reply = v_reply, replied_at = case when v_reply is null then null else now() end
  where id = p_rating and host_id = public.my_host_id();
  if not found then raise exception 'not_found'; end if;
end;
$$;

-- The host asks Tickkut to look at a rating (abuse, a fake, personal details). Only the owner can hide it.
create function public.host_report_rating(p_rating uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.ratings set reported_at = coalesce(reported_at, now())
  where id = p_rating and host_id = public.my_host_id();
  if not found then raise exception 'not_found'; end if;
end;
$$;

-- Every rating of the signed-in host's events, newest first, with the score (hidden ones too, marked).
create function public.host_ratings() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'avg', (select round(avg(x.stars), 1) from public.ratings x where x.host_id = h.id and not x.hidden),
    'count', (select count(*) from public.ratings x where x.host_id = h.id and not x.hidden),
    'min_show', (select rating_min_show from public.app_settings limit 1),
    'ratings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'display_name', x.display_name, 'stars', x.stars, 'tags', to_jsonb(x.tags), 'review', x.review,
        'host_reply', x.host_reply, 'hidden', x.hidden, 'reported', x.reported_at is not null, 'created_at', x.created_at,
        'event_title', e.title, 'starts_at', s.starts_at) order by x.created_at desc)
      from public.ratings x join public.events e on e.id = x.event_id
      join public.bookings b on b.id = x.booking_id join public.sessions s on s.id = b.session_id
      where x.host_id = h.id), '[]'::jsonb))
  from public.hosts h where h.id = public.my_host_id();
$$;

-- A host's visible ratings for their public page (approved hosts only), newest first.
create function public.host_reviews(p_slug text, p_limit int default 30) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_agg(jsonb_build_object(
      'id', q.id, 'display_name', q.display_name, 'stars', q.stars, 'tags', to_jsonb(q.tags), 'review', q.review,
      'host_reply', q.host_reply, 'created_at', q.created_at, 'event_title', q.title) order by q.created_at desc)
    from (select x.*, e.title from public.ratings x join public.hosts h on h.id = x.host_id join public.events e on e.id = x.event_id
          where h.slug = p_slug and h.status = 'approved' and not x.hidden
          order by x.created_at desc limit least(greatest(coalesce(p_limit, 30), 1), 100)) q), '[]'::jsonb);
$$;

-- Owner: ratings the hosts reported first, then the newest.
create function public.admin_ratings() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((select jsonb_agg(to_jsonb(q) order by q.reported_at is null, q.reported_at desc, q.created_at desc) from (
    select x.id, x.display_name, x.stars, x.tags, x.review, x.host_reply, x.hidden, x.reported_at, x.created_at,
      e.title as event_title, e.code as event_code, h.public_name as host_name
    from public.ratings x join public.events e on e.id = x.event_id join public.hosts h on h.id = x.host_id
    order by x.reported_at is null, x.reported_at desc, x.created_at desc limit 200) q), '[]'::jsonb);
end;
$$;

-- Owner: hide a rating (it stops counting and showing) or show it again. Clears the host's report either way.
create function public.admin_set_rating_hidden(p_id uuid, p_hidden boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  update public.ratings set hidden = coalesce(p_hidden, false), reported_at = null where id = p_id;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note(case when p_hidden then 'rating_hidden' else 'rating_shown' end, p_id::text);
end;
$$;

-- "rate": the day after a date, one email to each guest who was checked in and has not rated yet.
create function public.queue_rating_email(p_booking uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_site text;
  v_link text;
  v_id bigint;
begin
  select coalesce(nullif(b.guest_email, ''), p.email) as email,
         coalesce(nullif(split_part(trim(coalesce(b.guest_name, p.full_name, '')), ' ', 1), ''), 'there') as first_name,
         e.title, hs.public_name as host_name
    into r
  from public.bookings b
  join public.events e on e.id = b.event_id
  join public.hosts hs on hs.id = e.host_id
  left join public.profiles p on p.id = b.user_id
  where b.id = p_booking and b.status = 'confirmed' and b.checked_in_count > 0
    and not exists (select 1 from public.ratings x where x.booking_id = b.id);
  if not found or coalesce(r.email, '') !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or r.email ~* '\.invalid$' then return; end if;
  select site_url into v_site from public.app_settings limit 1;
  v_link := v_site || '/bookings#rate-' || p_booking;
  insert into public.email_outbox (booking_id, kind, to_email, subject, body_text, body_html)
  values (p_booking, 'rate', r.email, 'How was ' || r.title || '?',
    'Hi ' || r.first_name || ',' || chr(10) || chr(10) || 'Thanks for coming to ' || r.title || ' by ' || r.host_name || '.' || chr(10)
      || 'How was it? Rating takes a few seconds and helps others find good hosts:' || chr(10) || v_link || chr(10) || chr(10) || 'Tickkut',
    '<div style="font-family:Arial,sans-serif;font-size:15px;line-height:1.5;color:#1f1f1f">'
      || '<p>Hi ' || html_escape(r.first_name) || ',</p><p>Thanks for coming to <b>' || html_escape(r.title) || '</b> by ' || html_escape(r.host_name) || '.</p>'
      || '<p>How was it? Rating takes a few seconds and helps others find good hosts.</p>'
      || '<p><a href="' || html_escape(v_link) || '" style="display:inline-block;background:#e11d48;color:#ffffff;text-decoration:none;font-weight:bold;padding:10px 18px;border-radius:8px">Rate this event</a></p>'
      || '<p>Tickkut</p></div>')
  on conflict (booking_id, kind) do nothing
  returning id into v_id;
  if v_id is not null then perform public.send_outbox_email(v_id); end if;
end;
$$;

-- Same as 20261218000000_booking_emails.sql, plus the "rate" emails for dates that were yesterday (India time).
create or replace function public.queue_reminders() returns int
language plpgsql security definer set search_path = public as $$
declare
  v_n int := 0;
  v_b uuid;
begin
  for v_b in
    select b.id from public.bookings b join public.sessions s on s.id = b.session_id
    where b.status = 'confirmed' and s.cancelled_at is null
      and (s.starts_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date + 1
      and not exists (select 1 from public.email_outbox o where o.booking_id = b.id and o.kind = 'reminder')
  loop
    perform public.queue_booking_email(v_b, 'reminder');
    v_n := v_n + 1;
  end loop;
  for v_b in
    select b.id from public.bookings b join public.sessions s on s.id = b.session_id
    where b.status = 'confirmed' and b.checked_in_count > 0 and s.cancelled_at is null
      and (s.starts_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date - 1
      and not exists (select 1 from public.ratings x where x.booking_id = b.id)
      and not exists (select 1 from public.email_outbox o where o.booking_id = b.id and o.kind = 'rate')
  loop
    perform public.queue_rating_email(v_b);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

revoke execute on function public.rating_tags(), public.rate_booking(uuid, int, text[], text), public.host_reply_rating(uuid, text),
  public.host_report_rating(uuid), public.host_ratings(), public.host_reviews(text, int), public.admin_ratings(),
  public.admin_set_rating_hidden(uuid, boolean), public.queue_rating_email(uuid) from public, anon, authenticated;

grant execute on function public.rate_booking(uuid, int, text[], text), public.host_reply_rating(uuid, text),
  public.host_report_rating(uuid), public.host_ratings(), public.admin_ratings(), public.admin_set_rating_hidden(uuid, boolean)
  to authenticated;

grant execute on function public.rating_tags(), public.host_reviews(text, int) to anon, authenticated;
