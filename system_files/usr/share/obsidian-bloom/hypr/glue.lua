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

hl.on("window.minimize", function(w, minimized)
    if not w then return end
    if minimized then
        hl.dispatch(hl.dsp.window.move({ workspace = MIN_WS, follow = false, window = w }))
    end
end)

-- Activating a minimized window (dock click, Alt-Tab, notification) brings it back
hl.on("window.active", function(w)
    if not w then return end
    local ws = w.workspace
    if ws and ws.special and ws.name == MIN_WS then
        hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace(), follow = true, window = w }))
    end
    -- Floating desktop: the clicked/focused window comes to the front
    hl.dispatch(hl.dsp.window.bring_to_top())
end)

------------------------------------------------------------------
-- Placement: new floating windows open centered; dialogs stay over their parent
------------------------------------------------------------------
hl.window_rule({ name = "ob-center", match = { float = true }, center = true })

------------------------------------------------------------------
-- Game Mode: one toggle turns off blur, shadows, animations, dimming, notifications
------------------------------------------------------------------
function OB.set_game_mode(on)
    hl.config({
        animations = { enabled = not on },
        decoration = {
            blur = { enabled = not on },
            shadow = { enabled = not on },
            dim_inactive = not on,
        },
    })
    write_state("gamemode", on and "on" or "off")
    hl.exec_cmd("dms ipc call notifications toggleDoNotDisturb")
    hl.exec_cmd("dms ipc call wallpaper " .. (on and "clear" or "get") .. " >/dev/null")
end
function OB.toggle_game_mode()
    OB.set_game_mode(read_state("gamemode", "off") ~= "on")
end
if read_state("gamemode", "off") == "on" then write_state("gamemode", "off") end -- never start a session in Game Mode

------------------------------------------------------------------
-- Day / night: manual toggle; swaps Hyprland colors, DMS, GTK and kitty together
------------------------------------------------------------------
function OB.set_mode(mode)
    write_state("mode", mode)
    dofile("/usr/share/obsidian-bloom/themes/" .. mode .. "/hypr-colors.lua")
    local dark = mode == "night"
    hl.exec_cmd("dms ipc call theme " .. (dark and "dark" or "light"))
    hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme " .. (dark and "prefer-dark" or "default"))
    hl.exec_cmd("/usr/libexec/obsidian-bloom/apply-mode " .. mode)
end
function OB.toggle_mode()
    OB.set_mode(read_state("mode", "night") == "night" and "day" or "night")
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
hl.bind("SUPER + G",         function() OB.toggle_game_mode() end)
hl.bind("SUPER + SHIFT + D", function() OB.toggle_mode() end)
hl.bind("SUPER + down", function()
    local w = hl.get_active_window()
    if w then hl.dispatch(hl.dsp.window.move({ workspace = MIN_WS, follow = false, window = w })) end
end)

return OB
