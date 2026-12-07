-- Hosts without SMS (decided 2026-12-07 for the free-events launch). Phone codes need an SMS provider and Indian DLT
-- registration, which are not set up, so nobody could verify a phone and become a host.
-- Now: any signed-in person can apply (the host still starts as 'pending', with the new-host limits). The phone number
-- they type goes into host_contacts, which only the owner can read, so the owner can call or WhatsApp them and then
-- approve them by hand (hosts.status = 'approved', verified_at = now() in the Supabase Table Editor).
-- When SMS is switched on later, put the old hosts_apply policy back (see 20261204000000_init.sql).
-- Style note (see init): statements separated by a blank line, no blank lines inside function bodies.

drop policy hosts_apply on public.hosts;

create policy hosts_apply on public.hosts for insert to authenticated
  with check (profile_id = auth.uid());

create table public.host_contacts (
  host_id uuid primary key references public.hosts (id) on delete cascade,
  phone text not null check (phone ~ '^\+91[6-9][0-9]{9}$'),
  created_at timestamptz not null default now()
);

alter table public.host_contacts enable row level security;

create policy host_contacts_add on public.host_contacts for insert to authenticated
  with check (host_id = public.my_host_id());

create policy host_contacts_owner_read on public.host_contacts for select to authenticated
  using (public.is_owner());

grant insert (host_id, phone) on public.host_contacts to authenticated;

grant select on public.host_contacts to authenticated;
