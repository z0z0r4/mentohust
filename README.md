# MentoHUST (Modernized Multi-Arch & Ruijie V4 Edition)

[![Build & Release](https://github.com/z0z0r4/mentohust/actions/workflows/release.yml/badge.svg)](https://github.com/z0z0r4/mentohust/actions/workflows/release.yml)

基于 [`hyrathb/mentohust`](https://github.com/hyrathb/mentohust) 现代化翻新维护的校园网 **锐捷（Ruijie V2 / V3 / V4）与赛尔（Cernet）802.1X 认证客户端**，面向路由器（OpenWrt / ImmortalWrt / CatWrt / Padavan）、Linux 服务器/桌面与 macOS 提供开箱即用的跨架构预编译构建产物与原生系统服务管理。

---

## 核心改进特性

- **完整保留锐捷 V4 与 `--service` 支持**：兼容华南师范大学（SCNU `--service students`）等需要 V4 校验与自定义服务名的高校校园网。
- **零 `libiconv` 依赖的内置 GBK → UTF-8 转换**：内置轻量级 CP936/GBK 转码表并支持 UTF-8 自动直通，彻底告别 `musl` / OpenWrt 下服务器计费与报错提示乱码或丢失的问题，无需编译庞大的 `libiconv`。
- **全架构与大小端修正**：修复原版在 `aarch64` / `arm64`、`riscv64`、`mips`（大端）、`mipsel`（软浮点）及 `musl` / macOS Apple Silicon 下的字节序检测、指针未定义行为与 `argc` 符号位 Bug。
- **原生支持 `systemd` / OpenWrt `procd` / macOS `launchd` 服务托管**：
  - 前台模式（`-b0`）默认启用行缓冲（`_IOLBF`），日志实时输出到 `journalctl` / `logread`。
  - 异步信号安全的 `SIGTERM` / `SIGINT` 优雅退出机制：执行 `systemctl restart/stop mentohust` 或 OpenWrt `service mentohust restart/stop` 时自动发送 802.1X `EAPOL-Logoff` 下线报文并释放锁，**无需再手动执行 `mentohust -k`**。
- **新增实用命令行参数**：
  - `-V` / `--version`：输出当前版本号。
  - `-C` / `--config <path>`：指定配置文件路径（默认 `/etc/mentohust.conf`），配合 `--pid-file <path>` 与 `mentohust@.service` 可轻松实现多网卡/多账号并发认证。

---

## 下载预编译包（GitHub Releases）

前往 [**Releases 页面**](https://github.com/z0z0r4/mentohust/releases) 按你的设备下载对应产物：

| 平台类型 | 构建产物 | 适用环境与架构 |
| :--- | :--- | :--- |
| **全静态通用二进制** | `mentohust-*-linux-<arch>-static(.tar.gz)` | **零依赖拷入即用**，支持任意 Linux 发行版及各版本 OpenWrt/老固件：`x86_64`、`i686`、`aarch64`、`armv7`、`mipsel`（MT7621 等软浮点）、`mips`（ath79 等大端软浮点）、`riscv64` |
| **OpenWrt `.ipk` 包** | `mentohust_*_<arch>.ipk` | 适配 OpenWrt `<= 24.10` / ImmortalWrt / CatWrt / LEDE（内置 `procd` 自启重连服务）：`x86_64`、`aarch64_generic`、`aarch64_cortex-a53`、`arm_cortex-a7_neon-vfpv4`、`mipsel_24kc`、`mips_24kc` |
| **OpenWrt `.apk` 包** | `mentohust-*-openwrt-<arch>.apk` | 适配采用 `apk` 包管理器的 **OpenWrt 25.12+ / SNAPSHOT** 新版固件 |
| **桌面/服务器 Linux** | `mentohust_*.deb` / `mentohust-*.rpm` | Debian / Ubuntu (`amd64`, `arm64`) 与 Fedora / RHEL / Rocky / openSUSE (`x86_64`, `aarch64`)，内置 `systemd` 服务 |
| **macOS** | `mentohust-*-macos-<arch>.tar.gz` | `arm64`（Apple Silicon）、`x86_64`（Intel）及 `universal` 通用二进制，附带 `launchd` 配置 |

---

## 快速上手与服务管理（告别 `-k`）

### 1. Debian / Ubuntu / Fedora / RHEL / Arch（`systemd` 管理）

```bash
# Ubuntu / Debian 安装
sudo apt install ./mentohust_*_amd64.deb

# Fedora / RHEL / Rocky 安装
sudo dnf install ./mentohust-*.x86_64.rpm

# 首次生成并保存配置文件到 /etc/mentohust.conf（权限建议 600）
sudo mentohust -u 学号 -p 密码 -n eth0 -a1 -d2 -l0 -v6.85 --service "students" -w -k
sudo chmod 600 /etc/mentohust.conf

# 使用 systemctl 托管（开机自启 + 掉线/崩溃自动重连）
sudo systemctl enable --now mentohust

# 日常管理与查看实时认证日志
sudo systemctl status mentohust
sudo systemctl restart mentohust
sudo journalctl -u mentohust -f
```

> **多网卡 / 多账号支持**：将配置保存为 `/etc/mentohust/wan1.conf`、`/etc/mentohust/wan2.conf`，即可分别启动 `sudo systemctl enable --now mentohust@wan1 mentohust@wan2`。

### 2. OpenWrt 路由器（`procd` / `service` 管理）

```bash
# OpenWrt <= 24.10 (opkg)
opkg update && opkg install libpcap
opkg install ./mentohust_*_mipsel_24kc.ipk

# OpenWrt 25.12+ / SNAPSHOT (apk)
apk add --allow-untrusted ./mentohust-*-openwrt-mipsel_24kc.apk
```

编辑 `/etc/config/mentohust`：

```text
config mentohust 'config'
	option enable '1'
	option username '你的学号'
	option password '你的密码'
	option service_name 'students'
	option interface 'eth0.2'
	option multicast_address '1'
	option dhcp_mode '2'
	option dhcp_script 'ubus call network.interface.wan renew'
	option ping '223.5.5.5'
	option fail_number '0'
	option version '6.85'
```

启动并管理服务：

```bash
service mentohust enable
service mentohust start
service mentohust restart     # 重启重连（无需 mentohust -k）
logread -f -e mentohust       # 实时查看认证与心跳日志
```

---

## 从源码编译

### 使用 CMake（推荐）

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
ctest --test-dir build --output-on-failure
sudo cmake --install build
```

### 使用 Makefile

```bash
make -j
sudo make install
```

---

## 许可证

本项目继承上游 [`HustMoon/mentohust`](https://code.google.com/archive/p/mentohust) 与 [`hyrathb/mentohust`](https://github.com/hyrathb/mentohust) 的 **GPL-3.0** 许可证开源发布。
