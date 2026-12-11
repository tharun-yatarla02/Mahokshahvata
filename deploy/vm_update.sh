#!/usr/bin/env bash
# Runs on the free-tier VM every 2 minutes (systemd timer mahokshahvata-update.timer,
# installed by deploy/free_tier_setup.sh). Pulls app:live and, only if the image changed,
# restarts the app container. The pipeline (.github/workflows/ci.yml) moves the "live"
# tag after the tests pass, and moves it back to roll back.
set -euo pipefail
cd /opt/mahokshahvata
IMG=us-central1-docker.pkg.dev/project-262a2026-879b-4b49-88e/mahokshahvata/app:live
compose() { docker compose -f docker-compose.yml -f docker-compose.free.yml "$@"; }

before=$(docker image inspect --format '{{.Id}}' "$IMG" 2>/dev/null || true)
compose pull -q app
after=$(docker image inspect --format '{{.Id}}' "$IMG")
[ "$before" = "$after" ] && exit 0

echo "app:live changed (${before:7:12} -> ${after:7:12}); restarting the app"
compose up -d --no-deps app     # --no-deps: never touch the database or Caddy
docker image prune -f >/dev/null
