# TESTY

## Automatyczne
| Data | Zakres | Narzędzie | Wynik | Dowód |
|---|---|---|---|---|
| 2026-12-20 | Migracja 0001: role, 2FA, zaproszenia, ostatni Super Admin, audyt, sesje, urządzenia (limit 2 telefonów, zgubiony), konfiguracja bez sekretów, reset 2FA, anon | PostgreSQL 16 + atrapa Supabase Auth (`enterprise/supabase/tests`) | **57/57 OK** | `bash enterprise/supabase/tests/run_tests.sh` |
| 2026-12-20 | Administrator Studio: konfiguracja (odrzucenie klucza serwisowego), logowanie, 2FA, powitanie, zmiana roli z potwierdzeniem, zaproszenie, wszystkie sekcje, widok telefonu, Komendant bez dostępu, wymuszenie 2FA | Playwright + atrapa supabase-js (`enterprise/manager-online/tests`) | **22/22 OK** | zrzuty w `enterprise/manager-online/tests/zrzuty/` |
| 2026-12-20 | CI GitHub Actions (testy + instalator 32-bit) | GitHub Actions | **nie uruchomione** – blokada płatności konta GitHub (B9) | run 50587483532, 50587483496 |
| – | Składnia JS panelu | `node --check` | OK | – |

Uwaga: testy interfejsu używają atrapy backendu – sprawdzają działanie ekranu, nie serwera. Uprawnienia serwerowe sprawdzają testy SQL. Atrapa Supabase Auth odtwarza `auth.uid()`, `auth.jwt()` (aal, amr, iat) – zachowanie prawdziwego Supabase trzeba potwierdzić po wdrożeniu (B1).

## Do wykonania po wdrożeniu (projekt SK Nexilis)
- [ ] Migracje na prawdziwym Supabase (SQL Editor / `supabase db push`), `get_advisors` bez błędów bezpieczeństwa
- [ ] E-mail zaproszenia dochodzi, rola nadana z zaproszenia, konto bez zaproszenia zablokowane
- [ ] TOTP: włączenie, logowanie, ponowne potwierdzenie operacji krytycznej
- [ ] Reset 2FA przez drugiego Super Admina (funkcja `admin-mfa-reset`)
- [ ] „Wyloguj wszędzie” – drugi telefon traci dostęp po odświeżeniu tokenu

## Fizyczne (teren zakładu) – nie wykonane
- [ ] Czysty Windows (32-bit i 64-bit), instalacja z pendrive
- [ ] Dwa telefony Android: rejestracja, aktywacja, zgubienie i blokada
- [ ] NFC na rzeczywistych tagach, ANPR w świetle dziennym i nocnym
- [ ] Awizacje e-mail od zatwierdzonego i niezatwierdzonego nadawcy
- [ ] Offline → synchronizacja, konflikty
- [ ] Alarmy pożarowe (rejestracja, powiadomienia; bez sterowania SSP)
