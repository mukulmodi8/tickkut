-- Minimal stand-ins for what Supabase provides, so the migration can be checked on a plain local Postgres.
-- NOT used on Supabase itself.

create role anon nologin;

create role authenticated nologin;

create schema auth;

create table auth.users (id uuid primary key, instance_id uuid, aud text, role text, email text, phone text, phone_confirmed_at timestamptz,
  raw_user_meta_data jsonb default '{}'::jsonb, created_at timestamptz, updated_at timestamptz);

create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

grant usage on schema auth to anon, authenticated;

grant execute on function auth.uid() to anon, authenticated;
