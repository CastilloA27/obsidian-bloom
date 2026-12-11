#!/bin/bash
# Stage 2: runtime packages, DMS shell, apps, fonts, themes, session files.
# Never touches the kernel, kmods, bootloader or Secure Boot keys.
set -euxo pipefail
source /ctx/versions.env

# Our files (session, default config, theme, scripts)
cp -avf /ctx/system_files/. /

### Runtime libraries for the source-built Hyprland stack (stage 1)
dnf5 install -y --setopt=install_weak_deps=False --skip-unavailable \
    re2 muParser lua-libs tomlplusplus libzip librsvg2 file-libs glaze \
    libjxl libheif libspng libwebp libliftoff libdisplay-info pugixml \
    xcb-util-errors xcb-util-wm xcb-util-renderutil libXcursor libseat \
    sdbus-cpp pipewire-libs qt6-qtbase qt6-qtwayland libeis lcms2 libcanberra readline iniparser abseil-cpp

### DMS shell (pinned) from its COPRs; COPRs are disabled again afterwards
dnf5 -y copr enable avengemedia/dms
dnf5 -y copr enable avengemedia/danklinux
dnf5 install -y --setopt=install_weak_deps=False \
    "dms-${DMS_VERSION}" "quickshell-${QUICKSHELL_VERSION}" "danksearch-${DANKSEARCH_VERSION}" \
    matugen dgop cliphist material-symbols-fonts
dnf5 -y copr disable avengemedia/dms
dnf5 -y copr disable avengemedia/danklinux
# Keep COPR repo files out of the final image entirely
rm -f /etc/yum.repos.d/_copr:copr.fedorainfracloud.org:avengemedia:*.repo

# Launcher main view (SPEC launcher mockup): our own sections (Quick actions, Games) sort above Applications.
# One-line change to DMS's launcher; fails the build if DMS changes that line, instead of silently dropping it.
python3 - <<'PY'
p = "/usr/share/quickshell/dms/Modals/DLauncherV2/Controller.qml"
s = open(p).read()
old = "                priority = 2.6 + orderIdx * 0.01;"
new = "                priority = (pluginId.startsWith(\"ob\") ? 1.5 : 2.6) + orderIdx * 0.01; // Obsidian Bloom: our sections above Applications"
assert s.count(old) == 1, "DMS launcher changed: update the Obsidian Bloom section-priority patch"
open(p, "w").write(s.replace(old, new))
PY

# DMS process popout (bar CPU/RAM widget): the All/User/System/Online chips could be squeezed by the search
# field and wrap into a clipped column. Give them a minimum width of one row.
python3 - <<'PY'
p = "/usr/share/quickshell/dms/Modules/ProcessList/ProcessListPopout.qml"
s = open(p).read()
old = """                        id: processFilterGroup
                        Layout.preferredWidth: singleRowWidth"""
assert s.count(old) == 1, "DMS process popout changed: update the Obsidian Bloom chips patch"
open(p, "w").write(s.replace(old, old + "\n                        Layout.minimumWidth: singleRowWidth"))
PY

# Island notification liquid neck (SPEC #4): card hangs under the pill, joined by a waisted bridge.
python3 /ctx/dms-patches/island-neck.py /usr/share/quickshell/dms
# Dark Mode tile -> animated whole-desktop day/night swap (mode-swap)
python3 /ctx/dms-patches/darkmode-tile.py /usr/share/quickshell/dms
python3 /ctx/dms-patches/lock-glow.py /usr/share/quickshell/dms

### Apps, fonts, icons (Fedora repos)
dnf5 install -y --setopt=install_weak_deps=False --skip-unavailable \
    kitty fish \
    rsms-inter-fonts rsms-inter-vf-fonts jetbrains-mono-fonts-all \
    papirus-icon-theme papirus-icon-theme-dark kvantum qt6ct \
    wl-clipboard grim slurp playerctl brightnessctl \
    cava \
    cups-pk-helper   # lets DMS add/manage printers without root

### Fonts and cursor not in Fedora: pinned upstream releases, checksummed
FONTDIR=/usr/share/fonts/outfit
mkdir -p "$FONTDIR"
curl -fsSL -o /tmp/Outfit.ttf "https://github.com/google/fonts/raw/${GOOGLE_FONTS_COMMIT}/ofl/outfit/Outfit%5Bwght%5D.ttf"
echo "${OUTFIT_SHA256}  /tmp/Outfit.ttf" | sha256sum -c
install -m644 /tmp/Outfit.ttf "$FONTDIR/Outfit[wght].ttf"
fc-cache -f "$FONTDIR"

curl -fsSL -o /tmp/bibata.tar.xz "https://github.com/ful1e5/Bibata_Cursor/releases/download/${BIBATA_TAG}/Bibata-Modern-Classic.tar.xz"
echo "${BIBATA_SHA256}  /tmp/bibata.tar.xz" | sha256sum -c
tar -xJf /tmp/bibata.tar.xz -C /usr/share/icons/
curl -fsSL -o /tmp/bibata-ice.tar.xz "https://github.com/ful1e5/Bibata_Cursor/releases/download/${BIBATA_TAG}/Bibata-Modern-Ice.tar.xz"
echo "${BIBATA_ICE_SHA256}  /tmp/bibata-ice.tar.xz" | sha256sum -c
tar -xJf /tmp/bibata-ice.tar.xz -C /usr/share/icons/

### Session: Obsidian Bloom (Hyprland + DMS) next to the untouched KDE session
chmod 755 /usr/bin/obsidian-bloom-session
# Hide the plain Hyprland sessions: they start stock tiling Hyprland with no shell
rm -f /usr/share/wayland-sessions/hyprland.desktop /usr/share/wayland-sessions/hyprland-uwsm.desktop
ldconfig

# Runtime-only dirs must be empty in the image (bootc lint)
rm -rf /run/dnf /var/lib/dnf/repos   # dnf metadata/countme leftovers also trip the lint
