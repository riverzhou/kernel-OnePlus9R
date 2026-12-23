#!/bin/bash
# Runs inside the throw-away ARM64 builder VM as root.
# Sequentially runs the source build, the runtime package install and the
# rootfs finalize step, leaving host-visible result files in /mnt/host/logs.
set -u
SHARE=${OP9R_SHARE:-/mnt/host}
mkdir -p "$SHARE/logs"
bash "$SHARE/scripts/guest-build-phosh.sh"
rc=$?
echo "build_rc=$rc $(date -u +%FT%TZ)" > "$SHARE/logs/guest-build.done"
if [ "$rc" -ne 0 ]; then
  echo "guest build failed (rc=$rc); not running runtime/finalize" >&2
  exit "$rc"
fi
bash "$SHARE/scripts/guest-install-runtime.sh"
rc=$?
echo "runtime_rc=$rc $(date -u +%FT%TZ)" > "$SHARE/logs/guest-runtime.done"
if [ "$rc" -ne 0 ]; then
  echo "guest runtime install failed (rc=$rc); not running finalize" >&2
  exit "$rc"
fi
bash "$SHARE/scripts/guest-finalize-rootfs.sh"
rc=$?
echo "finalize_rc=$rc $(date -u +%FT%TZ)" > "$SHARE/logs/guest-finalize.done"
exit "$rc"
