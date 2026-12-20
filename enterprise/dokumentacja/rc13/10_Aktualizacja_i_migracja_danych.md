# Aktualizacja oprogramowania i migracja danych

## Aktualizacja RENGER na serwerze własnym
```
sudo ./scripts/aktualizuj.sh
```
Kopia zapasowa → kopia poprzedniej wersji modułów (`renger.poprzednia.*`) → nowe pliki → migracje (z kontrolą SHA-256; zmieniona, już nałożona migracja zatrzymuje proces) → restart funkcji → diagnostyka. Wycofanie: przywróć katalog `renger.poprzednia.*` i kopię bazy.

Wersję Supabase aktualizuje się osobno (oficjalne `supabase-docker/update.sh`, po kopii zapasowej).

## Aktualizacja Supabase Cloud
Nowe migracje w SQL Editor (kolejno), `supabase functions deploy …`.

## Stanowiska i telefony
- Windows: nowy `RENGER_SETUP` nadpisuje programy (ustawienia połączenia zostają). Wersja x64 lub ia32 – jak przy instalacji.
- Android: nowy APK z Administrator Studio (kod QR) – instalacja na istniejącą aplikację (ten sam klucz podpisu).

## Migracja danych między magazynami
Studio → Server Configuration → Miejsca zapisu → nowy magazyn dla kategorii → *Zapisz* (z kodem 2FA). Serwer:
1. kopiuje każdy plik do nowego magazynu,
2. odczytuje go ponownie i porównuje SHA-256,
3. przełącza trasę dopiero, gdy wszystkie pliki są zweryfikowane; przy błędach migracja jest przerywana, a dane nadal czytane ze starego miejsca (historia w *Historia błędów*).
Stare pliki usuwa się ręcznie po odbiorze (po zakończeniu migracji nie są już używane).

## Przeniesienie z Supabase Cloud na serwer własny
1. Serwer własny (dokument 04) z migracjami.
2. Eksport danych: kopia RENGER lub `pg_dump` projektu Cloud (schematy `public`, `auth`) → `pg_restore` na nowym serwerze (informatyk).
3. Pliki: magazyn Supabase Cloud jako źródło, magazyn lokalny jako cel – migracja w Studio.
4. Zmiana adresu serwera w aplikacjach.
