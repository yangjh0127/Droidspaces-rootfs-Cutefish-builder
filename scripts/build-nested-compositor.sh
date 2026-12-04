#!/usr/bin/env bash
# Runs only in the disposable Debian ARM64 build stage.
set -euo pipefail
repo=${1:?Usage: build-nested-compositor.sh SOURCE_REPO_DIR}
revision=$(cat "$repo/patches/cutefish-compositor/REVISION")
[[ "$revision" =~ ^[0-9a-f]{40}$ ]] || { echo 'Invalid compositor revision' >&2; exit 1; }
source_dir=/build/cutefish-compositor
mkdir -p "$source_dir"
git -C "$source_dir" init
git -C "$source_dir" remote add origin https://github.com/cutefishos/cutefish-compositor.git
git -C "$source_dir" fetch --depth 1 origin "$revision"
git -C "$source_dir" checkout --detach FETCH_HEAD
[[ $(git -C "$source_dir" rev-parse HEAD) == "$revision" ]]
for patch in "$repo"/patches/cutefish-compositor/*.patch; do
    git -C "$source_dir" apply --check "$patch"
    git -C "$source_dir" apply "$patch"
done
cmake -S "$source_dir" -B /build/nested -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF
cmake --build /build/nested --parallel "${BUILD_JOBS:-2}" --target cutefish-compositor
install -Dm755 /build/nested/cutefish-compositor /stage/usr/bin/cutefish-compositor
install -Dm644 "$source_dir/LICENSE" /stage/usr/share/licenses/cutefish-compositor-nested/LICENSE
printf '%s\n' "$revision" > /stage/usr/share/licenses/cutefish-compositor-nested/REVISION
# Running without a host is tested here; the real nested path is exercised on Weston below.
/stage/usr/bin/cutefish-compositor --help | grep -- '--nested-wayland'
# Weston software renderer on a disposable host verifies actual frame submission.
bash "$repo/tests/nested/smoke.sh" /stage/usr/bin/cutefish-compositor
