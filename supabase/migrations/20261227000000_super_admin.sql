-- Super admin (decided 2026-12-09): the owner page /admin grows from "approve hosts" to running the whole site.
-- Only profiles.is_owner = true can use these functions; each one checks public.is_owner() first.
-- What the owner can do: see counts; edit hosts (text, city, Instagram, contact phone) and their status; edit, hide or
-- cancel events and call off dates (guests get the usual "called off" email; paid tickets become "refund due");
-- search bookings, cancel them, record a refund, change or remove the guest's phone, resend an email; search people,
-- change or remove their saved booking number, make or remove owners; handle enquiries and reports; add, rename,
-- reorder, hide or delete unused categories; change app_settings within safe ranges; retry failed emails;
-- remove the sample data once.
-- On purpose NOT possible: raw SQL, deleting people, hosts, events or bookings (only pause, hide, cancel), moving
-- money (refunds are made in the Razorpay dashboard, the owner only records them), changing amounts, entry codes,
-- sign-in emails or phones, reading secrets or invite codes, removing the last owner, editing the admin log.
-- Every change writes a row in admin_log: what, which row, which fields. Phone numbers are never written to the log.
-- Also: categories can be renamed (events follow) and hidden; two advisor warnings (search_path) are fixed.
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

-- ============ admin log ============

create table public.admin_log (
  id bigint generated always as identity primary key,
  actor_id uuid references public.profiles (id) on delete set null,
  action text not null,
  target text not null default '',
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index admin_log_created on public.admin_log (created_at desc);

alter table public.admin_log enable row level security;

revoke all on public.admin_log from public, anon, authenticated;

-- Writes one log row. Only the admin functions below call it (nobody else may execute it).
create function public.admin_note(p_action text, p_target text, p_details jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  insert into public.admin_log (actor_id, action, target, details) values (auth.uid(), p_action, coalesce(p_target, ''), coalesce(p_details, '{}'::jsonb));
end;
$$;

-- Indian mobile as +91XXXXXXXXXX; '' or null gives null (= remove). Anything else: bad_phone.
create function public.admin_clean_phone(p text) returns text
language plpgsql immutable set search_path = public as $$
declare
  v text := regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g');
begin
  if v = '' then return null; end if;
  if length(v) = 12 and v like '91%' then v := substr(v, 3); end if;
  if length(v) = 11 and v like '0%' then v := substr(v, 2); end if;
  if v !~ '^[6-9][0-9]{9}$' then raise exception 'bad_phone'; end if;
  return '+91' || v;
end;
$$;

-- The latest admin changes, newest first, with who made them.
create function public.admin_log_list(p_limit int default 200) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((select jsonb_agg(x order by x.id desc) from (
    select l.id, l.action, l.target, l.details, l.created_at, coalesce(nullif(p.full_name, ''), p.email, 'Removed account') as actor
    from public.admin_log l left join public.profiles p on p.id = l.actor_id
    order by l.id desc limit least(greatest(coalesce(p_limit, 200), 1), 500)) x), '[]'::jsonb);
end;
$$;

-- ============ overview ============

create function public.admin_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return jsonb_build_object(
    'hosts', (select jsonb_build_object('pending', count(*) filter (where status = 'pending'), 'approved', count(*) filter (where status = 'approved'),
        'paused', count(*) filter (where status = 'paused'), 'closed', count(*) filter (where status = 'closed')) from public.hosts),
    'events', (select jsonb_build_object('live', count(*) filter (where public.event_is_live(id)), 'draft', count(*) filter (where status = 'draft'),
        'coming_soon', count(*) filter (where status = 'coming_soon'), 'published', count(*) filter (where status = 'published'),
        'cancelled', count(*) filter (where status = 'cancelled'), 'ended', count(*) filter (where status = 'ended')) from public.events),
    'bookings', (select jsonb_build_object('confirmed', count(*) filter (where status = 'confirmed'), 'pending', count(*) filter (where status = 'pending'),
        'cancelled', count(*) filter (where status = 'cancelled' and paid_at is null),
        'refund_due', count(*) filter (where status = 'cancelled' and paid_at is not null),
        'refunded', count(*) filter (where status = 'refunded'),
        'ticket_paise', coalesce(sum(ticket_paise) filter (where status = 'confirmed'), 0),
        'fee_paise', coalesce(sum(fee_paise) filter (where status = 'confirmed'), 0),
        'refunded_paise', coalesce(sum(refunded_paise), 0),
        'refund_due_paise', coalesce(sum(total_paise) filter (where status = 'cancelled' and paid_at is not null), 0)) from public.bookings),
    'tickets', coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id where b.status = 'confirmed'), 0),
    'emails', (select jsonb_build_object('sent', count(*) filter (where sent_at is not null),
        'skipped', count(*) filter (where sent_at is null and status_code = 0),
        'failed', count(*) filter (where sent_at is null and coalesce(status_code, -1) <> 0 and (tries >= 3 or created_at < now() - interval '2 days')),
        'waiting', count(*) filter (where sent_at is null and coalesce(status_code, -1) <> 0 and tries < 3 and created_at >= now() - interval '2 days'))
      from public.email_outbox),
    'people', (select count(*) from public.profiles),
    'owners', (select count(*) from public.profiles where is_owner),
    'enquiries_open', (select count(*) from public.enquiries where handled_at is null),
    'reports_open', (select count(*) from public.reports where status = 'open'),
    'sample', (select jsonb_build_object('hosts', count(*)) from public.hosts h join public.profiles p on p.id = h.profile_id
               where p.email like '%@sample.tickkut.invalid'));
end;
$$;

-- ============ hosts ============

-- As in 20261222000000_audit_fixes_2.sql, plus instagram, the typed contact phone on its own and a sample flag.
create or replace function public.admin_hosts() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when public.is_owner() then coalesce((
    select jsonb_agg(x.j order by x.pending desc, case when x.pending then x.created_at end asc, x.created_at desc)
    from (
      select h.status = 'pending' as pending, h.created_at, jsonb_build_object(
        'id', h.id, 'slug', h.slug, 'name', h.public_name, 'city', h.city, 'about', h.about, 'status', h.status,
        'created_at', h.created_at, 'verified_at', h.verified_at, 'instagram', h.instagram,
        'phone', coalesce(c.phone, p.phone), 'contact_phone', c.phone, 'email', p.email, 'account_name', p.full_name,
        'sample', coalesce(p.email like '%@sample.tickkut.invalid', false),
        'events', coalesce((select jsonb_agg(jsonb_build_object('title', e.title, 'slug', e.slug, 'code', e.code, 'status', e.status) order by e.created_at desc)
                            from public.events e where e.host_id = h.id), '[]'::jsonb)) as j
      from public.hosts h
      join public.profiles p on p.id = h.profile_id
      left join public.host_contacts c on c.host_id = h.id
      order by h.status = 'pending' desc, h.created_at desc
      limit 300
    ) x), '[]'::jsonb) end;
$$;

-- As in 20261221000000_owner_admin.sql, plus a log row.
create or replace function public.admin_set_host_status(p_host uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_old public.host_status;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if p_status not in ('approved', 'paused', 'closed', 'pending') then raise exception 'bad_status'; end if;
  select status into v_old from public.hosts where id = p_host for update;
  if not found then raise exception 'not_found'; end if;
  update public.hosts set status = p_status::public.host_status,
    verified_at = case when p_status = 'approved' then coalesce(verified_at, now()) else verified_at end
  where id = p_host;
  perform public.admin_note('host_status', p_host::text, jsonb_build_object('from', v_old, 'to', p_status));
end;
$$;

-- Edits a host. p: any of name, about, city, instagram ('' = remove), phone (the contact phone; '' = remove).
create function public.admin_update_host(p_host uuid, p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_h public.hosts%rowtype;
  v_ig text;
  v_phone text;
  v_changed text[] := '{}';
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  select * into v_h from public.hosts where id = p_host for update;
  if not found then raise exception 'not_found'; end if;
  if p ? 'name' then
    if coalesce(length(trim(p ->> 'name')), 0) not between 2 and 60 then raise exception 'bad_name'; end if;
    if trim(p ->> 'name') is distinct from v_h.public_name then v_h.public_name := trim(p ->> 'name'); v_changed := v_changed || 'name'::text; end if;
  end if;
  if p ? 'about' then
    if length(coalesce(p ->> 'about', '')) > 1000 then raise exception 'too_long'; end if;
    if trim(coalesce(p ->> 'about', '')) is distinct from v_h.about then v_h.about := trim(coalesce(p ->> 'about', '')); v_changed := v_changed || 'about'::text; end if;
  end if;
  if p ? 'city' then
    if not exists (select 1 from public.cities c where c.name = p ->> 'city') then raise exception 'bad_city'; end if;
    if p ->> 'city' is distinct from v_h.city then v_h.city := p ->> 'city'; v_changed := v_changed || 'city'::text; end if;
  end if;
  if p ? 'instagram' then
    v_ig := nullif(lower(regexp_replace(trim(coalesce(p ->> 'instagram', '')), '^(https?://(www\.)?instagram\.com/|@)', '')), '');
    v_ig := rtrim(v_ig, '/');
    if v_ig is not null and v_ig !~ '^[a-z0-9._]{1,30}$' then raise exception 'bad_instagram'; end if;
    if v_ig is distinct from v_h.instagram then v_h.instagram := v_ig; v_changed := v_changed || 'instagram'::text; end if;
  end if;
  update public.hosts set public_name = v_h.public_name, about = v_h.about, city = v_h.city, instagram = v_h.instagram where id = p_host;
  if p ? 'phone' then
    v_phone := public.admin_clean_phone(p ->> 'phone');
    if v_phone is null then
      delete from public.host_contacts where host_id = p_host;
      if found then v_changed := v_changed || 'phone removed'::text; end if;
    elsif v_phone is distinct from (select phone from public.host_contacts where host_id = p_host) then
      insert into public.host_contacts (host_id, phone) values (p_host, v_phone)
      on conflict (host_id) do update set phone = excluded.phone;
      v_changed := v_changed || 'phone changed'::text;
    end if;
  end if;
  if cardinality(v_changed) > 0 then
    perform public.admin_note('host_edit', p_host::text, jsonb_build_object('fields', to_jsonb(v_changed)));
  end if;
end;
$$;

-- ============ events ============

-- Every event (newest first, up to 200), or those whose title, host or code matches p_q. With dates and seats sold.
create function public.admin_events(p_q text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_q text := nullif(trim(coalesce(p_q, '')), '');
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select e.id, e.code, e.slug, e.title, e.tagline, e.about, e.kind, e.category, e.city, e.area, e.venue_name, e.status, e.privacy,
      e.created_at, public.event_is_live(e.id) as live, h.public_name as host_name, h.status as host_status,
      coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'starts_at', s.starts_at, 'capacity', s.capacity,
          'cancelled', s.cancelled_at is not null,
          'sold', coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                            where b.session_id = s.id and b.status = 'confirmed'), 0),
          'paid', (select count(*) from public.bookings b where b.session_id = s.id and b.status = 'confirmed' and b.paid_at is not null))
          order by s.starts_at) from public.sessions s where s.event_id = e.id), '[]'::jsonb) as sessions,
      (select count(*) from public.bookings b where b.event_id = e.id and b.status in ('pending', 'confirmed')) as active_bookings
    from public.events e join public.hosts h on h.id = e.host_id
    where v_q is null or e.title ilike '%' || v_q || '%' or h.public_name ilike '%' || v_q || '%' or e.code = lower(v_q)
    order by e.created_at desc limit 200) x), '[]'::jsonb);
end;
$$;

-- Edits an event's words. p: any of title, tagline, about, category (same kind), area, venue_name.
create function public.admin_update_event(p_event uuid, p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_e public.events%rowtype;
  v_changed text[] := '{}';
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  select * into v_e from public.events where id = p_event for update;
  if not found then raise exception 'not_found'; end if;
  if p ? 'title' then
    if coalesce(length(regexp_replace(trim(p ->> 'title'), '\s+', ' ', 'g')), 0) not between 3 and 90 then raise exception 'bad_title'; end if;
    if regexp_replace(trim(p ->> 'title'), '\s+', ' ', 'g') <> v_e.title then v_e.title := regexp_replace(trim(p ->> 'title'), '\s+', ' ', 'g'); v_changed := v_changed || 'title'::text; end if;
  end if;
  if p ? 'tagline' then
    if length(trim(coalesce(p ->> 'tagline', ''))) > 140 then raise exception 'too_long'; end if;
    if trim(coalesce(p ->> 'tagline', '')) <> v_e.tagline then v_e.tagline := trim(coalesce(p ->> 'tagline', '')); v_changed := v_changed || 'tagline'::text; end if;
  end if;
  if p ? 'about' then
    if length(trim(coalesce(p ->> 'about', ''))) > 4000 then raise exception 'too_long'; end if;
    if trim(coalesce(p ->> 'about', '')) <> v_e.about then v_e.about := trim(coalesce(p ->> 'about', '')); v_changed := v_changed || 'about'::text; end if;
  end if;
  if p ? 'category' then
    if not exists (select 1 from public.categories c where c.name = p ->> 'category' and c.kind = v_e.kind) then raise exception 'bad_category'; end if;
    if p ->> 'category' <> v_e.category then v_e.category := p ->> 'category'; v_changed := v_changed || 'category'::text; end if;
  end if;
  if p ? 'area' then
    if coalesce(length(trim(p ->> 'area')), 0) not between 2 and 60 then raise exception 'bad_place'; end if;
    if trim(p ->> 'area') <> v_e.area then v_e.area := trim(p ->> 'area'); v_changed := v_changed || 'area'::text; end if;
  end if;
  if p ? 'venue_name' then
    if length(trim(coalesce(p ->> 'venue_name', ''))) > 80 then raise exception 'bad_place'; end if;
    if trim(coalesce(p ->> 'venue_name', '')) <> v_e.venue_name then v_e.venue_name := trim(coalesce(p ->> 'venue_name', '')); v_changed := v_changed || 'venue_name'::text; end if;
  end if;
  if cardinality(v_changed) = 0 then return; end if;
  update public.events set title = v_e.title, tagline = v_e.tagline, about = v_e.about, category = v_e.category, area = v_e.area,
    venue_name = v_e.venue_name
  where id = p_event;
  perform public.admin_note('event_edit', p_event::text, jsonb_build_object('fields', to_jsonb(v_changed)));
end;
$$;

-- Calls off one date as the owner. Like the host's cancel_date(), but dates with paid tickets may be called off too:
-- those bookings become "refund due" (refund them in Razorpay, then mark them refunded). Guests with a ticket get the
-- usual "called off" email (sessions_cancelled_email). Returns how many paid bookings now need a refund.
create function public.admin_cancel_date(p_session uuid) returns int
language plpgsql security definer set search_path = public as $$
declare
  v_event uuid;
  v_paid int;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  select event_id into v_event from public.sessions where id = p_session and cancelled_at is null for update;
  if not found then raise exception 'not_found'; end if;
  select count(*) into v_paid from public.bookings where session_id = p_session and status in ('pending', 'confirmed') and paid_at is not null;
  update public.sessions set cancelled_at = now() where id = p_session;
  update public.bookings set status = 'cancelled', cancelled_at = now() where session_id = p_session and status in ('pending', 'confirmed');
  delete from public.holds where session_id = p_session;
  perform public.admin_note('date_cancel', p_session::text, jsonb_build_object('event', v_event, 'refund_due', v_paid));
  return v_paid;
end;
$$;

-- Hides an event (back to draft: only when nobody holds a ticket) or cancels the whole event (every future date is
-- called off as in admin_cancel_date). Returns how many paid bookings now need a refund.
create function public.admin_set_event_status(p_event uuid, p_status text) returns int
language plpgsql security definer set search_path = public as $$
declare
  v_e public.events%rowtype;
  v_paid int := 0;
  v_s uuid;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if p_status not in ('draft', 'cancelled') then raise exception 'bad_status'; end if;
  select * into v_e from public.events where id = p_event for update;
  if not found then raise exception 'not_found'; end if;
  if v_e.status in ('cancelled', 'ended') then raise exception 'event_closed'; end if;
  if p_status = 'draft' then
    if exists (select 1 from public.bookings b where b.event_id = p_event and b.status in ('pending', 'confirmed')) then raise exception 'has_bookings'; end if;
    update public.events set status = 'draft' where id = p_event;
  else
    for v_s in select id from public.sessions where event_id = p_event and cancelled_at is null and starts_at > now() order by starts_at loop
      v_paid := v_paid + public.admin_cancel_date(v_s);
    end loop;
    update public.events set status = 'cancelled' where id = p_event;
  end if;
  perform public.admin_note('event_status', p_event::text, jsonb_build_object('from', v_e.status, 'to', p_status, 'refund_due', v_paid));
  return v_paid;
end;
$$;

-- ============ bookings ============

-- Finds bookings by entry code, guest name, phone, email or event title (p_q), or a list: p_filter = recent | refund_due.
-- Up to 100, newest first. Shows contact details: the owner needs them to help a guest.
create function public.admin_bookings(p_q text default null, p_filter text default 'recent') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_q text := nullif(trim(coalesce(p_q, '')), '');
  v_digits text := regexp_replace(coalesce(p_q, ''), '[^0-9]', '', 'g');
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if v_q is not null and length(v_q) < 2 then raise exception 'too_short'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select b.id, b.entry_code, b.created_at, b.status, b.guest_name, b.guest_phone, b.guest_email, b.user_id,
      case when b.status = 'pending' and h.expires_at > now() then 'awaiting_payment' when b.status = 'pending' then 'expired'
           when b.status = 'cancelled' and b.paid_at is not null then 'refund_due' else b.status::text end as state,
      b.ticket_paise, b.fee_paise, b.total_paise, b.refunded_paise, b.paid_at, b.razorpay_payment_id, b.checked_in_count,
      e.title as event_title, e.code as event_code, s.starts_at, s.cancelled_at is not null as session_cancelled,
      (select string_agg(bi.qty || ' × ' || t.name, ', ' order by t.sort) from public.booking_items bi join public.tiers t on t.id = bi.tier_id where bi.booking_id = b.id) as items,
      coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'kind', o.kind, 'sent', o.sent_at is not null, 'tries', o.tries, 'status_code', o.status_code) order by o.id)
                from public.email_outbox o where o.booking_id = b.id), '[]'::jsonb) as emails
    from public.bookings b
    join public.events e on e.id = b.event_id
    join public.sessions s on s.id = b.session_id
    left join public.holds h on h.id = b.hold_id
    where case
      when v_q is not null then upper(b.entry_code) = upper(v_q) or b.guest_name ilike '%' || v_q || '%' or b.guest_email ilike '%' || v_q || '%'
        or (length(v_digits) >= 4 and regexp_replace(coalesce(b.guest_phone, ''), '[^0-9]', '', 'g') like '%' || v_digits || '%')
        or e.title ilike '%' || v_q || '%'
      when p_filter = 'refund_due' then b.status = 'cancelled' and b.paid_at is not null
      else true end
    order by b.created_at desc limit 100) x), '[]'::jsonb);
end;
$$;

-- Cancels one booking (unpaid, or confirmed). A paid one becomes "refund due". No email goes out: tell the guest yourself.
create function public.admin_cancel_booking(p_booking uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_b public.bookings%rowtype;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  select * into v_b from public.bookings where id = p_booking for update;
  if not found then raise exception 'not_found'; end if;
  if v_b.status not in ('pending', 'confirmed') then raise exception 'not_cancellable'; end if;
  update public.bookings set status = 'cancelled', cancelled_at = now(), hold_id = null where id = p_booking;
  delete from public.holds where id = v_b.hold_id;
  perform public.admin_note('booking_cancel', p_booking::text, jsonb_build_object('from', v_b.status, 'paid', v_b.paid_at is not null));
end;
$$;

-- Records a refund made in the Razorpay dashboard (this moves no money). p_paise: 1 .. what the guest paid.
create function public.admin_mark_refunded(p_booking uuid, p_paise int) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_b public.bookings%rowtype;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  select * into v_b from public.bookings where id = p_booking for update;
  if not found then raise exception 'not_found'; end if;
  if v_b.paid_at is null then raise exception 'not_paid'; end if;
  if coalesce(p_paise, 0) < 1 or p_paise > v_b.total_paise then raise exception 'bad_amount'; end if;
  update public.bookings set status = 'refunded', refunded_paise = p_paise, cancelled_at = coalesce(cancelled_at, now()), hold_id = null
  where id = p_booking;
  delete from public.holds where id = v_b.hold_id;
  perform public.admin_note('booking_refunded', p_booking::text, jsonb_build_object('from', v_b.status, 'paise', p_paise));
end;
$$;

-- Changes or removes ('' or null) the phone on one booking (what the host sees on the guest list).
create function public.admin_set_booking_phone(p_booking uuid, p_phone text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_phone text;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  v_phone := public.admin_clean_phone(p_phone);
  update public.bookings set guest_phone = v_phone where id = p_booking;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note('booking_phone', p_booking::text, jsonb_build_object('phone', case when v_phone is null then 'removed' else 'changed' end));
end;
$$;

-- Sends a booking email again, rebuilt from today's details. confirmed / reminder: only for a confirmed booking;
-- cancelled: only when its date was called off.
create function public.admin_resend_email(p_booking uuid, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_status public.booking_status;
  v_off boolean;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if p_kind not in ('confirmed', 'reminder', 'cancelled') then raise exception 'bad_kind'; end if;
  select b.status, s.cancelled_at is not null into v_status, v_off from public.bookings b join public.sessions s on s.id = b.session_id where b.id = p_booking;
  if not found then raise exception 'not_found'; end if;
  if p_kind <> 'cancelled' and v_status <> 'confirmed' then raise exception 'not_confirmed'; end if;
  if p_kind = 'cancelled' and not v_off then raise exception 'date_not_cancelled'; end if;
  delete from public.email_outbox where booking_id = p_booking and kind = p_kind;
  perform public.queue_booking_email(p_booking, p_kind);
  if not exists (select 1 from public.email_outbox where booking_id = p_booking and kind = p_kind) then raise exception 'no_email_address'; end if;
  perform public.admin_note('email_resend', p_booking::text, jsonb_build_object('kind', p_kind));
end;
$$;

-- ============ emails ============

-- Booking emails, newest first (up to 100). p_filter: problems (failed or still waiting) | all.
create function public.admin_emails(p_filter text default 'problems') returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((select jsonb_agg(x order by x.id desc) from (
    select o.id, o.booking_id, o.kind, o.to_email, o.subject, o.tries, o.status_code, o.created_at, o.sent_at, b.entry_code,
      case when o.sent_at is not null then 'sent' when o.status_code = 0 then 'skipped'
           when o.tries >= 3 or o.created_at < now() - interval '2 days' then 'failed' else 'waiting' end as state
    from public.email_outbox o join public.bookings b on b.id = o.booking_id
    where coalesce(p_filter, 'problems') = 'all' or (o.sent_at is null and coalesce(o.status_code, -1) <> 0)
    order by o.id desc limit 100) x), '[]'::jsonb);
end;
$$;

-- Tries a failed or stuck email again (3 more tries over the next 2 days, by the 10-minute job).
create function public.admin_retry_email(p_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  update public.email_outbox set tries = 0, request_id = null, status_code = null, created_at = now()
  where id = p_id and sent_at is null;
  if not found then raise exception 'not_found'; end if;
  perform public.send_outbox_email(p_id);
  perform public.admin_note('email_retry', p_id::text);
end;
$$;

-- ============ people ============

-- Accounts whose name, email or phone matches p_q (or the newest 50), with their host page and last 10 bookings.
create function public.admin_users(p_q text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_q text := nullif(trim(coalesce(p_q, '')), '');
  v_digits text := regexp_replace(coalesce(p_q, ''), '[^0-9]', '', 'g');
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if v_q is not null and length(v_q) < 2 then raise exception 'too_short'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select p.id, p.full_name, p.email, p.phone, p.contact_phone, p.is_owner, p.created_at, p.id = auth.uid() as me,
      (select jsonb_build_object('slug', h.slug, 'name', h.public_name, 'status', h.status) from public.hosts h where h.profile_id = p.id) as host,
      (select count(*) from public.bookings b where b.user_id = p.id) as booking_count,
      coalesce((select jsonb_agg(y) from (
        select b.entry_code, b.status, b.paid_at is not null as paid, e.title, s.starts_at
        from public.bookings b join public.events e on e.id = b.event_id join public.sessions s on s.id = b.session_id
        where b.user_id = p.id order by b.created_at desc limit 10) y), '[]'::jsonb) as bookings
    from public.profiles p
    where v_q is null or p.full_name ilike '%' || v_q || '%' or p.email ilike '%' || v_q || '%'
      or (length(v_digits) >= 4 and (regexp_replace(coalesce(p.phone, ''), '[^0-9]', '', 'g') like '%' || v_digits || '%'
                                      or regexp_replace(coalesce(p.contact_phone, ''), '[^0-9]', '', 'g') like '%' || v_digits || '%'))
    order by p.created_at desc limit 50) x), '[]'::jsonb);
end;
$$;

-- Makes someone an owner, or removes them. The last owner can never be removed (no locking yourself out).
create function public.admin_set_owner(p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  perform 1 from public.profiles where is_owner for update;
  if not exists (select 1 from public.profiles where id = p_user) then raise exception 'not_found'; end if;
  if not coalesce(p_on, false) and (select count(*) from public.profiles where is_owner and id <> p_user) = 0 then raise exception 'last_owner'; end if;
  -- logged first: an owner who removes themselves is no longer an owner after the update
  perform public.admin_note(case when p_on then 'owner_add' else 'owner_remove' end, p_user::text);
  update public.profiles set is_owner = coalesce(p_on, false) where id = p_user;
end;
$$;

-- Changes or removes ('' or null) the number a person typed on the booking form (profiles.contact_phone).
-- The sign-in phone (profiles.phone, confirmed by SMS) is not changed here.
create function public.admin_set_user_phone(p_user uuid, p_phone text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_phone text;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  v_phone := public.admin_clean_phone(p_phone);
  update public.profiles set contact_phone = v_phone where id = p_user;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note('user_phone', p_user::text, jsonb_build_object('phone', case when v_phone is null then 'removed' else 'changed' end));
end;
$$;

-- ============ enquiries and reports ============

create function public.admin_enquiries() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((select jsonb_agg(to_jsonb(q) order by q.handled_at is not null, q.created_at desc) from (
    select id, city, name, phone, email, hosts_what, message, handled_at, created_at from public.enquiries order by created_at desc limit 200) q), '[]'::jsonb);
end;
$$;

create function public.admin_set_enquiry(p_id uuid, p_handled boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  update public.enquiries set handled_at = case when p_handled then coalesce(handled_at, now()) end where id = p_id;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note(case when p_handled then 'enquiry_handled' else 'enquiry_reopened' end, p_id::text);
end;
$$;

create function public.admin_reports() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((select jsonb_agg(to_jsonb(q) order by q.status <> 'open', q.created_at desc) from (
    select r.id, r.reason, r.details, r.status, r.owner_note, r.created_at, e.title as event_title, e.code as event_code
    from public.reports r join public.events e on e.id = r.event_id order by r.created_at desc limit 200) q), '[]'::jsonb);
end;
$$;

create function public.admin_set_report(p_id uuid, p_status text, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if p_status not in ('open', 'resolved', 'dismissed') then raise exception 'bad_status'; end if;
  if length(coalesce(p_note, '')) > 500 then raise exception 'too_long'; end if;
  update public.reports set status = p_status::public.report_status, owner_note = coalesce(nullif(trim(coalesce(p_note, '')), ''), owner_note) where id = p_id;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note('report_status', p_id::text, jsonb_build_object('to', p_status));
end;
$$;

-- ============ categories ============

-- Hidden categories drop out of the host's event form (it reads this table); events already in them stay as they are.
alter table public.categories add column hidden boolean not null default false;

drop policy categories_read on public.categories;

create policy categories_read on public.categories for select using (not hidden or public.is_owner());

-- Renaming a category renames it on its events too.
alter table public.events drop constraint events_category_fkey,
  add constraint events_category_fkey foreign key (category) references public.categories (name) on update cascade;

-- Every category with how many events use it.
create function public.admin_categories() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('name', c.name, 'kind', c.kind, 'icon', c.icon, 'sort', c.sort, 'hidden', c.hidden,
      'events', (select count(*) from public.events e where e.category = c.name)) order by c.sort, c.name)
    from public.categories c), '[]'::jsonb);
end;
$$;

-- Adds (p_old null) or changes a category. The kind of a category that events use cannot change.
create function public.admin_save_category(p_old text, p_name text, p_kind text, p_icon text, p_sort int, p_hidden boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_name text := regexp_replace(trim(coalesce(p_name, '')), '\s+', ' ', 'g');
  v_c public.categories%rowtype;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if length(v_name) not between 2 and 40 then raise exception 'bad_name'; end if;
  if coalesce(p_kind, '') not in ('workshop', 'event') then raise exception 'bad_kind'; end if;
  if length(coalesce(p_icon, '')) > 8 or coalesce(p_sort, 0) not between 0 and 9999 then raise exception 'bad_input'; end if;
  if p_old is null then
    if exists (select 1 from public.categories where lower(name) = lower(v_name)) then raise exception 'name_taken'; end if;
    insert into public.categories (name, kind, icon, sort, hidden) values (v_name, p_kind::public.event_kind, trim(coalesce(p_icon, '')), coalesce(p_sort, 0), coalesce(p_hidden, false));
    perform public.admin_note('category_add', v_name);
    return;
  end if;
  select * into v_c from public.categories where name = p_old for update;
  if not found then raise exception 'not_found'; end if;
  if v_name <> p_old and exists (select 1 from public.categories where lower(name) = lower(v_name) and name <> p_old) then raise exception 'name_taken'; end if;
  if p_kind <> v_c.kind::text and exists (select 1 from public.events e where e.category = p_old) then raise exception 'in_use'; end if;
  update public.categories set name = v_name, kind = p_kind::public.event_kind, icon = trim(coalesce(p_icon, '')), sort = coalesce(p_sort, 0),
    hidden = coalesce(p_hidden, false)
  where name = p_old;
  perform public.admin_note('category_edit', v_name, jsonb_build_object('old_name', p_old, 'hidden', coalesce(p_hidden, false)));
end;
$$;

-- Deletes a category no event has ever used (otherwise hide it instead).
create function public.admin_delete_category(p_name text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if exists (select 1 from public.events e where e.category = p_name) then raise exception 'in_use'; end if;
  delete from public.categories where name = p_name;
  if not found then raise exception 'not_found'; end if;
  perform public.admin_note('category_delete', p_name);
end;
$$;

-- ============ settings ============

-- Changes app_settings. p: only the keys to change. Numbers must be within the ranges below; amounts are in paise.
-- lib/site.ts prints the same numbers on the policy pages: change it too (tests/settings-match.test.mjs checks).
create function public.admin_update_settings(p jsonb) returns void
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
      'fee_max_paise', 'gateway_fee_percent', 'host_commission_percent', 'payout_days_after_event', 'hold_minutes', 'new_host_event_limit',
      'new_host_sales_limit_paise', 'rating_days', 'rating_min_show', 'host_list_days', 'personal_data_days', 'interest_keep_days',
      'approval_pay_hours', 'enquiry_keep_days', 'email_from', 'site_url')) then
    raise exception 'unknown_setting';
  end if;
  for r in select * from (values ('fee_percent', 0, 30, false), ('fee_cheap_percent', 0, 30, false), ('fee_floor_paise', 0, 50000, true),
      ('fee_lowest_paise', 0, 50000, true), ('fee_max_paise', 0, 100000, true), ('gateway_fee_percent', 0, 10, false),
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
    site_url = case when p ? 'site_url' then v_site else site_url end;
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

-- ============ sample data ============

-- What remove-sample-data would delete: sample accounts (email ending @sample.tickkut.invalid), their hosts and events,
-- and every booking on those events or made by those accounts.
create function public.admin_sample_counts() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  return (with u as (select id from public.profiles where email like '%@sample.tickkut.invalid'),
               h as (select id from public.hosts where profile_id in (select id from u)),
               e as (select id from public.events where host_id in (select id from h))
    select jsonb_build_object('accounts', (select count(*) from u), 'hosts', (select count(*) from h), 'events', (select count(*) from e),
      'bookings', (select count(*) from public.bookings b where b.event_id in (select id from e) or b.user_id in (select id from u))));
end;
$$;

-- Removes the sample data (same as supabase/remove-sample-data.sql). p_confirm must be 'REMOVE SAMPLE DATA'.
-- Real accounts, hosts, events and bookings are not touched. Returns what was removed.
create function public.admin_remove_sample_data(p_confirm text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_counts jsonb;
begin
  if not public.is_owner() then raise exception 'not_owner'; end if;
  if p_confirm is distinct from 'REMOVE SAMPLE DATA' then raise exception 'confirm_required'; end if;
  v_counts := public.admin_sample_counts();
  delete from public.bookings b where b.event_id in (select e.id from public.events e join public.hosts h on h.id = e.host_id join public.profiles p on p.id = h.profile_id where p.email like '%@sample.tickkut.invalid')
    or b.user_id in (select id from public.profiles where email like '%@sample.tickkut.invalid');
  delete from public.events where host_id in (select h.id from public.hosts h join public.profiles p on p.id = h.profile_id where p.email like '%@sample.tickkut.invalid');
  delete from public.hosts where profile_id in (select id from public.profiles where email like '%@sample.tickkut.invalid');
  update public.event_invites set used_by = null, used_at = null where used_by in (select id from public.profiles where email like '%@sample.tickkut.invalid');
  delete from public.event_invites where invited_by in (select id from public.profiles where email like '%@sample.tickkut.invalid');
  delete from auth.users where email like '%@sample.tickkut.invalid';
  delete from public.profiles where email like '%@sample.tickkut.invalid';
  perform public.admin_note('sample_removed', 'sample data', v_counts);
  return v_counts;
end;
$$;

-- ============ advisor warnings ============

alter function public.touch_updated_at() set search_path = public;

alter function public.new_event_code() set search_path = public;

-- ============ who may call what ============

revoke execute on function public.admin_note(text, text, jsonb), public.admin_clean_phone(text) from public, anon, authenticated;

revoke execute on function public.admin_log_list(int), public.admin_overview(), public.admin_hosts(), public.admin_set_host_status(uuid, text),
  public.admin_update_host(uuid, jsonb), public.admin_events(text), public.admin_update_event(uuid, jsonb), public.admin_cancel_date(uuid),
  public.admin_set_event_status(uuid, text), public.admin_bookings(text, text), public.admin_cancel_booking(uuid),
  public.admin_mark_refunded(uuid, int), public.admin_set_booking_phone(uuid, text), public.admin_resend_email(uuid, text),
  public.admin_emails(text), public.admin_retry_email(bigint), public.admin_users(text), public.admin_set_owner(uuid, boolean),
  public.admin_set_user_phone(uuid, text), public.admin_enquiries(), public.admin_set_enquiry(uuid, boolean), public.admin_reports(),
  public.admin_set_report(uuid, text, text), public.admin_categories(), public.admin_save_category(text, text, text, text, int, boolean),
  public.admin_delete_category(text), public.admin_update_settings(jsonb), public.admin_sample_counts(), public.admin_remove_sample_data(text)
  from public, anon;

grant execute on function public.admin_log_list(int), public.admin_overview(), public.admin_hosts(), public.admin_set_host_status(uuid, text),
  public.admin_update_host(uuid, jsonb), public.admin_events(text), public.admin_update_event(uuid, jsonb), public.admin_cancel_date(uuid),
  public.admin_set_event_status(uuid, text), public.admin_bookings(text, text), public.admin_cancel_booking(uuid),
  public.admin_mark_refunded(uuid, int), public.admin_set_booking_phone(uuid, text), public.admin_resend_email(uuid, text),
  public.admin_emails(text), public.admin_retry_email(bigint), public.admin_users(text), public.admin_set_owner(uuid, boolean),
  public.admin_set_user_phone(uuid, text), public.admin_enquiries(), public.admin_set_enquiry(uuid, boolean), public.admin_reports(),
  public.admin_set_report(uuid, text, text), public.admin_categories(), public.admin_save_category(text, text, text, text, int, boolean),
  public.admin_delete_category(text), public.admin_update_settings(jsonb), public.admin_sample_counts(), public.admin_remove_sample_data(text)
  to authenticated;
