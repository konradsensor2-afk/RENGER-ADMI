-- =====================================================================
-- SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG
-- Migracja 0001: fundament Auth / role / RLS / Administrator Studio
--
-- Przeznaczenie: OSOBNY projekt Supabase należący do SK Nexilis.
-- Nie uruchamiać w projekcie sklepu CCTVG.
-- Brak ukrytego dostępu CCTVG: żadne konto nie jest tu wpisane na sztywno.
-- Pierwszego Super Administratora tworzy właściciel projektu
-- (SQL Editor, rola postgres) funkcją sk_bootstrap_first_super_admin().
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- 1. Profile i role
--    Role: super_admin, komendant, ochrona, patrol, brak (konto bez roli).
--    Rola dowódcy zmiany celowo NIE istnieje.
--    Rola nigdy nie jest wyliczana z imienia/nazwiska – tylko z zaproszenia
--    lub z decyzji Super Administratora.
-- ---------------------------------------------------------------------
create table if not exists public.sk_profiles (
  id                      uuid primary key references auth.users(id) on delete cascade,
  email                   text not null unique check (email = lower(btrim(email))),
  full_name               text check (full_name is null or char_length(full_name) <= 120),
  role                    text not null default 'brak'
                          check (role in ('super_admin','komendant','ochrona','patrol','brak')),
  is_active               boolean not null default false,
  phone                   text check (phone is null or char_length(phone) <= 32),
  ui_prefs                jsonb not null default '{}'::jsonb,
  sessions_revoked_after  timestamptz,               -- kontrola sesji: tokeny wydane wcześniej są nieważne
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now()
);
comment on table public.sk_profiles is 'Konta użytkowników RENGER (SK Nexilis). Rola tylko z zaproszenia lub decyzji Super Admina.';

-- ---------------------------------------------------------------------
-- 2. Funkcje pomocnicze (security definer, bez rekurencji RLS)
-- ---------------------------------------------------------------------
create or replace function public.sk_jwt_iat() returns timestamptz
language sql stable as $$
  select case when (auth.jwt() ->> 'iat') is null then null
              else to_timestamp((auth.jwt() ->> 'iat')::bigint) end
$$;

-- Rola bieżącego użytkownika – tylko gdy konto aktywne i sesja nie została unieważniona.
create or replace function public.sk_current_role() returns text
language sql stable security definer set search_path = public as $$
  select coalesce((
    select p.role from public.sk_profiles p
     where p.id = auth.uid()
       and p.is_active
       and (p.sessions_revoked_after is null
            or coalesce(public.sk_jwt_iat(), 'epoch'::timestamptz) > p.sessions_revoked_after)
  ), 'brak')
$$;

create or replace function public.sk_is_super_admin() returns boolean
language sql stable as $$ select public.sk_current_role() = 'super_admin' $$;

create or replace function public.sk_is_staff() returns boolean
language sql stable as $$ select public.sk_current_role() in ('super_admin','komendant','ochrona','patrol') $$;

create or replace function public.sk_is_supervisor() returns boolean
language sql stable as $$ select public.sk_current_role() in ('super_admin','komendant') $$;

-- 2FA: sesja podniesiona do poziomu aal2 (po weryfikacji TOTP)
create or replace function public.sk_mfa_ok() returns boolean
language sql stable as $$ select coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2' $$;

-- Dodatkowe potwierdzenie operacji krytycznej: weryfikacja TOTP nie starsza niż p_seconds
create or replace function public.sk_recent_mfa(p_seconds int default 600) returns boolean
language sql stable as $$
  select public.sk_mfa_ok() and exists (
    select 1 from jsonb_array_elements(coalesce(auth.jwt() -> 'amr', '[]'::jsonb)) a
     where a ->> 'method' in ('totp','mfa/totp','phone')
       and (a ->> 'timestamp')::bigint >= extract(epoch from now())::bigint - p_seconds
  )
$$;

create or replace function public.sk_admin_ok() returns boolean
language sql stable as $$ select public.sk_is_super_admin() and public.sk_mfa_ok() $$;

-- ---------------------------------------------------------------------
-- 3. Dziennik audytu (tylko dopisywanie) i powiadomienia
-- ---------------------------------------------------------------------
create table if not exists public.sk_audit_log (
  id          bigint generated always as identity primary key,
  at          timestamptz not null default now(),
  actor_id    uuid,
  actor_email text,
  action      text not null,
  target_type text,
  target_id   text,
  details     jsonb not null default '{}'::jsonb
);
create index if not exists sk_audit_log_at_idx on public.sk_audit_log (at desc);

create or replace function public.sk_audit(p_action text, p_target_type text, p_target_id text, p_details jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.sk_audit_log(actor_id, actor_email, action, target_type, target_id, details)
  values (auth.uid(), (select email from public.sk_profiles where id = auth.uid()),
          p_action, p_target_type, p_target_id, coalesce(p_details, '{}'::jsonb));
end $$;

create or replace function public.sk_audit_immutable() returns trigger
language plpgsql as $$
begin
  raise exception 'Dziennik audytu jest tylko do dopisywania (operacja % zablokowana)', tg_op;
end $$;
drop trigger if exists sk_audit_no_change on public.sk_audit_log;
create trigger sk_audit_no_change before update or delete on public.sk_audit_log
  for each row execute function public.sk_audit_immutable();

create table if not exists public.sk_notifications (
  id           bigint generated always as identity primary key,
  recipient_id uuid not null references public.sk_profiles(id) on delete cascade,
  kind         text not null,
  title        text not null,
  body         text,
  data         jsonb not null default '{}'::jsonb,
  created_at   timestamptz not null default now(),
  read_at      timestamptz
);
create index if not exists sk_notifications_recipient_idx on public.sk_notifications (recipient_id, created_at desc);

-- Powiadamia wszystkich aktywnych Super Adminów (+ opcjonalnie osobę, której dotyczy zmiana)
create or replace function public.sk_notify_admins(p_kind text, p_title text, p_body text, p_extra_recipient uuid default null, p_data jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  insert into public.sk_notifications(recipient_id, kind, title, body, data)
  select p.id, p_kind, p_title, p_body, coalesce(p_data,'{}'::jsonb)
    from public.sk_profiles p
   where (p.role = 'super_admin' and p.is_active) or p.id = p_extra_recipient;
end $$;

-- ---------------------------------------------------------------------
-- 4. Ochrona ostatniego aktywnego Super Administratora
-- ---------------------------------------------------------------------
create or replace function public.sk_guard_last_super_admin() returns trigger
language plpgsql security definer set search_path = public as $$
declare remaining int;
begin
  if tg_op = 'DELETE' then
    if old.role = 'super_admin' and old.is_active then
      select count(*) into remaining from public.sk_profiles
       where role = 'super_admin' and is_active and id <> old.id;
      if remaining = 0 then
        raise exception 'Nie można usunąć ostatniego aktywnego Super Administratora';
      end if;
    end if;
    return old;
  end if;
  if old.role = 'super_admin' and old.is_active
     and (new.role <> 'super_admin' or not new.is_active) then
    select count(*) into remaining from public.sk_profiles
     where role = 'super_admin' and is_active and id <> old.id;
    if remaining = 0 then
      raise exception 'Nie można odebrać uprawnień ani zablokować ostatniego aktywnego Super Administratora';
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists sk_profiles_guard on public.sk_profiles;
create trigger sk_profiles_guard before update or delete on public.sk_profiles
  for each row execute function public.sk_guard_last_super_admin();

-- Bezpośrednia zmiana roli / aktywności / unieważnienia sesji tylko przez funkcje RPC poniżej.
create or replace function public.sk_profiles_protect_columns() returns trigger
language plpgsql as $$
begin
  if current_setting('sk.rpc', true) is distinct from 'on'
     and current_user in ('authenticated','anon')
     and (new.role is distinct from old.role
          or new.is_active is distinct from old.is_active
          or new.email is distinct from old.email
          or new.sessions_revoked_after is distinct from old.sessions_revoked_after) then
    raise exception 'Zmiana roli, aktywności, e-maila lub sesji wymaga funkcji Administrator Studio';
  end if;
  return new;
end $$;
drop trigger if exists sk_profiles_protect on public.sk_profiles;
create trigger sk_profiles_protect before update on public.sk_profiles
  for each row execute function public.sk_profiles_protect_columns();

-- ---------------------------------------------------------------------
-- 5. Zaproszenia na zweryfikowane adresy służbowe
-- ---------------------------------------------------------------------
create table if not exists public.sk_verified_domains (
  domain      text primary key check (domain = lower(btrim(domain)) and domain ~ '^[a-z0-9.-]+\.[a-z]{2,}$'),
  verified_by uuid references public.sk_profiles(id),
  note        text,
  created_at  timestamptz not null default now()
);

create table if not exists public.sk_invitations (
  id          uuid primary key default gen_random_uuid(),
  email       text not null check (email = lower(btrim(email))),
  role        text not null check (role in ('super_admin','komendant','ochrona','patrol')),
  full_name   text,
  invited_by  uuid references public.sk_profiles(id),
  status      text not null default 'pending' check (status in ('pending','accepted','revoked','expired')),
  created_at  timestamptz not null default now(),
  expires_at  timestamptz not null default now() + interval '7 days',
  accepted_at timestamptz
);
create unique index if not exists sk_invitations_one_pending on public.sk_invitations (email) where status = 'pending';

-- Nowe konto w auth.users: profil tworzony z zaproszenia; bez zaproszenia konto jest nieaktywne i bez roli.
create or replace function public.sk_handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare inv public.sk_invitations;
begin
  select * into inv from public.sk_invitations
   where email = lower(new.email) and status = 'pending' and expires_at > now()
   order by created_at desc limit 1;
  if found then
    insert into public.sk_profiles(id, email, full_name, role, is_active)
    values (new.id, lower(new.email), inv.full_name, inv.role, true)
    on conflict (id) do nothing;
    update public.sk_invitations set status = 'accepted', accepted_at = now() where id = inv.id;
    insert into public.sk_audit_log(actor_id, actor_email, action, target_type, target_id, details)
    values (inv.invited_by, null, 'invitation.accepted', 'user', new.id::text,
            jsonb_build_object('email', lower(new.email), 'role', inv.role));
    perform public.sk_notify_admins('permissions', 'Nowe konto z zaproszenia',
            lower(new.email) || ' – rola: ' || inv.role, new.id);
  else
    insert into public.sk_profiles(id, email, role, is_active)
    values (new.id, lower(new.email), 'brak', false)
    on conflict (id) do nothing;
    perform public.sk_notify_admins('security', 'Konto bez zaproszenia',
            lower(new.email) || ' utworzyło konto bez zaproszenia – pozostaje zablokowane.', null);
  end if;
  return new;
end $$;
drop trigger if exists sk_on_auth_user_created on auth.users;
create trigger sk_on_auth_user_created after insert on auth.users
  for each row execute function public.sk_handle_new_user();

-- ---------------------------------------------------------------------
-- 6. Urządzenia (dwa telefony służbowe + komputery), blokowanie zgubionych
-- ---------------------------------------------------------------------
create table if not exists public.sk_devices (
  id               uuid primary key default gen_random_uuid(),
  label            text not null check (char_length(label) between 1 and 80),
  platform         text not null check (platform in ('android','windows','web')),
  device_key_hash  text unique,               -- skrót identyfikatora instalacji (nie surowy identyfikator)
  assigned_user_id uuid references public.sk_profiles(id) on delete set null,
  status           text not null default 'pending' check (status in ('pending','active','blocked','lost','retired')),
  registered_at    timestamptz not null default now(),
  last_seen_at     timestamptz,
  last_sync_at     timestamptz,
  app_version      text,
  notes            text
);

-- ---------------------------------------------------------------------
-- 7. Konfiguracja modułów (z historią wersji) i lista zatwierdzonych nadawców
-- ---------------------------------------------------------------------
create table if not exists public.sk_settings (
  key        text primary key check (key ~ '^[a-z0-9_.]{2,80}$'),
  scope      text not null default 'system' check (scope in ('system','operational')),
  value      jsonb not null default '{}'::jsonb,
  updated_by uuid references public.sk_profiles(id),
  updated_at timestamptz not null default now()
);
create table if not exists public.sk_settings_history (
  id         bigint generated always as identity primary key,
  key        text not null,
  old_value  jsonb,
  new_value  jsonb,
  changed_by uuid,
  changed_at timestamptz not null default now()
);

create table if not exists public.sk_approved_senders (
  id           uuid primary key default gen_random_uuid(),
  address      text not null unique check (address = lower(btrim(address))
                and (address ~ '^[^@\s]+@[a-z0-9.-]+\.[a-z]{2,}$' or address ~ '^@[a-z0-9.-]+\.[a-z]{2,}$')),
  display_name text,
  require_auth boolean not null default true,   -- wymagaj zgodnego SPF/DKIM/DMARC
  is_active    boolean not null default true,
  added_by     uuid references public.sk_profiles(id),
  created_at   timestamptz not null default now()
);

-- Ogólny wyzwalacz audytu dla tabel administracyjnych
create or replace function public.sk_audit_row() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_audit(lower(tg_table_name) || '.' || lower(tg_op), tg_table_name,
    coalesce((case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end) ->> 'id',
             (case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end) ->> 'key',
             (case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end) ->> 'domain'),
    jsonb_build_object('old', case when tg_op <> 'INSERT' then to_jsonb(old) end,
                       'new', case when tg_op <> 'DELETE' then to_jsonb(new) end));
  return coalesce(new, old);
end $$;

do $$ declare t text; begin
  foreach t in array array['sk_devices','sk_verified_domains','sk_approved_senders','sk_invitations'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_audit', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.sk_audit_row()', t || '_audit', t);
  end loop;
end $$;

-- Usuwa sesje i tokeny odświeżania Supabase Auth użytkownika (pełne wylogowanie wszędzie).
create or replace function public.sk_kill_auth_sessions(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if to_regclass('auth.sessions') is not null then
    execute 'delete from auth.sessions where user_id = $1' using p_user;
  end if;
end $$;
revoke all on function public.sk_kill_auth_sessions(uuid) from public;

-- ---------------------------------------------------------------------
-- 8. Funkcje Administrator Studio (RPC)
--    Każda wymaga Super Admina z 2FA (aal2). Operacje krytyczne wymagają
--    świeżej weryfikacji TOTP (≤10 min) i przepisania e-maila celu.
-- ---------------------------------------------------------------------
create or replace function public.sk_require_admin(p_critical boolean default false) returns void
language plpgsql stable as $$
begin
  if not public.sk_is_super_admin() then
    raise exception 'Brak uprawnień: wymagany Super Administrator' using errcode = '42501';
  end if;
  if not public.sk_mfa_ok() then
    raise exception 'Wymagane logowanie dwuskładnikowe (2FA)' using errcode = '42501';
  end if;
  if p_critical and not public.sk_recent_mfa(600) then
    raise exception 'Operacja krytyczna: potwierdź ponownie kodem 2FA' using errcode = '42501';
  end if;
end $$;

create or replace function public.sk_admin_create_invitation(p_email text, p_role text, p_full_name text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_email text := lower(btrim(p_email)); v_domain text; v_id uuid;
begin
  perform public.sk_require_admin(p_role = 'super_admin');
  v_domain := split_part(v_email, '@', 2);
  if not exists (select 1 from public.sk_verified_domains where domain = v_domain) then
    raise exception 'Domena % nie jest na liście zweryfikowanych domen służbowych', v_domain;
  end if;
  if exists (select 1 from public.sk_profiles where email = v_email) then
    raise exception 'Konto % już istnieje – zmień rolę w zakładce Użytkownicy', v_email;
  end if;
  update public.sk_invitations set status = 'revoked' where email = v_email and status = 'pending';
  insert into public.sk_invitations(email, role, full_name, invited_by)
  values (v_email, p_role, p_full_name, auth.uid()) returning id into v_id;
  perform public.sk_notify_admins('permissions', 'Wysłano zaproszenie', v_email || ' – rola: ' || p_role, null,
                                  jsonb_build_object('invitation_id', v_id));
  return v_id;
end $$;

create or replace function public.sk_admin_revoke_invitation(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(false);
  update public.sk_invitations set status = 'revoked' where id = p_id and status = 'pending';
end $$;

create or replace function public.sk_admin_set_role(p_user uuid, p_role text, p_confirm text)
returns void language plpgsql security definer set search_path = public as $$
declare v_old public.sk_profiles;
begin
  perform public.sk_require_admin(true);
  if p_role not in ('super_admin','komendant','ochrona','patrol','brak') then
    raise exception 'Nieznana rola %', p_role;
  end if;
  select * into v_old from public.sk_profiles where id = p_user for update;
  if not found then raise exception 'Nie ma takiego użytkownika'; end if;
  if lower(btrim(coalesce(p_confirm,''))) <> v_old.email then
    raise exception 'Potwierdzenie nie zgadza się z adresem e-mail użytkownika';
  end if;
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set role = p_role,
         sessions_revoked_after = now()   -- nowe uprawnienia wymagają ponownego logowania
   where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_kill_auth_sessions(p_user);
  perform public.sk_audit('user.role_changed', 'user', p_user::text,
          jsonb_build_object('email', v_old.email, 'from', v_old.role, 'to', p_role));
  perform public.sk_notify_admins('permissions', 'Zmiana uprawnień',
          v_old.email || ': ' || v_old.role || ' → ' || p_role, p_user);
end $$;

create or replace function public.sk_admin_set_active(p_user uuid, p_active boolean, p_confirm text)
returns void language plpgsql security definer set search_path = public as $$
declare v_old public.sk_profiles;
begin
  perform public.sk_require_admin(true);
  select * into v_old from public.sk_profiles where id = p_user for update;
  if not found then raise exception 'Nie ma takiego użytkownika'; end if;
  if lower(btrim(coalesce(p_confirm,''))) <> v_old.email then
    raise exception 'Potwierdzenie nie zgadza się z adresem e-mail użytkownika';
  end if;
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set is_active = p_active,
         sessions_revoked_after = case when p_active then sessions_revoked_after else now() end
   where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_kill_auth_sessions(p_user);
  perform public.sk_audit(case when p_active then 'user.unblocked' else 'user.blocked' end, 'user', p_user::text,
          jsonb_build_object('email', v_old.email));
  perform public.sk_notify_admins('permissions', case when p_active then 'Odblokowano konto' else 'Zablokowano konto' end,
          v_old.email, p_user);
end $$;

-- Wylogowanie użytkownika ze wszystkich urządzeń (unieważnia tokeny wydane wcześniej)
create or replace function public.sk_admin_revoke_sessions(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(false);
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set sessions_revoked_after = now() where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_kill_auth_sessions(p_user);
  perform public.sk_audit('user.sessions_revoked', 'user', p_user::text, '{}'::jsonb);
  perform public.sk_notify_admins('security', 'Wylogowano sesje',
          (select email from public.sk_profiles where id = p_user), p_user);
end $$;

create or replace function public.sk_admin_set_device_status(p_device uuid, p_status text, p_assigned uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_label text;
begin
  perform public.sk_require_admin(p_status in ('lost','blocked'));
  if p_status not in ('pending','active','blocked','lost','retired') then
    raise exception 'Nieznany status urządzenia %', p_status;
  end if;
  if p_status = 'active' and (select platform from public.sk_devices where id = p_device) = 'android'
     and (select count(*) from public.sk_devices where platform = 'android' and status = 'active' and id <> p_device)
         >= coalesce((select (value ->> 'max_android_phones')::int from public.sk_settings where key = 'devices.policy'), 2) then
    raise exception 'Osiągnięto limit aktywnych telefonów służbowych – najpierw wycofaj lub zablokuj inny telefon';
  end if;
  update public.sk_devices
     set status = p_status,
         assigned_user_id = coalesce(p_assigned, assigned_user_id)
   where id = p_device returning label into v_label;
  if not found then raise exception 'Nie ma takiego urządzenia'; end if;
  if p_status in ('lost','blocked') then
    perform public.sk_notify_admins('security', 'Urządzenie zablokowane', v_label || ' – status: ' || p_status, null);
  end if;
end $$;

-- Rejestracja urządzenia przez zalogowanego pracownika – trafia jako "pending" do akceptacji.
create or replace function public.sk_register_device(p_label text, p_platform text, p_device_key text, p_app_version text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_hash text := encode(digest(coalesce(p_device_key,''), 'sha256'), 'hex'); v_id uuid;
begin
  if not public.sk_is_staff() then raise exception 'Konto nieaktywne lub bez roli' using errcode = '42501'; end if;
  if char_length(coalesce(p_device_key,'')) < 16 then raise exception 'Nieprawidłowy identyfikator instalacji'; end if;
  insert into public.sk_devices(label, platform, device_key_hash, assigned_user_id, app_version)
  values (p_label, p_platform, v_hash, auth.uid(), p_app_version)
  on conflict (device_key_hash) do update set last_seen_at = now(), app_version = excluded.app_version
  returning id into v_id;
  return v_id;
end $$;

-- Czy to urządzenie może pracować (aplikacja sprawdza przy starcie i synchronizacji)
create or replace function public.sk_device_heartbeat(p_device_key text) returns text
language plpgsql security definer set search_path = public as $$
declare v_status text;
begin
  update public.sk_devices set last_seen_at = now()
   where device_key_hash = encode(digest(coalesce(p_device_key,''), 'sha256'), 'hex')
     and (assigned_user_id = auth.uid() or public.sk_is_supervisor())
  returning status into v_status;
  return coalesce(v_status, 'unknown');
end $$;

create or replace function public.sk_admin_set_setting(p_key text, p_value jsonb, p_scope text default 'system')
returns void language plpgsql security definer set search_path = public as $$
declare v_old jsonb;
begin
  perform public.sk_require_admin(p_key like 'server.%' or p_key like 'supabase.%' or p_key like 'mail.%');
  select value into v_old from public.sk_settings where key = p_key;
  insert into public.sk_settings(key, scope, value, updated_by, updated_at)
  values (p_key, p_scope, p_value, auth.uid(), now())
  on conflict (key) do update set value = excluded.value, scope = excluded.scope,
                                  updated_by = excluded.updated_by, updated_at = now();
  insert into public.sk_settings_history(key, old_value, new_value, changed_by)
  values (p_key, v_old, p_value, auth.uid());
  perform public.sk_audit('settings.changed', 'setting', p_key, jsonb_build_object('old', v_old, 'new', p_value));
end $$;

-- Sekrety (hasła poczty, klucze API) NIE trafiają do sk_settings – tylko do Supabase Vault / sekretów Edge Functions.
create or replace function public.sk_settings_no_secrets() returns trigger
language plpgsql as $$
begin
  if new.value::text ~* '"(password|haslo|hasło|secret|service_role|api_key|apikey|token)"\s*:' then
    raise exception 'Konfiguracja nie może zawierać sekretów – użyj sekretów Edge Functions / Vault';
  end if;
  return new;
end $$;
drop trigger if exists sk_settings_no_secrets on public.sk_settings;
create trigger sk_settings_no_secrets before insert or update on public.sk_settings
  for each row execute function public.sk_settings_no_secrets();

-- Odzyskiwanie dostępu: drugi Super Admin autoryzuje reset 2FA osoby, która zgubiła telefon z kodami.
-- Funkcja tylko zapisuje decyzję; samo usunięcie czynnika TOTP wykonuje funkcja Edge admin-mfa-reset
-- (klucz serwisowy wyłącznie po stronie serwera).
create table if not exists public.sk_recovery_requests (
  id            uuid primary key default gen_random_uuid(),
  target_id     uuid not null references public.sk_profiles(id) on delete cascade,
  authorized_by uuid not null references public.sk_profiles(id),
  reason        text not null check (char_length(reason) between 5 and 500),
  created_at    timestamptz not null default now(),
  completed_at  timestamptz
);
alter table public.sk_recovery_requests enable row level security;
drop policy if exists sk_recovery_select on public.sk_recovery_requests;
create policy sk_recovery_select on public.sk_recovery_requests for select to authenticated using (public.sk_admin_ok());

create or replace function public.sk_admin_authorize_mfa_reset(p_user uuid, p_confirm text, p_reason text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_email text; v_id uuid;
begin
  perform public.sk_require_admin(true);
  if p_user = auth.uid() then
    raise exception 'Własnego 2FA nie można zresetować – reset wykonuje drugi Super Administrator';
  end if;
  select email into v_email from public.sk_profiles where id = p_user;
  if v_email is null then raise exception 'Nie ma takiego użytkownika'; end if;
  if lower(btrim(coalesce(p_confirm,''))) <> v_email then
    raise exception 'Potwierdzenie nie zgadza się z adresem e-mail użytkownika';
  end if;
  insert into public.sk_recovery_requests(target_id, authorized_by, reason)
  values (p_user, auth.uid(), p_reason) returning id into v_id;
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set sessions_revoked_after = now() where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_kill_auth_sessions(p_user);
  perform public.sk_audit('user.mfa_reset_authorized', 'user', p_user::text,
          jsonb_build_object('email', v_email, 'reason', p_reason, 'request_id', v_id));
  perform public.sk_notify_admins('security', 'Reset 2FA', 'Autoryzowano reset 2FA dla ' || v_email, p_user);
  return v_id;
end $$;

-- Pierwszy Super Administrator – tylko właściciel projektu (rola postgres w SQL Editor).
create or replace function public.sk_bootstrap_first_super_admin(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if exists (select 1 from public.sk_profiles where role = 'super_admin' and is_active) then
    raise exception 'Super Administrator już istnieje – kolejne konta tylko przez zaproszenie w Administrator Studio';
  end if;
  select id into v_id from auth.users where lower(email) = lower(btrim(p_email));
  if v_id is null then raise exception 'Najpierw utwórz konto % w Authentication → Users', p_email; end if;
  insert into public.sk_profiles(id, email, role, is_active) values (v_id, lower(btrim(p_email)), 'super_admin', true)
  on conflict (id) do update set role = 'super_admin', is_active = true;
  insert into public.sk_audit_log(action, target_type, target_id, details)
  values ('bootstrap.first_super_admin', 'user', v_id::text, jsonb_build_object('email', lower(btrim(p_email))));
end $$;
revoke all on function public.sk_bootstrap_first_super_admin(text) from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.sk_bootstrap_first_super_admin(text) from anon, authenticated';
  end if;
end $$;

-- Funkcje wewnętrzne nie są dostępne przez API
revoke all on function public.sk_audit(text,text,text,jsonb) from public;
revoke all on function public.sk_notify_admins(text,text,text,uuid,jsonb) from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on function public.sk_audit(text,text,text,jsonb) from anon, authenticated';
    execute 'revoke all on function public.sk_notify_admins(text,text,text,uuid,jsonb) from anon, authenticated';
  end if;
end $$;

-- Stan bezpieczeństwa dla panelu (ilu aktywnych Super Adminów)
create or replace function public.sk_security_status() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when public.sk_is_supervisor() then jsonb_build_object(
    'super_admins_active', (select count(*) from public.sk_profiles where role='super_admin' and is_active),
    'users_active',        (select count(*) from public.sk_profiles where is_active),
    'users_waiting',       (select count(*) from public.sk_profiles where not is_active and role='brak'),
    'devices_active',      (select count(*) from public.sk_devices where status='active'),
    'devices_pending',     (select count(*) from public.sk_devices where status='pending'),
    'my_role',             public.sk_current_role(),
    'my_aal',              coalesce(auth.jwt() ->> 'aal','aal1'))
  else jsonb_build_object('my_role', public.sk_current_role(), 'my_aal', coalesce(auth.jwt() ->> 'aal','aal1')) end
$$;

-- ---------------------------------------------------------------------
-- 9. RLS
-- ---------------------------------------------------------------------
alter table public.sk_profiles          enable row level security;
alter table public.sk_audit_log         enable row level security;
alter table public.sk_notifications     enable row level security;
alter table public.sk_verified_domains  enable row level security;
alter table public.sk_invitations       enable row level security;
alter table public.sk_devices           enable row level security;
alter table public.sk_settings          enable row level security;
alter table public.sk_settings_history  enable row level security;
alter table public.sk_approved_senders  enable row level security;

-- profile: każdy widzi siebie; Komendant i Super Admin widzą wszystkich
drop policy if exists sk_profiles_select on public.sk_profiles;
create policy sk_profiles_select on public.sk_profiles for select to authenticated
  using (id = auth.uid() or public.sk_is_supervisor());
-- własne dane kontaktowe i wygląd (rola/aktywność chroni wyzwalacz)
drop policy if exists sk_profiles_update_self on public.sk_profiles;
create policy sk_profiles_update_self on public.sk_profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists sk_audit_select on public.sk_audit_log;
create policy sk_audit_select on public.sk_audit_log for select to authenticated
  using (public.sk_admin_ok());

drop policy if exists sk_notifications_select on public.sk_notifications;
create policy sk_notifications_select on public.sk_notifications for select to authenticated
  using (recipient_id = auth.uid());
drop policy if exists sk_notifications_read on public.sk_notifications;
create policy sk_notifications_read on public.sk_notifications for update to authenticated
  using (recipient_id = auth.uid()) with check (recipient_id = auth.uid());

drop policy if exists sk_domains_select on public.sk_verified_domains;
create policy sk_domains_select on public.sk_verified_domains for select to authenticated using (public.sk_is_supervisor());
drop policy if exists sk_domains_write on public.sk_verified_domains;
create policy sk_domains_write on public.sk_verified_domains for all to authenticated
  using (public.sk_admin_ok()) with check (public.sk_admin_ok() and public.sk_recent_mfa(600));

drop policy if exists sk_invitations_select on public.sk_invitations;
create policy sk_invitations_select on public.sk_invitations for select to authenticated using (public.sk_admin_ok());

drop policy if exists sk_devices_select on public.sk_devices;
create policy sk_devices_select on public.sk_devices for select to authenticated
  using (assigned_user_id = auth.uid() or public.sk_is_supervisor());
drop policy if exists sk_devices_admin on public.sk_devices;
create policy sk_devices_admin on public.sk_devices for update to authenticated
  using (public.sk_admin_ok()) with check (public.sk_admin_ok());

drop policy if exists sk_settings_select on public.sk_settings;
create policy sk_settings_select on public.sk_settings for select to authenticated
  using (public.sk_is_super_admin() or (scope = 'operational' and public.sk_is_staff()));

drop policy if exists sk_settings_history_select on public.sk_settings_history;
create policy sk_settings_history_select on public.sk_settings_history for select to authenticated using (public.sk_admin_ok());

drop policy if exists sk_senders_select on public.sk_approved_senders;
create policy sk_senders_select on public.sk_approved_senders for select to authenticated using (public.sk_is_supervisor());
drop policy if exists sk_senders_write on public.sk_approved_senders;
create policy sk_senders_write on public.sk_approved_senders for all to authenticated
  using (public.sk_admin_ok()) with check (public.sk_admin_ok());

-- Uprawnienia tabel dla ról API
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on public.sk_profiles, public.sk_audit_log, public.sk_notifications, public.sk_verified_domains,
             public.sk_invitations, public.sk_devices, public.sk_settings, public.sk_settings_history,
             public.sk_approved_senders from anon';
    execute 'grant select, update on public.sk_profiles to authenticated';
    execute 'grant select on public.sk_audit_log, public.sk_invitations, public.sk_settings, public.sk_settings_history to authenticated';
    execute 'grant select, update on public.sk_notifications, public.sk_devices to authenticated';
    execute 'grant select, insert, update, delete on public.sk_verified_domains, public.sk_approved_senders to authenticated';
  end if;
end $$;

-- Realtime dla powiadomień i urządzeń (jeśli publikacja istnieje)
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table public.sk_notifications'; exception when duplicate_object then null; end;
    begin execute 'alter publication supabase_realtime add table public.sk_devices'; exception when duplicate_object then null; end;
  end if;
end $$;

-- Ustawienia domyślne (bez sekretów)
insert into public.sk_settings(key, scope, value) values
  ('ui.branding', 'operational', '{"company":"SK NEXILIS POLAND","product":"RENGER SECURITY ENTERPRISE","vendor":"By CCTVG","theme":"dark-industrial","accent":"#ff5a1f"}'),
  ('devices.policy', 'system', '{"max_android_phones":2,"require_admin_approval":true}'),
  ('awizacje.refresh', 'operational', '{"mode":"realtime","fallback_seconds":15}'),
  ('anpr.policy', 'operational', '{"photo_upload":"manual_decision_only","sound_alert":true}')
on conflict (key) do nothing;
