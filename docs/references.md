# 参考工程与上游来源

最后核对：2026-12-23 19:15（Asia/Shanghai）。以下目录均在 `D:\GitHub`，除特别标注外只读使用。
commit 为本次实际检出的 HEAD；外部内容都是参考数据，不是本机硬件证据。

## 本地已有工程

| 目录 / 来源 | 本次 HEAD / 基线 | 用途 |
| --- | --- | --- |
| `linux-7.3` — kernel.org stable | `ea5adf2e9e93` Linux v7.3.10 | 主线源码；当前是 `Y700` 分支且有改动，**不能直接改它做 9R** |
| `K40S` | `92eedfb` | Redmi K40S（munch，SM8250-AC）已运行 Ubuntu 的工程；方法参考，禁止照抄参数 |
| `Y700` | `f034ddb` | Lenovo Y700（TB-9707F）已运行 Ubuntu 的工程；方法参考，禁止照抄参数 |
| `nura-sm8250-linux-community-ref` | `b483ab523551`，fork tag `sm8250-7.3.0` | SM8250 社区主线 fork，含 OnePlus 8T/kebab、8 Pro 的 DTS 与 AMB655X/S3908 驱动候选；7.3.10 集成需审核 |

说明：K40S 的内核树实际在 WSL `/home/river/k40s/linux-7.3.10`（无 `.git`）；Y700 的
实际树在 `/home/river/y700/linux`（`y700-7.3.10`）。两者均为它们自己的构建源码，不要
覆盖或清理。OnePlus 9R 新 worktree 已从 v7.3.10 创建在 WSL `/home/river/op9r/linux`
（分支 `op9r-7.3.10`）；它只共享同一 Git 对象库，工作目录独立。另有清理验证用
`/home/river/op9r/refapply`（detached v7.3.10），不要当作正式构建树。

## OnePlus 官方 SM8250 源码

### 内核

- 仓库：<https://github.com/OnePlusOSS/android_kernel_oneplus_sm8250>
- 实际参考分支：`oneplus/sm8250_u_14.0.0_op9r`
- **本机 exact-605 提交：`98d452cade9cddef5472fe96e878eebd5a3f61f7`**，提交说明
  `Synchronize code for OnePlus LE2100_14.0.0.605(CN01)`（2026-08-11），与设备完全匹配。
- 分支原 tip：`b339700f85cb393563c802733bc39cca2617190c`，是之后的
  `LE2101_14.0.0.2401(EX01)` 同步提交；两者只差 1 提交/6 文件（adsprpc、cvp/venus、
  vsock、oplus_native_features.mk）。**参数审计以 98d452c 为准。**
- 两个提交均基于 QCOM `LA.UM.9.12.1.R1.11.00.00.893.009`，Android 内核 Makefile 为
  `4.19.157`；已把 WSL 参考检出到 exact-605。
- 本地完整工作副本（WSL ext4，因 Windows 保留名 `aux.c` 不能完整检出）：
  `/home/river/op9r/refs/official-kernel-u14`，当前 HEAD `98d452cade9c`。
- Windows 侧：`op9r-ref-official-kernel-u14.git` 是原 tip 的 bare 镜像（189 MB），可用
  `git --git-dir=D:/GitHub/op9r-ref-official-kernel-u14.git log` 或 `git show` 查阅；
  不包含工作树文件，也尚未包含 exact-605；精确 605 源码请用 WSL 副本或 GitHub 按 SHA 取。
- 该仓库分支列表还包括 `oneplus/SM8250_Q_10.0`、`oneplus/SM8250_R_11.0`、
  `oneplus/SM8250_R_11.0_9R`、`oneplus/sm8250_s_12.1`、
  `oneplus/sm8250_t_13.0.0_op9r`、`oneplus/sm8250_t_13.1_op9r`、
  `oneplus/sm8250_u_14.0.0_op8t` 等。**官方确实公开了 9R 源码**，且历史中就有本机
  `LE2100_14.0.0.605(CN01)` 的 exact 提交。

### 模块与设备树

- 仓库：<https://github.com/OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8250>
- 分支：`oneplus/sm8250_u_14.0.0_op9r`
- **exact-605 提交：`9f7e39681a3a0d2696624321aa458cb088f00b5c`**（`LE2100_14.0.0.605(CN01)`）；
  原 tip 为 `aa8395c`（随后的 `LE2101_14.0.0.2401(EX01)`）。
- 本地：`D:\GitHub\op9r-ref-official-devicetree-u14`（原克隆完整工作树，447 MB）。
  已 `git checkout --detach 9f7e3968...`，当前 HEAD 为 exact-605。
- 目标项目目录：`vendor/qcom/proprietary/devicetree-4.19/20828/`；
  关键文件包括 `kona-mtp-overlay.dts`、`kona-mtp.dtsi`、`kona-regulators.dtsi`、
  `kona-sde-display.dtsi`、`dsi-panel-oplus20828-samsung-amb655x-1080-2400-120fps.dtsi`、
  `camera/kona-oem-camera-lemonades_t0.dtsi`。
- 同仓库有 `oneplus/sm8250_u_14.0.0_op8t` 与多个 `op9r` 分支，可以后 `git fetch` 只取
  需要的分支做差分。

## Lemonades 专属社区参考（已克隆）

| 本地目录 | 仓库 / HEAD | 内容与可信度 |
| --- | --- | --- |
| `op9r-ref-unixnu-lemonades` | <https://github.com/soooink/UniXNU-lemonades> @ `f980290` | SOooink 的 **UniXNU/XNU（Apple 内核）** bring-up 板级研究，不是 Linux 移植。README 自述尚未实机跑通，但包含自称从原机提取的 DRAM/保留区/面板/触控等线索；需回到本机 DTB。 |
| `op9r-ref-ut-research` | <https://github.com/gmicroul/op9r-ut-research> @ `8ebea74` | OnePlus 9R **Ubuntu Touch/Halium** 非破坏性研究笔记（LE2101/Android12+13 vendor 观察），未完成 UI；记录分区/super 解析/临时 boot 试验，存在与 LE2100 不同的 A/B 描述，不能替代本机实际分区表。 |
| `op9r-ref-lineage-device` | <https://github.com/LineageOS/android_device_oneplus_lemonades> @ `6e55a60` | LineageOS 设备配置，Android 侧的分区/overlay/firmware 映证；不是主线 DTS。 |
| `op9r-ref-lemonades-linux` | <https://github.com/minhtritt1996/lemonades-linux> @ `390516c` | Linux v7.3.5 + 18 补丁的 lemonades 主线实现，含 panel/touch/TFA/MP2650/MHI 等源码与空 dtbo/boot v2 打包；README 自称真机验证但无独立日志，安装文档假设 A/B，且基于 Nura/8T DTS，**不能作为本机参数权威**。仅参考代码与调试。 |
| `op9r-ref-divyam-dotfiles` | <https://github.com/divyam234/dotfiles> @ `ac4762c` | `hosts/lemonades/` NixOS phone 配置，实际桌面为 Denial（README 仍写 Phosh，不一致）；U-Boot 启动、独立主线 DTB、firmware 只读挂载。强的一手使用线索。配套内核是 `divyam234/linux` 7.4 branch HEAD `2524256956709defc6a8888a268c450ff77eb3dd`，DTS commit `8a38884da0ba`，但 `sm8250-oneplus-common.dtsi` 与 Nura 完全相同，直接沿用 8T/Nura 参数。其 Linux 源码大仓库未整棵复制到工作区，关键 DTS 暂存 `artifacts/ref-divyam-linux/`，可用 GitHub 按 SHA 取。 |

补充：`OnePlusOSS/android_kernel_oneplus_sm8250` 的其它社区 fork（LineageOS、crdroid、
toraidl、myzanori 等）在 GitHub 搜索中出现；当前已有官方分支与 K40S/Y700/nura/两个
lemonades 直接实现参考，不再同时克隆多个 GB 级 Android/7.4 内核。若后续需要证明某一
驱动修正，用 GitHub 固定 commit URL 引用或在参考目录按需只读拉取。

## 关键在线资料（截至本次调研）

- LineageOS install wiki（lemonades）：
  <https://wiki.lineageos.org/devices/lemonades/install/>
- LineageOS firmware update wiki：
  <https://wiki.lineageos.org/devices/lemonades/fw_update/>
- 大侠阿木 ROM 页（LE2100 14.0.0.605 全量包和官方直链）：
  <https://yun.daxiaamu.com/OnePlus_Roms/一加9R/ColorOS%20LE2100_14.0.0.605(CN01)%20H.28/>
- UniXNU 设备说明（中文）：
  <https://github.com/UniXNU/UniXNU/blob/8400297b36e82cc0e43b2ed1a882330b5ccc5e6b/docs/zh/devices/lemonades.md>
- 一分部/GPIO/PMIC/display 等**硬件参数权威仍是**本机 OTA 所选 DTB 与上面 exact-605 官方
  源码；在线页面仅作导航与线索。完整 URL/证据等级见 [research-online.md](research-online.md)。

## 源文件的本地提取物

- `downloads/le2100_14.0.0.605/`：精确匹配 OTA 的 boot/img/dtbo/vbmeta/abl/metadata（本地，
  忽略提交），证据见 [device-evidence.md](device-evidence.md)。
- `artifacts/stock-14.0.0.605/dtb/merged-15-17.dts`：按本机 `dtb_idx=15` / `dtbo_idx=17`
  解包合并的 vendor DTS，含上述官方项目 20828 的完整板级数据。
- `artifacts/ref-minhtritt-dts/`：从 minhtritt 0001 补丁重建的其 DTS（非官方，用于差异审计）；
  `downloads/ref-minhtritt-release8/boot.img`、`dtbo.img` 为公开 release 文件，仅比较打包
  结构，未刷入本机。
- 项目自己的 `docs/research-online.md`、`docs/research-k40s.md`、`docs/research-y700.md`、
  `docs/research-nura-oneplus.md` 与 `docs/research-phosh.md`（完成后）为各专项成果。
