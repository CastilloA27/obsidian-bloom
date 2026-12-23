#!/usr/bin/bash
# Boot an Obsidian Bloom image in a throwaway VM and check that login and the desktop work.
# Usage: vm-test.sh [image] [--keep] [--overlay]
#   image   default ghcr.io/castilloa27/obsidian-bloom:testing (pulled if newer)
#   --overlay  put this checkout's system_files on top of the image (test files before CI builds them)
#   --keep  leave the VM running (stop it with: podman stop obvm)
# Results and screenshots: ~/.cache/ob-vm/. Nothing on this PC changes; the VM has no NVIDIA GPU,
# one virtual screen and software rendering, so speed, VRR and games can't be judged here.
set -uo pipefail
export PATH=$PATH:/home/linuxbrew/.linuxbrew/bin
IMG=ghcr.io/castilloa27/obsidian-bloom:testing KEEP=0 OVERLAY=
for a in "$@"; do case $a in --keep) KEEP=1 ;; --overlay) OVERLAY='COPY files/ /' ;; *) IMG=$a ;; esac; done
OUT=~/.cache/ob-vm; rm -rf "$OUT/log" "$OUT/shots"; mkdir -p "$OUT/log" "$OUT/shots" "$OUT/layer"
fails=0
ok() { echo "PASS  $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { local n=$1; shift; if "$@" >/dev/null 2>&1; then ok "$n"; else bad "$n"; fi; }

# (Quickshell resolves every path over and over at start; on the VM's shared filesystem that takes
# minutes, so its files are copied to RAM.)
# Test-only layer: sshd (off in Bazzite) with a throwaway key, a user, autologin into the session, and the /var folders a real install has.
[ -f "$OUT/key" ] || ssh-keygen -q -t ed25519 -N '' -C obvm -f "$OUT/key"
cp "$OUT/key.pub" "$OUT/layer/key.pub"
mkdir -p "$OUT/layer/files"; [ -z "$OVERLAY" ] || rsync -a --delete "$(dirname "$0")/../system_files/" "$OUT/layer/files/"
cat >"$OUT/layer/Containerfile" <<L
FROM $IMG
$OVERLAY
COPY key.pub /etc/ssh/ob-vm.keys
RUN chmod 644 /etc/ssh/ob-vm.keys && printf 'AuthorizedKeysFile /etc/ssh/ob-vm.keys\\nPermitRootLogin prohibit-password\\n' >/etc/ssh/sshd_config.d/00-ob-vm.conf && systemctl enable sshd.service
RUN useradd -M -u 1000 -d /var/home/tester -s /usr/bin/bash tester && echo tester:bloom | chpasswd && \\
    mkdir -p /etc/plasmalogin.conf.d && \\
    printf '[Autologin]\nUser=tester\nSession=obsidian-bloom\n' >/etc/plasmalogin.conf.d/99-vm.conf && \\
    printf '[Unit]\nDefaultDependencies=no\nBefore=systemd-tmpfiles-setup.service\nAfter=local-fs.target\n[Service]\nType=oneshot\nExecStart=/usr/bin/mount -o remount,size=5G /run\nExecStart=/usr/bin/mkdir -p -m 700 /var/roothome\nExecStart=/usr/bin/mkdir -p /var/home /var/srv /var/mnt /var/opt\nExecStart=/usr/bin/cp -rT /etc/skel /var/home/tester\nExecStart=/usr/bin/chown -R 1000:1000 /var/home/tester\nExecStart=/usr/bin/chmod 700 /var/home/tester\nExecStart=/usr/bin/cp -a /usr/share/quickshell /run/ob-qs\nExecStart=/usr/bin/mount --bind /run/ob-qs /usr/share/quickshell\n[Install]\nWantedBy=sysinit.target\n' >/usr/lib/systemd/system/ob-vm-dirs.service && \\
    systemctl enable ob-vm-dirs.service && \\
    systemctl --global mask obsidian-bloom-flatpaks.service && \\
    printf '#!/bin/sh\\n' >/usr/bin/bazzite-steam && rm -f /etc/xdg/autostart/*steam* && \\
    systemctl mask greenboot-healthcheck.service bazzite-hardware-setup.service
L
podman rmi -f localhost/ob-vm >/dev/null 2>&1   # the last run's test layer; otherwise every run leaves 14 GB of dangling image
podman build -q --pull=newer -t localhost/ob-vm "$OUT/layer" >/dev/null || { echo "could not build the test layer"; exit 1; }

podman stop -t 3 obvm >/dev/null 2>&1
bcvk ephemeral run -d --rm -K --name obvm --memory 8G --vcpus 6 --log-dir=journal,console="$OUT/log" localhost/ob-vm >/dev/null || exit 1
[ $KEEP = 1 ] || trap 'podman stop -t 3 obvm >/dev/null 2>&1' EXIT

podman exec -i obvm sh -c 'umask 077; cat >/run/ob-key' <"$OUT/key"
as() { timeout "${T:-40}" podman exec -i obvm ssh -p 2222 -i /run/ob-key -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 "$@"; }
vm() { as root@127.0.0.1 "$@" </dev/null; }
# Run a script (stdin) as the logged-in test user, inside the session's environment.
user() {
  { cat <<'E'
export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t $XDG_RUNTIME_DIR/hypr 2>/dev/null | head -1)
export WAYLAND_DISPLAY=$(ls $XDG_RUNTIME_DIR | grep -m1 -E '^wayland-[0-9]+$') QT_QPA_PLATFORM=wayland
E
    cat; } | as tester@127.0.0.1 bash -s
}

up=0
for _ in $(seq 40); do T=10 vm true >/dev/null 2>&1 && { up=1; break; }; sleep 3; done
[ $up = 1 ] && ok "boots and answers" || { bad "boots and answers"; echo "see $OUT/log"; exit 1; }
for _ in $(seq 40); do echo 'hyprctl version && hyprctl layers | grep -q ob:bulge' | user >/dev/null 2>&1 && break; sleep 3; done
sleep 15
source "$(dirname "$0")/vm-checks.sh"
echo; [ $fails = 0 ] && echo "VM TEST PASSED: $IMG" || echo "VM TEST FAILED ($fails): $IMG"
exit $((fails > 0))
