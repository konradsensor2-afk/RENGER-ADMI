-- =====================================================================
-- SK NEXILIS · RENGER RC 1.4 · Migracja 0010 (SERWER FIRMOWY)
--  1. most logowania: konto z Supabase CCTVG → sesja na serwerze firmowym
--  2. kontrola paki: zdjęcie przy wjeździe i wyjeździe, różnice, decyzja pracownika
--  3. awizacja w układzie formularza „Visitor Access Request Form”
-- =====================================================================
insert into public.sk_schema_version(version) values ('0010_serwer_paka_awizacja') on conflict do nothing;

-- ---------- 1. Most logowania ----------
create table if not exists public.sk_bridge_sessions (
  session_id uuid primary key, user_id uuid not null references public.sk_profiles(id) on delete cascade,
  mfa_at timestamptz, created_at timestamptz not null default now()
);
alter table public.sk_bridge_sessions enable row level security;

create or replace function public.sk_bridge_mfa_at() returns timestamptz
language sql stable security definer set search_path = public as $$
  select mfa_at from public.sk_bridge_sessions
   where session_id::text = auth.jwt() ->> 'session_id' and user_id = auth.uid()
$$;
create or replace function public.sk_mfa_ok() returns boolean language sql stable as $$
  select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2' or public.sk_bridge_mfa_at() is not null
$$;
create or replace function public.sk_recent_mfa(p_seconds int default 600) returns boolean language sql stable as $$
  select coalesce(public.sk_bridge_mfa_at() > now() - make_interval(secs => p_seconds), false)
      or (coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2' and exists (
        select 1 from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) a
         where a ->> 'method' = 'totp' and to_timestamp((a ->> 'timestamp')::bigint) > now() - make_interval(secs => p_seconds)))
$$;

-- Wywołuje wyłącznie funkcja most-logowania (service_role) po sprawdzeniu konta w Supabase CCTVG.
create or replace function public.sk_bridge_profile(p_user uuid, p_email text, p_name text, p_role text, p_active boolean)
returns void language plpgsql security definer set search_path = public as $$
declare o public.sk_profiles;
begin
  if p_role not in ('super_admin','komendant','ochrona','patrol','brak') then raise exception 'Nieznana rola'; end if;
  select * into o from public.sk_profiles where id = p_user for update;
  perform set_config('sk.rpc', 'on', true);
  if o.id is null then
    insert into public.sk_profiles(id, email, full_name, role, is_active) values (p_user, lower(p_email), p_name, p_role, p_active);
  elsif (o.role, o.is_active, o.full_name) is distinct from (p_role, p_active, coalesce(p_name, o.full_name)) then
    update public.sk_profiles set role = p_role, is_active = p_active, full_name = coalesce(p_name, full_name),
      sessions_revoked_after = case when (o.role, o.is_active) is distinct from (p_role, p_active) then now() - interval '1 second' else sessions_revoked_after end
     where id = p_user;
    if (o.role, o.is_active) is distinct from (p_role, p_active) then perform public.sk_kill_auth_sessions(p_user); end if;
  end if;
  perform set_config('sk.rpc', 'off', true);
end $$;
create or replace function public.sk_bridge_session(p_session uuid, p_user uuid, p_mfa_at timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.sk_bridge_sessions where created_at < now() - interval '30 days';
  insert into public.sk_bridge_sessions(session_id, user_id, mfa_at) values (p_session, p_user, p_mfa_at)
  on conflict (session_id) do update set mfa_at = excluded.mfa_at;
end $$;

-- ---------- 2. Kontrola paki ----------
create table if not exists public.sk_cargo_checks (
  id           uuid primary key default gen_random_uuid(),
  client_uuid  uuid unique,
  plate        text not null,
  status       text not null default 'otwarta' check (status in ('otwarta','zamknieta')),
  entry_at     timestamptz not null default now(),
  entry_by     uuid not null default auth.uid() references public.sk_profiles(id),
  entry_photo  text not null,
  entry_note   text check (char_length(entry_note) <= 1000),
  exit_at      timestamptz,
  exit_by      uuid references public.sk_profiles(id),
  exit_photo   text,
  analysis     jsonb,                       -- wynik porównania w telefonie (strefy zmian, dopasowanie ujęcia)
  ai           jsonb,                       -- opcjonalny opis różnic (funkcja kontrola-paki-ai)
  ai_runs      int not null default 0,
  verdict      text check (verdict in ('zgodny','roznica','podejrzane')),   -- decyzja PRACOWNIKA
  exit_note    text check (char_length(exit_note) <= 1000),
  incident_id  uuid references public.sk_incidents(id) on delete set null,
  created_at   timestamptz not null default now(),
  check ((status = 'otwarta') = (verdict is null))
);
create index if not exists sk_cargo_checks_plate_idx on public.sk_cargo_checks(plate, entry_at desc);
create index if not exists sk_cargo_checks_open_idx on public.sk_cargo_checks(entry_at desc) where status = 'otwarta';
create or replace function public.sk_cargo_norm() returns trigger language plpgsql as $$
begin new.plate := public.sk_norm_plate(new.plate);
  if length(new.plate) < 4 then raise exception 'Nieprawidłowy numer rejestracyjny'; end if; return new; end $$;
drop trigger if exists sk_cargo_norm on public.sk_cargo_checks;
create trigger sk_cargo_norm before insert on public.sk_cargo_checks for each row execute function public.sk_cargo_norm();

alter table public.sk_cargo_checks enable row level security;
drop policy if exists sk_cargo_select on public.sk_cargo_checks;
create policy sk_cargo_select on public.sk_cargo_checks for select to authenticated using (public.sk_is_staff());
drop policy if exists sk_cargo_insert on public.sk_cargo_checks;
create policy sk_cargo_insert on public.sk_cargo_checks for insert to authenticated with check (
  public.sk_is_staff() and entry_by = auth.uid() and split_part(entry_photo, '/', 1) = auth.uid()::text
  and status = 'otwarta' and verdict is null and exit_photo is null and exit_by is null and exit_at is null
  and analysis is null and ai is null and ai_runs = 0 and incident_id is null);

-- Wyjazd: zamyka kontrolę. Różnica lub podejrzenie → zgłoszenie z powiadomieniem Komendanta i Adama.
create or replace function public.sk_cargo_close(p_id uuid, p_exit_photo text, p_verdict text, p_analysis jsonb default null,
  p_note text default null, p_exit_at timestamptz default now()) returns uuid
language plpgsql security definer set search_path = public as $$
declare c public.sk_cargo_checks; v_inc uuid;
begin
  if not public.sk_is_staff() then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
  if p_verdict is null or p_verdict not in ('zgodny','roznica','podejrzane') then raise exception 'Wybierz wynik kontroli'; end if;
  if p_exit_photo is null or split_part(p_exit_photo, '/', 1) <> auth.uid()::text then raise exception 'Zdjęcie wyjazdowe musi pochodzić z Twojego telefonu' using errcode = '42501'; end if;
  if length(coalesce(p_analysis::text,'')) > 20000 then raise exception 'Za duży wynik porównania'; end if;
  select * into c from public.sk_cargo_checks where id = p_id for update;
  if c.id is null then raise exception 'Nie ma takiej kontroli'; end if;
  if c.status = 'zamknieta' then
    if c.exit_photo = p_exit_photo then return c.incident_id; end if;   -- ponowienie z kolejki offline
    raise exception 'Ta kontrola jest już zamknięta';
  end if;
  if p_verdict <> 'zgodny' then
    insert into public.sk_incidents(priority, location, description, form_data, user_id, occurred_at)
    values (case p_verdict when 'podejrzane' then 'wysoki' else 'normalny' end, 'Brama – kontrola paki',
      left('Pojazd ' || c.plate || ': ' || case p_verdict when 'podejrzane' then 'PODEJRZANA ZAWARTOŚĆ PAKI' else 'paka na wyjeździe inna niż na wjeździe' end
        || coalesce('. ' || nullif(btrim(p_note),''), ''), 2000),
      jsonb_build_object('module','cargo_check','manual_verdict',p_verdict,'cargo_check_id',c.id), auth.uid(), least(coalesce(p_exit_at, now()), now()))
    returning id into v_inc;
  end if;
  update public.sk_cargo_checks set status = 'zamknieta', exit_at = least(coalesce(p_exit_at, now()), now()), exit_by = auth.uid(),
    exit_photo = p_exit_photo, analysis = p_analysis, verdict = p_verdict, exit_note = left(nullif(btrim(p_note),''),1000), incident_id = v_inc
   where id = p_id;
  return v_inc;
end $$;

-- Zdjęcia paki widzi każdy pracownik ochrony i patrolu (na wyjeździe może stać inna osoba niż na wjeździe).
create or replace function public.sk_cargo_photo(p_name text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.sk_is_staff() and exists (select 1 from public.sk_cargo_checks where entry_photo = p_name or exit_photo = p_name)
$$;
do $$ begin
  if to_regclass('storage.objects') is null then return; end if;
  execute 'drop policy if exists sk_files_cargo_select on storage.objects';
  execute $p$create policy sk_files_cargo_select on storage.objects for select to authenticated
    using (bucket_id = 'sk-files' and public.sk_cargo_photo(name))$p$;
end $$;

-- ---------- 3. Awizacja w układzie firmowym ----------
alter table public.sk_awizacje add column if not exists form jsonb not null default '{}'::jsonb;
create or replace function public.sk_awizacja_form() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.email_id is not null and new.form = '{}'::jsonb then
    select coalesce(case when jsonb_typeof(parsed -> 'form') = 'object' then parsed -> 'form' end, '{}'::jsonb) into new.form
      from public.sk_email_inbox where id = new.email_id;
    new.form := coalesce(new.form, '{}'::jsonb);
  end if;
  return new;
end $$;
drop trigger if exists sk_awizacja_form on public.sk_awizacje;
create trigger sk_awizacja_form before insert on public.sk_awizacje for each row execute function public.sk_awizacja_form();

do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke all on public.sk_bridge_sessions from public, anon, authenticated;
    revoke all on public.sk_cargo_checks from public, anon, authenticated;
    grant select, insert on public.sk_cargo_checks to authenticated;
    grant select, insert, update, delete on public.sk_cargo_checks, public.sk_bridge_sessions to service_role;
    revoke execute on function public.sk_bridge_profile(uuid,text,text,text,boolean), public.sk_bridge_session(uuid,uuid,timestamptz), public.sk_awizacja_form() from public, anon, authenticated;
    grant execute on function public.sk_bridge_profile(uuid,text,text,text,boolean), public.sk_bridge_session(uuid,uuid,timestamptz) to service_role;
    revoke execute on function public.sk_bridge_mfa_at(), public.sk_cargo_close(uuid,text,text,jsonb,text,timestamptz), public.sk_cargo_photo(text) from public, anon;
    grant execute on function public.sk_bridge_mfa_at(), public.sk_cargo_close(uuid,text,text,jsonb,text,timestamptz), public.sk_cargo_photo(text) to authenticated;
  end if;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table public.sk_cargo_checks'; exception when duplicate_object then null; end;
  end if;
end $$;
