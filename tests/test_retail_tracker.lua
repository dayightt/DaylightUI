-- The quest tracker on retail. Until Daylight UI's list can stand with the game's
-- dungeon and Mythic+ block, the game's own tracker is left whole there: never
-- emptied, hidden or made click-through, so a dungeon keeps its scenario block.
local stub = require("stub")
local QW = require("questworld")

local function load(game, spec)
    local world = QW.world(spec or { quests = {} })
    local DUI = stub.Load({ game = game, quests = true, before = world })
    return DUI, stub.quests
end
local function page(id)
    for _, p in ipairs(stub.quests.OPTIONS.pages) do if p.id == id then return p end end
end

T.test("retail tracker: the game's tracker is set up whole and stays visible, Daylight UI's list stays off", function()
    local DUI, ns = load("retail")
    T.falsy(ns.Blizzard.starved, "never emptied")
    T.eq(ns.Blizzard.Starve(), false, "asked again: still not")
    for _, name in ipairs({ "AddContainer", "AssignModulesOrder", "SetModuleContainer" }) do
        T.eq(ObjectiveTrackerManager[name], QW.originals[name], name .. " is the game's")
    end
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    QW.TrackerInit()
    T.truthy(ObjectiveTrackerManager.containers[ObjectiveTrackerFrame], "the game's tracker has its container")
    T.eq(ObjectiveTrackerFrame:GetAlpha(), 1, "visible")
    T.truthy(ObjectiveTrackerFrame:IsMouseEnabled(), "clickable")
    T.falsy(DUI.questsOwnTracker, "other modules place the game's tracker")
    T.falsy(_G.DaylightUIQuestTracker and DaylightUIQuestTracker:IsShown(), "Daylight UI's list not shown")
    T.falsy(ns.Tracker.Wanted())
    T.isnil((ns.Blizzard.Check()), "nothing for the watchdog to report")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail tracker: a fight and a boss with the game's tracker up, no error", function()
    load("retail", { quests = { { id = 1, title = "Stew", objectives = { { text = "Meat", have = 1, need = 4 } } } } })
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    stub.EnterCombat(); stub.SetRestriction("Encounter", true); stub.RunTimers()
    stub.FireEvent("QUEST_WATCH_LIST_CHANGED"); stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    stub.SetRestriction("Encounter", false); stub.LeaveCombat(); stub.RunTimers()
    T.eq(ObjectiveTrackerFrame:GetAlpha(), 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail tracker: its options page is left off, the other quest pages stay", function()
    load("retail")
    T.truthy(page("tracker").hidden and page("tracker").hidden(), "tracker page hidden")
    T.falsy(page("map").hidden and page("map").hidden())
end)

T.test("forever: Daylight UI's tracker still takes the game's place", function()
    local DUI, ns = load("forever")
    T.truthy(ns.Blizzard.starved)
    T.eq(DUI.questsOwnTracker, true)
    T.truthy(ns.Tracker.Wanted())
    T.falsy(page("tracker").hidden and page("tracker").hidden())
end)
