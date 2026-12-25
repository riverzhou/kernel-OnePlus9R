# 项目状态与证据记录

最后更新：2026-12-25 14:10（Asia/Shanghai）

## 2026-12-25 15:18 vk4k-test HUD 镜像修复与简化

- 修 Vulkan NDC Y 向下：3D proj 和 HUD 矩阵都进行 Y flip；HUD 文案简化为
  `FPS 60  V ON/OFF`，去掉 SYNC；重新编译安装成功，1s 4K 测试 62 帧 rc=0。

## 2026-12-25 15:06 vk4k-test 实时 FPS HUD 与 V 键垂直同步切换

- 左上角七段数码 HUD：`FPS xxx  SYNC ON/OFF`，0.5s 刷新，独立 HUD pipeline（无深度测试）；`MAX_INSTANCES` 256。
- **V** 键在 FIFO(vsync on)/MAILBOX(vsync off) 切换并重建 swapchain。原生 Wayland 4K 实测
  FIFO → MAILBOX → FIFO，打印 FPS 从 ~57 升至 ~155，再回 FIFO；无崩溃。
- 修复 vk4k.c 中文标题的 UTF-8 编码，Pango invalid UTF-8 警告消失。

## 2026-12-25 14:58 vk4k-test ESC 退出与内屏开关异步状态修复

- vk4k-test 窗口标题带 `[ESC 退出]`；uinput KEY_ESC 实测 60s 测试在 2.56s 提前退出，rc=0。
- 内屏开关 GTK 改用 Gio.Subprocess 异步 + 切换中禁用来消除 UI 卡顿；新增读取 DSI
  DPMS，全局熄屏时禁用并提示先按电源键唤醒（避免 bl_power 0 写入 EINVAL）。
  改为 `op9r-internal-panel@off.service` / `@on.service` 目标态 unit（不再盲 toggle），
  polkit 限定 UID 1001 启动；实测 0→4→0 成功，DP-1 dpms 保持 On。

## 2026-12-25 14:53 vk4k-test 原生 Wayland 丰富场景、libdecor 与 GNOME 图标

- 安装 libdecor GTK/Cairo 插件，SDL Wayland 警告消失；vk4k-test 原生 Wayland 4K
  实例化场景 477 frames / 8 s，59.57 fps。
- 新增 `op9r-vk4k.desktop` + SVG 图标，GNOME 应用列表显示 **OnePlus 9R 4K Vulkan 测试**；
  gio launch 已验证启动。

## 2026-12-25 14:45 内屏开关 GTK 拨片、DP-only 联锁、电源键外屏模式

- `op9r-panel-app` GTK4 拨片窗口；未接 DP 时开关禁用，CLI/root helper 也拒绝无外屏
  操作；ON = 仅关内置背光，OFF = 恢复内置屏。
- 电源键 helper：接外屏且 DSI DPMS On 时只 toggle 内置 `bl_power`（uinput KEY_POWER
  实测 0->4，DP-1 dpms 保持 On）；无外屏时仍走原 GNOME ScreenSaver 全局息屏。
- 未实现完整 CRTC/DSI powerdown；当前是背光级关闭（DSI dpms sysfs 只读，DisplayConfig
  移除内屏在 GNOME51 有崩溃史）。GNOME Shell 是 Wayland；Xwayland :0 供 X11 应用，
  4K vk4k-test 走 X11 表面。

## 2026-12-25 14:35 v153 Lemonades Kernel 已授权刷机并生效

- 写入 `/dev/sde11` 前 v152 prefix `36e845fb…`，v153 `dc0328ed…` 回读一致；
  重启后 **uname `7.3.10-lemonades`**，boot_id `6d8a0c9f-3b24-421b-8ff9-d220f2570aee`。
- 重启后：failed 0，hexagonrpcd active，SLPI running，iio-sensor-proxy active，
  HasAccelerometer/HasAmbientLight/HasProximity 均 true，qcom_iris 驱动正常，
  DP-1/DSI-1 connected + dpms On，29 个模块加载（含 qcom_iris）。
- 模块目录 `/lib/modules/7.3.10-lemonades` 已在新 boot 下验证可用；回滚 v152。

## 2026-12-25 14:30 外接 4K Vulkan 1.3、内屏单独开关与 Lemonades Kernel 命名

- `tools/vk4k-test` 原生 Vulkan 1.3 全屏 4K 3D 测试：Turnip Adreno 650 API 1.3.354，
  dynamic rendering/synchronization2/timeline semaphore/push constants/D32 depth；
  X11 全屏 3840x2160、swapchain 4 images；10 s **599 frames, 59.81 FPS**。当前内核不用
  扩大 Vulkan buffer/CMA。详见 docs/vulkan-4k-external-display.md。
- 新增“OnePlus 9R 内屏开关”应用项：仅在 DP 连接时通过 systemd/polkit 写内置背光
  `bl_power 0<->4`，实测 DP-1 dpms 保持 On；udev 在 DP 拔出时自动恢复内屏背光。
  这是背光级单独关闭（内屏 DSI dpms 节点只读），不是完整 DSI CRTC powerdown。
- 正式命名 **Lemonades Kernel**，release `7.3.10-lemonades`；WSL config commit
  `a06b32262`，本地构建 v153 候选 `dc0328ed…` + 对应 modules。当前运行仍为
  v152 `7.3.10-lemonades-bringup`，**未在未授权下刷机**；新 boot 回滚为 v152。

## 2026-12-25 14:10 最终补丁/配置审核与整理

- 内核 v152 sensor-devinfo 系列重整为 4 个干净提交（binding / driver / 9R DTS / config），
  全部补 Signed-off-by；WSL HEAD `cd85cbf1a`（48 个补丁），tag `v152-sensor-devinfo`
  已移动到审核后的 HEAD，另有 `audit-2026-12-25-v152`。
- 修正配置 fragment：补 `CONFIG_QCOM_ONEPLUS_SENSOR_DEVINFO=y`（否则干净构建会丢传感器
  驱动），删掉无效的 `CONFIG_SND_SOC_QCOM_OFFLOAD_UTILS=y`；158 个 fragment 符号与
  resolved v152 `.config` 0 mismatch，独立 defconfig+merge+olddefconfig 复现的 `.config`
  逐字节一致。
- 清掉 v152 新文件的 CRLF、错误可执行位、DTS 追加块的缩进/长行/块注释/空白；
  补丁增量 checkpatch **0 errors**（仅 2 个 MAINTAINERS 建议 warning），全系列
  v7.3.10..HEAD checkpatch 0 errors / 30 warnings / 34 checks（历史驱动风格的 advisory，
  未改动已验证硬件路径）。`git diff --check v7.3.10` 无输出。48 个 patch 在 v7.3.10
  干净 worktree 用 `git am --keep-cr` 应用成功且 tree hash 一致
  （`fc85182ce58…`）。
- 详细报告：[docs/kernel-audit-v152-2026-12-25.md](kernel-audit-v152-2026-12-25.md)。
  用户态传感器补丁/helper 整理到 `patches/userspace/`，patch 文件重新导出。
- 审核后重新编译 Image + DTB 成功；变更仅为格式/配置文字，当前设备仍运行已验证的
  v152 boot（`36e845fb…`），未重新刷机。

## 实机验证（2026-12-25 11:14）：iio-sensor-proxy SSC + udev 规则后 D-Bus accelerometer 可用

- 自建 iio-sensor-proxy 3.9（-Dssc-support=enabled，含 claim patch）并安装 Y700 的
  `60-iio-sensor-proxy.rules` 到 `/etc/udev/rules.d/`，trigger fastrpc-sdsp 后重启服务。
  `HasAccelerometer=true`、HasProximity=true、HasCompass 有 heading，monitor-sensor 可见
  accelerometer orientation/tilt 变化；`ssccli gyroscope` 也有 live 数据。
- `ssccli --sensor light` 仍 UNKNOWN：debug 显示查找 `ambient_light` 返回
  `No 'ambient_light' sensor available`，HasAmbientLight=false → #12 仍阻塞。
  GNOME 自动旋转的完整 GUI 验收尚未做（需登录会话确认方向），仍保持
  13 完成 / 3 项部分（#10–#12）的保守统计。
## 实机验证（2026-12-25 11:12）：v152 sensor-devinfo 移植成功，accel/gyro 首次出数

- 移植 OnePlus 8 Pro Nura 的 `oneplus-sensor-devinfo` 驱动 + SMEM legacy/2-3-chip 布局补丁，
  用 9R 原厂 `kona-20828-sensor.dtsi` 的 `oplus_sensor` 数据生成 DTS；`CONFIG_QCOM_ONEPLUS_SENSOR_DEVINFO=y`。
  v152 boot `36e845fb…` 写入 `/dev/sde11` 回读一致，boot `fe2eaa67…`。
- `ssccli --sensor accelerometer` 返回 live 三轴（如 X=8.64 Y=-0.06 Z=4.67 m/s²，rc=0）；
  `--sensor gyroscope` 返回 live 三轴角速度（rc=0）。#10/#11 的硬件链路成功。
- `ssccli --sensor light` 仍 UNKNOWN；Ubuntu `iio-sensor-proxy 3.9` 没有 SSC backend
  （启动即 `No sensors or missing kernel drivers`），D-Bus net.hadess.SensorProxy 不存在；
  GNOME 自动旋转尚未验证。#10/#11 仍可能需自建 iio-sensor-proxy(-Dssc-support=enabled) 完成
  GUI 验收；#12 光感仍阻塞。统计仍 13 完成 / 3 项部分（#10–#12）等待完成验收。
- WSL v152 审核后 HEAD `cd85cbf1a`（tag `v152-sensor-devinfo` / `audit-2026-12-25-v152`）；video (v150) 与 SLPI 在 v152 均正常。
## 实机验证（2026-12-25 11:00）：#7 硬件视频解码突破，**v150 已通过**

- **根因**：此前手工 `cat venus.mdt b00..b19` 得到的 946,028 B 文件格式不对，
  `qcom_scm_pas_init_image` 的 -22 是加载了错误拼接固件所致，并非 TZ 拒绝。
  改用 OnePlus 8 Pro Nura mainline 同款 **pil-squasher**：
  `pil-squasher /tmp/venus-pil.mbn /image/venus.mdt` → **1,978,164 B**，
  SHA-256 `d39cc6a0d3dd37422c04a4f5ef9c4ad83b47d882f3eae3f9e48314dc716071ae`。
- **运行时**（v149 + overlay）：`modprobe qcom-iris` (旧 patched/可用模块) + overlay，
  dmesg 无 -22；`v4l2-ctl -d /dev/video0 --info`：Driver `iris_driver`，Card
  `Iris Decoder`；formats NV12/P010/Q08C/Q10C。`ffmpeg` 生成 320×240 1s H.264，
  `gst-launch-1.0 … h264parse ! v4l2h264dec ! fakesink` **rc=0**。
- **持久化**：已按授权重刷 **v150** boot（`artifacts/bringup-v150/boot-v150-venus-early.img`，
  SHA `e08c2c…`，28,508,160 B；只改 DTB 开机 `&venus` + firmware-name
  `qcom/sm8250/venus.mbn`，核/initramfs/cmdline 同 v149）。rootfs 已安装正确
  pil-squasher venus.mbn（同时覆盖 `qcom/vpu/vpu20_p4.mbn`）、blacklist 旧
  patched venus 模块（`/etc/modprobe.d/op9r-disable-venus.conf`）、写入
  `qcom/sm8250/venus.mbn`。重启后 boot_id `f9a00c5b…`，failed 0，SLPI running，
  hexagonrpcd active，Iris 自动 probe 成功，v4l2-ctl 与 gst H.264 解码再次 rc=0。
  **#7 现在 ✅ 通过**；回滚为 v149 `/root/boot-v149-slpi-fastrpc.img`（注意 v149
  无开机 Venus 而不会自动出硬件解码；但恢复稳定）。
- **附带修复**：从 `/dev/sde9`（dsp 分区）只读复制 `/sdsp` 9 个文件（包括
  `sns_bring_to_ear.so`、`wigig_sensing.so` 与 map 文件）到
  `/usr/share/qcom/sm8250/OnePlus/lemonades/dsp/sdsp/`（fastrpc 所有），重启 SLPI 后
  先前的 missing bring_to_ear/wigig warnings 消失；ssccli 仍 `UNKNOWN`，但 #10–#12
  仍 🟡 部分。blacklist venus 模块是为避免与 Iris 竞争。
- 当前统计：**13 项完成（0,1,2,3,4,5,6,7,8,9,13,14,15）、3 项部分阻塞
  （10,11,12）、0 未开始**。WSL 新增提交 `5bf53714d` tag `v150-venus-decode`；
  Windows 文档/补丁同步推送。
## 实机验证（2026-12-25 09:52）：v149 SLPI/Timer、hexagonrpcd 0.5 起来；传感器仍无读数

- **v149 boot 已实测**：`boot-v149-slpi-fastrpc.img` SHA-256
  `951b4ab9a87eb5edd8921f9bd8e66ccdf6cd00dc0342de3758575b2edece6c8b`，
  28,508,160 B，已按用户 09:20 授权写 `/dev/sde11`（写前 `dc831c…`、写后
  `951b4a…` 回读一致）。kernel gz/initramfs-v45/cmdline 与 v148 相同，DTB
  `657c9aca…` 新增 `fastrpc_mem` 8MiB CMA、SDSP/CDSP memory-region、`&slpi`
  firmware。WSL 提交 `9903669b0`（tag `v149-slpi-fastrpc`）含 fastrpc client-id
  回归回退；当前 boot_id `93df0436-…`。回滚 v148 仍在。
- **SLPI up**：rootfs 有 `/usr/lib/firmware/qcom/sm8250/slpi/slpi.*`（24 文件，
  来自只读 `/dev/sde4` modem）。首次 probe 早于 rootfs 挂载会 -ENOENT；
  `op9r-slpi-rebind.timer`(OnBootSec=2s) → `/usr/local/sbin/op9r-slpi-rebind.sh`
  unbind/rebind `5c00000.remoteproc` 后 dmesg `remote processor slpi is now up`
  （5.34s），`/dev/fastrpc-sdsp` 出现。SLPI 状态 running。
- **hexagonrpcd 0.5.0**（自 y700-ref-shio-ubuntu 源码包+7 个补丁本地编译，
  `/usr/local/bin`）+ Ubuntu libssc2/libssc-bin + 针对 `/odm` 的 builder 补丁。
  服务 drop-in 使用 `-f /dev/fastrpc-sdsp -d sdsp -s -R
  /usr/share/qcom/sm8250/OnePlus/lemonades`；prefix 有 vendor 84 JSON、ODM 14
  config + sensor_config.json、sns_reg.conf、socinfo（soc_id=356, hw_platform=MTP
  等）与从 persist 只读复制来的 505 条 registry。已修 registry rename 权限；
  service enabled 仅通过 `op9r-hexagonrpcd-launch.timer`(OnBootSec=9s)。
  `/dev/fastrpc-sdsp` + hexagonrpcd active；ssccli 的 `registry` 可用，
  但仍 `No 'accel' sensor available` → `Unable to initialize accelerometer
  sensor: UNKNOWN`；light 同样。**#10–#12 仍 🟡 部分，不可写通过。**
- **启动时间回归已修**：曾把 rebind 放进 multi-user 依赖导致 graphical 9.1–10.9s；
  改成两个 timer 后 critical-chain graphical.target **3.222s**（`systemd-analyze
  time` 打印 8.934s，统计仍含 timer 任务，待确认）。不要把这两个服务设回
  multi-user Wants。
- **GDM greeter 自动 suspend**：09:39:23 gsd-power（GDM greeter 的
  user@60578.service）请求 suspend，NM 断 WiFi；不是 WiFi 驱动故障。已加
  `/usr/share/gdm/dconf/99-op9r-no-autosuspend`（sleep-inactive timeout=0/type
  nothing）并跑 `/usr/share/gdm/generate-config`；待超过 20 分钟复验。
- **09:56 #7 追加**：从只读 `/dev/sde4` 找到 9R 的 `venus.mdt + b00..b10 + b19`，
  拼出 946,028 B 的 `venus.mbn`（SHA `4a235988…`）；old Venus 与 Iris 加载它或
  linux-firmware vpu20_p4 均仍然 -22；K40S 后期日志也同样 -22（并非已工作方案）。
  试验已清理，video-codec 回 disabled。
- 详细：[docs/slpi-sensor-bringup-2026-12-25.md](slpi-sensor-bringup-2026-12-25.md)。

## SLPI 准备（2026-12-25 09:22）：固件 + hexagonrpcd/libssc 就位，传感器仍未实现

- 只读挂载 `/dev/sde4`（PARTLABEL=modem）确认 `/image/slpi.mdt`、`slpi.b00..b21`、
  `slpir.jsn`/`slpius.jsn`（约8.1MB）存在；复制 `slpi.*` 到 rootfs
  `/usr/lib/firmware/qcom/sm8250/slpi/`（24 文件，7.9MB）；未写 modem 分区，已卸载。
- apt 安装 Ubuntu 26.10 的 `hexagonrpcd 0.4.0-1`、`libssc2 0.4.4-2`、`libssc-bin`、
  `libhexagonrpc0.4 0.4.0-1`。`ssccli --help` 正常；但默认 enabled 的
  `hexagonrpcd.service` 因没有 SLPI `/dev/fastrpc-sdsp`，报
  `Could not attach to FastRPC node: Operation not permitted` exit 4。已
  `disable --now` 三个 hexagonrpcd unit 并 reset-failed，`systemctl --failed` 回到 0。
- 下一步是给内核 DTS 加 `fastrpc_mem` CMA + fastrpc memory-region、开启 `&slpi`
  (`qcom/sm8250/slpi/slpi.mdt`) 与本机 fastrpc 回退；需要新 boot（另行授权）或
  可验证的 runtime overlay 试验。hexagonrpcd 还要把 `-R` 指到本机 sensor
  config/registry（当前未提取）。
- 同型号参考 `op9r-ref-lemonades-linux` 的 SLPI 也还没让 ssccli 看到 accel/gyro；
  #10–#12 仍 ⬜ 未开始/未通过。细节：[docs/video-sensor-investigation-2026-12-25.md](video-sensor-investigation-2026-12-25.md)。

## 调查记录（2026-12-25 09:15）：#7 硬解尝试被 PAS/TZ -22 拒绝，传感器依赖 SLPI

- **#7 硬件视频解码 → 🟡 阻塞，未通过**。live config 有 MEDIA/VIDEO_DEV/
  VIDEO_QCOM_VENUS/VIDEO_QCOM_IRIS=m，但 rootfs 原无 `.ko`；`video-codec`
  节点 disabled。为试验编译 modules（只装 Venus 依赖闭包 11 个 `.ko` + fastrpc，
  /lib/modules/7.3.10-lemonades-bringup，约7MB）、解压
  `qcom/vpu/vpu20_p4.mbn` plain；写 runtime overlay 模块成功把节点改 okay
  （`of_overlay_fdt_apply ret=0 id=1`，/dev/video0/1 出现）。但 Iris 和
  开启 gating 的旧 Venus 均在 `qcom_pas_init_image` 失败：
  `qcom-iris ... error -22 initializing firmware qcom/vpu/vpu20_p4.mbn` /
  `qcom-venus ... error -22 initializing firmware qcom/vpu-1.0/venus.mbn`。
  试 upstream Sep-2026 PAS context migration
  (`devm_qcom_pas_context_alloc`+`qcom_mdt_pas_load`+
  `qcom_pas_prepare_and_auth_reset`) 和 `use_tzmem=true` 仍 -22。
  vendor-9r-605.img / odm-605.img / super 未见 vpu 文件；无 stock VPU blob。
  与社区 Radxa Q6A 同现象（iris 7.x -22；建议关 UEFI HypervisorOverride，但
  手机无该开关）。**已清理 runtime overlay，节点回 disabled，/dev/video*
  消失；WSL kernel tree 恢复 clean，尝试 patch 在 ignored
  artifacts/venus-test/venus-iris-attempted.patch。**
- **#10–#12 → ⬜ 未开始（已定位）**：无 IIO 设备、无 SLPI firmware；官方
  605 DT 是 OPLUS sensor-devinfo（BMI260/ICM4X6XX、STK33502、SX9324、
  TCS3408 等）; iio-sensor-proxy 已装但无 IIO。同型号参考
  op9r-ref-lemonades-linux 的 SLPI 也还没通过 ssccli 看见 accel/gyro。
  详见 [docs/video-sensor-investigation-2026-12-25.md](video-sensor-investigation-2026-12-25.md)。
- 当前 #0–#15：**12 完成、1 部分/阻塞（#7）、3 未开始（#10–12）**；
  今天目标还差 4 项。设备仍在运行，无硬件参数改动。

## 实机验证（2026-12-25 08:52）：#2 USBHUB/USB3/NIC、#8 蓝牙音乐通过

- **#2 USBHUB/USB3/NIC → ✅**：用户接入带电源的 USB-C Hub（Genesys Logic
  USB2 05e3:0610 + USB3 05e3:0626 4-port hub）：
  - `lsusb -t`：root `Bus 002` 10000M → hub 5000M → **ASIX AX88179**
    (`0b95:1790`, driver `cdc_ncm`) + **ASMedia ASM1051** (`174c:55aa`,
    `usb-storage`)；USB2 hub 下 Fresco Logic Billboard (`1d5c:7102`)。
  - NIC `enx…` operstate up / speed **1000Mb/s** / link detected yes；
    NetworkManager `有线连接 1` connected 并通过 DHCP 取得地址；device 向该
    interface 的网关 ping 1/1 OK。未记录接口 IP。
  - USB3 存储 `/dev/sdg`（`usb`，Lenovo SSD SL700 1TB，1000204886016 B）；
    `dd if=/dev/sdg of=/dev/null bs=1M count=64 iflag=direct` 返回成功（只读，无写）。
  - typec 当前 `data_role=[host]`、`power_role=source [sink]`（带电源 Hub →
    host+sink）；`hw_charge_enabled=1`/Charging，TCPM online=1。这符合
    host+sink 的已审计充电门控；没有改任何参数。
- **#8 蓝牙音乐 → ✅**：HUAWEI FreeBuds 4E 已 Pair/Connected，UUID 含
  `Audio Sink`。PipeWire/WirePlumber sink（id 69）
  `api.bluez5.profile=a2dp-sink`、`api.bluez5.codec=sbc`，且为默认 sink。
  用 `pw-play --target=69 /tmp/bt_tone.wav`（2s 1kHz）返回 0，**用户确认耳机
  实际听到声音正常**。只做 A2DP sink；HFP/通话未测。
- 此时 #0–#15：**12 完成**（0–6、8、9、13–15）、**0 部分**、**4 未开始**
  （#7 硬件视频解码、#10 重力、#11 陀螺仪、#12 光线传感器）；今天目标还差 4 项。
  未改电压/电流/时钟/DTS/config 参数。

## 实机验证（2026-12-25 08:45）：#13/#15/#14 通过、PWR-05 校准

- **PWR-05 关屏延迟校准**：180s idle-delay 实测 190.619s 才 DPMS Off；把
  `org.gnome.desktop.session idle-delay` 配为 **170s**（补偿 GNOME 51 约 10.6s
  的 idle→DPMS-off 延迟）后，uinput KEY_A 记 t0 实测 **180.629s** 后
  `dpms=Off`/`bl_power=4`；无 s2idle（suspend_stats 0/0）。repo
  `rootfs/overlay/usr/lib/op9r/op9r-power-policy.sh` 已改为 170 并部署到
  `/usr/lib/op9r/op9r-power-policy.sh`（注释说明校准），当前 session 读回 170；
  autostart 会在后续登录继续设置。
- **物理电源键（用户手按）**：08:33:32 屏幕已 idle 熄灭时用户短按→daemon 日志
  `power key while screen is off: letting GNOME wake` → saver false/bl 0/
  brightness 628/dpms On/enabled enabled/display-controller+DSI active/
  GPU suspended；08:34:25 亮屏时再短按→`power key: screen off (ScreenSaver active)`
  → saver true/bl 4/dpms Off/enabled disabled；suspend_stats 保持 0/0。
- **物理电源键从 s2idle 唤醒（PWR-04）**：用户确认后在 08:39:49 设 300s RTC
  fallback 并 `systemctl suspend --no-block`，用户按物理电源键；设备 ~2s 后
  回到 SSH。`suspend_stats success/fail=2/0`；dmesg
  `PM: suspend entry (s2idle)` 1243.442807 → `PM: suspend exit` 1244.840995；
  **RTC wakealarm 仍 pending（`145281`）→ 不是 RTC 唤醒**（随后已清掉）。
  resume 后 saver false、`bl_power=0`、dpms On/enabled enabled、gnome-shell
  (pid 2937) 存活；daemon 日志 `resumed (success=2)` + `power key while screen
  is off: letting GNOME wake`。
- **s2idle 后 idle 复测**：最后输入 08:40:02 后，到 08:43:27 查得
  `dpms=Off/bl=4/saver=true`（正常约 3 分钟熄灭，未复现之前的 ~30s 早熄屏；
  mid-check 08:42:49 仍 On）。PWR-04/05 通过；#13/#15 更新为 ✅。
- **#14 CPU 调度/休眠**：policy0/4/7 全部 `schedutil`；单线程 cpu7 3s 峰值
  **3187200 kHz**；8 核 3s 峰值 policy0=1804800、policy4=2419200、
  policy7=3187200；8 核 15s 持续仍各达峰值（热量峰 84.1°C；未做长时间
  热压力）。`powerprofilesctl` 当前 balanced（只有 balanced/power-saver）。
  s2idle 3 轮 RTC + 物理唤醒 1 次成功；#14 记为 ✅（未改 freq/governor 参数）。
- **剩余**：#2 目前 `lsusb` 只有两个 root hub（无 Hub/USB 网卡/存储接入；
  typec 角色 host/source），待物理接入；#8 已配对只有 HID（QingLong 4.0、
  Logi M196），无蓝牙音频设备；#7 venus DTS disabled、config 无 MEDIA/VENUS；
  #10–#12 slpi 未启用。**本轮没有改任何电压/电流/时钟/DTS/config 参数**。

## 实机验证（2026-12-25 08:24）：v148 static-init、S2/S3、#13/#15 进展

- **S1 静态 C init 已真机验证**：用户 07:57 授权后，把
  `artifacts/bringup-v148/boot-v148-static-init.img`（28,508,160 B，SHA-256
  `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`）写入
  `/dev/sde11`；写前 prefix（29,286,400 B）为 v147 `cda67f0e…`，写后 prefix
  回读 `dc831c03…` 一致。重启 uname 仍 #107；`dmesg`：
  `[1.772525] LEMONADES-BOOT: mounting /dev/sda14 on /sysroot`、
  `[1.820827] LEMONADES-BOOT: switching to systemd`；`systemctl is-system-running`
  = running，GDM active。kernel/DTB/cmdline 与 v147 相同，只有 initramfs。
  回滚 `/root/boot-v147.img` 仍在。
- **S2/S3 基线/结果（单次快照，不是统计平均）**：
  - v147 基线：`systemd-analyze time` 1.722s kernel + 3.377s userspace = 5.099s；
    failed units geoclue（1m30 级）、upki-fetch（30s）；enabled 63 / running 26 /
    system timers 3。
  - v148 static init 后、S3 前：1.834 + 3.411 = 5.246s。
  - 最终（S3 + 用户态清理后新 boot）：**1.453 + 3.643 = 5.096s**，
    graphical.target 3.636s；failed 0；enabled **51** / running **24** / system
    timers **1**；登录后内存 used 2026→**1920 MB**（available 5419→5525 MB）。
    **总启动时间没有显著改善（在波动范围）；** 明确收益是移除 2 个失败的长超时
    服务、禁用一批 unit/timer、autostart/扩展精简。
  - 已 mask：`geoclue.service`、`upki-fetch.{timer,service}`、`udisks2.service`、
    `ModemManager.service`（#17 后置，需要 modem 时再 unmask）；已 disable：
    `networkd-dispatcher.service`、`lvm2-monitor.service`、`openvpn.service`、
    `cloud-init-network.service`、`cloud-init-hotplugd.socket`、
    `snapd.system-shutdown.service`、`snapd.snap-repair.timer`、
    `mdcheck_continue.timer`、`mdcheck_start.timer`、`mdmonitor-oneshot.timer`。
    用户 timers `ubuntu-insights-collect/upload`、`launchpadlib-cache-clean` 已
    globally+river mask（list-timers 仍列但无 NEXT）；隐藏 autostart 7 个、禁用
    snapd*/web-search 扩展（保留 dock/appindicators/tiling/myna-shell/ding）。
    **没有**碰 NetworkManager、netplan-configure 或 ssh：9R 的 WiFi 连接只在
    `/etc/netplan/90-NM-*.yaml` 中，这几个是网络/SSH 保活必需；重启后 WiFi SSH 正常。
- **#13/PWR-01/02**：
  - 15s 临时 idle：22s 后 ScreenSaver active、`bl_power=4`、DSI `dpms=Off`/
    `enabled=disabled`、display-controller 与 DSI `runtime_status=suspended`、
    GPU runtime suspended、`dsi0vco_clk` enable_cnt=0；suspend_stats 保持 0
    （未进 s2idle）。
  - 新守护 `op9r-powerkey-toggle.py` + unit 已安装并 enable（库内
    `rootfs/overlay/usr/local/sbin/op9r-powerkey-toggle.py` 与
    `rootfs/overlay/etc/systemd/system/op9r-powerkey-toggle.service`）。它只读
    evdev KEY_POWER：亮屏时调 `gnome.ScreenSaver.SetActive(true)`；熄屏时让 GNOME
    自己唤醒；s2idle resume 后 1s 防重；不写背光/DRM sysfs、不 suspend/poweroff。
    重启后仍 active/enabled。uinput 实测：亮屏短按→熄屏；再按→恢复；suspend_stats
    在熄屏/亮屏过程保持 0。
  - **干净 180s 实测（重启并登录后，uinput KEY_A 记 t0）**：**190.619s** 后
    `dpms=Off`/`bl_power=4`/ScreenSaver true；未 auto suspend（0/0）。比
    PWR-05 初始“180s 后 ≤1s”目标慢 10.6s，原因未定位（GNOME 51 自身 idle 检测
    粒度），**待优化 → #13 仍 🟡 部分，不写成完全通过**。uinput 电源键→dpms On
    的唤醒延迟实测 **0.405s**（前一次 15s 测试）。另在 s2idle 后曾观察过 KEY_A 后
    约 30s 就又熄屏，干净重启后未复现，待查 resume 后 idle 计时。
- **#15/PWR-03/04/05**（上一次 boot，之后已重启）：
  - `mem_sleep=[s2idle]`；`rtcwake` + `systemctl suspend` 连续 3 轮
    `success=3 fail=0`：`PM: suspend entry (s2idle)`→`PM: suspend exit`，resume
    后 GNOME session/显示正常。
  - GNOME Shell 51 `ui/status/system.js` 有 `_('Suspend')` 系统菜单动作；
    zh_CN `gnome-shell.mo` 的 Suspend 翻译“挂起”改为“休眠”（备份
    `/root/gnome-shell.mo.pre-op9r`，gettext 校验=休眠）；旧
    `op9r-suspend.desktop`（Name=休眠、Exec=systemctl suspend）仍在。
  - **未做**：s2idle 下物理电源键唤醒（3 轮是 RTC 唤醒）→ PWR-04 仍需用户按键确认；
    PWR-05 关屏延迟未达初始目标。当前 #15 仍 🟡。
- **其他现状**：#2 未测（物理 USB Hub/USB3 存储未接）；#14 governor=schedutil，
  policy0/4/7 max 1.8/2.42/3.1872 GHz，balanced，热区 34–41.5°C，未调优；
  #8 已配对设备只有 HID（QingLong 4.0、Logi M196），无蓝牙音频设备；
  #7 venus DTS 节点 upstream 存在但 `status=disabled`、config 无 MEDIA/VENUS；
  #10–#12 slpi 无驱动/配置 → 未开始。
- 本轮没有改任何电压/电流/时钟/DTS/config 参数；重启后 WiFi SSH、GDM 登录、
  2 次 uinput 登录、显示背光/DPMS 正常。测试证据在 ignored `artifacts/baseline/`。

## 需求更新（2026-12-25 07:42）：休眠节电系统 PWR-01–05（参考 Y700）

- 用户要求参考 Y700 的休眠节电方案，并把 5 条写入需求文档：新增
  [docs/requirements.md](requirements.md)（PWR-01–PWR-05）：180s 无输入关闭
  显示系统（背光 + DPMS/connector/display-controller/DSI + GPU 显示链路；
  不自动 s2idle）、电源键恢复/切换显示系统、GNOME 系统菜单“休眠”→ s2idle、
  s2idle 下电源键唤醒、响应灵敏的量化验收目标（初始目标与记录表）。
- 同步更新 README、AGENTS §1.3/§7、HANDOFF、[docs/driver-roadmap.md](driver-roadmap.md)
  （#13/#15 的验收文本 & 新增“休眠节电需求”摘要）。需求文档记录 Y700 对照
  （单一熄屏执行器、ScreenSaver→Mutter DPMS Off、背光关、evdev/短按电源键/
  防重）与安全边界（不照抄背光节点/数值、不改 LAB/IBB/电压/时序、不用
  DisplayConfig 自动移除内屏）。
- **状态不变**：#13/#15 仍 🟡 待回归；v55 的 Phosh 证据不算 GNOME 51 验收。
  **本轮只更新需求/文档，没有新实测**；S1 静态 C init 候选仍未刷机未验证。

## 文档修正（2026-12-25 07:35）：USB 串口只用于 bring-up，已退役、不回归

- 用户 07:33 明确：**USB 串口只是最初内核 bring-up 阶段的调试手段；现在系统已有
  网络连接，完全不需要它，不列为需求，也不需要回归。**
- **#0 恢复为 ✅ 已完成**：boot 日志 `console=tty0` 已验证；USB 串口是历史调试
  通道。v147 cmdline 只有 tty0/ttyMSM0、没有早期 v17–v20 的 `console=ttyGS0`
  是预期状态，不是缺口。不要把 USB 串口列入待回归/未完成，也不用把
  `console=ttyGS0` 加回 cmdline。
- 更新 README、AGENTS §1.1/§7、HANDOFF、[docs/driver-roadmap.md](driver-roadmap.md)
  （去掉 #0 队列行并重排为 13 步；统计恢复为 **#0–#15：7 完成
  （0、1、3、4、5、6、9）/ 4 部分或待回归（2、13、14、15）/ 5 未开始**；
  今天目标还差 9 项）。
- 仍无新实机测试；S1 静态 C init 候选仍为本地构建、未刷机未验证。

## 本地构建/文档更新（2026-12-25 07:30）：今日执行队列、系统优化、静态 C init 候选

- 用户 07:23 修订：**相机 / Modem / GPS（#16–#18）后置，不作为今天目标**；今天目标
  = #0–#15 全部达到验收 + 系统优化（参考 Y700：启动速度、资源开销、静态 C init）。
  README、AGENTS §1.1/§1.2/§7、HANDOFF 与 [docs/driver-roadmap.md](driver-roadmap.md)
  增加了“今日执行队列”拆解/顺序；系统优化细节见
  [docs/system-optimization.md](system-optimization.md)。
- **S1 静态 C init 本地已构建，未刷机、未启动验证**：新增 `initramfs/init.c`
  （532,328 B static aarch64 ELF；挂 devtmpfs/proc/sysfs/tmpfs → 等 `/dev/sda14`
  → ext4 `MS_NOATIME` 挂 `/sysroot` → move 伪文件系统 → chroot → exec systemd）；
  `scripts/wsl/build-initramfs.sh` 改为 `aarch64-linux-gnu-gcc -static -Os -s
  -Wall -Wextra -Werror`，不再安装 BusyBox。initramfs-v45：
  **9,755,055 B gz**（v44 10,531,719 B；-776,664 B / -7.4%）、raw 21,412,352 B
  （-1,450,496 B）、49 entries、无 busybox、firmware 树与 v44 `diff -r` 相同；
  SHA-256 `5a1ee16fd0aff5e45d19a3388fcfed3cb155acb39781510aeb86559535823018`。
  候选 `artifacts/bringup-v148/boot-v148-static-init.img`：28,508,160 B，
  SHA-256 `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`，
  与 v147 解包对比只有 ramdisk 不同（kernel/DTB/cmdline 相同）。**没有写
  `/dev/sde11`**；回滚点 `/root/boot-v147.img`。
- **修正 #0 状态为 🟡 待回归**：从 v147 boot header 读出的 cmdline 只有
  `console=ttyMSM0,... console=tty0 ...`，不再有早期 v17–v20 的
  `console=ttyGS0`；`g_serial` 在 config，但 v147 的 USB 串口登录未复测。
  因此 #0–#15 目前是 6 完成（1、3、4、5、6、9）/ 5 部分或待回归（0、2、13、14、15）/
  5 未开始（7、8、10、11、12）；今天目标还差 10 项。
  **此条已被 07:35 段修正**：用户说明 USB 串口仅 bring-up 调试、现网络可用、
  不再需要/不回归；#0 恢复 ✅，最新统计见 07:35 段。
- 本轮只做本地构建/静态检查/文档，**没有新的实机测试**；S2 启动基线（`systemd-analyze`
  等）与 S3 服务/资源裁剪待设备时先采集后改。Y700 的服务裁剪不能照搬（9R 的
  NetworkManager/WiFi/PCIe、ADSP 音频必需）。

## 文档更新（2026-12-25 07:15）：驱动模块路线图表

- 按用户给的“驱动模块等级顺序”在 [README.md](../README.md) 与
  [docs/driver-roadmap.md](driver-roadmap.md) 增加路线图/状态表，并同步
  [AGENTS.md](../AGENTS.md) §1.1 与 [HANDOFF.md](../HANDOFF.md)。
- **只整理文档，没有新实机测试**；状态依据下面 v147 已有证据：#1–#15 中 6 项
  完成（1、3、4、5、6、9）、4 项部分/待回归（2、13、14、15）、5 项未开始
  （7、8、10、11、12）。**此段是 07:15 的旧文档记录**：07:23 起 #16–#18 后置；
  07:30 曾把 #0 暂改 🟡，07:35 用户澄清 USB 串口不需要 → #0 恢复 ✅；最新统计
  以上面 07:35 段为准。
- 本次另修正 README 里仍写 v120 的补丁数量/当前 boot/回滚段。

## 最新（2026-12-25 07:05）：v147 回归基线（审计后 clean rebuild + 刷写回归）

- **当前 boot**：v147 `/dev/sde11` SHA-256
  `cda67f0ed1b77f083365f60bdafa0912fff94b207e96f81a2e7101c5ad71526f`
  （29,286,400 B），设备回读一致。Image
  `8c61a11a54f197c96280e473e52aee9b9e17ee01fbd939bf713e94defc2bc8c8`，DTB
  `014c0d179c0aadde7e585651e21abf8d37cee0f185814fbb4e37597c6a401f91`。
  设备副本 `/root/boot-v147.img`；回滚 `/root/boot-v146.img`（旧同功能构建）、
  `/root/boot-v142.img`（16-bit 回滚）、`/root/boot-v135.img`、`/root/boot-v120.img`。
- **重建**：WSL `bd3d3ba74`（42 commits）→ `make clean` →
  `scripts/wsl/build-kernel-bringup.sh`（`-j16` 首次 link 阶段瞬时 SIGSEGV；
  `-j4` 重跑34s成功，非源码错误）。`.config` 仍12099行、SHA
  `8322772a…7db6e03b`，与审计前一致。新 Image hash 因 clean rebuild 的 compile
  timestamp 改变；DTB同 v146。新 boot tag为 `v147-audio24-regression-baseline`。
- **回归（v147）**：
  - GDM直连：`aplay S24_3LE` RC0，FE S24_3LE 2ch；`arecord -f S24_3LE` RC0，
    3s 1k RMS0.109/峰值0.176；S16 `aplay/arecord` RC0（回退正常）。
  - 登录 PipeWire：`pw-play` 与 `pw-record --format s24` 双向同时：
    FE/ASOC 均 S24_3LE（speaker 2ch/capture1ch）→ BE 均 S24_LE；24bit WAV
    432044B/3-byte，1k主峰；没有重启。
  - 5×150ms 24bit短音，用户确认 **“一切正常”**（含 GNOME 声道测试）。
  - 回归文档 [docs/v147-regression-baseline.md](v147-regression-baseline.md)。
- **审计基线（同日）**：kernel HEAD `bd3d3ba74` 也同时是审计tag
  `v146-audit-20261225`；修复了 stale config/DTS快照、config注释/重复 symbol、
  Windows autocrlf 破坏 patch、hash/apply说法、status隐私IP端口；完整见
  [docs/kernel-audit-2026-12-25.md](kernel-audit-2026-12-25.md)。full/display
  用 `git am --keep-cr` 实测：42/40 commits→diff0；v116→HEAD 10 commits→diff0。

## 上一基线（2026-12-25 06:25）：v146 全链路 24-bit 播放与录音通过

- **当前 boot / 内核**：v146，`/dev/sde11` SHA-256
  `816fb78cc2f99a9cf83071980704eebd60b7cf5015cfd6be916f22916a684219`（29,286,400 B）；
  Image
  `0cbb7593fa9bc28007809c15a4e734c9e6f2173be743b7f7c97668da6bb1c2c1`，DTB
  `014c0d179c0aadde7e585651e21abf8d37cee0f185814fbb4e37597c6a401f91`。
  **审计后当前 WSL HEAD `bd3d3ba74`**（tag **`v146-audit-20261225`**，42 commits），
  v146 功能验证点 `8c63ea721`（tag `v146-audio-24bit-baseline`，41 commits）。
  审计后仅 `lemonades-bringup.config` 注释更新与去掉重复 `QCOM_RPROC_COMMON`，
  重建 Image/DTB 与 v146 字节相同，无需重刷。回滚 `/root/boot-v142.img`
  （16-bit 扬声器+麦克风已验证基线）、`/root/boot-v135.img`、`/root/boot-v120.img`。
- **根因/修复**：Q6ASM 一直发 `MULTI_CHANNEL_PCM_V2`，V2 没有 `sample_word_size`，
  DSP 按32-bit字长/MSB对齐解释24bit，而 ALSA S24_LE 是 LSB对齐 → 约 −48dB。
  回移 Mark Brown for-7.5 已合入的 upstream `f29b683543cc`（V4/V5 + sample_word_size）
  与 `e03e85ff7500`（MI2S BE S24/S32 + routing S32）；因本机 API0，实测走 **V4**，
  bps24/word24、MEDIA_FMT/enc_cfg ret=0。本机额外：WCD/VA Capture 为 S24_3LE FE 时
  CDC DMA BE 清 mask 强制 S24_LE；v145 从 FE playback 去掉 S32_LE 广告，让 PipeWire
  不再优先 S32，而选 S24_3LE。
- **实测（正常登录 PipeWire/UCM，v146 无诊断打印）**：
  - 同时 `pw-play` 24bit 1kHz + `pw-record --format s24`：
    `MultiMedia1 Playback S24_3LE 2ch` → `Speaker Playback BE S24_LE 2ch`；
    `MultiMedia2 Capture S24_3LE 1ch` → `WCD Capture BE S24_LE 1ch`；
    `/proc` 两方向 FE 都 `S24_3LE`，Q6ASM V4 bps24/word24 ret0，无重启。
  - `pw-record --format s24` 文件 `mic24-v146-pw24.wav` = 432,044 B / sw=3 /
    144000 samples @48k，1kHz 回环主峰清楚；直连 ALSA S24_3LE 播放/录音亦通过。
    S16 回退在 v144 GDM 直连 `aplay/arecord` 返回0（`mic16-v144-fallback.wav`）；
    v146 登录后直连 S16 因 PipeWire占用“设备忙”，不是回退损坏。
  - 用户确认：24-bit 1kHz“声音正常”；5×150ms 24-bit 起停“听到了，声音正常”；
    **GNOME 声道测试正常**。v145自动音量梯度：30/60/85/100% 1k幅度约
    0.0048→0.034→0.083→0.127，无异常静音/削波；10%在该声学回环法下低于底噪
    （v135 16-bit 10%通过，控制路径未改）。
- **一次重启事件**：v143 首次 S24_3LE 播放听到声后设备自动重启一次；同一脚本随后
  还有 `cat /sys/kernel/debug/regmap/*/registers`（卡到20s timeout）。无panic/
  pstore。v144–v146 不再读该通配 debugfs，多次 S24_3LE 播放/录音/双向流均未重启；
  因果未证实，记录为高风险操作避免。详见 [docs/audio-24bit-v146.md](audio-24bit-v146.md)。
- **剩余**：麦克风开头 ~6–8ms 启动瞬态仍存在；仅测48k；正常PW路径不再广告S32
  （v144直连S32曾可用，为严格24主动去掉）；听筒/耳机/蓝牙/通话/长时热同前未新增。
- **补丁（审计后）**：`patches/v146-audio-24bit.patch`（v142→v146，5 commits，
  SHA `1fc6e161f45a3f57e5d7b61fad22a9533d2679f4fc8fc7a91f052b79d7146e9e`）；
  full **42 commits** SHA
  `a2c105a6404dc6a1751f0ff13a4d4922e57c0060bc414479b87591a52dbfe8b6`；
  display-series **40 commits** SHA
  `05b4ba299a05e8ba322c8158e9efda85e47f5b79b73b0ff80b380c9b50d17c13`；
  audit increment `patches/v147-audit-config.patch`（1 commit）SHA
  `bfc79e8cdade446b45343f1918663b1145b956cea3caf89ba2a86ea37629657b`。
  full（42 commits）与 display（40 commits）用 **`git am --keep-cr`** 从
  v7.3.10 / 4f76d7114 复现到 HEAD，增量从 v116 起 `git am --keep-cr` 10 提交
  复现到 HEAD，最终树 diff=0；详见
  [docs/kernel-audit-2026-12-25.md](kernel-audit-2026-12-25.md)。旧文档中的
  `1ffbf406…` / `558cb00b…` 是 pre-audit/EOL归一化错误 hash，不再对应当前文件。

## 上一基线（2026-12-25 凌晨）：v142 麦克风恢复——补回官方 DMIC→MIC BIAS audio-routing

- **当前 boot / 内核**：v142，`/dev/sde11` SHA-256
  `8cf3c82bd136fa9824f1e5fb44cac163e79bef886295751ce8579d30141cff8a`（29,282,304 B）；
  Image
  `a825ab5cfa543514d8d48c6f93f07ce183ce58b8117eedde257edd9783de3507`，DTB
  `014c0d179c0aadde7e585651e21abf8d37cee0f185814fbb4e37597c6a401f91`。
  WSL HEAD **`2656d271c`**，tag **`v142-audio-mic-baseline`**，36 commits from
  v7.3.10；在 v135 上只多 1 个提交（2 files +23/-2）。回滚 `/root/boot-v135.img`
  （扬声器基线）或 `/root/boot-v120.img`。
- **修复**：`&sound.audio-routing` 原来只有 `"TX SWR_DMIC0","DMIC1_OUTPUT"` 一条；
  v135 录音时 DAPM `MIC BIAS1` 实际为 **Off**（4 个 MIC BIAS 都 Off），即使 Q6AFE
  config 早已正确（v140 诊断：`port=b037 sr=48000 bw=16 fmt=0 nch=1 mask=4`,
  `port_start rc=0`）、TX DAPM/clock 全 On、PCM RUNNING。按官方 605
  `kona-audio-overlay.dtsi` 补回 `"TX DMIC0..5 → MIC BIAS1/4/3/4"`，并补
  upstream RB5 的 `"VA DMIC0/1 → vdd-micb"`；同时给 `dmic01_active/sleep`
  data-pins 补官方有的 `input-enable`，`VA Capture` BE 修正为 1ch（和
  `WCD Capture` 一致）。详见 [docs/audio-mic-v142.md](audio-mic-v142.md)。
- **验证（正常 UCM/PipeWire 登录路径）**：捕获时 `MIC BIAS1: On`；
  sink 0.35 播 1kHz 时 `pw-record --target=51` 录到稳态 1kHz，RMS≈1000、峰值≈±1500
  （无全0/DC、无削波）；12s 真实人声 RMS 200–650、峰值 1k–3.9k，裁剪后回放用户确认
  **“清楚”**。直接 ALSA v141 的 1k 回环 RMS 14–17k、峰值近满幅（音量1.0，临界削波）。
- **仍剩余**：每次录音开头约 6–8ms 短促满幅瞬态（首个 ~1.8ms 为零，随后约 4ms max=32767，之后立即回到底噪；不是 0.3s）——目前未修，
  不能声称录音 pop 已解决；蓝牙/通话/长时热负载未测。用户确认 9R 的听筒就是上方
  TFA9874 扬声器（左声道 440Hz 已验证发声；无单独 Earpiece UCM）；用户没有可接的
  USB-C 耳机/转接头，耳机/外接音频无硬件可测（不是失败）。扬声器路径未改，v135 的
  GNOME 声道/音量/短音起停结论继续有效。
- **补丁**：`patches/v142-audio-mic.patch`（v135→v142，1 commit，SHA
  `5f78c33c9869bb1edbf8ef63583333419aa42102b6fafeb081108339517ebc53`）；
  full patch 36 commits SHA
  `c1647488d45ea092dcc29752f8cce5ed86ee6fb6838f9c646489df231761b381`；
  display-series 34 commits SHA
  `cab0843d1ffb7166c044ca251587831b07ba0b861cf92d651619b3bd7d04ff89`；
  在 v7.3.10 / 4f76d7114 / v135-audio-baseline 上 `git apply --check` 通过。

## 上一基线（2026-12-25 01:30）：v135 音频——TFA9874 扬声器与 GNOME 声道测试通过；麦克风仍未解决

- **当前 boot / 内核**：v135（`/dev/sde11`，SHA-256
  `02094ccfded2fc0cda92831873f730c19f9deb8694f70a0f49276eaf31f34e53`，
  29,282,304 B）；Image
  `c6eb4eeef099a6f3fde1c7b24b15ca234511a5ba142e2281c1c02523eda1528e`，DTB
  `b792a134c64bacac307f7831b87f62c231277a30887ecbe2eea282909b346544`（DTS 与 v120 相同）。
  WSL `/home/river/op9r/linux` HEAD **`d859fe6bc`**，tag **`v135-audio-baseline`**，
  35 commits from v7.3.10。只有一个新内核提交，未改 PD/显示/充电代码；回滚
  `/root/boot-v120.img`。
- **通过项（用户实测）**：PipeWire/GNOME 扬声器播放正常，**GNOME 声音设置声道测试也正常**。
  横屏左 = 竖屏上 = Top（0x34），横屏右 = 竖屏下 = Bottom（0x35）；左右响度接近、
  无破音。10/30/60/85/100% 音量档位逐级正常；5 次短 1kHz 脉冲起停“正常”，无爆音。
  直接 ALSA `aplay -D hw:0,0` 也验证过。
- **当前根因链**（详解与失败表见 [docs/audio-speaker-v135.md](audio-speaker-v135.md)）：
  1. 旧自写 `tfa987x.c` 的 TFA9874 C0 寄存器/TDM 配置与原厂容器不符。换成 mainline
     `tfa9865.c`（backport 上游 patch 14/15 TFA9873/9874）、
     `CONFIG_SND_SOC_TFA9865=y`，使用 **本机 605 ODM 的 `firmware/tfa98xx.cnt`**
     （SHA-256 `890afb2b2f269504de9c3b4903f14b25ea24163fd179204546c4bc18f80edc31`）。
     内置驱动在 switch_root 之前 probe，故该文件必须同时在 rootfs 与 initramfs
     （initramfs v44，`da51f02b…e19f`）；只放 rootfs 会 `-ENOENT` 导致无声卡。
  2. Speaker BE 必须 **S24_LE** 且要**先清 format mask**（`snd_mask_set_format()` 只 OR
     而不清，曾使 S24/S32 设置无效）；Tertiary MI2S BCLK 必须 **3.072MHz**
     （48k×2×32，原厂 `get_mi2s_bits_per_sample(S24_LE)=32`）；1.536MHz 时 TFA 约 0.4s
     后掉 AMPE，2.304MHz 被 Q6AFE 拒绝（-22）。数据线保持 **SD1**（SD0 时钟正常但无声）。
  3. **Q6ASM 前端播放被 PipeWire 选为 S24_LE 时（TFA 状态完全健康）仍无声**；
     把 `q6asm-dai.c` 的播放/捕获前端格式能力限制为 **S16_LE** 后，PipeWire 自动走
     `FE S16_LE → BE S24_LE`，GNOME 声道测试/播放最终出声。BE S32_LE 会让 Q6ASM
     `stream reg failed -22`；UCM `PlaybackFormat` 和 WirePlumber `audio.format=S16_LE`
     对此 PipeWire 链路无效（已撤）。
  4. v135 播放中 TFA 只读采样：`0x00=0x0018`（AMPE=1）、`0x10=0x0097`
     （TDMERR=0；NOCLK 为上电期 sticky）、`0x11=0xe2c2`（PLLS/CLKS 锁定）、
     `0x14=0x00c8`（MANSTATE=9）。调试用 `dev_info` 已从最终源码移除。
- **补丁**：`patches/op9r-7.3.10-bringup-full.patch`（35 commits，SHA
  `4ce985c1f8f8516cbbb85a293575e5056ec494c42b2408e8d2f645f21231e324`）、
  display-series（33 commits，SHA
  `e4d2bb58f9136facf80a2cfd3f4e68685d7a59d11f2045242cde547d4ae84318`）、
  `patches/v135-audio-speaker.patch`（1 commit，SHA
  `f77dd70f1155b1afe6656c150c4d462b004227f296f90dfb51719b77369cfff4`）。
  在干净 v7.3.10 / 4f76d7114 / v120-baseline 上均 `git apply --check` 通过。
  `rootfs/overlay/usr/lib/firmware/tfa98xx.cnt` 纳入仓库；`scripts/wsl/build-initramfs.sh`
  默认 `EXTRA_FIRMWARE` 指向 `rootfs/overlay/usr/lib/firmware`，可复现 initramfs。
- **仍未解决 / 不能宣称完成**：**麦克风捕获失败**。UCM 控件实际选中值、DAPM、VA
  DMIC clock（`0x84=0x5`）、pinmux（gpio6/7=dmic1_clk/data）都已验证正常，
  但 `arecord -D hw:0,1 -f S16_LE -c1` / PipeWire 录音只有约 0.8–1s 启动瞬态后全 0；
  TX DMIC MUX0..7 扫描输出相同，VA capture 路径全 0；把 TX3 `active_channels_mask`
  改 BIT(0) 会让 arecord I/O error，已恢复 BIT(2)。听筒/耳机/耳机麦 UCM 未实现/未测；
  蓝牙音频、通话、长时间热/负载未测。后续从 Q6ASM/Q6AFE TX DMA 是否实际搬运数据查。

## 上一基线（2026-12-24 深夜）：v120 —— 驱动层 DP-aware 动态 PD；显示器 5V/3A、纯 PD 充电器 9V/3A

- **v120 是当前新基线**。WSL 源码 HEAD **`809e14fd2`**（tag `v120-baseline`），
  分支 `op9r-7.3.10`、工作树 clean，34 commits from v7.3.10。前两步为
  `3241bdb1a`（v119 DTS 动态 capability objects）和 `809e14fd2`（v120 TCPM
  DP-aware policy）。完整补丁
  `patches/op9r-7.3.10-bringup-full.patch`（34 commits）已重导并在干净 v7.3.10
  `git apply --check`；增量 `patches/v120-dp-altmode-dynamic-pd.patch`
  （v116→v120，2 commits）也通过。补丁详情/证据见
  [docs/pd-dynamic-pdo.md](pd-dynamic-pdo.md)。
- **v120 boot**：`artifacts/bringup-v120/boot-v120.img`，
  SHA-256 `db7feb7551c2ab2aec68b9b795f60511bc417dced11665a271a1ab79b09cd2aa`
  （29,274,112 B），已写 `/dev/sde11` 并回读验证；Image
  `814a0ee25b012db7582411976755bed1174924b26dbddced6d3c870af7d0f76a`，DTB
  `b792a134c64bacac307f7831b87f62c231277a30887ecbe2eea282909b346544`。
- **解决什么**：v116 在显示器上公告 5V+9V 后，TCPM 选 9V/3A；4K60 外屏+内屏负载下
  27W 预算被吃满，BQ 在 +0.14~0.16A / -0.15~-0.22A 间来回跳（图标绿→白），
  `CHG_EN=1/REG14=0`，不是 PD/OVP 失败。v118 验证固定 **5V/3A=15W** 在 4K60 下
  BQ 持续正向 (+0.40→0.60A)、MP2650 Charging、无 Page flip。
- **v120 策略（内核 TCPM，不再用用户态服务）**：DTS 两个 mainline TCPM
  capability objects：`caps-0`=只 5V/3A（默认），`caps-1`=5V/3A+9V/3A；
  connector 加 opt-in `op9r,dp-altmode-low-pd`、`try-power-role="sink"`。
  VDM discovery 完成后 TCPM 自己的 work 检查 DisplayPort SVID `0xff01`：
  有 DP 就选 `pd0`，无 DP 的纯 PD 源选 `pd1` 重新协商 9V；`tcpm_reset_port()`
  复位到 `pd0`。不写新电压/电流，仍无 12V、PPS、Warp。原 v119 的用户态
  `op9r-pd-policy.service` 和脚本已从设备删除，仓库正式脚本也已移除
  （ignored `artifacts/v119-userspace-policy/` 仅留回滚/调研）。
- **v120 三场景 + 冷开机实测**（完整证据 [docs/pd-dynamic-pdo.md](pd-dynamic-pdo.md)）：
  1. 标准 PD 充电器：自动 `pd0 [pd1]`→9V/3A，TCPM log
     `DP-safe sink PDO selected: 5V/3A + 9V/3A`→`Requesting PDO 1: 9000 mV`；
     BQ 持续 Charging +0.40→0.46A（86%，约 38.8°C）。高 SOC 时 MP 状态偶发
     Not charging 但 BQ 未转负、REG14=0。
  2. 4K 显示器：拔掉充电器 reset 到 `[pd0]`；重插后 5V/3A、DP 3840x2160@60、
     HBR2 540MHz 4 lanes 533.28MHz、Page flip=0、BQ 连续 Charging +0.50→0.57A
     （86%），MP2650 全程 Charging。
  3. PC 非 PD 5V/3A：保持 `[pd0]`，`usb_type` 活动为 `[C]`（非 PD），5V/3A；
     REG00/0F=0x28、REG02=0x16、REG08=0x16、REG13=0x1b、REG14=0、hw=1；
     BQ 连续 Charging +0.32→0.38A（87%，39.1°C）。
  4. 冷开机（显示器连接）：关机前 `[pd0]` 5V/3A、BQ Charging；用户按电源键
     冷启动后**第一笔 Request 即 PDO0 5000mV/3000mA**，SVID 0xff01 → 保持 pd0；
     GDM 登录前/手动登录 river 后的用户 gnome-shell 均 4K60、Page flip=0；
     登录后 BQ 连续 Charging +0.53→0.57A（88%）。
- **注意**：`try-power-role` 从 source 改为 sink 以避免 v117 的 Try.SRC 抢 source；
  DP 的 host 角色通过 DR_SWAP 仍正常，但 **依赖 Try.SRC 的 USB-C OTG/NIC 未复测**，
  不能声称所有 USB 角色已回归。音频/WiFi/BT 本轮未复测。
- **回滚**：v120 已回读验证；设备保留 `/root/boot-v120.img`、`/root/boot-v119.img`、
  `/root/boot-v118.img`、`/root/boot-v116.img`、`/root/boot-v111.img`、
  `/root/boot-v110-fallback.img`。v119 是已撤用户服务的中间动态版；v118 固定
  5V/3A+try sink 稳定；v116 27W 显示器会充放摆动。

## v116（2026-12-24 22:30 实机快照；已被 v120 取代）：DP 4K60 + PD 15W/27W + 原厂非 PD；GNOME 冷启动已修

- **v116 快照（历史）**（`7.3.10-lemonades-bringup`），当时 `/dev/sde11` 为
  `artifacts/bringup-v116/boot-v116.img`，SHA-256
  `eed28a0fde7b7737007fdec7540799a42e0f6f69977cc3499fff4bea2e36a852`
  （29,274,112 B）；Image
  `28a6202fe0b97f97d26d4f43904fac3f4844047024cb2387cdddf7be9f6640d9`，
  DTB `a2067c8b58aa2d51b46a7db7d3f6005fce263985ee81e186132a2eb1a6f4b962`
  （与 v111 相同）。v116 在 v111 上只补了官方非 PD normal-temp 策略；
  PD/DP 行为与 v111 相同。
- **WSL 源码已整理提交**：`/home/river/op9r/linux` 工作树 clean，HEAD
  `496778648`（tag `v116-baseline`）；`a41c73733` 把早已在 v110/v116 镜像中的
  v57 音频 bring-up（LPASS/QDSP6、SoundWire WCD938x、TFA987x）正式入库，
  `496778648` 为最终 DTS/MP2650。`patches/op9r-7.3.10-bringup-full.patch`
  已重新导出为 32 提交（`git apply --check` 在干净 v7.3.10 通过）。
  同一台 ViewSonic VG2781-4K 上同时：**DP 4K60**（HBR2 540000、4 lanes、
  533280kHz、bpp30、Mutter `3840x2160@60.000 is-current=true`）、**PD 9V/3A
  = 27W**、host+sink、`CHG_EN=1`、BQ `Charging` +680mA/74%/39.0°C；
  登录后 GNOME `Page flip failed` 计数 0。**5V/3A=15W 固定 PDO 保留**。
- **v116 非 PD 原厂对齐**：无 PD 且 TCPM online、BQ 16–45°C 时，
  `qcom,input_current_charger_ma=2000`、`qcom,qc_input_current_charger_ma=2000`、
  `qcom,temp_normal_fastchg_current_ma=1100` → **输入 2A / 电池快充 1.1A**，
  并用 TCPM 实际 `CURRENT_MAX` 做上限。标准 Type-C 的 3A Rp / PD 5V3A 是
  三种 PD 档里的 `5V/3A=15W`；非 PD 原厂 normal 只写 2A/1.1A。当时该非 PD 物理头
  尚未实插；后由 v120 的 PC 非 PD 5V/3A 场景补测通过（见顶部最新段）。
- v111 两处内核改动：① MP2650 的充电允许条件由 **USB role switch=DEVICE**
  改为 **TCPM `POWER_SUPPLY_PROP_ONLINE`**（只有真的作为 sink 取电才为真）。
  DP Alt Mode 是 host+sink（v110 时该错误门控令 `hw_charge_enabled=0`，所以
  4K60 时反而不充电）；OTG/NIC 的 host+source 时 TCPM offline，仍禁 CHG_EN。
  未新增电压/电流数值，仍只写审计过的 REG00/REG0F/REG02。② `sink-pdos` 恢复
  `5V/3A` + `9V/3A`；**不公告 12V/2.25A**。v116 最终补丁
  `patches/v116-dp4k60-pd15-27w-nonpd-stock.patch`，详见
  [docs/pd27w-dp4k60.md](pd27w-dp4k60.md)。
- **12V 试验失败（v112；v113-115 进一步定位）**：在 v111 上仅加
  `PDO_FIXED(12000,2250)` 得到 v112（boot SHA `5d128ca9…d62cc297`）。显示器
  源本已给 9V/3A，TCPM 却因同容量而选 PDO2：`Requesting PDO 2: 12000 mV,
  2250 mA` → Accept 后 **49ms `VBUS off`** → `SNK_TRANSITION_SINK →
  SNK_UNATTACHED` → source hard reset，10 次请求 **0 次 SNK_READY**，
  DP disconnected、电池放电。根因方向：原厂 605 的
  `qcom,default-sink-caps` 虽含 12V，但官方 msm8250 charger policy 的
  `oplus_chg_set_pd_config()` 只调用 `oplus_pdo_select(5000,2000)` 和
  `(9000,2000)`；整棵 `charger_ic` 没有 12V/15V/20V 请求路径；同 MP2650 的
  8T 社区 PR 也写板输入上限 9.9V。继续公告 12V 只会让 27W+4K60 全部失效。
  v113 加 TCPM power-supply notifier（Accept 后约 4ms 把 ICL 3A→500mA）、
  v114 在 pSnkStdby 窗口实测 `CHG_EN=0`（MP2650 REG08 读回），12V 仍失败。
  **v115 诊断** 读 PM8150B `TYPEC_MISC_STATUS`：12V Accept 后
  `hw_misc=0xb9`（`VBUS_DETECT=1, VBUS_ERROR=1`）→ `0xc1`
  （`VBUS_DETECT=0`），TCPM 才看到 `VBUS off→SNK_UNATTACHED`。
  MP2650 VBUS ADC 全程只读到 5V 后归零。**这是 PM8150B Type-C 硬件
  VBUS_ERROR/过压类状态位，不是 Linux 选档策略，也不是主line 驱动主动拦的**；
  `qcom,pmic-typec` 只读位、当前驱动不处理 VBUS_ERROR，TCPM 按标准 VBUS off
  反应。未拿到 PM8150B 该位阈值/本机原理图，故还不能细分 PMIC 自身 OVP 还是
  源先掉电后报错；但硬件 VBUS_ERROR 是首个异常。**同一台显示器在 Y700 上
  实测 12V/2.25A 正常**，故不是显示器不支持 12V，异常在 9R 侧（仍可能是 9R
  输入瞬态触发源保护）。最终 15W 走 5V/3A、27W 走
  9V/3A，12V **不公告**；设备 v116 已回读 boot hash 正确。
- **GNOME 冷启动双屏空白已修**：与 PD 改动无关，回滚 v110 同样复现。外接屏
  开机前就接上时，Mutter 51 分到与 fbdev 相反的 primary plane，第一笔 atomic
  commit 试图直接换 CRTC → DRM core `switching CRTC directly` → `Page flip
  failed: drmModeAtomicCommit: 无效的参数`，Mutter 不重试；旧 fbcon 画面或黑屏、
  dock 消失。修法：**关闭 GDM 自动登录**（`/etc/gdm3/custom.conf` 现为
  `AutomaticLoginEnable=false`；也解决用户 Chrome keyring 每次要密码）＋
  从 Ubuntu 源码给 Mutter 51 加 [upstream MR !5055](https://gitlab.gnome.org/GNOME/mutter/-/merge_requests/5055)
  （保留 kernel plane ownership），本地装 **`libmutter-51-0
  51.0-1ubuntu3+op9r1`**。补丁在
  `patches/mutter-51-mr5055-plane-ownership.patch`，完整过程/回滚见
  [docs/gnome-coldboot-plane-ownership.md](gnome-coldboot-plane-ownership.md)。
  关闭自动登录后 greeter 4K 正常；打补丁后手动登录用户会话 4K、内外屏、dock
  正常，多次冷启动/重启 `Page flip failed` 均为 0。
- 回滚：设备 `/root/boot-v110-fallback.img`（v110，SHA `1125ff04…b3cd4`）与
  `/root/boot-v111.img`（v111）；v116 也在 `/root/boot-v116.img`。Mutter 原库备份
  `/root/mutter-backup/libmutter-51.so.0.0.0.upstream`。v112 只在
  `artifacts/bringup-v112/`；v113/v114/v115 只在 `artifacts/bringup-v113…115/`，
  均未留在 boot 分区。
- 边界：**没有**实现 PPS/Warp；非 PD 5V 原厂 normal 2A/1.1A 已写入 v116，
  待普通头实插确认；非 PD 并不是 3A/15W。标准 PD 5V/3A 15W 正常。
  27W 是固定 PDO 输入上限，实际电池电流随 SOC/负载/温度变化。`dmesg -l
  err,warn` 有旧已知 `typec_displayport -71` 与显示器 hub 的
  `usb1-port1 connect-debounce failed`，无电源/DPU/GPU 崩溃。

### 2026-12-24 晚追加：实际充电负载、DP-only 尝试失败、Phosh 清理

- **9V/3A 合约与电池实际电流是两件事**：重新插紧显示器后，日志重新跑过
  `500mA standby → 3000mA`，`tcpm` 为 9V/3A，DP 4K60 稳定；但 4K/内屏同时
  enabled 时 BQ 在约 `Charging +0.14~0.16A`（约 10s）与
  `Discharging -0.15~-0.22A`（约 30s）间反复，图标绿→白；`hw_charge_enabled=1`、
  `REG14=0` 无 fault、VBUS ADC 8.85–9.10V 无跌落。45 秒采样 REG13 多为
  `0x02`（ACOK=1、CHG_STAT=00、VSYSMIN 调节），间歇 `0x0b`（快充）。
  这符合 **27W 输入预算被内屏 + 外屏 4K60 + SoC/GPU 吃满**，不是 PD 未协商、
  不是 OV、不是软件关 `CHG_EN`；27W 合约不等于全程有 27W 进电池。
- **1080p 结果需重测**：用户曾把外屏设为 1080p60，22:46:57 `dp_debug`
  为 1920x1080@60，但 22:49:37 已回到 3840x2160@62（GNOME 可能“保留更改”
  超时自动回退）。因此跨越该窗口的 BQ 采样不纯，之前“1080p 没改善”的说法
  不成立；需在确认保留后重测。1080p60 采样期间 BQ 也仍正负交错，但需干净数据。
- **自动关内屏实验失败，已回滚**：应用一次 DisplayConfig DP-only
  （method=1 temporary）后，22:49:08 gnome-shell 立即报
  `Can't update stage views actor unnamed ... needs an allocation` 及
  `JS ERROR Argument string may not be null`（brightnessManager.js:209）；
  内屏 disabled 后外屏黑/桌面消失、SSH 也不通，用户强制重启恢复。
  `journalctl -b -1` 无内核 panic/oops/fault；是 GNOME 用户态问题，不是电源/
  PD 或硬件。脚本未安装 systemd/`/usr/local`，只在 `/tmp`，重启已清；
  失败草稿移到 ignored `artifacts/failed-auto-internal-off/`，不要自动重试。
  详情 [docs/gnome-auto-internal-off-failure.md](gnome-auto-internal-off-failure.md)。
- **Phosh 彻底清理（用户要求）**：删除遗留
  `/etc/systemd/system/op9r-screen-toggle.service`（它每 2s 重启，因
  `pwd.getpwnam("phosh")` 不存在而失败）、`/usr/local/sbin/op9r-screen-toggle.py`
  和 `graphical.target.wants` 链接；从 `op9r-firstboot.service` 去掉
  `Before=phosh.service`；从 `op9r-audio-early.service` 去掉
  `Before=phosh.service` 并把描述/脚本注释改成 GNOME/WirePlumber；
  `/usr/local/bin/start-gui` 注释由 Phosh 改成 GDM。重载后
  `systemctl list-unit-files`、`list-units`、进程、包、`/home/phosh`、
  `/etc/systemd`、`/usr/local`、`/home/river/.config` 的 phosh 关键字均为空。

## 历史：Ubuntu 26.10 + GNOME 51（2026-12-24 21:10 实机状态；已被 v111 取代）

- OS 已由 **Ubuntu 26.04.1 LTS** 升级到 **Ubuntu 26.10 (stonking)**；主要组件：
  **GNOME Shell 51.0-2ubuntu3**、GDM 51.0-0ubuntu1.3、ubuntu-session 51.0、
  gnome-control-center 51.0、gnome-settings-daemon 51.0，Wayland session。
  只安装/重装了 `ubuntu-desktop-minimal` 最小栈，没有装完整 ubuntu-desktop。
- **Phosh 已彻底移除**（含 pfs-common、phosh 用户、drop-in、用户状态）；新建
  **river** 用户（uid1001，密码由用户指定，不写入仓库）。GDM 配置
  `/etc/gdm3/custom.conf` 为 Wayland + `AutomaticLogin=river`；
  `default.target=graphical.target`，`getty@tty1` disabled；gdm3 是 display-manager。
- 重启验证：gdm3/graphical active；river 的 `gnome-session --session=ubuntu`、
  **gnome-shell 51 (`--mode=ubuntu`)**、Xwayland 运行；WiFi ttslow5G 与有线均
  connected，SSH 可用（有线曾同时出现两个 IPv4 地址不稳定；WiFi 转发入口已恢复可用；
  IP/端口不写入仓库）。
- 升级中重要修复：`/`、`/etc`、`/usr`、`/usr/lib` 原为 `phosh:phosh 777` 且
  /etc 里另有多项非 root 文件，新 systemd 261 的 safe path 校验导致大量 postinst
  exit 73、37 个包未配置。**定向 chown root:root + 目录755/文件644** 后
  `dpkg --audit` 清零，GNOME 最小栈重装 rc=0。`/etc/flash-kernel/machine` 设为
  `linux,dummy-virt` 以绕过 flash-kernel 不支持 9R 平台。
- **内核仍是自定义 v110**（7.3.10-lemonades-bringup）；Ubuntu 附带 generic 内核
  7.3.0-23/7.0.0-48 未用于启动，可后置清理。v110 boot SHA
  `1125ff04cab01374488df06284a542a7883897ad515230b6e38b57661eeb3cd4` 未变。
- **GNOME 51 外接 4K60 已验证（2026-12-24 21:12 热插拔快照）**：用户目视确认
  4K60 正常；`/sys/class/drm/card0-DP-1` connected/enabled，Type-C host+sink；
  Mutter DisplayConfig 中 DP-1 ViewSonic VG2781-4K 当前
  **`3840x2160@60.000`** (`is-current=true`)；dp_debug `rate=540000 (HBR2),
  num_lanes=4, refresh=60, pixel clock=533280kHz`。即同一 v110 内核下
  **GNOME 51 + Wayland 外接 4K60 正常**；此前黑屏是 Phosh/Phoc 侧问题。
  完整迁移记录见 [docs/upgrade-ubuntu-2610-gnome51.md](upgrade-ubuntu-2610-gnome51.md)。
- 剩余待办：恢复 9R 27W PD（见
  [docs/y700-pd27w-research.md](y700-pd27w-research.md)）。

## 历史基线（2026-12-24 19:52，v110，当时 Ubuntu 26.04.1 + Phosh）

**v109 的 USB-C DisplayPort 4K60 已成功并固化为 v110 干净基线。** `/dev/sde11` 当前为
`artifacts/bringup-v110/boot-v110.img`，SHA-256
`1125ff04cab01374488df06284a542a7883897ad515230b6e38b57661eeb3cd4`（29,274,112 B）；
Image SHA-256 `bbe6b47f74374121355b76799a6f63f180ee1f16c81ad3739b564b950cd6618e`，
DTB `4a96abb80052af50f6d80f89624c4d66a8920e5614d9e1cc6269bd1ecf706368`；
initramfs-v43。

- 根因链：9R 每次接显示器请求 **PDO2 12V/2.25A**，Accept 后约 45ms 即 `VBUS off`
  → `SNK_UNATTACHED` 循环（tcpm log 统计 17 次 PDO2、0 次 SNK_READY）。
  根因不是 DR_SWAP 逻辑：它根本未到 SNK_READY。
- 解决：`sink-pdos` 只广告 **5V/3A**（去掉 9V/12V）；其他保持 v104 DP 配置
  （dual data-role、try-power-source、mdss_dp_out 4-lane、HBR2 max 540000MHz）。
- 启动实测：uptime 12.9s 时 data_role=`[host] device`（当前 host）、power role=`source [sink]`
  （当前 sink）、orientation=reverse；`card0-DP-1` connected/enabled；
  dp_debug `rate=540000, num_lanes=4, refresh=60, pixel clock=533280, bpp=30,
  active 3840x2160`。WiFi 5G 正常。`dmesg -l err,warn` 仅一条启动期
  `typec_displayport ... error -71`（Y700 成功路径同样有，可恢复）。
- 工作区清理：移除 v107 诊断用的 `CONFIG_DYNAMIC_DEBUG*`；connector endpoint 的无消费者
  `data-lanes` 写回 4；保留 v98–v109 的 DP DTS 改动与 v56 之后的音频/WiFi/Phosh 修复。
  完整调查/日志/经验见 [docs/dp-investigation-notes.md](dp-investigation-notes.md)。
- 已知未完成：**显示器信号源显示 4K60 但屏幕黑**（内核 DP connected/enabled 已确认，
  疑为 Phosh/Phoc 外接输出问题，正在调查）；**sink 9V/12V 27W 充电尚未恢复**，下一步
  查 9R 12V VBUS 掉电原因并恢复。v109 仍保留在 artifacts；v104/v97/v68/v55 可回滚。

## 历史阶段（2026-12-24 10:14 实机状态，v55）

**状态：v55 已写入 boot 并运行；启动后与 s2idle resume 后的 `dmesg -l err,warn` 均为 0。** 当前 `/dev/sde11` 是 v55 boot，
SHA-256 `56ec374d378ff0cf4ff4b9d94fd08d3ba1de184100ddd7175526898d95a39905`（21,291,008 B）。v55 Image
`37c28fc4…3b0351`，内核 `7.3.10-lemonades-bringup #38`（Thu Dec 24 10:08:36 CST 2026），DTB 仍 `64c8c435…c5202d`。
WSL 独立树 HEAD **`597f944c2`**（…→ `c1606a869`（v53）→ `2af252a6f`（v54 DWC3 L2）→ `597f944c2`（v55 DPU 日志））。
v49 回滚镜像仍在 `artifacts/bringup-v49/boot-v49-mac.img` 与设备 `/root/boot-v49-fallback.img`；v50–v54 boot 保留在
`artifacts/bringup-v5*/`。dtbo 全零、vbmeta 禁用验证，Bootloader 未重锁。

**最终验证（v55）**：从亮屏执行 Phosh “休眠” launcher（`systemctl suspend`）→ RTC 20s 唤醒：
`PM: suspend entry (s2idle)` 10:10:15 → `PM: suspend exit` 10:10:34，`suspend_stats success=1 fail=0`；resume 有
`reusing retained panel power rails across unprepare` + `panel on`。**`dmesg -l err,warn` = 0、SMMU fault=0、无
HS-PHY not in L2 warning、无 DPU no-encoder ERROR**。v54 用上游已评审修法（2026-09-28 Fabricio Akio；
Thinh Nguyen ack）把 DWC3 L2 检查限定在 wakeup-capable host，解决 peripheral 模式每次 suspend 的假报错；
v55 把 DPU 在 inactive CRTC 上查询 vblank/scanout 的 no-encoder 日志从 DRM_ERROR 降为 DRM_DEBUG_KMS（无功能变化）。

**用户态最终状态**：Phosh 原生 ScreenSaver，`idle-delay=180`、`lock-enabled=false`、`idle-dim=false`、
`sleep-inactive-*=nothing`、`power-button-action=nothing`；短按电源键由 Phosh 经 Phoc 处理。触摸 helper
`op9r-screen-toggle.service` 在 `GetActive=true` 时按顺序调用 `org.gnome.SessionManager.Presence.SetStatus(0)`
和 `org.gnome.ScreenSaver.SetActive(false)`；不写 bl_power/DRM/regulator。**v55 e2e：idle 临时 15s，10:11:44
uinput touch → helper 日志 `touch wake: Presence.SetStatus(0) + ScreenSaver.SetActive(false)` → bl=0/
active=false/presence=active；10:11:58（约14s）再次 Turning off**，说明唤醒触摸也重新获得了完整 idle 周期；
随后已把 `idle-delay` 设回 180。屏幕上 “图标不见了” 是 Phosh 解锁后 app grid 收起、停在空白 wallpaper home：
v54 实测从底边向上滑（uinput y=2395→750）打开 app grid，grim 截图确认电话/消息/地图/计算器/控制台/设置/
时钟/天气/文件/相机等全部图标都在；不是 suspend 导致丢失。桌面项 `op9r-suspend.desktop` 为 `Name=休眠`、
`Name[en]=Sleep`、`Exec=systemctl suspend`。

未做（非已知失败）：整夜功耗、多轮反复 suspend/充电中 suspend、hibernate；详见 `docs/power-suspend-y700-align.md`。

### 2026-12-24 01:30 追加：NetworkManager、WiFi 自动连接和关机卡顿（v35，无新内核）

- **K40S/Y700 归因更正**：用户说明它们“拔有线冷启动不进 GUI”是因为有线由 **systemd-networkd** 连、未正确交给 NetworkManager 管，不是 ttyGS0。我们 9R 的实测：`nmcli device` 显示 `enx...` = ethernet/connected/`Wired connection 1`，`networkctl list` 全 `unmanaged`；澄清后把遗留 usb0 配置清掉：删除 `/etc/NetworkManager/conf.d/20-op9r-unmanaged-usb0.conf`、`/etc/systemd/network/10-op9r-usb0.network`，`systemctl disable --now systemd-networkd.service systemd-networkd.socket systemd-networkd-varlink.socket systemd-networkd-resolve-hook.socket`。现在 `systemd-networkd` inactive+disabled，NetworkManager 统一管有线/WiFi/usb0；USB 网卡插回会由 NM 的 `Wired connection 1` 自动管理。repo overlay/脚本已同步移除这些文件/引用。
- **无有线冷启动 WiFi 不自动连的根因**：`wlp1s0` 的固件 MAC 每次 boot 会变（观察到不同 MAC），但 NM WiFi profile 有 `802-11-wireless.mac-address`（netplan `match.macaddress`）并被 PIN 到旧 MAC。NM 日志明确：`Connection '...' is not available on device wlp1s0 because profile is not compatible with device (device MAC address does not match the profile)`，所以 GUI/autoconnect 都被拒。K40S 用 DTS `wifi@0 local-mac-address`，但主线 ath11k 在 `ab->pdevs_macaddr_valid` 为 true 时用 QMI `pdev->mac_addr`（`ath11k_mac_register()`），只有 fallback 才读 DT 地址；本机 QMI pdev MAC 有效且变化，所以 DT 方案不可靠。改在 **NetworkManager**：`nmcli connection modify <wifi-profile> 802-11-wireless.mac-address "" 802-11-wireless.cloned-mac-address <fixed-address>`。执行后 netplan 生成无 `match.macaddress`，WiFi 段 `macaddress:` 固定；`nmcli connection up` 后 wlp1s0 固定 MAC、保留原 DHCP lease。
- **冷启动验证**：先临时在 NM 把 `enx...` 标 unmanaged（等效无有线）并设 150s rollback 服务，重启：39.1s 后经 WiFi SSH 入口可连上新 boot；NM 日志自动 4-way handshake→DHCP→`Activation: successful`；去除测试规则后，**物理拔掉 USB Ethernet NIC** 再通过 WiFi SSH reboot：**39.5s** 回新 boot；`graphical.target active`、`phosh.service active`、`gdm3/display-manager inactive`、`wlp1s0:wifi:connected`、固定 MAC、默认路由走 WiFi，**无需手动 nmcli up**。此物理无有线 cold boot 已实测成功。networkd 均 inactive。
- **关机卡顿根因（已复现）**：通过 `systemctl --no-block stop phosh.service` 复现 `deactivating (stop-sigterm)`；MainPID `phoc` 实际在 **`session-N.scope`** 的 cgroup（PAMName=login），phosh.service cgroup TasksCurrent=0，stop-sigterm 不能直接杀 phoc。实际 shutdown 日志中 phoc 退出（phosh `Error reading events from display: Broken pipe`）后，session scope 仍不空；比照 cgroup 成员，残留在 scope 的是 **`gnome-session-init-worker phosh`**（当前 PID 8645；多次 boot 不同 PID），session scope 默认 `TimeoutStopSec=90s`，所以表现卡关机。旧 boot 日志：`Stopping session-1.scope`/`Session 1 logged out. Waiting for processes to exit.` 后长时间无 `reboot.target`。
- **修复**：写 `/etc/systemd/system.conf.d/90-op9r-shutdown-timeout.conf` →
  `[Manager] DefaultTimeoutStopSec=15s`（overlay 已含），正常服务照常停，残留 session scope 15s 后 SIGKILL。实测后续物理无有线 cold boot via SSH 39.5s 返回，上一 boot journal 明确：`session-1.scope: Stopping timed out. Killing.` → `Killing process 1205 (gnome-session-i) with signal SIGKILL` → `Reached target reboot.target - System Reboot.`。无需手动强关；kernel/Phosh 包无需改动。
- 相关证据（ignored）：`artifacts/prev-boot-shutdown.log`（失败 boot）、当前 boot journal、`artifacts/bt-dyndbg.log`。真实 MAC/SSID/IP/端口不写入仓库。


### 2026-12-24 01:40 追加：充电器/PD 对比诊断（v35，无新内核）

- **“通用充电器”未进入协商**：用户把两头 C 口的通用充电器插上后，实测 `/sys/class/typec/port0-partner` 不存在、orientation=unknown，tcpm `voltage_now=0/current_max=0/online=0`，MP2650 `online=0/Not charging`，BQ `current_now≈-34mA` 持续放电。多次重插仍一样。Type‑C 驱动绑定正常（qcom,pmic-typec→TCPM，port_type dual，PD revision 3.0），**所以不是 PD 协商进程卡死，而是该充电器/线没有给手机提供可检测的 CC/VBUS source**。
- **同一手机接 PC 正常**：换接 PC USB‑C 后立刻出现 partner，tcpm `5V/3A`，但 partner `supports_usb_power_delivery=no`（PC 口非 PD）；MP2650 `online=1/Charging`，CHG_EN=1，BQ `current_now≈+198mA`、充电中。说明手机侧 TCPM/充电输入路径是通的。**5V/3A 非 PD 下重新 `systemctl reboot` 也成功**：38.5s 后经 WiFi SSH 回新 boot，`graphical.target active`、`phosh.service active`，WiFi 自动连。上一 boot 日志仍旧是 `session-1.scope: Stopping timed out. Killing.` → SIGKILL `gnome-session-init-worker` → `Reached target reboot.target`。
- **结论**：目前没有任何证据表明“插充电器/PD 协商导致关机卡死”；PC 插着充电仍可正常关机重启（15s 超时修复生效）。卡关机实测根因仍是残留 session scope 的 `gnome-session-init-worker`。之前通用头导致的现象，是因为它未提供 VBUS/CC（或被用户拔掉时改变了状态）；具体是头还是线/插接需替换设备再判断。当时尚未验证标准 PD 固定档；随后 01:45 用 Y700 同款 PD 充电头测得 9V/3A 27W 成功（见下方追加小节）。


### 2026-12-24 01:43 追加：A2C 5V 充电器正常，PD 仍待验

- 换成 USB‑A→USB‑C（A2C）充电器后，Type‑C partner 出现，tcpm `5V/3A`，但 partner `supports_usb_power_delivery=no`（非 PD，仅 5V）。MP2650 `online=1/Charging/hw_charge_enabled=1`；BQ27541 显示 `92% / 8.705V / +224mA / Charging / 34.1°C`，连续 30s 电流 +224→180mA（接近满电 CV 尾段）、容量 92%、温度稳定、无过压/过流/thermal 错误。**基础 5V 充电已验证可用**。
- 旧两头 C 口通用头则从未产生 CC/VBUS（tcpm 0、无 partner、MP2650 online=0、BQ 负电流），不是 PD 协商卡死；PC 口也是 5V/3A 非 PD。当时仍待合规 PD 源；随后 01:45 的 Y700 PD 充电头测得 9V/3A 27W（见下方追加）。
- 关机线索复核（先放一边）：插着 C 口通用头执行 `systemctl poweroff`，userspace 正常到达 `poweroff.target` 并进入 `systemd-shutdown`/journal stopped，但设备约 **25.5s 后以新 boot_id 自动开机**（不是 reboot 命令路径）；具体是固件/PMIC poweroff 后自动上电还是充电硬件行为尚未定位，按用户要求先不处理。A2C 充电器下未再测 poweroff。


### 2026-12-24 01:45 追加：标准 USB‑PD 9V/3A（27W）实测成功（v35，无新内核）

- 换用用户提供的、**Y700 上用过且确定支持 27W 的 USB‑PD 充电头**后：`/sys/class/typec/port0-partner` 存在且 `supports_usb_power_delivery=yes`；`tcpm-source-psy` 显示 **`voltage_now=9,000,000` µV、`current_max=3,000,000` µA、online=1** → **固定 9V/3A = 27W**。`power_role` 当前 sink、orientation normal。
- `usb_type` 显示 `C PD [PD_PPS] PD_SPR_AVS ...` 是 TCPM 因为**源还提供 PPS APDO** 设置的分类（`tcpm.c:tcpm_pd_select_pdo()` 看到 APDO PPS 就设 `pps_data.supported=true` 并在 select 末设 `usb_type=PD_PPS`），**不代表实际请求了 PPS**。我们的 `sink-pdos` 只有 3 个 `PDO_FIXED`（5V3A/9V3A/12V2.25A），没有 PPS APDO；实际走 `tcpm_pd_build_request()` 的 fixed PDO 路径。未实现 PPS。
- MP2650 `online=1/Charging/hw_charge_enabled=1`，BQ27541 `92% / 8.696V / +123mA / 33.9°C / Charging`；持续 20s 以上 tcpm 电压/电流上限 /online 保持 `9V/3A` 不回退，typec/充电错误计数 0。电池已到 92%（8.7V 附近，CV 尾段），所以 BQ 充电电流只有 ~0.12A，不代表输入限制；PD 合约本身为 9V/3A 27W。
- 已实测的 PD 档：**9V/3A 27W**（另有 5V/3A 15W 认证路径）；**12V/2.25A 尚未单独验证**（该头选择 9V；是否支持 12V 未确认）。这是首次真正完成标准 PD 高电压 fixed-PDO 协商；此前 PC / 一加原厂头都是 5V 非 PD，通用 C 口头没给 CC/VBUS。


### 2026-12-24 01:54 追加：双口充电器 A2C 与 C2C 对比

- 用户说明某只充电器有 A2C 和 C2C 两个口。实测：**A2C 口** 5V/3A（partner 无 PD）时 MP2650 `Charging`→`Full`、BQ 电流 +180→+16mA（92% 满电尾段），**正常充电**。
- **同一只双口充电器的 C2C 口**：partner PD=yes，`tcpm=9V/3A`（27W）合约成功，orientation reverse；但 MP2650 虽然 `online=1/CHG_EN=1/charge_behaviour=auto`，状态一直是 **Not charging**；BQ 保持 `Discharging`（约 -100~-153mA、0.44W），等 1 分钟无变化；把 CHG_EN 0→1 toggle 也不启充。UPower line-power 对象 `online=yes`，但 `DisplayDevice/battery state=discharging`，因此 GUI 没有正常插电/充电状态。typec 错误=0。只保留 C2C 一根线（拔掉 A2C 线）后结果相同。
- 之前另一个 Y700 用的 PD 充电头在 C2C 9V/3A 合约下实测 MP2650 `Charging`、BQ +123mA，是真正充电。因此当前双口头的 **C2C 口带载异常或该口 9V 供电有问题**（它完成 PD 协商但未实际向手机供电/充电）；手机 TCPM、MP2650、PD 固定 PDO 在另一个 PD 头上已证明可工作。**9V/3A=27W 固定 PDO 协商成功属于已验证**；此双口 C2C 口的实际供电失败未在手机侧解决（需要换合规 PD 源/确认该口带载；可能是充电器/线问题）。A2C 5V/3A 与之前 Y700 PD 头可正常充电。


### 2026-12-24 01:59 最终确认：可用 Y700 PD 头 9V/3A 实际充电正常

- 用户换回之前能正常工作的 Y700 PD 充电头后（C2C，PD=yes）：`tcpm=9,000,000µV / 3,000,000µA`（**9V/3A=27W 固定 PDO**），`orientation reverse`；`MP2650 online=1/Charging/hw_charge_enabled=1`；BQ27541 **`+184→187mA / Charging / 92% / 34.1°C`**，连续采样稳定正向充电。
- A/B 结论：手机侧 TCPM、9V/3A PD 协商与 MP2650 实际充电都正常（27W 档已实际给电池充电）。**那只双口 Charger 的 C2C 口**虽协商到 9V/3A，但 MP2650 Not charging、BQ 负电流（GUI 只有插电/line-power、电池仍 discharging），当时判断为该 C 口/线 9V 带载异常；随后 02:06 换另一根 C2C 线后已证实旧线是问题、充电器 C 口正常（见下）。同一只双口 Charger 的 A2C 口 5V/3A 正常充电。12V/2.25A 档仍未单独验证。


### 2026-12-24 02:06 更正：换一根 C2C 线后双口 Charger C 口 9V/3A 实际充电成功

- 用户换了一根新的 C2C 线接同一只双口充电器 C 口。刚插入最初读数仍为 MP2650 `Not charging`、BQ 负电流，但约 1.5 分钟后转为：`tcpm=9,000,000/3,000,000/online=1`、`MP2650 online=1/Charging/CHG_EN=1`、BQ **`+88→66→52→61mA` 正向充电 / Charging / 92% / 33.5–33.6°C**，连续 30s 稳定。故先前“C 口带载异常”判断更正为：**旧 C2C 线有故障**；换线后该充电器 C 口可实际 9V/3A 27W 固定 PDO 充电（有约 1–2 分钟启动延迟）。
- 屏幕黑屏：读取 `backlight ae94000.dsi.0` `bl_power=4`（DPMS off）、brightness 40/1023，Phosh 仍 active；直接写 `bl_power=0` 不生效。`org.freedesktop.ScreenSaver.SimulateUserActivity` 在 Phosh 上 NotSupported。成功方式是 phosh 会话总线上调用 **`org.gnome.ScreenSaver.SetActive(false)`**（对象 `/org/gnome/ScreenSaver`）；随后 `bl_power` 从 4→0、屏保 active=false，屏幕恢复。省电息屏后可由该 DBus 调用或电源键/触摸唤醒。


### 2026-12-24 02:06 追加验证：Y700 的 C2C 线在同只双口 Charger 上也正常

- 用户再换 Y700 的 C2C 线接同一只双口充电器 C 口：`partner PD=yes`、`tcpm=9,000,000/3,000,000`、`MP2650 online=1/Charging/CHG_EN=1`、BQ **`+76mA / Charging / 92% / 8.69V / 33.5°C`**；屏幕仍亮（`bl_power=0`, brightness 51）。再次确认旧 C2C 线故障、双口充电器 C 口与手机侧 PD 正常。


### 2026-12-24 02:40 v37：对照 Y700 补 MP2650 PD ICL/FCC policy；启用 PM8150 电源键

- **对照 Y700**：Y700 的 SMB5 policy 在 PD 9V/3A 后写 `USBIN_CURRENT_LIMIT_CFG`（ICL=min(3A, tcpm CURRENT_MAX)）与 `USBIN_ADAPTER_ALLOW_CFG`（9V/12V 入口许可），按 BQ 温度套 JEITA FCC；它自己也遇到过“PD 已 9V/3A 但 AICL/ICL 滞留、电池放电”。我们 9R 用外置 MP2650，v35 驱动只切 REG08 CHG_EN 与 REG09 watchdog，完全未写 ICL/FCC。
- **官方 605 电压/电流（`kona-mtp.dtsi` 19805，9R 该分支）**：`qcom,input_current_charger_ma=2000`、`qcom,pd_input_current_charger_ma=3000`、`qcom,temp_normal_fastchg_current_ma=1100`、`qcom,pd_temp_normal_fastchg_current_ma=3000`；normal 16–45°C（`normal_bat_decidegc=160`, `warm_bat_decidegc=450`）；`qcom,usb-icl-ua=3000000`、`fcc-max-ua=3000000`。对照 kebab MP2650 驱动/官方头：REG00/REG0F 为 [6:0] 输入限流 50mA/step（3000mA=0x3C），REG02 为充电电流 50mA/step（3000mA=0x3C）；官方写 REG00+REG0F 同步。REG04 是 float 电压，**本次不写**。
- **v35 实读 boot 默认**：REG00=0x1E（1.5A）、REG0F=0x1E、REG02=0x06（0.3A）、REG04=0x68（float 约 4362.5mV/cell；未改）。所以此前“9V/3A negotiation OK 但没充进去/时充时不充”是**输入限流+充电电流停在引导默认、没有 PD policy** 的结果；Y700 的对应策略在 SMB5 侧已有。
- **v37 policy**（`mp2650_apply_power_policy_locked()`，5s poll）：仅当 `USB_ROLE_DEVICE` + tcpm `online` + PD USB_TYPE + BQ27541 温度 16.0–44.9°C 时，`REG00/REG0F = min(3A, tcpm CURRENT_MAX)`（向下取 50mA 档，最低 500mA）、`REG02=3A`；其它情况（无 PD/非 sink/温度超范围/无充电器）恢复 probe 时读到的 boot 默认 1.5A/0.3A。读回校验；仅在寄存器实际变化时打一次 `PD policy`/`restore boot` 日志。不写 REG04（float 电压保持 boot 值 8.725V；官方 normal vfloat 4435mV/cell 更高，未采用）。
- **v37 实测**：Y700 PD 头 + 好 C2C 线，tcpm 9V/3A，temp 30.4°C → dmesg `PD policy: input=3000mA charge=3000mA temp=304 (0.1C)`；I2C 只读（`I2C_SLAVE_FORCE`）REG00=0x3C、REG02=0x3C、REG0F=0x3C；MP2650 status 在 Charging/Not charging 间切换，BQ：**capacity 90–91%、status Charging、current +60..127mA**，30.4–31.5°C。电池已高 SOC，电流为 CV 尾段；**没有在低电量观察到 3A 电池电流**，但 27W 合约+3A 寄存器已生效。另：插新线后首次读数也是先 Not charging/BQ 放电，约 1.5 分钟后转 Charging；v37 的 5s policy 轮询在后续会更快介入。
- **PM8150 电源键（同版 v37）**：`&pon_pwrkey { status="okay"; }` 加入 DTS；canonical config 加 `CONFIG_POWER_RESET_QCOM_PON=y` 与 `CONFIG_INPUT_PM8941_PWRKEY=y`。v36 只启用了 `pon_pwrkey`，但 `CONFIG_POWER_RESET_QCOM_PON=m` 未加载，父 `qcom,pm8998-pon` 不存在 → 子 `pm8941_pwrkey` 未生成。v37 把父驱动 built-in 后，启动日志 `input: pm8941_pwrkey as .../pon@800:pwrkey/input/input0`，`/proc/bus/input/devices` 有 `pm8941_pwrkey` event0（KEY_POWER）；未改任何电压/上电时序寄存器。
- **电源键行为设置**：以 phosh 用户 gsettings：`org.gnome.settings-daemon.plugins.power power-button-action='nothing'`、`sleep-inactive-ac-type='nothing'`、`sleep-inactive-battery-type='nothing'`（重启后仍保持）。实测先 `org.gnome.ScreenSaver.SetActive(true)` → `backlight bl_power=4`、brightness 51；**短按物理电源键** → `bl_power=0`、`sleep/suspend/hibernate.target` 全 inactive、`graphical.target/phosh.service active`。电源键只唤醒屏幕，不进 suspend/不弹 interactive 菜单。屏幕也可从 SSH 用 `org.gnome.ScreenSaver.SetActive(false)` 唤醒。
- v37 final boot image: `artifacts/bringup-v37/boot-v37-final.img` size 21045248, SHA-256 `e26d536c3df86b387746a9395dc414b98189c7f573ee6f28dbae10184b0ba404`; kernel `b7a6e07594d1094dac837957b80f608ec73216968b8b083cc3898faba6592bf4`; DTB `2984305ef30c443134fa1d15a11bfe35ef9c1be892d9f62269dfd9b2158230a6`. Kernel commits d86f072ff + acdf040e1 (patches re-exported 6 full / 4 partial).


### 2026-12-24 02:47 v38：带 E-Marker 芯片的 C2C 线兼容性修复（Y700 qcom-pmic-typec 补丁）

- 用户要求解决“Y700 能用的带芯片 C2C 线、9R 用不了”。对比 Y700 `drivers/usb/typec/tcpm/qcom`，它有 **两个 9R 没有的通用协议修复**（作者 Jiekai He）：`a65bd019a usb: typec: qcom-pmic-typec: write TYPEC_MODE_CFG and hold CCOUT on set_cc` 与 `87a48caa3 usb: typec: qcom-pmic-typec: fix Hard Reset frame type, SIG_TX completion, and RX restart`。9R 该目录在 v37 时与上游 v7.3.10 完全一致。两者已 cherry-pick/format-patch 到 9R 树：new commits `3a6b6fe91`、`03481605e`（原提交者/提交说明保留）。
- 修复内容：`set_cc` 真正写 `TYPEC_MODE_CFG`（OPEN→DISABLE、RP→EN_SRC_ONLY、RD→EN_SNK_ONLY），在 PR_SWAP/SRC↔SNK 时 pin CCOUT 到当前 CC 方向，并加 `EXIT_SNK_BASED_ON_CC` 避免 Hard Reset 的 VBUS 掉落被误判成物理断开；PD PHY **Hard Reset 使用 frame type 0（之前误当 Cable Reset）**、**SIG_TX IRQ 调用 `tcpm_pd_transmit_complete(TCPC_TX_SUCCESS)`（之前只打印 `isr: tx_sig`）**、在 `set_pd_rx(on)` 从 off→on 时 disable IRQ→flush→reset PD PHY→RX ACK（之前 RX 关闭后不会真正重启）。这正好解释带芯片/active cable 参与多轮 PD 协商时的挂起/超时。
- **v38 实测（同一根 Y700 能用、9R 之前不能用的带芯片 C2C 线 + PD 充电器）**：partner `supports_usb_power_delivery=yes`；`tcpm` **9V/3A**、`usb_type=[PD_PPS]`、online=1；MP2650 `online=1/Charging/CHG_EN=1`；BQ **91% / +191→288mA / Charging / 33.5–33.6°C**，持续 30s 稳定；I2C 读回 REG00=0x3C、REG02=0x3C、REG0F=0x3C（v37 policy 同时生效）；`dmesg` 的 `isr: tx_sig` 计数 **0**（v37 时反复打印）。**芯片线充电兼容性已解决**。
- 说明：sink 下 `/sys/class/typec/port0-cable` 仍不存在（cable identity discovery 是 source/DFP 的行为；固定 9V/3A PDO 不需要它）。由于 v37 的 ICL/FCC policy 与 v38 的 typec 修复都在，不能单独量化每项贡献；但 Y700 与 9R 的文件差异就是这两个 typec commit + 充电 driver policy，现在两项都补齐。
- v38 final boot image: `artifacts/bringup-v38/boot-v38-typecfix.img`，size 21045248，SHA-256 `cbf771c140af6fba117d559ea41bb1576df8bc44c5f402dd25127d0d1989147b`；Image `38c01173bdb68374518a28dde14d5c4bebbdfa5f1b5e93a4aeaaf14b6d0c9ccf`；DTB `2984305e…`。patches 已重新导出 full 8 / partial 6 commits。


### 2026-12-24 03:20 v39–v41：Adreno GPU、中文/应用、CPU DVFS、dmesg 清理

- **apt 应用（v39）**：已装 `gnome-calls 49.1.1`, `chatty 0.8.9`, `gnome-snapshot 50.0`, `gnome-contacts`, `gnome-calendar`, `gnome-weather`, `gnome-maps`, `gnome-music`, `loupe`, `evince`, `gnome-system-monitor`, `file-roller`, `seahorse`, `gnome-disk-utility 46.1`, `phosh-tour 0.54`；在 Phosh Wayland 环境逐个 6s smoke test，均 rc=124（运行直到 timeout，无依赖缺失/崩溃）。**ModemManager 仍 disabled、无基带/Modem 驱动**，所以 Calls/Chats UI 可开但无法蜂窝通话/短信；摄像头 app 能开，但无 camera sensor/ISP 驱动（不能实际取景）。三类 app 的日志曾出现 Mesa Freedreno "could not get GPU ID"（当时无 GPU 节点），现 GPU 已启用。
- **中文（v39）**：`language-pack-zh-hans` + `language-pack-gnome-zh-hans`（1:26.04+20260818），`locale-gen zh_CN.utf8`；`/etc/default/locale` + `/etc/locale.conf` 写 `LANG=zh_CN.UTF-8`、`LANGUAGE=zh_CN:zh`。重启后 phoc 环境确认 `LANG=zh_CN.UTF-8`/`LANGUAGE`；`grim` 中文锁屏（“星期三, 十二月 23”“向上滑动以解锁”）可见。输入法为已运行 IBus 栈：装 `ibus-libpinyin 1.16.5`、`ibus-wayland`；gsettings input-sources `[('xkb','us'),('ibus','libpinyin')]`、current=1、`preload-engines=['xkb:us::eng','libpinyin']`。因 Phosh 下 `ibus engine libpinyin` 设置成功但退出码 1、重启后 global engine 会回到 none，写了 `/home/phosh/.config/systemd/user/op9r-ibus-pinyin.service`（oneshot，读回 `ibus engine` 等于 libpinyin 才成功；`WantedBy=gnome-session-initialized.target`，After IBus service）。**重启后实测 `ibus engine=libpinyin`**；`systemctl --user is-failed` 为 inactive（oneshot 完成后 dead 正常）。OSK 仍 `phosh-osk-stevia` active。
- **Adreno GPU（v39）**：原 DTS 没启用上游 disabled 的 `&gmu/&gpu`，v38 `msm_dpu: no GPU device was found`。v39 DTS 启用 `&gmu`/`&gpu`，`&gpu_zap_shader firmware-name=qcom/sm8250/a650_zap.mbn`。9R 是 **Adreno 650 rev .2 (chip id 06050002，A650，不是 A690)**，gpucc GDSC 供电；官方 605 的 GPU OPP 7 档与上游匹配，`gpu_mem 0x8e21a000/0x2000` 与官方相同。固件：linux-firmware-qualcomm-graphics 的 `a650_gmu.bin`/`a650_sqe.fw`（plain 解压），zap **必须用 9R 板签名 stock 候选** `op9r-ref-divyam-dotfiles/hosts/lemonades/firmware/a650_zap.mbn`（13,964B，SHA-256 `2b0e2832c95b0fa911a121d79df5c907c231e40de27c1954a1ba74f9ec771637`）；generic linux-firmware a650 zap (`0624d84e…`) 被 PAS 返回 **-EINVAL**，并在 `a6xx_gmu_set_oob` 超时后反复重试（不要用）。三文件放 rootfs+initramfs（FW_LOADER_COMPRESS 未开，必须 plain）。
- **GPU 验证**：dmesg `bound 3d00000.gpu (ops a3xx_ops)`、`loaded qcom/a650_sqe.fw`、`loaded qcom/a650_gmu.bin`、`Loaded GMU firmware v2.1.8`；`/sys/kernel/debug/dri/0/gpu`：`gpu-initialized: 1`、`revision: 650 (06050002)`；`EGL_PLATFORM=surfaceless eglinfo -B` = freedreno **FD650**、OpenGL 4.6 / GLES 3.2 (Mesa 26.2.4)。**只设 `WLR_RENDERER=gles2` 时** Phoc 在 120Hz 首帧 atomic commit 失败后约 7s GPU fault (`status 00800005`/hangcheck recover/`GPU reset (guilty)`)，gpu devfreq曾到 670MHz；大量 `GL_CONTEXT_LOST`。加 **`WLR_DRM_NO_MODIFIERS=1` + `WLR_NO_HARDWARE_CURSORS=1`** 后，Phoc 日志 `Creating GLES2 renderer`，`dmesg gpu fault/hangcheck`=0、`journalctl _COMM=phoc GL_CONTEXT_LOST`=0；devfreq 可 305↔670MHz（trans_stat 有 14 次转换）；`grim` 1080x2400 中文锁屏正常；v41 重启后仍稳定。最终 dropin `/etc/systemd/system/phosh.service.d/10-op9r-gpu.conf`（3 个 Environment；旧 `10-op9r-pixman.conf` 已删）。这是 GPU 加速能工作的必要 workaround；原因/是否只 NO_MODIFIERS 或还需要软件光标未再拆分验证。`glmark2-es2-wayland --validate` 在 Pixman 桌面曾输出 Validation Failure（未单独调查，不能据此否定 EGL/FD650 或 Phoc GLES2 已实际使用 GPU）。
- **CPU DVFS（v40–v41）**：`CONFIG_INTERCONNECT_QCOM_OSM_L3` 在 v38 resolved config 是 `=m` 但没加载，导致 `18591000.cpufreq deferred pending: qcom-cpufreq-hw: Failed to find icc paths`；v40 在 canonical config 设为 `=y` 后，`policy0/4/7` 出现，policy0 scaling_driver=`qcom-cpufreq-hw`，300000–1804800 kHz 可调，dvfs 生效。SM8250-AC 的 Prime LUT 报 3187200 kHz 而上游 SM8250 cpu7_opp_table 只到 3.0912GHz，v40→v41 加 `cpu7_opp22: opp-3187200000`（opp-peak-kBps=<8368000 51609600>，K40S/Y700 同款）后 `Voltage update failed freq=3187200`、`failed to update OPP` 4 行消失；v41 warn 127。
- **dmesg 清理（v40–v41）**：由 135 行降至 **127 行**；已消掉 ITS（cmdline `irqchip.gicv3_nolpi=1`）、cpufreq deferred、BT HCI_IBS_WAKE_ACK（`hci_qca.c` late ACK BT_ERR→BT_DBG，仅此 benign case）、LEMONADES-BOOT progress（init log 用 `<6>` 前缀，tty0 仍 human-readable）与 CPU7 OPP 4 行。**剩余 127 行**主要是：① DSI PLL(0) lock failed + `dsi0_phy_pll_out_dsiclk already disabled/unprepared` 的两条 clk_core WARN（同一个上游 clk-core reparent orphan 问题，约 120 行含两次 dump；display 仍正常，PLL 后来自锁；未抑制/未盲改）；② `ufshcd-qcom: Disabling inline encryption support`（无 ICE node/配置，未处理）；③ `[Firmware Bug]: Kernel image misaligned at boot`（ABL load alignment，需 boot 镜像研究）；④ `clk_ignore_unused`/`pd_ignore_unused` 的 `Not disabling unused clocks/power domains`（故意保留，未做完整 consumer audit，不能盲目删 cmdline）；⑤ 零散 GPU/driver正常 info 不在 warn 里。均不能声称 dmesg 已清零。
- **设备上 rootfs/用户状态**：上述软件、locale、IBus unit、GSettings（power-button-action/sleep-inactive=nothing 等）都在实时 ext4，已重启持久化验证；repo overlay 已把 Phosh dropin 换成 `10-op9r-gpu.conf`，但 apt 安装的 app/IBus unit/GSettings 不在自动构建队列中，详见 final-device-state。boot v41 `artifacts/bringup-v41/boot-v41-opp.img`，size 21102592，SHA-256 `dffadc40bb5373bc2c58c2c2cbad62c2bb41f2dc529f622d0e131c6fe662c440`；Image `5edb208925ac9e7ebeb98ea53767b050841ea358378ba1e412ec8fcf577d790b`；DTB `a1aac1c231e8e7cadc836425ff4426fcdc01c275dab5b84efdd2d0ac46f2e862`；initramfs v40 `2aea248f…`（包含 GPU+WiFi/BT firmware）。patches 已重新导出 full 13 / partial 11 commits。硬件参数审计见 `docs/param-audit-605.md`（有 P1 不一致，未擅自改高风险项）。

- **Vulkan（2026-12-24 03:31，同一 v41 boot）**：安装 `vulkan-tools` 后 `vulkaninfo --summary` 枚举 **GPU0 `Turnip Adreno (TM) 650`**（vendorID 0x5143, deviceID 0x6050002, apiVersion 1.3.354, Mesa 26.2.4, driverID turnip）；GPU1 为 CPU llvmpipe。`vkcube --wsi wayland --c 60` 选择 `GPU 0: Turnip Adreno (TM) 650, type: IntegratedGpu`，运行到 20s timeout 仍正常（rc=124 由 timeout 终止，不是崩溃）；dmesg `gpu fault/hangcheck`=0。故 Vulkan 硬件 Turnip 已验证可运行；未测试第三方大型 Vulkan app/游戏与全部 WSI 路径，`glmark2 validate` 异常见上文。


### 2026-12-24 03:36 Phoc 切换到纯 Vulkan renderer（Turnip Adreno 650）

- 用户要求 Phosh 系统本身完整跑在 Vulkan。前一步的 Vulkan 只证明了 vulkaninfo/vkcube 可用，Phoc 仍是 GLES2；本次实际改 `/etc/systemd/system/phosh.service.d/10-op9r-gpu.conf` 为 **只含 `Environment=WLR_RENDERER=vulkan`**（去掉 GLES2 的 NO_MODIFIERS/NO_HARDWARE_CURSORS workaround）。
- Phoc 日志：`[render/vulkan/renderer.c:2504] ... validation`、`Vulkan device: 'Turnip Adreno (TM) 650'`、`Device type integrated`、`Supported API version 1.3.354`、`Driver name turnip Mesa driver (Mesa 26.2.4)`、`Found matching Vulkan physical device: Turnip Adreno (TM) 650`。Phoc 进程 env `WLR_RENDERER=vulkan`。
- 实测：`systemctl is-active graphical.target phosh.service` = active active；`dmesg gpu fault|hangcheck`=0；`journalctl _COMM=phoc GL_CONTEXT_LOST`=0；`grim` 截图 1080x2400 正常中文 app grid（电话/短信/相机等图标）；启动最初几秒有 atomic commit failed（与早先 GLES2 boot 同样存在，之后不再增长，非 Vulkan 持续错误）。纯 Vulkan 未保留 NO_MODIFIERS/NO_HARDWARE_CURSORS 也稳定；`vulkaninfo --summary` GPU0 Turnip，`vkcube --wsi wayland --c 60` 选 GPU0 运行至 timeout、dmesg fault=0。
- 无内核变化（仍 boot v41 / commit 3a346ecf6）；仅 rootfs overlay 与设备 dropin、文档更新。GLES2 + 两个 workaround 作为历史回退保留说明，当前不再使用。


### 2026-12-24 04:15 v42–v46：花屏/启动/应用错误修复与 605 全量整改

- **K40S 型花屏修复（v42, commit 8ef553fbd）**：K40S 最终根因是 `dispcc-sm8250` probe 早于面板 reset 改写 PLL。9R 在 probe 最前经 TLMM SOUTH tile（of_iomap index 1）GPIO75 io_reg `0x4b004` 清 BIT(1)，dmesg `LEMONADES-EARLY-RESET TLMM gpio75 io 00000003 -> 00000000`；加 K40S 的 clk orphan reparent 修复（prepare_count=0 清 CLK_OPS_PARENT_ENABLE）与 fresh zero fbdev GEM（不再用 MSM_BO_STOLEN）。结果：**DSI PLL/clk WARN 栈完全消失，dmesg warn 127→4**；启动 kernel 4.965→1.35s；`systemd-analyze` 总 8.511→4.432s（v44 kernel1.475 + userspace2.956）。GPU/Vulkan/WiFi/BT/触控/充电回归正常；**实际开机花屏需要用户目视确认**。
- **启动/应用错误（v43–v46）**：FUSE 是 `=m` 无模块导致 `/dev/fuse`/document portal 失败 → v43 `CONFIG_FUSE_FS=y`；安装 `xdg-desktop-portal-wlr` 后 Screenshot/ScreenCast 不再落回 gnome portal（Mutter ServiceChannel 错误消失）；`rtkit` 安装；accounts-daemon 的 `/run/systemd/seats` 启动竞态用 `After=systemd-logind` + tmpfiles 修复；enable ModemManager（Chatty/控制中心 StartServiceByName 错误消失）；`calls-daemon.service` 因 49.1.1 的 `gnome-calls --daemon` 未知选项失败 → mask（手动 UI 仍可用；mask 后 user failed=0）；禁用无用 boot timers/services（apt-daily、xfs_scrub、fwupd、man-db、fstrim、motd、sysstat、logrotate、avahi、cups、kdump 等）。**system+user failed=0**。Weather 的 GJS 输出是 Adwaita/Gio deprecation 警告；Nautilus 的 Mutter ServiceChannel 是非致命警告，无崩溃。Localsearch Landlock 警告由 v44 `CONFIG_SECURITY_LANDLOCK=y` 解决。
- **605 整改 v44–v46**：Stage1 `de181606e`（MP2650 clamp、PCIe vddpe L11 删除、source PDO/op-sink、BT_EN、UART6、I2C5 400k、touch reset、connector guard、Landlock）；Stage2 `e11b44d4d`（120Hz vfront=4/vtotal=2416、backlight 2047、120Hz 尾部命令）；Stage3 `037134e1c`（L2C vout、逐路 vddio→vout→vdd、L18 912mV、vdda-phy/pll 对调）。v46 readback：L2C 1280mV、L11C 3104mV、L14A 1800mV、L18 912mV；`panel on: computed vrefresh=120 Hz`；120Hz Vulkan Phoc 截图正常；WiFi wlp1s0 connected、BT hci0 UP RUNNING、touch input1、MP2650 Charging 且 PD policy input=3000mA charge=3000mA。**R10 parent links 无 605 证据保持 HOLD**；其余报告见 `docs/param-remediation-605.md`。
- **剩余 dmesg（v46 warn=5）**：Firmware image misalignment；qcom-pcie `vddpe-3v3 not found, using dummy regulator`（R5 预期，后续可改 pcie 驱动不报）；UFS `Disabling inline encryption support`；`clk: Not disabling unused clocks`；`PM: genpd: Not disabling unused power domains`。v45 曾一次性 `dpu_crtc_get_vblank_counter: no encoder found for crtc 0`，v46 未出现；未压制任何警告。
- **Y700 深读**：`docs/y700-guidance.md` 合并两份只读调研（4K60 DP/音频/suspend/A2DP/相机/speed + 60 commit/config diff）。安全可复用项已列出（UFS ICE log demote、RTC_DRV_PM8XXX、UCLAMP、HIDRAW/UHID、音频 Q6DSP =y 通用补丁、camera =y 等），当前未全部实施，作为下一步。


### 2026-12-24 08:00 v47–v49：解警归零、Y700 经验落地、WiFi MAC 固定

- **Y700 安全经验（v47）**：逐文件 apply `b8f9d98c2` 的 `ufs-qcom.c`（ICE warn→info）、`ufshcd-pltfrm.c`（optional vdd-hba→dbg）、`firmware/psci/psci.c`（DENIED/NOT_SUPPORTED→debug）、`bq27xxx_battery.c`（data-memory→dbg）；新增 P0 config RTC_DRV_PM8XXX、UCLAMP_TASK/GROUP、HIDRAW、UHID、INPUT_UINPUT、BT_LE/RFCOMM/RFCOMM_TTY/BNEP/HIDP = y；不改任何数值。
- **真 alignment 修复**：复制 Y700/K40S `scripts/wrap_image.py`，在 Image 前加 0x180000 AArch64 分支（`_text` 从 a0080000 到 **a0200000**，2MiB 对齐），`/proc/iomem` 实测确认；`[Firmware Bug] Kernel image misaligned` 消失。
- **PCIe optional 的教训**：第一次把 `vddpe-3v3` 设 NULL consumer 后 `regulator_bulk_enable()`→`regulator_enable(NULL)`，导致 WiFi 丢失（GNOME 还能开，用户改有线验证）；已 `d20fb0096` revert 并 `fastboot flash boot` 恢复 v46。最终 `81d461d10`：`vdda` 正常 bulk、`vddpe-3v3` 用 `devm_regulator_get_optional`，bulk enable/disable 的 count 由 `qcom_pcie_supply_count()` 按存在 consumer 数量（1 或 2）计算 → dummy warning 消失且 WiFi 正常。
- **去掉 ignore flags（v48b）**：保持同一 Image 仅重新打包 cmdline（去掉 `clk_ignore_unused pd_ignore_unused`），重启后 `/proc/cmdline` 确认；系统/显示/WiFi/BT/触摸/充电正常，`clk: Not disabling unused clocks` 和 genpd 提示消失。
- **WiFi MAC 固定（v49, 58637f296）**：QCA6390 固件经 WMI ready event 每次 boot 给随机 `00:03:7F:12:xx:xx`（WMI ready 的 mac_addr → ar->mac_addr；`addr_assign_type=0`, ethtool -P 同值）。NM cloned-mac-address 只改 netdev，和在固件 WMI vdev-up 使用的 MAC 可能不一致 → v47 时出现关联成功但 WPA `CONN_FAILED`；之前 `4C:4C` 能用只是当次 firmware MAC 恰巧相同。v49 在 wifi@0 加 DT `local-mac-address`（factory WiFi MAC，_BT local-bd-address 为 LAA 形式）；`ath11k_mac_register` 的 `device_get_mac_address()` 优先用 DT；实测连续两次重启 MAC 一致，WiFi 自动连接；NM profile 的 cloned-mac-address 可为空。
- **最终 v49 实测**：boot id 两次变化 (06ce…→b73f…) 而 MAC 不变；`dmesg -l err,warn` **0**；system 和 user failed units **0**；GPU fault 0；Vulkan Phoc Turnip active；`systemd-analyze`: kernel 1.771s + userspace 3.805s = **5.576s**（v44 4.432s best, 变量来自 boot）；`/proc/iomem Kernel code a0200000`；120Hz `panel on: computed vrefresh=120`；L2C 1280mV / L11C 3104mV / L18 912mV；WiFi 连 ttslow5G；wired SSH 同样。剩余 user journal 噪音：callaudiod 无 audio card、phosh OSK sm.puri.OSK0 名称、phoc 早期 atomic commit failed、gsd-sharing/webdav-unit、gsd-keyboard、gvc mixer no audio、SensorProxy、Stevia libpinyin no language、ubuntu-insights 非 root firewall warning；无内核 err/warn。

### 2026-12-24 08:20 v50 第二轮复核：exact-605 PHY 调谐收口 + Y700 r4 教训

- **触发**：用户要求再次复核 K40S/Y700 经验与 OnePlus 官方 605 原版内核源码，把剩余硬件参数一次性对齐。
- **复核结论**：第一轮 R1–R14 已完成；R10 仍无本机 605 证据，保持 HOLD。真正还缺的是当前已启用 USB PHY 的厂商调谐：
  - 605 `hsphy@88e3000` 的 `qcom,param-override-seq`/`-host` 都是 `<0x66 0x6c 0x2d 0x70 0x1c 0x74 0x00 0x78>`；主线的 typed `qcom,*` 属性未设置。已按主线 `phy-qcom-snps-femto-v2.c` 的 mapping table 逐位无损译成 9 个属性（如 hs-disconnect-bp=1743、hs-amplitude-bp=2220、pre-emphasis-amplitude-bp=40000、hs-output-impedance-micro-ohms=2600000 等），写入 `&usb_1_hsphy`，DTB 读回数值正确。
  - 605 DWC3 `dwc3@a600000` 的 HIRD threshold 是 `0x10`，主线默认 12；另有 `tx-fifo-resize`、`snps,has-lpm-erratum`、`linux,sysdev_is_parent` 是主线支持但原 DTS 未写。已补 4 项。`snps,usb3-u1u2-disable` 由主线继承的 dis-u1/u2-entry quirks 等效；`snps,disable-clk-gating` 主线无 binder，不写。
  - 605 USB3-DP QMP `qmp-phy-init-seq` 144 写；主线 sm8250 表原只有 140 写且 14 个 offset 不同（lane1/2 的 TX_LANE_MODE_2、UCDR_FO_GAIN、UCDR_SO_GAIN、SB2_THRESH1/GAIN1/GAIN2，以及 lane2 的 RX_MODE_00_HIGH2=0x3f/HIGH4=0xa6）。v50 改为 exact-605 值，比较器结果 144/144、0 diff。仅改 PHY tuning table，不改任何调节器/电压/电流。
  - 605 PCIe Gen3x1 `qcom,phy-sequence` 99 写，主线表格 96 写原本除 `0x574 RX_MODE_00_HIGH=0x3f` 外全等（0x800/0x840/0x844 是主线 generic `qphy_clrbits/setbits`；值 0x00/0x03/0x03）。已补 `0x574 = 0x3f`，比较器 0 real diff。
  - 补 `ramoops devinfo-size = <0x1000>`（605 的唯一省略 ramoops 属性，非电气）；关闭 R14 剩余 stale 注释（header/charger/GPU/MP2650）。
- **K40S/Y700**：K40S 无新提交。Y700 2026-12-24 r4 在 s2idle 试验中删掉 NT36523 `lab`/`ibb` supply 并禁 `pm8150l/labibb`，导致重启后花屏，已撤回并回到 r3/#58；未提交的 `0064` keep-rails 实验也不采纳。9R 不复制该做法，也不做新的电源轨/电压/电流实验。Y700 的 GTK4 `GSK_RENDERER=vulkan` 是可选用户态优化，本轮未应用到 9R。
- **构建**：WSL 提交 `6f9e05cb5`；GCC 13.3 构建成功；Image SHA-256 `bac86ae2…48b2e`，DTB `3fcf0cb6…e7bd4`，gzip 后 Image `b3004125…7bf8`。v50 boot 为 21,291,008 B，SHA-256 `fbe73558817a17a39c05aa74dfa80b996156d562b23eb3dcc7b42be42a8f931e`，cmdline/initramfs 与 v49 相同（v40 initramfs `2aea248f…`）。
- **设备状态**：v50 未刷入、未在真机验证；v49 仍运行，仍是回滚镜像。手机当轮未在 LAN 上出现（无 SSH/ADB/fastboot 设备）。等待设备接回和用户明确授权只刷 `boot` 后再验证 `uname -a`、`dmesg -l err,warn`=0、USB2/3、WiFi/显示/充电回归。详细证据与新参数表见 `docs/param-audit-round2-605.md`。

### 2026-12-24 08:50 R10 父供电链复核（研究，不改 v50 源码/镜像）

- 用户追问“605 里无法确认的参数，官方开源源码能否找到；没有的话看社区，能否逆向固件”。复核记录见 `docs/r10-parent-supply-research.md`。
- **官方 605 不建模这些 LDO 父链**：exact-605 kernel/DT 全树无 `vdd-l2-l10`/`vdd-l1-l8`/`vdd-l2-l3`/`vdd-l7-l11` 或 `pm8150_l2-parent-supply` 等；官方 `rpmh-regulator.c` 只可选读取 `<regulator-name>-parent-supply`，605 DTS 没有提供。现存 DTS 的 8 条 `vdd-*-supply` 同样是主线参考板（qrb5165-rb5/sm8250-mtp）约定，不是 605 原文。R10 的正确计数是 **4 条**（v44 加入 L2C 后 `vdd-l2-l3-supply` 也在内；原记 3 条漏了）。
- **社区候选值一致但同源**：Nura/postmarketOS 8T common 给出 `vdd-l2-l10→vreg_bob`、`vdd-l1-l8→vreg_s4a_1p8`、`vdd-l2-l3→vreg_s8c`、`vdd-l7-l11→vreg_bob`；minhtritt/divyam 明确/字节级继承 Nura，muling 6.12 注释明确 based on Nura 且 README 写“Tested on hardware: no”，后续 omnipha/上游 8T common 也相同。它们不能当 9R 的独立本机证据；主线其它板的 `vdd-l2-l10`/`vdd-l2-l3` 也有不同取值，说明不是 SoC 固定值。
- **逆向固件**：已抽查 stock `xbl_ddr4/5.img`、`xbl_config_*`、`aop.img`、`abl.img`、`devcfg.img`：AOP 有 `ldoa2`/`ldoc11`/`bobc1` 等 RPMh 资源名，但没有 parent/supply 关系表；XBL 也无这些串。固件逆向最多确认上电 votes/电压/顺序，不能证明 PMIC 输入脚在 PCB 上接 BOB/S4/S8；真正证据需 9R 原理图/boardview 或经授权测量。
- **若采纳社区候选，还需一起处理 BOB 初始电压**：605 的 BOB `qcom,init-voltage=3312000`，而 v43 regulator summary 的 `vreg_bob` 是 3032mV（v49 未改 BOB）；L2A=3072、L11C=3104 都高于它，主线 RPMh regulator 无 `min_dropout_uV` 不会自动抬 parent。若把 BOB 设为父链，合理候选应同时把 `vreg_bob` 最小约束设为 3312000µV（这属于电压修改，仍需单独授权），否则继续 HOLD。**本轮未改任何源码/构建，v50 仍是最新待刷镜像，设备仍 v49。**

### 2026-12-24 08:57 v51：采纳社区共识补齐 R10 四条父链，并对齐 BOB 初始电压

- 用户 08:52 明确：“能和官方核对的参数全部对上了就可以。没有的参数可以采用社区共识。”据此把研究记录中评估为合理候选的四条 **非 605** 主线父供电链写入 `&apps_rsc`：`vdd-l2-l10-supply=<&vreg_bob>`、`vdd-l1-l8-supply=<&vreg_s4a_1p8>`、`vdd-l2-l3-supply=<&vreg_s8c>`、`vdd-l7-l11-supply=<&vreg_bob>`。这些是 community-inferred（Nura 同源的全套 9R/8T common + mainline MTP/RB5），不是 605 原文；来源/反证/逆向结论见 `docs/r10-parent-supply-research.md`。
- 同时把 `vreg_bob` `regulator-min-microvolt` 3008000→**3312000**。依据：官方 605 `qcom,init-voltage=3312000`（范围 3008–3960 mV），mainline 无 init-voltage 绑定，用 min 约束让 `regulator_apply_uV` 把 v43 读回的 3032 mV 抬到 3312 mV；给 community-selected BOB children L2A=3072/L11C=3104 留裕量。此项是官方值的实现等价，不是社区数字；除 BOB 外未改其它电压/电流。若 BOB 父链判断错误，实际影响只是多保持一条官方范围/官方 init 的 BOB 轨（v43 summary 原本已 3032mV）；仍须真机读回验证，失败回滚 v49/v50。
- 构建：WSL 提交 **`525c71a93`**（`arm64: dts: qcom: lemonades: complete R10 parent supplies`），GCC 13.3 `BUILD_RC=0`；Image 未变 `bac86ae2…48b2e`（仅 DTS 改动），DTB **`a9a3c9a4c2ee58b5427abf4f0e911184373f61b2620ae6654136ee8d3801d9ae`**；v51 boot `artifacts/bringup-v51/boot-v51.img` 21,291,008 B，SHA-256 **`87edb92b041f5ef95b68773cf1d18ac320c16b656bb8d9bad3a66980a3f88e78`**，cmdline/initramfs 与 v49 相同。DTB 读回确认四条 supply phandle 分别指向 vreg_bob(0x101)、vreg_s4a_1p8(0x75)、vreg_s8c(0x103)，BOB min 读回 0x328980=3312000。
- **尚未刷入**：没有对 v51 的当次真机写入授权，手机也不在 LAN/ADB/fastboot 上；设备仍运行 v49。待授权只写 `boot` 后验证：`dmesg -l err,warn`=0、regulator_summary BOB=3312mV 且 4 条 parent 出现在软件树、USB/显示/充电/WiFi 回归；异常立即以 v49 回滚。

### 2026-12-24 09:14–09:48 v52/v53：电源策略向 Y700 对齐，实机刷入、验证并修正 DWC3 DMA 回归

- **Y700 新进展**：读 r5/r6（`ad2d7d5`/`3c44438`/`abe6a42`，kernel #61）。patch 0064 让 NT36523 首次 prepare 成功后保留 LAB/IBB 等四轨，resume 只 reset+init（不改电压/电流/时序）；patch 0063 让 SMB5 policy work 在 suspend 跳过 I2C。用户手动三轮菜单 suspend → 电源键唤醒成功（success=4 fail=0 taint=0）。r4 删 LAB/IBB 花屏已撤回；见 `docs/power-suspend-y700-align.md`。
- **v52 内核（已随 v53 一起运行）**：`af2693ca2` 让 AMB655X 首次 prepare 完整成功后 `rails_kept=true`，之后 unprepare 不再 disable `vddio/vout/vdd`，resume 只 reset+on（不改 exact-605 顺序/数值）；`394e45a01` 让 MP2650 的 5s poll 在 `pm_suspend_target_state != PM_SUSPEND_ON` 时只 self-rearm，不做 I2C（不改充电 policy/寄存器）。没有移植 Y700 NT36523/LAB-IBB 或 touch firmware 细节。
- **v52 刷入与发现**：用户给出 WiFi SSH 入口并明确授权通过 WiFi 刷，不需要 fastboot；先读回 `/dev/sde11` 前 21,291,008 B = v49 SHA `443f1002…d227a`。上传 v52 boot `f193…c9f4` 并 dd 写入 boot，读回一致后重启；uname `#36`。随后发现：① `dmesg` 有 `arm-smmu 15000000.iommu: Unhandled context fault ... iova=0x105b5d000 ... cb=5`，而 v49 的持久 journal 过去所有 boot 均为 0；② 首次 `systemctl suspend` 两次在 DWC3 `platform_pm_suspend` 返回 -11（dwc3_gadget_soft_disconnect → EAGAIN）。原因定位为 v50 照 605 加入的 `linux,sysdev_is_parent`：mainline `usb_1_dwc3` 子节点有 `iommus=<&apps_smmu 0x0 0x0>`，qcom wrapper parent 没有；DWC3 把 DMA 设备换成 parent 导致 SMMU fault，并使 gadget suspend 失败。v49 无此属性印证。
- **v52 临时验证**：手动 `echo disconnect > /sys/class/udc/a600000.usb/soft_connect` 后 suspend + RTC 成功；加过 `/usr/lib/systemd/system-sleep/op9r-usb-gadget`（pre disconnect、post reconnect）并验证成功，后因 v53 根修而删除。
- **v52 用户态返工**：第一版 daemon 照搬 Y700 写 `bl_power=1` 并响应 `KEY_POWER`，但 Phosh 自己经 Phoc 处理 `KEY_POWER`（screen-saver-manager XF86PowerOff），double toggle、`write .../bl_power=0 failed: [Errno 22] Invalid argument`、phoc Turning off/Modesetting 反复；清 GSD `power-static` 无效（已恢复 stock）。最终改为 Phosh 原生 ScreenSaver：`idle-delay=180`，`lock-enabled=false`，`idle-dim=false`，`idle-activation-enabled=true`，`power-button-action=nothing`，`sleep-inactive-ac/battery-type=nothing`；`op9r-screen-toggle.py` 改写成只读触摸并在 active 时调 `org.gnome.ScreenSaver.SetActive(false)` 的 helper；`op9r-suspend.desktop` 提供手动“休眠/Sleep”；旧 `/etc/default/op9r-screen` 和 sleep hook 已删除。完整记录见专项文档。
- **v52 实机 s2idle/电源键**：手动 disconnect UDC 后 `systemctl suspend` → `PM: suspend entry (s2idle)`，用户按物理电源键 → `PM: suspend exit`，`success=1 fail=2`（2 次失败为未修 DWC3 前），用户确认“我手动按电源键唤醒了机器”；resume 有 `reusing retained panel power rails across unprepare`/`panel on`。确认 `rails_kept` 路径和电源键唤醒实际工作。
- **v53 根修**：WSL `c1606a869` 删除 `linux,sysdev_is_parent`（注释说明主线 iommu 拓扑）；保留其它 605 DWC3 属性。v53 DTB `64c8c435…c5202d`；Image 与 v52 相同 `95c1793c…379838`（仅 DTB 变，uname 仍 #36）；boot `f121da81…4bcd6`。上传→dd 到 `/dev/sde11`→读回 hash 一致→重启；DT 中 `linux,sysdev_is_parent` 计数 0；启动 15s 时 `dmesg -l err,warn`=0、SMMU=0。
- **v53 s2idle**：**无任何 sleep hook / 不手动 disconnect**，`systemctl suspend` + RTC 20s：09:43:38 `PM: suspend entry (s2idle)` → 09:43:58 `PM: suspend exit`，`success=1 fail=0`；期间日志无 Power key pressed（RTC 唤醒）。resume 后 `reusing retained panel power rails across unprepare` + `panel on: computed vrefresh=120 Hz`。当前仅残留 `dwc3-qcom-legacy a6f8800.usb: port-1 HS-PHY not in L2` 一条；SMMU fault=0、无 DWC3 -EAGAIN。
- **v53 用户态验证**：临时 `idle-delay=15`，设回 180；无输入 15s 后 ScreenSaver active true + `bl_power=4` + phoc Turning off；uinput 触摸 → helper 日志 `touch wake: ScreenSaver.SetActive(false)`，active false/bl_power=0/phoc Modesetting；uinput KEY_POWER 两次 → active true/bl_power=4 再 active false/bl_power=0（Phosh 原生），均由日志确认。v53 上 idle 后触摸也再次成功（before bl=4 active true → after bl=0 active false）。**注意**：uinput 触摸未重置 gnome-session idle timer，09:46:58（09:43:58 resume+180s）又 Turning off；真实触摸是否重置未手测。
- **当前设备**：v53 运行中；rootfs 已部署最终 helper/unit/policy/logind/launcher，`op9r-screen-toggle` active/enabled；`idle=180` 等 GSettings 读回正确；v49 fallback 镜像存在。`suspend_stats` 为成功 1/失败 0。未完成：多轮 suspend/wake 压力、真实触摸唤醒后的 180s idling 手测、充电中 suspend、功耗；这些都是待办，不是已测结论。

- **10:06 v54：DWC3 L2 误报修正**：v53 的每次 s2idle 都留 `dwc3-qcom-legacy a6f8800.usb: port-1 HS-PHY not in L2`。读取上游 2026-09-28 [PATCH] “usb: dwc3: qcom: Check for L2 only when suspending a host with wakeup”（Fabricio Akio；Thinh Nguyen ack）：peripheral 模式下 core 会先 disconnect 并下电 PHY，L2 本来就不会进入，仅 wakeup-capable host 才应检查。WSL `2af252a6f` 在 `dwc3-qcom-legacy.c` 与 `dwc3-qcom.c` 把检查放入 `if (dwc3_qcom_is_host(qcom) && wakeup)`。v54 boot `853ed617…c66a`、Image `0f13aea3…b0fb`、uname #37；s2idle+RTC success=1 fail=0，HS-PHY 消失，但亮屏直接 suspend 后出现一条 DPU no-encoder DRM_ERROR。
- **10:09 v55：DPU 预期日志降级**：`597f944c2` 把 `dpu_crtc.c` 的两处 inactive-CRTC no-encoder `DRM_ERROR` 改为 `DRM_DEBUG_KMS`（原函数已安全 return 0/false，未改寄存器/时钟/电源/modeset）。v55 boot `56ec374d…39905`、Image `37c28fc4…3b0351`、uname #38。**v55 从亮屏 systemctl suspend + RTC 20s：success=1 fail=0，`dmesg -l err,warn`=0，SMMU=0，无 HS-PHY/DPU 错误**；resume 的 retained rails+panel on 日志正常。
- **10:11–10:12 helper idle 修正与 e2e**：v53 中“解 screen saver 的那一次触摸”可能不刷新 gnome-session idle deadline（09:44:46 点亮 → 09:46:58 又灭）；v54 用 D-Bus 验证 `Presence.SetStatus(0)` + `ScreenSaver.SetActive(false)` 后从 10:01:50 点亮至 10:04:40 Turning off（约170s，计时重开）。helper 已加入 `Presence.SetStatus(0)`（先）再 `SetActive(false)`。v55 idle 临时 15s 的 e2e：10:11:44 touch → helper 日志 `touch wake: Presence.SetStatus(0) + ScreenSaver.SetActive(false)` → bl0/active false/presence 0；10:11:58 Turning off；随后 `idle-delay` 设回 180；全过程 `dmesg -l err,warn`=0。
- **图标/APP 名**：用户报告“按电源登录后图标都不见了”经检查不是图标丢失：Phosh 解锁后回到 app grid 收起的空白 wallpaper home；uinput 底边上滑（09:58:08）打开 app grid，`grim` 确认全部图标都在（`artifacts/shot-after-swipe2.png`）。`/usr/share/applications/op9r-suspend.desktop` 是 `Name=休眠`、`Name[en]=Sleep`、`Exec=systemctl suspend`；设备 LANG=zh_CN.UTF-8。没有删任何 app/favorites。
- **当前设备状态（10:12）**：v55 #38；`idle-delay=180`；`op9r-screen-toggle` active；`suspend_stats success=1 fail=0`；`dmesg -l err,warn`=0（不过随后屏幕 idle 熄屏状态，bl_power=4/active true）。这些是已验证结果；整夜功耗/多轮压力/充电中 suspend 仍待测。

### 已达成的实机结果

- **显示/触摸/GUI**：MSM DRM + DSI AMB655X 1080x2400 面板（`fb0=msmdrmfb`，
  `card0-DSI-1 connected/enabled`），触摸 `Synaptics TCM Oncell Touchscreen` / `event0`。
  用户确认 GUI 能显示、触摸能操作；`grim` 成功抓到真实 Wayland 画面（`artifacts/phosh-final-screenshot.png`）。
  内核 logo 已关（`# CONFIG_LOGO is not set` + cmdline `logo.nologo`）。
- **Ubuntu 26.04.1 + apt 官方 Phosh**：按用户要求放弃自编译 0.59 栈，彻底删除
  `/usr/local` 下自编译 Phosh/Phoc/Wlroots/gmobile/schema/unit 等文件，安装 archive.ubuntu.com
  **`phosh 0.54.0-1`, `phoc 0.54.0-1`, `phosh-osk-stevia 0.53.0-1`,
  `phosh-mobile-settings 0.53.0-2`, `xdg-desktop-portal-phosh 0.53.0-1`** 等。apt 官方
  `/usr/lib/systemd/system/phosh.service`（ExecStart `/usr/bin/phosh-session`）取代了原来的
  `/etc/systemd/system/phosh.service`；保留 drop-in
  `/etc/systemd/system/phosh.service.d/10-op9r-pixman.conf`（`WLR_RENDERER=pixman`）。
  已安装 `ubuntu-desktop-minimal 1.570.4`；禁用 GDM 的
  `/etc/systemd/system/display-manager.service` 启用链接，将 default target 设为
  **`graphical.target`** → 重启实测 `graphical.target active`、`phosh.service active`、
  `gdm3/display-manager inactive`、`getty@tty1 inactive`，由 apt Phosh 自动进入 GUI。
  `start-gui`/`stop-gui` 仍在 `/usr/local/bin`。v39 起使用 Adreno GLES2 硬件渲染（WLR_RENDERER=gles2 + WLR_DRM_NO_MODIFIERS=1 + WLR_NO_HARDWARE_CURSORS=1）；此前 v35–v38 用 Pixman。
- **应用**：之前“其它 APP 打不开”的真实原因是精简 rootfs 根本没有终端模拟器，日志为
  `Failed to launch app vim.desktop: Unable to find terminal required for application`
  （htop/info/vim 都是 Terminal=true），不是自编译 Phosh 的 ABI 问题。装上 apt
  `gnome-console` 后，通过 Phosh 启动器 `gio launch htop.desktop` 成功产生
  `/usr/bin/kgx -e htop` 与 `/usr/bin/htop` 进程；同时安装 `nautilus`、`gnome-text-editor`。
  Phosh 自带 `phosh-mobile-settings` 也被用户确认可打开可正常用。
- **Wi‑Fi 6（QCA6390 ath11k，`wlp1s0`）**：启用 `pwrseq-qcom-wcn` + PCIe0/PHY +
  ath11k/MHI/QRTR/QMI helpers（全部内建），DTS 加 `qca6390_pmu`、`pcie0`/`pcie0_phy`、
  `pcieport0/wifi@0`。电压实测：`vreg_s6a=952000`、`vreg_s8c=1352000`、
  `vreg_s5a_1p9=1904000`（官方 605 CNSS 需求：aon/dig 0.95V、rfa2/1p3 1.352V、
  rfa1 1.904V；由 regulator core 的 min constraint `apply_uV` 自动升压；parent S5 官方范围
  1.824–2.04V）。ath11k 日志 `qca6390 hw2.0`、fw_version `0x10121492`，扫描成功扫到多个 2.4G/5G AP；用户已在 GUI 连接至其 WiFi，NM active。
- **蓝牙（QCA6390 hci_qca，`hci0`）**：UART6 + `qcom,qca6390-bt` + swctrl GPIO124 +
  BT_EN GPIO21 + PMU supplies。固件 `qca/htbtfw20.tlv`、`qca/htnv20.bin` 下载成功。
  **关键根因与修复（参考 K40S）**：原厂 NVM 的占位地址是 `00:00:00:00:5A:AD`，导致 HCI
  power-on 在 UP 后返回 ENODEV 并 close（hci0 DOWN RAW，mgmt Index 0）；给 bluetooth
  节点加入本地管理地址 `local-bd-address=[6c 6c 12 7f 03 02]`（显示
  由本机 WiFi MAC 派生的本地管理地址（具体值见 DTS，不使用 K40S 的地址），
  加 `sw_ctrl` pinctrl 后：`hci0 UP RUNNING`、`btmgmt Index list with 1 item`、
  `bluetoothctl scan on` 发现 midea/NARWAL-09f877/JD_BOX 等。K40S 的另一条 hci_qca 修改
  只是把 `Received HCI_IBS_WAKE_ACK...` 的日志级别降为 debug，本机未采用。
- **Wi‑Fi/BT 固件必须放进 initramfs**：v31 首次启动时 ath11k/Bluetooth 在 1.5/4.6s
  （仍在 initramfs）就 probe，请求 `amss.bin`、`htbtfw20.tlv` 等返回 ENOENT；文件虽已放在
  根文件系统 `/lib/firmware`，但 switch_root 后 probe 已失败。修复：安装
  `linux-firmware-qualcomm-wireless`，在 rootfs 用 zstd 把
  `amss.bin.zst`/`m3.bin.zst`/`board-2.bin.zst` 解压到
  `/lib/firmware/ath11k/QCA6390/hw2.0/*.bin`，并解压 BT/QCA 固件；把
  `ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin`、`qca/htbtfw20.tlv`、`qca/htnv20.bin`、
  `regulatory.db{,p7s}` 放入 `artifacts/initramfs-firmware`，通过
  `scripts/wsl/build-initramfs.sh` 的新 `EXTRA_FIRMWARE=...` 参数打进
  `/home/river/op9r/out/initramfs-ubuntu-wifi.cpio.gz`（约 2.9MB）。内核无
  `CONFIG_FW_LOADER_COMPRESS`，所以 rootfs 固件用普通 `.bin`。
- **Wi‑Fi 扫描与连接**：`nmcli` 显示 `wlp1s0:wifi:disconnected`→用户连接其 WiFi 成功；
  `iw dev wlp1s0 scan` 成功。用户此后自行配置了 WiFi 静态 SSH 入口并断开有线；该地址/端口
  属于用户隐私，不写进仓库文档。有线 USB NIC 的原有 `.109` alias 已随断开消失。
- **电量显示（BQ27541）**：`/sys/class/power_supply/bq27541-0` 由主线 bq27xxx 驱动提供：
  93%、8.69V（2S）、约 35°C、current_now 约 +20mA、status=Charging/Discharging 随机变化；
  `/sys/class/power_supply` 里另有 `mp2650-charger`。这修正了“系统完全没有电量”的状态。
- **安全充电（MP2650，i2c5@0x5c）**：采用 minhtritt 的
  `drivers/power/supply/mps_mp2650_charger.c`（v35 时只操作 REG08 CHG_EN、REG09 watchdog 位；
  v37 起按顶部 02:40 段的 PD policy 写 REG00/0F 与 REG02；不写 float 电压；
  旧段说“不写充电电压/电流”仅指 v35 当时），并额外做 **DWC3 USB role 门控**：只有
  `usb_role_switch_get_role()==USB_ROLE_DEVICE`（Type‑C sink）才允许 CHG_EN，host/source
  （NIC）时强制 inhibit；角色状态通过 charger@5c 的 `role-switch=<&usb_1_dwc3>` 获取。
  默认 start/end=**95/100**（100 表示不设软件容量上限，由 MP2650 硬件完成 CC/CV/EOC/复充，
  不是长期浮充；没有 PPS 或私有协议）。实测：host 模式下把 behaviour 设 auto 等 18s，
  `hw_charge_enabled=0`/Not charging；接一加原厂充电头（USB‑C 非 PD，`partner=no`，
  `tcpm_v` 只有 5,000,000，`tcpm_imax` 最终 3,000,000）后 role=device、CHG_EN=1，
  MP2650 状态 Charging→Full，BQ current 由 +72mA 平滑衰减到约 0，约 60s 后 `Not_charging`/
  `Full`，即硬件 CV/EOC 行为实测。插回 NIC 后 ≤15s CHG_EN 自动回 0。当前容量读数 93%
  未因短暂 5V taper 变成 100%，这是电量计 learned capacity/读数行为，不应写成“充满到100%”。
- **标准 USB‑PD**：官方 605 `qcom,default-sink-caps` → DTS sink PDO
  **5V/3A=15W、9V/3A=27W、12V/2.25A=27W**（`try-power-role="sink"`，source PDO 只有 5V/3A）。
  **9V/3A=27W 固定档已实测成功**（2026-12-24 01:45，换用 Y700 同款 PD 充电头；见下方追加）；
  12V/2.25A 档该充电头未选中/可能未提供，尚未单独验证。一加原厂头是私有协议且
  `supports_usb_power_delivery=no`，只给 5V。PPS、Warp 65W 等按用户要求不实现。

### 已安装/修改的 rootfs 状态（非重建的实时 ext4）

- `/lib/firmware` 因 `ubuntu-desktop-minimal`/`linux-firmware-qualcomm-wireless` 安装和手工
  zstd 解压而存在 QCA6390 固件；`/usr/local` 仅剩 `start-gui`、`stop-gui` 两个 helper。
- apt 安装：`mutter-common 50.1-0ubuntu2`（解决 `org.gnome.mutter.keybindings` schema 缺失）、
  `grim`、`gnome-console 49.2`、`nautilus 50.2.2`、`gnome-text-editor 50.1`、
  `ubuntu-desktop-minimal 1.570.4`、`linux-firmware-qualcomm-wireless 20260319...` 以及
  Phosh/Phoc/Stevia/MobileSettings/Portal 官方包。apt 日志在 ignored artifacts 中。
- `systemctl disable gdm3.service` 移除 `/etc/systemd/system/display-manager.service` 链接，
  `systemctl set-default graphical.target`（因此现在开机自动进 apt Phosh，不再是 multi-user）。
  `phosh.service` 仍为 apt `/usr/lib/systemd/system/phosh.service`，drop-in 保留。
- `/etc/systemd/system/phosh.service.d/10-op9r-pixman.conf` 为 `[Service]
  Environment=WLR_RENDERER=pixman`（v35–v38 旧配置；v39 起换成 gles2 并加 NO_MODIFIERS/NO_HARDWARE_CURSORS）。
- 当前网络由 WiFi 连接承载；USB 有线网卡已被用户断开（had `enx...` 网卡，
  `.109` alias 不再存在）。用户自配静态入口用于 SSH。

### 未启用 / 待验证（不要夸大）

- 未启用：音频、
  摄像头、Modem/蜂窝、厂商私有 Warp 快充、PPS；`linux-firmware` 其余外设未启用。
- 待验证：标准 USB‑PD **12V/2.25A** 固定档（9V/3A=27W 已于 01:45 实测成功）、充电输入电流是否高于 5V 测试、长期充电热管理。
- 根文件系统不是从零重建的 immutable 镜像；上述 apt 与配置改动在实时 ext4 中，可重建脚本
  的同步情况见 README/rootfs overlay 说明。启动链仍仅改 boot（v35），未重写 dtbo/vbmeta。

### 相关证据（ignored artifacts）

`artifacts/bringup-v35/`（boot，SHA 见上；`build-final-v35.log`）、
`artifacts/build-wifi-v31.log`、`artifacts/bt-dyndbg.log`（dynamic debug 定位 hci power-on）、
`artifacts/pd_probe.log`（5V 充电电流衰减/EOC）、`artifacts/initramfs-firmware/`（打包前
固件源目录）、`artifacts/phosh-final-screenshot.png`、`artifacts/ub-unity` 等；日志可能含
设备序列号/MAC，绝不提交，只保留在 ignored artifacts。

### 2026-12-23 晚间实机突破（v17，干净上游树）

- 正式内核树：WSL `/home/river/op9r/linux`，独立 clone，`v7.3.10` (`ea5adf2e9e93`)；
  本工程提交 `bd2eb6d90`（最小 DTS/配置）与 **`4f76d71145ee8fb472bb891bd22cb238315e0edd`**
  （USB2 serial + reserved GPIO banks）。没有把 K40S/Y700/Nura/minhtritt 的源码/DTS
  当基底；临时调试打印已从树中还原。
- 干净构建：WSL `/home/river/op9r/build-bringup-clean/arch/arm64/boot/Image`
  SHA-256 `24325043ce4059efc577c522aef263019584389eb967f3c5f9ae076f5933c7be`，
  DTB SHA-256 `877cfa6cc2acfa2b85950e96d7e81db758c53bfa5cba8e2d53dfe5997547a801`
  （`qcom,sm8250`，无调试打点）。
- 正式启动镜像：`artifacts/bringup-v17/boot-v17-clean-reserved.img`（未填充，17,285,120 B，
  SHA-256 `1c746305c3c0d05310d348d6cae606e2a39a8ddaaeb301a462f2a8d00bb9b6d9`），
  填零到 96 MiB 的 `boot-v17-clean-reserved-padded96.img` SHA-256
  `6ea020c49702bc3cd25e1f77bdaecd993809b4ead527c467ce7e4f6ea37fb102`。
  v17 是历史上首个完整 clean boot；当前 `boot` 分区已是 **v18 rootfs-switch**
  (`artifacts/bringup-v18/boot-v18-rootfs-switch-padded96.img`, SHA-256
  `56869e7ba10ab9bcec80e2f1bb3f201a1defb825fe8feb947735d4ef996dd0b0`)；`dtbo` 为 24 MiB 全零；`vbmeta` 为原厂镜像设置了
  disable-verity/disable-verification 标志。原厂 `boot/dtbo/vbmeta` 未改动备份在 `downloads/`。
- **ABL 启动路径**：在 `dtbo` 整个分区为全零时，ABL 的 `LoadAndValidateDtboImg()` 返回无效，
  走 **single appended DTB** 分支并跳过 vendor overlay/DTBO 匹配；这解决了之前所有
  “有效空 overlay/自定义 overlay/stock overlay”测试均失败的谜团。ABL 源码依据来自公开的
  CodeLinaro ABL SA8155 分支（仅机制参考，9R 专属 ABL 未反编译）：`LoadAndValidateDtboImg`、
  `DTBImgCheckAndAppendDT`、`UpdateDeviceTree`（`ReadRamPartitions` 填 `/memory`）。
- **pinctrl 卡死根因与修复**：没有 `gpio-reserved-ranges` 时，`gpiochip_add_data_with_key()`
  逐 pin 调 `msm_gpio_get_direction()`，到 `desc 28 call get_direction` 卡死；前后用
  `initcall_blacklist=sm8250_pinctrl_init`、可加载 `pinctrl-sm8250.ko`、gpiolib 阶段打点
  逐层定位。修复是 DTS `&tlmm { gpio-reserved-ranges = <28 4>, <40 4>; }`，与上游
  `sm8250-mtp.dts`/`sm8250-hdk.dts` 及 K40S mainline DTS 一致；属于 GPIO 有效性掩码，
  不是电气参数。v17 中 `/sys/bus/platform/devices/f100000.pinctrl/driver` 指向
  `sm8250-pinctrl`，deferred 设备只剩 `18591000.cpufreq: Failed to find icc paths`。
- **ABL 自动填内存已实机读回**（`/sys/firmware/devicetree/base/memory@80000000/reg`）：
  `0x80000000 + 0x3bb00000`、`0x180000000 + 0x100000000`、`0xc0000000 + 0xc0000000`
  （合计 0x1fbb00000 = 原始 8.5 GB；`MemTotal: 7631560 kB`）。DTS 自身仍为 upstream
  `memory@80000000 { reg = <0 0x80000000 0 0>; }`，没有硬编码任何 8/12 GB 数值。
- **USB 串口**：DTS 只启用 USB2 HS PHY（官方 9R：PM8150 L5 0.88 V(vdda-pll)、L12 1.8 V、
  L2 3.072 V；未启用 Type‑C source/VBUS boost/充电），DWC3 设 `dr_mode="peripheral"`；
  配置内建 USB gadget/configfs/ACM、`CONFIG_U_SERIAL_CONSOLE=y`、`CONFIG_USB_G_SERIAL=y`，
  cmdline 含 `console=ttyGS0`。Windows 出现 `VID:PID=0525:A4A7` COM9；串口 dmesg
  与 root shell 可用。K40S/Y700 实际用的是 initramfs 中 configfs ACM（它们的 config
  `USB_G_SERIAL`/`U_SERIAL_CONSOLE` 都未启）；legacy g_serial 是本工程新增的早期 console
  手段（它先报无 UDC，UDC 注册后自动绑定）。
- 通过 COM9 读回的完整 clean dmesg：`artifacts/bringup-v17/dmesg-clean.txt`；
  验证含 `Run /init as init process`、UFS `SAMSUNG KLUEG8UHDB-C2D1`、simpledrm fb0。
- **Ubuntu 26.04.1 LTS arm64 已实机安装并持久化启动**（22:18–22:45）：
  - rootfs 来自 Phosh-rootfs 子任务在 QEMU 内构建/ finalize 的 Ubuntu 26.04.1
    (cloud rootfs 20261212) + 源码构建 Phosh 0.59.0 栈；由同一 qcow2 离线取根分区得到。
    主机 `rootfs/out/...-rootfs-10g.img` SHA-256
    `c5efe5299987d0aeabbe14eec802dc139bfb6814d5e58976fc91def72722101d`，10 GiB，
    卷标 `op9r-rootfs`，离线验证 31 PASS / 0 FAIL。
  - fastboot Windows 二进制是 32 位 i386，10 GiB 文件必 `std::bad_alloc`（`-S` 也不行）。
    改用 K40S/Y700 经验：v19 工具 initramfs（RNDIS-first + ACM）进入 BUSYBOX PID1 shell，
    主机 HTTP server 经 USB RNDIS 链路（Windows 169.254.35.234，设备 169.254.42.1）
    给设备 `wget` 1.7 GiB gzip 到 RAM，SHA 校验一致后 `gunzip > /dev/sda14`，手动
    `exec switch_root /newroot /sbin/init`。此后将 v18 boot 从设备内 dd 到 `/dev/sde11`
    （fastboot 大小表中唯一 96 MiB 的 boot），实测重启后自动进入 Ubuntu。
  - 在线 `resize2fs /dev/sda14` 把根从 10 GiB 扩到 59,130,099 个 4K blocks（整 userdata），
    dmesg `EXT4-fs (sda14): resized filesystem to 59130099`，`df -h /` 219G 总/215G 可用；
    重启后 `df -h /` 仍为 219G、`firstboot-pending` 已清除，持久化成功。
  - 首启凭据只写在本机 `/root/op9r-firstboot-credentials.txt` 与忽略提交的串口日志
    （`artifacts/ubuntu-firstboot-serial.log`），不写入仓库；root 与 phosh 初始密码相同，
    应尽快修改。
  - 当前 `phosh.service` 在 `activating (auto-restart)`，主日志
    `Settings schema 'org.gnome.mutter.keybindings' is not installed`，Phoc 进程反复 ABRT；
    即使补 schema，内核仍只有 simpledrm，没有 MSM DRM/DSI 面板、GPU 与触摸输入，
    所以手机屏幕仍黑。不得将“Ubuntu 已安装并运行”表述成“Phosh 桌面可用”。

## 已确认事实

### 设备、Bootloader 与分区

- 设备：OnePlus 9R 国行 `LE2100`，product `OnePlus9R_CH`，device `OnePlus9R`，
  codename `lemonades`，SoC SM8250-AC（Snapdragon 870），8 GB RAM（MemTotal 7705176 kB）。
- 解锁前系统：ColorOS 14.0.0.605(CN01)，Android 14，security patch 2025-03-01。
- 已通过用户确认并在手机端确认执行 Bootloader 解锁；解锁后系统读取到
  `ro.boot.flash.locked=0`、`ro.boot.vbmeta.device_state=unlocked`、
  `ro.boot.verifiedbootstate=orange`、`sys.boot_completed=1`。
- 用户表示机器闲置、数据已清空、无需备份；确认授权本项目对它进行移植试验。
  **不得重新上锁**。
- **非 A/B 单槽位**：`ro.boot.slot_suffix` 为空；`/dev/block/by-name` 只有 `boot`、`dtbo`、
  `recovery`、`super`，无 `boot_a/boot_b`、`dtbo_a/dtbo_b`、`vendor_boot`；
  fastboot `getvar all` 无 `slot-count`/`current-slot`/`slot-suffixes`。
- Fastboot 实测：`unlocked: yes`、`hw-revision: 20001`、`partition-size:boot=0x6000000`
  (96 MiB)、`partition-size:dtbo=0x1800000` (24 MiB)，`partition-type` 均 raw，
  `max-download-size=0x30000000`，`is-userspace=no`，`kernel:uefi`。
  原始输出在 `artifacts/fastboot-preflight-before-firstboot.txt`。
  其 `fastboot fetch` 被 ABL 以 "Device does not support fetch command" 拒绝。

### 官方源码：存在，且已定位 exact-605 提交

- `OnePlusOSS/android_kernel_oneplus_sm8250` 是公开仓库。关键分支
  `oneplus/sm8250_u_14.0.0_op9r` 中：
  - **`98d452cade9cddef5472fe96e878eebd5a3f61f7`**：
    `Synchronize code for OnePlus LE2100_14.0.0.605(CN01)` —— **与本机版本完全匹配**。
  - tip `b339700f85cb393563c802733bc39cca2617190c`：之后的
    `LE2101_14.0.0.2401(EX01)` 同步提交（比 exact-605 多 1 提交、差异 6 文件）。
  - 官方 605 内核为 4.19.157，基于 QCOM
    `LA.UM.9.12.1.R1.11.00.00.893.009`；参考工作副本已检出 exact-605。
- `OnePlusOSS/android_kernel_modules_and_devicetree_oneplus_sm8250` 对应 exact-605 提交
  **`9f7e39681a3a0d2696624321aa458cb088f00b5c`**；`vendor/qcom/proprietary/devicetree-4.19/20828/`
  有 lemonades 的官方 DTS/overlay、panel/touch/charger/regulator 等。Windows 参考目录
  `D:\GitHub\op9r-ref-official-devicetree-u14` 已检出该 exact 提交。
- 完整官方 kernel 因 Windows 保留名 `aux.c` 无法检出到 NTFS：WSL 工作副本在
  `/home/river/op9r/refs/official-kernel-u14`（exact-605）；Windows 侧
  `D:\GitHub\op9r-ref-official-kernel-u14.git` 是同分支原 tip 的 bare 镜像，查看 exact-605
  请用 WSL 工作副本或从 GitHub 按 SHA 获取。
- 最初“可能没有 9R 官方源码”的假设已被否定。用户明确要求：**官方源码/参数是最核心
  参考，所有板级参数以官方对齐**；K40S/Y700/Nura/8T 只能参考驱动实现与工程方法。

### 本机精确 OTA 证据

- 已从精确匹配的官方 OTA `LE2100_14.0.0.605(CN01)` 全量包取出 `boot.img`、`dtbo.img`、
  `vbmeta.img`、`abl.img`、metadata、updater-script。来源、完整 SHA 与证据限制见
  [device-evidence.md](device-evidence.md)。
- 由设备属性 `dtb_idx=15`、`dtbo_idx=17` 选出官方 base[15]（kona v2.1 SoC 20828，
  SHA `933f997c...`）和 overlay[17]（kona MTP 20828，SHA `e67f46f6...`），用 fdtoverlay
  合并为 `artifacts/stock-14.0.0.605/dtb/merged-15-17.dts`（36,845 行）。它是目前
  最可靠的本机板级参数证据，需与 exact-605 官方源码交叉核对。

### 已完成的离线构建

- 从上游 v7.3.10（`ea5adf2e9e93`）创建独立 WSL ext4 worktree
  `/home/river/op9r/linux` 分支 `op9r-7.3.10`；未改 K40S/Y700 的源码树。
- 首个最小 DTS `kernel/dts/sm8250-oneplus-lemonades.dts` 只启用 UFS、UART、音量键、
  继承帧缓冲。reserved-memory、regulator 约束、GPIO、显示内存范围等来自本机
  exact-605 OTA 的选中 DTB；external step 见文档和 DTS 注释。它**不启用**充电/电量计、
  面板初始化、触控、音频、WiFi/BT、GPU、modem 等高风险/未审驱动。
- 配置 `kernel/configs/lemonades-bringup.config` 基于上游 arm64 defconfig，强制内置
  UFS 主机/PHY、SIMPLEDRM+fbcon、RPMH regulator、pstore 等。初始构建成功后修正了
  `CONFIG_PHY_QCOM_QMP` 仍为 m 导致 UFS PHY 未内置的问题。
- 已写 `scripts/pack_boot_v2.py`：按原厂 boot.img v2 头打包并重算 AOSP image id；
  boot.img 为 v2/4096、kernel_offset `0x8000`、ramdisk_offset `0x1000000`、tags `0x100`、
  dtb_offset `0x1f00000`，与官方 stock 和社区主线资料一致。空 dtbo 为 226 B 单 entry。
- 已写 `scripts/wsl/build-kernel-bringup.sh`、`scripts/wsl/build-initramfs.sh` 与诊断
  `initramfs/bringup-init`（静态 ARM64 BusyBox；仅挂伪文件系统、打印状态、sleep）。

## 真机最小启动试验（失败，尚未进入 Linux）

用户 2026-12-23 通过选项明确授权：“先 `fastboot boot` 做 RAM 试启，必要时写 `boot`+`dtbo`”。

1. **RAM 试启失败**：`fastboot boot boot-lemonades-bringup.img`（16.8 MB，
   SHA-256 `6fd7dcbcb168a2e3da0cd38fff764e00cca8745148af9407575eb5f448722220`）
   返回 `Sending ... OKAY`、`Booting OKAY`，但 36 秒内设备一直为 Fastboot；用户确认屏幕
   始终 FASTBOOT MODE/黑屏。
2. **只写 boot + 空 dtbo 后仍失败**：`fastboot flash boot` 写入上述镜像，`fastboot flash dtbo`
   写入 226 B 空 overlay（SHA-256 `0a0dd764d37c8f7dc68c08f186649e05b2e98dd5e20624a26fdfddce5b71f7cc`），
   均返回 OKAY。`fastboot reboot` 后设备约 9 s 时短暂离开 USB 枚举，约 12 s 又回到
   Fastboot；用户确认屏幕始终仍是 FASTBOOT MODE/黑屏。**没有进入诊断 initramfs。**
3. 纠正 boot header `id`（按 AOSP SHA-1 算法重算）后重新只写 `boot` 再试，仍约 12 s
   回到 Fastboot。停止继续写入，转离线定位。

原始日志：`artifacts/first-mainline-fastboot-boot.log`、`artifacts/first-mainline-flash.log`、
`artifacts/first-mainline-boot-monitor.log` 等。

**当前真实设备状态**：`boot` 是本工程的最小测试镜像、`dtbo` 是 226 B 空 overlay，
设备停在 Fastboot；未写 bootloader、vbmeta、modem、persist、userdata、super 或其它分区。
原厂回滚来自精确 OTA：`downloads/le2100_14.0.0.605/boot.img`（SHA `727b4448...`）与
`downloads/le2100_14.0.0.605/firmware-update/dtbo.img`（SHA `f25c385c...`），可经
`fastboot flash boot/dtbo` 恢复，但尚未自行回滚。若用户要求立即退出试验可随时还原原厂
Android。设备没有解锁丢失，数据本来就已清空。

### 当前失败的诊断假设（待验证）

- 初版 config 沿用 upstream arm64 defconfig 的 `ARM64_VA_BITS=52` +
  `QCOM_TZMEM_MODE_SHMBRIDGE=y`。而官方 9R arm64 defconfig 使用 48-bit VA；K40S 工作配置
  显式用 48-bit VA + `QCOM_TZMEM_MODE_GENERIC`；两个公开的 lemonades 主线实现（Nura 7.4
  DTS 的 Divyam 配置、minhtritt 7.3.5 base.config）也都显式选 48-bit VA 与 generic TZ。
  这些是早期启动/内存布局候选根因，不涉及电池/PMIC 电气写值。
- 第二轮把配置改为 `CONFIG_ARM64_VA_BITS_48=y`、
  `CONFIG_QCOM_TZMEM_MODE_GENERIC=y`、取消 SHMBRIDGE；又把曾误设为模块的
  `CONFIG_QCOM_WDT` 恢复为 `=y`（bootloader 可能留下 APSS watchdog 在跑，不 ping
  会异常复位；两个工作 lemonades 配置也都是 `=y`）。比较 minhtritt release 8 的可用
  boot DTB 还发现其 `qcom,board-id = <8 0>, <0 0>`，我们首版只写了 `<0x10008 0>, <0 0>`；
  已给主线和空 overlay 同时加入 `<QCOM_BOARD_ID_MTP(8) 0>`、`<0x10008 0>`、`<0 0>` 三种
  选择值，`qcom,msm-id` 同时列 rev 0x10000/0x20001（均为 selector，不是电气参数）。
- 按用户后续要求，正式内核树换成**全新独立克隆的上游 v7.3.10 标签**
  (`/home/river/op9r/linux`，自有 `.git`，HEAD 必须为 `ea5adf2e9e93`)，不再使用与 Y700
  共享对象库的旧 worktree。新树只叠加本项目 minimal DTS + 配置；Nura/minhtritt 等没有
  进入基底。第二版（实际为干净树上的第 1 次构建）正在编译。**该修正版尚未刷入，未验证
  是否解决。**
- 仍需排除：DTB 的 `memory` 是否由 ABL 正确填充、empty dtbo/machine-id 选择是否生效、
  simplefb/DRM 是否影响早期启动、内核 cmdline/UFS 依赖，或 LE2100 ABL 的其它限制。
  没有日志前不猜写更多参数。

## 社区直接参考（仅实现线索，不是本机参数权威）

- `divyam234/linux` branch `7.4`，HEAD `2524256956709defc6a8888a268c450ff77eb3dd`；DTS
  commit `8a38884da0ba` 将 Nura Kebab 板适配为 Lemonades，配套
  `divyam234/dotfiles` 的 `hosts/lemonades/`（NixOS phone，实际 desktop session 已换 Denial，
  不是 Phosh；U-Boot 启动，不使用空 dtbo）。它是强的一手使用线索，但很多参数沿用
  8T/Nura baseline，不能直接当 9R 官方参数。
- `minhtritt1996/lemonades-linux` v7.3.5（本工程克隆 HEAD `390516c`）：18 个主线补丁、
  boot.img v2 + 空 dtbo，自称在 9R 上实机运行；但安装说明假设 A/B，与这台 LE2100 冲突，
  证据等级有限；其实现可用于驱动结构和调试参考，硬件参数须改回官方值。
- `soooink/UniXNU-lemonades`（XNU，非 Linux，未上机）、`gmicroul/op9r-ut-research`
  （LE2101 Ubuntu Touch/Halium 笔记，有 A/B 和 fastboot boot 成功的 LE2101 一手日志，
  不能直接推广到无槽位 LE2100）。详见 [references.md](references.md) 和各专项报告。

## 安全状态

- 最高原则已写入 [AGENTS.md](../AGENTS.md) 与 [safety.md](safety.md)；用户再次强调一切
  硬件参数以官方 605 源码/精确 OTA DTB 对齐。
- 已实际写入的仅有 `boot` 与 `dtbo`（均在本轮授权内），未改任何 bootloader、基带、
  校准、userdata、super、vbmeta 分区；没有对 charger/PMIC 电压电流做任何写入。
- 失败后已停止新的刷写；后续每次真机动作均先报告新镜像与原因、取得当次确认、保留回滚。

## 尚未完成

- 让最小内核真正进入 initramfs 的受控验证（当前失败）。
- 显示/触控/USB/音频/WiFi/BT 等驱动的官方参数对齐和实机验证。
- Ubuntu 26.04.1 ARM64 + 最新版 Phosh 的 rootfs/安装产物与实机启动。
- 最终清理、提交、README/AGENTS 更新到最终状态。

## 时间线

- **2026-12-23 傍晚**：核查出官方源码；克隆 UniXNU/UT/Lineage device；README/AGENTS/
  safety/status/references 建立；拉取 exact OTA 的 boot/dtbo 并解析选中 DTB；
  获取 K40S/Y700/online/Nura 报告；构建第一版最小内核/DTB/initramfs/boot.img。
- **2026-12-23 19:00 左右**：发现并更新 official exact-605 提交 `98d452c`/`9f7e396`；
  Fastboot 只读确认 96/24 MiB 分区和无 A/B；经授权 `fastboot boot` 失败，写 boot+dtbo
  后重启仍回 Fastboot，屏幕无 Linux 日志。
- **2026-12-23 19:15**：发现 48-bit VA/generic TZ 差异并重建第二版配置；尚未再次刷写。
