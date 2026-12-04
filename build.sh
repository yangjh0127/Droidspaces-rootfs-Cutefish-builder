#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
version=dev
profile=headless
gpu_driver=
output_dir="$repo/dist"
while (($#)); do
    case "$1" in
        --version|--output-dir|--profile|--gpu-driver)
            (($# >= 2)) || { echo "Missing value for $1" >&2; exit 2; }
            case "$1" in --version) version=$2 ;; --output-dir) output_dir=$2 ;; --profile) profile=$2 ;; --gpu-driver) gpu_driver=$2 ;; esac
            shift 2 ;;
        --help|-h) echo 'Usage: bash build.sh [--version VERSION] [--output-dir DIR] [--profile headless|anland6] [--gpu-driver stock|kgsl]'; exit 0 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done
[[ "$version" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || { echo 'Invalid version' >&2; exit 2; }
case "$profile" in headless|anland6) ;; *) echo 'Invalid profile' >&2; exit 2 ;; esac
if [[ -z "$gpu_driver" ]]; then
    if [[ "$profile" == anland6 ]]; then gpu_driver=kgsl; else gpu_driver=stock; fi
fi
case "$profile:$gpu_driver" in headless:stock|anland6:stock|anland6:kgsl) ;; *) echo 'Invalid GPU driver/profile' >&2; exit 2 ;; esac
for tool in docker xz tar sha256sum python3; do
    command -v "$tool" >/dev/null || { echo "Missing dependency: $tool" >&2; exit 1; }
done
docker buildx version >/dev/null
mkdir -p -- "$output_dir"
output_dir=$(cd -- "$output_dir" && pwd)
name="Debian-13-Cutefish-${profile}-Droidspaces-rootfs-arm64-${version}"
for suffix in tar.xz sha256 manifest.json; do
    [[ ! -e "$output_dir/$name.$suffix" ]] || { echo 'Output exists; use a new version or directory' >&2; exit 1; }
done
scratch=$(mktemp -d "$output_dir/.build.XXXXXXXX")
image="cutefish-droidspaces:build-$$"
container=''
cleanup() {
    [[ -z "$container" ]] || docker rm -f "$container" >/dev/null 2>&1 || true
    docker image rm "$image" >/dev/null 2>&1 || true
    rm -rf -- "$scratch"
}
trap cleanup EXIT
# Native ARM64 is recommended. x86 hosts need a registered QEMU ARM64 binfmt handler.
docker buildx build --platform linux/arm64 --load --target rootfs \
    --build-arg "BUILD_VERSION=$version" --build-arg "ROOTFS_PROFILE=$profile" --build-arg "GPU_DRIVER=$gpu_driver" --tag "$image" -f "$repo/Dockerfile" "$repo"
docker run --rm --platform linux/arm64 --entrypoint /bin/bash "$image" /usr/local/sbin/verify-cutefish-rootfs
container=$(docker create --platform linux/arm64 "$image")
docker export --output "$scratch/rootfs.tar" "$container"
bash "$repo/scripts/package-rootfs.sh" "$scratch/rootfs.tar" "$scratch/$name.tar.xz" "$profile" "$gpu_driver"
docker cp "$container:/usr/share/droidspaces-build/packages.tsv" "$scratch/packages.tsv"
docker image inspect "$image" > "$scratch/image.json"
commit=$(git -C "$repo" rev-parse HEAD 2>/dev/null || printf unknown)
python3 - "$scratch" "$name" "$version" "$commit" "$profile" "$gpu_driver" <<'PY'
import datetime, json, pathlib, sys
folder, name, version, commit, profile, gpu_driver = sys.argv[1:]
p = pathlib.Path(folder)
image = json.loads((p / 'image.json').read_text())[0]
manifest = dict(version=version, architecture='arm64', distribution='Debian 13',
                desktop='Cutefish Nightly', display_backend=profile + '-experimental', gpu_driver=gpu_driver,
                source_commit=commit, built_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),
                image_id=image['Id'], packages=(p / 'packages.tsv').read_text().splitlines())
(p / (name + '.manifest.json')).write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
PY
(cd "$scratch" && sha256sum "$name.tar.xz" "$name.manifest.json" > "$name.sha256")
for suffix in manifest.json sha256 tar.xz; do mv -- "$scratch/$name.$suffix" "$output_dir/"; done
printf 'Built: %s/%s.tar.xz\n' "$output_dir" "$name"
