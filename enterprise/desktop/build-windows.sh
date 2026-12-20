#!/usr/bin/env bash
# Buduje instalatory Windows 32-bit (ia32) na Linuksie lub Windows (Git Bash) bez Wine:
#  1) electron-builder pakuje każdy program (target "dir"),
#  2) makensis tworzy instalatory i START.exe.
# Wynik: dist/out/01_START/START.exe, dist/out/02_WINDOWS/*_Setup.exe, SHA256SUMS.txt
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(node -p 'require("./package.json").version')"
node prepare.js
for app in ochrona manager konfigurator; do
  npx electron-builder --win dir --ia32 --config "build-$app.json" --publish never
done
NSISDIR="${NSISDIR:-$(ls -d "$HOME"/.cache/electron-builder/nsis/nsis-3* 2>/dev/null | head -1)}"
MAKENSIS="${MAKENSIS:-$NSISDIR/linux/makensis}"
[ -x "$MAKENSIS" ] || MAKENSIS="$(command -v makensis)"
export NSISDIR
OUT=dist/out; rm -rf "$OUT"; mkdir -p "$OUT/01_START" "$OUT/02_WINDOWS"
build() { # klucz, nazwa produktu, plik wynikowy
  "$MAKENSIS" -V2 -DPRODUCT="$2" -DEXE_NAME="$2.exe" -DSRC_DIR="$PWD/dist/$1/win-ia32-unpacked" \
    -DOUTFILE="$PWD/$OUT/02_WINDOWS/$3" -DICON="$PWD/build/icon.ico" -DLICENSE="$PWD/LICENCJA.txt" -DVERSION="$VERSION" installer/renger_app.nsi
}
build ochrona "RENGER OCHRONA" RENGER_OCHRONA_Setup.exe
build manager "RENGER MANAGER" RENGER_MANAGER_Setup.exe
build konfigurator "RENGER KONFIGURATOR SERWERA" KONFIGURATOR_SERWERA_Setup.exe
"$MAKENSIS" -V2 -DOUTFILE="$PWD/$OUT/01_START/START.exe" -DICON="$PWD/build/icon.ico" -DVERSION="$VERSION" installer/start.nsi
(cd "$OUT" && sha256sum 01_START/*.exe 02_WINDOWS/*.exe > SHA256SUMS.txt && cat SHA256SUMS.txt)
echo "UWAGA: instalatory NIE są podpisane cyfrowo (brak certyfikatu podpisu kodu)."
