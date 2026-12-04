#!/usr/bin/env bash
# Runs during image build AND in a fresh container before archive export.
set -euo pipefail
[[ $(dpkg --print-architecture) == arm64 ]]
for package in cutefish-desktop cutefish-compositor cutefish-core systemd-sysv dbus-user-session; do
    [[ $(dpkg-query -W -f='${Status}' "$package") == 'install ok installed' ]]
done
command -v cutefish-compositor >/dev/null
[[ -x /sbin/init && -x /usr/local/bin/cutefish-headless ]]
[[ $(readlink /etc/systemd/system/display-manager.service) == /dev/null ]]
[[ $(readlink /etc/systemd/system/cutefish-dm.service) == /dev/null ]]
[[ $(readlink /etc/alternatives/iptables) == /usr/sbin/iptables-legacy ]]
id -nG cutefish | tr ' ' '\n' | grep -x aid_inet >/dev/null
passwd -S cutefish | awk '$2 != "L" {exit 1}'
grep -q 'net_mode=(nat|gateway)' /etc/systemd/system/systemd-networkd.service.d/99-netmode-limit.conf
grep -q 'enable_hw_access=1' /etc/systemd/system/systemd-udevd.service.d/99-hwaccess-limit.conf
grep -q '^zh_CN.utf8$' <(locale -a)
echo 'RootFS package and configuration checks passed.'
