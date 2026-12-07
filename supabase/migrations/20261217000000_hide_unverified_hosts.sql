-- Hide unchecked hosts (decided 2026-12-07). Without SMS anyone signed in can apply as a host (20261216), so a host's
-- events and host page stay hidden from guests until the owner approves the host (hosts.status = 'approved').
-- Pending hosts can still create and publish events from their dashboard (with the new-host limits); guests see them
-- the moment the owner approves. This covers: event lists (event_cards), event pages and invite links (event_detail via
-- event_is_live), bookings (start_booking via event_is_live), ended-event pages (past_event) and host pages (host_cards).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

create or replace function public.event_is_live(p_event uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.events e join public.hosts h on h.id = e.host_id
    where e.id = p_event and h.status = 'approved'
      and (e.status = 'coming_soon' or (e.status = 'published' and exists (
        select 1 from public.sessions s where s.event_id = e.id and s.cancelled_at is null and s.starts_at > now()))));
$$;

drop policy events_read on public.events;

create policy events_read on public.events for select using (
  (privacy = 'public' and status in ('coming_soon', 'published')
     and exists (select 1 from public.hosts h where h.id = host_id and h.status = 'approved'))
  or host_id = public.my_host_id()
  or public.is_owner()
  or public.has_booking(id));

drop policy hosts_read on public.hosts;

create policy hosts_read on public.hosts for select
  using (status = 'approved' or profile_id = auth.uid() or public.is_owner());

create or replace function public.past_event(p_slug text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('slug', e.slug, 'title', e.title, 'tagline', e.tagline, 'kind', e.kind, 'category', e.category,
    'city', e.city, 'area', e.area, 'status', e.status, 'host_slug', h.slug, 'host_name', h.public_name,
    'last_start', (select max(s.starts_at) from public.sessions s where s.event_id = e.id and s.cancelled_at is null))
  from public.events e join public.hosts h on h.id = e.host_id
  where e.slug = p_slug and e.privacy = 'public' and h.status = 'approved'
    and (e.status in ('ended', 'cancelled') or (e.status = 'published' and not public.event_is_live(e.id)))
  limit 1;
$$;
