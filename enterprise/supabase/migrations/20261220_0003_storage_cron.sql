-- =====================================================================
-- SK NEXILIS · RENGER · Migracja 0003: prywatne pliki (Storage) i zadania okresowe
-- Wykonuje się tylko tam, gdzie istnieją schematy Supabase (storage, cron).
-- =====================================================================
insert into public.sk_schema_version(version) values ('0003_storage_cron') on conflict do nothing;

do $$ begin
  if to_regclass('storage.buckets') is null then
    raise notice 'Brak schematu storage – pomijam (środowisko testowe)';
    return;
  end if;

  -- Prywatne kosze: pliki operacyjne (zdjęcia, PDF procedur) i kopie zapasowe
  insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
  values ('sk-files', 'sk-files', false, 20971520, array['image/jpeg','image/png','image/webp','application/pdf']),
         ('sk-backups', 'sk-backups', false, null, array['application/json','application/gzip'])
  on conflict (id) do nothing;

  -- Ścieżka pliku: <user_id>/<moduł>/<plik> – pracownik zapisuje tylko we własnym katalogu
  execute $p$drop policy if exists sk_files_insert on storage.objects$p$;
  execute $p$create policy sk_files_insert on storage.objects for insert to authenticated
    with check (bucket_id = 'sk-files' and public.sk_is_staff()
                and (storage.foldername(name))[1] = auth.uid()::text)$p$;
  execute $p$drop policy if exists sk_files_select on storage.objects$p$;
  execute $p$create policy sk_files_select on storage.objects for select to authenticated
    using (bucket_id = 'sk-files' and ((storage.foldername(name))[1] = auth.uid()::text
           or public.sk_current_role() in ('super_admin','komendant','ochrona')))$p$;
  execute $p$drop policy if exists sk_files_delete on storage.objects$p$;
  execute $p$create policy sk_files_delete on storage.objects for delete to authenticated
    using (bucket_id = 'sk-files' and public.sk_admin_ok())$p$;
  -- Kopie zapasowe: odczyt tylko Super Admin z 2FA; zapis wyłącznie funkcja serwera (klucz serwisowy)
  execute $p$drop policy if exists sk_backups_select on storage.objects$p$;
  execute $p$create policy sk_backups_select on storage.objects for select to authenticated
    using (bucket_id = 'sk-backups' and public.sk_admin_ok())$p$;
end $$;

do $$ begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise notice 'pg_cron nieaktywny – włącz w Database → Extensions i uruchom ponownie tę migrację';
    return;
  end if;
  perform cron.unschedule(jobid) from cron.job where jobname = 'renger-command-jobs';
  perform cron.schedule('renger-command-jobs', '*/5 * * * *', 'select public.sk_run_command_jobs()');
  perform cron.unschedule(jobid) from cron.job where jobname = 'renger-expire-awizacje';
  perform cron.schedule('renger-expire-awizacje', '7 * * * *',
    $c$update public.sk_awizacje set status = 'wygasla' where status = 'oczekujaca' and valid_to < now()$c$);
end $$;
