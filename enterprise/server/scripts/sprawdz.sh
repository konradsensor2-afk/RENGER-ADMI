#!/usr/bin/env bash
# SK NEXILIS · RENGER RC 1.3 · diagnostyka serwera własnego (stan kontenerów, baza, API, HTTPS, magazyn, miejsce, kopie).
set -uo pipefail
DEST="${1:-${RENGER_DIR:-/opt/renger-server}}"
cd "$DEST" || exit 1
ok() { echo -e "  \033[32m✔\033[0m $*"; }; bad() { echo -e "  \033[31m✖\033[0m $*"; FAIL=1; }; FAIL=0
DOMENA=$(grep '^PROXY_DOMAIN=' .env | cut -d= -f2-)
echo "RENGER SERVER – diagnostyka ($DEST, $DOMENA)"
for s in db auth rest realtime storage functions api-gw caddy renger-storage-agent renger-maintenance; do
  st=$(docker compose ps --format '{{.Service}} {{.State}} {{.Health}}' 2>/dev/null | awk -v s="$s" '$1==s {print $2, $3}')
  case "$st" in running*healthy*|"running ") ok "$s: $st";; running*) ok "$s: $st";; *) bad "$s: ${st:-nie działa}";; esac
done
docker compose exec -T db psql -U supabase_admin -d postgres -At -c "select string_agg(version, ', ' order by version) from public.sk_schema_version" >/tmp/renger_schema 2>/dev/null \
  && ok "schemat bazy: $(cat /tmp/renger_schema)" || bad "baza niedostępna"
code=$(curl -sk -o /dev/null -w '%{http_code}' "https://$DOMENA/auth/v1/health" -H "apikey: $(grep '^ANON_KEY=' .env | cut -d= -f2-)")
[ "$code" = 200 ] && ok "API Auth przez HTTPS: 200" || bad "API Auth przez HTTPS: $code"
exp=$(echo | openssl s_client -connect "$DOMENA:443" -servername "$DOMENA" 2>/dev/null | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
[ -n "$exp" ] && ok "certyfikat HTTPS ważny do: $exp" || bad "nie odczytano certyfikatu HTTPS"
P="${RENGER_STORAGE_PATH:-$(grep '^RENGER_STORAGE_PATH=' .env | cut -d= -f2-)}"; P="${P:-$DEST/renger-data}"
avail=$(df -h --output=avail,pcent "$P" | tail -1); ok "magazyn plików $P: wolne $avail"
last=$(ls -1d /var/backups/renger/renger_* 2>/dev/null | sort | tail -1)
[ -n "$last" ] && ok "ostatnia kopia zapasowa: $(basename "$last")" || bad "brak kopii zapasowych w /var/backups/renger"
exit $FAIL
