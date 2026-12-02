#!/usr/bin/env bash
# remote-provision.sh — deploys the God Pipeline CTF box onto an
# already-booted Ubuntu 24.04 guest (run over SSH as ctfbuilder, with
# sudo), AFTER vm/docker-stack/ has already been copied to
# /opt/pipeline on the guest (provision.sh does that). This box's own
# capstone lesson IS a real Docker-socket escape, so Docker Engine
# (already installed by cloud-init) runs the original docker-compose
# stack (ad-dc + ci-runner + ci-app + init) INSIDE this VM as the
# deliberately-vulnerable target -- Docker is not this box's deployment
# mechanism; the player only ever imports and powers on the OVA. Same
# pattern as halcyon-protocol-ctf-series/06-legendary-ferrymans-relay's
# own remote-provision.sh. Public script, so never hardcode the
# release secret here -- it must only ever arrive via the SSH session's
# own environment.
set -euo pipefail

: "${RELEASE_SECRET:?RELEASE_SECRET must be passed in (never hardcode it here -- this script is public)}"

echo "== Writing .env (release secret -- lives only on this VM's disk, never committed) =="
sudo tee /opt/pipeline/.env >/dev/null <<EOF
CTF_SECRET=$RELEASE_SECRET
EOF
sudo chmod 600 /opt/pipeline/.env

echo "== Building the stack's images (this takes a while the first time) =="
cd /opt/pipeline
sudo docker compose build

echo "== Starting the stack (this also runs the one-shot 'init' service, =="
echo "== which populates the host-secrets volume then exits) =="
sudo docker compose up -d

echo "== Pre-pulling alpine (the escape step's throwaway container image) =="
# Cached now so the final docker.sock escape never needs live internet
# access during actual play -- this box is meant to run fully
# isolated, and the first-pull delay alone can exceed a tight poll
# window under slow/emulated hardware anyway.
sudo docker pull alpine

echo "== Installing a systemd unit so the stack survives reboots =="
sudo tee /etc/systemd/system/god-pipeline-stack.service >/dev/null <<'EOF'
[Unit]
Description=domainzero-god-pipeline docker-compose stack
Requires=docker.service
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=/opt/pipeline
ExecStart=/usr/bin/docker compose up -d
ExecStop=/usr/bin/docker compose down

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable god-pipeline-stack.service

echo "[remote-provision] domainzero-god-pipeline ready."
