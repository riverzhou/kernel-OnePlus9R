# K40S（munch）参考工程调研：面向 OnePlus 9R（lemonades）主线移植

- 日期：2026-12-23（Asia/Shanghai）。
- 范围：只读审阅 `D:\GitHub\K40S` 的文档、DTS、config fragment、脚本与补丁；只读进入 WSL
  `/home/river/k40s/linux-7.3.10` 核对源码位置、文件名与构建输出。**没有构建、没有运行内核、
  没有对手机执行任何命令、没有改 K40S/Y700 参考目录。**
- 本文是 **munch 参考工程调研**，不是 OnePlus 9R 的硬件参数表。K40S 的所有成功只证明它自己
  的板级组合；`docs/safety.md` 的证据顺序与“未经本机证据不得写硬件参数”仍是最高限制。
  下文的“可复用”仅指工程方法、软件结构和已标明可审查的公共驱动代码；**任何电压、电流、
  时钟/PLL、GPIO 有效电平、复位时序、PDO/VBUS、背光、热或校准数值都不能从 munch 照搬。**

## 0. 结论速览

1. K40S 是与 9R 同 SoC（SM8250-AC）的**已实机运行参考**：Linux 7.3.10 + 显示/触控/GPU/音频/
   WiFi/BT/USB/保守充电/s2idle 都有实机证据；但 modem、相机、67W 快充、SLPI 传感器、模拟
   耳机与 hibernation 尚无可用的 mainline 实现（[playbook §0–1](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L17-L92)）。
2. **K40S 仓库本身不含 Linux 源码。** 实际 7.3.10 源码在 WSL 的
   `/home/river/k40s/linux-7.3.10`，可只读访问；它是无 `.git` 元数据的 7.3.10 工作树，
   含 munch 的 DTS/驱动与构建输出。本机 Windows 的 `D:\GitHub\linux-7.3.10` 已不存在，
   现在只有被 Y700 使用且有改动的 `D:\GitHub\linux-7.3`，不能拿去做 9R 的基线（§1.2）。
3. K40S 相对上游 **v7.3.10 只有 13 个 munch 提交**（[patches/munch-7.3.10-v101.patch](../../K40S/patches/munch-7.3.10-v101.patch)）；
   大部分 SM8250 公共 IP 驱动直接用 upstream 7.3.10。9R 应以同一上游 tag 建独立分支，
   只做本机需要的最小 DTS/驱动差异，而不是复制 1559 行的 munch DTS（§1.3、§3）。
4. 可迁移的核心是**证据顺序与阶段门槛**：本机原厂 DTBO/base DTB/vendor 是权威；先建立
   “最小可观察、可回退”的系统，一次改一个变量；`rc=0`、probe 成功、`systemd running`
   和 dmesg 清零都不等于功能或安全验收（§2）。
5. 启动镜像是 Android **header v3 的 boot + vendor_boot 分开打包**：K40S 的 `boot` 放
   Image 和一份 initramfs，`vendor_boot` 放 DTB、vendor_cmdline 和 vendor_ramdisk，并清空
   `dtbo_a`（[package_munch_v3_slot_a.sh](../../K40S/scripts/package_munch_v3_slot_a.sh)）。
   这套分布与参数是 munch 的实测选择，**9R 必须先解包自己的原厂 boot/vendor_boot/DTBO 再决定**（§4）。
6. `scripts/wrap_munch_image.py` 的 **0x180000 前置跳板是 munch ABL 实测加载地址
   `0xa0080000` 的专用修正**；虽然“先量出 9R 的加载基址再决定是否包装”的方法可复用，常量
   绝不能照抄（§4.3）。
7. K40S 的配置有三条硬约束可当作 9R 的**检查项**（不是直接复制值）：
   `CONFIG_QCOM_Q6V5_PAS=y` 必须内建、`CONFIG_SND_SOC_LPASS_VA_MACRO=y` 的 VA Macro
   必须保留、模块树与 `DEBUG_INFO_BTF` 必须和内核对配；`CONFIG_CHARGER_QCOM_SMB2=y`
   同时承载 SMB5 路径，名字不能望文生义（§5、§8）。
8. K40S 踩过并已给证据的危险/误判：vddio 范围只写 1800–1880mV 导致实际只有 1.8V；
   把原厂 12.4A 上限当工作点；强开原厂已 disabled 的 QMP USB3/DP 后黑屏/失联；
   改显示参数或拉高背光掩盖 command-mode 亮度闪；把 `=m` 但没有安装模块当成“驱动不存在”；
   用 kexec/`fastboot boot` 当最终验证（§8、§5）。
9. 对 9R 的 bring-up 建议要按本工程 `docs/safety.md` **比 K40S 更保守**：先只读取证和独立
   7.3.10 构建 → 最小 headless（UFS/串口/已有 USB 控制器）→ rootfs → 经本机 DTBO 审计后
   再显示/触控 → WiFi/BT 与 USB host → 音频/电源遥测；初始阶段充电写路径、显示面板参数、
   功放、OTG 提流、QMP/DP、相机、modem 都保持不动（§7）。
10. 9R 目前最缺的不是驱动代码，而是**本机证据**：当前槽 DTBO 全部 entry、vendor_boot
    base DTB、boot header、官方 `op9r` 源码/配置的版本对应、vendor/odm 的配置与模组清单
    （§9）。在这些齐备前，K40S 的具体数值不能进入 9R 镜像。

---

## 1. 已读材料与 Linux 7.3.10 源码位置核查

### 1.1 K40S 仓库与核心文档

仓库 `D:\GitHub\K40S`（Git Bash `/d/GitHub/K40S`）是文档/脚本/DTS 快照/配置/补丁仓库；
内核历史与 tag 在其 GitHub 的 `k40s-munch-7.3` 分支（README 所记为最终导出 HEAD
`7fa3c4055`、tag `v7.3.10-munch-v101`，原始提交 HEAD 在 WSL 工作树对应的历史为
`114b8bacf0bf`；[README.md](../../K40S/README.md#L56-L60)、[AGENTS.md](../../K40S/AGENTS.md#L26-L48)）。

| 本地绝对路径 | 内容 / 为什么重要 |
| --- | --- |
| `D:\GitHub\K40S\README.md` | 最终状态、构建命令、部署与验证摘要；[§部署](../../K40S/README.md#L72-L97) |
| `D:\GitHub\K40S\AGENTS.md` | 当前状态 + 硬件写作安全边界 + 参考源码清单；[安全原则](../../K40S/AGENTS.md#L73-L79) |
| `D:\GitHub\K40S\docs\snapdragon870-porting-playbook-2026-12-22.md` | **方法论主入口**：20 原则、Gate、证据顺序、失败索引、检查表 |
| `D:\GitHub\K40S\docs\kernel-port.md` | 早期 7.3.10 基线、DTS 两处 7.3.10 适配、header v3、slot a、RNDIS 历史 |
| `D:\GitHub\K40S\docs\display-hardware-param-audit.md` | vddio/时序/时钟/GPIO 的逐项原厂审计方法（munch L11R） |
| `D:\GitHub\K40S\docs\hardware-preflight-2026-12-22.md` | 7 项硬件只读调研总表、依赖顺序、安全边界 |
| `D:\GitHub\K40S\docs\lean-kernel-sleep-initramfs-2026-12-22.md` | lean config、dmesg 清零、Image 对齐、slim initramfs、A/B `qbootctl` |
| `D:\GitHub\K40S\docs\reference-kernels.md` | 参考仓库/固定 commit/为何不能互当硬件证据 |
| `D:\GitHub\K40S\docs\audio-*.md`、`bluetooth-wifi-battery-desktop-*.md`、`enhancement-round-status.md` | 各外设实机结果与失败经过（本文只摘与移植方法相关结论） |
| `D:\GitHub\K40S\patches\README.md`、`patches\munch-7.3.10-v101.patch` | 13 个提交的完整 diff（相对 v7.3.10） |
| `D:\GitHub\K40S\kernel\dts\sm8250-xiaomi-munch.dts` | 最终 1559 行 munch DTS 快照 |
| `D:\GitHub\K40S\kernel\configs\` | `k40s-munch-7.3-enhance.config`、`k40s-lean.fragment`、最终 `k40s-munch-7.3.effective.config` |
| `D:\GitHub\K40S\scripts\` | 构建、同步、lean 化、initramfs、对齐包装、header v3 打包脚本 |
| `D:\GitHub\K40S\kernel\initramfs\k40s-disk-init` | 最终 slim init（BusyBox + ADSP 固件 + RNDIS/ACM + switch_root） |

`artifacts/`、`downloads/` 是本地 gitignore 的大产物，GitHub 上只有放行的小文本；本次核对到
`artifacts/enhancement-round/slot-a-lean-wrapped/`、`artifacts/enhancement-round/build-lean-test/Image`、
`artifacts/rootfs/k40s-initramfs-slim.cpio.gz` 等在本地存在（不是本次重新生成）。

### 1.2 Linux 7.3.10 源码：在 WSL，不在 `D:\GitHub\K40S`

- **`D:\GitHub\K40S` 里没有内核 C 源码树或 `.git` 内核历史**；只有 DTS 快照、config、initramfs
  init、脚本和 patch。
- **可访问的源码树：`/home/river/k40s/linux-7.3.10`（WSL 发行版 `Ubuntu-26.04`）**，本次用
  `wsl.exe -d Ubuntu-26.04 -- bash -s` 只读查询：
  - `Makefile` 为 `VERSION = 7`、`PATCHLEVEL = 3`、`SUBLEVEL = 10`。
  - `arch/arm64/boot/dts/qcom/sm8250-xiaomi-munch.dts` 存在（35,400 B 的 CRLF 文件）；
    去掉 `\r` 后与仓库 `kernel/dts/sm8250-xiaomi-munch.dts` **逐行一致（1559 行）**。
  - `arch/arm64/boot/dts/qcom/Makefile:477-478` 有
    `dtb-$(CONFIG_ARCH_QCOM) += sm8250-xiaomi-munch.dtb` 与
    `DTC_FLAGS_sm8250-xiaomi-munch := -@`。
  - 已出现 munch 专有驱动：`drivers/gpu/drm/panel/panel-xiaomi-munch-l11r.c`（连同
    `munch-l11r-init.h`、`munch-l11r-120.h`）、`drivers/input/touchscreen/munch-ft3658u.c`
    （连同 `munch-touch-protocol.h`）、`sound/soc/codecs/tfa9873.c`、`drivers/power/supply/qcom_smbx.c`；
    panel/touch 的 `Makefile`/`Kconfig` 都有对应项。
  - **该 WSL 树没有 `.git`**（`git rev-parse` 报 not a git repository），无法直接证明整棵树
    等于这 13 个 patch 的逐字节应用结果；提交级证据以仓库 `patches/munch-7.3.10-v101.patch`
    为准。树中可见的 munch 专属驱动/文件与 patch 对应，DTS 与仓库 LF 快照一致。
  - 树顶层**没有 `.config`**，`arch/arm64/configs/` 里**没有 munch defconfig**；K40S 不是用
    `make xxx_defconfig`，而是把配置放在仓库 `kernel/configs/`，构建时用 `O=` 输出目录
    `cp base .config` → 追加 fragment → `olddefconfig`（[build_munch_kernel.sh](../../K40S/scripts/build_munch_kernel.sh)）。
  - WSL 的 O= 构建输出目录（只读列举）：

    | 路径 | 观测到的值 |
    | --- | --- |
    | `/home/river/k40s/out/linux-7.3.10-munch-refcfg/` | 早期实机成功配置；`.config` 248,327 B，`CONFIG_LOCALVERSION="-munch-ubuntu"`，`Image` 45,003,264 B |
    | `/home/river/k40s/out/linux-7.3.10-munch-enhance/` | 最终 #94→lean 使用的 enhanced 输出；`.config` 228,634 B，**与仓库 `kernel/configs/k40s-munch-7.3.effective.config` 字节一致（md5 `65891356ae7c1f2993470199b08bd73d`）**；`CONFIG_LOCALVERSION="-munch-ubuntu-lean"`；`arch/arm64/boot/Image` **42,178,568 B**，`arch/arm64/boot/dts/qcom/sm8250-xiaomi-munch.dtb` **179,491 B**；`include/config/kernel.release` = `7.3.10-munch-ubuntu-lean` |
    | `/home/river/k40s/out/linux-7.3.10-munch/` | 首版 Nura 起点构建；`.config` 256,545 B，`CONFIG_LOCALVERSION="-munch-ubuntu"`，未作为最终 bring-up 配置 |
    | `/home/river/k40s/pre-lean.config`、`modules-install/`、`modules-install-lean-test/` | lean 前配置与模块安装阶段产物 |

  - 编译器元数据显示 `CONFIG_CC_IS_CLANG=y`、`CONFIG_LD_IS_LLD=y`、
    `CONFIG_CC_VERSION_TEXT="Ubuntu clang version 23.1.8 ..."`；最终有效配置的统计是
    `=y` 1806、`=m` 309、未设置符号 4320（[lean doc §3](../../K40S/docs/lean-kernel-sleep-initramfs-2026-12-22.md#L62-L74)）。
- **Windows 侧**：`D:\GitHub\linux-7.3.10` 已不存在；只有 `D:\GitHub\linux-7.3`（本工程
  `status.md` 记录它当前检出 Y700 分支且有工作树改动，**不可复用/覆盖**）。K40S 文档中旧的
  `D:\GitHub\linux-7.3.10` 路径是历史记录，不是当前可用位置。

### 1.3 13 个 munch 提交（按 patch 顺序）

完整 diff 见 [patches/munch-7.3.10-v101.patch](../../K40S/patches/munch-7.3.10-v101.patch)（约 194 KB）；
GitHub 导出历史的 SHA 与下面原始 SHA 不同，但提交内容和 tree 可对照 README/patches README。

| # | 原始 commit | 主题 | 与 9R 的关系 |
|---|---|---|---|
| 01 | `b6645f584039` | arm64: dts: qcom: add initial Redmi K40S (munch) | **munch DTS**；只可作为结构参考 |
| 02 | `eb3bf3341161` | munch: add L11R panel and USB host | L11R panel 驱动/头文件、fbcon 默认关光标闪、USB host；**板级专用** |
| 03 | `b5a2542b8277` | munch: record stock USB2-only and FSA | DTS 注释/删除错误 FSA 节点；**munch 的 USB2-only 证据** |
| 04 | `49f7dfb19d42` | munch: set verified PM8150B OTG current limit to 3A | 把 `pm8150b_vbus` 500mA 提到 3A，依据 munch 原厂表；**危险数值，不可照搬** |
| 05 | `9410c9945c4f` | munch: disable unfinished PCIe/audio and quiet optional GPU/UFS probes | 阶段性禁用 PCIe/sound；GPU/UFS regulator 改 optional；**方法可参考** |
| 06 | `1305dff4669e` | touchscreen: add munch FT3658U SPI driver | 新 SPI 触摸驱动；**munch 专用** |
| 07 | `e7d8a5e4f75e` | drm/msm: fix L11R boot logo corruption and display warnings | `clk.c` orphan reparent 修复、`dispcc-sm8250` 早期 TLMM 复位、fbdev/panel 清理；**含通用修复候选 + 板级硬编码** |
| 08 | `24e11bf4cf81` | munch: enable PCIe0 WiFi and assign local MAC | QCA6390 供电/使能/本地管理 MAC；**munch 专用** |
| 09 | `889f6d4ca4f5` | power: supply: qcom_smbx: add SMB5 charger support | 在主线 SMBX 驱动加 SMB5（约 594 行新增）；**硬件硅片通用，但启用需 9R 充电证据** |
| 10 | `6ac7f1fd89b9` | munch: enable SMB5 charger and BQ27Z561 | DTS 充电/电量计 + 4.44V/2.2A 保守 cap；**munch 数值** |
| 11 | `a9b34e9b5bd1` | munch: add conservative USB PD sink PDOs | 5/9/12V@1.5A + source 5V@0.5A 等；**munch 数值** |
| 12 | `b5ab01dcf91f` | munch: audio bring-up, s2idle cleanups and ... | TFA9873/TFA9874 驱动、WCD93xx、q6asm/q6routing、SD1 引脚、96k FE/BE；**板级专用** |
| 13 | `114b8bacf0bf` | munch: silence recoverable q6afe devote and H4 | 把可恢复的 DEVOTE/H4 日志降级；**只有确认同样语义才可借用** |

---

## 2. 可直接复用的工程方法（不涉及具体硬件数值）

以下均来自 [playbook](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md)，是 9R 最应
优先吸收的部分。

### 2.1 证据顺序（关键，直接决定安全）

1. 本机原厂 **DTBO overlay + vendor_boot base DTB**（GPIO、上电时序、通道、I2C/SPI 实例、稳压器）。
2. 本机原厂 driver/module/binary（状态机、寄存器位域、容器数据）。
3. 本机 vendor/odm 文件系统（`vendor/etc`、`lib64/hw`、camera、sensors 等只读配置）。
4. 本机 `persist` 的校准/registry（**只读导出，不能改/提交**）。
5. 同一 OEM/SoC 官方公开源码和配置。
6. 同平台其它设备主线移植（如 Sony SM8250、K40S、Y700）——只作结构参考。
7. 其它机型/网上配置——只能作启发，不能作为引脚/电压/时钟依据。

（[playbook §3.1](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L145-L155)；
munch 的实际教训包括“27 个 DTBO 中只有 entry 16 是本机 munch，WoA 文档的 entry 21 是 thyme”
——[display audit 权威源](../../K40S/docs/display-hardware-param-audit.md#L5-L10)。）

### 2.2 Gate/完成定义（K40S 版，9R 可沿用结构）

| Gate | 内容 | 明确的完成定义 |
|---|---|---|
| 0 | 授权、身份、只读证据 | 设备代号/型号/硬件版本、bootloader/slot、原厂 DTBO/base DTB/vendor 只读备份与 SHA；**9R 额外要求先读 `docs/safety.md`，未授权不写任何分区** |
| 1 | 最小 kernel + 远程可见 | 固定 upstream stable；能冷启动；RNDIS+ACM 或至少可用远程通道能读 dmesg；8 CPU、UFS、内存；有回退 |
| 2 | 持久根文件系统 | 根可挂载/写/重启；systemd/SSH/包管理；能看日志、装模块；使用 key-only 等安全访问（不复用调试口令） |
| 3 | 基本人机界面 | 显示正确、无异常闪花；触摸/电源键；GPU 加速；用户目视确认 |
| 4 | 网络/外设/音频/电源 | 每项独立验证；真实数据面可用；保守硬件参数；不能只看 probe |
| 5 | 可长期日用 | 真实 s2idle + 多轮恢复；冷启动；A/B auto-successful（若适用）；dmesg 清零；清理调试 hook；文档/SHA 配对 |
| 6 | 高级硬件（相机/modem/67W/SLPI） | 先只读调研/硬身份/用户态可行性，每项独立立项；不与 Gate 3–5 混调 |

原表见 [playbook §2](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L96-L142)。
**对 9R 的收紧**：本工程 `docs/safety.md` §5 已规定初始 bring-up 充电/电量计写路径关闭、
显示未审计前仅用 bootloader framebuffer/simplefb 或完全不初始化面板、功放/马达/相机默认
关闭、OTG 不拉流；因此 Gate 3/4 对 9R 不是“尽早做”，而是“本机证据齐备后才做”。

### 2.3 每次实验的纪律

- 一次只改一个变量；`boot`、`vendor_boot`、DTB、initramfs、modules、rootfs 配置成对保存；
  每个实验前保存已知可用回退镜像，写后回读 SHA；失败先看当前 slot，不要盲刷或切 slot b。
- 区分**根因修复、规避/workaround、仅降日志级别、配置取舍**；汇报不能混称“修好了”。
  K40S 明确写了 120Hz 规避、fbcon 静态光标、把 camera 关闭换干净 dmesg 都不是“功能完成”。
- 基线 → 假设 → 预测 → 单变量实验 → 读回测量；“数字层 vs 物理层”分开验证：
  音频用 monitor 数字流 vs 麦克风回采；显示用 DPU/DSI trace vs 用户观察；
  USB 看枚举/端口速率/实际传输。`rc=0`、`iw` 有设备、`aplay` 返回 0 都不是功能验收。
- 用**只读早期冻结**（在怀疑边界入口死循环）二分“哪段 probe 破坏了仍在显示的 bootloader
  画面”，每次只挪一个点，定位后必须删除；这是 munch 蓝块问题的关键方法
  （[playbook §8.3](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L477-L502)）。
  该法原则上属软件调试，但需要可物理重启/回退，真机前仍要取得授权。
- 最终验证必须是**冷启动**，不是 kexec/`fastboot boot`：kexec 会改变内存布局、GPU/GMU 状态、
  FastRPC DMA，`/tmp` 也会换 tmpfs；`fastboot boot` 在 munch 上同一会话不可靠。
- 把证据落盘：原始二进制+SHA、可读摘录、运行时快照、结论与置信度“四件套”；
  文件名带子系统/版本/日期。会话压缩前保存路径和下一步。

### 2.4 系统层也会伪装成“驱动坏了”

- **A/B retry**：Linux 不写 Android `mark_boot_successful`，munch ABL 每次启动减 retry，
  耗尽后切到不可启动的 slot b，外观像“新内核黑屏/崩溃”。K40S 用 `qbootctl -m a` 的 oneshot
  service + 重试解决，并 mask Ubuntu 自带抢跑的 `qbootctl.service`；第三方发行版行为要实机
  验证（[playbook §7](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L404-L443)、
  [lean doc §7](../../K40S/docs/lean-kernel-sleep-initramfs-2026-12-22.md#L206-L233)）。
  9R 若也是同语义 Qualcomm A/B，值得复制这套**服务结构**，但先只读确认自己的 slot/属性。
- **logind drop-in 排序**：Ubuntu 的 `/usr/lib/systemd/logind.conf.d/unattended-upgrades-logind-maxdelay.conf`
  会把 `InhibitDelayMaxSec` 设为 30 秒；跨目录按**完整文件名**排序，`90-` 会被 `unattended-` 盖掉，
  要用 `zz-` 前缀。正确 key 是 `InhibitDelayMaxSec`（不是 `InhibitorDelayMaxSec`）；
  reload 未必刷新，需重启或用 `busctl` 读回。这是与硬件无关的通用教训，但 9R 采用 Ubuntu 后应检查。
- **initramfs 阻塞**：前台打开 `/dev/ttyGS0` 在无 USB host 时会把 init 卡到 86.5 秒；改后台/
  加超时后 1.4 秒。任何依赖主机的操作不得挡住挂 root/switch_root。
- **tar 不含顶层 `lib/`**：解包含顶层 `lib` 的固件归档会把 `/lib -> usr/lib` 符号链接换回目录，
  系统无法起新进程；安装前 `tar tf`，只接受 `usr/lib/...` 的归档。
- **模块/BTF 配对**：只换内核不换模块树会产生 vermagic/BTF 校验失败（例如 `-22`），
  看起来像驱动消失；`lsmod/modinfo`、`/sys/kernel/btf/vmlinux`、`systemd` 的 BPF 结果都核对。
- **清理 dmesg 的正确做法**：先分类（真 bug、正常协议被当错误、可选资源缺省、缺固件、
  bootloader 非内核可控），逐项修；禁止 `loglevel=0`、仅 `dmesg -c`、把未知 `pr_err` 全改
  `pr_debug`。K40S 的 49–50→0 表可当分类模板（[playbook §6](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L360-L400)）。

---

## 3. SM8250 公共驱动与 DTS 结构（Linux 7.3.10）

### 3.1 munch DTS 的 include 链与顶层身份

`sm8250-xiaomi-munch.dts` 的机器级 `#include` 为 `sm8250.dtsi`、`pm8150.dtsi`、`pm8150b.dtsi`、
`pm8150l.dtsi`（[DTS:16-19](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L16-L19)），其余均为
overlay 式覆盖（另有 dt-bindings 头）。顶层：

```dts
model = "Qualcomm Technologies, Inc. xiaomi munch";
compatible = "xiaomi,munch", "qcom,kona-mtp", "qcom,kona", "qcom,sm8250";
qcom,msm-id = <QCOM_ID_SM8250 0x20001>;  /* SM8250 v2.1 */
qcom,board-id = <50 0>, <0 0>;
```

（[DTS:33-39](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L33-L39)。**这些身份/board-id
是 munch 专用，9R 必须换成自己的 lemonades 值。**）DTS 一开始用 `/delete-node/` 删除
upstream 的 `adsp_mem`、`cdsp_secure_heap`、`slpi_mem`、`spss_mem`、`xbl_aop_mem`，再以
本地 `reserved-memory` 重新给出地址（[DTS:21-29、182-207](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L21-L29)）。
**内存布局也是最危险的板级差异之一**：9R 必须来自自己的 base DTB/原厂表，绝不能照抄 munch 的
`0x8bb00000`/`0x88c00000` 等。

### 3.2 7.3.10 `sm8250.dtsi` 的公共节点（按 WSL 源文件行号）

这些 label 是 SM8250 公共 DTS 提供的，9R 的 DTS 可像 munch 一样 `&label` 覆盖；但是否有对应
电源/引脚/使能，要靠 9R 自己的 DTBO。

| label | 节点/地址（`arch/arm64/boot/dts/qcom/sm8250.dtsi` 行） | munch 用法 |
|---|---|---|
| `gcc` | `clock-controller@100000`（962） | 平台时钟 |
| `apps_rsc` | `rsc@18200000`（6208） | RPMH；其下 `pm8150-rpmh-regulators`/`pm8150l-rpmh-regulators` 在 munch 中提供各 LDO |
| `qupv3_id_2` / `qupv3_id_0` / `qupv3_id_1` | `geniqup@8c0000`（1024）/`@9c0000`（1364）/`@ac0000`（1791） | 均 `okay`；承载 SPI2/SPI4/I2C3/I2C16/UART6 等 |
| `uart6` | `serial@998000`（1708） | QCA6390 蓝牙 HCI UART 子节点（1411–1433） |
| `pcie0` / `pcie0_phy` | `pcie@1c00000`（2140）/`phy@1c06000`（2233） | QCA6390 WiFi（917–947） |
| `pcie2` | `pcie@1c10000`（2389） | munch 未启用；注意这是**公共存在的节点**，但不是“本机已接 modem”的证据 |
| `ufs_mem_hc` / `ufs_mem_phy` | `ufshc@1d84000`（2516）/`phy@1d87000`（2588） | 均 okay；`vcc/vccq/vccq2` 及电流上限在 1464–1478 |
| `gpu` / `gmu` / `gpucc` | `gpu@3d00000`（2940）/`gmu@3d6a000`（3012）/`clock-controller@3d90000`（3052） | GPU/GPUCC/zap-shader（713–720） |
| `mdss` / `mdss_dsi0` / `mdss_dsi0_phy` | `display-subsystem@ae00000`（4686）/`dsi@ae94000`（4873）/`phy@ae94400`（4950） | DSI0 + L11R panel（722–758）；`dispcc@af00000`（5047）由 display 时钟驱动使用 |
| `camcc` / `camss` / `cci0` / `cci1` | `ad00000`（4671）等 | munch 最终全部 `disabled`（494–502、534–536）；只保留驱动能力 |
| `lpass_tlmm` / `vamacro` / `rxmacro` / `txmacro` / `wsamacro` | `pinctrl@33c0000`（2803）；`qcom,sm8250-lpass-*-macro`（2653/2696/2712/2758） | `vamacro`、`rxmacro`、`txmacro` okay；`wsamacro` disabled（1128–1135、1485–1487） |
| `slpi` / `cdsp` / `adsp` / `venus` | `remoteproc@5c00000`（3091）/`@8300000`（3795）/`@17300000`（6008）；`video-codec@aa00000`（4332） | ADSP 与 Venus okay；CDSP/SLPI disabled（210–213、472–476、1192–1199、1480–1483） |
| `usb_1` / `usb_1_dwc3` / `usb_1_hsphy` | `usb@a6f8800`（4183）/`usb@a600000`（4229）/`phy@88e3000`（3892） | 只用 HS PHY + high-speed，见 1435–1462；`usb_1_qmpphy` 未使用 |
| `tlmm` | `pinctrl@f100000`（5138） | 引脚状态见 1201–1399 |

公共驱动源码在 WSL 7.3.10 树中可定位到：
`drivers/clk/qcom/gcc-sm8250.c`、`dispcc-sm8250.c`、`gpucc-sm8250.c`、`camcc-sm8250.c`、
`videocc-sm8250.c`；`drivers/pinctrl/qcom/pinctrl-sm8250.c`；
`drivers/regulator/qcom-rpmh-regulator.c`、`drivers/soc/qcom/rpmh-rsc.c`；
`drivers/interconnect/qcom/sm8250.c`；`drivers/remoteproc/qcom_q6v5_pas.c`；
`drivers/phy/qualcomm/phy-qcom-qmp-pcie.c`、`phy-qcom-qmp-usb.c`；
`drivers/gpu/drm/msm/`（DPU 6.0 SM8250 目录 `disp/dpu1/catalog/dpu_6_0_sm8250.h`、
`dsi/phy/dsi_phy_7nm.c`、`adreno/a6xx_gpu.c` 等）；
`drivers/usb/typec/tcpm/qcom/qcom_pmic_typec.c` 与 `qcom_pmic_typec_pdphy.c`；
`drivers/soundwire/qcom.c`、`sound/soc/qcom/sm8250.c`；
`drivers/power/supply/qcom_smbx.c`、`bq27xxx_battery_i2c.c`。
这些是 9R 的公共平台财富，**优先复用 upstream 结构**，不要用 munch 的板级补丁替代它们。

### 3.3 munch 实际启用的板级节点（作为“9R 对照检查清单”）

1. **显示**：`&mdss`、`&mdss_dsi0`、`&mdss_dsi0_phy` okay；`panel@0`
   `compatible = "xiaomi,munch-l11r-38080a"`；`vddio-supply = <&vreg_l14a_1p88>`、
   `vci-supply = <&vreg_l11c_3p0>`、`reset-gpios = <&tlmm 12 GPIO_ACTIVE_LOW>`；pinctrl
   `sde_dsi_active`/`sde_dsi_sleep`/`sde_te_active_sleep`（GPIO66 `mdp_vsync`）见
   [DTS:722-758、1309-1330](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L722-L758)。
2. **触控**：`&spi4` okay，`cs-gpios = <&tlmm 11 GPIO_ACTIVE_LOW>`，`touchscreen@0`
   `compatible = "xiaomi,munch-ft3658u"`，IRQ GPIO39（`IRQ_TYPE_EDGE_FALLING`）、reset
   GPIO33（active low）、`vio-supply = <&vreg_l1c_1p8>`、`vdd-supply = <&vreg_l10c_3p0>`，
   原始坐标 8640×19200（1/8 px）（[DTS:875-915](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L875-L915)）。
3. **音频**：WCD9380 codec 节点（`qcom,wcd9380-codec`、reset GPIO32、micbias 2.75V）、
   `&i2c3` 上 `tfa9874` @0x34/@0x35、`&sound` 的 DAI links、`&q6afedai` 的 TERTIARY_MI2S_RX
   `qcom,sd-lines = <1>`、`TERTIARY_TDM_RX_0` 时序、`tert_mi2s_active` pinctrl、`&vamacro`
   （dmic 600 kHz、`vdd-micb-supply`）、`rxmacro`/`txmacro`/`swr1`/`swr2`（[DTS:67-86、1099-1190、1401-1409、1485-1553](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L67-L86)）。
4. **WiFi/BT**：`qca6390-pmu` 节点（`wlan-enable-gpios` GPIO20、`bt-enable-gpios` GPIO21、
   一组 LDO0–9 与 PMIC supply）；`&pcie0`/`&pcie0_phy` okay；`pcieport0` 下 `wifi@0`
   `compatible = "pci17cb,1101"` 带 9 个 supply 和本地管理 MAC；`&uart6` 下
   `qcom,qca6390-bt`、`swctrl-gpios` GPIO124、若干 supply、本地管理 BD address
   （[DTS:121-180、917-947、1411-1433](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L121-L180)）。
   **这些 GPIO/供电/地址全是 munch 值，不要抄。**
5. **USB/Type-C/充电**：`&usb_1` 用 `qcom,select-utmi-as-pipe-clk`；`&usb_1_dwc3` 设
   `dr_mode="otg"`、`usb-role-switch`、`maximum-speed="high-speed"`、只保留 `usb_1_hsphy`；
   `&pm8150b_typec` okay、`&pm8150b_vbus` 3A、`connector` 的 PDO；`&pm8150b_adc` 两通道；
   `pmic@2` 下 `charger@1000 compatible="qcom,pm8150b-charger"`。`fuel-gauge@55` 在
   `&i2c16` 上 `compatible="ti,bq27z561"`（[DTS:959-1053、778-785、1435-1462](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L959-L1053)）。
   **K40S 的 `pm8150b_vbus` 3A 是提交 04 在 munch 上逐项审计/实机后定的；9R 初始禁止照搬。**
6. **其它本机外设**：`&i2c1` NFC pn553、`&spi2` IR LED、`&pm8150l_flash`、`&pon_pwrkey`/
   `&pon_resin`、PM8008（`&i2c16` 上 `pmic@8`）等。它们同样是 munch 硬件，不要顺手启用。
7. **阶段性 disabled**：`&camcc`/`&camss`/`&cci0`/`&cci1`、`&cdsp`、`&slpi`、`&wsamacro`、
   `&swr0`（WSA speaker 节点，但内部 codec 留在 disabled 的 swr0 下）；`camera` 驱动源码/模块能力
   保留，不是删掉功能。9R 的“初始禁用”应基于自己的硬件证据重新列清单。

### 3.4 7.3.10 的“同 SoC 不等于同板级”实例

- `cpu7_opp21` 在 v7.3.10 `sm8250.dtsi` 已用于 3.0912 GHz；munch 额外 3.1872 GHz OPP 改名为
  `cpu7_opp22`（[DTS:478-486](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L478-L486)、
  [kernel-port:41-44](../../K40S/docs/kernel-port.md#L41-L44)）。9R 的 official DTS 若也做 3.1872
  GHz 要自己核对 label；不要直接复制 munch DTS。
- BareDroid munch 6.19.6 DTS 引用的 `&pm8150b_fg`、`&pm8150b_charger` 在 v7.3.10
  `pm8150b.dtsi` 并不存在，munch 先删除这两个消费者并注释，后续用 `spmi_bus` 下
  `qcom,pm8150b-charger` 节点 + `bq27z561` 独立重做；7.3.10 只有
  `pm8150b_vbus`/`pm8150b_typec`/`pm8150b_adc` 等 label（[kernel-port:41-46](../../K40S/docs/kernel-port.md#L41-L46)、
  [DTS:1035-1063](../../K40S/kernel/dts/sm8250-xiaomi-munch.dts#L1035-L1063)）。
- `CONFIG_CHARGER_QCOM_SMB2=y` 实际同时实现 SMB2/SMB5（Kconfig 文本见 WSL
  `drivers/power/supply/Kconfig:1175-1183`）；`CONFIG_QCOM_Q6V5_PAS` 是 ADSP/CDSP 的
  Qualcomm remoteproc 通路，**不是**外置 SDX55M 的 MHI modem。
- K40S 的 `slpi` DTS 注释称启用 SLPI 会在约 40 秒触发 `sensor_process watchdog` 并把
  PCIe/WiFi 带掉；该结论仅是 munch+当前固件的已知失败，不应阻止 9R 将来只读调研 SLPI。

---

## 4. 启动镜像、打包、DTBO 与 initramfs

### 4.1 K40S 的实际 header v3 打包（脚本事实）

[package_munch_v3_slot_a.sh](../../K40S/scripts/package_munch_v3_slot_a.sh) 用
`mkbootimg.py`（默认路径在 BareDroid 参考仓库）生成两个镜像：

```text
boot.img（header v3）
  --os_version 14.0.0 --os_patch_level 2025-01
  --kernel build/.../Image --ramdisk artifacts/.../initramfs.cpio.gz --pagesize 4096

vendor_boot.img（header v3）
  --pagesize 4096 --base 0 --kernel_offset 0x8000 --ramdisk_offset 0x1000000
  --tags_offset 0x100 --dtb_offset 0x1f00000
  --vendor_cmdline "<...>"
  --vendor_ramdisk <同一份 initramfs.cpio.gz> --dtb <munch.dtb> --vendor_boot
```

要点（这些是 munch 已验证的**布局选择**，9R 需要重做同样分析）：

- **Image 在 `boot`；DTB、vendor_cmdline、vendor_ramdisk 在 `vendor_boot`**。
  K40S 在 `dtbo_a` 清空后**不使用 overlay**，把完整板级 DTB 放 `vendor_boot`。
  9R 现有原厂启动链的 boot/vendor_boot/DTBO 可能不同；必须先拆自己原厂镜像，不假设。
- 脚本把同一份 initramfs 同时放入 boot 的 `--ramdisk` 与 vendor_boot 的 `--vendor_ramdisk`；
  这是 K40S 实测可行做法，不要把这个重复当 Android 规范。
- K40S 的 cmdline 全部通过 `--vendor_cmdline`，不用 boot 的 `--cmdline`。`console=tty0
  console=ttyMSM0,115200` 是常用双控制台；`earlycon` 被刻意省略（ACPI 关闭，普通 console
  已盖 ttyMSM0/tty0）。
- boot header 的 `--pagesize`、`--base/offset` 必须和本机 mkbootimg/ABL 约定对齐；不要照抄
  数值来省事。

### 4.2 cmdline 逐项归因（区分平台候选 vs munch 专用）

K40S 最终 vendor_cmdline（[脚本:18、22-42](../../K40S/scripts/package_munch_v3_slot_a.sh#L18-L42)）：

```text
console=tty0 console=ttyMSM0,115200 androidboot.hardware=qcom
androidboot.slot_suffix=_a root=/dev/sda34 rw rootwait rootfstype=ext4
swiotlb=2048 loop.max_part=7 loglevel=7 ignore_loglevel
systemd.journald.forward_to_console=1 msm.separate_gpu_kms=1 logo.nologo
irqchip.gicv3_nolpi=1
```

| 参数 | 性质 | 9R 处理 |
|---|---|---|
| `irqchip.gicv3_nolpi=1` | SM8250 无 GIC ITS 节点导致 `ITS: No ITS available`；是平台配置 | 可作为候选；仍需核对 9R 的 DTB 是否有 ITS |
| `msm.separate_gpu_kms=1` | K40S 显示 bring-up 的软件 workaround（GPU 与 DPU 拆成不同 DRM 设备，GPU render 不可用时仍能 fbcon/DSI 显示） | 软件候选，不是硬件参数；9R 是否用由显示调试决定 |
| `androidboot.hardware=qcom` | Android bootloader 约定 | 参考；与 9R 原厂 cmdline 对齐 |
| `androidboot.slot_suffix=_a` | 仅当选 slot a 且需要 qbootctl 识别 | 由 9R 实际 slot/引导方式决定；不要盲加 |
| `root=/dev/sda34 rw rootwait rootfstype=ext4` | **munch UFS userdata 分区枚举结果** | **不可照抄**；9R 的分区编号不同 |
| `swiotlb=2048 loop.max_part=7` | 通用缓冲/loop 参数 | 仅在 9R 验证后使用 |
| `loglevel=7 ignore_loglevel ...` | 调试期，提高日志可见性 | 可在 bring-up 调试用；交付前按验收要求调整，不是修复 |
| `logo.nologo` | 去掉 Linux Tux logo（K40S 有效配置也关了 `CONFIG_LOGO`） | 纯显示偏好，无硬件风险 |
| `console=ttyMSM0,115200` | SM8250 GENI UART 控制台 | 验证 9R 实际串口标号/引脚后使用 |

### 4.3 Image 物理对齐：munch 的 0x180000 跳板（特定于 ABL）

K40S 实测 ABL 把 boot 中 kernel blob 放到物理 `0xa0080000`；现代 arm64 Image header 的
`text_offset=0`，导致 `_text` 不在 2 MiB 边界并打印 `[Firmware Bug]: Kernel image misaligned at boot`。
[wrap_munch_image.py](../../K40S/scripts/wrap_munch_image.py) 在真实 Image 前加
`PREFIX = 0x200000 - 0x80000 = 0x180000` 字节，原 placeholder 的 64B 头部保留；position 0
写分支 `0x14000000 | (PREFIX >> 2)`（即 `0x14060000`），position 4 写 NOP，`image_size` 改为
`PREFIX + orig_size`，保留 `ARMd` magic/flags。结果 `_text` 落到 `0xa0200000`，冷启动
`/proc/iomem` 的 `Kernel code` 为 `a0200000-a1f9ffff`（[lean doc:142-155](../../K40S/docs/lean-kernel-sleep-initramfs-2026-12-22.md#L142-L155)）。

**9R 只能复用“先量测基址再决定是否包装”的方法：**需要从 9R 自己的 ABL 日志/`/proc/iomem`
查明加载基址；不能把 `0x180000`、`0xa0080000` 或 `a0200000` 当成通用常量。另一个雷：
包装后的 Image 仍要满足 Android boot header 的 kernel_size；K40S 由 mkbootimg 按包装文件计算。

### 4.4 DTBO / base DTB / 分区：K40S 的证据与教训

- munch 原厂 `dtbo_b` 32 MiB 解出 27 个 FDT entry；只有 entry 16 是 munch
  （`model = "Qualcomm Technologies, Inc. xiaomi munch"`、`qcom,board-id=<0x32 0>` 即 50）；
  WoA 文档指向的 entry 21 是 `xiaomi thyme` board-id 45，**不能用**
  （[display audit:5-10](../../K40S/docs/display-hardware-param-audit.md#L5-L10)）。
  entry 16 的 L11R supply 证据（vddio 1.88V、vci 3.0V）就是由此取得。
- 原厂 `vendor_boot_b` 解包出的 base DTB 1,613,352 B 含 PMIC 初始电压/范围/外部供电路径；
  它比 overlay 更靠前的“上级约束”（需要 model=kona v2.1 SoC base + entry16 叠加）
  （同上来源）。9R 同样应先拆自己的 vendor_boot base DTB，而不是从 SoC DTS 猜板级值。
- K40S 最初清空 `dtbo_a`（BareDroid 路线），最终 DTB 直接进 vendor_boot；原厂 slot b 备份
  在本地 `artifacts/firmware-local/*-stock.img`，SHA 校验过。**备份/选择/还原属于 9R 的单独
  授权与取证流程**；不能把“erase dtbo”当通用步骤，尤其 9R 需要原厂 DTBO 才知本机面板。
- K40S 还记录 `vendor_a` 比 `vendor_b` 只多 12 KB AVB footer，内容前缀一致；不要拿哈希
  不同臆测“两个槽是两套固件”（[playbook:159-170](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L159-L170)）。
- 原厂 `super` 的 vendor/odm 是 EROFS，可用只读工具列目录/抽文本；这些是只读证据，不能把
  Android 的 HAL/私有库直接拷到 Linux rootfs 当驱动。

### 4.5 initramfs：slim 结构与可复用点

[k40s-disk-init](../../K40S/kernel/initramfs/k40s-disk-init) 的最终流程：

1. 挂 `devtmpfs`、`proc`、`sysfs`、`configfs`、`tmpfs /run`；
2. configfs 创建 `g1` gadget（`idVendor 0x1d6b`、`idProduct 0x0106`），**RNDIS 在前、ACM 在后**
   （RNDIS 的 Windows 驱动对非第一接口兼容性差）；设 MS OS descriptors（`b_vendor_code 0xcd`、
   `qw_sign MSFT100`、`os_desc/use=1`），链接到 `configs/c.1`；
3. 等 `/sys/class/udc` 最多 10 秒后绑定；无 UDC 只告警继续；
4. 等 `/dev/sda34`（最多 10 秒）→ `mount -t ext4 -o rw,noatime` 到 `/sysroot` → move
   `dev/proc/sys/run` → `switch_root /usr/lib/systemd/systemd`；挂载失败则进入 BusyBox rescue shell；
5. 归档（[build-slim-initramfs.sh](../../K40S/scripts/build-slim-initramfs.sh)）只含静态
   `busybox`、`init`、22 个 ADSP 固件（`adsp.mbn`/`adsp.b00..b18`/`adspr.jsn`/`adspua.jsn`）。
   最终 38 entries / 11,275,089 B；用 `find | sort | cpio --reproducible` + `gzip -n -9` 可复现；
6. 其余固件（Venus 等）和所有模块由 rootfs 的 udev 加载；IP 配置由 rootfs 的 systemd-networkd
   负责，**不在 initramfs 里配 IP/telnetd/udhcpd/debug shell**。

**可迁移点**：最小化内容、静态 BusyBox+init、只放 initramfs 阶段驱动（这里是内建 PAS/ADSP）
真正需要的固件、可复现归档、失败给诊断 shell、USB 相关操作不阻塞主启动流程。
**不可迁移**：ADSP 固件文件名/路径、`/dev/sda34`、vendor/product ID、gadget 字符串/序列号
（后者是设备唯一/隐私，不能写入报告/仓库）。

K40S 曾实测“无固件 11 条目/1009K、PAS=m”也能 boot，但 q6afe/VA macro 的 probe 时序竞争会
产生 `AFE set params failed -22`，所以最终坚持 `PAS=y` + 最小 ADSP 固件（[lean doc:103-113、
173-179](../../K40S/docs/lean-kernel-sleep-initramfs-2026-12-22.md#L103-L113)）。**这是
9R 引入 ADSP/音频前必须预先考虑的配置/初始化顺序问题，而不是 munch 固件本身可复制。**

### 4.6 A/B 与 `qbootctl`（只对同语义引导链候选）

- K40S 的 A/B retry 根因/解决见 §2.4；`qbootctl` 写的是 GPT 分区属性，不是 `misc`/
  `devinfo`/`uefivarstore`（实测这些跨重启哈希不变）；`fastboot --set-active=a` 会清 successful
  并把 retry 重置为 7，服务启动后重新标记；`androidboot.slot_suffix=_a` 可消除警告
  （[playbook §7.2](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L417-L433)）。
- 这是 Qualcomm ABL+A/B 的一个**实机验证方法**，不能假定每台 SD870/每台 9R 完全相同。
  9R 若要采用：先在只读 `fastboot getvar`/自己的 slot 元数据上确认语义，再考虑 oneshot 服务；
  在 9R 的 userdata 尚未变成 Linux 根之前，不要因为“K40S 这么干”就覆盖数据或切换 slot。

---

## 5. 已验证 / 未验证的驱动经验（均只限 munch）

下表“已验证”仅指 K40S 实机 #101（及相应文档证据），**不是 9R 已验证**。

| 子系统 | munch 状态 | 关键事实/源码位置 | 对 9R 的启示 |
|---|---|---|---|
| 显示 L11R + DSI/DPU | 已实机：fbcon/GNOME/Wayland | panel driver `drivers/gpu/drm/panel/panel-xiaomi-munch-l11r.c` + `munch-l11r-init.h`/`-120.h`；DTS 730–758；原厂 on-command 55 条逐条核对 | 全部面板相关节点/序列/GPIO/电压必须按 9R 自己的 DTBO；不可移植 L11R 驱动 |
| 显示 vddio | 发现并修正过欠压 | 原厂 entry16 要求 vddio 1.88V；DTS 原范围 1.8–1.88V 时实测只有 1.8V；只把 `vreg_l14a_1p88` **min** 改 1.88V | **通用教训**：DTS 范围不改变输出，必须读 regulator_summary；但 L14A/L11C/1.88V/3.0V 都是 munch 的 |
| 逐帧亮度闪 / fbcon 1Hz 闪 | 已定位/规避，底层未根治 | 60Hz command-mode 每次 commit 面板亮度跳；fbcon 光标约 200ms 一次重绘触发 commit。最终用原厂 120Hz timing（规避）+ `fbcon_cursor_blink` 默认 false + 用户态 tmpfiles | 高度板级相关。不要以调高背光/电压、乱改 DSC/PHY 来“试好”；先把 DPU/trace 与物理屏幕分层 |
| 开机蓝块 | 已修 | `dispcc-sm8250` probe 早于 panel，改显示 PLL 时破坏仍在扫描的 bootloader 画面；在 `disp_cc_sm8250_probe()` 最前**通过 TLMM north tile GPIO12 输出寄存器**拉低 active-low reset | **验证了“冻结二分”方法**；GPIO12/偏移/早于 gpiod 的裸寄存器操作是 munch 专用，9R 不可直接抄；驱动 probe 顺序才是根因 |
| GPU Adreno 650 / GMU | 已实机 GPU 加速 | stock 低版本 `a650_sqe.fw` 被主线 minimum version 拒绝，用 Ubuntu firmware 中够新的 SQE；zap 用原厂签名 ELF `a650_zap.mbn`（13964B）；split `.mdt/b*.mbn` 简单拼接/通用 zap 被 PAS -22 拒绝 | 固件格式/签名要逐个看内核解析器；9R 的 GPU 固件是否一样需查自己 vendor |
| 触控 FT3658U（SPI4） | 已实机 | `munch-ft3658u.c`（5.9 KB）；app ID 56:52，只读、不写固件；`CONFIG_SPI_QCOM_GENI=y` 内建；DTS 891–914 | 先以 9R 原厂 DTBO/vendor 驱动确认 touch IC/总线；不能套用 FT3658U 兼容串或 SPI4 引脚 |
| 音频 WCD9380 + 2×TFA9874 | 已实机（扬声器+主/副麦+USB-C 数字） | `sound/soc/codecs/tfa9873.c`、`sound/soc/qcom/sm8250.c`、`q6asm-dai.c`/`q6routing.c` 等；TERT MI2S SD1=GPIO137；micbias 2.75V；FE S16_LE 96k + AFE/TFA BE S32_LE 96k、BCLK 6.144MHz；**AMPE 在 unmute 而不是 DAPM power_on**；`tfa98xx.cnt` 是板级校准容器 | 完整音频是“FE/BE、DMA、codec、DSP、功放、UCM/PipeWire”多层对齐；9R 首先查自己的 codec/功放/容器/线路，绝对不能用 munch 的 GPIO/电压/时序表。`rc=0`/声卡注册不能验收 |
| WiFi QCA6390（ath11k） | 已实机上网 | 原厂 firmware 布局→mainline 名映射（如 `amss20.bin`→`amss.bin`、`bd_l11r.elf`→`board.bin`）；board 是**完整 ELF**不能只取 `.data`；NVM 可能占位 MAC；DTS 927–947 | 9R 需独立确认 WiFi 模组、board 文件/板型、PCIe 供电与使能 GPIO；本地 MAC 值不要复制，也不要把 K40S MAC 写进公开文档 |
| 蓝牙 QCA6390 HCI UART | 已实机 scan | `&uart6`、`qcom,qca6390-bt`、swctrl GPIO124、电源；`hci_qca`/`hci_h4` 瞬态 -84 日志判读 | 需要自己的固件、UART、串流控/电源时序；启动 ROM 的瞬态失步与真错误要区分 |
| USB gadget RNDIS+ACM | 已实机，冷启动 | configfs RNDIS-first；MS OS descriptor；initramfs 中建立，rootfs networkd 配 IP | 软件/配置结构可借鉴；**USB 角色、UDC、VID/PID、序列号**不要照抄 |
| USB host/外设类 | 已实机：hub/键鼠/UAS/网卡/串口/UVC/USB CAN 等模块 | `k40s-enhancement.fragment`/lean 保留热插拔类；外接供电 Hub 才行；有设备绑到 `cdc_ncm` 而非 `ax88179_178a` 的实例 | 驱动菜单/Kconfig 选择可当清单；9R 的 VBUS/OTG 能力必须来自自己的 DTBO；不要因“SoC 有 USB3/DP PHY 节点”就启用 |
| USB3/DP（QMP combo） | **未验证且原厂 disabled** | munch 原厂 overlay16 把 `usb_qmp_dp_phy`/`usb_qmp_phy` disabled，DWC3 限 high-speed；之前强开 QMP/DP 导致黑屏/失联并回滚；DTS 1435–1462 | 9R 自己的原厂 overlay 说什么才算什么；没有证据不把 USB3/DP 当目标 |
| 充电 PM8150B SMB5 + BQ27Z561 | 已实机但保守：4.44V/2.2A FCC，未上 67W | `qcom_smbx.c` 增加 SMB5；DTS `battery` 4.5Ah/17.5Wh/4.44V/2.2A；`pm8150b-charger@1000`；fuel gauge `ti,bq27z561`（0x55）；`CONFIG_CHARGER_QCOM_SMB2=y` | **munch 数值/驱动启用均不能照套 9R**。9R `safety.md` 初始 bring-up 充电/电量计写路径关闭；只读遥测优先 |
| 快充 67W / charge pump | **未实现**，仅调研 | munch 原厂有 SMB5 + 2×BQ2597x master/slave；mainline 的 `bq25980_charger` 不能假定兼容 BQ2597x；12.4A/6.2A 是原厂动态策略上限 | 9R 若芯片/拓扑不同，先只读 chip ID、vendor defconfig；不得只提高 FCC/ICL；温控/泵/协议是整体 |
| s2idle | 已实机 1s 进入、1–2s 恢复 | 真正 `PM: suspend entry (s2idle)`；`/sys/power/mem_sleep`；logind+GNOME；不是切 `bl_power` 的“假休眠”；suspend 后 dmesg 清零 | 方法与验收标准可复用；9R 需自己验证 RTC、电源键、devices、WiFi/PCIe resume |
| SLPI 传感器 | **未实现**，强假设 | 原厂 `munch` 用 SLPI Sensor Core；FastRPC 关闭；启用 SLPI 曾约 41s `sensor_process` watchdog 并带 WiFi/BT 掉线；推测缺 hexagonrpcd/HexagonFS registry | 9R 若也是 SLPI 架构，先 SLPI 稳定 + FastRPC + hexagonrpcd + libssc + iio-sensor-proxy；不要先写 AP 直连 IIO sensor 驱动 |
| 相机 | **未实现**，#101 有意 disabled | munch 原厂可能 IMX582/OV64B40 宽幅二选一 + OV8856 超广 + GC02M1 微距 + IMX596 前摄；旧 DTS 的 sensor 名与实物不符；开启 CAMCC/CAMSS/CCI 会超时并留 sync_state | 9R 先确认自己模组/变体与 CAMSS/CCI 结构；一次一颗，先 raw 通路；不能把 munch 的 CCI/GPIO/MCLK 表当自己 |
| modem/GPS | **未实现** | munch 外置 SDX55M 经 PCIe2+MHI；GPS 是 modem 的 QMI LOC 而非独立芯片；9R 也需先查自己 modem 型号/总线 | 不要把“SM8250 有 PCIe2 节点”当成本机有 modem；modem 分区只读，不触发 EDL；GPS 依赖 modem |
| 模拟耳机 FSA4480 / hibernation | 未实现 | K40S 笔记记录 FSA 在 i2c11@42、SBU 切换，非 DP 充分条件；hibernate 未启用 | 9R 等自己有需求/证据再做 |

主要证据出处：[playbook §8–10](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L446-L630)、
[display audit 全篇](../../K40S/docs/display-hardware-param-audit.md)、
[hardware preflight 表](../../K40S/docs/hardware-preflight-2026-12-22.md#L8-L18)、
[lean doc §3/§4](../../K40S/docs/lean-kernel-sleep-initramfs-2026-12-22.md#L62-L155)。

### 5.1 关键配置文件里 K40S 的“硬约束”（应作为 9R 的检查项）

有效配置 `kernel/configs/k40s-munch-7.3.effective.config`（WSL 最终 `.config` 字节一致）：

- `CONFIG_QCOM_Q6V5_PAS=y`（L6148）；PAS 若设为 `=m` 会与音频 q6afe/VA macro 的 probe 时序竞争产生
  `AFE set params failed -22`，最终方案是内建 + initramfs 只带最小 ADSP 固件。
- `CONFIG_SND_SOC_LPASS_VA_MACRO=y`（L5037）；VA Macro 是 fsgen 时钟提供者，不可随意删。
- `CONFIG_DRM_PANEL_XIAOMI_MUNCH_L11R=y`（L4393）、`CONFIG_TOUCHSCREEN_MUNCH_FT3658U=y`
  （L2739）、`CONFIG_SPI_QCOM_GENI=y`（L3018）——都是 munch 专属，9R 不能同名照搬。
- `CONFIG_CHARGER_QCOM_SMB2=y`（L3360）、`CONFIG_BATTERY_BQ27XXX=y`（L3318）、
  `CONFIG_BATTERY_BQ27XXX_I2C=y`（L3319）。
- `CONFIG_TYPEC_QCOM_PMIC=y`（L5502）、`CONFIG_USB_DWC3=y`/`CONFIG_USB_DWC3_QCOM=y`（L5300/5311）、
  `CONFIG_USB_CONFIGFS=y`/`_RNDIS`/`_ACM`（L5455/5462/5457）。
- `CONFIG_SND_SOC_TFA9873=m`（L4964）、`CONFIG_SND_SOC_WCD938X=y` 与 `_SDW=y`（L4986/4987）、
  `# CONFIG_SND_SOC_WSA881X is not set`（L5015）。
- `# CONFIG_QCOM_FASTRPC is not set`（L2046）；`# CONFIG_VIDEO_QCOM_CAMSS is not set`（L4009）；
  `CONFIG_SM_CAMCC_8250=m`（L6025）——源码/模块能力保留，但 DTS 节点 disabled。
- `CONFIG_DEBUG_INFO_BTF=y`（L7978）与 `CONFIG_DEBUG_INFO_BTF_MODULES=y`（L7981）；模块与内核
  BTF 必须一起安装。
- 最终统计：`=y` 1806、`=m` 309、not-set 4320；`Image` 42.2 MB、模块 315 个 `.ko.zst`
  （[lean doc §3](../../K40S/docs/lean-kernel-sleep-initramfs-2026-12-22.md#L62-L113)）。
  **不要照抄这组配置**；只抄“先把功能做通再按类别做减法、保留热插拔外设类、模块配对”的做法。

---

## 6. 分类：可迁移 / 需核对同构性 / 必须本机取证 / 禁止

### 6.1 可直接复用（不含硬件数值）

- `docs/safety.md`-style 的**证据与授权流程**、Gate/验收定义、失败索引、dmesg 分类法、
  文档/证据命名与四件套。
- 上游 Linux **v7.3.10** 基线、从干净 tag 建独立分支、WSL ext4 构建、`O=` 目录 + fragment
  + `olddefconfig` 的构建方式（[build_munch_kernel.sh](../../K40S/scripts/build_munch_kernel.sh)）。
- `LLVM=1` + Clang/LLD 23.1.8 的构建环境记录方式；`Image`+dtb+modules 的产物清单/SHA 习惯。
- 仓库布局方法：文档、脚本模板、最终 effective config 快照、DTS 快照、patch series、
  gitignore 大产物；`gen-lean-fragment.py` 的“从 live config 生成 reviewable fragment”做法。
- 通用脚本骨架：header v3 打包脚本的参数结构、镜像/DTB/initramfs 分件打包、SHA 清单输出；
  `wrap_munch_image.py` 的 **prefix 数学和 ARM64 Image header 校验方法**。
- initramfs 设计：静态 BusyBox + init + 仅本轮驱动所需固件；rootfs 阶段加载剩余固件/模块；
  可复现 cpio/gzip；RNDIS-first 的 Windows 兼容思路；任何依赖主机的操作不阻塞主流程。
- 系统层面：logind `zz-` drop-in 排序、`InhibitDelayMaxSec` 正确 key、qbootctl 类服务
  （仅同语义 A/B）、ttyGS0 阻塞、`/lib` 符号链接、模块 BTF 配对、dmesg 分类与冷启动验收。

### 6.2 需先核对 9R 是否“同构”后才可考虑的公共代码/软件 workaround

| 候选 | 条件 |
|---|---|
| `drivers/clk/clk.c` 的 orphan reparent：`orphan->prepare_count==0` 时临时清 `CLK_OPS_PARENT_ENABLE`，reparent 后恢复 | 是通用 clk 框架修复思路；9R 若出现 DSI PLL orphan 警告/时钟被临时使能可评估；仍要独立验证，不要和 munch panel 一起搬 |
| `fbcon_cursor_blink` 默认 false（patch 02/07） | 纯软件、通用；9R 若也 command-mode 屏且闪烁可参考，但先证明根因 |
| `msm.separate_gpu_kms=1`、GPU/UFS `devm_regulator_get_optional`、PCIe regulator optional | 软件/探测行为候选；取决于 9R 自己的供电 DTS 是否真的可选。不要把“把错误变 optional”当供电就有依据 |
| `qrtr/ns.c` resume 广播失败仅降 debug、q6afe DEVOTE、HCI H4 -EILSEQ、WCD idle ramp 降级 | 必须确认 9R 上同一协议/同 allocator 代码路径且语义确实是瞬态/正常；否则掩盖真错 |
| `qcom_smbx` SMB5 支持（commit 09） | 若 9R 芯片/PMIC 相同且本机证据确认其充电链，可作为**未来**驱动基础；9R 初始 bring-up **禁止启用充电写路径** |
| `qcom_q6v5` PAS 内建、SND LPASS VA Macro 保留、BTF 模块配对 | 若 9R 也走同一 ADSP/音频架构，这些是配置候选；需要 9R 自己的 DTBO 证明硬件存在 |
| `qbootctl -m a` 的 oneshot+重试、mask 发行版 unit | 若 9R 的 ABL/分区元数据证实同一 A/B retry 行为；不能凭相似机型假定 |
| initramfs RNDIS+ACM configfs gadget 脚本 | 9R USB 控制器/PHY/角色与 9R PDO 未审计前只能作为编写模板；VID/PID/序列号/供电不能抄 |

### 6.3 必须重新按 9R 本机原厂证据核实（不可从 munch 取数）

- `model`/`compatible`/`qcom,msm-id`/`qcom,board-id`、DTBO overlay 编号与选择、base DTB 的
  SoC 版本、`reserved-memory` 地址/大小、UFS 分区编号/名称。
- 所有 PMIC/RPMH regulator 的编号、电压 min/max/init、mode/load、电压序列、enable/load；
  特别是 **vddio、VCI、VDDA、UFS、GPU、LCM、相机、WiFi/BT、USB HS/SS PHY** 的电源。
- 所有 GPIO 编号、方向、有效电平、bias、drive-strength、pinctrl 复用、reset/enable/IRQ 时序、
  上下电先后与延迟（munch 的 GPIO12/33/39/114/140/137/127/124/20/21/... 全不能抄）。
- 所有时钟/PLL/DSI timing/DSC/1080×2400@120Hz/on-command/backlight 范围、CPU7 OPP 增加项
  （`cpu7_opp22` 是否同名/同值）、GPU 频率/电压、UFS gear、USB PHY 模式。
- 显示 panel compatible/timing/驱动、触控 IC/总线/compatible/坐标换算、音频 codec/PA/
  SoundWire/MI2S 数据线/格式/UCM、WiFi/BT 芯片/board ELF/MAC 来源、USB 角色/速度/DP。
- 充电/电池：容量、energy、电压/电流 max、FCC/ICL/termination/JEITA/热降、PDO、PPS、
  OTG VBUS、charge pump、fuel gauge 校准；munch 的 4.5Ah/17.5Wh/4.44V/2.2A/3A/5-9-12V@1.5A 等
  **都不是 9R 数据**。9R 初始阶段按 safety 应保持充电写路径关闭。
- `CONFIG_*` 选择与驱动的真实存在性（如 `xiaomi,munch-*` compatible、`CONFIG_DRM_PANEL_XIAOMI_MUNCH_L11R`、
  `CONFIG_TOUCHSCREEN_MUNCH_FT3658U`、`CONFIG_SND_SOC_TFA9873`、`CONFIG_CHARGER_QCOM_SMB2`）。
- ABL 加载基址、`0x180000` 跳板、boot header 版本/页大小/offset、cmdline、分区 slot、
  `root=` 设备、qbootctl 适用性；A/B/userdata 的取舍。
- 固件路径/名字（`qcom/sm8250/xiaomi/munch/...`）、文件选择（完整 board ELF 还是 `.data`）、
  firmware 版本/签名/格式；ZAP/SQE 等是否需要更新版本。

### 6.4 禁止（红线/直接照搬的危险）

1. 从 munch 复制**任何电压/电流/时钟/GPIO/时序/PDO/背光/热参数**；尤其是 vddio 1.88V、
   `pm8150b_vbus` 3A、2.2A/4.44V、5-9-12V@1.5A PDO、source 5V@500mA、
   `op-sink-microwatt = <18000000>`（18 W）和任何隐藏寄存器常量。
2. 在 9R 上按 munch 的 `dispcc` 代码直接用 TLMM 地址/GPIO12 去拉低 bootloader 仍在驱动的
   panel reset；或为了蓝块/亮度去改 PLL、DSC bpp、continuous clock、把亮度/电压拉高。
3. 初始阶段启用充电写路径、PPS/PD 高电压、OTG 升流、charge pump、功放、相机/闪光灯/VCM、
   未审 regulator 或“只读试探性”写寄存器。
4. 把 `PAS` 改成 `=m`（在未证明 9R 的音频 probe/固件加载顺序前）、删 VA Macro、把 `=m`
   当“驱动不存在”或用缺模块的 rootfs 做结论；不要只换内核不配对模块/BTF。
5. 把 munch 的 `dtbo_a` 清空、slot a/b、`root=/dev/sda34`、userdata 覆盖、A/B 处理直接套到 9R；
   不写引导/基带/校准分区，不重锁，不刷第三方 bootloader/ABL/XBL/TZ，不触 EDL，不写
   `modem`/`dsp`/`persist`/`fsg`/`modemst*` 等（见本工程 `safety.md` §4）。
6. 从 munch 的 DTS/文档复制 MAC/序列号/唯一校准数据；不把这些或凭据/口令/私有地址写进仓库。
7. 用 `loglevel=0`/全量降 `pr_debug` 冒充 dmesg 清零；以 `rc=0`、probe 成功、`systemd running`
   当功能验收；把 kexec/`fastboot boot` 当最终验证。
8. 把 `CONFIG_QCOM_Q6V5_PAS` 当外置 modem；把 `qcom,qca6390`/`qcom,sm8250` 的公共节点
   当“本机有该硬件”；把原厂最大电流/频率/亮度当安全常量。

---

## 7. 面向 OnePlus 9R 的最安全 bring-up 顺序（结合本工程 safety.md）

> 这是建议的顺序，不是授权；任何真机刷写/启动仍需按 `docs/safety.md` §6 取得当次用户授权。
> 9R 的安全性默认值比 K40S 当时更严格，尤其是显示与充电。

**G0 — 只读取证（先做，不写手机）**

1. 重读 `docs/safety.md`；确认当前 slot、分区表、bootloader 状态、可用只读渠道；保留原厂路径。
2. 只读提取并 SHA 记录：当前槽 `dtbo_a/b` 全部 overlay（逐个解 FDT，记录 model/board-id）、
   `vendor_boot` base DTB 及其 PMIC 初始电压/范围、`boot` header（version/pagesize/os version/
   kernel_size/ramdisk/offsets/cmdline）、分区布局；`vendor_boot`/`boot` 原厂镜像备份。
3. 对照 OnePlusOSS `oneplus/sm8250_u_14.0.0_op9r`（kernel 与 modules/devicetree）和当前
   LE2100 固件版本：找 lemonades DTS、对应的 LE2100 defconfig/config 片段（实际文件名以仓库
   为准）、面板/触控/充电/音频/相机/WiFi 配置、vendor/odm 只读配置；核对是否与当前固件对应，
   不能盲信分支名。
4. 产出“9R 硬件身份与参数证据表”；没有证据的节点标 disabled/保持原状。

**G1 — 最小 headless 内核（本机审计后，经授权）**

- 从干净 upstream `v7.3.10`（新独立分支，WSL ext4）开始，**不复制 munch DTS/config**；
  先只保留 9R 自己 DTBO/base DTB 证实存在的 UFS、串口、USB 控制器/PHY（仅保守模式）、
  CPU/内存/中断控制器等。用 upstream `sm8250.dtsi` 的公共节点/label。
- 先只做静态 build + DTB `dtc` 检查 + QEMU（若可）；不要打开未审的产业链外设。
- 首次真机（授权后）只要求最小可观察：CPU 数、UFS、内存、串口/已有 USB 远端、dmesg；
  不做显示初始化、不写充电、不改 regulator 电压、不启用蓝牙/WiFi/音频。
- 若需要 Image 包装，先量 9R 自己的 ABL 加载基址；不要用 0x180000 blindly。

**G2 — 持久根文件系统（若/当用户授权写到 userdata 或其他位置）**

- 先用只读/可回退方案验证根挂载；9R 的 `root=` 分区、文件系统、systemd、网络与远程访问
  自成一套。保留 Android 原厂 slot/数据取舍说明；未授权绝不覆盖 userdata。
- 模块树、BTF、initramfs 与内核版本成对；initramfs 只带本阶段驱动真正需要的固件。

**G3 — 显示/触控（须先有 9R 面板/触控原厂证据）**

- 在显示参数未审计前，仅用 bootloader 留下的 framebuffer/simplefb 或完全不初始化 panel
  （`docs/safety.md` §5）。审计内容：DTBO 中 panel compatible、on/off 命令、timing、DSC、
  reset/IRQ GPIO/极性、全部 supply 的 min/max/init、pinctrl、原厂驱动状态机；逐项对应原厂
  值后只做最小启用。先只读 regulator/clk/ftrace/DPU 证据，再做用户目视确认。
- 触控先读 9R 原厂 DTBO/vendor 的 IC、SPI/I2C 实例、IRQ/reset/供电、坐标；再决定是否
  需要新驱动。不要因为 munch 是 FT3658U/SPI4 就按它配置。
- 遵循“冻结二分”只在必要时短暂使用，且定位后删掉；永远不要把 munch 的 TLMM 裸写搬入。

**G4 — 网络/外设/音频/电源（逐项）**

- WiFi/BT：先只读确认 9R 模组（QCA6390 或其它）、PCIe/UART 端口、供电、board firmware；
  先在保守设置下验证枚举/固件加载/扫描/连接数据面；不要照搬 munch 的 MAC/GPIO/supply。
- USB：先只做已由 9R 原厂 DTBO 证实的 USB2/high-speed 角色；不要启用 QMP/DP、不要把
  K40S 的 PDO/VBUS 参数带入；OTG 反向供电要单独审计。
- 音频：先从 9R 原厂堆栈确认 codec/PA、SoundWire/MI2S 线、容器、功放电源/GPIO/UCM；按
  FE/BE、DSP、codec、PA 各层验证；初始阶段大电流功放按 safety 默认不启用，需要单独证据。
- 电源/充电：只读电量计/充电遥测/UEvent 优先；充电写路径、FCC/FV/PDO/泵/温控必须另行
  安全审计与用户批准；不复制 munch 的 2.2A/4.44V/3A/PDO。

**G5 — 稳定性/长期运行**

- 冷启动、重复重启、真实 s2idle（若 9R 支持）多轮；suspend/resume 后 `dmesg --level=err,warn`、
  systemd 状态、WiFi/显示/音频回归；如果采用 Qualcomm A/B，验证 `qbootctl` 类服务与 retry；
  清理调试 hook、临时服务、开放调试端口。

**G6 — 高级硬件（modem/GPS、相机、快充、SLPI 传感器）**

- 每项先只读硬身份、软件栈与用户态可行性（参考 munch 的调研文档）；独立立项，不与基础
  bring-up 混调；初始阶段不写 modem/persist/fsg、不触发 EDL、不启用 charge pump/功放。

---

## 8. 危险参数与误判断教训（逐项）

1. **DTS 的 min/max 不等于实际输出。** munch L11R vddio 原厂 1.88V，DTS 原范围
   1.8–1.88V 时 RPMH 实测只有 1.8V（`regulator_summary`），仅把 min 改成 1.88V 才输出 1.88V。
   教训：先读实际 regulator/clk 状态，再做最小修改；只改有本机原厂依据的那个值，**不要改
   共享 S5A 上限/其它电源**；出现闪烁/欠压先停新增硬件写入（[display audit:12-31、57-63](../../K40S/docs/display-hardware-param-audit.md#L12-L31)）。
   9R 的所有 voltage 同样要自己查，不能用此 1.88V。
2. **原厂最大值是策略上限，不是工作点。** munch 原厂 12.4A/6.2A 来自 SMB5 + 两颗 BQ2597x +
   PPS/QC3+ + 温控动态框架；只接好 SMB5 时 2.2A/4.44V 是 munch 的保守档，仍不能作为 9R 的
   默认值（9R 初始充电写路径关闭）。`bq25980_charger` 不能假定兼容 BQ2597x。
3. **不要因为“驱动已注册/节点 okay”就启用外设。** munch 打开 CAMCC/CAMSS/CCI 后因实际
   sensor 不匹配而超时/留 sync_state；最终有意 disabled 换稳定。关闭是阶段取舍，不是相机完成。
4. **不要把 QMP USB3/DP 当 SM8250 必有。** munch 原厂 overlay16 明确 disabled PHY 并限
   high-speed；强开导致黑屏/失联并回滚。`usb_1_qmpphy` 在 `sm8250.dtsi` 有节点不代表 9R 的
   板级线路/retimer/天线存在。
5. **显示抖动不要用提高电压/亮度/DSC bpp 乱试。** munch 亮度闪最终归因为 command-mode
   每帧 commit 面板亮度跳；120Hz 原厂 timing 只是规避，fbcon 默认关闭光标是软件规避；底层
   60Hz/90Hz 仍有待研究（[display audit:33-43](../../K40S/docs/display-hardware-param-audit.md#L33-L43)）。
6. **裸寄存器早期复位是高风险的最后手段。** `dispcc-sm8250` 早于 gpiod 直接写 TLMM north tile
   GPIO12 输出寄存器是 munch 逐项核对 pinmux/active level/偏移后的特定修复；对 9R 直接复制
   可能把另一个 GPIO/电源域拉低。优先研究 probe 顺序/框架修复；若确需裸写，必须有 9R 的
   完整证据、最小单 bit 改动和回滚（[playbook:494-502](../../K40S/docs/snapdragon870-porting-playbook-2026-12-22.md#L494-L502)）。
7. **不要把“没有模块”误判为“硬件/驱动不支持”。** munch 的 `SPI_QCOM_GENI=m` 但 rootfs
   没安装模块，导致触控总线不 probe；`CONFIG_*=m` 的驱动没装也会让声卡/HCI 消失。部署后
   `lsmod/modinfo`、模块树匹配、BTF 配对。
8. **不要以为 `CONFIG_*` 名字等于驱动硬件。** `CHARGER_QCOM_SMB2` 同时支持 SMB5；
   `QCOM_Q6V5_PAS` 不等于 SDX55M MHI modem；`CONFIG_SND_SOC_CS35L41/WSA881X` 出现在
   配置不代表 munch 有该功放（K40S 最后用 TFA9874、`wsamacro` disabled）。
9. **不要把 kexec/fastboot boot 的结果当最终结论。** kexec 改 DMA/GPU 状态且 `/tmp` 换掉；
   `fastboot boot` 在 munch fresh session 可能只可用一次。最终必须冷启动 + 匹配模块/BTF。
10. **A/B 不是永久保险。** retry 耗尽可能切到 slot b；munch 后来 userdata 已是 Linux ext4，
    slot b Android 不能原样启动。9R 不应在没搞清取舍前覆盖 userdata/清 slot。
11. **系统坑会伪装成驱动 bug。** 30 秒 logind、ttyGS0 前台阻塞、`/lib` 被 tar 覆盖、发行版
    qbootctl 抢跑等都曾造成“驱动坏了”的假象；先查这些系统层。
12. **不要把未确认的调查报告当实现。** K40S 的 SLPI/相机/快充/GPS/modem 都只是只读调研；
    假设必须写成“待验证”，且不得直接进可运行镜像。

---

## 9. 9R 还缺的本机证据（在写 9R DTS/驱动之前）

建议在 [status.md](status.md) 建立可勾选清单；以下每一项没有本机来源前，只能参考 munch 的
**方法**，不能使用其数值：

- [ ] 当前 slot 的 `dtbo` 全部 FDT entry 解出表：entry 数、各 `model`/`qcom,board-id`/hash；
      找到 9R（lemonades/LE2100）真正的那一个（不要用编号或猜）。
- [ ] 当前槽 `vendor_boot` 的 base DTB / 原厂 `boot` header：model、SoC 版本、reserved-memory、
      PMIC 初始电压/范围、cmdline、pagesize、OS version/patch。
- [ ] 原厂 `boot`/`vendor_boot`/`dtbo`/`vbmeta` 只读备份及 SHA；分区表/槽位/retry 状态。
- [ ] OnePlusOSS 对应分支的 DTS/defconfig/config 片段、makefile、官方驱动：确认是否覆盖
      LE2100 当前固件的面板、触控、音频、充电、WiFi/BT/相机，以及版本差异。
- [ ] `/vendor`、`/odm`（EROFS）只读解出的：`etc/sensors`、camera 库/配置、audio UCM/配置、
      charging/thermal 配置、panel/touch firmware 名称；只读 `persist` registry/校准的副本（不提交）。
- [ ] 面板/touch：原厂 compatible、on/off 命令、timing、DSC、reset/IRQ/供电、pinctrl；
      用户可见结果与只读 trace 的对应。
- [ ] 充电：实际 PMIC/charger/fuel gauge/charge pump 型号与 I2C/SPMI 地址、原厂配置开关、
      电池 profile、热控/JEITA、PDO/PPS 证据；初始保持写路径关闭。
- [ ] USB/ABL：当前固件允许的 USB 角色/速度、是否有 QMP/DP、OTG/VBUS 证据、ABL 加载基址、
      header v3 布局与 `fastboot boot` 的真正可用性（只读/授权后再测）。
- [ ] 9R 自己的模块/BTF/根文件系统分区/initramfs 所需固件清单。
- [ ] 安全审计记录：任何拟写入的电压/电流/GPIO/时钟/时序都要有本机来源、原值、单位、
      状态条件、拟写值、安全理由、回滚（`docs/safety.md` §3）。

---

## 10. 参考路径索引

### 10.1 报告引用的 K40S 文件（本地绝对路径）

- `D:\GitHub\K40S\README.md`
- `D:\GitHub\K40S\AGENTS.md`
- `D:\GitHub\K40S\docs\snapdragon870-porting-playbook-2026-12-22.md`
- `D:\GitHub\K40S\docs\kernel-port.md`
- `D:\GitHub\K40S\docs\display-hardware-param-audit.md`
- `D:\GitHub\K40S\docs\hardware-preflight-2026-12-22.md`
- `D:\GitHub\K40S\docs\lean-kernel-sleep-initramfs-2026-12-22.md`
- `D:\GitHub\K40S\docs\reference-kernels.md`、`docs\audio-*.md`、`docs\bluetooth-wifi-battery-desktop-2026-12-22.md`、`docs\enhancement-round-status.md`、`docs\research-*.md`
- `D:\GitHub\K40S\patches\README.md`、`patches\munch-7.3.10-v101.patch`
- `D:\GitHub\K40S\kernel\dts\sm8250-xiaomi-munch.dts`
- `D:\GitHub\K40S\kernel\configs\k40s-munch-7.3-enhance.config`、`k40s-lean.fragment`、`k40s-munch-7.3.effective.config`、`k40s-enhancement.fragment`
- `D:\GitHub\K40S\scripts\build_munch_kernel.sh`、`sync-munch-sources.sh`、`build-slim-initramfs.sh`、`gen-lean-fragment.py`、`wrap_munch_image.py`、`package_munch_v3_slot_a.sh`、`install_munch_modules.sh`、`wsl-apply-lean-config.sh`
- `D:\GitHub\K40S\kernel\initramfs\k40s-disk-init`
- `D:\GitHub\K40S\artifacts\enhancement-round\slot-a-lean-wrapped\`、`artifacts\rootfs\k40s-initramfs-slim.cpio.gz`、`artifacts\enhancement-round\build-lean-test\Image`（本地大产物，不入库）

### 10.2 WSL 源码位置（只读核对）

- 源码根：`/home/river/k40s/linux-7.3.10`（WSL `Ubuntu-26.04`；不是 git checkout；无 in-tree `.config`）
- munch DTS：`/home/river/k40s/linux-7.3.10/arch/arm64/boot/dts/qcom/sm8250-xiaomi-munch.dts`
- DTS Makefile：`.../arch/arm64/boot/dts/qcom/Makefile:477-478`
- 公共 DTS：`.../arch/arm64/boot/dts/qcom/sm8250.dtsi`、`pm8150.dtsi`、`pm8150b.dtsi`、`pm8150l.dtsi`
- 公共驱动目录示例：`.../drivers/clk/qcom/`、`.../drivers/pinctrl/qcom/`、`.../drivers/gpu/drm/msm/`、`.../drivers/phy/qualcomm/`、`.../drivers/remoteproc/`、`.../drivers/power/supply/`、`.../sound/soc/qcom/`
- munch 专有文件：`drivers/gpu/drm/panel/panel-xiaomi-munch-l11r.c`、`munch-l11r-init.h`、
  `munch-l11r-120.h`；`drivers/input/touchscreen/munch-ft3658u.c`、`munch-touch-protocol.h`；
  `sound/soc/codecs/tfa9873.c`；`drivers/power/supply/qcom_smbx.c`
- 构建输出（只读列举）：`/home/river/k40s/out/linux-7.3.10-munch-refcfg/`、
  `/home/river/k40s/out/linux-7.3.10-munch-enhance/`、`/home/river/k40s/out/linux-7.3.10-munch/`；
  `/home/river/k40s/out/linux-7.3.10-munch-enhance/.config` 与仓库 effective config 字节一致。

### 10.3 本工程（OnePlus 9R）相关文档

- [AGENTS.md](../AGENTS.md)、[README.md](../README.md)
- [docs/safety.md](safety.md) — 参数权威顺序、禁止分区、初始保守默认
- [docs/status.md](status.md) — 当前仍为阶段 0（无 9R 实机验证）
- 本文 `docs/research-k40s.md`

---

**一句话：** 对 9R 最有价值的 K40S 产物不是它的 DTS 数值，而是“原厂证据 → 最小可回退系统 →
单变量实验 → 冷启动/真实数据面验收 → 文档化”的整套方法；所有硬件电气/时序/固件参数仍需
由 OnePlus 9R `LE2100` 自己的原厂 DTBO/固件/官方源码重新证明。
