-- Guest-list mode: only listed phones/emails can book a link-only event, even with the code.
-- Runs after 99 (event 9901 of host 1111.., code SECRET99). 3333.. has phone +919800000003, 2222.. is not listed.
set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  begin
    perform public.set_guest_list('eeeeeeee-0000-0000-0000-000000009901', true, array['hello there']);
    raise exception 'FAIL a bad entry was saved';
  exception when raise_exception then if sqlerrm not like 'bad_guest_entry%' then raise; end if; end;
  begin
    perform public.set_guest_list('eeeeeeee-0000-0000-0000-000000009901', true, array['', ' ']);
    raise exception 'FAIL an empty list was turned on';
  exception when raise_exception then if sqlerrm <> 'guest_list_empty' then raise; end if; end;
  begin
    perform public.set_guest_list('eeeeeeee-0000-0000-0000-000000000001', true, array['a@b.co']);
    raise exception 'FAIL guest list on a public event';
  exception when raise_exception then if sqlerrm <> 'guest_list_link_only' then raise; end if; end;
  if public.set_guest_list('eeeeeeee-0000-0000-0000-000000009901', true, array['98000 00003', 'Fix99@Example.com', '+91 98000-00003', '']) <> 2 then
    raise exception 'FAIL entries not cleaned to 2';
  end if;
  if public.host_guest_invites('eeeeeeee-0000-0000-0000-000000009901')->>'on' <> 'true' then raise exception 'FAIL host box does not show on'; end if;
  if public.event_access('eeeeeeee-0000-0000-0000-000000009901') <> 'guest_list' then raise exception 'FAIL access is not guest_list'; end if;
  raise notice 'PASS host saves a cleaned guest list and bad entries are refused';
end $$;

select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', false);

do $$ begin
  begin
    perform public.set_guest_list('eeeeeeee-0000-0000-0000-000000009901', false, '{}');
    raise exception 'FAIL a stranger changed the guest list';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  if public.host_guest_invites('eeeeeeee-0000-0000-0000-000000009901') is not null then raise exception 'FAIL a stranger read the guest list'; end if;
  perform public.check_invite('5e550000-0000-0000-0000-000000009901', 'secret99');
  begin
    perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', 'SECRET99', 'v1');
    raise exception 'FAIL someone off the list booked with the code';
  exception when raise_exception then if sqlerrm <> 'not_on_guest_list' then raise; end if; end;
  raise notice 'PASS people off the guest list cannot book, even with the code';
end $$;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$ begin
  perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', null, 'v1');
  raise notice 'PASS a guest on the list (by phone) books without a code';
end $$;

select set_config('request.jwt.claim.sub', '99999999-9999-9999-9999-999999999901', false);

do $$ begin
  perform public.start_booking('5e550000-0000-0000-0000-000000009901', '[{"tier_id":"7e000000-0000-0000-0000-000000009901","qty":1}]', '{}', null, 'v1');
  raise notice 'PASS a guest on the list (by email) books without a code';
end $$;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$ begin
  perform public.set_guest_list('eeeeeeee-0000-0000-0000-000000009901', false, '{}');
  if public.event_access('eeeeeeee-0000-0000-0000-000000009901') <> 'code' then raise exception 'FAIL turning it off did not bring the code back'; end if;
  raise notice 'PASS turning the guest list off goes back to the invite code';
end $$;

reset role;
