#!/usr/bin/env bash
# boot-vm.sh — starts this box's VM. Three forwarded ports:
#   2225 -> guest 22   (ctfbuilder, VM-level SSH, build/provisioning only)
#   8080 -> guest 8080 (ci-app's published HTTP dashboard, via the
#                        docker-compose stack running INSIDE this VM)
#   2226 -> guest 2226 (ci-app CONTAINER's own sshd -- the pipeline-ops
#                        debug-shell account, also via the compose stack)
# Docker runs inside this VM as the deliberately-vulnerable target for
# this box's final act (a real docker.sock container escape), not as
# this box's own deployment mechanism -- the player only ever imports
# and powers the OVA on. Same pattern as
# halcyon-protocol-ctf-series/06-legendary-ferrymans-relay's own VM.
set -euo pipefail
cd "$(dirname "$0")/.."

DISK="disks/dz-god-pipeline.qcow2"
SEED="seed/seed.img"
PIDFILE="disks/vm.pid"
MONITOR="disks/monitor.sock"
LOG="logs/vm-console.log"

if [ ! -f "$DISK" ] || [ ! -f "$SEED" ]; then
  echo "Missing $DISK or $SEED. Run ./scripts/create-disk.sh first." >&2
  exit 1
fi

if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; then
  echo "VM already running (pid $(cat "$PIDFILE"))." >&2
  exit 1
fi

mkdir -p logs

ACCEL="tcg"
if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
  ACCEL="kvm"
fi
echo "Using acceleration: $ACCEL"

qemu-system-x86_64 \
  -name dz-god-pipeline \
  -machine type=q35,accel=$ACCEL \
  -cpu max \
  -m 2048 \
  -smp 2 \
  -drive file="$DISK",if=virtio,format=qcow2,discard=unmap,detect-zeroes=unmap \
  -drive file="$SEED",if=virtio,format=raw \
  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2225-:22,hostfwd=tcp:127.0.0.1:8080-:8080,hostfwd=tcp:127.0.0.1:2226-:2226 \
  -device virtio-net-pci,netdev=net0 \
  -display none \
  -serial file:"$LOG" \
  -monitor unix:"$MONITOR",server,nowait \
  -pidfile "$PIDFILE" \
  -daemonize

echo "VM starting (pid $(cat "$PIDFILE"))."
echo "Console log: vm/$LOG"
echo "SSH (build/provisioning only): ssh -i keys/ctfbuilder_ed25519 -p 2225 ctfbuilder@127.0.0.1"
echo "Dashboard (once provisioned): http://127.0.0.1:8080/"
echo "ci-app container SSH (pipeline-ops, once provisioned): ssh -p 2226 pipeline-ops@127.0.0.1"
echo "Stop with: ./scripts/stop-vm.sh"
