#!/usr/bin/env bash
# Dla każdego pliku testów: czysta baza → atrapa Supabase Auth → wszystkie migracje → testy.
# Wymaga: PostgreSQL 15+ (psql). Zmienne: PGHOST, PGPORT, PGUSER, PGPASSWORD.
set -euo pipefail
export PGOPTIONS="${PGOPTIONS:-} -c client_min_messages=warning"
DIR="$(cd "$(dirname "$0")" && pwd)"
FAILED=0
for t in "$DIR"/[1-9]*_test_*.sql; do
  DB="renger_test_$$"
  psql -v ON_ERROR_STOP=1 -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
  psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/00_supabase_auth_shim.sql"
  for m in "$DIR"/../migrations/*.sql; do psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$m"; done
  psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/05_test_helpers.sql"
  echo "== testy: $(basename "$t")"
  psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$t"
  psql -At -d "$DB" -c "select count(*) from t.results where not ok" | grep -qx 0 || FAILED=1
  psql -q -d postgres -c "drop database if exists $DB" >/dev/null
done
[ "$FAILED" = 0 ] && echo "WSZYSTKIE TESTY ZALICZONE" || { echo "TESTY NIEZALICZONE"; exit 1; }
