# WZNOWIENIE PRACY

**Ostatnio zakończone (2026-12-22, RC 1.5, gałąź `sk-nexilis-rc15`):** patrz CHANGELOG.md.

**Wgrane na żywo (2026-12-22):** migracja 0011 na Supabase CCTVG (za zgodą właściciela), funkcje `admin-konta` v2 i `start-konfiguracji` v1.
Klucza startowego NIE utworzono: właściciel wchodzi do Server Configuration istniejącym kontem Super Administratora (e-mail, hasło, 2FA przy pierwszym logowaniu).
Migracje 0010 i 0012 są wyłącznie dla serwera firmowego. Adresu serwera jeszcze nie wpisano.

**Następne zadanie:** uruchomić pakiet `03_SERVER` na serwerze firmowym (publiczny certyfikat HTTPS), wpisać jego adres w Server Configuration → Ludzie i serwer,
sprawdzić na żywo most logowania, kontrolę paki na dwóch telefonach oraz odczyt prawdziwego e-maila z formularzem.

Testy i budowanie: CLAUDE.md. APK buduje GitHub Actions (gałąź `apk-rc15`).
