#!/bin/bash
# Finalize the ARM64 VM's root filesystem into a generic OnePlus 9R (lemonades)
# Ubuntu 26.04.1 + Phosh 0.59.0 rootfs and write an uncompressed tar to the share.
#
# Runs as root inside the QEMU guest only (refuses on real hardware).
set -euo pipefail

SHARE=${OP9R_SHARE:-/mnt/host}
OUT=$SHARE/out
mkdir -p "$OUT" "$SHARE/logs"
exec > >(tee -a "$SHARE/logs/guest-finalize.log") 2>&1

echo "=== guest-finalize START $(date -u +%FT%TZ)"

# ---------------------------------------------------------------- safety guards
[ "$(uname -m)" = aarch64 ] || { echo "REFUSING: not aarch64"; exit 1; }
[ "$(cat /etc/hostname 2>/dev/null)" = "op9r-builder" ] || { echo "REFUSING: unexpected hostname (not the builder VM)"; exit 1; }
MODEL=$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)
case "$MODEL" in
  *QEMU*|*qemu*|*KVM*|*kvm*) echo "builder DMI product: $MODEL" ;;
  *) echo "REFUSING: DMI product is '$MODEL', not a QEMU builder"; exit 1 ;;
esac

# ---------------------------------------------------------------- overlay
echo "=== applying overlay from $SHARE/overlay"
cp -a "$SHARE/overlay/." /
chown -R root:root /etc/op9r /usr/lib/op9r /etc/motd.d /etc/NetworkManager/conf.d \
  /etc/systemd/network /etc/systemd/system/op9r-firstboot.service \
  /etc/systemd/system/phosh.service /etc/systemd/system/ssh.service.d /etc/ssh/sshd_config.d/10-op9r-key-only.conf
chmod 0755 /usr/lib/op9r/op9r-firstboot.sh
for d in /etc/op9r /etc/motd.d /etc/systemd/network /etc/NetworkManager/conf.d          /etc/systemd/system/ssh.service.d /usr/lib/op9r; do
  chmod 0755 "$d"
done
chmod 0644 /etc/op9r/README /etc/op9r/firstboot-pending /etc/motd.d/10-op9r /etc/fstab \
  /etc/hostname /etc/hosts /etc/NetworkManager/conf.d/20-op9r-unmanaged-usb0.conf \
  /etc/systemd/network/10-op9r-usb0.network /etc/systemd/system/op9r-firstboot.service \
  /etc/systemd/system/phosh.service /etc/systemd/system/ssh.service.d/10-op9r-hostkeys.conf /etc/ssh/sshd_config.d/10-op9r-key-only.conf
chmod 0644 /etc/op9r/README

# ---------------------------------------------------------------- users
echo "=== users before:"; awk -F: '$3>=1000 && $3<65534 {print $1, $3, $6, $7}' /etc/passwd
for u in $(awk -F: '$3>=1000 && $3<65534 {print $1}' /etc/passwd); do
  [ "$u" = phosh ] && continue
  userdel -f -r "$u" >/dev/null 2>&1 || true
  if id "$u" >/dev/null 2>&1; then
    usermod -L -s /usr/sbin/nologin "$u" >/dev/null 2>&1 || true
    rm -rf "/home/$u" || true
  fi
done
# Whatever still owns uid 1000 is renamed to phosh; phosh.service requires uid 1000.
if ! id phosh >/dev/null 2>&1; then
  old=$(getent passwd 1000 | cut -d: -f1 || true)
  if [ -n "$old" ]; then
    groupmod -n phosh "$old" >/dev/null 2>&1 || true
    usermod -l phosh -d /home/phosh -m -s /bin/bash "$old" || true
  fi
fi
if ! id phosh >/dev/null 2>&1; then
  useradd -m -u 1000 -s /bin/bash phosh
fi
usermod -s /bin/bash phosh
for g in sudo adm dialout cdrom floppy audio dip video plugdev netdev render input bluetooth; do
  getent group "$g" >/dev/null && usermod -aG "$g" phosh || true
done
[ "$(id -u phosh)" = 1000 ] || { echo "FATAL: phosh uid is not 1000"; exit 1; }
rm -rf /home/phosh/.ssh /home/phosh/.aws /home/phosh/.config /home/phosh/.cache \
  /home/phosh/.local /home/phosh/.bash_history /home/phosh/.python_history /home/phosh/.wget-hsts
rm -rf /root/.ssh /root/.bash_history /root/.wget-hsts /root/.python_history
rm -f /etc/sudoers.d/90-cloud-init-users /etc/sudoers.d/90-cloud-init-users-*
echo "=== users after:"; getent passwd phosh; id phosh

# ---------------------------------------------------------------- systemd
echo "=== configuring systemd units"
systemctl daemon-reload
systemctl --no-reload set-default graphical.target
systemctl --no-reload enable phosh.service op9r-firstboot.service serial-getty@ttyMSM0.service
systemctl --no-reload enable systemd-networkd.service 2>/dev/null || true
if systemctl cat NetworkManager.service >/dev/null 2>&1; then systemctl --no-reload enable NetworkManager.service; fi
# Not needed on the 9R (or not useful), and in some cases they block boot.
for u in \
  cloud-init-local.service cloud-init.service cloud-config.service cloud-final.service \
  cloud-init-main.service cloud-init-generator.service \
  ModemManager.service lxd-installer.socket open-vm-tools.service vgauth.service \
  snapd.service snapd.socket snapd.apparmor.service snapd.autoimport.service \
  snapd.core-fixup.service snapd.recovery-chooser-trigger.service snapd.seeded.service \
  ua-reboot-cmds.service ubuntu-advantage.service ubuntu-advantage-timer.service ua-timer.timer \
  apport.service apport-autoreport.path apport-autoreport.timer apport-forward.socket \
  e2scrub_reap.service e2scrub_all.timer multipathd.service multipathd.socket \
  open-iscsi.service iscsid.socket secureboot-db.service \
  systemd-networkd-wait-online.service NetworkManager-wait-online.service \
  ssh.service ssh.socket; do
  systemctl --no-reload disable "$u" >/dev/null 2>&1 || true
done
# One reload for all the unit changes above (systemctl enable/disable would
# otherwise reload the manager after every single unit; under TCG that made
# this loop take >10 minutes).
systemctl daemon-reload
echo "=== default target: $(systemctl get-default)"
echo "=== enabled links of interest:"
find /etc/systemd/system -maxdepth 2 -type l \( -name 'phosh.service' -o -name 'op9r-firstboot.service' -o -name 'serial-getty@ttyMSM0.service' -o -name 'ssh.service' -o -name 'ssh.socket' \) -printf '%p -> %l\n' 2>/dev/null || true

# ---------------------------------------------------------------- disable cloud-init / wipe cloud state
echo "=== removing cloud-init and VM state"
touch /etc/cloud/cloud-init.disabled
rm -rf /var/lib/cloud/*
rm -f /etc/netplan/*.yaml
rm -f /etc/ssh/sshd_config.d/50-cloud-init.conf
rm -f /etc/ssh/ssh_host_*
rm -rf /etc/NetworkManager/system-connections/*
rm -f /etc/udev/rules.d/70-persistent-net.rules
rm -f /var/lib/systemd/random-seed /var/lib/systemd/credential.secret
: > /etc/machine-id
if [ -e /var/lib/dbus/machine-id ] && [ ! -L /var/lib/dbus/machine-id ]; then rm -f /var/lib/dbus/machine-id; fi
[ -e /var/lib/dbus/machine-id ] || ln -s /etc/machine-id /var/lib/dbus/machine-id
rm -rf /var/log/journal/* /var/log/installer
find /var/log -xdev -type f -size +0c -exec truncate -s 0 {} + 2>/dev/null || true
: > /var/log/lastlog 2>/dev/null || true
rm -rf /tmp/* /tmp/.[!.]* /var/tmp/* /var/tmp/.[!.]* /var/cache/apt/* /var/lib/apt/lists/* /var/cache/debconf/*-old 2>/dev/null || true
rm -rf /root/.cache /root/.local/share/Trash 2>/dev/null || true
rm -f /root/op9r-firstboot-credentials.txt

# ---------------------------------------------------------------- manifest
echo "=== writing /etc/op9r/build-manifest.txt"
{
  echo "# OnePlus 9R (lemonades) Ubuntu 26.04.1 LTS ARM64 + Phosh 0.59.0 rootfs"
  echo "built_utc: $(date -u +%FT%TZ)"
  echo "base: $(. /etc/os-release; echo "$PRETTY_NAME") ($(dpkg-query -W -f='${Version}' base-files 2>/dev/null || echo '?'))"
  echo "built_in: QEMU aarch64 VM (Ubuntu cloud image 20261212), NOT installed on a phone"
  echo "phosh_stack_prefix: /usr/local (source-built from upstream release tarballs)"
  echo "tarballs_sha256: see /usr/share/doc/op9r/phosh-0.59.0-sources.sha256"
  echo
  for p in systemd base-files cloud-init openssh-server gnome-shell-common gnome-session \
           gnome-settings-daemon gsettings-desktop-schemas network-manager modemmanager \
           libgtk-3-0t64 libgtk-4-1 libadwaita-1-0 libgnome-desktop-3-20t64 \
           libgnome-desktop-4-2t64 libgmobile0 libfeedback-0.0-0 feedbackd libwlroots-0.19 \
           mesa-vulkan-drivers libgl1-mesa-dri xdg-desktop-portal linux-image-generic; do
    dpkg-query -W -f='dpkg: ${Package} ${Version}\n' "$p" 2>/dev/null || true
  done
  echo
  echo "# /usr/local binaries (built by scripts/phosh/guest-build-phosh.sh):"
  (cd /usr/local/bin && ls -1 phosh phoc phosh-session phosh-osk-stevia phosh-mobile-settings 2>/dev/null || true)
  echo "# versions: $(/usr/local/bin/phoc --version 2>/dev/null | head -1 || true)"
  echo "# sha256 of /usr/local/lib/aarch64-linux-gnu/libwlroots-0.20.so.0:"
  sha256sum /usr/local/lib/aarch64-linux-gnu/libwlroots-0.20.so.0 2>/dev/null || true
} > /etc/op9r/build-manifest.txt
mkdir -p /usr/share/doc/op9r
cp -f "$SHARE/phosh-0.59.0-sources.sha256" /usr/share/doc/op9r/phosh-0.59.0-sources.sha256 2>/dev/null || true
cat /etc/op9r/build-manifest.txt

# ---------------------------------------------------------------- tar
echo "=== creating rootfs tar"
TAR="$OUT/op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.tar"
rm -f "$TAR" /tmp/op9r-rootfs.tar
# --one-file-system leaves out /proc, /sys, /dev, /run and the 9p host share.
# GNU tar returns 1 if a directory such as ./sys changes its mtime while being
# read; that is harmless here. Treat only >1 as fatal. (The 2026-12-23 build
# aborted after tar returned 1, before copying the archive to the host share.)
sync
set +e
tar --one-file-system --numeric-owner --xattrs --xattrs-include='*' --acls \
    --exclude='./lost+found' --exclude='./mnt/host' --exclude='./tmp/op9r-rootfs.tar' \
    --warning=no-file-changed \
    -cpf /tmp/op9r-rootfs.tar -C / .
tar_rc=$?
set -e
echo "tar exit status: $tar_rc (0 or 1 accepted; 1 = a file such as ./sys changed while reading)"
if [ "$tar_rc" -gt 1 ]; then echo "FATAL: tar failed with $tar_rc"; exit "$tar_rc"; fi
ls -l /tmp/op9r-rootfs.tar
cp -f /tmp/op9r-rootfs.tar "$TAR"
sha256sum "$TAR" > "$OUT/op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.tar.sha256"
wc -c "$TAR"
rm -f /tmp/op9r-rootfs.tar
echo "=== guest-finalize COMPLETE $(date -u +%FT%TZ)"
echo "complete $(date -u +%FT%TZ)" > "$OUT/finalize.done"
