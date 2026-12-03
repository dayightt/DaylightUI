local stub = require("stub")
local QW = require("questworld")

-- The watchdog (Watchdog.lua) with the quest tracker's checks: another addon
-- undoing what Daylight UI set up is put right or reported in chat.

local QUESTS = { quests = { QW.quest(101, "Wolves", { objectives = { { text = "Wolf slain: 1/8" } } }) } }

local function load()
    local world = QW.world(QUESTS)
    local DUI = stub.Load({ quests = true, before = function() world() end })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
    stub.chat = {}
    return DUI, stub.quests
end

local function said(text) return stub.ChatContains(text) end
local function lines()
    local n = 0
    for _, m in ipairs(stub.chat) do if string.find(m, "quest tracker", 1, true) then n = n + 1 end end
    return n
end

-- Another addon putting the game's setup function back before the game runs it.
local function putBack(addon)
    ObjectiveTrackerManager.AddContainer = QW.originals.AddContainer
    stub.Mark(ObjectiveTrackerManager, "AddContainer", addon)
end

T.test("watchdog: all well, nothing said", function()
    local DUI = load()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(DaylightUIQuestTracker:IsShown(), "the tracker is up")
    DUI.Watchdog.Look()
    T.eq(lines(), 0)
    T.eq(#DUI.Watchdog.Summary(), 0)
    T.falsy(string.find(DUI.BugReport.Setup(), "undone", 1, true))
end)

T.test("watchdog: an addon bringing the game's tracker back is named in chat once", function()
    local DUI = load()
    putBack("SomeTracker")
    QW.TrackerInit()
    ObjectiveTrackerFrame:SetAlpha(1)
    DUI.Watchdog.Look()
    T.truthy(said("SomeTracker"), "the addon is named")
    T.eq(ObjectiveTrackerFrame:GetAlpha(), 0, "the game's tracker is hidden again")
    T.eq(ObjectiveTrackerFrame:IsMouseEnabled(), false)
    DUI.Watchdog.Look()
    stub.FireEvent("ZONE_CHANGED_NEW_AREA"); stub.RunTimers()
    T.eq(lines(), 1, "said once a session")
    T.truthy(string.find(DUI.BugReport.Setup(), "set up by SomeTracker", 1, true), "in /dui bug")
end)

T.test("watchdog: found by itself after login, out of order with the game's setup", function()
    local world = QW.world(QUESTS)
    stub.Load({ quests = true, before = function() world() end })
    putBack("LateTracker")
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    QW.TrackerInit()   -- the game sets its tracker up after the world loads
    stub.RunTimers()
    T.truthy(said("LateTracker"))
end)

T.test("watchdog: an addon loading late is looked at too", function()
    local DUI = load()
    putBack("OnDemand")
    QW.TrackerInit()
    stub.FireEvent("ADDON_LOADED", "OnDemand")
    stub.RunTimers()
    T.truthy(said("OnDemand"))
end)

T.test("watchdog: the game's tracker turned visible is put right quietly, reported when it keeps happening", function()
    local DUI = load()
    ObjectiveTrackerFrame:SetAlpha(1)
    DUI.Watchdog.Look()
    T.eq(ObjectiveTrackerFrame:GetAlpha(), 0, "hidden again")
    T.eq(lines(), 0, "nothing said the first time")
    ObjectiveTrackerFrame:EnableMouse(true)
    DUI.Watchdog.Look()
    T.eq(ObjectiveTrackerFrame:IsMouseEnabled(), false, "click-through again")
    T.eq(ObjectiveTrackerFrame.Header:IsMouseEnabled(), false, "its header too")
    T.eq(lines(), 0)
    ObjectiveTrackerFrame:SetAlpha(1)
    DUI.Watchdog.Look()
    T.eq(lines(), 1, "third time: said")
    T.truthy(said("Another addon"), "no addon to name")
end)

T.test("watchdog: the tracker hidden by another addon comes back", function()
    local DUI, ns = load()
    DaylightUIQuestTracker:Hide()
    DUI.Watchdog.Look()
    T.truthy(DaylightUIQuestTracker:IsShown())
    T.eq(lines(), 0)
end)

T.test("watchdog: the tracker kept hidden by another addon is reported by name", function()
    local DUI = load()
    local h = DaylightUIQuestTracker
    h:Hide()
    h.Show = function() end
    stub.Mark(h, "Show", "Hider")
    DUI.Watchdog.Look()
    T.truthy(said("Hider"))
    h.Show = nil
end)

T.test("watchdog: the tracker moved into another frame goes back", function()
    local DUI = load()
    local other = CreateFrame("Frame", nil, UIParent)
    DaylightUIQuestTracker:SetParent(other)
    DUI.Watchdog.Look()
    T.eq(DaylightUIQuestTracker:GetParent(), UIParent)
    T.eq(lines(), 0)
end)

T.test("watchdog: never looks in a fight, looks once it ends", function()
    local DUI = load()
    stub.EnterCombat()
    putBack("FightTracker")
    QW.TrackerInit()
    DUI.Watchdog.Look()
    T.eq(lines(), 0, "nothing in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(said("FightTracker"))
end)

T.test("watchdog: the tracker away on purpose is left alone", function()
    local DUI, ns = load()
    ns.Tracker.instanceAway = true
    DaylightUIQuestTracker:Hide()
    DUI.Watchdog.Look()
    T.falsy(DaylightUIQuestTracker:IsShown(), "stays away")
    T.eq(lines(), 0)
    ns.Tracker.instanceAway = nil
end)

T.test("watchdog: the game's own tracker in use is not a break", function()
    local world = QW.world({ quests = QUESTS.quests, loaded = { "!KalielsTracker" } })
    local DUI = stub.Load({ quests = true, before = function() world() end })
    QW.TrackerInit()
    ObjectiveTrackerFrame:SetAlpha(1)
    DUI.Watchdog.Look()
    T.eq(lines(), 0)
    T.eq(ObjectiveTrackerFrame:GetAlpha(), 1)
end)
