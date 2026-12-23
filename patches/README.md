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

Files:

- `op9r-7.3.10-bringup-full.patch` — all four commits from upstream v7.3.10.
- `op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch` — commits after
  `4f76d7114` only (display, touch, USB3, charging, WiFi/BT).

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
- **Charging** — `drivers/power/supply/mps_mp2650_charger.c` is the
  minhtritt patch 0015 driver (GPL-2.0-only), with two local changes: defaults
  95% start / 100% end, and DWC3 role-switch gating so CHG_EN can only be
  enabled when `usb_role_switch_get_role()==USB_ROLE_DEVICE`.
  `usb_1_dwc3` is linked through role-switch.  No MP2650 charge
  voltage/current register is written; vendor watchdog is cleared and CHG_EN
  is the only gate.  BQ27541 is mainline `bq27xxx` on i2c16@0x55; capacity is
  read-only.  Official 605 values for the battery gauge and CNSS are used;
  no vendor fuel-gauge calibration is written.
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

## Verified (v35, 2026-12-24)

- boot v35 SHA `32fd69d6d451d4fe6bc03e853bbcac8435d670c281a5fbebc5fc793723202985`
  boots Ubuntu; MSM DRM panel + S3908 touch + apt official Phosh 0.54 auto GUI.
- WiFi `wlp1s0` ath11k hw2.0 scans and connects; Bluetooth hci0 `UP RUNNING`
  at the locally administered DT address and scans devices.
- BQ27541 capacity/voltage/temp visible.  MP2650 CHG_EN is inhibited in USB
  host/NIC mode and enabled in sink; 5V charger test reached Full with CV
  current taper and EOC, then Not charging.
- USB-PD **9V/3A (27W) fixed PDO** verified on 2026-12-24 with a Y700-proven
  USB-PD charger (tcpm 9,000,000 uV / 3,000,000 uA, MP2650 Charging, stable).
  Its `usb_type=[PD_PPS]` is TCPM capability classification from the source PPS
  APDO; our sink-pdos has only Fixed PDOs and no PPS request was made.
  **12V/2.25A** is not separately verified. OnePlus factory charger is
  proprietary/non-PD and only gave 5V.
- Not enabled: GPU acceleration (Pixman only), audio, camera, modem, vendor
  proprietary charging/PPS.
