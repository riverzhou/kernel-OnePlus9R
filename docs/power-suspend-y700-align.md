# 9R 休眠/背光电源策略对齐 Y700 r5（v52）

日期：2026-12-24（Asia/Shanghai）。状态：**源码/用户态配置与 v52 镜像已备，未刷入、未做 9R 实机休眠验证**。

## 0. 触发与 Y700 资料

用户要求把 9R 的电源策略向 Y700 对齐：现代休眠只能从桌面手动进入；背光 3 分钟无操作自动关闭，短按电源键亮/熄屏；背光关闭时触摸或电源键可恢复点亮；s2idle 下由电源键唤醒点亮。

重新读取 Y700 最新 r5/r6（`ad2d7d5`、`3c44438`、`abe6a42`；kernel #61）：

- **r4 教训**：禁用/删掉 panel `lab`/`ibb` 导轨虽让 `ibb: Enabled check timed out` 消失，但屏幕花屏，已撤回。
- **r5 修复（patch 0064，`panel-novatek-nt36523.c`）**：第一次 `prepare()` 成功后设 `rails_kept=true`；之后的 `unprepare()` 不再 disable 电源轨，resume 的 `prepare()` 跳过 regulator enable，只重复 reset + panel on init。不改电压/电流/时序数值。日志 `reusing retained panel power rails across unprepare`。用户手动三轮“菜单挂起 → 电源键短按”成功，`suspend_stats success=4 fail=0`、`taint=0`、GDM/gnome-shell 存活。
- **r5 防 I2C 休眠写（patch 0063，pm8150b charger）**：`pm_suspend_target_state != PM_SUSPEND_ON` 时 policy work 只 self-rearm，不读 I2C，避免 `Transfer while suspended`。不改充电策略/寄存器。
- Y700 文档：`docs/status.md` 的 r5/r6 段落、`docs/power-suspend-chinese.md` §10、`docs/lessons-learned.md` §19。

## 1. v52 内核改动（从 Y700 结构复用，不改任何电气数值）

### 1.1 AMB655X 面板：首次成功后保留供电轨

文件：`drivers/gpu/drm/panel/panel-samsung-amb655x.c`，WSL commit `af2693ca2`。

- 增加 `rails_kept`。`amb655x_prepare()` 在第一次成功时仍沿用 exact-605 的
  `vddio 1.8V → vout 1.28V → vdd 3.104V` 顺序/电压（`amb655x_enable_supplies()` 未改）。
- 一旦首次 prepare 完整成功（`amb655x_on()` + PPS 成功），`rails_kept=true`。
- 之后的 `amb655x_unprepare()` 照旧发送 off 命令并拉 reset，但**不再 disable 三路电源轨**；
  resume 的 `amb655x_prepare()` 跳过 regulator 操作，只做同一 reset + `amb655x_on()`。
- 失败路径：首次 prepare 失败仍按原样 disable 导轨；retained 模式下的 prepare 失败不再
  误 disable（与 Y700 patch 相同的处理原则）。
- 没有改任何 regulator 电压/电流/模式、reset 延时、DCS 命令或上电顺序；只改“成功一次后
  是否关闭再打开”。目的是避免 s2idle 后再次 enable 失败/黑屏，同时与 Y700 已验证的
  “retained rails”行为一致。
- 该修改仅参考 Y700 的设备无关结构；没有复制 Y700 NT36523 的 LAB/IBB 数值或驱动代码。

### 1.2 MP2650：休眠期间跳过 charger policy I2C

文件：`drivers/power/supply/mps_mp2650_charger.c`，WSL commit `394e45a01`。

- 在 `mp2650_poll_work()` 开头，若 `pm_suspend_target_state != PM_SUSPEND_ON`，只
  `schedule_delayed_work(..., POLL_INTERVAL_MS)` 并返回，不获取 mutex、不做任何 I2C。
- 对应 Y700 patch 0063 的经验（Y700 的 SMB5 policy work 在 suspend 时触发
  `i2c: Transfer while suspended`）。本驱动 5s 一次的 poll 原会读/写 MP2650 及功率策略，
  同样的保护只改时序，不改充电限流/温度窗口/CHG_EN/寄存器值。
- 没有给 BQ27541 增加额外 guard：Y700 未改 BQ27，且 1s 重排可能引入额外唤醒；本轮
  只复用有验证先例的 MP2650 guard。若 9R 实际 suspend 日志仍有 gauge I2C 警告，再按
  实测单列处理。BQ27 的 360s poll 在无处理时可能偶发警告，不等同于唤醒阻断。

### 1.3 没有引入的 Y700 项

- 没有 `lab`/`ibb` 四轨和 NT36523 代码；9R 为 AMB655X 的 vddio/vout/vdd 三轨。
- 没有加入 `nt36523` 的 touch firmware 重新下载修复：9R S3908 驱动没有 resume
  `request_firmware()` 路径（先确认过源码），不需要先复制 Y700 的该段。
- 没有打开 suspend 时的任何自动 suspend；没有改充电/热/面板电压值；没有复制 Y700
  SLPI sensor crash 处理（9R 的 SLPI/sensor 系统当前未启用）。
- 没有修改 `bq27xxx_battery.c` 或 `pm8150b` 驱动；9R 用 MP2650，不是 Y700 的 SMB5。

## 2. 用户态电源策略（与 Y700 同一模型，适配 9R Phosh）

所有文件已加入 `rootfs/overlay/`，以后重建 rootfs 会带上；**当前实机 rootfs 还没有
部署**（手机未连接、本轮无设备授权），待接入后按第 4 节同步。

### 2.1 唯一熄屏执行器

`rootfs/overlay/usr/local/sbin/op9r-screen-toggle.py`（由 Y700 的
`y700-screen-toggle.py` 适配，非硬件数值改动）：

- 轮询 `/dev/input/event*`（非独占），任何触摸/键盘/鼠标/电源键事件都会刷新活动并
  在背光关闭时点亮；
- `IDLE_TIMEOUT=180`（`/etc/default/op9r-screen`，0 可关）；无输入 180s 后写
  `/sys/class/backlight/ae94000.dsi.0/bl_power=1`；脚本用 `BACKLIGHT_DIR` 覆盖路径，
  默认是 9R 的 `ae94000.dsi.0`（不是 Y700 的 ktz8866）；
- 短按 `KEY_POWER` 在清醒时只切换 bl_power 0↔1，500ms 去抖；不调用 suspend/poweroff；
  长按由 logind `HandlePowerKeyLongPress=poweroff`；
- 通过 `/sys/power/suspend_stats/success` 检测 resume：成功后强制 `bl_power=0`，并
  忽略恢复瞬间 2s 内的电源键事件；这对应 s2idle 电源键唤醒点亮；
- 每 2s 通过 `org.gnome.SessionManager.IsInhibited(8)` 尊重视频/会议等 idle
  inhibitor；有 inhibitor 时重置 idle 计时。9R Phosh 的 session 同样是
  gnome-session（`phosh-session`），DBus 接口存在；若实际没有该服务，脚本会按
  “未 inhibitor”继续工作，不阻断熄屏。
- systemd unit：`etc/systemd/system/op9r-screen-toggle.service`（`WantedBy=graphical.target`，
  `Restart=always`）。

### 2.2 logind / GSettings（桌面 idle 让位于守护）

`rootfs/overlay/etc/systemd/logind.conf.d/zz-op9r-powerkey.conf`：

```
[Login]
HandlePowerKey=ignore
HandleSuspendKey=ignore
HandleHibernateKey=ignore
HandlePowerKeyLongPress=poweroff
```

`rootfs/overlay/usr/lib/op9r/op9r-power-policy.sh`（并安装为
`etc/xdg/autostart/op9r-power-policy.desktop`，用户登录后运行）设置：

```
org.gnome.desktop.session idle-delay = 0
org.gnome.settings-daemon.plugins.power idle-dim = false
org.gnome.desktop.screensaver idle-activation-enabled = false
org.gnome.desktop.screensaver lock-enabled = false
org.gnome.settings-daemon.plugins.power power-button-action = nothing
sleep-inactive-ac-type / sleep-inactive-battery-type = nothing
```

即关闭 GNOME/Phosh 自己的 idle blank/dim/自动锁屏，只保留本守护作为 180s 熄屏执行器；
sleep-inactive=nothing 同时保证**不会自动 suspend**。

### 2.3 手动 s2idle 入口

`rootfs/overlay/usr/share/applications/op9r-suspend.desktop`：Phosh 应用列表里的
“休眠 / Sleep”，`Exec=systemctl suspend`（对应 Y700 的 `y700-suspend.desktop`），
带 `Icon=system-suspend`、`Comment=挂起到内存（s2idle），按电源键唤醒`。用户从桌面
手动点它，或手动执行 `systemctl suspend`；没有自动触发。`sleep-inactive-* = nothing`
已从 v37 保持。内核 `CONFIG_SUSPEND=y`、`CONFIG_PM_SLEEP=y`，`pm8941_pwrkey` 的
`wakeup_source_default=true`，可作唤醒源；`/sys/power/mem_sleep` 预计为 `[s2idle]`
（需实机确认；arm64 默认 s2idle，没有启用 deep/S4）。

## 3. 构建与离线验证

- v52 WSL：`525c71a93`（v51）→ `af2693ca2`（panel rails）→ **`394e45a01`**（MP2650 guard）。
  `BUILD_RC=0`，GCC 13.3。
- v52 Image SHA-256 `95c1793c687a05849375aa613d7fb40901ade551a7cf5a606caa1a3dd7379838`；
  DTB 与 v51 相同 `a9a3c9a4…1d9ae`；v52 boot `artifacts/bringup-v52/boot-v52.img`，
  SHA-256 `f193339195f9a721f349bdaf8a13ab67729acd6cb626fe7ee3278dc470b4c9f4`，
  cmdline/initramfs（v40）与 v49/v51 相同；`Image-wrapped-v52.gz` SHA-256
  `dfbdbdfdb62ae57be0b102fdec9a5489e14a451995c38d1c7149024ddc9b6f04`。
- 离线检查了 `amb655x_prepare/unprepare` 的 diff：首次 prepare 的 exact-605 电源序列未变，
  只在成功后的 unprepare 保留三轨；`pm_suspend_target_state` guard 在编译后的 v52 Image 中。
- 守护脚本 fake-backlight 测试（WSL，`IDLE_TIMEOUT=2`）：启动后写 `bl_power=1`，
  `brightness` 仍为 360，日志 `screen off`；证明不含真实硬件时 idle→熄背光的逻辑能跑。
  真实 `/dev/input` 的触摸唤醒、电源键、resume 路径仍未在 9R 上验证。

## 4. 待设备接入后必须做的实机验证

设备当前仍运行 v49；v51/v52 均未刷入。手机连接后，需用户明确授权写 `boot`（只写 boot，
回滚 v49 / v51）。v52 的验证项：

1. 部署 rootfs 文件（若手机 rootfs 尚未更新）：复制 overlay 的
   `/usr/local/sbin/op9r-screen-toggle.py`、`/etc/systemd/system/op9r-screen-toggle.service`、
   `/etc/default/op9r-screen`、`/etc/systemd/logind.conf.d/zz-op9r-powerkey.conf`、
   `/usr/lib/op9r/op9r-power-policy.sh`、`/etc/xdg/autostart/op9r-power-policy.desktop`、
   `/usr/share/applications/op9r-suspend.desktop`；`systemctl daemon-reload`；
   `systemctl restart systemd-logind`（注意 SSH 会话可能重启）；
   `systemctl enable --now op9r-screen-toggle.service`。在 phosh 会话运行
   `/usr/lib/op9r/op9r-power-policy.sh`（或重新登录自动运行）。
2. `gsettings get org.gnome.desktop.session idle-delay` 读回 `uint32 0`；`idle-dim=false`；
   `screensaver idle-activation-enabled=false`、`lock-enabled=false`；logind conf 读回 ignore。
3. **静止背光**：不碰屏幕等 180s，`cat /sys/class/backlight/ae94000.dsi.0/bl_power`=1；
   触摸屏幕/短按电源键均变为 0，亮度保持；再短按电源键灭、再短按亮。
4. **手动 s2idle**：从应用列表点“休眠”（或 `systemctl suspend`），观察
   `dmesg` 的 `PM: suspend entry (s2idle)` / `PM: suspend exit`；按电源键唤醒后
   `suspend_stats success` +1、`fail` 不变、`taint=0`、`phosh.service`/`graphical.target`
   active、截图正常、触摸可用；日志应有 `reusing retained panel power rails across unprepare`，
   无 regulator enable timeout。检查 `cat /sys/power/mem_sleep` 为 `[s2idle]`。
5. 若出现发烫/花屏/无触控/异常亮度等立即停止并回滚 `boot` 到 v49
   （`443f1002…`）或上一已知良好 v50/v51。不得再禁用 panel 电源轨来“消警”；Y700 r4
   的 LAB/IBB 花屏已证明那是错误做法。

## 5. 当前边界

- 尚未刷入 v52；未在 9R 实机验证 s2idle。上面的验证项是待办，不是已达成结果。
- Phosh 与 Y700 的 GNOME 外壳不同：本策略使用 `org.gnome.SessionManager.IsInhibited`
  （Phosh 的 session 由 gnome-session 提供），未在 9R 实机确认该 DBus 调用结果；若
  introspect 不同，应只调整 idle-inhibitor 轮询，不应改硬件参数。
- 本文件不改变 605/社区电源参数；v52 仅复用 Y700 的“保留已初始化电源轨 / 休眠期间
  不进行 charger I2C”结构经验。
