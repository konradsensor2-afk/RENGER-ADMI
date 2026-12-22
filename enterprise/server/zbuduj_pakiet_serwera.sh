#!/usr/bin/env bash
# Składa katalog 03_SERVER (pendrive) z plików repozytorium: Supabase Self-Hosted + moduły RENGER.
# Użycie: zbuduj_pakiet_serwera.sh <katalog_wyjściowy>
set -euo pipefail
SRV="$(cd "$(dirname "$0")" && pwd)"; ENT="$SRV/.."
OUT="${1:?Podaj katalog wyjściowy}"; rm -rf "$OUT"; mkdir -p "$OUT/renger/functions" "$OUT/renger/migrations" "$OUT/renger/scripts" "$OUT/renger/caddy" "$OUT/renger/storage-agent"
cp -R "$SRV/supabase-docker" "$OUT/"
cp "$SRV/docker-compose.renger.yml" "$SRV/README_SERWER.md" "$SRV/WYMAGANIA_TECHNICZNE.md" "$OUT/"
cp -R "$SRV/scripts" "$OUT/"
cp "$SRV/scripts/migracje.sh" "$OUT/renger/scripts/"
cp "$SRV/caddy/Caddyfile.renger" "$OUT/renger/caddy/"
cp "$SRV/storage-agent/"* "$OUT/renger/storage-agent/"
mkdir -p "$OUT/renger/szablony_email" && cp "$SRV/szablony_email/"* "$OUT/renger/szablony_email/"
cp "$ENT"/supabase/migrations/*.sql "$OUT/renger/migrations/"
for f in storage-gateway admin-invite admin-mfa-reset admin-backup mail-intake most-logowania kontrola-paki-ai; do
  mkdir -p "$OUT/renger/functions/$f"
  find "$ENT/supabase/functions/$f" -maxdepth 1 -type f \( -name '*.ts' -o -name 'deno.json' \) ! -name '*_test.ts' -exec cp {} "$OUT/renger/functions/$f/" \;
done
mkdir -p "$OUT/obrazy" "$OUT/certyfikaty"
echo "Tu umieść obrazy offline: scripts/obrazy_offline.sh zapisz (na komputerze z internetem)." > "$OUT/obrazy/CZYTAJ.txt"
echo "Tryb --tls own: renger.crt + renger.key (PEM) firmy SK Nexilis. Klucz prywatny nie trafia do paczki CCTVG." > "$OUT/certyfikaty/CZYTAJ.txt"
( cd "$OUT" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS )
echo "03_SERVER gotowy: $OUT ($(find "$OUT" -type f | wc -l) plików)"
