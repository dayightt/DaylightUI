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

T.test("retail spells: a group's known spells follow it one by one", function()
    local page, ns = open()
    T.deq(section(ns, "General"), { "Single-Button Assistant", "Aerial Halt", "Ancestral Call", "Auto Attack",
        "Hero's Path: Warlords of Draenor", "Path of the Vigilant", "Path of the Bloodmaul", "Savage Blood" })
    T.eq(cellOf(page, "Path of the Vigilant").rank:GetText(), "Hero's Path: Warlords of Draenor", "says which group it is in")
end)

T.test("retail spells: a group's spells the client also lists loose come once", function()
    local _, ns = open({ loose = true })
    T.eq(#section(ns, "General"), 8)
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
    local g, b = cellOf(page, "Hero's Path: Warlords of Draenor"), cellOf(page, "Path of the Vigilant")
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
    local page = open()
    local g, b = cellOf(page, "Hero's Path: Warlords of Draenor"), cellOf(page, "Path of the Vigilant")
    g:GetScript("OnDragStart")(g)
    T.eq(BW.Calls("PickupSpellBookItem")[1][1], 4)
    b:GetScript("OnDragStart")(b)
    T.eq(BW.Calls("PickupSpell")[1][1], 159897)
end)

T.test("retail spells: hovering a group or one of its spells tells the bars which group", function()
    local page = open()
    local heard = {}
    DaylightUI.On("BookSpellHover", function(id, group) heard[#heard + 1] = tostring(id) .. "/" .. tostring(group) end)
    hover(cellOf(page, "Hero's Path: Warlords of Draenor"))
    frame(2)
    hover(cellOf(page, "Path of the Vigilant"))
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
    T.eq(got["Path of the Bloodmaul"], 159895)
    for _, n in ipairs({ "Heart Strike", "Single-Button Assistant", "Hero's Path: Warlords of Draenor", "Raise Ally", "Savage Blood" }) do
        T.isnil(got[n], n)
    end
end)

T.test("retail spells: only spells you can cast bind in click-cast mode", function()
    local page = open(nil, nil, true)
    local B = DaylightUI.ClickBind
    T.truthy(B.Entry(cellOf(page, "Frost Strike").cell))
    T.truthy(B.Entry(cellOf(page, "Path of the Vigilant").cell))
    T.isnil(B.Entry(cellOf(page, "Heart Strike").cell))
    T.isnil(B.Entry(cellOf(page, "Hero's Path: Warlords of Draenor").cell))
    T.isnil(B.Entry(cells(page)[1].cell))
end)

T.test("retail spells: search and Hide passives work as on Forever", function()
    local page = open()
    page.search:SetText("path of")
    T.eq(#cells(page), 2)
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
