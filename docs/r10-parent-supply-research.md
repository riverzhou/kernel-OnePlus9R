# R10 父供电关系复核：官方 605 源码、社区方案与固件逆向

日期：2026-12-24（Asia/Shanghai）。状态：**研究完成；v51 已按用户“官方没有的可以采用社区共识”授权采纳**。
范围：只讨论 605 官方资料没有明确给出的硬件参数，重点是 R10 的 regulator
`*-supply` 父供电关系；不改动已由 605 证实的电压/电流表。

## 0. 结论摘要

1. **官方 605 源码里找不到这些 LDO 的父供电声明。** exact-605 的 kernel
   `98d452cad` 与 devicetree `9f7e396` 里都没有 PM8150/PM8150L 这三组 LDO 的
   `vdd-*-supply`/`*-parent-supply`。官方 `rpmh-regulator.c` 的
   `rpmh_regulator_init_vreg_supply()` 只是**可选**地读取
   `<regulator-name>-parent-supply`；605 DTS 没有提供这些属性。605 DTS 里少数
   `parent-supply` 是 ARC 电压 level (VDD_CX/VDD_GFX/VDD_MMCX) 或多媒体的，
   不是 LDO 的 BOB/S4/S8 输入。
2. **之前的 R10 还漏了一条。** v44 新加入面板 `vout`（PM8150L L2C）后，R10 应为
   **4 条**，不是 3 条；新漏的是 `vdd-l2-l3-supply`，值为 `<&vreg_s8c>` 的候选。
   v50 时这 4 条都没有写进 DTS；**v51 已按用户授权写入**（见第 4 节）。
3. **社区完整方案全部给出同一组候选值**（见下表），但基本是同一源流（Nura
   postmarketOS 的 8T common，minhtritt/divyam 明确继承，muling 6.12 注释明确
   “based on Nura”，后来 omnipha/上游 common 也沿用）。因此“社区一致”不等于
   多份独立证据；而且它们属于 8T/OnePlus 共同 DTS，不是 9R 单独量测。
4. **逆向固件通常也拿不到“物理父供电关系”。** 已检查 stock XBL/AOP：能找到
   `ldoa2`/`ldoc11`/`bobc1` 等 RPMh resource 名称，但没有 parent/supply 依赖表；
   这个关系是板级走线，不是固件可配置参数。逆向可以得到“上电时哪些 regulator
   有 vote / 电压是多少”，不能证明 PM8150L 的 VDD_L7_L11 在 PCB 上到底接 BOB
   还是 VPH_PWR。要本机证明，仍应看原理图/boardview 或做经过授权的硬件测量。
5. **不能只加 4 条 link：** 605 的 BOB `qcom,init-voltage`
   是 **3312000 µV**，而 v50 及以前 mainline 的 `vreg_bob` 在 v43 的只读 summary 里是
   **3032 mV**（`regulator-min-microvolt=3008000` 未被强制到 3312）。L2A=3072 mV、
   L11C=3104 mV 都高于 3032 mV。主线对 RPMh LDO 没有 `min_dropout_uV`，所以加
   `vdd-l2-l10`/`vdd-l7-l11` 父链**不会自动把 BOB 抬到 3312 mV**。v51 因此同时把 BOB
   最小电压约束改为官方 3312000 µV（见第 4 节）；这是通用 regulator min 约束，
   不改其它电压/电流。

## 1. 官方 605 源码的检索结果（可复现）

检索对象：

- exact-605 kernel worktree `/home/river/op9r/refs/official-kernel-u14`
  (HEAD `98d452cade9cddef5472fe96e878eebd5a3f61f7`)；
- exact-605 devicetree
  `vendor/qcom/proprietary/devicetree-4.19/20828/` 的 `kona-regulators.dtsi`、
  `kona-mtp.dtsi`、`kona*.dtsi` (HEAD `9f7e39681a3a0d2696624321aa458cb088f00b5c`)。

结果：

- `grep -rIn 'vdd-l2-l10|vdd-l1-l8|vdd-l7-l11|vdd-l2-l3|pm8150_l2-parent-supply'`
  在整个官方 kernel 和 20828 devicetree 中**无命中**。
- 官方 devicetree 只有这几种 `*-parent-supply`：`pm8150a_s3_mmcx_sup_level`、
  `pm8150_s3_level_{ao}`、`pm8150a_s4_level_{ao}` 等 ARC level 关系；以及
  `kona.dtsi` 中若干 CPU/GPU/多媒体节点的 `parent-supply`。没有 LDO 的
  BOB/S4/S8 输入声明。
- 官方 `rpmh-regulator.c:1663-1700` 确实支持每路可选
  `<regulator-name>-parent-supply`：找不到该属性就不建立 supply 依赖。605 DTS
  对 `pm8150_l2`、`pm8150l_l1`、`pm8150l_l2`、`pm8150l_l11` 没写。
- 也就是说，**官方不是“在别处给了值”**，而是官方软件本来就不建立这几条 LDO
  之间的 Linux 父供电模型；这几个输入脚在硬件上接到哪里，是板级原理图事实。
- 顺带确认：我们现有 DTS 的 8 条 `vdd-*-supply`（`vdd-s5`、`vdd-s6`、
  `vdd-l3-l4-l5-l18`、`vdd-l6-l9`、`vdd-l7-l12-l14-l15`、`vdd-l13-l16-l17`、
  `vdd-s8`、`vdd-bob`）**同样不在 605 官方 DTS 中**；它们来自 mainline
  `sm8250-mtp.dts`/`qrb5165-rb5.dts` 的参考板供电图。R10 只是这一套主线图里
  还没补的 4 条。加上根节点 `vreg_s4a_1p8` 的 `vin-supply`（我们自定义的 fixed
  regulator）也是建模值，不是 605 明文。

## 2. 社区/主线方案对照（候选值）

候选父链（DTS 片段，若采纳时应放在 `&apps_rsc` 相应的 `regulators-0/1` 内）：

```
vdd-l2-l10-supply = <&vreg_bob>;        /* PM8150 L2/L10 输入 */
vdd-l1-l8-supply  = <&vreg_s4a_1p8>;   /* PM8150L L1/L8 输入 */
vdd-l2-l3-supply  = <&vreg_s8c>;       /* PM8150L L2/L3 输入，v44 的 L2C vout 属此组 */
vdd-l7-l11-supply = <&vreg_bob>;       /* PM8150L L7/L11 输入 */
```

来源与独立性：

| 来源 | 版本 / 位置 | 取值 | 是否独立 |
| --- | --- | --- | --- |
| Nura/postmarketOS `sm8250-oneplus-common.dtsi` | 初始 8T commit `76be9c190acd`，后 `32c00d4a91bc` refactor；本地 `/d/GitHub/nura-sm8250-linux-community-ref` | 同上 4 条 | 这组值的源头（8T common） |
| minhtritt1996/lemonades-linux `0001` patch | 7.3.5；本地 `op9r-ref-lemonades-linux` | 同上 4 条 | 复制 Nura（README 称 DTS 按 Nura OS 7.2 架构） |
| divyam234 快照 `sm8250-oneplus-common.dtsi` | `artifacts/ref-divyam-linux/` | 同上 4 条 | 与 Nura common 文件 SHA-256 完全相同（`2fe2e90e…`） |
| muling0721/oneplus_m8250_6.12 `patches/lemonades-6.12.patch` | 2026-12-20；GitHub `muling0721/oneplus_m8250_6.12` | 同上 4 条 | 文件头写明“based on Nura/postmarketOS 7.2”；README 写 “Tested on hardware: no” |
| omnipha/linux-qualcomm-sm8250 `sm8250-oneplus-common.dtsi` | 2026-12；GitHub `omnipha/linux-qualcomm-sm8250` | 同上 4 条 | 未见独立的 9R 测量说明；与主线 common 同一套值 |
| OnePlus SM8250 common 上游化 patch v4/v6 | Frieder Hannenheim / Robert Oscilowski，2026-11/12；lists.openwall.net `linux-kernel/2026/11/05/3797`、`2026/12/07/1565` | 同上 4 条 | 针对 8T/kebab（非 9R）；不能当 9R 证据 |
| akronnos/linux_lemonades `sm8250-oneplus-common.dtsi` | 2026-09-26；GitHub `akronnos/linux_lemonades` | 没有写任何 `vdd-*-supply` | 只是精简 boot DTS，不是反证 |
| 主线参考板 `sm8250-mtp.dts` / `qrb5165-rb5.dts` | `/d/GitHub/linux-7.3` 行号 mpt 192/323/324/326，rb5 319/450/451/453 | 同上 4 条 | 其它机型参考值，仅最低级别；主线其它板也有 `vph_pwr`/`vreg_3p3`/`vreg_s3b` 等不同写法 |
| 本机 605 official 605 DTS | — | **没有这些声明** | 不能作为来源 |

结论：候选值在“所有能查到完整 regulator 段的社区方案”中一致，且与主线
SM8250 MTP/RB5 的参考板映射一致。**合理、最有根据的候选就是上表四条**。
但它们不是独立验证：从 Nura 8T common 到 minhtritt/divyam/muling/上游 common
基本是同一条传播链；8T 和 9R 虽同代相近，但 `docs/safety.md` 明确不允许把
8T 的电源拓扑直接当 9R 本机证据。所以我会把它标为“社区候选/待本机确认”，
不会在不说明的情况下当作 605 官方值。

## 3. 逆向固件的可行性

已做的初步固件取证（stock OTA 605，原始文件在 ignored 的
`downloads/le2100_14.0.0.605/firmware-update/`）：

- `xbl_ddr4/ddr5.img`（ELF AArch64，约 4 MB）和 `xbl_config_*`（约 92 KB）；
- `aop.img`（ELF ARM，203,388 B）、`abl.img`（225,280 B）、`devcfg.img` 等。

观察：

- `aop.img` 里有 RPMh resource 名称串，如 `ldoa2`、`ldoc11`、`bobc1`；
  也有 `/pm/ldoa9/...` 之类的属性路径。但全镜像没有 `parent`/`supply` 关系
  表；`xbl` 也没有 `pm8150_l2-parent-supply`/`vdd-l2-l10-supply` 等串。
- 官方 `rpmh-regulator.c` 已证明父链是 Linux DT 可选建模，而不是 RPMh 必需
  协议；硬件上每个 regulator 的输入脚由 PMIC/板级连接决定。XBL/AOP 只负责
  reset、vote、电压/模式和 PMIC OCP，不知道“Linux 里谁是谁的 parent”。
- 因此对“这四条 LDO 父链是否等于 BOB/S4/S8”这个问题，**固件静态逆向能提供的
  证据很弱**：
  - 可以逆向 XBL/AOP 得到初始 votes、上电顺序和初始电压（能验证为什么
    需要 BOB 3312 或哪些 regulator boot-on）；但不能证明 PCB 的 VDD_L2_L10、
    VDD_L1_L8、VDD_L2_L3、VDD_L7_L11 网络接到哪一路。
  - 可以读 RPMh cmd-db/日志（UniXNU/UEFI 已做过 `ldoc1` enable 的逆向例），
    看到的是 vote 目标和资源地址，不是 parent 拓扑。
- 要真正本机确认，优先级仍是：**OnePlus 9R 原理图/boardview 查 PMIC 的
  VDD_L2_L10、VDD_L1_L8、VDD_L2_L3、VDD_L7_L11 网络 -> 是否接 BOB/S4A/S8C**；
  或经授权的工程师在测试机上量测。搜索到的公开 schematic 页面部分为
  付费/自动生成的通用模板（甚至写 PCH/EC 等笔记本术语），不足以作为证据，
  未能取得可信的免费原厂原理图。

## 4. v51 执行结果（2026-12-24 08:57）

- 用户 08:52 明确允许“没有的参数可以采用社区共识”。v51（WSL `525c71a93`，
  `arm64: dts: qcom: lemonades: complete R10 parent supplies`）在
  `kernel/dts/sm8250-oneplus-lemonades.dts` 的 `&apps_rsc` 写入四条父链：
  `vdd-l2-l10-supply = <&vreg_bob>`（`regulators-0`）；
  `vdd-l1-l8-supply = <&vreg_s4a_1p8>`、
  `vdd-l2-l3-supply = <&vreg_s8c>`、
  `vdd-l7-l11-supply = <&vreg_bob>`（`regulators-1`）。
  DTS 注释明确写“community consensus; 605 does not model these LDO parents”。
- 同时将 `vreg_bob` 的 `regulator-min-microvolt` 从 3008000 改为 **3312000**，即
  官方 605 `qcom,init-voltage` 值（范围仍 3008–3960 mV）；用主线 regulator 的
  min constraint / `apply_uV` 在注册时把 3032 mV 抬到 3312 mV，为 L2A（3072 mV）
  和 L11C（3104 mV）留裕量。没有改其它电压/电流/模式。
- 构建：GCC 13.3，`BUILD_RC=0`。Image 与 v50 相同（`bac86ae2…48b2e`）；DTB
  **`a9a3c9a4c2ee58b5427abf4f0e911184373f61b2620ae6654136ee8d3801d9ae`**；boot
  `artifacts/bringup-v51/boot-v51.img`，21,291,008 B，SHA-256
  **`87edb92b041f5ef95b68773cf1d18ac320c16b656bb8d9bad3a66980a3f88e78`**，
  cmdline/initramfs 与 v49 相同。用 `fdtget`/dtc 读回：四条 supply phandle 分别
  指向 vreg_bob、vreg_s4a_1p8、vreg_s8c、vreg_bob；vreg_bob min = 0x328980
  = 3312000 µV。
- **v52/v53 已刷入（2026-12-24 09:20–09:43）**：v51 的 R10 DTS 内容随 v52 首次进实机，
  v53 切换为修正后的启动镜像，仍包含四条父链。v53 启动 `dmesg -l err,warn` 在 15s 时为 0；
  `regulator_summary` 读回 BOB=**3320 mV**（request 3312 mV，PMIC 档位取整到 3320 mV；虽然
  未恰好等于 3312），L2A=3072 mV、L11C=3104 mV；四条 supply phandle 在 DTB 内；
  USB/显示/WiFi 正常启动。未做长时间 BOB 供电压力/充放电测试；若出现异常回滚 v49
  (`443f1002…d227a`)。先前“未刷入/手机未接入”的状态已被本节取代。
- 注意：这只说明 Linux 软件父链与 DTS 已写入；**不证明实际电气 parent 正确**。
  如果 BOB/S4/S8 网络判断错误，仍可能只是多保持/依赖一条轨，但无电源电气保证。

## 5. 相关文件

- `docs/param-audit-round2-605.md`（v50 审查，原写“R10 3 条”，应以本文件更正为 4 条）
- `docs/param-remediation-605.md`（第一轮整改，R10 仍 HOLD）
- `docs/safety.md`、`AGENTS.md`（参数来源优先级）
- artifacts/audit-round2：`ota605-entries.tsv`、`uefi-lemonades.dts`、
  `nura`/`omnipha` common 的本地副本与比较结果（ignored）
