# OnePlus 9R（lemonades）Linux 主线移植

**OnePlus 9R / `lemonades`（国行 LE2100，SM8250-AC / Snapdragon 870）** 从 Android 带到
主线 Linux，再接上 Ubuntu ARM64 与 GNOME 51 / GDM Wayland 桌面。

> **最高原则：绝不能把硬件搞坏。** 任何电压、电流、充电档位、时钟/PLL、GPIO、上电/复位
> 时序、PDO、VBUS、背光或校准参数，必须逐项由本机原厂 DTBO/固件/官方源码证据核对，
> 不得从其它 SM8250 机型照抄。未核对清楚就保持 disabled / bootloader 原态。
> 详见 [docs/safety.md](docs/safety.md) 与 [AGENTS.md](AGENTS.md)。

## 当前状态（v116，2026-12-24）

实机为 **Ubuntu 26.10 (stonking) + GNOME Shell 51 / GDM Wayland**（Phosh 包/用户/会话/
遗留 unit 与脚本均已清理）。GDM **自动登录已关闭**
（`/etc/gdm3/custom.conf` 的 `AutomaticLoginEnable=false`），需要
手动登录；这既让 Chrome 能解锁 keyring，也避免自动登录路径的冷启动显示问题。

- **内核**：Linux `7.3.10-lemonades-bringup`，**v116**。
- **v116 boot**：SHA-256 `eed28a0fde7b7737007fdec7540799a42e0f6f69977cc3499fff4bea2e36a852`
  （29,274,112 B），写在 `/dev/sde11`；Image
  `28a6202fe0b97f97d26d4f43904fac3f4844047024cb2387cdddf7be9f6640d9`，DTB
  `a2067c8b58aa2d51b46a7db7d3f6005fce263985ee81e186132a2eb1a6f4b962`。
- **内核源码**：独立 WSL 树 `/home/river/op9r/linux`，分支 `op9r-7.3.10`，基底
  Linux v7.3.10 `ea5adf2e9e93`，32 个提交，HEAD **`496778648`**，标签
  **`v116-baseline`**，工作树已清理。完整补丁见
  [patches/op9r-7.3.10-bringup-full.patch](patches/op9r-7.3.10-bringup-full.patch)。

### 实机验证的功能

| 功能 | 状态 |
| --- | --- |
| 内屏 / 触摸 | MSM DRM + DSI AMB655X（1080x2400，120Hz），S3908 触摸；Phosh 时代已实机确认 |
| **USB‑C DP Alt Mode** | **4K60**（3840x2160@60、HBR2 540000、4 lanes、533.28MHz、bpp30），ViewSonic VG2781-4K；同一会话同时充电 |
| **GNOME 51 / GDM** | Wayland；冷启动接外屏、手动登录、内外屏与 dock 正常；登录后 `Page flip failed` 为 0 |
| **GPU** | Adreno 650 / Turnip Vulkan，`vulkaninfo` GPU0 = Turnip Adreno (TM) 650 |
| **Wi‑Fi / 蓝牙** | QCA6390：ath11k `wlp1s0` 自动连接、QCA UART 蓝牙 `hci0`；DT `local-mac-address` 固定 WiFi MAC |
| **电量计 / 充电** | BQ27541 + MP2650；`CHG_EN` 只在 TCPM 报告电源 sink（`ONLINE`）时允许，DP 的 host+sink 可充电，OTG host+source 仍禁止；不写 float 电压 |
| **PD** | 标准固定 PDO 自动协商：**5V/3A=15W** 与 **9V/3A=27W**。9V/3A+4K60 已验证；但 4K60 外屏+内屏同时开启时，27W 预算可被系统吃满，BQ 在充/放间摆动，不能称稳定净充 |
| **非 PD 5V** | v116 按原厂 605 normal 值：**输入 2A / 电池快充 1.1A**，按 TCPM 的 `CURRENT_MAX` 钳制；**物理非 PD 充电器本轮未实插** |
| 音频 | v57 起就在 v110/v116 镜像中、并已提交到源码的 LPASS/QDSP6、SoundWire WCD938x、TFA987x 工作；声卡 `SM8250OnePlus9R` 存在。本轮 PD/DP 验证未重做音频回归 |

### 12V/2.25A 的结论（重要）

原厂 605 的 `qcom,default-sink-caps` 包含 `5V/3A、9V/3A、12V/2.25A`，但当前 **9R 不公告
12V/2.25A**：

- v112（仅加 `12V/2.25A`）实测：TCPM 请求 PDO2 12V，Accept 后约 49ms `VBUS off`，
  `SNK_READY` 为 0；v113 的 4ms 内 500mA standby 限流和 v114 的 `CHG_EN=0` 都救不回来。
- v115 在失败时读 PM8150B `TYPEC_MISC_STATUS`：出现 `VBUS_ERROR=1`
  （`hw_misc=b9`）然后 `VBUS_DETECT=0`（`c1`）。这是 PM8150B Type‑C 硬件 VBUS
  错误/过压类状态，不是 Linux PDO 选择策略。精确到“PMIC 自身 OVP 阈值”还是
  “9R 输入瞬态触发显示器源保护”还缺原理图/波形；但 9R 侧硬件错误已足以决定不公告 12V。
- **同一台显示器在 Y700 上 12V/2.25A 正常**；因此不是显示器不支持 12V，也不是
  Linux 没发标准请求。原厂 9R 充电策略同样只请求 5V/9V，没有 12V 调用路径。
- 因此 27W 走 **9V/3A**（自动选择），15W 走 **5V/3A**；继续公告 12V 会让 TCPM
  优先选 PDO2，反而导致 27W 与 4K60 都失效。

### 已修复的经验点

- **GNOME 冷启动黑屏**：外屏开机前就接着时，Mutter 51 会第一笔提交直接更换仍活跃的
  primary plane 所属 CRTC，DRM core 报 `switching CRTC directly`，`Page flip` 持续
  `EINVAL`。已本地安装从 Ubuntu 源码 + 上游 Mutter MR !5055 构建的
  **`libmutter-51-0 51.0-1ubuntu3+op9r1`**，并关闭 GDM 自动登录；详见
  [docs/gnome-coldboot-plane-ownership.md](docs/gnome-coldboot-plane-ownership.md)。
- **host+sink 不充电**：DP Alt Mode 的数据角色是 host，旧门控要求
  `USB_ROLE_DEVICE` 会把 `CHG_EN` 关掉；v111 改为使用 TCPM 的 `ONLINE`（power sink）。
- **PD 过渡限流**：TCPM 在 Accept 后把 `CURRENT_MAX` 降为 pSnkStdby；MP2650 用
  power‑supply notifier 立即响应（v113 验证），而不是等 5s 轮询。它不解决 12V 的
  硬件 `VBUS_ERROR`，但该经验保留在专项文档中。
- **不要自动移除内屏**：尝试用 Mutter DisplayConfig 在插外屏时退出 DSI 后，
  GNOME Shell 51 报 `Can't update stage views ... needs an allocation` 与
  brightnessManager JS 错误，桌面/SSH 失联，只能强制重启；无内核 panic。该脚本
  未安装自启动、草稿已移到 ignored artifacts，不要再自动重试。详见
  [docs/gnome-auto-internal-off-failure.md](docs/gnome-auto-internal-off-failure.md)。

## 文档索引

- [AGENTS.md](AGENTS.md) — 协作、硬件安全、当前事实与新会话注意点（先读）。
- [docs/safety.md](docs/safety.md) — 硬件安全最高原则详版。
- [docs/status.md](docs/status.md) — 时间线、证据、失败记录、回滚。
- [docs/pd27w-dp4k60.md](docs/pd27w-dp4k60.md) — v111→v116 PD/DP 验证与 12V 根因。
- [docs/gnome-coldboot-plane-ownership.md](docs/gnome-coldboot-plane-ownership.md) — GNOME 冷启动修复与回滚。
- [docs/gnome-auto-internal-off-failure.md](docs/gnome-auto-internal-off-failure.md) — 自动关内屏失败教训。
- [docs/upgrade-ubuntu-2610-gnome51.md](docs/upgrade-ubuntu-2610-gnome51.md) — Ubuntu 26.10/GNOME 51 迁移。
- [docs/dp-investigation-notes.md](docs/dp-investigation-notes.md)、
  [docs/y700-pd27w-research.md](docs/y700-pd27w-research.md) — 历史调查底稿。
- [patches/README.md](patches/README.md) — 补丁与来源记录。
- [docs/device-evidence.md](docs/device-evidence.md)、
  [docs/param-remediation-605.md](docs/param-remediation-605.md) — 本机 605 证据与参数审计。

## 源码、补丁与构建

- 正式树：WSL `/home/river/op9r/linux`（独立 clone，不是与 Y700 共享的对象库）。**不要**
  在 `D:\GitHub\linux-7.3` 的 Y700 工作树开发或清理其改动。
- `patches/op9r-7.3.10-bringup-full.patch`：从 v7.3.10 `ea5adf2e9e93` 到 v116 HEAD
  `496778648` 的完整 32 提交邮件系列。
- `patches/op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch`：从 `4f76d7114`
  到 v116 HEAD 的 30 提交增量系列。
- `patches/v116-dp4k60-pd15-27w-nonpd-stock.patch`：v110→v116 的 15W/27W + 非 PD 充电
  增量（DTS + MP2650；不是从裸 v7.3.10 应用）。`v111-...patch` 为中间验证版。
- `patches/mutter-51-mr5055-plane-ownership.patch`：用户态 Mutter 补丁（非内核）。

构建在 WSL ext4 输出目录进行（不要把输出放在 `/mnt/d`）。本基线可复现的命令骨架：

```sh
wsl.exe -d Ubuntu-26.04 -u root -- bash -lc '
 cd /home/river/op9r/linux
 make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
   O=/home/river/op9r/build-bringup-clean LOCALVERSION= DTC_FLAGS=-@ \
   -j"$(nproc)" Image qcom/sm8250-oneplus-lemonades.dtb'
```

镜像用 `scripts/wrap_image.py`（0x180000 对齐跳板）、gzip 后通过
`scripts/pack_boot_v2.py` 与原厂 boot 头打包；v116 产物在
`artifacts/bringup-v116/`（artifacts 不入库）。rootfs/initramfs 脚本在 `scripts/`。

## 回滚

- 当前 boot：`/dev/sde11` = v116（`eed28a0f…e36a852`）；设备 `/root/boot-v116.img`。
- 上一稳定验证版：`/root/boot-v111.img`（`56594030…356a3d48`，PD 15W/27W + DP 4K60，
  无 v116 非 PD 改动）；v110 `/root/boot-v110-fallback.img`（`1125ff04…b3cd4`）。
- Mutter 原库备份：`/root/mutter-backup/libmutter-51.so.0.0.0.upstream`；回滚后需重启 GDM。
- 不重锁 Bootloader；不改 dtbo/vbmeta、不写 xbl/abl/tz/modem/persist 等分区。只操作
  经用户当次确认的 boot 分区；详细约束见 [AGENTS.md](AGENTS.md) 与 [docs/safety.md](docs/safety.md)。

## 目录

| 路径 | 用途 |
| --- | --- |
| [AGENTS.md](AGENTS.md) | 协作、当前事实与硬件安全规则 |
| [docs/](docs/) | 状态时间线、审计、调查与专项修复记录 |
| [patches/](patches/) | 内核/用户态补丁和来源说明 |
| `scripts/` | 构建、打包、证据提取脚本（不自动操作真机分区） |
| `kernel/`、`work/` | 文本配置/审计记录；大型源码在 WSL/外部参考目录 |
| `artifacts/` | 构建产物、日志、镜像（`.gitignore`，不入库） |

## 范围与待办

- 未实现：PPS、Warp/私有快充、相机、Modem 蜂窝通信、厂商快充 MCU 协议。
- **待验证**：非 PD 5V 原厂 `2A/1.1A` 策略的物理头实测；12V PM8150B VBUS_ERROR
  精确到 OVP 阈值 vs 输入瞬态的测试（目前证据足够决定不公告 12V）；1080p60
  确认保留后的充电复测；4K60 双屏负载下充电摆动原因（27W 预算/高 SOC）细分；
  长时间高负载供电压力。自动关内屏已被证实会让 GNOME 51 卡死，不要再自动应用。
- 参考仓库保持只读：`D:\GitHub\K40S`、`D:\GitHub\Y700`、
  `D:\GitHub\op9r-ref-official-devicetree-u14`、`D:\GitHub\op9r-ref-official-kernel-u14.git`。
- 不记录 Wi‑Fi 静态地址、SSH 端口/密码、主机 IP、设备序列号或 MAC 等隐私数据；串口/图像证据
  留在 ignored `artifacts/`，不要提交。
