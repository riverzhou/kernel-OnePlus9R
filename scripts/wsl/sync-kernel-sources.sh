#!/usr/bin/env bash
# Sync canonical text files from this repo into the disposable WSL kernel tree.
# Run with: wsl.exe -d Ubuntu-26.04 -u root -- bash /mnt/d/GitHub/OnePlus9R/scripts/wsl/sync-kernel-sources.sh
set -euo pipefail

REPO="${REPO:-/mnt/d/GitHub/OnePlus9R}"
TREE="${TREE:-/home/river/op9r/linux}"
DTS_DIR="$TREE/arch/arm64/boot/dts/qcom"

install -m 0644 "$REPO/kernel/dts/sm8250-oneplus-lemonades.dts" \
	"$DTS_DIR/sm8250-oneplus-lemonades.dts"

python3 - "$DTS_DIR/Makefile" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
line = "dtb-$(CONFIG_ARCH_QCOM)\t+= sm8250-oneplus-lemonades.dtb\n"
if line not in s:
    anchor = "dtb-$(CONFIG_ARCH_QCOM)\t+= sm8250-mtp.dtb\n"
    if anchor not in s:
        raise SystemExit("sm8250-mtp anchor missing from DTS Makefile")
    s = s.replace(anchor, anchor + line, 1)
    open(p, "w").write(s)
print("DTS Makefile registration: OK")
PY

if [ -f "$REPO/kernel/configs/lemonades-bringup.config" ]; then
	mkdir -p "$TREE/arch/arm64/configs"
	install -m 0644 "$REPO/kernel/configs/lemonades-bringup.config" \
		"$TREE/arch/arm64/configs/lemonades-bringup.config"
fi

echo "Synced canonical kernel text files into $TREE"
