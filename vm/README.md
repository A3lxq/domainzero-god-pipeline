# VM / OVA -- Pipeline

Guest OS: **Ubuntu Server 24.04 LTS** (official cloud image), via
QEMU/KVM + cloud-init (NoCloud). **One VM** -- unlike this series'
other multi-host boxes, Docker Engine runs *inside* this single VM,
hosting the box's own three containers (ad-dc, ci-app, ci-runner,
plus the one-shot `init`) exactly as originally designed. Docker is
this box's deliberately-vulnerable target, not its deployment
mechanism: you just import and power on the OVA like every other box
in this series, and the docker-compose stack inside starts itself
automatically via a systemd unit.

This matters for the box's final act: the real CI/CD argument-
injection RCE and the Docker-socket container escape both reach
*this VM's own* Docker engine. A full escape only ever hands a player
control of their own disposable VM -- contained the same way any
other container-escape lab is contained. Same pattern as
[`halcyon-protocol-ctf-series/06-legendary-ferrymans-relay`](https://github.com/A3lxq/halcyon-protocol-ctf-series/tree/master/06-legendary-ferrymans-relay)'s
own VM build -- read that repo's `vm/README.md` for the fuller
reasoning behind this "Docker-in-VM" approach; this file only covers
what's specific to this box.

`ad-dc` and `ci-runner` are both internal-only on the stack's own
`pipeline-net` bridge network, with no published port of their own --
`ci-app` (the published front door) runs sshd with a fixed,
discoverable debug-shell account (`pipeline-ops`, disclosed on its own
`/docs` page) as the only network path onto them at all, same standing
lesson every other multi-host box in this project relies on for an
internal-only host.

Flags are **static**, baked in once at provisioning time from a fixed
release secret (not a per-deployment secret like the Docker build
uses) -- every copy of the exported OVA has the same flags. The
release secret itself is never committed; `organizer/release-secret.txt`
(gitignored) holds it, and `organizer/verify.py` uses it to check
submissions.

`verify.sh` drives the real exploit chain end-to-end: a guest SMB
share (reached only via the `pipeline-ops` pivot) leaks a stale
onboarding credential, a plain LDAP simple bind against the real
nested AD DC gets in to the CI dashboard, the "nightly-build" job's
genuinely unsanitized `target` parameter gives real command execution
on the separate runner container (classic CI/CD argument injection,
not weakened for this box), and that runner's own mounted
`/var/run/docker.sock` is used, through that same RCE, to spin up a
brand-new throwaway container reaching a named volume nothing else
has mounted -- the real container-escape step.

## Layout

```
vm/
    images/            base cloud image (downloaded, gitignored, large)
    cloud-init/        user-data.yaml, meta-data.yaml, network-config.yaml
                       (committed -- this IS the reproducible setup;
                       installs docker.io + docker-compose-v2)
    seed/              generated cloud-init seed.img (gitignored)
    disks/             the VM's writable qcow2 disk (gitignored, large)
    keys/              build-only SSH keypair (gitignored -- never shared
                       with players; regenerate your own if rebuilding)
    docker-stack/      the actual docker-compose project (Dockerfiles, app
                       source, docker-compose.yml) -- committed as real
                       files, not an embedded blob, same as
                       legendary-ferrymans-relay's own docker-stack/.
                       provision.sh copies it to /opt/pipeline on the
                       guest; remote-provision.sh builds and starts it.
    scripts/
        create-disk.sh         build the disk + seed from the base image
        boot-vm.sh             start the VM (host-only networking; forwards
                               the dashboard's port 8080 and the ci-app
                               container's own sshd port 2226, alongside
                               the VM-level build-only SSH on 2225)
        stop-vm.sh             clean shutdown
        provision.sh           (host) copies docker-stack/ onto the guest,
                               then runs remote-provision.sh over SSH
        remote-provision.sh    (runs inside the VM) builds + starts the
                               docker-compose stack, pre-pulls alpine
                               (the escape step's throwaway image), and
                               installs a systemd unit so it survives
                               reboots. NOT confirmed safely re-runnable --
                               rebuild the disk from scratch
                               (create-disk.sh --force) to retry.
        verify.sh               proves all 10 flags work end-to-end, incl.
                               the real injection RCE and docker.sock escape
        export-vm.sh            snapshot + flatten to a standalone qcow2
        export-ova.sh            package that into a standard OVA
```

There is no single `box.sh` here (unlike the simpler single/multi-host
boxes) -- build the stack through the individual steps below, same as
`legendary-ferrymans-relay`'s own build, since the Docker-in-VM build
step (`docker compose build`) can take noticeably longer and is worth
watching run on its own.

## Build from source

```
cd vm
# put ubuntu-24.04-server-cloudimg-amd64.img in images/ first
# put your own ed25519 keypair in keys/ctfbuilder_ed25519[.pub],
# and reference the .pub in cloud-init/user-data.yaml
# generate a release secret: openssl rand -hex 32 > ../organizer/release-secret.txt
./scripts/create-disk.sh
./scripts/boot-vm.sh      # wait a few minutes for first boot + cloud-init
./scripts/provision.sh    # copies docker-stack/, builds + starts the compose stack
./scripts/verify.sh       # proves all 10 flags before you export anything
./scripts/export-vm.sh
./scripts/export-ova.sh
```

Before committing or uploading, run `../scripts/check-flag-leak.sh`
from the repo root to confirm no real flag value ever landed in the
tracked source tree.

## Using the pre-built OVA

Download the `.ova` from this repo's Releases page, then File > Import
Appliance in VirtualBox (or Open in VMware Workstation/Fusion). Power
it on and wait a few minutes -- building and starting the internal
docker-compose stack happens automatically on first boot and can take
a while depending on your hardware. Once up:

- Dashboard: the VM's forwarded port 8080 (NAT adapter -- check your
  hypervisor's own port-forwarding rules for the actual mapped port).
- The real player foothold is SSH to the **ci-app container itself**
  (not the VM), on the VM's forwarded port 2226, using the
  `pipeline-ops` account and the password its own `/docs` page
  discloses.

**This is an intentionally vulnerable machine, and its final stage is
a real Docker-socket container escape. Import it only on an isolated
network/host.**
