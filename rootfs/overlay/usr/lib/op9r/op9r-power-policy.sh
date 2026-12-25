#!/bin/sh
# SPDX-License-Identifier: MIT
# OnePlus 9R (GNOME 51/Wayland) display-power policy.
#
# GNOME's ScreenSaver idle blank is the single owner of the 3-minute display-off
# path; op9r-powerkey-toggle.py adds the missing "short press power key while
# screen is ON -> ScreenSaver.SetActive(true)" toggle.  Locking and GSD auto-dim
# are off; nothing auto-suspends (manual "休眠" is a separate system-menu action).
#
# GNOME 51's idle->DPMS-Off sequence measured ~10.6 s after the configured
# idle-delay on this 9R (180s setting blanked at 190.619s, 170s at 180.629s).
# 170 s is therefore deliberate: the user-visible blank happens at ~180 s.
set -eu

gsettings set org.gnome.desktop.session idle-delay 'uint32 170'
gsettings set org.gnome.settings-daemon.plugins.power idle-dim false
gsettings set org.gnome.desktop.screensaver idle-activation-enabled true
gsettings set org.gnome.desktop.screensaver lock-enabled false
gsettings set org.gnome.settings-daemon.plugins.power power-button-action nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type nothing
# Keep the stock power-key binding; GNOME Shell's screen saver handles the
# wake key, and op9r-powerkey-toggle handles the awake short-press blank.
gsettings set org.gnome.settings-daemon.plugins.media-keys power-static "['XF86PowerOff']"
