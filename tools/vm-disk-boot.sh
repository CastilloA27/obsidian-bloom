#!/usr/bin/env bash
# Install an image to a virtual disk and boot it the way a PC does: UEFI -> bootloader -> initramfs -> ostree root.
# tools/vm-test.sh boots the container directly and skips that path, so run this one whenever the initramfs, the
# boot splash or the kernel arguments change. Never touches a real disk.
#   tools/vm-disk-boot.sh <image>      results in ~/.cache/ob-vm-disk/ (frames of the boot screen, journal, console)
set -uo pipefail
IMG=${1:?usage: vm-disk-boot.sh <image>}
OUT=$HOME/.cache/ob-vm-disk; rm -rf "$OUT/layer" "$OUT/frames"; mkdir -p "$OUT/layer" "$OUT/frames"
DISK=$OUT/disk.raw; SOCK=$OUT/qmp.sock; rm -f "$DISK" "$SOCK" "$OUT/key" "$OUT/key.pub"
fails=0; ok() { echo "ok    $1"; }; bad() { echo "FAIL  $1"; fails=$((fails + 1)); }

ssh-keygen -q -t ed25519 -N '' -f "$OUT/key"; cp "$OUT/key.pub" "$OUT/layer/"
cat >"$OUT/layer/Containerfile" <<L
FROM $IMG
COPY key.pub /etc/ssh/ob-vm.keys
RUN chmod 644 /etc/ssh/ob-vm.keys && printf 'AuthorizedKeysFile .ssh/authorized_keys /etc/ssh/ob-vm.keys\\nPermitRootLogin prohibit-password\\n' >/etc/ssh/sshd_config.d/00-ob-vm.conf && systemctl enable sshd.service
# The installer runs inside this same image without a populated /var: give it /root, or it can't be reached.
RUN printf '[Unit]\\nDefaultDependencies=no\\nBefore=systemd-tmpfiles-setup.service\\nAfter=local-fs.target\\n[Service]\\nType=oneshot\\nExecStart=/usr/bin/mkdir -p -m 700 /var/roothome\\n[Install]\\nWantedBy=sysinit.target\\n' >/usr/lib/systemd/system/ob-vm-root.service && systemctl enable ob-vm-root.service && systemctl mask greenboot-healthcheck.service bazzite-hardware-setup.service
L
podman rmi -f localhost/ob-vm-disk >/dev/null 2>&1   # the last run's test layer; otherwise every run leaves 14 GB of dangling image
podman build -q -t localhost/ob-vm-disk "$OUT/layer" >/dev/null || { echo "could not build the test layer"; exit 1; }
echo "installing to a virtual disk..."
bcvk to-disk --filesystem btrfs --disk-size 45G --memory 6G --vcpus 6 --karg rhgb --karg quiet --karg console=tty0 \
  localhost/ob-vm-disk "$DISK" >"$OUT/install.log" 2>&1 && ok "installs to a disk" || { bad "installs to a disk"; tail -15 "$OUT/install.log"; exit 1; }

cp /usr/share/edk2/ovmf/OVMF_VARS.fd "$OUT/vars.fd"
qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp 6 -m 6G -display none -vga virtio \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/ovmf/OVMF_CODE.fd -drive if=pflash,format=raw,file="$OUT/vars.fd" \
  -drive file="$DISK",format=raw,if=virtio,cache=unsafe -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:22522-:22 \
  -serial file:"$OUT/console.log" -qmp unix:"$SOCK",server,nowait 2>"$OUT/qemu.log" &
Q=$!; trap 'kill $Q 2>/dev/null; wait $Q 2>/dev/null; rm -f "$DISK"' EXIT
python3 - "$SOCK" "$OUT/frames" <<'P' &
import json, socket, sys, time
for _ in range(50):
    try:
        s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); break
    except OSError: time.sleep(.1)
f = s.makefile("rw")
def cmd(c, **a):
    f.write(json.dumps({"execute": c, "arguments": a}) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r or "error" in r: return r
f.readline(); cmd("qmp_capabilities"); t0 = time.time()
while time.time() - t0 < 90:
    cmd("screendump", filename=f"{sys.argv[2]}/{int((time.time()-t0)*10):04d}.png", format="png"); time.sleep(.4)
P
vm() { timeout 20 ssh -n -p 22522 -i "$OUT/key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 root@127.0.0.1 "$@"; }
up=0; for _ in $(seq 60); do vm true 2>/dev/null && { up=1; break; }; sleep 3; done
[ $up = 1 ] && ok "boots from the disk" || { bad "boots from the disk"; tail -20 "$OUT/console.log"; exit 1; }
for _ in $(seq 30); do vm systemctl is-active graphical.target 2>/dev/null | grep -qx active && break; sleep 3; done
[ "$(vm systemctl is-active graphical.target)" = active ] && ok "reaches the login screen target" || bad "reaches the login screen target"
vm 'grep -q "ostree=" /proc/cmdline && [ -e /run/ostree-booted ]' && ok "real ostree boot" || bad "real ostree boot"
vm 'bootc status 2>/dev/null | head -5; plymouth-set-default-theme; cat /proc/cmdline; systemd-analyze; systemctl --failed --no-legend' | tee "$OUT/state.txt"
vm 'journalctl -b --no-pager -o short-monotonic' >"$OUT/journal.txt"
grep -iE "plymouth|dracut.*(error|fail)" "$OUT/journal.txt" | head -20
wait %2 2>/dev/null
if grep -qx obsidian-bloom "$OUT/state.txt"; then   # the splash must really draw, not leave a black screen
  n=$("$(dirname "$0")/count-splash-frames.sh" "$OUT/frames")
  [ "$n" -ge 5 ] && ok "boot splash plays ($n different frames)" || bad "boot splash plays ($n different frames)"
fi
echo; [ $fails = 0 ] && echo "DISK BOOT PASSED: $IMG" || echo "DISK BOOT FAILED ($fails): $IMG"
exit $((fails > 0))
