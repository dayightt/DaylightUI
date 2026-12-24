local stub = require("stub")
local BW = require("bookworld")
local TW = require("talentworld")

-- Retail's spec tabs (Book/Specs.lua) and PvP talents (Book/PvpTalents.lua).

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

local function open(spec)
    spec = spec or {}
    stub.Load({ game = "retail", before = function()
        TW.world(spec)()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end })
    stub.SetScreen(2560, 1440, 0.64)
    BW.Open(BW.TALENTS)
    frame(30)
    local ns = stub.book
    return ns.Window.frame.pages.talents, ns
end

local function click(b) b:GetScript("OnClick")(b, "LeftButton") end

local function escape(view) view.keys:GetScript("OnKeyDown")(view.keys, "ESCAPE") end

local function drop(ns)
    for i = #TW.state.nodes, 1, -1 do
        local n = ns.Talents.data.byID[TW.state.nodes[i].id]
        if n and not n.picks and ns.Spend.CanRefund(n) and ns.Spend.Refund(n) then return ns.Talents.Fill(ns.Talents.page) end
    end
end

T.test("retail specs: a tab each, the one in use picked", function()
    local page = open()
    local names = {}
    for _, b in ipairs(page.sets) do if b:IsShown() then names[#names + 1] = b.text:GetText() end end
    T.eq(table.concat(names, ","), "Blood,Frost,Unholy")
end)

T.test("retail specs: a tab opens its card and changes nothing by itself", function()
    local page, ns = open()
    click(page.sets[1])
    T.truthy(ns.Specs.Shown())
    local card = ns.Specs.view.card
    T.eq(card.name:GetText(), "Blood")
    T.eq(card.desc:GetText(), "Guards itself with blood.")
    T.eq(card.spells[1].spellID, 1250)
    T.eq(card.spells[2].spellID, 1255)
    T.truthy(card.button:IsShown())
    T.eq(#TW.Calls("SetSpecialization"), 0)
    ns.Specs.Open(2)
    T.falsy(card.button:IsShown())
    T.truthy(card.state:IsShown())
end)

T.test("retail specs: Activate changes the spec, and the card goes when it's done", function()
    local page, ns = open()
    ns.Specs.Open(3)
    local card = ns.Specs.view.card
    click(card.button)
    T.eq(TW.Calls("SetSpecialization")[1][1], 3)
    T.truthy(card.button.off, "off while it casts")
    click(card.button)
    T.eq(#TW.Calls("SetSpecialization"), 1)
    frame(30)
    T.falsy(ns.Specs.Shown())
    T.eq(ns.Specs.Current(), 3)
    T.truthy(page:IsVisible())
end)

T.test("retail specs: a cast cut short gives the button back", function()
    local _, ns = open()
    ns.Specs.Open(3)
    TW.state.interrupt = true
    ns.Specs.Activate(3)
    -- Another cast of yours failing meanwhile isn't this one.
    stub.FireEvent("UNIT_SPELLCAST_FAILED", "player", "other", 5)
    T.truthy(ns.Specs.casting)
    frame(2)
    T.isnil(ns.Specs.casting)
    T.falsy(ns.Specs.view.card.button.off)
    T.eq(ns.Specs.Current(), 2)
end)

T.test("retail specs: points waiting for Apply are asked about first", function()
    local _, ns = open({ left = { 0, 0, 0 } })
    drop(ns)
    T.truthy(ns.Spend.HasChanges())
    ns.Specs.Open(1)
    ns.Specs.Activate(1)
    T.eq(DaylightUI.Widgets.Asking().key, "specChanges")
    DaylightUI.Widgets.Answer(false)
    T.eq(#TW.Calls("SetSpecialization"), 0)
    T.truthy(ns.Spend.HasChanges())
    ns.Specs.Activate(1)
    DaylightUI.Widgets.Answer(true)
    T.falsy(ns.Spend.HasChanges())
    T.eq(TW.Calls("SetSpecialization")[1][1], 1)
end)

T.test("retail specs: a fight turns the button off and says why, and back on after", function()
    local _, ns = open()
    ns.Specs.Open(1)
    local b = ns.Specs.view.card.button
    T.falsy(b.off)
    stub.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.truthy(b.off)
    T.truthy(b.why)
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    frame(2)
    T.falsy(b.off)
end)

T.test("retail pvp: slots show their talent, an empty one a plus, a locked one its level", function()
    local _, ns = open({ level = 35 })
    local s = ns.PvpTalents.strip.slots
    T.eq(s[1].icon:GetTexture(), 1801)
    T.truthy(s[1].icon:IsShown())
    T.falsy(s[3].icon:IsShown())
    T.falsy(s[3].plus:IsShown())
    stub.MouseEnter(s[3])
    ns.PvpTalents.Open(3)
    T.falsy(ns.PvpTalents.Shown(), "a locked slot has no list")
    TW.state.level, stub.units.player.level = 80, 80
    stub.FireEvent("PLAYER_LEVEL_CHANGED", 39, 80)
    T.truthy(s[3].plus:IsShown())
    T.truthy(s[3].new:IsShown(), "marked until it's looked at")
    stub.MouseEnter(s[3])
    T.falsy(s[3].new:IsShown())
end)

T.test("retail pvp: the list holds the slot's talents in the game's order and picks one", function()
    local _, ns = open()
    local P = ns.PvpTalents
    P.Open(3)
    T.truthy(P.Shown())
    local ids = {}
    for _, p in ipairs(P.view.stack.pieces) do ids[#ids + 1] = (p.frame or p).spec.id end
    T.eq(table.concat(ids, ","), "803,804,801,802,805", "free ones, those in another slot, then too high a level")
    P.Pick(805)
    T.eq(#TW.Calls("LearnPvpTalent"), 0)
    P.Pick(804)
    local c = TW.Calls("LearnPvpTalent")[1]
    T.eq(c[1], 804); T.eq(c[2], 3)
    T.eq(P.strip.slots[3].icon:GetTexture(), 1804, "shown at once")
    frame(20)
    T.falsy(P.Shown())
    T.eq(P.strip.slots[3].icon:GetTexture(), 1804)
end)

T.test("retail pvp: a pick the game refuses goes back", function()
    local _, ns = open()
    local P = ns.PvpTalents
    P.Open(1)
    TW.state.interrupt = true
    P.Pick(804)
    T.eq(P.strip.slots[1].icon:GetTexture(), 1804)
    frame(20)
    T.eq(P.strip.slots[1].icon:GetTexture(), 1801)
end)

T.test("retail pvp: the War Mode word opens the game's page and never switches it", function()
    local _, ns = open()
    local g = ns.Window.Game()
    click(ns.PvpTalents.strip.war)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    T.truthy(g:IsShown())
    T.falsy(DaylightUI.Win.Followers.Parked(ns.Window.follow, "book"))
    ns.Window.TakeBack()
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
end)

T.test("retail specs and pvp: Escape closes the card or the list, not the window", function()
    local _, ns = open()
    ns.Specs.Open(1)
    escape(ns.Specs.view)
    frame(20)
    T.falsy(ns.Specs.Shown())
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
    ns.PvpTalents.Open(1)
    escape(ns.PvpTalents.view)
    frame(20)
    T.falsy(ns.PvpTalents.Shown())
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
end)

-- The game's controller mode, as test_pad.lua stands in for it.
local function pad()
    local m = { shown = {} }
    function m:FrameShown(f) self.shown[f] = true end
    function m:FrameHidden(f) self.shown[f] = nil end
    _G.GamepadMode = { FrameControlsManager = m }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    return m
end
local function padOff() _G.GamepadMode, _G.InputUtil = nil, nil end

T.test("retail talents on a controller: a card is a window of its own and B closes only it", function()
    local _, ns = open()
    local m = pad()
    ns.Specs.Open(1)
    frame(3)
    local view = ns.Specs.view
    T.truthy(m.shown[view])
    view.SmartNavigationCloseHandler()
    T.isnil(m.shown[view], "told before it's hidden")
    frame(20)
    T.falsy(ns.Specs.Shown())
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
    padOff()
end)

T.test("retail talents on a controller: LB and RB step the specs", function()
    local _, ns = open()
    local list, at = ns.Window.frame.padTabs()
    T.eq(#list, 3); T.eq(at, 2)
    T.eq(ns.Window.frame.padTabsLabel(), "Specializations")
end)

T.test("retail talents on a controller: a choice talent opens a menu, and only when pressed", function()
    local page, ns = open()
    pad()
    local b
    for _, t in ipairs(page.trees) do
        for _, x in pairs(t.byNode or {}) do if x.node and x.node.picks and x.node.rank > 0 and not b then b = x end end
    end
    local keys, current, pick
    local was = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, k, _, c, fn) keys, current, pick = k, c, fn end
    stub.MouseEnter(b)
    T.isnil(keys)
    T.falsy(ns.RetailPage.choices and ns.RetailPage.choices.open)
    ns.Talents.Click(b, "LeftButton")
    T.eq(#keys, 2)
    T.truthy(current)
    pick(keys[1] == current and keys[2] or keys[1])
    T.truthy(ns.Spend.HasChanges())
    DaylightUI.Widgets.OpenMenu = was
    padOff()
end)

T.test("retail talents: every part stays inside a small screen's window", function()
    stub.Load({ game = "retail", before = function()
        TW.world({})()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end })
    for _, s in ipairs({ { 1280, 720, 1 }, { 1920, 1080, 1 }, { 2560, 1440, 0.64 }, { 3440, 1440, 0.64 } }) do
        stub.SetScreen(s[1], s[2], s[3])
        BW.Open(BW.TALENTS)
        frame(30)
        local ns = stub.book
        local w, h = ns.Window.PageSize("talents")
        T.truthy(w <= UIParent:GetWidth() and h <= UIParent:GetHeight(), s[1] .. "x" .. s[2] .. ": " .. w .. "x" .. h)
        for i = 1, #ns.Talents.data.heroes do T.truthy(ns.Hero.Open()); T.truthy(ns.Hero.view.cards[i]:GetHeight() < h) end
        ns.Hero.Close()
        frame(20)
    end
end)

-- ---------------------------------------------------------------------
-- Every spec's own color
-- ---------------------------------------------------------------------

local SPECS = {
    WARRIOR = { 71, 72, 73 }, PALADIN = { 65, 66, 70 }, HUNTER = { 253, 254, 255 }, ROGUE = { 259, 260, 261 },
    PRIEST = { 256, 257, 258 }, DEATHKNIGHT = { 250, 251, 252 }, SHAMAN = { 262, 263, 264 }, MAGE = { 62, 63, 64 },
    WARLOCK = { 265, 266, 267 }, MONK = { 268, 270, 269 }, DRUID = { 102, 103, 104, 105 },
    DEMONHUNTER = { 577, 581, 1480 }, EVOKER = { 1467, 1468, 1473 },
}

T.test("retail specs: every spec of every class has a color, readable and unlike its class's others", function()
    open()
    local Style, count = DaylightUI.Style, 0
    for class, ids in pairs(SPECS) do
        for i, id in ipairs(ids) do
            local c = Style.SpecColor(id)
            T.truthy(c, class .. " " .. id)
            count = count + 1
            T.truthy(c[1] * 0.299 + c[2] * 0.587 + c[3] * 0.114 > 0.5, class .. " " .. id .. " too dark to read")
            for k = 1, i - 1 do
                local o = Style.SpecColor(ids[k])
                local far = math.abs(c[1] - o[1]) + math.abs(c[2] - o[2]) + math.abs(c[3] - o[3])
                T.truthy(far > 0.25, class .. " " .. id .. " looks like " .. ids[k])
            end
        end
    end
    local listed = 0
    for _ in pairs(Style.SPEC_COLORS) do listed = listed + 1 end
    T.eq(listed, count)
    T.isnil(Style.SpecColor(nil)); T.isnil(Style.SpecColor(1455), "no spec picked yet")
end)

T.test("forever: no spec has a color", function()
    stub.Load({})
    T.isnil(DaylightUI.Style.SpecColor(71))
    T.falsy(DaylightUI.Palette.Known("spec.71"))
end)

local function classColor()
    local r, g, b = DaylightUI.Style.ClassTextColor("DEATHKNIGHT")
    T.truthy(r > g + 0.3 and r > b + 0.3, "a death knight's red, not the white of an unknown class")
    return { r, g, b }
end

local function like(fs, id, k)
    local c = DaylightUI.Style.SpecColor(id)
    T.rgb({ fs:GetTextColor() }, { c[1] * (k or 1), c[2] * (k or 1), c[3] * (k or 1) })
end

T.test("retail specs: tabs, card and tree wear the spec's color, the picture is never gray", function()
    local page, ns = open()
    local rest = DaylightUI.Widgets.TAB_INK_REST
    like(page.sets[1].text, 250, rest)
    like(page.sets[2].text, 251)
    like(page.sets[3].text, 252, rest)
    page.sets[1]:GetScript("OnEnter")(page.sets[1])
    like(page.sets[1].text, 250)
    for i, id in ipairs(SPECS.DEATHKNIGHT) do
        ns.Specs.Open(i)
        like(ns.Specs.view.card.name, id)
        T.falsy(ns.Specs.view.card.icon:IsDesaturated())
    end
    local own = page.trees[#ns.Talents.data.trees]
    T.eq(own.name:GetText(), "Frost")
    like(own.name, 251)
    T.rgb({ page.trees[1].name:GetTextColor() }, classColor())
end)

T.test("retail spellbook: a class's and a spec's jump button and heading wear its color, General's don't", function()
    stub.Load({ game = "retail", before = function()
        require("spellworld").world()()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Book = { enabled = true } } } } }
    end })
    BW.Open(BW.SPELLBOOK)
    frame(30)
    local page = stub.book.Window.frame.pages.spells
    local want = { Blood = 250, Frost = 251, Unholy = 252 }
    local chips, heads, class = 0, 0, 0
    for _, c in ipairs(page.chips) do
        local id = want[c.text:GetText()]
        if id then like(c.text, id); chips = chips + 1
        elseif c.section.class then
            T.rgb({ c.text:GetTextColor() }, classColor()); class = class + 1
        else T.isnil(c.ink, c.text:GetText()) end
    end
    for _, b in ipairs(page.stack.used) do
        local id = b.isSection and want[b.section.name]
        if id then
            like(b.text, id); heads = heads + 1
            b:GetScript("OnEnter")(b); b:GetScript("OnLeave")(b)
            like(b.text, id)
        elseif b.isSection and b.section.class then
            T.eq(b.section.name, "Death Knight")
            T.rgb({ b.text:GetTextColor() }, classColor()); class = class + 1
        end
    end
    T.eq(class, 2, "the class's button and heading")
    local hex = DaylightUI.Win.Parts.Hex(classColor())
    T.truthy(string.find(stub.book.Window.frame.sub:GetText(), hex, 1, true), "the window's sub line")
    T.eq(chips, 3); T.truthy(heads >= 1)
end)

T.test("retail specs: a player's tooltip gives the spec with its color, the class without one", function()
    stub.Load({ game = "retail", tooltip = true })
    stub.SetUnits({ player = { name = "Me", class = "MAGE", isPlayer = true }, target = { name = "Other", class = "DEATHKNIGHT", isPlayer = true } })
    local P, id = stub.tooltip.RichPlayers, 252
    C_SpecializationInfo = C_SpecializationInfo or {}
    C_SpecializationInfo.GetInspectSpecialization = function() return id end
    _G.GetSpecializationInfoByID = function(i) return i, "Unholy" end
    local name, c = P.SpecOrClass("target")
    T.eq(name, "Unholy"); T.eq(c, DaylightUI.Style.SpecColor(252))
    id = 0
    name, c = P.SpecOrClass("target")
    T.eq(name, (UnitClass("target"))); T.isnil(c)
    id = stub.Secret(252)
    name, c = P.SpecOrClass("target")
    T.eq(name, (UnitClass("target"))); T.isnil(c, "a hidden spec")
end)

T.test("retail specs: a Cooldown Manager layout's heading has its spec's color", function()
    stub.Load({ game = "retail", actionbars = true, before = function() require("retailworld").Player({ class = "DEATHKNIGHT", spec = 2 }) end })
    local Data = stub.actionbars.CdmData
    for i, id in ipairs(SPECS.DEATHKNIGHT) do T.eq(Data.SetColor(i), DaylightUI.Style.SpecColor(id)) end
end)
