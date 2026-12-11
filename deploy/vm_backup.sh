#!/usr/bin/env bash
# Daily database backup on the free-tier VM (systemd timer mahokshahvata-backup.timer,
# installed by deploy/free_tier_setup.sh). Replaces Cloud SQL's automatic backups:
# a pg_dump goes to /opt/mahokshahvata/backups (14 days kept) and to the storage bucket
# under backups/ (kept until deleted; each one is tens of KB).
set -euo pipefail
cd /opt/mahokshahvata
mkdir -p backups
f=backups/daily_$(date -u +%F).dump
docker compose -f docker-compose.yml -f docker-compose.free.yml exec -T db \
  pg_dump -U app -d mahokshahvata -Fc > "$f"
gcloud storage cp "$f" gs://project-262a2026-879b-4b49-88e-app-data/backups/ --quiet
find backups -name 'daily_*.dump' -mtime +14 -delete
echo "backup ok: $f ($(stat -c %s "$f") bytes)"
