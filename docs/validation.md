# 首次构建验证记录

日期：2026-12-04（Asia/Shanghai）。

## ARM64 实际打包：通过

- [Actions 运行 #1](https://github.com/yangjh0127/Droidspaces-rootfs-Cutefish-builder/actions/runs/47272061144)
- 被构建源码：`d4e520e45b21c5ad31ccedbf3b67494a98c36893`
- 运行器：GitHub `ubuntu-24.04-arm`
- Debian 基础镜像：`debian:trixie@sha256:3cda3ca472ce45507a5109c6a3907093e24d9ae67d55954c9a07a45665dafba2`
- Docker 镜像构建完成，镜像内和新容器内两次包及配置检查通过。
- RootFS 导出、XZ 压缩和完整性检查、manifest 和 SHA256 生成均成功。
- 文件名：`Debian-13-Cutefish-headless-Droidspaces-rootfs-arm64-v0.1.0-test-1.tar.xz`
- [下载 Artifact](https://github.com/yangjh0127/Droidspaces-rootfs-Cutefish-builder/actions/runs/47272061144/artifacts/15812075840)，ZIP 大小 367,304,532 字节（约 350.3 MiB）；解压后获得三个文件。
- Artifact 保留至 2026-12-18 13:16（Asia/Shanghai），需登录 GitHub 下载。本次仅产出 Artifact，没有发布 Release。

## 脚本检查：通过

7 项本地回归测试通过：归档首物理头、文件 UID 和符号链接、重复配置拒绝、损坏 tar 拒绝、压缩失败清理、输出不覆盖、非法版本、root 用户拒绝启动的相关场景。

本地 ShellCheck 0.12.0、Bash 语法检查和 actionlint 1.7.12 通过。首次 CI 使用不同版本的 ShellCheck 对上游的 `A && B || true` 写法报 SC2015；提交 `8992c0e3460daced8fb8bac4965aa4bab1197869` 改为显式 if，该提交的 [Check scripts #2](https://github.com/yangjh0127/Droidspaces-rootfs-Cutefish-builder/actions/runs/47272138381) 已通过。

## 官方 APT 签名：通过

使用本仓库保存的公开密钥验证官方 `trixie-nightly/InRelease`，签名有效。指纹：`5F527F0CB9764BA0AF99BAE5F4A430BC9E1091A7`。

## 尚未验证

Android/Droidspaces 真机导入与 systemd 启动、Headless 合成器运行尚未实测。Anland 后端和 GPU 驱动优化不属于首版打包范围。此结果仅证明镜像构建和打包流程已跑通。
