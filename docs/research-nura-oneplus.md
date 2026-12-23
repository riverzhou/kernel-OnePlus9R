# Nura fork（OnePlus 8T / 8 Pro，SM8250）主线移植 → OnePlus 9R（lemonades，20828）技术评估

- 日期：2026-12-23（Asia/Shanghai）
- 范围：只读分析 `D:\GitHub\nura-sm8250-linux-community-ref`、本机原厂 `D:\GitHub\OnePlus9R\artifacts\stock-14.0.0.605\dtb\merged-15-17.dts` / `overlay-17.dts` 与 `D:\GitHub\linux-7.3` 的 `v7.3.10` 基线；**未改参考仓库、未操作手机、未构建**。本报告仅新增本文件。
- 结论标记：**[已读]** 直接来自所读文件或原始 DTB；**[推断]** 由结构/数值对比得到的判断；**[待验证]** 需本机官方源码或只读实测。本文没有任何“已实机验证”的结论。
- 安全前提：本文所有“可复用”都只是结构与写法层面；任何电压、电流、时钟、GPIO 电平/上下拉、上电时序、亮度档位在进入可运行镜像前，都必须按 [safety.md](safety.md) 重新取自 **9R 本机证据**。8T/8 Pro 的数字不是 9R 的证据。

## 0. 结论摘要

1. **硬件同源度高的部分确实存在**：9R 原厂 DTS 的 20828 面板就是 `AMB655X`（1080×2400，120 Hz，DSC 540×30、8 bpp/8 bpc），触控是 S3908 @ i2c13 0x4b、reset TLMM 38、IRQ TLMM 39、供电 3.008 V + 1.8 V；面板 reset 75 / vout 24 / TE 66，显示 vddio=L14、vdd=L11C，按键 PM8150 GPIO6/7，以及 USB PHY、WCD938x 的部分供电轨，都与 nura kebab 的节点数值对得上。**[已读]**
2. **但 nura 的 common regulator 表不是 9R 的**：能把 9R vendor 的 `pm8150_* / pm8150a_* / pm8009_*` 与 nura 的 37 个 `vreg_*` 一一对上，其中 **19 个 min/max 不同**（18 个相同）。最危险的有：UFS 的 L17（nura 2.856–3.008 V，9R 2.496–3.008 V，init 2.496 V）、S8C（nura 固定 1.352 V，9R 1.2–1.4 V init 1.2 V）、L16（2.704–2.96 V vs 3.024–3.304 V）、S6（min 0.92 V vs 0.6 V init）等。**绝不能把 nura common 的 regulator 数值整块复制到 9R。**
3. **AMB655X 面板驱动不能直接复用**：它的 `on/off/post-on` 字节序列与 9R vendor 的 AMB655X 命令确实逐项一致，但驱动只取 `vdd`、`vddio` 两个 regulator，**没有管 9R 的 `vout`（L2C 1.28 V）与 `avdd`（固定 5.5 V，boot-on）**；`prepare` 先使能 `vdd` 后 `vddio`，与 9R vendor supply-entry 顺序（vddio→vout→vdd）不同，且没有 vendor 的 `init-delay-us=1000`；nura 的 120 Hz mode 用的是 60 Hz 的大 vblank（vtotal 3620），与 9R vendor 120 Hz 的 vtotal 2416 不一致；没有传 vendor 的 `slice-per-pkt=2`；用 pinctrl 在 probe 时就把 vout GPIO24 拉高，且驱动的 `sleep` pinctrl 实际上不会被应用。**[已读]+[推断]**
4. **S3908 触控驱动是可用的强候选，但不是原样可用**：驱动本身不写死电压（来自 DTS），Nura 仓库/commit 声称它针对 8T（不是本报告的实机验证）；但 nura kebab 的触控 pinctrl 是 8T 写法（gpio38/39 都上拉），与 9R vendor（gpio39 bias-disable、gpio38 output-low/bias-disable）不同；驱动还有未检查 reset-gpio 错误、长度/索引校验不足、带参命令长度字段 bug、`BOOTING/UPDATING` 循环无上限等问题。**[已读]**
5. **最小安全 bring-up 不应启用**：充电/电量计写入、Type-C 源角色/PD/VBUS、WiFi/BT、音频功放（TFA）、震动（aw8697）、相机/PM8008、闪光灯、GPU/DP、PCIe 等。nura common 里 `&pm8150l_flash`（300 mA 手电 / 1 A 闪光）与 `&pm8150b_vbus`（0.5–3 A）是打开的，`&gpu`、`&mdss_dp`、`&pcie0/2`、`&sound`、`&qca6390_pmu` 也都开了——这些不能跟随进入第一版 9R DTB。
6. **落地上游 v7.3.10**：最高优先级是两个新驱动 + Kconfig/Makefile + 9R 新 DTS + 显式 config；可选后置项是 TFA987x 驱动与 `sound/soc/qcom/sm8250.c` 的 TDM 改动。nura 相对 v7.3.10 的整树 diff 噪声很大（5770 个文件不同），**不可整棵 cherry-pick**；不要移植 `pinctrl-sm8250.c` 的 egpio 改动、Xiaomi 的充电/电量计驱动、`instantnoodlep`（8 Pro）DTS。
7. **证据缺口**：9R 官方内核的显示/触控驱动源码（上电顺序、`platform-panel-vout-gpio` 与 `vout-supply` 的关系）、9R 电池/充电曲线与电量计型号、MBHC 阈值、WiFi 8 路供电映射、面板 PHY 时序与 120 Hz 模式的 mainline 口径等。详见 §8。

---

## 1. 证据基线、版本与引用约定

### 1.1 Nura fork 的版本状态

| 项目 | 值 |
|---|---|
| 路径 | `D:\GitHub\nura-sm8250-linux-community-ref` |
| HEAD | `b483ab5235518cada49a23867023f47ded7aae94`；tag `sm8250-7.3.0` 同 commit **[已读]** |
| 版本 | `Makefile:2-4` 为 `VERSION=7 PATCHLEVEL=3 SUBLEVEL=0` → **7.3.0，不是我们的 v7.3.10** |
| 与 v7.3.10 的整树对比 | 我在本地比较 `git ls-tree -r` 的 blob hash：**新增 36 个文件、删除 32 个、内容不同 5770 个**。差异混有大量上游演进/其它机型改动，不能当作一个补丁队列直接搬。 |
| 无全树 `git diff v7.3.10` | 该仓库没有 v7.3.10 tag；但工作树文件齐全，逐文件读取可用。 |

与 OnePlus 直接相关的提交（`git show --stat` 均可本地读取）：

| commit | 内容 |
|---|---|
| `b13ed99b0c17` | `Input: touchscreen: add Synaptics TCM oncell S3908`：`drivers/input/touchscreen/synaptics_s3908.c`（567 行）+ Kconfig/Makefile/MAINTAINERS |
| `90d6e0473723` | `dt-bindings: input: touchscreen: document Synaptics S3908`：`syna,s3908.yaml` |
| `672d84fb1760` | `drm/panel: Add Samsung AMB655X panel driver`：`panel-samsung-amb655x.c`（473 行）+ Kconfig/Makefile |
| `6a2d3651fd79` | 面板驱动编译警告修复（删一行未用变量） |
| `76be9c190acd` / `67a5065b8f38` | kebab（8T）/ instantnoodlep（8 Pro）DTS 初版 |
| `32c00d4a91bc` | 抽出 `sm8250-oneplus-common.dtsi`（1498 行），kebab 改为覆盖 |
| `641421258ff3`、`54db31e74ffd` | TFA987x 音频功放驱动 + binding（后置可选） |
| `450378bd4b4f`、`33fb0032b028`、`a440a4c990db` | `sound/soc/qcom/sm8250.c` 的 TDM hw_params/slot 改动（后置可选） |

**仓库内 `arch/arm64/configs/defconfig` 没有开启** `CONFIG_DRM_PANEL_SAMSUNG_AMB655X`、`CONFIG_TOUCHSCREEN_SYNAPTICS_S3908`、`CONFIG_SND_SOC_TFA987X`（`git grep` 只在 Kconfig/Makefile 里命中）。所以这些驱动若要被构建，其 config 来自仓库外（Nura 自己的构建）；我们必须在 9R 的 config 里显式加上。**[已读]**
`arch/arm64/boot/dts/qcom/Makefile:368-369` 才有 kebab/instantnoodlep 的 dtb 项。

### 1.2 本机 9R 证据（归属 20828）

- `merged-15-17.dts` 共 36,845 行：base-15（`kona v2.1 SoC 20828`）+ overlay-17（`kona MTP 20828`）。
- `merged-15-17.dts:4-12`：`model = "Qualcomm Technologies, Inc. kona v2.1 SoC 20828"`、`qcom,msm-id = <0x164 0x20001>`、`qcom,board-id = <0x0 0x0>`、`oplus,dtsi_no = <0x515c>`、`oplus,pcb_range = <0x00 0x38>`；`overlay-17.dts:6` 的 `qcom,board-id = <0x10008 0x00>`。
- `0x515c = 20828`；触控节点 `project_id = <0x515c>`（`merged:29663`），面板节点名 `qcom,mdss_dsi_oplus20828samsung_amb655x_1080_2400_cmd`（`merged:22364`）。与用户给出的 project 20828、hw_version 13、8 GB、非 A/B、dtb_idx=15/dtbo_idx=17 一致。**[已读]**

**引用约定**：下文用 `common.dtsi` 指 nura 的 `arch/arm64/boot/dts/qcom/sm8250-oneplus-common.dtsi`，`kebab.dts` 指 `sm8250-oneplus-kebab.dts`；用 `merged:行号` 指 `D:\GitHub\OnePlus9R\artifacts\stock-14.0.0.605\dtb\merged-15-17.dts` 的行号。驱动文件路径在首次出现时写全，之后用文件名。

### 1.3 反编译 DTS 的数值陷阱（必须先知道）

`merged-15-17.dts` 是 dtc 反编译文本。个别 32 位属性被 dtc 当成了**字符串**，例如：

- `pm8150_l18` 的 `regulator-min-microvolt = "\0\f5"`、`qcom,init-voltage = "\0\f5"`（`merged:7243,7245`）。按字符串字面去算会得到 3,476,480；**读 raw DTB 的 big-endian cell 是 `0x000c3500 = 800,000 µV`**，`regulator-max-microvolt = 0xe09c0 = 920,000`。
- `ufshc` 的 `vcc-max-microamp = "\0\f5"` 等同为 **800,000 µA**（raw DTB）。
- 面板 supply entry 的 `vdd` min `"\0/]"`：raw big-endian 是 **3,104,000 µV**（max 3,304,000），不是字面字序算出的 6,106,880。

本报告里 vendor 的 min/max/init/current 均来自 **原始 `merged-15-17.dtb` 的 big-endian 解析**，不是对文本做小端猜测。复核时应重复这一口径；否则会把 0.8 V 读成 3.4 V。**[已读]**

---

## 2. 8T / 9R：哪些同源或强候选，哪些不能默认相同

### 2.1 强同源 / 强候选（数值对照）

| 子模块 | nura（8T） | 9R vendor | 判定 |
|---|---|---|---|
| 面板型号 | `kebab.dts:32` `compatible = "samsung,amb655x"`；解析 1080×2400、70×151 mm、120/60 Hz、4 lane、DSC 540×30、2 slices **[已读]** | `merged:22364` `qcom,mdss_dsi_oplus20828samsung_amb655x_1080_2400_cmd`；`:22445` `oplus,mdss-dsi-vendor-name = "AMB655X"`；`:22422-22423` 0x46×0x97=70×151 mm；`:22443` `dsi_cmd_mode`；`:22457-22459` slice-per-pkt 2、slice-width 0x21c=540、slice-height 0x1e=30；`:22458-22459`、`:22514` on-command 里的 0x9e PPS 与 nura 的 `9e` 负载同字节 | **同源（强）**；9R 的 panel 名称就是 AMB655X；driver 的 on/off 命令可与 vendor 对上（见 §3.1） |
| 面板 reset/vout/TE GPIO | `common.dtsi:792-807`：reset GPIO75 ACTIVE_LOW；pinctrl `panel_vout_*` 默认 gpio8，kebab 覆盖为 gpio24（`kebab.dts:156-162`）；`panel_vsync` gpio66 | `merged:22374-22376`：vout TLMM 24、reset TLMM 75、TE TLMM 66（flag 0=active high 的 downstream 语义）；pinctrl `merged:14444-14582` | 引脚号一致。**pinctrl 电平/上下拉不同**（§3.2、§5.3） |
| 触控控制器 | `kebab.dts:133-143`：i2c13@0x4b `syna,s3908`，irq TLMM 39 `IRQ_TYPE_LEVEL_LOW`，reset TLMM 38 ACTIVE_LOW；`vdd=vreg_l13a_ts_3p0`、`vcc=vreg_l1c_1p8` | `merged:29640` `synaptics_20828@4B`；`:29679` `chip-name = "S3908"`；`:29681` `compatible = "synaptics-s3908"`；`:29672-29676` reset 38 flag 1、irq 39 flag 0x2008（含 level-low bit 8）、vdd_2v8 0x2de600=3,008,000、vcc_1v8=l1c、vdd_2v8=l13 | **同源（强）**；总线 0xa94000=i2c13、0x4b、38/39、3.008 V/1.8 V 全部一致 |
| 触控几何/能力 | 未在 DTS 写死；driver 从 firmware 读 max_x/max_y、10 slots | `merged:29666-29669`：display/panel coords 0x438×0x960=1080×2400，tx/rx=0x10×0x24，max-num-support=0x0a=10 | **强候选**；driver 的 10 slots 与 vendor 的 `0a` 对上 |
| 音量键 | `common.dtsi:81-106,864-880`：PM8150 GPIO6/7，ACTIVE_LOW，debounce 15，pull-up，power-source 1 | `merged:510-534`：vol_down GPIO7 flag 1、code 0x72；vol_up GPIO6 flag 1、code 0x73；debounce 0x0f；pinctrl `merged:6466-6490`（power-source 1、pull-up、input-enable） | **一致，可直接复用** |
| 显示 vddio / vdd | `common.dtsi:795-796`：vddio=`vreg_l14a_1p8`、vdd=`vreg_l11c_3p0` | `merged:813-816` primary display：vddio=`pm8150_l14`(0x7d, 1.8 V init)、vdd=`pm8150a_l11`(0x7f, init 3.0 V)、vout=`pm8150a_l2`(0x384, 1.2 V init)、avdd=固定 5.5 V boot-on（`merged:830-839`） | 标签可对上；**vout/avdd 缺失**；vdd 的 consumer min 是 3,104,000（raw supply entry），nura 的 L11C min 3.0 V 不够（§5.1） |
| USB HS/SS PHY 供电 | `common.dtsi:1468-1486`：hsphy l5a 0.88 / l12a 1.8 / l2a 3.072；qmpphy l9a 1.2 / l18a 0.8–0.912 | `merged:18774-18830`、`18890-18910`：hsphy vdd=pm8150_l5 0.88、vdda18=l12a 1.8、vdda33=l2a 3.072；qmp vdd=pm8150_l18（`qcom,vdd-voltage-level=0xdea80=912,000`），core=pm8150_l9 1.2 （解析 phandle：0x7b/0x186/0x187/0x188/0x7c） | **强候选，数值对上**；但 Type-C/PD/PDO 部分不是同源证据（§5.4） |
| WCD938x 部分供电 | `common.dtsi:315-318`：buck/rxtx/io=`vreg_s4a_1p8`（固定 1.8 V），mic-bias=`vreg_bob` | `merged:32795-32816`：cdc-vdd-buck/rxtx/io = pm8150_s4 (0xa7, 1.8 V)；cdc-vdd-mic-bias = pm8150a_bob (0x2c8)；micbias1/3/4=1800 mV、micbias2=2700 mV（raw 0x708/0xa8c） | **供电与 micbias 数值对上**；MBHC 阈值不在 9R vendor 中（§5.5） |
| 双 TFA98xx | `common.dtsi:717-735`：@34 reset TLMM 91、@35 reset TLMM 99，ACTIVE_HIGH；vddd=`vreg_s4a_1p8`；`kebab` 用 `sound-name-prefix`/channel | `merged:30010-30026`：`tfa98xx@34`、`@35`；reset TLMM 0x5b=91 / 0x63=99 flag 0；vdd=pm8150_s4 (0xa7)；channel 0/1 | 地址、reset 引脚、1.8 V 供电一致；但 vendor 只写 `nxp,tfa98xx`，**没有具体型号**，nura 的 `nxp,tfa9874`/新 tfa987x 驱动是否适用需确认 |
| FSA4480 / SBU 开关 | `common.dtsi:702-715`：@42 `fcs,fsa4480`，vcc=`vreg_bob`，svid 0xff01 | `merged:30004-30008`：@42 `qcom,fsa4480-i2c`（下游）；无 supply、无 svid 值 | **同地址**，能对上；**vcc/svid 等不是 9R 证据** |
| 保留内存核心地址 | `common.dtsi:184-269` 16 个地址 | `merged:34474-34745` 同 16 个地址/大小逐一相同（`removed 0x80b00000+0xcd00000`、camera `0x8dc00000+0x500000`…、framebuffer `0x9c000000+0x2300000`、ramoops `0xb0000000+0x400000`） | **地址可复用**；vendor 还有额外区域与 `devinfo-size` 需处理（§5.2） |
| PM8008 LDO 范围 | `kebab.dts:82-124`：L1 528k–1.504M、L2 528k–1.3M、L3 1.5–3.4M、L4 1.8M 固定、L5/L6/L7 1.5–3.4M | `merged:29084-29175`：同上，逐个范围一致（raw：L3/L5/L6/L7 min 0x16e360=1,500,000，max 0x33e140=3,400,000） | 范围一致；但 **9R vendor 是 @8（gpio/irq）+ @9（regulators）两地址的下游布局**，mainline 是单个 `qcom,pm8008` @8（驱动内部用 addr+1 访问次地址），nura kebab 的单节点写法是正确的 mainline 形态；供电/初始值需按 9R（§5.7） |

### 2.2 不能默认相同（必须按 9R 重写或禁用）

- **所有 PMIC 电压/电流/初始模式**：§5.1 的 19 个不同项以及 `qcom,init-mode` 的数值语义（下游 0/1/2/3/4 与 mainline `RPMH_REGULATOR_MODE_*` 的枚举不是同一套）都不能照抄。
- **Battery / charger**：nura `kebab.dts:19-23` 写 4,500,000 µAh、19,575,000 µWh、4,350,000 µV；9R 的这份 merged DTS 的 battery 数据只有 `ascent_3450mah…`（`qcom,nom-batt-capacity-mah = 0xd7a = 3450`，`merged:34773-34787`，`qcom,max-voltage-uv = 0x426030 = 4,350,000`）和 `alium_860…3600mah…`（`merged:34800-34815`）两个 profile，且 SMB5 的 `qcom,default_temp_normal_vfloat_mv = 0x1153 = 4435 mV`（`merged:5893`）。这与 9R（LE2100）公开规格 4500 mAh 级电池、以及 nura 的 `simple-battery` 数值都对不上；**不要用 nura 的 capacity/voltage**，也不要把 merged 里那两条 generic profile 当作 9R 电池参数——它们只能说明“不能照抄”。**[已读]+[待验证]**
- **电量计**：nura 用 `ti,bq28z610` @i2c16 0x55（`kebab.dts:146-154`）；9R vendor 同 bus/地址的节点却是 `compatible = "oplus,bq27541-battery"`，同时带 `qcom,batt_bq28z610` 标志（`merged:30132-30137`，overlay `10341-10348`）。**不能假定 9R 就是 bq28z610**；要查 9R 官方电量计源码/型号后，才能选 mainline `bq27xxx` 的匹配项。初始不启用。
- **PM8008 的电源输入**：nura `kebab.dts:60-64` 用 `vreg_s8c_1p3` 喂 L1/L2，`vreg_bob` 喂 L3–L7；9R vendor 确实也是 s8c（0xa9）与 bob（0x2c8），但 s8c 在 9R 是 1.2 V（range 1.2–1.4，init 1.2），nura 固定 1.352 V。并且 9R vendor 的 `vdd-l1_l2` 等名称/布局不同（`merged:29084-29175`）。
- **SPKR/TFA 具体型号与音频链路**：9R vendor 只写 `nxp,tfa98xx`，`tfa_min_range=0x1388`、`tfa_max_range=0x1f40`、`tfa_channel 0/1`（`merged:30010-30026`）；nura 引入的是 `tfa987x` 新驱动（支持 9872/9873/9874）。9R 究竟是哪一颗、是否需要 TDM 修改，不是 DTS 能证明的。初始不启用。
- **MBHC 阈值**：nura common 的 `qcom,mbhc-buttons-vthreshold-microvolt = <75000 150000 237000 500000 …>` 等（`common.dtsi:303-305`）来自 8T/MTP 风格；9R vendor 只有 `qcom,msm-mbhc-hs-mic-min-threshold-mv = 0x4b = 75`、`max = 0xa28 = 2600`（`merged:32981-32982`）和 `oplus,mbhc-headset-bias-alwayon` 等，**没有 8 段按键阈值**。75 mV/2600 mV 这两项一致，但按键表没有 9R 依据。
- **WiFi/BT 供电**：9R vendor 给了 5 个 WLAN 电源（aon/dig=950 mV 在 S6；io=1.8 V 在 S4；rfa1=1.9–2.04 V 在 S5；rfa2=1.35 V 在 S8C）、还要 `wlan-ant-switch=pm8150a_l5` 1.8 V（`merged:9003-9011`）；nura 的 `qcom,qca6390-pmu` 驱动节点需要 8 路（vddio、vddaon、vddpmu、vddrfa0p95、vddrfa1p3、vddrfa1p9、vddpcie1p3、vddpcie1p9，见 v7.3.10 `pwrseq-qcom-wcn.c:309-318`）。kebab 的覆盖（`kebab.dts:164-172`）把 vddpmu/vddrfa0p95 指到 s6a，把 1p3 指到 s8c（1.352 V）、1p9 指到 s5a（1.904–2.0 V）——这些看起来合理但**不是 9R vendor 明示的映射**；vendor 的 1.35 V/1.9–2.04 V 与 nura 的 1.352/1.904–2.0 也略有差异。WiFi 初始不启用。BT 的 gpio（20/21/124）与 9R 一致（`merged:8988-8989`、`34831-34835`），但仍不在初始阶段。
- **`qcom,qca6390`（qca639x）节点**：nura `common.dtsi:167-182` 有 `compatible = "qcom,qca6390"`；v7.3.10 与 nura 树的 driver 都**没有**这个 compatible（只有 `qcom,qca6390-pmu` 被 `pwrseq-qcom-wcn` 匹配）。是死节点，应删而不是照抄。**[已读]**
- **haptics**：nura `common.dtsi:673-697` 的 aw8697 用 IRQ TLMM 118、reset 72，并且写死 `awinic,f0-preset = 1700`、`drive-level = 105` 等校准值；9R vendor（`merged:29593-29601`）的 aw8697 在 0x5a 但 **irq-gpio TLMM 0x0b=11**、reset 72、`qcom,device_id = 0x717`。**IRQ 引脚不同**，校准值无 9R 依据；而且这是大电流外设，初始禁用。
- **NFC**：nura `common.dtsi:661-671` 的 i2c1@28 nxp-nci、enable 83/firmware 110 在 9R vendor 中找不到（只有 `nfc_chipset = "SN100T"`，`merged:533-537`），不能启用。
- **console**：nura `common.dtsi:48-51,62` 把 `serial0=&uart12`、`serial1=&uart6`、stdout 设成 `serial0:115200n8`；9R vendor 的 `serial0` alias 指 `/soc/qcom,qup_uart@988000`（`merged:32`，mainline 的 uart2，且那个 geni-console 是 disabled，`merged:28934-28956`）。**不能用 nura 就把 9R 的调试串口定为 uart12**；这是低风险但未证实的项。
- **board-id**：nura common 的 `qcom,msm-id` 含 `<QCOM_ID_SM8250 0x20001>`（与 9R 一致），但 `qcom,board-id = <QCOM_BOARD_ID_MTP 0x0>, <0x0 0x0>`（`common.dtsi:43-46`）用的是 `<8 0>/<0 0>`，9R overlay 是 `<0x10008 0x0>`（即 major=1, minor=0, board=MTP）。若 bootloader 依 board-id 选 DTB，需要按 9R 的编码核对，不能沿用 nura 的值。**[待验证]**
- **instantnoodlep 是 OnePlus 8 Pro，不是 9R/8T 的同型机**：`sm8250-oneplus-instantnoodlep.dts:34` `model = "OnePlus 8 Pro"`；它用 `s6sy761` 触控 @0x48（`:653-668`）、1440×3168（`:662-663`）、`bq27411` 电量计（`:642-646`）、`bq25980` 充电（`:629-636`）、`usb_2`（`:926-947`）、`qcom,pm8150b_charger`（`:746-749`）等。**它只能作为“common 拆分方式/写法”参考，任何一个数值都不能作 9R 依据**。nura 的 common 是 8T/8 Pro 共用；9R 与 8T（kebab）更近。
- **`&vreg_f { status = "disabled"; }`**（`kebab.dts:251-253`）：8T 把 PM8009 的 regulators-2 整体 disable 了；9R vendor 的 PM8009（s1/s2/l1–l7）都在并有其 init 值（`merged:7578-7680`）。若 9R 要用 PM8009 的 camera 电源，就不能照抄 disable。

---

## 3. Nura 的 AMB655X panel 驱动审查（`drivers/gpu/drm/panel/panel-samsung-amb655x.c`）

### 3.1 驱动大致做什么，以及与 9R vendor 能对上的部分

- `module_mipi_dsi_driver()` 在 `:468`；`of_match = "samsung,amb655x"`（`:454-468`）；文件共 472 行；Kconfig `DRM_PANEL_SAMSUNG_AMB655X`（`drivers/gpu/drm/panel/Kconfig:899-907`），`depends on OF / DRM_MIPI_DSI / BACKLIGHT_CLASS_DEVICE`；Makefile:90。
- resources：`vdd`、`vddio` 两路 bulk regulator（`:32-35`）；`reset-gpios`（`:391-394`，DT 为 GPIO_ACTIVE_LOW）；4 lane RGB888；`MIPI_DSI_MODE_VIDEO_BURST | MIPI_DSI_MODE_NO_EOT_PACKET | MIPI_DSI_CLOCK_NON_CONTINUOUS | MIPI_DSI_MODE_LPM`（`:399-403`）。
- `prepare`（`:220-252`）：`regulator_bulk_enable`（按数组顺序 vdd→vddio）→ `amb655x_reset()` → `amb655x_on()` → `drm_dsc_pps_payload_pack` + `mipi_dsi_picture_parameter_set()`。
- `amb655x_reset`（`:63-71`）：gpiod 0 → 10 ms → 1 → 1–2 ms → 0 → 10 ms。DT 是 ACTIVE_LOW，所以**物理电平依次是高 10 ms、低 1–2 ms、高 10 ms**，与 9R vendor 的 `qcom,mdss-dsi-reset-sequence = <1 10 0 1 1 10>`（`merged:22424`，downstream raw 有效电平）一致。不要把它“改回”ACTIVE_HIGH。**[已读]**
- `amb655x_on`（`:73-188`）的 DCS 序列与 9R vendor 的 `qcom,mdss-dsi-on-command`（`merged:22514`）一致：关键证据包括 `0x9e` 的 128 字节 PPS 以 `11 00 00 89 30 80 09 60 04 38 00 1e 02 1c …` 开头（nura `:79-98` 与 merged 22514 的 `9e` 负载相同），`0x9d 01`、`0xb0 0x16 0xd1 0x22 0xd6 0x11`、`0xdf 0x83 0x00 0x10`、`0x2a`/`0x2b` 设为 0..0x437/0..0x95f、`0xb0 0x01 0xb7 0x4c`、`0x60 0x10`（120Hz）等；`0xf0 0x5a 0x5a` / `0xf0 0xa5 0xa5` 护航。
- `enable`（`:190-202`）：110 ms 后 `9f 5a 5a`→`29`（display on）→`13`（normal mode）→`9f a5 a5`；对应 9R vendor 的 post-on-backlight（`merged:22513`）。
- `off`（`:204-218`）：`9f 5a 5a`→`29`→20 ms→`28`→20 ms→`10`→`9f a5 a5`→150 ms；对应 vendor off-command（`merged:22512`，其中有 0x14=20 ms ×2、0x96=150 ms）。
- 两个 mode（`:270-298`）：120/60 Hz、1080×2400、htotal 1180、vtotal 3620；DSC 设置（`:414-431`）：version 1.1、slice_width 540、slice_height 30、slice_count 2、bpc 8、bpp 8<<4、block_pred_enable。

所以：**panel 的初始化/关机命令数据本身是 9R AMB655X 的直接候选**；但下面这些决定能不能安全/正确用的部分不能照抄。

### 3.2 上电、regulator、vout/GPIO 与 reset 时序——安全问题（最高优先级）

1. **只拥有 `vdd`、`vddio` 两路，缺 9R 的 `vout` 与 `avdd`**：9R vendor 的 primary display 有 `avdd-supply`（固定 5.5 V，`regulator-boot-on`、`merged:830-839`）、`vout-supply`（pm8150a_l2，range 1.2–1.304 V，init 1.2 V，`merged:814`）、`vdd-supply`（pm8150a_l11，2.9–3.304 V，init 3.0 V，`merged:815`）、`vddio-supply`（pm8150_l14，1.65–1.88 V，init 1.8 V，`merged:816`）。panel 的 supply-entry 实际要求 **vddio 1.8 V、vout 1.28 V、vdd min 3.104 V / max 3.304 V**，enable-load 分别 62000 / 62000 / 857000 µA，post-on-sleep 均 0（raw DTB 解析，节点 `merged:901-940`）。nura 的驱动 `regulator_bulk_get_const(amb655x_supplies)` 只取 `vdd`/`vddio`，因此 9R 的 vout 和 5.5 V avdd 不在任何软件控制之下——这是**功能缺口**，也可能让外部 1.2 V 负载开关/升压的上电次序完全依赖 bootloader/偶然状态。
2. **它用 pinctrl 的 `panel_vout_default` 在 probe 时就把 GPIO24 拉高**（`common.dtsi:1319-1325`，`output-high`；`:1327-1333` suspend `output-low`；`kebab.dts:156-162` 把 pins 改成 gpio24，继承了 output-high）。但：
   - 9R vendor 的对应 active state（`sde_dsi_active` 的 `panel_vout_active`，`merged:14457-14472`）**只设 drive-strength 8、bias-disable，没有 output-high**；suspend 只设 drive 2/pull-down。电平应由 mdss 的显示上电序列去设（`qcom,platform-panel-vout-gpio = <&tlmm 24 0>`，`merged:22374`），而不是 pinctrl 默认态。
   - `panel_vout_default` 是 panel 设备的 `pinctrl-0`，在 panel probe 时（早于 `prepare`、早于 regulator 上电）被 core 应用。若 gpio24 真的是 vout 使能，这会在 1.8 V/3.104 V/1.28 V 尚未稳定时先拉高使能 → **可能通过面板 IO/ESD 二极管倒灌**。这是符合“最高安全原则”的禁用理由。
   - nura 的面板驱动中**没有任何 `pinctrl_select_state()` 调用，也没有 runtime PM**；`pinctrl-1`（“sleep”）不会自动应用。所以这个 GPIO 被默认态拉高后，在 `unprepare`（`:254-268`）关掉 `vdd/vddio` 之后仍然保持高；suspend 的 `output-low` 不会生效。**这使“断电后 vout 仍使能”成为一个真实的时序问题。**
3. **regulator 使能顺序与 9R vendor 的 supply-entry 顺序相反**：nura 的数组 `{vdd, vddio}`（`:32-35`）让 `regulator_bulk_enable()` 先开 vdd（3.0–3.3 V），后开 vddio（1.8 V）。9R vendor supply-entry 顺序是 `vddio → vout → vdd`（`merged:901-940` 的 entry@0/@1/@2，raw），而且未给 post-on-sleep 延时。是否必须按该顺序，要查 9R 官方 `mdss_dsi_panel_power_on()`；在没查到之前，**不能按 nura 的顺序直接上电**。
4. **完全没有 vendor 的 `qcom,mdss-dsi-init-delay-us = <0x3e8>`（1000 µs，`merged:22415`）**：nura `prepare` 在 `regulator_bulk_enable` 返回后立刻进 `amb655x_reset()`，而 reset() 的第一步是 `gpiod_set_value(0)`，在 ACTIVE_LOW 下是**释放** reset；然后才 usleep 10 ms。也就是说：上电后立即释放 reset，且没有任何 1 ms 级延时。这个 1 ms 在官方 mdss 里是在“上电之后、复位之后”还是“复位之后、初始化命令之前”，需用 9R 官方源码确认；但无论哪种位置，当前驱动都没有实现它。不能省略。
5. **reset 的电气状态**：`probe` 用 `devm_gpiod_get(dev, "reset", GPIOD_OUT_HIGH)`（`:391`），ACTIVE_LOW 下是物理低（复位有效）；prepare 里 `regulator_enable` 后才走 vendor 序列。这一点方向是对的，但 probe 时 pinctrl default 仍是 bias-disable、drive 8（`common.dtsi:1305-1317`），与 vendor 的 active state 相同。**reset 线本身没有大问题，问题在 vout 与延时。**
6. **vdd 电压下限**：vendor panel supply-entry 要求 vdd ≥ 3.104 V；nura 的 `vreg_l11c_3p0` min=3.0 V（`common.dtsi:565-570`）。若 mainline regulator core 把 consumer 约束写成 3.0 V，就低于 9R 的 panel 规格。9R 应把 L11 的 min 取 3.104 V（panel consumer 的约束）而不是 2.9/3.0。**[已读]**
7. **背光默认值**：vendor `qcom,mdss-brightness-default-level = 0x168 = 360`、`max-level = 0xfff = 4095`、`normal-max = 0x7ff = 2047`（`merged:22377-22379`）。nura `amb655x_create_backlight()` `brightness=360`、`max_brightness=1023`（`:362-366`）——默认 360 对，max 1023 比 vendor normal max 2047 保守。**初始可保留 360、max 不超过 2047；不要暴露 HBM/AOD/4095；不要用 8T 的 OPlus 亮度曲线**（vendor 有 `oplus,fod-brightness` 表，未实现）。驱动里改 `dsi->mode_flags` 时没有加锁，`mipi_dsi_dcs_set_display_brightness_large` 失败后不恢复 LPM 位（`:319-351`），应修。

### 3.3 模式 / DSC / 亮度

- **120 Hz mode 与 9R vendor 不一致（重点）**：
  - nura `amb655x_120_mode`（`:270-283`）与 `amb655x_60_mode`（`:285-298`）都用 `vtotal = 2400 + 1208 + 4 + 8 = 3620`，`htotal = 1180`；只是 clock 取 `(htotal*vtotal*120/1000)=512,592 kHz` 与 `*60/1000=256,296 kHz`。
  - 9R vendor `timing@1`（120 Hz，**default**，`merged:22450-22535`）：`qcom,mdss-dsi-v-front-porch = 4`、`v-back-porch = 8`、`v-pulse-width = 4` → **vtotal = 2416**；`qcom,mdss-dsi-panel-clockrate = 0x4190ab00 = 1,100,000,000`；`:22533-22535`。
  - 9R vendor `timing@0`（60 Hz，`merged:22538-22622`）：`v-front-porch = 0x4b8 = 1208` → **vtotal = 3620**，同样的 1.1 GHz clockrate（`:22621-22622`）。
  - 即：nura 的 60 Hz porch 与 9R timing@0 一致；**nura 的 120 Hz mode 是把 60 Hz 的 1208 行 vblank 用到 120 Hz**，9R 的 120 Hz 应该是 4 行 vfront/2416 total。mainline msm 不用 vendor 的 `qcom,mdss-dsi-panel-clockrate` / `qcom,mdss-dsi-panel-phy-timings`，而是从 `mode.clock` → `dsi_get_pclk_rate()`（`v7.3.10 drivers/gpu/drm/msm/dsi/dsi_host.c:613-641`）自行算 PHY；所以必须按 9R 的 timing 重建 mode 并重新核对算出的 bit clock。**不能把 nura 的 120 Hz mode 直接用于 9R。**
  - 初始建议只用 9R timing@0 的 60 Hz 重建 mode（先把 vblank/clock 对清），或至少不使用 dynamic switch；vendor 默认是 timing@1（120 Hz），但用于 bring-up 可以 deliberately 选 60 Hz，前提是它对应 vendor 原值。
- **DSC `slice_per_pkt=2` 没有传**：vendor `qcom,mdss-dsc-slice-per-pkt = <2>`（`merged:22457`）；nura 只设了 `slice_count=2`，但 `dsi->mode_flags` 没带 `MIPI_DSI_MODE_DSC_ALL_SLICES_IN_PKT`。v7.3.10 msm 在 `dsi_host.c:1727-1733` 只有带该 flag 时才令 `dsc_slice_per_pkt = slice_count`，否则是 1。nura 自己的 TODO 也写“Pass slice_per_pkt = 2”（`:420`）。**要用 9R 的 slice-per-pkt=2，需要加上该 flag（或审查 msm 版本是否自动处理）。**
- **DSC 参数结构只填了 7 个字段**：probe 只初始化 version/slice_width/slice_height/slice_count/bpc/bpp/block_pred（`:417-431`）；`pic_width/pic_height/initial_xmit_delay/...` 等要等 msm `dsi_populate_dsc_params()`（`dsi_host.c:1880-1923`）回填。这个"共享结构被 host 回填"的用法是 msm 的常见做法，但**回填时机要与 `amb655x_prepare()` 的调用顺序吻合**；并且 `amb655x_prepare()` 在 `amb655x_on()` 已经通过 0x9e 写入 vendor PPS 后，又调用 `mipi_dsi_picture_parameter_set()` 发一遍由 `ctx->dsc` 打包的 PPS（`:243-249`）。若 host 已回填且 `convert_rgb=1/block_pred=1`，两遍 PPS 可能等价（vendor PPS 的 pps_4=0x30 与 convert_rgb|block_pred 一致）；**若 `dsi_populate_dsc_params` 还没跑，就会发一份 RC/width 全 0 的 PPS**。建议在 9R 上先直接删除这次重复 PPS（保留 vendor 0x9e），或验证两次完全等价、且顺序在 host populate 之后。**[待验证]**
- **mode flags 未覆盖 vendor 的 BLLP/EOF 等**：vendor 有 `qcom,mdss-dsi-bllp-power-mode`、`bllp-eof-power-mode`、`qcom,mdss-dsi-te-using-te-pin`、`te-dcs-command=1`（`merged:22419-22420`、`22431-22432`）；nura 的 mode_flags 没有 BLLP/EOF 相关位，DTS 也没给 TE GPIO 给 mainline。`set_tear_on` 在驱动里有（`:124`）。**TE/BLLP 是否需要按 vendor 配置，待 mainline msm 的行为核对**；不能假定没问题。
- **亮度/背光 API**：`BACKLIGHT_RAW`，不是 hardware backlight 类，最大 1023（见 §3.2）。初始建议固定 vendor 默认 360。`amb655x_bl_update_status()` 修改 `mode_flags` 去掉 LPM 后重发；失败不恢复（`:325-331`）。

### 3.4 其它健壮性/代码问题（非全部和安全有关）

- `amb655x_get_current_mode()`（`:42-61`）直接 `connector->state->crtc->state`，`connector->state`、`crtc`、`crtc_state` 有空指针检查不完整（`if (!crtc_state)` 在解引用 `crtc` 之后才做）；`prepare` 时若无 crtc/无锁状态，可能 oops。建议改为从 panel 的 connector 状态或构造参数取 mode，或至少加 NULL 检查/按要求加锁。
- `amb655x_prepare()` 在 `mipi_dsi_picture_parameter_set()` 失败时直接 return，**没有** `gpiod_set_value(1)` + `regulator_bulk_disable`（`:245-249`），面板停在半初始化、regulator 开启、reset 释放状态。失败路径应与 `amb655x_on` 失败路径（`:235-241`）一致。
- `mipi_dsi_dcs_write_seq_multi(..., MIPI_DCS_WRITE_CONTROL_DISPLAY, 0x20)` 在 `amb655x_on` 中写了两次（`:164-165`、`:184-185`），像是生成器冗余；无害但建议核对 vendor on-command 的尾部再清理。
- `amb655x_on()` 里 `int cur_vrefresh = amb655x_get_current_mode(ctx);` 声明在语句后（`:170`），C99/GNU11 可编译；但 `get_current_mode` 返回负错误值时会被当成 60 Hz（`!=120` 分支），没有报错。
- 未做 panel ID/status 校验：vendor 有 `qcom,mdss-dsi-panel-status-command = [06 01 00 01 05 00 02 0a 00]`、`status-value = <0x9c>`（`merged:22401-22403`），读 0x0A 期望 0x9c；nura 驱动不读 ID 就直接发全部初始化命令。用于 9R 前建议先读 ID（LP 模式）确认是 AMB655X；至少不要把初始化命令发给不匹配的面板。
- `amb655x_get_modes()` 连续调用两次 `drm_connector_helper_get_modes_fixed()`；v7.3.10 该 helper 会给**每个** mode 都加 `DRM_MODE_TYPE_PREFERRED`（`drivers/gpu/drm/drm_probe_helper.c:1177`），于是 120 与 60 都会是 preferred（多 preferred 的语义不干净）。如需默认 60 Hz，应自己处理 mode 类型/顺序，不能依赖“先调用的就是默认”。

### 3.5 用于 9R 必须做的修改（按优先级）与“能否直接复用”

**结论：不能直接复用；可复用的是 0x9e PPS、on/off/post-on 命令数据与 mode 骨架。** 需要的修改：

1. （安全，阻断）先不启用面板驱动，直到 9R 官方内核的 mdss power sequence 被读到：确认 `vout-supply` + `qcom,platform-panel-vout-gpio` 的关系、上电顺序、`init-delay-us`。若不能确认，`vdd`/`vddio`/`vout` 都不应改 bootloader 状态。
2. （安全）把 `vout` 作为 `regulator_bulk_data` 加入（`vout-supply = <&vreg_l2c_1p2>` 或按 vendor 的 1.28 V consumer 约束）；按 vendor supply-entry 的顺序（vddio→vout→vdd）enable；不要用 pinctrl 默认态拉高 GPIO24；把 `panel_vout_*` 从 panel `pinctrl-0` 里去掉或改成只有 bias/drive 的 vendor active/suspend state，并在 driver 的 prepare/unprepare 中显式按 vendor 的 gpio 时序控制（如需）。`avdd` 是 fixed/boot-on，按 vendor 只引用不改。
3. （安全）加 `usleep_range(1000, ...)`/`qcom,mdss-dsi-init-delay-us` 等 vendor 延时；核对 reset 序列与 `regulator` 到 reset 的时间；`unprepare` 的先后（off 命令→reset→关 regulator→vout/avdd 的处置）按 9R 源码。
4. （正确性）只用 9R vendor timing 重建 mode：120 Hz vfront 4（vtotal 2416）、60 Hz vfront 1208（vtotal 3620），并核对 mainline 推导的 bit clock 与 vendor 的 1.1 GHz/PHY timings。先只启用 60 Hz mode，不用 dynamic switch。
5. （正确性）加上 `MIPI_DSI_MODE_DSC_ALL_SLICES_IN_PKT`（slice-per-pkt=2）；确认 `dsc` 结构回填/`mipi_dsi_picture_parameter_set` 的时机，建议先去掉重复 PPS 调用。
6. （正确性）背光默认 360；`max_brightness` 不超过 vendor normal-max 2047（nura 的 1023 可保留但不要当作 vendor 最大）；不实现 HBM/AOD/FOD；修 `mode_flags` 的错误路径。
7. （健壮性）加 panel ID 读取/校验；修 get_current_mode 空指针；修 prepare 的 PPS 失败路径；核对 TE/BLLP 覆盖。
8. 归位后检查 DTS：`vdd` 限值取 vendor consumer 的 3.104–3.304 V，而不是 nura 的 3.0 V；`vddio` 1.8 V 可用；reset GPIO75 ACTIVE_LOW 的语义保留（驱动用 0/1/0 是正确的反极性配合）。

---

## 4. Nura 的 S3908 touch 驱动审查（`drivers/input/touchscreen/synaptics_s3908.c`）

### 4.1 工作方式

- TCM oncell over I2C；在 i2c13 0x4b 上；`interrupts-extended = <&tlmm 39 IRQ_TYPE_LEVEL_LOW>`、`reset-gpios = <&tlmm 38 GPIO_ACTIVE_LOW>`、`vdd = vreg_l13a_ts_3p0`（3.008 V）、`vcc = vreg_l1c_1p8`（1.8 V）（`kebab.dts:133-143`）。
- 供电 `tcm_power_on()`（`:440-455`）：`regulator_bulk_enable([vdd, vcc])` → reset 置 1（物理低，assert）→10 ms→置 0（释放）→80 ms。`probe` 先用 `devm_gpiod_get(..., GPIOD_OUT_LOW)`（`:484`）→ ACTIVE_LOW 下 **物理高，即先释放 reset**，然后才在 `tcm_power_on` 里使能电源并给复位脉冲。与 9R vendor 的 `ts_reset_active` pinctrl（gpio38 output-low、bias-disable，`merged:13830-13847`）相比，这个“上电前 reset 为高”的初始状态不同。建议把初始请求改成 `GPIOD_OUT_HIGH`（ACTIVE_LOW 下物理低），上电后再走 vendor 时序。
- 中断：`devm_request_threaded_irq(..., NULL, tcm_report_irq, IRQF_ONESHOT, ...)`（`:495-498`）；触发类型来自 DT（level low，vendor 的 `0x2008` 也含 level-low bit）。线程 handler 每次 `i2c_transfer` 读 256 字节（`:349`），解析 `struct tcm_message_header { marker, code, __le16 length }`（`:81-85`）；只处理 `REPORT_TOUCH` 等 code；在 `completion_done()` 为真且 code=TOUCH 时解析触摸。
- `tcm_hw_init()`（`:395-438`）：发 `TCM_RUN_APPLICATION_FIRMWARE (0x14)` 等 `IDENTIFY (0x10)`，检查 `mode == MODE_APPLICATION (0x01)`；之后循环 `TCM_GET_APPLICATION_INFO (0x20)` 直到 status 不是 BOOTING(1)/UPDATING(2)；从 `app_info.max_x/max_y` 取范围。报告格式硬编码（`:239-267` 注释）：默认 report config（`11 08 1e 08 0f 01 04 01 06 04 07 04 …`），因为 8T 固件的 `TCM_SET_TOUCH_REPORT_CONFIG` 不支持（commit message）。
- `input_set_abs_params` 用 firmware 的 max_x/max_y，`input_mt_init_slots(..., 10, INPUT_MT_DIRECT | INPUT_MT_DROP_UNUSED)`（`:517-525`）；`touchscreen_parse_properties` + `touchscreen_report_pos(..., true)`；上报 x/y/width/pressure。

### 4.2 电气 / 时序 / IRQ 上的问题，以及 9R 需要的差异

1. **pinctrl 是 8T 写法，必须改成 9R vendor 的**：nura `common.dtsi:1376-1388` 的 `ts_int_default` 把 **gpio38 和 gpio39 都设成 gpio、drive 2、bias-pull-up**；`ts_rst_suspend` 是 gpio38 pull-down。`kebab.dts:140-142` 只写 `pinctrl-names = "default"` 却给了 `pinctrl-1 = <&ts_rst_suspend>`（**pinctrl-1 没有名字，不会被使用**）。
   9R vendor（`merged:13795-13855`）：
   - `ts_int_active`：gpio39，function gpio，drive 2，**bias-disable**（无 pull）；
   - `ts_reset_active`：gpio38，function gpio，drive 2，**output-low，bias-disable**；
   - 另有 `ts_int_suspend`/`ts_reset_suspend`（bias-disable / output-low）。
   把 gpio39 加 pull-up 与 vendor 的 bias-disable 不一致（虽然对 level-low IRQ 是“拉高防误触”，但这是 9R 电气参数，不能自造）；把 `output-low` 改成靠 gpiod 默认（nura 的 `GPIOD_OUT_LOW` 在 ACTIVE_LOW 下是物理高）更是相反。**要按 9R pinctrl 重建 pinctrl-0/1 与 `pinctrl-names`，并修 driver 初始 reset 状态。**
2. **i2c13 速率**：nura `kebab.dts:129` 设 `clock-frequency = <400000>`；9R vendor `i2c@a94000`（`merged:29623`）没有显式 `qcom,clk-freq-out`。i2c 速率不是 9R 证据，需要从 9R 官方触控驱动/实测确认。初始不要贸然把总线提到 400 kHz；mainline 的 i2c-geni 默认频率也要查（可用更保守的默认）。
3. **没有 suspend/resume、runtime PM**：`#include <linux/pm_runtime.h>`（`:19`）但从未调用；`tcm_input_open/close` 只是发 `TCM_ENABLE_REPORT`/`TCM_DISABLE_REPORT`（`:222-237`），电源保持开启。nura `tcm_power_off`（`:214-220`）在 remove 时 `disable_irq` 后直接打 regulator，未先拉 reset；且对它而言 `pinctrl-1` 不会被应用（同 §3.2）。不直接导致损坏，但“屏幕休眠/关屏时触控仍通电且中断使能”不符合最小化状态；建议初始阶段只读、不追求功耗。
4. **供电顺序**：`regulator_bulk_enable([vdd(3.008V), vcc(1.8V)])`（`:444-447,477-480`）没有 9R 官方触控驱动的时序依据；vendor 节点的 supply 名是 `vdd_2v8`、`vcc_1v8`（`merged:29675-29676`），我们映射为 mainline 的 `vdd`/`vcc`。上电先后、reset 时序要查官方 `synaptics-s3908` 驱动；在没查到之前不能认为 nura 的 3.008→1.8→reset 就是 9R 的。
5. **vendor 的 `vdd_2v8_volt = 0x2de600 = 3,008,000`**（`merged:29674`）与 L13 一致；`touchpanel,int-mode=1`、`touchpanel,max-num-support=10`、coords、tx/rx 一致。这些是“强候选”的依据，但不能替代驱动时序源码。

### 4.3 驱动代码问题（用于 9R 前建议修）

| 位置 | 问题 | 影响 / 建议 |
|---|---|---|
| `:484` | `devm_gpiod_get(..., "reset", ...)` 的返回值**没有 `IS_ERR` 检查** | DT 缺 reset 时会传 ERR_PTR 给 gpiod_set → oops；应 `dev_err_probe` 并返回。 |
| `:136-156` | `tcm_send_cmd()` 用 `msg.len = 1 + cmd->length`，但 `struct tcm_cmd { u8 cmd; __le16 length; u8 data[]; }` 的 length 字段本身占 2 字节（且有 padding）；无参命令实际只发 1 字节 cmd，**带参命令会少发 2 字节且可能错位** | 当前只用无参命令所以“能工作”；换成 9R/新固件若需要带参命令就会协议错。建议按 TCM 协议重写发送：`3 + length`、packed 结构，或用 TCM 官方示例；无参是否省略 length 需 9R 官方驱动确认。 |
| `:369` | `len = le32_to_cpu(header->length);` 对 `__le16` 用了 le32 | 小端主机结果相同（零扩展），但类型/可移植性差；改用 `le16_to_cpu`。 |
| `:291-301` | `len -= sizeof(header)` 后若 `len < 1`，`(len - 3)`/`(len - 1)` 是 **size_t 下溢**；`:295-296` 检测到 `(len-3) % sizeof(point)` 只 `dev_err` 不返回；`:301` 循环 `(len-1)/sizeof(*point)` 可能极大 → 越界读栈并套 `input_mt_slot` | 触摸固件异常/总线噪声时可能 kernel 内存破坏。应在用前校验 `len >= 1 + N*12` 并 `return`。 |
| `:315-325` | `idx` 是 4 bit（0–15），driver `input_mt_init_slots(..., 10)`；`input_mt_slot(tcm->input, idx)` 前无 `idx < 10` 检查 | idx≥10 时可能越界写 input_mt slots。加范围检查（并只报告 0..9）。 |
| `:420-428` | `do { ... } while (status == BOOTING || UPDATING)` 无重试上限 | 固件一直 booting 时 probe 永不返回；应有限次超时。 |
| `:349-353` | IRQ handler 每中断固定读 256 字节，并做 `print_hex_dump_bytes`（`:372-373`） | 正常路径的调试打印量很大（默认 loglevel 下也有开销）；可选 `dev_dbg` 控制。 |
| `:489-500` | 先 request IRQ 再 `tcm_hw_init`；`tcm_hw_init` 用 completion 等 IRQ | 初始化期间若有 TOUCH 报告，可能被当成 GET_APPLICATION_INFO 的“响应”返回（`tcm_read_message` 无消息类型匹配检查）→ 读回 status 乱；建议 hw init 阶段在 IRQ 中过滤/单独处理。 |
| `:214-220` | `tcm_power_off` 先 `disable_irq` 后 `regulator_bulk_disable`，没有 reset | 可能在未复位的情况下掉电；对 9R 按 vendor 的 power-off 顺序来。 |
| 全文件 | 无 runtime PM；没有 suspend/resume 回调 | 触控一直通电/中断；用户态休眠无法省电。可后续再做，初始不要靠它保证安全。 |

### 4.4 用于 9R 的修改清单与“能否直接复用”

**结论：驱动是强候选，但必须改 DTS + 上述 driver 问题；不能“原样可用”**。需要：

1. i2c13@0x4b 的 9R 节点：`interrupts-extended = <&tlmm 39 IRQ_TYPE_LEVEL_LOW>`、`reset-gpios = <&tlmm 38 GPIO_ACTIVE_LOW>`、`vdd-supply = <&vreg_l13a_ts_3p0>`（3008000）、`vcc-supply = <&vreg_l1c_1p8>`（1800000）。不要从 nura 抄 `vdd_2v8`/`vcc_1v8` 的下游名字。
2. pinctrl 改用 9R vendor 的 gpio39 `bias-disable`、gpio38 `output-low` + `bias-disable`、drive 2；`pinctrl-names = "default"`（以及如驱动会切换再加 `"sleep"`）；删掉没有名字的 `pinctrl-1`。
3. driver 修：reset-gpiod 错误检查、初始 reset 主动拉低、`le16`、长度/idx 校验、boot 循环上限、带参命令长度字段；是否提交 upstream 需按 `syna,s3908.yaml` 做 `dtbs_check`。
4. 9R 的 firmware/report config 需核对：driver 硬编码了 8T 的 default report config（`:239-267`），commit message 说 8T 固件不支持 `TCM_SET_TOUCH_REPORT_CONFIG`。9R 的 S3908 固件版本/报告配置是否相同不能由 vendor DTS 证明；需读 9R 官方触控源码/固件或先只读确认。
5. 先用 `syna,s3908` 的 binding（`Documentation/devicetree/bindings/input/touchscreen/syna,s3908.yaml`，nura commit 90d6e0473723）校验；该 binding 的 required 里写死了 reset-gpios/vdd-supply/vcc-supply，9R 节点要满足它。
6. 初始阶段（显示尚未验证时）不建议启用触控；等显示/电源稳定后再单变量启用。

---

## 5. nura common DTS 各块：哪些可按 9R 证据改写复用

### 5.1 regulator（`common.dtsi:324-639`，另有 `common.dtsi:271-295` 的 fixed 轨）

`common.dtsi` 的 `regulators-0/1/2` 与 9R vendor 的 `pm8150_* / pm8150a_* / pm8009_*` 逐 label 对上后，37 个可比较的 regulator 中 **18 个 min/max 相同、19 个不同**。下表数值单位为 µV，“9R init”为 vendor 的 `qcom,init-voltage`（raw DTB big-endian）。`vreg_s4a_1p8` 是 upstream/nura 的 fixed stub（1.8 V，always-on，不控制硬件），9R 的 `pm8150_s4` 也是 1.8 V init（range 1.8–1.92）→ 作为“保留 bootloader 的 1.8 V”可以，但它不是 RPMH 模型，不能当可调轨用。`vreg_s6c_0p88` 在 nura 里**只定义、无消费者**（grep 只出现在定义处），9R 也没有对应的 s6c 电压轨；不需要照搬。**[已读]**

| nura label（nura 行） | nura min–max | 9R vendor（merged 行）min–max；init | 结论 |
|---|---|---|---|
| vreg_s5a_1p9 (344) | 1904000–2000000 | pm8150_s5 (6899): 1824000–2040000; 1824000 | **不同**（nura min +80 mV） |
| vreg_s6a_0p95 (351) | 920000–1128000 | pm8150_s6 (6913): 600000–1128000; 600000 | **不同**（nura min +320 mV） |
| vreg_l2a_3p1 (358) | 3072000–3072000 | pm8150_l2: 3072000–3072000 | 同 |
| vreg_l3a_0p9 (365) | 928000–932000 | pm8150_l3: 928000–932000 | 同 |
| vreg_l5a_0p88 (372) | 880000–880000 | pm8150_l5: 880000–880000 | 同 |
| vreg_l6a_1p2 (379) | 1200000–1200000 | pm8150_l6: 1200000–1200000 | 同 |
| vreg_l7a_1p8 (389) | 1704000–1800000 | pm8150_l7: 1704000–1800000 | 同 |
| vreg_l9a_1p2 (396) | 1200000–1200000 | pm8150_l9: 1200000–1200000 | 同 |
| vreg_l10a_1p8 (403) | 1800000–1800000 | pm8150_l10: 1800000–2960000; init 1800000 | 不同（nura 上限更低） |
| vreg_l12a_1p8 (410) | 1800000–1800000 | pm8150_l12: 1800000–1800000 | 同 |
| vreg_l13a_ts_3p0 (417) | 3008000–3008000 | pm8150_l13 (7148): 3008000–3008000 | 同（触控 vdd） |
| vreg_l14a_1p8 (424) | 1650000–1880000 | pm8150_l14: 1650000–1880000; init 1800000 | 同 |
| vreg_l15a_1p8 (431) | 1800000–1800000 | pm8150_l15: 1800000–1800000 | 同 |
| vreg_l16a_2p7 (438) | 2704000–2960000 | pm8150_l16 (7205): 3024000–3304000; 3024000 | **不同（大）** |
| vreg_l17a_3p0 (445) | 2856000–3008000 | pm8150_l17 (7223): 2496000–3008000; 2496000 | **不同（UFS VCC 的 init 2.496 V 被 nura 提到 2.856 V）** |
| vreg_l18a_0p92 (455) | 800000–912000 | pm8150_l18 (7241): 800000–920000; 800000 | 不同（上限 8 mV） |
| vreg_s8c_1p3 (481) | 1352000–1352000 | pm8150a_s8 (7339): 1200000–1400000; 1200000 | **不同（nura 固定 1.352 V）** |
| vreg_bob (488) | 3008000–4000000 | pm8150a_bob (7553): 3008000–3960000; init 3312000 | 不同 |
| vreg_l1c_1p8 (495) | 1800000–1800000 | pm8150a_l1 (7355): 1800000–1800000 | 同 |
| vreg_l2c_1p2 (502) | 1200000–1200000 | pm8150a_l2 (7372): 1200000–1304000; init 1200000 | 不同（上限；vout 1.28 V 需要到 1.28） |
| vreg_l3c_0p8 (509) | 800000–800000 | pm8150a_l3: 800000–1200000; 800000 | 不同（上限） |
| vreg_l4c_1p7 (516) | 1704000–2928000 | pm8150a_l4 (7408): 1800000–2800000; 1800000 | 不同 |
| vreg_l5c_1p8 (523) | 1800000–2928000 | pm8150a_l5 (7426): 1800000–2800000; 1800000 | 不同 |
| vreg_l6c_2p96 (530) | 1800000–2960000 | pm8150a_l6: 1800000–2960000 | 同 |
| vreg_l7c_cam_vcm0_2p85 (537) | 2856000–3104000 | pm8150a_l7: 2856000–3104000 | 同 |
| vreg_l8c_1p8 (544) | 1800000–1800000 | pm8150a_l8: 1800000–1800000 | 同 |
| vreg_l9c_2p96 (551) | 2704000–2960000 | pm8150a_l9: 2704000–2960000 | 同 |
| vreg_l10c_3p0 (558) | 3000000–3000000 | pm8150a_l10 (7513): 3000000–3312000; 3000000 | 不同（上限） |
| vreg_l11c_3p0 (565) | 3000000–3304000 | pm8150a_l11 (7532): 2900000–3304000; 3000000 | 不同（nura min 3.0；panel consumer 要 ≥3.104） |
| vreg_s2f_0p95 (583) | 900000–952000 | pm8009_s2 (7592): 512000–1100000; 512000 | **不同（nura 固定 0.9–0.952）** |
| vreg_l1f_1p1 (590) | 1104000–1104000 | pm8009_l1 (7609): 1100000–1100000 | 不同（+4 mV） |
| vreg_l2f_1p2 (597) | 1200000–1200000 | pm8009_l2 (7627): 1100000–1100000 | **不同（nura 1.2 V vs 1.1 V）** |
| vreg_l3f_1p05 (604) | 1056000–1056000 | pm8009_l3 (7645): 1050000–1050000 | 不同（+6 mV） |
| vreg_l4f_1p05 (611) | 1056000–1056000 | pm8009_l4 (7663): 1050000–1050000 | 不同（+6 mV） |
| vreg_l5f_2p8 (618) | 2800000–3000000 | pm8009_l5: 2800000–3000000 | 同 |
| vreg_l6f_2p8 (625) | 2800000–3000000 | pm8009_l6: 2800000–3000000 | 同 |
| vreg_l7f_1p8 (632) | 1800000–1800000 | pm8009_l7: 1800000–1800000 | 同 |

**必须按 9R 重建而不是从 nura 抄的补充项：**

- 9R vendor 还有 nura 没建模的 `pm8150a_s7`（348000–1000000, init 348000，`merged` raw）、`pm8009_s1`（1200000，`merged:7578`）；不确定消费者时**保持 bootloader 状态**，不要加。nura 还有未定义的 `l1a/l4a/l8a/l11a` 等；9R vendor 也没有。
- 9R UFS 节点另有 `qcom,vccq-parent-supply = <0xa9>`（= pm8150a_s8）与 `qcom,vccq-parent-max-microamp = 210000`（`merged:6692-6693`，raw 0x33450）。nura common 的 ufs 块（`:1438-1447`）没有这两项；要支持 UFS，需按 9R 补上 parent 关系（v7.3.10 的 ufshc 是否接受这两个属性需查）。UFS `vcc-max/vccq-max/vccq2-max` 均为 800000（raw 0xc3500）。
- `qcom,init-mode`：nura 使用 mainline `RPMH_REGULATOR_MODE_*` 名称（如 HPM=3），9R vendor 是下游数字 `qcom,init-mode`（0x02 等，且有 0/1/2/3/4 与 `qcom,set=1/2/3` 的 AO/SO 分裂节点）。**不能把这些数字直接套 mainline enum**；要按 9R 对应 consumer / RPMH 资源名重新确定（或在无法确定时用 mainline 默认/boot 值）。
- `regulator-always-on`/`boot-on`：nura common 的 `vreg_s4a_1p8` 固定 always-on、`vph_pwr` 3.7 V always-on 可保留（结构）；不要给别的轨添加 always-on。

### 5.2 reserved-memory、gpio-keys、framebuffer、console

- **reserved-memory（`common.dtsi:184-269`）**：16 个 no-map 地址/大小与 9R vendor（`merged:34474-34745`）逐一相同，包括 `removed 0x80b00000+0xcd00000`、`camera 0x8dc00000+0x500000`、`wlan 0x8e100000+0x100000`、ipa、gpu、npu、video、cvp、cdsp、slpi、adsp、spss、cdsp_secure_heap、`framebuffer 0x9c000000+0x2300000`、`ramoops 0xb0000000+0x400000`（record/console/ftrace 0x40000、pmsg 0x200000）。**地址可复用**；但是：
  - 9R vendor 的 `ramoops` 还带 `devinfo-size = <0x1000>`（`merged:34724`）；nura 没有。这是 debug 大小，不是电气；建议对齐。
  - 9R vendor 另有 `kboot_uboot_logmem@9FE00000`（0x200000，`merged:34487-34492`）、`disp_rdump_region@9c000000`（0x800000，与 framebuffer 重叠，debug 用）、`dfps_data_region@9E300000`（0x100000）（`merged:34656-34669`）。它们不是 mainline 必需的 no-map，但若不保留，内核可能把 9FE00000 处 OPLUS XBL/UEFI log 或 dfps 数据覆盖；对硬件安全不直接，但建议在 9R DTS 中显式保留 vendor 的 `kboot_uboot_logmem`，并决定 dfps/rdump 的取舍。nura 的 `framebuffer_mem` 带 `no-map`（`:255-258`），vendor 的 `cont_splash_region` 没有 `no-map`（`merged:34645-34650`）；对 simplefb 可工作，但“no-map 的 framebuffer region 仍可被 simplefb 使用”需按 mainline 规则确认。
  - 9R vendor 的 `removed_mem` 等是 base+overlay 的最终值，别拿 upstream MTP 的 0x80b00000+0x5300000 等旧值（nura 的 `delete-node` 后的重定义是对的，`common.dtsi:26-39,184-269`）。
- **gpio-keys（`common.dtsi:81-106` + `864-880`）**：与 9R vendor `merged:510-534` / `6466-6490` 的 GPIO6/7、ACTIVE_LOW、debounce 15、pull-up、power-source 1 一致，**可直接复用**。注意 vendor 的 label 是小写 `volume_up/down`，code 是 0x72/0x73；这些不影响。
- **framebuffer**：`common.dtsi:64-78` 的 `framebuffer-0` 用 `framebuffer_mem`，`kebab.dts:40-44` 设 1080×2400、stride 1080*4；9R vendor 的 cont_splash 0x9c000000/0x2300000 与同一屏幕分辨率一致。**推断**：可在不动面板的前提下作为早期 simplefb 方案（只写 bootloader 留下的显存，依赖 bootloader 的显示控制器状态；不改面板电源）。要保留 `framebuffer_mem` 的 `no-map` 与 0x2300000 大小；不要用 nura 的 `framebuffer_mem` 之外的 display 驱动。
- **console（`common.dtsi:48-51,62`）**：[待验证]，见 §2.2。不要直接把 uart12 写成 9R 的 console；也不要在初始就 `status="okay"` 把 uart6/uart12 都启用（uart6 是 QCA6390 BT 的 HCI，若 BT 未启用，可能只产生 pinmux 副作用）。

### 5.3 display 块

- 可复用的部分：节点结构、reset 75 ACTIVE_LOW + 驱动 0/1/0 的语义、vddio L14、vdd L11C 的 phandle 选择、70×151 mm、1080×2400 分辨率、命令数据的 AMB655X 部分。
- 必须改的：删掉/不用 `panel_vout_default` 的 `output-high`（见 §3.2）；加 `vout-supply`（L2C；初始若要设 1.28 V 需 regulator_set_voltage 或在约束里做）并核对 `avdd` fixed 5.5 V 的 `regulator-boot-on` 状态（**driver 不应盲开 avdd**：vendor 是 boot-on，即 bootloader 已开；mainline 若创建 fixed regulator 无 GPIO 控制，先只引用不改）；mode 120 重建（§3.3）；DSC flag；backlight 上限 2047；init-delay；TE/BLLP 的 mainline 对齐。
- `common.dtsi:797-799` 的 `pinctrl-names = "default", "sleep"` + `pinctrl-0 = panel_reset &panel_vout &panel_vsync` 的 9R pinctrl 应使用 vendor 的 active/suspend 状态名/值（`merged:14444-14582`），而不是 nura 的 `output-high/output-low`；如果 driver 不调用 pinctrl state 切换，`sleep` 状态应删或由 driver 显式管理。
- `kebab.dts:31-38` 的 `&display_panel { compatible = "samsung,amb655x"; ... }`、`&framebuffer` 只能是参考；9R DTB 应自己命名（例如 `sm8250-oneplus-lemonades.dts` 的 display_panel node）并写入 9R 的 panel timing。

### 5.4 USB / Type-C / 充电

- **可对上的**：USB HS/SS PHY 的供电 rails 与数值（§2.1），`usb_1_dwc3` debounce 的 phandle 连接（HS/SS endpoint）可从 vendor 的 `merged:18600-18900` 的物理链路结构核对；但 mainline 的 `pm8150b_typec` / `usb-c-connector` / `usb_1_dwc3` 映射需要按 9R 的 PD 驱动源码重写。
- **不能抄**：nura `common.dtsi:882-947` 的
  - `op-sink-microwatt = <10000000>`（10 W）
  - `source-pdos`/`sink-pdos`：nura 都只有 `PDO_FIXED(5000,3000, DUAL_ROLE | USB_COMM | DATA_SWAP)`；9R vendor 的 `qcom,default-sink-caps = <0x1388 0xbb8 0x2328 0xbb8 0x2ee0 0x8ca>` → **5 V/3 A、9 V/3 A、12 V/2.25 A**（`merged:5846`，raw），并且 vendor 没有 mainline 的 source PDO 定义。**不能把 9R 的 sink 写成只有 5V3A 或把 source 写成 5V3A 就当作 9R 的 PD 能力**；PDO/VBUS 必须来自 9R 官方 charger/PD 配置。初始整块不启用。
  - `pm8150b_vbus` 0.5–3 A（`:942-947`）：nura 的 3 A 上限没有 9R 依据；9R vendor 的 SMB5 有复杂 FFC/电流/温度表，**不要**引用 nura 的 vbus。
  - `altmodes/displayport { svid = 0xff01; vdo = <0x00001c46>; }`、`svid = 0xff01`（`:903-908`、`:708`）：9R 有 no evidence（vendor 没有 mainline altmode node）；初始不启用 DP altmode。
  - `try-power-role = "sink"`、`power-role = "dual"`、`self-powered`：需要 9R 官方角色配置，不从 nura 抄。
- **安全建议**：初始不创建 `pm8150b_typec`、`pm8150b_vbus`、`&pm8150b_charger`、`&usb_1_qmpphy`/`usb_1` 的完整角色路径；如只做 USB 存储/ADB 也需先逐项评审端口角色与 VBUS。9R vendor 的 `qcom,usb-pdphy@1700` 有 `qcom,default-sink-caps` 和 PD PHY；mainline 的 tcpm 路径完全不同，必须先有官方源码对照。

### 5.5 audio 块

- **可对上**：WCD938x 的 buck/rxtx/io = S4 1.8 V，mic-bias = BOB；micbias1/3/4 1800 mV、micbias2 2700 mV（vendor raw，`merged:32795-32816`）；TFA @34/@35、reset 91/99、vdd S4 1.8 V 与 vendor 一致（`merged:30010-30026`）；FSA4480 @42 地址一致。
- **不能抄**：nura `common.dtsi:303-309` 的 `qcom,mbhc-buttons-vthreshold-microvolt = <75000 150000 237000 500000 …>` 是 8T/MTP 风格；9R vendor 没有这个 8 段表（只有 `qcom,msm-mbhc-hs-mic-min-threshold-mv = 75`、`max = 2600`，`merged:32981-32982`；`oplus,mbhc-headset-bias-alwayon` 等是下游 OPLUS 语义）。头戴/耳机阈值可从 vendor 的 75/2600 推，但 8 段按钮表不自造。
- nura 的音量键/耳机检测等 `qcom,hphl-jack-type-normally-closed`（`kebab.dts:256`）是 8T 的；9R vendor 没有同名字段；不要照抄。
- **TFA987x**：nura 新增 `sound/soc/codecs/tfa987x.c`（323 行，compat `nxp,tfa9872/9873/9874`，Kconfig `SND_SOC_TFA987X` 在 `sound/soc/codecs/Kconfig:2297`，Makefile:334/779）与 binding；9R vendor 的 amplifier 只写 `nxp,tfa98xx`，具体型号未知。且 nura 的 TDM 支持改动在 `sound/soc/qcom/sm8250.c`（145 行 diff，3 个相关 commit）里，这是 8T 的音频路径；9R 是否同样使用不行由 DTS 证明。**初始整块不启用**（功放是明显的大电流/易热外设）。若要以后启用：先确认 9R 的 TFA 型号、功放供电/电压限制、TDM slot map、HARB 路由，再逐项对照 vendor 的音频配置（vendor 有很多 `qcom,msm-mbhc`、`qcom,msm-mbhc-usbc-audio-supported = 1` 等）。

### 5.6 WiFi / BT 块

- 共同点：`wlan-enable-gpios`/`bt-enable-gpios` 为 TLMM 20/21，`swctrl-gpios` 124；9R vendor `merged:8988-8989`、`34831-34835` 的 gpio 与 flags 一致。`&uart6` 的 BT 节点结构/兼容 `qcom,qca6390-bt`（`common.dtsi:1418-1432`）在 v7.3.10 hci_qca 中存在。
- 9R 的供电：`vdd-wlan-aon`、`vdd-wlan-dig` = `pm8150_s6` 0.95 V（config `0xe7ef0`），`vdd-wlan-io` = `pm8150_s4` 1.8 V，`vdd-wlan-rfa1` = `pm8150_s5` 1.9–2.04 V（config `0x1cfde0/0x1f20c0`），`vdd-wlan-rfa2` = `pm8150a_s8` 1.35 V（config `0x149970`），`wlan-ant-switch` = `pm8150a_l5` 1.8 V（`merged:9003-9011`）。`qcom,qca6390-pmu` 在 v7.3.10 的 `pwrseq-qcom-wcn.c:309-318` 需要 8 路 `vddio/vddaon/vddpmu/vddrfa0p95/vddrfa1p3/vddrfa1p9/vddpcie1p3/vddpcie1p9`；vendor 只显式给了 5 路（另加 ant switch），**映射不是定义好的**。nura kebab 的映射（s6a 给 vddpmu/vddrfa0p95；s8c 给 1p3；s5a 给 1p9）是 8T 的推断；9R 的 s8c 1.35 V ≠ nura 的 1.352 V，s5 范围 1.9–2.04 也 vs nura 1.904–2.0。**不能直接改几个 phandle 就启用**。
- **don't**：nura `common.dtsi:108-165` 的 qca6390_pmu、`:167-182` 的 qca639x（死节点）、`kebab.dts` 的 `qcom,calibration-variant = "OnePlus_8T"`（`kebab.dts:262,271`）——9R 的 RF calibration variant 不能是 8T；9R vendor 没有这个属性。WiFi 固件/board-2.bin 也必须用 9R/20828 的；`ath11k` 的 calibration 不能从 8T 复制（RF 校准是板级数据，不是电气安全但会导致发射性能/合规问题）。
- 初始：&qca6390_pmu、wlan0、bluetooth、uart6 都不启用；`&pcie0/pcie0_phy`、`pcieport0` 也一并禁用（nura common 中它们已 okay，`common.dtsi:820-848`）。PCIe0 的 vendor 供电路径（`merged:11637-11730` 的 `vreg-1p8`=0x7c=l9a、`vreg-0p9`=0x7b=l5a 等）与 nura 的 `vddpe-3v3-supply = vreg_l11c_3p0` 也不是逐项同源，需要 9R 的 pcie 源码。

### 5.7 fuel gauge / PM8008 / haptics / NFC / 其它

- **fuel gauge**：nura `kebab.dts:146-154` `ti,bq28z610` @ i2c16 0x55；9R `merged:30132-30137`，i2c16（i2c@888000，`merged:30043`，`qcom,clk-freq-out = 0x186a0 = 100 kHz`）0x55，compat `oplus,bq27541-battery`，`qcom,batt_bq28z610`。**同地址/总线；型号判断冲突**。mainline `bq27xxx_battery_i2c` 同时支持 `ti,bq27541` 与 `ti,bq28z610`（v7.3.10 `drivers/power/supply/bq27xxx_battery_i2c.c:256,293`），选哪个以及是否 `monitored-battery`，需 9R 官方证据。**初始不启用**（不能启用任何写路径/校准）。
- **PM8008**：nura `kebab.dts:50-126` 单个 `qcom,pm8008` @ i2c2 0x8，regulators child，interrupt TLMM 112 rising，reset TLMM 93 ACTIVE_LOW；9R vendor 是 @8（`qcom,i2c-pmic`, interrupt TLMM 0x70=112 flag 1，`merged:29176-29227`）与 @9（regulator，`merged:29084-29175`）两个 downstream 地址。mainline 的 `qcom-pm8008` MFD 会用 `client->addr + 1` 访问次地址（v7.3.10 `drivers/mfd/qcom-pm8008.c:204`），所以 9R 的 DTS 仍应写成 **单个 `qcom,pm8008` @8 + `regulators` 子节点**（nura 的形态）；但 supply rail 与 reset/irq 数值要按 9R：LDO ranges 同（§2.1），supply `vdd-l1-l2` = s8c（9R 1.2 V，nura 1.352 V）、L3–L7 = BOB；reset 在 9R vendor 是 pinctrl `pm8008_active`（gpio93 output-high，`merged:13385-13400`）而不是 `reset-gpios` 属性；mainline driver optional reset 用 `GPIOD_OUT_LOW` 且 ACTIVE_LOW 时物理高，可与 vendor 一致，但要确认。PM8008 是 camera 电源，**初始不启用**。
- **haptics**：nura `common.dtsi:673-697` 见 §2.2；9R vendor irq TLMM 11、reset 72、`qcom,device_id=0x717`（`merged:29593-29601`）；nura 的 irq 118 与 9R 不一致；参数（f0 preset 1700、gain 105、boost-debug 等）无 9R 依据，**不启用**。
- **NFC**：nura `common.dtsi:661-671` i2c1@28、gpio83/110；9R vendor 没有该节点（`merged` 只有 `nfc_chipset` SN100T），不要启用/照抄。
- **`&tlmm { gpio-reserved-ranges = <28 4>, <40 4>; }`**（`common.dtsi:1279`）：9R vendor 没有此属性；不要照抄（不确定 28–31/40–43 在 9R 上的用途）。
- **`&spi4` drive-strength 6 等 pinctrl 调整**（`common.dtsi:1055-1063`）：8T 的；9R 是否有该外设未证，不复制。

### 5.8 一个“整块复用判定”总表

| nura common 块 | 行号 | 判定 |
|---|---|---|
| aliases/chosen（uart12/uart6） | 48-51,57-79 | 不直接；console 待验证；framebuffer 结构可参考 |
| battery | 53-55, kebab 19-23 | 不直接；9R 电池参数缺口 |
| gpio-keys | 81-106,864-880 | **可复用（已对上）** |
| qca6390_pmu / qca639x | 108-182 | 结构可参考；映射/电压不直接；qca639x 死节点删 |
| reserved-memory | 184-269 | 地址可复用；加 vendor 额外区域/devinfo，确认 no-map |
| fixed regulators | 271-295 | vph_pwr/s4a 可保留（upstream 惯例）；s6c 无消费者，不照搬 |
| wcd938x 供电 | 297-321 | 部分数值对上；MBHC 阈值不可抄 |
| regulators-0/1/2 | 324-639 | **只复用结构；37 项中 19 项不同** |
| i2c1 NFC | 661-671 | 不用 |
| i2c11 haptics | 673-697 | 不用（IRQ 不同/参数无证据） |
| i2c15 fsa4480/TFA | 699-736 | 地址对上；TFA 型号/参数待证；不启用 |
| lpass_tlmm/dmic | 738-772 | 不启用 |
| mdss/mdss_dsi0/display | 774-818 | 结构复用；vout/时序/mode/DSC flag 必改 |
| pcie0/pcie2/wifi | 820-862 | 不启用 |
| pm8150_gpios 按键 | 864-880 | 可复用 |
| pm8150b typec/vbus | 882-947 | 不启用；PDO/VBUS 不可抄 |
| pm8150l_flash | 949-960 | **不启用**（300 mA/1 A） |
| pon | 962-975 | 可保留（按键/启动模式；无电气写入风险，仍建议按 vendor） |
| q6afedai/q6asmdai/sound | 977-1266 | 不启用；需 TDM 改动/TFA 证据 |
| tlmm pinctrl（含 vout/reset/ts/wlan/bt/wcd 等） | 1278-1412 | **逐条改造**：vout 不 output-high、ts 改 9R pinctrl、wcd 用 vendor func2 vs mainline gpio 待确认、gpio-reserved-ranges 删除 |
| swr1/swr2/txmacro/rxmacro/tert_mi2s | 1248-1276,1414-1432,1492-1498 | 不启用 |
| ufs_mem_hc/phy | 1438-1454 | 需要 9R 的 L17 范围 + vccq-parent；不要用 nura 的 L17 值；启用需审 |
| usb_1/usb_1_dwc3/hsphy/qmpphy | 1456-1490 | 供电对上；角色/typec/DP 不启用；USB 初期也可整体禁用 |
| uart12/uart6 | 1434-1436,1418-1432 | console 待验证；BT 不启用 |

---

## 6. 把 Nura fork 代码落到我们上游 v7.3.10 树：文件与补丁清单

> 只列清单，不在这里复制代码；顺序=建议优先级。

### P0（要做 9R 显示/触控 bring-up 时必须）

| 文件（nura 相对路径） | 动作 / 行号线索 |
|---|---|
| `drivers/gpu/drm/panel/panel-samsung-amb655x.c`（472 行） | 以 nura 版为底稿**重写**：§3.2/3.3/3.4 的改动（vout/avdd、顺序、init-delay、mode、DSC flag、backlight、错误路径、ID）。不要原样搬运。 |
| `drivers/gpu/drm/panel/Kconfig`（nura 899-907） | 加 `config DRM_PANEL_SAMSUNG_AMB655X`（三行 depends/help）。 |
| `drivers/gpu/drm/panel/Makefile`（nura 90） | 加 `obj-$(CONFIG_DRM_PANEL_SAMSUNG_AMB655X) += panel-samsung-amb655x.o`。 |
| `drivers/input/touchscreen/synaptics_s3908.c`（567 行） | 以 nura 版为底稿；按 §4.2/4.3 修：gpiod 检查/初态、le16、len/idx 校验、boot 循环、带参命令长度、PM 可选。 |
| `drivers/input/touchscreen/Kconfig`（nura 543-553） | 加 `config TOUCHSCREEN_SYNAPTICS_S3908`（tristate, depends I2C）。 |
| `drivers/input/touchscreen/Makefile`（nura 89） | 加 `obj-$(CONFIG_TOUCHSCREEN_SYNAPTICS_S3908) += synaptics_s3908.o`。 |
| `Documentation/devicetree/bindings/input/touchscreen/syna,s3908.yaml`（66 行，commit 90d6e0473723） | 加 binding（用于 `make dtbs_check`；required: compatible/reg/interrupts/reset-gpios/vdd-supply/vcc-supply）。 |
| `arch/arm64/boot/dts/qcom/sm8250-oneplus-common.dtsi` + 新 `sm8250-oneplus-lemonades.dts`（或等价文件） | **不能整篇照抄**。以 9R vendor 重建：gpio-keys + 面板 + 触控 + UFS；其余块按 §5 取舍/禁用。`kebab.dts` 只可参考 `&display_panel`/`&i2c13`/`&i2c16` 的结构；不要用 8T 的数值。 |
| `arch/arm64/boot/dts/qcom/Makefile` | 加 `dtb-$(CONFIG_ARCH_QCOM) += sm8250-oneplus-lemonades.dtb`（按我们最终文件名）。 |
| 9R 的 config fragment / 后续 defconfig | 显式 `CONFIG_DRM_PANEL_SAMSUNG_AMB655X=y`、`CONFIG_TOUCHSCREEN_SYNAPTICS_S3908=y`；确认 `CONFIG_DRM_MSM`、`CONFIG_DRM_PANEL`、`CONFIG_BACKLIGHT_CLASS_DEVICE`、`INPUT_TOUCHSCREEN`、`I2C_QCOM_GENI`。nura 的 defconfig 没有这些项——不能假设“fork 能用=config 已有”。 |

### P1（按需；不是初始 bring-up 的先决条件）

| 文件 | 说明 |
|---|---|
| `arch/arm64/boot/dts/qcom/sm8250.dtsi` | nura 的 diff（`sm8250.dtsi` vs v7.3.10，96 行）主要是 `q6usbdai`（`compatible="qcom,q6usb"`, `iommus`, `#sound-dai-cells`）以及 `ap2mdm`/`cam_mclk0/1`/`mdm2ap` pinctrl、`adsp_rpc_remote_heap_mem` 的 `no-map`→`reusable`、`dwc3` 的 `num-hc-interrupters=3`。nura common 只引用了 `&q6usbdai`（`:1187` 的 usb-dai-link）。**如果按初始建议把 audio/usb-dai-link 去掉，则这个 dtsi 改动不需要**；否则需加 `q6usbdai`。`no-map→reusable` 不像是给 9R 的证据（8T 自己的改动），不搬。 |
| `sound/soc/codecs/tfa987x.c`（323 行）、`sound/soc/codecs/Kconfig:2297` + `Makefile:334,779`、`Documentation/devicetree/bindings/sound/nxp,tfa987x.yaml`（88 行） | 只给以后启用 TFA 扬声器用；先确认 9R 的实际 amplifier 型号/供电。nura 的 Kconfig commit `641421258ff3` 还加了 `imply SND_SOC_TFA987X`（`:284`）。 |
| `sound/soc/qcom/sm8250.c`（三个 commit 的 145 行 diff） | TDM hw_params/slot map；仅音频。可能需 `Documentation/devicetree/bindings/sound/qcom,sm8250.yaml` 小改（nura 删了一个 unrelated enum 项，不必要）。 |
| `drivers/input/misc/aw8695-haptics.c`（nura 新增） | 不属初始；而且 nura common 的 aw8697 节点并没有用它（compatible 是 awinic,aw8697）。只有确定要 haptics 才评估。 |
| firmware：`qcom/sm8250/OnePlus/kebab/{adsp,cdsp,slpi,venus}.mbn`、`a650_zap.mbn`（`kebab.dts:14,26,47,176,246`） | 不能使用：那是 8T 的。9R 需要自己的固件路径/文件（从 9R OTA 的 vendor/boot 等提取，按项目规则放 artifacts、不入库）。这属于数据不是代码。 |
| `arch/arm64/configs/defconfig` 中其它相关开启 | 我们的 9R config 应自己带；不要改上游 defconfig 全局为其它机型翻开关。 |

### 不做 / 不要移植

- `arch/arm64/boot/dts/qcom/sm8250-oneplus-instantnoodlep.dts`（8 Pro）；`sm8250-oneplus-kebab.dts` 也不作为 9R 的 dtb。
- `sm8250-xiaomi-*`、`sm8250-lenovo-q706f.dts`、`sm8250-xiaomi-enuma.*` 等其它机型。
- `drivers/pinctrl/qcom/pinctrl-sm8250.c` 的 `egpio` 一行（与 9R DTS 无关）。
- `drivers/bluetooth/btusb.c`：v7.3.10 已改为 `btusb_main.c`，nura 的 `btusb.c` 差异是上游拆分前后的旧文件；9R 的 BT 是 UART `hci_qca`，不经过 btusb（v7.3.10 已支持 `qcom,qca6390-bt`）。
- `drivers/power/supply/qcom_fg.c`、`dual_fuel_gauge_class.c`、`sc8551*`、`charger_class.*`、`drivers/usb/typec/tcpm/tcpm-mipps.h`：Xiaomi Elish 的充电/电量计/PD 方案相关；9R 不是 Xiaomi，不能作为依据。
- `drivers/gpu/drm/msm/**`、`drivers/gpu/drm/panel/panel-novatek-nt36532.c`、`drivers/gpu/drm/panel/panel-samsung-amsa26zp01.c`、`drivers/hid/hid-xiaomi-elish.*`、`drivers/ata/sata_inic162x.c`、`sound/soc/qcom/sm8250.c` 中除 TDM 外的其它改动：都是其它机型/时代的，不能整块回移。v7.3.10 对 SM8250 DPU/DSI 有完整主线支持；若 nura 的 msm 目录相对 v7.3.10 有变化（其中含 `09e4c2321dd6` 等 "bonded DSI" 字样），**单 DSI 的 9R 不需要、也不应先回移**；要按具体 bug 单独评估。
- `drivers/power/sequencing/pwrseq-qcom-wcn.c`、`drivers/regulator/qcom-rpmh-regulator.c`、`drivers/bluetooth/hci_qca.c` 等：v7.3.10 已有 qca6390-pmu/qca6390-bt/pm8008 支持；nura 相对 v7.3.10 的变化混有后续主线/其它提交，**不要整文件覆盖**；若将来遇到 9R 特定问题再引用具体 commit。

### 6.1 落地顺序（建议）

1. 在一个独立的、从 `v7.3.10` 切出的工作树（不要动 `D:\GitHub\linux-7.3` 当前工作树）里，先加两个驱动 + Kconfig/Makefile（P0），单独 `gcc`/内核编译（在允许构建时）验证 API（我已核对 nura 驱动用到的 API 在 v7.3.10 均有：`devm_drm_panel_alloc`、`mipi_dsi_dcs_*_multi`、`devm_regulator_bulk_get_const`、`drm_connector_helper_get_modes_fixed`、`drm_dsc_pps_payload_pack` 等，均能在 v7.3.10 的 include/驱动中找到）。**[已读]**
2. 写 9R 最小 DTS（§7），不要从 common 整篇复制；先不带面板/触控。
3. 按 §3.2-3.4、§4 修改驱动、加 P0 binding；`make dtbs_check`（允许构建时）。
4. 再补 P1（TFA/TDM/q6usbdai）等以后。

---

## 7. 最小安全 bring-up 建议

以下顺序默认**“不写任何原厂未给出的电气参数”**，因此第一版 9R DTB 应从**最小节点集**开始，而不是从 nura common 删节点开始——common 的默认里开太多高风险块（flash、vbus、GPU、DP、PCIe、WiFi、audio）。

### 第 0 阶段：只做静态研究与构建验证（当前阶段，不改真机）

- 完成 §3/§4 的分析 + 本报告；不从 nura 直接搬 regulator/timing。
- 在独立 v7.3.10 分支准备两份 DTB：
  - **minimal-9R**：不确定的块都不写 `status="okay"`，只保留必需 SoC 节点和已审计的 regulator/GPIO。  
  - **display-touch-9R**：只在 display/touch 的 9R 证据（官方 mdss/touch 源码）补齐后出现。

### 第 1 阶段：最小启动（不含任何高风险外设）

- 仅保留：CPU/EPSS（SoC 公共，非本机电压写入）、GIC、TLMM、PINCTRL、RPMH/PMIC 框架（**不定义新的 regulator 电压**）、尽量保持 bootloader 的 regulator 状态；已确认的 debug console（不确定时先不指定 stdout-path，避免把未确认的 UART pin 配成 console）；`gpio-keys`（纯输入，可后置）；简单的 RAM 内 initramfs。
- **不启用**：`&gpu`/`&gmu`（8T 的 GPU/zap 固件与 OPP 是 8T 的；9R 是 SM8250-AC，频率/OPP 证据未给）、`&mdss` 及 DSI、`&mdss_dp`、`&pcie0/1/2`、`&wifi`/`&bt`/`&uart6`、`&sound`/WCD/TFA、`&pm8150l_flash`、`&pm8150b_vbus`、`&pm8150b_typec`/`pm8150b_charger`、`&qca6390_pmu`、`&i2c1` NFC、`&i2c2` PM8008、`&i2c11` haptics、`&i2c16` fuel gauge、`&i2c15` FSA/TFA、DP altmode。
- **UFS**：不是完全“无风险”，但 9R vendor 明确：vcc=L17（2.496–3.008 V，init **2.496 V**）、vccq=L6 1.2 V、vccq2=S4 1.8 V、`vccq-parent = s8c`（S8C 在 9R 是 1.2 V init），三项 max 都 800000 µA（raw）。是否在最小启动中启用取决于是否已有匹配 9R 的 `ufshc` 配置（gear/PHY）与 rootfs；如果只跑 RAM initramfs，**可以先不启用 UFS**，让 bootloader 的 UFS 状态保持。不要用 nura 的 `vreg_l17a_3p0` 2.856 V min 值。
- **`simple-framebuffer`**：如果只写 bootloader 的显存、不重新初始化 DSI/不开关面板电源，可作为“无面板驱动时确认 boot 存活”的保守手段。使用 9R 的 `cont_splash` 0x9c000000/0x2300000；`framebuffer_mem` 的 `no-map` 与 vendor 的差异要确认。它**不能替代面板驱动**，也不应因此去使能 `&mdss_dsi0`。

### 第 2 阶段：显示（优先 60 Hz、单 mode）

- 前置：已从 9R 官方 mdss 源码/驱动确认 regulator 顺序（vddio→vout→vdd，无 post-on-sleep；`init-delay-us = 1000`）、vout GPIO24 与 L2C 1.28 V 的关系、avdd 5.5 V boot-on 的状态、reset 物理高 10 ms→低 1 ms→高 10 ms。
- 实现/修改后的 panel 驱动必须：管 `vout`/不带 pinctrl `output-high`、不加 vendor 之外的延时、`vdd` 取 3.104–3.304 V；mode 只用 9R timing@0 的 60 Hz（vtotal 3620、vfront 1208）或按 vendor timing@1 的 120（vfront 4）重建，先不开 dynamic switch。
- 背光默认 360、max 不超 2047；不开 HBM/AOD/FOD；背光操作要恢复 LPM。
- 通过后置单独验证：panel ID 读回 0x9c、亮屏/灭屏、suspend/resume、只读查看 regulator 状态（不写）。

### 第 3 阶段：触控（可在显示后单变量启用）

- 采用 §4.4 的 9R 节点和 pinctrl；driver 先修 §4.3；线速从保守/核实的 i2c13 频率开始；先 10 slots、默认 report config；用只读确认 evtest/input 事件。
- 先不要启用 suspend/runtime PM 相关的任何新路径。

### 第 4 阶段：UFS/rootfs 与其它外设（一项一项来）

- UFS：9R L17 3.0 范围、L6、S4、vccq-parent=s8c 均按 9R vendor；先只读 `sysfs` 确认，不从 8T 拷贝。
- 之后才考虑：PM8008（相机供电）、WCD/TFA（先确认型号/TDM）、QCA6390（需要把 9R vendor 的 5 路映射到 mainline 8 路，并用 9R 的 board 数据/校准/firmware）、`pm8150b` Type-C/充电（需要 9R PDO/VBUS/FFC 数据）、haptics、flash、GPU、DP/PCIe。每一项单独审计，不批量打开。

### 永不让步的红线

- 不启用充电/电量计写路径、boost/OTG、PPS/PD 高压、fuel-gauge 校准、未审的 regulator 模式/电压、背光电流档位、功放/马达/闪光灯/相机等大电流外设。
- 不写 xbl/abl/tz/hyp/devcfg/aop/modem/dsp/persist/fsg/modemst*/frp/metadata/super，不重锁 bootloader。
- 不通过 `i2cset`/`devmem`/debugfs 裸寄存器“试”；对任何硬件异常立即断电停止。

---

## 8. 本机证据缺口（补齐前不要启用对应硬件）

1. **9R 官方内核的显示/触控源码**（OnePlusOSS `op9r` 分支，当前本地没有该仓库）：`mdss_dsi_panel_power_on/off` 的 regulator/gpio 顺序、`platform-panel-vout-gpio` 与 `vout-supply` L2C 的关系；`init-delay-us` 的使用位置；TE/BLLP 的配置；panel ID/status 读回。没有它，§3.2 的封锁项不能解除。
2. **9R 的完整 panel timing**：120/60 的 porches 在 merged 里已有（`vtotal 2416/3620`）；但 `qcom,mdss-dsi-panel-clockrate=1.1 GHz`、`phy-timings` 字节串与 mainline `dsi_get_pclk_rate()`/PHY 的换算口径需对照官方 mdss 源码（或不低于 vendor 的最低 bit clock）。nura 的 mode.clock 不可直接作为 9R 的结论。
3. **9R 电池/充电参数**：20828 对应的 battery profile（容量、`max-voltage-uv`、FFC/温区、charge-full-design 等）。merged 中只有 3450/3600 mAh 的 generic profile 和 4435 mV 的 default vfloat，与 4500 mAh 实际电池矛盾，说明它不是我们要用的 profile；需要 9R 官方 OTA 的 battery/charger DT 或 vendor 驱动默认值。不能用 nura 的 4,500,000 µAh/4,350,000 µV。
4. **9R 电量计型号**：`oplus,bq27541-battery` + `qcom,batt_bq28z610` 的自相矛盾需要官方源码确认；主线的 `ti,bq28z610` 还是 `ti,bq27541`？monitored-battery 的 profile 是哪一个？
5. **9R 的 S3908 触控固件/驱动**：默认 report config（driver 硬编码 8T 的）、最大X/Y、INT mode、reset/suspend 时序、上电顺序、i2c13 的实际速率（vendor 没写 `qcom,clk-freq-out`）。`TCM_SET_TOUCH_REPORT_CONFIG` 在 9R 上是否仍不支持。
6. **9R 的 MBHC/耳机检测参数**：8 段 button thresholds 不在 vendor DTS 里；`qcom,msm-mbhc-hs-mic-min/max`（75/2600 mV）、`usbc-audio-supported`、`hphl-swh/gnd-swh` 等下游语义需要翻译；
7. **9R 的 WLAN 8 路映射 & ant-switch**：vendor 只提供 aon/dig/io/rfa1/rfa2/ant 的 5+1 路；mainline `pwrseq-qcom-wcn` 需要 8 路。S8C 的 1.35 V vs 1.352 V、S5 的 1.9–2.04 vs 1.904–2.0 等细节要按 9R 确认；另外需要 `ath11k` 的 9R board-2.bin/校准数据，不能用 8T 的 `OnePlus_8T` calibration variant。
8. **9R 的 `qcom,init-mode` 数值语义**：vendor 的 `qcom,init-mode=0/1/2/3/4` 与 mainline `RPMH_REGULATOR_MODE_LPM/AUTO/HPM/RET` 的对应没有在本机证据中；包括 `pm8150_l5` 的 init-mode 0x04 等，不要直译。
9. **9R 的 UFS 初始化参数**：本机 vendor 给了供电与电流，但 UFS gear/PHY 时钟/`qcom,vccq-parent` 的 mainline 支持需核对；SM8250-AC 的 UFS 速率分档。
10. **9R 的 GPU/CPU OPP 与 GPU firmware**：nura 的 `a650_zap.mbn` 路径和 OPP 是 8T 的；SM8250-AC（Snapdragon 870）的频点/熔丝 bin 需本机证据；初始禁用 GPU/GPU zap。
11. **9R 的 `qcom,board-id`/bootloader 选择**：nura 的 `<8 0>/<0 0>` 与 9R 的 `<0x10008 0>` 不同；我们的 boot image 打包方式（单 DTB / dtb+dtbo）需验证，不能靠移植 8T 的假设。
12. **9R 的 `qcom,pm8008` reset/irq 语义**：vendor 用 pinctrl active（gpio93 output-high）+ interrupt TLMM 112 rising；nura 用 reset-gpios + pinctrl 定义未引用；需按 mainline 可选 reset 的行为核对。

---

## 9. 复核用只读命令（示例）

```bash
# 面板参数
grep -nE 'qcom,mdss_dsi_oplus20828samsung_amb655x_1080_2400_cmd|oplus,mdss-dsi-vendor-name|qcom,mdss-dsi-reset-sequence|qcom,mdss-dsi-panel-clockrate|qcom,mdss-dsc-slice|v-front-porch|panel-supply-entries|platform-panel-vout-gpio' \
  artifacts/stock-14.0.0.605/dtb/merged-15-17.dts | head -60

# 触控
sed -n '29640,29690p' artifacts/stock-14.0.0.605/dtb/merged-15-17.dts

# 9R 关键 regulator
grep -nE 'regulator-name = "(pm8150_s5|pm8150_s6|pm8150_l16|pm8150_l17|pm8150a_s8|pm8150a_l11|pm8150a_bob)"' \
  artifacts/stock-14.0.0.605/dtb/merged-15-17.dts

# 注意：字符串形式是 dtc 的假象；以 raw .dtb 的 big-endian cell 为准
# （如 "\0\f5" 是 0x000c3500=800000，不是 3476480）
```

复现 regulator 对比时可用 raw DTB 解析（本报告数值口径）；不要对文本直接做 `int(x, 0)` 后当成 µV。

---

## 附：本文用到的关键文件/位置索引

- nura 驱动：`drivers/gpu/drm/panel/panel-samsung-amb655x.c`、`drivers/input/touchscreen/synaptics_s3908.c`、`sound/soc/codecs/tfa987x.c`
- nura DTS：`arch/arm64/boot/dts/qcom/sm8250-oneplus-common.dtsi`（行号见 §5）、`sm8250-oneplus-kebab.dts`、`sm8250-oneplus-instantnoodlep.dts`
- nura Kconfig/Makefile：`drivers/gpu/drm/panel/Kconfig:899-907`、`Makefile:90`；`drivers/input/touchscreen/Kconfig:543-553`、`Makefile:89`；`sound/soc/codecs/Kconfig:2297`、`Makefile:334,779`
- nura binding：`Documentation/devicetree/bindings/input/touchscreen/syna,s3908.yaml`；`Documentation/devicetree/bindings/sound/nxp,tfa987x.yaml`
- 本机：`artifacts/stock-14.0.0.605/dtb/merged-15-17.dts`（36,845 行）、`overlay-17.dts`（13,384 行）、`merged-15-17.dtb`（raw 解析）
- 上游：`D:\GitHub\linux-7.3` v7.3.10（`dsi_host.c` 的 DSC/时序函数等；只读）
