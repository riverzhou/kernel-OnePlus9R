# `rootfs/` — Ubuntu 26.04.1 ARM64 + Phosh 0.59.0 根文件系统配置

> **v135 音频固件（2026-12-25）**：`overlay/usr/lib/firmware/tfa98xx.cnt`
> 是本机 605 ODM 的 NXP TFA9874 容器（SHA-256
> `890afb2b2f269504de9c3b4903f14b25ea24163fd179204546c4bc18f80edc31`）。
> 内置 `tfa9865` 驱动在 rootfs 挂载前 probe，因此 `scripts/wsl/build-initramfs.sh`
> 默认把 `overlay/usr/lib/firmware` 放入 initramfs；否则两片功放 `-ENOENT`、
> 声卡没有 Speaker。不要只把该文件留在 rootfs。详见
> [docs/audio-speaker-v135.md](../docs/audio-speaker-v135.md)。

> **历史说明（2026-12-24 最终状态）**：本页下面的源构建流程是最初自编译
> Phosh 0.59 的历史记录。实机 LE2100 已按要求删除 `/usr/local` 自编译栈，改用
> Ubuntu archive **apt 官方 Phosh 0.54.0 / Phoc 0.54.0**、`ubuntu-desktop-minimal`、
> 官方 Wi‑Fi/BT 固件与默认 `graphical.target`。旧的
> `rootfs/overlay/etc/systemd/system/phosh.service` 已删除（现在使用 apt unit）；
> Pixman drop-in 与 `start-gui`/`stop-gui` 已加入 overlay。实机 rootfs 的完整变更
> 见 [final-device-state.md](final-device-state.md)；下面“Phosh 起不来是预期”“SSH
> 默认停止/仅公钥”等描述不再代表最终设备状态。本文件其余旧脚本仅作历史参考。

本目录只放**文本配置**。大体积的 rootfs tar / ext4 镜像在 WSL
`/home/river/op9r/rootfs/out/`（不提交）。

| 路径 | 作用 |
| --- | --- |
| `overlay/` | 覆盖到官方 Ubuntu 26.04.1 cloud rootfs 的配置（原样拷贝到 `/`） |
| `phosh-0.59.0.sha256` | 记录本次实际使用的上游 Phosh 套件源码 SHA-256（由构建脚本核对） |

`overlay/` 的主要内容：

- `etc/fstab`：`LABEL=op9r-rootfs / ext4 defaults,noatime,errors=remount-ro 0 1`；
  镜像标签由构建脚本用 `mkfs.ext4 -L op9r-rootfs` 设置，不写死 `/dev/sdX`。
- `usr/lib/op9r/op9r-firstboot.sh` + `etc/systemd/system/op9r-firstboot.service`：
  首次启动生成**每台设备各自随机**的 root / phosh 密码，打印到串口/控制台，
  写 root-only 文件，然后删除 `etc/op9r/firstboot-pending`。镜像内不烘入密码或私钥。
- `etc/systemd/network/10-op9r-usb0.network`：只对 `usb0` 做 DHCPv4 + IPv6 link-local，
  不写任何固定 IP（K40S/Y700 的静态地址属于它们的调试主机，不能照抄）。
  `etc/NetworkManager/conf.d/20-op9r-unmanaged-usb0.conf` 把 `usb0` 留给 networkd，
  其余接口（Wi-Fi/WWAN）由 NetworkManager 给 Phosh 管理。
- `etc/ssh/sshd_config.d/10-op9r-key-only.conf` + `ssh.service.d/10-op9r-hostkeys.conf`：
  SSH 默认停止、仅公钥；首次启动 ssh 时才生成 host key（不放共享私钥）。
- `etc/hostname` / `etc/hosts`：`lemonades`。
- `etc/motd.d/10-op9r`、`etc/op9r/README`：首启与调试说明。

**不是 overlay 的内容**（由脚本在目标 rootfs 内执行）：启用 `phosh.service`、
`graphical.target`、`serial-getty@ttyMSM0.service`，创建 uid 1000 的 `phosh` 用户，
屏蔽 cloud-init 与无关服务，清理 cloud-init/VM 状态。见
[`scripts/phosh/guest-finalize-rootfs.sh`](../scripts/phosh/guest-finalize-rootfs.sh)。

> 重要：rootfs ≠ 已真机安装。本目录不写任何电压/电流/时钟/GPIO/背光等硬件参数，
> 也不修改内核。9R 目前没有经过实机验证的显示/USB 驱动；没有 DRM/KMS 与输入设备时
> Phosh 起不来是预期行为。
