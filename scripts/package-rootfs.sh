#!/usr/bin/env bash
# Archive-prefix technique adapted from Goldzxcbug's rootfs-config.sh (MIT).
set -euo pipefail
[[ $# == 2 ]] || { echo 'Usage: package-rootfs.sh INPUT.tar OUTPUT.tar.xz' >&2; exit 2; }
source_tar=$1
output=$2
[[ -f "$source_tar" && ! -e "$output" ]] || { echo 'Input missing or output already exists' >&2; exit 1; }
scratch=$(mktemp -d)
pending=''
trap 'rm -rf -- "$scratch"; [[ -z "$pending" ]] || rm -f -- "$pending"' EXIT
# Validate tar separately: a failing command in an if-pipeline must not hide corruption.
tar -tf "$source_tar" > "$scratch/members"
if sed 's|^\./||' "$scratch/members" | grep -x 'container.config' >/dev/null; then
    echo 'Input already contains container.config' >&2; exit 1
fi
pending=$(mktemp "${output}.tmp.XXXXXXXX")
cat > "$scratch/container.config" <<'CONFIG'
# Experimental Cutefish headless image: no supported Android display backend yet.
enable_anland=0
enable_termux_x11=0
enable_pulseaudio=0
enable_gpu_mode=0
allow_userns=0
CONFIG
tar --format=ustar --owner=0 --group=0 --numeric-owner -cf "$scratch/config.tar" -C "$scratch" container.config
size=$(stat -c %s "$scratch/container.config")
blocks=$((1 + (size + 511) / 512))
{
    dd if="$scratch/config.tar" bs=512 count="$blocks" status=none
    cat -- "$source_tar"
} | xz -T0 -6 -c > "$pending"
xz -t "$pending"
mv -- "$pending" "$output"
