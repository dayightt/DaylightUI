local stub = require("stub")
local AW = require("achworld")

-- Retail's achievements window (Achievements/). Every test plays retail unless it says so.

local function load(spec)
    stub.Load({ game = "retail", before = AW.world(spec) })
    return stub.achievements
end

local function frame(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        for _, d in ipairs({ DaylightUI.Win.Feel.Driver() or false, DaylightUI.Motion.Driver() or false }) do
            if d then stub.RunOnUpdate(d, 1 / 30) end
        end
    end
end
local function open(ns, spec)
    AW.Key()
    frame(20)
    return ns.Window.frame
end
local function isOpen(ns) return DaylightUI.Win.IsOpen(ns.Window.frame) end
local function plain(text) return ((text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function names(V)
    local out = {}
    for _, a in ipairs(V.rows or {}) do out[#out + 1] = a.name end
    return table.concat(out, ", ")
end

T.test("achievements: on by default on retail, and Forever never starts it", function()
    local ns = load()
    T.truthy(ns.Window.frame)
    T.eq(#AW.Calls("LoadUI"), 0, "the game loads its own window when asked for")
    clean()
    stub.Load({})
    T.isnil(stub.achievements.Window.frame)
    T.isnil(stub.achievements.Window.swap)
    clean()
end)

T.test("achievements: the key opens it over the game's, and closes both", function()
    local ns = load()
    local f = open(ns)
    T.truthy(isOpen(ns))
    T.eq(f.current, "mine")
    T.truthy(AchievementFrame:IsShown(), "the game's runs behind")
    T.eq(AchievementFrame:GetParent(), DaylightUI.Win.Followers.aside, "out of sight")
    AW.Key(); frame(20)
    T.falsy(isOpen(ns))
    T.falsy(AchievementFrame:IsShown())
    AW.Key(); frame(20)
    T.truthy(isOpen(ns), "and opens again")
    clean()
end)

-- ---------------------------------------------------------------------
-- Ways in
-- ---------------------------------------------------------------------

T.test("achievements: the key goes to another tab, and closes only on its own", function()
    local ns = load()
    local f = open(ns)
    stub.Key(function() ns.Window.ShowTab("stats") end); frame(20)
    -- The game's own tab is still Achievements, so its key hides its window.
    AW.Key(); frame(20)
    T.falsy(AchievementFrame:IsShown(), "the game closed its own")
    T.truthy(isOpen(ns), "this one went to Achievements instead")
    T.eq(f.current, "mine")
    AW.Key(); frame(20)
    T.falsy(isOpen(ns), "a second press closes")
    T.falsy(AchievementFrame:IsShown())
    AW.Stats(); frame(20)
    T.eq(f.current, "stats")
    AW.Stats(); frame(20)
    T.falsy(isOpen(ns))
    clean()
end)

T.test("achievements: Escape closes it, with the game's window behind it or without", function()
    local ns = load()
    open(ns)
    AW.Escape(); frame(20)
    T.falsy(isOpen(ns))
    open(ns)
    stub.Key(function() ns.Window.ShowTab("stats") end); frame(20)
    AW.Key(); frame(20)
    T.truthy(ns.Window.alone, "standing alone")
    AW.Escape(); frame(20)
    T.falsy(isOpen(ns))
    clean()
end)

T.test("achievements: a chat link opens the right achievement, open or closed, on any tab", function()
    local ns = load()
    AW.Link(503); frame(20)
    T.truthy(isOpen(ns))
    local V = ns.View.mine
    T.eq(V.cat, 96); T.eq(V.sel, 503)
    T.eq(V.page.detail.a.name, "50 Quests Completed")
    -- Open already, on Statistics, with a chip that hides it.
    V.Chip("done")
    stub.Key(function() ns.Window.ShowTab("stats") end); frame(20)
    AW.Link(1681); frame(20)
    T.eq(ns.Window.frame.current, "mine"); T.eq(V.sel, 1681); T.eq(V.chip, "all")
    -- Alone (the game's closed itself): its opener toggles first, then selects.
    stub.Key(function() ns.Window.ShowTab("stats") end); frame(20)
    AW.Key(); frame(20)
    T.truthy(ns.Window.alone)
    AW.Link(503); frame(20)
    T.truthy(isOpen(ns), "not closed by the opener's toggle"); T.eq(V.sel, 503)
    -- A guild one goes to Guild; a chain shows its stage in progress; a statistic its page.
    AW.Link(4860); frame(20)
    T.eq(ns.Window.frame.current, "guild"); T.eq(ns.View.guild.sel, 4860)
    AW.Link(9); frame(20)
    T.eq(V.sel, 8, "Level 30 comes first")
    AW.Link(328); frame(20)
    T.eq(ns.Window.frame.current, "stats"); T.eq(ns.Stats.stats.cat, 140)
    clean()
end)

T.test("achievements: the game's tracker opens one, and a second click closes", function()
    local ns = load()
    AW.Tracker(503); frame(20)
    T.eq(ns.View.mine.sel, 503)
    ns.View.mine.Go(1681); frame(5)
    AW.Tracker(503); frame(20)
    T.truthy(isOpen(ns), "another one was showing"); T.eq(ns.View.mine.sel, 503)
    AW.Tracker(503); frame(20)
    T.falsy(isOpen(ns), "the one showing")
    clean()
end)

T.test("achievements: Guild rewards opens the guild's, and never closes it", function()
    local ns = load()
    AW.GuildRewards(); frame(20)
    T.eq(ns.Window.frame.current, "guild")
    AW.GuildRewards(); frame(20)
    T.truthy(isOpen(ns)); T.eq(ns.Window.frame.current, "guild")
    clean()
end)

T.test("achievements: first opened in a fight, and again after it", function()
    local ns = load()
    stub.EnterCombat()
    AW.Key(); frame(20)
    T.truthy(isOpen(ns)); T.falsy(AchievementFrame:IsShown(), "not both windows")
    AW.Key(); frame(20)
    T.falsy(isOpen(ns))
    AW.Link(503); frame(20)
    T.eq(ns.View.mine.sel, 503)
    stub.LeaveCombat(); frame(20)
    T.truthy(isOpen(ns))
    AW.Escape(); frame(20)
    T.falsy(isOpen(ns))
    open(ns)
    T.truthy(isOpen(ns)); T.falsy(ns.Window.alone)
    clean()
end)

T.test("achievements: switched off it is the game's window, and the swap goes both ways", function()
    local ns = load({ enabled = false })
    AW.Key(); frame(20)
    T.isnil(ns.Window.frame); T.truthy(AchievementFrame:IsShown()); T.eq(AchievementFrame:GetParent(), UIParent)
    T.falsy(ns.Window.Covers())
    ns.Window.swap.Use(true); frame(20)
    T.truthy(isOpen(ns)); T.truthy(ns.Window.Covers())
    T.falsy(AchievementFrame:IsShown() and AchievementFrame:GetParent() == UIParent)
    AW.Key(); frame(20); AW.Key(); frame(20)
    T.truthy(isOpen(ns))
    ns.Window.swap.Use(false); frame(20)
    T.falsy(isOpen(ns)); T.eq(AchievementFrame:GetParent(), UIParent); T.truthy(AchievementFrame:IsShown())
    clean()
end)

T.test("achievements: event realm rules: none at all, one category, no tracking", function()
    local ns = load({ rules = { AchievementsPanelDisabled = 1 } })
    AW.Key(); frame(20)
    T.falsy(isOpen(ns))
    clean()
    ns = load({ rules = { RestrictedAchievementCategoryID = 92, TrackAchievementsDisabled = 1 } })
    local f = open(ns)
    T.eq(#f.tabs, 0); T.eq(ns.View.mine.cat, 92)
    T.falsy(f.pages.mine.search:IsShown()); T.falsy(f.pages.mine.detail.track:IsShown())
    T.falsy(f.pages.mine.first:IsShown())
    clean()
end)

-- ---------------------------------------------------------------------
-- The list and the details
-- ---------------------------------------------------------------------

local function category(ns, id)
    open(ns)
    ns.Window.View().page.cats.Press(id)
    frame(20)
    return ns.Window.View()
end
local function row(V, id)
    for _, b in pairs(V.page.list.shown) do if b.a and b.a.id == id then return b end end
end

T.test("achievements: categories count what's under them and open one parent at a time", function()
    local ns = load()
    local V = category(ns, 168)
    local cats = V.page.cats
    local text = {}
    for _, b in ipairs(cats.stack.used) do if b:IsShown() and b.name then text[#text + 1] = b.name:GetText() .. " " .. plain(b.count:GetText()) end end
    T.eq(table.concat(text, "; "), "Overview ; Characters 2/4; Quests 0/2; Exploration 1/1; Dungeons & Raids 1/3; Classic 1/2; Lich King Raid 0/0; Reputation 0/1; Feats of Strength 1")
    cats.Press(14808); frame(5)
    T.eq(names(V), "On The Rocks, Split Personality")
    cats.Press(168); frame(5); T.eq(cats.open, 168)
    cats.Press(168); frame(5); T.isnil(cats.open, "a second click folds it")
    clean()
end)

T.test("achievements: chips and sorting", function()
    local ns = load()
    local V = category(ns, 92)
    T.eq(names(V), "Level 10, Level 20, Level 30, Level 40")
    V.Chip("done"); T.eq(names(V), "Level 10, Level 20")
    V.Chip("todo"); T.eq(names(V), "Level 30, Level 40")
    V.Chip("reward"); T.eq(names(V), ""); T.eq(V.page.none:GetText(), "No achievements match.")
    V.Chip("all")
    V.sort = "close"; V.RenderList(); T.eq(names(V), "Level 30, Level 40, Level 10, Level 20")
    V.sort = "points"; V.RenderList(); T.eq(names(V), "Level 40, Level 30, Level 20, Level 10", "a chain adds up")
    V.sort = "new"; V.RenderList(); T.eq(names(V):sub(1, 18), "Level 20, Level 10")
    -- Feats of Strength have no chips.
    V.Category(81); T.falsy(V.page.chips.done:IsShown()); T.eq(names(V), "Insane in the Membrane")
    clean()
end)

T.test("achievements: rows show progress, rewards, dates and Tracked", function()
    local ns = load()
    local V = category(ns, 96)
    local b = row(V, 503)
    T.eq(plain(b.side:GetText()), "94%"); T.truthy(b.bar:IsShown())
    T.eq(row(V, 1681).tag.text:GetText():lower(), "title")
    ns.Data.ToggleTracked(503)
    T.eq(plain(row(V, 503).side:GetText()), "94%  Tracked")
    V.Category(97)
    T.falsy(row(V, 776).bar:IsShown()); T.truthy(row(V, 776).side:GetText():find("/", 1, true))
    clean()
end)

T.test("achievements: clicks link, track, pick and open the menu", function()
    local ns = load()
    local V = category(ns, 96)
    local keep, held = IsModifiedClick, nil
    _G.IsModifiedClick = function(what) if what == nil then return held ~= nil end return what == held end
    local linked
    local insert = DaylightUI.InsertLink
    DaylightUI.InsertLink = function(link) linked = link return true end
    held = "CHATLINK"
    row(V, 1681):Click("LeftButton"); T.truthy(linked:find("achievement:1681", 1, true)); T.eq(V.sel, 503, "linking doesn't pick")
    held = "QUESTWATCHTOGGLE"
    row(V, 1681):Click("LeftButton"); T.truthy(ns.Data.Tracked(1681))
    held = nil
    row(V, 1681):Click("LeftButton"); T.eq(V.sel, 1681); T.eq(V.page.detail.a.id, 1681)
    row(V, 1681).shield:Click("LeftButton"); T.eq(V.sel, 1681)
    local menu
    local om = DaylightUI.Widgets.OpenMenu
    DaylightUI.Widgets.OpenMenu = function(_, keys, _, _, pick) menu = table.concat(keys, ",") pick("web") end
    local ask
    local a = DaylightUI.Widgets.Ask
    DaylightUI.Widgets.Ask = function(spec) ask = spec end
    row(V, 503):Click("RightButton")
    T.eq(menu, "track,link,web"); T.eq(ask.input.initial, "https://www.wowhead.com/achievement=503"); T.truthy(ask.input.locked)
    DaylightUI.Widgets.OpenMenu, DaylightUI.Widgets.Ask, DaylightUI.InsertLink, _G.IsModifiedClick = om, a, insert, keep
    clean()
end)

T.test("achievements: other addons still hear a row's hover", function()
    local ns = load()
    local V = category(ns, 96)
    local heard = {}
    local reg = _G.EventRegistry
    _G.EventRegistry = { TriggerEvent = function(_, e, b, id) heard[#heard + 1] = e .. ":" .. tostring(id) end }
    local b = row(V, 503)
    b:GetScript("OnEnter")(b); b:GetScript("OnLeave")(b)
    _G.EventRegistry = reg
    T.eq(table.concat(heard, " "), "AchievementFrameAchievement.OnEnter:503 AchievementFrameAchievement.OnLeave:503")
    clean()
end)

T.test("achievements: tracking stops at the most the game allows, and refuses an earned one", function()
    local tracked = {}
    for i = 1, 10 do tracked[i] = true end
    local ns = load({ tracked = tracked })
    open(ns)
    ns.Data.ToggleTracked(503)
    T.eq(#AW.Calls("Track"), 0)
    ns.Data.ToggleTracked(5); T.eq(#AW.Calls("Untrack"), 1)
    ns.Data.ToggleTracked(7); T.eq(#AW.Calls("Track"), 0)
    -- Earned by another character only: this one can still go after it.
    T.truthy(ns.Data.Trackable(ns.Data.Info(776)))
    clean()
end)

T.test("achievements: a step that is an achievement goes there, and Back returns", function()
    local ns = load()
    local V = category(ns, 168)
    V.Go(2136); frame(5)
    local d = V.page.detail
    T.eq(d.a.id, 2136)
    local meta
    for _, b in ipairs(d.stack.used) do if b.meta and b.meta.id == 2150 and b:IsShown() then meta = b end end
    T.eq(meta.text:GetText(), "Split Personality")
    meta:Click("LeftButton"); frame(5)
    T.eq(V.cat, 14808); T.eq(d.a.id, 2150); T.eq(V.Before(), "Glory of the Hero")
    V.Back(); frame(5)
    T.eq(d.a.id, 2136); T.isnil(V.Before())
    V.Jump(2150); V.Category(92); T.isnil(V.Before(), "a category of your own choosing forgets the way back")
    clean()
end)

T.test("achievements: a finished chain shows its stages", function()
    local ns = load()
    local V = category(ns, 92)
    V.Go(7); frame(5)
    T.eq(#ns.Data.Stages(ns.Data.Info(7)), 2)
    T.eq(plain(row(V, 7).shield.text:GetText()), "20", "their points together")
    clean()
end)

T.test("achievements: a reward's click previews it, after the fight when the dressing room is closed", function()
    local ns = load()
    local V = category(ns, 168)
    V.Go(2136); frame(5)
    local r = ns.Data.Reward(ns.Data.Info(2136))
    T.eq(r.tag, "Mount"); T.eq(r.name, "Reins of the Red Proto-Drake")
    ns.Detail.Preview(r); T.eq(#AW.Calls("DressUp"), 1)
    stub.EnterCombat()
    ns.Detail.Preview(r); T.eq(#AW.Calls("DressUp"), 1)
    stub.LeaveCombat(); frame(5); T.eq(#AW.Calls("DressUp"), 2)
    T.eq(ns.Data.Reward(ns.Data.Info(621)).tag, "Tabard")
    clean()
end)

T.test("achievements: a reward's name comes in once the client has it", function()
    local ns = load({ unloaded = true })
    local V = category(ns, 168)
    V.Go(2136); frame(5)
    local d = V.page.detail
    T.eq(d.waits, 44160); T.truthy(#AW.Calls("LoadItem") > 0)
    AW.state.unloaded = nil
    stub.FireEvent("GET_ITEM_INFO_RECEIVED", 44160, true); frame(5)
    T.isnil(d.waits)
    clean()
end)

T.test("achievements: one earned while it's open shows as earned at once", function()
    local ns = load()
    local V = category(ns, 96)
    AW.Earn(503); frame(5)
    T.truthy(row(V, 503).a.done); T.truthy(V.page.detail.a.done)
    T.truthy(plain(ns.Window.frame.sub:GetText()):find("50 points", 1, true), plain(ns.Window.frame.sub:GetText()))
    clean()
end)

T.test("achievements: steps moving on repaint once per burst, and never while closed", function()
    local ns = load()
    local V = category(ns, 96)
    AW.Ach(503).steps[1].have = 49
    local n, moved = 0, V.Moved
    V.Moved = function() n = n + 1 return moved() end
    for _ = 1, 30 do stub.FireEvent("CRITERIA_UPDATE") end
    frame(30)
    T.eq(n, 1); T.eq(plain(row(V, 503).side:GetText()), "98%")
    AW.Key(); frame(20)
    for _ = 1, 30 do stub.FireEvent("CRITERIA_UPDATE") end
    frame(30); T.eq(n, 1)
    V.Moved = moved
    clean()
end)

-- ---------------------------------------------------------------------
-- The first page
-- ---------------------------------------------------------------------

local function scanned(ns)
    for _ = 1, 50 do
        frame(1)
        for _, f in ipairs(stub.frames or {}) do
            local fn = f.GetScript and f:GetScript("OnUpdate")
            if fn and ns.Scan.driver == f and f:IsShown() then fn(f, 0.03) end
        end
    end
end

T.test("achievements: the first page: almost there, this month, the newest, the tracked, the days", function()
    local ns = load({ tracked = { [503] = true } })
    open(ns); scanned(ns)
    local O = ns.View.mine.first
    T.eq(O.close[1].a.id, 503, "47 of 50 leads"); T.eq(O.close[2].a.id, 8, "then 24 of 30"); T.eq(plain(O.close[1].side:GetText()), "47 of 50")
    T.eq(O.close[3].a.id, 1681); T.eq(plain(O.close[3].side:GetText()), "2 of 3 steps")
    T.eq(plain(O.month:GetText()), "+20")
    T.eq(O.tracked[1].a.id, 503); T.eq(O.trackHead.count:GetText(), "1 / 10")
    T.eq(#O.days.days, 30); T.eq(O.days.days[30].net, 2)
    T.truthy(O.recent[1].a.done)
    T.eq(plain(O.earned:GetText()), "5 / 12")
    -- Every way on from here.
    O.almost.link:Click(); frame(5)
    T.eq(ns.View.mine.cat, "close"); T.eq(names(ns.View.mine):sub(1, 19), "50 Quests Completed")
    clean()
end)

T.test("achievements: the walk rests while closed and in a fight, and picks up again", function()
    local ns = load()
    open(ns)
    T.truthy(ns.Scan.driver:IsShown())
    AW.Key(); frame(20)
    T.falsy(ns.Scan.driver:IsShown())
    open(ns)
    stub.EnterCombat()
    local reads = AW.state.reads
    local fn = ns.Scan.driver:GetScript("OnUpdate")
    fn(ns.Scan.driver, 0.03)
    T.eq(AW.state.reads, reads)
    stub.LeaveCombat(); scanned(ns)
    T.truthy(ns.Scan.Of("mine")); T.falsy(ns.Scan.driver:IsShown(), "and ends")
    clean()
end)

T.test("achievements: this month and the days fill before the slow part, and the last list shows until the new one is in", function()
    local ns = load()
    local slice = ns.Scan.SLICE
    ns.Scan.SLICE = -1   -- one achievement a frame
    open(ns)
    local O, fn, d = ns.View.mine.first, ns.Scan.driver:GetScript("OnUpdate"), ns.Scan.driver
    local n = 0
    while O.month:GetText() == "..." and n < 60 do fn(d, 0.03); frame(1); n = n + 1 end
    T.eq(plain(O.month:GetText()), "+20")
    T.truthy(d:IsShown(), "still looking for the closest")
    T.eq(O.wait:GetText(), DaylightUI.L["Looking through your achievements..."])
    while d:IsShown() and n < 200 do fn(d, 0.03); n = n + 1 end
    frame(2)
    T.eq(O.close[1].a.id, 503); T.eq(O.wait:GetText(), ""); T.eq(O.days.days[30].net, 2, "each counted once")
    -- The next login: the same list at once, before anything was walked.
    AW.Key(); frame(20)
    ns.Scan.Forget()
    AW.Key(); frame(3)
    T.eq(O.close[1].a.id, 503); T.truthy(O.close[1]:IsShown()); T.truthy(d:IsShown(), "and looks again behind it")
    ns.Scan.SLICE = slice
    clean()
end)

T.test("achievements: the first time, the closest so far show while it looks on", function()
    local ns = load()
    local slice, real, now = ns.Scan.SLICE, GetTime, GetTime()
    _G.GetTime = function() return now end
    ns.Scan.SLICE = -1
    open(ns)
    local O, d = ns.View.mine.first, ns.Scan.driver
    local fn, n, early = d:GetScript("OnUpdate"), 0, nil
    while d:IsShown() and n < 200 do
        fn(d, 0.03); now = now + 1; frame(1); n = n + 1
        if d:IsShown() and O.close[1]:IsShown() then early = true; T.eq(O.wait:GetText(), "") end
    end
    T.truthy(early, "something to see before it is done")
    T.eq(O.close[1].a.id, 503, "and the right one leads at the end")
    -- A kill moves steps on: opening again a minute later doesn't walk it all again.
    AW.Key(); frame(20); ns.Scan.Moved(); now = now + 60
    AW.Key(); frame(3)
    T.falsy(d:IsShown())
    _G.GetTime, ns.Scan.SLICE = real, slice
    clean()
end)

T.test("achievements: one that can't make the list isn't read to its end", function()
    local ns = load()
    local real, reads = GetAchievementCriteriaInfo, 0
    local count = GetAchievementNumCriteria
    _G.GetAchievementNumCriteria = function() return 100 end
    _G.GetAchievementCriteriaInfo = function() reads = reads + 1; return "", 0, false, 0, 1, nil, 0, 0, "" end
    T.isnil(ns.Data.Progress(503, 0.9))
    T.truthy(reads <= 12, reads)
    T.eq(ns.Data.Progress(503).need, 100, "read whole when it is shown")
    _G.GetAchievementCriteriaInfo, _G.GetAchievementNumCriteria = real, count
    clean()
end)

for _, game in ipairs({ "forever", "retail" }) do
    T.test(game .. ": a ring's fill is a cooldown the client can draw", function()
        stub.Load({ game = game })
        local r = DaylightUI.Widgets.Ring(UIParent, 100)
        local start, long
        r.fill.SetCooldown = function(_, s, l) start, long = s, l end
        r.Set(0.267)
        T.truthy(long <= 1000, "a length the game itself uses")
        T.truthy(math.abs((GetTime() - start) / long - 0.267) < 0.001)
        T.truthy(r.fill.__paused, "and it stands still")
    end)
end

T.test("achievements: a new character with nothing earned gets the game's suggestions", function()
    local list = AW.Achievements()
    for _, a in ipairs(list) do a.done, a.mine = nil, nil end
    local ns = load({ list = list })
    open(ns); scanned(ns)
    local O = ns.View.mine.first
    T.eq(O.recent[1].a.id, 6); T.truthy(O.recent[1].first)
    clean()
end)

-- ---------------------------------------------------------------------
-- Search
-- ---------------------------------------------------------------------

T.test("achievements: search looks in the tab's own list, waits for three letters, and Enter opens", function()
    local ns = load()
    open(ns)
    local V = ns.View.mine
    V.Typed("lo"); frame(3); T.eq(#AW.Calls("Search"), 0)
    V.Typed("lorem"); T.eq(V.page.none:GetText() ~= "", true, "says it's looking")
    frame(3)
    T.eq(names(V), "The Loremaster"); T.eq(AW.Calls("Search")[1][2], 1)
    V.page.search:GetScript("OnEnterPressed")(V.page.search); frame(3)
    T.eq(V.query, ""); T.eq(V.cat, 96); T.eq(V.sel, 1681)
    V.Typed("zzzz"); frame(3); T.eq(V.page.none:GetText(), "No achievements match.")
    stub.Key(function() ns.Window.ShowTab("guild") end); frame(5)
    ns.View.guild.Typed("logo"); frame(3)
    T.eq(names(ns.View.guild), "Everyone Needs a Logo")
    stub.Key(function() ns.Window.ShowTab("stats") end); frame(5)
    ns.Stats.stats.Typed("drowning"); frame(3)
    T.truthy(ns.Stats.stats.rows[112]); T.isnil(ns.Stats.stats.rows[60])
    clean()
end)

-- ---------------------------------------------------------------------
-- Guild, statistics, comparing
-- ---------------------------------------------------------------------

T.test("achievements: guild ones name who earned them once the server says, and the reputation they ask", function()
    local ns = load()
    AW.Link(5362); frame(1)
    T.eq(#AW.Calls("AskMembers"), 1)
    frame(20)
    local d = ns.View.guild.page.detail
    local text = {}
    for _, b in ipairs(d.stack.used) do if b.text and b.text.GetText then text[#text + 1] = plain(b.text:GetText()) end end
    T.truthy(table.concat(text, "|"):find("Ann, Bo", 1, true), table.concat(text, "|"))
    local words, met = ns.Data.GuildRep(4860)
    T.truthy(words); T.falsy(met)
    clean()
end)

T.test("achievements: statistics by category, with what's under it", function()
    local ns = load()
    AW.Stats(); frame(20)
    local S = ns.Stats.stats
    T.eq(S.cat, 130); T.eq(S.rows[60].value:GetText(), "1302"); T.truthy(S.rows[328], "Wealth is under Character")
    S.Category(122); frame(3); T.isnil(S.rows[60]); T.eq(S.rows[112].value:GetText(), "4")
    clean()
end)

T.test("achievements: comparing: their dates, the chips, both statistics, and letting go", function()
    local ns = load({ ready = false })
    stub.units.target = { name = "Thessaly", class = "MAGE", player = true, exists = true, level = 80 }
    AW.Compare("target"); frame(20)
    local f, V = ns.Window.frame, ns.View.versus
    T.eq(f.current, "versus"); T.eq(#f.tabs, 2); T.eq(V.cat, 92)
    T.eq(plain(f.title:GetText()), "Compare with Thessaly")
    T.eq(row(V, 6).them:GetText(), "Incomplete")
    AW.state.ready = true
    stub.FireEvent("INSPECT_ACHIEVEMENT_READY", "guid"); frame(5)
    T.eq(row(V, 6).them:GetText(), "3/4/10"); T.truthy(plain(f.sub:GetText()):find("120", 1, true))
    V.Category(14808); frame(5)
    T.eq(plain(V.page.chips.them.text:GetText()), "Only Thessaly 1")
    V.Chip("them"); T.eq(names(V), "Split Personality")
    V.Chip("both"); T.eq(names(V), "On The Rocks")
    V.Chip("me"); T.eq(names(V), "")
    stub.Key(function() ns.Window.ShowTab("stats") end); frame(10)
    T.eq(f.current, "versusstats"); T.eq(ns.Stats.versusstats.rows[60].theirs:GetText(), "77")
    AW.Key(); frame(20)
    T.eq(f.current, "mine"); T.eq(#f.tabs, 3); T.truthy(#AW.Calls("CompareEnd") > 0)
    AW.Compare("target"); frame(20); T.eq(f.current, "versus")
    AW.Escape(); frame(20)
    T.falsy(isOpen(ns)); T.isnil(AW.state.unit); T.isnil(ns.Window.versus)
    clean()
end)

T.test("achievements: a size, scale or look change repaints every page without a slip", function()
    local ns = load()
    open(ns); scanned(ns)
    for _, tab in ipairs({ "mine", "guild", "stats" }) do
        ns.Window.ShowTab(tab); frame(5)
        ns.Window.Resized(nil, nil, true); ns.Window.Resized()
        DaylightUI:Set("Achievements", "scale", 1.1); frame(3)
        DaylightUI:Set("general", "accent", "daylight"); frame(3)
        DaylightUI:Set("general", "accent", "class"); frame(3)
        DaylightUI:Set("general", "motion", false); frame(3)
    end
    clean()
end)

-- ---------------------------------------------------------------------
-- Daylight UI's own links to an achievement
-- ---------------------------------------------------------------------

T.test("achievements: Daylight UI's own links open its window without the game's, in a fight too, and Escape closes it", function()
    local ns = load()
    stub.EnterCombat()
    T.truthy(DaylightUI.CanShowAchievement())
    DaylightUI.ShowAchievement(503); frame(20)
    T.truthy(isOpen(ns)); T.eq(ns.View.mine.sel, 503); T.eq(#AW.Calls("LoadUI"), 0); T.eq(#AW.Calls("Telemetry"), 1)
    AW.Escape(); frame(20); T.falsy(isOpen(ns))
    stub.LeaveCombat()
    DaylightUI.ShowAchievement(5362); frame(20)
    T.eq(ns.Window.frame.current, "guild")
    clean()
end)

T.test("achievements: with the game's window picked, its own opens once the game has loaded it", function()
    load({ enabled = false })
    local said
    local e = DaylightUI.ShowError
    DaylightUI.ShowError = function(w) said = w end
    T.falsy(DaylightUI.CanShowAchievement())
    DaylightUI.ShowAchievement(503)
    T.eq(#AW.Calls("LoadUI"), 0, "never loaded by an addon"); T.truthy(said)
    AW.Key(); frame(3)
    DaylightUI.ShowAchievement(503)
    T.eq(AW.Calls("GameOpens")[1][1], 503)
    DaylightUI.ShowError = e
    clean()
end)

T.test("forever: a tracked challenge opens the Legacy window on it, and Escape closes it", function()
    local LW = require("legacyworld")
    stub.Load({ before = LW.world() })
    local ns = stub.legacy
    DaylightUI.ShowAchievement(1102); frame(20)
    T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame)); T.eq(ns.Window.frame.current, "challenges"); T.eq(ns.Challenges.opened, 1102)
    T.eq(#LW.Calls("LoadLegacy"), 0)
    for _, name in ipairs(UISpecialFrames) do local f = _G[name]; if f and f:IsShown() then f:Hide() end end
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    -- The game's button still opens and closes it after that.
    LW.Toggle(); frame(20); T.truthy(DaylightUI.Win.IsOpen(ns.Window.frame))
    LW.Toggle(); frame(20); T.falsy(DaylightUI.Win.IsOpen(ns.Window.frame))
    clean()
end)

T.test("achievements: guild news opens Daylight UI's window without the game's ever loading", function()
    local ns = load()
    local om, hints, pick = DaylightUI.Widgets.OpenMenu, nil, nil
    DaylightUI.Widgets.OpenMenu = function(_, _, _, _, onPick, _, opts) hints, pick = opts.hints, onPick end
    stub.guild.News.Menu(UIParent, { index = 1, info = { newsType = 1, whatText = "Glory", newsDataID = 503 } })
    DaylightUI.Widgets.OpenMenu = om
    T.truthy(pick); T.falsy(hints.achievement, "never asks to open the game's window first")
    pick("achievement"); frame(20)
    T.truthy(isOpen(ns)); T.eq(ns.View.mine.sel, 503); T.eq(#AW.Calls("LoadUI"), 0)
    clean()
end)
