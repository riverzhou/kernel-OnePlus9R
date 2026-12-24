# OnePlus 9R v147 回归基线（2026-12-25）

**当前回归基线 tag：`v147-audio24-regression-baseline`**
（WSL 指向 `bd3d3ba74`，与审计 tag `v146-audit-20261225` 同一 commit）。
v147 是审计后代码的**干净重建 + 刷写 + 回归测试**结果；源码与 v146 功能一致，
没有新增功能改动。

## 干净重建

- WSL HEAD `bd3d3ba74`（42 commits from v7.3.10，分支 `op9r-7.3.10`，工作树干净）。
- `make clean`（O=/home/river/op9r/build-bringup-clean）→
  `scripts/wsl/build-kernel-bringup.sh` 重跑 `defconfig + lemonades-bringup.config
  + olddefconfig`。
- 第一次 `-j16` clean build 在 `vmlinux.unstripped` 链接阶段瞬时
  `Segmentation fault (core dumped)`（资源 96GB RAM/918GB 空闲，不是 OOM/源码错误）；
  **不重新 clean，`-j4` 重跑 34s 成功**。如遇同样问题用 `-j4` 重试。
- `.config` 与审计前/当前构建目录逐字节一致，12099 行，SHA
  `8322772a1e9c1ff2214b411f8cae87ce1a32b31b2cb1f40a59331a8d7db6e03b`；
  `CONFIG_SND_SOC_TFA9865=y`、Q6ASM 24-bit 配置不变。
- **v147 Image**：`8c61a11a54f197c96280e473e52aee9b9e17ee01fbd939bf713e94defc2bc8c8`
  （clean rebuild 重新生成 compile timestamp，故与 v146 Image `0cbb7593…` hash 不同；
  配置、源码未变）。
- DTB：`014c0d179c0aadde7e585651e21abf8d37cee0f185814fbb4e37597c6a401f91`
  （与 v146 相同）。
- wrapped gzip：`f0a5343a8e46ff38401b851a16875fab06840e2a5ebc2badf2f4fb008d1c2bd4`。
- artifacts：`artifacts/bringup-v147/`（Image-v147、DTB、resolved config、boot-v147.img）。

## 刷写

- 目标分区 `/dev/sde11`；刷前设备为 v146 boot
  `816fb78cc2f99a9cf83071980704eebd60b7cf5015cfd6be916f22916a684219`（已核对）。
- **v147 boot SHA-256**：
  `cda67f0ed1b77f083365f60bdafa0912fff94b207e96f81a2e7101c5ad71526f`
  （29,286,400 B），设备回读 == 此 hash；设备副本 `/root/boot-v147.img`。
- 回滚：`/root/boot-v146.img`（v146 旧同功能构建，SHA `816fb78c…`）、
  `/root/boot-v142.img`（16-bit 音频回滚，SHA `8cf3c82b…`）、
  `/root/boot-v135.img`、`/root/boot-v120.img`。

## 回归结果

### GDM 直连 ALSA（无 PipeWire）

- `aplay -D hw:0,0 /tmp/tone24-1k.wav`：FE `S24_3LE, 2ch, 48000`，返回0。
- `arecord -D hw:0,1 -f S24_3LE -c1 -r48000 -d3 /tmp/mic24-v147.wav`：返回0；
  文件 144000 samples / 3-byte；排除开头0.5s，RMS 0.109 满幅、峰值 0.176、
  FFT 主峰 1000Hz（`artifacts/audio-tests/mic24-v147-direct.wav`）。
- **S16 回退**：`aplay -D hw:0,0 /tmp/tone-1000.wav` 返回0；
  `arecord -D hw:0,1 -f S16_LE ...` 返回0（`mic16-v147-fallback.wav`，
  16-bit、主峰1k）。直连 24-bit 与16-bit均正常。
- 直连后 uptime 37.97s，未重启，boot SHA 仍 cda67…。

### 登录后 PipeWire/UCM（正常路径）

- `pw-play --target=50 /tmp/tone24-1k.wav` + `pw-record --target=51 --format s24 -n144000`。
- `/proc`：capture FE `S24_3LE, 1ch, 48k`，playback FE `S24_3LE, 2ch, 48k`。
- ASOC state：
  - `MultiMedia2 Capture S24_3LE 1ch` → `WCD Capture BE S24_LE 1ch`；
  - `MultiMedia1 Playback S24_3LE 2ch` → `Speaker Playback BE S24_LE 2ch`。
- `pw-record --format s24` 产出 432,044 B / sw=3 / 144000 samples / WAV 24-bit
  （`artifacts/audio-tests/mic24-v147-pw24.wav`）；去除开头0.5s后1k为主峰
  （RMS≈0.0046，max0.011，无削波）。
  （`pw-record -n` 在这组 v146/v147 环境里写出完整文件后返回1；日志无错误，文件
  长度/格式/数据完整——这是现有 pw-record 行为，不是格式失败。）
- 5×150ms 24-bit 1kHz 短音（`bursts24-1k-5.wav`，音量1.0）：用户确认 **“一切正常”**
  （包括 GNOME 声道测试）；没有 pop/破音/异常静音。
- 关闭/重开后无重启；v147 boot SHA 保持 cda67…。

## 结论

**v147 是审计后代码的可用回归基线：** 24-bit 播放/录音（ALSA 直连与正常
PipeWire/UCM）、S16 回退、起停/GNOME 声道均通过；硬件 hash 与备份完整。
后续若再修改 kernel，必须从 `bd3d3ba74` 或 v147 tag 起，按
`docs/kernel-audit-2026-12-25.md` 的 `git am --keep-cr` 规则重建补丁。
