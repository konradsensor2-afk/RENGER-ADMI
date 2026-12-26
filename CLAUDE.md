# CLAUDE.md – SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE · By CCTVG

Instrukcje dla każdej kolejnej sesji Claude pracującej nad tym projektem.

## Zanim cokolwiek zmienisz
1. Przeczytaj `WZNOWIENIE.md` (ostatnie zadanie i następny krok), potem `POSTEP_PRAC.md` i `TODO.md`.
2. Pracuj na gałęzi **`sk-nexilis-rc15`** (RC 1.5; wcześniej `sk-nexilis-rc14` – RC 1.4, `sk-nexilis-rc13` – RC 1.3 Enterprise Multi-Server Edition; odbita od `sk-nexilis-enterprise` f84961d) prywatnego repozytorium `konradsensor2-afk/RENGER-ADMI`. Scalenie do `sk-nexilis-enterprise` – po akceptacji właściciela.
   Nie wypychaj prac Enterprise do publicznego `renger-2.0.` ani do `main` bez zgody właściciela.
3. **Nie zaczynaj od nowa.** Kontynuuj od pierwszego niezakończonego zadania w `TODO.md`.

## Zasady nienaruszalne (ze specyfikacji)
- Nie usuwaj repozytoriów i nie modyfikuj sklepu CCTVG. Od RC 1.4 (decyzja właściciela 2026-12-22) projekt Supabase `asuczudczefjjrubjxzh` przechowuje WYŁĄCZNIE konta RENGER (tabele `sk_*` kont, funkcja `admin-konta`); dane operacyjne tylko na serwerze firmowym.
- Zero sekretów w repozytorium i w klientach: żadnego `service_role`, haseł poczty, kluczy API. Sekrety tylko w sekretach Edge Functions / Vault / GitHub Secrets.
- Brak ukrytego dostępu CCTVG, zdalnej blokady, obowiązkowego abonamentu i telemetrii.
- Role: `super_admin`, `komendant`, `ochrona`, `patrol`. **Nie dodawaj roli dowódcy zmiany.** Rola nigdy z imienia/nazwiska – tylko zaproszenie lub decyzja Super Admina.
- 2FA dla Super Administratorów pozostaje obowiązkowe (decyzja właściciela 2026-12-22). Wyjątek: pierwsza konfiguracja z jednorazowym kluczem startowym (`start-konfiguracji`); klucza nigdy nie commituj.
- Supabase `asuczudczefjjrubjxzh` jest wspólny ze sklepem CCTVG: RENGER nie może zmieniać haseł ani wydawać kodów dla kont spoza RENGER (`sk_profiles.managed`, `sk_account_managed`).
- Komendant widzi i zmienia tylko obiekty przydzielone w `sk_site_commanders`; egzekwuje to baza.
- Ostatni aktywny Super Admin chroniony przed usunięciem i odebraniem roli (wyzwalacz w bazie).
- Zdjęcie nieawizowanego pojazdu wysyłane tylko po ręcznej decyzji pracownika.
- Moduł pożarowy tylko rejestruje i powiadamia – nie steruje SSP (brak resetu/wyciszania).
- Nie deklaruj wdrożenia, MP4 ani instalatora bez dowodu. Atrapy nie liczą się jako ukończone funkcje.
- Windows: budujemy **wyłącznie 32-bit (ia32)** (decyzja właściciela 2026-12-26). Nie dodawaj buildów x64.
- Konto startowe `superadmin` zakłada każda nowa instalacja (decyzja właściciela 2026-12-26, `kontoStartowe` w `silnik.mjs`). 2FA jest obowiązkowe, a z sieci hasło startowe działa dopiero po ustawieniu 2FA – nie osłabiaj tego. Gotowe konta `komendant` i `ochrona` są tylko w wersji testowej (`rengerTest`).
- Instalator dla klienta: `enterprise/desktop/build-instalator.sh` (serwer + Manager + Ochrona + CCTVG Upgrader, kod `cctvg-renger`). Program startowy musi leżeć poza folderem RENGER, bo Upgrader czeka na zamknięcie wszystkich programów z folderu, a serwer działa w tle. Konta Patrol NFC nie zakładamy z góry – nadaje je osoba testująca.
- Pliki aplikacji zawsze przez `storage-gateway` (z zachowaniem zgodności wstecz z Supabase Storage); NAS/S3/R2/Azure nie zastępują bazy.

## Po każdym zadaniu
1. Uruchom testy: `bash enterprise/supabase/tests/run_tests.sh` (PostgreSQL), `enterprise/supabase/functions/storage-gateway/run_gateway_tests.sh`, `enterprise/server/scripts/test_serwer_lokalnie.sh` oraz testy UI w `enterprise/manager-online/tests/` (Studio, Server Configuration, Operacje).
2. Zaktualizuj `POSTEP_PRAC.md`, `TODO.md`, `TESTY.md`, `CHANGELOG.md`, `WZNOWIENIE.md`.
3. Commit z opisem po polsku i push bieżącej gałęzi roboczej (`sk-nexilis-rc15`).

## Mapa katalogów
- `/` – istniejący RENGER MANAGER (Electron + `index.html`), zachowany bez zmian funkcjonalnych.
- `enterprise/supabase/` – migracje SQL, funkcje Edge, testy RLS dla osobnego projektu SK Nexilis.
- `enterprise/manager-online/admin-studio/` – Administrator Studio (web, telefon + laptop).
- `enterprise/manager-online/tests/` – testy interfejsu (Playwright, atrapa backendu).
- `enterprise/serwer-windows/` – RENGER Serwer na zwykłym Windows (PGlite, protokół Supabase); testy: `node build.mjs && node --test tests/*.test.mjs`.
- `enterprise/android-serwer/` – serwer w telefonie (Node dla Androida + silnik z `serwer-windows`); APK buduje workflow `android-serwer.yml` (niepodpisany, gałąź `apk-serwer`), podpis stałym kluczem właściciela poza repozytorium.
- `enterprise/android/` – NFC Patrol; `enterprise/android-manager/` – Manager na Androida (ekrany z `manager-online/operacje`, kopiuje `przygotuj.sh`).
- `enterprise/server/` – pakiet serwera własnego (Supabase Self-Hosted + nakładka RENGER, Storage Agent, skrypty).
- `enterprise/dokumentacja/rc13/` – 11 instrukcji dla informatyka (PDF: `generuj_pdf.py`).
- `enterprise/paczka/zbuduj_paczke_rc13.sh` – paczka USB RC 1.3.
- `docs/` – instrukcje wdrożenia i utrzymania.
- `backups/2026-12-20/` – migawki źródeł wszystkich repozytoriów z SHA256; `backups/2026-12-20-rc13/` – kopia przed RC 1.3.

## Komenda wznowienia
„Kontynuuj projekt SK Nexilis Renger zgodnie z CLAUDE.md i POSTEP_PRAC.md od ostatniego niezakończonego zadania”.
