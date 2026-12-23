# Obsidian Bloom — Desktop Design & Build Spec

Dec 2, 2026 · @owner

## Overview

Obsidian Bloom is a custom desktop for the gaming PC: Bazzite (bazzite-nvidia) with Hyprland turned into a full floating desktop environment, DMS as the shell, and a minimal stock KDE session as the fallback login. It ships as a custom Bazzite image built in CI, so a reinstall reproduces the exact desktop and every update can be rolled back.

Locked decisions:

| Decision | Choice | Why |
| --- | --- | --- |
| Base OS | Bazzite, NVIDIA variant (RTX 3060 12 GB) | Gaming stack, signed kernel, rollback; Epic tested EAC v2 on it |
| Compositor | Hyprland, pinned version, every window floating | Best blur, animation and effect control on Linux; Lua config allows DE behaviour without forking |
| Shell | DMS (Dux Modular Shell, formerly DankMaterialShell) | Complete Quickshell shell with Hyprland Lua support: island, dock, launcher, control center, overview, lock |
| Fallback | Stock KDE Plasma session, untouched | HDR edge cases, broken Hyprland update, or any game that misbehaves |
| Kernel | Bazzite's stock signed kernel, never modified | Required for Fortnite / EAC v2 (Secure Boot, signed kernel and modules) |
| Target drive | Replacement WD_BLACK SN850X (RMA SNDKC26057156), dual boot with Windows | Windows stays for anti-cheat games EAC v2 does not cover |

The look is pitch black with purple #A020F0 at night and light lavender glass by day, built on a rounded screen frame, a dynamic island and a dock that hides inside a glowing bulge. No cyberpunk, no hacker aesthetic: the polish comes from motion, glass and depth.

## Design references

Sixteen Gemini mockups in two rounds define the target; they are the visual source of truth, and anything below that conflicts with them loses. They are concept art, so two things in them are not literal: app windows will not be see-through everywhere (only shell surfaces, terminals and themed sidebars are glass), and folder and app icons come from a real icon theme.

| Mockup | What it locks in |
| --- | --- |
| Desktop, dock hidden and revealed (night, 2 images) | Rounded screen frame, compact island top center, status cluster top right, big thin clock, glow on the focused window, dock rising from the frame as one wave shape |
| Desktop (day) | Same layout in light lavender glass; dark text; accent glow becomes a soft haze |
| Lock screen | Blurred smoke, large centered clock, avatar, glowing password pill, now-playing card bottom left, dimmed bulge |
| App launcher (search-first) | Search pill, quick-action chips, Top Hit card, Games shelf with cover art, grouped file and utility results, rises from the bulge |
| Control center | Drops from the status cluster; purple-filled active tiles, sliders, mini player, network and audio rows, system line |
| Window overview | Live previews (ignore the workspace strip: single desktop) with app-name pills, search pill on top |

The mockup images are embedded at the end of this section.

Desktop, night, dock revealed (approved layout)

![mockup](mockups/image1.jpeg)

Desktop, night, dock hidden in the bulge (earlier island; use the compact island from the image above)

![mockup](mockups/image2.jpeg)

Desktop, day

![mockup](mockups/image3.jpeg)

Lock screen

![mockup](mockups/image4.jpeg)

Launcher, search-first

![mockup](mockups/image5.jpeg)

Control center

![mockup](mockups/image6.jpeg)

Window overview

![mockup](mockups/image7.jpeg)

### Round 2

Island states: volume, expanded media card, and a notification attached to the island by a liquid neck

![mockup](mockups/image8.jpeg)

Snap-assist: purple glass zone shows the left-half landing spot; dashed line hints the top-left quarter. (The dragged window should be over the zone; Gemini left it in place.)

![mockup](mockups/image9.jpeg)

Minimize / restore (genie warp): the GIF shows restore; minimize plays it in reverse

![mockup](mockups/image10.jpeg)

![mockup](mockups/image11.gif)

Settings app ("Auto by Sunset" stays as an option, off by default)

![mockup](mockups/image12.jpeg)

Login screen with the Hyprland / KDE session selector

![mockup](mockups/image13.jpeg)

Boot splash: the bloom logo becomes the project mark

![mockup](mockups/image14.jpeg)

Game Mode on

![mockup](mockups/image15.jpeg)

Day launcher and control center (light mode, used rarely)

![mockup](mockups/image16.jpeg)

Alt-Tab was generated but not added here; it reads like Windows' switcher, which is acceptable.

## Design language

One set of tokens drives Hyprland, DMS, GTK/Qt theming and the terminal, so every surface agrees. Values are starting points; the motion prototype is where they get tuned by eye.

### Color

| Token | Night | Day | Used for |
| --- | --- | --- | --- |
| base | #000000 | #F4F1F8 | Wallpaper fallback, frame |
| surface | #0E0C12 at 72% | #FFFFFF at 62% | Glass panels (island, dock, launcher, control center) |
| surface-raised | #17141D at 82% | #FFFFFF at 78% | Cards inside panels, window title bars |
| accent | #A020F0 | #A020F0 (used lighter) | Active tiles, sliders, focus glow, cursor, indicators |
| accent-2 | #D04BE8 (magenta) | #C9A6F2 (lavender) | Gradient partner for borders and glows |
| text | #F2EFF7 | #1C1A22 | Primary words |
| text-quiet | #A79FB8 | #6B6478 | Labels, secondary lines |
| date-lavender | #B9A3E3 | #9A7FCC | Clock date line, subtitles |
| hairline | #FFFFFF at 8% | #000000 at 8% | Panel edges, dividers |

Wallpaper drives accents too: DMS's wallpaper color extraction may shift accent-2 per wallpaper, but #A020F0 stays fixed as the brand color.

### Typography

| Role | Font | Size / weight |
| --- | --- | --- |
| Interface | Inter | 13–14 px, 400; titles 600 |
| Display (desktop clock, lock clock, headings) | Outfit (geometric sans), fallback Sora | Clock 120–160 px, 200 (thin) |
| Terminal and code | JetBrains Mono | 13 px |

### Shape

| Element | Value |
| --- | --- |
| Window corner radius | 16 px (Hyprland rounding_power 2.4 for a slightly squircle corner) |
| Panels (launcher, control center) | 22 px |
| Pills (island, status cluster, search) | Fully round |
| Screen frame | 14 px band, 28 px inner radius |
| Gaps | 12 px between floating windows when snapped; 16 px from the frame |

### Glass and light

| Surface | Night | Day |
| --- | --- | --- |
| Blur style | Hyprland kawase blur, size 8, passes 3, vibrancy 0.2 | Same kawase blur (approved 2026-12-22; Hyprland "acrylic" is a clear sheet that leaves text behind it sharp) |
| Panel edge | 1 px hairline + faint top highlight | Brighter specular top edge |
| Focused window | 2 px gradient border accent to accent-2, plus a purple colored shadow (range ~40 px) as the "lit from within" glow | Lavender border, soft lavender haze shadow |
| Unfocused windows | Dimmed slightly (dim_inactive ~0.12), neutral shadow | Same, lighter |

### Icons, cursor, sound

| Item | Choice |
| --- | --- |
| App icons | Full color (Papirus or Colloid), per your preference |
| Folder icons | Outline style in accent purple (custom tint of the icon theme's places) |
| Cursor | Bibata Modern, black / white per mode |
| UI sounds | Soft, short sound theme, Windows-level restraint: sounds for things that happen to you (notifications, devices, errors), silence for things you do constantly (see Decisions) |

## Shell components

Every surface in the mockups maps to a DMS module, a Hyprland feature, or custom work; the "Source" column says which, and custom items reappear in the build list.

| Component | Behaviour | Source |
| --- | --- | --- |
| Screen frame | Thin dark rounded band around the whole display; the desktop sits inset | DMS frame + screen-corners modules |
| Dynamic island (top center) | Compact: album thumb, waveform, song, time. Expands for media, volume, notifications; nothing else lives at the top | DMS island module, restyled |
| Status cluster (top right) | Wi-Fi, volume, battery only when a battery exists; click opens the control center | DMS bar widgets in a detached pill |
| Notifications | Drop out of the island as a connected card, then retract into it | DMS notifications, positioned under the island; connection animation is custom |
| Bulge dock (bottom center) | Hidden by default: a small glowing bulge in the frame edge. Cursor at the edge: the bulge flows up into the dock as one liquid shape. Full-color icons, glowing dots under running apps, hover magnification | DMS dock (auto-hide) + custom bulge shape and liquid reveal (QML) |
| Launcher | Search-first panel rising from the bulge: quick-action chips, Top Hit card, Games shelf with cover art, grouped files and utilities | DMS launcher, restyled + custom Games shelf plugin |
| Control center | Drops from the status cluster: toggles (Wi-Fi, Bluetooth, DND, Night Light, Game Mode, Dark Mode), brightness and volume, mini player, network and audio rows | DMS control center, restyled |
| Window overview | Live window previews with app-name pills and search; no workspace strip (single desktop) | DMS Hyprland overview |
| Desktop widgets | Big thin clock with lavender date (upper left); optional weather or system card | DMS desktop clock and widgets |
| Lock screen | Blurred wallpaper, large centered clock, avatar, glowing password pill, now-playing card | DMS lock |
| Window chrome | Slim title bar, title on the left, minimize / maximize / close as small monochrome glyphs inside a pill on the right; double-click maximizes | hyprbars (official plugin), styled; chosen: a slightly detached control pill, built as a custom hyprbars fork |
| Login and boot | Same wallpaper from boot splash to login to desktop | Plymouth theme + login (greeter) theme, custom-matched |
| Game Mode tile | Turns off blur, animations, dimming and notifications; full-screen games get immediate presentation | Custom Lua toggle + Hyprland window rules |

## Motion language

Rule: fast in, faster out, a slight overshoot only on springy elements, and nothing the user waits on. Games get none of it. Timings are targets to tune in the motion prototype.

| Moment | Animation | Timing and curve |
| --- | --- | --- |
| Dock reveal | Bulge swells, stretches up like a droplet, neck flows into the dock; icons rise and fade in one after another | ~350 ms, spring with slight overshoot; icon stagger ~25 ms |
| Dock hide | Dock melts back into the bulge | ~250 ms, ease-in |
| Island expand / collapse | Stretches wider, content cross-fades, shrinks back | ~300 ms, spring (elastic feel) |
| Notification | Drops out of the island attached to it; retracts up into it | ~280 ms in, ~200 ms out |
| Window open | Scale from ~92% with fade and a slight lift | ~250 ms, ease-out with tiny overshoot |
| Window close | Shrink slightly and fade | ~180 ms, ease-in |
| Minimize | Window bends genie-style and flows into the bulge; bulge pulses once as it swallows it (see the minimize GIF; restore is the reverse) | ~320 ms; signature moment |
| Restore from minimize | Reverse arc out of the bulge | ~300 ms |
| Focus change | Glow fades on the old window, blooms on the new | ~300 ms crossfade |
| Idle glow | Focused border gradient slowly drifts | 6–8 s loop, barely visible |
| Workspace switch | Not used (single desktop) | ~400 ms, smooth ease |
| Launcher | Rises from the bulge, results stagger in | ~300 ms |
| Control center | Drops from the status cluster, tiles stagger | ~260 ms |
| Overview | Windows zoom out to previews | ~350 ms |
| Lock / unlock | Wallpaper blurs in, clock slides up; on unlock windows pop back | ~450 ms |
| Snap preview | Translucent purple zone fades in where the window will land | ~120 ms |
| Day / night switch | Whole palette, glass and wallpaper crossfade when you flip the toggle | ~1.5 s, smooth |

## Desktop-environment behaviours

Every behaviour a floating desktop needs is covered; the four custom items are small Lua scripts except snap-assist, which is a C++ plugin. Verified against Hyprland v0.57.2 (released 2026-11-09) and DMS source as of 2026-12-02.

| Behaviour | How | Status |
| --- | --- | --- |
| Everything floats | Float-all window rule; new windows centered or cascaded | Built in + Lua placement |
| Resize from any edge | general.resize_on_border, extend_border_grab_area | Built in |
| Magnetic edges between windows and screen | general.snap | Built in |
| Maximize / restore | Maximized fullscreen mode + saved floating restore box | Built in |
| Title bars, drag to move, double-click to maximize | hyprbars | Official plugin |
| Minimize / restore | Lua handler on the window.minimize event moves the window to a hidden special workspace and back; fires for app buttons and taskbar clicks | Custom Lua |
| Click brings window to front | Lua on window.active raises the window | Custom Lua |
| Drag to edge = half, corner = quarter, top = maximize, with preview | No maintained plugin exists | Custom C++ plugin (snap-assist) |
| Alt-Tab | DMS next / previous window actions; hyprshell optional for richer previews | Existing |
| Overview | DMS Hyprland overview | Existing |
| Desktop right-click menu | DMS desktop context menu | Existing |
| Desktop file icons | Not provided by Hyprland or DMS | Custom DMS plugin (wanted) |
| Game Mode | One toggle disables effects, notifications, dimming | Custom Lua + rules |
| Screen sharing, portals, polkit, clipboard, screenshots | xdg-desktop-portal-hyprland, DMS polkit agent, DMS clipboard and screenshot actions | Existing |
| HDR in games | render.cm_auto_hdr switches to HDR for full-screen HDR apps; KDE session as the proven fallback | Built in |

## Technical architecture

The custom image layers Hyprland, DMS, plugins and themes on top of an untouched bazzite-nvidia base, so the signed kernel that EAC v2 needs is never modified.

![Architecture](mockups/image17.png)

**Architecture (transcribed from the diagram).** Everything custom sits above Bazzite's signed base, so EAC v2 keeps working.

| Layer | Contents |
| --- | --- |
| Hyprland session (daily login) | DMS shell (island, bulge dock, launcher, control center, overview, lock) · Hyprland 0.57.x pinned (every window floating, blur, animations, HDR auto-switch) · Plugins: hyprbars (official), snap-assist (custom C++) · Lua config + theme tokens (minimize, Game Mode, day/night palette for GTK, Qt, terminal) |
| KDE Plasma session (beside it) | Stock and untouched; fallback for HDR edge cases or a bad update |
| Custom Obsidian Bloom image | Built by GitHub Actions from Bazzite's image template; adds Hyprland built from a pinned tag, DMS, plugins, themes and default configs. Kernel untouched |
| bazzite-nvidia base (never modified) | Signed kernel and NVIDIA modules, Steam, gamescope, Proton; image rollback on every update. Secure Boot and TPM 2.0 stay intact, keeping Fortnite / EAC v2 eligible |
| Hardware | Ryzen + B550, RTX 3060 12 GB, NVMe, dual boot with Windows; Secure Boot on, fTPM enabled |

Update flow: upstream update (Bazzite or Hyprland) → CI build (image + plugins) → smoke test (plugins load) → PC updates (rollback if bad).

system architecture · sessions, custom image, signed base, update flow

Hyprland is built from a pinned upstream tag inside CI (Fedora's current packages are stale), and plugins compile against the same headers so they always match. A failed smoke test stops the update before it reaches the PC; if something still slips through, the previous image is one reboot away, and the KDE session is always available at login.

## Custom build list

Ten pieces of custom work, from a few lines of Lua to a C++ plugin; the bulge dock, snap-assist and the genie warp carry the most risk.

| # | Piece | Language | Effort | Confidence | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Window-management glue: minimize/restore, raise on focus, placement, Game Mode toggle, manual day/night toggle with optional auto-by-sunset, wallpaper pick at login | Hyprland Lua | Small | High | Uses window.minimize, window.active, window.open events and hl.timer |
| 2 | Snap-assist: edge halves, corner quarters, top maximize, live preview zone | C++ Hyprland plugin | Medium | Medium-high | Hooks mouse drag/release on the plugin event bus, same pattern hyprbars uses; rebuilt per Hyprland version in CI |
| 3 | Bulge dock: bulge shape in the frame edge, liquid reveal and hide, magnification | QML (DMS dock fork or plugin) | Medium-large | Medium | Hardest shell piece; prototype the motion first |
| 4 | Island connection: notifications attached to the island with the liquid neck (as in the island-states mockup) | QML | Medium | Medium | Same liquid-shape technique as the bulge dock |
| 5 | Games shelf in the launcher: Steam and Epic libraries with cover art | DMS launcher plugin (QML + small helper) | Medium | Medium-high | Reads local Steam library and Heroic/Epic metadata; covers from local cache |
| 6 | Theme: tokens into Hyprland, DMS, GTK, Qt (Kvantum), terminal, cursor, icons | Config + theme files | Medium | High | Generated from one token file so day/night swap everywhere at once |
| 7 | Login and boot: Plymouth splash with the bloom logo + greeter matching the wallpaper | Theme files | Small-medium | High |  |
| 8 | Desktop file icons | DMS plugin (QML) | Medium-large | Medium | Required before daily-driver sign-off |
| 9 | Detached window-control pill | C++ (hyprbars fork) | Small-medium | High |  |
| 10 | Genie warp for minimize/restore: the window bends as it flows into and out of the bulge (as in the minimize GIF) | C++ Hyprland render plugin | Large | Medium | Hyprland's built-in animations only slide, scale and fade; bending needs a custom mesh-warp render pass. Fallback: scale + arc + fade toward the bulge with built-in curves |

## Risks and mitigations

The biggest risk is Hyprland churn, not missing features; pinning plus a KDE fallback contains it.

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Hyprland breaks things between releases (config moved to Lua in Oct 2026; plugin API changes every release) | Broken desktop after an update | Pin the Hyprland version in the image; bump only after plugins rebuild and a smoke test passes in CI; KDE session and image rollback as escape hatches |
| No current Hyprland in Fedora repos (solopasha COPR stuck at 0.49; only current build is the small perutzit/hyprland-el COPR, 0.57.2) | Supply-chain trust, stale packages | Build Hyprland from a pinned upstream tag inside the image CI; plugins compiled against the same headers |
| DMS changes fast and was recently renamed | Shell regressions, theme drift | Pin the DMS version; keep custom work as plugins/overrides rather than a hard fork where possible |
| Kernel or kernel-module changes break EAC v2 | Fortnite stops working | Never touch the kernel; no extra kmods; keep Bazzite's signing keys and Secure Boot enrolment |
| NVIDIA + Wayland edge cases (flicker, VRR, explicit sync) | Visual glitches, game issues | Stay on bazzite-nvidia drivers; tearing/immediate rules for games; KDE fallback |
| Game issues under XWayland (fullscreen, scaling, mouse capture) | Specific games misbehave | Per-game window rules; launch that game from the KDE session |
| Translucent app windows hurt readability | Ugly or hard-to-read apps | Glass only on shell surfaces, terminal and themed sidebars; app content stays solid |
| Custom QML (bulge dock) is harder than it looks | Delays | Motion prototype first; ship stock DMS auto-hide dock until the bulge is ready |
| Ongoing upkeep | Time cost every Hyprland bump | Accepted as part of the project; CI does the rebuild, you approve the bump |

## Roadmap

Seven phases, each gated so nothing half-built becomes your daily desktop; phases 1 and 2 can start before the replacement drive arrives.

![Roadmap](mockups/image18.png)

**Roadmap (transcribed from the diagram).**

| Phase | Work | Done when |
| --- | --- | --- |
| 0 Design | Mockups and this spec; tokens, components, motion and build list | Done 2026-12-02 |
| 1 Motion prototype | Web page to tune the bulge dock, island, window motion and glow by eye | Motion feels right on the owner's screen |
| 2 Image v0 in CI | bazzite-nvidia + pinned Hyprland + stock DMS + hyprbars + float-all; KDE kept | Boots in a VM; KDE login works |
| 3 Install | On the NVMe, dual boot with Windows; Secure Boot key enrolled | Fortnite launches under EAC v2 |
| 4 Theme and Lua glue | Tokens across Hyprland, DMS, GTK, Qt; minimize, raise, Game Mode, day/night | Daily-drivable for a week |
| 5 Custom pieces | Snap-assist, bulge dock, genie warp, detached controls, island, Games shelf | Each piece ships behind a toggle |
| 6 Polish | Login and boot themes, UI sounds, desktop file icons | Windows only for anti-cheat games |

roadmap · 7 phases, each with its gate

Phase 2 is tested in a virtual machine first, so the image is proven before it touches real hardware. Until phase 5 lands, stock DMS pieces stand in for the custom ones (auto-hide dock instead of the bulge, keybind snapping instead of snap-assist).

## Decisions

All open questions are settled.

| Question | Decision | Effect on the build |
| --- | --- | --- |
| Day / night | Manual toggle (control center tile + keybind) with an animated swap; "Auto by sunset" available in Settings, off by default | Palette, glass and wallpaper crossfade when you flip it; optional sunset/sunrise timer when Auto is turned on |
| Wallpaper | Animated, rotating to a different one from a small set at each login | DMS video wallpaper + a login script that picks the next one; paused in Game Mode |
| Virtual desktops | Never used | Single desktop: no workspace UI, no workspace strip in the overview, no indicator in the island |
| Window controls | Slightly detached control pill | Custom hyprbars fork (added to the build list) |
| UI sounds | Wanted, Windows-level restraint | On: notification, device connect/disconnect, error, login, screenshot, empty trash, low battery/charger (laptop). Off: volume tick, lock/unlock, day/night swap, Game Mode, minimize, dock reveal. All silent in Do Not Disturb and Game Mode |
| Desktop file icons | Wanted | Promoted from optional to required |
| Terminal | kitty with fish | kitty is in Fedora's repos (clean to bake into the image), mature and scriptable; compositor blur works through its transparency. Ghostty would need a third-party repo |
| File manager | Dolphin | Most themeable (Kvantum supports translucency and blur hints), tabs, split view, terminal panel; already part of the KDE fallback, so no extra packages. Nautilus' libadwaita resists theming |
| Displays | Dynamic across your 3 monitors | Per-monitor frame, scale and VRR from Hyprland monitor events; island, dock and status cluster on the primary only; exact monitors read with hyprctl monitors after install |
| Name | Obsidian Bloom stays | None |

## Sources

- Hyprland wiki: configuring (Lua config, events, options, rules, dispatchers, custom layouts)

- hyprwm/Hyprland source, v0.57.2

- hyprwm/hyprland-plugins (hyprbars)

- DankMaterialShell / Dux Modular Shell

- DMS Fedora COPR

- perutzit/hyprland-el COPR (Hyprland 0.57.2)

- solopasha/hyprland COPR (stale at 0.49)

- hych, archived minimize plugin

- hyprshell docs

- Bazzite docs: creating a custom image

- Epic: EAC Linux v2 brings Fortnite to Linux in beta

- PC Gamer: EAC v2 requirements
