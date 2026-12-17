-- Obsidian Bloom: effects catalog (backlog 0c, the owner 2026-12-11: "a large catalog, each toggleable in settings").
-- Every effect is plain Hyprland config applied at runtime, so "off" costs nothing (the setting simply isn't on).
-- Defaults reproduce the look shipped before the catalog; new effects start off.
-- State: ~/.local/state/obsidian-bloom/effects ("id=1" / "id=0" per line, only for effects the user changed).
-- UI: the obEffects DMS plugin (control-center tile + Settings page) calls OB.set_effect(id, on).
-- Game Mode switches blur/shadows/dim/animations off on its own; when it ends, OB.effects_apply() puts back exactly
-- what the switches say. Day/night swaps re-apply too, since the theme files reset colours.

OB = OB or {}

local STATE = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom"
local FILE = STATE .. "/effects"

local function mode()
    local f = io.open(STATE .. "/mode")
    local m = f and f:read("l") or "night"
    if f then f:close() end
    return m == "day" and "day" or "night"
end

-- Title bar base colours per mode (same RGB as themes/<mode>/hypr-colors.lua; only the alpha changes)
local BAR = { night = { rgb = "17141D", alpha = "d1", frosted = "9e" }, day = { rgb = "FFFFFF", alpha = "c7", frosted = "99" } }
local GLOW = { night = "rgba(A020F054)", day = "rgba(C9A6F273)" }
-- Glow colours follow the song when song colours are on (song-colors.lua sets OB.song_rgb = "RRGGBB")
local function glow()
    if OB.song_rgb then return "rgba(" .. OB.song_rgb .. (mode() == "day" and "73" or "54") .. ")" end
    return GLOW[mode()]
end
local function faint() return "rgba(" .. (OB.song_rgb or "A020F0") .. "1f)" end

local function hyprbars(cfg)
    if hl.plugin and hl.plugin.hyprbars then hl.config({ plugin = { hyprbars = cfg } }) end
end

-- id, name, description, default, apply(on)
OB.EFFECTS = {
    { id = "focus_glow", name = "Glow around the focused window", desc = "Purple light around the window you're using.", default = true,
      apply = function(on) hl.config({ decoration = { shadow = { color = on and glow() or "rgba(00000066)" } } }) end },
    { id = "dim_inactive", name = "Dim unfocused windows", desc = "Windows you're not using are slightly darker.", default = true,
      apply = function(on) hl.config({ decoration = { dim_inactive = on } }) end },
    { id = "bloom_open", name = "Bloom when windows open", desc = "Windows grow in with a soft spring instead of just fading in.", default = true,
      apply = function(on)
          if on then hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.5, spring = "bloomSpring", style = "popin 92%" })
          else hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.5, bezier = "easeOut", style = "popin 100%" }) end
      end },
    { id = "border_drift", name = "Drifting border light", desc = "The focused window's purple border slowly rotates.", default = true,
      apply = function(on) hl.animation({ leaf = "borderangle", enabled = on, speed = 70, bezier = "smooth", style = "loop" }) end },
    { id = "blur_popups", name = "Blur behind menus", desc = "Right-click menus and popups are frosted glass.", default = true,
      apply = function(on) hl.config({ decoration = { blur = { popups = on } } }) end },
    { id = "frosted_bars", name = "Frosted title bars", desc = "Title bars become more see-through, with the blur showing.", default = false,
      apply = function(on)
          local b = BAR[mode()]
          hyprbars({ bar_color = "rgba(" .. b.rgb .. (on and b.frosted or b.alpha) .. ")", bar_blur = true })
      end },
    { id = "glass_inactive", name = "Glassy unfocused windows", desc = "Unfocused windows turn 8% see-through over blur.", default = false,
      apply = function(on) hl.config({ decoration = { inactive_opacity = on and 0.92 or 1.0 } }) end },
    { id = "glass_rim", name = "Light rim on glass", desc = "A thin inner highlight along window edges, like light on glass.", default = false,
      apply = function(on)
          hl.config({ decoration = { glow = { enabled = on, range = 3, render_power = 3,
              color = mode() == "day" and "rgba(FFFFFF66)" or "rgba(FFFFFF24)",
              color_inactive = mode() == "day" and "rgba(FFFFFF33)" or "rgba(FFFFFF10)" } } })
      end },
    { id = "faint_glow_all", name = "Faint glow on every window", desc = "Unfocused windows get a faint purple halo so they don't vanish on black.", default = true,
      apply = function(on) hl.config({ decoration = { shadow = { color_inactive = on and faint() or "rgba(00000066)" } } }) end },
    { id = "song_colors", name = "Colours follow the music", desc = "Borders, glow, bar and dock take the colour of the album art that's playing (Voltage or any player). Holds still in Game Mode.", default = false,
      apply = function(on)   -- the ob-song-colors service reads this switch live
          local f = io.open(STATE .. "/song-colors", "w")
          if f then f:write(on and "on\n" or "off\n"); f:close() end
      end },
    { id = "acrylic_noise", name = "Acrylic grain", desc = "Fine grain in frosted glass, like Windows' acrylic.", default = false,
      apply = function(on) hl.config({ decoration = { blur = { noise = on and 0.045 or 0.0117 } } }) end },
    { id = "vibrant_glass", name = "Vibrant glass", desc = "Colours behind frosted glass come through stronger.", default = false,
      apply = function(on) hl.config({ decoration = { blur = { vibrancy = on and 0.5 or 0.2 } } }) end },
    { id = "deep_blur", name = "Deeper blur", desc = "Softer, stronger frosting (a little more GPU).", default = false,
      apply = function(on) hl.config({ decoration = { blur = { size = on and 12 or 8, passes = on and 4 or 3 } } }) end },
}

local by_id = {}
for _, e in ipairs(OB.EFFECTS) do by_id[e.id] = e end

local chosen = {} -- id -> bool (only what the user changed)
local function load()
    chosen = {}
    local f = io.open(FILE)
    if not f then return end
    for line in f:lines() do
        local id, v = line:match("^([%w_]+)=([01])$")
        if id and by_id[id] then chosen[id] = v == "1" end
    end
    f:close()
end
local function save()
    os.execute("mkdir -p '" .. STATE .. "'")
    local tmp = FILE .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then return end
    for _, e in ipairs(OB.EFFECTS) do
        if chosen[e.id] ~= nil then f:write(e.id .. "=" .. (chosen[e.id] and "1" or "0") .. "\n") end
    end
    f:close()
    os.rename(tmp, FILE)
end

function OB.effect_on(id)
    local e = by_id[id]
    if not e then return false end
    if chosen[id] == nil then return e.default end
    return chosen[id]
end

-- The switches' UI (obEffects plugin) reads this: one JSON file with every effect and its current state
local function json_str(v) return '"' .. tostring(v):gsub('\\', '\\\\'):gsub('"', '\\"') .. '"' end
local function write_catalog()
    local parts = {}
    for _, e in ipairs(OB.EFFECTS) do
        parts[#parts + 1] = string.format('{"id":%s,"name":%s,"desc":%s,"default":%s,"on":%s}',
            json_str(e.id), json_str(e.name), json_str(e.desc), tostring(e.default), tostring(OB.effect_on(e.id)))
    end
    local tmp = STATE .. "/effects.json.tmp"
    local f = io.open(tmp, "w")
    if not f then return end
    f:write('{"effects":[' .. table.concat(parts, ",") .. ']}\n')
    f:close()
    os.rename(tmp, STATE .. "/effects.json")
end

local function game_mode()
    local f = io.open(STATE .. "/gamemode")
    local v = f and f:read("l")
    if f then f:close() end
    return v == "on"
end

-- Apply every effect as the switches say (skipped in Game Mode; Game Mode's exit calls this)
function OB.effects_apply()
    if game_mode() then return end
    for _, e in ipairs(OB.EFFECTS) do pcall(e.apply, OB.effect_on(e.id)) end
end

-- Re-apply one effect as its switch says (song-colors.lua: glow colours changed); no-op in Game Mode
function OB.effect_reapply(id)
    if by_id[id] and not game_mode() then pcall(by_id[id].apply, OB.effect_on(id)) end
end

function OB.set_effect(id, on)
    if not by_id[id] then return end
    load() -- another session/tool may have written
    chosen[id] = on and true or false
    if chosen[id] == by_id[id].default then chosen[id] = nil end -- back to default: forget it
    save()
    write_catalog()
    if not game_mode() then pcall(by_id[id].apply, OB.effect_on(id)) end
end

-- All effects on/off at once (the tile's "All" switch); "off" = the plain, quiet look
function OB.set_all_effects(on)
    for _, e in ipairs(OB.EFFECTS) do chosen[e.id] = on and true or false end
    save()
    write_catalog()
    OB.effects_apply()
end

function OB.reset_effects()
    chosen = {}
    save()
    write_catalog()
    OB.effects_apply()
end

load()
os.execute("mkdir -p '" .. STATE .. "'")
write_catalog()
OB.effects_apply()

return OB
