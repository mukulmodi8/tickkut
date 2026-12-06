-- SEO: an event page stays up after the event is over (old shares and search results keep working).
-- Returns only what the "this event has ended" page shows: no address, no invite code, no guests. Public events only.
create function public.past_event(p_slug text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('slug', e.slug, 'title', e.title, 'tagline', e.tagline, 'kind', e.kind, 'category', e.category,
    'city', e.city, 'area', e.area, 'status', e.status, 'host_slug', h.slug, 'host_name', h.public_name,
    'last_start', (select max(s.starts_at) from public.sessions s where s.event_id = e.id and s.cancelled_at is null))
  from public.events e join public.hosts h on h.id = e.host_id
  where e.slug = p_slug and e.privacy = 'public' and h.status in ('pending', 'approved')
    and (e.status in ('ended', 'cancelled') or (e.status = 'published' and not public.event_is_live(e.id)))
  limit 1;
$$;

revoke execute on function public.past_event(text) from public;

grant execute on function public.past_event(text) to anon, authenticated;
