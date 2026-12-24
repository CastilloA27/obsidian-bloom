-- Obsidian Bloom: focus timer (the owner's pick 2026-12-23). Counts down in the top island and runs Study Mode with it:
-- starting turns Study Mode on, the end (or Stop) turns it off again, but only if the timer was what turned it on.
-- State: ~/.local/state/obsidian-bloom/focus.json, read by the island and the Study Mode tile (Services/ObFocusTimer.qml).
--   {"state":"idle|running|paused|done","ends":<epoch s>,"left":<s while paused>,"total":<s>,"study":<timer owns Study Mode>}
--    "kind" is "sprint" or "break" (a break follows a sprint started with one; Study Mode is off during it).
-- Every sprint of 5 minutes or more is written to focus-log.jsonl ({"id","k","m":<minutes>,"at":<epoch s>}), finished or
-- stopped early, for the owner's college tracker ("Charge to 110") to import. The tracker can also run the timer itself
-- through focus-request.json (Services/ObFocusTimer.qml checks it and calls the functions here).
-- API: OB.focus_start(minutes, break_minutes), OB.focus_pause() (toggles), OB.focus_add(minutes), OB.focus_stop()

OB = OB or {}
local FILE = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/obsidian-bloom/focus.json"
local LOG = FILE:gsub("focus%.json$", "focus-log.jsonl")
local MAX = 6 * 3600
local MIN_LOG = 5 -- minutes; shorter sprints don't count (the tracker's own rule)
local t = { state = "idle", ends = 0, left = 0, total = 0, rest = 0, kind = "sprint", study = false, session = OB.session_id or "" }
local gen = 0 -- a newer timer makes older pending checks do nothing

local function save()
    local f = io.open(FILE .. ".new", "w")
    if not f then return end
    f:write(string.format('{"state":"%s","ends":%d,"left":%d,"total":%d,"rest":%d,"kind":"%s","study":%s,"session":"%s"}\n',
        t.state, t.ends, t.left, t.total, t.rest, t.kind, tostring(t.study), t.session))
    f:close()
    os.rename(FILE .. ".new", FILE) -- never a half-written file for the island to read
end

local function release_study()
    if t.study then t.study = false; OB.set_study_mode(false) end
end

local function log_sprint(seconds)
    local mins = math.floor(seconds / 60 + 0.01)
    if t.kind ~= "sprint" or mins < MIN_LOG then return end
    local f = io.open(LOG, "a")
    if not f then return end
    f:write(string.format('{"id":"%d-%d","k":"sprint","m":%d,"at":%d}\n', os.time(), math.random(1000000), mins, os.time()))
    f:close()
end

local function log_unfinished()
    if t.state == "running" then log_sprint(t.total - math.max(0, t.ends - os.time())) end
    if t.state == "paused" then log_sprint(t.total - t.left) end
end

-- An alarm the owner set: heard and seen even in Do Not Disturb, and it stays until dismissed (2026-12-23: a silent end
-- cost a break). The shell lets this app name through Do Not Disturb (dms-patches/focus-timer.py).
local function alarm(title, body)
    hl.exec_cmd("sh -c '/usr/libexec/obsidian-bloom/ob-sound focus-done & " ..
        "notify-send -u critical -a \"Obsidian Bloom Timer\" -i alarm-symbolic \"" .. title .. "\" \"" .. body .. "\"'")
end

local arm
local function start_break()
    local s = t.rest
    t.state, t.kind, t.rest = "running", "break", 0
    t.total, t.left, t.ends = s, s, os.time() + s
    save(); arm()
end

local function finish()
    local mins = math.floor(t.total / 60 + 0.5)
    if t.kind == "break" then
        t.state, t.left, t.kind = "idle", 0, "sprint"
        gen = gen + 1
        save()
        alarm("Break over", "Start the next sprint when you are ready.")
        return
    end
    log_sprint(t.total)
    t.state, t.left = "done", 0
    release_study()
    save()
    alarm("Focus time is up", mins .. (mins == 1 and " minute" or " minutes") .. " done. " ..
        (t.rest > 0 and "Your break has started: " .. math.floor(t.rest / 60 + 0.5) .. " min." or "Take a break."))
    gen = gen + 1
    local mine = gen
    hl.timer(function()
        if mine ~= gen or t.state ~= "done" then return end
        if t.rest > 0 then return start_break() end
        t.state = "idle"; save()
    end, { timeout = t.rest > 0 and 3000 or 8000, type = "oneshot" })
end

-- Wall clock, checked at least every 20 s, so a suspended PC can't stretch the countdown
arm = function()
    gen = gen + 1
    local mine = gen
    local function check()
        if mine ~= gen or t.state ~= "running" then return end
        local left = t.ends - os.time()
        if left <= 0 then return finish() end
        hl.timer(check, { timeout = math.min(left, 20) * 1000, type = "oneshot" })
    end
    check()
end

function OB.focus_start(minutes, break_minutes)
    local s = math.floor((tonumber(minutes) or 25) * 60 + 0.5)
    s = math.max(1, math.min(MAX, s))
    log_unfinished() -- a sprint cut short by a new one still counts
    t.kind = "sprint"
    t.rest = math.max(0, math.min(3600, math.floor((tonumber(break_minutes) or 0) * 60 + 0.5)))
    if OB.study_mode_on and not OB.study_mode_on() then
        OB.set_study_mode(true)
        t.study = true
    end
    t.state, t.total, t.left, t.ends = "running", s, s, os.time() + s
    save(); arm()
end

function OB.focus_pause()
    if t.state == "running" then
        t.left = math.max(1, t.ends - os.time())
        t.state = "paused"
        gen = gen + 1
        save()
    elseif t.state == "paused" then
        t.ends = os.time() + t.left
        t.state = "running"
        save(); arm()
    end
end

function OB.focus_add(minutes)
    if t.state ~= "running" and t.state ~= "paused" then return end
    local d = math.floor((tonumber(minutes) or 5) * 60)
    local left = t.state == "running" and t.ends - os.time() or t.left
    d = math.min(d, MAX - left)
    t.total, t.left, t.ends = t.total + d, t.left + d, t.ends + d
    save()
    if t.state == "running" then arm() end
end

function OB.focus_stop()
    if t.state == "idle" then return end
    gen = gen + 1
    log_unfinished()
    t.state, t.left, t.rest, t.kind = "idle", 0, 0, "sprint"
    release_study()
    save()
end

-- A config reload in the same session picks the countdown up again; a new session starts without one
local f = io.open(FILE)
if f then
    local s = f:read("a") or ""; f:close()
    local st, ses = s:match('"state":"(%a+)"'), s:match('"session":"([^"]*)"')
    if (st == "running" or st == "paused") and ses == t.session and ses ~= "" then
        t.state = st
        for _, k in ipairs({ "ends", "left", "total", "rest" }) do t[k] = tonumber(s:match('"' .. k .. '":(%d+)')) or 0 end
        t.study = s:match('"study":true') ~= nil
        t.kind = s:match('"kind":"break"') and "break" or "sprint"
    end
end
save()
local rq = io.open((FILE:gsub("focus%.json$", "focus-request.json")), "a") -- it has to exist for the shell to watch it
if rq then rq:close() end
if t.state == "running" then arm() end
