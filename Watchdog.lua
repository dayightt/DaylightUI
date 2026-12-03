-- Notices when another addon quietly undoes something Daylight UI set up: puts
-- the game's quest tracker back, hides a frame of Daylight UI's. Each part
-- registers a check of what has to stay true, and the checks run at calm
-- moments only (a few seconds after login, after an addon loads late, after a
-- zone change, after a fight), never in a fight and never every frame.
-- A break that can be put right is put right without a word. One that can't,
-- or keeps coming back, gets one chat line a session naming the addon when
-- the game can tell which one it was, and a line in /dui bug.

local _, DUI = ...
local L = DUI.L

local Watchdog = {}
DUI.Watchdog = Watchdog

Watchdog.DELAY = 2   -- seconds after a trigger, so a burst of events looks once
Watchdog.LOGIN = 5   -- after login or a reload, once every addon has set itself up
Watchdog.AGAIN = 3   -- breaks put right this often in a session get reported anyway
Watchdog.EVENTS = { "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED" }

Watchdog.parts, Watchdog.order = {}, {}
-- This session's breaks: key -> { count, what, by, told }.
Watchdog.seen = {}

local function ours(name) return name == "DaylightUI" or string.find(name, "^DaylightUI_") ~= nil end

-- The addon that last wrote t[key], when it isn't Daylight UI or the game.
-- The client keeps the writer of every value (issecurevariable), so a function
-- another addon put back on a game table names it.
function Watchdog.Owner(t, key)
    if type(issecurevariable) ~= "function" or type(t) ~= "table" then return nil end
    local ok, secure, by = pcall(issecurevariable, t, key)
    if ok and not secure and type(by) == "string" and by ~= "" and not ours(by) then return by end
    return nil
end

-- spec: { label = translated name for the chat line ("quest tracker"),
--   check = function() returning nil when all is well, or
--     what (English, for /dui bug), by (the addon, or nil), mend (a function, or nil) }
function Watchdog.Register(key, spec)
    if not Watchdog.parts[key] then Watchdog.order[#Watchdog.order + 1] = key end
    Watchdog.parts[key] = spec
end

local function check(spec)
    local what, by, mend
    DUI.SafeCall(function() what, by, mend = spec.check() end)
    return what, by, mend
end

local function tell(key, spec, rec)
    if rec.told then return end
    rec.told = true
    if rec.by then
        DUI.Print(string.format(L["%s is getting in the way of Daylight UI's %s. Turning one of them off and typing /reload fixes it."],
            rec.by, spec.label))
    else
        DUI.Print(string.format(L["Another addon is getting in the way of Daylight UI's %s. /dui bug lists your addons for a bug report."],
            spec.label))
    end
end

function Watchdog.Look()
    Watchdog.pending = nil
    -- After the fight PLAYER_REGEN_ENABLED looks again.
    if InCombatLockdown() then return end
    for _, key in ipairs(Watchdog.order) do
        local spec = Watchdog.parts[key]
        local what, by, mend = check(spec)
        if what then
            local rec = Watchdog.seen[key] or { count = 0 }
            Watchdog.seen[key] = rec
            rec.count, rec.what, rec.by = rec.count + 1, what, by or rec.by
            local still = true
            if mend then
                DUI.SafeCall(mend)
                local again, by2 = check(spec)
                still = again ~= nil
                rec.by = rec.by or by2
            end
            if still or rec.count >= Watchdog.AGAIN then tell(key, spec, rec) end
        end
    end
end

function Watchdog.Soon(delay)
    if Watchdog.pending or #Watchdog.order == 0 then return end
    Watchdog.pending = true
    C_Timer.After(delay or Watchdog.DELAY, function() DUI.SafeCall(Watchdog.Look) end)
end

-- One line for /dui bug, English: it's read by whoever works on the bug.
function Watchdog.Summary()
    local out = {}
    for _, key in ipairs(Watchdog.order) do
        local rec = Watchdog.seen[key]
        if rec then
            out[#out + 1] = string.format("%s: %s%s, %dx", key, rec.what, rec.by and (" by " .. rec.by) or "", rec.count)
        end
    end
    return out
end

DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function(_, isLogin, isReload)
    if isLogin or isReload then
        Watchdog.ready = true
        Watchdog.Soon(Watchdog.LOGIN)
    end
end)
-- An addon loaded on demand later can still undo something.
DUI.RegisterEvent("ADDON_LOADED", function()
    if Watchdog.ready then Watchdog.Soon() end
end)
for _, e in ipairs(Watchdog.EVENTS) do
    DUI.RegisterEvent(e, function() if Watchdog.ready then Watchdog.Soon() end end)
end
