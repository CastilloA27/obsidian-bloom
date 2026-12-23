-- Obsidian Bloom: default Hyprland config (system copy).
-- A user config at ~/.config/hypr/hyprland.lua replaces this file entirely.
-- Values follow docs/SPEC.md (design language + motion language). Night palette.

------------------------------------------------------------------
-- Monitors (the owner's desk; anything else falls back to auto)
------------------------------------------------------------------
hl.monitor({ output = "DP-1",     mode = "1920x1080@60",  position = "0x0",    scale = 1 })
hl.monitor({ output = "DP-2",     mode = "1920x1080@240", position = "1920x0", scale = 1 }) -- Acer XV240Y, primary
hl.monitor({ output = "HDMI-A-2", mode = "1920x1080@60",  position = "3840x0", scale = 1 })
hl.monitor({ output = "",         mode = "preferred",     position = "auto",   scale = "auto" })

------------------------------------------------------------------
-- Session start: systemd/dbus environment, then the DMS shell
------------------------------------------------------------------
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    hl.exec_cmd("systemctl --user start hyprland-session.target")
    -- Unlock KWallet with the login password (PAM hands it over a socket). Its autostart entry is
    -- X-systemd-skip because Plasma starts it itself, so outside Plasma nobody did: no Secret Service,
    -- apps fell back to plain-text passwords (Claude Desktop: "No system keyring is available").
    hl.exec_cmd("/usr/libexec/pam_kwallet_init")
    -- Apps hide their own title buttons (the pill has them); Plasma restores its layout in its session
    hl.exec_cmd("/usr/libexec/obsidian-bloom/gtk-session")
    -- KDE's kded6 (activated later by any KDE app) would restyle GTK as if this were Plasma; undo that
    hl.exec_cmd("/usr/libexec/obsidian-bloom/kded-guard")
    -- Run the installed DMS UI (/usr/share/quickshell/dms) instead of the copy embedded in the dms binary:
    -- the image patches the installed one (launcher section order). Same DMS version either way.
    hl.exec_cmd("/usr/libexec/obsidian-bloom/login-intro")  -- login bloom; covers the screens until DMS is up
    hl.exec_cmd("/usr/libexec/obsidian-bloom/dms-launch")
    hl.exec_cmd("/usr/libexec/obsidian-bloom/ob-device-sounds")  -- USB connect/disconnect sound
    hl.exec_cmd("/usr/libexec/obsidian-bloom/first-run-tips")    -- once-ever hints (Super+/ cheat sheet)
end)

hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
-- KDE apps' colour scheme + icons for this session only (apply-mode writes it per day/night; Plasma never sees it)
hl.env("XDG_CONFIG_DIRS", (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/kde-session:/etc/xdg")
-- Session-only kitty config, so kitty under Plasma stays stock (ADD.md P1: separate configs)
hl.env("KITTY_CONFIG_DIRECTORY", "/usr/share/obsidian-bloom/kitty")
-- NVIDIA shader cache: 10 GB and never auto-trimmed (the 1 GB default evicts big games' shaders, so Fortnite
-- re-compiles and stutters in its first matches every time)
hl.env("__GL_SHADER_DISK_CACHE_SIZE", "10737418240")
hl.env("__GL_SHADER_DISK_CACHE_SKIP_CLEANUP", "1")
-- NVIDIA (open kernel module) on Wayland
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("NVD_BACKEND", "direct")

------------------------------------------------------------------
-- Plugins built into the image against this exact Hyprland
------------------------------------------------------------------
hl.plugin.load("/usr/lib64/hyprland/plugins/hyprbars.so")

-- Title bars: hyprbars plus our patch (plugins/hyprbars-patches) that draws the detached control pill:
-- one outlined pill on the right holding monochrome min/max/close glyphs (button circles are transparent).
-- Colors are per mode in themes/<mode>/hypr-colors.lua; layout lives here.
-- Guarded: plugins are not loaded under `Hyprland --verify-config`, so their keys would read as unknown.
if hl.plugin.hyprbars then
hl.config({
    plugin = {
        hyprbars = {
            bar_height = 30,
            bar_padding = 16,
            bar_button_padding = 6,
            bar_text_font = "Inter",
            bar_text_size = 11,
            bar_text_weight = "medium",
            bar_text_align = "left",
            bar_buttons_alignment = "right",
            bar_blur = true,
            bar_part_of_window = true,
            bar_precedence_over_border = true,
            on_double_click = "hyprctl eval 'OB.maximize()'",
            -- Controls float just above the window's top-right corner; in the bar when maximized or at the top edge.
            -- Off switch: touch ~/.local/state/obsidian-bloom/no-floating-controls and log in again.
            ob_detached_controls = not io.open((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/no-floating-controls"),
        },
    },
})
-- Buttons are added right to left: close, maximize, minimize. Neutral tones read on both night and day bars.
for _, b in ipairs({
    { icon = "\u{2715}", action = "hyprctl dispatch 'hl.dsp.window.close()'" },
    { icon = "\u{25A2}", action = "hyprctl eval 'OB.maximize()'" },
    { icon = "\u{2013}", action = "hyprctl eval 'OB.minimize()'" },
}) do
    hl.plugin.hyprbars.add_button({ bg_color = "rgba(00000000)", fg_color = "rgba(8A8494ff)", size = 16, icon = b.icon, action = b.action })
end
end

-- Snap-assist (custom): drag to an edge = half, corner = quarter, top = maximize, with a preview zone.
-- To turn it off: touch ~/.local/state/obsidian-bloom/no-snap-assist and log in again.
do
    local off = io.open((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/no-snap-assist")
    if off then off:close() else hl.plugin.load("/usr/lib64/hyprland/plugins/snap-assist.so") end
end

-- Genie minimize/restore (custom): the window bends and pours into the dock bulge.
-- To turn it off: touch ~/.local/state/obsidian-bloom/no-genie and log in again.
do
    local off = io.open((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/no-genie")
    if off then off:close() else hl.plugin.load("/usr/lib64/hyprland/plugins/genie.so") end
end

------------------------------------------------------------------
-- Look: tokens from SPEC.md (accent #A020F0, accent-2 #D04BE8)
------------------------------------------------------------------
hl.config({
    general = {
        gaps_in = 6,           -- 12 px between snapped floating windows
        gaps_out = 16,         -- 16 px from the frame
        float_gaps = 16,
        border_size = 2,
        col = {
            active_border = { colors = { "rgba(a020f0ff)", "rgba(d04be8ff)" }, angle = 45 },
            inactive_border = "rgba(ffffff14)", -- hairline, 8%
        },
        resize_on_border = true,
        extend_border_grab_area = 12,
        snap = {
            enabled = true,
            window_gap = 12,
            monitor_gap = 16,
            respect_gaps = true,
        },
        allow_tearing = true,  -- only games that ask for it (window rule below)
        layout = "dwindle",    -- every window floats anyway (rule below)
    },

    decoration = {
        rounding = 16,
        rounding_power = 2.4,  -- slightly squircle
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        dim_inactive = true,
        dim_strength = 0.12,
        shadow = {
            enabled = true,
            range = 40,
            render_power = 3,
            color = "rgba(a020f055)",          -- "lit from within" purple glow
            color_inactive = "rgba(00000066)", -- neutral for unfocused
        },
        blur = {
            enabled = true,
            variant = 0,       -- kawase at night; day mode switches to acrylic
            size = 8,
            passes = 3,
            vibrancy = 0.2,
            new_optimizations = true,
            popups = true,
        },
    },

    animations = { enabled = true },

    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        background_color = "rgb(000000)",
        focus_on_activate = true,
        vrr = 3,               -- adaptive sync for full-screen games
        -- The session sets XDG_CURRENT_DESKTOP=Hyprland:Obsidian on purpose (obsidian-bloom-session); without this
        -- Hyprland showed "your XDG_CURRENT_DESKTOP seems to be managed externally" at every login (owner, 12-16)
        disable_xdg_env_checks = true,
    },

    ecosystem = {
        no_donation_nag = true, -- no donation pop-up after updates
        no_update_news = true,  -- no "Hyprland was updated" news window
    },

    cursor = {
        no_hardware_cursors = 2, -- Auto: software cursor where hardware cursors misbehave (nested, some NVIDIA setups)
    },

    render = {
        direct_scanout = 2,    -- games get immediate presentation
        cm_auto_hdr = 1,
    },

    input = {
        kb_layout = "us",
        follow_mouse = 2,      -- focus follows click, like a classic desktop
        sensitivity = 0,
        accel_profile = "flat", -- raw 1:1 mouse input (set DPI on the mouse itself)
        numlock_by_default = true,
    },
})

-- Mode colors (night/day) from the theme generator; the day/night toggle swaps this file
local mode = io.open((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/mode")
local m = mode and mode:read("l") or "night"
if mode then mode:close() end
if m ~= "day" then m = "night" end
dofile("/usr/share/obsidian-bloom/themes/" .. m .. "/hypr-colors.lua")

------------------------------------------------------------------
-- Motion: SPEC.md "Motion language" (targets, tuned in the prototype)
------------------------------------------------------------------
hl.curve("bloomSpring", { type = "spring", mass = 1, stiffness = 200, damping = 24 })  -- soft, hardly any overshoot (owner's pick F)
hl.curve("easeOut",     { type = "bezier", points = { {0.16, 1}, {0.3, 1} } })
hl.curve("easeIn",      { type = "bezier", points = { {0.5, 0}, {0.75, 0} } })
hl.curve("smooth",      { type = "bezier", points = { {0.4, 0}, {0.2, 1} } })

-- speed is in 100 ms units: 2.5 = 250 ms
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 2.5, spring = "bloomSpring", style = "popin 60%" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2.4, bezier = "easeIn",      style = "popin 70%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3,   bezier = "easeOut" })
hl.animation({ leaf = "fadeIn",      enabled = true, speed = 2.5, bezier = "easeOut" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 2.4, bezier = "easeIn" })
hl.animation({ leaf = "fadeDim",     enabled = true, speed = 3,   bezier = "smooth" })
hl.animation({ leaf = "border",      enabled = true, speed = 3,   bezier = "smooth" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 70,  bezier = "smooth", style = "loop" }) -- 7 s idle drift
hl.animation({ leaf = "layersIn",    enabled = true, speed = 3,   bezier = "easeOut", style = "fade" })
hl.animation({ leaf = "layersOut",   enabled = true, speed = 2,   bezier = "easeIn",  style = "fade" })
hl.animation({ leaf = "workspaces",  enabled = false })  -- single desktop

-- Desktop glue: minimize/restore, raise, Game Mode, day/night, wallpaper (glue.lua)
local OB = dofile("/usr/share/obsidian-bloom/hypr/glue.lua")
-- Maximize = fill the usable area as a normal floating window (fixes click-through; maximize.lua)
dofile("/usr/share/obsidian-bloom/hypr/maximize.lua")
-- Apps reopen where they were closed (position, size, monitor, maximized)
dofile("/usr/share/obsidian-bloom/hypr/positions.lua")
-- Effects catalog: glass, glow, bloom... each with its own switch (effects.lua, obEffects plugin)
dofile("/usr/share/obsidian-bloom/hypr/effects.lua")
-- Song colours: the accent follows the album art (song-colors.lua + the ob-song-colors user service)
dofile("/usr/share/obsidian-bloom/hypr/song-colors.lua")

------------------------------------------------------------------
-- Windows: everything floats; games are left alone
------------------------------------------------------------------
hl.window_rule({ name = "float-all", match = { class = ".*" }, float = true })
hl.window_rule({ name = "center-new", match = { class = ".*", float = true }, center = true })
hl.window_rule({
    name = "games-immediate",
    match = { class = "(?i)^(steam_app_.*|gamescope.*|fortnite.*|.*\\.exe)$" }, -- same games as games.lua (Wine/Proton: name.exe)
    content = "game",      -- adaptive sync (vrr = 3) and direct scanout (2) only act on windows marked as games; none mark themselves
    immediate = true,
    no_blur = true,
    no_anim = true,
    no_dim = true,
})
-- Voltage (the owner's YouTube Music client): the mini-player floats above everything on every screen.
-- Class/title are a best guess until the Linux build exists (Tauri uses the app name); adjust then.
hl.window_rule({
    name = "voltage-mini",
    match = { class = "(?i)^(voltage|com\\.voltage.*)$", title = "(?i).*mini.*" },
    float = true,
    pin = true,
    keep_aspect_ratio = true,
    no_initial_focus = true,
    no_blur = true,
})
hl.window_rule({
    name = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})
-- Terminals: translucent without blur behind them, so text in the window underneath stays readable (like Plasma)
-- Screen-share picker (xdph): open on the Acer, centred, focused (it otherwise lands wherever the cursor was at login)
hl.window_rule({ name = "share-picker", match = { class = "^hyprland-share-picker$" }, monitor = "DP-2", center = true })
hl.window_rule({ name = "terminals-clear", match = { class = "^(org\\.kde\\.konsole|kitty)$" }, no_blur = true })
-- Our full-screen overlays must appear instantly (the login cover, the frozen frame of the day/night swap)
hl.layer_rule({ name = "ob-overlays", match = { namespace = "^ob:(intro|swap)$" }, no_anim = true })
hl.layer_rule({ name = "dms-blur", match = { namespace = "^dms:.*" }, blur = true, ignore_alpha = 0.2 })

------------------------------------------------------------------
-- Keys (DMS actions; Windows-like where it matters)
------------------------------------------------------------------
local mod = "SUPER"
hl.bind(mod .. " + Return", hl.dsp.exec_cmd("kitty"), { description = "Terminal" })
hl.bind(mod .. " + E",      hl.dsp.exec_cmd("dolphin"), { description = "Files" })
hl.bind(mod .. " + space",  hl.dsp.exec_cmd("dms ipc call spotlight toggle"), { description = "Launcher / search" })
-- Tapping the Windows key alone opens the app launcher (release bind: Super+key combos don't trigger it)
hl.bind("SUPER + SUPER_L",  hl.dsp.exec_cmd("dms ipc call spotlight toggle"), { release = true, description = "Launcher (tap Super)" })
hl.bind(mod .. " + A",      hl.dsp.exec_cmd("dms ipc call control-center toggle"), { description = "Control center" })
hl.bind(mod .. " + TAB",    hl.dsp.exec_cmd("dms ipc call hypr toggleOverview"), { description = "Window overview" })
hl.bind(mod .. " + V",      hl.dsp.exec_cmd("dms ipc call clipboard toggle"), { description = "Clipboard history" })
hl.bind(mod .. " + L",      hl.dsp.exec_cmd("dms ipc call lock lock"), { description = "Lock screen" })
hl.bind(mod .. " + X",      hl.dsp.exec_cmd("dms ipc call powermenu toggle"), { description = "Power menu" })
hl.bind("ALT + F4",         hl.dsp.window.close(), { description = "Close window" })
hl.bind(mod .. " + W",      hl.dsp.window.close(), { description = "Close window" })
-- Screenshots (Windows-style); saved to ~/Pictures/Screenshots and copied to the clipboard by DMS
hl.bind("Print",              hl.dsp.exec_cmd("sh -c 'dms screenshot full && /usr/libexec/obsidian-bloom/ob-sound screenshot'"), { description = "Screenshot: whole screen" })
hl.bind("SUPER + SHIFT + S",  hl.dsp.exec_cmd("sh -c 'dms screenshot region && /usr/libexec/obsidian-bloom/ob-sound screenshot'"), { description = "Screenshot: pick an area" })
hl.bind("ALT + Print",        hl.dsp.exec_cmd("sh -c 'dms screenshot window && /usr/libexec/obsidian-bloom/ob-sound screenshot'"), { description = "Screenshot: this window" })
-- Instant replay / recording (GPU Screen Recorder; Windows Game Bar-style keys)
hl.bind("ALT + F10",          hl.dsp.exec_cmd("/usr/libexec/obsidian-bloom/replay save"), { description = "Instant replay: save the last minutes" })
hl.bind("ALT + SHIFT + F10",  hl.dsp.exec_cmd("/usr/libexec/obsidian-bloom/replay toggle"), { description = "Instant replay on/off" })
hl.bind("ALT + F9",           hl.dsp.exec_cmd("/usr/libexec/obsidian-bloom/replay record"), { description = "Start/stop recording" })
-- Keybind cheat sheet
hl.bind("SUPER + slash",      hl.dsp.exec_cmd("dms ipc call keybinds toggleWithPath hyprland /usr/share/obsidian-bloom/hypr"), { description = "This list of shortcuts" })
hl.bind(mod .. " + up",     function() OB.maximize() end, { description = "Maximize / restore" }) -- maximize.lua, not Hyprland's fullscreen state
hl.bind(mod .. " + F",      hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), { description = "Fullscreen" })
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Move window (drag)" })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window (drag)" })

-- Window keys from the glue (glue.lua / maximize.lua); here so the cheat sheet shows them
hl.bind("SUPER + left",       function() OB.snap_half("left") end,  { description = "Snap to the left half" })
hl.bind("SUPER + right",      function() OB.snap_half("right") end, { description = "Snap to the right half" })
hl.bind("SUPER + down",       function() OB.super_down() end,       { description = "Restore, then minimize" })
hl.bind("ALT + TAB",          function() OB.switch_window(1) end,   { description = "Switch windows" })
hl.bind("ALT + SHIFT + TAB",  function() OB.switch_window(-1) end,  { description = "Switch windows (back)" })
-- Modes
hl.bind("SUPER + G",          function() OB.toggle_game_mode() end,  { description = "Game Mode on/off" })
hl.bind("SUPER + SHIFT + F",  function() OB.toggle_study_mode() end, { description = "Study Mode on/off" })
hl.bind("SUPER + SHIFT + D",  function() OB.toggle_mode() end,       { description = "Day / night" })

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("dms ipc call audio increment 3"), { locked = true, repeating = true, description = "Volume up" })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("dms ipc call audio decrement 3"), { locked = true, repeating = true, description = "Volume down" })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("dms ipc call audio mute"),        { locked = true, description = "Mute" })
hl.bind("XF86AudioPlay",        hl.dsp.exec_cmd("dms ipc call mpris playPause"),   { locked = true, description = "Play / pause" })
hl.bind("XF86AudioNext",        hl.dsp.exec_cmd("dms ipc call mpris next"),        { locked = true, description = "Next track" })
hl.bind("XF86AudioPrev",        hl.dsp.exec_cmd("dms ipc call mpris previous"),    { locked = true, description = "Previous track" })
