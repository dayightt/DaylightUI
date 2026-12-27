-- The quest tracker on retail: Daylight UI's list takes the game's place there too,
-- with the dungeon, key or delve as its first section and every other kind of
-- thing retail tracks below the quests.
local stub = require("stub")
local QW = require("questworld")
local SW = require("scenarioworld")

local function load(spec, game)
    local DUI = stub.Load({ game = game or "retail", quests = true, before = SW.world(spec or {}) })
    stub.FireEvent("PLAYER_ENTERING_WORLD"); stub.RunTimers()
    if stub.errors[1] then error(stub.errors[1]) end
    return DUI, stub.quests
end
local function settle() for _ = 1, 3 do stub.RunTimers() end end
local function page(id)
    for _, p in ipairs(stub.quests.OPTIONS.pages) do if p.id == id then return p end end
end
local function keys(ns)
    local out = {}
    for i, b in ipairs(ns.Tracker.shown) do out[i] = b.key end
    return out
end
local function at(ns, key)
    for i, b in ipairs(ns.Tracker.shown) do if b.key == key then return i, b, ns.Tracker.frames[key] end end
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function text(fs) return (tostring(fs:GetText()):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

T.test("retail tracker: Daylight UI's list takes the game's place, and the game's key timer stays quiet", function()
    local DUI, ns = load({ quests = { QW.quest(1, "Stew") } })
    T.truthy(ns.Blizzard.starved)
    T.truthy(ns.Tracker.Wanted())
    T.truthy(DaylightUIQuestTracker:IsShown())
    T.truthy(at(ns, "quest:1"))
    T.falsy(page("tracker").hidden and page("tracker").hidden(), "its options show")
    stub.FireEvent("CHALLENGE_MODE_START"); settle()
    T.falsy(ScenarioTimerFrame:IsShown(), "nothing counts frames for a block nobody sees")
    T.falsy(DUI.Craft.Track.Needed(), "recipes are in the list, not in a second panel")
    T.truthy(ns.Clicks.WOWHEAD:find("wowhead.com/quest=", 1, true))
    clean()
end)

T.test("retail tracker: a dungeon's bosses head the list", function()
    local _, ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(), quests = { QW.quest(1, "Stew") } })
    T.eq(keys(ns)[1], "section:scenario")
    T.eq(keys(ns)[2], "scen:goals")
    local _, b, f = at(ns, "section:scenario")
    T.eq(b.label, "Windrunner Spire"); T.eq(b.count, "2/4")
    local _, g, gf = at(ns, "scen:goals")
    T.eq(#g.lines, 4)
    T.truthy(gf.lines["goal:1"].tick:IsShown(), "a dead boss is ticked")
    T.truthy(gf.lines["goal:3"].nub:IsShown()); T.falsy(gf.lines["goal:3"].tick:IsShown())
    T.eq(text(gf.lines["goal:3"].count), "0/1")
    SW.state.scenario.criteria[3].done, SW.state.scenario.criteria[3].have = true, 1
    stub.FireEvent("SCENARIO_CRITERIA_UPDATE"); settle()
    T.truthy(ns.Tracker.frames["scen:goals"].lines["goal:3"].tick:IsShown())
    SW.state.scenario = nil; SW.state.instance = nil
    stub.FireEvent("SCENARIO_UPDATE"); settle()
    T.isnil(at(ns, "section:scenario"), "gone outside")
    clean()
end)

T.test("retail tracker: a key's clock, marks, affixes, deaths and forces", function()
    local key = { level = 12, affixes = { 9, 10, 147 }, limit = 1980, elapsed = 858, deaths = 3, lost = 45 }
    local DUI, ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(true), key = key })
    DUI:Set("Quests", "keyDetails", false); settle()
    local _, b = at(ns, "section:scenario")
    T.eq(b.count, "+12"); T.eq(b.ink, "pop")
    local f = ns.Tracker.frames["scen:run"]
    T.eq(f.time:GetText(), "18:42"); T.eq(f.limit:GetText(), "/ 33:00")
    T.eq(f.deaths.text:GetText(), "3  -0:45")
    T.eq(#f.pieces, 3)
    T.eq(f.marks[1].label:GetText(), "+2"); T.truthy(f.marks[2].line:IsShown())
    local g = ns.Tracker.frames["scen:goals"]
    T.eq(text(g.lines["goal:5"].count), "68%"); T.eq(g.lines["bar:5"].bar:GetValue(), 68)
    key.elapsed = 859; ns.Tracker.TickTimers()
    T.eq(f.time:GetText(), "18:41", "counts without laying the list out again")
    f.pieces[1]:GetScript("OnEnter")(f.pieces[1]); f.deaths:GetScript("OnEnter")(f.deaths)
    key.elapsed = 5000; ns.Tracker.TickTimers()
    T.eq(f.time:GetText(), "0:00")
    f:GetScript("OnEnter")(f)
    clean()
end)

T.test("retail tracker: a key starting mid-fight with an item button up shows when the fight ends", function()
    local _, ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(),
        quests = { QW.quest(1, "Stew", { item = { link = "|Hitem:77::|h[Salve]|h", icon = 1 } }) } })
    stub.EnterCombat(); stub.SetRestriction("Encounter", true)
    SW.state.scenario, SW.state.key = SW.dungeon(true), SW.KEY
    SW.state.scenario.criteria[4].done = true
    stub.FireEvent("CHALLENGE_MODE_START"); stub.FireEvent("WORLD_STATE_TIMER_START", 1); settle()
    T.isnil(ns.Tracker.frames["scen:run"], "held: item buttons can't move")
    T.truthy(ns.Tracker.frames["scen:goals"].lines["goal:4"].tick:IsShown(), "the bosses still update")
    stub.SetRestriction("Encounter", false); stub.LeaveCombat(); settle()
    T.truthy(ns.Tracker.frames["scen:run"])
    clean()
end)

T.test("retail tracker: a delve's tier, lives, powers and stage", function()
    local _, ns = load({ scenario = SW.delve() })
    local _, b = at(ns, "section:scenario")
    T.eq(b.count, "Tier 8")
    local strip = ns.Tracker.frames["scen:strip"]
    local function shown(pool)
        local n = 0
        for _, p in ipairs(pool) do if p:IsShown() then n = n + 1 end end
        return n
    end
    T.eq(shown(strip.lives), 3); T.eq(shown(strip.pieces), 2, "powers")
    local g = ns.Tracker.frames["scen:goals"]
    T.eq(g.lines.title.label:GetText(), "Stage 2: The Lecture Hall")
    T.eq(text(g.lines["obj:1"].count), "3/6")
    SW.state.scenario.widgets[1].info.currencies[1].text = "2"
    stub.FireEvent("UPDATE_UI_WIDGET", { widgetID = 1, widgetSetID = 900, widgetType = 29 }); settle()
    T.eq(shown(strip.lives), 2, "one life lost"); T.eq(shown(strip.pieces), 2)
    g:GetScript("OnEnter")(g); g:GetScript("OnLeave")(g)
    clean()
end)

T.test("retail tracker: the line under a dungeon's name fills a piece per boss, and the next boss is lit", function()
    local DUI, ns = load({ instance = "Dire Maul", scenario = SW.dungeon(true), key = SW.KEY, quests = { QW.quest(1, "Stew") } })
    local _, b, f = at(ns, "section:scenario")
    T.falsy(f.rule:IsShown())
    T.eq(#f.parts, 4, "enemy forces is no boss")
    T.truthy(f.parts[2].fill:IsShown()); T.falsy(f.parts[3].fill:IsShown())
    local g = ns.Tracker.frames["scen:goals"]
    local function lit(i)
        local r, gr, bl = g.lines["goal:" .. i].nub:GetVertexColor()
        local ar, ag, ab = DUI.Style.AccentAt(0.2)
        return math.abs(r - ar) + math.abs(gr - ag) + math.abs(bl - ab) < 0.01
    end
    T.truthy(lit(3), "the next boss"); T.falsy(lit(4))
    -- Any order: the last boss first, two at once, mid-fight.
    stub.EnterCombat()
    SW.state.scenario.criteria[4].done, SW.state.scenario.criteria[4].have = true, 1
    stub.FireEvent("SCENARIO_CRITERIA_UPDATE"); settle()
    T.truthy(f.parts[3].fill:IsShown()); T.falsy(f.parts[4].fill:IsShown())
    T.truthy(lit(3), "still the first one left")
    local d = DUI.Motion.Driver()
    for _ = 1, 40 do if d then stub.RunOnUpdate(d, 1 / 30) end end
    T.near(f.parts[3].fill:GetWidth(), f.parts[3]:GetWidth(), 0.01, "the piece finishes filling")
    stub.LeaveCombat()
    SW.state.scenario, SW.state.key, SW.state.instance = nil, nil, nil
    stub.FireEvent("SCENARIO_UPDATE"); settle()
    local _, _, q = at(ns, "section:quests")
    T.truthy(q.rule:IsShown(), "a reused header has its plain line back")
    for _, p in ipairs(q.parts or {}) do T.falsy(p:IsShown()) end
    clean()
end)

T.test("retail tracker: a dungeon's bonus bosses share one label", function()
    local sc = SW.dungeon()
    sc.bonus = { { criteria = { { text = "Magister Kalendris defeated", need = 1 } } }, { failed = true, criteria = { { text = "Illyanna Ravenoak defeated", need = 1 } } } }
    local _, ns = load({ instance = "Dire Maul", scenario = sc })
    local _, a, af = at(ns, "scen:bonus:1")
    local _, c, cf = at(ns, "scen:bonus:2")
    T.eq(a.lines[1].kind, "group"); T.eq(#a.lines, 2); T.eq(#c.lines, 1)
    T.falsy(af.ring:IsShown())
    T.truthy(af.lines["goal:b1:1"].core:IsShown(), "a hollow diamond")
    T.rgb({ cf.lines["goal:b2:1"].label:GetTextColor() }, DaylightUI.Style.INK.BAD)
    af:GetScript("OnEnter")(af)
    clean()
end)

T.test("retail tracker: values the client hides in a fight never break the list", function()
    local _, ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(true), key = { level = 12, affixes = { 9 }, limit = 1980, elapsed = 858, deaths = 1, lost = 5 } })
    stub.EnterCombat(); stub.SetRestriction("Encounter", true)
    local read = C_ScenarioInfo.GetCriteriaInfo
    C_ScenarioInfo.GetCriteriaInfo = function(i)
        local c = read(i)
        c.quantity, c.totalQuantity, c.completed, c.description = stub.Secret(c.quantity), stub.Secret(c.totalQuantity), stub.Secret(c.completed), stub.Secret(c.description)
        return c
    end
    SW.state.key.elapsed = stub.Secret(900)
    SW.state.key.deaths = stub.Secret(4)
    stub.FireEvent("SCENARIO_CRITERIA_UPDATE"); settle(); ns.Tracker.TickTimers()
    C_ScenarioInfo.GetCriteriaInfo = read; SW.state.key.elapsed, SW.state.key.deaths = 900, 4
    stub.SetRestriction("Encounter", false); stub.LeaveCombat(); stub.FireEvent("SCENARIO_CRITERIA_UPDATE"); settle()
    T.eq(ns.Tracker.frames["scen:run"].deaths.text:GetText(), "4  -0:05")
    clean()
end)

T.test("retail tracker: a finished scenario says so and what it paid", function()
    local _, ns = load({ scenario = SW.delve() })
    SW.state.scenario.stage = 4
    stub.FireEvent("SCENARIO_COMPLETED", 0, 1500, 0); settle()
    local _, b, f = at(ns, "scen:goals")
    T.eq(b.state, "ready")
    T.eq(text(f.lines["obj:xp"].label), "+1,500 XP")
    clean()
end)

T.test("retail tracker: a stage's spell is a real cast button", function()
    local sc = SW.delve()
    sc.spells = { { spellID = 4321, name = "Drop the Anchor", icon = 9 } }
    local _, ns = load({ scenario = sc })
    local btn = ns.Items.buttons["spell4321"]
    T.truthy(btn and btn:IsShown())
    T.eq(btn:GetAttribute("type"), "spell"); T.eq(btn:GetAttribute("spell"), 4321)
    btn:GetScript("OnEnter")(btn)
    clean()
end)

T.test("retail tracker: hidden in dungeons keeps the dungeon section", function()
    local DUI, ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(), quests = { QW.quest(1, "Stew") } })
    DUI:Set("Quests", "instances", "hide"); settle()
    T.truthy(DaylightUIQuestTracker:IsShown())
    T.truthy(at(ns, "scen:goals")); T.isnil(at(ns, "quest:1"))
    DUI:Set("Quests", "instances", "none"); settle()
    T.truthy(at(ns, "quest:1"))
    clean()
end)

T.test("retail tracker: campaign quests sit above the others, each listed once", function()
    local _, ns = load({ quests = { QW.quest(1, "Stew"), QW.quest(2, "The War Within") }, campaign = { [2] = true } })
    local k = keys(ns)
    T.eq(k[1], "section:campaign"); T.eq(k[2], "quest:2"); T.eq(k[3], "section:quests")
    local n = 0
    for _, key in ipairs(k) do if key == "quest:2" then n = n + 1 end end
    T.eq(n, 1); T.truthy(at(ns, "quest:1"))
    clean()
end)

T.test("retail tracker: world quests and bonus objectives come and go with the area", function()
    local _, ns = load({ tasks = {
        [10] = { name = "Rat Race", world = true, watched = true, minutes = 90, objs = { { text = "3/5 Rats", have = 3, need = 5 } } },
        [11] = { name = "Hold the Line", inArea = true, objs = { { text = "Defend", type = "progressbar" } } } } })
    T.truthy(at(ns, "section:world")); T.truthy(at(ns, "section:bonus"))
    local _, b, f = at(ns, "quest:10")
    T.eq(b.quest.left, "1h 30m"); T.eq(f.lines.title.note:GetText(), "1h 30m"); T.eq(text(f.lines["obj:1"].count), "3/5")
    f:GetScript("OnEnter")(f)
    ns.Clicks.Do("map", b.quest)
    T.eq(QW.Calls("map")[1], 84)
    ns.Clicks.Do("untrack", b.quest)
    T.eq(QW.Calls("unwatchWorld")[1], 10)
    SW.state.tasks[11].inArea = false
    stub.FireEvent("QUEST_REMOVED", 11); stub.FireEvent("QUEST_WATCH_LIST_CHANGED", 10, false); settle()
    T.isnil(at(ns, "section:bonus")); T.isnil(at(ns, "section:world"))
    clean()
end)

T.test("retail tracker: recipes, collections, Traveler's Log and endeavors", function()
    local _, ns = load({ recipes = { 900 }, recrafts = { 901 }, bags = { [11] = 3, [12] = 5, [13] = 0 }, appearances = { 60 }, activities = { 70 }, endeavors = { 80 } })
    for _, id in ipairs({ "recipes", "collections", "activities", "endeavors" }) do T.truthy(at(ns, "section:" .. id), id) end
    local _, b, f = at(ns, "recipe:900")
    T.truthy(f.ring:IsShown())
    T.eq(#b.ach.objs, 2, "the optional material is left out")
    T.eq(b.ach.objs[1].text, "Spark", "the special one first")
    T.eq(b.ach.objs[2].have, 8, "every quality counts"); T.truthy(b.ach.objs[2].done)
    T.truthy(at(ns, "recipe:r901"))
    f:GetScript("OnClick")(f, "LeftButton"); T.eq(QW.Calls("recipe")[1], 900)
    local _, a, af = at(ns, "activity:70")
    T.eq(#a.ach.objs, 1); T.eq(a.ach.objs[1].text, "Win 2/5 battles")
    af:GetScript("OnEnter")(af)
    ns.Sections.Untrack(a.ach); T.eq(QW.Calls("untrackActivity")[1], 70)
    local _, c, cf = at(ns, "collect:0:60")
    T.eq(c.ach.title, "Look 60")
    cf:GetScript("OnClick")(cf, "LeftButton"); T.eq(QW.Calls("map")[1], 84)
    ns.Sections.Untrack(c.ach); T.eq(QW.Calls("stop0")[1], 60)
    clean()
end)

T.test("retail tracker: a collectable from an achievement opens the achievements window on it", function()
    local _, ns = load({ appearances = { 60 } })
    local _, c, cf = at(ns, "collect:0:60")
    c.ach.target = Enum.ContentTrackingTargetType.Achievement
    local show, asked = DaylightUI.ShowAchievement, nil
    DaylightUI.ShowAchievement = function(id) asked = id end
    cf:GetScript("OnClick")(cf, "LeftButton")
    DaylightUI.ShowAchievement = show
    T.eq(asked, 61)
    clean()
end)

T.test("retail tracker: a pet battle clears it", function()
    load({ quests = { QW.quest(1, "Stew") } })
    stub.FireEvent("PET_BATTLE_OPENING_START"); for _ = 1, 60 do stub.RunTimers() end
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 40 do if d then stub.RunOnUpdate(d, 1 / 30) end end
    T.falsy(DaylightUIQuestTracker:IsShown())
    stub.FireEvent("PET_BATTLE_CLOSE"); settle()
    T.truthy(DaylightUIQuestTracker:IsShown())
    clean()
end)

T.test("tracker: a finished progress bar leaves with its objective", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local _, ns = load({ quests = { QW.quest(1, "Stew", { pct = 60, objs = { { text = "Cook", type = "progressbar" } } }) } }, game)
        local f = ns.Tracker.frames["quest:1"]
        local bar = f.lines["bar:1"].bar
        T.truthy(bar:IsShown())
        QW.state.quests[1].complete = true
        DaylightUI:Set("general", "motion", false)
        stub.FireEvent("QUEST_LOG_UPDATE"); settle()
        T.falsy(bar:IsShown(), game .. ": no bar under a quest that's done")
    end
end)

T.test("forever: none of retail's sections", function()
    local DUI, ns = load({ quests = { QW.quest(1, "Stew") }, scenario = SW.dungeon(), recipes = { 900 } }, "forever")
    T.truthy(ns.Blizzard.starved)
    T.isnil(at(ns, "section:scenario")); T.isnil(at(ns, "section:recipes"))
    T.truthy(DUI.Craft.Track.Needed())
    T.truthy(ns.Clicks.WOWHEAD:find("/forever/", 1, true))
    clean()
end)

-- ---------------------------------------------------------------------
-- More in the key timer (keyDetails)
-- ---------------------------------------------------------------------

local function keyRun(opts)
    opts = opts or {}
    local key = { level = 12, affixes = { 9 }, limit = 1980, elapsed = 858, deaths = 0, lost = 0 }
    for k, v in pairs(opts.key or {}) do key[k] = v end
    local DUI, ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(true), key = key, pull = opts.pull })
    DUI:Set("Quests", "keyDetails", opts.off ~= true)
    settle()
    return DUI, ns, key, SW.state.scenario.criteria
end
local function goalText(ns, i) return text(ns.Tracker.frames["scen:goals"].lines["goal:" .. i].count) end
local function changed() stub.FireEvent("SCENARIO_CRITERIA_UPDATE"); settle() end

T.test("key timer: each mark says how long its upgrade lasts, and only its name once it's gone", function()
    local _, ns, key = keyRun()
    local f = ns.Tracker.frames["scen:run"]
    T.eq(f.marks[1].label:GetText(), "+2  12:06"); T.eq(f.marks[2].label:GetText(), "+3  5:30")
    key.elapsed = 1188; ns.Tracker.TickTimers()
    T.eq(f.marks[2].label:GetText(), "+3  0:00")
    T.rgb({ f.marks[2].label:GetTextColor() }, DaylightUI.Style.INK.GOOD)
    key.elapsed = 1189; ns.Tracker.TickTimers()
    T.eq(f.marks[2].label:GetText(), "+3")
    T.rgb({ f.marks[2].label:GetTextColor() }, DaylightUI.Style.INK.OFF)
    clean()
end)

T.test("key timer: past the end the clock counts on, also when the game hides the time", function()
    local _, ns, key = keyRun({ key = { elapsed = 1980 } })
    local f = ns.Tracker.frames["scen:run"]
    T.eq(f.time:GetText(), "0:00"); T.eq(f.limit:GetText(), "/ 33:00")
    key.elapsed = 2063; ns.Tracker.TickTimers()
    T.eq(f.time:GetText(), "+1:23"); T.eq(f.limit:GetText(), "over time")
    T.rgb({ f.time:GetTextColor() }, DaylightUI.Style.INK.BAD)
    changed()
    T.eq(f.limit:GetText(), "over time", "a repaint keeps it")
    key.elapsed = stub.Secret(2100)
    stub.Advance(10); ns.Tracker.TickTimers()
    T.eq(f.time:GetText(), "+1:33")
    changed()
    T.truthy(ns.Tracker.frames["scen:run"], "the block stays")
    clean()
end)

T.test("key timer: a boss shows when it died, none for one nobody saw die", function()
    local _, ns, key, c = keyRun()
    T.eq(goalText(ns, 1), "", "dead before the first look: no made-up time")
    T.eq(goalText(ns, 3), "", "alive: no 0/1")
    key.elapsed = 1268
    c[3].done, c[4].done = true, true
    changed()
    T.eq(goalText(ns, 3), "21:08"); T.eq(goalText(ns, 4), "21:08", "two at once")
    key.elapsed = 1500; changed()
    T.eq(goalText(ns, 3), "21:08", "it stays")
    clean()
end)

T.test("key timer: boss times survive a reload, and never reach another key", function()
    local _, ns, key, c = keyRun()
    key.elapsed = 1268; c[3].done = true; changed()
    local kept = DaylightUI.DB.Character().questKey
    T.truthy(kept)
    local function again(k, elapsed, deaths, lost)
        local _, n2 = load({ instance = "Windrunner Spire", scenario = SW.dungeon(true),
            key = { level = k, affixes = {}, limit = 1980, elapsed = elapsed, deaths = deaths, lost = lost }, serverTime = kept.start + 1288 })
        DaylightUI.DB.Character().questKey = DaylightUI.DB.Copy(kept)
        SW.state.scenario.criteria[3].done = true
        wipe(n2.Scenario.seen)
        n2.Scenario.splits = nil
        DaylightUI:Set("Quests", "keyDetails", true); settle(); changed()
        return goalText(n2, 3)
    end
    -- The start moves with the clock: 20 s later, one death (15 s) in between.
    T.eq(again(12, 1303, 1, 15), "21:08", "the same run")
    T.eq(again(13, 1303, 1, 15), "", "another level")
    T.eq(again(12, 400, 0, 0), "", "the same dungeon and level, started later")
    clean()
end)

T.test("key timer: enemy forces have decimals, whole percent when the game's own count doesn't fit", function()
    local _, ns, _, c = keyRun()
    T.eq(goalText(ns, 5), "68.24%")
    T.near(ns.Tracker.frames["scen:goals"].lines["bar:5"].bar:GetValue(), 68.24, 0.001)
    c[5].raw = 68; changed()
    T.eq(goalText(ns, 5), "68%", "a count that says something else isn't believed")
    c[5].raw = nil; changed()
    T.eq(goalText(ns, 5), "68%")
    c[5].done, c[5].have, c[5].raw = true, 100, 345; changed()
    T.eq(goalText(ns, 5), "100.00%")
    local full = ns.Tracker.frames["scen:goals"].lines["bar:5"]
    T.truthy(full, "a full bar stays")
    local r, g, b = full.bar:GetStatusBarColor()
    T.truthy(g > r and g > b, "and turns green")
    clean()
end)

local function plates(ns, units)
    local old = { UnitExists, UnitCanAttack, UnitAffectingCombat, UnitIsDead }
    _G.UnitExists = function(u) if units[u] then return true end return old[1](u) end
    _G.UnitCanAttack = function(a, u) if units[u] then return true end return old[2](a, u) end
    _G.UnitAffectingCombat = function(u) if units[u] then return units[u] == "fights" end return old[3](u) end
    _G.UnitIsDead = function(u) if units[u] then return false end return old[4](u) end
    table.insert(stub.onReset, 1, function() _G.UnitExists, _G.UnitCanAttack, _G.UnitAffectingCombat, _G.UnitIsDead = unpack(old) end)
end
local function segs(ns)
    local out = {}
    for _, s in ipairs(ns.Scenario.pull and ns.Scenario.pull.segs or {}) do if s:IsShown() then out[#out + 1] = s end end
    return out
end

T.test("key timer: the pull's forces lie after the bar's fill, every value secret", function()
    local _, ns, _, c = keyRun({ pull = { nameplate1 = stub.Secret(12), nameplate3 = stub.Secret(9), nameplate4 = 5 } })
    local units = { nameplate1 = "fights", nameplate2 = "fights", nameplate3 = "fights", nameplate4 = "idle" }
    plates(ns, units)
    T.eq(#segs(ns), 0)
    stub.EnterCombat(); stub.SetRestriction("ChallengeMode", true)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1"); settle()
    local s = segs(ns)
    T.eq(#s, 2, "one worth nothing and one not in the fight are left out")
    T.eq(stub.Plain(s[1]:GetValue()), 12); T.eq(stub.Plain(s[2]:GetValue()), 9)
    T.eq(select(2, s[1]:GetMinMaxValues()), 340, "on the scale of the whole dungeon")
    units.nameplate1 = nil
    ns.Tracker.TickTimers()
    T.eq(#segs(ns), 1, "a dead one goes within a second")
    c[5].done = true; changed()
    T.eq(#segs(ns), 0, "all forces in: nothing left to add")
    stub.SetRestriction("ChallengeMode", false); stub.LeaveCombat()
    clean()
end)

T.test("key timer: leaving the key or folding the section takes the pull off the bar and stops looking", function()
    local _, ns = keyRun({ pull = { nameplate1 = 12 } })
    plates(ns, { nameplate1 = "fights" })
    ns.Tracker.TickTimers()
    T.eq(#segs(ns), 1)
    SW.state.scenario, SW.state.key, SW.state.instance = nil, nil, nil
    stub.FireEvent("SCENARIO_UPDATE"); settle()
    T.eq(#segs(ns), 0)
    ns.Tracker.TickTimers(); stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1"); settle()
    T.eq(#segs(ns), 0)
    clean()
end)

T.test("key timer: off, the block is what it was", function()
    local _, ns, key, c = keyRun({ off = true, pull = { nameplate1 = 12 } })
    plates(ns, { nameplate1 = "fights" })
    DaylightUI.DB.Character().questKey = nil
    local f = ns.Tracker.frames["scen:run"]
    T.eq(f.marks[1].label:GetText(), "+2")
    T.eq(goalText(ns, 1), "1/1"); T.eq(goalText(ns, 3), "0/1"); T.eq(goalText(ns, 5), "68%")
    key.elapsed = 2063; c[3].done, c[3].have = true, 1; changed(); ns.Tracker.TickTimers()
    T.eq(f.time:GetText(), "0:00"); T.eq(f.limit:GetText(), "/ 33:00")
    T.eq(goalText(ns, 3), "1/1"); T.eq(#segs(ns), 0)
    T.isnil(DaylightUI.DB.Character().questKey, "and nothing is saved")
    clean()
end)

T.test("key timer: on for everyone, a profile from before too", function()
    local _, ns = load({ instance = "Windrunner Spire", scenario = SW.dungeon(true), key = SW.KEY })
    T.eq(ns.DEFAULTS.keyDetails, true)
    T.eq(ns.Tracker.frames["scen:run"].marks[1].label:GetText(), "+2  12:06")
    local old = { barEnds1 = true, modules = { Quests = {} } }
    DaylightUI.DB.RunUpgrades(old)
    T.isnil(old.modules.Quests.keyDetails, "nothing pins it off")
end)

-- Hands a quest in the way the client and its own code do: the quest leaves the
-- log, and the game drops the priority if it was on that quest
-- (SuperTrackEventMixin:OnQuestTurnedIn). It picks nothing in its place.
local function handIn(id)
    for i, q in ipairs(QW.state.quests) do if q.id == id then table.remove(QW.state.quests, i); break end end
    if QW.state.focus == id then QW.state.focus = 0 end
    stub.FireEvent("QUEST_REMOVED", id, false)
    stub.FireEvent("QUEST_TURNED_IN", id, 0, 0)
end
local function campaignWorld(more, game)
    local spec = { quests = { QW.quest(1, "Stew"), QW.quest(2, "Trimming the Lightbloom"), QW.quest(3, "Port Detective"),
        QW.quest(4, "Curious Cultivation") }, campaign = { [2] = true, [3] = true, [4] = true } }
    for k, v in pairs(more or {}) do spec[k] = v end
    local _, ns = load(spec, game)
    local other = false
    C_SuperTrack.IsSuperTrackingAnything = function() return other or (QW.state.focus or 0) > 0 end
    _G.C_CampaignInfo = { GetCampaignID = function(id) return id == 3 and 20 or 10 end }
    stub.onReset[#stub.onReset + 1] = function() _G.C_CampaignInfo = nil end
    QW.state.focus = 2
    return ns, function(on) other = on end
end

T.test("next campaign quest: the same campaign's quest in the log becomes the priority", function()
    campaignWorld()
    handIn(2); settle()
    T.eq(QW.state.focus, 4, "its own campaign before another one listed sooner")
    handIn(4); settle()
    T.eq(QW.state.focus, 3, "then any campaign quest")
    handIn(3); settle()
    T.eq(QW.state.focus, 0, "never an ordinary quest")
    clean()
end)

T.test("next campaign quest: what the player follows stays", function()
    local _, follow = campaignWorld()
    QW.state.focus = 1
    handIn(2); settle()
    T.eq(QW.state.focus, 1, "another quest")
    QW.state.focus = 0; follow(true)
    handIn(4); settle()
    T.eq(QW.state.focus, 0, "a map pin")
    clean()
end)

T.test("next campaign quest: an ordinary hand-in and an untracked quest pick nothing", function()
    campaignWorld()
    QW.state.focus = 1
    handIn(1); settle()
    T.eq(QW.state.focus, 0)
    QW.state.quests[2].watched, QW.state.quests[3].watched = false, false
    handIn(2); settle()
    T.eq(QW.state.focus, 0, "the player took those off the list")
    clean()
end)

T.test("next campaign quest: waits for the talk, the map and the fight to end", function()
    campaignWorld()
    local exists, map = UnitExists, WorldMapFrame
    local talking, mapUp = true, false
    _G.UnitExists = function(u) if u == "questnpc" then return talking end return exists(u) end
    _G.WorldMapFrame = { IsShown = function() return mapUp end }
    handIn(2); settle()
    T.eq(QW.state.focus, 0, "the giver may be offering the next one")
    talking, mapUp = false, true; settle()
    T.eq(QW.state.focus, 0, "map open")
    mapUp = false; stub.combat = true; settle()
    T.eq(QW.state.focus, 0, "in a fight")
    stub.combat = false; settle()
    T.eq(QW.state.focus, 4)
    _G.UnitExists, _G.WorldMapFrame = exists, map
    clean()
end)

T.test("next campaign quest: the quest just accepted in the talk is left as the game picked it", function()
    campaignWorld()
    local exists, talking = UnitExists, true
    _G.UnitExists = function(u) if u == "questnpc" then return talking end return exists(u) end
    handIn(2); settle()
    table.insert(QW.state.quests, QW.quest(5, "Seeking Truth")); SW.state.campaign[5] = true
    QW.state.focus = 5
    stub.FireEvent("QUEST_ACCEPTED", 5); talking = false; settle()
    T.eq(QW.state.focus, 5)
    _G.UnitExists = exists
    clean()
end)

T.test("next campaign quest: Forever keeps the game's own way", function()
    campaignWorld(nil, "forever")
    handIn(2); settle()
    T.eq(QW.state.focus, 0)
    clean()
end)

-- The client can drop the priority as its quest finishes, before the hand-in.
T.test("finished priority: stays on the quest until it's handed in", function()
    campaignWorld()
    stub.FireEvent("SUPER_TRACKING_CHANGED"); settle()
    for _, q in ipairs(QW.state.quests) do if q.id == 2 then q.complete = true end end
    stub.FireEvent("QUEST_LOG_UPDATE")
    QW.state.focus = 0
    stub.FireEvent("SUPER_TRACKING_CHANGED"); settle()
    T.eq(QW.state.focus, 2, "back on the finished quest")
    handIn(2)
    stub.FireEvent("SUPER_TRACKING_CHANGED"); settle()
    T.eq(QW.state.focus, 4, "then the next campaign quest")
    clean()
end)
