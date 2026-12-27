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

T.test("retail character: a new profile opens Daylight UI's window, and turning it off gives the game's back", function()
    local DUI, ns = load({})
    T.eq(DUI:Get("Character", "enabled"), true)
    ToggleCharacter("PaperDollFrame"); ns.Follow.Tick(); stub.RunTimers()
    T.eq(ns.Window.IsOpen(), true)
    DUI:Set("Character", "enabled", false); stub.RunTimers()
    T.falsy(ns.Window.IsOpen())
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

-- The right column: the game's three side tabs (PAPERDOLL_SIDEBARS).
local function plain(fs) return ((fs:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
T.test("retail sidebar: three tabs, Stats picked on open", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    local S = ns.Sidebar
    T.eq(table.concat(S.PANES, " "), "stats titles sets")
    for _, id in ipairs(S.PANES) do T.truthy(S.tabs[id] and S.tabs[id]:IsShown(), id .. " tab") end
    T.eq(S.current, "stats")
    T.truthy(S.tabs.stats.picked); T.falsy(S.tabs.titles.picked)
    T.eq(ns.window.pages.character.stats:IsShown(), true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail sidebar: a tab swaps the pane, and the stats come back", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    local S, page = ns.Sidebar, ns.window.pages.character
    S.tabs.titles:Click(); stub.RunTimers()
    T.eq(S.current, "titles")
    T.eq(page.stats:IsShown(), false); T.eq(S.level:IsShown(), false)
    T.eq(S.panes.titles.frame:IsShown(), true)
    S.tabs.sets:Click(); stub.RunTimers()
    T.eq(S.panes.titles.frame:IsShown(), false); T.eq(S.panes.sets.frame:IsShown(), true)
    S.tabs.stats:Click(); stub.RunTimers()
    T.eq(page.stats:IsShown(), true); T.eq(S.level:IsShown(), true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail sidebar: the footer's Equipment sets button opens the Sets pane, not Forever's panel", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    ns.window.pages.character.foot.sets:Click(); stub.RunTimers()
    T.eq(ns.Sidebar.current, "sets")
    T.isnil(ns.Sets.panel, "Forever's side panel is never built")
end)

T.test("forever: no tabs, the stats column is where it was", function()
    local _, ns = load({ class = "WARRIOR" }, { game = "forever" })
    ToggleCharacter("PaperDollFrame"); ns.Follow.Tick(); stub.RunTimers()
    T.falsy(ns.Sidebar)
    local page, P = ns.window.pages.character, ns.CharacterPage
    local R = P.Rects(ns.Window.Width(), ns.Window.H - ns.Window.HEADER, true, 0)
    T.eq(page.stats:GetHeight(), R.stats.h)
    local _, _, _, x = page.stats:GetPoint(1)
    T.eq(x, R.stats.x)   -- its height is the whole column's; the opening lift still moves its y here
    T.truthy(string.find(page.foot.level:GetText() or "", "Item level", 1, true), "the footer keeps its item level")
end)

-- Item level leads the column (PaperDollFrame_SetItemLevel).
T.test("retail stats: the item level leads the column, with what's in the bags", function()
    local DUI, ns = open({ class = "PALADIN", specIndex = 2 })
    DUI:Set("general", "motion", false)   -- no counting up: the number at once
    stub.RunTimers()
    local S = ns.Sidebar
    local shown, overall, equipped = ns.Gear.Levels()
    T.eq(shown, math.floor(CW.state.stats.avg)); T.eq(overall, math.floor(CW.state.stats.avg + 1)); T.eq(equipped, CW.state.stats.avg)
    T.eq(plain(S.level.num), tostring(shown))
    T.eq((select(2, S.level.num:GetFont())), 62)
    T.truthy(string.find(S.level.sub:GetText(), tostring(overall) .. " in bags", 1, true), S.level.sub:GetText())
    T.eq(ns.window.pages.character.foot.level:GetText() or "", "", "not said twice: the footer keeps durability only")
    CW.state.retail.minLevel = shown + 30
    stub.FireEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE"); stub.RunTimers()
    T.eq(plain(S.level.num), tostring(shown + 30))
    T.falsy(string.find(S.level.sub:GetText(), "in bags", 1, true), "nothing better in the bags than what shows")
end)

T.test("retail stats: the item level hover says overall, equipped and PvP as the game's", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    CW.state.retail.pvpLevel = 310
    local lines = ns.Sidebar.LevelTip()
    local all = table.concat(lines, " | ")
    local _, overall, equipped = ns.Gear.Levels()
    T.truthy(string.find(all, tostring(overall), 1, true), all)
    T.truthy(string.find(all, tostring(math.floor(equipped)), 1, true), all)
    T.truthy(string.find(all, "310", 1, true), all)
    CW.state.retail.pvpLevel = nil
    T.falsy(string.find(table.concat(ns.Sidebar.LevelTip(), " | "), "PvP", 1, true), "no PvP line when it is the same")
end)

T.test("retail stats: a percent shows its rating beside it, none where the game has none", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    local S = ns.Stats
    CW.state.retail.ratings = { [18] = 1840, [26] = 3310, [29] = 720, [9] = 2940 }
    local rows = S.Read("enhancements")
    T.eq(rowOf(rows, "haste").rating, 1840)
    T.eq(rowOf(rows, "mastery").rating, 3310)
    T.eq(rowOf(rows, "versatility").rating, 720)
    T.eq(rowOf(rows, "crit").rating, 2940)
    T.isnil(rowOf(rows, "speed").rating, "no rating: no number")
    T.isnil(rowOf(rows, "dodge").rating)
    ns.Window.Refresh(); stub.RunTimers()
    local page = ns.window.pages.character
    local found
    for _, r in ipairs(page.stats.groups.enhancements.rows) do
        if r.row and r.row.id == "haste" then found = r end
    end
    T.eq(found.rating:GetText(), "1,840")
    T.eq(found.rating:IsShown(), true)
    for _, r in ipairs(page.stats.groups.attributes.rows) do T.falsy(r.rating:IsShown(), "attributes have none") end
end)

T.test("retail stats: a rating that is secret in a fight keeps its last value", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    CW.state.retail.ratings = { [18] = 1840 }
    T.eq(rowOf(ns.Stats.Read("enhancements"), "haste").rating, 1840)
    CW.state.secret = true
    T.eq(rowOf(ns.Stats.Read("enhancements"), "haste").rating, 1840)
    ns.Window.Refresh(); stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail stats: speed repaints on its own event, a spec switch too", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    CW.state.retail.speed = 9.5
    stub.FireEvent("SPEED_UPDATE"); stub.RunTimers()
    local page = ns.window.pages.character
    local seen
    for _, r in ipairs(page.stats.groups.enhancements.rows) do
        if r:IsShown() and r.row.id == "speed" then seen = r.value:GetText() end
    end
    T.eq(seen, "9.50%")
    CW.state.specIndex = 1
    stub.FireEvent("ACTIVE_TALENT_GROUP_CHANGED"); stub.RunTimers()
    T.eq(page.stats.groups.attributes.rows[1].row.id, "int")
end)

-- The titles pane (PaperDollTitlesPane).
local TITLES = { { name = "Private ", known = true }, { name = "Corporal", known = false }, { name = " the Patient", known = true },
                 { name = "Jenkins", known = true } }

local function openPane(id, spec)
    spec.class, spec.specIndex = spec.class or "PALADIN", spec.specIndex or 2
    local DUI, ns = open(spec)
    ns.Sidebar.tabs[id]:Click(); stub.RunTimers()
    return ns, DUI
end

local function titleRows(ns)
    local out = {}
    for _, r in ipairs(ns.Titles.list.rows) do if r:IsShown() then out[#out + 1] = r end end
    return out
end

-- The mouse comes onto the row, which lays the secure button over it, and clicks.
local function clickTitle(ns, key)
    local row
    for _, r in ipairs(titleRows(ns)) do if r.item.key == key then row = r end end
    assert(row, "no row " .. tostring(key))
    row.GetLeft = function() return 100 end
    row.GetBottom = function() return 200 end
    row:GetScript("OnEnter")(row)
    local b = _G[ns.Titles.CAST]
    assert(b and b:IsShown(), "the secure button is over the row")
    stub.Key(stub.SecureClick, b, "LeftButton", false)
end

T.test("retail titles: the Titles chip lists every known title, None first, a click wears it", function()
    local ns = openPane("titles", { titles = TITLES, title = 1 })
    local names = {}
    for _, r in ipairs(titleRows(ns)) do names[#names + 1] = r.item.text end
    T.eq(#names, 4, "three known and none")
    T.eq(names[2], "Jenkins"); T.eq(names[3], "Private"); T.eq(names[4], "the Patient")
    T.eq(titleRows(ns)[1].item.key, "-1")
    T.eq(ns.Titles.list.selectedKey, "1", "the one you wear is marked")
    clickTitle(ns, "3")
    T.deq(CW.Calls("SetCurrentTitle"), { 3 })
    clickTitle(ns, "-1")
    T.deq(CW.Calls("SetCurrentTitle"), { 3, -1 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail titles: search narrows the list", function()
    local ns = openPane("titles", { titles = TITLES })
    ns.Titles.frame.search:SetText("PAT"); stub.RunTimers()
    ns.Titles.Refresh(true)
    T.eq(#titleRows(ns), 1); T.eq(titleRows(ns)[1].item.text, "the Patient")
    ns.Titles.frame.search:SetText("zzz"); ns.Titles.Refresh(true)
    T.eq(#titleRows(ns), 0)
    T.eq(ns.Titles.frame.empty:GetText(), "No titles match.")
end)

T.test("retail titles: 400 titles make only the rows in view", function()
    local many = {}
    for i = 1, 400 do many[i] = { name = string.format("Title %03d", i), known = true } end
    local ns = openPane("titles", { titles = many })
    T.eq(#ns.Titles.list.items, 401)
    T.truthy(#ns.Titles.list.rows < 40, #ns.Titles.list.rows .. " rows built")
    T.eq(ns.Titles.list.offset, 0)
    ns.List.Scroll(ns.Titles.list, 1000)
    local rows = titleRows(ns)
    T.eq(rows[#rows].item.text, "Title 400")
end)

T.test("retail titles: the pane opens at the one you wear", function()
    local many = {}
    for i = 1, 200 do many[i] = { name = string.format("Title %03d", i), known = true } end
    local ns = openPane("titles", { titles = many, title = 150 })
    local seen
    for _, r in ipairs(titleRows(ns)) do seen = seen or r.item.key == "150" end
    T.eq(seen, true)
end)

T.test("retail titles: a row scrolled under the button wears the title it shows now", function()
    local many = {}
    for i = 1, 60 do many[i] = { name = string.format("Title %03d", i), known = true } end
    local ns = openPane("titles", { titles = many })
    local row = titleRows(ns)[3]
    row.GetLeft = function() return 100 end
    row.GetBottom = function() return 200 end
    row:GetScript("OnEnter")(row)
    ns.List.Scroll(ns.Titles.list, 5)
    local want = tonumber(row.item.key)
    stub.Key(stub.SecureClick, _G[ns.Titles.CAST], "LeftButton", false)
    T.deq(CW.Calls("SetCurrentTitle"), { want })
end)

T.test("retail titles: the worn one follows a change made elsewhere", function()
    local ns = openPane("titles", { titles = TITLES, title = 1 })
    CW.state.title = 4
    stub.FireEvent("UNIT_NAME_UPDATE", "player"); stub.RunTimers()
    T.eq(ns.Titles.list.selectedKey, "4")
end)

T.test("retail titles: in a fight a click says not in combat, with no blocked call", function()
    local ns = openPane("titles", { titles = TITLES, title = 1 })
    stub.EnterCombat()
    local row = titleRows(ns)[2]
    row:Click()
    T.deq(CW.Calls("SetCurrentTitle"), {})
    T.eq(ns.Titles.list.selectedKey, "1", "the mark stays on the one you wear")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The sets pane (PaperDollEquipmentManagerPane).
local function SETS()
    return { { id = 1, name = "Fishing", items = {} }, { id = 2, name = "Tank", worn = true, spec = 2, items = {} },
             { id = 3, name = "Healing", spec = 1, lost = 2, items = {} } }
end

local function setRow(ns, id)
    for _, b in ipairs(ns.SetList.frame.stack.used) do
        if b.lineSpec and b:IsShown() and b.setID == id and (id or b.lineSpec.id == "new") then return b end
    end
end

local function menuRow(key)
    for i = 1, 40 do
        local r = DaylightUI.Widgets.MenuRow(i)
        if r and r:IsShown() and r.key == key then return r end
    end
end

T.test("retail sets: every set is a row with its spec and state", function()
    local ns = openPane("sets", { sets = SETS() })
    T.deq(ns.Sets.Sorted(), { 2, 3, 1 }, "a spec's sets first, as the game's list")
    local tank, heal, fish = setRow(ns, 2), setRow(ns, 3), setRow(ns, 1)
    T.rgb({ tank.sub:GetTextColor() }, DaylightUI.Style.SpecColor(66))
    T.eq(tank.lineSpec.sub, "Protection"); T.eq(tank.lineSpec.value, "Wearing it")
    T.eq(heal.lineSpec.sub, "Holy"); T.eq(heal.lineSpec.value, "2 missing")
    T.isnil(fish.lineSpec.sub); T.eq(fish.lineSpec.value, "Ready")
    T.truthy(setRow(ns, nil), "New set, last")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail sets: click picks, double-click equips, Equip and Save are the picked set's", function()
    local ns = openPane("sets", { sets = SETS() })
    local f = ns.SetList.frame
    T.eq(ns.Sets.picked, 2, "the one you wear")
    T.eq(f.equip:IsEnabled(), false, "it's on already")
    setRow(ns, 1):Click(); stub.RunTimers()
    T.eq(ns.Sets.picked, 1)
    T.deq(CW.Calls("EquipSet"), {}, "one click only picks")
    f.equip:Click()
    T.deq(CW.Calls("EquipSet"), { 1 })
    local b = setRow(ns, 3)
    b:GetScript("OnDoubleClick")(b, "LeftButton")
    T.deq(CW.Calls("EquipSet"), { 1, 3 })
    f.save:Click(); stub.RunTimers()
    T.deq(CW.Calls("SaveEquipmentSet"), {}, "it asks first")
end)

T.test("retail sets: the gear menu assigns a spec, takes it away again, deletes on the second click", function()
    local ns = openPane("sets", { sets = SETS() })
    setRow(ns, 1).gear:Click()
    T.truthy(menuRow("rename") and menuRow("icon") and menuRow("bar"))
    T.truthy(menuRow("spec1") and menuRow("spec2") and menuRow("spec3"), "a paladin's three specs")
    for i, id in ipairs({ 65, 66, 70 }) do
        T.rgb({ menuRow("spec" .. i).text:GetTextColor() }, DaylightUI.Style.SpecColor(id))
    end
    menuRow("spec3"):Click(); stub.RunTimers()
    T.deq(CW.Calls("AssignSpec"), { { 1, 3 } })
    T.eq(setRow(ns, 1).lineSpec.sub, "Retribution")
    ns.SetList.Menu(setRow(ns, 1), 1)
    menuRow("spec3"):Click(); stub.RunTimers()
    T.deq(CW.Calls("UnassignSpec"), { 1 })
    ns.SetList.Menu(setRow(ns, 1), 1)
    menuRow("delete"):Click()
    T.deq(CW.Calls("DeleteEquipmentSet"), {}, "the first click only asks")
    stub.Advance(1)
    menuRow("delete"):Click()
    T.deq(CW.Calls("DeleteEquipmentSet"), { 1 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail sets: a slot is left out on the character itself, its icon still the game's button", function()
    local ns = openPane("sets", { sets = SETS(), items = { Head = CW.item("Helm", { level = 250 }) } })
    setRow(ns, 1):Click(); stub.RunTimers()
    local head = ns.Slots.frames.Head
    T.eq(head.button, CharacterHeadSlot)
    head:GetScript("OnMouseUp")(head, "LeftButton"); stub.RunTimers()
    T.eq(head.leftOut, true)
    T.eq(head.line:GetText(), "Left out")
    T.eq(ns.Sets.Marks(1)[1], true)
    T.eq(setRow(ns, 1).lineSpec.value, "Not saved yet")
    head:GetScript("OnMouseUp")(head, "LeftButton"); stub.RunTimers()
    T.falsy(head.leftOut)
    ns.Sidebar.tabs.stats:Click(); stub.RunTimers()
    T.isnil(head.leave, "off the Sets pane a slot is only a slot")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail sets: New set leaves out the shirt and the tabard, and a taken name asks to save over", function()
    local ns = openPane("sets", { sets = SETS() })
    ns.Sets.Create("Raid")
    T.eq(CW.Calls("CreateEquipmentSet")[1][1], "Raid")
    T.eq(CW.state.ignoreForSave[4], true); T.eq(CW.state.ignoreForSave[19], true)
    local asked
    local real = ns.Sets.AskSave
    ns.Sets.AskSave = function(id) asked = id end
    ns.Sets.Create("Tank")
    ns.Sets.AskSave = real
    T.eq(asked, 2)
    T.eq(#CW.Calls("CreateEquipmentSet"), 1)
end)

T.test("retail sets: at the most sets there is no New set row; with none only the button and a word", function()
    local ns = openPane("sets", { sets = SETS() })
    local was = MAX_EQUIPMENT_SETS_PER_PLAYER
    _G.MAX_EQUIPMENT_SETS_PER_PLAYER = 3
    ns.SetList.Refresh()
    T.isnil(setRow(ns, nil))
    _G.MAX_EQUIPMENT_SETS_PER_PLAYER = was
    local empty = openPane("sets", {})
    T.truthy(setRow(empty, nil))
    empty.SetList.frame.equip:Click(); empty.SetList.frame.save:Click()
    T.deq(CW.Calls("EquipSet"), {})
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail sets: in a fight Equip waits for its end", function()
    local ns = openPane("sets", { sets = SETS() })
    setRow(ns, 1):Click(); stub.RunTimers()
    stub.EnterCombat(); stub.RunTimers()
    T.eq(ns.SetList.frame.equip.text:GetText(), "Equip after combat")
    ns.SetList.frame.equip:Click()
    T.deq(CW.Calls("EquipSet"), {})
    stub.LeaveCombat(); stub.RunTimers()
    T.deq(CW.Calls("EquipSet"), { 1 })
end)

T.test("retail sets: a set deleted elsewhere while picked clears the pick", function()
    local sets = SETS()
    local ns = openPane("sets", { sets = sets })
    setRow(ns, 1):Click(); stub.RunTimers()
    table.remove(sets, 1)
    stub.FireEvent("EQUIPMENT_SETS_CHANGED"); stub.RunTimers()
    T.eq(ns.Sets.picked, 2)
    T.isnil(setRow(ns, 1))
    ns.SetList.Menu(ns.SetList.frame, 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail sets: hover is the game's set tooltip, a drag picks the set up for a bar", function()
    local ns = openPane("sets", { sets = SETS() })
    local shown
    GameTooltip.SetEquipmentSet = function(_, id) shown = id end
    local b = setRow(ns, 3)
    b:GetScript("OnEnter")(b)
    T.eq(shown, 3)
    b:GetScript("OnDragStart")(b)
    T.deq(CW.Calls("PickupEquipmentSet"), { 3 })
    GameTooltip.SetEquipmentSet = nil
end)

T.test("forever sets: the sets panel is the one it had", function()
    local _, ns = load({ class = "WARRIOR", sets = SETS() }, { game = "forever" })
    ToggleCharacter("PaperDollFrame"); ns.Follow.Tick(); stub.RunTimers()
    T.falsy(ns.SetList); T.falsy(ns.Titles)
    ns.window.pages.character.foot.sets:Click(); stub.RunTimers()
    T.eq(ns.Sets.IsOpen(), true)
    T.truthy(ns.Sets.panel.pick)
    local head = ns.Slots.frames.Head
    T.isnil(head.leave)
    ns.Sets.Create("Raid")
    T.isnil((CW.state.ignoreForSave or {})[4], "Forever's new set keeps every slot")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Which stats the game's sheet has a tooltip function for (PaperDollFrame.lua, Mainline).
T.test("retail stats: each row's hover is the game's text", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2 })
    local made, asked = {}, {}
    for _, group in ipairs(ns.Stats.GROUPS) do
        for _, r in ipairs(ns.window.pages.character.stats.groups[group].rows) do
            if r:IsShown() and r.row then
                T.eq(type(r.row.game), "string", r.row.id .. " knows the game's function")
                if not _G[r.row.game] then
                    made[#made + 1] = r.row.game
                    local name = r.row.game
                    _G[name] = function(f) asked[name] = true; f.tooltip = name; f.tooltip2 = "from the game" end
                end
            end
        end
    end
    _G.PaperDollStatTooltip = function(f) GameTooltip:SetOwner(f, "ANCHOR_RIGHT"); GameTooltip:SetText(f.tooltip); GameTooltip:Show() end
    for _, group in ipairs(ns.Stats.GROUPS) do
        for _, r in ipairs(ns.window.pages.character.stats.groups[group].rows) do
            if r:IsShown() and r.row then ns.CharacterPage.StatTip(r); T.truthy(asked[r.row.game], r.row.id) end
        end
    end
    for _, name in ipairs(made) do _G[name] = nil end
    _G.PaperDollStatTooltip = nil
    T.truthy(#made >= 6, #made .. " asked")
end)

local function colorsShown(DUI, ns)
    DUI:Set("Character", "colors.headMode", "group")
    local get = function(k) return DUI:Get("Character", k) end
    local out = {}
    for _, g in ipairs(ns.OPTIONS.pages[1].groups) do
        for _, item in ipairs(g.items) do
            local key = type(item.key) == "string" and item.key:match("^colors%.(%a+)$")
            if key and item.type == "color" and not (item.hidden and item.hidden(get)) and ns.Colors ~= nil
                and ({ attributes = 1, attack = 1, ranged = 1, spell = 1, defense = 1, resistances = 1 })[key] then
                out[#out + 1] = item.label
            end
        end
    end
    return table.concat(out, " ")
end

T.test("retail options: only Attributes and Enhancements colors show", function()
    local DUI, ns = open({ class = "PALADIN", specIndex = 2 })
    T.eq(colorsShown(DUI, ns), "Attributes Enhancements")
end)

T.test("forever options: all six stat header colors stay", function()
    local DUI, ns = load({ class = "WARRIOR" }, { game = "forever" })
    T.eq(colorsShown(DUI, ns), "Attributes Attack Ranged Spell Defense Resistances")
end)

-- Reputation's extras (ReputationFrame.lua, Mainline).
local function EXTRAS()
    return {
        CW.faction("The War Within", 4, 0, 0, 0, { isHeader = true }),
        CW.faction("Council of Dornogal", 8, 0, 0, 0, { isChild = true, warband = true, hasBonusRepGain = true,
            renown = { level = 12, earned = 800, threshold = 2500, unlocked = true } }),
        CW.faction("The Assembly", 8, 0, 0, 0, { isChild = true, renown = { level = 25, earned = 0, threshold = 2500, max = true, unlocked = true },
            paragon = { value = 13400, threshold = 10000 } }),
        CW.faction("The Severed Threads", 5, 1000, 0, 6000, { isHeader = true, isChild = true, isHeaderWithRep = true, canToggleAtWar = true, factionID = 900 }),
        CW.faction("Ready Ones", 8, 42000, 42000, 43000, { paragon = { value = 20100, threshold = 10000, pending = true } }),
        CW.faction("Too Low", 8, 42000, 42000, 43000, { paragon = { value = 10, threshold = 10000, low = true } }),
        CW.faction("Brann", 4, 300, 0, 3000, { friend = { reaction = "Good Friend", standing = 9200, reactionThreshold = 8400, nextThreshold = 12600,
            text = "Brann thinks you're all right.", level = 4, levels = 6 } }),
        CW.faction("Stormwind", 6, 4000, 3000, 9000),
    }
end

local function repPage(spec)
    spec = spec or {}
    spec.factions = spec.factions or EXTRAS()
    local DUI, ns = open(spec)
    ns.Window.ShowPage("reputation"); stub.RunTimers()
    return ns, ns.window.pages.reputation, DUI
end

local function repRow(page, name)
    for _, r in ipairs(page.list.rows) do if r:IsShown() and r.item and r.item.text == name then return r end end
    error("no row " .. name)
end

T.test("retail reputation: a warband faction wears its tag", function()
    local _, page = repPage()
    T.eq(repRow(page, "Council of Dornogal").tag:IsShown(), true)
    T.falsy(repRow(page, "Stormwind").tag:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail reputation: a paragon faction shows its cache bar and Reward ready", function()
    local ns, page = repPage()
    local R = ns.Reputation
    local list = R.Read()
    local deeps, ready, low = byName(list, "The Assembly"), byName(list, "Ready Ones"), byName(list, "Too Low")
    T.eq(R.Bar(deeps).value, 3400); T.eq(R.Bar(deeps).max, 10000)
    T.eq(R.BarText(deeps), "3,400 / 10,000")
    T.eq(repRow(page, "The Assembly").item.right, "Renown 25", "nothing waits yet: its standing")
    local row = repRow(page, "Ready Ones")
    T.eq(row.item.right, "Reward ready"); T.deq(row.item.rightColor, DaylightUI.Style.INK.GOOD)
    T.eq(R.Bar(ready).value, R.Bar(ready).max, "full while the cache waits")
    T.eq(R.Bar(low).value, R.Bar(low).max, "too low a level for caches: a plain Exalted bar")
    T.isnil(R.BarText(low))
end)

T.test("retail reputation: each kind's hover is the game's", function()
    local _, page = repPage()
    local function hover(name)
        CW.ClearCalls()
        local r = repRow(page, name)
        r:GetScript("OnEnter")(r)
        local said = table.concat(CW.Calls("tipText"), "|") .. "|" .. table.concat(CW.Calls("tipLine"), "|")
        r:GetScript("OnLeave")(r)
        return said
    end
    local brann = hover("Brann")
    T.truthy(brann:find("(4 / 6)", 1, true), brann)
    T.truthy(brann:find("Brann thinks you're all right.", 1, true), brann)
    T.truthy(brann:find("Good Friend (800 / 4,200)", 1, true), brann)
    hover("Council of Dornogal")
    T.eq(#CW.Calls("RenownTip"), 1)
    hover("The Assembly")
    T.eq(#CW.Calls("ParagonTip"), 1, "a paragon faction: its cache, before its renown")
    local sw = hover("Stormwind")
    T.truthy(sw:find("Stormwind", 1, true), sw)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail reputation: the bonus mark shows", function()
    local _, page = repPage()
    T.eq(repRow(page, "Council of Dornogal").bonus:IsShown(), true)
    T.falsy(repRow(page, "Stormwind").bonus:IsShown())
end)

T.test("retail reputation: a header with its own standing has a bar, folds by its arrow and picks by its row", function()
    local ns, page = repPage()
    local r = repRow(page, "The Severed Threads")
    T.eq(r.bar:IsShown(), true); T.eq(r.item.right, "Friendly")
    T.eq(r.fold:IsShown(), true)
    T.falsy(repRow(page, "Stormwind").fold:IsShown())
    r:Click(); stub.RunTimers()
    T.eq(page.pane.faction.name, "The Severed Threads")
    T.eq(page.pane.toggles[2].enabled, false, "the game never lets a header go to war")
    T.deq(CW.Calls("CollapseFaction"), {})
    r.fold:Click(); stub.RunTimers()
    T.deq(CW.Calls("CollapseFaction"), { 4 })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(ns)
end)

T.test("retail reputation: a renown faction has View Renown, a plain one doesn't", function()
    local ns, page = repPage()
    repRow(page, "Stormwind"):Click(); stub.RunTimers()
    T.falsy(page.pane.button:IsShown())
    repRow(page, "Council of Dornogal"):Click(); stub.RunTimers()
    T.eq(page.pane.button:IsShown(), true)
    -- The journal isn't loaded yet: only the game's own button may load it.
    page.pane.button.GetLeft = function() return 100 end
    page.pane.button.GetBottom = function() return 200 end
    page.pane.button:GetScript("OnEnter")(page.pane.button)
    local cast = _G[ns.Reputation.CAST]
    T.truthy(cast and cast:IsShown())
    T.eq(cast:GetAttribute("type1"), "click"); T.eq(cast:GetAttribute("clickbutton1"), EJMicroButton)
    EJMicroButton:SetScript("OnClick", function() CW.LoadJournal() end)
    stub.Key(stub.SecureClick, cast, "LeftButton", false); stub.RunTimers()
    T.deq(CW.Calls("Journey"), { page.pane.faction.id })
    -- Loaded now: straight there, and the game's button, which would close it, stays out of it.
    page.pane.button:GetScript("OnEnter")(page.pane.button)
    T.falsy(cast:IsShown())
    page.pane.button:Click()
    T.eq(#CW.Calls("Journey"), 2)
    stub.EnterCombat()
    page.pane.button:Click()
    T.eq(#CW.Calls("Journey"), 2, "not in a fight")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail reputation: sort and older reputations are the game's own calls", function()
    local ns, page = repPage()
    page.filter:Click()
    menuRow("s1"):Click(); stub.RunTimers()
    T.deq(CW.Calls("SetSort"), { 1 })
    ns.Reputation.Filter(page.filter)
    menuRow("legacy"):Click(); stub.RunTimers()
    T.deq(CW.Calls("SetLegacy"), { true })
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever reputation: none of retail's extras", function()
    local _, ns = load({ class = "WARRIOR", factions = EXTRAS() }, { game = "forever" })
    ToggleCharacter("ReputationFrame"); ns.Follow.Tick(); stub.RunTimers()
    local page = ns.window.pages.reputation
    T.isnil(page.filter)
    local r = repRow(page, "Council of Dornogal")
    T.isnil(r.tag); T.isnil(r.bonus); T.isnil(r.fold)
    T.eq(repRow(page, "The Severed Threads").item.kind, "head")
    T.eq(page.list.visible, ns.List.Visible(ns.List.BAR_ROW), "the list has the whole column")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Currency (Blizzard_TokenUI/Mainline).
local function COINS()
    local function c(name, id, more)
        local d = { name = name, currencyID = id, quantity = 100, iconFileID = 1, discovered = true, currencyListDepth = 1 }
        for k, v in pairs(more or {}) do d[k] = v end
        return d
    end
    return { c("The War Within", 0, { isHeader = true, isHeaderExpanded = true, currencyListDepth = 0 }),
        c("Season 3", 0, { isHeader = true, isHeaderExpanded = true }),
        c("Valorstones", 1, { currencyListDepth = 2, isAccountTransferable = true, transferPercentage = 80 }),
        c("Warband Coin", 2, { isAccountWide = true, isShowInBackpack = true }),
        c("Kej", 3, { quantity = 0 }) }
end

local function coinPage(more)
    local spec = { currency = COINS() }
    for k, v in pairs(more or {}) do spec[k] = v end
    local _, ns = open(spec)
    ns.Window.ShowPage("currency"); stub.RunTimers()
    return ns, ns.window.pages.currency
end

T.test("retail currency: warband-wide, transferable, in the backpack and none left all show on the row", function()
    local ns, page = coinPage()
    local v, w, k = repRow(page, "Valorstones"), repRow(page, "Warband Coin"), repRow(page, "Kej")
    T.eq(v.tag:IsShown(), true); T.eq(v.tag.text:GetText(), "TRANSFERABLE")
    T.eq(w.tag:IsShown(), true); T.eq(w.tag.text:GetText(), "WARBAND")
    T.eq(w.bonus:IsShown(), true, "in the backpack"); T.falsy(v.bonus:IsShown())
    T.falsy(k.tag:IsShown())
    T.deq(k.item.color, DaylightUI.Style.INK.OFF, "none left: dim, as the game's")
    T.isnil(w.item.color)
    local sub
    for _, r in ipairs(page.list.rows) do if r.item and r.item.text == "Season 3" then sub = r.item end end
    T.eq(sub.indent, 1, "a header inside another steps in"); T.eq(v.item.indent, 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1])); T.truthy(ns)
end)

T.test("retail currency: the hover is the game's own tooltip", function()
    local _, page = coinPage()
    local at
    GameTooltip.SetCurrencyToken = function(_, i) at = i end
    local r = repRow(page, "Valorstones")
    r:GetScript("OnEnter")(r)
    GameTooltip.SetCurrencyToken = nil
    T.eq(at, 3)
end)

T.test("retail currency: the filter is the game's own, and the list waits for the other characters' data", function()
    local ns, page = coinPage({ transfer = { ready = false } })
    T.eq(page.wait:GetText() or "", "")
    CW.ClearCalls()
    page.filter:Click()
    menuRow("f2"):Click(); stub.RunTimers()
    ns.Window.Refresh()
    T.deq(CW.Calls("CurrencyFilter"), { 2 })
    T.eq(#page.list.items, 0, "not loaded yet")
    T.eq(#CW.Calls("RequestAccountData"), 1, "asked for once")
    T.truthy((page.wait:GetText() or "") ~= "")
    ns.Currency.Filter(page.filter)
    menuRow("f1"):Click(); stub.RunTimers()
    T.eq(#page.list.items, 5)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail currency: the transfer history hands over to the game's page, not in a fight", function()
    local ns, page = coinPage()
    page.history:Click(); stub.RunTimers()
    T.eq(ns.Follow.parked, false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local ns2, page2 = coinPage()
    stub.EnterCombat()
    page2.history:Click()
    T.eq(ns2.Follow.parked, true)
end)

T.test("forever currency: none of retail's extras", function()
    local _, ns = load({ class = "WARRIOR", currency = COINS() }, { game = "forever" })
    ToggleCharacter("TokenFrame"); ns.Follow.Tick(); stub.RunTimers()
    local page = ns.window.pages.currency
    T.isnil(page.filter); T.isnil(page.history)
    local k = repRow(page, "Kej")
    T.isnil(k.tag); T.isnil(k.item.color)
end)

-- The game's own slot buttons do the rest of the paper doll, lent to the window.
T.test("retail slots: the icon is the game's own button, for click, link, dress up, drag and use", function()
    local _, ns = open({ class = "PALADIN", specIndex = 2, items = { Head = CW.item("Helm", { level = 250 }) } })
    local n = 0
    for key, h in pairs(ns.Slots.frames) do
        T.eq(h.button, _G["Character" .. key .. "Slot"], key)
        T.eq(h.button:IsMouseEnabled(), true, key .. " takes the mouse")
        n = n + 1
    end
    T.eq(n, 18)
    local h = ns.Slots.frames.Head
    T.eq(PaperDollItemsFrame:GetParent(), h:GetParent(), "lent to this window")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail reputation: watch, at war and inactive are the game's calls", function()
    local _, page = repPage({ factions = { CW.faction("Stormwind", 6, 4000, 3000, 9000, { canToggleAtWar = true, canSetInactive = true }) } })
    for _, t in ipairs(page.pane.toggles) do t:Click(); stub.RunTimers() end
    T.deq(CW.Calls("Watch"), { 1 }); T.deq(CW.Calls("AtWar"), { 1 }); T.deq(CW.Calls("SetFactionActive"), { { 1, false } })
end)

-- Old gear the game scaled down: the link says 541, the item's tooltip 79.
T.test("retail character: a worn item shows its tooltip's level, not its link's", function()
    local _, ns = open({ class = "WARRIOR", specIndex = 1, items = {
        Back = CW.item("Swarmcaller's Shroud", { level = 541, tipLevel = 79 }), Head = CW.item("Helm", { level = 250 }) } })
    T.eq(ns.Gear.Read("Back").level, 79)
    T.eq(ns.Gear.Read("Head").level, 250, "no level line: the link's, as before")
end)
