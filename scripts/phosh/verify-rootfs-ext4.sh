#!/bin/bash
# Static verification of the final ext4 rootfs image using debugfs (no mount/boot).
# usage: verify-rootfs-ext4.sh [IMAGE]   (default: $OP9R_ROOTFS_DIR/out/...ext4)
R=${OP9R_ROOTFS_DIR:-/home/river/op9r/rootfs}
OUT=$R/out
IMG=${1:-$OUT/op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.ext4}
REPORT=$OUT/verification.txt
fail=0
pass() { echo "PASS  $1"; }
bad()  { echo "FAIL  $1"; fail=$((fail+1)); }
D() { debugfs -R "$1" "$IMG" 2>/dev/null; }
hastext() { D "cat $1" | grep -q -- "$2"; }
exists() { debugfs -R "stat $1" "$IMG" 2>&1 | grep -q '^Inode:'; }
executable() { debugfs -R "stat $1" "$IMG" 2>/dev/null | grep -q 'Mode:  0755\|Mode:  04755'; }

{
  echo "OnePlus 9R rootfs ext4 verification — $(date -u +%FT%TZ)"
  echo "artifact: $IMG"
  echo "sha256: $(sha256sum $IMG | awk '{print $1}')"
  echo
  e2fsck -fn "$IMG" > "$OUT/e2fsck.txt" 2>&1 && pass "e2fsck -fn clean" || bad "e2fsck -fn"
  tail -2 "$OUT/e2fsck.txt"
  dumpe2fs -h "$IMG" 2>/dev/null | grep -E 'Filesystem volume name|Filesystem state|Block count|Free blocks' || true
  echo
  hastext /usr/lib/os-release 'PRETTY_NAME="Ubuntu 26.04.1 LTS"' && pass "os-release Ubuntu 26.04.1 LTS" || bad "os-release"
  hastext /usr/lib/os-release 'VERSION="26.04.1 LTS (Resolute Raccoon)"' && pass "VERSION 26.04.1 LTS (Resolute Raccoon)" || bad "os-release VERSION"
  hastext /etc/fstab 'LABEL=op9r-rootfs / ext4 ' && pass "fstab LABEL=op9r-rootfs / ext4" || bad "fstab label"
  hastext /etc/hostname 'lemonades' && pass "hostname lemonades" || bad "hostname"
  executable /usr/local/libexec/phosh && pass "/usr/local/libexec/phosh executable" || bad "phosh binary"
  executable /usr/local/bin/phoc && pass "/usr/local/bin/phoc executable" || bad "phoc binary"
  executable /usr/local/bin/phosh-session && pass "phosh-session executable" || bad "phosh-session"
  executable /usr/local/bin/phosh-osk-stevia && pass "phosh-osk-stevia executable" || bad "stevia"
  executable /usr/local/bin/phosh-mobile-settings && pass "phosh-mobile-settings executable" || bad "mobile-settings"
  exists /usr/local/lib/aarch64-linux-gnu/libphosh-0.45.so.0 && pass "libphosh-0.45.so.0 present" || bad "libphosh"
  exists /usr/local/lib/aarch64-linux-gnu/libwlroots-0.20.so && pass "libwlroots-0.20 present" || bad "libwlroots"
  D 'ls -l /etc/systemd/system/graphical.target.wants' | grep -q 'phosh.service' && pass "phosh.service enabled in graphical.target.wants" || bad "phosh.service enable link"
  D 'ls -l /etc/systemd/system/multi-user.target.wants' | grep -q 'op9r-firstboot.service' && pass "op9r-firstboot.service enabled" || bad "firstboot enable link"
  D 'ls -l /etc/systemd/system/getty.target.wants' | grep -q 'serial-getty@ttyMSM0.service' && pass "serial-getty@ttyMSM0 enabled" || bad "ttyMSM0 getty"
  exists /etc/op9r/firstboot-pending && pass "firstboot-pending marker present" || bad "firstboot pending"
  executable /usr/lib/op9r/op9r-firstboot.sh && pass "firstboot script executable" || bad "firstboot script"
  exists /etc/cloud/cloud-init.disabled && pass "cloud-init.disabled marker present" || bad "cloud-init disabled"
  D 'ls -l /etc/ssh' | grep -q 'ssh_host_' && bad "SSH host private key present" || pass "no SSH host keys shipped"
  D 'ls -l /etc/systemd/system/sockets.target.wants' | grep -q 'ssh.socket' && bad "ssh.socket enabled" || pass "ssh.socket not enabled"
  D 'ls -l /etc/systemd/system/multi-user.target.wants' | grep -q 'ssh.service' && bad "ssh.service enabled" || pass "ssh.service not enabled"
  D 'ls -l /home' | grep -qE ' builder| ubuntu' && bad "cloud-init user home present" || pass "no builder/ubuntu home"
  exists /root/.ssh/authorized_keys && bad "root authorized_keys present" || pass "no root authorized_keys shipped"
  [ "$(D 'stat /etc/machine-id' | awk '/Size:/{print $2; exit}')" = "0" ] && pass "machine-id empty (first boot generates)" || bad "machine-id not empty"
  D 'cat /etc/passwd' | grep -q '^phosh:x:1000:' && pass "phosh user uid 1000" || bad "phosh uid"
  hastext /etc/shadow 'phosh:!' && pass "phosh password locked until firstboot sets random" || bad "phosh shadow state"
  exists /etc/op9r/build-manifest.txt && pass "build manifest present" || bad "manifest"
  D 'cat /etc/op9r/build-manifest.txt' | grep -q 'built_in: QEMU aarch64 VM' && pass "manifest says built in QEMU VM" || bad "manifest built_in"
  hastext /etc/ssh/sshd_config.d/10-op9r-key-only.conf 'PasswordAuthentication no' && pass "sshd key-only drop-in" || bad "sshd key-only"
  D 'stat /etc/systemd/system/default.target' | grep -q 'graphical.target' && pass "default.target -> graphical.target" || bad "default target"
  exists /tmp/op9r-rootfs.tar && echo "NOTE  /tmp/op9r-rootfs.tar is present (not expected)" || pass "/tmp contains no leftover tar"
  echo
  echo "--- /etc/op9r/build-manifest.txt (head) ---"
  D 'cat /etc/op9r/build-manifest.txt' | head -22
  echo
  if [ $fail -eq 0 ]; then echo "RESULT: PASS (0 failures)"; else echo "RESULT: FAIL ($fail failures)"; fi
} | tee "$REPORT"
[ $fail -eq 0 ]
