-- Tickkut database, first version (2026-12-04).
-- Covers the whole plan: hosts, events (public / link-only / approval), sessions, ticket tiers, seat holds,
-- bookings, join requests and invites, ratings, reports and the "I'm interested" list with consent.
-- Row-level security (RLS) is on for every table: the public (anon) key can only read what a visitor may see.
-- Writes that need rules (holds, bookings, ratings, reports, interest) go through functions, not direct inserts.
--
-- Style note: statements are separated by a blank line and function bodies contain no blank lines,
-- so the file can also be checked with a plain local Postgres (see tests/README.md).

-- ============ types ============

create type public.event_kind as enum ('workshop', 'event');

create type public.event_status as enum ('draft', 'coming_soon', 'published', 'cancelled', 'ended');

create type public.event_privacy as enum ('public', 'link_only', 'approval');

create type public.host_status as enum ('pending', 'approved', 'paused', 'closed');

create type public.booking_status as enum ('pending', 'confirmed', 'cancelled', 'refunded');

create type public.request_status as enum ('pending', 'approved', 'declined', 'expired', 'withdrawn');

create type public.report_status as enum ('open', 'resolved', 'dismissed');

-- ============ settings (one row; the rules read their numbers from here) ============

create table public.app_settings (
  id boolean primary key default true check (id),
  booking_fee_paise int not null default 3500,          -- ₹35 per paid ticket, paid by the guest
  gateway_fee_percent numeric(5,2) not null default 2.36,
  host_free_gateway_events int not null default 3,
  payout_days_after_event int not null default 2,
  hold_minutes int not null default 15,
  new_host_event_limit int not null default 2,
  new_host_sales_limit_paise bigint not null default 1000000, -- ₹10,000
  rating_days int not null default 14,
  rating_min_show int not null default 3,
  host_list_days int not null default 14,
  personal_data_days int not null default 90,
  interest_keep_days int not null default 30,
  approval_pay_hours int not null default 24
);

insert into public.app_settings default values;

create function public.setting_int(p_name text) returns int
language sql stable security definer set search_path = public as $$
  select (to_jsonb(s) ->> p_name)::numeric::int from public.app_settings s limit 1;
$$;

-- ============ people ============

-- One row per signed-in person (Google, phone code or email code: all are Supabase Auth users).
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  email text,
  phone text unique,                 -- +91XXXXXXXXXX once verified
  phone_verified_at timestamptz,     -- hosts must have this
  is_owner boolean not null default false,
  created_at timestamptz not null default now()
);

-- Create a profile whenever someone signs up, and keep it in step when they confirm a phone or change email.
-- A phone counts only once Supabase has confirmed it with an SMS code (phone_confirmed_at). Supabase stores
-- phones without "+", the profile keeps "+91...".
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_ok boolean := new.phone_confirmed_at is not null and coalesce(new.phone, '') <> '';
begin
  insert into public.profiles (id, full_name, email, phone, phone_verified_at)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''),
          new.email, case when v_ok then '+' || ltrim(new.phone, '+') end, case when v_ok then new.phone_confirmed_at end);
  return new;
end;
$$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create function public.handle_user_update() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_ok boolean := new.phone_confirmed_at is not null and coalesce(new.phone, '') <> '';
begin
  update public.profiles p set
    email = coalesce(new.email, p.email),
    phone = case when v_ok then '+' || ltrim(new.phone, '+') else p.phone end,
    phone_verified_at = case when v_ok then new.phone_confirmed_at else p.phone_verified_at end,
    full_name = case when p.full_name = '' then coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', '') else p.full_name end
  where p.id = new.id;
  return new;
end;
$$;

create trigger on_auth_user_updated after update of email, phone, phone_confirmed_at, raw_user_meta_data on auth.users
  for each row execute function public.handle_user_update();

create function public.is_owner() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select is_owner from public.profiles where id = auth.uid()), false);
$$;

create table public.hosts (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null unique references public.profiles (id) on delete restrict,
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,39}$'),
  public_name text not null check (char_length(public_name) between 2 and 60),
  about text not null default '' check (char_length(about) <= 1000),
  city text not null,
  status public.host_status not null default 'pending',   -- approved = verified by the owner
  verified_at timestamptz,
  avatar_colors text[] not null default array['#e11d48', '#f97316'],
  created_at timestamptz not null default now()
);

create function public.my_host_id() returns uuid
language sql stable security definer set search_path = public as $$
  select id from public.hosts where profile_id = auth.uid();
$$;

-- ============ catalogue ============

create table public.cities (
  name text primary key,
  state text not null default '',
  live boolean not null default false,
  sort int not null default 0
);

insert into public.cities (name, state, live, sort) values
  ('Jabalpur', 'Madhya Pradesh', true, 1), ('Bhopal', 'Madhya Pradesh', false, 2),
  ('Indore', 'Madhya Pradesh', false, 3), ('Gwalior', 'Madhya Pradesh', false, 4), ('Ujjain', 'Madhya Pradesh', false, 5);

create table public.categories (
  name text primary key,
  kind public.event_kind not null,
  icon text not null default '',
  sort int not null default 0
);

insert into public.categories (name, kind, icon, sort) values
  ('Art & Craft', 'workshop', '🎨', 1), ('Photography', 'workshop', '📷', 2), ('Career', 'workshop', '💼', 3),
  ('Food & Cooking', 'workshop', '🍳', 4), ('Wellness', 'workshop', '🧘', 5), ('House Party', 'event', '🏠', 6),
  ('Meetups', 'event', '🤝', 7), ('Board Games', 'event', '🎲', 8), ('Heritage Walks', 'event', '🧭', 9),
  ('Music & Open Mic', 'event', '🎵', 10);

create function public.new_event_code() returns text
language sql volatile as $$
  select substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
$$;

-- Optional questions a host asks guests when they book (or request to join). Off unless the host adds some.
-- [] = no questions (the default). Up to 5, each {"id","label","kind","required"[,"choices"]}.
-- kind: yes_no | text | number | choice. Never sensitive data (ID numbers, bank details, passwords, religion, caste, health).
create function public.valid_guest_questions(q jsonb) returns boolean
language plpgsql immutable set search_path = public as $$
declare
  x jsonb;
begin
  if jsonb_typeof(q) <> 'array' or jsonb_array_length(q) > 5 then return false; end if;
  for x in select * from jsonb_array_elements(q) loop
    if jsonb_typeof(x) <> 'object'
      or coalesce(length(trim(x ->> 'id')), 0) not between 1 and 20
      or coalesce(length(trim(x ->> 'label')), 0) not between 3 and 120
      or coalesce(x ->> 'kind', '') not in ('yes_no', 'text', 'number', 'choice')
      or jsonb_typeof(x -> 'required') is distinct from 'boolean'
      or (x ->> 'kind' = 'choice' and (jsonb_typeof(x -> 'choices') is distinct from 'array'
          or jsonb_array_length(x -> 'choices') not between 2 and 8))
      or (x ->> 'label') ~* '(aadhaa?r|\mpan\M|passport|voter|bank|account n|ifsc|\mupi\M|card n|cvv|password|\motp\M|\mpin\M|religio|caste|medical|disease|pregnan)'
    then return false; end if;
  end loop;
  return true;
end;
$$;

create table public.events (
  id uuid primary key default gen_random_uuid(),
  code text not null unique default public.new_event_code() check (code ~ '^[a-z0-9]{6,12}$'),  -- tickkut.com/e/<code>
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,79}$'),
  host_id uuid not null references public.hosts (id) on delete restrict,
  title text not null check (char_length(title) between 3 and 90),
  tagline text not null default '' check (char_length(tagline) <= 140),
  about text not null default '' check (char_length(about) <= 4000),
  kind public.event_kind not null,
  category text not null references public.categories (name),
  city text not null references public.cities (name),
  area text not null default '',
  venue_name text not null default '',
  venue_is_private boolean not null default false,   -- homes: full address only on confirmed tickets (event_secrets)
  poster_path text,                                   -- Supabase Storage path, phase 5
  colors text[] not null default array['#9f1239', '#e11d48', '#ffc21a'],
  duration_min int not null default 120 check (duration_min between 15 and 1440),
  language text not null default '',
  age_limit text not null default '',
  learn text[] not null default '{}',
  included text[] not null default '{}',
  status public.event_status not null default 'draft',
  privacy public.event_privacy not null default 'public',
  max_per_booking int not null default 10 check (max_per_booking between 1 and 20),
  guest_questions jsonb not null default '[]'::jsonb check (public.valid_guest_questions(guest_questions)),  -- optional; [] = none
  announce_text text,                                 -- coming soon: "Date announced in January"
  announced_at timestamptz,                           -- when the date went out (starts the 30-day interest clock)
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index events_city_status on public.events (city, status) where privacy = 'public';

create index events_host on public.events (host_id);

-- Details only some people may see: the full address and the invite code (stored as a hash).
create table public.event_secrets (
  event_id uuid primary key references public.events (id) on delete cascade,
  full_address text not null default '',
  map_link text not null default '',
  invite_code_hash text            -- sha256 of the upper-cased code; null = no code needed
);

create table public.sessions (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  starts_at timestamptz not null,
  capacity int not null check (capacity between 1 and 5000),
  cancelled_at timestamptz
);

create index sessions_event on public.sessions (event_id, starts_at);

create table public.tiers (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  price_paise int not null check (price_paise >= 0),
  note text,
  sort int not null default 0
);

create index tiers_event on public.tiers (event_id, sort);

-- ============ bookings ============

-- Seats set aside while someone pays. They stop counting once expires_at passes.
create table public.holds (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.sessions (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  qty int not null check (qty > 0),
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

create index holds_session on public.holds (session_id, expires_at);

create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  entry_code text not null unique default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6)),
  event_id uuid not null references public.events (id) on delete restrict,
  session_id uuid not null references public.sessions (id) on delete restrict,
  user_id uuid references public.profiles (id) on delete set null,
  hold_id uuid references public.holds (id) on delete set null,
  guest_name text,                      -- cleared personal_data_days after the event
  guest_phone text,
  guest_email text,
  answers jsonb not null default '{}'::jsonb,   -- replies to the event's guest_questions; cleared with the rest
  status public.booking_status not null default 'pending',
  ticket_paise int not null check (ticket_paise >= 0),
  fee_paise int not null default 0 check (fee_paise >= 0),
  total_paise int generated always as (ticket_paise + fee_paise) stored,
  terms_version text not null,
  razorpay_order_id text unique,
  razorpay_payment_id text unique,
  paid_at timestamptz,
  refunded_paise int not null default 0 check (refunded_paise >= 0),
  checked_in_count int not null default 0 check (checked_in_count >= 0),
  checked_in_at timestamptz,
  cancelled_at timestamptz,
  created_at timestamptz not null default now()
);

create index bookings_session on public.bookings (session_id, status);

create index bookings_user on public.bookings (user_id);

create table public.booking_items (
  booking_id uuid not null references public.bookings (id) on delete cascade,
  tier_id uuid not null references public.tiers (id) on delete restrict,
  qty int not null check (qty > 0),
  unit_paise int not null check (unit_paise >= 0),
  primary key (booking_id, tier_id)
);

-- ============ invite-only events ============

create table public.join_requests (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  session_id uuid references public.sessions (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  answers jsonb not null default '{}'::jsonb,
  status public.request_status not null default 'pending',
  decided_at timestamptz,
  pay_by timestamptz,                 -- paid approval events: approval + approval_pay_hours
  created_at timestamptz not null default now(),
  unique (event_id, user_id)
);

-- Guests the host invites directly; they skip the request step.
create table public.event_invites (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  phone text,
  email text,
  invited_by uuid not null references public.profiles (id),
  used_by uuid references public.profiles (id),
  used_at timestamptz,
  created_at timestamptz not null default now(),
  check (phone is not null or email is not null)
);

-- ============ trust ============

create table public.ratings (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references public.bookings (id) on delete cascade,
  event_id uuid not null references public.events (id) on delete cascade,
  host_id uuid not null references public.hosts (id) on delete cascade,
  user_id uuid references public.profiles (id) on delete set null,
  display_name text not null default '',   -- "Priya S."
  stars smallint not null check (stars between 1 and 5),
  tags text[] not null default '{}',
  review text not null default '' check (char_length(review) <= 500),
  host_reply text check (char_length(host_reply) <= 500),
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  booking_id uuid references public.bookings (id) on delete set null,
  reporter_id uuid references public.profiles (id) on delete set null,
  reason text not null check (reason in ('offplatform', 'nohappen', 'fake', 'unsafe', 'other')),
  details text not null default '' check (char_length(details) <= 1000),
  ip_hash text,                        -- scrambled address, only to stop repeat reports
  status public.report_status not null default 'open',
  owner_note text,
  created_at timestamptz not null default now()
);

-- ============ "I'm interested" (DPDP: keep only for the purpose agreed) ============

create table public.interest (
  id uuid primary key default gen_random_uuid(),
  event_id uuid not null references public.events (id) on delete cascade,
  user_id uuid references public.profiles (id) on delete set null,
  name text not null,
  phone text,
  email text,
  city text not null,
  tapped_at timestamptz not null default now(),
  consent_similar boolean not null default false,  -- "Also tell me about similar events in my city" (never pre-ticked)
  consent_text text not null,                      -- the exact words shown, for the record
  consent_version text not null,
  opted_out_at timestamptz,                        -- "Stop messages"
  check (phone is not null or email is not null)
);

create unique index interest_event_phone on public.interest (event_id, phone) where phone is not null;

create unique index interest_event_email on public.interest (event_id, lower(email)) where email is not null;

-- ============ rules as functions ============

-- Seats still free: capacity minus confirmed tickets minus live holds.
create function public.seats_left(p_session uuid) returns int
language sql stable security definer set search_path = public as $$
  select greatest(0, s.capacity
    - coalesce((select sum(bi.qty) from public.bookings b join public.booking_items bi on bi.booking_id = b.id
                where b.session_id = s.id and b.status = 'confirmed'), 0)
    - coalesce((select sum(h.qty) from public.holds h where h.session_id = s.id and h.expires_at > now()), 0))::int
  from public.sessions s where s.id = p_session;
$$;

-- An event is "live" when it is coming soon, or published with at least one future session.
create function public.event_is_live(p_event uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.events e join public.hosts h on h.id = e.host_id
    where e.id = p_event and h.status in ('pending', 'approved')
      and (e.status = 'coming_soon' or (e.status = 'published' and exists (
        select 1 from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()))));
$$;

-- Holds seats for the signed-in guest while they pay. The session row is locked, so two people
-- can never take the last seat at the same time (no overselling).
create function public.place_hold(p_session uuid, p_qty int, p_invite text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid := auth.uid();
  v_event public.events%rowtype;
  v_hash text;
  v_id uuid;
begin
  if v_user is null then raise exception 'sign_in_required'; end if;
  perform 1 from public.sessions where id = p_session and cancelled_at is null and starts_at > now() for update;
  if not found then raise exception 'session_closed'; end if;
  select e.* into v_event from public.events e join public.sessions s on s.event_id = e.id where s.id = p_session;
  if v_event.status <> 'published' or not public.event_is_live(v_event.id) then raise exception 'not_on_sale'; end if;
  if p_qty < 1 or p_qty > v_event.max_per_booking then raise exception 'bad_quantity'; end if;
  if v_event.privacy = 'link_only' then
    select invite_code_hash into v_hash from public.event_secrets where event_id = v_event.id;
    if v_hash is not null and (p_invite is null or encode(sha256(convert_to(upper(trim(p_invite)), 'UTF8')), 'hex') <> v_hash) then
      raise exception 'invite_code_wrong';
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

-- Unverified hosts may have only a few upcoming published events.
create function public.check_new_host_limit() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_status public.host_status;
  v_count int;
begin
  if new.status <> 'published' or (tg_op = 'UPDATE' and old.status = 'published') then return new; end if;
  select status into v_status from public.hosts where id = new.host_id;
  if v_status in ('paused', 'closed') then raise exception 'host_paused'; end if;
  if v_status = 'approved' then return new; end if;
  select count(*) into v_count from public.events e
  where e.host_id = new.host_id and e.id <> new.id and e.status = 'published'
    and (not exists (select 1 from public.sessions s where s.event_id = e.id)
         or exists (select 1 from public.sessions s where s.event_id = e.id and s.starts_at > now()));
  if v_count >= public.setting_int('new_host_event_limit') then raise exception 'new_host_limit'; end if;
  return new;
end;
$$;

create trigger events_new_host_limit before insert or update of status on public.events
  for each row execute function public.check_new_host_limit();

create function public.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger events_touch before update on public.events
  for each row execute function public.touch_updated_at();

-- Hosts see how many people are interested in their event, never who.
create function public.interest_count(p_event uuid) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.interest i join public.events e on e.id = i.event_id
  where i.event_id = p_event and (e.host_id = public.my_host_id() or public.is_owner());
$$;

-- "I'm interested": saves the record with the consent the person gave (signed-in users only).
create function public.register_interest(p_event uuid, p_consent_similar boolean, p_consent_text text, p_consent_version text)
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
  insert into public.interest (event_id, user_id, name, phone, email, city, consent_similar, consent_text, consent_version)
  values (p_event, v_p.id, v_p.full_name, v_p.phone, v_p.email, v_city, coalesce(p_consent_similar, false), p_consent_text, p_consent_version)
  on conflict do nothing
  returning id into v_id;
  return v_id;
end;
$$;

-- Daily clean-up (schedule with pg_cron, see supabase/cron.sql):
-- interest without consent goes interest_keep_days after the date is announced; old guest details are cleared;
-- expired holds are removed.
create function public.purge_personal_data() returns void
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
  delete from public.holds where expires_at < now() - interval '1 hour';
end;
$$;

-- ============ public read views (security_invoker: the caller's RLS applies) ============

create view public.event_cards with (security_invoker = true) as
select e.id, e.code, e.slug, e.title, e.tagline, e.kind, e.category, e.city, e.area, e.status, e.privacy,
  e.poster_path as poster_url, e.colors, e.announce_text, e.duration_min,
  (select min(t.price_paise) from public.tiers t where t.event_id = e.id) as from_paise,
  (select min(s.starts_at) from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()) as next_start,
  h.slug as host_slug, h.public_name as host_name, h.status = 'approved' as host_verified
from public.events e join public.hosts h on h.id = e.host_id
where e.status = 'coming_soon'
   or (e.status = 'published' and exists (select 1 from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()));

create view public.host_cards with (security_invoker = true) as
select h.slug, h.public_name as name, h.about, h.city, h.status = 'approved' as verified, h.avatar_colors as colors,
  case when r.n >= (select rating_min_show from public.app_settings) then round(r.avg_stars, 1) end as rating_avg,
  coalesce(r.n, 0)::int as rating_count,
  (select count(*) from public.events e where e.host_id = h.id and e.status in ('published', 'ended'))::int as events_hosted
from public.hosts h
left join lateral (select count(*) as n, avg(stars) as avg_stars from public.ratings x where x.host_id = h.id and not x.hidden) r on true;

-- Everything an event page needs, as JSON. By slug: public events only. By code: also link-only and approval events.
-- Never returns the full address or the invite code.
create function public.event_detail(p_slug text default null, p_code text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_e public.events%rowtype;
begin
  select * into v_e from public.events e
  where (p_slug is not null and e.slug = p_slug and e.privacy = 'public') or (p_code is not null and e.code = p_code)
  limit 1;
  if not found or not public.event_is_live(v_e.id) then return null; end if;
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

-- Helpers for the security rules below. They skip RLS on purpose, so two rules never check each other in a loop.
create function public.owns_event(p_event uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.events e join public.hosts h on h.id = e.host_id
                 where e.id = p_event and h.profile_id = auth.uid());
$$;

create function public.has_booking(p_event uuid, p_confirmed_only boolean default false) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.bookings b where b.event_id = p_event and b.user_id = auth.uid()
                 and (not p_confirmed_only or b.status = 'confirmed'));
$$;

-- ============ row-level security ============

alter table public.app_settings enable row level security;

alter table public.profiles enable row level security;

alter table public.hosts enable row level security;

alter table public.cities enable row level security;

alter table public.categories enable row level security;

alter table public.events enable row level security;

alter table public.event_secrets enable row level security;

alter table public.sessions enable row level security;

alter table public.tiers enable row level security;

alter table public.holds enable row level security;

alter table public.bookings enable row level security;

alter table public.booking_items enable row level security;

alter table public.join_requests enable row level security;

alter table public.event_invites enable row level security;

alter table public.ratings enable row level security;

alter table public.reports enable row level security;

alter table public.interest enable row level security;

-- Start from nothing, then grant only what each role needs.
revoke all on all tables in schema public from anon, authenticated;

revoke execute on all functions in schema public from public, anon, authenticated;

grant usage on schema public to anon, authenticated;

-- settings, cities, categories: anyone may read
create policy settings_read on public.app_settings for select using (true);

create policy cities_read on public.cities for select using (true);

create policy categories_read on public.categories for select using (true);

grant select on public.app_settings, public.cities, public.categories to anon, authenticated;

-- profiles: yourself (and the owner)
create policy profiles_self on public.profiles for select using (id = auth.uid() or public.is_owner());

create policy profiles_update_self on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());

grant select on public.profiles to authenticated;

grant update (full_name) on public.profiles to authenticated;

-- hosts: public cards for active hosts; a person with a verified phone may apply (status stays pending)
create policy hosts_read on public.hosts for select
  using (status in ('pending', 'approved') or profile_id = auth.uid() or public.is_owner());

create policy hosts_apply on public.hosts for insert to authenticated
  with check (profile_id = auth.uid()
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.phone_verified_at is not null));

create policy hosts_update_self on public.hosts for update to authenticated
  using (profile_id = auth.uid()) with check (profile_id = auth.uid());

grant select on public.hosts to anon, authenticated;

grant insert (profile_id, slug, public_name, about, city, avatar_colors) on public.hosts to authenticated;

grant update (public_name, about, avatar_colors) on public.hosts to authenticated;

-- events: visitors see live public events; hosts see and edit their own; guests see events they booked
create policy events_read on public.events for select using (
  (privacy = 'public' and status in ('coming_soon', 'published')
     and exists (select 1 from public.hosts h where h.id = host_id and h.status in ('pending', 'approved')))
  or host_id = public.my_host_id()
  or public.is_owner()
  or public.has_booking(id));

create policy events_host_insert on public.events for insert to authenticated with check (host_id = public.my_host_id());

create policy events_host_update on public.events for update to authenticated
  using (host_id = public.my_host_id()) with check (host_id = public.my_host_id());

grant select on public.events to anon, authenticated;

grant insert (slug, host_id, title, tagline, about, kind, category, city, area, venue_name, venue_is_private, poster_path,
  colors, duration_min, language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions,
  announce_text, announced_at) on public.events to authenticated;

grant update (title, tagline, about, category, area, venue_name, venue_is_private, poster_path, colors, duration_min,
  language, age_limit, learn, included, status, privacy, max_per_booking, guest_questions, announce_text, announced_at)
  on public.events to authenticated;

-- event secrets: the host, the owner, and guests with a confirmed booking
create policy secrets_read on public.event_secrets for select to authenticated
  using (public.owns_event(event_id) or public.is_owner() or public.has_booking(event_id, true));

create policy secrets_host_write on public.event_secrets for all to authenticated
  using (public.owns_event(event_id)) with check (public.owns_event(event_id));

grant select, insert, update on public.event_secrets to authenticated;

-- sessions and tiers: visible whenever their event is visible; written by the event's host
create policy sessions_read on public.sessions for select using (exists (select 1 from public.events e where e.id = event_id));

create policy sessions_host_write on public.sessions for all to authenticated
  using (public.owns_event(event_id)) with check (public.owns_event(event_id));

create policy tiers_read on public.tiers for select using (exists (select 1 from public.events e where e.id = event_id));

create policy tiers_host_write on public.tiers for all to authenticated
  using (public.owns_event(event_id)) with check (public.owns_event(event_id));

grant select on public.sessions, public.tiers to anon, authenticated;

grant insert, update, delete on public.sessions, public.tiers to authenticated;

-- holds: you see your own; created only by place_hold()
create policy holds_self on public.holds for select to authenticated using (user_id = auth.uid());

grant select on public.holds to authenticated;

-- bookings: the guest, the event's host, the owner. Created and changed only by functions (phase 3/4).
create policy bookings_read on public.bookings for select to authenticated using (
  user_id = auth.uid() or public.owns_event(event_id) or public.is_owner());

create policy booking_items_read on public.booking_items for select to authenticated
  using (exists (select 1 from public.bookings b where b.id = booking_id));

grant select on public.bookings, public.booking_items to authenticated;

-- join requests: guests ask for approval events; hosts see their events' requests
create policy requests_read on public.join_requests for select to authenticated
  using (user_id = auth.uid() or public.owns_event(event_id) or public.is_owner());

create policy requests_insert on public.join_requests for insert to authenticated with check (
  user_id = auth.uid() and status = 'pending'
  and exists (select 1 from public.events e where e.id = event_id and e.privacy = 'approval' and e.status = 'published'));

grant select on public.join_requests to authenticated;

grant insert (event_id, session_id, user_id, answers) on public.join_requests to authenticated;

-- invites: the host manages them
create policy invites_host on public.event_invites for all to authenticated
  using (public.owns_event(event_id) or public.is_owner())
  with check (invited_by = auth.uid() and public.owns_event(event_id));

grant select, delete on public.event_invites to authenticated;

grant insert (event_id, phone, email, invited_by) on public.event_invites to authenticated;

-- ratings: anyone reads visible ones (honest negative reviews stay); written by a function (phase 6)
create policy ratings_read on public.ratings for select using (
  not hidden or user_id = auth.uid() or host_id = public.my_host_id() or public.is_owner());

grant select (id, event_id, host_id, display_name, stars, tags, review, host_reply, hidden, created_at) on public.ratings to anon, authenticated;

-- reports: only the owner reads them; written by a function (phase 6)
create policy reports_owner on public.reports for select to authenticated using (public.is_owner());

grant select on public.reports to authenticated;

-- interest: you see and can stop your own; the owner exports all; hosts only get interest_count()
create policy interest_read on public.interest for select to authenticated using (user_id = auth.uid() or public.is_owner());

create policy interest_stop on public.interest for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select on public.interest to authenticated;

grant update (opted_out_at) on public.interest to authenticated;

-- views and functions the site calls
grant select on public.event_cards, public.host_cards to anon, authenticated;

grant execute on function public.event_detail(text, text), public.seats_left(uuid) to anon, authenticated;

grant execute on function public.place_hold(uuid, int, text), public.register_interest(uuid, boolean, text, text),
  public.interest_count(uuid) to authenticated;

grant execute on function public.is_owner(), public.my_host_id(), public.event_is_live(uuid), public.setting_int(text),
  public.owns_event(uuid), public.has_booking(uuid, boolean), public.new_event_code(),
  public.valid_guest_questions(jsonb) to anon, authenticated;
