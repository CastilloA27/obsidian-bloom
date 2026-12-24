-- Obsidian Bloom: desktop-environment glue (SPEC.md build item 1).
-- Minimize/restore, raise on focus, placement, Game Mode, manual day/night toggle,
-- wallpaper pick at login. Uses only Hyprland 0.57.2 Lua events/dispatchers
-- (window.minimize, window.active, window.open; hl.dsp.window.move/bring_to_top).

local OB = {}
local STATE = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom"
os.execute("mkdir -p '" .. STATE .. "'")

local function read_state(name, default)
    local f = io.open(STATE .. "/" .. name)
    if not f then return default end
    local v = f:read("l"); f:close()
    return v or default
end
local function write_state(name, value)
    local f = io.open(STATE .. "/" .. name, "w")
    if f then f:write(value .. "\n"); f:close() end
end

------------------------------------------------------------------
-- Minimize / restore: minimized windows live on a hidden special workspace
------------------------------------------------------------------
local MIN_WS = "special:minimized"

-- Genie warp (plugins/genie): the window pours into the dock bulge, then is hidden.
-- Skipped in Game Mode (animations off) or if the plugin isn't loaded; then it just hides.
local function genie()
    return hl.plugin.genie and read_state("gamemode", "off") ~= "on" and hl.plugin.genie or nil
end

-- The bulge (obBulge plugin) watches this file: it reaches for the window, swallows it and settles, in step
-- with the warp. Line: "<min|restore> <monitor> <ms> <counter>" (the counter makes every line a change).
local gulps = 0
local function gulp(kind, w, ms)
    gulps = gulps + 1
    local mon = w.monitor and w.monitor.name or "?"
    write_state("genie", string.format("%s %s %d %d", kind, mon, math.floor(ms), gulps))
end
local function genie_ms(g, kind) return g.duration and g.duration(kind) or (kind == "restore" and 300 or 320) end

local function hide(w)
    pcall(function() hl.dispatch(hl.dsp.window.move({ workspace = MIN_WS, follow = false, window = w })) end)
end

-- Windows still pouring into the bulge (address -> token). Choosing one again before it's gone brings it back.
local pouring, pour_n, quiet_focus = {}, 0, false

-- Give the focus to the most recently used other visible window as the pour starts. Without this the pouring
-- window stays the active one, and clicking it in the dock again would be "already active": no event, no rescue.
local function focus_next(w)
    local best
    for _, x in ipairs(hl.get_windows() or {}) do
        local ws = x.workspace
        if x.address ~= w.address and x.mapped and x.class ~= "" and ws and not ws.special and not pouring[x.address]
            and ws.monitor and ws.monitor.active_workspace and ws.monitor.active_workspace.id == ws.id
            and (not best or (x.focus_history_id or 99) < (best.focus_history_id or 99)) then best = x end
    end
    if not best then return end
    quiet_focus = true   -- focus only: raising it now would cover the animation
    pcall(function() hl.dispatch(hl.dsp.focus({ window = best })) end)
    quiet_focus = false
end

-- One path for every minimize: app/dock requests (window.minimize) and the title-bar button
local just_minimized = false
function OB.minimize(w)
    -- a double-click on the button must not also take the window that got the focus next
    if not w and just_minimized then return end
    w = w or hl.get_active_window()
    if not w or pouring[w.address] then return end
    local g = genie()
    if g and g.minimize(w) then
        local ms, addr = genie_ms(g, "minimize"), w.address
        pour_n = pour_n + 1
        local token = pour_n
        pouring[addr] = token
        just_minimized = true
        hl.timer(function() just_minimized = false end, { timeout = 250, type = "oneshot" })
        gulp("min", w, ms)
        focus_next(w)
        hl.timer(function()
            if pouring[addr] ~= token then return end   -- brought back meanwhile
            pouring[addr] = nil
            hide(w)
        end, { timeout = math.floor(ms) + 10, type = "oneshot" })
    else
        hide(w)
    end
end

hl.on("window.minimize", function(w, minimized)
    if w and minimized then OB.minimize(w) end
end)

-- Activating a minimized window (dock click, Alt-Tab, notification) brings it back
hl.on("window.active", function(w)
    if not w then return end
    local ws = w.workspace
    if pouring[w.address] then   -- chosen again mid-pour: turn the animation around
        pouring[w.address] = nil
        local g = genie()
        if g and g.restore(w) then gulp("restore", w, genie_ms(g, "restore")) end
    elseif ws and ws.special and ws.name == MIN_WS then
        local g = genie()
        if g and g.restore(w) then gulp("restore", w, genie_ms(g, "restore")) end -- starts the reverse warp before the window reappears
        hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace(), follow = true, window = w }))
    end
    -- Floating desktop: the clicked/focused window comes to the front
    if not quiet_focus then hl.dispatch(hl.dsp.window.bring_to_top()) end
end)

------------------------------------------------------------------
-- Placement: new floating windows open centered; dialogs stay over their parent
------------------------------------------------------------------
hl.window_rule({ name = "ob-center", match = { float = true }, center = true })

------------------------------------------------------------------
-- Game Mode: one toggle turns off blur, shadows, animations, dimming, notifications.
-- Turns itself on when a game goes fullscreen and off when the last one closes
-- (only if it was the one that turned it on). Game Mode and Study Mode exclude each other.
------------------------------------------------------------------
_G.OB = OB -- reachable from `hyprctl eval` (control-center tiles, scripts)
local function notify(title, body, icon)
    hl.exec_cmd("notify-send -a 'Obsidian Bloom' -i " .. (icon or "dialog-information") .. " '" .. title .. "' '" .. (body or "") .. "'")
end
local st = "'" .. STATE .. "'"

function OB.set_game_mode(on, auto)
    local was = read_state("gamemode", "off") == "on"
    if on == was then return end -- explicit state, never a blind toggle (keeps DND/wallpaper in sync)
    if on and read_state("studymode", "off") == "on" then
        if auto then return end -- a game can't start in Study Mode anyway; don't fight it
        OB.set_study_mode(false)
    end
    hl.config({
        animations = { enabled = not on },
        decoration = {
            blur = { enabled = not on },
            shadow = { enabled = not on },
            dim_inactive = not on,
        },
    })
    if on then hl.config({ decoration = { glow = { enabled = false } } }) end
    write_state("gamemode", on and "on" or "off")
    write_state("gamemode-auto", (on and auto) and "yes" or "no")
    -- back from Game Mode: effects exactly as their switches say (effects.lua)
    if not on and OB.effects_apply then OB.effects_apply() end
    -- dnd.lock: a quick on/off used to overlap, and Do Not Disturb stayed on for good.
    -- Do Not Disturb and the wallpaper are restored exactly as they were: if DND was already on,
    -- Game Mode leaves it on when it ends; the wallpaper path is saved before it's cleared.
    if on then
        hl.exec_cmd("sh -c 'cd " .. st .. " && exec 9>dnd.lock && flock -w 5 9; if [ \"$(dms ipc call notifications getDoNotDisturb)\" = false ]; then dms ipc call notifications enableDoNotDisturbIndefinitely && touch gm-dnd; fi; exec 9>&-; " ..
            "dms ipc call wallpaper get > gm-wallpaper; dms ipc call wallpaper clear'")
    else
        hl.exec_cmd("sh -c 'cd " .. st .. " && exec 9>dnd.lock && flock -w 5 9; if [ -e gm-dnd ]; then dms ipc call notifications disableDoNotDisturb; rm -f gm-dnd; fi; exec 9>&-; " ..
            "w=$(cat gm-wallpaper 2>/dev/null); [ -f \"$w\" ] && dms ipc call wallpaper set \"$w\"; rm -f gm-wallpaper'")
    end
end
function OB.toggle_game_mode()
    OB.set_game_mode(read_state("gamemode", "off") ~= "on")
end
-- Same id across `hyprctl reload`, new for every session: this Hyprland's pid + the boot
do
    local function first(p) local f = io.open(p); local v = f and f:read("l") or ""; if f then f:close() end; return v end
    OB.session_id = (first("/proc/self/stat"):match("^%d+") or "") .. "-" .. first("/proc/sys/kernel/random/boot_id")
end
local same_session = read_state("session-id", "") == OB.session_id
write_state("session-id", OB.session_id)
-- never start a session in Game Mode or Study Mode (a config reload keeps Study Mode: the focus timer may be running)
if read_state("gamemode", "off") == "on" then write_state("gamemode", "off") end
if not same_session and read_state("studymode", "off") == "on" then write_state("studymode", "off") end

-- Which windows are games, and each game's own profile (monitor, refresh rate, VRR, downloads): games.lua
local games = OB_GAMES -- loaded by hyprland.lua
local is_game = games.is_game
local function is_fullscreen(w) return ((w.fullscreen or 0) & 2) ~= 0 end
local fs_games = {} -- address -> does this fullscreen game want Game Mode?
local function auto_check()
    local want = false
    for _, gm in pairs(fs_games) do want = want or gm end
    if not next(fs_games) then games.stop() end
    if want then
        OB.set_game_mode(true, true)
    elseif read_state("gamemode-auto", "no") == "yes" then
        OB.set_game_mode(false)
    end
end
local function track(w)
    if not w or not w.address then return end
    if is_game(w) and is_fullscreen(w) then
        fs_games[w.address] = games.profile(w).game_mode == "on"
        games.start(w)
    else
        fs_games[w.address] = nil
    end
    auto_check()
end
hl.on("window.open", function(w)
    if w and w.address and is_game(w) then games.opened(w) end
    track(w)
end)
hl.on("window.fullscreen", track)
hl.on("window.close", function(w)
    if w and w.address and fs_games[w.address] ~= nil then fs_games[w.address] = nil; auto_check() end
end)

------------------------------------------------------------------
-- Study Mode: DND on, Games shelf empty, game launchers and games closed on sight,
-- instant replay paused. Off again restores DND exactly as it was.
------------------------------------------------------------------
local BLOCKED = { "^steam$", "^steam_app_", "^gamescope", "heroic", "lutris", "epicgameslauncher", "legendary", "%.exe$", "fortnite" }
local function is_blocked(w)
    local c = string.lower(w.class or w.initial_class or "")
    for _, pat in ipairs(BLOCKED) do if c:find(pat) then return true end end
    return false
end
local function close_blocked(w)
    if w and w.address and read_state("studymode", "off") == "on" and is_blocked(w) then
        hl.dispatch(hl.dsp.window.close({ window = "address:" .. w.address }))
        return true
    end
end
-- A close request sent during the open event itself is ignored by some apps, so wait a moment
hl.on("window.open", function(w)
    if not (w and w.address and read_state("studymode", "off") == "on" and is_blocked(w)) then return end
    local addr = w.address
    hl.timer(function()
        for _, x in ipairs(hl.get_windows() or {}) do
            if x.address == addr and close_blocked(x) then
                notify("Study Mode is on", "Games are blocked until you turn it off (Super+Shift+F).", "school")
            end
        end
    end, { timeout = 400, type = "oneshot" })
end)

function OB.set_study_mode(on)
    local was = read_state("studymode", "off") == "on"
    if on == was then return end
    if on then OB.set_game_mode(false) end
    write_state("studymode", on and "on" or "off")
    if on then
        hl.exec_cmd("sh -c 'cd " .. st .. " && exec 9>dnd.lock && flock -w 5 9; if [ \"$(dms ipc call notifications getDoNotDisturb)\" = false ]; then dms ipc call notifications enableDoNotDisturbIndefinitely && touch sm-dnd; fi; exec 9>&-; " ..
            "/usr/libexec/obsidian-bloom/replay stop'")
        for _, w in ipairs(hl.get_windows() or {}) do close_blocked(w) end
        notify("Study Mode on", "Notifications muted, games blocked, instant replay paused.", "school")
    else
        hl.exec_cmd("sh -c 'cd " .. st .. " && exec 9>dnd.lock && flock -w 5 9; if [ -e sm-dnd ]; then dms ipc call notifications disableDoNotDisturb; rm -f sm-dnd; fi; exec 9>&-; " ..
            "/usr/libexec/obsidian-bloom/replay start'")
        notify("Study Mode off", "Everything is back as it was.", "school")
    end
end
function OB.study_mode_on() return read_state("studymode", "off") == "on" end
function OB.toggle_study_mode()
    OB.set_study_mode(read_state("studymode", "off") ~= "on")
end

------------------------------------------------------------------
-- Day / night: manual toggle; swaps Hyprland colors, DMS, GTK and kitty together
------------------------------------------------------------------
function OB.set_mode(mode)
    write_state("mode", mode)
    dofile("/usr/share/obsidian-bloom/themes/" .. mode .. "/hypr-colors.lua")
    if OB.effects_apply then OB.effects_apply() end -- the theme reset bar/glow colours; effects pick the mode's
    local dark = mode == "night"
    hl.exec_cmd("dms ipc call theme " .. (dark and "dark" or "light"))
    hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme " .. (dark and "prefer-dark" or "default"))
    hl.exec_cmd("/usr/libexec/obsidian-bloom/apply-mode " .. mode)
    hl.exec_cmd("sh -c 'sleep 0.3; /usr/libexec/obsidian-bloom/gtk-session'")  -- GTK icons follow the mode
    hl.exec_cmd("/usr/libexec/obsidian-bloom/mode-wallpaper " .. mode)  -- day/night wallpaper pair
end
function OB.toggle_mode()
    -- Animated: the obDayNight DMS plugin freezes the screens, calls OB.set_mode underneath, then reveals
    hl.exec_cmd("/usr/libexec/obsidian-bloom/mode-swap toggle")
end

------------------------------------------------------------------
-- Wallpaper: a different one from the set at each login (paused in Game Mode)
------------------------------------------------------------------
hl.on("hyprland.start", function()
    hl.exec_cmd("/usr/libexec/obsidian-bloom/next-wallpaper")
    -- DMS remembers light/dark on its own; bring it, GTK and kitty in line with the saved mode at login
    local mode = read_state("mode", "night")
    local dms = mode == "night" and "dark" or "light"
    hl.exec_cmd("sh -c 'for i in $(seq 30); do dms ipc call theme " .. dms .. " >/dev/null 2>&1 && break; sleep 0.5; done'")
    hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme " .. (mode == "night" and "prefer-dark" or "default"))
    hl.exec_cmd("/usr/libexec/obsidian-bloom/apply-mode " .. mode)
end)

------------------------------------------------------------------
-- Keys for the glue
------------------------------------------------------------------
-- (keys for these live in hyprland.lua, with descriptions, so the Super+/ cheat sheet lists them)
-- Keyboard snapping (Windows-style): Super+Left/Right = half of the screen, same gaps as snap-assist
local function snap_half(side)
    local w = hl.get_active_window()
    local m = hl.get_active_monitor()
    if not w or not m then return end
    local s = (m.scale and m.scale > 0) and m.scale or 1
    local r = m.reserved or { top = 0, right = 0, bottom = 0, left = 0 }
    local FRAME, GAP, BAR = 16, 12, 30  -- BAR: hyprbars' title bar, drawn above the window's own box
    local ax = m.x + r.left + FRAME
    local ay = m.y + r.top + FRAME + BAR
    local aw = m.width / s - r.left - r.right - 2 * FRAME
    local ah = m.height / s - r.top - r.bottom - 2 * FRAME - BAR
    local half = math.floor((aw - GAP) / 2)
    local x = side == "left" and ax or ax + half + GAP
    local target = "address:" .. w.address
    if w.fullscreen and w.fullscreen ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = target }))
    end
    if OB.unmark_maximized then OB.unmark_maximized(target) end
    hl.dispatch(hl.dsp.window.resize({ x = half, y = math.floor(ah), window = target }))
    hl.dispatch(hl.dsp.window.move({ x = math.floor(x), y = math.floor(ay), window = target }))
end
OB.snap_half = snap_half

-- Alt+Tab / Alt+Shift+Tab: next/previous window, raised to the front (Hyprland has no switcher UI yet)
-- Alt+Tab / Alt+Shift+Tab, Windows-style: most recently used window first, across all monitors
-- (each monitor is its own workspace, so Hyprland's per-workspace cycle found nothing to switch to).
-- Pressing Tab again within a moment keeps walking back through the same snapshot, like holding Alt.
local switcher = { list = nil, idx = 0, gen = 0 }
local function switch_window(step)
    if not switcher.list then
        local wins = {}
        for _, x in ipairs(hl.get_windows() or {}) do
            local ws = x.workspace
            local usable = ws and (not ws.special or ws.name == MIN_WS)
            if x.mapped and usable and x.class ~= "" then table.insert(wins, x) end
        end
        table.sort(wins, function(a, b) return (a.focus_history_id or 99) < (b.focus_history_id or 99) end)
        switcher.list, switcher.idx = wins, 0
    end
    local n = #switcher.list
    if n < 2 then
        -- a lone window: nothing to switch to, but if it's minimized, Alt+Tab brings it back
        local only = switcher.list[1]
        switcher.list = nil
        if only and only.workspace and only.workspace.name == MIN_WS then
            hl.dispatch(hl.dsp.focus({ window = only }))
        end
        return
    end
    switcher.idx = (switcher.idx + step) % n
    local w = switcher.list[switcher.idx + 1]
    hl.dispatch(hl.dsp.focus({ window = w }))  -- a minimized window comes back via window.active
    hl.dispatch(hl.dsp.window.bring_to_top())
    switcher.gen = switcher.gen + 1
    local gen = switcher.gen
    hl.timer(function() if switcher.gen == gen then switcher.list = nil end end, { timeout = 900, type = "oneshot" })
end
OB.switch_window = switch_window

-- Super+Down, Windows-style: a maximized window is restored first, otherwise it minimizes (with the genie)
function OB.super_down()
    local w = hl.get_active_window()
    if not w then return end
    if OB.is_maximized and OB.is_maximized(w) then
        OB.maximize(w, "unset")
    else
        OB.minimize(w)
    end
end

return OB
