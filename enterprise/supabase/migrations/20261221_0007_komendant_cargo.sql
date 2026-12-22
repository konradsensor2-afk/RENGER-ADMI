-- RENGER RC 4.1 – limit telefonów, posterunki, publikacja raportów klienta.
-- WYMÓG: jeden odrębny projekt Supabase na każdy obiekt/klienta. Nie łączyć
-- istniejących tabel operacyjnych wielu klientów w jednej bazie.
insert into public.sk_schema_version(version) values ('0006_komendant_cargo') on conflict do nothing;
update public.sk_settings set value=jsonb_set(value,'{max_android_phones}','25'::jsonb,true)
 where key='devices.policy';
-- Twardy limit nawet przy ręcznej zmianie policy. Wiersz blokady serializuje aktywacje.
create table if not exists public.sk_phone_limit_lock(id int primary key check(id=1), revision bigint not null default 0);
insert into public.sk_phone_limit_lock(id) values(1) on conflict do nothing;
alter table public.sk_phone_limit_lock enable row level security;
revoke all on public.sk_phone_limit_lock from public, anon, authenticated;
create or replace function public.sk_phone_limit_guard() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if new.platform='android' and new.status='active' then
   update public.sk_phone_limit_lock set revision=revision+1 where id=1;
   if (select count(*) from public.sk_devices where platform='android' and status='active' and id<>new.id)>=25 then
     raise exception 'Osiągnięto twardy limit 25 aktywnych telefonów';
   end if;
 end if;
 return new;
end $$;
revoke all on function public.sk_phone_limit_guard() from public,anon,authenticated;
drop trigger if exists sk_phone_limit_guard on public.sk_devices;
create trigger sk_phone_limit_guard before insert or update of status,platform on public.sk_devices
for each row execute function public.sk_phone_limit_guard();

create table if not exists public.sk_posts (
 id uuid primary key default gen_random_uuid(), name text not null unique check(char_length(btrim(name)) between 1 and 100),
 created_at timestamptz not null default now()
);
alter table public.sk_posts enable row level security;
alter table public.sk_devices add column if not exists post_id uuid references public.sk_posts(id);
drop policy if exists sk_posts_read on public.sk_posts;
create policy sk_posts_read on public.sk_posts for select to authenticated using(public.sk_is_supervisor());
drop policy if exists sk_posts_insert on public.sk_posts;
create policy sk_posts_insert on public.sk_posts for insert to authenticated with check(public.sk_is_supervisor());
grant select,insert on public.sk_posts to authenticated;
create or replace function public.sk_assign_device_post(p_device uuid,p_post uuid) returns void
language plpgsql security definer set search_path=public as $$
begin
 if not public.sk_is_supervisor() then raise exception 'Brak uprawnień'; end if;
 update public.sk_devices set post_id=p_post where id=p_device and platform='android';
 if not found then raise exception 'Brak telefonu'; end if;
 perform public.sk_audit('device.post','device',p_device::text,jsonb_build_object('post_id',p_post));
end $$;
revoke all on function public.sk_assign_device_post(uuid,uuid) from public,anon;
grant execute on function public.sk_assign_device_post(uuid,uuid) to authenticated;

-- Dostęp klienta tylko do zatwierdzonych, publikowanych ręcznie raportów.
-- Konto klienta musi być nowym kontem Auth bez roli pracownika (brak, nieaktywne).
create table if not exists public.sk_client_report_access (
 user_id uuid primary key references auth.users(id) on delete cascade, allowed boolean not null default true,
 created_at timestamptz not null default now()
);
create table if not exists public.sk_client_reports (
 id uuid primary key default gen_random_uuid(), title text not null check(char_length(title) between 1 and 180),
 body text not null check(char_length(body) between 1 and 20000), published_at timestamptz not null default now(),
 published_by uuid not null default auth.uid() references public.sk_profiles(id)
);
alter table public.sk_client_report_access enable row level security;
alter table public.sk_client_reports enable row level security;
revoke all on public.sk_client_report_access from public,anon,authenticated;
create or replace function public.sk_client_can_read() returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.sk_client_report_access a join public.sk_profiles p on p.id=a.user_id
 where a.user_id=auth.uid() and a.allowed and p.role='brak' and not p.is_active
 and (p.sessions_revoked_after is null or coalesce(public.sk_jwt_iat(),'epoch'::timestamptz)>p.sessions_revoked_after))
$$;
revoke all on function public.sk_client_can_read() from public,anon;
grant execute on function public.sk_client_can_read() to authenticated;
drop policy if exists sk_client_report_read on public.sk_client_reports;
create policy sk_client_report_read on public.sk_client_reports for select to authenticated
 using(public.sk_is_supervisor() or public.sk_client_can_read());
drop policy if exists sk_client_report_publish on public.sk_client_reports;
create policy sk_client_report_publish on public.sk_client_reports for insert to authenticated with check(public.sk_is_supervisor() and published_by=auth.uid());
grant select,insert on public.sk_client_reports to authenticated;
create or replace function public.sk_set_client_report_access(p_email text,p_allowed boolean) returns void
language plpgsql security definer set search_path=public as $$
declare v_user uuid;
begin
 perform public.sk_require_admin(true);
 select id into v_user from public.sk_profiles where email=lower(btrim(p_email)) and role='brak' and not is_active;
 if v_user is null then raise exception 'Klient musi mieć odrębne konto bez roli pracownika'; end if;
 insert into public.sk_client_report_access(user_id,allowed) values(v_user,p_allowed)
 on conflict(user_id) do update set allowed=excluded.allowed;
 perform public.sk_audit('reports.client_access','user',v_user::text,jsonb_build_object('allowed',p_allowed));
end $$;
revoke all on function public.sk_set_client_report_access(text,boolean) from public,anon;
grant execute on function public.sk_set_client_report_access(text,boolean) to authenticated;

-- Alert dla Komendanta po ręcznym zatwierdzeniu zgłoszenia ładunku.
create or replace function public.sk_cargo_notify() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if new.form_data->>'module'='cargo_check' then
  insert into public.sk_notifications(recipient_id,kind,title,body,data)
  select id,case when new.priority='wysoki' then 'alarm' else 'event' end,
    'Kontrola ładunku',new.description,jsonb_build_object('incident_id',new.id)
  from public.sk_profiles where is_active and role in ('komendant','super_admin');
 end if;
 return new;
end $$;
revoke all on function public.sk_cargo_notify() from public,anon,authenticated;
drop trigger if exists sk_cargo_notify on public.sk_incidents;
create trigger sk_cargo_notify after insert on public.sk_incidents for each row execute function public.sk_cargo_notify();

-- Retry upload only in a staff member's own directory. Clients have no file access.
do $$ begin
 if to_regclass('storage.objects') is null then return; end if;
 execute $p$drop policy if exists sk_files_select on storage.objects$p$;
 execute $p$create policy sk_files_select on storage.objects for select to authenticated
 using (bucket_id='sk-files' and public.sk_is_staff() and
 ((storage.foldername(name))[1]=auth.uid()::text or public.sk_current_role() in ('super_admin','komendant','ochrona')))$p$;
 execute $p$drop policy if exists sk_files_update on storage.objects$p$;
 execute $p$create policy sk_files_update on storage.objects for update to authenticated
 using(bucket_id='sk-files' and public.sk_is_staff() and (storage.foldername(name))[1]=auth.uid()::text)
 with check(bucket_id='sk-files' and public.sk_is_staff() and (storage.foldername(name))[1]=auth.uid()::text)$p$;
end $$;
