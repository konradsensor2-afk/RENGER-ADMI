#!/usr/bin/env bash
# Uruchamia serwer próbny w tle i czeka, aż będzie gotowy (dane: /tmp/proba.json).
set -euo pipefail
cd "$(dirname "$0")/.."; [ -d node_modules ] || npm ci --no-audit --no-fund; node build.mjs; rm -f /tmp/proba.json
nohup node tests/serwer_dla_telefonu.mjs /tmp/proba.json > /tmp/proba.log 2>&1 &
for _ in $(seq 1 60); do [ -s /tmp/proba.json ] && { cat /tmp/proba.log; exit 0; }; sleep 1; done; cat /tmp/proba.log; exit 1
