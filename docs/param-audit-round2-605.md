# Round 2 exact-605 hardware-parameter audit (v50)

Date: 2026-12-24. Baseline: v49 (`58637f296`). This is a follow-up to
[param-audit-605.md](param-audit-605.md) and
[param-remediation-605.md](param-remediation-605.md): it looks for values that
the first pass deliberately postponed as "driver-model differences" or "PHY
tuning gaps", and for anything left in the current enabled hardware paths.

**v51 follow-up (2026-12-24 08:57):** the R10 item below is now closed at
source level. After the user accepted community consensus for values absent
from 605, v51 (`525c71a93`) added the four parent links
(`vdd-l2-l10`, `vdd-l1-l8`, `vdd-l2-l3`, `vdd-l7-l11`) and set `vreg_bob`
min to the official init value 3312000 µV. They are community-inferred, not
605 official; see [r10-parent-supply-research.md](r10-parent-supply-research.md).
v51 has not been flashed.


## Sources

- **Exact OTA 605 DTB** — `artifacts/stock-14.0.0.605/dtb/merged-15-17.dts`
  (base[15] + overlay[17], from the `LE2100_14.0.0.605(CN01)` full OTA).
  The relevant stock nodes are `hsphy@88e3000` (`qcom,param-override-seq` and
  `-host`), `ssusb@a600000/dwc3@a600000`, `ssphy@88e8000`
  (`qcom,qmp-phy-init-seq`) and `qcom,pcie@1c00000`
  (`qcom,phy-sequence`).
- **Exact-605 OnePlusOSS source** — kernel
  `98d452cade9cddef5472fe96e878eebd5a3f61f7`, devicetree
  `9f7e39681a3a0d2696624321aa458cb088f00b5c` (project 20828).
- **Mainline Linux 7.3.10** — WSL `/home/river/op9r/linux` branch
  `op9r-7.3.10`; new commit `6f9e05cb5`.

## Verdict

The previously enabled USB2/USB3/PCIe PHY paths still had **14 USB3 QMP PHY
register differences**, **one PCIe Gen3x1 PHY register difference**, the
**USB2 HS PHY tuning overrides missing**, and three DWC3 quirk/parameter
properties missing. All of these are now aligned to the exact-605 values in
v50. No voltage, current, regulator mode, panel rail, clock rate or PD/charge
policy value was changed by this round.

All 144 writes in the 605 `qmp-phy-init-seq` (the entire sequence, offsets
0x1010..0x1f38) now match the SM8250 USB3-DP PHY table after normalising lane
offsets. The PCIe sequence has 99 writes; 96 are table writes and after
adding `0x574 = 0x3f` all 96 match, while the other three (`0x800`, `0x840`,
`0x844`) are the mainline generic `qphy_clrbits`/`qphy_setbits` reset, power
down and start writes (values 0x00, 0x03, 0x03 respectively). Those three are
equivalent, not omissions.

## 1. USB2 HS PHY — exact-605 `qcom,param-override-seq`

The 605 stock `hsphy@88e3000` has both:
`qcom,param-override-seq = <0x66 0x6c 0x2d 0x70 0x1c 0x74 0x00 0x78>` and the
same `-host` sequence. Vendor `phy-msm-snps-hs.c` writes `value @ offset`.
Mainline `phy-qcom-snps-femto-v2.c` instead exposes the same 7nm PHY fields via
typed `qcom,*` properties (`sc7280_snps_7nm_phy` map, applicable to the
sm8250 `qcom,usb-snps-hs-7nm-phy` compatible). Decoding the 4 bytes with that
mainline map gives a one-to-one, lossless translation:

| 605 byte @ offset | register fields in the 605 byte | DTS property | value | re-encoded field |
| --- | --- | --- | --- | --- |
| `0x66 @ 0x6c` | bits[2:0]=6, bits[7:5]=3; bits[4:3]=0 | `qcom,hs-disconnect-bp`; `qcom,squelch-detector-bp` | **1743**; **0** | 6; 3 → `0x66` |
| `0x2d @ 0x70` | bits[3:0]=13, bit5=1, bits[7:6]=0 | `qcom,hs-amplitude-bp`; `qcom,pre-emphasis-duration-bp`; `qcom,pre-emphasis-amplitude-bp` | **2220**; **10000**; **40000** | 13; 1; 0 → `0x2d` |
| `0x1c @ 0x74` | bits[1:0]=0, bits[3:2]=3, bits[5:4]=1 | `qcom,hs-rise-fall-time-bp`; `qcom,hs-crossover-voltage-microvolt`; `qcom,hs-output-impedance-micro-ohms` | **5430**; **0**; **2600000** | 0; 3; 1 → `0x1c` |
| `0x00 @ 0x78` | bits[3:0]=0 | `qcom,ls-fs-output-impedance-bp` | **1310** | 0 → `0x00` |

All reserved/unmapped bits in those bytes are zero, so the reconstructed
values are exactly the 605 bytes. The same properties apply in host and
device roles (the stock `-host` sequence is identical). They are in
`kernel/dts/sm8250-oneplus-lemonades.dts` under `&usb_1_hsphy`, and compiled
DTB readback gave `0x6cf`, `0x8ac`, `0x2710`, `0x9c40`, `0x1536`, `0x27ac40`,
`0x51e`, etc.

This is a PHY signal-quality tuning change, not a voltage/current change; no
regulator property was touched. Rollback is the old DTB/kernel (v49).

## 2. DWC3 `dwc3@a600000` — remaining mainline-equivalent properties

| 605 stock property | mainline before v50 | v50 |
| --- | --- | --- |
| `snps,hird-threshold = [10]` (0x10) | mainline default 12 (`drivers/usb/dwc3/core.c`) | `snps,hird-threshold = /bits/ 8 <0x10>` |
| `tx-fifo-resize;` | absent | added |
| `snps,has-lpm-erratum;` | absent | added |
| `linux,sysdev_is_parent;` | absent | added |
| `snps,usb3-u1u2-disable;` | not a mainline property | equivalent U1/U2-entry quirks already inherited from `sm8250.dtsi` |
| `snps,disable-clk-gating;` | no mainline DT binding | **not** copied; mainline has its own DWC3 clock-gating workarounds |
| `maximum-speed = "super-speed-plus"` | not set | mainline derives the maximum speed from DWC3 hardware parameters; not hard-coded |
| `dr_mode = "drd"` | not set | mainline defaults to OTG with `usb-role-switch` |

No numerical forced-mode/speed setting was invented. The three added
booleans are exactly the 605 vendor choices for a DWC3 IP that mainline
supports; they affect gadget/LPM and sysdev wakeup behaviour.

**v53 correction (2026-12-24, real-device evidence):** the table above is the
v50 proposal; **`linux,sysdev_is_parent;` was removed in v53 (`c1606a869`)**.
The mainline `usb_1_dwc3` child has `iommus = <&apps_smmu 0x0 0x0>` while its
qcom wrapper parent has no iommu mapping, so making DWC3 use the parent as DMA
device caused ARM SMMU context faults at every g_serial connect/resume and made
`systemctl suspend` fail with DWC3 `-EAGAIN`. With the property removed, v53
boots with no SMMU fault and suspends successfully (see
`docs/power-suspend-y700-align.md`). Other DWC3 properties (HIRD, tx-fifo-resize,
has-lpm-erratum) are retained; this is a mainline-vs-vendor DT topology fix, not
a numeric deviation.

## 3. USB3-DP QMP PHY — `qcom,qmp-phy-init-seq` differences

The 605 `ssphy@88e8000` sequence has 144 `(offset, value, delay)` entries
(all offsets < 0x2000; this is the USB3 part, no separate DP table in that
property). Mainline's `sm8250_usb3_tx_tbl`, `sm8250_usb3_rx_tbl`,
`sm8150_usb3_serdes_tbl`, `sm8250_usb3_pcs_tbl`, `sm8250_usb3_pcs_usb_tbl`
encode the same registers, with lane-specific macros adding 0x400 per lane.
Before v50, 140 writes matched and these 14 bytes disagreed:

| offset (lane 1 / lane 2) | register | mainline old | **605 / v50** |
| --- | --- | --- | --- |
| `0x1288` / `0x1688` | `TX_LANE_MODE_2` | missing | **0x00** |
| `0x1408` / `0x1808` | `RX_UCDR_FO_GAIN` | missing | **0x09** |
| `0x1414` / `0x1814` | `RX_UCDR_SO_GAIN` | 0x06 | **0x05** |
| `0x144c` / `0x184c` | `RX_UCDR_SB2_THRESH1` | 0x04 | **0x08** |
| `0x1454` / `0x1854` | `RX_UCDR_SB2_GAIN1` | 0x05 | **0x00** |
| `0x1458` / `0x1858` | `RX_UCDR_SB2_GAIN2` | 0x05 | **0x04** |
| `0x1578` / `0x1978` | `RX_RX_MODE_00_HIGH2` | 0x7f / 0x7f | **0x7f / 0x3f** |
| `0x1580` / `0x1980` | `RX_RX_MODE_00_HIGH4` | 0x97 / 0x97 | **0x97 / 0xa6** |

They are in `drivers/phy/qualcomm/phy-qcom-qmp-combo.c` (sm8250 tables; this
tree builds only lemonades). A replay of the table with the mainline lane
masks now equals the 605 sequence at every offset: **144/144**.

## 4. PCIe Gen3x1 QMP PHY — `qcom,phy-sequence` differences

The 605 `qcom,pcie@1c00000` `qcom,phy-sequence` is a 99-write sequence.
Mainline's SM8250 gen3x1 RC tables already matched 96 of them except:

| offset | register | mainline old | **605 / v50** |
| --- | --- | --- | --- |
| `0x574` | `RX_RX_MODE_00_HIGH` | missing | **0x3f** |

The remaining three stock writes are only apparent differences: they are the
generic `qphy_clrbits(SW_RESET)` at `0x800`, `qphy_setbits(POWER_DOWN_CONTROL,
SW_PWRDN|REFCLK_DRV_DSBL)` at `0x840` (0x03) and
`qphy_setbits(START_CONTROL, SERDES_START|PCS_START)` at `0x844` (0x03)
performed by `phy-qcom-qmp-pcie.c` rather than in a table. After adding the
one missing entry, the 96 table writes are **96/96** exact.

## 5. Smaller information/cleanup fixes

- `ramoops` now has the 605 `devinfo-size = <0x1000>` (the only stock ramoops
  property we omitted; RAM/debug metadata, no electrical effect).
- The DTS header, charger comment, GPU comment and MP2650 comment were brought
  up to date (this closes the remainder of R14 from the first report).
  In particular they now state that MP2650 v37+ writes only REG00/0F/02
  (PD ICL/FCC) and never float voltage/calibration, and that the GPU is enabled.

## 6. Checked and intentionally not changed

1. **R10 regulator parent links** — HOLD in v50; **applied in v51 by community
   consensus** (user accepted community consensus for values absent from 605).
   The 605 source has no `vin-supply` for L2A/L1C/L2C/L11C; the four candidate
   links (L2C added v44; its `vdd-l2-l3-supply` group was missed) were evaluated
   in docs/r10-parent-supply-research.md. They are community-inferred, not 605
   official values; v51 also sets the official 605 BOB init value 3312000 µV as
   the mainline min constraint. Not yet device-tested.
2. **Vendor-only USB/UFS PHY properties with no mainline parser**:
   `qcom,vbus-valid-override`, `qcom,vdd-max-load-uA`, UFS
   `vcc-voltage-level`/`*-max-microamp`/`qcom,vccq-parent-supply`/
   `qcom,vddp-ref-clk-*`, `snps,disable-clk-gating`. They are not written by
   the mainline drivers; rails stay at their audited mainline state. No new
   driver code was invented for them in this round.
3. **DSI PHY vendor strength/regulator tables** — mainline `dsi_phy_7nm.c`
   already writes its own equivalent lane config (0x0a/0x8a) and strength
   (`0x55` GLBL_LPTX) defaults; `qcom,platform-*` properties are vendor-driver
   input, not a mainline binding. Display and 120 Hz remain verified from
   v46/v49; not changed.
4. **MP2650 `mps_otg_en` GPIO (PM8150 GPIO3)** — vendor OTG path; mainline host
   mode continues to use PM8150B `vbus` (the path tested with the USB NIC in
   earlier versions), so the vendor GPIO was not added.
5. **`linux,cma`** — stock has 32 MiB; mainline has `CONFIG_DMA_CMA=y` with
   `CONFIG_CMA_SIZE_MBYTES=32`, so no explicit node is needed.
6. **Still not enabled**: suspend/s2idle, audio, camera, modem, NFC, sensors,
   haptics, vendor charge pumps/PPS/Warp, DisplayPort alt-mode. See v49 status.

## 7. K40S/Y700 re-review (what is new and what we do NOT reuse)

Re-read the current K40S tree (`92eedfb`, unchanged) and the Y700 tree
(`6a62285`, 2026-12-24 r4 rollback; WSL tree reset to `0bfcc8236`).

- **Y700 r4 was withdrawn after screen garble.** It removed `lab`/`ibb`
  supplies from the NT36523 panel and disabled `pm8150l/labibb` to hide an
  s2idle `ibb: Enabled check timed out`. The display became garbled; rolling
  back to r3 restored it. Lesson for 9R: panel bias/power rails are required
  for a correct picture and must not be "fixed" by deleting/disabling them;
  a dmesg warning disappearing is not proof of a valid display. **Not adopted.**
  (The untracked Y700 `0064` patch that keeps the rails enabled across
  unprepare is also an unverified experiment and was not copied.)
- Y700 userland `GSK_RENDERER=vulkan`/`VK_DRIVER_FILES=freedreno_icd.json` is a
  sensible later GTK4 userspace optimisation, but is not a hardware parameter
  and was not applied to the 9R rootfs in this round (requires its own 9R
  screen/app check).
- Everything previously adopted from Y700/K40S in v40–v49 is unchanged:
  early display reset/orphan-clock/fresh-fbdev, DWC3/PD/TCPM protocol fixes,
  the UFS ICE optional/optional-vddpe safe handling, aligned Image, P0 config
  (`RTC_DRV_PM8XXX`, UCLAMP, UHID, input-uinput, BT profiles), and the
  no-log-suppression rule. No new K40S commits appeared.
- Both reference projects confirm the same discipline: a value is only
  adopted after the board's own stock evidence, in one small revertible step.
  v50 adds no new voltage/current/power-rail experiments; Y700 r4 is a
  concrete example of why.

## 8. Build and verification state

- WSL tree commit: **`6f9e05cb5`** (`fix: align remaining exact-605 USB2/3 and
  PCIe PHY tuning`).
- Built with GCC 13.3 (aarch64-linux-gnu-gcc), `Image`, DTB and all
  built-in modules, 2026-12-24 08:19 Asia/Shanghai; `BUILD_RC=0`.
- `/home/river/op9r/build-bringup-clean/arch/arm64/boot/Image`
  SHA-256 `bac86ae29ea5706a4700c0967626930a61a871dbd92ca018126a88570ae48b2e`.
- DTB SHA-256 `3fcf0cb64a3864a664885b1a32376bb98b1aac2e8ff05fff47ec6acf9b4e7bd4`.
- The final gzip-wrapped Image is
  `b3004125cdef23e8252b601f129cba937985181f6d3557a4e8a1bcf2fb657bf8`.
- Boot image (v50, same stock v2 layout, cmdline and v40 initramfs as v49):
  `artifacts/bringup-v50/boot-v50.img`, 21,291,008 bytes, SHA-256
  `fbe73558817a17a39c05aa74dfa80b996156d562b23eb3dcc7b42be42a8f931e`.
  Cmdline is unchanged from v49 (no `clk_ignore_unused`/`pd_ignore_unused`):
  `console=ttyMSM0,115200n8 console=tty0 earlycon=msm_geni_serial,0xa90000 loglevel=7 log_buf_len=8M fbcon=font:TER16x32 swiotlb=2048 logo.nologo irqchip.gicv3_nolpi=1`.
- Boot image pack was checked at pack time: same sections (kernel 18,117,388 B,
  ramdisk 2,995,824 B from
  `initramfs-ubuntu-wifi-gpu-v40.cpio.gz` SHA-256 `2aea248f…8a63`, DTB
  166,591 B), offsets kernel 0x8000/ramdisk 0x1000000/tags 0x100/dtb 0x1f00000.
- **Device state at the end of this round: v49 remains the last flashed/tested
  boot. v50 has not been written or booted on the phone.** The phone was not
  reachable on the LAN (no SSH/ADB/fastboot device) and no per-write
  authorization for v50 was given in this turn. When the phone is reconnected
  and the user authorizes the boot write, the expected checks are:
  `uname -a` / `/proc/version` shows the new build; `dmesg -l err,warn` = 0;
  USB2 and USB3 enumerate (external NIC host test), WiFi stays connected,
  and the existing v49 display/charge checks are unchanged. Rollback is the
  already-verified v49 image (`artifacts/bringup-v49/boot-v49-mac.img`,
  SHA-256 `443f10022ffb95e40dbb97469b370504ec617584c327be2baa7bb73c204d227a`).

## Reproduce the static checks

The comparison used Python readers for the stock DTS text and the mainline
QMP init-table macros (dump in the ignored `artifacts/audit-round2/`:
`compare_qmp.py`, `compare_pcie_phy.py`, `qmp-diff*.txt`,
`pcie-phy-diff*.txt`). They resolve each `QSERDES_V4_*`/`QPHY_V4_*` macro to
its offset, emulate `qmp_configure_lane()` with the lane masks, and compare
the resulting `offset -> value` map with the three-tuple stock property.
Before/after: USB3 140 writes / 14 diffs -> 144 writes / **0 diffs**; PCIe
96 table writes plus 3 generic init writes / 1 real diff -> **0 real diffs**.
