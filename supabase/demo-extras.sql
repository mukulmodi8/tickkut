-- DEMO DATABASE ONLY. Never run this on the real Tickkut database.
-- In the demo, anyone who signs up as a host is approved straight away, so you can show a host the whole flow
-- (sign up, create an event, see it live, book it, check in) without approving them by hand on /admin.

create function public.demo_auto_approve_host() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.status := 'approved';
  new.verified_at := now();
  return new;
end;
$$;

create trigger demo_auto_approve_host before insert on public.hosts
for each row execute function public.demo_auto_approve_host();
