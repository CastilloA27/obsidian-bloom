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
TITLE='g=$(hyprctl activewindow -j | jq -r "\"\(.at[0]+14),\(.at[1]-24) 100x18\""); grim -g "$g" -t ppm - | python3 -c "import sys; d=sys.stdin.buffer.read()[-5400:]; print(\"readable\" if max(d)-min(d) > 100 else \"blank\")"'
want "window title readable in day mode" "$TITLE" readable
want "Super+Shift+D switches to day" 'cat ~/.local/state/obsidian-bloom/mode' day
W=8 input key super+shift+d
want "and back to night" 'cat ~/.local/state/obsidian-bloom/mode' night
want "GTK theme file readable inside Flatpaks" 'f=~/.config/gtk-4.0/obsidian-bloom.css; [ -f $f ] && [ ! -L $f ] && echo real || echo link' real
want "WirePlumber running" 'systemctl --user is-active wireplumber' active
N=$(q 'hyprctl clients -j | jq length'); input key super+w
want "Super+W closes the window" "hyprctl clients -j | jq length" "$((N - 1))"

W=5 input key super+l; shot 10-locked
want "Super+L locks" 'dms ipc call lock isLocked' true
input type bloom; W=5 input key return
want "typing the password unlocks" 'dms ipc call lock isLocked' false
c=$(vm 'coredumpctl list --no-pager --no-legend 2>/dev/null'); [ -z "$c" ] && ok "no core dumps" || bad "core dumps: $c"
vm 'journalctl -b --no-pager -o short-precise' >"$OUT/journal.txt"
