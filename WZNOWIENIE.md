# WZNOWIENIE PRACY

**Ostatnio zakończone (2026-12-20, RC 1.3 Enterprise Multi-Server Edition, gałąź `sk-nexilis-rc13`):**
migracja 0006 (infrastruktura, magazyny, trasy, retencja, migracje), storage-gateway + RENGER Storage Agent,
pakiet Supabase Self-Hosted (`enterprise/server`), zakładka SERVER CONFIGURATION z kreatorem, programy Windows x64+ia32
(Manager, Ochrona, Administrator Studio, Server Configuration, START_RENGER.exe), 11 instrukcji PDF, film demonstracyjny,
paczka `RENGER_SK_NEXILIS_USB_RC_1.3_ENTERPRISE.zip`.

**Następne zadanie:** po odblokowaniu GitHub Actions (B9) – zbudować APK ARM64 i poprawić błędy `flutter analyze`;
odbiór serwera własnego na VM u klienta (lista `enterprise/paczka/rc13/TESTY_DO_WYKONANIA_U_KLIENTA.md`);
potem z TODO: wysyłka e-maili SMTP z Managera, grafik służb, Microsoft 365.

## Jak wznowić
1. Sklonuj `konradsensor2-afk/RENGER-ADMI`, gałąź `sk-nexilis-rc13`.
2. Przeczytaj CLAUDE.md → POSTEP_PRAC.md → TODO.md.
3. Testy: patrz CLAUDE.md „Po każdym zadaniu”.
4. Budowanie: `cd enterprise/desktop && npm ci && ./build-windows.sh && ./podpisz_testowo.sh`; paczka: `enterprise/paczka/zbuduj_paczke_rc13.sh`.

Polecenie dla Claude: „Kontynuuj projekt SK Nexilis Renger zgodnie z CLAUDE.md i POSTEP_PRAC.md od ostatniego niezakończonego zadania”.
