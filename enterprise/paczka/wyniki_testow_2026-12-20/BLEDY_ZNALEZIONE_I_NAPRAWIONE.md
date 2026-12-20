# Błędy znalezione testami i naprawione (20.12.2026)
1. Polecenia: porównanie z NULL pozwalało osobie spoza odbiorców zmienić status polecenia (test 41) – naprawione, testy regresji 78a–78d.
2. Funkcje bazy były wywoływalne przez rolę anonimową – zablokowane dla wszystkich funkcji sk_*.
3. Poczta: brak wyniku DMARC (NULL) przepuszczał wiadomość niezweryfikowaną (test 06) – naprawione.
4. Operacje: puste daty w nowej awizacji blokowały zapis formularza (test UI 09) – naprawione.
5. Widok „pojazdy na terenie” pokazywał pojazd po wyjeździe – naprawione (test 31a).
6. Programy Windows: każdy program ma osobny magazyn ustawień – dodano własny ekran pierwszej konfiguracji (test dymny Electron).
# Znane ograniczenia (nie błędy)
- Microsoft 365 (IMAP z OAuth) nieobsługiwany; wysyłka e-maili SMTP z Managera – niezrobiona; grafik służb – niezrobiony.
- Instalatory niepodpisane; APK niezbudowany; filmy bez głosu lektora; testy fizyczne niewykonane.
