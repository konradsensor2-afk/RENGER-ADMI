-- =====================================================================
-- SK NEXILIS · RENGER RC 1.6 · Migracja 0013 (SERWER FIRMOWY): Zarządzaj posterunkami
--  Posterunek: godziny, wymagana obsada, telefon, instrukcja. Grafik służb, braki obsady, polecenie do posterunku, godziny załogi.
--  Komendant działa tylko na swoich obiektach (sk_can_manage_site). Pracownik widzi własny grafik.
-- =====================================================================
insert into public.sk_schema_version(version) values ('0013_posterunki_grafik') on conflict do nothing;

alter table public.sk_posts add column if not exists min_crew int not null default 0 check (min_crew between 0 and 50);  -- 0 = nie pilnuj obsady
alter table public.sk_posts add column if not exists open_from time;   -- oba puste = całą dobę
alter table public.sk_posts add column if not exists open_to time;
alter table public.sk_posts add column if not exists days smallint[] not null default '{1,2,3,4,5,6,7}' check (days <@ '{1,2,3,4,5,6,7}'::smallint[]);
alter table public.sk_posts add column if not exists phone text check (char_length(phone) <= 40);
alter table public.sk_posts add column if not exists instruction text check (char_length(instruction) <= 4000);
alter table public.sk_posts add column if not exists short_since timestamptz;
alter table public.sk_posts add column if not exists short_alerted boolean not null default false;

create table if not exists public.sk_shifts (
  id uuid primary key default gen_random_uuid(), post_id uuid not null references public.sk_posts(id) on delete cascade, user_id uuid not null references public.sk_profiles(id) on delete cascade,
  starts_at timestamptz not null, ends_at timestamptz not null, note text check (char_length(note) <= 300), late_alert_at timestamptz,
  created_by uuid references public.sk_profiles(id), created_at timestamptz not null default now(),
  check (ends_at > starts_at and ends_at <= starts_at + interval '24 hours')
);
create index if not exists sk_shifts_post_idx on public.sk_shifts(post_id, starts_at);
create index if not exists sk_shifts_user_idx on public.sk_shifts(user_id, starts_at);
alter table public.sk_shifts enable row level security;

create or replace function public.sk_can_manage_post(p_post uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.sk_posts p where p.id = p_post and p.is_active and public.sk_can_manage_site(p.site_id))
$$;
create or replace function public.sk_kto(p_user uuid) returns text
language sql stable security definer set search_path = public as $$ select coalesce(nullif(full_name,''), split_part(email,'@',1)) from public.sk_profiles where id = p_user $$;

create or replace function public.sk_post_details(p_id uuid, p_min int, p_from time, p_to time, p_days smallint[], p_phone text, p_instruction text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.sk_can_manage_post(p_id) then raise exception 'To nie jest Twój posterunek' using errcode = '42501'; end if;
  if coalesce(p_min, 0) not between 0 and 50 then raise exception 'Wymagana obsada: od 0 do 50 osób'; end if;
  if (p_from is null) <> (p_to is null) then raise exception 'Podaj obie godziny albo zostaw obie puste (cała doba)'; end if;
  if coalesce(cardinality(p_days), 0) = 0 then raise exception 'Zaznacz co najmniej jeden dzień tygodnia'; end if;
  update public.sk_posts set min_crew = coalesce(p_min, 0), open_from = p_from, open_to = p_to, days = p_days, phone = nullif(btrim(p_phone), ''),
    instruction = nullif(btrim(p_instruction), ''), short_since = null, short_alerted = false where id = p_id;
  perform public.sk_audit('post.details', 'post', p_id::text, jsonb_build_object('min', p_min, 'from', p_from, 'to', p_to, 'days', p_days));
end $$;

-- Jedna osoba nie może mieć dwóch służb naraz
create or replace function public.sk_shift_save(p_id uuid, p_post uuid, p_user uuid, p_from timestamptz, p_to timestamptz, p_note text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid := p_id; k record;
begin
  if not public.sk_can_manage_post(p_post) then raise exception 'To nie jest Twój posterunek' using errcode = '42501'; end if;
  if v is not null and not exists (select 1 from public.sk_shifts s where s.id = v and public.sk_can_manage_post(s.post_id)) then raise exception 'Nie ma takiej służby w grafiku' using errcode = '42501'; end if;
  if not exists (select 1 from public.sk_profiles where id = p_user and is_active and role in ('ochrona','patrol')) then raise exception 'Wybierz aktywnego pracownika ochrony lub patrolu'; end if;
  if p_from is null or p_to is null or p_to <= p_from then raise exception 'Koniec służby musi być po jej początku'; end if;
  if p_to > p_from + interval '24 hours' then raise exception 'Jedna służba może trwać najwyżej 24 godziny'; end if;
  perform pg_advisory_xact_lock(hashtext('sk_shift' || p_user::text));
  select s.starts_at, s.ends_at, o.name into k from public.sk_shifts s join public.sk_posts o on o.id = s.post_id
   where s.user_id = p_user and s.id is distinct from v and s.starts_at < p_to and s.ends_at > p_from limit 1;
  if found then raise exception '% ma już służbę: %, % – %', public.sk_kto(p_user), k.name, to_char(k.starts_at at time zone 'Europe/Warsaw','DD.MM HH24:MI'), to_char(k.ends_at at time zone 'Europe/Warsaw','DD.MM HH24:MI'); end if;
  if v is null then insert into public.sk_shifts(post_id, user_id, starts_at, ends_at, note, created_by) values (p_post, p_user, p_from, p_to, nullif(btrim(p_note),''), auth.uid()) returning id into v;
  else update public.sk_shifts set post_id = p_post, user_id = p_user, starts_at = p_from, ends_at = p_to, note = nullif(btrim(p_note),''), late_alert_at = null where id = v; end if;
  insert into public.sk_post_members(post_id, user_id, added_by) values (p_post, p_user, auth.uid()) on conflict do nothing;   -- żeby mógł rozpocząć tam służbę
  perform public.sk_audit('shift.save', 'shift', v::text, jsonb_build_object('post', p_post, 'user', p_user, 'from', p_from, 'to', p_to));
  return v;
end $$;
create or replace function public.sk_shift_delete(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.sk_shifts s where s.id = p_id and public.sk_can_manage_post(s.post_id)) then raise exception 'Nie ma takiej służby w grafiku' using errcode = '42501'; end if;
  delete from public.sk_shifts where id = p_id;
  perform public.sk_audit('shift.delete', 'shift', p_id::text, '{}'::jsonb);
end $$;
-- Kopiuje tydzień grafiku o 7 dni do przodu (te same godziny zegarowe, także przy zmianie czasu). Kolizje pomija.
create or replace function public.sk_shift_copy_week(p_monday date) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r record; f timestamptz; t timestamptz; n int := 0; pom int := 0;
begin
  if not public.sk_is_supervisor() then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
  for r in select s.* from public.sk_shifts s where public.sk_can_manage_post(s.post_id)
      and s.starts_at >= p_monday::timestamp at time zone 'Europe/Warsaw' and s.starts_at < (p_monday + 7)::timestamp at time zone 'Europe/Warsaw' order by s.starts_at loop
    f := ((r.starts_at at time zone 'Europe/Warsaw') + interval '7 days') at time zone 'Europe/Warsaw'; t := ((r.ends_at at time zone 'Europe/Warsaw') + interval '7 days') at time zone 'Europe/Warsaw';
    if t > f and t <= f + interval '24 hours' and exists (select 1 from public.sk_profiles where id = r.user_id and is_active and role in ('ochrona','patrol'))
       and not exists (select 1 from public.sk_shifts x where x.user_id = r.user_id and x.starts_at < t and x.ends_at > f) then
      insert into public.sk_shifts(post_id, user_id, starts_at, ends_at, note, created_by) values (r.post_id, r.user_id, f, t, r.note, auth.uid()); n := n + 1;
    else pom := pom + 1; end if;
  end loop;
  perform public.sk_audit('shift.copy_week', 'shift', p_monday::text, jsonb_build_object('dodano', n, 'pominieto', pom));
  return jsonb_build_object('dodano', n, 'pominieto', pom);
end $$;

create or replace function public.sk_grafik(p_from date, p_days int default 7) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a timestamptz := p_from::timestamp at time zone 'Europe/Warsaw'; b timestamptz := (p_from + least(greatest(p_days,1),42))::timestamp at time zone 'Europe/Warsaw';
begin
  if not public.sk_is_supervisor() then raise exception 'Grafik układa Komendant i Super Administrator' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'post_id', s.post_id, 'user_id', s.user_id, 'name', public.sk_kto(s.user_id), 'from', s.starts_at, 'to', s.ends_at, 'note', s.note,
      'late', s.starts_at < now() - interval '10 minutes' and s.ends_at > now() and not exists (select 1 from public.sk_duties d where d.user_id = s.user_id and d.started_at between s.starts_at - interval '3 hours' and s.ends_at),
      'missed', s.ends_at <= now() and not exists (select 1 from public.sk_duties d where d.user_id = s.user_id and d.started_at < s.ends_at and coalesce(d.ended_at, now()) > s.starts_at)) order by s.starts_at)
    from public.sk_shifts s where s.starts_at < b and s.ends_at > a and public.sk_can_manage_post(s.post_id)), '[]');
end $$;
-- Własny grafik pracownika: 14 dni, z telefonem i instrukcją posterunku
create or replace function public.sk_my_shifts() returns table(id uuid, post_id uuid, post text, site text, starts_at timestamptz, ends_at timestamptz, note text, phone text, instruction text)
language sql stable security definer set search_path = public as $$
  select s.id, s.post_id, p.name, o.name, s.starts_at, s.ends_at, s.note, p.phone, p.instruction from public.sk_shifts s join public.sk_posts p on p.id = s.post_id and p.is_active join public.sk_sites o on o.id = p.site_id
   where s.user_id = auth.uid() and public.sk_is_staff() and s.ends_at > now() and s.starts_at < now() + interval '14 days' order by s.starts_at
$$;
create or replace function public.sk_post_info(p_post uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('post', p.name, 'site', s.name, 'address', s.address, 'phone', p.phone, 'instruction', p.instruction) from public.sk_posts p join public.sk_sites s on s.id = p.site_id where p.id = p_post and public.sk_can_see_post(p.id)
$$;

-- Polecenie do osób na służbie na posterunku; gdy nikogo nie ma – do wszystkich przydzielonych
create or replace function public.sk_post_command(p_post uuid, p_title text, p_body text default null, p_priority text default 'normalny', p_due timestamptz default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare v uuid[]; v_duty boolean := true;
begin
  if not public.sk_can_manage_post(p_post) then raise exception 'To nie jest Twój posterunek' using errcode = '42501'; end if;
  if nullif(btrim(coalesce(p_title,'')),'') is null then raise exception 'Wpisz treść polecenia'; end if;
  select array_agg(distinct d.user_id) into v from public.sk_duties d where d.post_id = p_post and d.ended_at is null and d.started_at > now() - interval '24 hours';
  if v is null then v_duty := false; select array_agg(m.user_id) into v from public.sk_post_members m join public.sk_profiles p on p.id = m.user_id and p.is_active where m.post_id = p_post; end if;
  if v is null then raise exception 'Na tym posterunku nikogo nie ma. Najpierw dodaj osobę.'; end if;
  insert into public.sk_commands(title, body, priority, due_at, recipient_id, created_by) select left(btrim(p_title),120), nullif(btrim(p_body),''), p_priority, p_due, u, auth.uid() from unnest(v) u;
  return jsonb_build_object('osoby', cardinality(v), 'na_sluzbie', v_duty);
end $$;

-- Godziny załogi: plan z grafiku i czas ze służb (przycięte do wybranego okresu)
create or replace function public.sk_godziny(p_from date, p_to date) returns table(user_id uuid, osoba text, posterunek text, plan_h numeric, praca_h numeric, sluzby bigint, nieobecnosci bigint)
language plpgsql stable security definer set search_path = public as $$
declare a timestamptz := p_from::timestamp at time zone 'Europe/Warsaw'; b timestamptz := (p_to + 1)::timestamp at time zone 'Europe/Warsaw';
begin
  if not public.sk_is_supervisor() then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
  if p_to < p_from or p_to > p_from + 366 then raise exception 'Wybierz okres do 12 miesięcy'; end if;
  return query
  with posty as (select p.id, s.name || ' · ' || p.name as n from public.sk_posts p join public.sk_sites s on s.id = p.site_id where public.sk_can_manage_site(p.site_id)),
  pl as (select x.user_id u, x.post_id o, sum(extract(epoch from least(x.ends_at,b) - greatest(x.starts_at,a))) sek,
      count(*) filter (where x.ends_at <= now() and not exists (select 1 from public.sk_duties d where d.user_id = x.user_id and d.started_at < x.ends_at and coalesce(d.ended_at, now()) > x.starts_at)) nieob
      from public.sk_shifts x join posty on posty.id = x.post_id where x.starts_at < b and x.ends_at > a group by 1,2),
  pr as (select d.user_id u, d.post_id o, sum(extract(epoch from least(coalesce(d.ended_at, least(now(), d.started_at + interval '24 hours')), b) - greatest(d.started_at, a))) sek, count(*) ile
      from public.sk_duties d where d.started_at < b and coalesce(d.ended_at, now()) > a and (d.post_id in (select id from posty)
        or (d.post_id is null and (public.sk_current_role() = 'super_admin' or exists (select 1 from public.sk_post_members m join posty on posty.id = m.post_id where m.user_id = d.user_id)))) group by 1,2)
  select coalesce(pl.u, pr.u), public.sk_kto(coalesce(pl.u, pr.u)), coalesce((select n from posty where id = coalesce(pl.o, pr.o)), 'bez posterunku'), round((coalesce(pl.sek,0)/3600)::numeric, 2),
    round((greatest(coalesce(pr.sek,0),0)/3600)::numeric, 2), coalesce(pr.ile, 0), coalesce(pl.nieob, 0) from pl full join pr on pl.u = pr.u and pl.o is not distinct from pr.o order by 2, 3;
end $$;

create or replace function public.sk_post_open(p public.sk_posts, p_at timestamptz) returns boolean
language sql immutable as $$
  select case when p.open_from is null then extract(isodow from l)::smallint = any(p.days)
    when p.open_from < p.open_to then extract(isodow from l)::smallint = any(p.days) and l::time >= p.open_from and l::time < p.open_to
    else (l::time >= p.open_from and extract(isodow from l)::smallint = any(p.days)) or (l::time < p.open_to and extract(isodow from l - interval '1 day')::smallint = any(p.days)) end
  from (select p_at at time zone 'Europe/Warsaw' l) x
$$;
-- Co 2 minuty: kto nie rozpoczął służby (10 min po czasie) i gdzie brakuje ludzi (dłużej niż 10 min). Jedno powiadomienie na zdarzenie.
create or replace function public.sk_grafik_alerty() returns int
language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; v int;
begin
  for r in select s.id, s.user_id, s.starts_at, p.name post, o.id site_id, o.name site from public.sk_shifts s join public.sk_posts p on p.id = s.post_id and p.is_active join public.sk_sites o on o.id = p.site_id and o.is_active
      where s.late_alert_at is null and s.starts_at < now() - interval '10 minutes' and s.starts_at > now() - interval '6 hours' and s.ends_at > now()
        and not exists (select 1 from public.sk_duties d where d.user_id = s.user_id and d.started_at between s.starts_at - interval '3 hours' and s.ends_at) loop
    update public.sk_shifts set late_alert_at = now() where id = r.id; n := n + 1;
    perform public.sk_notify_site(r.site_id, 'Nie rozpoczął służby', public.sk_kto(r.user_id) || ' – ' || r.site || ', ' || r.post || '. Początek miał być o ' || to_char(r.starts_at at time zone 'Europe/Warsaw','HH24:MI') || '.');
  end loop;
  for r in select p.*, o.name site from public.sk_posts p join public.sk_sites o on o.id = p.site_id and o.is_active where p.is_active and p.min_crew > 0 loop
    select count(distinct d.user_id) into v from public.sk_duties d where d.post_id = r.id and d.ended_at is null and d.started_at > now() - interval '24 hours';
    if v < r.min_crew and public.sk_post_open((select x from public.sk_posts x where x.id = r.id), now()) then
      if r.short_since is null then update public.sk_posts set short_since = now() where id = r.id;
      elsif not r.short_alerted and r.short_since < now() - interval '10 minutes' then
        update public.sk_posts set short_alerted = true where id = r.id; n := n + 1;
        perform public.sk_notify_site(r.site_id, 'Brakuje obsady', r.site || ', ' || r.name || ': na służbie ' || v || ', potrzeba ' || r.min_crew || '.');
      end if;
    elsif r.short_since is not null then update public.sk_posts set short_since = null, short_alerted = false where id = r.id; end if;
  end loop;
  return n;
end $$;
create or replace function public.sk_notify_site(p_site uuid, p_title text, p_body text) returns void
language sql security definer set search_path = public as $$
  insert into public.sk_notifications(recipient_id, kind, title, body, data) select p.id, 'obsada', p_title, p_body, jsonb_build_object('site_id', p_site) from public.sk_profiles p
   where p.is_active and (p.role = 'super_admin' or (p.role = 'komendant' and exists (select 1 from public.sk_site_commanders c where c.site_id = p_site and c.user_id = p.id)))
$$;

-- Podgląd załogi uzupełniony o dane posterunków i osoby zaplanowane teraz
create or replace function public.sk_posts_view() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.sk_is_supervisor() then raise exception 'Brak uprawnień' using errcode = '42501'; end if;
  return coalesce((select jsonb_object_agg(p.id, jsonb_build_object('min', p.min_crew, 'from', to_char(p.open_from,'HH24:MI'), 'to', to_char(p.open_to,'HH24:MI'), 'days', p.days, 'phone', p.phone, 'instruction', p.instruction,
      'open', public.sk_post_open(p, now()), 'now', (select count(distinct d.user_id) from public.sk_duties d where d.post_id = p.id and d.ended_at is null and d.started_at > now() - interval '24 hours'),
      'plan', coalesce((select jsonb_agg(jsonb_build_object('name', public.sk_kto(s.user_id), 'user_id', s.user_id, 'from', s.starts_at, 'to', s.ends_at) order by s.starts_at) from public.sk_shifts s where s.post_id = p.id and s.ends_at > now() and s.starts_at < now() + interval '12 hours'), '[]')))
    from public.sk_posts p join public.sk_sites o on o.id = p.site_id and o.is_active where p.is_active and public.sk_can_manage_site(p.site_id)), '{}');
end $$;

drop policy if exists sk_shifts_read on public.sk_shifts;
create policy sk_shifts_read on public.sk_shifts for select to authenticated using ((user_id = auth.uid() and public.sk_is_staff()) or public.sk_can_manage_post(post_id));
do $$ declare f text; begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke all on public.sk_shifts from public, anon, authenticated; grant select on public.sk_shifts to authenticated; grant select, insert, update, delete on public.sk_shifts to service_role;
    foreach f in array array['sk_can_manage_post(uuid)','sk_post_details(uuid,int,time,time,smallint[],text,text)','sk_shift_save(uuid,uuid,uuid,timestamptz,timestamptz,text)','sk_shift_delete(uuid)','sk_shift_copy_week(date)',
      'sk_grafik(date,int)','sk_my_shifts()','sk_post_info(uuid)','sk_post_command(uuid,text,text,text,timestamptz)','sk_godziny(date,date)','sk_posts_view()'] loop
      execute format('revoke execute on function public.%s from public, anon', f); execute format('grant execute on function public.%s to authenticated', f);
    end loop;
    foreach f in array array['sk_kto(uuid)','sk_grafik_alerty()','sk_notify_site(uuid,text,text)','sk_post_open(public.sk_posts,timestamptz)'] loop
      execute format('revoke execute on function public.%s from public, anon, authenticated', f); execute format('grant execute on function public.%s to service_role', f);
    end loop;
  end if;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table public.sk_shifts'; exception when duplicate_object then null; end;
    begin execute 'alter publication supabase_realtime add table public.sk_notifications'; exception when duplicate_object then null; end;
  end if;
end $$;
do $$ begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then return; end if;
  perform cron.unschedule(jobid) from cron.job where jobname = 'renger-grafik-alerty';
  perform cron.schedule('renger-grafik-alerty', '*/2 * * * *', 'select public.sk_grafik_alerty()');
end $$;
