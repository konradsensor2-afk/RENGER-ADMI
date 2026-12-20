# Konfiguracja poczty – odbiór awizacji e-mail (RENGER Ochrona)

Wykonuje Super Administrator SK Nexilis. Hasło skrzynki nigdy nie trafia do programu, bazy ani repozytorium.

## 1. Skrzynka służbowa
Skrzynkę (np. `ochrona@<domena-firmy>`) zakłada uprawniony administrator poczty SK Nexilis u dostawcy. RENGER nie zakłada skrzynek. Jeśli dostawca oferuje API, administrator może zrobić to w swoim panelu.
- Wymagany dostęp **IMAP z hasłem** (Gmail / Google Workspace: hasło aplikacji przy włączonym 2FA; home.pl, OVH, nazwa.pl: zwykłe IMAP).
- **Microsoft 365 / Exchange Online** wyłącza logowanie hasłem do IMAP i wymaga OAuth. Ta wersja RENGER **nie obsługuje** IMAP z OAuth, więc dla M365 potrzebna jest dodatkowa integracja (Microsoft Graph). Oznaczone w TODO.

## 2. Nazwa serwera do weryfikacji autentyczności (`authserv_id`)
Otwórz dowolny e-mail odebrany w tej skrzynce → „Pokaż oryginał / źródło”. Znajdź **najwyższy** nagłówek:
`Authentication-Results: mx.google.com; spf=pass …`
Słowo przed pierwszym średnikiem (tu `mx.google.com`) to `authserv_id`. RENGER ufa wyłącznie nagłówkom z tą nazwą. Nagłówki dopisane przez nadawcę są ignorowane, więc podrobienie wyniku SPF/DKIM nic nie da.

## 3. Ustawienia w Administrator Studio → Konfiguracja → `mail.imap`
```json
{ "host": "imap.dostawca.pl", "port": 993, "tls": true, "mailbox": "INBOX",
  "user": "ochrona@domena-firmy.pl", "authserv_id": "mx.dostawca.pl" }
```

## 4. Sekrety (Supabase → Edge Functions → Secrets lub CLI)
```bash
supabase secrets set RENGER_IMAP_PASSWORD='…'          # hasło skrzynki / hasło aplikacji
supabase secrets set RENGER_CRON_SECRET="$(openssl rand -hex 32)"
supabase functions deploy mail-intake --no-verify-jwt   # JWT użytkownika sprawdzany w kodzie funkcji
```
SQL Editor (Vault – ta sama wartość co RENGER_CRON_SECRET):
```sql
select vault.create_secret('https://<projekt>.supabase.co', 'renger_project_url');
select vault.create_secret('<ten sam sekret>', 'renger_cron_secret');
```
Następnie włącz rozszerzenia `pg_cron` i `pg_net` i uruchom ponownie migrację `20261220_0004_poczta.sql`. Doda ona odbiór poczty co minutę.

## 5. Zatwierdzeni nadawcy
Administrator Studio → Poczta i nadawcy. Dodaj adresy (np. `logistyka@…`) lub całe domeny (`@dostawca.pl`).
Zostaw zaznaczone „Wymagaj SPF/DKIM”. Wiadomość jest przyjmowana, gdy DMARC = pass albo DKIM/SPF = pass dla domeny nadawcy.
Wiadomości od innych nadawców są zapisywane w rejestrze jako odrzucone i **nie tworzą awizacji**.

## 6. Test
Administrator Studio → Poczta i nadawcy → **Test połączenia**, potem **Odbierz teraz**. Rejestr pod przyciskami pokazuje wynik SPF/DKIM/DMARC i powód odrzucenia.

## 7. Wzór e-maila awizacji (do przekazania działom wysyłającym)
```
Temat: Awizacja dostawy
Firma: Transport Przykładowy Sp. z o.o.
Nr rej.: SK 12345, SK 9876A
Kierowca: Jan Kowalski; Piotr Nowak
Przepustka: P-101, P-102
Data: 21.12.2026            (albo: Od: 21.12.2026 06:00  Do: 23.12.2026 18:00)
Cel wizyty: dostawa          (dostawa / serwis / praca / gość / pojazd)
Termin: jednodniowa          (jednodniowa / tygodniowa / długoterminowa)
Uwagi: rozładunek rampa 2
```
Rozpoznawane są też pola starego programu Awizacje („Imię i nazwisko”, „Numer rejestracyjny”, „Przepustka osobowa”, „Data awizacji”). Brakujące dane (np. brak daty) nie blokują awizacji. Trafia ona do ochrony oznaczona **„uzupełnij”**, z sygnałem dźwiękowym. Załączniki PDF są dostępne przy awizacji (📎).
