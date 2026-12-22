-- RC 1.6: zawartość paki i historia pojazdu
alter function t.login(text,text,int,int) security definer;
update public.sk_settings set value='{"shared":false}' where key='system.auth';
insert into public.sk_invitations(email,role,full_name) values ('och1@sk.test','ochrona','Jan'),('och2@sk.test','ochrona','Piotr'); insert into auth.users(email) values ('och1@sk.test'),('och2@sk.test'),('obcy@sk.test');
set role authenticated; select t.login('och1@sk.test','aal1',30,-5);
select t.ok($$insert into public.sk_cargo_checks(id,plate,entry_photo,entry_by,entry_items) values ('00000000-0000-0000-0000-000000000001','kr 1234a',auth.uid()||'/paka/a.jpg',auth.uid(),'["palety ×3","narzędzia"]')$$,'wjazd z listą rzeczy');
select t.fail($$insert into public.sk_cargo_checks(plate,entry_photo,entry_by,entry_items) values ('KR1',auth.uid()||'/paka/b.jpg',auth.uid(),'{"a":1}')$$,'zły format listy odrzucony'); select t.fail($$insert into public.sk_cargo_checks(plate,entry_photo,entry_by,exit_items) values ('KR12345',auth.uid()||'/paka/b.jpg',auth.uid(),'{}')$$,'wyjazdu nie da się wpisać przy wjeździe');
select t.eq($$select public.sk_cargo_history('KR-1234A')->>'niezgodne'$$,'0','historia: jeszcze bez niezgodności'); select t.eq($$select public.sk_cargo_history('KR1234A')->>'awizowany'$$,'false','auto bez awizacji');
select t.login('och2@sk.test','aal1',30,-5);
select t.fail($$select public.sk_cargo_close(p_id=>'00000000-0000-0000-0000-000000000001',p_exit_photo=>auth.uid()||'/paka/w.jpg',p_verdict=>'roznica',p_analysis=>null,p_note=>null,p_exit_at=>now(),p_items=>'[1]')$$,'zła lista przy wyjeździe odrzucona');
select t.ok($$select public.sk_cargo_close(p_id=>'00000000-0000-0000-0000-000000000001',p_exit_photo=>auth.uid()||'/paka/w.jpg',p_verdict=>'roznica',p_analysis=>'{"sugestia":{"poziom":2}}',p_note=>'sprawdzone',p_exit_at=>now(),p_items=>'{"jest":["narzędzia"],"brak":["palety ×3"],"doszlo":["kable"]}')$$,'wyjazd z listą zmian');
select t.eq($$select exit_items->'doszlo'->>0 from public.sk_cargo_checks where id='00000000-0000-0000-0000-000000000001'$$,'kable','lista zapisana'); select t.eq($$select public.sk_cargo_history('KR1234A')->>'niezgodne'$$,'1','historia pamięta niezgodność');
select t.ok($$insert into public.sk_cargo_checks(id,plate,entry_photo,entry_by) values ('00000000-0000-0000-0000-000000000002','SK55555',auth.uid()||'/paka/c.jpg',auth.uid())$$,'starszy telefon bez listy'); select t.ok($$select public.sk_cargo_close(p_id=>'00000000-0000-0000-0000-000000000002',p_exit_photo=>auth.uid()||'/paka/d.jpg',p_verdict=>'zgodny',p_analysis=>null,p_note=>'',p_exit_at=>now())$$,'starszy telefon zamyka kontrolę po staremu');
select t.login('obcy@sk.test','aal1',30,-5); select t.fail($$select public.sk_cargo_history('KR1234A')$$,'konto bez roli nie sprawdzi pojazdu');
reset role; select t.eq($$select description from public.sk_incidents limit 1$$,'Pojazd KR1234A: paka na wyjeździe inna niż na wjeździe. sprawdzone. Brakuje: palety ×3. Doszło: kable','zgłoszenie zawiera listę zmian');
select case when ok then 'OK   ' else 'BŁĄD ' end||name||coalesce(' ['||case when not ok then info end||']','') from t.results order by id;
