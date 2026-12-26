# TESTY

## RC 1.6.2 (2026-12-26)
Silnik: `node --test` 19/19. Programy (Electron, Linux): `e2e_serwer.js` i `e2e_testowa.js` bez błędów.
Wine 9, Windows 10 32-bit: czysta instalacja, konto startowe (lokalnie tak, z sieci odmowa bez 2FA), aktualizacja `/S /D=` przy otwartym Managerze, odinstalowanie z zachowaniem danych, wersja testowa obok.
Wersja HTML: `enterprise/wersja-html/tests/e2e_html.cjs` (Chromium, plik z dysku, bez internetu) – bez błędów.
Niesprawdzone: prawdziwy Windows, zgoda na zaporę, aktualizacja przez działającego Upgradera i sklep.

## RC 1.3 (2026-12-20)
Szczegóły i logi: paczka `08_TESTY/00_PODSUMOWANIE_TESTOW.md`. SQL 257/257 · storage-gateway 16/16 (moto IAM/SigV4, Azurite, Storage Agent) · skrypty serwera 12/12 · poczta 13/13 · UI 104/104 · Electron 4/4 · docker compose config OK · deno check OK.
Niewykonane: pełny stos kontenerów, Windows, APK/telefony, prawdziwe konta chmurowe, NAS SMB – lista `enterprise/paczka/rc13/TESTY_DO_WYKONANIA_U_KLIENTA.md`.

## RC 1.6 (2026-12-22)
SQL 413 OK · silnik serwera i poczta 17/17 · poczta (Deno) 19 · UI 36/36, 55/55, 69/69 · cała ścieżka na prawdziwym serwerze (Electron, Linux, 1920×1080) 20/20 · Manager w rozmiarze telefonu: 12 ekranów.
Android (CI, Flutter): testy obu aplikacji z prawdziwym serwerem: kod serwera, wyszukiwanie w sieci, odrzucenie obcego certyfikatu, logowanie loginem, powiadomienie na żywo, kolejka offline.
Wine (Windows 10, 32 i 64 bity): instalacja trzech programów, start serwera z zainstalowanego programu, odinstalowanie – bez pozostałości.
NIE sprawdzone: okna na prawdziwym Windows, telefon (aparat, NFC, ekran), prawdziwy Gmail, sieć firmy z zaporą.

## RC 1.5 – osobne instalatory 32- i 64-bitowe (2026-12-22)
Wine 9 (Windows 10, 32-bit): instalacja `/S` trzech programów po kolei – kod 0, pliki zgodne z kompilacją, skróty; instalacja przy uruchomionym RENGER – przerwana; odinstalowanie – bez pozostałości; Windows 7 – odmowa.
64-bit (Wine 9, 64-bitowy Windows 10): trzy instalatory – kod 0, pliki zgodne, także na wersję 32-bitową; odinstalowanie czyste; na 32-bitowym Windows – odmowa.
Okna programów NIE sprawdzone w Wine: silnik Electron 33 kończy się tam przepełnieniem stosu, tak samo pusty program testowy. Nieuruchomione na prawdziwym Windows.

## Automatyczne
| Data | Zakres | Narzędzie | Wynik | Dowód |
|---|---|---|---|---|
| 2026-12-20 | Migracja 0001: role, 2FA, zaproszenia, ostatni Super Admin, audyt, sesje, urządzenia (limit 2 telefonów, zgubiony), konfiguracja bez sekretów, reset 2FA, anon | PostgreSQL 16 + atrapa Supabase Auth (`enterprise/supabase/tests`) | **57/57 OK** | `bash enterprise/supabase/tests/run_tests.sh` |
| 2026-12-20 | Błąd znaleziony testem 41 i naprawiony: porównanie z NULL pozwalało osobie spoza odbiorców zmienić status polecenia; dodatkowo zablokowano wywoływanie funkcji RENGER przez rolę anonimową | PostgreSQL 16 | naprawione, test regresji 78a–78d | – |
| 2026-12-20 | Administrator Studio: konfiguracja (odrzucenie klucza serwisowego), logowanie, 2FA, powitanie, zmiana roli z potwierdzeniem, zaproszenie, wszystkie sekcje, widok telefonu, Komendant bez dostępu, wymuszenie 2FA | Playwright + atrapa supabase-js (`enterprise/manager-online/tests`) | **22/22 OK** | zrzuty w `enterprise/manager-online/tests/zrzuty/` |
| 2026-12-20 | CI GitHub Actions (testy + instalator 32-bit) | GitHub Actions | **nie uruchomione** – blokada płatności konta GitHub (B9) | run 50587483532, 50587483496 |
| 2026-12-20 | Migracja 0002: NFC (dedup offline, pominięte punkty), awizacje i ANPR (normalizacja tablic, zgoda na zdjęcie), wjazd/wyjazd, alarmy pożarowe, polecenia (statusy, konflikt wersji, przeterminowanie, cykliczne), procedury (projekt → publikacja → potwierdzenia), SOS, książka, klucze, wiadomości, kreator, kopia i przywrócenie konfiguracji, diagnostyka, anon | PostgreSQL 16 | **91/91 OK** | `run_tests.sh` |
| 2026-12-20 | Administrator Studio: kreator, kopie, eksport konfiguracji, diagnostyka | Playwright | **34/34 OK** (łącznie, z pocztą) | zrzuty 05–07 |
| 2026-12-20 | Funkcje Edge admin-invite, admin-mfa-reset, admin-backup | `deno check` (Deno 2) | **kompilacja OK** (bez uruchomienia na serwerze) | – |
| 2026-12-20 | RENGER Operacje: role (ochrona/Komendant/patrol/Super Admin bez 2FA), kontrola tablic i normalizacja, wjazd z decyzją, brak awizacji, pojazdy na terenie, awizacja ręczna, alarm pożarowy, offline → kolejka → wysyłka, polecenia (szablon, status z wersją), SOS, pierwsza konfiguracja | Playwright + atrapa | **24/24 OK** | zrzuty 11–14 |
| 2026-12-20 | Programy Electron (Ochrona, Konfigurator) uruchomione na Linuksie przy zablokowanej sieci: supabase-js z instalatora, właściwy moduł i tytuł okna | Playwright Electron + Xvfb | **OK** | `enterprise/desktop/tests/smoke_electron.js` |
| 2026-12-20 | Instalatory: format PE32 Intel 80386 (32-bit), Nullsoft | `file`, SHA-256 | **OK** – nie uruchomione na Windows | `dist/out/SHA256SUMS.txt` (poza gitem) |
| 2026-12-20 | Migracja 0004 – poczta: nadawcy, podrobiony adres, DKIM obcej domeny, deduplikacja, braki → uzupełnij, uprawnienia (pracownik/anon nie wstrzyknie e-maila) | PostgreSQL 16 | **17/17 OK** | `run_tests.sh` |
| 2026-12-20 | Parser awizacji i Authentication-Results (strefa czasowa PL zima/lato, zaufany authserv-id) | `deno test` | **13/13 OK** | `functions/mail-intake/logic_test.ts` |
| 2026-12-20 | Integracja: serwer IMAP (hoodiecrow) → mail-intake → sk_intake_email (PostgreSQL) | `deno test` | **OK** | `functions/mail-intake/run_integration_test.sh` |
| 2026-12-20 | Służba z telefonu (sk_end_duty), APK+QR (kod QR odczytany dekoderem OpenCV), Raporty (CSV) | PostgreSQL / Playwright / OpenCV | **OK** (169 SQL, 38 + 26 UI) | 09_TESTY w paczce |
| – | Składnia JS panelu | `node --check` | OK | – |

Uwaga: testy interfejsu używają atrapy backendu – sprawdzają działanie ekranu, nie serwera. Uprawnienia serwerowe sprawdzają testy SQL. Atrapa Supabase Auth odtwarza `auth.uid()`, `auth.jwt()` (aal, amr, iat) – zachowanie prawdziwego Supabase trzeba potwierdzić po wdrożeniu (B1).

## Do wykonania po wdrożeniu (projekt SK Nexilis)
- [ ] Migracje na prawdziwym Supabase (SQL Editor / `supabase db push`), `get_advisors` bez błędów bezpieczeństwa
- [ ] E-mail zaproszenia dochodzi, rola nadana z zaproszenia, konto bez zaproszenia zablokowane
- [ ] TOTP: włączenie, logowanie, ponowne potwierdzenie operacji krytycznej
- [ ] Reset 2FA przez drugiego Super Admina (funkcja `admin-mfa-reset`)
- [ ] „Wyloguj wszędzie” – drugi telefon traci dostęp po odświeżeniu tokenu

## Fizyczne (teren zakładu) – nie wykonane
- [ ] Czysty Windows (32-bit i 64-bit), instalacja z pendrive
- [ ] Dwa telefony Android: rejestracja, aktywacja, zgubienie i blokada
- [ ] NFC na rzeczywistych tagach, ANPR w świetle dziennym i nocnym
- [ ] Awizacje e-mail od zatwierdzonego i niezatwierdzonego nadawcy
- [ ] Offline → synchronizacja, konflikty
- [ ] Alarmy pożarowe (rejestracja, powiadomienia; bez sterowania SSP)
