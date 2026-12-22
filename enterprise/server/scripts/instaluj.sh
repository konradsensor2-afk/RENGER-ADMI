#!/usr/bin/env bash
# SK NEXILIS · RENGER RC 1.3 · instalacja serwera własnego (Supabase Self-Hosted + RENGER) na Linux.
# Uruchamia informatyk SK Nexilis jako root na czystym serwerze / maszynie wirtualnej (Ubuntu 22.04/24.04, Debian 12, RHEL 9).
#
#   sudo ./instaluj.sh --domena renger.sknexilis.local --tls internal [--magazyn /srv/renger] [--email it@sknexilis.pl] [--katalog /opt/renger-server]
#
# Do Supabase CCTVG trafia tylko logowanie (e-mail i rola); awizacje, zdjęcia i patrole zostają na tym serwerze. Hasła i klucze generowane są lokalnie (openssl) i zostają na tym serwerze.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"           # katalog 03_SERVER z pendrive'a
DOMENA=""; TLS="internal"; MAGAZYN=""; EMAIL="admin@localhost"; DEST="/opt/renger-server"
while [ $# -gt 0 ]; do case "$1" in
  --domena) DOMENA="$2"; shift 2;; --tls) TLS="$2"; shift 2;; --magazyn) MAGAZYN="$2"; shift 2;;
  --email) EMAIL="$2"; shift 2;; --katalog) DEST="$2"; shift 2;;
  -h|--help) sed -n 2,8p "$0"; exit 0;; *) echo "Nieznana opcja: $1"; exit 1;; esac; done
log() { echo -e "\033[1;33m[RENGER]\033[0m $*"; }
die() { echo -e "\033[1;31m[BŁĄD]\033[0m $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || die "Uruchom jako root (sudo)."
[ -n "$DOMENA" ] || die "Podaj --domena (nazwa serwera w sieci firmy, np. renger.sknexilis.local)."
case "$TLS" in internal|letsencrypt|own) ;; *) die "--tls: internal | letsencrypt | own";; esac
command -v docker >/dev/null || die "Brak Dockera. Zainstaluj Docker Engine + Compose (instrukcja: 05_DOKUMENTACJA/INSTALACJA_SERWERA.md)."
docker compose version >/dev/null 2>&1 || die "Brak wtyczki docker compose v2."
command -v openssl >/dev/null || die "Brak openssl."
MEM=$(awk '/MemTotal/ {print int($2/1024/1024)}' /proc/meminfo); [ "$MEM" -ge 4 ] || log "UWAGA: ${MEM} GB RAM – zalecane minimum 8 GB."
FREE=$(df -BG --output=avail "$(dirname "$DEST")" | tail -1 | tr -dc 0-9); [ "$FREE" -ge 40 ] || log "UWAGA: tylko ${FREE} GB wolnego miejsca – zalecane ≥ 100 GB."
for p in 80 443; do grep -q ":$p " <<<"$(ss -ltn 2>/dev/null)" && die "Port $p jest zajęty – zwolnij go przed instalacją."; done
[ -e "$DEST/.env" ] && die "W $DEST jest już instalacja. Aktualizacja: scripts/aktualizuj.sh"

log "1/8 Kopiuję Supabase Self-Hosted i moduły RENGER do $DEST"
mkdir -p "$DEST"; cp -R "$HERE/supabase-docker/." "$DEST/"
mkdir -p "$DEST/renger"
cp -R "$HERE/renger/." "$DEST/renger/"
cp "$HERE/docker-compose.renger.yml" "$DEST/"
mkdir -p "$DEST/renger/certyfikaty" "$DEST/renger-data"; chown 1000:1000 "$DEST/renger-data"
cp "$DEST/.env.example" "$DEST/.env"; chmod 600 "$DEST/.env"

log "2/8 Generuję hasła i klucze (lokalnie, openssl)"
( cd "$DEST" && sh utils/generate-keys.sh --update-env >/dev/null )
setenv() { if grep -q "^$1=" "$DEST/.env"; then sed -i "s|^$1=.*|$1=$2|" "$DEST/.env"; else echo "$1=$2" >> "$DEST/.env"; fi; }
setenv COMPOSE_FILE "docker-compose.yml:docker-compose.caddy.yml:docker-compose.renger.yml"
setenv PROXY_DOMAIN "$DOMENA"
setenv SUPABASE_PUBLIC_URL "https://$DOMENA"
setenv API_EXTERNAL_URL "https://$DOMENA/auth/v1"
setenv SITE_URL "https://$DOMENA"
setenv CERTBOT_EMAIL "$EMAIL"
setenv RENGER_TLS "$TLS"
setenv DISABLE_SIGNUP "true"            # konta tylko z zaproszenia Super Administratora
setenv ENABLE_ANONYMOUS_USERS "false"
setenv DASHBOARD_USERNAME "informatyk"
setenv DASHBOARD_PASSWORD "$(openssl rand -base64 24 | tr -d '/+=')"
AGENT_KEY="$(openssl rand -hex 32)"; MAINT_KEY="$(openssl rand -hex 32)"
setenv RENGER_AGENT_KEY "$AGENT_KEY"
setenv RENGER_MAINTENANCE_KEY "$MAINT_KEY"
[ -n "$MAGAZYN" ] && { mkdir -p "$MAGAZYN"; chown 1000:1000 "$MAGAZYN"; setenv RENGER_STORAGE_PATH "$MAGAZYN"; }
cat > "$DEST/renger-secrets.env" <<EOF
# Sekrety magazynów RENGER – czytane wyłącznie przez funkcje serwera. NIE kopiuj do aplikacji ani repozytorium.
# Nazwa w Administrator Studio (secret_ref) = środkowa część: RENGER_SECRET_<NAZWA>_...
RENGER_MAINTENANCE_KEY=$MAINT_KEY
RENGER_SECRET_LOCAL_AGENT_KEY=$AGENT_KEY
# Logowanie: Supabase CCTVG (adres i klucz PUBLICZNY) – tylko e-mail, rola i blokada konta
RENGER_KONTA_URL=https://asuczudczefjjrubjxzh.supabase.co
RENGER_KONTA_KEY=sb_publishable_qb0NHn3POt1PHyFkCdxOkA_J8zOPK85
# Opis różnic na pace przez AI (opcjonalnie; po wpisaniu klucza zdjęcia paki są wysyłane do usługi AI):
# ANTHROPIC_API_KEY=...
# NAS przez osobny agent:            RENGER_SECRET_NAS_AGENT_KEY=...
# Amazon S3 / Cloudflare R2:         RENGER_SECRET_S3_ARCHIWUM_ACCESS_KEY_ID=...  RENGER_SECRET_S3_ARCHIWUM_SECRET_ACCESS_KEY=...
# Azure Blob (klucz konta, base64):  RENGER_SECRET_AZURE_DOCS_ACCOUNT_KEY=...
EOF
chmod 600 "$DEST/renger-secrets.env"

if [ "$TLS" = own ]; then
  [ -f "$HERE/certyfikaty/renger.crt" ] && cp "$HERE/certyfikaty/renger."{crt,key} "$DEST/renger/certyfikaty/" \
    || log "UWAGA: --tls own – skopiuj certyfikat do $DEST/renger/certyfikaty/renger.crt i renger.key przed startem."
fi

log "3/8 Obrazy kontenerów"
if ls "$HERE"/obrazy/*.tar* >/dev/null 2>&1; then
  for f in "$HERE"/obrazy/*.tar*; do log "  wczytuję $(basename "$f")"; docker load -i "$f" >/dev/null; done
else
  log "  Brak obrazów offline na nośniku – pobieram z Docker Hub (wymaga internetu)."
  ( cd "$DEST" && docker compose pull --quiet )
fi

log "4/8 Uruchamiam bazę danych"
( cd "$DEST" && docker compose up -d --wait db )

log "5/8 Nakładam migracje RENGER (0001…0010)"
( cd "$DEST" && docker compose run --rm renger-migrator )

log "6/8 Rejestruję magazyn lokalny serwera (RENGER Storage Agent)"
( cd "$DEST" && docker compose exec -T db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -q -c \
  "insert into public.sk_storage_targets(name, kind, config, secret_ref) values ('Serwer SK Nexilis (dysk lokalny)', 'local_server', '{\"agent_url\":\"http://renger-storage-agent:8787\"}', 'LOCAL') on conflict (name) do nothing;
   update public.sk_infra_profile set mode = 'supabase_self_hosted', api_url = 'https://$DOMENA', https_mode = case '$TLS' when 'own' then 'own_certificate' when 'internal' then 'internal_ca' else 'letsencrypt' end where id = 1;" )

log "7/8 Uruchamiam wszystkie usługi"
( cd "$DEST" && sh run.sh start )

log "8/8 Kontrola"
"$HERE/scripts/sprawdz.sh" "$DEST" || true
ANON=$(grep '^ANON_KEY=' "$DEST/.env" | cut -d= -f2-)
cat <<EOF

==================================================================================
 RENGER SERVER zainstalowany: https://$DOMENA
 Klucz publiczny API (do Administrator Studio / aplikacji):  $ANON
 Panel Supabase Studio dla informatyka: https://$DOMENA  (login: informatyk, hasło w $DEST/.env → DASHBOARD_PASSWORD)

 DALEJ (05_DOKUMENTACJA/INSTALACJA_SERWERA.md):
  1. Przekaż adres https://$DOMENA i powyższy klucz publiczny administratorowi CCTVG:
     RENGER SERVER CONFIGURATION → E-maile i serwer → Serwer firmowy. Konta zakłada się tylko tam.
  2. Poczta (zaproszenia, reset hasła): SMTP_* w $DEST/.env, potem: sh run.sh restart auth
  3. Kopie zapasowe: scripts/zainstaluj_harmonogram_kopii.sh
  4. Certyfikat wewnętrzny (tls internal): zaimportuj root CA – scripts/eksport_ca.sh
 Hasła i klucze są TYLKO w $DEST/.env i renger-secrets.env – zapisz je w sejfie haseł firmy.
==================================================================================
EOF
