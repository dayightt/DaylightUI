local stub = require("stub")
local PW = require("panelworld")

-- Work the info panel skips when nobody sees its answer: walks of the quest log,
-- scans of the minimap's children, XP orb bookkeeping, repeated reputation reads.
-- Each test counts the work, and checks the panel still follows the game.

local function settle()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, d and 40 or 0 do stub.RunOnUpdate(d, 0.05) end
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

-- Two finished quests (one past the shown entries), one still going. Used while
-- the panel loads; dropLog puts the client's own back.
local ownLog, ownXP
local function questLog()
    ownLog, ownXP = _G.C_QuestLog, _G.GetQuestLogRewardXP
    local log = {
        { isHeader = true, title = "Elwynn" },
        { questID = 1, xp = 250, done = true },
        { questID = 2, xp = 900 },
        { questID = 4, xp = 150, done = true },
    }
    local function find(id) for _, q in ipairs(log) do if q.questID == id then return q end end end
    _G.C_QuestLog = setmetatable({
        GetNumQuestLogEntries = function() return 3, 3 end,
        GetInfo = function(i) return log[i] end,
        IsComplete = function(id) return find(id).done == true end,
        ReadyForTurnIn = function(id) return find(id).done == true end,
        IsFailed = function() return false end,
    }, { __index = ownLog })
    _G.GetQuestLogRewardXP = function(id) return find(id).xp end
    return log
end
local function dropLog() _G.C_QuestLog, _G.GetQuestLogRewardXP = ownLog, ownXP end

-- Counts the walks of the log from now on.
local function countWalks(XP)
    local n, banked = 0, XP.Banked
    XP.Banked = function() n = n + 1; return banked() end
    return function() return n end
end

local function atCap(on) _G.IsPlayerAtEffectiveMaxLevel = function() return on end end

-- Timers that run when their time comes: the fake game's own run at once.
local function clock()
    local waiting, after = {}, C_Timer.After
    C_Timer.After = function(s, fn) waiting[#waiting + 1] = { at = GetTime() + s, fn = fn } end
    return function(s)
        stub.Advance(s)
        local due, left = {}, {}
        for _, t in ipairs(waiting) do table.insert(t.at <= GetTime() + 0.0001 and due or left, t) end
        waiting = left
        for _, t in ipairs(due) do t.fn() end
    end, function() C_Timer.After = after end
end

for _, game in ipairs({ "forever", "retail" }) do
    local function login()
        local log
        local DUI = stub.Load({ game = game, infopanel = true, before = function() PW.world(); log = questLog() end })
        stub.RunTimers(); settle()
        return DUI, stub.infopanel.XP, log
    end

    T.test("info panel speed: no walk of the quest log at the level cap, and the banked XP is there below it (" .. game .. ")", function()
        local DUI, XP, log = login()
        DUI:Set("InfoPanel", "xp.hideEmpty", false)
        T.eq(XP.bankedXP, 400)
        atCap(true)
        stub.FireEvent("PLAYER_LEVEL_UP", 60)
        local walks = countWalks(XP)
        log[3].done = true
        for _ = 1, 5 do stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end
        stub.FireEvent("QUEST_TURNED_IN", 9, 0, 0); stub.RunTimers()
        T.eq(walks(), 0, "reputation or nothing on the bar: nothing to count")
        -- The cap goes up: the next look at the bar has the quests' XP again.
        atCap(false)
        stub.FireEvent("PLAYER_XP_UPDATE")
        T.eq(walks(), 1)
        T.eq(XP.bankedXP, 1300, "what changed meanwhile counts")
        settle()
        T.eq(XP.banked:GetValue(), 1200, "drawn, to the level's end")
        dropLog(); clean()
    end)

    T.test("info panel speed: no walk of the quest log with the bar or its banked part off (" .. game .. ")", function()
        local DUI, XP, log = login()
        local walks = countWalks(XP)
        for _, key in ipairs({ "xp.enabled", "xp.banked" }) do
            DUI:Set("InfoPanel", key, false); stub.RunTimers(); settle()
            local before = walks()
            log[3].done = not log[3].done
            for _ = 1, 5 do stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers() end
            T.eq(walks(), before, key .. " off")
            DUI:Set("InfoPanel", key, true); stub.RunTimers(); settle()
            T.eq(XP.bankedXP, log[3].done and 1300 or 400, key .. " on again: counted at once")
        end
        dropLog(); clean()
    end)
end

T.test("info panel speed: a burst of log updates over many frames is one walk, a turn-in counts at once", function()
    local log
    PW.login(function() log = questLog() end)
    local XP = stub.infopanel.XP
    local walks = countWalks(XP)
    local pass, undo = clock()
    for _ = 1, 10 do stub.FireEvent("QUEST_LOG_UPDATE"); pass(0.01) end
    T.eq(walks(), 0, "a tenth of a second of updates waits")
    pass(0.1)
    T.eq(walks(), 1, "then one walk")
    stub.EnterCombat()
    for _ = 1, 40 do stub.FireEvent("QUEST_LOG_UPDATE"); pass(0.01) end
    T.eq(walks(), 1, "longer in a fight")
    -- Handed in while that look waits.
    table.remove(log, 2)
    stub.FireEvent("QUEST_TURNED_IN", 1, 250, 0)
    T.eq(XP.bankedXP, 150, "no wait for a turn-in, in a fight too")
    -- And a quest finished after it is still seen by the waiting look.
    log[2].done = true
    pass(0.2)
    T.eq(XP.bankedXP, 1050)
    undo()
    stub.LeaveCombat(); stub.RunTimers()
    dropLog(); clean()
end)

-- ---------------------------------------------------------------------
-- The addon button drawer
-- ---------------------------------------------------------------------

T.test("info panel speed: pins made for seconds on end scan the minimap once a second, and the last change is seen", function()
    PW.login()
    local D = stub.infopanel.Drawer
    stub.RunTimers()
    D.Watch()
    stub.Advance(5)
    local scans, collect = 0, D.Collect
    D.Collect = function(...) scans = scans + 1; return collect(...) end
    CreateFrame("Frame", nil, Minimap)
    D.Watch()
    T.eq(scans, 1, "the first change at once")
    for _ = 1, 30 do
        stub.Advance(0.1)
        CreateFrame("Frame", nil, Minimap)
        D.Watch()
    end
    T.truthy(scans <= 5, "three seconds of new pins: a scan a second, got " .. scans)
    -- An addon's button right after a scan, then nothing more.
    stub.Advance(D.RESCAN + 0.1); D.Watch()
    CreateFrame("Frame", nil, Minimap)
    stub.Advance(D.RESCAN + 0.1); D.Watch()
    local btn = CreateFrame("Button", "LibDBIcon10_Late", Minimap)
    D.Watch()
    stub.Advance(D.RESCAN + 0.1); D.Watch()
    T.eq(btn:GetParent(), D.CellOf(btn), "taken once the second is over")
    stub.Advance(D.RESCAN + 0.1); D.Watch()
    local done = scans
    for _ = 1, 20 do stub.Advance(0.1); D.Watch() end
    T.eq(scans, done, "the map stands still: no more scans")
    D.Collect = collect
    DaylightUI:Set("InfoPanel", "map.drawer", false)
    clean()
end)

T.test("info panel speed: a child count that goes up and back down during the wait is still looked at", function()
    PW.login()
    local D = stub.infopanel.Drawer
    stub.RunTimers()
    D.Watch()
    stub.Advance(5)
    local scans, collect = 0, D.Collect
    D.Collect = function(...) scans = scans + 1; return collect(...) end
    CreateFrame("Frame", nil, Minimap)
    D.Watch()
    T.eq(scans, 1)
    stub.Advance(0.1)
    Minimap.GetNumChildren = function() return 999 end
    D.Watch()
    T.eq(scans, 1, "waits")
    Minimap.GetNumChildren = nil
    stub.Advance(D.RESCAN)
    D.Watch()
    T.eq(scans, 2, "one swapped for another leaves the same count")
    D.Collect = collect
    DaylightUI:Set("InfoPanel", "map.drawer", false)
    clean()
end)

-- ---------------------------------------------------------------------
-- XP orbs
-- ---------------------------------------------------------------------

local KILL = "%s dies, you gain %d experience."

local function orbLogin()
    local DUI = PW.login()
    stub.cursorPos = { 0, 0 }
    _G.UnitGUID = function(u)
        local x = stub.units[u]
        if x then return x.guid end
        if u == "player" then return "Player-1" end
    end
    return DUI, stub.infopanel.XPSource
end
local plate
local function fight(guid)
    stub.units.nameplate1 = { guid = guid, name = "Mob", reaction = 2 }
    stub.units.mouseover = stub.units.nameplate1
    plate = plate or CreateFrame("Frame", nil, UIParent)
    _G.C_NamePlate = _G.C_NamePlate or {}
    _G.C_NamePlate.GetNamePlateForUnit = function(u) return u == "nameplate1" and plate or nil end
    stub.cursorPos = { 700, 600 }
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    stub.FireEvent("UPDATE_MOUSEOVER_UNIT")
    stub.FireEvent("UNIT_DIED", guid)
end
local function empty(Src, why)
    for _, k in ipairs({ "samples", "deaths", "lines", "hints", "plates" }) do
        T.isnil(next(Src[k]), why .. ": " .. k)
    end
end

T.test("info panel speed: with the XP orbs off, or at the level cap, no mob is followed", function()
    plate = nil
    local DUI, Src = orbLogin()
    local sampled, sample = 0, Src.Sample
    Src.Sample = function(u) sampled = sampled + 1; return sample(u) end
    fight("Creature-1")
    T.truthy(next(Src.samples) and next(Src.plates) and next(Src.deaths), "on: followed")
    T.truthy(sampled > 0)
    local function off(why)
        sampled = 0
        stub.Advance(0.1); stub.RunTimersOnce()   -- the poll of the mob under the cursor
        fight("Creature-2")
        stub.FireEvent("CHAT_MSG_COMBAT_XP_GAIN", KILL:format("Mob", 90))
        stub.FireEvent("QUEST_TURNED_IN", 5, 450, 0)
        stub.Advance(0.1); stub.RunTimersOnce()
        T.eq(sampled, 0, why)
        empty(Src, why)
    end
    DUI:Set("InfoPanel", "xpGain", false)
    off("orbs off")
    DUI:Set("InfoPanel", "xpGain", true)
    fight("Creature-3")
    T.truthy(next(Src.samples), "on again: followed again")
    atCap(true)
    off("at the cap")
    atCap(false)
    -- The next kill has its spot as before.
    fight("Creature-4")
    stub.FireEvent("CHAT_MSG_COMBAT_XP_GAIN", KILL:format("Mob", 240))
    local got
    Src.Resolve(240, function(src) got = src end)
    T.eq(got and got.kind, "kill")
    T.near(got.x, 700, 0.01); T.near(got.y, 600, 0.01)
    T.eq(got.plate, plate)
    stub.units.mouseover, stub.units.nameplate1 = nil, nil
    Src.Sample = sample
    clean()
end)

-- ---------------------------------------------------------------------
-- The watched reputation
-- ---------------------------------------------------------------------

T.test("info panel speed: a reputation event at the cap reads the watched faction once for the bar and the gain", function()
    local standing, reads = 400, 0
    local DUI = PW.login()
    local XP = stub.infopanel.XP
    DUI:Set("InfoPanel", "xp.hideEmpty", false)
    atCap(true)
    _G.C_Reputation = { GetWatchedFactionData = function()
        reads = reads + 1
        return { name = "Stormwind", factionID = 72, reaction = 5, currentReactionThreshold = 0,
                 nextReactionThreshold = 1000, currentStanding = standing }
    end }
    stub.FireEvent("UPDATE_FACTION")
    reads, standing = 0, 450
    stub.FireEvent("UPDATE_FACTION")
    T.eq(reads, 2, "the bar with its gain, and the rate per hour's own")
    settle()
    T.eq(XP.bar:GetValue(), 450, "the bar has the new standing")
    -- Outside an event every read is a fresh one.
    standing = 470
    T.eq(XP.ReadRep().value, 470)
    _G.C_Reputation = nil
    atCap(false)
    clean()
end)

T.test("info panel speed: two reputation gains in one frame are two gains, the bar on the last one", function()
    local standing = 400
    PW.login()
    local XP = stub.infopanel.XP
    _G.C_Reputation = { GetWatchedFactionData = function()
        return { name = "Stormwind", factionID = 72, reaction = 5, currentReactionThreshold = 0,
                 nextReactionThreshold = 1000, currentStanding = standing }
    end }
    stub.FireEvent("UPDATE_FACTION")
    local shows, show = 0, XP.ShowRep
    XP.ShowRep = function(...) shows = shows + 1; return show(...) end
    standing = 425; stub.FireEvent("UPDATE_FACTION")
    standing = 450; stub.FireEvent("UPDATE_FACTION")
    T.eq(shows, 2)
    T.eq(XP.repBar:GetValue(), 450)
    T.eq(XP.lastRep.value, 450)
    -- An error in the drawing doesn't leave an old reading behind.
    local update = XP.Update
    XP.Update = function() XP.ReadRep(); error("boom") end
    stub.FireEvent("UPDATE_FACTION")
    XP.Update = update
    standing = 500
    T.eq(XP.ReadRep().value, 500, "read again after the error")
    T.eq(#stub.errors, 1, "and the error is reported")
    wipe(stub.errors)
    XP.ShowRep = show
    _G.C_Reputation = nil
end)

T.test("info panel speed: retail's renown reading is made once per event for the bar and the gain", function()
    local value = 100
    local DUI = stub.Load({ game = "retail", infopanel = true, before = PW.world })
    stub.RunTimers()
    local XP = stub.infopanel.XP
    DUI:Set("InfoPanel", "xp.hideEmpty", false)
    atCap(true)
    _G.C_Reputation = { GetWatchedFactionData = function()
        return { name = "The Weavers", factionID = 77, reaction = 4, currentReactionThreshold = 0,
                 nextReactionThreshold = 1000, currentStanding = value }
    end }
    local reads, read = 0, XP.ReadRetailRep
    XP.ReadRetailRep = function(rep)
        reads = reads + 1
        return { value = value, max = 1000, rested = 0, color = { 0, 0.7, 0.9 }, label = rep.name, rep = 4, rank = 3, key = false }
    end
    for i, event in ipairs({ "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" }) do
        value, reads = 100 + i, 0
        stub.FireEvent(event)
        T.eq(reads, i == 1 and 2 or 1, event .. ": the bar and the gain share one")
        settle()
        T.eq(XP.bar:GetValue(), value)
    end
    XP.ReadRetailRep = read
    _G.C_Reputation = nil
    atCap(false)
    clean()
end)

-- ---------------------------------------------------------------------
-- Other players' events, and the fold tabs' look for the mouse
-- ---------------------------------------------------------------------

T.test("info panel speed: a group member's new spec lays nothing out, yours does", function()
    local DUI = PW.login()
    DUI:Set("InfoPanel", "xp.detached", true)
    stub.RunTimers()
    local ns = stub.infopanel
    local laid, refresh = 0, ns.Refresh
    ns.Refresh = function(...) laid = laid + 1; return refresh(...) end
    local function away() GameTimeFrame:ClearAllPoints(); GameTimeFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0) end
    away()
    for _, unit in ipairs({ "party1", "raid7", "target" }) do
        stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", unit); stub.RunTimers()
    end
    T.eq(laid, 0, "the panel")
    T.eq(select(2, GameTimeFrame:GetPoint(1)), UIParent, "the map's pieces")
    stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", "player"); stub.RunTimers()
    T.eq(laid, 1)
    T.truthy(select(2, GameTimeFrame:GetPoint(1)) ~= UIParent, "put back after your own")
    ns.Refresh = refresh
    clean()
end)

T.test("info panel speed: a stat text hears only the player's stats", function()
    local crit = 12.5
    local DUI = PW.login(function() _G.GetCritChance = function() return crit end end)
    DUI:Set("InfoPanel", "data.enabled", true)
    DUI:Set("InfoPanel", "data.slot1", "crit")
    DUI:Set("InfoPanel", "data.critKind", "attack")
    stub.RunTimers()
    local DT = stub.infopanel.DataTexts
    local reads, read = 0, DT.ReadStat
    DT.ReadStat = function(...) reads = reads + 1; return read(...) end
    local events = { "UNIT_STATS", "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER" }
    for _, e in ipairs(events) do
        for _, unit in ipairs({ "party1", "target", "nameplate3" }) do stub.FireEvent(e, unit) end
    end
    T.eq(reads, 0, "nobody else's")
    for i, e in ipairs(events) do
        crit, reads = 20 + i, 0
        stub.FireEvent(e, "player")
        T.truthy(reads > 0, e .. " for the player")
        T.truthy(DT.statLast.attackcrit:find(tostring(20 + i), 1, true), "the new number")
    end
    DT.ReadStat = read
    _G.GetCritChance = nil
    clean()
end)

T.test("info panel speed: the look for the mouse stops with no fold tab in sight, and starts with one", function()
    PW.login()
    local P, TM = stub.infopanel.Panel, stub.infopanel.ThreatMeter
    local d = P.hoverDriver
    T.truthy(d:IsShown())
    stub.RunOnUpdate(d, P.HOVER_EVERY)
    T.truthy(d:IsShown(), "the tab is there: it goes on")
    if TM.tab then TM.tab:Hide() end
    P.arrow:Hide()
    stub.RunOnUpdate(d, P.HOVER_EVERY)
    T.falsy(d:IsShown(), "nothing to look for")
    function P.holder:IsMouseOver() return true end
    P.arrow:Show()
    T.truthy(d:IsShown(), "a tab shows: looking again")
    T.eq(P.arrow:GetAlpha(), 1, "and right at once")
    P.holder.IsMouseOver = nil
    clean()
end)
