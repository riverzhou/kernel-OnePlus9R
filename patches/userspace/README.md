# OnePlus 9R sensor userspace patches / helpers

These are the userspace parts proven on 9R (Ubuntu 26.10, GNOME 51, kernel v152) on 2026-12-25.
They are kept as plain patches/helpers rather than binaries.

## iio-sensor-proxy 3.9 (SSC backend)

Source: iio-sensor-proxy 3.9 release tarball. Apply in order (from the source root):

1. `0001-iio-sensor-proxy-claim-race.patch` — OnePlus 8 Pro Nura claim race fix.
2. `0002-iio-sensor-proxy-claim-before-driver.patch` — Y700 claim-before-driver fix.
3. `0003-iio-sensor-proxy-broadcast-presence.patch` — Y700: broadcast presence to Mutter.
4. `0004-iio-sensor-proxy-broadcast-orientation.patch` — Y700: broadcast orientation/tilt.
5. `0005-iio-sensor-proxy-180-mount-matrix.patch` — Y700: 180° matrix fallback (9R firmware
   reports an all-zero matrix; fixes upside-down rotation).

Build/install on 9R (libgudev, polkit, libssc-dev, libudev-dev, meson, ninja):

```
meson setup build -Dssc-support=enabled -Dsystemdsystemunitdir=/usr/lib/systemd/system \
  --prefix=/usr --libexecdir=libexec --sysconfdir=/etc
ninja -C build && ninja -C build install
install -m644 60-iio-sensor-proxy.rules /etc/udev/rules.d/60-iio-sensor-proxy.rules
udevadm control --reload-rules && udevadm trigger /sys/class/misc/fastrpc-sdsp
systemctl restart iio-sensor-proxy.service
```

The udev rule adds `IIO_SENSOR_PROXY_TYPE="ssc-accel ssc-proximity ssc-light ssc-compass"` to
`fastrpc-adsp*` / `fastrpc-sdsp*`; without it iio-sensor-proxy sees no SSC sensors.
The service needs `Restart=always` while SLPI/hexagonrpcd come up (drop-in used on 9R:
`Restart=always`, `RestartSec=3`, `StartLimitIntervalSec=0`,
`After=op9r-slpi-rebind.service`).

## libssc 0.4.4

`0001-libssc-light-use-ambient-light-rear.patch` changes the light constructor's SSC data
type from `ambient_light` to `ambient_light_rear`. On 9R the ambient-light provider is
**TCS3408** exposed as `ambient_light_rear` (discovered by a generic libssc query); the old
`ambient_light` data type does not exist. Build with meson (`--prefix=/usr`, needs
`protobuf-compiler` and `protobuf-c-compiler`), `ninja -C build install`, `ldconfig`,
restart iio-sensor-proxy. After this: `ssccli --sensor light` returns measurements,
`HasAmbientLight=true`, D-Bus LightLevel observed 0..7 lux.

## Rotation apps / mouse-mode helper

- `op9r-rotate-app` — adapted from Y700's GTK4 status window, installed at
  `/usr/local/bin/op9r-rotate-app`. The app-grid launcher is
  `op9r-rotate-toggle.desktop` (`Exec=/usr/local/bin/op9r-rotate-app`) installed at
  `/usr/share/applications/op9r-rotate-toggle.desktop`. It toggles GNOME's
  `org.gnome.settings-daemon.peripherals.touchscreen orientation-lock`.
- `op9r-rotate-toggle` — CLI toggle (optional).
- `op9r-autorotate.py` — helper for mouse/keyboard (desktop) mode. GNOME Mutter sets
  `PanelOrientationManaged=false` when a pointer is connected, so native auto-rotation stops.
  The helper claims iio-sensor-proxy's accelerometer and, only when
  `PanelOrientationManaged=false` and `orientation-lock=false`, applies the matching DSI-1
  transform through `org.gnome.Mutter.DisplayConfig.ApplyMonitorsConfig`; it does nothing
  when Mutter manages orientation natively. Install at `/usr/local/bin/op9r-autorotate.py`
  and `op9r-autorotate.desktop` at `/etc/xdg/autostart/op9r-autorotate.desktop`.
- Auto-brightness: set once per user, never via a login script:
  `gsettings set org.gnome.settings-daemon.plugins.power ambient-enabled false`.
  The setting persists in river's dconf (`dconf dump` confirms `ambient-enabled=false`).
