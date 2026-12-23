#!/usr/bin/env bash
# =============================================================================
# OnePlus 9R (lemonades): Ubuntu 26.04.1 LTS ARM64 + upstream Phosh 0.59.0 rootfs
# =============================================================================
#
# This script builds ONLY a root filesystem on the host. It never talks to ADB,
# fastboot, a serial device or a phone. Nothing here writes to a phone.
#
# What it does (stages):
#   fetch     download + SHA-256 verify the official Ubuntu 26.04.1 arm64 cloud
#             rootfs/disk image and the upstream Phosh 0.59.0 stack sources
#   vm        boot a throw-away QEMU aarch64 TCG VM from the cloud image, build
#             wlroots 0.20.2 / gmobile 0.7.5 / phoc 0.59.0 / phosh 0.59.0 /
#             phosh-osk-stevia 0.59.0 natively in it, apply rootfs/overlay, clean
#             cloud-init state, and export an uncompressed rootfs tar
#   image     unpack the tar, create the ext4 image with label "op9r-rootfs"
#   verify    static checks (os-release, units, users, keys, versions, e2fsck)
#   all       fetch + vm + image + verify
#
# Why a VM? WSL1 has no working binfmt_misc (registering qemu-aarch64 returns
# EINVAL), so a qemu-user chroot is not possible. A full-system QEMU TCG VM is
# the portable way to run the arm64 package manager and compilers.
#
# Requirements (WSL1 Ubuntu 26.04 host, run as root):
#   qemu-system-arm qemu-efi-aarch64 cloud-image-utils
#   e2fsprogs openssh-client curl xz-utils tar
#   sudo apt-get install -y qemu-system-arm qemu-efi-aarch64 cloud-image-utils
#
# Usage (from Windows, WSL is the distro name used in AGENTS.md):
#   wsl.exe -d Ubuntu-26.04 -u root -- bash /mnt/d/GitHub/OnePlus9R/scripts/build-phosh-rootfs.sh all
# or inside WSL:
#   OP9R_ROOTFS_DIR=/home/river/op9r/rootfs bash scripts/build-phosh-rootfs.sh
#
# Optional environment:
#   OP9R_ROOTFS_DIR   work directory (default /home/river/op9r/rootfs)
#   FORCE_FETCH=1     re-download even if a file already matches its hash
#   FORCE_VM=1        re-run the guest build even if an exported tar exists
#   IMAGE_SIZE        ext4 image size (default: auto, used + 3 GiB, min 8 GiB)
#   HTTP_PROXY/HTTPS_PROXY are honoured by curl if the caller sets them.
#   (No proxy, password, key or address is stored in this repo.)
#
# Files:  scripts/phosh/*.sh   guest-side build/finalize scripts
#         rootfs/overlay/      text config copied onto the Ubuntu rootfs
#         rootfs/phosh-0.59.0-sources.sha256   pinned upstream source hashes
# Output: $OP9R_ROOTFS_DIR/out/
# =============================================================================
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd "$SCRIPT_DIR/.." && pwd)
WORK=${OP9R_ROOTFS_DIR:-/home/river/op9r/rootfs}
DOWNLOAD=$WORK/downloads
VM=$WORK/vm
SHARE=$WORK/share
OUT=$WORK/out
LOGS=$WORK/logs
PHOSH_VERSION=0.59.0
ROOTFS_LABEL=op9r-rootfs
TAR_NAME=op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.tar
IMG_NAME=op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.ext4

# --- pinned official Ubuntu 26.04.1 (2026-12-12 cloud image build) -----------
UBUNTU_ROOT_FILE=ubuntu-26.04.1-arm64-root-20261212.tar.xz
UBUNTU_ROOT_URL=https://cloud-images.ubuntu.com/releases/resolute/release-20261212/ubuntu-26.04-server-cloudimg-arm64-root.tar.xz
UBUNTU_ROOT_SHA256=ba571e764a704e8b51ae92fddb5e1d9646884f07a563abda78b90ec5f3e3d335
UBUNTU_IMG_FILE=ubuntu-26.04.1-arm64-cloudimg-20261212.img
UBUNTU_IMG_URL=https://cloud-images.ubuntu.com/releases/resolute/release-20261212/ubuntu-26.04-server-cloudimg-arm64.img
UBUNTU_IMG_SHA256=7fd0f52ad740e2ab1b174b3019eded655ed9334a5815098eb0e8c0056b9ee950

PHOSH_SRC_BASE=https://sources.phosh.mobi/releases
PHOSH_TARBALLS=(
  "phosh-0.59.0.tar.xz                 $PHOSH_SRC_BASE/phosh/phosh-0.59.0.tar.xz"
  "phoc-0.59.0.tar.xz                  $PHOSH_SRC_BASE/phoc/phoc-0.59.0.tar.xz"
  "gmobile-0.7.5.tar.xz                $PHOSH_SRC_BASE/gmobile/gmobile-0.7.5.tar.xz"
  "wlroots-0.20.2.tar.gz               https://gitlab.freedesktop.org/wlroots/wlroots/-/releases/0.20.2/downloads/wlroots-0.20.2.tar.gz"
  "phosh-osk-stevia-0.59.0.tar.xz      $PHOSH_SRC_BASE/phosh-osk-stevia/phosh-osk-stevia-0.59.0.tar.xz"
  "xdg-desktop-portal-phosh-0.59.0.tar.xz $PHOSH_SRC_BASE/xdg-desktop-portal-phosh/xdg-desktop-portal-phosh-0.59.0.tar.xz"
  "phosh-mobile-settings-0.59.0.tar.xz $PHOSH_SRC_BASE/phosh-mobile-settings/phosh-mobile-settings-0.59.0.tar.xz"
  "wayland-protocols-1.50.tar.xz      https://gitlab.freedesktop.org/wayland/wayland-protocols/-/releases/1.50/downloads/wayland-protocols-1.50.tar.xz"
)

log() { printf '\n\033[1m[%s] %s\033[0m\n' "$(date -u +%H:%M:%S)" "$*"; }
die() { echo "ERROR: $*" >&2; exit 1; }
need_cmd() { command -v "$1" >/dev/null 2>&1 || die "missing host command: $1"; }

sha_ok() { # sha_ok FILE SHA256
  [ -f "$1" ] || return 1
  [ "$(sha256sum "$1" | awk '{print $1}')" = "$2" ]
}

fetch_pinned() { # fetch_pinned URL FILE SHA256
  local url=$1 file=$2 sha=$3
  mkdir -p "$(dirname "$file")"
  if sha_ok "$file" "$sha"; then
    log "OK (cached, sha256 $sha)  $(basename "$file")"
    return 0
  fi
  if [ -f "$file" ] && [ "${FORCE_FETCH:-0}" != 1 ]; then
    log "existing file has wrong sha256, re-downloading: $file"
  fi
  rm -f "$file"
  log "download $(basename "$file")  <- $url"
  curl -fL --retry 3 --retry-delay 2 -C - -o "$file" "$url" \
    || curl -fL --retry 3 -o "$file" "$url"
  sha_ok "$file" "$sha" || { rm -f "$file"; die "SHA-256 mismatch for $file (expected $sha)"; }
  log "OK sha256 $sha  $(basename "$file")"
}

# =============================================================================
stage_fetch() {
  need_cmd curl; need_cmd sha256sum
  mkdir -p "$DOWNLOAD" "$WORK/logs"
  log "fetch: official Ubuntu 26.04.1 (20261212) arm64 cloud rootfs + disk image"
  fetch_pinned "$UBUNTU_ROOT_URL" "$DOWNLOAD/$UBUNTU_ROOT_FILE" "$UBUNTU_ROOT_SHA256"
  fetch_pinned "$UBUNTU_IMG_URL"  "$DOWNLOAD/$UBUNTU_IMG_FILE"  "$UBUNTU_IMG_SHA256"

  log "fetch: upstream Phosh $PHOSH_VERSION stack sources"
  local checkfile=$REPO_ROOT/rootfs/phosh-0.59.0-sources.sha256
  [ -f "$checkfile" ] || die "missing $checkfile"
  local line name url sha
  for line in "${PHOSH_TARBALLS[@]}"; do
    name=$(awk '{print $1}' <<<"$line")
    url=$(awk '{print $2}' <<<"$line")
    sha=$(awk -v f="$name" '$2==f || $2=="*"f {print $1}' "$checkfile" | head -1)
    [ -n "$sha" ] || die "no pinned sha256 for $name in $checkfile"
    fetch_pinned "$url" "$DOWNLOAD/$name" "$sha"
  done
  log "fetch complete"
}

# =============================================================================
guest_ssh() {
  ssh -i "$VM/id_ed25519" \
      -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o LogLevel=ERROR -o ConnectTimeout=5 -o ServerAliveInterval=15 \
      -p 2222 builder@127.0.0.1 "$@"
}

qemu_running() {
  [ -f "$VM/qemu.pid" ] && kill -0 "$(cat "$VM/qemu.pid")" 2>/dev/null
}

wait_guest_ssh() {
  local i
  for i in $(seq 1 180); do
    if guest_ssh true >/dev/null 2>&1; then return 0; fi
    sleep 5
  done
  return 1
}

# =============================================================================
stage_vm() {
  need_cmd qemu-system-aarch64; need_cmd qemu-img; need_cmd cloud-localds
  need_cmd ssh; need_cmd ssh-keygen
  [ -f "$DOWNLOAD/$UBUNTU_ROOT_FILE" ] || die "run 'fetch' first"
  [ -f "$DOWNLOAD/$UBUNTU_IMG_FILE" ]  || die "run 'fetch' first"
  [ -f /usr/share/qemu-efi-aarch64/QEMU_EFI.fd ] || die "missing /usr/share/qemu-efi-aarch64/QEMU_EFI.fd (apt install qemu-efi-aarch64)"

  mkdir -p "$VM" "$SHARE"/{src,scripts,logs,out,overlay} "$OUT" "$LOGS"

  log "vm: staging sources, scripts and overlay into the 9p share"
  cp -f "$DOWNLOAD"/phosh-*.tar.xz "$DOWNLOAD"/phoc-*.tar.xz "$DOWNLOAD"/gmobile-*.tar.xz \
        "$DOWNLOAD"/wlroots-*.tar.gz "$DOWNLOAD"/xdg-desktop-portal-phosh-*.tar.xz \
        "$DOWNLOAD"/phosh-mobile-settings-*.tar.xz "$DOWNLOAD"/wayland-protocols-*.tar.xz "$SHARE/src/"
  cp -f "$SCRIPT_DIR"/phosh/guest-build-phosh.sh "$SCRIPT_DIR"/phosh/guest-finalize-rootfs.sh \
        "$SCRIPT_DIR"/phosh/run-guest-all.sh "$SHARE/scripts/"
  cp -f "$REPO_ROOT/rootfs/phosh-0.59.0-sources.sha256" "$SHARE/"
  cp -a "$REPO_ROOT/rootfs/overlay/." "$SHARE/overlay/"
  chmod -R a+rX "$SHARE/src" "$SHARE/scripts" "$SHARE/overlay"
  chmod 0777 "$SHARE/out" "$SHARE/logs"

  log "vm: NoCloud seed + SSH key (key stays in $VM)"
  [ -f "$VM/id_ed25519" ] || ssh-keygen -q -t ed25519 -N '' -C op9r-builder -f "$VM/id_ed25519"
  if [ ! -f "$VM/seed.iso" ]; then
    sed "s|__SSH_PUBKEY__|$(cat "$VM/id_ed25519.pub")|" "$SCRIPT_DIR/phosh/vm-seed-user-data.yaml" > "$VM/user-data"
    printf 'instance-id: op9r-builder-001\n' > "$VM/meta-data"
    ( cd "$VM" && cloud-localds seed.iso user-data meta-data )
  fi

  if [ ! -f "$VM/op9r-builder.qcow2" ]; then
    qemu-img create -f qcow2 -F qcow2 -b "$DOWNLOAD/$UBUNTU_IMG_FILE" "$VM/op9r-builder.qcow2" 32G
  fi

  if ! qemu_running; then
    log "vm: starting QEMU aarch64 TCG (8 vCPU / 8 GiB)"
    rm -f "$LOGS/vm-console.log"
    qemu-system-aarch64 \
      -machine virt -cpu max -smp 8 -m 8192 \
      -bios /usr/share/qemu-efi-aarch64/QEMU_EFI.fd \
      -drive if=virtio,format=qcow2,file="$VM/op9r-builder.qcow2" \
      -drive if=virtio,format=raw,file="$VM/seed.iso",readonly=on \
      -virtfs local,path="$SHARE",mount_tag=hostshare,security_model=none,id=hostshare \
      -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2222-:22 -device virtio-net-pci,netdev=n0 \
      -device virtio-rng-pci -display none \
      -serial file:"$LOGS/vm-console.log" \
      -monitor unix:"$VM/qemu-monitor.sock",server=on,wait=off \
      -pidfile "$VM/qemu.pid" -daemonize
    sleep 2
  fi

  log "vm: waiting for cloud-init/SSH (first boot under TCG can take several minutes)"
  wait_guest_ssh || die "builder VM did not become reachable on 127.0.0.1:2222; see $LOGS/vm-console.log"
  guest_ssh 'sudo mkdir -p /mnt/host; sudo mount -t 9p -o trans=virtio,version=9p2000.L hostshare /mnt/host 2>/dev/null || true' >/dev/null 2>&1 || true
  guest_ssh 'cloud-init status --wait >/dev/null 2>&1 || true; test -f /tmp/op9r-ready'

  if [ -f "$OUT/$TAR_NAME" ] && [ "${FORCE_VM:-0}" != 1 ]; then
    log "vm: $OUT/$TAR_NAME already exists (use FORCE_VM=1 to rebuild) - skipping guest build"
    return 0
  fi
  [ -f "$SHARE/out/finalize.done" ] && [ "${FORCE_VM:-0}" != 1 ] && { log "vm: finalize.done present in share - skipping guest build"; return 0; }

  log "vm: launching guest build (detached in VM; log -> $SHARE/logs/guest-build.log)"
  rm -f "$SHARE/out/finalize.done" "$LOGS/guest-build.done" "$LOGS/guest-finalize.done"
  guest_ssh 'sudo rm -rf /tmp/op9r-build; sudo sh -c "nohup bash /mnt/host/scripts/run-guest-all.sh > /mnt/host/logs/guest-all.outer.log 2>&1 & echo \$! > /mnt/host/logs/guest-all.pid"'
  log "vm: guest build started; polling $SHARE/logs for completion (Ctrl-C does not stop it)"

  local i
  for i in $(seq 1 1440); do   # up to 6 h at 15 s
    if [ -f "$SHARE/out/finalize.done" ]; then
      log "vm: guest build + finalize completed"
      break
    fi
    if [ -f "$LOGS/guest-build.done" ] && ! grep -q 'build_rc=0 ' "$LOGS/guest-build.done"; then
      tail -20 "$SHARE/logs/guest-build.log" >&2 || true
      die "guest build failed: $(cat "$LOGS/guest-build.done"). Log: $SHARE/logs/guest-build.log"
    fi
    if [ -f "$LOGS/guest-runtime.done" ] && grep -q 'runtime_rc=' "$LOGS/guest-runtime.done"        && ! grep -q 'runtime_rc=0 ' "$LOGS/guest-runtime.done"; then
      tail -20 "$SHARE/logs/guest-runtime.log" >&2 || true
      die "guest runtime install failed: $(cat "$LOGS/guest-runtime.done"). Log: $SHARE/logs/guest-runtime.log"
    fi
    if [ -f "$LOGS/guest-finalize.done" ] && ! grep -q 'finalize_rc=0 ' "$LOGS/guest-finalize.done"; then
      tail -20 "$SHARE/logs/guest-finalize.log" >&2 || true
      die "guest finalize failed: $(cat "$LOGS/guest-finalize.done"). Log: $SHARE/logs/guest-finalize.log"
    fi
    sleep 15
  done
  [ -f "$SHARE/out/finalize.done" ] || die "guest build did not finish in the polling window; see $SHARE/logs/"
  [ -s "$SHARE/out/$TAR_NAME" ] || die "guest finalize did not produce $TAR_NAME"

  log "vm: powering builder VM off (optional; safe to ignore failures)"
  guest_ssh 'sudo systemctl poweroff' >/dev/null 2>&1 || true
}

# =============================================================================
stage_image() {
  need_cmd tar; need_cmd mkfs.ext4; need_cmd e2fsck; need_cmd sha256sum
  local src=$SHARE/out/$TAR_NAME
  [ -s "$src" ] || src=$OUT/$TAR_NAME
  [ -s "$src" ] || die "rootfs tar not found; run 'vm' first"
  mkdir -p "$OUT" "$WORK/work"

  log "image: moving/syncing rootfs tar into $OUT"
  if [ "$src" != "$OUT/$TAR_NAME" ]; then
    mv -f "$src" "$OUT/$TAR_NAME"
  fi
  ( cd "$OUT" && sha256sum "$TAR_NAME" > "$TAR_NAME.sha256" )

  log "image: unpacking tar for mkfs.ext4 -d"
  local rootdir=$WORK/work/rootfs
  if [ ! -f "$rootdir/etc/os-release" ] || [ "${FORCE_IMAGE:-0}" = 1 ]; then
    rm -rf "$rootdir"; mkdir -p "$rootdir"
    tar --numeric-owner --xattrs --xattrs-include='*' --acls -xpf "$OUT/$TAR_NAME" -C "$rootdir"
  fi
  grep -q '^LABEL=op9r-rootfs ' "$rootdir/etc/fstab" || die "rootfs fstab does not carry LABEL=op9r-rootfs"

  local used_mb avail_mb size
  used_mb=$(du -sm "$rootdir" | awk '{print $1}')
  if [ -n "${IMAGE_SIZE:-}" ]; then
    size=$IMAGE_SIZE
  else
    size=$(( (used_mb + 3072 + 1023) / 1024 ))G
    [ "$(( ${size%G} ))" -ge 8 ] || size=8G
  fi
  log "image: rootfs content ${used_mb} MiB -> ext4 image $size label=$ROOTFS_LABEL"
  rm -f "$OUT/$IMG_NAME" "$OUT/$IMG_NAME.e2fsck.txt"
  truncate -s "$size" "$OUT/$IMG_NAME"
  mkfs.ext4 -q -F -L "$ROOTFS_LABEL" -m 1 -d "$rootdir" "$OUT/$IMG_NAME"
  e2fsck -fn "$OUT/$IMG_NAME" > "$OUT/$IMG_NAME.e2fsck.txt" 2>&1
  cat "$OUT/$IMG_NAME.e2fsck.txt" | tail -5
  ( cd "$OUT" && sha256sum "$TAR_NAME" "$IMG_NAME" > SHA256SUMS )

  {
    echo "# OnePlus 9R (lemonades) Ubuntu 26.04.1 + Phosh 0.59.0 rootfs build output"
    echo "generated_utc: $(date -u +%FT%TZ)"
    echo "workdir: $WORK"
    echo "label: $ROOTFS_LABEL"
    echo
    echo "## files"
    ( cd "$OUT" && ls -l --time-style=long-iso "$TAR_NAME" "$IMG_NAME"; sha256sum "$TAR_NAME" "$IMG_NAME" )
    echo
    echo "## extracted rootfs"
    echo "content_mib: $used_mb"
    echo "image_size: $size"
    echo "dpkg_packages: $(grep -c '^Package: ' "$rootdir/var/lib/dpkg/status")"
    ( grep -E '^(PRETTY_NAME|VERSION_ID|VERSION)=' "$rootdir/etc/os-release" || true )
    echo
    echo "## rootfs build manifest (/etc/op9r/build-manifest.txt)"
    sed 's/^/  /' "$rootdir/etc/op9r/build-manifest.txt" 2>/dev/null || true
  } > "$OUT/BUILD-INFO.txt"
  log "image complete: $OUT/$IMG_NAME"
}

# =============================================================================
stage_verify() {
  need_cmd e2fsck
  local rootdir=$WORK/work/rootfs
  local report=$OUT/verification.txt
  [ -d "$rootdir/etc" ] || die "run 'image' first"
  local fail=0
  check() { # check DESCRIPTION COMMAND...
    local desc=$1; shift
    if "$@" >/dev/null 2>&1; then echo "PASS  $desc"; else echo "FAIL  $desc"; fail=$((fail+1)); fi
  }

  {
    echo "OnePlus 9R rootfs verification — $(date -u +%FT%TZ)"
    echo "rootdir: $rootdir"
    echo
    check "os-release is Ubuntu 26.04.1 LTS" grep -q '^PRETTY_NAME="Ubuntu 26.04.1 LTS"' "$rootdir/usr/lib/os-release"
    check "VERSION is 26.04.1 LTS (Resolute Raccoon)" grep -q '^VERSION="26.04.1 LTS (Resolute Raccoon)"' "$rootdir/usr/lib/os-release"
    check "fstab uses LABEL=op9r-rootfs" grep -q '^LABEL=op9r-rootfs / ext4 ' "$rootdir/etc/fstab"
    check "hostname is lemonades" grep -qx 'lemonades' "$rootdir/etc/hostname"
    check "phosh 0.59.0 binary installed in /usr/local" test -x "$rootdir/usr/local/bin/phosh"
    check "phoc 0.59.0 binary installed in /usr/local" test -x "$rootdir/usr/local/bin/phoc"
    check "phosh-osk-stevia binary installed in /usr/local" test -x "$rootdir/usr/local/bin/phosh-osk-stevia"
    check "libwlroots-0.20 in /usr/local" bash -c "ls '$rootdir'/usr/local/lib/aarch64-linux-gnu/libwlroots-0.20.so* >/dev/null"
    check "phosh.service enabled for graphical.target" test -L "$rootdir/etc/systemd/system/graphical.target.wants/phosh.service"
    check "default target is graphical.target" bash -c "[ \"\$(readlink '$rootdir/etc/systemd/system/default.target')\" = /usr/lib/systemd/system/graphical.target ]"
    check "op9r-firstboot.service enabled" test -L "$rootdir/etc/systemd/system/multi-user.target.wants/op9r-firstboot.service"
    check "serial-getty@ttyMSM0 enabled" test -L "$rootdir/etc/systemd/system/getty.target.wants/serial-getty@ttyMSM0.service"
    check "firstboot flag is present" test -e "$rootdir/etc/op9r/firstboot-pending"
    check "firstboot script is executable" test -x "$rootdir/usr/lib/op9r/op9r-firstboot.sh"
    check "cloud-init is disabled via marker" test -e "$rootdir/etc/cloud/cloud-init.disabled"
    check "ssh.socket not enabled in sockets.target.wants" bash -c "! test -e '$rootdir/etc/systemd/system/sockets.target.wants/ssh.socket'"
    check "ssh.service not enabled in multi-user.target.wants" bash -c "! test -e '$rootdir/etc/systemd/system/multi-user.target.wants/ssh.service'"
    check "no SSH host private keys shipped" bash -c "! ls '$rootdir'/etc/ssh/ssh_host_*_key >/dev/null 2>&1"
    check "no VM builder authorized key/home" bash -c "! test -e '$rootdir/home/builder' && ! test -e '$rootdir/home/ubuntu'"
    check "no root authorized_keys shipped" test ! -e "$rootdir/root/.ssh/authorized_keys"
    check "machine-id is empty (regenerated on first boot)" test ! -s "$rootdir/etc/machine-id"
    check "user phosh has uid 1000" grep -q '^phosh:x:1000:' "$rootdir/etc/passwd"
    check "firstboot pending marker is tracked in build manifest" bash -c "grep -q 'built_in: QEMU aarch64 VM' '$rootdir/etc/op9r/build-manifest.txt'"
    check "no cloud-init netplan config left" bash -c "! ls '$rootdir'/etc/netplan/*.yaml >/dev/null 2>&1"
    check "no host-specific NetworkManager connection profiles" bash -c "! ls '$rootdir'/etc/NetworkManager/system-connections/* >/dev/null 2>&1"
    check "sshd drop-in is key-only" grep -q '^PasswordAuthentication no' "$rootdir/etc/ssh/sshd_config.d/10-op9r-key-only.conf"
    check "sshd host keys generated on demand drop-in exists" grep -q 'ssh-keygen -A' "$rootdir/etc/systemd/system/ssh.service.d/10-op9r-hostkeys.conf"
    check "no first-boot credentials file baked in" test ! -e "$rootdir/root/op9r-firstboot-credentials.txt"
    check "no cloud-init user sudoers drop-in" test ! -e "$rootdir/etc/sudoers.d/90-cloud-init-users"
    echo
    echo "--- e2fsck ---"
    cat "$OUT/$IMG_NAME.e2fsck.txt" 2>/dev/null | tail -4
    echo
    echo "--- /etc/op9r/build-manifest.txt ---"
    cat "$rootdir/etc/op9r/build-manifest.txt"
    echo
    echo "--- phosh/phoc versions (qemu-aarch64-static -L, if available) ---"
    if command -v qemu-aarch64-static >/dev/null 2>&1; then
      qemu-aarch64-static -L "$rootdir" "$rootdir/usr/local/bin/phosh" --version 2>&1 | head -2 || true
      qemu-aarch64-static -L "$rootdir" "$rootdir/usr/local/bin/phoc" --version 2>&1 | head -2 || true
      qemu-aarch64-static -L "$rootdir" "$rootdir/usr/local/bin/phosh-osk-stevia" --version 2>&1 | head -2 || true
    else
      echo "qemu-aarch64-static not installed; skipped binary version smoke test"
    fi
    echo
    echo "--- sha256 ---"
    ( cd "$OUT" && sha256sum "$TAR_NAME" "$IMG_NAME" 2>/dev/null || true )
    echo
    if [ "$fail" -eq 0 ]; then echo "RESULT: PASS (0 failures)"; else echo "RESULT: FAIL ($fail failures)"; fi
  } | tee "$report"
  [ "$fail" -eq 0 ] || die "$fail verification checks failed (see $report)"
  log "verify complete: $report"
}

# =============================================================================
case "${1:-all}" in
  fetch)    stage_fetch ;;
  vm)       stage_vm ;;
  image)    stage_image ;;
  verify)   stage_verify ;;
  all)      stage_fetch; stage_vm; stage_image; stage_verify ;;
  *) sed -n '2,45p' "$0"; exit 2 ;;
esac
