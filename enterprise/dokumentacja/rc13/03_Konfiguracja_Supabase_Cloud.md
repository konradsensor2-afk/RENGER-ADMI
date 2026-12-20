# Konfiguracja Supabase Cloud

Projekt Supabase zakłada i opłaca **SK Nexilis** na własnym koncie (region UE, np. Frankfurt). CCTVG nie potrzebuje stałego dostępu i nie posiada ukrytego konta.

## 1. Projekt
1. Utwórz organizację i projekt; włącz 2FA na koncie właściciela.
2. **Authentication → Sign In / Providers → Email:** wyłącz rejestrację (konta tylko z zaproszeń), hasła min. 12 znaków.
3. **Authentication → Multi-Factor:** włącz TOTP.
4. **Authentication → URL Configuration:** Site URL = adres Administrator Studio / Manager Online.
5. **Database → Extensions:** włącz `pg_cron` i `pg_net`.

## 2. Baza danych
SQL Editor → uruchom po kolei pliki z `03_SERVER/renger/migrations` (0001 → 0006). Każda migracja jest idempotentna. Wersję schematu pokazuje Administrator Studio → *Server Configuration → Monitoring bazy*.

## 3. Funkcje serwera (Edge Functions)
```
supabase functions deploy admin-invite admin-mfa-reset admin-backup storage-gateway
supabase functions deploy mail-intake --no-verify-jwt
supabase secrets set RENGER_APP_URL=https://… ALLOWED_ORIGIN=https://… RENGER_MAINTENANCE_KEY=<64 znaki hex>
```
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` Supabase przekazuje funkcjom sam – nie wpisuj ich do plików ani aplikacji.

Zadanie okresowe magazynów (co 5 min) – SQL Editor:
```
select cron.schedule('renger-storage-maintenance', '*/5 * * * *', $$
  select net.http_post(url := 'https://<projekt>.supabase.co/functions/v1/storage-gateway?op=maintenance',
    headers := jsonb_build_object('x-renger-maintenance-key', '<RENGER_MAINTENANCE_KEY>'), timeout_milliseconds := 600000) $$);
```

## 4. Pierwszy Super Administrator
Authentication → Users → *Invite user* (adres służbowy). Po ustawieniu hasła, w SQL Editor:
`select public.sk_bootstrap_first_super_admin('adres@sknexilis.pl');`

## 5. Magazyny w trybie Cloud
Domyślnie pliki trafiają do prywatnych koszy Supabase (`sk-files`, `sk-backups`). Aby zapisywać np. zdjęcia na NAS w zakładzie, przejdź do trybu hybrydowego (dokument 06). Sekrety magazynów ustawia się poleceniem `supabase secrets set RENGER_SECRET_<NAZWA>_…`.

## 6. Kontrola
- Advisors → Security bez ostrzeżeń krytycznych.
- Administrator Studio → Diagnostyka i Server Configuration → *Test* magazynów.
- Kopie: plan Supabase z kopiami dziennymi/PITR **oraz** harmonogram kopii RENGER (zakładka Kopie i przywracanie).
