# RENGER MANAGER — Paczka na GitHub (Budowanie instalatora .EXE)

Gotowe repozytorium aplikacji desktopowej Windows (**RENGER MANAGER**) oparte na **Electron + electron-builder** z automatycznym budowaniem pliku `.exe` przez **GitHub Actions**.

## Zawartość paczki
- `index.html` — pełny interfejs RENGER MANAGER (Supabase, Live Sync 15s, Chmura Google, Prosty Gmail bez synchronizacji, Serwer firmowy, Rejestracja i Logowanie, Numer alarmowy).
- `main.js` — główny proces aplikacji okienkowej Windows (Electron) obsługujący zewnętrzne linki (Gmail, `tel:`, `sms:`).
- `preload.js` — bezpieczny mostek `contextIsolation`.
- `package.json` — konfiguracja `electron-builder` (tworzy klasyczny instalator `Setup.exe` oraz wersję `Portable.exe`).
- `.github/workflows/build-exe.yml` — automatyczny skrypt **GitHub Actions**, który po wrzuceniu plików na GitHub sam kompiluje gotowe pliki `.exe` w chmurze.

## Jak zrobić plik `.exe` przez GitHub (bez instalowania czegokolwiek na komputerze):
1. Utwórz nowe repozytorium na **GitHubie** (np. `renger-manager-desktop`).
2. Rozpakuj tę paczkę `.zip` i wrzuć wszystkie pliki (razem z ukrytym folderem `.github/workflows/build-exe.yml`) do repozytorium na GitHubie (`git push` lub przez „Upload files”).
3. Wejdź w zakładkę **Actions** w swoim repozytorium na GitHubie → wybierz **Build Windows EXE (RENGER MANAGER)** (uruchomi się automatycznie po `push` lub kliknij **Run workflow**).
4. Po ok. 2 minutach wejdź w zakończone zadanie i na dole w sekcji **Artifacts** pobierz **`RENGER-MANAGER-Windows-EXE`** zawierające gotowy instalator `.exe`!

## Budowanie lokalne na Windows (opcjonalnie):
```bash
npm install
npm run dist:win
```
Gotowe pliki `.exe` pojawią się w folderze `dist/`.
