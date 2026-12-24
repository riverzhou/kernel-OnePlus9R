# OnePlus 9R v142：麦克风（DMIC1 / TX DEC2）修复

日期：2026-12-25（Asia/Shanghai）。**v142 是当前音频基线**（在 v135 扬声器基础上
增加麦克风）。v135 的扬声器/GNOME 声道验证保持不变。

## 结论

**麦克风已实际工作，用户确认回放“清楚”。**

- 正常 UCM / PipeWire 路径（登录 river 后）：
  - sink 音量 0.35 播放 1kHz 时，`pw-record --target=51` 录到稳定 1kHz，RMS≈1000，
    峰值约 ±1500（没有全 0/DC，也没有削波）。
  - 12 秒真实人声录音（`artifacts/audio-tests/mic-v142-voice2.wav`）：避开开头
    约 6–8ms 的启动瞬态后，持续 RMS 约 200–650、峰值 1k–3.9k，不再是底噪。
  - 把 1–6s 人声裁剪回放（`mic-v142-voice2-trim.wav`）请用户确认：**“清楚”**。
  - 实时 DAPM：`MIC BIAS1: On`（v141 前为 **Off**）。
- 直接 ALSA `arecord -D hw:0,1 -f S16_LE -c1 -r48000` 在 v141 已录到 3s
  1k 回环（RMS 14–17k、峰值近满幅，音量 1.0）；v142 的 PipeWire 测试控制到
  0.35 音量后无削波。
- **迁移/回滚**：v142 boot SHA-256
  `8cf3c82bd136fa9824f1e5fb44cac163e79bef886295751ce8579d30141cff8a`
  （29,282,304 B），Image
  `a825ab5cfa543514d8d48c6f93f07ce183ce58b8117eedde257edd9783de3507`，DTB
  `014c0d179c0aadde7e585651e21abf8d37cee0f185814fbb4e37597c6a401f91`。
  WSL HEAD **`2656d271c`**，tag **`v142-audio-mic-baseline`**（基于
  v135-audio-baseline `d859fe6bc`，仅 1 个新提交，2 files +23/-2）。
  回滚 v135 `/root/boot-v135.img` 或 v120 `/root/boot-v120.img`。

## 根因（源码证据）

v135 的麦克风捕获链路 / Q6AFE 参数 / DAPM 看起来都正常，但录音在启动瞬态后全 0：

- v140 临时打印（已从最终 v142 源码移除）确认：
  `Q6DMA hw_params dai=120 width=16 rate=48000 nch=1 mask_reset=0` →
  `prepare ... mask=4` → `Q6AFE cdc_dma port=b037 sr=48000 bw=16 fmt=0 nch=1 mask=4` →
  `port_start rc=0`。UCM 控件实际值也对（`TX DMIC MUX2=DMIC1`、`TX DEC2 MUX=MSM_DMIC`、
  `TX_AIF1_CAP Mixer DEC2=on`、`MultiMedia2 Mixer TX_CODEC_DMA_TX_3=on`）。
- TX macro DAPM 全部 On，TX DEC2 `TX_PATH_CTL(0x500)=0x24` 解出
  PCM_RATE=4(48k)、CLK_EN=1、PGA_MUTE=0；`0x504=0x90` 的 ADC_DMIC_SEL=1、ADC_MODE=0。
  VA DMIC clock 寄存器 `0x84=5`（EN=1、TX 2.4MHz 对应 div enum 2），
  `0x000/0x004=1`，clk_summary 中 TX_CORE_MCLK/fsgen 19.2MHz 已开。
- **真正缺失的是 DAPM 供电路由**：v135 的 `&sound.audio-routing` 只有
  `"TX SWR_DMIC0", "DMIC1_OUTPUT"`，没有原厂 605 `kona-audio-overlay.dtsi`
  的 `"TX DMIC1", "MIC BIAS1"`；捕获时读 DAPM：
  `MIC BIAS1: Off`（4 个 MIC BIAS 都 Off）。因此 WCD938x 的 MIC BIAS1 从不为
  DMIC1 上电。
- 修复后测：`MIC BIAS1: On`，同一时刻 1kHz 回环被捕获。
  对应官方 605 routing（`kona-audio-overlay.dtsi`）：
  ```
  "TX DMIC0", "MIC BIAS1",
  "TX DMIC1", "MIC BIAS1",
  "TX DMIC2", "MIC BIAS4",
  "TX DMIC3", "MIC BIAS3",
  "TX DMIC4", "MIC BIAS4",
  "TX DMIC5", "MIC BIAS4",
  ```
  mainline wcd938x 没有 vendor 的 `Digital MicN` 二级 widget，所以只写
  `TX DMICN → MIC BIASx` 这一段（与 `artifacts/audio-ref` 的 mainline 参考一致）。
- 同时补入 upstream RB5 的 VA DMIC supply 路由（`"VA DMIC0/1","vdd-micb"`），
  并把 `VA Capture` BE 也从默认 2ch 修为 1ch（`sm8250_be_hw_params_fixup()`，
  和 `WCD Capture` 一样）。这两个是为 upstream VA DMIC 路径做的正确性对齐，
  当前 UCM 的 Mic 用的是已修复的 TX DMIC1/WCD Capture 路径。
- 另外按官方 605 给 `&dmic01_active`/`&dmic01_sleep` 的 data-pins 补了
  `input-enable`。这是官方 pinctrl 与主线 base 的真实差异，但单靠它（无 routing）
  并未解决录音；最终是一起保留。

## 排除过的假说（不要重复走）

在 v135→v141 之间用单变量试验排除了：

- `qcom,dmic-sample-rate` 2.4MHz ↔ 600k（VA/TX 路径都试）不是本次主因；
  最终仍保留 **2400000**（原厂 TX `qcom,tx-dmic-sample-rate`）。
- Q6ASM 捕获前端 S24_LE 已限制为 S16_LE（v133 起），不是本次主因。
- Q6AFE `active_channels_mask` BIT(2) 是对的；改 BIT(0) 会使 `arecord` I/O error；
  Q6AFE config 已由 v140 打印逐字段确认。
- UCM/VA Capture 2ch→1ch 修正（v137）单独不足。
- VA 路径用 `hw:0,2`/`MultiMedia3`、DMIC0（upstream RB5 的 Mic 设置）单独不足。
- `input-enable` 单独不足（v138/v139 在无 routing 时仍全 0）。
- 不是 PipeWire/ALSA mmap：`pcm1c/sub0/status` 一直 RUNNING、hw_ptr 递增、
  `state RUNNING` 无 XRUN——问题在数据源静音。

## 仍未解决（不得省略）

1. **麦克风启动瞬态（实测只有约 6–8ms，不是 0.3s）**：每次 `pw-record` 开始后
   首个约 1.8ms 为 0/低值，随后约 3–4ms 冲到 `max=32767`（约 182 个样本），之后
   立即回到底噪。之前用 0.5s RMS 窗口把它误判成 0.3s。它在加 routing 之前也有
   （旧垃圾录音开头部分），目前未定位/未消除。可能来自 DAPM 上电/PGA 解 mute
   的短瞬态；需要在 TX macro/WCD938x 电源时序或上层录音开头静音处理。
   **不要把这个说成“所有 pop 已彻底解决”**；播放路径的起爆/停播 pop 已在 v135 验证正常。
2. **听筒与耳机**：用户确认 9R 的听筒就是上方 TFA9874 扬声器（不是独立 WCD EAR
   receiver）；它在左声道 440Hz 测试中已发声。UCM 没有单独的“Earpiece”SectionDevice，
   上方扬声器同时作为立体声左声道使用。用户确认手头**没有** USB-C 耳机或 USB-C
   转 3.5mm 转接头，因此耳机/外接设备音频按“无可用硬件”未测（不是失败）；v142 UCM
   也没有 Headphone/Headset SectionDevice。
3. 没有做蓝牙音频、通话/Modem、长时间高负载/热、全部应用的回归。
4. GNOME 的“声道测试正常”来自 v135 的用户确认；v142 只改 DTS routing/VA
   channel fixup，扬声器路径代码未变，但未重新要求用户跑一次完整的 GNOME 声道测试。

## 验证文件

- `artifacts/audio-tests/mic-v141-audiorouting.wav`：v141 直接 ALSA 1k 回环
  （3s，RMS 14–17k，峰值接近满幅，音量1.0，削波边界）。
- `artifacts/audio-tests/mic-v142-pw-loop.wav`：v142 PipeWire/UCM 1k 回环
  （音量0.35，稳态 RMS≈1000；开头 0.0–0.5s 有 max32767 启动瞬态）。
- `artifacts/audio-tests/mic-v142-voice2.wav`：v142 PipeWire 真实人声 11.9s；
  `mic-v142-voice2-trim.wav` 为避开启动瞬态的 1–6s 回放，用户确认“清楚”。
- v135 的扬声器证据仍在 `artifacts/v135-final-check.txt` 与
  `docs/audio-speaker-v135.md`。

## 提交 / 补丁

- `2656d271c sound: route OnePlus 9R DMIC supplies and fix VA capture channels`；
  tag `v142-audio-mic-baseline`。改动：
  `arch/arm64/boot/dts/qcom/sm8250-oneplus-lemonades.dts`（audio-routing +
  dmic01 input-enable）与 `sound/soc/qcom/sm8250.c`（VA Capture 1ch）。
  v140 临时 Q6AFE 调试打印已彻底还原（`git checkout` v135 版本）。
- v142 补丁：`patches/v142-audio-mic.patch`（v135→v142，1 commit，SHA-256
  `5f78c33c9869bb1edbf8ef63583333419aa42102b6fafeb081108339517ebc53`）；
  full patch 36 commits SHA
  `c1647488d45ea092dcc29752f8cce5ed86ee6fb6838f9c646489df231761b381`；
  display-series 34 commits SHA
  `cab0843d1ffb7166c044ca251587831b07ba0b861cf92d651619b3bd7d04ff89`。
  在干净 v7.3.10 / 4f76d7114 / v135-audio-baseline 上 `git apply --check` 通过。
- 回滚镜像：`/root/boot-v135.img`（扬声器基线，无麦克风修复）与
  `/root/boot-v120.img`（动态 PD/DP 基线）。
