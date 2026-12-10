> **Status 2026-12-10:** fixed in the image (pending real-hardware test): P0 1, 3, 4, 5, 6; P0 2 (weekly build on; package going public); P1 GTK/Qt theming, stray Hyprland session, mouse accel, cups-pk-helper, Game Mode, keyboard snapping + cheat sheet. Still open: screen recorder (GPU Screen Recorder Flatpak), office suite / Vesktop (Flatpaks from Bazaar), /home backups.

# Obsidian Bloom: daily-usability review (what to ADD)

Reviewed 2026-12-10 against the repo (`Containerfile`, `build_files/`, `system_files/`, `PROGRESS.md`, `docs/SPEC.md`), the local image `localhost/obsidian-bloom:dev` (read-only `podman run`), and read-only checks on the host. Legend for "Verified?": **V-repo** = seen in repo files, **V-image** = seen inside the built image, **V-host** = seen on this PC, **Unverified** = inferred, needs a real session to confirm.

## 1. Verdict

Obsidian Bloom is a solid **compositor and shell build**. It is **not yet a daily-driver OS session**. The hard parts are done well: a pinned Hyprland built from source, plugins built against the same headers, a smoke-tested and signed CI image, an untouched kernel, and the KDE fallback. Because the image is Bazzite, most daily features are already inside it: Bazaar, Flatpak, Steam, CUPS/hplip, firewalld, btrfs-assistant, KDE Connect, ibus. DMS 2.1.2 also covers more than people expect: polkit agent, clipboard history, screenshots, Bluetooth, VPN import, printer status, night light, idle/lock, and system updates via rpm-ostree/uupd/flatpak.

The gaps are in the **session plumbing between those pieces**:
- The session starts a systemd target that doesn't exist (`hyprland-session.target`). XDG autostart therefore never runs, so Steam-on-login, KDE Connect, KWallet unlock and xdg-user-dirs are all dead.
- GTK and Qt theming silently don't apply to the owner's account.
- Settings he changes in DMS (displays, window rules, cursor) are written to files the Obsidian config never loads.
- There is no Alt-Tab and no Print Screen key.
- The default idle policy never locks, never sleeps and never turns screens off.
- CI only rebuilds on push, so once he switches, he **stops getting Bazzite security and driver updates**.

None of these are hard to fix. Most are S-effort config changes. Until they're fixed, the honest comparison is: **Plasma on this same image is the better daily OS today, and Obsidian Bloom is the better-looking one.** Fix the P0 list below and it becomes competitive with Windows 11 for everything except anti-cheat games outside Fortnite, Game Pass, and accessibility.

## 2. Comparison

✅ works well / ⚠️ partial, needs setup or has caveats / ❌ missing or broken

| Area | Obsidian Bloom (as built) | Windows 11 | macOS | Stock Bazzite KDE / typical distro |
|---|---|---|---|---|
| **Setup and maintenance** | | | | |
| First login / onboarding | ⚠️ DMS welcome is skipped and OB defaults are seeded, but there's no tour, no keybind sheet, and the session list also shows a plain "Hyprland" entry that opens stock *tiling* Hyprland | ✅ OOBE | ✅ Setup Assistant | ✅ Bazzite portal + Plasma welcome |
| App install | ✅ Bazaar, Flatpak, brew, ujust are all inherited | ✅ Store / winget | ✅ App Store / brew | ✅ Bazaar / Discover |
| OS updates + rollback | ❌ CI has no schedule, so the image freezes at its last push. uupd will pull from a **private** ghcr package (needs auth). Rollback itself (bootc / boot menu) is ✅ | ⚠️ automatic, weak rollback | ✅ automatic, snapshot-based | ✅ uupd auto + rollback |
| Settings for a non-terminal user | ⚠️ DMS Settings is good, but display, window-rule and cursor changes don't persist (see P0). KDE System Settings is hidden outside Plasma | ✅ | ✅ | ✅ |
| **Files and desktop** | | | | |
| File manager (open-with, thumbnails, trash, NTFS) | ⚠️ Dolphin + kio-extras + ffmpegthumbs + ntfs-3g are present. Qt theme/icons are unconfigured (no qt6ct.conf). Open-with is probably OK because `applications.menu` exists (Unverified) | ✅ | ✅ | ✅ |
| Desktop icons | ⚠️ view and open only: no right-click, drag, rename, delete or multi-select | ✅ | ✅ | ✅ |
| Quick Look | ❌ none | ⚠️ PowerToys Peek | ✅ | ⚠️ none by default |
| Search (Spotlight-like) | ⚠️ DMS launcher finds apps and runs actions. File search needs dux-search, which isn't installed. Baloo indexer won't start (autostart broken, OnlyShowIn excludes Hyprland) | ✅ | ✅ | ✅ KRunner + Baloo |
| Screenshots | ⚠️ `dms screenshot` (region/window/output/scroll) exists but **no key is bound**. Spectacle is present | ✅ Win+Shift+S | ✅ | ✅ Spectacle |
| Screen recording / clips | ❌ no recorder: no OBS Flatpak, no gpu-screen-recorder, no wf-recorder | ✅ Game Bar | ✅ | ⚠️ Spectacle / OBS |
| Clipboard history | ✅ DMS clipboard on Super+V | ✅ Win+V | ❌ | ✅ Klipper |
| Notifications | ✅ DMS. Game Mode toggles DND blindly (can desync) | ✅ | ✅ | ✅ |
| Widgets | ⚠️ DMS desktop widgets (clock, etc.) | ⚠️ | ✅ | ✅ |
| **Hardware** | | | | |
| Audio output switching | ✅ DMS control center (pavucontrol absent) | ✅ | ✅ | ✅ |
| Bluetooth (DS controller, headphones) | ✅ DMS Bluetooth, bluez. Pairing agent Unverified | ✅ | ✅ | ✅ |
| Multi-monitor / refresh / VRR | ⚠️ Hard-coded DP-1/DP-2/HDMI-A-2 (all 3 connected on host; which port is the Acer is Unverified). VRR mode 3 (games only). DMS display changes not loaded | ✅ | ✅ | ✅ KScreen |
| HDR | ⚠️ `cm_auto_hdr=1`. Hyprland + NVIDIA HDR still has open bugs; his panels aren't real HDR anyway | ✅ | ✅ | ✅ Plasma is the most mature |
| Mouse (Viper V4 Pro DPI/RGB) | ⚠️ No accel profile set, so libinput adaptive accel applies. openrazer would need a kmod (**not allowed**, EAC) | ✅ Synapse | ⚠️ | ⚠️ same limits |
| Controller (DualSense) | ✅ Steam Input, ds-inhibit, steam-devices | ⚠️ needs DS4Windows/HidHide | ⚠️ | ✅ |
| Keyboard layouts / IME | ⚠️ `us` only. ibus is installed but not started in this session | ✅ | ✅ | ✅ |
| Printing / scanning | ⚠️ CUPS + hplip + driverless are present. DMS printer UI needs `cups-pk-helper` (missing). No scan app | ✅ | ✅ | ✅ print-manager |
| Network / VPN | ✅ DMS Wi-Fi + VPN import (WireGuard / OpenVPN). Tailscale widget exists | ✅ | ✅ | ✅ |
| **Session and security** | | | | |
| Power / sleep / lock / idle | ❌ DMS defaults: lock 0, suspend 0, monitor-off 0, `lockBeforeSuspend=false`. powerdevil doesn't run here | ✅ | ✅ | ✅ powerdevil |
| Polkit prompts | ✅ DMS polkit agent (KDE's agent is OnlyShowIn=KDE, so no clash). Runtime Unverified | ✅ UAC | ✅ | ✅ |
| Password store / Secret Service | ❌ KWallet is only started by `pam_kwallet_init` autostart, which never runs. There's no `org.freedesktop.secrets` activation, and the Hyprland portals.conf has no Secret backend. Chrome/Electron/VS Code will complain or store tokens in plaintext | ✅ Credential Manager | ✅ Keychain | ✅ KWallet |
| Portals (file chooser, screen share) | ⚠️ xdph + share picker for screencast, GTK for the file chooser. Discord/OBS sharing Unverified on NVIDIA | ✅ | ✅ | ✅ |
| Secure Boot / EAC | ✅ kernel + modules byte-identical (smoke test). ⚠️ switching to an unsigned-policy ref loses image signature verification | ✅ | n/a | ✅ |
| Firewall UI | ⚠️ firewalld runs. firewall-config is installed but there's no DMS toggle | ✅ | ✅ | ⚠️ |
| Backups | ❌ no snapper config for /home (V-host). No user backup app | ⚠️ File History / OneDrive | ✅ Time Machine | ⚠️ same as OB |
| Recovery if session breaks | ✅ Plasma session untouched + bootc rollback. ⚠️ shared ~/.config between sessions (see P1) | ⚠️ | ✅ | ✅ |
| Accessibility | ❌ Orca autostart is GNOME-only. No magnifier key, no high-contrast theme. Only DMS reduceMotion | ✅ | ✅ | ⚠️ good in Plasma |
| **Windows/mac parity** | | | | |
| Window snapping | ✅ snap-assist (drag). ❌ no Super+←/→ keyboard snap | ✅ | ⚠️ | ✅ |
| Alt-Tab | ❌ **not bound**. Only Super+Tab overview | ✅ | ✅ | ✅ |
| Keyboard cheat sheet | ⚠️ DMS supports cheatsheets (`dms ipc keybinds`). Not wired or bound | ⚠️ | ⚠️ | ✅ |
| Phone link (Pixel) | ❌ kdeconnectd is installed but its autostart never runs, and there's no DMS widget | ⚠️ Phone Link | ✅ (iPhone) | ✅ KDE Connect |
| Cloud sync | ⚠️ kio-gdrive only; no OneDrive client | ✅ OneDrive | ✅ iCloud | ⚠️ |
| **Gaming** | | | | |
| Steam / Proton / Big Picture | ✅ inherited. ❌ Steam autostart (`~/.config/autostart/steam.desktop`, V-host) won't fire | ✅ | ⚠️ | ✅ |
| Game Mode | ⚠️ manual Super+G only; no auto-detect; Fortnite class regex Unverified | ✅ auto | ⚠️ auto | ⚠️ |
| Overlays (MangoHud, Steam overlay) | ✅ inherited | ✅ | ⚠️ | ✅ |
| Anti-cheat coverage | ⚠️ Fortnite (EAC v2) only; R6/BF6/Game Pass stay on Windows | ✅ | ❌ | ⚠️ same as OB |
| **Office / school** | ⚠️ Firefox (Flatpak) installed. No office suite, no PDF annotator beyond Okular | ✅ | ✅ | ⚠️ same |

## 3. Missing: should add

| Priority | Item | Why it matters | Suggested fix | Effort | Verified? |
|---|---|---|---|---|---|
| **P0** | **Session target doesn't exist** | `hyprland.lua` runs `systemctl --user start hyprland-session.target`; no such unit is in the image. As a result `graphical-session.target` is never active and `xdg-desktop-autostart.target` never starts. That kills Steam-on-login, KDE Connect, `pam_kwallet_init` (keyring unlock), xdg-user-dirs, input-remapper autoload, nvidia-settings-load, and any user service WantedBy graphical-session | Ship `/usr/lib/systemd/user/obsidian-bloom-session.target` with `BindsTo=graphical-session.target`, `Wants=graphical-session-pre.target xdg-desktop-autostart.target`, `After=graphical-session-pre.target`. Start it in `hyprland.start` after `dbus-update-activation-environment`, and stop it on `hyprland.shutdown`. (Alternative: package uwsm; heavier.) Add a smoke-test check that the unit exists | S | V-image (unit absent), V-host (steam.desktop in ~/.config/autostart) |
| **P0** | **Image stops getting Bazzite updates** | `build.yml` schedule is commented out. After `bootc switch`, uupd only sees new OB pushes, so NVIDIA driver, kernel and security fixes stall. That's also an EAC risk: Epic's tested kernel list moves | Re-enable `schedule` weekly (a run is ~60–70 min, about 280 of 2,000 min/month). Better: a cheap job that compares `skopeo inspect` digests of `bazzite-nvidia-open:stable` and only builds on change. Or make the repo/package public (unlimited minutes, no auth step) | S | V-repo |
| **P0** | **Private ghcr package + signature policy** | uupd/bootc can't pull updates without root registry auth. Switching via `bootc switch` without a policy downgrades from `ostree-image-signed` to unverified | Either make the package public, or document `/etc/ostree/auth.json`. Ship `/etc/containers/policy.json` + `registries.d/castilloa27.yaml` with `cosign.pub` in the image, then switch with `--enforce-container-sigpolicy` (same pattern as uBlue's own images) | M | V-repo, V-host (`ostree-image-signed` today) |
| **P0** | **Idle / lock / sleep defaults are all off** | DMS spec defaults: `acLockTimeout=0`, `acSuspendTimeout=0`, `acMonitorTimeout=0`, `lockBeforeSuspend=false`. Walking away leaves the PC unlocked with 3 screens on forever, and suspend doesn't lock. powerdevil doesn't run outside Plasma | Seed in `dms/settings.json`: monitor off 10 min, lock 15 min, suspend 60 min (or off for a desktop, his call), `lockBeforeSuspend: true`. Confirm games/videos inhibit idle (DMS IdleService handles idle-inhibit) | S | V-image (SettingsSpec.js defaults) |
| **P0** | **No Alt-Tab** | The most-used Windows shortcut does nothing; Super+Tab opens the overview instead | Bind `ALT+Tab` / `ALT+SHIFT+Tab` to `hl.dsp.window.cycle_next` + bring-to-top (glue.lua already raises on `window.active`) so it includes minimized windows. Later: hyprshell-style switcher with previews (spec says acceptable) | S | V-repo |
| **P0** | **No screenshot keys** | Print / Win+Shift+S do nothing; screenshots are a daily need | `Print` → `dms screenshot full`, `SUPER+SHIFT+S` → `dms screenshot` (region, copies to clipboard), `ALT+Print` → `dms screenshot window`. Seed the save folder to `~/Pictures/Screenshots` | S | V-repo (no bind), V-image (`dms screenshot` modes) |
| **P0** | **Secret Service / keyring dead in this session** | No `org.freedesktop.secrets` D-Bus activation; kwalletd6 is started only by the autostart that never runs; `hyprland-portals.conf` has no Secret backend. Effects: Chrome/Edge "basic" plaintext store, VS Code / GitHub Desktop / Bitwarden / some Flatpaks error, Wi-Fi/VPN secrets re-prompt | After the session-target fix, verify `pam_kwallet_init` runs and `busctl --user status org.freedesktop.secrets` answers. Ship `/etc/xdg/xdg-desktop-portal/hyprland-portals.conf` with `default=hyprland;gtk`, `org.freedesktop.impl.portal.Secret=kwallet`, `org.freedesktop.impl.portal.FileChooser=kde` (Dolphin-style dialogs). Fallback: add `gnome-keyring` + its PAM line | S–M | V-image (portals.conf, dbus services); runtime Unverified |
| **P0** | **DMS settings changes don't persist** | DMS 2.1 writes `~/.config/hypr/dms/{outputs,cursor,windowrules,layout,colors}.lua`. The system `hyprland.lua` never loads them, and its monitor lines are hard-coded. Changing refresh/arrangement in DMS Settings won't stick, which looks broken to a non-terminal user | At the end of `hyprland.lua`: `for each f in outputs, cursor, windowrules: if exists ~/.config/hypr/dms/f.lua then dofile` (after the OB monitor defaults, so the user wins). Smoke-test with `--verify-config` with and without the files | S | V-image (DMS paths), runtime Unverified |
| **P1** | GTK/Qt theme silently not applied | `apply-mode` only links if the target is missing or already ours. Plasma already wrote a regular `~/.config/gtk-3.0/gtk.css` and `gtk-4.0/gtk.css` (V-host), so the OB GTK theme never applies. No `qt6ct.conf` exists, so Dolphin and other Qt apps under `QT_QPA_PLATFORMTHEME=qt6ct` get Fusion/default icons and no Kvantum. GTK icon/cursor gsettings still say Adwaita | Ship `/etc/xdg/qt6ct/qt6ct.conf` (style kvantum, icon theme Papirus-Dark, Inter, custom palette = OB colors). Or use `QT_QPA_PLATFORMTHEME=kde` (plasma-integration is installed) with a kdeglobals color scheme generated by `theme/generate.py`; this matches Plasma better. Set gsettings `icon-theme`, `cursor-theme`, `font-name` at login. Theme GTK via `GTK_THEME`-independent CSS in an XDG data dir rather than fighting KDE for `~/.config/gtk-*/gtk.css`. Add `adw-gtk3-theme` (DMS doctor flags it) | M | V-host + V-image |
| **P1** | Shared `~/.config` between OB and Plasma | Both sessions write the same gtk.css, kdeglobals, mimeapps and kitty files. A tweak in one changes or reverts the other, which undercuts "KDE as a clean fallback" | Keep OB-only state in `~/.local/state/obsidian-bloom` (already partly done). Use env vars (`GTK_THEME`, `QT_QPA_PLATFORMTHEME`, `KDE_COLOR_SCHEME_PATH`-style) set only in the OB session instead of files Plasma also owns | M | V-host; conflict behavior Unverified |
| **P1** | Plain "Hyprland" session in the login list | `hyprland.desktop` from the source build shows next to OB and Plasma. Picking it by accident gives stock tiling Hyprland with no shell | Delete `/usr/share/wayland-sessions/hyprland.desktop` in `build.sh` (uwsm entry is already hidden by TryExec) | S | V-image |
| **P1** | Screen recording / instant replay | Competitive play needs it: clips matter. No recorder in the image or his Flatpaks | Install GPU Screen Recorder Flatpak (`com.dec05eba.gpu_screen_recorder`, NVENC, ShadowPlay-style replay). Bind `SUPER+ALT+R` to "save replay". OBS Flatpak for streaming (vkcapture plugins already present) | S | V-image, V-host |
| **P1** | Mouse acceleration | `input` has `sensitivity = 0` but no `accel_profile`, so libinput adaptive acceleration is on in the desktop and in XWayland games that don't read raw input. Windows users usually have "Enhance pointer precision" off | `input.accel_profile = "flat"`. DPI/polling: set once in Razer Synapse on Windows and save to onboard memory. **Don't** add openrazer (needs DKMS kmods, breaks the EAC rule) | S | V-repo |
| **P1** | Keyboard snapping + common Windows keys | Only drag-snap exists | `SUPER+←/→` = half (reuse snap-assist geometry via dispatcher), `SUPER+D` = show desktop (move all to special:minimized and back), `CTRL+SHIFT+Esc` = `dms ipc call processlist toggle`, `SUPER` tap = launcher, `SUPER+/` or `SUPER+F1` = keybind cheat sheet (`dms keybinds` provider for Hyprland) | S | V-repo |
| **P1** | Office suite + school tools | Documents: .docx/.pptx | Add to first-boot Flatpak list: OnlyOffice (best MS-format fidelity) or LibreOffice; Okular is present for PDFs. Note some exam proctoring software is Windows-only | S | V-host (not installed) |
| **P1** | Video calls / Discord screen share | Discord's own Wayland screen share is unreliable; NVIDIA + xdph is Unverified | Vesktop Flatpak (`dev.vencord.Vesktop`) for Discord with audio share. Test Firefox Meet/Zoom share with the hyprland share picker on the real GPU | S | Unverified |
| **P1** | KDE Connect (Pixel) | Phone link exists but its daemon never starts in OB; no DMS widget | Fixed by the session target. Optionally add a DMS plugin/bar widget for battery/notifications, or add `kdeconnect-indicator` to the tray. Check that firewalld has the `kdeconnect` service open | S | V-image (autostart file) |
| **P1** | Printer management from DMS | DMS doctor: `cups-pk-helper` missing, so the DMS printer UI can't add/manage printers. KDE print-manager is a kcm hidden outside Plasma | `dnf install cups-pk-helper` in build.sh. Add a launcher entry `kcmshell6 kcm_printer_manager`. Add Skanpage or Simple Scan (Flatpak) for scanning | S | V-image |
| **P1** | KDE settings that still work under Hyprland are unreachable | `systemsettings.desktop` is OnlyShowIn=KDE; kcms are NoDisplay. Some things only exist there (default apps/file associations, fonts, users, printers, region/formats) | Ship `.desktop` launchers in an "Advanced settings" folder that run `kcmshell6 kcm_componentchooser / kcm_filetypes / kcm_regionandlang / kcm_printer_manager / kcm_users`. **Avoid** KWin/KScreen/Plasma-only kcms (they'd do nothing) | S | V-image; per-kcm behavior Unverified |
| **P1** | Backups | /home is btrfs with **no snapper config** (V-host). Projects and dotfiles have no history; only the HDD has copies, and that's NTFS with a quarantine pending | Pika Backup Flatpak (borg) to the future HDD ext4 partition or an external drive, on a schedule. Optionally a snapper `home` config via btrfs-assistant (needs his sudo, so he does it) | S–M | V-host |
| **P1** | Game Mode is manual and fragile | Super+G toggles DND with a *toggle* IPC (desyncs if DND was already on); `wallpaper get` doesn't restore the wallpaper; no auto-activation; `Fortnite.*` window regex probably doesn't match Fortnite's real class under Proton | Use `dms ipc call notifications` set-style calls if available, or read state first. Auto-enable when a `steam_app_*` / gamescope / Fortnite window goes fullscreen (window.fullscreen event in glue.lua). Read the real class with `hyprctl clients` and fix the regex (case-insensitive) | S–M | V-repo; regex Unverified |
| **P2** | Hyprland nags | `hyprland-donate-screen` / `hyprland-update-screen` are shipped and the config doesn't disable them | `ecosystem = { no_donation_nag = true, no_update_news = true }` | S | V-image |
| **P2** | Desktop icons are view-only | No right-click (open with, rename, delete to trash), no drag-drop onto apps, no new folder, no multi-select | Extend `obDesktopIcons`: context menu via `gio trash` / `kioclient`, drag via `Quickshell` DnD, `dolphin --select` for "show in folder" | M–L | V-repo |
| **P2** | File search / Quick Look | Launcher finds apps, not files. Baloo autostart is OnlyShowIn KDE (+ condition) | Start `baloo_file` from the OB session (it works headless). Add a DMS launcher plugin backed by `baloosearch6`, or install dux-search. Quick Look: Space-to-preview isn't in Dolphin; consider `kiview`-style plugin later | M | V-image |
| **P2** | Accessibility | Orca autostart is GNOME-only; no zoom key; no high-contrast mode | Bind `SUPER+ALT+=/-` to `cursor:zoom_factor` (Hyprland magnifier). Keep a high-contrast token set in `theme/tokens.json`. Orca toggle key (`SUPER+ALT+S`) | S–M | V-image |
| **P2** | Missing DMS optional deps | DMS doctor: `cava` (island visualizer in the mockups), `adw-gtk3`, khal (calendar events) | `dnf install cava adw-gtk3-theme` (+ khal if he wants calendar sync) | S | V-image |
| **P2** | IME / extra layouts | ibus is installed but nothing starts it in OB; `kb_layout = "us"` only | Only if he needs it: start ibus from the session target or switch to fcitx5 (DMS has an Fcitx5 OSD) | S | V-image |
| **P2** | Firewall toggle | firewalld runs, but there's no quick UI | Launcher entry for `firewall-config`; maybe a DMS tile | S | V-image |
| **P2** | Onboarding / help | No "what are the keys / where are settings" screen on first login | First-login toast + cheat sheet (keybinds provider), and a short `ujust obsidian-help`-style recipe. Ship a `ujust` recipe to reset OB configs (`~/.config/dms`, OB state) for recovery | S | V-repo |
| **P2** | Cloud sync | No OneDrive (school accounts often use it) | OneDriveGUI / `abraunegg/onedrive` Flatpak, or Firefox web only | S | Unverified need |

## 4. Already better than Windows / macOS

- **Atomic image + one-reboot rollback**, and a whole second desktop (Plasma) at the login screen. Windows Update has nothing comparable; macOS only has snapshots.
- **CI smoke test gates every update.** A broken Hyprland/plugin build never reaches the PC, and the kernel/modules are proven byte-identical to Bazzite (EAC-safe).
- **Clipboard history with types/filters, region + scrolling screenshots, built-in Tailscale/WireGuard/OpenVPN UI** in the shell: Windows needs PowerToys/third-party apps for half of that, and macOS has no clipboard history.
- **No ads, telemetry, forced accounts or forced reboots.** Updates are applied on his schedule.
- **Controller handling** (Steam Input) without HidHide/DS4Windows.
- **Per-app floating behavior, magnetic edges, drag-snap with preview, theme from one token file with day/night swap** are more customizable than Snap Layouts / Stage Manager.
- **Bazaar + Flatpak + brew + distrobox**: sandboxed apps plus any Linux userland without touching the OS.

## 5. Risks / unknowns that need a real-hardware test

1. **Connector names.** Host shows DP-1, DP-2 and HDMI-A-2 all connected; whether DP-2 is really the Acer (240 Hz, middle) is unverified. Check `hyprctl monitors` on the first OB login before trusting the layout, desktop-icon placement and dock monitor.
2. **240 Hz + two 60 Hz on NVIDIA** with VRR mode 3: check for stutter/flicker on the 60 Hz panels while the Acer is at 240 Hz, and that G-Sync engages in fullscreen games (`hyprctl monitors` → vrr).
3. **Fortnite / EAC v2** inside Hyprland (XWayland via Heroic AppImage): launch, fullscreen, mouse capture, `immediate` tearing rule actually applied, `ujust check-anticheat` still 10/10 after the switch.
4. **Screen sharing** on NVIDIA through xdph: Discord/Vesktop, Firefox (Meet/Zoom/Teams), OBS PipeWire capture.
5. **Polkit prompts** (DMS agent) appear for Bazaar/Flatpak system installs, btrfs-assistant, firewall-config, mounting the HDD in Dolphin.
6. **Suspend/resume** with NVIDIA open + Hyprland: does it wake cleanly with 3 monitors, does the DMS lock come up first (after `lockBeforeSuspend` is set)?
7. **KWallet unlock at login** via plasmalogin PAM + `pam_kwallet_init` once autostart works. Do Chrome/VS Code see a Secret Service?
8. **Dolphin under qt6ct**: icons, open-with list, NTFS/HDD mounting via udisks, thumbnails, trash.
9. **HDR**: his panels are SDR-class, so leave `cm_auto_hdr` but expect nothing. If a game flips the Acer into HDR and leaves it stuck (known Hyprland reports), set `cm_auto_hdr = 0`.
10. **Snap-assist** with a real mouse, including the 0.35 s cross-monitor delay, and minimize/restore via dock clicks (`restoreSpecialWorkspaceOnClick`).
11. **XWayland games under float-all**: the Steam client's popups, launchers (EA app, Ubisoft Connect in Proton), and borderless-fullscreen games that don't set fullscreen.
12. **Updates after the switch**: confirm uupd / `dms system update` pull the OB image (auth or public package), and that a rollback via the boot menu lands back on a working Plasma session.

---
Sources used for recent facts: [Hyprland 0.57 wiki: monitor colors/HDR](https://wiki.hypr.land/0.57.0/configuring/core/monitors/colors/), [Arch wiki HDR (NVIDIA ≥595 Vulkan HDR)](https://wiki.archlinux.org/title/HDR_video_playback), [Hyprland forum: HDR stuck after fullscreen](https://forum.hypr.land/t/when-i-launch-a-full-screen-hdr-app-mpv-for-example-while-i-have-bitdepth-10-hyprland-doesnt-revert-back-to-sdr-when-app-is-exited-or-full-screen-is-exited-leaving-an-insanely-bright-display/1454), [Linuxiac: Dux Modular Shell 2.1](https://linuxiac.com/dux-modular-shell-2-1-adds-video-wallpapers-new-interface-styles/), [DMS v2.1.2 release](https://newreleases.io/project/github/duxlabs-dev/dux-shell/release/v2.1.2).
