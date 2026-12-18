-- Song colours: the PC's accent follows the album art of what's playing (Voltage, or any MPRIS player).
-- /usr/libexec/obsidian-bloom/ob-song-colors (a user service) picks the colours and fades them in by calling
-- OB.song_accent("RRGGBB", "RRGGBB") a few times a second; OB.song_accent(nil) goes back to the theme.
-- Touches: the focused window's border gradient, the focus glow and the faint glow on unfocused windows.
-- Game Mode: the daemon holds still, and nothing here re-applies effects while it's on.
local OB = _G.OB

OB.song_rgb = nil      -- "RRGGBB" while a song colour is applied
OB.song_rgb2 = nil     -- second gradient stop

local function valid(h) return type(h) == "string" and h:match("^%x%x%x%x%x%x$") ~= nil end

local function apply_border()
    if not OB.song_rgb then return end
    hl.config({ general = { col = {
        active_border = { colors = { "rgba(" .. OB.song_rgb .. "ff)", "rgba(" .. (OB.song_rgb2 or OB.song_rgb) .. "ff)" }, angle = 45 },
    } } })
end

function OB.song_accent(rgb, rgb2)
    if rgb ~= nil and not valid(rgb) then return end
    if rgb2 ~= nil and not valid(rgb2) then rgb2 = nil end
    OB.song_rgb, OB.song_rgb2 = rgb, rgb2
    if rgb then
        apply_border()
    else  -- back to the theme's own colours
        local f = io.open((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/mode")
        local m = f and f:read("l") or "night"
        if f then f:close() end
        dofile("/usr/share/obsidian-bloom/themes/" .. (m == "day" and "day" or "night") .. "/hypr-colors.lua")
    end
    if OB.effect_reapply then
        OB.effect_reapply("focus_glow")
        OB.effect_reapply("faint_glow_all")
    end
end

-- Day/night reloads the theme colours (and the effects); put the song's border back on top
-- (loading this file again must not wrap the wrapper)
OB._set_mode_plain = OB._set_mode_plain or OB.set_mode
function OB.set_mode(m)
    OB._set_mode_plain(m)
    apply_border()
end

-- A config reload (DMS triggers one whenever its theme changes, i.e. on every song colour) starts Lua fresh:
-- the daemon keeps the current colour in song-accent ("RRGGBB RRGGBB"), so put it straight back.
do
    local st = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/"
    local function read(name)
        local f = io.open(st .. name)
        local v = f and f:read("l")
        if f then f:close() end
        return v
    end
    local saved = read("song-colors") == "on" and read("song-accent")
    local a, b = (saved or ""):match("^(%x%x%x%x%x%x) (%x%x%x%x%x%x)$")
    if a then OB.song_accent(a, b) end
end
