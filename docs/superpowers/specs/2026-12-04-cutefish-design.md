# Cutefish Droidspaces RootFS 设计

用户已批准：创建公开仓库 Droidspaces-rootfs-Cutefish-builder；Debian 13 ARM64 + 官方 Cutefish Nightly；参考 Goldzxcbug 的 Android 适配；本地 Docker Buildx 和 GitHub Actions 构建，导出 tar.xz、SHA256，支持预发布；提供 Headless 入口，Anland 集成留待真机验证。

采用独立 Dockerfile 和小型运行时脚本，避免把不支持 Cutefish 的桌面选择器整体复制过来。保留 MIT 许可和上游归属。打包时把 container.config 放在第一个物理 tar 头，保持 UID/GID 和符号链接。默认关闭显示管理器及网络服务，网络服务仅在 Droidspaces NAT/gateway 模式允许启动。

构建失败不发布部分产物。APT 使用独立 signed-by 密钥。构建记录源码提交、基础镜像来源和实际包版本。用户账户 cutefish 初始锁定，导入后通过 root 设置密码。Headless 命令只作合成器诊断，不承诺画面输出。未经适配的 Anland 不出现在可选构建后端中。

验证分为：离线脚本/归档测试、工作流静态验证、实际 ARM64 镜像构建和 Android 真机验证。后两项若环境不具备则明确说明，不能用静态检查替代。
