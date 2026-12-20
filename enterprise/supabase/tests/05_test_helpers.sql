-- Wspólne funkcje testowe (t.login, t.ok, t.fail, t.eq).
\set ON_ERROR_STOP on
create schema if not exists t;
create table if not exists t.results(id serial, name text, ok boolean, info text);
grant usage on schema t to authenticated, anon, service_role;
grant insert, select on t.results to authenticated, anon, service_role;
grant usage on sequence t.results_id_seq to authenticated, anon, service_role;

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
grant execute on all functions in schema t to authenticated, anon, service_role;


-- jak w Supabase: service_role ma uprawnienia do tabel public
grant all on all tables in schema public to service_role;
