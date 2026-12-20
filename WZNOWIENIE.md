# WZNOWIENIE PRACY

**Ostatnio zakończone (2026-12-20, sesja 1):** fundament Auth/RLS + Administrator Studio (rdzeń), testy 57/57 SQL i 22/22 UI, dokumentacja ciągłości, build 32-bit.

**Następne zadanie:** TODO.md → sekcja 2 → „Kopie zapasowe i odtwarzanie” w Administrator Studio, potem „Diagnostyka”, potem migracja 0002 (infrastruktura operacyjna).

## Jak wznowić
1. Sklonuj prywatne repo `konradsensor2-afk/RENGER-ADMI`, gałąź `sk-nexilis-enterprise`.
2. Przeczytaj CLAUDE.md → POSTEP_PRAC.md → TODO.md.
3. Uruchom testy, aby potwierdzić stan wyjściowy:
   - lokalny PostgreSQL 16: `PGHOST=… PGUSER=postgres bash enterprise/supabase/tests/run_tests.sh`
   - `python3 -I enterprise/manager-online/tests/test_admin_studio_ui.py`
4. Kontynuuj od „Następne zadanie”. Po zakończeniu: testy → aktualizacja plików → commit → push.

Polecenie dla Claude: „Kontynuuj projekt SK Nexilis Renger zgodnie z CLAUDE.md i POSTEP_PRAC.md od ostatniego niezakończonego zadania”.
