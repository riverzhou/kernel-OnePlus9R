# 9R 休眠/背光电源策略对齐 Y700 r5（v52→v55，已实机）

最后更新：2026-12-24 10:14（Asia/Shanghai）。

**状态：v55 已刷入并运行。** `systemctl suspend`（Phosh 的“休眠”launcher）的 s2idle 已成功（RTC 唤醒），用户已用物理电源键从 v52 s2idle 唤醒成功；触屏点亮/电源键亮熄屏均已实机验证。v55 的启动与 s2idle resume 之后均为 **`dmesg -l err,warn`=0**；触摸唤醒后 gnome-session idle 计时也能被正确重置（用 15s 缩时复测）。根文件系统电源策略已部署到当前设备并写入 `rootfs/overlay/`。

## 0. Y700 资料与 9R 的最终做法

用户要求把 9R 的电源策略向 Y700 对齐：现代休眠从桌面手动进入；背光 3 分钟无操作自动关闭，短按电源键亮/熄屏；背光关闭时触摸或按电源键恢复点亮；s2idle 下可按电源键唤醒点亮。

读取 Y700 最新 r5/r6（`ad2d7d5`、`3c44438`、`abe6a42`，kernel #61）：

- **r4 教训**：禁用/删掉 panel `lab`/`ibb` 导轨虽让 `ibb: Enabled check timed out` 消失，但屏幕花屏，已撤回。
- **r5 panel 修复（patch 0064，NT36523）**：首次 `prepare()` 成功后设 `rails_kept=true`；之后 `unprepare()` 不再 disable 导轨，resume 的 `prepare()` 跳过 regulator enable，只重复 reset + panel init。不改电压/电流/时序。用户三轮“菜单挂起 → 电源键短按”成功，`suspend_stats success=4 fail=0`、`taint=0`。
- **r5 charger I/O guard（patch 0063，pm8150b）**：`pm_suspend_target_state != PM_SUSPEND_ON` 时 policy work 只 self-rearm，不读 I2C，避免 `Transfer while suspended`。不改充电策略/寄存器。
- 原文档：`D:\GitHub\Y700\docs\status.md` r5/r6、`docs/power-suspend-chinese.md`。

9R 的最终做法与 Y700 **行为一致、实现按 Phosh 适配**：

- 内核：采用 Y700 的“保留 panel 已初始化电源轨”和“suspend 中跳过 charger I2C”两个结构经验；
- 休眠/亮熄屏：使用 **Phosh 自己的 ScreenSaver**（`idle-delay=180`、不锁屏、不自动 suspend），而不是另写一个抢 `bl_power` 的 daemon；Phosh 下的电源键由 Phosh 自己经 Phoc 直接处理（GSD `power-static` 绑定并不是实际入口），另写 daemon 会双重熄屏；
- 触摸唤醒：Phosh 未锁屏时没有 lockscreen widget，触摸不会自动解除 screen saver；用一个只调用 `org.gnome.ScreenSaver.SetActive(false)` 的小 helper 补上这一条，**不写 backlight/DRM/regulator**；
- 手动休眠：桌面“休眠 / Sleep” launcher，`Exec=systemctl suspend`，无自动 suspend。

## 1. 内核改动

### 1.1 v52：`panel-samsung-amb655x` 首次成功后保留供电轨

文件 `drivers/gpu/drm/panel/panel-samsung-amb655x.c`，WSL commit **`af2693ca2`**：

- `struct amb655x` 增加 `rails_kept`。首次 `amb655x_prepare()` 仍执行完整 exact-605 上电顺序：
  `vddio 1.8V → vout 1.28V → vdd 3.104V`（`amb655x_enable_supplies()` 未改）。
- 首次 prepare 完整成功（`amb655x_on()` + PPS 成功）后 `rails_kept=true`。
- 之后 `amb655x_unprepare()` 照旧发送 off 命令并拉 reset，但**不再 disable 三路电源轨**；resume
  的 `amb655x_prepare()` 跳过 regulator 操作，只做同一 reset + `amb655x_on()`。
- 首次 prepare 失败仍按原样 disable 导轨；retained 模式下 prepare 失败不再误 disable。
- 未改任何 regulator 电压/电流/模式、reset 延时、DCS 命令或上电顺序；只改“成功一次后是否
  关闭再打开”。参考 Y700 patch 0064 的结构，未复制 NT36523 的 LAB/IBB 数值或驱动。

### 1.2 v52：MP2650 suspend 期间跳过 charger policy I2C

文件 `drivers/power/supply/mps_mp2650_charger.c`，WSL commit **`394e45a01`**：

- `mp2650_poll_work()` 开头若 `pm_suspend_target_state != PM_SUSPEND_ON`，只
  `schedule_delayed_work(..., POLL_INTERVAL_MS)` 并返回，不拿 mutex、不做 I2C。
- 对应 Y700 patch 0063；本驱动 5s poll 原来会读/写 MP2650 及功率策略。不改充电限流、
  温度窗口、CHG_EN 或寄存器值。
- 没有给 BQ27541 加 guard（Y700 也未改 BQ27；它 360s 一次，本轮未观察到阻断）。

### 1.3 v53 关键修正：删除 v50 误加的 `linux,sysdev_is_parent`

WSL commit **`c1606a869`**，DTS 文件 `kernel/dts/sm8250-oneplus-lemonades.dts`（WSL 内为
`arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dts`）。

**问题（v52 实机发现）**：v52 启动后 `dmesg -l err,warn` 出现
`arm-smmu 15000000.iommu: Unhandled context fault ... iova=0x105b5d000 ... cb=5`；
`g_serial` 每次 connect（开机、resume 后）都触发一次；v49 持久 journal 中此前所有 boot
均为 0 次该 fault。随后第一次 `systemctl suspend` 也因
`dwc3 a600000.usb: PM: dpm_run_callback(): platform_pm_suspend returns -11` /
`failed to suspend: error -11` 失败（两次，fail 计数 2）。

**根因**：v50 按 605 的 vendor DWC3 属性加了 `linux,sysdev_is_parent`。在主线 DTC 拓扑里
`usb_1_dwc3` 子节点有 `iommus = <&apps_smmu 0x0 0x0>`，而 qcom wrapper 父节点 `usb_1`
本身没有 iommu 映射。DWC3 设置该属性后把 DMA 设备换成了没有映射的 parent，造成
arm-smmu context fault，并让 gadget suspend 失败。

**v53 修正**：只删除 `linux,sysdev_is_parent`，DTS 注释说明主线拓扑；HIRD、`tx-fifo-resize`、
`snps,has-lpm-erratum` 等其它 605 属性保留。这是**主线与 vendor DTS 的差异修正，不是
照搬电压/电流**。同时不再需要任何 USB disconnect sleep hook；v53 不带 sleep hook。

**v53 实机结果**：

- v53 启动后 `dmesg -l err,warn` = **0**（到 uptime 15s 时）；`find /proc/device-tree
  -name linux,sysdev_is_parent` = 0。v53 的 Image 与 v52 完全相同（只改 DTB），
  `uname` 仍是 `#36`；DTB 已变化。
- **不再手工 disconnect UDC、也不再安装 sleep hook**，直接 `systemctl suspend` +
  RTC 20s：`PM: suspend entry (s2idle)` → `PM: suspend exit` 成功，
  `suspend_stats/success=1, fail=0`。resume 后日志有
  `reusing retained panel power rails across unprepare` / `panel on: computed vrefresh=120 Hz`。
  SMMU fault 与 DWC3 `-EAGAIN` 均消失（本次 boot 的 `Unhandled context fault` 计数为 0）。

v52 曾因该 DWC3 `-EAGAIN` 使用过临时 `/usr/lib/systemd/system-sleep/op9r-usb-gadget`
（pre disconnect、post reconnect），并验证过它能让 suspend 成功；v53 修复 `sysdev` 后
该 hook 已从设备和仓库删除，不再使用。

### 1.4 v54：删除 DWC3 “HS-PHY not in L2” 的 peripheral 误报（采用上游评审方案）

WSL commit **`2af252a6f`**，修改 `drivers/usb/dwc3/dwc3-qcom-legacy.c` 和 `dwc3-qcom.c`。

- v53 每次 `systemctl suspend` 后都有一条：
  `dwc3-qcom-legacy a6f8800.usb: port-1 HS-PHY not in L2`。代码在
  `dwc3_qcom_suspend()` 里无条件检查 `PWR_EVNT_LPM_IN_L2_MASK` 并 `dev_err`。
- 根因（由上游 Fabricio Akio 2026-09-28 的提案、Thinh Nguyen ack / 多人 test 明确）：
  **peripheral 模式**下 DWC3 core 会在 glue suspend 前 disconnect 并把 PHY 下电，链路本来就不会
  进入 L2；只有 **host + wakeup enables** 的路径依赖 PHY 在 L2 中保留。因此原检查在 peripheral
  下是假报错，不是电源故障。9R 当前是 g_serial peripheral，故每次 suspend 都命中。
- 采用其上游提议的修法：仅在 `dwc3_qcom_is_host(qcom) && wakeup` 时做 L2 检查；其它情况不再
  打印错误。没有改寄存器/时钟/电源时序；host+wakeup 路径仍保留原检查。
- 上游邮件线程：`20260928-dwc3-qcom-l2-check-v1-1-43c5c6e97922@gmail.com`，Thinh Nguyen
  ACK；同一线程里有 Moto X4（dwc3-qcom-legacy peripheral）与 Lenovo SM8850（host）实测。
- v54 实测：s2idle + RTC 唤醒 success=1 fail=0，**“HS-PHY not in L2” 消失**。随后仍出现一个
  不同的 DPU no-encoder ERROR（见下）。

### 1.5 v55：DPU inactive-CRTC 的 no-encoder 日志降为 debug（非硬件故障）

WSL commit **`597f944c2`**，修改 `drivers/gpu/drm/msm/disp/dpu1/dpu_crtc.c` 两处 `DRM_ERROR`。

- v54 从亮屏（app grid 可见）直接 `systemctl suspend` 时，Phoc 按正常流程把 connector
  DSI-1 Turning off，随后出现：
  `[drm:dpu_crtc_get_scanout_position] *ERROR* no encoder found for crtc 0`
  （以及有时 `dpu_crtc_get_vblank_counter`）。这是 wlroots 在 connector 关闭/挂起过渡期间
  查询 vblank/scanout position 的竞态路径；两个函数本来就对 `get_encoder_from_crtc()==NULL`
  安全返回 `0`/`false`，只是错误地用了 DRM_ERROR。
- 将这两处日志改成 `DRM_DEBUG_KMS`（默认不打印）；不改变任何返回值、寄存器、时钟、电源、
  modeset 顺序。此前 v45/旧 boot 也偶见过同一条 DPU 日志，不是 `rails_kept` 引入。
- v55 实测：从亮屏状态 s2idle + RTC 唤醒、以及随后触屏唤醒→idle 熄屏，**`dmesg -l err,warn` 始终为 0**。

### 1.6 没有引入的 Y700 项


- 没有 NT36523 的 LAB/IBB 四轨或 touch firmware 重新下载代码；9R 是 AMB655X 的
  vddio/vout/vdd，S3908 touch 驱动没有 resume `request_firmware()` 路径。
- 没有引入 Y700 的 SLPI sensor crash 处理（9R 未启用该 sensor 系统）。
- 没有改 BQ27、pm8150b 驱动；9R 用 MP2650，不是 Y700 的 SMB5。
- v51 的 R10 四条社区共识父链与 BOB min 3312 mV 是上一轮已构建并随 v52/v53 一起带入；
  与 Y700 电源策略无新增数值关系（见 `docs/r10-parent-supply-research.md`）。

## 2. 用户态策略（最终实现，已部署到当前 rootfs）

### 2.1 Phosh 原生负责熄屏/电源键

第一版 v52 曾照搬 Y700 的独立 `op9r-screen-toggle` daemon（180s 写
`ae94000.dsi.0/bl_power=1`、短按 `KEY_POWER` 切换 bl_power）。实机发现 **Phosh 自身**通过
Phoc 直接处理 `KEY_POWER`（Phosh 的 `screen-saver-manager` 的 `XF86PowerOff` action），
会把 connector DSI-1 `Turning off` 并走原生 DPMS；同时日志有
`write .../bl_power=0 failed: [Errno 22] Invalid argument`、`phoc` Turning off/Modesetting
反复。清 `org.gnome.settings-daemon.plugins.media-keys power-static` 不能停止 Phosh
（Phosh 是经 Phoc private protocol 直接收到 key；GSD issue #703 也说明 power key 不走
普通 binding）。因此最终**不再让 daemon 写 bl_power**。

最终 GSettings（`rootfs/overlay/usr/lib/op9r/op9r-power-policy.sh`，并安装为
`etc/xdg/autostart/op9r-power-policy.desktop`，登录后运行）：

```
org.gnome.desktop.session idle-delay = uint32 180
org.gnome.settings-daemon.plugins.power idle-dim = false
org.gnome.desktop.screensaver idle-activation-enabled = true
org.gnome.desktop.screensaver lock-enabled = false
org.gnome.settings-daemon.plugins.power power-button-action = nothing
org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type = nothing
org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type = nothing
org.gnome.settings-daemon.plugins.media-keys power-static = ['XF86PowerOff']  (恢复 stock)
```

- 180s 无输入由 gnome-session idle → Phosh `screen_saver_set_active(TRUE, lock=false)` →
  Phoc 关 connector、backlight bl_power 4；不锁屏。
- 短按电源键（清醒或 screen saver 中）由 Phosh 原生处理：off→on 或 on→off；实测正常。
- `sleep-inactive-* = nothing` 保证不会自动 suspend；只有手动 launcher / systemctl。
- `lock-enabled=false`；但 Phosh 在 `on_logind_prepare_for_sleep` 中 suspend 时仍会锁屏，
  wake 后可能先到锁屏界面（这是 Phosh 行为，不是 v53 新增硬件写入）。
- `idle-activation-enabled` 在 Phosh 0.59 源码中不是实际判定项（Phosh 看
  `idle-delay`）；仍设 true 以保持语义/兼容其它 GSD 设置。

### 2.2 触摸唤醒 helper

`rootfs/overlay/usr/local/sbin/op9r-screen-toggle.py`（最终版本，**只做触摸->解 screen saver**）：

- 以 root 非独占读取 `/dev/input/event*`；遇到任何非 `KEY_POWER` 的 key/rel/abs/sw 事件，
  节流 0.25s，通过 `setpriv` 降到 `phosh` uid 运行 `gdbus`，先 `org.gnome.ScreenSaver.GetActive`；
  若返回 `(true,)`，先 `org.gnome.SessionManager.Presence.SetStatus(0)`，再调用
  `org.gnome.ScreenSaver.SetActive(false)`。
- **为什么还要 Presence.SetStatus(0)**：v53 的观察显示“用作唤醒的那一次触摸”被 screen saver
  吞掉后，gnome-session idle deadline 没被刷新——如果 screen saver 已被 helper 解除，原来的
  剩余 idle 時間照旧计时（09:44:46 点亮后仍于 09:46:58 熄屏）。v54上单独用 D-Bus 调用
  `Presence.SetStatus(0)` + `SetActive(false)` 验证：10:01:50 唤醒后 10:04:40 Turning off，
  计时从唤醒重新开始（约180s）。helper 现已实现这一顺序，正式 e2e 复测见 §3.3。
- **忽略 KEY_POWER**（留给 Phosh 自己）；不写 bl_power/brightness/regulator/DRM。
- 因为 `lock-enabled=false` 时 Phosh 没有 lockscreen widget 来处理 touch wake，这个 helper
  是必要的补充；它不改变 Phosh 的 power-key 路径。
- unit：`etc/systemd/system/op9r-screen-toggle.service`，`After=graphical.target`、
  `WantedBy=graphical.target`、`Restart=always`；不再使用 `/etc/default/op9r-screen`
  （该旧 default file 已从设备和仓库删除）。

### 2.3 手动 s2idle 入口

`rootfs/overlay/usr/share/applications/op9r-suspend.desktop`：应用列表中的“休眠 / Sleep”，
`Exec=systemctl suspend`（同 Y700）；没有自动 trigger。
`sleep-inactive-* = nothing`、`power-button-action='nothing'` 已配合上述策略。

### 2.4 已部署到当前设备

通过 root SSH 复制到当前 rootfs 并设置：
`/usr/local/sbin/op9r-screen-toggle.py`、`/etc/systemd/system/op9r-screen-toggle.service`、
`/etc/systemd/logind.conf.d/zz-op9r-powerkey.conf`、`/usr/lib/op9r/op9r-power-policy.sh`、
`/etc/xdg/autostart/op9r-power-policy.desktop`、`/usr/share/applications/op9r-suspend.desktop`；
`systemctl daemon-reload; systemctl enable --now op9r-screen-toggle.service`；以 phosh 运行
power-policy 脚本。已删除 `/etc/default/op9r-screen` 与临时 USB sleep hook。
GSettings 读回：`idle-delay uint32 180`、`idle-dim false`、
`screensaver idle-activation-enabled true`、`lock-enabled false`、`power-button-action
'nothing'`、`power-static ['XF86PowerOff']`；`op9r-screen-toggle` active/enabled。

## 3. 实机验证记录

### 3.1 刷写

- 当前 `/dev/sde11`（PARTLABEL=boot，96 MiB）来自 `boot-v49-mac.img` 的前 21,291,008 B
  读回为 `443f1002…d227a`（v49）。`/root/boot-v49-fallback.img` 已保留 v49 镜像。
- v52 boot `f1933391…c9f4` 写入 boot，重启后 `uname #36`；确认 v52 的内核+DTB 启动。
- v53 boot `f121da81…4bcd6` 写入 boot；写后 `dd | sha256sum` 读回一致并重启。v53 的
  Image 未变（`95c1793c…379838`），DTB `64c8c435…c5202d`，boot SHA
  `f121da81e9835068a09da4b7f2e0981bc94723fc22150bf5c3073e1c8524bcd6`。
- v54：WSL `2af252a6f`；Image `0f13aea3…bcb0fb`，DTB 同 v53 `64c8c435…c5202d`，boot
  `artifacts/bringup-v54/boot-v54.img` SHA-256
  `853ed61738d8a604e409fd5e59c55182f0d57ec609ab190f7e766f06b20ec66a`；写后读回一致并
  reboot，uname `#37`。这次只解决 HS-PHY warning；s2idle后仍见 DPU no-encoder ERROR（见 §1.5）。
- v55（最终）：WSL `597f944c2`；Image `37c28fc473d0eb86f30ebc5d3bfbeb517c52eaab7db3dd35b3b3cecde23b0351`，
  DTB 同 v53/v54 `64c8c435…c5202d`，boot `artifacts/bringup-v55/boot-v55.img` SHA-256
  **`56ec374d378ff0cf4ff4b9d94fd08d3ba1de184100ddd7175526898d95a39905`**；写后读回一致并
  reboot，uname `#38`（`Thu Dec 24 10:08:36 CST 2026`）。

### 3.2 s2idle 与电源键

- v52 初次测试（已临时 disconnect UDC）：`systemctl suspend` → `PM: suspend entry (s2idle)`
  → 用户手动短按物理电源键 → `PM: suspend exit`，`suspend_stats success=1 fail=2`
  （fail=2 是之前未 disconnect 的两次失败）；`resume` 有 retained rails + panel on 日志。
  **用户明确反馈：“我手动按电源键唤醒了机器”。**
- v52 加 sleep hook 后（自动 pre disconnect / post reconnect）另一次 suspend + RTC 20s
  成功，`success=2`。这证明 hook 当时有效。
- v53 去掉 `sysdev_is_parent` 且**不使用任何 sleep hook**：`systemctl suspend` + RTC 20s
  一次成功（`PM: suspend entry` 09:43:38 → `PM: suspend exit` 09:43:58），
  当前 boot `suspend_stats/success=1, fail=0`；这次区间无 `Power key pressed`，即 RTC
  唤醒成功。resume 日志：
  `reusing retained panel power rails across unprepare` → `panel on: computed vrefresh=120 Hz`。
  当前 boot 的 SMMU `Unhandled context fault` 计数为 0；dmesg err/warn 曾残留 1 条 HS-PHY
  warning（v54 起已解决，见 §1.4/§1.5）。
- **v54（含 1.4 的 L2 检查修复）**：s2idle + RTC 20s 成功，success=1 fail=0；HS-PHY warning
  消失。但从亮屏挂起时出现一条 DPU no-encoder `DRM_ERROR`（§1.5）。
- **v55（最终，含 DPU 日志降级）**：从亮屏 `systemctl suspend` + RTC 20s：10:10:15
  `PM: suspend entry (s2idle)` → 10:10:34 `PM: suspend exit`，`success=1 fail=0`，resume 有
  `reusing retained panel power rails across unprepare` + `panel on`；**dmesg err/warn=0，
  SMMU fault=0，无 HS-PHY warning，无 DPU no-encoder ERROR**（RTC 唤醒期间无 Power key log）。

### 3.3 180s / 电源键 / 触摸

用 Phosh native ScreenSaver 试验（临时 `idle-delay=15`，验证后设回 180）：

- 无输入 15s → `ScreenSaver.GetActive=(true,)`、`bl_power=4`、phoc connector Turning off。
- 注入虚拟触摸事件 → helper 日志 `touch wake: ScreenSaver.SetActive(false)`；`GetActive=(false,)`、
  `bl_power=0`、phoc Modesetting；触摸唤醒成功。
- 注入一次虚拟 `KEY_POWER` → `active=(true,), bl_power=4`；再注入一次 → `active=(false,)
  bl_power=0`，phoc Modesetting；**Phosh 原生** USB 电源键 toggle 成功。
- v53 启动后再次验证：idle blank 后 `bl_power=4, active=true` → uinput touch →
  `bl_power=0, active=false`，日志 `touch wake: ScreenSaver.SetActive(false)`。
- **v54 触摸验证**：uinput 手势 `swipe up` 从底边滑动可打开 Phosh app grid（ID_INPUT_TOUCHSCREEN
  生效）；09:58:08 最后触摸后 10:01:06 Turning off（约178s，`idle-delay=180`），证明屏幕已亮时
  的普通触摸会正常刷新 idle。**v53 的残留问题只发生在“用触摸解除 screen saver 的那一次”**：
  09:44:46 通过 helper `SetActive(false)` 点亮后，gnome-session idle deadline 没有刷新，仍于
  09:46:58（resume+180s）再次熄灭。
- **v54 修正验证**：10:01:50（当时 bl=4/active=true/presence=3）调用
  `Presence.SetStatus(0)` + `ScreenSaver.SetActive(false)` 点亮；10:04:40 Turning off
  （约170s，计时重新开始），presence 恢复为 3；之后把这一调用加入 helper。
- **v55 最终 e2e（idle 临时 15s）**：10:11:44 由 uinput touch 触发 helper（日志
  `touch wake: Presence.SetStatus(0) + ScreenSaver.SetActive(false)`），1s 后
  bl=0/active=false/presence=0；10:11:58 Turning off（约 **14s 后重新闲**），10:12:07 读到
  bl=4/active=true/presence=3。证明唤醒那次触摸现在也会得到新的完整 idle 周期；已把
  `idle-delay` 设回 **uint32 180**。当时 `dmesg -l err,warn` 仍为 **0**。

## 4. 当前结论 / 边界

- **v55 当前已刷入并可运行**：启动后与 s2idle+RTC、触屏唤醒→15s 缩时 idle 再熄屏之后，
  `dmesg -l err,warn` 均为 **0**；SMMU fault=0。v53 的 HS-PHY warning 已被 v54 的上游
  L2 检查修正解决，DPU no-encoder ERROR 已被 v55 降为 DRM_DEBUG_KMS（预期的 inactive-CRTC
  查询），没有新增硬件写。
- **用户报告的“登录后桌面图标消失”不是图标丢失**：解锁后 Phosh 处于“app grid 收起”的
  空白 wallpaper home；在 v54 上用 uinput 从屏幕底边向上滑（y=2395→750）成功打开 app grid，
  `grim` 截图显示电话/消息/地图/计算器/控制台/设置/时钟/天气/文件/相机等完整图标都在。
  从底部上滑一次即可；这不是 suspend/恢复破坏了 app 列表。
- **应用名字**：`/usr/share/applications/op9r-suspend.desktop` 定义 `Name=休眠`、
  `Name[en]=Sleep`，`Exec=systemctl suspend`；设备 `LANG=zh_CN.UTF-8`，一般显示“休眠”，
  英文 locale 会显示“Sleep”。若看到 Sleep，就是同一个入口。
- **仍建议验收**：真实物理触摸从 idle 熄屏唤醒后应得到新的 180s（我们用 uinput 触摸+15s
  缩时验证了同样的 helper 路径），可再等 3 分钟确认；另建议多轮 suspend/恢复、充电中
  suspend 和夜间功耗尚待长时间测试。这些都非已知功能失败。
- **没有修改**：未动 LAB/IBB 或电压/电流；`rails_kept` 不改变 exact-605 voltage/order。
  v51 的 R10 父链/BOB 仍在 v55 中；本轮新增的只是 DWC3 检查、DPU log level 与用户态
  helper 的 Presence 调用。
## 5. 相关源码/构建

- kernel WSL HEAD **`597f944c2`**；前序 v54 `2af252a6f`、v53 `c1606a869`、v52 `394e45a01`/`af2693ca2`、v51 `525c71a93`。
- 仓库补丁：`patches/op9r-7.3.10-bringup-full.patch` **29** 个提交，
  `…display-touch-usb-charge-wifi-bt.patch` **27** 个提交（从 `4f76d7114` 起）。
- 构建日志：`artifacts/build-v54.log`、`artifacts/build-v55.log`；`BUILD_RC=0`。
- v55 boot：`artifacts/bringup-v55/boot-v55.img`（SHA `56ec374d…39905`，21,291,008 B），
  DTB `64c8c435…c5202d`，Image-v55 `37c28fc4…3b0351`；v54 与 v53 保留为回滚/历史。
- 全部 Y700 来源、v53→v54→v55 的问题与验证记录见本文；最终运行状态见 `docs/status.md`。
