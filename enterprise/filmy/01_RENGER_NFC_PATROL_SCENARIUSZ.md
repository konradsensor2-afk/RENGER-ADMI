# 01_RENGER_NFC_PATROL_INSTRUKCJA – scenariusz, tekst lektora, napisy (film do nagrania)

**Stan:** filmu MP4 NIE nagrano. Aplikacja Android 4.0 nie jest jeszcze zbudowana (GitHub Actions wstrzymany – B9),
a nagranie ma pokazywać rzeczywistą aplikację na telefonie. Ten scenariusz jest gotowy do nagrania po zbudowaniu APK.

**Nagranie:** telefon Android, `scrcpy --record 01_RENGER_NFC_PATROL_INSTRUKCJA.mp4 --max-size 1920` (Full HD, pionowy obraz na tle 1920×1080),
dane fikcyjne (konto patrol1@…, tablice testowe), tagi NFC testowe. Napisy: plik `01_RENGER_NFC_PATROL_INSTRUKCJA.srt`
(z poniższych kwestii), wbudowanie: `ffmpeg -i nagranie.mp4 -vf subtitles=01_….srt -c:v libx264 -crf 22 wynik.mp4`.
Czołówka „SK NEXILIS POLAND”, zakończenie „By CCTVG” – plansze jak w filmach 02–04. Czas docelowy: 6–10 min.

| # | Czas | Obraz | Lektor / napis |
|---|---|---|---|
| 1 | 0:00 | Czołówka | SK NEXILIS POLAND – RENGER NFC Patrol. Instrukcja dla pracownika patrolu. |
| 2 | 0:10 | Kod QR na kartce / ekranie | Instalację zaczynasz od zeskanowania kodu QR otrzymanego od administratora. Link działa tylko przez kilka dni. |
| 3 | 0:35 | Pobieranie APK, zgoda na instalację | Pobierz plik RENGER_ANDROID.apk i zezwól na instalację z tego źródła. Aplikacja nie jest w Sklepie Play. |
| 4 | 1:05 | Ekran pierwszego uruchomienia | Wpisz adres projektu i klucz publiczny podane przez administratora. Robisz to tylko raz. |
| 5 | 1:30 | Logowanie, nazwa telefonu | Zaloguj się własnym e-mailem i hasłem. Nadaj nazwę telefonu, np. Telefon 1. |
| 6 | 1:55 | Ekran „czeka na akceptację” | Telefon czeka na akceptację Super Administratora. Po akceptacji kliknij Sprawdź ponownie. |
| 7 | 2:20 | Ekran główny, pasek stanu | Zielony pasek ONLINE i czas ostatniej synchronizacji. Bez internetu pasek jest czerwony, a wpisy czekają w kolejce. |
| 8 | 2:45 | ROZPOCZNIJ SŁUŻBĘ | Rozpocznij służbę. Telefon pobierze trasy, punkty, awizacje na dziś i procedury – także do pracy offline. |
| 9 | 3:10 | Patrol NFC – wybór trasy | Wybierz trasę i kliknij Rozpocznij patrol. |
| 10 | 3:30 | Przyłożenie do tagu | Przyłóż telefon do punktu NFC. Zielony komunikat i drgnięcie telefonu potwierdzają odczyt. Pasek pokazuje postęp. |
| 11 | 4:10 | Zakończenie z pominiętym punktem | Kończąc patrol z pominiętym punktem, zobaczysz ostrzeżenie. Komendant dostanie powiadomienie. |
| 12 | 4:40 | Kontrola pojazdu – zdjęcie | Kontrola pojazdu: zrób zdjęcie tablicy. Aplikacja odczyta numer w telefonie, bez internetu. Popraw go, jeśli trzeba. |
| 13 | 5:15 | Pojazd awizowany | Sprawdź awizację. Zielony komunikat – pojazd awizowany. Zapisz kontrolę. |
| 14 | 5:40 | Pojazd nieawizowany | Czerwony komunikat, sygnał i wibracja – brak awizacji. Decyzja o wjeździe należy do ochrony. |
| 15 | 6:05 | Okno zgody na zdjęcie | Zdjęcie pojazdu wyślesz tylko wtedy, gdy sam zdecydujesz: przycisk Wyślij zdjęcie i potwierdzenie. |
| 16 | 6:35 | Zgłoszenie | Zgłoszenie: kategoria, priorytet, miejsce, opis i opcjonalne zdjęcie. Przełącznik „alarm pożarowy” tylko rejestruje alarm. |
| 17 | 7:10 | Polecenia | Polecenie od Komendanta: potwierdź odbiór, przyjmij, rozpocznij, zgłoś wykonanie. |
| 18 | 7:40 | Procedury | Procedury są dostępne offline. Przeczytaj i potwierdź zapoznanie. |
| 19 | 8:00 | SOS | SOS: przycisk i potwierdzenie. Bez internetu SOS czeka w kolejce – wtedy zadzwoń do ochrony. |
| 20 | 8:25 | Tryb samolotowy → wpis → powrót sieci | Pracujesz offline: wpisy czekają w kolejce. Po powrocie sieci wysyłają się same, bez duplikatów. |
| 21 | 9:00 | ZAKOŃCZ SŁUŻBĘ | Na koniec zakończ służbę i sprawdź, czy kolejka jest pusta. |
| 22 | 9:20 | Plansza końcowa | By CCTVG. |
