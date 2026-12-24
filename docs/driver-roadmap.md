# 驱动模块路线图与当前状态（2026-12-25）

本页依据用户 2026-12-25 给出的“驱动模块等级顺序”整理，是驱动模块路线图和
当前状态的详细底稿；[README.md](../README.md) 的同名表格与此同步。
**本次只做文档整理，没有新增实机测试。** 状态依据 v147 回归基线的既有实测证据
（[docs/status.md](status.md) 最新段及各专项文档），不能把旧基线证据当作
当前 v147 已经复测。

状态口径：

- **✅ 已完成**：已在当前 v147 基线实机验证，达到该条的验收内容。
- **🟡 部分 / 待回归**：有可用部分，但验收内容未全部达到；或只在旧基线验证过，
  当前 v147 + GNOME 51 尚未回归。
- **⬜ 未开始**：没有驱动/代码/配置，或有界面但不能实际使用硬件。

## 今日（2026-12-25）目标与统计

- **保底目标**：第一、二、三阶段（#1–#15）全部达到验收；准备阶段 #0 已完成，
  作为前提。
- **可选目标**：第四阶段（#16 相机）、第五阶段（#17 modem、#18 GPS）。
- 当前 v147 的状态：**#1–#15 共 15 项中 6 项已完成（1、3、4、5、6、9）、
  4 项部分/待回归（2、13、14、15）、5 项未开始（7、8、10、11、12）**；
  加上准备阶段 #0 已完成，全部 19 项为 7 完成 / 4 部分 / 8 未开始。
  因此**现在还不能声称“第一、二、三阶段已完成”**。

| 阶段 | # | 驱动模块 / 验收内容 | 当前状态 | 证据 / 缺口 |
| --- | ---: | --- | --- | --- |
| 准备阶段 | 0 | boot 显示 mesg，USB 串口 | ✅ 已完成 | 屏幕 `console=tty0` 显示启动日志；`console=ttyGS0` + `g_serial`（Windows `VID:PID 0525:A4A7`）可读 dmesg 并进 root shell |
| 第一阶段 | 1 | PD 充电（15W / 27W） | ✅ 已完成 | 4K60 显示器场景按 DP SVID 动态退到 5V/3A=15W；纯 PD 充电器 9V/3A=27W；非 PD 5V 输入 2A / 电池快充 1.1A。**不公告 12V/2.25A** |
| 第一阶段 | 2 | USBHUB（USB 有线网卡、USB3） | 🟡 待回归 | 旧基线实测过 USB2/USB3 枚举与外接 USB 有线网卡；v120 改 `try-power-role=sink` 后 OTG/host NIC 未复测，USB Hub 级联未单独验 |
| 第一阶段 | 3 | GPU（进 GNOME，支持硬件加速） | ✅ 已完成 | Adreno 650 + Turnip Vulkan；GNOME 51 Wayland 正常；4K60 双屏与冷启动 Mutter 修复已验证 |
| 第一阶段 | 4 | WiFi | ✅ 已完成 | QCA6390 ath11k `wlp1s0` 自动连接/自动重连；DT 固定本机 MAC；无有线冷启动可回连 |
| 第一阶段 | 5 | 蓝牙 | ✅ 控制器（音频见 #8） | QCA6390 UART `hci0` UP RUNNING；只验证到控制器，A2DP/耳机/通话未验证 |
| 第二阶段 | 6 | 声音（24-bit 全链路） | ✅ 已完成（有残余） | v146/v147：PipeWire/UCM 播放+录音 FE S24_3LE → BE S24_LE，真实 24-bit WAV、1kHz 回环、GNOME 声道测试通过；残余：录音头 ~6–8ms 瞬态、只测 48k、无 USB-C 耳机可测 |
| 第二阶段 | 7 | 硬件视频解码 | ⬜ 未开始 | 内核配置快照没有 Venus/视频解码相关项，DTS 未启用 video-codec，无固件与 V4L2 解码验证 |
| 第二阶段 | 8 | 蓝牙音乐 | ⬜ 未开始 | 未配置、未测 A2DP；`hci0` 控制器已 up（#5） |
| 第二阶段 | 9 | USB 视频输出 4K60F | ✅ 已完成 | USB-C DP Alt Mode：ViewSonic VG2781-4K 3840x2160@60，HBR2 540000 / 4 lanes / bpp30；同会话充电，GNOME 冷启动正常 |
| 第三阶段 | 10 | 重力感应（自动旋转屏幕，对齐重力方向） | ⬜ 未开始 | 无加速度计驱动/传感器栈，无自动旋转 |
| 第三阶段 | 11 | 陀螺仪 | ⬜ 未开始 | 无驱动/数据通路 |
| 第三阶段 | 12 | 光线传感器（先实现驱动，但先不自动调整背光） | ⬜ 未开始 | 无 ALS 驱动；也未接自动背光逻辑 |
| 第三阶段 | 13 | 电源键功能（关闭/打开背光和 GPU 显示；无输入 3 分钟自动关闭 GPU 显示和背光） | 🟡 待回归 | 内核 `pm8941_pwrkey`（KEY_POWER）已启用；v55（Phosh 时代）验证过短按亮/熄屏与 180s idle；GNOME 51 下 Phosh helper 已删，当前背光/DPMS、3 分钟自动熄屏、电源键切换未在 v147 重测 |
| 第三阶段 | 14 | CPU 性能调度优化（充分利用 CPU 性能；可正常现代休眠） | 🟡 部分 | `qcom-cpufreq-hw` policy0/4/7 DVFS 已启用，prime 3.1872GHz OPP 已补；尚无 schedutil/uclamp/热约束的专项调优与基准；现代休眠见 #15 |
| 第三阶段 | 15 | 现代休眠（电源键可恢复；加软件开关手动打开，不自动休眠） | 🟡 待回归 | v55 内核 s2idle 已验证：RTC 唤醒、用户物理电源键唤醒、`success=1 fail=0`、面板电源轨保留；v147 + GNOME 51 未回归；GNOME 下手动“休眠”开关与 `sleep-inactive-*=nothing` 需重新确认 |
| 第四阶段 | 16 | 相机（前后拍照、视频） | ⬜ 未开始 | 无 camera sensor/ISP 驱动；应用能打开但不能取景或录像 |
| 第五阶段 | 17 | modem | ⬜ 未开始 | 无基带/Modem 驱动；ModemManager/Calls 不能蜂窝通话/短信 |
| 第五阶段 | 18 | GPS | ⬜ 未开始 | 无 GNSS 驱动/数据通路 |

## 保底范围内的缺口与下一轮验收

### #2 USBHUB（USB 有线网卡、USB3）— 待回归

- 已有证据：v50 之前的审计记录写了 USB2/USB3 枚举（外接 NIC host test）可用；
  有线 USB 网卡曾由 NetworkManager 以 `Wired connection 1` 管理并联网。
- 缺口：v120 把 `try-power-role` 从 source 改为 sink 后，依赖 host 角色的 OTG/NIC
  没有再测；也没有单独记录 USB Hub 级联。4K60 使用 4-lane DP 时与 USB3 能否同时
  工作也没有结论。
- 下一轮验收：在 v147 接 USB-C Hub（带有线网卡、USB3 存储），只读检查
  `lsusb -t`、`/sys/class/typec/port0/{data_role,power_role}`、NIC 驱动绑定、
  NetworkManager 是否 DHCP 成功；host+source 时确认 `CHG_EN=0`，不写任何寄存器。
  通过前不要标 ✅。

### #13 电源键 / 3 分钟熄屏 — GNOME 51 待回归

- 内核侧：`pm8941_pwrkey` 输入设备（KEY_POWER）已启用，v55 的 DPU/DWC3/面板
  保留电源轨等内核修复在当前补丁链内。
- 历史证据：v55 在 **Phosh** 下验证过短按电源键亮/熄屏、180s 无输入后
  `bl_power=4` + screen saver active，触摸/电源键可点亮。
- 缺口：Phosh 专用的 screen-toggle helper 已从设备删除；迁到 GNOME 51 后
  电源键行为、3 分钟 idle 自动熄屏（背光 + GPU 显示/DPMS）、触摸或电源键唤醒
  没有在 v147 重测。`rootfs/overlay/` 里的 Phosh 电源策略文件是历史残留，
  不能当作当前 GNOME 已部署或已验证的策略。
- 下一轮验收：确认短按电源键关/开背光与显示、3 分钟无输入后两者关闭（用户可见）、
  再按电源键或触摸能恢复、长时间不使系统自动 suspend（自动休眠属 #15 的手动开关
  要求）。记录 `bl_power`、DRM DPMS 状态与电源键输入事件；不写任何背光/电源参数。

### #15 现代休眠（s2idle）— GNOME 51 待回归

- 历史证据（v55）：`systemctl suspend` → `PM: suspend entry (s2idle)` →
  RTC 20s 或用户物理电源键唤醒 → `PM: suspend exit`；`suspend_stats success=1
  fail=0`；resume 后保留面板电源轨正常。
- 缺口：v147（含后续音频、动态 PD、GNOME 51 迁移）没有重新跑过 s2idle；
  GNOME 下的手动“休眠”入口与“不自动休眠”设置也没有重新确认。历史 Phosh
  launcher 不能当作当前入口。
- 下一轮验收：用 SSH/串口或 GNOME 手动入口触发 `systemctl suspend`，确认
  `PM: suspend entry (s2idle)` → 用户按电源键 → `PM: suspend exit`，记录
  `suspend_stats`、唤醒源、resume 后显示/音频/WiFi 状态。软件开关必须由用户
  手动触发，且系统 `sleep-inactive-*=nothing`、不自动 suspend。

### #14 CPU 性能调度 — 只完成基础 DVFS

- 已有：`qcom-cpufreq-hw` policy0/4/7 出现，DVFS 可用；补齐 prime 3.1872GHz OPP；
  UCLAMP 相关 config 已开。
- 缺口：没有针对“充分利用 CPU 性能”的调度/性能调优与基准，也没有热约束、
  长时负载或与 s2idle 组合的回归数据。不能把“DVFS 可用”写成“性能优化完成”。

### #7 硬件视频解码 — 未开始

- 内核配置快照与 DTS 没有 Venus/VPU 驱动或 video-codec 节点启用，没有 Venus
  固件加载或 V4L2 解码验证。需要先做本机 605 证据/固件/资源审计，再决定是否
  启用；不能照搬其它机型的 Venus 参数。

### #8 蓝牙音乐 — 未开始

- 只有 `hci0` 控制器 up；没有 A2DP/蓝牙音频 profile、PipeWire/WirePlumber
  路由或蓝牙耳机实测。

### #10–#12 重力感应、陀螺仪、光线传感器 — 未开始

- 内核配置/DTS 没有加速度计、陀螺仪、ALS 的 IIO 设备或驱动，也没有传感器
  协处理器（SLPI 等）启用证据。光线传感器要求“先实现驱动但不自动调整背光”：
  先有可读的驱动数据，**不要**接自动背光。

### #16–#18 相机、Modem、GPS — 可选，均未开始

- 相机只有应用可打开，没有 camera sensor/ISP 驱动；ModemManager/Calls 可存在但
  没有基带/Modem 驱动；GPS 没有 GNSS 驱动或数据通路。桌面应用能打开不等于硬件
  可用。保底完成前不要为这三项分散优先级。

## 已通过项的边界（不能夸大）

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
