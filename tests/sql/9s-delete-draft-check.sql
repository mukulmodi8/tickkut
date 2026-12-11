-- Checks for 20270108000000_delete_draft.sql. Runs after 9r (uses 9q's events of host 1111..: 'Manual Phases' and
-- 'Phased Workshop' are drafts without bookings; 9q1 'Phase Night' is on sale and has bookings).

set role authenticated;

select set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);

do $$
begin
  perform public.delete_draft((select id from public.events where title = 'Phased Workshop'));
  raise exception 'FAIL a guest deleted a host''s draft';
exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if;
end $$;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare v uuid := (select id from public.events where title = 'Manual Phases');
begin
  perform public.delete_draft(v);
  if exists (select 1 from public.events where id = v) or exists (select 1 from public.sessions where event_id = v)
     or exists (select 1 from public.tiers where event_id = v) then
    raise exception 'FAIL the draft or its dates and tickets are still there';
  end if;
  begin
    perform public.delete_draft('eeeeeeee-0000-0000-0000-0000000009b1');
    raise exception 'FAIL deleted an event that is on sale';
  exception when raise_exception then if sqlerrm <> 'not_a_draft' then raise; end if; end;
end $$;

reset role;

update public.events set status = 'draft' where id = 'eeeeeeee-0000-0000-0000-0000000009b1';

set role authenticated;

do $$
begin
  begin
    perform public.delete_draft('eeeeeeee-0000-0000-0000-0000000009b1');
    raise exception 'FAIL deleted a draft that has bookings';
  exception when raise_exception then if sqlerrm <> 'draft_has_bookings' then raise; end if; end;
  raise notice 'PASS a host deletes their own draft (with its dates and tickets) only when it never had a booking; nobody else can';
end $$;

reset role;

update public.events set status = 'published' where id = 'eeeeeeee-0000-0000-0000-0000000009b1';
