-- Removes everything sample-data.sql added (run before launch). Real hosts and events are not touched.
begin;
delete from public.bookings where event_id in (select e.id from public.events e join public.hosts h on h.id = e.host_id where h.profile_id in (select id from auth.users where email like '%@sample.tickkut.invalid'));
delete from public.events where host_id in (select id from public.hosts where profile_id in (select id from auth.users where email like '%@sample.tickkut.invalid'));
delete from public.hosts where profile_id in (select id from auth.users where email like '%@sample.tickkut.invalid');
delete from auth.users where email like '%@sample.tickkut.invalid';
commit;
