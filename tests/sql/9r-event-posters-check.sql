-- Checks for 20270107000000_event_posters.sql. Runs after 9q-ticket-phases-check.sql (uses its event 9q1 of host 1111..).

set role authenticated;

select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

do $$
declare
  v uuid := 'eeeeeeee-0000-0000-0000-0000000009b1';
  p text := 'eeeeeeee-0000-0000-0000-0000000009b1/1796987000000.webp';
begin
  if public.set_poster(v, p) is not null then raise exception 'FAIL first poster should have no old path'; end if;
  if (select poster_path from public.events where id = v) <> p then raise exception 'FAIL poster path not saved'; end if;
  if public.set_poster(v, 'eeeeeeee-0000-0000-0000-0000000009b1/1796987999999.webp') <> p then raise exception 'FAIL replacing did not return the old path'; end if;
  begin
    perform public.set_poster(v, 'eeeeeeee-0000-0000-0000-000000000001/1796987000000.webp');
    raise exception 'FAIL a path in another event''s folder was accepted';
  exception when raise_exception then if sqlerrm <> 'bad_poster' then raise; end if; end;
  begin
    perform public.set_poster(v, 'https://example.com/x.webp');
    raise exception 'FAIL an outside address was accepted';
  exception when raise_exception then if sqlerrm <> 'bad_poster' then raise; end if; end;
  begin
    update public.events set poster_path = 'https://example.com/x.webp' where id = v;
    raise exception 'FAIL the host changed poster_path directly';
  exception when insufficient_privilege then null; end;
  if not public.owns_event(v::text) or public.owns_event('not-a-uuid') then raise exception 'FAIL owns_event'; end if;
  perform set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', false);
  begin
    perform public.set_poster(v, null);
    raise exception 'FAIL a guest removed the host''s poster';
  exception when raise_exception then if sqlerrm <> 'not_found' then raise; end if; end;
  if public.owns_event(v::text) then raise exception 'FAIL a guest owns the event'; end if;
  perform set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);
  perform public.set_poster(v, null);
  if (select poster_path from public.events where id = v) is not null then raise exception 'FAIL poster not removed'; end if;
  raise notice 'PASS a host sets, replaces and removes a poster only inside its event''s folder; nobody else can';
end $$;

reset role;
