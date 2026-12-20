# Rozwiązywanie problemów

| Objaw | Przyczyna | Rozwiązanie |
|---|---|---|
| Aplikacja: „Brak połączenia” | DNS, zapora, VPN, serwer wyłączony | START_RENGER → *Diagnostyka*; serwer: `scripts/sprawdz.sh` |
| Błąd certyfikatu / „niezaufany” | wewnętrzny CA nie zaimportowany | `scripts/eksport_ca.sh`, import root CA (GPO / telefon) |
| Kody 2FA odrzucane | zegar urządzenia lub serwera | synchronizacja czasu (NTP); diagnostyka pokazuje różnicę |
| Test magazynu: zapis ✖ 403 | zły klucz / brak uprawnień | sprawdź `RENGER_SECRET_<NAZWA>_…` na serwerze i uprawnienia klucza; `sh run.sh recreate functions` |
| Test magazynu: uprawnienia ✖ | kosz publiczny | ustaw kosz/kontener jako prywatny |
| „Na serwerze nie ustawiono sekretu …” | brak zmiennej | dopisz do `renger-secrets.env` / `supabase secrets set` |
| Agent NAS: 401 „przeterminowane” | różnica czasu > 5 min | NTP na serwerze i hoście agenta |
| Agent NAS: brak wolnego miejsca | udział pełny | powiadomienie < 10%; zwiększ udział lub skróć retencję |
| Migracja „Przerwana (błędy)” | plik nieczytelny / zła suma | *Historia błędów*; popraw magazyn, zapisz trasę ponownie |
| Zdjęcie pojazdu nie wysłane | brak zgody pracownika | zgodnie z zasadą – wysyłka tylko po potwierdzeniu |
| Telefon nie wysyła | brak sieci | kolejka offline – wyśle po połączeniu; stan w aplikacji |
| Migracje SQL: „inną sumą SHA256” | zmieniony plik migracji | użyj plików z właściwej paczki; nie edytuj nałożonych migracji |
| SmartScreen blokuje instalator | brak komercyjnego podpisu | sprawdź SHA-256 (START_RENGER) → „Uruchom mimo to” |

Dzienniki serwera: `cd /opt/renger-server && sh run.sh logs <usługa>` (np. `functions`, `renger-storage-agent`, `renger-maintenance`). Historia błędów: Studio → Server Configuration → *Historia błędów*.
