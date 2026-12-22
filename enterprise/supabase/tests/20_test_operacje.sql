update public.sk_settings set value='{"shared":false}' where key='system.auth';  -- dawny tryb kont (dane testowe dodawane wprost do Auth)
-- Testy migracji 0002 (baza operacyjna). Dane fikcyjne.
\set ON_ERROR_STOP on
-- Konta testowe (właściciel bazy ustawia role bezpośrednio – tylko w teście)
insert into auth.users(email) values ('adam@sk.test'),('kom@sk.test'),('och@sk.test'),('pat@sk.test'),('pat2@sk.test'),('obcy@sk.test');
update public.sk_profiles set is_active = true, role = case email
  when 'adam@sk.test' then 'super_admin' when 'kom@sk.test' then 'komendant' when 'och@sk.test' then 'ochrona'
  when 'pat@sk.test' then 'patrol' when 'pat2@sk.test' then 'patrol' else 'brak' end
 where email <> 'obcy@sk.test';
create or replace function t.uid(p text) returns uuid language sql security definer as $$ select id from auth.users where email = p $$;
grant execute on function t.uid(text) to authenticated;

-- ===== Słowniki i trasy (Super Admin z 2FA) =====
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.fail($$ insert into public.sk_checkpoints(tag_uid,name) values ('TAG-X','X') $$, '01 patrol nie tworzy punktów NFC');
reset role;
select t.login('adam@sk.test','aal2',30); set role authenticated;
select t.ok($$ insert into public.sk_checkpoints(tag_uid,name) values ('TAG-A','Brama główna'),('TAG-B','Magazyn'),('TAG-C','Parking') $$, '02 Super Admin tworzy punkty NFC');
select t.ok($$ insert into public.sk_routes(name) values ('Obchód nocny') $$, '03 trasa');
select t.ok($$ insert into public.sk_route_points select r.id, c.id, row_number() over (order by c.tag_uid) from public.sk_routes r, public.sk_checkpoints c $$, '04 punkty trasy');
select t.ok($$ insert into public.sk_command_templates(title, priority, default_due_hours) values ('Sprawdź oświetlenie parkingu','normalny',2) $$, '05 szablon polecenia (kreator)');
reset role;
select t.login('kom@sk.test','aal2',30); set role authenticated;
select t.fail($$ insert into public.sk_event_categories(module,name) values ('incydent','Test') $$, '06 Komendant nie zmienia kreatora');
reset role;

-- ===== Patrol NFC, offline, pominięte punkty =====
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_patrols(id, client_uuid, route_id, user_id) values ('11111111-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001',(select id from public.sk_routes limit 1), auth.uid()) $$, '07 rozpoczęcie patrolu');
select t.ok($$ insert into public.sk_patrols(client_uuid, route_id, user_id) values ('aaaaaaaa-0000-0000-0000-000000000001',(select id from public.sk_routes limit 1), auth.uid()) on conflict (client_uuid) do nothing $$, '08 ponowna synchronizacja tego samego patrolu');
select t.eq($$ select count(*)::text from public.sk_patrols $$, '1', '09 brak duplikatu po synchronizacji offline');
select t.ok($$ insert into public.sk_scans(client_uuid, patrol_id, tag_uid, scanned_at, user_id, offline) values
   ('bbbbbbbb-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001',' tag-a ', now(), auth.uid(), true),
   ('bbbbbbbb-0000-0000-0000-000000000002','11111111-0000-0000-0000-000000000001','TAG-B', now(), auth.uid(), false) $$, '10 odczyty NFC (w tym offline)');
select t.eq($$ select count(checkpoint_id)::text from public.sk_scans $$, '2', '11 UID tagu dopasowany do punktu');
reset role;
select t.login('pat2@sk.test','aal1'); set role authenticated;
select t.fail($$ insert into public.sk_scans(patrol_id, tag_uid, scanned_at, user_id) values ('11111111-0000-0000-0000-000000000001','TAG-C', now(), auth.uid()) $$, '12 nie można dopisać odczytu do cudzego patrolu');
select t.eq($$ select count(*)::text from public.sk_patrols $$, '0', '13 pracownik nie widzi cudzych patroli');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.eq($$ select jsonb_array_length(public.sk_finish_patrol('11111111-0000-0000-0000-000000000001'))::text $$, '1', '14 zakończenie patrolu – 1 pominięty punkt');
select t.eq($$ select status || ':' || (missed_points->0->>'name') from public.sk_patrols $$, 'niepelny:Parking', '15 status niepełny, pominięty Parking');
reset role;
select t.login('kom@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_patrols $$, '1', '16 Komendant widzi patrole');
select t.eq($$ select count(*)::text from public.sk_notifications where title = 'Pominięte punkty patrolu' $$, '1', '17 Komendant dostaje alert o pominiętych punktach');
reset role;

-- ===== Awizacje i kontrola tablic =====
select t.login('och@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_awizacje(client_uuid, kind, company, plates, valid_from, valid_to) values ('cccccccc-0000-0000-0000-000000000001','dostawa','Firma Testowa',array['ab 123cd','rsw-1234'], now() - interval '1 hour', now() + interval '8 hours') $$, '18 ochrona dodaje awizację ręcznie');
select t.eq($$ select array_to_string(plates, ',') from public.sk_awizacje $$, 'AB123CD,RSW1234', '19 tablice znormalizowane');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.fail($$ insert into public.sk_awizacje(kind, plates) values ('pojazd', array['XX1']) $$, '20 patrol nie tworzy awizacji');
select t.eq($$ select count(*)::text from public.sk_check_plate('Ab-123 CD') $$, '1', '21 ANPR: tablica awizowana rozpoznana');
select t.eq($$ select count(*)::text from public.sk_check_plate('KR 99999') $$, '0', '22 ANPR: tablica nieawizowana');
select t.fail($$ insert into public.sk_vehicle_movements(plate, plate_ocr, direction, photo_path, user_id) values ('KR99999','KR99998','kontrola','zdj/1.jpg', auth.uid()) $$, '23 zdjęcie bez ręcznej zgody odrzucone');
select t.ok($$ insert into public.sk_vehicle_movements(client_uuid, plate, plate_ocr, direction, photo_consent, photo_path, user_id) values ('dddddddd-0000-0000-0000-000000000001','KR99999','KR99998','kontrola', true, 'zdj/1.jpg', auth.uid()) $$, '24 zdjęcie po ręcznej zgodzie przyjęte');
select t.eq($$ select is_announced::text || '/' || corrected::text from public.sk_vehicle_movements $$, 'false/true', '25 pojazd nieawizowany, korekta ręczna odnotowana');
reset role;
select t.login('och@sk.test','aal1'); set role authenticated;
select t.fail($$ insert into public.sk_vehicle_movements(plate, direction, user_id) values ('AB123CD','wjazd', auth.uid()) $$, '26 wjazd wymaga decyzji ochrony');
select t.ok($$ insert into public.sk_vehicle_movements(plate, direction, decision, user_id) values ('ab 123cd','wjazd','wpuszczono', auth.uid()) $$, '27 wjazd pojazdu awizowanego');
select t.eq($$ select status from public.sk_awizacje $$, 'na_terenie', '28 awizacja: pojazd na terenie');
select t.eq($$ select count(*)::text from public.sk_vehicles_on_site where plate = 'AB123CD' $$, '1', '29 lista pojazdów na terenie');
select t.ok($$ insert into public.sk_vehicle_movements(plate, direction, decision, user_id) values ('AB123CD','wyjazd','wypuszczono', auth.uid()) $$, '30 wyjazd');
select t.eq($$ select status from public.sk_awizacje $$, 'zakonczona', '31 awizacja zakończona po wyjeździe');
select t.eq($$ select count(*)::text from public.sk_vehicles_on_site where plate = 'AB123CD' $$, '0', '31a po wyjeździe pojazd znika z listy na terenie');
reset role;

-- ===== Alarmy pożarowe =====
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_fire_alarms(client_uuid, location, detector_zone, alarm_type, description, reported_by) values ('eeeeeeee-0000-0000-0000-000000000001','Hala A','Strefa 3 / czujka 12','alarm_wstepny','Zadziałanie czujki', auth.uid()) $$, '32 patrol zgłasza alarm pożarowy');
select t.eq($$ with u as (update public.sk_fire_alarms set status='w_trakcie' returning 1) select count(*)::text from u $$, '0', '33 patrol nie zmienia statusu alarmu');
reset role;
select t.login('kom@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_notifications where title = 'ALARM POŻAROWY' $$, '1', '34 Komendant dostaje powiadomienie o alarmie');
reset role;
select t.login('och@sk.test','aal1'); set role authenticated;
select t.fail($$ update public.sk_fire_alarms set status='zakonczony' $$, '35 zakończenie alarmu wymaga daty zakończenia');
select t.ok($$ update public.sk_fire_alarms set status='zakonczony', closed_at=now(), closed_by=auth.uid(), actions_taken='Sprawdzono strefę, fałszywy alarm', services_notified=false $$, '36 ochrona zamyka alarm z opisem działań');
select t.eq($$ select row_version::text from public.sk_fire_alarms $$, '2', '37 wersja wiersza rośnie (konflikty)');
reset role;

-- ===== Polecenia =====
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.fail($$ insert into public.sk_commands(title, recipient_role, created_by) values ('x','patrol', auth.uid()) $$, '38 patrol nie wydaje poleceń');
reset role;
select t.login('kom@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_commands(id, title, priority, due_at, recipient_role, created_by) values ('22222222-0000-0000-0000-000000000001','Kontrola ogrodzenia od strony torów','wysoki', now() + interval '1 hour','patrol', auth.uid()) $$, '39 Komendant wydaje polecenie dla patrolu');
reset role;
select t.login('och@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_commands $$, '0', '40 ochrona nie widzi polecenia dla patrolu');
select t.fail($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000001','odebrane') $$, '41 nie-odbiorca nie zmienia statusu');
reset role;
select t.login('pat2@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_notifications where kind='polecenie' $$, '1', '42 odbiorca dostaje powiadomienie o poleceniu');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.ok($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000001','odebrane') $$, '43 potwierdzenie odbioru');
select t.ok($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000001','przyjete') $$, '44 przyjęcie');
select t.fail($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000001','odebrane') $$, '45 nie można cofnąć statusu');
select t.fail($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000001','w_realizacji', null, 1) $$, '46 konflikt wersji wykryty');
select t.ok($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000001','wykonane','Ogrodzenie całe') $$, '47 potwierdzenie wykonania');
reset role;
select t.login('kom@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_command_events where command_id='22222222-0000-0000-0000-000000000001' $$, '4', '48 historia statusów polecenia');
select t.eq($$ select count(*)::text from public.sk_notifications where title = 'Polecenie: wykonane' $$, '1', '49 zlecający wie o wykonaniu');
select t.ok($$ insert into public.sk_commands(id, title, due_at, recipient_id, created_by) values ('22222222-0000-0000-0000-000000000002','Raport zmiany', now() - interval '1 minute', t.uid('och@sk.test'), auth.uid()) $$, '50 polecenie z minionym terminem');
reset role;
select t.login('adam@sk.test','aal2',30); set role authenticated;
select t.ok($$ insert into public.sk_command_recurring(template_id, recipient_role, every, next_run_at, created_by) values ((select id from public.sk_command_templates limit 1),'ochrona', interval '1 day', now() - interval '1 minute', auth.uid()) $$, '51 polecenie cykliczne');
reset role;
select t.eq($$ select public.sk_run_command_jobs()::text $$, '{"created": 1, "overdue": 1}', '52 zadanie okresowe: przeterminowanie + polecenie cykliczne');
select t.eq($$ select status from public.sk_commands where id='22222222-0000-0000-0000-000000000002' $$, 'przeterminowane', '53 status przeterminowane');
select t.eq($$ select (next_run_at > now())::text from public.sk_command_recurring $$, 'true', '54 następne uruchomienie przesunięte');

-- ===== Procedury =====
select t.login('kom@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_procedures(id, title, category, created_by) values ('33333333-0000-0000-0000-000000000001','Postępowanie przy alarmie pożarowym','pożar', auth.uid()) $$, '55 Komendant tworzy projekt procedury');
select t.ok($$ insert into public.sk_procedure_versions(id, procedure_id, version, body, created_by) values ('44444444-0000-0000-0000-000000000001','33333333-0000-0000-0000-000000000001',1,'1. Sprawdź strefę. 2. Powiadom Komendanta.', auth.uid()) $$, '56 wersja 1 procedury');
select t.fail($$ select public.sk_publish_procedure('44444444-0000-0000-0000-000000000001') $$, '57 Komendant nie publikuje procedury');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_procedure_versions $$, '0', '58 projekt niewidoczny dla pracowników');
reset role;
select t.login('adam@sk.test','aal2',30); set role authenticated;
select t.ok($$ select public.sk_publish_procedure('44444444-0000-0000-0000-000000000001') $$, '59 Super Admin zatwierdza i publikuje');
select t.fail($$ update public.sk_procedure_versions set body='zmiana' $$, '60 opublikowanej wersji nie można zmienić');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_procedure_versions $$, '1', '61 pracownik widzi opublikowaną procedurę');
select t.ok($$ insert into public.sk_procedure_acks(version_id, user_id) values ('44444444-0000-0000-0000-000000000001', auth.uid()) $$, '62 potwierdzenie zapoznania');
select t.fail($$ insert into public.sk_procedure_acks(version_id, user_id) values ('44444444-0000-0000-0000-000000000001', auth.uid()) $$, '63 podwójne potwierdzenie odrzucone');
reset role;

-- ===== SOS, książka służby, klucze, wiadomości, zgłoszenia =====
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_sos(user_id, note) values (auth.uid(), 'Potrzebna pomoc – brama 2') $$, '64 SOS z telefonu');
select t.eq($$ with u as (update public.sk_sos set acknowledged_at=now() returning 1) select count(*)::text from u $$, '0', '65 patrol nie potwierdza SOS');
select t.ok($$ insert into public.sk_incidents(category_id, description, user_id, patrol_id) values ((select id from public.sk_event_categories where name='Usterka' and module='incydent'),'Brak oświetlenia', auth.uid(),'11111111-0000-0000-0000-000000000001') $$, '66 zgłoszenie incydentu z kategorią z kreatora');
select t.ok($$ insert into public.sk_messages(sender_id, body) values (auth.uid(), 'Patrol zakończony') $$, '67 wiadomość na kanał ochrony');
reset role;
select t.login('och@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_notifications where kind='sos' $$, '1', '68 ochrona dostaje SOS');
select t.ok($$ update public.sk_sos set acknowledged_by=auth.uid(), acknowledged_at=now() $$, '69 ochrona potwierdza SOS');
select t.eq($$ select count(*)::text from public.sk_messages $$, '1', '70 ochrona widzi wiadomość');
select t.ok($$ insert into public.sk_duty_book(entry_type, body, user_id) values ('przekazanie_zmiany','Zmiana przekazana bez uwag', auth.uid()) $$, '71 wpis do książki służby');
reset role;
select t.login('adam@sk.test','aal2',30); set role authenticated;
select t.ok($$ insert into public.sk_keys(code,name) values ('K-01','Rozdzielnia') $$, '72 klucz w ewidencji');
reset role;
select t.login('och@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_key_loans(key_id, person, issued_by) values ((select id from public.sk_keys), 'Elektryk – firma zewnętrzna', auth.uid()) $$, '73 wydanie klucza');
select t.fail($$ insert into public.sk_key_loans(key_id, person, issued_by) values ((select id from public.sk_keys), 'Druga osoba', auth.uid()) $$, '74 klucz już wydany – drugie wydanie odrzucone');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_duty_book $$, '0', '75 patrol nie czyta książki ochrony');
select t.eq($$ select count(*)::text from public.sk_key_loans $$, '0', '76 patrol nie widzi ewidencji kluczy');
reset role;
select t.login('obcy@sk.test','aal1'); set role authenticated;
select t.fail($$ insert into public.sk_messages(sender_id, body) values (auth.uid(), 'x') $$, '77 konto bez roli nie pisze');
select t.eq($$ select count(*)::text from public.sk_awizacje $$, '0', '78 konto bez roli nie widzi awizacji');
reset role;

select set_config('request.jwt.claims', '{"role":"anon"}', false); set role anon;
select t.fail($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000001','anulowane') $$, '78a anon nie anuluje polecenia');
select t.fail($$ select public.sk_finish_patrol('11111111-0000-0000-0000-000000000001') $$, '78b anon nie zamyka patrolu');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.fail($$ select public.sk_run_command_jobs() $$, '78c zadania okresowe tylko po stronie serwera');
select t.fail($$ select public.sk_command_set_status('22222222-0000-0000-0000-000000000002','anulowane') $$, '78d odbiorca nie anuluje cudzego polecenia');
reset role;

-- ===== Służba z telefonu =====
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.ok($$ insert into public.sk_duties(id, client_uuid, user_id) values ('55555555-0000-0000-0000-000000000001','ffffffff-0000-0000-0000-000000000001', auth.uid()) $$, '78e rozpoczęcie służby');
select t.ok($$ select public.sk_end_duty('55555555-0000-0000-0000-000000000001') $$, '78f zakończenie służby z telefonu');
select t.eq($$ select (ended_at is not null)::text from public.sk_duties $$, 'true', '78g czas zakończenia zapisany');
reset role;
select t.login('pat2@sk.test','aal1'); set role authenticated;
select t.fail($$ select public.sk_end_duty('55555555-0000-0000-0000-000000000001') $$, '78h nie można zakończyć cudzej służby');
reset role;

-- ===== Kopie konfiguracji i diagnostyka =====
select t.login('kom@sk.test','aal2',30); set role authenticated;
select t.fail($$ select public.sk_admin_diagnostics() $$, '79 Komendant bez diagnostyki systemu');
reset role;
select t.login('adam@sk.test','aal2',30); set role authenticated;
select t.eq($$ select jsonb_array_length(public.sk_admin_diagnostics()->'schema')::text $$, '12', '80 diagnostyka: wersja schematu');
select t.eq($$ select (public.sk_admin_diagnostics()->>'overdue_commands') $$, '1', '81 diagnostyka: przeterminowane polecenia');
create temp table snap as select public.sk_admin_config_snapshot() as s;
reset role;
grant select on snap to authenticated;
select t.login('adam@sk.test','aal2',30); set role authenticated;
select t.fail($$ select public.sk_admin_restore_config((select s from snap), 'tak') $$, '83 przywrócenie wymaga wpisania PRZYWRÓĆ');
select t.ok($$ update public.sk_event_categories set name = 'ZMIENIONA' where name = 'Inne' $$, '84 zmiana w kreatorze');
select t.ok($$ select public.sk_admin_restore_config((select s from snap), 'PRZYWRÓĆ') $$, '85 przywrócenie konfiguracji z kopii');
select t.eq($$ select count(*)::text from public.sk_event_categories where name = 'Inne' $$, '1', '86 kategoria przywrócona');
reset role;
select t.login('adam@sk.test','aal2',1800); set role authenticated;
select t.fail($$ select public.sk_admin_restore_config((select s from snap), 'PRZYWRÓĆ') $$, '87 przywrócenie wymaga świeżego 2FA');
reset role;

\echo
\echo ===== WYNIKI =====
select lpad(id::text,2) as nr, case when ok then 'OK  ' else 'BŁĄD' end as wynik, name as test, coalesce(info,'') as info from t.results order by id;
select count(*) filter (where ok) as zaliczone, count(*) filter (where not ok) as niezaliczone, count(*) as razem from t.results;
