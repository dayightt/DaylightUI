-- The talents page on retail (Book/): one tree holding the class, spec and hero
-- talents, read from a real level 80 Frost Death Knight (talentworld.lua).
local stub = require("stub")
local BW = require("bookworld")
local TW = require("talentworld")

local function login(spec)
    stub.Load({ game = "retail", before = function()
        TW.world(spec)()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end })
    return stub.book
end

local function read(spec) return login(spec).TalentData.Read() end

local function byKind(data)
    local out = {}
    for _, t in ipairs(data.trees) do out[t.kind] = t end
    return out
end

T.test("retail talents: class, hero and spec trees come out of the one tree", function()
    local data = read()
    T.eq(#data.trees, 3)
    T.eq(data.trees[1].kind, "class")
    T.eq(data.trees[2].kind, "hero")
    T.eq(data.trees[3].kind, "spec")
    T.eq(#data.trees[1].nodes, 44)
    T.eq(#data.trees[2].nodes, 14)
    T.eq(#data.trees[3].nodes, 39, "the capstone too")
    T.eq(data.trees[1].name, (UnitClass("player")))
    T.eq(data.trees[2].name, "Deathbringer")
    T.eq(data.trees[3].name, "Frost")
end)

T.test("retail talents: the talents in use are the active config's, not the spec group's", function()
    local ns = login()
    T.eq(ns.TalentData.ConfigID(), TW.CONFIG)
    T.eq(ns.TalentData.ConfigID(1), TW.CONFIG)
end)

T.test("retail talents: both hero trees are read, the one in use marked", function()
    local data = read()
    T.eq(#data.heroes, 2)
    T.eq(data.heroes[1].name, "Deathbringer")
    T.eq(data.heroes[1].active, true)
    T.eq(#data.heroes[1].tree.nodes, 14)
    T.eq(data.heroes[1].tree, data.trees[2])
    T.eq(data.heroes[2].name, "Rider of the Apocalypse")
    T.eq(data.heroes[2].active, false)
    T.eq(#data.heroes[2].tree.nodes, 14)
    T.eq(data.heroState, "active")
end)

T.test("retail talents: points left are counted apart for class, spec and hero", function()
    local data = read({ left = { 1, 3, 2 } })
    T.eq(data.points.class, 1)
    T.eq(data.points.spec, 3)
    T.eq(data.points.hero, 2)
    T.eq(data.left, 6)
    local t = byKind(data)
    T.eq(t.class.spent, 31)
    T.eq(t.spec.spent, 30)
    T.eq(t.hero.spent, 8)
end)

T.test("retail talents: a free talent counts as learned, and isn't a point spent", function()
    local data = read()
    for _, id in ipairs({ 76081, 95062 }) do
        T.eq(data.byID[id].rank, 1, "learned")
        T.eq(data.byID[id].bought, 0, "for free")
        T.eq(data.byID[id].staged, false)
    end
end)

T.test("retail talents: hidden talents on the same spot never show", function()
    local data = read()
    local n = 0
    for id, node in pairs(data.byID) do n = n + 1; T.truthy(TW.Node(id).visible, node.name) end
    T.eq(n, 44 + 39 + 14 + 14, "every shown one, and the hero tree not in use")
    for _, t in ipairs(data.trees) do
        local at = {}
        for _, node in ipairs(t.nodes) do
            local key = node.col .. ":" .. node.row
            T.isnil(at[key], "two on one spot: " .. key)
            at[key] = true
        end
    end
end)

T.test("retail talents: half columns and the capstone keep their place", function()
    local t = byKind(read())
    T.eq(t.class.cols, 7)
    T.eq(t.class.rows, 10)
    T.eq(t.spec.cols, 7)
    T.near(t.spec.nodes[#t.spec.nodes].row, 10.25, 1e-6, "the capstone, a bit lower than a row")
    T.eq(t.spec.nodes[#t.spec.nodes].id, TW.CAPSTONE)
    T.eq(t.hero.cols, 4)
    T.eq(t.hero.rows, 5)
    T.eq(t.hero.nodes[1].col, 1.5, "the first hero talent sits between two columns")
end)

T.test("retail talents: a staged point shows, though activeRank already follows it", function()
    local ns = login({ left = { 0, 1, 2 } })
    C_Traits.PurchaseRank(TW.CONFIG, 76037)   -- Howling Blades
    local node = ns.TalentData.Read().byID[76037]
    T.eq(node.rank, 1)
    T.eq(node.staged, true)
end)

T.test("retail talents: taking back a learned talent shows the ones it breaks", function()
    local ns = login()
    C_Traits.RefundRank(TW.CONFIG, 95035)   -- its only next talent isn't learned
    C_Traits.RefundRank(TW.CONFIG, 76112)
    local data = ns.TalentData.Read()
    local broken = 0
    for _, node in pairs(data.byID) do if node.broken then broken = broken + 1 end end
    local want = 0
    for _, n in ipairs(TW.state.nodes) do
        if n.visible and n.bought > 0 and n.type ~= 3 and not C_Traits.GetNodeInfo(TW.CONFIG, n.id).meetsEdgeRequirements then want = want + 1 end
    end
    T.truthy(want > 0, "the test takes one that others lean on")
    T.eq(broken, want)
end)

T.test("retail talents: a choice talent holds both picks, with names and icons", function()
    local data = read()
    local node = data.byID[76064]   -- Asphyxiate, picked
    T.eq(#node.picks, 2)
    T.eq(node.picks[1].name, "Asphyxiate")
    T.truthy(node.picks[2].icon ~= node.picks[1].icon)
    T.eq(node.picks[1].chosen, true)
    T.eq(node.picks[2].chosen, false)
    T.eq(data.byID[76074].chosen, false, "none picked yet")
end)

T.test("retail talents: below the hero level there is no hero tree, one below it is announced", function()
    local data = read({ level = 60 })
    T.eq(#data.trees, 2)
    T.isnil(data.heroState)
    data = read({ level = TW.HERO_LEVEL - 1 })
    T.eq(data.heroState, "locked")
    T.eq(data.heroLevel, TW.HERO_LEVEL)
    T.eq(data.trees[2].kind, "hero")
    T.eq(#data.trees[2].nodes, 0)
    data = read({ hero = false })
    T.eq(data.heroState, "choose")
    T.eq(data.points.hero, 10, "the most any of them has to spend")
end)

T.test("retail talents: what a locked talent waits for is in the game's words", function()
    local ns = login({ blank = true, left = { 31, 30, 10 } })
    local data = ns.TalentData.Read()
    local TD = ns.TalentData
    local gated = data.byID[76046]   -- Anti-Magic Barrier, past the first gate
    local lines = TD.Missing(gated, data)
    T.eq(lines[1].text, "Spend 8 more |4point:points; to unlock this row")
    local cap = TD.Missing(data.byID[TW.CAPSTONE], data)
    local all = ""
    for _, l in ipairs(cap) do all = all .. l.text .. "\n" end
    T.truthy(string.find(all, "Requires Level 81", 1, true), all)
    T.truthy(string.find(all, "Spend 20 more", 1, true), "the nearest gate only: " .. all)
    T.isnil(string.find(all, "Spend 8 more", 1, true))
end)

-- ---------------------------------------------------------------------
-- The page
-- ---------------------------------------------------------------------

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

-- A screen with room for the window at its own size, unless the test wants a small one.
local function open(spec, small)
    local ns = login(spec)
    stub.SetScreen(2560, 1440, small and 1 or 0.64)
    BW.Open(BW.TALENTS)
    frame(30)
    return ns.Window.frame.pages.talents, ns
end

local function tile(page, id)
    for _, box in ipairs(page.trees) do
        if box:IsShown() and box.byNode and box.byNode[id] then return box.byNode[id], box end
    end
end

-- A tooltip that keeps its lines, since the fake game has none of its own.
local function fakeTip()
    local tip = CreateFrame("Frame", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    function tip:SetOwner(o) self.__owner, self.__lines = o, {} end
    function tip:IsOwned(o) return self.__owner == o end
    function tip:AddLine(t) self.__lines[#self.__lines + 1] = t end
    function tip:AddDoubleLine(l, r) self.__lines[#self.__lines + 1] = l .. "  " .. r end
    return tip
end
local function tipText()
    local text = table.concat(GameTooltip.__lines or {}, "\n"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return text
end

local function click(b, button) b:GetScript("OnClick")(b, button or "LeftButton"); frame(30) end
local function last(kind) local c = TW.Calls(kind); return c[#c] end

local ASPHYXIATE, MARCH, HOWLING, ICEBREAKER = 76064, 76074, 76037, 76033

T.test("retail talents page: three panels at the picked sizes", function()
    local page = open()
    T.eq(page.trees[1]:GetWidth(), 390)
    T.eq(page.trees[2]:GetWidth(), 356)
    T.eq(page.trees[3]:GetWidth(), 390)
    T.eq(tile(page, ICEBREAKER):GetWidth(), 36)
    T.eq(tile(page, 95062):GetWidth(), 42, "hero talents are bigger")
    local a, b = tile(page, 76065), tile(page, 76048)
    T.eq(math.abs(a.at[2] - b.at[2]) % 46, 0, "rows 46 apart")
    T.eq(page.trees[2].hero.button:GetWidth(), 88)
    T.eq(page.trees[2].hero.name:GetText(), "Deathbringer")
end)

T.test("retail talents page: straight lines join the talents, lit where both are learned", function()
    local page = open()
    local box = page.trees[1]
    local lit, off = 0, 0
    for _, a in ipairs(box.links) do
        T.truthy(a.line:IsShown())
        T.falsy(a.head:IsShown(), "no arrow head")
        if a.state == "lit" then lit = lit + 1; T.truthy(a.from.rank >= a.from.max and a.to.rank > 0)
        else off = off + 1 end
    end
    T.truthy(lit > 5 and off > 5)
end)

T.test("retail talents page: lit lines glow and send sparks down, as on Forever, and rest with motion off", function()
    local page, ns = open()
    local A, box = ns.Arrows, page.trees[1]
    local driver = A.Driver(box.grid)
    T.truthy(driver and driver:IsShown(), "running while the page is open")
    local r, g, b = DaylightUI.Style.Accent()
    local slanted
    for _, a in ipairs(box.links) do
        T.eq(a.glow ~= nil and a.glow:IsShown() or false, a.state ~= "off", "only a lit line glows")
        if a.state == "lit" then
            T.near(a.glow.__vertex[1], r, 1e-3); T.near(a.glow.__vertex[2], g, 1e-3); T.near(a.glow.__vertex[3], b, 1e-3)
            if a.from.col ~= a.to.col then slanted = a end
        end
    end
    T.truthy(slanted, "a slanted line is lit")
    -- Its spark stays on the line and between the two tiles.
    local s, seen = slanted.path[1], 0
    slanted.clock = 0
    for _ = 1, 16 do
        stub.RunOnUpdate(driver, 0.05)
        local m = slanted.motes[1]
        if m:IsShown() then
            seen = seen + 1
            local _, _, _, x, y = m:GetPoint()
            y = -y
            local cross = (s[3] - s[1]) * (y - s[2]) - (s[4] - s[2]) * (x - s[1])
            T.near(cross / math.sqrt((s[3] - s[1]) ^ 2 + (s[4] - s[2]) ^ 2), 0, 0.01, "on the line")
            T.truthy(y > s[2] and y < s[4], "between the two")
        end
    end
    T.truthy(seen > 5, "a spark ran down")
    DaylightUI:Set("general", "motion", false)
    stub.RunTimers()
    stub.RunOnUpdate(driver, 0.05)
    T.falsy(slanted.motes[1]:IsShown())
    T.falsy(driver:IsShown())
end)

T.test("retail talents page: learning a talent runs light down its line, taking it back drains it", function()
    local page, ns = open({ left = { 0, 1, 2 } })
    local filled, drained = 0, 0
    local fill, drain = ns.Arrows.Fill, ns.Arrows.Drain
    ns.Arrows.Fill = function(...) filled = filled + 1; return fill(...) end
    ns.Arrows.Drain = function(...) drained = drained + 1; return drain(...) end
    click(tile(page, HOWLING)); frame(60)
    T.truthy(filled > 0, "the light runs")
    click(tile(page, HOWLING), "RightButton"); frame(60)
    T.truthy(drained > 0, "and back")
    ns.Arrows.Fill, ns.Arrows.Drain = fill, drain
end)

T.test("retail talents page: a picked one-point talent says 1, a free or unpicked one says nothing", function()
    local page = open({ left = { 0, 1, 2 } })
    local ones = 0
    for _, box in ipairs(page.trees) do
        for _, b in ipairs(box.tiles) do
            if b:IsShown() and b.node and b.node.max == 1 then
                local want = b.node.bought > 0
                T.eq(b.badge:IsShown(), want, b.node.name)
                if want then ones = ones + 1; T.eq(b.rank:GetText(), "1") end
            end
        end
    end
    T.truthy(ones > 20)
    T.falsy(tile(page, HOWLING).badge:IsShown())
    click(tile(page, HOWLING))
    T.truthy(tile(page, HOWLING).badge:IsShown())
    T.eq(tile(page, HOWLING).rank:GetText(), "1")
    T.eq(tile(page, ICEBREAKER).rank:GetText():sub(-2), "/2", "more ranks keep the count")
end)

T.test("retail talents page: click learns, right-click takes back, a learned one too", function()
    local page, ns = open({ left = { 0, 1, 2 } })
    click(tile(page, HOWLING))
    T.deq({ last("PurchaseRank")[1], last("PurchaseRank")[2] }, { TW.CONFIG, HOWLING })
    T.eq(tile(page, HOWLING).node.rank, 1)
    T.eq(ns.Spend.HasChanges(), true)
    click(tile(page, HOWLING), "RightButton")
    T.eq(tile(page, HOWLING).node.rank, 0)
    click(tile(page, 95035), "RightButton")   -- learned long ago
    T.eq(TW.Node(95035).bought, 0)
    T.eq(#ns.Talents.data.trees, 3)
end)

T.test("retail talents page: a free talent can't be taken back", function()
    local page = open()
    click(tile(page, 95062), "RightButton")
    T.eq(#TW.Calls("RefundRank"), 0)
end)

T.test("retail talents page: Shift + right-click takes the ones leaning on it along", function()
    local page = open()
    _G.IsShiftKeyDown = function() return true end
    click(tile(page, 76112), "RightButton")
    _G.IsShiftKeyDown = nil
    T.eq(last("RefundRank")[3], true)
    for _, n in pairs(stub.book.Talents.data.byID) do T.falsy(n.broken, n.name) end
end)

T.test("retail talents page: a broken talent shows red and holds Apply back with the reason", function()
    _G.TALENT_FRAME_REFUND_INVALID_ERROR = "Fix the talents in red first."
    local page, ns = open()
    click(tile(page, 76112), "RightButton")
    local b
    for id, n in pairs(ns.Talents.data.byID) do if n.broken then b = tile(page, id) end end
    T.truthy(b, "one is broken")
    local bad = ns.Talents.BROKEN
    T.near(b.ring.__vertex and b.ring.__vertex[1] or select(1, b.ring:GetVertexColor()), bad[1], 1e-3)
    local ok, why = ns.Spend.CanApply()
    T.eq(ok, false)
    T.eq(why, "Fix the talents in red first.")
    _G.TALENT_FRAME_REFUND_INVALID_ERROR = nil
end)

T.test("retail talents page: a picked choice is its whole icon with a mark, one not picked yet shows both", function()
    local page = open()
    local b, free = tile(page, ASPHYXIATE), tile(page, MARCH)
    T.falsy(b.half:IsShown(), "only the pick")
    T.eq(b.icon:GetTexture(), b.node.icon)
    T.eq(b.icon.__points[1][1], "ALL", "on the whole tile")
    T.eq(b.icon.__points[1][2], b)
    T.truthy(b.choice:IsShown(), "marked as a choice")
    T.truthy(free.half:IsShown())
    T.truthy(free.choice:IsShown())
    local share = free.half:GetWidth() / free:GetWidth()
    T.truthy(share > 0.65 and share < 0.8, "each a whole icon in its own corner: " .. share)
    T.near(free.icon:GetWidth(), free.half:GetWidth(), 0.01)
    T.falsy(tile(page, HOWLING).choice and tile(page, HOWLING).choice:IsShown(), "only on choices")
end)

T.test("retail talents page: taking a choice back shows both icons again", function()
    local page = open()
    click(tile(page, ASPHYXIATE), "RightButton")
    local b = tile(page, ASPHYXIATE)
    T.truthy(b.half:IsShown())
    T.truthy(b.icon:GetWidth() < b:GetWidth() * 0.8)
end)

T.test("retail talents page: hovering a choice talent opens its choices", function()
    local page, ns = open()
    local b = tile(page, ASPHYXIATE)
    stub.MouseEnter(b)
    local pop = ns.RetailPage.choices
    T.truthy(pop:IsShown())
    T.eq(#pop.shown, 2)
    T.eq(pop.shown[1].node.name, "Asphyxiate")
    T.eq(pop.shown[1].node.rank, 1)
    T.eq(pop.shown[2].node.rank, 0)
    -- From the talent onto a choice: it stays. Off both: it goes.
    stub.MouseLeave(b); stub.MouseEnter(pop.shown[2])
    frame(30)
    T.truthy(DaylightUI.Motion.Shown(pop))
    stub.MouseLeave(pop.shown[2])
    frame(30)
    T.falsy(DaylightUI.Motion.Shown(pop))
end)

T.test("retail talents page: picking the other choice swaps it, right-click clears it", function()
    local page, ns = open()
    stub.MouseEnter(tile(page, ASPHYXIATE))
    local other = ns.RetailPage.choices.shown[2]
    local entry = other.node.entryID
    click(other)
    T.deq({ last("SetSelection")[1], last("SetSelection")[2], last("SetSelection")[3] }, { TW.CONFIG, ASPHYXIATE, entry })
    T.eq(tile(page, ASPHYXIATE).node.entryID, entry)
    T.eq(tile(page, ASPHYXIATE).node.staged, true, "a swap waits for Apply")
    click(tile(page, ASPHYXIATE), "RightButton")
    T.eq(TW.Node(ASPHYXIATE).bought, 0)
end)

T.test("retail talents page: a choice that can't be had yet only shakes", function()
    local page, ns = open()   -- no class points left
    stub.MouseEnter(tile(page, MARCH))
    click(ns.RetailPage.choices.shown[1])
    T.eq(#TW.Calls("SetSelection"), 0)
end)

T.test("retail talents page: the capstone counts its four ranks and tells the next one", function()
    local page, ns = open({ level = 90, left = { 0, 2, 2 } })
    local n = TW.Node(TW.CAPSTONE)
    T.eq(#n.from, 0)
    click(tile(page, TW.CAPSTONE)); click(tile(page, TW.CAPSTONE))
    local b = tile(page, TW.CAPSTONE)
    T.eq(b.node.rank, 2)
    T.eq(b.node.max, 4)
    T.eq(b.rank:GetText(), "2/4")
    fakeTip()
    stub.MouseEnter(b)
    local text = tipText()
    T.truthy(string.find(text, "Entry " .. n.entries[1] .. ", rank 1", 1, true), text)
    T.truthy(string.find(text, "Entry " .. n.entries[2] .. ", rank 1", 1, true), "its second entry's first rank: " .. text)
    T.truthy(string.find(text, "Entry " .. n.entries[2] .. ", rank 2", 1, true), "and the next: " .. text)
end)

T.test("retail talents page: one point talents carry no count", function()
    local page = open()
    T.falsy(tile(page, HOWLING).badge:IsShown())
    T.truthy(tile(page, ICEBREAKER).badge:IsShown())
end)

T.test("retail talents page: the footer names whose points are left", function()
    local page = open()
    T.eq(page.foot.left:GetText(), "2")
    T.eq(page.foot.label:GetText(), "hero points left")
    page = open({ left = { 1, 0, 0 } })
    T.eq(page.foot.label:GetText(), "class points left")
    page = open({ left = { 1, 2, 0 } })
    T.eq(page.foot.left:GetText(), "3")
    T.eq(page.foot.label:GetText(), "points left")
end)

T.test("retail talents page: search finds a choice's other pick and lights the hero icon for the other hero tree", function()
    local page, ns = open()
    ns.Talents.Search("asphyxiate 2")
    T.eq(tile(page, ASPHYXIATE).hit, true)
    ns.Talents.Search("rider's champion")
    T.eq(page.trees[2].hero.hit, true)
    ns.Talents.Search("")
    T.falsy(page.trees[2].hero.hit)
end)

T.test("retail talents page: below the hero level the two trees share the page", function()
    local page = open({ level = 60 })
    T.eq(page.trees[1]:GetWidth(), page.trees[2]:GetWidth())
    T.eq(page.trees[1]:GetWidth(), 572)
    T.falsy(page.trees[3] and page.trees[3]:IsShown())
end)

-- ---------------------------------------------------------------------
-- The hero tree picker
-- ---------------------------------------------------------------------

local function picker(spec)
    local page, ns = open(spec)
    click(page.trees[2].hero.button)
    return ns.Hero.view, page, ns
end

T.test("retail hero trees: the icon opens both, the one in use marked", function()
    local view, _, ns = picker()
    T.truthy(ns.Hero.Shown())
    T.eq(view.cards[1].name:GetText(), "Deathbringer")
    T.eq(view.cards[1].state:GetText(), "Active · 8 / 10")
    T.falsy(view.cards[1].button:IsShown())
    T.eq(view.cards[2].name:GetText(), "Rider of the Apocalypse")
    T.truthy(view.cards[2].button:IsShown())
    T.eq(#view.cards[2].box.tree.nodes, 14)
    T.eq(view.cards[1]:GetWidth() / view.cards[1]:GetHeight() > 0.7, true)
end)

T.test("retail hero trees: Activate swaps the tree and applies it by itself", function()
    local view, page, ns = picker({ left = { 0, 0, 0 } })
    click(view.cards[2].button)
    T.eq(#TW.Calls("SetSelection"), 1)
    T.eq(last("SetSelection")[2], TW.PICKER)
    T.eq(#TW.Calls("CommitConfig"), 1, "applied without another click")
    T.eq(TW.ActiveTree(), TW.RIDER)
    stub.Advance(TW.COMMIT_DELAY + 1); frame(30)
    T.eq(page.trees[2].hero.name:GetText(), "Rider of the Apocalypse")
    T.eq(view.cards[2].state:IsShown(), true)
    T.eq(ns.Spend.HasChanges(), false)
end)

T.test("retail hero trees: a swap cut short by moving goes back to the old tree", function()
    local view, page, ns = picker({ left = { 0, 0, 0 } })
    TW.state.interrupt = true
    click(view.cards[2].button)
    stub.Advance(TW.COMMIT_DELAY + 1); frame(30)
    T.eq(TW.ActiveTree(), TW.DEATHBRINGER)
    T.eq(page.trees[2].hero.name:GetText(), "Deathbringer")
    T.eq(ns.Spend.HasChanges(), false)
end)

T.test("retail hero trees: cut short with other changes waiting, those are kept", function()
    local page, ns = open({ left = { 0, 1, 0 } })
    click(tile(page, HOWLING))
    click(page.trees[2].hero.button)
    TW.state.interrupt = true
    click(ns.Hero.view.cards[2].button)
    stub.Advance(TW.COMMIT_DELAY + 1); frame(30)
    T.eq(tile(page, HOWLING).node.rank, 1)
    T.eq(ns.Spend.HasChanges(), true)
end)

T.test("retail hero trees: with points the game wants spent first, the swap waits for Apply", function()
    local view, _, ns = picker()
    TW.state.mustSpend = true
    click(view.cards[2].button)
    T.eq(#TW.Calls("CommitConfig"), 0)
    T.eq(TW.ActiveTree(), TW.RIDER)
    T.eq(ns.Spend.HasChanges(), true)
end)

T.test("retail hero trees: in a fight Activate is off and says why", function()
    local view = picker()
    stub.EnterCombat(); frame(30)
    T.eq(view.cards[2].button.off, true)
    T.truthy(view.cards[2].button.why)
    click(view.cards[2].button)
    T.eq(#TW.Calls("SetSelection"), 0)
end)

T.test("retail hero trees: Escape shuts only the picker, a click beside the cards too", function()
    local view, page, ns = picker()
    view.keys:GetScript("OnKeyDown")(view.keys, "ESCAPE"); frame(30)
    T.falsy(view:IsShown())
    T.truthy(page:IsVisible())
    ns.Hero.Open(); frame(30)
    click(view)
    T.falsy(view:IsShown())
end)

T.test("retail hero trees: none picked yet asks to choose, a level early says when", function()
    local page, ns = open({ hero = false, left = { 0, 0, 10 } })
    T.eq(page.trees[2].hero.name:GetText(), "Choose a hero tree")
    click(page.trees[2].hero.button)
    T.eq(ns.Hero.view.cards[1].button:IsShown() and ns.Hero.view.cards[2].button:IsShown(), true)
    page, ns = open({ level = 70 })
    T.eq(page.trees[2].hero.points:GetText(), "Unlocks at level 71.")
    T.eq(ns.Hero.Open(), false)
end)

-- ---------------------------------------------------------------------
-- Apply, Undo and Reset
-- ---------------------------------------------------------------------

local function button(page, text)
    for _, b in ipairs(page.actions.buttons) do if b:IsShown() and b.text:GetText() == text then return b end end
end

T.test("retail talents: Apply sends the changes, Undo takes them back", function()
    local page, ns = open({ left = { 0, 1, 2 } })
    click(tile(page, HOWLING))
    click(button(page, "Undo"))
    T.eq(TW.Node(HOWLING).bought, 0)
    click(tile(page, HOWLING))
    click(button(page, "Apply"))
    T.eq(#TW.Calls("CommitConfig"), 1)
    T.eq(button(page, "Apply").off, true, "off while it casts")
    stub.Advance(TW.COMMIT_DELAY + 1); frame(30)
    T.eq(ns.Spend.HasChanges(), false)
    T.eq(tile(page, HOWLING).node.staged, false)
end)

T.test("retail talents: moving mid-cast keeps the points waiting", function()
    local page, ns = open({ left = { 0, 1, 2 } })
    click(tile(page, HOWLING))
    TW.state.interrupt = true
    click(button(page, "Apply"))
    stub.Advance(TW.COMMIT_DELAY + 1); frame(30)
    T.eq(tile(page, HOWLING).node.staged, true)
    T.falsy(button(page, "Apply").off)
    T.eq(ns.Spend.committing, nil)
end)

T.test("retail talents: an answer inside the call leaves nothing hanging", function()
    local page, ns = open({ left = { 0, 1, 2 } })
    TW.state.instant = true
    click(tile(page, HOWLING))
    click(button(page, "Apply"))
    T.eq(ns.Spend.committing, nil)
    T.eq(ns.Spend.HasChanges(), false)
end)

T.test("retail talents: a fight starting with points waiting turns Apply off with the reason, and back on after", function()
    local page = open({ left = { 0, 1, 2 } })
    click(tile(page, HOWLING))
    stub.EnterCombat(); frame(30)
    T.eq(button(page, "Apply").off, true)
    T.eq(page.actions.why, "You can't do that while in combat.")
    stub.LeaveCombat(); frame(30)
    T.falsy(button(page, "Apply").off)
    T.eq(TW.Node(HOWLING).bought, 1)
end)

T.test("retail talents: with nothing waiting Undo is Reset, for class, spec or both, never the hero tree", function()
    local page, ns = open()
    T.truthy(button(page, "Reset"))
    T.falsy(button(page, "Undo"))
    ns.Spend.Reset("class"); frame(30)
    T.eq(page.trees[1].tree.spent, 0)
    T.eq(page.trees[3].tree.spent, 30)
    T.truthy(button(page, "Undo"), "and Undo brings them back")
    click(button(page, "Undo"))
    T.eq(page.trees[1].tree.spent, 31)
    ns.Spend.Reset("all"); frame(30)
    T.eq(page.trees[3].tree.spent, 0)
    T.eq(page.trees[2].tree.spent, 8)
end)

T.test("retail talents: on a small screen the window shrinks to fit", function()
    local page = open(nil, true)
    local f = stub.book.Window.frame
    T.truthy(f:GetHeight() * f:GetScale() <= UIParent:GetHeight())
    T.truthy(f:GetWidth() * f:GetScale() <= UIParent:GetWidth())
    T.truthy(f:GetWidth() < 1180)
    T.truthy(page.trees[1]:GetWidth() < 390)
end)

T.test("retail inspect talents: another player's trees carry their class and spec, not yours", function()
    local IW = require("inspectworld")
    stub.Load({ game = "retail", before = function()
        IW.world({})()
        TW.world({})()
        Constants.TraitConsts = Constants.TraitConsts or {}
        Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID = TW.CONFIG
        C_SpecializationInfo.GetInspectSpecialization = function() return 71 end
        local byID = _G.GetSpecializationInfoByID
        _G.GetSpecializationInfoByID = function(id, ...)
            if id == 71 then return 71, "Arms", "", 132355, "DAMAGER", "WARRIOR", "Warrior" end
            return byID and byID(id, ...)
        end
        local class = _G.UnitClass
        _G.UnitClass = function(u) if u == "target" then return "Warrior", "WARRIOR", 1 end return class(u) end
    end })
    DaylightUI:Set("Inspect", "enabled", true)
    local function go(n)
        for _ = 1, n do
            stub.RunTimers(); DaylightUI.Win.Followers.Tick()
            local d, m = DaylightUI.Win.Feel.Driver(), DaylightUI.Motion.Driver()
            if d then stub.RunOnUpdate(d, 1 / 30) end
            if m then stub.RunOnUpdate(m, 1 / 30) end
        end
    end
    IW.Inspect("target")
    go(30)
    stub.inspect.Window.Show("talents")
    go(30)
    local page = stub.inspect.Window.frame.pages.talents
    T.truthy(#page.trees >= 2)
    local text = page.split:GetText()
    T.truthy(text:find("Warrior", 1, true), text)
    T.truthy(text:find("Arms", 1, true), text)
    T.falsy(text:find("Frost", 1, true), text)
    for _, box in ipairs(page.trees) do
        for _, b in ipairs(box.tiles) do
            if b.node and b:IsShown() then
                stub.MouseEnter(b)
                DaylightUI.Book.Talents.Click(b, "LeftButton")
                DaylightUI.Book.Talents.Click(b, "RightButton")
                stub.MouseLeave(b)
            end
        end
    end
    T.eq(#TW.Calls("PurchaseRank"), 0)
    T.eq(#TW.Calls("SetSelection"), 0)
end)
