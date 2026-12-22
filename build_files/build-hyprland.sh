#!/bin/bash
# Stage 1: build the pinned Hyprland stack from upstream tags into /staging.
# Each library is installed twice: into / (so later builds find it) and into /staging (copied to the final image).
set -euxo pipefail
source /ctx/versions.env

dnf5 install -y --setopt=install_weak_deps=False --skip-unavailable \
    gcc-c++ cmake meson ninja-build pkgconf-pkg-config git-core \
    wayland-devel wayland-protocols-devel libxkbcommon-devel libinput-devel \
    pixman-devel libdrm-devel libglvnd-devel \
    cairo-devel pango-devel libuuid-devel re2-devel muParser-devel glslang-devel \
    lua-devel tomlplusplus-devel libzip-devel librsvg2-devel file-devel \
    libjpeg-turbo-devel libwebp-devel libjxl-devel libpng-devel libheif-devel libspng-devel \
    libxcb-devel xcb-util-devel xcb-util-wm-devel xcb-util-renderutil-devel xcb-util-errors-devel \
    libXcursor-devel libXfixes-devel systemd-devel libseat-devel libdisplay-info-devel hwdata-devel \
    libliftoff-devel pugixml-devel libffi-devel expat-devel \
    sdbus-cpp-devel pipewire-devel qt6-qtbase-devel qt6-qtwayland-devel libeis-devel lcms2-devel libcanberra-devel readline-devel iniparser-devel abseil-cpp-devel ccache

# Bazzite ships Terra's Mesa and excludes Fedora's; take the -devel packages from terra-mesa,
# pinned to the exact Mesa version already in the base (build stage only, never shipped)
MESA_VR=$(rpm -q --qf '%{version}-%{release}\n' mesa-libgbm.x86_64 | head -1)
# Terra drops old builds once a newer Mesa lands while the base image can lag behind (weekly build failed
# 2026-12-15: 26.3.1-2 gone from terra-mesa). Hyprland only needs the headers + .pc files (it links the stable
# libgbm.so.1 / libEGL.so.1 sonames), so then unpack Terra's current -devel RPMs without touching any library.
dnf5 install -y --setopt=install_weak_deps=False --enablerepo=terra-mesa --setopt=excludepkgs= \
    "mesa-libgbm-devel-${MESA_VR}" "mesa-libEGL-devel-${MESA_VR}" \
|| { echo "::warning::Mesa ${MESA_VR} devel gone from terra-mesa; unpacking its current headers instead"
     mkdir -p /tmp/mesa-devel && cd /tmp/mesa-devel
     dnf5 download --arch=x86_64 --arch=noarch --repo=terra-mesa --setopt=terra-mesa.enabled=1 --setopt=excludepkgs= \
        mesa-libgbm-devel mesa-libEGL-devel   # KHR headers come from libglvnd-devel (installed above)
     for r in ./*.rpm; do rpm2cpio "$r" | (cd / && cpio -idmu --quiet); done
     cd /; rm -rf /tmp/mesa-devel
     pkg-config --exists gbm egl || { echo "Mesa headers still missing"; exit 1; }; }

# Hyprland 0.57 needs Lua 5.5; stop early with a clear message if the base lacks it
pkg-config --modversion lua55 2>/dev/null || pkg-config --modversion lua5.5 2>/dev/null \
    || pkg-config --modversion lua 2>/dev/null || true

SRC=/tmp/src
mkdir -p "$SRC" /staging
export PKG_CONFIG_PATH=/usr/lib64/pkgconfig:/usr/share/pkgconfig
export CCACHE_DIR=/var/cache/ccache   # cache mount (not under /root: that is a symlink on bootc images)

fetch() { # repo tag dir
    git clone --depth 1 --recurse-submodules --shallow-submodules --branch "$2" "https://github.com/hyprwm/$1.git" "$SRC/$3"
}
cmake_build() { # dir [extra cmake args]
    local d="$SRC/$1"; shift
    cmake -S "$d" -B "$d/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib64 -DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache "$@"
    cmake --build "$d/build" -j"$(nproc)"
    cmake --install "$d/build"
    DESTDIR=/staging cmake --install "$d/build"
}

fetch hyprwayland-scanner "$HYPRWAYLAND_SCANNER_TAG" hws && cmake_build hws
fetch hyprutils "$HYPRUTILS_TAG" hyprutils && cmake_build hyprutils
fetch hyprlang "$HYPRLANG_TAG" hyprlang && cmake_build hyprlang
fetch hyprcursor "$HYPRCURSOR_TAG" hyprcursor && cmake_build hyprcursor
fetch hyprgraphics "$HYPRGRAPHICS_TAG" hyprgraphics && cmake_build hyprgraphics
fetch aquamarine "$AQUAMARINE_TAG" aquamarine && cmake_build aquamarine
fetch hyprwire "$HYPRWIRE_TAG" hyprwire && cmake_build hyprwire

fetch hyprland-protocols "$HYPRLAND_PROTOCOLS_TAG" hyprland-protocols && cmake_build hyprland-protocols

fetch Hyprland "$HYPRLAND_TAG" hyprland
cmake_build hyprland -DNO_TESTS=ON

# Screen-sharing portal, built against the same hypr* libraries
fetch hyprtoolkit "$HYPRTOOLKIT_TAG" hyprtoolkit && cmake_build hyprtoolkit -DBUILD_TESTING=OFF
fetch xdg-desktop-portal-hyprland "$XDPH_TAG" xdph
for p in /ctx/xdph-patches/*.patch; do git -C "$SRC/xdph" apply --verbose "$p"; done
cmake_build xdph -DCMAKE_INSTALL_LIBEXECDIR=/usr/libexec

# Hyprland's own dialogs (crash/permission/update prompts); Hyprland warns at startup without it
fetch hyprland-guiutils "$HYPRLAND_GUIUTILS_TAG" guiutils && cmake_build guiutils

# Official plugins at the commit hyprpm pins for this Hyprland version; we ship hyprbars
git clone https://github.com/hyprwm/hyprland-plugins.git "$SRC/plugins"
git -C "$SRC/plugins" checkout "$HYPRLAND_PLUGINS_COMMIT"
# Obsidian Bloom hyprbars changes (detached control pill); git apply fails loudly if upstream moved
for p in /ctx/plugins/hyprbars-patches/*.patch; do git -C "$SRC/plugins" apply --verbose "$p"; done
make -C "$SRC/plugins/hyprbars" -j"$(nproc)" all
install -Dm755 "$SRC/plugins/hyprbars/hyprbars.so" /staging/usr/lib64/hyprland/plugins/hyprbars.so

# Obsidian Bloom snap-assist: unit-test the snap geometry, then build against these exact headers
g++ -std=c++2b /ctx/plugins/snap-assist/test-geometry.cpp $(pkg-config --cflags --libs hyprutils) -o /tmp/snap-geometry-test
/tmp/snap-geometry-test
cp -r /ctx/plugins/snap-assist "$SRC/snap-assist"
make -C "$SRC/snap-assist" CXX=g++
install -Dm755 "$SRC/snap-assist/snap-assist.so" /staging/usr/lib64/hyprland/plugins/snap-assist.so

# Obsidian Bloom genie warp: unit-test the warp geometry, then build against these exact headers
g++ -std=c++2b /ctx/plugins/genie/test-geometry.cpp $(pkg-config --cflags --libs hyprutils) -o /tmp/genie-geometry-test
/tmp/genie-geometry-test
cp -r /ctx/plugins/genie "$SRC/genie"
make -C "$SRC/genie" CXX=g++
install -Dm755 "$SRC/genie/genie.so" /staging/usr/lib64/hyprland/plugins/genie.so

# DMS at the fastest monitor's refresh rate: Qt steps animations by the primary screen's rate
# (a 60 Hz side monitor made every DMS animation 60 Hz on the 240 Hz main screen). Preloaded into DMS only.
gcc -O2 -shared -fPIC -o /tmp/qt-max-refresh.so /ctx/plugins/qt-max-refresh/qt-max-refresh.c -ldl
install -Dm755 /tmp/qt-max-refresh.so /staging/usr/lib64/obsidian-bloom/qt-max-refresh.so
# Shell crash at login: Quickshell loads icons on two threads, Qt's/KDE's icon code can't take that. Preloaded into DMS only.
gcc -O2 -Wall -shared -fPIC -o /tmp/qt-icon-lock.so /ctx/plugins/qt-icon-lock/qt-icon-lock.c -ldl
install -Dm755 /tmp/qt-icon-lock.so /staging/usr/lib64/obsidian-bloom/qt-icon-lock.so

# Qt style for KDE apps in our session: live colours, glass Dolphin (see plugins/glass-style). A Qt plugin built on
# a newer Qt than the final image is refused by it; apps then simply use Breeze (the smoke test reports it).
dnf5 install -y --setopt=install_weak_deps=False kf6-kcolorscheme-devel kf6-kconfig-devel
cp -r /ctx/plugins/glass-style "$SRC/glass-style"
make -C "$SRC/glass-style" CXX=g++
install -Dm755 "$SRC/glass-style/glass-style.so" /staging/usr/lib64/qt6/plugins/styles/obsidian-glass.so

# Record what was built
mkdir -p /staging/usr/share/obsidian-bloom
cp /ctx/versions.env /staging/usr/share/obsidian-bloom/versions.env
/usr/bin/Hyprland --version | tee /staging/usr/share/obsidian-bloom/hyprland-version.txt || true
