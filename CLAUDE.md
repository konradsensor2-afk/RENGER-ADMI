# CLAUDE.md – SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG

Instrukcje dla każdej kolejnej sesji Claude pracującej nad tym projektem.

## Zanim cokolwiek zmienisz
1. Przeczytaj `WZNOWIENIE.md` (ostatnie zadanie i następny krok), potem `POSTEP_PRAC.md` i `TODO.md`.
2. Pracuj na gałęzi **`sk-nexilis-enterprise`** prywatnego repozytorium `konradsensor2-afk/RENGER-ADMI`.
   Nie wypychaj prac Enterprise do publicznego `renger-2.0.` ani do `main` bez zgody właściciela.
3. **Nie zaczynaj od nowa.** Kontynuuj od pierwszego niezakończonego zadania w `TODO.md`.

## Zasady nienaruszalne (ze specyfikacji)
- Nie usuwaj repozytoriów i nie modyfikuj sklepu CCTVG ani współdzielonego projektu Supabase `asuczudczefjjrubjxzh`.
- Zero sekretów w repozytorium i w klientach: żadnego `service_role`, haseł poczty, kluczy API. Sekrety tylko w sekretach Edge Functions / Vault / GitHub Secrets.
- Brak ukrytego dostępu CCTVG, zdalnej blokady, obowiązkowego abonamentu i telemetrii.
- Role: `super_admin`, `komendant`, `ochrona`, `patrol`. **Nie dodawaj roli dowódcy zmiany.** Rola nigdy z imienia/nazwiska – tylko zaproszenie lub decyzja Super Admina.
- Ostatni aktywny Super Admin chroniony przed usunięciem i odebraniem roli (wyzwalacz w bazie).
- Zdjęcie nieawizowanego pojazdu wysyłane tylko po ręcznej decyzji pracownika.
- Moduł pożarowy tylko rejestruje i powiadamia – nie steruje SSP (brak resetu/wyciszania).
- Nie deklaruj wdrożenia, MP4 ani instalatora bez dowodu. Atrapy nie liczą się jako ukończone funkcje.
- Windows: buildy **32-bit (ia32)** – życzenie właściciela.

## Po każdym zadaniu
1. Uruchom testy: `bash enterprise/supabase/tests/run_tests.sh` (PostgreSQL) i `python3 -I enterprise/manager-online/tests/test_admin_studio_ui.py`.
2. Zaktualizuj `POSTEP_PRAC.md`, `TODO.md`, `TESTY.md`, `CHANGELOG.md`, `WZNOWIENIE.md`.
3. Commit z opisem po polsku i push gałęzi `sk-nexilis-enterprise`.

## Mapa katalogów
- `/` – istniejący RENGER MANAGER (Electron + `index.html`), zachowany bez zmian funkcjonalnych.
- `enterprise/supabase/` – migracje SQL, funkcje Edge, testy RLS dla osobnego projektu SK Nexilis.
- `enterprise/manager-online/admin-studio/` – Administrator Studio (web, telefon + laptop).
- `enterprise/manager-online/tests/` – testy interfejsu (Playwright, atrapa backendu).
- `docs/` – instrukcje wdrożenia i utrzymania.
- `backups/2026-12-20/` – migawki źródeł wszystkich repozytoriów z SHA256.

## Komenda wznowienia
„Kontynuuj projekt SK Nexilis Renger zgodnie z CLAUDE.md i POSTEP_PRAC.md od ostatniego niezakończonego zadania”.
