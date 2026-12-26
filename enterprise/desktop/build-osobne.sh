#!/usr/bin/env bash
# RC 1.5: trzy osobne instalatory (Windows 10/11) – po jednym na program, bez listy wyboru.
# Użycie: ./build-osobne.sh   (tylko 32-bit – decyzja właściciela 2026-12-26; działa też na 64-bitowym Windows)
# Wynik: dist/out32/RENGER_{KONFIGURACJA_SERWERA,MANAGER,OCHRONA,WERSJA_TESTOWA}_32bit.exe + SHA256SUMS.txt
# SKIP_PACKAGING=1 używa istniejącego dist/suite-<arch>. Potem podpis: OUT=dist/out32 ./podpisz_testowo.sh
set -euo pipefail
cd "$(dirname "$0")"
[ "${1:-32}" = 32 ] || { echo "RENGER budujemy tylko w wersji 32-bitowej" >&2; exit 2; }
ARCH=ia32; DIR=win-ia32-unpacked; B=32
VERSION="$(node -p 'require("./package.json").version')"
if [ "${SKIP_PACKAGING:-0}" != 1 ]; then
  node prepare.js
  npx electron-builder --win dir "--$ARCH" --config build-suite.json "--config.directories.output=dist/suite-$ARCH" --publish never
fi
MAKENSIS="${MAKENSIS:-$(command -v makensis)}"
SRC="$PWD/dist/suite-$ARCH/$DIR"; [ -f "$SRC/RENGER.exe" ] || { echo "Brak $SRC" >&2; exit 2; }
OUT="$PWD/dist/out$B"; rm -rf "$OUT"; mkdir -p "$OUT"
jeden() { "$MAKENSIS" -V2 -DSRC_DIR="$SRC" -DARCH="$ARCH" -DONLY="$1" "-DONLY_NAME=$2" -DOUTFILE="$OUT/$3" \
  -DICON="$PWD/build/icon.ico" -DLICENSE="$PWD/LICENCJA.txt" -DVERSION="$VERSION" installer/renger_suite.nsi; }
jeden serwer "RENGER Konfiguracja serwera" "RENGER_KONFIGURACJA_SERWERA_${B}bit.exe" & p1=$!
jeden manager "RENGER Manager" "RENGER_MANAGER_${B}bit.exe" & p2=$!
wait $p1; wait $p2
jeden ochrona "RENGER Ochrona" "RENGER_OCHRONA_${B}bit.exe"
# Wersja testowa: ten sam program z osobną nazwą, danymi i portami (rengerTest), trzy programy w jednym instalatorze
if [ "${SKIP_PACKAGING:-0}" != 1 ]; then npx electron-builder --win dir "--$ARCH" --config build-suite.json "--config.directories.output=dist/suite-test-$ARCH" --config.extraMetadata.rengerTest=true --publish never; fi
"$MAKENSIS" -V2 -DTEST -DSRC_DIR="$PWD/dist/suite-test-$ARCH/$DIR" -DARCH="$ARCH" -DONLY=test "-DONLY_NAME=RENGER TEST" -DOUTFILE="$OUT/RENGER_WERSJA_TESTOWA_${B}bit.exe" -DICON="$PWD/build/icon.ico" -DLICENSE="$PWD/LICENCJA.txt" -DVERSION="$VERSION" installer/renger_suite.nsi
(cd "$OUT" && sha256sum *.exe > SHA256SUMS.txt && cat SHA256SUMS.txt)
