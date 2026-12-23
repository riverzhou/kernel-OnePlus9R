# SM8250 TLMM pinctrl 启动卡死：定位与修复（2026-12-23）

## 结论

OnePlus 9R 的最小主线 DTB 必须保留 SM8250 的 GPIO 保留区：

```dts
&tlmm {
	gpio-reserved-ranges = <28 4>, <40 4>;
};
```

没有这个属性时，`gpiochip_add_data_with_key()` 的逐 pin 初始化会调用
`msm_gpio_get_direction(gc, 28)`，读取 TLMM `NORTH` tile 的寄存器后不再返回。
gpiochip 注册永远完不成，USB PHY/UDC 等依赖它的后续 deferred probe 也来不及发生，
最终内核被启动看门狗复位（屏幕表现为日志停住后循环重启）。

此属性只把 GPIO 28–31 和 40–43 从 Linux GPIO valid mask 排除；不改变电压、电流、
时钟、GPIO mux/方向或任何板级电气参数。官方 9R DTB 中这些 pin 只作为固定 pinmux
状态出现，不当作普通内核 GPIO 用。

## 证据

- 上游 `arch/arm64/boot/dts/qcom/sm8250-mtp.dts` 第 802 行、`sm8250-hdk.dts` 第 400 行
  都写着完全相同的 `gpio-reserved-ranges = <28 4>, <40 4>`。
- `D:\GitHub\K40S\kernel\dts\sm8250-xiaomi-munch.dts` 的 `&tlmm` 也保留同样两段；
  K40S 的 GPIO 28 不在 valid mask 中，因此没有触发该路径。
- 本机 v17 DTB 用 `fdtget -t x ... /soc@0/pinctrl@f100000 gpio-reserved-ranges`
  读回 `1c 4 28 4`。
- v17 启动后：
  - `/sys/bus/platform/devices/f100000.pinctrl/driver → sm8250-pinctrl`；
  - `/sys/kernel/debug/devices_deferred` 只剩
    `18591000.cpufreq	qcom-cpufreq-hw: Failed to find icc paths`；
  - `/init` 可执行，COM9 root shell 可用。

## 定位过程（临时诊断，已从正式树还原）

1. 最初只刷自己的最小内核：能打印 dmesg（simplefb 工作），但随后看门狗复位。
2. 用 `initcall_debug`：最后打印停在 `deferred_probe_initcall` 内的
   `sm8250-pinctrl` 附近。
3. v12 启动参数加 `initcall_blacklist=sm8250_pinctrl_init` 后系统稳定到 initramfs，
   并枚举 USB ACM（COM9）。这证明 TLMM pinctrl probe 是阻塞点。
4. 把 `CONFIG_PINCTRL_SM8250` 临时改成 `=m`（core 仍为 `=y`），在 initramfs 内
   用 BusyBox `insmod pinctrl-sm8250.ko`。在 `pinctrl-msm.c`、`gpiolib.c` 加
   `OP9R_*_DIAG` 打点后，日志依次通过：
   - `probe enter → ioremap done → pm reset setup done → irq=153`
   - `register_and_init done → pinfunctions added → pinctrl_enable done`
   - `msm_gpio_init begin → gpiochip_add_data begin`
   - `allocate gdev done → device_initialize done → ngpios=181`
   - `desc/label allocated → base=546 list add done`
   - `set_names ret=0 → set_names done → init_valid_mask done`
   - 每轮 desc 打点打印到 `desc 28 call get_direction` 后停止。
5. 第 28 个 pin 在 `sm8250_groups[28]` 中是 `PINGROUP(28, NORTH, ...)`，`ctl_reg =
   0x1c000`。前面的 SOUTH/NORTH pin 0–27 都成功，说明是“未保留 pin”被扫描导致。
6. 加入上游/ K40S 的 `gpio-reserved-ranges`，恢复 pinctrl 内建、还原所有调试打印后，
   v17 正常启动并绑定驱动。

## 正式配置/产物

- 内核提交：`4f76d71145ee8fb472bb891bd22cb238315e0edd`
  （`arm64: dts: qcom: lemonades: add USB2 serial and reserve GPIO banks`）。
- DTB SHA-256：`877cfa6cc2acfa2b85950e96d7e81db758c53bfa5cba8e2d53dfe5997547a801`。
- Image SHA-256：`24325043ce4059efc577c522aef263019584389eb967f3c5f9ae076f5933c7be`。
- 正式 v17 boot：`artifacts/bringup-v17/boot-v17-clean-reserved-padded96.img`
  SHA-256 `6ea020c49702bc3cd25e1f77bdaecd993809b4ead527c467ce7e4f6ea37fb102`。
- 串口：Windows `VID:PID=0525:A4A7` COM9；完整 dmesg 在
  `artifacts/bringup-v17/dmesg-clean.txt`。
- 临时调试脚本仅保留在 `scripts/wsl/patch_*debug*.py` 与
  `scripts/wsl/build-mhtcfg-test.sh` 供复现；正式运行内核不包含任何
  `OP9R_*_DIAG` 字符串。
