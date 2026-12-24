# GNOME 51 自动关闭内屏实验失败记录（2026-12-24）

状态：**失败，已回滚；没有安装成系统服务，不要自动重试。**
相关：`docs/gnome-coldboot-plane-ownership.md`、`docs/pd27w-dp4k60.md`、`docs/status.md`。

## 目标与尝试

用户要求“插上外屏自动关闭内屏，拔掉自动恢复”。初步方案是一个 GNOME 用户态
DisplayConfig 脚本：轮询 `/sys/class/drm/card0-DP-1/status`，当外屏 connected 时
调用 `org.gnome.Mutter.DisplayConfig.ApplyMonitorsConfig`（method=1 temporary）
移除 `DSI-1` logical monitor，只保留 `DP-1`；外屏断开时反向调用，只恢复 DSI。
该方案只读 DRM 状态，不触碰 DRM/backlight/regulator 写接口。

设备 v116、GNOME Shell 51.0-2ubuntu3、**已经应用 Mutter MR !5055 的本地库**。
脚本用 river 的 session bus 调用；一开始成功：

- `ApplyMonitorsConfig` 返回成功，Mutter 状态显示 `DP-1` 为 `(0,0,scale 2.0,
  primary)`，`DSI-1` 从 logical monitors 消失；
- `/sys/class/drm/card0-DSI-1/enabled=disabled`，`card0-DP-1 enabled`；
- 但紧接着用户目视“内屏彻底黑（背光也无），外屏黑但有背光”，随后桌面消失，
  我这边的 SSH 转发端口也不通，只能由用户强制重启。

## 现场证据

重启后读上一 boot（`journalctl -b -1`）：

- 没有任何 kernel panic/oops/GPU fault/watchdog 记录；不是内核或 PD/电源故障。
- 在应用 DP-only 的同一秒（22:49:08）：

  ```
  gnome-shell[5196]: Can't update stage views actor unnamed [ClutterActor] is on
                      because it needs an allocation.   (×5)
  gnome-shell[5196]: JS ERROR: Error: Argument string may not be null
      _packVariant@.../GLib.js:84
      _setState@.../gnome-shell/misc/brightnessManager.js:209
      _saveBrightnesses/.../brightnessManager.js:250
      @.../gnome-shell/ui/init.js:20
  ```

- 此后日志中没有正常的 shell 继续工作/渲染记录；22:50:04 用户重启，进入新 boot。
- 约 22:49:28 起的日志还暴露了一个真正的 Phosh 遗留：`op9r-screen-toggle.service`
  仍装着，它每 2s 重启并因 `pwd.getpwnam("phosh")` 不存在而失败；该服务原本就是
  Phosh 时代的触摸唤醒 helper，与本次 DP-only 无直接因果关系，但已一并删除（见
  `docs/status.md` 2026-12-24 晚清理记录）。

## 结论

在 v116 的 GNOME 51（即使 Mutter 已有 MR !5055 plane-ownership 修复）下，
用 DisplayConfig **直接移除内屏 logical monitor** 会让 gnome-shell 进入
`Can't update stage views ... needs an allocation` + brightnessManager JS 异常/卡死，
导致整机桌面不可用。原由不够清楚：这可能是 Mutter/Shell 监视器移除路径的上游 bug，
或临时 DP-only 配置与本地亮度管理的交互；需要进一步缩小（例如从 GNOME 设置
“Single Display”是否复现、是否只关背光/DPMS、不同 scale 等）。当前不可作为
自动特性上线。

## 回滚/现状

- 自动配置通过 `ApplyMonitorsConfig(method=1)` 是**临时**的，重启后消失；
  用户重启后 GDM/双屏恢复正常，v116 内核/boot 分区没有改动。
- 脚本当时只在设备的 `/tmp`，**没有安装**到 `/usr/local/bin` 或 systemd，
  `/etc/systemd/user/...` 也没有 unit；重启后 `/tmp` 已被清掉。用户态没有残留。
- 仓库的失败草稿曾短暂放在 `scripts/gnome/`，已移到 ignored 的
  `artifacts/failed-auto-internal-off/`，不进入 git/不进入安装流程。
- 如果以后要再做，必须先查清 Shell 的 brightnessManager/stage-view 失败条件，
  以一个可手动回滚的低风险方式验证（例如只关背光/DPMS，或用 GNOME 设置的
  “Single Display”路径），并把“拔外屏 → 恢复内屏”的物理拔插测试完成；
  绝不能直接安装本次脚本。

## 额外更正：1080p 测试状态

用户报告把外屏设为 1080p60 后，22:46:57 的 `dp_debug` 读到 `active=1920x1080、
refresh=60`；但 22:49:37 再读已回到 `3840x2160@62`（Mutter/DisplayConfig 也认
4K@61.998 为 current）。GNOME 可能在“保留更改”超时后自动回退；因此那次跨越
时间窗口的 BQ 采样不能完整归因于 1080p 负载，之前“1080p 没改善”的说法不可靠。
需在用户确认“保留更改”且 `dp_debug` 持续为 1080p 时重新测量充电。
