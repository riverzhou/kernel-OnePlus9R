# vk4k-test — Vulkan 1.3 4K fullscreen 3D test

Small native Vulkan 1.3 3D test written for the OnePlus 9R external 4K display. It
uses dynamic rendering, synchronization2, timeline semaphores, push constants,
a depth buffer, instancing and a fullscreen swapchain. The scene has 22 lit
instances: a rotating hero cube, two rings of orbiting small cubes and a floor.
Vertex normals drive directional light, rim light and specular highlights.

The program prefers the native SDL **Wayland** backend when `WAYLAND_DISPLAY` is
set; `--x11` forces XWayland (X11) and `--wayland` forces the Wayland backend.

## Build on the 9R

```
sudo apt install libsdl2-dev glslang-tools libvulkan-dev
make
sudo install -m755 vk4k-test /usr/local/bin/vk4k-test
```

The shader SPIR-V is embedded by the Makefile via `glslangValidator` and `xxd`.

## Run on the external 4K monitor

Run as the logged-in desktop user over the X11 session (XWayland here has two
monitors: DP-1 3840x2160 and DSI-1 2400x1080):

```
DISPLAY=:0 XAUTHORITY=/run/user/1001/.mutter-Xwaylandauth.<...> \
  XDG_RUNTIME_DIR=/run/user/1001 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/bus \
  /usr/local/bin/vk4k-test --seconds 10
```

The program auto-selects the first SDL display whose desktop mode is at least
3840x2160. `--display N` overrides that. `--mailbox` requests MAILBOX present
mode when supported (default is FIFO).

Verified on 2026-12-25 with Turnip Adreno 650, Vulkan 1.3.354:
**3840x2160 swapchain, 300 frames, 5 s, 59.90 fps** (max frame 86.4 ms,
min 2.16 ms). No kernel buffer/CMA change was needed.


## GNOME app-list entry and SDL decorations

Install the libdecor plugins so SDL Wayland has client-side decoration support:

```
sudo apt install libdecor-0-plugin-1-gtk libdecor-0-plugin-1-cairo
```

This removes the `Couldn't open plugin directory` / `No plugins found` warnings.

The test also has a GNOME application-list entry:

- Desktop file: `/usr/share/applications/op9r-vk4k.desktop`
- Icon: `/usr/share/icons/hicolor/scalable/apps/op9r-vk4k.svg`
- Name: **OnePlus 9R 4K Vulkan 测试**
- Exec: `/usr/local/bin/vk4k-test --seconds 30`

Launching it with `gio launch /usr/share/applications/op9r-vk4k.desktop` was
verified (started `/usr/local/bin/vk4k-test --seconds 30`).  When launched from
GNOME the inherited session already has `WAYLAND_DISPLAY`/`XDG_RUNTIME_DIR`, so
it starts on the native Wayland 4K display without extra environment variables.
