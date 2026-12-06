-- SEO checks: past_event() shows ended public events only, and never the address.
reset role;

do $$
declare v uuid; v_slug text; v_old public.events.status%type; v_priv public.events.privacy%type; j jsonb;
begin
  select id, slug, status, privacy into v, v_slug, v_old, v_priv from public.events where privacy = 'public' limit 1;
  if public.event_is_live(v) and public.past_event(v_slug) is not null then raise exception 'FAIL a live event shows as past'; end if;
  update public.events set status = 'ended' where id = v;
  j := public.past_event(v_slug);
  if j is null or j->>'title' is null then raise exception 'FAIL an ended public event has no past page'; end if;
  if j ? 'full_address' or j ? 'invite_code' or j ? 'map_link' then raise exception 'FAIL past_event leaks private fields'; end if;
  update public.events set privacy = 'link_only' where id = v;
  if public.past_event(v_slug) is not null then raise exception 'FAIL a link-only event shows as past'; end if;
  update public.events set status = v_old, privacy = v_priv where id = v;
  raise notice 'PASS past_event shows ended public events only, without the address';
end $$;

set role anon;

do $$ begin
  perform public.past_event('no-such-event');
  raise notice 'PASS visitors can call past_event';
end $$;

reset role;
