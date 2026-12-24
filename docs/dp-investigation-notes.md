# OnePlus 9R USB-C DP 调查笔记（2026-12-24）

> 状态：历史调查笔记（DP Alt Mode 已解决，见文末“新基线 v110”及
> `docs/pd27w-dp4k60.md` 的 v111 终态：9V/3A+4K60、不公告 12V）。
> 早期“未解决 / 暂停真机刷写”等文字仅代表当时阶段。
> 当前设备：v97（DP disabled）为已知稳定状态；v104/v107/v108 等试验镜像仅为 artifacts。

## 已确认

- 显示器：ViewSonic VG2781-4K（与 Y700 用的是同一台）。Y700 同期实测
  `card0-DP-1 connected`，`dp_debug` = rate 540000（HBR2）、num_lanes 4、
  3840x2160@60、pixel clock 533280kHz、bpp 30。
- Y700 成功时 Type-C：`data_role=host`（当前 host，支持 collections 为 `[host] device`）、
  `power_role=sink`（`source [sink]`）、orientation reverse；
  partner VDO = `0x00141447`。
- Y700 启动时也有 `typec_displayport port0-partner.0 ... error -71`，但后来 DP 成功。
  因此 -71 不是 DP 失败的充分/必要条件，不能当致命错误。
- Y700 Y700-source 是 **4-lane HBR2**，不是 HBR3。9R 早期 4-lane 尝试用了
  HBR3 link-frequencies（8100MHz），后来 2-lane 尝试用 HBR2。
- 9R 与 Y700 的 `drivers/usb/typec/tcpm/tcpm.c`、`typec/class.c`、
  `qcom_pmic_typec.c`、`qcom_pmic_typec_pdphy.c`、`qcom_pmic_typec_port.c`
  **完全相同**（直接 diff）。
- Y700 live DT：`data-role=dual`、`power-role=dual`、无 `try-power-role`。
- 9R 官方 605 的 source PDO 解码为 5V/1.5A（`0x36019096`）；Y700 是 5V/3A、
  无 `SUSPEND` 位。9R 官方 `qcom,usb-pdphy@1700` 只有 `default-sink-caps`，
  未看到 source caps 覆盖属性。
- Y700 有 NB7VPQ904M redriver（USB3/DP lane + SBU），9R 没有 NB7，只有
  FSA4480（SBU/AUX mux）。9R 的 FSA4480 接 connector port@2 (SBU)。
  9R 官方 605 `qcom,dp_display` 有 `qcom,dp-aux-switch`、`extcon`、
  `qcom,dp-usbpd-detection`、`qcom,usbplug-cc-gpio` 等 vendor 胶水属性，
  mainline msm_dp/typec 不使用这些属性。
- mainline `tcpm_data_role_for_sink(port)`:
  `typec_caps.data == TYPEC_PORT_DFP ? TYPEC_HOST : TYPEC_DEVICE`。
  在 DRD(cap=DRD) 下 sink attach 会把 data role 设 device；只有 DFP-only
  或后续 DR_SWAP 才会 host。

## 9R 试验结果（按时间）

- v98：4-lane HBR3、DP 节点、orientation-switch、FSA4480 -> 插显示器后重启。
- v99：加 `role-switch-default-mode=host` -> 曾不立即重启，后角色翻转为
  device/sink，最终重启/不可用。
- v100：加 `try-power-role=source`、4-lane HBR3 -> 插显示器再次重启。
- v101：2-lane HBR2、data-role dual、try-power 未设 -> 某次热插后看到
  partner、orientation reverse，但 identity product=0、DP-1 disconnected。
- v104：v101 + try-power source -> 某次热插后 partner、3A 充电、不重启，
  data_role 被设为 device；DP 仍 disconnected。
- v105：data-role host + try-power sink -> 无 partner。
- v107：v104 基線 + CONFIG_DYNAMIC_DEBUG。开 dynamic debug 后插显示器出现
  **DRP 循环**：`get_cc ... cc2 Rp-3.0 attached 1 cc=cc1`，
  `set_cc EN_SRC_ONLY` -> `EN_SNK_ONLY` 反复，`start_toggling ... current cc 2`，
  从不 settle；无 partner/充电/DP。
- v108：v107 + 补丁 `tcpm_data_role_for_sink` 对 `DRD && try_role==SOURCE`
  返回 HOST。开 debug 后出现：
  `pdphy_set_roles: data_role_host=1 power_role_src=0` -> `set_vbus set: 0`
  -> `get_vbus detect 0` -> `start_toggling attached 0`，约 0.1s 就 detach，
  每秒重复上千次。强制 host+sink 不能稳定。
- 多次“清空 preferred_role / 写数据角色 / unbind-bind typec 驱动”均未得到
  可靠的 host+sink。后来 v104 在无显示器冷启动后再插也不再 attach，说明
  之前那次 attach 本身不是稳定基线；不能把某一次偶然成功当结论。

## 当前尚不能确定

1. v104/v101 的“曾成功 attach”到底为何出现/消失。可能是 CC 接触/时序或
   动态调试的时序影响，也可能是 PMIC typec 状态；没有稳定复现手段。
2. 在成功 attach 的那次，是否真的收到了 DP SVID / altmode。之前只读了
   `identity/product`、`id_header`（均为 0），**没有成功读过正确的 partner
   `vdo`**，也没有列出 `displayport/` altmode 设备。因此“identity 全 0”的
   旧说法证据不足，不能用。
3. QMP DP PHY / msm_dp / QMP typec mux 的链路尚未在 9R 上真正被验证；
   Y700 的 NB7 redriver 是否提供 9R 没有的必需功能（如 lane redrive/
   VCONN/信号完整性）尚不清楚。
4. 9R 是否在 **power sink 下做 DFP** 的硬件/VBUS 路径有差异：v108 强制
   host+sink 会掉 VBUS。Y700 可以 host+sink，但板级不同；不能直接照搬值。

## 下一步（只做静态/文档，不刷机）

1. 逐项属性表：官方 605 USB-PD PHY/typec/DP 节点 vs mainline 9R vs Y700。
   特别核对 VCONN、VBUS、`sink-wait-cap-time-ms`、source PDO、op-sink 等。
2. 读 9R 官方 605 `qcom_pmic_typec`/PD 驱动（vendor 版）对 DP 角色和 VBUS
   的处理，确认 vendor 在 9R 上如何让 phone 当 DFP 同时还接受 monitor 供电。
3. 查 Linux 7.3.10 之后 upstream tcpm/typec/qcom_pmic_typec 是否有涉及
   DRP toggle、Try.SRC、PR_SWAP/DR_SWAP、VBUS detect 的修复。
4. 若再有真机实验，先确保 attach 可复现并抓：
   - 正确路径 `/sys/class/typec/port0-partner/port0-partner.0/vdo`
   - `/sys/class/typec/port0-partner/port0-partner.0/displayport/`、
     `mode1`、driver
   - QMP/DP 侧 `dp_debug`、dmesg
   不要同时开大量 dynamic debug，因为它改变了 CC 时序（v107 循环）。
5. 依据上述证据选**一个**可解释的改动，再申请刷写。

## 重要更正（2026-12-24 晚，静态检查发现）

`v101` 的 2-lane 脚本用了 `str.replace(..., 1)`，但 `data-lanes = <0 1 2 3>;`
在文件里第一个出现的位置是 **connector port@1 的 endpoint**（约第 796 行），不是
`&mdss_dp_out`（约第 1569 行）。结果是 v101–v108 全部实际为：

```
pm8150b_ss_in endpoint:  data-lanes = <0 1>;   (2 lanes)
mdss_dp_out:             data-lanes = <0 1 2 3>; (4 lanes)
```

这是不一致的配置，`v101–v108` 的观察**不能用来否定 2-lane**，也不能作为
“try-power-source 下 9R 的角色协商被显示器拒绝”的可靠证据。必须修正这组
历史解释。

正确的对照关系：

- Y700 成功：**两端一致 4-lane**，实际 link rate 540000（HBR2），
  `link-frequencies` 只到 5.4GHz；`data-lanes=4`。
- 9R v98–v100：两端一致 4-lane，但 `link-frequencies` 最高 8.1GHz（HBR3）。
  曾重启，不能简单归因于 4-lane；也可能是 HBR3/link training 触发的板级问题。
- 9R v101–v108：**不一致（connector 2 / DP-out 4）**，结论作废。

下一步静态计划（尚未刷写）：

1. 把后续试验矩阵写成明确变量：lane 一致 4-lane / HBR2 max540000 vs
   HBR3 8100000，必须先排除“我的 lane 配置不一致”这个自身错误。
2. 只有干净 4-lane HBR2 基线仍失败时，才回到 role/VBUS 问题；
   不再把 v101–v108 的失败当作 2-lane 或角色结论。

### 二次更正：connector endpoint 的 data-lanes 没有消费者

进一步在主线整棵 drivers 树搜索 `"data-lanes"`：

- `msm_dp` 从 `mdss_dp_out` 读 lane 数（实际生效的 4-lane）
- `phy-qcom-qmp-combo.c` 从 PHY 自己的 port0 endpoint 读（用于 orientation）
- `fsa4480.c` 从自己的 endpoint 读（缺失时用 default mapping）
- **connector port@1 endpoint 的 data-lanes 没有任何驱动读取**

因此 v101–v108 虽然把 connector endpoint 写成了 `<0 1>`，实际 DP lane 数仍由
`mdss_dp_out` 的 `<0 1 2 3>` 决定，**等效 4-lane**；只是 `link-frequencies` 从
HBR3 改为最高 HBR2。它们不是“2-lane 失败”，也不存在 lane mismatch 功能错误。
此项只是无效的 DTS 文本差异，不能解释 v101–v108 的失败。

目前唯一仍成立的核心差异：Y700 attach 后是 host+sink；9R attach 后是
device+sink（且 v108 强制 host+sink 会导致 VBUS detect 0 的 detach 循环）。

## Y700 成功链路的实测角色序列（2026-12-25）

在 Y700 上每 20ms 轮询 `/sys/class/typec/port0/{data_role,power_role,orientation}`
并用 `qcom,pmic-typec` 的 unbind/bind 强制一次 detach/re-attach，得到：

```
3395.02  (detach)  空 / 空
3396.05  host [device] | source [sink]   orientation=unknown  typec=port0
3397.86  [host] device | source [sink]   orientation=reverse  typec=port0,port0-partner
```

结论：

- Y700 **也是先 SINK attach（data_role=device）**
- 约 **1.8s 后**变成 host/sink —— 对应 TCPM 接受对方的 **DR_SWAP**
- 因此“Y700 先 source attach 再 PR_SWAP 保持 host”的假说作废
- 9R 的问题精确化为：**sink attach 后没有完成 DR_SWAP**
- Y700 在 3397.86 时 partner 已出现；稍后 `port0-partner.0/vdo=0x00141447`
  并显示 connected。DR_SWAP 与 VDM discovery 的时序相关。

下一步应查 9R 在 v104 attach 后的正确 `vdo` 是否曾出现（此前我只 read 到
identity/product=0，没读过 vdo），以及 DR_SWAP 为何未被接受；不要再改
`tcpm_data_role_for_sink` 强制 host（v108 已证明会 detach/VBUS 0）。

## 关键工具：tcpm 内置 debugfs ring log（read-once）

`tcpm` 驱动（CONFIG_DEBUG_FS）暴露：

```
/sys/kernel/debug/usb/tcpm-c440000.spmi:pmic@2:typec@1500/log
```

Y700 与 9R 都有。它包含完整的 tcpm 状态机日志，**无需 dynamic debug**。
重要：这个文件是 **read-once**（读一次后再读为空），必须先保存：

```
L=$(find /sys/kernel/debug/usb -maxdepth 1 -name 'tcpm-*' -print -quit)
cat "$L/log" > /tmp/tcpm.log      # 先保存；之后分析 /tmp/tcpm.log
```

### Y700 成功 attach 的 tcpm 日志摘要（软件 unbind/bind 复现）

```
934.075  toggling -> SNK_ATTACH_WAIT -> ... -> SNK_DEBOUNCED -> SNK_ATTACHED
934.279  SNK_DISCOVERY rev3
934.331  Source Caps: 5V/3A, 9V/3A, 12V/3A, 15V/3A, 20V/4.8A [UDE]
934.331  Requesting PDO 2: 12V 2.25A
934.619  SNK_TRANSITION_SINK -> SNK_READY [rev3 POWER_NEGOTIATION]
934.619  tcpm_vdm_discovery_work state [VDM_DISCOVERY_UNKNOWN]
934.619  AMS DISCOVER_IDENTITY start
934.622  Identity: 1d5c:7102.07b3
934.623  AMS DISCOVER_SVIDS; SVID 1: 0xff01
934.625  AMS DISCOVER_MODES; Alternate mode 0: SVID 0xff01, VDO 0x00141447
934.628  vdm discovery state -> VDM_DISCOVERY_COMPLETE
935.547  state change SNK_READY -> DR_SWAP_ACCEPT [rev3 DATA_ROLE_SWAP]
935.549  DR_SWAP_CHANGE_DR -> SNK_READY; Requesting mux state 1, usb-role 1
935.649  DISCOVER_IDENTITY again; 935.659 DFP_TO_UFP_ENTER_MODE
935.661  STRUCTURED_VDMS 0xff01 cmd 16 (DP status) and 17
```

结论：Y700 是 **SNK_READY -> VDM discovery (9ms) -> DR_SWAP -> host -> 重新 discovery -> DP enter mode**。
全程 **rev3**，所以 9R 的 WAIT 条件 `negotiated_rev < PD_REV30` 在 Y700 上根本不触发。

9R 第一次读 tcpm log 时（v97 某次 monitor 尝试）只看到尾部：
`SNK_TRANSITION_SINK -> SNK_UNATTACHED (VBUS off)` → 重新 attach → `SNK_DEBOUNCED -> SRC_TRY` →
`SRC_TRY_WAIT -> SNK_TRYWAIT`，然后 overflow。因读后消费未能回看完整段。
这提示 v104/v107 的 `try-power-role=source` 会触发 SRC_TRY 行为，与 Y700 无 try_role 不同。

### 下一步测量

在 9R 上重现 attach（不先启用 dynamic debug，避免时序扰动），**先 `cat` 保存 tcpm log 到 /tmp**，
再读：看 9R 是否进入 SNK_DISCOVERY / Discover Identity / SVID / VDO，是否收到 DR_SWAP，
是否出现 `rev?`、`WAIT`、`SRC_TRY` 等。对齐 Y700 的成功序列即可定位分歧点。

## 解决（v109，2026-12-25）

用 tcpm ring log 实测 9R：每次 attach 都请求 **PDO 2 (12V / 2250mA)**，在
Accept 后约 45ms 出现 `VBUS off` → `SNK_UNATTACHED` → 重新 TOGGLING；
保存日志统计：`Requesting PDO 2` 17 次，`SNK_READY` 0，`DISCOVER_IDENTITY` 0，
`DR_SWAP` 0。Y700 在同一请求可到 SNK_READY。

根因（工程结论）：**9R 在 12V 电源升级阶段 VBUS 掉电**，因此永远到不了
SNK_READY，后续 discovery/DR_SWAP/DP 均未开始。看起来是 12V transition 与
9R 供电/VBUS 检测路径不兼容，非 DR_SWAP/tcpm 逻辑。

单一变量试验 v109：sink-pdos 只保留 5V/3A（删除 9V/12V 条目），其余为
v104 的 dual data-role、try-power-source、4-lane HBR2。

v109 tcpm log（一次成功）：

```
Requesting PDO 0: 5000 mV, 3000 mA
SNK_TRANSITION_SINK -> SNK_READY [rev3]
DISCOVER_IDENTITY -> DISCOVER_SVIDS -> SVID 0xff01 -> VDO 0x00141447
SNK_READY -> DR_SWAP_ACCEPT -> DR_SWAP_CHANGE_DR -> SNK_READY
re-DISCOVER_IDENTITY
DFP_TO_UFP_ENTER_MODE -> DP enter mode
```

结果：

- `data_role=[host]`, `power_role=source [sink]`
- `card0-DP-1 = connected / enabled`，EDID 256 字节
- dp_debug: `rate=540000`, `num_lanes=4`, `refresh rate=60`,
  `pixel clock khz=533280`, `bpp=30`, active `3840x2160`
- uptime 44s 时仍 connected/enabled，无重启
- dmesg err/warn: 1 条启动期 `typec_displayport ... -71`（Y700 同样有，成功路径不受影响）

产物：

- `artifacts/bringup-v109/boot-v109.img` SHA-256
  `783ce6cd1c2d794253d30b8d1abf64c1a837b25a2060ef3684a65292a37fec8d`
- `artifacts/bringup-v109/Image-v109` `44fc8f56081fff1c2fbe3b857b114e57871082f91280f307a92dcb475bc00d8a`
- DTB `38d570208234acb4901157e2552e95f2f847daa84450588ac22c434c9e9d0ca2`
- v104（旧基线）、v97/v68/v55 回滚 boot 保留

遗留：Sink 的 9V/12V 电源升级在 9R 上仍会 VBUS 掉电，目前只广告 5V/3A；
这不影响 DP/4K60，但如需快充需另查 12V transition/VBUS 检测。

## 最终显示栈结论（2026-12-24 21:12，GNOME 51）

Ubuntu 升级到 26.10 并改用 **GNOME 51 + GDM/Wayland** 后，同一 v110 内核成功
外接 ViewSonic VG2781-4K：Mutter DisplayConfig `DP-1 3840x2160@60.000 is-current`；
dp_debug rate=540000 HBR2、4 lanes、refresh60、pixel533280。用户目视确认 4K60 正常。
因此此前内核 DP connected/enabled 但黑屏是 **Phosh/Phoc 软件路径**的问题；GNOME 51
Wayland 正常显示。Phosh 已从设备彻底移除。详见 `docs/upgrade-ubuntu-2610-gnome51.md`。

## 新基线 v110（2026-12-24，固化 v109）

- v110 = v109 DP 4K60 方案 + 清理 v107 诊断 `CONFIG_DYNAMIC_DEBUG*` +
  connector endpoint 无消费者 `data-lanes` 写回 4 + 注释从 EXPERIMENT 改 baseline。
- 实机刷入 v110 后 uptime 12.9s 验证：host+sink、orientation reverse、DP-1 connected/enabled、
  dp_debug 4-lane HBR2 @540000 / 3840x2160@60 / 533280kHz / bpp30；WiFi 5G 正常。
- `artifacts/bringup-v110/boot-v110.img` SHA-256
  `1125ff04cab01374488df06284a542a7883897ad515230b6e38b57661eeb3cd4`
  （29,274,112 B），Image `bbe6b47f74374121355b76799a6f63f180ee1f16c81ad3739b564b950cd6618e`，
  DTB `4a96abb80052af50f6d80f89624c4d66a8920e5614d9e1cc6269bd1ecf706368`。
- 已知未解决：显示器信号源 4K60 但屏幕黑（Phosh/Phoc 外屏）；sink 9V/12V 27W 未恢复。
