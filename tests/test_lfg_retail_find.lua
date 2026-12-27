local stub = require("stub")
local LR = require("lfgretail")
local FW = require("lfgfind")

-- Retail's group finder: the Find a group pages (search, filters, rows).

local G = FW.G
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(8) end
local function lay(page)
    -- The fake game never runs OnSizeChanged, which sizes the list.
    local f = page.win
    page:SetSize(f:GetWidth() - 212, f:GetHeight() - 63)
    page.table:Layout()
end
local function open(groups, spec, id, quiet)
    spec = spec or {}
    spec.groups = groups or {}
    local DUI = stub.Load({ game = "retail", before = FW.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    click(R.rail.rows[id or "find:2"])
    local page = R.frame.pages.find
    lay(page)
    if not quiet then FW.Answer() end
    return R, page, DUI
end
local function find(page, id) for i, d in ipairs(page.table.rows) do if d.id == id then return d, i end end end
local function row(page, id) local _, i = find(page, id); return i and page.table:Row(i) end
local function order(page) local out = {} for _, d in ipairs(page.table.rows) do out[#out + 1] = d.id end return table.concat(out, " ") end
local function hover(b) b:GetScript("OnEnter")(b); return LR.Tip() end
local function has(text, want, why) T.truthy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function hasnt(text, want, why) T.falsy(string.find(text or "", want, 1, true), (why or "") .. ": no '" .. want .. "' in '" .. tostring(text) .. "'") end
local function checks(page)
    local out = {}
    for _, p in ipairs(page.panel.body.pieces) do
        for i = 1, 2 do local b = p[i]; if type(b) == "table" and b.tick and b:IsShown() then out[b.text:GetText()] = out[b.text:GetText()] or b end end
    end
    return out
end
local function piece(page, field) for _, p in ipairs(page.panel.body.pieces) do if p[field] then return p end end end
local function pick(page, key)
    for _, p in ipairs(page.panel.body.pieces) do for _, b in ipairs(p.picks or {}) do if b:IsShown() and b.key == key then return b end end end
end
local function menu(page, i) return piece(page, "menus").menus[i] end
local function section(page, word) for _, p in ipairs(page.panel.body.pieces) do if p.isSection and string.find(string.lower(p.text:GetText()), string.lower(word), 1, true) then return p end end end

T.test("lfg retail find: a category opens empty and searches from the click", function()
    local R, page = open({ G(1, {}) }, nil, nil, true)
    T.eq(LR.Calls("Search"), 1)
    local a = FW.Last("Search").args
    T.eq(a[1], 2); T.eq(a[2], 1, "dungeons: the recommended ones"); T.eq(a[3], 4, "PvE")
    T.eq(type(a[6]), "table", "the advanced filter goes with it")
    T.eq(page.note.title:GetText(), "Looking for groups")
    FW.Answer()
    T.falsy(page.note:IsShown()); T.eq(order(page), "1")
    click(R.rail.rows["find:2"])
    T.eq(LR.Calls("Search"), 1, "the page in view isn't searched again")
    click(R.rail.rows["find:3"])
    T.eq(LR.Calls("Search"), 2)
    T.eq(#page.table.rows, 0, "a dungeon group isn't left on the raids page")
    T.eq(FW.Last("Search").args[6], nil, "only dungeons take the filter")
    clean()
end)

T.test("lfg retail find: every category the server lists has its page, a new one too", function()
    table.insert(LR.CATEGORIES, 5, { 150, "Prey", 4 })
    local ok, err = pcall(function()
        local R, page = open(nil, nil, "find:150")
        T.eq(R.rail.rows["find:150"].spec.text, "Prey")
        T.eq(FW.Last("Search").args[1], 150); T.eq(FW.Last("Search").args[2], 0)
        T.falsy(page.filters:IsShown(), "nothing to filter by in the Americas")
        click(R.rail.rows["find:pvp"])
        T.eq(page.viewButtons[1].text:GetText(), "Arenas"); T.eq(page.viewButtons[3].text:GetText(), "Rated Battlegrounds")
        T.eq(FW.Last("Search").args[3], 8, "PvP")
        clean()
    end)
    table.remove(LR.CATEGORIES, 5)
    if not ok then error(err, 0) end
end)

T.test("lfg retail find: raids come as current and older ones", function()
    local R, page = open({ G(1, { act = 5 }) }, nil, "find:3")
    T.eq(page.viewButtons[1].text:GetText(), "Current raids"); T.eq(page.viewButtons[2].text:GetText(), "Older raids")
    T.eq(FW.Last("Search").args[2], 1)
    click(page.viewButtons[2])
    T.eq(FW.Last("Search").args[2], 2); T.eq(LR.Calls("Search"), 2)
    T.eq(#page.table.rows, 0)
    click(R.rail.rows["find:2"]); click(R.rail.rows["find:3"])
    T.eq(FW.Last("Search").args[2], 2, "it comes back to the older ones")
    clean()
end)

T.test("lfg retail find: opened by a key it doesn't search by itself", function()
    local R, page = open({ G(1, {}) })
    R.Close(); LR.Settle()
    local n = LR.Calls("Search")
    stub.hardware = 0
    LR.Event("AJ_PVE_LFG_ACTION")
    LR.Settle()
    T.eq(R.page, "find:2"); T.eq(LR.Calls("Search"), n)
    T.eq(order(page), "1", "the groups it had")
    R.Close(); LR.Settle()
    R.Find.key = nil
    LR.Event("AJ_PVE_LFG_ACTION")
    T.eq(LR.Calls("Search"), n)
    T.eq(page.note.go.text:GetText(), "Find groups")
    click(page.note.go)
    T.eq(LR.Calls("Search"), n + 1)
    clean()
end)

T.test("lfg retail find: the game's search box is borrowed and given back whole", function()
    local R, page = open({ G(1, {}) })
    local e = FW.Box()
    T.eq(e:GetParent(), page.box); T.eq(e.Left:GetAlpha(), 0)
    T.eq(page.box.hint:GetText(), "Search key numbers, dungeons...")
    FW.Type("+12")
    T.falsy(page.box.hint:IsShown()); T.truthy(page.box.clear:IsShown())
    local n = LR.Calls("Search")
    FW.Press("OnEnterPressed")
    T.eq(LR.Calls("Search"), n + 1); T.eq(FW.Last("Search").text, "+12", "the server gets the words"); T.falsy(e:HasFocus())
    FW.Type("+13")
    FW.Press("OnEscapePressed")
    T.falsy(e:HasFocus()); T.eq(e:GetText(), "+13", "Escape only leaves the box")
    click(page.box.clear)
    T.eq(e:GetText(), ""); T.eq(LR.Calls("Search"), n + 2, "the X searches again without it")
    FW.Type("old")
    R.Close(); LR.Settle()
    T.eq(e:GetParent(), LFGListFrame.SearchPanel); T.eq(e.Left:GetAlpha(), 1); T.eq(e:GetWidth(), 228)
    local _, to, _, x, y = e:GetPoint(1)
    T.eq(to, LFGListFrame.SearchPanel); T.eq(x, 14); T.eq(y, -55)
    e:GetScript("OnEnterPressed")(e)   -- its own script again, in its own window
    clean()
end)

T.test("lfg retail find: suggestions by arrows, Tab, Enter and click", function()
    local _, page = open()
    local list = page.box.list
    FW.Type("matching")
    LR.Settle()
    T.truthy(list:IsShown())
    T.eq(list.rows[1].text:GetText(), "Matching dungeon 24", "the highest level first")
    T.eq(list.rows[2].text:GetText(), "Matching dungeon 25", "then the closest to your item level that you meet")
    has(list.rows[6].text:GetText(), "3"); T.eq(list.rows[6].id, nil, "the rest is only a count")
    FW.Press("OnArrowPressed", "UP")
    T.eq(list.lit, list.rows[5].id, "up from nothing is the last")
    FW.Press("OnArrowPressed", "DOWN")
    T.eq(list.lit, list.rows[1].id, "round the end")
    FW.Press("OnTabPressed")
    T.eq(list.lit, list.rows[2].id)
    local n = LR.Calls("Search")
    FW.Press("OnEnterPressed")
    T.eq(FW.Last("SetSearchToActivity").args[1], 25); T.eq(LR.Calls("Search"), n + 1); T.eq(FW.Last("Search").text, "Matching dungeon 25")
    LR.Settle(20)
    T.falsy(list:IsShown())
    FW.Type("matching")
    click(list.rows[1])
    T.eq(FW.Last("SetSearchToActivity").args[1], 24); T.eq(LR.Calls("Search"), n + 2)
    clean()
end)

T.test("lfg retail find: the key range hint shows once to players who run keys", function()
    _G.LE_FRAME_TUTORIAL_KEY_RANGE_GROUP_FINDER, _G.KEY_RANGE_GROUP_FINDER_HELPTIP = 7, "Type +10-12."
    local seen = false
    local get, set = _G.GetCVarBitfield, _G.SetCVarBitfield
    local _, page = open(nil, { score = 2000 })
    _G.GetCVarBitfield = function() return seen end
    _G.SetCVarBitfield = function() seen = true end
    local e = FW.Box()
    e:SetFocus(); LR.Settle()
    T.truthy(page.box.list:IsShown()); T.eq(page.box.list.tip:GetText(), "Type +10-12.")
    e:ClearFocus(); LR.Settle(20)
    T.truthy(seen); T.falsy(page.box.list:IsShown())
    e:SetFocus(); LR.Settle()
    T.falsy(page.box.list:IsShown())
    _G.GetCVarBitfield, _G.SetCVarBitfield, _G.LE_FRAME_TUTORIAL_KEY_RANGE_GROUP_FINDER, _G.KEY_RANGE_GROUP_FINDER_HELPTIP = get, set, nil, nil
    clean()
end)

T.test("lfg retail find: failed, none found, silenced", function()
    local R, page = open(nil, nil, nil, true)
    LR.Event("LFG_LIST_SEARCH_FAILED", "")
    T.eq(page.note.title:GetText(), "The search didn't work")
    stub.Advance(6); stub.RunTickers()
    click(page.note.go)
    T.eq(LR.Calls("Search"), 2)
    FW.Answer()
    T.eq(page.note.title:GetText(), "No groups yet"); T.truthy(page.note.go:IsShown())
    click(page.note.go)
    T.eq(R.page, "group")
    clean()
    local _, quiet = open(nil, { silenced = true }, nil, true)
    T.eq(LR.Calls("Search"), 0); T.eq(quiet.note.text:GetText(), "This account is silenced."); T.truthy(quiet.refresh.off)
    clean()
end)

-- The server refuses searches that come too close together, and asking again at once
-- only gets the next one refused too.
T.test("lfg retail find: a refused search waits before the next one goes out", function()
    local R, page = open(nil, nil, nil, true)
    LR.Event("LFG_LIST_SEARCH_FAILED", "")
    has(page.note.go.text:GetText(), "(6)"); T.truthy(page.note.go.off, "Try again waits"); T.truthy(page.refresh.off, "Refresh too")
    click(page.note.go); click(page.refresh)
    T.eq(LR.Calls("Search"), 1, "a click in the wait sends nothing")
    click(R.rail.rows["find:3"])
    T.eq(LR.Calls("Search"), 1, "another page doesn't either")
    T.eq(page.note.title:GetText(), "The search didn't work")
    stub.Advance(4); stub.RunTickers()
    has(page.note.go.text:GetText(), "(2)")
    stub.Advance(2); stub.RunTickers()
    T.eq(page.note.go.text:GetText(), "Try again"); T.falsy(page.note.go.off); T.falsy(page.refresh.off)
    click(page.note.go)
    T.eq(LR.Calls("Search"), 2); T.eq(FW.Last("Search").args[1], 3, "the page in view")
    FW.Answer()
    T.falsy(page.refresh.off)
    stub.RunTickers(); T.falsy(R.Queue.ticker, "nothing left to count")
    clean()
end)

T.test("lfg retail find: Refresh waits for the answer, and one that never comes counts as failed", function()
    local R, page = open({ G(1, {}) }, nil, nil, true)
    T.truthy(page.refresh.off, "one search at a time"); T.falsy(page.refresh:IsEnabled())
    stub.Advance(14); stub.RunTickers()
    T.eq(page.note.title:GetText(), "Looking for groups")
    stub.Advance(1); stub.RunTickers()
    T.eq(page.note.title:GetText(), "The search didn't work"); T.falsy(page.note.go.off, "nothing was refused")
    FW.Answer()
    T.eq(order(page), "1", "a late answer still counts"); T.falsy(page.note:IsShown())
    clean()
end)

T.test("lfg retail find: coming right back to a page keeps the groups just found", function()
    local R, page = open({ G(1, {}) })
    click(R.rail.rows.dungeons); click(R.rail.rows["find:2"])
    T.eq(LR.Calls("Search"), 1); T.eq(order(page), "1")
    click(R.rail.rows.dungeons)
    stub.Advance(11)
    click(R.rail.rows["find:2"])
    T.eq(LR.Calls("Search"), 2, "old ones are searched again")
    clean()
end)

T.test("lfg retail find: a favorite dungeon comes first in the filters and in the form", function()
    local R, page, DUI = open({ G(1, {}) })
    local was = {}
    for i, d in ipairs(R.Filter.Dungeons()) do was[i] = d.id end
    local art = piece(page, "pics")
    local on = art.pics[2].on
    stub.Key(function() art.pics[2]:Click("RightButton") end); LR.Settle(8)
    T.truthy(DUI.Lfg.Filters.Favorites()[was[2]])
    art = piece(page, "pics")
    T.eq(art.pics[1].id, was[2]); T.eq(art.pics[2].id, was[1], "the rest keep their order")
    T.truthy(art.pics[1].star:IsShown()); T.falsy(art.pics[3].star:IsShown())
    T.eq(art.pics[1].on, on, "a star never changes what is ticked")
    click(R.rail.rows.group)
    local things = R.Post.Things()
    T.eq(things[1].group, was[2], "and in the list of dungeons to start a group for")
    stub.Key(function() art.pics[1]:Click("RightButton") end); LR.Settle(8)
    T.eq(R.Filter.Dungeons()[1].id, was[1])
    clean()
end)

T.test("lfg retail find: the filter panel holds the game's whole menu", function()
    local _, page = open({ G(1, {}) })
    T.truthy(page.panel:IsShown())
    for _, key in ipairs({ "hasTank", "hasHealer", "needsTank", "needsDamage", "needsMyClass" }) do T.truthy(pick(page, key), key) end
    T.falsy(pick(page, "needsHealer"), "only the roles your class can take are asked for")
    T.eq(#menu(page, 1).keys, 4); T.eq(#menu(page, 2).keys, 4)
    has(menu(page, 1).text:GetText(), "Any difficulty"); has(menu(page, 2).text:GetText(), "Any playstyle")
    click(menu(page, 2))
    T.eq(DaylightUI.Widgets.menuOwner, menu(page, 2), "and it opens")
    T.eq(#piece(page, "pics").pics, 3, "a nameless dungeon isn't listed")
    has(section(page, "dungeons").text:GetText(), "3 / 3")
    T.truthy(piece(page, "slider"))
    clean()
end)

T.test("lfg retail find: a click saves, doesn't search, and hides what doesn't fit", function()
    local R, page = open({ G(1, { who = { { "TANK", "WARRIOR", "Protection", true }, { "DAMAGER", "MAGE" }, { "DAMAGER", "MAGE" }, { "DAMAGER", "ROGUE" } } }),
        G(2, { act = 2 }) })
    local n = LR.Calls("Search")
    click(pick(page, "needsDamage"))
    T.eq(FW.state.filter.needsDamage, true); T.eq(LR.Calls("Search"), n)
    T.eq(order(page), "2")
    has(page.filters.text:GetText(), "1", "the button counts it")
    click(pick(page, "needsDamage"))
    T.eq(order(page), "2 1")
    -- One dungeon off the list.
    local pics = piece(page, "pics").pics
    click(pics[1])
    T.eq(#FW.state.filter.activities, 2)
    T.eq(order(page), "2")
    click(section(page, "dungeons").action)
    T.eq(#FW.state.filter.activities, 3)
    click(section(page, "dungeons").action)
    T.eq(#FW.state.filter.activities, 0); T.eq(order(page), "2 1", "none picked means all")
    local kept = FW.state.filter.difficultyMythicPlus
    R.Filter.Flip("difficultyMythicPlus")
    T.eq(FW.state.filter.difficultyMythicPlus, not kept); T.eq(order(page), kept and "" or "2 1")
    clean()
end)

T.test("lfg retail find: a rating to ask for, and Reset searches", function()
    local _, page = open({ G(1, { leaderOverallDungeonScore = 1500 }), G(2, { leaderOverallDungeonScore = 2500 }) })
    local e = piece(page, "slider").slider.box
    e:SetFocus(); stub.Key(function() e:SetText("2000"); e:GetScript("OnEnterPressed")(e) end); LR.Settle(3)
    T.eq(FW.state.filter.minimumRating, 2000)
    T.eq(order(page), "2")
    e:ClearFocus()
    local n = LR.Calls("Search")
    click(page.panel.reset)
    T.eq(LR.Calls("Search"), n + 1); T.eq(FW.state.filter.minimumRating, 0); T.eq(#FW.state.filter.activities, 3); T.eq(FW.state.filter.generalPlaystyle3, true)
    clean()
end)

T.test("lfg retail find: languages where there is a choice, and alone below the top level", function()
    local _, page = open({ G(1, {}) }, { region = "EU", level = 80 })
    T.truthy(page.filters:IsShown())
    T.falsy(piece(page, "pics"), "the rest of the menu is for the top level")
    if page.side ~= "filter" then click(page.filters) end
    local head = section(page, LANGUAGES_LABEL or "Languages")
    has(string.lower(head.text:GetText()), "english")
    click(head.action)
    local c, own, other = checks(page), nil, nil
    for word, b in pairs(c) do if b:IsEnabled() then other = b else own = b end end
    T.eq(own.tick.on, true, "your own language stays on"); T.truthy(other)
    local n = LR.Calls("Search")
    click(other)
    T.truthy(FW.state.languages.deDE or FW.state.languages.frFR); T.eq(LR.Calls("Search"), n)
    clean()
end)

T.test("lfg retail find: your filters saved as a set, back with a click", function()
    local R, page = open({ G(1, {}) })
    click(pick(page, "needsDamage"))
    T.truthy(R.Filter.BOOK.put)
    DaylightUI.Lfg.Filters.SaveSet("My keys", R.Filter.BOOK)
    R.Find.Filtered()
    local p = piece(page, "buttons")
    T.eq(p.buttons[1].text:GetText(), "My keys"); T.truthy(p.buttons[1].active, "it is what you have now")
    T.eq(p.buttons[2].text:GetText(), "+ Save")
    click(page.panel.reset); FW.Answer()
    T.eq(FW.state.filter.needsDamage, false); T.falsy(piece(page, "buttons").buttons[1].active)
    local n = LR.Calls("Search")
    click(piece(page, "buttons").buttons[1])
    T.eq(FW.state.filter.needsDamage, true); T.eq(LR.Calls("Search"), n)
    T.eq(#DaylightUI.Lfg.Filters.Sets(), 0, "Forever's sets are another list")
    clean()
end)

T.test("lfg retail find: the game's order", function()
    local full = { { "TANK", "WARRIOR", "", true }, { "DAMAGER", "MAGE" }, { "DAMAGER", "MAGE" }, { "DAMAGER", "MAGE" } }
    local R, page = open({ G(1, { who = full }), G(2, {}), G(3, { numGuildMates = 1 }), G(4, { numCharFriends = 1 }), G(5, { numBNetFriends = 1 }),
        G(6, { isWarMode = true }), G(7, {}), G(8, { missed = true }) }, { apps = { [2] = { "declined" }, [8] = { "applied", nil, 252 } } })
    T.eq(order(page), "5 4 3 7 6 1 2 8", "friends, guild, war mode, oldest, no place for you, turned you down; a sign-up not found last")
    clean()
end)

T.test("lfg retail find: a row says what you would want to know first", function()
    local R, page = open({
        G(1, { name = "+12 chill", comment = "have bl", leaderOverallDungeonScore = 2684, generalPlaystyle = 2, numBNetFriends = 1, voiceMode = 2, newPlayerFriendly = true,
            who = { { "TANK", "DRUID", "Guardian", true }, { "DAMAGER", "MAGE", "Frost" }, { "DAMAGER", "ROGUE", "", false, true } } }),
        G(2, { numGuildMates = 1 }), G(3, { censored = true, name = "bad" }), G(4, {}) })
    local b = row(page, 1)
    T.eq(b.name:GetText(), "+12 chill"); T.eq(b.note:GetText(), "have bl"); T.eq(b.rating:GetText(), "2684")
    local sub = b.sub:GetText()
    for _, w in ipairs({ "Altar of Fangs", "Leader1", "Friend in group", "New player friendly", "Discord", "2 min" }) do has(sub, w) end
    has(sub, R.Find.Hex(DaylightUI.Style.ClassColor("DRUID")) .. "Leader1", "in the leader's class color")
    local r = b.name:GetTextColor()
    T.near(r, 0.51, 0.02, "a friend's group in the game's blue")
    local s = b.places.spots
    T.eq(s[1].class:IsShown(), true); T.truthy(s[2].open:IsShown() and not s[2].class:IsShown(), "the healer is open")
    T.truthy(s[4].left:IsShown() and not s[3].left:IsShown(), "who left a key is marked"); T.truthy(s[5].open:IsShown())
    has(row(page, 2).sub:GetText(), "Guild member in group")
    local c = row(page, 3)
    hasnt(c.name:GetText(), "bad"); T.truthy(c.show:IsShown())
    click(c.show)
    T.eq(FW.Last("Reveal").args[1], 3); T.eq(row(page, 3).name:GetText(), "bad")
    FW.Update(4, { isDelisted = true }); LR.Settle(3)
    has(row(page, 4).sub:GetText(), "No longer listed"); T.falsy(row(page, 4).go:IsShown())
    clean()
end)

T.test("lfg retail find: a row's words end before the rating and the places", function()
    local _, page = open({ G(1, { name = string.rep("long title ", 12), comment = "note", leaderOverallDungeonScore = 2684 }),
        G(2, { name = "short", comment = string.rep("long note ", 20) }), G(3, { act = 3, name = string.rep("long title ", 12) }) })
    local function ends(fs, b)
        for i = 1, fs:GetNumPoints() do
            local at, to, on, x, y = fs:GetPoint(i)
            if string.find(at, "RIGHT") then return to == b and on == "RIGHT" and x, y end
        end
    end
    for id, column in pairs({ [1] = 52 + 11, [2] = 0, [3] = 0 }) do
        local b = row(page, id)
        local limit = -(8 + 92 + 12 + b.places:GetWidth() + column + 8)
        T.eq(ends(b.sub, b), limit, "line two of " .. id)
        local _, y = ends(b.sub, b)
        local _, _, _, _, left = b.sub:GetPoint(1)
        T.eq(y, left, "its two ends are level")
        T.eq(ends(id == 2 and b.note or b.name, b), limit, "line one of " .. id)
    end
    clean()
end)

T.test("lfg retail find: raids count roles, custom groups count heads, open worlds show classes", function()
    local R, page = open({ G(1, { act = 5, who = { { "TANK", "WARRIOR", "", true }, { "TANK", "DRUID" }, { "DAMAGER", "MAGE" } } }) }, nil, "find:3")
    local p = row(page, 1).places
    T.truthy(p.counts.TANK:IsShown()); T.eq(p.counts.TANK.n:GetText(), "2"); T.eq(p.counts.HEALER.n:GetText(), "0"); T.falsy(p.spots[1]:IsShown())
    FW.state.groups = { G(2, { act = 8, who = { { "TANK", "WARRIOR", "", true }, { "DAMAGER", "MAGE" } } }) }
    click(R.rail.rows["find:6"]); FW.Answer()
    p = row(page, 2).places
    T.truthy(p.n:IsShown()); T.eq(p.n:GetText(), "2"); T.falsy(p.counts.TANK:IsShown())
    FW.state.groups = { G(3, { act = 7 }) }
    click(R.rail.rows["find:1"]); FW.Answer()
    p = row(page, 3).places
    T.truthy(p.spots[1].class:IsShown()); T.falsy(p.spots[1].role:IsShown(), "no roles out there")
    clean()
end)

T.test("lfg retail find: a party that turned you down stays marked under a new listing", function()
    local _, page = open({ G(1, {}), G(2, {}) }, { apps = { [1] = { "applied", nil, 100 } } })
    FW.App(1, "declined")
    T.eq(row(page, 1).state:GetText(), LFG_LIST_APP_DECLINED or "Declined")
    T.eq(order(page), "1 2", "the list doesn't jump")
    FW.state.apps = {}
    FW.state.groups = { G(11, { partyGUID = "Party-1" }), G(2, {}) }
    click(page.refresh); FW.Answer()
    T.eq(order(page), "2 11"); T.eq(row(page, 11).state:GetText(), LFG_LIST_APP_DECLINED or "Declined"); T.falsy(row(page, 11).go:IsShown())
    clean()
end)

T.test("lfg retail find: a quest's eye shows its groups without a second search", function()
    local R, page = open({ G(1, { act = 7 }) })
    local n = LR.Calls("Search")
    LFGListFrame.SearchPanel.categoryID, LFGListFrame.SearchPanel.filters = 1, 0
    LR.Call("LFGListUtil_FindQuestGroup", 55)
    LR.Settle()
    T.eq(R.page, "find:1"); T.eq(LR.Calls("Search"), n, "the game's own search is on its way")
    T.eq(page.note.title:GetText(), "Looking for groups")
    FW.Answer()
    T.eq(order(page), "1")
    clean()
end)

T.test("lfg retail find: a group from Quick Join opens picked, on its own page, and stays until you search", function()
    local R, page = open({ G(1, {}) })
    FW.state.known = { G(1, {}), G(5, { act = 7 }) }   -- the client knows one no search found
    local n = LR.Calls("Search")
    T.truthy(R.ShowGroup(5)); LR.Settle()
    T.eq(R.page, "find:1"); T.eq(LR.Calls("Search"), n, "nothing is searched")
    T.eq(page.card.g and page.card.g.id, 5); T.truthy(page.card:IsShown())
    T.truthy(find(page, 5), "its row is there")
    -- From a closed window too.
    R.Close(); LR.Settle(40)
    T.truthy(R.ShowGroup(1)); LR.Settle()
    T.truthy(DaylightUI.Win.IsOpen(R.frame)); T.eq(R.page, "find:2"); T.eq(page.card.g and page.card.g.id, 1)
    T.eq(R.Groups.guest, 1)
    click(page.refresh); FW.Answer()
    T.isnil(R.Groups.guest, "a search lets it go")
    T.falsy(R.ShowGroup(99), "one the client doesn't know")
    clean()
end)

T.test("lfg retail find: a tracker search while your group is listed asks in Daylight UI's own box", function()
    local R, page, DUI = open({ G(1, { act = 7 }) }, { listed = true })
    _G.LFGListUtil_CanListGroup = function() return true end
    _G.QuestUtils_GetQuestName = function(id) return "Quest " .. id end
    local popup = 0
    _G.LFGListUtil_FindQuestGroup = function()
        T.falsy(C_LFGList.HasActiveEntryInfo(), "searched while listed: the game would ask with its own pop-up, from here")
        popup = popup + 1
    end
    R.FindFor("quest", 55)
    T.eq(popup, 0); T.eq(DUI.Widgets.Asking().key, "lfgDelist")
    click(DaylightUIAsk.foot.buttons[1])
    T.eq(LR.Calls("Remove"), 1); T.eq(popup, 0, "a search takes a click of its own")
    T.eq(DUI.Widgets.Asking() and DUI.Widgets.Asking().key, "lfgSearch"); has(DUI.Widgets.Asking().text, "Quest 55")
    click(DaylightUIAsk.foot.buttons[1])
    T.eq(popup, 1)
    popup = 0
    R.FindFor("quest", 56)
    T.eq(popup, 1, "not listed: straight on"); T.falsy(DUI.Widgets.Asking())
    _G.LFGListUtil_CanListGroup, _G.QuestUtils_GetQuestName = nil, nil
    clean()
end)

T.test("lfg retail find: while you are listed the way back is there", function()
    local R, page = open({ G(1, {}) }, { listed = true })
    has(page.start.text:GetText(), "Back to your group")
    T.near(row(page, 1).go:GetAlpha(), 0.5, 0.01, "signing up is off")
    click(row(page, 1).go)
    T.eq(page.card.reason:GetText(), "Not while listed.", "and the card says why")
    click(page.start)
    T.eq(R.page, "group")
    clean()
end)

T.test("lfg retail find: opens in a fight, draws, compares nothing", function()
    local groups = {}
    for i = 1, 12 do groups[i] = G(i, { comment = "note " .. i, leaderOverallDungeonScore = 1000 + i, generalPlaystyle = 1 + i % 4, voiceMode = 2,
        who = { { "TANK", "WARRIOR", "", true }, { "DAMAGER", "MAGE" } } }) end
    local DUI = stub.Load({ game = "retail", before = FW.world({ groups = groups, apps = { [3] = { "applied", nil, 200 } } }) })
    LR.Settle(3)
    FW.BossFight(true)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    click(R.rail.rows["find:2"])
    local page = R.frame.pages.find
    lay(page)
    FW.Answer()
    T.truthy(R.frame:IsVisible()); T.eq(#page.table.rows, 12)
    T.truthy(DUI.IsSecret(row(page, page.table.rows[1].id).name:GetText()), "the title is only shown")
    click(row(page, page.table.rows[1].id)); hover(row(page, page.table.rows[2].id))
    FW.Update(4); FW.Update(3); LR.Settle(5)
    click(page.filters)
    click(pick(page, "needsDamage"))
    click(page.refresh); FW.Answer()
    clean()
    FW.BossFight(false); LR.Event("PLAYER_REGEN_ENABLED"); FW.Answer()
    T.eq(row(page, page.table.rows[2].id).name:GetText(), "Group " .. page.table.rows[2].id, "readable again after it")
    clean()
end)

T.test("lfg retail find: in a fight a group read before keeps what is known", function()
    local _, page = open({ G(1, { leaderOverallDungeonScore = 2684, comment = "x" }), G(2, {}) })
    FW.BossFight(true)
    FW.Update(1); LR.Settle(5)
    T.eq(row(page, 1).rating:GetText(), "2684"); has(row(page, 1).sub:GetText(), "Altar of Fangs")
    clean()
    FW.BossFight(false)
end)

T.test("lfg retail find: a storm of updates keeps the picked group and its card", function()
    local groups = {}
    for i = 1, 100 do groups[i] = G(i, {}) end
    local R, page = open(groups)
    page.table:Scroll(53 * 40)
    local at = page.table.at
    T.truthy(row(page, 45), "row 45 is in view")
    click(row(page, 45))
    local b, sets = row(page, 45), 0
    local set = page.table.SetRows
    page.table.SetRows = function(...) sets = sets + 1; return set(...) end
    for tick = 1, 20 do
        for i = 1, 10 do FW.Update((tick * 7 + i) % 100 + 1, { age = tick }) end
        if tick == 10 then FW.Update(46, { isDelisted = true }) end
        LR.Settle(1)
    end
    T.eq(sets, 0, "the list is never rebuilt under the mouse")
    T.eq(page.table.at, at); T.eq(row(page, 45), b); T.eq(page.card.g.id, 45); T.eq(page.table.picked, 45)
    T.eq(page.card.title:GetText(), "Group 45"); has(row(page, 46).sub:GetText(), "No longer listed")
    -- The whole list again, one gone: the pick and the place hold.
    table.remove(groups, 10)
    page.table.SetRows = nil
    LR.Event("LFG_LIST_UPDATE_SEARCH_RESULTS")
    T.eq(page.card.g.id, 45); T.eq(page.table.at, at)
    clean()
end)

T.test("lfg retail find: right click whispers, reports, and says why it can't whisper", function()
    local _, page, DUI = open({ G(1, {}), G(2, { leaderName = false }) })
    local got
    local was = DUI.Widgets.OpenMenu
    DUI.Widgets.OpenMenu = function(_, keys, values, _, pick, _, opts) got = { keys = table.concat(keys, " "), values = values, pick = pick, opts = opts } end
    row(page, 1):GetScript("OnClick")(row(page, 1), "RightButton")
    T.eq(got.keys, "title whisper ask report ad"); T.truthy(got.opts.atCursor)
    local to
    local whisper = DUI.Lfg.Data.Whisper
    DUI.Lfg.Data.Whisper = function(n) to = n end
    got.pick("whisper"); got.pick("report"); got.pick("ad")
    T.eq(to, "Leader1"); T.eq(FW.Last("Report").args[2], "Leader1"); T.eq(FW.Last("Advertisement").args[1], 1)
    row(page, 2):GetScript("OnClick")(row(page, 2), "RightButton")
    T.eq(got.keys, "title whisper why report ad"); has(got.values.why, "Sign up first"); T.truthy(got.opts.hints.whisper)
    DUI.Widgets.OpenMenu, DUI.Lfg.Data.Whisper = was, whisper
    clean()
end)

T.test("lfg retail find: your Ask to Join message goes to the leader, asked about the first time", function()
    local _, page, DUI = open({ G(1, {}) })
    _G.C_SpecializationInfo = setmetatable({ GetSpecialization = function() return 3 end, GetSpecializationInfo = function() return 73, "Protection" end }, { __index = C_SpecializationInfo })
    local W, menu, asked = DUI.Widgets, W, nil
    local wasMenu, wasAsk = W.OpenMenu, W.Ask
    W.OpenMenu = function(_, _, _, _, pick) menu = pick end
    W.Ask = function(spec) asked = spec end
    local sent = {}
    _G.C_ChatInfo = setmetatable({ SendChatMessage = function(text, kind, _, to) sent[#sent + 1] = { text, kind, to } end, InChatMessagingLockdown = function() return false end }, { __index = C_ChatInfo })
    row(page, 1):GetScript("OnClick")(row(page, 1), "RightButton")
    menu("ask")
    T.eq(#sent, 0, "nothing goes out before your yes")
    local R = DUI.Lfg.Retail
    DUI.Lfg.Names.BY_ACTIVITY[R.Groups.Read(1).act] = "Ragefire Chasm"
    T.isnil(DUI.Lfg.Names.English(R.Groups.Read(1).act), "Forever's dungeon names stay out")
    has(asked.text, "Leader1"); has(asked.text, "protection")
    asked.onYes()
    T.eq(#sent, 1); T.eq(sent[1][3], "Leader1"); has(sent[1][1], "I am a protection ")
    T.falsy(sent[1][1]:find("%", 1, true), "every word filled in: " .. sent[1][1])
    W.OpenMenu, W.Ask = wasMenu, wasAsk
    clean()
end)

T.test("lfg retail find: notes can stay out of the list", function()
    local _, page, DUI = open({ G(1, { comment = "voice optional" }) })
    T.truthy(row(page, 1).note:IsShown())
    DUI:Set("GroupFinder", "showNotes", false); LR.Settle(4)
    T.falsy(row(page, 1).note:IsShown())
end)

T.test("lfg retail find: closed, nothing runs", function()
    local R, page = open({ G(1, {}) }, { apps = { [1] = { "applied", nil, 100 } } })
    T.truthy(R.Queue.ticker, "the sign-up's clock runs")
    R.Close(); LR.Settle(40)
    R.Queue.Tick()
    T.falsy(R.Queue.ticker)
    clean()
end)
