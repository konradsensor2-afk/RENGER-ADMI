-- =====================================================================
-- SK NEXILIS · RENGER RC 1.4 · Migracja 0009: konta po adresie e-mail
-- Supabase CCTVG przechowuje WYŁĄCZNIE konta (e-mail, imię, rola, 2FA) i adres serwera firmowego.
-- Awizacje, zdjęcia, patrole itd. są zapisywane na serwerze firmowym (patrz migracja 0010).
-- =====================================================================
insert into public.sk_schema_version(version) values ('0009_konta_email') on conflict do nothing;

-- Super Admin dopisuje konkretny adres e-mail (bez listy domen – decyduje pojedynczy adres).
create or replace function public.sk_admin_add_email(p_email text, p_role text, p_full_name text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v_email text := lower(btrim(coalesce(p_email,''))); v_name text := nullif(left(btrim(coalesce(p_full_name,'')),120),'');
        v_user uuid; v_inv uuid; p public.sk_profiles;
begin
  perform public.sk_require_admin(coalesce(p_role,'') = 'super_admin');
  if v_email !~ '^[^@\s]+@[a-z0-9.-]+\.[a-z]{2,}$' then raise exception 'Nieprawidłowy adres e-mail'; end if;
  if p_role is null or p_role not in ('super_admin','komendant','ochrona','patrol') then raise exception 'Nieprawidłowa rola'; end if;
  select * into p from public.sk_profiles where email = v_email for update;
  if p.id is not null and (p.role <> 'brak' or p.is_active) then
    raise exception 'Konto % już istnieje – zmień rolę na liście kont', v_email; end if;
  select id into v_user from auth.users where lower(email) = v_email;
  update public.sk_invitations set status = 'revoked' where email = v_email and status = 'pending';
  if v_user is null then
    -- konto założy funkcja admin-konta; profil z rolą utworzy wyzwalacz sk_handle_new_user
    insert into public.sk_invitations(email, role, full_name, invited_by) values (v_email, p_role, v_name, auth.uid()) returning id into v_inv;
  else
    perform set_config('sk.rpc', 'on', true);
    insert into public.sk_profiles(id, email, full_name, role, is_active) values (v_user, v_email, v_name, p_role, true)
    on conflict (id) do update set role = excluded.role, is_active = true, full_name = coalesce(excluded.full_name, public.sk_profiles.full_name),
      sessions_revoked_after = now();
    perform set_config('sk.rpc', 'off', true);
  end if;
  perform public.sk_audit('account.email_added', 'user', coalesce(v_user::text, v_email), jsonb_build_object('email', v_email, 'role', p_role));
  return jsonb_build_object('email', v_email, 'user_id', v_user, 'invitation_id', v_inv);
end $$;

-- Zgoda na wydanie jednorazowego kodu logowania (sam kod tworzy funkcja admin-konta).
-- Nie dla Super Administratorów: ich konto chroni hasło i 2FA.
create or replace function public.sk_admin_login_code_allowed(p_user uuid) returns text
language plpgsql security definer set search_path = public as $$
declare p public.sk_profiles;
begin
  perform public.sk_require_admin(false);
  select * into p from public.sk_profiles where id = p_user;
  if p.id is null or not p.is_active or p.role = 'brak' then raise exception 'Konto nieaktywne lub nie istnieje'; end if;
  if p.role = 'super_admin' then raise exception 'Kod startowy nie jest dostępny dla Super Administratora'; end if;
  perform public.sk_audit('account.login_code', 'user', p_user::text, jsonb_build_object('email', p.email));
  return p.email;
end $$;

-- Kim jestem: używa program i most logowania serwera firmowego (uwzględnia blokadę i wylogowanie wszędzie).
create or replace function public.sk_whoami() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'email', p.email, 'full_name', p.full_name, 'role', public.sk_current_role(),
                            'is_active', public.sk_current_role() <> 'brak', 'mfa', public.sk_mfa_ok())
    from public.sk_profiles p where p.id = auth.uid()
$$;

-- Adres serwera firmowego (ustawia Super Admin: klucz ustawień server.dane, wymaga świeżego 2FA).
create or replace function public.sk_server_info() returns jsonb
language sql stable security definer set search_path = public as $$
  select value from public.sk_settings where key = 'server.dane' and public.sk_is_staff()
$$;

do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke execute on function public.sk_admin_add_email(text,text,text), public.sk_admin_login_code_allowed(uuid), public.sk_whoami(), public.sk_server_info() from public, anon;
    grant execute on function public.sk_admin_add_email(text,text,text), public.sk_admin_login_code_allowed(uuid), public.sk_whoami(), public.sk_server_info() to authenticated;
  end if;
end $$;
