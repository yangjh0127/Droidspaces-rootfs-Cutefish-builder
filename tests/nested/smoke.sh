#!/bin/bash
# ARM64 integration test. Keep the outer host and inner server isolated.
set -euo pipefail
bin=${1:?Pass the path to cutefish-compositor}
if [[ ${2:-} != --session ]]; then
    exec timeout -k 10 120 dbus-run-session -- bash "$0" "$bin" --session
fi
export XDG_RUNTIME_DIR
XDG_RUNTIME_DIR=$(mktemp -d)
cd "$XDG_RUNTIME_DIR"
host_pid='' inner_pid=''
cleanup() {
    local status=$?
    if ((status)); then
        tail -80 host.log inner.log cli.log info.log 2>/dev/null || true
    fi
    if [[ $inner_pid ]]; then kill -KILL "$inner_pid" 2>/dev/null || true; fi
    if [[ $host_pid ]]; then kill -KILL "$host_pid" 2>/dev/null || true; fi
    rm -rf -- "$XDG_RUNTIME_DIR"
}
trap cleanup EXIT
export LIBGL_ALWAYS_SOFTWARE=1 HOME="$XDG_RUNTIME_DIR" WAYLAND_DISPLAY=inner
unset WAYLAND_SOCKET CUTEFISH_NESTED_WAYLAND
"$bin" --help > cli.log
grep -q -- '--nested-wayland' cli.log
reject() {
    local status=0
    timeout 8 "$bin" "$@" >cli.log 2>&1 || status=$?
    [[ $status == 1 ]] || { echo "Expected rejection for $* (got $status)"; exit 1; }
}
reject --nested-wayland --no-drm
reject --nested-wayland --nested-size 0x720
reject --nested-wayland --socket inner
reject --nested-wayland --socket other  # missing host
weston --backend=headless --renderer=pixman --width=1024 --height=768 \
    --shell=kiosk-shell.so --socket=outer --idle-time=0 --no-config >host.log 2>&1 &
host_pid=$!
for ((i=0; i<100; i++)); do
    [[ -S outer ]] && break
    kill -0 "$host_pid"
    sleep .1
done
[[ -S outer ]]
export CUTEFISH_NESTED_WAYLAND="$XDG_RUNTIME_DIR/outer" CUTEFISH_NESTED_FULLSCREEN=1
reject --socket outer
# Exercise the environment-only activation used by cutefish-session.
WAYLAND_DEBUG=client "$bin" --socket inner --nested-size 800x600 --no-xwayland >inner.log 2>&1 &
inner_pid=$!
for ((i=0; i<400; i++)); do
    grep -q 'Nested Wayland frame callback received' inner.log && break
    kill -0 "$inner_pid"
    sleep .1
done
grep -q 'Nested Wayland frame callback received' inner.log
grep -Eq 'xdg_toplevel.*set_fullscreen' inner.log
grep -Eq 'wl_surface.*attach\(wl_buffer' inner.log
[[ -S inner && -S outer && ! inner -ef outer ]]
timeout 10 wayland-info >info.log
grep -q 'xdg_wm_base' info.log
grep -q 'Cutefish-1' info.log
grep -Eq 'width: +1024 px, height: +768 px' info.log
kill "$host_pid"
wait "$host_pid" || true
host_pid=
status=0
wait "$inner_pid" || status=$?
inner_pid=
[[ $status == 1 && ! -S inner ]]
echo 'Weston accepted a nested Cutefish frame, configured 1024x768, and host loss stopped the server.'
