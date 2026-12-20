# Lista funkcji ze specyfikacji – stan na 20.12.2026

Legenda: **G** gotowe i przetestowane automatycznie · **K** kod gotowy, nieskompilowany/nieuruchomiony · **I** oczekuje na integrację lub dostęp na terenie zakładu · **–** niezrobione

## 2. Administrator Studio
| Funkcja | Stan |
|---|---|
| Ekran „SK NEXILIS POLAND / Witaj, Adam! / RENGER ADMINISTRATOR STUDIO / By CCTVG”, telefon i laptop | G |
| Dwa niezależne konta Super Admina z 2FA, bez wspólnych haseł, rola nie z nazwiska | G |
| Zaproszenia na zweryfikowane adresy służbowe | G (wysyłka e-maila: I) |
| Ochrona ostatniego aktywnego Super Admina | G |
| Odzyskiwanie dostępu (reset 2FA przez drugiego admina), audyt, powiadomienia o zmianach uprawnień, kontrola sesji, dodatkowe potwierdzanie operacji krytycznych | G |
| Użytkownicy, role, dwa telefony, blokowanie zgubionych urządzeń | G |
| Konfiguracja serwera/Supabase/poczty/zatwierdzonych nadawców/modułów, historia zmian | G |
| Kreator: kategorie zdarzeń, formularze i pola, szablony poleceń i raportów, harmonogramy, punkty NFC, trasy | G |
| Kopie zapasowe, przywracanie konfiguracji, diagnostyka | G (kopia danych w chmurze: I) |
| APK + czasowy link + QR | G |
| Kamery, ANPR stacjonarny | I |
| Personalizacja interfejsu (poza ustawieniami `ui.*`) | – |
| Podpisane aktualizacje i powrót do poprzedniej wersji (automatyczne) | – (ręcznie: instalator poprzedniej wersji) |
| Zmiany kodu przez przekazane narzędzia | G (repozytorium + CLAUDE.md) |

## 3. RENGER NFC Patrol (Android)
| Funkcja | Stan |
|---|---|
| Jedna aplikacja, rejestracja urządzeń, indywidualne konta | K |
| Służba, NFC, trasy, godziny, pominięte punkty, historia | K (wyliczanie pominiętych punktów w bazie: G) |
| ANPR aparatem, ręczna korekta, porównanie z awizacjami, alarm wizualny i dźwiękowy | K (porównanie w bazie: G) |
| Zdjęcie nieawizowanego pojazdu tylko po ręcznej decyzji | K (wymuszone też w bazie: G) |
| Polecenia, procedury, incydenty, zdjęcia, SOS, komunikacja, powiadomienia | K (baza: G) |
| Offline i synchronizacja, stan połączenia i ostatniej synchronizacji | K |

## 4. RENGER Ochrona
| Funkcja | Stan |
|---|---|
| Poczta IMAP, test połączenia, sekrety poza bazą, zatwierdzeni nadawcy, weryfikacja autentyczności | G (na serwerze testowym; skrzynka SK Nexilis: I; Microsoft 365: –) |
| Zakładanie skrzynek przez administratora | instrukcja (RENGER nie zakłada skrzynek) |
| Awizacje: odbiór, odczyt danych, ręczne uzupełnianie, sygnał, lista oczekujących, Realtime/15 s, deduplikacja | G |
| Osoby, firmy, pojazdy, dostawy, serwis, praca, załączniki PDF, wyszukiwanie, historia | G |
| Kontrola tablic, nieawizowane, ewidencja ruchu, pojazdy na terenie | G |
| Alarmy pożarowe (pełny rejestr, PDF, powiadomienia; bez sterowania SSP) | G |
| Książka służby, usterki, klucze, osoby, lista ewakuacyjna (pomocnicza), polecenia, procedury, raporty zmiany, offline | G |

## 5–6. Manager i Manager Online
| Funkcja | Stan |
|---|---|
| Pracownicy, NFC, trasy, harmonogramy, historia obchodów, awizacje, pojazdy, alarmy, incydenty, urządzenia | G |
| Polecenia z odbiorcą, priorytetem, terminem, potwierdzeniami, cykliczne, alerty opóźnień, statusy | G (cykliczne: konfiguracja w bazie) |
| Procedury: PDF, wersje, data obowiązywania, publikacja, powiadomienia, potwierdzenia, offline | G |
| Raporty PDF, statystyki, CSV | G |
| Wiadomości | G · e-maile wychodzące (SMTP): – |
| Grafik służb | – |
| Role: Super Admin pełny nadzór; Komendant ograniczony; brak roli dowódcy zmiany | G |
| Zdjęcie do polecenia (opcjonalne) | – |

## 7–12
| Element | Stan |
|---|---|
| Osobny projekt Supabase SK Nexilis, RLS, migracje, audyt, 2FA | G (migracje); projekt: I |
| Instalatory Windows 32-bit, START.exe z pendrive | G (zbudowane, niepodpisane; test na Windows: I) |
| RENGER_ANDROID.apk, QR | APK: – (B9); QR: G |
| Filmy 02–04 MP4 Full HD z napisami PL | G jako nagrania demonstracyjne (serwer testowy, bez lektora) |
| Film 01 NFC Patrol | scenariusz + napisy + tekst lektora |
| Dokumentacja Word/PDF | G |
| Paczka ZIP + SHA256 | G |
