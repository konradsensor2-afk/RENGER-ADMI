# WZNOWIENIE PRACY

**Ostatnio zakończone (2026-12-20, sesja 2):** baza operacyjna 0002/0003, Kreator/Kopie/Diagnostyka w Studio, RENGER Operacje (Manager Online + Ochrona), instalatory Windows 32-bit i START.exe. Testy: 148 SQL, 55 UI, test dymny Electron.

**Następne zadanie:** TODO.md → sekcja 5–7 → „Moduł poczty” (odbiór awizacji e-mail z weryfikacją nadawcy). Potem NFC Patrol na schemacie sk_* i APK.

Budowanie instalatorów: `cd enterprise/desktop && npm install && ./build-windows.sh` (wynik w `dist/out`, poza gitem).

## Jak wznowić
1. Sklonuj prywatne repo `konradsensor2-afk/RENGER-ADMI`, gałąź `sk-nexilis-enterprise`.
2. Przeczytaj CLAUDE.md → POSTEP_PRAC.md → TODO.md.
3. Uruchom testy, aby potwierdzić stan wyjściowy:
   - lokalny PostgreSQL 16: `PGHOST=… PGUSER=postgres bash enterprise/supabase/tests/run_tests.sh`
   - `python3 -I enterprise/manager-online/tests/test_admin_studio_ui.py`
4. Kontynuuj od „Następne zadanie”. Po zakończeniu: testy → aktualizacja plików → commit → push.

Polecenie dla Claude: „Kontynuuj projekt SK Nexilis Renger zgodnie z CLAUDE.md i POSTEP_PRAC.md od ostatniego niezakończonego zadania”.
