# Droidspaces RootFS — Cutefish

为 Android 上的 Droidspaces 构建 **Debian 13 ARM64 + Cutefish 1.0 Nightly** RootFS。

**当前阶段：实验性打包与 Headless 诊断。没有接入 Anland，不能直接在手机上显示完整 Cutefish 桌面。** 这是社区构建工程，不是 CutefishOS 官方镜像。

## GitHub Actions 构建

1. 打开 **Actions → Build Cutefish ARM64 RootFS → Run workflow**。
2. 填写版本，例如 `v0.1.0`。默认仅上传 Artifact；勾选 `publish` 才创建预发行版。
3. 等待 ARM64 镜像构建、包及配置检查、归档导出完成。
4. 从该次运行的 Artifact（需解压 ZIP）或 Releases 下载：
   - `*.tar.xz`：可导入的根文件系统。
   - `*.manifest.json`：源码提交、镜像 ID 和实际安装的软件包版本。
   - `*.sha256`：RootFS 和 manifest 的校验值。
5. 在三个文件所在目录执行 `sha256sum -c *.sha256`。

需要仓库可用的 `ubuntu-24.04-arm` GitHub 托管运行器。Nightly APT 和 Debian trixie 均随时间变化；manifest 用于追踪实际构建内容，不承诺位级可复现。

## 本地构建

依赖：Docker Engine + Buildx、Bash、Python 3、GNU tar、XZ、sha256sum。推荐 ARM64 Linux 原生运行；x86 主机须自行配置 ARM64 QEMU/binfmt。

```bash
bash build.sh --version v0.1.0
# 产物在 dist/；已有同名文件会拒绝覆盖。
bash build.sh --version v0.1.1 --output-dir /path/to/artifacts
```

脚本构建 `linux/arm64` 镜像，执行镜像检查，再使用 `docker export` 导出、压缩和生成哈希。临时容器和镜像会自动清理。镜像保留 systemd `/sbin/init`，不包含 Android/Linux 内核。

## 导入 Droidspaces

1. 校验下载文件，在 Droidspaces 新建 ARM64 容器并导入 `.tar.xz`。
2. 初次通过 Droidspaces 的 **root 终端**进入。镜像默认不启用 Anland、Termux:X11、GPU 或桌面自动启动。
3. 普通用户是 `cutefish`，初始账户已锁定，没有通用默认密码；用 root 执行：

```bash
passwd cutefish
```

该用户已加入 `sudo` 组，设置密码后可使用 sudo。

默认生成 `zh_CN.UTF-8` 和 `en_US.UTF-8`，使用中文及 Asia/Shanghai 时区。通过 `/etc/default/locale` 和 `dpkg-reconfigure tzdata` 可修改。

归档的第一个物理 tar 头是 `container.config`，沿用参考工程的 Droidspaces 推荐配置导入约定。配置关闭所有图形桥接，防止把尚未支持的显示后端当作可用桌面启动。

## Headless 诊断

在 root 终端准备运行时目录，然后切换用户：

```bash
uid=$(id -u cutefish)
gid=$(id -g cutefish)
install -d -m 700 -o "$uid" -g "$gid" "/run/user/$uid"
su - cutefish
cutefish-headless
```

该命令运行 `dbus-run-session -- cutefish-compositor --no-drm`。它是前台合成器诊断，使用 Ctrl+C 停止；不是完整桌面会话，也不产生手机可见输出。正常 PAM/logind 登录已创建运行时目录时无需手工创建。若报错，保留终端输出，并检查 `journalctl -b`。

Cutefish 的 Wayland 合成器需要专门的 Anland 后端适配。此工程不安装其他桌面的定制合成器、不设置 KGSL 环境变量，也不声称 Adreno 加速、音频和触摸已经可用。

## Android 兼容配置

参考上游 Debian 模板，保留 Android 网络组（`aid_inet` 等）、`_apt` 联网权限、iptables-legacy、volatile journald、忽略手机电源键和限制 udev 冷插拔范围。网络服务仅在 `/run/droidspaces/container.config` 声明 `net_mode=nat` 或 `gateway` 时启动；udev 仅在 `enable_hw_access=1` 时启动。

默认多用户文本模式，屏蔽 Cutefish 显示管理器；不启动 SSH 服务。RootFS 首次启动由 systemd 创建 machine-id。宿主 Android 内核是否满足 systemd、namespace 和设备访问要求，仍须真机验证。

## 验证

```bash
python3 -m unittest discover -s tests -v
shellcheck build.sh scripts/*.sh scripts/cutefish-headless
```

`Check scripts` 在 push/PR 运行。镜像构建过程中及导出前会运行 `/usr/local/sbin/verify-cutefish-rootfs`，检查 ARM64、必需软件包、锁定账户、显示管理器屏蔽和 Android 配置。此检查不等于启动 systemd 或真机桌面验证。

首次 ARM64 镜像构建和打包已通过，产物约 367 MB（ZIP）；详见 [验证记录与下载链接](docs/validation.md)。Android 启动、Headless 运行和可见桌面均尚未真机验证。

## 来源与许可

- 参考工程：[Goldzxcbug/Droidspaces-rootfs-Desktop-builder](https://github.com/Goldzxcbug/Droidspaces-rootfs-Desktop-builder)，参考提交 `0bdbe2f82b1805f846256a69f15f4f737d45d034`。
- `scripts/android-compat.sh` 改编自其 Debian-13.Dockerfile；打包配置前置方式参考其 `scripts/lib/rootfs-config.sh`。保留原 [MIT LICENSE](LICENSE)。
- [Cutefish 官网](https://cutefish.org/)、[构建与运行文档](https://cutefish.org/docs/building/)、[合成器源码](https://github.com/cutefishos/cutefish-compositor)。
- 软件通过官方 `trixie-nightly` 签名 APT 源安装。仓库内保存公开归档密钥，构建检查指纹 `5F527F0CB9764BA0AF99BAE5F4A430BC9E1091A7`；密钥轮换需核实官方发布后更新。

MIT 许可覆盖本工程脚本；镜像中的 Debian 和 Cutefish 软件分别遵循各自许可证。
