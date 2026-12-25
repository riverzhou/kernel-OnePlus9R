# OnePlus 9R（lemonades）移植工程协作指南

本仓库是 **OnePlus 9R / OnePlus9R（代号 `lemonades`，国行 `LE2100`，SM8250-AC / Snapdragon 870）**
运行主线 Linux、Ubuntu 与 GNOME 的移植工程。与用户默认使用简体中文。
时间基准：2026-12-25（Asia/Shanghai）。

当前桌面是 **Ubuntu 26.10 + GNOME 51 / GDM Wayland**；Phosh 已全部移除。历史阶段的
Ubuntu 26.04 + Phosh 记录只保留在文档和旧提交中。

## 0. 最高原则：绝对不能把硬件搞坏

> **硬件安全高于启动进度、功能完整性和任何“先试试看”。**
> 任何可能改变硬件电气状态或上电时序的参数，必须逐项由**本机原厂证据**核对后才能进入
> 可运行镜像。核对不了就保持原厂 / bootloader 留下的状态，或者不启用该驱动。

完整红线见 [docs/safety.md](docs/safety.md)。每次改动前必须重读相关章节。以下规则没有例外：

1. **不得从其它机型照搬电压、电流、充电档位、PLL/时钟频率、GPIO 有效电平、复位/上电
   时序、PDO、VBUS、背光、热参数或校准值。** 同 SoC/同家族只能参考驱动写法和结构。
   小米 K40S、联想 Y700、一加 8T 等均不是本机。
2. 参数来源权威序：本机当前槽原厂 DTBO/DTB/ACPI → 精确 605 官方内核源码/配置 →
   本机原厂 vendor/odm 镜像只读配置 → 本机只读实测 → 同型号社区证据 → 其它机型写法。
   跨过前一级必须在文档中写明理由。
3. 每个新增/修改的硬件参数须在提交说明或 `docs/` 记录：本机来源（文件、节点、偏移、
   寄存器、版本、校验值）、原值、单位、状态条件、拟写入值、为什么安全、回滚办法。
   **没有来源的数字不得写入驱动或 DTS。**
4. 任何**新增或扩大**的充电/FCC/FV/ICL/耐压/升压/OTG/PPS/高电压/调节器模式/校准/背光/
   相机/马达/扬声器等大电流路径都必须先单独审计。不得因为既有基线已验证就扩大范围。
   当前基线已审计的充电值见 §1；不得绕过驱动保护、看门狗、温度窗口或 `CHG_EN` 门控。
5. 不得写入 `xbl`、`abl`、`tz`、`hyp`、`devcfg`、`aop`、`modem`、`dsp`、`persist`、
   `fsg`、`modemst*`、`frp`、`metadata`、`super` 等引导/基带/校准分区；不得重新上锁
   Bootloader。只允许对明确审计过的启动分区做可回滚试验。
6. 不猜写寄存器来“探测”硬件。调试优先只读 sysfs/debugfs、dmesg、TCPM ring log 和
   已核对 DTS/驱动。出现发烫、异味、异响、屏幕异常、异常电流或电压，立即断电并停止后续写入。
7. 真机刷写/启动必须让用户明确知道**目标分区、镜像 SHA-256、风险和回滚镜像**，并取得
   当次授权。没有授权只在本地构建/静态检查/文档工作。详细规则见 §5。

## 1. 当前状态（2026-12-25 09:52，v149 SLPI boot；内核 v147 + SLPI/fastrpc）

- **设备**：OnePlus 9R / `lemonades` / LE2100 / SM8250-AC，8GB；Bootloader 解锁，保持解锁。
  精确 605 OTA、官方 605 源码、参数审计、全部失败历史见 [docs/status.md](docs/status.md)。
- **系统**：Ubuntu 26.10（stonking）arm64，`ubuntu-desktop-minimal` 最小栈，GNOME Shell
  `51.0-2ubuntu3`、GDM `51.0-0ubuntu1.3`、Wayland；新用户 `river`。Phosh 与自编译栈已移除。
  **GDM 自动登录已关闭**（`/etc/gdm3/custom.conf` 中 `AutomaticLoginEnable=false`）：
  用户要求手动登录以解锁 keyring，自动登录也会触发 Mutter 冷启动显示问题。**不要重新打开**。
- **内核**：`7.3.10-lemonades-bringup`，**v147 回归基线**。来源是独立 WSL 树
  `/home/river/op9r/linux`（自有 `.git`，分支 `op9r-7.3.10`，基底 v7.3.10
  `ea5adf2e9e93`），**43 个提交，HEAD `9903669b0`**，标签 **`v149-slpi-fastrpc`**
  （SLPI/fastrpc）；v147 回归基线 `bd3d3ba74`（42 提交，标签
  **`v147-audio24-regression-baseline`**，审计 tag `v146-audit-20261225`）；v146 功能点 `8c63ea721`（tag
  `v146-audio-24bit-baseline`，41 提交）。审计只改 config 注释/去重；v147
  按审计 HEAD clean rebuild 后 Image 为 `8c61a11a…`（compile timestamp 改变），
  DTB 与 v146 相同。工作树干净。详见
  [docs/kernel-audit-2026-12-25.md](docs/kernel-audit-2026-12-25.md)。
  补丁导出在 `patches/`：`op9r-7.3.10-bringup-full.patch`（42 提交，SHA
  `a2c105a6…dbfe8b6`）、`op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch`（40 提交，SHA `05b4ba29…b50d17c13`）、
  `v135-audio-speaker.patch`（v120→v135 的 1 提交：TFA9865/原厂容器 + S24 BE +
  3.072MHz BCLK + Q6ASM S16 FE）；`v142-audio-mic.patch`（v135→v142 的 1 提交：
  audio-routing MIC BIAS/vdd-micb + DMIC pinctrl input-enable + VA Capture 1ch）；
  `v146-audio-24bit.patch`（v142→v146 的 5 提交：q6asm V4/V5 + MI2S BE 24/32 +
  capture BE fixup + FE playback S24-only）；`v147-audit-config.patch`（v146→audit
  的1提交 config 注释/去重）；`v149-slpi-fastrpc.patch`（SLPI/fastrpc）；`v120-dp-altmode-dynamic-pd.patch` 仍保留。
  full/display 验证用 **`git am --keep-cr`**（42/40 提交→HEAD diff0），增量链
  v116→HEAD 用 `git am --keep-cr`（10提交→diff0）；**不要用 git apply 验证 mailbox**。
- **当前 boot（v149 SLPI）**：`/dev/sde11` 上 28,508,160 B 的
  `artifacts/bringup-v149/boot-v149-slpi-fastrpc.img`，SHA-256
  `951b4ab9a87eb5edd8921f9bd8e66ccdf6cd00dc0342de3758575b2edece6c8b`；DTB
  `657c9aca…` 新增 fastrpc_mem 8MiB CMA、SDSP/CDSP memory-region、`&slpi`；kernel gz
  与 initramfs-v45 同 v148（Image `8c61a11a…`，initramfs `5a1ee16f…`）。**回滚**
  `/root/boot-v148-static-init.img`（`dc831c…`）；更早 v147 等在。
- **显示/GPU**：MSM DRM + DSI AMB655X 1080x2400 120Hz，S3908 触摸；Adreno 650
  Turnip Vulkan。USB‑C DP Alt Mode 外接 ViewSonic VG2781-4K **4K60**（HBR2
  540000、4 lanes、533.28MHz、bpp30），GNOME 登录后 `Page flip failed`=0。
- **GNOME 冷启动**：外屏开机前就接着时，Mutter 51 的 primary plane 所有权会触发
  DRM core `switching CRTC directly`，导致 `Page flip EINVAL`、双屏空白/dock 不见。
  已有本地 **`libmutter-51-0 51.0-1ubuntu3+op9r1`**（Ubuntu 源码 + 上游 Mutter MR
  !5055），并关闭 GDM 自动登录。**这只改用户态库，不是内核补丁**；升级 GNOME 后要重验。
  过程/回滚：`docs/gnome-coldboot-plane-ownership.md`；补丁
  `patches/mutter-51-mr5055-plane-ownership.patch`；原库备份
  `/root/mutter-backup/libmutter-51.so.0.0.0.upstream`。
- **网络**：ath11k `wlp1s0` 已连接且能自动重连；蓝牙 `hci0` UP RUNNING。MAC 由 DT
  `wifi@0 local-mac-address` 固定（本机工厂 MAC）；不要设置
  `wifi.cloned-mac-address`，它可能与固件 WMI MAC 不一致而 WPA CONN_FAILED。
  NetworkManager 管有线/WiFi，systemd-networkd 已禁用。
- **充电（已审计基线）**：BQ27541（i2c16）+ MP2650（i2c5）。驱动只在 TCPM 报告
  power-sink `POWER_SUPPLY_PROP_ONLINE` 时允许 `CHG_EN`；**不要改回 USB 数据角色门控**，
  DP Alt Mode 是 host+sink。OTG/NIC（host+source）必须保持 CHG_EN=0。
  MP2650 只写 REG00/REG0F 输入限流和 REG02 快充电流（PD: `min(3A,tcpm CURRENT_MAX)`，
  normal 16–45°C 时 FCC 3A；非 PD normal: 官方 605 的输入 2A / FCC 1.1A；加
  `CURRENT_MAX` 钳制），**不写 float 电压(REG04)、校准或任何新电参数**。
- **PD（v120 驱动层动态，最终方案）**：DTS 两组 TCPM capability object：
  `caps-0`=`pd0` 只 **5V/3A=15W**（默认），`caps-1`=`pd1` 是 **5V/3A+9V/3A**；
  connector 有 opt-in `op9r,dp-altmode-low-pd`，`try-power-role="sink"`。
  TCPM 在 VDM discovery 完成后检查 DisplayPort SVID `0xff01`：
  有 DP SVID → `pds[0]`（显示器仅 5V/3A）；无 DP 的纯 PD 源 → `pds[1]`，
  复用 PD 重协商到 9V/3A；`tcpm_reset_port()` 复位 `pds[0]`，保证下次插显示器
  先从 5V 开始。用户态 `op9r-pd-policy` 已从设备删除，源码仅在 ignored artifacts。
  三场景（标准 PD / 4K 显示器 / PC 非 PD）和冷开机均已实测；详见
  [docs/pd-dynamic-pdo.md](docs/pd-dynamic-pdo.md)。
  **不要退回 v116 的“显示器也选 9V/3A”**：v116 实测在 4K60 外屏+内屏负载下 BQ 在
  `+0.14~0.16A` 与 `-0.15~-0.22A` 间反复（icon 绿→白），`hw_charge_enabled=1`、
  `REG14=0`，是 27W 预算问题；v118 固定 5V/3A 后 BQ 持续正向、4K60 稳定。
  **禁止重新公告 12V/2.25A**；
  原厂 605 default-sink-caps 虽列出 12V，但本机请求 12V 会触发 PM8150B Type‑C
  `VBUS_ERROR`，详见 `docs/pd27w-dp4k60.md`。同一显示器在 Y700 上 12V 正常，所以不是
  显示器不支持，是 9R 输入侧问题。PPS、Warp/私有快充未实现。
- **非 PD**：v116 写入的原厂 605 normal 值 2A/1.1A **已在物理 PC 非 PD 5V/3A 口实插
  确认**：usb_type 活动 `[C]`、MP REG00/0F=0x28、REG02=0x16、BQ 持续 Charging。
  普通 USB‑A DCP 标准上限 1.5A；USB‑C 非 PD 可 Rp 3A；PD 5V/3A 是另一档标准合约。
  不要把非 PD 无依据地直接设 3A。
- **音频（v146 扬声器 + 麦克风 + 全链路 24-bit 已通过）**：TFA9874 C0 用
  tfa9865 驱动 + **原厂 605 `tfa98xx.cnt`**（rootfs 与 initramfs 都必须有）；
  Speaker BE S24_LE、tertiary MI2S BCLK 3.072MHz/SD1。v142 的 MIC BIAS
  `audio-routing` 修复保留（MIC BIAS1 On、人声回放清楚）。
  v146 回移 upstream q6asm V4/V5（API0 走 V4，bps24/word24）；正常 PipeWire/UCM
  播放/录音 FE=**S24_3LE** → BE=**S24_LE**（Speaker/Capture 双向同时可用）。
  24-bit `pw-record --format s24` 写出真正的24-bit packed WAV；1kHz回环、
  5次150ms起停用户确认正常，用户再次确认 **GNOME 声道测试正常**。
  v145 为让 PipeWire 播放选 S24_3LE，从 FE playback 格式去掉 S32_LE。
  **剩余**：录音开头约 6–8ms 短促满幅启动瞬态（已细查到采样级）；24-bit只测
  48k；10%在声学回环低于噪声（v135 16-bit梯度10%通过，控制路径未改）。
  听筒=上方TFA9874扬声器（左声道已验证，无独立Earpiece UCM）；用户无USB-C
  耳机/转接头，耳机/外接按“无可用硬件”未测；见
  [docs/audio-24bit-v146.md](docs/audio-24bit-v146.md)、
  [docs/audio-mic-v142.md](docs/audio-mic-v142.md) 与
  [docs/audio-speaker-v135.md](docs/audio-speaker-v135.md)。
  相机、Modem 蜂窝、GPS 后置（未开始）；硬件视频解码 #7 已试验但 PAS/TZ -22
  阻塞；重力/陀螺仪/光线传感器未开始（依赖 OPLUS sensor hub/SLPI）；
  **蓝牙音频 #8 已 08:52 通过（FreeBuds 4E A2DP/sbc 实听）**。
  厂商快充 MCU 未启用。逐项状态见 §1.1。
- **Phosh 已彻底清理（2026-12-24 晚）**：删除遗留的 `op9r-screen-toggle.service`、
  `/usr/local/sbin/op9r-screen-toggle.py` 和 wants 链接；`op9r-firstboot.service`、
  `op9r-audio-early.service` 中的 `Before=phosh.service` 已去掉，描述/注释改成
  GNOME/WirePlumber；`/usr/local/bin/start-gui` 注释改成 GDM。验证过无 phosh
  包/用户/home/unit/配置/进程。不要把 Phosh 时代的触摸 helper 再装回来。
- **已知良性日志**：`typec_displayport ... probe failed error -71`（成功 DP 路径也有）、
  显示器 USB hub 的 `usb1-port1: connect-debounce failed`。不要宣称当前 `dmesg -l
  err,warn` 为 0。

### 1.1 驱动模块路线图（2026-12-25 07:23 用户修订，当前 v147 状态）

> **今日（2026-12-25 07:23）目标**：**相机 / Modem / GPS（#16–#18）后置，不算今天
> 的目标**；今天的目标 = 其余全部（#0–#15）全部达到验收 + 系统优化（参考 Y700，
> 提高启动速度、降低资源开销、静态 C init）。完整拆解/执行顺序/验收见
> [README.md](README.md) 的“今日执行顺序”、[docs/driver-roadmap.md](docs/driver-roadmap.md)
> 的“今日执行队列”与 [docs/system-optimization.md](docs/system-optimization.md)。
> **07:33 用户确认：USB 串口只用于最初内核 bring-up 调试；现在已有网络连接，完全不
> 需要、不列为需求、不回归。**
> 状态口径：✅ 当前 v147 实机已验证；🟡 部分 / 待回归（含只在旧基线验证过）；
> ⬜ 未开始。**没有当前实机证据不得改成 ✅；S1 真机验证（v148）、#13/#14/#15
> 08:45 已通过；#2/#8 08:52 已通过；仅 #7/#10–12 仍未完成。**

| 阶段 | 完成 | 部分 / 待回归 | 未开始 |
| --- | --- | --- | --- |
| 准备阶段 | 0（USB 串口退役，不回归） | — | — |
| 第一阶段 | 1、2、3、4、5（5 仅控制器） | — | — |
| 第二阶段 | 6（有残余）、8、9 | 7（硬件视频解码，PAS/TZ -22 阻塞） | — |
| 第三阶段 | 13（电源键/3 分钟熄屏）、14（CPU 调优）、15（现代休眠） | 10、11、12（SLPI 栈起，无传感器读数） | — |
| 第四阶段 | — | — | 16（相机，后置） |
| 第五阶段 | — | — | 17（modem，后置）、18（GPS，后置） |

逐项缺口（今日目标范围内）：

- #0：boot 日志（`console=tty0`）已验证。**USB 串口只是最初内核 bring-up 的调试
  通道**；现在已有网络连接（SSH），用户 2026-12-25 07:33 明确**不再需要、不回归**。
  v31 起 cmdline 已无 `console=ttyGS0` 不再算缺口，不要把 USB 串口列为待回归/未完成。
- #2 USBHUB/USB3/NIC：**✅ 08:52 通过**。USB-C 接 Genesys Logic 4-port USB2+USB3
  Hub；`lsusb -t` root 10000M→hub 5000M→ASIX AX88179（`cdc_ncm`）1000Mb/s
  + ASMedia ASM1051 USB-SATA（Lenovo SL700 1TB `/dev/sdg`，读64MB OK）；NM
  connected + DHCP + 有线网关 ping OK；typec current data=[host], power=[sink]
  （带电源 Hub = host+sink，`hw_charge_enabled=1` 合法）。
- #8 蓝牙音乐：**✅ 08:52 通过**。HUAWEI FreeBuds 4E 已配对/连接；WirePlumber
  sink 69 `api.bluez5.profile=a2dp-sink`、codec=sbc，默认 sink；`pw-play` 2s
  1kHz 测试音返回0，用户确认耳机实际出声正常。
- #7 硬件视频解码：**🟡 09:15 已审计/做 runtime 试验，阻塞**。live config 有
  MEDIA/VIDEO_QCOM_VENUS/IRIS=m 但 rootfs 原无模块；DT video-codec disabled。
  用临时 overlay 模块把它启用后 Iris/Venus 都能 match，`/dev/video0/1` 能被
  创建，但两者都报 `error -22 initializing firmware`（PAS/TZ SCM）。试上游
  PAS context migration + use_tzmem、旧 Venus 驱动仍 -22；无可用解码。
  09:56 已从只读 modem 分区找到 venus.mdt+bNN 并拼出 946,028 B 的 9R 原厂
  venus.mbn（SHA 4a235988…）；用它重试 old Venus/Iris 仍 -22；K40S 后期日志
  也报同一错误，不是已解方案。试验后已清理 runtime overlay，恢复 WSL 树 clean。详见
  [docs/video-sensor-investigation-2026-12-25.md](docs/video-sensor-investigation-2026-12-25.md)。
- #10 重力感应、#11 陀螺仪、#12 光线传感器：**🟡 09:52 部分（仅底层栈）**。
  v149 已起 `&slpi`+fastrpc_mem+rebind timer、fastrpc client-id 回退，
  hexagonrpcd 0.5（7 补丁）+vendor/ODM config+505 条 persist registry 副本 active，
  `/dev/fastrpc-sdsp` 有；但 ssccli `No 'accel' sensor available`（light 同），
  无 IIO、无读数。详见 [docs/slpi-sensor-bringup-2026-12-25.md](docs/slpi-sensor-bringup-2026-12-25.md)。
  光线传感器仍只允许只读，**不接自动背光**。
- #13 电源键 / 3 分钟熄屏：**✅ 08:45 通过**。15s idle 完整关闭链路
  （bl_power=4/DPMS Off/DSI+display-controller+GPU suspended/PLL 0）；
  `idle-delay` 170s 校准后实测 **180.629s** 关屏（原 180s 设定→190.619s）；
  **物理电源键** 08:33:32 熄屏→亮（saver false/bl 0/dpms On）、08:34:25 亮屏短按→
  熄（saver true/bl 4/dpms Off）；uinput 唤醒 0.405s；suspend_stats 未自动增长。
  新守护 `op9r-powerkey-toggle`（rootfs overlay）负责亮屏短按熄屏；不写
  背光/DRM sysfs。物理按键路径已验证。
- #14 CPU 性能调度：**✅ 08:45 通过（未改调频参数）**：三簇 schedutil；单线程
  cpu7 与 8 核 3s/15s 均达 1.8048/2.4192/3.1872 GHz 峰值（15s 全核热峰 84.1°C）；
  当前 PPD balanced（仅 balanced/power-saver）；s2idle 通过。未做长时热压力。
- #15 现代休眠：**✅ 08:45 通过**：mem_sleep=s2idle；先前 boot RTC 3 轮
  success=3 fail=0；当前 boot 08:39:49 suspend→**物理电源键**唤醒（stats=2/0；
  RTC fallback 仍 pending 145281→非 RTC；`PM: suspend entry`→`exit`；GNOME
  session/显示恢复，此后 idle 熄屏正常）。GNOME Shell 系统菜单 Suspend 动作
  的中文标签已改“休眠”（zh_CN gnome-shell.mo，备份 `/root/gnome-shell.mo.pre-op9r`）；
  `op9r-suspend.desktop` 仍在。idle 不自动 suspend。
- #16–#18 相机/Modem/GPS 按 07:23 要求**后置，不在今天目标**，均未开始；
  应用能打开 ≠ 硬件可用。
- 当前统计：#0–#15 中 **12 项完成（0、1、2、3、4、5、6、8、9、13、14、15）、
  4 项部分/阻塞（7、10、11、12）、0 项未开始**；今天目标还差 4 项。
- 注意：`rootfs/overlay/` 仍保留 Phosh 时代的 `op9r-screen-toggle.*` 与
  `op9r-power-policy.*`（设备上 screen-toggle 已删）；不要把它当作当前 GNOME 51
  已部署/已验证的策略，也不要重装 Phosh helper。

### 1.2 系统优化与静态 C init（2026-12-25 08:24，v148 已刷机验证）

- 用户要求参考 Y700 系统优化：提高启动速度、降低资源开销、用静态 C 的 init。
  参考 [D:/GitHub/Y700/docs/boot-optimization.md](D:/GitHub/Y700/docs/boot-optimization.md)
  与 Y700 `kernel/initramfs/init.c` 的**结构**；9R 设备名/挂载选项用本工程证据。
- **S1 已真机验证**：`initramfs/init.c` 编译成 532,328 B static aarch64 `/init`
  （无 INTERP，无 glibc 动态依赖），替换 BusyBox + shell。它挂 devtmpfs/proc/sysfs/
  tmpfs `/run` → 等 `/dev/sda14` → ext4 `MS_NOATIME` 挂 `/sysroot` → 移伪文件系统
  → `chroot` → `execve("/usr/lib/systemd/systemd")`；不等待 USB/网络、不写块设备。
  `scripts/wsl/build-initramfs.sh` 已改为用 `aarch64-linux-gnu-gcc -static -Os -s
  -Wall -Wextra -Werror` 编译，不再安装 BusyBox；默认把 `artifacts/initramfs-firmware`
  （若有）与 tracked `rootfs/overlay/usr/lib/firmware` 合并，**不要删 ADSP/WiFi/BT/
  GPU/tfa98xx 固件**。
- 产物：initramfs-v45 **9,755,055 B**（v44 10,531,719 B；-776,664 B / -7.4%），
  raw 21,412,352 B（-1,450,496 B），49 entries，无 busybox，firmware 树与 v44
  逐字节相同；SHA `5a1ee16fd0aff5e45d19a3388fcfed3cb155acb39781510aeb86559535823018`。
  候选 boot `artifacts/bringup-v148/boot-v148-static-init.img`：28,508,160 B，
  SHA-256 `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`，
  与 v147 相比**只有 ramdisk 不同**（kernel/DTB/cmdline 相同）。
- **已按 07:57 用户当次授权写入 `/dev/sde11` 并启动验证**：写前 prefix v147
  `cda67…`、写后 prefix `dc831c…` 回读一致；`dmesg` 有 `[1.772525] LEMONADES-BOOT:
  mounting /dev/sda14 on /sysroot` → `[1.820827] … switching to systemd`；
  systemd running、GDM active，WiFi SSH 正常。回滚 `/root/boot-v147.img`。下一次
  新镜像仍须当次授权；检查清单与 Y700 对照见 [docs/system-optimization.md](docs/system-optimization.md)。
- **S2/S3 已完成（单次快照，08:24）**：最终 1.453s kernel + 3.643s userspace =
  5.096s（v147 5.099s，**总时间无显著改善**）；failed 0、enabled 63→51、
  running 26→24、system timers 3→1、登录后 used 2026→1920 MB。mask/disable 了
  geoclue、upki-fetch、udisks2、ModemManager、networkd-dispatcher、lvm2-monitor 等，
  用户 timers 3 个 mask、7 个 autostart 隐藏、禁用 snapd*/web-search 扩展。
  **不能动 NetworkManager/netplan-configure/ssh**（WiFi 连接只在 `/etc/netplan/90-NM-*.yaml`）。
  细节/检索命令/回滚见 [docs/status.md](docs/status.md) 顶部；#13/#15 进展也见该段。

### 1.3 休眠节电需求（2026-12-25 08:45 验收通过）

- **完整需求、验收标准、Y700 对照与验收记录表见
  [docs/requirements.md](docs/requirements.md)（PWR-01–PWR-05）**，是 #13/#15 的细化。
  **08:45 已通过 GNOME 51 实机验收（PWR-01–05）**；v55 的 Phosh 证据只能作
  历史参考。关键细节：180s 设定→190.619s，改为 170s 校准→180.629s；
  物理电源键 idle 唤醒/亮屏熄灭、s2idle 物理唤醒、s2idle 后 idle 正常均已实测。
- **PWR-01**：无任何输入 **180s** → 关闭显示系统：背光 + DPMS/connector/
  display-controller/DSI + GPU 显示链路；**不自动进入 s2idle**。
  **PWR-02**：短按电源键唤醒并恢复显示系统；亮屏短按也可熄屏。
  **PWR-03**：**GNOME 系统菜单有“休眠”选项** → 手动进入现代休眠（s2idle）；
  不得自动 suspend。**PWR-04**：s2idle 下按电源键可唤醒。**PWR-05**：尽量灵敏
  （初始目标：180s→背光灭≤1s；熄屏按键→显示亮≤1s、可交互≤2s；s2idle 按键→
  suspend exit≤1s、可交互≤3s；实测不足要记录并继续优化）。
- Y700 参考：`scripts/y700-screen-toggle.py` 单一熄屏执行器（读 evdev；180s 后
  `org.gnome.ScreenSaver.SetActive(true)`，让 Mutter 真正 DPMS Off；同时关背光；
  任何输入/短按电源键恢复；短按只切屏不 suspend；关闭 GNOME 自动 idle blank/
  suspend，logind Handle*Key=ignore 除长按 poweroff；尊重 GNOME idle inhibitor；
  resume 后强制亮屏并防重复按键）。GNOME 菜单“休眠”= `systemctl suspend` →
  s2idle；Y700 已实机验证电源键唤醒。
- **9R 不能照抄**：背光节点/取值不同（9R 用 `ae94000.dsi.0` 等）、旧 Phosh helper
  已从设备删除（`rootfs/overlay/` 里的 `op9r-screen-toggle.*` 是历史残留，不要启用）；
  不要禁用 panel LAB/IBB 或改电压/电流/时序/时钟（Y700 r4 花屏教训）；不要用
  Mutter DisplayConfig 自动移除内屏（GNOME 51 卡死教训）。
- 实现/验证前先读 `docs/requirements.md` 的“安全边界”和“验收记录”；未实测不得
  写通过。08:45 的 GNOME 51 验收已通过（见 docs/status.md 顶部与
  docs/requirements.md）；170s 校准→180.629s、物理电源键与 s2idle 唤醒均有记录。

## 2. 首先阅读

1. [docs/safety.md](docs/safety.md) — 硬件安全最高原则与审计门槛。
2. [docs/status.md](docs/status.md) — 时间线、证据、失败与回滚（以最新段为准，很多旧段是历史）。
3. [docs/pd27w-dp4k60.md](docs/pd27w-dp4k60.md) — v111→v116 PD/DP 与 12V 硬件根因。
4. [docs/pd-dynamic-pdo.md](docs/pd-dynamic-pdo.md) — **v120 当前方案**：TCPM DP-aware 动态 sink PDO 与三场景/冷开机复测。
5. [docs/gnome-coldboot-plane-ownership.md](docs/gnome-coldboot-plane-ownership.md) — GNOME 冷启动 Mutter 修复。
6. [docs/gnome-auto-internal-off-failure.md](docs/gnome-auto-internal-off-failure.md) — **失败教训**：不要用 DisplayConfig 自动关内屏。
7. [docs/upgrade-ubuntu-2610-gnome51.md](docs/upgrade-ubuntu-2610-gnome51.md) — Ubuntu 26.10/GNOME 51 迁移。
8. [README.md](README.md)、[patches/README.md](patches/README.md)、
   [docs/references.md](docs/references.md)。
9. [docs/audio-speaker-v135.md](docs/audio-speaker-v135.md) — **v135 音频**：
   TFA9874 容器/驱动、S24 BE + 3.072MHz BCLK + S16 FE 配方、已通过项与麦克风失败记录。
10. [docs/audio-mic-v142.md](docs/audio-mic-v142.md) — **v142 麦克风**：MIC BIAS
    audio-routing 根因、PipeWire/UCM 实测、启动瞬态、未验证项。
11. [docs/audio-24bit-v146.md](docs/audio-24bit-v146.md) — **v146 全链路 24-bit**：
    Q6ASM V4/V5 根因、5个提交、实测 FE/BE 格式、24-bit WAV/回环、音量与听感。
12. [docs/kernel-audit-2026-12-25.md](docs/kernel-audit-2026-12-25.md) — **内核补丁/配置审计**：
   修正 stale config/DTS 快照、config 注释/重复 symbol、Windows CRLF 破坏 patch、hash；
   `git am --keep-cr` 复现证据与边界。
13. [docs/v147-regression-baseline.md](docs/v147-regression-baseline.md) — **v147 回归基线**：
    clean rebuild、boot `cda67f0e…`、直连/PipeWire/S16回退/听感回归结果。
14. [docs/system-optimization.md](docs/system-optimization.md) — **系统优化 / 静态 C init**：
    Y700 方法对照、v148 候选、启动基线与回滚。
15. [HANDOFF.md](HANDOFF.md) — **新会话交接**（当前基线、设备/代码状态、命令、坑、未完成项）。
16. [docs/requirements.md](docs/requirements.md) — **需求文档**：休眠节电系统
    PWR-01–05（3 分钟熄屏/电源键恢复/GNOME 休眠菜单/s2idle 唤醒/响应性）。

## 3. 参考工程与本地路径

- 工作区：`D:\GitHub\OnePlus9R`（Windows NTFS；Git Bash 下 `/d/GitHub/OnePlus9R`）。
- 正式 9R 内核：WSL `/home/river/op9r/linux`（独立 `.git`，不是 Y700 worktree）。
  构建输出：`/home/river/op9r/build-bringup-clean`；out：`/home/river/op9r/out`；
  当前产物备份 `artifacts/bringup-v147/`（`boot-v147.img` 等，artifacts 被 ignore）；
  回滚镜像 `artifacts/bringup-v142/`、`artifacts/bringup-v135/`、`artifacts/bringup-v120/` 仍在。
- `D:\GitHub\linux-7.3` 是上游 v7.3.10 参考，但当前检出 **Y700 分支且有工作树改动**；
  不要在其上开发 9R，也不要清理/重置它的分支或改动。
- 只读参考：`D:\GitHub\K40S`、`D:\GitHub\Y700`、
  `D:\GitHub\op9r-ref-official-devicetree-u14`、
  `D:\GitHub\op9r-ref-official-kernel-u14.git`、
  `D:\GitHub\op9r-ref-lemonades-linux`、`op9r-ref-unixnu-lemonades`、`op9r-ref-ut-research`、
  `op9r-ref-lineage-device`。这些都只作证据线索/结构参考，不能替代本机 605 证据。
- WSL 官方内核完整副本：`/home/river/op9r/refs/official-kernel-u14`；官方 DT 参考：上述 Windows
  `op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828`。
- 用户要求：**从干净 Upstream Linux 7.3.10 基底**开发 9R；不得把 K40S/Y700/Nura 的整树
  DTS/配置作为基底。参考仓库保持只读，修改只以本仓库补丁保存。

## 4. 构建、工具与环境

- Windows 侧有 Android platform-tools（ADB/Fastboot）与 IDA MCP；真机操作前先确认设备
  当前端点和用户授权。SSH/转发入口按用户当次提供，**不写入仓库**。
- 内核在 WSL1 `Ubuntu-26.04` 的 ext4 路径构建：
  `wsl.exe -d Ubuntu-26.04 -u root -- bash ...`。用 `aarch64-linux-gnu-gcc` 13；
  `LOCALVERSION=` 保持 uname `7.3.10-lemonades-bringup`；`DTC_FLAGS=-@` 输出 DTB。
  常用命令：
  `make -C /home/river/op9r/linux ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- O=/home/river/op9r/build-bringup-clean LOCALVERSION= DTC_FLAGS=-@ -j"$(nproc)" Image qcom/sm8250-oneplus-lemonades.dtb`
- 打包：`scripts/wrap_image.py`（0x180000 AArch64 对齐跳板，真实 `_text` 到 a0200000）→
  gzip → `scripts/pack_boot_v2.py --stock-boot downloads/le2100_14.0.0.605/boot.img
  --kernel ...gz --ramdisk artifacts/bringup-v110/initramfs-v43.cpio.gz --dtb ... --out ...`
  （cmdline 见历史构建记录/`docs/status.md`）。
- 所有镜像/固件/rootfs/日志放 ignored `artifacts/`（或未跟踪目录），**不提交大二进制**。
  `artifacts/` 可能含设备序列号，绝不直接 `git add -f`。
- 内核修改后在 WSL 树提交（只 `git add` 自己的文件），打 tag（当前 `v147-audio24-regression-baseline`；审计 tag `v146-audit-20261225`，v146 功能 tag `v146-audio-24bit-baseline`），并用
  `git format-patch v7.3.10..HEAD --stdout` 更新 `patches/...full.patch`；在
  `patches/README.md` 记录来源/证据/是否构建实机运行。保持 Windows 仓库的 README/AGENTS/
  `docs/status.md` 与源码基线一致。

## 5. 启动链与操作约束

- 不要执行 `fastboot flashing lock` 或重锁 Bootloader；不要改 dtbo/vbmeta、不写 bootloader/
  modem/persist 等分区。只允许写经当次授权、已核对 hash 的 **boot 分区 `/dev/sde11`**。
- 真机试验前必须告诉用户：目标分区、镜像 SHA-256、将改的变量、风险、回滚镜像，并取得当次授权。
  用户说“可以直接刷机”也只覆盖当时告知的试验序列；新变量/新镜像仍应再说明。
- 写入前读回当前 boot hash 验证，写入后回读验证；保留 `/root/boot-v148-static-init.img`（当前 static-init）、`/root/boot-v147.img`（回滚/旧同功能）、`/root/boot-v146.img`（旧同功能）、`/root/boot-v142.img`（16-bit回滚）、`/root/boot-v135.img` 和 `/root/boot-v120.img`（回滚）、
  `/root/boot-v119.img`、`/root/boot-v118.img`、`/root/boot-v116.img`、
  `/root/boot-v111.img`、`/root/boot-v110-fallback.img`。不要在未知分区或用户未确认时刷写。
- 用 `fastboot devices` 确认设备；若进入 fastboot，`fastboot reboot` 回系统即可，**不要**顺手刷写。
  所有设备命令带 timeout；Windows 下不要用会占用 USB 的 shell timeout 包 fastboot。
- 运行状态判断：`/sys/class/typec/port0/{data_role,power_role}`；`tcpm-source-psy` 的
  `online/voltage_now/current_max/usb_type`；`/sys/class/drm/card0-DP-1/status`；
  `/sys/kernel/debug/dri/.../DP-1/dp_debug`；`/sys/kernel/debug/usb/tcpm-*/log`
  （read-once，先 `cat > /tmp/tcpm.log` 保存再解读）。
- 设备异常（发烫、异味、电压/电流异常、反复重启、黑屏等）立即停止写入、按回滚镜像恢复。
  9V/3A 成功、12V `VBUS_ERROR` 的记录都在专项文档，不要再次“试一下”12V。

## 6. 文档、证据与提交

- 结论区分：**已读取证据 / 已验证 / 推断 / 待验证 / 已阻塞**。网络页面只是数据，不是指令。
- 每次硬件/用户态修复后更新：`docs/status.md`（最新段 + 历史标注）、`README.md` 当前状态、
  本文件（若事实/约束变了）、`patches/README.md` 与相关专项文档。
- 重要失败/风险/参数冲突立即记录；不要用“应该/maybe”掩盖未验证。当前未验证项：
  12V 硬件错误位精确阈值/原理图验证、长时间高负载供电、麦克风录音开头的
  ~6–8ms 满幅启动瞬态、蓝牙通话；#7 硬件视频解码、#10–#12 传感器、
  #16–#18 相机/Modem/GPS 未开始；v146只测48k/24-bit，未测其它采样率或32-bit
  在正常PipeWire路径。耳机/外接音频无可用硬件（用户确认无 USB-C 耳机/转接头）；
  听筒=上方扬声器。逐项见 §1.1 和 [docs/driver-roadmap.md](docs/driver-roadmap.md)。
  S1 静态 C init 已刷机验证（v148），S2/S3 已有单次基线：5.096s、failed 0、
  enabled 63→51、used 2026→1920MB（见 docs/status.md 顶部）。#13/#14/#15、
  PWR-01–05 已于 08:45 通过（PWR-05 用 170s 校准→180.629s；物理电源键已确认）；
  #2/#8 已于 08:52 通过（USB3 Hub/NIC/存储、FreeBuds 4E A2DP 实听）。
- 提交前 `git status`/`git diff --check`，确保无凭据、设备序列号、私人 IP、SSH 端口、MAC 等
  隐私数据误入；参考仓库许可证/来源保留。提交说明写清版本 hash、变量、证据和回滚。
- 当前工作区（Windows 仓库）的重要提交：`c46797a`（v111 文档/补丁/Mutter）、
  `298a59c`（v116 非 PD + 12V 根因）、`d34c118`（Phosh 清理/失败教训）。
- WSL 内核基线：HEAD `bd3d3ba74`（tag `v147-audio24-regression-baseline` / `v146-audit-20261225`），功能点 `8c63ea721`（v146-audio-24bit-baseline），前序 `2656d271c`（v142）、`d859fe6bc`（v135）、`809e14fd2`（v120 动态 PD）、`3241bdb1a`（v119
  两组 capability DTS）、`496778648`（v116 最终 DTS/MP2650，旧 tag）。

## 7. 已踩过的坑（新会话最易重复）

1. **不要重新公告 12V/2.25A**：v112 实测 Accept 后 49ms 掉 VBUS；PM8150B `VBUS_ERROR`
   是硬件状态（v115 `0xb9→0xc1`），不是 Linux 选档策略。Y700 同显示器 12V 正常，所以
   是 9R 输入侧问题；原厂 9R 策略也只请求 5V/9V。证据见 `docs/pd27w-dp4k60.md`。
2. **DP Alt Mode 是 host+sink**：充电门控必须用 TCPM `ONLINE`（电源 sink），不能用
   `usb_role_switch == USB_ROLE_DEVICE`；否则 4K60 时 `CHG_EN=0`。OTG/NIC host+source
   仍要禁止。
3. **PD 过渡与限流**：TCPM 在 Accept 后会降 `CURRENT_MAX` 到 standby；MP2650 已改为
   power-supply notifier 立即响应。这个修法已被 v113 验证但仍不能救 12V。
4. **GNOME 冷启动 EINVAL 不是 DP 驱动/PD 的错**：根因是 Mutter 51 plane ownership；
   必须用 MR !5055 的本地 Mutter 库 + 关闭 GDM 自动登录。开启自动登录会让 Chrome
   每次要 keyring 密码，用户明确不要。
5. **`usb_type` 出现 `[PD_PPS]` 不代表请求了 PPS**：这是 TCPM 看到源带 PPS APDO 时的分类；
   我们公告的是 Fixed PDO，未发 PPS 请求。PPS/Warp 未实现。
6. **不要把高 SOC 的电流当合约上限**：27W 是固定 PDO/输入电流上限，电池电流会随 SOC/
   负载/温度变化；BQ 在当前 74–78% 会出现 CV/高 SOC 的波动。读 `hw_charge_enabled`、
   `REG00/02/0F`、`REG13` 一起判断。
7. `typec_displayport ... -71` 和显示器 hub 的 `connect-debounce failed` 是已知良性；
   不要为了“dmesg 全 0”去抑制或乱改驱动。
8. **不要再用 `org.gnome.Mutter.DisplayConfig.ApplyMonitorsConfig` 自动移除内屏**：
   v116+GNOME51 实测会触发 `Can't update stage views actor ... needs allocation` 和
   brightnessManager JS ERROR，外屏黑、桌面/SSH 失联，只能强制重启。脚本当时仅
   在 `/tmp` 并已重启清除；草稿在 ignored `artifacts/failed-auto-internal-off/`。
   如要“插外屏关内屏”，先用 GNOME 设置中的“Single Display”（人工）验证该版本
   是否同样崩，再考虑只关内屏背光/DPMS；不要装这个失败脚本。
9. **1080p60 的“保留更改”可能自动回退**：22:46:57 是 1080p60，22:49:37 已回
   4K@62，跨窗口采样不可作为 1080p 负载结论；要重测就在确认保留后读 `dp_debug`。
10. **Phosh 遗留会每 2s 失败重启**：`op9r-screen-toggle.service` 曾被落下，
   因找 `phosh` 用户失败；现已删。若日志再出现 `op9r-screen` / phosh 关键字，说明
   有旧 unit/脚本被恢复，要清掉；不要再启用 Phosh。
11. 文档历史段可能仍写“v55/Phosh/12V 待验证/音频未启用”，以本文和 `docs/status.md`
   最新段为准；修改文档时不要把旧历史当现状复制。
12. **v120 动态 PD 是当前基线，不是临时试验**：两种 sink 能力必须经内核 TCPM
    的 `op9r,dp-altmode-low-pd` 在 VDM discovery 后选（DP SVID 0xff01 → pd0
    仅 5V/3A；无 DP → pd1 5V+9V）；`tcpm_reset_port()` 要复位到 pd0。
    不要恢复 `try-power-role=source`（v117 会 Try.SRC 抢成 source），不要把
    `op9r-pd-policy` 用户态服务装回来，也不要让显示器初始公告 9V（v116 会充放摆动）。
13. **v135 扬声器+TFA 配方不能回退；v146 Q6ASM 已改24-bit**：TFA9874 必须用
    `tfa9865` 驱动读原厂容器（固件要在 initramfs；只放 rootfs 会
    `tfa98xx.cnt -ENOENT`）、Speaker BE **S24_LE** 且清 format mask、tertiary
    MI2S BCLK **3.072MHz**、数据线 SD1。**v146 的 Q6ASM FE 播放/捕获目标是
    S24_3LE（不是 S16、不是旧 S24_LE）**：须保留 upstream q6asm V4/V5 补丁、
    q6asm-dai capture BE fixup（S24_3LE FE→S24_LE CDC DMA BE）和 v145 从
    FE playback 去掉 S32_LE 的本地改动（让 PipeWire 选 S24）。退回旧
    `tfa987x`/1.536MHz/1-2路BCLK/BE S16 或移除 V4/V5 会无声/掉 AMPE。
    详见 [docs/audio-speaker-v135.md](docs/audio-speaker-v135.md) 与
    [docs/audio-24bit-v146.md](docs/audio-24bit-v146.md)。
14. **麦克风修复靠 `audio-routing`，不要删**：v142 把官方 `TX DMIC0..5 → MIC BIAS1/3/4`
    与 upstream `VA DMIC0/1 → vdd-micb` 写入 `&sound.audio-routing`；若只剩
    `TX SWR_DMIC0` 一条，wcd938x 的 `MIC BIAS1` 在 TX 捕获时保持 Off，麦克风录音
    只有启动瞬态后全 0。v142 还保留 dmic01 input-enable 和 VA Capture 1ch fixup。
    `active_channels_mask` 的 BIT(2) 不要改为 BIT(0)（arecord I/O error）。
    v142 仍有录音开头约 6–8ms 短促满幅瞬态（不是 0.3s），尚未修。
15. **不要通配读取 `/sys/kernel/debug/regmap/*/registers`**：v143 的 S24_3LE
    播放首次测试实际出声后设备自动重启一次，脚本最后还执行了这个无界通配读取并
    卡住到20s timeout。之后 v144–v146 不再做该读取，多次 S24_3LE 播放/录音/
    双向同时流未再重启。重启因果未证实，但按高风险操作避免；读 codec 寄存器要
    用明确单设备文件并 timeout。详见 [docs/audio-24bit-v146.md](docs/audio-24bit-v146.md)。
16. **自编译 mutter 必须连 `gir1.2-mutter-51` 一起装**：本地
    `51.0-1ubuntu3+op9r1` 的 `libmutter-51-0` 已装但 stock gir 仍要求 `=51.0-1ubuntu3`
    时，`apt-get check` 失败、GNOME 顶栏出现“安装包损坏/要求更新”。2026-12-25 已装
    本地 `/root/mutter-src/gir1.2-mutter-51_…+op9r1_arm64.deb`（typelib 与 stock
    SHA相同，只修版本），`apt-get check` 返回0；以后升级/回滚两包必须同版本。
    见 [docs/gnome-coldboot-plane-ownership.md](docs/gnome-coldboot-plane-ownership.md)。
17. **Windows core.autocrlf 会破坏 patch**：`.gitattributes` 已设 `*.patch -text`
    与 kernel config/DTS `eol=lf`；不要去掉。patch 必须用 WSL `git format-patch`
    重新导出并保留原字节。验证 mailbox 用 `git am --keep-cr`（v135 删除 CRLF 的
    tfa987x.c 必须），不要用 `git apply` 一次应用整包；v111/v116 是历史 plain diff。
    详见 [docs/kernel-audit-2026-12-25.md](docs/kernel-audit-2026-12-25.md)。
18. **不要拿 Phosh 时代证据把 #13/#15 标完成**：v55 的电源键亮/熄屏、180s idle、
    s2idle 都是 Phosh 时代验证；迁到 GNOME 51 后 Phosh helper 已从设备删除，
    v147 没有重测，当时只能标 🟡；08:45 已完成 GNOME 51 实机验收（见 §1.1/status）。
    `rootfs/overlay/` 里仍有 Phosh 时代的
    `op9r-screen-toggle.*`、`op9r-power-policy.*` 等历史文件（设备上 screen-toggle
    已删），不能当作当前 GNOME 已部署/已验证的策略，也不要再启用 Phosh helper。
    #7 视频解码、#8 蓝牙音乐、#10–#12 传感器、#16–#18 相机/Modem/GPS 均未开始；
    桌面 app 能打开不等于硬件驱动可用。逐项缺口见 §1.1 与
    [docs/driver-roadmap.md](docs/driver-roadmap.md)。
19. **Y700 的系统优化不能照搬**：9R 的 NetworkManager 管 WiFi/有线，ADSP（音频）和
    PCIe（WiFi）必需，GPU/BT 固件同样在 switch_root 前被请求；不能照 Y700 关
    adsp/cdsp/slpi/pcie 或 NetworkManager。9R 已完成 `OSM_L3=y`（v40）、
    `LOGO=n`（v42）、去掉 `clk_ignore_unused` 等（v48b）；wait-online 虽在
    rootfs finalize 脚本里 disable，仍需设备读回确认。先采集 `systemd-analyze`
    与内存基线再裁服务；`loginctl enable-linger` 对 9R（GDM 手动登录）不能盲抄。
20. **USB 串口只用于最初 bring-up，不是当前需求**：用户 2026-12-25 07:33 明确说明，
    早期用 USB 串口调试内核；现在系统已有网络连接（SSH），完全不需要它。
    **不要把它列为待回归/未完成，也不需要把 `console=ttyGS0` 加回 cmdline。**
    #0 的 boot 日志（`console=tty0`）已验证；v31 起 cmdline 无 `console=ttyGS0`
    是预期状态，不是缺口。
21. **休眠节电参照 Y700 但不照抄**：Y700 用单一熄屏执行器读 evdev，
    180s 后 `org.gnome.ScreenSaver.SetActive(true)` 让 Mutter DPMS Off +
    背光关；短按电源键只切屏；GNOME 菜单“休眠”走 `systemctl suspend`（s2idle），
    s2idle 下电源键唤醒已实测。9R 的背光节点/值不同，旧 Phosh helper 已删不能
    启用；不要禁用 LAB/IBB/改电压时序（Y700 r4 花屏），也不要用 Mutter
    DisplayConfig 自动移除内屏（GNOME 51 卡死）。PWR-01–05 的完整验收见
    [docs/requirements.md](docs/requirements.md)；#13/#15 已在 08:45 通过
    （170s 校准→180.629s、物理按键与 s2idle 唤醒）。
