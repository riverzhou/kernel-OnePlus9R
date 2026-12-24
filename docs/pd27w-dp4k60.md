# USB-C DP 4K60 + PD 15W/27W + 原厂非 PD（v111→v116 过程）

日期：2026-12-24（Asia/Shanghai）
状态：**v116 已被 v120 取代**。v120 起用内核 TCPM 的 DP-aware 动态 PD 策略：
显示器只公告 5V/3A=15W（v118 已在 4K60 下验证稳定），纯 PD 充电器才在
VDM discovery 后切 5V/3A + 9V/3A=27W；非 PD 2A/1.1A 不变。详见
[docs/pd-dynamic-pdo.md](pd-dynamic-pdo.md)。本文件保留 v111→v116 的原始
验证/12V 根因过程；v111 的 DP 4K60 / PD 15W&27W 已验证结果保留，
v116 再把无 PD 分支按 605 原厂 normal 值补齐。12V 已定位到 PM8150B
Type-C 的硬件 `VBUS_ERROR_STATUS`，不是软件选档；最终不公告 12V。
相关：`docs/dp-investigation-notes.md`、`docs/status.md`、`docs/gnome-coldboot-plane-ownership.md`。

## 1. 结果

v111/v116 在同一台 ViewSonic VG2781-4K 显示器上同时做到：

- **USB-C DisplayPort Alt Mode 4K60**：3840x2160@60，
  HBR2 5.4GHz（`rate=540000`），4 lanes，pixel clock 533.28MHz，bpp 30。
- **9V/3A = 27W 固定 PD 合约**：`tcpm-source-psy` 为
  `voltage_now=9000000`、`current_max=3000000`、`online=1`；
  数据角色为 **host**、电源角色为 **sink**（DP Alt Mode 的 host+sink）。
- **充电**：MP2650 `hw_charge_enabled=1`，BQ27541 `Charging`；
  2026-12-24 22:07:55 实测 74%、8.399V、+680mA、39.0°C。
  27W 是协商的输入上限；实际电池电流随 SOC、系统负载和热条件变化。
- **GNOME 51 可用**：Mutter DisplayConfig 的 DP-1 当前模式为
  `3840x2160@60.000`，登录后 `Page flip failed` 计数为 0。
- **5V/3A = 15W** 固定 PDO 仍在同一公告列表中；没有改成私有 PPS/Warp。
- **非 PD 5V（v116 新增，按原厂 605）**：无 PD 且 TCPM 报告 USB online、
  BQ 在 16–45°C 时，取 `qcom,input_current_charger_ma=2000`、
  `qcom,qc_input_current_charger_ma=2000`、`qcom,temp_normal_fastchg_current_ma=1100`：
  **输入限流 2A、电池快充 1.1A**（不超过 TCPM 报告的 CURRENT_MAX）。
  非 PD 普通头不是 3A 快充；3A 是 Type-C Rp3A / PD 5V3A 的能力，而 9R
  原厂非 PD normal 策略只写 2A/1.1A。

标准三档（`5V/3A`、`9V/3A`、`12V/2.25A`）是原厂 605 的
`qcom,default-sink-caps`；但是 **12V 档在 9R 实机上不能作为可用充电档公告**，
见下节。最终只公告 `5V/3A` 与 `9V/3A`。

## 2. v111 的两处改动

### 2.1 MP2650 充电门控：用 TCPM 的电源 sink 状态，而不是 USB 数据角色

旧驱动只在 DWC3 role switch 报告 `USB_ROLE_DEVICE` 时允许 `CHG_EN`。
这在普通充电/PC 场景是安全的，但 DP Alt Mode 的电源角色是 sink、**数据角色却是
host**。实测 v110 在 DP 4K60、5V/3A 合约下：

```
/sys/class/typec/port0/data_role  = [host] device
/sys/class/typec/port0/power_role = source [sink]
/sys/class/power_supply/mp2650-charger/hw_charge_enabled = 0
```

因此 v110 “4K60 可用但接显示器时不充电”。v111 改成：

- PD 电流/充电策略条件和最终 `CHG_EN` 都检查 TCPM 的
  `POWER_SUPPLY_PROP_ONLINE`；该属性在 tcpm 驱动里由 `vbus_charge` 推导，
  只有 TCPM 真的作为 sink 取电时才非 0。
- **OTG/NIC（host+source）**：TCPM offline（本机是 VBUS source）→ 仍禁止
  `CHG_EN`，不会从自己的 VBUS 取电。
- **DP Alt Mode（host+sink）**：TCPM online → 允许 `CHG_EN`。
- 电流值仍只写原有实机/官方审计过的 MP2650 **输入限流 REG00/REG0F** 和
  **快充电流 REG02**（PD 时 `min(3A, tcpm CURRENT_MAX)`，3A FCC；16–45°C）；
  **没有写 float 电压、校准、OTG 升压或其他 regulator**。

审核依据：`mp2650_tcpm_online()` 只是把“谁是电源 sink”这个条件从错误的数据角色
改为 TCPM 自己的 `ONLINE`；不新增任何电压/电流数值，OTG 方向的保守禁止保持不变。

### 2.2 sink PDO：保留 15W，恢复 27W，不公告 12V

最终 `sink-pdos`（`sm8250-oneplus-lemonades.dts`）：

```
PDO_FIXED(5000, 3000, DUAL_ROLE | USB_COMM | DATA_SWAP)
PDO_FIXED(9000, 3000, DUAL_ROLE | USB_COMM | DATA_SWAP)
```

`5V/3A` 的 15W 档与原 v110 一致；`9V/3A` 的 27W 档为本轮恢复并实测。

## 3. v112–v115：加入 12V/2.25A 失败，定位到 PM8150B 硬件 VBUS_ERROR

在 v111 上唯一增加 `PDO_FIXED(12000, 2250, …)` 得到 v112
（boot SHA-256 `5d128ca9…d62cc297`，DTB `0bbd8a5b…b322fd`）。
启动后 TCPM 内置 debugfs ring log 保存为 `artifacts/tcpm-v112-12v.log`，关键序列：

```
2.219   PDO 0: 5000mV/3000mA · PDO 1: 9000mV/3000mA · PDO 2: 12000mV/3000mA (源)
2.219657 Requesting PDO 2: 12000 mV, 2250 mA
2.222208 ACCEPT → SNK_TRANSITION_SINK
2.271457 VBUS off
2.271460 SNK_TRANSITION_SINK → SNK_UNATTACHED
2.271463 VBUS VSAFE0V
2.510    Received hard reset
```

即 **Accept 后约 49ms VBUS 掉到 vSafe0V**；整段 log 共 10 次 `Requesting PDO 2`、
**0 次 `SNK_READY`**，DP disconnected，`tcpm online=0`，电池 `Discharging -305mA`。
v111 同一硬件/显示器/线材的 9V/3A 则正常 `SNK_READY`、DP Enter Mode、host+sink、
CHG_EN=1 且 BQ 正向充电。故问题特定于 12V，不是 4K60 带宽、DP 角色交换或通用
PD 栈的问题。

### 3.1 后续对照：不是轮询滞后，也不是负载/充电使能

- **v113**：MP2650 增加 power-supply notifier 响应 TCPM 的 `CURRENT_MAX`
  变化。实测 Accept 后约 4ms 已把 REG00/REG0F 从 3A 降到 500mA
  （TCPM 要求的 pSnkStdby），12V 仍在约 40ms 后掉 VBUS。
- **v114**：在 v113 基础上，TCPM 处于 `5V/500mA` 的 pSnkStdby 窗口时
  实际把 MP2650 `CHG_EN=0`（原厂 `oplus_chg_suspend_charger()` 的结构），
  原始 I2C 读回观测到 `REG08.CHG_EN=0` 后才掉 VBUS；12V 仍然失败。
- **v115**：在 12V 失败复现时打印 PM8150B Type-C 的
  `TYPEC_MISC_STATUS`（只打印，寄存器地址 0x0B，bit4=`VBUS_ERROR_STATUS`、
  bit5=`VBUS_DETECT`）：

  ```
  hw_misc=0x000000b9  -> vbus_detect=1 vbus_error=1
  hw_misc=0x000000c1  -> vbus_detect=0 vbus_error=0
  ```

  即 **12V 尝试时 PMIC 先报 `VBUS_ERROR`，随后 VBUS_DETECT 掉 0，
  内核 TCPM 只是按标准状态机 detach**。MP2650 自己的只读 VBUS ADC
  （REG1C/1D，官方 driver 的每 100mV+25mV 解码）在整个窗口只读到
  5V 后归零，未读到 12V；到目前没有证据表明是 MP2650 的输入限流/OTG
  或充电策略引起。

**归因层级**：`TYPEC_VBUS_ERROR_STATUS` 是 PM8150B Type-C 硬件块的
状态位；`qcom,pmic-typec` 驱动只是读取 `TYPEC_MISC_STATUS`，当前主line
驱动只把 `VBUS_DETECT` 交给 TCPM，**不处理 VBUS_ERROR**；内核没有任何
“看到 12V 就拒绝”的策略（我们已把 12V PDO 公告出来并让 TCPM 标准请求）。
因此系统侧可见的首个异常是 **PMIC 硬件 VBUS 错误/过压类保护状态**，不是
firmware、TCPM 选档或用户态。尚未有 PM8150B 该位的阈值文档/本机原理图，
所以还不能区分是 PMIC 自身 OVP 阈值动作，还是显示器源先掉电后 PMIC
报 VBUS error；但硬件状态位和失败时间顺序已足以作为 12V 不公告的依据。
**同一台 ViewSonic 显示器在 Y700 上已实测 12V/2.25A `SNK_READY` 且正常充电**
（见 `docs/y700-pd27w-research.md`），所以显示器源本身有 12V 能力，不能把
12V 失败归因为“显示器不支持 12V”；异常在 9R 侧。即使源整体支持 12V，仍可能被
9R 的输入瞬态触发源保护，这需要 VBUS 波形/9R 输入路径原理图来区分。

### 3.2 为什么最终不公告 12V

- 原厂 605 的 `qcom,default-sink-caps` 确实列出 12V/2.25A，但**“公告”不等于
  “原厂会选它”**。
- 官方 9R 对应内核的
  `vendor/oplus/kernel/charger/charger_ic/oplus_battery_msm8250.c`
  的 `oplus_chg_set_pd_config()`（约 16709–16763 行）只调用
  `oplus_pdo_select(5000, 2000)` 和 `oplus_pdo_select(9000, 2000)`；
  在整棵 `charger_ic` 中没有找到 `oplus_pdo_select(12000/15000/20000, …)`。
  原厂还在选 9V 前 `oplus_chg_suspend_charger()`、切换完成后
  `oplus_chg_unsuspend_charger()`，并在失败时重试；它没有选 12V 的代码路径。
- 同 MP2650 架构的 OnePlus 8T 主线社区 PR（armbian/build#11753）说明该板
  **input maximum 9.9V**，因此它只公告 5V/9V、不公告 12V/15V。这是同架构的
  社区参照，不是 9R 本机原文；9R 的硬件证据是实际 12V 请求即刻掉 VBUS。
- 对照：同一台显示器在 Y700 上走 12V/2.25A 正常。因此 9R 的 12V 失败是
  **9R 侧输入路径**的特例，不是显示器源能力不足；这也是不能把 Y700 的参数
  直接当 9R 可用的理由。
- 如果继续公告 12V，TCPM 在容量相同的 9V/3A 与 12V/2.25A 中会选 PDO2
  （12V），结果就是 v112 的掉电循环：**27W 与 4K60 全失去**。

因此最终为安全与可用性取交集：**15W 走 5V/3A，27W 走 9V/3A；不公告 12V**。
这不是“12V 已支持”，也不是“12V 可安全使用”。如果未来要在 12V 上重新尝试，
必须先用本机更直接的原厂证据（充电策略/硬件输入上限）证明 12V 是被原厂使用
且安全的，再做受控实验；目前证据指向不支持。

## 4. 实机验证快照（v111，2026-12-24 22:07:55；v116 的 PD/DP 路径相同）

```
tcpm: online=1 voltage_now=9000000 current_max=3000000
data_role: [host] device
power_role: source [sink]
DP-1: connected
dp_debug: rate=540000, num_lanes=4, active=3840x2160,
          refresh=60, pixel clock=533280kHz, bpp=30
Mutter DisplayConfig: 3840x2160@60.000 is-current=true
GNOME Page flip failed: 0
MP2650 hw_charge_enabled=1
BQ27541: Charging, 680000uA, 8399000uV, 39.0C, 74%
```

`dmesg -l err,warn` 在本快照有两条已知/非致命记录：
`typec_displayport ... error -71`（成功路径也存在，见 DP 调查笔记）以及
`usb usb1-port1: connect-debounce failed`（显示器 USB hub 的枚举重试）。
没有电源/DPU/GPU 崩溃。

v111 产物：

- `artifacts/bringup-v111/boot-v111.img`，
  SHA-256 `56594030f59eaa29d6a4e5adf1b34f78f793e66605830da92f9db228356a3d48`，
  29,274,112 B；写入 `/dev/sde11` 并回读校验。
- Image `d6c6461307bb64a347cb712b5d01c3a47fb2c22af9c69f4e956765165e0fe1a5`
  （`7.3.10-lemonades-bringup`）；DTB
  `a2067c8b58aa2d51b46a7db7d3f6005fce263985ee81e186132a2eb1a6f4b962`。
- v110 回滚：`artifacts/bringup-v110/boot-v110.img`；设备
  `/root/boot-v110-fallback.img`；v111 也留在 `/root/boot-v111.img`。
- v112 试验产物仅在 `artifacts/bringup-v112/`，**未留在设备 boot 分区**。
- **v116 当前产物**：`artifacts/bringup-v116/boot-v116.img`，SHA-256
  `eed28a0fde7b7737007fdec7540799a42e0f6f69977cc3499fff4bea2e36a852`；
  Image `28a6202fe0b97f97d26d4f43904fac3f4844047024cb2387cdddf7be9f6640d9`，
  DTB `a2067c8b…b962`（与 v111 相同）。已刷 `/dev/sde11` 并回读校验；
  9V/3A、DP 4K60、无 Page flip、`hw_charge_enabled=1`。
  实机非 PD 充电器物理插拔后的 2A/1.1A 验证待补。

### 4.1 4K60 负载下“合约成功但电池电流摆动”（晚 22:45–22:48 实测）

重新插紧显示器后 PD 重新走 `500mA standby → 3000mA`，合约仍是 9V/3A。
但 4K60 外屏 + 内屏 DSI 同时 enabled 时，BQ 在
`Charging +0.14~0.16A`（约 10s）与 `Discharging -0.15~-0.22A`（约 30s）
之间反复，桌面充电图标随之绿/白切换。0.25s 间隔 45 秒采样（171 点）：

- `REG14=0x00`，无 fault；`hw_charge_enabled=1`，不是软件关 `CHG_EN`。
- `REG13` 149 次 `0x02`（ACOK=1、CHG_STAT=00、VSYS_STAT=0 即 VSYSMIN 调节），
  16 次 `0x0b`（CHG_STAT=10 快充，ACOK=1），6 次 `0x03`。
- VBUS ADC 8.85–9.10V，无跌落；TCPM 一直 9V/3A；DP 连通，无 Page flip。
- BQ 多数为 Discharging，平均电流略负。

结论：**27W 是固定 PDO/输入电流上限，不等于全程 27W 进电池**。4K60 + 内屏 +
SoC/GPU 负载把 27W 预算吃满时，MP2650 进入 VSYSMIN 调节优先供系统，电池电流
在 0 附近来回；负载短暂低于 27W 就快充（图标绿）。这不是 PD 协商失败、不是
9V 过压、不是线/源不支持。要在 4K60 下稳定净充电需降低系统负载或更高输入功率，
而 12V 被 PM8150B 硬件 `VBUS_ERROR` 拒绝、PPS/Warp 未实现。

1080p60 试验：22:46:57 读到 `dp_debug` 1920x1080@60，但 22:49:37 已变回
3840x2160@62（可能 GNOME 保留更改超时自动回退），跨窗口采样不可靠；需要
确认保留后重测。晚些时候尝试“外屏插入自动只留外屏”的 DisplayConfig DP-only
配置导致 GNOME Shell 用户态卡死/桌面消失，已回滚并删除草稿，见
`docs/gnome-auto-internal-off-failure.md`；这不是内核/PD/硬件问题。

## 5. 边界

- 没有实现 PPS、Warp/超级闪充、私有协议或任何未审计的电压/电流寄存器。
- 9V/3A 下 BQ 看到的电池电流低于 3A，是因为当前 SOC/系统负载与充电器环路；
  27W 是固定 PDO 合约与输入电流上限，不等价于全程 27W 进电池。
- **普通的非 PD 5V 充电（v116）**：按原厂 605 normal 值实现为
  **2A 输入 / 1.1A 电池快充**，并使用 TCPM 的 CURRENT_MAX 钳制；
  这不是 3A/15W。标准 PD `5V/3A=15W` 另由 5V 固定 PDO + PD 分支处理。
  非 PD 物理充电器本轮尚未实插，需补一次 5V 普通头实测；
  v111 的保守 probe 值（1.5A/0.3A）已不再是无 PD normal 的最终行为。
