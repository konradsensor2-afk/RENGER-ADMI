# Kopia zapasowa przed RC 1.3 (2026-12-20)

- `ARCHIWUM_WEJSCIOWE.sha256` – suma archiwum `RENGER_kod_zrodlowy_394c59f.zip` przekazanego przez właściciela.
- `MIGAWKA_394c59f_PLIKI.sha256` – sumy SHA256 każdego pliku z archiwum (commit 394c59f).
- `BAZA_GIT.txt` – commit gałęzi `sk-nexilis-enterprise`, od którego odbito `sk-nexilis-rc13` (f84961d = 394c59f + poprawka skryptu paczki).

Samo archiwum jest w paczce USB w `10_BACKUP/` (poza gitem, żeby nie powiększać repozytorium).
Weryfikacja: archiwum różni się od f84961d wyłącznie plikiem `enterprise/paczka/zbuduj_paczke.sh`.
