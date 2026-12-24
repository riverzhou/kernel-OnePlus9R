# OnePlus 9R（lemonades）Linux 主线移植

目标：把一台闲置的 **OnePlus 9R / `lemonades`（LE2100，SM8250-AC / Snapdragon 870）**
从 Android 带到主线 Linux，再接上 **Ubuntu ARM64** 与 **GNOME 51 / GDM Wayland**
（历史阶段曾使用 Ubuntu 26.04.1 LTS + Phosh）。

> **最高原则：绝不能把硬件搞坏。** 任何电压、电流、充电档位、时钟/PLL、GPIO、上电/复位
> 时序、PDO、VBUS、背光或校准参数，必须逐项由本机原厂 DTBO/固件/官方源码证据核对，
> 不得从其它 SM8250 机型照抄。未核对清楚就保持 disabled / bootloader 原态。
> 详见 [docs/safety.md](docs/safety.md) 与 [AGENTS.md](AGENTS.md)。

## 当前状态

### 最新（v116，2026-12-24 22:30）

OnePlus 9R LE2100 现运行 **v116**：Ubuntu 26.10 + **GNOME 51 / GDM Wayland**（Phosh 已移除，
自动登录已关闭）。同一台 ViewSonic VG2781-4K 上实测 **USB-C DP Alt Mode 4K60** 与
**PD 9V/3A=27W** 同时工作：`rate=540000` HBR2、4 lanes、533.28MHz、Mutter
`3840x2160@60.000 is-current=true`；Type-C host+sink，`CHG_EN=1`，BQ `Charging`。
**标准 PD 5V/3A=15W 固定 PDO 保留**；**不公告 12V/2.25A**（v112 实测请求 12V 后
49ms 掉 VBUS、0 次 `SNK_READY`，已回滚；v115 读 PM8150B `TYPEC_MISC_STATUS`
在 12V 时出现 `VBUS_ERROR=1` 后 `VBUS_DETECT=0`，是 PM8150B 硬件 VBUS 错误/
过压类保护，不是 Linux 选档策略；原厂 msm8250 充电策略也只选择 5V/9V；
**同一台显示器在 Y700 上 12V/2.25A 正常**，异常在 9R 侧，不是显示器无能力）。
**非 PD 5V 已按原厂 normal 值 2A 输入 / 1.1A 电池快充**（v116；不超过 TCPM
CURRENT_MAX，物理非 PD 头待实插确认）；PD 15W/27W 由 5V/3A 与 9V/3A 自动协商。
当前 boot SHA-256
`eed28a0fde7b7737007fdec7540799a42e0f6f69977cc3499fff4bea2e36a852`，回滚为设备
`/root/boot-v110-fallback.img` / `/root/boot-v111.img`。GNOME 冷启动空白由关闭自动登录 +
`libmutter-51-0 51.0-1ubuntu3+op9r1`（上游 MR !5055）修复；详见
[docs/pd27w-dp4k60.md](docs/pd27w-dp4k60.md) 与
[docs/gnome-coldboot-plane-ownership.md](docs/gnome-coldboot-plane-ownership.md)。
**以下 v55 及更早的段落保留为历史记录。**

**历史状态（2026-12-24 10:14，v55，Linux 7.3.10-lemonades-bringup #38）**：OnePlus 9R LE2100 运行自建
主线 Linux 7.3.10（WSL 树提交 `bd2eb6d90` → `4f76d7114` → `5b00df775` → `7d04ceb16` → `d86f072ff` → `acdf040e1` → `3a6b6fe91` → `03481605e` → `400889e73` → `962e1c78b` → `2e3289891` → `fa5ca531f` → `3a346ecf6` → `8ef553fbd` → `acf4d7083` → `de181606e` → `e11b44d4d` → `037134e1c` → `45fe7f037` → `d20fb0096` → `81d461d10` → `58637f296` → `6f9e05cb5` → `525c71a93` → `af2693ca2` → `394e45a01` → `c1606a869` → `2af252a6f` → `597f944c2`）
与 Ubuntu 26.04.1 LTS arm64 rootfs（userdata 219G）。图形栈已从自编译 Phosh 0.59 切回
**Ubuntu archive apt 官方 `phosh 0.54.0` / `phoc 0.54.0` / `phosh-osk-stevia 0.53.0` /
`phosh-mobile-settings 0.53.0`**；自编译的 /usr/local 栈已彻底删除。`ubuntu-desktop-minimal`
已安装，GDM display-manager 入口已禁用，`graphical.target` 为默认，开机由 `phosh.service`
（apt 官方 unit）自动进入图形界面，Phosh 用 Adreno 650 的 **Turnip Vulkan** 渲染（`WLR_RENDERER=vulkan`，Vulkan device `Turnip Adreno (TM) 650`）。
MSM DRM/DSI AMB655X 1080x2400 面板、S3908 触摸、USB3 5Gbps `cdc_ncm` 网卡、QCA6390
Wi‑Fi 6（ath11k `wlp1s0`）与蓝牙（`hci0`，本地管理地址由本机 WiFi MAC 派生，见 DTS）、BQ27541
电量计与 MP2650 充电控制均已实机验证；Wi‑Fi 已扫描并连接至用户的 WiFi 网络，蓝牙扫描能发现设备。
内核企鹅 logo 已关闭（`# CONFIG_LOGO is not set` + `logo.nologo`）。


**v50–v55（2026-12-24，当前运行 v55）**：v50 用 exact-605 补齐 USB2/USB3/PCIe QMP 调谐、DWC3 HIRD/`tx-fifo-resize`/LPM-erratum、ramoops devinfo-size；v51 按用户“官方没有的可采用社区共识”加入 R10 四条父链并设 BOB min 3312000 µV；v52 采用 Y700 r5 的两项结构经验（AMB655X 首次 prepare 成功后保留三轨、MP2650 poll 在 suspend 跳过 I2C）。**v52 实机发现 v50 误加的 `linux,sysdev_is_parent` 会让 DWC3 使用没有 IOMMU 映射的 qcom parent：启动/恢复时出现 arm-smmu fault，并让 suspend 因 DWC3 `-EAGAIN` 失败。v53 `c1606a869` 删除该属性**，保留其它 605 DWC3 设置；v53 的 s2idle 已成功，且用户手动按电源键从 s2idle 唤醒。**v54 `2af252a6f` 采用上游已评审方案，只在 wakeup-capable host 检查 HS-PHY L2，消除 peripheral 模式每次 suspend 的 “HS-PHY not in L2” 假报错；v55 `597f944c2` 把 DPU inactive-CRTC no-encoder 日志从 DRM_ERROR 降为 DRM_DEBUG_KMS（原函数已安全 return 0/false，无功能/硬件写）。v55 从亮屏 systemctl suspend + RTC 20s：success=1 fail=0，resume 后 `dmesg -l err,warn`=0，SMMU=0，无 HS-PHY/DPU 错误。**
最终电源策略是 **Phosh 原生 ScreenSaver**：`idle-delay=180`、`lock-enabled=false`、`idle-dim=false`、不自动 suspend；短按电源键由 Phosh 直接亮/熄屏；`op9r-screen-toggle.service` 是只读触摸 helper：ScreenSaver active 时先 `org.gnome.SessionManager.Presence.SetStatus(0)` 再 `ScreenSaver.SetActive(false)`（让唤醒触摸也重置 gnome-session idle；15s 缩时 e2e 验证通过；不写 bl_power/DRM/regulator）；桌面“休眠 / Sleep” launcher（`Name=休眠`，`Name[en]=Sleep`）执行 `systemctl suspend`。解锁后“图标不见了”不是丢失：Phosh 回到 app grid 收起的 wallpaper home，从屏幕底边上滑一下即显示全部图标（已用 uinput 手势+grim 截图确认）。详见 [docs/power-suspend-y700-align.md](docs/power-suspend-y700-align.md)。
**当前 boot：v55，SHA-256 `56ec374d378ff0cf4ff4b9d94fd08d3ba1de184100ddd7175526898d95a39905`**（Image `37c28fc4…3b0351` #38，DTB `64c8c435…c5202d`）；v49 回滚镜像仍保留（`443f1002…d227a`）。

**网络与冷启动（2026-12-24 追加验证）**：NetworkManager 统一管理有线与 WiFi；`systemd-networkd` 与旧 usb0 networkd 规则已禁用/移除（`networkctl` 全部 unmanaged，只有 NM 在管理）。WiFi profile 已清除 MAC 绑定并用 `wifi.cloned-mac-address` 固定 MAC，解决 QCA6390 固件 MAC 每次启动变化导致 NM 拒绝连接；**物理拔掉有线网卡后冷启动**实测 39.5 秒回到 WiFi SSH，自动进入 `graphical.target`/Phosh 并自动连接 WiFi，无需手动 `nmcli up`。关机时会因 `gnome-session-init-worker` 残留 session scope 等 90s；已在 `/etc/systemd/system.conf.d/90-op9r-shutdown-timeout.conf` 将 `DefaultTimeoutStopSec` 设为 15s，实测正常完成关机/重启，无手动强制。K40S/Y700 的旧问题按用户更正为有线由 networkd 管而非 NM，**不是** ttyGS0；我们的 initramfs 没有 ttyGS0/ACM 等待。

**充电器/PD 追加测试（2026-12-24 01:40）**：通用两头 C 口充电器插上后系统未检测到 partner/VBUS/CC（tcpm 全 0、MP2650 online=0、BQ 放电），所以不是 PD 协商卡死；接 PC 后立即识别为 5V/3A（非 PD）、正常充电，并在插着 PC 充电时成功完成重启（15s stop timeout 生效，日志仍显示 session scope 强杀 gnome-session-init-worker 后到 reboot.target）。标准 PD 9V/3A 随后于 01:45 用 Y700 同款 PD 头实测成功（见下）。

**A2C 充电器结果（2026-12-24 01:43）**：USB‑A→USB‑C 的 A2C 充电器已实测正常充电：tcpm 5V/3A、partner 非 PD、MP2650 Charging、BQ 92%/8.705V/+224→180mA/34.1°C、30s 稳定无报错。标准 PD 9V/3A 随后于 01:45 实测成功（见下）。插着 C 口通用头 `poweroff` 后约 25s 自动重新开机（userspace 已到 poweroff.target/systemd-shutdown），原因待查、按用户要求先放一边。

**标准 PD 9V/3A（27W）实测成功（2026-12-24 01:45）**：换上 Y700 同款 PD 充电头后，partner `supports_usb_power_delivery=yes`，`tcpm-source-psy` 为 **9,000,000µV / 3,000,000µA（9V/3A=27W）**，MP2650 `Charging`，BQ 92%/8.696V/+123mA/33.9°C，20s 稳定、零 typec 错误。`usb_type` 的 `[PD_PPS]` 是源带 PPS APDO 时 TCPM 的分类，我们的 sink-pdos 只有 Fixed PDO，未请求 PPS。12V/2.25A 档未单独验证。

**双口充电器最终结果（2026-12-24 02:06）**：同一只双口的 A2C 口 5V/3A 正常充电；C2C 口用旧线时只协商到 9V/3A 但 MP2650 Not charging/BQ 放电；**换一根新的 C2C 线后（有约 1.5 分钟启动延迟）MP2650 Charging、BQ +88→52–61mA 正向充电稳定 30s**（9V/3A、33.6°C、92%）。结论：旧 C2C 线故障，C 口和 PD 栈正常。

**最终 PD A/B（2026-12-24 01:59）**：换回之前能用的 Y700 PD 头后，`tcpm=9V/3A`，MP2650 `Charging`，BQ **+184→187mA / Charging / 92% / 34.1°C**，确认手机侧 27W PD 实际充电正常。双口 Charger 旧 C2C 线的带载问题已在 02:06 换线后解决。
**v37 追加（2026-12-24 02:40）**：MP2650 驱动按官方 605 的 PD 值新增输入限流/快充电流 policy：仅在 `USB_ROLE_DEVICE` + PD 合约 + BQ27541 温度 16–45°C 时，写 REG00/REG0F 输入限流 `min(3A, tcpm CURRENT_MAX)`、REG02 快充 3A；否则恢复 probe 默认 1.5A/0.3A。**不写 float 电压（REG04）**。已实测 9V/3A PD 下 REG00/0F/02=0x3C、MP2650 状态 Charging、BQ Charging（90–91%，+60–127mA；高电量 CV 尾段，低电量 3A 快充未实测）。同时启用 PM8150 `pon_pwrkey`，`pm8941_pwrkey` 输入已出现；GSettings 设 `power-button-action='nothing'`、`sleep-inactive-ac-type='nothing'`、`sleep-inactive-battery-type='nothing'`；实测短按电源键点亮息屏（bl_power 4→0），sleep/suspend 未激活。boot v37 padded SHA-256 `e26d536c…`。

**v38 追加（2026-12-24 02:47）**：移植 Y700 的两个 `qcom-pmic-typec` 修复（set_cc/CCOUT 保持、Hard Reset 帧类型、SIG_TX completion、PD RX restart）。**Y700 能用的带芯片 E-Marker C2C 线在 9R 上实测正常**：9V/3A、`usb_type=[PD_PPS]`、REG00/02/0F=0x3C、MP2650 Charging、BQ +191→288mA / Charging 30s、33.5–33.6°C、`isr: tx_sig` 计数 0（v37 曾反复打印）。boot v38 padded SHA-256 `cbf771c1…`。

**v39–v41 追加（2026-12-24 03:20）**：启用 Adreno 650（SM8250-AC rev .2，chip id 06050002）：DTS `&gpu/&gmu=okay`、`gpu_zap_shader` 指向 9R 板签名 605 `a650_zap.mbn`，并把 a650 gmu/sqe/zap 放入 rootfs+initramfs。**generic linux-firmware ZAP 会被 PAS 拒绝(-EINVAL)，必须用 9R 签名文件**。`eglinfo -B`（EGL surfaceless）实测 `freedreno FD650`、GL 4.6/GLES 3.2；**Vulkan 实测 `Turnip Adreno (TM) 650`（vulkaninfo GPU0，vkcube --wsi wayland 选中 GPU0，无 GPU fault）**；Phoc 日志 `Creating GLES2 renderer`。只设 `gles2` 会在 120Hz 首帧 atomic commit 后 GPU fault/`GL_CONTEXT_LOST`；加 `WLR_DRM_NO_MODIFIERS=1` + `WLR_NO_HARDWARE_CURSORS=1` 后稳定跑 Phosh（fault=0、ctxlost=0，GPU devfreq 305↔670MHz 有切换，截图正常）。同时安装拨号/短信/相机等 apt 应用、配好中文 locale 与 IBus libpinyin。**v42 追加（2026-12-24 03:36，纯用户态）**：Phoc 改用 **纯 `WLR_RENDERER=vulkan`**（仅此一个 env，已删除 NO_MODIFIERS/NO_HARDWARE_CURSORS）：日志 `Vulkan device: 'Turnip Adreno (TM) 650'` / `Found matching Vulkan physical device: Turnip Adreno (TM) 650`，fault=0、GL_CONTEXT_LOST=0，`grim` 中文 app grid 截图正常；`vulkaninfo` GPU0 Turnip 650，`vkcube` 选中 GPU0。完整 Phosh 合成器现在跑在 Vulkan 上，不再用 GLES2。**v42–v46 追加（2026-12-24 04:15）**：① **K40S-proven 花屏修复**：`dispcc-sm8250` probe 开头经 TLMM SOUTH tile GPIO75（不是 K40S 的 GPIO12）拉低面板 reset（日志 `LEMONADES-EARLY-RESET TLMM gpio75 io 00000003 -> 00000000`），`clk_core_reparent_orphans_nolock` 不再临时 enable 未准备 orphan parent，`msm_fbdev` 用 fresh zero GEM 不再用 stolen；**DSI PLL/clk WARN 127→4 全消、启动 8.51→约4.5s**。② **FUSE=y + portal**：`xdg-document-portal` 正常工作；装 `xdg-desktop-portal-wlr` 后 Phosh 的截图/ScreenCast 不再回退 gnome.portal/Mutter ServiceChannel；accounts-daemon 用 `After=systemd-logind` + early seats tmpfile 修好；装 `rtkit`；启用 ModemManager；`calls-daemon.service`（包内 `--daemon` 未知选项）mask 掉；禁用 apt-daily/xfs_scrub/fwupd/man-db/fstrim/motd 等无用开机 timer。**system+user failed=0**，启动降至 **v44 4.432s**（kernel 1.475 + userspace 2.956）。③ **605 参数整改 R1–R13（R14 注释部分）**：MP2650 contract clamp、去 PCIe vddpe L11、source PDO 5V1.5A+SUSPEND、op-sink 15W、BT_EN/UART6/I2C5 400k/touch reset；panel connector 赋值（真正选中 120Hz 命令）、120Hz vfront=4/vtotal 2416、backlight max 2047、120Hz 命令尾；**L2C vout 1.28V 三路顺序 vddio→vout→vdd**，L18 固定 912mV + QMP supply 对调。实测 readback L2C 1280 / L11C 3104 / L14A 1800 / L18 912mV；`panel on: computed vrefresh=120 Hz`，Vulkan Phoc 正常、WiFi/BT/touch/Charging 正常。完整整改见 [docs/param-remediation-605.md](docs/param-remediation-605.md)，Y700 深读指导见 [docs/y700-guidance.md](docs/y700-guidance.md)。**v47–v49 追加（2026-12-24 08:00）**：**告警归零**。① 吸收 Y700 安全经验：逐文件采用 `b8f9d98c2` 的 UFS ICE warn→info、optional vdd-hba info→dbg、PSCI DENIED/NOT_SUPPORTED info→debug、bq27 数据内存 warn→dbg；新增 P0 config（`RTC_DRV_PM8XXX`、`UCLAMP_TASK`/`_GROUP`、`HIDRAW`、`UHID`、`INPUT_UINPUT`、`BT_LE/RFCOMM/RFCOMM_TTY/BNEP/HIDP` = y）。② 采用 Y700/K40S 的 `scripts/wrap_image.py`（0x180000 AArch64 跳板，真实 `_text` 到 `a0200000`）：**Firmware misaligned WARN 真消除**。③ PCIe `vddpe-3v3` 改 optional：第一次误用 `regulator_enable(NULL)` 导致 WiFi 丢失（已 revert `d20fb0096` 并恢复 v46），最终 `81d461d10` 用 helper 只在有 consumer 时传 count、缺失时跳过 → **dummy WARN 消除且 WiFi 正常**。④ 去掉 cmdline `clk_ignore_unused pd_ignore_unused`（先恢复再验证）→ 内核正常 disable unused clocks/pd，**v49 `dmesg err,warn=0`**。⑤ **WiFi MAC 根因**：QCA6390 固件经由 WMI ready event 每 boot 给随机 `00:03:7F:12:xx:xx`，NM cloned-mac 只改 netdev 会让 WPA `CONN_FAILED`；v49 在 `wifi@0` 加 DT `local-mac-address`（factory WiFi MAC），`device_get_mac_address()` 优先采用，实测两次重启 MAC 一致、WiFi 自动联网；NM profile 的 cloned-mac-address 已清空。**安全/限制**：音频、摄像头、Modem、厂商专有 Warp 快充与 PPS 未启用（Adreno GPU 已启用）。
标准 USB‑PD 固定 sink PDO 已写入（5V/3A=15W、9V/3A=27W、12V/2.25A=27W，来自官方 605
`qcom,default-sink-caps`）；已用原厂非 PD 充电头做过 5V 输入下 MP2650 到 Full 的 CV
尾段电流衰减/EOC 截止实测。**9V/3A=27W 固定 PD 档已用 Y700 同款 PD 充电头实测成功**（2026-12-24 01:45；`tcpm=9,000,000µV/3,000,000µA`）；12V/2.25A 档未单独验证。充电驱动只在 USB role-switch 报告 `USB_ROLE_DEVICE`（Type‑C sink）时允许
CHG_EN，USB host 的 NIC 模式自动禁止；默认 95% start / 100% end，100 表示不设软件容量上限，
由 MP2650 硬件完成 CC/CV/EOC 与复充；v37 起只按官方 605 PD policy 写 REG00/REG0F 输入限流与 REG02 快充电流（条件为 PD+sink+16–45°C，否则恢复引导默认 1.5A/0.3A），不写 float 电压或校准，也没有厂商专有协议/PPS 驱动。
详细证据、每一步失败与修复见 [docs/status.md](docs/status.md)。

| 项目 | 实机状态（2026-12-24） |
| --- | --- |
| Bootloader | 已解锁，保持解锁；未重锁，未改引导关键分区 |
| 官方源码证据 | OnePlusOSS op9r exact-605 公开提交 `98d452c`（内核）/`9f7e396`（DT）已核对 |
| 主线源码 | WSL 独立 clone，基底 Linux 7.3.10 `ea5adf2e9e93`；本工程 29 个提交，见 `patches/` |
| 当前 boot | **v55**，SHA-256 `56ec374d378ff0cf4ff4b9d94fd08d3ba1de184100ddd7175526898d95a39905`；Image `37c28fc4…`（#38），DTB `64c8c435…`。v49 回滚镜像 `443f1002…` 保留；dtbo 仍全零、vbmeta 仍禁用验证 |
| 显示 / 触摸 | **可用**：MSM DRM + DSI AMB655X（`msmdrmfb`，`card0-DSI-1 connected/enabled`），S3908 `event0` 触摸，真实 Phosh 画面已确认 |
| USB / 网络 | **可用**：USB3 SuperSpeed host，AX88179A `cdc_ncm` 1000Mbps；`root` SSH。当前用户还配置了 Wi‑Fi 静态入口，见 status |
| Wi‑Fi / 蓝牙 | **可用**：ath11k QCA6390 `wlp1s0` 扫描成功并已连接至用户的 WiFi；蓝牙 hci0 `UP RUNNING`，扫描发现设备 |
| Ubuntu / Phosh | Ubuntu 26.04.1 arm64 + `ubuntu-desktop-minimal`；apt 官方 Phosh 0.54.0/Phoc 0.54.0，`graphical.target` 默认自动启动，Phoc Vulkan Turnip Adreno 650（WLR_RENDERER=vulkan） |
| 电量 / 充电 | BQ27541：93%、8.69V、约 35°C；MP2650 CHG_EN 角色门控，5V 输入实测 Full/截止；9V/3A 27W PD 已实测；12V 档待测 |
| 根文件系统 | ext4 `/dev/sda14` 扩展为 219G；rootfs 固件：linux-firmware-qualcomm-wireless + 解压后的 QCA6390 amss/m3/board-2 与 BT htbtfw20/htnv20（并放入 initramfs） |
| 桌面应用（apt） | `gnome-calls`, `chatty`, `gnome-snapshot`, `gnome-contacts`, `gnome-calendar`, `gnome-weather`, `gnome-maps`, `gnome-music`, `loupe`, `evince`, `gnome-system-monitor`, `file-roller`, `seahorse`, `gnome-disk-utility`, `phosh-tour`；均能启动 smoke test；无 ModemManager 服务/无基带，拨号短信 UI 可开但不能蜂窝通信 |
| 中文 / 输入法 | `LANG=zh_CN.UTF-8`、`LANGUAGE=zh_CN:zh`；`language-pack-zh-hans` + GNOME 中文包；`ibus-libpinyin 1.16.5`、`ibus-wayland`；输入源 `xkb/us` + `ibus/libpinyin`；user unit `op9r-ibus-pinyin.service` 开机选 `libpinyin`（重启后实测 `ibus engine=libpinyin`，中文锁屏可见） |
| GPU / 渲染 | Adreno 650 rev .2 / Turnip Vulkan：`vulkaninfo` GPU0 `Turnip Adreno (TM) 650`，`vkcube --wsi wayland` 选中 GPU0；Phoc **纯 `WLR_RENDERER=vulkan`**，`Vulkan device Turnip Adreno`、fault=0、GL_CONTEXT_LOST=0；GLES2+workaround 仅历史回退 |
| 电源键 / dmesg | PM8150 power key 唤醒不挂起；CPU DVFS（OSM L3+CPU7 OPP）生效；**v49 `dmesg -l err,warn` = 0 行**；system+user failed=0、GPU fault=0 |
| 启动 / 花屏 | K40S 根因的 early GPIO75 reset + clk orphan + fresh fbdev 已修；v44 boot **4.432s**（kernel 1.475 + userspace 2.956），Phoc Vulkan active，中文截图正常 |
| 原厂 Android 回滚 | 精确 OTA 原厂 boot/dtbo/vbmeta 已备份，仍可通过 boot 分区恢复；本次未重刷 dtbo/vbmeta |

## 工程范围

- 以 Linux **7.3.10** 上游源码为基线，建立 OnePlus 9R 的设备树、内核配置与必要驱动补丁。
- 复用 SM8250 公共主线驱动与 K40S/Y700 的工程方法，但所有板级电气/时序参数必须重新
  以本机 `LE2100` 的原厂证据为准。
- 准备可重复的交叉编译、启动镜像打包和 Ubuntu 26.04.1 ARM64 + 最新版 Phosh 的根文件系统/
  安装流程。
- 如果没有足够本机证据或尚未通过验证，明确标为计划/阻塞，不夸大进度。

## 目录

| 路径 | 用途 |
| --- | --- |
| [AGENTS.md](AGENTS.md) | 协作与硬件安全规则，新会话先读 |
| [docs/safety.md](docs/safety.md) | 硬件安全最高原则详版 |
| [docs/status.md](docs/status.md) | 当前状态、证据、时间线 |
| [docs/references.md](docs/references.md) | 参考工程/上游链接/commit |
| `docs/research-*.md` | 分专项调研报告（由实际完成情况更新） |
| `patches/` | 本工程对 v7.3.10 的补丁（纳入版本管理前需逐项安全审计） |
| `scripts/` | 可重复的本地构建/打包/证据提取脚本（不操作真机分区，除非另有明确说明） |
| `kernel/` | 配置、DTS 摘要/设备参数审计等文本；大型源码在 WSL/外部参考目录 |
| `artifacts/` | 本地镜像、日志、固件快照等，忽略提交 |

## 参考工程与事实纠正

- 本机是 `lemonades` / `OnePlus9R_CH` / `LE2100`；`OnePlus9R` 不是普通 OnePlus 9
  （`lemonade`）或 9 Pro（`lemonadep`），不能直接套用。
- 用户原先怀疑一加未公开第一代 9R 内核源码；**实际核查发现 OnePlusOSS 已公开多个
  SM8250 分支（含 `oneplus/sm8250_u_14.0.0_op9r` 的 kernel 与 modules/devicetree）**，
  并定位到 `LE2100_14.0.0.605(CN01)` 的 exact 提交。用户已明确：**一切板级参数以官方
  源码/精确 OTA 证据对齐**，社区实现只参考驱动结构与代码。
- 已参考的本地工程：`D:\GitHub\linux-7.3`、`D:\GitHub\K40S`、`D:\GitHub\Y700`、
  `D:\GitHub\nura-sm8250-linux-community-ref`；新克隆的 lemonades 专属参考列在
  [docs/references.md](docs/references.md)。直接线索 `minhtritt1996/lemonades-linux`
  与 `divyam234/linux`+`dotfiles` 仅作实现参考（前者假设 A/B，不适用于本机）。

## 计划里程碑（均未完成者保持未完成）

1. 立项与安全基线：README/AGENTS/safety/status/references，确认无破坏性操作。**已做**
2. 证据归档：提取精确 OTA 的 DTB/DTBO/分区证据；定位并检出官方 exact-605 源码。**已做**
3. 融合 K40S/Y700/nura/社区 lemonades 实现，形成官方参数审计清单；minhtritt 的完整 release DTS 因含未经本机审计的充电/功放/regulator/PDO 参数**不作为启动基线**。**进行中**
4. 从上游 v7.3.10 建立独立 clone、最小设备树与保守配置，构建镜像。**已完成**
5. 真机最小启动验证：**已通过**（v17 到 initramfs、USB ACM 串口、UFS、simpledrm）。根因修复为 `gpio-reserved-ranges = <28 4>, <40 4>`。**已完成**
6. 逐步启用已核对的外设；面板/DSI/触摸、GPU、Wi‑Fi/蓝牙、充电已启用；音频、摄像头、Modem 等仍未启用。**进行中**
7. 生成 Ubuntu 26.04.1 ARM64 + 最新版 Phosh rootfs 并实机安装：**已安装并自动启动**；Phosh 桌面、中文输入与 GPU 渲染已可用。**进行中**

## 构建与真机操作

对手机的任何刷写/启动写入仍须遵守 [AGENTS.md](AGENTS.md) 的逐次授权与硬件安全规则；
**不得重新上锁 Bootloader**。已验证的最小启动链路、串口连接方法、镜像哈希和回滚方法见
[docs/status.md](docs/status.md)。任何硬件参数审计记录都先写入 `docs/`，再进入代码。
