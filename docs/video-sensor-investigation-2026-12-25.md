# #7 视频解码与 #10–#12 传感器：2026-12-25 可行性试验记录

结论先写：**两者都还没有达到可用验收，不能标记完成。** 本文记录已读到的
本机证据、跑过的试验、失败点和后续方向；硬件参数未改变。

## #7 硬件视频解码（Venus / SM8250 VPU）— 🟡 阻塞：PAS/TZ 固件认证返回 -22

### 已读证据

- live `/proc/config.gz` 有 `CONFIG_MEDIA_SUPPORT=m`、`CONFIG_VIDEO_DEV=m`、
  `CONFIG_MEDIA_CONTROLLER=y`、`CONFIG_V4L2_MEM2MEM_DEV=m`、
  `CONFIG_VIDEO_QCOM_VENUS=m`、`CONFIG_VIDEO_QCOM_IRIS=m`。但 rootfs 原来
  **没有 `/lib/modules/7.3.10-lemonades-bringup`，没有安装任何 `*.ko`**。
- DTS `/soc@0/video-codec@aa00000` 对应 `compatible = qcom,sm8250-venus`，
  `status=disabled`；9R DTS 没有覆盖它。9R 的 `video_mem` 5 MiB
  (`0x8e800000`) 已在板上 DTS 里；`sm8250_res.fwname` 在当前树为
  `qcom/vpu/vpu20_p4.mbn`（较新命名；旧名 `qcom/vpu-1.0/venus.mbn` 是同一
  firmware 包的 symlink）。
- 设备 rootfs 的 linux-firmware 有
  `/usr/lib/firmware/qcom/vpu/vpu20_p4.mbn.zst`（1980084 B 解压后 ELF32
  Xtensa），以及 `qcom/vpu-1.0/venus.mbn.zst` symlink；内核
  `CONFIG_FW_LOADER_COMPRESS` 未开，需解压出平文件才能用。
  在 `artifacts/vendor-9r-605.img`（EROFS，已解到 WSL 临时目录）和
  `artifacts/stock-odm-605/odm-605.img` 中没找到 `vpu*`/`venus*` 文件；
  `grep -a 'vpu20_p4' /dev/sda13`（super）也无命中。未找到 605 原厂 VPU blob。
- 相关 upstream：`[PATCH v8 10/11] media: qcom: iris: use new firmware name for SM8250`
  (https://lkml.iu.edu/hypermail/linux/kernel/2603.2/07727.html) 改的正是
  `qcom/vpu-1.0/venus.mbn` → `qcom/vpu/vpu20_p4.mbn`；当前树已是新名字。
  `[PATCH 3/8] media: iris: migrate firmware loading to qcom_mdt_pas_load()...`
  (https://lore.kernel.org/linux-media/20260925155737.4161358-4-mukesh.ojha@oss.qualcomm.com/raw)
  说明旧 `qcom_mdt_load()+qcom_pas_auth_and_reset()` 未做 shmbridge prepare。

### 实际做过的试验（都是 runtime，可回滚；内核树已恢复 clean）

1. 用现有 `.config` 全量 `make modules` 并 `modules_install` 到 staging；只取
   Venus 依赖闭包（venus-core/dec/enc、v4l2-mem2mem、videobuf2-*、videodev、mc）
   + `fastrpc` 共 11 个 `.ko`（约 7 MB）+ `modules.*`，装到设备
   `/lib/modules/7.3.10-lemonades-bringup`；`depmod`、`modprobe venus-dec/venc/fastrpc`
   返回 0。`/dev/fastrpc-adsp` 才出现（之前 CONFIG=m 但无模块文件）。
2. 将 `qcom/vpu/vpu20_p4.mbn.zst` 解压到同目录 `vpu20_p4.mbn`（不改 `.zst`）；
   同样解压 `qcom/vpu-1.0/venus.mbn`。
3. 上游 mainline 没有 OF configfs overlay 接口（`/sys/kernel/config/device-tree`
   不存在）；写成 out-of-tree `venus_overlay.ko`（`request_firmware` 读
   `/usr/lib/firmware/venus-enable.dtbo` → `of_overlay_fdt_apply(..., NULL)`）。
   tiny DTBO 只把 `/soc@0/video-codec@aa00000` 的 `status` 设为 `okay`。
   `of_overlay_fdt_apply ret=0 id=1`，节点变 `okay`，`platform aa00000.video-codec:
   Adding to iommu group 14`；overlay 模块加载成功。**这证明节点可以运行时启用**。
4. `CONFIG_VIDEO_QCOM_IRIS=m` 时 Venus 的 `qcom,sm8250-venus` 匹配项被
   `#if (!IS_ENABLED(CONFIG_VIDEO_QCOM_IRIS))` 屏蔽，设备实际匹配 Iris
   (`qcom-iris`)。设备与 `/dev/video0` `/dev/video1` 被创建，但 probe 报：
   ```
   qcom-iris aa00000.video-codec: error -22 initializing firmware qcom/vpu/vpu20_p4.mbn
   qcom-iris aa00000.video-codec: firmware download failed
   qcom-iris aa00000.video-codec: core init failed
   ```
   （来自 `qcom_mdt_load()` → `qcom_pas_init_image()` 的 SCM 返回；metadata
   `qcom_mdt_read_metadata` 成功，`qcom_mdt_get_size` 通过，video_mem 5MiB 足够。）
5. 试验移植上述 Sep-2026 `iris` PAS migration：`devm_qcom_pas_context_alloc()` +
   `qcom_mdt_pas_load()` + `qcom_pas_prepare_and_auth_reset()`，并尝试
   `pas_ctx->use_tzmem = true`。重新编译/绑定后仍是 **-22**（所以这次不是旧
   API 缺失 shmbridge 的单一原因，或设备 TZ/hypervisor 仍拒绝）。
6. 又尝试旧 Venus 驱动：本地把 `VENUS`/`IRIS2` 相关 gate 临时打开，重新
   `venus-core.ko`（modinfo 确认有 `qcom,sm8250-venus` alias），unbind iris 后
   手动 bind 到 qcom-venus：
   ```
   qcom-venus aa00000.video-codec: non legacy binding
   qcom-venus ... error -22 initializing firmware qcom/vpu-1.0/venus.mbn
   qcom-venus ... fail to load video firmware
   qcom-venus ... probe with driver qcom-venus failed with error -22
   ```
   两种驱动都卡在 SCM 的 PAS init_image -22；不是 DTS 节点或 driver match 问题。
7. 同一现象在社区有记录：Radxa Q6A/QCS6490 Linux 7.x 的 iris 报相同 -22，
   6.18.2 的 venus 可用；帖子建议关掉 UEFI HypervisorOverride，但这是手机
   Android 固件，没有该 UEFI 开关
   (https://forum.radxa.com/t/q6a-260120-7-0-11-5-6-qcom-iris-vpu-firmware-download-fails-22-einval-6-18-2-3-venus-works-on-the-same-board/31427)。
   该帖与我们的试验一致：iris 的 SHM bridge/TZ 路径在当前 hypervisor 下不过。
8. **清理**：unbind、`modprobe -r venus-core venus_overlay`，节点回 `disabled`，
   `/dev/video*` 消失；WSL 内核树 4 个临时改动已 `git checkout --` 恢复，
   `git status` clean。尝试的 patch 仅保存在 ignored
   `artifacts/venus-test/venus-iris-attempted.patch`。设备 `/lib/modules` 中
   保留本次安装的模块文件和解压后的 firmware（无自动加载，节点 disabled）。

### 还缺什么（验收不能算通过）

- 拿到能通过本机 PAS/TZ 认证的 VPU 固件/hypervisor 配对，或找到本机允许的
  安全加载方式；目前 SCM 直接 EINVAL。
- 通过后再做 V4L2 M2M 认证和实际 H.264/HEVC 帧解码、CPU 占用对比。
  目前无可用硬解。

## #10–#12 传感器（加速度/陀螺仪/ALS）— ⬜ 未开始，依赖 OPLUS sensor hub

### 本机证据

- live kernel 无 `/sys/bus/iio/devices`、无 `/dev/iio*`、无加速度/陀螺/ALS
  IIO 驱动；`CONFIG_QCOM_FASTRPC=m` 但 rootfs 原先无模块（本次为 Venus 试验
  把它编进了 `/lib/modules`，并已 `modprobe fastrpc`，产生 `/dev/fastrpc-adsp`；
  **没有 sensor daemon**）。
- `/usr/lib/firmware/qcom/sm8250` 有 adsp/cdsp 固件，但**没有 SLPI firmware**
  （没有 `slpi*` 文件）。启动 dmesg 只起 `adsp`、`cdsp` 未见 SLPI。
- 官方 605 DT `kona-20828-sensor.dtsi` 是 OPLUS `sensor-devinfo`：
  - `gsensor@0` BMI260 / `gsensor@1` ICM4X6XX（加速度）
  - `msensor` AKM0991X / MMC5603
  - `lsensor`/`psensor` STK33502（ALS/ proximity，bus 5，irq 122）
  - `ssensor` SX9324 SAR；`cctrsensor` TCS3408；`sensor_fb`/smem-id 608
  这些不是 mainline IIO 设备描述；没有 OPLUS sensor hub/devinfo 驱动。
- 本机参考 `D:/GitHub/op9r-ref-lemonades-linux` 也做 SLPI：README 写 SLPI 可
  启动（`fastrpc_mem` CMA + fastrpc revert + `hexagonrpcd`/registry），但 TODO
  仍是 “`ssccli` 没看到 accel/gyro，需要对照 sensor registry/QMI SSC 配置”。
  即同型号参考还没有完成物理传感器。Y700 的 hexagonrpcd+libssc+IIO 可作结构
  参考，不能照抄 9R 参数/固件。
- 结论：需要先使 SLPI/sensor PD 与 ssc/hexagonrpcd 用户态、sensor registry
  完整工作，再为 BMI260/ICM4X6XX/STK33502 提供 IIO 驱动或合适的 ssc 子栈。
  **今天没有实现/验收 #10–#12；不把 iio-sensor-proxy 已安装当作可用。**

## 2026-12-25 09:20 追加：SLPI 传感器栈的第一层准备（仍未实现传感器）

- 只读挂载 `/dev/sde4`（vfat, PARTLABEL=modem）到 `/mnt/op9r-modem-ro`，确认
  `/image/slpi.mdt` + `slpi.b00`…`slpi.b21` + `slpir.jsn`/`slpius.jsn` 存在
  （`slpi*` 共约 8.1MB）；该分区未被写入，挂载为 `MS_RDONLY`，已卸载。
- 将 `slpi.*` 复制到 rootfs `/usr/lib/firmware/qcom/sm8250/slpi/`（24 文件，
  7.9MB）。这是从本机 modem 分区读取的固件，不涉及写入 modem。
- 从 Ubuntu 26.10 仓库安装 `hexagonrpcd 0.4.0-1`、`libssc2 0.4.4-2`、
  `libssc-bin 0.4.4-2`、`libhexagonrpc0.4 0.4.0-1`（apt 依赖解析通过）。
  `ssccli --help` 可用；`iio-sensor-proxy 3.9` 之前已装但没有 IIO 设备。
- apt 默认 enabled `hexagonrpcd.service`，但当前无 `/dev/fastrpc-sdsp`（SLPI
  未启动）、只有 `/dev/fastrpc-adsp`；服务报
  `Could not attach to FastRPC node: Operation not permitted`，exit 4。
  **已 disable --now** `hexagonrpcd.service`、`hexagonrpcd-suspend.service`、
  `hexagonrpcd-resume.service` 并 reset-failed；`systemctl --failed` 回到 0。
- 下一步需要（任一尚未完成）：
  1) 给内核 DTS 加 8MB `fastrpc_mem` shared-dma-pool + 给 SLPI/CDSP fastrpc 节点
     加 `memory-region`，开启 `&slpi` (firmware-name
     `qcom/sm8250/slpi/slpi.mdt`) 并核对本机 `fastrpc` 回退；
     这要新 boot 镜像（风险/回滚/授权），或做可验证的 runtime overlay 试验。
  2) 让 hexagonrpcd 用 SDSP/sdsp 设备并配置 `-R` 指向本机 vendor sensor
     config/registry（hexagonrpcd 默认找 `/var/lib/droid-juicer/sensors`，
     当前这些文件未提取/未喂给守护）。
- 参考 `op9r-ref-lemonades-linux` 同型号也只到 “SLPI boot 干净 + 读写 registry”，
  `ssccli` 仍未看到物理 accel/gyro。因此 #10–#12 仍为 ⬜ 未开始/未通过，不能
  用已安装包和已拷 firmware 充当验收。


## 2026-12-25 09:56 追加：找到 9R 自己的 Venus 固件，仍 -22；K40S 也是同样错误

- 只读挂载 `/dev/sde4`（modem）确认 `/image/` 除 SLPI 外还有 **`venus.mdt` +
  `venus.b00..b10` + `venus.b19`**（13 个文件；8,220 B 的 mdt + 12 个 section）。
  按 K40S `prepare_munch_firmware.py` 的 `concat_pil` 规则（mdt 后按十六进制后缀排序
  拼接各 section）得到 **946,028 B**，SHA-256
  `4a23598869aa154e91d72960a71d59463a6d169ef13b57af44960798e3332dcc`；
  存到 rootfs `/usr/lib/firmware/qcom/vpu-1.0/venus.mbn`（另备份
  `/root/venus-9r-stock.mbn`，PC ignored artifact
  `artifacts/venus-test/venus-9r-stock-946028.mbn`）。安装过程没有写 modem 分区。
- K40S 的线索：其 `patches/munch-7.3.10-v101.patch` 只加 `&venus
  firmware-name = "qcom/sm8250/xiaomi/munch/venus.mbn"; status = "okay"`；
  config `VIDEO_QCOM_IRIS=n, VIDEO_QCOM_VENUS=m`；`scripts/prepare_munch_firmware.py`
  把 modem image 的 venus mdt+bNN 拼成 946,028 B（和 9R 一样的大小）。但 K40S
  的 **后期实机日志** `artifacts/enhancement-round/newgoals-final-runtime.txt:55`
  也显示 `qcom-venus aa00000.video-codec: error -22 initializing firmware
  qcom/sm8250/xiaomi/munch/venus.mbn`，下一行 probe failed -22；所以 K40S 的
  “qcom-venus-decoder 节点存在”不等于 probe 成功，K40S 也没有解决这个错误。
- 9R 09:55 runtime 试验（不改 boot）：加载 `venus_overlay` 启用 `video-codec`，
  加载已带 sm8250 venue alias 的 patched `venus-core.ko`；dmesg：
  `qcom-venus ... non legacy binding` → `error -22 initializing firmware
  qcom/vpu-1.0/venus.mbn` → probe failed -22；之后 `qcom-iris` 也报
  `error -22 initializing firmware qcom/vpu/vpu20_p4.mbn`。
- 又试了把 IRIS 的 `vpu/vpu20_p4.mbn` 临时替换成 9R 自己的 946,028 B venus
  固件，unbind/bind `qcom-iris`：dmesg 456.691 仍 `error -22`（随后已恢复
  `/usr/lib/firmware/qcom/vpu/vpu20_p4.mbn`，SHA-256 回 `a66e86e3…5bbbb2`）。
  因此不是“没有正确的 Venus firmware/blobs”；无论 old Venus 还是 Iris，无论
  linux-firmware vpu20_p4 还是 9R modem 原生 venus.mbn，PAS/TZ 都返回 -22。
- 试验后清理：unbind qcom-iris、`modprobe -r qcom-iris venus-enc venus-dec
  venus-core venus_overlay`；`/sys/firmware/devicetree/base/soc@0/video-codec@aa00000/status`
  回 `disabled`，`lsmod` 无 venus/iris/venus_overlay，`/dev/video*` 不存在。
- 结论：#7 仍 **🟡 阻塞（PAS/TZ -22）**。K40S 不是已工作的解法；下一步若继续
  需查 9R TZ/hyp 对 PAS_ID=9 / image 的权限或与 K40S 不同的 TZ/固件状态，
  不能把 `venus.mbn` 已就位写成已通过。


## 2026-12-25 10:18 追加：试 no-TZ Iris 固件启动（上游 Radxa/JGLATHE 线索）— 设备重启，已恢复

- 联网找到 Radxa kernel PR #607 `media: iris: Port firmware loading without TZ/PAS
  from venus`（Stephan Gerhold）及 JGLATHE PR #99 的 rebase 修复：有
  `video-firmware` IOMMU 子节点时绕过 TZ/PAS，`qcom_mdt_load_no_init()` + 直接
  写 wrapper reset/range 寄存器启动 VPU。
- 该补丁对 9R Iris 源码只能部分 apply（9R 的 Iris 是旧版、只有 114 行
  iris_firmware.c），我在 WSL 工作树手动移植了对应 `use_tz` / `fw` 字段、
  `iris_fw_init/deinit`、`iris_set_hw_state_no_tz`、IOMMU map，并编译出 9R
  `qcom-iris.ko`；构建成功（当时 WSL 树有改动，未提交）。
- DT overlay 加 `status="okay"` 和 `video-firmware { iommus = <&apps_smmu
  0x2102 0x0400>; }`。**0x2102 是推断值**：官方 9R `kona-vidc.dtsi` 用到
  0x2100/0x2101/0x2103/0x2104，2102 正好空缺；没有找到 9R 的 `video-firmware`
  IOMMU stream ID 权威来源。
- 实际运行：替换 `/lib/modules/.../extra/qcom-iris.ko`（备份
  `/root/qcom-iris.ko.orig`），加载 `qcom-iris` 与 336 B overlay。随后 SSH 无响应；
  重新连接发现设备**已经重启**（boot_id `93df0436…` → `e0d9b3eb…`，uptime 归零）。
  旧 boot 的 journal 尾部没有落到磁盘（最后只有 10:04 的日志），**没有拿到 panic
  调用栈**，不能断言是哪个寄存器或 IOMMU SID 导致。
- 重启后设备正常：systemd running、failed 0、SLPI running、hexagonrpcd active、
  video-codec 仍 disabled；已恢复原 `/lib/modules/.../extra/qcom-iris.ko`（SHA
  `dfbcd971…`）与原 191 B overlay，卸载/无 venus/iris/venus_overlay 模块；WSL 树已
  `git checkout` 回 `9903669b0` clean。失败移植 diff 仅留在 ignored
  `artifacts/venus-test/iris-no-tz-9r-attempt.patch` 与 `iris-no-tz-radxa607.patch`。
- 结论：no-TZ 路径理论上是绕过 `qcom_scm_pas_init_image -22` 的方向，但这次使用
  **推断的 IOMMU SID** 导致设备重启，不可在无 9R 权威 `video-firmware` SID/
  寄存器证据时重试。Y700 的成功视频路径仍是 Iris + TZ/PAS（没有用 no-TZ 补丁），
  所以需要继续对比 Y700 的固件/TZ，而不是把推断 SID 写入正式 boot。


## 2026-12-25 10:21 追加：Y700 能用的 venus.mbn 是 1,974,836 B，不是 9R modem 的 946,028 B

- Y700 项目 `downloads/ota361/fw-mbn/venus.mbn` 是可工作视频解码用的 blob：
  1,974,836 B，SHA-256 `982ce30e90c8d5862e9060950b7f0ffbc4688903b110ddb70f7514764d333c7c`。
  9R 只读 modem 分区拼出的 `venus.mbn` 是 946,028 B
  （SHA `4a235988…`），linux-firmware `vpu20_p4.mbn` 是 1,980,084 B。
  之前“同 SoC 固件大小一样”的判断不成立。
- 用原 191 B overlay 开启 9R video-codec，把 Y700 的 1,974,836 B blob 临时放到
  `/usr/lib/firmware/qcom/vpu/vpu20_p4.mbn`，加载原 Iris（runtime，仅 I/O 测试）：
  dmesg 113.450 仍 `error -22 initializing firmware qcom/vpu/vpu20_p4.mbn`，
  probe 三次皆失败，**不能跨机型复用**。随后已恢复 linux-firmware blob
  （SHA `a66e86e3…5bbbb2`）。
- 清理：unbind qcom-iris、卸载 qcom-iris/venus_overlay，device-tree status=disabled，
  lsmod 无 iris/venus_overlay（只剩未绑定的 videodev/v4l2 依赖），SLPI running、
  hexagonrpcd active、normal systemd failed=0。没有再次重启。
- 说明 Y700 的成功不只是“换个大 blob”可在 9R 复现；可能涉及 Y700 的 TZ/授权或
  不同的 TZ 状态。继续需要权威 9R 的 TZ/PAS 证据或元宝/社区的可验证补丁。


## 2026-12-25 10:26 追加：元宝联网调研的 #7 结论

- 元宝搜索到 24 条来源，没有确证的 SM8250 OnePlus 8T/9R/9RT/K40S no-TZ 成功案例；
  Radxa PR #607（2026-12-18 [PATCH 08/11] iris: boot the firmware without
  TrustZone）面向 **EL2/无 TZ/hypervisor** 的平台，与 PAS 互斥；我们的 9R 有
  TZ/hyp，增加 `video-firmware` 只会改走 no-TZ 路径，并不能修复 TZ 拒绝 metadata。
  这解释了本轮用推断 SID 的 no-TZ 尝试为什么不可继续。
- 公开资料里同款 -22 的已知解是固件签名/驱动代际：X1E 用 linux-firmware 的
  test-key 签名固件换成正确签名后可解码；Dragon Q6A 上 7.0.11 iris 报 -22 而
  LTS 的旧 Venus 能启动。SM8250 主节点 `iommus = <&apps_smmu 0x2100 0x0400>`
  确认，但 `video-firmware` 专用 SID 没有公开已验证值。
- 结论：#7 继续阻塞；不要再试推断 SID 或把 Y700/其它机型的签名固件当 9R 解法。


## 2026-12-25 10:42 追加：v150 开机 DTB 启用 Venus（更接近 Y700）——仍 -22，已回滚 v149

- 本地候选 `artifacts/bringup-v150/boot-v150-venus-early.img`，28,508,160 B，
  SHA-256 `e08c2c2c27c4c78b0d8b73ef3fde1c4bb2bcaaaadbaaad52f09199c7161c2315`。
  与 v149 同一 kernel gz（18567282 B）/initramfs-v45/cmdline，只改 DTB：
  开机 `&venus { firmware-name = "qcom/sm8250/venus.mbn"; status = "okay"; }`
  （DTB 大小 173,332 B，SHA `d34fe492…`）；rootfs 增加
  `/usr/lib/firmware/qcom/sm8250/venus.mbn`（9R 946,028 B stock）。
- 用户当次授权后写 `/dev/sde11`、回读 `e08c2c…`，重启成功（boot `90e9236e…`，
  systemd running、failed 0、SLPI/hexagonrpcd 正常，没有崩溃）。
- 但启动日志显示 **qcom-venus 与 qcom-iris 都尝试 probe**：
  - `qcom-venus ... non legacy binding` → `error -22 initializing firmware
    qcom/sm8250/venus.mbn` → `probe failed -22`
  - `qcom-iris ... error -22 initializing firmware qcom/sm8250/venus.mbn` →
    `firmware download failed` → `core init failed`，随后重复多次。
  - DT status=okay，`/dev/video0/1` 名字仍是 `qcom-iris-decoder/encoder`，但 probe 失败，
    **仍无可用解码**。说明“boot 时启用 + 用 9R 自己的 venus.mbn”并没有复现 Y700；
    且我们 rootfs 留有此前 patched `venus-core.ko`，两个驱动都匹配，与 Y700
    (`VIDEO_QCOM_IRIS=y`、Venus 关闭) 仍不完全相同。
- 已按授权回滚到 v149（回读 `951b4a…`，新 boot `0b1a795a…`），再写入前记录
  DTS diff 到 ignored `artifacts/venus-test/v150-venus-early.dts.diff`，WSL 树
  `git checkout` 回 `9903669b0` clean。**仍未设置 IRIS=y（需要把 Media/V4L2 一并
  内建，尚未做）；若继续，下一步才是复制 Y700 的完整内建配置。**


## 2026-12-25 10:47 追加：v151 按 Y700 做 IRIS 内建+关闭 Venus+initramfs 固件——仍 -22，已回滚

- 候选 `artifacts/bringup-v151/boot-v151-iris-builtin-venus.img`，29,450,240 B，
  SHA-256 `907c16d97f66f5e4e4b6b095b534c30b0228ec8427e06bedb3540c73276cf33e`。
  kernel Image 61,327,872 B（`-DTC_FLAGS=-@`）；initramfs-v46 10,375,455 B
  （在 artifacts/initramfs-firmware 加 qcom/sm8250/venus.mbn 后重建）；DTB 173,332 B。
  配置改成 `MEDIA_SUPPORT=y, MEDIA_CONTROLLER=y, VIDEO_DEV=y, V4L2_MEM2MEM_DEV=y,
  VIDEO_QCOM_IRIS=y, VIDEOBUF2_*=y`，`VIDEO_QCOM_VENUS` 关闭；board DTS `&venus`
  okay、firmware-name=qcom/sm8250/venus.mbn。rootfs 新增
  `/etc/modprobe.d/op9r-disable-venus.conf` blacklist 旧 patched venus 模块。
- 用户当次授权后写 `/dev/sde11` 回读 `907c16…`，重启（boot `070a3cff…`）正常，
  failed 0、SLPI/hexagonrpcd active。dmesg 4.493s 起仍反复：
  `qcom-iris ... error -22 initializing firmware qcom/sm8250/venus.mbn` →
  `firmware download failed` → `core init failed`；`/dev/video0/1` 名为
  qcom-iris-decoder/encoder 但 probe 失败。**这说明把 IRIS 内建、固件放 initramfs、
  禁用 venus 竞争，仍不能复现 Y700 的 TZ/PAS 成功。**
- 已回滚 v149（回读 `951b4a…`；boot `315dc7de…`）；WSL 源码/配置
  恢复 v149 基线 clean `9903669b0`。DTS diff 存 ignored `artifacts/venus-test/v151-iris-builtin.dts.diff`。
- 目前唯一没做的硬件级差异只可能是 9R 与 Y700 的 TZ/firmware 签名状态；在没有
  9R 原厂 TZ/PAS 证据前，不再改 loader/SID。


## 2026-12-25 11:00 最终突破：#7 已通过——pil-squasher 才是正确 Venus 固件格式

- 关键纠正：之前所有 `-22` 试验中使用的 venus.mbn 是我们手工把 `venus.mdt` 和
  `venus.b00..b10,b19` 顺序拼成的 **946,028 B**（错误格式），所以 TZ/PAS 拒绝。
  使用 OnePlus 8 Pro Nura mainline 项目同样使用的 `pil-squasher` 处理后，正确文件
  是 **1,978,164 B**，SHA-256
  `d39cc6a0d3dd37422c04a4f5ef9c4ad83b47d882f3eae3f9e48314dc716071ae`。
  工具源码 `artifacts/pil-squasher`（linux-msm/pil-squasher）；
  `pil-squasher /tmp/venus-pil.mbn /mnt/.../image/venus.mdt`。这一步不是改签名，只是
  把 split mdt+bNN 正确拼成 mbn 并保留各行分段长度/偏移。
- 用该固件在 v149 + runtime overlay 加载 qcom-iris：无 -22；`v4l2-ctl -d /dev/video0
  --info` 显示 `iris_driver` / `Iris Decoder`；`v4l2-ctl --list-formats` 有
  NV12, Q08C, P010, Q10C。ffmpeg 生成 320x240/30fps 1s H.264 testsrc2（37,991 B），
  `gst-launch-1.0 -q filesrc location=/tmp/test.h264 ! h264parse ! v4l2h264dec !
  fakesink` **rc=0**，dmesg 无 IRIS 错误。
- 持久化：按授权刷 **v150**（`artifacts/bringup-v150/boot-v150-venus-early.img`，
  SHA `e08c2c2c27c4c78b0d8b73ef3fde1c4bb2bcaaaadbaaad52f09199c7161c2315`；
  DTB `d34fe492…` 开机 &venus firmware-name=`qcom/sm8250/venus.mbn`，kernel/
  initramfs/cmdline 同 v149）。rootfs 的 `/usr/lib/firmware/qcom/sm8250/venus.mbn`
  和 `/usr/lib/firmware/qcom/vpu/vpu20_p4.mbn` 均为正确 d39cc6a0… 文件；blacklist
  `/etc/modprobe.d/op9r-disable-venus.conf` 去掉旧 patched Venus 竞争。重启后
  boot_id `f9a00c5b…`、failed 0、Iris 开机自动 probe、v4l2-ctl 与 H.264 解码再次
  rc=0。**#7 现为 ✅ 通过。回滚 v149 (`/root/boot-v149-slpi-fastrpc.img`) 可用但
  不带开机 Venus。**
- 同时从 `/dev/sde9`（dsp 分区，只读）拷 9 个 `sdsp/` 文件至
  `/usr/share/qcom/sm8250/OnePlus/lemonades/dsp/sdsp`，`sns_bring_to_ear.so`/
  `wigig_sensing.so` 缺失警告消失；ssccli 仍 UNKNOWN（#10–#12 仍 🟡）。
- WSL: commit `5bf53714d49f487a806930f8fb4bf8f1d79d8043`, tag `v150-venus-decode`,
  patches `patches/v150-venus-decode.patch` + full 刷新。
