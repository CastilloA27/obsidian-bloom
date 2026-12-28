#!/bin/bash
# Off-screen Obsidian Bloom test session: Hyprland + DMS nested inside KWin's virtual (no-screen) backend,
# itself on a private D-Bus. (Weston and Sway were tried first: their wl_compositor / xdg_wm_base are too old for Hyprland 0.57.)
# Nothing shows on the owner's monitors, and it can't touch his live session:
#   - own HOME (~/.cache/ob-headless/home), seeded from the REPO's defaults (not the installed image's)
#   - own private D-Bus (dbus-run-session), so dconf/portals/notifications stay separate
#   - no systemd --user target/env changes, no kwallet/gtk-session/kded-guard (the startup block is replaced)
# Every hyprctl call here names the test instance explicitly (-i), never the owner's.
#
#   tools/headless-session.sh start [dms-dir]   # dms-dir: a patched DMS copy (default: installed DMS)
#   tools/headless-session.sh shot out.png [geometry]
#   tools/headless-session.sh ctl <hyprctl args...>
#   tools/headless-session.sh ipc <target> <function> [args]
#   tools/headless-session.sh stop
set -euo pipefail
# (env -i also wipes the private bus address, so it is handed over explicitly; without it everything lands on the owner's live bus)
REPO="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$HOME/.cache/ob-headless"
T="$BASE/home"
RT="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
PSOCKF="$BASE/parent-socket"
SIGF="$BASE/instance"

parent_up() { [ -s "$PSOCKF" ] && [ -S "$RT/$(cat "$PSOCKF")" ] && pgrep -f "kwin_wayland --virtual.*ob-headless-0" >/dev/null; }
sig() { [ -s "$SIGF" ] || { echo "no test instance" >&2; exit 1; }; cat "$SIGF"; }
ctl() { local s; s=$(sig) || exit 1; hyprctl -j instances | jq -e --arg s "$s" 'any(.[]; .instance==$s)' >/dev/null || { echo "test instance $s not running" >&2; exit 1; }; hyprctl -i "$s" "$@"; }
wl_socket() { ctl -j instances | jq -r --arg s "$(sig)" '.[] | select(.instance==$s) | .wl_socket'; }

case "${1:-}" in
start)
    DMS="${2:-/usr/share/quickshell/dms}"
    mkdir -p "$BASE"; echo "$DMS" > "$BASE/dms-path"
    if ! parent_up; then
        mkdir -p "$BASE/kwin-home"
        rm -f "$RT/ob-headless-0" "$RT/ob-headless-0.lock"   # stale from an earlier run (no KWin is using them)
        setsid -f dbus-run-session -- sh -c 'exec env -i DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" "$@"' _ HOME="$BASE/kwin-home" USER="$USER" PATH=/usr/bin:/bin XDG_RUNTIME_DIR="$RT" DBUS_SYSTEM_BUS_ADDRESS=unix:path=/dev/null ${OB_KWIN_COMPOSE:+KWIN_COMPOSE=$OB_KWIN_COMPOSE} \
            kwin_wayland --virtual --width 1920 --height 1080 --socket ob-headless-0 > "$BASE/parent.log" 2>&1 < /dev/null
        for _ in $(seq 20); do [ -S "$RT/ob-headless-0" ] && break; sleep 0.5; done
        echo ob-headless-0 > "$PSOCKF"
        parent_up || { echo "headless KWin did not start; see $BASE/parent.log" >&2; exit 1; }
    fi
    rm -rf "$T"; mkdir -p "$T/.config/dms" "$T/.local/state/dms" "$T/.config/hypr" "$T/Desktop" "$BASE"
    cp "$REPO/system_files/usr/share/obsidian-bloom/dms/"{settings,plugin_settings}.json "$T/.config/dms/"
    cp "$REPO/system_files/usr/share/obsidian-bloom/dms/session.json" "$T/.local/state/dms/"
    [ -z "${OB_DOCK_PINS:-}" ] || jq --arg p "$OB_DOCK_PINS" '.dockPins.dock = ($p|split(" "))' "$REPO/system_files/usr/share/obsidian-bloom/dms/session.json" > "$T/.local/state/dms/session.json"   # e.g. "kitty steam"
    sed -i 's/"DP-2"/"WAYLAND-1"/g' "$T/.config/dms/settings.json"   # the test screen stands in for the Acer
    # nobody types in the test session, and the live session locking must not lock it too (logind): no idle lock / screen-off (DMS locked it mid-test)
    python3 -c 'import json,sys; p=sys.argv[1]; d=json.load(open(p)); d.update(acLockTimeout=0, acMonitorTimeout=0, acSuspendTimeout=0, batteryLockTimeout=0, batteryMonitorTimeout=0, loginctlLockIntegration=False, lockBeforeSuspend=False); json.dump(d, open(p, "w"), indent=2)' "$T/.config/dms/settings.json"
    # the repo's DMS plugins (bulge, desktop icons, …) as user plugins, so they win over the installed copies
    mkdir -p "$T/.config/dms/plugins"; cp -a "$REPO/system_files/etc/xdg/quickshell/dms-plugins/." "$T/.config/dms/plugins/"
    # repo's Hyprland config, with the session-start block cut down to "start DMS"
    python3 - "$REPO/system_files/usr/share/obsidian-bloom/hypr/hyprland.lua" "$T/.config/hypr/hyprland.lua" "$DMS" <<'EOF'
import os, re, sys
src, dst, dms = sys.argv[1:]
pre = "env LD_PRELOAD=" + os.environ["OB_PRELOAD"] + " " if os.environ.get("OB_PRELOAD") else ""   # shims to test
s = open(src).read()
a = s.index('hl.on("hyprland.start", function()')
b = s.index("end)", a) + 4
s = s[:a] + f'hl.on("hyprland.start", function()\n    hl.exec_cmd("{pre}dms run -c {dms}")\nend)' + s[b:]
# load the REPO's Lua modules (glue, maximize, effects, …) and theme colours, not the installed image's
import glob, os
repo_share = os.path.dirname(os.path.dirname(src))            # …/system_files/usr/share/obsidian-bloom
s = s.replace('"/usr/share/obsidian-bloom/', '"' + repo_share + '/')
if os.environ.get("OB_HYPRBARS_SO"):   # same for hyprbars
    s = s.replace("/usr/lib64/hyprland/plugins/hyprbars.so", os.environ["OB_HYPRBARS_SO"])
if os.environ.get("OB_GENIE_SO"):   # a locally built genie plugin instead of the image's
    s = s.replace("/usr/lib64/hyprland/plugins/genie.so", os.environ["OB_GENIE_SO"])
s += '\nhl.config({ misc = { disable_watchdog_warning = true } })   -- the test runs Hyprland without start-hyprland\n'
s += '\nhl.monitor({ output = "WAYLAND-1", mode = "1920x1080", position = "0x0", scale = 1 }) -- test screen = the Acer\n'
open(dst, "w").write(s)
EOF
    ver=$(grep -oE '^[0-9]+\.[0-9]+' "$DMS/VERSION" 2>/dev/null || true); [ -n "$ver" ] && touch "$T/.config/dms/.changelog-$ver"
    rm -f "$SIGF"   # never fall back to a previous (dead or other) instance
    mkdir -p -m 700 "$RT/hypr"   # missing when no Hyprland has run since login (Plasma session)
    before=$(ls "$RT/hypr" 2>/dev/null | sort)
    setsid -f dbus-run-session -- sh -c 'exec env -i DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" "$@"' _ HOME="$T" USER="$USER" LOGNAME="$USER" LANG="${LANG:-en_US.UTF-8}" \
        PATH="/usr/local/bin:/usr/bin:/bin" XDG_RUNTIME_DIR="$RT" WAYLAND_DISPLAY="$(cat "$PSOCKF")" \
        XDG_CURRENT_DESKTOP="Hyprland:Obsidian" XDG_SESSION_TYPE=wayland QT_QPA_PLATFORM=wayland OB_SLOWMO="${OB_SLOWMO:-1}" OB_NECK_TUNE="${OB_NECK_TUNE:-}" OB_SWAP_TUNE="${OB_SWAP_TUNE:-}" OB_LAUNCHER="${OB_LAUNCHER:-}" OB_DOCK_CLOSE="${OB_DOCK_CLOSE:-}" AQ_NO_MODIFIERS=1 ${OB_WLDEBUG:+WAYLAND_DEBUG=client} \
        Hyprland --config "$T/.config/hypr/hyprland.lua" > "$BASE/hyprland.log" 2>&1 < /dev/null
    for _ in $(seq 40); do
        new=$(comm -13 <(echo "$before") <(ls "$RT/hypr" 2>/dev/null | sort) | head -1)
        [ -n "$new" ] && [ -S "$RT/hypr/$new/.socket.sock" ] && { echo "$new" > "$SIGF"; break; }
        sleep 0.5
    done
    [ -s "$SIGF" ] || { echo "test Hyprland did not start; see $BASE/hyprland.log" >&2; exit 1; }
    echo "test session up: instance $(sig), wayland $(wl_socket)"
    ;;
shot)
    out="$2"; shift 2
    WAYLAND_DISPLAY="$(wl_socket)" grim ${1:+-g "$1"} "$out"
    ;;
ctl)
    shift; ctl "$@"
    ;;
ipc)   # tools/headless-session.sh ipc <target> <function> [args]  -> the TEST DMS only
    shift; ctl -j instances >/dev/null; WAYLAND_DISPLAY="$(wl_socket)" qs ipc -p "$(cat "$BASE/dms-path")" call "$@"
    ;;
stop)
    [ -s "$SIGF" ] && { ctl dispatch 'hl.dsp.exit()' >/dev/null 2>&1 || true; rm -f "$SIGF"; }
    pkill -f "kwin_wayland --virtual.*ob-headless-0" 2>/dev/null || true
    for _ in $(seq 20); do pgrep -f "kwin_wayland --virtual.*ob-headless-0" >/dev/null || break; sleep 0.3; done; rm -f "$PSOCKF"
    echo stopped
    ;;
*) sed -n 2,13p "$0"; exit 2 ;;
esac
