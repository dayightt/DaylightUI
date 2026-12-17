local stub = require("stub")
local LW = require("lfgworld")

-- The group finder window.

-- Whisper buttons ask in Daylight UI's own box (Pad.Whisper, no chat module
-- here) and never open the game's chat box. The questions asked, in order.
local function whispers()
    local asked = {}
    DaylightUI.Widgets.Prompt = function(text) asked[#asked + 1] = text end
    return asked
end

local function load(spec)
    stub.Load({ before = LW.world(spec) })
    return stub.lfg
end

-- Advances one game frame: timers, the follower, the moves.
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

-- The game's key binding (LFGVanilla_ToggleFrame(1)) opens this window instead.
local function open(ns)
    LW.Toggle(1)
    frame(20)
    return ns.Window.frame
end

-- Clicks a tab as the player would.
local function tab(ns, id)
    stub.Key(function() ns.Window.ShowTab(id, true) end)
    frame(20)
end

local function rows(stack, kind)
    local out = {}
    for _, b in ipairs(stack.used) do
        if b:IsShown() and b.spec and b.spec.kind == kind then out[#out + 1] = b end
    end
    return out
end

-- A row's line as it reads, color codes taken out.
local function bare(s) return ((s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function texts(list, field)
    local out = {}
    for _, b in ipairs(list) do out[#out + 1] = bare(b[field or "name"]:GetText()) end
    return table.concat(out, " | ")
end

-- What a detail card shows: its shown lines as { label = value } (a line with no title is
-- keyed by its position), and its shown buttons' texts.
local function card(detail)
    local lines, buttons = {}, {}
    local people = {}
    for _, m in ipairs(detail.people) do
        if m:IsShown() then people[#people + 1] = m.name:GetText() .. " " .. m.level:GetText() end
    end
    for i, r in ipairs(detail.rows) do
        if r.value:IsShown() then
            local label = r.label:IsShown() and r.label:GetText() or ("#" .. i)
            lines[label] = r.value:GetText()
        elseif r.label:IsShown() and #people > 0 then
            lines[r.label:GetText()] = table.concat(people, string.char(10))   -- a row of people: one line each
        end
    end
    for _, b in ipairs(detail.buttons) do if b:IsShown() then buttons[#buttons + 1] = b.text:GetText() end end
    return lines, buttons
end

local function click(row)
    stub.Key(function() row:GetScript("OnClick")(row, "LeftButton") end)
    frame(20)
end

local function blocked()
    for _, e in ipairs(stub.errors) do if tostring(e):find("ADDON_ACTION_BLOCKED", 1, true) then return e end end
    return nil
end

-- GameTooltip's lines, as text.
local function recordTips()
    _G.GameTooltip = _G.GameTooltip or CreateFrame("GameTooltip", "GameTooltip", UIParent)
    local tip = GameTooltip
    tip.lines = {}
    tip.AddLine = function(self, t) self.lines[#self.lines + 1] = tostring(t) end
    tip.AddDoubleLine = function(self, l, r) self.lines[#self.lines + 1] = tostring(l) .. " = " .. tostring(r) end
    return tip
end

T.test("lfg: on by default", function()
    stub.Load({ before = function() LW.world({})(); DaylightUIDB = nil end })
    T.truthy(stub.lfg.Window.frame, "built")
end)

T.test("lfg: switched off, the game's window stays the game's", function()
    local ns = load({ enabled = false })
    T.isnil(ns.Window.frame, "nothing built")
    LW.Toggle(1)
    frame(5)
    T.eq(LFGParentFrame:GetParent(), UIParent, "not parked")
    T.truthy(LFGParentFrame:IsVisible(), "the game's own window shows")
end)

T.test("lfg: the header's swap icon hands over to the game's window and it stays picked", function()
    stub.Load({ before = LW.world(), skins = true })
    local ns = stub.lfg
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f))
    T.truthy(f.swap and f.swap:IsShown(), "the swap icon sits in the header")
    T.isnil(stub.skins.Kit.ShellOf(LFGParentFrame), "the skins leave it alone while covered")
    T.truthy(f.swap:GetRight() == nil or f.gear:GetRight() == nil or f.swap:GetRight() <= f.gear:GetLeft(), "left of the gear")
    f.swap:Click()
    frame(10)
    T.eq(DaylightUI:Get("GroupFinder", "enabled"), false, "the pick is saved")
    T.falsy(DaylightUI.Win.IsOpen(f), "ours steps aside")
    T.eq(LFGParentFrame:GetParent(), UIParent, "the game's window is back")
    T.truthy(LFGParentFrame:IsVisible(), "and shows")
    T.eq(_G.LFGListingComment:GetParent(), LFGParentFrame.ListingFrame.ActivityView, "with its own note box")
    T.truthy(ns.Window.swap.link:IsShown(), "with its way back")
    T.falsy(ns.Window.Covers(), "the skins may dress it")
    stub.RunTimers()
    T.truthy(stub.skins.Kit.ShellOf(LFGParentFrame), "in the Daylight UI look")
    LW.Close()
    frame(10)
    T.eq(LFGParentFrame:GetParent(), UIParent, "never parked while it's the pick")
    LW.Toggle(1)
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "the key opens the game's window next time")
    T.truthy(LFGParentFrame:IsVisible())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the game's window's link switches back to Daylight UI's, no reload", function()
    stub.Load({ before = LW.world({ enabled = false }), skins = true })
    local ns = stub.lfg
    LW.Toggle(2)
    frame(5)
    T.isnil(ns.Window.frame, "nothing built while the game's is picked")
    local b = ns.Window.swap.link
    T.truthy(b and b:IsShown(), "the game's window has the switch")
    T.eq(b:GetParent(), LFGParentFrame, "it rides on the game's window")
    b:Click()
    frame(20)
    T.eq(DaylightUI:Get("GroupFinder", "enabled"), true, "the pick is saved")
    local f = ns.Window.frame
    T.truthy(f and DaylightUI.Win.IsOpen(f), "ours opens in its place")
    T.eq(f.tab, "find", "on the page the game's showed")
    T.eq(LFGParentFrame:GetParent(), DaylightUI.Win.Followers.hidden, "the game's frame is parked")
    T.truthy(LFGParentFrame:IsShown(), "still open underneath, so its key closes both")
    T.falsy(b:IsVisible(), "the link is gone with the game's look")
    T.truthy(ns.Window.Covers())
    LW.Toggle()
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "the game's key closes ours")
    T.eq(#LW.Calls("Search"), 0, "switching never searches")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the game's key opens ours in its place, on List yourself (the first tab), without searching", function()
    local ns = load()
    local f = open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "ours open")
    T.eq(LFGParentFrame:GetParent(), DaylightUI.Win.Followers.hidden, "the game's frame is parked")
    T.eq(#f.tabs, 4, "List yourself, Find a group, Who, Whispers")
    -- The window grows by what the fourth tab takes, so the title keeps the room it had
    -- beside three tabs at 460 (squeezed, the game cuts it to "G..."; the fake game
    -- doesn't cut text, and the snap checks the real fonts).
    local fourth = f.tabs[4]:GetWidth() + DaylightUI.Win.TAB_GAP
    T.truthy(f:GetWidth() - fourth >= 460, "room for the title: " .. f:GetWidth() .. " wide, the fourth tab takes " .. fourth)
    T.eq(f.tabs[1].id, "list", "List yourself first")
    T.eq(f.tab, "list")
    T.eq(f.title:GetText(), "Group Finder")
    T.eq(f.sub:GetText(), "Not listed")
    T.eq(#LW.Calls("Search"), 0, "a search needs a click or a key: opening never searches")
    stub.Key(function() ns.Window.Open("find") end)   -- not a tab click, so still no search
    frame(5)
    T.eq(#LW.Calls("Search"), 0)
    T.eq(ns.Browse.page.note:GetText(), "Pick a category to look for groups.")
    T.isnil(blocked(), tostring(blocked()))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: closing ours hides the game's; the game's key again closes ours", function()
    local ns = load()
    local f = open(ns)
    ns.Window.Close()
    frame(20)
    T.falsy(LFGParentFrame:IsShown(), "the game's frame hidden too")
    T.falsy(DaylightUI.Win.IsOpen(f))
    open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f))
    LW.Toggle(1)   -- the key while open hides it
    frame(20)
    T.falsy(DaylightUI.Win.IsOpen(f), "ours follows")
end)

-- The button in a list with this word.
local function chipOf(list, word)
    for _, b in ipairs(list) do
        if b:IsShown() and b.text:GetText() == word then return b end
    end
end

-- How many rows of buttons a list is laid out in.
local function chipRows(list)
    local ys, n = {}, 0
    for _, b in ipairs(list) do
        local y = b:IsShown() and select(5, b:GetPoint(1))
        if y and not ys[y] then ys[y] = true; n = n + 1 end
    end
    return n
end

-- The names the category buttons offer.
local function categoryChoices(ns)
    local names = {}
    for _, c in ipairs(ns.Data.Categories()) do names[#names + 1] = c.name end
    return table.concat(names, ", ")
end

T.test("lfg: the category buttons list what's there at your level", function()
    local ns = load()
    open(ns)
    T.eq(categoryChoices(ns), "Dungeons, Quests & Zones, Custom", "Raids: nothing at level 14")
    local page = ns.Listing.page
    local shown = {}
    for _, b in ipairs(page.catChips) do if b:IsShown() then shown[#shown + 1] = b.text:GetText() end end
    T.eq(table.concat(shown, ", "), "Dungeons, Quests & Zones, Custom", "a button for each")
    T.isnil(page.cat, "buttons, no drop-down")
    T.isnil(page.catLabel, "the buttons name themselves: no word over them")
    T.eq(page.sort.text:GetText(), "Sort: Level", "one Sort button, as main has it")
    T.truthy(chipOf(page.catChips, ns.Data.Category(ns.Listing.cat).name).active, "the listing's category is lit")
end)
T.test("lfg: the header's gear shows every level, as the game's finder's does", function()
    local ns = load()
    local f = open(ns)
    local W = DaylightUI.Widgets
    local was, keys, values, pick, opts = W.OpenMenu
    W.OpenMenu = function(_, k, v, _, onPick, _, o) keys, values, pick, opts = k, v, onPick, o end
    T.truthy(f.gear, "a gear left of the X")
    stub.Key(function() f.gear:GetScript("OnClick")(f.gear) end)
    W.OpenMenu = was
    T.eq(#keys, 1)
    T.eq(opts.checked(keys[1]), false, "off: the levels around yours")
    stub.Key(function() pick(keys[1]) end)
    frame(5)
    T.eq(opts.checked(keys[1]), true)
    T.truthy(categoryChoices(ns):find("Raids", 1, true), "Raids at level 14 once every level shows")
end)

T.test("lfg: Find a group's tab searches the dungeons at your level and lists groups, then solo players", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local s = LW.Calls("Search")[1]
    T.eq(s[1], 2, "Dungeons")
    T.eq(table.concat(s[2], ","), "798,799", "Scarlet Monastery is above your level")
    local list = rows(ns.Browse.page.stack, "group")
    T.eq(#list, 3)
    T.eq(texts(list), "Gorrak Stonefist | Sela | Ularanu Seachaser", "each row leads with its leader: the group first (alone), then solo players")
    T.eq(texts(list, "sub"), "Ragefire Chasm · Westfall · Relaxed | Wailing Caverns · The Barrens | Ragefire Chasm",
        "then what they're doing, where and how")
    T.eq(list[2].spec.result.leader.name, "Sela", "solo players newest first: Sela listed 40 s ago, before 20 min")
    -- The group's five slots: filled when taken, rings when open.
    local open = 0
    for _, b in ipairs(list[1].badges) do if b:IsShown() and b.art:GetAlpha() < 1 then open = open + 1 end end
    T.eq(open, 2, "two damage places open")
    T.eq(list[1].age:GetText(), "", "the age moved to the tooltip")
    T.eq(list[3].age:GetText(), "")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a wide window puts groups and solo players side by side", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local stack = ns.Browse.page.stack
    local list = rows(stack, "group")
    T.truthy(#list > 0 and list[1].col ~= nil, "side by side at Find a group's own width")
    -- The fake game has no layout: the list's width is given, as a grip drag would.
    stack.scroll.GetWidth = function() return ns.Browse.SPLIT_W + 40 end
    ns.Browse.Render(nil, true)
    list = rows(stack, "group")
    T.eq(#list, 3)
    T.eq(list[1].col, 1, "the group on the left")
    T.eq(list[2].col, 2, "solo players on the right")
    T.eq(list[3].col, 2)
    T.near(list[2].colY, list[1].colY, 0.5, "both lists start at the same height")
    local half = math.floor((stack:Width() - DaylightUI.Win.Parts.GAP) / 2)
    T.near(list[1]:GetWidth(), half, 0.5, "each half the list")
    T.near(stack.height, list[3].colY + list[3]:GetHeight(), 0.5, "the list as tall as its taller column")
    -- Mid-drag it switches as the list crosses the width, and only then refills.
    local renders, render = 0, ns.Browse.Render
    ns.Browse.Render = function(...) renders = renders + 1; return render(...) end
    stack.scroll.GetWidth = function() return ns.Browse.SPLIT_W + 60 end
    ns.Window.Resized(nil, nil, true)
    T.eq(renders, 0, "still wide: the rows only stretch")
    stack.scroll.GetWidth = function() return ns.Browse.SPLIT_W - 40 end
    ns.Window.Resized(nil, nil, true)
    T.eq(renders, 1, "narrow: one refill right away")
    T.falsy(rows(stack, "group")[2].col, "back to one column while still dragging")
    ns.Window.Resized(nil, nil, true)
    T.eq(renders, 1, "no more refills while it stays narrow")
    ns.Browse.Render = render
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: on a controller Y refreshes Find a group, the menu button opens the gear's options", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "find")
    local function entry(key)
        for _, e in ipairs(f.padKeys) do
            if e.key == key and (not e.when or e.when()) then return e end
        end
    end
    local before = #LW.Calls("Search")
    stub.Key(function() entry("Y").run() end)
    T.eq(#LW.Calls("Search"), before + 1, "searched again")
    T.isnil(entry("X"), "no X on Find a group")
    entry("MENU_RIGHT").run()
    T.eq(DaylightUI.Widgets.menuOwner, f.gear, "the gear's menu, under the gear")
    DaylightUI.Widgets.CloseMenu()
    tab(ns, "list")
    T.isnil(entry("X"), "nothing ticked: nothing to list")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: picking Razorfen Kraul from All activities got "blocked UNKNOWN()"
-- from C_LFGList.Search under the menu click. The category's search already holds
-- every activity's groups, so a pick only narrows the list with no second search.
T.test("lfg: picking an activity narrows the list without searching again", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local before = #LW.Calls("Search")
    ns.Browse.page.act:Click()
    local wc
    for i = 1, 6 do
        local r = DaylightUI.Widgets.MenuRow(i)
        if r and r:IsShown() and string.find(r.text:GetText() or "", "Wailing Caverns", 1, true) then wc = r end
    end
    T.truthy(wc, "Wailing Caverns in the menu")
    wc:Click()
    T.eq(#LW.Calls("Search"), before, "no second search")
    T.eq(texts(rows(ns.Browse.page.stack, "group")), "Sela", "only Sela is listed for Wailing Caverns")
    T.eq(ns.Browse.page.act.text:GetText(), "Wailing Caverns")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: hovering a group shows the whole party", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local tip = recordTips()
    local row = rows(ns.Browse.page.stack, "group")[1]
    row:GetScript("OnEnter")(row)
    local text = table.concat(tip.lines, "\n")
    T.truthy(text:find("Ragefire Chasm", 1, true), text)
    T.truthy(text:find("Gorrak Stonefist", 1, true) and text:find("Mira Dawnsong", 1, true) and text:find("Tuk", 1, true), text)
    T.truthy(text:find("need dps", 1, true), "the leader's note")
    T.truthy(text:find("Open spot", 1, true), "the places still open")
    T.truthy(text:find("Relaxed", 1, true), "its playstyle")
    T.truthy(row.sub:GetText():find("Relaxed", 1, true), "on the row too, at a glance")
end)

-- The server hands a player listed alone a party role of damage whatever they listed as
-- (seen in game: a druid listed only as healer). The game's own tooltip shows the roles
-- they listed for a solo player and never that party role.
T.test("lfg: a player listed alone shows only the roles they listed", function()
    local ns = load({ results = { { id = 50, activityIDs = { 798 }, age = 60, comment = "",
        members = { { name = "Zilda Bear", classFilename = "DRUID", level = 57, assignedRole = "DAMAGER",
            lfgRoles = { tank = false, healer = true, dps = false } } } } } })
    open(ns)
    tab(ns, "find")
    local tip = recordTips()
    local row = rows(ns.Browse.page.stack, "group")[1]
    row:GetScript("OnEnter")(row)
    local text = table.concat(tip.lines, "\n")
    local W = DaylightUI.Widgets
    T.truthy(text:find("Zilda Bear", 1, true), text)
    T.truthy(text:find(W.RoleText("HEALER"), 1, true), "the role they listed: " .. text)
    T.falsy(text:find(W.RoleText("DAMAGER"), 1, true), "no damage icon they never listed: " .. text)
end)

T.test("lfg: the leader's zone shows on the row, the tooltip and the card", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local tip = recordTips()
    local list = rows(ns.Browse.page.stack, "group")
    local row, solo = list[1], list[2]
    T.truthy(row.sub:GetText():find("Westfall", 1, true), row.sub:GetText())
    T.truthy(solo.sub:GetText():find("The Barrens", 1, true), "a player listed alone is their own leader: " .. solo.sub:GetText())
    row:GetScript("OnEnter")(row)
    T.truthy(table.concat(tip.lines, "\n"):find("Zone = Westfall", 1, true), "in the tooltip")
    T.falsy(ns.Browse.results[3].leader.zone, "no zone from the client: no word for it")
    ns.Browse.Toggle(ns.Browse.results[1].id)
    frame(20)
    local lines = card(ns.Browse.page.detail)
    T.eq(lines.Zone, "Westfall", "the leader's zone on the card")
    T.falsy(lines["In the group"]:find("Westfall", 1, true), "the zone is the leader's alone")
end)

-- The row is calm: only the playstyle keeps its color on the tan line; the level is
-- tan beside the name, the zone tan too.
T.test("lfg: only the playstyle keeps its color on the tan line; the note has its own line", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local Style, Hex = DaylightUI.Style, DaylightUI.Win.Parts.Hex
    local list = rows(ns.Browse.page.stack, "group")
    local row, quiet = list[1], list[3]
    local sub = row.sub:GetText()
    T.eq(row.level:GetText(), "15", "the level beside the name, not on the line")
    T.falsy(sub:find(Hex({ Style.Accent() }), 1, true), "nothing in the accent: " .. sub)
    T.falsy(sub:find(Hex(Style.INK.WARN), 1, true), "the zone is tan like the rest: " .. sub)
    T.truthy(sub:find("Westfall", 1, true), "the zone: " .. sub)
    T.truthy(sub:find(Hex(Style.INK.GOOD) .. "Relaxed|r", 1, true), "the playstyle: " .. sub)
    T.falsy(sub:find("need dps", 1, true), "the note left the sub line")
    T.eq((row.note:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "need dps", "the note")
    T.truthy(row.note:IsShown())
    T.eq(row:GetHeight(), ns.Rows.GROUP_NOTE, "a note makes the row taller")
    T.falsy(quiet.note:IsShown(), "no note, no line")
    T.eq(quiet:GetHeight(), ns.Rows.GROUP)
    T.eq(ns.Data.PlaystyleInk(1), Style.INK.GOOD)
    T.eq(ns.Data.PlaystyleInk(3), Style.INK.DAMAGE)
    T.eq(ns.Data.PlaystyleInk(4), Style.INK.MONEY)
    T.eq(ns.Data.PlaystyleInk(nil), nil)
end)

T.test("lfg: a secret or empty zone is left out", function()
    local ns = load()
    local real = C_LFGList.GetSearchResultPlayerInfo
    for _, z in ipairs({ stub.Secret("Westfall"), "" }) do
        C_LFGList.GetSearchResultPlayerInfo = function(id, i)
            local m = real(id, i)
            if m then m.areaName = z end
            return m
        end
        T.falsy(ns.Data.Result(17).leader.zone)
    end
    C_LFGList.GetSearchResultPlayerInfo = real
end)

T.test("lfg: the client refuses a new listing without a playstyle (never sent by ours)", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local acts = rows(L.page.stack, "act")
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    stub.Key(L.Post)
    T.eq(#LW.Calls("CreateListing"), 0, "List me waits for a playstyle")
    T.isnil(ns.Data.Entry())
end)

-- Seen in game: right after List me the server's search can come back without the
-- listing just made, so Find showed everyone but you until Refresh. Your own listing
-- is known without asking the server, so it shows at once, once.
local function mineRows(ns)
    local out = {}
    for _, b in ipairs(rows(ns.Browse.page.stack, "group")) do
        if b.spec.result and b.spec.result.mine then out[#out + 1] = b end
    end
    return out
end

T.test("lfg: a new listing shows on Find even when the game's search missed it", function()
    local ns = load({ lag = true })
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local acts = rows(L.page.stack, "act")
    local listed = acts[1].name:GetText()
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    L.PickStyle(2)
    stub.Key(L.Post)
    frame(20)
    T.eq(ns.Window.page, "find", "the window went to Find a group")
    local mine = mineRows(ns)
    T.eq(#mine, 1, "your listing is on the list without a Refresh")
    T.truthy(mine[1].spec.sub:find(listed, 1, true), "it names the activity you listed")
    T.truthy(mine[1].spec.lead:find(DaylightUI.UnitName("player"), 1, true), "it leads with you")
    T.truthy(mine[1].spec.sub:find("Barrens", 1, true), "and where you are")
    -- Its card still offers Edit and Unlist.
    click(mine[1])
    frame(20)
    local _, buttons = card(ns.Browse.page.detail)
    T.eq(table.concat(buttons, ","), "Edit listing,Unlist", "the card offers Edit and Unlist")
    -- The server catches up: a Refresh brings the real one, never two.
    LW.state.lag = false
    tab(ns, "list")
    stub.Key(L.Post)   -- an update puts it in the server's results
    frame(20)
    tab(ns, "find")
    stub.Key(function() ns.Browse.page.refresh:GetScript("OnClick")(ns.Browse.page.refresh) end)
    frame(20)
    T.eq(#mineRows(ns), 1, "one row for your listing after the real one arrives")
    -- Unlisted: gone at once.
    stub.Key(L.Unlist)
    frame(20)
    T.eq(#mineRows(ns), 0, "no row once you unlist")
end)

T.test("lfg: a new listing shows on Find even when the game's search never answers", function()
    local ns = load({ lag = true })
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local acts = rows(L.page.stack, "act")
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    L.PickStyle(1)
    local fire = stub.FireEvent
    stub.FireEvent = function(e, ...) if e ~= "LFG_LIST_SEARCH_RESULTS_RECEIVED" then return fire(e, ...) end end
    stub.Key(L.Post)
    frame(20)
    stub.FireEvent = fire
    stub.Advance(ns.Browse.WAIT + 1)
    frame(5)
    T.falsy(ns.Browse.searching, "gave up waiting")
    T.eq(#mineRows(ns), 1, "your listing shows anyway")
end)

-- After a new listing the game searches only that listing's activities, and an
-- addon can't search without a click. Find says so, and one click on its button
-- shows every group of the category. In game it showed "All activities" over only
-- three Stockades groups.
local function listedIDs(ns) return table.concat(ns.Data.Entry().activityIDs, ",") end

T.test("lfg: after listing, Find names what was searched; Refresh keeps it, Show all searches the whole category", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local acts = rows(L.page.stack, "act")
    local listed = acts[1].name:GetText()
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    L.PickStyle(1)
    stub.Key(L.Post)
    frame(20)
    local B = ns.Browse
    T.eq(#LW.Calls("GameSearch"), 1, "the game searched your listing's activity")
    T.eq(B.page.act.text:GetText(), listed, "the activity button names what was searched, not All activities")
    T.eq(B.page.refresh.text:GetText(), "Refresh", "Refresh never changes its meaning")
    T.truthy(B.page.all and B.page.all:IsShown(), "Show all, its own button, while narrowed")
    local before = #rows(B.page.stack, "group")
    stub.Key(function() B.page.refresh:GetScript("OnClick")(B.page.refresh) end)
    frame(20)
    local s = LW.Calls("Search")
    T.eq(table.concat(s[#s][2], ","), listedIDs(ns), "Refresh searches what's shown again")
    T.eq(B.page.act.text:GetText(), listed, "still narrowed")
    stub.Key(function() B.page.all:GetScript("OnClick")(B.page.all) end)
    frame(20)
    s = LW.Calls("Search")
    T.eq(#s[#s][2], #ns.Data.Filtered(2), "every activity of the category")
    T.eq(B.page.act.text:GetText(), "All activities")
    T.truthy(#rows(B.page.stack, "group") > before, "the other groups show")
end)

T.test("lfg: a search the game never answers stops saying Searching... and says it failed", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local B = ns.Browse
    LW.state.silentSearch = true
    stub.Key(function() B.Refresh() end)
    T.eq(B.page.note:GetText(), "Searching...")
    T.truthy(B.page.seek:IsShown(), "the bar")
    stub.RunTimers()
    T.falsy(B.searching, "no longer waiting")
    T.eq(B.page.note:GetText(), "The search failed. Try Refresh.")
    T.falsy(B.page.seek:IsShown())
    LW.state.silentSearch = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Unlisting from your own opened row on Find removes the row at once, without
-- needing Refresh.
T.test("lfg: unlisting from Find takes your row away at once", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local acts = rows(L.page.stack, "act")
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    L.PickStyle(1)
    stub.Key(L.Post)
    frame(20)
    local B = ns.Browse
    local function mine()
        for _, b in ipairs(rows(B.page.stack, "group")) do if b.spec.result.mine then return b end end
    end
    T.truthy(mine(), "your listing shows")
    B.Toggle(99)
    frame(20)
    local _, buttons = card(B.page.detail)
    T.eq(buttons[2], "Unlist")
    local b = B.page.detail.buttons[2]
    b:GetScript("OnClick")(b)
    frame(20)
    T.eq(#LW.Calls("RemoveListing"), 1)
    T.isnil(mine(), "your row is gone without a Refresh")
    T.isnil(B.open, "nothing of yours left open")
end)

T.test("lfg: a click opens the group's card beside the list: Whisper the leader, no Invite for a group", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "find")
    local row = rows(ns.Browse.page.stack, "group")[1]
    local narrow = f:GetWidth()
    click(row)
    T.eq(ns.Browse.open, 17)
    local d = ns.Browse.page.detail
    T.truthy(d:IsOpen() and d.frame:IsShown(), "opened")
    T.near(f:GetWidth(), narrow + ns.Window.Span(), 0.5, "the window made room for it")
    local lines, buttons = card(d)
    T.eq(d.frame.title:GetText(), "Gorrak Stonefist")
    T.truthy(lines.Activity and lines.Activity:find("Deadmines", 1, true) or lines.Activity, "the activity")
    T.truthy(lines["In the group"]:find("Mira Dawnsong", 1, true), "who is in")
    T.truthy(lines["In the group"]:find("Open spot", 1, true), "what is still open")
    T.eq(lines.Playstyle, "Relaxed")
    T.truthy(lines.Note and lines.Note:find("need dps", 1, true), "the leader's note")
    T.eq(table.concat(buttons, ","), "Whisper", "only a player listed alone can be invited: no Invite here")
    local asked = whispers()
    d.buttons[1]:GetScript("OnClick")(d.buttons[1])
    T.eq(asked[1], "Whisper Gorrak Stonefist", "Daylight UI's own box asks for the words")
    T.eq(#LW.Calls("SendTell"), 0, "the game's chat box is never opened from here")
    T.truthy(row.pick:IsShown(), "the row is the picked one")
    -- Clicked again: the card closes and the window goes back.
    click(row)
    T.isnil(ns.Browse.open)
    T.falsy(d:IsOpen())
    T.near(f:GetWidth(), narrow, 0.5, "the room is given back")
    T.falsy(row.pick:IsShown())
end)

-- With one group picked, clicking another moves the card to it.
T.test("lfg: another group clicked takes the card, a refill midway or not", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local list = rows(ns.Browse.page.stack, "group")
    click(list[1])
    T.eq(ns.Browse.open, 17)
    list = rows(ns.Browse.page.stack, "group")
    click(list[2])
    LW.Update(17, {})
    frame(20)
    T.truthy(ns.Browse.open and ns.Browse.open ~= 17, "the second one picked")
    local d = ns.Browse.page.detail
    T.truthy(d:IsOpen(), "still one card")
    T.eq(d.frame.title:GetText(), ns.Browse.shown[ns.Browse.open].leader.name)
    local picked = 0
    for _, b in ipairs(rows(ns.Browse.page.stack, "group")) do if b.pick:IsShown() then picked = picked + 1 end end
    T.eq(picked, 1, "one row picked")
end)

T.test("lfg: a player listed alone can be invited", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local solo = rows(ns.Browse.page.stack, "group")[3]
    click(solo)
    local d = ns.Browse.page.detail
    local lines, buttons = card(d)
    T.eq(table.concat(buttons, ","), "Invite,Whisper")
    T.truthy(lines["Can be"], "the roles they can fill")
    d.buttons[1]:GetScript("OnClick")(d.buttons[1])
    T.eq(LW.Calls("InviteUnit")[1][1], "Ularanu Seachaser")
end)

T.test("lfg: Who offers Invite only when it can work", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    local d = ns.Who.page.detail
    local function buttons() local _, b = card(d); return table.concat(b, ",") end
    click(rows(ns.Who.page.stack, "person")[1])
    T.eq(buttons(), "Whisper,Invite", "alone: you may invite")
    LW.Group(3, false)
    frame(2)
    T.eq(buttons(), "Whisper", "joining a group you don't lead: the open card drops Invite at once")
    LW.Group(3, true)
    frame(2)
    T.eq(buttons(), "Whisper,Invite", "made leader: Invite again")
end)

T.test("lfg: List yourself lends the game's note box into ours and gives it back", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    T.eq(LFGListingComment:GetParent(), page.noteBox, "the game's box sits in ours")
    local roles = {}
    for _, b in ipairs(page.roleChips) do if b:IsShown() then roles[#roles + 1] = b.text:GetText() end end
    T.eq(#roles, 3, "any role, whatever the class or spec: the game's page offers all three")
    -- Compact enough to show many dungeons: the words over their controls, the note the window's
    -- last block.
    local oy
    for n = 1, page.stack.scroll:GetNumPoints() do
        local p, _, _, _, py = page.stack.scroll:GetPoint(n)
        if p == "TOPLEFT" then oy = py end
    end
    T.truthy(-oy <= 360, "the activities start high: " .. tostring(-oy))
    T.isnil(page.rolesHead, "no word over the role buttons")
    local _, _, _, rx, ry = page.roleChips[1]:GetPoint(1)
    T.eq(rx, ns.Listing.EDGE + ns.Listing.IN, "the buttons start at the panel's edge")
    T.eq(page.noteBox:GetPoint(1), "TOPLEFT", "the note box is the panel's last row")
    T.truthy(-select(5, page.noteBox:GetPoint(1)) > -ry, "under the roles")
    ns.Window.Close()
    frame(20)
    T.eq(LFGListingComment:GetParent(), LFGListingFrame.ActivityView, "given back")
    T.falsy(DaylightUI.Win.IsOpen(f))
end)

-- What the voice chat menu offers, and the pick a click on it makes.
local function voiceMenu(page)
    local W = DaylightUI.Widgets
    local was, got = W.OpenMenu, {}
    W.OpenMenu = function(_, keys, values, current, pick) got = { keys = keys, values = values, current = current, pick = pick } end
    page.voice:GetScript("OnClick")(page.voice)
    W.OpenMenu = was
    return got
end

T.test("lfg: List yourself has a voice chat menu with the game's words, in the game's order, Discord only while it is on", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    T.truthy(page.voice:IsShown() and page.voiceHead:IsShown(), "a menu button with its word over it")
    T.eq(page.voice.text:GetText(), "None", "starts on None")
    local m = voiceMenu(page)
    local words = {}
    for _, k in ipairs(m.keys) do words[#words + 1] = m.values[k] end
    T.eq(table.concat(words, ", "), "None, Discord, Voice chat (Legacy), Other", "None, Discord, Legacy, Other")
    local off = load({ discord = false })
    open(off)
    tab(off, "list")
    local m2 = voiceMenu(off.Listing.page)
    local w2 = {}
    for _, k in ipairs(m2.keys) do w2[#w2 + 1] = m2.values[k] end
    T.eq(table.concat(w2, ", "), "None, Voice chat (Legacy), Other", "no Discord while the game has it off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the voice chat pick goes with the listing, and voiceProvider is written only when it goes out", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local page = L.page
    local acts = rows(page.stack, "act")
    acts[2]:GetScript("OnClick")(acts[2], "LeftButton")
    local comp = chipOf(page.styleChips, "Competitive")
    comp:GetScript("OnClick")(comp)
    local m = voiceMenu(page)
    m.pick(2)
    T.eq(page.voice.text:GetText(), "Discord", "the button says the pick")
    T.eq(GetCVar("voiceProvider"), "0", "picking in the menu writes nothing")
    -- The game's own provider ids go out, as its page writes them, not typed-in numbers.
    local wrote, was = {}, _G.SetCVar
    _G.SetCVar = function(k, v) if k == "voiceProvider" then wrote[#wrote + 1] = v end return was(k, v) end
    stub.Key(function() page.foot.buttons[1]:GetScript("OnClick")(page.foot.buttons[1]) end)
    T.eq(LW.Calls("CreateListing")[1][1].voiceMode, 2, "Discord went with the listing")
    T.eq(GetCVar("voiceProvider"), "1", "List me with Discord: 1")
    T.eq(wrote[1], Enum.VoiceProviderID.Discord, "written as Enum.VoiceProviderID.Discord")
    frame(20)
    T.eq(L.voice, 2, "read back from the listing")
    tab(ns, "list")
    T.truthy(page.foot.buttons[1].spec.off, "nothing changed: Update waits")
    voiceMenu(page).pick(1)
    T.falsy(page.foot.buttons[1].spec.off, "another voice chat: Update is ready")
    stub.Key(function() page.foot.buttons[1]:GetScript("OnClick")(page.foot.buttons[1]) end)
    T.eq(LW.Calls("UpdateListing")[1][1].voiceMode, 1, "sent with the update")
    T.eq(GetCVar("voiceProvider"), "0", "Legacy: 0")
    T.eq(wrote[2], Enum.VoiceProviderID.Legacy, "written as Enum.VoiceProviderID.Legacy")
    _G.SetCVar = was
    frame(20)
    voiceMenu(page).pick(3)
    stub.Key(function() page.foot.buttons[1]:GetScript("OnClick")(page.foot.buttons[1]) end)
    T.eq(LW.Calls("UpdateListing")[2][1].voiceMode, 3)
    T.eq(GetCVar("voiceProvider"), "0", "Other leaves it alone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: voice chat starts from the voice channel you are in, and Clear and a listing without one say None", function()
    local want = { [false] = "None", discord = "Discord", legacy = "Voice chat (Legacy)" }
    for _, ch in ipairs({ false, "discord", "legacy" }) do
        local ns = load({ channel = ch or nil })
        open(ns)
        tab(ns, "list")
        T.eq(ns.Listing.page.voice.text:GetText(), want[ch], "channel " .. tostring(ch))
    end
    local ns = load({ channel = "discord" })
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    voiceMenu(L.page).pick(3)
    local acts = rows(L.page.stack, "act")
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")   -- Clear waits until something is ticked
    L.page.foot.buttons[2]:GetScript("OnClick")(L.page.foot.buttons[2])
    frame(2)
    T.eq(L.page.voice.text:GetText(), "None", "Clear sets None, as the game's page does")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the voice chat start is taken again each time the page opens, until something is picked", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    T.eq(L.page.voice.text:GetText(), "None", "no channel: None")
    -- Joining a voice channel later shows on the next visit, as the game's page does.
    LW.state.channel = "discord"
    tab(ns, "find")
    tab(ns, "list")
    T.eq(L.page.voice.text:GetText(), "Discord", "the channel you joined")
    LW.state.channel = "legacy"
    tab(ns, "find")
    tab(ns, "list")
    T.eq(L.page.voice.text:GetText(), "Voice chat (Legacy)", "and the one after it")
    -- A pick is kept: leaving the channel no longer changes it.
    voiceMenu(L.page).pick(3)
    LW.state.channel = nil
    tab(ns, "find")
    tab(ns, "list")
    T.eq(L.page.voice.text:GetText(), "Other", "a pick stays")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: tick an activity, write a note, List me: listed, and Find a group shows yours first", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "list")
    local L = ns.Listing
    T.truthy(L.page.foot.buttons[1].spec.off, "nothing ticked: List me waits")
    local acts = rows(L.page.stack, "act")
    T.eq(texts(acts), "Wailing Caverns | Ragefire Chasm", "lowest level first (12-25, 13-18)")
    acts[2]:GetScript("OnClick")(acts[2], "LeftButton")
    LW.Type("hello")
    frame(2)
    T.truthy(L.page.foot.buttons[1].spec.off, "no playstyle yet")
    T.eq(L.page.why:GetText(), "Select Playstyle (required)", "the game's words")
    for _, b in ipairs(L.page.styleChips) do T.falsy(b.active, "none lit until one is picked") end
    -- A button for each of the four playstyles, and clicking one lights it.
    local styles = {}
    for _, b in ipairs(L.page.styleChips) do if b:IsShown() then styles[#styles + 1] = b.text:GetText() end end
    T.eq(table.concat(styles, ", "), "Learning, Relaxed, Competitive, Carry Offered")
    local comp = chipOf(L.page.styleChips, "Competitive")
    comp:GetScript("OnClick")(comp)
    T.truthy(chipOf(L.page.styleChips, "Competitive").active, "picked")
    T.falsy(L.page.foot.buttons[1].spec.off, "something ticked, a playstyle picked")
    T.eq(L.page.foot.buttons[1].text:GetText(), "List me")
    stub.Key(function() L.page.foot.buttons[1]:GetScript("OnClick")(L.page.foot.buttons[1]) end)
    local made = LW.Calls("CreateListing")[1][1]
    T.eq(table.concat(made.activityIDs, ","), "798")
    T.eq(made.generalPlaystyle, 3, "Competitive goes with it")
    T.eq(LW.Calls("SetRoles")[1][1].dps, true, "your roles saved with it")
    frame(20)
    T.eq(f.tab, "find", "the window goes to Find a group")
    T.truthy(f.sub:GetText():find("Ragefire Chasm", 1, true), "the header says what you're listed for")
    local list = rows(ns.Browse.page.stack, "group")
    T.truthy(list[1].sub:GetText():find("Your listing", 1, true), "yours first")
    T.eq(ns.Data.Entry().comment, "hello", "the note came from the game's box")
    T.isnil(blocked(), tostring(blocked()))
end)

-- A player listed for "Lava run BRD" and nobody saw the note: the game's page grays
-- the note box out for an account without an authenticator, and ours left it open.
T.test("lfg: no authenticator: the note box is grayed out with the game's words, as on the game's page", function()
    local ns = load({ secured = false })
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local box = LFGListingComment.EditBox
    T.falsy(box:IsEnabled(), "grayed out, like the game's own page")
    LW.Type("Lava run BRD")
    T.eq(LW.Note() or "", "", "nothing typed into a note that would never be posted")
    T.eq(box.Instructions:GetText(), LFG_AUTHENTICATOR_DESCRIPTION_BOX, "the game's words in the box")
    T.eq(L.page.why:GetText(), LFG_AUTHENTICATOR_DESCRIPTION_BOX, "and in full above the footer")
    T.truthy(L.page.why:IsShown())
    local acts = rows(L.page.stack, "act")
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    L.page.styleChips[2]:GetScript("OnClick")(L.page.styleChips[2])
    frame(2)
    T.falsy(L.page.foot.buttons[1].spec.off, "listing without a note still works")
    -- A category that needs a note can't be listed at all.
    L.PickCat(120)
    frame(2)
    T.eq(L.page.why:GetText(), LFG_AUTHENTICATOR_DESCRIPTION_BOX)
    -- Given back, the game's page decides for itself again.
    ns.Window.Close()
    frame(20)
    T.eq(LFGListingComment:GetParent(), LFGListingFrame.ActivityView, "given back")
end)

T.test("lfg: the reason List me is off has a row under the note, and the list moves down for it", function()
    local ns = load({ secured = false })
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local page = L.page
    local function y(f) return select(5, f:GetPoint(1)) end
    T.truthy(page.why:IsShown(), "the authenticator words")
    T.truthy(y(page.why) < y(page.noteBox), "under the note box")
    local withWhy = -y(page.stack.scroll)
    T.truthy(-y(page.why) + page.why:GetHeight() <= withWhy, "inside the panel, above the list")
    local ns2 = load()
    open(ns2)
    tab(ns2, "list")
    T.falsy(ns2.Listing.page.why:IsShown(), "nothing to say")
    T.truthy(-y(ns2.Listing.page.stack.scroll) < withWhy, "the list starts higher without it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: with an authenticator the note box stays open and keeps the game's hint", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    T.truthy(LFGListingComment.EditBox:IsEnabled())
    T.eq(LFGListingComment.EditBox.Instructions:GetText(), DESCRIPTION_OF_YOUR_GROUP)
    T.falsy(ns.Listing.page.why:IsShown(), "nothing to warn about")
end)

T.test("lfg: List yourself sorts activities by level or A to Z from one button, and keeps the pick", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local sort = L.page.sort
    T.eq(texts(rows(L.page.stack, "act")), "Wailing Caverns | Ragefire Chasm", "by level at first")
    T.eq(sort.text:GetText(), "Sort: Level")
    -- At the right end of the categories' row, inside the panel.
    local _, _, _, _, sortTop = sort:GetPoint(1)
    local _, _, _, _, panelTop = L.page.saved:GetPoint(1)
    T.truthy(-sortTop < -panelTop + L.page.saved:GetHeight(), "inside the panel")
    T.eq(sortTop, select(5, L.page.catChips[1]:GetPoint(1)), "on the categories' first row")
    T.truthy(select(4, sort:GetPoint(1)) <= 0, "anchored at the right end")
    sort:GetScript("OnClick")(sort)
    frame(5)
    T.eq(DaylightUI:Get("GroupFinder", "activitySort"), "name", "saved")
    T.eq(texts(rows(L.page.stack, "act")), "Ragefire Chasm | Wailing Caverns", "A to Z")
    T.eq(sort.text:GetText(), "Sort: Name", "one click flips it")
    -- Find's activity menu follows the same order.
    T.eq(ns.Data.Groups(2)[1].acts[1].name, "Ragefire Chasm")
    sort:GetScript("OnClick")(sort)
    frame(5)
    T.eq(DaylightUI:Get("GroupFinder", "activitySort"), "level")
    T.eq(sort.text:GetText(), "Sort: Level", "and back")
end)

T.test("lfg: the playstyle picked last is there again after a reload", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    L.page.styleChips[3]:GetScript("OnClick")(L.page.styleChips[3])
    T.eq(DaylightUI:Get("GroupFinder", "playstyle"), 3, "saved")
    L.style = nil   -- a reload: the page starts from the saved pick
    tab(ns, "find")
    tab(ns, "list")
    T.eq(L.style, 3, "Competitive again")
    T.truthy(L.page.styleChips[3].active, "its button lit")
    T.falsy(L.page.styleChips[1].active)
end)

T.test("lfg: listed, the page offers Update and Unlist", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    local acts = rows(L.page.stack, "act")
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    L.PickStyle(1)
    stub.Key(L.Post)
    frame(20)
    L.style = nil   -- a new session, so the page reads it back from your listing
    tab(ns, "list")
    T.truthy(ns.Window.frame.sub:GetText():find("Listed", 1, true), "the header says you're listed")
    T.eq(L.style, 1, "your listing's playstyle")
    T.eq(L.page.foot.buttons[1].text:GetText(), "Update")
    T.truthy(L.page.foot.buttons[1].spec.off, "nothing changed yet")
    acts = rows(L.page.stack, "act")
    acts[2]:GetScript("OnClick")(acts[2], "LeftButton")
    T.falsy(L.page.foot.buttons[1].spec.off, "a change")
    local kits, wasKit, wasPlay = {}, _G.SOUNDKIT, _G.PlaySound
    _G.SOUNDKIT = { PVP_ENTER_QUEUE = 8458, LFG_DENIED = 17341 }
    _G.PlaySound = function(kit) kits[#kits + 1] = kit end
    stub.Key(L.Post)
    T.eq(table.concat(LW.Calls("UpdateListing")[1][1].activityIDs, ","), "798,799")
    T.eq(LW.Calls("UpdateListing")[1][1].generalPlaystyle, 1, "kept on an update")
    frame(20)
    T.deq(kits, { 8458 }, "the game's sound for an update: only its own button plays it")
    L.PickStyle(4)
    T.falsy(L.page.foot.buttons[1].spec.off, "another playstyle is a change")
    frame(20)
    T.eq(L.page.foot.buttons[2].text:GetText(), "Unlist")
    L.page.foot.buttons[2]:GetScript("OnClick")(L.page.foot.buttons[2])
    frame(20)
    _G.SOUNDKIT, _G.PlaySound = wasKit, wasPlay
    T.eq(#LW.Calls("RemoveListing"), 1)
    T.deq(kits, { 8458, 17341 }, "and for taking it down")
    T.eq(ns.Window.frame.sub:GetText(), "Not listed")
end)

T.test("lfg: in a group you don't lead, the listing is the leader's", function()
    local ns = load()
    open(ns)
    LW.Group(3, false)
    tab(ns, "list")
    local L = ns.Listing
    T.truthy(L.page.locked:IsShown())
    T.truthy(L.page.foot.buttons[1].spec.off)
    T.truthy(L.page.roleChips[1]:IsShown(), "your own role is yours to pick, leader or not")
end)

-- The game's solo role buttons (Blizzard_LFGVanilla_Listing.xml). Each toggles on
-- its own, all three for every class. A role not recommended only looks dimmed.
T.test("lfg: alone you list as several roles, any you like", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    local function click(i) page.roleChips[i]:GetScript("OnClick")(page.roleChips[i]) end
    T.truthy(page.roleChips[3].active, "damage, as saved")
    T.truthy(page.roleChips[1]:IsShown(), "tank shows though your spec isn't one")
    click(1)
    T.truthy(page.roleChips[1].active, "tank, though a shaman isn't advised to")
    T.truthy(page.roleChips[3].active, "damage stays on")
    T.deq(C_LFGListRoles.GetRoles(), { tank = true, healer = false, dps = true }, "the game has both")
    click(3)
    click(1)
    T.falsy(page.roleChips[3].active)
    T.truthy(page.roleChips[1].active, "never the last one off")
end)

T.test("lfg: a role the game won't take goes back off", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    LW.state.rolesRefused = true
    page.roleChips[2]:GetScript("OnClick")(page.roleChips[2])
    frame(2)
    T.falsy(page.roleChips[2].active, "the game's own revert")
    T.truthy(page.roleChips[3].active)
end)

T.test("lfg: alone in an instance group, the solo roles stay", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    LW.state.instanceGroup = true
    page.roleChips[2]:GetScript("OnClick")(page.roleChips[2])
    T.truthy(page.roleChips[2].active)
    T.truthy(page.roleChips[3].active)
    T.eq(#LW.Calls("UnitSetRole"), 0)
end)

-- The game's listing page (LFGListingRoleDropdown_SetupDropdown). In a group your
-- role is a single pick through UnitGroupRolesAssigned / UnitSetRole, not the solo three.
T.test("lfg: in a group you pick your one role, leader or not", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    LW.Group(3, true)
    frame(2)
    local L = ns.Listing
    local page = L.page
    T.truthy(page.roleChips[1]:IsShown(), "the leader has the role row")
    T.truthy(page.roleChips[1]:IsShown(), "tank too: the game's menu has all three")
    T.truthy(page.roleChips[2]:IsShown(), "healer")
    T.truthy(page.roleChips[3]:IsShown(), "damage")
    T.falsy(page.roleChips[2].active, "no role yet: nothing lit, though alone you ticked damage")
    T.falsy(page.roleChips[3].active, "no role yet: nothing lit, though alone you ticked damage")
    stub.Key(function() page.roleChips[2]:GetScript("OnClick")(page.roleChips[2]) end)
    frame(2)
    T.eq(LW.Calls("UnitSetRole")[1][2], "HEALER")
    T.truthy(page.roleChips[2].active, "healer lit once the game says so")
    stub.Key(function() page.roleChips[3]:GetScript("OnClick")(page.roleChips[3]) end)
    frame(2)
    T.falsy(page.roleChips[2].active, "one role: healer went off")
    T.truthy(page.roleChips[3].active)
    T.eq(#LW.Calls("SetRoles"), 0, "your solo roles stay as you left them")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "; "))
end)

-- Listed alone as a tank, you invite someone: the client makes everyone Damage as the
-- group forms, and the tank who listed came out as Damage.
T.test("lfg: listed as a tank, inviting someone keeps you the tank", function()
    load()
    LW.state.roles = { tank = true, healer = false, dps = false }
    LW.state.entry = { activityIDs = { 1 } }
    stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    LW.Group(2, true)
    LW.ClientRole("DAMAGER")
    T.eq(LW.state.role, "TANK", "the role you listed with, not the client's Damage")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "; "))
end)

T.test("lfg: the group role is left alone when it's one you listed, or one you pick", function()
    local ns = load()
    LW.state.roles = { tank = true, healer = false, dps = true }
    LW.state.entry = { activityIDs = { 1 } }
    stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    LW.Group(2, true)
    LW.ClientRole("DAMAGER")
    T.eq(LW.state.role, "DAMAGER", "Damage was one of yours")
    LW.ClientRole("HEALER")
    T.eq(LW.state.role, "TANK", "a role you didn't list goes back to one you did")
    stub.Key(function() ns.Listing.ToggleRole("HEALER") end)
    LW.ClientRole("HEALER")
    T.eq(LW.state.role, "HEALER", "your own pick stays")
end)

T.test("lfg: not listed, the client's group role stays; in a fight it waits", function()
    load()
    LW.state.roles = { tank = true, healer = false, dps = false }
    LW.Group(2, true)
    LW.ClientRole("DAMAGER")
    T.eq(#LW.Calls("UnitSetRole"), 0, "nothing listed: nothing to keep")
    LW.Group(1, true)
    LW.state.entry = { activityIDs = { 1 } }
    stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    stub.EnterCombat()
    LW.Group(2, true)
    LW.ClientRole("DAMAGER")
    T.eq(LW.state.role, "DAMAGER", "not in a fight")
    stub.LeaveCombat()
    T.eq(LW.state.role, "TANK", "right after it")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "; "))
end)

T.test("lfg: handed the lead with the page open, the list makes room and wakes", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    LW.Group(3, false)
    frame(2)
    local L = ns.Listing
    local function listTop()
        for n = 1, L.page.stack.scroll:GetNumPoints() do
            local p, _, _, _, y = L.page.stack.scroll:GetPoint(n)
            if p == "TOPLEFT" then return -y end
        end
    end
    local was = listTop()
    T.truthy(L.page.stack.used[1].spec.dim, "not yours to tick yet")
    LW.Group(3, true)
    stub.FireEvent("PARTY_LEADER_CHANGED")
    frame(2)
    T.truthy(L.page.styleChips[1]:IsShown(), "the playstyle buttons came")
    T.truthy(listTop() > was, "the list moved down under it")
    T.falsy(L.page.stack.used[1].spec.dim, "yours to tick now")
end)

T.test("lfg: Custom picks every activity and needs a note", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local L = ns.Listing
    L.PickCat(120)
    L.PickStyle(2)
    T.truthy(L.page.note:IsShown())
    T.truthy(L.page.foot.buttons[1].spec.off, "no note yet")
    T.truthy(L.page.why:GetText():find("note", 1, true), L.page.why:GetText())
    LW.Type("questing buddies")
    frame(2)
    T.falsy(L.page.foot.buttons[1].spec.off)
end)

T.test("lfg: Who asks who's your level and lists them; Whisper the one picked", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    T.eq(LW.Calls("SendWho")[1][1], "14")
    T.eq(LW.Calls("SetWhoToUi")[1][1], true, "the answers to our page while it shows")
    local list = rows(ns.Who.page.stack, "person")
    T.eq(#list, 2)
    T.truthy(list[2].name:GetText():find("Stormcallers", 1, true), "the guild")
    T.eq(list[2].value:GetText(), "Boulder Lode Mine")
    local d = ns.Who.page.detail
    T.falsy(d:IsOpen(), "no one picked: no card")
    local narrow = ns.Window.frame:GetWidth()
    click(list[1])
    T.truthy(d:IsOpen(), "a card for the one picked")
    T.near(ns.Window.frame:GetWidth(), narrow + ns.Window.Span(), 0.5)
    local lines, buttons = card(d)
    T.eq(d.frame.title:GetText(), "Daemon Process")
    T.eq(lines.Level, "14")
    T.eq(lines.Race, "Orc")
    T.eq(lines.Zone, "Agama'gor")
    T.falsy(lines.Guild, "no guild, no line for it")
    T.eq(table.concat(buttons, ","), "Whisper,Invite")
    local asked = whispers()
    d.buttons[1]:GetScript("OnClick")(d.buttons[1])
    T.eq(asked[1], "Whisper Daemon Process")
    T.eq(#LW.Calls("SendTell"), 0, "the game's chat box is never opened from here")
    list = rows(ns.Who.page.stack, "person")
    click(list[2])
    T.eq(d.frame.title:GetText(), "Lava Flows")
    T.eq(card(d).Guild, "Stormcallers")
    click(rows(ns.Who.page.stack, "person")[2])
    T.falsy(d:IsOpen(), "picked again: the card closes")
    T.near(ns.Window.frame:GetWidth(), narrow, 0.5)
    ns.Window.Close()
    frame(20)
    local calls = LW.Calls("SetWhoToUi")
    T.eq(calls[#calls][1], false, "given back to the game as ours closes")
end)

T.test("lfg: Who filters by race, class and zone in the /who itself, each a labeled drop-down", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    local W, page = ns.Who, ns.Who.page
    T.truthy(page.panel.fill:IsShown() and page.panel.edge:IsShown(), "the filters' panel with its side bar")
    local function top(f) for n = 1, f:GetNumPoints() do local pt, _, _, _, py = f:GetPoint(n); if pt == "TOPLEFT" then return py end end end
    T.truthy(-select(5, page.sortBy:GetPoint(1)) + page.sortBy:GetHeight() <= -top(page.panel) + page.panel:GetHeight(), "the drop-downs inside it")
    T.truthy(-top(page.stack.scroll) >= -top(page.panel) + page.panel:GetHeight(), "the list under it")
    -- Search and Reset: on the search box's row, in the panel, at its right end; Search the last.
    local function y(f) return select(5, f:GetPoint(1)) end
    T.eq(y(page.go), y(page.search), "Search on the search box's row")
    T.eq(select(5, page.reset:GetPoint(1)), 0, "Reset level with Search (centered on it)")
    T.truthy(-y(page.go) + page.go:GetHeight() <= -top(page.panel) + page.panel:GetHeight(), "inside the panel")
    T.eq(select(3, page.go:GetPoint(1)), "TOPRIGHT", "Search at the right end")
    T.eq(select(2, page.reset:GetPoint(1)), page.go, "Reset left of Search")
    T.eq(page.reset:GetPoint(1), "RIGHT")
    T.eq(page.raceLabel:GetText(), "Race")
    T.eq(page.classLabel:GetText(), "Class")
    T.eq(page.zoneLabel:GetText(), "Zone")
    T.eq(page.sortByLabel:GetText(), "Sort by")
    for _, key in ipairs({ "race", "class", "zone", "sortBy" }) do
        T.truthy(page[key].chevron, key .. " is a menu button")
    end
    T.eq(page.race.text:GetText(), "All", "no filter: everyone")
    T.eq(W.Query(""), "14", "nothing set: your level, as before")
    -- Several of each may be ticked; each pick is a term of the /who text (checked in game: the
    -- same term repeated asks for either).
    W.races, W.classes, W.zones = { [2] = true, [1] = true }, { [9] = true }, { [1411] = true, [1454] = true }
    T.eq(W.Query("dae"), 'dae r-"Human" r-"Orc" c-"Warlock" z-"Durotar" z-"Orgrimmar"')
    T.eq(W.Query(""), 'r-"Human" r-"Orc" c-"Warlock" z-"Durotar" z-"Orgrimmar"', "filters and no text: no level search")
    -- Ticking everything asks the same as ticking nothing: no terms, and the classes are the
    -- game's list (not id 3, which the client has no info for).
    W.races, W.classes, W.zones = { [2] = true, [1] = true, [4] = true }, { [8] = true, [9] = true, [1] = true }, {}
    T.eq(W.Query(""), "14", "every race and class ticked: no filter")
    W.races, W.classes, W.zones = {}, {}, {}
    -- Picking a race only sets it: nothing goes to the game until Search.
    local before = #LW.Calls("SendWho")
    stub.Advance(3)   -- the game wants a few seconds between two /who
    W.races[2] = true; W.Changed()
    W.classes[9] = true; W.Changed()
    T.eq(#LW.Calls("SendWho"), before, "a filter asks nothing")
    T.truthy(page.go.active, "Search lit: what is set is not what was asked")
    stub.Key(function() page.go:GetScript("OnClick")(page.go) end)
    T.eq(#LW.Calls("SendWho"), before + 1, "Search asks once, with both filters")
    local sent1 = LW.Calls("SendWho")[before + 1]
    T.eq(sent1[1], 'r-"Orc" c-"Warlock"', "the picks as terms")
    T.isnil(sent1[3], "nothing in SendWho's third argument: the game ignores it")
    W.classes = {}
    T.eq(page.race.text:GetText(), "Orc", "the drop-down shows what is picked")
    W.races[4] = true; W.Changed()
    T.eq(page.race.text:GetText(), "Night Elf +1", "several: the first and how many more")
    W.races[4] = nil; W.Changed()
    T.truthy(page.go.off, "Search is off while the game is asked")
    -- Asking: the list says so, with the bar, until the answer comes.
    T.eq(page.note:GetText(), "Searching...")
    T.truthy(page.note:IsShown() and page.seek:IsShown(), "Searching... and its bar")
    T.eq(#rows(page.stack, "person"), 0, "the old answer is gone while asking")
    frame(5)
    T.falsy(page.seek:IsShown(), "the answer is in")
    T.eq(#rows(page.stack, "person"), 2)
    -- The zones on offer are the game's map: continents with their zones, and any loose one.
    local tree = W.ZoneTree()
    T.eq(#tree.groups, 2, "Kalimdor and the Eastern Kingdoms")
    T.eq(tree.groups[1].name, "Eastern Kingdoms")
    T.eq(#tree.groups[2].zones, 2, "Kalimdor's zones, cities too")
    T.eq(tree.loose[1][2], "Zephras", "a zone off the world")
    T.eq(#tree.all, 4)
    -- Reset: filters and box cleared; it asks nothing, Search then asks for your level.
    T.truthy(W.Filtered(), "a filter is on")
    page.search:SetText("lava")
    local sent = #LW.Calls("SendWho")
    stub.Key(function() page.reset:GetScript("OnClick")(page.reset) end)
    T.falsy(next(W.races), "races cleared")
    T.eq(page.search:GetText(), "", "the box too")
    T.eq(#LW.Calls("SendWho"), sent, "Reset asks nothing")
    T.falsy(W.Filtered(), "nothing to reset now")
    T.truthy(page.reset.off, "Reset is off with nothing set")
    stub.Advance(3)
    stub.Key(function() page.go:GetScript("OnClick")(page.go) end)
    T.eq(LW.Calls("SendWho")[#LW.Calls("SendWho")][1], "14", "Search asks for your level again")
    frame(5)
    -- No answer in time: stop asking and say so.
    LW.state.silentWho = true
    stub.Advance(3)
    stub.Key(function() W.Send("x") end)
    T.eq(page.note:GetText(), "Searching...")
    stub.RunTimers()
    T.falsy(page.seek:IsShown(), "no longer waiting")
    T.eq(page.note:GetText(), "Nothing came back. Press Enter or Search to try again.")
    LW.state.silentWho = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game says "You must wait 2 s before using /who again" and drops the search: this page's
-- controls are off for that time, and a send in it is not made.
T.test("lfg: Who waits out the game's two seconds between searches", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    local W, page = ns.Who, ns.Who.page
    frame(5)
    T.truthy(W.Cooling(), "just asked: still within the two seconds")
    T.truthy(page.go.off, "Search is off meanwhile")
    T.falsy(page.race.off, "the filters can still be set")
    local before = #LW.Calls("SendWho")
    stub.Key(function() W.races[2] = true; T.falsy(W.Send(""), "refused, not sent") end)
    T.eq(#LW.Calls("SendWho"), before, "nothing went to the game")
    W.races = {}
    stub.Advance(3)
    stub.RunTimers()
    W.Render()   -- what the wait's timer does when the time is up
    T.falsy(W.Cooling())
    T.falsy(page.go.off, "Search back on after the wait")
    stub.Key(function() W.Send("") end)
    T.eq(#LW.Calls("SendWho"), before + 1, "and a search goes through")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: when the game refuses a /who with its wait, Who shows that sentence and waits that long", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    local W, page = ns.Who, ns.Who.page
    LW.state.silentWho = true
    stub.Advance(10)
    stub.Key(function() W.Send("x") end)
    T.truthy(W.searching)
    local before = W.COOL
    stub.Advance(1)
    -- Another error with a number in it, right after this page's search, is not the game's wait.
    stub.FireEvent("UI_ERROR_MESSAGE", 1, "Out of range 5")
    stub.FireEvent("UI_ERROR_MESSAGE", 1, "You must wait 9 s before something else.")
    T.truthy(W.searching, "only the game's own /who message counts")
    local sentence = "You must wait 4 s. before using /who again."
    stub.FireEvent("UI_ERROR_MESSAGE", 1, sentence)
    T.falsy(W.searching, "not waiting for an answer that will not come")
    T.eq(page.note:GetText(), sentence, "the game's own sentence")
    T.truthy(W.Cooling() and page.go.off, "Search off for the wait")
    T.truthy(W.COOL >= 5, "the next waits learn how long the game wants: " .. W.COOL)
    T.truthy(W.COOL > before)
    -- Some other error line is not the game's wait.
    stub.Advance(10)
    stub.Key(function() W.Send("y") end)
    stub.Advance(30)
    stub.FireEvent("UI_ERROR_MESSAGE", 1, "Out of range 5")
    T.truthy(W.searching, "too late to be the answer to our /who: ignored")
    LW.state.silentWho = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: Who's drop-downs follow the window while it is dragged narrower, never past the panel", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    local page = ns.Who.page
    local function span(width)
        page:GetScript("OnSizeChanged")(page, width, 500)
        local last = page.sortBy
        local x = 0
        for _, key in ipairs({ "race", "class", "zone", "sortBy" }) do x = x + page[key]:GetWidth() end
        return x, last:GetWidth()
    end
    local wide = span(900)
    local narrow, one = span(480)
    T.truthy(narrow < wide, "narrower window, narrower drop-downs")
    T.truthy(narrow + 3 * DaylightUI.Widgets.CHIP_GAP <= 480 - 2 * 16 - 2 * 12, "the four and their gaps fit the panel: " .. narrow)
    T.truthy(one > 0)
    -- Search and Reset stay on the search box's row at any width, and the box takes what they leave.
    local W = ns.Who
    local function y(f) return select(5, f:GetPoint(1)) end
    page:GetScript("OnSizeChanged")(page, 1100, 500)
    T.eq(y(page.go), y(page.search), "wide: on the search box's row")
    local h, topWide = page.panel:GetHeight(), y(page.stack.scroll)
    page:GetScript("OnSizeChanged")(page, 480, 500)
    T.eq(y(page.go), y(page.search), "narrow: still on it")
    T.eq(page.panel:GetHeight(), h, "the panel keeps its height")
    T.eq(y(page.stack.scroll), topWide, "and the list its top")
    local function right(f) for k = 1, f:GetNumPoints() do local pt, _, _, px = f:GetPoint(k); if pt == "TOPRIGHT" then return px end end end
    T.truthy(right(page.search) < right(page.go) - page.go:GetWidth() - page.reset:GetWidth(), "the box ends where Reset starts")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the filter panel's side bar is painted again when the page draws, so a new accent shows at once", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    local edge = ns.Who.page.panel.edge
    edge:SetVertexColor(1, 0, 1, 1)   -- what an old accent left
    ns.Who.PaintBar(ns.Who.page)
    local r, g, b = edge:GetVertexColor()
    T.truthy(not (r == 1 and g == 0 and b == 1), "back to the accent")
end)

T.test("lfg: List yourself's panel side bar is painted again when the page draws", function()
    local ns = load()
    open(ns)
    local function stale(edge)
        local r, g, b = edge:GetVertexColor()
        return r == 1 and g == 0 and b == 1
    end
    tab(ns, "list")
    ns.Listing.page.saved.edge:SetVertexColor(1, 0, 1, 1)
    ns.Listing.Render()
    T.falsy(stale(ns.Listing.page.saved.edge), "List yourself's bar back to the accent")
end)

local function ids_of(set) local t = {} for k in pairs(set) do t[#t + 1] = k end return t end

T.test("lfg: the filters list the game's own races, classes and zones, ticked many at a time", function()
    local ns = load()
    open(ns)
    tab(ns, "who")
    local W = ns.Who
    local Wd = DaylightUI.Widgets
    local was, keys, values, pick, opts = Wd.OpenMenu
    Wd.OpenMenu = function(_, k, v, _, onPick, _, o) keys, values, pick, opts = k, v, onPick, o end
    local ok, err = pcall(function()
        W.RaceMenu(W.page.race)
        T.eq(values.all, "Check All")
        T.eq(values.none, "Uncheck All")
        T.truthy(opts.keepOpen, "the menu stays open while ticking")
        T.eq(values[1], "Human")
        pick(1); pick(2)
        T.truthy(W.races[1] and W.races[2], "two races ticked")
        T.truthy(opts.checked(1) and opts.checked(2) and not opts.checked(4))
        pick(1)
        T.falsy(W.races[1], "ticking again unticks")
        pick("all")
        T.eq(#ids_of(W.races), 3, "Check All")
        pick("none")
        T.falsy(next(W.races), "Uncheck All")
        -- Classes.
        W.ClassMenu(W.page.class)
        T.eq(values[8], "Mage")
        pick(8); pick(9)
        T.eq(W.page.class.text:GetText() ~= nil, true)
        W.Changed()
        T.eq(W.page.class.text:GetText(), "Mage +1")
        -- Zones: the top has the loose zones and the continents, which open their own list.
        W.ZoneMenu(W.page.zone)
        T.eq(values[1500], "Zephras")
        T.truthy(opts.more.g1414 and opts.more.g1415, "the continents open lists")
        pick(1500)
        T.truthy(W.zones[1500])
        pick("g1414")
        T.eq(values.title, "Kalimdor", "the continent's list")
        T.eq(values[1454], "Orgrimmar")
        pick(1454); pick(1411)
        pick("none")
        T.falsy(W.zones[1454] or W.zones[1411], "Uncheck All here clears this continent's zones")
        T.truthy(W.zones[1500], "and only them")
        pick("back")
        T.truthy(values.g1414, "back to the top")
        pick("none")
        T.falsy(next(W.zones), "Uncheck All at the top clears them all")
    end)
    Wd.OpenMenu = was
    if not ok then error(err, 0) end
    T.eq(W.Summary(W.races, W.Races()), "All")
    T.eq(W.Summary({ [1] = true, [2] = true }, W.Races()), "Human +1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: Who lists the answer in the order Sort by says, not the game's order by zone", function()
    local ns = load()
    open(ns)
    local W = ns.Who
    local list = { { name = "Bo", level = 30, class = "Mage" }, { name = "Al", level = 9, class = "Warrior" }, { name = "Cy", level = 30, class = "Druid" } }
    local function names(l) local t = {} for _, p in ipairs(l) do t[#t + 1] = p.name end return table.concat(t, ",") end
    W.sort = nil
    T.eq(names(W.Sorted(list)), "Al,Bo,Cy", "level (the default) low to high, ties by name")
    W.sort = "name"
    T.eq(names(W.Sorted(list)), "Al,Bo,Cy")
    W.sort = "class"
    T.eq(names(W.Sorted(list)), "Cy,Bo,Al", "class A to Z")
    T.eq(names(list), "Bo,Al,Cy", "the game's list is left as it was")
    W.sort = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the wait message is read from the game's own sentence, in the player's language", function()
    local ns = load()
    open(ns)
    _G.WHO_COOLDOWN = "Debes esperar %d s. antes de volver a usar /quien."
    local ok, err = pcall(function()
        local pattern = ns.Who.WaitPattern()
        T.eq(("Debes esperar 3 s. antes de volver a usar /quien."):match(pattern), "3", "Spanish")
        T.isnil(("Debes esperar 3 s. antes de volver a usar /quien. Mas"):match(pattern), "the whole line")
        T.isnil(("You must wait 3 s. before using /who again."):match(pattern), "not another language's")
        _G.WHO_COOLDOWN = "Warten Sie %d Sek. (bis /wer)"
        T.eq(("Warten Sie 7 Sek. (bis /wer)"):match(ns.Who.WaitPattern()), "7", "characters like ( and . in the sentence")
        _G.WHO_COOLDOWN = nil
        T.eq(("You must wait 2 s. before using /who again."):match(ns.Who.WaitPattern()), "2", "English without the global")
    end)
    _G.WHO_COOLDOWN = nil
    if not ok then error(err, 0) end
end)

T.test("lfg: a Who row's level is the game's own template with the plain number, the number colored", function()
    local ns = load()
    _G.UNIT_LEVEL_TEMPLATE = "Nivel %d"
    local ok, err = pcall(function()
        local word = ns.Who and ns.Who.LevelWord
        open(ns)
        word = ns.Who.LevelWord
        local plain = word(25):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        T.eq(plain, "Nivel 25")
        T.truthy(word(25):find("|c", 1, true), "the number colored")
        _G.UNIT_LEVEL_TEMPLATE = nil
        T.eq((word(25):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "Level 25", "the word and the number without it")
    end)
    _G.UNIT_LEVEL_TEMPLATE = nil
    if not ok then error(err, 0) end
end)

T.test("lfg: a Who row has the class icon on the left, name over level, race and class, zone on the right", function()
    local ns = load()
    local keep = DaylightUI.ClassIcon
    DaylightUI.ClassIcon = function(token) return "icon-" .. token, 0, 1, 0, 1 end
    local ok, err = pcall(function()
        open(ns)
        tab(ns, "who")
        local list = rows(ns.Who.page.stack, "person")
        T.eq(#list, 2)
        T.truthy(list[1].icon:IsShown(), "the class icon")
        T.eq(list[1].icon:GetTexture(), "icon-WARLOCK")
        local sub = list[1].sub:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        T.truthy(sub:find("Level 14", 1, true) and not sub:find("Level 0", 1, true), "the level, never 0")
        T.truthy(sub:find("Level 14", 1, true) and sub:find("Orc", 1, true) and sub:find("Warlock", 1, true), sub)
        T.truthy(sub:find("·", 1, true), "level, race and class set apart")
        T.eq(list[1].value:GetText(), "Agama'gor", "the zone on the right")
        -- The text starts after the icon.
        local _, _, _, nameX = list[1].name:GetPoint(1)
        T.truthy(nameX >= ns.Rows.ICON + 8, "the name clears the icon")
    end)
    DaylightUI.ClassIcon = keep
    if not ok then error(err, 0) end
end)

T.test("lfg: in a fight ours opens, lends the note box and closes the game's with it", function()
    local ns = load()
    local f = open(ns)
    ns.Window.Close()
    frame(20)
    stub.EnterCombat()
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.eq(LFGParentFrame:GetParent(), DaylightUI.Win.Followers.hidden, "still parked: never the game's window")
    open(ns)
    T.truthy(DaylightUI.Win.IsOpen(f), "ours in the fight")
    T.eq(f.tab, "list")
    T.eq(LFGListingComment:GetParent(), ns.Listing.page.noteBox, "the note box lent in combat too")
    ns.Window.Close()
    frame(20)
    T.falsy(LFGParentFrame:IsShown(), "the game's frame closed in the fight")
    T.eq(LFGListingComment:GetParent(), LFGListingFrame.ActivityView, "the note box given back")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: motion off, everything still lands", function()
    local ns = load()
    DaylightUI:Set("general", "motion", false)
    open(ns)
    tab(ns, "find")
    local f = ns.Window.frame
    local narrow = f:GetWidth()
    local row = rows(ns.Browse.page.stack, "group")[1]
    stub.Key(function() row:GetScript("OnClick")(row, "LeftButton") end)
    T.truthy(ns.Browse.page.detail:IsOpen())
    T.near(f:GetWidth(), narrow + ns.Window.Span(), 0.5)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the corner grip resizes the window: more room, the text its size", function()
    local ns = load()
    ns.Window.SaveSpot(600, 700)   -- dragged there earlier by the header
    local f = open(ns)
    local Win = DaylightUI.Win
    local grip = f.grip
    T.truthy(grip, "the window has a grip")
    -- The fake game has no layout, so edges come from the window's one anchor.
    f.GetLeft = function(self)
        local p, _, _, x = self:GetPoint(1)
        return p == "TOP" and x - self:GetWidth() / 2 or x
    end
    f.GetTop = function(self) return select(5, self:GetPoint(1)) end
    local scale = f:GetScale()
    local e = f:GetEffectiveScale()
    local function at(px, py) stub.cursorPos = { px * e, py * e } end
    local left, top = f:GetLeft(), f:GetTop()
    local cx, cy = left + f:GetWidth(), top - f:GetHeight()
    at(cx, cy)
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    at(cx + 140, cy - 100)
    stub.RunOnUpdate(grip, 1 / 30)
    T.near(f:GetWidth(), ns.Window.W + 140, 0.5, "wider as the corner goes right")
    T.near(f:GetHeight(), ns.Window.H + 100, 0.5, "taller as it goes down")
    T.near(f:GetLeft(), left, 0.01, "the top-left stays (x)")
    T.near(f:GetTop(), top, 0.01, "the top-left stays (y)")
    T.near(f:GetScale(), scale, 1e-6, "the text keeps its size")
    -- Mid-drag the rows follow the edge each frame without being refilled.
    local stack = f.pages[f.current].stack
    local renders, render = 0, ns.Browse.Render
    ns.Browse.Render = function(...) renders = renders + 1; return render(...) end
    local lr = ns.Listing.Render
    ns.Listing.Render = function(...) renders = renders + 1; return lr(...) end
    at(cx + 150, cy - 100)
    stub.RunOnUpdate(grip, 1 / 30)
    T.eq(renders, 0, "no fill mid-drag")
    T.truthy(#stack.pieces > 0, "the page has rows")
    for _, b in ipairs(stack.pieces) do
        if not b.col then T.near(b:GetWidth(), stack:Width(), 0.5, "a row as wide as the list now") end
    end
    ns.Browse.Render, ns.Listing.Render = render, lr
    at(cx - 500, cy + 500)
    stub.RunOnUpdate(grip, 1 / 30)
    T.near(f:GetWidth(), ns.Window.W, 0.5, "never narrower than it was made")
    T.near(f:GetHeight(), ns.Window.MIN_H, 0.5, "nor shorter than its least")
    at(cx + 60, cy - 40)
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    local size = ns.module.db.sizes.all
    T.near(size[1], ns.Window.W + 60, 0.5, "the width saved as the drag ends")
    T.near(size[2], ns.Window.H + 40, 0.5, "the height too")
    T.truthy(ns.module.db.spot, "its spot is saved too")
    -- Closed and reopened, it keeps its size.
    LW.Toggle(1); frame(20)
    LW.Toggle(1); frame(20)
    T.near(f:GetWidth(), ns.Window.W + 60, 0.5, "opens at the saved width")
    -- Right-click on the header resets the size.
    ns.Window.ResetSpot()
    frame(20)
    T.near(f:GetWidth(), ns.Window.W, 0.5, "reset: its own width again")
    T.falsy(ns.module.db.sizes, "and the size forgotten")
end)

-- The window was 460 wide before the Whispers tab; a size saved then (460 to 539)
-- opens at today's least width, and nothing else saved moves.
T.test("lfg: a size saved before the window grew opens at its least width, every page laid out", function()
    for _, w in ipairs({ 460, 500, 539 }) do
        local ns = load()
        ns.module.db.sizes = { all = { w, 600 } }
        ns.Window.SaveSpot(600, 700)
        local spot = { ns.module.db.spot[1], ns.module.db.spot[2] }
        local f = open(ns)
        for _, id in ipairs(ns.Window.PAGES) do
            tab(ns, id)
            T.eq(f.current, id)
            local least = id == "find" and ns.Window.FindWidth() or ns.Window.W
            T.near(f:GetWidth(), least, 0.5, w .. " saved: " .. id .. " opens at its least width")
            T.near(f:GetHeight(), 600, 0.5, id .. " keeps the saved height")
            local stack = f.pages[id].stack
            if stack then
                T.truthy(stack:Width() > 0 and stack:Width() <= f:GetWidth(), id .. "'s list fits the window: " .. stack:Width())
                for _, b in ipairs(stack.pieces or {}) do
                    if not b.col then T.near(b:GetWidth(), stack:Width(), 0.5, id .. ": a row as wide as the list") end
                end
            end
        end
        T.eq(ns.module.db.sizes.all[1], w, "the saved width isn't rewritten")
        T.eq(ns.module.db.sizes.all[2], 600, "nor the height")
        T.eq(ns.module.db.spot[1], spot[1], "the spot stays")
        T.eq(ns.module.db.spot[2], spot[2])
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)

-- Find a group opens wide enough for groups and solo players side by side, and the
-- window slides back to its own width on the other tabs.
T.test("lfg: Find a group opens side by side and the window slides back on the other tabs", function()
    local ns = load()
    local f = open(ns)
    local W = ns.Window
    T.eq(W.FindWidth(), ns.Browse.SPLIT_W + 2 * DaylightUI.Win.Parts.EDGE, "the list reaches the side-by-side width")
    tab(ns, "find")
    T.near(f:GetWidth(), W.FindWidth(), 0.5, "Find a group at the side-by-side width")
    T.truthy(ns.Browse.page.stack:Width() >= ns.Browse.SPLIT_W, "its list wide enough: " .. ns.Browse.page.stack:Width())
    T.truthy(ns.Browse.split, "groups and solo players side by side")
    for _, id in ipairs({ "list", "who", "whispers" }) do
        tab(ns, "find")
        stub.Key(function() W.ShowTab(id, true) end)
        T.near(f.goalW, W.W, 0.5, id .. ": slides back toward its own width")
        T.truthy(f:GetWidth() > W.W + 1, id .. ": not a jump")
        frame(20)
        T.near(f:GetWidth(), W.W, 0.5, id .. ": back at its own width")
    end
    -- A saved size narrower than that: Find a group still opens side by side, the
    -- others keep the saved width.
    ns.module.db.sizes = { all = { 600, 560 } }
    tab(ns, "find")
    T.near(f:GetWidth(), W.FindWidth(), 0.5)
    tab(ns, "list")
    T.near(f:GetWidth(), 600, 0.5, "the saved width on the other tabs")
    T.eq(ns.module.db.sizes.all[1], 600, "nothing saved is rewritten")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the card is as wide as Social's, and the members each get their own line", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "find")
    local narrow = f:GetWidth()
    click(rows(ns.Browse.page.stack, "group")[1])
    local d = ns.Browse.page.detail
    T.eq(d.frame:GetWidth(), DaylightUI.Social.Detail.W)
    T.eq(f:GetWidth(), narrow + DaylightUI.Social.Detail.SPAN)
    -- Each person is a line of their own: badge, name and level, all on one middle line.
    local shown = {}
    for _, m in ipairs(d.people) do if m:IsShown() then shown[#shown + 1] = m end end
    T.truthy(#shown >= 3, "the members and the open spot")
    T.truthy(shown[2].name:GetText():find("Mira Dawnsong", 1, true), "name")
    T.eq(shown[1].level:GetText(), "15", "level")
    for _, m in ipairs(shown) do T.truthy(m.badge:IsShown(), "each line has its role's badge") end
    local _, _, _, _, y1 = shown[1]:GetPoint(1)
    local _, _, _, _, y2 = shown[2]:GetPoint(1)
    T.eq(y1 - y2, d.PERSON or DaylightUI.Social.Detail.PERSON, "one line apart")
    T.eq(shown[#shown].name:GetText(), "Open spot", "the open spots come after the people")
end)

T.test("lfg: group and person rows have a line under them; a picked activity is carried by the wash", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    for _, b in ipairs(rows(ns.Browse.page.stack, "group")) do T.truthy(b.sep:IsShown(), "a group row's line") end
    tab(ns, "who")
    for _, b in ipairs(rows(ns.Who.page.stack, "person")) do T.truthy(b.sep:IsShown(), "a person row's line") end
    tab(ns, "list")
    local acts = rows(ns.Listing.page.stack, "act")
    T.truthy(#acts > 0)
    T.isnil(acts[1].boxEdge, "no hand-built tick box")
    T.falsy(acts[1].pick:IsShown(), "not picked")
    acts[1]:GetScript("OnClick")(acts[1], "LeftButton")
    T.truthy(acts[1].pick:IsShown(), "picked: the wash")
end)

T.test("lfg: List yourself keeps its filters in one panel, each button row named by its buttons", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    T.truthy(page.saved.fill:IsShown(), "the panel")
    local ink = DaylightUI.Style.INK
    T.eq(page.npfText:GetText(), "New player friendly", "a short word over the switch")
    local r, g, b = page.npfText:GetTextColor()
    local lr, lg, lb = page.noteHead:GetTextColor()
    T.eq(r .. g .. b, lr .. lg .. lb, "the same color as the other labels")
    local tr, tg, tb = ink.LABEL[1], ink.LABEL[2], ink.LABEL[3]
    T.truthy(math.abs(r - tr) < 0.01 and math.abs(g - tg) < 0.01 and math.abs(b - tb) < 0.01, "tan, not the accent")
    local function y(f) return select(5, f:GetPoint(1)) end
    page:GetScript("OnSizeChanged")(page, 1000, 600)
    local style, cat = page.styleChips[1], page.catChips[1]
    T.isnil(page.styleHead, "the playstyles name themselves: no word over them")
    T.isnil(page.catLabel, "nor the categories")
    T.eq(y(page.sort), y(cat), "Sort at the right end of the categories' row")
    T.truthy(y(cat) < y(style), "Category under the playstyle")
    T.truthy(y(page.roleChips[1]) < y(cat), "the roles under the filters")
    local _, _, _, x = page.roleChips[1]:GetPoint(1)
    T.truthy(x >= ns.Listing.EDGE + ns.Listing.IN, "the buttons sit inside the panel")
    local _, _, _, _, panelTop = page.saved:GetPoint(1)
    T.truthy(-y(page.roleChips[1]) < -panelTop + page.saved:GetHeight(), "the roles are inside it")
    T.eq(y(page.npf), y(page.noteHead), "the new-player switch on the note word's row")
    T.truthy(select(4, page.npf:GetPoint(1)) > select(4, page.noteHead:GetPoint(1)), "at the right of it")
    T.eq(select(2, page.npfText:GetPoint(1)), page.npf, "its word beside it")
    -- The note is the panel's last row, two lines tall; the list starts under the panel.
    T.truthy(y(page.noteBox) < y(page.roleChips[1]), "the note under the roles")
    T.truthy(-y(page.noteBox) < -panelTop + page.saved:GetHeight(), "inside the panel")
    T.truthy(-y(page.stack.scroll) >= -panelTop + page.saved:GetHeight(), "the list under the panel")
    T.truthy(page.noteBox:GetHeight() >= 40 and page.noteBox:GetHeight() <= 50, "two lines tall")
end)
T.test("lfg: List yourself's buttons lay out for the width the window is about to have", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    -- On the first open the page is still at its old width while the window grows to the
    -- saved, wider size: the buttons take the width coming.
    local was = chipRows(page.catChips)
    page.GetWidth = function() return 200 end
    ns.Listing.Render(page)
    local narrow = chipRows(page.catChips)
    f.goalW = f:GetWidth() + 500
    ns.Listing.Render(page)
    T.truthy(chipRows(page.catChips) < narrow, "fewer rows for the width coming, not the page as it is")
    T.eq(chipRows(page.catChips), 1, "all on one row")
    f.goalW = ns.Window.W
    ns.Listing.Render(page)
    T.truthy(chipRows(page.catChips) >= 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
T.test("lfg: List yourself's buttons wrap while the window is dragged, never past the panel", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    local function y(f) return select(5, f:GetPoint(1)) end
    page:GetScript("OnSizeChanged")(page, 1000, 600)
    T.eq(y(page.sort), y(page.catChips[1]), "wide: Sort on the categories' row")
    local wideTop = y(page.stack.scroll)
    local wideRows = chipRows(page.catChips)
    page:GetScript("OnSizeChanged")(page, 240, 600)
    T.eq(y(page.sort), y(page.catChips[1]), "narrow: Sort stays on the categories' first row")
    T.truthy(select(4, page.catChips[1]:GetPoint(1)) + page.catChips[1]:GetWidth() <= 240, "and the first button is inside the window")
    T.truthy(chipRows(page.catChips) > wideRows, "the categories wrap onto more rows")
    T.truthy(y(page.roleChips[1]) < y(page.catChips[#page.catChips]), "the roles under the categories")
    T.truthy(y(page.stack.scroll) < wideTop, "the list starts lower")
    T.truthy(y(page.noteBox) < y(page.roleChips[1]), "the note stays under the roles")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the new-player switch has a short word, and the game's own sentence as its tooltip", function()
    local sentence = "Indica que aceptas a jugadores nuevos en tu grupo y que estas dispuesto a hacer de guia."
    _G.LFG_LIST_NEW_PLAYER_FRIENDLY_TOOLTIP = sentence
    _G.LFG_LIST_NEW_PLAYER_FRIENDLY = "Nuevos jugadores"
    local ns = load()
    local ok, err = pcall(function()
        open(ns)
        tab(ns, "list")
        local page = ns.Listing.page
        T.eq(page.npfText:GetText(), "Nuevos jugadores", "short, not the whole sentence")
        local W = DaylightUI.Widgets
        local was, got = W.Tooltip, {}
        W.Tooltip = function(_, title, body) got = { title, body } end
        local hook = page.npf:GetScript("OnEnter")
        if hook then hook(page.npf) end
        W.Tooltip = was
        T.eq(got[1], "Nuevos jugadores")
        T.eq(got[2], sentence, "the explanation on hover")
    end)
    _G.LFG_LIST_NEW_PLAYER_FRIENDLY_TOOLTIP, _G.LFG_LIST_NEW_PLAYER_FRIENDLY = nil, nil
    if not ok then error(err, 0) end
end)

T.test("lfg: List yourself's role buttons carry a badge, and the panel is padded the same all round", function()
    local ns = load()
    open(ns)
    tab(ns, "list")
    local page = ns.Listing.page
    local b = page.roleChips[1]
    T.truthy(b.icon:IsShown(), "the badge")
    T.falsy((b.text:GetText() or ""):find("|T", 1, true) or (b.text:GetText() or ""):find("|A", 1, true), "none drawn inside the text")
    local pad = ns.Listing.IN
    local _, _, _, _, top = page.saved:GetPoint(1)
    local _, _, _, _, hy = page.styleChips[1]:GetPoint(1)
    T.eq(-hy - (-top), pad, "the same room above the first row")
    local _, _, _, cx = page.roleChips[1]:GetPoint(1)
    T.eq(cx - ns.Listing.EDGE, pad, "and at the left")
    local _, _, _, _, ry = page.roleChips[1]:GetPoint(1)
    local _, _, _, _, ny = page.noteBox:GetPoint(1)
    T.near(-ny + page.noteBox:GetHeight() + pad, -top + page.saved:GetHeight(), 0.5, "and under the last row, the note")
end)

-- The gear's "Show all levels" switch.
T.test("lfg: show all levels adds the activities past your level, to List yourself and the categories, without the client's event", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "list")
    local function names()
        local out = {}
        for _, b in ipairs(rows(ns.Listing.page.stack, "act")) do out[#out + 1] = b.name:GetText() end
        return table.concat(out, "|")
    end
    local cats = #ns.Data.Categories()
    T.falsy(names():find("Scarlet Monastery", 1, true), "past your level: not listed")
    -- The client's CVAR_UPDATE may not come for a change made from code: the menu doesn't wait for it.
    local fire = stub.FireEvent
    stub.FireEvent = function(e, ...) if e == "CVAR_UPDATE" then return end return fire(e, ...) end
    local ok, err = pcall(function()
        ns.Window.OptionsMenu(f.gear)
        ns.Window.SetAllLevels(true)
    end)
    stub.FireEvent = fire
    T.truthy(ok, tostring(err))
    frame(5)
    T.truthy(ns.Window.AllLevels(), "the switch reads on")
    T.truthy(names():find("Scarlet Monastery", 1, true), "now listed: " .. names())
    T.truthy(#ns.Data.Categories() > cats, "and a category that had nothing at your level shows")
    ns.Window.SetAllLevels(false)
    frame(5)
    T.falsy(names():find("Scarlet Monastery", 1, true), "off again")
    DaylightUI.Widgets.CloseMenu()
end)

T.test("lfg: show all levels lights Refresh on Find a group (the groups shown were searched without them)", function()
    local ns = load()
    open(ns)
    tab(ns, "find")
    local B = ns.Browse
    T.falsy(B.stale)
    ns.Window.SetAllLevels(true)
    frame(2)
    T.truthy(B.stale, "the search is out of date")
    stub.Key(function() B.Refresh() end)
    frame(2)
    T.falsy(B.stale, "searched again")
    -- The new search asks for the activities past your level too.
    local last = LW.Calls("Search")
    local acts = last[#last][2]
    local has = false
    for _, id in ipairs(acts or {}) do if id == 800 then has = true end end
    T.truthy(has, "Scarlet Monastery is in the search")
end)

-- The controller: X presses the card's main button on Find a group and Who. The window binds X for
-- List me itself, so the controller's own footer lookup never applies here.
T.test("lfg: on a controller X presses the card's main button on Find a group and on Who", function()
    local ns = load()
    local f = open(ns)
    local function entry(key)
        for _, e in ipairs(f.padKeys) do
            if e.key == key and (not e.when or e.when()) then return e end
        end
    end
    tab(ns, "find")
    T.isnil(entry("X"), "no card: no X")
    click(rows(ns.Browse.page.stack, "group")[1])
    local x = entry("X")
    T.truthy(x, "X with the card open")
    T.eq(x.label(), "Whisper", "it says what it does")
    local asked = whispers()
    stub.Key(function() x.run() end)
    T.eq(asked[1], "Whisper Gorrak Stonefist")
    -- A player listed alone: Invite is the main button.
    click(rows(ns.Browse.page.stack, "group")[3])
    T.eq(entry("X").label(), "Invite")
    stub.Key(function() entry("X").run() end)
    T.eq(LW.Calls("InviteUnit")[1][1], "Ularanu Seachaser")
    tab(ns, "who")
    T.isnil(entry("X"), "Who has no card open yet (the one on Find belongs to Find)")
    click(rows(ns.Who.page.stack, "person")[1])
    T.eq(entry("X").label(), "Whisper")
    stub.Key(function() entry("X").run() end)
    T.eq(asked[2], "Whisper Daemon Process")
    T.eq(#LW.Calls("SendTell"), 0)
    click(rows(ns.Who.page.stack, "person")[1])
    T.isnil(entry("X"), "card closed: X gone")
    tab(ns, "list")
    T.isnil(entry("X"), "and on List yourself, nothing ticked")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the controller's hints are refreshed as the card opens, moves and closes", function()
    local ns = load()
    local f = open(ns)
    tab(ns, "find")
    local P = DaylightUI.Pad
    local calls = 0
    local real = P.Refresh
    P.Refresh = function(fr) if fr == f then calls = calls + 1 end return real(fr) end
    click(rows(ns.Browse.page.stack, "group")[1])
    local opened = calls
    T.truthy(opened > 0, "refreshed when the card opened")
    click(rows(ns.Browse.page.stack, "group")[3])
    T.truthy(calls > opened, "and when it moved to another group")
    P.Refresh = real
end)

-- The game's remaining counts can be off for an activity (The Shaper's Terrace
-- gave four tanks, five healers and two damage still wanted for a five-player
-- group of four). The game's own list draws only the activity's size, so the open
-- places never come to more than the room left.
T.test("lfg places: open spots never come to more than the group's size", function()
    local ns = load()
    local r = { size = 5, members = { {}, {}, {}, {} },
        counts = { TANK = 1, HEALER = 0, DAMAGER = 3, TANK_REMAINING = 4, HEALER_REMAINING = 5, DAMAGER_REMAINING = 2 } }
    local have, open = ns.Data.Places(r)
    T.eq(have.DAMAGER, 3)
    T.eq(open.TANK + open.HEALER + open.DAMAGER, 1, "one place left")
    T.eq(open.HEALER, 1, "the one the five-player shape still lacks")
    -- Counts that fit the room are the game's, as they are.
    r.counts = { TANK = 1, HEALER = 0, DAMAGER = 2, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 1 }
    r.members = { {}, {}, {} }
    _, open = ns.Data.Places(r)
    T.eq(open.HEALER, 1); T.eq(open.DAMAGER, 1); T.eq(open.TANK, 0)
end)

-- Upper Blackrock Spire, seven of ten, with remaining counts that don't fit the room:
-- trimming them in role order handed all three places to tanks. The game's own list
-- draws an empty slot with no role, so these places are open to anyone.
T.test("lfg places: a bigger group's spots stay role-less when the counts don't fit", function()
    local ns = load()
    local r = { size = 10, members = { {}, {}, {}, {}, {}, {}, {} },
        counts = { TANK = 2, HEALER = 2, DAMAGER = 3, TANK_REMAINING = 3, HEALER_REMAINING = 3, DAMAGER_REMAINING = 6 } }
    local _, open, free = ns.Data.Places(r)
    T.eq(open.TANK + open.HEALER + open.DAMAGER, 0, "no role guessed")
    T.eq(free, 3, "three places open to anyone")
    -- Counts that fit stay the game's, and any room past them is open to anyone too.
    r.counts = { TANK = 2, HEALER = 2, DAMAGER = 3, TANK_REMAINING = 0, HEALER_REMAINING = 1, DAMAGER_REMAINING = 0 }
    _, open, free = ns.Data.Places(r)
    T.eq(open.HEALER, 1); T.eq(open.TANK, 0)
    T.eq(free, 2)
end)

-- A ten-player group (Upper Blackrock Spire) of nine: the game's own tooltip names every
-- member of a group up to ten, so the card and tooltip must too, classes and all.
local function bigGroup(n, act)
    local classes = { "WARRIOR", "PRIEST", "ROGUE", "MAGE", "WARLOCK", "HUNTER", "DRUID", "PALADIN", "MAGE", "ROGUE", "PRIEST", "WARRIOR" }
    local roles = { "TANK", "HEALER" }
    local members = {}
    for i = 1, n do
        members[i] = { name = "Raider" .. i, classFilename = classes[(i - 1) % #classes + 1], level = 60,
            assignedRole = roles[i] or "DAMAGER", areaName = i == 1 and "Burning Steppes" or nil }
    end
    return { { id = 40, activityIDs = { act }, age = 60, comment = "class run", generalPlaystyle = 2, members = members } }
end

T.test("lfg: a ten-player group shows every member by name, on the card and the tooltip", function()
    local ns = load({ results = bigGroup(9, 801), level = 60 })
    open(ns)
    tab(ns, "find")
    local row = rows(ns.Browse.page.stack, "group")[1]
    T.truthy(row, "the group is listed")
    local tip = recordTips()
    row:GetScript("OnEnter")(row)
    local text = table.concat(tip.lines, "\n")
    for i = 1, 9 do T.truthy(text:find("Raider" .. i, 1, true), "tooltip names Raider" .. i .. ": " .. text) end
    T.truthy(text:find("Warlock", 1, true), "with each class: " .. text)
    click(row)
    local lines = card(ns.Browse.page.detail)
    local group = lines["In the group"] or ""
    for i = 1, 9 do T.truthy(group:find("Raider" .. i, 1, true), "card names Raider" .. i .. ": " .. group) end
end)

T.test("lfg: a raid too big to name shows how many of each class are in", function()
    local ns = load({ results = bigGroup(12, 839), level = 60 })
    open(ns)
    tab(ns, "find")
    stub.Key(function() ns.Browse.PickCat(114) end)
    frame(20)
    local row = rows(ns.Browse.page.stack, "group")[1]
    T.truthy(row, "the raid is listed")
    local tip = recordTips()
    row:GetScript("OnEnter")(row)
    local text = table.concat(tip.lines, "\n")
    T.truthy(text:find("12 / 40", 1, true), "how many of how many: " .. text)
    T.truthy(text:find("Warrior", 1, true) and text:find("Mage", 1, true) and text:find("Paladin", 1, true), "the classes: " .. text)
    click(row)
    local lines = card(ns.Browse.page.detail)
    local all = {}
    for k, v in pairs(lines) do all[#all + 1] = tostring(k) .. "=" .. tostring(v) end
    all = table.concat(all, "\n")
    T.truthy(all:find("Mage", 1, true) and all:find("Paladin", 1, true), "the card has the classes: " .. all)
end)

-- Seen in game: a group listed for Blackrock Depths and both Spires (ten players at
-- most) showed no roles on its row, though its tooltip had them.
T.test("lfg: a small group listed with a ten-player activity still shows its role badges", function()
    local res = { { id = 41, activityIDs = { 801, 800 }, age = 60, comment = "", members = {
        { name = "Kib Zero", classFilename = "PALADIN", level = 60, assignedRole = "DAMAGER", areaName = "Searing Gorge" },
        { name = "Thunder Quod", classFilename = "SHAMAN", level = 52, assignedRole = "DAMAGER" },
        { name = "Zalan Fogcaller", classFilename = "ROGUE", level = 55, assignedRole = "DAMAGER" } } } }
    local ns = load({ results = res, level = 60 })
    open(ns)
    tab(ns, "find")
    local row = rows(ns.Browse.page.stack, "group")[1]
    T.truthy(row, "the group is listed")
    local filled, open = 0, 0
    for _, b in ipairs(row.badges) do
        if b:IsShown() then if b.art:GetAlpha() < 1 then open = open + 1 else filled = filled + 1 end end
    end
    T.eq(filled, 3, "three damage in")
    T.eq(open, 2, "a tank and a healer still wanted")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

local function plainText(s)
    return (s or ""):gsub("|T.-|t", "#"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

T.test("lfg: a group too big for five badges shows each role's count on its row", function()
    local res = bigGroup(7, 801)
    res[1].remaining = { TANK = 1, HEALER = 1, DAMAGER = 1 }
    local ns = load({ results = res, level = 60 })
    open(ns)
    tab(ns, "find")
    local row = rows(ns.Browse.page.stack, "group")[1]
    T.truthy(row, "the group is listed")
    for _, b in ipairs(row.badges) do T.falsy(b:IsShown(), "ten places don't fit five badges") end
    local text = plainText(row.value:GetText())
    T.truthy(text:find("# 1/2", 1, true), "one tank of two: " .. text)
    T.truthy(text:find("# 5/6", 1, true), "five damage of six: " .. text)
    T.truthy(row.value:IsShown(), "the counts show")
    -- Nothing still wanted: only what the group has.
    res = bigGroup(9, 801)
    ns = load({ results = res, level = 60 })
    open(ns)
    tab(ns, "find")
    row = rows(ns.Browse.page.stack, "group")[1]
    text = plainText(row.value:GetText())
    T.truthy(text:find("# 7", 1, true) and not text:find("/", 1, true), "seven damage, no wanted count: " .. text)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: a full ten-player group with a long note still names everyone on the card", function()
    local res = bigGroup(10, 801)
    res[1].comment = "LFM good old fast class run, nothing reserved on the Hand of Ragnaros, need key, bring health pots and fire resist, summons at the stone"
    res[1].isDelisted = true
    local ns = load({ results = res, level = 60 })
    open(ns)
    tab(ns, "find")
    click(rows(ns.Browse.page.stack, "group")[1])
    local lines = card(ns.Browse.page.detail)
    local group = lines["In the group"] or ""
    for i = 1, 10 do T.truthy(group:find("Raider" .. i, 1, true), "card names Raider" .. i .. ": " .. group) end
    T.truthy(lines.Note, "the note too")
end)

-- A player's report: /who in chat opened Daylight UI's window on another tab.
T.test("lfg: /who typed in chat opens the Who page, closed or open on another page", function()
    local ns = load()
    LW.ChatWho()
    frame(20)
    local f = ns.Window.frame
    T.truthy(DaylightUI.Win.IsOpen(f), "the window opens")
    T.eq(f.tab, "who", "on Who, like the game's ShowWhoPanel")
    tab(ns, "find")
    T.eq(f.tab, "find")
    LW.ChatWho()
    frame(20)
    T.eq(f.tab, "who", "already open on Find: it turns to Who")
    tab(ns, "list")
    LW.Close()
    frame(20)
    stub.Advance(5)
    LW.Toggle()
    frame(20)
    T.eq(f.tab, "list", "the key still opens on the last page")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- In chat lockdown your listing's New player friendly reads secret (the game's API
-- docs: only activityIDs never is). The client errors on comparing it; the fake
-- game's secrets can't trap a compare with true, so this checks each read goes
-- through Data.Plain first.
T.test("lfg: a secret New player friendly on your listing is never compared", function()
    local ns = load()
    LW.state.entry = { activityIDs = { 1 }, newPlayerFriendly = stub.Secret(true) }
    local plain, handed = ns.Data.Plain, 0
    ns.Data.Plain = function(v)
        if issecretvalue(v) then handed = handed + 1 end
        return plain(v)
    end
    T.truthy(ns.Listing.Load(), "your listing read")
    T.eq(handed, 1, "Load checked it before comparing")
    T.falsy(ns.Listing.npf, "unknown counts as off")
    ns.Listing.Changed()
    T.eq(handed, 2, "so did Changed")
    ns.Data.Plain = plain
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lfg: the header's icons are a row named after the window, for the API", function()
    local ns = load({})
    local f = open(ns)
    local out = {}
    for i, e in ipairs(DaylightUI.API.Icons(ns.Window.NAME)) do out[i] = e.key end
    T.eq(table.concat(out, " "), "swap options")
    T.eq(f.headerRight, f.swap)
    T.eq(f.headerRoom, 52)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
