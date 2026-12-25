# Kernel patch and config audit — v152 sensor-devinfo (2026-12-25)

Scope: Linux 7.3.10 through the audited v152 sensor-devinfo series. Base
upstream commit `ea5adf2e9e93`; final WSL HEAD
`cd85cbf1a65b5580bdaeb169a199d30c491d4b8e` (48 patches).

## Findings fixed

1. **Config fragment lost the new sensor driver.** The tracked fragment
   `arch/arm64/configs/lemonades-bringup.config` did not contain
   `CONFIG_QCOM_ONEPLUS_SENSOR_DEVINFO=y` even though the build `.config`
   had it. A clean rebuild from defconfig + fragment would have disabled
   the sensor-devinfo driver. Added it, and verified that applying
   defconfig + fragment + olddefconfig gives a `.config` byte-identical to
   the v152 build config.
2. **Stale ineffective config symbol.** The fragment had
   `CONFIG_SND_SOC_QCOM_OFFLOAD_UTILS=y`, but this hidden tristate is not
   selected in this configuration and never appears in the resolved
   `.config`. Removed; all 158 fragment symbols now match the resolved
   config (0 mismatches).
3. **New files had CRLF after importing the 8 Pro patches.** The driver,
   binding and appended DTS block had DOS line endings. Normalized the
   files to LF; the appended DTS block had an extra indentation level and
   old template comments/long lines. Reformatted it with tabs, wrapped
   long parameter lines, fixed the psensor register block indentation,
   removed trailing whitespace, and converted the virtual-sensor block
   comment to kernel style. All numeric values are unchanged.
4. **Executable source modes.** Binding and driver files had mode 100755;
   changed to 100644.
5. **Commit series cleaned.** The v152 changes are now four ordered
   commits with wrapped commit messages and Signed-off-by:
   - `ff66ca08c` dt-bindings: soc: qcom: add OnePlus sensor-devinfo
   - `06b39a5b5` soc: qcom: add OnePlus sensor-devinfo driver
   - `d2b3a11c7` arm64: dts: qcom: lemonades: add sensor-devinfo node
   - `cd85cbf1a` arm64: configs: lemonades: enable sensor-devinfo and sync v152 config
   Tag `v152-sensor-devinfo` moved to the audited HEAD; additional tag
   `audit-2026-12-25-v152`.

## Validation

- `git diff --check v7.3.10` → clean (0 lines).
- `checkpatch.pl --strict` for each of the four new commits: **0 errors**
  (two MAINTAINERS-entry advisory warnings for the new binding and driver).
- Full series `v7.3.10..HEAD`: **0 errors**, 30 warnings and 34 checks —
  advisory style suggestions in previously validated driver code (long
  lines, alignment, legacy helper style); not functional defects. They
  were not mass-rewritten to avoid changing hardware-validated paths.
- `git format-patch v7.3.10..HEAD` produced 48 patches; applying them to
  a fresh detached worktree of v7.3.10 with `git am --keep-cr` succeeded
  and its tree hash equals the main tree
  (`fc85182ce5823bc7bac1405f18255ee472d0e42a`).
- Rebuilt `Image` and `sm8250-oneplus-lemonades.dtb` after cleanup:
  success. Clean config reproduction from defconfig + fragment matches the
  v152 build `.config` exactly.

The device continues to run the tested v152 boot (image SHA
`36e845fb977d81acd098af6afe617b64ec6ca0efafc226fe0cb17817f0a8f44a`);
these audit changes are formatting/config-comment only and were not
re-flashed.

Userspace sensor patches/helpers (iio-sensor-proxy, libssc, mouse-mode
autorotate, rotation app) are organized under `patches/userspace/`.


## Follow-up (14:30)

After the v152 audit, commit `a06b32262` only changes the config comment/release
suffix to the formal name **Lemonades Kernel** (`CONFIG_LOCALVERSION="-lemonades"`,
self-reported `7.3.10-lemonades`). No code or hardware parameters changed.
The audited v152 tag remains `cd85cbf1a`; the new tag is `v153-lemonades-name`.
