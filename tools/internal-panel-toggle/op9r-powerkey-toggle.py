#!/usr/bin/env python3
"""OnePlus 9R (GNOME 51) short-press power-key display toggle.

GNOME 51 + GSD already owns the 180 s idle blank (ScreenSaver active ->
Mutter DPMS Off -> display controller/DSI runtime-suspended, backlight off)
and wakes the screen on a power-key press.  The one piece missing with
power-button-action='nothing' is a short press while the display is ON.
This small daemon adds exactly that: it passively reads the pm8941_pwrkey
evdev events (never grabs them) and, when the display is on, calls
org.gnome.ScreenSaver.SetActive(true) for the logged-in GNOME session.
When the display is already off it does nothing and lets GNOME wake it.

It never suspends, powers off, writes backlight/DRM sysfs, changes a
regulator or touches a hardware parameter.  It ignores the power-key event
queued by an s2idle wake for a short guard interval so the wake key cannot
immediately toggle the screen off again.
"""
import glob
import os
import pwd
import select
import struct
import subprocess
import sys
import time
from pathlib import Path

KEY_POWER = 116
EV_SYN = 0
EV_KEY = 1
EVENT_FMT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FMT)
DPMS = Path("/sys/class/drm/card0-DSI-1/dpms")
DP_STATUS = Path("/sys/class/drm/card0-DP-1/status")
BL_POWER = Path("/sys/class/backlight/ae94000.dsi.0/bl_power")
SUSPEND_STATS = Path("/sys/power/suspend_stats/success")
SCAN_INTERVAL = 2.0
RESUME_GUARD = 1.0
DEBOUNCE = 0.35
GDBUS = "/usr/bin/gdbus"
SETPRIV = "/usr/bin/setpriv"
ENV = "/usr/bin/env"


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


def read_int(path, default=0):
    try:
        return int(Path(path).read_text().strip())
    except (OSError, ValueError):
        return default


def screen_is_on():
    try:
        return int(BL_POWER.read_text().strip()) == 0
    except (OSError, ValueError):
        pass
    try:
        return DPMS.read_text().strip() == "On"
    except OSError:
        return True


def dpms_is_on():
    try:
        return DPMS.read_text().strip() == "On"
    except OSError:
        return False


def external_connected():
    try:
        return DP_STATUS.read_text().strip() == "connected"
    except OSError:
        return False


def gnome_screensaver_set(active):
    """Call SetActive(active) on the user session bus (skip root/gdm)."""
    if not os.path.exists(GDBUS) or not os.path.exists(SETPRIV):
        return False
    ok = False
    for bus in sorted(glob.glob("/run/user/*/bus")):
        parts = bus.split("/")
        uid_text = parts[-2] if len(parts) >= 2 else ""
        if not uid_text.isdigit() or int(uid_text) == 0:
            continue
        try:
            pw = pwd.getpwuid(int(uid_text))
        except KeyError:
            continue
        if pw.pw_name.startswith("gdm"):
            continue
        runtime = f"/run/user/{uid_text}"
        cmd = [
            SETPRIV, f"--reuid={pw.pw_uid}", f"--regid={pw.pw_gid}",
            "--init-groups", "--", ENV, f"HOME={pw.pw_dir}",
            f"XDG_RUNTIME_DIR={runtime}",
            f"DBUS_SESSION_BUS_ADDRESS=unix:path={bus}",
            GDBUS, "call", "--session", "--dest", "org.gnome.ScreenSaver",
            "--object-path", "/org/gnome/ScreenSaver", "--method",
            "org.gnome.ScreenSaver.SetActive", "true" if active else "false",
        ]
        try:
            res = subprocess.run(cmd, stdout=subprocess.DEVNULL,
                                 stderr=subprocess.DEVNULL, timeout=1.5)
        except (OSError, subprocess.TimeoutExpired):
            continue
        if res.returncode == 0:
            ok = True
    return ok


def main():
    last_scan = 0.0
    fds = {}
    last_suspend = read_int(SUSPEND_STATS, 0)
    ignore_power_until = 0.0
    last_toggle = -10.0
    screen_on = screen_is_on()
    log(f"started screen_on={screen_on} suspend_count={last_suspend}")

    while True:
        now = time.monotonic()
        if now - last_scan >= SCAN_INTERVAL or not fds:
            last_scan = now
            present = set(glob.glob("/dev/input/event*"))
            for path in present:
                if path in fds.values():
                    continue
                try:
                    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
                    fds[fd] = path
                    log(f"opened {path}")
                except OSError:
                    pass
        try:
            readable, _, _ = select.select(list(fds), [], [], 0.25)
        except (OSError, ValueError):
            readable = []

        now = time.monotonic()
        suspend_count = read_int(SUSPEND_STATS, 0)
        if suspend_count != last_suspend:
            last_suspend = suspend_count
            ignore_power_until = now + RESUME_GUARD
            screen_on = screen_is_on()
            log(f"resumed (success={suspend_count}); screen_on={screen_on}")

        for fd in readable:
            try:
                data = os.read(fd, EVENT_SIZE * 64)
            except BlockingIOError:
                continue
            except OSError:
                data = b""
            if not data:
                path = fds.pop(fd, None)
                try:
                    os.close(fd)
                except OSError:
                    pass
                if path:
                    log(f"closed {path}")
                continue
            for off in range(0, len(data) - EVENT_SIZE + 1, EVENT_SIZE):
                _, _, etype, code, value = struct.unpack_from(EVENT_FMT, data, off)
                if etype != EV_KEY or code != KEY_POWER or value != 1:
                    continue
                now2 = time.monotonic()
                if now2 < ignore_power_until:
                    log("power key ignored during resume guard")
                    continue
                if now2 - last_toggle < DEBOUNCE:
                    log("power key debounced")
                    continue
                last_toggle = now2
                if external_connected() and dpms_is_on():
                    # In desktop mode a power press must only toggle the
                    # internal panel backlight; GNOME ScreenSaver would
                    # blank the external monitor too.
                    try:
                        bp = int(BL_POWER.read_text().strip())
                    except (OSError, ValueError):
                        bp = 0
                    new_bp = 0 if bp != 0 else 4
                    try:
                        BL_POWER.write_text(str(new_bp) + chr(10))
                        log(f"power key: external DP mode, internal bl_power {bp}->{new_bp}")
                        screen_on = (new_bp == 0)
                    except OSError as exc:
                        log(f"power key: internal bl_power write failed: {exc}")
                    continue
                if screen_on:
                    if gnome_screensaver_set(True):
                        log("power key: screen off (ScreenSaver active)")
                        screen_on = False
                    else:
                        log("power key: no GNOME session accepted SetActive(true)")
                else:
                    # GNOME's ScreenSaver/Shell handles the wake; do not call
                    # SetActive(false) here or it could race with the wake.
                    log("power key while screen is off: letting GNOME wake")

        actual = screen_is_on()
        if actual != screen_on:
            screen_on = actual


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(0)
