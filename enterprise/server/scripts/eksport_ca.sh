#!/usr/bin/env bash
# Tryb --tls internal: eksport certyfikatu głównego CA Caddy do zaimportowania na komputerach i telefonach firmy
# (Windows: certlm.msc → Zaufane główne urzędy certyfikacji; Android: Ustawienia → Bezpieczeństwo → Zainstaluj certyfikat CA).
set -euo pipefail
DEST="${RENGER_DIR:-/opt/renger-server}"; cd "$DEST"
docker compose cp caddy:/data/caddy/pki/authorities/local/root.crt ./RENGER_ROOT_CA.crt
openssl x509 -in RENGER_ROOT_CA.crt -noout -subject -fingerprint -sha256
echo "Zapisano: $DEST/RENGER_ROOT_CA.crt – porównaj odcisk SHA256 przy imporcie na każdym urządzeniu."
