-- Delete draft (decided 2026-12-11): a host can delete their own event while it is a draft and has never had a booking
-- (any booking, even a cancelled or unpaid one, keeps the event, so guests' records and payments stay traceable).
-- Its dates, tickets, phases and interest list go with it (on delete cascade). Returns the poster path, so the app can
-- delete the poster file too. Safe to run again. Style note (see init): no blank lines inside function bodies.

create or replace function public.delete_draft(p_event uuid) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_event public.events%rowtype;
begin
  if not public.owns_event(p_event::text) then raise exception 'not_found'; end if;
  select * into v_event from public.events where id = p_event for update;
  if v_event.status <> 'draft' then raise exception 'not_a_draft'; end if;
  if exists (select 1 from public.bookings where event_id = p_event) then raise exception 'draft_has_bookings'; end if;
  delete from public.events where id = p_event;
  return v_event.poster_path;
end;
$$;

revoke execute on function public.delete_draft(uuid) from public, anon;

grant execute on function public.delete_draft(uuid) to authenticated;
