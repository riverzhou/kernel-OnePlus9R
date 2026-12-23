# OnePlus 9R kernel patch series (Linux 7.3.10)

All patches apply on a clean upstream `v7.3.10` (`ea5adf2e9e93`) clone.
The authoritative working tree is WSL `/home/river/op9r/linux`, branch
`op9r-7.3.10`, with these commits:

| Commit | Subject |
| --- | --- |
| `bd2eb6d90` | `arm64: dts: qcom: add minimal OnePlus 9R build for Linux 7.3.10` |
| `4f76d7114` | `arm64: dts: qcom: lemonades: add USB2 serial and reserve GPIO banks` |
| `5b00df775` | `arm64: dts: qcom: lemonades: add MSM display, S3908 touch and USB3 host` |
| `7d04ceb16` | `arm64: dts: qcom: lemonades: add safe charging, QCA6390 WiFi and Bluetooth` |
| `d86f072ff` | `arm64: dts: qcom: lemonades: enable PM8150 power key` |
| `acdf040e1` | `power: supply: mp2650: apply official 605 PD input and fast-charge limits` |
| `3a6b6fe91` | `usb: typec: qcom-pmic-typec: write TYPEC_MODE_CFG and hold CCOUT on set_cc` |
| `03481605e` | `usb: typec: qcom-pmic-typec: fix Hard Reset frame type, SIG_TX completion, and RX restart` |

Files:

- `op9r-7.3.10-bringup-full.patch` — all eight commits from upstream v7.3.10.
- `op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch` — commits after
  `4f76d7114` only (display, touch, USB3, charging/PD policy, WiFi/BT, power key,
  TCPM protocol fixes).

## Provenance and audit notes

- **Display / DSI / DPU / optional GPU regulators** — adapted from
  `minhtritt1996/lemonades-linux` patches 0002 (panel-samsung-amb655x),
  0003 (synaptics_s3908), 0004 (DSI skip link clk), 0005 (GPU optional regs)
  and 0013 (DPU LMS).  Board supplies, reset/IRQ, pinctrl, panel rails and
  backlight values are from the exact LE2100 ColorOS 14.0.0.605(CN01) DTB.
  No full upstream community DTS/config was applied.
- **Touch** — S3908 on i2c13@0x4b, IRQ GPIO39 level-low, reset GPIO38
  active-low, vdd 3.008 V (PM8150 L13), vcc 1.8 V (PM8150L L1); official 605
  OTA values.  Mainline QUPv3 wrapper 1 had to be enabled for i2c13 to probe.
- **USB3 host** — QMP combo PHY, PM8150B Type-C TCPM and VBUS regulator.
  Sink PDO set comes from official 605 `qcom,default-sink-caps`
  (5V/3A, 9V/3A, 12V/2.25A); source role is 5V/3A for the attached NIC.
  No DisplayPort alt-mode.  This is mainline QMP/DWC3 and needs no vendor
  protocol driver for 5V host mode.
  **Charging** — `drivers/power/supply/mps_mp2650_charger.c` is the
  minhtritt patch 0015 driver (GPL-2.0-only), with local defaults
  95% start / 100% end and DWC3 role-switch gating so CHG_EN can only be
  enabled when `usb_role_switch_get_role()==USB_ROLE_DEVICE`.
  v37 adds an `mp2650_apply_power_policy_locked()` policy using official
  LE2100 605 `kona-mtp.dtsi` values: with `USB_ROLE_DEVICE`, an active PD
  contract and BQ27541 temperature 16..45 C, set REG00/REG0F input limit to
  `min(3A, tcpm CURRENT_MAX)` and REG02 fast-charge current to 3A. Otherwise
  restore the probe-time boot defaults (observed 1.5 A input / 0.3 A charge).
  Float voltage (REG04) is not written; no calibration is written.
  BQ27541 is mainline `bq27xxx` on i2c16@0x55 (read-only).
- **Power key** — enable mainline `&pon_pwrkey` (`qcom,pm8941-pwrkey`) and
  build `CONFIG_POWER_RESET_QCOM_PON=y` + `CONFIG_INPUT_PM8941_PWRKEY=y`.
  `pm8150.dtsi` leaves the child disabled and without its `qcom,pm8998-pon`
  parent built in the child is not populated. The resulting input is
  `pm8941_pwrkey` (KEY_POWER, event0). GSettings for user phosh:
  `org.gnome.settings-daemon.plugins.power power-button-action='nothing'`,
  `sleep-inactive-ac-type='nothing'`, `sleep-inactive-battery-type='nothing'`.
  A short press woke DPMS blank (`backlight bl_power` 4 → 0) with no suspend.
- **USB-C PD protocol / E-Marker-active cable compatibility** — two
  `qcom-pmic-typec` fixes cherry-picked from the Y700 tree (author Jiekai He,
  source commits `a65bd019a8bd5394ff2c39a6d846bb4da9157e1b` and
  `87a48caa333d555e49a8eb2896e0356a75f533ac`; our v7.3.10 files were
  identical). `set_cc` now writes `TYPEC_MODE_CFG`, holds CCOUT during
  PR_SWAP and uses `EXIT_SNK_BASED_ON_CC`; the PD PHY sends the correct Hard
  Reset frame type, completes TX in the SIG_TX IRQ rather than only logging
  `isr: tx_sig`, and restarts RX when re-enabled. With a Y700-working
  E-Marker C2C cable: 9V/3A, REG00/02/0F=0x3C, BQ Charging +186..288mA for
  30s, tx_sig count 0. (Sink still has no `port0-cable` sysfs; cable identity
  discovery is a source/DFP action and is not required for this fixed PDO.)
- **QCA6390 Wi-Fi** — mainline `pwrseq-qcom-wcn`, `ath11k`, `ath11k_pci`,
  MHI, QRTR and PCIe0.  PMU/PCIe supplies and the rail voltage constraints
  come from the official 605 CNSS and regulator nodes: S6 950 mV,
  S8c 1.352 V, newly exposed S5a 1.904–2.04 V, plus existing S4a 1.8 V.
  Firmware (`ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin`) is packed into
  the initramfs because the built-in PCIe driver probes before switch_root.
- **QCA6390 Bluetooth** — mainline `hci_qca`/bluez 5.85 on UART6,
  QCA6390 BT_EN GPIO21, SWCTRL GPIO124, internal PMU LDO supplies.
  The stock NVM exposes placeholder address `00:00:00:00:5A:AD`; K40S
  documents the same issue and uses `local-bd-address`.  Our value is
  a locally administered value derived from this device's Wi-Fi MAC
  (literal bytes in the DTS; not K40S's address).  K40S's hci_qca log-level-only change is not needed.
- **Firmware / initramfs** — plain `.bin`/`.tlv` files are required because
  the active kernel has `CONFIG_FW_LOADER_COMPRESS` unset.  The initramfs
  source directory is `artifacts/initramfs-firmware` and
  `scripts/wsl/build-initramfs.sh` gained `EXTRA_FIRMWARE=...`.

## Verified (v38, 2026-12-24)

- boot v38 SHA `cbf771c140af6fba117d559ea41bb1576df8bc44c5f402dd25127d0d1989147b`
  (Image `38c01173bdb68374518a28dde14d5c4bebbdfa5f1b5e93a4aeaaf14b6d0c9ccf`,
  DTB `2984305ef30c443134fa1d15a11bfe35ef9c1be892d9f62269dfd9b2158230a6`)
  boots Ubuntu; MSM DRM panel + S3908 touch + apt official Phosh 0.54 auto GUI.
- WiFi `wlp1s0` ath11k hw2.0 scans and connects; Bluetooth hci0 `UP RUNNING`
  at the locally administered DT address and scans devices.
- BQ27541 capacity/voltage/temp visible.  MP2650 CHG_EN is inhibited in USB
  host/NIC mode and enabled in sink; 5V charger test reached Full with CV
  current taper and EOC, then Not charging.
- v37 read boot defaults REG00/REG0F=0x1E (1.5 A) and REG02=0x06 (0.3 A).
  With 9 V/3 A PD and BQ 30.4 C the policy set REG00/REG0F/REG02=0x3C (3 A),
  dmesg logged `PD policy: input=3000mA charge=3000mA`, tcpm stayed 9 V/3 A,
  and BQ reported Charging at 90-91% with +60..127 mA.  At this high SOC the
  battery current is CV-tail small; a lower-SOC high-current (3 A) test was
  not measured.  Float voltage was not changed.
- `pm8941_pwrkey` input exists in v37 and a physical short press woke the
  DPMS-blanked screen (backlight bl_power 4 → 0); sleep/suspend targets stayed
  inactive with power-button-action=nothing and inactive-battery-type=nothing.
- v38 adds the two Y700 qcom-pmic-typec fixes and was tested with the
  Y700-working chip cable: 9V/3A, `usb_type=[PD_PPS]`, REG00/02/0F=0x3C,
  MP2650 Charging, BQ 91% +191→288mA over 30s, 33.5–33.6°C, zero `isr: tx_sig`
  messages (v37 had repeatedly logged `isr: tx_sig`).
- USB-PD **9V/3A (27W) fixed PDO** verified on 2026-12-24 with a Y700-proven
  USB-PD charger (tcpm 9,000,000 uV / 3,000,000 uA, MP2650 Charging, stable).
  Its `usb_type=[PD_PPS]` is TCPM capability classification from the source PPS
  APDO; our sink-pdos has only Fixed PDOs and no PPS request was made.
  **12V/2.25A** is not separately verified. OnePlus factory charger is
  proprietary/non-PD and only gave 5V.
- Not enabled: GPU acceleration (Pixman only), audio, camera, modem, vendor
  proprietary charging/PPS.
