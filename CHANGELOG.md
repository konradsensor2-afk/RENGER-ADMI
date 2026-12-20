# CHANGELOG – RENGER SECURITY ENTERPRISE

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
