# WZNOWIENIE PRACY

**Ostatnio zakończone (2026-12-26, RC 1.6.2, gałąź `korekta-32bit-konta-testowe`, odbita od `ochrona-android`):** tylko 32-bit, konto startowe, prosty instalator z Upgraderem – patrz CHANGELOG.md.
**Następne zadanie:** próba na prawdziwym Windows; dodać program RENGER (`cctvg-renger`) w panelu Upgradera i w licencjach; konto startowe w serwerze na telefonie (`android-serwer`).

**Ostatnio zakończone (2026-12-22, RC 1.6, gałąź `sk-nexilis-rc15`):** patrz CHANGELOG.md i TESTY.md.
Migracje 0013 i 0014 są tylko dla serwera firmowego. Instalatory: `enterprise/desktop/build-osobne.sh 32|64`. Oba APK buduje GitHub Actions (gałąź `apk-rc16`, adresy w kodach QR).

**Następne zadanie:** próba u właściciela na prawdziwym Windows, telefonach i Gmailu. Czeka decyzja właściciela: stały klucz podpisu Android (bez niego każdą aktualizację trzeba poprzedzić odinstalowaniem).

## Wcześniej
**Ostatnio zakończone (2026-12-22, RC 1.5, gałąź `sk-nexilis-rc15`):** patrz CHANGELOG.md.

**Wgrane na żywo (2026-12-22):** migracja 0011 na Supabase CCTVG (za zgodą właściciela), funkcje `admin-konta` v2 i `start-konfiguracji` v1.
Klucza startowego NIE utworzono: właściciel wchodzi do Server Configuration istniejącym kontem Super Administratora (e-mail, hasło, 2FA przy pierwszym logowaniu).
Migracje 0010 i 0012 są wyłącznie dla serwera firmowego. Adresu serwera jeszcze nie wpisano.

**Następne zadanie:** uruchomić pakiet `03_SERVER` na serwerze firmowym (publiczny certyfikat HTTPS), wpisać jego adres w Server Configuration → Ludzie i serwer,
sprawdzić na żywo most logowania, kontrolę paki na dwóch telefonach oraz odczyt prawdziwego e-maila z formularzem.

Testy i budowanie: CLAUDE.md. APK buduje GitHub Actions (gałąź `apk-rc15`).
