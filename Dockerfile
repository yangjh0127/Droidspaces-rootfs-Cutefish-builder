# syntax=docker/dockerfile:1
FROM debian:trixie AS rootfs
ARG TARGETARCH
ARG BUILD_VERSION=dev
ENV DEBIAN_FRONTEND=noninteractive
SHELL ["/bin/bash", "-euo", "pipefail", "-c"]
RUN test "$TARGETARCH" = arm64
# Prevent maintainer scripts from starting services inside the build container.
RUN printf '#!/bin/sh\nexit 101\n' > /usr/sbin/policy-rc.d && chmod 755 /usr/sbin/policy-rc.d && \
    printf 'Acquire::Retries "3";\n' > /etc/apt/apt.conf.d/80retries && \
    if [[ -f /etc/dpkg/dpkg.cfg.d/excludes ]]; then sed -i 's|^path-exclude=/usr/share/locale/\*/LC_MESSAGES/\*.mo|#&|' /etc/dpkg/dpkg.cfg.d/excludes; fi && \
    apt-get update && apt-get install -y --no-install-recommends ca-certificates gpg && \
    rm -rf /var/lib/apt/lists/*
COPY scripts/cutefish.asc /etc/apt/keyrings/cutefish.asc
RUN test "$(gpg --show-keys --with-colons /etc/apt/keyrings/cutefish.asc | awk -F: '$1=="fpr" {print $10; exit}')" = \
        5F527F0CB9764BA0AF99BAE5F4A430BC9E1091A7 && \
    chmod 644 /etc/apt/keyrings/cutefish.asc && \
    printf '%s\n' 'deb [arch=arm64 signed-by=/etc/apt/keyrings/cutefish.asc] https://download.cutefish.org/debian trixie-nightly main' > /etc/apt/sources.list.d/cutefish.list && \
    apt-get update && apt-get upgrade -y && \
    apt-get install -y --no-install-recommends \
        cutefish-desktop systemd-sysv systemd-resolved dbus dbus-user-session \
        dbus-x11 libpam-systemd udev locales tzdata sudo passwd \
        iptables iproute2 iputils-ping procps kmod curl nano less \
        fonts-noto-core fonts-noto-mono fonts-noto-cjk fonts-noto-color-emoji \
        mesa-utils libegl-mesa0 libgl1-mesa-dri wayland-utils && \
    apt-get clean && rm -rf /var/lib/apt/lists/*
RUN sed -i '/en_US.UTF-8/s/^# //; /zh_CN.UTF-8/s/^# //' /etc/locale.gen && \
    locale-gen && update-locale LANG=zh_CN.UTF-8 && \
    ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime && \
    echo Asia/Shanghai > /etc/timezone && \
    useradd -m -U -s /bin/bash cutefish && usermod -L cutefish && \
    update-alternatives --set iptables /usr/sbin/iptables-legacy && \
    update-alternatives --set ip6tables /usr/sbin/ip6tables-legacy
COPY scripts/android-compat.sh /tmp/android-compat.sh
RUN bash /tmp/android-compat.sh && rm /tmp/android-compat.sh && \
    mkdir -p /etc/systemd/network && \
    printf '[Match]\nName=eth*\n\n[Network]\nDHCP=yes\nIPv6AcceptRA=yes\n' > /etc/systemd/network/10-eth-dhcp.network && \
    systemctl set-default multi-user.target && \
    systemctl mask cutefish-dm.service display-manager.service && \
    rm -f /etc/systemd/system/default.target.wants/cutefish-dm.service
COPY scripts/cutefish-headless /usr/local/bin/cutefish-headless
COPY scripts/verify-rootfs.sh /usr/local/sbin/verify-cutefish-rootfs
RUN chmod 755 /usr/local/bin/cutefish-headless /usr/local/sbin/verify-cutefish-rootfs && \
    mkdir -p /usr/share/droidspaces-build && \
    printf '%s\n' "$BUILD_VERSION" > /usr/share/droidspaces-build/version && \
    dpkg-query -W -f='${binary:Package}\t${Version}\n' > /usr/share/droidspaces-build/packages.tsv && \
    /usr/local/sbin/verify-cutefish-rootfs && \
    rm -f /usr/sbin/policy-rc.d /etc/machine-id /var/lib/dbus/machine-id /var/lib/systemd/random-seed && \
    touch /etc/machine-id && \
    rm -f /etc/ssh/ssh_host_* && \
    find /var/log -type f -exec truncate -s 0 {} +
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
