# Ubuntu 26.04.1 → 26.10 + GNOME 51 迁移记录（2026-12-24）

状态：**迁移完成，实机运行中**；**GNOME 51 外接 USB-C 4K60 已获用户目视确认。**
设备：OnePlus 9R / lemonades，内核仍是自定义 **v110**（7.3.10-lemonades-bringup），
not Ubuntu generic kernel。

## 结果摘要

- OS：**Ubuntu 26.10 (stonking)**（从 26.04.1 LTS 升级）。
- 桌面：**GNOME Shell 51.0-2ubuntu3**、Ubuntu session 51.0、GDM **51.0-0ubuntu1.3**、
  gnome-control-center 51.0、gnome-settings-daemon 51.0。使用 Wayland。
- `ubuntu-desktop-minimal` 1.577（**没有安装完整版 ubuntu-desktop**）；对最小栈的
  14 个核心包执行了 `apt-get install --reinstall`。
- **Phosh 已彻底移除**：purge phoc/phosh/phosh-common/phosh-mobile-settings/
  phosh-osk-stevia/phosh-tour/xdg-desktop-portal-phosh + pfs-common；旧 `phosh` 用户删除，
  /etc/phosh drop-in / user state 清掉，无 phoc/phosh 进程。
- 新建 **river** 账户（uid1001，home `/home/river`，密码由用户指定，不写文档），
  已加入 sudo/adm/audio/video/render/input/netdev/plugdev。
- GDM 配置 `/etc/gdm3/custom.conf`（旧文件备份 `/root/gdm-custom.conf.pre-gnome`）：

  ```ini
  [daemon]
  AutomaticLoginEnable = true
  AutomaticLogin = river
  WaylandEnable = true
  ```

  即重启后自动登录 river 到 GNOME Wayland session（`--session=ubuntu`）。
- `getty@tty1` 已停用；`default.target = graphical.target`；gdm3 已是 display-manager。
- 重启实测：gdm3 active、graphical.target active、gnome-shell 51（`--mode=ubuntu`）、
  Xwayland、gnome-session `--session=ubuntu` 均以 river 运行；
  WiFi ttslow5G 与有线网卡都自动 connected。

## 升级/恢复经历（供新会话参考）

1. `Prompt=lts` 时 `do-release-upgrade -c` 不给非 LTS；改
   `/etc/update-manager/release-upgrades` 的 `Prompt=normal` 后确认 26.10 可用。
2. 先 `apt-get full-upgrade` 升级 7 个 libc/locales 包，系统提示**需重启再升级**。
   重启后 `do-release-upgrade -f DistUpgradeViewNonInteractive` 在 detached systemd unit
   (`op9r-upgrade-2610-step2`) 中跑；下载约 3.3GB（WiFi 较慢，约 25 分钟）。
3. 升级进行中曾出现 `do-release-upgrade` 的 dpkg postinst errors **exit status 73**。
   表面原因多样（uuid-runtime、tpm-udev、cryptsetup-bin、udisks2、apport、
   speech-dispatcher、multipath-tools、network-manager-openvpn、fwupd…）。
   进一步日志显示：
   - `systemctl reload dbus` / `dbus-broker.service reload` job 长时间 running，每次
     90s timeout。升级期间旧 `dbus-daemon` 仍在跑、新 `dbus-broker.service` enabled，
     日志明说“replacing dbus-daemon with dbus-broker requires a reboot”。在 dpkg 卡住时
     可 `systemctl cancel <jobid>` 只取消该 reload job，让 dpkg 继续（不影响 SSH/dbus）。
   - 更根本的原因：**`/`、`/etc`、`/usr`、`/usr/lib` 的 owner 是 phosh:phosh 777**
     （`/etc` 内另有 hosts/hostname/fstab、ssh、NetworkManager、systemd 等约11项
     non-root）。systemd 261 的 safe path canonicalization 报
     `Detected unsafe path transition / (owned by phosh) → /run (owned by root) ...`，
     导致所有使用 systemd 的 postinst exit73。
   - **修复**：定向 `chown root:root / /etc /usr /usr/lib`，`find /etc -not -user root`
     的 11 项也 chown root；目录 chmod 755，hosts/hostname/fstab chmod644。
     **不要 chown -R /**（会破坏用户文件/permissions）。修复后 37 个未配置包一路
     重新配置成功，随后 `dpkg --audit = 0`。
   - flash-kernel/dracut 在 `dpkg --configure -a` 中报
     `Unsupported platform 'OnePlus 9R (lemonades)'`；写
     `/etc/flash-kernel/machine = linux,dummy-virt`（DB 中无 DTB 的 QEMU arm64 条目）
     后顺利通过。我们不用 flash-kernel 启动。
   - 中途有 apt/dracut 为 Ubuntu 通用内核 `7.3.0-23-generic` 生成 initrd，耗时数分钟；
     这**不是我们的启动内核**。v110 boot（Image+initramfs-v43+DTB）未被改动。
4. 修复后 `dpkg --audit` 干净、`apt-get -f install -s` 0 变更；已对 GNOME 最小栈
   `--reinstall`，rc=0。`do-release-upgrade` 的 unit 最终仍显示 failed（因为首次失败），
   但所有包配置已补齐，功能正常。

## 外部显示器（GNOME 51）目前证据

- 在 26.10 + GNOME 51 的一次启动中（uptime≈62s），用户插上了显示器：
  - tcpm log：`AMS DFP_TO_UFP_ENTER_MODE`、structured VDMs 成功（DP altmode）
  - gnome-shell / DING 日志在 21:09:43 显示 `Primary screen is 1`（外接屏成为 primary）；
    之后 21:09:55、21:10:02 又切回 0，可能用户反复插拔
  - 约 uptime 167.8s `VBUS off → SNK_UNATTACHED`；检查时 DP-1 已 disconnected
- **最终验证 2026-12-24 21:12（uptime 317.63s）**：用户目视确认显示器 4K60 正常。
  自动快照显示 `card0-DP-1 connected/enabled`，Type-C `[host] device` +
  `source [sink]` + orientation normal；Mutter DisplayConfig 中
  `DP-1 ViewSonic VG2781-4K` 的 `3840x2160@60.000` 为 `is-current=true`；
  `dp_debug`: rate=540000 (HBR2), num_lanes=4, active 3840x2160, refresh=60,
  pixel_clock=533280kHz, bpp=30。**GNOME 51 + Wayland 已解决原 Phosh 外屏黑屏**。
- 之前 21:09 的一次热插拔曾观察到 `Primary screen is 1`、之后又回 0；现已稳定在
  DP-1 connected/enabled 并正常工作。
- Jets / warnings seen during hotplug：`gnome-shell: JS ERROR: Error: Argument string
  may not be null`（DING desktop icons）与
  `meta_display_get_monitor_in_fullscreen: assertion 'monitor >= 0 && monitor < n_logical_monitors' failed`；
  可能来自热插拔瞬间的 desktop icons extension，并未看到致命 mutter/DRM 错误。
- 下一步：显示器插着 9R 时，读
  `gdbus call --session --dest org.gnome.Mutter.DisplayConfig --object-path
   /org/gnome/Mutter/DisplayConfig --method org.gnome.Mutter.DisplayConfig.GetCurrentState`
  （river, `XDG_RUNTIME_DIR=/run/user/1001`, `DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1001/bus`）
  看 DP-1 是否 connected/enabled、3840x2160@60、scale；并用 gnome-screenshot/grim 或用户目视确认。
  注意 v110 的 sink PDO 仅 5V/3A（27W 未恢复）。

## 保留/待办

- v110 内核/启动镜像未变；v104/v97/v68/v55 回滚镜像仍在 artifacts。
- `/etc/gdm3/custom.conf` 的 autologin river 为当前行为；若要手动登录 screen，改
  `AutomaticLoginEnable=false`。
- Ubuntu generic kernel 7.3.0-23/7.0.0-48 及 headers 仍安装（未用作启动）；如需清理可
  后置 `apt` remove，但先确认不再需要 flash-kernel/dracut 配置；`/etc/flash-kernel/machine`
  当前 `linux,dummy-virt`。
- 继续检查 GNOME 外接 4K60 的实际显示；之后回到 PD 27W 恢复（见
  `docs/y700-pd27w-research.md`）。
