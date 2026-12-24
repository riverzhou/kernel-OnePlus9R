# OnePlus 9R v135：TFA9874 扬声器 / GNOME 声道测试修复与未解决项

日期：2026-12-25（Asia/Shanghai）。**v135 是当前内核/音频基线**。
本轮把内置双扬声器的 ALSA、PipeWire、GNOME 播放声道测试打通；**麦克风仍未解决**，
听筒/耳机/耳机麦 UCM 并未实现和验证。不要把“扬声器通过”写成“整套音频通过”。

> **后续更新（v142）**：本文的麦克风失败项已在 v142 解决（缺 `audio-routing`
> 导致 MIC BIAS1 关闭），见 [audio-mic-v142.md](audio-mic-v142.md)。v135 页面
> 只描述当时状态；当前基线是 v142。

## 当前结论

- 用户实测（v135，登录 river，GNOME 51 / PipeWire 1.6.8）：
  **GNOME 声音设置的声道测试正常**；PipeWire 播放正常。
- 左/右声道与物理扬声器映射正确（横屏左 = 竖屏上 = Top @ i2c 0x34，
  横屏右 = 竖屏下 = Bottom @ i2c 0x35）；两边响度接近，无破音。
- PipeWire sink（`alsa_output.platform-sound.HiFi__Speaker__sink`）音量
  10%→30%→60%→85%→100%（1kHz，±16000 测试音）逐级正常，用户确认“音量正常”；
  短音连续起停（5 次 150ms 1kHz）用户确认“正常”，此前多次听感均为“无爆音”。
- 直接 ALSA `aplay -D hw:0,0`（S16_LE WAV）与 PipeWire 两条路径都实际出声。
- **麦克风失败**：`arecord -D hw:0,1 -f S16_LE -c1 -r48000` 或
  `pw-record --target=51` 约 1 秒后全为 0，只有开头一段 DC/量化垃圾。
  详见后文，未把它当成修复。

## 最终生效的 v135 配置（全部有本机证据）

1. **TFA9874 驱动**：删除错误的 `sound/soc/codecs/tfa987x.c`，加入主线
   `tfa9865.c` 的 TFA9873/TFA9874 支持（backport 自
   patchew `20261217-aries-audio-v3-*` 的 [PATCH 14/16]、[PATCH 15/16]），
   `CONFIG_SND_SOC_TFA9865=y`、Kconfig/Makefile、lemonades-bringup.config 同步。
   驱动从 **原厂 605 ODM** 的 `firmware/tfa98xx.cnt` 读 per-board TDM / boost /
   profile 参数，不再在 C 文件里猜 TFA9874 位域。
2. **本机容器文件**：`rootfs/overlay/usr/lib/firmware/tfa98xx.cnt`
   （3955 B，SHA-256 `890afb2b2f269504de9c3b4903f14b25ea24163fd179204546c4bc18f80edc31`，
   来自 `artifacts/stock-odm-605/odm-605.img` 的 `firmware/tfa98xx.cnt`）。
   设备 rootfs 与 initramfs **都必须有**；本版 initramfs 是 v44
   （SHA-256 `da51f02b2c8ab4d7b90c064acdd76a1d992fd03c9bfa6c7a941a1fa24bb5e19f`），
   包含 `lib/firmware/tfa98xx.cnt`。
   `scripts/wsl/build-initramfs.sh` 的默认 `EXTRA_FIRMWARE` 已改为
   `rootfs/overlay/usr/lib/firmware`，以后按该脚本重建 initramfs 即可复现。
3. **TFA C0 容器配置**（探针和运行期由驱动写入）：TDM 接口
   `0x20=0x2890`（`TDME=1`、`TDMNBCK=2`）、`0x21=0xc1f1`、
   `0x22=0x047c`、`0x23=0x000b`、`0x26=0x0010(top)/0x1001(bottom)`。
   两片 0x34/0x35 都绑定 `tfa9865`，revision 读回 `0x0c74`（TFA9874 C0）；
   容器 `AMPGAIN=190`，`AUDFS=8`（48kHz）。
4. **Speaker Playback 后端 S24_LE**：
   `sm8250_be_hw_params_fixup()` 对 `Speaker Playback` 先 `snd_mask_none()`
   再设 `SNDRV_PCM_FORMAT_S24_LE`，其余 BE 仍 S16_LE。
   这里曾踩坑：`snd_mask_set_format()` 只是 **OR** 格式位，不会清掉前端传来的
   S24 候选；必须清 mask 才不会默默继续选错。
5. **Tertiary MI2S BCLK = 3.072 MHz**：`sm8250_snd_startup()` 的
   `TERTIARY_MI2S_RX` 使用 `TERTIARY_MI2S_BCLK_RATE = 3072000`
   （= 48000 × 2 × 32，原厂 `kona.c get_mi2s_bits_per_sample()` 对
   `S24_LE` 返回 32 的规则）。1.536 MHz 下 TFA 能短暂上电但约 0.4s 后
   自己清 AMPE、`MANSTATE=1`、PLL/CLKS 失锁；2.304 MHz 被 Q6AFE 以
   `AFE set params failed -22` 直接拒绝，不能写。
6. **数据线 SD1 不变**：最终 DTS 与 v120 完全一致（DTB
   `b792a134c64bacac307f7831b87f62c231277a30887ecbe2eea282909b346544`），
   `qcom,sd-lines = <1>`。试过 SD0：时钟/PLL 可以锁定（v130 状态健康）
   但完全无声，说明实际音频在 SD1。
7. **Q6ASM 前端只允许 S16_LE**：`q6asm-dai.c` 的
   `q6asm_dai_hardware_playback/capture.formats` 和 `Q6ASM_FEDAI_DRIVER`
   的 playback/capture `.formats` 都只保留 `SNDRV_PCM_FMTBIT_S16_LE`。
   这是 GNOME/PipeWire 能出声的最后关键：
   - PipeWire 默认把 MultiMedia1 前端协商成 **S24_LE**；此时 TFA 状态可以
     完全健康（AMPE=1、PLLS/CLKS=1、MANSTATE=9、TDMERR=0）但扬声器仍无声。
   - 同一 v131 内核，在 GDM 用 `aplay -D hw:0,0` 播 16-bit WAV（前端 S16_LE，
     后端 S24_LE）有声；登录后 PipeWire（前端 S24_LE）无声。
   - 限制前端为 S16 后，PipeWire 自动谈判为 **FE S16_LE → BE S24_LE**，
     实际出声，GNOME 声道测试也正常。
   - 试过 UCM `PlaybackFormat "S16_LE"` 与 WirePlumber
     `audio.format = "S16_LE"`：PipeWire 1.6.8 的 ALSA/PipeWire 链路均未让
     底层 PCM 变 S16，已从设备/仓库移除，不能作为修法。
   - 试过把 BE 强制成 S32_LE：Q6ASM 直接 `stream reg failed ret:-22`
     （q6asm 播放格式没有 S32），不可行。**S16_LE FE + S24_LE BE 是当前配方**。
8. **TFA 运行期状态**（v135，`pw-play` 播 5 秒 440Hz 时读取）：
   - `SYS_CTRL0` 0x00 = `0x0018`（AMPE=1，DCA=1）
   - `0x10` = `0x0097`（NOCLK sticky 为 1 但 TDMERR=0；NOCLK 是上电/时钟
     建立前的 sticky 位）
   - `0x11` = `0xe2c2`（PLLS=1、CLKS=1、DCS、AMPS/AREFS 等正常；TDMSTAT=1）
   - `0x14` = `0x00c8`（MANSTATE=9）
   - 这证明功放不是“假使能”：数字输入槽、PLL、时钟、放大级全部在跑。
9. **关闭 ASoC DAPM/mute 的起停爆音证据**：v128 临时 `dev_info` 跟踪显示
   `mute_stream(mute=0)` 在 DAPM 打开后保持 `unmuted=1`，直到流结束才
   `mute=1`，无中途关闭；v135 连续 5 次短音开/停用户确认正常、无爆音。
   （`dev_info` 是调试临时代码，已从最终 v135 源码完全移除。）

## 验证命令/结果摘要

- `/proc/asound/cards`: `0 [SM8250OnePlus9R]: sm8250 - SM8250-OnePlus-9R`。
- `/sys/bus/i2c/devices/15-0034/driver`, `15-0035/driver` → `/sys/bus/i2c/drivers/tfa9865`。
- v135 ASOC 状态（播放中）：
  - MultiMedia1 Playback: `Format = S16_LE, Channels = 2, Rate = 48000`
  - Speaker Playback: `Format = S24_LE, Channels = 2, Rate = 48000`
- 测试音：
  - `artifacts/audio-tests/left-440-loud.wav`（仅左声道，±12000）、
    `right-660-loud.wav`（仅右声道）；
  - `artifacts/audio-tests/tone-1000.wav`（1kHz，±16000）；
  - `artifacts/audio-tests/bursts-1k-5.wav`（5×120ms 1kHz + 180ms 静默）。
  - `artifacts/v135-final-check.txt` 保存 v135 的播放状态、寄存器采样和命令输出。
- 用户听感记录（2026-12-25 凌晨）：
  - “有声音，音量偏小，无爆音”（v132，测试音 ±3000，sink 0.88）；
  - 音量 1.0 下“横屏左(也就竖的上)、后右(竖的下)，响度接近，无破音，音量比刚才大”；
  - 10%→100% 档位“音量正常”；
  - v135 最终“正常”；**GNOME 声道测试也正常**。
- v135 的 `wpctl set-volume`：测试前 0.60 → 设 1.00 播左右/脉冲 → 恢复 0.88。

## 失败与回滚（可复现的踩坑记录）

按时间顺序（完整镜像在 ignored `artifacts/bringup-v121` … `v135`）：

| 版本/试验 | 结果/原因 |
|---|---|
| v120 旧 `tfa987x` + 无原厂容器 | 无声；旧驱动 TFA9874 C0 位域/容器不符。 |
| v121 首次换 TFA9865 + 固件只放 rootfs | 两片 `tfa9865` probe `tfa98xx.cnt -ENOENT`，声卡消失；内置 codec 早于 rootfs 挂载。把文件放入 initramfs v44 后 probe 成功。 |
| v122 `sd-lines=<0>` + S16_LE BE | TFA PLL/CLKS 锁定但 TDMERR=1，无声。 |
| v123/v124 换 S24_LE 但 BCLK 仍 1.536MHz | 约 0.3~0.4s 后 AMPE 自己清 0（并非驱动 mute）；只有 0.2s 左右曾上电。 |
| v125 以为改了 S32_LE，实际 `snd_mask_set_format` 只 OR | 后端仍 S24_LE，等于重复 v124。 |
| v126 先 `snd_mask_none` 强制 S32_LE | Q6ASM `stream reg failed ret:-22`，PipeWire 掉到虚拟输出；S32 不可用。 |
| v129 2.304 MHz BCLK | Q6AFE `AFE set params failed -22`。 |
| v130 S24_LE + 3.072MHz BCLK 但 SD0 | TFA 全程健康却无声；数据线选错。 |
| v131 SD1 + 3.072MHz + S24 BE | GDM 直接 ALSA（WAV S16 → FE S16）首次实听有声；PipeWire 仍无声。 |
| v132 Q6ASM 前端仅 S16_LE | **PipeWire/GNOME 首次出声**，用户确认左右/音量/无爆音。 |
| v133 捕获前端也仅 S16_LE | 未解决麦克风（仍 1s 后全 0）。 |
| v134 把 TX3 active mask 改 BIT(0) | `arecord` 读错误 I/O error；已恢复 BIT(2)。 |
| v135 | 回到 mask BIT(2)、移除所有调试打印；最终通过。 |

回滚：设备保留 `/root/boot-v120.img`（已验证动态 PD/DP 基线，SHA-256
`db7feb7551c2ab2aec68b9b795f60511bc417dced11665a271a1ab79b09cd2aa`）；
v135 镜像为 `artifacts/bringup-v135/boot-v135.img`（SHA-256
`02094ccfded2fc0cda92831873f730c19f9deb8694f70a0f49276eaf31f34e53`，29,282,304 B），
设备同时保留 `/root/boot-v135.img`。只刷 `/dev/sde11`，不要动 bootloader/其它分区。
v135 的只读硬件参数据此保留：没有新增充电电压/电流、PDO、热参数、面板参数；
仅音频路径的采样率/格式/时钟与容器，全部来自本机 605/原厂 9R 证据。

## 仍阻塞 / 未验证项（必须如实记录）

1. **麦克风（主 mic，DMIC1 / TX DEC2 / TX_CODEC_DMA_TX_3）失败，未修复**：
   - UCM 控件的**实际选中值**已验证：`TX DMIC MUX2=2(DMIC1)`、
     `TX DEC2 MUX=0(MSM_DMIC)`、`TX_AIF1_CAP Mixer DEC2=on`、
     `MultiMedia2 Mixer TX_CODEC_DMA_TX_3=on`；与 605
     `mixer_paths.xml` 的 `dmic2` 路径一致。
   - 捕获时 TX macro DAPM 全部 On（TX DMIC1、TX DMIC MUX2、TX DEC2 MUX、
     TX_AIF1_CAP Mixer、TX_AIF1 Capture、TX_MCLK）；
     VA macro 的 `0x84 (DMIC0_CTL)=0x5`（EN=1、clk sel 已设），
     pinctrl gpio6/7 = `dmic1_clk/data`（3370000.codec）。
   - 但 `arecord -D hw:0,1 -f S16_LE -c1 -r48000` 和 PipeWire 录音都只有
     开头约 1s 的 DC/量化瞬态，随后全 0；`TX DMIC MUX2` 切 DMIC0..DMIC7
     输出完全一样（说明改 mux 未改变数据），VA capture 路径甚至全 0。
   - `active_channels_mask` 由 q6afe-dai 置 BIT(2)（与 TX macro
     `active_ch_mask`/vendor 逻辑一致）；强制改 BIT(0) 会 arecord I/O 错误。
     失败证据：`artifacts/audio-tests/mic-v133-direct.wav`、
     `mic-v132-loop.wav`、`mic-va-v133.wav`、`dmicsweep-*.wav`。
   - 下一步应从 Q6ASM/Q6AFE 的 TX DMA 数据是否真的被 ASM 取走、
     Q6AFE CDC DMA TX 端口参数（事件/内存映射/period）查；目前**不能说 mic 正常**。
2. **听筒、耳机、耳机麦、外接设备**：v135 UCM 只导出 Speaker、Mic，
   没有 earpiece/headset 的 UCM SectionDevice/路由；未做硬件/挂机检测。
3. 没有做长时间高负载、热保护、蓝牙音频、通话/Modem 或所有应用的回归。
4. GNOME 声道测试的“正常”来自用户当次确认；没有录屏截图证据。

## 提交 / 补丁 / 构建

- WSL 树 `/home/river/op9r/linux`，分支 `op9r-7.3.10`，HEAD
  **`d859fe6bc`**，tag **`v135-audio-baseline`**；相对 `v120-baseline`
  只有这一个音频提交（7 files, 933 insertions, 339 deletions）。
  DTS/DTB 与 v120 相同，未改 PD/显示/充电代码。
- v135 `Image` SHA-256 `c6eb4eeef099a6f3fde1c7b24b15ca234511a5ba142e2281c1c02523eda1528e`；
  DTB `b792a134c64bacac307f7831b87f62c231277a30887ecbe2eea282909b346544`；
  wrapped gzip `a89c5916b22cd92cfa15e607630df601c3cb5cc4f928f01f77634e893289f5bf`。
- `patches/op9r-7.3.10-bringup-full.patch`（35 commits，SHA-256
  `4ce985c1f8f8516cbbb85a293575e5056ec494c42b2408e8d2f645f21231e324`）；
  display-series（33 commits，SHA
  `e4d2bb58f9136facf80a2cfd3f4e68685d7a59d11f2045242cde547d4ae84318`）；
  `patches/v135-audio-speaker.patch`（v120→v135，1 commit，SHA
  `f77dd70f1155b1afe6656c150c4d462b004227f296f90dfb51719b77369cfff4`）。
  三者分别在干净 v7.3.10、4f76d7114、v120-baseline 上
  `git apply --check` 通过。

## 关键代码位置

- `sound/soc/codecs/tfa9865.c`：TFA9865 基础 + backport TFA9873/9874，
  probe `request_firmware("tfa98xx.cnt")`；`sound/soc/codecs/Kconfig`、`Makefile`。
- `arch/arm64/configs/lemonades-bringup.config`: `CONFIG_SND_SOC_TFA9865=y`。
- `sound/soc/qcom/sm8250.c`：`TERTIARY_MI2S_BCLK_RATE`、Speaker BE format fixup。
- `sound/soc/qcom/qdsp6/q6asm-dai.c`：Q6ASM playback/capture 前端仅 S16_LE。
- `rootfs/overlay/usr/lib/firmware/tfa98xx.cnt` + `scripts/wsl/build-initramfs.sh`。
- 相关证据：`artifacts/v135-final-check.txt`、`artifacts/v131-direct-s24-trace.txt`、
  `artifacts/v130-direct-s24-trace.txt`、`artifacts/v132-pw-test.txt` 等。
