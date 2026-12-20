#!/usr/bin/env bash
# RC 1.3: składa RENGER_SK_NEXILIS_USB_RC_1.3_ENTERPRISE.zip (struktura ze specyfikacji RC 1.3).
# Wymaga: zbudowanych programów Windows (enterprise/desktop/dist/out), PDF dokumentacji (DOK_DIR), filmów (FILMY_DIR),
# wyników testów (TESTY_DIR), archiwum wejściowego (BACKUP_ZIP). Bez haseł produkcyjnych, kluczy prywatnych i danych klientów.
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"; E="$REPO/enterprise"
OUT="${1:?Podaj katalog wyjściowy}"; DOK_DIR="${DOK_DIR:?}"; FILMY_DIR="${FILMY_DIR:?}"; TESTY_DIR="${TESTY_DIR:?}"; BACKUP_ZIP="${BACKUP_ZIP:?}"
NAME="RENGER_SK_NEXILIS_USB_RC_1.3_ENTERPRISE"; P="$OUT/$NAME"
rm -rf "$P"; mkdir -p "$P"/{01_WINDOWS,02_ANDROID,03_SERVER,04_SERVER_CONFIGURATION,05_DOKUMENTACJA,06_FILMY_INSTRUKTAZOWE,07_CERTYFIKATY,08_TESTY,09_KOD_ZRODLOWY,10_BACKUP}
D="$E/desktop/dist/out"
cp "$D/START_RENGER.exe" "$P/"
cp -R "$D/01_WINDOWS/." "$P/01_WINDOWS/"
cp -R "$D/04_SERVER_CONFIGURATION/." "$P/04_SERVER_CONFIGURATION/"
cp "$D/RAPORT_KOMPILACJI.txt" "$P/08_TESTY/"
[ -f "$D/RAPORT_PODPISOW.txt" ] && cp "$D/RAPORT_PODPISOW.txt" "$P/07_CERTYFIKATY/"
[ -f "$D/RENGER_TEST_CODE_SIGNING.cer" ] && cp "$D/RENGER_TEST_CODE_SIGNING.cer" "$P/07_CERTYFIKATY/"
cp "$E/paczka/rc13/07_CERTYFIKATY_CZYTAJ.txt" "$P/07_CERTYFIKATY/CZYTAJ_MNIE.txt"
# Android
cp "$E/android/README.md" "$P/02_ANDROID/CZYTAJ_MNIE_ANDROID.md"
cp "$E/paczka/rc13/02_ANDROID_STAN.txt" "$P/02_ANDROID/STAN_APK.txt"
ls "$E"/android/RENGER_ANDROID_ARM64.apk* >/dev/null 2>&1 && cp "$E"/android/RENGER_ANDROID_ARM64.apk* "$P/02_ANDROID/"
# Serwer
"$E/server/zbuduj_pakiet_serwera.sh" "$P/03_SERVER" >/dev/null
# Dokumentacja, filmy, testy
cp "$DOK_DIR"/*.pdf "$P/05_DOKUMENTACJA/"
cp "$E/dokumentacja/rc13/"*.md "$P/05_DOKUMENTACJA/" && mkdir -p "$P/05_DOKUMENTACJA/zrodla_md" && mv "$P/05_DOKUMENTACJA/"*.md "$P/05_DOKUMENTACJA/zrodla_md/"
cp "$FILMY_DIR"/* "$P/06_FILMY_INSTRUKTAZOWE/"
cp "$E/paczka/rc13/06_FILMY_CZYTAJ.txt" "$P/06_FILMY_INSTRUKTAZOWE/CZYTAJ_MNIE.txt"
cp "$E/filmy/01_RENGER_NFC_PATROL_"* "$E/filmy/nagraj_rc13.py" "$E/filmy/nagraj_filmy_aplikacji.py" "$E/filmy/zloz_film_zestawu.py" "$P/06_FILMY_INSTRUKTAZOWE/"
cp "$TESTY_DIR"/* "$P/08_TESTY/"
cp "$REPO/TESTY.md" "$P/08_TESTY/TESTY_HISTORIA.md"
cp "$E/paczka/rc13/TESTY_DO_WYKONANIA_U_KLIENTA.md" "$P/08_TESTY/"
# Kod źródłowy (bieżący commit) + kopia wejściowa
(cd "$REPO" && git archive --format=zip --prefix=RENGER-ADMI/ -o "$P/09_KOD_ZRODLOWY/RENGER_kod_zrodlowy_RC13_$(git rev-parse --short HEAD).zip" HEAD)
cp "$BACKUP_ZIP" "$P/10_BACKUP/RENGER_kod_zrodlowy_394c59f.zip"
cp "$REPO/backups/2026-12-20-rc13/"* "$P/10_BACKUP/"
# Pliki główne
cp "$E/paczka/rc13/README.txt" "$P/README.txt"
cp "$E/paczka/rc13/CHANGELOG.txt" "$P/CHANGELOG.txt"
# Kontrola: żadnych sekretów / kluczy prywatnych w paczce
if grep -rIlE "BEGIN (RSA |EC |ENCRYPTED )?PRIVATE KEY|service_role\"?\s*:\s*\"ey|sb_secret_[A-Za-z0-9]{20}" "$P" --exclude=*.zip --exclude=*.exe --exclude=*.mp4 --exclude=*.pdf; then
  echo "STOP: w paczce wykryto klucz prywatny lub sekret" >&2; exit 3; fi
(cd "$P" && find . -type f ! -name SHA256SUMS.txt -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS.txt)
(cd "$OUT" && rm -f "$NAME.zip" && zip -qr -9 "$NAME.zip" "$NAME" && sha256sum "$NAME.zip" > "$NAME.zip.sha256")
ls -la "$OUT"; cat "$OUT/$NAME.zip.sha256"
