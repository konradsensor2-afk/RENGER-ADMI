update public.sk_settings set value='{"shared":false}' where key='system.auth';  -- dawny tryb kont (dane testowe dodawane wprost do Auth)
-- Testy migracji 0006 (RC 1.3): profil infrastruktury, magazyny, trasy zapisu, autoryzacja plików,
-- deduplikacja, migracje z weryfikacją SHA256, eksport/import bez sekretów, retencja. Dane fikcyjne.
\set ON_ERROR_STOP on
insert into auth.users(email) values ('adam@sk.test'),('ewa@sk.test'),('kom@sk.test'),('och@sk.test'),('pat@sk.test'),('pat2@sk.test');
update public.sk_profiles set is_active = true, role = case email
  when 'adam@sk.test' then 'super_admin' when 'ewa@sk.test' then 'super_admin' when 'kom@sk.test' then 'komendant'
  when 'och@sk.test' then 'ochrona' else 'patrol' end;
create temp table ids as select email, id from auth.users;
grant select on ids to authenticated, service_role;
create or replace function t.uid(p text) returns text language sql as $$ select id::text from ids where email = p $$;
grant execute on function t.uid(text) to authenticated, service_role, anon;
-- funkcja pomocnicza: sha256 z tekstu
create or replace function t.h(p text) returns text language sql as $$ select encode(digest(p,'sha256'),'hex') $$;
grant execute on function t.h(text) to authenticated, service_role;

select t.eq($$ select count(*)::text from public.sk_storage_targets $$, '2', '01 domyślne magazyny: Supabase sk-files i sk-backups');
select t.eq($$ select count(*)::text || '/' || count(*) filter (where kind='records')::text from public.sk_storage_routes $$, '11/6', '02 11 kategorii danych, 6 to rekordy bazy');
select t.eq($$ select mode from public.sk_infra_profile $$, 'supabase_cloud', '03 domyślny tryb: Supabase Cloud');
select t.eq($$ select vendor_telemetry::text from public.sk_infra_profile $$, 'false', '04 telemetria do CCTVG domyślnie wyłączona');

-- ---------- uprawnienia odczytu ----------
select t.login('och@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_storage_targets $$, '0', '05 ochrona nie widzi konfiguracji magazynów');
select t.fail($$ select public.sk_admin_infra_status() $$, '06 ochrona nie odczyta statusu serwera');
reset role;
select t.login('adam@sk.test','aal1'); set role authenticated;
select t.fail($$ select public.sk_admin_set_infra('{"mode":"supabase_self_hosted"}') $$, '07 Super Admin bez 2FA nie zmieni serwera');
reset role;
select t.login('adam@sk.test','aal2', 3600); set role authenticated;
select t.fail($$ select public.sk_admin_set_infra('{"api_url":"https://api.sk.test"}') $$, '08 zmiana serwera wymaga świeżego 2FA (≤10 min)');
reset role;

-- ---------- profil infrastruktury ----------
select t.login('adam@sk.test'); set role authenticated;
select t.ok($$ select public.sk_admin_set_infra('{"mode":"supabase_self_hosted","api_url":"https://renger.sknexilis.local","api_port":443,"https_mode":"internal_ca","public_api_key":"eyJhbGciOiJIUzI1NiJ9.anon.x"}') $$, '09 ustawienie serwera własnego SK Nexilis (HTTPS)');
select t.fail($$ select public.sk_admin_set_infra('{"api_url":"http://renger.sknexilis.local"}') $$, '10 adres bez HTTPS odrzucony');
select t.fail($$ select public.sk_admin_set_infra('{"service_role_key":"eyJ..."}') $$, '11 klucz serwisowy w profilu odrzucony');
select t.fail($$ select public.sk_admin_set_infra('{"public_api_key":"service_role-abc"}') $$, '12 klucz service_role zamiast publicznego odrzucony');
select t.fail($$ select public.sk_admin_set_infra('{"mode":"hybrid"}') $$, '13 tryb hybrydowy bez zewnętrznego magazynu odrzucony');

-- ---------- magazyny ----------
select t.fail($$ select public.sk_admin_upsert_storage_target('{"name":"S3 zły","kind":"s3","config":{"bucket":"b","region":"eu-central-1","secret_access_key":"abc"},"secret_ref":"S3_X"}') $$, '14 sekret w konfiguracji magazynu odrzucony');
select t.fail($$ select public.sk_admin_upsert_storage_target('{"name":"Azure zły","kind":"azure_blob","config":{"account":"sknexilis","container":"zdjecia","note":"DefaultEndpointsProtocol=https;AccountKey=abc"},"secret_ref":"AZ"}') $$, '15 connection string Azure w konfiguracji odrzucony');
select t.fail($$ select public.sk_admin_upsert_storage_target('{"name":"S3 bez klucza","kind":"s3","config":{"bucket":"b","region":"eu-central-1"}}') $$, '16 S3 bez nazwy sekretu odrzucony');
select t.fail($$ select public.sk_admin_upsert_storage_target('{"name":"R2 zły","kind":"r2","config":{"bucket":"b","account_id":"xyz"},"secret_ref":"R2_MAIN"}') $$, '17 R2 z błędnym identyfikatorem konta odrzucony');
select t.fail($$ select public.sk_admin_upsert_storage_target('{"name":"NAS http","kind":"smb_nas","config":{"agent_url":"http://10.0.0.5:8787","share":"\\\\nas\\renger"},"secret_ref":"NAS_AGENT"}') $$, '18 agent NAS bez HTTPS odrzucony');
select t.ok($$ select public.sk_admin_upsert_storage_target('{"name":"S3 Archiwum","kind":"s3","config":{"bucket":"sk-renger","region":"eu-central-1"},"secret_ref":"S3_ARCHIWUM"}') $$, '19 Amazon S3 dodany (tylko nazwa sekretu)');
select t.ok($$ select public.sk_admin_upsert_storage_target('{"name":"R2 Zdjęcia","kind":"r2","config":{"bucket":"renger-foto","account_id":"0123456789abcdef0123456789abcdef"},"secret_ref":"R2_FOTO"}') $$, '20 Cloudflare R2 dodany');
select t.ok($$ select public.sk_admin_upsert_storage_target('{"name":"Azure Dokumenty","kind":"azure_blob","config":{"account":"sknexilisdocs","container":"renger-pdf"},"secret_ref":"AZURE_DOCS"}') $$, '21 Azure Blob dodany');
select t.ok($$ select public.sk_admin_upsert_storage_target('{"name":"NAS Zakład","kind":"smb_nas","config":{"agent_url":"https://nas-agent.sknexilis.local:8787","share":"\\\\NAS01\\RENGER"},"secret_ref":"NAS_AGENT"}') $$, '22 NAS / SMB dodany (przez RENGER Storage Agent)');
select t.ok($$ select public.sk_admin_upsert_storage_target('{"name":"Serwer lokalny","kind":"local_server","config":{"agent_url":"https://renger-storage-agent:8787","base_path":"/srv/renger"},"secret_ref":"LOCAL_AGENT"}') $$, '23 lokalny magazyn na serwerze dodany');
select t.fail($$ select public.sk_admin_upsert_storage_target(jsonb_build_object('id',(select id from public.sk_storage_targets where name='S3 Archiwum'),'kind','r2')) $$, '24 zmiana rodzaju istniejącego magazynu zablokowana');
select t.ok($$ select public.sk_admin_set_infra('{"mode":"hybrid"}') $$, '25 tryb hybrydowy po dodaniu magazynu NAS');

-- ---------- trasy zapisu ----------
select t.fail($$ select public.sk_admin_set_route('awizacje', (select id from public.sk_storage_targets where name='NAS Zakład')) $$, '26 NAS nie zastępuje bazy – awizacje nie trafią na NAS');
select t.ok($$ select public.sk_admin_set_route('system_logs', null, 90, (select id from public.sk_storage_targets where name='NAS Zakład')) $$, '27 dzienniki: retencja 90 dni + archiwum na NAS');
select t.ok($$ select public.sk_admin_set_route('incident_photos', (select id from public.sk_storage_targets where name='NAS Zakład'), 365) $$, '28 zdjęcia incydentów → NAS (pusty magazyn, przełączenie od razu)');
select t.ok($$ select public.sk_admin_set_route('pdf_documents', (select id from public.sk_storage_targets where name='Azure Dokumenty')) $$, '29 dokumenty PDF → Azure Blob');
select t.ok($$ select public.sk_admin_set_route('anpr_photos', (select id from public.sk_storage_targets where name='R2 Zdjęcia'), 30) $$, '30 zdjęcia ANPR → R2, przechowywanie 30 dni');
select t.fail($$ select public.sk_admin_set_route('reports', (select id from public.sk_storage_targets where name='Azure Dokumenty'), 5000) $$, '31 okres przechowywania > 10 lat odrzucony');
select t.eq($$ select t.name from public.sk_storage_routes r join public.sk_storage_targets t on t.id=r.target_id where r.category='incident_photos' $$, 'NAS Zakład', '32 kategoria zdjęć incydentów wskazuje NAS');
reset role;

-- ---------- autoryzacja plików (storage-gateway) ----------
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.fail($$ select public.sk_storage_authorize('anpr_photos', t.uid('pat@sk.test') || '/anpr/a.jpg', 'put', false) $$, '33 zdjęcie pojazdu bez ręcznej zgody odrzucone');
select t.eq($$ select public.sk_storage_authorize('anpr_photos', t.uid('pat@sk.test') || '/anpr/a.jpg', 'put', true)->'target'->>'kind' $$, 'r2', '34 zdjęcie po zgodzie → magazyn R2');
select t.eq($$ select (public.sk_storage_authorize('incident_photos', t.uid('pat@sk.test') || '/inc/1.jpg', 'put')->'target') ? 'secret' $$, 'false', '35 odpowiedź autoryzacji nie zawiera sekretów');
select t.fail($$ select public.sk_storage_authorize('incident_photos', t.uid('pat2@sk.test') || '/inc/1.jpg', 'put') $$, '36 zapis w cudzym katalogu odrzucony');
select t.fail($$ select public.sk_storage_authorize('incident_photos', t.uid('pat@sk.test') || '/../x.jpg', 'put') $$, '37 ścieżka z ".." odrzucona');
select t.fail($$ select public.sk_storage_authorize('awizacje', t.uid('pat@sk.test') || '/x.json', 'put') $$, '38 kategoria rekordów nie przyjmuje plików');
select t.fail($$ select public.sk_storage_authorize('backups', t.uid('pat@sk.test') || '/b.gz', 'put') $$, '39 patrol nie zapisze kopii zapasowej');
select t.fail($$ select public.sk_storage_authorize('pdf_documents', t.uid('pat@sk.test') || '/d.pdf', 'put') $$, '40 patrol nie zapisze dokumentu PDF');
reset role;

set role service_role;
select t.eq($$ select public.sk_storage_register(jsonb_build_object('category','incident_photos','key',t.uid('pat@sk.test') || '/inc/1.jpg',
  'target_id',(select id from public.sk_storage_targets where name='NAS Zakład'),'sha256',t.h('zdj1'),'size_bytes',4,'mime_type','image/jpeg','user_id',t.uid('pat@sk.test')))->>'duplicate' $$, 'false', '41 zarejestrowanie pliku po zapisie');
select t.eq($$ select public.sk_storage_register(jsonb_build_object('category','incident_photos','key',t.uid('pat@sk.test') || '/inc/1.jpg',
  'target_id',(select id from public.sk_storage_targets where name='NAS Zakład'),'sha256',t.h('zdj1'),'size_bytes',4,'mime_type','image/jpeg','user_id',t.uid('pat@sk.test')))->>'duplicate' $$, 'true', '42 ponowienie z kolejki offline = duplikat (bez drugiej kopii)');
select t.ok($$ select public.sk_storage_register(jsonb_build_object('category','incident_photos','key',t.uid('pat@sk.test') || '/inc/2.jpg',
  'target_id',(select id from public.sk_storage_targets where name='NAS Zakład'),'sha256',t.h('zdj2'),'size_bytes',4,'mime_type','image/jpeg','user_id',t.uid('pat@sk.test'))) $$, '43 drugi plik zarejestrowany');
select t.eq($$ select (expires_at::date - created_at::date)::text from public.sk_objects where object_key like '%/inc/1.jpg' $$, '365', '44 termin usunięcia wg retencji kategorii (365 dni)');
reset role;

select t.login('och@sk.test','aal1'); set role authenticated;
select t.eq($$ select public.sk_storage_authorize('incident_photos', t.uid('pat@sk.test') || '/inc/1.jpg', 'get')->'existing'->>'sha256' $$, (select t.h('zdj1')), '45 ochrona odczyta zdjęcie incydentu (z sumą SHA256)');
select t.fail($$ select public.sk_storage_authorize('incident_photos', t.uid('pat@sk.test') || '/inc/1.jpg', 'put') $$, '46 ochrona nie nadpisze pliku innej osoby');
select t.fail($$ select public.sk_storage_authorize('incident_photos', t.uid('pat@sk.test') || '/inc/1.jpg', 'delete') $$, '47 ochrona nie usunie pliku');
reset role;
select t.login('pat2@sk.test','aal1'); set role authenticated;
select t.fail($$ select public.sk_storage_authorize('incident_photos', t.uid('pat@sk.test') || '/inc/1.jpg', 'get') $$, '48 patrol nie odczyta zdjęcia innego patrolu');
select t.fail($$ select public.sk_storage_register('{"category":"incident_photos","key":"x/y.jpg","target_id":"00000000-0000-0000-0000-000000000000","sha256":"00","size_bytes":1}') $$, '49 aplikacja nie zarejestruje pliku z pominięciem gateway');
select t.eq($$ select jsonb_typeof(public.sk_storage_authorize('incident_photos', t.uid('pat2@sk.test') || '/stare/zdj.jpg', 'get')->'existing') = 'null' $$, 'true', '49a plik sprzed RC 1.3 (bez indeksu) – odczyt z bieżącego magazynu kategorii');
reset role;
select set_config('request.jwt.claims', '{"role":"anon"}', false); set role anon;
select t.fail($$ select public.sk_storage_authorize('incident_photos', 'a/b.jpg', 'get') $$, '50 anon bez dostępu do plików');
reset role;

-- ---------- migracja danych z weryfikacją ----------
select t.login('adam@sk.test'); set role authenticated;
select t.fail($$ select public.sk_admin_set_route('incident_photos', (select id from public.sk_storage_targets where name='S3 Archiwum'), 365, null, false) $$, '51 zmiana magazynu z plikami bez migracji odrzucona');
select t.ok($$ select public.sk_admin_set_route('incident_photos', (select id from public.sk_storage_targets where name='S3 Archiwum'), 365, null, true) $$, '52 zaplanowana migracja NAS → S3');
select t.eq($$ select t.name from public.sk_storage_routes r join public.sk_storage_targets t on t.id=r.target_id where r.category='incident_photos' $$, 'NAS Zakład', '53 trasa przełączy się dopiero po weryfikacji');
select t.fail($$ select public.sk_admin_delete_storage_target((select id from public.sk_storage_targets where name='NAS Zakład'), 'NAS Zakład') $$, '54 nie można usunąć magazynu z plikami / w użyciu');
reset role;
set role service_role;
select t.eq($$ select jsonb_array_length(public.sk_storage_migration_batch((select id from public.sk_storage_migrations where category='incident_photos'))->'items')::text $$, '2', '55 partia migracji: 2 pliki');
select t.ok($$ select public.sk_storage_migration_item((select id from public.sk_storage_migrations where category='incident_photos'), t.uid('pat@sk.test') || '/inc/1.jpg', t.h('zdj1'), true) $$, '56 plik 1 skopiowany i zweryfikowany');
select t.ok($$ select public.sk_storage_migration_item((select id from public.sk_storage_migrations where category='incident_photos'), t.uid('pat@sk.test') || '/inc/2.jpg', t.h('USZKODZONY'), true) $$, '57 plik 2 z niezgodną sumą – zgłoszony błąd');
select t.eq($$ select public.sk_storage_migration_finish((select id from public.sk_storage_migrations where category='incident_photos'))->>'status' $$, 'failed', '58 migracja z błędem nie przełącza trasy');
select t.eq($$ select t.name from public.sk_storage_routes r join public.sk_storage_targets t on t.id=r.target_id where r.category='incident_photos' $$, 'NAS Zakład', '59 po błędzie dane nadal czytane ze starego magazynu');
select t.eq($$ select count(*)::text from public.sk_server_events where source='migration' and level='error' $$, '1', '60 błąd migracji w historii błędów');
reset role;
select t.login('adam@sk.test'); set role authenticated;
select t.ok($$ select public.sk_admin_set_route('incident_photos', (select id from public.sk_storage_targets where name='S3 Archiwum'), 365, null, true) $$, '61 ponowna migracja');
reset role;
set role service_role;
select t.ok($$ select public.sk_storage_migration_batch((select id from public.sk_storage_migrations where category='incident_photos' and status='planned')) $$, '62 start ponownej migracji');
select t.ok($$ select public.sk_storage_migration_item((select id from public.sk_storage_migrations where category='incident_photos' and status='running'), t.uid('pat@sk.test') || '/inc/2.jpg', t.h('zdj2'), true) $$, '63 plik 2 skopiowany poprawnie');
select t.eq($$ select public.sk_storage_migration_finish((select id from public.sk_storage_migrations where category='incident_photos' and status='running'))->>'status' $$, 'done', '64 migracja zakończona');
select t.eq($$ select t.name from public.sk_storage_routes r join public.sk_storage_targets t on t.id=r.target_id where r.category='incident_photos' $$, 'S3 Archiwum', '65 trasa przełączona na S3 po weryfikacji wszystkich plików');
select t.eq($$ select count(distinct target_id)::text from public.sk_objects where category='incident_photos' $$, '1', '66 wszystkie pliki w nowym magazynie');
reset role;

-- ---------- eksport / import ----------
select t.login('adam@sk.test'); set role authenticated;
select t.eq($$ select (public.sk_admin_export_infra()::text ~* '(secret_access_key|account_key|password)')::text $$, 'false', '67 eksport konfiguracji bez sekretów');
select t.eq($$ select jsonb_array_length(public.sk_admin_export_infra()->'targets')::text $$, '7', '68 eksport zawiera wszystkie magazyny');
select t.fail($$ select public.sk_admin_import_infra(public.sk_admin_export_infra() || '{"x":{"password":"tajne"}}', 'IMPORTUJ') $$, '69 import pliku z hasłem odrzucony');
select t.fail($$ select public.sk_admin_import_infra(public.sk_admin_export_infra(), 'tak') $$, '70 import wymaga wpisania IMPORTUJ');
select t.eq($$ select public.sk_admin_import_infra(public.sk_admin_export_infra(), 'IMPORTUJ')->>'targets' $$, '7', '71 import własnego eksportu przechodzi (idempotentny)');
select t.fail($$ select public.sk_admin_delete_storage_target((select id from public.sk_storage_targets where name='Azure Dokumenty'), 'Azure') $$, '72 usunięcie wymaga przepisania pełnej nazwy');
select t.ok($$ select public.sk_admin_set_route('pdf_documents', (select id from public.sk_storage_targets where name='Supabase Storage (sk-files)')) $$, '73 PDF z powrotem do Supabase');
select t.ok($$ select public.sk_admin_delete_storage_target((select id from public.sk_storage_targets where name='Azure Dokumenty'), 'Azure Dokumenty') $$, '74 nieużywany magazyn usunięty');
select t.ok($$ select public.sk_admin_set_backup_schedule('{"enabled":true,"frequency":"daily","at_hour":2,"keep_last":30}') $$, '75 harmonogram kopii zapasowych');
reset role;

-- ---------- stan magazynów, retencja ----------
set role service_role;
select t.ok($$ select public.sk_storage_report_health(jsonb_build_object('target_id',(select id from public.sk_storage_targets where name='NAS Zakład'),
  'online',true,'latency_ms',12,'free_bytes',50,'total_bytes',1000,'test',jsonb_build_object('write',true,'read',true,'delete',true))) $$, '76 raport stanu magazynu');
select t.eq($$ select count(*)::text from public.sk_server_events where level='warning' and message like 'Mniej niż 10%%' $$, '1', '77 ostrzeżenie o kończącym się miejscu');
select t.ok($$ select public.sk_storage_report_health(jsonb_build_object('target_id',(select id from public.sk_storage_targets where name='R2 Zdjęcia'),'online',false,'error','Timeout')) $$, '78 magazyn offline zapisany');
update public.sk_objects set expires_at = now() - interval '1 day' where object_key like '%/inc/2.jpg';
select t.eq($$ select jsonb_array_length(public.sk_storage_expired())::text $$, '1', '79 plik po terminie retencji do usunięcia');
select t.ok($$ select public.sk_storage_mark_deleted('incident_photos', t.uid('pat@sk.test') || '/inc/2.jpg') $$, '80 oznaczenie usunięcia po skasowaniu w magazynie');
select t.eq($$ select jsonb_array_length(public.sk_storage_expired())::text $$, '0', '81 lista do usunięcia pusta');
insert into public.sk_server_events(at, level, source, message) values (now() - interval '200 days', 'info', 'test', 'stary wpis');
select t.eq($$ select public.sk_purge_system_logs()::text $$, '1', '82 dzienniki starsze niż 90 dni usunięte');
select t.eq($$ select public.sk_backup_due((current_date + time '02:30') at time zone 'Europe/Warsaw')::text $$, 'true', '83 kopia należna o 2:00 (pierwsza)');
reset role;

select t.login('kom@sk.test'); set role authenticated;
select t.fail($$ select public.sk_admin_set_route('reports', (select id from public.sk_storage_targets where name='S3 Archiwum')) $$, '84 Komendant nie zmieni miejsca zapisu');
select t.fail($$ select public.sk_storage_register('{}') $$, '85 Komendant nie wywoła funkcji serwera');
reset role;
select t.eq($$ select (count(*) >= 10)::text from public.sk_audit_log where action like 'sk_storage_%' or action like 'sk_infra_profile%' or action like 'infra.%' $$, 'true', '86 zmiany infrastruktury w dzienniku audytu');
select t.fail($$ update public.sk_audit_log set action = 'x' $$, '87 dziennik audytu nadal tylko do dopisywania');

\echo
\echo ===== WYNIKI =====
select lpad(id::text,2) as nr, case when ok then 'OK  ' else 'BŁĄD' end as wynik, name as test, coalesce(info,'') as info from t.results order by id;
select count(*) filter (where ok) as zaliczone, count(*) filter (where not ok) as niezaliczone, count(*) as razem from t.results;
