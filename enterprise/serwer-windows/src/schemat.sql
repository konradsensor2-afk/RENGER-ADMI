-- RENGER Serwer (Windows): środowisko zgodne z Supabase, na którym działają te same migracje i reguły RLS co na serwerze firmowym.
do $$ begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin bypassrls; end if;
end $$;
create extension if not exists pgcrypto;
create schema if not exists auth;
create schema if not exists storage;
create schema if not exists renger;
revoke all on schema renger from public;
grant usage on schema auth, public, storage to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;
alter default privileges in schema public grant execute on functions to service_role;

create table if not exists auth.users (
  id uuid primary key default gen_random_uuid(), email text not null unique check (email = lower(email)), encrypted_password text,
  email_confirmed_at timestamptz default now(), last_sign_in_at timestamptz, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table if not exists auth.sessions (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(), amr jsonb not null default '[]', aal text not null default 'aal1');
create table if not exists auth.refresh_tokens (
  hash text primary key, session_id uuid not null references auth.sessions(id) on delete cascade, created_at timestamptz not null default now(), used_at timestamptz, next_hash text);
create index if not exists refresh_tokens_session on auth.refresh_tokens(session_id);
create table if not exists auth.mfa_factors (
  id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade, friendly_name text, factor_type text not null default 'totp',
  status text not null default 'unverified', secret text not null, last_counter bigint not null default 0, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table if not exists auth.mfa_challenges (
  id uuid primary key default gen_random_uuid(), factor_id uuid not null references auth.mfa_factors(id) on delete cascade, created_at timestamptz not null default now(), tries int not null default 0);
create table if not exists auth.one_time_tokens (
  user_id uuid primary key references auth.users(id) on delete cascade, hash text not null, expires_at timestamptz not null, tries int not null default 0);
create or replace function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb) $$;
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(auth.jwt() ->> 'sub', '')::uuid $$;
create or replace function auth.role() returns text language sql stable as $$ select auth.jwt() ->> 'role' $$;
grant execute on function auth.jwt(), auth.uid(), auth.role() to anon, authenticated, service_role;

create table if not exists storage.buckets (id text primary key, name text not null, public boolean default false, file_size_limit bigint, allowed_mime_types text[], created_at timestamptz default now());
create table if not exists storage.objects (
  id uuid primary key default gen_random_uuid(), bucket_id text not null references storage.buckets(id), name text not null, owner uuid default auth.uid(), metadata jsonb not null default '{}',
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (bucket_id, name));
alter table storage.objects enable row level security;
alter table storage.buckets enable row level security;
grant select, insert, update, delete on storage.objects to authenticated, service_role;
grant select on storage.buckets to service_role;
create or replace function storage.foldername(name text) returns text[] language sql immutable as $$ select (string_to_array(name, '/'))[1:array_length(string_to_array(name, '/'), 1) - 1] $$;
create or replace function storage.filename(name text) returns text language sql immutable as $$ select (string_to_array(name, '/'))[array_length(string_to_array(name, '/'), 1)] $$;
grant execute on function storage.foldername(text), storage.filename(text) to anon, authenticated, service_role;

do $$ begin if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then create publication supabase_realtime; end if; end $$;

create table if not exists renger.migracje (nazwa text primary key, skrot text not null, kiedy timestamptz not null default now());
create table if not exists renger.odzyskiwanie (user_id uuid primary key references auth.users(id) on delete cascade, skrot text not null, utworzono timestamptz not null default now());
-- Zmiany w tabelach z publikacji supabase_realtime → powiadomienie dla programów (treść każdy odczytuje z własnymi uprawnieniami)
create or replace function renger.zmiana() returns trigger language plpgsql security definer set search_path = pg_catalog as $$
declare j jsonb := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
begin
  if j ? 'id' then perform pg_notify('renger_zmiana', json_build_object('t', tg_table_name, 'o', tg_op, 'id', j ->> 'id')::text); end if;
  return null;
end $$;
