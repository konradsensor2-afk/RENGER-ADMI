-- =====================================================================
-- SK NEXILIS · RENGER RC 1.5 · Migracja 0012 (SERWER FIRMOWY): Komendant – obiekty, posterunki, załoga
--  Super Administrator widzi wszystko i przydziela Komendantów do obiektów.
--  Komendant dodaje własne obiekty i posterunki, przydziela ludzi i widzi załogę swoich obiektów.
--  Ochrona i patrol widzą tylko posterunki, do których są przydzieleni.
-- =====================================================================
insert into public.sk_schema_version(version) values ('0012_obiekty_zaloga') on conflict do nothing;

create table if not exists public.sk_sites (
  id uuid primary key default gen_random_uuid(), name text not null check (char_length(btrim(name)) between 1 and 100),
  address text check (char_length(address) <= 200), note text check (char_length(note) <= 500),
  is_active boolean not null default true, created_by uuid references public.sk_profiles(id), created_at timestamptz not null default now()
);
create unique index if not exists sk_sites_name_uq on public.sk_sites (lower(btrim(name))) where is_active;
create table if not exists public.sk_site_commanders (
  site_id uuid not null references public.sk_sites(id) on delete cascade, user_id uuid not null references public.sk_profiles(id) on delete cascade,
  primary key (site_id, user_id)
);
create index if not exists sk_site_commanders_user_idx on public.sk_site_commanders(user_id);
alter table public.sk_posts add column if not exists site_id uuid references public.sk_sites(id) on delete cascade;
alter table public.sk_posts add column if not exists is_active boolean not null default true;
alter table public.sk_posts drop constraint if exists sk_posts_name_key;
create unique index if not exists sk_posts_site_name_uq on public.sk_posts (site_id, lower(btrim(name))) where is_active;
create table if not exists public.sk_post_members (
  post_id uuid not null references public.sk_posts(id) on delete cascade, user_id uuid not null references public.sk_profiles(id) on delete cascade,
  added_by uuid references public.sk_profiles(id), created_at timestamptz not null default now(), primary key (post_id, user_id)
);
create index if not exists sk_post_members_user_idx on public.sk_post_members(user_id);
alter table public.sk_duties add column if not exists post_id uuid references public.sk_posts(id) on delete set null;
create index if not exists sk_duties_open_idx on public.sk_duties(user_id, started_at desc) where ended_at is null;

create or replace function public.sk_can_manage_site(p_site uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.sk_current_role() = 'super_admin'
      or (public.sk_current_role() = 'komendant' and exists (select 1 from public.sk_site_commanders where site_id = p_site and user_id = auth.uid()))
$$;
create or replace function public.sk_can_see_post(p_post uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.sk_is_staff() and exists (select 1 from public.sk_posts p where p.id = p_post and (public.sk_can_manage_site(p.site_id)
    or exists (select 1 from public.sk_post_members m where m.post_id = p.id and m.user_id = auth.uid())))
$$;

create or replace function public.sk_site_save(p_id uuid, p_name text, p_address text default null, p_note text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid := p_id;
begin
  if not public.sk_is_supervisor() then raise exception 'Obiekty dodaje Komendant lub Super Administrator' using errcode = '42501'; end if;
  if nullif(btrim(coalesce(p_name,'')),'') is null then raise exception 'Podaj nazwę obiektu'; end if;
  if v is null then
    insert into public.sk_sites(name, address, note, created_by) values (btrim(p_name), nullif(btrim(p_address),''), nullif(btrim(p_note),''), auth.uid()) returning id into v;
    if public.sk_current_role() = 'komendant' then insert into public.sk_site_commanders values (v, auth.uid()); end if;
  else
    if not public.sk_can_manage_site(v) then raise exception 'To nie jest Twój obiekt' using errcode = '42501'; end if;
    update public.sk_sites set name = btrim(p_name), address = nullif(btrim(p_address),''), note = nullif(btrim(p_note),'') where id = v;
  end if;
  perform public.sk_audit('site.save', 'site', v::text, jsonb_build_object('name', p_name));
  return v;
exception when unique_violation then raise exception 'Obiekt o tej nazwie już istnieje';
end $$;
create or replace function public.sk_site_archive(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.sk_can_manage_site(p_id) then raise exception 'To nie jest Twój obiekt' using errcode = '42501'; end if;
  update public.sk_sites set is_active = false where id = p_id; update public.sk_posts set is_active = false where site_id = p_id;
  perform public.sk_audit('site.archive', 'site', p_id::text, '{}'::jsonb);
end $$;
create or replace function public.sk_site_commander(p_site uuid, p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if public.sk_current_role() <> 'super_admin' then raise exception 'Komendantów przydziela Super Administrator' using errcode = '42501'; end if;
  if p_on then
    if not exists (select 1 from public.sk_profiles where id = p_user and role = 'komendant' and is_active) then raise exception 'Wybierz aktywne konto Komendanta'; end if;
    insert into public.sk_site_commanders values (p_site, p_user) on conflict do nothing;
  else delete from public.sk_site_commanders where site_id = p_site and user_id = p_user; end if;
  perform public.sk_audit('site.commander', 'site', p_site::text, jsonb_build_object('user', p_user, 'on', p_on));
end $$;
create or replace function public.sk_post_save(p_id uuid, p_site uuid, p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v uuid := p_id; s uuid := p_site;
begin
  if v is not null then select site_id into s from public.sk_posts where id = v; end if;
  if s is null or not public.sk_can_manage_site(s) then raise exception 'To nie jest Twój obiekt' using errcode = '42501'; end if;
  if nullif(btrim(coalesce(p_name,'')),'') is null then raise exception 'Podaj nazwę posterunku'; end if;
  if v is null then insert into public.sk_posts(name, site_id) values (btrim(p_name), s) returning id into v;
  else update public.sk_posts set name = btrim(p_name) where id = v; end if;
  perform public.sk_audit('post.save', 'post', v::text, jsonb_build_object('name', p_name));
  return v;
exception when unique_violation then raise exception 'Posterunek o tej nazwie już jest w tym obiekcie';
end $$;
create or replace function public.sk_post_archive(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.sk_posts p where p.id = p_id and public.sk_can_manage_site(p.site_id)) then raise exception 'To nie jest Twój posterunek' using errcode = '42501'; end if;
  update public.sk_posts set is_active = false where id = p_id;
  perform public.sk_audit('post.archive', 'post', p_id::text, '{}'::jsonb);
end $$;
create or replace function public.sk_post_member(p_post uuid, p_user uuid, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.sk_posts p where p.id = p_post and p.is_active and public.sk_can_manage_site(p.site_id)) then raise exception 'To nie jest Twój posterunek' using errcode = '42501'; end if;
  if p_on then
    if not exists (select 1 from public.sk_profiles where id = p_user and is_active and role in ('ochrona','patrol')) then raise exception 'Do posterunku można przydzielić aktywnego pracownika ochrony lub patrolu'; end if;
    insert into public.sk_post_members(post_id, user_id, added_by) values (p_post, p_user, auth.uid()) on conflict do nothing;
  else delete from public.sk_post_members where post_id = p_post and user_id = p_user; end if;
  perform public.sk_audit('post.member', 'post', p_post::text, jsonb_build_object('user', p_user, 'on', p_on));
end $$;

-- Posterunki zalogowanej osoby (wybór przy rozpoczęciu służby)
create or replace function public.sk_my_posts() returns table(post_id uuid, post text, site text)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, s.name from public.sk_post_members m join public.sk_posts p on p.id = m.post_id and p.is_active
    join public.sk_sites s on s.id = p.site_id and s.is_active
   where m.user_id = auth.uid() and public.sk_is_staff() order by s.name, p.name
$$;
-- Obcy posterunek przy służbie jest pomijany (bez błędu, żeby nie zgubić wpisu z kolejki offline)
create or replace function public.sk_duty_post() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.post_id is not null and not exists (select 1 from public.sk_post_members where post_id = new.post_id and user_id = new.user_id) then new.post_id := null; end if;
  return new;
end $$;
drop trigger if exists sk_duty_post on public.sk_duties;
create trigger sk_duty_post before insert or update of post_id on public.sk_duties for each row execute function public.sk_duty_post();

-- Podgląd całej załogi: obiekty → posterunki → ludzie, kto jest teraz na służbie i kiedy ostatnio był online
create or replace function public.sk_crew_view() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v_admin boolean := public.sk_current_role() = 'super_admin'; v_day timestamptz := date_trunc('day', now() at time zone 'Europe/Warsaw') at time zone 'Europe/Warsaw';
begin
  if not public.sk_is_supervisor() then raise exception 'Podgląd załogi ma Komendant i Super Administrator' using errcode = '42501'; end if;
  return (
  with people as (
    select p.id, coalesce(nullif(p.full_name,''), split_part(p.email,'@',1)) as name, p.email, p.phone, p.role,
      (select jsonb_build_object('since', d.started_at, 'post_id', d.post_id) from public.sk_duties d
        where d.user_id = p.id and d.ended_at is null and d.started_at > now() - interval '24 hours' order by d.started_at desc limit 1) as duty,
      (select max(greatest(x.last_seen_at, x.last_sync_at)) from public.sk_devices x where x.assigned_user_id = p.id) as seen,
      (select count(*) from public.sk_patrols t where t.user_id = p.id and t.started_at >= v_day) as patrols,
      (select count(*) from public.sk_incidents i where i.user_id = p.id and i.occurred_at >= v_day) as incidents,
      exists (select 1 from public.sk_sos s where s.user_id = p.id and s.acknowledged_at is null) as sos
      from public.sk_profiles p where p.is_active and p.role in ('ochrona','patrol')
  ), person as (select id, to_jsonb(people) as j from people),
  mine as (select s.* from public.sk_sites s where s.is_active and public.sk_can_manage_site(s.id))
  select jsonb_build_object('admin', v_admin, 'at', now(),
    'sites', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'address', s.address, 'note', s.note,
        'commanders', coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', coalesce(nullif(c.full_name,''), c.email)) order by c.full_name)
            from public.sk_site_commanders sc join public.sk_profiles c on c.id = sc.user_id and c.is_active where sc.site_id = s.id), '[]'),
        'posts', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', o.name,
            'crew', coalesce((select jsonb_agg(pr.j order by pr.j ->> 'name') from public.sk_post_members m join person pr on pr.id = m.user_id where m.post_id = o.id), '[]')) order by o.name)
            from public.sk_posts o where o.site_id = s.id and o.is_active), '[]')) order by s.name) from mine s), '[]'),
    'free', coalesce((select jsonb_agg(pr.j order by pr.j ->> 'name') from person pr where not exists (
        select 1 from public.sk_post_members m join public.sk_posts o on o.id = m.post_id and o.is_active where m.user_id = pr.id)), '[]'),
    'staff', coalesce((select jsonb_agg(jsonb_build_object('id', q.id, 'name', q.name, 'role', q.role) order by q.name) from people q), '[]'),
    'commanders', case when v_admin then coalesce((select jsonb_agg(jsonb_build_object('id', k.id, 'name', coalesce(nullif(k.full_name,''), k.email)) order by k.full_name)
        from public.sk_profiles k where k.role = 'komendant' and k.is_active), '[]') else '[]' end));
end $$;

do $$ declare t text; f text; begin
  foreach t in array array['sk_sites','sk_site_commanders','sk_post_members'] loop execute format('alter table public.%I enable row level security', t); end loop;
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke all on public.sk_sites, public.sk_site_commanders, public.sk_post_members from public, anon, authenticated;
    grant select on public.sk_sites, public.sk_site_commanders, public.sk_post_members to authenticated;
    revoke insert, update, delete on public.sk_posts from authenticated;
    grant select, insert, update, delete on public.sk_sites, public.sk_site_commanders, public.sk_post_members to service_role;
    foreach f in array array['sk_can_manage_site(uuid)','sk_can_see_post(uuid)','sk_site_save(uuid,text,text,text)','sk_site_archive(uuid)','sk_site_commander(uuid,uuid,boolean)',
      'sk_post_save(uuid,uuid,text)','sk_post_archive(uuid)','sk_post_member(uuid,uuid,boolean)','sk_my_posts()','sk_crew_view()'] loop
      execute format('revoke execute on function public.%s from public, anon', f);
      execute format('grant execute on function public.%s to authenticated', f);
    end loop;
    revoke execute on function public.sk_duty_post() from public, anon, authenticated;
  end if;
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin execute 'alter publication supabase_realtime add table public.sk_duties'; exception when duplicate_object then null; end;
  end if;
end $$;
drop policy if exists sk_sites_read on public.sk_sites;
create policy sk_sites_read on public.sk_sites for select to authenticated using (public.sk_can_manage_site(id)
  or exists (select 1 from public.sk_posts p where p.site_id = sk_sites.id and public.sk_can_see_post(p.id)));
drop policy if exists sk_site_commanders_read on public.sk_site_commanders;
create policy sk_site_commanders_read on public.sk_site_commanders for select to authenticated using (public.sk_can_manage_site(site_id));
drop policy if exists sk_post_members_read on public.sk_post_members;
create policy sk_post_members_read on public.sk_post_members for select to authenticated using (user_id = auth.uid() or public.sk_can_see_post(post_id));
drop policy if exists sk_posts_read on public.sk_posts;
create policy sk_posts_read on public.sk_posts for select to authenticated using (public.sk_can_see_post(id));
drop policy if exists sk_posts_insert on public.sk_posts;
