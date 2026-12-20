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
