# TODO – kolejność wg specyfikacji

Legenda: [x] zrobione i przetestowane · [~] częściowo · [ ] do zrobienia · (B#) blokada

## 1. Analiza i kopie
- [x] Analiza 4 repozytoriów, ustalenie aktualnych wersji (ARCHITEKTURA.md)
- [x] Migawki źródeł + SHA256 (`backups/2026-12-20`)
- [x] Pliki ciągłości pracy

## 2. Administrator Studio + fundament Auth/RLS (NAJWYŻSZY PRIORYTET)
- [x] Role, zaproszenia, 2FA, ostatni Super Admin, audyt, powiadomienia, sesje, odzyskiwanie dostępu, urządzenia, nadawcy, konfiguracja
- [x] Panel web: logowanie, 2FA, pulpit, użytkownicy, zaproszenia, urządzenia, poczta, konfiguracja, audyt, moje 2FA
- [ ] Wdrożenie w projekcie SK Nexilis + test e-maila zaproszenia i resetu 2FA na żywo (B1, B3)
- [ ] **NASTĘPNE:** Kopie zapasowe i odtwarzanie: eksport danych (funkcja Edge + harmonogram), lista kopii, procedura odtworzenia, test odtworzenia
- [ ] Diagnostyka: stan bazy, Realtime, funkcji Edge, ostatnie synchronizacje urządzeń, wersje aplikacji
- [ ] Kreator: kategorie zdarzeń, pola formularzy, szablony poleceń, szablony raportów, harmonogramy (tabele + UI)
- [ ] Personalizacja interfejsu (kolory, układ, moduły widoczne dla ról) na bazie `ui.*`
- [ ] Aktualizacje: podpisany manifest wersji, rollback do poprzedniej wersji (Windows i APK)
- [ ] Konfiguracja kamer/ANPR/NFC/tras/procedur w Studio (po migracji 0002)
- [ ] „Zmiany kodu przez przekazane narzędzia” – dokumentacja przekazania repozytorium i CI
- [ ] Osadzenie Studio w programie Electron (zakładka) i w Manager Online

## 3. Infrastruktura
- [ ] Migracja 0002: punkty NFC, trasy, harmonogramy, patrole, skany, incydenty, awizacje, ruch pojazdów, alarmy pożarowe, polecenia + statusy, procedury + wersje + potwierdzenia, książka służby, klucze, Storage z RLS
- [ ] Testy RLS 0002 (Komendant vs ochrona vs patrol)
- [ ] Ścieżka migracji danych ze starego `renger_*` (opcjonalnie, decyzja właściciela)
- [ ] Kopie zapasowe bazy (PITR/pg_dump) – instrukcja

## 4. NFC Patrol (Android)
- [ ] Przeniesienie źródeł 3.2.0 do prywatnego repo, przełączenie na projekt SK Nexilis, indywidualne konta, rejestracja urządzenia (`sk_register_device`, heartbeat)
- [ ] Offline: zaszyfrowana baza lokalna, kolejka, deduplikacja, konflikty; widoczny stan synchronizacji
- [ ] Polecenia (odbiór/wykonanie), procedury offline, SOS, komunikacja

## 5–7. Ochrona, Manager, Manager Online
- [ ] Ochrona: poczta IMAP/SMTP w funkcji serwera, weryfikacja nadawcy (SPF/DKIM), awizacje, sygnał, wjazd/wyjazd, książka służby, alarmy pożarowe, PDF
- [ ] Manager: polecenia ze statusami, procedury z wersjonowaniem, statystyki, raporty PDF
- [ ] Manager Online: rola Komendanta (ograniczony nadzór), responsywność

## 8–12. Testy, instalatory (32-bit), filmy, dokumentacja, ZIP
- [ ] Testy fizyczne (B7), raporty
- [ ] START.exe + instalatory komponentów, APK + QR do zabezpieczonego pobrania (B6)
- [ ] Filmy lub scenariusze + skrypty nagrań
- [ ] Dokumentacja Word/PDF dla Adama, ochrony, Komendanta, administratorów, licencja
- [ ] CCTVG_SK_NEXILIS_FINAL.zip + SHA256
