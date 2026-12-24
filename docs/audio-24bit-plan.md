# OnePlus 9R 全链路 24-bit：调研结论、方案与执行计划

日期：2026-12-25。基线 v142（`2656d271c`，`v142-audio-mic-baseline`）。
本页取代 `audio-24bit-assessment.md` 中“24-bit 根因未知”的旧判断。

> **执行结果（v146，已完成）**：V4/V5 补丁已回移并实测：正常 PipeWire/UCM
> 播放/录音均为 FE `S24_3LE` → BE `S24_LE`，Q6ASM V4、API0、bps24/word24；
> 用户确认 24-bit 1kHz、5次起停和 GNOME 声道测试正常。基线
> `v146-audio-24bit-baseline`，详见 [audio-24bit-v146.md](audio-24bit-v146.md)。
> 实际比计划多做了：为让 PipeWire 播严格选 S24_3LE，v145 从 FE playback 去掉了
> S32_LE 广告；v143首次测试曾因未明原因自动重启一次，之后不再读通配 regmap
> debugfs，v144–v146 多次24-bit播放/录音稳定；记录在该结果文档。
>
> **审计后**：当前 WSL HEAD `bd3d3ba74`（tag `v146-audit-20261225`）；原
> 计划里的“full/display git apply --check 通过”只是 pre-audit；正确 mailbox
> 验证是 `git am --keep-cr`（见 [kernel-audit-2026-12-25.md](kernel-audit-2026-12-25.md)）。

## 调研结论（先想清楚再动手）

### 根因已找到：V2 PCM media format 缺少 sample_word_size

- Linux 主线 `q6asm` 对 LINEAR_PCM 一直发送
  `ASM_MEDIA_FMT_MULTI_CHANNEL_PCM_V2`。V2 只有 `bits_per_sample`、没有
  `sample_word_size`。
- DSP 因此默认字长 32-bit，并期望 24-bit 样本在 32-bit 字里的 **高 24 位（MSB 对齐）**；
  ALSA `S24_LE` 是 **低 24 位（LSB 对齐，bits23:0）**。8-bit 错位使播放/录音电平
  约降低 **48 dB**；用户听成“无声”（v131 TFA 状态健康却无声完全吻合）。
  录音时同一错位可能表现为 wrap/失真，而不是纯静音。
- 我们的 v135 把 Q6ASM 前端限制为 S16_LE 是掩盖症状的 workaround，不是硬件极限。
- SM8250 同类设备也受影响：armada-os issue #1030；他们提出 S32_LE+msbits=24
  的替代修法并在 SM8250（AYANEO Pocket Micro 2）实机验证。

### 上游已接受的正统修法

Srinivas Kandagatla，2026-11-26，已由 Mark Brown 收入 broonie/sound for-7.5：

1. `f29b683543cc` — `ASoC: qcom: q6asm: fix 24-bit PCM level via media format V4/V5`
   - 以 `ac->q6asm->ainfo.api_version >= 2` 选 V5，否则 V4（两者都带 sample_word_size）。
   - 同步改 playback 的 `open_write().dec_fmt_id` + `MEDIA_FMT_UPDATE` payload，
     和 capture 的 `enc_cfg_blk` + `__q6asm_open_read().enc_cfg_id`。
   - FE 播放格式改为 `S16_LE | S24_3LE | S32_LE`；capture 为
     `S16_LE | S24_3LE`。去掉不能零拷贝的 `S24_LE`；`plughw` 会把 S24_LE 转换到
     S24_3LE。V4/V5 默认 Q 因子（mode=0）。
   - 测试记录：db845c HDMI S24_3LE/S32_LE/float32 满电平；DMIC capture
     S16/S24_3LE 通过。
2. `e03e85ff7500` — `ASoC: qcom: q6dsp: add S24_LE and S32_LE to MI2S playback DAIs`
   - Primary–Quinary MI2S playback DAI 增加 S24_LE/S32_LE；q6routing 对 S32_LE 传
     32 bits per sample。否则 MI2S BE 只声明 S16（Tertiary 只有 S16）。

原补丁与我们的差异只在：v135 曾把 q6asm-dai 的格式掩码收成 S16-only（q6asm.c/h
未动）。把 q6asm-dai 的掩码恢复为 v120 上游版后，两个 merged patches 在 v142 上
`git apply --check` 均通过（临时 worktree dry-run 已做）。

### 为什么不采用 S32_LE+msbits=24 的替代路线

- 它保留 V2，把 FE 改成 S32_LE + `snd_pcm_hw_constraint_msbits(32,24)`，
  `bits_per_sample=24`，只改 q6asm-dai；在 SM8250 实机有成功证据。
- 但 Srinivas 指出这是用格式 hack 绕开 DSP ABI；最终合入的是 V4/V5。
- 决策：先采用已合入的 V4/V5 路线。若遇到 ADSP firmware/本机兼容问题，再把它作为
  第二方案；不会同时混用两种格式语义。

## 改动范围（实施时逐步提交，不一步改爆）

1. **q6asm-dai 格式掩码恢复 + upstream p1**：恢复 v120 的上游格式声明后应用
   merged-p1（q6asm-dai.c / q6asm.c / q6asm.h）。
2. **upstream p2**：直接应用 merged-p2（q6dsp-lpass-ports.c / q6routing.c）。
3. **本机 fixup 适配**（待验证/可能需要）：
   - `Speaker Playback` BE 已经被我们强制为 S24_LE（保持），p2 让 Tertiary MI2S
     playback DAI 正式声明它。
   - `WCD Capture` BE 目前 fixup 分支仅 OR S16_LE 且不清 mask。FE capture 变为
     S24_3LE 后，需要让 CDC DMA BE 真正按 24-bit 发给 Q6AFE（当前 CDC DMA DAI
     声明 S16/S24_LE/S32_LE，不含 S24_3LE）。计划：WCD Capture 分支像 Speaker
     一样 **清 mask 并强制 S24_LE**；S16 FE 回退时也走 S24_LE（类似当前 Speaker
     的 S16 FE→S24 BE，已有成功先例）。
   - 保持 `audio-routing`（MIC BIAS1）、dmic input-enable、VA Capture 1ch、
     BCLK 3.072MHz、原厂 tfa98xx.cnt、TFA9865。
4. **UCM/PipeWire**：先不加任何强制规则，让 upstream 格式自然协商；用 ALSA `/proc`
   状态和 `pw-dump` 看 PipeWire 选到 S24_3LE 还是 S32_LE。若它只回退 S16，
   再加最小 UCM/WirePlumber 规则；不用 UCM PlaybackFormat 欺骗（v135 已证无效）。
5. **回退**：v142 配方完整保留；任何阶段失败可把格式声明退回 v142 并保留 16-bit
   正常播放/录音。

## 实验顺序与验收

### 阶段 A：应用 upstream 两枚补丁，直连 ALSA 验证（GDM 可做）

- 构建 v143；刷写前记录 SHA/回滚 v142。GDM（无 PipeWire）直接 ALSA：
  - 生成并播放 **S24_3LE** 1kHz、左/右声道文件（幅度取安全低电平），确认出声；
    读 TFA 状态（AMPE/PLL/CLKS/MANSTATE）与 `/proc/asound/card0/pcm0p/sub0/hw_params`。
  - 直接 `arecord -D hw:0,1 -f S24_3LE` 录 1kHz 回环，分析 RMS/峰值/频谱、
    `WCD Capture` BE 状态。若录不到/异常，抓 ALSA 参数/日志并记录失败。
  - 同时确认 S16_LE 直连播放/录音仍正常（回退路径不被破坏）。
- 若 24-bit 直连成功，进入登录后 PipeWire；若失败，按“卡点排查”步骤定位。

### 阶段 B：PipeWire/UCM 正常路径

- 登录 river 后：
  - `wpctl set-volume 50` 控制到安全音量；`pw-play` 24-bit 文件；
    读 `/proc/asound/card0/pcm0p/sub0/hw_params` 的实际 FE format；
    `Speaker Playback` BE 和 TFA 状态。
  - `pw-record --target=51` 录 1kHz 回环和真实人声，读 capture FE/BE 格式；
    用户确认回放清楚（必要时像 v142 一样裁剪启动瞬态）。
  - `wp-dump`/`pw-cli` 确认 PipeWire node 的 format（S24_3LE/S32_LE/16）。
- 如果 PipeWire 选 S32_LE：它是比 24 更高的全 32-bit 路径（Q6ASM V4 word_size32，
  TFA 容器32）；同时我们仍用 ALSA S24_3LE直测证明 24-bit 路径存在。目标是两者至少
  一个稳定可用，并把 PipeWire 的实际格式记录清楚。若需要强制24，再评估 UCM 规则。

### 阶段 C：全回归与质量

- 扬声器：左/右、GNOME 声道测试、音量档位、起停短音无 pop（若用户方便）。
- 录音：回环 + 人声，与 v142 S16 的归一化 RMS 对比，不能削波/失真。启动瞬态
  ~6–8ms 的既有问题继续记录（可能随格式改变需重新采样）。
- S16 fallback：直接 ALSA 和（若 PipeWire 强制回落）复核；保留回滚。
- 若 24-bit 打开后叠加数字电平变化，注意不要用提高增益掩盖错位：先比对归一化
  RMS，异常就停，不把音量调到危险值。

## 若 24-bit 失败时的排查顺序（预想卡点）

1. 是否拿到 `ainfo.api_version`（V4 vs V5）与 dev_dbg 输出；如果 API version=0
   仍走 V4，检查 ADSP 是否接受 `ASM_DATA_CMD_MEDIA_FMT_UPDATE_V2` + V4 payload。
2. q6asm 配置是否真的到 V4/V5（读代码/动态 debug 或临时打印）；对比 V2 成功路径。
3. BE 是否确实 S24_LE（`Speaker Playback` / `WCD Capture` state）；CDC DMA 的
   bit_width 是否24。
4. BCLK/SD1/3.072MHz 与原厂容器是否保持（这些在 v135 已验证）。
5. 如果 V4/V5 的某个版本在 SM8250 ADSP 上不兼容：试 V4 vs V5 分支判定
   （临时强制 V4）、或退回 issue #1030 的 S32_LE+msbits24 方案作为备选。
6. 真机若只有噪声/破音/音量异常，立即恢复 v142 镜像；不把异常当“24-bit成功”。

## 工作量（按 agent 实际墙钟，前提：用户偶尔配合登录/听测）

- 调研/计划：本轮已完成，约半小时。
- 阶段 A（改代码、构建、直连 ALSA）：约 20–45 分钟；若需 2–3 轮迭代 1 小时。
- 阶段 B（登录后 PipeWire、说话回放）：约 20–40 分钟。
- 阶段 C（回归、文档、提交、patch/tag）：约 30–60 分钟。
- 总计顺利约 1–2.5 小时；若需排查 ADSP/V4/V5 兼容或切换替代路线，可能 3–6 小时
  或遇到固件阻塞。人日估算不再混用。

## 回滚与记录

- 当前设备 v142，镜像 `/root/boot-v142.img`；任何新测试镜像保留 SHA 和回滚说明。
- 新测试版本从 v143 起；成功后形成新 tag（名称待定，例如 `vNNN-audio-24bit`）并
  更新 README/AGENTS/status/patches。
- 失败记录保留：不删失败补丁/证据，但回滚到已验证基线。
