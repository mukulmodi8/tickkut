-- Hosts can add their Instagram username (optional) when they sign up. Event and host pages show an Instagram icon
-- that opens instagram.com/<username>. Stored without the @, lowercase: letters, digits, dots and underscores, up to 30.

alter table public.hosts add column instagram text check (instagram ~ '^[a-z0-9._]{1,30}$');

grant insert (instagram) on public.hosts to authenticated;

grant update (instagram) on public.hosts to authenticated;

grant select (instagram) on public.hosts to anon;

-- Same as 20261204000000_init.sql, plus instagram at the end (event_detail and host pages read this view).
create or replace view public.host_cards with (security_invoker = true) as
select h.slug, h.public_name as name, h.about, h.city, h.status = 'approved' as verified, h.avatar_colors as colors,
  case when r.n >= (select rating_min_show from public.app_settings) then round(r.avg_stars, 1) end as rating_avg,
  coalesce(r.n, 0)::int as rating_count,
  (select count(*) from public.events e where e.host_id = h.id and e.status in ('published', 'ended'))::int as events_hosted,
  h.instagram
from public.hosts h
left join lateral (select count(*) as n, avg(stars) as avg_stars from public.ratings x where x.host_id = h.id and not x.hidden) r on true;
