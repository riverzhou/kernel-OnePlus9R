#!/bin/bash
# Build the upstream Phosh 0.59.0 stack natively inside an Ubuntu 26.04.1 arm64 VM.
# Run as root. Sources/tarballs are expected in /mnt/host/src (9p share).
# This script is intentionally stepwise: each successful step leaves a marker in
# /tmp/op9r-build/steps so a rerun continues where it stopped.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_SUSPEND=1   # avoid needrestart scanning vmlinuz under TCG for minutes
SHARE=${OP9R_SHARE:-/mnt/host}
BUILD=${OP9R_BUILD:-/tmp/op9r-build}
SRC=$BUILD/src
LOGS=$SHARE/logs
mkdir -p "$BUILD/steps" "$SRC" "$LOGS"

# Log everything (also visible on the host share).
exec > >(tee -a "$LOGS/guest-build.log") 2>&1
trap 'rc=$?; echo "rc=$rc $(date -u +%FT%TZ)" > "$BUILD/steps/exit-code"; echo "=== FAILED/END rc=$rc $(date -u +%FT%TZ)"' EXIT

step_done() { [ -f "$BUILD/steps/$1.done" ]; }
mark_done() { touch "$BUILD/steps/$1.done"; echo "=== STEP DONE: $1 $(date -u +%FT%TZ)"; }

echo "=== guest-build START $(date -u +%FT%TZ)"
echo "=== kernel: $(uname -a)"
. /etc/os-release; echo "=== os: $PRETTY_NAME ($VERSION)"

# ---------------------------------------------------------------- step: sources
if ! step_done sources; then
  mkdir -p "$SRC"
  cp -a "$SHARE"/src/*.tar.* "$SRC"/
  cd "$SRC"
  for f in *.tar.xz *.tar.gz; do tar -xf "$f"; done
  mark_done sources
fi

# ---------------------------------------------------------------- step: apt-build-deps
if ! step_done apt-build-deps; then
  apt-get update
  apt-get install -y --no-install-recommends \
    build-essential meson ninja-build pkg-config gettext libtool automake autoconf \
    ca-certificates curl git xz-utils python3 python3-docutils valac \
    libglib2.0-dev libglib2.0-bin gtk-update-icon-cache libjson-glib-dev \
    libgirepository1.0-dev gobject-introspection \
    libgtk-3-dev libgtk-4-dev libadwaita-1-dev libhandy-1-dev \
    libgnome-desktop-3-dev libgnome-desktop-4-dev \
    libgmobile-dev libfeedback-dev libgcr-3-dev libappstream-dev \
    libecal2.0-dev libedataserver1.2-dev libgnome-bluetooth-3.0-dev \
    libpipewire-0.3-dev libpolkit-agent-1-dev libpolkit-gobject-1-dev \
    libupower-glib-dev libmm-glib-dev libnm-dev libsecret-1-dev libsoup-3.0-dev \
    libgudev-1.0-dev libdconf-dev libpam0g-dev libpulse-dev \
    libwayland-dev wayland-protocols libxkbcommon-dev libxml2-utils \
    libcallaudio-dev libfribidi-dev libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev \
    libhunspell-dev libpresage-dev libuim-dev libgovarnam-dev \
    libgweather-4-dev libgsound-dev libyaml-dev libqmi-glib-dev libmbim-glib-dev \
    libdisplay-info-dev libliftoff-dev libinput-dev libseat-dev liblcms2-dev \
    libvulkan-dev libdrm-dev libgbm-dev libegl1-mesa-dev libgles2-mesa-dev libegl-dev libgles-dev \
    libxcb1-dev libxcb-composite0-dev libxcb-dri3-dev libxcb-errors-dev libxcb-ewmh-dev \
    libxcb-icccm4-dev libxcb-image0-dev libxcb-present-dev libxcb-render-util0-dev \
    libxcb-render0-dev libxcb-res0-dev libxcb-shm0-dev libxcb-xfixes0-dev libxcb-xinput-dev \
    libx11-xcb-dev libpng-dev libpixman-1-dev libcap-dev libsystemd-dev libudev-dev libxml2-dev \
    glslang-tools hwdata libportal-dev libportal-gtk4-dev libaccountsservice-dev \
    libcairo2-dev libpango1.0-dev libgdk-pixbuf-2.0-dev libxcb-randr0-dev libxcb-shape0-dev \
    libxcb-xkb-dev libxcb-xinerama0-dev libxcb-sync-dev gsettings-desktop-schemas-dev \
    libevince-gtk3-dev libpulse-mainloop-glib0 libavahi-client-dev libavahi-gobject-dev \
    libgucharmap-2-90-dev libxmlb-dev liblqr-1-0-dev libxkbregistry-dev libxcb-damage0-dev \
    libxcb-xrm-dev libcellbroadcast-dev xwayland \n    libqrcodegen-dev evolution-data-server-dev universal-ctags \n    libsensors-dev desktop-file-utils
  mark_done apt-build-deps
fi

PCDIRS=/usr/local/lib/aarch64-linux-gnu/pkgconfig:/usr/local/lib/pkgconfig:/usr/local/share/pkgconfig
export PKG_CONFIG_PATH="$PCDIRS${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
echo "=== pkg-config path: $(pkg-config --variable pc_path pkg-config)"

do_setup() {
  local src=$1; shift
  rm -rf "$src/_build"
  meson setup "$src/_build" --prefix=/usr/local --buildtype=release "$@"
}
do_build_install() {
  local src=$1
  ninja -C "$src/_build" -j "$(nproc)" || return 1
  ninja -C "$src/_build" install || return 1
  ldconfig || return 1
}

# ---------------------------------------------------------------- step: wayland-protocols 1.50
# Ubuntu 26.04 ships wayland-protocols 1.47. Phoc 0.59's patched, embedded
# wlroots 0.20.2 needs the newer text-input-unstable-v3 v2 requests
# (set_available_actions etc.) that are in wayland-protocols 1.50.
if ! step_done wayland-protocols; then
  cd "$SRC/wayland-protocols-1.50"
  do_setup "$SRC/wayland-protocols-1.50" -Dtests=false
  do_build_install "$SRC/wayland-protocols-1.50"
  mark_done wayland-protocols
fi

# ---------------------------------------------------------------- step: wlroots 0.20.2 (system, for completeness)
if ! step_done wlroots; then
  cd "$SRC/wlroots-0.20.2"
  do_setup "$SRC/wlroots-0.20.2" -Dexamples=false -Dxwayland=enabled -Drenderers=gles2,vulkan
  do_build_install "$SRC/wlroots-0.20.2"
  mark_done wlroots
fi

# ---------------------------------------------------------------- step: gmobile 0.7.5
if ! step_done gmobile; then
  cd "$SRC/gmobile-0.7.5"
  do_setup "$SRC/gmobile-0.7.5" -Dexamples=false -Dtests=false -Dgtk_doc=false -Dman=false -Dintrospection=false -Dvapi=false
  do_build_install "$SRC/gmobile-0.7.5"
  mark_done gmobile
fi

# ---------------------------------------------------------------- step: phoc 0.59.0
# Phoc 0.59 uses a text-input-v3 v2 API that only exists in its patched copy
# of wlroots 0.20.2 (shipped as subprojects/wlroots-0.20.x). Building against a
# stock system wlroots 0.20.2 fails at desktop.c ("too many arguments to
# wlr_text_input_manager_v3_create"). Therefore embed the bundled wlroots and
# apply the same 5 patches listed in phoc's subprojects/wlroots.wrap. Meson
# only applies wrap "diff_files" at subproject download time, and the release
# tarball already contains the unpatched subproject directory, so apply them
# explicitly here (idempotently).
if ! step_done phoc; then
  cd "$SRC/phoc-0.59.0"
  if ! grep -q 'uint32_t version' subprojects/wlroots-0.20.x/include/wlr/types/wlr_text_input_v3.h; then
    for p in subprojects/packagefiles/wlroots/text-input-v2/*.patch              subprojects/packagefiles/wlroots/0001-Revert-*.patch; do
      patch -d subprojects/wlroots-0.20.x -p1 -N < "$p"
    done
  fi
  do_setup "$SRC/phoc-0.59.0" -Dtests=false -Dembed-wlroots=enabled -Dxwayland=enabled -Dman=false -Dsysprof=disabled
  do_build_install "$SRC/phoc-0.59.0"
  mark_done phoc
fi

# ---------------------------------------------------------------- step: phosh 0.59.0
if ! step_done phosh; then
  cd "$SRC/phosh-0.59.0"
  # -Dbindings-lib=true is required: without it meson builds libphosh-0.45.so.0
  # but does NOT install it (install: bindings_lib), and /usr/local/libexec/phosh
  # cannot start from the installed tree.
  do_setup "$SRC/phosh-0.59.0" -Dtests=false -Dgtk_doc=false -Dman=false -Dcompositor=/usr/local/bin/phoc -Dbindings-lib=true
  do_build_install "$SRC/phosh-0.59.0"
  mark_done phosh
fi

# ---------------------------------------------------------------- step: stevia OSK 0.59.0
if ! step_done stevia; then
  cd "$SRC/phosh-osk-stevia-0.59.0"
  do_setup "$SRC/phosh-osk-stevia-0.59.0" -Dtests=false -Dgtk_doc=false -Dman=false -Duim=disabled -Dgovarnam=disabled
  do_build_install "$SRC/phosh-osk-stevia-0.59.0"
  mark_done stevia
fi

# ---------------------------------------------------------------- optional steps
# These two are useful but not required to bring up the Phosh shell itself.
# A failure is recorded but does not abort the core build.
run_optional() {
  local opt=$1
  if step_done "$opt"; then return 0; fi
  local rc=0
  if [ "$opt" = portal ]; then
    ( cd "$SRC/xdg-desktop-portal-phosh-0.59.0"       && do_setup "$SRC/xdg-desktop-portal-phosh-0.59.0" -Dman=false -Drust-portal=false       && do_build_install "$SRC/xdg-desktop-portal-phosh-0.59.0" ) || rc=$?
  elif [ "$opt" = mobile-settings ]; then
    ( cd "$SRC/phosh-mobile-settings-0.59.0"       && do_setup "$SRC/phosh-mobile-settings-0.59.0" -Dman=false -Dintrospection=false -Dgcc-panels=false       && do_build_install "$SRC/phosh-mobile-settings-0.59.0" ) || rc=$?
  fi
  if [ $rc -eq 0 ]; then
    mark_done "$opt"
  else
    echo "=== OPTIONAL STEP FAILED: $opt (rc=$rc)"
    echo "failed rc=$rc $(date -u +%FT%TZ)" > "$BUILD/steps/$opt.failed"
  fi
}
run_optional portal
run_optional mobile-settings

echo "=== guest-build COMPLETE $(date -u +%FT%TZ)"
echo "complete $(date -u +%FT%TZ)" > "$BUILD/steps/complete"
