#!/usr/bin/env bash
# Pierwszy Super Administrator (tylko właściciel serwera, raz). Osoba musi najpierw mieć konto w Auth:
# zaproszenie wysyła się z panelu Studio (Authentication → Invite) albo: auth/v1/invite z kluczem serwisowym.
# Użycie: pierwszy_admin.sh adam.nowak@sknexilis.pl
set -euo pipefail
EMAIL="${1:?Podaj e-mail pierwszego Super Administratora}"
DEST="${RENGER_DIR:-/opt/renger-server}"; cd "$DEST"
docker compose exec -T db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -c "select public.sk_bootstrap_first_super_admin('$(printf %s "$EMAIL" | sed "s/'/''/g")')"
echo "Gotowe. Po pierwszym logowaniu Administrator Studio wymusi włączenie 2FA (TOTP). Drugiego Super Administratora zaprasza się już ze Studio."
