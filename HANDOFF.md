# OnePlus 9R 新会话交接（2026-12-25 14:10，v153 Lemonades Kernel (7.3.10-lemonades) boot）

> 最新审核：WSL HEAD `cd85cbf1a`，tag `v152-sensor-devinfo` / `audit-2026-12-25-v152`；完整证据见 docs/status.md 顶部与 docs/kernel-audit-v152-2026-12-25.md。以下 09:52 段落为历史记录。

新会话请**先读本文件**，再按需读 `AGENTS.md`、`docs/status.md` 顶部、
`docs/kernel-audit-2026-12-25.md`、`docs/v147-regression-baseline.md`。
中文沟通；硬件安全红线见 `AGENTS.md §0` / `docs/safety.md`：**只允许写经本次明确
授权且 hash 核对的 boot 分区 `/dev/sde11`，不得写其它分区/重锁 bootloader**。

> **驱动模块路线图（2026-12-25）**：用户排序与当前状态表在
> [README.md](README.md) 与 [docs/driver-roadmap.md](docs/driver-roadmap.md)，另有
> [AGENTS.md](AGENTS.md) §1.1。**07:23 用户修订**：相机/Modem/GPS（#16–#18）后置，
> 不算今天目标；今天目标 = #0–#15 全部 + 系统优化（参考 Y700：启动速度、资源开销、
> 静态 C init）。现状（#0–#15）：**16 项全部完成 / 0 未开始**；
> **尚未达成**。可执行拆解/顺序见 [docs/driver-roadmap.md](docs/driver-roadmap.md)
> “今日执行队列”，系统优化见 [docs/system-optimization.md](docs/system-optimization.md)。
> **07:33 用户确认**：USB 串口只用于最初内核 bring-up 调试，现在已有网络连接，
> 完全不需要、不列为需求、不回归。
> **07:42 需求更新**：休眠节电需求出现在
> [docs/requirements.md](docs/requirements.md)（PWR-01–05，参考 Y700）：3 分钟
> 无输入关背光+GPU 显示链路、电源键恢复、GNOME 菜单“休眠”进 s2idle、
> s2idle 电源键唤醒、响应灵敏（08:45 已验收通过）。
> **08:24 实机进展**：S1 static-init 已刷机并验证（v148，28,508,160 B，SHA
> `dc831c03…`）；S2/S3 单次基线完成。
> **08:45 实机进展**：#13/#14/#15 已通过（PWR-05 用 170s 校准→**180.629s**
> 关屏；物理电源键 idle 唤醒/亮屏短按熄屏；s2idle 物理电源键唤醒 stats=2/0
> 且 RTC fallback pending→非 RTC；CPU schedutil 满频 1.8048/2.4192/3.1872GHz；
> GNOME 菜单 Suspend 标签改“休眠”）。
> **08:52 实机进展**：#2（Genesys Hub + ASIX AX88179 千兆 NIC cdc_ncm DHCP/ping +
> ASMedia ASM1051 USB-SATA Lenovo SL700 1TB 读 64MB；typec host+sink）与
> #8（HUAWEI FreeBuds 4E；PipeWire sink a2dp-sink/sbc 为默认，2s 1kHz 用户确认
> 实际出声）通过。**仅剩 #7、#10–#12**。详见 [docs/status.md](docs/status.md) 顶部。
> **09:15 #7/#10–12 审计**：#7 已做 runtime overlay + Iris/Venus 模块试验，节点能
> 启用、/dev/video0/1 能创建，但两者均卡 `error -22 initializing firmware`（PAS/TZ
> SCM）；试上游 PAS context migration + use_tzmem、旧 Venus 驱动仍 -22，已清理并恢复
> WSL 树 clean。详见 [docs/video-sensor-investigation-2026-12-25.md](docs/video-sensor-investigation-2026-12-25.md)。
> #10–12 无 IIO 设备，官方 DT 为 OPLUS sensor-devinfo，依赖 SLPI/sensor hub；
> rootfs 无 SLPI firmware，同型号参考也尚未通过 ssccli 看见 accel/gyro，未开始。
> **09:22 SLPI 准备**：只读 `/dev/sde4`（modem）确认 `/image/slpi.*` 约 8.1MB；已复制到
> rootfs `/usr/lib/firmware/qcom/sm8250/slpi/`；apt 安装 hexagonrpcd 0.4.0、libssc2 0.4.4、
> libssc-bin、libhexagonrpc0.4。默认 hexagonrpcd.service 因无 /dev/fastrpc-sdsp 失败
> （attach EPERM，exit4），已 disable --now 三个 unit 并 reset-failed；failed=0。
> 下一步需新 boot DTS（fastrpc_mem CMA + &slpi）+ sensor config/registry，仍未通过。
> **09:52 v149/SLPI 实机进展**：v149 boot（`artifacts/bringup-v149/boot-v149-slpi-fastrpc.img`，
> SHA `951b4ab9…6c8b`；WSL `9903669b0` tag `v149-slpi-fastrpc`）已获当次授权刷 `/dev/sde11`
> 并回读一致。DTS 加 fastrpc_mem 8MiB CMA、SDSP/CDSP memory-region、`&slpi`；fastrpc
> 应用同型号参考 client_id 回退。timer 在 boot 后 rebind SLPI（dmesg up），hexagonrpcd
> 0.5（7 补丁，自建）已 active，`/dev/fastrpc-sdsp` 存在；vendor/ODM sensor config、
> socinfo、persist registry 505 条副本已就位。但 `ssccli` 仍
> `No 'accel' sensor available` / `UNKNOWN`（light 同），无 IIO → #10–#12 仍 🟡 部分，
> 不通过。GDM greeter 20min 自动 suspend 已被确认是 WiFi “掉线”原因，已加
> `/usr/share/gdm/dconf/99-op9r-no-autosuspend`；timer 避免 boot 回归
> （critical-chain graphical 3.222s）。详见 [docs/slpi-sensor-bringup-2026-12-25.md](docs/slpi-sensor-bringup-2026-12-25.md)。
> 用户 09:35 提示参考 **K40S 项目的视频解码**（#7，下一轮先看）。

## 1. 当前状态（设备 + 代码）

- 设备：OnePlus 9R `lemonades` LE2100 SM8250-AC。Ubuntu 26.10 + GNOME 51/GDM
  Wayland；**GDM 自动登录关闭**，每次重启需用户手动登录 `river`（SSH root 可
  在 GDM 未登录时测试 ALSA）。系统/SSH 入口由用户环境提供，**仓库不写 IP、端口、
  密码、序列号**。
- 当前设备 boot：**v149 SLPI**，`/dev/sde11` prefix SHA-256
  `951b4ab9a87eb5edd8921f9bd8e66ccdf6cd00dc0342de3758575b2edece6c8b`
  （28,508,160 B；`artifacts/bringup-v149/boot-v149-slpi-fastrpc.img`）；
  设备副本 `/root/boot-v149-slpi-fastrpc.img`。回滚 `/root/boot-v148-static-init.img`
  （`dc831c…`）/`/root/boot-v147.img`（`cda67f0e…`）。
- kernel：Image gz 同 v148（`8c61a11a…`）；v149 DTB
  `657c9acabe8ab6fe4d22234b932820f3af6070668beedd2be016077ad76ae254`（173,300 B）
  新增 SLPI/fastrpc_mem；`.config` 未变。
- 代码在 **WSL `/home/river/op9r/linux`**（独立 git，分支 `op9r-7.3.10`，上游基底
  v7.3.10 `ea5adf2e9e93`），**HEAD `9903669b0`，43 commits**，工作树干净。
  标签 **`v149-slpi-fastrpc`** 指当前；v147 回归基线 tag
  `v147-audio24-regression-baseline`=`bd3d3ba74`（42 commits）；`v146-audit-20261225`
  同一旧 commit。
  - 旧 v147 回归 tag 与 v146 功能 tag 仍保留；
  - 前序功能 tag `v146-audio-24bit-baseline` = `8c63ea721`（41 commits）
  - 再前序 `v142-audio-mic-baseline`=`2656d271c`、`v135-audio-baseline`=`d859fe6bc`、
    `v120-baseline`=`809e14fd2`。
- Windows 文档/补丁仓库 = `D:\GitHub\OnePlus9R`（Git Bash `/d/GitHub/OnePlus9R`），
  分支 master；远端 **origin** = GitLab `http://gitlab.riverzhou.cn/river/OnePlus9R.git`，
  **github** = `https://github.com/riverzhou/kernel-OnePlus9R.git`。v147 文档/
  回归提交已推双远端（提交 hash 看 `git log -1`；tag `v147-audio24-regression-baseline`）。
  WSL 的 git `origin` 是 kernel.org 上游，**不要 push 到它**；只推 Windows 双远端。
- 回滚镜像（设备 `/root/`）：`boot-v146.img`（旧同功能 v146 构建，SHA `816fb78c…`）、
  `boot-v142.img`（16-bit 音频回滚，SHA `8cf3c82b…`）、`boot-v135.img`（扬声器）、
  `boot-v120.img`。当前 boot 88 回滚用 `/root/boot-v146.img` 或 `/boot-v142.img`。
- 上次回归证据（ignored `artifacts/`）：
  `artifacts/bringup-v147/{boot-v147.img,Image-v147,lemonades-v147.resolved.config,DTB}`；
  `artifacts/audio-tests/mic24-v147-direct.wav`、`mic16-v147-fallback.wav`、
  `mic24-v147-pw24.wav` 等（artifacts 不进 git）。

## 2. 已实测通过（v147 回归，2026-12-25）

- **全链路 24-bit（v146 修复、v147 复验）**：
  - 正常 PipeWire/UCM 播放：FE **S24_3LE 2ch/48k** → Speaker BE **S24_LE** →
    MI2S SD1/3.072MHz → TFA9874。
  - 正常 PipeWire/UCM 录音：MultiMedia2 Capture FE **S24_3LE 1ch/48k** →
    WCD Capture BE **S24_LE** → Q6AFE CDC DMA TX3 ← TX DMIC1。
  - Q6ASM **V4**（ADSP API0；V5 仅api_version≥2）bps24/word24、MEDIA_FMT/
    enc_cfg ret=0；双向同时流稳定。
  - `pw-record --format s24` 写真正 24-bit packed WAV（432,044 B / 3-byte /
    144000 samples @48k），1kHz 回环成功。`pw-record` 默认 client format 是
    s16（硬件仍 S24_3LE）；要24bit文件必须加 `--format s24`。
  - GDM 直连 `aplay -D hw:0,0 S24_3LE` / `arecord -D hw:0,1 -f S24_3LE` 均
    RC0；S16 直连回退 `aplay/arecord` 也 RC0。
  - 5×150ms 24-bit短音（音量1.0）用户确认“一切正常”；**GNOME 声道测试正常**。
- **播放/扬声器**（v135 起）：左声道=上方扬声器/听筒，右=下方；440/660Hz
  声道正确；音量10–100%逐级正常，短音起停无pop/破音（用户多次确认）。
  TFA9874 C0 用 `tfa9865` 驱动读原厂605 `tfa98xx.cnt`（**rootfs与initramfs都
  要有**），AMPGAIN190、BE S24_LE、MI2S BCLK3.072MHz、SD1。
- **麦克风**（v142 起）：官方 `audio-routing`（`TX DMIC1→MIC BIAS1` 等）使
  MIC BIAS1 On；12s 人声回放用户确认“清楚”；回环1kHz RMS~1000（0.35
  音量）；本版仍正常。
- **听筒**：用户确认就是上方 TFA9874 扬声器（同一颗），左声道已验证；无独立
  Earpiece UCM。**耳机/外接**：用户明确没有 USB-C 耳机/转接头，按无硬件未测。
- 音频代码要点（别回退）：q6asm V4/V5 + MI2S BE 24/32 + capture BE fixup
  （WCD/VA Capture FE S24_3LE时 CDC DMA BE强制S24_LE）+ **从FE playback去掉
  S32_LE** 使PipeWire选 S24_3LE（v145）。v146 增量 patch 仍为 5 commits。
- 2026-12-25 的 `gir1.2-mutter-51` APT broken 已修：本地
  `/root/mutter-src/gir1.2-mutter-51_51.0-1ubuntu3+op9r1_arm64.deb` 已装；
  `apt-get check` RC0，`dpkg --audit` 空，顶栏“安装包损坏”提示消失。
  本地 `libmutter-51-0` 与 `gir1.2-mutter-51` 必须**同版本**（都 +op9r1）。
  mutter 补丁是用户态，不在内核 tag 中。

## 3. 已知遗留 / 不要夸大的结论

1. **麦克风开头约 6–8ms 满幅启动瞬态仍在**（v142 起，实测 sample 级；不是
   0.3s，也不是播放 pop）。未修；原因是上电/PGA时序类，未定论。
2. **24-bit 只测 48k**：TFA DAI rates只有48k；没有96k/hi-res声音结论。
   正常 PipeWire路径当前**不广告 S32_LE**（为让 PW选24）；S32在v144直连曾可用。
3. 10% 音量在声学回环法下低于底噪（v135 原16-bit梯度10%通过；控制路径未改）。
   不要用“10%录音测不到”说成静音。
4. 蓝牙音频、通话/Modem、长时高负载/热、完整蓝牙耳机等未测。
5. USB-C OTG/host NIC（v120 try-power-role=sink 后未复测）；12V硬件错误位
   精确阈值未验证（**绝不要重新公告12V**，见docs/pd27w）。
6. **v143 一次自动重启**：S24_3LE 首次测试出声后自动重启；同脚本末尾执行过
   `cat /sys/kernel/debug/regmap/*/registers` 且卡到20s timeout（无panic记录）。
   之后 v144–v147 多次 24-bit 播放/录音/双向同时流未再重启，因果未证实。
   **不要通配读取 regmap debugfs**；读单设备并 timeout。
7. 构建日志里可能看到已知启动早期 `q6afe AFE failed to vote (3)`/pm_clk -110
   （约3.8s，登录/音频测试之前；后续播放/录音正常），未看作24bit回归。
8. 历史 plain diff `patches/v111-dp4k60-pd27w-gate.patch`,
   `patches/v116-dp4k60-pd15-27w-nonpd-stock.patch` 是 v110/v111时代旧patch，
   **不属于当前链**、基底不在WSL历史，不要拿去重建 v146/v147。
9. current `v146-audio-24bit-baseline` tag 仍指 `8c63ea721`，`v147` tag指
   `bd3d3ba74` 同 commit，源码只是 config 注释/去重；v147 boot Image不同只因
   clean rebuild 的 compile timestamp，不是功能变更。
10. 驱动路线图未完成项见 [docs/driver-roadmap.md](docs/driver-roadmap.md)：
    仅剩 #7 硬件视频解码（🟡 试验卡 PAS/TZ -22）、#10–#12 重力/陀螺仪/光线传感器；
    #0–#6、#8、#9、
    #13–#15 已通过。 #16–#18 相机/Modem/GPS 后置未开始。
    v55 的 Phosh 时代证据不能直接算当前完成；`rootfs/overlay/` 里还有 Phosh
    时代电源策略文件（设备上 screen-toggle 已删），不要再启用 Phosh helper。
11. **USB 串口已退役，不是需求/不回归**：用户 2026-12-25 07:33 说明 USB 串口只是
    最初内核 bring-up 的调试通道；现在已有网络连接（SSH），完全不需要。v147
    cmdline 没有 `console=ttyGS0` 是预期状态，不是缺口；#0 的 boot 日志
    （`console=tty0`）已验证，状态为 ✅。不要再为 USB 串口安排回归。
12. **系统优化 S1 静态 C init 已刷机验证（v148）**：`initramfs/init.c`
    → static aarch64 `/init` 532,328 B，替换 BusyBox；initramfs-v45 9,755,055 B
    （-776,664 B / -7.4%），firmware 树与 v44 相同；候选
    `artifacts/bringup-v148/boot-v148-static-init.img`
    SHA-256 `dc831c0332658de1e5791d835f848ae57445f54317728d66f58d568465091da3`
    只改 ramdisk。已按 07:57 当次授权写 `/dev/sde11` 并回读一致；dmesg
    `LEMONADES-BOOT: mounting /dev/sda14 on /sysroot`→`switching to systemd`；
    systemd running。回滚 `/root/boot-v147.img`；详见
    [docs/status.md](docs/status.md) 顶部、[docs/system-optimization.md](docs/system-optimization.md)。
    **S2/S3 已做**：单次 5.096s、failed 0、enabled 63→51、used 2026→1920 MB；
    启动总时间无显著改善；被 mask 的 udisks2/ModemManager 等按需恢复。
13. **休眠节电需求（2026-12-25 08:24 部分验收）**：完整 5 条与验收口径/延迟目标见
    [docs/requirements.md](docs/requirements.md)；摘要见 AGENTS §1.3。参考 Y700
    `scripts/y700-screen-toggle.py` 的“单一熄屏执行器 + ScreenSaver→Mutter
    DPMS Off + 电源键去抖”结构；9R 的背光节点/值不同，旧 Phosh helper 不能启用，
    不要用 DisplayConfig 自动移除内屏/不要动 LAB/IBB 电源轨。
    现在已有 GNOME 51 完整验收：#13/#14/#15 **08:45 通过**。
    - 180s 设定→190.619s；把 `idle-delay` 改 **170s** 校准→**180.629s** 关屏
      （repo `rootfs/overlay/usr/lib/op9r/op9r-power-policy.sh` 已改 170）。
    - 物理电源键：08:33:32 idle 熄屏后唤醒；08:34:25 亮屏短按熄屏；s2idle 下
      08:39:49 suspend→物理电源键唤醒（stats=2/0，RTC wakealarm 仍 pending
      145281→非 RTC；PM suspend exit；GNOME session/显示恢复）。之后 idle 正常。
    - CPU：三簇 schedutil，单线程/8核 3s/15s 达 1.8048/2.4192/3.1872 GHz；
      15s 全核热峰 84.1°C；s2idle 通过。
    - GNOME Shell 系统菜单 Suspend 中文标签已改“休眠”；`op9r-suspend.desktop`
      仍在。新守护 `op9r-powerkey-toggle` 已安装 enable。
    - #2：USB-C Genesys Logic USB2+USB3 Hub → ASIX AX88179 cdc_ncm 千兆
      (1000Mb/s, DHCP+ping) + ASMedia ASM1051 USB-SATA Lenovo SL700 1TB
      (/dev/sdg 读64MB OK)；typec current host+sink，hw_charge_enabled=1。
    - #8：HUAWEI FreeBuds 4E 已连接；WirePlumber sink 69 a2dp-sink/sbc 默认；
      pw-play 2s 1kHz rc=0，用户确认实际出声正常。
    #7：runtime overlay 成功，Iris/Venus probe 均 -22（PAS/TZ 固件认证失败）；
    09:56 从只读 modem 找到 9R 的 venus.mdt+bNN，拼出 946,028 B 原厂
    venus.mbn（SHA 4a235988…）；old Venus/Iris 用它仍 -22；K40S 后期日志
    同样 -22。已清理 runtime overlay。仍缺 #10–#12。详见 docs/status.md 顶部。

## 4. 构建 / 刷写 / 回归命令与路径

### WSL 构建与配置
- 源码 `/home/river/op9r/linux`；`O=/home/river/op9r/build-bringup-clean`；
  out `/home/river/op9r/out`；Windows repo `/mnt/d/GitHub/OnePlus9R`。
- 配置快照 `kernel/configs/lemonades-bringup.config` 与 WSL
  `arch/arm64/configs/lemonades-bringup.config` 必须**同字节**（LF）。构建：
  `ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-` → `make defconfig` →
  `scripts/kconfig/merge_config.sh -m -O $OUT $OUT/.config <fragment>` →
  `make olddefconfig` → `make ... Image qcom/sm8250-oneplus-lemonades.dtb`。
  审计已验证该流程重建 `.config` 与当前12099行逐字节一致（`CONFIG_EXACT_MATCH`）。
- `scripts/wsl/sync-kernel-sources.sh` 会把 Windows `kernel/dts/...dts` 与
  `kernel/configs/...config` 复制到 WSL；**改WSL最终DTS/config后要先把最终
  字节回写 Windows 快照**，否则下次sync会把旧内容带回来（审计时遇过）。
- **clean build 注意**：v147 clean build 首次 `-j16` 在 `vmlinux.unstripped`
  链接阶段瞬时 SIGSEGV；不重新 clean，用 `-j4` 重跑成功（34s）。资源不是OOM。
  若发生同类 SIGSEGV，先 `make ... -j4 Image dtb` 重试再判断源码问题。
- 打包 boot：`scripts/wrap_image.py Image out/Image-wrapped` → `gzip -9` →
  `python -m scripts.pack_boot_v2 --stock-boot downloads/le2100_14.0.0.605/boot.img
  --kernel artifacts/bringup-vNNN/Image-wrapped-*.gz --ramdisk
  artifacts/bringup-v121/initramfs-v44.cpio.gz --dtb ... --out ... --cmdline '...'`
  完整 cmdline 见 scripts/statuss; 不要改 initramfs（含 tfa98xx.cnt）。
- 刷机（**每次先告知用户、核对当前 boot hash、保留回滚**）：
  `pscp` 上传到 `/root/boot-vNNN.img` → `sha256sum` 验证 → `dd if=... of=/dev/sde11
  bs=4096 conv=fsync status=none` → `head -c <size> /dev/sde11 | sha256sum` 回读
  一致 → `sync; reboot`。当前 v147 rollback `/root/boot-v146.img`。

### 回归测试（v147 用过的）
- GDM 直连（不登录、无 PipeWire占设备）：
  - Speaker：`amixer -c0 cset name='TERT_MI2S_RX Audio Mixer MultiMedia1' 1`;
    `aplay -D hw:0,0 /tmp/tone24-1k.wav`（用24bit packed WAV）。
    `/proc/asound/card0/pcm0p/sub0/hw_params` 看 `format: S24_3LE`。
  - Mic：UCM控件 `TX DMIC MUX2=DMIC1`、`TX DEC2 MUX=MSM_DMIC`、
    `TX_AIF1_CAP Mixer DEC2=1`、`TX_DEC2 Volume=100`、
    `MultiMedia2 Mixer TX_CODEC_DMA_TX_3=1`；`arecord -D hw:0,1 -f S24_3LE -c1
    -r48000 -d3`。S16 fallback 同命令改 `-f S16_LE`。
- 登录后正常路径：
  - sink/source 通常 wpctl id50/51；`wpctl set-volume 50 0.35`；
  - `pw-play --target=50 /tmp/tone24-1k.wav`；
  - `pw-record --target=51 --rate=48000 --channels=1 --format s24 -n 144000 /tmp/mic24.wav`
    （`-n` 写出完整文件后可能返回1，旧v146/v147均如此；看文件长度/格式/数据）。
  - 检查 `/proc/asound/card0/pcm0p/sub0/hw_params`、`pcm1c`，以及
    `/sys/kernel/debug/asoc/SM8250-OnePlus-9R/MultiMedia1/state` /
    `MultiMedia2/state`（FE S24_3LE → Speaker/WCD Capture BE S24_LE）。
  - 回归完成后把 sink 恢复到 0.88。
- 测试文件（ignored）：`artifacts/audio-tests/tone24-1k.wav`、`tone24-1s.wav`、
  `bursts24-1k-5.wav`、`tone-1000.wav`（16bit）、`mic24-v147-*`、`mic16-v147-*`。
  新会话 `/tmp` 会清空，需要 `pscp` 重新上传。
- **绝不**再执行 `cat /sys/kernel/debug/regmap/*/registers`（v143重启疑点）。

### 补丁/提交规则（重要）
- Windows repo `.gitattributes` 已设置 `*.patch -text` 与 kernel config/DTS
  `eol=lf`，**不要删除**。
- 当前补丁是 `git format-patch` mailbox，**验证必须 `git am --keep-cr`**；
  `git apply` 整包会残留“先创建后删除”的 `tfa987x.c`，不能用来证明最终树。
  实测：full 42 commits/diff0；display 40/diff0；从 v116 起增量 10 commits/diff0。
  - full/display 从 v7.3.10 / 4f76d7114 起；增量 v120(2)+v135+v142+v146(5)+
    v147(1) 从 v116-baseline 起。v135 必须 `--keep-cr`（tfa987x.c 是 CRLF）。
- 改内核后：WSL commit → 打新tag → `git format-patch v7.3.10..HEAD --stdout`
  重写 `patches/op9r-7.3.10-bringup-full.patch`、4f76..HEAD display、并导出新的
  增量补丁；更新所有文档 hash/commit/tag；Windows commit → tag → push
  **origin 和 github** 两端 master+tag；最后 `ls-remote` 核对。
- 当前权威补丁 hash：full `a2c105a6…dbfe8b6`；display
  `05b4ba29…b50d17c13`；v120 `f75fde75…f794f07f`；v135
  `f77dd70f…69cfff4`；v142 `5f78c33c…17ebc53`；v146 `1fc6e161…d7146e9e`；
  v147 audit `bfc79e8c…9629657b`。
- 当前 Windows tag/commit：`v147-audio24-regression-baseline`（提交见 `git log`）。
  双远端已推送并可 `git ls-remote github|origin refs/heads/master
  refs/tags/v147-audio24-regression-baseline` 验证。
- 文档当前主入口：`docs/v147-regression-baseline.md`、`docs/kernel-audit-2026-12-25.md`、
  `docs/audio-24bit-v146.md`、`docs/audio-mic-v142.md`、`docs/audio-speaker-v135.md`。
  `docs/status.md` 顶部是最新时间线；历史段可能仍是旧数值，以最新段/文首审计注记为准。
- 隐私：不把设备IP、SSH端口、密码、序列号写入仓库；本次 CHANGED 已移除。

## 5. 开新会话时首先做什么

1. 读 `AGENTS.md`（尤其安全红线）、`docs/status.md` 顶部、`docs/v147-regression-baseline.md`。
2. 查 WSL `git -C /home/river/op9r/linux status` / `git describe --tags --exact-match HEAD`，
   Windows `git status` / `git log -1` / `git ls-remote`，设备 `/dev/sde11` hash。
3. 不要在未知/未经告知的情况下刷机；需要操作设备时先核对授权与回滚镜像。
4. 若只是继续功能开发（如 hi-res、启动瞬态等），从 v147 基线建分支/提交，
   保持音频回归（直连S24_3LE/S16 + 登录PipeWire双向 + 听感）后再定新tag。

## 最终整理（2026-12-25 14:10）

- WSL kernel audited HEAD `cd85cbf1a` (48 patches, tags `v152-sensor-devinfo` and
  `audit-2026-12-25-v152`); see docs/kernel-audit-v152-2026-12-25.md.
- Config fragment now matches v152 build config exactly (158 symbols); patch series
  `git am --keep-cr` in clean v7.3.10 worktree produces identical tree.
- Userspace sensor patches/helpers: `patches/userspace/README.md`.
