-- Checks for the audit fixes (20261207000000_audit_fixes.sql). Runs after 93-host-tools-check.sql.
reset role;

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-000000000094', 'lim94code', 'limit-test', 'aaaaaaaa-0000-0000-0000-000000000001', 'Limit Test', 'event', 'Meetups', 'Jabalpur', 'Civil Lines', 'published', 'public', 2);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-000000000094', 'eeeeeeee-0000-0000-0000-000000000094', now() + interval '6 days', 10);

insert into public.tiers (id, event_id, name, price_paise, sort) values
  ('7e000000-0000-0000-0000-000000000094', 'eeeeeeee-0000-0000-0000-000000000094', 'Free entry', 0, 0);

-- ---- as the host: no direct writes, only save_event() / cancel_date() ----
set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  begin
    update public.events set status = 'draft' where id = 'eeeeeeee-0000-0000-0000-000000000094';
    raise exception 'FAIL host changed an event directly';
  exception when insufficient_privilege then null; end;
  begin
    update public.sessions set cancelled_at = now() where id = '5e550000-0000-0000-0000-000000000094';
    raise exception 'FAIL host called off a date directly';
  exception when insufficient_privilege then null; end;
  begin
    insert into public.sessions (event_id, starts_at, capacity) values ('eeeeeeee-0000-0000-0000-000000000094', now() - interval '1 day', 5);
    raise exception 'FAIL host added a date directly';
  exception when insufficient_privilege then null; end;
  begin
    delete from public.tiers where id = '7e000000-0000-0000-0000-000000000094';
    raise exception 'FAIL host deleted a ticket type directly';
  exception when insufficient_privilege then null; end;
  begin
    update public.event_secrets set full_address = 'x' where event_id = 'eeeeeeee-0000-0000-0000-000000000001';
    raise exception 'FAIL host changed an address directly';
  exception when insufficient_privilege then null; end;
  if (select count(*) from public.events where id = 'eeeeeeee-0000-0000-0000-000000000094') <> 1 then raise exception 'FAIL host can no longer see own event'; end if;
  raise notice 'PASS hosts change events only through save_event and cancel_date';
end $$;

-- ---- the ticket limit is per person per date ----
select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$ begin
  perform public.start_booking('5e550000-0000-0000-0000-000000000094', '[{"tier_id":"7e000000-0000-0000-0000-000000000094","qty":2}]', '{}', null, 'v1');
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000000094', '[{"tier_id":"7e000000-0000-0000-0000-000000000094","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL same guest booked past the per-person limit';
  exception when raise_exception then if sqlerrm <> 'over_limit' then raise; end if; end;
  if public.seats_left('5e550000-0000-0000-0000-000000000094') <> 8 then raise exception 'FAIL seats wrong after refused booking'; end if;
  raise notice 'PASS one guest cannot book a free event past the per-person limit';
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$ begin
  perform public.start_booking('5e550000-0000-0000-0000-000000000094', '[{"tier_id":"7e000000-0000-0000-0000-000000000094","qty":2}]', '{}', null, 'v1');
  if public.seats_left('5e550000-0000-0000-0000-000000000094') <> 6 then raise exception 'FAIL another guest could not book'; end if;
  raise notice 'PASS the limit does not block other guests';
end $$;

-- ---- "I'm interested" again after "Stop messages" ----
do $$
declare v_stop timestamptz; v_similar boolean;
begin
  if (select status from public.events where id = 'eeeeeeee-0000-0000-0000-000000000003') <> 'coming_soon' then raise exception 'FAIL test event is no longer coming soon'; end if;
  update public.interest set opted_out_at = now() where user_id = auth.uid() and event_id = 'eeeeeeee-0000-0000-0000-000000000003';
  if not found then raise exception 'FAIL no interest record to stop'; end if;
  perform public.register_interest('eeeeeeee-0000-0000-0000-000000000003', true, 'Also tell me about similar events in my city', '2026-12-07');
  select opted_out_at, consent_similar into v_stop, v_similar from public.interest where user_id = auth.uid() and event_id = 'eeeeeeee-0000-0000-0000-000000000003';
  if v_stop is not null then raise exception 'FAIL interest stayed stopped after tapping again'; end if;
  if not v_similar then raise exception 'FAIL new consent not saved'; end if;
  if (select count(*) from public.interest where user_id = auth.uid()) <> 1 then raise exception 'FAIL tapping again made a second record'; end if;
  raise notice 'PASS I''m interested switches back on after Stop messages';
end $$;

reset role;
