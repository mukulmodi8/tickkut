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

-- Supabase keeps add-ons in the "extensions" schema and secrets in Vault (vault.decrypted_secrets).
create schema extensions;

create extension pgcrypto with schema extensions;

create schema vault;

create table vault.decrypted_secrets (name text primary key, decrypted_secret text not null, created_at timestamptz not null default now());

insert into vault.decrypted_secrets (name, decrypted_secret) values ('razorpay_key_secret', 'test_secret_for_local_checks');
