> **2026-12-24 整改更新（v49）**：本文件是**初始只读审计**。P1/P2 中所有有 605 证据的项目已在
> v44–v46 实施并读回验证：面板 L2C vout 1.28V / vddio→vout→vdd 顺序、L11C 3.104V、
> 120Hz timing 与 panel connector 修复、L18=912mV、MP2650 contract clamp、PCIe L11 删除、
> source PDO/op-sink、BT_EN/UART6/I2C5 400k/touch reset、backlight 2047。**R10 mainline-only parent-supply links** 在 v49 时 HOLD；2026-12-24 后续复核确认应为 **四条**（v44 加入 L2C 后 `vdd-l2-l3-supply` 同属这一类），用户接受社区共识后 **v51 已写入**（社区推断、非 605 原文；详见 `docs/r10-parent-supply-research.md`）；其它有意保留的差异见
> `docs/param-remediation-605.md` 的“What remains unchanged deliberately”。下面审计文字
> 保留为历史证据，不应再作为当前 “未整改” 状态引用。

# OnePlus 9R (LE2100) hardware-parameter audit against ColorOS 14.0.0.605

Date: 2026-12-24. Scope: board-specific values introduced or enabled by
`kernel/dts/sm8250-oneplus-lemonades.dts` and the kernel patches/drivers
(panel, touch, MP2650, TCPM, USB, WiFi/BT, PMIC regulators), compared with the
exact-605 official devicetree (`op9r-ref-official-devicetree-u14`, project
20828) and official kernel sources. The detailed read-only evidence table is
in `artifacts/research-param-audit.md` (ignored, not committed).

Verdict: **not all values are identical to the stock firmware.** The
differences below are real; do not present the port as 605-identical until
they are fixed or explicitly accepted. No high-risk parameter was changed
solely from this audit.

## P1 — discrepancies to fix or explicitly verify

1. **Panel power sequence.** The panel driver enables only `vdd` then `vddio`;
   the stock sequence is `vddio (1.8 V) -> vout (1.28 V, PM8150A L2) ->
   vdd (3.104–3.304 V, PM8150A L11)`. `vout` is not modelled, and L11 stays
   at the bootloader 3.0 V because our range min is 2.9 V. Display works
   because ABL left the rails on; a re-prepare cycle does not follow stock
   ordering. Needs a panel-driver supply/ordering change and careful testing.
2. **120 Hz mode vertical porch.** The 120 Hz panel mode uses `vfront=1208`
   (same as 60 Hz), giving vtotal 3620 and pixel clock 512,592 kHz. Stock
   120 Hz is `vfront=4, vback=8, vpulse=4`, vtotal 2416, 342,106 kHz. The
   driver is byte-identical to a community patch, not official. Changing it
   affects DSI link timing; re-test before adopting.
3. **USB3 QMP PHY L18.** Official `qcom,vdd-voltage-level = <0 912000
   912000>`; our range 800000–920000 lets it stay at 800 mV. USB3 host works,
   but it is not proven that the rail is actually at the official 912 mV.
   Read back `regulator_summary` before writing anything.
4. **MP2650 policy low-current edge case.** The v37 policy rounds
   `CURRENT_MAX` down but then forces a 500 mA floor and falls back to 3 A if
   `CURRENT_MAX` is 0/unavailable. A <500 mA contract would be over-drawn.
   Recommended: skip the raise/baseline if the contract is <500 mA or unknown.
   (Normal PD 9 V/3 A and observed chargers are unaffected.)
5. **PCIe `vddpe-3v3-supply`.** Our PCIe0 points this at L11C (also the panel
   2.9–3.3 V rail). Official PCIe0 has only the 1.8 V (L9) and 0.9 V (L5)
   supplies; the mainline driver tolerates dummy supplies. As written, PCIe
   keeps the panel rail enabled, preventing power-down. Drop it only after a
   WiFi/PCIe regression test.

## P2 — fidelity gaps / conservative choices (lower risk)

- Backlight `max_brightness=1023`, default 360, vs official normal max 2047 /
  full 4095; lower peak is conservative but not official.
- PD source PDO 5 V/3 A + flags is community/upstream, not 605 (vendor source
  default is 5 V/1.5 A). The sink PDO set is exact (5 V/3 A, 9 V/3 A,
  12 V/2.25 A with the first-PDO flags). `op-sink-microwatt=18 W` is a K40S
  value; official has no equivalent and Y700 uses 10 W.
- BT_EN pinctrl uses 16 mA/pull-up enabled state; official only defines the
  sleep state drive2/pull-down. SW_CTRL pull-down is K40S-derived (605 names
  GPIO124 only). WLAN_EN pre-enable low state is a safe mainline choice.
- UART6 upstream pinctrl lacks official drive2/bias values (BT works; low
  risk). I2C5 runs at 100 kHz instead of official 400 kHz. Regulator parent
  supply links (L2A/BOB, L1C/S4, L11C/BOB) are not modelled. Touch reset
  pinctrl omits output-low (driver drives the GPIO). Panel command stream has
  small ordering/delay differences and an extra 120 Hz DCS 0x53 0x20.
- Several old DTS comments still say "no charger/panel/touch writes"; the
  current driver actually writes MP2650 REG00/0F/02 and enables display/touch.
  Update comments when next editing the DTS.

## Must remain as-is (verified matches / deliberate safety)

- Regulator ranges/maxima match official except deliberate lower maxima/minima
  (S5/S6/S8 narrowed to the official WLAN required rails; S4 fixed at 1.8 V).
  S5/S6/S8 apply_uV raises only below the official WLAN requirement.
- WiFi/BT/UFS/USB HS/QMP/PD PHY/touch supply mappings were checked; volume
  keys, PM8150 PON power key (KEY_POWER, 15625 µs debounce, pull-up) match.
- MP2650 register map, 50 mA steps, PD ICL/FCC 3 A, 16–45°C window,
  `normal_bat_decidegc=160`, 95/100 software thresholds, sink-only CHG_EN
  gate, watchdog-off and non-PD boot-default restore are deliberate
  (non-PD official is 2 A/1.1 A; our restore is lower 1.5 A/0.3 A).
- `local-bd-address` is a valid locally-administered address derived from the
  device WiFi MAC (stock NVM placeholder is unusable).
- GPU enablement (v39) adds no numeric regulator/clock values: mainline
  GPU/GMU uses gpucc GDSC power domains, chip id 0x06050002 matches official
  605; gpu_mem 0x8e21a000/0x2000 and the 7 OPPs match official. The generic
  linux-firmware A650 ZAP is rejected by PAS; the 9R board-signature candidate
  (13,964 B, SHA-256 2b0e2832…1637) is required and was validated on device.


Final closure (v49): all warnings in dmesg cleared (0 err,warn), see `docs/param-remediation-605.md` Final closure v47–v49.
