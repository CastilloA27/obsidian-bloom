#!/bin/bash
# race-test.sh [shim.so]: hammer icon lookups on the main thread while images load icons on the other one.
# Off-screen, own process, touches nothing. Without the shim Quickshell crashes within seconds.
set -u
D=$(mktemp -d); trap 'rm -rf "${D:?}"' EXIT
names=$(find /usr/share/icons/Papirus/48x48/apps -name '*.svg' -printf '%f\n' | sed 's/\.svg$//' | sort | awk 'NR % 5 == 0' | head -1500 | jq -R . | jq -cs .)
cat >"$D/shell.qml" <<Q
import QtQuick
import Quickshell
ShellRoot {
    id: r
    property var names: $names
    property int round: 0
    property double t0: Date.now()
    property Item images: Item {
        Repeater { model: 300; Image { required property int index; asynchronous: true; cache: false; sourceSize.width: 40 + r.round % 7
            source: "image://icon/" + r.names[(index + r.round * 300) % r.names.length] } }
    }
    Timer { interval: 5; running: true; repeat: true; onTriggered: {
        r.round++;
        for (let i = 0; i < 400; i++) Quickshell.iconPath(r.names[(i * 7 + r.round * 13) % r.names.length], true);
        if (r.round >= 400 || (r.round > 3 && Date.now() - r.t0 > 20000)) { console.warn("race test done,", r.round, "rounds"); Qt.quit(); }
    } }
}
Q
mkdir -p "$D/config/qt6ct"; printf '[Appearance]\nicon_theme=Papirus-Dark\nstyle=Breeze\n' >"$D/config/qt6ct/qt6ct.conf"
timeout 90 env -u WAYLAND_DISPLAY XDG_CONFIG_HOME="$D/config" QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME=qt6ct XDG_CURRENT_DESKTOP=Hyprland QS_DISABLE_CRASH_HANDLER=1 \
    ${1:+LD_PRELOAD="$1"} qs -p "$D" >"$D/log" 2>&1
rc=$?
grep -q "race test done" "$D/log" && [ $rc = 0 ] && { grep -o "race test done.*" "$D/log"; exit 0; }
echo "failed (exit $rc)"; tail -3 "$D/log"; exit 1
