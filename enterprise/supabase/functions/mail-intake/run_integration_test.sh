#!/usr/bin/env bash
# Test integracyjny odbioru poczty: lokalny IMAP (hoodiecrow) + PostgreSQL z migracjami RENGER.
# Wymaga: node + hoodiecrow-imap (IMAP_SERVER_NODE_PATH), deno, PostgreSQL (PGHOST/PGPORT/PGUSER).
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"; SUP="$DIR/../.."
DB=renger_mail_it; PORT=${IMAP_TEST_PORT:-11143}
psql -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
export PGOPTIONS="-c client_min_messages=warning"
psql -q -v ON_ERROR_STOP=1 -d $DB -f "$SUP/tests/00_supabase_auth_shim.sql"
for m in "$SUP"/migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d $DB -f "$m"; done
psql -q -d $DB -c "insert into auth.users(email) values ('och@sk.test'); update sk_profiles set role='ochrona', is_active=true;
  insert into sk_approved_senders(address, require_auth) values ('logistyka@sknexilis.test', true);"
NODE_PATH="${IMAP_SERVER_NODE_PATH:-}" node "$DIR/test_imap_server.cjs" $PORT & SRV=$!
trap 'kill $SRV 2>/dev/null; psql -q -d postgres -c "drop database if exists '$DB'" >/dev/null' EXIT
sleep 1
IMAP_TEST_PORT=$PORT TEST_DATABASE_URL="postgresql://${PGUSER:-postgres}@${PGTCPHOST:-127.0.0.1}:${PGPORT:-5432}/$DB" \
  ${DENO:-deno} test --config "$DIR/deno.json" --allow-env --allow-net --allow-read --allow-sys "$DIR/intake_test.ts" "$DIR/logic_test.ts"
