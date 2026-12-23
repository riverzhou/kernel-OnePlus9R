#!/bin/sh
# SPDX-License-Identifier: MIT
#
# OnePlus 9R rootfs first-boot provisioning.
#
# The image ships /etc/op9r/firstboot-pending. On the first boot only, this
# script generates a per-device random password for the two accounts the image
# contains (root, phosh), shows it on the kernel console / serial ports, stores a
# root-only copy, and removes the flag. No credential is baked into the image
# and no private key is shipped.
#
# The serial port getty is started separately (serial-getty@ttyMSM0.service);
# this script only writes the message to an already existing tty device.
set -eu

FLAG=/etc/op9r/firstboot-pending
[ -e "$FLAG" ] || exit 0

umask 077

# 20 characters from an unambiguous alphabet (base64-like, no quoting chars).
pw=$(tr -dc 'A-HJ-NP-Za-km-z2-9' </dev/urandom | head -c 20 || true)
if [ "${#pw}" -lt 16 ]; then
    echo "op9r-firstboot: could not read random bytes" >&2
    exit 1
fi

for user in root phosh; do
    if id "$user" >/dev/null 2>&1; then
        printf '%s:%s\n' "$user" "$pw" | chpasswd
    fi
done

host=$(hostname 2>/dev/null || echo op9r)
cat > /root/op9r-firstboot-credentials.txt <<EOF
OnePlus 9R / Ubuntu 26.04.1 + Phosh first-boot credentials
host:  $host
root:  $pw
phosh: $pw

These passwords were generated once on this device at first boot.
Change them with passwd(1) and delete this file afterwards.

SSH is disabled by default and is key-only. Add an authorized key and run
"systemctl start ssh.service" (or use the SSH quick setting in Phosh) when needed.
Phosh auto-starts on tty7 as uid 1000 (user "phosh").
EOF
chmod 600 /root/op9r-firstboot-credentials.txt

msg=$(cat <<EOF

================ OnePlus 9R first boot ================
host:  $host
root:  $pw
phosh: $pw

Generated once on this device. Change with passwd(1).
SSH is stopped by default; add an SSH key before enabling it.
Full copy: /root/op9r-firstboot-credentials.txt
======================================================

EOF
)

for dev in /dev/console /dev/ttyMSM0 /dev/ttyS0 /dev/ttyAMA0; do
    [ -c "$dev" ] || continue
    printf '%s\n' "$msg" > "$dev" 2>/dev/null || true
done

rm -f "$FLAG"
date -u +'%Y-%m-%dT%H:%M:%SZ' > /var/lib/op9r-firstboot-done
sync
