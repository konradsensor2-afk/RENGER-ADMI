# RENGER SECURITY ENTERPRISE RC 1.3 – wymagania techniczne dla informatyka SK Nexilis

Dokument nie zakłada konkretnego sprzętu SK Nexilis. Wartości są **szacunkami** dla jednego zakładu
(do ok. 50 kont, 2–6 telefonów patrolowych, kilka stanowisk Ochrona/Manager). Zweryfikuj je po miesiącu pracy
(zakładka SERVER CONFIGURATION → Monitoring bazy i wolnej przestrzeni).

## 1. Warianty wdrożenia

| Tryb | Baza + logowanie | Pliki (zdjęcia, PDF, raporty, kopie) | Kiedy |
|---|---|---|---|
| **Supabase Cloud** | projekt Supabase należący do SK Nexilis | Supabase Storage | najszybszy start, bez serwera w zakładzie |
| **Supabase Self-Hosted** | serwer SK Nexilis (ten pakiet) | dysk serwera (Storage Agent) | dane wyłącznie w zakładzie |
| **Wewnętrzny serwer SK Nexilis** | jak Self-Hosted, na istniejącej infrastrukturze IT firmy (VM, klaster) | dysk serwera / NAS | gdy dział IT ma własną wirtualizację |
| **Hybrydowy** | Cloud **albo** Self-Hosted | NAS / dysk lokalny / S3 / R2 / Azure – osobno dla każdej kategorii | np. baza w chmurze, zdjęcia na NAS w zakładzie |

**NAS, SMB, S3, R2 i Azure Blob przechowują tylko pliki.** Nie zastępują bazy danych – konta, awizacje,
historia patroli, wiadomości i dzienniki są zawsze w PostgreSQL (Cloud lub serwer własny).
Aplikacje Windows i Android nie znają haseł do NAS ani kluczy S3/Azure – pliki idą przez funkcję serwera
`storage-gateway`, a do NAS przez **RENGER Storage Agent** z podpisem HMAC.

## 2. Serwer (Self-Hosted / wewnętrzny)

| Zasób | Minimum | Zalecane |
|---|---|---|
| System | Linux x86-64: Ubuntu Server 22.04/24.04 LTS, Debian 12, RHEL/Rocky 9 | Ubuntu Server 24.04 LTS |
| CPU | 4 vCPU | 8 vCPU |
| RAM | 8 GB | 16 GB |
| Dysk systemowy + baza | 60 GB SSD | 200 GB SSD (RAID 1) |
| Magazyn plików | wg retencji – zdjęcie ok. 0,3–1 MB | osobny wolumen lub NAS |
| Oprogramowanie | Docker Engine 24+ z wtyczką Compose v2, openssl, curl | + rsync, systemd |

Szacunek miejsca na pliki: 200 zdjęć dziennie × 0,6 MB × 90 dni retencji ≈ 11 GB + PDF/raporty + kopie zapasowe
(kopia bazy JSON/pg_dump zwykle kilkadziesiąt–kilkaset MB, 14 kopii).

### Windows Server
Stos Supabase działa w kontenerach Linux. Na Windows Server zalecany jest wariant:
**maszyna wirtualna Hyper-V z Ubuntu Server 24.04** (Generation 2, Secure Boot z szablonem „Microsoft UEFI CA”,
stały adres IP, autostart VM). Docker Desktop i WSL2 **nie są** zalecane do pracy produkcyjnej (brak wsparcia
dla serwerów, zależność od zalogowanego użytkownika). RENGER Storage Agent może natomiast działać bezpośrednio
na Windows Server (Node.js 22 LTS jako usługa) i udostępniać udział `\\NAS01\RENGER` – patrz punkt 5.

## 3. Sieć

| Port | Kierunek | Do czego |
|---|---|---|
| 443/TCP (+ 443/UDP HTTP/3) | stacje Windows, telefony → serwer | API, logowanie, Realtime, pliki (HTTPS) |
| 80/TCP | → serwer | tylko przekierowanie na HTTPS i wydanie certyfikatu Let's Encrypt |
| 8787/TCP | serwer → Storage Agent na NAS/innym hoście | tylko gdy agent jest poza serwerem (HTTPS) |
| 22/TCP | administrator → serwer | SSH (ogranicz do VLAN IT) |
| wychodzące 443 | serwer → internet | opcjonalnie: obrazy Docker, Let's Encrypt, S3/R2/Azure (tryb hybrydowy) |

* DNS: rekord A, np. `renger.sknexilis.local` → adres serwera (w sieci zakładu i dla telefonów w Wi-Fi firmy/VPN).
* Telefony poza zakładem: VPN firmy **albo** publiczny adres z Let's Encrypt i reguły zapory.
* Porty bazy (5432/6543) i panelu Studio nie są wystawiane na zewnątrz – Studio jest tylko przez HTTPS z hasłem.

## 4. Certyfikaty HTTPS (`--tls`)

* `internal` – wewnętrzny CA (sieć bez internetu). Root CA eksportuje `scripts/eksport_ca.sh`; zaimportuj go na
  komputerach (GPO: Zaufane główne urzędy certyfikacji) i telefonach (Ustawienia → Bezpieczeństwo → Certyfikat CA).
* `letsencrypt` – publiczna domena, serwer osiągalny z internetu na 80/443.
* `own` – certyfikat z firmowego PKI (`renger.crt` z łańcuchem + `renger.key`, PEM) w `03_SERVER/certyfikaty/`.
Minimalna wersja TLS: 1.2. Zakładka SERVER CONFIGURATION pokazuje datę wygaśnięcia certyfikatu.

## 5. NAS / SMB

Udział SMB montuje **system serwera** (nie aplikacje). Przykład (Linux, SMB 3, szyfrowanie):

```
sudo apt install cifs-utils
sudo install -m 600 /dev/null /etc/renger/smb-nas.cred      # username=…  password=…  domain=SKNEXILIS
sudo mkdir -p /mnt/renger-nas
# /etc/fstab:
//NAS01/RENGER  /mnt/renger-nas  cifs  credentials=/etc/renger/smb-nas.cred,vers=3.1.1,seal,uid=1000,gid=1000,file_mode=0640,dir_mode=0750,_netdev,nofail  0 0
sudo mount -a
```
Potem w `/opt/renger-server/.env`: `RENGER_STORAGE_PATH=/mnt/renger-nas` i `sh run.sh recreate renger-storage-agent`.
Konto SMB: dedykowane, tylko do udziału RENGER (zapis/odczyt/usuwanie), bez uprawnień administracyjnych na NAS.

## 6. Magazyny w chmurze (tryb hybrydowy)

| Magazyn | Uprawnienia klucza (minimum) | Sekret na serwerze |
|---|---|---|
| Amazon S3 | `s3:PutObject`, `s3:GetObject`, `s3:DeleteObject`, `s3:ListBucket` na jednym koszu; kosz prywatny, szyfrowanie SSE-S3/KMS | `RENGER_SECRET_<NAZWA>_ACCESS_KEY_ID`, `_SECRET_ACCESS_KEY` |
| Cloudflare R2 | token API „Object Read & Write” ograniczony do kosza | jak S3 |
| Azure Blob | konto magazynu, kontener prywatny, „Secure transfer required”, TLS 1.2 | `RENGER_SECRET_<NAZWA>_ACCOUNT_KEY` |
Sekrety wpisuje się w `/opt/renger-server/renger-secrets.env` (chmod 600), potem `sh run.sh recreate functions`.
W Administrator Studio podaje się wyłącznie **nazwę** sekretu (`<NAZWA>`).

## 7. Kopie zapasowe i odtwarzanie

* Codziennie 02:15: `scripts/zainstaluj_harmonogram_kopii.sh` (pg_dump całej bazy + pliki + zaszyfrowana konfiguracja, 14 kopii).
* Dodatkowo harmonogram w Administrator Studio zapisuje kopię danych RENGER do magazynu kategorii „Kopie zapasowe” (np. NAS).
* Zasada 3-2-1: kopie także poza serwerem (NAS w innym budynku / nośnik offline).
* Test odtwarzania co kwartał na maszynie testowej: `scripts/przywroc.sh <katalog_kopii>` (weryfikacja SHA256 przed startem).
* Cel: RPO ≤ 24 h (kopia dzienna), RTO ≈ 1–2 h (nowa VM + instalacja z pendrive'a + przywrócenie).

## 8. Bezpieczeństwo i RODO

* CCTVG nie ma dostępu do serwera ani danych; brak telemetrii (pole „telemetria” w profilu domyślnie wyłączone).
* Klucze `SERVICE_ROLE_KEY`, `JWT_SECRET`, hasło bazy i sekrety magazynów są tylko w `.env` / `renger-secrets.env` na serwerze.
* RLS w bazie: dostęp wg roli (Super Admin, Komendant, Ochrona, Patrol); zmiany infrastruktury wymagają Super Admina z 2FA.
* Retencja: okres przechowywania ustawiany osobno dla zdjęć ANPR, zdjęć incydentów, PDF, raportów, dzienników (Studio → SERVER CONFIGURATION).
  Pliki po terminie są usuwane automatycznie (zadanie co 5 min), operacja zapisywana w indeksie.
* Aktualizacje bezpieczeństwa systemu: `unattended-upgrades` (Ubuntu) lub `dnf-automatic` (RHEL).
