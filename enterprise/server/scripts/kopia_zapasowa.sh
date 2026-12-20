#!/usr/bin/env bash
# SK NEXILIS · RENGER RC 1.3 · pełna kopia zapasowa serwera własnego.
#  1. baza danych: pg_dump w formacie custom (-Fc) – wszystkie schematy (public, auth, storage…)
#  2. pliki: archiwum katalogu magazynu RENGER (Storage Agent) i plików Supabase Storage
#  3. konfiguracja: .env i renger-secrets.env – ZASZYFROWANE (age lub openssl AES-256) albo pominięte
#  4. SHA256SUMS + rotacja (zostaje RENGER_BACKUP_KEEP najnowszych)
#
# Zmienne: RENGER_DIR (katalog instalacji, domyślnie /opt/renger-server), RENGER_BACKUP_DIR (/var/backups/renger),
#          RENGER_BACKUP_KEEP (14), RENGER_BACKUP_PASSPHRASE_FILE (plik z hasłem do szyfrowania konfiguracji),
#          RENGER_PG_DUMP (polecenie pg_dump; domyślnie przez kontener db)
set -euo pipefail
RENGER_DIR="${RENGER_DIR:-/opt/renger-server}"
OUT_ROOT="${RENGER_BACKUP_DIR:-/var/backups/renger}"
KEEP="${RENGER_BACKUP_KEEP:-14}"
STAMP="$(date +%Y-%m-%d_%H%M%S)"
OUT="$OUT_ROOT/renger_$STAMP"
umask 077
mkdir -p "$OUT"
log() { echo "[$(date +%H:%M:%S)] $*"; }

if [ -n "${RENGER_PG_DUMP:-}" ]; then
  read -r -a DUMP <<<"$RENGER_PG_DUMP"
else
  DUMP=(docker compose --project-directory "$RENGER_DIR" exec -T db pg_dump -U supabase_admin -d postgres)
fi

log "Baza danych → baza.dump"
"${DUMP[@]}" -Fc --no-owner --quote-all-identifiers > "$OUT/baza.dump"
[ -s "$OUT/baza.dump" ] || { echo "Pusta kopia bazy" >&2; exit 2; }

for d in renger-data volumes/storage; do
  src="$RENGER_DIR/$d"
  if [ -n "${RENGER_STORAGE_PATH:-}" ] && [ "$d" = "renger-data" ]; then src="$RENGER_STORAGE_PATH"; fi
  if [ -d "$src" ]; then
    log "Pliki $d → $(echo "$d" | tr / _).tar.gz"
    tar -C "$src" -czf "$OUT/$(echo "$d" | tr / _).tar.gz" .
  fi
done

if [ -n "${RENGER_BACKUP_PASSPHRASE_FILE:-}" ] && [ -f "$RENGER_BACKUP_PASSPHRASE_FILE" ]; then
  log "Konfiguracja (zaszyfrowana AES-256) → konfiguracja.tar.gz.enc"
  tar -C "$RENGER_DIR" -czf - .env renger-secrets.env 2>/dev/null \
    | openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt -pass "file:$RENGER_BACKUP_PASSPHRASE_FILE" -out "$OUT/konfiguracja.tar.gz.enc"
else
  log "UWAGA: pominięto .env i sekrety (brak RENGER_BACKUP_PASSPHRASE_FILE) – przechowuj je osobno w sejfie haseł."
fi

( cd "$OUT" && sha256sum -- * > SHA256SUMS )
cat > "$OUT/INFO.txt" <<EOF
RENGER SECURITY ENTERPRISE – kopia zapasowa serwera
Data: $STAMP
Host: $(hostname)
Przywracanie: scripts/przywroc.sh $OUT
EOF
log "Gotowe: $OUT ($(du -sh "$OUT" | cut -f1))"

# rotacja
ls -1d "$OUT_ROOT"/renger_* 2>/dev/null | sort -r | tail -n +"$((KEEP+1))" | while read -r old; do
  log "Rotacja: usuwam $old"; rm -rf -- "$old"
done
