# OnePlus 9R kernel patch series (Linux 7.3.10)

> **v153 Lemonades Kernel name (2026-12-25 14:30)**: WSL commit
> `a06b32262` sets `CONFIG_LOCALVERSION="-lemonades"`; the rebuilt Image
> self-reports `Linux version 7.3.10-lemonades`. Tag `v153-lemonades-name`.
> Local candidate `artifacts/bringup-v153/boot-v153-lemonades.img` SHA
> `dc0328ed…`; matching modules installed for `7.3.10-lemonades` in
> `/lib/modules/`, not yet flashed (current boot still v152). Also added
> `tools/vk4k-test` (Vulkan 1.3 4K fullscreen test, 59.81 FPS at 3840x2160)
> and `tools/internal-panel-toggle` (backlight-only internal panel toggle
> with DP safety). See docs/vulkan-4k-external-display.md.
>
> **v152 sensor-devinfo audit (2026-12-25 14:10)**: WSL HEAD
> `cd85cbf1a` (48 commits from v7.3.10), tags `v152-sensor-devinfo` and
> `audit-2026-12-25-v152`. Four audited commits: `ff66ca08c` binding,
> `06b39a5b5` driver, `d2b3a11c7` 9R DTS, `cd85cbf1a` config sync. The
> config fragment now matches the resolved v152 `.config` exactly
> (`CONFIG_QCOM_ONEPLUS_SENSOR_DEVINFO=y` added; stale hidden
> `CONFIG_SND_SOC_QCOM_OFFLOAD_UTILS=y` removed). Sensor files are LF,
> 0644, style-cleaned; checkpatch for the four commits has 0 errors.
> Full-series `git diff --check` clean; 48 patches apply to a clean
> v7.3.10 worktree with `git am --keep-cr` to identical tree hash
> `fc85182ce58…`. See [docs/kernel-audit-v152-2026-12-25.md](../docs/kernel-audit-v152-2026-12-25.md).
> Userspace sensor patches/helpers: [userspace/README.md](userspace/README.md).
>
> **v152 sensor-devinfo**: runs on v152 boot `36e845fb…`; accel/gyro/proximity
> live, GNOME rotation works (with 180° matrix + broadcast patches); light is
> TCS3408 `ambient_light_rear` via patched libssc; all #0–#15 accepted.
>
> **v150 Venus decode (2026-12-25 11:00)**: WSL HEAD `5bf53714d`, tag
> `v150-venus-decode` (44 commits). DTS enables `&venus` at boot with
> `firmware-name = "qcom/sm8250/venus.mbn"`. With pil-squasher-generated
> 9R venus.mbn (1,978,164 B) Iris probes and H.264 v4l2h264dec works; v150
> boot SHA `e08c2c2c…`; increment `v150-venus-decode.patch`; full refreshed.

> **v149 SLPI/sensor prep (2026-12-25 09:45)**: WSL HEAD **`9903669b0`**
> (tag `v149-slpi-fastrpc`, 43 commits). DTS enables `&slpi` with
> `qcom/sm8250/slpi/slpi.mdt`, adds 8MiB shared-dma-pool `fastrpc_mem` and
> `memory-region` for SDSP/CDSP; `fastrpc.c` reverts the client_id additions
> from same-model reference `op9r-ref-lemonades-linux` 0012. Increment
> [v149-slpi-fastrpc.patch](v149-slpi-fastrpc.patch); full patch refreshed.
> v149 boot candidate SHA-256 `951b4ab9a87eb5edd8921f9bd8e66ccdf6cd00dc0342de3758575b2edece6c8b`;
> DTB `657c9acabe8ab6fe4d22234b932820f3af6070668beedd2be016077ad76ae254`.
> v148/static-init remains rollback `/root/boot-v148-static-init.img`.
>
> **v146 audit baseline (2026-12-25)**:
> - WSL HEAD **`bd3d3ba74`** (tag **`v146-audit-20261225`**), 42 commits
>   from v7.3.10; v146 functional verification point `8c63ea721` (tag
>   `v146-audio-24bit-baseline`, 41 commits); previous v142 `2656d271c`,
>   v135 `d859fe6bc`, v120 `809e14fd2`. Work tree clean.
>   Audit commit only refreshes config comments/drops duplicate RPROC symbol;
>   rebuilt Image/DTB are byte-identical to v146. See
>   `docs/kernel-audit-2026-12-25.md`.
> - **`v146-audio-24bit.patch`** is the **v142→v146 incremental** (5 commits):
>   backport upstream `f29b683543cc` (q6asm PCM media format V4/V5 with
>   sample_word_size; fixes the ~48 dB S24 misalignment) and `e03e85ff7500`
>   (MI2S playback DAIs S24_LE/S32_LE + q6routing S32); add local
>   WCD/VA Capture S24_3LE→S24_LE CDC DMA BE fixup; omit S32_LE from the FE
>   playback formats so PipeWire negotiates S24_3LE. Verified on v146:
>   PipeWire playback/capture FE S24_3LE → BE S24_LE, Q6ASM V4 bps24/word24,
>   24-bit WAV + 1kHz loopback, user-confirmed normal and GNOME channel test
>   normal. v143 had one unresolved auto-reboot after a test that also ran an
>   unbounded regmap debugfs read; v144–v146 did not repeat it. See
>   `docs/audio-24bit-v146.md`.
> - v146 boot SHA-256 `816fb78cc2f99a9cf83071980704eebd60b7cf5015cfd6be916f22916a684219`;
>   Image `0cbb7593…c2c1`; DTB `014c0d17…1f91` (same as v142). Full patch
>   (42 commits) `a2c105a6404dc6a1751f0ff13a4d4922e57c0060bc414479b87591a52dbfe8b6`;
>   display-series (40) `05b4ba299a05e8ba322c8158e9efda85e47f5b79b73b0ff80b380c9b50d17c13`;
>   v146 incremental `1fc6e161…6e9e`; audit increment `bfc79e8c…29657b`.
>   Full/display verified by `git am --keep-cr` (42/40 commits, diff 0 vs
>   HEAD); incrementals from v116 with `git am --keep-cr` (10 commits, diff 0).
>   **Do not use `git apply --check` as final mailbox proof**; see audit report.
>
> **previous v142 baseline (2026-12-25)**:
> - WSL HEAD **`2656d271c`** (tag **`v142-audio-mic-baseline`**), 36 commits
>   from v7.3.10; previous v135 was `d859fe6bc` (tag `v135-audio-baseline`),
>   previous v120 was `809e14fd2` (tag `v120-baseline`). Work tree clean.
> - **`v142-audio-mic.patch`** is the **v135→v142 incremental** (1 commit):
>   restore the official `audio-routing` that connects TX DMIC0..5 to the
>   WCD938x MIC BIAS supplies (handset-mic DMIC1 → MIC BIAS1) and upstream
>   VA DMIC0/1 → `vdd-micb`; add official dmic01 input-enable; make VA
>   Capture BE one channel. Without the MIC BIAS routes, capture data was
>   all zeros after a start transient. Verified on v142: MIC BIAS1 On,
>   PipeWire 1kHz loopback RMS ≈1000, 12 s voice playback user-confirmed
>   clear. A ~6–8 ms full-scale capture-start transient (not 0.3 s) remains unresolved;
>   earpiece/headset UCM is not implemented.
> - v142 boot SHA-256 `8cf3c82bd136fa9824f1e5fb44cac163e79bef886295751ce8579d30141cff8a`;
>   Image `a825ab5c…3507`; DTB `014c0d17…1f91`. Full patch (36 commits)
>   `c1647488d45ea092dcc29752f8cce5ed86ee6fb6838f9c646489df231761b381`;
>   display-series (34 commits) `cab0843d…0ff89`; v142 incremental
>   `5f78c33c…ebc53`; all `git apply --check` clean on v7.3.10 / 4f76d7114 /
>   v135-audio-baseline.
>
> **previous v135 baseline (2026-12-25)**:
> - WSL HEAD **`d859fe6bc`** (tag **`v135-audio-baseline`**), 35 commits from
>   upstream v7.3.10 `ea5adf2e9e93`; previous v120 was `809e14fd2`
>   (tag `v120-baseline`). Working tree clean.
> - **`v135-audio-speaker.patch`** is the **v120→v135 incremental** (1 commit).
>   It replaces custom `tfa987x.c` with the mainline TFA9865 driver plus
>   TFA9873/TFA9874 backport, loads the stock 9R 605 `tfa98xx.cnt` (from
>   rootfs and initramfs), forces Speaker BE S24_LE, sets tertiary MI2S BCLK
>   to 3.072MHz, keeps SD1, and restricts Q6ASM playback/capture frontends
>   to S16_LE (PipeWire otherwise picks S24_LE and gets silent output).
>   Speaker + GNOME channel test/loudness/start-stop verified on v135;
>   **microphone still fails** (see `docs/audio-speaker-v135.md`).
> - v135 boot SHA-256 `02094ccfded2fc0cda92831873f730c19f9deb8694f70a0f49276eaf31f34e53`;
>   Image `c6eb4eee…1528e`, DTB `b792a134…6544` (DTS unchanged from v120).
>   Full patch (35 commits) SHA-256 `4ce985c1…1e324`; display-series
>   (33 commits) `e4d2bb58…4318`; v135 incremental
>   `f77dd70f…cfff4`; all `git apply --check` clean against v7.3.10,
>   4f76d7114 and v120-baseline respectively.
>
> **previous v120 baseline (2026-12-24)**:
> - WSL HEAD **`809e14fd2`** (tag **`v120-baseline`**), 34 commits from
>   upstream v7.3.10 `ea5adf2e9e93`.
> - **`v120-dp-altmode-dynamic-pd.patch`** is the **v116→v120 incremental**
>   series (2 commits: `3241bdb1a` DTS selectable PD capability objects and
>   `809e14fd2` TCPM DP-aware policy).  It adds no new charger voltage/current
>   values: caps-0 is 5V/3A only (default for monitors), caps-1 adds 9V/3A
>   (pure PD chargers, selected after VDM discovery shows no DisplayPort
>   SVID 0xff01).  `tcpm_reset_port()` selects caps-0 again on detach.
>   DTS opt-in `op9r,dp-altmode-low-pd`; `try-power-role="sink"` avoids the
>   v117 Try.SRC source-role hang.  No 12V/PPS/Warp.  Verified in v120 on
>   standard PD charger (9V/3A), 4K60 monitor (5V/3A stable + Page flip 0),
>   PC non-PD 5V/3A (2A/1.1A normal) and cold boot with monitor; details in
>   `docs/pd-dynamic-pdo.md`.
> - Full `op9r-7.3.10-bringup-full.patch` was regenerated for **34 commits**
>   (v7.3.10..v120); display-series patch for **32 commits**
>   (4f76d7114..v120).  All three were `git apply --check` tested against
>   clean matching bases (v7.3.10, 4f76d7114, v116 496778648).  Final v120
>   boot: `/root/boot-v120.img`, SHA-256
>   `db7feb75…cd2aa`; Image `814a0ee2…f76a`, DTB `b792a134…6544`.
> - v119 was a temporary userspace `select_usb_power_delivery` service; the
>   service/script was removed from the device and is not in this patch.

> **v116 addendum (2026-12-24)**: the table and verified notes below are the
> historical v55 series.  v116 was the previous baseline (below); see `docs/status.md`,
> `docs/pd27w-dp4k60.md` and `docs/gnome-coldboot-plane-ownership.md`.
>
> - `v116-dp4k60-pd15-27w-nonpd-stock.patch` — **incremental v110 → v116**,
>   not a patch against bare v7.3.10.  DTS: sink 5V/3A + 9V/3A (15W + 27W;
>   12V deliberately not advertised).  MP2650: gate charging on TCPM's
>   power-sink `ONLINE` property instead of the USB data role (DP Alt Mode is
>   host+sink); non-PD normal-temp path now uses official 605
>   `input_current_charger_ma=2000` / `temp_normal_fastchg_current_ma=1100`
>   (clamped to TCPM CURRENT_MAX).  Flashed as v116 boot
>   `eed28a0f…e2e36a852`; PD 9V/3A + DP 4K60 verified, non-PD physical test
>   pending.  v111 (boot `56594030…356a3d48`) is the prior verified PD/DP
>   baseline; its patch file remains as `v111-dp4k60-pd27w-gate.patch`.
> - **12V root cause (v115 debug)**: request 12V makes PM8150B Type-C
>   `TYPEC_MISC_STATUS` report `VBUS_ERROR=1` (`hw_misc=0xb9`) then
>   `VBUS_DETECT=0` (`0xc1`); TCPM only follows VBUS off.  Fast 500mA standby
>   (v113) and `CHG_EN=0` during transition (v114) do not help.  PM8150B
>   hardware VBUS error/protection state — not a Linux PDO-selection policy;
>   exact OVP threshold vs source-side cutoff still needs datasheet/schematic.
> - **v116 WSL source snapshot (historical)**: HEAD `496778648` (tag `v116-baseline`), clean
>   working tree.  `a41c73733` commits the previously uncommitted v57 audio
>   work that was already present in the v110/v116 Images; `496778648` commits
>   the final DTS/PD/charger state.  Both regenerated patch series below end at
>   this commit.  The 12V reject is a PM8150B hardware VBUS_ERROR, and the same
>   monitor is proven to support 12V/2.25A on Y700, so this is 9R-specific.
> - `mutter-51-mr5055-plane-ownership.patch` — **userspace**, not a kernel
>   patch.  Exact upstream Mutter MR !5055 (commit `09ba0354…`) applied to
>   Ubuntu 26.10's mutter 51.0-1ubuntu3, built locally as
>   `libmutter-51-0 51.0-1ubuntu3+op9r1`.  Fixes GNOME cold-boot primary-plane
>   ownership (`switching CRTC directly` → Page flip EINVAL).  Patch SHA-256
>   `bccabedfab0ca9d58101c1680f403a445f9bb1a36eb199cde1660ebd7372acf9`.

All patches apply on a clean upstream `v7.3.10` (`ea5adf2e9e93`) clone.
The authoritative working tree is WSL `/home/river/op9r/linux`, branch
`op9r-7.3.10`, with these commits:

| Commit | Subject |
| --- | --- |
| `bd2eb6d90` | `arm64: dts: qcom: add minimal OnePlus 9R build for Linux 7.3.10` |
| `4f76d7114` | `arm64: dts: qcom: lemonades: add USB2 serial and reserve GPIO banks` |
| `5b00df775` | `arm64: dts: qcom: lemonades: add MSM display, S3908 touch and USB3 host` |
| `7d04ceb16` | `arm64: dts: qcom: lemonades: add safe charging, QCA6390 WiFi and Bluetooth` |
| `d86f072ff` | `arm64: dts: qcom: lemonades: enable PM8150 power key` |
| `acdf040e1` | `power: supply: mp2650: apply official 605 PD input and fast-charge limits` |
| `3a6b6fe91` | `usb: typec: qcom-pmic-typec: write TYPEC_MODE_CFG and hold CCOUT on set_cc` |
| `03481605e` | `usb: typec: qcom-pmic-typec: fix Hard Reset frame type, SIG_TX completion, and RX restart` |
| `400889e73` | `arm64: dts: qcom: lemonades: enable Adreno 650 GPU and a650 zap firmware` |
| `962e1c78b` | `arm64: dts: qcom: lemonades: document 9R-signed a650 zap provenance` |
| `2e3289891` | `arm64: configs: lemonades: enable QCOM OSM L3 interconnect` |
| `fa5ca531f` | `Bluetooth: hci_qca: demote benign late IBS wake-ack to debug` |
| `3a346ecf6` | `arm64: dts: qcom: lemonades: add SM8250-AC 3.1872GHz Prime OPP` |
| `8ef553fbd` | `fix: avoid bootloader logo corruption and DSI clock warnings (K40S-proven display fixes)` |
| `acf4d7083` | `arm64: configs: lemonades: build FUSE in (=y)` |
| `de181606e` | `fix: align safe 605 hardware parameters and panel mode selector (remediation stage 1)` |
| `e11b44d4d` | `fix: use stock 120Hz panel timing and normal backlight range (remediation stage 2)` |
| `037134e1c` | `fix: align panel power rails/sequence and USB3 QMP L18 to official 605 (remediation stage 3)` |
| `45fe7f037` | `fix: adopt Y700 safe warning/config experience, optional pcie vddpe, and aligned Image wrapper` |
| `d20fb0096` | `revert: drop unsafe optional vddpe change (NULL regulator_enable crash)` |
| `81d461d10` | `fix: optional vddpe supply without NULL bulk enable (safe retry)` |
| `58637f296` | `fix: pin QCA6390 WiFi MAC to factory mail from DT local-mac-address` |
| `6f9e05cb5` | `fix: align remaining exact-605 USB2/3 and PCIe PHY tuning` |
| `525c71a93` | `arm64: dts: qcom: lemonades: complete R10 parent supplies` |
| `af2693ca2` | `drm: panel-samsung-amb655x: retain initialized power rails across unprepare` |
| `394e45a01` | `power: supply: mp2650: skip charger policy I/O while suspended` |
| `c1606a869` | `arm64: dts: qcom: lemonades: drop sysdev_is_parent from DWC3` |
| `2af252a6f` | `usb: dwc3: qcom: check HS-PHY L2 only for wakeup-capable host` |
| `597f944c2` | `drm/msm/dpu: demote inactive-CRTC no-encoder query to debug` |
| `ad765ca9d` | `arm64: dts: qcom: lemonades: enable USB-C DisplayPort alt mode` |
| `a41c73733` | `sound: add SM8250 OnePlus 9R audio bring-up` |
| `496778648` | `arm64: dts: qcom: lemonades: add v116 DP 4K60 and PD/charger baseline` |
| `3241bdb1a` | `arm64: dts: qcom: lemonades: add selectable PD capability sets` |
| `809e14fd2` | `usb: typec: tcpm: select sink PDOs by DisplayPort Alt Mode` |
| `d859fe6bc` | `sound: fix OnePlus 9R TFA9874 speaker path and force Q6ASM S16 frontend` |

Files:

- `op9r-7.3.10-bringup-full.patch` — all 42 commits from upstream v7.3.10 to
  `bd3d3ba74` (v146 audit).
- `op9r-7.3.10-display-touch-usb-charge-wifi-bt.patch` — commits after
  `4f76d7114` only (40 commits: display, touch, USB3, charging/PD policy,
  WiFi/BT, power key, TCPM protocol fixes, Adreno GPU, CPU DVFS, power key DTS,
  BT debug, v50 exact-605 PHY tuning, DP Alt Mode, audio, v116, v120, v135, v142, v146 and v147).
- `v120-dp-altmode-dynamic-pd.patch` — v116→v120 two-commit incremental
  (DTS caps-0/caps-1 + TCPM DP SVID policy).
- `v135-audio-speaker.patch` — v120→v135 one-commit incremental: TFA9865 /
  TFA9874 (stock container), Speaker BE S24_LE, tertiary MI2S 3.072MHz,
  Q6ASM S16-only FE. Detail and unresolved microphone in
  `docs/audio-speaker-v135.md`.
- `v142-audio-mic.patch` — v135→v142 one-commit incremental: official
  `audio-routing` for DMIC ↔ MIC BIAS/vdd-micb, dmic01 input-enable and
  VA Capture 1ch. Detail in `docs/audio-mic-v142.md`.
- `v146-audio-24bit.patch` — v142→v146 five-commit incremental: upstream
  q6asm V4/V5 24-bit fix, MI2S BE 24/32 formats, S24_3LE capture BE fixup,
  and FE playback S24-only to make PipeWire negotiate S24_3LE. Detail in
  `docs/audio-24bit-v146.md`.
- `v147-audit-config.patch` — v146→audit one-commit incremental: config
  comment refresh and duplicate `QCOM_RPROC_COMMON` removal; no Image/DTB byte
  change. Detail in `docs/kernel-audit-2026-12-25.md`.

**Apply method**: these files are `git format-patch` mailboxes. Tested with
`git am --keep-cr` (needed because v120 `tfa987x.c` is CRLF and v135 deletes
it); `git am --keep-cr` full → 42 commits and display → 40 commits from their
bases produce tree identical to HEAD. v120→v135→v142→v146→v147 from
`v116-baseline` produces 10 commits and diff 0. `git apply` on the whole
mailbox can silently leave `tfa987x.c` behind (same path created then deleted),
so it is not a valid reproducibility check for the full series.
`*.patch -text` in `.gitattributes` keeps these exact CRLF bytes.

**Historical plain diffs**: `v111-dp4k60-pd27w-gate.patch` and
`v116-dp4k60-pd15-27w-nonpd-stock.patch` are v110/v111-era plain diffs, not
mailboxes of the current chain. Their base commits are not in the current WSL
history; the v116 file does not `git apply --check` on v116 parent
`a41c73733`. Keep for provenance only; do not use to rebuild v146.

## Provenance and audit notes

- **v50 exact-605 PHY tuning (2026-12-24)** — `param-audit-round2-605.md`.
  USB2 HS PHY typed overrides decoded from the 605
  `qcom,param-override-seq`; DWC3 HIRD=0x10 and
  `tx-fifo-resize`/`has-lpm-erratum`/`sysdev_is_parent`; USB3-DP QMP table
  aligned to all 144 stock writes and PCIe Gen3x1 `0x574=0x3f`; `ramoops
  devinfo-size`; stale comments. v50 itself was superseded by v52/v53. Real
  v52 testing showed `linux,sysdev_is_parent` makes DWC3 use its qcom parent
  (which has no IOMMU mapping; the mainline child carries `iommus = <&apps_smmu
  0 0>`): SMMU context faults on gadget connect/resume and DWC3 suspend
  `-EAGAIN`. **v53 removed only that property**; other 605 PHY/DWC3 tuning is
  retained.
- **v51 R10 parent supplies (2026-12-24)** — after user accepted community
  consensus for values absent from 605, DTS adds four mainline/community
  parent links (`vdd-l2-l10`, `vdd-l1-l8`, `vdd-l2-l3`, `vdd-l7-l11`) and sets
  `vreg_bob` min to the exact-605 `qcom,init-voltage` 3312000 µV (mainline min
  constraint). Now flashed as part of v53; regulator_summary readback showed
  BOB 3320 mV (PMIC rounding) and the parent links present. This is
  community-inferred topology, not a 605 claim: `docs/r10-parent-supply-research.md`.
- **v52/v53 power policy (flashed and tested)** — `docs/power-suspend-y700-align.md`.
  Kernel v52: AMB655X keeps its initialized vddio/vout/vdd rails across
  unprepare (no voltage/order change), MP2650 skips charger policy I2C while
  suspended. v53 (`c1606a869`) fixes the DWC3 DMA regression described above;
  no sleep hook remains. Final userland is **Phosh-native ScreenSaver**:
  `idle-delay=180`, `lock-enabled=false`, `idle-dim=false`,
  `sleep-inactive-*=nothing`, `power-button-action=nothing`; the
  `op9r-screen-toggle` service is now only a touch wake helper calling
  `org.gnome.ScreenSaver.SetActive(false)` (it never writes bl_power/DRM/
  regulator); a manual "Sleep" launcher runs `systemctl suspend`. v53 boot
  `f121da81…4bcd6` flashed; RTC s2idle success=1 fail=0; user manually woke
  v52 s2idle with the physical power key. Remaining: one DWC3 HS-PHY not-in-L2
  warning after resume; real-hardware touch idle-timer reset still to hand-test.

- **v54 DWC3 L2 check** — `docs/power-suspend-y700-align.md` §1.4.
  Upstream proposal by Fabricio Akio (2026-09-28, msg-id
  `20260928-dwc3-qcom-l2-check-v1-1-43c5c6e97922@gmail.com`; Thinh Nguyen ack):
  in peripheral mode DWC3 disconnects and powers the PHY off before glue
  suspend, so L2 is never entered; only a wakeup-capable host relies on it.
  Restrict the check to `dwc3_qcom_is_host(qcom) && wakeup` in both glue
  drivers. On 9R `dwc3-qcom-legacy` this removes the false "HS-PHY not in L2"
  on every s2idle (v54, `2af252a6f`).
- **v55 DPU no-encoder log** — `597f944c2`: during Phoc connector-off/suspend,
  an inactive CRTC can briefly have no encoder and the vblank/scanout query
  paths already return safely; change those two DRM_ERROR calls to
  DRM_DEBUG_KMS only. On v55 s2idle+RTC gives `dmesg -l err,warn`=0; no
  SMMU fault, no HS-PHY or DPU errors. v55 boot `56ec374d…39905` flashed;
  the final userland helper in `rootfs/overlay` adds
  `org.gnome.SessionManager.Presence.SetStatus(0)` before
  `ScreenSaver.SetActive(false)` so a wake-by-touch restarts the 180 s idle
  timer (15 s shortened e2e verified).

- **Display / DSI / DPU / optional GPU regulators** — adapted from
  `minhtritt1996/lemonades-linux` patches 0002 (panel-samsung-amb655x),
  0003 (synaptics_s3908), 0004 (DSI skip link clk), 0005 (GPU optional regs)
  and 0013 (DPU LMS).  Board supplies, reset/IRQ, pinctrl, panel rails and
  backlight values are from the exact LE2100 ColorOS 14.0.0.605(CN01) DTB.
  No full upstream community DTS/config was applied.
- **Touch** — S3908 on i2c13@0x4b, IRQ GPIO39 level-low, reset GPIO38
  active-low, vdd 3.008 V (PM8150 L13), vcc 1.8 V (PM8150L L1); official 605
  OTA values.  Mainline QUPv3 wrapper 1 had to be enabled for i2c13 to probe.
- **USB3 host** — QMP combo PHY, PM8150B Type-C TCPM and VBUS regulator.
  Sink PDO set comes from official 605 `qcom,default-sink-caps`
  (5V/3A, 9V/3A, 12V/2.25A); source role is 5V/3A for the attached NIC.
  No DisplayPort alt-mode.  This is mainline QMP/DWC3 and needs no vendor
  protocol driver for 5V host mode.
  **Charging** — `drivers/power/supply/mps_mp2650_charger.c` is the
  minhtritt patch 0015 driver (GPL-2.0-only), with local defaults
  95% start / 100% end and DWC3 role-switch gating so CHG_EN can only be
  enabled when `usb_role_switch_get_role()==USB_ROLE_DEVICE`.
  v37 adds an `mp2650_apply_power_policy_locked()` policy using official
  LE2100 605 `kona-mtp.dtsi` values: with `USB_ROLE_DEVICE`, an active PD
  contract and BQ27541 temperature 16..45 C, set REG00/REG0F input limit to
  `min(3A, tcpm CURRENT_MAX)` and REG02 fast-charge current to 3A. Otherwise
  restore the probe-time boot defaults (observed 1.5 A input / 0.3 A charge).
  Float voltage (REG04) is not written; no calibration is written.
  BQ27541 is mainline `bq27xxx` on i2c16@0x55 (read-only).
- **Power key** — enable mainline `&pon_pwrkey` (`qcom,pm8941-pwrkey`) and
  build `CONFIG_POWER_RESET_QCOM_PON=y` + `CONFIG_INPUT_PM8941_PWRKEY=y`.
  `pm8150.dtsi` leaves the child disabled and without its `qcom,pm8998-pon`
  parent built in the child is not populated. The resulting input is
  `pm8941_pwrkey` (KEY_POWER, event0). GSettings for user phosh:
  `org.gnome.settings-daemon.plugins.power power-button-action='nothing'`,
  `sleep-inactive-ac-type='nothing'`, `sleep-inactive-battery-type='nothing'`.
  A short press woke DPMS blank (`backlight bl_power` 4 → 0) with no suspend.
- **USB-C PD protocol / E-Marker-active cable compatibility** — two
  `qcom-pmic-typec` fixes cherry-picked from the Y700 tree (author Jiekai He,
  source commits `a65bd019a8bd5394ff2c39a6d846bb4da9157e1b` and
  `87a48caa333d555e49a8eb2896e0356a75f533ac`; our v7.3.10 files were
  identical). `set_cc` now writes `TYPEC_MODE_CFG`, holds CCOUT during
  PR_SWAP and uses `EXIT_SNK_BASED_ON_CC`; the PD PHY sends the correct Hard
  Reset frame type, completes TX in the SIG_TX IRQ rather than only logging
  `isr: tx_sig`, and restarts RX when re-enabled. With a Y700-working
  E-Marker C2C cable: 9V/3A, REG00/02/0F=0x3C, BQ Charging +186..288mA for
  30s, tx_sig count 0. (Sink still has no `port0-cable` sysfs; cable identity
  discovery is a source/DFP action and is not required for this fixed PDO.)
- **Adreno 650 GPU (v39)** — mainline gpu/gmu/adreno_smmu nodes enabled
  (`&gpu/&gmu okay`, `gpu_zap_shader firmware-name=qcom/sm8250/a650_zap.mbn`).
  Chip 06050002 (A650 rev .2), gpucc GDSC supplies, official 7 OPPs, and
  gpu_mem 0x8e21a000/0x2000 match the 605 source. Firmware: plain
  `qcom/a650_gmu.bin` (41548 B, df79fa84…) and `qcom/a650_sqe.fw` (31964 B,
  c863ceac…) plus **9R board-signed 605 zap** `qcom/sm8250/a650_zap.mbn`
  (13964 B, SHA-256 2b0e2832…1637; candidate from
  op9r-ref-divyam-dotfiles hosts/lemonades, still not extracted/compared from
  vendor partition). Generic linux-firmware A650 zap is rejected by PAS with
  -EINVAL. `eglinfo -B` surfaceless reports freedreno FD650 / GL 4.6 / GLES
  3.2; GPU debug reports gpu-initialized 1, GMU v2.1.8. Phoc used GLES2 with `WLR_DRM_NO_MODIFIERS=1` and `WLR_NO_HARDWARE_CURSORS=1`
  in v39–v41 (plain gles2 faulted). The final userspace setting (03:36) is pure
  `WLR_RENDERER=vulkan` only: Phoc log shows "Vulkan device: Turnip Adreno
  (TM) 650", active, gpu fault/hangcheck 0, GL_CONTEXT_LOST 0, Chinese app-grid
  grim screenshot normal; the GLES2 workaround envs were removed. No kernel
  commit for this change.
- **CPU DVFS / dmesg (v40-v41)** — `CONFIG_INTERCONNECT_QCOM_OSM_L3=y` brings
  in the 18590000 epss_l3 consumer, so qcom-cpufreq-hw probes (policy0/4/7).
  CPU7 gains the SM8250-AC `opp-3187200000` (peak-kBps 8368000 51609600) so
  the LUT's 3187200 kHz no longer gives Voltage update failed. Also add
  cmdline `irqchip.gicv3_nolpi=1` (no ITS node), make boot-ubuntu-init
  progress `<6>` info, and demote only the benign late HCI_IBS_WAKE_ACK
  BT_ERR to BT_DBG. v41 dmesg warn count 127 (was 135); remaining big block
  is one upstream DSI clk reparent WARN stack plus UFS ICE, firmware
  alignment and clk_ignore_unused/genpd notices; no claim of zero dmesg.
- **QCA6390 Wi-Fi** — mainline `pwrseq-qcom-wcn`, `ath11k`, `ath11k_pci`,
  MHI, QRTR and PCIe0.  PMU/PCIe supplies and the rail voltage constraints
  come from the official 605 CNSS and regulator nodes: S6 950 mV,
  S8c 1.352 V, newly exposed S5a 1.904–2.04 V, plus existing S4a 1.8 V.
  Firmware (`ath11k/QCA6390/hw2.0/{amss,m3,board-2}.bin`) is packed into
  the initramfs because the built-in PCIe driver probes before switch_root.
- **QCA6390 Bluetooth** — mainline `hci_qca`/bluez 5.85 on UART6,
  QCA6390 BT_EN GPIO21, SWCTRL GPIO124, internal PMU LDO supplies.
  The stock NVM exposes placeholder address `00:00:00:00:5A:AD`; K40S
  documents the same issue and uses `local-bd-address`.  Our value is
  a locally administered value derived from this device's Wi-Fi MAC
  (literal bytes in the DTS; not K40S's address).  K40S's hci_qca log-level-only change is not needed.
- **Firmware / initramfs** — plain `.bin`/`.tlv` files are required because
  the active kernel has `CONFIG_FW_LOADER_COMPRESS` unset.  The initramfs
  source directory is `artifacts/initramfs-firmware` and
  `scripts/wsl/build-initramfs.sh` gained `EXTRA_FIRMWARE=...`.

## Verified (v49, 2026-12-24)

- boot v49 SHA `443f10022ffb95e40dbb97469b370504ec617584c327be2baa7bb73c204d227a`
  (Image `f4087ba6e3c55d49b484c58ce7753c15529636d5e32fe22a63fb7d169b8a47c3`,
  DTB `cf1fe3f53a6051451d2e612a510eb3d20aa0a41dc56a1fe1aebeac9f365142a1`)
  boots Ubuntu; MSM DRM panel + S3908 touch + apt official Phosh 0.54 auto GUI.
- WiFi `wlp1s0` ath11k hw2.0 scans and connects; Bluetooth hci0 `UP RUNNING`
  at the locally administered DT address and scans devices.
- BQ27541 capacity/voltage/temp visible.  MP2650 CHG_EN is inhibited in USB
  host/NIC mode and enabled in sink; 5V charger test reached Full with CV
  current taper and EOC, then Not charging.
- v37 read boot defaults REG00/REG0F=0x1E (1.5 A) and REG02=0x06 (0.3 A).
  With 9 V/3 A PD and BQ 30.4 C the policy set REG00/REG0F/REG02=0x3C (3 A),
  dmesg logged `PD policy: input=3000mA charge=3000mA`, tcpm stayed 9 V/3 A,
  and BQ reported Charging at 90-91% with +60..127 mA.  At this high SOC the
  battery current is CV-tail small; a lower-SOC high-current (3 A) test was
  not measured.  Float voltage was not changed.
- `pm8941_pwrkey` input exists in v37 and a physical short press woke the
  DPMS-blanked screen (backlight bl_power 4 → 0); sleep/suspend targets stayed
  inactive with power-button-action=nothing and inactive-battery-type=nothing.
- v38 adds the two Y700 qcom-pmic-typec fixes and was tested with the
  Y700-working chip cable: 9V/3A, `usb_type=[PD_PPS]`, REG00/02/0F=0x3C,
  MP2650 Charging, BQ 91% +191→288mA over 30s, 33.5–33.6°C, zero `isr: tx_sig`
  messages (v37 had repeatedly logged `isr: tx_sig`).
- USB-PD **9V/3A (27W) fixed PDO** verified on 2026-12-24 with a Y700-proven
  USB-PD charger (tcpm 9,000,000 uV / 3,000,000 uA, MP2650 Charging, stable).
  Its `usb_type=[PD_PPS]` is TCPM capability classification from the source PPS
  APDO; our sink-pdos has only Fixed PDOs and no PPS request was made.
  **12V/2.25A** is not separately verified. OnePlus factory charger is
  proprietary/non-PD and only gave 5V.
- v39: Adreno 650/FD650 works in Phoc GLES2 with
  WLR_DRM_NO_MODIFIERS=1 + WLR_NO_HARDWARE_CURSORS=1; fault/ctxlost 0,
  GPU devfreq transitions observed. v40-v41: CPU DVFS active; 135->127
  dmesg warn lines; remaining are the upstream DSI clk warning stack, UFS
  inline-encryption notice, firmware load alignment, and clk_ignore_unused /
  pd_ignore_unused notices.
- Apps via apt and Chinese locale/IBus libpinyin are installed and verified
  in the live rootfs; see docs/status.md (apps: gnome-calls, chatty,
  gnome-snapshot, contacts/calendar/weather/maps/music, loupe, evince, etc;
  user service op9r-ibus-pinyin.service selects the IBus engine at boot).
- v42: K40S-proven display early GPIO75 reset + clk orphan fix + fresh fbdev;
  DSI PLL warnings gone, boot 8.51→~4.4s; Phoc Vulkan remains active.
- v43–v46: FUSE=y, xdg-desktop-portal-wlr, rtkit, accounts-daemon ordering,
  ModemManager enabled, calls-daemon masked, unused boot timers disabled;
  system+user failed units 0. 605 remediation stages 1–3 applied and verified:
  L2C 1280mV, L11C 3104mV, L14A 1800mV, L18 912mV, 120Hz vrefresh, backlight
  max 2047, MP2650 clamp, source PDO 5V1.5A, BT_EN/UART6/I2C5/touch reset.
  v46 dmesg err,warn = 5 (alignment, pcie dummy, UFS ICE, clk/genpd ignore).
  R10 parent supply links held (no 605 evidence). See docs/param-remediation-605.md
  and docs/y700-guidance.md.
- Not enabled: GPU acceleration is enabled (Vulkan Phoc); audio, camera sensor/
  ISP, modem, vendor proprietary charging/PPS remain unavailable.
