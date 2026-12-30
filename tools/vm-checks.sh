# Checks for vm-test.sh (sourced; uses its vm/user/ok/bad helpers). Input goes through a virtual
# keyboard and mouse, so keybinds and focus are tested the way a person uses them.
as root@127.0.0.1 'cat >/run/vm-input.py' <"${HERE:-$(dirname "$0")}/vm-input.py"
vm 'systemd-run -q --unit=ob-vm-input python3 /run/vm-input.py'; sleep 6
input() { vm "echo '$*' >/run/ob-input"; sleep "${W:-2.5}"; }
q() { user <<<"$1" 2>/dev/null; }
shot() { q 'rm -f /tmp/shot.png; grim /tmp/shot.png'; as tester@127.0.0.1 cat /tmp/shot.png </dev/null >"$OUT/shots/$1.png"; }
# want NAME SCRIPT EXPECTED: poll up to 15 s until the script prints EXPECTED
want() {
  local got; for _ in 1 2 3 4 5; do got=$(q "$2"); [ "$got" = "$3" ] && { ok "$1"; return; }; sleep 3; done
  bad "$1 (wanted '$3', got '${got:0:160}')"
}
layer() { echo "hyprctl layers | grep -qE 'namespace: ($1)' && echo yes || echo no"; }
ACTIVE='hyprctl activewindow -j | jq -r .class'
shot 01-login
want "Hyprland config has no errors" 'hyprctl configerrors | tr -d "[:space:]"' ""
want "3 plugins loaded" 'hyprctl plugin list | grep -c "^Plugin"' 3
want "bar, dock and bulge are up" 'for n in quickshell dms:dock ob:bulge; do hyprctl layers | grep -q "namespace: $n" && printf y; done' yyy
# D-Bus starts before Hyprland, as Instant Replay's recorder and remote shells do: one Vulkan program without this
# setting empties NVIDIA's shared shader folder once a big game's part is over 1 GB.
want "background services keep big shader caches" 'tr "\0" "\n" </proc/$(systemctl --user show -p MainPID --value dbus-broker)/environ | grep -c "^__GL_SHADER_DISK_CACHE_S"' 2

q 'for a in $(hyprctl clients -j | jq -r ".[].address"); do hyprctl dispatch "hl.dsp.window.close({window=\"address:$a\"})"; done' >/dev/null; sleep 3
W=6 input key super+return
want "Super+Return opens a focused terminal" "$ACTIVE" kitty
input type touch /tmp/typed-ok; input key return
want "typing reaches the window" 'ls /tmp/typed-ok' /tmp/typed-ok
SIZE='hyprctl activewindow -j | jq -r ".size[0]"'
W0=$(q "$SIZE")
input key super+up;   shot 02-maximized
want "Super+Up maximizes" "[ \$($SIZE) -gt 1200 ] && echo big" big
input key super+up
want "Super+Up again restores" "$SIZE" "$W0"
input key super+left; shot 03-snapped-left
want "Super+Left snaps to half" "s=\$($SIZE); [ \$s -gt 560 ] && [ \$s -lt 660 ] && echo half" half
want "its title bar stays below the top bar" 'hyprctl -j monitors | jq ".[0].reserved[1]" >/tmp/r; y=$(hyprctl activewindow -j | jq ".at[1]"); [ $((y - 30)) -ge $(cat /tmp/r) ] && echo clear' clear
input key super+down; input key super+down; shot 04-minimized
want "Super+Down restores, then minimizes" "$ACTIVE" null
input key alt+tab
want "Alt+Tab brings a lone minimized window back" "$ACTIVE" kitty
[ "$(q "$ACTIVE")" = kitty ] || W=6 input key super+return  # keep the later checks meaningful

# the same snap with the mouse: drag the title bar to the left screen edge
G=$(q 'hyprctl activewindow -j | jq -r "[.at[0]+.size[0]/2, .at[1]-15] | map(floor|tostring) | join(\" \")"')
SCR=$(q 'hyprctl monitors -j | jq -r ".[0] | \"\(.width) \(.height)\""')
W=4 input drag $G 1 $((${SCR#* } / 2)) $SCR; shot 04b-drag-snapped
want "dragging the title bar to the edge snaps to half" "s=\$($SIZE); [ \$s -gt 560 ] && [ \$s -lt 660 ] && echo half" half
want "its title bar stays below the top bar too" 'y=$(hyprctl activewindow -j | jq ".at[1]"); [ $((y - 30)) -ge $(cat /tmp/r) ] && echo clear' clear

toggles() { # name, keys, layer pattern
  W=4 input key "$2"; shot "$4"; want "$1 opens" "$(layer "$3")" yes
  W=3 input key esc;              want "$1 closes" "$(layer "$3")" no
}
toggles "launcher (Super+Space)" super+space 'dms:(spotlight|launcher)[a-z:-]*' 05-launcher
toggles "control center (Super+A)" super+a 'dms:control-center' 06-control-center
toggles "clipboard (Super+V)" super+v 'dms:dankisland:dismiss' 07-clipboard
toggles "power menu (Super+X)" super+x 'dms:dankisland:dismiss' 08-power-menu
input type rm /tmp/typed-ok; input key return
want "typing still works after the popups" '[ -e /tmp/typed-ok ] && echo there || echo gone' gone

# an open KDE app follows day/night (average brightness of the lower right of Dolphin's file view)
W=8 input key super+e
want "Super+E opens Dolphin" "$ACTIVE" org.kde.dolphin
LIGHT='g=$(hyprctl activewindow -j | jq -r "\"\(.at[0]+.size[0]-160),\(.at[1]+.size[1]-160) 100x100\""); grim -g "$g" -t ppm - | python3 -c "import sys; d=sys.stdin.buffer.read()[-30000:]; print(\"light\" if sum(d)/len(d) > 128 else \"dark\")"'
input move $(q 'hyprctl activewindow -j | jq -r "[.at[0]+.size[0]-250, .at[1]+100] | map(floor|tostring) | join(\" \")"') $SCR; shot 08b-dolphin-hover
want "Dolphin is dark at night" "$LIGHT" dark
W=8 input key super+shift+d; shot 09-day
want "the open Dolphin turns light with the day" "$LIGHT" light
TITLE='g=$(hyprctl activewindow -j | jq -r "\"\(.at[0]+14),\(.at[1]-24) 100x18\""); grim -g "$g" -t ppm - | python3 -c "import sys; d=sys.stdin.buffer.read()[-5400:]; print(\"readable\" if min(d) < 110 else \"blank\")"'
want "window title readable in day mode" "$TITLE" readable
want "Super+Shift+D switches to day" 'cat ~/.local/state/obsidian-bloom/mode' day
W=8 input key super+shift+d
want "and back to night" 'cat ~/.local/state/obsidian-bloom/mode' night
want "GTK theme file readable inside Flatpaks" 'f=~/.config/gtk-4.0/obsidian-bloom.css; [ -f $f ] && [ ! -L $f ] && echo real || echo link' real
want "WirePlumber running" 'systemctl --user is-active wireplumber' active
N=$(q 'hyprctl clients -j | jq length'); input key super+w
want "Super+W closes the window" "hyprctl clients -j | jq length" "$((N - 1))"

# Two monitors: with a window on the second screen, a popup opened and closed while the pointer rests on the main
# screen's dock must leave the keyboard with that window (it used to look active and ignore every key)
q 'hyprctl output create headless OB-2' >/dev/null; sleep 6
want "a second monitor comes up with its own dock" 'hyprctl layers -j | jq "[.[\"OB-2\"].levels[][]|select(.namespace==\"dms:dock\")]|length"' 1
q "hyprctl dispatch 'hl.dsp.focus({ monitor = \"OB-2\" })'" >/dev/null; W=6 input key super+return
want "a terminal opens on the second monitor" 'M=$(hyprctl monitors -j | jq ".[]|select(.name==\"OB-2\").id"); hyprctl activewindow -j | jq -r "\"\(.class) \(.monitor==$M)\""' "kitty true"
# "x y W H" for the virtual pointer, which spans all monitors: $1/$2 are jq expressions in global coordinates
at() { q "hyprctl monitors -j | jq -r --argjson w \"\$(hyprctl activewindow -j)\" 'map(.width/=.scale|.height/=.scale)|(map(.x)|min) as \$l | (map(.y)|min) as \$t | (.[]|select(.name!=\"OB-2\")) as \$m | [$1-\$l, $2-\$t, (map(.x+.width)|max)-\$l, (map(.y+.height)|max)-\$t] | map(floor|tostring) | join(\" \")'"; }
MID=$(at '$w.at[0]+$w.size[0]/2' '$w.at[1]+$w.size[1]/2'); DOCK=$(at '$m.x+500' '$m.y+$m.height-10')
input click $MID; input move $DOCK; W=3 input key super+space; shot 09b-two-monitors; W=3 input key esc
input type touch /tmp/kept; input key return
want "keyboard returns when a popup on the other monitor closes" 'ls /tmp/kept' /tmp/kept
input click $MID; input type touch /tmp/clicked; input key return
want "clicking the active window gives it the keyboard" 'ls /tmp/clicked' /tmp/clicked
input click $MID; input key super+w
# Where windows open: 70% x 75% of the screen the mouse is on, whatever the app asks for, the same after it was closed
# at another size; a dialog opens over its app even while the other screen has the focus
as tester@127.0.0.1 'cat >/tmp/place.py' <"${HERE:-$(dirname "$0")}/vm-place-probe.py"
place() { q "hyprctl dispatch 'hl.dsp.focus({ monitor = \"$1\" })'; GDK_BACKEND=wayland setsid -f python3 /tmp/place.py $2 >/dev/null 2>&1; sleep 2" >/dev/null; }
NORMAL='hyprctl monitors -j | jq -r --argjson w "$(hyprctl clients -j | jq ".[]|select(.title==\"ob-place\")")" ".[]|select(.id==\$w.monitor)|\"\(.name) \((\$w.size[0]/(.width/.scale)*100|round)-70|fabs<=1) \((\$w.size[1]/((.height/.scale)-.reserved[1]-.reserved[3])*100|round)-71|fabs<=5)\""'
place OB-2 "ob-place 200 150"
want "an app opens at the normal size on the screen in use" "$NORMAL" "OB-2 true true"
q "hyprctl dispatch 'hl.dsp.window.resize({ x = 400, y = 200 })'; sleep 1; pkill -f /tmp/place.py; sleep 1" >/dev/null
place OB-2 "ob-place 200 150"
want "closed small, it opens at the normal size again" "$NORMAL" "OB-2 true true"
q 'pkill -f /tmp/place.py; sleep 1' >/dev/null
place OB-2 "ob-place 700 500 dialog"
q 'M=$(hyprctl monitors -j | jq -r ".[]|select(.name!=\"OB-2\").name"); hyprctl dispatch "hl.dsp.focus({ monitor = \"$M\" })"; sleep 3' >/dev/null
want "a dialog opens over its app, not on the other screen" 'hyprctl clients -j | jq -c "[.[]|select(.title|startswith(\"ob-place\"))|[.monitor,(.at[0]+.size[0]/2|round),(.at[1]+.size[1]/2|round)]]|length==2 and .[0][0]==.[1][0] and ((.[0][1]-.[1][1])|fabs)<=2 and ((.[0][2]-.[1][2])|fabs)<=2"' true
q 'pkill -f /tmp/place.py; sleep 1' >/dev/null
q 'hyprctl output remove OB-2' >/dev/null; sleep 4

# A game (an X11 window with a Steam class, like Proton's): marked as a game so VRR and direct scanout can act on it,
# full refresh rate and Game Mode while full screen, everything back afterwards
as tester@127.0.0.1 'cat >/tmp/game.py' <"${HERE:-$(dirname "$0")}/vm-fake-game.py"
RATE='hyprctl monitors -j | jq ".[0].refreshRate | round"'
MAX=$(q "$RATE"); q 'M=$(hyprctl monitors -j | jq -r ".[0]|\"\(.width)x\(.height)\""); hyprctl eval "hl.monitor({output=\"\",mode=\"$M@60\",position=\"0x0\",scale=1})"' >/dev/null; sleep 3
LOW=$(q "$RATE")
q 'GDK_BACKEND=x11 DISPLAY=:0 setsid -f python3 /tmp/game.py steam_app_42 >/dev/null 2>&1' >/dev/null; sleep 5
want "a full-screen game is marked as a game" 'hyprctl clients -j | jq -r ".[]|select(.class==\"steam_app_42\")|\"\(.fullscreen) \(.contentType)\""' "2 game"
want "Game Mode turns on with it" 'cat ~/.local/state/obsidian-bloom/gamemode' on
want "the monitor runs at full rate during the game" "$RATE" "$MAX"
# Tearing breaks games in HDR, so with VRR on a game's window doesn't tear; Fortnite's does, and so does one set to "on"
TEAR='hyprctl getprop "address:$(hyprctl clients -j | jq -r ".[]|select(.class|test(\"steam_app_42|fortnite\"))|.address")" immediate | grep -oE "true|false|0|1" | sed "s/true/1/;s/false/0/"'
want "a game doesn't tear with VRR on" "$TEAR" 0
q 'pkill -f /tmp/game.py' >/dev/null; sleep 2
q 'GDK_BACKEND=x11 DISPLAY=:0 setsid -f python3 /tmp/game.py fortniteclient-win64-shipping.exe >/dev/null 2>&1; sleep 5' >/dev/null
want "Fortnite still may" "$TEAR" 1
q 'pkill -f /tmp/game.py' >/dev/null; sleep 2
q '/usr/libexec/obsidian-bloom/game-profile set steam_app_42 tearing on; GDK_BACKEND=x11 DISPLAY=:0 setsid -f python3 /tmp/game.py steam_app_42 >/dev/null 2>&1; sleep 5' >/dev/null
want "a game switched to tearing does" "$TEAR" 1
q '/usr/libexec/obsidian-bloom/game-profile reset steam_app_42' >/dev/null
q 'pkill -f /tmp/game.py' >/dev/null
want "Game Mode turns off after it" 'cat ~/.local/state/obsidian-bloom/gamemode' off
want "the refresh rate goes back" "$RATE" "$LOW"
q 'hyprctl reload' >/dev/null; sleep 4

# Animation packs: a switch is remembered, survives a reload, and goes back
q 'hyprctl eval "OB.set_motion(\"silk\")"; sleep 1; hyprctl reload' >/dev/null; sleep 3
want "an animation pack sticks after a reload" 'cat ~/.local/state/obsidian-bloom/motion; jq -r .id ~/.local/state/obsidian-bloom/motion-pack.json' $'silk\nsilk'
q 'hyprctl eval "OB.set_motion(\"bloom\")"' >/dev/null

# Focus timer: brings Study Mode and Do Not Disturb, survives a config reload, puts both back at the end
SM='cat ~/.local/state/obsidian-bloom/studymode; dms ipc call notifications getDoNotDisturb; jq -r .state ~/.local/state/obsidian-bloom/focus.json'
q 'dms ipc call notifications disableDoNotDisturb; hyprctl eval "OB.focus_start(0.8)"' >/dev/null; sleep 3
want "the focus timer turns Study Mode on" "$SM" $'on\ntrue\nrunning'
q 'hyprctl reload' >/dev/null; sleep 3
want "a reload keeps the countdown" "$SM" $'on\ntrue\nrunning'
sleep 40
want "the end turns Study Mode off again" "${SM%;*}" $'off\nfalse'
sleep 8
want "the timer goes back to idle" 'jq -r .state ~/.local/state/obsidian-bloom/focus.json' idle
q 'hyprctl eval "for i = 1, 5 do OB.set_study_mode(true) OB.set_study_mode(false) end"; sleep 4' >/dev/null
want "switching Study Mode quickly doesn't leave Do Not Disturb on" "${SM%;*}" $'off\nfalse'
# The college tracker runs the timer by writing a request file; sprints of 5 min or more are logged for it to import
RQ='D=~/.local/state/obsidian-bloom; printf "{\"id\":\"%s\",\"at\":%s,%s}"'
q "$RQ vm1 \$(date +%s%3N) '\"cmd\":\"start\",\"minutes\":25,\"rest\":5' > \$D/focus-request.json" >/dev/null; sleep 2
want "the tracker can start the timer" 'jq -c "[.state,.total,.rest]" ~/.local/state/obsidian-bloom/focus.json' '["running",1500,300]'
q "hyprctl eval 'OB._t = os.time; os.time = function(x) return x and OB._t(x) or OB._t() + 720 end'" >/dev/null
q "$RQ vm2 \$(date +%s%3N) '\"cmd\":\"stop\"' > \$D/focus-request.json" >/dev/null; sleep 2
want "a sprint stopped after 12 min is logged once" 'jq -c "[.k,.m]" ~/.local/state/obsidian-bloom/focus-log.jsonl' '["sprint",12]'
q "hyprctl eval 'os.time = OB._t'" >/dev/null

# A click without moving the mouse, right after minimizing the window under it, belongs to the window now visible there
as tester@127.0.0.1 'cat >/tmp/probe.py' <"${HERE:-$(dirname "$0")}/vm-click-probe.py"
q 'for w in "back 900 560" "front 500 360"; do GDK_BACKEND=wayland setsid -f python3 /tmp/probe.py $w >/dev/null 2>&1; sleep 4; done' >/dev/null
want "two test windows are open" 'hyprctl activewindow -j | jq -r .title' front
input move $(q 'hyprctl activewindow -j | jq -r "[.at[0]+.size[0]/2, .at[1]+.size[1]/2] | map(floor|tostring) | join(\" \")"') $SCR
input click; input key super+down
want "Super+Down minimizes the front one" 'hyprctl clients -j | jq -r ".[]|select(.title==\"front\").workspace.name"' special:minimized
input click
want "a click after minimizing reaches the visible window" 'uniq /tmp/clicks | tr "\n" ","' 'front click,back click,'
q 'pkill -f /tmp/probe.py' >/dev/null; sleep 2

W=5 input key super+l; shot 10-locked
want "Super+L locks" 'dms ipc call lock isLocked' true
input type bloom; W=5 input key return
want "typing the password unlocks" 'dms ipc call lock isLocked' false
c=$(vm 'coredumpctl list --no-pager --no-legend 2>/dev/null'); [ -z "$c" ] && ok "no core dumps" || bad "core dumps: $c"
vm 'journalctl -b --no-pager -o short-precise' >"$OUT/journal.txt"
