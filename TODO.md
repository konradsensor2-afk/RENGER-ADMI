# TODO – kolejność wg specyfikacji

## RC 1.6
- [x] Serwer na zwykłym Windows, login bez e-maila, posterunki i grafik, zawartość paki, Manager APK
- [ ] Próba na prawdziwym Windows, telefonach, Gmailu i w sieci firmy
- [ ] Stały klucz podpisu Android (decyzja właściciela)

## RC 1.3 Enterprise Multi-Server Edition
- [x] Kopia zapasowa przed RC 1.3, analiza 394c59f vs repozytorium
- [x] Migracja 0006: profil serwera, magazyny, 11 kategorii, indeks SHA-256, migracje, retencja, kopie, eksport/import
- [x] storage-gateway (S3, R2, Azure Blob, NAS/SMB i dysk przez Storage Agent, Supabase) + testy integracyjne
- [x] Pakiet Supabase Self-Hosted: compose, HTTPS, instalacja, kopie, przywracanie, aktualizacja, offline
- [x] Administrator Studio: SERVER CONFIGURATION + kreator
- [x] Windows x64 + ia32: Manager, Ochrona, Administrator Studio, Server Configuration, START_RENGER.exe, diagnostyka.ps1
- [x] Operacje i NFC Patrol: pliki przez gateway (zgodność wstecz)
- [x] 11 instrukcji PDF, film demonstracyjny, paczka USB RC 1.3
- [x] APK ARM64 zbudowany w GitHub Actions (analiza bez błędów, podpis debug) – gałąź apk-rc13
- [ ] Test APK na telefonie z NFC
- [ ] Odbiór u klienta: pełny stos Self-Hosted na VM, NAS SMB, S3/R2/Azure na kontach SK Nexilis, instalatory na Windows (lista w paczce)
- [ ] Certyfikat podpisywania kodu (OV/EV) i klucz APK (B6) – ponowny podpis
- [ ] Nagrania z rzeczywistej instalacji (po odbiorze)
- [ ] Archiwum rekordów bazy (eksport kategorii „records” do magazynu archiwum) – trasa zapisuje wybór, eksport do zrobienia


Legenda: [x] zrobione i przetestowane · [~] częściowo · [ ] do zrobienia · (B#) blokada

## 1. Analiza i kopie
- [x] Analiza 4 repozytoriów, ustalenie aktualnych wersji (ARCHITEKTURA.md)
- [x] Migawki źródeł + SHA256 (`backups/2026-12-20`)
- [x] Pliki ciągłości pracy

## 2. Administrator Studio + fundament Auth/RLS (NAJWYŻSZY PRIORYTET)
- [x] Role, zaproszenia, 2FA, ostatni Super Admin, audyt, powiadomienia, sesje, odzyskiwanie dostępu, urządzenia, nadawcy, konfiguracja
- [x] Panel web: logowanie, 2FA, pulpit, użytkownicy, zaproszenia, urządzenia, poczta, konfiguracja, audyt, moje 2FA
- [ ] Wdrożenie w projekcie SK Nexilis + test e-maila zaproszenia i resetu 2FA na żywo (B1, B3)
- [x] Kopie zapasowe: kopia danych (funkcja Edge), lista, pobieranie, eksport/przywracanie konfiguracji (test przywracania konfiguracji w SQL)
- [x] Diagnostyka: baza, schemat, zegar, Realtime, funkcje Edge, kopie, urządzenia, alarmy, SOS, polecenia
- [x] Kreator: kategorie, formularze, szablony poleceń i raportów, punkty NFC, trasy, harmonogram obchodów, klucze
- [ ] Personalizacja interfejsu (kolory, układ, moduły widoczne dla ról) na bazie `ui.*`
- [ ] Aktualizacje: podpisany manifest wersji, rollback do poprzedniej wersji (Windows i APK)
- [ ] Konfiguracja kamer/ANPR/NFC/tras/procedur w Studio (po migracji 0002)
- [ ] „Zmiany kodu przez przekazane narzędzia” – dokumentacja przekazania repozytorium i CI
- [ ] Osadzenie Studio w programie Electron (zakładka) i w Manager Online

## 3. Infrastruktura
- [x] Migracja 0002: punkty NFC, trasy, harmonogramy, patrole, skany, incydenty, awizacje, ruch pojazdów, alarmy pożarowe, polecenia + statusy, procedury + wersje + potwierdzenia, książka służby, klucze, Storage z RLS
- [x] Testy RLS 0002 (Komendant vs ochrona vs patrol) – 90/90
- [x] Migracja 0003: Storage (prywatne kosze) + pg_cron (do sprawdzenia po wdrożeniu)
- [ ] Ścieżka migracji danych ze starego `renger_*` (opcjonalnie, decyzja właściciela)
- [ ] Kopie zapasowe bazy (PITR/pg_dump) – instrukcja

## 4. NFC Patrol (Android)
- [ ] Przeniesienie źródeł 3.2.0 do prywatnego repo, przełączenie na projekt SK Nexilis, indywidualne konta, rejestracja urządzenia (`sk_register_device`, heartbeat)
- [ ] Offline: zaszyfrowana baza lokalna, kolejka, deduplikacja, konflikty; widoczny stan synchronizacji
- [ ] Polecenia (odbiór/wykonanie), procedury offline, SOS, komunikacja

## 5–7. Ochrona, Manager, Manager Online
- [x] „RENGER Operacje” (Manager Online + Ochrona) na schemacie sk_*: role, brama, awizacje, alarmy, książka, klucze, patrole, polecenia, procedury, łączność, SOS, offline
- [x] Moduł poczty (IMAP): nadawcy + SPF/DKIM/DMARC, parser, PDF, needs_review, test połączenia, harmonogram
- [ ] Poczta Microsoft 365 (Graph/OAuth) – jeśli SK Nexilis używa M365
- [x] Manager: Raporty (7 zakresów, statystyki, PDF, CSV)
- [ ] Wysyłka e-maili z Managera (SMTP/API dostawcy) – polecenia i raporty do osób spoza systemu
- [ ] Manager: grafik służb
- [x] NFC Patrol 4.0 na schemacie sk_* – kod w `enterprise/android` (nieskompilowany, B9)
- [ ] Ochrona: poczta IMAP/SMTP w funkcji serwera, weryfikacja nadawcy (SPF/DKIM), awizacje, sygnał, wjazd/wyjazd, książka służby, alarmy pożarowe, PDF
- [ ] Manager: polecenia ze statusami, procedury z wersjonowaniem, statystyki, raporty PDF
- [ ] Manager Online: rola Komendanta (ograniczony nadzór), responsywność

## 8–12. Testy, instalatory (32-bit), filmy, dokumentacja, ZIP
- [ ] Testy fizyczne (B7), raporty
- [x] START.exe + RENGER_OCHRONA / RENGER_MANAGER / KONFIGURATOR_SERWERA_Setup.exe (32-bit, niepodpisane) – `enterprise/desktop/build-windows.sh`
- [x] QR_ANDROID.png do zabezpieczonego pobrania: Studio → Aplikacja Android (czasowy link z prywatnego magazynu, QR zweryfikowany dekoderem)
- [ ] RENGER_ANDROID.apk – zbudować w GitHub Actions po odblokowaniu (B9); podpisy cyfrowe (B6)
- [ ] Test instalatorów na czystym Windows (B7)
- [x] Filmy 02–04 (MP4 demonstracyjne, napisy PL) + film 01: scenariusz; skrypt nagrań `enterprise/filmy/nagraj.py`
- [ ] Głos lektora (B10) i nagrania z wdrożenia u SK Nexilis; film 01 po zbudowaniu APK
- [x] Dokumentacja Word/PDF dla Adama, ochrony, Komendanta, administratorów, licencja (`enterprise/dokumentacja/generuj.js`)
- [x] CCTVG_SK_NEXILIS_FINAL.zip + SHA256 (`enterprise/paczka/zbuduj_paczke.sh`)
