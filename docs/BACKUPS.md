# Backups (prep only: nothing here has been run)

Two layers, both for `/home` (your files and settings). The system itself doesn't need backing up:
it's the image, and the previous deployment is always one boot-menu entry away.

| Layer | What it protects against | Where it lives | Status |
|---|---|---|---|
| **Snapshots** (snapper on btrfs) | "I deleted/overwrote a file", a bad config change | Same NVMe (instant, tiny) | Commands below, needs your password |
| **Pika Backup** (Flatpak, comes with the app set) | NVMe dies, theft, ransomware | The future ext4 Linux partition on the HDD (not created yet), or a USB drive | Installed at first Obsidian Bloom login; pick the target when the HDD partition exists |

## 1. Snapshots of /home (run once, needs sudo)

`/home` is its own btrfs subvolume (`/dev/nvme0n1p3[/home]`), and snapper + Btrfs Assistant are already in Bazzite.

```bash
sudo snapper -c home create-config /var/home
# Keep: hourly for 2 days, daily for 7 days, weekly for 4 weeks; nothing older
sudo snapper -c home set-config TIMELINE_CREATE=yes TIMELINE_CLEANUP=yes \
    TIMELINE_LIMIT_HOURLY=48 TIMELINE_LIMIT_DAILY=7 TIMELINE_LIMIT_WEEKLY=4 \
    TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_YEARLY=0 ALLOW_USERS=<user> SYNC_ACL=yes
sudo systemctl enable --now snapper-timeline.timer snapper-cleanup.timer
snapper -c home list        # should show the first snapshot within the hour
```

Exclude the big, re-downloadable stuff so snapshots stay small (each becomes its own subvolume, which
snapper doesn't snapshot). Do it **before** those folders fill up, with Steam and Heroic closed:

```bash
# Only for folders that are empty or can be re-downloaded; this moves nothing.
for d in ~/.local/share/Steam/steamapps/common ~/Games/Heroic ~/.cache; do
  [ -d "$d" ] && [ -z "$(ls -A "$d")" ] && rmdir "$d" && btrfs subvolume create "$d"
done
```
(`~/Games/Heroic` already holds Fortnite, so it's skipped by the empty check. Converting it means moving
Fortnite out and back; tell Claude if you want that.)

**Restore a file:** Btrfs Assistant → Snapper → home → pick a snapshot → browse, or
`ls /var/home/.snapshots/<n>/snapshot/<user>/...` and copy the file back.

**Undo:** `sudo snapper -c home delete-config` (deletes the snapshots, never your files).

## 2. Pika Backup (off-drive copies)

Waits for the HDD's ext4 Linux partition (HDD plan, step 4b). When it exists:
Pika Backup → *Set Up Backup* → *Location on Disk* → the ext4 partition → include Home,
exclude `~/.local/share/Steam/steamapps`, `~/Games`, `~/.cache`, `~/Videos/Clips`. Schedule: daily.
Pika encrypts (borg); keep the password in KWallet **and** written down somewhere off the PC.
