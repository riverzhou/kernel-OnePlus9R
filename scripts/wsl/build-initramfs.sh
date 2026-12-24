#!/usr/bin/env bash
# Build the first-stage diagnostic initramfs.
# Uses a prebuilt static ARM64 BusyBox from the local K40S work area; override
# with BUSYBOX=... if that cached binary is not wanted.
set -euo pipefail
REPO="${REPO:-/mnt/d/GitHub/OnePlus9R}"
STAGE="${STAGE:-/home/river/op9r/initramfs-stage}"
OUT="${OUT:-/home/river/op9r/out/initramfs.cpio.gz}"
BUSYBOX="${BUSYBOX:-/home/river/k40s/rootfs-work/disk-initramfs-stage/bin/busybox}"
EXTRA_MODULES="${EXTRA_MODULES:-/home/river/op9r/out/extra-modules}"
# Keep the initramfs reproducible: the built-in TFA98xx codec probes before
# switch_root and needs the stock 9R tfa98xx.cnt container from this directory.
EXTRA_FIRMWARE="${EXTRA_FIRMWARE:-$REPO/rootfs/overlay/usr/lib/firmware}"
INIT_SCRIPT="${INIT_SCRIPT:-$REPO/initramfs/bringup-init}"

test -x "$BUSYBOX"
file "$BUSYBOX" | grep -q 'ARM aarch64.*statically linked'
rm -rf "$STAGE"
mkdir -p "$STAGE/bin" "$STAGE/dev" "$STAGE/proc" "$STAGE/sys" "$STAGE/run" "$STAGE/tmp" "$STAGE/newroot"
install -m 0755 "$BUSYBOX" "$STAGE/bin/busybox"
ln -s busybox "$STAGE/bin/sh"
install -m 0755 "$INIT_SCRIPT" "$STAGE/init"
if [ -d "$EXTRA_MODULES" ]; then
	mkdir -p "$STAGE/lib/modules/extra"
	cp -a "$EXTRA_MODULES"/. "$STAGE/lib/modules/extra/"
fi
if [ -n "$EXTRA_FIRMWARE" ] && [ -d "$EXTRA_FIRMWARE" ]; then
	mkdir -p "$STAGE/lib/firmware"
	cp -a "$EXTRA_FIRMWARE"/. "$STAGE/lib/firmware/"
fi

mkdir -p "$(dirname "$OUT")"
(
	cd "$STAGE"
	find . -print0 | cpio --null -o --format=newc --owner=0:0 2>/dev/null \
		| gzip -9n > "$OUT"
)
ls -lh "$OUT"
sha256sum "$OUT"
echo "initramfs entries:"
gzip -dc "$OUT" | cpio -it 2>/dev/null | head -n 40
