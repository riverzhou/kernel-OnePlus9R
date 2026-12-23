# OnePlus 9R（lemonades）Ubuntu 26.04.1 LTS ARM64 + 最新版 Phosh 根文件系统调研与方案

**日期：2026-12-23（Asia/Shanghai）**  
**范围：** 仅主机侧（WSL1 + QEMU aarch64 虚拟机）联网核实、源码构建、rootfs 制作与静态检查。
**未连接手机、未运行 adb/fastboot/serial 设备命令、未写入任何分区或硬件寄存器。**
本文件里的“已构建/已验证”均指主机/虚拟机内的结果；**根文件系统 ≠ 已真机安装，也不代表 9R 的显示、USB 或启动链已经可用。**

> 硬件安全前提见 [safety.md](safety.md) 与 `AGENTS.md`。本文不写任何电压、电流、时钟、GPIO、
> 上电时序、背光、PDO、校准值或驱动参数；也不修改内核/DTS。9R 目前没有实机验证过的
> 主线启动成果。

## 0. 结论（TL;DR）

1. **基础系统**：Ubuntu 26.04.1 LTS（Resolute Raccoon）ARM64 官方
   `ubuntu-26.04-server-cloudimg-arm64-root.tar.xz`，采用 2026-12-12 的云端 release 构建
   （2026-12-23 拉取并核对官方 SHA-256）。文件内 `os-release` 明确是
   `VERSION="26.04.1 LTS (Resolute Raccoon)"`。旧的 K40S 2026-09-18 快照同样可用，但
   不是当前 release；本次没有直接沿用旧快照。
2. **Phosh 最新稳定版 = 0.59.0**（上游 2026-11-15 发布，2026-12-23 查询时仍为最新）。
   需要同时配套 `phoc 0.59.0`、`wlroots 0.20.2`、`gmobile 0.7.5`、
   `phosh-osk-stevia 0.59.0`（以及可选的 `xdg-desktop-portal-phosh 0.59.0`、
   `phosh-mobile-settings 0.59.0`）。
3. **Ubuntu 26.04 官方源已有 Phosh，但只有 0.54.0-1**（`universe/arm64`；`phoc` 同为
   0.54.0-1，`wlroots` 为 0.19.2-1，`gmobile` 为 0.6.0-1）。因此：
   - 直接 `apt install phosh` 得到的是 **0.54.0，不是最新版**；
   - **不添加 Debian sid/forky 源**：Debian 的 0.59.0 包依赖 glibc 2.44、
     `libgnome-desktop-3-21`（51.x）等，而 Ubuntu 26.04.1 是 glibc 2.43、
     `libgnome-desktop-3-20t64` 44.5，二进制不能直接混装；
   - **采用：Ubuntu 26.04.1 ARM64 官方 cloud rootfs + 从 Phosh 官方 release 源码构建
     0.59.0 整套栈**，安装到 `/usr/local`（Ubuntu 官方包依赖仍在 `/usr`），不改动
     Ubuntu 的 dpkg 数据库/归档。
4. **已实际完成**：在 WSL1 主机上用 QEMU `aarch64` TCG 启动 Ubuntu 26.04.1 cloud 镜像的
   一次性构建虚拟机，在虚拟机内原生编译并安装 0.59.0 栈，应用 `rootfs/overlay`，清理
   cloud-init/VM 状态。guest 的 tar 导出因 GNU tar 对 `./sys` 报 changed 返回 1 而中止；
   最终从已 finalize 的根分区离线取得 **8 GiB ext4 镜像**并做静态校验（§7.4、§8）。
   **未产出 tar。**
5. **与真机的边界**：截至 2026-12-23，9R 已实机启动到 initramfs（v17：UFS、
   simple-framebuffer 控制台、内建 USB2 HS PHY + `g_serial` ACM 控制台），但
   **尚未**验证 DRM/KMS 面板显示、GPU、触控、Wi‑Fi 等，也**尚未把本 rootfs 安装到
   9R 或从它启动**。没有可用的 DRM/KMS 与输入设备时 Phosh 起不来是**预期**；
   rootfs 只解决用户态。本文与脚本**不**把 K40S/Y700 的内核、分区或电气参数带进来。

---

## 1. 范围、安全边界与“rootfs ≠ 已安装”

- 允许并已做的：读取本地参考工程文档；联网查一手来源；在 WSL 与 QEMU 虚拟机内下载、
  编译、打包、检查；写本仓库的 `docs/`、`scripts/`、`rootfs/`；在 WSL
  `/home/river/op9r/rootfs/` 存放构建产物。
- 明确未做的：ADB/fastboot/串口对手机的任何命令；刷写/格式化/启动手机；修改 K40S、Y700、
  `linux-7.3` 等参考目录；把任何代理地址、主机密码、SSH 私钥、序列号、真实 IP 写入仓库。
- **没有写任何硬件参数。** rootfs 里的网络、SSH、首启凭据都是用户态通用配置；显示、
  USB PHY、充电、PMIC、背光、时钟等仍完全留给逐项审计过的 9R 内核工作。
- 当前 9R 的工程状态：最小主线内核已实机启动到 initramfs（v17，见 `docs/status.md`）；
  **本 rootfs 没有被安装到任何 9R，也没有做过 9R 上的 rootfs/Phosh 启动验证。**

---

## 2. Ubuntu 26.04.1 LTS ARM64 官方来源核实（2026-12-23 查询）

### 2.1 采用：官方 cloud rootfs（完整 systemd 根）

| 项 | 值 |
| --- | --- |
| 发布目录 | <https://cloud-images.ubuntu.com/releases/resolute/release/>（页面标题：Ubuntu 26.04 LTS (Resolute Raccoon) release **[20261212]**） |
| 固定 release 目录 | <https://cloud-images.ubuntu.com/releases/resolute/release-20261212/>（本次 HEAD 验证 200） |
| 官方 SHA-256 清单 | <https://cloud-images.ubuntu.com/releases/resolute/release/SHA256SUMS>（8788 B） |
| rootfs 压缩包 | `ubuntu-26.04-server-cloudimg-arm64-root.tar.xz` |
| rootfs 大小 / 修改时间 | 241,502,076 B / `Last-Modified: Mon, 14 Dec 2026 16:41:53 GMT` |
| rootfs SHA-256 | `ba571e764a704e8b51ae92fddb5e1d9646884f07a563abda78b90ec5f3e3d335` |
| 对应 manifest | `ubuntu-26.04-server-cloudimg-arm64-root.manifest`，SHA-256 `fd726c45031b6c8f6c9a60b811398762dbe5b46561b929f882df9153ea524820` |
| 校验结果 | 下载后本地 SHA-256 与同日拉取的官方 `SHA256SUMS` 对应行一致（2026-12-23） |

根 tar 里的 `/usr/lib/os-release`（本次实际解包读取）：

```
PRETTY_NAME="Ubuntu 26.04.1 LTS"
NAME="Ubuntu"
VERSION_ID="26.04"
VERSION="26.04.1 LTS (Resolute Raccoon)"
VERSION_CODENAME=resolute
ID=ubuntu
UBUNTU_CODENAME=resolute
```

文件名仍叫 `ubuntu-26.04-…`（cloud image 的命名习惯），但内容确为 **26.04.1 LTS**。
本工程参考的 K40S 旧记录用的是 `release-20260918` 快照（哈希不同）；那也是一份
26.04.1 根，但**不是当前 release**，因此本次重新下载了 20261212 构建并核对。

### 2.2 仅用于构建 VM：官方 cloud 磁盘镜像

| 项 | 值 |
| --- | --- |
| URL | <https://cloud-images.ubuntu.com/releases/resolute/release-20261212/ubuntu-26.04-server-cloudimg-arm64.img> |
| 大小 / SHA-256 | 929,249,792 B / `7fd0f52ad740e2ab1b174b3019eded655ed9334a5815098eb0e8c0056b9ee950` |
| 用途 | 仅作 QEMU 一次性构建虚拟机的启动盘（qcow2 底层镜像，虚拟大小 3.5 GiB，overlay 扩到 32 GiB） |

### 2.3 存在但本次不采用的 Ubuntu Base

`<https://cdimage.ubuntu.com/ubuntu-base/releases/26.04.1/release/>` 提供
`ubuntu-base-26.04.1-base-arm64.tar.gz`（33 MB，2026-08-26）。K40S 的经验已证实它是容器
用的极简根：**没有 `/usr/lib/systemd/systemd`、`systemctl` 等**，不能直接作为可启动
systemd 根。本次直接用官方 cloud rootfs，避免补装 systemd/网络/SSH 的脆弱路线。

---

## 3. “最新版 Phosh”核实与安装方式结论（2026-12-23）

### 3.1 上游最新稳定版

- 官方发布说明：<https://phosh.mobi/releases/rel-0.59.0/> —— **Phosh 0.59.0，2026-11-15**。
  该页面列出的同步组件：phosh 0.59.0、phoc 0.59.0、phosh-osk-stevia 0.59.0、
  phosh-mobile-settings 0.59.0、phosh-tour 0.59.0、xdg-desktop-portal-phosh 0.59.0、
  phosh-session-services 0.3.0、gmobile 0.7.5。
- GitLab Releases API（`https://gitlab.gnome.org/api/v4/projects/World%2FPhosh%2Fphosh/releases?per_page=10`，
  2026-12-23）：最新 tag `v0.59.0`，`released_at 2026-11-15T11:14:00.610Z`；此前依次为
  v0.58.0（2026-10-04）、v0.57.0（2026-08-19）、v0.56.0（2026-07-05）、v0.55.0（2026-05-17）、
  v0.54.0（2026-04-05）。查询时没有比 0.59.0 更新的稳定 release。
- 官方源码 tarball 目录：<https://sources.phosh.mobi/releases/>（phosh、phoc、gmobile、
  phosh-osk-stevia、xdg-desktop-portal-phosh、phosh-mobile-settings、phosh-session-services 等）。
  官方 tarball 自带各发布 SHA-256（本次逐个 `sha256sum -c` 通过）。

0.59.0 发布说明中与移植相关的要点（原文摘要）：解锁 PIN 长度来自 systemd-homed；
新增截图、SSH 两个快捷开关及相机使用指示；缩略图叠加合成搬到 phoc；**GSettings
schema 迁移到 `mobi.phosh`**；默认启用位置快捷开关；大量内部清理/修复。

### 3.2 Ubuntu 26.04 官方源的实际版本（arm64 索引，2026-12-23）

对 `resolute`/`resolute-updates`/`resolute-security` 的 `main`、`universe`
`binary-arm64 Packages` 索引检查结果：

| 包 | Ubuntu 26.04 官方源 | 是否最新 |
| --- | --- | --- |
| `phosh` | **0.54.0-1** | 否（落后 0.55–0.59 五个系列） |
| `phoc` | 0.54.0-1 | 否 |
| `libphosh-0.45-0` | 0.54.0-1 | 否 |
| `libwlroots-0.19` | 0.19.2-1 | 否（Phoc 0.59 需 wlroots-0.20 ≥ 0.20.2） |
| `libgmobile0` | 0.6.0-1 | 否（0.59 栈官方为 0.7.5） |
| `phosh-osk-stevia` | 0.53.0-1 | 否 |
| `xdg-desktop-portal-phosh` | 0.53.0-1 | 否 |
| `phosh-mobile-settings` | 0.53.0-2 | 否 |
| `feedbackd` / `libfeedback-0.0-0` | 0.8.9-1 | 非 0.59 必需但可配套 |
| `phosh-core` / `phosh-full` 元包 | 52 | 指向 Ubuntu 的 0.5x 包 |

结论：**Ubuntu 26.04 官方源确有 `phosh`（universe，arm64），可直接安装 0.54.0；但
“Ubuntu 26.04.1 + 最新版 Phosh”不能靠官方归档的包满足，必须从源码构建 0.59.0 栈。**
`resolute-updates` / `resolute-security` 里也没有更新的 phosh。

### 3.3 为什么不添加 Debian sid/forky 源

`sources.debian.org`（2026-12-23）：Debian sid/forky 已有
`phosh 0.59.0-1`、`phoc 0.59.0-1`、`gmobile 0.7.5-1`、`wlroots 0.20.2-1`、
`feedbackd 0.8.11-1`、`phosh-osk-stevia 0.59.0-1`、`xdg-desktop-portal-phosh 0.59.0-1`。
但 Debian 二进制依赖当前 Debian 用户态：

| 库 | Debian sid（本次查询） | Ubuntu 26.04.1 |
| --- | --- | --- |
| libc6 | 2.44-6 | 2.43-2ubuntu2.8 |
| libglib2.0-0t64 | 2.90.2-1 | 2.88.0-1ubuntu0.1 |
| libgtk-4-1 | 4.24.1+ds-1 | 4.22.4+ds-0ubuntu0.2 |
| libadwaita-1-0 | 1.10.0-2 | 1.9.1-0ubuntu0.2 |
| libgnome-desktop-3-21 | 51.0-1 | 不存在（Ubuntu 是 libgnome-desktop-3-20t64 44.5） |
| libinput10 | 1.33.1-1 | 1.31.1-1ubuntu1.2 |

`phosh`/`phoc` 的 Debian 包声明依赖 `libgnome-desktop-3-21 (>= 51~alpha)` 与 glibc ≥ 2.39
（更基础的新符号），不能假设在 Ubuntu 26.04.1 的 2.43/44.5 上可运行；强行加 Debian 源
会拖入新版 glibc/gnome-desktop，属不受支持的混装。**不采用。**

### 3.4 结论：安装方式

**在 Ubuntu 26.04.1 ARM64 上从 Phosh 官方 release tarball 原生编译 0.59.0 栈，安装到
`/usr/local`**；运行期依赖全部使用 Ubuntu 26.04.1 官方 arm64 包（GTK3/4、libhandy、
libgnome-desktop 44.5、gnome-session、gnome-settings-daemon、NetworkManager 等）。
没有添加任何第三方 apt 源，没有使用 PPA，没有引入 Debian 二进制。
Phosh 官方 FAQ 只指向各手机发行版（Mobian/Nura/postmarketOS 等），**没有给 Ubuntu
的官方 apt 仓库**；因此源码构建是获得 0.59.0 的直接路径。

---

## 4. 推荐版本矩阵（本次实际产物）

“本次 rootfs”一列是最终产物里的实际状态。✓ = 已构建并存在于产物中；
待定项以 §7 的最终实际结果为准。

| 层 / 组件 | 推荐版本（2026-12-23） | 来源 | 本次 rootfs 中的处置 |
| --- | --- | --- | --- |
| Ubuntu 基础 | **26.04.1 LTS (Resolute Raccoon) arm64** | cloud-images 20261212 rootfs | 完整 official cloud rootfs，systemd 根 |
| Linux 内核 | 9R 独立主线内核（不在 rootfs 内） | 本工程 9R 内核/DTS 工作 | **不含/不改 9R 内核**；rootfs 带的是构建 VM 的 7.0.0-48-generic 模块，9R 不使用 |
| systemd | Ubuntu 26.04 的 259.x | Ubuntu main | dpkg 包（见 §7 manifest） |
| **phosh** | **0.59.0**（2026-11-15） | sources.phosh.mobi/phosh | 源码构建 → `/usr/local/bin/phosh`、`/usr/local/lib/aarch64-linux-gnu/libphosh*`、`/usr/local/share/wayland-sessions/phosh.desktop` 等 |
| **phoc** | **0.59.0** | sources.phosh.mobi/phoc | 源码构建 → `/usr/local/bin/phoc`；`-Dembed-wlroots=enabled`：用 tarball 内 bundled wlroots 0.20.2 + phoc 的 5 个 wrap patch（其 text-input v3 v2 API 不在 stock wlroots 0.20.2 中） |
| **wlroots** | **0.20.2** | gitlab.freedesktop.org wlroots release | 也单独构建安装到 `/usr/local`；Phoc 实际静态嵌入的是其 patched bundled 副本（见 §7.3） |
| **wayland-protocols** | **1.50** | gitlab.freedesktop.org wayland-protocols release | 源码构建 → `/usr/local`；Ubuntu 26.04 的 1.47 缺少 phoc embedded wlroots 需要的 text-input v3 v2 XML 请求 |
| **gmobile** | **0.7.5** | sources.phosh.mobi/gmobile | 源码构建 → `/usr/local`（Ubuntu 归档为 0.6.0） |
| **phosh-osk-stevia** | **0.59.0** | sources.phosh.mobi/phosh-osk-stevia | 源码构建 → `/usr/local`，`default_osk=true` |
| **xdg-desktop-portal-phosh** | **0.59.0** | sources.phosh.mobi/xdg-desktop-portal-phosh | **未构建**：`-Drust-portal=false` 仍需要 Rust（pfs 子项目），VM 无 rustc；Ubuntu 源的 0.53 未装（0.59 声明与 <0.55 不兼容） |
| **phosh-mobile-settings** | **0.59.0** | sources.phosh.mobi/phosh-mobile-settings | 已源码构建 → `/usr/local/bin/phosh-mobile-settings`（`-Dgcc-panels=false`；需 libsensors-dev、desktop-file-utils） |
| feedbackd / libfeedback | Ubuntu 0.8.9-1（上游最新 0.8.11） | Ubuntu universe | dpkg 包；Phosh 0.59 要求 ≥ 0.7，0.8.9 满足 |
| gnome-session / gnome-session-bin | Ubuntu 26.04（50.1 系列） | Ubuntu main | dpkg 包；Phosh session 由 gnome-session 拉起 |
| gnome-settings-daemon | Ubuntu 26.04（50.0 系列） | Ubuntu main | dpkg 包 |
| gsettings-desktop-schemas | Ubuntu 26.04（50 系列） | Ubuntu main | dpkg 包（Phosh 要求 ≥ 47） |
| GTK3 / GTK4 / libadwaita | 3.24.52 / 4.22.4 / 1.9.1（Ubuntu 26.04） | Ubuntu main | dpkg 包（构建期已验证满足 0.59 的 meson 最低要求） |
| libhandy / libgnome-desktop | 1.8.3 / 44.5（Ubuntu 26.04） | Ubuntu main | dpkg 包；构建期满足 Phosh/Phoc 的 meson 下限（`>=3.26`） |
| gnome-desktop 4 | 44.5（Ubuntu） | Ubuntu main | dpkg 包（portal 需要 ≥43） |
| Mesa / Vulkan | 26.2.4-1ubuntu1~26.04.1 / 1.4.341 | Ubuntu | dpkg 包（9R 需后续 GPU 固件与驱动才可用） |
| PipeWire / WirePlumber | Ubuntu 26.04 | Ubuntu | dpkg 包（音频后续） |
| NetworkManager | Ubuntu 26.04（1.54 系列） | Ubuntu | dpkg 包；启用给 Phosh 管理 Wi-Fi/WWAN |
| ModemManager | Ubuntu 26.04（1.25 系列） | Ubuntu | 安装但**默认禁用**（9R 尚无 modem 驱动；可按需启用） |
| XWayland | 24.1.10（Ubuntu） | Ubuntu | dpkg 包；wlroots/phoc 以 xwayland 支持构建 |
| 桌面会话入口 | `phosh.service`（上游 unit）+ `phosh-session` → `gnome-session --session=phosh` | Phosh 0.59.0 源码 | 系统 unit，`User=1000`，tty7；`graphical.target` 默认 |

版本取舍理由：

- **0.59.0 是查询时最新稳定版**；不需要等 Ubuntu 26.10/backports，也不引入 PPA。
- Phoc 0.59 的 `meson.build` 要求 `wlroots-0.20 >= 0.20.2`，而 Ubuntu 26.04 只有
  `libwlroots-0.19 0.19.2`。**关键细节**：Phoc 0.59 调用了 stock wlroots 0.20.2 还没有的
  text-input v3 v2 API（`wlr_text_input_manager_v3_create(display, version)`；直接对系统
  wlroots 0.20.2 编译会报 “too many arguments”），它的 release tarball 自带完整
  `subprojects/wlroots-0.20.x` 和 5 个 `wrap` patch（4 个 text-input-v2 + 1 个 layer-shell
  revert）。因此必须 `-Dembed-wlroots=enabled`，并把这 5 个 patch 应用到 bundled
  wlroots 后再编译（meson 只在下载 subproject 时自动应用 diff_files，tarball 里已有的
  目录不会自动打）。这 5 个 patch 还要求较新的 text-input-v3 XML，所以
  wayland-protocols 要从 Ubuntu 的 1.47 升级到 1.50（源码装入 `/usr/local`）。
- `gmobile` 0.7.5 是同一 0.59.0 发布批次中的版本；Ubuntu 的 0.6.0 只满足 phoc 的最低
  要求，为与官方发布组合一致，源码构建 0.7.5。
- **不是“换几个 .so”**：Phosh 0.59 迁移了 GSettings schema 名，`/usr/local` 的
  schema、systemd user unit、D-Bus service、portal 文件需整体来自 0.59.0 栈（见 §5）。

---

## 5. 依赖关系与可行性分析（GNOME / Phoc / Wayland）

### 5.1 上游构建要求 vs Ubuntu 26.04.1 现有依赖

从各 tarball 的 `meson.build` / Debian `Build-Depends` 读出并在虚拟机内实际装包验证：

- **Phosh 0.59.0**：`meson >= 1.7.0`；GLib ≥ 2.80（Ubuntu 2.88 ✓）；
  gsettings-desktop-schemas ≥ 47（50 ✓）；GTK3 ≥ 3.22 ✓；libhandy ≥ 1.1.90（1.8.3 ✓）；
  libfeedback ≥ 0.7（0.8.9 ✓）；gmobile ≥ 0.1（用 0.7.5）；libnm ≥ 1.14、mm-glib ≥ 1.24、
  upower ≥ 1.90、libsecret、PipeWire、libsoup-3 ≥ 3.6、AppStream ≥ 1.0、GCR-3、
  gnome-bluetooth-3 ≥ 46、ecal/edataserver ≥ 3.33 等。Ubuntu 26.04.1 的 arm64
  `-dev` 包全部存在（实际安装验证）。
- **Phoc 0.59.0**：`wlroots-0.20 >= 0.20.2`（**Ubuntu 没有** → 源码构建）；
  gmobile ≥ 0.6.0（用 0.7.5 ✓）；libinput ≥ 1.27.0（Ubuntu 1.31.1 ✓）；
  wayland-client/server ≥ 1.23.1（1.24.0 ✓）；xkbcommon；libdrm；libpixman；
  `gnome-desktop-3.0 >= 3.26`（44.5 ✓）；XWayland（24.1.10 ✓）；meson ≥ 0.63。
- **wlroots 0.20.2**：meson ≥ 1.4（Ubuntu meson 1.10.1 ✓）；
  `wayland-protocols >= 1.47`（Ubuntu 1.47-1 满足 stock wlroots；但 phoc 的 patched
  bundled wlroots 需要 1.50，见上）；libdrm ≥ 2.4.129（2.4.134 ✓）；
  xkbcommon ≥ 1.8（1.13.1 ✓）；pixman ≥ 0.46；libinput（1.31.1 ✓）；
  libdisplay-info ≥ 0.2（0.3.0 ✓）；libliftoff ≥ 0.4（0.5.0 ✓）；libseat、libudev、
  libgbm/EGL/GLES2、libpng、libvulkan-dev、xcb-* 开发包、`glslang-tools`、`hwdata`、
  `xwayland` 全部有 Ubuntu 26.04.1 arm64 包。
- **gmobile 0.7.5**：GLib ≥ 2.78、json-glib；meson ≥ 0.58（Ubuntu 全有）。
- **phosh-osk-stevia 0.59.0**：GTK3、libhandy、gnome-desktop-3、GStreamer 1.x（含 base
  与 pulse 插件）、libhunspell、libpresage、libuim、libgovarnam、libsoup-3 ≥ 3.6.6、
  gmobile 等；本次构建关闭了 `uim`/`govarnam` 可选输入（避免无关输入法依赖），
  `default_osk=true`（注册为 Phosh 默认 OSK）。Ubuntu 26.04.1 有对应 `-dev` 包。
- **xdg-desktop-portal-phosh 0.59.0**：GTK4 ≥ 4.19.3（Ubuntu 4.22.4 ✓）、
  libadwaita ≥ 1.6、gnome-desktop-4 ≥ 43（44.5 ✓）、xdg-desktop-portal ≥ 1.19.1
  （Ubuntu 1.21.1 ✓）。上游默认带 Rust portal（`rust-portal=true`，Cargo）；本次
  `-Drust-portal=false` 只关掉那一部分，**其 `subprojects/pfs` 仍然要求 rustc**，VM 没有
  rustc，因此 **0.59.0 portal 没有构建出来**（见 §7.3）。
- **phosh-mobile-settings 0.59.0**：accountsservice ≥ 23.13（23.13.9 ✓）、
  libnm ≥ 1.52（Ubuntu 1.54.3 ✓）、libportal ≥ 0.9.1（0.9.1 ✓）、polkit-gobject-1 ≥ 126
  （127 ✓）、libcellbroadcast-0.0 ≥ 0.0.2（Ubuntu 有 0.0.3-1 ✓）。本次关闭
  `gcc-panels`（不构建 GNOME Control Center 面板）以缩小范围。

构建脚本安装这些 Ubuntu **arm64 构建依赖**后，`meson setup` 逐组件成功（完整日志在 WSL
`/home/river/op9r/rootfs/share/logs/guest-build.log`；结果见 §7）。

### 5.2 运行时组成（谁把 Phosh 拉起来）

```
systemd (graphical.target, 默认)
└─ phosh.service            [Phosh 上游 0.59.0 自带 system unit，/usr/local/lib/systemd/system]
   User=1000 (phosh)，PAMName=login，TTYPath=/dev/tty7
   ExecStart=capsh --noamb -- -c "exec /usr/local/bin/phosh-session"
   └─ phosh-session → phoc（Wayland compositor，wlroots 0.20.2）
                      └─ gnome-session --session=phosh
                         ├─ phosh（shell，libphosh 0.59.0）
                         ├─ gnome-settings-daemon 的若干 target（A11y/Color/Keyboard/Power/…）
                         └─ phosh-osk-stevia（默认 OSK）
```

- **Phosh 不是独立的 GNOME Shell 会话**：它是建立在 `phoc`（wlroots 合成器）之上的移动
  shell；`gnome-session` 只负责按 `phosh.session` 拉起 phoc/phosh 与 gsd 服务。
  Ubuntu 源的 `gnome-shell 50.x` 仅作 `gnome-shell-common` 的 schema 依赖来源，不参与会话。
- **Wayland/DRM**：phoc 用 libinput + libseat（logind seat）打开 DRM 设备；需要内核
  `DRM/KMS`、`evdev` 输入、`/dev/dri/card*`、`/dev/input/event*` 与 logind。GPU 渲染走
  Mesa GLES2（或 Vulkan renderer）；9R 的 a6xx GPU 还需对应固件与内核支持。
- **GSettings/dconf**：0.59.0 将 schema 迁到 `mobi.phosh`；`/usr/local/share/glib-2.0/schemas`
  下由源码安装生成 `gschemas.compiled`，`XDG_DATA_DIRS` 默认含 `/usr/local/share`，所以
  不覆盖 Ubuntu 0.54 的 schema。
- **用户态服务**：`gnome-keyring`、`dconf`、`evolution-data-server`/`ecal`（日历）、
  `feedbackd`（触觉/提示）、`iio-sensor-proxy`、`upower`、`NetworkManager`（Wi-Fi/WWAN
  快捷开关；usb0 由 systemd-networkd 管理）、`ModemManager`（9R 当前禁用）、PipeWire/
  WirePlumber（声音）、`xdg-desktop-portal`（+ gtk；+ 本栈的 phosh portal）、`xwayland`
  （X11 应用）、`xwayland-satellite` 不在本次范围。
- **登录/首启**：不使用 GDM/LightDM（避开 K40S/Y700 遇到的 GDM 自动登录 PAM 限制）；用
  Phosh 上游的 `phosh.service`（上游 README 明确说它假定 UID 1000 的用户存在）。
  本次已在 QEMU 虚拟机内验证：对密码被锁定（`!`）的 UID 1000 用户，`PAMName=login`
  的 oneshot 测试服务可以正常以该用户身份执行（journal `pam_unix(login:session): session
  opened for user ...`）。**这不等于在 9R 上验证过 Phosh 会话。**

### 5.3 与 Ubuntu 源 `phosh 0.54` 的混用风险

- 不安装 Ubuntu 的 `phosh`/`phoc`/`phosh-osk-stevia`/`xdg-desktop-portal-phosh` 包，避免
  dpkg 在 `/usr` 放 0.54 的二进制和 schema 与 `/usr/local` 的 0.59 混用。
- Ubuntu 的 `phosh-core` 元包会拉入 `phosh`/`phoc`/`phosh-mobile-settings` 等 0.5x 包，
  因此**没有安装元包**；改为安装其中与 Phosh 无关的运行时依赖（见 §7 的运行期包列表）。
- `feedbackd 0.8.9` 等 Ubuntu 包只作为库/daemon；`/usr/local` 的 0.59 组件按 pkg-config
  找到它们。将来 `apt upgrade` 只会更新 `/usr` 里的 Ubuntu 包，不会删除 `/usr/local`
  的 0.59 文件；但升级后仍需复测。
- `/usr/local` 中还有 `libwlroots-0.20`、`libgmobile.so.0` 的 0.7.5 等，行为与 Ubuntu
  26.04 的 0.19/0.6 不同；不要在同一 rootfs 中安装依赖它们的 Ubuntu `phoc`/`wlroots`
  开发包（本次未装）。

---

## 6. 与 OnePlus 9R 尚未就绪的内核/硬件的关系（阻塞项）

**rootfs 不提供驱动，也不该提供。** 9R 的以下前置条件由内核/DTS/boot 工作决定，本任务
不写其参数：

| 依赖 | 为什么 Phosh 需要 | 9R 当前状态（据本工程 docs） |
| --- | --- | --- |
| 可启动的 9R 主线内核 + 正确内存/UFS/启动链 | 加载 systemd 根 | 已实机启动到 initramfs（v17：UFS、simple-framebuffer 控制台、USB ACM）；尚未从本 rootfs 进 userland |
| DRM/KMS + MSM DSI + lemonades 面板驱动 | phoc 需要 `/dev/dri/card*` 与输出 | **未完成**；面板/时序必须按本机原厂证据审计，不能抄 K40S/Y700 |
| GPU（a6xx）+ 固件 + Mesa | 渲染/合成（GLES2/Vulkan） | 未在 9R 验证；固件版本需匹配 |
| 触控/按键输入（libinput/evdev） | 交互 | 未在 9R 验证 |
| `/dev/ttyMSM0` 等串口控制台 | 首启随机密码、early debug、看门狗前救援 | 依赖 9R 内核 cmdline/DTS 的 qcom GENI UART；rootfs 只启用 getty、不发明 tty 名 |
| USB gadget（RNDIS/CDC-ECM 等）+ 对应 PHY/UDC 驱动 | usb0 网络/按需 SSH | **未完成**；不写 PHY/UDC 参数 |
| 9R 内核模块树 | 外设、Wi-Fi、声音等 | 构建 VM 的 7.0.0 内核模块与 9R 无关，真机须换成匹配 9R 内核的模块 |

在显示/DRM 就绪前，预期现象是：systemd 能起、串口能登录（如果内核/UART 可用）、
`phosh.service` 因 `phoc` 拿不到 DRM 而失败并按 `Restart=always` 重试。**这是用户态在
“内核没准备好”时的正常表现，不应为了让画面出来而改硬件参数或强改内核。**
`phosh.service` 本身来自上游；若 bring-up 阶段觉得重试日志吵，可在 9R 专用 staging 中加
drop-in 限制重试，本次没有改。

另外：`qbootctl`/A-B “boot successful”标记是 Y700 的特定做法，9R 的 bootloader/ABL 行为与
分区布局需由 9R 证据确认，本次**未**把任何 qbootctl 服务加入 rootfs。

---

## 7. 实际构建记录（主机 + QEMU 虚拟机）

> 本节数字来自本次实际运行；日志/产物在 WSL `/home/river/op9r/rootfs/`，未提交。
> 顶层脚本 `scripts/build-phosh-rootfs.sh` 与 guest 脚本 `scripts/phosh/*.sh` 是把这些
> 步骤固化下来的版本。

### 7.1 主机环境

- Windows 主机上的 WSL1 发行版名 `Ubuntu-26.04`；实际用户态 `/etc/os-release` 是
  **Ubuntu 24.04.5 LTS**（提醒：WSL 发行版名 ≠ 其用户态版本；**目标 rootfs 的
  os-release 才是 26.04.1**）。内核 `4.4.0-19041-Microsoft` x86_64，16 vCPU，约 95 GB
  内存可分配；`/dev/kvm` 不可用。
- 安装的主机工具：`qemu-system-arm`（QEMU 8.2.2）、`qemu-efi-aarch64`、`cloud-image-utils`
  （`cloud-localds`）、`xorriso`、`e2fsprogs`（`mkfs.ext4`/`e2fsck`）、`openssh-client`。
- **WSL1 不能注册 binfmt_misc**：按 qemu-user 方式向
  `/proc/sys/fs/binfmt_misc/register` 写入 `qemu-aarch64` 规则得到
  `write error: Invalid argument`（与 K40S 记录一致），`/proc/sys/fs/binfmt_misc` 里只有
  `WSLInterop`；所以 `chroot`/`qemu-user` 方案在本机不可行，改用 **QEMU 全系统 TCG**。
  （这不是 rootfs 本身的失败。）

### 7.2 虚拟机

- 启动盘：Ubuntu 26.04.1 cloud `.img`（overlay qcow2，扩到 32 GiB）；UEFI 用
  `/usr/share/qemu-efi-aarch64/QEMU_EFI.fd`；`-machine virt -cpu max -smp 8 -m 8192`；
  一个 9p 共享（`hostshare` -> `/home/river/op9r/rootfs/share`）；user-mode 网络 +
  `hostfwd 127.0.0.1:2222 -> 22`。无 KVM，纯 TCG。
- NoCloud seed（临时）：hostname `op9r-builder`，用户 `builder`，只放入 WSL 内生成的临时
  SSH 公钥（私钥在 WSL `/home/river/op9r/rootfs/vm/`，不在仓库）；首次 SSH 约 3 分钟（约 165 s），
  cloud-init 约 3–4 分钟完成（TCG）。`/mnt/host` 用
  `mount -t 9p -o trans=virtio,version=9p2000.L hostshare` 挂载（9p 共享目录里 guest 以
  uid 0 写日志/产物）。
- VM 内 `uname -a`：`Linux op9r-builder 7.0.0-48-generic ... aarch64`；`/etc/os-release`：
  `Ubuntu 26.04.1 LTS`；8 vCPU / 8 GiB；根 `/dev/vda1` 约 30 GiB。

### 7.3 虚拟机内构建步骤（实际执行，`scripts/phosh/guest-build-phosh.sh`）

1. `apt-get update`；`apt-get install -y --no-install-recommends` 安装构建依赖：
   build-essential、meson 1.10.1、ninja、pkg-config、gobject-introspection/valac、
   GTK3/GTK4/libadwaita/libhandy/libgnome-desktop 3+4 的 `-dev`、libfeedback/libgmobile/
   libgcr/libappstream/libecal/libedataserver/libgnome-bluetooth-3.0/libpipewire/
   libpolkit-agent/libmm-glib/libnm/libsecret/libgudev/libdconf/libpam/libpulse/libwayland/
   libxkbcommon/wayland-protocols、GStreamer base、libhunspell/libpresage/libuim/libgovarnam、
   libdisplay-info/libliftoff/libinput/libseat/liblcms2/libvulkan、Mesa EGL/GLES/GBM 的
   `-dev`、xcb-* 一堆 `-dev`、libdrm/libpng/libpixman/libcap/libsystemd/libudev/libxml2/
   glslang-tools/hwdata、libportal(-gtk4)、libaccountsservice、libcairo/libpango/
   libgdk-pixbuf、libcellbroadcast-dev 等。
   本次：**10 upgraded，570 newly installed，263 MB 下载，约 1.2 GB 新增**（`apt` 摘要）。
2. 从官方 tarball 解包后按顺序构建安装到 `/usr/local`（实际执行顺序）：
   - **wayland-protocols 1.50**：`meson setup --prefix=/usr/local --buildtype=release -Dtests=false`
     （Ubuntu 26.04 自带的 1.47 不够：phoc bundled patched wlroots 的 text-input v3 v2 需要 1.50）
   - **wlroots 0.20.2**（stock，装到 `/usr/local`；Phoc 实际用的是它自己 bundled patched 副本）：
     `-Dexamples=false -Dxwayland=enabled -Drenderers=gles2,vulkan`
   - **gmobile 0.7.5**：`-Dexamples=false -Dtests=false -Dgtk_doc=false -Dman=false
     -Dintrospection=false -Dvapi=false`
   - **phoc 0.59.0**：`-Dtests=false -Dembed-wlroots=enabled -Dxwayland=enabled -Dman=false
     -Dsysprof=disabled`；先对 `subprojects/wlroots-0.20.x` 应用 tarball 自带的 4 个
     `subprojects/packagefiles/wlroots/text-input-v2/*.patch` 与
     `subprojects/packagefiles/wlroots/0001-Revert-*.patch`（幂等：header 已有
     `uint32_t version` 则跳过）。
   - **phosh 0.59.0**：`-Dtests=false -Dgtk_doc=false -Dman=false -Dcompositor=/usr/local/bin/phoc
     -Dbindings-lib=true`（**bindings-lib=true 才会安装 libphosh-0.45.so.0**；tarball 自带
     subproject `gvc`、`libcall-ui`）。
   - **phosh-osk-stevia 0.59.0**：`-Dtests=false -Dgtk_doc=false -Dman=false
     -Duim=disabled -Dgovarnam=disabled`
   - **phosh-mobile-settings 0.59.0**：`-Dman=false -Dintrospection=false -Dgcc-panels=false`
     （需 libsensors-dev、desktop-file-utils）
   - **xdg-desktop-portal-phosh 0.59.0**：未建成（见下）。
   每次 `ninja -C _build -j8 && ninja install && ldconfig`；`.pc` 目录用
   `PKG_CONFIG_PATH=/usr/local/lib/aarch64-linux-gnu/pkgconfig:...` 明确加入。

   **踩坑记录（均已反映到脚本或下文）**：
   - 第一轮 wlroots setup 失败：`xwayland` 的 pkg-config 不存在 → 安装 Ubuntu `xwayland`。
   - 直接对系统 wlroots 0.20.2 编 phoc：`too many arguments to wlr_text_input_manager_v3_create`
     → 改用 `-Dembed-wlroots=enabled` + bundled wlroots 的 5 个 patch。
   - bundled wlroots 编译：`zwp_text_input_v3_interface` 没有 `hide_input_panel` /
     `set_available_actions` → 安装 wayland-protocols 1.50 后再编。
   - phosh setup：缺 `qrcodegen`（Ubuntu 包 `libqrcodegen-dev`），另外还把
     `evolution-data-server-dev`/`universal-ctags` 补进构建依赖 → 补装。
   - phosh 安装后发现没有 `libphosh-0.45.so.0`（meson option `bindings-lib` 默认 false
     时 `install: bindings_lib` 不安装）→ `-Dbindings-lib=true` 重配置/安装。
   - mobile-settings：缺 `libsensors-dev`，随后缺 `update-desktop-database`
     （`desktop-file-utils`）→ 补装后成功。
   - portal 0.59：`-Drust-portal=false` 后 `subprojects/pfs` 仍调用 `rustc` → 放弃（可选件）。
   - finalize 的 tar：`./sys` changed → exit 1 中止（本次产物改走离线 ext4，脚本已修）。

3. 构建后安装运行期 Ubuntu 包（不含会被 `/usr/local` 0.59 替代的 phosh/phoc/stevia/
   portal 包，见 §7.5），再执行 `scripts/phosh/guest-finalize-rootfs.sh`：套 overlay、
   建用户、启停 systemd 单元、清 cloud-init/VM 状态、写 manifest、tar 导出。
4. 主机 `stage_image`：解包 tar 到 `/home/river/op9r/rootfs/work/rootfs`，
   `truncate` + `mkfs.ext4 -F -L op9r-rootfs -m 1 -d <rootdir>`，`e2fsck -fn`，登记 SHA-256。

源码校验（下载时已逐个核对，官方 `.sha256sum` 文件 + 本地 `sha256sum -c`）：

| tarball | SHA-256 |
| --- | --- |
| `phosh-0.59.0.tar.xz` | `ae5962be7eda678ffba7b598bbb955682c5b220048cc4ee518cf9a524e4a58fb` |
| `phoc-0.59.0.tar.xz` | `ae64eada4ff6b81fe1558d8c7626a3b182fefb0ee87235f97945ba2fec96e5b6` |
| `gmobile-0.7.5.tar.xz` | `064d95c66dd56833cdbf38cfe7bd778f52df47f591bc2c95d2bd68b62a8b8aa7` |
| `wlroots-0.20.2.tar.gz` | `80c567d2ed4efb2cfa6b077f22c7a710d9c78ba4e185a75e8694001114af0733` |
| `phosh-osk-stevia-0.59.0.tar.xz` | `97f9d40201ba758f4ef6cea69e36fe7c9bde7fb942ba431e2cd1d6440c64638f` |
| `xdg-desktop-portal-phosh-0.59.0.tar.xz` | `72433593a9d61658765fb6c6240403765c6ac19a83573f23d76cfd8c335b91d1` |
| `phosh-mobile-settings-0.59.0.tar.xz` | `7cc9ab37efa218f392f3bc3b02ef621049eb69c6efeba2cb7f4e236c4ab79b89` |

（同表写入 `rootfs/phosh-0.59.0-sources.sha256`，并由脚本再次校验。）

### 7.4 实际产物、大小与 SHA-256

**交付物是一个 8 GiB 的 ext4 根文件系统镜像；本次没有成功导出未压缩 tar。**
（原因与脚本修复见下。）

| 项 | 值 |
| --- | --- |
| 路径（WSL） | `/home/river/op9r/rootfs/out/op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.ext4` |
| 大小 | **8,589,934,592 B（8 GiB）**；2,097,152 × 4 KiB blocks；卷标 `op9r-rootfs` |
| 已用 / 可用 | 1,057,204 blocks（约 4.03 GiB）/ 1,039,948 blocks（约 3.97 GiB） |
| SHA-256 | **`8eeaa8486158ab783dc6b1e5f54234a55551d7675732dd52f5cd5c61d9c17b2d`** |
| e2fsck -fn | clean（134,617 inodes，0.1% non-contiguous；`out/e2fsck.txt`） |
| 静态验证 | **31 PASS / 0 FAIL**（`out/verification.txt`；`scripts/phosh/verify-rootfs-ext4.sh` 可重跑） |
| 文本证据 | `out/BUILD-INFO.txt`、`out/SHA256SUMS`、`out/verification.txt`、`out/e2fsck.txt`（副本在 `artifacts/phosh-rootfs-20261223/`，后者被 gitignore） |

这个 ext4 的来源（guest 的 tar 导出失败后，改为从已 finalize 的根分区离线取得）：

1. guest-finalize 已在 VM 内完成：套 overlay、`phosh` uid 1000、systemd 启停、首启 flag、
   manifest（`built_utc: 2026-12-23T13:53:20Z`）、清 cloud-init/VM 状态。
2. 其后的 `tar ... -cpf /tmp/op9r-rootfs.tar -C / .` 打出
   `tar: ./sys: file changed as we read it` 并以 **status 1** 结束；脚本有 `set -e`，在
   `cp` 到 9p share 之前就退出了。`/tmp` 上的 tar 没能在 VM 停机后保留（e2fsck 回放后
   `/tmp` 为空，orphan 被清除）。**因此没有 tar 文件可供交付。**
3. 主机把构建 VM 的 qcow2（`vm/op9r-builder.qcow2`，32 GiB 虚拟盘）转 raw
   （`qemu-img convert -O raw`，34,359,738,368 B），按 GPT 找到 root 分区
   （p1：LBA 2099200..67108830，65,009,631 sectors，当时 ext4 卷标仍是 `cloudimg-rootfs`）
   并用 GNU dd 拷成独立分区镜像；QEMU 是经 monitor `quit` 停的（非正常关机），所以先
   `e2fsck -fy` 回放 journal 使其 clean。
4. `e2label rootpart.img op9r-rootfs` → `resize2fs rootpart.img 8G` → `truncate -s 8G`
   → `e2fsck -fn` clean → 拷为上面的最终文件名。

脚本修复（已入库，尚未重跑）：guest-finalize 现在把 tar 的 0/1 都视为可接受
（`--warning=no-file-changed`、排除临时 tar、`tar_rc>1` 才失败）、tar 前 `sync`；
systemctl 的 enable/disable 循环改为 `--no-reload` 并在最后统一 daemon-reload
（原来循环在 TCG 下因每次 daemon-reload 花了 10 分钟以上）。

### 7.5 本次根文件系统内的运行期配置（overlay 与 finalize）

- 主机 `rootfs/overlay/` 复制到 `/`：`etc/fstab`、`etc/hostname`（lemonades）、
  `etc/hosts`、`etc/systemd/network/10-op9r-usb0.network`、
  `etc/NetworkManager/conf.d/20-op9r-unmanaged-usb0.conf`、
  `etc/systemd/system/op9r-firstboot.service`、`etc/systemd/system/ssh.service.d/10-op9r-hostkeys.conf`、
  `etc/ssh/sshd_config.d/10-op9r-key-only.conf`、`etc/op9r/firstboot-pending`、
  `usr/lib/op9r/op9r-firstboot.sh`、`etc/motd.d/10-op9r`、`etc/op9r/README`、
  `etc/systemd/system/phosh.service`（Phosh 0.59 的 meson 只装 systemd user unit；这个
  system unit 是上游 `data/phosh.service` 的路径适配版：`/usr/local/bin/phosh-session`）。
- finalize（VM 内，root）：`phosh` 用户（uid 1000，加入 audio/video/render/input/
  plugdev/netdev/sudo 等已存在的组）；`systemctl set-default graphical.target`；
  `enable phosh.service op9r-firstboot.service serial-getty@ttyMSM0.service systemd-networkd
  [NetworkManager]`；`disable`：cloud-init 各 unit、ModemManager、snapd 各 unit、
  lxd-installer.socket、open-vm-tools/vgauth、ubuntu-advantage/ua、apport、
  e2scrub、multipathd、open-iscsi、secureboot-db、systemd-networkd-wait-online、
  NetworkManager-wait-online、ssh.service、ssh.socket（完整列表见脚本）。
- 清理：`/etc/cloud/cloud-init.disabled`；删 `/var/lib/cloud/*`、`/etc/netplan/*.yaml`、
  cloud-init 的 sshd drop-in、`/etc/ssh/ssh_host_*`、`/var/lib/systemd/random-seed`、
  凭据 secret、NetworkManager 连接配置；`/etc/machine-id` 清空；`/home/builder` 等
  cloud-init 用户及其家目录；清 `/var/log/*`（truncate）、`/tmp`、apt cache/lists。
- **没有**把 K40S 的 `root` 弱口令、Y700 的 root SSH 私钥、它们的静态 IP
  （`172.16.42.1/24` 等）、host key、GPG key 或任何用户名/密码复制过来。
- 首启：`op9r-firstboot.service` 在 `phosh.service` 之前运行一次，生成 20 字符随机
  密码，设置 `root` 与 `phosh` 的密码（`chpasswd`），把凭据打印到 `/dev/console`、
  存在的 `/dev/ttyMSM0`、`/dev/ttyS0`、`/dev/ttyAMA0`，并写入仅 root 可读的
  `/root/op9r-firstboot-credentials.txt`，然后删除 `/etc/op9r/firstboot-pending`。
  镜像内不含密码/私钥。
- SSH：`ssh.service`/`ssh.socket` 默认 disabled；`10-op9r-key-only.conf` 关掉密码与
  keyboard-interactive，`PermitRootLogin prohibit-password`；`ssh.service.d` 在
  `ExecStartPre` 执行 `ssh-keygen -A`，即 host key 只在首次按需启动 SSH 时于本机生成。
  需先加自己的公钥，再 `systemctl start ssh.service`（或 `enable`，或 0.59 的 SSH 快捷
  开关）。**镜像里没有 authorized_keys。**
- 网络：`usb0` 由 systemd-networkd 处理（DHCPv4 + IPv6 link-local，无固定地址）；
  NetworkManager 不管 `usb0`，负责 Wi-Fi/WWAN（Phosh 快捷开关）。ModemManager 默认
  禁用（9R 无 modem 驱动的 bring-up 阶段；将来按需启用并重新评估）。
- `serial-getty@ttyMSM0.service` 启用（仅当 `/dev/ttyMSM0` 存在才起）；ttyAMA0 留给
  QEMU 验证。内核 cmdline 的 `console=ttyMSM0,115200` / earlycon 属于 9R 内核/boot 工作，
  本任务未改动、未声称已验证。**关于 9R 的 USB ACM 控制台**：9R v17 目前可用的是
  `g_serial` 的 USB ACM 控制台。若 9R 内核 cmdline 用 `console=ttyGS0`，首启 banner
  写 `/dev/console` 会出现在 ACM 上，且 systemd 的 getty generator 会自动为 cmdline 里
  的 console 起 `serial-getty@ttyGS0`。本 rootfs 镜像里没有显式 enable ttyGS0（只显式
  启用了 ttyMSM0）；需要时在设备上 `systemctl enable --now serial-getty@ttyGS0.service`。
- fstab：`LABEL=op9r-rootfs / ext4 defaults,noatime,errors=remount-ro 0 1`；ext4 卷标由
  mkfs 写入；不写死 `/dev/sdaX`（9R 的 UFS 分区命名/启动模式需 9R 证据决定）。
  没有自动扩分区服务（`growpart`/`resize2fs` 留给用户明确执行；不对手机自动操作）。

### 7.6 K40S / Y700 经验复核对照

| K40S/Y700 做法/坑 | 本项目处理 |
| --- | --- |
| cloud rootfs 无 cloud-init metadata 会失败/卡；`touch /etc/cloud/cloud-init.disabled` | 同样禁用（marker + unit disable）；清 `/var/lib/cloud`、cloud 专用 netplan/sshd drop-in/用户 |
| Base 极简根没有 systemd，chroot/proot 不可行（K40S 踩坑） | 用完整 cloud rootfs；且不在 WSL1 里跑 qemu-user chroot，改 QEMU 全系统 VM |
| 首次启动没有 SSH host key → `ssh.socket` 首次激活失败 | 不放 host key；`ssh.service` drop-in 用 `ssh-keygen -A` 在设备首次按需启动时生成；不启用 socket |
| 手工静态 `usb0` IP（K40S/Y700 的调试主机地址） | **不抄**；`usb0` 用 DHCPv4 + link-local；如需静态地址由用户按自己主机网络配置 |
| 弱 root 密码/root key、GDM autologin 被 PAM 拒绝（Y700） | 不复制凭据；不用 GDM；上游 `phosh.service` + uid 1000 普通用户 `phosh`（VM 内 PAMName=login 兼容性已验证） |
| mask snapd、lxd-installer、open-vm-tools、ModemManager、apport、e2scrub、multipathd、systemd-binfmt | 同样 disable（按 26.04 cloud image 实际 unit 列表增删）；ModemManager 保留可按需启用 |
| `/etc/fstab` 用 `LABEL=...`，ext4 卷标一致 | 同样做法，但用通用标签 `op9r-rootfs`，不写机型特定分区号/静态设备名 |
| 4 GiB 先写再在线 `resize2fs`（fastboot 大镜像问题） | rootfs 侧无 9R 写入流程；镜像尺寸仅由 `IMAGE_SIZE` 构建参数决定（默认按内容自动），未执行任何写入/扩分区 |
| 记日志/证据、不提交大产物 | 大产物只在 WSL `out/`；仓库只留文本与哈希 |

### 7.7 可重复性

- `scripts/build-phosh-rootfs.sh` 分为 `fetch` / `vm` / `image` / `verify`；`fetch` 固定
  URL + SHA-256；`vm` 生成临时 SSH key、seed、overlay 并启动 QEMU；guest 脚本按步骤
  写 marker，可断点续跑；`image` 自动计算尺寸；`verify` 做静态断言。构建 VM 的 SSH key、
  seed ISO、qcow2 都在 WSL 工作目录，不在仓库。
- 本次构建实际执行的是：顶层脚本的 `fetch` 阶段；`scripts/phosh/guest-build-phosh.sh`
  与 `guest-finalize-rootfs.sh` 在 VM 内的分步执行（含多次修错重跑）；以及离线取得
  最终 ext4 后重写的 `scripts/phosh/verify-rootfs-ext4.sh` 静态验证。**没有**用顶层脚本
  的 `image`/`verify` 阶段（它们基于 tar 解包）；从零 `all` 未完整重跑（TCG 构建耗时）。
  本次 tar 导出失败及修复、最终 ext4 的实际取得方式见 §7.4 与 §8。
- 若上游 0.60+ 发布，需同步更新 `PHOSH_TARBALLS`、版本号与
  `rootfs/phosh-0.59.0-sources.sha256`，并重新验证；不能用“latest”浮动地址自动混用。

---

## 8. 实际验证结果

验证对象：`out/op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.ext4`（静态检查；没有把最终
ext4 启动进 QEMU 或 9R）以及构建 VM 内的版本烟测。完整输出在 `out/verification.txt`
（31 PASS / 0 FAIL）与 `out/e2fsck.txt`。

**通过的关键检查（节选）**

- `e2fsck -fn`：clean；卷标 `op9r-rootfs`，2,097,152 blocks，free 1,039,948。
- `/usr/lib/os-release`：`Ubuntu 26.04.1 LTS` / `26.04.1 LTS (Resolute Raccoon)`。
- `/etc/fstab`：`LABEL=op9r-rootfs / ext4 defaults,noatime,errors=remount-ro 0 1`；
  hostname `lemonades`。
- `/usr/local/libexec/phosh`、`/usr/local/bin/phoc`、`phosh-session`、`phosh-osk-stevia`、
  `phosh-mobile-settings` 可执行；`libphosh-0.45.so.0` 与 `libwlroots-0.20.so` 存在。
- `/etc/systemd/system/graphical.target.wants/phosh.service`、
  `multi-user.target.wants/op9r-firstboot.service`、`getty.target.wants/serial-getty@ttyMSM0.service`
  已启用；`default.target -> /usr/lib/systemd/system/graphical.target`。
- `/etc/op9r/firstboot-pending` 存在、`/usr/lib/op9r/op9r-firstboot.sh` 为 0755；
  `/etc/cloud/cloud-init.disabled` 存在。
- `/etc/ssh` 无 `ssh_host_*`；`ssh.socket` / `ssh.service` 未启用；无
  `/root/.ssh/authorized_keys`；`/home` 下只有 `phosh`（没有 builder/ubuntu）。
- `/etc/passwd` 中 `phosh:x:1000:`；`/etc/shadow` 中 `root:*`、`phosh:!`（首启脚本生成
  随机密码后才会被 `chpasswd` 设置）；`/etc/machine-id` 0 字节；`/tmp` 无遗留 tar。
- VM 内（arm64 原生）版本烟测：`phosh --version` → `Phosh 0.59.0 - A Wayland shell for
  mobile devices`；`phoc --version` → `Phoc 0.59.0 - Phone compositor`；
  `phosh-osk-stevia --version` → `Stevia 0.59.0`；`ldd /usr/local/libexec/phosh`、
  `/usr/local/bin/phoc`、`/usr/local/bin/phosh-osk-stevia` 均无 `not found`。

**未做 / 未验证**

- 未把最终 ext4 启动进 QEMU 或 9R；未运行 Phosh 会话（构建 VM 没有 DRM/输入）。
  “systemd 起来 → 串口登录 → Phosh 会话”这条端到端链路仍未验证。
- 尝试用同一 qcow2 以 `init=/bin/bash` 取回 tar 时，`-kernel/-serial stdio` 的 recovery
  VM 在 480 s 内没有任何串口输出（pexpect timeout，console log 0 字节）；随后改走离线
  分区路线。该次尝试不改变 rootfs 内容，也不构成一次成功的 boot smoke test。
- xdg-desktop-portal-phosh 0.59.0 未构建（缺 rustc；pfs 子项目必需）；Ubuntu 0.53 的
  portal 未安装（0.59 声明与 <0.55 portal 有 breakage）。

---

## 9. 已知风险、未验证项与下一步

1. **本 rootfs 没有在 9R 上验证**：9R 已实机启动到 initramfs（v17：UFS、
   simple-framebuffer 控制台、USB ACM 控制台可用），但尚未挂接/启动本 rootfs，也没有经过验证
   的 DRM/KMS 面板显示、GPU、触控等验证。Phosh 会话在任何机器上都还没有被本次
   验证（构建 VM 无 DRM/GPU/输入，只有编译与静态验证）。首要阻塞是 9R 显示/输入等
   内核工作，而不是用户态包。本次最终交付是离线取得的 8 GiB ext4（没有 tar）；
   tar 导出的脚本缺陷已修但未重跑。
2. **0.59.0 是 2026-12-23 的“最新”**：上游发布节奏约 1–2 个月一版；一旦 0.60 发布，
   本方案需更新 pin 后重建。不要用动态 “latest” 源。
3. **源码构建的 0.59 栈在 Ubuntu 26.04 用户态上的运行兼容性**只做了构建与静态检查：
   Phosh 的 meson 只要求 gnome-desktop ≥3.26 等下限，Ubuntu 的 44.5 能编译；
   但 Debian 0.59 的二进制声明要 51.x，说明新版可能有运行期 API/行为差异风险。需在
   有显示/GPU 后做真实会话 smoke test（`phoc --version`、`phosh --version`、打开 phosh
   session、查看 `systemctl --user` 的 `mobi.phosh.Shell.service`）。
4. **可选组件**（portal 0.59 仅 C 部分、mobile-settings）是否成功见 §7 实际结果；若
   失败，Ubuntu 0.53 的对应包不是 0.59 的完全替代（Phosh 0.59 声明与旧 portal 有
   breakage），要按 §7 记录处理。
5. **`/usr/local` 分层**：dpkg 不知道 `/usr/local` 的 0.59 文件；升级 Ubuntu 包或
   安装 Ubuntu `phosh*` 可能引入并存的 0.5x 二进制/schema（`/usr/bin` 仍会输给
   `/usr/local/bin` 的 PATH 顺序，但会混乱）。建议 9R 专用镜像不要再装 Ubuntu 的
   phosh/phoc 包；要清理时需手工移除 `/usr/local` 下这些文件。
6. **构建 VM 的内核模块**（`/lib/modules/7.0.0-48-generic` 等）随 rootfs 留存；它们与
   9R 内核无关、无法加载到 9R 内核，只会占空间。9R 真机需要构建/安装与 9R 内核匹配的
   模块（以及 GPU 固件等），不要混用。
7. **firstboot 依赖串口可读**：如果没有可用的串口/控制台，随机密码只能在屏幕解锁时
   看到（Phosh 的解锁界面需要输入密码）。9R 的串口能否用取决于内核/DTS/cmdline。
   密码文件 `/root/op9r-firstboot-credentials.txt` 也存在，但必须先登录。
8. **没有实现**：Wi-Fi/BT/音频/Modem 真正工作、GPU 固件安装、qbootctl、自动扩容、
   OTA、A/B 槽标记。这些要么依赖 9R 驱动证据，要么属于后续安装流程，不能靠 rootfs
   脚本臆造。
9. **ext4 镜像大小**：默认按内容自动（至少 8 GiB）；真正写入 9R 的 userdata/分区前需
   按 9R 当前分区表、槽位、boot 镜像大小与用户授权另做审计；本次没写任何分区。
10. **apt lists 已清空**：首启后要装包需先有网络并 `apt-get update`；这是为缩小镜像。

### 可执行的下一步（不做硬件写入）

1. 9R 内核/显示/USB bring-up 完成后，用本文的 ext4 rootfs 镜像（重跑可另得 tar）制作可启动的 9R 根（分区方案
   先由 9R 启动链证据决定），在**用户明确授权**下再写入；写入前核对分区、镜像 SHA-256、
   回滚路径。
2. 在 QEMU 上做最终 rootfs 的启动 smoke test（可以复用 cloud 内核/initrd 与已生成的
   ext4 镜像，只作主机验证）；确认 systemd → 串口 getty → firstboot 随机密码 → SSH
   按需启用这条链路。Phosh 本身仍需要带 GPU/DRM 的 QEMU（或真机）才能显示。
3. 如上游更新 Phosh，按 §7.7 更新 pin 并重跑 `fetch/vm/image/verify`；记录新的哈希。
4. 网络/驱动可用后，把 `ModemManager` 按需启用，并补 `xdg-desktop-portal` 运行验证。

---

## 10. 参考（均为 2026-12-23 访问）

- Ubuntu 26.04 LTS cloud images（Resolute）：<https://cloud-images.ubuntu.com/releases/resolute/release/>；
  固定快照目录：<https://cloud-images.ubuntu.com/releases/resolute/release-20261212/>；
  `SHA256SUMS`：<https://cloud-images.ubuntu.com/releases/resolute/release/SHA256SUMS>
- Ubuntu Base 26.04.1：<https://cdimage.ubuntu.com/ubuntu-base/releases/26.04.1/release/>
- Ubuntu 26.04 arm64 包索引（本次用到的）：
  <http://archive.ubuntu.com/ubuntu/dists/resolute/{main,universe}/binary-arm64/Packages.gz>，
  以及 `resolute-updates`、`resolute-security` 的同名索引
- Phosh 0.59.0 发布说明：<https://phosh.mobi/releases/rel-0.59.0/>
- Phosh 官方源码发布目录：<https://sources.phosh.mobi/releases/>
- Phosh GitLab Releases API：
  <https://gitlab.gnome.org/api/v4/projects/World%2FPhosh%2FPhosh/releases?per_page=10>
  （注意 URL 中项目路径大小写；本次用 `/World%2FPhosh%2Fphosh` 与 releases 查询）
- Phosh 官方 FAQ（安装方式只列 Mobian/Nura 等）：<https://phosh.mobi/faq/>
- Phoc 0.59.0 源码（`meson.build` 的依赖下限）：<https://gitlab.gnome.org/World/Phosh/phoc/-/tags/v0.59.0>
- Debian 源码版本（查询日期 2026-12-23）：<https://sources.debian.org/api/src/phosh/>（及
  `phoc`、`gmobile`、`wlroots`、`feedbackd`、`phosh-osk-stevia`、`xdg-desktop-portal-phosh`）
- Debian wlroots 0.20.2 `Build-Depends` 参考：
  <https://sources.debian.org/data/main/w/wlroots/0.20.2-1/debian/control>
- 本仓库经验参考：[research-k40s.md](research-k40s.md)、[research-y700.md](research-y700.md)
  对应 K40S/Y700 的 Ubuntu 安装文档（只读参考，不复制其主机专用凭据/地址）

---

## 附录 A：验证命令（可在 WSL 复核）

```bash
# 官方哈希核对（下载文件在 /home/river/op9r/rootfs/downloads）
sha256sum ubuntu-26.04.1-arm64-root-20261212.tar.xz
#   ba571e764a704e8b51ae92fddb5e1d9646884f07a563abda78b90ec5f3e3d335
# Ubuntu 官方包索引中 phosh 的版本
zcat Packages.gz | awk '/^Package: phosh$/{f=1} f&&/^Version:/{print;exit}'
# ext4 检查 + 31 项静态验证（debugfs，无需镜像启动/挂载）
e2fsck -fn out/op9r-ubuntu-26.04.1-phosh-0.59.0-arm64-rootfs.ext4
bash scripts/phosh/verify-rootfs-ext4.sh
# 本次没有 tar；重跑修好的脚本时才会生成 out/...rootfs.tar
```

## 附录 B：未提交/未入库声明

- 构建产物（本次 ext4；重跑时的 rootfs tar、下载的源 tar、QEMU qcow2、seed、SSH key、日志）在 WSL
  `/home/river/op9r/rootfs/`，不在 git；`.gitignore` 还排除了 `*.img`、`*.tar`、`*.xz`、
  `*.log` 等。
- 没有把任何代理地址写进仓库/脚本/文档；临时联网如需代理只通过调用者环境变量。
- 没有修改 K40S、Y700、`linux-7.3` 等参考目录，也没有操作手机。
