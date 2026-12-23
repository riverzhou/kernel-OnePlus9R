#!/usr/bin/env bash
# Diagnostic-only build: take the config of the community 7.3.5 kernel that
# reports successful lemonades bring-up, merge it with our ownership/PHY/USB
# fragment, and build it against our clean upstream 7.3.10 tree and our
# official-parameter minimal DTB.  None of their DTS/patches are applied.
set -euo pipefail
TREE="${TREE:-/home/river/op9r/linux}"
OUT="${OUT:-/home/river/op9r/build-mhtcfg}"
REPO="${REPO:-/mnt/d/GitHub/OnePlus9R}"
REF="${REF:-/mnt/d/GitHub/op9r-ref-lemonades-linux}"
mkdir -p "$OUT" "$REPO/artifacts/build-mhtcfg"
make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" defconfig
"$TREE/scripts/kconfig/merge_config.sh" -m -O "$OUT" "$OUT/.config" \
    "$REF/configs/linux/base.config" \
    "$REF/configs/linux/lemonades.config" \
    "$TREE/arch/arm64/configs/lemonades-bringup.config"
make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" olddefconfig
cp "$OUT/.config" "$REPO/artifacts/build-mhtcfg/lemonades-mhtcfg.resolved.config"
make -C "$TREE" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O="$OUT" \
    LOCALVERSION= DTC_FLAGS=-@ -j"$(nproc)" Image qcom/sm8250-oneplus-lemonades.dtb
gzip -9n -c "$OUT/arch/arm64/boot/Image" > "$OUT/arch/arm64/boot/Image.gz"
sha256sum "$OUT/arch/arm64/boot/Image" "$OUT/arch/arm64/boot/Image.gz" \
    "$OUT/arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dtb" \
    | tee "$REPO/artifacts/build-mhtcfg/images.sha256"
