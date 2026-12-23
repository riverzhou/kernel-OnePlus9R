# 硬件安全最高原则（不可违反）

> 用户 2026-12-23 明确要求：**移植驱动要特别当心各种硬件的参数，特别是电压电流之类会
> 损坏硬件的参数，绝对不能把硬件搞坏了。这条要写入最高原则。**

本文件是 [AGENTS.md](../AGENTS.md) 第 0 节的展开，与其冲突的任何进度、参考代码或
“先试试看”均无效。

## 1. 范围与适用对象

适用于 OnePlus 9R / `lemonades`（`LE2100`，SM8250-AC）从原厂 Android 固件到主线 Linux
7.3.10、Ubuntu 26.04.1 与 Phosh 的全部工作，包括 DTS/DTBO、内核驱动、regulator、PMIC、
充电、USB/Type-C、显示/触控、音频、传感器、存储、相机、modem、引导镜像与用户态脚本。
“只是改个 DTS 属性”“只测一次”“社区都这样写”都不是绕过审计的理由。

## 2. 参数来源的权威顺序

1. **本机当前固件/槽位的原厂 DTBO、原厂 boot/dtbo 里的 DTB、原始分区只读快照**
   （先记录设备型号、固件版本、slot、SHA-256）。
2. **与当前固件版本匹配的官方内核源码、官方 defconfig/fragment、官方模块和
   vendor/odm 配置**（OnePlusOSS 的 `op9r` 分支只能先作为候选，必须和设备实际版本对照）。
   用户 2026-12-23 明确要求：**既然官方已发布源码，官方源码/参数就是最核心的参考，
   一切参数以官方版对齐。** 具体到本机，权威顺序是：本机 OTA 所选 DTB/DTBO（同一构建、
   同一硬件索引）→ 官方 `op9r` 内核/模块/设备树中与此型号对应的节点与源码 → 本机
   官方 OTA 中可读到的配置。K40S/Y700/Nura 的 OnePlus 8T 等社区内容只提供代码结构和
   驱动写法，不能成为电气/时序参数的来源；若与官方不一致，立即以官方为准或保持禁用。
3. **本机原厂 vendor/odm 等镜像中可读到的配置/驱动表**，以及本机只读实测
   （sysfs、debugfs 只读、dmesg 等）。
4. 同型号社区移植（如 lemonades 专属的 UniXNU/UT/LineageOS/发行版移植）——只作候选，
   必须回到 1/2/3 核对；矛盾时记录并保守处理。
5. 其它 SM8250 机型（K40S、Y700、nura、一加 8T/9/9 Pro 等）——只能参考代码结构、
   驱动写法与已知坑，**不得照抄电气/时序数值**。

没有本机来源的数字不得进入可运行镜像。只有本机现有证据支持、且改动是收窄/更保守的
限制时，才可能在不扩大原厂上限的前提下先行采用；仍需记录依据。

## 3. 必须逐项审计的参数类别

- **电源/充电**：PMIC/SPMI regulator 的电压、电流限值、模式、always-on/boot-on、最小/最大
  电压、OCP、软启动；PM8150B 的 FCC/FV/ICL/终止电流/JEITA/热回退/OTG/VBUS/PD PDO；
  电荷泵、无线充电、电量计校准/写寄存器；任何 `qcom,init-voltage`、
  `voltage-max-design-microvolt`、`fcc-max-microamp`、`switched-mode`、`force-mode`、
  `qcom,init-current`、ADC 校准表。
- **时钟/PLL/PHY**：显示 PLL/DSI PHY 分频与 lane 配置、CPU/GPU 频率表、UFS 时钟与
  gear、USB QMP/DP combo PHY、未审计的 `assigned-clock-rates` 或 PLL 重配代码。
- **GPIO/复位/上电时序**：有效电平、reset/enable/irq、电源轨先后、延迟、面板/触控/相机/
  音频功放初始化序列、bootloader 遗留状态。不能把 GPIO 从原厂状态随意拉低/拉高。
- **显示/背光**：LCD bias、正负压、背光电流、亮度档位、DSC/刷新率、PHY 时序；不能为
  “调试亮度”拉满背光或改 boost。
- **大电流/易热外设**：功放、马达、扬声器、相机 VCM/闪光灯、无线/蜂窝射频、USB OTG
  boost；初始 bring-up 默认全部不启用。
- **存储/基带/安全**：UFS PHY、ICE、modem 分区、PIL 固件、TZ/QSEE、verified boot、AVB、
  frp、misc、persist/calibration；只读研究，禁止为首启写这些。
- **用户态**：不要用 `i2cset`/`devmem`/debugfs/裸寄存器脚本对未审硬件“试一下”；不要
  通过脚本绕过驱动中的写保护。

## 4. 绝不能写入的分区 / 不可逆操作

- `xbl*`、`abl*`、`tz`、`hyp`、`keymaster*`、`devcfg`、`aop`、`qupfw`、`uefisecapp`、
  `featenabler`、`imagefv`、`multiimgoem`、`modem*`、`dsp*`、`persist`、`devinfo`、
  `frp`、`fsg`、`fsc`、`modemst1/2`、`ddr`、`cdt`、`spss`、`secdata`、`misc`、
  `metadata`、原厂 `super` 逻辑分区等。
- **禁止 `fastboot flashing lock` / 重新上锁**；不得刷第三方 bootloader/ABL/XBL/TZ。
- 不能为了读取校准而把 `persist`/`modemst` 等含设备唯一数据的分区公开上传或提交。
- 未经当次用户授权不 flash、不 `fastboot boot`、不切 A/B 槽、不格式化/覆盖 userdata。
  得到授权后也只写本次清单中的目标分区，并在写入前核对分区名、槽位、大小和镜像
  SHA-256，写入后回读校验，保留可恢复路径。

## 5. OnePlus 9R 初始 bring-up 的保守默认

以下是本工程在逐项本机审计完成前的默认立场，不是对硬件能力的结论：

- 充电/电量计/PMIC **写路径关闭**；不提高 FCC/ICL/FV/JEITA，不开 PPS/PD 高电压，不用
  sysfs 调充电电流。若主板保留 bootloader 的充电状态，Linux 只做必要的只读观测。
- 不启用/不写入任何未经本机原厂证据核对的 boost、OTG VBUS、背光、功放、马大、相机、
- 相机/闪光灯/VCM、扬声器功放、振动马达默认不启用；传感器/调制度等放到后续阶段。
- 显示是 bring-up 的关键但也是高风险项：先仅用 bootloader 留下的 framebuffer/simplefb
  或完全不初始化面板，等本机 DTBO/原厂驱动证据审计后再启用 DSI/面板。
  不照搬 K40S/Y700 的 panel 驱动参数；OnePlus 9R 的面板/触控为独立型号。
- USB 默认只用原厂已验证的最保守连接方式；不启用 PD 高电压、不做未审计的 OTG 反向供电。
- UFS 用最小只读启动根文件系统所需配置；不重配 PHY 电压/时钟，不写校准。
- 只保留启动 Linux 与串口/日志所必需的驱动；每增加一个硬件子系统都要有参数审计记录。

这些限制不阻碍先完成 DTS、官方源码比对、QEMU/静态构建与文档。

## 6. 实验流程和硬门槛

1. **先取证再写代码**：记录本机固件版本、slot、DTBO/DTB 来源及 SHA、参数原始值；
   与官方源码/配置交叉核对。证据不足的节点保持 disabled 或不做修改。
2. **默认离线**：先在源码/DTS/配置层面实现，编译和静态检查；在 QEMU 或纯软件环境验证
   可验证部分。没有当次授权不碰真机启动分区。
3. **最小步进**：第一次真机试验仅改最小范围，保留原厂保留态；不一次塞入多个未验证驱动。
4. **异常即停**：出现发烫、异味、异响、屏幕异常、异常耗电/电压/电流、反复重启等，立即
   断电，停止所有后续硬件写入；先审计日志/参数，未经用户同意不重试。
5. **高风险写入需用户明确批准**：任何新增或改变的电压/电流/升压/充电/背光参数必须先
   单独列出证据、拟写值、风险和回滚，取得用户明确同意后才能在实机镜像启用。
6. **记录与回滚**：每次真机改动写进 [status.md](status.md)，保存原始参数、镜像哈希、
   回滚路径和结果；失败不得隐瞒。

## 7. 禁止的危险捷径

- 为让屏幕亮、触控、WiFi、充电或声音“动起来”而从其它机型直接复制 DTS/表/寄存器写入。
- 为排查问题改 PMIC 电压、提高电流上限、拉满背光、绕过热保护/看门狗/充电保护。
- 在运行中的 Linux 里用裸 `devmem`/`i2cset`/debugfs 写未审寄存器。
- 把“驱动 probe 成功”“屏上出现画面”等当作硬件参数已经安全的充分证据。
- 将没有任何来源说明的“magic number”带入主线补丁。
