-- Obsidian Bloom: per-game profiles. When a game starts it moves to the gaming monitor; while it is full screen the
-- monitor runs at its fastest rate, adaptive sync and Game Mode follow the game's own switches, and game downloads
-- pause. Everything goes back when the last full-screen game is gone.
-- Settings: ~/.config/obsidian-bloom/games.conf, written by the Games shelf's right-click menu (game-profile), read
-- again every time a game opens:
--   [default]              applies to every game
--   monitor = main         main (the fastest one) | keep | an output name such as DP-2
--   refresh = max          max | keep
--   vrr = on               on | off
--   game_mode = on         on | off
--   pause_downloads = on   on | off
--   tearing = auto         auto | on | off: show frames without waiting for the screen. auto = only with VRR off, and in
--                          Fortnite (above the screen's rate it still saves a little delay). Never for a game in HDR:
--                          every frame's commit fails then ("Invalid argument") and the game drops to about 10 fps.
--   [steam_app_1091500]    the same keys for one game (window class, or its name in lower case without spaces)

local G = {}
local CONF = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/obsidian-bloom/games.conf"
local DEFAULT = { monitor = "main", refresh = "max", vrr = "on", game_mode = "on", pause_downloads = "on", tearing = "auto" }
local DOWNLOADS = "/usr/libexec/obsidian-bloom/game-downloads "

local function read_conf()
    local sections, cur = {}, nil
    local f = io.open(CONF)
    if not f then return sections end
    for line in f:lines() do
        local s = line:match("^%s*%[(.-)%]%s*$")
        local k, v = line:match("^%s*([%w_]+)%s*=%s*(%S+)%s*$")
        if s then
            cur = s:lower(); sections[cur] = sections[cur] or {}
        elseif k and cur then
            sections[cur][k] = v
        end
    end
    f:close()
    return sections
end

-- Steam/Proton (steam_app_*), gamescope, and Wine/Proton games from Heroic or a script (class *.exe); any window that
-- marks itself as a game (content type, which browsers and video players don't set to "game"); and any window class
-- with a section of its own in games.conf
function G.is_game(w)
    local c = string.lower(w.class or w.initial_class or "")
    if c:find("^steam_app_") or c:find("^gamescope") or c:find("%.exe$") or c:find("fortnite") then return true end
    if w.content_type == "game" then return true end
    return c ~= "" and c ~= "default" and read_conf()[c] ~= nil
end

local function squeeze(s) return (s:lower():gsub("[^%w]", "")) end

function G.profile(w)
    local class = string.lower(w.class or w.initial_class or "")
    local conf, p = read_conf(), {}
    local own = conf[class]
    if not own and not class:find("^steam_app_") then
        -- Epic games are stored by name: "rocketleague" matches the window class rocketleague.exe. Longest name wins.
        local best = 0
        for name, s in pairs(conf) do
            local n = squeeze(name)
            if name ~= "default" and #n >= 3 and #n > best and squeeze(class):find(n, 1, true) then own, best = s, #n end
        end
    end
    for k, v in pairs(DEFAULT) do p[k] = (own and own[k]) or (conf.default and conf.default[k]) or v end
    return p
end

local function fastest(m)
    local best = m.refresh_rate
    for _, mode in ipairs(m.available_modes or {}) do
        if mode.width == m.width and mode.height == m.height and mode.refresh_rate > best then best = mode.refresh_rate end
    end
    return best
end

local function gaming_monitor(want)
    local best, rate
    for _, m in ipairs(hl.get_monitors() or {}) do
        if m.name == want then return m end
        local r = fastest(m)
        if not best or r > rate then best, rate = m, r end
    end
    return best -- "main", or an output that isn't connected any more
end

-- A game's first window: onto its monitor before it goes full screen, so it picks up that screen's size
function G.opened(w)
    local p = G.profile(w)
    set_tearing(w, p)
    if p.monitor == "keep" then return end
    local m = gaming_monitor(p.monitor)
    if m and w.monitor and w.monitor.name ~= m.name then
        hl.dispatch(hl.dsp.window.move({ monitor = m.name, window = "address:" .. w.address }))
    end
end

-- With VRR on the screen already waits for the game, so tearing only shows cut lines. Set on the window itself, so it also
-- overrides a game that asks for tearing on its own.
local before
function G.tears(w, p)
    if p.tearing ~= "auto" then return p.tearing == "on" end
    local class = string.lower(w.class or w.initial_class or "")
    if class:find("fortnite") then return true end
    local vrr = before and before.vrr or hl.get_config("misc.vrr")
    return p.vrr == "off" or vrr == 0
end

local function set_tearing(w, p)
    hl.dispatch(hl.dsp.window.set_prop({ prop = "immediate", value = G.tears(w, p) and "1" or "0", window = "address:" .. w.address }))
end

-- before: what to put back: { vrr, monitor, rate, paused }

local function set_rate(m, rate)
    hl.monitor({ output = m.name, mode = string.format("%dx%d@%.3f", m.width, m.height, rate),
        position = string.format("%dx%d", m.x, m.y), scale = m.scale })
end

function G.start(w)
    local p = G.profile(w)
    set_tearing(w, p)
    if before then return end
    before = { vrr = hl.get_config("misc.vrr") }
    if p.vrr == "off" then hl.config({ misc = { vrr = 0 } }) end
    local m = w.monitor and hl.get_monitor(w.monitor.name)
    if m and p.refresh == "max" and fastest(m) > m.refresh_rate + 1 then
        before.monitor, before.rate = m.name, m.refresh_rate
        set_rate(m, fastest(m))
    end
    if p.pause_downloads == "on" then before.paused = true; hl.exec_cmd(DOWNLOADS .. "pause") end
end

function G.stop()
    if not before then return end
    local b = before
    before = nil
    if b.vrr ~= nil then hl.config({ misc = { vrr = b.vrr } }) end
    local m = b.monitor and hl.get_monitor(b.monitor)
    if m then set_rate(m, b.rate) end
    if b.paused then hl.exec_cmd(DOWNLOADS .. "resume") end
end

-- A crash or logout in the middle of a game must not leave downloads paused
hl.on("hyprland.start", function() hl.exec_cmd(DOWNLOADS .. "resume") end)

return G
