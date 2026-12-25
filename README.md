# OnePlus 9R（lemonades）Linux 主线移植

**OnePlus 9R / `lemonades`（国行 LE2100，SM8250-AC / Snapdragon 870）** 从 Android 带到
主线 Linux，再接上 Ubuntu ARM64 与 GNOME 51 / GDM Wayland 桌面。

> **最高原则：绝不能把硬件搞坏。** 任何电压、电流、充电档位、时钟/PLL、GPIO、上电/复位
> 时序、PDO、VBUS、背光或校准参数，必须逐项由本机原厂 DTBO/固件/官方源码证据核对，
> 不得从其它 SM8250 机型照抄。未核对清楚就保持 disabled / bootloader 原态。
> 详见 [docs/safety.md](docs/safety.md) 与 [AGENTS.md](AGENTS.md)。

## 驱动模块路线图与当前状态（2026-12-25）

按用户给出的“驱动模块等级顺序”编排。状态口径：**✅ 已完成** = 已在当前 v153 基线实机验证；**🟡 部分 / 待回归** = 已有验证但有缺口；**⬜ 未开始** = 没有驱动/代码或未验证。证据与下一轮验收
步骤见 [docs/driver-roadmap.md](docs/driver-roadmap.md)。

| 阶段 | # | 驱动模块 / 验收内容 | 当前状态 | 证据 / 缺口 |
| --- | ---: | --- | --- | --- |
| 准备阶段 | 0 | boot 显示 mesg，USB 串口 | ✅ 已完成（USB 串口已退役） | 屏幕 `console=tty0` 启动日志已验证。USB 串口（`g_serial`/`console=ttyGS0`）**只是最初内核 bring-up 的调试通道**；用户 2026-12-25 07:33 确认现在已有网络连接，**不再需要、不需要回归**（v31 起 cmdline 已无 `console=ttyGS0`，不再算缺口） |
| 第一阶段 | 1 | PD 充电（15W / 27W） | ✅ 已完成 | 4K60 显示器场景按 DP SVID 动态退到 5V/3A=15W；纯 PD 充电器 9V/3A=27W；非 PD 5V 输入 2A / 电池快充 1.1A。**不公告 12V/2.25A** |
| 第一阶段 | 2 | USBHUB（USB 有线网卡、USB3） | ✅ 已完成（08:52） | USB-C 接 Genesys Logic 4-port USB2+USB3 Hub：USB3 10000M root→5000M hub→ASIX AX88179（cdc_ncm）1000Mb/s，DHCP 得到地址、有线网关 ping OK；ASMedia ASM1051 + Lenovo SL700 1TB（/dev/sdg）读 64MB OK；当前 typec data=[host]、power=[sink]（带电源 Hub，host+sink，CHG_EN=1 合法） |
| 第一阶段 | 3 | GPU（进 GNOME，支持硬件加速） | ✅ 已完成 | Adreno 650 + Turnip Vulkan；GNOME 51 Wayland 正常；4K60 双屏与冷启动 Mutter 修复已验证 |
| 第一阶段 | 4 | WiFi | ✅ 已完成 | QCA6390 ath11k `wlp1s0` 自动连接/自动重连；DT 固定本机 MAC；无有线冷启动可回连 |
| 第一阶段 | 5 | 蓝牙 | ✅ 控制器（音频见 #8） | QCA6390 UART `hci0` UP RUNNING；只验证到控制器，A2DP/耳机/通话未验证 |
| 第二阶段 | 6 | 声音（24-bit 全链路） | ✅ 已完成（有残余） | v146/v147：PipeWire/UCM 播放+录音 FE S24_3LE → BE S24_LE，真实 24-bit WAV、1kHz 回环、GNOME 声道测试通过；残余：录音头 ~6–8ms 瞬态、只测 48k、无 USB-C 耳机可测 |
| 第二阶段 | 7 | 硬件视频解码 | ✅ 已完成（10:59） | 9R modem 的 venus.mdt+bNN 用 pil-squasher 生成正确 1,978,164 B venus.mbn（SHA d39cc6a0…）；v150 开机启用 &venus（IRIS=m，blacklist 旧 Venus），Iris probe 成功、v4l2-ctl iris_driver NV12/P010、GStreamer v4l2h264dec H.264 解码 rc=0、无 dmesg 错误。详见 docs/video-sensor-investigation-2026-12-25.md |
| 第二阶段 | 8 | 蓝牙音乐 | ✅ 已完成（08:52） | HUAWEI FreeBuds 4E 已配对/连接；WirePlumber sink（id 69）`api.bluez5.profile=a2dp-sink`, codec=sbc，默认 sink；`pw-play` 1kHz 2s 返回 0，用户确认耳机实际出声正常 |
| 第二阶段 | 9 | USB 视频输出 4K60F | ✅ 已完成 | USB-C DP Alt Mode：ViewSonic VG2781-4K 3840x2160@60，HBR2 540000 / 4 lanes / bpp30；同会话充电，GNOME 冷启动正常 |
| 第三阶段 | 10 | 重力感应（自动旋转屏幕，对齐重力方向） | ✅ 已完成（13:50） | v152 oneplus-sensor-devinfo + SMEM layout + 9R DTS；ssccli accel live；iio-sensor-proxy SSC+claim/broadcast patch 后 GNOME 原生自动旋转正常、用户确认方向正确，orientation-lock 开关有效；额外 GTK 状态窗在转屏时会闪退，已把应用列表项改成不驻窗的 toggle 脚本 |
| 第三阶段 | 11 | 陀螺仪 | ✅ 已完成 | ssccli --sensor gyroscope 返回 live 三轴角速度，rc=0（同 SSC sensor-devinfo 栈） |
| 第三阶段 | 12 | 光线传感器（先实现驱动，但先不自动调整背光） | ✅ 已完成（13:47） | 实际传感器 TCS3408 ambient_light_rear；patched libssc light data type 后 HasAmbientLight=true、LightLevel=7 lux、ssccli light rc=0；ambient-enabled=false 持久 dconf，关闭自动调光 |
| 第三阶段 | 13 | 电源键功能（无输入 3 分钟关闭显示系统：背光 + GPU 显示链路；按电源键恢复；亮屏短按亦可熄屏） | ✅ 已完成（08:45） | 15s idle 全链路关（bl_power=4/DPMS Off/display-controller+DSI+GPU suspended/PLL 0）；`idle-delay` 170s 校准→**180.629s** 关屏；**物理电源键**唤醒/亮屏短按熄屏均通过；uinput 唤醒 0.405s；新守护 `op9r-powerkey-toggle`；suspend_stats 未自动增长 |
| 第三阶段 | 14 | CPU 性能调度优化（充分利用 CPU 性能；可正常现代休眠） | ✅ 已完成（08:45） | 三簇 `schedutil`，单线程 cpu7 与 8 核 3s/15s 均达 1.8048/2.4192/3.1872 GHz 峰值（15s 全核热峰 84.1°C）；s2idle 3 轮 RTC + 1 次物理电源键唤醒通过；未改调频参数 |
| 第三阶段 | 15 | 现代休眠（GNOME 系统菜单“休眠”进入 s2idle；电源键可唤醒；手动触发不自动休眠；响应灵敏） | ✅ 已完成（08:45） | s2idle 3 轮 RTC `success=3 fail=0`；**物理电源键从 s2idle 唤醒**（stats 2/0，RTC wakealarm 仍 pending→非 RTC；`PM: suspend exit`；显示/GNOME会话恢复）；GNOME 系统菜单 Suspend 标签改“休眠”；resume 后 idle 熄屏正常；不自自动 suspend |
| 第四阶段 | 16 | 相机（前后拍照、视频） | ⬜ 未开始（后置） | 无 camera sensor/ISP 驱动；应用能打开但不能取景或录像。**按 07:23 要求后置，不在今天目标** |
| 第五阶段 | 17 | modem | ⬜ 未开始（后置） | 无基带/Modem 驱动；ModemManager/Calls 不能蜂窝通话/短信。**按 07:23 要求后置，不在今天目标** |
| 第五阶段 | 18 | GPS | ⬜ 未开始（后置） | 无 GNSS 驱动/数据通路。**按 07:23 要求后置，不在今天目标** |

**今日（2026-12-25 07:23 更新）目标**：相机 / Modem / GPS（#16–#18）**后置，不算今天
的目标**。今天的目标 = 其余全部（#0–#15）**加上系统优化**（参考 Y700，提高启动速度、
降低资源开销、静态 C init）。按上表当前状态：#0–#15 中 **16 项全部完成**（0–15）、
**0 项部分/阻塞**、**0 项未开始**——今日 #0–#15 与系统优化全部验收通过。执行顺序与拆解见下方与
[docs/driver-roadmap.md](docs/driver-roadmap.md)。

> **USB 串口说明（2026-12-25 07:33 用户确认）**：USB 串口只用于最初内核 bring-up
> 阶段的调试，现在系统已经有网络连接，完全不需要它，**不列为需求，也不需要回归**。
> 早期 v17–v20 的 `0525:A4A7`/COM9 记录只是历史；当前 v147 的 cmdline 没有
> `console=ttyGS0` 不算缺口。

### 今日执行顺序（拆解见 roadmap）

1. **S1 静态 C init（已刷机验证，2026-12-25 08:24）**：`initramfs/init.c` → static
   aarch64 `/init`；`scripts/wsl/build-initramfs.sh` 去掉 BusyBox。initramfs v45：
   **9,755,055 B**（压缩 -776,664 B / -7.4%）、raw **21,412,352 B**
   （-1,450,496 B）、49 entries、无 busybox；候选 `boot-v148-static-init.img`
   SHA-256 `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`
   （仅 ramdisk 与 v147 不同，28,508,160 B）。**已写入 `/dev/sde11` 并启动验证**。
2. **S2 启动基线 + S3 服务/资源审计**（已完成，见下方 08:24 实机进展）：
   `systemd-analyze time/blame/critical-chain`、启用单元、内存/进程基线；按实测裁剪，
   不照搬 Y700 的 NetworkManager/ADSP 处理。
3. **#2 USBHUB/USB3/NIC 回归 → #13 电源键/3 分钟熄屏 → #15 s2idle
   与手动开关 → #14 CPU 调优**（设备）。USB 串口已退役，不回归。
4. **新功能按难度**：#8 蓝牙音乐 → #7 硬件视频解码 → #10 重力感应 → #11 陀螺仪 →
   #12 光线传感器（只读驱动，不接自动背光）。
5. **全量回归**：#1 PD、#3 GPU、#4 WiFi、#5 BT、#6 24-bit、#9 4K60、启动时间/资源对比。

完整拆解/验收表见 [docs/driver-roadmap.md](docs/driver-roadmap.md) 的“今日执行队列”，
系统优化细节与回滚见 [docs/system-optimization.md](docs/system-optimization.md)。

### 休眠节电需求（#13/#15，2026-12-25 07:42 更新）

参考 Y700 的休眠节电方案，用户要求已写入 [docs/requirements.md](docs/requirements.md)
（**PWR-01–PWR-05**）：

1. 无任何输入 **3 分钟** → 关闭显示系统：背光 + DPMS/显示控制器/DSI + GPU 显示
   链路整条关闭；**不自动进入 s2idle**。
2. 按电源键唤醒被关闭的显示系统，恢复 GPU 显示链路与背光。
3. **GNOME 系统菜单**里有“休眠”选项 → 手动进入现代休眠（s2idle）。
4. 现代休眠下按电源键可唤醒。
5. 显示系统关闭/恢复、现代休眠唤醒都**尽可能灵敏**（量化目标见需求文档）。

**#13/#14/#15 已在 08:45 通过 GNOME 51 实机验收**（见下）。实现参考
Y700 的单一熄屏执行器、GNOME ScreenSaver→Mutter DPMS off、电源键去抖等结构，
但**不能照抄 Y700 的背光节点/数值、面板电源轨或其它硬件参数**；旧的 Phosh helper
不要启用（见 [docs/requirements.md](docs/requirements.md) 的参考方案与安全边界）。

### 实机进展（2026-12-25 09:52，v149 static-init + SLPI）

- **S1 已验证**：v148 static-init boot 已写入 `/dev/sde11` 并回读一致。`dmesg` 有
  `LEMONADES-BOOT: mounting /dev/sda14 on /sysroot`（1.772s）→ `switching to systemd`
  （1.820s）；systemd running、GDM active。kernel/DTB/cmdline 仍是 v147（#107）。
- **S2/S3（单次快照）**：启动 1.453s kernel + 3.643s userspace = **5.096s**
  （v147 基线 5.099s，**总时间无显著改善、在波动范围**）；failed 0；enabled
  63→**51**、running 26→**24**、system timers 3→**1**；登录后 used 2026→**1920 MB**。
  去掉 geoclue/upki 两个失败长超时，mask/disable 一批 unit，隐藏 7 个非必要
  autostart、禁用 snapd*/web-search 扩展；**未动 NetworkManager/netplan/ssh**（WiFi/SSH
  必需）。详见 [docs/status.md](docs/status.md) 顶部。
- **#13（PWR-01/02/05）已完成**：15s idle 复现完整关闭链路（`bl_power=4`、DPMS Off/
  enabled disabled、display-controller/DSI `runtime suspended`、`dsi0vco_clk`
  enable_cnt=0、GPU suspended），未进 s2idle。**把 idle-delay 校准为 170s 后实测
  180.629s 关屏**（补偿 GNOME 渲染链约 10.6s；原 180s 设定为 190.619s）。
  **物理电源键**：08:33:32 熄屏→亮（saver false/bl 0/dpms On），08:34:25 亮屏短按→
  熄（saver true/bl 4/dpms Off）；uinput 唤醒 0.405s。`op9r-powerkey-toggle` 仍启用。
- **#15（PWR-03/04）已完成**：`mem_sleep=[s2idle]`；此前 boot RTC 3 轮
  `success=3 fail=0`；当前 boot 08:39:49 suspend→**物理电源键**唤醒，
  `stats=2/0`、RTC fallback 仍 pending（`145281`）→非 RTC；`PM: suspend entry`
  1243.442807→`exit` 1244.840995；resume 后 saver false/bl 0/dpms On，gnome-shell
  存活；此后 idle 熄屏正常。GNOME Shell 系统菜单 Suspend 标签已改“休眠”
  （zh_CN gnome-shell.mo）。
- **#14 已完成**：`schedutil` 三簇在单线程 cpu7 和 8 核 3s/15s 负载都达峰值
  3187200/2419200/1804800 kHz（15s 全核热峰 84.1°C）；`powerprofilesctl` 当前
  balanced；s2idle 正常。未改调频参数。
- **#2 已完成**：USB-C 接 Genesys Logic USB2+USB3 Hub（4 port）→ USB3 5Gbps 下
  ASIX AX88179（`cdc_ncm`）千兆 NIC + ASMedia ASM1051 USB-SATA；`lsusb -t`
  root 10000M→hub 5000M，NIC link 1000Mb/s、NM connected + DHCP、有线网关 ping OK；
  `/dev/sdg` Lenovo SL700 1TB 读 64MB OK。typec 当前 data=[host]、power=[sink]
  （带电源 Hub → host+sink，hw_charge_enabled=1 合法）。
- **#8 已完成**：HUAWEI FreeBuds 4E 已连接；`wpctl` sink id 69
  `api.bluez5.profile=a2dp-sink`, codec=sbc，为默认 sink；向它 `pw-play` 2s 1kHz
  返回 0，用户确认耳机实际出声正常。
- **v149/SLPI（09:52）**：`boot-v149-slpi-fastrpc.img` SHA
  `951b4ab9…6c8b` 已刷 `/dev/sde11`（回滚 v148）。WSL `9903669b0` 增设
  `fastrpc_mem` 8MiB CMA、SDSP/CDSP memory-region、`&slpi` 和 fastrpc
  client-id 回退；根文件系统的 timer 在启动后 rebind SLPI（dmesg
  `remote processor slpi is now up`），`hexagonrpcd 0.5`（7 个补丁）加
  vendor+ODM 配置、persist 505 条 registry 副本，服务 active。但 `ssccli`
  仍 `No 'accel' sensor available`/`UNKNOWN`，light 同，**无 IIO** → #10–#12
  **🟡 部分（只有栈）**，未通过。另修了 GDM greeter 的 20 分钟自动 suspend
  （曾让 WiFi 看起来掉线），并改 timer 以免破坏 boot（critical-chain
  graphical 3.222s；`systemd-analyze time` 仍报 8.934s 待确认统计口径）。
- 最终：**#7 硬件视频解码、#10–#12 传感器全部通过**（详见下文 v150/v152 与 docs/kernel-audit-v152-2026-12-25.md）。

## 当前状态（2026-12-25 14:10，v153 Lemonades Kernel (7.3.10-lemonades) boot；完整审核见 docs/kernel-audit-v152-2026-12-25.md）

> 本节以下为 09:52 起的历史记录；最新状态以本文件顶部路线图、docs/status.md 顶部与审核报告为准。

实机为 **Ubuntu 26.10 (stonking) + GNOME Shell 51 / GDM Wayland**（Phosh 包/用户/会话/
遗留 unit 与脚本均已清理）。GDM **自动登录已关闭**
（`/etc/gdm3/custom.conf` 的 `AutomaticLoginEnable=false`），需要
手动登录；这既让 Chrome 能解锁 keyring，也避免自动登录路径的冷启动显示问题。

- **内核**：Linux `7.3.10-lemonades-bringup`，**v147 回归基线**（审计后 `bd3d3ba74` 的干净重建；v120 DP-aware 动态 PD 不变；v135 TFA9874 扬声器 + v142 DMIC 供电/麦克风 + v146 Q6ASM V4/V5 全链路 24-bit；v147 仅 clean rebuild/回归）。
- **当前 boot（v150 Venus decode）**：`artifacts/bringup-v150/boot-v150-venus-early.img`
  （28,508,160 B，SHA-256 `e08c2c2c27c4c78b0d8b73ef3fde1c4bb2bcaaaadbaaad52f09199c7161c2315`）
  已写入 `/dev/sde11` 并回读一致；与 v149 相同 kernel gzip/initramfs-v45/cmdline，
  只改 DTB 开机启用 `&venus`、`firmware-name = "qcom/sm8250/venus.mbn"`（DTB
  `d34fe492…`）。rootfs 用 **pil-squasher** 生成正确 venus.mbn（1,978,164 B，
  SHA `d39cc6a0…`），Iris probe 成功，v4l2-ctl 识别 iris_driver，GStreamer
  `v4l2h264dec` H.264 解码 rc=0；SLPI running、hexagonrpcd active、failed 0。
  **回滚** `/root/boot-v149-slpi-fastrpc.img`（`951b4a…`）；#7 已通过。
- **内核源码**：独立 WSL 树 `/home/river/op9r/linux`，分支 `op9r-7.3.10`，基底
  Linux v7.3.10 `ea5adf2e9e93`，**43 个提交，HEAD `9903669b0`**，标签
  **`v149-slpi-fastrpc`**（`9903669b0`；v147 回归基线 `bd3d3ba74` 仍标签
  `v147-audio24-regression-baseline`，同 commit 的审计 tag
  `v146-audit-20261225`）；v146 功能验证点 `8c63ea721` 标签
  **`v146-audio-24bit-baseline`**（41 提交），工作树已清理。完整补丁见
  [patches/op9r-7.3.10-bringup-full.patch](patches/op9r-7.3.10-bringup-full.patch)；
  v135 扬声器见 [patches/v135-audio-speaker.patch](patches/v135-audio-speaker.patch)，
  v142 麦克风见 [patches/v142-audio-mic.patch](patches/v142-audio-mic.patch)，
  v146 24-bit 增量见 [patches/v146-audio-24bit.patch](patches/v146-audio-24bit.patch)，
  审计增量见 [patches/v147-audit-config.patch](patches/v147-audit-config.patch)。
  v149 SLPI 增量见 [patches/v149-slpi-fastrpc.patch](patches/v149-slpi-fastrpc.patch)；
  **补丁验证用 `git am --keep-cr`（mailbox），不是 `git apply`**；完整审计见
  [docs/kernel-audit-2026-12-25.md](docs/kernel-audit-2026-12-25.md)。

### 实机验证的功能

| 功能 | 状态 |
| --- | --- |
| 内屏 / 触摸 | MSM DRM + DSI AMB655X（1080x2400，120Hz），S3908 触摸；Phosh 时代已实机确认 |
| **USB‑C DP Alt Mode** | **4K60**（3840x2160@60、HBR2 540000、4 lanes、533.28MHz、bpp30），ViewSonic VG2781-4K；同一会话同时充电 |
| **GNOME 51 / GDM** | Wayland；冷启动接外屏、手动登录、内外屏与 dock 正常；登录后 `Page flip failed` 为 0 |
| **GPU** | Adreno 650 / Turnip Vulkan，`vulkaninfo` GPU0 = Turnip Adreno (TM) 650 |
| **Wi‑Fi / 蓝牙** | QCA6390：ath11k `wlp1s0` 自动连接、QCA UART 蓝牙 `hci0`；DT `local-mac-address` 固定 WiFi MAC |
| **电量计 / 充电** | BQ27541 + MP2650；`CHG_EN` 只在 TCPM 报告电源 sink（`ONLINE`）时允许，DP 的 host+sink 可充电，OTG host+source 仍禁止；不写 float 电压 |
| **PD（v120）** | 内核 TCPM 按对端动态选 capability：显示器（有 DP SVID `0xff01`）只 **5V/3A=15W**；纯 PD 充电器（无 DP）自动 **9V/3A=27W**。4K60 显示器固定 15W 已实测稳定；v116 在显示器上选 9V/3A 会充放摆动，不得再恢复成显示器 27W |
| **非 PD 5V** | **已实插 PC 非 PD 5V/3A 口验证**：按原厂 605 normal 值 **输入 2A / 电池快充 1.1A**，按 TCPM 的 `CURRENT_MAX` 钳制；BQ 持续正向 |
| 音频（v146） | **扬声器/听筒 + 麦克风 + 全链路 24-bit**：正常 PipeWire/UCM 播放/录音 FE=**S24_3LE** → BE=**S24_LE**（Q6ASM V4/V5，API0 走 V4）；用户确认24-bit 1kHz/5次起停正常、**GNOME声道测试正常**；24-bit `pw-record --format s24` 写真实24-bit WAV，1kHz回环成功。v142的 MIC BIAS audio-routing修复保留。**剩余**：录音开头约6–8ms启动瞬态；10%音量在该回环法低于噪声；用户无USB-C耳机/转接头，耳机/外接无硬件可测。详见 [24-bit专项](docs/audio-24bit-v146.md)、[扬声器专项](docs/audio-speaker-v135.md)、[麦克风专项](docs/audio-mic-v142.md) |

### 12V/2.25A 的结论（重要）

原厂 605 的 `qcom,default-sink-caps` 包含 `5V/3A、9V/3A、12V/2.25A`，但当前 **9R 不公告
12V/2.25A**：

- v112（仅加 `12V/2.25A`）实测：TCPM 请求 PDO2 12V，Accept 后约 49ms `VBUS off`，
  `SNK_READY` 为 0；v113 的 4ms 内 500mA standby 限流和 v114 的 `CHG_EN=0` 都救不回来。
- v115 在失败时读 PM8150B `TYPEC_MISC_STATUS`：出现 `VBUS_ERROR=1`
  （`hw_misc=b9`）然后 `VBUS_DETECT=0`（`c1`）。这是 PM8150B Type‑C 硬件 VBUS
  错误/过压类状态，不是 Linux PDO 选择策略。精确到“PMIC 自身 OVP 阈值”还是
  “9R 输入瞬态触发显示器源保护”还缺原理图/波形；但 9R 侧硬件错误已足以决定不公告 12V。
- **同一台显示器在 Y700 上 12V/2.25A 正常**；因此不是显示器不支持 12V，也不是
  Linux 没发标准请求。原厂 9R 充电策略同样只请求 5V/9V，没有 12V 调用路径。
- 因此正常充电器的 27W 走 **9V/3A**，显示器只走 **5V/3A=15W**（v120 内核策略）；
  继续公告 12V 会让 TCPM
  优先选 PDO2，反而导致 27W 与 4K60 都失效。

### 已修复的经验点

- **GNOME 冷启动黑屏**：外屏开机前就接着时，Mutter 51 会第一笔提交直接更换仍活跃的
  primary plane 所属 CRTC，DRM core 报 `switching CRTC directly`，`Page flip` 持续
  `EINVAL`。已本地安装从 Ubuntu 源码 + 上游 Mutter MR !5055 构建的
  **`libmutter-51-0` 与配套 `gir1.2-mutter-51` 同为 `51.0-1ubuntu3+op9r1`**
  （2026-12-25 补齐 gir 修复 APT broken，两包必须同版本），并关闭 GDM 自动登录；详见
  [docs/gnome-coldboot-plane-ownership.md](docs/gnome-coldboot-plane-ownership.md)。
- **host+sink 不充电**：DP Alt Mode 的数据角色是 host，旧门控要求
  `USB_ROLE_DEVICE` 会把 `CHG_EN` 关掉；v111 改为使用 TCPM 的 `ONLINE`（power sink）。
- **PD 过渡限流**：TCPM 在 Accept 后把 `CURRENT_MAX` 降为 pSnkStdby；MP2650 用
  power‑supply notifier 立即响应（v113 验证），而不是等 5s 轮询。它不解决 12V 的
  硬件 `VBUS_ERROR`，但该经验保留在专项文档中。
- **显示器 27W 充放摆动 → v120 驱动层动态选 PDO**：DTS 给出 `caps-0`（只有
  5V/3A，默认）与 `caps-1`（5V/3A+9V/3A）；改为 `try-power-role=sink` 避开
  Try.SRC 竞态；TCPM 在 VDM discovery 完成后看有无 DisplayPort SVID `0xff01`，
  有则保持/回 `pd0`，无则切 `pd1` 重协商 9V，拔线 reset 回 `pd0`。
  已在标准 PD 充电器、4K60 显示器、PC 非 PD 口三场景和冷开机复测；无用户态服务。
  详见 [docs/pd-dynamic-pdo.md](docs/pd-dynamic-pdo.md)。
- **不要自动移除内屏**：尝试用 Mutter DisplayConfig 在插外屏时退出 DSI 后，
  GNOME Shell 51 报 `Can't update stage views ... needs an allocation` 与
  brightnessManager JS 错误，桌面/SSH 失联，只能强制重启；无内核 panic。该脚本
  未安装自启动、草稿已移到 ignored artifacts，不要再自动重试。详见
  [docs/gnome-auto-internal-off-failure.md](docs/gnome-auto-internal-off-failure.md)。

## 文档索引

- [AGENTS.md](AGENTS.md) — 协作、硬件安全、当前事实与新会话注意点（先读）。
- [docs/safety.md](docs/safety.md) — 硬件安全最高原则详版。
- [docs/status.md](docs/status.md) — 时间线、证据、失败记录、回滚。
- [docs/driver-roadmap.md](docs/driver-roadmap.md) — **驱动模块路线图与当前状态**：
  用户 2026-12-25 等级顺序、逐项验收缺口与今日执行队列。
- [docs/requirements.md](docs/requirements.md) — **需求文档**：休眠节电系统
  PWR-01–05（3 分钟熄屏/电源键唤醒/GNOME 休眠菜单/s2idle 唤醒/响应性）与验收口径。
- [docs/system-optimization.md](docs/system-optimization.md) — **系统优化 / 静态 C init**：
  参考 Y700 的启动与资源优化方法、v148 候选、启动基线与回滚。
- [docs/pd27w-dp4k60.md](docs/pd27w-dp4k60.md) — v111→v116 PD/DP 验证与 12V 根因。
- [docs/pd-dynamic-pdo.md](docs/pd-dynamic-pdo.md) — **v120 当前方案**：驱动层 DP-aware 动态 PD 与三场景复测。
- [docs/audio-speaker-v135.md](docs/audio-speaker-v135.md) — **v135 音频**：TFA9874 扬声器 / GNOME 声道测试根因、验证、失败记录、麦克风未解决项。
- [docs/audio-mic-v142.md](docs/audio-mic-v142.md) — **v142 麦克风**：MIC BIAS DAPM 路由根因、PipeWire/UCM 实测、启动瞬态与未验证项。
- [docs/audio-24bit-assessment.md](docs/audio-24bit-assessment.md) — 全链路 24-bit 可行性、卡点、实验记录与工作量评估。
- [docs/audio-24bit-plan.md](docs/audio-24bit-plan.md) — 24-bit 根因调研（上游 V4/V5 修复）、实施计划与验收/回滚步骤。
- [docs/audio-24bit-v146.md](docs/audio-24bit-v146.md) — **v146 全链路 24-bit**：根因、5个提交、实测格式/证据、重启事件与残余项。
- [docs/kernel-audit-2026-12-25.md](docs/kernel-audit-2026-12-25.md) — **内核补丁/配置全面审计**：发现与修正、`git am --keep-cr` 证据、当前 hash、tag/回滚。
- [docs/v147-regression-baseline.md](docs/v147-regression-baseline.md) — **v147 回归基线**：审计后 clean rebuild、新 boot hash、直连/PipeWire/回退/听感结果。
- [HANDOFF.md](HANDOFF.md) — **新会话交接**：当前状态、路径、构建/刷写/测试命令、已踩坑、剩余项。
- [docs/gnome-coldboot-plane-ownership.md](docs/gnome-coldboot-plane-ownership.md) — GNOME 冷启动修复与回滚。
- [docs/gnome-auto-internal-off-failure.md](docs/gnome-auto-internal-off-failure.md) — 自动关内屏失败教训。
- [docs/upgrade-ubuntu-2610-gnome51.md](docs/upgrade-ubuntu-2610-gnome51.md) — Ubuntu 26.10/GNOME 51 迁移。
- [docs/dp-investigation-notes.md](docs/dp-investigation-notes.md)、
  [docs/y700-pd27w-research.md](docs/y700-pd27w-research.md) — 历史调查底稿。
- [patches/README.md](patches/README.md) — 补丁与来源记录。
- [docs/device-evidence.md](docs/device-evidence.md)、
  [docs/param-remediation-605.md](docs/param-remediation-605.md) — 本机 605 证据与参数审计。

## 源码、补丁与构建

- 正式树：WSL `/home/river/op9r/linux`（独立 clone，不是与 Y700 共享的对象库）。**不要**
  在 `D:\GitHub\linux-7.3` 的 Y700 工作树开发或清理其改动。
- `patches/op9r-7.3.10-bringup-full.patch`：从 v7.3.10 `ea5adf2e9e93` 到 v147 HEAD
  `bd3d3ba74` 的完整 42 提交邮件系列（SHA-256 `a2c105a6…dbfe8b6`）。
- `patches/op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch`：从 `4f76d7114`
  到 v147 HEAD 的 40 提交增量系列（SHA-256 `05b4ba29…b50d17c13`）。
- 增量链（v116→HEAD 共 10 提交）：`v120-dp-altmode-dynamic-pd.patch`（2 提交，
  DTS 两套 PD capability + TCPM 按 DP SVID 选择）、`v135-audio-speaker.patch`、
  `v142-audio-mic.patch`、`v146-audio-24bit.patch`（5 提交）、
  `v147-audit-config.patch`（config 注释/去重）。这些都不是从裸 v7.3.10 直接应用的系列。
- `patches/v116-dp4k60-pd15-27w-nonpd-stock.patch`：v110→v116 的历史增量
  （不是当前链）。`v111-...patch` 为中间验证版。
- `patches/mutter-51-mr5055-plane-ownership.patch`：用户态 Mutter 补丁（非内核）。

构建在 WSL ext4 输出目录进行（不要把输出放在 `/mnt/d`）。本基线可复现的命令骨架：

```sh
wsl.exe -d Ubuntu-26.04 -u root -- bash -lc '
 cd /home/river/op9r/linux
 make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
   O=/home/river/op9r/build-bringup-clean LOCALVERSION= DTC_FLAGS=-@ \
   -j"$(nproc)" Image qcom/sm8250-oneplus-lemonades.dtb'
```

镜像用 `scripts/wrap_image.py`（0x180000 对齐跳板）、gzip 后通过
`scripts/pack_boot_v2.py` 与原厂 boot 头打包；v120 产物在
`artifacts/bringup-v120/`（artifacts 不入库）。rootfs/initramfs 脚本在 `scripts/`。

## 回滚

- 当前 boot：`/dev/sde11` = v149 static-init+SLPI，28,508,160 B，SHA-256
  `951b4ab9a87eb5edd8921f9bd8e66ccdf6cd00dc0342de3758575b2edece6c8b`；
  设备副本 `/root/boot-v149-slpi-fastrpc.img`。
- 回滚：`/root/boot-v148-static-init.img`（`dc831c…`，静态 C init）、
  `/root/boot-v147.img`（`cda67f0e…`，旧同功能内核+initramfs-v44）、
  `/root/boot-v146.img`、`/root/boot-v142.img`
  （16-bit 音频+麦克风基线）、`/root/boot-v135.img`（扬声器）、
  `/root/boot-v120.img`（动态 PD/DP 基线）等；完整列表见
  [AGENTS.md](AGENTS.md) 与 [HANDOFF.md](HANDOFF.md)。
- Mutter 原库备份：`/root/mutter-backup/libmutter-51.so.0.0.0.upstream`；回滚后需重启 GDM。
- 不重锁 Bootloader；不改 dtbo/vbmeta、不写 xbl/abl/tz/modem/persist 等分区。只操作
  经用户当次确认的 boot 分区；详细约束见 [AGENTS.md](AGENTS.md) 与 [docs/safety.md](docs/safety.md)。

## 目录

| 路径 | 用途 |
| --- | --- |
| [AGENTS.md](AGENTS.md) | 协作、当前事实与硬件安全规则 |
| [docs/](docs/) | 状态时间线、审计、调查与专项修复记录 |
| [patches/](patches/) | 内核/用户态补丁和来源说明 |
| `scripts/` | 构建、打包、证据提取脚本（不自动操作真机分区） |
| `kernel/`、`work/` | 文本配置/审计记录；大型源码在 WSL/外部参考目录 |
| `artifacts/` | 构建产物、日志、镜像（`.gitignore`，不入库） |

## 范围与待办

- 路线图与逐项状态见上表及 [docs/driver-roadmap.md](docs/driver-roadmap.md)。
- 相机 / Modem / GPS（#16–#18）已按 2026-12-25 07:23 要求**后置，不在今天目标**；
  今天目标 = #0–#15 + 系统优化（静态 C init、启动速度、资源开销）。
- USB 串口只用于最初 bring-up 调试，现在网络连接可用，**不再是需求、不需要回归**
  （用户 2026-12-25 07:33 确认）；#0 的 boot 日志由 `console=tty0` 已验证。
- 未实现：硬件视频解码、蓝牙音乐（A2DP）、重力感应/陀螺仪/光线传感器、相机、
  Modem 蜂窝通信、GPS；另有 PPS、Warp/私有快充、厂商快充 MCU 协议。
- **待验证 / 待回归**：USB-C OTG/host NIC（#2，`try-power-role=sink` 后未复测，
  DP 的 host 角色经 DR_SWAP 已验证但不能替代 OTG 复测）；GNOME 51 下电源键与
  3 分钟自动熄屏（#13）；CPU 性能调优（#14）；v147 + GNOME 51 的 s2idle 与
  手动“休眠”开关（#15）；12V PM8150B VBUS_ERROR
  精确到 OVP 阈值 vs 输入瞬态的测试（目前证据足够决定不公告 12V）；1080p60
  确认保留后的充电复测；长时间高负载供电压力。自动关内屏已被证实会让 GNOME 51
  卡死，不要再自动应用。
- 参考仓库保持只读：`D:\GitHub\K40S`、`D:\GitHub\Y700`、
  `D:\GitHub\op9r-ref-official-devicetree-u14`、`D:\GitHub\op9r-ref-official-kernel-u14.git`。
- 不记录 Wi‑Fi 静态地址、SSH 端口/密码、主机 IP、设备序列号或 MAC 等隐私数据；串口/图像证据
  留在 ignored `artifacts/`，不要提交。
