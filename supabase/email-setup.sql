-- Booking emails: run once in Supabase -> SQL editor, AFTER the migration 20261218000000_booking_emails.sql.
-- Before running it, add your Resend key in Supabase -> Project Settings -> Vault -> Add new secret:
--   Name: resend_api_key    Secret: your Resend API key (the same kind of key as RESEND_API_KEY in Vercel)
-- Never paste the key into this file or into chat.
-- 1. pg_net lets the database call Resend.
create extension if not exists pg_net with schema extensions;

-- 2. pg_cron jobs: retry unsent emails every 10 minutes; reminders at 18:00 India time (12:30 UTC) for dates tomorrow.
create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule('tickkut-email-retry', '*/10 * * * *', $$select public.send_pending_emails()$$);

select cron.schedule('tickkut-email-reminders', '30 12 * * *', $$select public.queue_reminders()$$);

-- 3. Send anything that queued up before this setup.
select public.send_pending_emails();
