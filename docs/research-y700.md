# Y700（TB-9707F）移植方法调研 —— 面向 OnePlus 9R / lemonades

> 调研时间：2026-12-23（Asia/Shanghai）。只读阅读 `D:\GitHub\Y700`，未构建、未运行、
> 未对任何手机执行命令，也未修改 Y700 或其它参考目录。本文是**方法、结构、候选补丁**
> 的调研，不是 OnePlus 9R 的本机硬件证据。
>
> 适用对象：OnePlus 9R（`lemonades`，`LE2100`，SM8250-AC）。9R 当前仍处于阶段 0，
> **没有已验证的主线启动**。本文出现的所有电压、电流、时钟、GPIO、时序、PDO、
> regulator、背光、面板和相机参数都是 **Y700 的数值**，对 9R 只是“不可照抄”的案例，
> 不得因为它们写在 Y700 的已运行源码里就进入 9R 的可运行镜像。

**复用等级标记**

| 标记 | 含义 |
|---|---|
| **A：可直接复用** | 纯软件/工程方法，与板级电气参数无关；仍要按 9R 的路径和文件名改写。 |
| **B：候选，须按 9R 本机证据核实** | SM8250 公共驱动/配置/结构；只有 9R 的 DTBO、官方源码或本机只读实测确认同一硬件/同一行为后才能启用，并需实机逐项验证。 |
| **C：仅参考，禁止照搬** | Y700 板级数值、DTS、面板/触控/充电/相机策略、以及带有 Y700 专有数值的“已验证”经验。 |

---

## 1. 结论摘要

1. **Y700 的最终基线**：上游 Linux **v7.3.10**（`ea5adf2e9e93`）+ ShioUmiusi 48 个编号补丁中
   应用 46 个（跳过 0019、0027）+ 本工程 14 个补丁 `0049`–`0062`，共 60 个补丁提交；
   最终 tag `y700-7.3.10-r3` / 别名 `y700-7.3.10-camera14-final`，内核 `7.3.10-y700 #58`，
   WSL 源码 HEAD `0bfcc8236`。最终 boot_a 为
   `artifacts/boot/boot-y700-7.3.10-camera14.img`。
2. **最值得复用不是某个数值，而是“最小配置 → 单变量 → 实机验证 → 记录”的工程方法**：
   - 全量 `=y` 的新 config 曾在 simplefb 之前的 16 个早期 initcall 附近挂死；改用旧的最小
     config 先启动，再按子系统小批量 `=y` 增加，最终定位/绕开问题。9R 应从最小 config
     起步，不要直接复制 Y700 最终 config。
   - Y700 的打包/初始化链路：主线 DTB 放在 boot.img 的 DTB 段（`DTC_FLAGS=-@`），
     0x180000 字节对齐包装 Image，`LOCALVERSION=` 必须为空，极简静态 init 的 initramfs
     只做挂载根文件系统并 `switch_root`。这些**方法**可复用，前提是 9R 的 boot header、
     ABL 加载地址、根分区和 ABL/DTBO 行为已逐项核实。
3. **Y700 最终的 ABL-DTB 方案不能原样搬到 9R**：Y700 删除了内核内嵌 DTB，把主线 DTB
   放进 boot.img 的 DTB 段，并把 Y700 自己的 `dtbo_a` 换成匹配其 `qcom,board-id = <0x2010008 0>`
   的 434 B 占位 overlay，让 ABL 填 `/memory`、`/chosen/bootargs`、initrd 与 KASLR seed。
   这涉及 Y700 的 dtbo 分区；9R 当前规则是**不改未审计的启动分区、不能从其它机型照搬
   board-id/overlay**。9R 是否/如何走 ABL-DTB 路线必须先作为单独课题审计。
4. **Y700 的 DTS 只能当结构模板**：`sm8250.dtsi` + `pm8150*.dtsi` 提供公共 SoC/PMIC 节点，
   板级 `.dtsi` 通过 `&label` 覆盖。9R 的 panel、触控、供电轨、reset GPIO、PDO、声卡、
   功放、WiFi/BT enable、传感器矩阵与相机都必须来自 9R 自己的 DTBO/官方源码/固件。
5. **补丁分两类看**：SM8250 公共 IP 的驱动修复（DSI 7nm、DPU、dispcc、qcom-pmic-typec、
   nb7vpq904m、q6dsp/wcd938x 的通用 bug、IRIS）可列为 **B 类候选**；但具体是否适用取决于
   9R 是否有同一 IP 版本、同一 PHY 拓扑、同一 codec/功放/redriver。Y700 的 panel/touch/
   charger policy/camera/ALSA 板级 DTS 和数值属于 **C 类**。
6. **安全教训（只引用教训，不引用数值为 9R 的许可）**：
   - PM8150B 的 FV 步进是 `3600 mV + 10 mV/step`，PMI8998 公式会把 4.48 V 算成约
     4.93 V；Y700 明确禁止打开 `set_float_voltage=1`。9R 连 Y700 的充电驱动也不应启用。
   - 充电器驱动“默认只读”的早期实现仍会因 USB 插入 IRQ 调度 ICL 写入，后来 Y700 才补成
     真正只读；9R 初始 bring-up 应把 `CONFIG_CHARGER_QCOM_PM8150B` **整个关闭**，更不传
     `init_hw=1`、`stock_policy=1`，也不改 `CURRENT_MAX`。
   - 判断充电是否工作必须同时看 `bq27xxx` 的 `status/current_now/capacity` 与 PMIC 的
     ICL/AICL 状态（Y700 曾出现 `status=Charging` 但 AICL 卡 500 mA、电池实际放电）。
     不要用写 FV/FCC/ICL 来“修”它；Y700 先拔插、最后重启恢复正常。
   - 不要在 amp runtime suspend 时裸 I2C 读写 CS35L45；不要把 KTZ8866 的
     `kinetic,enable-lcd-bias` 等其它板属性写进去（会覆盖 bootloader 的 bias）。
   - USB-C DP 4-lane 满载与 USB3 不能在同一 C/E pin assignment 同时用；这是物理限制，
     不是可以靠 DTS 修好的软件问题。
7. **9R 的当前动作建议**：先完成本机 DTBO/固件哈希与官方 `u_14.0.0_op9r` 源码对照，
   再在独立 v7.3.10 树写最小 DTS/config、做静态/QEMU 构建验证；真机写入前必须逐次取得
   用户授权。Y700 的 `work/flash_boot.py`、`work/build_final.sh` 等脚本写死了 Y700 的
   本机路径、连接信息或凭据（可能含真实用户名/地址/私钥路径），**不能直接复制**；本文
   一律以 `<user>`、`<IP>` 占位。

---

## 2. 已阅读的文件与证据来源

| 路径（相对 `D:\GitHub\Y700`） | 用途 |
|---|---|
| `README.md`、`AGENTS.md` | 最终 r3/#58 状态、安全红线、文档隐私约定 |
| `docs/safety.md` | 硬件安全最高原则、参数权威顺序 |
| `docs/status.md` | 完整时间线、失败记录、最终充电/dmesg 审计 |
| `docs/lessons-learned.md` | §1–§17 经验集中版（构建、显示、音频、USB、相机、充电） |
| `docs/ubuntu-install.md` | Ubuntu 26.04.1 ARM64 rootfs、ext4、SSH、qbootctl、GDM |
| `docs/sensors-video.md` | SLPI 传感器栈、IRIS 视频、A2DP、GPS 缺失 |
| `docs/boot-optimization.md` | ABL-DTB、Image 对齐包装、initramfs 精简、启动优化 |
| `docs/charging.md` | 本机 DTBO 参数、充电驱动安全审计、PDO、AICL 排障 |
| `patches/README.md` | 62 个补丁的逐项审计与最终状态 |
| `patches/0001…0062-*.patch` | 按主题抽取补丁内容（显示、触控、USB、充电、音频、IRIS、传感器、相机） |
| `patches/userspace/0003-…`、`0005-…` | iio-sensor-proxy 3.9 广播修复（原 0004 90° 矩阵补丁已删除） |
| `kernel/config/y700-abl-lean.config` | 最终配置 |
| `kernel/dts/sm8250-lenovo-tb9707f.dts`、`.dtsi` | 板级 DTS 结构（仅结构参考） |
| `kernel/initramfs/init.c` | 极简静态 init |
| `scripts/build_boot.sh`、`wrap_image.py`、`pack_boot.py`、`build_initramfs.py` | 构建/包装/initramfs 打包 |
| `work/build_final.sh`、`build_r2_clean.sh`、`pack_stage.sh`、`flash_boot.py` | 最终构建、clean rebuild、打包与刷机方法（仅读，不复制其本机路径） |
| `rootfs/`（`sensors/`、`gdm/`、`camera/`、`NetworkManager/`、`etc/`） | 用户态服务/配置示例；绝大多数是 Y700/GNOME 专属 |
| `docs/camera-bringup.md`、`docs/camera-isp-dsp-research.md` | 只读浏览：相机为高电流外设，9R 应最后处理 |

没有修改上述文件；本文不摘录任何真实用户名、密码、IP、MAC、序列号或邮箱。Y700
`work/` 下部分脚本包含 Y700 本机的具体路径/访问配置，读者不要把它们当作模板直接运行。

---

## 3. 主线 Linux 7.3.10 构建（Y700 的可复用工程方法）

### 3.1 基线与源码布局

- 上游 v7.3.10 基线：`ea5adf2e9e93`。
- Y700 在 WSL Ubuntu 26.04 的 ext4 源码树中开发（文档用 `/home/<user>/y700/linux` 占位），
  分支 `y700-7.3.10`，`O=build-next` 为最终构建目录；另有 `O=build-gcc` 作为 GCC 对照。
- 用户侧的 `D:\GitHub\linux-7.3` 当前是 Y700 分支且有工作树改动。9R 必须从干净的
  `ea5adf2e9e93` 另建独立分支/独立 WSL ext4 树，**不要覆盖/清理 Y700 的树，也不要在
  `/mnt/d` 的 NTFS 路径直接构建**（大小写冲突）。
- 补丁来源分两层：ShioUmiusi 的 48 个编号补丁（`0001`–`0048`），其中应用 46 个；
  Y700 自己的 `0049`–`0062` 14 个补丁。`0027` 在 v7.3.10 上游已包含；`0019`
  （`qcom_smbx` SMB5 充电写路径）因冲突和安全原因未应用。`0004` 的内嵌 DTB 交换部分
  被后来的 `0049`（ABL-DTB）取代。`patches/userspace/` 另有 2 个 iio-sensor-proxy 补丁。
- Shio 补丁在 Y700 上是用 `git am` 应用的；9R 不能盲目套用全部 46 个，尤其不能把 Y700
  板级 DTS 补丁（0003、0049、0051、0054、0056、0058、0060）当作本机资料。

### 3.2 构建命令与关键点

`work/build_final.sh` 的流程（9R 仅参考方法，不直接运行）：

```bash
cp kernel/config/y700-abl-lean.config build-next/.config
make ARCH=arm64 LLVM=1 O=build-next olddefconfig
make ARCH=arm64 LLVM=1 O=build-next DTC_FLAGS=-@ qcom/sm8250-lenovo-tb9707f.dtb
make ARCH=arm64 LLVM=1 O=build-next LOCALVERSION= Image
```

要点：

- 工具链为 Clang 23 + LLD，配置启用 `CONFIG_LTO_CLANG_THIN=y`；另有 `build_r2_clean.sh`
  用新的空 `O=` 目录做 clean rebuild。**发布前 clean rebuild**，并确认 `uname -r` 的
  build 号变化不代表源码回退。
- `CONFIG_LOCALVERSION="-y700"` 给 `uname -r` 加 `-y700`；**make 命令行必须带
  `LOCALVERSION=`（空）**，否则未打 annotated tag 时 `setlocalversion` 会追加 `+`。
  9R 应设定自己的版本后缀（例如待定的 `-lemonades`），不要沿用 `-y700`。
- DTB 需要 `DTC_FLAGS=-@` 生成 `__symbols__`，因为 ABL 要应用 overlay 并把这些符号用于
  `/memory`、`/chosen` 等；若 9R 不采用 ABL-DTB 路线，则这条需重新评估。
- 最终 config 文件是 `kernel/config/y700-abl-lean.config`；另有历史
  `y700-display.config`、`y700-old-*.config`，**不要拿错**。每次改 config 要同时更新
  `kernel/config/…` 与构建目录 `.config`，再 `olddefconfig`。
- WSL 内没有把驱动作为模块自动加载的机制（生产 initramfs 只有 `init` 与固件，没有
  modules/no modprobe）。Y700 最终把启动链所需驱动都设为 `=y`。9R 最小 initramfs 若也
  不带模块，必须预先确认依赖都已编入；否则先加载模块的方案要另行设计。

### 3.3 Y700 最终 config 中值得逐项审查的条目（不是 9R 的默认值）

以下只是帮助 9R 列出“需要决定/核实”的清单；每项是否对 9R 适用要由 9R 硬件和证据决定：

- 版本/构建：`CONFIG_LOCALVERSION="-y700"`（9R 改名）、`CONFIG_LTO_CLANG_THIN=y`、
  `CONFIG_INIT_STACK_NONE=y`、`CONFIG_UCLAMP_TASK=y`、`CONFIG_UCLAMP_TASK_GROUP=y`、
  `CONFIG_DEBUG_INFO=y`、`CONFIG_LOGO=n`、SQUASHFS XZ/LZ4/LZO/ZSTD 多线程。
- 启动/基础：`CONFIG_POWER_RESET_QCOM_PON=y`、`CONFIG_INPUT_PM8941_PWRKEY=y`、
  `CONFIG_RTC_DRV_PM8XXX=y`、`CONFIG_QCOM_TSENS=y`。
- Display：`CONFIG_DRM_MSM`、`CONFIG_DRM_PANEL_NOVATEK_NT36523`（Y700 面板专用，9R 不适用）、
  `CONFIG_QCOM_DISPCC`/`QCOM_GPUCC`、`CONFIG_DRM_MSM_DSI`、`CONFIG_DRM_AUX_HPD_BRIDGE`、
  `CONFIG_TYPEC_DP_ALTMODE`；这些中的“选什么”由 9R 的显示拓扑决定。
- USB/Type-C：`CONFIG_TYPEC_QCOM_PMIC=y`、`CONFIG_TYPEC_TCPM=y`、
  `CONFIG_TYPEC_MUX_NB7VPQ904M=y`（9R 是否同款 redriver 待查）、
  `CONFIG_TYPEC_DP_ALTMODE=y`、`CONFIG_REGULATOR_QCOM_USB_VBUS=y`（Y700 从 `=m` 改成 `=y`
  才解除 typec probe defer）、`CONFIG_PHY_QCOM_QMP_USB_DP`（名称以 7.3.10 实际为准）。
- DSP/remoteproc/音频：`CONFIG_QCOM_FASTRPC=y`、`CONFIG_QCOM_Q6V5_PAS=y`（ADSP/SLPI/CDSP）、
  `CONFIG_QCOM_APR=y`、`CONFIG_QCOM_SMD_RPM=y`、`CONFIG_SOUNDWIRE=y`、`CONFIG_SOUNDWIRE_QCOM=y`、
  `CONFIG_SND_SOC_QDSP6*` 系列、`CONFIG_SND_SOC_SM8250=y`、`CONFIG_SND_SOC_WCD938X(_SDW)`
  与 `CONFIG_SND_SOC_CS35L45_I2C`（仅当 9R 确实有同款 codec/功放）、`CONFIG_SND_SOC_QCOM_SDW=y`。
- 网络/蓝牙：`CONFIG_ATH11K=y`、`CONFIG_ATH11K_PCI=y`、`CONFIG_BT_HCIUART_QCA=y`；
  Y700 是 QCA6390，9R 的 WiFi/BT 芯片必须另行核实。
- 视频/相机：`CONFIG_MEDIA_SUPPORT=y`、`CONFIG_VIDEO_QCOM_IRIS=y`、
  `# CONFIG_VIDEO_QCOM_VENUS is not set`（IRIS 与 Venus 抢 `qcom,sm8250-venus`）、
  `CONFIG_VIDEO_QCOM_CAMSS=y`、`CONFIG_SM_CAMCC_8250=y`、`CONFIG_I2C_QCOM_CCI=y`、
  `CONFIG_VIDEO_Y700_CAMERA=y`（仅 Y700 相机，9R 不适用）；`CONFIG_DMABUF_HEAPS_SYSTEM=y`、
  `# CONFIG_DMABUF_HEAPS_CMA is not set`（Y700 的 libcamera 卡在 CMA 52 MB 分配时用的规避）。
- 充电：Y700 最终 `CONFIG_CHARGER_QCOM_PM8150B=y`（默认 `init_hw=0`、
  `set_float_voltage=0`，仅在 cmdline 传 `qcom_pm8150b_charger.init_hw=1
  qcom_pm8150b_charger.stock_policy=1` 时走 stock 策略）、`CONFIG_QCOM_SPMI_ADC5=y`、
  `# CONFIG_CHARGER_QCOM_SMB2 is not set`。**对 9R 的初始 bring-up，这些充电相关项应保持
  未设置/不参与启动，不要复制这个 config 与 cmdline。**

> 9R 原则：最终 config 不是“照抄 Y700 最终清单”，而是从 9R 自己的最少需求重建。
> 每启用一个可能改变供电、时钟、GPIO 状态的选项，都要先在 `docs/` 记录本机证据。

---

## 4. Boot 镜像包装、initramfs 与安装流程

### 4.1 Y700 的 boot.img 事实（仅作格式参考）

- Y700 用原厂 `boot.img` 作 v2 头骨架（stock OTA `.361` 解出）：`ANDROID!` 魔数，header v2，
  page size 4096；原厂 kernel 约 39.6 MB 未压缩 Image、ramdisk 约 1.15 MB；DTB 段 4 个
  FDT；cmdline 约 381 B。ABL 不执行内嵌的 AVB tail/footer，`pack_boot.py` 只保留到 DTB
  pages。
- `scripts/wrap_image.py`：Y700 的 ABL 把 kernel 段加载到 `0xa0080000`，比 2 MiB 边界多
  `0x80000`，内核报 “Kernel image misaligned at boot”。做法是在真实 Image 前加
  `0x180000` 字节前缀（AArch64 分支，占位 NOP，保留有效的 arm64 Image header，把
  `image_size` 加上前缀），使真实 Image 从 2 MiB 对齐地址启动。**该 0x80000/0x180000
  是 Y700 ABL/镜像格式的数值，不是 9R 的；9R 必须先读实际加载地址与其 boot header。**
- `scripts/pack_boot.py <stock_boot.img> <Image.gz> <initramfs.cpio.gz> <mainline.dtb> <out>`：
  从骨架复制 header，写入 kernel/ramdisk/DTB 的长度与 cmdline，按 page 对齐拼接。
  默认 cmdline：`console=tty0 loglevel=4 panic=-1 irqchip.gicv3_nolpi=1`
  （`Y700_CMDLINE_EXTRA` 可追加；Y700 最终 `work/pack_stage.sh` 用它加了充电 cmdline）。
  `irqchip.gicv3_nolpi=1` 是 SM8250 无 ITS 的通用经验（B 类），而是否追加充电参数对 9R
  绝对是否定的，且 9R 的 console 需按本机调试口选择。
- Y700 的 9R 对照提醒：Android 14 的 OnePlus 机型可能使用不同于 v2 的 boot header 或
  `vendor_boot`/`init_boot` 分区布局。**不要假设 `pack_boot.py` 能直接用于 9R**；先解析
  9R 本机当前槽的 boot/vendor_boot/dtb 并核对分区大小（Y700 `boot_a` = 96 MiB）。
- 刷写方法（Y700，仅参考）：只写 `boot_a` → 回读 SHA256 → 重启 → **等约 30–35 s** 再查
  `uname -a`/`uptime`，不要相信 0.5 s 内出现的旧 SSH 会话；Windows 下 fastboot 用 Python
  `subprocess` 超时并 kill，不用 shell `timeout`（会留僵尸占用 USB）；需要回滚镜像。Y700
  后期规范为只写 `boot_a`，未写 slot b、vbmeta；但历史上 ABL-DTB 迁移曾写入 Y700 的 `dtbo_a`（见下一节），不能把“只写 boot_a”误当成完整历史。
  9R 在真机写入前必须再次取得用户当次授权并核对 slot、分区大小、镜像 SHA。

### 4.2 关于 ABL-DTB 与 dtbo 的重要限制

- Y700 的最终 ABL-DTB 路线记录在 `docs/boot-optimization.md`：删除板级 DTS 中全部 `/memory`
  硬编码；`sm8250-lenovo-tb9707f.dtb` 用 `-@` 编译后放在 boot.img 的 DTB 段；
  `setup.c` 不再切换到内嵌 DTB（`y700_dtb.S`、`.y700_dtb` 段被删除，由 `0049` 完成）；
  `dtbo_a` 换成 434 B 占位 overlay（匹配 `qcom,board-id = <0x2010008 0>`、target `<&soc>`，
  只加无害属性），ABL 随后填 `/memory`、`/chosen/bootargs`、`linux,initrd-start/end`、
  `kaslr-seed`。实机 `/proc/device-tree/memory/reg` 读出 3 个 bank，`MemTotal` 约
  11.8 GB，Kernel code 在 `a0200000` 附近。
- Y700 当时给了 `dtbo_a` 整分区 25,165,824 B 备份；**这属于 Y700 的历史实验，不是 9R
  可照抄的流程**。9R 项目的安全规则明确把 dtbo 等未审计启动分区列为不看当次授权不得
  写入的对象，而且 9R 的 `qcom,board-id`、overlay 结构、ABL 是否同样填充 `/memory`
  都未知。若 9R 需要 ABL-DTB，必须单独立项：先只读提取 9R 当前槽 DTBO、分析 board-id 与
  overlay 目标、评估不改 dtbo 的替代路线（例如保留内核内嵌 DTB 的旧方法 `0004`，但也要
  有自己的内存/保留区证据），并取得用户明确授权。
- 9R 不要直接套用 Y700 的 `qcom,board-id`、dtbo 备份文件、`artifacts/boot/dtbo-*.img`
  或占位 overlay；也不要根据 Y700 的成功推断 9R ABL 的字段兼容性。

### 4.3 极简 initramfs（A 类方法 + 大量板级依赖）

- `scripts/build_initramfs.py` 用 Newc cpio + gzip 生成 initramfs：`/init` 是
  `kernel/initramfs/init.c` 用 `aarch64-linux-gnu-gcc -static -Os -s` 编译的静态 ELF；
  没有 BusyBox、脚本、telnetd、udhcpd、RNDIS/ACM gadget、等待 UDC、交互 shell。
- `init.c` 的行为：挂载 devtmpfs/proc/sys/tmpfs `/run` → 在 `/dev/sd{a..f}18` 中找第一个
  存在的块设备 → 以 ext4 只读挂载到 `/sysroot` → 检查 `/usr/lib/systemd/systemd` 存在 →
  移动 `/dev`、`/proc`、`/sys`、`/run` → `switch_root` → `execve` systemd。失败时写
  `/dev/kmsg` 并 sleep/重试，**从不写块设备**。
- **`/dev/sd?18` 是 Y700 的根分区位置**（第一 UFS LUN 的 userdata，`sda18`）；9R 的
  GPT/UFSP LUN 编号不同。9R 应按 `PARTLABEL`/`PARTNAME`/ext4 label/`/dev/disk/by-partlabel/`
  确认自己的根分区，不能照抄候选列表。9R 的 initramfs 在审计前也不应默认架设
  RNDIS/ACM — 那是 Y700 救援镜像的调试脚手架。
- 当前 `build_initramfs.py` 的固件清单（Y700 专用，9R 要换成本机固件）：
  `novatek/nt36523.bin`、`qcom/a650_gmu.bin`、`qcom/a650_sqe.fw`、
  `qcom/sm8250/{a650_zap,adsp,slpi,cdsp,venus}.mbn`、`qca/htbtfw20.tlv`、`qca/htnv20.bin`、
  `ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin`、`regulatory.db`、`regulatory.db.p7s`。
  这些是 Y700 的固件/机型组合；9R 必须从自己的 OTA/vendor 分区和可信 linux-firmware 取得
  自己的固件，不能用 Y700 的二进制。
- 一个可复用的固件兼容性经验：Y700 原厂 `a650_sqe.fw` v93 被主线要求 ≥0x95 拒绝（-EPERM），
  换用 kernel.org linux-firmware 的新 `qcom/a650_sqe.fw`、`a650_gmu.bin` 后工作；这是
  “固件版本与驱动匹配”的通用检查项（B 类，需在 9R 确认 GPU 固件版本与哈希）。
- 旧 Y700 initramfs 曾在没有 USB host 时前台打开 `/dev/ttyGS0` 导致卡在 `switch_root` 前；
  生产 initramfs 最终把 tty gadget 全删掉，仅留最小挂载逻辑。9R 若做调试 initramfs，所有
  串口/USB gadget 等待都要非阻塞，或不要放进生产镜像。

### 4.4 Ubuntu 26.04.1 ARM64 rootfs（方法可借鉴，GDM/GNOME 细节不可套用）

- Y700 用 K40S 已校验的 Ubuntu 26.04.1 ARM64 cloud rootfs（`ubuntu-26.04-server-cloudimg-
  arm64-root.tar.xz`，252,029,536 B，SHA-256 `722bea491c5dfe058fb29a44a5d28380648e68ad0359a030c7af89961e41298b`）。
  Rootfs 放在 `/dev/sda18`（userdata，约 244 GB），先用 4 GiB ext4 镜像（
  `mkfs.ext4 -L y700-tablet -m1 -d rootfs`），首启后 `resize2fs -p /dev/sda18` 扩到全盘；
  `/etc/fstab` 用 label 挂载；`/etc/os-release` 为 Ubuntu 26.04.1 LTS。
- 需要提前处理的 cloud image 坑（A 类方法）：
  - 预生成 `/etc/ssh/ssh_host_{ed25519,ecdsa,rsa}_key(.pub)`，否则首次 TCP 触发
    `ssh.socket` 后 sshd 起不来、22 端口 refused；
  - `touch /etc/cloud/cloud-init.disabled`（无 metadata 的镜像不需要 cloud-init）；
  - mask 掉 snapd、lxd-installer、open-vm-tools、ModemManager、apport、e2scrub_reap、
    secureboot-db、multipathd、systemd-binfmt 等不需要服务；
  - mask `systemd-networkd-wait-online.service`、`NetworkManager-wait-online.service`，
    覆盖 `systemd-user-sessions.service` 去掉对 network/remote-fs 的排序，避免无 PC 启动
    被 2 分钟等网超时挡住 GDM；
  - 预置 root 登录/SSH key 的方式只供 Y700 自身调试，**9R 不复用其密钥、密码或账户**，
    不在仓库记录任何凭据。
- Y700 之后安装 `ubuntu-desktop-minimal` + GNOME/Wayland/Vulkan/Turnip、使用 GDM；这属于
  **Y700 的桌面选择**。9R 目标是 **Ubuntu 26.04.1 + Phosh**：可复用 Ubuntu base、systemd、
  networkd/NetworkManager 冲突排查、firmware 目录这类通用部分；不可复制
  `rootfs/gdm/monitors.xml`、GDM autologin 配置、Y700 的 NetworkManager/环境配置或
  GNOME 息屏/自动旋转/自动亮度策略（其中多份文件带 Y700 的 rootfs/硬件路径）。
- Y700 装了 `qbootctl` + `tb9707f-boot-successful.service`（每次启动 `qbootctl -m` 标记
  slot 成功），并明确不要用 Linux `qbootctl -s`（会破坏 A/B GPT type GUID）。这是 Y700 的
  A/B 回退管理方法；9R 的 slot 结构、boot 分区、成功标记策略必须先查清，不能直接装
  `tb9707f` 服务。
- 9R 的 userdata/根分区布局、A/B 槽位、该不该格式化 userdata 都是未知；本项目安全规则
  要求对真机的格式化/写分区单独授权。**不要因为 Y700 用 `/dev/sda18` 就在 9R 上 `dd`。**

### 4.5 9R 应如何改写这些脚本（A 类清单）

- `wrap_image.py` / `pack_boot.py` 只作为算法参考；先写 9R 自己的 `unpack_bootimg`/`dtc`
  静态解析，核对 header version、page size、kernel load address、DTB 段与分区大小，再决定
  是否需要对齐包装以及如何拼 boot.img。
- `init.c` 的 root 发现逻辑改为 9R 的分区命名/标签；initramfs 固件列表改为 9R 自己的文件。
- `build_final.sh` / `pack_stage.sh` 的目录、`LOCALVERSION`、DTB 文件名、内核版本后缀全部
  换成 9R；**去掉 `Y700_CMDLINE_EXTRA` 的充电策略参数**。
- 真机写入脚本中不要复用 Y700 的任何主机、用户、私钥或远程路径。

---

## 5. SM8250 公共 DTS 结构与 Y700 板级节点

### 5.1 Y700 的 DTS 组织

- `kernel/dts/sm8250-lenovo-tb9707f.dts` 只负责根节点：`model = "Lenovo Legion Y700
  (TB-9707F)"`、`compatible = "lenovo,tb9707f", "qcom,sm8250"`，并给 `&display_panel`
  设置 `compatible = "lenovo,tb9707f-nt36523", "novatek,nt36523"` 与 `status = "okay"`。
- `kernel/dts/sm8250-lenovo-tb9707f.dtsi` 先 `#include "sm8250.dtsi"`、
  `"pm8150.dtsi"`、`"pm8150b.dtsi"`、`"pm8150l.dtsi"`，再用 `&label` 覆盖几十个子系统。
  公共 SoC/PMIC 节点来自上游；板级的 regulators、reserved-memory、panel/touch/charger/
  audio/wifi/BT/camera 覆盖在 Y700 的 dtsi 里。
- 可复用的结构方法：板级文件只写差异；用 `&mdss`、`&usb_1`、`&slpi` 等标签引用公共节点，
  不复制整个 `sm8250.dtsi`。9R 也应从 9R 自己的上游/官方 dtsi 出发，用 `&label` 覆盖。
- 板上还删除了一些 Y700 不需要/未验证的节点（`/delete-node/ &adsp_mem` 等 history 中的
  reserved-memory 调整、`&i2c0` disabled、`&i2c13` 只用速率不禁用等）。这些是 Y700 内存
  布局和总线扫描的结果，9R 不能照做；9R 必须有自己的 `reserved-memory`/UFS 证据。

### 5.2 公共节点与 Y700 的板级细节（9R 逐一判断）

| 子系统 | 公共节点（Y700 用法） | Y700 的板级属性/数值（**仅参考，C 类**） | 对 9R 的判断 |
|---|---|---|---|
| 显示控制器 | `&mdss`、`&mdss_dsi0`、`&mdss_dsi1`、`&mdss_dsi0_phy`、`&mdss_dsi1_phy`、`&mdss_dsi0_out`、`&mdss_dsi1_out`、`&dispcc` | `status="okay"`；`qcom,dual-dsi-mode; qcom,sync-dual-dsi; qcom,master-dsi`；`phy-type=<PHY_TYPE_CPHY>`；`data-lanes=<0 1 2>`；`vdda-supply=<&vreg_l9a_1p2>`、PHY `vdds=<&vreg_l5a_0p88>`；panel `vddio=<&vreg_l14a_1p88>`、`vdd=<&vreg_l11c_3p0>`、`lab=<&lab>`、`ibb=<&ibb>`、`reset-gpios=<&tlmm 75 GPIO_ACTIVE_LOW>`、`rotation=<90>` | DSI 拓扑/PHY 类型/lane/dual-DSI/panel 驱动 IC/供电轨/reset/rotation **全部需 9R DTBO**；审计前 `mdss`/DSI/panel 保持 disabled，不能把 Y700 `mdss_dsi0`/`mdss_dsi1` 改成 9R 用。 |
| 背光 | `&i2c5` 下 `backlight@11`（`kinetic,ktz8866`，`enable-gpios=<&tlmm 62 GPIO_ACTIVE_HIGH>`） | `ktz8866` 的 max_brightness 2047 等；**明确不要加** `kinetic,current-num-sinks`、`kinetic,enable-lcd-bias` 等从 Xiaomi Pad 5 Pro 抄来的属性（见 §6） | 9R 背光 IC、bus/address、亮度上限/电流档位均未知；高电流外设，初始禁用。 |
| 触控 | `&spi14` 下 `touchscreen@0`：`compatible="novatek,NVT-ts-spi"`、`spi-max-frequency=<15000000>`、`irq-gpios=<&tlmm 39 GPIO_ACTIVE_LOW>`、`touchscreen-size-x=<1600>`、`size-y=<2560>`、`firmware-name="novatek/nt36523.bin"`、`novatek,swrst-n8-addr=<0x3f0fe>`、`novatek,spi-rd-fast-addr=<0x3f310>`、`panel=<&display_panel>` | 依赖 0017 NT36523 SPI 驱动 + 0031 把 HW init 延迟到 panel enabled 的 panel follower 机制；有 `novatek,pen-support`、`novatek,wgp-stylus` | 9R 触控 IC/总线/地址/IRQ/时序/固件以及是否 `panel` follower 均未知，不能套用 NT36523。 |
| 充电/电量计 | `&pm8150b_charger`、`&pm8150b_typec`、`&pm8150b_vbus`、`&i2c15/fuel-gauge@55`、根下 `battery` | `battery`：`simple-battery`，`voltage-max-design-microvolt=<4480000>`、`voltage-min=<3870000>`、`charge-full-design-microamp-hours=<6550000>`、`energy-full=<25283000>`；`bq27z561` `reg=<0x55>` 在 i2c15；`pm8150b_vbus` `regulator-min-microamp=<500000>`、`max=<3000000>`；typec connector `power-role="dual"`、`data-role="dual"`、`op-sink-microwatt=<10000000>`、`sink-wait-cap-time-ms=<620>`、`source-pdos=PDO_FIXED(5000,3000,…)`、`sink-pdos=5V/3A+9V/3A+12V/2.25A` | **全部是 Y700 电池/PDO/VBUS 数值，禁止照抄。** 9R 从本机 DTBO 提取 SMB5/PD/电池 profile，初始不带 charger 驱动、不改 PDO、不启用 source/OTG；`bq27xxx` 只读也必须先在 9R DTBO 核对 bus/address/电池 profile。 |
| USB 3 + DP | `&usb_1`、`&usb_1_dwc3`（`dr_mode="otg"`、`usb-role-switch`、`role-switch-default-mode="host"`）、`&usb_1_qmpphy`（`mode-switch`、`orientation-switch`、`vdda-phy=<&vreg_l18a_0p9>`、`vdda-pll=<&vreg_l9a_1p2>`）、`&usb_1_hsphy`（`vdda-pll=<&vreg_l5a_0p88>`、`vdda18=<&vreg_l12a_1p8>`、`vdda33=<&vreg_l2a_3p1>`）、`&usb_1_dwc3_hs_out`、`&usb_1_qmpphy_out`、`&mdss_dp`、`&mdss_dp_out`、`&usb_1_qmpphy_dp_in` | `&usb_1_qmpphy` 不再写 `qcom,select-utmi-as-pipe-clk`（会让 SS 不能训练）；`&mdss_dp_out` `data-lanes=<0 1 2 3>`、`link-frequencies=<1620000000 2700000000 5400000000 8100000000>`；连接 `&pm8150b_typec` connector 的 `ports/port@0..2`；`altmodes/displayport` 的 `svid=<0xff01>`、`vdo=<0x00001c46>`；起始 role host 是 Y700 平板用途，不是 9R 的规则 | 9R 默认 data role/是否支持 DP/使用哪些 PHY/哪些供电**未知**；不能照搬 host 默认、source PDO、DP 4-lane 或 VDO。若 9R 是手机，最保守是保持 bootloader 留下的连接状态并按本机 DTBO 审计后再启用 Type-C。 |
| Redriver | `&i2c4` 下 `typec-mux@19`：`compatible="onnn,nb7vpq904m"`、`reg=<0x19>`、`retimer-switch`、`orientation-switch` | Y700 vendor 标定：`onnn,eq=<4 6 6 4>`、`onnn,flat-gain=<2 3 3 2>`、`onnn,loss-match=<3 3 3 3>`、`onnn,output-comp=<3 3 3 3>`（通道 A B C D）；vendor 第二组 flat-gain 0x030300 会把 A/D 置 0 导致 480M，未用 | 均衡/增益是信号完整性板级标定，**不得复制**。9R 是否有 nb7vpq904m、其 I2C 地址/port 映射需要本机 DTBO。 |
| 音频 | `&wcd938x`（`compatible="qcom,wcd9385-codec"`）、`&swr1`/`&swr2`、`&rxmacro`/`&txmacro`/`&vamacro`、`&sound`、`&q6asmdai`、`&q6afedai`、`&i2c4` | `sound`：`compatible="qcom,sm8250-sndcard"`、`model="Lenovo Legion Y700 - TB-9707F"`，固定 `mm1/mm2/mm3`、`wcd-playback/capture`、`va-capture`、`cs35l45-playback` DAI links；`wcd938x`/`swr` port mapping；`cs35l45_1@30`、`cs35l45_2@31`（`reset-gpios=<&tlmm 131 GPIO_ACTIVE_HIGH>`、`interrupts=<68 IRQ_TYPE_LEVEL_LOW>`、`vdd-a=<&vreg_s4a_1p8>`、`cirrus,firmware-uid="spk1"/"spk2"`） | 9R 的 codec/功放/麦克风/SWR 拓扑与所有 GPIO/供电必须另查；Y700 的 `&sound` 路由和设备树不能复制。通用 Q6DSP/SoundWire driver 修复（见 §6.3）才是候选。 |
| WiFi/BT | `&pcie0`、`&pcie0_phy`、`&pcieport0` 下 `wifi@0`、`&uart6` 下 `bluetooth`、`&tlmm` 的 `wlan_en_state`/`bt_en_state`、`qca6390-pmu` 的 regulators、`vddpe_3v3` | QCA6390：`wifi@0 compatible="pci17cb,1101"`，9 路 `vdd…-supply`；蓝牙 `compatible="qcom,qca6390-bt"`；EN pins `gpio20`/`gpio21`，bootloader 已上电的电压轨用 `qca6390-pmu` 子 regulator | 9R WiFi/BT 芯片与供电、enable GPIO、PCIe/UART 路由均未知；不要复制 QCA6390 配置。 |
| 传感器 / video 固件 | `&adsp`、`&slpi`、`&cdsp`、`&venus`（`firmware-name="qcom/sm8250/{adsp,slpi,cdsp,venus}.mbn"`、`status="okay"`）、`&gpu`、`&gmu`、`&gpu_zap_shader` | 0056 将 `&slpi`、`&cdsp`、`&venus` 打开；FastRPC 用 SLPI Sensor Core；Y700 的 SLPI 传感器配置在 vendor 分区 `/usr/share/qcom/sm8250/Lenovo/tb9707f/`（不是仓库内的通用值） | 9R 的 DSP/ADSP/SLPI 固件、FastRPC 节点与传感器 registry 必须来自 9R 固件；`&venus`/IRIS 是 SM8250 公共 IP 的候选，但固件要用本机版本，且先审计。 |
| 存储/电源键/温控/CPUFreq | `&ufs_mem_hc`、`&ufs_mem_phy`、`&sdhc_2`、`&pon`/`&pon_pwrkey`/`&pon_resin`、`&pm8150_gpios`、`&cpu7_opp_table`、`/thermal-zones` | `ufs_mem_hc` UFS `vcc/vccq/vccq2` 与 max-microamp 均 800000（Y700）；`cpu7_opp22` 3.1872 GHz 补上 SM8250-AC 的 Prime 档；电源键 Volume Up/Game Mode 等 gpio-keys | 9R 同为 SM8250-AC（Snapdragon 870），3.1872 GHz 的 OPP 缺失是 **B 类候选**（需对照 9R 官方 dtsi/LUT 确认）；UFS 电源/时钟、按键 GPIO、SD 卡、温控 trip 都以 9R 证据为准，不得复制。 |

### 5.3 对 9R 的建议 DTS 起点

1. 找 `D:\GitHub\linux-7.3` 的 `arch/arm64/boot/dts/qcom/sm8250.dtsi`、`pm8150*.dtsi`；
   检查 7.3.10 是否已有 OnePlus 9R/lemonades 的主线 DTS；无论有没有，都只把它当**候选**。
2. 从 9R 当前固件的 boot/dtb/dtbo 与官方 `OnePlusOSS` 的 `op9r` 源码/DTS 里提取：
   model/compatible、PMIC 型号与标签、 regulator 映射、UART console、UFS、按键、USB/Type-C
   拓扑、面板/触控、音频、WiFi/BT、传感器、DSP 固件名。
3. 第一阶段只启用“能把日志打出来并且能挂根”的最小节点；所有会改变供电/时钟/复位的
   节点先保持 disabled（或不在 DTS 中出现）。
4. 用本地 `dtc` 编译检查、`make olddefconfig` 检查 Kconfig 依赖；做 QEMU/静态检查（能做的
   部分）并保留补丁 diff。**不刷真机。**

---

## 6. 补丁审计与对 9R 的复用判断

> 以下“Y700 已验证”都只是 Y700 实机验证；不能读成 9R 已验证。补丁都存在
> `D:\GitHub\Y700\patches\`，完整 subject 以 `patches/README.md` 为准。

### 6.1 Display / Touch

| 补丁 | 主题 | Y700 状态 | 9R 判断 |
|---|---|---|---|
| `0001`–`0003` | sm8250 DTS 去 unit-address、pm8150l label、加入 Y700 设备树 | 应用 | **C**：Y700 DTS/board-id 专用，不可照搬；9R 自己写 DTS。 |
| `0004` | 用链接进 Image 的 DTB（内嵌 DTB 交换） | 应用，后被 `0049` 取代 | **C/历史**：若 9R 无法走 ABL-DTB，可作为研究入口，但内存布局/保留区要 9R 自己的证据。 |
| `0005` | `drm/msm/dsi/phy/dsi_phy_7nm.c`：为 C-PHY 编程 lane config 并启动 PLL | 应用 | **B（仅 C-PHY 7nm）**：若 9R 面板也是 SM8250 7nm DSI C-PHY，这是候选修复；若是 D-PHY 或其它 PHY，不适用。lane 值属于 Y700 DTBO，不复制。 |
| `0006` | `clk: qcom: dispcc-sm8250`：不要 park MDP clock source | 应用 | **B**：SM8250 dispcc 公共候选，需 9R 显示验证。 |
| `0007` | DSI command DMA 不要等无人提供的 TE | 应用 | **B**：仅 9R 面板是 command mode 且无 TE 时相关。 |
| `0008` | DSI 读命令走发起它的 link | 应用 | **B**：仅双 DSI command 读取场景。 |
| `0009` | DSI video mode 在 panel init 后再启动 | 应用 | **B**：仅 video mode 面板，需 9R 显示时序审计/实机验证。 |
| `0010` | 控制器 reset 期间保持 video engine down | 应用 | **B**：SM8250 DSI 公共候选。 |
| `0011`–`0013` | `panel-novatek-nt36523` reset 时序、额外 supply、Y700 面板 | 应用 | **C**：Y700 NT36523 面板；9R 不能套用。 |
| `0014` | `msm_mdss.c` 恢复 MDSS core reset（Y700） | 应用 | **B**：需核 9R 的 MDSS reset 行为后决定，不照抄 Y700 的 axis。 |
| `0015` | Y700 专用 early console (`tty` 驱动) | 应用 | **C**：9R 使用自己 UART/earlycon 证据；不要复制 Y700 的地址/寄存器。 |
| `0017`、`0031` | NT36523 SPI 触控驱动；HW init 延迟到 panel enabled | 应用 | **C**：Y700 触控专用，9R 触控 IC 未知。 |
| `0018` | Awinic AW8697 触觉驱动 | 应用 | **C**：9R 马达未知，初始禁用。 |
| `0028` | DPU 仅启动 master INTF timing engine（dual-DSI） | 应用 | **B**：仅当 9R 使用 dual-DSI 绑定；单 DSI 不适用。 |
| `0037` | 7nm PHY slave 时钟分频在 PLL start 前配置 | 应用 | **B**：仅 dual-DSI slave PHY 场景。 |
| `0038` | 在使能 DSI controller 前配置 C-PHY mode | 应用 | **B**：仅 C-PHY；D-PHY 不适用。 |
| `0039` | panel init 前 toggle 7nm PHY resync FIFO | 应用 | **B**：SM8250 7nm PHY 候选；需按 9R 面板/PHY 验证。 |
| `0049` | ABL-DTB、删除内嵌 DTB、dmesg warning 清理（clk/psci/gpu/ufs/bq27xxx/NT36523） | 应用 | **C（DTS/ABL 部分）**；其中部分 clk/PSCI/bq27xxx/UFS 的 warning 修复是公共代码候选（**B**），但需要逐项归档，不能照抄 9R 未确认的硬件行为。 |
| `0058`–`0061` | Y700 相机 DTS、VCM、control | 应用 | **C**：Y700 相机专用。 |

### 6.2 USB / Type-C / DP

| 补丁 | 主题 | Y700 状态 | 9R 判断 |
|---|---|---|---|
| `0020`–`0022` | `nb7vpq904m` remove 空指针、移除时不动芯片、无 vcc supply 也可 probe | 应用 | **B**：仅 9R 有该 redriver 时。 |
| `0023`–`0024` | 该 redriver 的均衡属性绑定与 board-specific settings | 应用 | **B**：属性/值来自 Y700 标定，9R 不能复制。 |
| `0025` | `usb: dwc3: disable for USB_ROLE_NONE` | 应用 | **B**：通用候选，需 9R role-switch 验证。 |
| `0026` | `nb7vpq904m` 注册 typec mux，使 mode change 到达 redriver | 应用 | **B**：仅 9R 同款 mux/redriver 时。 |
| `0046` | `nb7vpq904m` suspend 时 disable chip | 应用 | **B**：同上。 |
| `0047`–`0048` | `qcom-pmic-typec`：set_cc 写 `TYPEC_MODE_CFG`/hold CCOUT；Hard Reset frame type、SIG_TX completion、RX restart | 应用 | **B**：SM8250 + PM8150B Type-C 公共代码候选；需 9R 有相同 typec 控制器并做本机验证，不能连带把 source PDO/高电压打开。 |
| `0054` | Y700 DTS sink PDO（5V/3A+9V/3A+12V/2.25A） | 应用 | **C**：PDO 是 Y700 DTBO 数值，9R 必须从自己的 USB-PD PHY 节点核对；初始 bring-up 不启用高压。 |

### 6.3 音频 / Q6DSP

| 补丁 | 主题 | Y700 状态 | 9R 判断 |
|---|---|---|---|
| `0027` | q6afe clk vote response type mismatch | 上游已包含 | 不重复应用。 |
| `0029` | `q6afe` `cdc_dma_cfg.sample_rate` 扩为 u32 | 应用 | **B**：通用 Q6DSP 候选。 |
| `0030` | `q6adm` device open `endpoint_id_2` unused | 应用 | **B**：通用候选。 |
| `0032` | `q6routing` 支持 S24_3LE | 应用 | **B**：仅 9R 实际使用 S24_3LE 路由时。 |
| `0033` | `ASoC: qcom: common` DPCM frontends `ignore_pmdown_time` | 应用 | **B**：通用候选。 |
| `0034` | `wcd-clsh-v2` active state bitmask、v3 转换 | 应用 | **B**：仅 9R 有 WCD938x/同 codec 时。 |
| `0035` | `wcd938x` HPHL DAC POST_PMD 的 RDAC HD2 寄存器 | 应用 | **B**：仅 wcd938x 类 codec，且要核对 9R codec 版本。 |
| `0040` | SoundWire RX PCM width；TX 保留 1-bit PDM | 应用 | **B**：通用 SoundWire 候选。 |
| `0041` | `q6asm` V3 PCM format block、24/32-bit containers | 应用 | **B**：通用 Q6ASM 候选。 |
| `0042` | SM8250 MI2S 32-bit slots、IBIT vote、jack DAIs、CS35L45 slot width | 应用 | **B**：SM8250/LPASS 公共部分可评估；CS35L45 slot 相关仅当 9R 同功放。 |
| `0043`–`0045` | qdsp6 时钟 probe drvdata、LPASS vote/devote、q6afe DAI vote MACRO/DCODEC | 应用 | **B**：通用 q6afe 候选。 |
| `0050` | `cs35l45` boot remap/SYNC/hibernate、`cirrus,firmware-uid` | 应用 | **C**：仅 Y700 的双 CS35L45 方案；9R 若无同功放不适用。 |
| `0051` | Y700 DTS 启用 WiFi/BT/audio/DP | 应用 | **C**：板级 DTS 禁用。 |

### 6.4 传感器 / Video / IRIS

| 补丁 | 主题 | Y700 状态 | 9R 判断 |
|---|---|---|---|
| `0036` | `media: iris` 延迟 capture buffers 到 streaming | 应用 | **B**：IRIS 通用候选。 |
| `0055` | `media: iris` SM8250 HFI Gen1 decode EOS + VA-API 支持（EOS NULL 地址、drain marker、重复空完成包、DISPLAY_DELAY/HFI output order/64 capture、10-bit P010、HEVC Main10/VP9 P2） | 应用 | **B**：SM8250 Venus/IRIS 公共候选；固件必须用 9R 的 `venus.mbn`，并确认 firmware HFI 版本/解码能力。 |
| `0056` | Y700 DTS 启用 SLPI/CDSP/Venus | 应用 | **C（DTS）**：9R 节点、固件名、remoteproc 布局要另取；概念可参考（B）。 |
| `0052` | `bq27xxx` 暴露 gauge charge voltage（读 `0x30`）与 `GAUGE_VOLTAGE` property | 应用 | **B**：只读 property 的通用代码候选；只有 9R 电量计确认支持该寄存器且 Y700 的 EXFG 策略不适用时，单独评估。 |
| `0062` | `power_supply_sysfs.c` 的 `power_supply_attrs[]` 补 `POWER_SUPPLY_ATTR(GAUGE_VOLTAGE)`，修复 `Property 76 skipped` | 应用 | **B**：通用 sysfs 表修复；若 9R 不采用 `0052` 则无关。 |

### 6.5 充电 / 相机

| 补丁 | 主题 | Y700 状态 | 9R 判断 |
|---|---|---|---|
| `0016` | Shio 的 `qcom_pm8150b_charger.c`（默认 `init_hw=0`、`set_float_voltage=0`） | 应用（最终被 0053 改造） | **C**：代码只作参考；9R 初始**不启用**。 |
| `0019` | `qcom_smbx` SMB5 支持（`write_enable` gating） | **未应用** | **不应用**：Y700 因冲突/安全跳过；9R 禁止 SMB5 写路径。 |
| `0053` | PM8150B Y700 charger stock policy（FCC 5.8 A/FV 4.48 V/JEITA 1.92-5.8-1.92 A/step 6.4 A/ICL 3.0 A、ADAPTER_ALLOW、BC1.2、ITERM、EXFG 维护等） | 应用；默认只读，需 cmdline 开启 | **C：禁止照抄数值或启用。** 9R 必须从 9R 本机 DTBO 逐项审计（如果将来真要做），当前只保留只读观测或完全关闭。 |
| `0057`、`0059`、`0061` | Y700 S5K4H7/OV13B10 sensor driver、GT9768 VCM、HBLANK/VBLANK/selection | 应用 | **C**：9R 相机不同，且相机由本机 vendor module/DTBO 参数驱动，需另立项；初始禁用。 |
| `0060` | Y700 后摄 VAF supply `<&vreg_l7c_2p85>` | 应用 | **C**：供电轨/电压是 Y700 DTBO 值，9R 不可用。 |

### 6.6 用户态 iio-sensor-proxy 补丁

- `patches/userspace/0003-iio-sensor-proxy-broadcast-presence.patch`：iio-sensor-proxy 3.9
  只向已 claim 的客户端发 `PropertiesChanged`，而 Mutter 要先看到 `HasAccelerometer=true`
  才 claim → 死锁。补丁让初始 `PROP_ALL` 和驱动变化时向总线广播 `Has*`。
  **A/B**：纯用户态通用修复，适用于任何使用 iio-sensor-proxy 3.9 + SSC 的平台（包括 Phosh
  可能使用 iio-sensor-proxy 的场景），但需按 9R 的版本重新构建并验证。
- `patches/userspace/0005-iio-sensor-proxy-broadcast-orientation.patch`：只向未 claim 客户端
  广播 orientation/tilt。**B**：同上。
- 原先的 `0004` 90° 矩阵补丁已删除：它只在旧的 direct `ApplyMonitorsConfig` helper 下有效，
  与 Mutter 原生 panel orientation 叠加会差 90°。**不要恢复该补丁，也不要拷贝“90°”这个
  数值**；9R 的 sensor mount matrix 与面板 `rotation` 需独立确定。
- 构建 iio-sensor-proxy 必须 `meson configure -Dssc-support=enabled`（默认 auto 不编入 SSC）。
  9R 的用户态组件版本/包来源要自行决定。
- Y700 实机用的栈版本（B 类参考，版本需按 9R 可用源码重选）：`hexagonrpcd` 0.5.0
  （含 7 个 hexagonrpc 补丁：sns_registry、可写 registry、静态 PD、大回调、虚拟目录等）、
  `libssc` 0.4.4、`iio-sensor-proxy` 3.9。`rootfs/sensors/` 的 `hexagonrpcd-sdsp.service`
  为避免 ordering cycle 改成 `After/Wants=display-manager.service`；`tb9707f-sensors`
  从只读的 `persist` 分区（Y700 为 `/dev/sda2`，service 里用 `DeviceAllow=/dev/sda2 r` +
  `/dev/disk/by-partlabel/persist r`，并在沙箱可写的 `/var/lib/hexagonrpcd/persist-mnt`
  临时挂载）复制 sensor registry 副本到 `/var/lib/hexagonrpcd`。**9R 的分区、registry、
  sensor 配置、`/usr/share/qcom/sm8250/Lenovo/tb9707f/` 路径及服务名都不能照搬**；不要
  把 persist 校准数据提交到仓库。`iio-sensor-proxy.service` 用 `Restart=always`/
  `RestartSec=1`/`StartLimitIntervalSec=0` 重试而不是 `ExecStartPre` sleep（Y700 实测
  sleep 8 秒会让开机黑屏从约 6 秒延到约 12 秒）——这个 systemd 排序教训可作 A 类参考。

---

## 7. 最安全的 bring-up 顺序（给 9R 的建议）

> 这是按 Y700 的失败经验推导的**保守顺序**，不是 9R 的已验证结果。每一步都以“本机证据 +
> 用户当次授权”为门槛；异常即停、断电。

### 阶段 0：只读取证（尚未完成时不得开始）

- 记录 9R 当前槽位、固件版本、`boot`/`dtbo`/`vendor_boot`/`vendor`/`odm` 等只读快照的
  SHA-256；只把不含序列号/MAC/校准信息的文本证据放仓库（`persist`/`modemst` 不公开上传）。
- 解出 9R 自己的 DTBO：board-id、overlay 片段、面板/触控/充电/PMIC/regulator/音频/USB/
  传感器关键词。核对官方 `OnePlusOSS` 的 `u_14.0.0_op9r` devicetree 对应程度（版本/SKU
  要匹配当前机器，不能只看分支名）。
- 核对 9R 的 boot 格式/版本/分区大小/加载地址/ABL 是否填内存、是否能用 `fastboot boot`
  （社区记录矛盾，不实测前只保留为未知）。不要沿用 Y700 的 `0x180000` 或 96 MiB。
- 产出 `docs/` 审计记录：每项参数来源（文件、节点、属性、版本、原始值、单位、拟写值、
  为什么安全、回滚）。没有来源就不写进可运行镜像。

### 阶段 1：软件与最小内核（离线）

- 在独立 ext4 工作树从 v7.3.10 (`ea5adf2e9e93`) 建 9R 分支；只加最小 9R DTS 骨架与
  config。不要复制 Y700 config 全量；不要套 Y700 DTB 或 shio 板级补丁。
- 先确认真实控制台（9R UART/earlycon 的位置）、最小 UFS/initramfs、电源键与 RTC；
  用 `dtc`/编译/静态检查；能做的 QEMU 验证先做。
- 决定 ABL-DTB 策略（这一点 9R 未知，不能默认 Y700 方式），在未解决前不写真机。

### 阶段 2：最小真机启动（只写已审计的启动分区）

- 若获授权：保留原厂可回滚镜像；只写 9R 的启动分区，写前核对名称/大小/SHA；写后回读，
  重启后等约 30–35 s 再确认 `uname`/`uptime`。
- 先用最保守配置：是否启用 simplefb 仅取决于 9R bootloader 留下的 framebuffer/保留区
  证据（Y700 的 `framebuffer@9c000000` 地址是 Y700 的，不能照抄）；在显示审计前宁可只靠
  串口/日志，不初始化面板供电/时序。
- 目标只是“启动到 initramfs、能看日志、能最终挂根”，不追求显示/触控/音频同时工作。
  保留失败计数与回滚；不要写 slot b。

### 阶段 3：根文件系统与 Ubuntu 26.04.1 + Phosh

- 准备好 9R 自己的 rootfs 布局（不要假定 `/dev/sda18`）；按 §4.4 的通用方法处理 SSH host
  key、cloud-init、wait-online 等；桌面换成 Phosh，不复制 Y700 GDM/GNOME 配置。
- 先 ext4 root 只读/最小挂载验证；只在获得当次授权后考虑写 userdata。先确认备份/回滚。

### 阶段 4：显示与触控（高风险，逐项审计）

- 先只启用 MDSS/DSI 所需的最少节点；若 9R 有 DP altmode，在面板未稳定前保持 DP 控制器
  disabled（Y700 曾因 `ae90000.displayport-controller` 一直 `EPROBE_DEFER`，MDSS 作为
  component master 等不到 DP 组件，整个 DRM card0 不出现）。DP 是可选功能，不应阻塞面板。
- 只有 9R 面板的驱动 IC/PHY 类型/lane/供电/复位证据齐全，才启用 panel + DSI PHY；先
  `mdss_dsi0` 单链路验证，不照搬 dual-DSI 或 `PHY_TYPE_CPHY`。
- 触控 IC 与 panel follower 机制要按 9R 自己的节点/驱动；未确认时不禁用 panel 后强行
  probe 触控。保留 `simplefb`/DRM 回退方案。

### 阶段 5：USB / Type-C（只读/默认优先）

- 先只验证 USB 控制器基础枚举；Type-C/PD/mux/redriver 只有在 9R 本机 DTBO 确认硬件后才
  启用。初始不设 source PDO、不开 DP altmode、不做 OTG 反向供电、不提高 VBUS 3 A 上限、
  不协商 9V/12V。遇到 probe defer 先从 regulator 依赖核对（Y700 是
  `CONFIG_REGULATOR_QCOM_USB_VBUS=m` 未加载导致 typec defer；B 类候选，不要假设 9R 同因）。

### 阶段 6：传感器、视频硬解（可选，非首启必需）

- 传感器要 9R 的 SLPI 固件、vendor sensor registry/config 与 DTO；通用 iio 0003/0005 可以
  候选，但矩阵/朝向/ALS 曲线/服务 unit 名称必须重新设计。不要把 Y700 的 `tb9707f-*`
  服务或数值直接搬到 9R。
- IRIS：确认 9R 的 Venus 固件、`VIDEO_QCOM_IRIS`/`VENUS` 关系；0055 是候选，固件与
  decode 能力需实机验证。没有需要就推迟。

### 阶段 7：音频 / WiFi / BT（按本机 codec/芯片）

- 只有在本机 DTBO/源码确认 codec、功放、WiFi/BT 芯片与拓扑后，才启用相应 driver 与 DTS。
  不要因为 Y700 用 WCD9385+CS35L45+QCA6390 就默认 9R 相同。先只验证不发声/不发射的
  probe，再逐步启用；音频/hifi 音频功率是高风险。
- 若进入 codec 调试，遵照 Y700 的通用教训：不要裸 I2C 写 amp（runtime suspend 时会
  卡死 I2C/IRQ）；先看软件 mute/volume；不要为了变大音量把硬件数字增益推到 stock 值
  以上；路由/槽位用本机 stock 值。

### 阶段 8：充电、电池、相机、马达与背光电流（最后，严格门控）

- 电量计先只读；确认 9R 自己的电量计 bus/address/电池 profile 后，才谈只读 `bq27xxx`。
  `CONFIG_CHARGER_QCOM_PM8150B`、SMB5/smbx、`stock_policy=1`、`init_hw=1`、
  `set_float_voltage=1` 在审计前**全部不启用**；不改 PDO、VBUS、FCC/FV/ICL/JEITA/step。
- 从 9R 本机 DTBO 提取 SMB5/电池 profile 后，先做只读寄存器审计（不写）；任何写路径还要
  用户明确批准。Y700 的 30 W profile 数值（FCC 5.8 A、FV 4.48 V、9.2 A 原始 profile 等）
  对 9R 没有许可意义；Y700 也明确 45 W PPS 未移植，且没有 2× SMB1396 泵时不能写 9.2 A。
- 相机、VCM/闪光灯、振动马达、背光电流档位：只在有 9R 本机 vendor sensor module/DTBO
  参数且完成审计后，逐项用只读+最小写步骤验证；不要套用 Y700 的复位 GPIO、LDO 电压、
  VCM 地址/DAC 或相机供电轨。初始 bring-up 保持禁用。

### 各阶段通用的停止条件

出现发烫、异味、异响、屏幕异常、异常电流/电压、反复重启等，立即断电并停止；不要通过
改大电压/电流、绕过温控/watchdog 或其它保护来“让它起来”。每次变更记入 9R 的 `docs/status.md`
（证据、镜像哈希、回滚路径、结果）。

---

## 8. 必须按 9R 本机证据重查/禁止照搬的数值与节点（集中清单）

以下是 Y700 文档里有具体证据、但**不能**成为 9R 参数的内容，集中列出以便评审拦截：

- **充电/电池/PD**：PM8150B 的 FCC 2.0/5.8/9.2 A、FV 4.35/4.48/4.20 V、ICL 1.5/3.0 A、
  JEITA 1.92/5.8/1.92 A、step 6.4 A、ITERM −1200/−1700 mA、auto-recharge 4330/… mV、
  EXFG FV 4490/4420/4380/4250 mV；PDO 5V/3A、9V/3A、12V/2.25A；`USBIN_ADAPTER_ALLOW`
  0x02/0x04；BC1.2 0.5/1.5/3.0 A；`pm8150b_vbus` 3 A；`battery` 的 6550 mAh/4.48 V/
  3.87 V/25283000 µWh；`pm8150b` 驱动 cmdline 参数。
- **display/背光**：`vreg_l14a_1p88`/`vreg_l11c_3p0`/`lab`/`ibb` 的电压与上电顺序；panel
  reset GPIO 75 与 5 脉冲时序；`PHY_TYPE_CPHY`、3-lane、`LANE_CFG1=0x04`、`data-lanes=<0 1 2>`;
  KTZ8866 on i2c5@0x11、GPIO62、max_brightness 2047、任何 brightness、`kinetic,*` bias
  属性；`rotation=<90>` 与 90°/180° 传感器矩阵。
- **触控**：NT36523 on spi14、15 MHz、IRQ GPIO39、1600×2560、`novatek,swrst-n8-addr=0x3f0fe`、
  `novatek,spi-rd-fast-addr=0x3f310`、panel follower、firmware `novatek/nt36523.bin`。
- **USB/DP/redriver**：QMP/hsphy 的供电轨与 mode/orientation；`data-lanes=<0 1 2 3>` 与
  link-frequencies；DP VDO `0x00001c46`；`nb7vpq904m` @0x19 与 eq/flat-gain/loss-match/
  output-comp；`role-switch-default-mode="host"`；source/sink PDO。
- **音频**：CS35L45 @0x30/0x31、reset GPIO131、IRQ GPIO68、`vreg_s4a_1p8`/`vph_pwr`、
  `cirrus,firmware-uid`；WCD9385/SWR port mapping、`&sound` 路由与 DAI links；音量值
  digital 409 / analog 3 等。
- **WiFi/BT**：QCA6390 @PCIe0、`pci17cb,1101`、`qcom,qca6390-bt`、9 路 QCA regulator、
  enable GPIO20/21、`htbtfw20.tlv`/`htnv20.bin`、ath11k board-2；9R 的芯片/固件若不同全部失效。
- **传感器/相机**：SLPI sensor registry/config 49 文件、`persist` 校准数据、ALS 曲线、
  传感器朝向矩阵；S5K4H7/OV13B10、GT9768 VCM、CCI 路径、CSIPHY、MCLK/reset GPIO、LDO
  2.8/1.2/1.8 V 与 `vreg_l7c_2p85`、`CONFIG_VIDEO_Y700_CAMERA`。
- **性能/温控**：只把 `cpu7_opp22` 3.1872 GHz 视为 SM8250-AC 的候选（需 9R 官方 dtsi/LUT
  核对）；90/95/110 °C trip 与 UCLAMP/ThinLTO 等不是“可以随意移植”的板级证据；不要为了
  跑分关闭温控 trip。

### 特别提醒：9R 初始 bring-up 的“不要做”

- 不要用 `fastboot flashing lock` 重新上锁；不要写 `boot_b`、`dtbo`、`vbmeta`、`xbl/abl/
  tz`、`modem`、`persist`、`super`/`metadata` 等；不要在没有当次授权时写任何分区。
- 不要从 Y700 复制任何充电/PDO/供电/时钟/GPIO/时序值；不要因为相同 SM8250 或同为
  Snapdragon 870 就认为适用。
- 不要在未审计时载入 Y700 的 `qcom_pm8150b_charger`、stock policy、`qcom_smbx` SMB5、
  `set_float_voltage=1`、Y700 charger config 或 cmdline。
- 不要复制 Y700 `work/` 里的主机/私钥/远程路径/用户名；不要复制 Y700 的 rootfs 登录
  凭据或 SSH key。

---

## 9. 9R 待补的本机证据清单（本调研的缺口）

| 项目 | 需要补的证据 | 为什么不能从 Y700 推 |
|---|---|---|
| boot 链 | 9R 当前槽 boot header 版本/page size/分区大小/加载地址/ABL 行为/有无 vendor_boot/init_boot | Y700 是 v2、96 MiB boot_a、0xa0080000 加载、自定 dtbo 占位；9R 可能不同 |
| dtbo/board-id | 9R 当前槽 dtbo 的 overlay、board-id、target、是否可保留原厂 | Y700 board-id 0x2010008 是 Y700 的；改 dtbo 需单独授权 |
| 根分区 | userdata/UFS LUN/PARTLABEL/ext4 label | Y700 `/dev/sda18` 是 Y700 的布局 |
| 显示 | 面板驱动 IC、PHY 类型/lane/dual-DSI、供电轨、reset、背光 IC、DP 是否存在 | Y700 是 NT36523 + C-PHY 3-lane dual-DSI + KTZ8866；9R 未知 |
| 触控 | IC、SPI/I2C 总线、地址/IRQ/固件、是否 panel follower | 9R 独立型号 |
| 充电/PD | SMB5 profile、电池、PDO、VBUS、USB Type-C/redriver 拓扑 | 全部是电气/时序参数，必须本机 DTBO |
| 音频 | codec/功放、SWR/I2S、GPIO/供电 | Y700 为 WCD9385 + 2×CS35L45，9R 未知 |
| 无线 | WiFi/BT 芯片、PCIe/UART、供电/enable、固件 | Y700 为 QCA6390 |
| SLPI/视频 | DSP 固件、FastRPC 节点、传感器 registry、Venus 版本 | 固件是设备/固件版本特定的 |
| 相机/马达/背光 | vendor module、DTBO、供电/复位/VCM/寄存器表 | Y700 相机/马达/背光参数只属于 Y700 |
| 官方源码 | `OnePlusOSS` `u_14.0.0_op9r` 对应 commit 与本机固件/SKU 的差异 | 官方源码是候选证据，不等于本机当前分区事实 |

---

## 10. 一句话总结

**Y700 提供了一个已验证的 SM8250-AC 主线移植“工程模板”：v7.3.10 + 最小 config + 增量
启用、干净构建、boot image/initramfs/rootfs 的打包方法、以及大量已被实机证明的危险参数
教训。它可以回答 9R “怎样一步一步安全地做”，但不能回答 9R “该写什么数”。所有板级
参数、DTS 节点、PDO、供电、GPIO、时序、固件与用户态硬件配置，必须回到 OnePlus 9R 本机
当前槽原厂 DTBO、官方 `op9r` 源码与只读实测逐项核验后才能进入可运行镜像。**
