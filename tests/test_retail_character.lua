local stub = require("stub")
local CW = require("charworld")
local CR = require("charworld_retail")

local function load(spec, opts)
    opts = opts or {}
    opts.character, opts.game = true, opts.game or "retail"
    local world = (opts.game == "retail" and CR or CW).world(spec)
    local before = opts.before
    opts.before = function() world(); if before then before() end end
    local DUI = stub.Load(opts)
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    return DUI, stub.character
end


-- Daylight UI's window picked on retail (a new profile there opens the game's), and opened.
local function open(spec)
    local DUI, ns = load(spec)
    DUI:Set("Character", "enabled", true); stub.RunTimers()
    ToggleCharacter("PaperDollFrame"); ns.Follow.Tick(); stub.RunTimers()
    return DUI, ns
end

local function ids(S, group)
    local out = {}
    for _, r in ipairs(S.Read(group)) do out[#out + 1] = r.id end
    return table.concat(out, " ")
end

local function rowOf(rows, id)
    for _, r in ipairs(rows) do
        if r.id == id then return r end
    end
end

local function shownTabs(ns)
    local out = {}
    for _, b in ipairs(ns.window.tabs) do
        if b:IsShown() then out[#out + 1] = b.id end
    end
    return table.concat(out, " ")
end

T.test("retail character: a new profile still opens the game's own window", function()
    local DUI = load({})
    T.eq(DUI:Get("Character", "enabled"), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail character: Daylight UI's window opens without an error, on the game's page", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2, items = { Head = CW.item("Helm", { level = 250 }) } })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(ns.Window.IsOpen(), true)
    T.eq(ns.window.current, "character")
    T.eq(ns.Slots.lent, true)
end)

T.test("retail character: no ranged or ammo slot, and the game is never asked for one", function()
    local _, ns = open({ class = "WARRIOR", specIndex = 1 })
    T.isnil(ns.Slots.frames.Ranged)
    T.isnil(ns.Slots.frames.Ammo)
    T.eq(#CW.Calls("badSlot"), 0, "a slot name retail doesn't have")
    T.eq(ns.Gear.UsesAmmo(), false)
    local n = 0
    for _ in pairs(ns.Slots.frames) do n = n + 1 end
    T.eq(n, 18)
    for _, key in ipairs(ns.Gear.Keys()) do T.truthy(key ~= "Ranged" and key ~= "Ammo", key) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail character: every slot finds its game button without the old GetInventorySlotInfo global", function()
    local _, ns = open({ class = "WARRIOR", specIndex = 1, items = { MainHand = CW.item("Axe", { level = 260 }) } })
    T.isnil(_G.GetInventorySlotInfo, "the fake retail has only C_PaperDollInfo's")
    for key, slot in pairs(ns.Slots.frames) do
        T.truthy(slot.button ~= nil, key .. " has no game button")
        T.truthy(ns.Gear.SlotId(key), key .. " has no slot id")
    end
    T.eq(ns.Slots.frames.MainHand.button, CharacterMainHandSlot)
    T.eq(ns.Gear.All(0.25).MainHand.name, "Axe")
end)

T.test("retail character: only the pages retail has (no pet, skills, PvP or statistics)", function()
    local _, ns = open({ class = "MAGE", specIndex = 2 })
    T.eq(shownTabs(ns), "character reputation", "currency joins once you have one, as in the game")
    for id in pairs(ns.Window.FOREVER_ONLY) do
        T.isnil(ns.window.pages[id], id .. " page")
        for _, p in ipairs(ns.Window.PAGES) do T.truthy(p.id ~= id, id .. " in the page list") end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail character: the stats are the game's two groups, by spec", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    local S = ns.Stats
    T.eq(table.concat(S.GROUPS, " "), "attributes enhancements")
    T.eq(ids(S, "attributes"), "str sta armor", "a tank's main stat only; no stagger at 0, no mana regen")
    T.eq(ids(S, "enhancements"), "crit haste mastery versatility speed dodge parry block", "leech and avoidance hide at 0")
    T.eq(S.Role(), "TANK")
    T.eq(S.Text(rowOf(S.Read("enhancements"), "haste")), "12.40%")
    T.eq(S.Text(rowOf(S.Read("enhancements"), "mastery")), "31.25%")
    T.eq(S.Text(rowOf(S.Read("enhancements"), "versatility")), "4.50%")
    for _, g in ipairs(S.GROUPS) do T.eq(S.IsOpen(g), true, g .. " open: there are only two") end
end)

T.test("retail character: a healer gets Intellect and mana regen, a damage dealer no dodge or parry", function()
    local _, ns = open({ class = "PALADIN", specIndex = 1 })
    T.eq(ids(ns.Stats, "attributes"), "int sta armor regen")
    T.eq(ns.Stats.Role(), "HEALER")
    local _, rogue = open({ class = "ROGUE", specIndex = 1 })
    CW.state.stats.shield = false
    T.eq(ids(rogue.Stats, "attributes"), "agi sta armor")
    T.eq(ids(rogue.Stats, "enhancements"), "crit haste mastery versatility speed")
end)

T.test("retail character: stagger, leech and avoidance show once there is some", function()
    local _, ns = open({ class = "MONK", specIndex = 1 })
    CW.state.stats.shield = false
    T.eq(ids(ns.Stats, "attributes"), "agi sta armor")
    CW.state.retail.stagger, CW.state.retail.leech, CW.state.retail.avoidance = 22.5, 3, 1.5
    T.eq(ids(ns.Stats, "attributes"), "agi sta armor stagger")
    T.eq(ids(ns.Stats, "enhancements"), "crit haste mastery versatility leech avoidance speed dodge parry")
end)

T.test("retail character: no spec picked yet shows every main stat, no error", function()
    local _, ns = open({ class = "WARRIOR" })
    T.eq(ids(ns.Stats, "attributes"), "str agi int sta armor")
    T.isnil(ns.Stats.Role())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail character: in combat the secret numbers draw, a sum keeps its last plain value", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    local S = ns.Stats
    T.eq(S.Text(rowOf(S.Read("enhancements"), "versatility")), "4.50%")
    CW.state.secret = true
    stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    local rows = S.Read("enhancements")
    local vers = rowOf(rows, "versatility")
    T.eq(vers.stale, true)
    T.eq(S.Text(vers), "4.50%")
    T.truthy(rowOf(rows, "haste") ~= nil, "a row that hides at 0 stays while the number can't be read")
    stub.FireEvent("MASTERY_UPDATE"); stub.FireEvent("UNIT_STATS", "player"); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail character: the item level is never under the game's lowest, as on its own sheet", function()
    local _, ns = open({ class = "WARRIOR", specIndex = 1, items = { Chest = CW.item("A", { level = 200 }) } })
    local G = ns.Gear
    local worn = G.Summary(G.All(0.25)).level
    CW.state.retail.minLevel = worn + 40
    T.eq(G.Summary(G.All(0.25)).level, worn + 40)
    CW.state.retail.minLevel = 0
    T.eq(G.Summary(G.All(0.25)).level, worn)
end)

-- Reputation: retail's three kinds of faction (ReputationFrame.lua).
local FACTIONS = {
    CW.faction("Stormwind", 6, 4000, 3000, 9000),
    CW.faction("Brann", 4, 300, 0, 3000, { friend = { reaction = "Good Friend", standing = 9200, reactionThreshold = 8400, nextThreshold = 12600 } }),
    CW.faction("Best Buddy", 4, 0, 0, 0, { friend = { reaction = "Best Friend", standing = 42000, reactionThreshold = 42000 } }),
    CW.faction("Council of Dornogal", 8, 0, 0, 0, { renown = { level = 12, earned = 800, threshold = 2500 } }),
    CW.faction("The Assembly of the Deeps", 8, 0, 0, 0, { renown = { level = 25, earned = 0, threshold = 2500, max = true } }),
    CW.faction("Ironforge", 8, 42999, 42000, 43000),
}

local function byName(list, name)
    for _, f in ipairs(list) do
        if f.name == name then return f end
    end
end

T.test("retail reputation: a friendship shows its own rank and bar, a finished one is full", function()
    local _, ns = open({ factions = FACTIONS })
    local R = ns.Reputation
    local list = R.Read()
    local brann = byName(list, "Brann")
    T.eq(brann.standing, "Good Friend")
    local bar = R.Bar(brann)
    T.eq(bar.value, 800); T.eq(bar.max, 4200)
    T.eq(bar.key, "REP_5", "friendships are drawn as Friendly, as the game does")
    T.eq(R.BarText(brann), "800 / 4,200")
    local best = byName(list, "Best Buddy")
    T.eq(R.Bar(best).value, R.Bar(best).max)
    T.isnil(R.BarText(best)); T.isnil(R.Progress(best))
    for _, item in ipairs(R.Items(list)) do
        if item.data == brann then T.eq(item.right, "Good Friend") end
    end
end)

T.test("retail reputation: a renown faction shows its level and this level's progress", function()
    local _, ns = open({ factions = FACTIONS })
    local R = ns.Reputation
    local list = R.Read()
    local council = byName(list, "Council of Dornogal")
    T.eq(council.standing, "Renown 12")
    local bar = R.Bar(council)
    T.eq(bar.value, 800); T.eq(bar.max, 2500)
    T.isnil(bar.key, "its own blue, not a standing's color")
    T.near(bar.rgb[3], 0.953, 0.001)
    local deeps = byName(list, "The Assembly of the Deeps")
    T.eq(deeps.standing, "Renown 25")
    T.eq(R.Bar(deeps).value, R.Bar(deeps).max, "top renown: a full bar")
    T.isnil(R.BarText(deeps))
end)

T.test("retail reputation: a plain faction reads as before, and Exalted is a full bar", function()
    local _, ns = open({ factions = FACTIONS })
    local R = ns.Reputation
    local list = R.Read()
    local sw = byName(list, "Stormwind")
    T.isnil(sw.standing); T.isnil(sw.full)
    T.eq(R.Bar(sw).value, 1000); T.eq(R.Bar(sw).max, 6000); T.eq(R.Bar(sw).key, "REP_6")
    local forge = byName(list, "Ironforge")
    T.eq(R.Bar(forge).value, R.Bar(forge).max)
    T.isnil(R.BarText(forge))
    ns.Window.ShowPage("reputation"); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The same world on Forever: nothing above reaches it.
T.test("forever character: ranged and ammo slots, six stat groups and every page stay", function()
    local DUI, ns = load({ class = "HUNTER", usesAmmo = true, factions = FACTIONS }, { game = "forever" })
    T.eq(DUI:Get("Character", "enabled"), true)
    ToggleCharacter("PaperDollFrame"); ns.Follow.Tick(); stub.RunTimers()
    T.truthy(ns.Slots.frames.Ranged ~= nil); T.truthy(ns.Slots.frames.Ammo ~= nil)
    T.eq(table.concat(ns.Gear.BOTTOM, " "), "MainHand SecondaryHand Ranged")
    T.eq(table.concat(ns.Stats.GROUPS, " "), "attributes attack ranged spell defense resistances")
    T.isnil(ns.Stats.ROWS.enhancements)
    local pages = {}
    for _, p in ipairs(ns.Window.PAGES) do pages[#pages + 1] = p.id end
    T.eq(table.concat(pages, " "), "character pet reputation skills pvp currency statistics")
    local brann = byName(ns.Reputation.Read(), "Brann")
    T.isnil(brann.standing, "Forever has no friendships: the faction's own numbers")
    T.eq(ns.Reputation.Bar(brann).value, 300)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
