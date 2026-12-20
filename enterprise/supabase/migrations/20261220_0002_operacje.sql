-- =====================================================================
-- SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG
-- Migracja 0002: baza operacyjna (NFC Patrol, Ochrona, Manager, Kreator, kopie)
-- Wymaga migracji 0001.
--
-- Zasady:
--  * każdy wpis tworzony na telefonie/komputerze ma client_uuid → ponowna
--    synchronizacja po pracy offline nie tworzy duplikatów (on conflict do nothing);
--  * row_version rośnie przy każdej zmianie → wykrywanie konfliktów;
--  * moduł pożarowy tylko REJESTRUJE i POWIADAMIA – nie steruje SSP;
--  * zdjęcie pojazdu tylko po ręcznej decyzji pracownika (photo_consent).
-- =====================================================================

create table if not exists public.sk_schema_version (
  version    text primary key,
  applied_at timestamptz not null default now()
);
insert into public.sk_schema_version(version) values ('0001_core_auth_rbac'), ('0002_operacje') on conflict do nothing;

-- Wspólny wyzwalacz: updated_at + row_version
create or replace function public.sk_touch() returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  new.row_version := coalesce(old.row_version, 0) + 1;
  return new;
end $$;

-- ---------------------------------------------------------------------
-- KREATOR (konfigurowane przez Super Admina w Administrator Studio)
-- ---------------------------------------------------------------------
create table if not exists public.sk_event_categories (
  id         uuid primary key default gen_random_uuid(),
  module     text not null check (module in ('incydent','ksiazka','alarm','polecenie','awizacja','patrol')),
  name       text not null check (char_length(name) between 1 and 80),
  color      text check (color is null or color ~ '^#[0-9a-fA-F]{6}$'),
  sort_order int not null default 0,
  is_active  boolean not null default true,
  unique (module, name)
);
create table if not exists public.sk_form_definitions (
  id         uuid primary key default gen_random_uuid(),
  module     text not null,
  name       text not null check (char_length(name) between 1 and 80),
  fields     jsonb not null default '[]'::jsonb check (jsonb_typeof(fields) = 'array'),
  version    int not null default 1,
  is_active  boolean not null default true,
  updated_at timestamptz not null default now(),
  unique (module, name)
);
create table if not exists public.sk_command_templates (
  id                uuid primary key default gen_random_uuid(),
  title             text not null check (char_length(title) between 1 and 120),
  body              text,
  priority          text not null default 'normalny' check (priority in ('niski','normalny','wysoki','krytyczny')),
  default_due_hours int check (default_due_hours is null or default_due_hours between 1 and 720),
  is_active         boolean not null default true
);
create table if not exists public.sk_report_templates (
  id        uuid primary key default gen_random_uuid(),
  name      text not null unique check (char_length(name) between 1 and 120),
  module    text not null,
  columns   jsonb not null default '[]'::jsonb,
  filters   jsonb not null default '{}'::jsonb,
  is_active boolean not null default true
);

-- ---------------------------------------------------------------------
-- NFC: punkty, trasy, harmonogramy, służby, patrole, odczyty
-- ---------------------------------------------------------------------
create table if not exists public.sk_checkpoints (
  id         uuid primary key default gen_random_uuid(),
  tag_uid    text not null unique check (tag_uid = upper(btrim(tag_uid))),
  name       text not null check (char_length(name) between 1 and 80),
  location   text,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.sk_routes (
  id               uuid primary key default gen_random_uuid(),
  name             text not null unique check (char_length(name) between 1 and 80),
  max_duration_min int not null default 60 check (max_duration_min between 5 and 720),
  is_active        boolean not null default true
);
create table if not exists public.sk_route_points (
  route_id      uuid not null references public.sk_routes(id) on delete cascade,
  checkpoint_id uuid not null references public.sk_checkpoints(id) on delete restrict,
  seq           int not null,
  primary key (route_id, checkpoint_id)
);
create table if not exists public.sk_patrol_schedules (
  id         uuid primary key default gen_random_uuid(),
  route_id   uuid not null references public.sk_routes(id) on delete cascade,
  start_time time not null,
  weekdays   int[] not null default '{1,2,3,4,5,6,7}',
  tolerance_min int not null default 15,
  is_active  boolean not null default true
);

create table if not exists public.sk_duties (
  id          uuid primary key default gen_random_uuid(),
  client_uuid uuid unique,
  user_id     uuid not null default auth.uid() references public.sk_profiles(id),
  device_id   uuid references public.sk_devices(id),
  started_at  timestamptz not null default now(),
  ended_at    timestamptz,
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  row_version int not null default 1
);
create table if not exists public.sk_patrols (
  id             uuid primary key default gen_random_uuid(),
  client_uuid    uuid unique,
  duty_id        uuid references public.sk_duties(id),
  route_id       uuid references public.sk_routes(id),
  user_id        uuid not null default auth.uid() references public.sk_profiles(id),
  started_at     timestamptz not null default now(),
  finished_at    timestamptz,
  status         text not null default 'w_toku' check (status in ('w_toku','zakonczony','niepelny','przerwany')),
  missed_points  jsonb not null default '[]'::jsonb,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  row_version    int not null default 1
);
create table if not exists public.sk_scans (
  id            uuid primary key default gen_random_uuid(),
  client_uuid   uuid unique,
  patrol_id     uuid not null references public.sk_patrols(id) on delete cascade,
  checkpoint_id uuid references public.sk_checkpoints(id),
  tag_uid       text not null,
  scanned_at    timestamptz not null,
  user_id       uuid not null default auth.uid() references public.sk_profiles(id),
  offline       boolean not null default false,
  created_at    timestamptz not null default now()
);
create index if not exists sk_scans_patrol_idx on public.sk_scans(patrol_id);

-- Odczyt bez znanego checkpoint_id: dopasowanie po UID tagu
create or replace function public.sk_scan_resolve() returns trigger language plpgsql as $$
begin
  new.tag_uid := upper(btrim(new.tag_uid));
  if new.checkpoint_id is null then
    select id into new.checkpoint_id from public.sk_checkpoints where tag_uid = new.tag_uid;
  end if;
  return new;
end $$;
drop trigger if exists sk_scans_resolve on public.sk_scans;
create trigger sk_scans_resolve before insert on public.sk_scans for each row execute function public.sk_scan_resolve();

-- Zakończenie patrolu: wyliczenie pominiętych punktów trasy
create or replace function public.sk_finish_patrol(p_patrol uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v public.sk_patrols; v_missed jsonb;
begin
  select * into v from public.sk_patrols where id = p_patrol for update;
  if not found then raise exception 'Nie ma takiego patrolu'; end if;
  if v.user_id is distinct from auth.uid() and not public.sk_is_supervisor() then
    raise exception 'To nie jest Twój patrol' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('checkpoint_id', c.id, 'name', c.name, 'seq', rp.seq) order by rp.seq), '[]'::jsonb)
    into v_missed
    from public.sk_route_points rp join public.sk_checkpoints c on c.id = rp.checkpoint_id
   where rp.route_id = v.route_id
     and not exists (select 1 from public.sk_scans s where s.patrol_id = p_patrol and s.checkpoint_id = rp.checkpoint_id);
  update public.sk_patrols
     set finished_at = coalesce(finished_at, now()), missed_points = v_missed,
         status = case when jsonb_array_length(v_missed) = 0 then 'zakonczony' else 'niepelny' end
   where id = p_patrol;
  if jsonb_array_length(v_missed) > 0 then
    insert into public.sk_notifications(recipient_id, kind, title, body, data)
    select p.id, 'patrol', 'Pominięte punkty patrolu',
           jsonb_array_length(v_missed) || ' pkt – ' || (select coalesce(full_name, email) from public.sk_profiles where id = v.user_id),
           jsonb_build_object('patrol_id', p_patrol)
      from public.sk_profiles p where p.is_active and p.role in ('super_admin','komendant');
  end if;
  return v_missed;
end $$;

-- ---------------------------------------------------------------------
-- AWIZACJE, POCZTA, RUCH POJAZDÓW
-- ---------------------------------------------------------------------
create table if not exists public.sk_email_inbox (
  id           uuid primary key default gen_random_uuid(),
  message_id   text not null unique,
  sender       text not null,
  subject      text,
  received_at  timestamptz not null,
  spf          text, dkim text, dmarc text,
  accepted     boolean not null,
  reject_reason text,
  parsed       jsonb not null default '{}'::jsonb,
  awizacja_id  uuid,
  created_at   timestamptz not null default now()
);

create table if not exists public.sk_awizacje (
  id            uuid primary key default gen_random_uuid(),
  client_uuid   uuid unique,
  source        text not null default 'reczna' check (source in ('email','reczna')),
  email_id      uuid unique references public.sk_email_inbox(id),
  kind          text not null default 'osoba' check (kind in ('osoba','firma','pojazd','dostawa','serwis','praca')),
  persons       jsonb not null default '[]'::jsonb,
  company       text,
  plates        text[] not null default '{}',
  valid_from    timestamptz not null default now(),
  valid_to      timestamptz not null default now() + interval '1 day',
  status        text not null default 'oczekujaca' check (status in ('oczekujaca','na_terenie','zakonczona','odrzucona','wygasla')),
  needs_review  boolean not null default false,          -- braki do ręcznego uzupełnienia
  notes         text,
  created_by    uuid default auth.uid() references public.sk_profiles(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  row_version   int not null default 1,
  check (valid_to >= valid_from)
);
create index if not exists sk_awizacje_plates_idx on public.sk_awizacje using gin (plates);

-- Tablice zapisywane jednolicie: wielkie litery, bez spacji i myślników
create or replace function public.sk_norm_plate(p text) returns text language sql immutable as $$
  select upper(regexp_replace(coalesce(p,''), '[^A-Za-z0-9]', '', 'g'))
$$;
create or replace function public.sk_awizacje_norm() returns trigger language plpgsql as $$
begin
  new.plates := coalesce((select array_agg(distinct public.sk_norm_plate(x)) from unnest(new.plates) x where public.sk_norm_plate(x) <> ''), '{}');
  return new;
end $$;
drop trigger if exists sk_awizacje_norm on public.sk_awizacje;
create trigger sk_awizacje_norm before insert or update of plates on public.sk_awizacje for each row execute function public.sk_awizacje_norm();

-- Porównanie tablicy z ważnymi awizacjami (telefon i program Ochrona)
create or replace function public.sk_check_plate(p_plate text, p_at timestamptz default now())
returns table(awizacja_id uuid, kind text, company text, persons jsonb, valid_to timestamptz)
language sql stable security definer set search_path = public as $$
  select a.id, a.kind, a.company, a.persons, a.valid_to from public.sk_awizacje a
   where public.sk_is_staff()
     and public.sk_norm_plate(p_plate) = any(a.plates)
     and p_at between a.valid_from and a.valid_to
     and a.status in ('oczekujaca','na_terenie')
   order by a.valid_to desc
$$;

create table if not exists public.sk_vehicle_movements (
  id            uuid primary key default gen_random_uuid(),
  client_uuid   uuid unique,
  plate         text not null,
  plate_ocr     text,                       -- odczyt automatyczny przed korektą
  corrected     boolean generated always as (plate_ocr is not null and public.sk_norm_plate(plate_ocr) <> public.sk_norm_plate(plate)) stored,
  direction     text not null check (direction in ('wjazd','wyjazd','kontrola')),
  awizacja_id   uuid references public.sk_awizacje(id),
  is_announced  boolean not null default false,
  decision      text check (decision in ('wpuszczono','odmowiono','oczekuje','wypuszczono')),  -- decyzja należy do ochrony
  photo_consent boolean not null default false,
  photo_path    text,
  user_id       uuid not null default auth.uid() references public.sk_profiles(id),
  device_id     uuid references public.sk_devices(id),
  at            timestamptz not null default now(),
  notes         text,
  check (photo_path is null or photo_consent),   -- zdjęcie tylko po ręcznej zgodzie pracownika
  check (direction <> 'wjazd' or decision is not null)
);
create or replace function public.sk_movement_norm() returns trigger language plpgsql as $$
begin
  new.plate := public.sk_norm_plate(new.plate);
  if new.awizacja_id is null then
    select awizacja_id into new.awizacja_id from public.sk_check_plate(new.plate, new.at) limit 1;
  end if;
  new.is_announced := new.awizacja_id is not null;
  if new.awizacja_id is not null and new.decision in ('wpuszczono') then
    update public.sk_awizacje set status = 'na_terenie' where id = new.awizacja_id and status = 'oczekujaca';
  elsif new.awizacja_id is not null and new.decision = 'wypuszczono' then
    update public.sk_awizacje set status = 'zakonczona' where id = new.awizacja_id and status = 'na_terenie';
  end if;
  return new;
end $$;
drop trigger if exists sk_movement_norm on public.sk_vehicle_movements;
create trigger sk_movement_norm before insert on public.sk_vehicle_movements for each row execute function public.sk_movement_norm();

-- Pojazdy aktualnie na terenie
create or replace view public.sk_vehicles_on_site with (security_invoker = true) as
select x.plate, x.at as entered_at, x.awizacja_id, x.is_announced, x.user_id from (
  select distinct on (m.plate) m.plate, m.at, m.awizacja_id, m.is_announced, m.user_id, m.direction, m.decision
    from public.sk_vehicle_movements m
   where m.direction in ('wjazd','wyjazd')
   order by m.plate, m.at desc) x
 where x.direction = 'wjazd' and x.decision = 'wpuszczono';

-- ---------------------------------------------------------------------
-- ALARMY POŻAROWE (rejestr – bez sterowania instalacją SSP)
-- ---------------------------------------------------------------------
create table if not exists public.sk_fire_alarms (
  id                   uuid primary key default gen_random_uuid(),
  client_uuid          uuid unique,
  occurred_at          timestamptz not null default now(),
  location             text not null,
  detector_zone        text,
  alarm_type           text not null check (alarm_type in ('pozar','alarm_wstepny','uszkodzenie','falszywy','test','inny')),
  description          text,
  actions_taken        text,
  services_notified    boolean not null default false,
  services_notified_at timestamptz,
  reported_by          uuid not null default auth.uid() references public.sk_profiles(id),
  status               text not null default 'otwarty' check (status in ('otwarty','w_trakcie','zakonczony')),
  closed_at            timestamptz,
  closed_by            uuid references public.sk_profiles(id),
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  row_version          int not null default 1,
  check (status <> 'zakonczony' or closed_at is not null)
);
comment on table public.sk_fire_alarms is 'Rejestr alarmów pożarowych. RENGER nie steruje SSP (brak resetu i wyciszania).';
create or replace function public.sk_fire_alarm_notify() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.sk_notifications(recipient_id, kind, title, body, data)
  select p.id, 'alarm', case when tg_op = 'INSERT' then 'ALARM POŻAROWY' else 'Alarm pożarowy – zmiana statusu' end,
         new.location || coalesce(' / ' || new.detector_zone, '') || ' – ' || new.alarm_type || ' – ' || new.status,
         jsonb_build_object('fire_alarm_id', new.id)
    from public.sk_profiles p where p.is_active and p.role in ('super_admin','komendant');
  return new;
end $$;
drop trigger if exists sk_fire_alarm_notify on public.sk_fire_alarms;
create trigger sk_fire_alarm_notify after insert or update of status on public.sk_fire_alarms
  for each row execute function public.sk_fire_alarm_notify();

-- ---------------------------------------------------------------------
-- INCYDENTY, KSIĄŻKA SŁUŻBY, KLUCZE, SOS, WIADOMOŚCI, ZAŁĄCZNIKI
-- ---------------------------------------------------------------------
create table if not exists public.sk_incidents (
  id          uuid primary key default gen_random_uuid(),
  client_uuid uuid unique,
  category_id uuid references public.sk_event_categories(id),
  priority    text not null default 'normalny' check (priority in ('niski','normalny','wysoki','krytyczny')),
  location    text,
  description text not null,
  form_data   jsonb not null default '{}'::jsonb,
  status      text not null default 'nowy' check (status in ('nowy','w_trakcie','zamkniety')),
  patrol_id   uuid references public.sk_patrols(id),
  user_id     uuid not null default auth.uid() references public.sk_profiles(id),
  occurred_at timestamptz not null default now(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  row_version int not null default 1
);
create table if not exists public.sk_duty_book (
  id          uuid primary key default gen_random_uuid(),
  client_uuid uuid unique,
  entry_type  text not null check (entry_type in ('zdarzenie','usterka','klucze','osoba','przekazanie_zmiany','ewakuacja','inne')),
  body        text not null check (char_length(body) between 1 and 4000),
  at          timestamptz not null default now(),
  user_id     uuid not null default auth.uid() references public.sk_profiles(id),
  created_at  timestamptz not null default now()
);
create table if not exists public.sk_keys (
  id        uuid primary key default gen_random_uuid(),
  code      text not null unique,
  name      text not null,
  location  text,
  is_active boolean not null default true
);
create table if not exists public.sk_key_loans (
  id          uuid primary key default gen_random_uuid(),
  client_uuid uuid unique,
  key_id      uuid not null references public.sk_keys(id),
  person      text not null,
  issued_at   timestamptz not null default now(),
  returned_at timestamptz,
  issued_by   uuid not null default auth.uid() references public.sk_profiles(id)
);
create unique index if not exists sk_key_one_open_loan on public.sk_key_loans(key_id) where returned_at is null;

create table if not exists public.sk_sos (
  id              uuid primary key default gen_random_uuid(),
  client_uuid     uuid unique,
  user_id         uuid not null default auth.uid() references public.sk_profiles(id),
  at              timestamptz not null default now(),
  lat double precision, lng double precision,
  note            text,
  acknowledged_by uuid references public.sk_profiles(id),
  acknowledged_at timestamptz
);
create or replace function public.sk_sos_notify() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.sk_notifications(recipient_id, kind, title, body, data)
  select p.id, 'sos', 'SOS', (select coalesce(full_name, email) from public.sk_profiles where id = new.user_id) || coalesce(' – ' || new.note, ''),
         jsonb_build_object('sos_id', new.id, 'lat', new.lat, 'lng', new.lng)
    from public.sk_profiles p where p.is_active and p.role in ('super_admin','komendant','ochrona') and p.id <> new.user_id;
  return new;
end $$;
drop trigger if exists sk_sos_notify on public.sk_sos;
create trigger sk_sos_notify after insert on public.sk_sos for each row execute function public.sk_sos_notify();

create table if not exists public.sk_messages (
  id           uuid primary key default gen_random_uuid(),
  client_uuid  uuid unique,
  sender_id    uuid not null default auth.uid() references public.sk_profiles(id),
  recipient_id uuid references public.sk_profiles(id),     -- null = kanał ochrony
  body         text not null check (char_length(body) between 1 and 4000),
  at           timestamptz not null default now(),
  read_at      timestamptz
);
create table if not exists public.sk_attachments (
  id           uuid primary key default gen_random_uuid(),
  client_uuid  uuid unique,
  entity_type  text not null check (entity_type in ('incydent','alarm','polecenie','pojazd','ksiazka','procedura')),
  entity_id    uuid not null,
  storage_path text not null unique,
  mime_type    text,
  uploaded_by  uuid not null default auth.uid() references public.sk_profiles(id),
  created_at   timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- POLECENIA (statusy, potwierdzenia, terminy, cykliczne)
-- ---------------------------------------------------------------------
create table if not exists public.sk_commands (
  id             uuid primary key default gen_random_uuid(),
  title          text not null check (char_length(title) between 1 and 120),
  body           text,
  priority       text not null default 'normalny' check (priority in ('niski','normalny','wysoki','krytyczny')),
  due_at         timestamptz,
  recipient_id   uuid references public.sk_profiles(id),
  recipient_role text check (recipient_role in ('komendant','ochrona','patrol')),
  status         text not null default 'wyslane' check (status in ('wyslane','odebrane','przyjete','w_realizacji','wykonane','przeterminowane','anulowane')),
  template_id    uuid references public.sk_command_templates(id),
  recurring_id   uuid,
  created_by     uuid not null default auth.uid() references public.sk_profiles(id),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  row_version    int not null default 1,
  check (recipient_id is not null or recipient_role is not null)
);
create table if not exists public.sk_command_events (
  id         bigint generated always as identity primary key,
  command_id uuid not null references public.sk_commands(id) on delete cascade,
  status     text not null,
  note       text,
  by_user    uuid default auth.uid(),
  at         timestamptz not null default now()
);
create table if not exists public.sk_command_recurring (
  id             uuid primary key default gen_random_uuid(),
  template_id    uuid not null references public.sk_command_templates(id),
  recipient_id   uuid references public.sk_profiles(id),
  recipient_role text check (recipient_role in ('komendant','ochrona','patrol')),
  every          interval not null check (every >= interval '1 hour'),
  next_run_at    timestamptz not null,
  is_active      boolean not null default true,
  created_by     uuid not null default auth.uid() references public.sk_profiles(id),
  check (recipient_id is not null or recipient_role is not null)
);

create or replace function public.sk_command_on_insert() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.sk_command_events(command_id, status, by_user) values (new.id, new.status, new.created_by);
  insert into public.sk_notifications(recipient_id, kind, title, body, data)
  select p.id, 'polecenie', 'Nowe polecenie (' || new.priority || ')', new.title, jsonb_build_object('command_id', new.id)
    from public.sk_profiles p
   where p.is_active and (p.id = new.recipient_id or p.role = new.recipient_role);
  return new;
end $$;
drop trigger if exists sk_command_on_insert on public.sk_commands;
create trigger sk_command_on_insert after insert on public.sk_commands for each row execute function public.sk_command_on_insert();

-- Przejścia statusów: odbiorca potwierdza odbiór/przyjęcie/realizację/wykonanie; zlecający może anulować.
create or replace function public.sk_command_set_status(p_id uuid, p_status text, p_note text default null, p_expected_version int default null)
returns void language plpgsql security definer set search_path = public as $$
declare c public.sk_commands; v_is_recipient boolean; v_order text[] := array['wyslane','odebrane','przyjete','w_realizacji','wykonane'];
begin
  select * into c from public.sk_commands where id = p_id for update;
  if not found then raise exception 'Nie ma takiego polecenia'; end if;
  if p_expected_version is not null and p_expected_version <> c.row_version then
    raise exception 'Konflikt: polecenie zostało zmienione na innym urządzeniu (wersja %)', c.row_version using errcode = '40001';
  end if;
  v_is_recipient := coalesce(public.sk_is_staff() and (c.recipient_id = auth.uid() or c.recipient_role = public.sk_current_role()), false);
  if p_status = 'anulowane' then
    if not coalesce(c.created_by = auth.uid() or public.sk_is_super_admin(), false) then raise exception 'Tylko zlecający anuluje polecenie' using errcode = '42501'; end if;
  elsif p_status = any(v_order) then
    if not v_is_recipient then raise exception 'Status zmienia odbiorca polecenia' using errcode = '42501'; end if;
    if c.status in ('wykonane','anulowane') then raise exception 'Polecenie jest już zamknięte'; end if;
    if c.status <> 'przeterminowane' and array_position(v_order, p_status) <= array_position(v_order, c.status) then
      raise exception 'Nie można cofnąć statusu z % na %', c.status, p_status;
    end if;
  else
    raise exception 'Nieznany status %', p_status;
  end if;
  update public.sk_commands set status = p_status where id = p_id;
  insert into public.sk_command_events(command_id, status, note) values (p_id, p_status, p_note);
  if p_status in ('wykonane','anulowane') or p_note is not null then
    insert into public.sk_notifications(recipient_id, kind, title, body, data)
    values (c.created_by, 'polecenie', 'Polecenie: ' || p_status, c.title || coalesce(' – ' || p_note, ''), jsonb_build_object('command_id', p_id));
  end if;
end $$;

-- Wywoływane cyklicznie (pg_cron co 5 min): terminy i polecenia cykliczne
create or replace function public.sk_run_command_jobs() returns jsonb
language plpgsql security definer set search_path = public as $$
declare v_overdue int; v_created int := 0; r record;
begin
  with o as (
    update public.sk_commands set status = 'przeterminowane'
     where due_at < now() and status in ('wyslane','odebrane','przyjete','w_realizacji')
    returning id, title, created_by)
  select count(*) into v_overdue from o;
  insert into public.sk_notifications(recipient_id, kind, title, body, data)
  select c.created_by, 'polecenie', 'Polecenie przeterminowane', c.title, jsonb_build_object('command_id', c.id)
    from public.sk_commands c
   where c.status = 'przeterminowane'
     and not exists (select 1 from public.sk_command_events e where e.command_id = c.id and e.status = 'przeterminowane');
  insert into public.sk_command_events(command_id, status, by_user)
  select c.id, 'przeterminowane', null from public.sk_commands c
   where c.status = 'przeterminowane'
     and not exists (select 1 from public.sk_command_events e where e.command_id = c.id and e.status = 'przeterminowane');

  for r in select rc.*, t.title, t.body, t.priority, t.default_due_hours
             from public.sk_command_recurring rc join public.sk_command_templates t on t.id = rc.template_id
            where rc.is_active and rc.next_run_at <= now() for update of rc loop
    insert into public.sk_commands(title, body, priority, due_at, recipient_id, recipient_role, template_id, recurring_id, created_by)
    values (r.title, r.body, r.priority, case when r.default_due_hours is null then null else now() + make_interval(hours => r.default_due_hours) end,
            r.recipient_id, r.recipient_role, r.template_id, r.id, r.created_by);
    update public.sk_command_recurring set next_run_at = greatest(next_run_at + every, now()) where id = r.id;
    v_created := v_created + 1;
  end loop;
  return jsonb_build_object('overdue', v_overdue, 'created', v_created);
end $$;
revoke all on function public.sk_run_command_jobs() from public;

-- ---------------------------------------------------------------------
-- PROCEDURY (wersje, publikacja, potwierdzenia zapoznania)
-- ---------------------------------------------------------------------
create table if not exists public.sk_procedures (
  id         uuid primary key default gen_random_uuid(),
  title      text not null check (char_length(title) between 1 and 160),
  category   text,
  status     text not null default 'projekt' check (status in ('projekt','opublikowana','archiwalna')),
  current_version int,
  created_by uuid not null default auth.uid() references public.sk_profiles(id),
  created_at timestamptz not null default now()
);
create table if not exists public.sk_procedure_versions (
  id             uuid primary key default gen_random_uuid(),
  procedure_id   uuid not null references public.sk_procedures(id) on delete cascade,
  version        int not null,
  body           text,
  pdf_path       text,
  effective_from date not null default current_date,
  created_by     uuid not null default auth.uid() references public.sk_profiles(id),
  approved_by    uuid references public.sk_profiles(id),
  published_at   timestamptz,
  created_at     timestamptz not null default now(),
  unique (procedure_id, version),
  check (body is not null or pdf_path is not null)
);
create table if not exists public.sk_procedure_acks (
  version_id uuid not null references public.sk_procedure_versions(id) on delete cascade,
  user_id    uuid not null default auth.uid() references public.sk_profiles(id),
  acked_at   timestamptz not null default now(),
  primary key (version_id, user_id)
);
-- Opublikowana wersja jest niezmienna
create or replace function public.sk_procedure_version_lock() returns trigger language plpgsql as $$
begin
  if old.published_at is not null and current_setting('sk.rpc', true) is distinct from 'on' then raise exception 'Opublikowanej wersji procedury nie można zmienić – utwórz nową wersję'; end if;
  return new;
end $$;
drop trigger if exists sk_procedure_version_lock on public.sk_procedure_versions;
create trigger sk_procedure_version_lock before update or delete on public.sk_procedure_versions
  for each row execute function public.sk_procedure_version_lock();

create or replace function public.sk_publish_procedure(p_version uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v public.sk_procedure_versions; v_title text;
begin
  perform public.sk_require_admin(false);
  select * into v from public.sk_procedure_versions where id = p_version;
  if not found then raise exception 'Nie ma takiej wersji'; end if;
  if v.published_at is not null then raise exception 'Wersja już opublikowana'; end if;
  update public.sk_procedure_versions set approved_by = auth.uid(), published_at = now() where id = p_version;
  update public.sk_procedures set status = 'opublikowana', current_version = v.version where id = v.procedure_id
  returning title into v_title;
  perform public.sk_audit('procedure.published', 'procedure', v.procedure_id::text, jsonb_build_object('version', v.version));
  insert into public.sk_notifications(recipient_id, kind, title, body, data)
  select p.id, 'procedura', 'Nowa procedura do zapoznania', v_title || ' (wersja ' || v.version || ', obowiązuje od ' || v.effective_from || ')',
         jsonb_build_object('version_id', p_version)
    from public.sk_profiles p where p.is_active and p.role in ('komendant','ochrona','patrol','super_admin');
end $$;

-- ---------------------------------------------------------------------
-- KOPIE ZAPASOWE (rejestr) i przywracanie konfiguracji
-- ---------------------------------------------------------------------
create table if not exists public.sk_backups (
  id           uuid primary key default gen_random_uuid(),
  kind         text not null default 'dane' check (kind in ('dane','konfiguracja')),
  storage_path text not null,
  size_bytes   bigint,
  sha256       text,
  tables       jsonb not null default '{}'::jsonb,
  created_by   uuid references public.sk_profiles(id),
  created_at   timestamptz not null default now()
);

-- Migawka konfiguracji (bez sekretów – sekretów nie ma w bazie)
create or replace function public.sk_admin_config_snapshot() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.sk_require_admin(false);
  return jsonb_build_object(
    'format', 'renger-config-1', 'created_at', now(),
    'sk_settings', (select coalesce(jsonb_agg(to_jsonb(s) - 'updated_by'), '[]') from public.sk_settings s),
    'sk_verified_domains', (select coalesce(jsonb_agg(jsonb_build_object('domain', d.domain, 'note', d.note)), '[]') from public.sk_verified_domains d),
    'sk_approved_senders', (select coalesce(jsonb_agg(to_jsonb(a) - 'added_by' - 'id'), '[]') from public.sk_approved_senders a),
    'sk_event_categories', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.sk_event_categories x),
    'sk_form_definitions', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.sk_form_definitions x),
    'sk_command_templates', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.sk_command_templates x),
    'sk_report_templates', (select coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.sk_report_templates x));
end $$;

create or replace function public.sk_admin_restore_config(p_snapshot jsonb, p_confirm text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb; n int := 0;
begin
  perform public.sk_require_admin(true);
  if p_snapshot ->> 'format' <> 'renger-config-1' then raise exception 'Nieznany format kopii konfiguracji'; end if;
  if coalesce(p_confirm,'') <> 'PRZYWRÓĆ' then raise exception 'Wpisz PRZYWRÓĆ, aby potwierdzić'; end if;
  for r in select * from jsonb_array_elements(coalesce(p_snapshot -> 'sk_settings','[]')) loop
    perform public.sk_admin_set_setting(r ->> 'key', r -> 'value', coalesce(r ->> 'scope','system')); n := n + 1;
  end loop;
  insert into public.sk_verified_domains(domain, note, verified_by)
  select x ->> 'domain', x ->> 'note', auth.uid() from jsonb_array_elements(coalesce(p_snapshot -> 'sk_verified_domains','[]')) x
  on conflict (domain) do nothing;
  insert into public.sk_approved_senders(address, display_name, require_auth, is_active, added_by)
  select x ->> 'address', x ->> 'display_name', coalesce((x ->> 'require_auth')::boolean, true), coalesce((x ->> 'is_active')::boolean, true), auth.uid()
    from jsonb_array_elements(coalesce(p_snapshot -> 'sk_approved_senders','[]')) x
  on conflict (address) do update set display_name = excluded.display_name, require_auth = excluded.require_auth, is_active = excluded.is_active;
  insert into public.sk_event_categories select * from jsonb_populate_recordset(null::public.sk_event_categories, coalesce(p_snapshot -> 'sk_event_categories','[]'))
  on conflict (id) do update set name = excluded.name, color = excluded.color, sort_order = excluded.sort_order, is_active = excluded.is_active;
  insert into public.sk_form_definitions select * from jsonb_populate_recordset(null::public.sk_form_definitions, coalesce(p_snapshot -> 'sk_form_definitions','[]'))
  on conflict (id) do update set fields = excluded.fields, version = excluded.version, is_active = excluded.is_active;
  insert into public.sk_command_templates select * from jsonb_populate_recordset(null::public.sk_command_templates, coalesce(p_snapshot -> 'sk_command_templates','[]'))
  on conflict (id) do update set title = excluded.title, body = excluded.body, priority = excluded.priority, default_due_hours = excluded.default_due_hours, is_active = excluded.is_active;
  insert into public.sk_report_templates select * from jsonb_populate_recordset(null::public.sk_report_templates, coalesce(p_snapshot -> 'sk_report_templates','[]'))
  on conflict (id) do update set columns = excluded.columns, filters = excluded.filters, is_active = excluded.is_active;
  perform public.sk_audit('config.restored', 'config', null, jsonb_build_object('settings', n, 'from', p_snapshot ->> 'created_at'));
  perform public.sk_notify_admins('security', 'Przywrócono konfigurację', 'Kopia z ' || coalesce(p_snapshot ->> 'created_at','?'), null);
  return jsonb_build_object('settings', n);
end $$;

-- Diagnostyka dla Administrator Studio
create or replace function public.sk_admin_diagnostics() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.sk_require_admin(false);
  return jsonb_build_object(
    'schema', (select coalesce(jsonb_agg(version order by version), '[]') from public.sk_schema_version),
    'db_size_mb', round(pg_database_size(current_database()) / 1048576.0, 1),
    'server_time', now(),
    'devices', (select coalesce(jsonb_agg(jsonb_build_object('label', label, 'status', status, 'last_seen_at', last_seen_at,
                 'last_sync_at', last_sync_at, 'app_version', app_version) order by label), '[]') from public.sk_devices where status <> 'retired'),
    'devices_silent_24h', (select count(*) from public.sk_devices where status = 'active' and coalesce(last_seen_at, 'epoch') < now() - interval '24 hours'),
    'open_fire_alarms', (select count(*) from public.sk_fire_alarms where status <> 'zakonczony'),
    'open_sos', (select count(*) from public.sk_sos where acknowledged_at is null),
    'overdue_commands', (select count(*) from public.sk_commands where status = 'przeterminowane'),
    'awizacje_to_review', (select count(*) from public.sk_awizacje where needs_review),
    'emails_rejected_24h', (select count(*) from public.sk_email_inbox where not accepted and received_at > now() - interval '24 hours'),
    'last_backup', (select max(created_at) from public.sk_backups),
    'unfinished_patrols', (select count(*) from public.sk_patrols where status = 'w_toku' and started_at < now() - interval '12 hours'));
end $$;

-- ---------------------------------------------------------------------
-- updated_at / row_version
-- ---------------------------------------------------------------------
do $$ declare t text; begin
  foreach t in array array['sk_duties','sk_patrols','sk_awizacje','sk_fire_alarms','sk_incidents','sk_commands'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_touch', t);
    execute format('create trigger %I before update on public.%I for each row execute function public.sk_touch()', t || '_touch', t);
  end loop;
  foreach t in array array['sk_event_categories','sk_form_definitions','sk_command_templates','sk_report_templates',
                           'sk_checkpoints','sk_routes','sk_patrol_schedules','sk_keys','sk_command_recurring'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_audit', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.sk_audit_row()', t || '_audit', t);
  end loop;
end $$;

-- ---------------------------------------------------------------------
-- RLS
--  super_admin – wszystko; komendant – nadzór operacyjny (bez konfiguracji systemu)
--  ochrona – awizacje, ruch, alarmy, książka, klucze; patrol – patrole, odczyty, ANPR, zgłoszenia, SOS
-- ---------------------------------------------------------------------
do $$ declare t text; begin
  foreach t in array array['sk_schema_version','sk_event_categories','sk_form_definitions','sk_command_templates','sk_report_templates',
    'sk_checkpoints','sk_routes','sk_route_points','sk_patrol_schedules','sk_duties','sk_patrols','sk_scans','sk_email_inbox',
    'sk_awizacje','sk_vehicle_movements','sk_fire_alarms','sk_incidents','sk_duty_book','sk_keys','sk_key_loans','sk_sos',
    'sk_messages','sk_attachments','sk_commands','sk_command_events','sk_command_recurring','sk_procedures',
    'sk_procedure_versions','sk_procedure_acks','sk_backups'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);
  end loop;
end $$;

-- słowniki i konfiguracja operacyjna: odczyt dla pracowników, zapis Super Admin (2FA)
do $$ declare t text; begin
  foreach t in array array['sk_event_categories','sk_form_definitions','sk_command_templates','sk_report_templates',
                           'sk_checkpoints','sk_routes','sk_route_points','sk_patrol_schedules','sk_keys','sk_schema_version'] loop
    execute format('drop policy if exists %I on public.%I', t || '_read', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.sk_is_staff())', t || '_read', t);
    if t <> 'sk_schema_version' then
      execute format('drop policy if exists %I on public.%I', t || '_write', t);
      execute format('create policy %I on public.%I for all to authenticated using (public.sk_admin_ok()) with check (public.sk_admin_ok())', t || '_write', t);
    end if;
  end loop;
end $$;

-- wpisy własne + nadzór: patrole, służby, zgłoszenia
do $$ declare t text; begin
  foreach t in array array['sk_duties','sk_patrols','sk_incidents'] loop
    execute format('drop policy if exists %I on public.%I', t || '_read', t);
    execute format('create policy %I on public.%I for select to authenticated using (user_id = auth.uid() or public.sk_current_role() in (''super_admin'',''komendant'',''ochrona''))', t || '_read', t);
    execute format('drop policy if exists %I on public.%I', t || '_ins', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (public.sk_is_staff() and user_id = auth.uid())', t || '_ins', t);
    execute format('drop policy if exists %I on public.%I', t || '_upd', t);
    execute format('create policy %I on public.%I for update to authenticated using ((user_id = auth.uid() and public.sk_is_staff()) or public.sk_is_supervisor()) with check ((user_id = auth.uid() and public.sk_is_staff()) or public.sk_is_supervisor())', t || '_upd', t);
  end loop;
end $$;

drop policy if exists sk_scans_read on public.sk_scans;
create policy sk_scans_read on public.sk_scans for select to authenticated
  using (user_id = auth.uid() or public.sk_current_role() in ('super_admin','komendant','ochrona'));
drop policy if exists sk_scans_ins on public.sk_scans;
create policy sk_scans_ins on public.sk_scans for insert to authenticated
  with check (public.sk_is_staff() and user_id = auth.uid()
              and exists (select 1 from public.sk_patrols p where p.id = patrol_id and p.user_id = auth.uid()));

-- awizacje: wszyscy pracownicy czytają (porównanie tablic); tworzy i zmienia ochrona/komendant/admin
drop policy if exists sk_awizacje_read on public.sk_awizacje;
create policy sk_awizacje_read on public.sk_awizacje for select to authenticated using (public.sk_is_staff());
drop policy if exists sk_awizacje_write on public.sk_awizacje;
create policy sk_awizacje_write on public.sk_awizacje for insert to authenticated
  with check (public.sk_current_role() in ('super_admin','komendant','ochrona'));
drop policy if exists sk_awizacje_upd on public.sk_awizacje;
create policy sk_awizacje_upd on public.sk_awizacje for update to authenticated
  using (public.sk_current_role() in ('super_admin','komendant','ochrona'))
  with check (public.sk_current_role() in ('super_admin','komendant','ochrona'));

drop policy if exists sk_inbox_read on public.sk_email_inbox;
create policy sk_inbox_read on public.sk_email_inbox for select to authenticated
  using (public.sk_current_role() in ('super_admin','komendant','ochrona'));

-- ruch pojazdów: wpis każdy pracownik (ANPR z telefonu), odczyt ochrona i nadzór + własne
drop policy if exists sk_moves_read on public.sk_vehicle_movements;
create policy sk_moves_read on public.sk_vehicle_movements for select to authenticated
  using (user_id = auth.uid() or public.sk_current_role() in ('super_admin','komendant','ochrona'));
drop policy if exists sk_moves_ins on public.sk_vehicle_movements;
create policy sk_moves_ins on public.sk_vehicle_movements for insert to authenticated
  with check (public.sk_is_staff() and user_id = auth.uid());
drop policy if exists sk_moves_upd on public.sk_vehicle_movements;
create policy sk_moves_upd on public.sk_vehicle_movements for update to authenticated
  using (public.sk_current_role() in ('super_admin','komendant','ochrona'))
  with check (public.sk_current_role() in ('super_admin','komendant','ochrona'));

-- alarmy pożarowe, książka służby, klucze: ochrona + nadzór (patrol może zgłosić alarm)
drop policy if exists sk_fire_read on public.sk_fire_alarms;
create policy sk_fire_read on public.sk_fire_alarms for select to authenticated using (public.sk_is_staff());
drop policy if exists sk_fire_ins on public.sk_fire_alarms;
create policy sk_fire_ins on public.sk_fire_alarms for insert to authenticated with check (public.sk_is_staff() and reported_by = auth.uid());
drop policy if exists sk_fire_upd on public.sk_fire_alarms;
create policy sk_fire_upd on public.sk_fire_alarms for update to authenticated
  using (public.sk_current_role() in ('super_admin','komendant','ochrona'))
  with check (public.sk_current_role() in ('super_admin','komendant','ochrona'));

drop policy if exists sk_book_read on public.sk_duty_book;
create policy sk_book_read on public.sk_duty_book for select to authenticated
  using (public.sk_current_role() in ('super_admin','komendant','ochrona') or user_id = auth.uid());
drop policy if exists sk_book_ins on public.sk_duty_book;
create policy sk_book_ins on public.sk_duty_book for insert to authenticated with check (public.sk_is_staff() and user_id = auth.uid());

drop policy if exists sk_loans_read on public.sk_key_loans;
create policy sk_loans_read on public.sk_key_loans for select to authenticated using (public.sk_current_role() in ('super_admin','komendant','ochrona'));
drop policy if exists sk_loans_write on public.sk_key_loans;
create policy sk_loans_write on public.sk_key_loans for insert to authenticated
  with check (public.sk_current_role() in ('super_admin','komendant','ochrona') and issued_by = auth.uid());
drop policy if exists sk_loans_return on public.sk_key_loans;
create policy sk_loans_return on public.sk_key_loans for update to authenticated
  using (public.sk_current_role() in ('super_admin','komendant','ochrona')) with check (public.sk_current_role() in ('super_admin','komendant','ochrona'));

-- SOS
drop policy if exists sk_sos_read on public.sk_sos;
create policy sk_sos_read on public.sk_sos for select to authenticated using (user_id = auth.uid() or public.sk_current_role() in ('super_admin','komendant','ochrona'));
drop policy if exists sk_sos_ins on public.sk_sos;
create policy sk_sos_ins on public.sk_sos for insert to authenticated with check (public.sk_is_staff() and user_id = auth.uid());
drop policy if exists sk_sos_ack on public.sk_sos;
create policy sk_sos_ack on public.sk_sos for update to authenticated
  using (public.sk_current_role() in ('super_admin','komendant','ochrona')) with check (public.sk_current_role() in ('super_admin','komendant','ochrona'));

-- wiadomości: nadawca, adresat; kanał ochrony (recipient null) widzą pracownicy
drop policy if exists sk_msg_read on public.sk_messages;
create policy sk_msg_read on public.sk_messages for select to authenticated
  using (public.sk_is_staff() and (sender_id = auth.uid() or recipient_id = auth.uid() or recipient_id is null));
drop policy if exists sk_msg_ins on public.sk_messages;
create policy sk_msg_ins on public.sk_messages for insert to authenticated with check (public.sk_is_staff() and sender_id = auth.uid());

drop policy if exists sk_att_read on public.sk_attachments;
create policy sk_att_read on public.sk_attachments for select to authenticated using (public.sk_is_staff());
drop policy if exists sk_att_ins on public.sk_attachments;
create policy sk_att_ins on public.sk_attachments for insert to authenticated with check (public.sk_is_staff() and uploaded_by = auth.uid());

-- polecenia: odbiorca (osoba lub rola), zlecający, nadzór; tworzą Super Admin i Komendant
drop policy if exists sk_cmd_read on public.sk_commands;
create policy sk_cmd_read on public.sk_commands for select to authenticated
  using (public.sk_is_supervisor() or (public.sk_is_staff() and (recipient_id = auth.uid() or recipient_role = public.sk_current_role())));
drop policy if exists sk_cmd_ins on public.sk_commands;
create policy sk_cmd_ins on public.sk_commands for insert to authenticated
  with check (public.sk_is_supervisor() and created_by = auth.uid() and status = 'wyslane');
drop policy if exists sk_cmd_ev_read on public.sk_command_events;
create policy sk_cmd_ev_read on public.sk_command_events for select to authenticated
  using (exists (select 1 from public.sk_commands c where c.id = command_id));
drop policy if exists sk_cmd_rec_all on public.sk_command_recurring;
create policy sk_cmd_rec_all on public.sk_command_recurring for all to authenticated
  using (public.sk_is_supervisor()) with check (public.sk_is_supervisor() and created_by = auth.uid());

-- procedury: projekty tworzy Komendant/Super Admin; publikuje tylko Super Admin (RPC); pracownicy widzą opublikowane
drop policy if exists sk_proc_read on public.sk_procedures;
create policy sk_proc_read on public.sk_procedures for select to authenticated
  using (public.sk_is_supervisor() or (public.sk_is_staff() and status = 'opublikowana'));
drop policy if exists sk_proc_ins on public.sk_procedures;
create policy sk_proc_ins on public.sk_procedures for insert to authenticated
  with check (public.sk_is_supervisor() and created_by = auth.uid() and status = 'projekt');
drop policy if exists sk_procv_read on public.sk_procedure_versions;
create policy sk_procv_read on public.sk_procedure_versions for select to authenticated
  using (public.sk_is_supervisor() or (public.sk_is_staff() and published_at is not null));
drop policy if exists sk_procv_ins on public.sk_procedure_versions;
create policy sk_procv_ins on public.sk_procedure_versions for insert to authenticated
  with check (public.sk_is_supervisor() and created_by = auth.uid() and published_at is null and approved_by is null);
drop policy if exists sk_procack_read on public.sk_procedure_acks;
create policy sk_procack_read on public.sk_procedure_acks for select to authenticated using (user_id = auth.uid() or public.sk_is_supervisor());
drop policy if exists sk_procack_ins on public.sk_procedure_acks;
create policy sk_procack_ins on public.sk_procedure_acks for insert to authenticated
  with check (public.sk_is_staff() and user_id = auth.uid()
              and exists (select 1 from public.sk_procedure_versions v where v.id = version_id and v.published_at is not null));

drop policy if exists sk_backups_read on public.sk_backups;
create policy sk_backups_read on public.sk_backups for select to authenticated using (public.sk_admin_ok());

-- uprawnienia tabel (RLS decyduje o wierszach)
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'grant select on public.sk_schema_version, public.sk_email_inbox, public.sk_command_events, public.sk_backups, public.sk_vehicles_on_site to authenticated';
    execute 'grant select, insert, update, delete on public.sk_event_categories, public.sk_form_definitions, public.sk_command_templates,
             public.sk_report_templates, public.sk_checkpoints, public.sk_routes, public.sk_route_points, public.sk_patrol_schedules,
             public.sk_keys, public.sk_command_recurring to authenticated';
    execute 'grant select, insert, update on public.sk_duties, public.sk_patrols, public.sk_incidents, public.sk_awizacje,
             public.sk_vehicle_movements, public.sk_fire_alarms, public.sk_key_loans, public.sk_sos to authenticated';
    execute 'grant select, insert on public.sk_scans, public.sk_duty_book, public.sk_messages, public.sk_attachments,
             public.sk_commands, public.sk_procedures, public.sk_procedure_versions, public.sk_procedure_acks to authenticated';
  end if;
end $$;

-- Realtime
do $$ declare t text; begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['sk_awizacje','sk_vehicle_movements','sk_fire_alarms','sk_commands','sk_sos','sk_messages','sk_patrols','sk_incidents'] loop
      begin execute format('alter publication supabase_realtime add table public.%I', t); exception when duplicate_object then null; end;
    end loop;
  end if;
end $$;

-- Słowniki startowe
insert into public.sk_event_categories(module, name, color, sort_order) values
  ('incydent','Naruszenie terenu','#e3262b',1), ('incydent','Usterka','#f2b233',2), ('incydent','Osoba nieuprawniona','#ff5a1f',3),
  ('incydent','Zagrożenie BHP','#f2b233',4), ('incydent','Inne','#8d98a6',9),
  ('ksiazka','Przekazanie zmiany','#2f7bbf',1), ('ksiazka','Usterka','#f2b233',2)
on conflict do nothing;

-- Rola anonimowa nie wywołuje żadnych funkcji RENGER (Supabase domyślnie nadaje EXECUTE dla PUBLIC)
do $$ declare f record; begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname like 'sk\_%' loop
      execute format('revoke execute on function %s from public, anon', f.sig);
      execute format('grant execute on function %s to authenticated, service_role', f.sig);
    end loop;
    -- funkcje wyłącznie serwerowe / właściciela
    revoke execute on function public.sk_bootstrap_first_super_admin(text) from authenticated;
    revoke execute on function public.sk_run_command_jobs() from authenticated;
    revoke execute on function public.sk_audit(text,text,text,jsonb) from authenticated;
    revoke execute on function public.sk_notify_admins(text,text,text,uuid,jsonb) from authenticated;
    revoke execute on function public.sk_kill_auth_sessions(uuid) from authenticated;
  end if;
end $$;
