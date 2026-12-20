# Instalacja krok po kroku (RC 1.3)

Dla informatyka SK Nexilis. Całość instaluje się z pendrive'a `RENGER_SK_NEXILIS_USB_RC_1.3_ENTERPRISE` – bez pobierania programów z internetu (wyjątek: obrazy kontenerów serwera, jeśli nie przygotowano ich offline – patrz dokument 04).

## 0. Sprawdzenie nośnika
1. Skopiuj zawartość pendrive'a na dysk (np. `C:\RENGER_RC13`).
2. Uruchom `START_RENGER.exe` → **Sprawdź sumy SHA-256 nośnika**. Każdy plik musi być zgodny z `SHA256SUMS.txt`.
3. Pliki EXE **nie są podpisane komercyjnym certyfikatem** (patrz `07_CERTYFIKATY`). Windows SmartScreen może ostrzec – po sprawdzeniu sum wybierz „Więcej informacji → Uruchom mimo to”.

## 1. Wybór infrastruktury (decyzja SK Nexilis)
| Wariant | Co instalujesz | Dokument |
|---|---|---|
| Supabase Cloud | nic na serwerze – projekt w chmurze należący do SK Nexilis | 03 |
| Serwer własny (Self-Hosted / wewnętrzny) | `03_SERVER` na Linux lub VM | 04 |
| Hybrydowy | jeden z powyższych + magazyn plików (NAS, S3, R2, Azure) | 05, 06 |

## 2. Serwer
- **Cloud:** dokument 03 (projekt, migracje, funkcje serwera, pierwszy Super Administrator).
- **Własny:** dokument 04: `sudo ./scripts/instaluj.sh --domena renger.sknexilis.local --tls internal`, potem `pierwszy_admin.sh` i `zainstaluj_harmonogram_kopii.sh`.

## 3. Administrator Studio i konfiguracja serwera
1. `START_RENGER.exe` → **3. Instalacja Administrator Studio** – otwiera się jeden instalator `RENGER_SETUP` (x64 lub ia32); zaznacz *RENGER Administrator Studio* i *RENGER Server Configuration* (dla Super Administratorów).
2. Pierwsze uruchomienie: adres serwera i **klucz publiczny** (anon/publishable). Nigdy nie wpisuj klucza `service_role`.
3. Logowanie + konfiguracja 2FA (aplikacja uwierzytelniająca).
4. Zakładka **Server Configuration** → kreator: rodzaj infrastruktury, adres i HTTPS, magazyn domyślny, kopie zapasowe.
5. **Magazyny** → *Test* każdego magazynu (zapis, odczyt, SHA-256, brak dostępu publicznego, usunięcie).
6. **Miejsca zapisu i retencja** → okres przechowywania zdjęć ANPR, zdjęć incydentów, PDF, raportów i dzienników zgodnie z polityką RODO SK Nexilis.
7. **Poczta i nadawcy** → domena służbowa, zatwierdzeni nadawcy awizacji. **Zaproszenia** → drugi Super Administrator wskazany przez kierownictwo.

## 4. Stanowiska Windows
Wszystkie programy są w **jednym instalatorze** `01_WINDOWS\x64\RENGER_SETUP_x64.exe` (Windows 64-bit) albo `01_WINDOWS\ia32\RENGER_SETUP_ia32.exe` (32-bit) – `START_RENGER.exe` sam wybiera właściwy. Na liście zaznacz programy dla danego komputera:
- **RENGER Manager** – kierownictwo (Adam, Komendant),
- **RENGER Ochrona** – stanowisko przy bramie,
- **RENGER Administrator Studio** i **RENGER Server Configuration** – tylko komputery Super Administratorów.
Każdy program ma własny skrót na pulpicie i w menu Start (wspólny silnik, osobne dane). Instalacja dla bieżącego użytkownika, bez uprawnień administratora. Pierwsze uruchomienie: adres serwera + klucz publiczny.

## 5. Telefony Android
`START_RENGER.exe` → **4. RENGER NFC Patrol** → folder `02_ANDROID`. Instalacja: kod QR z Administrator Studio (zakładka *Aplikacja Android* – czasowy link do prywatnego magazynu) albo plik APK przez USB. Telefon rejestruje się i czeka na akceptację w *Urządzenia*.

## 6. Odbiór
1. `START_RENGER.exe` → **9. Diagnostyka systemu** na każdym stanowisku (raport na pulpicie).
2. Serwer własny: `scripts/sprawdz.sh`.
3. Lista testów fizycznych: `08_TESTY/TESTY_DO_WYKONANIA_U_KLIENTA.md`.
