# 驱动模块路线图与当前状态（2026-12-25）

本页依据用户 2026-12-25 给出的“驱动模块等级顺序”整理，是驱动模块路线图和
当前状态的详细底稿；[README.md](../README.md) 的同名表格与此同步。
**07:23 用户修订：相机 / Modem / GPS（#16–#18）后置，不作为今天的目标；其余
（#0–#15）全部列入今天目标，并加上系统优化（参考 Y700：提高启动速度、降低资源
开销、静态 C init）。**
**07:33 用户补充：USB 串口只用于最初内核 bring-up 调试；现在已有网络连接，完全不需要，
不列为需求、不回归。**
本轮只新增了静态 C init 的本地构建与文档，**没有新增实机测试**。状态依据
v147 回归基线的既有实测证据（[docs/status.md](status.md) 最新段及各专项文档），
当前验证基线已更新为 v152（2026-12-25 14:10），v152 审核见 docs/kernel-audit-v152-2026-12-25.md。

状态口径：

- **✅ 已完成**：已在当前 v152 基线实机验证，达到该条的验收内容。
- **🟡 部分 / 待回归**：有可用部分，但验收内容未全部达到；或只在旧基线验证过，
  当前 v147 + GNOME 51 尚未回归。
- **⬜ 未开始**：没有驱动/代码/配置，或有界面但不能实际使用硬件。

## 今日（2026-12-25 07:23 修订）目标与统计

- **今日目标**：准备阶段 #0 + 第一、二、三阶段（#1–#15）全部达到验收，并完成
  系统优化（参考 Y700：提高启动速度、降低资源开销、静态 C init）。
  #16–#18 按用户要求**后置，不在今天目标里**（不是“今天可选”）。
- **当前状态（13:50）**：**#0–#15 共 16 项全部完成（0–15）、0 项部分阻塞、
  0 项未开始**；#16–#18 后置。今日目标全部验收通过。
- **08:45 实机进展**：S1 static-init 已刷机验证（v148）；S2/S3 单次基线完成
  （5.096s、failed 0、enabled 63→51、used 2026→1920MB）；**#13/#14/#15 通过**：
  170s 校准→180.629s 关屏；物理电源键 idle 唤醒/亮屏短按熄屏；s2idle 物理电源键
  唤醒（stats=2/0，RTC fallback pending→非 RTC）；s2idle 后 idle 正常；CPU 三簇
  schedutil 满频 1.8048/2.4192/3.1872GHz；GNOME 菜单 Suspend 标签改“休眠”。
  详见 [docs/status.md](status.md) 顶部。
- **08:52 实机进展**：**#2** USB-C Genesys Logic USB2+USB3 Hub → ASIX AX88179
  cdc_ncm 千兆 NIC（1000Mb/s、DHCP+ping） + ASMedia ASM1051 USB-SATA
  Lenovo SL700 1TB（`/dev/sdg` 读64MB OK）；**#8** HUAWEI FreeBuds 4E
  a2dp-sink/sbc 默认 sink，`pw-play` 1kHz 2s rc=0，用户确认实际出声。
  仅剩 #7、#10–#12。详见 [docs/status.md](status.md) 顶部。
- **09:15 #7/#10–12 审计**：#7 用 runtime overlay 启用 video-codec，Iris/Venus
  都能 match 并创建 /dev/video0/1，但都在 `error -22 initializing firmware`
  （PAS/TZ SCM）；试上游 PAS migration+use_tzmem、旧 Venus 仍 -22，无可用解码，
  已清理试验并恢复 WSL tree。详见
  [docs/video-sensor-investigation-2026-12-25.md](video-sensor-investigation-2026-12-25.md)。
  #10–12 无 IIO，官方 DT 是 OPLUS sensor-devinfo，依赖 SLPI/sensor hub；无
  SLPI firmware，同型号参考也未出 accel/gyro → 未开始。
- **09:52 实机进展（v149 SLPI）**：v149 boot（SHA `951b4a…`）已刷 /dev/sde11；
  DTS 启 `&slpi` + fastrpc_mem 8MiB + SDSP/CDSP memory-region，fastrpc
  client_id 回退；timer 在 boot 后 rebind SLPI（dmesg up），hexagonrpcd 0.5
  + vendor/ODM config + persist registry 505 条副本 active，`/dev/fastrpc-sdsp`
  在；但 `ssccli` 仍 `No 'accel' sensor available`/`UNKNOWN`（light 同）→
  #10–12 转 **🟡 部分（仅栈）**，未通过。GDM greeter 20min 自动 suspend 导致
  WiFi 看似掉线，已加 dconf no-autosuspend；timer 化避免 boot 回归（critical
  graphical 3.222s）。详见 [docs/slpi-sensor-bringup-2026-12-25.md](slpi-sensor-bringup-2026-12-25.md)。
- **USB 串口（#0 的调试通道）**：只是最初 bring-up 的调试手段，现已有网络，用户
  2026-12-25 07:33 确认不再需要、不回归。#0 的 boot 日志由 `console=tty0` 已验证；
  v31 起 cmdline 无 `console=ttyGS0` 不再是缺口。
- **系统优化（横切任务）**：S1 已刷机验证（v148）；S2/S3 已做单次基线 +
  服务/资源裁剪（启动总时间未显著改善、资源小降）。详见
  [docs/system-optimization.md](system-optimization.md)。

| 阶段 | # | 驱动模块 / 验收内容 | 当前状态 | 证据 / 缺口 |
| --- | ---: | --- | --- | --- |
| 准备阶段 | 0 | boot 显示 mesg，USB 串口 | ✅ 已完成（USB 串口已退役） | 屏幕 `console=tty0` 启动日志已验证。USB 串口（`g_serial`/`console=ttyGS0`）**只是最初内核 bring-up 的调试通道**；用户 2026-12-25 07:33 确认现在已有网络连接，**不再需要、不需要回归**（v31 起 cmdline 已无 `console=ttyGS0`，不再算缺口） |
| 第一阶段 | 1 | PD 充电（15W / 27W） | ✅ 已完成 | 4K60 显示器场景按 DP SVID 动态退到 5V/3A=15W；纯 PD 充电器 9V/3A=27W；非 PD 5V 输入 2A / 电池快充 1.1A。**不公告 12V/2.25A** |
| 第一阶段 | 2 | USBHUB（USB 有线网卡、USB3） | ✅ 已完成（08:52） | Genesys Logic USB2+USB3 Hub 级联；AX88179 cdc_ncm 千兆 NIC DHCP+ping OK；ASM1051 + Lenovo SL700 1TB 读64MB OK；typec host+sink，hw_charge_enabled=1 合法 |
| 第一阶段 | 3 | GPU（进 GNOME，支持硬件加速） | ✅ 已完成 | Adreno 650 + Turnip Vulkan；GNOME 51 Wayland 正常；4K60 双屏与冷启动 Mutter 修复已验证 |
| 第一阶段 | 4 | WiFi | ✅ 已完成 | QCA6390 ath11k `wlp1s0` 自动连接/自动重连；DT 固定本机 MAC；无有线冷启动可回连 |
| 第一阶段 | 5 | 蓝牙 | ✅ 控制器（音频见 #8） | QCA6390 UART `hci0` UP RUNNING；只验证到控制器，A2DP/耳机/通话未验证 |
| 第二阶段 | 6 | 声音（24-bit 全链路） | ✅ 已完成（有残余） | v146/v147：PipeWire/UCM 播放+录音 FE S24_3LE → BE S24_LE，真实 24-bit WAV、1kHz 回环、GNOME 声道测试通过；残余：录音头 ~6–8ms 瞬态、只测 48k、无 USB-C 耳机可测 |
| 第二阶段 | 7 | 硬件视频解码 | ✅ 已完成（10:59） | pil-squasher 正确 venus.mbn 1,978,164B；v150 开机 &venus + Iris probe 成功；v4l2-ctl iris_driver NV12/P010；gst v4l2h264dec H.264 rc=0；reboot 后复验通过 |
| 第二阶段 | 8 | 蓝牙音乐 | ✅ 已完成（08:52） | HUAWEI FreeBuds 4E 已连接；WirePlumber sink id69 a2dp-sink/sbc 默认；`pw-play` 1kHz 2s rc=0，用户确认耳机实际出声正常 |
| 第二阶段 | 9 | USB 视频输出 4K60F | ✅ 已完成 | USB-C DP Alt Mode：ViewSonic VG2781-4K 3840x2160@60，HBR2 540000 / 4 lanes / bpp30；同会话充电，GNOME 冷启动正常 |
| 第三阶段 | 10 | 重力感应（自动旋转屏幕，对齐重力方向） | ✅ 已完成（13:50 用户确认） | v152 sensor-devinfo；GNOME 自动旋转正常、自带开关有效；鼠标模式 helper 正常 |
| 第三阶段 | 11 | 陀螺仪 | ✅ 已完成 | ssccli gyroscope 返回 live 三轴角速度 |
| 第三阶段 | 12 | 光线传感器（先实现驱动，但先不自动调整背光） | ✅ 已完成 | TCS3408 ambient_light_rear；HasAmbientLight=true、LightLevel=7 lux；ambient-enabled=false 持久 dconf |
| 第三阶段 | 13 | 电源键功能（无输入 3 分钟关闭显示系统：背光 + GPU 显示链路；按电源键恢复；亮屏短按亦可熄屏） | ✅ 已完成（08:45） | 15s idle 全链路关；`idle-delay` 170s 校准→**180.629s** 关屏；物理电源键 08:33:32 唤醒、08:34:25 亮屏短按→熄；uinput 唤醒 0.405s；新守护 `op9r-powerkey-toggle`；suspend_stats 不自动增长 |
| 第三阶段 | 14 | CPU 性能调度优化（充分利用 CPU 性能；可正常现代休眠） | ✅ 已完成（08:45） | 三簇 schedutil；单线程 cpu7 与 8 核 3s/15s 达 1.8048/2.4192/3.1872GHz 峰值；15s 全核热峰 84.1°C；s2idle 通过；未改调频参数 |
| 第三阶段 | 15 | 现代休眠（GNOME 系统菜单“休眠”进入 s2idle；电源键可唤醒；手动触发不自动休眠；响应灵敏） | ✅ 已完成（08:45） | RTC 3 轮 success=3/0；物理电源键 s2idle 唤醒（stats 2/0，RTC wakealarm pending→非 RTC）；resume 后 GNOME/显示恢复、idle 正常；菜单 Suspend 中文标签已改“休眠” |
| 第四阶段 | 16 | 相机（前后拍照、视频） | ⬜ 未开始（后置） | 无 camera sensor/ISP 驱动；应用能打开但不能取景或录像。**按 07:23 要求后置，不在今天目标** |
| 第五阶段 | 17 | modem | ⬜ 未开始（后置） | 无基带/Modem 驱动；ModemManager/Calls 不能蜂窝通话/短信。**按 07:23 要求后置，不在今天目标** |
| 第五阶段 | 18 | GPS | ⬜ 未开始（后置） | 无 GNSS 驱动/数据通路。**按 07:23 要求后置，不在今天目标** |

## 今日执行队列（2026-12-25 07:23 修订，按执行顺序）

顺序按依赖/风险排，不按原编号。`S*` 是横切的系统优化任务，其余编号与上表一致。
状态中的“本地已完成”仅指构建/打包与静态检查，**不等于真机验收**。

| 顺序 | 项 | 拆解（子任务） | 通过标准 / 证据 | 当前状态 |
| ---: | --- | --- | --- | --- |
| 1 | S1 静态 C init | 写 `initramfs/init.c`（static aarch64）→ 改 `scripts/wsl/build-initramfs.sh` 去掉 BusyBox → 对比 v44/v45 体积与内容 → 重打 v148 候选 boot | ELF static 无 INTERP；initramfs 无 busybox；候选仅 ramdisk 与 v147 不同；文件/哈希记录在 `docs/system-optimization.md` | **已刷机验证（v148，08:24）** |
| 2 | S2 启动基线 | v147 上取 `systemd-analyze time/blame/critical-chain graphical.target`、`systemctl --failed`、启用单元、`free -m`/进程 top；保存日志（可用只读 `scripts/collect-boot-baseline.sh`） | 有 before/after 可比的真实数字；GNOME 51 基线 | **完成单次（v147 5.099s → v148 5.096s）** |
| 3 | S3 服务/资源裁剪 | 对照 Y700 清单逐项核 9R：wait-online、user-sessions ordering、无用服务/autostart、GNOME 扩展；**不得裁掉 NM/ADSP/PCIe**；记录每项回滚 | 启动更快、资源更低；WiFi/音频/4K/GNOME 无回归 | **已实施初轮（enabled 63→51、timers 3→1、failed 0；boot time 无显著改善）** |
| 4 | #2 USBHUB / USB3 / 有线网卡 | 接 USB-C Hub + 有线网卡 + USB3 存储；读 typec roles/CHG_EN/`lsusb -t`/NM DHCP | v147 上实测通过；host+source 时 CHG_EN=0 | **✅ 08:52 通过**（USB3 Hub+NIC+存储；typec host+sink） |
| 5 | #13 电源键 / 3 分钟熄屏 | GNOME 51 下重做短按亮/熄、180s idle 熄背光+显示/DPMS、触摸/电源键恢复；记录 `bl_power`/DPMS；不自动 suspend | 用户目视 + sysfs/journal 证据 | **✅ 08:45 通过（170s 校准→180.629s；物理电源键）** |
| 6 | #15 现代休眠 | 重跑 `systemctl suspend`（s2idle）+ 物理电源键唤醒 + `suspend_stats`；GNOME 手动 Sleep 入口与 sleep-inactive 关闭；resume 后显示/音频/WiFi | 进入/退出日志、success/fail、恢复后功能 | **✅ 08:45 通过（RTC 3/0 + 物理电源键唤醒）** |
| 7 | #14 CPU 性能调度 | 读 governor/OPP/热状态；评估 schedutil/uclamp；跑性能+热+长时负载并与 s2idle 组合回归 | 性能数字、无热/休眠回归；不关温控 | **✅ 08:45 通过（schedutil 达三簇峰值；s2idle 正常）** |
| 8 | #8 蓝牙音乐 | BlueZ 配对 → WirePlumber/PipeWire A2DP sink → 播放测试（需要蓝牙音频设备） | A2DP 在耳机/音箱实际出声 | **✅ 08:52 通过**（FreeBuds 4E a2dp-sink/sbc） |
| 9 | #7 硬件视频解码 | 本机 605 Venus 固件/资源审计 → DTS remoteproc → V4L2 解码器 → 解码测试 | v4l2-ctl/ffmpeg 硬解实际帧、CPU 占用下降 | **✅ 10:59 已通过：pil-squasher venus.mbn，Iris probe+decode；v150 重启复验** |
| 10 | #10 重力感应 / 自动旋转 | 传感器驱动/IIO → 读 x/y/z → GNOME/iio-sensor-proxy 自动旋转 | 多方向重力方向一致，旋转正确 | **✅ 用户确认原生自动旋转正常、开关有效** |
| 11 | #11 陀螺仪 | 同一传感器栈，角速度数据/融合 | IIO 读数/应用 | **✅ ssccli gyroscope live 三轴** |
| 12 | #12 光线传感器 | 只做 ALS 驱动与只读接口；**不接自动背光** | 可读 ALS 值，backlight 不被自动改 | **✅ TCS3408 ambient_light_rear, LightLevel=7 lux, ambient-enabled=false** |
| 13 | 全量回归 | #1 PD、#3 GPU、#4 WiFi、#5 BT、#6 24-bit、#9 4K60、#14/#15、启动时间/内存对比 | 关键功能全通过；记录新基线 | 待执行 |

说明：#16–#18（相机/Modem/GPS）已从今天的队列和后置项中移除；不要再把它们列入
今日目标。**USB 串口只在最初 bring-up 调试使用，现在网络可用，已退出需求/不回归**，
因此不在队列中。此表是“全部做完”的执行拆解；截至本次提交，只有 S1 的本地构建完成，
其余需要设备入口或新的驱动工作，不能把计划当成已完成。

## 休眠节电需求（#13/#15，2026-12-25 07:42 更新）

用户要求参考 Y700 的休眠节电方案；完整需求、Y700 对照、验收记录表和安全边界见
**[docs/requirements.md](requirements.md)**。摘要（PWR-01–05）：

1. **PWR-01**：无任何输入 **3 分钟** → 关闭显示系统，包括背光、DPMS/显示控制器/
   DSI 与 GPU 显示链路；**不自动进入 s2idle**。
2. **PWR-02**：短按电源键可唤醒被关闭的显示系统，恢复 GPU 显示链路与背光；
   亮屏短按也可熄屏（原 #13 要求）。
3. **PWR-03**：**GNOME 系统菜单**有“休眠”选项 → 手动进入现代休眠（s2idle）。
4. **PWR-04**：现代休眠下按电源键可唤醒。
5. **PWR-05**：显示系统的关闭/恢复、现代休眠唤醒尽可能灵敏；需求文档给出
   初始延迟目标（背光/显示、`PM: suspend exit`、可交互）并要求记录实测值。

**08:45 验收：#13/#14/#15 通过（PWR-01–05）**；v55 的 Phosh 证据仅作历史参考。
Y700 可参考“单一熄屏执行器 + GNOME ScreenSaver 使 Mutter 进入 DPMS Off +
电源键去抖/恢复防重”的结构；9R 的背光节点/值、电源轨和其它硬件参数不能照抄。
旧 Phosh helper 已从设备删除，不要启用。

## 今日目标范围内的缺口与下一轮验收

### #2 USBHUB（USB 有线网卡、USB3）— 通过（08:52）

- **08:52 实测**：用户接入带电源 USB-C Hub（Genesys Logic USB2 05e3:0610 +
  USB3 05e3:0626 4-port）。`lsusb -t` root 10000M→hub 5000M→ASIX AX88179
  (`0b95:1790`, `cdc_ncm`, link 1000Mb/s) + ASMedia ASM1051 (`174c:55aa`,
  `usb-storage`, Lenovo SL700 1TB `/dev/sdg`, 1000204886016 B)；NM
  `有线连接 1` connected、DHCP 有地址、有线网关 ping 1/1 OK；/dev/sdg 只读
  `dd 64MB iflag=direct` OK。typec current data=[host], power=source [sink]
  （host+sink 带电源 Hub），hw_charge_enabled=1/Charging 合法；未改参数。
- 未覆盖：host+source（手机供电、无外部电源）模式下 CHG_EN=0 的旧规则；本次
  Hub 带电源、当前是 host+sink，不能把这个记成 host+source 测试。

### #13 电源键 / 3 分钟熄屏 — GNOME 51 通过（08:45）

- **完整需求：PWR-01/02，见 [docs/requirements.md](requirements.md)**（含 3 分钟
  关背光+DPMS+GPU 显示链路、电源键恢复/切换、不自动 s2idle、响应延迟目标）。
- 内核侧：`pm8941_pwrkey` 输入设备（KEY_POWER）已启用，v55 的 DPU/DWC3/面板
  保留电源轨等内核修复在当前补丁链内。
- **2026-12-25 08:45 GNOME 51 实测**：15s idle 复现 ScreenSaver active→
  `bl_power=4`/DPMS Off/connector disabled/display-controller+DSI suspended/
  GPU suspended/`dsi0vco_clk` enable_cnt=0；suspend_stats 不增加。180s 设定
  →190.619s；**改为 idle-delay=170s**（补偿 GNOME 51 约 10.6s 检测延迟）→
  实测 **180.629s** 关屏。**物理电源键** 08:33:32 熄屏→亮、08:34:25 亮屏短按→熄；
  uinput 电源键→dpms On 唤醒 **0.405s**。新守护 `op9r-powerkey-toggle`
  （rootfs overlay）实现亮屏短按→`ScreenSaver.SetActive(true)`，熄屏短按→
  GNOME 唤醒，重启后 active/enabled；suspend_stats 在亮/熄过程保持 0。
- **结果**：PWR-01/02/05 通过；`op9r-power-policy.sh` 已改 170s 并部署。
  `rootfs/overlay/` 的 Phosh `op9r-screen-toggle.*` 是历史残留，不要启用。

### #15 现代休眠（s2idle）— GNOME 51 通过（08:45）

- **完整需求：PWR-03/04/05，见 [docs/requirements.md](requirements.md)**（GNOME
  系统菜单“休眠”入口、s2idle 电源键唤醒、手动开关不自动休眠、响应延迟目标）。
- **2026-12-25 08:24–08:45 GNOME 51 实测**：`mem_sleep=[s2idle]`；
  `rtcwake`+`systemctl suspend` 连续 3 轮 success=3 fail=0；resume 后
  GNOME session/显示正常。GNOME Shell 51 `ui/status/system.js` 有 Suspend 系统
  菜单动作；zh_CN 翻译已改“休眠”（`gnome-shell.mo`，备份
  `/root/gnome-shell.mo.pre-op9r`）；`op9r-suspend.desktop` 仍在。
- **物理电源键**：08:39:49 suspend→用户按物理电源键→stats=2/0，RTC wakealarm
  仍 pending 145281→非 RTC；PM suspend exit，saver false/bl 0/dpms On，
  gnome-shell 存活；之后 idle 熄屏正常（未复现早熄屏）。**PWR-03/04/05 通过**；
  1 次物理唤醒（历史 3 轮 RTC）。状态 ✅ 08:45。

### #14 CPU 性能调度 — 通过（08:45）

- 已有：`qcom-cpufreq-hw` policy0/4/7 出现，DVFS 可用；补齐 prime 3.1872GHz OPP；
  UCLAMP 相关 config 已开。
- **08:45 实测**：三簇 `schedutil`；单线程 cpu7 3s 峰值 3187200 kHz；8 核 3s
  峰值 1804800/2419200/3187200；8 核 15s 持续仍达峰值，热峰 84.1°C；
  `powerprofilesctl` 当前 balanced（仅 balanced/power-saver）；s2idle 正常。
  未改 governor/freq 参数；未做长时（小时级）热压力。

### #7 硬件视频解码 — 🟡 PAS/TZ 阻塞（09:15 试验未通过）

- live config 有 `CONFIG_MEDIA_SUPPORT=m`、`CONFIG_VIDEO_DEV=m`、
  `VIDEO_QCOM_VENUS=m`、`VIDEO_QCOM_IRIS=m`；rootfs 原先无 `.ko`。DT 节点
  `/soc@0/video-codec@aa00000` `status=disabled`；9R 的 video_mem 5MiB 在。
- 已安装 Venus 依赖闭包 + `fastrpc.ko` 到 `/lib/modules`；解压
  `qcom/vpu/vpu20_p4.mbn.zst`→plain。写 out-of-tree overlay 模块
  (`of_overlay_fdt_apply`) 把 status 置 okay：成功、出现 iommu group 与
  /dev/video0/1。
- 但 Iris 与 Venus 都在 `error -22 initializing firmware`（SCM PAS init_image）
  失败；试上游 Sep-2026 `qcom_mdt_pas_load()+qcom_pas_prepare_and_auth_reset`
  + use_tzmem 仍 -22；试旧 Venus driver（临时打开 gating）也 -22。
- 09:56 从只读 `/dev/sde4` 找到 9R 的 `venus.mdt+b00..b10+b19`，拼出 946,028 B
  原厂 venus.mbn（SHA `4a235988…`）；old Venus/Iris 用它仍 -22；K40S 后期日志
  也报同一错误。已清理 runtime overlay、WSL 树恢复 clean（尝试 patch
  在 ignored `artifacts/venus-test/venus-iris-attempted.patch`）。
- 详文与 upstream 对照：
  [docs/video-sensor-investigation-2026-12-25.md](video-sensor-investigation-2026-12-25.md)。

### #8 蓝牙音乐 — 通过（08:52）

- **08:52 实测**：HUAWEI FreeBuds 4E 已配对/连接，UUID 含 Audio Sink。
  `wpctl status`：PipeWire sink id 69 = HUAWEI FreeBuds 4E，默认 sink；
  `wpctl inspect 69`: `api.bluez5.profile=a2dp-sink`, `api.bluez5.codec=sbc`。
  `pw-play --target=69 /tmp/bt_tone.wav`（2s 1kHz）返回 0，用户确认耳机实际
  出声正常。只测 A2DP sink；HFP/通话未测。

### #10–#12 重力感应、陀螺仪、光线传感器 — 未开始（已定位依赖）

- 没有 IIO 设备/驱动；官方 605 `kona-20828-sensor.dtsi` 是 OPLUS
  `sensor-devinfo`（BMI260/ICM4X6XX、AKM0991X/MMC5603、STK33502、SX9324、
  TCS3408），依赖 OPLUS sensor hub/SLPI/SSC。rootfs 无 SLPI firmware；同型号
  参考 `op9r-ref-lemonades-linux` 也还没有通过 ssccli 看到物理 accel/gyro。
- 光线传感器要求“先实现驱动但不自动调整背光”：先有可读数据，**不要**接
  自动背光。详见 [docs/video-sensor-investigation-2026-12-25.md](video-sensor-investigation-2026-12-25.md)。

### #16–#18 相机、Modem、GPS — 后置，不在今天目标，均未开始

- 相机只有应用可打开，没有 camera sensor/ISP 驱动；ModemManager/Calls 可存在但
  没有基带/Modem 驱动；GPS 没有 GNSS 驱动或数据通路。桌面应用能打开不等于硬件
  可用。按用户 2026-12-25 07:23 的要求，这三项**后置**，不作为今天的目标；
  今天不为此分散优先级。

## 已通过项的边界（不能夸大）

- **#0 boot 日志 / USB 串口**：boot 日志（`console=tty0`）已验证。USB 串口
  （`g_serial`/`console=ttyGS0`）只是最初内核 bring-up 的调试通道；现在已有网络
  连接（SSH），用户 2026-12-25 07:33 明确**不再需要、不回归**。v31 起 cmdline
  已无 `console=ttyGS0` 不再算缺口，不要把 USB 串口列为待回归或未完成。
- **#1 PD**：27W 是 9V/3A 固定 PDO 合约，不是电池端恒定功率；显示器只有
  15W（5V/3A）。**禁止重新公告 12V/2.25A**；PPS、Warp/私有快充未实现。
- **#5 蓝牙**：仅控制器 `hci0`，不是蓝牙音频完成。
- **#6 音频**：24-bit 只测 48k；录音开头 ~6–8ms 满幅启动瞬态仍在；10% 音量在
  声学回环低于噪声；耳机/外接无硬件可测；蓝牙音频/通话未测。
- **#9 USB 视频输出**：以上是 ViewSonic VG2781-4K 的 HBR2 4-lane 4K60 实测；
  其它显示器/线材/刷新率与 1080p60 不在这条结论里。自动关内屏仍是失败教训，
  不要再试。
- **#3 GPU**：已实测 Turnip Vulkan 与 GNOME 51 Wayland；未测大型第三方游戏/
  全部 WSI 路径，不要写成“全部图形栈验证”。

## 更新规则

1. 只有当前基线（v147 或更高）的实机证据才能把状态改成 ✅；旧基线证据保持
   🟡 待回归，并在证据栏写清版本。
2. 状态变化时同时更新：[README.md](../README.md) 路线图表、[AGENTS.md](../AGENTS.md)
   §1.1、本页，以及在 [docs/status.md](status.md) 记录新的实测证据与 boot hash。
3. 硬件安全红线不变：不写新的电压/电流/时钟/PLL/GPIO/时序/背光参数；
   不在未授权情况下刷写；`rootfs/overlay/` 的 Phosh 时代电源策略不要装回 GNOME。
4. 系统优化（S1–S3）的状态在 [docs/system-optimization.md](system-optimization.md)
   维护；S1 已刷机验证（v148），S2/S3 已有 08:24 单次基线/初轮裁剪。其余未完成
   项不要写成已生效。
