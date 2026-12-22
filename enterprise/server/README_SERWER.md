# 03_SERVER – RENGER Server (Supabase Self-Hosted + moduły RENGER) · RC 1.4

**Podział danych:** Supabase CCTVG = konta (e-mail, imię, rola). Ten serwer = awizacje, zdjęcia, patrole, raporty i cała reszta.
**Certyfikat:** telefony z Androidem nie ufają certyfikatowi wewnętrznemu (`--tls internal`). Do pracy z telefonami użyj `--tls letsencrypt` albo publicznego certyfikatu firmy (`--tls own`).
**Wyjście do internetu:** serwer musi łączyć się z `asuczudczefjjrubjxzh.supabase.co:443` (sprawdzenie konta).

Zawartość:
- `supabase-docker/` – oficjalny Supabase Self-Hosted (Apache 2.0, commit 0ceff90, bez zmian)
- `docker-compose.renger.yml` – nakładka RENGER (funkcje serwera, migrator, Storage Agent, zadania okresowe, HTTPS)
- `renger/` – migracje SQL 0001–0010, funkcje serwera, Storage Agent, konfiguracja Caddy
- `scripts/` – instalacja, diagnostyka, kopie, przywracanie, aktualizacja, obrazy offline
- `WYMAGANIA_TECHNICZNE.md` – sprzęt, sieć, certyfikaty, NAS, chmura, kopie, RODO

## Instalacja (skrót)
```
sudo ./scripts/instaluj.sh --domena renger.sknexilis.local --tls internal [--magazyn /mnt/renger-nas]
sudo ./scripts/zainstaluj_harmonogram_kopii.sh
sudo ./scripts/sprawdz.sh
```
Bez internetu: na komputerze z internetem `scripts/obrazy_offline.sh zapisz`, skopiuj `obrazy/` na pendrive.

Pełna instrukcja: `05_DOKUMENTACJA/INSTALACJA_SERWERA` (PDF).

## Co przetestowano automatycznie (RC 1.3)
- `docker compose config` dla pełnego zestawu plików (oficjalny + Caddy + RENGER) – poprawny, 15 usług
- `scripts/test_serwer_lokalnie.sh` – migracje (idempotencja, wykrycie zmiany, wycofanie błędu), kopia → awaria → przywrócenie, uszkodzona kopia, rotacja, szyfrowanie konfiguracji: 12/12
- Nie uruchomiono całego stosu kontenerów: środowisko kompilacji nie ma dostępu do rejestrów obrazów (Docker Hub, ghcr.io).
  Pierwsze uruchomienie musi wykonać informatyk na serwerze/VM – procedura odbioru w instrukcji.
