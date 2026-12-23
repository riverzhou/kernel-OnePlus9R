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

## 4. User-space network note

The user later configured their own Wi-Fi static SSH entry and disconnected
the USB Ethernet NIC; their address/port/credentials are intentionally not
recorded in this repository.  The Wi-Fi interface is `wlp1s0`, managed by
NetworkManager.  The USB wired NIC profile remains present but is disabled by
the user; do not assume `.109` is reachable.

## 5. Charging state

DTS nodes from v35: BQ27541 at i2c16@0x55, MP2650 CHG_EN gate at i2c5@0x5c with
`role-switch = <&usb_1_dwc3>`.  The driver defaults to 95% start / 100% end
(100 = no software capacity limit; hardware CC/CV/EOC/recharge) and only
enables CHG_EN in `USB_ROLE_DEVICE` (Type-C sink).  It never writes charge
voltage/current registers.  Standard USB-PD fixed sink PDOs are 5V/3A,
9V/3A, 12V/2.25A from the official 605 DTS.  9V/12V fixed-PDO negotiation had
not yet been tested with a standard PD source at the time of this note; the
OnePlus factory charger was non-PD (5V only).
