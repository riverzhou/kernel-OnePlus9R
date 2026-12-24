# 605 Hardware-Parameter Remediation Report (OnePlus 9R LE2100)

Date: 2026-12-24. Status: **implemented and device-tested through v49 and on
boot partition `/dev/sde11`.** Baseline audit: `docs/param-audit-605.md`
(the earlier verdict "not all identical" is historical; this report supersedes
its current-state statements). Official reference revisions:
devicetree `9f7e39681a3a0d2696624321aa458cb088f00b5c`; kernel
`98d452cade9cddef5472fe96e878eebd5a3f61f7`; resolved 605 source from project
20828 and exact OTA `merged-15-17.dtb`.

## Staging and resulting images

| Stage | WSL commit | boot image SHA-256 | Image / DTB SHA-256 | Verified result |
| --- | --- | --- | --- | --- |
| Stage 1 (v44) | `de181606e` | `d9490d89…` (full below) | `13b55067…` / `03bbe796…` | WiFi connected, BT UP RUNNING, Siren touch input, MP2650 Charging + PD policy 3000mA, Phoc Vulkan, boot 4.432s |
| Stage 2 (v45) | `e11b44d4d` | `11824474e8332d7df31efc1e1b6de116c5eb7e96f3c2dc6c1ba606c713335622` | `2a41924f…` / `03bbe796…` | `panel on: computed vrefresh=120 Hz`, backlight `max_brightness=2047`, normal screenshot, no GPU fault |
| Stage 3 (v46) | `037134e1c` | `e8b2e96883712b863040f8f57eb7395f929c1eefd951de164e30ef0ad4079960` | `460c1c89…` / `689a6cbd…` | L2C 1280mV, L11C 3104mV, L14A 1800mV, L18 912mV; 120Hz, WiFi/BT/Charging still OK, warn 5 |

Full Stage-1 boot SHA-256:
`d9490d8939b68fb5da8cf111a6ad91e0a37a9370b81ff5310bcd3cc98096414a`.
All stages used the same v40 initramfs (`2aea248f…`) with GPU/WiFi/BT plain
firmware and cmdline with `irqchip.gicv3_nolpi=1`. No other partition was
written; bootloader/build data/calibration partitions were untouched. Rollback
images retained in `artifacts/bringup-v41` through `bringup-v46`.

## Applied items (R1–R14)

| # | Item | Change actually made | Verification |
| --- | --- | --- | --- |
| R1 | Panel supplies/order | Added PM8150A **L2C vout** regulator (1200000–1304000), `vout-supply`; driver now sets voltage and enables individually in stock order **vddio 1.8V → vout 1.28V → vdd 3.104–3.304V** (`regulator_bulk_enable` is async so not used) | `regulator_summary`: L14A 1800mV, L2C 1280mV, L11C 3104mV; display/120Hz screenshot normal; no enable errors |
| R2 | 120Hz timing + mode-select bug | Added `ctx->connector = connector` in `amb655x_get_modes()` and a NULL-`crtc` guard; 120Hz mode now `vfront=4, vsync_start=2404, vsync_end=2408, vtotal=2416, clock=342105kHz` (60Hz unchanged) | dmesg `panel on: computed vrefresh=120 Hz`; display works with Vulkan Phoc; 60↔120 explicit switching not separately exercised |
| R3 | USB3 QMP L18 + PHY supply names | L18 min/max constrained to **912000/912000**; `vdda-phy=L18`, `vdda-pll=L9` (was swapped) | `regulator_summary` L18 = **912mV** (before and after); PCIe WiFi/BT unaffected; USB3 host device not re-attached this session |
| R4 | MP2650 contract clamp | `policy_inhibit`; only raise when `CURRENT_MAX` known and ≥500mA; remove invented 500mA floor and 3A fallback; CHG_EN inhibited for unknown/<500mA; policy runs before `evaluate` | Boot with PD charger: `PD policy: input=3000mA charge=3000mA`, status Charging; negative contract branch code-reviewed, not hardware-generated |
| R5 | PCIe `vddpe-3v3` L11 | Deleted `vddpe-3v3-supply = <&vreg_l11c_3p0>`; comment now cites 605 only L9/L5/CX; absent supply uses mainline dummy | WiFi `wlp1s0` connected after boot; expected regulator-core warn `supply vddpe-3v3 not found, using dummy regulator` is now one of remaining WARNs |
| R6 | Backlight normal range | `max_brightness` 1023 → **2047**, default 360 kept | `/sys/class/backlight/ae94000.dsi.0/max_brightness = 2047` |
| R7 | PD source PDO / op-sink | Source PDO 3000 → **1500 mA** plus `PDO_FIXED_SUSPEND`; `op-sink-microwatt` 18W → **15W** (smallest official 5V/3A PDO); sink PDO set unchanged | PD charger still gives 3000mA input policy and charging; source-role PDO analyzer/host >1.5A path not measured |
| R8 | BT_EN pin | drive16/pull-up → **drive2/pull-down** (official only BT state); WLAN_EN kept output-low pre-enable deliberately, comment updated | `hci0 UP RUNNING`, normal BD address `02:03:7F:12:6C:6C` |
| R9 | UART6 pinctrl | Added official `uart6_ctsrx` (gpio16/19 drive2 no-bias), `uart6_rts` (17 drive2 pull-down), `uart6_tx` (18 drive2 pull-up); override `pinctrl-0` | BT hci0 up/running with same UART; no console errors |
| R10 | Regulator parent links | **HOLD in v44–v46; APPLIED in v51 by community consensus.** 605 has no `vin-supply` links; four candidate mainline links (v44 L2C added the `vdd-l2-l3` group) are not 605 evidence. v51 adds the four links after user acceptance; BOB min becomes official init 3312000 µV | static DTB readback v51; not flashed; see `docs/r10-parent-supply-research.md` |
| R11 | I2C5 speed | `clock-frequency = <400000>`; i2c16 left default 100k per 605 | MP2650 init/PD policy works, no geni/i2c errors |
| R12 | Touch reset pinctrl | Added `output-low` to active and suspend states; comment corrected | Synaptics TCM Oncell Touchscreen `input1` registered |
| R13 | 120Hz on-command tail | Trailing `MIPI_DCS_WRITE_CONTROL_DISPLAY 0x20` + 110ms moved into **`cur_vrefresh != 120` (60Hz)** branch; removed unconditional 110ms in enable | 120Hz screen comes up normally via Vulkan Phoc screenshot; no `f0 5a 5a`/initialise failure |
| R14 | Stale comments | PCIe, panel/USB comments, BT/WLAN/uart/touch sections updated where behavior changed; header/other stale sentences (see audit) still need a doc-only pass | documentation-only; no hardware effect |

## Additional bugs found and fixed with R2/R3

1. **`panel-samsung-amb655x.c` never assigned `ctx->connector`**; `amb655x_get_current_mode()` always returned `-ENODEV`, so even when userspace selected the 120Hz DRM mode, `amb655x_on()` sent `0x60 0x00` (60Hz). Fixed by assigning the connector in `get_modes()` and checking `connector->state->crtc`; v45/v46 confirm `computed vrefresh=120`.
2. **USB3 QMP `vdda-phy`/`vdda-pll` were swapped** relative to mainline SM8250 boards. Fixed together with L18 912mV. This was electrically inert before because both rails were always enabled and no per-rail voltage was set.

## What remains unchanged deliberately (not "fixed")

- L11C raw regulator range stays official 2.9–3.304V / init 3.0V; the **panel consumer** now dynamically requests 3.104V. S4 fixed 1.8V and narrowed WLAN S5/S6/S8 minimums remain conservative.
- Panel off-command omits DCS 0x10 (required to keep re-init working), existing 50ms settle and on-retry delay, reset 10/1/10ms, DSC payload 0x9E and other command bytes stay. WLAN_EN pre-enable output-low stays (mainline pwrseq drives it high).
- MP2650 PD ICL/FCC 3000mA, 16–45°C window, 50mA step, 95/100 thresholds, watchdog-off, role gate, non-PD probe-default restore (1.5A/0.3A) remain. No float-voltage/calibration writes. Load/mode (init_load_uA) values were not added.
- R10 was left un-applied in v44–v46; **v51 applies the four community-consensus parent links** after the user accepted community consensus for parameters absent from 605, together with the official 605 BOB initial-voltage minimum (3312000 µV). It is still unverified on the phone; the caveat that it is community-inferred, not 605 official, remains in `docs/r10-parent-supply-research.md`.
- Not-yet-implemented official features: camera, audio, modem, wireless/vendor charging pumps, HBM/AOD/FOD; see `docs/status.md`.

## Device verification summary (v46, 2026-12-24 04:13–04:15)

- `panel on: computed vrefresh=120 Hz`; `grim` screenshot 1080x2400 normal (Chinese lock screen); Phoc `WLR_RENDERER=vulkan` on Turnip Adreno 650; GPU fault/hangcheck 0.
- `regulator_summary`: `vreg_l2c_1p28 1280mV (1200–1304)`, `vreg_l11c_3p0 3104mV (2904–3304)`, `vreg_l14a_1p8 1800mV`, `vreg_l18a_0p92 912mV (912–912)`.
- WiFi `wlp1s0` UP and connected; BT `hci0 UP RUNNING`; touch Synaptics TCM input1; MP2650 `Charging` and `PD policy: input=3000mA charge=3000mA temp=330 (0.1C)`.
- Remaining `dmesg -l err,warn` in v46 = **5 lines**:
  1. `[Firmware Bug]: Kernel image misaligned at boot` (ABL load alignment; not a 605 parameter)
  2. `qcom-pcie … supply vddpe-3v3 not found, using dummy regulator` (expected consequence of R5; mainline optional supply request)
  3. `ufshcd-qcom … Disabling inline encryption support` (no mainline ICE/optional)
  4. `clk: Not disabling unused clocks` (cmdline `clk_ignore_unused` deliberately kept)
  5. `PM: genpd: Not disabling unused power domains` (cmdline `pd_ignore_unused` deliberately kept)
- v45 additionally showed one transient `[drm:dpu_crtc_get_vblank_counter] *ERROR* no encoder found for crtc 0` at boot; it did not occur in v45 later or v46; record it, do not suppress.
- Boot after the display-clock fix and service cleanup: v42 5.35s → v43 4.98s → v44 **4.432s** (kernel 1.475 + userspace 2.956); v45/v46 around 5s (varies with services started); `graphical.target` reaches ~3s userspace. Earlier v41 was 8.511s due to display clock retry/cleanup.

## Reproduce / verify

- Source changes: WSL `/home/river/op9r/linux` commits `de181606e` (stage 1), `e11b44d4d` (stage 2), `037134e1c` (stage 3), plus v42/v43 display/FUSE commits.
- Images: `artifacts/bringup-v46/boot-v46-param-stage3.img` (and v44/v45 rollback dirs). Patches exported as 18-commit full / 16-commit partial after this report.
- Test commands (run on device): `dmesg | grep -E 'panel on|vrefresh|EARLY-RESET'`; `grep -E 'vreg_l2c|vreg_l11c|vreg_l14a|vreg_l18a' /sys/kernel/debug/regulator/regulator_summary`; `dmesg -l err,warn`; `dmesg | grep 'PD policy'`; `ip -br link show wlp1s0`; `hciconfig hci0`; `grim` screenshot as user phosh.
- Rollback: the previous working boot image remains under `artifacts/bringup-v45`; revert last stage on any thermal/flicker/initialization failure and stop. All changes are volatile regulator/pinctrl/panel runtime settings; no persistent panel/PMIC calibration writes.

## Residual next steps

1. R10: v51 added the four community-consensus parent links (see docs/r10-parent-supply-research.md); a 9R schematic/PMIC parent-map confirmation is still desirable but no longer blocks the source-level candidate.
2. Resolve PCIe dummy-supply WARN cleanly in `pcie-qcom.c` (skip optional `vddpe-3v3` when DT omits it) without inventing a rail; decide whether to drop `clk_ignore_unused/pd_ignore_unused` after consumer audit; consider UFS ICE log demotion from Y700 audit; ABL kernel alignment needs boot-image layout work.
3. Audio/camera/DP/4K60/suspend/A2DP: use `docs/y700-guidance.md` plus 9R's own 605 DTS; don't copy Y700 values.


## Final closure v47–v49 (2026-12-24 08:00)

The five warnings left in v46 are now resolved without suppressing real faults:

- **Firmware image misaligned**: v47 adds `scripts/wrap_image.py` (Y700/K40S proven),
  0x180000 AArch64 prefix so real `_text` is 0xa0200000 (2 MiB aligned; verified
  `/proc/iomem`). Warning disappears; this is a true load-address fix.
- **PCIe vddpe dummy**: v48 `81d461d10` uses normal bulk for vdda and optional
  `devm_regulator_get_optional` for vddpe-3v3; `qcom_pcie_supply_count()` passes
  only present consumers to bulk enable/disable (no `regulator_enable(NULL)`).
  `dmesg` dummy warning is gone and WiFi stays connected. The first attempt
  `45fe7f037` was reverted by `d20fb0096` after it caused WiFi loss; v46 was
  restored with `fastboot flash boot`; do not repeat that NULL consumer pattern.
- **UFS ICE warn**: v47 per-file Y700 `b8f9d98c2` hunk demotes the normal absent-ICE
  message to info; `ufshcd vdd-hba`, PSCI DENIED and bq27 data-memory logs likewise
  demoted (no electrical change).
- **clk / genpd ignore**: v48b removes `clk_ignore_unused pd_ignore_unused` from
  cmdline and boots normally; both notices disappear. Y700 safe P0 config
  (RTC_DRV_PM8XXX, UCLAMP_TASK/GROUP, HIDRAW/UHID/INPUT_UINPUT, BT_LE/RFCOMM/
  RFCCOMM_TTY/BNEP/HIDP) applied in v47.

Final v49: `dmesg -l err,warn` = **0**; system+user failed = 0; GPU fault = 0;
boot (2 consecutive boots) MAC stable; factory WiFi MAC via DT `local-mac-address`
(section v49 in docs/status.md). `R10` stays HOLD. The minimum recommended
recheck is `dmesg -l err,warn` after each boot; a rare transient DPU no-encoder
message seen on some boots is a separate observation (see status).

## Round 2 closure — v50 (2026-12-24 08:20, source/built, not flashed)

> **v53 postscript (2026-12-24):** v50 was never flashed standalone; its work is now in v53 (flashed). One item here,
> `linux,sysdev_is_parent`, was removed in v53 because mainline DMA/IOMMU topology made it a regression
> (SMMU faults, DWC3 suspend -EAGAIN); see `docs/power-suspend-y700-align.md`. Other v50 settings remain.

The second pass completed the exact-605 PHY tuning that the first report left
as "vendor PHY tuning not replicated": USB2 HS PHY `param-override-seq` (9
typed properties, lossless mapping), DWC3 HIRD=0x10 + `tx-fifo-resize` /
`snps,has-lpm-erratum` / `linux,sysdev_is_parent`, the 14 USB3-DP QMP PHY
register differences (now 144/144 writes), the single PCIe Gen3x1 PHY
register `0x574=0x3f` (96/96 table writes plus 3 generic writes) and
`ramoops devinfo-size`. R14 is now fully closed (stale DTS comments fixed).
No regulator voltage/current/mode or panel rail was changed. R10 remains
HOLD. Build v50 is WSL commit `6f9e05cb5`; boot image
`artifacts/bringup-v50/boot-v50.img`, SHA-256
`fbe73558817a17a39c05aa74dfa80b996156d562b23eb3dcc7b42be42a8f931e`. The phone
still runs v49; v50 has not been flashed or booted. Full details:
[param-audit-round2-605.md](param-audit-round2-605.md).

## v51 update (2026-12-24 08:57): R10 applied from community consensus

User accepted community consensus for parameters absent from 605. WSL commit
`525c71a93` adds `vdd-l2-l10-supply=<&vreg_bob>` (PM8150),
`vdd-l1-l8-supply=<&vreg_s4a_1p8>`, `vdd-l2-l3-supply=<&vreg_s8c>` and
`vdd-l7-l11-supply=<&vreg_bob>` (PM8150L). The official 605
`qcom,init-voltage=3312000` for BOB is enforced through the mainline min
constraint (`vreg_bob` 3008000 → 3312000 µV) because mainline has no
init-voltage binding; this gives the 3072/3104 mV children headroom. Build v51:
DTB SHA-256 `a9a3c9a4…1d9ae`, boot SHA-256
`87edb92b041f5ef95b68773cf1d18ac320c16b656bb8d9bad3a66980a3f88e78`, Image
unchanged from v50. Not flashed/device-tested; v49 remains running. Evidence and
limits: [r10-parent-supply-research.md](r10-parent-supply-research.md).
