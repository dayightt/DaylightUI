local stub = require("stub")

-- DaylightUI.API 1.6: the info panel. Plugins add data texts (any slot can
-- show them), data panels of their own (slots on a frame of theirs, picked
-- with Shift+right-click), and read and paint the damage meters.

local PW = require("panelworld")

local function load()
    local DUI = PW.login()
    return DUI.API, stub.infopanel
end

local function fishText(me, state)
    return me.AddDataText("fish", {
        label = "Fish", events = { "BAG_UPDATE_DELAYED" },
        text = function() return "Fish", tostring(state.n) end,
        tooltip = function(tip) tip.Line("Caught", tostring(state.n)) end,
        click = function(button) state.clicked = button end,
    })
end

local function slotText(s) return s.text:GetText() or "" end

T.test("api info: a plugin's data text shows in a slot, redraws on its events and asks", function()
    local API, ns = load()
    local me = API.For("Angler")
    local state = { n = 3 }
    T.eq(fishText(me, state), true)
    local DT = ns.DataTexts
    T.truthy(DT.TEXTS["Angler:fish"], "in the texts")
    T.eq(DT.NAMES["Angler:fish"], "Fish", "named in the slot menus")
    DaylightUI:Set("InfoPanel", "data.enabled", true)
    DaylightUI:Set("InfoPanel", "data.slot1", "Angler:fish")
    stub.RunTimers()
    PW.settle()
    local s = DT.slots[1]
    T.eq(s.key, "Angler:fish")
    T.truthy(string.find(slotText(s), "3", 1, true), "its value")
    state.n = 4
    stub.FireEvent("BAG_UPDATE_DELAYED")
    T.truthy(string.find(slotText(s), "4", 1, true), "redrawn on its event")
    state.n = 9
    me.UpdateDataText("fish")
    T.truthy(string.find(slotText(s), "9", 1, true), "redrawn when it asks")
    s:GetScript("OnClick")(s, "LeftButton")
    T.eq(state.clicked, "LeftButton")
    T.eq(me.AddDataText("bad", { label = "x" }), false, "a text function is needed")
end)

T.test("api info: a plugin's sample shows only in test mode", function()
    local API, ns = load()
    local me = API.For("Angler")
    me.AddDataText("fish", { label = "Fish", sample = "Sampled", text = function() return "Fish", "Hooked" end })
    DaylightUI:Set("InfoPanel", "data.enabled", true)
    DaylightUI:Set("InfoPanel", "data.slot1", "Angler:fish")
    stub.RunTimers()
    PW.settle()
    local s = ns.DataTexts.slots[1]
    T.truthy(string.find(slotText(s), "Hooked", 1, true), "its own text out of test mode")
    T.falsy(string.find(slotText(s), "Sampled", 1, true), "not the sample")
    DaylightUI.testMode = true
    me.UpdateDataText("fish")
    T.truthy(string.find(slotText(s), "Sampled", 1, true), "the sample in test mode")
    DaylightUI.testMode = nil
end)

T.test("api info: an error in a plugin's text is named and the strip keeps going", function()
    local API, ns = load()
    local me = API.For("Broken")
    me.AddDataText("boom", { label = "Boom", text = function() error("nope") end })
    DaylightUI:Set("InfoPanel", "data.enabled", true)
    DaylightUI:Set("InfoPanel", "data.slot1", "Broken:boom")
    DaylightUI:Set("InfoPanel", "data.slot2", "gold")
    stub.RunTimers()
    local named = false
    for _, line in ipairs(stub.errors) do if string.find(line, "Broken", 1, true) then named = true end end
    T.truthy(named, "the error names the plugin")
    T.truthy(ns.DataTexts.slots[2]:IsShown(), "the gold text still shows")
end)

T.test("api info: a data panel lays slots on the plugin's frame, picked with Shift+right-click", function()
    local API, ns = load()
    local me = API.For("Angler")
    fishText(me, { n = 2 })
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(300, 20)
    T.eq(me.AddDataPanel("bar", f, { count = 3, slots = { "gold", "Angler:fish" } }), true)
    stub.RunTimers()
    local p = ns.Broker.panels["Angler:bar"]
    T.truthy(p, "made")
    local slots = p.strip.slots
    T.eq(slots[1].key, "gold")
    T.eq(slots[2].key, "Angler:fish")
    T.eq(slots[3].key, ns.Broker.EMPTY, "an empty slot waits for a pick")
    T.eq(slots[1]:GetParent(), f, "on the plugin's frame")
    -- Shift+right-click opens the menu; picking saves it.
    local shift = _G.IsShiftKeyDown
    _G.IsShiftKeyDown = function() return true end
    local picked
    local open = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, keys, _, _, onPick) picked = keys; onPick("bags") end
    slots[3]:GetScript("OnClick")(slots[3], "RightButton")
    DaylightUI.Widgets.OpenMenu, _G.IsShiftKeyDown = open, shift
    T.truthy(picked and #picked > 3, "every text offered")
    T.eq(p.strip.slots[3].key, "bags")
    T.eq(stub.infopanel.module.db.data.panels["Angler:bar"].slot3, "bags", "kept in the settings")
    T.eq(me.AddDataPanel("x", "not a frame"), false)
end)

T.test("api info: meter windows, modes and what a window shows", function()
    local API, ns = load()
    local wins = API.MeterWindows()
    T.eq(wins[1].id, "main"); T.eq(wins[1].kind, "meter"); T.eq(wins[1].mode, "damage")
    T.eq(wins[2].id, "threat")
    T.truthy(API.GetMeterWindow("main"), "the panel's meter")
    local modes = API.MeterModes()
    T.eq(modes[1].key, "damage")
    stub.meter.sources = {
        { name = "Teft", classFilename = "WARRIOR", totalAmount = 5000, amountPerSecond = 50, isLocalPlayer = true },
        { name = "Rock", classFilename = "HUNTER", totalAmount = 2500, amountPerSecond = 25 },
    }
    local rows = API.MeterRows("main")
    T.eq(#rows, 2)
    T.eq(rows[1].name, "Teft"); T.eq(rows[1].rank, 1); T.eq(rows[1].amount, 5000)
    T.eq(rows[1].isMine, true); T.eq(rows[2].class, "HUNTER")
    T.eq(API.SetMeterMode("main", "healing"), true)
    T.eq(DaylightUI:Get("InfoPanel", "meter.mode"), "healing")
    T.eq(API.SetMeterMode("main", "nope"), false)
    T.eq(API.SetMeterMode("threat", "damage"), false, "only meters have modes")
    local reset = 0
    API.On("MeterReset", function() reset = reset + 1 end)
    T.eq(API.ResetMeters(), true)
    T.eq(reset, 1)
    local opened
    local open = ns.BreakdownWindow.Open
    ns.BreakdownWindow.Open = function(_, src) opened = src end
    DaylightUI:Set("InfoPanel", "meter.mode", "damage")
    T.eq(API.OpenMeterBreakdown("main", 2), true)
    ns.BreakdownWindow.Open = open
    T.eq(opened and opened.name, "Rock")
end)

T.test("api info: fight start and end", function()
    local API = load()
    local log = {}
    API.On("MeterFightStarted", function() log[#log + 1] = "start" end)
    API.On("MeterFightEnded", function(sec) log[#log + 1] = "end" end)
    stub.EnterCombat()
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(log[1], "start"); T.eq(log[2], "end")
end)

T.test("api info: meter rows are painted with who they show; claimed colors stay the plugin's", function()
    local API, ns = load()
    local M = ns.Meter
    stub.meter.sources = {
        { name = "Teft", classFilename = "WARRIOR", totalAmount = 5000 },
        { name = "Rock", classFilename = "HUNTER", totalAmount = 2500 },
    }
    M.Draw()
    local calls = {}
    local h = API.For("Skinner").Paint("meterrow", function(row, parts, info)
        calls[#calls + 1] = info
        parts.name:SetTextColor(0, 1, 0)
        parts.fill:SetVertexColor(1, 0, 1)
    end, { owns = { "name", "fill" } })
    T.truthy(#calls >= 2, "painted at once")
    local row = PW.bars(ns.Panel.meterArea)[1]
    T.eq(API.Parts(row).name, row.name)
    calls = {}
    M.Draw()
    T.eq(#calls, 0, "nothing new: no paint")
    stub.meter.sources[1], stub.meter.sources[2] = stub.meter.sources[2], stub.meter.sources[1]
    M.Draw()
    T.truthy(#calls >= 2, "someone else in each row")
    local first
    for _, i in ipairs(calls) do if i.rank == 1 then first = i end end
    T.eq(first.name, "Rock"); T.eq(first.window, "main"); T.eq(first.mode, "damage")
    local r, g = row.name:GetTextColor()
    T.eq(r, 0); T.eq(g, 1)
    API.Off(h)
    r = row.name:GetTextColor()
    T.truthy(r ~= 0, "Daylight UI's colors back")
end)

-- 1.25: a key per player, and their breakdown as data.
local function crew()
    return {
        { name = "Teft", sourceGUID = "Player-1", classFilename = "WARRIOR", totalAmount = 5000, isLocalPlayer = true },
        { name = "Rock", sourceGUID = "Player-2", classFilename = "HUNTER", totalAmount = 2500 },
        { name = "Chasmfiend", sourceGUID = "Creature-0-77", sourceCreatureID = 77, classFilename = "", totalAmount = 900 },
    }
end

T.test("api info: a meter row keeps one key before, in and after a fight, while the order changes", function()
    local API, ns = load()
    stub.meter.sources = crew()
    ns.Meter.Draw()
    local before = {}
    for _, r in ipairs(API.MeterRows("main")) do before[r.name] = r.key end
    T.eq(before.Teft, "p:Player-1"); T.eq(before.Rock, "p:Player-2")
    T.eq(before.Chasmfiend, "c:77", "a mob by its creature id")
    stub.meter.sources = { crew()[2], crew()[1], crew()[3] }
    stub.SetRestriction("Encounter", true)
    stub.EnterCombat()
    ns.Meter.Draw()
    local rows = API.MeterRows("main")
    T.truthy(issecretvalue(rows[1].name), "names are secret in the fight")
    T.eq(rows[1].key, "p:Player-2", "Rock, now first, keeps his key")
    T.eq(rows[2].key, "p:Player-1")
    -- The game's docs keep a mob's creature id secret in a fight too.
    T.isnil(rows[3].key, "a mob in a fight can't be told: no key rather than a wrong one")
    stub.LeaveCombat()
    stub.SetRestriction("Encounter", false)
    ns.Meter.Draw()
    T.eq(API.MeterRows("main")[1].key, "p:Player-2", "and after it")
end)

T.test("api info: two players of one class get no key in a fight, never a shared one", function()
    local API, ns = load()
    stub.meter.sources = {
        { name = "Teft", sourceGUID = "Player-1", classFilename = "WARRIOR", totalAmount = 5000 },
        { name = "Skar", sourceGUID = "Player-3", classFilename = "WARRIOR", totalAmount = 4000 },
    }
    ns.Meter.Draw()
    local plain = API.MeterRows("main")
    T.eq(plain[1].key, "p:Player-1"); T.eq(plain[2].key, "p:Player-3", "out of a fight each has its own")
    stub.EnterCombat()
    ns.Meter.Draw()
    local rows = API.MeterRows("main")
    T.isnil(rows[1].key); T.isnil(rows[2].key)
    stub.LeaveCombat()
end)

T.test("api info: a player's breakdown: spells and targets, secret ones handed over whole", function()
    local API, ns = load()
    stub.meter.sources = crew()
    stub.meter.spells = {
        { spellID = 133, creatureName = "Fireball", totalAmount = 3000, amountPerSecond = 30,
          combatSpellDetails = { unitName = "Chasmfiend", unitClassFilename = "", amount = 3000 } },
        { spellID = 116, creatureName = "Frostbolt", totalAmount = 2000, amountPerSecond = 20,
          combatSpellDetails = { unitName = "Sadeas", unitClassFilename = "", amount = 2000 } },
    }
    ns.Meter.Draw()
    local b = API.MeterBreakdown("main", 1)
    T.truthy(b, "data for the first row")
    T.eq(b.key, "p:Player-1")
    T.eq(#b.spells, 2); T.eq(b.spells[1].amount, 3000); T.eq(b.spells[1].id, 133)
    T.eq(#b.targets, 2); T.eq(b.targets[1].name, "Chasmfiend")
    b.spells[1].amount = 1
    T.eq(API.MeterBreakdown("main", 1).spells[1].amount, 3000, "a copy: the plugin can't change Daylight UI's")
    stub.SetRestriction("Encounter", true)
    stub.EnterCombat()
    ns.Meter.Draw()
    b = API.MeterBreakdown("main", 1)
    T.truthy(b.spells and issecretvalue(b.spells[1].amount), "amounts handed over whole")
    T.isnil(b.targets, "targets compare names: they wait")
    T.eq(b.why.targets, "wait")
    stub.LeaveCombat()
    stub.SetRestriction("Encounter", false)
    T.isnil(API.MeterBreakdown("main", 9), "no such rank")
    T.isnil(API.MeterBreakdown("threat", 1), "the threat meter has no breakdown")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api info: a death's log in deaths mode", function()
    local API, ns = load()
    DaylightUI:Set("InfoPanel", "meter.mode", "deaths")
    stub.RunTimers()
    stub.meter.sources = { { name = "Rock", sourceGUID = "Player-2", classFilename = "HUNTER", deathRecapID = 7, totalAmount = 1 } }
    stub.meter.recaps = { [7] = { maxHealth = 1000, events = {
        { event = "SPELL_DAMAGE", timestamp = 10.5, spellId = 1, spellName = "Fireball", sourceName = "Sadeas",
          amount = 400, overkill = 120, currentHP = 0 },
        { event = "SWING_DAMAGE", timestamp = 9, amount = 300, currentHP = 400 },
    } } }
    ns.Meter.Draw()
    local b = API.MeterBreakdown("main", 1)
    T.eq(b.key, "d:7", "each death its own key")
    T.eq(#b.deaths, 2)
    T.eq(b.deaths[2].spell, "Fireball"); T.eq(b.deaths[2].killing, true, "the killing blow last")
end)

T.test("api info: the fight list names each fight and a pick shows it", function()
    local API, ns = load()
    stub.meter.fights = { { sessionID = 1, name = "Sadeas", durationSeconds = 94 },
                          { sessionID = 2, name = "Chasmfiend", durationSeconds = 30 } }
    stub.RunTimers()
    local list = API.MeterFights("main")
    T.eq(list[1].key, "overall"); T.eq(list[2].key, "current")
    T.eq(list[3].fight, 1, "then each earlier fight")
    T.truthy(list[3].text:find("Sadeas"), "named for what was fought")
    T.eq(list[2].picked, true, "Current to start with")
    T.eq(API.PickMeterFight("main", list[3].key), true)
    T.eq(ns.Meter.fight, 1, "the earlier fight shows")
    T.eq(API.MeterFights("main")[3].picked, true)
    T.eq(API.PickMeterFight("main", "overall"), true)
    T.eq(DaylightUI:Get("InfoPanel", "meter.session"), "overall")
    T.isnil(ns.Meter.fight)
    T.eq(API.PickMeterFight("main", "nope"), false)
    T.eq(API.PickMeterFight("threat", "overall"), false, "the threat meter has no fights")
end)

T.test("api info: setting a window's session", function()
    local API = load()
    T.eq(API.SetMeterSession("main", "overall"), true)
    T.eq(DaylightUI:Get("InfoPanel", "meter.session"), "overall")
    T.eq(API.SetMeterSession("main", "current"), true)
    T.eq(DaylightUI:Get("InfoPanel", "meter.session"), "current")
    T.eq(API.SetMeterSession("main", "yesterday"), false)
    T.eq(API.SetMeterSession("threat", "overall"), false, "a threat meter has no session")
end)

T.test("api info: reporting a player opens the report window for them", function()
    local API, ns = load()
    stub.meter.sources = crew()
    ns.Meter.Draw()
    T.eq(API.ReportMeterPlayer("main", 2), true)
    T.truthy(ns.Report.frame and ns.Report.frame:IsShown(), "the window is open")
    T.eq(ns.Report.who and ns.Report.who.name, "Rock")
    T.eq(API.ReportMeterPlayer("main", 2), true)
    T.truthy(ns.Report.frame:IsShown(), "asked again, it stays open")
    T.eq(API.ReportMeterPlayer("main", 9), false)
end)

T.test("api info: adding, renaming, moving and removing meter windows", function()
    local API, ns = load()
    local presets = API.MeterPresets()
    T.eq(presets[1].key, "damage")
    local a = API.AddMeterWindow("healing")
    local b = API.AddMeterWindow("summary")
    T.truthy(a and b)
    stub.RunTimers()
    T.truthy(API.GetMeterWindow(a), "shown at once")
    T.isnil(API.AddMeterWindow("nope"))
    T.eq(API.RenameMeterWindow(a, "  Heals  "), true)
    local names = {}
    for _, w in ipairs(API.MeterWindows()) do names[w.id] = w.name end
    T.eq(names[a], "Heals")
    T.eq(API.MoveMeterWindow(b, -1), true)
    local order = API.MeterWindows()
    T.eq(order[3].id, b, "moved up past the other")
    T.eq(API.MoveMeterWindow(b, -1), false, "the built-in two stay first")
    T.eq(API.RemoveMeterWindow("main"), false, "the panel's meter stays")
    T.eq(API.RemoveMeterWindow(a), true)
    T.isnil(ns.module.db.meters.windows[a])
    for _ = 1, 12 do API.AddMeterWindow("damage") end
    T.eq(#ns.module.db.meters.order, ns.Windows.MAX, "no more than the most")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
