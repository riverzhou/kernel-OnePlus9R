# USB-C DP 4K60 + PD 15W/27W（v111）

日期：2026-12-24（Asia/Shanghai）
状态：**实机验证通过，作为当前版本（v111）保留**。
相关：`docs/dp-investigation-notes.md`、`docs/status.md`、`docs/gnome-coldboot-plane-ownership.md`。

## 1. 结果

v111 在同一台 ViewSonic VG2781-4K 显示器上同时做到：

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

## 3. v112：加入 12V/2.25A 失败，故回滚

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

### 3.1 为什么最终不公告 12V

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
- 如果继续公告 12V，TCPM 在容量相同的 9V/3A 与 12V/2.25A 中会选 PDO2
  （12V），结果就是 v112 的掉电循环：**27W 与 4K60 全失去**。

因此最终为安全与可用性取交集：**15W 走 5V/3A，27W 走 9V/3A；不公告 12V**。
这不是“12V 已支持”，也不是“12V 可安全使用”。如果未来要在 12V 上重新尝试，
必须先用本机更直接的原厂证据（充电策略/硬件输入上限）证明 12V 是被原厂使用
且安全的，再做受控实验；目前证据指向不支持。

## 4. 实机验证快照（v111，2026-12-24 22:07:55）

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

## 5. 边界

- 没有实现 PPS、Warp/超级闪充、私有协议或任何未审计的电压/电流寄存器。
- 9V/3A 下 BQ 看到的电池电流低于 3A，是因为当前 SOC/系统负载与充电器环路；
  27W 是固定 PDO 合约与输入电流上限，不等价于全程 27W 进电池。
- **普通的非 PD 5V 充电**：现有驱动在无 PD 时仍维持保守的 probe 值
  （1.5A ICL / 0.3A FCC）；本轮没有把非 PD 输入提到 3A，也没有声称非 PD 15W。
  这里验证并保留的是标准 PD `5V/3A` 15W 固定 PDO。若需要非 PD 口也跑满
  15W，应另行按官方 `qcom,input_current_charger_ma`/
  `qcom,temp_normal_fastchg_current_ma` 值和温区审计，而不是直接改限额。
