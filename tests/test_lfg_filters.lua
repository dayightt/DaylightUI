local stub = require("stub")
local LW = require("lfgworld")

-- Find a group's filter panel (Lfg/Panel.lua) and the filters' rules (Lfg/Filters.lua),
-- matched against LFG Forever 2.12.0's (core/listpanel.lua, core/filterpanel*.lua).

local function load(spec)
    stub.Load({ before = LW.world(spec) })
    return stub.lfg
end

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

-- Opens the window on Find a group, searched.
local function find(spec)
    local ns = load(spec)
    LW.Toggle(1)
    frame(20)
    stub.Key(function() ns.Window.ShowTab("find", true) end)
    frame(20)
    return ns
end

-- A button's words without the icon before them.
local function words(b) return (string.gsub(b.text:GetText() or "", "|T.-|t%s*", "")) end

local function press(b)
    stub.Key(function() b:GetScript("OnClick")(b, "LeftButton") end)
    frame(20)
end

local function shown(ns)
    local out = {}
    for _, b in ipairs(ns.Browse.page.stack.used) do
        if b:IsShown() and b.spec and b.spec.kind == "group" then out[#out + 1] = b.spec.result.id end
    end
    table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
    local words = {}
    for _, id in ipairs(out) do words[#words + 1] = tostring(id) end
    return table.concat(words, ",")
end

local function rowOf(ns, id)
    for _, b in ipairs(ns.Browse.page.stack.used) do
        if b:IsShown() and b.spec and b.spec.kind == "group" and b.spec.result.id == id then return b end
    end
end

local function openPanel(ns)
    press(ns.Browse.page.filters)
    return ns.Panel.ctl
end

local function member(name, class, level, role, roles)
    return { name = name, classFilename = class, level = level, assignedRole = role, lfgRoles = roles }
end

-- Groups of every size, and players alone.
local function world()
    return {
        -- a five-player dungeon group with a tank, a healer and one damage
        { id = 1, activityIDs = { 798 }, age = 10, generalPlaystyle = 1,
          members = { member("Gorrak", "WARRIOR", 15, "TANK"), member("Mira", "PRIEST", 14, "HEALER"), member("Tuk", "HUNTER", 15, "DAMAGER") } },
        -- a five-player group of two damage, no tank, no healer
        { id = 2, activityIDs = { 799 }, age = 20, generalPlaystyle = 3,
          members = { member("Ash", "MAGE", 16, "DAMAGER"), member("Bel", "ROGUE", 16, "DAMAGER") } },
        -- Upper Blackrock Spire (ten players) with one tank: still wants one more
        { id = 3, activityIDs = { 801 }, age = 30, generalPlaystyle = 2,
          members = { member("Dorn", "WARRIOR", 58, "TANK"), member("Ely", "PALADIN", 58, "HEALER") } },
        -- a zone group (not a dungeon): counts as five places
        { id = 4, activityIDs = { 950 }, age = 40,
          members = { member("Fen", "DRUID", 18, "TANK"), member("Gil", "SHAMAN", 18, "DAMAGER") } },
        -- players alone
        { id = 11, activityIDs = { 798 }, age = 5, generalPlaystyle = 2,
          members = { member("Hal", "WARRIOR", 15, "TANK", { tank = true, healer = false, dps = true }) } },
        { id = 12, activityIDs = { 798 }, age = 6, generalPlaystyle = 4,
          members = { member("Ivy", "PRIEST", 20, "HEALER", { tank = false, healer = true, dps = false }) } },
        { id = 13, activityIDs = { 799 }, age = 7,
          members = { member("Jax", "MAGE", 12, "DAMAGER", { tank = false, healer = false, dps = true }) } },
    }
end

-- Find a group searched for the three dungeons the groups list (Upper Blackrock Spire
-- is past a level 15's reach, so it's asked for by name). The zone group is in
-- another category and never shows.
local function all(spec)
    spec = spec or {}
    spec.results = spec.results or world()
    spec.level = spec.level or 15
    local ns = find(spec)
    stub.Key(function() ns.Browse.Search({ 798, 799, 801 }) end)
    frame(5)
    return ns
end

-- Task 9: the panel and its slot

T.test("lfg: Filters opens a panel beside the list and the window makes room", function()
    local ns = find()
    local P, W = ns.Panel, ns.Window
    T.falsy(P.IsOpen(), "closed at first")
    local w0 = W.frame.goalW or W.frame:GetWidth()
    press(ns.Browse.page.filters)
    T.truthy(P.IsOpen(), "the button opens it")
    T.truthy(P.frame:IsShown(), "shown")
    T.near(P.frame:GetAlpha(), 1, 0.01, "faded in")
    T.truthy(W.side.find, "the window makes room on its right")
    T.near(W.frame.goalW, w0 + W.Span(), 0.5, "as wide as for the group card")
    T.eq(P.frame:GetWidth(), DaylightUI.Social.Detail.W, "the group card's width")
    press(ns.Browse.page.filters)
    T.falsy(P.IsOpen(), "again closes it")
    T.falsy(W.side.find, "and the window gives the room back")
end)

T.test("lfg: picking a row swaps the panel for the group card, closing the card brings the panel back", function()
    local ns = find()
    local P, W, B = ns.Panel, ns.Window, ns.Browse
    openPanel(ns)
    local row = rowOf(ns, 17)
    press(row)
    T.truthy(B.page.detail:IsOpen(), "the card opens")
    T.falsy(P.frame:IsShown(), "the panel makes way")
    T.truthy(W.side.find, "the room stays")
    press(rowOf(ns, 17))
    T.falsy(B.page.detail:IsOpen(), "the card closes")
    T.truthy(P.frame:IsShown(), "the panel is back")
    T.truthy(W.side.find, "the room stays")
    -- The panel closed: a card opened and closed gives the room back.
    press(B.page.filters)
    press(rowOf(ns, 17))
    press(rowOf(ns, 17))
    T.falsy(P.frame:IsShown())
    T.falsy(W.side.find, "no room kept")
    -- The card open, Filters puts the panel in its place.
    press(rowOf(ns, 17))
    press(B.page.filters)
    T.falsy(B.page.detail:IsOpen(), "the card goes")
    T.truthy(P.frame:IsShown(), "the panel shows")
    T.truthy(W.side.find)
end)

T.test("lfg: the button reads Filters 2 with two filters on", function()
    local ns = find()
    local c = openPanel(ns)
    local b = ns.Browse.page.filters
    T.eq(words(b), "Filters")
    T.truthy(string.find(b.text:GetText(), "ui-filter.png", 1, true), "the funnel before the words, as the mock-up")
    T.falsy(b.active, "not lit")
    press(c.need.TANK)
    T.eq(words(b), "Filters 1")
    c.lo:SetText("15")
    c.lo:GetScript("OnEnterPressed")(c.lo)
    frame(2)
    T.eq(words(b), "Filters 2")
    T.truthy(b.active, "lit while any filter is on")
    -- The defaults narrow nothing: every player role and class ticked counts as none.
    press(c.roles.TANK)
    T.eq(words(b), "Filters 3")
    press(c.roles.TANK)
    T.eq(words(b), "Filters 2")
end)

T.test("lfg: the role squares live in the panel", function()
    local ns = find()
    local page = ns.Browse.page
    local c = openPanel(ns)
    local function under(f, top)
        while f do
            if f == top then return true end
            f = f:GetParent()
        end
        return false
    end
    for _, child in ipairs({ page:GetChildren() }) do
        T.isnil(child.role, "no role square on the toolbar")
    end
    for _, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
        T.truthy(c.need[role] and c.need[role]:IsShown(), "groups that need a " .. role)
        T.truthy(c.roles[role] and c.roles[role]:IsShown(), "players who can be a " .. role)
        T.truthy(under(c.need[role], ns.Panel.frame) and under(c.roles[role], ns.Panel.frame), "inside the panel")
    end
    T.truthy(c.has.TANK and c.has.HEALER, "groups that have a tank or a healer")
    T.isnil(c.has.DAMAGER, "no have damage (LFG Forever has none)")
end)

T.test("lfg: on a controller the action button and the panel's pieces can be reached", function()
    local ns = find()
    local c = openPanel(ns)
    local found = false
    for _, p in ipairs(ns.Browse.Pieces(ns.Browse.page)) do if p == ns.Browse.page.filters then found = true end end
    T.truthy(found, "the Filters button lifts in with the toolbar")
    -- The D-pad stops on every shown Button: each control is one, inside the panel.
    local list = { c.need.TANK, c.has.HEALER, c.without, c.with, c.roles.DAMAGER, c.classes, c.styles[1], c.lang,
        c.saved, c.save, c.reset, c.roleCheck }
    for i, b in ipairs(list) do
        T.eq(b:GetObjectType(), "Button", "piece " .. i)
        T.truthy(b:IsVisible(), "piece " .. i .. " shown")
    end
    T.eq(c.lo:GetObjectType(), "EditBox")
    T.eq(c.addAsk:GetObjectType(), "EditBox")
    local row = rowOf(ns, 17)
    T.truthy(row.action and row.action:IsVisible(), "the row's action button is still a stop")
end)

-- Task 10: group and player filters

T.test("lfg: groups that need a role keep only those with a place open, by their size", function()
    local ns = all()
    local c = openPanel(ns)
    T.eq(shown(ns), "1,11,12,13,2,3", "Dungeons, everything")
    press(c.need.TANK)
    -- 1 has its tank (5 = 1/1/3), 3 is ten players with one tank of two: still wants one.
    T.eq(shown(ns), "11,12,13,2,3", "the five-player group with a tank goes")
    press(c.need.HEALER)
    T.eq(shown(ns), "11,12,13,2,3", "and with both: 2 wants both, 3 has one healer of two")
    press(c.need.TANK)
    press(c.need.HEALER)
    press(c.need.DAMAGER)
    T.eq(shown(ns), "1,11,12,13,2,3", "every group still wants damage")
    press(c.need.DAMAGER)
end)

T.test("lfg: forty and twenty player groups count their places by size", function()
    local res = {}
    local tanks = {}
    for i = 1, 3 do tanks[i] = member("T" .. i, "WARRIOR", 60, "TANK") end
    res[1] = { id = 5, activityIDs = { 839 }, age = 1, members = tanks }   -- Molten Core, 40: three tanks is all
    res[2] = { id = 6, activityIDs = { 839 }, age = 2, members = { member("U", "WARRIOR", 60, "TANK"), member("V", "MAGE", 60, "DAMAGER") } }
    local ns = find({ results = res, level = 60 })
    ns.Browse.PickCat(114)
    stub.Key(function() ns.Browse.Search() end)
    frame(5)
    local c = openPanel(ns)
    T.eq(shown(ns), "5,6")
    press(c.need.TANK)
    T.eq(shown(ns), "6", "three tanks of three: no tank wanted")
    T.eq(ns.Filters.Slots(ns.Browse.shown[6]).HEALER, 8)
    T.eq(ns.Filters.SLOTS[20].DAMAGER, 14)
    T.eq(ns.Filters.SLOTS[10].TANK, 2)
end)

T.test("lfg: groups that have a tank or a healer", function()
    local ns = all()
    local c = openPanel(ns)
    press(c.has.TANK)
    T.eq(shown(ns), "1,11,12,13,3", "groups with a tank, and every player alone")
    press(c.has.HEALER)
    T.eq(shown(ns), "1,11,12,13,3", "a tank and a healer")
    press(c.has.TANK)
    T.eq(shown(ns), "1,11,12,13,3", "a healer")
end)

local function pickClasses(menuButton, classes)
    for _, cls in ipairs(classes) do
        press(menuButton)
        local W = DaylightUI.Widgets
        T.truthy(W.menuOwner == menuButton, "its menu opens")
        local i = 1
        while W.MenuRow(i) do
            local r = W.MenuRow(i)
            if r.key == cls then r:GetScript("OnClick")(r, "LeftButton"); break end
            i = i + 1
        end
        W.CloseMenu()
        frame(2)
    end
end

T.test("lfg: groups without these classes, and only with these classes", function()
    local ns = all()
    local c = openPanel(ns)
    pickClasses(c.without, { "HUNTER" })
    T.eq(shown(ns), "11,12,13,2,3", "no group with a hunter")
    T.truthy(c.without.text:GetText():find("Hunter", 1, true), "the button names it: " .. c.without.text:GetText())
    pickClasses(c.without, { "HUNTER" })
    T.eq(shown(ns), "1,11,12,13,2,3", "unpicked: all back")
    pickClasses(c.with, { "WARRIOR", "PALADIN" })
    T.eq(shown(ns), "11,12,13,3", "only the group with a warrior and a paladin")
    T.truthy(c.with.text:GetText():find("2", 1, true), "two classes: " .. c.with.text:GetText())
    -- Every class picked narrows nothing.
    local F = ns.Filters
    for _, cls in ipairs(F.Classes()) do F.state.with[cls] = true end
    F.Changed()
    T.eq(shown(ns), "1,11,12,13,2,3", "all nine picked: no filter")
end)

T.test("lfg: only with a class hides a group whose members can't be read", function()
    local ns = all()
    local F = ns.Filters
    local r = { acts = { 798 }, members = { { class = "WARRIOR" }, { class = nil } }, counts = {} }
    F.state.with = { PRIEST = true }
    T.falsy(F.Keep(r), "a priest it can't see is not there")
    F.state.with = {}
    F.state.without = { PRIEST = true }
    T.truthy(F.Keep(r), "without a priest: kept, nothing seen says otherwise")
    F.state.without = {}
end)

T.test("lfg: players by role", function()
    local ns = all()
    local c = openPanel(ns)
    press(c.roles.TANK)
    press(c.roles.DAMAGER)
    T.eq(shown(ns), "1,12,2,3", "players who can heal; groups untouched")
    press(c.roles.HEALER)
    T.eq(shown(ns), "1,11,12,13,2,3", "none ticked: no filter")
end)

T.test("lfg: players by level range, either end empty", function()
    local ns = all()
    local c = openPanel(ns)
    local function levels(lo, hi)
        c.lo:SetText(lo); c.hi:SetText(hi)
        c.hi:GetScript("OnEnterPressed")(c.hi)
        frame(2)
    end
    levels("15", "")
    T.eq(shown(ns), "1,11,12,2,3", "12 is too low")
    levels("", "16")
    T.eq(shown(ns), "1,11,13,2,3", "20 is too high")
    levels("15", "16")
    T.eq(shown(ns), "1,11,2,3", "both ends, inclusive")
    levels("30", "16")
    T.eq(ns.Filters.state.levels.min, 16, "a low end above the high one comes down to it")
    T.eq(c.lo:GetText(), "16", "and the box shows it")
    levels("", "")
    T.eq(shown(ns), "1,11,12,13,2,3")
end)

-- 30 typed in "from", 16 in "to", then a click elsewhere: no Enter. As the game's own
-- level boxes (LevelRangeFrameMixin:FixLevelRange) and LFG Forever (on Search, on
-- restore, on apply), the low end comes down to the high one.
T.test("lfg: a low level above the high one is fixed when the box loses focus, on a set and after a reload", function()
    local ns = all()
    local c = openPanel(ns)
    local function typed(box, text)
        box:SetText(text)
        box:GetScript("OnTextChanged")(box, true)
    end
    typed(c.lo, "30")
    typed(c.hi, "16")
    T.eq(ns.Filters.state.levels.min, 30, "while typing it isn't touched")
    c.hi:GetScript("OnEditFocusLost")(c.hi)
    frame(2)
    T.eq(ns.Filters.state.levels.min, 16, "lowered once the box lets go")
    T.eq(c.lo:GetText(), "16", "and the box shows it")
    T.eq(shown(ns), "1,2,3", "nobody between 16 and 16 here, but the range is real")
    -- A set saved by hand with the ends the wrong way round.
    ns.Filters.Sets()
    table.insert(DaylightUI.DB.Root().lfg.sets, { name = "Odd", filters = { levels = { min = 40, max = 20 } } })
    T.truthy(ns.Filters.ApplySet("Odd"))
    T.eq(ns.Filters.state.levels.min, 20, "a set is fixed as it's applied")
    T.eq(ns.Filters.state.levels.max, 20)
    -- The character's saved filters, the same.
    ns.Filters.CharTable().filters = { levels = { min = 50, max = 12 } }
    ns.Filters.Load()
    T.eq(ns.Filters.state.levels.min, 12, "fixed on load")
    -- No high end: nothing to fix.
    ns.Filters.Apply({ levels = { min = 30, max = 0 } })
    T.eq(ns.Filters.state.levels.min, 30)
end)

T.test("lfg: players by class, All and None", function()
    local ns = all()
    local c = openPanel(ns)
    T.truthy(c.classes.text:GetText():find("9", 1, true), "All 9: " .. c.classes.text:GetText())
    press(c.classes)
    local W = DaylightUI.Widgets
    local function rowKey(key)
        local i = 1
        while W.MenuRow(i) do
            if W.MenuRow(i).key == key then return W.MenuRow(i) end
            i = i + 1
        end
    end
    T.truthy(rowKey("all") and rowKey("none"), "All and None first")
    local none = rowKey("none")
    none:GetScript("OnClick")(none, "LeftButton")
    frame(2)
    T.eq(shown(ns), "1,11,12,13,2,3", "none ticked shows everyone")
    local priest = rowKey("PRIEST")
    priest:GetScript("OnClick")(priest, "LeftButton")
    frame(2)
    T.eq(shown(ns), "1,12,2,3", "priests alone")
    local all_ = rowKey("all")
    all_:GetScript("OnClick")(all_, "LeftButton")
    W.CloseMenu()
    frame(2)
    T.eq(shown(ns), "1,11,12,13,2,3")
end)

T.test("lfg: playstyle narrows groups and players both", function()
    local ns = all()
    local c = openPanel(ns)
    for _, id in ipairs({ 1, 2, 3, 4 }) do T.truthy(c.styles[id].active, "every playstyle lit at first") end
    press(c.styles[3])
    press(c.styles[4])
    -- 2 is Competitive, 12 Carry Offered; 13 and 4 have none and stay.
    T.eq(shown(ns), "1,11,13,3", "learning and relaxed, and those with none")
    press(c.styles[1])
    press(c.styles[2])
    T.eq(shown(ns), "1,11,12,13,2,3", "none ticked: no filter")
end)

-- Not reachable today (Data.Result reads the counts plain), but a secret counts table
-- must never be indexed: the rule lets the group through, as LFG Forever's does.
T.test("lfg: a group whose role counts read secret passes the role filters", function()
    local ns = all()
    local F = ns.Filters
    local s = F.Defaults()
    s.need.TANK, s.has.HEALER = true, true
    local r = { id = 9, acts = { 798 }, counts = stub.Secret({ TANK = 1, HEALER = 0, DAMAGER = 1 }), members = {} }
    local ok, kept = pcall(F.Keep, r, s)
    T.truthy(ok, tostring(kept))
    T.truthy(kept, "let through")
end)

T.test("lfg: a filtered-out group that changes does not come back", function()
    local ns = all()
    local c = openPanel(ns)
    press(c.has.TANK)
    T.eq(shown(ns), "1,11,12,13,3")
    LW.Update(2, { comment = "still no tank" })
    frame(5)
    T.eq(shown(ns), "1,11,12,13,3", "still hidden after its update")
    LW.Update(2, { members = { member("Ash", "MAGE", 16, "DAMAGER"), member("Kor", "WARRIOR", 16, "TANK") } })
    frame(5)
    T.eq(shown(ns), "1,11,12,13,2,3", "it comes back once it has a tank")
end)

T.test("lfg: filters narrow at once, no new search", function()
    local ns = all()
    local before = #LW.Calls("Search")
    local c = openPanel(ns)
    press(c.need.TANK)
    press(c.roles.HEALER)
    press(c.styles[1])
    pickClasses(c.without, { "MAGE" })
    T.eq(#LW.Calls("Search"), before, "no search for any of them")
end)

T.test("lfg: your own listing passes every filter", function()
    local ns = all()
    local F = ns.Filters
    F.state.has.TANK = true
    F.state.without.SHAMAN = true
    F.state.styles[1] = false
    T.truthy(F.Keep({ mine = true, solo = false, members = { { class = "SHAMAN" } }, counts = { TANK = 0 }, styleID = 1 }))
    F.Reset()
end)

T.test("lfg: a filter read in a boss fight lets the listing through", function()
    local ns = all()
    local F = ns.Filters
    local s = stub.Secret
    F.state.has.TANK = true
    T.truthy(F.Keep({ solo = false, acts = { 798 }, counts = { TANK = s(0) }, members = {} }), "a secret count is skipped")
    F.state.has.TANK = false
    F.state.roles.TANK, F.state.roles.DAMAGER = false, false
    T.truthy(F.Keep({ solo = true, roles = nil, leader = {} }), "unread roles pass")
    F.state.levels = { min = 30, max = 0 }
    T.truthy(F.Keep({ solo = true, leader = { level = s(12) } }), "a secret level passes")
    F.Reset()
end)

-- Task 11: activities, favorites, what is remembered (LFG Forever core/filterpanel_search.lua)

local function menuRows()
    local out = {}
    for i = 1, 20 do
        local r = DaylightUI.Widgets.MenuRow(i)
        if r and r:IsShown() then out[#out + 1] = r end
    end
    return out
end

local function menuRow(words)
    for _, r in ipairs(menuRows()) do
        local t = r.text:GetText() or ""
        if string.find(t, words, 1, true) then return r end
    end
end

local function openActs(ns)
    local W = DaylightUI.Widgets
    if W.menuOwner ~= ns.Browse.page.act then press(ns.Browse.page.act) end
    return W.menuOwner == ns.Browse.page.act
end

local function closeMenu() DaylightUI.Widgets.CloseMenu(); frame(5) end

local function click(r) r:GetScript("OnClick")(r, "LeftButton"); frame(5) end

T.test("lfg: several activities can be ticked and the button reads N activities", function()
    local ns = find({ results = world(), level = 15 })
    local B = ns.Browse
    local before = #LW.Calls("Search")
    T.truthy(openActs(ns), "the activity button opens its menu")
    local rfc, wc = menuRow("Ragefire Chasm"), menuRow("Wailing Caverns")
    T.truthy(rfc and wc, "both dungeons listed")
    T.truthy(string.find(rfc.text:GetText(), "(13 - 18)", 1, true), "with the suggested levels, as the game's Listing tab words them")
    click(rfc)
    T.eq(DaylightUI.Widgets.menuOwner, B.page.act, "a tick keeps the menu open")
    click(menuRow("Wailing Caverns"))
    T.eq(B.page.act.text:GetText(), "2 activities")
    T.eq(shown(ns), "1,11,12,13,2", "both ticked dungeons' groups and players show")
    click(menuRow("Ragefire Chasm"))
    T.eq(B.page.act.text:GetText(), "Wailing Caverns", "one left: its name")
    T.eq(shown(ns), "13,2", "Ragefire Chasm's narrowed away")
    -- The group's row: some ticked, so it unticks them all; none, so it ticks them all.
    local group = menuRow("Dungeons")
    T.truthy(group, "the group's row")
    click(group)
    T.eq(B.page.act.text:GetText(), "All activities", "the group's row unticks them all")
    click(menuRow("Dungeons"))
    T.eq(B.page.act.text:GetText(), string.format("%d activities", #ns.Data.Filtered(2)), "and ticks every one again")
    T.eq(#LW.Calls("Search"), before, "ticking never searches")
    closeMenu()
    stub.Key(function() B.page.refresh:GetScript("OnClick")(B.page.refresh) end)
    frame(20)
    local s = LW.Calls("Search")
    T.eq(#s[#s][2], #ns.Data.Filtered(2), "Refresh searches the ticked activities")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Listed for Ragefire Chasm, the list narrowed to it; then Wailing Caverns ticked.
-- Refresh and the Search key send the ticked activities (LFG Forever sends the ticked
-- ids whenever any are ticked), never the listing's.
T.test("lfg: Refresh and the Search key send the ticked activities while narrowed to your listing", function()
    local ns = find({ results = world(), level = 15 })
    local B = ns.Browse
    B.Listed({ 798 })
    frame(20)
    T.eq(table.concat(B.narrow or {}, ","), "798", "narrowed to the listing")
    openActs(ns)
    click(menuRow("Wailing Caverns"))
    closeMenu()
    T.truthy(B.stale, "a tick the last search didn't ask for lights Refresh")
    press(B.page.refresh)
    local s = LW.Calls("Search")
    T.eq(table.concat(s[#s][2], ","), "799", "Refresh asks for the ticked one")
    frame(20)
    T.eq(shown(ns), "13,2", "and its groups show")
    -- The Search key, the same (a new listing's search starts with nothing ticked).
    B.Listed({ 798 })
    frame(20)
    T.eq(B.page.act.text:GetText(), "Ragefire Chasm", "narrowed again")
    openActs(ns)
    click(menuRow("Wailing Caverns"))
    closeMenu()
    local b = _G[ns.Window.SEARCH_KEY]
    stub.Key(function() b:GetScript("OnClick")(b, "LeftButton", true) end)
    s = LW.Calls("Search")
    T.eq(table.concat(s[#s][2], ","), "799", "the Search key too")
    frame(20)
    -- Nothing ticked: Refresh keeps to the listing's activities.
    B.Listed({ 798 })
    frame(20)
    press(B.page.refresh)
    s = LW.Calls("Search")
    T.eq(table.concat(s[#s][2], ","), "798", "the listing's while nothing is ticked")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a star marks a favorite and favorites list first", function()
    local ns = all()
    openActs(ns)
    local first = menuRows()[2]
    T.truthy(string.find(first.text:GetText(), "Wailing Caverns", 1, true), "by level at first: Wailing Caverns (12) before Ragefire Chasm (13)")
    local rfc = menuRow("Ragefire Chasm")
    T.truthy(rfc.lfgStar, "a star on a dungeon's row")
    T.falsy(rfc.lfgStar:IsShown(), "hidden until the row is hovered")
    rfc:GetScript("OnEnter")(rfc)
    T.truthy(rfc.lfgStar:IsShown(), "shown on hover")
    click(rfc.lfgStar)
    T.truthy(DaylightUI.DB.Character().lfg.favorites[798], "saved for this character")
    T.truthy(rfc.lfgStar:IsShown(), "a favorite's star stays")
    T.truthy(string.find(menuRows()[2].text:GetText(), "Wailing Caverns", 1, true), "rows stay put while the menu is open")
    closeMenu()
    openActs(ns)
    T.truthy(string.find(menuRows()[2].text:GetText(), "Ragefire Chasm", 1, true), "the favorite lists first next time")
    T.falsy(ns.Browse.Ticked(798), "starring is not ticking")
    closeMenu()
    -- A favorite out of the player's level stays offered (the server still lists it).
    DaylightUI.DB.Character().lfg.favorites[801] = true
    openActs(ns)
    T.truthy(menuRow("Upper Blackrock Spire"), "a level 55 favorite at level 15")
    closeMenu()
    -- No stars outside dungeons and raids.
    stub.Key(function() ns.Browse.PickCat(116) end)
    frame(20)
    openActs(ns)
    local zone = menuRow("The Barrens")
    T.truthy(zone, "the zone listed")
    zone:GetScript("OnEnter")(zone)
    T.falsy(zone.lfgStar and zone.lfgStar:IsShown(), "no star on a zone")
    closeMenu()
end)

local function reload(spec, name)
    DaylightUI.DB.OnLogout()
    local saved = DaylightUIDB
    local before = LW.world(spec or { results = world(), level = 15 })
    stub.Load({ before = function() before(); _G.DaylightUIDB = saved
        stub.playerName = name or "Tester"
        stub.PLAYER_GUID = name and "Player-1-0000OTHER" or "Player-1-0000TEST"
    end })
    local ns = stub.lfg
    LW.Toggle(1)
    frame(20)
    stub.Key(function() ns.Window.ShowTab("find", true) end)
    frame(20)
    return ns
end

T.test("lfg: the category, the ticked activities and the filters come back after a reload, per character", function()
    local ns = all()
    openActs(ns)
    click(menuRow("Wailing Caverns"))
    closeMenu()
    local c = openPanel(ns)
    press(c.need.TANK)
    ns = reload()
    T.eq(ns.Browse.cat, 2, "the category")
    T.eq(ns.Browse.page.act.text:GetText(), "Wailing Caverns", "the ticked activity")
    T.truthy(ns.Filters.state.need.TANK, "the filters")
    T.eq(words(ns.Browse.page.filters), "Filters 1")
    local s = LW.Calls("Search")
    T.eq(table.concat(s[#s][2], ","), "799", "the first search asks for the ticked activity")
    ns = reload(nil, "Another")
    T.eq(ns.Browse.page.act.text:GetText(), "All activities", "another character has its own")
    T.falsy(ns.Filters.state.need.TANK)
    stub.playerName, stub.PLAYER_GUID = "Tester", "Player-1-0000TEST"
end)

T.test("lfg: an activity no longer offered is unticked with one chat line", function()
    local ns = find({ results = world(), level = 15 })
    openActs(ns)
    click(menuRow("Ragefire Chasm"))
    click(menuRow("Wailing Caverns"))
    closeMenu()
    stub.chat = {}
    LW.state.level = 26   -- past both dungeons' suggested levels
    stub.FireEvent("LFG_LIST_AVAILABILITY_UPDATE")
    frame(20)
    T.eq(ns.Browse.page.act.text:GetText(), "All activities", "both unticked")
    local lines = 0
    for _, m in ipairs(stub.chat) do if string.find(m, "no longer offered", 1, true) then lines = lines + 1 end end
    T.eq(lines, 1, "one line")
    T.truthy(stub.ChatContains("Ragefire Chasm and Wailing Caverns are no longer offered at your level"), stub.chat[1])
    -- After a reload too: a saved tick past the player's level.
    openActs(ns)
    click(menuRow("Scarlet Monastery"))
    closeMenu()
    stub.chat = {}
    ns = reload({ results = world(), level = 55 })
    T.eq(ns.Browse.page.act.text:GetText(), "All activities")
    T.truthy(stub.ChatContains("Scarlet Monastery is no longer offered at your level and was unselected"), stub.chat[1])
end)

-- Task 12: saved sets, Reset, languages, Role Check, the Search key, whisper additions
-- (LFG Forever core/filterpanel.lua, filterpanel_miscellaneous.lua, main.lua)

local function answer(name, fn)
    local W = DaylightUI.Widgets
    local was = W.Prompt
    local asked = {}
    W.Prompt = function(text, initial, onAccept) asked[#asked + 1] = text; if #asked == 1 then onAccept(name) end end
    local ok, err = pcall(fn)
    W.Prompt = was
    if not ok then error(err, 0) end
    return asked
end

T.test("lfg: Save names a set in Daylight UI's own box, 20 letters at most, 20 sets at most, for the whole account", function()
    local ns = all()
    local c = openPanel(ns)
    local F = ns.Filters
    press(c.need.TANK)
    local asked = answer("Tanks", function() c.save:GetScript("OnClick")(c.save, "LeftButton") end)
    T.eq(#asked, 1, "one box")
    T.eq(#F.Sets(), 1)
    T.eq(F.Sets()[1].name, "Tanks")
    T.truthy(stub.ChatContains('set "Tanks" saved'), "a chat line")
    T.truthy(DaylightUI.DB.Root().lfg.sets, "kept for the account")
    -- Too long: asked again with the reason.
    asked = answer(string.rep("a", 21), function() c.save:GetScript("OnClick")(c.save, "LeftButton") end)
    T.eq(#asked, 2, "asked again")
    T.truthy(string.find(asked[2], "20", 1, true), "saying how long it may be")
    T.eq(#F.Sets(), 1, "nothing saved")
    for i = 2, F.SETS do T.eq(F.SaveSet("Set " .. i), "saved") end
    T.eq(F.NameProblem("One more"), "full", "twenty at most")
    T.isnil(F.NameProblem("Tanks"), "an existing name can be overwritten")
    -- Another character sees them.
    DaylightUI.DB.OnLogout()
    local saved = DaylightUIDB
    local before = LW.world({ results = world(), level = 15 })
    stub.Load({ before = function() before(); _G.DaylightUIDB = saved; stub.playerName = "Another"; stub.PLAYER_GUID = "Player-1-0000OTHER" end })
    T.eq(#stub.lfg.Filters.Sets(), F.SETS, "on every character")
    stub.playerName, stub.PLAYER_GUID = "Tester", "Player-1-0000TEST"
end)

T.test("lfg: picking a set applies it without searching", function()
    local ns = all()
    local c = openPanel(ns)
    local F = ns.Filters
    press(c.has.HEALER)
    F.SaveSet("Healer")
    F.Reset()
    frame(5)
    T.falsy(F.state.has.HEALER)
    local before = #LW.Calls("Search")
    press(c.saved)
    T.eq(DaylightUI.Widgets.menuOwner, c.saved, "the sets' menu")
    click(menuRow("Healer"))
    T.truthy(F.state.has.HEALER, "applied")
    T.eq(words(ns.Browse.page.filters), "Filters 1")
    T.eq(#LW.Calls("Search"), before, "no search")
end)

-- The x that deletes a set shows on the row under the mouse only (LFG Forever's menu
-- rows hide theirs until hovered), and deletes that row's set.
T.test("lfg: a saved set's x shows on the hovered row and deletes that set", function()
    local ns = all()
    local c = openPanel(ns)
    local F = ns.Filters
    F.SaveSet("First")
    F.SaveSet("Second")
    F.SaveSet("Third")
    press(c.saved)
    local function xOn()
        for _, r in ipairs(menuRows()) do
            for _, child in ipairs({ r:GetChildren() }) do
                if child:IsShown() and child.setName then return r.text:GetText() end
            end
        end
    end
    T.isnil(xOn(), "no x before the mouse is on a row")
    local first = menuRow("First")
    first:GetScript("OnEnter")(first)
    T.eq(xOn(), "First", "on the hovered row")
    local second = menuRow("Second")
    second:GetScript("OnEnter")(second)
    T.eq(xOn(), "Second", "it follows the mouse")
    local x
    for _, child in ipairs({ second:GetChildren() }) do if child.setName then x = child end end
    x:GetScript("OnClick")(x, "LeftButton")
    frame(5)
    local names = {}
    for _, e in ipairs(F.Sets()) do names[#names + 1] = e.name end
    T.eq(table.concat(names, ","), "First,Third", "that set is gone")
    closeMenu()
end)

T.test("lfg: Reset clears every filter and the button reads Filters", function()
    local ns = all()
    local c = openPanel(ns)
    press(c.need.TANK)
    press(c.styles[2])
    c.addAsk:SetText("hi")
    c.addAsk:GetScript("OnTextChanged")(c.addAsk, true)
    T.eq(words(ns.Browse.page.filters), "Filters 2")
    press(c.reset)
    T.eq(words(ns.Browse.page.filters), "Filters")
    T.falsy(ns.Filters.state.need.TANK)
    T.eq(ns.Filters.add.ask, "", "the whisper additions emptied too")
    T.eq(c.addAsk:GetText(), "", "and their box")
    T.eq(shown(ns), "1,11,12,13,2,3", "every listing back")
end)

-- The menu's click is not a key or mouse press the game counts (it blocked a search
-- from the activity menu's click): a pick lights Refresh, as a saved set does, and
-- Refresh searches with it (LFG Forever waits for Search too).
T.test("lfg: a language pick lights Refresh and the next search sends it", function()
    local ns = all({ languages = { "enUS", "deDE", "frFR" }, defaultLanguages = { enUS = true } })
    local c = openPanel(ns)
    local B = ns.Browse
    local s = LW.Calls("Search")
    T.isnil(s[#s][3], "no language sent while only your own is ticked")
    local before = #s
    press(c.lang)
    T.eq(DaylightUI.Widgets.menuOwner, c.lang)
    local de = menuRow("German")
    T.truthy(de, "the game's languages listed")
    local en = menuRow("English")
    T.truthy(en, "your own too")
    -- The hover piece over a locked row says why, and lets clicks through to the row.
    local tip
    for _, child in ipairs({ en:GetChildren() }) do if child:IsShown() and child.name then tip = child end end
    T.truthy(tip, "a locked row has its hover piece")
    T.falsy(tip:IsMouseClickEnabled(), "which never swallows a click")
    click(de)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(#LW.Calls("Search"), before, "no search from the menu's click")
    T.truthy(B.stale, "Refresh lights")
    T.truthy(B.page.refresh.active, "and shows it")
    click(menuRow("French"))
    click(menuRow("French"))
    T.eq(#LW.Calls("Search"), before, "nor from more picks")
    closeMenu()
    press(B.page.refresh)
    s = LW.Calls("Search")
    T.eq(#s, before + 1, "Refresh searches")
    T.truthy(s[#s][3] and s[#s][3].deDE and s[#s][3].enUS, "German with your own language")
    T.falsy(s[#s][3].frFR)
    T.falsy(B.stale, "Refresh is out again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game has no word for a language on some clients: its English name, never its code.
T.test("lfg: a language the game has no word for reads in English, not its code", function()
    local ns = all({ languages = { "enUS", "deDE", "esMX", "zhTW" }, defaultLanguages = { enUS = true } })
    _G.LFG_LIST_LANGUAGE_DEDE = nil
    T.eq(ns.Filters.LanguageName("deDE"), "German")
    T.eq(ns.Filters.LanguageName("esMX"), "Spanish (Latin American)")
    T.eq(ns.Filters.LanguageName("zhTW"), "Chinese (Traditional)")
    _G.LFG_LIST_LANGUAGE_DEDE = "Deutsch"
    T.eq(ns.Filters.LanguageName("deDE"), "Deutsch", "the game's own word first")
    _G.LFG_LIST_LANGUAGE_DEDE = nil
    T.eq(ns.Filters.LanguageName("xxXX"), "xxXX", "a code nobody knows stays as it is")
end)

T.test("lfg: Role Check starts the game's role check for a leader or assistant, rests 2 s, and is off for anyone else", function()
    local ns = all()
    local c = openPanel(ns)
    T.truthy(c.roleCheck.off, "off alone")
    LW.Group(3, false)
    frame(5)
    T.truthy(c.roleCheck.off, "off for a member")
    LW.Group(3, true)
    frame(5)
    T.falsy(c.roleCheck.off, "on for the leader")
    stub.groupCalls = {}
    -- Timers run at once in the fake game: the rest is checked before they run.
    local function hit() stub.Key(function() c.roleCheck:GetScript("OnClick")(c.roleCheck, "LeftButton") end) end
    hit()
    T.eq(stub.groupCalls[1], "InitiateRolePoll()")
    T.truthy(c.roleCheck.off, "resting")
    hit()
    T.eq(#stub.groupCalls, 1, "a second click does nothing")
    T.eq(ns.Panel.REST, 2, "2 s, LFG Forever's rest")
    stub.RunTimers()
    T.falsy(c.roleCheck.off, "back after the rest")
end)

T.test("lfg: the Search key refreshes Find a group when the window is open", function()
    local ns = all()
    local key = ns.Window.SEARCH_KEY
    T.truthy(_G["BINDING_NAME_CLICK " .. key .. ":LeftButton"], "named in the key bindings")
    local xml = io.open("Bindings.xml"):read("*a")
    T.truthy(string.find(xml, 'name="CLICK ' .. key .. ':LeftButton"', 1, true), "a binding that clicks a button")
    local before = #LW.Calls("Search")
    local function hit() local b = _G[key]; stub.Key(function() b:GetScript("OnClick")(b, "LeftButton", true) end) end
    hit()
    frame(20)
    T.eq(#LW.Calls("Search"), before + 1, "searched")
    ns.Window.Close()
    frame(30)
    hit()
    frame(20)
    T.eq(#LW.Calls("Search"), before + 1, "nothing with the window closed")
end)

T.test("lfg: Add to my whispers is added to the next message and forgotten after a reload", function()
    local ns = all()
    local c = openPanel(ns)
    c.addAsk:SetText("I have the key")
    c.addAsk:GetScript("OnTextChanged")(c.addAsk, true)
    local r = ns.Data.Result(1)
    local text = ns.Say.Preview(r)
    T.truthy(string.find(text, ". I have the key", 1, true) or string.find(text, " I have the key", 1, true), text)
    T.truthy(text:sub(-#"I have the key") == "I have the key", "at the end")
    c.addInvite:SetText("lava skip")
    c.addInvite:GetScript("OnTextChanged")(c.addInvite, true)
    T.truthy(string.find(ns.Say.InviteText(ns.Data.Result(11)), "lava skip", 1, true), "the invite whisper too")
    DaylightUI.DB.OnLogout()
    local saved = DaylightUIDB
    local before = LW.world({ results = world(), level = 15 })
    stub.Load({ before = function() before(); _G.DaylightUIDB = saved end })
    T.eq(stub.lfg.Filters.add.ask, "", "gone after a reload")
    T.falsy(string.find(stub.lfg.Say.Preview(stub.lfg.Data.Result(1)), "I have the key", 1, true))
end)

-- Task 13: "Show all levels" without the game's CVar (LFG Forever core/db.lua, the
-- showAllLevelRanges setting, and core/filterpanel_search.lua, LFGF.Activities)

T.test("lfg: show all levels leaves the game's level switch alone, so the game's own search stays untainted", function()
    local ns = find({ results = world(), level = 14 })
    local f = ns.Window.frame
    ns.Window.OptionsMenu(f.gear)
    local row = menuRow(LFG_LIST_IGNORE_SUGGESTED_LEVEL or "Show all levels")
    T.truthy(row, "the gear's switch")
    stub.Key(function() click(row) end)
    closeMenu()
    T.truthy(ns.Window.AllLevels(), "on")
    T.truthy(tContains(ns.Data.Filtered(2), 800), "Scarlet Monastery listed at level 14")
    stub.Key(function() LW.GameBrowseSearch(2) end)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.isnil(LW.state.cvars.disableSuggestedLevelActivityFilter, "the game's CVar never written")
    T.eq(#LW.Calls("GameSearch"), 1, "the game's own search went out")
end)

-- Show all levels for a player from the last release (2.8), where Daylight UI's switch
-- WAS the game's CVar disableSuggestedLevelActivityFilter. Each character keeps what
-- the game's switch says for it, on every profile, whoever logs in first, until the
-- player flips Daylight UI's own switch. Whether the client keeps the CVar per account
-- or per character isn't in the game's source, so the worst case is played: per
-- character, two characters on one profile with different values.
local function lastRelease(cvar, name, saved)
    local before = LW.world({ results = world(), level = 14 })
    stub.Load({ before = function()
        before()
        _G.DaylightUIDB = saved or require("release_check").Copy(require("release_data").saved)
        stub.playerName = name or "Tester"
        stub.PLAYER_GUID = name and ("Player-1-0000" .. string.upper(name)) or "Player-1-0000TEST"
        LW.state.cvars.disableSuggestedLevelActivityFilter = cvar
    end })
    return stub.lfg
end

local function relog(cvar, name)
    DaylightUI.DB.OnLogout()
    return lastRelease(cvar, name, DaylightUIDB)
end

T.test("lfg: show all levels from the last release stays as each character had it", function()
    local ns = lastRelease("1")
    T.truthy(ns.Window.AllLevels(), "on, as the game's switch had it")
    T.truthy(tContains(ns.Data.Filtered(2), 800), "Scarlet Monastery listed at level 14")
    -- A second character on the same profile, its own switch off.
    ns = relog("0", "Other")
    T.falsy(ns.Window.AllLevels(), "off for the character that had it off")
    T.falsy(tContains(ns.Data.Filtered(2), 800))
    ns = relog("1")
    T.truthy(ns.Window.AllLevels(), "and on again for the first")
    -- Another profile picked for this character (a profile switch reloads).
    local p = DaylightUIDB.profileData
    p.Second = require("release_check").Copy(p[DaylightUI.DB.ActiveName()])
    DaylightUI.DB.Character().profile = "Second"
    ns = relog("1")
    T.eq(DaylightUI.DB.ActiveName(), "Second", "on the other profile")
    T.truthy(ns.Window.AllLevels(), "on there too")
    ns = relog("0", "Other")
    T.falsy(ns.Window.AllLevels(), "and off for the other character")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.playerName, stub.PLAYER_GUID = "Tester", "Player-1-0000TEST"
end)

-- The game's own window can flip its switch (the swap icon, or the game opening its
-- search with every level): Daylight UI's follows it, as it did in 2.8, until the
-- player flips Daylight UI's own. Ticks clear and Refresh lights, as for a flip of ours.
T.test("lfg: show all levels follows the game's own switch until the player flips Daylight UI's", function()
    local ns = find({ results = world(), level = 14 })
    local B = ns.Browse
    T.falsy(ns.Window.AllLevels(), "a new player: off, like the game's")
    LW.AsGame(function() SetCVar("disableSuggestedLevelActivityFilter", "1") end)
    frame(2)
    T.truthy(ns.Window.AllLevels(), "the game's switch turned on: so is Daylight UI's")
    T.truthy(tContains(ns.Data.Filtered(2), 800), "Scarlet Monastery listed")
    T.truthy(B.stale, "Refresh lights")
    -- Flipped in Daylight UI's own menu: from now on it's Daylight UI's.
    ns.Window.SetAllLevels(false)
    T.falsy(ns.Window.AllLevels())
    LW.AsGame(function() SetCVar("disableSuggestedLevelActivityFilter", "0") end)
    LW.AsGame(function() SetCVar("disableSuggestedLevelActivityFilter", "1") end)
    frame(2)
    T.falsy(ns.Window.AllLevels(), "the player's own pick stays")
    T.eq(DaylightUI.DB.Active().modules.GroupFinder.allLevels, false, "kept in the profile")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("filters on a controller: the D-pad can reach a saved set's delete X", function()
    local ns = load()
    require("padhand").On()
    openPanel(ns)
    ns.Filters.SaveSet("First")
    ns.Panel.Paint()
    ns.Panel.SetsMenu(ns.Panel.ctl.saved)
    stub.RunTimers()
    local row = DaylightUI.Widgets.MenuRow(1)
    row:GetScript("OnEnter")(row)
    local x
    for _, c in ipairs({ row:GetChildren() }) do if c.setName == "First" then x = c end end
    T.truthy(x and x:IsShown(), "the X is on the row")
    T.falsy(x.smartNavigationIgnored, "and not skipped like a window's X, which B already presses")
end)

-- The kit marks every X to be skipped, whatever the mode, so this one has to be
-- kept even when it's made before the controller is turned on.
T.test("filters on a controller: a delete X made with the mouse is a stop too", function()
    local ns = load()
    require("padhand").On()
    _G.InputUtil = { IsGamepadUIEnabled = function() return false end }
    openPanel(ns)
    ns.Filters.SaveSet("First")
    ns.Panel.Paint()
    ns.Panel.SetsMenu(ns.Panel.ctl.saved)
    stub.RunTimers()
    local row = DaylightUI.Widgets.MenuRow(1)
    row:GetScript("OnEnter")(row)
    local x
    for _, c in ipairs({ row:GetChildren() }) do if c.setName == "First" then x = c end end
    T.truthy(x, "the X is on the row")
    T.falsy(x.smartNavigationIgnored)
end)
