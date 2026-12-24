# OnePlus 9R：全链路 24-bit 可行性评估（v142 基础上）

日期：2026-12-25。基线：v142（`2656d271c`，tag `v142-audio-mic-baseline`）。
本页只做评估，不改当前已验证的 16-bit 播放/录音配方。

> **后续调研更新**：本页“根因未知”的早期判断已被推翻。2026-11-26 上游已合入
> V4/V5 media format 修复（`f29b683543cc`）— V2 缺 `sample_word_size` 导致 24-bit
> 错位约 −48 dB；MI2S BE 24/32 支持为 `e03e85ff7500`。完整证据、方案、计划见
> [audio-24bit-plan.md](audio-24bit-plan.md)。最终结果见
> [audio-24bit-v146.md](audio-24bit-v146.md)（v146 已实测完成全链路24-bit）。

## 结论（TL;DR）

- **当前有效链路：PipeWire → Q6ASM FE `S16_LE` → Q6AFE Speaker BE `S24_LE`
  → MI2S SD1，BCLK 3.072 MHz → TFA9874 32-bit TDM 槽。**
  16-bit 是当前已验证的前端格式，**不是被证明的硅极限**。
- **全链路 24-bit 有可能，但没有把握在不深挖 ADSP/Q6ASM 的情况下完成**：
  24-bit 不是改一两个格式掩码就能打开。最直接的 FE24/BE24 实验已经做过：
  TFA PLL/CLKS、AMPE、MANSTATE、TDMERR 全部正常，**输出完全无声**。
  这说明在 Q6ASM/ASM 或 Q6AFE 到 TFA 之间有一个尚未定位的 24-bit 数据路径问题。
- **24-bit 录音（capture）比播放更可能成功**：之前的“S24 capture 垃圾数据”是
  在 v142 补 `audio-routing`/MIC BIAS1 之前测的（当时静音本来就无数据），
  这个结论对 S24 不成立，**必须先重新测**。若 Q6ASM capture24 正常，只需恢复
  capture 的 S24 能力并让 PipeWire 协商 24。
- **32-bit 不建议作为近期目标**：当前 mainline `q6asm-dai` 只声明/处理 S16_LE、S24_LE；
  强制 S32 FE 会直接 `stream reg failed ret:-22`。要到 32-bit 需要扩展前端的
  DAI 格式/ASM API 支持并确认 SM8250 ADSP 固件接受 S32；目前没有任何成功证据。
  24-bit 数据放进 32-bit 的 TDM 槽已经由 BE S24 + 3.072MHz 实现，所以“32-bit 槽”
  不等于还需要 32-bit PCM。

**工作量粗估**：如果 Q6ASM/ASM 的问题有明确驱动修复点，24-bit 播放+录音全链路
约 **1–3 个工程日**（含构建、多次刷机/重启、回归、文档）；如果 ADSP/Q6ASM 24-bit
路径在现有固件/驱动中确实不接受，可能 **3–5 天仍找不到双工方案，甚至被固件阻塞**。
目前不能给出“只改 X 就能 24bit”的承诺。

## 逐段状态

| 阶段 | 24-bit 现状 | 证据/判断 |
|---|---|---|
| PipeWire → ALSA FE（MultiMedia1/2） | **当前人为限制 S16** | v135 把 `q6asm-dai` 的 `snd_pcm_hardware` 与 `Q6ASM_FEDAI_DRIVER` 播放/捕获格式掩码收成 S16_LE。去掉限制后 ALSA/PipeWire 可协商 S24_LE。 |
| Q6ASM FE → ASM | **代码看起来支持 24，实际未出声** | `q6asm_dai_hw_params` 会把 S24_LE 映射为 `bits_per_sample=24`，并传 `q6asm_open_write/read` 与 `q6asm_media_format_block_multi_ch_pcm`；上游 DAI 格式原为 S16|S24。v131（FE S24、SD1、BE S24、3.072MHz）TFA 状态全部健康但完全无声。 |
| Q6ADM 路由 | 没有显式位宽字段 | 只做端口矩阵连接；24-bit FE 到 BE 不需要额外格式开关。不是首要嫌疑。 |
| Q6AFE Speaker BE（TERTIARY_MI2S_RX） | **能工作在 S24_LE（当前 BE 就是 S24）** | 当前 S16 FE → S24 BE → 3.072MHz/SD1 已有声；说明 `q6afe_i2s_port_prepare` 在 bit_width=24/channels=2 时能输出有效 TDM 数据。 |
| Q6AFE CDC DMA（DMIC capture） | 未在 routing 修复后重测 S24 | vendor `msm_dai_q6_cdc_dma_hw_params` 支持 S16/S24/S32 并写 `bit_width=24`；mainline `q6dma_hw_params` 同样有 `params_width`。 |
| TX/VA macro、DMIC、pinmux | 与位宽无冲突的明确限制未见 | v142 routing 修复后有真实信号；DMIC/TX macro 的 DAI 格式通常 S16..S32；需在 capture 24 测试时核对 `TX_CDC_DMA_TX_3 hw_params`。 |
| TFA9873/TFA9874 DAI | **支持 S16_LE、S24_LE、S32_LE** | backport 的 `tfa9873_dai` 三格式都声明；没有 `.hw_params`（TDM 由容器/BE 决定）。容器 `TDMSLLN/TDMSSIZE=31` 按 32-bit 槽配置。TFA 不是首要卡点。 |
| MI2S 时钟 | 3.072MHz = 48k×2×32 | v130/v131 已确认；1.536MHz 会使 TFA 约 0.4s 后掉 AMPE，2.304MHz 被 Q6AFE `set_sysclk` 拒绝 `-22`。 |

## 已做过、与 24-bit 直接相关的实验

1. **v130（FE S24、SD0、3.072MHz）**：TFA PLL/CLKS/AMPE/MANSTATE 正常，
   TDMERR=0，但 SD0 数据线无声；→ 数据线改为 SD1。
2. **v131（FE S24、SD1、3.072MHz、BE S24）**：
   - GDM 直接 `aplay hw:0,0` 的 **16-bit WAV** 出声（此时 FE 实际 S16）；
   - 登录 PipeWire 后 FE 是 **S24_LE**：TFA 状态健康（`0x00=0x18` AMPE、`0x11=e2c2`
     PLLS/CLKS、`0x14=c8` MANSTATE9、`0x10` TDMERR=0）但用户完全无声。
   - 因此“FE 24”与“BE 24/时钟”之间的断点已经缩到 **Q6ASM/ASM 或中间数据转换**。
3. **v126 强制 S32 FE**：`q6asm_dai_prepare: stream reg failed ret:-22`，
   PipeWire 掉到虚拟输出。S32 不在当前 Q6ASM DAI 支持范围。
4. **v135/v142 限制 S16 FE 后**：扬声器、麦克风、PipeWire/GNOME 均正常。
   所以当前 16-bit 是已验证的回退方案。

## 关键源码证据

- `sound/soc/qcom/qdsp6/q6asm-dai.c`：
  `q6asm_dai_hw_params()` 对 `SNDRV_PCM_FORMAT_S24_LE` 设
  `prtd->bits_per_sample = 24`；
  `q6asm_dai_prepare()` 把它传给 `q6asm_open_write/read` 和
  `q6asm_media_format_block_multi_ch_pcm()`。
  `q6asm.c` 的 `q6asm_media_format_block_multi_ch_pcm()` 把 `bits_per_sample`
  写入 `asm_multi_channel_pcm_fmt_blk_v2` 并发送 `ASM_DATA_CMD_MEDIA_FMT_UPDATE_V2`。
  所以 24 位参数确实传给了 ADSP，不是只有 ALSA 层声明。
- `sound/soc/qcom/qdsp6/q6afe-dai.c: q6i2s_hw_params()` 设
  `i2s->bit_width = params_width(params)`、`num_channels=params_channels`；
  当前 BE S24 工作时该字段为 24。
- vendor（605 audio-kernel，只读参考）`msm_dai_q6_i2s_hw_params()` 却把
  `port_config.i2s.bit_width` **固定为 16**（注释 “Q6 only supports 16 as now”），
  同时 vendor 机器驱动 `get_mi2s_bits_per_sample(S24_LE)` 返回 32、
  `clk_freq=48000*2*32=3.072MHz`。这条差异说明 vendor 的“24-bit speaker”
  很可能是 **HAL/时钟层 24/32-bit、AFE I2S config 16-bit** 的组合；
  mainline 的 `bit_width=24` 语义可能与它不同。需要把 S24 FE 时 Q6AFE 的
  `bit_width`、slot 数/槽宽、数据对齐、`data_format` 作为第二优先对照项。
- `tfa9873_dai` 的 `.formats = S16_LE | S24_LE | S32_LE`；TFA 不是卡点。

## 卡点排序

### P0：Q6ASM FE 的 24-bit 数据为什么在 TFA 端变成零（播放）

现在只知道 `bits_per_sample=24` 已传入 ASM；不知道 ADSP 是否实际接受 24-bit
多声道 PCM、是否往 COPP 送了 24-bit 数据、还是源码里 24-bit 的
`OPEN_WRITE_V2/V3`/`MEDIA_FMT_UPDATE` 字段/打包格式需要额外处理。
**下一步（只读诊断）**：在 v142 上做一次临时诊断 build：

- 恢复 FE S24_LE 掩码（仅测试 build），同时保留 BE S24、3.072MHz、SD1；
- 在 `q6asm_dai_prepare`/`q6asm_media_format_block_multi_ch_pcm` 打印
  `bits_per_sample`、`num_channels`、`rate`、返回码；打开 ASM response code 的
  错误打印；
- 用纯 S24_LE WAV（4-byte container，3 有效 byte）直接 `aplay -D hw:0,0`，
  同时读 TFA `0x10/0x11/0x14` 和 `MultiMedia1/state`；再和 S16 WAV 做 A/B。
- 如果 ASM 正常，再读 Q6AFE i2s config 的 bit_width/channel_mode/clock，与
  vendor `bit_width=16` 语义对照（尝试在调试 build 里令 TERTIARY S24 的
  `i2s->bit_width=16`，其余仍 S24/3.072MHz）。

### P1：24-bit capture 尚未在 routing 修复后重测

- 先只恢复 `q6asm-dai` capture 的 S24_LE 能力（保留 playback S16 不动），
  通过 PipeWire/UCM `pw-record` 录 S24 WAV（或 `arecord -D hw:0,1 -f S24_LE`），
  测 1kHz 回环 RMS/频谱/削波；同时读 `MultiMedia2/state` 的前端 format
  和 `WCD Capture` BE format。
- 若成功，把 `sm8250_be_hw_params_fixup()` 的 WCD Capture 也设为 S24_LE 并
  验证 PipeWire 的 `audio.format` / UCM；再测人声。
- 这一路比 playback 更有希望（旧的 capture S24 garbage 记录在 MIC BIAS 修复前，
  不能用于判断 24-bit）。

### P2：32-bit

- `q6asm_dai_hardware_playback/capture.formats` 和 `Q6ASM_FEDAI_DRIVER`
  当前没有 S32；强制 S32 已得到 `-22`。
- 要支持 32-bit，需要改 Q6ASM frontend DAI 与 `q6asm_open_*`/media-format
  block/ADSP 协议，且要确认 SM8250 ADSP 固件接受 32-bit PCM。TFA 端支持 S32
  不等于 Q6ASM 支持。**不建议投入**，除非有 ADSP/ASM 32-bit PCM 已支持的明确证据。
- 目标设为 **24-bit 更现实**：TFA 的 32-bit TDM 槽可由 24-bit 样本填充，
  已由当前 BE S24 + 3.072MHz 实现。

### P3：ALSA/PipeWire/UCM 协商与验证

- 24-bit 播放一旦 Q6ASM 修好，FE 需重新声明 S24_LE；PipeWire 默认会选 S24
  （v131 已经自然选过）。要防止回退，保留 S16 能力，在 UCM/PipeWire 规则中不强制
  低格式。不要用 UCM `PlaybackFormat` 去硬设（v135 已证实它未约束该 PipeWire 链）。
- 24-bit capture 需要让 UCM Mic 与 PipeWire source 协商 S24；必要时只能
  在 kernel `q6asm-dai` 格式掩码层面控制。
- 要验证“真正 24-bit 而非无声/被软件转成16”，需读 ALSA/AOSC state：
  `MultiMedia1` FE `S24_LE`、`Speaker Playback` BE `S24_LE`、Q6AFE i2s
  bit_width=24、TFA 容器 32-bit 槽、以及 24-bit 测试文件的数据不是零；
  最后用 24-bit WAV 听感/回环记录。最终若要称“硬件极限”，还需要 THD+N/频响/
  最大声压测量（目前未做）。

## 工作量估算

| 工作包 | 乐观 | 现实 | 说明 |
|---|---:|---:|---|
| 24-bit 播放诊断（S24 FE + 打印） | 2–4h | 4–8h | 一次 build/刷机 ~分钟级；可能需要 2–4 次试验 |
| 24-bit 播放修复 | 2–4h | 1–3 天 | 如果找到 ASM/Q6AFE 字段修法；可能需要更深 DSP/协议调试 |
| 24-bit 录音（capture）重测与修复 | 2–4h | 0.5–1 天 | 拥有 v142 routing 修复后可能更简单 |
| PipeWire/UCM 集成、全回归、文档、补丁 | 4–6h | 0.5–1 天 | 含 S16 回退保护，不能破坏当前 v142 |
| 32-bit 研究（可选） | — | 2–5 天或阻塞 | 当前 Q6ASM DAI 不支持，强制 -22；不建议 |
| **24-bit 播放+录音合计** | **~1 天** | **2–4 天** | 不保证；若 Q6ASM/ADSP 固件不接受 24-bit，可能阻塞或需要替代架构 |

风险/回滚：所有实验应以 v142 为新基线，保留 S16 回退路径；只改格式/诊断/
计时相关，不碰电压、电流、时钟源之外的电气参数。每次刷机前保留当前 boot，
记录 SHA；24-bit 若无法解决，不影响 v142 已通过的 16-bit 配方。

## 建议下一步（若继续投入）

1. 先在**不改基线**的调试 build 中恢复 S24 **playback** FE 掩码 + 读 ASM/Q6AFE
   参数，确认 `-22` 是否出现、`asm_multi_channel_pcm_fmt_blk_v2.bits_per_sample`
   是否真的是24，以及 Q6ASM 是否有错误 response。若完全没有错误却输出零，
   再试 vendor 的 `i2s.bit_width=16` 语义（仅 TERTIARY）并 A/B。
2. 同时先做 24-bit **capture** 的单独测试（只放开 capture S24，不碰已验证的
   playback S16），因为 v142 routing 修复可能已使 capture 24 可用。
3. 两者任何一个先成功后，再让 PipeWire/UCM 协商该方向，最后再考虑双向全24/32。
