# Cutefish full desktop on Anland 6

User approved on 2026-12-04: SM8750, Droidspaces 7.2.0, Anland 6.x, prioritize full Cutefish desktop, accept compositor modifications. Preserve known working headless image. Implement optional nested Wayland backend: one host xdg_toplevel contains full Cutefish scene, Dock and inner windows. Inner applications connect to separate Cutefish server socket; outer connection is Anland socket under /run/anland. Never claim actual phone validation from build checks.

Reuse verified Debian 13 ARM64 Mesa/KGSL installer from pinned Goldzxcbug package release. Keep GPU installation optional with diagnostics and upstream-supported uninstall/restore. Do not install 5.x patched KWin/Mutter. No automatic host root-manager, SELinux or credential changes. Host module/APK are user-managed.

Nested backend needs GPU rendering via EGL Wayland, host configure/resize/fullscreen/close, frame callback pacing, pointer/keyboard/touch forwarding, clean disconnection and separate inner/outer socket identity. Initial clipboard/IME synchronization may remain documented limitations. Build pinned compositor sources against matching toolkit headers/libraries. Keep patch and attribution in rootfs repository; native DRM and headless paths retained.

Acceptance: offline regression tests; compiled ARM64 nested compositor; headless host compositor smoke test verifies xdg_toplevel creation and frame output with software rendering; ARM64 rootfs built; direct tar.xz prerelease downloads. Device-specific KGSL/Anland frame/import/input validation remains explicitly pending until phone tested.
