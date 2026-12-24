# OnePlus 9R 内核补丁与配置审计（v146，2026-12-25）

审计对象：Linux 7.3.10 内核树 `/home/river/op9r/linux` 的 `v7.3.10..HEAD` 全部
内核补丁；Windows 仓库 `patches/` 当前链；`kernel/configs/lemonades-bringup.config`；
`kernel/dts/sm8250-oneplus-lemonades.dts`。本文是审计后的唯一现基准记录。

## 结果摘要

- **功能代码没有回退**：审计后 WSL HEAD **`bd3d3ba74`**（tag
  **`v146-audit-20261225`**，42 commits from v7.3.10）。新增加的只是
  `arch/arm64/configs/lemonades-bringup.config` 的过时注释修正和删除一个重复
  `CONFIG_QCOM_RPROC_COMMON`；重新编译的 **Image 仍为
  `0cbb7593fa9bc28007809c15a4e734c9e6f2173be743b7f7c97668da6bb1c2c1`**、DTB
  `014c0d179c0aadde7e585651e21abf8d37cee0f185814fbb4e37597c6a401f91`，与 v146
  完全相同。**无需重新刷机**。
- `defconfig + arch/arm64/configs/lemonades-bringup.config + olddefconfig`
  （正确 `CROSS_COMPILE=aarch64-linux-gnu-`）重建的 `.config` 与构建目录
  `/home/river/op9r/build-bringup-clean/.config` **12099 行逐字节一致**；
  删除重复 symbol 后 merge_config 不再报 `QCOM_RPROC_COMMON redefined`。
- 审计发现并修复了以下真实差错（不是“全部通过”式审计）：
  1. Windows 的 config/DTS 快照过时：config 还写 `CONFIG_SND_SOC_TFA987X=y`，
     缺 `CONFIG_SND_SOC_TFA9865=y`；DTS 快照 1579 行，缺 v135 TFA 与 v142
     DMIC/MIC BIAS routing/input-enable（WSL 最终 1614 行）。已同步最终快照。
  2. `kernel/configs/lemonades-bringup.config` 头注释仍称“first-stage，无
     touch/panel、charger、audio、Wi-Fi/BT、GPU”，充电注释仍说
     `USB_ROLE_DEVICE` gate；实际早已包含这些驱动，且 CHG_EN 是 TCPM
     power-sink `ONLINE` gate。已修正注释并删除重复 `QCOM_RPROC_COMMON`。
  3. **Windows core.autocrlf 破坏补丁字节**：v135 patch 的 `tfa987x.c` 删除 hunk
     内容为 CRLF，被 Windows 归一化成 LF 后 `git am` 在 `tfa987x.c:1` 失败；
     且文档记录的 sha 与 repo blob sha 不同。已加 `.gitattributes`
     （`*.patch -text`、kernel config/DTS `eol=lf`），从 WSL `format-patch`
     按原始字节重新导出 full/display/v120/v135/v142/v146，另导出
     v146→audit 的 v147 增量。
  4. 文档曾写 full/display“`git apply --check` 通过”，但 **mailbox 系列必须
     `git am` 才能证明最终树**：`git apply` 一次喂整个 mailbox 时，同文件先
     创建后删除的 tfa987x.c 会残留（即使 apply 返回成功）。文档与审计证据统一
     改用 `git am` / `git am --keep-cr`。
  5. `docs/status.md` 一处私人 IPv4 + SSH 端口（无密码）已移除；tracked 文件
     无设备序列号/密码/私钥。
- 证伪/排除：mutter 的 `gir1.2-mutter-51` APT broken 是用户态包版本漏配套
  （已另修，见 `gnome-coldboot-plane-ownership.md`），不是内核补丁；无其它
  未决 patch 应用错误。
- **边界**：`v111-dp4k60-pd27w-gate.patch` 与 `v116-dp4k60-pd15-27w-nonpd-stock.patch`
  是 v110/v111 时代的历史 plain diff（不是 mailbox，不在当前链）；其旧基底
  commit 不在当前 WSL 历史，`v116` patch 在 v116 parent 上 `git apply --check`
  也失败。README 已标为 v110→v116 历史：**不要用它们重建 v146**；当前链用
  v7.3.10 + full，或 v116-baseline 起用后续增量。

## 当前链补丁 hash（git index/blob == WSL raw？全部一致）

`.gitattributes` 的 `-text` 保留原始 CRLF，staged blob 与 WSL `format-patch`
字节完全相同；以下为 git blob sha256（也是工作树 raw sha）：

| patch | commits | sha256 |
|---|---:|---|
| `op9r-7.3.10-bringup-full.patch` | 42 | `a2c105a6404dc6a1751f0ff13a4d4922e57c0060bc414479b87591a52dbfe8b6` |
| `op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch` | 40 | `05b4ba299a05e8ba322c8158e9efda85e47f5b79b73b0ff80b380c9b50d17c13` |
| `v120-dp-altmode-dynamic-pd.patch` | 2 | `f75fde7500a20c100f031a1d524ff20758a54a498da6835647d092d92794f07f` |
| `v135-audio-speaker.patch` | 1 | `f77dd70f1155b1afe6656c150c4d462b004227f296f90dfb51719b77369cfff4` |
| `v142-audio-mic.patch` | 1 | `5f78c33c9869bb1edbf8ef63583333419aa42102b6fafeb081108339517ebc53` |
| `v146-audio-24bit.patch` | 5 | `1fc6e161f45a3f57e5d7b61fad22a9533d2679f4fc8fc7a91f052b79d7146e9e` |
| `v147-audit-config.patch` | 1 | `bfc79e8cdade446b45343f1918663b1145b956cea3caf89ba2a86ea37629657b` |

旧值 `1ffbf406…`（full）/`558cb00b…`（display）/`4229e6f4…`（v135 blob）等
是 EOL 归一化前的错误记录；历史页面中的这些旧 hash 只代表当时，不再对应当前
文件。当前权威值是上表。


## 应用验证（实际执行）

```text
# full / display（mailbox）
v7.3.10 + op9r-7.3.10-bringup-full.patch → git am --keep-cr → 42 commits → diff vs
  HEAD bd3d3ba74 = 0
4f76d7114 + display-series → git am --keep-cr → 40 commits → diff vs HEAD = 0

# 增量链（从 v116-baseline）
v120 (2 commits) + v135 (1) + v142 (1) + v146 (5) + v147 (1)
  → git am --keep-cr → 10 commits → diff vs HEAD = 0
```

- **必须用 `git am` 验证 mailbox 最终树；`git apply --check` 不能代替。**
- **v135/后续增量必须 `git am --keep-cr`**：v120 的 `tfa987x.c` 是 CRLF，mailinfo
  默认剥 CR 会导致 v135 删除 hunk 失败；`--keep-cr` 从 v120 应用 v135 已实测
  diff=0。full 系列在 v7.3.10 上一个 mailbox 连 `git am`（raw bytes）也得到 42
  commits/diff0。
- 增量逐项核对：v120 2 提交、v135 1、v142 1、v146 5、v147 1，分别从各自 tag
  起通过；v116→v120 raw/旧 LF blob 的 v120/v142/v146 均 diff0（v135 必须在
  raw CRLF + `--keep-cr`）。
- Windows 仓库中所有当前 raw patch 的 `git show :file | sha256sum` 与上表一致。

## 源码/配置质量

- `git diff --check v7.3.10..HEAD`：0 行。
- `checkpatch.pl`（`--no-tree --terse`）：全系列 **0 errors, 28 warnings**；
  v142→HEAD 音频增量 **0 errors, 1 warning**（block comment 风格）。均是风格
  警告，无新增逻辑错误。
- `git grep OP9R-24BIT`：0 结果（诊断 commit 已 rebase 丢弃，仅有 upstream
  `dev_dbg` 一条正常）。
- 配置快照与 WSL 最终文件 `cmp` 相同；hash：
  - `kernel/configs/lemonades-bringup.config`：
    `a06e131d97da4de1c866e33fe6dbb2d53ae588e91b1ef12fe3c8720655d96361`
  - `kernel/dts/sm8250-oneplus-lemonades.dts`：
    `de71bc29f1268d4ca2cacb5cd0163889f8744b45362f510a51adde9f40f6e893`
  - `kernel/dtb/lemonades-noop-overlay.dts`（未变）：
    `a4071407575e9da86abe4170d087fed108e5e231daa5e952fffc0e3c35041abc`
- 重建 config：`defconfig + fragment + olddefconfig`（ARCH=arm64,
  CROSS_COMPILE=aarch64-linux-gnu-）得到 12099 行 `.config`，与构建目录
  **CONFIG_EXACT_MATCH**；构建出的 Image/DTB hash 与 v146 一致。
- tracked 隐私扫描：`git grep` 未发现 `192.168.*`、`:2211`、`sshpass`、私钥、
  `-pw `、设备序列号；`docs/status.md` 唯一 IP+端口已删除。

## 快照同步脚本

`scripts/wsl/sync-kernel-sources.sh` 会把
`kernel/dts/sm8250-oneplus-lemonades.dts` 和
`kernel/configs/lemonades-bringup.config` 复制到 WSL
`arch/arm64/boot/dts/qcom/...`、`arch/arm64/configs/...`。本次已把 Windows
快照更新为 WSL 最终字节（LF），所以该脚本以后执行是 **no-op**，不会再把
TFA987X 旧配置或缺少 audio-routing 的旧 DTS 带回来。审计后 `cmp` 已确认一致。

## Tag / 回滚

- WSL `v146-audio-24bit-baseline` = `8c63ea721`（v146 功能代码）。
- WSL **`v146-audit-20261225` = `bd3d3ba74`**（当前 HEAD；本审计新增 1 commit）。
- Windows 仓库最终 tag 同为 `v146-audit-20261225`（推 origin 与 github）。
- 回滚仍为 `/root/boot-v142.img`（16-bit 功能回滚）、`/root/boot-v135.img`、
  `/root/boot-v120.img`；设备当前 v146 boot hash
  `816fb78cc2f99a9cf83071980704eebd60b7cf5015cfd6be916f22916a684219`（审计后
  重建结果同一 Image，无需重新刷）。

> **后续 v147 回归（2026-12-25 07:05）**：在 `bd3d3ba74` 上做 `make clean` +
> clean build 并重新刷机；Image 因 compile timestamp 变为
> `8c61a11a…c2bc8c8`，DTB 不变；新 boot
> `cda67f0ed1b77f083365f60bdafa0912fff94b207e96f81a2e7101c5ad71526f`。
> 直连/PipeWire 24-bit、S16 回退、5×起停、GNOME 声道测试通过，用户确认
> “一切正常”。新 tag `v147-audio24-regression-baseline` 与审计 tag 同一
> commit；详见 [v147-regression-baseline.md](v147-regression-baseline.md)。
