#!/usr/bin/env bash
# Archive-prefix technique adapted from Goldzxcbug's rootfs-config.sh (MIT).
set -euo pipefail
[[ $# -ge 2 && $# -le 4 ]] || { echo 'Usage: package-rootfs.sh INPUT.tar OUTPUT.tar.xz [headless|anland6] [stock|kgsl]' >&2; exit 2; }
source_tar=$1
output=$2
profile=${3:-headless}
gpu=${4:-stock}
case "$profile:$gpu" in headless:stock|anland6:stock|anland6:kgsl) ;; *) echo 'Invalid profile/GPU combination' >&2; exit 2 ;; esac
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
# Cutefish import settings. Anland profile requires host APK/module.
enable_anland=0
enable_termux_x11=0
enable_pulseaudio=0
enable_gpu_mode=0
allow_userns=0
CONFIG
if [[ "$profile" == anland6 ]]; then
    sed -i 's/enable_anland=0/enable_anland=1/' "$scratch/container.config"
    printf '%s\n' 'bind_mounts=/data/local/tmp/awl:/run/anland' >> "$scratch/container.config"
fi
if [[ "$gpu" == kgsl ]]; then
    sed -i 's/enable_gpu_mode=0/enable_gpu_mode=1/' "$scratch/container.config"
fi
tar --format=ustar --owner=0 --group=0 --numeric-owner -cf "$scratch/config.tar" -C "$scratch" container.config
size=$(stat -c %s "$scratch/container.config")
blocks=$((1 + (size + 511) / 512))
{
    dd if="$scratch/config.tar" bs=512 count="$blocks" status=none
    cat -- "$source_tar"
} | xz -T0 -6 -c > "$pending"
xz -t "$pending"
mv -- "$pending" "$output"
