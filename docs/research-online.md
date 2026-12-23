# OnePlus 9R（lemonades）官方源码与 Linux 社区移植联网调研

- 调研日期：**2026-12-23（Asia/Shanghai）**。
- 设备上下文：OnePlus 9R `lemonades`，实验对象为国行 `LE2100`（`OnePlus9R` / `OnePlus9R_CH`），SM8250-AC / Snapdragon 870，已解锁 Bootloader。
- 方法：公开网页搜索、GitHub API / `gh search` / GitHub 源码与提交记录、Nura（原 postmarketOS）与 UBports wiki、Ubuntu/Phosh 官方网站与发行版包页；只读参考本地已克隆的 `op9r-ref-*`、`nura-sm8250-linux-community-ref`、`linux-7.3`、K40S/Y700 文档。**没有操作手机、没有向任何分区写入、没有下载原厂固件整包、没有修改任何参考仓库。**
- 本文件是“联网调研”，不是本机硬件事实。凡与本机 DTBO/固件有关的值，仍以 [device-evidence.md](device-evidence.md) 和后续本机审计为准。

## 证据等级

| 等级 | 含义 | 在本报告中的典型来源 |
| --- | --- | --- |
| **A｜官方一手** | 官方仓库/官方发行说明/上游源码标签/设备厂商文档，可直接核对 | OnePlusOSS 的 commit、LineageOS 官方 wiki、Ubuntu 官方公告、Phosh 官方 release、kernel.org 树 |
| **B｜可复核公开产物** | 可 clone/查 commit 的代码、社区维护的 wiki、带具体命令/输出的实测笔记；仍不自动适用于本机或本 SKU | Nura wiki、LKML patch、UT 研究仓库的日志、divyam234 的配置与提交历史 |
| **C｜单一来源自述** | 有公开代码或镜像，但“已实机验证”的结论没有原始日志、没有独立复现，且存在可疑之处 | minhtritt1996、UniXNU |
| **D｜未测试/推断** | 作者自己说明未上机，或仅由其它机型/其它版本外推 | muling0721 的 6.12 仓库、我们自己的设计推断 |

> 结论先行：**“OnePlus 没有公开 9R 内核源码”是错误的。** OnePlusOSS 有多个 9R 分支；`oneplus/sm8250_u_14.0.0_op9r` 的分支历史同时包含 `LE2100_14.0.0.605(CN01)` 和 `LE2101_14.0.0.2401(EX01)` 的同步提交。除此之外，2026-12 出现了两条公开的 9R 主线 Linux 实机线报（divyam234 的 NixOS 线、minhtritt1996 的 v7.3.5+Denial Mobile 线）；两者都**不是** OnePlus/LineageOS 官方，且都没有第三方复现；本工程仍处于“无本机主线启动验证”的阶段。

---

## 1. OnePlus 官方（OnePlusOSS）9R 源码：确证与边界

### 1.1 仓库、分支、提交

**内核仓库**：<https://github.com/OnePlusOSS/android_kernel_oneplus_sm8250>
仓库默认分支是 `oneplus/SM8250_Q_10.0`（OP8 时代），但**远不止**这个分支；9R 相关分支如下。提交日期取 GitHub 的 author date（UTC），head SHA 在 2026-12-23 用 GitHub API 读取。**两个仓库都没有发布 tag**（`/tags` 为空），所以分支名 + commit SHA 才是唯一可靠坐标。

| 分支 | HEAD（短 SHA 足够定位） | 提交时间 | 最新提交说明（首行） | 内核 `Makefile` |
| --- | --- | --- | --- | --- |
| `oneplus/SM8250_R_11.0_9R` | `d0ac9ad79563` | 2021-04-13 | Synchronize codes for OnePlus 9R Oxygen OS 11.2.5.5.LE28DA | 4.19.125 |
| `oneplus/sm8250_t_13.0.0_op9r` | `601d39916105` | 2022-11-18 | Synchronize codes for OnePlus 9R LE2100_11_F.10 | 4.19.157 |
| `oneplus/sm8250_t_13.1_op9r` | `c08a8d16409f` | 2023-07-24 | Synchronize code for oneplus LE2101_13.1.0.581(EX01) | 4.19.157 |
| `oneplus/sm8250_u_14.0.0_op9r` | `b339700f85cb` | 2026-08-11 | Synchronize code for OnePlus LE2101_14.0.0.2401(EX01) | 4.19.157 |

`oneplus/sm8250_u_14.0.0_op9r` 的最近三笔（API `/commits?sha=oneplus/sm8250_u_14.0.0_op9r`）：

- `b339700f85cb` — 2026-08-11 — `Synchronize code for OnePlus LE2101_14.0.0.2401(EX01)`，提交正文说明基于 QCOM `LA.UM.9.12.1.R1.11.00.00.893.009` 等 release tag；
- `98d452cade9c` — 2026-08-11 — `Synchronize code for OnePlus LE2100_14.0.0.605(CN01)`；
- `15c107ff49a8` — 2024-05-24 — `Synchronize code for OnePlus LE2101_14.0.0.600(EX01) LE2100_14.0.0.600(CN01)`。

**关键核对**：本机（LE2100 ColorOS 14.0.0.605 CN01）的版本字符串正好出现在 98d452c 的提交说明里；但分支 tip 在它之后还有一笔 LE2101 14.0.0.2401 的同步提交。用 GitHub compare 得到 `98d452c...b339700` 只有 1 个提交、6 个文件：`drivers/char/adsprpc.c`、`drivers/misc/.../cvp_hfi.c`、`drivers/media/platform/qcom/venus/hfi_parser.c`、`hfi_venus.c`、`net/vmw_vsock/virtio_transport_common.c`、`oplus_native_features.mk`。**所以 u14/op9r 分支不是“恰好停在 LE2100 605”的快照；引用它时必须指明 commit，不能默认 tip 等于本机版本。**（来源：OnePlusOSS 内核仓库 API；本机版本：device-evidence.md。）

**模块/设备树仓库**：<https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8250>
默认分支 `oneplus/sm8250_t_13.0.0_op9r`。9R 分支与 head：

| 分支 | HEAD | 提交时间 | 说明 |
| --- | --- | --- | --- |
| `oneplus/sm8250_t_13.0.0_op9r`（默认） | `1d242bf29cb9` | 2022-11-21 | synchronize missing oplus code |
| `oneplus/sm8250_t_13.1_op9r` | `5ffc381ce2ca` | 2023-07-24 | Synchronize code for oneplus LE2101_13.1.0.581(EX01) |
| `oneplus/sm8250_u_14.0.0_op9r` | `aa8395c52848` | 2026-08-11 | Synchronize code for oneplus LE2101_14.0.0.2401(EX01)；前一笔 `9f7e39681a3a` 为 LE2100_14.0.0.605(CN01) |

**A 级事实**：两个仓库都是公开的；9R 从 OxygenOS 11 到 ColorOS/OxygenOS 14 都有对应分支。`u_14.0.0_op9r` 不是 2024 年后就停更，2026-08-11 仍同步了 LE2101 14.0.0.2401（EX01）。本次调研中看到 2026-12 的仓库 activity 是其它分支/依赖机器人，不能当作 9R 新提交。

**与官方互动的时间线旁证**：OnePlusOSS 内核仓库 [issue #53](https://github.com/OnePlusOSS/android_kernel_oneplus_sm8250/issues/53)（2026-08-05，“Please update the source code for 9r to OOS14.0.0.2401”）中 OnePlusOSSAdmin 于 2026-08-13 回复 `updated`；相关分支提交日期为 2026-08-11，和“updated”回复时间一致（管理员在 8-13 确认）。另一方面，OnePlusOSS/kernel_manifest [issue #214](https://github.com/OnePlusOSS/kernel_manifest/issues/214)（2026-09-18，closed）指出 **SM8250 没有 kernel_manifest 分支/构建清单**：两个公开仓库如何拼起来没有官方文档；老设备不像 GKI 2.0 那样有完整构建脚本。因此“官方有源码”成立，但**不等于有官方支持的一键构建流程**；需要自己按 4.19/QCOM 的方式拼装。

### 1.2 官方源码里 9R 的板级证据在哪

1. **内核仓库的 9R 分支不是“9R 专用树”**：`git ls-tree -r` 共约 61,412 个文件，其中**没有文件名含 `lemonades` 的 DTS/defconfig**；configs 只有 `vendor/kona_defconfig` 等通用 kona 配置。不要因为在内核仓库搜不到 `lemonades` 就认为官方没放源码——这是高通/OPPO 的统一 SM8250 内核，9R 差异主要在另一个仓库。
2. **设备树仓库 + 项目号 20828**：仓库有 `vendor/qcom/proprietary/devicetree-4.19/20828/`（本机 `ro.boot.prj_version=20828`、`androidboot.prjname=20828`，两者对上）。其中：
   - `vendor/qcom/proprietary/devicetree-4.19/20828/kona-mtp-overlay.dts` 的 `/ { oplus,dtsi_no = <20828>; ... }`，并 `#include "camera/kona-oem-camera-lemonades_t0.dtsi"`；
   - `vendor/qcom/proprietary/devicetree-4.19/20828/kona-sde-display.dtsi` 包含 `dsi-panel-oplus20828-samsung-amb655x-1080-2400-120fps.dtsi`；
   - 本机 OTA 的 base DTB 索引 15（`qcom,board-id = <0 0>`，model `kona v2.1 SoC 20828`）与 overlay 索引 17（`qcom,board-id = <0x10008 0>`）合并后，也出现同名面板节点 `dsi_oplus20828samsung_amb655x_1080_2400_cmd`、`synaptics_20828@4B`。见 [device-evidence.md](device-evidence.md) 第 4 节。
   - **这是把“官方源码”与“本机固件”连起来的最强证据**：项目号、dtsi_no、板级编号、面板/touch 命名一致。它不是证明 u14/op9r 每个寄存器/电压值都等于本机 605 固件的证明。
3. **官方树包含的内容**：`device/qcom/kernelscripts`（构建脚本）、`kernel/msm-4.19/techpack/...`、`vendor/oplus/kernel/...`（含 charger、sensor 等 OPPO 驱动）、`vendor/qcom/proprietary/devicetree-4.19/20828`。`modules_and_devicetree` 是源码/配置/设备树仓库，不能只把它当 DTBO 下载站，也不能只 clone 内核仓库就以为拿到了全部 9R 板级定义。
4. **对应 Android 版本**：u14 分支提交说明中的目标是 Android 14 的 ColorOS 14 / OxygenOS 14 固件；`Makefile` 是 downstream Linux **4.19.157**（R_11.0_9R 是 4.19.125）。这些是**厂商 Android 内核**，不是主线 Linux 7.x，不应把其中寄存器值直接照搬到主线 DTS。

### 1.3 其它公开的 9R Android 内核/设备树（均为 Android 4.19，不是主线）

| 仓库/组织 | 观察日期/head | 内容与用途 | 备注 |
| --- | --- | --- | --- |
| <https://github.com/LineageOS/android_kernel_oneplus_sm8250> | 分支 `lineage-18.1` … `lineage-24.0`；默认 `lineage-24.0`，2026-12-19 仍更新 | LineageOS 的 SM8250 共用内核（含 9R） | 官方 wiki 的 9R 安装、固件更新页面见第 4/5 节；**Android 不是主线** |
| <https://github.com/LineageOS/android_device_oneplus_lemonades> | 默认 `lineage-24.0`；分支到 `lineage-24.0`；本地 `op9r-ref-lineage-device` @ `6e55a60` | 9R device tree；`lineage_lemonades.mk` `PRODUCT_MODEL := LE2101`，fingerprint 为 `OnePlus9R_IND` Android 14 | 其 `proprietary-files.txt` 头部标注来源 `OnePlus 9R (LE2101_14.0.0.2301(EX01))`；这是 LE2101 的树，不代表本机 LE2100 |
| <https://github.com/crdroidandroid/android_kernel_oneplus_sm8250> | 分支到 `17.0`；默认 `17.0`，2026-11-10 | crDroid 的 SM8250 内核 | crDroid 官方 9R device repo <https://github.com/crdroidandroid/android_device_oneplus_lemonades> 只有 `13.0`、`14.0` 两个分支（最后 push 2024-04-28）——**内核分支比 9R 设备树新**，不能假定 17.0 有 9R 官方支持 |
| <https://github.com/toraidl/android_kernel_oneplus_sm8250> | 分支 `4.19.157`、`4.19.325-*`、`op8t` 等；2026-09-05 更新 | 描述为 “Stock ColorOS/OOS kernel for Oneplus 8T/9R” | 社区维护的 stock/重定基内核，Android |
| <https://github.com/oneplus-sm8250-dev/kernel_oneplus_sm8250> | 分支 `9r-test-2`、`android13-4.19-kona`、`oneplus/sm8250_u_14.0.0_op9r` 等；2024-02-06 | 社区组织 “OnePlus 9R Kernel based on LA.UM.9.12.r1” | 同组织还有 `device_oneplus_oneplus9r`、`device_oneplus_sm8250-common`（ProtonAOSP 时代） |
| <https://github.com/myzanori/Mystic-Kernel> | `main`，2026-11-30 | 4.19.325 CAF SM8250 通用内核（9R/8T/8/8 Pro），README 称 tested on OxygenOS 14 `LE2101_14.0.0.2401(EX01)` | 仅 Android 内核；含充电/相机等厂商驱动，不是主线 |
| `HELLBOY017/kernel_oneplus_sm8250`、`DawfukFR/kernel_oneplus_sm8250`（Stellaris）、`libxzr/android_kernel_oneplus_sm8250`、`Evolution-XYZ-Devices/kernel_oneplus_sm8250`、`Nameless-AOSP-OSS/kernel_oneplus_sm8250` 等 | 2025–2026 | 4.19 系 Android 自定义内核（SUSFS/KernelSU、修复、性能） | 可查它们对 9R 的 camera/charger 等驱动修复；不属于主线，也不意味着主线可用 |

> 以上均只能作为“Android 侧 9R 硬件配置/厂商驱动作法”的旁证。**不能**把其中电压、电流、PLL/时钟、GPIO 有效电平、复位时序、PDO 写进主线 DTS。

---

## 2. 可借鉴的 SM8250 主线 Linux 设备：上游、Nura（原 postmarketOS）与状态矩阵

### 2.1 上游 v7.3.10 里有什么

本地 `D:\GitHub\linux-7.3` 为稳定版 **v7.3.10**（`ea5adf2e9e93`）。`arch/arm64/boot/dts/qcom/` 中的 SM8250 设备只有：

`sm8250-hdk.dts`、`sm8250-mtp.dts`、`sm8250-samsung-r8q.dts`、`sm8250-samsung-x1q.dts`、`sm8250-sony-xperia-edo-pdx203.dts`、`sm8250-sony-xperia-edo-pdx206.dts`、`sm8250-xiaomi-elish-boe/csot.dts`（小米平板 5）、`sm8250-xiaomi-pipa.dts`（小米 Pad 6）等；**没有 OnePlus 的 SM8250 DTS**，更没有 `sm8250-oneplus-lemonades`。这解释了为什么 9R 主线必须走社区 DTS/补丁路径。

### 2.2 Nura（postmarketOS 更名）现状

- postmarketOS 于 **2026-09-27** 宣布更名 Nura（官方公告：<https://gitlab.nura.eco/nura/nura.eco/-/raw/1715c1e5ed2bc89e2bb63a5a61b21ca057959ffe/content/blog/2026-09-27-nura-rename.md>）；wiki 现在在 `wiki.nura.eco`，社区 SM8250 树在 <https://gitlab.nura.eco/soc/qualcomm-sm8250/linux>。本地只读参考 `nura-sm8250-linux-community-ref` 是它的 blobless clone（HEAD `b483ab5`，2026-12-10，7.3 线）。
- Nura SM8250 树相对上游多出：`sm8250-oneplus-common.dtsi`、`sm8250-oneplus-kebab.dts`（OnePlus 8T）、`sm8250-oneplus-instantnoodlep.dts`（8 Pro）、`sm8250-lenovo-q706f.dts`、`sm8250-xiaomi-enuma.dts`（Pad 5 Pro 5G）及更多 pipa 变体。**没有 lemonades DTS，也没有 9R 的 device package**；Nura wiki 搜 `lemonades` 为 0 条，`OnePlus` 设备页只有 8T、9/9 Pro、9RT 等（9/9 Pro 为 SM8350，不是本机）。
- Nura 的 9R 支持结论：**截至 2026-12-23 未收录、未维护**。即使以后新增，也应重新核对与本机 SKU/固件的匹配。

### 2.3 设备状态矩阵（Nura wiki，B 级；均为对应机型，仅作方法/覆盖参考）

| 设备 | 代号 | 主线/树状态 | 主要可用 | 主要缺口 | 来源 |
| --- | --- | --- | --- | --- | --- |
| OnePlus 8T（2020, SM8250） | `oneplus-kebab` | **booting=yes, packaged=yes, category=testing**；Nura SM8250 树有 DTS；上游补丁 2026-11 为 v6，本地 v7.3.10 尚未含 | 屏幕（Samsung AMB655X）、触控（Synaptics S3908）、3D（Adreno 650/freedreno）、Wi-Fi/蓝牙、NFC、FDE；音频 partial | 相机 basic N；Wi-Fi/通话/短信/移动数据 N；GPS N；指纹 N；OTG P；**充电只慢充**（PPS/SMB5 补丁未 working，出现 “Apsd not ready”）；外部 SDX55M 5G modem 未支持；传感器经 SLPI 需 `hexagonrpcd` 修改，ssccli 暂无实际 sensor | <https://wiki.nura.eco/wiki/OnePlus_8T_(oneplus-kebab)> |
| OnePlus 8 Pro | `oneplus-instantnoodlep` | Nura 树有 `sm8250-oneplus-instantnoodlep.dts` | 同系列 | 未逐项查 wiki | Nura 树 / wiki |
| 小米 POCO F3 / Redmi K40 / Mi 11X（SM8250-AC） | `xiaomi-alioth` | **booting=yes，packaged=no**；DTS 在 `github.com/mainlining/linux` 的 `nikroks/alioth` 分支，非上游 | 屏幕、触控、3D、Wi-Fi/BT、NFC、大部分传感器；audio/camera partial | **SDX55M modem 主线不支持**；GPS/通话/短信/移动数据 N；指纹 N | <https://wiki.nura.eco/wiki/Xiaomi_POCO_F3_(xiaomi-alioth)>；wiki 还提醒触控引脚断开时无法启动，需要 DTS 修复（改写本机时不要照抄） |
| 小米 Mi 10 | `xiaomi-umi` | **booting=no，category=none，packaged=no**，wiki 所有功能栏为空 | — | 无 Nura 主线端口证据；UniXNU 的 umi 是 XNU（iPadOS）项目，不是 Linux | <https://wiki.nura.eco/wiki/Xiaomi_Mi_10_(xiaomi-umi)> |
| Redmi K40S | `munch` | Nura wiki、Nura SM8250 树、v7.3.10 中**未找到** munch 条目 | — | 本工程的 K40S 是团队自己的实机参考，不是公开 Nura 支持 | 本次检索 |
| 联想 Legion Y700（8.8", 2022, TB-9707F） | `lenovo-9707f` | Nura wiki：**booting=no**，状态空白 | — | Nura 树里的 `sm8250-lenovo-q706f.dts` 是 “Lenovo Xiaoxin Pad Pro 12.6”，不是 wiki 的 Legion Y700；不能混为同一机型 | <https://wiki.nura.eco/wiki/Lenovo_Legion_Y700>；Nura 树 |
| 小米平板 5 / Pad 6 | `elish`/`pipa` | **上游 v7.3.10 原生支持**（elish、pipa 及面板变体） | SM8250 公共驱动可作结构参考 | 平板，无手机 modem/充电拓扑 | v7.3.10 DTS |
| 三星 Galaxy S20 5G / S20+、Sony Xperia 1 II/5 II | `r8q`/`x1q`、`edo-pdx203/206` | 上游 v7.3.10 原生支持 | 主线 SM8250 参考 | 不同 PMIC/面板/充电设计，**绝不能拿数值** | v7.3.10 DTS |
| OnePlus 9 / 9 Pro / 9RT | `lemonade`/`lemonadep`/`martini` | Nura wiki：boots mainline（9与9RT为 simple framebuffer）；**SoC 是 SM8350（Snapdragon 888）** | 9 系列结构参考 | **不是 SM8250，不能把它的 DTS/时钟/GPIO/充电当成 9R 依据** | <https://wiki.nura.eco/wiki/OnePlus_9_%26_9_Pro_(oneplus-lemonade_%26_oneplus-lemonadep)> 等 |
| Nothing Phone (1)/(2) | `spacewar`/`pong` | Nura wiki：N（Phone 1）是 SM7325-AE（778G+），Phone 2 是 SM8475（8+ Gen 1） | 否 | **不是 SM8250，不能作为 SM8250 的移植依据** | Nura wiki 页面 chipset 栏 |

**可借鉴的结论（B 级）**：SM8250 的显示（DPU/DSI、AMB655X 面板、S3908 触控）、Adreno 650（freedreno）、QCA6390（ath11k + BT）、WCD938x/TFA9874 音频、UFS、USB 等公共驱动在 8T/Poco F3 上已有社区进展；**外置 SDX55M modem、相机、指纹、SLPI 传感器、快充/PD、OTG 供电仍是共性难点**。OnePlus 8T 与 9R 的硬件相邻（同代号 `kona`，同为 AMB655X + S3908 + TFA9874 系列，QCA6390，SDX55M 等），所以它是**最值得读的 DTS/驱动参考**；但 8T 的接口/充电/GPIO/PMIC 拓扑也不是 9R 的证明。见本地 `nura-sm8250-linux-community-ref` 的 `arch/arm64/boot/dts/qcom/sm8250-oneplus-common.dtsi`、`sm8250-oneplus-kebab.dts`。

### 2.4 上游化进度（OnePlus 8T）

- LKML 2026-11-20：Frieder Hannenheim 的 **`[PATCH v6 0/3] Add OnePlus 8T`**，第 3  patch `[PATCH v6 3/3] arm64: dts: qcom: oneplus-kebab: new device`，并包含 `sm8250-oneplus-common.dtsi` 与 dt-binding。例：<https://lkml.iu.edu/hypermail/linux/kernel/2611.2/15989.html>（thread 编号 15986–15992）。
- 该系列**不在 v7.3.10 本地树里**；截至调研日未看到 9R 的对应 upstream patch。社区树里的 `sm8250-oneplus-common.dtsi` 可视为该 upstream 工作的前身/参考，不应直接当 mainline ABI 已固定。

---

## 3. 已公开的 OnePlus 9R 主线 Linux 线索（重点）

### 3.1 divyam234：NixOS + 自建 U-Boot + 7.4 内核（当前最强的“在跑”线索，B）

- 配置仓库：<https://github.com/divyam234/dotfiles>，`hosts/lemonades/`；调研时默认分支 `main` HEAD `ac4762c407a06752ce3a551afda07bc4f210887a`（2026-12-23）。9R host 第一次提交：`035b3cc9bbc513aa0116c63d9ec5b51fc32f7dc2`（2026-12-07，“feat(lemonades): add the OnePlus 9R as a NixOS host”），之后到 12-21 有几十笔 lemonades 相关提交（显示/Power/充电/音频/DP MST 等）。
- 内核仓库：<https://github.com/divyam234/linux>，分支 **`7.4`**，HEAD **`2524256956709defc6a8888a268c450ff77eb3dd`**（pushed 2026-12-21）。`hosts/lemonades/kernel/source.nix` 明确 pin 了该 rev，`version = "7.4.0"`，注释 “divyam234/linux 7.4 fork with Nura SM8250 and Lemonades support”。
- 9R 主线 DTS：
  - 路径 `arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dts`（head 约 6.3 KB）与 `sm8250-oneplus-common.dtsi`；
  - 添加提交 **`8a38884da0babc0a4965bb9411e9165509e26627`**（2026-12-21）：“arm64: dts: qcom: adapt Nura Kebab board for Lemonades”；同提交改了 `Makefile` 与 `drivers/remoteproc/qcom_q6v5_pas.c`。提交正文称：“Keep Nura CPU and regulator baseline. Match stock Lemonades firmware, local MACs, PM8008 I2C2 and charging wiring verified against LineageOS 20828 (9a15643e...). Retain four DP lanes, PM8150B VBUS and deferred DSP startup. Use the available generic QCA6390 board data instead of an unavailable Kebab calibration variant.”
  - 其后还有 `c4b4067813` “restore the PD sink profiles”、`8adbcc579e` “power: supply: bq28z610: stabilize Lemonades bypass status” 等 lemonades 提交。**注意：这些提交是作者的行为记录，不是本机证据。**
- `hosts/lemonades/` 的落地方式（读源可见）：
  - `hardware.nix`：`hardware.deviceTree.name = "qcom/sm8250-oneplus-lemonades.dtb"`；`hardware.graphics.enable` + `qcom-va-driver`；内核参数 `console=tty0 preempt=full irqchip.gicv3_pseudo_nmi=0 msm.dpu_use_virtual_planes=0`；initrd 加载 `panel-samsung-amb655x` 与 `msm`。GPU devfreq 的 sample floor 等在 udev 中设置（这是作者自己的设备调参，不能照抄）。
  - `firmware.nix`：把原厂 `modem`、`bluetooth`、`dsp` 分区**只读**挂载到 `/run/lemonades-stock/...`，通过 `firmware_class.path` 指到 `/run/lemonades-firmware`；从原厂分区链接 adsp/cdsp/slpi/venus、qca6390 固件到 mainline 期望路径；对 `/sys/module/firmware_class/parameters/path` 做设置。其中 `slot=a`，按 `/proc/cmdline` 的 `androidboot.slot_suffix=_a/_b` 取 modem 分区名 **`modem_$slot`**（即该配置按 **A/B** 机器写）；自定义 `a650_zap.mbn` 因为“generic SM8250 ZAP blob 在 OnePlus 上认证失败”。本机 LE2100 非 A/B，**照搬会在 `modem_a` 不存在处失败**，需要按本机分区名改写。
  - `storage.nix`：把原 `userdata`（UFS LUN 0 的 `/dev/block/sda24`，按该仓库注释）做成 ext4 root，label `NIXOS_LEMONADES`；`/boot` 在 root 上，用 extlinux（generic-extlinux-compatible），最多保留 5 个 generation。**没有改写 GPT**（只 grown 文件系统到既有 userdata 大小）；这是“无 Android rootfs”的实际方案样本。
  - **启动链**：`hosts/lemonades/uboot/` 构建自定义 U-Boot，装进一个 header v2 的 `boot.img`（`boot-uboot-lemonades.img`）；ABL 先引导 U-Boot，U-Boot 再只读挂 UFS、按 extlinux 加载 7.4 内核和编译好的主线 DTB。U-Boot 配置显式禁止 `FASTBOOT`、`USB`、`CMD_EXT4_WRITE`、`CMD_GPT`、`CMD_UFS` 等写入命令；`CONFIG_QCOM_ABL_MEMORY_HANDOFF=y`、`SCSI/UFS`、`BOOTSTD/extlinux`；构建脚本还检查不得存在 `CONFIG_ENV_IS_IN_*=y`（不把 env 写盘）。
  - `hosts/lemonades/uboot/lemonades-board.c` 的注释记录了真机 bring-up 的硬问题：XBL 已启动 APSS watchdog，U-Boot 的看门狗驱动无法把 bite time 调到大于约 32 秒，所以 U-Boot 在 `board_late_init` 直接清 `KONA_APSS_WDT_EN`、写 `KONA_APSS_WDT_RST` 防止 mid-session reset。这是**寄存器写路径**，本工程不得照搬，但它说明作者确实在跟启动固件细节打交道的可能性很高（B 级旁证）。
- **“Phosh”措辞要纠正**：README 目前仍写 “Lemonades uses the Phosh mobile desktop”/“Native NixOS phone with Phosh”。但 `hosts/lemonades/desktop.nix`（提交 `a26bfeae`，2026-12-19，“Use Denial package from nix-pkgs”）实际是 `services.displayManager.sessionPackages = [ pkgs.denial ]; ... DENIAL_SHELL_PROFILE=mobile; scale=DSI-1,2.0 ...`，即 **Denial** Wayland compositor 的 mobile profile，不是 Phosh；`desktop.nix` 在 12-11 之前只有 buffyboard 禁用，没看到 Phosh 的 Nix 配置。**README 与当前配置不一致**。所以：divyam234 的 9R 是真实 NixOS 手机移植的强线索，但不是“Phosh 已跑在 9R 上”的可靠证据；不要向用户转述成 Phosh 成功。
- **证据等级**：**B**（代码/提交链具体、持续，有可检验的构建描述；**没有**原始 dmesg/照片/日志，也没有第三方复现，具体“已实机跑通”仍是作者自述）。不能当作本机验证结果，更不能直接套用其参数。

### 3.2 minhtritt1996/lemonades-linux：v7.3.5 + Denial Mobile（C）

- 仓库：<https://github.com/minhtritt1996/lemonades-linux>。2026-11-23 创建，2026-12-12 更新；2 stars、0 forks、0 issue、0 PR；releases 从 `v7.3.5-lemonades.1` 到 `v7.3.5-lemonades.8`（最新 2026-12-12）。最新 release 资产：`boot.img` 33,357,824 B，`dtbo.img` 218 B；GitHub 记录下载数分别 2 和 1（截至调研时）。**没有人复现/讨论的证据。**
- README 声称：“所有 ✅ 项已在真机 OnePlus 9R 验证”：启动 5.6–5.9 s、UFS sysbench 20 GB 306 MiB/s、AMB655X 1080×2400@120Hz + `syna,s3908` + Adreno A650、DP 双屏、USB3 5Gbps + 千兆 LAN、USB-PD 9V/3A、MP2650 充电限制/旁路、温控、双 TFA9874 扬声器、HDMI/DP 音频、Wi-Fi 6/蓝牙、容器、qbootctl A/B 远程切换；SLPI/传感器仍黄。**这些是 C 级自述，无 dmesg/测试日志、无独立复核。**
- 技术事实（可从代码核对的）：
  - 树内是 **15 个主线补丁**，针对 upstream **v7.3.5**（`patches/linux/UPSTREAM`）；`patches/linux/lemonades/0001-...` 添加 `sm8250-oneplus-common.dtsi`（1481 行）与 `sm8250-oneplus-lemonades.dts`（304 行），注释明说 **“based on Nura/postmarketOS 7.2 sm8250-oneplus-common.dtsi”**；其余补丁含 AMB655X 面板、S3908 触控、TFA987x、MP2650、MHI SDX55、DP/HDMI 等。
  - **boot.img v2 参数**（`scripts/build-bootimg.py`）：`--header_version 2 --pagesize 4096 --base 0x00000000 --kernel_offset 0x00008000 --ramdisk_offset 0x01000000 --second_offset 0x00000000 --tags_offset 0x00000100 --dtb_offset 0x01f00000 --os_version 13.0.0 --os_patch_level 2023-04 --kernel Image.gz --ramdisk initrd --dtb sm8250-oneplus-lemonades.dtb`；命令行默认包括 `console=tty0 fbcon=font:TER16x32 clk_ignore_unused pd_ignore_unused modprobe.blacklist=mhi_pci_generic swiotlb=2048 ...`；校验 boot ≤ 96 MiB（README/脚本声称本机 boot 分区 96 MiB）。
  - **空 dtbo**：`write_empty_dtbo()` 生成一个合法 1-entry Android DTBO（页大小 4096，`id=0x164`，`rev=0x20001`，`qcom,msm-id=<0x164 0x10000 0x164 0x20001>`，`qcom,board-id=<0x08 0x00 0x00 0x00>`），`mkdtboimg create` 后得到 **218 B**。README 说必须把目标 slot 的 dtbo 换成它（或全 0），否则 “OnePlus ABL 会把 dtbo 的 vendor overlay 合到主线 DTB 上”（**作者机制说法，缺独立验证**）。安装示例使用 `dtbo_b`、`boot_b`、`--set-active=b` 和 qbootctl（A/B 假设）。
  - **红旗**：README 标题写 “Snapdragon 865 / SM8250”，但 9R 是 SM8250-AC / 870；安装步骤全按 A/B，与本机 LE2100 非 A/B 冲突；宣称的硬件支持范围极广（包括 5G、快充、热控等）却在 19 天内从 0 到 8 个 release，且无日志/第三方复现。不能据此断言是假，但**不能直接当可信事实或照搬**。
- **证据等级**：**C**。“v7.3.5 + Denial Mobile 的 9R 实机运行”目前只有作者自述；本工程可 read-only 地研究它的 DTS/补丁/空 dtbo 思路，但先要独立核对。

### 3.3 muling0721/oneplus_m8250_6.12：明确未上机（D）

- <https://github.com/muling0721/oneplus_m8250_6.12>，2026-12-20；描述：“OnePlus 9R (lemonades/SM8250) mainline Linux 6.12 LTS kernel for Android - cloud build”。GitHub Actions 构建成功，release `v6.12.123-lemonades` 提供 `Image.gz`、`sm8250-oneplus-lemonades.dtb`、`kernel.config`。
- README 自称 `Linux 6.12.123 + OnePlus 9R device patches`（DTS、AMB655X、S3908、Adreno 650、LPASS/WSA/VA、TFA9874、MP2650、SDX55 MHI 等），并说明是为 Android（LineageOS 24.0 / `me-cafebabe-aosp-mainline`）用的 mainline-in-Android 内核，**不是独立 Linux 用户态**。
- **README 明说：“Tested on hardware: no (first automated build pending)”**；未移植项包括 audio/modem/PCIe 等。**D 级：不能当作实机启动证据**。对 DTS 可作第三份交叉参考，但同样不是本机证据。

### 3.4 UniXNU-lemonades：XNU，不是 Linux；无实机成功（D/C）

- <https://github.com/soooink/UniXNU-lemonades>（本地 @ `f980290`）、<https://github.com/soooink/uefi-lemonades>；是 **UniXNU（XNU/iPadOS 用户态）**的 9R 移植，不是 Linux。README 状态清单里，真机 UEFI 菜单/载荷/内核/存储等阶段均为未勾选；开头的警示是“**目前所有内容都尚未在真机上验证**”（尽管 `board.toml` 有 2026-10-25 的 GPT/UFS/内存等测量注释，存在文档不一致）。
- README **声称**：“header v2，无 vendor_boot，ABL 拒绝 `fastboot boot`”，但未给错误输出；且同一 README 又称内容未实机验证。该说法与第 4 节 UT 的一手日志矛盾，不能作为“OnePlus 9R 的 ABL 不支持 fastboot boot”的证据。
- **不是成功主线启动报告**；也没有证据表明 Linux 在此仓库启动。

### 3.5 Ubuntu Touch / Halium 研究（B，针对 LE2101 A/B）

- <https://github.com/gmicroul/op9r-ut-research>，本地 @ `8ebea74`；目标 `OnePlus 9R / LE2101`，不只是主线 Linux；记录了 LE2101 的 vendor/ODM、partition/super 解析、recovery 侧挂载根文件系统与 UT 试探。**未到 UI、未完成 Halium 服务**，不能算“Linux 桌面成功”。
- 它提供了一手 bootloader/分区日志（见第 4 节），其适用对象是 **LE2101、Android 13、slot b**；与本机 LE2100 非 A/B、ColorOS 14 不同，不能直接套用。

### 3.6 其它发行版/项目的 9R 支持

- **Nura（原 postmarketOS）**：无 9R 设备页/DTS/包（见 2.2），不支持。
- **UBports/Ubuntu Touch**：UBports 设备目录 <https://devices.ubuntu-touch.io/> 中未列出 OnePlus 9R/`lemonades`（列出的是 OnePlus 6/6T、Nord 2、Nord N10/N100 等）；检索未发现官方 9R UT 端口，只有上面的社区 Halium 研究。且 UT 依赖 Android 容器/Halium，不是“无 Android 根文件系统”的纯主线方案。
- **Droidian**：设备页为 JS 应用，未能从服务器端清单确认；本次网络/GitHub 搜索未找到 9R 端口。即使有，Droidian 也依赖 Android vendor/Hybris，属于 Android 兼容层路径。
- **Mobian**：Mobian wiki 起始页无 OnePlus 设备/9R 信息；未找到支持证据。
- **NixOS**：没有上游“OnePlus 9R 官方支持设备”清单证据；但 divyam234 的个人 NixOS 配置（3.1）是最具体的 NixOS-on-9R 线索，使用自建 U-Boot + 7.4 fork。
- 其它可能的中文/俄文论坛贴尚未给出可复核的 9R 主线启动证据；本报告不把“XDA 有一贴”类不可核实内容当事实。

---

## 4. Bootloader、启动链、分区、`fastboot boot`：分清 LE2101 A/B 与本机 LE2100 非 A/B

### 4.1 本机 LE2100（已只读确认）与社区 LE2101 的关键差异

依据 [device-evidence.md](device-evidence.md) 的 2026-12-23 只读采集（`docs` 内，原始输出在 `artifacts/device-evidence-20261223-183810/`）：

- LE2100，`ro.boot.prj_version=20828`，`ro.boot.hw_version=13`，ColorOS 14.0.0.605(CN01)，Android 14，内核 `4.19.157-perf+`；bootloader unlocked (`ro.boot.flash.locked=0`、`verifiedbootstate=orange`)。
- **非 A/B**：分区表只见 `boot`、`dtbo`、`recovery`、`super` 等，**没有 `_a/_b` 后缀，也没有 `vendor_boot`**；`ro.boot.slot_suffix` 为空。`ro.boot.dtb_idx=15`、`ro.boot.dtbo_idx=17`。这来自本机实际 getprop/分区名，不应被“8T 家族都 A/B”的社区印象覆盖。
- 原厂 boot：header **v2**，header size 1660，page size 4096；`kernel_size=47,513,616`、`kernel_addr=0x8000`、`ramdisk_size=1,014,759`、`ramdisk_addr=0x01000000`、`tags_addr=0x100`、`second_size=0`、`dtb_size=11,028,247`、`dtb_addr=0x01f00000`、`os_version=0x18000193`、`recovery_dtbo_size=0`。DTB 区 22 个 FDT。
- LE2101 社区（UT 研究，Android 13 SDK33，内核 `4.19.304-perf-g5dea892fe7e4`）：**有 A/B**，当前 slot b；有 `boot_a/b`、`dtbo_a/b`、`recovery_a/b`、`vbmeta_a/b`；**同样没有 vendor_boot**；dtbo 分区 24 MiB（0x1800000）；boot header v2，ramdisk lz4_legacy，DTB 内嵌；`androidboot.project_codename=instantnoodle`（共享平台代号，不是机型错认）、`androidboot.prjname=20828`。见 `op9r-ref-ut-research` 的 `notes/0004`、`0005`、`0006`、`0017` 和 README。
- **结论**：社区中任何 `boot_b` / `dtbo_b` / `--set-active=b` / qbootctl 的操作、任何“必须是 A/B”的先验，**都不适用于本机 LE2100**。本机有单独的 `boot`/`dtbo`/`recovery`；divyam 的 `modem_$slot`、`slot=a` 逻辑也需要改写为无后缀的 `modem`、`bluetooth`、`dsp` 等。**不要把 LE2101 的日志当成 LE2100 的直接证据**；反之亦然，本机是否和 LE2101 有同样的 ABL 限制仍是待验证。

### 4.2 解锁与官方安装路径（A）

LineageOS 官方 9R 安装页（页面生成于 2026-12-22）<https://wiki.lineageos.org/devices/lemonades/install/>：

- 适用型号：**LE2100、LE2101**（要求精确匹配）；固件要求为 **Android 13/14（OxygenOS）** 的最新版本；解锁步骤是开启 OEM unlock 后 `adb -d reboot bootloader` → `fastboot oem unlock`（设备屏幕上的提示需人工确认），**会清空数据**。本机已解锁（不重锁）。
- 该页面列出的安装流程是：`fastboot flash dtbo dtbo.img`、`fastboot flash vbmeta vbmeta.img` → 刷 `recovery.img` → `copy-partitions-20261011-signed.zip` 同步 inactive slot → 在 recovery 中 sideload LineageOS。**未提到 `vendor_boot`，未把 `fastboot boot` 作为安装/启动方式**。这是 Android 官方 ROM 的安装路径，不是主线 Linux 路径；它也不能用来证明 `fastboot boot` 不可用。
- LineageOS 固件更新页 <https://wiki.lineageos.org/devices/lemonades/fw_update/>：要求用 Oxygen Updater 下载 Android 13/14 OxygenOS 全量包、`payload-dumper-go` 解包；并**警告刷错 XBL 会变砖**、A/B 情况要按 DDR 类型选 xbl。本工程绝不应走该页的 XBL/ABL/TZ 等 bootloader 刷写；本机非 A/B，这些命令更不能套用。

### 4.3 `fastboot boot` 证据对照

| 来源 | 设备/固件 | 说法/日志 | 等级 |
| --- | --- | --- | --- |
| UT 研究 `notes/0009-fastboot-boot-succeeded.md` | LE2101，Android 13，slot b，boot header v2；**用户实测** | `fastboot boot .\boot_b.img` 返回 `OKAY`，随后正常启动 Android；之后 `magiskboot` no-op/标记 repack 的 v2 镜像也启动成功（notes/0015、0017） | **B（具体日志）** |
| UT 研究 `notes/0019`、`0020` | 同上 | 改 `/init` 为 wrapper 的试验只进入黑屏，但 fastboot 已返回 `OKAY`；强制重启回 Android，**未刷分区**。作者解释为 userspace/init 问题，不是 ABL 拒绝 | B |
| divyam234 README（dotfiles） | 未注明具体固件/SKU；当前 host 的 U-Boot 启动镜像为 v2 + 1,428,199 B 的 vendor DTBs | “Test the matching image with `fastboot boot` from the unlocked Android bootloader before flashing it permanently.” | B/C（文中建议，无日志） |
| minhtritt1996 README | 未注明型号/固件；v2 boot.img + 218 B empty dtbo | “1. 先 `fastboot boot boot.img` 不写 UFS” 的试用步骤；并偏 A/B | C |
| UniXNU `README.md` / `README.zh-CN.md`；`board.toml:80` | 未说明测试日志；同一 README 宣称全部未实机验证 | “OnePlus 8T-family ABL：header v2，无 vendor_boot，**不接受/拒绝 fastboot boot**”；无错误输出 | C/D，且与 UT 一手日志矛盾 |

**判断（推断，待验证）**：

1. **不能根据 header v2 推断 ABL 拒绝 `fastboot boot`**——UT 的日志正是 header v2 且成功了。UniXNU 的断言没有日志，可靠性低；可能涉及它自己的镜像/载荷/体积/固件差异，不足以作为 9R 的一般结论。
2. 对**本机 LE2100 + ColorOS 14.0.0.605 + 非 A/B**，目前没有直接的 `fastboot boot` 证据。它是低风险的试用方式（不写 UFS），但按工程安全规则仍需用户当次授权；在此之前不要假定它可用或不可用。
3. 即使 `fastboot boot` 可用，它也不能替代“当前槽位/分区大小/boot header v2/DTBO/`os_version`/cmdline 是否匹配”的检查。本机 boot 分区是单个 `boot`，无备槽；任何 flash 试验前必须有回滚镜像（boot/dtbo/recovery/vbmeta 的原厂备份/OTA 哈希）。

### 4.4 空 dtbo 机制与 divyam 的替代路径

**minhtritt 的说法（C）**：OnePlus ABL 会把 `dtbo_<slot>` 分区里的 vendor overlay 叠加到 boot.img 的主线 DTB 上；如果不清掉，ABL 的 overlay 可能破坏主线 DTB（或冲突）。他把整个 dtbo 换成 218 B 的“合法但不包含真实 overlay”的 DTBO（一个带 `qcom,msm-id`/`qcom,board-id` 的 1-entry 表；见 3.2 的生成参数），只对目标 slot 写一次。Nura/alioth 路线也有类似做法（例如 alioth wiki 直接 `fastboot erase dtbo_b`；kebab wiki 要求 `pmbootstrap flasher flash_dtbo`），说明“清空/替换 vendor DTBO”在 SM8250 主线化中是有先例的机制；**但 OnePlus 9R 的具体 ABL 行为、空 DTBO 的 board-id 是否适用于 LE2100 非 A/B/605 固件，尚未验证**。
   - 注意：本机 dtbo 是 25,165,824 B 的单一分区；若走这条路会**改写 dtbo**（虽可从 OTA/备份恢复），属于有风险的启动分区操作，不能在未获授权时“先试试”。
   - 更不能因此认为“官方 dtbo 必须清除”；它同样有读回/备份与恢复步骤。
   - 在 `ro.boot.dtbo_idx=17` 的本机证据下，ABL 确实在本次 boot 中选中了某个 overlay（对应原厂 base DTB 15）。这只能证明“原厂 boot 会合并 overlay”，不能证明“主线的 boot.img 放进 dtbo 也会被同样合并”。

**divyam234 的路径（推断自代码，B）**：不依赖“空 dtbo”。它用 header v2 的 `boot.img` 装载 **U-Boot**，`--dtb vendor-dtbs.bin`（1,428,199 B，ABL 交接用，`qcom,board-id=0x10008` 等），ABL 的 vendor overlay 只作用于“给 U-Boot 的树”；U-Boot 启动 Linux 时用自己读取/加载的 **`qcom/sm8250-oneplus-lemonades.dtb`**（`hardware.deviceTree.name`），从而绕开把 vendor overlay 混入 Linux DTB 的问题。代码注释明确 “U-Boot hands Linux the compiled mainline tree, not a vendor DTBO merge”。**这并不保证其 boot.img 对所有固件/本机型号通用**，但提供了一条不修改 dtbo 的思路。
   - 该 boot.img 的生成参数（`hosts/lemonades/uboot/build.nix`，`imageArgs`）：`--header_version 2 --pagesize 4096 --base 0 --kernel_offset 0x8000 --ramdisk_offset 0x01000000 --tags_offset 0x100 --dtb_offset 0x01f00000 --dtb vendor-dtbs.bin`，kernel 是 `u-boot.bin`，ramdisk 是空的 newc cpio.gz；脚本还断言镜像头版本 2、DTB 大小等。它同样使用 header v2、相同的 `base=0`/offset 布局——说明社区成功线索不是靠“非 v2”，而是靠 v2 内的不同载荷/启动链。

**boot.img v2 参数对照（数值均来自源码/本机 OTA，不是本机运行结果）**

| 字段 | 本机原厂 LE2100 605（A） | minhtritt 打包脚本（C） | divyam U-Boot 打包（B，inferred from code） |
| --- | --- | --- | --- |
| header_version / page_size | 2 / 4096 | 2 / 4096 | 2 / 4096 |
| base | 0 | `0x00000000` | 0 |
| kernel_offset | `0x8000` | `0x8000` | `0x8000` |
| ramdisk_offset | `0x01000000` | `0x01000000` | `0x01000000` |
| second_offset | 0 | 0 | 未传（默认 0） |
| tags_offset | `0x100` | `0x100` | `0x100` |
| dtb_offset | `0x01f00000` | `0x01f00000` | `0x01f00000` |
| kernel | 原厂 47,513,616 B | 编译的 mainline `Image.gz` | `u-boot.bin`（U-Boot 第一级） |
| ramdisk | 原厂 1,014,759 B | 生成的 initramfs | 空 newc cpio.gz |
| dtb | 11,028,247 B（22 个 FDT） | 1 个主线 `sm8250-oneplus-lemonades.dtb` | `vendor-dtbs.bin` 1,428,199 B（ABL 交接用） |
| os_version | `0x18000193` | 13.0.0 / patch 2023-04 | `mkbootimg` 未显式传 `--os_version/--os_patch_level` |
| 大小约束 | 分区大小待 `fastboot getvar` 核对 | 脚本按 96 MiB 校验 boot | 脚本校验 header/dtb 字段；未给 96 MiB 校验 |

> 结论：三个镜像的 **v2 头部布局相同**（都以“`base=0` + 这些 offset”为骨架），差异在 kernel/ramdisk/dtb 载荷与 os_version。这既是 minhtritt/divyam 路线能启动的前提，也提醒我们：**只照抄 v2 参数不保证可启动，载荷、ABL 匹配、dtb/DTBO 关系与分区大小同样要核对**。本机的 stock 参数可作为打包格式基准（来自 device-evidence.md），但不应把“原厂 kernel 载入地址”当作 mainline `Image` 实际运行 VA。

### 4.5 “参数对齐”到本机的差距（必须逐项审计，不是照抄）

| 层面 | 官方 OnePlusOSS（A） | divyam234 7.4（B） | minhtritt v7.3.5（C） | 本机 LE2100 605 / 要求 |
| --- | --- | --- | --- | --- |
| 源码基线 | downstream **4.19.157** u14/op9r；分支 tip 含 LE2101 2401，历史含 LE2100 605 | mainline **7.4 fork**，基于 Nura SM8250 + Kebab common | mainline **7.3.5** + 15 patches，基于 Nura 8T common | 本工程目标 mainline **7.3.10**（team 基准）；不能把任一侧的 pin 当我们的目标 |
| DTS 来源 | `devicetree-4.19/20828`（项目 20828，本机对上） | `sm8250-oneplus-common.dtsi`（8T/Kebab 基础）+ lemonades overlay，commit 自述按 LineageOS 20828 核对 | 同样基于 Nura 8T common，注释明确 “based on Nura/...7.2” | 都要与本机 DTBO 合并 DTS（base[15]+overlay[17]）逐节点对照；**未经本机对照不能启用** |
| 板级差异 | 20828 有自己的 reserved-memory、panel、touch、charger、regulator、GPIO，见本机 debt | CPU/regulator **保留 Nura Kebab 基线**；只声称改了部分（PM8008 I2C2、charging wiring、4-lane DP、VBUS、DSP、MAC 等） | 同 Nura 基线；包含 MP2650、MIPI/面板/触控、TFA 等补丁 | 本机 stock DTB 的 reserved-memory 与上游默认不同（`removed@80b00000` 205 MiB、`cont_splash@9c000000` 35 MiB、`ramoops@b0000000` 等）；**绝不能按 upstream sm8250.dtsi 默认保留区直接启动**。官方 4.19 与主线 binding 的节点差异也要逐项对照 |
| firmware/分区 | 官方 DT 用 downstream 的 firmware 路径/分区 | `firmware.nix` 从本机 slot 的 modem/bluetooth/dsp **只读**挂载；用 `modem_$slot`（A/B） | 文档未展开 firmware 装载；有脚本/readme A/B 安装 | 本机是无后缀分区（modem/bluetooth/dsp），需要改 path；不得写 vendor 分区 |
| boot 规格 | 本机 stock boot header v2/4096/offsets 见 4.1 | v2/4096、base 0、offsets 相同；dtb 是 vendor-dtbs.bin；ramdisk 为空；不设 os_version（args 中未见） | v2/4096、base 0、offsets 相同；dtb 是主线 DTB；os_version 13.0.0/2023-04 | 任何打包都要对比 stock 的 header、大小（boot 分区 96 MiB 的假设待 fastboot getvar 确认）、os_version/dtbo 结构；本机无 vendor_boot |
| 槽位 | 分支针对的是一些 A/B 的 LE2101 固件，也含 LE2100 605 源码 | 按 A/B 写 `modem_$slot`；README 未区分 | 明确按 A/B：`boot_b`、`dtbo_b`、`set_active=b`、qbootctl | **本机 LE2100 非 A/B**：这些命令/路径不能直接用；也不应使用其 A/B 远程切槽补丁 |
| DTBO | 原厂 dtbo 25,165,824 B、`dtbo_idx=17` | 不直接改 dtbo；ABL→U-Boot→主线 DTB 的隔离路线 | 写 218 B 空 dtbo 以阻止 overlay 合并 | 本机 dtbo 只有单个分区；空 dtbo 是否匹配 605/LE2100 未验证，任何写前须备份/授权 |

**一句话**：社区 port 在“9R 主线化”的套路上给了我们现实可行的参考（8T common DTS、U-Boot+extlinux、只读挂载原厂 firmware、mainline DRM），但它们都**没有本机 LE2100/605、非 A/B 的实机证据**。在把任何电压/电流/时钟/GPIO/regulator/PDO/背光值写入本机内核/DTS 前，必须用本机 DTBO 合并结果与官方 20828 源码逐项核对——这项工作的结论可能表明社区 DTS 的 `common` 基线（8T/Kebab）与 9R 存在差异。

---

## 5. 9R 原厂固件可公开下载页面（只列页面与版本，不下载整包）

> 说明：`daxiaamu`（“大侠阿木”）、`onfix` 是第三方整理/镜像页，不是 OnePlus 官网；`daxiaamu` 页内会列出官方 CDN 直链。`LineageOS fw_update` 要求下 OxygenOS 13/14 全量包。**不要在本工程里下载整包**——只做 Range 读取/元数据即可。以下“版本—页面”核对日期为 2026-12-23。

### 5.1 与本机最相关：ColorOS 14 LE2100（CN）

| 版本 | 页面 | 备注 |
| --- | --- | --- |
| **ColorOS 14.0.0.605(CN01) H.28**（本机） | [daxiaamu 605 页](<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/ColorOS%20LE2100_14.0.0.605%28CN01%29%20H.28/>) | 本机精确匹配；[onfix 1047564](https://onfix.cn/rom/1047564) 列出 6.98 GB 线刷包 `LE2100domestic_11_14.0.0.605CN01_2025031203050369.zip`（123 网盘）；与下面的 6.65 GB OTA zip 不是同一类包，勿混。 |
| ColorOS 14.0.0.604(CN01) H.27 / 603 / 602 / 601 / 600 | [daxiaamu 索引页](<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/>) | onfix：[604=1047563](https://onfix.cn/rom/1047563)、[600=1047562](https://onfix.cn/rom/1047562)；索引页还能看到 600 H.23、601 H.24、602 H.25、603 H.26、604 H.27。 |
| ColorOS 13.1.0.186(CN01) F.32 / 13.1.0.181(CN01) F.28 | daxiaamu 索引页 | 官方 t13.1 分支的 13.1 系列；另有 `OFP_ColorOS ...` 线刷包目录。更早 13.0 F.x 亦在索引页。 |

**本机 605 的官方 OTA 直链与元数据**（已在本工程 device-evidence.md 记录，从 daxiaamu 页面给出的官方 CDN 用 Range 校验）：

```text
https://gauss-componentotacostmanual-cn.allawnfs.com/remove-4a397bb9b303cfe4fe5bf0f86369c0c7/component-ota/25/03/17/c1ace47600074fbe9f670f6448b986a7.zip
```

- ZIP64 总长 **6,652,138,764 B**；HTTP 头 `MD5: 1afa7761afc0105533f4afa8e920927e`；`ota-id=LE2100_11.H.28_3280_202503120305`；`post-build=OnePlus/OnePlus9R_CH/OnePlus9R:14/UKQ1.230924.001/R.1cf3047-1-5f78e:user/release-keys`；`post-timestamp=1741712667`；`pre-device=OnePlus9R`；`oplus_project_numbers=20828`；`version_name=LE2100_14.0.0.605(CN01)`。注意这是**官方 CDN 直链**，可能过期；重取时以 daxiaamu 页面/官方 Updater 为准。本工程已按 ZIP 成员 CRC 校验部分成员，但没有下载整包本地复核 MD5。

### 5.2 OxygenOS 14 / 13.1 LE2101（IN/EX）

| 版本 | daxiaamu 页面 | 备注 |
| --- | --- | --- |
| **OxygenOS 14.0.0.2401(EX01) H.31** | [页面](<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/OxygenOS%20LE2101_14.0.0.2401%28EX01%29%20H.31/>) | 官方 u14/op9r 分支 tip 的提交说明正对应 LE2101_14.0.0.2401(EX01) |
| OxygenOS 14.0.0.2301(EX01) H.30 | [页面](<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/OxygenOS%20LE2101_14.0.0.2301%28EX01%29%20H.30/>) | LineageOS device tree 的 `proprietary-files.txt` 头部标注取自 14.0.0.2301；非本机 |
| OxygenOS 14.0.0.600(EX01) H.23 / 601 / 602 / 603 / 604 | [daxiaamu 索引页](<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/>) | 官方 15c107 提交对应 600（LE2100+LE2101）；页名是“氧OS” |
| OxygenOS 13.1.0.581(EX01) F.28 | [页面](<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/%E6%B0%A7OS%20LE2101_13.1.0.581%28EX01%29%20F.28/>) | 官方 t13.1/op9r head 提交对应 |
| OxygenOS 13.1.0.500(EX01) F.26 / 585 / 583 … | daxiaamu 索引页 | 索引页列出 13.1.0.500/581/582/583/585，以及 14.0.0.80/300/301/500 … |

### 5.3 工具/入口

- **Oxygen Updater**：<https://oxygenupdater.com/>（设备列表含 OnePlus 9R，IN，device id 59；`gh` 无法直接给出官方全量包 URL 时用其 app）。LineageOS 官方固件页也推荐它：<https://wiki.lineageos.org/devices/lemonades/fw_update/>。它的非官方 API 文档/元数据工具：<https://github.com/cagedbird-org/oneplus-ota-fetch>（说明 `https://oxygenupdater.com/api/v2.10/` 的 endpoints；2026-12-23 在本环境该 API 返回 403，未取得数据）。
- **LineageOS 的 `payload-dumper-go`**：<https://github.com/ssut/payload-dumper-go/releases>；LineageOS wiki 要求用它解包 OxygenOS 全量包。本工程若需提取 `dtbo.img`/`boot.img`/vendor 固件，应只做只读解包，不要照 LineageOS fw_update 页刷 ABL/TZ/XBL 等。
- 其它第三方列表（仅备查，不优先）：<https://rompalace.com/oneplus/9r-5g/>、<https://flashfilefirmware.com/firmware/oneplus-9r-le2101-firmware-stock-rom/>。它们经常混用 LE2100/LE2101；用前核对型号/版本/SHA。
- 本机 OTA 内已提取过的关键成员（来自 device-evidence.md）：`boot.img` 100,663,296 B SHA-256 `727b4448...c887`；`firmware-update/dtbo.img` 25,165,824 B `f25c385c...70709`；`firmware-update/vbmeta.img` 8,192 B `5b1d1f3f...0b0bf`。这些是原厂文件，不是当前分区读回值。

**关于“为什么只读”：** `dtbo`、`vendor`、`odm`、`modem`、`dsp` 等固件的提取用于 mainline 的 firmware/DTB 对照；刷 `xbl`/`abl`/`tz`/`hyp`/`aop` 等 bootloader 分区不在本任务范围内，且 LineageOS 页面自己警告刷错 XBL 会变砖。本机是 LE2100 非 A/B，LineageOS 的 `--slot=all` 和 DDR 分流步骤不能照搬。

---

## 6. Ubuntu 26.04.1 LTS ARM64 + 最新 Phosh：现状、来源、安装路径

### 6.1 Ubuntu 26.04.1 的事实（A）

- **Ubuntu 26.04.1 LTS（Resolute Raccoon）于 2026-08-27 发布**（ubuntu-announce 邮件，Oliver Reiche，<https://lists.ubuntu.com/archives/ubuntu-announce/2026-August/000326.html>）；`26.04` 是 2026-04 的 LTS 首版，`.1` 是 2026-08-27 的 point release。官方 release notes：<https://documentation.ubuntu.com/release-notes/26.04/1/>；发布日程页显示下次 26.04.2 计划 2027-02-18。LTS 桌面/服务器自首版起 5 年维护。
- **ARM64 镜像**：<https://cdimage.ubuntu.com/ubuntu/releases/26.04.1/release/> 有 `ubuntu-26.04.1-desktop-arm64.iso`、`ubuntu-26.04.1-live-server-arm64.iso`（HEAD 200，目录列表在 12-23 已包含）；`releases.ubuntu.com/26.04.1/` 的页面只列 amd64 文件，但 cdimage 上有 arm64。
- **Ubuntu Base（给手机 rootfs 用）**：<https://cdimage.ubuntu.com/ubuntu-base/releases/26.04.1/release/> 同时提供 `ubuntu-base-26.04-base-arm64.tar.gz` 与 `ubuntu-base-26.04.1-base-arm64.tar.gz`（后者 SHA256 `5a1906794ced63a71a8119c3f211ef5f0bbe0a243001b4bbd41fdf80c5b219fd`，来自该目录 `SHA256SUMS`）。这是无安装器的最小根文件系统，需在 aarch64 环境用 `chroot`/`qemu-user-static` 或 `mmdebstrap` 安装后再写入 UFS。
- **ARM64 Desktop ISO 的定位**：Ubuntu 26.04 release notes 说 “New ARM64 Desktop image” 自 25.04 起提供，面向 VMs、ACPI+EFI 平台、Snapdragon WoA 设备；**它不是给手机 UFS 的安装镜像**，没有 9R 的 DTB/闪存/U-Boot 配置。9R 只能拿通用 `Ubuntu Base arm64`（或约等于自建 rootfs）配合我们的内核/U-Boot。这属于推断/工程事实（A/B）。
- Ubuntu 26.04 的 GNOME 50、Wayland-only（官方 release notes）；对 Phosh 无直接影响（Phosh 自带 phoc/自己的 session），但不能直接引用 GNOME 桌面 ISO 的安装流程到手机。

### 6.2 Phosh：最新稳定版与 Ubuntu 26.04 实际能装到的版本

- **最新稳定版：Phosh 0.59.0，发布于 2026-11-15**（官方 release：<https://phosh.mobi/releases/rel-0.59.0/>，列出 phosh 0.59.0、phoc 0.59.0、stevia 0.59.0 等）；此前 0.58.0（2026-10-04）、0.57.0（2026-08-19）、0.56.0（2026-07-05）、0.55.0（2026-05-17）、0.54.0（2026-04-05）。官方 Releases 页：<https://phosh.mobi/releases/>。Phosh 是 **Wayland shell**，配套合成器是 **phoc（wlroots based）**，不是发行版/rootfs。
- **Ubuntu 26.04（resolute）官方存档的版本（2026-12-23 查 packages.ubuntu.com，universe）**：
  - `phosh` **0.54.0-1**（<https://packages.ubuntu.com/resolute/phosh>）
  - `phoc` **0.54.0-1**（<https://packages.ubuntu.com/resolute/phoc>）
  - `phosh-mobile-settings` **0.53.0-2**（<https://packages.ubuntu.com/resolute/phosh-mobile-settings>）
  - `phosh-core` 是 meta 包（版本 52，来自 `meta-phosh`，<https://packages.ubuntu.com/resolute/phosh-core>）；`libwlroots-0.19` 0.19.2-1、`libgmobile0` 0.6.0-1 也在 26.04 存档中。
  - **结论**：只用 Ubuntu 26.04.1 官方 archive，得到的是 **Phosh 0.54.0**，不是 0.59.0。截至 2026-12-23 没有看到 Ubuntu 26.04 仓库把 Phosh 升到 0.59 的包；26.04.1 也不会改变这一点（它是一个 point release）。
- **Debian 侧**：Debian sid 现有的 phosh 是 **0.59.0-1**（<https://packages.debian.org/sid/phosh>）；Phosh 团队自己的 APT 仓库在 <https://deb.phosh.mobi/>，其 `nightly/dists/` 只有 `trixie-nightly` 与 `forky-nightly`（Debian 13/14 的 nightly，**不是 Ubuntu 的 stable 仓**；<https://deb.phosh.mobi/nightly/dists/>）。没有发现 Phosh 官方的 Ubuntu 26.04 稳定 APT 源/PPA。
- **“在 Ubuntu 26.04.1 上要 0.59”的可选途径**：(a) 接受 Ubuntu archive 的 0.54.0 先跑起 UI；(b) 从源码按官方 release tarball 构建 phosh/phoc 及相关组件（需要对应 GTK/libadwaita/gmobile/wlroots 等构建依赖，**未在 26.04 上验证**，且自行管理的 ABI 风险）；(c) 用 Debian sid/trixie 的 rootfs 装 0.59（那就不是 Ubuntu 26.04.1）；(d) 混合 Debian/Phosh nightly 包进 Ubuntu——不推荐的受支持路径。**没有“Ubuntu 26.04.1 官方直接装 0.59”的现成答案。**

### 6.3 在 9R 上装 Phosh 需要什么（Wayland/DRM 门槛）

- Phosh 官方 README 说它是 “A pure Wayland shell for mobile devices”，phoc 是 “wlroots based Phone compositor”。phoc 的 DRM 后端需要内核的 **DRM/KMS** 设备（以及可用的显示驱动和面板），并且通常需要 **GBM/EGL/GLES**（Mesa freedreno 给 Adreno 650）、libinput、libseat/systemd-logind 等。**只有 `/dev/fb0` 的 simple-framebuffer 不够**：Phosh/phoc 不能把 simplefb 当 Wayland DRM 输出来启动。因此在 9R 上，顺序必须是：
  1. 主线内核（本工程目标 7.3.10）能启动、UFS/console 可用；
  2. 显示子系统（DPU/DSI、Samsung AMB655X 面板驱动、regulator/PHY/时钟）与触控（Synaptics S3908）在**本机**工作，提供 `/dev/dri/card*`；
  3. 再把 Ubuntu Base 26.04.1 arm64 rootfs + Phosh 装上去。**目前本工程这两步都还没做**；divyam 的 7.4 kernel 有 `panel-samsung-amb655x`、`msm`、DP 相关大量提交，只说明有可行方向，不是本机验证。
- 安装层面（如果 DRM/显示已有）：Ubuntu 文档/包页显示 `phosh` 包提供 `/usr/bin/phosh-session`、`/usr/share/wayland-sessions/phosh.desktop` 与 `/usr/libexec/phosh`（<https://packages.ubuntu.com/resolute/all/phosh/filelist>）。因此流程是：`Ubuntu Base arm64` 解到 ext4 root → `apt update` 并启用 `universe` → 安装 `phosh-core`（会带 phosh/phoc 等；0.54）与 `phosh-mobile-settings` → 用 Wayland 可用的 greet/logn 管理器或 systemd 图形目标启动 Phosh 会话。**这是包级方案，不是本机已验证步骤**；具体 systemd/greeter 配置要看 rootfs 实际。
- Phosh 最新 0.59.0 的 release notes 提到的变化（PIN 长度、快捷设置、快速截图/SSH、相机指示、gsettings `mobi.phosh` 域等）只是功能变化，不是 9R 兼容性保证。
- 作为对比，divyam234 当前的 NixOS 手机用的是 **Denial**（mobile profile），不是 Phosh；README 中的 “Phosh” 是文档与配置不一致（见 3.1）。所以 **目前没有找到 9R 上 Phosh 实机运行的公开证据**。

### 6.4 无 Android 根文件系统的可行方案对照

| 方案 | 现状 | 对 9R 的可行性/结论 |
| --- | --- | --- |
| **Ubuntu Base 26.04.1 arm64 + 自编内核/U-Boot** | 官方 rootfs 存在；Phosh 0.54 在 universe；0.59 需自行源码构建 | **本工程目标方案**：不依赖 Android 用户态；rootfs 可放 userdata（类似 divyam）或自己的分区，前提是本机引导链/DRM/触控审计通过。缺少现成的 9R 设备包，需自己布线/包固件。 |
| NixOS（divyam234 配置） | 一个强有力的个人实机移植线索；7.4 内核 + 自建 U-Boot + extlinux + 只读 vendor firmware；README 说 Phosh，实际 Denial | 可借它的 boot/U-Boot/rootfs 结构做法；**不是 Phosh 成功证据**，且按 A/B 写。不能直接搬其 DTS 数值。 |
| Nura（原 postmarketOS） | 无 9R device/DTS（2.2）；相邻 8T 可用 | 不可直接 `pmbootstrap init` 选 9R；只能看 8T/common DTS 和驱动。 |
| Ubuntu Touch / Halium | 无官方 9R 端口；gmicroul 只有 LE2101 试探，未到 UI；依赖 Android vendor 容器 | 不适合“无 Android 根文件系统”目标；其快速启动日志可参考。 |
| Droidian | Hybris/Android vendor 依赖；本次未找到 9R 端口 | 不符合“纯主线无 Android”目标。 |
| Mobian | Debian 移动项目；未找到 9R 支持 | 无 9R 设备证据。 |
| Debian sid/unstable（非 Ubuntu） | 有 Phosh 0.59.0；无 9R 设备支持 | 若接受 Debian 根文件系统，可拿 0.59；但用户目标是 Ubuntu 26.04.1。 |

> “无 Android rootfs” ≠ 不使用原厂固件。9R 的 modem/DSP/蓝牙/Wi‑Fi/GPU zap/触控/面板等 blob 仍要从本机原厂固件分区**只读**加载（divyam 的 firmware.nix 即此思路）；但不需要 Android 的 `/system` 或框架。不要把“rootfs 无 Android”理解成“可以不要原厂 vendor firmware”。

---

## 7. 我建议本工程立即做的只读核对（不写手机）

1. **先读 divyam234 的两个仓库**（不写入参考目录）：`divyam234/linux` 的 `arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dts` + `sm8250-oneplus-common.dtsi`（commit `8a38884` 与 head `2524256...`），以及 `divyam234/dotfiles` 的 `hosts/lemonades/*`。逐节点对照本机 `artifacts/stock-14.0.0.605/dtb/merged-15-17.dts`：reserved-memory、regulators、GPIO、PMIC、面板/触控/充电/电源、firmware 名称；**发现差异就保留本机值或禁用该驱动，绝不把 8T 基线当 9R 值**。
2. **把 minhtritt 的 15 个 7.3.5 补丁当第三份参考**，重点看 DTS 与 Nura common 的 diff、TFA987x/MP2650/SDX55、空 dtbo 生成手段；它的“全部已验证”只能当待证实线索。不要使用它的 A/B 安装步骤或 qbootctl 补丁。
3. **A/B 相关的一切命令必须先消掉**：本机没有 `boot_b`/`dtbo_b`/`slot_suffix`。divyam 的 `firmware.nix` 要改成无后缀 `modem`/`bluetooth`/`dsp`；`hardware.deviceTree.name`、extlinux、U-Boot 镜像也需针对 LE2100 604/605 重新确认。
4. **boot 参数/打包**：先以本机 stock `boot.img` 的 4.1 参数作为格式基准（v2/4096/base 0/offsets、no vendor_boot），然后再做最小 mainline 镜像；任何 `dtbo` 清空/覆盖（minhtritt 218 B 空 DTBO）都只是未验证方案，需单独安全审计、备份、用户授权；divyam 的 U-Boot 隔离思路值得优先评估，但它同样要针对本机型号/固件重新验证。
5. **`fastboot boot` 结论**：现有最强证据（LE2101 Android 13 UT 日志）支持它在该设备可用；UniXNU 的拒绝说法无日志且有内部矛盾。**本机 LE2100 尚待有授权的实测**；在没测之前，不要以“ABL 一定拒绝/一定接受”为前提设计不可逆操作。
6. **Ubuntu/Phosh**：先把 26.04.1 的 `ubuntu-base-26.04.1-base-arm64.tar.gz` 与官方 `phosh 0.54.0` 包作为第一阶段；Phosh 0.59.0 是更晚的 upstream 版本，当前只能“源码构建”或换 Debian，先不要阻塞在内核/显示 bring-up 之前。Phosh 必须等 DRM/KMS（msm+panel）和触控可用后再试。

---

## 8. 主要来源索引（全部为 2026-12-23 访问）

**OnePlus 官方源码**
- 内核：<https://github.com/OnePlusOSS/android_kernel_oneplus_sm8250>（分支 `oneplus/sm8250_u_14.0.0_op9r`，head `b339700f85cb`；`oneplus/sm8250_t_13.1_op9r`，`c08a8d16409f`；`oneplus/sm8250_t_13.0.0_op9r`，`601d39916105`；`oneplus/SM8250_R_11.0_9R`，`d0ac9ad79563`）
- 设备树/模块：<https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8250>（`oneplus/sm8250_u_14.0.0_op9r` @ `aa8395c52848`；20828 目录）

**主线/社区**
- 上游 v7.3.10：本地 `D:\GitHub\linux-7.3` @ `ea5adf2e9e93`；<https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/tree/arch/arm64/boot/dts/qcom?h=v7.3.10>
- Nura 更名：<https://gitlab.nura.eco/nura/nura.eco/-/raw/1715c1e5ed2bc89e2bb63a5a61b21ca057959ffe/content/blog/2026-09-27-nura-rename.md>；SM8250 树：<https://gitlab.nura.eco/soc/qualcomm-sm8250/linux>
- wiki：<https://wiki.nura.eco/wiki/OnePlus_8T_(oneplus-kebab)>；<https://wiki.nura.eco/wiki/Xiaomi_POCO_F3_(xiaomi-alioth)>；<https://wiki.nura.eco/wiki/Xiaomi_Mi_10_(xiaomi-umi)>；<https://wiki.nura.eco/wiki/Lenovo_Legion_Y700>；<https://wiki.nura.eco/wiki/Qualcomm_Snapdragon_865/865%2B/870_(SM8250)>
- LKML v6 OnePlus 8T：<https://lkml.iu.edu/hypermail/linux/kernel/2611.2/15989.html>（thread 15986）

**9R 主线线索**
- divyam234：<https://github.com/divyam234/dotfiles>（`hosts/lemonades/`，HEAD `ac4762c407a06752ce3a551afda07bc4f210887a`；首个 host commit `035b3cc9bbc513aa0116c63d9ec5b51fc32f7dc2`；`hosts/lemonades/desktop.nix`、`kernel/source.nix`、`uboot/build.nix`、`firmware.nix`、`storage.nix`）；<https://github.com/divyam234/linux>（分支 `7.4`，HEAD `2524256956709defc6a8888a268c450ff77eb3dd`；DTS 提交 `8a38884da0babc0a4965bb9411e9165509e26627`）
- minhtritt1996：<https://github.com/minhtritt1996/lemonades-linux>（v7.3.5，release `v7.3.5-lemonades.8`，`scripts/build-bootimg.py`）
- muling0721：<https://github.com/muling0721/oneplus_m8250_6.12>（v6.12.123 构建；README “Tested on hardware: no”）
- UniXNU：<https://github.com/soooink/UniXNU-lemonades>；<https://github.com/soooink/uefi-lemonades>
- UT/Halium：<https://github.com/gmicroul/op9r-ut-research>；本地 `op9r-ref-ut-research` @ `8ebea74`
- UBports 设备目录：<https://devices.ubuntu-touch.io/>

**Android 内核/设备树**
- LineageOS：<https://github.com/LineageOS/android_kernel_oneplus_sm8250>；<https://github.com/LineageOS/android_device_oneplus_lemonades>；<https://wiki.lineageos.org/devices/lemonades/install/>；<https://wiki.lineageos.org/devices/lemonades/fw_update/>
- crDroid：<https://github.com/crdroidandroid/android_kernel_oneplus_sm8250>；<https://github.com/crdroidandroid/android_device_oneplus_lemonades>
- toraidl：<https://github.com/toraidl/android_kernel_oneplus_sm8250>
- oneplus-sm8250-dev：<https://github.com/oneplus-sm8250-dev/kernel_oneplus_sm8250>
- myzanori：<https://github.com/myzanori/Mystic-Kernel>

**Ubuntu 26.04.1 / Phosh**
- Ubuntu 26.04.1 公告：<https://lists.ubuntu.com/archives/ubuntu-announce/2026-August/000326.html>；release notes <https://documentation.ubuntu.com/release-notes/26.04/1/>；ARM64 镜像 <https://cdimage.ubuntu.com/ubuntu/releases/26.04.1/release/>；Ubuntu Base <https://cdimage.ubuntu.com/ubuntu-base/releases/26.04.1/release/>；<https://documentation.ubuntu.com/release-notes/26.04/summary-for-lts-users/>
- Phosh 0.59.0：<https://phosh.mobi/releases/rel-0.59.0/>；Releases 列表 <https://phosh.mobi/releases/>；phosh / phoc GitLab：<https://gitlab.gnome.org/World/Phosh/phosh>、<https://gitlab.gnome.org/World/Phosh/phoc>
- Ubuntu 包页：<https://packages.ubuntu.com/resolute/phosh>（0.54.0-1）、<https://packages.ubuntu.com/resolute/phoc>（0.54.0-1）、<https://packages.ubuntu.com/resolute/phosh-mobile-settings>（0.53.0-2）、<https://packages.ubuntu.com/resolute/phosh-core>（meta 52）、<https://packages.ubuntu.com/resolute/all/phosh/filelist>
- Debian sid：<https://packages.debian.org/sid/phosh>（0.59.0-1）；Phosh deb 仓：<https://deb.phosh.mobi/>（nightly：trixie/forky）

**固件**
- daxiaamu 一加 9R 索引：<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/>；605 页：<https://yun.daxiaamu.com/OnePlus_Roms/%E4%B8%80%E5%8A%A09R/ColorOS%20LE2100_14.0.0.605%28CN01%29%20H.28/>
- onfix 605：<https://onfix.cn/rom/1047564>（600：1047562，604：1047563）
- Oxygen Updater：<https://oxygenupdater.com/>；oneplus-ota-fetch：<https://github.com/cagedbird-org/oneplus-ota-fetch>；payload-dumper-go：<https://github.com/ssut/payload-dumper-go/releases>

---

## 附：主要事实/推断/待验证清单

**事实（A/B 级，有可核查来源）**
- OnePlusOSS 公开了 9R 的多个 kernel 分支与 modules/devicetree `op9r` 分支，u14 分支到 2026-08-11 仍同步；无 tag。官方内核是统一 kona 4.19.157；9R 的项目号是 20828，设备树在 `devicetree-4.19/20828`。
- 本机 LE2100 是**非 A/B**；LE2101 研究样本是 A/B；两者都无 `vendor_boot`；本机 stock boot 是 header v2、4096、dtb@0x1f00000。
- UT 研究在 LE2101/Android 13 上记录到 stock `boot_b.img` 与 magiskboot 重打包镜像 `fastboot boot` 成功；UniXNU 的“ABL 拒绝”说法无日志且自述未实机验证。
- Ubuntu 26.04.1 于 2026-08-27 发布；Phosh 最新稳定 0.59.0（2026-11-15）；Ubuntu 26.04 存档是 Phosh 0.54.0-1；Phosh 官方 APT 仓仅 Debian nightly（trixie/forky）。
- Nura 无 9R 设备/DTS；其 SM8250 树有 OnePlus 8T/8 Pro，均不是 9R。8T 上游化到 LKML v6（2026-11-20）但不在 v7.3.10。

**推断（有依据但未在本机验证）**
- 社区空 dtbo 的动机（ABL 合并 vendor overlay 会干扰主线 DTB）在机制上成立且 alioth/kebab 有类似做法；但 9R 的 LE2100 非 A/B + 605 是否适用未知。
- divyam 的 U-Boot 路线把 vendor DTBO 影响限制在 ABL→U-Boot 阶段，Linux 使用独立主线 DTB；从其代码注释可推断，未在本机验证。
- 在没有 msm DRM/KMS 和面板驱动之前，Phosh/phoc 无法用 simplefb 启动；显示/触控是 Phosh 的硬前置。

**待验证（不要写成事实）**
- divyam 的 9R 是否真机跑通（作者自述；无日志/独立复现；README 的 Phosh 与 config 的 Denial 不一致）；其具体 SKU/固件/是否 A/B 未知。
- minhtritt 的任何“全部硬件已验证”声明；其 A/B 说明与本机非 A/B 不符。
- 本机 LE2100 上 `fastboot boot` 是否可用（社区证据来自 LE2101；必须另行授权测试）。
- 社区 7.3.5/7.4 DTS 中每一个板级值是否与本机 605 的原厂 DTBO/20828 官方源码一致。
- 在 Ubuntu 26.04.1 上从源码构建 Phosh 0.59 的可行性（依赖/ABI 未验证）；官方 Ubuntu archive 的 0.54.0 是否可直接与我们的 7.3.10 内核/U-Boot 配合（未验证）。
