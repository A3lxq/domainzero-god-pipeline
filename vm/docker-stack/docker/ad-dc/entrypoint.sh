#!/bin/bash
set -e

: "${CTF_SECRET:?CTF_SECRET must be set}"
export CTF_SECRET

flag() { python3 /opt/generate_flags.py "$1"; }

REALM="DOMAINZERO.LOCAL"
DOMAIN="DOMAINZERO"
ADMIN_BOOTSTRAP_PASSWORD="Pr0vis10n-Only-2024!"  # provisioning-only, never meant to be found by a player
CI_VIEWER_USER="ci-viewer"
CI_VIEWER_PASSWORD="Onboarding-Temp-2026!"  # fixed/narrative -- identical for every team, leaked via the onboarding share

echo "[*] Provisioning the DOMAINZERO domain..."
rm -f /etc/samba/smb.conf  # the package's own default (standalone server role) conflicts with provision
samba-tool domain provision \
    --use-rfc2307 \
    --realm="${REALM}" \
    --domain="${DOMAIN}" \
    --server-role=dc \
    --dns-backend=SAMBA_INTERNAL \
    --adminpass="${ADMIN_BOOTSTRAP_PASSWORD}" >/tmp/provision.log 2>&1

echo "[*] Creating the ci-viewer account..."
samba-tool user create "${CI_VIEWER_USER}" "${CI_VIEWER_PASSWORD}" >/dev/null

samba -i &
echo "[*] Waiting for samba to come up..."
for i in $(seq 1 30); do
    if timeout 1 bash -c "echo > /dev/tcp/127.0.0.1/389" 2>/dev/null; then break; fi
    sleep 1
done
# Plain LDAP (389) accepting connections doesn't mean LDAPS (636) is
# ready yet too -- samba brings its listeners up in its own order, and
# the gap between them widens under a slow/loaded host (confirmed
# directly: a fixed 2s sleep here was enough on a fast native Docker
# host but not under nested emulation, where ldapmodify below hit
# "Can't contact LDAP server" and, with this script's own `set -e`,
# took the whole container down with it). Wait on 636 specifically,
# with a longer budget, instead of guessing a fixed extra delay.
for i in $(seq 1 60); do
    if timeout 1 bash -c "echo > /dev/tcp/127.0.0.1/636" 2>/dev/null; then break; fi
    sleep 1
done
sleep 2

BASE_DN="DC=domainzero,DC=local"
ldap_set_description() {
    local dn="$1" value="$2"
    cat > /tmp/mod.ldif <<EOF
dn: ${dn}
changetype: modify
replace: description
description: ${value}
EOF
    # Retried, not just a single attempt -- the LDAPS listener can
    # still refuse the first connection or two right after the port
    # itself starts accepting TCP, same class of startup race as the
    # wait loop above.
    for i in $(seq 1 15); do
        if LDAPTLS_REQCERT=never ldapmodify -x \
            -D "CN=Administrator,CN=Users,${BASE_DN}" -w "${ADMIN_BOOTSTRAP_PASSWORD}" \
            -H ldaps://127.0.0.1 -f /tmp/mod.ldif >/dev/null 2>/tmp/ldapmodify_err.log; then
            return 0
        fi
        sleep 2
    done
    cat /tmp/ldapmodify_err.log >&2
    return 1
}

# Flag 4: ci-viewer's own description, readable only once authenticated
# with the leaked credential -- hints at the pipeline's own job #4
# ("nightly-build") taking an unsanitized "target" parameter.
ldap_set_description "CN=${CI_VIEWER_USER},CN=Users,${BASE_DN}" \
    "$(flag 4) -- heads up: the nightly-build job's own 'target' parameter has never been sanitized. IT flagged it, pipeline team said it was low priority since it's behind login."

# --- Guest-accessible onboarding share (flags 1-3 happen on ci-app; --
# --- this share leaks flag 3 + the ci-viewer credential itself) --------
mkdir -p /srv/shares/it-onboarding
cp /opt/shares/it-onboarding/* /srv/shares/it-onboarding/
sed -i "s/FLAG3_PLACEHOLDER/$(flag 3)/" /srv/shares/it-onboarding/welcome.txt
chmod -R a+rX /srv/shares/it-onboarding

cat >> /etc/samba/smb.conf <<EOF

[it-onboarding]
    path = /srv/shares/it-onboarding
    guest ok = yes
    browseable = yes
    read only = yes
EOF
smbcontrol all reload-config >/dev/null 2>&1 || true

echo "[*] domainzero-god-pipeline ad-dc ready."
wait -n
