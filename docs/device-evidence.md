# OnePlus 9R 本机与原厂固件证据

本文件只记录已读取的证据和可重现的来源，不把推断写成实测。原始镜像、DTS 解包和
日志保存在被忽略的 `artifacts/` / `downloads/`，不出现在公开提交中。

## 1. 本机只读状态（2026-12-23）

由 `scripts/collect-device-evidence.sh` 通过已授权的 ADB shell（`uid=2000(shell)`，
SELinux enforcing，无 root）读取，原始输出在
`artifacts/device-evidence-20261223-183810/`。

- 型号/设备：`LE2100`，product `OnePlus9R_CH`，device `OnePlus9R`，代号 `lemonades`。
- 构建：`LE2100_14.0.0.605(CN01)`；fingerprint
  `OnePlus/OnePlus9R_CH/OnePlus9R:14/UKQ1.230924.001/R.1cf3047-1-5f78e:user/release-keys`；
  incremental `R.1cf3047-1-5f78e`；security patch `2025-03-01`。
- `ro.build.date=Wed Mar 12 01:04:27 CST 2025`；本机 Android 内核
  `4.19.157-perf+ #1 SMP PREEMPT Wed Mar 12 01:41:31 CST 2025`（Clang 10.0.7）。
- `ro.boot.hw_version=13`、`ro.boot.prj_version=20828`、`ro.boot.platform_name=SM8250`、
  `ro.boot.platform_id=356`、`ro.boot.rf_version=11`、`ro.boot.project_codename=instantnoodle`
  （最后一项是共享平台代号，不改变本机产品是 OnePlus 9R/20828）。
- 内存：`/proc/meminfo` `MemTotal=7705176 kB`，属于 8 GB 版本。
- Bootloader：已解锁；`ro.boot.flash.locked=0`、`ro.boot.vbmeta.device_state=unlocked`、
  `ro.boot.verifiedbootstate=orange`、`ro.boot.veritymode=enforcing`。不要重新上锁。
- 启动控制器：`ro.boot.console=ttyMSM0`、`ro.boot.usbcontroller=a600000.dwc3`、
  `ro.boot.boot_devices=soc/1d84000.ufshc`。
- **非 A/B**：分区表中只有 `boot`、`dtbo`、`recovery`、`super` 等，没有 `_a/_b` 后缀或
  `vendor_boot`；`ro.boot.slot_suffix` 为空。社区里对 LE2101/其它版本记录的“slot A/B”不能
  直接套用到这台国行 LE2100。
- `ro.boot.dtb_idx=15`、`ro.boot.dtbo_idx=17`：ABL 本次启动选择的 base DTB 和 overlay 索引。
  由启动时 `getprop` 得到，是选树的重要证据。
- 无 root：`su` 不存在；`/proc/cmdline`、`/proc/device-tree/model`、
  `/sys/firmware/fdt`、`/proc/iomem`、`dmesg` 等被 SELinux 拒绝，`/dev/block/sde11` 与
  `/dev/block/sde19` 为 `root:root 0600`。**没有执行任何提权或改 SELinux**。

### 1.1 Fastboot 只读确认（2026-12-23，进入 bootloader 后未写任何分区）

原始输出在 `artifacts/fastboot-preflight-before-firstboot.txt`。

- `fastboot getvar unlocked` 等价输出：`unlocked: yes`；`secure: yes`；`hw-revision: 20001`；
  电池 `battery-soc-ok: yes`、`battery-voltage: 4352` mV（进入 bootloader 前 Android 报告
  `level: 100`、`status: 5`）。
- `partition-size:boot = 0x6000000`（**96 MiB**），`partition-type:boot = raw`。
- `partition-size:dtbo = 0x1800000`（**24 MiB**），`partition-type:dtbo = raw`。
- `partition-size:recovery = 0x8000000`（128 MiB）；`partition-size:userdata = 0x38640F3000`；
  `super = 0x250000000`；`misc = 0x100000`；`vbmeta = 0x10000`。
- `getvar slot-count` 返回 `FAILED (remote: 'GetVar Variable Not found')`，完整变量表无
  `slot-suffixes`、`current-slot`、`boot_a/boot_b` 等；再次独立确认本机为非 A/B、单槽位。
- 其余相关变量：`max-download-size=805306368`、`is-userspace=no`、`kernel:uefi`。
  这里的 `kernel:uefi` 只是 ABL 能力/启动链标记，不表示可以按 UEFI 标准启动盘方式安装。
- 曾尝试 `fastboot fetch boot/dtbo` 做主机侧只读回读，ABL 返回
  `Unable to get max-fetch-size. Device does not support fetch command`；未得到分区内容。
  因此本机实际分区 SHA 未能用 fastboot 回读，仍以精准 OTA 原件为恢复/对照基准。

## 2. 精确匹配的全量 OTA

- 来源（大侠阿木 ROM 页，列出的官方直链）：
  <https://yun.daxiaamu.com/OnePlus_Roms/一加9R/ColorOS%20LE2100_14.0.0.605(CN01)%20H.28/>
- 使用的官方直链：
  `https://gauss-componentotacostmanual-cn.allawnfs.com/remove-4a397bb9b303cfe4fe5bf0f86369c0c7/component-ota/25/03/17/c1ace47600074fbe9f670f6448b986a7.zip`
- ZIP64 总长：**6,652,138,764 B**（~6.65 GB）；HTTP 头给出的文件 MD5：
  `1afa7761afc0105533f4afa8e920927e`（未下载整包本地复核此 MD5，只做了成员 CRC 校验）。
- OTA metadata（已取出并读取）：
  - `ota-id=LE2100_11.H.28_3280_202503120305`
  - `post-build=OnePlus/OnePlus9R_CH/OnePlus9R:14/UKQ1.230924.001/R.1cf3047-1-5f78e:user/release-keys`
  - `post-timestamp=1741712667`、`pre-device=OnePlus9R`、`oplus_project_numbers=20828`
  - `version_name=LE2100_14.0.0.605(CN01)`
- 未下载整包。`scripts/fetch_ota_members.py` 通过 HTTP Range 读取 ZIP64 中央目录，按需下载并
  解压指定成员，逐个核对 ZIP 的 CRC-32 与 uncompressed size。支持 TLS/HTTP 重试由 curl/
  urllib 完成；此脚本不接触手机。
- OTA 内 `firmware-update/abl.img` 是 225,280 B ARM ELF，入口 VA `0x9fa00000`；只用于只读
  研究。**没有提取/写入 bootloader 分区**。

### 2.1 已从该 OTA 取出的启动相关成员

本地目录：`downloads/le2100_14.0.0.605/`（被 `.gitignore` 忽略）。

| 成员 | 大小（解压后） | SHA-256 |
| --- | ---: | --- |
| `boot.img` | 100,663,296 B | `727b44489610074bf427aed35a8641a3f05241f582da9f26559a14147e46c887` |
| `firmware-update/dtbo.img` | 25,165,824 B | `f25c385c4c06a7e3129cf2123ca1f100de86829d70641b39c45035174ce70709` |
| `firmware-update/vbmeta.img` | 8,192 B | `5b1d1f3fc08927e5de2efdc2738ee961973601ed66ca42fe9b94a5b28ce0b0bf` |

**这些是原厂文件的 SHA-256，不是本机 root 分区直接读回值**（本机 shell 不能读块设备）。
它们与设备当前报告的 `LE2100_14.0.0.605(CN01)` 完整匹配（`pre-device`、`post-build`、
时间戳、项目号 20828、security patch 全部一致），因此是目前可获得的最强本机固件证据。
真机首次启动试验前若需从手机实际分区读回比对，必须另行获授权并使用非破坏性只读方式。

## 3. 原厂 boot.img（header v2）

由 `scripts/extract_stock_dtb.py` 解析；结果在 `artifacts/stock-14.0.0.605-dtb-extract.txt`。

- `ANDROID!`，header version **2**，header size 1660，page size 4096。
- `kernel_size=47,513,616`、`kernel_addr=0x00008000`（原厂值；不要把它当 mainline 实际加载
  VA）、`ramdisk_size=1,014,759`、`ramdisk_addr=0x01000000`、`second_size=0`、
  `tags_addr=0x00000100`、`os_version=0x18000193`。
- `recovery_dtbo_size=0`、`recovery_dtbo_offset=0`。
- `dtb_size=11,028,247`、`dtb_addr=0x01f00000`；DTB 区域有 22 个 FDT（索引 0–20 为真正
  DTB，最后一个 173 B 的 FDT 很小，暂按原始数据保留，不假定用途）。
- boot cmdline 中与本机 bring-up 有关的条目：
  `console=ttyMSM0,115200n8 earlycon=msm_geni_serial,0xa90000 androidboot.hardware=qcom
  androidboot.console=ttyMSM0 androidboot.usbcontroller=a600000.dwc3 swiotlb=2048
  loop.max_part=7 reboot=panic_warm kpti=off buildvariant=user`
- 在 `dtb_off=0x2e4a000` 后是 DTB 区域；**该文件不是标准 GKI v3 boot**，K40S/Y700 的
  boot/vendor_boot v3 打包脚本/ABL 加载假设不能直接套用。没有实机验证 mainline 加载前，
  不启用任何写分区操作。
- boot 文件总大小 96 MiB，原厂 boot 分区实际大小仍需在真机 fastboot 变量/分区表中核对。

## 4. 被选中的原厂 base DTB + overlay

由设备属性 `dtb_idx=15`、`dtbo_idx=17` 选择。DTBO 的 header 解析（big-endian）：
`total_size=0x693523`（6,894,883）、`header_size=0x20`、`entry_size=0x20`、
`entry_count=19`、`entries_offset=0x20`、`page_size=0x1000`。

### base[15]

- 原始位置：boot DTB 区偏移 `0x35c1e0d`，大小 525,861 B。
- SHA-256：`933f997c35f5c1c8dc6a6fdd774df2f88c5355a9f2eba5a5106cd225bf10e1dd`。
- 根：`model="Qualcomm Technologies, Inc. kona v2.1 SoC 20828"`，
  `compatible="qcom,kona"`，`qcom,msm-id=<0x164 0x20001>`，
  `oplus,dtsi_no=0x515c (20828)`，`oplus,pcb_range=<0 56>`，`qcom,board-id=<0 0>`。

### overlay[17]

- 原始位置：dtbo.img 偏移 `0x5efa38`，大小 339,583 B。
- SHA-256：`e67f46f6459c2ac55a2aebc677617340306bd97dd1bfee5879498d297bdb0840`。
- 根：`model="Qualcomm Technologies, Inc. kona MTP 20828"`，
  `qcom,board-id=<0x10008 0>`，`oplus,dtsi_no=0x515c`，`oplus,pcb_range=<0 56>`。

### 合并后的参考 DTS（本机 OTA 证据）

用 `fdtoverlay`（dtc 工具）把 base[15] 与 overlay[17] 合并得到
`artifacts/stock-14.0.0.605/dtb/merged-15-17.dtb`（SHA-256
`bbf1845b32bbaf1903607b485a4c1a8b176b7f29b89a0e351e38894d3d72bb54`），并反编译为
`merged-15-17.dts`（36,845 行）。反编译的 phandle 为十六进制数字，合并只是用于分析；
**是否要/如何在 mainline 启动时保留 ABL 填充 `/memory`、`/chosen` 仍是单独待验证课题**。

从该合并 DTS 直接读到（均需后续与官方源码/真实启动对照）：

- 内存保留区示例：`hyp@80000000` 6 MiB、`removed@80b00000` 205 MiB、
  `cont_splash@9c000000` 35 MiB（`0x2300000`）、`ramoops@b0000000` 4 MiB；
  原厂删除了 upstream 默认的许多 carveout，mainline 若直接用默认 `sm8250.dtsi` reserved-memory
  会与 9R 不同。**不能直接照抄 upstream MTP 或 K40S/Y700 的保留区，需逐项对照本 DTS。**
- 显示：`dsi_oplus20828samsung_amb655x_1080_2400_cmd`，vendor AMB655X，1080×2400、
  command mode、4 lanes、DSC（slice 540×30、2 encoders）、TE GPIO 66、reset GPIO 75、
  vout GPIO 24、bl normal max 2047、bl max 4095；面板 DTS 中的 power-on/off 延时和
  DSC/PHY timing 很多，属于高风险硬件参数，初始 bring-up 不启用该面板驱动。
- 触控：`synaptics_20828@4B`，compatible `synaptics-s3908`，I2C3? 的 0x4B，IRQ GPIO39、
  reset GPIO38；电源 `pm8150_l13`（约 3.0 V）/`pm8150a_l1`（1.8 V）。这些只是确认硬件，
  未在本工程写入/启用。
- 充电：本机有 `qcom,qpnp-smb5`、`oplus,mp2650-charger`（I2C 地址 0x5c）、
  `oplus,rk826-fastcg`、`oplus,bq27541-battery`、`oplus,da9313-divider`、`halo,hl6111r`
  等节点；它们含大量电流/电压/热表。**没有任何一个进入本工程的首启配置或已写路径**；
  以后逐项审计前全部禁用。不要套用 Y700/K40S 的 SMB5/电池/PDO 数值。
- USB：`ro.boot.usbcontroller=a600000.dwc3` 与 DWС3 节点对应；USB Type-C/PD/mux 拓扑与
  供电必须从本 DTS 与后续只读实测审计，初始不启用任何高电压/OTG 提流。
- Wi‑Fi/BT：QCA6390、多路电源/GPIO；初始不启用射频。
- 音频：WCD938x + 两个 TFA98xx（地址 0x34/0x35，复位 GPIO 91/99，供电/范围属性在 vendor
  DTS）；初始不启用音频功放/编解码器写路径。

## 5. 与官方源码的对应（exact-605）

- `OnePlusOSS/android_kernel_oneplus_sm8250` 分支
  `oneplus/sm8250_u_14.0.0_op9r` 中，**`98d452cade9cddef5472fe96e878eebd5a3f61f7`** 的提交
  说明是 `Synchronize code for OnePlus LE2100_14.0.0.605(CN01)`，与本机版本完全匹配；
  基于 QCOM `LA.UM.9.12.1.R1.11.00.00.893.009`，Android 内核 4.19.157。WSL 官方参考已检出
  此 commit。分支原 tip `b339700f...` 是其后的 LE2101_14.0.0.2401(EX01) 同步提交，
  两者差 1 提交/6 文件；不是本次硬件参数基准。
- `OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8250` 同分支 HEAD
  当前为 exact-605 `9f7e39681a3a0d2696624321aa458cb088f00b5c`，本地路径
  `D:\GitHub\op9r-ref-official-devicetree-u14`；包含 `vendor/qcom/proprietary/devicetree-4.19/20828`
  的 `kona-mtp-overlay.dts`、`kona-mtp.dtsi`、panel/touch/regulator/charger 等 vendor 源码。
- 官方 kernel 完整工作副本在 WSL ext4：
  `/home/river/op9r/refs/official-kernel-u14`（Windows 无法完整检出 `aux.c` 保留名，所以
  `D:\GitHub\op9r-ref-official-kernel-u14.git` 保留为 bare 镜像）。

## 6. 仍未获得的本机证据 / 下一步

- 从手机当前分区直接读回的 boot/dtbo SHA（需要只读回读路径/授权，非当前 shell 权限）。
- 原厂实际运行时填充的 `/memory`、`/chosen`、`/proc/cmdline` 和 regulator/PMIC 初始状态；
  后续如要读取需只读方式（如获授权的临时 recovery）或从可信社区 dump 对照；不猜写。
- 任何 mainline 启动结果。本文档只证明“这台机器的原厂固件是什么、候选 DTS 来自哪里”。
