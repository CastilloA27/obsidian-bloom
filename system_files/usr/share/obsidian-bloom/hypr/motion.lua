-- Obsidian Bloom: animation packs. One switch changes how the whole desktop moves: windows, minimize, dock,
-- notification island, popups, day/night. "bloom" is the owner's own picks from the motion picker and the default.
-- State: ~/.local/state/obsidian-bloom/motion (the pack's name). The shell pieces (dock, island, day/night) and the
-- Effects page read motion-pack.json next to it, written here. UI: the obEffects plugin calls OB.set_motion(id).

OB = OB or {}
local STATE = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom"

local SLOW = tonumber(os.getenv("OB_SLOWMO") or "") or 1   -- test sessions only: everything n times slower, for recording

hl.curve("bloomSpring", { type = "spring", mass = 1, stiffness = 200 / SLOW ^ 2, damping = 24 / SLOW })  -- soft, hardly any overshoot (owner's pick F)
hl.curve("easeOut",     { type = "bezier", points = { {0.16, 1}, {0.3, 1} } })
hl.curve("easeIn",      { type = "bezier", points = { {0.5, 0}, {0.75, 0} } })
hl.curve("smooth",      { type = "bezier", points = { {0.4, 0}, {0.2, 1} } })
hl.curve("silk",        { type = "bezier", points = { {0.25, 0.1}, {0.1, 1} } })

-- windows: speed is in 100 ms units (2.5 = 250 ms). genie: plugins/genie/geometry.hpp STune. dock: height response s,
-- damping, width delay ms, width response s, damping; dockOut/swap: ms. neck: island-neck.py tune. shell: DMS settings.
local PACKS = {
    { id = "bloom", name = "Bloom", desc = "Liquid and springy.",
      open = { speed = 2.5, spring = "bloomSpring", style = "popin 60%" }, plain = { speed = 2.5, bezier = "easeOut", style = "popin 100%" },
      close = { speed = 2.4, bezier = "easeIn", style = "popin 70%" }, move = { speed = 3, bezier = "easeOut" },
      fadeIn = { speed = 2.5, bezier = "easeOut" }, fadeOut = { speed = 2.4, bezier = "easeIn" },
      layerIn = { speed = 3, bezier = "easeOut", style = "fade" }, layerOut = { speed = 2, bezier = "easeIn", style = "fade" },
      genie = { minimizeMs = 520, restoreMs = 640, damping = 0.72, sag = 34, drip = 95 },
      dock = "0.34,0.58,50,0.34,0.72", dockOut = 400, swap = 1300, neck = {},
      shell = { popoutAnimationDuration = 420, modalAnimationDuration = 250, springBounce = 2 } },
    { id = "snap", name = "Snap", desc = "Near-instant, no bounce.",
      open = { speed = 1.2, bezier = "easeOut", style = "popin 92%" }, plain = { speed = 1.2, bezier = "easeOut", style = "popin 100%" },
      close = { speed = 0.9, bezier = "easeOut", style = "popin 95%" }, move = { speed = 1.2, bezier = "easeOut" },
      fadeIn = { speed = 1, bezier = "easeOut" }, fadeOut = { speed = 0.9, bezier = "easeOut" },
      layerIn = { speed = 1, bezier = "easeOut", style = "fade" }, layerOut = { speed = 0.8, bezier = "easeOut", style = "fade" },
      genie = { minimizeMs = 200, restoreMs = 220, damping = 0.99, sag = 0, drip = 20 },
      dock = "0.15,0.95,0,0.15,0.95", dockOut = 150, swap = 500,
      neck = { pause = 0, drop = 60, stemR = 0.14, stemD = 0.95, card = 70, cardR = 0.15, cardD = 0.95, wide = 10, wideR = 0.15, wideD = 0.95, out = 150 },
      shell = { popoutAnimationDuration = 150, modalAnimationDuration = 120, springBounce = 0 } },
    { id = "silk", name = "Silk", desc = "Slow and calm.",
      open = { speed = 4.5, bezier = "silk", style = "popin 85%" }, plain = { speed = 4.5, bezier = "silk", style = "popin 100%" },
      close = { speed = 3.6, bezier = "smooth", style = "popin 88%" }, move = { speed = 4.8, bezier = "silk" },
      fadeIn = { speed = 4.2, bezier = "silk" }, fadeOut = { speed = 3.6, bezier = "smooth" },
      layerIn = { speed = 4.5, bezier = "silk", style = "fade" }, layerOut = { speed = 3.2, bezier = "smooth", style = "fade" },
      genie = { minimizeMs = 760, restoreMs = 860, damping = 0.99, sag = 0, drip = 80 },
      dock = "0.52,0.98,70,0.56,0.98", dockOut = 620, swap = 2000,
      neck = { pause = 180, drop = 340, stemR = 0.6, stemD = 0.95, card = 380, cardR = 0.6, cardD = 0.95, wide = 100, wideR = 0.6, wideD = 0.95, out = 620 },
      shell = { popoutAnimationDuration = 620, modalAnimationDuration = 420, springBounce = 0 } },
}

local by_id = {}
for _, p in ipairs(PACKS) do by_id[p.id] = p end

local function read_pack()
    local f = io.open(STATE .. "/motion")
    local id = f and f:read("l")
    if f then f:close() end
    return by_id[id or ""] or by_id.bloom
end
local pack = read_pack()

local function anim(leaf, a)
    hl.animation({ leaf = leaf, enabled = true, speed = a.speed * SLOW, bezier = a.bezier, spring = a.spring, style = a.style })
end

-- "Bloom when windows open" (effects.lua) switches between the pack's own opening and a plain fade
function OB.motion_windows_in(bloom) anim("windowsIn", bloom and pack.open or pack.plain) end

local function apply()
    OB.motion_windows_in(not OB.effect_on or OB.effect_on("bloom_open"))
    anim("windowsOut", pack.close); anim("windowsMove", pack.move)
    anim("fadeIn", pack.fadeIn);    anim("fadeOut", pack.fadeOut)
    anim("layersIn", pack.layerIn); anim("layersOut", pack.layerOut)
    if hl.plugin and hl.plugin.genie and hl.plugin.genie.tune then 
        hl.plugin.genie.tune(pack.genie)
        if SLOW > 1 then hl.plugin.genie.tune({ slow = SLOW }) end
    end
end

local function json(v)
    if type(v) == "table" then
        local parts = {}
        if #v > 0 then
            for _, x in ipairs(v) do parts[#parts + 1] = json(x) end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        for k, x in pairs(v) do parts[#parts + 1] = json(k) .. ":" .. json(x) end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    return type(v) == "string" and '"' .. v .. '"' or tostring(v)
end

local function publish()
    local list = {}
    for _, p in ipairs(PACKS) do list[#list + 1] = { id = p.id, name = p.name, desc = p.desc } end
    local tmp = STATE .. "/motion-pack.json.tmp"
    local f = io.open(tmp, "w")
    if not f then return end
    f:write(json({ id = pack.id, packs = list, dock = pack.dock, dockOut = pack.dockOut, swap = pack.swap, neck = pack.neck }), "\n")
    f:close()
    os.rename(tmp, STATE .. "/motion-pack.json")
end

function OB.set_motion(id)
    if not by_id[id] then return end
    pack = by_id[id]
    local f = io.open(STATE .. "/motion", "w")
    if f then f:write(id, "\n"); f:close() end
    apply()
    publish()
    -- DMS keeps its own copy of these, so they only need setting on a change
    for k, v in pairs(pack.shell) do
        if k:find("Duration") then v = math.floor(v * SLOW) end
        hl.exec_cmd("dms ipc call settings set " .. k .. " " .. v)
    end
end

-- The same in every pack
anim("fadeDim", { speed = 3, bezier = "smooth" })
anim("border", { speed = 3, bezier = "smooth" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 70, bezier = "smooth", style = "loop" }) -- 7 s idle drift
hl.animation({ leaf = "workspaces", enabled = false })  -- single desktop
apply()
publish()
-- At login the genie plugin is only there once the config has loaded (on a reload it already is). Not a bare timer:
-- `Hyprland --verify-config` has no event loop and crashes on one.
hl.on("hyprland.start", function() hl.timer(apply, { timeout = 500, type = "oneshot" }) end)
