#!/usr/bin/env bash
# Test skryptów serwera na lokalnym PostgreSQL (bez Dockera): migracje (2× + wykrycie zmiany pliku),
# kopia zapasowa → utrata danych → przywrócenie → porównanie, wykrycie uszkodzonej kopii.
# Wymaga: PGHOST/PGPORT/PGUSER (superuser), pg_dump/pg_restore w PATH.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"; ENT="$HERE/../.."
DB="renger_srv_$$"; W="$(mktemp -d)"; trap 'rm -rf "$W"; psql -q -d postgres -c "drop database if exists $DB" >/dev/null 2>&1' EXIT
export PGOPTIONS="-c client_min_messages=warning"
pass=0; fail=0; ok() { echo "  OK   $*"; pass=$((pass+1)); }; ko() { echo "  BŁĄD $*"; fail=$((fail+1)); }
psql -q -d postgres -c "create database $DB"
psql -q -d "$DB" -f "$ENT/supabase/tests/00_supabase_auth_shim.sql"
cp "$ENT"/supabase/migrations/*.sql "$W/" ; mkdir -p "$W/m" && mv "$W"/*.sql "$W/m/"

echo "== migracje.sh"
PGDATABASE=$DB bash "$HERE/migracje.sh" "$W/m" > "$W/out1" && grep -q "nałożono 12" "$W/out1" && ok "pierwsze uruchomienie: 12 migracji" || { cat "$W/out1"; ko "pierwsze uruchomienie"; }
PGDATABASE=$DB bash "$HERE/migracje.sh" "$W/m" > "$W/out2" && grep -q "nałożono 0, pominięto (już nałożone) 12" "$W/out2" && ok "ponowne uruchomienie: nic do zrobienia" || ko "ponowne uruchomienie"
echo "-- zmiana" >> "$W/m/20261220_0003_storage_cron.sql"
set +e; PGDATABASE=$DB bash "$HERE/migracje.sh" "$W/m" > "$W/out3" 2>&1; rc=$?; set -e
[ $rc = 3 ] && ok "zmieniona, już nałożona migracja zatrzymuje proces (kod 3)" || ko "brak wykrycia zmiany ($rc)"
cp "$ENT/supabase/migrations/20261220_0003_storage_cron.sql" "$W/m/"
printf -- "-- celowy błąd\nselect 1/0;\n" > "$W/m/20261220_0099_zla.sql"
set +e; PGDATABASE=$DB bash "$HERE/migracje.sh" "$W/m" > "$W/out4" 2>&1; rc=$?; set -e
n=$(psql -At -d "$DB" -c "select count(*) from public.renger_migrations_applied where filename like '%0099%'")
[ $rc != 0 ] && [ "$n" = 0 ] && ok "błędna migracja wycofana w całości, niezarejestrowana" || ko "błędna migracja ($rc, $n)"
rm "$W/m/20261220_0099_zla.sql"

echo "== kopia_zapasowa.sh / przywroc.sh"
psql -q -d "$DB" <<'SQL'
update public.sk_settings set value='{"shared":false}' where key='system.auth';
insert into auth.users(email) values ('adam@sk.test'),('och@sk.test');
update public.sk_profiles set is_active = true, role = case email when 'adam@sk.test' then 'super_admin' else 'ochrona' end;
insert into public.sk_objects(category, object_key, target_id, sha256, size_bytes)
  select 'incident_photos', 'u/inc/' || g || '.jpg', (select id from public.sk_storage_targets where is_default), repeat('a',64), g from generate_series(1,25) g;
SQL
before=$(psql -At -d "$DB" -c "select count(*) || '/' || sum(size_bytes) || '/' || (select count(*) from public.sk_audit_log) from public.sk_objects")
mkdir -p "$W/inst/renger-data/u" && echo "plik-na-nas" > "$W/inst/renger-data/u/a.jpg"
RENGER_DIR="$W/inst" RENGER_BACKUP_DIR="$W/kopie" RENGER_BACKUP_KEEP=2 RENGER_PG_DUMP="pg_dump -d $DB" bash "$HERE/kopia_zapasowa.sh" > "$W/b1"
K=$(ls -1d "$W"/kopie/renger_* | tail -1)
[ -s "$K/baza.dump" ] && [ -f "$K/renger-data.tar.gz" ] && (cd "$K" && sha256sum -c --quiet SHA256SUMS) && ok "kopia: baza + pliki + SHA256SUMS" || ko "kopia"
grep -q "pominięto .env" "$W/b1" && ok "bez hasła szyfrowania sekrety nie trafiają do kopii" || ko "sekrety w kopii"
# awaria: utrata danych
psql -q -d "$DB" -c "delete from public.sk_objects; update public.sk_profiles set full_name='ZEPSUTE'"; rm -rf "$W/inst/renger-data/u"
RENGER_YES=1 RENGER_DIR="$W/inst" RENGER_PG_RESTORE="pg_restore -d $DB" RENGER_PSQL="psql -d $DB" bash "$HERE/przywroc.sh" "$K" > "$W/r1" 2>&1 || { cat "$W/r1"; }
after=$(psql -At -d "$DB" -c "select count(*) || '/' || sum(size_bytes) || '/' || (select count(*) from public.sk_audit_log) from public.sk_objects")
[ "$before" = "$after" ] && ok "przywrócenie bazy: $after (pliki/bajty/audyt) zgodne z kopią" || ko "baza po przywróceniu: $after ≠ $before"
[ "$(cat "$W/inst/renger-data/u/a.jpg" 2>/dev/null)" = "plik-na-nas" ] && ok "przywrócenie plików magazynu" || ko "pliki"
[ "$(psql -At -d "$DB" -c "select count(*) from public.sk_profiles where full_name='ZEPSUTE'")" = 0 ] && ok "zmiany po kopii cofnięte" || ko "zmiany po kopii"
# uszkodzona kopia
echo "x" >> "$K/baza.dump"
set +e; RENGER_YES=1 RENGER_DIR="$W/inst" RENGER_PG_RESTORE="pg_restore -d $DB" RENGER_PSQL="psql -d $DB" bash "$HERE/przywroc.sh" "$K" > "$W/r2" 2>&1; rc=$?; set -e
[ $rc = 2 ] && ok "uszkodzona kopia odrzucona przed przywróceniem (SHA256)" || ko "uszkodzona kopia ($rc)"
# rotacja
for i in 1 2; do sleep 1; RENGER_DIR="$W/inst" RENGER_BACKUP_DIR="$W/kopie" RENGER_BACKUP_KEEP=2 RENGER_PG_DUMP="pg_dump -d $DB" bash "$HERE/kopia_zapasowa.sh" >/dev/null; done
[ "$(ls -1d "$W"/kopie/renger_* | wc -l)" = 2 ] && ok "rotacja: zostają 2 najnowsze kopie" || ko "rotacja"
# szyfrowanie konfiguracji
echo "POSTGRES_PASSWORD=tajne" > "$W/inst/.env"; echo "RENGER_SECRET_X=1" > "$W/inst/renger-secrets.env"; openssl rand -base64 32 > "$W/haslo"
RENGER_DIR="$W/inst" RENGER_BACKUP_DIR="$W/kopie2" RENGER_BACKUP_PASSPHRASE_FILE="$W/haslo" RENGER_PG_DUMP="pg_dump -d $DB" bash "$HERE/kopia_zapasowa.sh" >/dev/null
K2=$(ls -1d "$W"/kopie2/renger_* | tail -1)
! grep -aq "tajne" "$K2/konfiguracja.tar.gz.enc" && openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$W/haslo" -in "$K2/konfiguracja.tar.gz.enc" | tar -xzO .env | grep -q tajne \
  && ok "konfiguracja zaszyfrowana AES-256 i możliwa do odszyfrowania hasłem" || ko "szyfrowanie konfiguracji"
echo "== WYNIK: $pass zaliczonych, $fail niezaliczonych"
[ $fail = 0 ]
