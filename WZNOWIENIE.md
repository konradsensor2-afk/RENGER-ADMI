# WZNOWIENIE PRACY

**Ostatnio zakończone (2026-12-20, sesja 4):** NFC Patrol 4.0 (kod), APK+QR, Raporty, filmy 02–04, dokumentacja Word/PDF, paczka ZIP. Testy: 169 SQL, 14 Deno, 64 UI, test dymny Windows.

**Następne zadanie:** po odblokowaniu GitHub Actions – zbudować APK (`android-enterprise.yml`), poprawić błędy kompilacji, nagrać film 01; potem wysyłka e-maili SMTP z Managera, grafik służb, zdjęcie przy poleceniu. Paczka: `enterprise/paczka/zbuduj_paczke.sh`.

Budowanie instalatorów: `cd enterprise/desktop && npm install && ./build-windows.sh` (wynik w `dist/out`, poza gitem).

## Jak wznowić
1. Sklonuj prywatne repo `konradsensor2-afk/RENGER-ADMI`, gałąź `sk-nexilis-enterprise`.
2. Przeczytaj CLAUDE.md → POSTEP_PRAC.md → TODO.md.
3. Uruchom testy, aby potwierdzić stan wyjściowy:
   - lokalny PostgreSQL 16: `PGHOST=… PGUSER=postgres bash enterprise/supabase/tests/run_tests.sh`
   - `python3 -I enterprise/manager-online/tests/test_admin_studio_ui.py`
4. Kontynuuj od „Następne zadanie”. Po zakończeniu: testy → aktualizacja plików → commit → push.

Polecenie dla Claude: „Kontynuuj projekt SK Nexilis Renger zgodnie z CLAUDE.md i POSTEP_PRAC.md od ostatniego niezakończonego zadania”.
