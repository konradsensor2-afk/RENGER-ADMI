-- =====================================================================
-- SK NEXILIS · RENGER · Migracja 0005: zakończenie służby z telefonu, ostatnia synchronizacja,
-- dystrybucja APK (prywatny kosz, link czasowy + kod QR w Administrator Studio).
-- =====================================================================
insert into public.sk_schema_version(version) values ('0005_telefony_apk') on conflict do nothing;

create or replace function public.sk_end_duty(p_duty uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.sk_duties set ended_at = coalesce(ended_at, now())
   where id = p_duty and (user_id = auth.uid() or public.sk_is_supervisor());
  if not found then raise exception 'Nie ma takiej służby lub nie należy do Ciebie' using errcode = '42501'; end if;
end $$;

-- Heartbeat zapisuje też czas ostatniej synchronizacji (wywoływany po opróżnieniu kolejki)
create or replace function public.sk_device_heartbeat(p_device_key text) returns text
language plpgsql security definer set search_path = public as $$
declare v_status text;
begin
  update public.sk_devices set last_seen_at = now(), last_sync_at = now()
   where device_key_hash = encode(digest(coalesce(p_device_key,''), 'sha256'), 'hex')
     and (assigned_user_id = auth.uid() or public.sk_is_supervisor())
  returning status into v_status;
  return coalesce(v_status, 'unknown');
end $$;

do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke execute on function public.sk_end_duty(uuid) from public, anon;
    grant execute on function public.sk_end_duty(uuid) to authenticated;
    revoke execute on function public.sk_device_heartbeat(text) from public, anon;
    grant execute on function public.sk_device_heartbeat(text) to authenticated;
  end if;
  if to_regclass('storage.buckets') is not null then
    update storage.buckets set file_size_limit = 157286400,
      allowed_mime_types = array['image/jpeg','image/png','image/webp','application/pdf','application/vnd.android.package-archive']
     where id = 'sk-files';
  end if;
end $$;
