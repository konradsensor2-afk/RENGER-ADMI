# Kopie zapasowe i przywracanie po awarii

## Rodzaje kopii
| Kopia | Co zawiera | Gdzie | Kto/kiedy |
|---|---|---|---|
| Serwer własny – pełna | pg_dump całej bazy (wszystkie schematy) + pliki magazynu + zaszyfrowana konfiguracja (AES-256) + SHA256SUMS | `/var/backups/renger` (+ kopia poza serwerem) | systemd timer 02:15, 14 kopii |
| Harmonogram RENGER | dane RENGER (JSON.gz + SHA-256) | magazyn kategorii „Kopie zapasowe” (np. NAS, S3) | Studio → Server Configuration → Kopie |
| Ręczna | dane RENGER | Supabase Storage `sk-backups` | Studio → Kopie → *Wykonaj kopię teraz* |
| Supabase Cloud | kopie dzienne / PITR dostawcy | Supabase | wg planu SK Nexilis |
| Konfiguracja infrastruktury | tryb, magazyny, trasy, retencja (bez sekretów) | plik JSON | Studio → Eksport / import |

Zasada 3-2-1: trzy kopie, dwa nośniki, jedna poza budynkiem. Hasło szyfrowania konfiguracji (`/etc/renger/haslo_kopii`) i plik `.env` przechowuj w sejfie haseł.

## Przywracanie – serwer własny
```
cd 03_SERVER && sudo ./scripts/przywroc.sh /var/backups/renger/renger_2026-12-20_021500
```
1. Weryfikacja `SHA256SUMS` – uszkodzona kopia zatrzymuje proces.
2. Potwierdzenie słowem **PRZYWRÓĆ**.
3. Baza: `pg_restore --clean --single-transaction` (wszystko albo nic), pliki magazynu, kontrola (schemat, liczba kont, liczba plików).
4. `sh run.sh restart`, potem `scripts/sprawdz.sh`.

## Awaria całkowita (nowy serwer)
1. Nowa VM → instalacja z pendrive'a (dokument 04) z tą samą domeną.
2. Odszyfrowanie konfiguracji: `openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass file:haslo_kopii -in konfiguracja.tar.gz.enc | tar xz` → przywróć `.env` i `renger-secrets.env` (te same klucze = działające tokeny i magazyny).
3. `przywroc.sh <kopia>` → `sh run.sh restart` → test logowania i magazynów w Studio.
Cel: RPO ≤ 24 h, RTO ok. 1–2 h. Test odtworzenia co kwartał na maszynie testowej.

## Przywracanie – Supabase Cloud
Kopia dostawcy (Database → Backups / PITR) albo import danych z kopii RENGER przez informatyka. Konfigurację infrastruktury przywraca import pliku JSON w Studio.
