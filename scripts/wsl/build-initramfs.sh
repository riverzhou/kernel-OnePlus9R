#!/usr/bin/env bash
# Build the first-stage initramfs with a static C /init (no BusyBox).
#
# initramfs/init.c is compiled for aarch64 and becomes /init.  It mounts the
# pseudo filesystems, mounts the 9R ext4 root (/dev/sda14) on /sysroot and
# execs systemd.  Nothing here waits for USB or network.
#
# Firmware: by default use the full 9R set from artifacts/initramfs-firmware
# (ath11k/BT/GPU/ADSP/tfa98xx) when it exists, and always merge the tracked
# rootfs/overlay firmware (tfa98xx.cnt).  Override EXTRA_FIRMWARE if the
# artifact directory lives elsewhere.  Do not drop ADSP/WiFi/BT/GPU firmware
# without measured evidence from the device: built-in drivers request it
# before the real root filesystem is mounted.
set -euo pipefail
REPO="${REPO:-/mnt/d/GitHub/OnePlus9R}"
STAGE="${STAGE:-/home/river/op9r/initramfs-stage}"
OUT="${OUT:-/home/river/op9r/out/initramfs.cpio.gz}"
CC="${CC:-aarch64-linux-gnu-gcc}"
INIT_SRC="${INIT_SRC:-$REPO/initramfs/init.c}"
TRACKED_FIRMWARE="${TRACKED_FIRMWARE:-$REPO/rootfs/overlay/usr/lib/firmware}"
EXTRA_MODULES="${EXTRA_MODULES:-/home/river/op9r/out/extra-modules}"
if [ -z "${EXTRA_FIRMWARE:-}" ]; then
	if [ -d "$REPO/artifacts/initramfs-firmware" ]; then
		EXTRA_FIRMWARE="$REPO/artifacts/initramfs-firmware"
	else
		EXTRA_FIRMWARE=""
	fi
fi

command -v "$CC" >/dev/null
test -f "$INIT_SRC"
rm -rf "$STAGE"
mkdir -p "$STAGE/lib/firmware" "$STAGE/dev" "$STAGE/proc" "$STAGE/sys" \
	"$STAGE/run" "$STAGE/tmp" "$STAGE/sysroot"

"$CC" -static -Os -s -fno-asynchronous-unwind-tables -fno-unwind-tables \
	-ffunction-sections -fdata-sections -Wl,--gc-sections \
	-Wl,--build-id=none -Wall -Wextra -Werror \
	-o "$STAGE/init" "$INIT_SRC"
file "$STAGE/init" | grep -q 'ARM aarch64.*statically linked'
if readelf -l "$STAGE/init" | grep -q 'INTERP'; then
	echo "ERROR: $STAGE/init is not static" >&2
	exit 1
fi

if [ -n "$EXTRA_MODULES" ] && [ -d "$EXTRA_MODULES" ]; then
	mkdir -p "$STAGE/lib/modules/extra"
	cp -a "$EXTRA_MODULES"/. "$STAGE/lib/modules/extra/"
fi
if [ -n "$EXTRA_FIRMWARE" ] && [ -d "$EXTRA_FIRMWARE" ]; then
	cp -a "$EXTRA_FIRMWARE"/. "$STAGE/lib/firmware/"
fi
if [ -n "$TRACKED_FIRMWARE" ] && [ -d "$TRACKED_FIRMWARE" ]; then
	cp -a "$TRACKED_FIRMWARE"/. "$STAGE/lib/firmware/"
fi

mkdir -p "$(dirname "$OUT")"
(
	cd "$STAGE"
	find . -print0 | cpio --null -o --format=newc --owner=0:0 2>/dev/null \
		| gzip -9n > "$OUT"
)
ls -lh "$OUT"
sha256sum "$OUT"
printf 'init: %s bytes (static aarch64 ELF, no BusyBox)\n' \
	"$(stat -c '%s' "$STAGE/init")"
echo "initramfs entries:"
gzip -dc "$OUT" | cpio -it 2>/dev/null | head -n 40
