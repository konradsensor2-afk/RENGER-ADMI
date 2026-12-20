-- =====================================================================
-- SK NEXILIS · RENGER · Migracja 0006 (RC 1.3 Enterprise Multi-Server Edition)
-- Infrastruktura serwerowa i warstwa magazynów danych.
--
-- Zasady:
--  * Baza danych, uwierzytelnianie i magazyn plików to TRZY osobne ustawienia.
--    NAS / SMB / S3 / R2 / Azure Blob przechowują wyłącznie PLIKI – nie zastępują bazy.
--  * W bazie są tylko ustawienia jawne (adres, kosz, region) i NAZWA sekretu (secret_ref).
--    Klucze dostępowe leżą wyłącznie w sekretach funkcji Edge / zmiennych środowiska serwera.
--  * Aplikacje (Windows, Android) nigdy nie dostają danych dostępowych do NAS/S3 –
--    zapisują pliki przez funkcję serwera `storage-gateway`.
--  * Każda zmiana infrastruktury: Super Admin + 2FA, operacje krytyczne: świeże 2FA (≤10 min),
--    wpis w dzienniku audytu.
-- =====================================================================
insert into public.sk_schema_version(version) values ('0006_infrastruktura_magazyny') on conflict do nothing;

-- ---------------------------------------------------------------------
-- 1. Profil infrastruktury (jeden wiersz)
-- ---------------------------------------------------------------------
create table if not exists public.sk_infra_profile (
  id            smallint primary key default 1 check (id = 1),
  mode          text not null default 'supabase_cloud'
                check (mode in ('supabase_cloud','supabase_self_hosted','internal_server','hybrid')),
  -- baza danych + API (Supabase / PostgREST) – tu działają aplikacje
  api_url       text,
  api_port      int check (api_port is null or api_port between 1 and 65535),
  -- uwierzytelnianie: wbudowane Supabase Auth na tym samym serwerze lub osobny adres
  auth_mode     text not null default 'supabase_auth' check (auth_mode in ('supabase_auth','supabase_auth_external')),
  auth_url      text,
  -- HTTPS
  https_mode    text not null default 'managed' check (https_mode in ('managed','letsencrypt','internal_ca','own_certificate')),
  tls_min       text not null default '1.2' check (tls_min in ('1.2','1.3')),
  cert_expires_at timestamptz,
  -- klucz publiczny API (anon / publishable) – jawny z definicji, chroni go RLS
  public_api_key text,
  -- telemetria do CCTVG: domyślnie wyłączona, włączenie tylko świadomie
  vendor_telemetry boolean not null default false,
  notes         text,
  updated_by    uuid,
  updated_at    timestamptz not null default now(),
  check (api_url is null or api_url ~* '^https://' or api_url ~* '^http://(localhost|127\.0\.0\.1)(:|/|$)'),
  check (auth_url is null or auth_url ~* '^https://'),
  check (public_api_key is null or public_api_key !~* 'service_role')
);
insert into public.sk_infra_profile(id) values (1) on conflict do nothing;

-- ---------------------------------------------------------------------
-- 2. Magazyny plików
-- ---------------------------------------------------------------------
create table if not exists public.sk_storage_targets (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique check (length(btrim(name)) between 2 and 60),
  kind        text not null check (kind in ('supabase_storage','s3','r2','azure_blob','smb_nas','local_server')),
  -- jawne parametry: endpoint/bucket/region/container/agent_url/base_path/account
  config      jsonb not null default '{}'::jsonb,
  -- NAZWA sekretu (np. "S3_ARCHIWUM"); wartości wyłącznie w zmiennych środowiska serwera
  secret_ref  text check (secret_ref is null or secret_ref ~ '^[A-Z][A-Z0-9_]{1,40}$'),
  enabled     boolean not null default true,
  is_default  boolean not null default false,
  created_by  uuid,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create unique index if not exists sk_storage_targets_one_default on public.sk_storage_targets (is_default) where is_default;

create or replace function public.sk_storage_target_validate() returns trigger
language plpgsql as $$
declare c jsonb := coalesce(new.config, '{}'::jsonb);
begin
  -- żadnych sekretów w konfiguracji (klucze dostępu, hasła SMB, connection stringi)
  if c::text ~* '"(password|haslo|hasło|secret|secret_key|secret_access_key|access_key|access_key_id|account_key|sas|sas_token|connection_string|token|api_key|apikey|service_role)"\s*:'
     or c::text ~* 'AccountKey=|SharedAccessSignature=|sig=' then
    raise exception 'Konfiguracja magazynu nie może zawierać sekretów – podaj tylko nazwę sekretu (secret_ref)';
  end if;
  case new.kind
    when 'supabase_storage' then
      if coalesce(c->>'bucket','') = '' then raise exception 'Supabase Storage: wymagany kosz (bucket)'; end if;
    when 's3' then
      if coalesce(c->>'bucket','') = '' or coalesce(c->>'region','') = '' then raise exception 'Amazon S3: wymagany kosz i region'; end if;
      if new.secret_ref is null then raise exception 'Amazon S3: wymagana nazwa sekretu z kluczem dostępu'; end if;
    when 'r2' then
      if coalesce(c->>'bucket','') = '' or coalesce(c->>'account_id','') !~ '^[0-9a-f]{32}$' then
        raise exception 'Cloudflare R2: wymagany kosz i identyfikator konta (32 znaki hex)'; end if;
      if new.secret_ref is null then raise exception 'Cloudflare R2: wymagana nazwa sekretu z kluczem dostępu'; end if;
    when 'azure_blob' then
      if coalesce(c->>'account','') !~ '^[a-z0-9]{3,24}$' or coalesce(c->>'container','') !~ '^[a-z0-9](?:[a-z0-9-]{1,61}[a-z0-9])$' then
        raise exception 'Azure Blob: wymagane konto (3–24 małe litery/cyfry) i kontener'; end if;
      if new.secret_ref is null then raise exception 'Azure Blob: wymagana nazwa sekretu z kluczem konta'; end if;
    when 'smb_nas', 'local_server' then
      if coalesce(c->>'agent_url','') !~* '^https://' and coalesce(c->>'agent_url','') !~* '^http://(localhost|127\.0\.0\.1|renger-storage-agent)(:|/|$)' then
        raise exception 'NAS / serwer lokalny: wymagany adres RENGER Storage Agent (https://…)'; end if;
      if new.secret_ref is null then raise exception 'NAS / serwer lokalny: wymagana nazwa sekretu z kluczem agenta'; end if;
    else
      raise exception 'Nieznany rodzaj magazynu: %', coalesce(new.kind, '(brak)');
  end case;
  if c ? 'endpoint' and coalesce(c->>'endpoint','') <> '' and c->>'endpoint' !~* '^https://' and c->>'endpoint' !~* '^http://(localhost|127\.0\.0\.1)(:|/|$)' then
    raise exception 'Adres magazynu musi używać HTTPS';
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists sk_storage_target_validate on public.sk_storage_targets;
create trigger sk_storage_target_validate before insert or update on public.sk_storage_targets
  for each row execute function public.sk_storage_target_validate();

-- Domyślny magazyn = dotychczasowy prywatny kosz Supabase (pełna zgodność wstecz)
insert into public.sk_storage_targets(name, kind, config, is_default)
values ('Supabase Storage (sk-files)', 'supabase_storage', '{"bucket":"sk-files"}', true),
       ('Supabase Storage (sk-backups)', 'supabase_storage', '{"bucket":"sk-backups"}', false)
on conflict (name) do nothing;

-- ---------------------------------------------------------------------
-- 3. Kategorie danych i niezależny wybór miejsca zapisu
--    kind = 'files'   → plik w wybranym magazynie (target_id)
--    kind = 'records' → rekordy w bazie z profilu infrastruktury; opcjonalnie
--                       archiwum (eksport) w magazynie plików (archive_target_id)
-- ---------------------------------------------------------------------
create table if not exists public.sk_storage_routes (
  category          text primary key,
  label             text not null,
  kind              text not null check (kind in ('files','records')),
  target_id         uuid references public.sk_storage_targets(id) on delete restrict,
  archive_target_id uuid references public.sk_storage_targets(id) on delete set null,
  retention_days    int check (retention_days is null or retention_days between 1 and 3650),
  updated_by        uuid,
  updated_at        timestamptz not null default now(),
  check ((kind = 'files' and target_id is not null) or (kind = 'records' and target_id is null))
);

insert into public.sk_storage_routes(category, label, kind, target_id)
select c.category, c.label, c.kind, case when c.kind = 'files' then
         (select id from public.sk_storage_targets where name = case when c.category = 'backups' then 'Supabase Storage (sk-backups)' else 'Supabase Storage (sk-files)' end)
       end
  from (values
    ('database',          'Baza danych',                    'records'),
    ('accounts',          'Konta pracowników',              'records'),
    ('awizacje',          'Awizacje',                       'records'),
    ('anpr_photos',       'Zdjęcia tablic rejestracyjnych (ANPR)', 'files'),
    ('incident_photos',   'Zdjęcia incydentów',             'files'),
    ('pdf_documents',     'Dokumenty PDF',                  'files'),
    ('reports',           'Raporty',                        'files'),
    ('nfc_patrol_history','Historia patroli NFC',           'records'),
    ('messages',          'Wiadomości wewnętrzne',          'records'),
    ('system_logs',       'Dzienniki systemowe',            'records'),
    ('backups',           'Kopie zapasowe',                 'files')
  ) as c(category, label, kind)
on conflict (category) do nothing;

-- ---------------------------------------------------------------------
-- 4. Indeks obiektów (integralność, deduplikacja, retencja, migracje)
-- ---------------------------------------------------------------------
create table if not exists public.sk_objects (
  id          bigint generated always as identity primary key,
  category    text not null references public.sk_storage_routes(category),
  object_key  text not null check (length(object_key) <= 500 and object_key ~ '^[A-Za-z0-9][A-Za-z0-9._/-]*$' and object_key !~ '(^|/)\.\.?(/|$)' and object_key !~ '//'),
  target_id   uuid not null references public.sk_storage_targets(id),
  sha256      text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  size_bytes  bigint not null check (size_bytes >= 0),
  mime_type   text,
  created_by  uuid,
  created_at  timestamptz not null default now(),
  verified_at timestamptz,
  expires_at  timestamptz,
  deleted_at  timestamptz,
  unique (category, object_key)
);
create index if not exists sk_objects_target_idx on public.sk_objects(target_id) where deleted_at is null;
create index if not exists sk_objects_expire_idx on public.sk_objects(expires_at) where deleted_at is null and expires_at is not null;

-- ---------------------------------------------------------------------
-- 5. Stan serwerów, historia błędów, migracje, harmonogram kopii
-- ---------------------------------------------------------------------
create table if not exists public.sk_storage_health (
  target_id   uuid primary key references public.sk_storage_targets(id) on delete cascade,
  checked_at  timestamptz not null default now(),
  online      boolean not null,
  latency_ms  int,
  free_bytes  bigint,
  total_bytes bigint,
  last_test   jsonb not null default '{}'::jsonb,
  last_error  text
);

create table if not exists public.sk_server_events (
  id        bigint generated always as identity primary key,
  at        timestamptz not null default now(),
  level     text not null check (level in ('info','warning','error')),
  source    text not null,
  target_id uuid references public.sk_storage_targets(id) on delete set null,
  message   text not null,
  details   jsonb not null default '{}'::jsonb
);
create index if not exists sk_server_events_at_idx on public.sk_server_events(at desc);

create table if not exists public.sk_storage_migrations (
  id            uuid primary key default gen_random_uuid(),
  category      text not null references public.sk_storage_routes(category),
  from_target   uuid not null references public.sk_storage_targets(id),
  to_target     uuid not null references public.sk_storage_targets(id),
  switch_route  boolean not null default true,
  status        text not null default 'planned' check (status in ('planned','running','done','failed','cancelled')),
  total         int not null default 0,
  copied        int not null default 0,
  verified      int not null default 0,
  failed        int not null default 0,
  last_error    text,
  created_by    uuid,
  created_at    timestamptz not null default now(),
  started_at    timestamptz,
  finished_at   timestamptz,
  check (from_target <> to_target)
);
create unique index if not exists sk_storage_migrations_one_active on public.sk_storage_migrations(category) where status in ('planned','running');

create table if not exists public.sk_backup_schedule (
  id            smallint primary key default 1 check (id = 1),
  enabled       boolean not null default false,
  frequency     text not null default 'daily' check (frequency in ('hourly','daily','weekly')),
  at_hour       int not null default 2 check (at_hour between 0 and 23),
  weekday       int check (weekday is null or weekday between 1 and 7),
  keep_last     int not null default 14 check (keep_last between 1 and 365),
  include_files boolean not null default false,
  last_run_at   timestamptz,
  last_status   text,
  updated_by    uuid,
  updated_at    timestamptz not null default now()
);
insert into public.sk_backup_schedule(id) values (1) on conflict do nothing;

-- ---------------------------------------------------------------------
-- 6. Audyt zmian infrastruktury
-- ---------------------------------------------------------------------
do $$ declare t text; begin
  foreach t in array array['sk_infra_profile','sk_storage_targets','sk_storage_routes','sk_backup_schedule','sk_storage_migrations'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_audit', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.sk_audit_row()', t || '_audit', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- 7. RLS – odczyt: Super Admin z 2FA; zapis wyłącznie przez funkcje RPC poniżej
-- ---------------------------------------------------------------------
alter table public.sk_infra_profile      enable row level security;
alter table public.sk_storage_targets    enable row level security;
alter table public.sk_storage_routes     enable row level security;
alter table public.sk_objects            enable row level security;
alter table public.sk_storage_health     enable row level security;
alter table public.sk_server_events      enable row level security;
alter table public.sk_storage_migrations enable row level security;
alter table public.sk_backup_schedule    enable row level security;

drop policy if exists sk_infra_select on public.sk_infra_profile;
create policy sk_infra_select on public.sk_infra_profile for select to authenticated using (public.sk_admin_ok());
drop policy if exists sk_targets_select on public.sk_storage_targets;
create policy sk_targets_select on public.sk_storage_targets for select to authenticated using (public.sk_admin_ok());
drop policy if exists sk_routes_select on public.sk_storage_routes;
create policy sk_routes_select on public.sk_storage_routes for select to authenticated using (public.sk_admin_ok());
drop policy if exists sk_objects_select on public.sk_objects;
create policy sk_objects_select on public.sk_objects for select to authenticated using (public.sk_admin_ok());
drop policy if exists sk_health_select on public.sk_storage_health;
create policy sk_health_select on public.sk_storage_health for select to authenticated using (public.sk_admin_ok());
drop policy if exists sk_events_select on public.sk_server_events;
create policy sk_events_select on public.sk_server_events for select to authenticated using (public.sk_admin_ok());
drop policy if exists sk_migr_select on public.sk_storage_migrations;
create policy sk_migr_select on public.sk_storage_migrations for select to authenticated using (public.sk_admin_ok());
drop policy if exists sk_bsched_select on public.sk_backup_schedule;
create policy sk_bsched_select on public.sk_backup_schedule for select to authenticated using (public.sk_admin_ok());

-- ---------------------------------------------------------------------
-- 8. Funkcje Administrator Studio
-- ---------------------------------------------------------------------
create or replace function public.sk_admin_set_infra(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(true);   -- zmiana serwera = operacja krytyczna
  if p::text ~* 'service_role' or p ? 'service_role_key' or p ? 'jwt_secret' or p ? 'password' then
    raise exception 'Profil infrastruktury nie może zawierać kluczy serwisowych ani haseł';
  end if;
  update public.sk_infra_profile set
    mode            = coalesce(p->>'mode', mode),
    api_url         = case when p ? 'api_url' then nullif(btrim(p->>'api_url'),'') else api_url end,
    api_port        = case when p ? 'api_port' then nullif(p->>'api_port','')::int else api_port end,
    auth_mode       = coalesce(p->>'auth_mode', auth_mode),
    auth_url        = case when p ? 'auth_url' then nullif(btrim(p->>'auth_url'),'') else auth_url end,
    https_mode      = coalesce(p->>'https_mode', https_mode),
    tls_min         = coalesce(p->>'tls_min', tls_min),
    cert_expires_at = case when p ? 'cert_expires_at' then nullif(p->>'cert_expires_at','')::timestamptz else cert_expires_at end,
    public_api_key  = case when p ? 'public_api_key' then nullif(btrim(p->>'public_api_key'),'') else public_api_key end,
    vendor_telemetry= coalesce((p->>'vendor_telemetry')::boolean, vendor_telemetry),
    notes           = case when p ? 'notes' then p->>'notes' else notes end,
    updated_by = auth.uid(), updated_at = now()
  where id = 1;
  -- tryb hybrydowy wymaga co najmniej jednego magazynu plików innego niż Supabase Storage
  if (select mode from public.sk_infra_profile where id = 1) = 'hybrid'
     and not exists (select 1 from public.sk_storage_targets where enabled and kind <> 'supabase_storage') then
    raise exception 'Tryb hybrydowy: najpierw dodaj magazyn plików (NAS, serwer lokalny, S3, R2 lub Azure)';
  end if;
end $$;

-- pomocnicza: wykrywa próbę zmiany rodzaju magazynu
create or replace function public.sk_kind_changed(p jsonb, p_id uuid) returns boolean
language sql stable as $$
  select p ? 'kind' and p->>'kind' is distinct from (select kind from public.sk_storage_targets where id = p_id)
$$;
revoke all on function public.sk_kind_changed(jsonb, uuid) from public;

create or replace function public.sk_admin_upsert_storage_target(p jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.sk_require_admin(true);
  if v_id is null then
    insert into public.sk_storage_targets(name, kind, config, secret_ref, enabled, created_by)
    values (p->>'name', p->>'kind', coalesce(p->'config','{}'::jsonb), nullif(p->>'secret_ref',''), coalesce((p->>'enabled')::boolean, true), auth.uid())
    returning id into v_id;
  else
    if public.sk_kind_changed(p, v_id) then raise exception 'Nie można zmienić rodzaju istniejącego magazynu – dodaj nowy i przenieś dane'; end if;
    update public.sk_storage_targets set
      name = coalesce(p->>'name', name), config = coalesce(p->'config', config),
      secret_ref = case when p ? 'secret_ref' then nullif(p->>'secret_ref','') else secret_ref end,
      enabled = coalesce((p->>'enabled')::boolean, enabled)
    where id = v_id;
    if not found then raise exception 'Nie ma takiego magazynu'; end if;
  end if;
  return v_id;
end $$;


create or replace function public.sk_admin_set_default_target(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(true);
  if not exists (select 1 from public.sk_storage_targets where id = p_id and enabled) then
    raise exception 'Magazyn nie istnieje lub jest wyłączony';
  end if;
  update public.sk_storage_targets set is_default = false where is_default and id <> p_id;
  update public.sk_storage_targets set is_default = true where id = p_id;
end $$;

create or replace function public.sk_admin_delete_storage_target(p_id uuid, p_confirm text) returns void
language plpgsql security definer set search_path = public as $$
declare v_name text;
begin
  perform public.sk_require_admin(true);
  select name into v_name from public.sk_storage_targets where id = p_id;
  if v_name is null then raise exception 'Nie ma takiego magazynu'; end if;
  if p_confirm is distinct from v_name then raise exception 'Przepisz dokładnie nazwę magazynu, aby potwierdzić'; end if;
  if exists (select 1 from public.sk_storage_targets where id = p_id and is_default) then
    raise exception 'Nie można usunąć magazynu domyślnego'; end if;
  if exists (select 1 from public.sk_storage_routes where target_id = p_id) then
    raise exception 'Magazyn jest przypisany do kategorii danych – najpierw zmień miejsce zapisu'; end if;
  if exists (select 1 from public.sk_objects where target_id = p_id and deleted_at is null) then
    raise exception 'W magazynie są pliki – najpierw przenieś je migracją'; end if;
  delete from public.sk_storage_targets where id = p_id;
end $$;

-- Zmiana miejsca zapisu kategorii. Gdy w starym magazynie są pliki, wymagane jest
-- zaplanowanie migracji (p_migrate = true) – inaczej pliki stałyby się nieosiągalne.
create or replace function public.sk_admin_set_route(p_category text, p_target uuid, p_retention_days int default null,
                                                     p_archive_target uuid default null, p_migrate boolean default false)
returns uuid language plpgsql security definer set search_path = public as $$
declare r public.sk_storage_routes; v_mig uuid; v_cnt int;
begin
  perform public.sk_require_admin(true);
  select * into r from public.sk_storage_routes where category = p_category for update;
  if r.category is null then raise exception 'Nieznana kategoria danych: %', p_category; end if;
  if p_retention_days is not null and p_retention_days not between 1 and 3650 then
    raise exception 'Okres przechowywania: od 1 do 3650 dni'; end if;
  if r.kind = 'records' then
    if p_target is not null then
      raise exception 'Kategoria "%" to rekordy bazy danych – NAS ani magazyn plików nie zastępuje bazy. Możesz wskazać tylko magazyn archiwum.', r.label;
    end if;
    update public.sk_storage_routes set archive_target_id = p_archive_target, retention_days = p_retention_days,
           updated_by = auth.uid(), updated_at = now() where category = p_category;
    return null;
  end if;
  if p_target is null or not exists (select 1 from public.sk_storage_targets where id = p_target and enabled) then
    raise exception 'Wybierz włączony magazyn plików'; end if;
  if p_target <> r.target_id then
    select count(*) into v_cnt from public.sk_objects where category = p_category and target_id = r.target_id and deleted_at is null;
    if v_cnt > 0 and not p_migrate then
      raise exception 'W obecnym magazynie jest % plików tej kategorii – zaznacz przeniesienie danych (migracja z weryfikacją)', v_cnt;
    end if;
    if v_cnt > 0 then
      insert into public.sk_storage_migrations(category, from_target, to_target, total, created_by)
      values (p_category, r.target_id, p_target, v_cnt, auth.uid()) returning id into v_mig;
      -- trasa przełącza się dopiero po zweryfikowanej migracji (storage-gateway)
      update public.sk_storage_routes set retention_days = p_retention_days, archive_target_id = p_archive_target,
             updated_by = auth.uid(), updated_at = now() where category = p_category;
      return v_mig;
    end if;
  end if;
  update public.sk_storage_routes set target_id = p_target, retention_days = p_retention_days, archive_target_id = p_archive_target,
         updated_by = auth.uid(), updated_at = now() where category = p_category;
  -- nowy okres przechowywania dotyczy też istniejących plików
  update public.sk_objects o set expires_at = case when p_retention_days is null then null else o.created_at + make_interval(days => p_retention_days) end
   where o.category = p_category and o.deleted_at is null;
  return null;
end $$;

create or replace function public.sk_admin_cancel_migration(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(false);
  update public.sk_storage_migrations set status = 'cancelled', finished_at = now()
   where id = p_id and status in ('planned','running');
  if not found then raise exception 'Migracja nie jest aktywna'; end if;
end $$;

create or replace function public.sk_admin_set_backup_schedule(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(false);
  update public.sk_backup_schedule set
    enabled = coalesce((p->>'enabled')::boolean, enabled),
    frequency = coalesce(p->>'frequency', frequency),
    at_hour = coalesce((p->>'at_hour')::int, at_hour),
    weekday = case when p ? 'weekday' then nullif(p->>'weekday','')::int else weekday end,
    keep_last = coalesce((p->>'keep_last')::int, keep_last),
    include_files = coalesce((p->>'include_files')::boolean, include_files),
    updated_by = auth.uid(), updated_at = now()
  where id = 1;
end $$;

-- Czy kopia jest teraz należna (używa harmonogram pg_cron / zadanie serwera)
create or replace function public.sk_backup_due(p_now timestamptz default now()) returns boolean
language sql stable security definer set search_path = public as $$
  select s.enabled and (
    s.last_run_at is null
    or (s.frequency = 'hourly' and p_now - s.last_run_at >= interval '55 minutes')
    or (s.frequency = 'daily'  and extract(hour from p_now at time zone 'Europe/Warsaw') = s.at_hour and p_now - s.last_run_at >= interval '23 hours')
    or (s.frequency = 'weekly' and extract(isodow from p_now at time zone 'Europe/Warsaw') = coalesce(s.weekday, 1)
                               and extract(hour from p_now at time zone 'Europe/Warsaw') = s.at_hour and p_now - s.last_run_at >= interval '6 days 23 hours'))
  from public.sk_backup_schedule s where s.id = 1
$$;

-- Eksport konfiguracji infrastruktury BEZ sekretów (tylko nazwy secret_ref)
create or replace function public.sk_admin_export_infra() returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  perform public.sk_require_admin(false);
  select jsonb_build_object(
    'format', 'renger-infra/1', 'exported_at', now(),
    'schema', (select coalesce(jsonb_agg(version order by version), '[]') from public.sk_schema_version),
    'profile', (select to_jsonb(p) - 'updated_by' - 'updated_at' - 'id' from public.sk_infra_profile p where id = 1),
    'targets', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'kind', kind, 'config', config, 'secret_ref', secret_ref,
                                                             'enabled', enabled, 'is_default', is_default) order by name), '[]')
                  from public.sk_storage_targets),
    'routes', (select coalesce(jsonb_agg(jsonb_build_object('category', r.category, 'target', t.name, 'archive_target', a.name,
                                                            'retention_days', r.retention_days) order by r.category), '[]')
                 from public.sk_storage_routes r left join public.sk_storage_targets t on t.id = r.target_id
                 left join public.sk_storage_targets a on a.id = r.archive_target_id),
    'backup_schedule', (select to_jsonb(b) - 'id' - 'updated_by' - 'updated_at' - 'last_run_at' - 'last_status' from public.sk_backup_schedule b where id = 1)
  ) into v;
  perform public.sk_audit('infra.exported', 'infra', '1', '{}'::jsonb);
  return v;
end $$;

-- Import konfiguracji (np. z serwera testowego). Sekrety nigdy nie są importowane –
-- po imporcie administrator ustawia je na serwerze pod tymi samymi nazwami secret_ref.
create or replace function public.sk_admin_import_infra(p jsonb, p_confirm text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare t jsonb; r jsonb; v_cnt_t int := 0; v_cnt_r int := 0; v_tid uuid; v_aid uuid; v_kind text;
begin
  perform public.sk_require_admin(true);
  if p_confirm is distinct from 'IMPORTUJ' then raise exception 'Aby zaimportować, wpisz IMPORTUJ'; end if;
  if p->>'format' is distinct from 'renger-infra/1' then raise exception 'Nieznany format pliku konfiguracji'; end if;
  if p::text ~* '"(password|haslo|hasło|secret_key|secret_access_key|access_key_id|account_key|sas_token|connection_string|service_role_key|jwt_secret)"\s*:' then
    raise exception 'Plik zawiera sekrety – import odrzucony. Sekrety ustawia się wyłącznie na serwerze.';
  end if;
  for t in select * from jsonb_array_elements(coalesce(p->'targets','[]')) loop
    select kind into v_kind from public.sk_storage_targets where name = t->>'name';
    if v_kind is not null and v_kind <> t->>'kind' then
      raise exception 'Magazyn "%" istnieje z innym rodzajem (%)', t->>'name', v_kind; end if;
    insert into public.sk_storage_targets(name, kind, config, secret_ref, enabled, created_by)
    values (t->>'name', t->>'kind', coalesce(t->'config','{}'), nullif(t->>'secret_ref',''), coalesce((t->>'enabled')::boolean, true), auth.uid())
    on conflict (name) do update set config = excluded.config, secret_ref = excluded.secret_ref, enabled = excluded.enabled;
    v_cnt_t := v_cnt_t + 1;
  end loop;
  for r in select * from jsonb_array_elements(coalesce(p->'routes','[]')) loop
    select id into v_tid from public.sk_storage_targets where name = r->>'target';
    select id into v_aid from public.sk_storage_targets where name = r->>'archive_target';
    -- import nie przenosi plików: trasy z plikami w innym magazynie wymagają migracji (zgłoszony błąd)
    perform public.sk_admin_set_route(r->>'category', v_tid, nullif(r->>'retention_days','')::int, v_aid, false);
    v_cnt_r := v_cnt_r + 1;
  end loop;
  -- profil na końcu: tryb hybrydowy wymaga istniejących magazynów
  if p ? 'profile' then perform public.sk_admin_set_infra((p->'profile') - 'cert_expires_at'); end if;
  if p ? 'backup_schedule' then perform public.sk_admin_set_backup_schedule(p->'backup_schedule'); end if;
  perform public.sk_audit('infra.imported', 'infra', '1', jsonb_build_object('targets', v_cnt_t, 'routes', v_cnt_r));
  return jsonb_build_object('targets', v_cnt_t, 'routes', v_cnt_r,
    'missing_secrets', (select coalesce(jsonb_agg(distinct secret_ref), '[]') from public.sk_storage_targets where secret_ref is not null));
end $$;

-- Podsumowanie dla zakładki SERVER CONFIGURATION
create or replace function public.sk_admin_infra_status() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(false);
  return jsonb_build_object(
    'profile', (select to_jsonb(p) from public.sk_infra_profile p where id = 1),
    'db', jsonb_build_object(
        'version', current_setting('server_version'),
        'size_bytes', pg_database_size(current_database()),
        'connections', (select count(*) from pg_stat_activity where datname = current_database()),
        'max_connections', current_setting('max_connections')::int,
        'schema', (select coalesce(jsonb_agg(version order by version), '[]') from public.sk_schema_version),
        'now', now()),
    'targets', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'kind', t.kind, 'enabled', t.enabled,
                  'is_default', t.is_default, 'secret_ref', t.secret_ref, 'config', t.config,
                  'health', (select to_jsonb(h) - 'target_id' from public.sk_storage_health h where h.target_id = t.id),
                  'objects', (select count(*) from public.sk_objects o where o.target_id = t.id and o.deleted_at is null),
                  'bytes', (select coalesce(sum(size_bytes),0) from public.sk_objects o where o.target_id = t.id and o.deleted_at is null))
                  order by t.is_default desc, t.name), '[]') from public.sk_storage_targets t),
    'routes', (select coalesce(jsonb_agg(to_jsonb(r) order by r.kind, r.label), '[]') from public.sk_storage_routes r),
    'migrations', (select coalesce(jsonb_agg(to_jsonb(m) order by m.created_at desc), '[]')
                     from (select * from public.sk_storage_migrations order by created_at desc limit 20) m),
    'backup_schedule', (select to_jsonb(b) from public.sk_backup_schedule b where id = 1),
    'errors_24h', (select count(*) from public.sk_server_events where level = 'error' and at > now() - interval '24 hours')
  );
end $$;

-- ---------------------------------------------------------------------
-- 9. Funkcje dla storage-gateway
-- ---------------------------------------------------------------------
-- Autoryzacja operacji na pliku – wywoływana Z TOKENEM UŻYTKOWNIKA, więc działa RLS-owa tożsamość.
-- Zwraca magazyn docelowy (bez sekretów). Gateway nie wykonuje operacji bez pozytywnej odpowiedzi.
create or replace function public.sk_storage_authorize(p_category text, p_key text, p_op text, p_consent boolean default false)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_role text := public.sk_current_role(); r public.sk_storage_routes; o public.sk_objects; v_target uuid;
        v_own boolean := split_part(coalesce(p_key,''), '/', 1) = coalesce(auth.uid()::text, '-');
begin
  if v_role = 'brak' then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
  if p_op not in ('put','get','delete') then raise exception 'Nieznana operacja'; end if;
  if p_key is null or length(p_key) > 500 or p_key !~ '^[A-Za-z0-9][A-Za-z0-9._/-]*$' or p_key ~ '(^|/)\.\.?(/|$)' or p_key ~ '//' then
    raise exception 'Nieprawidłowa nazwa pliku'; end if;
  select * into r from public.sk_storage_routes where category = p_category;
  if r.category is null or r.kind <> 'files' then raise exception 'Kategoria nie przechowuje plików: %', p_category; end if;
  select * into o from public.sk_objects where category = p_category and object_key = p_key and deleted_at is null;

  if p_op = 'put' then
    if p_category = 'backups' then
      if not public.sk_admin_ok() then raise exception 'Kopie zapasowe zapisuje tylko Super Admin z 2FA' using errcode = '42501'; end if;
    elsif p_category in ('anpr_photos','incident_photos') then
      if not public.sk_is_staff() or not v_own then raise exception 'Zapis tylko we własnym katalogu pracownika' using errcode = '42501'; end if;
      -- zdjęcie pojazdu wysyłane wyłącznie po ręcznej decyzji pracownika
      if p_category = 'anpr_photos' and not coalesce(p_consent, false) then
        raise exception 'Zdjęcie pojazdu wymaga ręcznej zgody pracownika ochrony' using errcode = '42501'; end if;
    elsif p_category in ('pdf_documents','reports') then
      if not (public.sk_is_supervisor() or (v_role = 'ochrona' and v_own)) then
        raise exception 'Brak uprawnień do zapisu dokumentów' using errcode = '42501'; end if;
      if not v_own and not public.sk_is_supervisor() then raise exception 'Zapis tylko we własnym katalogu' using errcode = '42501'; end if;
    end if;
    -- nadpisanie cudzego pliku zabronione (ponowienie tego samego pliku = idempotentne, sprawdza gateway po sha256)
    if o.id is not null and o.created_by is distinct from auth.uid() and not public.sk_admin_ok() then
      raise exception 'Plik już istnieje i należy do innej osoby' using errcode = '42501'; end if;
    v_target := coalesce(o.target_id, r.target_id);
  elsif p_op = 'get' then
    if p_category = 'backups' then
      if not public.sk_admin_ok() then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
    elsif not (v_own or v_role in ('super_admin','komendant','ochrona')) then
      raise exception 'Brak uprawnień do pliku' using errcode = '42501';
    end if;
    -- plik sprzed RC 1.3 (bez wpisu w indeksie): odczyt z bieżącego magazynu kategorii, bez kontroli SHA256
    v_target := coalesce(o.target_id, r.target_id);
  else -- delete
    if not public.sk_admin_ok() then raise exception 'Usuwanie plików tylko Super Admin z 2FA' using errcode = '42501'; end if;
    if o.id is null then raise exception 'Plik nie istnieje' using errcode = 'P0002'; end if;
    v_target := o.target_id;
  end if;

  return jsonb_build_object('category', p_category, 'key', p_key, 'op', p_op, 'user_id', auth.uid(),
    'target', (select jsonb_build_object('id', id, 'kind', kind, 'config', config, 'secret_ref', secret_ref, 'enabled', enabled)
                 from public.sk_storage_targets where id = v_target),
    'existing', case when o.id is null then null else jsonb_build_object('sha256', o.sha256, 'size_bytes', o.size_bytes, 'mime_type', o.mime_type) end,
    'retention_days', r.retention_days);
end $$;

-- Rejestracja zapisanego pliku (tylko gateway, rola serwisowa). Idempotentna dla tego samego sha256.
create or replace function public.sk_storage_register(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare o public.sk_objects; v_ret int;
begin
  select * into o from public.sk_objects where category = p->>'category' and object_key = p->>'key';
  if o.id is not null and o.deleted_at is null and o.sha256 = p->>'sha256' then
    return jsonb_build_object('duplicate', true, 'id', o.id);
  end if;
  select retention_days into v_ret from public.sk_storage_routes where category = p->>'category';
  insert into public.sk_objects(category, object_key, target_id, sha256, size_bytes, mime_type, created_by, verified_at, expires_at)
  values (p->>'category', p->>'key', (p->>'target_id')::uuid, p->>'sha256', (p->>'size_bytes')::bigint, p->>'mime_type',
          nullif(p->>'user_id','')::uuid, now(), case when v_ret is null then null else now() + make_interval(days => v_ret) end)
  on conflict (category, object_key) do update set target_id = excluded.target_id, sha256 = excluded.sha256,
     size_bytes = excluded.size_bytes, mime_type = excluded.mime_type, verified_at = now(), deleted_at = null,
     expires_at = excluded.expires_at
  returning * into o;
  return jsonb_build_object('duplicate', false, 'id', o.id);
end $$;

create or replace function public.sk_storage_mark_deleted(p_category text, p_key text) returns void
language sql security definer set search_path = public as $$
  update public.sk_objects set deleted_at = now() where category = p_category and object_key = p_key and deleted_at is null
$$;

create or replace function public.sk_storage_report_health(p jsonb) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.sk_storage_health(target_id, checked_at, online, latency_ms, free_bytes, total_bytes, last_test, last_error)
  values ((p->>'target_id')::uuid, now(), (p->>'online')::boolean, nullif(p->>'latency_ms','')::int,
          nullif(p->>'free_bytes','')::bigint, nullif(p->>'total_bytes','')::bigint, coalesce(p->'test','{}'), p->>'error')
  on conflict (target_id) do update set checked_at = now(), online = excluded.online, latency_ms = excluded.latency_ms,
     free_bytes = excluded.free_bytes, total_bytes = excluded.total_bytes, last_test = excluded.last_test, last_error = excluded.last_error;
  if not (p->>'online')::boolean or p->>'error' is not null then
    insert into public.sk_server_events(level, source, target_id, message, details)
    values ('error', 'storage', (p->>'target_id')::uuid, coalesce(p->>'error', 'Magazyn niedostępny'), coalesce(p->'test','{}'));
  end if;
  -- ostrzeżenie o kończącym się miejscu (< 10%)
  if nullif(p->>'total_bytes','')::bigint > 0 and (p->>'free_bytes')::bigint * 10 < (p->>'total_bytes')::bigint then
    insert into public.sk_server_events(level, source, target_id, message, details)
    values ('warning', 'storage', (p->>'target_id')::uuid, 'Mniej niż 10% wolnego miejsca w magazynie', p - 'test');
    perform public.sk_notify_admins('storage', 'Kończy się miejsce w magazynie', 'Wolne < 10% – sprawdź SERVER CONFIGURATION', null, jsonb_build_object('target_id', p->>'target_id'));
  end if;
end $$;

create or replace function public.sk_server_event(p_level text, p_source text, p_message text, p_target uuid default null, p_details jsonb default '{}')
returns void language sql security definer set search_path = public as $$
  insert into public.sk_server_events(level, source, target_id, message, details) values (p_level, p_source, p_target, p_message, coalesce(p_details,'{}'))
$$;

-- Migracja: kolejna partia plików do skopiowania (gateway kopiuje, liczy SHA256, potwierdza)
create or replace function public.sk_storage_migration_batch(p_migration uuid, p_limit int default 50) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.sk_storage_migrations;
begin
  select * into m from public.sk_storage_migrations where id = p_migration for update;
  if m.id is null or m.status not in ('planned','running') then return jsonb_build_object('active', false); end if;
  if m.status = 'planned' then update public.sk_storage_migrations set status = 'running', started_at = now() where id = m.id; end if;
  return jsonb_build_object('active', true, 'migration', to_jsonb(m),
    'from', (select jsonb_build_object('id', id, 'kind', kind, 'config', config, 'secret_ref', secret_ref) from public.sk_storage_targets where id = m.from_target),
    'to',   (select jsonb_build_object('id', id, 'kind', kind, 'config', config, 'secret_ref', secret_ref) from public.sk_storage_targets where id = m.to_target),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('key', object_key, 'sha256', sha256, 'size_bytes', size_bytes, 'mime_type', mime_type)), '[]')
                from (select * from public.sk_objects where category = m.category and target_id = m.from_target and deleted_at is null
                      order by id limit greatest(1, least(p_limit, 500))) x));
end $$;

-- Potwierdzenie skopiowania pliku: przełącza wpis indeksu dopiero po zgodności SHA256
create or replace function public.sk_storage_migration_item(p_migration uuid, p_key text, p_sha256 text, p_ok boolean, p_error text default null)
returns void language plpgsql security definer set search_path = public as $$
declare m public.sk_storage_migrations; o public.sk_objects;
begin
  select * into m from public.sk_storage_migrations where id = p_migration for update;
  if m.id is null or m.status <> 'running' then raise exception 'Migracja nie jest w toku'; end if;
  select * into o from public.sk_objects where category = m.category and object_key = p_key and target_id = m.from_target;
  if o.id is null then return; end if;
  if p_ok and p_sha256 = o.sha256 then
    update public.sk_objects set target_id = m.to_target, verified_at = now() where id = o.id;
    update public.sk_storage_migrations set copied = copied + 1, verified = verified + 1 where id = m.id;
  else
    update public.sk_storage_migrations set failed = failed + 1,
      last_error = coalesce(p_error, 'Niezgodna suma SHA256 po kopiowaniu: ' || p_key) where id = m.id;
    insert into public.sk_server_events(level, source, message, details)
    values ('error', 'migration', coalesce(p_error, 'Niezgodna suma SHA256'), jsonb_build_object('migration', m.id, 'key', p_key));
  end if;
end $$;

-- Zakończenie: trasa przełączana tylko, gdy wszystkie pliki zweryfikowano w nowym magazynie
create or replace function public.sk_storage_migration_finish(p_migration uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare m public.sk_storage_migrations; v_left int;
begin
  select * into m from public.sk_storage_migrations where id = p_migration for update;
  if m.id is null or m.status <> 'running' then raise exception 'Migracja nie jest w toku'; end if;
  select count(*) into v_left from public.sk_objects where category = m.category and target_id = m.from_target and deleted_at is null;
  if v_left = 0 then
    if m.switch_route then
      update public.sk_storage_routes set target_id = m.to_target, updated_at = now() where category = m.category;
    end if;
    update public.sk_storage_migrations set status = 'done', finished_at = now() where id = m.id;
    perform public.sk_audit('storage.migration_done', 'migration', m.id::text, jsonb_build_object('category', m.category, 'verified', m.verified));
    perform public.sk_notify_admins('storage', 'Migracja danych zakończona', m.category || ': ' || m.verified || ' plików zweryfikowanych (SHA256)', null, jsonb_build_object('migration', m.id));
  elsif m.failed > 0 then
    update public.sk_storage_migrations set status = 'failed', finished_at = now() where id = m.id;
    perform public.sk_notify_admins('storage', 'Migracja danych przerwana', m.category || ': ' || m.failed || ' błędów – stara trasa pozostaje aktywna', null, jsonb_build_object('migration', m.id));
  end if;
  return jsonb_build_object('left', v_left, 'status', (select status from public.sk_storage_migrations where id = m.id));
end $$;

-- Retencja (RODO): pliki po terminie do fizycznego usunięcia przez gateway; stare dzienniki serwera usuwane w bazie
create or replace function public.sk_storage_expired(p_limit int default 200) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('category', o.category, 'key', o.object_key,
           'target', jsonb_build_object('id', t.id, 'kind', t.kind, 'config', t.config, 'secret_ref', t.secret_ref))), '[]')
    from (select * from public.sk_objects where deleted_at is null and expires_at is not null and expires_at < now()
          order by expires_at limit greatest(1, least(p_limit, 1000))) o
    join public.sk_storage_targets t on t.id = o.target_id
$$;

create or replace function public.sk_purge_system_logs() returns int
language plpgsql security definer set search_path = public as $$
declare v_days int; v_n int;
begin
  select retention_days into v_days from public.sk_storage_routes where category = 'system_logs';
  if v_days is null then return 0; end if;
  delete from public.sk_server_events where at < now() - make_interval(days => v_days);
  get diagnostics v_n = row_count;
  return v_n;
end $$;


-- Lista do zadania okresowego: włączone magazyny + aktywne migracje
create or replace function public.sk_maintenance_targets() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'targets', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'config', config, 'secret_ref', secret_ref)), '[]')
                  from public.sk_storage_targets where enabled),
    'migrations', (select coalesce(jsonb_agg(id order by created_at), '[]') from public.sk_storage_migrations where status in ('planned','running')),
    'backup_due', public.sk_backup_due(now()),
    'backup', (select to_jsonb(b) from public.sk_backup_schedule b where id = 1))
$$;

-- Kopie wykonywane przez harmonogram trafiają do magazynu kategorii "backups" (może to być NAS / S3)
alter table public.sk_backups add column if not exists via_gateway boolean not null default false;

create or replace function public.sk_backup_record(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_id uuid; v_keep int; v_old jsonb;
begin
  insert into public.sk_backups(kind, storage_path, size_bytes, sha256, tables, via_gateway)
  values ('dane', p->>'key', (p->>'size_bytes')::bigint, p->>'sha256', coalesce(p->'tables','{}'), true) returning id into v_id;
  update public.sk_backup_schedule set last_run_at = now(), last_status = coalesce(p->>'status','ok') where id = 1;
  perform public.sk_audit('backup.scheduled', 'backup', v_id::text, p - 'tables');
  select keep_last into v_keep from public.sk_backup_schedule where id = 1;
  -- rotacja: klucze kopii z harmonogramu ponad limit (do usunięcia z magazynu przez gateway)
  select coalesce(jsonb_agg(storage_path), '[]') into v_old from (
    select storage_path from public.sk_backups where via_gateway order by created_at desc offset v_keep) x;
  delete from public.sk_backups where via_gateway and storage_path in (select jsonb_array_elements_text(v_old));
  return jsonb_build_object('id', v_id, 'rotate', v_old);
end $$;

create or replace function public.sk_backup_target() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', t.id, 'kind', t.kind) from public.sk_storage_routes r join public.sk_storage_targets t on t.id = r.target_id
   where r.category = 'backups'
$$;

create or replace function public.sk_backup_failed(p_error text) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.sk_backup_schedule set last_run_at = now(), last_status = 'błąd: ' || left(p_error, 200) where id = 1;
  insert into public.sk_server_events(level, source, message) values ('error', 'backup', p_error);
  perform public.sk_notify_admins('backup', 'Kopia zapasowa nieudana', left(p_error, 300), null, '{}'::jsonb);
end $$;

-- ---------------------------------------------------------------------
-- 10. Uprawnienia
-- ---------------------------------------------------------------------
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'revoke all on public.sk_infra_profile, public.sk_storage_targets, public.sk_storage_routes, public.sk_objects,
             public.sk_storage_health, public.sk_server_events, public.sk_storage_migrations, public.sk_backup_schedule from anon, authenticated';
    execute 'grant select on public.sk_infra_profile, public.sk_storage_targets, public.sk_storage_routes, public.sk_objects,
             public.sk_storage_health, public.sk_server_events, public.sk_storage_migrations, public.sk_backup_schedule to authenticated';
    -- RPC dla zalogowanych (każda sprawdza rolę i 2FA w środku)
    execute 'revoke execute on function public.sk_admin_set_infra(jsonb), public.sk_admin_upsert_storage_target(jsonb),
             public.sk_admin_set_default_target(uuid), public.sk_admin_delete_storage_target(uuid, text),
             public.sk_admin_set_route(text, uuid, int, uuid, boolean), public.sk_admin_cancel_migration(uuid),
             public.sk_admin_set_backup_schedule(jsonb), public.sk_admin_export_infra(), public.sk_admin_import_infra(jsonb, text),
             public.sk_admin_infra_status(), public.sk_storage_authorize(text, text, text, boolean) from public, anon';
    execute 'grant execute on function public.sk_admin_set_infra(jsonb), public.sk_admin_upsert_storage_target(jsonb),
             public.sk_admin_set_default_target(uuid), public.sk_admin_delete_storage_target(uuid, text),
             public.sk_admin_set_route(text, uuid, int, uuid, boolean), public.sk_admin_cancel_migration(uuid),
             public.sk_admin_set_backup_schedule(jsonb), public.sk_admin_export_infra(), public.sk_admin_import_infra(jsonb, text),
             public.sk_admin_infra_status(), public.sk_storage_authorize(text, text, text, boolean) to authenticated';
    -- funkcje wyłącznie dla serwera (storage-gateway z kluczem serwisowym)
    execute 'revoke execute on function public.sk_storage_register(jsonb), public.sk_storage_mark_deleted(text, text),
             public.sk_storage_report_health(jsonb), public.sk_server_event(text, text, text, uuid, jsonb),
             public.sk_storage_migration_batch(uuid, int), public.sk_storage_migration_item(uuid, text, text, boolean, text),
             public.sk_storage_migration_finish(uuid), public.sk_storage_expired(int), public.sk_purge_system_logs(),
             public.sk_backup_due(timestamptz), public.sk_maintenance_targets(), public.sk_backup_record(jsonb), public.sk_backup_failed(text), public.sk_backup_target() from public, anon, authenticated';
    execute 'grant execute on function public.sk_storage_register(jsonb), public.sk_storage_mark_deleted(text, text),
             public.sk_storage_report_health(jsonb), public.sk_server_event(text, text, text, uuid, jsonb),
             public.sk_storage_migration_batch(uuid, int), public.sk_storage_migration_item(uuid, text, text, boolean, text),
             public.sk_storage_migration_finish(uuid), public.sk_storage_expired(int), public.sk_purge_system_logs(),
             public.sk_backup_due(timestamptz), public.sk_maintenance_targets(), public.sk_backup_record(jsonb), public.sk_backup_failed(text), public.sk_backup_target() to service_role';
    execute 'grant select, insert, update, delete on public.sk_infra_profile, public.sk_storage_targets, public.sk_storage_routes, public.sk_objects,
             public.sk_storage_health, public.sk_server_events, public.sk_storage_migrations, public.sk_backup_schedule to service_role';
  end if;
end $$;

do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table public.sk_storage_health'; exception when duplicate_object then null; end;
    begin execute 'alter publication supabase_realtime add table public.sk_storage_migrations'; exception when duplicate_object then null; end;
  end if;
end $$;

-- Zadania okresowe (jeśli pg_cron aktywny): retencja dzienników, wywołanie storage-gateway robi harmonogram serwera
do $$ begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then return; end if;
  perform cron.unschedule(jobid) from cron.job where jobname = 'renger-purge-logs';
  perform cron.schedule('renger-purge-logs', '17 3 * * *', 'select public.sk_purge_system_logs()');
end $$;
