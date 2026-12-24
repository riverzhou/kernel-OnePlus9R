#!/bin/sh
# SPDX-License-Identifier: MIT
# OnePlus 9R: Y700-matching power policy for Phosh.
# Phosh owns the screen saver: 180 s idle blank, short power-key blank/wake.
# Locking and GSD auto-dim are off; Phosh's screen saver stays the single owner.
# A small touch-wake daemon translates touch into ScreenSaver.SetActive(false)
# because Phosh only has its lockscreen widget to do that, and we don't lock.
# Manual suspend stays on the "Sleep" launcher; nothing auto-suspends.
set -eu

gsettings set org.gnome.desktop.session idle-delay 'uint32 180'
gsettings set org.gnome.settings-daemon.plugins.power idle-dim false
gsettings set org.gnome.desktop.screensaver idle-activation-enabled true
gsettings set org.gnome.desktop.screensaver lock-enabled false
gsettings set org.gnome.settings-daemon.plugins.power power-button-action nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type nothing
# Restore GSD's stock power-key binding; Phosh receives the key directly from
# Phoc.  (Clearing this was tested and does NOT stop Phosh's native handling.)
gsettings set org.gnome.settings-daemon.plugins.media-keys power-static "['XF86PowerOff']"
