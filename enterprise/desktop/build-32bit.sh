#!/usr/bin/env bash
# RC 1.5: trzy osobne instalatory 32-bitowe (Windows 10/11, 32 i 64 bity) – po jednym na program, bez listy wyboru.
# Wynik: dist/out32/RENGER_{KONFIGURACJA_SERWERA,MANAGER,OCHRONA}_32bit.exe + SHA256SUMS.txt
# SKIP_PACKAGING=1 używa istniejącego dist/suite-ia32.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="$(node -p 'require("./package.json").version')"
if [ "${SKIP_PACKAGING:-0}" != 1 ]; then
  node prepare.js
  npx electron-builder --win dir --ia32 --config build-suite.json --config.directories.output=dist/suite-ia32 --publish never
fi
MAKENSIS="${MAKENSIS:-$(command -v makensis)}"
SRC="$PWD/dist/suite-ia32/win-ia32-unpacked"; [ -f "$SRC/RENGER.exe" ] || { echo "Brak $SRC" >&2; exit 2; }
OUT="$PWD/dist/out32"; rm -rf "$OUT"; mkdir -p "$OUT"
jeden() { "$MAKENSIS" -V2 -DSRC_DIR="$SRC" -DARCH=ia32 -DONLY="$1" "-DONLY_NAME=$2" -DOUTFILE="$OUT/$3" \
  -DICON="$PWD/build/icon.ico" -DLICENSE="$PWD/LICENCJA.txt" -DVERSION="$VERSION" installer/renger_suite.nsi; }
jeden serwer "RENGER Konfiguracja serwera" RENGER_KONFIGURACJA_SERWERA_32bit.exe & p1=$!
jeden manager "RENGER Manager" RENGER_MANAGER_32bit.exe & p2=$!
wait $p1; wait $p2
jeden ochrona "RENGER Ochrona" RENGER_OCHRONA_32bit.exe
(cd "$OUT" && sha256sum *.exe > SHA256SUMS.txt && cat SHA256SUMS.txt)
