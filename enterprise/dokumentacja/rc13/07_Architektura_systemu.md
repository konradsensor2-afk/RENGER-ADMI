# Architektura systemu RENGER RC 1.3

```
  Telefony Android          Stanowiska Windows (x64 / ia32)           Przeglądarka
  RENGER NFC Patrol 4.1     Manager · Ochrona · Administrator Studio   Manager Online
        │                   · Server Configuration                     · Administrator Studio
        └──────────────── HTTPS (TLS ≥ 1.2), klucz publiczny + token użytkownika ───────────────┐
                                                                                               ▼
   ┌──────────────── Serwer RENGER: Supabase Cloud SK Nexilis  ALBO  Supabase Self-Hosted ───────────────┐
   │ Auth (konta z zaproszeń, 2FA TOTP)   PostgreSQL + RLS (schemat sk_*, migracje 0001–0006)           │
   │ Realtime   PostgREST   Funkcje serwera: storage-gateway · admin-invite · admin-mfa-reset ·          │
   │                                         admin-backup · mail-intake                                │
   └───────────────────────────────┬──────────────────────────────────────────────────────────────────┘
                                   │ warstwa integracyjna magazynów (storage-gateway, sekrety tylko na serwerze)
        ┌──────────────┬───────────┼──────────────┬───────────────┬────────────────┐
   Supabase Storage  RENGER Storage Agent       Amazon S3     Cloudflare R2   Azure Blob
   (sk-files/backups) dysk serwera / NAS SMB
```

## Zasady
- **Trzy osobne ustawienia:** baza danych, uwierzytelnianie, magazyn plików (tabela `sk_infra_profile` + `sk_storage_targets` + `sk_storage_routes`).
- **11 kategorii danych** z niezależnym miejscem zapisu: baza, konta, awizacje, zdjęcia ANPR, zdjęcia incydentów, PDF, raporty, historia patroli NFC, wiadomości, dzienniki, kopie.
- **Indeks plików** `sk_objects`: SHA-256, rozmiar, magazyn, termin usunięcia – integralność, deduplikacja (kolejka offline), retencja, migracje.
- Uprawnienia sprawdza **baza** (`sk_storage_authorize` z tokenem użytkownika): patrol zapisuje tylko we własnym katalogu, zdjęcie pojazdu wymaga ręcznej zgody, kopie i usuwanie tylko Super Admin z 2FA.
- Zmiany infrastruktury: Super Admin + świeży kod 2FA, wpis w dzienniku audytu (tylko do dopisywania).
- Zgodność wstecz: pliki sprzed RC 1.3 są czytane z bieżącego magazynu kategorii; aplikacje działają też, gdy funkcja storage-gateway nie została jeszcze wdrożona (Supabase Storage).
- Brak telemetrii i ukrytego dostępu CCTVG.

## Synchronizacja i praca bez połączenia
Telefony i Operacje (Manager/Ochrona) zapisują operacje w kolejce lokalnej z identyfikatorem `client_uuid`; po odzyskaniu połączenia kolejka jest wysyłana ponownie. Duplikaty są odrzucane w bazie (`on conflict`) i w magazynie (ten sam plik = ta sama suma SHA-256). Stan połączenia i czas ostatniej synchronizacji są widoczne w aplikacjach i w Administrator Studio.
