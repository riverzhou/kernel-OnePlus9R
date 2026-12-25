# 外接 4K、Vulkan 1.3 测试、内屏单独关闭与内核命名（2026-12-25）

## 外接 4K Vulkan 1.3 测试

设备当前外接 ViewSonic 4K：`DP-1 3840x2160@60` primary，`DSI-1 2400x1080@120`。
GNOME 51 Wayland + XWayland；SDL2 通过 X11 会话显示。

`tools/vk4k-test/` 是本次新增的原生 Vulkan 1.3 3D 测试程序，已安装
`/usr/local/bin/vk4k-test`。它创建全屏 4K surface/swapchain，绘制旋转 3D 立方体，
使用：

- Vulkan 1.3 instance / device（Turnip Adreno 650，API 1.3.354，Mesa 26.2.4）
- core 1.3 **dynamic rendering**（无 VkRenderPass）
- core 1.3 **synchronization2**（`vkCmdPipelineBarrier2`, `vkQueueSubmit2`）
- **timeline semaphore**（CPU 等待帧完成）
- push constants + vertex buffer + D32 depth buffer + fullscreen swapchain

实测命令（以 river 用户、DISPLAY=:0）：

```
XAUTHORITY=/run/user/1001/.mutter-Xwaylandauth.<current> \
DISPLAY=:0 XDG_RUNTIME_DIR=/run/user/1001 \
DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/bus \
  /usr/local/bin/vk4k-test --seconds 10
```

结果：

- `SDL video displays: 2 (driver=x11)`；display 0 `3840x2160 at 0,0`，display 1
  `2400x1080 at 3840,0`
- 全屏 drawable = **3840x2160**
- swapchain = **3840x2160**，4 images，格式 44
- Turnip features: dynamicRendering=1 synchronization2=1 timelineSemaphore=1
  bufferDeviceAddress=1 descriptorIndexing=1 shaderInt64=1 maintenance4=1
- 10 s 测试：**599 frames, 59.81 avg FPS**，min frame 2.311 ms，max 104.703 ms，
  first frame 4.9 ms；rc=0（5 s 测试为 300 frames, 59.90 FPS）
- 全屏窗口创建后需等待 X11 fullscreen 异步生效；程序已处理，初见 3840x2086
  时继续等待直到 3840x2160

**结论**：现在 GNOME 51/当前 v152 内核下 Vulkan 应用可以真正以 3840x2160 全屏
显示并稳定 60 FPS；不需要调大内核 buffer/CMA。之前 Phosh 报“4K Vulkan 缓冲区不够”
不能直接沿用到当前栈；至少本机当前没有 4K swapchain 创建或内存不足错误，也没有改
内核任何 buffer 参数。

## 接显示器时单独关闭内置屏

新增用户菜单 **OnePlus 9R 内屏开关**（`/usr/share/applications/op9r-panel-toggle.desktop`）。
点击 `/usr/local/bin/op9r-panel-toggle` 会调用 systemd oneshot 服务
`op9r-internal-panel.service`，由 root 脚本 `/usr/local/sbin/op9r-internal-panel`
写内置屏背光 `/sys/class/backlight/ae94000.dsi.0/bl_power`（0=on，4=powerdown），
仅在 DP-1 `connected` 时允许关闭。polkit 规则只允许 UID 1001（river）启动该固定 unit。

实测（DP-1 连接）：`bl_power 0 -> 4 -> 0`，两次切换成功，期间 DP-1 `dpms=On`、
xrandr 仍显示 DP-1 3840x2160。若外接 DP 拔出，udev 规则
`70-op9r-dp-hotplug.rules` 调 `/usr/local/sbin/op9r-dp-hotplug.sh` 把内置背光恢复为 0，
避免黑屏留黑。

**边界**：`/sys/class/drm/card0-DSI-1/dpms` 是只读文件，Mutter 也拥有 DRM master，
所以这个方案是“只关内置屏背光，内置面板不发光而外屏继续”，不是彻底 powerdown
DSI/display-controller 电源域。没有使用历史验证会崩的 Mutter DisplayConfig 移除内屏
路径。若以后要完整关内屏的电源/CRTC，需要另做经过验证的 DRM/Mutter 方案。

## 内核正式命名

正式名称：**Lemonades Kernel**，release 字符串 **7.3.10-lemonades**。

- 配置 `CONFIG_LOCALVERSION` 从 `-lemonades-bringup` 改为 `-lemonades`
- v153 候选已本地构建：
  - `artifacts/bringup-v153/boot-v153-lemonades.img`，28,508,160 B
  - SHA-256 `dc0328ed88688c2d7165dfc6842a1a6ebcf00ab0fd135db792f440c72a1fc467`
  - kernel 自报 `Linux version 7.3.10-lemonades`
  - 同步构建了 `7.3.10-lemonades` 模块（331M）并在设备
    `/lib/modules/7.3.10-lemonades` 准备好；当前运行的
    `/lib/modules/7.3.10-lemonades-bringup` 未动
- **已按 14:35 用户当次授权刷 v153 并重启**：写前 prefix v152 `36e845fb…`，
  写后 `/dev/sde11` 回读 `dc0328ed…` 一致；当前 **uname `7.3.10-lemonades`**，
  boot_id `6d8a0c9f…`。重启后 failed 0、hexagonrpcd active、SLPI running、
  iio-sensor-proxy active、HasAccelerometer/HasAmbientLight/HasProximity=true、
  qcom_iris 驱动正常、DP-1/DSI-1 都 connected 且 dpms On、29 个模块加载。
  回滚仍是 v152（`36e845fb…`）。


## 后续完善：GTK 拨片、DP 联锁与电源键（14:45）

- 新增 `/usr/local/bin/op9r-panel-app`：GTK4 状态窗口，拨片 ON 表示“关闭内置屏幕
  （只关内置背光）”，OFF 表示内置屏开启。应用列表仍为 **OnePlus 9R 内屏开关**。
- 当 `/sys/class/drm/card0-DP-1/status` 不是 `connected` 时，拨片被设为 insensitive
  并显示“未接外接显示器：开关已禁用（防止误关黑屏）”；root helper 自身也再次检查
  DP-1 connected，CLI `op9r-panel-toggle` 同样拒绝无外屏操作，三层防止误关。
- `/usr/local/sbin/op9r-powerkey-toggle.py` 更新：当 DP-1 connected 且 DSI DPMS 为
  On 时，短按物理电源键不再调用 GNOME ScreenSaver（那会同时熄灭外屏），而是只
  toggle 内置屏 `bl_power` 0<->4；无外屏时保持原来的 GNOME 全局息屏/唤醒逻辑。
  已用 uinput KEY_POWER 实测：日志 `power key: external DP mode, internal bl_power
  0->4`，期间 DP-1 dpms 仍为 On；回写 0 恢复。
- 完整关闭 GPU 显示（CRTC/DSI powerdown）**没有做**：当前 DSI `dpms` sysfs 只读；
  唯一已知能移除内屏 logical monitor 的 Mutter DisplayConfig 路径在 GNOME 51 上
  曾导致显示管理器崩坏，不能作为稳妥默认。当前按钮明确是“只关背光”，不是
  display-controller 断电。
- GNOME 会话：`loginctl show-session 25` -> `Type=wayland`，gnome-shell 环境
  `WAYLAND_DISPLAY=wayland-0`、`XDG_SESSION_TYPE=wayland`。同时有 `Xwayland :0` 和
  `DISPLAY=:0` 供 X11 应用，`vk4k-test` 的 4K 全屏走的是 XWayland（X11）兼容路径，
  不是原生 Wayland surface。


## 14:50 原生 Wayland 与更丰富的 3D 场景

- vk4k-test 默认在 `WAYLAND_DISPLAY` 存在时使用 SDL **Wayland** 后端（可用 `--x11` 强制
  XWayland，`--wayland` 强制原生）。实测 `SDL video displays: 2 (driver=wayland)`，
  display 0 为 **3840x2160@60**，display 1 为 1080x2400@120；在 Wayland 下直接创建
  全屏 4K swapchain，无需 XAUTHORITY。
- 场景升级为 instancing：一个旋转主角立方体、两圈共 20 个环绕小立方体、底部地面，
  共 22 个 instance；顶点法线 + 方向光 + rim + 高光；深度缓冲；动态渲染 + sync2 +
  timeline semaphore；按 3D 多种颜色/尺寸/轨道旋转。
- 原生 Wayland 结果：**3840x2160，477 frames / 8 s，59.57 fps**（min 2.956 ms，
  max 114.282 ms，rc=0）；SDL 报 libdecor 无插件、回退无装饰，但全屏 4K 正常。
- 运行：`WAYLAND_DISPLAY=wayland-0 XDG_RUNTIME_DIR=/run/user/1001
  DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/bus /usr/local/bin/vk4k-test
  --seconds 10`。需要 X11 时加 `--x11`（配 `DISPLAY=:0`/XAUTHORITY）。


## 14:53 SDL libdecor 补全与 GNOME 图标

- 安装 `libdecor-0-plugin-1-gtk` 和 `libdecor-0-plugin-1-cairo`；再次原生 Wayland
  运行 vk4k-test，SDL 的 `Couldn't open plugin directory` / `No plugins found` 警告消失，
  4K 全屏测试照常。
- 新增 GNOME 系统应用列表入口 `/usr/share/applications/op9r-vk4k.desktop`
  （**OnePlus 9R 4K Vulkan 测试**），图标
  `/usr/share/icons/hicolor/scalable/apps/op9r-vk4k.svg`，Exec 为
  `/usr/local/bin/vk4k-test --seconds 30`；`update-desktop-database` / 图标缓存已刷新。
- `gio launch /usr/share/applications/op9r-vk4k.desktop` 已实测启动成功（进程持有）。


## 14:58 ESC 退出与内屏开关反馈修复

- vk4k-test 的 SDL 事件循环原有 SDLK_ESCAPE 退出；已把窗口标题改为 `vk4k-test  [ESC 退出]`。
  用 uinput 注入 KEY_ESC 实测：60 s 的测试在第 151 帧/2.56 s 提前退出，rc=0。
- 内屏开关：用户反馈“手动关背光界面仍显示开、连续点击卡顿/偶尔无效”。检查日志发现
  systemd toggle 每次都执行，但原因有二：
  1. 旧 GTK app 在 UI 线程里同步 `subprocess.run(systemctl ...)`，阻塞主循环，
     并且每 500ms 的 refresh 会覆盖开关状态；已改为 **Gio.Subprocess 异步**，切换中
     disable 开关并显示“切换中…”，结束后 refresh；轮询间隔 200ms。
  2. GNOME idle ScreenSaver 会把 DSI DPMS 置 Off 且背光为 4，此时写 `bl_power=0`
     返回 EINVAL；旧 UI 仍允许点击。现已读取 `/sys/class/drm/card0-DSI-1/dpms`：
     全局熄屏时 disabled，显示“系统已全局息屏：请先按电源键唤醒后再切换”；CLI/root
     helper 也会拒绝并在需要时提醒。
- 改为**目标态**模板 unit：`op9r-internal-panel@off.service` / `@on.service`，不再盲 toggle；
  polkit 只允许 river(1001) 启动这两个 unit 和旧 toggle unit。
  实测切换 `bl_power 0→4→0` 两次成功，期间 DP-1 保持 On/connected；GTK app 启动保持运行。
  当前状态保留 bl_power=0（内屏亮）。


## 15:06 实时 FPS HUD 与 V 键切换垂直同步

- vk4k-test 新增屏幕叠加 HUD：用同一实例化立方体网格拼出七段数码管，左上角显示
  `FPS xxx  SYNC ON/OFF`，每 0.5 s 刷新；单独无深度测试的 HUD pipeline，使用 identity
  clip-space 矩阵；不增加新 buffer 或依赖（MAX_INSTANCES 64→256）。
- 按 **V** 在 FIFO（垂直同步 ON）与 MAILBOX（垂直同步 OFF）间切换；切换时重建
  swapchain（保留设备、队列、timeline semaphore），并重新读取实际 present mode。
  窗口标题含 `[ESC 退出 | V 垂直同步]`。
- 实测（原生 Wayland 4K，uinput 注入 V 两次）：`present mode: FIFO (vsync on)` →
  `vsync toggle: present mode = MAILBOX (OFF)`，打印 FPS 从约 57 升到 155；第二次 V
  回到 `FIFO (ON)`；无崩溃，RESULT `3840x2160 frames=1111 seconds=10.02`。


## 15:18 修正 HUD 镜像并简化文字

- 用户反馈帧率文字反了/镜像。原因是 Vulkan NDC 的 Y 方向向下，而 HUD 之前用
  identity clip-space 矩阵、3D 投影也未翻转 Y。现 `make_viewproj` 改为 `proj[5] = -f`，
  HUD push matrix 设 `m[5] = -1`，3D 场景和 HUD 都上下方向正确。
- HUD 简化成 `FPS 60  V ON` / `FPS 60  V OFF`（只保留 FPS、V 与 ON/OFF），去掉
  SYNC 字样；V 的七段字模 = 0x3E。仍每 0.5s 刷新；重新编译、安装并 smoke test rc=0。
