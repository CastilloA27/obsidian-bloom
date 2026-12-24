-- Obsidian Bloom: where new windows open (the owner, 2026-12-23: no more jumping between monitors or odd sizes).
-- An app opens at one normal size, centred on the screen the mouse is on, and nothing is remembered once it's closed.
-- Maximize and minimize keep their own sizes (maximize.lua, glue.lua). Dialogs keep their size and open over their app.
-- The box is set before the window appears (plugins/genie: opening, open_at), so nothing moves afterwards.

local W, H = 0.70, 0.75   -- share of the screen; the same as un-maximizing a window that has no earlier size
local CASCADE = 32        -- a window that would exactly cover another one opens offset, like Windows does

-- Apps that manage their own placement
local function skip(class)
    if not class or class == "" then return true end
    return class:match("^steam_app_") or class:match("^gamescope") or class:lower():match("fortnite") or class:lower():match("%.exe$")
        or class:match("^dev%.duxlabs%.shell") or class:match("^com%.danklinux%.dms")
        or class:match("^xdg%-desktop%-portal") or class:match("^org%.freedesktop%.impl%.portal")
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

-- Little tools that look silly big, and windows that float above others: they keep the size they ask for
local function keeps_size(w)
    local class, title = (w.class or ""):lower(), (w.title or ""):lower()
    if class == "steam" and title ~= "steam" then return true end -- friends list, chats, settings
    return class:match("calc") or class:match("polkit") or class:match("pinentry") or class:match("colou?rchooser")
        or class:match("colou?r%-?picker") or class == "hyprland-share-picker"
        or title:match("picture.in.picture") or (class:match("voltage") and title:match("mini"))
end

-- A visible window already has its corner here (within a few pixels)
local function taken(x, y, addr)
    for _, o in ipairs(hl.get_windows() or {}) do
        local ws = o.workspace
        if o.address ~= addr and o.at and math.abs(o.at.x - x) < 6 and math.abs(o.at.y - y) < 6 and not (ws and ws.special) then
            return true
        end
    end
    return false
end

hl.on("window.open_early", function(w)
    local g = hl.plugin and hl.plugin.genie
    if not w or skip(w.class) or not (g and g.opening) then return end
    local o = g.opening(w)
    if not o then return end
    if o.kind == "dialog" then g.open_over_parent(w); return end
    local m = w.monitor and monitor_named(w.monitor.name)
    if o.kind ~= "app" or not m or keeps_size(w) then return end
    local ax, ay, aw, ah = area(m)
    local function size(share, room, min, max)
        local v = math.max(share * room, min)
        return math.floor(math.min(v, max > 0 and max or v, room))
    end
    local ww, wh = size(W, aw - 4, o.minw, o.maxw), size(H, ah - 34, o.minh, o.maxh) -- borders 2+2, title bar 30
    local x, y = math.floor(ax + (aw - ww) / 2), math.floor(ay + 30 + (ah - 30 - wh) / 2)
    for _ = 1, 12 do
        if not taken(x, y, w.address) then break end
        if x + CASCADE + ww > ax + aw - 2 or y + CASCADE + wh > ay + ah - 2 then break end
        x, y = x + CASCADE, y + CASCADE
    end
    g.open_at(w, x - m.x, y - m.y, ww, wh)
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
