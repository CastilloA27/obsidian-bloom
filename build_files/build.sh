#!/bin/bash
# Stage 2: runtime packages, DMS shell, apps, fonts, themes, session files.
# Never touches the kernel, kmods, bootloader or Secure Boot keys. Only exception: with OB_PLYMOUTH=1 the
# initramfs is rebuilt for the boot splash (same dracut args, same module set, checked).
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
# Dock reveal: icons rise one after another (SPEC #3 motion table, ~25 ms stagger)
python3 /ctx/dms-patches/dock-stagger.py /usr/share/quickshell/dms
# Dock: liquid neck to the bulge, glowing running dots, launch bounce (owner's picks 2026-12-16)
python3 /ctx/dms-patches/dock-liquid.py /usr/share/quickshell/dms
# Wallpaper (still, video, transitions) follows the accent / song colour (GPU hue shift; owner 2026-12-17: song colours = everything)
[ -x /usr/lib64/qt6/bin/qsb ] || dnf5 install -y --setopt=install_weak_deps=False qt6-qtshadertools
/usr/lib64/qt6/bin/qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 \
    -o /usr/share/quickshell/dms/Shaders/qsb/ob_wallpaper_tint.frag.qsb /ctx/dms-patches/shaders/ob_wallpaper_tint.frag
python3 /ctx/dms-patches/wallpaper-tint.py /usr/share/quickshell/dms
# Accent changes glide together: one clock for the whole shell (owner 2026-12-17)
python3 /ctx/dms-patches/accent-glide.py /usr/share/quickshell/dms
# Popups catch the light like glass: soft top falloff + bright top edge
python3 /ctx/dms-patches/glass-sheen.py /usr/share/quickshell/dms
# The Games shelf shows whether a game's anti-cheat runs on Linux
python3 /ctx/dms-patches/tile-badge.py /usr/share/quickshell/dms
# Disk tiles: the real drive instead of the read-only system image ("/", always 100% full)
python3 /ctx/dms-patches/disk-mounts.py /usr/share/quickshell/dms
# The shell's processor video decoding (dms-launch) stays in the shell
python3 /ctx/dms-patches/app-video-env.py /usr/share/quickshell/dms
# Focus timer countdown in the island (hypr/focus.lua)
python3 /ctx/dms-patches/focus-timer.py /usr/share/quickshell/dms
# Launcher open/close motion (default "now" = as DMS ships it, until the owner picks)
python3 /ctx/dms-patches/launcher-motion.py /usr/share/quickshell/dms

### VM testing of our own images (bcvk ephemeral: boots a bootc image straight from podman storage, rootless, KVM).
# The release workflow VM-tests every :testing build before it reaches :latest; bcvk needs qemu + virtiofsd on the host.
dnf5 install -y --setopt=install_weak_deps=False qemu-kvm-core virtiofsd bcvk

### Apps, fonts, icons (Fedora repos)
dnf5 install -y --setopt=install_weak_deps=False --skip-unavailable \
    kitty fish \
    rsms-inter-fonts rsms-inter-vf-fonts jetbrains-mono-fonts-all \
    papirus-icon-theme papirus-icon-theme-dark kvantum qt6ct \
    wl-clipboard grim slurp playerctl brightnessctl \
    cava \
    cups-pk-helper \
    mpv quickjs-ng   # Voltage (YouTube Music client) audio engine + its JS runtime; cups-pk-helper lets DMS manage printers without root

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
# Folder icons in the accent purple (an "obsidian" colour set made from Papirus' violet folders)
bash /ctx/papirus-obsidian-folders.sh /usr/share/icons
gtk-update-icon-cache -f /usr/share/icons/Papirus /usr/share/icons/Papirus-Dark 2>/dev/null || true

### Image signatures: let `bootc switch ostree-image-signed:docker://ghcr.io/castilloa27/obsidian-bloom:…` verify our
### cosign signature (same pattern as uBlue's own entry; the public key + registries.d file come from system_files)
python3 - <<'EOF'
import json
p = "/etc/containers/policy.json"
d = json.load(open(p))
d.setdefault("transports", {}).setdefault("docker", {})["ghcr.io/castilloa27/obsidian-bloom"] = [{
    "type": "sigstoreSigned", "keyPaths": ["/etc/pki/containers/obsidian-bloom.pub"],
    "signedIdentity": {"type": "matchRepository"}}]
json.dump(d, open(p, "w"), indent=2)
EOF

### Session: Obsidian Bloom (Hyprland + DMS) next to the untouched KDE session
chmod 755 /usr/bin/obsidian-bloom-session
# Hide the plain Hyprland sessions: they start stock tiling Hyprland with no shell
rm -f /usr/share/wayland-sessions/hyprland.desktop /usr/share/wayland-sessions/hyprland-uwsm.desktop
ldconfig

### Boot splash (spec #7): Obsidian Bloom Plymouth theme, behind OB_PLYMOUTH (versions.env).
# The theme files always ship (harmless); switching to it needs the initramfs rebuilt, because the
# boot splash runs from there. Rebuilt with the exact arguments Bazzite recorded in its own initramfs,
# so the module set is unchanged (smoke test compares it with stock).
if [ "${OB_PLYMOUTH:-0}" = 1 ]; then
    KVER=$(ls /usr/lib/modules); IMG=/usr/lib/modules/$KVER/initramfs.img
    lsinitrd "$IMG" | grep -oE '[^ ]+\.ko(\.[a-z]+)?$' | sort > /tmp/ob-stock-modules.txt
    PARAMS=$(lsinitrd -f usr/lib/dracut/build-parameter.txt "$IMG")
    [ -n "$PARAMS" ] || { echo "no dracut build parameters recorded in the stock initramfs"; exit 1; }
    plymouth-set-default-theme obsidian-bloom
    mkdir -p /var/roothome                  # /root -> var/roothome: dracut copies it
    eval dracut $PARAMS --force "$IMG.ob"
    rmdir /var/roothome 2>/dev/null || true
    lsinitrd "$IMG.ob" | grep -oE '[^ ]+\.ko(\.[a-z]+)?$' | sort > /tmp/ob-new-modules.txt
    diff -q /tmp/ob-stock-modules.txt /tmp/ob-new-modules.txt || { echo "initramfs module set changed: refusing"; exit 1; }
    lsinitrd -f etc/plymouth/plymouthd.conf "$IMG.ob" | grep '^Theme=obsidian-bloom' >/dev/null || { echo "splash not in initramfs"; exit 1; }  # no -q: pipefail + SIGPIPE
    # Plymouth's two-step module draws nothing at all if any of these is missing
    for f in lock entry bullet throbber-0001; do
        lsinitrd "$IMG.ob" | grep "themes/obsidian-bloom/$f.png" >/dev/null || { echo "splash: $f.png not in initramfs"; exit 1; }
    done
    mv -f "$IMG.ob" "$IMG"; chmod 0600 "$IMG"
    mkdir -p /usr/share/obsidian-bloom && cp /tmp/ob-stock-modules.txt /usr/share/obsidian-bloom/initramfs-stock-modules.txt
fi

# Runtime-only dirs must be empty in the image (bootc lint)
rm -rf /run/dnf /var/lib/dnf/repos   # dnf metadata/countme leftovers also trip the lint
