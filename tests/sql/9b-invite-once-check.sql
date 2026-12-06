-- Invite codes count for one booking: after a right code books once, the next booking needs the code again.
-- Runs after 99 (event 9901 has code SECRET99, guest 9999..01).
set role authenticated;

select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999901', false);

do $$ begin
  if public.check_invite('5e550000-0000-0000-0000-000000009901', 'secret99') <> 'ok' then raise exception 'FAIL right code refused'; end if;
  perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', null, 'v1');
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL booked again with an empty code box';
  exception when raise_exception then if sqlerrm <> 'invite_code_wrong' then raise; end if; end;
  raise notice 'PASS a right invite code counts for one booking only';
end $$;

reset role;

update public.invite_attempts set tried_at = now() - interval '11 minutes' where user_id = '99999999-9999-9999-9999-999999999901';

set role authenticated;

do $$ begin
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', null, 'v1');
    raise exception 'FAIL an old code check still books';
  exception when raise_exception then if sqlerrm <> 'invite_code_wrong' then raise; end if; end;
  raise notice 'PASS a code check older than 10 minutes does not book';
end $$;

reset role;
