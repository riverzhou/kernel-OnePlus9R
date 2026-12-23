# Final OnePlus 9R device delta (2026-12-24, v35)

The original `scripts/build-phosh-rootfs.sh` / `scripts/phosh/*` describe the
earlier **source-built Phosh 0.59.0** rootfs.  That stack was replaced on the
live LE2100 ext4.  The overlay in this directory has been corrected (old
`etc/systemd/system/phosh.service` removed; Pixman drop-in and helpers added),
but the historical builder itself still builds 0.59 source packages.  Use the
steps below, or treat this file as the authoritative delta from that image,
until a builder rewrite is done.

All operations below were performed as root on the live Ubuntu 26.04.1 rootfs.
No bootloader, modem, calibration or super partition is touched.

## 1. Replace the source-built GUI with Ubuntu archive packages

```sh
export DEBIAN_FRONTEND=noninteractive
apt-get install -y --no-install-recommends \
  phosh=0.54.0-1 phoc=0.54.0-1 phosh-osk-stevia=0.53.0-1 \
  phosh-mobile-settings=0.53.0-2

# Stop the old 0.59 session, remove its custom /etc unit and re-enable the apt unit.
systemctl stop phosh.service
rm -f /etc/systemd/system/phosh.service
rm -f /etc/systemd/system/graphical.target.wants/phosh.service
systemctl daemon-reload
systemctl enable phosh.service

# Remove the self-built /usr/local stack except our two helper scripts.
mkdir -p /tmp/op9r-keep
cp -a /usr/local/bin/start-gui /usr/local/bin/stop-gui /tmp/op9r-keep/
find /usr/local -mindepth 1 -delete
mkdir -p /usr/local/bin
cp -a /tmp/op9r-keep/. /usr/local/bin/
rm -rf /tmp/op9r-keep
ldconfig
```

The generated `/etc/systemd/system/phosh.service` override must be absent so
systemd uses `/usr/lib/systemd/system/phosh.service` (`ExecStart=/usr/bin/phosh-session`).
Keep `/etc/systemd/system/phosh.service.d/10-op9r-pixman.conf` with
`[Service] Environment=WLR_RENDERER=pixman` (copied by the overlay).

## 2. Desktop-minimal and GUI applications

```sh
apt-get install -y mutter-common grim gnome-console nautilus gnome-text-editor
apt-get install -y ubuntu-desktop-minimal
```

`mutter-common` was needed for the `org.gnome.mutter.keybindings` schema.
`gnome-console` (kgx) is the terminal required by `Terminal=true` apps such as
htop/vim/info.  `nautilus` and `gnome-text-editor` are basic GUI apps.

`ubuntu-desktop-minimal` installs GDM.  It must not share tty7 with Phosh:

```sh
systemctl disable gdm3.service      # removes /etc/systemd/system/display-manager.service
systemctl set-default graphical.target
```

With the apt `phosh.service` enabled in `graphical.target.wants`, a reboot
starts Phosh automatically.  `start-gui` and `stop-gui` remain available for
manual switching.  `getty@tty1.service` is inactive while Phosh runs.

## 3. Wi-Fi / Bluetooth firmware and initramfs

```sh
apt-get install -y linux-firmware-qualcomm-wireless
cd /lib/firmware
for f in ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin \
         qca/htbtfw20.tlv qca/htnv20.bin \
         qca/rampatch_00230302.bin qca/nvm_00230302.bin; do
  [ -f "$f.zst" ] && zstd -q -d -f -o "$f" "$f.zst"
done
```

The active kernel has no `CONFIG_FW_LOADER_COMPRESS`; plain `.bin`/`.tlv` are
needed.  QCA6390 probes inside the initramfs (before `switch_root`), so copy
`amss.bin`, `m3.bin`, `board-2.bin`, `htbtfw20.tlv`, `htnv20.bin`,
`regulatory.db` and `regulatory.db.p7s` under `artifacts/initramfs-firmware`
mirroring `/lib/firmware`, then build the boot ramdisk with:

```sh
EXTRA_FIRMWARE=/mnt/d/GitHub/OnePlus9R/artifacts/initramfs-firmware \
INIT_SCRIPT=/mnt/d/GitHub/OnePlus9R/initramfs/boot-ubuntu-init \
OUT=/home/river/op9r/out/initramfs-ubuntu-wifi.cpio.gz \
bash /mnt/d/GitHub/OnePlus9R/scripts/wsl/build-initramfs.sh
```

The v35 `boot.img` was packed from the v35 kernel Image.gz + this initramfs +
the v35 DTB.  The device tree carries a locally administered `local-bd-address` derived from the
device Wi-Fi MAC (literal in DTS).  Without it the stock NVM placeholder `00:00:00:00:5A:AD`
leaves hci0 DOWN RAW and BlueZ shows no controller.

## 4. Network ownership, WiFi autoconnect and shutdown on the live device

### 4.1 NetworkManager owns all networking

- Verified on LE2100: `nmcli -f GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION device show`
  showed `enx...` as **ethernet / connected / `Wired connection 1`**, while
  `networkctl list` showed every interface `unmanaged`.  The USB Ethernet NIC is
  therefore NetworkManager-managed, not networkd-managed.
- The old rootfs contained a leftover RNDIS `usb0` networkd config and a
  NetworkManager `unmanaged-devices=interface-name:usb0` exception.  Both files
  have been removed from the live rootfs and from this overlay;
  `systemd-networkd.service` and its sockets were disabled/stopped and
  `systemctl is-enabled systemd-networkd` is now `disabled` (inactive).
  NetworkManager is the sole network manager for wired, WiFi and any future
  usb0 gadget.
- K40S/Y700 note: the owner clarified the earlier no-wired cold-boot GUI issue
  there came from their wired NIC being connected via systemd-networkd instead
  of NetworkManager.  It is **not** a ttyGS0 problem on this device.  Our
  `initramfs/boot-ubuntu-init` contains no RNDIS/ACM/ttyGS0 opens or waits; the
  cold-boot tests below passed without wiring.

### 4.2 Fixed WiFi MAC and autoconnect after a no-wired cold boot

- Observed: `wlp1s0`'s firmware-generated MAC changed between boots, while the
  NetworkManager WiFi profile had a PINNED MAC (`802-11-wireless.mac-address`,
  reflected in netplan as `match.macaddress`).  NM then logged:
  `Connection '...' is not available on device wlp1s0 because profile is not
  compatible with device (device MAC address does not match the profile)`.
  The interface existed and scanned, but NM rejected both autoconnect and GUI
  connection attempts.
- K40S added `local-mac-address` in `wifi@0`.  In current ath11k the QMI
  `pdev->mac_addr` is used when `ab->pdevs_macaddr_valid` is true; the DT
  address is only a fallback in `ath11k_mac_register()`.  Our live device has a
  valid firmware pdev MAC (and it changes), so the robust fix is in NM:
  ```sh
  nmcli connection modify <wifi-profile>       802-11-wireless.mac-address ""       802-11-wireless.cloned-mac-address <fixed-locally-administered-mac>
  ```
  This rewrote the NM-generated netplan: no `match.macaddress`; the WiFi
  section now has `macaddress: "<fixed-locally-administered-mac>"`.  After
  `nmcli connection up`, `wlp1s0` uses the fixed MAC and keeps its DHCP lease.
  (The real profile name/MAC are user-specific and not recorded here.)
- Cold-boot verification (v35, 2026-12-24):
  1. first with a temporary NetworkManager rule making `enx...` unmanaged and
     a 150 s auto-rollback service (removed after success);
  2. then with the USB Ethernet NIC **physically unplugged** and no temporary
     rule.  After `systemctl reboot`, the phone returned over WiFi SSH in **39.5 s**
     on a new boot id.  `graphical.target active`, `phosh.service active`,
     `gdm3 inactive`, `wlp1s0:wifi:connected`, default route via WiFi, fixed
     MAC retained.  No manual `nmcli connection up` was needed; NM's journal
     shows automatic 4-way handshake, DHCP and `Activation: successful`.
- If wired is absent at boot, WiFi now autoconnects without user interaction.
  If wired is present, NetworkManager manages both interfaces.
- Shutdown hang found/fixed with this test: `phoc` runs in
  `session-N.scope` because of `PAMName=login`; after it exits during
  shutdown, **`gnome-session-init-worker phosh`** remains in that session
  scope.  The scope waited its 90 s default timeout.  We reproduced it with
  `systemctl --no-block stop phosh.service` and found the waiting process in
  `/proc/<phoc>/cgroup` plus the user-manager logs.  On the successful reboot,
  the previous-boot journal shows:
  `session-1.scope: Stopping timed out. Killing.` → `Killing process ... (gnome-session-i) with signal SIGKILL`
  → `Reached target reboot.target - System Reboot.`
- Fix installed in `/etc/systemd/system.conf.d/90-op9r-shutdown-timeout.conf`
  (also in this overlay): `[Manager] DefaultTimeoutStopSec=15s`.  This gives
  normal services time to stop, then force-kills the leftover
  gnome-session-init-worker after 15 s.  The physical no-wired cold boot above
  completed automatically in 39.5 s (including reboot/boot) with no manual
  force.  There was no need to change the kernel or the Phosh packages for
  this.

## 5. Charging state

DTS nodes from v35: BQ27541 at i2c16@0x55, MP2650 CHG_EN gate at i2c5@0x5c with
`role-switch = <&usb_1_dwc3>`.  The driver defaults to 95% start / 100% end
(100 = no software capacity limit; hardware CC/CV/EOC/recharge) and only
enables CHG_EN in `USB_ROLE_DEVICE` (Type-C sink).  v37 adds an official-605 PD input/fast-charge policy writing REG00/0F and REG02;
it never writes float voltage (REG04) or calibration.  Standard USB-PD fixed sink PDOs are 5V/3A,
9V/3A, 12V/2.25A from the official 605 DTS.  **9V/3A (27W) fixed PDO was
verified on 2026-12-24 with a Y700-proven USB-PD charger** (tcpm 9,000,000 uV /
3,000,000 uA, MP2650 Charging, BQ +123 mA at 92% CV tail, 20 s stable).
`usb_type` showed [PD_PPS] only because the source also offered PPS APDOs;
our sink-pdos contains Fixed PDOs only and no PPS request was sent.  The
12V/2.25A fixed PDO has not been separately verified.


## 6. Charger / PD contrast note (2026-12-24 01:40)

A generic C-to-C charger never produced Type-C attach on LE2100:
no `port0-partner`, orientation unknown, tcpm voltage/current/online all 0,
MP2650 online=0 and BQ current negative (discharging), repeated after reseating.
This is not a stuck PD negotiation; the phone never saw CC/VBUS.  The same
phone connected to a PC USB-C port immediately showed a partner at 5V/3A
(partner reports `supports_usb_power_delivery=no`), MP2650 online/Charging and
BQ positive charge current.  Rebooting while attached to that PC charger
completed successfully in 38.5 s via WiFi SSH; the previous-boot log showed
`session-1.scope: Stopping timed out. Killing.` → SIGKILL gnome-session-init-worker
(the 15 s timeout) → `Reached target reboot.target`.  Thus the charging input
and normal charging did not block shutdown in this test.  At the time of that test fixed high-voltage PD was still untested; later on
2026-12-24 01:45 a Y700-proven USB-PD charger negotiated **9V/3A (27W)**
successfully.  The PC port and OnePlus factory charger were non-PD (5V only);
the generic C charger provided no CC/VBUS.


## 7. v37: PM8150 power key and sleep/wake policy

`&pon_pwrkey { status = "okay"; }` is enabled in the board DTS and
`CONFIG_POWER_RESET_QCOM_PON=y` + `CONFIG_INPUT_PM8941_PWRKEY=y` are built in.
(The `pm8150.dtsi` pwrkey child is disabled by default; in v36 only the child
was enabled while its qcom-pon parent was still a module and not loaded, so no
input device appeared.) v37 boot shows `input: pm8941_pwrkey as .../pon@800:
pwrkey/input/input0` and `/proc/bus/input/devices` lists `pm8941_pwrkey`,
event0, KEY_POWER. No PMIC voltage/sequencing register was changed.

User `phosh` GSettings (persisted in dconf across reboot):
`org.gnome.settings-daemon.plugins.power power-button-action='nothing'`,
`sleep-inactive-ac-type='nothing'`, `sleep-inactive-battery-type='nothing'`.
Tested with `org.gnome.ScreenSaver.SetActive(true)` -> backlight `bl_power=4`;
a short physical power-key press -> `bl_power=0`, brightness preserved,
`sleep.target`, `suspend.target`, `hibernate.target` all inactive,
`graphical.target` and `phosh.service` active.  SSH wake works with
`org.gnome.ScreenSaver.SetActive(false)` (the generic
`org.freedesktop.ScreenSaver.SimulateUserActivity` method returns NotSupported
in Phosh).

## 8. v37: MP2650 PD input-limit / fast-charge policy (Y700 comparison)

Y700's SMB5 driver has a policy writing USBIN ICL and adapter voltage after
PD; the 9R's external MP2650 driver only gated CHG_EN before v37. Official
LE2100 605 `kona-mtp.dtsi` values: input_current_charger_ma=2000,
pd_input_current_charger_ma=3000, temp_normal_fastchg_current_ma=1100,
pd_temp_normal_fastchg_current_ma=3000; normal range 16-45 C (160..450
decidegC); usb-icl-ua=3000000 and fcc-max-ua=3000000. MP2650 REG00/REG0F are
input limits [6:0] at 50 mA/step (3 A = 0x3C), REG02 is charge current at
50 mA/step (3 A = 0x3C). Live boot defaults were REG00/REG0F=0x1E (1.5 A),
REG02=0x06 (0.3 A), REG04=0x68 (float unchanged).

v37's five-second policy applies only when USB_ROLE_DEVICE, TCPM online, a PD
USB_TYPE contract, and BQ27541 temperature 16..45 C all hold: it writes
REG00/REG0F input limit to min(3 A, tcpm CURRENT_MAX) and REG02=3 A; otherwise
it restores the probe-time boot defaults. It never writes REG04/float voltage.
With the good Y700 PD head+cable at 9 V/3 A, 30.4 C: dmesg logged
`PD policy: input=3000mA charge=3000mA temp=304 (0.1C)`, raw I2C reads showed
REG00/REG02/REG0F=0x3C, BQ reported Charging 90-91%, +60..127 mA, 30.4-31.5 C.
That SOC is high (CV tail); a lower-SOC 3 A battery-current test is still
pending.  v37 final boot image SHA-256
`e26d536c3df86b387746a9395dc414b98189c7f573ee6f28dbae10184b0ba404`,
kernel commits d86f072ff + acdf040e1.


## 9. v38: Y700 qcom-pmic-typec protocol fixes and E-Marker cable compatibility

Y700's tree had two general qcom-pmic-typec fixes absent from v7.3.10 and
from the 9R tree (our files were identical to upstream): (1) write
TYPEC_MODE_CFG in set_cc, hold CCOUT during PR_SWAP, use
EXIT_SNK_BASED_ON_CC; (2) PD PHY Hard Reset must use frame type 0 (not cable
reset), SIG_TX IRQ must call tcpm_pd_transmit_complete(), and enabling PD RX
from off must reset/restart the PHY and ACK RX. They were cherry-picked from
Y700 commits a65bd019a/87a48caa3 as v38 commits 3a6b6fe91/03481605e
(original author Jiekai He).

Tested with the exact Y700-working E-Marker/active C2C cable + PD charger:
partner supports PD yes; tcpm 9V/3A, usb_type [PD_PPS], online 1;
MP2650 online/Charging/CHG_EN 1; BQ 91% +191→288 mA Charging 33.5–33.6 C
for 30 s; REG00/REG02/REG0F=0x3C; dmesg tx_sig count 0 (v37 repeatedly
printed isr: tx_sig). `/sys/class/typec/port0-cable` remains absent in sink
mode; sink-side cable identity discovery is not required for fixed 9V/3A.
v38 final boot SHA-256
`cbf771c140af6fba117d559ea41bb1576df8bc44c5f402dd25127d0d1989147b`,
Image `38c01173bdb68374518a28dde14d5c4bebbdfa5f1b5e93a4aeaaf14b6d0c9ccf`.


## 10. v39: Adreno 650 GPU and GLES2 Phoc (2026-12-24)

The GPU is an Adreno 650 rev .2 (chip id 0x06050002, 605 DTS
qcom,kgsl-3d0 -> qcom,chipid). v38 left the upstream disabled &gpu/&gmu
off; v39 enables both and sets &gpu_zap_shader firmware-name to
qcom/sm8250/a650_zap.mbn. GPU supplies are the upstream gpucc CX/GX GDSC
power domains (no extra PMIC rail), gpu_mem remains 0x8e21a000/0x2000, and
the 7 upstream OPPs match the 605 source.

Plain firmware in /lib/firmware (also copied to the initramfs):
qcom/a650_gmu.bin (41548 B, SHA-256 df79fa84...b01c), qcom/a650_sqe.fw
(31964 B, c863ceac...364b), qcom/sm8250/a650_zap.mbn. The zap MUST be the
9R board-signed 605 stock candidate (13964 B, SHA-256
2b0e2832c95b0fa911a121d79df5c907c231e40de27c1954a1ba74f9ec771637, from the
lemonades divyam-dotfiles reference; provenance not yet cross-extracted from
the super/vendor partition). The generic linux-firmware a650 zap
(0624d84e...) gives PAS -EINVAL and a GMU OOB timeout retry loop - do not use.

v39 dmesg: bound 3d00000.gpu, loaded qcom/a650_sqe.fw + a650_gmu.bin, GMU
firmware v2.1.8; /sys/kernel/debug/dri/0/gpu says gpu-initialized: 1,
revision 650 (06050002). EGL_PLATFORM=surfaceless eglinfo -B reports
freedreno FD650, GL 4.6 and GLES 3.2 (Mesa 26.2.4).

Phoc GLES2: removing Pixman and setting only WLR_RENDERER=gles2 caused an
atomic-commit failure then a GPU fault/hangcheck at ~7 s and lots of
GL_CONTEXT_LOST. Adding **WLR_DRM_NO_MODIFIERS=1** and
**WLR_NO_HARDWARE_CURSORS=1** eliminates it: Phoc logs Creating GLES2
renderer, dmesg gpu-fault/hangcheck count 0, journal GL_CONTEXT_LOST count 0,
GPU devfreq transitions 305<->670 MHz, and a grim screenshot of the Chinese
lock screen is correct. The drop-in is
/etc/systemd/system/phosh.service.d/10-op9r-gpu.conf (the old pixman file is
deleted); do not remove those three Environment lines. glmark2-es2-wayland
--validate under Pixman reported Validation Failure; not investigated,
does not negate the FD650 EGL / Phoc GLES2 evidence.

## 11. v40-v41: CPU DVFS, CPU7 3.1872GHz OPP, dmesg cleanup

v38's cpufreq was still deferred because CONFIG_INTERCONNECT_QCOM_OSM_L3 was
=m and not loaded; enabling it (=y) gives policy0/4/7 with qcom-cpufreq-hw
and 300000..1804800 kHz on policy0. The SM8250-AC Prime LUT reports 3187200
kHz while upstream stops at cpu7_opp21/3091200; adding cpu7_opp22
opp-3187200000 (opp-peak-kBps = <8368000 51609600>, same as K40S/Y700)
clears the four Voltage-update/OPP warnings and restores the top OPP.

Also v40: cmdline irqchip.gicv3_nolpi=1 (no ITS); boot-ubuntu-init progress
uses <6> prefix on /dev/kmsg; hci_qca late HCI_IBS_WAKE_ACK BT_ERR -> BT_DBG.
v41 dmesg -l err,warn = 127 lines (v38 135). Remaining: one upstream DSI
clk-reparent WARN stack (~120 lines incl. two dumps, display still works;
PLL locks later), ufshcd Disabling inline encryption support, [Firmware Bug]
Kernel image misaligned at boot, and two clk_ignore_unused/pd_ignore_unused
notices (kept deliberately). None of these were suppressed or claimed gone.
v41 boot SHA-256 dffadc40...440, Image 5edb2089...90b, DTB a1aac1c2...862.

## 12. apt apps, Chinese locale and IBus Pinyin (live rootfs)

Installed via apt: gnome-calls, chatty, gnome-snapshot, gnome-contacts,
gnome-calendar, gnome-weather, gnome-maps, gnome-music, loupe, evince,
gnome-system-monitor, file-roller, seahorse, gnome-disk-utility, phosh-tour
(plus dependencies). Each was smoke-launched in the Phosh Wayland env and
stayed alive until the 6 s timeout; no missing dependency/crash. ModemManager
remains disabled and there is no modem/ISP driver, so Calls/Chats can open
but cannot make cellular calls/SMS; gnome-snapshot opens without camera
sensor/ISP support.

Chinese: language-pack-zh-hans + language-pack-gnome-zh-hans, locale-gen
zh_CN.utf8, LANG=zh_CN.UTF-8 and LANGUAGE=zh_CN:zh in /etc/default/locale and
/etc/locale.conf. Rebooted Phoc env has these; grim shows Chinese lock
screen. Input: ibus-libpinyin 1.16.5 + ibus-wayland, gsettings input-sources
[('xkb','us'),('ibus','libpinyin')], current=1, preload-engines includes
libpinyin. Phosh's IBus 'ibus engine libpinyin' returns rc 1 even though it
changes the engine, so user service
/home/phosh/.config/systemd/user/op9r-ibus-pinyin.service tries it and
succeeds only after reading back ibus engine == libpinyin, WantedBy
gnome-session-initialized.target. Verified after reboot: ibus engine = libpinyin.


## 13. Vulkan Turnip (v41 live, 2026-12-24 03:31)

Installed vulkan-tools. `vulkaninfo --summary`: GPU0 = Turnip Adreno (TM) 650
(vendorID 0x5143, deviceID 0x6050002, apiVersion 1.3.354, Mesa 26.2.4,
driverID turnip), GPU1 = CPU llvmpipe. `vkcube --wsi wayland --c 60` printed
"Selected GPU 0: Turnip Adreno (TM) 650, type: IntegratedGpu" and kept
rendering normally until the 20 s timeout (rc 124 from timeout, not a crash);
dmesg gpu fault/hangcheck count 0.  This validates the Vulkan hardware path
with Turnip; large third-party Vulkan apps/games and all WSI paths were not
tested.  glmark2 --validate failure noted in section 10 was not investigated.


## 14. Phoc finally runs on pure Vulkan (v41 userspace, 2026-12-24 03:36)

The earlier v39 Phoc was GLES2 (`WLR_RENDERER=gles2` + WLR_DRM_NO_MODIFIERS=1 +
WLR_NO_HARDWARE_CURSORS=1).  Final drop-in is only:

    [Service]
    Environment=WLR_RENDERER=vulkan

Phoc log: "Vulkan device: 'Turnip Adreno (TM) 650'", "Supported API version
1.3.354", "Driver name: turnip Mesa driver (Mesa 26.2.4-1ubuntu1~26.04.1)",
"Found matching Vulkan physical device: Turnip Adreno (TM) 650"; env
WLR_RENDERER=vulkan.  Active graphical.target/phosh.service; dmesg GPU
fault/hangcheck=0; GL_CONTEXT_LOST=0; grim screenshot of the Chinese app grid
is normal.  The initial few "Atomic commit failed" lines exist like other
boots and stop after startup.  NO_MODIFIERS/NO_HARDWARE_CURSORS were removed
for the pure Vulkan test and it remained stable.  No kernel change: still
boot v41, commit 3a346ecf6.


## 15. v42: boot flicker / DSI clock fixes (2026-12-24 04:05)

K40S final root cause applied to 9R: dispcc-sm8250 probe now races the panel
reset before any PLL write via TLMM SOUTH tile GPIO75 (of_iomap(tlmm,1),
offset 0x4b004, clear BIT(1), log LEMONADES-EARLY-RESET ... 00000003 -> 0).
clk_core_reparent_orphans_nolock avoids parent-enabling unprepared orphans;
msm_fbdev uses fresh zeroed MSM_BO_SCANOUT|MSM_BO_WC, no MSM_BO_STOLEN.
DSI PLL/clk warning stack disappeared (warn 127->4), boot kernel 4.965->1.35s,
total 8.511->~4.4s. The actual ABL-logo flicker requires user visual check.

## 16. v43-v46: FUSE/portal/accounts/rtkit/app errors and speed

FUSE_FS=m without modules broke /dev/fuse and xdg-document-portal; build =y in
v43. Installed xdg-desktop-portal-wlr so Screenshot/ScreenCast stop falling
back to gnome portal; installed rtkit; accounts-daemon ordered after
systemd-logind (seats dir race; also tmpfile d /run/systemd/seats 0755); enable
ModemManager; mask calls-daemon.service (gnome-calls 49.1.1 has no --daemon);
disabled apt-daily/xfs_scrub/fwupd-refresh/man-db/fstrim/motd-news/sysstat/
logrotate/update-notifier timers, avahi/cups/kdump/unattended-upgrades etc.
system and user failed units 0. v44 boot 4.432s (kernel 1.475 +
userspace 2.956). Remaining app warnings are non-fatal (Weather libadwaita
deprecation, Nautilus Mutter ServiceChannel); no audio card/USBGuard/sensors.

## 17. v44-v46: 605 parameter remediation applied

Stage 1 de181606e: MP2650 policy clamp (unknown/<500mA not 3A, CHG_EN
inhibited), PCIe vddpe L11 removed, source PDO 5V1.5A+SUSPEND, op-sink 15W,
BT_EN drive2/pull-down, UART6 official pinctrl, I2C5 400kHz, touch reset
output-low, panel connector assignment/NULL guard, LANDLOCK=y.
Stage 2 e11b44d4d: 120Hz vfront=4/vtotal=2416/clock342105, backlight 2047,
60Hz-only trailing 53 20+110ms, dev_info panel vrefresh=120.
Stage 3 037134e1c: add L2C vout 1.28V, panel supplies ordered individually
vddio 1.8 -> vout 1.28 -> vdd 3.104-3.304V, L18 fixed 912mV and QMP
vdda-phy=L18/vdda-pll=L9. Readback at v46: L2C 1280, L11C 3104, L14A 1800,
L18 912mV; computed vrefresh=120Hz; WiFi/BT/touch/Charging OK; 5 WARN remain
(misaligned image, pcie dummy vddpe, UFS ICE, clk/genpd ignore). R10 parent
links (no 605 evidence) not applied. Full docs/param-remediation-605.md.


## 18. v47: Y700 warning demotions, P0 config, aligned Image; PCIe optional first attempt

Y700 b8f9d98c2 per-file generic cleanup was applied to 9R: ufs-qcom ICE warn->info,
ufshcd-pltfrm optional vdd-hba info->dbg, PSCI DENIED/NOT_SUPPORTED info->debug,
bq27 data-memory warn->dbg. P0 config =y: RTC_DRV_PM8XXX, UCLAMP_TASK/GROUP,
HIDRAW/UHID/INPUT_UINPUT, BT_LE/RFCOMM/RFCOMM_TTY/BNEP/HIDP.
Y700/K40S wrap_image.py adds a 0x180000 AArch64 branch prefix so real _text lands
at 0xa0200000; /proc/iomem confirms and the firmware alignment warning is gone.
First PCIe optional-vddpe attempt (45fe7f037) stored NULL consumer and caused
regulator_enable(NULL) -> WiFi lost; reverted by d20fb0096, v46 restored via
fastboot flash boot. Never repeat a NULL regulator_bulk_data.consumer.

## 19. v48/v48b: safe optional PCIe and no ignore_unused flags

81d461d10: vdda normal bulk; vddpe-3v3 devm_regulator_get_optional; bulk
enable/disable count from qcom_pcie_supply_count() so absent vddpe is skipped.
This removed the pcie dummy warning and WiFi stayed connected. v48b repacked
the same Image without clk_ignore_unused/pd_ignore_unused in cmdline; boot was
normal and both ignore warnings disappeared. Result dmesg err,warn=0 on v48b.

## 20. v49: fixed WiFi MAC via DT local-mac-address

QCA6390 firmware returns a different 00:03:7F:12:xx:xx via WMI ready event each
boot (observed 4C4C/7272/5959); addr_assign_type=0 and ethtool -P show it as
permanent. NM cloned-mac-address changes only the netdev address and caused
WPA CONN_FAILED in v47 when it differed from the firmware WMI MAC. Added
local-mac-address on wifi@0 (factory WiFi MAC; BT local-bd-address is its LAA
form). ath11k_mac_register() reads it via device_get_mac_address() before the
firmware MAC. After two reboots MAC is unchanged, WiFi connected; NM profile
cloned-mac-address is empty. Final v49: dmesg err,warn=0, system+user failed=0,
GPU fault=0, boot ~5.6s, kernel code a0200000.
