# Y700 → OnePlus 9R 内核 / 子系统对比学习指导（备案）

日期：2026-12-24。证据基线：Y700 kernel HEAD `0bfcc8236`（60 commits after
v7.3.10；patches 0001–0062），Y700 docs 全量；9R audit baseline v41
`3a346ecf6`，本文件应用时 9R 已到 v46 `037134e1c`（18 commits）。
本文件合并两份只读深调报告：**工程文档复盘** 与 **kernel patch/config audit**。
正文是审计时的快照；任何“9R 尚未启用”的描述以 `docs/status.md` 的 v46 最新段为准。

## 阅读方式（先看这一页）

- **Y700 是结构参考，不是 9R 板级参数来源。** 9R 的任何 GPIO、regulator、
  电压/电流、PLL/DSI timing、PD PDO、传感器/功放型号/校准值只能来自 exact-605
  OTA/官方源码/本机只读实测；Y700 的数值绝对不能拷贝。
- **本轮已采纳（9R v42–v46）：** K40S-proven 的显示时钟 early-reset + clk orphan
  + fresh fbdev 修复（不是 Y700 数值，参考 K40S 根因）；Y700 audit 核对的
  clk orphan hunk 与本项目修复语义一致。Y700 明确的通用音频/camera 配置线索仍
  待 9R 审计后采用（当前 9R 的 audio/camera 驱动大多是 `=m`，无模块=不可用）。
- **最先做的高收益项（按 Y700 经验）：** ① 诊断并修 deferred probe，把实际需要的
  PHY/icc/regulator/audio/camera 驱动 `=y`；② s2idle 前先确认 initramfs 和 rootfs
  都有 plain 固件（touch/GPU 等 resume 要重新 request_firmware）；③ DP 在依赖没齐前
  保持 disabled，不能让 DP 把内屏 card 拖没；④ 音频/相机先补通用驱动和 config，
  再按 9R 自己的 605 DTS 建模；⑤ 删掉无用 maintenance/未使用节点，boot 加速靠
  probe/依赖整理，不靠 ThinLTO 或其它工具链把戏。
- **明确不可照搬：** Y700 的双 DSI C-PHY / NT36523 面板/DSI 补丁、CS35L45
  （9R 是 TFA9874）、Y700 sensor/VCM 表、NB7VPQ904M redriver / DP lanes/VDO
  配置、S5K4H7/OV13B10/24MHz 相机参数、52-bit VA/SHMBRIDGE/OCMEM/QCOM_WDT 配置、
  Y700 的 8 个 DSI timing、WCD9385/CS35L45 DTS。9R 这些拓扑均与 Y700 不同。

> 以下第一部分为 Y700 工程文档逐文档复盘；第二部分为 60 个 kernel commit 与
> config diff 逐项审计。每一节都有文件/行号/commit 引用，必要时回到原始
> artifacts（ignored）取证。

---

# 第一部分：Y700 工程文档复盘（4K60 DP / 音频 / suspend / A2DP / 相机 / speed）

# Y700 文档 → OnePlus 9R（lemonades）移植指导

- 主题：从 Lenovo Legion Y700 Gen1（TB-9707F）已完成移植文档中提炼可复用的方法、驱动修复与运行时陷阱，面向 OnePlus 9R / SM8250-AC。
- 证据时间：Y700 文档最终版为 2026-12-23（r3 / camera14 / kernel #58）；9R 当前为 v41（Linux 7.3.10-lemonades-bringup）。
- 性质：**只读调研与本地源码核对**。未 SSH、未改设备、未改任何 tracked 文件；本文件在 ignored 的 `artifacts/` 下。
- 总原则：Y700 只是**写法、方法和失败模式**参考，**不是 9R 的硬件参数来源**。任何电压、电流、时钟、GPIO 有效电平、复位时序、PDO、背光、相机寄存器、增益仍需 9R 自己的 605 原厂 DTBO/官方源码/只读实测证据。

主要一手来源：

- Y700：[README.md](D:/GitHub/Y700/README.md)、[docs/status.md](D:/GitHub/Y700/docs/status.md)、[docs/lessons-learned.md](D:/GitHub/Y700/docs/lessons-learned.md)
- [docs/boot-optimization.md](D:/GitHub/Y700/docs/boot-optimization.md)、[docs/power-suspend-chinese.md](D:/GitHub/Y700/docs/power-suspend-chinese.md)
- [docs/camera-bringup.md](D:/GitHub/Y700/docs/camera-bringup.md)、[docs/camera-isp-dsp-research.md](D:/GitHub/Y700/docs/camera-isp-dsp-research.md)
- [docs/charging.md](D:/GitHub/Y700/docs/charging.md)、[docs/stock-kernel-research.md](D:/GitHub/Y700/docs/stock-kernel-research.md)、[docs/safety.md](D:/GitHub/Y700/docs/safety.md)
- Y700 补丁说明：[patches/README.md](D:/GitHub/Y700/patches/README.md)；用户态：[rootfs/tb9707f-jack](D:/GitHub/Y700/rootfs/tb9707f-jack)
- 9R 当前态：[AGENTS.md](D:/GitHub/OnePlus9R/AGENTS.md)、[docs/status.md](D:/GitHub/OnePlus9R/docs/status.md)、[docs/param-audit-605.md](D:/GitHub/OnePlus9R/docs/param-audit-605.md)、[docs/research-y700.md](D:/GitHub/OnePlus9R/docs/research-y700.md)
- 9R 本机官方 605 对照（只读源码）：`D:/GitHub/op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/`。下面“9R 官方 20828 对照”是对该目录的初步源码核对，只是下一步审计线索，不能替代完整 605 审计。

---

## 0. 结论与优先级

### P0：现在就能做、不引入新的板级电气参数

1. **把 suspend/resume 作为下一项最高价值工作之一。** Y700 只验证了 **s2idle**（`mem_sleep=[s2idle]`、`suspend_stats success=3 fail=0`，电源键/RTC 唤醒），验证中最重要的根因是：**initramfs 在 switch_root 后释放，resume 期间 `request_firmware()` 只能从 rootfs 取固件**。9R 需要确认触摸/GPU/ADSP 固件在 rootfs 也各有一份 plain 文件（不能只在 initramfs）。同时核实 9R 的 RTC 是否真的 built-in：上游 arm64 defconfig 中 `CONFIG_RTC_DRV_PM8XXX=m`，9R 当前 config 片段没有覆盖它，而 Y700 曾因同类 `=m` 导致 `/sys/class/rtc` 为空（[power-suspend-chinese.md:34-49](D:/GitHub/Y700/docs/power-suspend-chinese.md)，[boot-optimization.md:145-155](D:/GitHub/Y700/docs/boot-optimization.md)）。建议先加 `CONFIG_RTC_DRV_PM8XXX=y`，验证 RTC wakealarm 后再做第一次 s2idle。
2. **坚持 9R 的 605 审计门槛，不把 Y700 的“已验证值”当成捷径。** 尤其不要在解决 9R `param-audit-605.md` 的 P1（面板 vout/上电顺序、120Hz vporch、USB3 L18、MP2650 low-current floor、PCIe L11 借用）时，用 Y700 或 K40S 数值“补位”。先把审计问题独立修正或明确接受，再做新子系统。
3. **把“内部显示可用”作为启用 DP 的前置条件。** Y700 的 MDSS 是 component master；DP 控制器一旦因缺驱动/deferred/aux bridge 不绑定，MDSS component master 就不完整，**连内部 DSI 的 `card0` 都没有**（[status.md:209-259](D:/GitHub/Y700/docs/status.md)）。9R 在审计 DP 前保持 `&mdss_dp` disabled；启用 DP 时逐项核对依赖并保留可单独回退的 DTB/镜像。
4. **先做容易且不依赖新硬件的用户态项：** 若 9R 想要 BLE 键鼠，需在 9R 自己 config 加 `CONFIG_UHID=y`、`CONFIG_INPUT_UINPUT=y`（Y700 的根因证据：[lessons-learned.md:89-99](D:/GitHub/Y700/docs/lessons-learned.md)）；A2DP 验证依赖 BlueZ + PipeWire + `libspa-0.2-bluetooth`，与 speaker codec 无关，可在音频内核未就绪前先检查。
5. **保留 9R 现有的“显示/触控/GPU/CPU DVFS/充电”基线，不为了移植而整体替换配置。** Y700 曾因把所有新驱动一次性设 `=y`，在新 config 的 early initcall 阶段挂死，最终退回“最小 config → 小批量 `=y`”才继续（[status.md:180-233](D:/GitHub/Y700/docs/status.md)）。9R 目前使用的是小而分层的 config，应继续保持。

### P1：值得投入、但必须先做 9R 605 审计与硬件拓扑确认

6. **音频：只先搬 Q6DSP/ALSA 公共修复候选，不搬 Y700 的板级音频。** Y700 的 `CS35L45 ×2 + WCD9385 + PRIMARY_MI2S` 是 Y700 板级方案；9R 的官方 20828 源码初步显示的是 bolero-codec 与 **NXP tfa98xx@34/@35（TFA9874）**，不是 CS35L45（[9R kona-audio.dtsi:36-57, 192-211](D:/GitHub/op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/kona-audio.dtsi)）。需要先确认 9R 的实际 codec、功放、SoundWire/MI2S、供电/复位，再决定移植哪些 q6dsp 补丁以及是否要写 TFA9874 支持。
7. **DP/4K60：用 9R 自己的 605 拓扑，参考 Y700 的失败模式，不照搬 4-lane/NB7 值。** Y700 有 NB7VPQ904M redriver 和已实测的 4-lane HBR3；9R 官方 20828 的 `sde_dp` 则指向 `fsa4480`、`pm8150b_pdphy`、`usbplug-cc-gpio = tlmm 65`、`usb_qmp_dp_phy`（无 NB7 结点的证据）。主线 7.3.10 有 fsa4480 typec switch/mux 驱动，且其代码显式处理 DP State C/D/E/F；但是否足够支撑 AUX/HPD 需要审计（[9R display/kona-sde-display.dtsi:172-185](D:/GitHub/op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/display/kona-sde-display.dtsi)，[9R kona-audio.dtsi:181-188](D:/GitHub/op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/kona-audio.dtsi)）。
8. **相机：优先复用 bring-up 方法与用户态验证方法，当前不要把“原厂硬件 ISP/IPE”当近期目标。** Y700 最终可用的是“CAMSS RDI RAW10 + 自研用户态软件 ISP + IRIS 硬编码”，而 Spectra BPS/IPE/A5 ICP 仍需整套下游 camera 栈（159,641 行参考代码、缺 13 个头文件、依赖 SMMU/CPAS/HFI/HAB），明确不是打开几个 Kconfig（[camera-isp-dsp-research.md:5-12, 127-131, 155-176](D:/GitHub/Y700/docs/camera-isp-dsp-research.md)）。

### P2：精调

9. **启动/CPU/GPU 提速项**多数是通用方法且 9R 已完成大半（OSM L3 interconnect、GPU、Vulkan、nolpi、no logo）。可继续审查：wait-online、initramfs 精简、`=m` 缺模块导致的 deferred probe、可选 regulator 的 dummy 警告、未启用节点、是否还有 `clk_ignore_unused regulator_ignore_unused pd_ignore_unused`、固件在 initramfs 与 rootfs 双份。ThinLTO 在 Y700 无任何跑分收益（[lessons-learned.md:202-218](D:/GitHub/Y700/docs/lessons-learned.md)），不值得为了“提速”改。
10. **不要把充电驱动迁移当作复用。** 9R 是 MP2650，Y700 是 PM8150B/SMB5；不同芯片、不同 policy。只复用方法：先读电量计与实际电流、先看 AICL/ICL、不要写 FV/ICL 硬修、异常时 reboot 恢复、绝不用错误 PMI8998 公式（[charging.md:110-125, 240-275](D:/GitHub/Y700/docs/charging.md)，[safety.md:37-61, 102-112](D:/GitHub/Y700/docs/safety.md)）。

---

## 1. 复用边界：什么是通用主线，什么是 Y700 专有

### 1.1 可以优先考虑的“通用/结构”类

- 主线上通用的驱动 bug 修复与设备无关机制：Q6DSP/ASoC/SoundWire/QMP/DPU/DSI/CAMSS/tcpm 的补丁，仍要确认 9R 的 IP 版本、代码路径和补丁是否在 7.3.10 上游已存在。
- 工程方法：最小 config 增量 bring-up、单变量对照、检查 `devices_deferred`、initramfs 与 rootfs 各放运行期固件、把 built-in 驱动所需固件在 switch_root 前准备好、用 `systemd-analyze`/`journalctl` 验证而不是只看服务 active。
- 用户态方法：V4L2 `media-ctl` + `v4l2-ctl` 验证 media graph；`wpctl`/`pw-play` 验证 PipeWire 路由；用 `bluetoothctl` + `wpctl inspect` 验证 A2DP profile/codec；用真实外设/用户目视验收，不把“进程启动/设备枚举”当功能验证。
- 安全流程：任何上电、寄存器写、GPIO、电压、时序都须有 9R 本机证据和回滚；先只读 ID，再决定是否继续。

### 1.2 必须按 9R 重查、不能照搬的 Y700 板级值（集中清单）

| 项目 | Y700 的值/做法（仅作示例，禁止照搬） | 9R 的当前证据/审计方向 |
|---|---|---|
| 显示面板 | NT36523，1600×2560，双 DSI；DSI `data-lanes`、link timing 等 | 9R 是 AMB655X 1080×2400 单 DSI；面板 supplies/reset/pinctrl 已按 605；P1 仍有 vout 顺序、120Hz vporch 待审计（[param-audit-605.md](D:/GitHub/OnePlus9R/docs/param-audit-605.md)） |
| DP redriver / mux | NB7VPQ904M @ 0x19；`onnn,eq = <4 6 6 4>`、flat-gain `<2 3 3 2>` 等 vendor 标定值；`data-lanes=<0 1 2 3>`；`link-frequencies` HBR/RBR/HBR2/HBR3 | 9R 官方 20828 `sde_dp` 使用 `fsa4480`、`usbplug-cc-gpio=<&tlmm 65 0>`；不能把 Y700 的 4-lane/NB7 均衡值写入 9R。DP lane 数/速率由 9R PHY 与 sink 实测 |
| DP altmode VDO | source VDO `0x00001c46`（Y700 配置） | 9R source VDO 应从 9R 官方 DT/硬件能力审计 |
| USB-C 口/Type-C | Y700 的 `op-sink-microwatt=10000000`、connector 端口拓扑 | 9R 当前 DTS 有 `op-sink-microwatt=18000000`，审计已标记为 K40S 值、应回到 605 证据 |
| 音频 codec/功放 | WCD9385（reset GPIO32）、双 CS35L45（i2c4 0x30/0x31，reset GPIO131，IRQ GPIO68） | 9R 官方 20828：`bolero-codec`，`tfa98xx@34/@35`，`tfa9874_vdd=<&pm8150_s4>`，reset GPIO 91/99（[kona-audio.dtsi:192-211](D:/GitHub/op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/kona-audio.dtsi)） |
| 音频增益/槽位 | SPK1/2 Digital PCM Volume=409、Analog=3；ASPRX1/2 slot 0/1；SPK1 不交换 DSP_RX1/2 | 9R 必须从原厂混音器/UCM/官方源码逐项核对；不能为“够响”抬高增益 |
| 相机传感器 | 前 S5K4H7 @ cci0_i2c1 0x10、CSIPHY3、MCLK1、reset 109；后 OV13B10 @ cci1_i2c1 0x36、CSIPHY1、MCLK3、reset 92；VCM GT9768 0x0c | 9R 官方 20828 camera DTS 注释写的是 IMX586 / IMX481 / IMX471，且每个 sensor 的 CSIPHY/CCI/PM8008/L# 电源不同、MCLK 19.2 MHz（[camera DTS:230-560](D:/GitHub/op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/camera/kona-oem-camera-lemonades_t0.dtsi)） |
| 相机电源 | 3 个固定电源：GPIO84=2.8 V、GPIO99=1.2 V、GPIO78=1.8 V；VAF=PM8150A L7 | 9R 用 PM8008 L1/L2/L3/L4/L7 等及 PM8150A S8、BOB；绝不能复制 Y700 的三个 fixed regulator |
| 相机寄存器表/init | 来自 Y700 `qtech_s5k4h7.bin`、`TXD_ov13b10.bin`；GT9768 actuatorDriver；CFA 前 GRBG、后 BGGR | 9R 必须用自己的 sensor module/vendor 表；CFA、曝光/增益地址不能互相套用 |
| 相机 MCLK | 24 MHz（Y700 两个 sensor） | 9R 官方 camera DTS 反复写 `clock-rates=<19200000>`（19.2 MHz）；Y700 的 24 MHz 不适用 |
| Charger | PM8150B/SMB5、`qcom_pm8150b_charger`、stock 30 W profile、FCC 5.8 A/FV 4.48 V/JEITA 等 | 9R 是 `mps_mp2650_charger` + 605 参数；Y700 驱动和数值都不适用 |
| 电池/电量计参数 | Y700 6550 mAh、BQ27Z561、包里 profile 等 | 9R BQ27541；只用其现有 605 数据 |
| SoC 内存布局/ABL DTB | 删除 `/memory` 硬编码；boot.img DTB 段 + `qcom,board-id=<0x2010008 0>` 的 434 B dtbo 占位；ABL 填 memory/initrd/kaslr | 9R 的 board-id、ABL 行为、boot header、dtbo 分区均不同，且 9R 当前 dtbo 为空；不能照搬，需单独审计 |
| boot 分区与镜像包装 | boot_a=100,663,296 B；Image 前加 0x180000 包装、对齐 `a0200000`；只有 Y700 实测成立 | 9R 当前 boot 镜像为 96 MiB、已运行 v41；不要套用 Y700 的偏移/包装 |
| GPU ZAP | Y700 的 `a650_zap.mbn`（板签名） | 9R 已用 9R 自己的 605 候选，SHA-256 `2b0e2832…1637`；**不能换成 Y700 或 generic linux-firmware ZAP**（generic 被 PAS 拒绝） |
| 其他板级 | 按键、马达、温度 ADC 通道、面板/触控 GPIO、Wi-Fi/BT enable、PD PDO 等 | 全部只能从 9R 605 DTBO/官方源码复核 |

这张表是防误用的“反例清单”，不是要求把 Y700 值当作否定 9R 值。**判断标准始终是 9R 本机证据。**

---

## 2. 外接 4K60 DisplayPort（DP / altmode / VCONN / HPD / DP audio / DPU / topology）

### 2.1 Y700 的事实链

1. **Y700 2-lane → 4K30。** 初始 `&mdss_dp_out data-lanes=<0 1>` 时，DP debug 是 `rate=540000, num_lanes=2`，4K 最高 30 Hz。只给 `link-frequencies` 加 HBR3 列表（`1620000000 2700000000 5400000000 8100000000`）仍然只有 2 lane；显示器 VDO `0x00141447` 只广告 Pin Assignment C/E（4-lane DP-only），所以必须 4 lane（[status.md:591-601](D:/GitHub/Y700/docs/status.md)）。
2. **`data-lanes=<0 1 2 3>` 后**：`dp_debug` 为 `rate=540000, num_lanes=4, bw_code=20`，DP active 3840×2160@60、533.28 MHz、bpp 30；`modetest -M msm -c` 能看到 3840×2160@60；用户确认无黑屏/闪屏（[status.md:601-610](D:/GitHub/Y700/docs/status.md)，[lessons-learned.md:46-69](D:/GitHub/Y700/docs/lessons-learned.md)）。
3. **物理限制**：4K60 使用 4 lane DP（C/E）时，同一 USB-C 口不能同时 SuperSpeed USB3；需要 USB3 时只能 2-lane DP（该 Y700 显示器则只能 4K30）（[lessons-learned.md:22-23, 67-69](D:/GitHub/Y700/docs/lessons-learned.md)）。
4. **Y700 的依赖链/拓扑**：
   - `TYPEC_TCPM`、`TYPEC_QCOM_PMIC`、`TYPEC_DP_ALTMODE`、`TYPEC_MUX_NB7VPQ904M`、`DRM_AUX_HPD_BRIDGE` 缺任何一个（=`m` 而模块未加载）时，会出现 `aux_bridge ... failed to acquire drm_bridge`、`ae90000.displayport-controller` 返回 517，DP 组件不绑定。
   - 因为 **MDSS 是 component master**，DP 不绑定 → 不注册 DRM card0 → 不只是外接不亮，**内部 DSI 也黑屏**（[status.md:209-259](D:/GitHub/Y700/docs/status.md)）。
   - Y700 在中间阶段把 `&mdss_dp` disabled，才先让 DSI 的 `card0-DSI-1` 出来；DP 的 altmode/aux bridge 缺依赖时“只开一半”反而拖垮内部显示。
   - `REGULATOR_QCOM_USB_VBUS=y` 是 TCPM/typec 能 probe 的前提之一；=`m` 未加载会使 typec connector deferred（[status.md:304-308](D:/GitHub/Y700/docs/status.md) 是 USB 角色路径的同类根因）。
   - altmode 节点必须是 connector 的**直接子节点**（与 `ports` 同级），不能放进 `ports` 里，否则 TCPM 不注册 `port0.0` / 不绑定 `typec_displayport`（Y700 DTS 注释，[sm8250-lenovo-tb9707f.dtsi:1065-1088](D:/GitHub/Y700/kernel/dts/sm8250-lenovo-tb9707f.dtsi)）。
   - `ports`: `port@0`=HS、`port@1`=SS/mux、`port@2`=SBU；NB7VPQ904M 的 `retimer-switch`/`orientation-switch` 和 typec mux 注册补丁 0020-0026；`suspend` 时 disable redriver 的补丁 0046（[patches/README.md:96-145](D:/GitHub/Y700/patches/README.md)）。
5. **HPD / VCONN / DP audio 的文档边界**：
   - HPD 在 Y700 是通过 `TYPEC_DP_ALTMODE` + `DRM_AUX_HPD_BRIDGE` + aux bridge 这条线工作的；文档没有给出独立的 HPD GPIO 流程。
   - **VCONN 在 Y700 文档中没有单独实现或实测记录**；不要从 Y700 抄 VCONN DTS/寄存器。9R 应以本身 TCPM/PMIC 的 VCONN 状态机为准。
   - **DP audio（DisplayPort 音频）在 Y700 文档中没有记录、DTS 中也没有 snd-hdmi/lpass DP audio 路径证据**。不能把 Y700 的“音频可用”理解为 DP 音频已验证；9R 的 DP audio 必须单独验证（`aplay -l`、ELD、`/proc/asound`、HDMI/DP PCM 设备、HDP 热插拔）。
   - Y700 文档只描述了 DP 视频拓扑；DPU 补丁 `0028`（master-only INTF timing）针对的是 **bonded dual-DSI video mode**，不是 DP，也不适用于 9R 的单 DSI（[patches/0028 说明](D:/GitHub/Y700/patches/0028-drm-msm-dpu-start-only-the-master-INTF-timing-engine.patch)）。9R 当前 DSI 的 clk reparent WARN 不要误归因到 DP。

### 2.2 9R 的初步 605 拓扑（下一步审计线索）

- 9R 官方 20828 `display/kona-sde-display.dtsi:172-185`：`&sde_dp` 有 `qcom,dp-usbpd-detection = <&pm8150b_pdphy>`、`qcom,ext-disp = <&ext_disp>`、`qcom,dp-aux-switch = <&fsa4480>`、`qcom,usbplug-cc-gpio = <&tlmm 65 0>`，并列进 `connectors`。
- 同 project `kona-audio.dtsi:183-188`：`fsa4480@42`，compatible 为 downstream `qcom,fsa4480-i2c`；`kona-usb.dtsi:163` 有 `usb_qmp_dp_phy: ssphy@88e8000`；`kona-pmic-overlay.dtsi:200-205` 同时给 `&usb_qmp_dp_phy`、`&sde_dp` 挂 `extcon = <&pm8150b_pdphy>`。
- 与 Y700 不同：**20828 的 sde_dp 没有 NB7VPQ904M redriver 证据，使用 FSA4480 作为 AUX/音频开关**。主线 7.3.10 已有 `CONFIG_TYPEC_MUX_FSA4480`（`drivers/usb/typec/mux/fsa4480.c`），该驱动注册 typec switch + mux，并对 `TYPEC_DP_STATE_C/D/E/F` 设置 SBU/USB；这是比照搬 Y700 NB7 更现实的起点。但主线是否还需要额外的 `drm_aux_bridge`/HPD 链接、以及 9R 的 QMP combo PHY能否 4-lane 输出，仍需按 605 源码/实测确认。
- 9R 当前 DTS 的 connector 只有 `ports`，没有 `altmodes`；`CONFIG_TYPEC_MUX_FSA4480` 也未在当前 config 片段中启用。**这两条只是“尚未启用”，不是要照 Y700 的 NB7 补上。**

### 2.3 9R 可执行的 DP bring-up 顺序

1. 先确认 9R 官方 20828 的 `&sde_dp`、`usb_qmp_dp_phy`、`fsa4480`、`ext_disp`、`pm8150b_pdphy`、TLMM 65 是否全部是 hardware-Active；核对 605 DTS 与当前主线 dts 的节点名/端点是同一硬件。不要复制 Y700 的 `data-lanes`、`link-frequencies`、VDO、NB7 均衡值。
2. 保持 `&mdss_dp` disabled 做一轮基线：记录 `ls /sys/class/drm`、`card0-DSI-1/status`、`dmesg --level=err,warn`。
3. 启用 DP 的依赖时使其为 **built-in**（若使用无模块的 initramfs boot）：`CONFIG_TYPEC_TCPM=y`、`CONFIG_TYPEC_QCOM_PMIC=y`、`CONFIG_TYPEC_DP_ALTMODE=y`、`CONFIG_DRM_AUX_HPD_BRIDGE=y`、9R 所需的 `CONFIG_TYPEC_MUX_FSA4480=y`。用 9R 的 connector 端口图连接 QMP combo PHY 的 DP-in 端点；参考 Y700/主线 `usb_1_qmpphy_dp_in` 的写法即可，但端点名、端口号、lane 映射要按 9R 官方 DTS 和当前主线 binding。
4. 先验证 1080p/2-lane 与 HPD/EE；再逐项验证 4-lane/HBR3、4K60。每一步读：
   - `/sys/class/drm/card0-DP-1/{status,enabled,modes,edid}`
   - `/sys/kernel/debug/dri/*/DP-1/dp_debug`（路径以 9R 为准）
   - `modetest -M msm -c`
   - `/sys/class/typec/port0-partner/.../vdo`
   - `dmesg` 的 `typec_displayport`、`aux_bridge`、`displayport-controller`、`dp_debug`（[lessons-learned.md:54-58](D:/GitHub/Y700/docs/lessons-learned.md)）。
5. **如果 `card0` 消失**：优先看 `/sys/kernel/debug/devices_deferred` 和 `dmesg` 中的 517/`failed to acquire drm_bridge`，不要把 DSI 面板参数改坏。若 DP 暂时搞不定，恢复 `&mdss_dp disabled` 并保留内部显示。
6. **不要把 `Page flip failed: drmModeAtomicCommit: ... EINVAL` 直接归因于 4-lane DP。** Y700 那次真正相关的是 NetworkManager/networkd 切换后的中间状态；修复网络管理后，4-lane 无 hub 冷启动正常。做单变量（2-lane/4-lane、接显示器/不接、hub/无 hub）后再下结论（[lessons-learned.md:59-66](D:/GitHub/Y700/docs/lessons-learned.md)，[status.md:648-656](D:/GitHub/Y700/docs/status.md)）。

---

## 3. 音频系统（q6afe / qdsp6 / ALSA / UCM / CS35L45 / WSA / 扬声器保护）

### 3.1 Y700 最终架构（仅作结构参考，勿照搬）

- Q6V5 PAS 启动 ADSP；`wcd9385` 在 SoundWire 上绑定；两个 `cs35l45`（i2c4 0x30/0x31）probe；`snd-sm8250` 注册 card0 “TB9707F”，有 MultiMedia1/2/3 播放/采集节点（[status.md:527-531](D:/GitHub/Y700/docs/status.md)）。
- SoundWire：`swr1` → WCD9385 RX，`swr2` → WCD9385 TX，`swr0`/WSA 相关节点在 Y700 DTS 存在但**Y700 不以 WSA 为扬声器路径**；扬声器是 PRIMARY_MI2S → 两个 CS35L45（[DTS:1670-1955](D:/GitHub/Y700/kernel/dts/sm8250-lenovo-tb9707f.dtsi)）。
- 板级值（禁止复制）：WCD9385 reset GPIO32、四路 micbias 2.75/2.70/2.75/1.80 V、MBHC 阈值、CS35L45 reset GPIO131、IRQ level-low GPIO68、`vdd-a=S4A`、ASP 配置等；9R 必须按自己 605 DTBO/官方源码/功放数据表核对。
- Y700 的 `tb9707f-jack` 明确说两路输出共用同一个 front end（MultiMedia1），DSP 会同时喂 WCD9385 和 CS35L45，没有硬件 mute；因此用户态必须按耳机插入状态切路由（[rootfs/tb9707f-jack:3-20](D:/GitHub/Y700/rootfs/tb9707f-jack)）。这是 Y700 拓扑的结论，不能假定 9R 也是这样。

### 3.2 值得优先评估的通用 Q6DSP/ALSA 补丁（要先核对 7.3.10 是否已有及 9R 是否用同一路径）

| 补丁 | 症状/根因 | 9R 适配判断 |
|---|---|---|
| `0029` q6afe `cdc_dma_cfg.sample_rate` u16 | 96/192 kHz 被截断（96000→30464），DSP 拒绝，`q6afe_port_start` -22 | 通用；若走 codec-DMA 高采样率，低风险候选 |
| `0030` q6adm `endpoint_id_2` | `kzalloc` 留 0，ADM_CMD_DEVICE_OPEN_V5 第二 endpoint 应为 `0xFFFF` IGNORE；高采样率 CODEC-DMA COPP open 被 DSP 拒绝 | 通用 |
| `0032` q6routing S24_3LE | `bits_per_sample` 留 0，q6adm_open 收到 0，DSP error[1] | 只有 9R 路由实际走 S24_3LE 才需要 |
| `0033` DPCM frontend `ignore_pmdown_time` | frontend 多等 5 s DAPM，PA 在 SoundWire/AFE 拆除后才断电，产生 suspend/采样率切换的 pop | 通用且对耳机/扬声器切换有价值；但要确认 9R 同类 DAPM 路径 |
| `0034` wcd-clsh active state bitmask | 立体声第二通道重新进 force IQ，Class-H 停在 startup IQ；单通道拆除破坏共享寄存器 | 仅 9R 用 WCD937x/938x/939x 类 codec 时 |
| `0035` wcd938x HPHL POST_PMD 寄存器写错 | 写成了右声道 `RDAC_HD2_CTL_R` 而非左声道 `_L`，左通道无法正常拆除 | 仅 9R 用 wcd938x 且同路径时 |
| `0040` SoundWire RX 按 PCM 宽度 / TX 保留 1-bit PDM | RX 播放被钳成 1-bit PDM；TX 捕获/AMIC 需保留 PDM | 若 9R 用 Qualcomm SoundWire codec 则通用候选 |
| `0041` q6asm 24/32-bit | S24_LE/S24_3LE/S32_LE 播放的 V3 PCM format block/container | 通用；实测覆盖 48/96 kHz |
| `0042` SM8250 MI2S 32-bit slots/IBIT/jack | 需要 IBIT = fs×ch×32 并释放 clock vote；固定的 S16/48k 限制多采样率 | 如果 9R 走 MI2S speaker/耳机，重点评估；其中 CS35L45 改动不适用 |
| `0043` qdsp6 drvdata 在 clk 注册前 | SSR 重注册 clk 触发 prepare，`dev_get_drvdata` NULL → 内核 oops | 通用稳定性修复，建议先 cherry-pick 核对 |
| `0044` q6afe LPASS vote/devote 响应 + NULL guard + ADSP ready | 投票响应未处理导致 3 s 超时；SSR unbind NULL；ADSP 未 ready 就建子设备 | 通用稳定性修复 |
| `0045` MI2S IBIT 时 vote LPASS MACRO+DCODEC | 44.1k 系 IBIT 时钟源需两个 block vote，否则 ADSP ClockSources.c 崩 | 仅 9R 实际用 MI2S 时钟路径时；核对 9R 的时钟源 |

补丁正文、测试场景与修复说明在 [patches/README.md:96-145](D:/GitHub/Y700/patches/README.md) 和各 patch 文件头；建议直接 `git show`/读 patch 的 commit message，不要只按文件名判断适用性。

### 3.3 Y700 的 CS35L45/扬声器保护经验（只学机制，不复制参数）

- **每个 amp 必须加载自己的 protection firmware**：`cirrus,firmware-uid` 作为 wm_adsp `system_name`，分别选择 `...spk1` / `...spk2`；没有这个属性两个 amp 会拿到相同 firmware（[lessons-learned.md:103-104](D:/GitHub/Y700/docs/lessons-learned.md)，[patches/README:67-68](D:/GitHub/Y700/patches/README.md)）。
- **DSP 上电/加载顺序**：下载 work 必须先 flush；`CORE_SOFT_RESET` → `CCM_PM_REMAP` → SYNC；先使能 AMP 输出级，再设路由，最后开 Preload；否则首播 `Failed to set mailbox cmd 2`、`POST_PMU -42`、watchdog 或静音（[lessons-learned.md:103-108](D:/GitHub/Y700/docs/lessons-learned.md)；[rootfs/tb9707f-jack:96-135](D:/GitHub/Y700/rootfs/tb9707f-jack)）。
- **不要允许 runtime autosuspend hibernate DSP**，除非已专门验证；Y700 把 hibernate 改为仅在 DT 有 `cirrus,allow-hibernate` 时启用，最终 Y700 未设（[lessons-learned:105-108](D:/GitHub/Y700/docs/lessons-learned.md)，[patch 0050](D:/GitHub/Y700/patches/0050-ASoC-cs35l45-fix-boot-remap-SYNC-and-hibernate-handling.patch)）。这是 DSP runtime PM，与系统 s2idle 不同。
- **路由用 stock，不交换/改槽位**：Y700 上把 SPK1 的 DSP_RX1/2 交换导致两 amp 都出左声道；把 ASPRX slot 从 0/1 改成 1/0 使保护 DSP 静音。ASPRX1=slot0、ASPRX2=slot1 是 Y700 stock（[lessons-learned.md:109-111](D:/GitHub/Y700/docs/lessons-learned.md)）。
- **不要在 amp runtime suspend 时 raw I2C 读写 CS35L45**：Y700 曾直接访问 0x4820 导致 I2C/IRQ 线程卡住，只能重启恢复（[lessons-learned.md:16-20](D:/GitHub/Y700/docs/lessons-learned.md)）。调试经 regmap/控件并保持 amp 唤醒。
- **音量问题先看软件状态**：Y700 的“100% 仍小”实际是 PipeWire default sink `MUTED`；硬件数字 409/模拟 3 是 stock，不能为响度随意超 stock（[lessons-learned.md:118-120](D:/GitHub/Y700/docs/lessons-learned.md)）。
- **采集固定 48 kHz**：GNOME/PipeWire 默认试 44.1 kHz，WCD TX macro 报 `Invalid TX sample rate: 44100`；Y700 用 WirePlumber `alsa_input.*` 规则 `audio.rate=48000` 并验证 `pw-record`（[status.md:552-559](D:/GitHub/Y700/docs/status.md)）。9R 的 codec 若也有此限制，从 9R 官方支持采样率确认后照做。

### 3.4 UCM / ALSA / PipeWire 的运行时陷阱

来自 [rootfs/tb9707f-jack](D:/GitHub/Y700/rootfs/tb9707f-jack:3-20, 43-54, 83-140) 的 Y700 实测注释：

- **同一 PCM 建两个 UCM playback device** 会产生没有 sink 的假输出（PipeWire 只显示 dummy output）；Y700 的解决：UCM 只描述 codec（耳机+麦克风），MI2S 功放分支由独立的 `tb9707f-jack` 服务管理。
- **两路路由不能同时打开**：Y700 上若同时连接耳机路由和扬声器路由，在耳机未插时 codec 不收 SoundWire 帧，共享 ASM session 两周期后停住，整个 PCM 所有流卡死。Y700 底层必须同时切 `RX_CODEC_DMA_RX_0 Audio Mixer MultiMedia1` 与 `PRI_MI2S_RX Audio Mixer MultiMedia1`（[tb9707f-jack:47-54, 88-95](D:/GitHub/Y700/rootfs/tb9707f-jack)）。
- **耳机 jack 的 D-Bus/sysfs/evdev 来源**：Y700 无 sysfs jack 结点，只能读 evdev `SW_HEADPHONE_INSERT`；codec 在 suspend 时会发一次假的 unplug，WirePlumber 重建 sink 时会重放 UCM verb；Y700 用事件驱动 + 超时/30 s 读回校验，避免“耳机插着但扬声器又开”。9R 必须查自己 codec 的 jack 来源，不能照搬名称。
- **UCM 启动早期 “no backend DAIs enabled”**：Y700 启动早期在 UCM 路由未生效前会看到一条 `MultiMedia1: ASoC: no backend DAIs enabled`；不能据此称音频坏，也不能不调查就当正常（[status.md:671-680](D:/GitHub/Y700/docs/status.md)）。
- 验证命令模式：`aplay -D hw:0,0`（S24_3LE 立体声 440/660 Hz）、`arecord -D hw:0,1`（但 PipeWire 占用会 busy）、`pw-record --target 43 --rate 48000`、`wpctl get-volume @DEFAULT_AUDIO_SINK@`、`wpctl set-mute ... 0`、`wpconsole` 的 `wpctl inspect`（[lessons-learned.md:112-120](D:/GitHub/Y700/docs/lessons-learned.md)）。9R 卡号/设备名以实机为准。

### 3.5 WSA 与 DP audio

- **WSA**：Y700 文档没有把 WSA 作为已验证扬声器路径；Y700 用 WCD9385 + 外部 CS35L45。不要因为 `sm8250.dtsi` 有 WSA 节点就启用/照搬；9R 官方 20828 的 `kona-audio.dtsi` 确有 `wsa_swr_master` 和 bolero 节点，但功放是 tfa98xx；WSA 是否参与 9R speaker/capture、如何与 TFA98xx 组合，必须按 605 审计。
- **DP audio**：见 §2.1；Y700 无文档/无 DTS 证据，不能算已验证。

---

## 4. suspend/resume（s2idle/deep、设备、固件留存、失败模式）

### 4.1 Y700 已实测的范围

- `CanSuspend=yes`，`/sys/power/mem_sleep = [s2idle]`；`/sys/power/state` 有 `freeze mem disk`；`CanHibernate=na`（无 swap，S4 hibernate 未配置、不声称支持）（[power-suspend-chinese.md:83-90](D:/GitHub/Y700/docs/power-suspend-chinese.md)）。
- 需要的配置：`CONFIG_POWER_RESET_QCOM_PON=y`、`CONFIG_RTC_DRV_PM8XXX=y`、`CONFIG_INPUT_PM8941_PWRKEY=y`。Y700 最初把 PON/RTC 设 `=m` 但 rootfs 没有模块，导致 `/proc/bus/input/devices` 没有电源键、`/sys/class/rtc` 为空，无法用 RTC 唤醒（[power-suspend-chinese.md:34-49](D:/GitHub/Y700/docs/power-suspend-chinese.md)）。
- 启动后应有：`pm8941_pwrkey` 输入、`rtc-pm8xxx ... registered as rtc0`、`/sys/class/rtc/rtc0/wakealarm`、`/sys/class/wakeup/wakeup*/name` 中的 pwrkey/rtc（[power-suspend-chinese.md:43-49](D:/GitHub/Y700/docs/power-suspend-chinese.md)）。
- 实测：菜单 `systemctl suspend`，等几秒按一次电源键能回到桌面，触摸正常；`suspend_stats success=3 fail=0`（[power-suspend-chinese.md:90-117](D:/GitHub/Y700/docs/power-suspend-chinese.md)，[status.md:433-440](D:/GitHub/Y700/docs/status.md)）。
- **没有验证过 deep sleep**；Y700 只用了 s2idle。不要将 s2idle 成功外推为 deep 可用，也不要假设 deep 一定存在。

### 4.2 Y700 最重要的 resume 根因：firmware 两份

- 第一次 s2idle 后触摸失效，dmesg：
  `Direct firmware load for novatek/nt36523.bin failed with error -2`、
  `nvt_ts_resume: download firmware failed`，以及 `a650_zap.mbn` 加载失败。
- 根因：**initramfs 在 switch_root 后被释放**；触摸/GPU 驱动 resume 再次 `request_firmware()`，但 rootfs `/lib/firmware` 缺文件。修复是把 4 个运行期固件也安装到 rootfs 并与 initramfs 同时保留。之后 s2idle 3 次成功、dmesg `err,warn` 0 行（[power-suspend-chinese.md:93-117](D:/GitHub/Y700/docs/power-suspend-chinese.md)）。
- 9R 行动：核对 `artifacts/initramfs-firmware/` 与 rootfs `/lib/firmware` 的实际内容，特别检查 `qcom/sm8250/a650_zap.mbn`、`qcom/a650_gmu.bin`、`qcom/a650_sqe.fw`、`ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin`、`qca/htbtfw20.tlv`、`qca/htnv20.bin`、`regulatory.db*`、触摸/GPU/ADSP 驱动在 resume 时会重新请求的固件。9R 的 `CONFIG_FW_LOADER_COMPRESS` 未开，rootfs 中必须是 plain 文件（AGENTS 已强调 rootfs `.zst` 要解压）。
- 注意：Y700 的 4 个文件清单不能抄；9R 有自己的触摸、GPU、ADSP、Wi-Fi/BT 固件清单。

### 4.3 Y700 设备侧其它 runtime-PM 失败模式

- **CS35L45 DSP hibernate**：runtime autosuspend 会 hibernate DSP，首播 `Failed to set mailbox cmd 2` / POST_PMU -42 / watchdog；Y700 改为默认不允许 hibernate（[lessons-learned.md:103-108](D:/GitHub/Y700/docs/lessons-learned.md)）。这与系统 suspend 是两套。
- **ADSP SSR**：q6dsp 时钟注册前未设 drvdata，SSR 时 oops；q6afe 未处理 vote/devote 响应/NULL/ADSP ready 会超时或崩；这些都是 suspend/SSR 稳定性候选（patch 0043-0045）。
- **Type-C/USB 复习**：NB7VPQ904M 在 system suspend 时 disable 的补丁 0046；Y700 的 DP/typec 组件在缺依赖时会 deferred。不要用 `unbind/rebind` 当复位；Y700 充电驱动 unbind 曾因 wake IRQ `-EEXIST` 导致驱动消失，只能重启（[lessons-learned.md:286-290](D:/GitHub/Y700/docs/lessons-learned.md)，[charging.md:252-254](D:/GitHub/Y700/docs/charging.md)）。
- **不要开 GNOME 自动 suspend 来测 suspend**：Y700 最终设 `power-button-action='nothing'`、`sleep-inactive-*=nothing`，电源键短路只熄/亮屏，不挂起；真正测试从 console/`systemctl suspend` 手动触发并保留 SSH/串口访问（[power-suspend-chinese.md:34-82, 173-202](D:/GitHub/Y700/docs/power-suspend-chinese.md)）。9R 使用 Phosh，UI 项和 systemd/logind 路径需按 9R 自己核对，不能直接套 GNOME 命令。
- Y700 曾需单一熄屏执行器：独立 `screen-toggle` 与 GNOME 原生 idle 双系统会互相打架；用 GNOME `IsInhibited(8)` 尊重视频唤醒锁，并用 `setpriv` 降权查询用户 bus（[power-suspend-chinese.md:173-202](D:/GitHub/Y700/docs/power-suspend-chinese.md)）。9R 的 Phosh 对应能力（ScreenSaver.SetActive / Phosh idle-inhibitor）已在 9R 的电源键/熄屏工作中验证，不能直接套 Y700 的 GNOME daemon。

### 4.4 9R 的 s2idle 起步清单

1. 加 `CONFIG_RTC_DRV_PM8XXX=y`（或确认你的 rootfs 装有对应模块）；确保 `CONFIG_POWER_RESET_QCOM_PON=y`、`CONFIG_INPUT_PM8941_PWRKEY=y` 仍在。9R 目前只确认了后两者，尚未有 RTC 的实测记录（[9R docs/status.md:70-78](D:/GitHub/OnePlus9R/docs/status.md)）。
2. 核对 rootfs/initramfs 固件两份（§4.2）；列出 `lsinitramfs` + `find /lib/firmware` 的差异。至少先确认 GPU ZAP、GPIO/触摸、Wi-Fi/BT、ADSP下所有 resume 所需文件。
3. 只读确认 `/sys/power/mem_sleep`、`/sys/power/state`、`/sys/class/rtc/rtc0/wakealarm`、`/sys/class/wakeup/*`；从串口/SSH 运行 `systemctl suspend`，数秒后用物理电源键/RTC alarm 唤醒。
4. 验证矩阵：`cat /sys/power/suspend_stats/success`（前后差）、`dmesg --level=err,warn`（前后 diff）、触摸、Wi-Fi、BT、GPU/Phoc、充电角色/MP2650 状态、`systemctl --failed`。Y700 的 `suspend_stats` 成功计数只是必要不充分条件；真正要用户确认触摸/显示恢复。
5. 不要在第一次测试就试 deep/S4；先把 s2idle 做稳定，再看 `/sys/power/mem_sleep` 是否真的提供 `deep`，作为单独课题。

---

## 5. Bluetooth/A2DP 与音频路由

### 5.1 Y700 A2DP 已验证

- 控制器：QCA6390 UART6 → hci0；`bluetoothctl show` 有 Audio Source `0x110a` / Audio Sink `0x110b`；BlueZ 5.85。
- 用户态：PipeWire 1.6.2、WirePlumber 0.5.13、`libspa-0.2-bluetooth`；BlueZ 注册 A2DP Source/Sink 的 SBC/AAC/aptX/LDAC endpoint（日志可见）。
- 验证结果：耳机 Paired/Bonded/Trusted/Connected；`wpctl inspect <id>` 显示 `api.bluez5.profile=a2dp-sink`、`api.bluez5.codec=sbc`；默认 sink 是 `bluez_output.<MAC>`；`pw-play` 48k 16-bit 立体声 WAV，`PW_PLAY_RC=0`，`wpctl status` 显示 output_FL/FR 到蓝牙耳机 active；用户确认双耳听到（[sensors-video.md:314-330](D:/GitHub/Y700/docs/sensors-video.md)）。**HFP/麦克风回传未测**，不能声称。
- 5.1 详细 A2DP 手册在 [status.md:1139-1148](D:/GitHub/Y700/docs/status.md)；SBC 是唯一验证 codec，不要因为 endpoint 列出就声称 AAC/aptX/LDAC 已验证。

### 5.2 相关但独立的 BLE HID 坑

- 可扫描/配对/`hci0 UP RUNNING` 不等于可输入：BLE 键鼠是 HOG（GATT HID UUID `0x1812`），BlueZ input 插件需要 `/dev/uhid`。Y700 加 `CONFIG_UHID=y`、`CONFIG_INPUT_UINPUT=y` 后才有 `/dev/uhid`、`/dev/uinput` 和输入节点（[lessons-learned.md:89-99](D:/GitHub/Y700/docs/lessons-learned.md)）。
- 上游 arm64 defconfig 中 `CONFIG_BT_HIDP=m`；9R 当前 config 片段没有 UHID/UINPUT 覆盖。若 9R 要 BLE 键鼠且无模块装载，需要 built-in 这些选项；这不是 A2DP 必需，但属于同一 BT 用户态验证。
- Y700 的 BT 经验：固件在 initramfs；`last-bd-address`/NVM 占位地址会导致 HCI power-on 失败，使用本机派生的本地管理地址，不能抄 Y700 的值（Y700 自身也是从 persist 写工厂地址或本地管理）。9R 已有自己的 `local-bd-address`，不要改。

### 5.3 9R 行动顺序

1. 若 `bluetoothctl`/`hci0` 已 UP（9R v41 已扫描成功），先安装/确认 `bluez`、`pipewire`、`wireplumber`、`libspa-0.2-bluetooth`；不需要等音频内核。
2. 配对耳机，`bluetoothctl info` 看 UUID 是否含 Audio Sink；`wpctl status`、`wpctl inspect` 确认 `a2dp-sink` 与 codec；设置默认 sink，播放测试音；记录 `pw-play` rc 和 `wpctl` active 路由。
3. 如果没 sink：区分是 PipeWire/BlueZ 没注册 A2DP endpoint，还是 codec 路由问题。A2DP 是蓝牙音频旁路，与本地 speaker codec 无关。
4. 不要复制 Y700 的 `wpctl` 节点号、bluez_output MAC、profile 名称；profiles 按 9R 当前 PipeWire 版本和硬件列出的为准。
5. HFP/mic 回传、LE Audio、AAC 等均应作为独立项验证，默认报告边界。

---

## 6. 相机系统（CSIPHY / CSID / CAMCC / CAMSS / ISP / firmware / IRQ / regulator / security）

### 6.1 Y700 的硬件/驱动事实（全部板级，不可照搬）

| 项目 | Y700 前摄 | Y700 后摄 |
|---|---|---|
| Sensor | S5K4H7（`samsung,s5k4h7`，新 Y700 专有驱动） | OV13B10（vendor 表） |
| DTBO node | `qcom,cam-sensor1`，fragment@44 → `cam_cci0` | `qcom,cam-sensor0`，fragment@45 → `cam_cci1` |
| CCI / master | `cci0_i2c1`，`cci-master=1` | `cci1_i2c1`，`cci-master=1` |
| CSIPHY | 3 | 1 |
| MCLK | MCLK1，24 MHz，GPIO95 | MCLK3，24 MHz，GPIO97 |
| reset | GPIO109 | GPIO92 |
| 7-bit I2C | 0x10（8-bit 0x20） | 0x36（实机 ID 0x560d42） |
| VAF | — | GT9768 @ 0x0c，`vreg_l7c_2p85` 2.856–3.104 V（实测 boot 3.008 V） |
| CFA | GRBG | BGGR |

- DTBO 证据表、解析结果与阶段记录：[camera-bringup.md:8-40](D:/GitHub/Y700/docs/camera-bringup.md)，[camera-bringup.md:42-71](D:/GitHub/Y700/docs/camera-bringup.md)，[camera-bringup.md:106-128](D:/GitHub/Y700/docs/camera-bringup.md)。
- **共享 fixed regulator（Y700，仅示例）**：`camera_vana_ldo` GPIO84=2.8 V、`camera_vdig_ldo` GPIO99=1.2 V、`camera_vio_ldo` GPIO78=1.8 V，均 `enable-active-high`（[camera-bringup.md:31-40](D:/GitHub/Y700/docs/camera-bringup.md)）。绝对不要写进 9R。

### 6.2 9R 的相机拓扑不是 Y700（初步 605 源码核对）

- 9R 官方 20828 `camera/kona-oem-camera-lemonades_t0.dtsi` 有 5 个 `qcom,cam-sensor@` 节点；注释分别出现：
  - `/*wide camera: IMX586*/`（line 230-285，sensor@0，csiphy 0，cci-master 0）
  - `/*ultra_camera: IMX481*/`（line 288-333，sensor@1，csiphy 1，cci-master 1）
  - `/*Front cam: IMX471*/`（line 469-514，sensor@2，csiphy 4）
  - 另有 sensor@4（csiphy 2，cci-master 1）、sensor@3（csiphy 3，cci-master 0）等；具体模组名以 9R 原厂 module/EEPROM 为准（[9R camera DTS](D:/GitHub/op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/camera/kona-oem-camera-lemonades_t0.dtsi:230-560)）。
  - **全部 `clock-rates = <19200000>`（19.2 MHz）**，不是 Y700 的 24 MHz。
  - 每个 sensor 的供电组合不同（如 sensor@0：`cam_vio=L4P(pm8008_l4)`、`cam_vdig=pm8150a_s8`、`cam_vana=L7P`、`cam_v_custom1=pm8150_s5`、`cam_vaf=L3P`；sensor@1：`L4P`、`pm8150a_bob`、`L1P` 等；详见同文件 231-260 及后续每个节点）。**不要复制 Y700 的三个 fixed regulator，也不要照搬其 VAF 由 L7 供电的结论。**
  - 主线上游 7.3.10 的 `drivers/media/i2c` 没有 IMX586/IMX481 驱动（有 `imx471.c`、`ov13b10.c`）；9R 若做相机，先决定传感器驱动来源（原厂 module/社区 driver）与审计，不要直接拿 Y700 的 `VIDEO_Y700_CAMERA`（寄存器表和 sensor 型号都不对）。

### 6.3 可复用的 CAMSS/mainline bring-up 方法

1. **从 DTBO `__fixups__` 读 CCI 拓扑**：fragment target 和 `cci-master` 决定 `cciN_i2cM`，不能按常识猜；Y700 最初就曾误以为两个 sensor 都在 cci1（[camera-bringup.md:8-29](D:/GitHub/Y700/docs/camera-bringup.md)，[lessons-learned.md:317-324](D:/GitHub/Y700/docs/lessons-learned.md)）。
2. **地址用 chip ID 验证**：sensor 模块里的 `slaveAddr` 有 8-bit/EEPROM 段等歧义；先只读 CCI 探测、确认 ID，再决定上电/下载表。Y700 前摄 8-bit 0x20→7-bit 0x10，后摄 0x36 读到 `0x560d42`（[camera-bringup.md:44-71](D:/GitHub/Y700/docs/camera-bringup.md)，[camera-bringup.md:106-128](D:/GitHub/Y700/docs/camera-bringup.md)）。9R 的 ID/地址必须用 9R 原厂资料和自己只读探测。
3. **离线解析 vendor sensor module**：Y700 用 `qti-chromatix-parser` 解 `qtech_s5k4h7.bin` / `TXD_ov13b10.bin` 得到 init/mode 表与电源序列；只解析文件、不执行 vendor 二进制（[camera-bringup.md:42-71](D:/GitHub/Y700/docs/camera-bringup.md)）。
4. **电源顺序来自 vendor module**（Y700 例子：前摄 VIO→VANA→VDIG→RESET→MCLK；后摄 RESET 0→VANA→VDIG→VIO→MCLK→VAF→RESET 1；下电顺序反过来），不是自己“先开 VDD 看看”。必须用 9R 自己的 sequence 和延时（[camera-bringup.md:58-65](D:/GitHub/Y700/docs/camera-bringup.md)）。
5. **media pipeline 必须是完整 graph**：sensor→csiphy→csid→vfe_rdi；sensor 驱动把 sensor→csiphy link 设为 ENABLED|IMMUTABLE；还需用户态 `media-ctl -l` 启用后续 link，`v4l2-ctl` 设 `SGRBG10_1X10/宽x高` 等格式。不能只用默认 UYVY（[lessons-learned.md:333-337](D:/GitHub/Y700/docs/lessons-learned.md)）。Y700 在前摄得到 `media0`、sensor→`msm_csiphy3`→`msm_csid0`→`msm_vfe0_rdi0`→`/dev/video0`；后摄类似通过 `csiphy1`/`csid`/`vfe` 到 `/dev/video3`（[camera-bringup.md:106-128, 149-152](D:/GitHub/Y700/docs/camera-bringup.md)）。
6. **RAW10 unpack 容易出错**：`V4L2_PIX_FMT_SGRBG10P` 每 4 像素 5 字节，前 4 字节是每像素高 8 位，第 5 字节是 2-bit 低位；把它当低位会得到假亮度峰。后摄输出 stride 5264（有效 5260 + 4 padding）；要按实际 stride 解（[lessons-learned.md:337-343](D:/GitHub/Y700/docs/lessons-learned.md)）。
7. **用户态不能盲切流**：Y700 多次 streamon/off 导致 CCI timeout/STREAMON 挂起；改为同一 stream 内用 `s_ctrl` 更新曝光/增益/对焦；切相机偶发 timeout 可重试（[lessons-learned.md:340-343](D:/GitHub/Y700/docs/lessons-learned.md)）。
8. **V4L2 生命周期**：不要直接 SIGTERM 预览进程；必须在信号处理里翻转 flag，退出循环后 `v4l2_stream(0)` + close；`VIDIOC_DQBUF` 前先 `poll(3s)`。否则会留下 subdev `s_stream_enabled=true`，后续 `call_s_stream` WARNING 和永久 DQBUF 卡死（[camera-bringup.md:419-435](D:/GitHub/Y700/docs/camera-bringup.md)，[lessons-learned.md:438-450](D:/GitHub/Y700/docs/lessons-learned.md)）。这是纯用户态修复，值得 9R 自研/测试工具直接采用。
9. **颜色先验 CFA**：Y700 后摄曾全部按 SGRBG 解，用户见红变绿；vendor init `0x3813=0x08` vs 主线 `0x3813=0x09` 推导出后摄 BGGR，修正后颜色恢复（[camera-bringup.md:455-472](D:/GitHub/Y700/docs/camera-bringup.md)，[lessons-learned.md:388-398](D:/GitHub/Y700/docs/lessons-learned.md)）。9R 的 CFA 必须从 9R module 自己的表/模式确认；不要继承 Y700 的 BGGR/GRBG。

### 6.4 对焦 / VCM / libcamera / GPU / encoder 的通用教训

- **VCM 必须在 sensor streaming 后上电并显式设置焦点**：Y700 后摄 GT9768 @ 0x0c 在 streaming 时才可访问；VAF L7 由 boot 默认 3.008 V；`v4l2_ctrl` 默认值不保证在 `start_streaming` 前已写入，实测 DAC=0，所以必须显式 set `focus_absolute` 或 `--focus N`（[camera-bringup.md:162-191](D:/GitHub/Y700/docs/camera-bringup.md)，[lessons-learned.md:346-356](D:/GitHub/Y700/docs/lessons-learned.md)）。9R 的 AF/VCM 硬件不同，不能套 GT9768 地址/寄存器、VAF supply。
- **自动对焦算法**：Y700 旧版 16×16 块 luma 均值梯度对细密纹理混叠、85ms settle 不够；最终用 green 平面 Gaussian 平滑 + 中心差分梯度平方均值，64-DAC hill-climb、250ms settle、drain 4 帧、先输出缓存/默认焦点第一帧再同流对焦（[camera-bringup.md:490-524](D:/GitHub/Y700/docs/camera-bringup.md)）。算法思路可借鉴；**DAC 值、评分阈值、步长/延时都必须用 9R 镜头自己实测**；这些不是“通用值”。
- **libcamera SimplePipeline 需要驱动补接口**：Y700 加了 HBLANK/VBLANK 只读 control 和 pad0 get_selection（CROP/CROP_DEFAULT/CROP_BOUNDS/NATIVE_SIZE），否则 `cam --list` 报 `Mandatory control ... not available / Unable to get rectangle`；这些数值（HBLANK 424/VBLANK 82 等）来自 Y700 sensor timing，9R 要按自己 sensor mode 计算（[camera-bringup.md:193-225, 227-243](D:/GitHub/Y700/docs/camera-bringup.md)）。
- **dma-heap**：Y700 的 `linux,cma` heap 无法分配 52 MB frame，后续 `CONFIG_DMABUF_HEAPS_SYSTEM=y`、`CONFIG_DMABUF_HEAPS_CMA=n`，`/dev/dma_heap/system` 才成功；这是 Y700 的配置选择，9R 是否同样需要按 9R CMA 大小/编译配置确认（[lessons-learned.md:357-364](D:/GitHub/Y700/docs/lessons-learned.md)）。
- **libcamera 的 GCC/调优限制**：Y700 能出流 ~30 fps，但缺 CameraSensorHelper、缺 sensor-specific tuning file（用 uncalibrated.yaml），AGC 仍偏暗；Quick/Chrome/PipeWire camera 未打通；它只是实验路线，不是主相机（[camera-bringup.md:218-225](D:/GitHub/Y700/docs/camera-bringup.md)）。9R 若走 libcamera，要准备 CameraSensorHelper + tuning。
- **GPU 去马赛克**：Y700 实测只快约 80–150 ms，前摄几乎无收益，且有 EGL 清理 60 s 超时；GPU 路径必须保留 CPU 回退（20 s timeout）；`GL_RGB glReadPixels` 不可靠，必须 `GL_RGBA`/UNSIGNED_BYTE；旧静态 glibc 里 dlopen EGL 会段错误（[camera-bringup.md:390-417](D:/GitHub/Y700/docs/camera-bringup.md)，[lessons-learned.md:419-435](D:/GitHub/Y700/docs/lessons-learned.md)）。不要以“用了 GPU”为成功，必须测端到端时间/画质/CPU。
- **IRIS 硬件编码**（不是 camera ISP）：`/dev/video15` 的 h264_v4l2m2m 对宽度需 128 对齐、高度需 16 对齐（Y700 最终 front 896×624/rear 1152×784），否则花屏/段错误；`-b:v 6M` 没有真正改变 `video_bitrate`，实测仍约 30 Mbps；ffmpeg 首包一条 `missing picture` 警告但完整解码 rc=0（[camera-bringup.md:365-379](D:/GitHub/Y700/docs/camera-bringup.md)，[lessons-learned.md:419-435](D:/GitHub/Y700/docs/lessons-learned.md)）。9R 若用 IRIS 编码，对齐/码率限制也需自己验证。

### 6.5 ISP / firmware / IRQ / security 的真实边界

- Y700 主线：CAMSS 只暴露 CSIPHY/CSID/VFE RDI raw video；`media-ctl` 有 `msm_vfe0..3_rdi*`，没有 PIX 输出实体；`/dev/video14/15` 是 IRIS codec，不是相机 ISP（[camera-isp-dsp-research.md:68-74](D:/GitHub/Y700/docs/camera-isp-dsp-research.md)）。
- 原厂 SM8250 的 IFE/BPS/IPE/JPEG/A5 camera ICP 存在（stock DTS 的 `qcom,cam-icp`、`qcom,ipe0`、`qcom,bps`、`qcom,a5@ac00000`、`cam_isp`、`cam-smmu` 等，固件 `CAMERA_ICP.elf`；vendor HAL `libcdsprpc.so`/`libcvp2.so` 等），但主线没有 IPE/BPS/ICP 驱动/DT/HFI 接口（[camera-isp-dsp-research.md:16-30, 43-74, 127-131](D:/GitHub/Y700/docs/camera-isp-dsp-research.md)）。
- 移植 Spectra camera ICP 的规模：参考 `techpack/camera` 331 个 `.c/.h` 共 159,641 行，单 `cam_icp` 约 13,065 行且依赖 cam_cpas/cam_smmu/cam_req_mgr 等；对主线扫 include 仍缺 13 个头文件、26 处引用、22 个 camera 源文件；不能作为普通 off-tree module（[camera-isp-dsp-research.md:155-176](D:/GitHub/Y700/docs/camera-isp-dsp-research.md)）。
- **security / secure firmware**：Y700 文档只说下游 ICP 需要 HFI/firmware load/共享内存/I/OMMU 与“匹配 HAB/固件的安全加载”，没有做 secure camera 或 TrustZone 直接研究；主线有 `/dev/fastrpc-cdsp` 不等于可以替代 camera ICP。不要凭“FastRPC 存在”就把 vendor CVP/CamX 库搬进来（[camera-isp-dsp-research.md:127-134](D:/GitHub/Y700/docs/camera-isp-dsp-research.md)）。9R 是否使用 secure camera、HAB 验签、secure buffers，需要另行从 9R 原厂源码/固件审计。
- **IRQ**：Y700 的相机文档没有专门记录 CAMSS 硬件中断的错误/修复，也没有 9R 可套用的 IRQ 表；这里**没有证据**，不要编造。唯一相关的是用户态 `poll()`/V4L2 生命周期和 dmesg 审计（§6.3 第 8 条）。如果 9R 出现 camera IRQ timeout，需自己从 CAMSS 驱动与 dmesg 分析。
- Y700 最终的做法是自建用户态软件 ISP（AE/AWB/去马赛克/gamma/饱和度，后摄 BGGR，GPU 可选），不支持 Chrome/PipeWire 摄像头源，只支持自带 GTK4 应用/CLI（[README.md:22-33, 63](D:/GitHub/Y700/README.md)）。9R 不应把“相机可用”定义为“用户态自研 app 能拍 RAW”，也不能在未做用户态 ISP 前就承诺标准相机栈。

---

## 7. 启动、probe ordering、deferred probe 与 CPU/GPU/wakeup 优化

### 7.1 Y700 的启动/配置教训

1. **最小 config，小批量加 `=y`。** 7.3.10 + 48 补丁 + 新 DTS 配旧 config 可启动（simplefb 还在）；大量新 config `=y` 则卡在 simplefb 之前的 16 个 early initcall 附近，且当时未最终定位到唯一元凶。正确做法是用 System.map 比较 initcall 顺序（如 `simplefb_driver_init` 前后的新增项），小批量隔离，不要一次把 Y700 最终 config 复制过来（[status.md:180-233](D:/GitHub/Y700/docs/status.md)）。
2. **先修 deferred probe 的真依赖，而不是盲目调整 probe 顺序。**
   - `PHY_QCOM_QMP_PCIE=m` 未加载 → PCIe 控制器 deferred、`lspci` 无 QCA6390；改 `=y` 后 PCIe Gen2 x1 起来（[status.md:498-525](D:/GitHub/Y700/docs/status.md)）。
   - `REGULATOR_QCOM_USB_VBUS=m` 未加载 → typec connector deferred；改 `=y` 后 Type-C/USB role switch 出现（[status.md:304-308](D:/GitHub/Y700/docs/status.md)）。
   - `CONFIG_INTERCONNECT_QCOM_OSM_L3=y` 缺失 → `qcom-cpufreq-hw` 因 `Failed to find icc paths` deferred；设为 `=y` 后 policy0/4/7 出现（[boot-optimization.md:96, 149-155](D:/GitHub/Y700/docs/boot-optimization.md)）。
   - `CONFIG_QCOM_Q6V5_PAS=y`、`QCOM_FASTRPC=y`、`VIDEO_QCOM_IRIS=y`、`VIDEO_QCOM_CAMSS=y`、`SM_CAMCC_8250=y` 等 9R 若需使用且没有模块，必须 built-in；Y700 的经验是“=m 但 rootfs 没装模块”会静默丢功能（[status.md:463-496](D:/GitHub/Y700/docs/status.md)，[sensors-video.md:25-60](D:/GitHub/Y700/docs/sensors-video.md)）。
   - `/sys/kernel/debug/devices_deferred`、`dmesg | grep -i deferred` 和 `lspci` 是排查入口（[status.md:500-518](D:/GitHub/Y700/docs/status.md)）。
3. **去掉不必要的 early probing 节点。** Y700 在 bring-up 阶段关闭未使用 adsp/cdsp/slpi/venus/camss/camcc/cci/pcie/crypto，并去掉 `clk_ignore_unused regulator_ignore_unused pd_ignore_unused`，让内核正常做 unused cleanup，减少 deferred probe 和 late initcall；显示/音频等启用后要逐步复查（[boot-optimization.md:145-155](D:/GitHub/Y700/docs/boot-optimization.md)）。
4. **`sync_state() pending` 是 KERN_INFO，不是错误。** Y700 有两条 GMU `sync_state() pending due to 3d6a000.gmu` 的 INFO，GPU/GMU 正常工作；不要为了“清 dmesg”隐藏它（[boot-optimization.md:106-115](D:/GitHub/Y700/docs/boot-optimization.md)）。9R 的 `clk_ignore_unused`/genpd 提示也要逐条分类，不要宣称 0 warning（9R 当前仍有 DSI clk reparent WARN）。
5. **固件必须同时进入 initramfs 和 rootfs。** built-in 驱动在 switch_root 前 probe 时需要 initramfs 固件；resume 重新 request_firmware 时需 rootfs 副本（§4.2）。9R 的 initramfs 固件源目录是 `artifacts/initramfs-firmware`；rootfs 的 `.zst` 要解压 plain（[AGENTS.md](D:/GitHub/OnePlus9R/AGENTS.md)）。Y700 的 `EXTRA_FIRMWARE` 支持是 build-initramfs 的通用方法，9R 已有。
6. **initramfs 不要等待 USB/ttyGS0/网卡。** Y700 旧 initramfs 的前台 ttyGS0、RNDIS/ACM 等待会在无 USB host 时卡住，开机黑屏延迟；最终改为静态 init、只挂根文件系统并 switch_root，没有 UDC/网卡等待（[boot-optimization.md:57-63, 117-143](D:/GitHub/Y700/docs/boot-optimization.md)，[status.md:331-335](D:/GitHub/Y700/docs/status.md)）。9R 当前 initramfs 已是精简方案，保持。
7. **用户态启动慢常见根因是 `wait-online`，不是内核。** Y700 无 PC USB 时曾 2 min 36 s userspace；mask `systemd-networkd-wait-online`/`NetworkManager-wait-online`，去掉 systemd-user-sessions 对 network/remote-fs 的排序，禁用 open-iscsi 等，才降到 3.144 s userspace、4.486 s total（[boot-optimization.md:36-67](D:/GitHub/Y700/docs/boot-optimization.md)）。9R 的 NetworkManager/networkd 方案已不同，参考“先看 `systemd-analyze critical-chain`，re-measure”的方法；不要直接 mask 掉 9R 必需的 wait-online。
8. **logo 与 dmesg 清理**：`# CONFIG_LOGO is not set` 去掉内核企鹅（[boot-optimization.md:69-75](D:/GitHub/Y700/docs/boot-optimization.md)）；Y700 最终仍保留 11 条已知 err/warn，不能宣称 dmesg 全清（[status.md:1669-1683](D:/GitHub/Y700/docs/status.md)）。9R 当前 dmesg 127 warn，也应按同样标准诚实分类。
9. **编译选项**：`CONFIG_LTO_CLANG_THIN=y` + `INIT_STACK_NONE=y` 后跑分变化在噪声内（-0.3%/-1.0%）；SQUASHFS 加 XZ/LZ4/ZSTD 等（未用 snap 但保留无害）；`LOCALVERSION` 配置和 make 命令行要一致，否则 setlocalversion 可能附加 `+`（[lessons-learned.md:202-218](D:/GitHub/Y700/docs/lessons-learned.md)）。9R 的 `LOCALVERSION="-lemonades-bringup"` 已固定；不要为了“性能”改 LTO。
10. **构建/验证流程**：只写 `boot_a`，写前核对大小/SHA，写后回读；验证 `uname`/uptime，不要相信 <1 s 的旧 SSH 会话；clean rebuild 与 build 号自增要区分（[lessons-learned.md:26-44, 292-305](D:/GitHub/Y700/docs/lessons-learned.md)）。9R 目前只写 boot 的流程已遵守；仍可沿用“每次变更保留回滚镜像”的做法。

### 7.2 GPU / CPU / wakeup 的可复用点

- **GPU 固件**：Y700 从旧 `a650_sqe.fw` 版本报 `a6xx_ucode_check_version`（too old）改到 linux-firmware 新版 GMU/SQE；`a650_zap.mbn` 必需；rootfs + initramfs 都要。9R v39 已使用自己板签名的 ZAP 与 GMU/SQE，不要拿 Y700 或 generic ZAP 替换（[status.md:314-319](D:/GitHub/Y700/docs/status.md)，[README.md:53-58](D:/GitHub/Y700/README.md)）。
- **CPU DVFS**：Y700 的 `QCOM_OSM_L3=y` 和 SM8250-AC prime OPP（3.1872 GHz，`opp-peak-kBps=<8368000 51609600>`）让 `qcom-cpufreq-hw` 的三个 cluster 都稳定；不可为了跑分关闭 90/95/110°C thermal trips，uclamp/EAS/schedutil 保留（[lessons-learned.md:191-204](D:/GitHub/Y700/docs/lessons-learned.md)）。9R v40-v41 已做同类改动并有自己的 OPP 数据；保留 9R 的数据。
- **rendering**：Y700 最终 GNOME/Wayland + Vulkan Turnip；9R 已在 Phoc 采用 `WLR_RENDERER=vulkan`，GLES2 + `NO_MODIFIERS/NO_HARDWARE_CURSORS` 只是历史回退，不是最终方案（[README.md:57-64](D:/GitHub/Y700/README.md)，9R status）。不要因为 Y700 用 GNOME 就把 9R 的 Phosh 改为 GNOME 以“避坑”；这是用户态栈差异。
- **wakeup**：PON/RTC 内建后 `/sys/class/wakeup` 的 pwrkey/RTC，短按物理电源键可从 DPMS blank 返回但不进入 suspend；9R 已有 Phosh 的电源键/屏幕唤醒设置（[power-suspend-chinese.md:34-90](D:/GitHub/Y700/docs/power-suspend-chinese.md)，[9R docs/status.md:70-78](D:/GitHub/OnePlus9R/docs/status.md)）。s2idle 的 wake 用 RTC/pwrkey，不要先把“非 suspend 的亮屏”当 suspend 验证。

---

## 8. 9R 的推荐落地顺序（按风险/收益）

1. **冻结基线**：记录当前 v41 的 boot/DTB SHA、`uname`、dmesg warn、DT/配置；确认 9R 605 审计 P0/P1 不改动硬件参数。
2. **s2idle 准备**：`RTC_DRV_PM8XXX=y`、根文件系统/initramfs 固件双份核对、PON/PWRKEY、s2idle 只读检查，然后手动 suspend/resume 测试。失败时只回退测试改动，不写 PMIC/regulator。
3. **A2DP/UHID 用户态验证**：与本地 codec 无关，风险低，可先做；测试 BLE HID 时补 UHID/UINPUT built-in（如确需）。
4. **DP 审计与最小 bring-up**：读 9R 官方 sde_dp/fsa4480/qmpphy/usbplug CC GPIO 证据；按 built-in 依赖、ports/altmode/aux-bridge 接线；保持 mdss_dp disabled 的 DSI 基线；逐级 1080p→4K60；不要套用 NB7。DP audio 单独验证。
5. **音频硬件审计后再启用**：先确认 9R codec/amp（20828 初步为 tfa98xx，不是 CS35L45），再选择 q6dsp 通用补丁；建立 9R 自己的 UCM、jack/路由验证；不要在未核对增益/firmware 前拉高 speaker。
6. **相机**：先做只读 ID/DTBO 拓扑/电源表审计与原厂 module 解析；选 9R 的主摄做单 sensor；按 §6.3 做 media pipeline、RAW10 验证、曝光/增益；之后再谈 AF、libcamera、GPU、视频。不要以 Y700 的 S5K4H7/OV13B10 驱动为起点直接改。
7. **速度收尾**：仅做可量化、无硬件参数影响的启动/服务/固件/probe 清理；保留测量前后数字。不要复制 Y700 的整个 config 或 ThinLTO。

---

## 9. Y700 文档没有覆盖 / 9R 不可默认的空白点

- **DP VCONN**：Y700 文档无实现/实测；9R 以自身 TCPM/PMIC 文档与只读状态为准。
- **DP HPD 的板级实现细节**：只有 altmode/DRM_AUX_HPD_BRIDGE 路径记录；没有 9R 的 `qcom,dp-aux-switch`/extcon 等效替代说明。
- **DP audio**：无。Y700 文档中的“音频 ✅”只指本地 speaker/mic/耳机，未验证 DP audio。
- **WSA**：Y700 不以 WSA 为验证路径；无 9R 的 WSA/TFA98xx 结论。
- **相机硬件 IRQ / secure camera / secure buffer**：Y700 文档没有记录；只有下游 ICP 的 HAB/secure firmware 提醒和 FastRPC 不可替代的结论。
- **deep suspend / S4 hibernate**：Y700 只实测 s2idle；S4 无 swap、未配置。
- **9R 的 Phosh/Phoc 与 Y700 GNOME 的差异**：GNOME-specific 设置（GSettings、gdm monitors、`gnome-session`）不能按原样套到 Phosh；9R 的健康基线以自己的 `docs/status.md` 为准。
- **4K60 的 9R 结果**：Y700 的 4-lane HBR3 成功不能证明 9R 的板级 NB7/DP 链路或 605 显示器场景能同样跑 4K60；9R 必须实测自己支持的 lane/速率/转接器。

---

## 10. 精确索引（便于继续读原文）

- Y700 DP/4K60：`docs/status.md:498-616`、`docs/lessons-learned.md:46-69`、`docs/status.md:648-680`；DTS `kernel/dts/sm8250-lenovo-tb9707f.dtsi:1038-1130, 2333-2356`；补丁 0020-0026、0046-0048（`patches/README.md:116-145`）。
- Y700 MDSS component / 延迟 probe：`docs/status.md:209-259`、`304-308`、`498-525`、`498-518`；`docs/boot-optimization.md:93-98`。
- Y700 audio/UCM/CS35L45：`docs/status.md:527-590`、`671-680`；`docs/lessons-learned.md:101-120`；`kernel/dts/sm8250-lenovo-tb9707f.dtsi:1670-1955`；`rootfs/tb9707f-jack:3-20, 43-54, 83-140`；patch 0050。
- Y700 suspend：`docs/power-suspend-chinese.md:5-14, 34-117, 163-202`；`docs/status.md:425-440`；`docs/boot-optimization.md:93-104`。
- Y700 A2DP：`docs/sensors-video.md:314-330`；`docs/status.md:1139-1148`；`docs/lessons-learned.md:89-99`。
- Y700 camera：`docs/camera-bringup.md`（尤其 8-71、106-128、162-225、390-435、455-524）；`docs/camera-isp-dsp-research.md:5-12, 16-74, 127-176`；`docs/lessons-learned.md:317-450`；`docs/status.md:1354-1650`；`README.md:22-33, 63`。
- Y700 boot/CPU/GPU：`docs/boot-optimization.md:12-188`；`docs/status.md:354-412`；`docs/lessons-learned.md:191-218`；构建与复现命令在 `docs/boot-optimization.md:190-243`。
- Y700 charging（只用于反例/方法）：`docs/charging.md:110-125, 240-275`；`docs/safety.md:37-61, 102-112`；`patches/README.md:82-94`。
- 9R 当前：`docs/status.md:5-12, 70-78, 91-103, 202-216`；`docs/param-audit-605.md` P1/P2；`patches/README.md:30-118`。
- 9R 官方 20828 初步对照：`display/kona-sde-display.dtsi:172-185`、`kona-audio.dtsi:36-57, 176-211`、`kona-pmic-overlay.dtsi:200-205`、`kona-usb.dtsi:88, 163`、`camera/kona-oem-camera-lemonades_t0.dtsi:230-560`（以上均在 `op9r-ref-official-devicetree-u14/vendor/qcom/proprietary/devicetree-4.19/20828/` 下）。


---

# Y700 内核补丁/配置审计 → OnePlus 9R 移植优先级（只读调研草稿）

快照时间：2026-12-24 03:50 CST（Asia/Shanghai）。本审计只读：没有改任何树、没有 SSH、没有动设备。
审计期间 lead 正在 `/home/river/op9r/linux` 追加提交（见 §0），所以文中 9R 结论以快照 HEAD 为准，
再由 lead 复核一次。

- **Y700 树**：`/home/river/y700/linux`，分支 `y700-7.3.10`，HEAD `0bfcc8236`（2026-12-23）。
  上游基线 `v7.3.10` = `ea5adf2e9e93`，之后 **60 个提交**（README 口径：Shio 48 个文件中应用 46 个 + 14 个自有提交；
  `0019`、`0027` 未应用）。仓库 `patches/` 有 62 个 `.patch`（0001–0062）+ README + userspace。
- **9R 树**：`/home/river/op9r/linux`，`op9r-7.3.10`；快照 HEAD **`acf4d7083`**（= v41 的 `3a346ecf6` 之后又追加
  `8ef553fbd`、`acf4d7083`；`8ef553fbd` 的 clk.c hunk 与 Y700 `b8f9d98c2` 的 clk.c hunk 同义，见 §1）。
- **Y700 配置**：canonical `D:/GitHub/Y700/kernel/config/y700-abl-lean.config`（11919 行，sha256 `16012c83…`）；
  实际解析 `build-next/.config`（11924 行，sha256 `6a9302ab…`，本文快照 `artifacts/research-y700-audit/y700-resolved-build-next.config`）。
- **9R 配置**：canonical 片段 `kernel/configs/lemonades-bringup.config`（147 行，不是完整 .config）；
  v41 解析结果 `artifacts/build-bringup/lemonades-bringup.resolved.config`（12089 行，sha256 `a2838351…`）。
  构建方式 `scripts/wsl/build-kernel-bringup.sh`：`make defconfig` → `merge_config.sh` → `olddefconfig`，GCC 构建。

> 关键背景：9R v41 **没有安装/打包 7.3.10 内核模块**，所有存活功能必须 `=y` 内建。因此
> 解析配置里大量 `=m` 在 9R 上等于“没有”。Y700 config 把其用到的音频、摄像头、IRIS、SWR 等都改成 `=y`；
> 9R 的 v41 仍是 arm64 defconfig 风格（很多 `=m`）。这是下面所有“配置缺失”判断的前提。

---

## 0. 一页结论

1. **Y700 的 60 个提交里，9R 当前真正等价拥有的只有 3 处**：
   - typec 两个修复 `a65bd019a`/`87a48caa3` → 9R `3a6b6fe91`/`03481605e`（两文件当前内容逐字节相同）；
   - `msm_gpu.c` 可选 regulator 修复（`b8f9d98c2` 里的一小块）→ 9R `5b00df775` 已等价（只差注释）；
   - `clk.c` 的 orphan-reparent 修复（`b8f9d98c2` 里的一块）→ 9R `8ef553fbd`（2026-12-24 03:45）刚带入，**与 Y700 代码同义、仅注释措辞不同**。
   其余 57 个提交 9R 没有完整等价物；它们多数是 Y700 专属硬件/板级参数，不能也不需要搬。
2. **最值得下一批搬的是“纯通用音频修复”**（10 个左右，全部能直接 apply 到 9R 树）：q6afe u32 rate、q6adm endpoint_id_2、q6routing S24_3LE、ignore_pmdown_time、wcd-clsh-v2、wcd938x RDAC、soundwire PCM width、q6asm V3/24-32bit、q6dsp drvdata、q6afe LPASS vote/NULL。9R 用 **WCD938X + WSA881X**（原厂 605 DTB 证据），**没有 CS35L45**，所以 `aaef679bf`（CS35L45）和 `26a488443`/`74eece842` 的 MI2S、CS35L45 部分不要搬。
3. **显示：不要照搬 Y700 的 DSI/C-PHY/lp11 提交。** 9R 是单 DSI、4-lane D-PHY、AMB655X video-burst 面板；Y700 是双 DSI、3-lane C-PHY、NT36523 lp11-init 面板。`cd0333a59`、`be36b5309`、`01b7ef478`、`8c53c2c50` 等只对 Y700 的聚合场景必要；9R 当前显示正常，盲搬有破坏风险。
   Y700 `b8f9d98c2` 的 `clk.c` 修复正对 9R 剩余的 DSI PLL WARN → **已由 `8ef553fbd` 完成**，只差一次真机 boot 确认。
4. **摄像头/视频是“配置问题 + 通用驱动修复”两条线**：9R v41 的 `VIDEO_QCOM_CAMSS`、`SM_CAMCC_8250`、`I2C_QCOM_CCI`、`V4L2_FWNODE/ASYNC`、`VIDEOBUF2_DMA_SG`、`DMABUF_HEAPS_SYSTEM`、`VIDEO_QCOM_IRIS`、`QCOM_FASTRPC`、`QCOM_Q6V5_PAS` 等全是 `=m`（系统无模块）→ 必须成组 `=y`；并且 `DMABUF_HEAPS_SYSTEM=y` + `CMA=n` 是 Y700 实测后 libcamera 成功的关键。Y700 的 sensor/VCM 驱动寄存器表是 Y700 专属，**绝不能复制**；它们只可当 libcamera 控制面（HBLANK/VBLANK/get_selection）和 DTS 接法模板。
5. **USB**：9R 不需要搬任何 `nb7vpq904m` 提交（原厂 605 DTB 没有该 redriver）；`33945948b`（dwc3 USB_ROLE_NONE）只在有 typec mux 时有意义，9R 没有 mux。typec 的两个协议修复已经在了。
6. **PM / 调速 / 启动**：`CONFIG_RTC_DRV_PM8XXX=m→y` 是挂起唤醒所需（9R 现在只有 pwrkey 内建）；`CONFIG_UCLAMP_TASK/TASK_GROUP=y` 是 Y700 实测过、低风险的调度补全；`BT_LE/BT_RFCOMM/BT_BNEP/BT_HIDP=y`、`HIDRAW/UHID/UINPUT=y` 是外设可用性补全。**不要**跟 Y700 的 52-bit VA + SHMBRIDGE 或它的 `QCOM_WDT=m`；不要为了 LTO 换编译器（Y700 自己测得 ThinLTO 在 Geekbench 噪声内无收益）。
7. **Y700 文档里真正的速度结论**：瓶颈在 userspace（wait-online、GDM 等）和未用节点/固件，不在 logo 或调度器；`OSM_L3=y`（9R 已做）、`LOGO=n`（9R 已做）、关掉未用的 remoteproc/camera/pcie 节点、去掉 `clk_ignore_unused/pd_ignore_unused`（9R 仍保留，需先审计 consumer）。不要为跑分关温控。

---

## 1. 9R 当前状态与“已包含”核对（本轮读到的证据）

| Y700 提交 | 9R 对应 | 证据 |
|---|---|---|
| `a65bd019a`（typec set_cc） | `3a6b6fe91` | `diff -q`：`drivers/usb/typec/tcpm/qcom/qcom_pmic_typec_port.c` 两树相同 |
| `87a48caa3`（typec pdphy） | `03481605e` | `diff -q`：`...qcom_pmic_typec_pdphy.c` 两树相同 |
| `b8f9d98c2` 的 `msm_gpu.c` 块 | `5b00df775` 已带 | `devm_regulator_get_optional(&pdev->dev, "vdd"/"vddcx")` 两边一致，仅注释不同 |
| `b8f9d98c2` 的 `clk.c` 块 | `8ef553fbd`（03:45）已带 | `clk_core_reparent_orphans_nolock()`：`saved_flags`/`!prepare_count`/恢复 flags 一致，仅注释不同 |

反例（`git apply --check`，只读，测试对象为快照前的 OP9R 树；这些文件后来没被改）：
`b8f9d98c2`、`1a571dca6`、`02f5886f7`、`af2583765`、`2a179db99`、`592e85b2e`、`da6fa913f`、`0934a0ed2`、
`ea094649a`、`03ca85ed0`、`7eb9629e6`、`ecf2f366c` 因 Y700 dtsi/驱动不存在而 CONFLICT 是**预期**；
其余“硬件不存在但不报错”的 patch 也不要因为 APPLIES 就误以为适用。
逐提交 applicability 清单：`artifacts/research-y700-audit/applycheck-y700-to-op9r.txt`。

> 说明：`git patch-id` 跨两树匹配数为 0（cherry-pick 改过上下文/注释，不能拿 patch-id 当“未移植”证据）；
> 上面用的是**当前文件内容对比**，不是 patch-id。

---

## 2. 60 个提交逐项审计（v7.3.10..0bfcc8236，git 顺序，编号=git 顺序）

列含义：**判定** = `已含` / `建议移植` / `不建议` / `不适用(Y700专属)` / `仅模板`。
完整 diffstat 在 `artifacts/research-y700-audit/y700-commit-stats.txt`，完整 message 在 `y700-commit-messages.txt`，
逐提交 `git apply --check` 在 `applycheck-y700-to-op9r.txt`（那里按哈希列出，未按编号）。

| # | 提交 | 文件 / 做了什么 | 9R 判定 |
|---|---|---|---|
| 1 | `7987f758d` arm64: dts: sm8250 drop unit addresses memory/soc | `arch/arm64/boot/dts/qcom/sm8250.dtsi`：`memory@80000000`→`memory`、去掉 `/soc` unit address，让 Y700 ABL 能就地重写 `/memory` | **不适用**：Y700 ABL 特有；9R 正常启动、不依赖 ABL 重写。不要改公共 sm8250.dtsi |
| 2 | `9962f46a4` pm8150l: add a label | `pm8150l.dtsi` 1 行 label | **不适用/可忽略**：为 Y700 引用 PM8150L LAB/IBB |
| 3 | `97d6c0686` build the Lenovo Y700 device tree | `arch/arm64/boot/dts/qcom/Makefile` +1 | **不适用** |
| 4 | `4d87ee899` use a device tree linked into the image | `arch/arm64/kernel/{Makefile,setup.c,vmlinux.lds.S,y700_dtb.S}`：内嵌 DTB 替换 ABL DTB、从 vendor DT 读 initrd | **不适用**：Y700 ABL 拒绝主线 DT 的 workaround，已被 `b8f9d98c2` 删除。绝不搬 |
| 5 | `8c53c2c50` dsi phy 7nm: C-PHY lane config + start PLL | `drivers/gpu/drm/msm/dsi/phy/dsi_phy_7nm.c`：C-PHY 时 `LANE_CFG1=0x04`，并**无条件**写 `PLL_SYSTEM_MUXES=0xc0`+delay | **不适用**：9R 是单 DSI 4-lane D-PHY；0xc0 是 bonded dual-link 设定，不能盲搬 |
| 6 | `d303134fa` dispcc-sm8250: don't park MDP clk src at init | `drivers/clk/qcom/dispcc-sm8250.c`：`disp_cc_mdss_mdp_clk_src` 换 `clk_rcg2_shared_no_init_park_ops` | **不建议现在搬**：9R 显示正常；`8ef553fbd` 已改为 dispcc probe 早期复位面板（K40S 路线）；除非将来实测 MDP 时钟被 init park |
| 7 | `01b7ef478` dsi: don't gate command DMA on TE | `dsi_host.c`：去掉 `DSI_TRIG_CTRL_TE` 与 `BLOCK_DMA_WITHIN_FRAME`，只留 SW trigger | **不建议单独搬**：只在“video mode 未开就发 DCS”时 -110；9R 是 video-burst 面板，host 在 prepare 前已开，无此症状；与 #9 配套才有意义 |
| 8 | `f0b863ab9` dsi: trigger read commands on issuing link | `dsi.h`/`dsi_host.c`/`dsi_manager.c`：bonded 时读命令只在发起 link 触发、避免重复 commit | **不适用**：仅 bonded dual-DSI |
| 9 | `cd0333a59` dsi: start video mode after panel init | `dsi_manager.c`：host enable 从 pre_enable 移到 atomic_enable，给 lp11-init panel 留 LP-11 | **不适用**：9R AMB655X 是 video-burst、无 lp11-init；现有顺序是它能工作的原因 |
| 10 | `be36b5309` dsi: keep video engine down across reset | `dsi_host.c`：`dsi_sw_reset(..., stop_video)`；power_on/disable 清 `VID_VIDEO_EN`，error worker 保留 | **不建议**：通用但只针对 bootloader 遗留显示状态；9R 显示正常且 `8ef553fbd` 已改早期复位路线；无 FIFO underflow/命令超时证据不搬 |
| 11 | `747ad040d` panel-novatek-nt36523: reset sequence | `panel-novatek-nt36523.c`：5 脉冲 | **不适用**：9R 不用 NT36523 |
| 12 | `5aae1ed03` nt36523: extra supplies (vdd/lab/ibb) | 同上：3 个 optional rails | **不适用** |
| 13 | `04c176c77` nt36523: add Y700 panel | 同上 +525 行 | **不适用** |
| 14 | `1a571dca6` drm/msm: restore MDSS core reset on Y700 | `drivers/gpu/drm/msm/msm_mdss.c`：恢复 `reset_control_assert(reset)`；另带 `y700_dtb.S` 路径修正 | **不适用**：Y700 单变量对比的板级结论，与上游“保留 bootloader 显示状态”假设相反；9R 显示正常别搬 |
| 15 | `625d892b0` tty: Y700 early console | 新 `drivers/tty/serial/y700-earlycon.c` + font；写死 0x9c000000 1600x2560 splash | **不适用**：Y700 专用物理地址/分辨率 |
| 16 | `02f5886f7` power: PM8150B charger driver (SMB5) | `pm8150b.dtsi`、新 `qcom_pm8150b_charger.c`（+1041）、Kconfig/Makefile；默认 `init_hw=0`/`set_float_voltage=0` 只读 | **不适用**：9R charger 是 MP2650，PM8150B 仅 Type-C/PD PHY；不要启用 SMB5 charger |
| 17 | `af2583765` input: NT36523 SPI touch | 新 `drivers/input/touchscreen/nt36523/*`（+3600 行）、Kconfig/Makefile | **不适用**：9R 是 Synaptics S3908（已有驱动） |
| 18 | `67f6620ab` input: Awinic AW8697 haptic | 新 `drivers/input/misc/aw8697.c`（+1859）、Kconfig | **不适用（未证实 9R 用）**：先查 9R 原厂 DTS/硬件 |
| 19 | `a782d4e2a` nb7vpq904m: NULL on remove | `drivers/usb/typec/mux/nb7vpq904m.c` 加 `i2c_set_clientdata` | **不适用**：9R 原厂 DTS 无 nb7；且 v7.3.10 本来就有该调用，此 patch 是重复添加 |
| 20 | `195b80350` nb7: stop touching chip during removal | 同文件：`removing` 标志 | **不适用** |
| 21 | `c3c6a781b` nb7: probe without vcc supply | 同文件：optional vcc | **不适用** |
| 22 | `d38537c02` dt-bindings nb7 equalisation | `Documentation/.../onnn,nb7vpq904m.yaml` | **不适用** |
| 23 | `6891f0126` nb7: board eq settings | nb7vpq904m.c：`onnn,eq` 等 4 组 + parse | **不适用** |
| 24 | `33945948b` dwc3: disable for USB_ROLE_NONE | `drivers/usb/dwc3/{core.c,drd.c}`：ROLE_NONE→mode 0 并让 dwc3 disable | **不建议**：只在 typec mux 会把 NONE 转发给 dwc3 时需要；9R 无 mux；外部 RFC |
| 25 | `96b492a2f` nb7: register a typec mux | nb7vpq904m.c：注册 typec mux 转发 mode 变化 | **不适用** |
| 26 | `4e895c4f6` dpu: start only master INTF timing engine for dual-DSI | `dpu_encoder_phys_vid.c`：只在 master 调 `enable_timing` | **不适用**：仅 bonded dual-DSI；9R 单 DSI |
| 27 | `89ea1565d` q6afe: widen cdc_dma_cfg.sample_rate to u32 | `sound/soc/qcom/qdsp6/q6afe.h` u16→u32；96k/192k 不再截断成 30464 | **建议移植**（通用音频） |
| 28 | `82455eaa4` q6adm: endpoint_id_2 = 0xFFFF ignore | `q6adm.c`：高采样率 COPP open 被 ADSP 拒 | **建议移植**（通用音频） |
| 29 | `d379f29d4` nt36523: defer HW init to panel_enabled | `drivers/input/touchscreen/nt36523/*`：panel follower | **不适用**：9R 无此触控 |
| 30 | `06e60beb4` q6routing: S24_3LE in routing_hw_params | `q6routing.c` +1 case：bits_per_sample=24 | **建议移植**（通用音频） |
| 31 | `f41dd420c` common: ignore_pmdown_time on DPCM frontends | `sound/soc/qcom/common.c`：前端 close 前同步下电，避免 pop | **建议移植**（通用音频） |
| 32 | `09cda0df8` wcd-clsh-v2: bitmask + v3 guard | `wcd-clsh-v2.c`：stereo 下 Class-H force_iq 卡死/不对称关机 | **建议移植**（9R 用 WCD938X） |
| 33 | `f22526f2d` wcd938x: HPHL POST_PMD register L vs R | `wcd938x.c` 1 行：HD2 写错通道 | **建议移植**（9R 用 WCD938X） |
| 34 | `7b4b687d3` iris: defer CAPTURE buffers until streaming | `drivers/media/platform/qcom/iris/iris_vdec.c` 1 条件：CAPTURE 重启/seek 时提前 FILL_BUFFER | **建议移植**（通用 IRIS/Gen1） |
| 35 | `83e63279a` dsi phy 7nm: slave PHY clock dividers | `dsi_phy_7nm.c`：bonded slave 的 CMN_CLK_CFG0/1 mirror master | **不适用**：仅 bonded dual-DSI |
| 36 | `9560488cb` dsi: C-PHY mode before enabling controller | `dsi_host.c`：`REG_DSI_CPHY_MODE_CTRL` 提前到 `REG_DSI_CTRL` 之前 | **不适用**：仅 C-PHY |
| 37 | `e50ff6a54` dsi: toggle 7nm PHY resync FIFO before panel init | `dsi.h/dsi_manager.c/dsi_phy*.c`：`toggle_resync_fifo()`，C-PHY 保持 `CLK_EN_SEL` | **不适用**：bonded C-PHY；在 9R 树上 patch 上下文还冲突 |
| 38 | `706706e9b` soundwire qcom: PCM width on RX, 1-bit PDM on TX | `drivers/soundwire/qcom.c`、Kconfig（select `SOUNDWIRE_GENERIC_ALLOCATION`）、`wcd938x-sdw.c`：24-bit RX、8–192k | **建议移植**（通用音频，9R WCD938X SWR 同受益） |
| 39 | `9d5c28380` q6asm: V3 PCM format block、24/32-bit container | `q6asm-dai.c/q6asm.c/q6asm.h`：S24_3LE、S32_LE、word_size、PCM_V3 | **建议移植**（通用音频） |
| 40 | `26a488443` SM8250 MI2S 32-bit slots、IBIT vote、jack DAIs、CS35L45 slot width | `cs35l45.c`、`common.c`、`q6afe-dai.c`、`sm8250.c` 混合 4 文件 | **只取 `sound/soc/qcom/common.c` 的 `RX_CODEC_DMA_RX_0..7` jack case**；MI2S/IBIT 仅 9R 用 MI2S 才需要；cs35l45 不适用 |
| 41 | `1355b968f` q6dsp: set drvdata before clocks | `q6dsp-lpass-clocks.c`：ADSP SSR clk reparent 触发 Oops | **建议移植**（通用音频） |
| 42 | `97e4678ba` q6afe: LPASS vote/devote rsp、NULL drvdata、adsp ready | `q6afe.c`：vote 响应、3s timeout、SSR unload NULL | **建议移植**（通用音频） |
| 43 | `74eece842` q6afe-dai: vote LPASS MACRO/DCODEC while MI2S IBIT active | `q6afe-dai.c`：44.1k 系 MI2S 的 lpass_audio_cc_pll 需要 MACRO+DCODEC vote | **仅 9R 用 MI2S 时需要**；9R 走 WCD938X/WSA881X CDC-DMA，跳过 |
| 44 | `d493fd575` nb7: disable chip during system suspend | nb7vpq904m.c：suspend 清 CHIP_EN、resume set | **不适用** |
| 45 | `a65bd019a` typec: write TYPEC_MODE_CFG, hold CCOUT | `qcom_pmic_typec_port.c` | **已含**（9R `3a6b6fe91`；文件相同） |
| 46 | `87a48caa3` typec: Hard Reset frame、SIG_TX、RX restart | `qcom_pmic_typec_pdphy.c` | **已含**（9R `03481605e`；文件相同） |
| 47 | `b8f9d98c2` arm64: y700 boot from ABL DTB + cleanup warnings (0049) | 15 文件 +2465/-102：删内嵌 DTB、搬 dtsi 进树；clk.c/psci.c/msm_gpu.c/ufs/bq27xxx/ktz8866/nt36523 清理 | **混合**：ABL/DTS 不搬；`clk.c` 已在 `8ef553fbd`；`msm_gpu` 已等价；**建议取 `ufs-qcom.c`、`ufshcd-pltfrm.c`、`psci.c`、`bq27xxx_battery.c` 的 log 清理**（见 2.5） |
| 48 | `aaef679bf` cs35l45: boot remap、SYNC、hibernate (0050) | `sound/soc/codecs/cs35l45*.c/h`：flush boot_work、core soft reset + CCM PM_REMAP、SYNC switch、`cirrus,firmware-uid`、`cirrus,allow-hibernate` | **不适用**：9R 原厂 605 DTS 是 WCD938X + WSA881X，**无 CS35L45**。不要因为能 apply 就搬 |
| 49 | `2a179db99` y700: enable WiFi/BT/audio/DP DTS (0051) | Y700 dtsi：adsp/pcie0、altmodes displayport、`&mdss_dp okay`、`&mdss_dp_out` 4-lane + `link-frequencies` 1.62/2.7/5.4/8.1GHz、vamacro etc | **仅模板**：所有数值为 Y700 板级，不能复制；可抄结构用于 9R DP。9R WiFi/BT 已通 |
| 50 | `15c11e576` bq27xxx: expose gauge charge voltage (0052) | `bq27xxx_battery.c/.h`、`include/linux/power_supply.h`：`BQ27XXX_REG_CHGVOLT`(0x30)、cache.charge_voltage、新 `POWER_SUPPLY_PROP_GAUGE_VOLTAGE` | **可选/暂不**：是 Y700 EXFG 步进的输入；9R MP2650 policy 不用；要扩 power_supply 枚举（自定义 ABI） |
| 51 | `592e85b2e` pm8150b: Y700 charger stock policy (0053) | `qcom_pm8150b_charger.c` +567/-27：JEITA FCC/FV、step charging、ITERM、auto-recharge、EXFG、HC ICL、BC1.2、PD 切换 0x02/0x04 | **绝不复制**：Y700 电池/充电 IC 的写寄存器值（FV 4.48V、FCC 5.8A、ITERM 等），9R 芯片/参数不同，违反项目红线 |
| 52 | `da6fa913f` y700: stock PD sink PDOs (0054) | `sink-pdos` 5V/3A + 9V/3A + 12V/2.25A | **不适用/不能复制**：Y700 stock 值；9R 自己的 PDO 已按 605 审过 |
| 53 | `7a4a8885f` iris: SM8250 HFI Gen1 decode EOS + VA-API (0055) | `iris_ctrls.c`、`iris_hfi_gen1*.c/h`、`iris_platform_common.h`、`iris_vidc.c`：NULL EOS addr、drain marker、dup last packet、DISPLAY_DELAY、output order、64 capture pool、P010/TP10（HEVC Main10/VP9 profile2） | **建议移植**（通用；`of_device_is_compatible("qcom,sm8250-venus")` 限定，9R 同 SoC） |
| 54 | `0934a0ed2` y700: enable SLPI、CDSP、Venus (0056) | Y700 dtsi：三节点 `status=okay` + firmware-name `qcom/sm8250/{slpi,cdsp,venus}.mbn` | **仅模板**：9R 用同样三节点 + 自己的固件；对应配置 `QCOM_Q6V5_PAS=y`、`QCOM_RPROC_COMMON=y`、`QCOM_FASTRPC=y` |
| 55 | `a3a909f7d` media: Y700 S5K4H7/OV13B10 sensor driver (0057) | 新 `drivers/media/i2c/y700-camera.c`+regs.h（1123 行）、Kconfig | **不能复制**：Y700 vendor sensor 寄存器表；只作 V4L2 结构模板 |
| 56 | `ea094649a` y700: enable front/rear cameras (0058) | Y700 dtsi：camcc/cci0/cci1/csiphy1/3、3 个 fixed regulator、MCLK/reset/GPIO | **仅模板**：9R 有 5 个 `qcom,cam-sensor@*`、自己的 CCI/CSIPHY/GPIO/regulator，数值不可用 |
| 57 | `03ca85ed0` y700-camera: GT9768 VCM power/focus (0059) | `y700-camera.c`：0x0c GT9768、DAC 0x03/04、`V4L2_CID_FOCUS_ABSOLUTE` | **不能复制**：Y700 actuator 专属 |
| 58 | `7eb9629e6` y700: rear VAF supply (0060) | dtsi：`vaf-supply = <&vreg_l7c_2p85>` | **不适用** |
| 59 | `ecf2f366c` y700-camera: HBLANK/VBLANK、selection (0061) | `y700-camera.c`：`V4L2_CID_HBLANK/VBLANK`、pad0 get_selection | **仅模板**：libcamera SimplePipeline 需要这个控制面形状，数值是 Y700 sensor |
| 60 | `0bfcc8236` power_supply sysfs GAUGE_VOLTAGE attr (0062) | `drivers/power/supply/power_supply_sysfs.c` +1 | 与 #50 配套；**暂不需要** |

### 2.5 `b8f9d98c2`（0049）逐文件拆解（Y700 ABL-DTB + 清理告警）

提交 15 文件 +2465/-102：`sm8250-lenovo-tb9707f.dtsi` 2380 行是搬入树，`y700_dtb.S/setup.c/vmlinux.lds.S` 是删除内嵌 DTB。逐文件判定：

- `arch/arm64/kernel/*`、`sm8250-lenovo-tb9707f.dts*`：Y700 专属，不搬。
- `drivers/clk/clk.c` 的 orphan 修复：**已由 9R `8ef553fbd` 带入**（同义，注释不同）；对应 9R 剩余 DSI PLL 时钟 WARN。
- `drivers/gpu/drm/msm/msm_gpu.c`：9R 已有同效 optional regulator（`5b00df775`）。
- `drivers/ufs/host/ufs-qcom.c`：`Disabling inline encryption support` `dev_warn`→`dev_info`：**建议移植**（9R 剩余告警 ②，能干净 apply）。
- `drivers/ufs/host/ufshcd-pltfrm.c`：无 supply 的 optional `vdd-hba` 改 `dev_dbg`：**可移植**（干净 apply，零逻辑变化）。
- `drivers/firmware/psci/psci.c`：`psci_set_osi_mode(false)` 对 DENIED/NOT_SUPPORTED 改 `pr_debug`：**可移植**（干净 apply；9R 目前日志未列，属可选去噪）。
- `drivers/power/supply/bq27xxx_battery.c`：`data memory update not supported` `dev_warn`→`dev_dbg`：**可移植**（干净 apply；9R bq27541 是否命中看芯片）。
- `drivers/input/touchscreen/nt36523/*`、`drivers/video/backlight/ktz8866.c`：Y700 专属，不搬。

> 9R 快照树上对 `b8f9d98c2` 单文件 `git apply --check`：`ufs-qcom.c`、`ufshcd-pltfrm.c`、`psci.c`、`bq27xxx_battery.c` APPLIES；
> `clk.c`/`msm_gpu.c` CONFLICT 是因为 9R 已有同义改动（见 §1）。

### 2.6 `patches/` 中**未进入 git 历史**的两个文件（也必须审计）

| 文件 | 内容 | 判定 |
|---|---|---|
| `patches/0019-power-supply-qcom_smbx-add-SMB5-support.patch` | `power: supply: qcom_smbx` 加 SMB5 支持与硬件 gated 写路径，Y700 因安全未应用、config 也没启用 | **不应用**；9R 更不需要（charger 是 MP2650） |
| `patches/0027-q6afe-vote-response-type-mismatch.patch` | q6afe clk vote 响应类型修复 | **不应用**：Y700 README/git 历史确认 v7.3.10 上游已有等价修复 |

`patches/` 的 62 个文件与 README 计数一致：48 个 Shio（46 应用、0019/0027 未应用）+14 个自有（0049–0062）。
`patches/userspace/` 是用户态 iio-sensor-proxy 补丁，非内核。

## 3. 配置对比（canonical → resolved）

### 3.1 方法/可比性

- Y700 canonical 是**完整** `.config`（11919 行）；9R canonical（147 行）是片段，构建脚本先 `arm64 defconfig` 再 merge。
  因此 scalar `diff` 只能看“片段显式覆盖项”，不能直接当功能差异。
- 我把两边 resolved 配置按 `CONFIG_X=y/m/n` 解析（`artifacts/research-y700-audit/cfgdiff.py`）：
  Y700 4782 项 enabled，9R v41 4840；**Y700-only 74 项、9R-only 132 项**。
- 74 项 Y700-only 里相当一部分是**编译器/架构**：`CC_IS_CLANG`、`LD_IS_LLD`、`LTO*`、`RELR`、`INIT_STACK_NONE`、
  `ARM64_VA_BITS_52/PA_BITS_52/LPA2/LSUI`、`COMPAT_VDSO` 等；不是“缺驱动”。
- **直接 canonical 冲突（片段 vs Y700 canonical）**要点：`VA_BITS_48` vs `VA_BITS_52`、`TZMEM_GENERIC` vs `SHMBRIDGE`、
  `QCOM_WDT=y` vs `=m`、`QCOM_OCMEM=n` vs `=y`、`USB_G_SERIAL=y` vs 未设、`MHI_BUS_PCI_GENERIC=y` vs `=m`、
  `USB_RTL8150/NET_RNDIS_HOST/NET_SR9700`（9R 内建、Y700 未设/模块）、LOCALVERSION/HOSTNAME。**不要跟** Y700 的
  SHMBRIDGE/52-bit/OCMEM/WDT=m：9R 的 48-bit+generic TZ+WDT=y 是上一轮 bring-up 实测定下来的（见 `docs/status.md`）。

### 3.2 9R 需要的“伪已有”（解析为 `=m`，但系统无模块 → 实际不可用）

这些是 Y700 配置里已经是 `=y`、9R 仍是 `=m` 的**关键项**；只列第一层，`olddefconfig` 会带动 parent/select。
`grep` 原始值：见 `artifacts/research-y700-audit/keys-summary.txt`。

| 领域 | CONFIG（9R v41 现状 → 建议） |
|---|---|
| 音频总开关 | `SOUND=m`、`SND=m`、`SND_SOC=m` → 全 `=y`；`SND_SOC_QCOM=m`、`SND_SOC_QCOM_COMMON=m`、`SND_SOC_QCOM_SDW=m`、`SND_SOC_SM8250=m` → `=y` |
| QDSP6 | `SND_SOC_QDSP6=m` 及其 `_ADM/_AFE/_AFE_CLOCKS/_AFE_DAI/_APM/_APM_DAI/_APM_LPASS_DAI/_ASM/_ASM_DAI/_COMMON/_CORE/_PRM/_PRM_LPASS_CLOCKS/_ROUTING` 全 `m→y` |
| codec | `SND_SOC_WCD938X=m`、`_SDW=m`、`SND_SOC_WCD_CLASSH=m`、`WCD_COMMON=m`、`WCD_MBHC=m` → `=y`；**`SND_SOC_WSA881X=m` → `=y`**（9R 的 4 个 WSA881x） |
| SoundWire | `SOUNDWIRE=m`、`SOUNDWIRE_QCOM=m`、`SOUNDWIRE_GENERIC_ALLOCATION`（Y700=y，9R 未设）→ `=y`；`SLIMBUS=m` → `=y`（按需） |
| audio remoteproc/APR | `QCOM_Q6V5_PAS=m`、`QCOM_Q6V5_COMMON=m`、`QCOM_RPROC_COMMON=m`、`QCOM_APR=m`、`QCOM_PDR_HELPERS=m`、`QCOM_PDR_MSG=m` → `=y`；`RPMSG_QCOM_GLINK_SMEM=m` → `=y`；`QCOM_QMI_HELPERS=y` 已是 |
| 视频 IRIS | `MEDIA_SUPPORT=m`、`VIDEO_DEV=m`、`V4L2_MEM2MEM_DEV=m`、`VIDEOBUF2_CORE/V4L2/MEMOPS/DMA_CONTIG=m`、`VIDEO_QCOM_IRIS=m` → `=y`；**`VIDEO_QCOM_VENUS=m` → `n`**（老 Venus 会与 IRIS 抢 `qcom,sm8250-venus`） |
| 相机 | `VIDEO_QCOM_CAMSS=m`、`SM_CAMCC_8250=m`、`I2C_QCOM_CCI=m`、`V4L2_FWNODE=m`、`V4L2_ASYNC=m`、`VIDEOBUF2_DMA_SG=m`、`V4L2_CCI_I2C=m` → `=y` |
| DMA heaps | `DMABUF_HEAPS_SYSTEM=m` → `=y`；**`DMABUF_HEAPS_CMA=m` → `n`**（Y700 camera13 实测 libcamera 52MB 只能用 system heap） |
| FastRPC / GLINK | `QCOM_FASTRPC=m` → `=y`；`RPMSG_QCOM_GLINK_SMEM=m` → `=y`（CDSP/SLPI、传感器、accelerometer 需要） |
| Bluetooth | `BT_LE` 未设→`=y`；`BT_RFCOMM`、`BT_RFCOMM_TTY`、`BT_BNEP` 未设→`=y`；`BT_HIDP=m` → `=y`（无模块时）；A2DP 本身只要 `BT`/`BT_BREDR`/`BT_QCA`/`BT_HCIUART_QCA`（均已 y） |
| 输入 | `HIDRAW`、`UHID`、`INPUT_UINPUT` 未设→`=y`；`INPUT_AW8697=m` 仅 Y700 |
| PM | `RTC_DRV_PM8XXX=m` → `=y`（挂起唤醒/RTC wakealarm；pwrkey 已 y） |
| 调度 | `UCLAMP_TASK`、`UCLAMP_TASK_GROUP` 未设→`=y`（Y700 实测可开 `/proc/sys/kernel/sched_util_clamp_*` + slice uclamp；未做基准） |

### 3.3 不应照搬的 Y700-only / 负面项

| Y700 项 | 9R 现状 | 原因 |
|---|---|---|
| `ARM64_VA_BITS_52`、`PA_BITS_52`、`LPA2`、`LSUI` | 9R 48-bit、`PA_BITS_48` | 9R 上轮 bring-up 明确用 48-bit VA 解决启动；不要用 Y700 的布局 |
| `QCOM_TZMEM_MODE_SHMBRIDGE=y` | 9R `GENERIC=y` | 上轮 9R 的证据：48-bit + generic 才工作 |
| `QCOM_OCMEM=y`、`QCOM_LABIBB=y` | 9R 未设/非 Y700 用 | 非 9R 当前硬件需要；LAB/IBB 是 Y700 面板 bias |
| `QCOM_WDT=m` | 9R `=y` | 9R comment：bootloader 可能留 watchdog，必须内建；不要改 m |
| `USB_G_SERIAL=y`（9R 有，Y700 无） | 9R y | 若已不用 legacy g_serial，可评估去掉（它会占用 UDC；Y700 initramfs 已不用）；先确认 9R initramfs/tool 模式是否还需要 |
| `LTO_CLANG_THIN` + `CC_IS_CLANG` + `INIT_STACK_NONE` | 9R GCC + LTO_NONE + INIT_STACK_ALL_ZERO | Y700 自测 ThinLTO “−0.3%/−1.0%，噪声内无收益”；LTO/INIT_STACK 是安全取舍，不建议为速度换。9R 的 GCC/LTO_NONE 不是“缺功能” |
| `ACPI=y`、`EFI=y`、`EFI_STUB`、`FB_EFI`、`ACPI_CPPC_CPUFREQ=m` 等（9R 有 ~90 项） | Y700 全部 n | DT-only Android 设备用不到；**可作为后续瘦身/启动候选**，但 9R 当前 v41 boot 已工作，改动须真机验证（EFI stub 存在也不影响 Android Image） |
| `SQUASHFS_*` 多格式/多线程、`EXFAT_FS=m`、`FW_LOADER_COMPRESS`、`USB_NET_*WWAN`/`WDM`、`FONTS`、lockup/debug 项 | 9R 未设或单线程 | 与 9R rootfs（ext4，非 squashfs）无关；不要机械抄；WWAN 未 bring-up |
| `VIDEO_QCOM_VENUS=m`（9R 老驱动） | Y700 n | 开 IRIS 时关掉，避免同 compatible 竞争 |
| `SND_SOC_QCOM_OFFLOAD_UTILS=m`、`SND_SOC_QDSP6_USB=m` | 9R m | 9R 不用 USB audio offload；可留可删，不是必需 |

### 3.4 Y700-only 但**不是** 9R 缺口的项（避免误判）

- `BACKLIGHT_KTZ8866`、`DRM_PANEL_NOVATEK_NT36523`、`TOUCHSCREEN_NT36523_SPI`、`INPUT_AW8697`、`VIDEO_Y700_CAMERA`、
  `CHARGER_QCOM_PM8150B`：全部 Y700 硬件专属（9R 对应 AMB655X/S3908/MP2650/BQ27541）。
- `FW_CS_DSP`、`SND_SOC_CS35L45(_I2C)`、`SND_SOC_WM_ADSP`：Y700 的 CS35L45 栈；9R 不用 CS35L45。
- `SOUNDWIRE_GENERIC_ALLOCATION`：是 `706706e9b` 的 `select`，9R 到应用该 patch 时需要（`olddefconfig` 会选上）。

### 3.5 数字核对（可复现）

| 文件 | 行 | sha256（本文快照） |
|---|---:|---|
| Y700 canonical `kernel/config/y700-abl-lean.config` | 11919 | `16012c83…`（去 CR 后） |
| Y700 resolved `/home/river/y700/linux/build-next/.config` | 11924 | `6a9302ab…` |
| 9R canonical `kernel/configs/lemonades-bringup.config` | 147 | `069933b3…` |
| 9R v41 resolved `artifacts/build-bringup/lemonades-bringup.resolved.config` | 12089 | `a2838351…` |

Y700 canonical 与 resolved 的差别是 `olddefconfig` 自动补/改的（LTO 依赖、SQUASHFS 选项等）；功能判断以 resolved 为准。
9R canonical 后来新增 `FUSE_FS=y`（`acf4d7083`，03:52）不在 v41 快照里。

---

## 4. Y700 文档里的速度/挂起结论（已读）

来源：`docs/boot-optimization.md`（全）、`docs/lessons-learned.md` §11–12、`docs/power-suspend-chinese.md`（全）、
`docs/sensors-video.md` §2、`docs/camera-bringup.md`、`docs/status.md` 相关段。

**boot-optimization.md 的内核侧建议（按 9R 已做/待做）**：
- `CONFIG_INTERCONNECT_QCOM_OSM_L3=y`：9R 已在 `2e3289891`/v40 完成（`qcom-cpufreq-hw` 不再 deferred）。
- `CONFIG_LOGO=n`：9R 已做（`# CONFIG_LOGO is not set`）。
- 关闭未用 adsp/cdsp/slpi/venus/camss/camcc/cci/pcie/crypto 节点：9R 当前正是这样（这些多数为 disabled），
  **等你准备启用某一子系统时再逐个开**，不要一次全开造成 probe deferral（Y700 当年就曾为启动速度关掉它们）。
- `clk_ignore_unused`、`regulator_ignore_unused`、`pd_ignore_unused` 从 cmdline 去掉，让内核 late init 做 unused cleanup：
  9R 当前 cmdline 有 `clk_ignore_unused pd_ignore_unused`（无 regulator_ignore_unused），**不要立刻删**：先确认显示/触摸/
  GPU/USB/WiFi/音频等所有 consumer 都已建模，否则可能关掉还在用的时钟/电源域。作为独立实验，只改一个 flag 并在 boot 后查
  DRM/触摸/WiFi。9R `docs/status.md` 已明确“未做完整 consumer audit，不能盲目删”。
- dmesg 清理项：`psci` 的 DENIED、`bq27xxx`、`ufshcd` vdd-hba/ICE、`clk.c`、`msm_gpu`、`ktz8866` 等同 §2.5；`irqchip.gicv3_nolpi=1`
  已由 9R 做了。`HIDRAW=y` 已在 9R 待补列表（对 SKN 接收器类 HID 外设也通用）；`CONFIG_I2C_CHARDEV=y` 内建（两边 resolved 都是 y）。
- **2 分钟无 PC 启动慢的根因是 userspace 的 `systemd-networkd-wait-online`，不是内核**；9R 已改用 NetworkManager 并禁用
  wait-online 等（`docs/status.md` 有 39.5 s 冷启动记录），**不要因为 Y700 的 kernel 建议去改网络栈**。
- kernel 侧没有“改调度器等就能显著加速”的魔法；Y700 Geekbench 1337/3658 与 SD870 平均相当；ThinLTO 无收益；
  不要为跑分关 90/95/110 °C 温控 trip。

**power-suspend-chinese.md**：
- 需要内建 `CONFIG_POWER_RESET_QCOM_PON=y`（9R 已有）、`CONFIG_INPUT_PM8941_PWRKEY=y`（已有）、
  **`CONFIG_RTC_DRV_PM8XXX=y`（9R 目前 =m；无模块 → RTC 不存在，suspend 只能靠 pwrkey 唤醒）**。
- Y700 s2idle 可工作（`/sys/power/mem_sleep=[s2idle]`，`suspend_stats/success`），但 **S4 hibernate 未配置（无 swap）**。
- 首次挂起后触摸/GPU 失效的根因是 initramfs 释放后 resume 再 `request_firmware()`，rootfs 缺 firmware；**rootfs 与
  initramfs 都要放运行的 firmware**（9R 的 a650 zap/gmu/sqe 已在两处；以后 adsp/cdsp/slpi/venus/传感器/音频固件也一样）。
- Y700 用户态做法：GSettings `idle-delay=0`、`sleep-inactive-* = nothing`、`power-button-action='nothing'`，
  logind `Handle*Key=ignore` 等，用自建 `y700-screen-toggle` 管熄屏；这是**用户态**，9R 已有类似 v37 设置，不是内核 patch。
- Y700 提醒：不要在 amp runtime suspend 时 raw I2C 访问 CS35L45（9R 无 CS35L45；对 9R 的 WCD/WSA 也同样要经驱动）。

**sensors-video.md / lessons-learned**：
- IRIS 可用配置块：`QCOM_FASTRPC=y`、`MEDIA_SUPPORT=y`、`VIDEO_DEV=y`、`V4L2_MEM2MEM_DEV=y`、`VIDEO_QCOM_IRIS=y`、
  `# CONFIG_VIDEO_QCOM_VENUS is not set`、`VIDEOBUF2_CORE/V4L2/MEMOPS/DMA_CONTIG=y`（VMALLOC/DMA_SG 可 m）；
- 固件 `qcom/sm8250/{slpi,cdsp,venus}.mbn` 进 initramfs **和** rootfs；`slpi/cdsp/adsp` 在 rootfs 挂载前要起。
- 摄像头 libcamera：`DMABUF_HEAPS_SYSTEM=y`、`# CONFIG_DMABUF_HEAPS_CMA is not set`；Y700 实测用 system heap 才能采 52MB frame。
- 传感器的 `CONFIG_QCOM_FASTRPC=y` 是后加的；9R 若要传感器自动旋转，需 SLPI 固件 + 传感器厂商库，非本报告范围。

---

## 5. 建议的下一步（按优先级）

### P0（先做；低风险、直接对上 9R 当前 dmesg）
1. **真机 boot 验证 `8ef553fbd`**（已带 clk.c orphan 修复 + 早期面板复位 + fresh fbdev）。关注：
   `dmesg -l err,warn` 是否从 127 行下降（DSI PLL/clk WARN 应消失）；显示/触摸/GPU/WiFi/BT/USB 是否正常。
   **不要再重复搬 `b8f9d98c2` 的 clk.c**。
2. 从 `b8f9d98c2` **逐文件**只取这几个通用清理（都能在快照树上 `git apply --check` 通过）：
   - `drivers/ufs/host/ufs-qcom.c`（ICE warn→info；对应 9R 剩余告警 ②）；
   - `drivers/ufs/host/ufshcd-pltfrm.c`（optional vdd-hba 的 log 降到 dbg）；
   - `drivers/firmware/psci/psci.c`（DENIED/NOT_SUPPORTED 降 debug）；
   - `drivers/power/supply/bq27xxx_battery.c`（data-memory 提示降 debug）。
   命令模板（只读树，由 lead 决定执行）：
   `git -C /home/river/y700/linux show --format= b8f9d98c2 -- <file> | git -C /home/river/op9r/linux apply`
   或 hand-port 同类 hunk。**不要整包 `git show b8f9d98c2 | git apply`**（会被 Y700 DTS/DTB 文件卡）。
3. `CONFIG_RTC_DRV_PM8XXX=y`（如果准备测试 s2idle/RTC wakealarm）；`UCLAMP_TASK=y` + `UCLAMP_TASK_GROUP=y`；
   `HIDRAW=y`、`UHID=y`、`INPUT_UINPUT=y`；`BT_LE=y`、`BT_RFCOMM=y`、`BT_RFCOMM_TTY=y`、`BT_BNEP=y`、`BT_HIDP=y`。
   这些与 9R 硬件无电气关系，只改内核 config。
4. 复核 9R cmdline：`clk_ignore_unused pd_ignore_unused` 暂时保留；另行评估移除（单变量实验）。**不要改** 48-bit VA / generic TZ /
   `QCOM_WDT=y`。不要用 Y700 的 `kernel/config/y700-abl-lean.config` 去整体替换 9R 的片段。

### P1（音频：generic patch + config，下一条功能主线）
- 应用提交（无冲突已测）：`89ea1565d`、`82455eaa4`、`06e60beb4`、`f41dd420c`、`09cda0df8`、`f22526f2d`、
  `706706e9b`、`9d5c28380`、`1355b968f`、`97e4678ba`；以及 `26a488443` **只** `sound/soc/qcom/common.c` 的
  `RX_CODEC_DMA_RX_0..7` jack hunk（其余 3 文件不适用/不必要）。`74eece842` 只有在 9R 确认用 MI2S 时才考虑；9R 用 WCD938X/WSA881X
  走 CDC-DMA，现阶段跳过。
- 配置：§3.2 音频全块（`SOUND/SND/SND_SOC` 到 QDSP6/SWR/WCD938X/SM8250/WSA881X 全部 `=y`；`QCOM_Q6V5_PAS`、`QCOM_APR`、
  `QCOM_PDR_HELPERS`、`QCOM_PDR_MSG`、`QCOM_RPROC_COMMON`、`RPMSG_QCOM_GLINK_SMEM`、`QCOM_FASTRPC` 等 `=y`）。
- 设备树：9R 目前没有任何 audio 板级节点（`sm8250-oneplus-lemonades.dts` 里 0 个 &sound/&adsp）。mainline `sm8250.dtsi`
  **已有** `wsamacro/vamacro/rxmacro/txmacro/swr1/swr2/q6afedai/q6asmdai/sound` 骨架；需从 9R 605 原厂 DTB 取自己值，加
  `&adsp { firmware-name="qcom/sm8250/adsp.mbn"; status="okay"; }`、WCD938X codec（reset GPIO/供电）、
  `&wsa881x`/swr mapping、sound card DAI links、`rxmacro/txmacro` 等。**Y700 的 `sm8250-lenovo-tb9707f.dtsi`（0051）只当结构模板，
  不复制数值**（尤其 WSA/WCD 供电/reset/IRQ）。
- 固件：把 9R 自己的 `adsp.mbn` 放 initramfs + rootfs（与 GPU 固件同样处理）。
- 验收：`aplay -l`/`/proc/asound`、`dmesg` 无 q6* error、耳机/扬声器/麦克风实测；改动硬件使能需用户授权后再真机。

### P2（视频 IRIS）
- 配置：§3.2 IRIS 块（`MEDIA_SUPPORT=y`、`VIDEO_DEV=y`、`V4L2_MEM2MEM_DEV=y`、`VIDEO_QCOM_IRIS=y`、`VIDEO_QCOM_VENUS=n`、
  `VIDEOBUF2_*`；`QCOM_FASTRPC=y` 等）。
- 补丁：`7b4b687d3`、`7a4a8885f`（都在快照树 `apply --check` 通过）；`VIDEO_QCOM_IRIS` 的 0055 含 8-bit/10-bit/VA-API 支持，
  后续需要 `qcom-va-driver`；`0934a0ed2` 只作 DTS 模板：`&venus`/`&cdsp`/`&slpi` status=okay + `qcom/sm8250/{venus,cdsp,slpi}.mbn`，
  9R 的值来自自己的 605 固件/保留内存。
- 验收：`v4l2-ctl -d /dev/video* --list-formats`、`vainfo`/`ffmpeg` 硬解、`dmesg` 无 HFI Gen1 error。

### P3（摄像头）
- 配置：§3.2 相机块 + `DMABUF_HEAPS_SYSTEM=y` / `DMABUF_HEAPS_CMA=n`（Y700 camera13 实测关键）。
- 不搬 Y700 的 sensor/VCM 驱动；只读它们作为模板：`a3a909f7d` 的 V4L2 subdev + CCI 控制结构、`ecf2f366c` 的 HBLANK/VBLANK/
  get_selection（libcamera SimplePipeline 必需）、`03ca85ed0` 的 VCM 控制、`ea094649a` 的 `&camss/&camcc/&cci*/&csiphy*` 接法。
- 9R 自己的原厂 605 DTS 有 5 个 `qcom,cam-sensor@0..4`（CCI0/1 等）与 CAMSS/CSIPHY/CSID/VFE 节点；需要逐项映射本机传感器
  （型号/地址/MCLK/reset/供电/CCI master/CSIPHY index，全部来自 9R 原厂 DTB）。这是大头工作量，先用 **一个** sensor 打通
  `sensor → csiphy → csid → vfe RDI` 抓 RAW（Y700 的实测路径文档 `camera-bringup.md` 可参照；无硬件 Spectra ISP，软件 ISP 在用户态）。
- `QCOM_FASTRPC`/GLINK 对纯 CAMSS raw 抓图不是必需（Y700 文档明确“DSP/FastRPC 未接”）；启用 CDSP/SLPI 传感器时再开。

### P4（USB-C DisplayPort，可选）
- 9R 当前 DTS **没有 DP altmode**（`&mdss_dp` 未启用、USB-C connector 无 `altmodes`），硬件上 9R 有 `qcom,dp_display@ae90000`
  与 `sde_dp_usbplug_cc_*`（见 605 merged DTS）。可参考 Y700 `2a179db99` 的**结构**：connector 下 `altmodes/displayport`
  (`svid=0xff01`，VDO 必须按 9R/DP sink 能力算)、`&mdss_dp status=okay`、`&mdss_dp_out` 的 `data-lanes`（4 或 2）与
  `link-frequencies`（HBR3 才到 8.1GHz）、`remote-endpoint=<&usb_1_qmpphy_dp_in>`、DP PHY 的 `data-lanes` 端口 endpoint。
  **9R 的 lanes/link-frequency/VDO 必须从 9R 原厂 DTS/DP 能力来，不能抄 Y700**。配置同时把 `TYPEC_DP_ALTMODE=m`→`=y`
  （9R 当前 =m）。注意 Y700 踩过的坑：`altmodes` 已声明但 `mdss_dp` disabled 会让 typec_displayport probe -EPROTO（`boot-optimization.md`
  §1.4）；两者要同时开。9R 没有 NB7VPQ904M redriver（原厂 DTS 无此 node）。

### P5（瘦身 / 启动 / 挂起，非阻塞）
- ACPI/EFI 等 defconfig 遗留项（9R resolved 中 数十个 ACPI/EFI 相关 symbol，Y700 全关）：单独提交、真机 boot 验证后再保留。
  这能减小 Image、少解析表；但 v41 目前稳定，不建议和功能改动同批。
- `USB_G_SERIAL=y`：若已不再用 bringup/tool initramfs 的 ttyGS0，可评估移除（Y700 已不用）；否则保留。
- s2idle：`RTC_DRV_PM8XXX=y` → 验证 `/sys/class/rtc/rtc0/wakealarm`、`CanSuspend`、`/sys/power/mem_sleep`；
  不要在自动 suspend 上测试（9R 现有用户设置把自动挂起关了）；不要声称 S4 hibernate（无 swap）。
- 不要在无 consumer audit 时去掉 `clk_ignore_unused/pd_ignore_unused`，也不要为跑分关温控。

---

## 6. 局限与未验证

- 未在真机运行；9R 硬件型号（WCD938X/WSA881X、无 CS35L45、无 NB7VPQ904M、5 个 camera sensor node）来自
  `artifacts/stock-14.0.0.605/dtb/merged-15-17.dts` 的文本检索；9R sensor 具体型号在该 DTS 未标（`qcom,cam-sensor` 泛型）。
- 配置对比用快照：9R 在审计期间追加了 `8ef553fbd`（显示/clk）与 `acf4d7083`（FUSE=y）；前者不改变 v41 resolved 配置，
  后者不在 v41 快照里。若 lead 后续再改 canonical config，请重新 `olddefconfig` 复核 §3.2 的 `=m`→`=y` 列表。
- `git apply --check` 只证明上下文能应用，不证明安全/正确；凡涉及寄存器/供电/时钟/充电参数的 Y700 值一律未建议照搬。
- Y700 文档数字（Geekbench 1337/3658、启动 4.486 s 等）是 Y700 实测，不代表 9R 已测得。

---

## 7. 本次产生的证据文件（均在 `artifacts/research-y700-audit/`，未跟踪）

- `y700-commit-messages.txt`（60 个完整 message）、`y700-commit-stats.txt`（diffstat）
- `y700-dsi-boot-diffs.txt`（#5–10、14 的 diff）、`y700-usb-diffs.txt`、`y700-audio-iris-diffs.txt`、
  `y700-0049-generic-diffs.txt`、`y700-0049-dts-diff.txt`、`y700-dts-audio-diffs.txt`、
  `y700-iris-0055.diff`、`y700-camera-0057..0061.diff`、`y700-charger-0016/0053.diff`
- `applycheck-y700-to-op9r.txt`（逐 commit `git apply --check`）
- `cfgdiff-summary.txt`、`cfgdiff.py`、`query_keys.py`、`keys-summary.txt`、`diff-only-y700.txt`、`diff-only-op9r.txt`
- `y700-canonical.config`、`y700-resolved-build-next.config`、`op9r-canonical.config`、`op9r-v41-resolved.config`
- 复核命令脚本：`dump-y700.sh`、`applycheck-y700-to-op9r.sh`、`compare-typec.sh`、`cmp-shared.sh`、`check-0049-hunks.sh`、`inspect-y700-dts.sh`


---

# 附录：本轮 9R 采纳状态（截至 v46，2026-12-24 04:15）

| Y700/审计线索 | 9R 状态 |
| --- | --- |
| K40S 型 display-clock early reset（非 Y700 数值；9R GPIO75 SOUTH tile）+ clk orphan fix + fresh fbdev | **已在 v42 `8ef553fbd` 实机验证**：无 DSI PLL WARN、无启动花屏日志、warn 127→4；显示正常 |
| 9R `OSM_L3=y` + CPU7 3.1872GHz OPP (Y700 同款 SM8250-AC tuple) | **已在 v40–v41 完成并验证**，CPU DVFS 可用 |
| FUSE=y / Landlock / portal / accounts-daemon / rtkit / ModemManager / calls-daemon | **已在 v43–v44 用户态/kernel 修复**；user/system failed=0，boot 8.5→4.4s（v44），当前 v46 约 5s 以内 |
| Y700 `b8f9d98c2` 的 UFS ICE warn→info、ufshcd-pltfrm、psci、bq27xxx 逐文件补丁 | **v47 已逐文件采用**（无数值变更）；v49 `dmesg err,warn=0` |
| RTC_DRV_PM8XXX=y、UCLAMP_TASK/UCLAMP_TASK_GROUP=y、HIDRAW/UHID/INPUT_UINPUT、BT_LE/BT_RFCOMM/BT_BNEP/BT_HIDP | **v47 已全部 =y 采用**（suspend/BLE HID/A2DP 的前提） |
| 音频 `SND_SOC_QCOM/QDSP6/WCD938X/SWR/SM8250` 多层 `=m` → `=y` + 通用 Q6DSP 10 个 commits | **尚未采用**；9R 目前无 audio card（callaudiod no card、phosh 无 mixer ports），是下一步最大功能缺口 |
| Camera `VIDEO_QCOM_CAMSS/SM_CAMCC_8250/I2C_QCOM_CCI/...=y`，DMABUF_HEAPS_SYSTEM=y | **尚未采用**；9R 605 camera sensor/拓扑未审，先别开 ISP |
| 视频 IRIS/VENUS config（Y700 经验） | **尚未采用** |
| USB-C DP altmode（DSI/PHY/dependencies 是否齐全） | **尚未采用**；9R DP 拓扑是 fsa4480+usb_qmp_dp_phy，非 Y700 NB7；须按 605 audit 后单独做，当前无 DP connector |
| Y700 QCOM_WDT=y、52-bit VA、SHMBRIDGE/OCMEM 等 | **明确不照搬**（9R 保持 48-bit、WDT=y、generic 等） |
| 9R 参数整改 v44–v46 | MP2650 clamp、PCIe vddpe L11 删除、PD source PDO/op-sink、BT_EN/UART6/ I2C5/touch reset、120Hz timing/connector/backlight、L2C vout/面板三路顺序、L18=912mV+supply swap 已实机验证；详见 `docs/param-remediation-605.md` |

---

# 附录二：2026-12-24 第二轮复核（v50，仅源码/离线构建）

- **Y700 r4 已撤回**：为绕过 s2idle resume 的 `ibb: Enabled check timed out`，Y700 曾删除
  NT36523 面板的 `lab`/`ibb` supply 并禁用 `pm8150l/labibb`；结果重启后花屏，刷回 r3/#58
  后恢复。**结论：面板 LAB/IBB 等偏置/电源轨是正常显示必需，不能以删/禁导轨来让告警消失；
  必须实机目视验证画面。** 该撤回记录的未提交 `0064`“跨 unprepare 保留导轨”实验同样只是
  未验证草案，9R 未采用。9R 当前不启用 s2idle，任何 suspend 试验都须另行做 9R 本机证据审计。
- **Y700 用户态 GSK Vulkan env**（`GSK_RENDERER=vulkan` + Turnip ICD）是可复用但非硬件参数
  的用户态优化；本轮未加到 9R rootfs，留给独立的 9R 显示/app 验证。
- 其余 P0 项（RTC_DRV_PM8XXX、UCLAMP、UHID/INPUT_UINPUT、BT LE/RFCOMM/BNEP/HIDP、
  UFS/psci/bq27 日志等级、aligned Image、DWC3/PD 协议修复）已在 v40–v49 采用，见
  `docs/status.md`。K40S HEAD（`92eedfb`）无新提交。
- 9R v50 的 exact-605 USB2/USB3/PCIe PHY 调谐来自本机 OTA DTB/官方源码，不是 Y700 数值；
  详见 `docs/param-audit-round2-605.md`。
