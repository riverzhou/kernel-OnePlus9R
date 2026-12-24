#!/usr/bin/env python3
"""OnePlus 9R: touchscreen wake helper for the Phosh screen saver.

First implementation (v52 draft) copied Y700's standalone sysfs backlight
toggle daemon.  On 9R Phosh itself handles the power key and native idle
blank, so a second backlight owner fought Phosh (EINVAL on unblank and double
toggles).  Final 9R policy therefore lets Phosh own ScreenSaver playback:
idle-delay=180, lock-enabled=false, idle-dim=false.  Phosh's native screen
saver handles power-key off and power-key wake.  Its touch wake relies on the
lock screen widget, which is absent when locking is disabled, so this tiny
root daemon only translates raw touch input into
org.gnome.ScreenSaver.SetActive(false) while the screen saver is active.

It never writes a backlight/regulator/DRM value.  Power-key events are left
to Phosh.  Input is read non-exclusively from /dev/input/event*.
"""
import glob
import os
import pwd
import select
import struct
import subprocess
import sys
import time

EVENT_FMT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FMT)
EV_KEY = 1
EV_REL = 2
EV_ABS = 3
EV_SW = 5
KEY_POWER = 116
SCAN_INTERVAL = 2.0
WAKE_THROTTLE = 0.25
GDBUS = "/usr/bin/gdbus"
SETPRIV = "/usr/bin/setpriv"
ENV = "/usr/bin/env"


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


def session_prefix():
    """Environment and uid switch for talking to phosh's session D-Bus."""
    pw = pwd.getpwnam("phosh")
    runtime = f"/run/user/{pw.pw_uid}"
    prefix = [
        SETPRIV, f"--reuid={pw.pw_uid}", f"--regid={pw.pw_gid}",
        "--init-groups", "--", ENV,
        f"HOME={pw.pw_dir}",
        f"XDG_RUNTIME_DIR={runtime}",
        f"DBUS_SESSION_BUS_ADDRESS=unix:path={runtime}/bus",
    ]
    return prefix


def screensaver_call(method, *args):
    cmd = session_prefix() + [
        GDBUS, "call", "--session",
        "--dest", "org.gnome.ScreenSaver",
        "--object-path", "/org/gnome/ScreenSaver",
        "--method", f"org.gnome.ScreenSaver.{method}",
        *args,
    ]
    try:
        return subprocess.run(cmd, capture_output=True, text=True,
                              timeout=1.5)
    except (OSError, subprocess.TimeoutExpired):
        return None


def presence_set_active():
    """Tell gnome-session the user is active, resetting its idle timeout.

    Phosh's ScreenSaver.SetActive(false) only turns the monitors back on.  The
    touch which unblanks is filtered by the screen saver and does not restart
    gnome-session's idle counting by itself; without this explicit status the
    screen went off again 132 s later instead of getting a fresh 180 s.  This
    is the same Active state gnome-session itself sets on real input.
    """
    cmd = session_prefix() + [
        GDBUS, "call", "--session",
        "--dest", "org.gnome.SessionManager",
        "--object-path", "/org/gnome/SessionManager/Presence",
        "--method", "org.gnome.SessionManager.Presence.SetStatus", "0",
    ]
    try:
        subprocess.run(cmd, capture_output=True, text=True, timeout=1.5)
    except (OSError, subprocess.TimeoutExpired):
        pass


def wake_if_screensaver_active():
    result = screensaver_call("GetActive")
    if result is None or result.returncode != 0:
        return
    if "(true,)" not in result.stdout:
        return
    presence_set_active()
    screensaver_call("SetActive", "false")
    log("touch wake: Presence.SetStatus(0) + ScreenSaver.SetActive(false)")


def main():
    fds = {}  # fd -> path
    last_scan = 0.0
    last_wake_attempt = -10.0
    log("started touch wake helper for Phosh")

    def scan_devices():
        nonlocal last_scan
        now = time.monotonic()
        if fds and now - last_scan < SCAN_INTERVAL:
            return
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

    while True:
        scan_devices()
        try:
            readable, _, _ = select.select(list(fds), [], [], 0.5)
        except (OSError, ValueError):
            readable = []

        now = time.monotonic()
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
                # Power key belongs to Phosh; never let the helper race it.
                if etype == EV_KEY and code == KEY_POWER:
                    continue
                if etype not in (EV_KEY, EV_REL, EV_ABS, EV_SW):
                    continue
                if now - last_wake_attempt < WAKE_THROTTLE:
                    continue
                last_wake_attempt = now
                wake_if_screensaver_active()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(0)
