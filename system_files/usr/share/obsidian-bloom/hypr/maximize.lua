-- Obsidian Bloom: Windows-style maximize (backlog 0, 2026-12-16).
-- Hyprland's own "maximized" is a fullscreen state: the window moves to the fullscreen layer, so a floating
-- window drawn on top of it got no clicks until Alt+Tab (seen 2026-12-11: KWrite over the maximized Claude app).
-- Here maximize = resize the floating window to its monitor's usable area and remember the restore box; the
-- window stays an ordinary floating window, so draw order and input order always agree.
-- State: the window tag "ob-max" (hyprbars reads it to put the controls in the bar) + a restore box per address.
-- Real fullscreen (Super+F, games) is untouched.

OB = OB or {}
local TAG = "ob-max"
local BAR = 30    -- hyprbars bar_height: the bar is drawn above the window's own box
local BORDER = 2  -- general.border_size

local restore = {} -- address -> { x, y, w, h }

local function target(w) return "address:" .. w.address end

local function find(addr)
    if not addr then return hl.get_active_window() end
    if type(addr) ~= "string" then return addr end
    if not addr:match("^address:") then addr = "address:" .. addr end
    return hl.get_window(addr)
end

local function has_tag(w)
    for _, t in ipairs(w.tags or {}) do
        if t == TAG then return true end
    end
    return false
end

-- Usable area of the window's monitor (minus the DMS bar and other reserved space), global coordinates
local function usable(w)
    local m = (w.monitor and hl.get_monitor(w.monitor.name)) or hl.get_active_monitor()
    if not m then return end
    local sc = (m.scale and m.scale > 0) and m.scale or 1
    local r = m.reserved or {}
    local l, t = r.left or 0, r.top or 0
    return m.x + l, m.y + t, m.width / sc - l - (r.right or 0), m.height / sc - t - (r.bottom or 0)
end

-- The window box that makes bar + border exactly fill the usable area
local function max_box(w)
    local ax, ay, aw, ah = usable(w)
    if not ax then return end
    return math.floor(ax + BORDER), math.floor(ay + BAR + BORDER), math.floor(aw - 2 * BORDER), math.floor(ah - BAR - 2 * BORDER)
end

local function place(w, x, y, ww, wh)
    hl.dispatch(hl.dsp.window.resize({ x = ww, y = wh, window = target(w) }))
    hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = target(w) }))
end

local function tag(w, on)
    hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. TAG, window = target(w) }))
end

-- Maximized = tagged AND still filling the area (a window dragged/snapped away no longer counts)
function OB.is_maximized(addr)
    local w = find(addr)
    if not w or not has_tag(w) then return false end
    local x, y, ww, wh = max_box(w)
    return x ~= nil and math.abs(w.at.x - x) <= 2 and math.abs(w.at.y - y) <= 2
        and math.abs(w.size.x - ww) <= 2 and math.abs(w.size.y - wh) <= 2
end

-- Forget the maximized state without moving the window (snap/drag already moved it)
function OB.unmark_maximized(addr)
    local w = find(addr)
    if w and has_tag(w) then tag(w, false) end
end

local function set(w)
    if not w.floating then hl.dispatch(hl.dsp.window.float({ action = "set", window = target(w) })) end
    if not OB.is_maximized(w) then
        restore[w.address] = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y }
    end
    local x, y, ww, wh = max_box(w)
    if not x then return end
    place(w, x, y, ww, wh)
    tag(w, true)
end

local function unset(w)
    tag(w, false)
    local r = restore[w.address]
    restore[w.address] = nil
    local ax, ay, aw, ah = usable(w)
    if not ax then return end
    if not r or r.w >= aw - 8 or r.h >= ah - BAR - 8 then
        -- nothing sensible to go back to (opened maximized): 70% x 75%, centred
        local ww, wh = math.floor(aw * 0.7), math.floor(ah * 0.75)
        r = { w = ww, h = wh, x = math.floor(ax + (aw - ww) / 2), y = math.floor(ay + (ah - wh) / 2) }
    end
    place(w, r.x, r.y, r.w, r.h)
end

-- action: "toggle" (default), "set" or "unset"; addr: window address or nil for the active window
function OB.maximize(addr, action)
    local w = find(addr)
    if not w then return end
    action = action or "toggle"
    -- Coming from Hyprland's own maximized/fullscreen state: leave it first, then maximize our way
    if (w.fullscreen or 0) ~= 0 then
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = target(w) }))
        if (w.fullscreen or 0) & 2 ~= 0 then
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "unset", window = target(w) }))
        end
        if action == "unset" then return end
        local a = w.address
        hl.timer(function() local x = find(a); if x then set(x) end end, { timeout = 40, type = "oneshot" })
        return
    end
    local on = OB.is_maximized(w)
    if action == "set" or (action == "toggle" and not on) then
        set(w)
    elseif on or has_tag(w) then
        unset(w)
    end
end

-- Called by snap-assist when a drag ends outside any snap zone. A maximized window dragged by its bar goes
-- back to its restore size, under the cursor at the same relative spot (like Windows; applied on release).
function OB.after_drag(addr)
    local w = find(addr)
    if not w or not has_tag(w) or OB.is_maximized(w) then return end
    tag(w, false)
    local r = restore[w.address]
    restore[w.address] = nil
    if not r then return end
    local c = hl.get_cursor_pos()
    local fx = (c.x - w.at.x) / math.max(1, w.size.x)
    local x = math.floor(c.x - r.w * math.min(math.max(fx, 0.05), 0.95))
    local y = math.floor(c.y + BAR / 2)
    local ax, ay, aw, ah = usable(w)
    if ax then
        x = math.max(ax, math.min(x, math.floor(ax + aw - r.w)))
        y = math.max(ay + BAR, math.min(y, math.floor(ay + ah - r.h)))
    end
    place(w, x, y, r.w, r.h)
end

-- The restore box of a maximized window (positions.lua saves it when the window closes)
function OB.restore_box(addr)
    return restore[addr]
end

-- Apps that ask to be maximized (double-click on their own title bar, browsers restoring state, ...) land in
-- Hyprland's fullscreen-maximized state; convert those to ours so the click-through bug can't come back.
hl.on("window.fullscreen", function(w)
    if not w or not w.address then return end
    if (w.fullscreen or 0) == 1 then
        local a = w.address
        hl.timer(function()
            local x = find(a)
            if x and (x.fullscreen or 0) == 1 then OB.maximize(x, "set") end
        end, { timeout = 30, type = "oneshot" })
    end
end)

-- Monitors added/removed or the bar's reserved space changed: refit maximized windows
hl.on("monitor.layout_changed", function()
    hl.timer(function()
        for _, w in ipairs(hl.get_windows() or {}) do
            if has_tag(w) and (w.fullscreen or 0) == 0 then
                local x, y, ww, wh = max_box(w)
                if x then place(w, x, y, ww, wh) end
            end
        end
    end, { timeout = 200, type = "oneshot" })
end)

-- Forget closed windows a moment later (positions.lua reads the restore box in its own close handler)
hl.on("window.close", function(w)
    if not w or not w.address then return end
    local a = w.address
    hl.timer(function() restore[a] = nil end, { timeout = 1000, type = "oneshot" })
end)

return OB
