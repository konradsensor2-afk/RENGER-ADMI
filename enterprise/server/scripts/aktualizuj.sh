#!/usr/bin/env bash
# Aktualizacja RENGER na serwerze własnym: kopia zapasowa → nowe pliki RENGER → migracje → restart funkcji.
# Wersji Supabase nie zmienia (osobna procedura: supabase-docker/update.sh, patrz INSTALACJA_SERWERA.md).
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"; DEST="${RENGER_DIR:-/opt/renger-server}"
"$HERE/scripts/kopia_zapasowa.sh"
cp -R "$DEST/renger" "$DEST/renger.poprzednia.$(date +%Y%m%d%H%M)"
rsync -a --delete --exclude certyfikaty "$HERE/renger/" "$DEST/renger/"
cp "$HERE/docker-compose.renger.yml" "$DEST/"
( cd "$DEST" && docker compose run --rm renger-migrator && docker compose up -d --force-recreate functions renger-storage-agent renger-maintenance )
"$HERE/scripts/sprawdz.sh" "$DEST"
echo "Wycofanie: przywróć katalog renger.poprzednia.* i kopię bazy (scripts/przywroc.sh)."
