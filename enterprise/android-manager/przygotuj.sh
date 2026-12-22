#!/usr/bin/env bash
# Kopiuje ekrany Managera i Ochrony (te same co w programach na Windows) i wspólny kod łączenia z serwerem do aplikacji Android.
# Użycie: ./przygotuj.sh [manager|ochrona] [proba]   (proba = podgląd ekranu dla testów w emulatorze, nigdy dla ludzi)
set -euo pipefail
cd "$(dirname "$0")"; W=../manager-online; A=assets/www
rm -rf "$A"; mkdir -p $A/operacje $A/admin-studio $A/vendor
sed 's#https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2#../vendor/supabase.js#' $W/operacje/index.html > $A/operacje/index.html
! grep -q "cdn.jsdelivr" $A/operacje/index.html
cp $W/admin-studio/serwer.js $W/admin-studio/polacz.js $A/admin-studio/
curl -fsSL https://registry.npmjs.org/@supabase/supabase-js/-/supabase-js-2.49.4.tgz | tar -xzO package/dist/umd/supabase.js > $A/vendor/supabase.js
echo "$(sha256sum < $A/vendor/supabase.js | cut -d' ' -f1)" | grep -qx "fda9d67f80cce4074f78d6373bb136e84c34cb235b8a91c5e4284068da6ddc42"
cp ../android/lib/serwer.dart ../android/lib/most.dart lib/
# Osobny port każdego programu: na nim opiera się pamięć ekranu (sesja, kolejka wpisów), więc nie może się zamieniać.
case "${1:-manager}" in manager) N=Manager; D=MANAGER; PORT=47820;; ochrona) N=Ochrona; D=OCHRONA; PORT=47822;; *) echo "manager albo ochrona" >&2; exit 2;; esac
[ "${2:-}" = proba ] && PR=true || PR=false
printf "// Tworzy przygotuj.sh – nie edytuj.\nconst kProgram = '%s', kNazwa = '%s', kNazwaDuza = '%s';\nconst kPort = %s;\nconst kProba = %s;\n" "${1:-manager}" "$N" "$D" "$PORT" "$PR" > lib/program.dart
echo "assets gotowe"
