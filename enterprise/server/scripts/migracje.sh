#!/usr/bin/env bash
# SK NEXILIS · RENGER RC 1.3 · nakładanie migracji SQL w kolejności nazw plików.
#  * każdy plik w osobnej transakcji (błąd = wycofanie tego pliku, stop),
#  * rejestr w tabeli public.renger_migrations_applied (nazwa, SHA256, kiedy),
#  * plik już nałożony z INNĄ sumą SHA256 = zatrzymanie (ktoś zmienił historię migracji),
#  * migracje RENGER są idempotentne, więc ponowne uruchomienie jest bezpieczne.
# Użycie: migracje.sh <katalog_migracji>   (połączenie: zmienne PGHOST/PGPORT/PGUSER/PGPASSWORD/PGDATABASE)
set -euo pipefail
DIR="${1:?Podaj katalog z migracjami}"
export PGOPTIONS="${PGOPTIONS:-} -c client_min_messages=warning"
PSQL=(psql -v ON_ERROR_STOP=1 -X -q -At)

"${PSQL[@]}" <<'SQL'
create table if not exists public.renger_migrations_applied (
  filename   text primary key,
  sha256     text not null,
  applied_at timestamptz not null default now()
);
revoke all on public.renger_migrations_applied from public;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'revoke all on public.renger_migrations_applied from anon, authenticated';
  end if;
end $$;
SQL

applied=0; skipped=0
for f in $(ls -1 "$DIR"/*.sql | sort); do
  name="$(basename "$f")"
  sum="$(sha256sum "$f" | cut -d' ' -f1)"
  prev="$("${PSQL[@]}" -c "select sha256 from public.renger_migrations_applied where filename = '$name'")"
  if [ -n "$prev" ]; then
    if [ "$prev" != "$sum" ]; then
      echo "BŁĄD: migracja $name była już nałożona z inną sumą SHA256 ($prev). Zatrzymuję – sprawdź wersję paczki." >&2
      exit 3
    fi
    skipped=$((skipped+1)); continue
  fi
  echo "→ nakładam $name"
  { echo "begin;"; cat "$f"; echo; echo "insert into public.renger_migrations_applied(filename, sha256) values ('$name', '$sum');"; echo "commit;"; } \
    | "${PSQL[@]}" >/dev/null
  applied=$((applied+1))
done
echo "Migracje RENGER: nałożono $applied, pominięto (już nałożone) $skipped."
"${PSQL[@]}" -c "select string_agg(version, ', ' order by version) from public.sk_schema_version" | sed 's/^/Wersja schematu: /'
