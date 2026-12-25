# #10–#12 SLPI Sensor Core bring-up（2026-12-25 09:50）— 🟡 栈起来了，物理传感器仍无读数

**结论：现在可以启动 SLPI、FastRPC SDSP 与 hexagonrpcd 0.5，registry 传感器可见，
但 libssc `ssccli` 仍报 `No 'accel' sensor available` / `Unable to initialize accelerometer
sensor: UNKNOWN`。因此 #10–#12 仍不能通过；状态从 ⬜ 未开始改为 🟡 部分（仅底层栈）。**

## 1. 内核/DTS（v149；WSL tag `v149-slpi-fastrpc` = `9903669b0`）

在既有无 SLPI 的 v147 内核上新增 1 个提交（同型号参考
`D:/GitHub/op9r-ref-lemonades-linux` 0001/0011/0012 的结构；没有新增电气参数）：

- `&slpi { firmware-name = "qcom/sm8250/slpi/slpi.mdt"; status = "okay"; }`
- 8MiB runtime CMA pool `fastrpc_mem`：`alloc-ranges=<0x80000000 0x78000000>`,
  `alignment=4MiB`, `size=8MiB`, `reusable`（动态分配，无固定 reg）；把它作为
  SDSP 与 CDSP 的 `fastrpc` 节点 `memory-region`（ADSP 继续用原
  `adsp-rpc-remote-heap`）。
- `drivers/misc/fastrpc.c` 应用同型号参考 0012 的 client_id 回归回退：
  不应用时 hexagonrpcd 0.5 一启动就 `Unsupported handle: 4294967295` 并退出；
  应用后 daemon 持续 active。
- 新 boot 候选 `artifacts/bringup-v149/boot-v149-slpi-fastrpc.img`：
  SHA-256 `951b4ab9a87eb5edd8921f9bd8e66ccdf6cd00dc0342de3758575b2edece6c8b`，
  28,508,160 B；DTB SHA-256 `657c9acabe8ab6fe4d22234b932820f3af6070668beedd2be016077ad76ae254`
  （173,300 B），kernel gz 与 initramfs-v45 与 v148 完全相同；cmdline 相同。
  已获用户当次授权写 `/dev/sde11`（写前 `dc831c…` 回读、写后 `951b4a…` 回读一致）。
  **回滚 `/root/boot-v148-static-init.img`（`dc831c…`）仍可用。**
- 首次 v149 启动时 `slpi` 在 rootfs 挂载前 probe，`request_firmware(...slpi.mdt)`
  返回 -ENOENT；rootfs 的 `/usr/lib/firmware/qcom/sm8250/slpi/` 已有 24 个
  `slpi.*` 文件（8.1MB，来自只读 `/dev/sde4` modem 分区 image；未写 modem）。
  因此增加 rootfs 的 `op9r-slpi-rebind.timer`（OnBootSec=2s）→ 执行
  `/usr/local/sbin/op9r-slpi-rebind.sh`：unbind/rebind `5c00000.remoteproc`，
  等 4s，再 modprobe fastrpc。v149 重新启动后 dmesg 显示 SLPI
  `remote processor slpi is now up`（5.34s），`/dev/fastrpc-sdsp` 出现。
  之后 `op9r-hexagonrpcd-launch.timer`（OnBootSec=9s）启动 hexagonrpcd。
- **启动时间回归的教训**：一开始把 rebind 设为 `WantedBy=multi-user.target` 的
  5.2s oneshot，并直接 enable hexagonrpcd.service，graphical.target 被拖到
  **9.1–10.9s**（critical-chain: graphical→hexagonrpcd→op9r-slpi-rebind）。改成
  两个 timer、不再 enable hexagonrpcd.service 后，critical-chain 的
  graphical.target 回到 **3.222s**；`systemd-analyze time` 仍打印
  1.792s+7.142s=8.934s（包含了 timer 的启动任务，待确认统计口径）。不要再把
  这两个服务作为 multi-user 的 Wants；否则启动优化会被抵消。

## 2. 用户态（rootfs 上已安装；未提交二进制）

- `hexagonrpcd 0.4.0`（Ubuntu）不支持 registry 写入/虚拟目录；改从
  `D:/GitHub/y700-ref-shio-ubuntu/platform/sources/hexagonrpc` 的 0.5.0 源码包
  在设备本机编译，应用 7 个 Shio/armada 补丁（sns_registry、listener、static pd、
  writable hexagonfs、writable registry、large callbacks、enumerate virtual dirs）。
  安装到 `/usr/local/bin/hexagonrpcd` 和 `/usr/local/lib/aarch64-linux-gnu/libhexagonrpc.so.0.5`。
  另在 `rpcd_builder.c` 加了一个 `/odm` 虚拟目录（映射到 prefix/odm/），使 DSP 能
  看到 OnePlus 的 `/odm/etc/sensor/config`；这是本地补丁（未入 patch 集）。
- Ubuntu 包额外安装：`libssc2 0.4.4-2`、`libssc-bin`、
  `libhexagonrpc0.4 0.4.0-1`。`ssccli` 来自 libssc-bin；`iio-sensor-proxy 3.9-1ubuntu1`
  已装但无 IIO 设备。
- 服务 drop-in：`/etc/systemd/system/hexagonrpcd.service.d/override.conf`：
  ```
  ExecStart=/usr/local/bin/hexagonrpcd -f /dev/fastrpc-sdsp -d sdsp -s \
      -R /usr/share/qcom/sm8250/OnePlus/lemonades
  ReadWritePaths=/var/lib/hexagonrpcd /usr/share/qcom/.../sensors /usr/share/qcom/.../odm
  Restart=always
  ```
  hexagonrpcd.service 由 `op9r-hexagonrpcd-launch.timer` 启动；service 本体 disabled，
  timer enabled。`op9r-slpi-rebind.timer` 也 enabled。
- 文件树 `/usr/share/qcom/sm8250/OnePlus/lemonades/`：
  - `sensors/config/` 84 个来自本机 vendor 的 JSON；
  - `sensors/sns_reg.conf` ← vendor `etc/sensors/sns_reg_config`；
  - `/odm` 的 15 个文件（含 14 个 `sensor_config.json` 配置 + `sensor_config.json`）
    复制到 prefix/odm；rootfs 另外也创建了 `/odm/etc/sensor` 同内容。
  - `socinfo/{soc_id=356,hw_platform=MTP,platform_version=65536,platform_subtype=0,platform_subtype_id=0,revision=0}`
    （本机没有 `/sys/devices/soc0`，由我们按 SM8250 证据补全；需要继续验证）。
  - `sensors/registry/registry -> /var/lib/hexagonrpcd/registry`（505 条目，从只读
    persist `/dev/sda2/sensors/registry` 复制；未写 persist），
    `sensors/sns_reg_version -> /var/lib/hexagonrpcd/sns_reg_version`。
  - 状态目录与 prefix/sensors 都 chown fastrpc；加 `ReadWritePaths` 后 registry
    rename 权限错误消失。
- 当前 `hexagonrpcd` active、SLPI running、`/dev/fastrpc-sdsp` 存在。
  `ssccli -v --sensor accelerometer`：registry 传感器 `available`，但 discovery
  后明确 **`No 'accel' sensor available`**，最后 `Unable to initialize accelerometer
  sensor: UNKNOWN`；light 同样。`/sys/bus/iio/devices` 无传感器。
- hexagonrpcd 日志仍有缺少项的警告（可能是可选库，但尚未排除与无 accel 有关）：
  `sns_bring_to_ear.so`、`wigig_sensing.so`、`oemconfig.so`、
  `/mnt/vendor/persist/engineermode/cali_coe`。`sensors/config` 的扫描路径
  /odm、/vendor 都已被它打开（之前 `/odm/etc/sensor/config` 不存在的错误已消失）；
  registry 的 write/rename 权限错误也已消失。
- 下一步：判断为何 sensor registry 的 discovery 没看到 accel；可能是 socinfo
  值/ODM 配置过滤、缺少 vendor 动态库、sensor registry 条目兼容性或 libssc/SLPI
  firmware 版本。参考同型号 `op9r-ref-lemonades-linux` 也只到 SLPI registry 工作、
  ssccli 没有 accel/gyro，没有可抄的完成方案。

## 3. GDM greeter 自动 suspend 导致 WiFi 断线（同时发现并修复）

用户观察到“WiFi 掉线且未自动重连”。原因不是 ath11k 崩：09:39:23 的日志显示
**gsd-power（PID 1261，GDM greeter 的 user@60578.service）调用 logind suspend**，
随后 `PM: suspend entry (s2idle)`；NetworkManager 进入 ASLEEP 并断开 WiFi。当前
river 会话的 `sleep-inactive-*-type=nothing` 只对 river 生效，GDM greeter 自己的
dconf 默认仍会 20 分钟后 suspend。修复：
- 新增 `/usr/share/gdm/dconf/99-op9r-no-autosuspend`（power: sleep-inactive-*-timeout=0,
  sleep-inactive-*-type=nothing, power-button-action=nothing），运行
  `/usr/share/gdm/generate-config` 重新编译 `/var/lib/gdm3/greeter-dconf-defaults`。
- 需要再等 >20min/或在 greeter 下实测确认不会自动 suspend；**尚未走完时间验证**。
- 这也是 #13/#15 “手动触发、不自动 suspend”的一个新场景：登录后的 river 已经
  正确，GDM 登录屏此前漏掉；不要把它当 WiFi 驱动问题。

## 4. 仍未完成

`#10/#11/#12` 仍 🟡 部分/阻塞：SLPI、fastrpc、hexagonrpcd、registry、config
都起来了，但 `ssccli` 看不到加速度计/光传感器，无 IIO 设备、无读数、无自动旋转。
不得把“栈已启动”写成“传感器功能通过”。


## 5. 09:58 verbose hexagonrpcd 检查：文件都送达 DSP，仍无 accel

临时用 `-Dhexagonrpcd_verbose=true` 重建/重启 hexagonrpcd 并重启 SLPI，然后
`ssccli -v --sensor accelerometer`。日志确认（不是“路径没送到”）：

- 打开 `/vendor/etc/sensors/config` 并逐个读 84 个 JSON（成功，`openat -> 4`）；
- 打开 `/odm/etc/sensor/config` 并逐个读 14 个 JSON（成功，`openat -> 4`）；
- 读 `/sys/devices/soc0/{soc_id,hw_platform,platform_version,platform_subtype,
  platform_subtype_id,revision}`、`/vendor/etc/sensors/sns_reg_config`、505 条
  registry（`opendir`/`readdir` 成功），并在失败尝试后能看到 temp.json `write` 成功；
  此时不再有之前的 `Could not read from directory` / rename 权限错误；
- 仍只有 `sns_bring_to_ear.so`、`wigig_sensing.so`、`oemconfig.so`、
  `/mnt/vendor/persist/engineermode/cali_coe` 的 open ENOENT。
- 又试了 socinfo 值去掉换行（soc_id=356、hw_platform=MTP 等）以及 hw_platform
  临时设为 QRD 后重启 SLPI：ssccli 仍 `No accel sensor available`/UNKNOWN。已恢复
  `356
`、`MTP
`、65536 等原值，并把 hexagonrpcd 恢复为非 verbose release 构建
  （active，SLPI running）。

结论：现在不是缺 sensor config 路径；DSP 读到了配置但 sensor discovery 仍未出现物理
accel/light。下一步需要更多证据：配置过滤结果、SSC sensor registry 条目格式/
初始化失败点，或动态库缺项是否参与 sensor driver probe。


## 6. 10:26 元宝联网调研 + 空 registry A/B（无效，已恢复 505 条）

Browser MCP 恢复后读到元宝搜索结果（24 条来源）：

- 没有找到 9R/9RT/8T/kona 在 Linux 下用 ssccli 看到 accel 的公开成功案例，也没有
  SM8250 上已公开验证的 no-TZ Iris SID。Y700 那条 `qcom,non-secure-domain` 是
  **Y700 四代 SM8750**（TB322FC），不是 SM8250 的 Y700，和 9R sdsp 无关。
- 最近邻的实机成功是 SM8150（OnePlus 7T Pro/Redmi K20 Pro）的一行补丁
  `misc: fastrpc: Fix SMMU context fault on sensors PD`（LKML v2:
  https://lkml.iu.edu/2610.0/05977.html ；patch https://lkml.iu.edu/2610.0/05978.html ）：
  `if (ctx->fl->sctx->sid)` 改为 `... && ctx->fl->pd != SENSORS_PD`，让 sensors PD
  用 remote heap。我们当前 dmesg 没有看到 `arm-smmu Unhandled context fault` 或
  `sensor_process crash`，所以这是待验证线索，本轮没有给 fastrpc 打这个补丁。
- 元宝提示一个设备特定反例：HUAWEI gaokun3 的
  `device/huawei/gaokun3/etc/hexagonrpcd-empty-registry` 说 registry 要 0 字节空文件，
  预生成 142 条反而使 accel 全失效；但 gaokun3 的 `sns_reg.conf` 是 ~400B version=1
  的文本而我们的 vendor `sns_reg.conf` 是 589B version=10；这是设备相关，不能直接套用。
- 按元宝建议做了最小 A/B（只动一个变量）：
  1. `systemctl stop hexagonrpcd.service op9r-hexagonrpcd-launch.timer`
  2. 把 `/var/lib/hexagonrpcd/registry`（505 条）移为 `registry.505bak`，新建空的
     fastrpc 所有 755 目录；
  3. `systemctl start hexagonrpcd.service`，等 **53 秒**；
  4. 目录仍 `files=0`，`ssccli --sensor accelerometer --timeout 10` 仍
     `Unable to initialize accelerometer sensor: UNKNOWN`。
- 已恢复原 505 条 registry 目录（`entries=505`）、重启 hexagonrpcd 和 launch timer；
  `hex=active`、`slpi=running`、failed=0；`ssccli` 仍 UNKNOWN。未改 `sns_reg_version`，
  未做“registry 0 字节普通文件”方案（元宝明确说对目录/可写 registry 设备风险更高）。
- 下一步若继续：先检查 fastrpc SMMU/sensor_process 日志是否出现，再考虑那 1 行
  fastrpc sensors-PD 补丁；或需要 9R 的 SSC 初始化 trace。


## 7. 10:27–10:34 `misc: fastrpc: Fix SMMU context fault on sensors PD` 一行补丁试验导致 bootloop，已恢复 v149

- 元宝找到的 LKML v2 补丁（https://lkml.iu.edu/2610.0/05978.html）：
  `if (ctx->fl->sctx->sid)` → `if (ctx->fl->sctx->sid && ctx->fl->pd != SENSORS_PD)`，
  让 sensors PD 使用 remote heap。我们 dmesg 没有 SMMU fault/sensor_process crash，
  但作为低风险单变量试验仍构建了 `fastrpc.ko`（`artifacts/venus-test/fastrpc-sensorspd.ko`）。
- 在 v149 + SLPI running 状态替换 `fastrpc.ko`、stop hexagonrpcd → `modprobe -r fastrpc`
  → 加载新模块 → 重启 hexagonrpcd。旧 `fastrpc.ko` 已应用的 client_id 回退保留。
- 之后 SSH 无响应，用户确认**手机循环重启**并手动进入 fastboot。没有拿到 panic 日志；
  时间上高度相关，但因果只能说到“疑似该 one-line 改变触发 SLPI sensors-PD
  fastrpc 路径的 bootloop”。
- 恢复过程（用户当次授权）：
  1. fastboot `flash boot artifacts/bringup-v148/boot-v148-static-init.img`（SHA
     `dc831c…`，28,508,160 B）→ 重启成功进入 v148；v148 DTB 关闭 SLPI，不进入新
     sensors-PD 路径。
  2. 发现 `/root/fastrpc.ko.before-sensorspd` 备份是 0 字节（cp -n 失误；备份前应
     使用 `cp` 并检查大小/hash）——立即用 ignored artifact
     `artifacts/venus-test/fastrpc-revert-clientid.ko`（262,128 B，正确内容）恢复
     `/lib/modules/7.3.10-lemonades-bringup/kernel/drivers/misc/fastrpc.ko`；
     `depmod` 成功，复制 `/root/fastrpc.ko.good` 做备份。禁止再使用空备份。
  3. 在 v148 上禁用 `op9r-slpi-rebind.timer`、`op9r-hexagonrpcd-launch.timer`、
     `hexagonrpcd.service`，重启 v148 两次均稳定（boot `2f78b2af…`，failed 0），
     证明 rootfs 模块已恢复原版。
  4. 再获用户授权后，在 SSH 上 re-enable 两个 timer；核对 `/dev/sde11` 当前为
     v148 `dc831c…`、设备 `/root/boot-v149-slpi-fastrpc.img` 的 SHA 为 `951b4a…`；
     `dd if=/root/boot-v149-slpi-fastrpc.img of=/dev/sde11 bs=4096 count=6960
     conv=fsync`，回读 `951b4a…`，reboot。
  5. 当前已回到 **v149**：boot_id `b82269fd…`、systemd running、failed 0、
     SLPI running、hexagonrpcd active、两个 timer active、`/dev/fastrpc-sdsp`
     存在；video-codec disabled、无 Venus/Iris 模块加载；`ssccli` 仍
     `Unable to initialize accelerometer sensor: UNKNOWN`（与实验前同）。
- WSL 源码已 `git checkout -- drivers/misc/fastrpc.c` 回 `9903669b0` clean；失败
  一行 diff 在 ignored `artifacts/venus-test/fastrpc-sensorspd-attempt.patch`。
  此补丁不得在缺少 SMMU fault 日志时再次带进 v149 启动；后续如再试，只可在
  **不启用 SLPI 或可远程恢复**的条件下做。


## 8. 11:04 复制 OnePlus 8 Pro（Nura mainline）传感器栈步骤 —— 仍无 accel

参考 `darknagel/oneplus-instantnoodlep-nura-unofficial` 的 `sensors/setup-sensors.sh`：
- 从 `/dev/sde9`（dsp 分区）只读复制 9 个 `sdsp` 文件到 prefix/dsp/sdsp（先前缺失
  `sns_bring_to_ear.so`/`wigig_sensing.so` 已出现；没有写 dsp）。
- 合并 9R 的 vendor/ODM config 到 prefix/sensors/config（也同步 prefix/odm），删除
  `kona_amd_sw_disabled.json`，加 `mainline_amd_sw_enabled.json`（hw MTP/soc 356，
  sns_amd enabled=1）；socinfo 按 8 Pro 脚本改成 hw=MTP、platform_subtype=Unknown、
  subtype_id=0、platform_version=65536、revision=2.1、soc_id=356。
- 安装 libjson-c-dev 并构建编译 `sscregistrygen`，按 8 Pro 方法用 vendor+ODM config
  生成 registry（575 entries），替换先前从 persist 复制的 505 条；`sns_reg_version`
  改成 `10
`（之前 persist 文件是 `version=10 `）。备份原 prefix+state 在设备
  `/root/op9r-sensors-before-8pro.tar.gz`，旧 registry 移为 `.505bak-8pro`。
- 重启 SLPI/hexagonrpcd 后仍 `Unable to initialize accelerometer sensor: UNKNOWN`；
  再完整 reboot（boot_id `6fe04ca7…`，failed 0，hex active，SLPI running，575 entries）
  仍一样。v150 视频在这之后仍 boot 正常。
- **#10–#12 仍 🟡 部分，未通过**；新配置留在 rootfs 便于继续（可从备份回滚）。


## 9. 11:06 下一关键缺口：OnePlus sensor-devinfo / SMEM sensor item 驱动

对照 OnePlus 8 Pro Nura 的 kernel patches（克隆在 ignored `artifacts/o8pro-nura`）：

- 其传感器能工作，除了用户的 `dsp` 分区 sdsp 库、vendor/ODM config、sscregistrygen
  registry 外，还需要 **`drivers/soc/qcom/oneplus-sensor-devinfo.c`**（patches 0006/0007
  + 0046 + 0049 legacy SMEM layout + 0061/0062 layout from item size + 0116/0243）。
  该驱动读取/生成 SMEM item 130 sensor list；缺它时 SLPI firmware 找不到
  physical sensor 列表（8 Pro 文档明确写 “without patch 0049 ... accelerometer
  is unavailable”）。
- 9R 主线的 `arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dts` 及我们的内核
  **没有 `oneplus,sensor-devinfo` 兼容的驱动/节点**（grep 无结果；官方 4.19 DT 的
  `oplus_sensor` 是 Android devinfo，不是 upstream `oneplus-sensor-devinfo`）。
  这可以解释为什么 SLPI、registry、config 都起来但 ssccli 只看到 registry sensor。
- 下一步应移植 8 Pro 的 oneplus-sensor-devinfo 驱动 + 绑定 + 基于 9R 原厂
  `oplus_sensor` 节点数据填 DTS，然后 reboot 检查 dmesg 是否解析 SMEM item 130 /
  `unexpected SMEM item size`。当前尚未实现，未知需不需要额外 patch。


## 10. 11:12 v152：移植 OnePlus sensor-devinfo 后加速度计/陀螺仪终于有数据

- 从 `artifacts/o8pro-nura`（OnePlus 8 Pro Nura 主line项目）移植：
  - `oneplus,sensor-devinfo.yaml` binding
  - `drivers/soc/qcom/oneplus-sensor-devinfo.c` + Kconfig/Makefile
  - 0046 / 0049 legacy 4684-byte SMEM layout / 0061 size-driven 2-chip/3-chip layout 补丁
  - 用 9R 官方 20828 `kona-20828-sensor.dtsi` 的 `oplus_sensor` 节点数据生成
    `sensor-devinfo` DTS（compatible 改为 `oneplus,sensor-devinfo`），并
    `CONFIG_QCOM_ONEPLUS_SENSOR_DEVINFO=y`（SMEM=y）。
  - 保留 v150 `&venus` 启用/正确 pil-squasher 固件。
- **v152 boot** `artifacts/bringup-v152/boot-v152-sensor-devinfo.img`，28,508,160 B，
  SHA-256 `36e845fb977d81acd098af6afe617b64ec6ca0efafc226fe0cb17817f0a8f44a`，
  kernel gz 18,570,052 B、DTB 175,477 B（含 sensor-devinfo 节点与 &venus），
  initramfs-v45 不变。按用户授权写 `/dev/sde11` 并回读一致，重启成功
  （boot `fe2eaa67…`）。
- 结果：systemd running、failed 0、hexagonrpcd active、SLPI running、
  v4l2-ctl 仍识别 iris_driver（v150 视频能力保留）。
  - `ssccli --sensor accelerometer --timeout 8` 返回 live 三轴数据，例如
    `Accelerometer sensor measurement: X=8.644890 Y=-0.058188 Z=4.672664 m/s²`，
    rc=0（多次采样）。
  - `ssccli --sensor gyroscope --timeout 5` 返回 live 三轴角速度
    `X=0.000573 Y=0.009649 Z=0.002745 m/s`，rc=0。
    → **#10/#11 的硬件传感链路终于有数据**。
  - `ssccli --sensor light` 仍 `Unable to initialize light sensor: UNKNOWN`；
    `iio-sensor-proxy 3.9`（Ubuntu 包）一启动即 `No sensors or missing kernel drivers
    for the sensors. Exiting`，D-Bus 也没有 net.hadess.SensorProxy（说明包可能没有 SSC
    backend；GNOME 自动旋转尚未验证）。所以 #10/#11 的「GNOME 自动旋转」验收仍需
    iio-sensor-proxy/libssc 构建，当前只确认了 ssccli 读数值；标为部分进展不冒充全部通过。
- WSL commit `1df025d075cca3fdb30f3340dd637d8822bbb7f4`，tag `v152-sensor-devinfo`，
  patches `patches/v152-sensor-devinfo.patch` + full 刷新。回滚仍 v150/v149。


## 11. 11:14 自建 iio-sensor-proxy 3.9 SSC + Y700 udev 规则：D-Bus accelerometer/proximity 为真

- Ubuntu 包 `iio-sensor-proxy 3.9` 启动即 `No sensors or missing kernel drivers`（未开 SSC）。
  从 Y700 参考源 `iio-sensor-proxy-3.9.tar.gz` 在设备本地用 meson 重建
  `-Dssc-support=enabled -Dsystemdsystemunitdir=/usr/lib/systemd/system --prefix=/usr
  --libexecdir=libexec --sysconfdir=/etc`，并应用 8 Pro 的 claim patch **及** Y700
  `0001-claim-before-driver.patch`（两者都打上）；安装到 `/usr/libexec/iio-sensor-proxy`。
  旧二进制备份 `/root/iio-sensor-proxy.orig`。
- 仍然 `HasAccelerometer=false`、No accelerometer，但同时 compass 有 heading（说明 SSC 库工作）。
  查 `drv-ssc-accel.c` 发现 discovery **依赖 udev 规则** `IIO_SENSOR_PROXY_TYPE`：
  安装 Y700 `rootfs/sensors/60-iio-sensor-proxy.rules` 到
  `/etc/udev/rules.d/60-iio-sensor-proxy.rules`（含
  `SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp*", ENV{IIO_SENSOR_PROXY_TYPE}+="ssc-accel
  ssc-proximity ssc-light ssc-compass"`），`udevadm control --reload-rules` +
  `udevadm trigger /sys/class/misc/fastrpc-sdsp`，重启 iio-sensor-proxy。
- 结果：`busctl ... HasAccelerometer` → **true**；`monitor-sensor` 输出
  `Has accelerometer`、`Accelerometer orientation changed: left-up`、
  `Tilt changed: tilted-up`、`Has proximity sensor`、`Has compass`（heading 连续）。
  `ssccli --sensor light` 仍 UNKNOWN（libssc 查 `ambient_light` 返回
  `No 'ambient_light' sensor available`）；`HasAmbientLight` 仍 false → #12 光感仍阻塞。
- 至此 #10 的加速度硬件/D-Bus 读数、#11 陀螺仪读数（ssccli）已经工作；GNOME 自动旋转
  完整验收（需用户登录/设置）与 #12 光感未完成。当前 13 项完成 / 3 项部分（#10–#12）。


- 为断电后仍生效：给 `iio-sensor-proxy.service` 建 drop-in（`Restart=always`、`RestartSec=3`、`StartLimitIntervalSec=0`、`After=op9r-slpi-rebind.service`）并在 multi-user.target.wants 建立软链接。再次重启后 boot `86208ed5…`，iio=active、hex=active、slpi=running、failed=0、`HasAccelerometer=true`；`HasAmbientLight=false` 仍 #12 未解。


## 12. 12:36 重力方向上下反了 → 加 180° mount matrix；光感继续排查（soc_id 400 试验无果，已回退）

- 用户实测自动旋转：四个方向都**上下反了**。已给 iio-sensor-proxy 3.9 源码打上 Y700 的
  `0002-ssc-accel-180-mount-matrix.patch`（SSC firmware 全零矩阵→identity 时改成
  180°），`ninja install` 并重启 iio-sensor-proxy（active）。源码在
  `/root/iio-sensor-proxy-3.9`，备份/构建 patch 在 ignored artifacts。需要用户重新转动
  设备确认方向。
- 光感：`ssccli -v --sensor light` 实际查 `ambient_light`，356 registry 中有
  `default_sensors.ambient_light`（575 条目）但无 `stk3a5x_0.ambient_light`。
  发现 vendor `stk3x5x_0.json` 的 config.soc_id 仅列 `400`。将状态 + 临时 config 改为
  soc_id=400 并用 sscregistrygen 重生成（181 条，出现 `stk3a5x_0.ambient_light`），
  light 仍 UNKNOWN；再给 `kona_default_sensors.json` 同时加 400（221 条，同时有
  default+stk3a5x ambient_light）仍 UNKNOWN。已回退 soc_id=356 与原 575 条 registry
  备份，accel 仍 live、iio HasAccelerometer=true、light 仍 UNKNOWN。
- 元宝调研结论：registry 有条目 ≠ DSP 发布 SUID；高概率是 SLPI 内 STK3A5X provider
  没 probe/未发布实例（可能与 DSP-side bus/instance/IRQ、固件是否含驱动或配置匹配
  有关），不是 iio-sensor-proxy/udev 的问题（ssccli 直接失败）。下一步应对
  slpi.mbn 做 strings/反汇编或找真正 DSP probe 日志，不是继续改 DTS/iio。


- 12:39 用 `strings` 扫 9R 的 `/usr/lib/firmware/qcom/sm8250/slpi/slpi.b*`：确认固件里
  有 `alsps_stk3a5x_island.c`、`stk33502`、`stk32600`、`ambient_light` 等字符串，
  说明 **SLPI firmware 确实包含 STK3A5X/ALS 驱动代码**，不是完全缺驱动。问题更像
  该 provider 未 probe/未发布 SUID，或缺少正确的 config/board property/DSP 日志。


## 13. 13:37 原生旋转广播补丁 + 光感找到真正 sensor：TCS3408 `ambient_light_rear`

- 原生旋转：此前只打了 180° matrix 和 claim patch，**缺 Y700 的 0003 broadcast-presence
  与 0005 broadcast-orientation**；导致 Mutter 拿不到/收不到 orientation 变化，
  所以 user 反馈“各方向都不动”。已 apply 两个 patch 到 iio-sensor-proxy 3.9，
  ninja install、restart iio（active）。现在 HasAccelerometer=true，等待用户再转手机
  确认方向（180° matrix 保留，预计可修正之前上下颠倒）。
- 光感：用一个 generic libssc 小测试查询不同 data type，发现
  `ambient_light_rear` 可创建 `name=tcs3408` 的 SSCSensor，而 `ambient_light` 不存在。
  9R 实际光感是 TCS3408 的 **rear ambient light**，不是 STK33502 的 ambient_light。
- 从 Y700 ref 的 libssc-0.4.4 源码，把 `src/libssc-sensor-light.c` 中
  `SSC_SENSOR_DATA_TYPE, "ambient_light"` 改为 `"ambient_light_rear"`，在设备本地
  meson build/install libssc（先装 protobuf-compiler/protobuf-c-compiler；旧 libssc.so.2*
  已备份 /root/）。重启后：
  - `ssccli --sensor light --timeout 8` → `Light sensor measurement: 0.000000 Lux` rc=0
  - `busctl ... HasAmbientLight` → **true**；HasAccelerometer=true、HasProximity=true、
    HasAccelerometer=true；iio active、hex active、slpi running、failed=0。
  - 读数目前 0.0 Lux（可能环境暗/需遮挡曝光验证）；至少物理 light provider 已发布。
- **待办**：用户确认旋转方向；确认光感数值随光照变化；确保 GNOME `ambient-enabled`
  在登录会话里为 false（用户要求先不自动调背光；重启后无 river dconf 目录时设置失败，
  需要在会话里设置或由 power-policy autostart 写入）。


- 13:41 已将 `gsettings set org.gnome.settings-daemon.plugins.power ambient-enabled false` 追加到 `/usr/lib/op9r/op9r-power-policy.sh`（每次 river 登录 autostart 时执行，备份 `.bak-ambient`），确保光感工作后不会自动改背光。当前 GDM 尚未登录 river，自动亮度关闭要在下次登录后生效。


## 14. 13:56 鼠标电脑模式自动旋转：补 PanelOrientationManaged=false 时的 helper

- 查清鼠标接入时 GNOME Mutter 的 `PanelOrientationManaged=false`（蓝牙/USB 鼠标造成
  touch-mode=false）；此时 orientation-lock 开关只存设置值，Mutter 不消费，所以不旋转。
  Y700 最终仓库文档也确认鼠标连接时原生旋转停止，其旋转 app 只是状态/开关窗口，不强制转向。
- 为满足 9R 的鼠标模式需求，从 Y700 已删除的 `y700-autorotate.py`（commit eb6a849^）
  改编 `/usr/local/bin/op9r-autorotate.py`：claim iio accelerometer，仅在
  `PanelOrientationManaged=false` 且 orientation-lock=false 时用
  `org.gnome.Mutter.DisplayConfig.ApplyMonitorsConfig` 把 DSI-1 transform 设为
  normal→0 / left-up→1 / bottom-up→2 / right-up→3；`PanelOrientationManaged=true` 时
  完全让位 GNOME 原生旋转；尊重 orientation-lock；不移除内屏/不改背光。
- `/etc/xdg/autostart/op9r-autorotate.desktop`（NoDisplay，GNOME only）下次登录自动起；
  当前 river 会话用 `systemd-run --user --unit=op9r-autorotate` 启动，日志
  `claimed accelerometer` / `orientation=normal -> transform=0`，active。
- 之前误以为 GTK 旋转窗口闪退，已把它改成不驻窗 toggle；现确认用户说的闪退是
  GNOME 应用列表（app grid）在转屏时关闭，与旋转 app 无关，已把 .desktop `Exec` 恢复为
  `/usr/local/bin/op9r-rotate-app`（GUI 状态窗）。
- GNOME 转屏时 app grid 关闭是 Shell 对 monitor transform 变化退出 overview 的行为；
  log 中还有 gnome-shell brightnessManager `Argument string may not be null` JS ERROR
  （_saveBrightness→MonitorId.toTuple，转屏时），不是 op9r-rotate-app 崩溃。
