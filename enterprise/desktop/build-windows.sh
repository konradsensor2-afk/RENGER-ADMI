#!/usr/bin/env bash
# RC 1.3: buduje programy Windows w DWÓCH architekturach – x64 (specyfikacja RC 1.3) i ia32 (32-bit, starsze stanowiska) –
# na Linuksie lub Windows (Git Bash), bez Wine:
#  1) electron-builder pakuje każdy program (target "dir"),
#  2) makensis tworzy instalatory i START_RENGER.exe.
# Wynik (dist/out):
#   01_WINDOWS/x64|ia32/RENGER_MANAGER_Setup.exe, RENGER_OCHRONA_Setup.exe, RENGER_ADMINISTRATOR_STUDIO_Setup.exe
#   04_SERVER_CONFIGURATION/x64|ia32/RENGER_SERVER_CONFIGURATION_Setup.exe + diagnostyka.ps1
#   START_RENGER.exe, SHA256SUMS.txt, RAPORT_KOMPILACJI.txt
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(node -p 'require("./package.json").version')"
ARCHS="${ARCHS:-x64 ia32}"
node prepare.js
for arch in $ARCHS; do
  [ "${SKIP_PACKAGING:-0}" = 1 ] && break
  for app in manager ochrona studio serwer; do
    npx electron-builder --win dir "--$arch" --config "build-$app.json" "--config.directories.output=dist/$app-$arch" --publish never
  done
done
# NSIS: z pamięci podręcznej electron-builder albo systemowy (apt install nsis / Windows: NSIS 3)
NSISDIR="${NSISDIR:-$(ls -d "$HOME"/.cache/electron-builder/nsis/nsis-3* 2>/dev/null | head -1 || true)}"
MAKENSIS="${MAKENSIS:-${NSISDIR:+$NSISDIR/linux/makensis}}"
[ -n "$MAKENSIS" ] && [ -x "$MAKENSIS" ] || MAKENSIS="$(command -v makensis || true)"
[ -n "$MAKENSIS" ] || { echo "Brak makensis (NSIS 3) – zainstaluj: apt install nsis" >&2; exit 2; }
if [ -n "$NSISDIR" ]; then export NSISDIR; else unset NSISDIR; fi
OUT=dist/out; [ "${ONLY_START:-0}" = 1 ] || rm -rf "$OUT"; mkdir -p "$OUT"
unpacked() { [ "$2" = x64 ] && echo "$PWD/dist/$1-$2/win-unpacked" || echo "$PWD/dist/$1-$2/win-ia32-unpacked"; }
build() { # klucz, arch, nazwa produktu, katalog wynikowy, plik
  mkdir -p "$OUT/$4/$2"
  "$MAKENSIS" -V2 -DPRODUCT="$3" -DEXE_NAME="$3.exe" -DSRC_DIR="$(unpacked "$1" "$2")" -DARCH="$2" \
    -DOUTFILE="$PWD/$OUT/$4/$2/$5" -DICON="$PWD/build/icon.ico" -DLICENSE="$PWD/LICENCJA.txt" -DVERSION="$VERSION" installer/renger_app.nsi
}
for arch in $ARCHS; do
  [ "${ONLY_START:-0}" = 1 ] && break
  build manager "$arch" "RENGER MANAGER" 01_WINDOWS RENGER_MANAGER_Setup.exe
  build ochrona "$arch" "RENGER OCHRONA" 01_WINDOWS RENGER_OCHRONA_Setup.exe
  build studio  "$arch" "RENGER ADMINISTRATOR STUDIO" 01_WINDOWS RENGER_ADMINISTRATOR_STUDIO_Setup.exe
  build serwer  "$arch" "RENGER SERVER CONFIGURATION" 04_SERVER_CONFIGURATION RENGER_SERVER_CONFIGURATION_Setup.exe
done
cp installer/diagnostyka.ps1 installer/sprawdz_sumy.ps1 "$OUT/04_SERVER_CONFIGURATION/"
"$MAKENSIS" -V2 -DOUTFILE="$PWD/$OUT/START_RENGER.exe" -DICON="$PWD/build/icon.ico" -DVERSION="$VERSION" installer/start.nsi
(cd "$OUT" && find . -name '*.exe' | sort | xargs sha256sum > SHA256SUMS.txt && cat SHA256SUMS.txt)
{
  echo "RENGER RC 1.3 – raport kompilacji programów Windows"
  echo "Data: $(date -Iseconds)   Wersja: $VERSION   Host: $(uname -srm)"
  echo "Electron: $(node -p 'require("./node_modules/electron/package.json").version')   electron-builder: $(node -p 'require("./node_modules/electron-builder/package.json").version')   NSIS: $("$MAKENSIS" -VERSION 2>/dev/null)"
  echo "Architektury: $ARCHS"
  for f in $(cd "$OUT" && find . -name '*.exe' | sort); do
    echo "$f  $(stat -c %s "$OUT/$f") B  $(file -b "$OUT/$f" | cut -c1-60)"
  done
  echo "PODPIS CYFROWY: brak komercyjnego certyfikatu – po kompilacji podpis TESTOWY (podpisz_testowo.sh, RAPORT_PODPISOW.txt)."
} > "$OUT/RAPORT_KOMPILACJI.txt"
echo "UWAGA: instalatory NIE są podpisane cyfrowo (brak certyfikatu podpisu kodu)."
