#!/usr/bin/env bash
# Jeden prosty instalator 32-bit z serwerem i CCTVG Upgraderem oraz osobna wersja testowa.
# Wynik: dist/out32/RENGER_INSTALATOR_<wersja>_32bit.exe, dist/out32/RENGER_WERSJA_TESTOWA_32bit.exe
set -euo pipefail
cd "$(dirname "$0")"
V="$(node -p 'require("./package.json").version')"; OUT="$PWD/dist/out32"; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; mkdir -p "$OUT"
if [ "${SKIP_PACKAGING:-0}" != 1 ]; then
  node prepare.js
  npx electron-builder --win dir --ia32 --config build-suite.json --config.directories.output=dist/suite-ia32 --publish never
  npx electron-builder --win dir --ia32 --config build-suite.json --config.directories.output=dist/suite-test-ia32 --config.extraMetadata.rengerTest=true --publish never
fi
W=(-V2 "-DICON=$PWD/build/icon.ico" "-DVERSION=$V")
makensis "${W[@]}" "-DOUTFILE=$T/start.exe" installer/renger_start.nsi
makensis "${W[@]}" "-DSRC_DIR=$PWD/dist/suite-ia32/win-ia32-unpacked" "-DSTART_EXE=$T/start.exe" "-DLICENSE=$PWD/LICENCJA.txt" "-DOUTFILE=$T/RENGER_$V.exe" installer/renger_prosty.nsi
# kod cctvg-renger = taki sam, jaki panel Upgradera nadaje programowi o nazwie „RENGER”
node dolacz_upgrader.js "$T/RENGER_$V.exe" "$OUT/RENGER_INSTALATOR_${V}_32bit.exe" cctvg-renger RENGER "$V"
makensis "${W[@]}" -DTEST -DARCH=ia32 -DONLY=test "-DONLY_NAME=RENGER TEST" "-DSRC_DIR=$PWD/dist/suite-test-ia32/win-ia32-unpacked" "-DLICENSE=$PWD/LICENCJA.txt" "-DOUTFILE=$OUT/RENGER_WERSJA_TESTOWA_${V}_32bit.exe" installer/renger_suite.nsi
(cd "$OUT" && sha256sum *.exe | tee SHA256SUMS.txt)
