-- Obsidian Bloom: apps reopen where you left them (position, size, monitor, maximized).
-- Saved per app class when its window closes, in ~/.local/state/obsidian-bloom/window-positions.
-- New apps (nothing saved yet) still open centered. Off switch: touch ~/.local/state/obsidian-bloom/no-window-memory

local STATE = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom"
local FILE = STATE .. "/window-positions"
local CASCADE = 32 -- a second window of the same app opens offset, like Windows does

local function disabled()
    local f = io.open(STATE .. "/no-window-memory")
    if f then f:close(); return true end
    return false
end

-- Apps that manage their own placement or shouldn't be remembered
local function skip(class)
    if not class or class == "" then return true end
    return class:match("^steam_app_") or class:match("^gamescope") or class:lower():match("fortnite")
        or class:match("^dev%.duxlabs%.shell") or class:match("^com%.danklinux%.dms")
        or class:match("^xdg%-desktop%-portal") or class:match("^org%.freedesktop%.impl%.portal")
end

local saved = {}
do
    local f = io.open(FILE)
    if f then
        for line in f:lines() do
            local class, mon, x, y, w, h, max = line:match("^(%S+)\t(%S+)\t(-?%d+)\t(-?%d+)\t(%d+)\t(%d+)\t(%d)$")
            if class then
                saved[class] = { mon = mon, x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h), max = max == "1" }
            end
        end
        f:close()
    end
end

local function write_all()
    local tmp = FILE .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then return end
    for class, p in pairs(saved) do
        f:write(string.format("%s\t%s\t%d\t%d\t%d\t%d\t%d\n", class, p.mon, p.x, p.y, p.w, p.h, p.max and 1 or 0))
    end
    f:close()
    os.rename(tmp, FILE)
end

local function monitor_named(name)
    for _, m in ipairs(hl.get_monitors()) do
        if m.name == name then return m end
    end
end

hl.on("window.close", function(w)
    if not w or disabled() or skip(w.class) or not w.floating then return end
    local ws = w.workspace
    if ws and ws.special then return end -- minimized: keep the last visible spot
    local mon = w.monitor
    local maximized = w.fullscreen == 1
    local prev = saved[w.class]
    if maximized and prev then
        -- keep the restore size from before it was maximized
        saved[w.class] = { mon = mon and mon.name or prev.mon, x = prev.x, y = prev.y, w = prev.w, h = prev.h, max = true }
    elseif not maximized and w.fullscreen == 0 and w.size.x >= 120 and w.size.y >= 80 then
        saved[w.class] = { mon = mon and mon.name or "", x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y, max = false }
    else
        return
    end
    write_all()
end)

hl.on("window.open", function(w)
    if not w or disabled() or skip(w.class) or not w.floating then return end
    local p = saved[w.class]
    if not p then return end
    -- Only restore onto a monitor that's still connected and still contains the spot
    local m = monitor_named(p.mon)
    if not m or p.x < m.x or p.y < m.y or p.x >= m.x + m.width or p.y >= m.y + m.height then return end
    local x, y = p.x, p.y
    -- Cascade if another window of this app already sits there
    for _, o in ipairs(hl.get_windows()) do
        if o.address ~= w.address and o.class == w.class and o.at.x == x and o.at.y == y then
            x, y = x + CASCADE, y + CASCADE
        end
    end
    hl.dispatch(hl.dsp.window.resize({ x = p.w, y = p.h, window = w }))
    hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = w }))
    if p.max then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = w }))
    end
end)
