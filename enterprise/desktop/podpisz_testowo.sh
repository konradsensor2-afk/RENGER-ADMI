#!/usr/bin/env bash
# RC 1.6: podpis TESTOWY instalatorów (brak komercyjnego certyfikatu podpisywania kodu).
# Certyfikat samopodpisany „RENGER TEST CODE SIGNING – NIE JEST ZAUFANYM CERTYFIKATEM PRODUCENTA”, klucz prywatny
# generowany jednorazowo w katalogu tymczasowym i usuwany po podpisaniu (nie trafia do paczki ani repozytorium).
# Z certyfikatem komercyjnym: CERT_PFX=… CERT_PASS_FILE=… ./podpisz_testowo.sh (wtedy podpis produkcyjny, z znacznikiem czasu).
# Wynik: dist/out/RAPORT_PODPISOW.txt, dist/out/RENGER_TEST_CODE_SIGNING.cer, zaktualizowany SHA256SUMS.txt
set -euo pipefail
cd "$(dirname "$0")"
OUT="${OUT:-dist/out}"; TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
command -v osslsigncode >/dev/null || { echo "Brak osslsigncode (apt install osslsigncode)"; exit 2; }
MODE=TEST
if [ -n "${CERT_PFX:-}" ]; then MODE=PRODUKCYJNY; fi
if [ "$MODE" = TEST ]; then
  openssl req -x509 -newkey rsa:3072 -sha256 -days 90 -nodes -keyout "$TMP/k.pem" -out "$TMP/c.pem" \
    -subj "/CN=RENGER TEST CODE SIGNING (NIE ZAUFANY)/OU=NIE JEST ZAUFANYM CERTYFIKATEM PRODUCENTA/O=CCTVG Konrad Szewc (TEST)/C=PL" \
    -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=codeSigning" 2>/dev/null
  openssl x509 -in "$TMP/c.pem" -outform DER -out "$OUT/RENGER_TEST_CODE_SIGNING.cer"
fi
{
  echo "RENGER RC 1.6 – raport weryfikacji podpisów ($(date -Iseconds))"
  if [ "$MODE" = TEST ]; then
    echo "RODZAJ PODPISU: *** TESTOWY *** – certyfikat samopodpisany, NIE jest zaufanym certyfikatem producenta."
    echo "Certyfikat: $(openssl x509 -in "$TMP/c.pem" -noout -subject | sed 's/subject=//')"
    echo "Odcisk SHA-256: $(openssl x509 -in "$TMP/c.pem" -noout -fingerprint -sha256 | cut -d= -f2)"
    echo "Ważny do: $(openssl x509 -in "$TMP/c.pem" -noout -enddate | cut -d= -f2)   Znacznik czasu: brak (środowisko bez dostępu do TSA)"
  fi
  echo
} > "$OUT/RAPORT_PODPISOW.txt"
fail=0
while IFS= read -r -d '' f; do
  if [ "$MODE" = TEST ]; then
    osslsigncode sign -certs "$TMP/c.pem" -key "$TMP/k.pem" -h sha256 -n "RENGER RC 1.6 (podpis TESTOWY)" -i "https://www.sknexilis.pl" -in "$f" -out "$f.signed" >/dev/null
  else
    osslsigncode sign -pkcs12 "$CERT_PFX" -readpass "$CERT_PASS_FILE" -h sha256 -n "RENGER RC 1.6" -ts http://timestamp.digicert.com -in "$f" -out "$f.signed" >/dev/null
  fi
  mv "$f.signed" "$f"
  if [ "$MODE" = TEST ]; then v=$(osslsigncode verify -CAfile "$TMP/c.pem" -in "$f" 2>&1); else v=$(osslsigncode verify -in "$f" 2>&1); fi
  if grep -q "Signature verification: ok" <<<"$v"; then res="PODPIS POPRAWNY (łańcuch: certyfikat testowy)"; else res="BŁĄD WERYFIKACJI"; fail=1; fi
  echo "${f#$OUT/}: $res · skrót pliku: $(grep -m1 'Calculated message digest' <<<"$v" | awk '{print $NF}')" >> "$OUT/RAPORT_PODPISOW.txt"
done < <(find "$OUT" -name '*.exe' -print0 | sort -z)
echo >> "$OUT/RAPORT_PODPISOW.txt"
echo "Windows bez zaufania do tego certyfikatu pokaże „Nieznany wydawca” – to oczekiwane dla podpisu testowego." >> "$OUT/RAPORT_PODPISOW.txt"
(cd "$OUT" && find . -name '*.exe' | sort | xargs sha256sum > SHA256SUMS.txt)
cat "$OUT/RAPORT_PODPISOW.txt"
exit $fail
