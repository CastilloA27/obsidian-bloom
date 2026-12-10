# Obsidian Bloom: build progress

Unattended build started 2026-12-09 16:20 PST while Andrew was out. Newest status first in each section.

## Current status

Image v0 is building locally (Hyprland compiling). Done so far, all committed locally (not pushed yet; pushing triggers CI):

| Piece | Where | State |
|---|---|---|
| Motion prototype (spec phase 1) | `docs/prototype/motion.html`; open in a browser, press T for tuning | Ready for review |
| Image scaffold, Containerfile, CI, smoke test | repo root, `build_files/` | Building locally |
| Theme generator | `theme/tokens.json` -> `theme/generate.py` | Done (9 files: Hyprland, kitty, GTK, Qt, DMS x night/day) |
| Default Hyprland config | `system_files/usr/share/obsidian-bloom/hypr/hyprland.lua` | Written; verified on build |
| Lua glue | `.../hypr/glue.lua` | Written; verified on build |
| Wallpapers | `.../wallpapers/` | 2 placeholders (night/day); animated set is your pick |

## Decisions made before Andrew left

| Item | Decision |
|---|---|
| Repo | `CastilloA27/obsidian-bloom`, private |
| Image signing | cosign key pair; private key only as repo secret `SIGNING_SECRET`; `cosign.pub` committed |
| VM test | Skipped; container smoke tests instead |
| HDD btrfs-signature wipe | Deferred until Andrew is back |
| Daily CI schedule | Disabled (private repo: 2,000 free Actions minutes/month); builds run on push or manually |

## Pinned versions

See `build_files/versions.env`. Hyprland v0.57.2 stack built from upstream tags; every hypr* library pinned to a release on or before 2026-11-09. hyprbars from the hyprland-plugins commit hyprpm pins for 0.57.2. DMS 2.1.2 + Quickshell 0.3.2 from the avengemedia COPRs (disabled again inside the image).

## Log

| Time | Step | Result |
|---|---|---|
| 16:15 | Spec exported to `docs/SPEC.md`, 16 mockups + GIF + 2 diagram renders to `docs/mockups/` | Done |
| 16:17 | Repo created, signing key stored as secret | Done |
| 16:25 | Repo scaffold from ublue-os/image-template (Containerfile, CI, Justfile) | Done |
| 16:42 | Theme generator, Lua glue, helpers, placeholder wallpapers | Done |
| 16:35 | Motion prototype rendered and checked by screenshot | Done |
| 16:40 | Local build stage 1 (Hyprland from source): first try failed on Bazzite's Terra Mesa; fixed by pinning mesa -devel from terra-mesa to the base's exact version | Rebuilding |

## Needs Andrew's eyes

**HDD duplicate scan (step 4) finished: about 54 GB can be freed.** Nothing was deleted; the HDD is still mounted read-only. Proposed plan, one KEEP per duplicate group, preferring HQ > PORTHEON > C-Backup > AppData-Moved > Recycle Bin: `~/Desktop/dupe-plan.csv` (full list: `~/Desktop/dupe-report.csv`).

| Remove copies from | Kept copy in | GB |
|---|---|---|
| C-Backup | HQ | 29.3 |
| AppData-Moved | C-Backup | 10.9 |
| Recycle Bin | AppData-Moved | 5.2 |
| AppData-Moved | HQ | 3.2 |
| C-Backup (internal dupes) | C-Backup | 3.1 |
| HQ (internal dupes) | HQ | 1.3 |

Andrew confirmed (16:50): `AppData-Moved` is a backup, not live; plan stays as is. **Done 19:55 with Andrew's go:** 203,539 files (54.24 GB) moved, 0 skipped; HDD left unmounted afterwards (read-only remount needed a password). Log: `~/Desktop/dupe-quarantine-log.csv`. Remaining for Andrew: check things work, then delete the quarantine folder. Method used: remount read-write and **move** the REMOVE copies into `D:\_dupes-quarantine\` (same drive, instant, reversible), you check things still work, then delete that folder yourself.

## Hard stops (prepared, not run)

(none yet)
