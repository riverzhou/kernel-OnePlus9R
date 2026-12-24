#!/bin/sh
# SPDX-License-Identifier: MIT
# OnePlus 9R: align the desktop power policy with the Y700 single-owner model.
# Run in the user's Phosh/GNOME session (also installed as an XDG autostart
# entry).  The screen-toggle daemon owns the 180 s backlight blank; desktop
# idle blank/dim/screensaver/lock must stay out of its way.  Manual suspend
# remains available from the "Sleep" launcher / systemctl suspend.
set -eu

gsettings set org.gnome.desktop.session idle-delay uint32 0
gsettings set org.gnome.settings-daemon.plugins.power idle-dim false
gsettings set org.gnome.desktop.screensaver idle-activation-enabled false
gsettings set org.gnome.desktop.screensaver lock-enabled false
gsettings set org.gnome.settings-daemon.plugins.power power-button-action nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing
gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type nothing
