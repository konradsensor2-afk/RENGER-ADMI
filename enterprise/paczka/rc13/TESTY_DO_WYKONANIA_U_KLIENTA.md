# Testy do wykonania u klienta (wymagają infrastruktury SK Nexilis lub urządzeń)

Oznaczenia: [ ] do wykonania. Każdy wynik zapisz z datą i nazwiskiem osoby.

## Serwer własny
- [ ] `instaluj.sh` na czystej VM (Ubuntu 24.04) – wszystkie usługi „healthy” (`sprawdz.sh`)
- [ ] HTTPS: certyfikat zaufany na stanowisku Windows i telefonie (tryb internal – import root CA)
- [ ] Logowanie Super Administratora + 2FA, zaproszenie drugiego Super Administratora (e-mail SMTP)
- [ ] `storage-gateway` w Edge Runtime: test magazynu „Serwer SK Nexilis (dysk lokalny)” w Studio
- [ ] NAS: montowanie SMB 3.1.1, test w Studio, wolne miejsce zgodne z NAS
- [ ] Kopia `renger-backup.timer` o 02:15, przywrócenie na drugiej VM (`przywroc.sh`), porównanie liczby kont/plików
- [ ] Instalacja offline z `obrazy_offline.sh zapisz` (serwer bez internetu)
- [ ] Zadanie `renger-maintenance`: stan magazynów odświeżany co 5 min, retencja usuwa pliki po terminie

## Supabase Cloud / hybryda
- [ ] Migracje 0001–0006 w SQL Editor, wdrożenie 5 funkcji, harmonogram maintenance (pg_cron + pg_net)
- [ ] S3 / R2 / Azure z kluczem o minimalnych uprawnieniach – test w Studio (uprawnienia ✔ = kosz prywatny)
- [ ] Migracja zdjęć incydentów Supabase → NAS: wszystkie pliki zweryfikowane, trasa przełączona

## Windows
- [ ] RENGER_SETUP_x64.exe na Windows 10/11 64-bit, RENGER_SETUP_ia32.exe na 32-bit (x64 odmawia na 32-bit); 4 skróty programów działają niezależnie
- [ ] START_RENGER.exe: 11 kroków, kontrola SHA-256, diagnostyka.ps1 (raport na pulpicie)
- [ ] Manager/Ochrona: PDF procedury zapisany do magazynu z trasy pdf_documents i otwarty ponownie
- [ ] Praca offline Ochrony: odłączenie sieci, wpisy, ponowne połączenie – brak duplikatów

## Android (po zbudowaniu APK – blokada płatności GitHub)
- [ ] Instalacja z kodu QR, rejestracja telefonu, akceptacja w Studio
- [ ] Patrol NFC z prawdziwymi tagami, zgłoszenie ze zdjęciem → plik w magazynie incydentów (np. NAS)
- [ ] ANPR: zdjęcie pojazdu bez zgody NIE jest wysyłane; po zgodzie trafia do magazynu ANPR
- [ ] Tryb samolotowy → zdjęcia w kolejce → po połączeniu jeden plik na serwerze (brak duplikatów)
