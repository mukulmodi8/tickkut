-- Checks for the security fixes (20261210000000_security_fixes.sql). Runs after 98-booking-fixes-check.sql.
reset role;

insert into auth.users (id, email) values ('99999999-9999-9999-9999-999999999901', 'fix99@example.com');

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-000000009901', 'inv99code', 'invite-test-99', 'aaaaaaaa-0000-0000-0000-000000000001', 'Invite Test', 'event', 'House Party', 'Jabalpur', 'Gorakhpur', 'published', 'link_only', 4);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-000000009901', 'eeeeeeee-0000-0000-0000-000000009901', now() + interval '2 days', 10);

insert into public.tiers (id, event_id, name, price_paise) values
  ('7e000000-0000-0000-0000-000000009901', 'eeeeeeee-0000-0000-0000-000000009901', 'Free', 0);

insert into public.event_secrets (event_id, invite_code_hash) values
  ('eeeeeeee-0000-0000-0000-000000009901', encode(sha256(convert_to('SECRET99', 'UTF8')), 'hex'));

set role authenticated;

select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999901', false);

-- ---- invite codes: wrong tries are counted and stop at 10 an hour ----
do $$
declare i int;
begin
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', 'SECRET99', 'v1');
    raise exception 'FAIL booked with a code passed straight to start_booking, without check_invite';
  exception when raise_exception then if sqlerrm <> 'invite_code_wrong' then raise; end if; end;
  for i in 1..10 loop
    if public.check_invite('5e550000-0000-0000-0000-000000009901', 'GUESS' || i) <> 'wrong' then raise exception 'FAIL wrong code % not refused', i; end if;
  end loop;
  if public.check_invite('5e550000-0000-0000-0000-000000009901', 'secret99') <> 'too_many_tries' then raise exception 'FAIL 11th try allowed'; end if;
  raise notice 'PASS invite codes allow 10 wrong tries an hour, then stop';
end $$;

reset role;

update public.invite_attempts set tried_at = now() - interval '2 hours' where user_id = '99999999-9999-9999-9999-999999999901';

set role authenticated;

do $$ begin
  if public.check_invite('5e550000-0000-0000-0000-000000009901', ' secret99 ') <> 'ok' then raise exception 'FAIL right code refused after the hour'; end if;
  perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', null, 'v1');
  if public.check_invite('5e550000-0000-0000-0000-000000009802', 'ANY') <> 'not_needed' then raise exception 'FAIL code asked on a public event'; end if;
  begin perform * from public.invite_attempts; raise exception 'FAIL guests can read invite tries';
  exception when insufficient_privilege then null; end;
  raise notice 'PASS the right code books after the wait; tries stay private';
end $$;

-- ---- hosts cannot rename themselves ----
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  update public.hosts set public_name = 'Tickkut Official' where profile_id = auth.uid();
  raise exception 'FAIL host renamed itself';
exception when insufficient_privilege then raise notice 'PASS hosts cannot rename themselves';
end $$;

reset role;

-- ---- visitors cannot see a host's account id; host pages still work ----
set role anon;

do $$ begin
  begin perform profile_id from public.hosts; raise exception 'FAIL visitors see host account ids';
  exception when insufficient_privilege then null; end;
  if not exists (select 1 from public.host_cards) then raise exception 'FAIL host cards empty for visitors'; end if;
  if not exists (select 1 from public.event_cards) then raise exception 'FAIL event cards empty for visitors'; end if;
  begin perform * from public.enquiries; raise exception 'FAIL visitors read enquiries';
  exception when insufficient_privilege then null; end;
  begin insert into public.enquiries (city, name, hosts_what, consent_text, email) values ('Bhopal', 'Bot', 'spam', 'x', 'a@b.co'); raise exception 'FAIL visitors write enquiries directly';
  exception when insufficient_privilege then null; end;
  raise notice 'PASS visitors see no host account ids and cannot touch enquiries directly';
end $$;

reset role;

-- ---- consent words come from the database, not the browser ----
set role authenticated;

select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999901', false);

do $$ begin
  perform public.register_interest('eeeeeeee-0000-0000-0000-000000000003', true, 'I agree to everything forever', '2026-12-04');
  if (select consent_text from public.interest where user_id = auth.uid()) <> 'Also tell me about similar events in my city' then
    raise exception 'FAIL consent words taken from the browser';
  end if;
  begin perform public.register_interest('eeeeeeee-0000-0000-0000-000000000003', true, 'x', '1999-01-01');
    raise exception 'FAIL unknown consent version accepted';
  exception when raise_exception then if sqlerrm <> 'bad_consent_version' then raise; end if; end;
  raise notice 'PASS consent words are the ones kept for that version';
end $$;

reset role;

select set_config('request.jwt.claim.sub', '', false);
