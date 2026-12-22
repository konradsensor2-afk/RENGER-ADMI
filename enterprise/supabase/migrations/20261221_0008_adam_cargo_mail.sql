-- Adam: jawnie wybrane aktywne konto Super Admin, osobno w każdym projekcie.
insert into public.sk_schema_version(version) values ('0007_adam_cargo_mail') on conflict do nothing;
create table if not exists public.sk_cargo_mail_config (
  id int primary key check(id=1), recipient_id uuid references public.sk_profiles(id) on delete set null
);
insert into public.sk_cargo_mail_config(id) values(1) on conflict do nothing;
alter table public.sk_cargo_mail_config enable row level security;
revoke all on public.sk_cargo_mail_config from public,anon,authenticated;
create table if not exists public.sk_cargo_mail_queue (
 id uuid primary key default gen_random_uuid(), incident_id uuid not null unique references public.sk_incidents(id) on delete cascade,
 recipient_id uuid not null references public.sk_profiles(id) on delete cascade,
 state text not null default 'pending' check(state in ('pending','sending','sent','failed','cancelled')),
 attempts int not null default 0, next_attempt_at timestamptz not null default now(), lease_token uuid,
 lease_until timestamptz, created_at timestamptz not null default now(), sent_at timestamptz
);
alter table public.sk_cargo_mail_queue enable row level security;
revoke all on public.sk_cargo_mail_queue from public,anon,authenticated;
create or replace function public.sk_cargo_mail_admin_config(p_recipient uuid) returns void
language plpgsql security definer set search_path=public as $$
begin
 perform public.sk_require_admin(false);
 if p_recipient is not null and not exists(
   select 1 from public.sk_profiles p join public.sk_verified_domains d on d.domain=split_part(lower(p.email),'@',2)
   where p.id=p_recipient and p.role='super_admin' and p.is_active
 ) then raise exception 'Odbiorca musi być aktywnym Super Administratorem ze zweryfikowanej domeny'; end if;
 update public.sk_cargo_mail_config set recipient_id=p_recipient where id=1;
 update public.sk_cargo_mail_queue set state='cancelled',lease_token=null,lease_until=null
 where state in ('pending','sending') and recipient_id is distinct from p_recipient;
 perform public.sk_audit('cargo.mail_recipient','settings','cargo.mail',jsonb_build_object('recipient_id',p_recipient));
end $$;
create or replace function public.sk_cargo_mail_admin_status() returns jsonb
language plpgsql security definer set search_path=public as $$
begin
 perform public.sk_require_admin(false);
 return jsonb_build_object('recipient_id',(select recipient_id from public.sk_cargo_mail_config where id=1),
 'pending',(select count(*) from public.sk_cargo_mail_queue where state in ('pending','sending')),
 'failed',(select count(*) from public.sk_cargo_mail_queue where state='failed'),
 'sent',(select count(*) from public.sk_cargo_mail_queue where state='sent'));
end $$;
revoke all on function public.sk_cargo_mail_admin_config(uuid), public.sk_cargo_mail_admin_status() from public,anon;
grant execute on function public.sk_cargo_mail_admin_config(uuid), public.sk_cargo_mail_admin_status() to authenticated;

create or replace function public.sk_cargo_mail_enqueue() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if new.form_data->>'module'='cargo_check' then
 insert into public.sk_cargo_mail_queue(incident_id,recipient_id)
 select new.id,p.id from public.sk_cargo_mail_config c join public.sk_profiles p on p.id=c.recipient_id
 join public.sk_verified_domains d on d.domain=split_part(lower(p.email),'@',2)
 where c.id=1 and p.role='super_admin' and p.is_active
 on conflict(incident_id) do nothing;
 end if;
 return new;
end $$;
revoke all on function public.sk_cargo_mail_enqueue() from public,anon,authenticated;
drop trigger if exists sk_cargo_mail_enqueue on public.sk_incidents;
create trigger sk_cargo_mail_enqueue after insert on public.sk_incidents for each row execute function public.sk_cargo_mail_enqueue();

-- Osobne RPC dla pracownika serwerowego. Bez danych pojazdu/zdjęć w wiadomości.
create or replace function public.sk_cargo_mail_claim() returns table(
 job_id uuid, token uuid, recipient_email text, report_id uuid, verdict text)
language plpgsql security definer set search_path=public as $$
begin
 update public.sk_cargo_mail_queue q set state='cancelled',lease_token=null,lease_until=null
 where q.state in ('pending','sending') and not exists(
 select 1 from public.sk_cargo_mail_config c join public.sk_profiles p on p.id=c.recipient_id
 join public.sk_verified_domains d on d.domain=split_part(lower(p.email),'@',2)
 where c.id=1 and p.id=q.recipient_id and p.is_active and p.role='super_admin');
 update public.sk_cargo_mail_queue q set state='failed',lease_token=null,lease_until=null
 where q.attempts>=8 and (q.state='pending' or (q.state='sending' and q.lease_until<now()));
 return query
 with picked as (
  select q.id from public.sk_cargo_mail_queue q
   where q.attempts<8 and ((q.state='pending' and q.next_attempt_at<=now()) or (q.state='sending' and q.lease_until<now()))
   order by q.created_at for update skip locked limit 1
 ), claimed as (
  update public.sk_cargo_mail_queue q set state='sending',attempts=q.attempts+1,
  lease_token=gen_random_uuid(),lease_until=now()+interval '5 minutes'
  from picked where q.id=picked.id returning q.*
 )
 select c.id,c.lease_token,p.email,c.incident_id,i.form_data->>'manual_verdict'
 from claimed c join public.sk_profiles p on p.id=c.recipient_id join public.sk_incidents i on i.id=c.incident_id;
end $$;
create or replace function public.sk_cargo_mail_finish(p_id uuid,p_token uuid,p_ok boolean) returns boolean
language plpgsql security definer set search_path=public as $$
begin
 update public.sk_cargo_mail_queue set state=case when p_ok then 'sent' when attempts>=8 then 'failed' else 'pending' end,
 sent_at=case when p_ok then now() else null end,lease_token=null,lease_until=null,next_attempt_at=now()+interval '5 minutes'
 where id=p_id and lease_token=p_token and state='sending';
 return found;
end $$;
revoke all on function public.sk_cargo_mail_claim(),public.sk_cargo_mail_finish(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function public.sk_cargo_mail_claim(),public.sk_cargo_mail_finish(uuid,uuid,boolean) to service_role;

