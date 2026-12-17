local stub = require("stub")
local LW = require("legacyworld")

-- The Legacy window.

local function load(spec)
    stub.Load({ before = LW.world(spec) })
    return stub.legacy
end

-- A frame of the world: timers, the follower's look, the moves.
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

local function open(ns, how)
    if how == "challenges" then LW.Challenges() else LW.Toggle() end
    frame(20)
    return ns.Window.frame
end

local function tab(ns, id)
    stub.Key(function() ns.Window.ShowTab(id) end)
    frame(20)
end

local function plain(text) return ((text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function clean()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end

local function shownOf(stack, kind)
    local out = {}
    for _, b in ipairs(stack.used) do
        if b:IsShown() and (not kind or (b.spec and b.spec.kind == kind) or (kind == "ch" and b.ch)) then out[#out + 1] = b end
    end
    return out
end

-- ---------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------

T.test("legacy: on by default, built at login, the game's addon never loaded by us", function()
    local ns = load()
    T.eq(DaylightUI.legacyOwnWindow, true)
    T.truthy(ns.Window.frame, "built")
    T.eq(#LW.Calls("LoadLegacy"), 0, "the game loads its own window when it's opened")
    clean()
end)

-- Pages are made the first time they're shown, not at login: a player who never opens
-- the window never pays for them.
T.test("legacy: pages are built on first show; events before that do nothing; first open in a fight works", function()
    local ns = load()
    local f = ns.Window.frame
    for _, id in ipairs(ns.Window.PAGES) do T.isnil(f.pages[id], id .. " not built at login") end
    for _, e in ipairs({ "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED", "CRITERIA_UPDATE",
        "ACHIEVEMENT_EARNED", "TRAIT_CONFIG_UPDATED", "CONFIG_COMMIT_FAILED", "ACHIEVEMENT_SEARCH_UPDATED" }) do
        stub.FireEvent(e)
    end
    frame(5)
    for _, id in ipairs(ns.Window.PAGES) do T.isnil(f.pages[id], id .. " still not built") end
    -- The game's window parks only out of a fight, so it loads first, as after any earlier open.
    LW.Load()
    frame(5)
    T.isnil(f.pages.progress, "loading the game's window builds nothing")
    stub.EnterCombat()
    open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "opens in a fight")
    T.truthy(f.pages.progress and f.pages.progress:IsShown(), "Progress built on open")
    T.isnil(f.pages.challenges, "other tabs wait for their click")
    T.eq(ns.Progress.page.medal.num:GetText(), "16")
    tab(ns, "trees")
    T.truthy(f.pages.trees and f.pages.trees:IsShown(), "Trees built on its tab")
    stub.LeaveCombat()
    clean()
end)

T.test("legacy: switched off, the game's window stays the game's", function()
    local ns = load({ enabled = false })
    T.isnil(ns.Window.frame, "nothing built")
    LW.Toggle()
    frame(5)
    T.eq(LegacySystemFrame:GetParent(), UIParent, "not parked")
    T.truthy(LegacySystemFrame:IsVisible())
end)

T.test("legacy: the Legacy button opens ours in the game's place, on Progress, with points in the header", function()
    local ns = load()
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "ours open")
    T.eq(LegacySystemFrame:GetParent(), DaylightUI.Win.Followers.aside, "parked as it loaded")
    T.isnil(stub.ClipAncestor(LegacySystemFrame), "never under a clipping frame")
    T.eq(LegacySystemFrame:IsVisible(), true)
    frame(40)
    local p, rel, _, x, y = f:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, UIParent); T.eq(x, 16 / f:GetScale()); T.eq(y, -116 / f:GetScale())
    T.eq(f.tab, "progress")
    T.eq(#f.tabs, 3)
    T.eq(f.title:GetText(), "Legacy")
    T.eq(plain(f.sub:GetText()), "16 Legacy Points  ·  3 to spend")
    clean()
end)

T.test("legacy: the achievement key opens ours on Challenges; again closes it", function()
    local ns = load()
    local f = open(ns, "challenges")
    T.eq(f.tab, "challenges")
    LW.Challenges()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "closed with the game's")
    clean()
end)

T.test("legacy: our X closes the game's window too", function()
    local ns = load()
    local f = open(ns)
    f.onClose()
    frame(20)
    T.falsy(LegacySystemFrame:IsShown())
    T.falsy(DaylightUI.Win.IsOpen(f))
    clean()
end)

-- ---------------------------------------------------------------------
-- Progress
-- ---------------------------------------------------------------------

T.test("legacy progress: the ring, the next reward, the cards and the bar", function()
    local ns = load()
    open(ns)
    local page = ns.Progress.page
    T.eq(page.medal.num:GetText(), "16")
    T.eq(plain(page.next:GetText()), "Next: Spectral Bear Cub at 25, 9 to go")
    local cards = {}
    for _, b in ipairs(page.cards) do if b:IsShown() then cards[#cards + 1] = b end end
    T.eq(#cards, 4)
    T.eq(cards[1].name:GetText(), "Holstered Replica Ironforge Air Rifle")
    T.eq(cards[1].kind:GetText(), "Toy")
    T.eq(cards[2].kind:GetText(), "Pet")
    T.eq(cards[3].kind:GetText(), "Tabard")
    T.eq(cards[4].kind:GetText(), "Mount")
    T.eq(cards[1].state:GetText(), "Earned")
    T.eq(plain(cards[2].state:GetText()), "9 more")
    T.truthy(cards[1].lit:IsShown(), "an earned card's accent line")
    T.falsy(cards[2].lit:IsShown())
    -- Past the first card by 1 of 10 points toward the second.
    local v = page.bar:GetValue()
    T.truthy(v > 0.12 and v < 0.2, tostring(v))
    T.near(page.medal.at, 0.1, 0.001)
    clean()
end)

T.test("legacy progress: points arriving count up, the ring and bar glide, a reached reward shines", function()
    local ns = load()
    open(ns)
    local page = ns.Progress.page
    local before = page.bar:GetValue()
    LW.Earn(10)
    frame(2)
    local mid = tonumber(page.medal.num:GetText())
    T.truthy(mid and mid >= 16 and mid <= 26, tostring(mid))
    frame(30)
    T.eq(page.medal.num:GetText(), "26")
    T.truthy(page.bar:GetValue() > before)
    T.eq(page.cards[2].state:GetText(), "Earned")
    T.eq(plain(ns.Window.frame.sub:GetText()), "26 Legacy Points  ·  13 to spend")
    clean()
end)

T.test("legacy progress: more than four rewards glide sideways on the wheel", function()
    local levels = LW.Levels()
    levels[5] = { level = 70, rewards = { { itemID = 504, name = "Spectral Crown", icon = 1005, rewardType = 1 } } }
    levels[6] = { level = 85, rewards = { { itemID = 505, name = "Spectral Throne", icon = 1006, rewardType = 1 } } }
    local ns = load({ levels = levels })
    open(ns)
    local P = ns.Progress
    T.eq(P.off, 0, "the next reward (the second) shows with the one before it")
    P.Wheel(-1)
    frame(20)
    T.eq(P.off, 1)
    P.Wheel(-5)
    frame(20)
    T.eq(P.off, 2, "never past the last four")
    clean()
end)

-- A tooltip that keeps its lines (the fake game has none of its own).
local function fakeTip()
    local tip = CreateFrame("Frame", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    function tip:SetOwner(o) self.__owner, self.__lines = o, {} end
    function tip:IsOwned(o) return self.__owner == o end
    function tip:SetItemByID(id) self.__item = id end
    function tip:AddLine(t) self.__lines[#self.__lines + 1] = plain(tostring(t)) end
    function tip:AddDoubleLine(l) self.__lines[#self.__lines + 1] = plain(tostring(l)) end
    return tip
end

T.test("legacy progress: hover shows the item's own tooltip and how far", function()
    local ns = load()
    fakeTip()
    open(ns)
    local card = ns.Progress.page.cards[2]
    card:GetScript("OnEnter")(card)
    T.eq(GameTooltip.__item, 502, "the game's item tooltip")
    local text = table.concat(GameTooltip.__lines, " | ")
    T.truthy(text:find("Legacy reward at 25", 1, true), text)
    T.truthy(text:find("9 more Legacy Points", 1, true), text)
    _G.GameTooltip = nil
    clean()
end)

-- ---------------------------------------------------------------------
-- Challenges
-- ---------------------------------------------------------------------

T.test("legacy challenges: opens on your class's category, done ones first, points and dates", function()
    local ns = load()
    stub.SetUnits({ player = { class = "MAGE" } })
    local f = open(ns, "challenges")
    local C = ns.Challenges
    T.eq(C.cat, 11, "the game's default for a Mage")
    local rows = shownOf(C.page.list, "ch")
    T.eq(#rows, 3)
    T.eq(rows[1].ch.name, "Arcane Initiate")
    T.eq(plain(rows[1].points:GetText()), "+2")
    T.truthy(rows[1].date:GetText() ~= "", "a done one's date")
    T.falsy(rows[2].ch.done)
    T.falsy(C.list[3].done, "earned by another character counts as not done")
    T.truthy(plain(C.page.sumValue:GetText()):find("16 / 140", 1, true), plain(C.page.sumValue:GetText()))
    clean()
end)

T.test("legacy challenges: the filter chips say Incomplete and Completed, not Not yet and Done", function()
    local ns = load()
    local C = ns.Challenges
    T.eq(C.FILTER_WORD.todo, "Incomplete")
    T.eq(C.FILTER_WORD.done, "Completed")
    T.truthy(C.FILTER_WORD.todo ~= DaylightUI.L["Not yet"], "its own words")
    T.truthy(C.FILTER_WORD.done ~= DaylightUI.L["Done"], "its own words")
end)

-- Matches the game's GetChallengeIndices. "Not yet" skips the done range, which
-- also holds ones earned by other characters. "Done" keeps only your own.
T.test("legacy challenges: the chips filter the game's way", function()
    local ns = load()
    local f = open(ns, "challenges")
    local C = ns.Challenges
    C.Pick(11)
    C.Filter("todo")
    frame(2)
    local names = {}
    for _, c in ipairs(C.list) do names[#names + 1] = c.name end
    T.eq(table.concat(names, ", "), "Portal Master")
    C.Filter("done")
    frame(2)
    names = {}
    for _, c in ipairs(C.list) do names[#names + 1] = c.name end
    T.eq(table.concat(names, ", "), "Arcane Initiate")
    clean()
end)

T.test("legacy challenges: a click opens its steps; the track switch tracks it", function()
    local ns = load()
    open(ns, "challenges")
    local C = ns.Challenges
    C.Pick(11)
    frame(2)
    local function portal()
        for _, b in ipairs(shownOf(C.page.list, "ch")) do if b.ch.name == "Portal Master" then return b end end
    end
    local row = portal()
    row:GetScript("OnClick")(row)
    frame(10)
    row = portal()
    T.truthy(row.more:IsShown(), "opened")
    T.truthy(row:GetHeight() > C.ROW, "taller when open")
    T.eq(row.steps[1].text:GetText(), "Stormwind")
    T.truthy(row.track:IsShown())
    row.track:GetScript("OnClick")(row.track)
    T.eq(#LW.Calls("StartTracking"), 1)
    clean()
end)

T.test("legacy challenges: a row with nothing more to show does not open", function()
    local ns = load()
    LW.state.untrackable = { [1103] = true }   -- no track switch to show either
    open(ns, "challenges")
    local C = ns.Challenges
    C.Pick(11)
    frame(2)
    local function row(name)
        for _, b in ipairs(shownOf(C.page.list, "ch")) do if b.ch.name == name then return b end end
    end
    local plain = row("Ice Is Nice")
    T.falsy(plain.expandable, "no steps, nothing to track, one line: nothing to open")
    plain:GetScript("OnClick")(plain)
    T.isnil(C.opened, "a click opens nothing")
    T.truthy(row("Portal Master").expandable, "steps: it opens")
    clean()
end)

T.test("legacy challenges: one the game can't track has no track switch", function()
    local ns = load()
    LW.state.untrackable = { [1102] = true }
    open(ns, "challenges")
    local C = ns.Challenges
    C.Pick(11)
    frame(2)
    local function portal()
        for _, b in ipairs(shownOf(C.page.list, "ch")) do if b.ch.name == "Portal Master" then return b end end
    end
    local row = portal()
    row:GetScript("OnClick")(row)
    frame(10)
    row = portal()
    T.truthy(row.more:IsShown(), "opened")
    T.falsy(row.track:IsShown(), "no switch that can only say it can't be tracked")
    T.falsy(row.trackText:IsShown())
    clean()
end)

T.test("legacy challenges: the search is the client's, answered a frame later", function()
    local ns = load()
    open(ns, "challenges")
    local C = ns.Challenges
    C.page.search:SetText("tanaris")
    stub.Key(function() C.page.search:GetScript("OnTextChanged")(C.page.search, true) end)
    frame(3)
    T.eq(C.cat, 20, "the category holding it")
    T.eq(#C.list, 1)
    T.eq(C.list[1].name, "Explore Tanaris")
    clean()
end)

T.test("legacy challenges: a newly earned one marks its category and the tab until looked at", function()
    local ns = load()
    local f = open(ns)
    LW.Complete(2002)
    frame(3)
    T.truthy(plain(f.tabs[2].text:GetText()):find("Challenges 1", 1, true), plain(f.tabs[2].text:GetText()))
    tab(ns, "challenges")
    ns.Challenges.Pick(20)
    frame(3)
    T.eq(plain(f.tabs[2].text:GetText()), "Challenges")
    clean()
end)

-- Seen in game: the Legacy button kept its new mark for good. The game marks any
-- achievement earned as an unread challenge, in its own category, and only opening
-- that category clears it, but one the list doesn't show can't be opened.
T.test("legacy challenges: an unread one in a category the list doesn't show is cleared on Challenges", function()
    local ns = load()
    LegacyChallengesUnviewed[9001] = 777
    local f = open(ns, "challenges")
    T.falsy(LegacyChallengeViewedUtil.HasAnyUnviewedChallenges(), "the game's mark is gone once Challenges opens")
    T.eq(plain(f.tabs[2].text:GetText()), "Challenges")
    clean()
end)

T.test("legacy challenges: a tracked challenge's click opens ours on it", function()
    local ns = load()
    local f = open(ns)
    LW.Show(1201)
    frame(20)
    T.eq(f.tab, "challenges")
    T.eq(ns.Challenges.cat, 12)
    T.eq(ns.Challenges.opened, 1201)
    clean()
end)

-- A challenge alert's click with the window closed: the game opens its parked window
-- and selects the challenge in its own category list, which it builds only when its
-- page really shows. Under a hidden parent it never did, and the game errored.
T.test("legacy challenges: an alert's click with the window closed opens ours on it, no game error", function()
    local ns = load()
    LW.Load()
    frame(20)
    LW.Show(1201)
    frame(20)
    T.eq(#LW.Calls("SelectChallenge"), 1, "the game's own page found the challenge")
    T.eq(ns.Window.frame.tab, "challenges")
    T.eq(ns.Challenges.opened, 1201)
    clean()
end)

-- ---------------------------------------------------------------------
-- Legacy trees
-- ---------------------------------------------------------------------

local function tileOf(ns, id)
    for _, b in ipairs(ns.Trees.page.box.tiles) do if b:IsShown() and b.node and b.node.id == id then return b end end
end

T.test("legacy trees: three trees, spent and to spend; the tree on the spellbook's tiles", function()
    local ns = load()
    open(ns)
    tab(ns, "trees")
    local page = ns.Trees.page
    local lines = {}
    for _, b in ipairs(page.list.used) do if b:IsShown() and b.lineSpec then lines[#lines + 1] = b.name:GetText() .. " " .. plain(b.sub:GetText()) end end
    T.eq(table.concat(lines, " | "), "Professions 2 spent | Adventure 1 spent | Progression 0 spent")
    T.eq(page.left:GetText(), "3")
    local t = tileOf(ns, 7101)
    T.truthy(t, "a tile")
    T.eq(t.node.col, 0)
    T.eq(t.node.row, 0)
    T.eq(tileOf(ns, 7106).node.row, 3, "the grid's step read from the nodes (400 here)")
    T.eq(tileOf(ns, 7105).node.col, 1)
    clean()
end)

T.test("legacy trees: the cap is a short line by the number, its sentence the hint on the box", function()
    local ns = load()
    open(ns)
    tab(ns, "trees")
    local page = ns.Trees.page
    local p = ns.Data.Points()
    T.truthy(p.cap, "the world gives a season cap")
    T.eq(page.leftCap:GetText(), "/ " .. p.cap, "short, it can't run out of the box")
    T.eq(page.leftTip, string.format(DaylightUI.L["At most %d this season"], p.cap), "the sentence is the hint")
    -- With the game's own words, those win.
    _G.LEGACY_POINTS_AVAILABLE = "Puntos disponibles: %s"
    _G.LEGACY_POINTS_SEASONAL_CAP = "Máximo de %d p. esta temporada"
    ns.Trees.RenderList()
    T.eq(page.leftLabel:GetText(), "Puntos disponibles", "the game's label, without its number")
    T.eq(page.leftTip, string.format("Máximo de %d p. esta temporada", p.cap), "the game's sentence")
    _G.LEGACY_POINTS_AVAILABLE, _G.LEGACY_POINTS_SEASONAL_CAP = nil, nil
    T.truthy(page.leftBox:GetScript("OnEnter"), "hover shows it")
    clean()
end)

T.test("legacy trees: the points label comes out of the game's sentence wherever the number is", function()
    local ns = load()
    local S = ns.Trees.SpendWord
    local fallback = DaylightUI.L["To spend"]
    T.eq(S("Puntos disponibles: %s"), "Puntos disponibles", "number last")
    T.eq(S("%s Punkte verfügbar"), "Punkte verfügbar", "number first")
    T.eq(S("Verfügbar: %d"), "Verfügbar", "a %d")
    T.eq(S("|cffffffff%s|r pts"), "pts", "color codes out")
    T.eq(S("可用点数：%s"), "可用点数", "the full-width colon")
    T.eq(S("Disponibles: %s puntos"), fallback, "words on both sides: our own")
    T.eq(S("%s"), fallback, "nothing but the number: our own")
    T.eq(S("Sin numero"), fallback, "no number in it: our own")
    T.eq(S(nil), fallback, "a client without it: our own")
end)

T.test("legacy challenges: the filter is a drop-down with the game's words", function()
    local ns = load()
    local f = open(ns, "challenges")
    local C = ns.Challenges
    T.isnil(C.page.chips, "no chips")
    T.truthy(C.page.filter.chevron, "a menu button")
    T.eq(C.page.filter.text:GetText(), C.FILTER_WORD.all)
    T.eq(table.concat(C.FILTERS, ","), "all,done,todo", "the game's order")
    C.Filter("todo")
    T.eq(C.page.filter.text:GetText(), C.FILTER_WORD.todo, "shows the one picked")
    C.Filter("all")
    clean()
end)

T.test("legacy trees: a click stages a point, Undo takes it back", function()
    local ns = load()
    open(ns)
    tab(ns, "trees")
    local t = tileOf(ns, 7101)
    stub.Key(function() t:GetScript("OnClick")(t, "LeftButton") end)
    frame(3)
    T.eq(#LW.Calls("PurchaseRank"), 1)
    t = tileOf(ns, 7101)
    T.eq(t.node.rank, 3)
    T.truthy(t.node.staged, "green until Apply")
    T.eq(ns.Trees.page.left:GetText(), "2")
    local undo = ns.Trees.page.foot.buttons[2]
    T.falsy(undo.spec.off)
    undo.spec.onClick(undo)
    frame(3)
    T.eq(tileOf(ns, 7101).node.rank, 2)
    clean()
end)

T.test("legacy trees: Apply commits the tree's config; the gold light rolls once the server says yes", function()
    local ns = load()
    open(ns)
    tab(ns, "trees")
    local t = tileOf(ns, 7102)
    stub.Key(function() t:GetScript("OnClick")(t, "LeftButton") end)
    frame(3)
    local apply = ns.Trees.page.foot.buttons[1]
    T.falsy(apply.spec.off)
    local heard = {}
    _G.PlaySoundFile = function(file) heard[#heard + 1] = file end
    apply.spec.onClick(apply)
    T.eq(LW.Calls("CommitConfig")[1][1], LW.CONFIG(LW.PROF))
    stub.Advance(LW.COMMIT_DELAY + 0.1)
    frame(40)
    local n = 0
    for _, f in ipairs(heard) do if f == DaylightUI.Sound.FILES.apply then n = n + 1 end end
    _G.PlaySoundFile = nil
    T.eq(n, 1, "the chime")
    T.isnil(ns.Trees.committing)
    T.falsy(tileOf(ns, 7102).node.staged)
    T.eq(LW.Node(7102).applied, 1)
    clean()
end)

T.test("legacy trees: a choice node asks which, through our menu", function()
    local nodes = LW.Trees()
    nodes[LW.PROF].nodes[6].x = 1000   -- open from the start: no arrow into it
    nodes[LW.PROF].nodes[5].edges = nil
    local ns = load({ trees = nodes })
    open(ns)
    tab(ns, "trees")
    local W = DaylightUI.Widgets
    local seen
    local real = W.OpenMenu
    W.OpenMenu = function(_, keys, values, _, pick) seen = { keys = keys, values = values, pick = pick } end
    local t = tileOf(ns, 7106)
    stub.Key(function() t:GetScript("OnClick")(t, "LeftButton") end)
    W.OpenMenu = real
    T.truthy(seen, "our menu")
    T.eq(#seen.keys, 2)
    T.eq(seen.values[71061], "Perk 71061")
    seen.pick(71062)
    frame(3)
    T.eq(LW.Calls("SetSelection")[1][3], 71062)
    T.eq(LW.Node(7106).rank, 1)
    clean()
end)

T.test("legacy trees: switching trees shows the other tree", function()
    local ns = load()
    open(ns)
    tab(ns, "trees")
    ns.Trees.Pick(2)
    frame(10)
    T.truthy(tileOf(ns, 7201))
    T.isnil(tileOf(ns, 7101))
    clean()
end)

T.test("legacy trees: Reset tree asks first, then resets through the game", function()
    local ns = load()
    open(ns)
    tab(ns, "trees")
    local b = ns.Trees.page.reset
    b:GetScript("OnClick")(b)
    T.eq(#LW.Calls("ResetTree"), 0, "first click arms it")
    stub.Advance(1)   -- past W.CONFIRM_GAP: a real second click, not a double-click
    b:GetScript("OnClick")(b)
    T.eq(#LW.Calls("ResetTree"), 1)
    clean()
end)

-- The game's Legacy window hides Reset on a tree flagged cannotRefund, since its
-- points only come back at the NPC for gold. This one never offers it either.
T.test("legacy trees: a tree that can't be refunded has no Reset tree", function()
    local ns = load({ cannotRefund = true })
    open(ns)
    tab(ns, "trees")
    local b = ns.Trees.page.reset
    T.falsy(b:IsShown(), "no Reset tree button, as in the game's window")
    T.eq(ns.Trees.Spend.Reset(), false)
    T.eq(#LW.Calls("ResetTree"), 0)
    clean()
end)

T.test("legacy on a controller: X links a challenge; in a tree A adds, Y takes a point back, as the game's", function()
    local ns = load()
    local f = open(ns, "challenges")
    local C = ns.Challenges
    C.Pick(11)
    frame(2)
    local row = shownOf(C.page.list, "ch")[1]
    local function on(key, b)
        for _, e in ipairs(f.padKeys) do if e.key == key and (not e.when or e.when(b)) then return e end end
    end
    T.eq(on("X", row).label, SOCIAL_SHARE_TEXT or "Link in chat")
    T.truthy(on("MENU_LEFT", row), "the menu button searches")
    tab(ns, "trees")
    local t = tileOf(ns, 7101)
    T.eq(f.padSelect(t), GAMEPAD_TALENT_ADD_POINT or "Add point")
    T.falsy(on("X", t), "nothing to apply yet")
    clean()
end)

-- ---------------------------------------------------------------------
-- Which window: Daylight UI's or the game's own (Win.Swap)
-- ---------------------------------------------------------------------

T.test("legacy: the header's swap button hands over to the game's window and it stays picked", function()
    local ns = load()
    local f = open(ns, "challenges")
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.truthy(f.swap and f.swap:IsShown(), "the swap button sits in the header")
    f.swap:Click()
    frame(10)
    T.eq(DaylightUI:Get("Legacy", "enabled"), false, "the pick is saved")
    T.eq(DaylightUI.legacyOwnWindow, false)
    T.falsy(DaylightUI.Win.IsOpen(f), "ours steps aside")
    T.eq(LegacySystemFrame:GetParent(), UIParent, "the game's window is back")
    T.truthy(LegacySystemFrame:IsVisible(), "and shows")
    T.eq(LegacySystemFrame.currentPage, 2, "on the same page")
    T.truthy(ns.Window.swap.link and ns.Window.swap.link:IsShown(), "with its way back")
    T.falsy(ns.Window.Covers(), "the skins may dress it")
    LW.Close()
    frame(10)
    T.eq(LegacySystemFrame:GetParent(), UIParent, "never parked while it's the pick")
    LW.Toggle()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "the Legacy button opens the game's window")
    T.truthy(LegacySystemFrame:IsVisible())
    clean()
end)

T.test("legacy: the game's window's link switches back to Daylight UI's, no reload", function()
    local ns = load({ enabled = false })
    LW.Challenges()
    frame(5)
    T.isnil(ns.Window.frame, "nothing built while the game's is picked")
    local b = ns.Window.swap.link
    T.truthy(b and b:IsShown(), "the game's window has the switch")
    T.eq(b:GetParent(), LegacySystemFrame, "it rides on the game's window")
    b:Click()
    frame(20)
    T.eq(DaylightUI:Get("Legacy", "enabled"), true, "the pick is saved")
    local f = ns.Window.frame
    T.truthy(f and DaylightUI.Win.IsOpen(f), "ours opens in its place")
    T.eq(f.tab, "challenges", "on the page the game's was on")
    T.falsy(LegacySystemFrame:IsShown(), "the game's closes")
    T.eq(LegacySystemFrame:GetParent(), DaylightUI.Win.Followers.aside, "and is parked again")
    T.truthy(ns.Window.Covers())
    f.close:Click()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f))
    LW.Toggle()
    frame(20)
    T.truthy(DaylightUI.Win.IsOpen(f), "the Legacy button opens ours again")
    T.eq(LegacySystemFrame:GetParent(), DaylightUI.Win.Followers.aside)
    clean()
end)

T.test("legacy: the game's window is dressed only while it's the pick", function()
    stub.Load({ skins = true, before = LW.world() })
    local ns = stub.legacy
    local f = open(ns)
    local Kit = stub.skins.Kit
    T.isnil(Kit.ShellOf(LegacySystemFrame), "covered by Daylight UI's: left alone")
    f.swap:Click()
    frame(10)
    T.truthy(Kit.ShellOf(LegacySystemFrame), "picked: the Daylight UI look")
    clean()
end)

T.test("legacy trees: the points left roll when they change", function()
    local ns = load()
    open(ns)
    tab(ns, "trees")
    local page = ns.Trees.page
    T.eq(page.left:GetText(), "3")
    local p = ns.Data.Points()
    local real = ns.Data.Points
    ns.Data.Points = function() local q = {}; for k, v in pairs(p) do q[k] = v end; q.left = 2; return q end
    ns.Trees.Fill(page)
    T.eq(page.left:GetText(), "2")
    T.truthy(page.left.__duiRoll and page.left.__duiRoll.holder:IsShown(), "rolls down to 2")
    ns.Data.Points = real
end)

T.test("legacy challenges: opening a challenge lifts its steps in and glides the rows below", function()
    local ns = load()
    open(ns, "challenges")
    local C = ns.Challenges
    C.Pick(11)
    frame(10)
    local rows = shownOf(C.page.list, "ch")
    table.sort(rows, function(a, b) return (a.stackY or 0) < (b.stackY or 0) end)
    local row, below
    for i, b in ipairs(rows) do
        if not row and rows[i + 1] and #(b.ch.steps or { 1 }) > 0 then row, below = b, rows[i + 1] end
    end
    T.truthy(row and below, "a row with one under it")
    local Feel = DaylightUI.Win.Feel
    C.Open(row.ch.id)
    T.truthy(row.more:IsShown())
    T.eq(row.steps[1]:GetAlpha(), 0, "its steps wait their turn")
    T.truthy(Feel.Moving(row.steps[1]), "and lift in")
    local _, _, _, _, y = below:GetPoint(1)
    T.truthy(y > -(below.stackY or 0) + 0.5, "the row below starts where it was and glides down")
    frame(30)
    T.eq(row.steps[1]:GetAlpha(), 1)
    clean()
end)

T.test("legacy on a controller: the D-pad reaching a reward past the edge brings it into view", function()
    local levels = LW.Levels()
    levels[5] = { level = 70, rewards = { { itemID = 504, name = "Spectral Crown", icon = 1005, rewardType = 1 } } }
    levels[6] = { level = 85, rewards = { { itemID = 505, name = "Spectral Throne", icon = 1006, rewardType = 1 } } }
    local ns = load({ levels = levels })
    open(ns)
    local P = ns.Progress
    T.eq(P.off, 0)
    local cards = P.page.cards
    local function land(i)
        T.truthy(cards[i].OnSmartNavSelect, "the card knows when the D-pad is on it")
        cards[i]:OnSmartNavSelect()
        frame(20)
    end
    land(2)
    T.eq(P.off, 0, "a card in view: nothing moves")
    land(5)
    T.eq(P.off, 1, "the fifth comes in")
    land(6)
    T.eq(P.off, 2)
    land(1)
    T.eq(P.off, 0, "and back to the first")
    clean()
end)
