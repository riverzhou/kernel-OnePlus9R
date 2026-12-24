# v120 驱动层 DP-aware 动态 PD 策略（2026-12-24 批准基线）

状态：**v120 实机验证通过，作为新基线。**  
相关：[docs/pd27w-dp4k60.md](pd27w-dp4k60.md)、[docs/status.md](status.md)、
[patches/v120-dp-altmode-dynamic-pd.patch](../patches/v120-dp-altmode-dynamic-pd.patch)。

## 问题与决定

v116 把 5V/3A + 9V/3A 同时公告后，显示器会选 9V/3A=27W；但实测在
4K60 外屏 + 内屏 DSI + SoC/GPU 负载下，27W 输入预算会被吃满，BQ 在
`Charging +0.14~0.16A` 与 `Discharging -0.15~-0.22A` 间来回跳（充电图标绿/白）。
`hw_charge_enabled=1`、`REG14=0`，VBUS 8.85–9.10V 没跌落；`REG13` 多为
`0x02`（VSYSMIN 调节），间歇 `0x0b`（快充）。这是 27W 合约上限/系统负载问题，
不是 PD 失败、OVP 或软件关 CHG_EN。用户不接受在显示器上反复充放，决定：

- **接显示器（有 DP Alt Mode/SVID）→ 只公告/使用 5V/3A=15W**；
- **接纯 PD 充电器（无 DP SVID）→ 公告 5V/3A + 9V/3A，使用 9V/3A=27W**；
- **接 PC 非 PD 5V/3A → 保持原厂 normal 2A 输入 / 1.1A 电池快充**。

实现位置在 **TCMP 驱动层**，不是用户态服务，也不是只凭 GNOME DP 状态。

## 迭代证据

1. **v117（固定只公告 5V/3A，`try-power-role=source`）**：重启后第一次显示器接入，
   手机在 Try.SRC 中把显示器当成 sink，停在 `power_role=[source]`、TCPM 一直在
   `SRC_SEND_CAPABILITIES`，`online=0`、DP disconnected；用户拔插后仍未好。
   这是 Try.SRC 角色竞态，不是 5V PDO 被拒。
2. **v118（固定 5V/3A + `try-power-role=sink`）**：立刻正常作为 sink 进入
   PDO0 5V/3A。4K60 3840x2160@60、HBR2 540MHz 4 lanes、533.28MHz，
   `Page flip failed=0`；BQ 持续 `Charging` 约 +0.40→0.60A、MP2650 `Charging`，
   没有充放摆动。证明 **15W 可在 4K60 + 内屏负载下稳定供电/充电**。
3. **v119（DTS 两组 PD 能力 + 用户态 `op9r-pd-policy.service`）**：用标准
   `/sys/class/typec/port0/select_usb_power_delivery` 在 `pd0`（只有 5V/3A）与
   `pd1`（5V/3A + 9V/3A）间切换。实测纯 PD 充电器 → `pd0 [pd1]` 9V/3A，
   拔掉换回显示器 → `[pd0]` 5V/3A + 4K60；重启后默认 `[pd0]` 也正常。
   该中间方案**已撤掉**（设备侧 unit/脚本和仓库正式脚本均移除，源码移到 ignored
   `artifacts/v119-userspace-policy/`），仅保留为设计前证据。
4. **v120（当前）**：同一个多 capability-object 机制移入 TCPM 驱动；不再需要
   用户态轮询/5 秒等待。

## v120 驱动实现

修改文件：

- `drivers/usb/typec/tcpm/tcpm.c`
- `arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dts`

DTS：

- 连接器 `op9r,dp-altmode-low-pd;`（仅本策略的 opt-in），`try-power-role = "sink"`；
- `capabilities` 子节点按 binding 的 `caps-[0-9]+` 命名：
  - `caps-0` = `pd0`：sink **5V/3A** only；
  - `caps-1` = `pd1`：sink **5V/3A + 9V/3A**；
  - 两节点均重复官方 605 的 source-pdos（5V/1.5A，PR_SWAP|USB_SUSP|
    USB_COMM|DR_SWAP）与 `op-sink-microwatt=15000000`；
  - **不加 12V/2.25A**（v112–v115 PM8150B `VBUS_ERROR` 已否决）。
- 没有改动任何电压/电流调节目标：仍是审计过的 5V/3A、9V/3A、非 PD 2A/1.1A；
  `caps-1` 的 9V 是 v111/v116 已实机验证的 9V/3A。

TCPM：

- `struct tcpm_port` 新增 `bool dp_altmode_low_pd`，由 `tcpm_fw_get_caps()` 读取
  `op9r,dp-altmode-low-pd`；
- 原 `tcpm_pd_set()` 拆出 `tcpm_pd_set_unlocked(port,pd)`（锁外版本只供已持
  `port->lock` 的内部调用）；sysfs `select_usb_power_delivery` 的 `pd_set`
  路径语义不变；
- `tcpm_update_vdm_discovery_state()` 在进入 `VDM_DISCOVERY_COMPLETE` 时把现有
  `vdm_discovery_work` 重新排入 TCPM 的 kthread work（在 discovery handler
  返回后执行，避免在 VDM 响应处理中直接启动 AMS）；
- `tcpm_vdm_discovery_work()` 看到 COMPLETE 后调用 `tcpm_pd_apply_dp_policy()`：
  - 仅当 opt-in、`pd_count>=2`、`pwr_role==TYPEC_SINK`、`pd_capable` 且
    `explicit_contract` 时生效；
  - 在 `port->mode_data.svids[]` 找 `USB_SID_DISPLAYPORT (0xff01)`：
    有 → `pds[0]`；无 → `pds[1]`；
  - 目标与 `selected_pd` 不同才调用 `tcpm_pd_set_unlocked()`；SNK_READY 下设置
    `upcoming_state=SNK_NEGOTIATE_CAPABILITIES` + `update_sink_caps=true` 并
    `tcpm_ams_start(POWER_NEGOTIATION)`，复用 TCPM 既有协商/重协商状态机；
- `tcpm_reset_port()` 在 `pd_capable=false` 后调用 `tcpm_pd_reset_default()`，
  把 `selected_pd`/snk_pdo/port_sink_caps 复位为 `pds[0]`；保证拔线后下一次插
  显示器从 5V 开始，不会遗留上一次纯充电器的 9V 能力。
- 仅 DT opt-in 且 `pd_count>=2` 才走新逻辑；其他设备/端口保持原行为。

用户态：设备上已删除 `op9r-pd-policy.service` 和
`/usr/local/sbin/op9r-pd-policy.py`，`systemctl is-active`=inactive、文件不存在；
该服务不参与 v120 验证。

## v120 复测结果

以下在 v120 驱动逻辑构建（`Image 2abf2891…f10`，boot `b518e828…f10`）上完成；
之后仅补一个空行并将 commit amend 为 `809e14fd2`（该空行前的 pre-amend 构建
不再对应主线 commit），
重新构建为最终基线 boot `db7feb75…cd2aa` / Image `814a0ee2…f76a`，最后已重新
刷入并确认 GDM 冷启动状态；运行逻辑未变。

### 1. 标准 PD 充电器（无 DP）

- 插入后先走 5V/3A PDO0 → VDM discover；SVID 0x22b8（非 DP）→
  `DP-safe sink PDO selected: 5V/3A + 9V/3A` → `Requesting PDO 1: 9000 mV,
  3000 mA` → `SNK_READY`；
- `select=pd0 [pd1]`、`voltage_now=9000000`、`current_max=3000000`、online=1；
- BQ 连续 `Charging`，+0.40→0.46A（86%，约 38.8°C）；MP2650 多数 Charging，
  高 SOC/CV 时偶发 status Not charging 但 BQ 未转负、`REG14=0`。

### 2. 4K 显示器（DP Alt Mode）

- 从 PD 充电器拔出 → `tcpm_reset_port()` 自动回 `pds[0]`；插回显示器：
  `select=[pd0] pd1`、`voltage_now=5000000`、`current_max=3000000`；
- TCPM 日志 SVID 0xff01 → `VDM_DISCOVERY_COMPLETE`；
  接入后无 9V Request，默认/实际都是 PDO0 5V/3A；
- DP：`rate=540000`、`num_lanes=4`、`active=3840x2160`、`refresh rate=60`、
  `pixel clock=533280kHz`；`Page flip failed=0`；
- BQ 连续 10 秒 `Charging` +0.50→0.57A（86%）；MP2650 全程 Charging。

### 3. PC 非 PD 5V/3A

- 拔显示器 → 插 PC 的非 PD 口；`select=[pd0] pd1`，`usb_type=[C]`（当前活动是
  非 PD C，不是 PD），`voltage_now=5000000`、`current_max=3000000`、online=1；
- MP2650 非 PD normal 分支日志：`input=2000mA charge=1100mA`；
  `REG00=0x28`、`REG0F=0x28`、`REG02=0x16`、`REG08=0x16`、`REG13=0x1b`、
  `REG14=0`、`hw_charge_enabled=1`；
- BQ 连续 10 秒 `Charging` +0.32→0.38A（87%，39.1°C），MP2650 Charging。

### 4. 冷开机接显示器

- 关机前 `[pd0]`、5V/3A、DP connected、BQ Charging +0.576A；`systemctl poweroff`
  后由用户按电源键冷启动（新 boot id）；
- 冷启动 TCPM 第一条契约请求即 `Requesting PDO 0: 5000 mV, 3000 mA`，无 9V 请求；
  SVID 0xff01/DP 进入后 `[pd0]`，5V/3A；
- GDM 登录前：DP 3840x2160@60 HBR2 4 lanes、`Page flip failed=0`、BQ Charging；
  手动登录 `river` 后用户 gnome-shell：4K60、Page flip failed=0，
  BQ 连续 Charging +0.53→0.57A（88%）；内屏 DSI 与外屏 DP 均 enabled。
- 末端空白行修正后最终 boot `db7feb75…cd2aa` 重刷：新 boot 正常，
  `[pd0]` 5V/3A、DP 3840x2160@60、Page flip failed=0、BQ Charging
  +0.368A（90%）。

## 边界与回滚

- **未复测 USB-C host / OTG NIC**。为稳定 sink attach，DTS 的 `try-power-role`
  由 `source` 改为 `sink`；DP 作为 host 仍通过 DR_SWAP 成功。依赖 Try.SRC 的
  USB-C 外设/NIC 需要另测，不能把这个基线说成“所有 USB 角色已复验”。
- 未重新验证音频、WiFi/BT 或相机（本轮只改 TCPM/PD 和 DTS connector）。
- 12V/2.25A 仍禁止；本轮没写任何 PPS/Warp/新电压或电流值。
- 回滚：
  - `/root/boot-v120.img`：当前基线，boot SHA-256
    `db7feb7551c2ab2aec68b9b795f60511bc417dced11665a271a1ab79b09cd2aa`，Image
    `814a0ee25b012db7582411976755bed1174924b26dbddced6d3c870af7d0f76a`，DTB
    `b792a134c64bacac307f7831b87f62c231277a30887ecbe2eea282909b346544`；
  - `/root/boot-v119.img`（用户态切换，已撤用户服务）；
  - `/root/boot-v118.img`（固定 5V/3A + try sink，已验证稳定）；
  - `/root/boot-v116.img`（27W 显示器会充放摆动，旧基线）；
  - `/root/boot-v111.img`、`/root/boot-v110-fallback.img`。
- WSL 源码：`/home/river/op9r/linux`，commit `809e14fd2`（tag
  `v120-baseline`），前两个相关 commit 为 `3241bdb1a`（v119 DTS）和
  `496778648`（v116 baseline），共 34 commits from v7.3.10。
- 补丁：
  - `patches/op9r-7.3.10-bringup-full.patch`（v7.3.10..v120，34 commits）；
  - `patches/op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch`
    （4f76d7114..v120，32 commits）；
  - `patches/v120-dp-altmode-dynamic-pd.patch`（496778648..v120，2 commits，
    DTS + TCPM；在干净 v116 上 `git apply --check` 通过）。
  - 全量在干净 v7.3.10、display 在干净 4f76d7114 上均 `git apply --check` 通过。
