#!/bin/bash
# Cheap patch-application check for machines without Cutefish toolkit binaries.
set -euo pipefail
cd "${1:?Pass the patched compositor directory}"
grep -q '"nested-wayland"' src/core/compositor_options.cpp
grep -q 'CUTEFISH_NESTED_WAYLAND' src/core/compositor_options.cpp
grep -q 'src/backend/nested/nested_backend.cpp' CMakeLists.txt
for api in xdg_surface_ack_configure wl_surface_frame wl_egl_window_resize onKey onPointerButton onTouchDown; do
    grep -q "$api" src/backend/nested/nested_backend.cpp
done
