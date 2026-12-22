-- =====================================================================
-- SK NEXILIS · RENGER RC 1.5 · Migracja 0011: hierarchia kont, przydział programów, pierwsza konfiguracja
-- (Supabase CCTVG i serwer firmowy)
-- Supabase CCTVG obsługuje też sklep: konta sklepu są tu niewidoczne i nietykalne (kolumna managed).
-- =====================================================================
insert into public.sk_schema_version(version) values ('0011_konta_przydzial') on conflict do nothing;

alter table public.sk_profiles add column if not exists apps text[] not null default '{}'
  check (apps <@ array['manager','ochrona','telefon','konfiguracja']);
alter table public.sk_profiles add column if not exists managed boolean not null default false;  -- konto założone w RENGER
alter table public.sk_invitations add column if not exists apps text[] not null default '{}';
insert into public.sk_settings(key, scope, value) values ('system.auth', 'system', '{"shared":true}') on conflict (key) do nothing;

-- Programy dostępne dla roli. Konfiguracja tylko dla Super Administratora (ma zawsze wszystko).
create or replace function public.sk_effective_apps(p_role text, p_apps text[]) returns text[]
language sql immutable as $$
  select case
    when p_role = 'super_admin' then array['manager','ochrona','telefon','konfiguracja']
    when p_role is null or p_role = 'brak' then '{}'::text[]
    when coalesce(cardinality(array_remove(p_apps,'konfiguracja')),0) > 0 then array_remove(p_apps,'konfiguracja')
    when p_role = 'komendant' then array['manager','telefon']
    when p_role = 'ochrona' then array['ochrona','telefon']
    else array['telefon'] end
$$;

-- Własnego przydziału ani znacznika managed nie da się zmienić z programu
create or replace function public.sk_profiles_protect_columns() returns trigger
language plpgsql as $$
begin
  if current_setting('sk.rpc', true) is distinct from 'on'
     and current_user in ('authenticated','anon')
     and (new.role is distinct from old.role or new.is_active is distinct from old.is_active
          or new.email is distinct from old.email or new.sessions_revoked_after is distinct from old.sessions_revoked_after
          or new.apps is distinct from old.apps or new.managed is distinct from old.managed) then
    raise exception 'Zmiana roli, aktywności, e-maila, przydziału lub sesji wymaga funkcji Administrator Studio';
  end if;
  return new;
end $$;

-- Rejestracja w sklepie (bez wpisu w RENGER) nie tworzy profilu ani powiadomień: dane klientów sklepu nie trafiają do RENGER.
create or replace function public.sk_handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare inv public.sk_invitations;
begin
  select * into inv from public.sk_invitations
   where email = lower(new.email) and status = 'pending' and expires_at > now()
   order by created_at desc limit 1;
  if found then
    insert into public.sk_profiles(id, email, full_name, role, is_active, apps)
    values (new.id, lower(new.email), inv.full_name, inv.role, true, inv.apps)
    on conflict (id) do nothing;
    update public.sk_invitations set status = 'accepted', accepted_at = now() where id = inv.id;
    insert into public.sk_audit_log(actor_id, actor_email, action, target_type, target_id, details)
    values (inv.invited_by, null, 'invitation.accepted', 'user', new.id::text, jsonb_build_object('email', lower(new.email), 'role', inv.role));
    perform public.sk_notify_admins('permissions', 'Nowe konto', lower(new.email) || ' – rola: ' || inv.role, new.id);
  elsif not coalesce((select (value ->> 'shared')::boolean from public.sk_settings where key = 'system.auth'), false) then
    insert into public.sk_profiles(id, email, role, is_active) values (new.id, lower(new.email), 'brak', false) on conflict (id) do nothing;
    perform public.sk_notify_admins('security', 'Konto bez zaproszenia', lower(new.email) || ' utworzyło konto bez zaproszenia – pozostaje zablokowane.', null);
  end if;
  return new;
end $$;

-- Konto, którego hasłem lub kodem może zarządzać RENGER: założone w RENGER i niebędące administratorem sklepu.
create or replace function public.sk_account_managed(p_user uuid) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare v boolean := false;
begin
  if not exists (select 1 from public.sk_profiles where id = p_user and managed) then return false; end if;
  if to_regclass('public.cctvg_cms_admins') is not null then
    execute 'select exists (select 1 from public.cctvg_cms_admins where user_id = $1)' into v using p_user;
  end if;
  return not v;
end $$;

-- Wspólny rdzeń dodawania osoby (wołany po sprawdzeniu uprawnień)
create or replace function public.sk_account_add(p_email text, p_role text, p_name text, p_apps text[], p_src text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_email text := lower(btrim(coalesce(p_email,''))); v_name text := nullif(left(btrim(coalesce(p_name,'')),120),'');
        v_apps text[] := coalesce(p_apps,'{}'); v_user uuid; v_inv uuid; p public.sk_profiles;
begin
  if v_email !~ '^[^@\s]+@[a-z0-9.-]+\.[a-z]{2,}$' then raise exception 'Nieprawidłowy adres e-mail'; end if;
  if p_role is null or p_role not in ('super_admin','komendant','ochrona','patrol') then raise exception 'Wybierz rolę'; end if;
  if not v_apps <@ array['manager','ochrona','telefon','konfiguracja'] then raise exception 'Nieznany program'; end if;
  if 'konfiguracja' = any(v_apps) and p_role <> 'super_admin' then raise exception 'Konfiguracja serwera jest tylko dla Super Administratora'; end if;
  select * into p from public.sk_profiles where email = v_email for update;
  if p.id is not null and (p.role <> 'brak' or p.is_active) then raise exception 'Konto % już istnieje', v_email; end if;
  select id into v_user from auth.users where lower(email) = v_email;
  update public.sk_invitations set status = 'revoked' where email = v_email and status = 'pending';
  if v_user is null then
    insert into public.sk_invitations(email, role, full_name, invited_by, apps) values (v_email, p_role, v_name, auth.uid(), v_apps) returning id into v_inv;
  else
    perform set_config('sk.rpc', 'on', true);
    insert into public.sk_profiles(id, email, full_name, role, is_active, apps) values (v_user, v_email, v_name, p_role, true, v_apps)
    on conflict (id) do update set role = excluded.role, is_active = true, apps = excluded.apps, managed = false,
      full_name = coalesce(excluded.full_name, public.sk_profiles.full_name), sessions_revoked_after = now();
    perform set_config('sk.rpc', 'off', true);
  end if;
  perform public.sk_audit('account.email_added', 'user', coalesce(v_user::text, v_email), jsonb_build_object('email', v_email, 'role', p_role, 'apps', v_apps, 'src', p_src));
  return jsonb_build_object('email', v_email, 'user_id', v_user, 'invitation_id', v_inv);
end $$;

drop function if exists public.sk_admin_add_email(text, text, text);
create or replace function public.sk_admin_add_email(p_email text, p_role text, p_full_name text default null, p_apps text[] default '{}')
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(coalesce(p_role,'') = 'super_admin');
  return public.sk_account_add(p_email, p_role, p_full_name, p_apps, 'studio');
end $$;

create or replace function public.sk_admin_set_apps(p_user uuid, p_apps text[]) returns void
language plpgsql security definer set search_path = public as $$
declare p public.sk_profiles;
begin
  perform public.sk_require_admin(false);
  select * into p from public.sk_profiles where id = p_user for update;
  if p.id is null then raise exception 'Nie ma takiego konta'; end if;
  if 'konfiguracja' = any(p_apps) and p.role <> 'super_admin' then raise exception 'Konfiguracja serwera jest tylko dla Super Administratora'; end if;
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set apps = coalesce(p_apps,'{}') where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_audit('account.apps', 'user', p_user::text, jsonb_build_object('old', p.apps, 'new', p_apps));
end $$;

-- Jednorazowy kod: tylko konta założone w RENGER i nie Super Administrator
create or replace function public.sk_admin_login_code_allowed(p_user uuid) returns text
language plpgsql security definer set search_path = public as $$
declare p public.sk_profiles;
begin
  perform public.sk_require_admin(false);
  select * into p from public.sk_profiles where id = p_user;
  if p.id is null or not p.is_active or p.role = 'brak' then raise exception 'Konto nieaktywne lub nie istnieje'; end if;
  if p.role = 'super_admin' then raise exception 'Kod startowy nie jest dostępny dla Super Administratora'; end if;
  if not public.sk_account_managed(p_user) then raise exception 'To konto powstało poza RENGER – loguje się swoim hasłem'; end if;
  perform public.sk_audit('account.login_code', 'user', p_user::text, jsonb_build_object('email', p.email));
  return p.email;
end $$;

-- Nowe hasło nadaje funkcja admin-konta po tej zgodzie. Osoba zostaje wylogowana wszędzie; jej 2FA pozostaje.
create or replace function public.sk_password_reset(p_user uuid, p_src text) returns text
language plpgsql security definer set search_path = public as $$
declare p public.sk_profiles;
begin
  select * into p from public.sk_profiles where id = p_user for update;
  if p.id is null or p.role = 'brak' then raise exception 'Nie ma takiego konta'; end if;
  if not public.sk_account_managed(p_user) then raise exception 'To konto powstało poza RENGER – hasło zmienia tylko jego właściciel'; end if;
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set sessions_revoked_after = now() where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_kill_auth_sessions(p_user);
  perform public.sk_audit('account.password_set', 'user', p_user::text, jsonb_build_object('email', p.email, 'src', p_src));
  perform public.sk_notify_admins('security', 'Zmieniono hasło', p.email, p_user);
  return p.email;
end $$;
create or replace function public.sk_admin_password_allowed(p_user uuid) returns text
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(true);
  return public.sk_password_reset(p_user, 'studio');
end $$;

create or replace function public.sk_account_mark_managed(p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set managed = true where id = p_user;
  perform set_config('sk.rpc', 'off', true);
end $$;

create or replace function public.sk_whoami() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'email', p.email, 'full_name', p.full_name, 'role', public.sk_current_role(),
    'is_active', public.sk_current_role() <> 'brak', 'mfa', public.sk_mfa_ok(), 'apps', public.sk_effective_apps(public.sk_current_role(), p.apps))
    from public.sk_profiles p where p.id = auth.uid()
$$;

-- Lista osób dla Komendanta i Super Administratora (serwer firmowy pobiera ją, aby załoga była widoczna przed pierwszym logowaniem)
create or replace function public.sk_crew_list() returns table(id uuid, email text, full_name text, role text, is_active boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sk_is_supervisor() then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
  return query select p.id, p.email, p.full_name, p.role, p.is_active from public.sk_profiles p where p.role <> 'brak' order by p.email limit 500;
end $$;

-- ---------------------------------------------------------------------
-- Pierwsza konfiguracja bez hasła: jednorazowy klucz startowy (w bazie tylko skrót SHA-256).
-- Klucz wygasa po zakończeniu konfiguracji albo po terminie. Wywołuje wyłącznie funkcja start-konfiguracji.
-- ---------------------------------------------------------------------
create table if not exists public.sk_setup_keys (
  key_hash text primary key check (key_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(), expires_at timestamptz not null, finished_at timestamptz
);
alter table public.sk_setup_keys enable row level security;

create or replace function public.sk_setup_check(p_hash text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform 1 from public.sk_setup_keys where key_hash = p_hash and finished_at is null and expires_at > now() for update;
  if not found then raise exception 'Klucz startowy jest nieprawidłowy, wygasł albo konfiguracja jest już zakończona' using errcode = '42501'; end if;
end $$;
create or replace function public.sk_setup_state(p_hash text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_setup_check(p_hash);
  return jsonb_build_object('expires_at', (select expires_at from public.sk_setup_keys where key_hash = p_hash),
    'server', (select value from public.sk_settings where key = 'server.dane'),
    'people', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'email', email, 'full_name', full_name, 'role', role, 'is_active', is_active,
       'apps', public.sk_effective_apps(role, apps), 'managed', managed) order by array_position(array['super_admin','komendant','ochrona','patrol'], role), email), '[]')
       from public.sk_profiles where role <> 'brak'));
end $$;
create or replace function public.sk_setup_add(p_hash text, p_email text, p_role text, p_name text, p_apps text[]) returns jsonb
language plpgsql security definer set search_path = public as $$
begin perform public.sk_setup_check(p_hash); return public.sk_account_add(p_email, p_role, p_name, p_apps, 'pierwsza konfiguracja'); end $$;
create or replace function public.sk_setup_password(p_hash text, p_user uuid) returns text
language plpgsql security definer set search_path = public as $$
begin perform public.sk_setup_check(p_hash); return public.sk_password_reset(p_user, 'pierwsza konfiguracja'); end $$;
create or replace function public.sk_setup_active(p_hash text, p_user uuid, p_active boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_setup_check(p_hash);
  if not public.sk_account_managed(p_user) then raise exception 'Tego konta nie można zmienić w pierwszej konfiguracji'; end if;
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set is_active = p_active, sessions_revoked_after = now() where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_kill_auth_sessions(p_user);
  perform public.sk_audit('user.active', 'user', p_user::text, jsonb_build_object('active', p_active, 'src', 'pierwsza konfiguracja'));
end $$;
create or replace function public.sk_setup_change(p_hash text, p_user uuid, p_role text, p_apps text[]) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_setup_check(p_hash);
  if not public.sk_account_managed(p_user) then raise exception 'Tego konta nie można zmienić w pierwszej konfiguracji'; end if;
  if p_role is null or p_role not in ('super_admin','komendant','ochrona','patrol') then raise exception 'Wybierz rolę'; end if;
  if 'konfiguracja' = any(p_apps) and p_role <> 'super_admin' then raise exception 'Konfiguracja serwera jest tylko dla Super Administratora'; end if;
  perform set_config('sk.rpc', 'on', true);
  update public.sk_profiles set role = p_role, apps = coalesce(p_apps,'{}'), sessions_revoked_after = now() where id = p_user;
  perform set_config('sk.rpc', 'off', true);
  perform public.sk_audit('user.role', 'user', p_user::text, jsonb_build_object('role', p_role, 'apps', p_apps, 'src', 'pierwsza konfiguracja'));
end $$;
create or replace function public.sk_setup_server(p_hash text, p_url text, p_key text) returns void
language plpgsql security definer set search_path = public as $$
declare v jsonb := jsonb_build_object('url', p_url, 'publishable', p_key); o jsonb;
begin
  perform public.sk_setup_check(p_hash);
  if p_url !~ '^https://[^\s/]+$' or coalesce(p_key,'') = '' or p_key like 'sb_secret_%' then raise exception 'Nieprawidłowy adres lub klucz serwera'; end if;
  select value into o from public.sk_settings where key = 'server.dane';
  insert into public.sk_settings(key, scope, value) values ('server.dane', 'system', v) on conflict (key) do update set value = excluded.value, updated_at = now();
  insert into public.sk_settings_history(key, old_value, new_value) values ('server.dane', o, v);
  perform public.sk_audit('settings.changed', 'setting', 'server.dane', jsonb_build_object('old', o, 'new', v, 'src', 'pierwsza konfiguracja'));
end $$;
create or replace function public.sk_setup_finish(p_hash text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_setup_check(p_hash);
  if not exists (select 1 from public.sk_profiles where role = 'super_admin' and is_active and managed) then
    raise exception 'Najpierw dodaj co najmniej jednego Super Administratora z hasłem'; end if;
  update public.sk_setup_keys set finished_at = now() where finished_at is null;   -- zamyka wszystkie klucze
  perform public.sk_audit('setup.finished', 'setting', 'setup', '{}'::jsonb);
  perform public.sk_notify_admins('security', 'Zakończono pierwszą konfigurację', 'Od teraz konfiguracja wymaga e-maila, hasła i kodu 2FA.');
end $$;

do $$ declare f text; begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then return; end if;
  execute 'revoke all on public.sk_setup_keys from public, anon, authenticated';
  foreach f in array array['sk_account_managed(uuid)','sk_account_add(text,text,text,text[],text)','sk_password_reset(uuid,text)','sk_account_mark_managed(uuid)',
    'sk_setup_check(text)','sk_setup_state(text)','sk_setup_add(text,text,text,text,text[])','sk_setup_password(text,uuid)','sk_setup_active(text,uuid,boolean)','sk_setup_change(text,uuid,text,text[])',
    'sk_setup_server(text,text,text)','sk_setup_finish(text)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
    execute format('grant execute on function public.%s to service_role', f);
  end loop;
  foreach f in array array['sk_admin_add_email(text,text,text,text[])','sk_admin_set_apps(uuid,text[])','sk_admin_login_code_allowed(uuid)','sk_admin_password_allowed(uuid)',
    'sk_whoami()','sk_crew_list()','sk_effective_apps(text,text[])'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  execute 'grant execute on function public.sk_effective_apps(text,text[]) to service_role';
end $$;
