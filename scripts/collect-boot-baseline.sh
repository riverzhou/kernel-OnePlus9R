#!/usr/bin/env bash
# Read-only boot/resource baseline collector for the 9R (GNOME 51, v147+).
#
# Run on the DEVICE (e.g. over SSH as root) before/after a boot or initramfs
# change.  It only reads system state; it never writes to hardware or blocks.
# Usage: bash collect-boot-baseline.sh [output-dir]
# The output may contain private data (logs, hostnames, network names); keep it
# in ignored artifacts/ and never commit it.
set -u

OUT="${1:-/tmp/op9r-boot-baseline-$(date +%Y%m%d-%H%M%S)}"
mkdir -p "$OUT"

collect() {
	local name="$1"
	shift
	"$@" > "$OUT/$name.txt" 2> "$OUT/$name.err" || true
}

collect uname uname -a
collect cmdline cat /proc/cmdline
collect os-release cat /etc/os-release
collect boot-id cat /proc/sys/kernel/random/boot_id
collect uptime cat /proc/uptime
collect analyze-time systemd-analyze time
collect analyze-blame systemd-analyze blame
collect analyze-critical systemd-analyze critical-chain graphical.target
collect failed systemctl --failed --no-legend --no-pager
collect running systemctl list-units --type=service --state=running --no-legend --no-pager
collect enabled systemctl list-unit-files --state=enabled --no-legend --no-pager
collect timers systemctl list-timers --all --no-pager
collect memory free -m
collect top ps -eo pid,ppid,rss,stat,comm,args --sort=-rss
collect journal-err journalctl -b -p err --no-pager
collect journal-warn journalctl -b -p warning --no-pager

{
	echo "collected: $(date -Iseconds)"
	echo "boot_id: $(cat /proc/sys/kernel/random/boot_id 2>/dev/null || echo '?')"
	echo "not committed; contains local logs"
} > "$OUT/README.txt"

echo "boot/resource baseline saved to $OUT"
echo "--- systemd-analyze time ---"
cat "$OUT/analyze-time.txt" 2>/dev/null || true
echo "--- failed units ---"
cat "$OUT/failed.txt" 2>/dev/null || true
