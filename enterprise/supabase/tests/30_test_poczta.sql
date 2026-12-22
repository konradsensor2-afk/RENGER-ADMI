update public.sk_settings set value='{"shared":false}' where key='system.auth';  -- dawny tryb kont (dane testowe dodawane wprost do Auth)
-- Testy migracji 0004 (poczta, awizacje e-mail). Dane fikcyjne.
\set ON_ERROR_STOP on
insert into auth.users(email) values ('adam@sk.test'),('och@sk.test'),('pat@sk.test');
update public.sk_profiles set is_active = true, role = case email when 'adam@sk.test' then 'super_admin' when 'och@sk.test' then 'ochrona' else 'patrol' end;
insert into public.sk_approved_senders(address, display_name, require_auth) values
  ('logistyka@sknexilis.test','Logistyka', true), ('@dostawca.test','Dostawca – cała domena', true), ('stary.system@sknexilis.test','Stary system bez DKIM', false);
grant execute on function public.sk_intake_email(jsonb) to service_role;

set role service_role;
select t.eq($$ select public.sk_intake_email('{"message_id":"<m1@test>","sender":"Logistyka@SKNEXILIS.test","subject":"Awizacja dostawy","auth":{"dmarc":"pass","spf":"pass","dkim":"pass","aligned":true},
  "parsed":{"kind":"dostawa","company":"Firma Testowa","persons":[{"name":"Jan Kierowca","pass":"P-1"}],"plates":["AB123CD"],"valid_from":"2026-12-21T06:00:00+01","valid_to":"2026-12-21T18:00:00+01"}}')->>'accepted' $$, 'true', '01 zatwierdzony nadawca z DMARC – przyjęty');
select t.eq($$ select public.sk_intake_email('{"message_id":"<m1@test>","sender":"logistyka@sknexilis.test","auth":{"dmarc":"pass"}}')->>'duplicate' $$, 'true', '02 ta sama wiadomość drugi raz – duplikat');
select t.eq($$ select count(*)::text from public.sk_awizacje where source='email' $$, '1', '03 jedna awizacja mimo powtórzenia');
select t.eq($$ select public.sk_intake_email('{"message_id":"<m2@test>","sender":"oszust@example.test","auth":{"dmarc":"pass"},"parsed":{"plates":["XX1"]}}')->>'reason' $$, 'Nadawca spoza listy zatwierdzonych', '04 nadawca spoza listy odrzucony');
select t.eq($$ select public.sk_intake_email('{"message_id":"<m3@test>","sender":"logistyka@sknexilis.test","auth":{"spf":"fail","dkim":"none","dmarc":"fail","aligned":false},"parsed":{"plates":["XX2"]}}')->>'accepted' $$, 'false', '05 podszyty adres zatwierdzonego nadawcy (brak SPF/DKIM) odrzucony');
select t.eq($$ select public.sk_intake_email('{"message_id":"<m4@test>","sender":"magazyn@dostawca.test","auth":{"dkim":"pass","aligned":false},"parsed":{"plates":["XX3"]}}')->>'accepted' $$, 'false', '06 DKIM obcej domeny (bez zgodności) odrzucony');
select t.eq($$ select public.sk_intake_email('{"message_id":"<m5@test>","sender":"magazyn@dostawca.test","auth":{"dkim":"pass","aligned":true},"parsed":{"kind":"dostawa","plates":["kr 1234a"]}}')->>'needs_review' $$, 'true', '07 domena zatwierdzona + DKIM; brak dat → do uzupełnienia');
select t.eq($$ select public.sk_intake_email('{"message_id":"<m6@test>","sender":"stary.system@sknexilis.test","auth":{},"parsed":{"kind":"nieznany","persons":[{"name":"Anna Gość"}],"valid_from":"jutro"}}')->>'accepted' $$, 'true', '08 nadawca bez wymogu weryfikacji przyjęty');
select t.eq($$ select kind || '/' || needs_review from public.sk_awizacje a join public.sk_email_inbox i on i.id=a.email_id where i.message_id='<m6@test>' $$, 'osoba/true', '09 nieznany rodzaj i zła data → osoba, do uzupełnienia');
select t.fail($$ select public.sk_intake_email('{"sender":"logistyka@sknexilis.test"}') $$, '10 brak Message-ID odrzucony');
reset role;

select t.eq($$ select array_to_string(plates, ',') from public.sk_awizacje a join public.sk_email_inbox i on i.id=a.email_id where i.message_id='<m5@test>' $$, 'KR1234A', '11 tablica z e-maila znormalizowana');
select t.eq($$ select count(*)::text from public.sk_email_inbox where not accepted $$, '3', '12 odrzucone wiadomości zapisane w rejestrze');

select t.login('och@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_notifications where kind='awizacja' $$, '3', '13 ochrona dostaje powiadomienia o awizacjach e-mail');
select t.eq($$ select count(*)::text from public.sk_email_inbox $$, '6', '14 ochrona widzi rejestr poczty');
select t.fail($$ select public.sk_intake_email('{"message_id":"<x@test>","sender":"logistyka@sknexilis.test","auth":{"dmarc":"pass"}}') $$, '15 pracownik nie wstrzyknie e-maila przez API');
reset role;
select t.login('pat@sk.test','aal1'); set role authenticated;
select t.eq($$ select count(*)::text from public.sk_email_inbox $$, '0', '16 patrol nie widzi poczty');
reset role;
select set_config('request.jwt.claims', '{"role":"anon"}', false); set role anon;
select t.fail($$ select public.sk_intake_email('{"message_id":"<y@test>","sender":"logistyka@sknexilis.test","auth":{"dmarc":"pass"}}') $$, '17 anon nie wstrzyknie e-maila');
reset role;

\echo
\echo ===== WYNIKI =====
select lpad(id::text,2) as nr, case when ok then 'OK  ' else 'BŁĄD' end as wynik, name as test, coalesce(info,'') as info from t.results order by id;
select count(*) filter (where ok) as zaliczone, count(*) filter (where not ok) as niezaliczone, count(*) as razem from t.results;
