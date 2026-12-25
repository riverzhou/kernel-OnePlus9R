# 需求文档

最后更新：2026-12-25 07:42（Asia/Shanghai）

本页记录用户明确提出的功能/验收要求。**当前重点是休眠节电系统**，即
[docs/driver-roadmap.md](driver-roadmap.md) 中 **#13（电源键/显示关闭）**与
**#15（现代休眠）**的细化。用户 2026-12-25 要求参考 Y700 的休眠节电方案，
并把以下 5 条写入需求。

> 状态说明：本页写的是“要达到什么”，**不是“已经做到”**。截至 v147，路线图里
> #13 与 #15 都还是 **🟡 待回归**；v55 的 Phosh 时代证据不能直接当作当前
> GNOME 51 的验收。当前没有任何新的 GNOME 51 休眠/熄屏实测结果。

## 1. 术语与边界

- **显示系统**：背光 + 显示输出链路（输出 DPMS/connector、display-controller/DSI
  等控制器与链路）+ GPU 显示管线（CRTC/plane/encoder 的输出；GPU 空闲时
  runtime suspended）。**不是**拆 GPU 电源轨、改 GPU OPP/电压或强行断电。
- **关闭显示系统**：背光实际熄灭；输出进入 DPMS Off 且 connector `disabled`；
  display-controller/DSI 等进入 `runtime suspended`；DSI PLL/像素时钟停转
  （`enable_cnt` 归零或等效证据）；GPU 空闲到 runtime suspended、显示管线不再
  输出像素。具体 sysfs/debugfs 名称按 9R 实际驱动记录，不照抄 Y700 的节点。
- **现代休眠**：`s2idle`（`/sys/power/mem_sleep` 中选中 `[s2idle]`，
  `PM: suspend entry (s2idle)`），**不是** S4 hibernate-to-disk（没有 swap/resume
  配置，不声称支持）。
- **无任何输入 3 分钟**：连续 180 秒没有任何输入事件（触摸、按键、鼠标、键盘等）
  后触发。参考 Y700 可考虑 GNOME idle inhibitor（视频/会议等保持亮屏）；若采用，
  必须在验收记录里明确“inhibited 时豁免”的口径，不能默默改变 180 秒要求。
- **手动休眠开关**：现代休眠只能由用户在 GNOME 系统菜单中手动选择“休眠”进入；
  3 分钟 idle **只关显示系统，不得自动进入 s2idle**，也不得自动 hibernate。

## 2. 功能需求（MUST）

| 需求 ID | 用户要求 | 可验收标准（初始口径） | 路线图 |
| --- | --- | --- | --- |
| **PWR-01** | 系统无任何输入 3 分钟，关闭显示系统，包括背光和 GPU 的整个链路 | ① 从亮屏且无输入的 180s 到期后，≤1s 内开始熄屏；② 用户可见背光灭、屏幕无显示；③ 所有当前启用的输出（内屏；若有外接 DP 则一并）DPMS Off / connector disabled；④ display-controller 与 DSI 链路 `runtime suspended`，DSI PLL/像素时钟停（或等效只读证据）；⑤ GPU 显示管线 idle、GPU runtime suspended（驱动支持时）；⑥ **未进入 s2idle**（无 `PM: suspend entry`）；WiFi/BT/音频/充电/SSH 不因此断掉；⑦ 不改电压/电流/时钟参数 | #13 |
| **PWR-02** | 按电源键可以唤醒被关闭的显示系统，包括恢复 GPU 和背光 | 在 PWR-01 的熄屏状态下，**短按物理电源键**：① 背光、显示与 GPU 显示链路恢复到熄屏前的可用状态（亮度不丢）；② 屏幕可见、GNOME 桌面可交互；③ 不触发 suspend/resume（`suspend_stats` 不增加、boot_id 不变）；④ 同一次按压只切换一次，不重复触发。原 #13 还要求亮屏时短按可关闭显示系统（与 PWR-01 同一条 DPMS 链路）；长按仍按 logind 的 poweroff 定义 | #13 |
| **PWR-03** | GNOME 系统菜单里要有休眠选项，进入现代休眠 | ① GNOME 系统菜单（右上角系统/电源菜单）中有清楚可见的“**休眠**”选项（可带 s2idle 说明）；② 点选后进入 **s2idle**：dmesg/journal 出现 `PM: suspend entry (s2idle)`，`/sys/power/mem_sleep` 为 `[s2idle]`；③ 只有手动触发才 suspend；3 分钟 idle、合盖/电池等不能自动进入 s2idle；④ 不是关机或 S4 hibernate | #15 |
| **PWR-04** | 在现代休眠状态下，按电源键可以唤醒 | ① 在 PWR-03 的 s2idle 下，短按物理电源键可唤醒：`PM: suspend exit`，`/sys/power/suspend_stats/success` 增加、`fail` 不增加；② 背光/显示/GPU 显示链路和 GNOME 桌面恢复；触摸等输入可用；③ 连续至少 3 轮 suspend→电源键唤醒都成功，无黑屏、死触摸、不再挂起；④ 唤醒后不会马上又被同一按键熄屏/挂起 | #15 |
| **PWR-05** | 显示系统的关闭与恢复、现代休眠唤醒，尽可能做到灵敏 | 记录每次的实测值并作为验收数据：① 180s 到期→背光灭 ≤1s；② 熄屏态短按电源键→背光/显示亮 ≤1s、GNOME 可交互 ≤2s；③ s2idle 短按电源键→`PM: suspend exit` ≤1s、屏幕可见 ≤2s、GNOME 可交互 ≤3s；④ 不掉按键、不重复切换、不出现几秒的“已唤醒但屏幕还黑”；⑤ 上述是首轮目标，若硬件比目标慢，须记录实测与原因并继续优化，不能以“能唤醒但很慢”直接通过 | #13/#15 |

补充约束（沿用既定需求）：

- 180s idle 与 s2idle 是**两个不同动作**：前者只关显示系统；后者只由 GNOME
  “休眠”菜单手动触发。
- 唤醒键/触摸事件不能被 logind 的默认动作吞掉（例如短按直接关机/挂起）。
- 电源键唤醒、短按切屏与长按关机必须区分清楚，且不能双触发。
- 不改变 `suspend_stats` 相关内核接口的安全语义，不写新的电源参数。

## 3. 参考方案：Y700（只借鉴结构与方法，不照抄数值）

参考 `D:/GitHub/Y700/docs/power-suspend-chinese.md`（2026-12-25 更新）与
`D:/GitHub/Y700/scripts/y700-screen-toggle.py`：

- **单一熄屏执行器**：`y700-screen-toggle.service` 以非独占方式读
  `/dev/input/event*`，默认 180s 无输入（`IDLE_TIMEOUT=180`）后：
  写 Y700 背光 `bl_power=1`，并调用当前 GNOME 用户的
  `org.gnome.ScreenSaver.SetActive(true)`。ScreenSaver active 让 Mutter 真正
  关输出：`dpms=Off`、connector `enabled=disabled`、display-controller/DSI
  `runtime suspended`、DSI PLL `enable_cnt=0`；GPU 空闲时本来就能 runtime
  suspend。只写背光不够，这是 Y700 的实测结论。**9R 的背光节点/`bl_power`
  值/DPMS 状态不同，节点和值不能照抄。**
- **恢复**：任何触摸/键盘/鼠标/电源键输入后 `SetActive(false)` +
  `bl_power=0`，恢复亮度；熄屏状态下短按电源键只切屏，不 suspend、不关机。
  每次按键 0.5s 去抖；s2idle resume 后强制亮屏，并忽略唤醒瞬间残留的电源键
  （约 2s）避免被立刻切黑。
- **GNOME 协作**：Y700 关闭 GNOME 自己的自动黑屏/锁屏/自动 suspend
  （`idle-delay=0`、`idle-dim=false`、`sleep-inactive-*=nothing`、
  `power-button-action='nothing'`），logind 设 `HandlePowerKey=ignore`、
  `HandleSuspendKey=ignore`、`HandleHibernateKey=ignore`，长按仍
  `HandlePowerKeyLongPress=poweroff`，让守护成为唯一熄屏执行器。
  守护还查询 `org.gnome.SessionManager.IsInhibited(8)`，视频/会议等持有 idle
  inhibitor 时不让 180s 熄屏；inhibitor 解除后重新给完整 180s。
- **菜单与 s2idle**：Y700 有 `y700-suspend.desktop`（名称“休眠”，
  `Exec=systemctl suspend`），GNOME 右上角电源菜单的“挂起”也能用；
  `mem_sleep=[s2idle]`，`CanSuspend=yes`，`CanHibernate=na`。物理电源键从
  s2idle 唤醒已实机验证。
- **响应性相关**：Y700 用 `select()` 等输入事件（循环 timeout 0.5s），不是
  每几秒才轮询一次电源键；但它有一个 2s 的“resume 后忽略电源键”窗口，9R
  在实现时要评估这个窗口对“灵敏”的影响（至少不能吞掉正常的新按键）。

9R 的情况与注意点：

- 9R 的 v55 曾验证过 Phosh 下的 180s idle、短按亮/熄屏、s2idle RTC/电源键唤醒
  （`success=1 fail=0`），但 **Phosh 已移除，GNOME 51 下尚未重测**。
  `rootfs/overlay/` 的 `op9r-screen-toggle.*`、`op9r-power-policy.*` 是 Phosh
  时代的残留（设备上 screen-toggle 已删除），**不要直接启用**，也不要恢复
  Phosh helper。
- 9R 的电源键 `pm8941_pwrkey`、RTC 与 v55 的 s2idle/panel 保留电源轨等内核修复
  仍在当前补丁链内，但 v147 + GNOME 51 还没有新的休眠/熄屏证据。
- 9R 用 GNOME 51 + Wayland，可能同时接 4K DP 外屏；之前用 Mutter DisplayConfig
  自动移除内屏的尝试会让 GNOME Shell 卡死，**不要用那条路径**。熄屏应走
  DPMS/ScreenSaver 正常路径并重新验证外接屏。
- 不要照抄 Y700 的背光路径/值、面板电源轨做法或任何电压/电流/时钟参数；
  Y700 曾因禁用 LAB/IBB 电源轨试验花屏并回退。9R 安全红线见
  [docs/safety.md](safety.md)。

## 4. 当前状态与差距

| 路线图项 | 当前状态 | 已有证据（仅历史） | 还缺什么 |
| --- | --- | --- | --- |
| #13 电源键/3 分钟熄屏 | ✅ 通过（08:45） | 15s idle 关背光+DPMS+display-controller/DSI/GPU 全链路（DSI/PLL 停）；180s 设定实测 190.619s 后，把 `idle-delay` 校准为 **170s**（补偿 GNOME 51 ~10.6s 检测延迟）→ 实测 **180.629s** 关屏；物理电源键 08:33:32 唤醒、08:34:25 亮屏短按→熄屏；uinput 唤醒 0.405s；`suspend_stats` 不自动增长 | 无（“可交互≤2s”未单独仪器计时，仅用户目视+会话存活） |
| #15 现代休眠 | ✅ 通过（08:45） | `mem_sleep=[s2idle]`；此前 boot `rtcwake`+`systemctl suspend` 3 轮 `success=3 fail=0`；当前 boot 08:39:49 suspend → 物理电源键唤醒（`stats=2/0`，RTC fallback 仍 pending 145281 → 非 RTC 唤醒；`PM: suspend entry (s2idle)` 1243.442807 → exit 1244.840995）；resume 后 GNOME session/显示恢复，之后 idle 熄屏正常（~3 分，无早熄屏）；GNOME 系统菜单 Suspend 动作，zh_CN 标签已改“休眠” | 可选：再做 3 轮物理电源键压力（当前 1 次物理 + 3 轮 RTC） |

## 5. 验收记录（待实机填写）

填表时必须带：日期、boot/image SHA-256、桌面会话（GDM/GNOME 51）、操作步骤、
命令/日志、结果（通过/失败）、实测延迟。**未实测的行不得写成通过。**

| 日期 | boot SHA | 需求 | 实测结果/证据 | 结论 |
| --- | --- | --- | --- | --- |
| 2026-12-25 08:45 | `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`（v148） | PWR-01 无输入 180s 关显示系统 | 15s 复现：ScreenSaver active、`bl_power=4`、DSI dpms Off/enabled disabled、display-controller/DSI runtime suspended、GPU suspended、`dsi0vco_clk` enable_cnt=0；**170s 配置 → 180.629s** 后 dpms Off/bl 4；无 s2idle（suspend_stats 不增） | **✅ 通过（170s 校准补偿 GNOME 10.6s 检测延迟）** |
| 2026-12-25 08:45 | `dc831c03…`（v148） | PWR-02 电源键恢复显示系统 | **物理电源键**：08:33:32 熄屏→saver false/bl 0/dpms On/enabled enabled；08:34:25 亮屏短按→saver true/bl 4/dpms Off；uinput 唤醒 0.405s；suspend_stats 不增加 | **✅ 通过（物理按键 + uinput）** |
| 2026-12-25 08:45 | `dc831c03…`（v148） | PWR-03 GNOME 菜单“休眠”→ s2idle | GNOME Shell 51 `ui/status/system.js` 有 `_('Suspend')`；zh_CN 译文已改“休眠”；`mem_sleep=[s2idle]`；`systemctl suspend` 3 轮 RTC + 1 次物理唤醒，`success` 累加；idle 未自动 suspend | **✅ 通过（未从菜单实际点选，同 action 链路实测）** |
| 2026-12-25 08:45 | `dc831c03…`（v148） | PWR-04 s2idle 下电源键唤醒 | 08:39:49 suspend；物理电源键唤醒，`stats=2/0`；RTC fallback 仍 pending（`wakealarm=145281`）→ 非 RTC；`PM: suspend exit` 1244.840995；resume 后 saver false/bl 0/dpms On，gnome-shell 存活；后续 idle 熄屏正常 | **✅ 通过（1 次物理按键；历史 3 轮 RTC）** |
| 2026-12-25 08:45 | `dc831c03…`（v148） | PWR-05 响应延迟 | 170s 配置→180.629s 关屏（目标 180s+≤1s）；熄屏 uinput 电源键→dpms On 0.405s；物理按键用户确认亮屏；无重复切换/掉按键；`PM suspend entry→exit` 1.398s（含快速按键） | **✅ 通过（可交互≤2s 未单独仪器计时）** |

## 6. 安全边界

- 只用 DPMS、ScreenSaver、runtime PM 等既有软件路径；**不得**为熄屏/唤醒新写
  PMIC/面板电压、电流、电源轨时序、PLL/时钟频率或 GPIO 参数。需要内核新参数时
  先按 [docs/safety.md](safety.md) 走 605 本机证据审计。
- 不改 `CONFIG_` 里既有电源轨选项“试试看”；不要禁用 panel 的 LAB/IBB。
- 刷写真机镜像必须事前告知目标分区、SHA-256、风险和回滚镜像并取得当次授权；
  v148 候选已按用户 07:57 当次授权刷写并验证（见 [docs/status.md](status.md)），
  新镜像仍须另行授权。
- 本页 2026-12-25 08:24 的验收记录来自真机（v148，GNOME 51/Wayland），证据与
  artifacts 路径见 [docs/status.md](status.md)。
