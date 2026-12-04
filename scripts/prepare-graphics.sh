#!/usr/bin/env bash
# Stage the self-contained Mesa installer from the upstream Gold-bug-tui release.
set -euo pipefail

# The raw file at this revision is byte-identical to the verified release bundle
# member tui/install-mesa.sh (Gold-bug-tui.tar.gz SHA-256 603ed334c34200a31a79518590896bb87e477e6a0f1aedcd4c4fc54be9745318).
readonly revision=f1153ee2dd6fb21bdb5bb4abf4994e42d7882714
readonly sha256=eee0b0a3331e8d5f18bb6f38a0ff54e62ab832e9b8dccefeb8cf9c5d5fd7f5ee
readonly source_url=https://raw.githubusercontent.com/Goldzxcbug/droidspaces-package/$revision/scripts/tui/install-mesa.sh

fail() { printf 'prepare-graphics: %s\n' "$*" >&2; exit 1; }

(($# <= 1)) || fail 'usage: prepare-graphics.sh [ABSOLUTE_DESTDIR]'
destdir=${1:-/}
[[ $destdir == /* ]] || fail 'the destination directory must be absolute'
workspace=$(mktemp -d)
trap 'rm -rf -- "$workspace"' EXIT

curl --fail --location --silent --show-error --retry 2 --connect-timeout 15 --max-time 90 \
    --max-filesize 1048576 --proto '=https' --proto-redir '=https' --output "$workspace/install-mesa" "$source_url"
(
    cd -- "$workspace"
    printf '%s  install-mesa\n' "$sha256" | sha256sum --check --status
) || fail 'upstream Mesa installer SHA-256 mismatch'
bash -n "$workspace/install-mesa"

install -D -m 0755 -- "$workspace/install-mesa" "${destdir%/}/usr/local/lib/cutefish-graphics/install-mesa"
