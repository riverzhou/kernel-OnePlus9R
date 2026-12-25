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
