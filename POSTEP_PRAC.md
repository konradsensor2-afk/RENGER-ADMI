# POSTĘP PRAC – SK NEXILIS · RENGER SECURITY ENTERPRISE

## RC 1.6 (2026-12-22)
Kod i testy automatyczne ukończone (TESTY.md). Pozostała próba na prawdziwych urządzeniach.

## RC 1.3 Enterprise Multi-Server Edition (2026-12-20, gałąź `sk-nexilis-rc13`)
Procent = funkcje zaimplementowane **i** sprawdzone testem automatycznym; elementy wymagające infrastruktury klienta liczone w połowie.

| Punkt specyfikacji RC 1.3 | Stan | % |
|---|---|---:|
| 1. Rozbudowa 394c59f + kopia zapasowa | archiwum zweryfikowane (różni się od f84961d jednym skryptem), SHA-256 w `backups/2026-12-20-rc13` | 100 |
| 2. Server Configuration – 9 trybów/magazynów, rozdział baza/Auth/pliki | migracja 0006, adaptery S3/R2/Azure/NAS/lokalny/Supabase; testy na emulatorach, nie na kontach klienta | 85 |
| 3. Niezależny wybór miejsca zapisu (11 kategorii), NAS przez API | trasy + storage-gateway + Storage Agent (HMAC) | 90 |
| 4. Pakiet Supabase Self-Hosted | oficjalny compose + nakładka, instalacja, HTTPS, kopie, przywracanie, Windows Server (VM); pełny stos nieuruchomiony | 70 |
| 5. Administrator Studio – SERVER CONFIGURATION | wszystkie funkcje ze specyfikacji + kreator; testy UI 38/38 | 90 |
| 6. Aktualizacja aplikacji, synchronizacja, kolejka, duplikaty | Operacje i Windows – gotowe; Android 4.1 – kod, nieskompilowany | 60 |
| 7. Zachowanie funkcji | regresja: wszystkie dotychczasowe testy przechodzą | 95 |
| 8. Bezpieczeństwo i RODO | RLS, brak sekretów w klientach i bazie, audyt, retencja, telemetria domyślnie wyłączona | 85 |
| 9. START_RENGER.exe (11 kroków), QR do APK | zbudowany; nieprzetestowany na Windows; APK brak | 65 |
| 10. Testy | automatyczne: 257 SQL, 16 integracyjnych, 12 skryptów, 13 poczty, 104 UI, 4 dymne; fizyczne – do wykonania | 55 |
| 11. Kompilacja i podpisy | Windows x64 + ia32 + START + SHA-256 + raporty; podpis TESTOWY; APK ARM64 – brak (B9) | 60 |
| 12. Dokumentacja PDF + filmy | 11 PDF; film demonstracyjny (atrapa serwera) – brak nagrań z instalacji | 75 |
| 13. Pakiet końcowy | `RENGER_SK_NEXILIS_USB_RC_1.3_ENTERPRISE.zip` (struktura ze specyfikacji) | 90 |
| **Razem RC 1.3 (średnia)** | | **≈ 78** |

Blokady RC 1.3: B1–B9 jak niżej + **B11** brak dostępu do rejestrów obrazów kontenerów w środowisku kompilacji (pełny stos Self-Hosted uruchamia informatyk), **B12** brak maszyny Windows do testu instalatorów.


Ostatnia aktualizacja: 2026-12-20 (sesja 4 Enterprise)

## Procent ukończenia (ostrożnie – atrapy i nieprzetestowany kod nie liczą się jako gotowe)
| Obszar | Waga | Postęp | Wkład |
|---|---:|---:|---:|
| Administrator Studio | 15 | 65% | 9,8 |
| Infrastruktura (Supabase SK Nexilis, offline) | 12 | 50% | 6,0 |
| RENGER NFC Patrol (Android) | 12 | 45% | 5,4 |
| RENGER Ochrona | 12 | 65% | 7,8 |
| RENGER Manager | 8 | 55% | 4,4 |
| RENGER Manager Online | 8 | 55% | 4,4 |
| Testy i odbiór | 10 | 35% | 3,5 |
| Instalatory (START.exe, Setup.exe, APK, QR) | 8 | 55% | 4,4 |
| Filmy instruktażowe | 5 | 45% | 2,2 |
| Dokumentacja | 6 | 60% | 3,6 |
| Paczka ZIP | 4 | 80% | 3,2 |
| **Razem** | **100** | | **≈ 55%** |

**Metoda ważenia:** wagi odzwierciedlają priorytet i pracochłonność ze specyfikacji (Administrator Studio najwyższy priorytet). Procent obszaru = udział funkcji ze specyfikacji, które są zaimplementowane **i** mają test automatyczny; funkcje istniejące, ale niezweryfikowane w tej sesji, liczone w połowie. Całość = Σ(waga × postęp).

## Rozróżnienie stanu funkcji
### Istniejące (zastane, zachowane, nieprzetestowane w tej sesji)
- Manager: logowanie Supabase, odzyskiwanie hasła, patrole, zgłoszenia, pojazdy, zdjęcia, awizacje ze statusami kontroli tablic, raporty, licencje, użytkownicy firm, Google Drive (RENGER-ADMI `awizacje-ochrona`).
- NFC Patrol 3.2.0: patrol NFC, OCR tablic, porównanie z awizacjami, alert, zgoda na zdjęcie, zgłoszenia, raporty, launcher, stan internetu (renger-2.0. `awizacje-tablice`).
### Dodane w tej sesji
- Migracja `20261220_0001_core_auth_rbac.sql`: role, zaproszenia na zweryfikowane domeny, 2FA (aal2 + świeże TOTP dla operacji krytycznych), ochrona ostatniego Super Admina, audyt tylko do dopisywania, powiadomienia o zmianach uprawnień, kontrola sesji, urządzenia z limitem 2 telefonów i blokadą zgubionych, konfiguracja z historią i blokadą sekretów, zatwierdzeni nadawcy, odzyskiwanie dostępu (reset 2FA przez drugiego Super Admina), bootstrap pierwszego Super Admina tylko przez właściciela projektu.
- Funkcje Edge: `admin-invite`, `admin-mfa-reset`.
- Administrator Studio (`enterprise/manager-online/admin-studio/index.html`): ekran „SK NEXILIS POLAND / Witaj, Adam! / RENGER ADMINISTRATOR STUDIO / By CCTVG”, logowanie + wymuszone 2FA TOTP, pulpit, użytkownicy i role, zaproszenia, urządzenia, domeny i nadawcy, konfiguracja modułów, audyt, własne 2FA, powiadomienia Realtime; widok telefonu i laptopa.
- Build Windows przełączony na 32-bit (ia32); CI testów Enterprise.
- Kopie zapasowe źródeł wszystkich repozytoriów (`backups/2026-12-20`, SHA256).
### Dodane w sesji 2
- Migracja 0002 (baza operacyjna) i 0003 (Storage, pg_cron) – patrz CHANGELOG.
- Administrator Studio: Kreator, Kopie zapasowe, Diagnostyka; funkcja Edge `admin-backup`.
- „RENGER Operacje” (`enterprise/manager-online/operacje`): Manager Online (Super Admin, Komendant) + Ochrona: pulpit, brama i kontrola tablic z sygnałem, wjazd/wyjazd, pojazdy na terenie, awizacje ręczne i uzupełnianie, alarmy pożarowe z raportem PDF, książka służby, klucze, patrole i incydenty, polecenia (z szablonów, statusy, historia, konflikt wersji), procedury (projekt, PDF, publikacja, potwierdzenia), kanał łączności, SOS; Realtime + odświeżanie co 15 s; kolejka offline z deduplikacją; stan połączenia i ostatniej synchronizacji.
- Programy Windows 32-bit (Electron 33, ia32): RENGER_OCHRONA_Setup.exe, RENGER_MANAGER_Setup.exe, KONFIGURATOR_SERWERA_Setup.exe oraz START.exe (wybór komponentów, uruchamiany ręcznie). Budowane `enterprise/desktop/build-windows.sh` bez Wine i bez GitHub Actions. **Niepodpisane cyfrowo.**
### Dodane w sesji 3
- Moduł poczty: migracja 0004 (`sk_intake_email` – decyzja w bazie: zatwierdzony nadawca, SPF/DKIM/DMARC ze zgodnością domeny, deduplikacja Message-ID, awizacja z e-maila z oznaczeniem „uzupełnij”, powiadomienia ochrony), funkcja Edge `mail-intake` (IMAP, zaufany authserv-id, parser awizacji PL z formatem starego programu, załączniki PDF), harmonogram co minutę, w Studio test połączenia / odbierz teraz / rejestr poczty, w Operacjach nadawca i PDF przy awizacji, `docs/KONFIGURACJA_POCZTY.md`.
### Dodane w sesji 4
- NFC Patrol 4.0 (Android, `enterprise/android`) na schemacie sk_* – kod gotowy, nieskompilowany (B9); workflow APK.
- Migracja 0005 (zakończenie służby, ostatnia synchronizacja, APK w Storage); Studio: APK + czasowy link + QR (zweryfikowany dekoderem).
- Manager: Raporty (7 zakresów, statystyki, PDF, CSV).
- Filmy 02, 03, 04: MP4 Full HD, napisy PL wbudowane i .srt, tekst lektora (nagrania demonstracyjne: rzeczywista aplikacja, dane fikcyjne, serwer testowy; bez głosu – B10; długość 1:46–3:04, krócej niż w specyfikacji). Film 01: scenariusz, napisy, tekst lektora.
- Dokumentacja: Word dla Adama, PDF dla ochrony, Komendanta, administratorów, licencja.
- Paczka CCTVG_SK_NEXILIS_FINAL.zip (USB Edition) z SHA256.
### Naprawione
- Sesja 3: brak nagłówka DMARC przepuszczał niezweryfikowaną wiadomość (NULL) – znalezione testem 06, naprawione.
- Sesja 2: autoryzacja statusu polecenia przy NULL (znalezione testem), wykonywanie funkcji przez rolę anonimową, puste daty w nowej awizacji (znalezione testem UI), lista pojazdów na terenie po wyjeździe.
### Przetestowane (automatycznie)
- 169/169 testów SQL (57 Auth/RLS + 95 operacje + 17 poczta) na PostgreSQL 16 z atrapą Supabase Auth.
- 13 testów jednostkowych parsera i weryfikacji poczty + test integracyjny: lokalny serwer IMAP → mail-intake → PostgreSQL (podrobiony nagłówek odrzucony, obcy nadawca odrzucony, duplikat pominięty, PDF zapisany, ponowny przebieg pusty).
- 38/38 testów UI Administrator Studio, 26/26 testów UI RENGER Operacje (Playwright, atrapa backendu).
- `deno check` funkcji Edge – OK. Test dymny programów Electron (Linux, sieć zablokowana) – OK.
### Oczekujące na integrację / dostęp
- Wdrożenie w prawdziwym projekcie Supabase SK Nexilis (blokada B1), test funkcji Edge i e-maili zaproszeń.
- Uruchomienie instalatorów na czystym Windows 32/64-bit (B7).
- Odbiór awizacji e-mail – kod gotowy i przetestowany lokalnie; uruchomienie wymaga skrzynki i danych serwera SK Nexilis (B2). Microsoft 365 (OAuth) nieobsługiwany w tej wersji.

## Blokady
- **B1** Brak projektu Supabase należącego do SK Nexilis – migracje i instrukcja gotowe (`docs/WDROZENIE_SUPABASE.md`); projekt musi założyć uprawniona osoba SK Nexilis.
- **B2** Dane serwera poczty SK Nexilis (IMAP/SMTP lub API) – potrzebne do awizacji e-mail.
- **B3** Domena służbowa do zaproszeń i wskazanie drugiego Super Administratora przez kierownictwo.
- **B4** Zgoda na oficjalne logo SK Nexilis (do tego czasu znak „R”).
- **B5** Kamery IP/ANPR – weryfikacja infrastruktury na terenie zakładu.
- **B6** Certyfikat podpisu kodu Windows i klucz podpisu APK (bez nich instalatory oznaczone jako niepodpisane).
- **B7** Testy fizyczne: dwa telefony Android z NFC, tagi, czysty Windows 32/64-bit.
- **B9** GitHub Actions w prywatnym repo nie startuje: „recent account payments have failed or your spending limit needs to be increased” (2026-12-20). Do czasu uregulowania w GitHub → Settings → Billing nie powstanie instalator 32-bit ani testy w chmurze. Testy lokalne przechodzą.
- **B8** Źródła Androida leżą w **publicznym** repo `renger-2.0.` – zalecane ustawienie go jako prywatnego (decyzja właściciela).

## Pozostałe zadania (kolejność ze specyfikacji)
Patrz `TODO.md`.

## Szacunek czasu (ostrożny)
Około 10–15 dalszych sesji pracy Claude dla części programistycznej i dokumentacji, plus testy fizyczne na terenie zakładu po usunięciu blokad B1–B7. Filmy MP4 możliwe dopiero po wdrożeniu działających aplikacji.
