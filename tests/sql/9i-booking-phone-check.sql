-- Checks for 20261224000000_booking_phone.sql. Runs after 9h-owner-admin-check.sql.
-- 9999..901 (fix99@example.com) has no phone on the account; 3333.. has the SMS-checked phone +919800000003.

reset role;

insert into public.events (id, code, slug, host_id, title, kind, category, city, area, venue_name, status, privacy, max_per_booking) values
  ('eeeeeeee-0000-0000-0000-0000000009c0', 'phone9ic', 'phone-test-9i', 'aaaaaaaa-0000-0000-0000-000000000001', 'Phone Test', 'workshop', 'Art & Craft', 'Jabalpur', 'Napier Town', 'Mitti Studio', 'published', 'public', 4);

insert into public.sessions (id, event_id, starts_at, capacity) values
  ('5e550000-0000-0000-0000-0000000009c1', 'eeeeeeee-0000-0000-0000-0000000009c0', now() + interval '6 days', 20),
  ('5e550000-0000-0000-0000-0000000009c2', 'eeeeeeee-0000-0000-0000-0000000009c0', now() + interval '7 days', 20);

insert into public.tiers (id, event_id, name, price_paise) values
  ('7e000000-0000-0000-0000-0000000009c0', 'eeeeeeee-0000-0000-0000-0000000009c0', 'Free', 0);

do $$ begin
  if exists (select 1 from pg_proc where proname = 'start_booking' and pronargs = 5) then raise exception 'FAIL the old 5-argument start_booking is still there'; end if;
  if has_function_privilege('anon', 'public.start_booking(uuid, jsonb, jsonb, text, text, text, boolean)', 'execute') then raise exception 'FAIL signed-out visitors can book'; end if;
  raise notice 'PASS start_booking now takes a phone, and only signed-in people can run it';
end $$;

set role authenticated;

select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999901', false);

do $$ begin
  begin
    perform public.start_booking('5e550000-0000-0000-0000-0000000009c1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009c0","qty":1}]', '{}', null, 'v1', '12345');
    raise exception 'FAIL a bad mobile number was taken';
  exception when raise_exception then if sqlerrm <> 'phone_invalid' then raise; end if; end;
  begin
    perform public.start_booking('5e550000-0000-0000-0000-0000000009c1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009c0","qty":1}]', '{}', null, 'v1', '5876543210');
    raise exception 'FAIL a number starting with 5 was taken';
  exception when raise_exception then if sqlerrm <> 'phone_invalid' then raise; end if; end;
  -- since 20261229000000_profile_edit.sql a guest can change or remove their saved number on /account, but only a real one
  begin
    update public.profiles set contact_phone = '+91500000000' where id = auth.uid();
    raise exception 'FAIL a guest saved a bad number';
  exception when check_violation then null; end;
  raise notice 'PASS bad mobile numbers are refused, also when a guest edits their saved number';
end $$;

select public.start_booking('5e550000-0000-0000-0000-0000000009c1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009c0","qty":1}]', '{}', null, 'v1', '+91 98765-43210');

select public.start_booking('5e550000-0000-0000-0000-0000000009c2', '[{"tier_id":"7e000000-0000-0000-0000-0000000009c0","qty":1}]', '{}', null, 'v1', null);

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

select public.start_booking('5e550000-0000-0000-0000-0000000009c1', '[{"tier_id":"7e000000-0000-0000-0000-0000000009c0","qty":1}]', '{}', null, 'v1', '09111111111');

reset role;

do $$ begin
  if (select contact_phone from public.profiles where id = '99999999-9999-9999-9999-999999999901') <> '+919876543210' then
    raise exception 'FAIL the typed number was not saved for next time';
  end if;
  if (select count(*) from public.bookings where event_id = 'eeeeeeee-0000-0000-0000-0000000009c0'
      and user_id = '99999999-9999-9999-9999-999999999901' and guest_phone = '+919876543210') <> 2 then
    raise exception 'FAIL the booking does not carry the typed (or saved) number';
  end if;
  raise notice 'PASS the typed number goes on the booking as +91..., and is reused when the next booking sends none';
end $$;

do $$ begin
  if (select guest_phone from public.bookings where event_id = 'eeeeeeee-0000-0000-0000-0000000009c0'
      and user_id = '33333333-3333-3333-3333-333333333333') <> '+919800000003' then
    raise exception 'FAIL a typed number replaced the SMS-checked one';
  end if;
  if (select contact_phone from public.profiles where id = '33333333-3333-3333-3333-333333333333') is not null then
    raise exception 'FAIL a typed number was saved for an account that has a checked phone';
  end if;
  if (select phone from public.profiles where id = '99999999-9999-9999-9999-999999999901') is not null then
    raise exception 'FAIL a typed number became a sign-in / invite number';
  end if;
  raise notice 'PASS the SMS-checked phone still wins, and a typed number never becomes a sign-in or invite number';
end $$;

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  if not exists (select 1 from jsonb_array_elements(public.host_guest_list('eeeeeeee-0000-0000-0000-0000000009c0')->'guests') g
                 where g->>'phone' = '+919876543210') then
    raise exception 'FAIL the host does not see the typed number';
  end if;
  raise notice 'PASS the host sees the guest''s mobile number on the guest list';
end $$;

reset role;
