#!/usr/bin/env bash
# Instalacja bez internetu na serwerze SK Nexilis.
#  zapisz  – na komputerze Z internetem i Dockerem: pobiera wszystkie obrazy i zapisuje je do ../obrazy/*.tar.gz (na pendrive)
#  wczytaj – na serwerze bez internetu: docker load (robi to też instaluj.sh automatycznie)
# Uwaga: funkcje serwera pobierają przy pierwszym uruchomieniu pakiety npm (supabase-js, postgres) do wolumenu deno-cache.
# Dla sieci całkowicie odciętej: po pierwszym starcie na maszynie z internetem wykonaj „zapisz-cache” i przenieś plik.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"; OUT="$HERE/obrazy"; mkdir -p "$OUT"
cmd="${1:-}"
images() { ( cd "$HERE/supabase-docker" && COMPOSE_FILE=docker-compose.yml:docker-compose.caddy.yml:../docker-compose.renger.yml \
  docker compose --env-file .env.example config --images 2>/dev/null ); }
case "$cmd" in
  zapisz)
    for i in $(images | sort -u); do echo "→ $i"; docker pull -q "$i" >/dev/null; f="$OUT/$(echo "$i" | tr '/:' '__').tar.gz"; docker save "$i" | gzip -1 > "$f"; done
    ( cd "$OUT" && sha256sum *.tar.gz > SHA256SUMS ); echo "Zapisano obrazy w $OUT";;
  wczytaj)
    ( cd "$OUT" && sha256sum -c --quiet SHA256SUMS ) && for f in "$OUT"/*.tar.gz; do docker load -i "$f"; done;;
  zapisz-cache)
    docker run --rm -v renger-server_deno-cache:/c -v "$OUT":/o alpine tar -C /c -czf /o/deno-cache.tar.gz .;;
  wczytaj-cache)
    docker volume create renger-server_deno-cache >/dev/null; docker run --rm -v renger-server_deno-cache:/c -v "$OUT":/o alpine tar -C /c -xzf /o/deno-cache.tar.gz;;
  lista) images;;
  *) echo "Użycie: $0 zapisz | wczytaj | zapisz-cache | wczytaj-cache | lista"; exit 1;;
esac
