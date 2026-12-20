-- Testy automatyczne migracji 0001 (Auth / role / RLS / Administrator Studio).
-- Uruchamianie: enterprise/supabase/tests/run_tests.sh
-- Dane fikcyjne. Domena testowa: sknexilis.test
\set ON_ERROR_STOP on
create schema if not exists t;
create table if not exists t.results(id serial, name text, ok boolean, info text);
grant usage on schema t to authenticated, anon;
grant insert, select on t.results to authenticated, anon;
grant usage on sequence t.results_id_seq to authenticated, anon;

create or replace function t.login(p_email text, p_aal text default 'aal2', p_mfa_age int default 30, p_iat_age int default 5)
returns void language plpgsql as $$
declare v_id uuid; v_now bigint := extract(epoch from now())::bigint;
begin
  select id into v_id from auth.users where email = p_email;
  perform set_config('request.jwt.claims', jsonb_build_object(
    'sub', v_id, 'role', 'authenticated', 'aal', p_aal, 'iat', v_now - p_iat_age,
    'amr', case when p_aal = 'aal2'
                then jsonb_build_array(jsonb_build_object('method','password','timestamp', v_now - 3600),
                                       jsonb_build_object('method','totp','timestamp', v_now - p_mfa_age))
                else jsonb_build_array(jsonb_build_object('method','password','timestamp', v_now - 60)) end
  )::text, false);
end $$;

create or replace function t.ok(p_sql text, p_name text) returns void language plpgsql as $$
begin
  execute p_sql;
  insert into t.results(name, ok, info) values (p_name, true, null);
exception when others then
  insert into t.results(name, ok, info) values (p_name, false, 'NIEOCZEKIWANY BŁĄD: ' || sqlerrm);
end $$;

create or replace function t.fail(p_sql text, p_name text) returns void language plpgsql as $$
begin
  execute p_sql;
  insert into t.results(name, ok, info) values (p_name, false, 'operacja przeszła, a powinna zostać zablokowana');
exception when others then
  insert into t.results(name, ok, info) values (p_name, true, 'zablokowano: ' || sqlerrm);
end $$;

create or replace function t.eq(p_sql text, p_expected text, p_name text) returns void language plpgsql as $$
declare v text;
begin
  execute p_sql into v;
  insert into t.results(name, ok, info) values (p_name, v is not distinct from p_expected, 'wynik=' || coalesce(v,'NULL') || ' oczekiwano=' || coalesce(p_expected,'NULL'));
exception when others then
  insert into t.results(name, ok, info) values (p_name, false, 'BŁĄD: ' || sqlerrm);
end $$;
grant execute on all functions in schema t to authenticated, anon;

-- ===== Przygotowanie: konto Adama i bootstrap pierwszego Super Admina (właściciel projektu) =====
insert into auth.users(email) values ('adam.test@sknexilis.test');
select t.eq($$ select role || '/' || is_active from public.sk_profiles where email='adam.test@sknexilis.test' $$, 'brak/false', '01 konto bez zaproszenia jest zablokowane i bez roli');
select public.sk_bootstrap_first_super_admin('adam.test@sknexilis.test');
select t.eq($$ select role from public.sk_profiles where email='adam.test@sknexilis.test' $$, 'super_admin', '02 bootstrap tworzy pierwszego Super Admina');
select t.fail($$ select public.sk_bootstrap_first_super_admin('adam.test@sknexilis.test') $$, '03 drugi bootstrap jest zablokowany');

-- ===== Adam bez 2FA =====
select t.login('adam.test@sknexilis.test', 'aal1');
set role authenticated;
select t.fail($$ select public.sk_admin_create_invitation('drugi.admin@sknexilis.test','super_admin') $$, '04 zaproszenie bez 2FA zablokowane');
select t.fail($$ select public.sk_bootstrap_first_super_admin('x@sknexilis.test') $$, '05 bootstrap niedostępny przez API');
select t.eq($$ select count(*)::text from public.sk_audit_log $$, '0', '06 audyt niewidoczny bez 2FA');
reset role;

-- ===== Adam z 2FA =====
select t.login('adam.test@sknexilis.test', 'aal2', 30);
set role authenticated;
select t.fail($$ select public.sk_admin_create_invitation('drugi.admin@gmail.com','super_admin') $$, '07 zaproszenie na niezweryfikowaną domenę zablokowane');
select t.ok($$ insert into public.sk_verified_domains(domain, note) values ('sknexilis.test','test') $$, '08 Super Admin z 2FA dodaje zweryfikowaną domenę');
select t.ok($$ select public.sk_admin_create_invitation('drugi.admin@sknexilis.test','super_admin','Drugi Administrator') $$, '09 zaproszenie drugiego Super Admina');
select t.ok($$ select public.sk_admin_create_invitation('komendant@sknexilis.test','komendant','Komendant Testowy') $$, '10 zaproszenie Komendanta');
select t.ok($$ select public.sk_admin_create_invitation('patrol1@sknexilis.test','patrol') $$, '11 zaproszenie pracownika patrolu');
select t.fail($$ select public.sk_admin_create_invitation('x@sknexilis.test','dowodca_zmiany') $$, '12 rola dowódcy zmiany nie istnieje');
reset role;

-- Adam z 2FA, ale stara weryfikacja TOTP (30 min) – operacja krytyczna wymaga ponownego potwierdzenia
select t.login('adam.test@sknexilis.test', 'aal2', 1800);
set role authenticated;
select t.fail($$ select public.sk_admin_create_invitation('trzeci@sknexilis.test','super_admin') $$, '13 zaproszenie Super Admina wymaga świeżego 2FA');
reset role;

-- ===== Rejestracje (Supabase Auth po kliknięciu zaproszenia) =====
insert into auth.users(email) values ('drugi.admin@sknexilis.test'), ('komendant@sknexilis.test'), ('patrol1@sknexilis.test'), ('obcy@example.test');
select t.eq($$ select role || '/' || is_active from public.sk_profiles where email='drugi.admin@sknexilis.test' $$, 'super_admin/true', '14 drugi Super Admin aktywny z zaproszenia');
select t.eq($$ select role || '/' || is_active from public.sk_profiles where email='obcy@example.test' $$, 'brak/false', '15 konto bez zaproszenia zablokowane');
select t.eq($$ select status from public.sk_invitations where email='komendant@sknexilis.test' $$, 'accepted', '16 zaproszenie oznaczone jako przyjęte');
select t.eq($$ select count(*)::text from public.sk_notifications n join public.sk_profiles p on p.id=n.recipient_id where p.email='adam.test@sknexilis.test' and n.kind in ('permissions','security') $$, '7', '17 Adam dostaje powiadomienia o zmianach uprawnień');

-- ===== Konto obce =====
select t.login('obcy@example.test', 'aal1');
set role authenticated;
select t.eq($$ select count(*)::text from public.sk_profiles $$, '1', '18 konto zablokowane widzi tylko siebie');
select t.eq($$ select public.sk_current_role() $$, 'brak', '19 konto zablokowane nie ma roli');
select t.fail($$ update public.sk_profiles set role='super_admin', is_active=true where id=auth.uid() $$, '20 samodzielne nadanie roli zablokowane');
select t.fail($$ select public.sk_register_device('Mój telefon','android','abcdefghijklmnop1234') $$, '21 konto zablokowane nie rejestruje urządzeń');
reset role;

-- ===== Komendant =====
select t.login('komendant@sknexilis.test', 'aal2');
set role authenticated;
select t.eq($$ select count(*)::text from public.sk_profiles $$, '5', '22 Komendant widzi listę pracowników');
select t.eq($$ select count(*)::text from public.sk_audit_log $$, '0', '23 Komendant nie widzi audytu');
select t.fail($$ select public.sk_admin_set_role((select id from public.sk_profiles where email='patrol1@sknexilis.test'),'komendant','patrol1@sknexilis.test') $$, '24 Komendant nie nadaje uprawnień');
select t.fail($$ insert into public.sk_approved_senders(address) values ('logistyka@sknexilis.test') $$, '25 Komendant nie zmienia zatwierdzonych nadawców');
select t.fail($$ select public.sk_admin_set_setting('server.url','{"url":"https://x"}') $$, '26 Komendant nie zmienia konfiguracji serwera');
select t.eq($$ select count(*)::text from public.sk_settings where scope='system' $$, '0', '27 Komendant nie widzi ustawień systemowych');
select t.ok($$ update public.sk_profiles set phone='+48 000 000 000' where id=auth.uid() $$, '28 Komendant zmienia własny telefon');
reset role;

-- ===== Urządzenia: dwa telefony, trzeci odrzucony, zgubiony blokowany =====
select t.login('patrol1@sknexilis.test', 'aal1');
set role authenticated;
select t.ok($$ select public.sk_register_device('Telefon 1','android','instalacja-telefon-1-xxxxxxxx') $$, '29 pracownik rejestruje telefon 1');
reset role;
select t.login('komendant@sknexilis.test', 'aal1');
set role authenticated;
select t.ok($$ select public.sk_register_device('Telefon 2','android','instalacja-telefon-2-xxxxxxxx') $$, '30 rejestracja telefonu 2');
select t.ok($$ select public.sk_register_device('Telefon 3','android','instalacja-telefon-3-xxxxxxxx') $$, '31 rejestracja telefonu 3 (oczekuje)');
reset role;
select t.login('adam.test@sknexilis.test', 'aal2', 30);
set role authenticated;
select t.ok($$ select public.sk_admin_set_device_status((select id from public.sk_devices where label='Telefon 1'),'active') $$, '32 aktywacja telefonu 1');
select t.ok($$ select public.sk_admin_set_device_status((select id from public.sk_devices where label='Telefon 2'),'active') $$, '33 aktywacja telefonu 2');
select t.fail($$ select public.sk_admin_set_device_status((select id from public.sk_devices where label='Telefon 3'),'active') $$, '34 trzeci aktywny telefon odrzucony (limit 2)');
select t.ok($$ select public.sk_admin_set_device_status((select id from public.sk_devices where label='Telefon 2'),'lost') $$, '35 zgubiony telefon zablokowany');
reset role;
select t.login('komendant@sknexilis.test', 'aal1');
set role authenticated;
select t.eq($$ select public.sk_device_heartbeat('instalacja-telefon-2-xxxxxxxx') $$, 'lost', '36 zgubiony telefon dostaje status lost');
reset role;

-- ===== Zmiana roli, potwierdzenia, ostatni Super Admin =====
select t.login('adam.test@sknexilis.test', 'aal2', 30);
set role authenticated;
select t.fail($$ select public.sk_admin_set_role((select id from public.sk_profiles where email='patrol1@sknexilis.test'),'ochrona','zly@adres') $$, '37 zmiana roli wymaga przepisania e-maila');
select t.ok($$ select public.sk_admin_set_role((select id from public.sk_profiles where email='patrol1@sknexilis.test'),'ochrona','patrol1@sknexilis.test') $$, '38 zmiana roli patrol → ochrona');
select t.ok($$ select public.sk_admin_set_role((select id from public.sk_profiles where email='drugi.admin@sknexilis.test'),'komendant','drugi.admin@sknexilis.test') $$, '39 odebranie roli drugiemu adminowi (zostaje Adam)');
select t.fail($$ select public.sk_admin_set_role(auth.uid(),'komendant','adam.test@sknexilis.test') $$, '40 ostatni Super Admin nie może stracić roli');
select t.fail($$ select public.sk_admin_set_active(auth.uid(), false,'adam.test@sknexilis.test') $$, '41 ostatni Super Admin nie może zostać zablokowany');
select t.ok($$ select public.sk_admin_set_role((select id from public.sk_profiles where email='drugi.admin@sknexilis.test'),'super_admin','drugi.admin@sknexilis.test') $$, '42 przywrócenie drugiego Super Admina');
select t.fail($$ select public.sk_admin_set_setting('mail.imap','{"host":"imap.example.test","password":"x"}') $$, '43 sekrety w konfiguracji odrzucone');
select t.ok($$ select public.sk_admin_set_setting('mail.imap','{"host":"imap.example.test","port":993}') $$, '44 konfiguracja poczty bez sekretów zapisana');
select t.eq($$ select count(*)::text from public.sk_settings_history where key='mail.imap' $$, '1', '45 historia konfiguracji');
reset role;
insert into auth.sessions(user_id) select id from auth.users where email='komendant@sknexilis.test';
select t.login('adam.test@sknexilis.test', 'aal2', 30);
set role authenticated;
select t.ok($$ select public.sk_admin_revoke_sessions((select id from public.sk_profiles where email='komendant@sknexilis.test')) $$, '46 wylogowanie Komendanta ze wszystkich urządzeń');
select t.fail($$ select public.sk_admin_authorize_mfa_reset(auth.uid(),'adam.test@sknexilis.test','zgubiony telefon') $$, '46a nie można zresetować własnego 2FA');
select t.ok($$ select public.sk_admin_authorize_mfa_reset((select id from public.sk_profiles where email='drugi.admin@sknexilis.test'),'drugi.admin@sknexilis.test','zgubiony telefon z aplikacją 2FA') $$, '46b drugi Super Admin autoryzuje reset 2FA');
select t.fail($$ update public.sk_audit_log set action='x' $$, '47 audyt nieedytowalny dla Super Admina');
select t.eq($$ select (count(*) > 10)::text from public.sk_audit_log $$, 'true', '48 audyt zawiera operacje');
reset role;

select t.login('komendant@sknexilis.test', 'aal2', 30, 120);
set role authenticated;
reset role;
select t.eq($$ select count(*)::text from auth.sessions $$, '0', '48a sesje i tokeny odświeżania Komendanta usunięte');
select t.login('komendant@sknexilis.test', 'aal2', 30, 120);
set role authenticated;
select t.eq($$ select public.sk_current_role() $$, 'brak', '49 stary token po wylogowaniu jest nieważny');
reset role;
select t.login('komendant@sknexilis.test', 'aal2', 30, -5);
set role authenticated;
select t.eq($$ select public.sk_current_role() $$, 'komendant', '50 nowe logowanie przywraca dostęp');
reset role;

select t.fail($$ delete from public.sk_audit_log $$, '51 audytu nie usunie nawet właściciel bazy');
-- Usunięcie ostatniego aktywnego Super Admina (kaskada z auth.users) zablokowane
update public.sk_profiles set is_active=false where email='drugi.admin@sknexilis.test';
select t.fail($$ delete from auth.users where email='adam.test@sknexilis.test' $$, '52 nie można usunąć konta ostatniego Super Admina');

-- ===== anon =====
select set_config('request.jwt.claims', '{"role":"anon"}', false);
set role anon;
select t.fail($$ select count(*) from public.sk_profiles $$, '53 anon nie ma dostępu do profili');
select t.fail($$ select public.sk_admin_create_invitation('a@sknexilis.test','patrol') $$, '54 anon nie wywoła funkcji administracyjnych');
reset role;

\echo
\echo ===== WYNIKI =====
select lpad(id::text,2) as nr, case when ok then 'OK  ' else 'BŁĄD' end as wynik, name as test, coalesce(info,'') as info from t.results order by id;
select count(*) filter (where ok) as zaliczone, count(*) filter (where not ok) as niezaliczone, count(*) as razem from t.results;
