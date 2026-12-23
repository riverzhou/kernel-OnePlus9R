#!/usr/bin/env bash
# Read-only Android-side evidence collection for OnePlus 9R bring-up.
#
# This script NEVER runs adb root, reboots, flashes, writes files on the phone,
# or touches a partition. Output stays in ignored artifacts/.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADB="${ADB:-adb}"
SER="${ANDROID_SERIAL:-}"
if [ -z "$SER" ]; then
  SER="$("$ADB" devices | awk 'NR>1 && $2=="device" {print $1; exit}')"
fi
if [ -z "$SER" ]; then
  echo "No authorized adb device found" >&2
  exit 1
fi

OUT="$ROOT/artifacts/device-evidence-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"

run() {
  local name="$1"; shift
  echo "== $SER ==" >> "$OUT/commands.log"
  printf '%s\n' "$*" >> "$OUT/commands.log"
  # shellcheck disable=SC2086
  "$ADB" -s "$SER" "$@" > "$OUT/$name.txt" 2> "$OUT/$name.stderr" || true
}

run identity shell 'cat /proc/version; echo; uname -a; echo; getprop ro.product.model; getprop ro.product.name; getprop ro.build.display.id; getprop ro.build.fingerprint; getprop ro.boot.hw_version; getprop ro.boot.verifiedbootstate; getprop ro.boot.flash.locked; getprop ro.boot.vbmeta.device_state; getprop ro.boot.slot_suffix'
run props shell 'getprop | grep -Ei "ro\.build\.|ro\.product\.|ro\.boot\.|ro\.baseband|ro\.vendor\.build|ro\.soc\.|ro\.hardware|ro\.oplus\.|ro\.oem|unlock|slot|dtsi|project" | sort'
run partitions shell 'cat /proc/partitions; echo; ls -l /dev/block/by-name'
run dt-root shell 'ls -la /proc/device-tree; echo; ls -lZ /proc/device-tree/model /proc/device-tree/compatible /proc/device-tree/oplus,dtsi_no 2>&1'
run dt-attempt shell 'for f in model compatible oplus,dtsi_no qcom,board-id qcom,msm-id; do printf "%s: " "$f"; cat "/proc/device-tree/$f" 2>&1 | tr "\\0" " "; echo; done'
run cmdline shell 'cat /proc/cmdline 2>&1'
run usb shell 'ls -l /sys/bus/usb/devices 2>&1; echo; cat /sys/class/udc/*/state 2>&1'
run power shell 'for d in /sys/class/power_supply/*; do echo "[$d]"; cat "$d/type" "$d/name" "$d/uevent" 2>&1; done'
run firmware shell 'ls -l /vendor/firmware /vendor/firmware_mnt /vendor/firmware_mnt/image /vendor/lib/firmware 2>&1 | head -n 200'
run dtbo-sysfs shell 'ls -l /sys/firmware/devicetree/base/__symbols__ 2>&1 | head -n 10; ls -l /sys/firmware/fdt 2>&1'
run bootconfig shell 'cat /proc/bootconfig 2>&1 | head -n 120'
run helpers shell 'id; getenforce 2>&1; which su 2>&1; ls -l /system/bin/su 2>&1'
run current-slot shell 'cat /proc/cmdline 2>&1 | tr " " "\\n" | grep -Ei "slot|androidboot|bootconfig|dtbo|dtsi|project"; getprop ro.boot.slot_suffix'
run installed-updates shell 'getprop ro.build.version.security_patch; ls -la /data/ota_package 2>&1 | head -n 20'

{
  echo "Collected at: $(date -Iseconds)"
  echo "ADB serial: (withheld from published docs)"
  echo "No device-side writes were performed by this script."
} > "$OUT/README.txt"
echo "Evidence saved to $OUT"
