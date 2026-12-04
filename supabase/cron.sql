-- Run once in Supabase -> SQL editor. It switches on the pg_cron extension, then
-- every night at 03:00 India time (21:30 UTC) clears old personal data and expired holds (see purge_personal_data()).
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('tickkut-nightly-purge', '30 21 * * *', $$select public.purge_personal_data()$$);
