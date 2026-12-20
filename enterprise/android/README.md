# RENGER NFC Patrol – Android (Enterprise)

Aplikacja dla telefonów służbowych SK Nexilis. Schemat bazy: `sk_*` (enterprise/supabase/migrations).

Funkcje: pierwsza konfiguracja (adres projektu + klucz publiczny), indywidualne konta, rejestracja urządzenia i akceptacja w Administrator Studio,
blokada zgubionego telefonu, rozpoczęcie/zakończenie służby, patrol NFC z postępem i pominiętymi punktami, historia patroli, ANPR (ML Kit offline) z ręczną
korektą, porównanie z awizacjami (także offline – lista z początku służby), ostrzeżenie dźwiękowe i wibracja, zdjęcie pojazdu wysyłane tylko po
potwierdzeniu pracownika, zgłoszenia ze zdjęciem i kategorią z Kreatora, zgłoszenie alarmu pożarowego (bez sterowania SSP), polecenia (odbiór → wykonanie,
kontrola wersji), procedury dostępne offline + potwierdzenie zapoznania, łączność z ochroną, SOS, powiadomienia Realtime, kolejka offline z deduplikacją,
widoczny stan połączenia i ostatniej synchronizacji.

Budowanie: GitHub Actions `.github/workflows/android-enterprise.yml` (artefakt `RENGER_ANDROID`).
Lokalnie: `flutter create --platforms=android --org pl.sknexilis --project-name renger_nfc_patrol .`, uprawnienia jak w workflow, `flutter build apk --release`.

**Stan (2026-12-20): kod napisany, NIESKOMPILOWANY** – w tej sesji nie było dostępu do Flutter/Android SDK, a GitHub Actions jest wstrzymany (B9).
Pierwsze budowanie może wymagać poprawek zgłoszonych przez `flutter analyze`.
Podpis APK: domyślnie klucz debug z `flutter create` – do wdrożenia potrzebny klucz podpisu SK Nexilis (B6).
