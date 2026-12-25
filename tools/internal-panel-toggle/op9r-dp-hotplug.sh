#!/bin/sh
# If the external DP display goes away while the internal backlight was off,
# restore the internal panel so the phone is not left dark.  Never touches
# backlight when DP is still connected.
if [ "$(cat /sys/class/drm/card0-DP-1/status 2>/dev/null)" != connected ]; then
	echo 0 > /sys/class/backlight/ae94000.dsi.0/bl_power 2>/dev/null || true
fi
