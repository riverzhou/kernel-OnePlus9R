#!/bin/bash
# Install the Ubuntu 26.04.1 runtime packages that Phosh 0.59.0 (built into
# /usr/local) needs. Runs inside the ARM64 builder VM as root.
# Deliberately NOT installed: Ubuntu's phosh / phoc / phosh-osk-stevia /
# xdg-desktop-portal-phosh packages and the phosh-core/full metapackages, because
# those would put the older 0.54/0.53 binaries and schema into /usr.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_SUSPEND=1   # avoid needrestart scanning vmlinuz under TCG for minutes
SHARE=${OP9R_SHARE:-/mnt/host}
mkdir -p "$SHARE/logs"
exec > >(tee -a "$SHARE/logs/guest-runtime.log") 2>&1

echo "=== guest-runtime START $(date -u +%FT%TZ)"
apt-get install -y --no-install-recommends \
  dconf-gsettings-backend dconf-cli \
  gsettings-desktop-schemas gnome-session-bin gnome-session-common \
  gnome-settings-daemon gnome-shell-common \
  network-manager upower polkitd accountsservice \
  xdg-desktop-portal xdg-desktop-portal-gtk \
  gnome-keyring libpam-gnome-keyring gnome-online-accounts evolution-data-server \
  feedbackd iio-sensor-proxy \
  libgl1-mesa-dri mesa-vulkan-drivers libegl1 libgles2 libvulkan1 \
  fonts-dejavu-core fonts-cantarell fonts-inter-variable fonts-noto-color-emoji \
  adwaita-icon-theme gnome-themes-extra gnome-backgrounds \
  pipewire pipewire-pulse wireplumber \
  gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-pulseaudio \
  xdg-user-dirs xdg-utils libspa-0.2-bluetooth \
  sound-theme-freedesktop glib-networking desktop-file-utils shared-mime-info \
  libgtk-3-0t64 libgtk-4-1 libadwaita-1-0 libhandy-1-0 \
  libgnome-desktop-3-20t64 libgnome-desktop-4-2t64 \
  libgmobile0 libfeedback-0.0-0 xwayland \
  gnome-bluetooth-3-common gnome-bluetooth-sendto bluez kbd
apt-get clean
echo "=== guest-runtime COMPLETE $(date -u +%FT%TZ)"
