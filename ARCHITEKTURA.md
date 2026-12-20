# ARCHITEKTURA – RENGER SECURITY ENTERPRISE (SK NEXILIS POLAND)

## Stan zastany (analiza 2026-12-20)
| Repozytorium | Widoczność | Najnowsza praca | Zawartość |
|---|---|---|---|
| RENGER-ADMI | prywatne | gałąź `awizacje-ochrona` 79a90ea (2026-12-19) | RENGER MANAGER: Electron + `index.html` (2613 linii), Supabase, zakładki Patrole/Zgłoszenia/Samochody/Zdjęcia/Awizacje/Raporty/Licencje/Użytkownicy, Google Drive, wersja web na Vercel |
| renger-2.0. | **publiczne** | gałąź `awizacje-tablice` 8b17941 (2026-12-19) | RengerNFCpatrol 3.2.0 (Flutter): NFC, patrole, OCR tablic (ML Kit), kontrola awizacji, zgoda na zdjęcia, zgłoszenia, raporty, launcher |
| RengerNFCpatrol-2.0 | prywatne | `launcher` d35b536 (2026-12-13) | wcześniejsza wersja Flutter – zastąpiona przez renger-2.0. |
| renger-nfc-patrol | prywatne | `main` d5f5bd0 (2026-12-09) | wcześniejsza wersja Kotlin + manager-desktop – archiwalna |

Wszystkie powyższe korzystają ze **współdzielonego** projektu Supabase CCTVG (`asuczudczefjjrubjxzh`, tabele `renger_*` z `tenant_id`, obok tabel sklepu). Specyfikacja wymaga osobnego projektu należącego do SK Nexilis – stąd nowy schemat `sk_*`.

## Docelowy układ
```
                ┌──────────── Supabase SK Nexilis (osobny projekt) ────────────┐
                │ Auth (+TOTP 2FA)  PostgreSQL+RLS  Realtime  Storage  Edge Fn  │
                │ sk_profiles · sk_invitations · sk_devices · sk_settings ·     │
                │ sk_audit_log · sk_notifications · sk_approved_senders · …     │
                └───────▲──────────────▲───────────────▲───────────────▲───────┘
                        │ anon + JWT   │               │               │
   Administrator Studio │  Manager Online (web)   Manager/Ochrona (Win 32-bit)   NFC Patrol (Android, 2 telefony)
   (Super Admini, 2FA)  │  Komendant: nadzór operacyjny     Electron            Flutter, offline + kolejka
```

## Bezpieczeństwo (zrealizowane w migracji 0001)
- Uprawnienia egzekwuje baza (RLS + funkcje `security definer`), nie interfejs.
- Operacje administracyjne wymagają `aal2` (2FA). Krytyczne (zmiana roli, blokada, reset 2FA, zaproszenie Super Admina, zgubione urządzenie, konfiguracja serwera/poczty) wymagają weryfikacji TOTP nie starszej niż 10 minut i przepisania e-maila osoby.
- Kontrola sesji: `sessions_revoked_after` + usuwanie `auth.sessions` (tokeny odświeżania).
- Audyt tylko do dopisywania (wyzwalacz blokuje UPDATE/DELETE także dla właściciela bazy).
- Klucz serwisowy wyłącznie w funkcjach Edge (`admin-invite`, `admin-mfa-reset`); decyzję o uprawnieniu podejmuje baza z tokenem wywołującego.
- Konfiguracja odrzuca wartości wyglądające na sekrety.

## Decyzje
- Nazwy tabel `sk_*`, aby nie kolidowały ze starym schematem `renger_*` przy ewentualnej migracji danych.
- Brak `tenant_id`: projekt należy do jednej firmy.
- Administrator Studio jako statyczna strona (bez kompilacji) – działa na telefonie i laptopie; ten sam plik może zostać osadzony w Manager Online i w programie Electron.
