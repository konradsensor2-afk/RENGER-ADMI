SK NEXILIS POLAND · RENGER SECURITY ENTERPRISE
RC 1.3 – Enterprise Multi-Server Edition · By CCTVG
Producent: CCTVG – Konrad Szewc · Klient docelowy: SK Nexilis
=====================================================================

START: uruchom START_RENGER.exe (ręcznie – nośnik nie ma autostartu).
Najpierw: „Sprawdź sumy SHA-256 nośnika”.

START_RENGER.exe ............ kreator: 11 kroków (programy, Android, serwer, tryb hybrydowy, magazyny,
                              diagnostyka, dokumentacja i filmy, kopie zapasowe)
01_WINDOWS\x64 | ia32 ....... RENGER_SETUP_x64.exe / RENGER_SETUP_ia32.exe – JEDEN instalator wszystkich programów:
                              Manager, Ochrona, Administrator Studio, Server Configuration (zaznacz na liście)
02_ANDROID .................. RENGER_ANDROID_ARM64.apk – RENGER NFC Patrol na telefony (patrz STAN_APK.txt)
03_SERVER ................... serwer własny: Supabase Self-Hosted + RENGER (Linux / VM), migracje SQL,
                              funkcje serwera, Storage Agent (NAS/SMB), kopie, przywracanie
04_SERVER_CONFIGURATION ..... diagnostyka.ps1, sprawdz_sumy.ps1 (program Server Configuration jest w RENGER_SETUP)
05_DOKUMENTACJA ............. 11 instrukcji PDF dla informatyka SK Nexilis
06_FILMY_INSTRUKTAZOWE ...... film demonstracyjny Server Configuration (MP4 + napisy) – patrz CZYTAJ_MNIE
07_CERTYFIKATY .............. informacja o podpisach (podpis TESTOWY – nie jest zaufanym certyfikatem producenta)
08_TESTY .................... wyniki testów automatycznych, raport kompilacji, lista testów u klienta
09_KOD_ZRODLOWY ............. pełny kod źródłowy RC 1.3
10_BACKUP ................... kopia wejściowa RENGER_kod_zrodlowy_394c59f.zip + sumy SHA-256
SHA256SUMS.txt .............. sumy kontrolne wszystkich plików
CHANGELOG.txt ............... zmiany względem 394c59f

W paczce NIE MA haseł produkcyjnych, prywatnych kluczy podpisujących ani danych klientów.
Hasła i klucze serwera generuje instalator lokalnie na serwerze SK Nexilis.
CCTVG nie ma ukrytego dostępu do danych; brak telemetrii bez zgody klienta.
