-- ONE TIME, for a database that was set up by pasting SQL (before the GitHub integration was switched on).
-- It writes down that the migration files below are already in this database, so the automatic deploy
-- (Supabase GitHub integration) does not run them a second time. It changes no tables, data or security rules.
--
-- Paste it in Supabase -> SQL Editor and press Run ONCE, only after every file below has been run in this project.
-- It stops with an error (and writes nothing) if the newest one, 20261226000000_host_instagram.sql, is missing.
-- A newer migration file that is not in this list will be run by the automatic deploy, as it should.

do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'hosts' and column_name = 'instagram') then
    raise exception 'Run supabase/migrations/20261226000000_host_instagram.sql (and any other missing file) first, then run this again.';
  end if;
end $$;

create schema if not exists supabase_migrations;

create table if not exists supabase_migrations.schema_migrations (version text not null primary key, statements text[], name text);

insert into supabase_migrations.schema_migrations (version, name) values
  ('20261204000000', 'init'),
  ('20261205000000', 'guest_questions_more'),
  ('20261205010000', 'bookings'),
  ('20261205020000', 'enquiries'),
  ('20261206000000', 'host_tools'),
  ('20261207000000', 'audit_fixes'),
  ('20261208000000', 'payments'),
  ('20261209000000', 'booking_fixes'),
  ('20261210000000', 'security_fixes'),
  ('20261211000000', 'seo'),
  ('20261212000000', 'invite_code_once'),
  ('20261213000000', 'guest_list'),
  ('20261214000000', 'question_types'),
  ('20261215000000', 'fee_rules'),
  ('20261216000000', 'hosts_without_sms'),
  ('20261217000000', 'hide_unverified_hosts'),
  ('20261218000000', 'booking_emails'),
  ('20261219000000', 'skip_stale_emails'),
  ('20261220000000', 'email_address_dedupe'),
  ('20261221000000', 'owner_admin'),
  ('20261222000000', 'audit_fixes_2'),
  ('20261223000000', 'more_categories'),
  ('20261224000000', 'booking_phone'),
  ('20261225000000', 'been_before'),
  ('20261226000000', 'host_instagram')
on conflict (version) do nothing;

select count(*) as migrations_marked_done from supabase_migrations.schema_migrations;
