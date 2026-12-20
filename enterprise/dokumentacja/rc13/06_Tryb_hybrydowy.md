# Tryb hybrydowy

Baza danych i logowanie działają w jednym miejscu (Supabase Cloud **albo** serwer SK Nexilis), a pliki – w magazynach wybranych osobno dla każdej kategorii.

## Przykłady
| Scenariusz | Baza | Zdjęcia ANPR | Zdjęcia incydentów | PDF / raporty | Kopie |
|---|---|---|---|---|---|
| Chmura + dane wrażliwe w zakładzie | Supabase Cloud | NAS (30 dni) | NAS (1 rok) | Supabase | NAS |
| Serwer w zakładzie + archiwum poza budynkiem | Self-Hosted | dysk serwera | dysk serwera | dysk serwera | S3 / R2 / Azure |

## Konfiguracja (Administrator Studio → Server Configuration)
1. **Magazyny → Dodaj**: rodzaj, parametry jawne (kosz, region, konto, kontener, adres agenta) i **nazwa sekretu**. Klucze wpisuje informatyk na serwerze: `RENGER_SECRET_<NAZWA>_ACCESS_KEY_ID` / `_SECRET_ACCESS_KEY` (S3, R2), `_ACCOUNT_KEY` (Azure), `_AGENT_KEY` (NAS).
2. *Test* każdego magazynu.
3. **Infrastruktura → Tryb hybrydowy** (wymaga co najmniej jednego magazynu innego niż Supabase Storage).
4. **Miejsca zapisu i retencja**: dla każdej kategorii plików wybierz magazyn i okres przechowywania. Rekordy bazy (konta, awizacje, patrole NFC, wiadomości, dzienniki) zostają w bazie – możesz wskazać dla nich tylko magazyn archiwum i retencję.
5. Zmiana magazynu kategorii, w której są już pliki, uruchamia **migrację z weryfikacją SHA-256**; do jej zakończenia pliki są czytane ze starego miejsca (zakładka *Migracje*).

## Bezpieczeństwo
- Kosze S3/R2/Azure muszą być **prywatne** – test w Studio sprawdza, że plik nie jest dostępny bez podpisu.
- Minimalne uprawnienia kluczy: dokument 02 / `WYMAGANIA_TECHNICZNE.md` pkt 6.
- Eksport konfiguracji (zakładka *Eksport / import*) nie zawiera sekretów.
