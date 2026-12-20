# Zarządzanie kontami i bezpieczeństwo

## Role
| Rola | Dostęp |
|---|---|
| Super Administrator | Administrator Studio, Server Configuration, wszystkie dane; operacje krytyczne z 2FA |
| Komendant | Manager / Manager Online: nadzór, polecenia, procedury, raporty |
| Ochrona | Ochrona: brama, awizacje, kontrola tablic, książka służby, klucze, alarmy |
| Patrol | Telefon: patrol NFC, zgłoszenia, zdjęcia (własne) |
Roli dowódcy zmiany nie ma. Rola nie wynika z imienia ani nazwiska – tylko z zaproszenia lub decyzji Super Administratora.

## Konta
- Tylko z zaproszenia na adres w zweryfikowanej domenie służbowej (rejestracja wyłączona).
- Dwóch Super Administratorów; ostatniego aktywnego nie da się usunąć ani odebrać mu roli (blokada w bazie).
- Zmiana roli / blokada / reset 2FA: przepisanie e-maila osoby + kod 2FA nie starszy niż 10 min.
- Utrata telefonu z 2FA: reset wykonuje drugi Super Administrator; awaryjnie właściciel projektu.
- Telefony: rejestracja, akceptacja, limit aktywnych urządzeń, blokada zgubionego.

## Ochrona danych
- RLS w bazie, prywatne magazyny, HTTPS (TLS ≥ 1.2), szyfrowanie SMB 3.1.1 dla NAS, podpisy HMAC dla Storage Agent.
- Sekrety (klucz serwisowy, hasło bazy, klucze magazynów, klucz agenta) wyłącznie na serwerze; aplikacje Windows/Android i strony mają tylko klucz publiczny.
- Konfiguracja odrzuca wartości wyglądające na hasła i klucze; eksport konfiguracji jest bez sekretów.
- Dziennik audytu tylko do dopisywania: zmiany ról, kont, urządzeń, infrastruktury, magazynów, tras, migracji, importów.

## RODO
- Okres przechowywania osobno dla zdjęć ANPR, zdjęć incydentów, PDF, raportów i dzienników (Server Configuration → Miejsca zapisu i retencja). Pliki po terminie usuwane automatycznie.
- Zdjęcie pojazdu bez awizacji – wyłącznie po ręcznej decyzji pracownika ochrony (blokada w bazie i w funkcji serwera).
- Usunięcie pliku na żądanie: Super Administrator (2FA); operacja zapisywana w indeksie i audycie.
- Telemetria do CCTVG domyślnie wyłączona; włączenie wymaga świadomej decyzji Super Administratora.

## Hasło aplikacji RENGER Server Configuration
- **Pierwsze uruchomienie** programu na danym komputerze: adres serwera i klucz publiczny → **jednorazowe** logowanie kontem Super Administratora (e-mail, hasło, kod 2FA) → **ustawienie hasła aplikacji** (min. 10 znaków).
- Kolejne uruchomienia: **tylko hasło aplikacji** – bez e-maila. Połączenie z serwerem jest zapisane na komputerze **zaszyfrowane** tym hasłem (AES-256, klucz z hasła PBKDF2-SHA256), więc bez hasła nie da się go użyć.
- Po 15 minutach bez aktywności program blokuje się i ponownie pyta o hasło aplikacji.
- „Nie pamiętam hasła aplikacji” usuwa z komputera zapisane połączenie – potem jednorazowo logujesz się kontem Super Administratora i ustawiasz nowe hasło.
- Zmiany serwera nadal sprawdza baza (Super Administrator); operacje krytyczne wymagają aktualnego kodu 2FA.
- Zablokowanie konta lub „Wyloguj wszędzie” w Administrator Studio unieważnia też połączenie zapisane w programie.

## Utworzenie hasła konta kodem z e-maila (programy Windows)
Programy Windows nie otwierają linków z e-maili, dlatego hasło konta ustawia się **kodem**: ekran logowania → **Utwórz hasło (pierwsze logowanie)** albo **Nie pamiętam hasła** → e-mail → kod z wiadomości → nowe hasło.
- **Serwer własny:** polskie szablony e-maili z kodem są włączone automatycznie (`03_SERVER/renger/szablony_email`).
- **Supabase Cloud:** Authentication → Emails → szablony **Reset Password** i **Invite user** – wklej treść z `03_SERVER/renger/szablony_email/odzyskiwanie.html` i `zaproszenie.html` (zawierają `{{ .Token }}`).
