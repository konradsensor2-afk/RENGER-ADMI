#!/usr/bin/env bash
# SK NEXILIS · RENGER RC 1.3 · przywracanie po awarii z kopii utworzonej przez kopia_zapasowa.sh
#  1. weryfikacja SHA256SUMS (uszkodzona kopia = stop),
#  2. potwierdzenie (wpisz PRZYWRÓĆ),
#  3. baza: pg_restore --clean --if-exists (jedna transakcja), 4. pliki magazynu, 5. kontrola po przywróceniu.
# Zmienne: RENGER_DIR, RENGER_PG_RESTORE / RENGER_PSQL (polecenia; domyślnie przez kontener db), RENGER_YES=1 (bez pytania)
set -euo pipefail
SRC="${1:?Podaj katalog kopii, np. /var/backups/renger/renger_2026-12-20_020000}"
RENGER_DIR="${RENGER_DIR:-/opt/renger-server}"
log() { echo "[$(date +%H:%M:%S)] $*"; }

log "Sprawdzam sumy kontrolne kopii"
( cd "$SRC" && sha256sum -c --quiet SHA256SUMS ) || { echo "KOPIA USZKODZONA – przerwano" >&2; exit 2; }

if [ "${RENGER_YES:-}" != "1" ]; then
  echo "Przywrócenie NADPISZE obecną bazę i pliki RENGER danymi z: $SRC"
  read -r -p "Aby kontynuować, wpisz PRZYWRÓĆ: " ans
  [ "$ans" = "PRZYWRÓĆ" ] || { echo "Anulowano."; exit 1; }
fi

if [ -n "${RENGER_PG_RESTORE:-}" ]; then read -r -a RESTORE <<<"$RENGER_PG_RESTORE"; else
  RESTORE=(docker compose --project-directory "$RENGER_DIR" exec -T db pg_restore -U supabase_admin -d postgres); fi
if [ -n "${RENGER_PSQL:-}" ]; then read -r -a PSQL <<<"$RENGER_PSQL"; else
  PSQL=(docker compose --project-directory "$RENGER_DIR" exec -T db psql -U supabase_admin -d postgres); fi

log "Przywracam bazę danych"
"${RESTORE[@]}" --clean --if-exists --no-owner --single-transaction --exit-on-error < "$SRC/baza.dump"

for f in renger-data volumes_storage; do
  if [ -f "$SRC/$f.tar.gz" ]; then
    dst="$RENGER_DIR/$(echo "$f" | sed 's/volumes_storage/volumes\/storage/')"
    [ "$f" = "renger-data" ] && [ -n "${RENGER_STORAGE_PATH:-}" ] && dst="$RENGER_STORAGE_PATH"
    log "Przywracam pliki → $dst"
    mkdir -p "$dst"; tar -C "$dst" -xzf "$SRC/$f.tar.gz"
  fi
done
[ -f "$SRC/konfiguracja.tar.gz.enc" ] && log "Konfiguracja zaszyfrowana: odszyfruj ręcznie (openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000) – patrz instrukcja."

log "Kontrola po przywróceniu"
"${PSQL[@]}" -At -c "select 'schemat: ' || string_agg(version, ', ' order by version) from public.sk_schema_version" \
               -c "select 'profile: ' || count(*) from public.sk_profiles" \
               -c "select 'pliki w indeksie: ' || count(*) from public.sk_objects where deleted_at is null"
log "Przywracanie zakończone. Uruchom ponownie usługi: sh run.sh restart"
