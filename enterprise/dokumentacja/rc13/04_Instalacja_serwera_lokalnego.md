# Instalacja serwera lokalnego (Supabase Self-Hosted + RENGER)

Pakiet `03_SERVER` = oficjalny Supabase Self-Hosted (Apache 2.0, wersja z 20.12.2026, bez modyfikacji) + nakładka RENGER. Nie zależy od chmury CCTVG.

## Gdzie
- Linux x86-64: Ubuntu Server 24.04 LTS (zalecany), Debian 12, RHEL/Rocky 9 – serwer fizyczny lub maszyna wirtualna (VMware, Proxmox, Hyper-V).
- **Windows Server:** maszyna wirtualna Hyper-V z Ubuntu Server (Generation 2, stały IP, autostart). Docker Desktop/WSL2 nie są przeznaczone do pracy produkcyjnej.
- Wymagania: dokument 02.

## Przygotowanie
1. Zainstaluj Docker Engine z wtyczką Compose v2 (pakiety `docker-ce`, `docker-compose-plugin` z repozytorium Docker) oraz `openssl`, `curl`.
2. Rekord DNS, np. `renger.sknexilis.local` → IP serwera. Zapora: 443/TCP (+80/TCP dla Let's Encrypt).
3. **Bez internetu:** na komputerze z internetem: `03_SERVER/scripts/obrazy_offline.sh zapisz` → folder `obrazy/` na pendrive (ok. 3–4 GB). Instalator wczyta obrazy automatycznie.

## Instalacja
```
cd /media/pendrive/03_SERVER
sudo ./scripts/instaluj.sh --domena renger.sknexilis.local --tls internal          # lub letsencrypt / own
sudo ./scripts/pierwszy_admin.sh adam.nowak@sknexilis.pl
sudo ./scripts/zainstaluj_harmonogram_kopii.sh
sudo ./scripts/sprawdz.sh
```
Instalator: sprawdza RAM, dysk, porty → kopiuje pliki do `/opt/renger-server` → generuje lokalnie hasła i klucze (oficjalny `utils/generate-keys.sh`) → wyłącza samodzielną rejestrację kont → uruchamia bazę → nakłada migracje 0001–0006 z kontrolą SHA-256 → rejestruje magazyn lokalny (RENGER Storage Agent) → uruchamia wszystkie usługi → diagnostyka.

## Usługi
Baza PostgreSQL 17, Auth, PostgREST, Realtime, Storage, funkcje serwera (Edge Runtime), brama API, Caddy (HTTPS), Supabase Studio (dla informatyka, za hasłem), **renger-migrator**, **renger-storage-agent** (dysk/NAS), **renger-maintenance** (co 5 min: stan magazynów, migracje danych, retencja, kopie z harmonogramu).

## Certyfikat
- `internal` – wewnętrzny CA: `scripts/eksport_ca.sh` → zaimportuj `RENGER_ROOT_CA.crt` na komputerach (GPO) i telefonach.
- `letsencrypt` – publiczna domena, porty 80/443 z internetu.
- `own` – `03_SERVER/certyfikaty/renger.crt` + `renger.key` z PKI firmy.

## Po instalacji
Adres `https://renger.sknexilis.local` i **klucz publiczny** (wypisany na końcu instalacji) wpisz w Administrator Studio, Managerze, Ochronie i telefonach. Hasła i klucze są tylko w `/opt/renger-server/.env` i `renger-secrets.env` – zapisz je w sejfie haseł firmy.

## Co przetestowano przed wydaniem
Poprawność pełnej konfiguracji Docker Compose, migracje, kopia i przywracanie na PostgreSQL, Storage Agent, funkcja storage-gateway. **Pełnego stosu kontenerów nie uruchomiono** w środowisku kompilacji (brak dostępu do rejestrów obrazów) – pierwsze uruchomienie i odbiór wykonuje informatyk wg listy w `08_TESTY`.
