# Y700 PD 27W / 9R 27W 充电恢复研究笔记

日期：2026-12-24（Asia/Shanghai）
状态：**本文是与 v104/v110 对应的只读研究底稿。后续结果见
[docs/pd27w-dp4k60.md](pd27w-dp4k60.md)：v111 已实测 9V/3A=27W 与 DP 4K60
同时工作；v112 的 12V/2.25A 实测 Accept 后掉 VBUS、无法 SNK_READY，已回滚；
最终只公告 5V/3A 与 9V/3A，不公告 12V。**
相关：`docs/dp-investigation-notes.md`、`docs/status.md`、Y700 仓库
`docs/lessons-learned.md` §17.5、`docs/status.md` PD 段、`docs/charging.md`。

## 1. 结论先行

- Y700 接同一台 ViewSonic VG2781-4K 时，TCPM 的 PD 合约是
  **12V × 2.25A = 27W**；PD 协商成功（`SNK_READY [rev3]`）。
- 2026-12-24 20:23 用户**重新插牢**后，Y700 电池确实进入 Charging：
  - `bq27z561-0`: status=Charging, current_now=+2.839A → +2.811A → +2.785A,
    voltage_now≈4.457V, capacity 91→92%
  - `pm8150b-charger.current_max` 从 500000 µA 恢复到 **2250000 µA (2.25A)**
  - 充电图标变绿（用户观察）
- 但当时电量已 **91–92%**，接近满电会 taper，不能据此刻电池电流证明
  “27W 完整输入”。要测 27W 的持续输入，需要在较低电量（30–50%）下插牢再测。
- 重插前同一 Y700 也显示过 PD 合约 12V/2.25A，但电池
  **Discharging -479→-296mA**、capacity 88→下降、`pm8150b-charger.current_max=500000µA`、
  `current_now≈0`。这与 Y700 文档记录的 **AICL/500mA 滞留**一致：
  - 文档：`docs/lessons-learned.md` §17.5（“充电器显示 Charging、PD 9V/3A、
    USB online=1，但电池 Discharging -2.1A”）
  - 其中记录 `ICL_STATUS=0x3c(3A)`、`AICL_STATUS=0x0a(500mA)`、`USBIN_OV` 无、
    suspend 无，充电使能正常；`reboot` 后恢复 3A/4A 充电。
  - 我们这次没有读 PMIC 寄存器，只读 sysfs；不把“AICL 滞留”当作已证明的
    寄存器根因，仅作为与文档一致的强解释。用户认为也可能是线头没有插紧。
- **因此必须区分两件事**：
  1. **PD 合约 27W**（12V/2.25A）：Y700 已确认；
  2. **实际 27W 输入到电池**：在 91–92% 时自然 taper，未验证满功率持续；
     要测需要低电量 + 插牢 + 监测 battery current/charge_now 趋势。

## 2. Y700 实测数据（2026-12-24 20:18–20:24）

Y700 SSH 只读，主机名 `y700-tablet`，当前 `data_role = host`（当前 host），
`power_role = sink`（当前 sink），vconn_source=no。

### 20:18 重插前（没充上）

```
bq27z561-0:        status=Discharging, voltage_now=4270000,
                   current_now=-479000 (后 -296000), capacity=88
pm8150b-charger:   status=Charging, online=1, voltage_now=11868160,
                   current_now=0 (偶尔 64), current_max=500000,
                   usb_type=Unknown [SDP] DCP CDP
tcpm-source-psy:   voltage_now=12000000, current_now=2250000,
                   current_max=2250000
```

- PD 合约已有 12V/2.25A；但 USB 限流 500mA，电池在放电，charge_now 从
  5.393Ah 降到 5.390Ah。
- 文档中的 AICL 500mA 滞留模式与这个非常相似。

### 20:23 用户重新插牢后（充电恢复）

```
bq27z561-0:        status=Charging, voltage_now=4457000,
                   current_now=+2839000 → +2811000 → +2785000,
                   capacity=91 → 92
pm8150b-charger:   status=Charging, online=1, voltage_now=11533904,
                   current_now=334580..371496, current_max=2250000,
                   usb_type=Unknown [SDP] DCP CDP
tcpm-source-psy:   voltage_now=12000000, current_now=2250000,
                   current_max=2250000
```

- 限流从 500mA 变成 2.25A，电池 current_now 为正且 capacity 上升。
- `pm8150b-charger.current_now` 读数只有 0.33–0.37A，与电池端
  2.8A×4.46V≈12.5W 不吻合；这个字段的物理含义/采样需要再核对，不能
  单靠它算输入功率。电池侧的 bq27z561 数据更能说明“在充电”。
- 91–92% 电量下电流已可能 taper，不能拿此值当 27W 极限。

### Y700 成功 tcpm 日志（之前一次软件 reattach）

见 `docs/dp-investigation-notes.md` 的 Y700 tcpm 日志摘要：Source Caps 为
`5V/3A, 9V/3A, 12V/3A, 15V/3A, 20V/4.8A`（Y700 日志打印），请求 PDO2
`12000 mV, 2250 mA`，`SNK_TRANSITION_SINK -> SNK_READY [rev3]`，随后
Discover Identity/SVID `0xff01`，DR_SWAP 变 host，DP Enter Mode。

## 3. Y700 板级配置与文档要点

- Y700 connector：`power-role="dual"`, `data-role="dual"`, 无 `try-power-role`;
  `op-sink-microwatt=10000000`; `sink-wait-cap-time-ms=620`;
  `source-pdos = 5V/3A`; `sink-pdos = 5V/3A + 9V/3A + 12V/2.25A`。
- Y700 `usb_1_qmpphy` 有 mode-switch/orientation-switch；USB-C 走
  NB7VPQ904M redriver（9R 没有 NB7，只有 FSA4480）；tcpm/typec/qcom_pmic_typec
  的驱动代码与 9R 完全相同（此前逐文件 diff）。
- Y700 文档：
  - `docs/lessons-learned.md` §17.5：AICL 500mA 滞留；reboot 后恢复，
    ICL 3A、battery Charging +4A；相机提交未动充电寄存器。
  - `docs/lessons-learned.md:174-175`：已实测 PD 9V/3A、12V/2.25A（27W）、
    PC USB-C Rp3A（ICL 3A，AICL 稳到 1.55A）、SDP（500mA；负载>输入→
    Discharging，GNOME 不显示充电是正常的）、DCP 未实测。
  - `docs/status.md` 中提到 stock `qcom,usb-icl-ua=3A`、
    `qcom,default-sink-caps=5V/3A+9V/3A+12V/2.25A` 等（具体行号见文档）。
- 结论：Y700 的 27W 合同与充电能力均有文档+本次 live 证据，但当前
  91–92% 电量不能验证“持续27W”。

## 4. 9R 当前状态与已证失败点

- DP/4K60 成功基线：v110（commit `70fed64`, tag `v110-dp4k60-baseline`）。
- v109/v110 为让 DP 成功，`sink-pdos` **只保留 5V/3A**（去掉了 9V/3A 和
  12V/2.25A）。这是 workaround，不是最终 PD 状态。
- v104 早期（sink-pdos 有5/9/12）保存的 9R tcpm log 证明：
  - 每次接显示器都请求 **PDO2 12V/2.25A**；
  - Accept 后约45ms `VBUS off -> SNK_UNATTACHED` 并循环；
  - `Requesting PDO 2` 17 次，`SNK_READY` 0，`DISCOVER_IDENTITY` 0，`DR_SWAP` 0；
  - 因此当時 DP 失败的根因在 **12V 电源升级阶段掉 VBUS**，不是 DR_SWAP。
  - v109 只广告 5V/3A 后立刻 `Requesting PDO 0 5V3A` → SNK_READY → VDM →
    DR_SWAP host → DP enter mode → 4-lane HBR2 4K60 成功。
- 9R 出厂 source PDO (`0x36019096`) 是 5V/1.5A；Y700 是5V/3A。本机官方
  USB-PD PHY DT 只有 default-sink-caps，没有 source caps override。
- 9R v37 的关键充电策略（见 `docs/status.md`/patch）：
  - MP2650 仅在 `USB_ROLE_DEVICE`+PD+sink+16–45°C 写 REG00/REG0F 输入限流
    与 REG02 充电电流；策略是 `min(3A, tcpm CURRENT_MAX)`、FCC 3A。
  - 5V/3A 时日志曾显示 `PD policy: input=3000mA charge=3000mA`。
  - 12V/2.25A 时理论上应为 min(3A, 2.25A)=2.25A；**但还没在12V下实测
    MP2650 的 policy 日志/寄存器**。
- 9R 官方 9V/3A（27W）固定 PD 档 2026-12-24 曾用 Y700 同款 PD 充电头
  实测成功（见 status 记录）；12V/2.25A 未单独验证成功。
- Y700 tcpm 成功日志显示同一显示器 Source Caps 里有 **9V/3A**。
  这意味着恢复27W的两条路：
  1. 仅广告 `5V/3A + 9V/3A`，看 TCPM 是否请求 9V/3A=27W 且不再掉 VBUS；
  2. 恢复完整 `5V/3A+9V/3A+12V/2.25A`，查12V transition为什么 VBUS off
     并修复（可能和 MP2650 限流/过流、或 12V 下 VBUS 检测/transition 时序有关）。

## 5. 接下来如何做（新会话可照此继续）

### 5.1 第一优先：验证 Y700 真 27W（低电量）

- 在 Y700 电量降到 ~30–50% 时插牢显示器，读：
  `bq27z561-0/status,current_now,voltage_now,capacity,charge_now` 多次；
  `pm8150b-charger/current_now,current_max,online,voltage_now`;
  `tcpm-source-psy.../voltage_now,current_now`; `typec port0/power_role`。
- 若 `current_max=2.25A`、电池 current_now 为持续高值、capacity 上升，才可写
  “Y700 实际 27W”。当前满电样本只能写“27W 合同 + 正常充电”。

### 5.2 9R 恢复27W的最小试验（先 9V/3A）

- 从 v110 基线修改 connector `sink-pdos` 为 `5V/3A + 9V/3A`（先不加12V），
  其余不变，编译 vNNN，刷入，接同一显示器；
- 启动后立即（read-once 一次）保存 tcpm log：
  `/sys/kernel/debug/usb/tcpm-.../log -> /tmp/tcpm.log`
- 看是否 `Requesting PDO 1: 9000mV 3000mA -> SNK_READY`、`VBUS off` 是否还出现、
  Discover Identity/SVID/VDO、DR_SWAP、DP Enter Mode、4K60是否仍成功；
- 同时读 MP2650/电源：
  `dmesg | grep -i 'PD policy'`, `cat /sys/class/power_supply/...`。
- 若 9V/3A 稳定并 DP 4K60仍正常 → **27W (9V3A) 已恢复**；再决定是否追12V2.25A。
- 若 9V 也 VBUS off → 说明问题不是12V专属，而是**任何>5V PDO 升级**；
  转向查 MP2650 输入路径/限流/OV，或 VBUS 检测。

### 5.3 另一条：12V/2.25A 根因

- 恢复完整 sink-pdos 后抓 tcpm log + dmesg（含 MP2650 policy 行）+ 5V→12V
  时的寄存器读回。
- 重点核对：12V请求时 MP2650 REG00/0F/02 是否设成 2.25A/对应FCC，是否
  还保留 3A 输入电流导致显示器过流→掉 VBUS；或 VBUS ADC/OV 是否误判。
- 不要在未核对本机官方/安全文档前照搬 Y700 的3A源电流或其他参数；9R 与
  Y700 板级不同（MP2650 vs pm8150b 充电路径，无 NB7）。
- 安全：每次只改 sink-pdos/单一变量；保留 v110 boot 回滚；捕获 tcpm log 前
  不要开全量 dynamic debug（时序会扰动）。tcpm debugfs log 是 read-once，
  一定先 `cat > /tmp/tcpm.log` 保存。
- 低电量验证：只在设备电量较低且稳定供电时测实际功率；满电会 taper。

## 6. 参考数字/字段速查

```
Y700 tcpm-source-psy-c440000.spmi:pmic@2:typec@1500:
  voltage_now=12000000, current_max=2250000, current_now=2250000 (合同/上限)
Y700 bq27z561-0:
  status=Charging, current_now=+2785000..+2839000, voltage_now≈4457000,
  capacity=91..92
Y700 pm8150b-charger:
  status=Charging, online=1, voltage_now≈11533904, current_max=2250000,
  current_now≈334580..371496 (读数与电池功率不一致，需谨慎解读)
9R tcpm debugfs:
  /sys/kernel/debug/usb/tcpm-c440000.spmi:pmic@2:typec@1500/log (read-once)
9R 失败 PDO:
  Requesting PDO 2: 12000 mV, 2250 mA → 45ms 后 VBUS off → SNK_UNATTACHED
9R 工作 PDO:
  Requesting PDO 0: 5000 mV, 3000 mA → SNK_READY [rev3]
```

（本文档不记录用户 IP/端口/密码/设备序列号；实测命令经当前 SSH 入口执行。）
