# Konfiguracja NAS / SMB

NAS przechowuje **tylko pliki** (zdjęcia, PDF, raporty, kopie). Baza danych zostaje na serwerze / w Supabase.

## Jak to działa
```
Telefon / Windows ──HTTPS──► storage-gateway (serwer) ──HMAC──► RENGER Storage Agent ──► udział SMB \\NAS01\RENGER
```
Aplikacje nie znają hasła do NAS. Agent przyjmuje wyłącznie żądania podpisane kluczem (HMAC-SHA256, okno 5 min, ochrona przed powtórzeniem), zapisuje atomowo i weryfikuje SHA-256.

## Wariant A – agent na serwerze RENGER (zalecany)
1. Konto SMB tylko do udziału RENGER (zapis/odczyt/usuwanie), SMB 3.1.1 z szyfrowaniem.
2. Montowanie w systemie serwera (`/etc/fstab`, plik poświadczeń `chmod 600`) – przykład w `03_SERVER/WYMAGANIA_TECHNICZNE.md` pkt 5.
3. `/opt/renger-server/.env`: `RENGER_STORAGE_PATH=/mnt/renger-nas` → `sh run.sh recreate renger-storage-agent`.
4. Studio → Magazyny: rodzaj *Lokalny magazyn na serwerze*, adres `http://renger-storage-agent:8787`, sekret `LOCAL` (ustawiony przez instalator) → *Test*.

## Wariant B – agent na Windows Server przy NAS
1. Node.js 22 LTS. Skopiuj `03_SERVER/renger/storage-agent/agent.mjs` do `C:\RENGER\agent\`.
2. Certyfikat TLS z PKI firmy (`agent.crt`, `agent.key`).
3. Usługa Windows (np. NSSM) uruchamiająca `node C:\RENGER\agent\agent.mjs` ze zmiennymi:
   `RENGER_AGENT_ROOT=\\NAS01\RENGER`, `RENGER_AGENT_KEY=<64 znaki hex>`, `RENGER_AGENT_TLS_CERT`, `RENGER_AGENT_TLS_KEY`, `RENGER_AGENT_PORT=8787`.
   Konto usługi = konto domenowe z prawem do udziału.
4. Zapora: 8787/TCP tylko z adresu serwera RENGER.
5. Na serwerze: `RENGER_SECRET_NAS_AGENT_KEY=<ten sam klucz>` w `renger-secrets.env` (lub `supabase secrets set` dla Cloud) → Studio → Magazyny: *Firmowy NAS / SMB*, adres `https://nas-agent.sknexilis.local:8787`, sekret `NAS` → *Test*.

## Kontrola
Test w Studio musi pokazać: zapis ✔, odczyt ✔, integralność ✔, uprawnienia ✔ (plik niedostępny bez podpisu), usunięcie ✔ oraz wolne miejsce. Poniżej 10% wolnego miejsca administratorzy dostają powiadomienie.
