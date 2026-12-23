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
    return class:match("^steam_app_") or class:match("^gamescope") or class:lower():match("fortnite") or class:lower():match("%.exe$")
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

-- The usable area of a monitor in global layout coordinates (minus bars/reserved space)
local function area(m)
    local sc = (m.scale and m.scale > 0) and m.scale or 1
    local r = m.reserved or {}
    local l, t = r.left or 0, r.top or 0
    return m.x + l, m.y + t, m.width / sc - l - (r.right or 0), m.height / sc - t - (r.bottom or 0)
end

-- The window's centre lies on the monitor it belongs to
local function on_its_monitor(w)
    local m = w.monitor and monitor_named(w.monitor.name)
    if not m then return true end
    local ax, ay, aw, ah = area(m)
    local cx, cy = w.at.x + w.size.x / 2, w.at.y + w.size.y / 2
    return cx >= ax and cx < ax + aw and cy >= ay and cy < ay + ah
end

hl.on("window.close", function(w)
    if not w or disabled() or skip(w.class) or not w.floating then return end
    local ws = w.workspace
    if ws and ws.special then return end -- minimized: keep the last visible spot
    local mon = w.monitor
    local maximized = w.fullscreen == 1 or (OB and OB.is_maximized and OB.is_maximized(w))
    local prev = saved[w.class]
    local rb = OB and OB.restore_box and OB.restore_box(w.address)
    if maximized and rb then
        -- the restore box from before it was maximized (maximize.lua keeps it)
        saved[w.class] = { mon = mon and mon.name or "", x = rb.x, y = rb.y, w = rb.w, h = rb.h, max = true }
    elseif maximized and prev then
        -- keep the restore size from before it was maximized
        saved[w.class] = { mon = mon and mon.name or prev.mon, x = prev.x, y = prev.y, w = prev.w, h = prev.h, max = true }
    elseif not maximized and w.fullscreen == 0 and w.size.x >= 120 and w.size.y >= 80 and on_its_monitor(w) then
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
        -- after the move above, so the restore box is the saved one and it maximizes on the right monitor
        local addr = w.address
        hl.timer(function() if OB and OB.maximize then OB.maximize(addr, "set") end end, { timeout = 60, type = "oneshot" })
    end
end)

-- Safety net (2026-12-11, seen on real hardware): windows came back from maximized, or opened, tiny and on the
-- wrong monitor (centred in one monitor's own coordinates but placed in global ones). After a window opens or
-- leaves maximized: if it's off its monitor, centre it there; if un-maximizing left it uselessly small, give it
-- a normal size (70% x 75% of the screen). Windows already in a sane spot are never touched.
local function fit(addr, grow)
    local w
    for _, o in ipairs(hl.get_windows() or {}) do
        if o.address == addr then w = o end
    end
    if not w or not w.floating or (w.fullscreen or 0) ~= 0 or skip(w.class) then return end
    if w.workspace and w.workspace.special then return end
    local m = w.monitor and monitor_named(w.monitor.name)
    if not m then return end
    local ax, ay, aw, ah = area(m)
    local ww, wh, resized = w.size.x, w.size.y, false
    if grow and (ww < aw * 0.4 or wh < ah * 0.4) then
        ww, wh, resized = math.floor(aw * 0.7), math.floor(ah * 0.75), true
    end
    -- never bigger than the area once the title bar (30) and borders (2+2) are counted
    ww, wh = math.min(ww, math.floor(aw) - 4), math.min(wh, math.floor(ah) - 34)
    local inside = on_its_monitor(w)
    local x, y = w.at.x, w.at.y
    if not inside or resized then
        x, y = math.floor(ax + (aw - ww) / 2), math.floor(ay + (ah - wh) / 2)
    end
    -- the whole window, title bar included, stays on its monitor (2026-12-16: an app opening larger than the
    -- screen was shrunk but kept its off-screen corner, e.g. kitty at -652,-300)
    x = math.max(math.floor(ax) + 2, math.min(x, math.floor(ax + aw - ww) - 2))
    y = math.max(math.floor(ay) + 32, math.min(y, math.floor(ay + ah - wh) - 2))
    if x == w.at.x and y == w.at.y and ww == w.size.x and wh == w.size.y then return end
    local t = "address:" .. addr
    if ww ~= w.size.x or wh ~= w.size.y then
        hl.dispatch(hl.dsp.window.resize({ x = ww, y = wh, window = t }))
    end
    hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = t }))
end

local was_max = {}
hl.on("window.fullscreen", function(w)
    if not w or not w.address then return end
    local addr, fs = w.address, w.fullscreen or 0
    if fs == 0 and was_max[addr] then
        hl.timer(function() fit(addr, true) end, { timeout = 120, type = "oneshot" })
    end
    was_max[addr] = (fs == 1) or nil
end)
hl.on("window.open", function(w)
    if not w or not w.address then return end
    local addr = w.address
    hl.timer(function() fit(addr, false) end, { timeout = 150, type = "oneshot" })
end)
hl.on("window.close", function(w)
    if w and w.address then was_max[w.address] = nil end
end)
