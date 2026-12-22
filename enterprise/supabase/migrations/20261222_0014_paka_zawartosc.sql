-- =====================================================================
-- SK NEXILIS · RENGER RC 1.6 · Migracja 0014 (SERWER FIRMOWY): co jest na pace
--  Wjazd: lista rzeczy pod numerem rejestracyjnym. Wyjazd: co jest, czego brakuje, co doszło. Historia pojazdu do podpowiedzi w telefonie.
-- =====================================================================
insert into public.sk_schema_version(version) values ('0014_paka_zawartosc') on conflict do nothing;
create or replace function public.sk_lista_rzeczy(j jsonb) returns boolean language sql immutable as $$
  select j is null or (jsonb_typeof(j) = 'array' and jsonb_array_length(j) <= 40 and not exists (select 1 from jsonb_array_elements(case when jsonb_typeof(j) = 'array' then j else '[]' end) x where jsonb_typeof(x) <> 'string' or char_length(x #>> '{}') > 100))
$$;
alter table public.sk_cargo_checks add column if not exists entry_items jsonb not null default '[]' check (public.sk_lista_rzeczy(entry_items));
alter table public.sk_cargo_checks add column if not exists exit_items jsonb check (exit_items is null or (jsonb_typeof(exit_items) = 'object' and public.sk_lista_rzeczy(exit_items -> 'jest') and public.sk_lista_rzeczy(exit_items -> 'brak') and public.sk_lista_rzeczy(exit_items -> 'doszlo')));
drop policy if exists sk_cargo_insert on public.sk_cargo_checks;
create policy sk_cargo_insert on public.sk_cargo_checks for insert to authenticated with check (
  public.sk_is_staff() and entry_by = auth.uid() and split_part(entry_photo, '/', 1) = auth.uid()::text
  and status = 'otwarta' and verdict is null and exit_photo is null and exit_by is null and exit_at is null
  and analysis is null and ai is null and ai_runs = 0 and incident_id is null and exit_items is null);

-- Zamknięcie kontroli z listą rzeczy. Starsze telefony (bez p_items) działają dalej.
create or replace function public.sk_cargo_close(p_id uuid, p_exit_photo text, p_verdict text, p_analysis jsonb, p_note text, p_exit_at timestamptz, p_items jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid; was text; d text;
begin
  if not (p_items is null or (jsonb_typeof(p_items) = 'object' and public.sk_lista_rzeczy(p_items -> 'jest') and public.sk_lista_rzeczy(p_items -> 'brak') and public.sk_lista_rzeczy(p_items -> 'doszlo'))) then raise exception 'Nieprawidłowa lista rzeczy'; end if;
  select status into was from public.sk_cargo_checks where id = p_id;
  v := public.sk_cargo_close(p_id, p_exit_photo, p_verdict, p_analysis, p_note, coalesce(p_exit_at, now()));
  if was = 'otwarta' and p_items is not null then
    update public.sk_cargo_checks set exit_items = p_items where id = p_id;
    d := concat_ws('. ', (select 'Brakuje: ' || string_agg(x, ', ') from jsonb_array_elements_text(coalesce(p_items -> 'brak', '[]')) x), (select 'Doszło: ' || string_agg(x, ', ') from jsonb_array_elements_text(coalesce(p_items -> 'doszlo', '[]')) x));
    if v is not null and d <> '' then update public.sk_incidents set description = left(description || '. ' || d, 2000) where id = v; end if;
  end if;
  return v;
end $$;

-- Co wiadomo o pojeździe: wcześniejsze niezgodności (90 dni) i ważna awizacja
create or replace function public.sk_cargo_history(p_plate text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p text := public.sk_norm_plate(p_plate);
begin
  if not public.sk_is_staff() then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
  return jsonb_build_object('plate', p,
    'kontrole', (select count(*) from public.sk_cargo_checks where plate = p and status = 'zamknieta' and entry_at > now() - interval '90 days'),
    'niezgodne', (select count(*) from public.sk_cargo_checks where plate = p and verdict in ('roznica','podejrzane') and entry_at > now() - interval '90 days'),
    'ostatnia_niezgodnosc', (select max(exit_at) from public.sk_cargo_checks where plate = p and verdict in ('roznica','podejrzane')),
    'awizowany', exists (select 1 from public.sk_awizacje a where p = any(a.plates) and a.status not in ('anulowana','odrzucona') and a.valid_from <= now() and a.valid_to >= now() - interval '12 hours'));
end $$;
do $$ declare f text; begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    foreach f in array array['sk_cargo_close(uuid,text,text,jsonb,text,timestamptz,jsonb)','sk_cargo_history(text)','sk_lista_rzeczy(jsonb)'] loop
      execute format('revoke execute on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated, service_role', f);
    end loop;
  end if;
end $$;
