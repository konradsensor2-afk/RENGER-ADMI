#!/usr/bin/env bash
# Składa paczkę końcową CCTVG_SK_NEXILIS_FINAL.zip (wersja na pendrive, „USB Edition”).
# Wymaga: zbudowanych instalatorów (enterprise/desktop/dist/out), filmów (FILMY_DIR), dokumentacji (DOK_DIR), wyników testów (TESTY_DIR).
set -euo pipefail
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="${1:-$REPO/../paczka_out}"; FILMY_DIR="${FILMY_DIR:?}"; DOK_DIR="${DOK_DIR:?}"; TESTY_DIR="${TESTY_DIR:?}"
P="$OUT/CCTVG_SK_NEXILIS_FINAL"; rm -rf "$P"; mkdir -p "$P"/{01_START,02_WINDOWS,03_ANDROID,04_MANAGER_ONLINE,05_SUPABASE,06_FILMY,07_DOKUMENTACJA,08_SOURCE_CODE,09_TESTY}
D="$REPO/enterprise/desktop/dist/out"
cp "$D/01_START/START.exe" "$P/01_START/"
cp "$D/02_WINDOWS/"*.exe "$P/02_WINDOWS/"
cp "$REPO/enterprise/android/README.md" "$P/03_ANDROID/CZYTAJ_MNIE_ANDROID.md"
cp -r "$REPO/enterprise/manager-online/admin-studio" "$REPO/enterprise/manager-online/operacje" "$P/04_MANAGER_ONLINE/"
rm -f "$P/04_MANAGER_ONLINE/admin-studio/config.js"
mkdir -p "$P/05_SUPABASE/functions"
cp -r "$REPO/enterprise/supabase/migrations" "$REPO/enterprise/supabase/tests" "$P/05_SUPABASE/"
(cd "$REPO/enterprise/supabase/functions" && find . -path ./mail-intake/node_modules -prune -o -type f -print | grep -v node_modules | cpio -pdm --quiet "$P/05_SUPABASE/functions")
cp "$REPO/docs/WDROZENIE_SUPABASE.md" "$REPO/docs/KONFIGURACJA_POCZTY.md" "$P/05_SUPABASE/"
cp "$FILMY_DIR"/*.mp4 "$FILMY_DIR"/*.srt "$FILMY_DIR"/*_LEKTOR.txt "$P/06_FILMY/" 2>/dev/null || true
cp "$REPO/enterprise/filmy/01_RENGER_NFC_PATROL_"* "$REPO/enterprise/filmy/nagraj.py" "$P/06_FILMY/"
cp "$DOK_DIR/RENGER_Przewodnik_Adam_Burdzy.docx" "$DOK_DIR"/*.pdf "$P/07_DOKUMENTACJA/"
cp "$REPO/docs/"*.md "$P/07_DOKUMENTACJA/"
(cd "$REPO" && git archive --format=zip --prefix=RENGER-ADMI/ -o "$P/08_SOURCE_CODE/RENGER_kod_zrodlowy_$(git rev-parse --short HEAD).zip" HEAD)
cp "$REPO/backups/2026-12-20/"*.tar.gz "$REPO/backups/2026-12-20/SHA256SUMS.txt" "$REPO/backups/2026-12-20/WERSJE.txt" "$P/08_SOURCE_CODE/" 2>/dev/null || true
cp "$TESTY_DIR"/* "$P/09_TESTY/"
cp "$REPO/TESTY.md" "$REPO/POSTEP_PRAC.md" "$REPO/TODO.md" "$REPO/CHANGELOG.md" "$P/09_TESTY/"
cp "$REPO/enterprise/paczka/CZYTAJ_MNIE.txt" "$P/"
cp "$REPO/enterprise/paczka/START_CZYTAJ.txt" "$P/01_START/CZYTAJ_MNIE.txt"
(cd "$P" && find . -type f ! -name SHA256SUMS.txt -print0 | sort -z | xargs -0 sha256sum > 09_TESTY/SHA256SUMS.txt)
(cd "$OUT" && rm -f CCTVG_SK_NEXILIS_FINAL.zip && zip -qr -9 CCTVG_SK_NEXILIS_FINAL.zip CCTVG_SK_NEXILIS_FINAL && sha256sum CCTVG_SK_NEXILIS_FINAL.zip > CCTVG_SK_NEXILIS_FINAL.zip.sha256)
ls -la "$OUT"
