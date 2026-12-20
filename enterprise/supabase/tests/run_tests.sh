#!/usr/bin/env bash
# Uruchamia migracje na czystej bazie testowej i wykonuje testy RLS.
# Wymaga: PostgreSQL 15+ (psql). Zmienne: PGHOST, PGPORT, PGUSER (domyślnie lokalny serwer).
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
DB="${TEST_DB:-renger_test_$$}"
psql -v ON_ERROR_STOP=1 -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
trap 'psql -q -d postgres -c "drop database if exists '"$DB"'" >/dev/null' EXIT
psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/00_supabase_auth_shim.sql"
for m in "$DIR"/../migrations/*.sql; do
  echo "== migracja: $(basename "$m")"
  psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$m"
done
for t in "$DIR"/1*_test_*.sql; do
  echo "== testy: $(basename "$t")"
  psql -v ON_ERROR_STOP=1 -q -d "$DB" -f "$t"
  psql -At -d "$DB" -c "select count(*) from t.results where not ok" | grep -qx 0 || { echo "TESTY NIEZALICZONE"; exit 1; }
  psql -q -d "$DB" -c "drop schema t cascade" >/dev/null
done
echo "WSZYSTKIE TESTY ZALICZONE"
