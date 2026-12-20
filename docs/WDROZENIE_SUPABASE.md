# Wdrożenie bazy RENGER w projekcie Supabase SK Nexilis

Wykonuje uprawniona osoba SK Nexilis (właściciel konta). CCTVG nie potrzebuje stałego dostępu.

1. **Utwórz organizację i projekt** w Supabase na koncie SK Nexilis (region UE, np. Frankfurt). Włącz 2FA na koncie właściciela. Koszt hostingu ponosi SK Nexilis według cennika Supabase (osobno od licencji RENGER).
2. **Authentication → Providers → Email:** wyłącz „Allow new users to sign up” (konta tylko z zaproszeń). Hasła min. 12 znaków.
3. **Authentication → Multi-Factor:** włącz TOTP.
4. **Authentication → URL Configuration:** Site URL = adres Manager Online / Administrator Studio.
5. **SQL Editor:** uruchom po kolei wszystkie pliki z `enterprise/supabase/migrations/` (0001 → 0004). Wcześniej włącz rozszerzenia `pg_cron` i `pg_net` (Database → Extensions).
6. **Pierwszy Super Administrator:** Authentication → Users → „Invite user” na służbowy adres Adama. Po ustawieniu hasła w SQL Editor:
   `select public.sk_bootstrap_first_super_admin('adres.adama@domena-firmy');`
7. **Funkcje Edge:** `supabase functions deploy admin-invite admin-mfa-reset admin-backup` oraz `supabase functions deploy mail-intake --no-verify-jwt` (poczta: `docs/KONFIGURACJA_POCZTY.md`), sekrety:
   `supabase secrets set RENGER_APP_URL=https://… ALLOWED_ORIGIN=https://…`
   (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` Supabase dostarcza funkcjom automatycznie – nie wpisuj ich do plików).
8. **Administrator Studio:** skopiuj `config.example.js` jako `config.js` i wpisz adres projektu oraz klucz **publiczny**. Zaloguj się, skonfiguruj 2FA, dodaj domenę służbową, zaproś drugiego Super Administratora wskazanego przez kierownictwo.
9. **Kontrola:** Advisors → Security bez ostrzeżeń krytycznych; wykonaj listę „Do wykonania po wdrożeniu” z `TESTY.md`.

**Awaryjnie (utrata obu telefonów 2FA):** właściciel projektu usuwa czynnik w Authentication → Users → użytkownik → MFA; zdarzenie odnotować w książce zmian.
