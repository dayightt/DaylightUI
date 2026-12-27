local stub = require("stub")
local BW = require("bookworld")
local SW = require("spellworld")

-- Retail's spellbook on Daylight UI's page (Book/RetailSpells.lua reads it): the
-- same page as on Forever, with other specs, groups that pop out and no ranks.

local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

local function open(spec, settings, module)
    stub.Load({ game = "retail", module = module, before = function()
        SW.world(spec)()
        local book = { enabled = true }
        for k, v in pairs(settings or {}) do book[k] = v end
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = book } } } }
    end })
    BW.Open(BW.SPELLBOOK)
    frame(30)
    local ns = stub.book
    return ns.Window.frame.pages.spells, ns
end

local function cells(page)
    local out = {}
    for _, p in ipairs(page.stack.used) do
        if p.cells then for _, b in ipairs(p.cells) do if b:IsShown() and b.cell then out[#out + 1] = b end end end
    end
    return out
end

local function cellOf(page, name, nth)
    for _, b in ipairs(cells(page)) do
        if b.cell.name == name then
            nth = (nth or 1) - 1
            if nth == 0 then
                b.GetLeft = function() return 100 end
                b.GetBottom = function() return 200 end
                return b
            end
        end
    end
end

local function section(ns, name)
    for _, s in ipairs(ns.Spells.data.sections) do
        if s.name == name then
            local out = {}
            for _, c in ipairs(s.spells) do out[#out + 1] = c.name end
            return out
        end
    end
end

-- The tray's icons, after a click on the group's row opens it.
local PATH = "Hero's Path: Warlords of Draenor"
local function tiles(ns)
    local out = {}
    for _, t in ipairs(ns.Groups and ns.Groups.Tiles() or {}) do
        t.GetLeft, t.GetBottom = function() return 300 end, function() return 200 end
        out[#out + 1] = t
    end
    return out
end
local function click(b, button) b:GetScript("OnClick")(b, button or "LeftButton") end
local function openGroup(page, ns)
    click(cellOf(page, PATH))
    frame(15)
    return tiles(ns)
end

local function hover(b) b:GetScript("OnEnter")(b) end

-- The tooltip's own lines, and what was asked of it.
local tip
local function fakeTip()
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    tip = { lines = {} }
    GameTooltip.SetOwner = function(self, o) self.__owner = o; tip.lines = {} end
    GameTooltip.IsOwned = function(self, o) return self.__owner == o end
    GameTooltip.SetSpellBookItem = function(_, slot) tip.slot = slot end
    GameTooltip.SetSpellByID = function(_, id) tip.spell = id end
    GameTooltip.AddLine = function(_, t) tip.lines[#tip.lines + 1] = tostring(t) end
    GameTooltip.AddDoubleLine = function(_, l, r) tip.lines[#tip.lines + 1] = tostring(l) .. " " .. tostring(r) end
end
local function tipHas(want)
    for _, l in ipairs(tip.lines) do if l:find(want, 1, true) then return true end end
    return false
end
local OFF_BARS = "not on your action bars"

T.test("retail spells: a section per line as on Forever, the line past the last spec left out", function()
    local page, ns = open()
    local names, chips = {}, {}
    for _, s in ipairs(ns.Spells.data.sections) do names[#names + 1] = s.name end
    T.eq(table.concat(names, ","), "General,Death Knight,Frost,Blood,Unholy,Initial")
    for i = 1, #names do chips[i] = page.chips[i].text:GetText() end
    T.deq(chips, names)
    T.falsy(cellOf(page, "Never Shown"))
end)

T.test("retail spells: a group is one row, and a click pops its known spells out beside it", function()
    local page, ns = open()
    T.deq(section(ns, "General"), { "Single-Button Assistant", "Aerial Halt", "Ancestral Call", "Auto Attack", PATH, "Savage Blood" })
    T.falsy(cellOf(page, "Path of the Vigilant"))
    T.eq(#tiles(ns), 0)
    local t = openGroup(page, ns)
    T.eq(#t, 2, "not the dungeon you haven't finished")
    T.eq(t[1].cell.name, "Path of the Vigilant")
    T.eq(t[2].cell.name, "Path of the Bloodmaul")
    T.falsy(t[1].name:IsShown(), "icons only")
    T.eq(cellOf(page, PATH).arrow:IsShown(), true)
    T.falsy(cellOf(page, "Frost Strike").arrow, "only a group has the arrow")
    click(cellOf(page, PATH)); frame(15)
    T.eq(#tiles(ns), 0, "a second click shuts it")
end)

T.test("retail spells: a group's spells the client also lists loose come once", function()
    local page, ns = open({ loose = true })
    T.eq(#section(ns, "General"), 6)
    T.eq(#openGroup(page, ns), 2)
end)

T.test("retail spells: every group pops out, another spec's too, dimmed and never cast", function()
    table.insert(SW.SPECS[1].items, { name = "Blood Rites", flyout = 500, icon = 4 })
    SW.GROUPS[500] = { name = "Blood Rites", known = false, spells = {
        { spellID = 9001, name = "Rite One", icon = 5, known = false, specID = 250 },
        { spellID = 9002, name = "Rite Two", icon = 6, known = false, specID = 251 } } }
    local ok, err = pcall(function()
        local page, ns = open()
        T.falsy(cellOf(page, "Rite One"))
        click(cellOf(page, "Blood Rites")); frame(15)
        local t = tiles(ns)
        T.eq(#t, 1)
        T.truthy(t[1].icon:IsDesaturated())
        T.isnil(ns.Cast.Attributes(t[1].cell))
    end)
    table.remove(SW.SPECS[1].items); SW.GROUPS[500] = nil
    if not ok then error(err, 0) end
end)

T.test("retail spells: casting from the tray shuts it, linking doesn't, and Escape shuts only the tray", function()
    local page, ns = open()
    local t = openGroup(page, ns)
    hover(t[1])
    T.eq(ns.Cast.button:GetAttribute("spell"), 159897, "the secure button lies over the icon")
    _G.IsModifiedClick = function(a) return a == "CHATLINK" end
    ns.Spells.Modified(t[1], "LeftButton"); frame(15)
    T.eq(#tiles(ns), 2, "a link leaves it open")
    _G.IsModifiedClick = function() return false end
    ns.Spells.Modified(t[1], "LeftButton"); frame(15)
    T.eq(#tiles(ns), 0)
    openGroup(page, ns)
    local keys = ns.Groups.tray.keys
    T.truthy(keys:IsKeyboardEnabled())
    keys:GetScript("OnKeyDown")(keys, "ESCAPE"); frame(15)
    T.eq(#tiles(ns), 0)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame), "the book stays")
end)

T.test("retail spells: scrolling, folding, searching or shutting the book shuts the tray; news about spells doesn't", function()
    local page, ns = open()
    openGroup(page, ns)
    stub.FireEvent("SPELLS_CHANGED"); frame(5)
    T.eq(#tiles(ns), 2, "still open after a refill")
    ns.Groups.Scrolled(); frame(15)
    T.eq(#tiles(ns), 0)
    openGroup(page, ns)
    ns.Spells.Fold(ns.Spells.data.sections[1], true); frame(15)
    T.eq(#tiles(ns), 0, "its row is gone")
    ns.Spells.Fold(ns.Spells.data.sections[1], false); frame(15)
    openGroup(page, ns)
    page.search:SetText("frost"); frame(15)
    T.eq(#tiles(ns), 0)
    page.search:SetText(""); frame(5)
    openGroup(page, ns)
    ns.Window.Close(); frame(30)
    T.eq(#tiles(ns), 0)
end)

T.test("retail spells: a tray of any size stays inside the list, beside its row", function()
    local _, ns = open()
    local G = ns.Groups
    for _, n in ipairs({ 1, 7, 16, 30 }) do
        for k = 1, 2 do
            local x, top, w, h = G.Spot({ x = (k - 1) * 290, y = 380, cw = 280, k = k, n = 2 }, n, 430)
            T.truthy(x >= 0 and x + w <= 570, n .. " in column " .. k .. " fits across")
            T.truthy(top + h <= 430, n .. " doesn't run past the bottom")
            T.truthy(k == 1 and x >= 280 or k == 2 and x + w <= 290, "never over its own row")
        end
    end
end)

T.test("retail spells: a group glows while a spell inside is new", function()
    local page, ns = open()
    T.falsy(cellOf(page, PATH).new)
    SW.GROUPS[SW.PATH].spells[3].known = true
    stub.FireEvent("SPELLS_CHANGED"); frame(5)
    local g = cellOf(page, PATH)
    T.truthy(g.new)
    hover(g)
    T.truthy(g.new, "looking at the group isn't seeing the spell")
    local t = openGroup(page, ns)
    T.truthy(t[3].new)
    hover(t[3])
    T.falsy(cellOf(page, PATH).new)
    SW.GROUPS[SW.PATH].spells[3].known = false
end)

T.test("retail spells: two spells with one name both stay, and nothing talks of ranks", function()
    local page, ns = open()
    T.deq(section(ns, "Unholy"), { "Army of the Dead", "Dark Transformation", "Dark Transformation" })
    T.falsy(page.switch:IsShown(), "no lower ranks switch")
    T.truthy(page.passives:IsShown())
end)

T.test("retail spells: another spec's spell is dimmed and never cast, but it can be dragged", function()
    local page, ns = open()
    local b, mine = cellOf(page, "Heart Strike"), cellOf(page, "Frost Strike")
    T.truthy(b.icon:IsDesaturated())
    T.falsy(mine.icon:IsDesaturated())
    T.isnil(ns.Cast.Attributes(b.cell))
    T.falsy(b.offBars, "no shimmer")
    T.eq(b.rank:GetText(), "", "nothing to train")
    T.truthy(cellOf(page, "Army of the Dead").rank:GetText():find("99", 1, true), "too low for it: the level")
    b:GetScript("OnDragStart")(b)
    T.eq(#BW.Calls("PickupSpellBookItem"), 1)
    for _, r in ipairs(ns.Spells.Rows(page)) do T.falsy(r.row.cell.offSpec, r.row.cell.name) end
end)

T.test("retail spells: a spell that turned into another casts and is found on the bars by its base", function()
    local page, ns = open()
    local b = cellOf(page, "Frostbane")
    T.eq(ns.Cast.Attributes(b.cell).spell, 49020)
    T.truthy(b.offBars)
    stub.slots[5] = { spellID = 49020 }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 5)
    frame(2)
    T.falsy(cellOf(page, "Frostbane").offBars)
    stub.slots[5] = nil
end)

T.test("retail spells: a group shimmers until it's on a bar, its spells never do", function()
    local page, ns = open()
    fakeTip()
    local g, b = cellOf(page, PATH), openGroup(page, ns)[1]
    T.truthy(g.offBars)
    T.falsy(b.offBars)
    T.isnil(ns.Cast.Attributes(g.cell), "a group casts nothing")
    T.eq(ns.Cast.Attributes(b.cell).spell, 159897)
    hover(g)
    T.truthy(tipHas(OFF_BARS))
    stub.slots[5] = { flyout = SW.PATH }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 5)
    frame(2)
    T.falsy(cellOf(page, "Hero's Path: Warlords of Draenor").offBars)
    stub.slots[5] = nil
end)

T.test("retail spells: dragging a group takes the group, dragging one of its spells takes the spell", function()
    local page, ns = open()
    local g, b = cellOf(page, PATH), openGroup(page, ns)[1]
    g:GetScript("OnDragStart")(g)
    T.eq(BW.Calls("PickupSpellBookItem")[1][1], 4)
    b:GetScript("OnDragStart")(b)
    T.eq(BW.Calls("PickupSpell")[1][1], 159897)
end)

T.test("retail spells: hovering a group or one of its spells tells the bars which group", function()
    local page, ns = open()
    local t = openGroup(page, ns)
    local heard = {}
    DaylightUI.On("BookSpellHover", function(id, group) heard[#heard + 1] = tostring(id) .. "/" .. tostring(group) end)
    hover(cellOf(page, "Hero's Path: Warlords of Draenor"))
    frame(2)
    hover(t[1])
    frame(2)
    hover(cellOf(page, "Frostbane"))
    frame(2)
    hover(cellOf(page, "Heart Strike"))
    frame(2)
    T.deq(heard, { "nil/96", "159897/96", "49020/nil", "nil/nil" })
end)

T.test("retail spells: switching spec with the book open swaps the lines, and lights none of them as new", function()
    local page, ns = open()
    SW.SetSpec(1)
    frame(5)
    T.falsy(cellOf(page, "Heart Strike").icon:IsDesaturated())
    T.truthy(cellOf(page, "Frost Strike").icon:IsDesaturated())
    for _, b in ipairs(cells(page)) do T.falsy(b.new, b.cell.name) end
    T.truthy(ns.Cast.Attributes(cellOf(page, "Heart Strike").cell))
end)

T.test("retail spells: a spell learned later still glows", function()
    local page = open()
    table.insert(SW.book[3].items, { name = "Remorseless Winter", spellID = 196770, icon = 9 })
    stub.FireEvent("SPELLS_CHANGED")
    frame(3)
    T.truthy(cellOf(page, "Remorseless Winter").new)
    table.remove(SW.book[3].items)
end)

T.test("retail spells: a text the client hasn't loaded is asked for once and fills in", function()
    local page = open({ unloaded = { [274738] = true } })
    T.eq(SW.asked[274738], 1)
    T.eq(cellOf(page, "Ancestral Call").rank:GetText(), "")
    SW.Loaded(274738)
    frame(3)
    T.eq(cellOf(page, "Ancestral Call").rank:GetText(), "Racial")
    T.eq(SW.asked[274738], 1)
end)

T.test("retail spells: the assistant comes first, is dragged and never cast, and names its spells", function()
    local page, ns = open()
    fakeTip()
    local b = cells(page)[1]
    T.eq(b.cell.name, "Single-Button Assistant")
    T.isnil(ns.Cast.Attributes(b.cell))
    T.truthy(b.offBars)
    b.GetLeft, b.GetBottom = function() return 100 end, function() return 200 end
    hover(b)
    T.truthy(tipHas("Casts the next spell of your rotation."))
    T.truthy(tipHas("Frost Strike") and tipHas("Frostbane"))
    T.truthy(tipHas(OFF_BARS))
    b:GetScript("OnDragStart")(b)
    T.eq(BW.Calls("PickupSpell")[1][1], SW.ASSIST)
end)

T.test("retail spells: no assistant for this spec, no row", function()
    local _, ns = open({ assist = false })
    T.eq(section(ns, "General")[1], "Aerial Halt")
end)

T.test("retail spells: with the assistant on a bar, hovering it marks its spells, and they say so", function()
    local page = open()
    fakeTip()
    SW.assistOnBar = true
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 5)
    frame(2)
    local first, mine, other = cells(page)[1], cellOf(page, "Frost Strike"), cellOf(page, "Death Grip")
    T.falsy(first.offBars)
    T.falsy(mine.assisted)
    hover(first)
    T.truthy(mine.assisted)
    T.falsy(other.assisted)
    first:GetScript("OnLeave")(first)
    T.falsy(mine.assisted)
    hover(mine)
    T.truthy(tipHas("Single-Button Assistant"))
    hover(other)
    T.falsy(tipHas("Single-Button Assistant"))
end)

T.test("retail spells: a glyph and a party sync lock show on the icon", function()
    local page, ns = open()
    SW.glyphs[49143], SW.locked[49576] = true, true
    ns.Spells.Fill(page)
    T.truthy(cellOf(page, "Frost Strike").glyph:IsShown())
    T.truthy(cellOf(page, "Death Grip").lock:IsShown())
    T.truthy(cellOf(page, "Death Grip").icon:IsDesaturated())
    SW.glyphs[49143], SW.locked[49576] = nil, nil
    ns.Spells.Fill(page)
    for _, b in ipairs(cells(page)) do
        T.falsy(b.glyph and b.glyph:IsShown() or b.lock and b.lock:IsShown(), b.cell.name)
    end
end)

T.test("retail spells: using a glyph hands over the game's own book, which can put it on a spell", function()
    local _, ns = open()
    SW.glyphPending = true
    stub.FireEvent("USE_GLYPH", 58657)
    frame(3)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    T.falsy(DaylightUI.Win.Followers.Parked(ns.Window.follow, "book"), "the game's is on screen")
    BW.Escape(); frame(10)
    SW.glyphPending = nil
    BW.Open(BW.SPELLBOOK); frame(30)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame), "ours again after")
end)

T.test("retail spells: the game's click casting window gets the game's own book", function()
    local _, ns = open()
    SW.clickBinding = true
    EventRegistry:TriggerEvent("ClickBindingFrame.UpdateFrames")
    frame(3)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    BW.Escape(); frame(10)
    BW.Open(BW.SPELLBOOK); frame(30)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "opened from it too")
end)

T.test("retail spells: a glyph used in a fight breaks nothing", function()
    local _, ns = open()
    stub.EnterCombat()
    SW.glyphPending = true
    T.noerror(function() stub.FireEvent("USE_GLYPH", 58657); frame(3) end)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
end)

T.test("retail spells: a fight's cast buttons cover your spells, never a group, the assistant or another spec", function()
    local page, ns = open()
    T.noerror(function() stub.EnterCombat(); frame(3) end)
    local got = {}
    for _, r in ipairs(ns.Spells.Rows(page)) do got[r.row.cell.name] = r.attrs.spell end
    T.eq(got["Frostbane"], 49020)
    for _, n in ipairs({ "Heart Strike", "Single-Button Assistant", PATH, "Raise Ally", "Savage Blood" }) do
        T.isnil(got[n], n)
    end
end)

-- The secure button the fight lays over the group's row, and its tray.
local function fightRow(ns)
    for _, b in ipairs(ns.Fight.casts) do if b.row and b.row.cell.flyout then return b end end
end

T.test("retail spells: in a fight a group opens and casts from secure buttons that lie on its icons", function()
    local page, ns = open()
    openGroup(page, ns)
    T.noerror(function() stub.EnterCombat(); frame(15) end)
    T.eq(#tiles(ns), 0, "an open tray shuts as the fight starts")
    local tray = ns.Fight.trays[1]
    T.falsy(tray:IsShown())
    T.noerror(function() stub.SecureClick(fightRow(ns)); frame(15) end)
    T.truthy(tray:IsShown())
    T.eq(#tiles(ns), 2)
    T.falsy(stub.ProtectedTree(ns.Window.frame), "the window stays free")
    local _, _, _, x, y = tray:GetPoint(1)
    local _, _, _, vx, vy = ns.Groups.tray:GetPoint(1)
    T.near(x, vx, 1e-6); T.near(y, vy, 1e-6)
    T.eq(tray:GetWidth(), ns.Groups.tray:GetWidth())
    local cast
    stub.CastSpell = function(id) cast = id end
    T.noerror(function() stub.SecureClick(tray.casts[2]); frame(15) end)
    stub.CastSpell = nil
    T.eq(cast, 159895)
    T.falsy(tray:IsShown(), "casting shuts it")
    T.eq(#tiles(ns), 0)
    stub.LeaveCombat()
end)

T.test("retail spells: in a fight, scrolling or shutting the book takes the tray with it", function()
    local _, ns = open()
    stub.EnterCombat(); frame(3)
    local tray, list = ns.Fight.trays[1], ns.Fight.h.list
    stub.SecureClick(fightRow(ns)); frame(15)
    list:GetScript("OnMouseWheel")(list, -1); frame(15)
    if (list:GetAttribute("max") or 0) > 0 then
        T.falsy(tray:IsShown()); T.eq(#tiles(ns), 0)
        list:GetScript("OnMouseWheel")(list, 1)
        stub.SecureClick(fightRow(ns)); frame(15)
    end
    T.truthy(tray:IsShown())
    BW.Escape(); frame(30)
    T.falsy(tray:IsShown())
    T.eq(#tiles(ns), 0)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame), "the first Escape shuts only the tray")
    stub.SecureClick(fightRow(ns)); frame(15)
    ns.Fight.h.close:Click("LeftButton"); frame(30)
    T.falsy(tray:IsShown(), "the X takes both")
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    BW.Key("P"); frame(30)
    BW.Escape(); frame(30)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame), "with no tray open Escape shuts the book")
    BW.Key("P"); frame(30)
    T.falsy(tray:IsShown(), "shut when the book is back")
    stub.SecureClick(fightRow(ns)); frame(15)
    T.noerror(function() stub.LeaveCombat(); frame(15) end)
    T.falsy(tray:IsShown())
    T.eq(#tiles(ns), 0)
end)

T.test("retail spells: only spells you can cast bind in click-cast mode", function()
    local page, ns = open(nil, nil, true)
    local B = DaylightUI.ClickBind
    T.truthy(B.Entry(cellOf(page, "Frost Strike").cell))
    T.truthy(B.Entry(openGroup(page, ns)[1].cell))
    T.isnil(B.Entry(cellOf(page, "Heart Strike").cell))
    T.isnil(B.Entry(cellOf(page, "Hero's Path: Warlords of Draenor").cell))
    T.isnil(B.Entry(cells(page)[1].cell))
end)

T.test("retail spells: search and Hide passives work as on Forever", function()
    local page = open()
    page.search:SetText("path of")
    T.eq(#cells(page), 2, "a search finds the spells inside a group")
    T.eq(cellOf(page, "Path of the Vigilant").rank:GetText(), PATH, "and says which one")
    page.search:SetText("")
    page.passives.sw:Click()
    frame(10)
    T.falsy(cellOf(page, "Savage Blood"))
    T.truthy(cellOf(page, "Frost Strike"))
end)

T.test("retail spells: the options leave out what only Forever has", function()
    local hidden = {}
    local _, ns = open()
    for _, g in ipairs(ns.OPTIONS.pages[1].groups) do
        for _, it in ipairs(g.items) do hidden[it.key or ""] = it.hidden and it.hidden(function() end) or false end
    end
    T.truthy(hidden.hideLowRanks)
    T.truthy(hidden.masterSpot)
    T.falsy(hidden.hidePassives)
end)
