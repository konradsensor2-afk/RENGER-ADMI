# CHANGELOG – RENGER SECURITY ENTERPRISE

## RC 1.6.2 – 2026-12-26 (gałąź korekta-32bit-konta-testowe)
- Windows wyłącznie 32-bit: instalatory, kreator START, diagnostyka i instrukcje.
- Jeden prosty instalator (`build-instalator.sh`): serwer, Manager, Ochrona, Konfiguracja; pytanie tylko „serwer czy stanowisko”. Dołączony CCTVG Upgrader (kod `cctvg-renger`), aktualizacja `/S` zachowuje rolę i dane.
- Konto startowe superadmin w każdej nowej instalacji; konfiguracja jest od razu zamknięta. Hasło startowe z sieci działa dopiero po ustawieniu 2FA.
- Wersja testowa w jednym pliku HTML (`enterprise/wersja-html`, `node build.mjs`): prawdziwy silnik i baza w przeglądarce, ekrany Managera, Ochrony i Konfiguracji, symulator telefonu NFC. Strona: konradszewcctvg.org/renger-test.html; instalator testowy na gałęzi `instalator-testowy`.
- Wersja testowa: trasa „Obchód testowy” z czterema punktami NFC.
- Wersja testowa: gotowe konta superadmin, komendant i ochrona z nadanymi rolami; Patrol NFC nadaje osoba testująca. Przycisk „Wpisz” na ekranie logowania.
- Super Administrator w wersji testowej nadal ma 2FA; aktualny kod pokazuje program (sekret losowy dla każdej instalacji).

## RC 1.6.1 – 2026-12-22 (gałąź serwer-telefon)
- Serwer w telefonie: aplikacja Android „RENGER Serwer” (`enterprise/android-serwer`), ten sam silnik i ekrany Konfiguracji co w Windows.
- Windows: serwer rusza też przy 2 GB pamięci na program (gotowa, pusta baza w instalatorze); brak pamięci nie udaje uszkodzonej bazy.
- Osobna wersja testowa Windows (`build-osobne.sh`, `rengerTest`): zmyślone dane, własne porty i folder.

## RC 1.6 – 2026-12-22 (gałąź sk-nexilis-rc15)
- RENGER Serwer na zwykłym Windows 10/11 (32 i 64 bity), bez Linuksa: zapis na komputerze albo praca w sieci firmy (HTTPS, 12-znakowy kod serwera, wyszukiwanie w sieci).
- Konfiguracja serwera otwiera się bez hasła; login i hasło zakłada się na końcu, z jednorazowo pokazanym kodem odzyskiwania. 2FA Super Administratora bez zmian.
- Ludzie: login i hasło bez e-maila. Kilka skrzynek na awizacje (np. Gmail). Kopie co godzinę, opcjonalnie drugi dysk i zaszyfrowana kopia w Gmailu.
- Manager: „Zarządzaj posterunkami” (posterunki, grafik służb, godziny), powitanie po imieniu, układ Full HD.
- Kontrola paki: lista zawartości przy wjeździe, porównanie i podpowiedź dokładniejszej kontroli przy wyjeździe.
- Android: nowa aplikacja RENGER Manager 1.6.0 i NFC Patrol 4.4.0 z połączeniem z serwerem firmowym.
- Poprawki: poczta z obcej domeny nie jest już uznawana za potwierdzoną; wpisy w telefonie nie znikają przy awarii serwera; powiadomienia na żywo w telefonie sprawdzają certyfikat serwera.

## RC 1.5 – 2026-12-22 (gałąź sk-nexilis-rc15)
- Server Configuration: pierwsze uruchomienie bez hasła (jednorazowy klucz startowy w pliku). Po „Zakończ” tylko e-mail, hasło i 2FA.
- Konta: e-mail, hasło, rola (Super Administrator → Komendant → Ochrona → Patrol) i przydział programów (Manager, Ochrona, Telefon, Konfiguracja).
- Logowanie hasłem albo jednorazowym kodem w Ochronie, Managerze i telefonie. Konto bez przydziału nie wejdzie do programu.
- Manager → „Obiekty i załoga”: Komendant dodaje obiekty i posterunki, przydziela ludzi, widzi kto jest na służbie; Super Administrator przydziela Komendantów.
- Służba z posterunkiem w Ochronie i w telefonie (4.3).
- Osobne instalatory 32- i 64-bitowe (`enterprise/desktop/build-osobne.sh 32|64`): Konfiguracja serwera, Manager, Ochrona. Komunikat na Windows starszym niż 10 i gdy RENGER jest uruchomiony.
- Bezpieczeństwo: konta sklepu CCTVG są dla RENGER niewidoczne i nietykalne (hasło, kod logowania, powiadomienia).

## RC 1.4 – 2026-12-22 (gałąź sk-nexilis-rc14)
- Logowanie tylko przez Supabase CCTVG (adres wbudowany w programy). Supabase trzyma konta: e-mail, imię, rola, 2FA. Dane idą na serwer firmowy.
- Ochrona i telefon: bez hasła – e-mail i jednorazowy kod. Manager: hasło albo kod. Server Configuration: e-mail, hasło, 2FA (usunięte hasło aplikacji).
- Server Configuration → „E-maile i serwer”: dodawanie adresów, kod logowania, blokada, adres serwera firmowego.
- Most logowania (`most-logowania`) na serwerze firmowym; blokada konta odcina dostęp.
- Telefon 4.2: kontrola paki (wjazd/wyjazd, nakładka zdjęcia, zaznaczone różnice, decyzja, powiadomienie). Opcjonalny opis AI (`kontrola-paki-ai`).
- Awizacje w układzie „Visitor Access Request Form”; odczyt z treści e-maila i z PDF; wydruk.
- Do repozytorium dołączono migracje 0007–0008, które były tylko w bazie. Okna z pytaniem działają w programach Windows (Electron nie obsługuje `prompt`).

## RC 1.3 Enterprise Multi-Server Edition – 2026-12-20 (gałąź sk-nexilis-rc13)
### BAZA
- Profil infrastruktury: Supabase Cloud / Self-Hosted / wewnętrzny serwer / hybrydowy; osobno baza, Auth, HTTPS, klucz publiczny
- Magazyny: Supabase Storage, Amazon S3, Cloudflare R2, Azure Blob, NAS/SMB, lokalny magazyn serwera – bez sekretów (secret_ref)
- 11 kategorii danych z niezależnym miejscem zapisu i retencją; rekordy bazy nie mogą trafić na NAS
- Indeks plików z SHA-256, deduplikacja, migracje z weryfikacją, historia błędów, harmonogram kopii, eksport/import bez sekretów
- Autoryzacja plików w bazie (zgoda na zdjęcie pojazdu, własny katalog, kopie i usuwanie tylko Super Admin z 2FA), audyt zmian

### SERWER
- Funkcja storage-gateway (warstwa integracyjna magazynów, zadanie okresowe: stan, migracje, retencja RODO, kopie)
- RENGER Storage Agent (NAS/SMB/dysk: HMAC, ochrona przed powtórzeniem, zapis atomowy, SHA-256, wolne miejsce)
- Pakiet Supabase Self-Hosted (oficjalny, 20.12.2026) + nakładka RENGER: migrator, Caddy HTTPS (internal / Let's Encrypt / własny),
  instalacja, diagnostyka, kopie (pg_dump + pliki + zaszyfrowana konfiguracja), przywracanie, aktualizacja, obrazy offline

### APLIKACJE
- Administrator Studio: zakładka SERVER CONFIGURATION z kreatorem pierwszego uruchomienia
- JEDEN instalator Windows na architekturę (RENGER_SETUP_x64.exe / RENGER_SETUP_ia32.exe): Manager, Ochrona, Administrator Studio i Server Configuration ze wspólnym silnikiem – wybór programów na liście
- Windows x64 (nowe) i ia32 (32-bit, jak dotąd); START_RENGER.exe – kreator 11 kroków, diagnostyka.ps1, kontrola SHA-256
- Manager/Ochrona (Operacje) i NFC Patrol 4.1: pliki przez storage-gateway, zgodność wstecz z Supabase Storage
- APK: workflow ustawiony na ARM64 (budowanie wstrzymane – płatności GitHub Actions)

### DOKUMENTACJA
- 11 instrukcji PDF dla informatyka; film demonstracyjny Server Configuration (MP4 + napisy)

## [Enterprise 0.5.0] – 2026-12-20
### Dodano
- NFC Patrol 4.0 (Android) na schemacie sk_*, workflow APK; migracja 0005; APK + QR w Studio; Raporty w Managerze.
- Filmy instruktażowe (skrypt `enterprise/filmy/nagraj.py`), dokumentacja Word/PDF, paczka USB Edition `CCTVG_SK_NEXILIS_FINAL.zip`.

## [Enterprise 0.4.0] – 2026-12-20
### Dodano
- Odbiór awizacji e-mail: migracja 0004, funkcja Edge `mail-intake` (IMAP), harmonogram co minutę, Studio (test, odbiór, rejestr), Operacje (nadawca, PDF), instrukcja `docs/KONFIGURACJA_POCZTY.md`.
### Naprawiono
- Weryfikacja poczty przy braku wyniku DMARC (NULL).

## [Enterprise 0.3.0] – 2026-12-20
### Dodano
- RENGER Operacje (web): Manager Online + Ochrona, kolejka offline, sygnały dźwiękowe, raport PDF alarmu, PDF zmiany (druk).
- Programy Windows 32-bit (Electron 33, ia32) i instalatory NSIS: RENGER_OCHRONA_Setup.exe, RENGER_MANAGER_Setup.exe, KONFIGURATOR_SERWERA_Setup.exe, START.exe (wybór komponentów). Budowanie bez Wine i bez GitHub Actions.
- Wzór licencji Enterprise Lifetime (`enterprise/desktop/LICENCJA.txt`, do weryfikacji prawnej).
### Naprawiono
- Puste daty w nowej awizacji; lista pojazdów na terenie po wyjeździe (widok `sk_vehicles_on_site`).

## [Enterprise 0.2.0] – 2026-12-20
### Dodano
- Migracja 0002 (baza operacyjna): punkty NFC, trasy, harmonogramy, służby, patrole z wyliczaniem pominiętych punktów, awizacje z normalizacją tablic, kontrola tablic `sk_check_plate`, ruch pojazdów ze zgodą na zdjęcie, lista pojazdów na terenie, alarmy pożarowe (bez sterowania SSP), incydenty, książka służby, klucze, SOS, wiadomości, załączniki, polecenia (statusy, historia, konflikt wersji, przeterminowanie, cykliczne), procedury (wersje, publikacja przez Super Admina, potwierdzenia), kreator, rejestr kopii, migawka i przywracanie konfiguracji, diagnostyka.
- Migracja 0003: prywatne kosze Storage `sk-files`, `sk-backups`; zadania pg_cron.
- Funkcja Edge `admin-backup` (kopia JSON.gz + SHA-256).
- Administrator Studio: Kreator (kategorie, formularze, szablony poleceń i raportów, punkty NFC, trasy, harmonogram, klucze), Kopie zapasowe, Diagnostyka.
### Naprawiono
- Autoryzacja zmiany statusu polecenia przy wartościach NULL; rola anonimowa nie wywołuje funkcji RENGER.

## [Enterprise 0.1.0] – 2026-12-20 (gałąź `sk-nexilis-enterprise`)
### Dodano
- Fundament bazy dla osobnego projektu Supabase SK Nexilis (`enterprise/supabase/migrations/20261220_0001_core_auth_rbac.sql`).
- Funkcje Edge `admin-invite` i `admin-mfa-reset`.
- Administrator Studio (web, telefon + laptop) z wymuszonym 2FA.
- Testy: 57 testów RLS (PostgreSQL), 22 testy interfejsu (Playwright); workflow `enterprise-tests.yml`.
- Pliki ciągłości pracy: CLAUDE.md, POSTEP_PRAC.md, TODO.md, TESTY.md, ARCHITEKTURA.md, CHANGELOG.md, WZNOWIENIE.md.
- Kopie źródeł wszystkich repozytoriów z sumami SHA256.
### Zmieniono
- Instalator RENGER MANAGER budowany jako 32-bit (ia32), nazwa `RENGER_MANAGER_Setup_<wersja>_32bit.exe`; build uruchamia się także dla gałęzi `sk-nexilis-enterprise`.
### Bez zmian
- Istniejący RENGER MANAGER (`index.html`, `main.js`) i aplikacja Android – zachowane.
