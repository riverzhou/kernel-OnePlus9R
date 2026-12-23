#!/usr/bin/env bash
# Build the first-stage OnePlus 9R kernel Image + DTB in WSL ext4.
# Host-only; does not invoke adb/fastboot.
set -euo pipefail
TREE="${TREE:-/home/river/op9r/linux}"
OUT="${OUT:-/home/river/op9r/build-bringup-clean}"
REPO="${REPO:-/mnt/d/GitHub/OnePlus9R}"

mkdir -p "$OUT"
make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" defconfig
"$TREE/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" \
	"$TREE/arch/arm64/configs/lemonades-bringup.config"
make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" olddefconfig

# Record the exact resolved config into local artifacts, not the big tracked tree.
mkdir -p "$REPO/artifacts/build-bringup"
cp "$OUT/.config" "$REPO/artifacts/build-bringup/lemonades-bringup.resolved.config"

make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" \
	LOCALVERSION= \
	DTC_FLAGS=-@ -j"$(nproc)" Image qcom/sm8250-oneplus-lemonades.dtb

ls -l "$OUT/arch/arm64/boot/Image" \
      "$OUT/arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dtb"
sha256sum "$OUT/arch/arm64/boot/Image" \
          "$OUT/arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dtb" \
	| tee "$REPO/artifacts/build-bringup/images.sha256"
strings "$OUT/vmlinux" | grep -m1 '^Linux version ' || true
