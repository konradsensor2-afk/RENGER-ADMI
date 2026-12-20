-- =====================================================================
-- SK NEXILIS · RENGER · Migracja 0004: odbiór awizacji z poczty e-mail
-- Decyzję o przyjęciu wiadomości podejmuje baza (jedno źródło prawdy):
--  * nadawca musi być na liście sk_approved_senders (adres lub @domena, aktywny),
--  * przy require_auth: DMARC=pass albo (DKIM=pass lub SPF=pass) z domeną zgodną z nadawcą,
--  * ta sama wiadomość (Message-ID) nie tworzy drugiej awizacji.
-- Funkcję wywołuje wyłącznie funkcja Edge mail-intake (rola service_role).
-- =====================================================================
insert into public.sk_schema_version(version) values ('0004_poczta') on conflict do nothing;

alter table public.sk_email_inbox add column if not exists auth_aligned boolean;
alter table public.sk_email_inbox add column if not exists attachments jsonb not null default '[]'::jsonb;
create index if not exists sk_email_inbox_received_idx on public.sk_email_inbox (received_at desc);

create or replace function public.sk_safe_ts(p text) returns timestamptz language plpgsql immutable as $$
begin
  return nullif(btrim(coalesce(p,'')), '')::timestamptz;
exception when others then return null;
end $$;

-- Polityka nadawcy: najpierw dokładny adres, potem @domena
create or replace function public.sk_sender_policy(p_sender text) returns public.sk_approved_senders
language sql stable security definer set search_path = public as $$
  select s.* from public.sk_approved_senders s
   where s.is_active
     and (s.address = lower(btrim(p_sender)) or s.address = '@' || split_part(lower(btrim(p_sender)), '@', 2))
   order by (s.address = lower(btrim(p_sender))) desc
   limit 1
$$;

create or replace function public.sk_intake_email(p jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_mid    text := nullif(btrim(p ->> 'message_id'), '');
  v_sender text := lower(btrim(coalesce(p ->> 'sender', '')));
  v_auth   jsonb := coalesce(p -> 'auth', '{}'::jsonb);
  v_parsed jsonb := coalesce(p -> 'parsed', '{}'::jsonb);
  v_pol    public.sk_approved_senders;
  v_ok     boolean; v_reason text; v_inbox uuid; v_aw uuid;
  v_from   timestamptz; v_to timestamptz; v_kind text; v_review boolean := false;
  v_persons jsonb; v_plates text[]; v_company text;
begin
  if v_mid is null then raise exception 'Brak Message-ID'; end if;
  select id into v_inbox from public.sk_email_inbox where message_id = v_mid;
  if found then return jsonb_build_object('duplicate', true, 'inbox_id', v_inbox); end if;

  select * into v_pol from public.sk_sender_policy(v_sender);
  if v_pol.id is null then
    v_ok := false; v_reason := 'Nadawca spoza listy zatwierdzonych';
  elsif v_pol.require_auth and not coalesce(
          coalesce(v_auth ->> 'dmarc', '') = 'pass'
          or ((coalesce(v_auth ->> 'dkim', '') = 'pass' or coalesce(v_auth ->> 'spf', '') = 'pass')
              and coalesce((v_auth ->> 'aligned')::boolean, false)), false) then
    v_ok := false; v_reason := 'Wiadomość nie przeszła weryfikacji autentyczności (SPF/DKIM/DMARC)';
  else
    v_ok := true;
  end if;

  insert into public.sk_email_inbox(message_id, sender, subject, received_at, spf, dkim, dmarc, auth_aligned,
                                    accepted, reject_reason, parsed, attachments)
  values (v_mid, v_sender, left(p ->> 'subject', 500), coalesce(public.sk_safe_ts(p ->> 'received_at'), now()),
          v_auth ->> 'spf', v_auth ->> 'dkim', v_auth ->> 'dmarc', (v_auth ->> 'aligned')::boolean,
          v_ok, v_reason, v_parsed, coalesce(p -> 'attachments', '[]'::jsonb))
  returning id into v_inbox;

  if not v_ok then
    return jsonb_build_object('accepted', false, 'reason', v_reason, 'inbox_id', v_inbox);
  end if;

  -- Awizacja z danych odczytanych z e-maila; braki → do ręcznego uzupełnienia przez ochronę
  v_kind := coalesce(v_parsed ->> 'kind', 'osoba');
  if v_kind not in ('osoba','firma','pojazd','dostawa','serwis','praca') then v_kind := 'osoba'; v_review := true; end if;
  v_from := public.sk_safe_ts(v_parsed ->> 'valid_from');
  v_to   := public.sk_safe_ts(v_parsed ->> 'valid_to');
  if v_from is null then v_from := date_trunc('day', now()); v_review := true; end if;
  if v_to is null or v_to < v_from then v_to := v_from + interval '1 day' - interval '1 second'; v_review := true; end if;
  v_persons := case when jsonb_typeof(v_parsed -> 'persons') = 'array' then v_parsed -> 'persons' else '[]'::jsonb end;
  v_plates  := coalesce((select array_agg(x) from jsonb_array_elements_text(case when jsonb_typeof(v_parsed -> 'plates') = 'array' then v_parsed -> 'plates' else '[]'::jsonb end) x), '{}');
  v_company := nullif(btrim(v_parsed ->> 'company'), '');
  if jsonb_array_length(v_persons) = 0 and cardinality(v_plates) = 0 then v_review := true; end if;
  if jsonb_typeof(v_parsed -> 'missing') = 'array' and jsonb_array_length(v_parsed -> 'missing') > 0 then v_review := true; end if;

  insert into public.sk_awizacje(source, email_id, kind, persons, company, plates, valid_from, valid_to, needs_review, notes, created_by)
  values ('email', v_inbox, v_kind, v_persons, v_company, v_plates, v_from, v_to, v_review,
          left(nullif(btrim(v_parsed ->> 'notes'), ''), 2000), null)
  returning id into v_aw;
  update public.sk_email_inbox set awizacja_id = v_aw where id = v_inbox;

  insert into public.sk_notifications(recipient_id, kind, title, body, data)
  select pr.id, 'awizacja',
         case when v_review then 'Awizacja e-mail – uzupełnij dane' else 'Nowa awizacja e-mail' end,
         coalesce(v_company, '') || coalesce(' · ' || array_to_string(v_plates, ', '), '') || ' · od ' || v_sender,
         jsonb_build_object('awizacja_id', v_aw)
    from public.sk_profiles pr where pr.is_active and pr.role in ('ochrona','komendant');
  return jsonb_build_object('accepted', true, 'inbox_id', v_inbox, 'awizacja_id', v_aw, 'needs_review', v_review);
end $$;

-- Tylko funkcja serwera (service_role) przyjmuje e-maile
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    revoke execute on function public.sk_intake_email(jsonb) from public, anon, authenticated;
    revoke execute on function public.sk_sender_policy(text) from public, anon, authenticated;
    revoke execute on function public.sk_safe_ts(text) from public, anon;
    grant execute on function public.sk_intake_email(jsonb) to service_role;
    grant execute on function public.sk_sender_policy(text) to service_role;
  end if;
end $$;

-- Odbiór poczty co minutę (pg_cron + pg_net). Adres projektu i sekret harmonogramu w Vault:
--   select vault.create_secret('https://<projekt>.supabase.co', 'renger_project_url');
--   select vault.create_secret('<losowy sekret = RENGER_CRON_SECRET funkcji>', 'renger_cron_secret');
do $$ begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') or not exists (select 1 from pg_extension where extname = 'pg_net') then
    raise notice 'pg_cron/pg_net nieaktywne – harmonogram poczty pominięty (włącz rozszerzenia i uruchom ponownie)';
    return;
  end if;
  perform cron.unschedule(jobid) from cron.job where jobname = 'renger-mail-intake';
  perform cron.schedule('renger-mail-intake', '* * * * *', $c$
    select net.http_post(
      url := (select decrypted_secret from vault.decrypted_secrets where name = 'renger_project_url') || '/functions/v1/mail-intake',
      headers := jsonb_build_object('Content-Type', 'application/json',
                 'x-renger-cron', (select decrypted_secret from vault.decrypted_secrets where name = 'renger_cron_secret')),
      body := '{"action":"run"}'::jsonb)
    where exists (select 1 from vault.decrypted_secrets where name = 'renger_cron_secret')$c$);
end $$;
