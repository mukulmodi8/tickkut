-- Checks for 20261217000000_hide_unverified_hosts.sql. Runs after 9e-fee-rules-check.sql.
-- A new (pending) host with a published public event: guests see nothing until the owner approves the host.

reset role;

insert into auth.users (id, email) values ('66666666-6666-6666-6666-666666666666', 'new-host-9f@example.com');

insert into public.hosts (id, profile_id, slug, public_name, city) values
  ('aaaaaaaa-0000-0000-0000-000000000009', '66666666-6666-6666-6666-666666666666', 'new-host-9f', 'New Host', 'Jabalpur');

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-0000000009f0', 'unver9fcd', 'unverified-9f', 'aaaaaaaa-0000-0000-0000-000000000009', 'Unchecked Meetup', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'published', 'public', 2);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-0000000009f0', 'eeeeeeee-0000-0000-0000-0000000009f0', now() + interval '3 days', 20);

insert into public.tiers (id, event_id, name, price_paise) values
  ('7e000000-0000-0000-0000-0000000009f0', 'eeeeeeee-0000-0000-0000-0000000009f0', 'Free', 0);

set role anon;

do $$ begin
  if exists (select 1 from public.event_cards where slug = 'unverified-9f') then raise exception 'FAIL unchecked host event listed'; end if;
  if public.event_detail(p_slug => 'unverified-9f') is not null or public.event_detail(p_code => 'unver9fcd') is not null then
    raise exception 'FAIL unchecked host event page shows';
  end if;
  if exists (select 1 from public.host_cards where slug = 'new-host-9f') then raise exception 'FAIL unchecked host page shows'; end if;
  raise notice 'PASS events and pages of unchecked hosts stay hidden from guests';
end $$;

reset role;

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$ begin
  perform public.start_booking('5e550000-0000-0000-0000-0000000009f0', '[{"tier_id":"7e000000-0000-0000-0000-0000000009f0","qty":1}]', '{}', null, 'v1');
  raise exception 'FAIL booked an unchecked host event';
exception when raise_exception then
  if sqlerrm not in ('not_on_sale', 'session_closed') then raise; end if;
  raise notice 'PASS unchecked host events cannot be booked';
end $$;

select set_config('request.jwt.claim.sub', '66666666-6666-6666-6666-666666666666', false);

do $$ begin
  if not exists (select 1 from public.events where slug = 'unverified-9f') then raise exception 'FAIL host cannot see own event'; end if;
  if not exists (select 1 from public.hosts where slug = 'new-host-9f') then raise exception 'FAIL host cannot see own profile'; end if;
  raise notice 'PASS the unchecked host still sees their own profile and events';
end $$;

reset role;

update public.hosts set status = 'approved', verified_at = now() where slug = 'new-host-9f';

set role anon;

do $$ begin
  if not exists (select 1 from public.event_cards where slug = 'unverified-9f') or public.event_detail(p_slug => 'unverified-9f') is null
     or not exists (select 1 from public.host_cards where slug = 'new-host-9f') then
    raise exception 'FAIL event or host still hidden after approval';
  end if;
  raise notice 'PASS everything shows once the owner approves the host';
end $$;

reset role;

delete from public.events where id = 'eeeeeeee-0000-0000-0000-0000000009f0';

delete from public.hosts where id = 'aaaaaaaa-0000-0000-0000-000000000009';

delete from auth.users where id = '66666666-6666-6666-6666-666666666666';
