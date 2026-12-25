# 系统优化：Y700 方法、静态 C init 与启动基线（2026-12-25）

参考 Y700 的 [boot-optimization.md](D:/GitHub/Y700/docs/boot-optimization.md) 与
`kernel/initramfs/init.c`。本页只记录**系统/启动/initramfs** 优化；驱动功能与
优先级见 [docs/driver-roadmap.md](driver-roadmap.md)。

**状态：2026-12-25 07:57 用户授权后，v148 static-init 已写入 `/dev/sde11` 并
真机启动验证；S2/S3 已采单次基线并执行服务裁剪。** 结果与证据见
[docs/status.md](status.md) 顶部（08:24/08:45 段）。S1/S2/S3 已按“已完成/已验证”
记录；#13/#14/#15 也已在 08:45 通过，08:52 #2/#8 通过（PWR-05 用 170s 校准→
180.629s，物理电源键与 s2idle 唤醒见 status；仅剩 #7/#10–#12）。

## 1. 已落地（后经真机验证）

### 1.1 静态 C 的 `/init` 取代 BusyBox + shell

| 项 | 旧（v147 的 initramfs-v44） | 新（v148 候选 initramfs-v45） |
| --- | --- | --- |
| PID 1 的 `/init` | 1,601 B BusyBox shell 脚本 `initramfs/bringup-init` | **532,328 B static aarch64 ELF** `initramfs/init.c` |
| BusyBox | `/bin/busybox` 1,981,032 B + `/bin/sh` 符号链接 | **无**（整个 `bin/` 移除） |
| 压缩大小 | 10,531,719 B | **9,755,055 B**（-776,664 B，-7.4%） |
| 未压缩大小 | 22,862,848 B | **21,412,352 B**（-1,450,496 B） |
| cpio 条目 | 52 | 49 |
| 固件 | 33 个文件 | **逐字节相同**（只删 BusyBox；ADSP/WiFi/BT/GPU/tfa98xx 保留） |
| SHA-256 | `da51f02b2c8ab4d7b90c064acdd76a1d992fd03c9bfa6c7a941a1fa24bb5e19f` | `5a1ee16fd0aff5e45d19a3388fcfed3cb155acb39781510aeb86559535823018` |

静态 `/init` 做且只做首阶段启动（与旧 shell 脚本等价，并参考 Y700 的结构）：

1. 挂 `devtmpfs` → `/dev`（先挂，以便后续错误可写 `/dev/kmsg`）、`proc`、`sysfs`、
   tmpfs → `/run`，并尝试挂 `devpts` → `/dev/pts`（可选）。
2. 等 `/dev/sda14`（9R 的 UFS userdata ext4 根）出现，最多约 10 秒一轮，循环重试。
3. `mount("/dev/sda14", "/sysroot", "ext4", MS_NOATIME, NULL)`；确认
   `/sysroot/usr/lib/systemd/systemd` 可执行，否则卸载重试。
4. 将 `/dev`、`/proc`、`/sys`、`/run` 用 `MS_MOVE` 移入 `/sysroot`。
5. `chdir("/sysroot")` → `mount(".", "/", MS_MOVE)` → `chroot(".")` →
   `execve("/usr/lib/systemd/systemd", ...)`（与 Y700 相同的第一阶段方案）。

这不是替换整个 systemd：和 Y700 一样，只替换 **initramfs 第一阶段的 PID 1**，
之后仍由主 rootfs 的 systemd 接管理服务、GNOME 与用户会话。

**不做的事**：不打开/写任何块设备节点（只 `mount` 根分区）、不等待 USB/网络/UDC、
不开交互 shell、不启动 telnetd/udhcpd、不改任何电压/时钟/GPIO/DTS/config。
日志与旧脚本一致：`<6>LEMONADES-BOOT: ...` 到 `/dev/kmsg`，并原样
`LEMONADES-BOOT: ...` 到 `/dev/tty0`，屏幕能看到进度。
失败就写日志并 `sleep`，不会 exit 触发 kernel panic。

源码：`initramfs/init.c`（GPL-2.0-only）。
构建脚本：`scripts/wsl/build-initramfs.sh` 现在用
`aarch64-linux-gnu-gcc -static -Os -s -Wall -Wextra -Werror` 编译成
`/home/river/op9r/initramfs-stage/init`；不再安装 BusyBox，也不再需要
`INIT_SCRIPT`。固件默认优先取 `artifacts/initramfs-firmware`（完整 9R 集，33 个
文件，解压后约 20 MiB），并总是合并仓库跟踪的
`rootfs/overlay/usr/lib/firmware/tfa98xx.cnt`。这是为了可复现，**不是**删固件：
ADSP（音频）、ath11k/BT、GPU 与 tfa98xx 都被 built-in 驱动在 switch_root 前请求，
本次没有删任何一个。旧的 `initramfs/bringup-init`、`initramfs/boot-ubuntu-init`
仍是历史文本，保留但不再由构建脚本安装。

### 1.2 本地与真机验证结果

- 新 `/init`：`ELF 64-bit LSB executable, ARM aarch64, statically linked, stripped`；
  `readelf -l` 无 `INTERP`；532,328 B。
- 新 initramfs：49 entries、**无 `busybox`/`bin/`**；与 v44 的 firmware 树
  `diff -r` 零差异；仅多了 `/sysroot` 目录、少了旧 `/newroot`、`bin`。
- 候选 `artifacts/bringup-v148/boot-v148-static-init.img`：28,508,160 B，
  SHA-256 `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`。
  与 v147 的 boot 解包对比：**kernel、DTB、cmdline 完全相同**，ramdisk 是
  initramfs-v45；这是单变量候选（只换 initramfs）。
- 构建命令（WSL）：
  ```sh
  cd /mnt/d/GitHub/OnePlus9R
  OUT=/home/river/op9r/out/initramfs-v45-static-init.cpio.gz \
    bash scripts/wsl/build-initramfs.sh
  ```
- 打包是本地 `pack_boot_v2.py`；07:57 前未写入；之后按用户当次授权写入
  `/dev/sde11`（写前 prefix `cda67…`、写后 prefix `dc831c…` 回读一致）并启动：
  `dmesg` 有 `[1.772525] LEMONADES-BOOT: mounting /dev/sda14 on /sysroot` →
  `[1.820827] … switching to systemd`；systemd running、GDM active；WiFi SSH 正常。
  回滚 `/root/boot-v147.img`。启动结果见 §2.4。

## 2. 真机验证（2026-12-25 08:24 已执行）

### 2.1 刷写前的授权信息（07:57 已按此授权执行）

- 目标分区：`/dev/sde11`（boot，唯一允许试的 boot 分区）。
- 候选：`artifacts/bringup-v148/boot-v148-static-init.img`，28,508,160 B，
  SHA-256 `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`。
- 变量：只换 initramfs 的 PID 1（BusyBox 脚本 → static C `/init`）；kernel、DTB、
  cmdline、rootfs、firmware 均与 v147 相同。
- 回滚：`/root/boot-v147.img`（v147，`cda67f0ed1b77f083365f60bdafa0912fff94b207e96f81a2e7101c5ad71526f`，
  29,286,400 B），写回 `/dev/sde11` 并回读校验。
- 风险：新 `/init` 尚未在这台 9R 上启动过；若没有先挂上 `/sysroot` 或没有 exec
  systemd，会停在 initramfs（无 shell；屏幕/tty0 与 kmsg 有
  `LEMONADES-BOOT` 日志），需要回滚 boot。硬件参数没有改变。

### 2.2 首次启动检查清单

1. 屏幕/tty0 看到 `LEMONADES-BOOT: mounting /dev/sda14 on /sysroot` →
   `switching to systemd`；`/dev/kmsg` 同样带 `<6>LEMONADES-BOOT:`。
2. 进 GDM 并手动登录 `river`；`systemctl is-system-running` =
   `running`/`degraded` 时查 `--failed`，对比 v147。
3. 快速回归必测：24-bit 音频（GNOME 声道测试/`pw-play`）、WiFi 重连、BT `hci0`、
   GPU/Turnip、4K60 外接（按既有 v147 路径）、充电 15W/27W 不回归。
4. 采集：`systemd-analyze time`、`systemd-analyze blame`、`systemd-analyze
   critical-chain graphical.target`、`systemctl --failed`、`journalctl -b -p err`。
5. 若需进一步测启动，记录 `dmesg -T` 的 LEMONADES 行与 kernel 时间戳；不要用
   旧的历史数当当前基线。

如果发现 `/init` 的 mount/exec 路径有问题：按上面回滚到 `/root/boot-v147.img`，
先保全串口/屏幕日志，再改 C 代码重打包；不要反复写。

### 2.3 启动基线采集内容（08:24 已采单次）

- 设备上可先跑（只读、不改硬件）：
  `bash scripts/collect-boot-baseline.sh /tmp/op9r-boot-baseline-$(date +%s)`
  把 `/tmp/...` 的输出拉回 ignored `artifacts/`。脚本包含 `systemd-analyze
  time/blame/critical-chain graphical.target`、failed/running/enabled unit、
  timers、memory/top、journal err/warn；日志可能含本机网络名/MAC，**不入库**。
- 基线：v147（`scripts/wsl/build-initramfs.sh` 旧 v44）与 v148 候选，各至少
  3 次冷启动；记录 `systemd-analyze time` 的 kernel/userspace，和
  `critical-chain graphical.target` 的末段。
- 服务：`systemctl list-unit-files --state=enabled`、`list-units --type=service
  --state=running`、failed units、`journalctl -b -p warning` 前 30 条。
- 资源：`free -m`（开机 1/5/30s）、`ps -eo rss,comm --sort=-rss | head`、
  `systemd-cgls` 的前几层；对比 GNOME 登录前后。不要只看 systemd 总时间。
- `/proc/1/exe` 在切换后应指向 systemd；`/init` 的 static 属性用 `file`
  验证候选本身（已做）。

### 2.4 2026-12-25 08:24 单次基线结果

- v147 baseline：kernel 1.722s + userspace 3.377s = 5.099s；failed
  geoclue（1m30 级）、upki-fetch（30s）；enabled 63 / running 26 / system timers 3。
- v148 static init 后、S3 前：1.834 + 3.411 = 5.246s。
- 最终（S3 + 用户态清理后新 boot）：**1.453 + 3.643 = 5.096s**，graphical.target
  3.636s；failed 0；enabled **51** / running **24** / system timers **1**；登录后
  used 2026→**1920 MB**（available 5419→5525 MB）。
- **总启动时间没有显著改善（波动范围）**。明确收益是去掉 2 个失败的长超时服务、
  mask/disable 一批 unit/timer（细节见 docs/status.md）；**未动 NetworkManager、
  netplan-configure、ssh**（WiFi 连接只在 `/etc/netplan/90-NM-*.yaml`）。
  系统 timers 剩 `systemd-tmpfiles-clean.timer`；用户 timers 3 个被 mask；
  7 个非必要 autostart 隐藏、snapd*/web-search 扩展禁用。
- 单次快照不是统计平均；仍需多 boot 复测才能给统计结论。启动/内存读数由
  `scripts/collect-boot-baseline.sh` 与 `/root/s2-snapshot.sh` 采集，原始文本在
  ignored `artifacts/baseline/`。

## 3. 参考 Y700 的候选人表（不能盲抄）

| Y700 做法 | 9R v147 现状（已读证据） | 本轮/下一步 |
| --- | --- | --- |
| 静态 C init，去掉 BusyBox + 调试 gadget/telnetd/udhcpd | initramfs-v44 是 BusyBox 1,981,032 B + 1,601 B shell 脚本 | **本轮 S1 已本地构建** static `/init`；待真机 |
| mask `systemd-networkd-wait-online` / `NetworkManager-wait-online` | `scripts/phosh/guest-finalize-rootfs.sh` disable 了这两个；当前 GNOME 设备状态需读回确认 | S2 先读 `systemctl is-enabled`；仅确认被启用才禁用 |
| 去掉 `systemd-user-sessions` 对 network/remote-fs 的排序、禁用 open-iscsi/iscsid | open-iscsi/iscsid 在 finalize 脚本的 disable 列表；9R 没有记录 user-sessions 覆盖 | 先测 `critical-chain` 再决定；不要盲抄 |
| 关掉未用 adsp/cdsp/slpi/venus/camss/pcie 节点/固件 | 9R **需要 ADSP（音频）和 PCIe（WiFi）**；camera/venus/slpi 本来没启用，SLPI/venus 固件没有放 initramfs | 不照抄；保留 ADSP/PCIe/GPU/BT 固件。视频解码是 #7，传感器 #10–12，另做 |
| 去掉 `clk_ignore_unused`/`regulator_ignore_unused`/`pd_ignore_unused` | v48b 已移除；从 v147 boot header 读的 cmdline 无这些 flag | 已完成，无需改 |
| `CONFIG_INTERCONNECT_QCOM_OSM_L3=y`（cpufreq-hw） | v40 已完成；policy0/4/7 出现 | 已完成 |
| `CONFIG_LOGO=n` + `logo.nologo` | 9R v42 已做；v147 cmdline 含 `logo.nologo`、config 关闭 LOGO | 已完成 |
| 禁用 cups/avahi/sssd/lvm2/kdump 等；GNOME autostart/extension 裁剪 | v44 已禁用一批服务（文档有记录），但 GNOME 51 迁移后没有新的 unit/内存基线 | S2/S3 按实测重新列；**不能禁用 9R 的 NetworkManager（WiFi/有线要靠它）** |
| `loginctl enable-linger` 提前 user@1000（Y700 是自动登录桌面） | 9R 的 GDM 自动登录关闭，手动登录 `river`；linger 可能增加后台开销 | 先测 GDM→登录→GNOME 注册；无数据不要开启 |
| GNOME `idle-delay`/lock/suspend、logind 电源键 | 9R 的 #13/#15 08:24 已 GNOME 51 部分实测；PWR-05 及物理电源键待确认（见 status 顶部） | 与 #13/#15 一起做，不在启动优化里盲改 |

## 4. 资源开销的边界

- 本次可量化的收益：initramfs 压缩体积 **-776,664 B（-7.4%）**、未压缩
  **-1,450,496 B**，以及少一个 BusyBox 进程和 shell（运行期内存没有测，不编数字）。
- 复现的固件约 20 MiB 未压缩，占 initramfs 绝大多数；其中 ADSP 固件 tens of MiB
  级别是音频必需的，不能为好看尺寸而删；要再瘦身需先有每个驱动加载路径的实测。
- 内核参数/硬件数值零改动；没有为了启动速度关温控/降频/删驱动。
- 服务裁剪（S3）须在 v147 基线上先采集后做，改动要有 before/after 数字、失败单元
  对比和回滚方法；不把“`systemd-analyze` 总时间变差但桌面更快”误写成变慢
  （Y700 的 linger 就有这个代价）。
