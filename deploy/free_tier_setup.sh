#!/usr/bin/env bash
# Sets up (or refreshes) free-tier hosting on the e2-micro VM. From the repo root:
#
#   ./deploy/free_tier_setup.sh
#
# Copies docker-compose.yml, docker-compose.free.yml, deploy/vm_update.sh and
# deploy/vm_backup.sh to /opt/mahokshahvata, installs the 2-minute update timer and the
# daily backup timer, and starts db, app and Caddy.
# Safe to re-run. It does not copy any data: moving the database from Cloud SQL is a
# one-time step in the README ("Free-tier hosting"). Nothing secret is copied: the
# database password is read from Secret Manager on the VM, as the VM's service account.
set -euo pipefail

PROJECT=${PROJECT:-project-262a2026-879b-4b49-88e}
ZONE=${ZONE:-us-central1-a}
VM=${VM:-mahokshahvata}
DIR=/opt/mahokshahvata
g() { gcloud --project "$PROJECT" "$@"; }

g compute scp docker-compose.yml docker-compose.free.yml deploy/vm_update.sh deploy/vm_backup.sh "$VM:/tmp/" --zone "$ZONE"
g compute ssh "$VM" --zone "$ZONE" --command "bash -s" <<'EOF'
set -euo pipefail
DIR=/opt/mahokshahvata
sudo mkdir -p $DIR
sudo mv /tmp/docker-compose.yml /tmp/docker-compose.free.yml $DIR/
sudo install -m 755 /tmp/vm_update.sh $DIR/vm_update.sh && rm -f /tmp/vm_update.sh
sudo install -m 755 /tmp/vm_backup.sh $DIR/vm_backup.sh && rm -f /tmp/vm_backup.sh
# Old VM-era overlay (Cloud SQL); the free setup doesn't use it.
sudo rm -f $DIR/docker-compose.vm.yml
# The site's address comes from the VM's external IP: 34.1.2.3 -> 34-1-2-3.sslip.io
IP=$(curl -sf -H 'Metadata-Flavor: Google' \
  http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/0/access-configs/0/external-ip)
[ -n "$IP" ] || { echo "The VM has no external IP; add one first (README)"; exit 1; }
SITE_HOST="${IP//./-}.sslip.io"
sudo sed -i "s/__SITE_HOST__/$SITE_HOST/" $DIR/docker-compose.free.yml

sudo tee /etc/systemd/system/mahokshahvata-update.service >/dev/null <<'UNIT'
[Unit]
Description=Pull app:live and restart the app if it changed
After=docker.service
[Service]
Type=oneshot
ExecStart=/opt/mahokshahvata/vm_update.sh
UNIT
sudo tee /etc/systemd/system/mahokshahvata-update.timer >/dev/null <<'UNIT'
[Unit]
Description=Check for a new app version every 2 minutes
[Timer]
OnBootSec=2min
OnUnitActiveSec=2min
[Install]
WantedBy=timers.target
UNIT
sudo tee /etc/systemd/system/mahokshahvata-backup.service >/dev/null <<'UNIT'
[Unit]
Description=Daily database backup to the storage bucket
After=docker.service
[Service]
Type=oneshot
ExecStart=/opt/mahokshahvata/vm_backup.sh
UNIT
sudo tee /etc/systemd/system/mahokshahvata-backup.timer >/dev/null <<'UNIT'
[Unit]
Description=Back up the database every day at 08:00 UTC
[Timer]
OnCalendar=*-*-* 08:00:00
Persistent=true
[Install]
WantedBy=timers.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now mahokshahvata-update.timer mahokshahvata-backup.timer

cd $DIR
# The password only matters the first time the database folder is created; it is passed
# straight from Secret Manager into the container and never written to a file.
DB_PASSWORD=$(gcloud secrets versions access latest --secret db-password)
sudo DB_PASSWORD="$DB_PASSWORD" docker compose -f docker-compose.yml -f docker-compose.free.yml up -d --remove-orphans
unset DB_PASSWORD
sudo docker compose -f docker-compose.yml -f docker-compose.free.yml ps
echo "Free-tier setup done: https://$SITE_HOST"
echo "Next: set the GitHub variable SITE_HOST=$SITE_HOST and add it to Firebase authorized domains (README)."
EOF
