local stub = require("stub")
local QW = require("questworld")
local SW = require("scenarioworld")

-- Work the quest list skips when nothing it reads has changed: retail's tracked
-- recipes, activities and endeavors, the pull's events in a key, and other
-- players' quest logs. Each test counts the work, and checks the list still
-- follows the game.

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function settle() for _ = 1, 3 do stub.RunTimers() end end

local function load(spec)
    stub.Load({ game = "retail", quests = true, before = SW.world(spec) })
    stub.FireEvent("PLAYER_ENTERING_WORLD"); settle()
    clean()
    return stub.quests
end
local function block(ns, key)
    for _, b in ipairs(ns.Tracker.shown) do if b.key == key then return b end end
end

-- Counts the client's own reads behind each list.
local function counters()
    local n = { recipes = 0, activities = 0, endeavors = 0 }
    local function count(t, name, key)
        local real = t[name]
        t[name] = function(...) n[key] = n[key] + 1; return real(...) end
    end
    count(C_TradeSkillUI, "GetRecipeSchematic", "recipes")
    count(C_PerksActivities, "GetPerksActivityInfo", "activities")
    count(C_NeighborhoodInitiative, "GetInitiativeTaskInfo", "endeavors")
    return n
end
local function zero(n) for k in pairs(n) do n[k] = 0 end end

local TRACKED = { instance = "Windrunner Spire", recipes = { 900 }, bags = { [11] = 3, [12] = 1, [13] = 0 },
                  activities = { 70 }, endeavors = { 80 } }
local function tracked()
    local spec = { scenario = SW.dungeon() }
    for k, v in pairs(TRACKED) do spec[k] = v end
    spec.bags = { [11] = 3, [12] = 1, [13] = 0 }
    return spec
end

T.test("quests speed: quest and dungeon progress reads no recipe, activity or endeavor again", function()
    local ns = load(tracked())
    T.truthy(block(ns, "recipe:900") and block(ns, "activity:70") and block(ns, "endeavor:80"))
    local n = counters()
    stub.EnterCombat(); settle()
    for i = 1, 5 do
        SW.state.scenario.criteria[3].have = i % 2
        stub.FireEvent("SCENARIO_CRITERIA_UPDATE"); settle()
        stub.FireEvent("QUEST_LOG_UPDATE"); settle()
    end
    stub.LeaveCombat(); settle()
    T.eq(n.recipes, 0, "recipes"); T.eq(n.activities, 0, "activities"); T.eq(n.endeavors, 0, "endeavors")
    T.truthy(block(ns, "recipe:900") and block(ns, "activity:70") and block(ns, "endeavor:80"), "all still listed")
    clean()
end)

T.test("quests speed: each list is read again after its own events, several at once too", function()
    local ns = load(tracked())
    local n = counters()
    -- Materials looted in a fight.
    stub.EnterCombat(); settle(); zero(n)
    SW.state.bags[11] = 7
    stub.FireEvent("BAG_UPDATE_DELAYED"); settle()
    T.eq(block(ns, "recipe:900").ach.objs[2].have, 8, "the new count shows")
    T.eq(n.recipes, 1); T.eq(n.activities, 0); T.eq(n.endeavors, 0)
    stub.LeaveCombat(); settle(); zero(n)
    -- A recipe tracked, an activity done and an endeavor dropped in the same frame.
    SW.state.recipes = { 900, 902 }
    SW.state.activities = {}
    SW.state.endeavors = { 80, 81 }
    stub.FireEvent("TRACKED_RECIPE_UPDATE", 902, true)
    stub.FireEvent("PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", 70, false)
    stub.FireEvent("INITIATIVE_TASKS_TRACKED_LIST_CHANGED", 81, true)
    settle()
    T.truthy(block(ns, "recipe:902")); T.isnil(block(ns, "activity:70")); T.truthy(block(ns, "endeavor:81"))
    -- Progress on an activity keeps the same list with another text.
    SW.state.activities = { 70 }
    stub.FireEvent("PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", 70, true); settle()
    local real = C_PerksActivities.GetPerksActivityInfo
    C_PerksActivities.GetPerksActivityInfo = function(id)
        local t = real(id)
        t.requirementsList[1].requirementText = "Win 3 / 5 battles"
        return t
    end
    stub.FireEvent("PERKS_ACTIVITIES_TRACKED_UPDATED"); settle()
    T.eq(block(ns, "activity:70").ach.objs[1].text, "Win 3/5 battles")
    clean()
end)

T.test("quests speed: every event of a kept list drops it, a loading screen drops them all", function()
    local ns = load(tracked())
    local n = counters()
    for event, ids in pairs(ns.Sections.DROPS) do
        zero(n)
        T.truthy(ns.Sections.EVENTS[event] ~= nil, event .. " is listened to")
        stub.FireEvent(event, 1, false)
        stub.FireEvent("QUEST_LOG_UPDATE"); settle()
        for _, id in ipairs(ids) do T.truthy(n[id] > 0, event .. ": " .. id .. " read again") end
    end
    clean()
end)

T.test("quests speed: a list the client couldn't fully tell is asked for again until it can", function()
    local info
    local spec = tracked()
    spec.also = function()
        info = C_PerksActivities.GetPerksActivityInfo
        C_PerksActivities.GetPerksActivityInfo = function() return nil end
    end
    local ns = load(spec)
    T.isnil(block(ns, "activity:70"), "nothing known yet")
    C_PerksActivities.GetPerksActivityInfo = info
    -- No event of its own says the data is in: any look finds it.
    stub.FireEvent("QUEST_LOG_UPDATE"); settle()
    T.truthy(block(ns, "activity:70"))
    clean()
end)

T.test("quests speed: a tracked collection still follows where the player stands", function()
    local spec = tracked()
    spec.appearances = { 60 }
    local ns = load(spec)
    local open = true
    C_ContentTracking.IsNavigable = function() return 0, open end
    stub.FireEvent("QUEST_LOG_UPDATE"); settle()
    local lines = #block(ns, "collect:0:60").ach.objs
    open = false
    stub.FireEvent("QUEST_LOG_UPDATE"); settle()
    T.eq(#block(ns, "collect:0:60").ach.objs, lines + 1, "no way there from here")
    clean()
end)

-- ---------------------------------------------------------------------
-- The pull in a key
-- ---------------------------------------------------------------------

local function upvalue(fn, name)
    for i = 1, 60 do
        local n, v = debug.getupvalue(fn, i)
        if n == nil then return nil end
        if n == name then return v end
    end
end

T.test("quests speed: the pull registers its events once, and again after it was gone", function()
    local ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(true), pull = { nameplate1 = 12 },
        key = { level = 12, affixes = { 9 }, limit = 1980, elapsed = 858, deaths = 0, lost = 0 } })
    DaylightUI:Set("Quests", "keyDetails", true); settle()
    local there = false
    local old = { UnitExists, UnitCanAttack, UnitAffectingCombat, UnitIsDead }
    table.insert(stub.onReset, 1, function() _G.UnitExists, _G.UnitCanAttack, _G.UnitAffectingCombat, _G.UnitIsDead = unpack(old) end)
    _G.UnitExists = function(u) if u == "nameplate1" then return there end return old[1](u) end
    _G.UnitCanAttack = function(a, u) if u == "nameplate1" then return true end return old[2](a, u) end
    _G.UnitAffectingCombat = function(u) if u == "nameplate1" then return true end return old[3](u) end
    _G.UnitIsDead = function(u) if u == "nameplate1" then return false end return old[4](u) end
    local function segs()
        local n = 0
        for _, s in ipairs(ns.Scenario.pull and ns.Scenario.pull.segs or {}) do if s:IsShown() then n = n + 1 end end
        return n
    end
    ns.Scenario.PaintPull()
    local f = upvalue(ns.Scenario.PaintPull, "pullEvents")
    T.truthy(f and f:IsEventRegistered("NAME_PLATE_UNIT_ADDED"), "listening")
    local made, register = 0, f.RegisterEvent
    f.RegisterEvent = function(self, e) made = made + 1; return register(self, e) end
    for _ = 1, 10 do ns.Scenario.PaintPull() end
    T.eq(made, 0, "ten paints, nothing registered again")
    there = true
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1"); settle()
    T.eq(segs(), 1, "it hears a new plate")
    -- Out of the key and into another.
    local st = SW.state
    local sc, key, where = st.scenario, st.key, st.instance
    st.scenario, st.key, st.instance = nil, nil, nil
    stub.FireEvent("SCENARIO_UPDATE"); settle()
    T.eq(segs(), 0)
    T.falsy(f:IsEventRegistered("NAME_PLATE_UNIT_ADDED"), "stopped listening")
    there = false
    st.scenario, st.key, st.instance = sc, key, where
    stub.FireEvent("SCENARIO_UPDATE"); settle(); ns.Tracker.TickTimers()
    T.eq(made, 4, "each of its four events once more")
    there = true
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1"); settle()
    T.eq(segs(), 1, "heard again in the next key")
    clean()
end)

-- ---------------------------------------------------------------------
-- Who the player still needs, asked by every quest mob's nameplate
-- ---------------------------------------------------------------------

for _, game in ipairs({ "forever", "retail" }) do
    T.test("quests speed: a party member's progress doesn't walk your log again, your own does (" .. game .. ")", function()
        local KILL = QW.quest(100, "Wolves", { objs = { { text = "Wolf slain", have = 1, need = 5, type = "monster" } } })
        local world = QW.world({ quests = { KILL } })
        local function entity(t) return { Get = function(id, key) local e = t[id]; return e and e[key] end } end
        stub.Load({ quests = true, game = game, before = function()
            world()
            _G.LibQuestieDB = {
                RequireContract = function() return true end,
                Support = { Get = function() return { private = { areaIdToUiMapId = "return { [40] = 52 }" } } end },
            }
            _G.QuestDB = entity({ [100] = { objectives = { { { 7 } } }, finishedBy = { { 9 } } } })
            _G.NpcDB = entity({ [7] = { spawns = { [40] = { { 10, 10 } } } } })
            _G.ObjectDB, _G.ItemDB = entity({}), entity({})
        end })
        local Spots = stub.quests.Spots
        local walks, getInfo = 0, C_QuestLog.GetInfo
        C_QuestLog.GetInfo = function(i)
            if i == 1 then walks = walks + 1 end
            return getInfo(i)
        end
        T.eq((Spots.NeedsNpc(7)), "kill")
        T.eq(walks, 1)
        for i = 1, 4 do
            stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party" .. i)
            Spots.NeedsNpc(7)
        end
        T.eq(walks, 1, "four others' progress: the answer stands")
        -- Your own, a unit the client hides, and none at all each count.
        for i, args in ipairs({ { "player" }, { stub.Secret("party1") }, {} }) do
            stub.FireEvent("UNIT_QUEST_LOG_CHANGED", args[1])
            Spots.NeedsNpc(7)
            T.eq(walks, 1 + i)
        end
        QW.state.quests[1].complete = true
        stub.FireEvent("UNIT_QUEST_LOG_CHANGED", "party1")
        stub.FireEvent("QUEST_LOG_UPDATE")
        T.isnil((Spots.NeedsNpc(7)), "done: no longer needed")
        _G.LibQuestieDB, _G.QuestDB, _G.NpcDB, _G.ObjectDB, _G.ItemDB = nil, nil, nil, nil, nil
        clean()
    end)
end
