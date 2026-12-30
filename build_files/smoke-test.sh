#!/bin/bash
# Smoke test: runs inside the final image during the build. Any failure fails the build,
# so a broken image is never pushed to ghcr.io and never reaches the PC.
set -uo pipefail
source /ctx/versions.env
FAIL=0
pass() { echo "[PASS] $*"; }
fail() { echo "[FAIL] $*"; FAIL=1; }

# 1. Hyprland is the pinned version
v=$(/usr/bin/Hyprland --version 2>&1 | head -1)
[[ $v == *"${HYPRLAND_TAG#v}"* ]] && pass "Hyprland $v" || fail "Hyprland version: $v (want $HYPRLAND_TAG)"

# 2. No missing shared libraries in anything we built
for b in /usr/bin/Hyprland /usr/bin/hyprctl /usr/bin/hyprland-dialog /usr/lib64/hyprland/plugins/hyprbars.so /usr/lib64/hyprland/plugins/snap-assist.so /usr/lib64/hyprland/plugins/genie.so \
         /usr/libexec/xdg-desktop-portal-hyprland /usr/bin/quickshell; do
    if [ ! -e "$b" ]; then fail "missing $b"; continue; fi
    missing=$(ldd "$b" 2>/dev/null | grep 'not found')
    [ -z "$missing" ] && pass "libs ok: $b" || fail "missing libs in $b: $missing"
done

# 3. hyprbars was built against these exact Hyprland headers (plugin ABI)
grep -qaF "${HYPRLAND_TAG#v}" /usr/lib64/hyprland/plugins/hyprbars.so \
    && pass "hyprbars matches Hyprland ${HYPRLAND_TAG#v}" \
    || echo "[WARN] could not confirm hyprbars version string (not fatal)"
# hyprbars carries our detached-pill patch
grep -q 'detached control pill' /usr/share/obsidian-bloom/hypr/hyprland.lua && grep -q 'rgba(00000000)' /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && pass "hyprbars pill config" || fail "hyprbars pill config missing"
grep -qa 'ob_detached_controls' /usr/lib64/hyprland/plugins/hyprbars.so \
    && pass "hyprbars floating controls (patch 0002)" || fail "hyprbars floating controls missing"
test -f /usr/share/obsidian-bloom/hypr/maximize.lua && grep -q 'maximize.lua' /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && pass "maximize.lua wired" || fail "maximize.lua missing"
test -x /usr/libexec/obsidian-bloom/kded-guard && grep -q 'kded-guard' /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && pass "kded-guard wired" || fail "kded-guard missing"
command -v mpv >/dev/null && command -v qjs >/dev/null \
    && pass "Voltage runtime (mpv, quickjs-ng)" || fail "mpv/quickjs-ng missing"
test -f /usr/share/obsidian-bloom/hypr/effects.lua && test -f /etc/xdg/quickshell/dms-plugins/obEffects/Tile.qml \
    && pass "effects catalog + obEffects plugin" || fail "effects catalog missing"
test -f /usr/share/color-schemes/ObsidianBloomNight.colors && grep -q 'kde-session' /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && pass "KDE apps colour scheme (session-only)" || fail "KDE colour scheme missing"

# 4. Default config parses
if [ -f /usr/share/obsidian-bloom/hypr/hyprland.lua ]; then
    # Hyprland refuses to run as root, so verify as the unprivileged 'nobody' user
    VH=/tmp/verify-home; mkdir -p "$VH/run"; chown -R 65534:65534 "$VH"; chmod 700 "$VH/run"
    out=$(setpriv --reuid=65534 --regid=65534 --clear-groups \
          env -i PATH=/usr/bin:/usr/sbin HOME="$VH" XDG_RUNTIME_DIR="$VH/run" XDG_STATE_HOME="$VH/state" \
          /usr/bin/Hyprland --verify-config --config /usr/share/obsidian-bloom/hypr/hyprland.lua 2>&1)
    rc=$?
    [ $rc -eq 0 ] && pass "default config verifies" || fail "config verify rc=$rc: $(echo "$out" | tail -5)"
else
    fail "default config missing"
fi

# 5. DMS shell and its runtime present at pinned versions
rpm -q "dms-${DMS_VERSION}" >/dev/null && pass "dms ${DMS_VERSION}" || fail "dms ${DMS_VERSION} not installed"
rpm -q "quickshell-${QUICKSHELL_VERSION}" >/dev/null && pass "quickshell ${QUICKSHELL_VERSION}" || fail "quickshell ${QUICKSHELL_VERSION} not installed"
command -v dms >/dev/null && pass "dms CLI present" || fail "dms CLI missing"

# 6. Sessions: ours plus the untouched KDE fallback
# DesktopNames is read by display managers but not in the freedesktop spec, so the validator flags it; ignore only that
DFV=$(desktop-file-validate /usr/share/wayland-sessions/obsidian-bloom.desktop 2>&1 | grep -v 'key "DesktopNames"' || true)
[[ -z $DFV ]] && pass "session file valid" || fail "session file invalid: $DFV"
[ -f /usr/share/wayland-sessions/plasma.desktop ] && pass "KDE fallback session present" || fail "KDE session missing"
[ -x /usr/bin/obsidian-bloom-session ] && pass "session launcher executable" || fail "session launcher not executable"

# 7. Kernel untouched: exactly one kernel, signed by the base image
k=$(ls /usr/lib/modules | wc -l)
[ "$k" -eq 1 ] && pass "single kernel: $(ls /usr/lib/modules)" || fail "expected 1 kernel, found $k"
# Boot splash: theme always ships; only with OB_PLYMOUTH=1 is it active and in the (rebuilt) initramfs
PT=/usr/share/plymouth/themes/obsidian-bloom
[ -f $PT/obsidian-bloom.plymouth ] && [ "$(ls $PT/throbber-*.png | wc -l)" -ge 48 ] && pass "boot splash theme files" || fail "boot splash theme files missing"
if [ "${OB_PLYMOUTH:-0}" = 1 ]; then
    KI=/usr/lib/modules/$(ls /usr/lib/modules)/initramfs.img
    [ "$(plymouth-set-default-theme)" = obsidian-bloom ] && lsinitrd "$KI" | grep -oE '[^ ]+\.ko(\.[a-z]+)?$' | sort | cmp -s - /usr/share/obsidian-bloom/initramfs-stock-modules.txt \
        && lsinitrd -f etc/plymouth/plymouthd.conf "$KI" | grep '^Theme=obsidian-bloom' >/dev/null \
        && pass "boot splash active, initramfs modules identical to stock" || fail "boot splash/initramfs check failed"
else
    [ "$(plymouth-set-default-theme)" = bgrt ] && pass "boot splash off (stock bgrt)" || fail "plymouth theme changed while OB_PLYMOUTH=0"
fi

# 8. Fonts, cursor, apps
FONTS=$(fc-list : family)   # captured first: grep -q on a pipe trips pipefail via SIGPIPE
grep -qi 'Outfit' <<<"$FONTS" && pass "Outfit font" || fail "Outfit font missing"
grep -qi 'Inter' <<<"$FONTS" && pass "Inter font" || fail "Inter font missing"
[ -d /usr/share/icons/Bibata-Modern-Classic ] && pass "Bibata cursor" || fail "Bibata cursor missing"
python3 -c 'import json; e=json.load(open("/etc/containers/policy.json"))["transports"]["docker"]["ghcr.io/castilloa27/obsidian-bloom"][0]; assert e["type"]=="sigstoreSigned"' && [ -s /etc/pki/containers/obsidian-bloom.pub ] && pass "signature policy for our image" || fail "no sigstore policy for ghcr.io/castilloa27/obsidian-bloom"
[ -f /usr/share/icons/Papirus-Dark/index.theme ] && pass "Papirus-Dark icons" || fail "Papirus-Dark missing (qt6ct + tokens use it)"
[ "$(readlink /usr/share/icons/Papirus/48x48/places/folder.svg)" = folder-obsidian.svg ] && grep -qi a020f0 /usr/share/icons/Papirus/48x48/places/folder-obsidian.svg && pass "accent folder icons" || fail "folder icons not recoloured (papirus-obsidian-folders.sh)"
for m in night day; do grep -q "^accent = rgba(A020F0" /usr/share/obsidian-bloom/themes/$m/hyprtoolkit.conf 2>/dev/null && pass "hyprtoolkit theme ($m)" || fail "hyprtoolkit theme ($m) missing"; done
grep -q "allow_token_by_default = true" /usr/share/obsidian-bloom/hypr/xdph.conf 2>/dev/null && grep -q "hypr/xdph.conf" /usr/libexec/obsidian-bloom/apply-mode && pass "xdph defaults linked" || fail "xdph.conf missing or not linked"
for a in kitty fish dolphin; do command -v $a >/dev/null && pass "$a" || fail "$a missing"; done
command -v qemu-system-x86_64 >/dev/null && [ -x /usr/libexec/virtiofsd ] && command -v bcvk >/dev/null && pass "VM test tools (qemu-kvm, virtiofsd, bcvk)" || fail "VM test tools missing"

# 9. Games shelf plugin: manifest parses, helper runs and returns a JSON list
GS=/etc/xdg/quickshell/dms-plugins/obGamesShelf
python3 -c "import json;d=json.load(open('$GS/plugin.json'));assert d['type']=='launcher'" 2>/dev/null && [ -f $GS/GamesShelf.qml ] && pass "games shelf plugin" || fail "games shelf plugin broken"
python3 - <<'PY' && pass "game covers are used from local storage" || fail "game covers broken"
import json, os, subprocess, tempfile
h = tempfile.mkdtemp(); a = f"{h}/.local/share/Steam/steamapps"; c = f"{h}/.local/share/obsidian-bloom/covers"
os.makedirs(a); os.makedirs(c); open(f"{c}/steam-5", "w").close()
open(f"{a}/appmanifest_5.acf", "w").write('"appid" "5"\n"name" "Test"')
o = json.loads(subprocess.check_output(["/usr/libexec/obsidian-bloom/list-games"], env={"HOME": h, "PATH": "/usr/bin"}))
assert o[0]["image"] == f"file://{c}/steam-5" and "cover" not in o[0], o
PY
DI=/etc/xdg/quickshell/dms-plugins/obDesktopIcons
python3 -c "import json;d=json.load(open('$DI/plugin.json'));assert d['type']=='desktop'" 2>/dev/null && [ -f $DI/DesktopIcons.qml ] && pass "desktop icons plugin" || fail "desktop icons plugin broken"
BG=/etc/xdg/quickshell/dms-plugins/obBulge
python3 -c "import json;d=json.load(open('$BG/plugin.json'));assert d['type']=='daemon'" 2>/dev/null && [ -f $BG/Bulge.qml ] && pass "bulge plugin" || fail "bulge plugin broken"
# DMS drops island bars at load whenever its frame is on (they're exclusive there): the default must be frame off,
# and the bulge must not depend on the frame
python3 -c "import json;d=json.load(open('/usr/share/obsidian-bloom/dms/settings.json'));assert d['frameEnabled'] is False and any(b.get('island') for b in d['barConfigs'])" 2>/dev/null \
    && ! grep -q "visible: SettingsData.frameEnabled" $BG/Bulge.qml \
    && pass "island default survives load; bulge without frame" || fail "island default vs frame (DMS clears islands when the frame is on)"
for f in settings plugin_settings session; do python3 -c "import json;json.load(open('/usr/share/obsidian-bloom/dms/$f.json'))" 2>/dev/null && pass "dms seed $f.json" || fail "dms seed $f.json invalid"; done
out=$(HOME=/tmp/gs-home /usr/libexec/obsidian-bloom/list-games 2>&1) && [ "$out" = "[]" ] && pass "list-games helper" || fail "list-games: $out"

# Per-game profiles: rule marks games, helpers behave (set/refuse/reset; pause and resume with nothing running)
GP=/usr/libexec/obsidian-bloom; GC=$(mktemp -d)
grep -q 'content = "game"' /usr/share/obsidian-bloom/hypr/hyprland.lua && [ -f /usr/share/obsidian-bloom/hypr/games.lua ] \
    && XDG_CONFIG_HOME=$GC $GP/game-profile set steam_app_1 vrr off && grep -q '^vrr = off' $GC/obsidian-bloom/games.conf \
    && ! XDG_CONFIG_HOME=$GC $GP/game-profile set steam_app_1 vrr maybe 2>/dev/null \
    && XDG_CONFIG_HOME=$GC $GP/game-profile set default tearing auto && ! XDG_CONFIG_HOME=$GC $GP/game-profile set default tearing yes 2>/dev/null \
    && XDG_RUNTIME_DIR=$GC $GP/game-downloads pause && XDG_RUNTIME_DIR=$GC $GP/game-downloads resume && [ ! -e $GC/obsidian-bloom-paused-downloads ] \
    && pass "per-game profiles" || fail "per-game profiles broken"
rm -rf "$GC"

# Animation packs, shelf badges, focus timer
HY=/usr/share/obsidian-bloom/hypr; DM=/usr/share/quickshell/dms
[ -f $HY/motion.lua ] && grep -q 'hypr/motion.lua' $HY/hyprland.lua && grep -q 'motion-pack.json' $DM/Modules/DIsland/DIslandSurface.qml \
    && pass "animation packs" || fail "animation packs broken"
AH=$(mktemp -d); mkdir -p $AH/.local/share/Steam/steamapps $AH/.cache/obsidian-bloom
echo '[{"name":"Blocked Game","status":"Denied","anticheats":["X"],"storeIds":{"steam":"1"}},{"name":"Good Game","status":"Running","anticheats":["Y"],"storeIds":{}}]' > $AH/.cache/obsidian-bloom/anticheat.json
for g in "1 Blocked Game" "2 Good Game" "3 Other"; do printf '"appid" "%s"\n"name" "%s"\n' "${g%% *}" "${g#* }" > $AH/.local/share/Steam/steamapps/appmanifest_${g%% *}.acf; done
[ "$(HOME=$AH XDG_CACHE_HOME= XDG_STATE_HOME= $GP/list-games | python3 -c 'import json,sys; print(sorted((g["name"], g["anticheat"]) for g in json.load(sys.stdin)))')" \
    = "[('Blocked Game', 'blocked'), ('Good Game', 'ok'), ('Other', '')]" ] && grep -rq obBadge $DM/Modals/DLauncherV2 \
    && pass "anti-cheat badges" || fail "anti-cheat badges broken"
rm -rf "$AH"
grep -q 'g.open_at' $HY/positions.lua && grep -qa open_over_parent /usr/lib64/hyprland/plugins/genie.so && pass "window placement" || fail "window placement broken"
[ "$(grep -c obMounts $DM/Services/DgopService.qml)" = 3 ] && pass "disk tile" || fail "disk tile broken"
[ -f $HY/focus.lua ] && grep -q 'hypr/focus.lua' $HY/hyprland.lua && [ -f $DM/Services/ObFocusTimer.qml ] && [ -f /etc/xdg/quickshell/dms-plugins/obStudyMode/FocusPanel.qml ] \
    && grep -q obFocus $DM/Modules/DIsland/Activities/HomeCompact.qml && pass "focus timer" || fail "focus timer broken"

grep -q obBody $DM/Modals/DLauncherV2/DLauncherV2ModalHost.qml && grep -q obReveal $DM/Modals/DLauncherV2/ResultsList.qml \
    && pass "launcher motion patch" || fail "launcher motion patch missing"
FH=$(mktemp -d)
XDG_DATA_HOME=$FH XDG_STATE_HOME=$FH $GP/song-folders a020f0 Papirus-Dark >/dev/null && grep -q 'url(#obf)' $FH/icons/ObsidianBloomFolders/64x64/places/folder-documents.svg \
    && ! grep -q 'url(#obf)' $FH/icons/ObsidianBloomFolders/22x22/places/folder-documents.svg && pass "glass folders" || fail "glass folders broken"
rm -rf "$FH"

# 10. Session plumbing from the usability review
[ -f /usr/lib/systemd/user/hyprland-session.target ] && pass "hyprland-session.target" || fail "hyprland-session.target missing"
grep -q 'FileChooser=kde' /etc/xdg/xdg-desktop-portal/hyprland-portals.conf && pass "portal prefs" || fail "portal prefs missing"
rpm -q cups-pk-helper >/dev/null && pass "cups-pk-helper" || fail "cups-pk-helper missing"
# Daily-usability additions (:testing)
PL=/etc/xdg/quickshell/dms-plugins
for p in obGameMode obStudyMode obBootWindows obWallpaper; do
    python3 -c "import json;d=json.load(open('$PL/$p/plugin.json'));assert d['type']=='widget' and 'control-center' in d['capabilities']" 2>/dev/null \
        && [ -f "$PL/$p/Tile.qml" ] && pass "control-center tile $p" || fail "control-center tile $p broken"
done
for x in /usr/libexec/obsidian-bloom/wallpaper-style /usr/libexec/obsidian-bloom/replay /usr/libexec/obsidian-bloom/install-flatpaks /usr/bin/obsidian-bloom-boot-windows; do
    [ -x "$x" ] && bash -n "$x" && pass "script ok: $x" || fail "script missing/broken: $x"
done
grep -qx 'com.dec05eba.gpu_screen_recorder.*' /usr/share/obsidian-bloom/flatpaks.list && pass "flatpak app list" || fail "flatpak app list"
for u in obsidian-bloom-flatpaks obsidian-bloom-replay kde-baloo dsearch; do
    [ -e "/usr/lib/systemd/user/hyprland-session.target.wants/$u.service" ] && [ -f "/usr/lib/systemd/user/$u.service" ] \
        && pass "session starts $u" || fail "session doesn't start $u"
done
command -v dsearch >/dev/null && pass "dsearch (launcher file search)" || fail "dsearch missing"
command -v cava >/dev/null && pass "cava" || fail "cava missing"
[ -f /usr/share/obsidian-bloom/kitty/kitty.conf ] && [ ! -e /etc/xdg/kitty/kitty.conf ] && pass "kitty config is session-only" || fail "kitty config location"
# Launcher main view: Games shelf + quick actions shown without a trigger, files included
python3 - <<'PY' && pass "launcher main-view defaults" || fail "launcher main-view defaults"
import json
p = json.load(open("/usr/share/obsidian-bloom/dms/plugin_settings.json"))
s = json.load(open("/usr/share/obsidian-bloom/dms/settings.json"))
assert p["obGamesShelf"]["noTrigger"] and p["obQuickActions"]["noTrigger"]
assert s["dankLauncherV2IncludeFilesInAll"] and s["launcherPluginOrder"][:2] == ["obQuickActions", "obGamesShelf"]
PY
grep -q 'Obsidian Bloom: our sections above Applications' /usr/share/quickshell/dms/Modals/DLauncherV2/Controller.qml \
    && pass "launcher section order patch" || fail "launcher section order patch missing"
grep -q '/usr/libexec/obsidian-bloom/dms-launch' /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && [ "$(grep -c 'dms run -c /usr/share/quickshell/dms' /usr/libexec/obsidian-bloom/dms-launch)" = 2 ] \
    && pass "session runs the installed (patched) DMS UI" || fail "session runs the embedded DMS UI (patches ignored)"
grep -q 'export QT_FFMPEG_DECODING_HW_DEVICE_TYPES=, OB_SHELL_VIDEO=cpu' /usr/libexec/obsidian-bloom/dms-launch \
    && grep -q 'app-video-env.py' /usr/share/quickshell/dms/Services/SessionService.qml \
    && pass "video wallpaper on the processor, apps keep the card" || fail "video wallpaper decoding switch missing"
grep -q '/usr/libexec/pam_kwallet_init' /usr/share/obsidian-bloom/hypr/hyprland.lua && [ -x /usr/libexec/pam_kwallet_init ] \
    && pass "session unlocks KWallet at login" || fail "KWallet PAM unlock not started by the session"
GH=$(mktemp -d); mkdir -p "$GH/.config/gtk-3.0"; printf '[Settings]\ngtk-decoration-layout=icon:minimize,maximize,close\n' > "$GH/.config/gtk-3.0/settings.ini"
HOME="$GH" XDG_CONFIG_HOME="$GH/.config" /usr/libexec/obsidian-bloom/gtk-session
grep -qx 'gtk-decoration-layout=:' "$GH/.config/gtk-3.0/settings.ini" && grep -q 'obsidian-bloom/gtk-session' /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && pass "apps hide their own title buttons" || fail "gtk-session button layout"
rm -rf "$GH"
# 240 Hz shim: overrides QScreen::refreshRate and cleans LD_PRELOAD so launched apps don't inherit it
nm -D --defined-only /usr/lib64/obsidian-bloom/qt-max-refresh.so 2>/dev/null | grep ' _ZNK7QScreen11refreshRateEv$' >/dev/null \
    && grep -qa 'LD_PRELOAD' /usr/lib64/obsidian-bloom/qt-max-refresh.so \
    && pass "qt-max-refresh shim" || fail "qt-max-refresh shim missing or wrong symbol"
grep -q "id: obNeck" /usr/share/quickshell/dms/Modules/DIsland/DIslandSurface.qml \
    && grep -q "obNeckHovered" /usr/share/quickshell/dms/Modules/DIsland/IslandController.qml \
    && pass "island liquid neck patched" || fail "island liquid neck patch missing"
grep -q "obAccentGlideMs" /usr/share/quickshell/dms/Common/Theme.qml \
    && grep -q "_obLast" /usr/share/quickshell/dms/DCommon/Widgets/DColorAnimation.qml \
    && pass "accent changes glide on one clock" || fail "accent-glide patch missing"
SF=$(mktemp -d); XDG_DATA_HOME=$SF XDG_STATE_HOME=$SF/s /usr/libexec/obsidian-bloom/song-folders 1FBEAA Papirus-Dark >/dev/null 2>&1
[ "$(find "$SF/icons/ObsidianBloomFolders" -name folder.svg 2>/dev/null | wc -l)" -gt 5 ] && grep -qi 1fbeaa "$SF/icons/ObsidianBloomFolders/22x22/places/folder.svg" \
    && pass "song-folders builds the folder theme" || fail "song-folders produced no folders"
rm -rf "$SF"
grep -q "ob_wallpaper_tint.frag.qsb" /usr/share/quickshell/dms/Modules/WallpaperBackground.qml \
    && grep -q "ob_wallpaper_tint.frag.qsb" /usr/share/quickshell/dms/Modules/Lock/LockScreenBackground.qml \
    && [ -s /usr/share/quickshell/dms/Shaders/qsb/ob_wallpaper_tint.frag.qsb ] \
    && pass "wallpaper follows the accent (tint shader + patch)" || fail "wallpaper tint patch/shader missing"
grep -q "border.color: obNeck.progress > 0.05" /usr/share/quickshell/dms/Modules/DIsland/DIslandSurface.qml \
    && pass "island neck outline" || fail "island neck outline patch missing"
grep -q "obRise.interval = 40 + Math.min(index, 12) \* 25" /usr/share/quickshell/dms/Modules/SurfaceWidgets/ApplicationItem.qml \
    && pass "dock icons rise in a stagger" || fail "dock stagger patch missing"
# ob-mcp (Claude's MCP server): starts, answers initialize + tools/list, read tools return, gated tool
# falls back to Deny without a desktop to ask, and none of the "never" capabilities exist
MCP_OUT=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"disks","arguments":{}}}' \
    '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"restart_user_service","arguments":{"unit":"x.service"}}}' \
    | HOME=$(mktemp -d) timeout 60 python3 -I -c '
# ob-mcp only runs when Claude starts it (parent check); load it as a module and call main() to test the protocol
import importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("ob_mcp", "/usr/libexec/obsidian-bloom/ob-mcp")
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("ob_mcp", l)); l.exec_module(m); m.main()' 2>/dev/null)
# ...and started directly by anything else (here: this shell) it refuses
# (capture first: the refusal exits 1, which pipefail would turn into a false failure of the whole pipeline)
REFUSAL=$(HOME=$(mktemp -d) timeout 20 /usr/libexec/obsidian-bloom/ob-mcp </dev/null 2>&1)
grep -q "refusing to run" <<<"$REFUSAL" \
    && pass "ob-mcp refuses non-Claude callers" || fail "ob-mcp ran for a non-Claude caller"
python3 -I -c '
import json, sys
r = {m["id"]: m for m in map(json.loads, sys.stdin.read().splitlines())}
assert r[1]["result"]["serverInfo"]["name"] == "ob-mcp"
names = {t["name"] for t in r[2]["result"]["tools"]}
assert {"system_status", "screenshot", "flatpak"} <= names, names
never = ("reboot", "poweroff", "shutdown", "switch", "rollback", "rebase", "sudo", "root", "shell", "exec", "partition", "mkfs", "karg", "mok", "firewall", "ssh", "keyring", "password")
approved = {"root_command", "android_root"}   # the approved root tools: approval dialog + pkexec password every time
assert not [n for n in names - approved if any(w in n for w in never)], names
assert r[3]["result"]["isError"] is False
assert r[4]["result"]["isError"] is True or "Denied" in r[4]["result"]["content"][0]["text"]
' <<<"$MCP_OUT" && pass "ob-mcp server (protocol, tools, deny fallback, no never-tools)" || fail "ob-mcp server broken"
just --justfile /usr/share/ublue-os/just/60-custom.just --list 2>/dev/null | grep 'ob-mcp' >/dev/null && pass "ujust ob-mcp recipe" || fail "ujust ob-mcp recipe missing"
# Login screen theme (Plasma Login Manager): wallpaper path + greeter-only config dir must exist
GW=$(sed -n "s|^Image=file://||p" /usr/lib/plasmalogin/plasmalogin.conf.d/50-obsidian-bloom.conf 2>/dev/null)
GX=/usr/share/obsidian-bloom/themes/greeter/xdg
[ -n "$GW" ] && [ -f "$GW" ] && pass "login screen wallpaper" || fail "login screen wallpaper missing ($GW)"
ok=1; for u in plasma-login plasma-login-kwin_wayland plasma-wallpaper; do grep -q "XDG_CONFIG_DIRS=$GX:/etc/xdg" /usr/lib/systemd/user/$u.service.d/50-obsidian-bloom.conf 2>/dev/null || ok=0; [ -f /usr/lib/systemd/user/$u.service ] || ok=0; done
[ $ok = 1 ] && grep -q "^\[Colors:Window\]\[\$i\]" $GX/kdeglobals && [ -d /usr/share/icons/$(sed -n "s/^cursorTheme=//p" $GX/kcminputrc) ] && pass "login screen theme" || fail "login screen theme broken"
python3 -c 'import json;d=json.load(open("/etc/xdg/quickshell/dms-plugins/obDayNight/plugin.json"));assert d["type"]=="daemon"' \
    && grep -q 'target: "obSwap"' /etc/xdg/quickshell/dms-plugins/obDayNight/Swap.qml \
    && bash -n /usr/libexec/obsidian-bloom/mode-swap && grep -q "mode-swap toggle" /usr/share/obsidian-bloom/hypr/glue.lua \
    && bash -n /usr/libexec/obsidian-bloom/mode-wallpaper && grep -q "mode-wallpaper" /usr/share/obsidian-bloom/hypr/glue.lua \
    && grep -q "obsidian-bloom/mode-swap" /usr/share/quickshell/dms/Modules/ControlCenter/Widgets/DarkModeTile.qml \
    && pass "animated day/night swap" || fail "animated day/night swap"
grep -q "id: obGlow" /usr/share/quickshell/dms/Modules/Lock/Widgets/LockAuthWidget.qml \
    && python3 -c 'import json;d=json.load(open("/etc/xdg/quickshell/dms-plugins/obNowPlaying/plugin.json"));assert d["type"]=="desktop"' \
    && pass "lock screen glow + Now Playing card" || fail "lock screen glow / Now Playing"
bash -n /usr/libexec/obsidian-bloom/login-intro && grep -q 'dms:dankisland' /usr/share/obsidian-bloom/intro/shell.qml \
    && grep -q login-intro /usr/share/obsidian-bloom/hypr/hyprland.lua && grep -q 'ob:(intro|swap)' /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && pass "login bloom" || fail "login bloom"
[ -x /usr/libexec/obsidian-bloom/dnd-sync ] && bash -n /usr/libexec/obsidian-bloom/dnd-sync && bash -n /usr/libexec/obsidian-bloom/ob-sound && bash -n /usr/libexec/obsidian-bloom/ob-device-sounds \
    && [ -r /usr/share/sounds/freedesktop/stereo/screen-capture.oga ] && [ -r /usr/share/sounds/ocean/stereo/device-added.oga ] && [ -r /usr/share/sounds/ocean/stereo/alarm-clock-elapsed.oga ] \
    && grep -q ob-device-sounds /usr/share/obsidian-bloom/hypr/hyprland.lua \
    && pass "UI sounds" || fail "UI sounds"
grep -q '^export XDG_CURRENT_DESKTOP="Hyprland:Obsidian"' /usr/bin/obsidian-bloom-session \
    && pass "desktop name colon-separated (portals)" || fail "XDG_CURRENT_DESKTOP not normalised"
# Defaults merge for existing users: adds new tiles/settings once, keeps the user's own values
MH=$(mktemp -d); mkdir -p "$MH/.config/dms"
echo '{"controlCenterWidgets":[{"id":"wifi"},{"id":"edit"}],"powerMenuBootEntries":[],"dankLauncherV2IncludeFilesInAll":false,"myKey":1}' > "$MH/.config/dms/settings.json"
echo '{"obDesktopIcons":{"enabled":false}}' > "$MH/.config/dms/plugin_settings.json"
mkdir -p "$MH/.local/state/dms"; echo '{"desktopWidgetInstancePositions":{"dw_x":{"_synced":{"x":0.1}}}}' > "$MH/.local/state/dms/session.json"
HOME="$MH" XDG_CONFIG_HOME= XDG_STATE_HOME= /usr/libexec/obsidian-bloom/merge-dms-defaults
python3 - "$MH" <<'PY' && pass "dms defaults merge" || fail "dms defaults merge"
import json, sys
h = sys.argv[1]
s = json.load(open(h + "/.config/dms/settings.json")); p = json.load(open(h + "/.config/dms/plugin_settings.json"))
ids = [w["id"] for w in s["controlCenterWidgets"]]
assert "plugin_obGameMode" in ids and ids[-1] == "edit" and s["myKey"] == 1, ids
assert s["dankLauncherV2IncludeFilesInAll"] is True and s["powerMenuBootEntries"]
assert p["obDesktopIcons"]["enabled"] is False and p["obGamesShelf"]["noTrigger"] is True
assert s["hyprlandResizeOnBorder"] is True
assert p["obDayNight"]["enabled"] is True
assert p["obNowPlaying"]["enabled"] is True
assert any(w["widgetType"] == "obNowPlaying" for w in s["lockScreenWidgetInstances"]) and s["lockDateFormat"]
ss = json.load(open(h + "/.local/state/dms/session.json"))["desktopWidgetInstancePositions"]
assert "lock_nowplaying" in ss and "lock_clock" in ss and "dw_x" in ss, ss
assert open(h + "/.local/state/obsidian-bloom/dms-defaults-version").read().strip() == "11"
assert s["motionEffect"] == 3 and s["springBounce"] == 2 and s["popoutAnimationDuration"] == 420
assert s["blurEnabled"] is True and s["popupTransparency"] == 0.72
assert "plugin_obWallpaper" in ids and p["obWallpaper"]["enabled"], ids
assert "plugin_obFirewall" in ids and "plugin_obEffects" in ids and p["obFirewall"]["enabled"] and p["obEffects"]["enabled"], ids
assert s["soundLogin"] is True and s["soundVolumeChanged"] is False
PY
rm -rf "$MH"
# kitty config parses cleanly for a fresh user (the session creates both included files)
KH=$(mktemp -d); mkdir -p "$KH/.local/state/obsidian-bloom" "$KH/.config/kitty"
touch "$KH/.local/state/obsidian-bloom/kitty-theme.conf" "$KH/.config/kitty/obsidian-bloom.conf"
KOUT=$(HOME="$KH" kitty +runpy 'from kitty.config import load_config; load_config("/usr/share/obsidian-bloom/kitty/kitty.conf")' 2>&1)
[ -z "$KOUT" ] && pass "kitty config parses" || fail "kitty config errors: $KOUT"
rm -rf "$KH"
grep -q 'kitty/obsidian-bloom.conf' /usr/bin/obsidian-bloom-session && pass "session creates kitty override file" || fail "session does not create kitty override file"
python3 -c "import json;d=json.load(open('/usr/share/obsidian-bloom/dms/settings.json'));ids=[w['id'] for w in d['controlCenterWidgets']];assert 'plugin_obStudyMode' in ids and d['powerMenuBootEntries']" 2>/dev/null \
    && pass "control center + power menu seeded" || fail "control center / power menu seed"
ls /usr/share/wayland-sessions/ | grep -qx 'hyprland.desktop' && fail "bare Hyprland session still listed" || pass "only Obsidian Bloom + Plasma sessions"

# Instant replay keeps the screen: a screen capture is never the default camera; service stop reaches the recorder
[ -s /usr/share/wireplumber/scripts/obsidian-bloom/screencast-not-default.lua ] \
    && grep -q 'wants = \[ obsidian-bloom.screencast-not-default \]' /usr/share/wireplumber/wireplumber.conf.d/60-obsidian-bloom.conf \
    && grep -q '^ExecStop=/usr/libexec/obsidian-bloom/replay end' /usr/lib/systemd/user/obsidian-bloom-replay.service \
    && pass "replay keeps the screen (WirePlumber hook)" || fail "WirePlumber screencast hook / replay ExecStop missing"
# GTK colours are a real file (sandboxed apps can't follow links into /usr) and switching mode replaces it
AH=$(mktemp -d)
for m in night day; do
    HOME=$AH XDG_CONFIG_HOME=$AH/.config XDG_STATE_HOME=$AH/.local/state XDG_DATA_HOME=$AH/.local/share OB_DEFER_RELOAD=1 \
        /usr/libexec/obsidian-bloom/apply-mode $m >/dev/null 2>&1
done
[ ! -L "$AH/.config/gtk-3.0/obsidian-bloom.css" ] && cmp -s "$AH/.config/gtk-3.0/obsidian-bloom.css" /usr/share/obsidian-bloom/themes/day/gtk.css \
    && pass "GTK theme copied, follows day/night" || fail "GTK theme copy (apply-mode)"

# The shell survives icon lookups on two threads at once (needs the preloaded lock; crashes within seconds without it)
ROUT=$(/ctx/plugins/qt-icon-lock/race-test.sh /usr/lib64/obsidian-bloom/qt-icon-lock.so 2>&1) \
    && grep -q qt-icon-lock /usr/libexec/obsidian-bloom/dms-launch \
    && pass "shell icon lock" || fail "shell icon lock: $ROUT"

# KDE apps load our style (live colours + glass Dolphin). Built on a newer Qt it is refused and apps use Breeze: only a warning.
QH=$(mktemp -d)
HOME=$QH XDG_RUNTIME_DIR=$QH QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES='qt.core.plugin*=true' \
    QT_STYLE_OVERRIDE=ObsidianGlass dbus-run-session dolphin "$QH" >"$QH/log" 2>&1 &
QJ=$!; sleep 10; QP=$(pgrep -n -x dolphin || true)
if [ -n "$QP" ] && grep -q obsidian-glass.so "/proc/$QP/maps"; then pass "KDE style loads, Dolphin stays up"
elif [ -n "$QP" ] && grep -qi 'incompatible Qt' "$QH/log"; then echo "::warning::obsidian-glass.so was built on a newer Qt than the image; KDE apps use plain Breeze"
else fail "KDE style: Dolphin $([ -n "$QP" ] && echo "up without it" || echo gone); $(tail -3 "$QH/log")"; fi
kill $QP $QJ 2>/dev/null; wait $QJ 2>/dev/null; rm -rf "$QH"

# 11. No COPR repos left enabled in the image
ls /etc/yum.repos.d/ | grep -qi avengemedia && fail "COPR repo files left in image" || pass "no COPR repos left"

[ $FAIL -eq 0 ] && echo "SMOKE TEST PASSED" || { echo "SMOKE TEST FAILED"; exit 1; }
