# WZNOWIENIE PRACY

**Ostatnio zakończone (2026-12-20, sesja 3):** moduł poczty (0004, mail-intake, Studio, Operacje, instrukcja). Testy: 165 SQL, 14 Deno (w tym integracja IMAP), 58 UI.

**Następne zadanie:** TODO.md → 5–7 → wysyłka e-maili z Managera (SMTP/API), potem Manager: statystyki i raporty PDF zbiorcze; potem NFC Patrol na schemacie sk_* (wymaga budowania Flutter – GitHub Actions zablokowane, B9).

Budowanie instalatorów: `cd enterprise/desktop && npm install && ./build-windows.sh` (wynik w `dist/out`, poza gitem).

## Jak wznowić
1. Sklonuj prywatne repo `konradsensor2-afk/RENGER-ADMI`, gałąź `sk-nexilis-enterprise`.
2. Przeczytaj CLAUDE.md → POSTEP_PRAC.md → TODO.md.
3. Uruchom testy, aby potwierdzić stan wyjściowy:
   - lokalny PostgreSQL 16: `PGHOST=… PGUSER=postgres bash enterprise/supabase/tests/run_tests.sh`
   - `python3 -I enterprise/manager-online/tests/test_admin_studio_ui.py`
4. Kontynuuj od „Następne zadanie”. Po zakończeniu: testy → aktualizacja plików → commit → push.

Polecenie dla Claude: „Kontynuuj projekt SK Nexilis Renger zgodnie z CLAUDE.md i POSTEP_PRAC.md od ostatniego niezakończonego zadania”.
