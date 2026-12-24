# OnePlus 9R v146：全链路 24-bit 播放与录音

日期：2026-12-25（Asia/Shanghai）。**v146 是当前音频基线**。
v142（扬声器 + 麦克风 16-bit）与 v135（TFA9874 扬声器）的验证结论继续有效；
v146 在其上把 Q6ASM/PipeWire 正常路径升级为 **24-bit PCM**。

> **审计后更新**：当前 WSL HEAD 为 `bd3d3ba74`（tag `v146-audit-20261225`，
> 42 commits）；v146 功能点仍 `8c63ea721`（tag `v146-audio-24bit-baseline`）。
> 本文下面 full/display 的旧 hash（`1ffbf406…`/`558cb00b…`）及
> “git apply --check”说法是 pre-audit 记录。审计后 full=42/display=40，
> 用 `git am --keep-cr` 复现到 HEAD；当前权威 hash 与验证见
> [kernel-audit-2026-12-25.md](kernel-audit-2026-12-25.md)。v146 增量 patch
> `1fc6e161…` 本身未变。

## 结论

- **正常 PipeWire/UCM 播放：FE `S24_3LE`（2ch/48k） → Speaker BE `S24_LE` →
  MI2S SD1 / 3.072MHz → TFA9874。** 用户确认：24-bit 1kHz 听到且声音正常；
  5 次 150ms 起停“听到了，声音正常”；**GNOME 声道测试正常**。
- **正常 PipeWire/UCM 录音：MultiMedia2 Capture FE `S24_3LE`（1ch/48k） →
  WCD Capture BE `S24_LE`（1ch）→ Q6AFE CDC DMA TX3 ← TX DMIC1。**
  `pw-record --format s24` 写出的真是 24-bit packed WAV（432,044 B，
  sampwidth=3，144000 samples @48k），回环稳态 1kHz 主峰清楚
  （归一化幅度≈0.0058；峰值受已知启动瞬态影响 max≈0.87，稳定后<0.04）。
- **Q6ASM 走 V4 分支（ADSP API version=0；`V5` 只用于 api_version≥2）**：
  `bps=24, sample_word_size=24`；`MEDIA_FMT_UPDATE` / `enc_cfg` 返回均为 0；
  `trigger start/stop`、close 全部成功。播放/录音双向同时开也稳定，无重启。
- **S16 回退仍保留**：v144（GDM，无 PipeWire）直连 S16_LE 播放/录音均返回0
  （录音回退 RMS 5208 int16）；v146 的 DAI 仍声明 S16_LE；直连 S16 在登录后被
  PipeWire占用会报“设备或资源忙”，这是正常占用，不是回退损坏。
- 24-bit **32-bit 前端（S32_LE）** 也在 v144 被证明可用；但 PipeWire 会优先选
  S32_LE，所以 v145/v146 将 **FE playback 的 S32_LE 广告删掉**，让正常路径
  严格协商到 S24_3LE。32-bit PCM 不是本目标；如将来需要可显式加回并做兼容策略。

## 基线与提交

- WSL HEAD **`8c63ea721`**，tag **`v146-audio-24bit-baseline`**（分支 `op9r-7.3.10`）。
  v142 的 `2656d271c` 之后新增 5 个提交（见下）。
- **v146 boot**：SHA-256
  `816fb78cc2f99a9cf83071980704eebd60b7cf5015cfd6be916f22916a684219`
  （29,286,400 B）；Image
  `0cbb7593fa9bc28007809c15a4e734c9e6f2173be743b7f7c97668da6bb1c2c1`；DTB
  `014c0d179c0aadde7e585651e21abf8d37cee0f185814fbb4e37597c6a401f91`
  （DTB 与 v142 相同）。
- **回滚**：`/root/boot-v142.img`（16-bit 扬声器+麦克风已验证基线，
  SHA `8cf3c82bd136fa9824f1e5fb44cac163e79bef886295751ce8579d30141cff8a`），
  `/root/boot-v135.img`，`/root/boot-v120.img`。
- 补丁：`patches/v146-audio-24bit.patch`（v142→v146，5 commits，SHA-256
  `1fc6e161f45a3f57e5d7b61fad22a9533d2679f4fc8fc7a91f052b79d7146e9e`）；
  full patch 41 commits SHA
  `1ffbf40661b3766abddc419243441f8bf9ffd5e93e0a06d80c6db972ac96a9b6`；
  display-series 39 commits SHA
  `558cb00b50fc6739e9eb8b67e3b2e2117fbe87a5f022c052fc16fcb74a422cff`。
  在干净 v7.3.10 / 4f76d7114 / v142-audio-mic-baseline 上 `git apply --check` 通过。

### 5 个提交

1. `532714135` `audio: drop S16-only Q6ASM workaround before 24-bit V4/V5 backport`
   — 仅恢复 q6asm-dai 的上游格式声明，为 upstream 修复让路（v135 的 S16-only 是
   对 V2 错位 −48dB 的 workaround，现在可移除）。
2. `ac0317b6b` upstream `f29b683543cc` `ASoC: qcom: q6asm: fix 24-bit PCM level via media format V4/V5`
   — 原生修复。
3. `676e0c8e3` upstream `e03e85ff7500` `ASoC: qcom: q6dsp: add S24_LE and S32_LE to MI2S playback DAIs`
   — Tertiary MI2S BE 正式声明 S24_LE/S32_LE；q6routing S32→32bit。
4. `9b4290722` **本机** `audio: use S24_LE CDC DMA BE when Q6ASM capture negotiates S24_3LE`
   — 在 `sm8250_be_hw_params_fixup()`：WCD/VA Capture 且 FE mask 含 S24_3LE 时，
   清 mask 并设 CDC DMA BE=S24_LE（CDC DMA DAI 只支持 S24_LE，不是 S24_3LE）；
   S16 FE 仍走原 S16 BE。
5. `8c63ea721` **本机** `audio: prefer S24_3LE on Q6ASM playback FE (omit S32_LE from DAI)`
   — 只从 FE playback 的 `snd_pcm_hardware` 与 DAI 格式移除 S32_LE；这样 PipeWire
   在 S16/S24 中选 S24_3LE，而非优先 S32。capture 的 S16|S24_3LE未改。

## 根因（为什么会“无声”）

原先 `q6asm` 对 LINEAR_PCM 一直发送
`ASM_MEDIA_FMT_MULTI_CHANNEL_PCM_V2`。V2 没有 `sample_word_size`；DSP 默认
word_size=32、24-bit 样本 MSB 对齐，而 ALSA S24_LE 是 LSB 对齐 → 约 −48dB。
TFA 状态（PLL/CLKS/AMPE/MANSTATE/TDMERR）在 v131 都健康却无声，就是数据被
按错误格式解释。Sm8250 同类设备也报此问题（armada issue #1030）。
上游补丁改为 V4/V5：V4 在 api_version<2 或未查到（0）时使用，带 sample_word_size；
V5 仅 api_version≥2（db845c 实测 API1/V4；本机 API0→V4 实测）。
上游最终还去掉了不能零拷贝的 S24_LE，改用 packed **S24_3LE** 或 **S32_LE**。
参考资料：
- https://lkml.indiana.edu/hypermail/linux/kernel/2611.3/08304.html
- https://lkml.indiana.edu/hypermail/linux/kernel/2611.3/08302.html
- https://lkml.indiana.edu/hypermail/linux/kernel/2611.3/09486.html (Mark Brown applied for-7.5)
- https://github.com/armada-os/armada/issues/1030

## 实测证据

### v146 最终（无诊断打印）

同时运行（正常登录后 PipeWire/UCM）：

```text
CAPTURE_HW: format S24_3LE, 1ch, 48k
PLAY_HW:    format S24_3LE, 2ch, 48k
MultiMedia2 Capture: Format S24_3LE, Channels 1, Rate 48000
  Backends: WCD Capture  Format S24_LE, Channels 1, Rate 48000  (start)
MultiMedia1 Playback: Format S24_3LE, Channels 2, Rate 48000
  Backends: Speaker Playback Format S24_3LE, Channels 2, Rate 48000 (start)
```

- 文件 `artifacts/audio-tests/mic24-v146-pw24.wav`：`sw=3,n=144000,sr=48000,
  size=432044`；去掉开头0.5s后的 FFT 1000Hz 主峰归一化约0.0058；
  0.5s后 RMS 约0.0056；max0.207来自开头启动瞬态（与v142已知问题一致）。
- v145（诊断 build，同一格式语义）日志直接证明：
  `OP9R-24BIT: media_fmt fmt=V4 api=0 rate=48000 ch=2 bps=24 word=24`;
  `media_fmt sent ret=0`; `enc_cfg fmt=V4 ... ch=1 bps=24 word=24`;
  `enc_cfg sent ret=0`; 播放/录音双向同时 trigger=1 ret0、close 各阶段完成。
- **v146 听感**：用户确认播放24bit 1kHz“听到了，声音正常”；5次150ms 24-bit
  短音“听到了，声音正常”（无 pop/破音/异常静音）；**GNOME 声道测试正常**。
- 音量梯度（v145 24bit连录）：30%/60%/85%/100% 的1k归一化幅度约
  0.0048 → 0.034 → 0.083 → 0.127，逐级递增，无异常静音/削波；10%在该声学回环
  法下低于底噪分辨力（v135原16-bit梯度10%已通过；音量控制路径未变）。
- 直连 ALSA：v144 在 GDM 无 PipeWire 时 `aplay -D hw:0,0` S24_3LE 成功、
  `arecord -D hw:0,1 -f S24_3LE` 成功，录 3s 1kHz（`mic24-v144.wav`，RMS≈0.103
  满幅、峰值≈0.18，除启动瞬态）；S16直连 `aplay/arecord -D hw:*` 也返回0
  （`mic16-v144-fallback.wav`）。

## 一次重启事件（必须保留的记录）

- v143（上游补丁刚回移、无诊断）在 GDM 首次直连 `aplay S24_3LE` 时，用户先听到
  声音，随后设备自动重启一次。开机日志/`pstore` 没留下 panic 记录；上一 boot
  的 journal 未落盘（可能硬复位），没有 oops/kernel panic 证据。
- 这次测试的脚本在 `aplay` 后还执行了 **`cat /sys/kernel/debug/regmap/*/registers`**，
  该命令卡住直到主机 20s timeout。v144 起所有受控测试不再读该通配 debugfs，
  连续做了多次 S24_3LE 播放、录音与双向同时流，均未再重启（v144/v145/v146）。
- 因此**重启与24bit音频代码的因果关系未证实**；高度怀疑是 unbounded regmap
  debugfs 读取。操作注意：**不要 `cat /sys/kernel/debug/regmap/*/registers`**；
  若需读特定 codec 寄存器，用明确的单设备文件并限时。后续若重现，先保留现场。

## 仍未解决 / 边界

1. 麦克风开头约 6–8ms 满幅启动瞬态仍在（v142 已知；与格式无关）。
2. 本次仅验证 **48kHz 48k**。虽然 Q6ASM 支持更高采样率，TFA/tfa9865 DAI
   rate 仅 48k（当前 TFA DAI .rates=48000）；不宣称 hi-res 96k。
3. 只验证 **24-bit（S24_3LE）在正常 PipeWire 路径**；32-bit FE 已在 v144 证明
   可用但 v145/v146 主动不广告以让 PipeWire 选24。如需32需恢复 S32广告/规则。
4. 听筒/耳机/外接与 v142相同（听筒=上方扬声器，已由左声道测试；用户无
   USB-C耳机/转接头，无法测耳机）；蓝牙、通话、长时热负载仍未测。
5. 启动早期（约3.8s）有 `q6afe AFE failed to vote (3)` / pm_clk -110 日志；
   出现在登录和所有24bit测试前，后续播放/录音正常；不是本次24bit回归，
   但未彻底归类。
6. 用户态应用若要把24bit写文件，`pw-record` 默认 client format 是 **s16**；
   必须 `pw-record --format s24` 才得到24-bit WAV（硬件 FE 仍 S24_3LE，默认
   文件s16只是PipeWire图转换到客户端）。如用户用其它录音应用，需确认其格式。

## 证据文件

- 24-bit 源：`artifacts/audio-tests/tone24-1k.wav`、`tone24-1s.wav`、
  `bursts24-1k-5.wav`、`left24-440.wav`、`right24-660.wav`（24-bit packed）
- 直连 ALSA 24-bit 录音：`mic24-v144.wav`（RMS≈0.103 norm，1k）
- 正常 PW 24-bit 双向：`mic24-v145-pw24.wav`、`mic24-v146-pw24.wav`
- 24bit 音量梯度：`mic24-v145-vol-ladder.wav`
- 16bit 回退：`mic16-v144-fallback.wav`
- 早期 16-bit 基线：`mic-v142-voice2.wav`、`mic-v142-pw-loop.wav` 等

## 结论一句话

**v146 已把正常 PipeWire/UCM 的播放和录音都实测为 Q6ASM V4 24-bit
（FE S24_3LE → BE S24_LE），并有真实声学的 1kHz 回环、24-bit WAV、音量梯度
和用户听感/GNOME 声道测试确认；保留 v142 16-bit 回滚与 S16 能力。**
