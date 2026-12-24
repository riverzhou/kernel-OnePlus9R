# GNOME 51 冷启动黑屏：Mutter primary plane 所有权修复

日期：2026-12-24（Asia/Shanghai）
状态：**已实机修复并跨多次重启验证**。
相关：`docs/status.md`、`docs/pd27w-dp4k60.md`、`docs/upgrade-ubuntu-2610-gnome51.md`。

## 现象

外接显示器在**开机前已接在 9R 的 USB-C 上**时，GDM/GNOME 51 能启动，内核 DP 链路也已
connected（HBR2、4 lanes），但：

- 内屏、外屏都可能停在旧的 fbcon 画面或全黑，桌面/ dock 不出来；用户看到屏幕最后
  一行仍是旧控制台里的 `phosh` 字样（旧 fbcon framebuffer 残留）。
- `dp_debug` 仍是 `active=1024x768`、75Hz；Mutter DisplayConfig 却报
  `3840x2160@60.000 is-current=true`。
- `journalctl -b _COMM=gnome-shell` 反复：

  ```
  gnome-shell: Page flip failed: drmModeAtomicCommit: 无效的参数
  ```

- 打开 `drm.debug=0x1ff` 后，失败的原子提交在 DRM core 而不是 msm 驱动：

  ```
  [drm:drm_atomic_plane_check] [PLANE:52:plane-1] switching CRTC directly
  [drm:drm_atomic_check_only] [PLANE:52:plane-1] atomic core check failed
  ```

  同时看到另一个 primary plane 在反方向切换（plane-0 ↔ plane-1 / crtc-0 ↔ crtc-1）。

这与 GNOME/Mutter 的已知问题一致：
[mutter#4399](https://gitlab.gnome.org/GNOME/mutter/-/work_items/4399)、
[mutter#5253](https://gitlab.gnome.org/GNOME/mutter/-/work_items/5253)。
Mutter 启动时按 plane 列表顺序给 CRTC 分配 primary plane；若 fbdev emulation
已把两个 primary plane 绑到相反的 CRTC，Mutter 的第一笔 atomic commit 会试图直接
把仍活跃的 plane 从一个 CRTC 挪到另一个。DRM core 的
`drm_atomic_plane_check()` 对 `plane_switching_crtc()` 返回 `-EINVAL`，且 Mutter
不会在这些失败后重试一次完整 modeset，所以会话永久卡住。

**这不是 v111 PD 改动引入的**：回滚 v110（只公告 5V/3A）冷启动仍复现；
之前认为 v110 “4K60 已验证” 的那次是外接热插拔路径，冷启动没有覆盖。
`systemctl restart gdm3` 在自动登录开启时也不能解决；登录后 `Page flip` 仍持续。

## 处理

### 1. 关闭 GDM 自动登录（用户要求，也用于缓解冷启动问题）

`/etc/gdm3/custom.conf` 当前：

```
[daemon]
AutomaticLoginEnable = false
#AutomaticLogin = river
WaylandEnable = true
```

备份：`/etc/gdm3/custom.conf.bak-v111`（自动登录开启时的原文件）。
关闭后 GDM greeter 能正常建立 3840x2160@60；用户手动输入密码登录也能解锁
keyring（Chrome 不再每次要求密码）。自动登录关闭后，greeter 的 `dp_debug`
是 4K，但**未修 Mutter 前用户会话的第一笔提交仍会失败**。

### 2. 给 Mutter 51 加上游 MR !5055

上游补丁：
[mutter!5055 “backends/native: Preserve kernel plane ownership on startup”](https://gitlab.gnome.org/GNOME/mutter/-/merge_requests/5055)，
patch 保存在 `patches/mutter-51-mr5055-plane-ownership.patch`
（commit `09ba03540e0a318c0015deba536a7f6fbe12c7bd`）。

做法（设备本机 Ubuntu 26.10，Mutter 源包 `51.0-1ubuntu3`）：

1. 临时添加 `deb-src http://archive.ubuntu.com/ubuntu stonking main restricted universe multiverse`，
   `apt-get update`，在 `/root/mutter-src` 解出 `mutter=51.0-1ubuntu3` 源码。
2. 在源码树 `patch -p1 < mutter-51-mr5055-plane-ownership.patch`（顺利应用）；
   把 Debian changelog 的版本改为 `51.0-1ubuntu3+op9r1`，仅用于区分本机本地包。
3. `apt-get build-dep -y mutter` 后，
   `DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -uc -us -j8`；
   构建产物在 `/root/mutter-src/*.deb`。
4. 备份原库
   `/usr/lib/aarch64-linux-gnu/libmutter-51.so.0.0.0` 到
   `/root/mutter-backup/libmutter-51.so.0.0.0.upstream`；
   安装本地包 `libmutter-51-0_51.0-1ubuntu3+op9r1_arm64.deb`，**同时安装配套的
   `gir1.2-mutter-51_51.0-1ubuntu3+op9r1_arm64.deb`**，重启 GDM。
   （只装 libmutter 不装 gir 会留下依赖损坏：stock `gir1.2-mutter-51
   51.0-1ubuntu3` 仍要求 `libmutter-51-0 (= 51.0-1ubuntu3)`，而实际安装的是
   `+op9r1`；`apt-get check` 失败，GNOME 右上角会出现“安装包损坏/要求更新”的
   指示。2026-12-25 的实际情况与修复见下文“APT 依赖损坏的修复”。）

补丁的核心：`MetaKmsPlane` 记录创建时的 `drm_plane->crtc_id`；
`find_unassigned_plane()` 重用同一 CRTC 的活跃 primary plane、跳过仍活跃于
另一 CRTC 的 plane，避免第一笔提交做非法“直接换 CRTC”。

## 验证

- `dpkg-query -W libmutter-51-0` → `51.0-1ubuntu3+op9r1`。
- `dpkg-query -W gir1.2-mutter-51` → `51.0-1ubuntu3+op9r1`（只有两包版本一致时
  `apt-get check` 才不报未满足依赖）。本地 gir 与 stock gir 的 4 个 typelib
  SHA-256 相同，安装它只修正版本元数据、不改变运行内容。
- 关闭自动登录后多次冷启动/重启，GDM greeter 都以 3840x2160@60 显示；
  手动登录后用户 `gnome-shell` 可在内屏和外屏正常渲染、dock 出现。
- 登录后 `journalctl -b _COMM=gnome-shell | grep -c "Page flip failed"` = **0**
  （补丁前同一启动计数 150–830+，持续增长）。
- `dp_debug`: `rate=540000`, `num_lanes=4`, `active=3840x2160`, refresh=60,
  pixel clock=533280kHz；Mutter DisplayConfig: `3840x2160@60.000 is-current=true`。
- 最初失败会话最后一条 `Page flip failed` 在旧进程时间；改补丁后退回 GDM
  重启和用户登录均无新错误。`dmesg -l err,warn` 仍有旧已知的
  `typec_displayport ... -71` 和显示器 hub 的 `usb1-port1 connect-debounce failed`，
  与本 bug 无关。

## 回滚

- 原库备份：`/root/mutter-backup/libmutter-51.so.0.0.0.upstream`；
  恢复后重启 `gdm3` 即可。也可用 apt 降级到原 Ubuntu 版本
  `libmutter-51-0=51.0-1ubuntu3` 和 `gir1.2-mutter-51=51.0-1ubuntu3`
  （`--allow-downgrades`），**两包要同时降级**，否则同样会报错。
- 源码与本地 deb 留在 `/root/mutter-src/`（含备份）。
- 自动登录若要恢复，可把 `AutomaticLoginEnable` 改回 `true` 并恢复
  `AutomaticLogin = river`；**不建议**，因为用户要求关闭，而且自动登录不是
  此 bug 的修复，必须配合 Mutter 补丁。

## 后续维护

这是本地用户态修复，不是内核补丁。apt 不会自动把 `51.0-1ubuntu3+op9r1`
降回 51.0-1ubuntu3；但若以后从 archive 升级到新版本且上游尚未包含修复，
`libmutter-51-0` 会被替换并可能重新出现冷启动问题。升级 GNOME 后要重跑
“接显示器冷启动 → GDM → 手动登录 → 检查 Page flip 与 4K 模式”的验证；
若复发，重新将 MR !5055 对应的 plane ownership 逻辑移植到新版本。

## APT 依赖损坏的修复（2026-12-25）

**症状**：GNOME 右上角出现“安装包损坏/要求更新”的指示；`dpkg --audit` 无半安装包，
但 `apt-get check` 报：

```text
gir1.2-mutter-51 : 依赖: libmutter-51-0 (= 51.0-1ubuntu3) 但是 51.0-1ubuntu3+op9r1 已经安装
```

**原因**：本地 mutter 构建产物齐全（`/root/mutter-src/` 有
`gir1.2-mutter-51_51.0-1ubuntu3+op9r1_arm64.deb`），但之前只 `dpkg -i` 了
`libmutter-51-0`，没装配套 gir；这不是 MR !5055 补丁破坏了 mutter，而是包版本
关系不一致，update-notifier/APT 把系统标成 broken。

**修复（已执行）**：确认本地 gir 的 4 个 typelib 与 stock 文件 SHA-256 完全相同后：

```sh
dpkg -i /root/mutter-src/gir1.2-mutter-51_51.0-1ubuntu3+op9r1_arm64.deb
apt-get check                 # 返回0
dpkg --audit                  # 无输出
apt-get -s upgrade            # 0 个待升级
```

`apt-get install` 当时会被已有的 broken 状态先拦住，所以用 `dpkg -i` 装配套包；
装完 `apt-get check` 返回0。之后以 river 重启 `update-notifier` 刷新顶栏
（`pkill -u river -x update-notifier`，再用
`XDG_RUNTIME_DIR=/run/user/1001 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/bus
update-notifier --force &` 启动；`/var/lib/update-notifier/updates-available`
显示 0 个更新）。修复不需要回退 Mutter 补丁，也不需要重启 GDM/内核。
