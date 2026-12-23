#!/usr/bin/env bash
# Build only the OnePlus 9R DTB for fast syntax/label checks.
set -euo pipefail
TREE="${TREE:-/home/river/op9r/linux}"
OUT="${OUT:-build-dtb}"
make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" defconfig
make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" \
	-j"$(nproc)" qcom/sm8250-oneplus-lemonades.dtb
ls -l "$TREE/$OUT/arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dtb"
sha256sum "$TREE/$OUT/arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dtb"
