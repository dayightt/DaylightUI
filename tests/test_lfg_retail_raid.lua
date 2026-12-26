local stub = require("stub")
local LR = require("lfgretail")

-- Retail's group finder: the Raid Finder page.

local function open(queue, spec)
    spec = spec or {}
    spec.queue = queue
    local DUI = stub.Load({ game = "retail", before = LR.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    stub.Key(function() R.rail.rows.raidfinder:Click() end)
    LR.Settle()
    return R, R.frame.pages.raidfinder, LR.queue
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(12) end
local function find(page, id) for i, d in ipairs(page.table.rows) do if d.id == id then return d, i end end end
local function row(page, id) local _, i = find(page, id); return page.table:Row(i) end
local function press(page, id) click(row(page, id)) end
local function hover(b) b:GetScript("OnEnter")(b); return LR.Tip() end
local function has(text, want, why) T.truthy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function hasnt(text, want, why) T.falsy(string.find(text or "", want, 1, true), (why or "") .. ": no '" .. want .. "' in '" .. tostring(text) .. "'") end
local function card(page)
    local out = {}
    for _, b in ipairs(page.card.body.pieces) do
        for _, k in ipairs({ "text", "label", "name", "value" }) do
            local fs = b[k]
            if type(fs) == "table" and fs.GetText and fs:IsShown() and fs:GetText() then out[#out + 1] = fs:GetText() end
        end
    end
    return table.concat(out, " | ")
end
local function args(kind) for i = #LR.state.calls, 1, -1 do if LR.state.calls[i].kind == kind then return LR.state.calls[i].args end end end
local BOSSES = { [3301] = { { "Nek'zali", true }, { "The Sentinels", true } }, [3302] = { { "The Lost Explorers", true }, { "Vashnik", false } } }

T.test("lfg retail raids: wings under their raid, with bosses dead or alive", function()
    local _, page = open({ bosses = BOSSES })
    local order = {}
    for _, d in ipairs(page.table.rows) do order[#order + 1] = d.id or d.text end
    T.eq(table.concat(order, " "), "The Venomous Abyss 3301 3302 3303 Other raids 3310", "a wing listed late still joins its raid")
    T.eq(find(page, 3301).state, "2 / 2 killed"); T.eq(find(page, 3302).state, "1 / 2 killed")
    has(find(page, 3302).sub, "The Lost Explorers"); has(find(page, 3302).sub, "Vashnik")
    local tip = hover(row(page, 3302))
    has(tip, "Raid bosses"); has(tip, "The Lost Explorers = Looted"); has(tip, "Vashnik = Alive")
    T.eq(page.pick, 3301, "the client's best choice")
    press(page, 3302)
    T.eq(page.card.title:GetText(), "The Essence of Venom"); T.eq(page.card.sub:GetText(), "The Venomous Abyss")
    has(card(page), "Vashnik"); has(card(page), "Alive"); has(card(page), "1 / 2"); has(card(page), "The poison wells.")
    hasnt(card(page), "The first clear pays more.", "nothing to pay, no sentence")
    clean()
end)

T.test("lfg retail raids: two wings queued, one left, the other stays", function()
    local R, page, Q = open()
    local go = page.card.go
    T.eq(go.text:GetText(), "Find Group")
    click(go)
    T.eq(args("JoinSingleLFG")[1], 3); T.eq(args("JoinSingleLFG")[2], 3301)
    press(page, 3302)
    T.eq(go.text:GetText(), "Find Group", "this wing isn't queued")
    click(go)
    T.truthy(Q.rf[3301] and Q.rf[3302], "both")
    Q.rf[3301], Q.rf[3302] = GetTime() - 700, GetTime() - 185
    LR.Event("LFG_UPDATE")
    T.eq(find(page, 3301).state, "Queued  ·  11:40"); T.eq(find(page, 3302).state, "Queued  ·  3:05")
    T.eq(page.table.rows[1].count, "2 queued")
    T.eq(go.text:GetText(), "Leave this queue  ·  3:05", "the clock of the wing picked")
    has(R.frame.sub:GetText(), "Queued for 2 raid wings  ·  11:40")
    T.eq(R.rail.rows.raidfinder.spec.value.text, "11:40", "the longest wait")
    click(go)
    T.eq(args("LeaveSingleLFG")[2], 3302)
    T.truthy(Q.rf[3301], "the other one stays")
    has(R.frame.sub:GetText(), "Queued for The Soulcoilers")
    clean()
end)

T.test("lfg retail raids: a dungeon queue and a raid queue at once each keep their own", function()
    local R, page, Q = open({ queued = { [2747] = true }, rf = { [3302] = 0 } })
    Q.since, Q.rf[3302] = GetTime() - 60, GetTime() - 120
    LR.Event("LFG_UPDATE")
    has(R.frame.sub:GetText(), "Queued for Random Heroic (Midnight)  ·  1:00"); has(R.frame.sub:GetText(), "Queued for The Essence of Venom  ·  2:00")
    T.eq(page.card.go.text:GetText(), "Find Group", "the wing picked isn't queued")
    T.falsy(page.card.go.off)
    click(page.card.roles.TANK)
    T.eq(LR.Calls("SetLFGRoles"), 1, "its roles can still change")
    press(page, 3302)
    click(page.card.roles.TANK)
    T.eq(LR.Calls("SetLFGRoles"), 1, "frozen for the queued one")
    clean()
end)

T.test("lfg retail raids: the clocks move on together, once a second", function()
    local R, page, Q = open()
    Q.rf = { [3301] = GetTime(), [3302] = GetTime() - 10 }
    LR.Event("LFG_UPDATE")
    T.truthy(R.Queue.ticker)
    local later = GetTime() + 5
    _G.GetTime = function() return later end
    R.Queue.Tick()
    T.eq(row(page, 3301).state:GetText(), "Queued  ·  0:05"); T.eq(row(page, 3302).state:GetText(), "Queued  ·  0:15")
    T.eq(page.card.go.text:GetText(), "Leave this queue  ·  0:05")
    clean()
end)

T.test("lfg retail raids: a role check and a found group are the wing's own", function()
    local R, page, Q = open({ rfCheck = 3302 })
    T.eq(find(page, 3302).state, "Role check"); T.eq(find(page, 3301).state, "", "nothing known about its bosses")
    has(R.frame.sub:GetText(), "Role check")
    T.eq(page.card.go.text:GetText(), "Find Group", "the picked wing has none")
    press(page, 3302)
    T.eq(page.card.go.text:GetText(), "Leave Queue"); T.falsy(page.card.go.off)
    Q.rfCheck, Q.rfFound = nil, 3302
    LR.Event("LFG_PROPOSAL_SHOW")
    T.eq(find(page, 3302).state, "Group found")
    T.truthy(page.card.go.off, "the game's question answers that")
    clean()
end)

T.test("lfg retail raids: a locked wing says why for everyone, and which ones aren't listed", function()
    local _, page = open({ members = { { name = "Ann", class = "MAGE" } },
        locks = { [3303] = { { 1, 4, 273, 250 }, { 2, 26, 22, 0 } }, [3310] = { { 1, 4, 273, 250 } }, [3302] = { { 2, 4, 273, 240 } } }, notJoinable = { [3310] = true } })
    T.eq(find(page, 3303).state, "Item level 273 needed"); T.truthy(find(page, 3303).dim)
    local tip = hover(row(page, 3303))
    has(tip, "You can't queue for this."); has(tip, "item level 273 needed, you have 250"); has(tip, "Ann misses a quest.")
    T.falsy(find(page, 3310), "the server hides it")
    T.truthy(find(page, 3302).dim, "one member is enough")
    press(page, 3303)
    T.eq(page.pick, 3301, "a locked one can't be picked")
    clean()
end)

T.test("lfg retail raids: a pick that locks moves to the client's choice, a queued one stays", function()
    local _, page, Q = open()
    press(page, 3302)
    LR.Event("LFG_LOCK_INFO_RECEIVED")
    T.eq(page.pick, 3302, "yours")
    Q.locks[3302] = { { 1, 2 } }
    Q.rf[3302] = GetTime()
    LR.Event("LFG_LOCK_INFO_RECEIVED")
    T.eq(page.pick, 3302, "still the way to leave its queue")
    T.falsy(page.card.go.off)
    Q.rf[3302] = nil
    LR.Event("LFG_UPDATE")
    T.eq(page.pick, 3301)
    clean()
end)

T.test("lfg retail raids: the season's affix, its icon on the wing and its words", function()
    local _, page = open({ affix = { [2900] = { "abyss-affix", "Venom drips from the walls." } }, bosses = BOSSES, locks = { [3303] = { { 1, 4, 273, 250 } } } })
    T.truthy(row(page, 3301).affix:IsShown()); T.eq(find(page, 3301).affix, "abyss-affix-small")
    T.falsy(row(page, 3310).affix:IsShown(), "the other raid")
    has(hover(row(page, 3301)), "Venom drips"); has(hover(row(page, 3303)), "Venom drips", "a locked one too")
    has(card(page), "Venom drips")
    clean()
end)

T.test("lfg retail raids: rewards, the bonus coin and roles follow the wing", function()
    local bag = { "Tank Bag", 1, 1, "item", 9, 4 }
    local _, page, Q = open({ rewards = { [3301] = { money = 200000, xp = 0, { "Season Currency", 1, 10, "currency", 3008, 3 } } }, done = { [3301] = true },
        short = { [3301] = { { tank = true, items = { bag } } } }, roleLocks = { [3302] = { [1] = { { reason_string = "No tanks here." } } } } })
    has(card(page), "Season Currency"); has(card(page), "Tank Bag"); has(card(page), "You had this week's.")
    T.truthy(page.card.roles.TANK.coin:IsShown())
    press(page, 3302)
    hasnt(card(page), "Tank Bag"); T.falsy(page.card.roles.TANK.coin:IsShown())
    T.truthy(page.card.roles.TANK.lock:IsShown())
    has(hover(page.card.roles.TANK), "No tanks here.")
    T.truthy(Q)
    clean()
end)

T.test("lfg retail raids: why the button is off", function()
    local _, page, Q = open({ members = { { name = "Ann", class = "MAGE" } }, leader = false, plunder = true, cross = "yes" })
    local function why() LR.Event("LFG_UPDATE"); return page.card.go.off and page.card.reason:GetText() or "on" end
    T.eq(why(), "You're queued for Plunderstorm.")
    Q.plunder, LR.state.listed = false, true
    T.eq(why(), "You can't do that while listed.")
    LR.state.listed = false
    T.eq(why(), "Not in a group of both factions.", "any group of both, whatever the wing")
    Q.cross = nil
    T.eq(why(), "You are not the party leader")
    Q.leader = true
    T.eq(why(), "on")
    T.eq(page.card.go.text:GetText(), "Join as Party")
    clean()
end)

T.test("lfg retail raids: deserter covers the page, a random dungeon's cooldown doesn't", function()
    local _, page, Q = open({ cooldown = 9999999 })
    T.falsy(page.moment:IsShown(), "only for random dungeons")
    Q.deserter = GetTime() + 90
    LR.Event("LFG_COOLDOWNS_UPDATED")
    T.truthy(page.moment:IsShown()); T.eq(page.moment.title:GetText(), "You left a raid early."); T.eq(page.moment.time:GetText(), "90 sec")
    T.truthy(page.card.go.off)
    Q.deserter, Q.members = nil, { { name = "Ann", class = "MAGE", deserter = true }, { name = "Bob", class = "PRIEST" } }
    LR.Event("GROUP_ROSTER_UPDATE")
    T.eq(page.moment.title:GetText(), "Someone here left a raid early.")
    has(page.moment.who:GetText(), "Ann"); hasnt(page.moment.who:GetText(), "Bob", "only the ones who did")
    clean()
end)

T.test("lfg retail raids: a raid full of deserters names eight, the rest on hover", function()
    local members = {}
    for i = 1, 20 do members[i] = { name = "P" .. i .. "x", class = "MAGE", deserter = true } end
    local _, page = open({ members = members, raid = true })
    local text = page.moment.who:GetText()
    has(text, "P8x"); hasnt(text, "P9x"); has(text, "And 12 more")
    has(hover(page.moment.names), "P20x")
    clean()
end)

T.test("lfg retail raids: find more people only for a raid's group", function()
    local _, page = open({ backfill = { "The Soulcoilers", 3301 }, finder = 3301 })
    T.eq(page.moment.title:GetText(), "Find more people for The Soulcoilers?")
    click(page.moment.yes)
    T.eq(LR.Calls("PartyLFGStartBackfill"), 1)
    _, page = open({ backfill = { "Voidscar Arena", 3109 }, finder = 3109 })
    T.falsy(page.moment:IsShown(), "a dungeon's group is the other page's")
    clean()
end)

T.test("lfg retail raids: no raid for your level", function()
    local _, page = open(nil, { level = 60 })
    T.truthy(page.moment:IsShown()); T.eq(page.moment.title:GetText(), "The next raid opens at level 90.")
    T.falsy(page.card:IsShown(), "nothing to queue for")
    _, page = open({ raids = {} })
    T.eq(page.moment.title:GetText(), "No raid for you.")
    clean()
end)

T.test("lfg retail raids: the adventure guide picks the wing", function()
    local R, page = open()
    R.Close(); LR.Settle()
    LR.Event("AJ_RAID_ACTION", 3302)
    T.eq(R.page, "raidfinder"); T.eq(page.pick, 3302)
    clean()
end)

T.test("lfg retail raids: a burst draws once, a hidden page not at all", function()
    local R, page = open()
    local filled, was = 0, page.table.SetRows
    page.table.SetRows = function(...) filled = filled + 1; return was(...) end
    for _ = 1, 40 do stub.FireEvent("LFG_UPDATE"); stub.FireEvent("GROUP_ROSTER_UPDATE") end
    LR.Settle(3)
    T.truthy(filled <= 1, filled .. " fills")
    filled = 0
    R.ShowPage("dungeons"); LR.Settle()
    LR.Event("LFG_UPDATE")
    T.eq(filled, 0, "another page shows")
    clean()
end)

T.test("lfg retail raids: an old raid's wing queued from its NPC is listed and can be left", function()
    local R, page, Q = open({ raids = { 3301, 3302 }, rf = { [3310] = 0 } })
    Q.rf[3310] = GetTime() - 30
    LR.Event("LFG_UPDATE")
    T.eq(find(page, 3310).state, "Queued  ·  0:30")
    has(R.frame.sub:GetText(), "Queued for The Tidebound Grotto")
    press(page, 3310)
    click(page.card.go)
    T.eq(args("LeaveSingleLFG")[2], 3310)
    clean()
end)

T.test("lfg retail raids: a deserter's queued wing stays in reach", function()
    local _, page, Q = open({ rf = { [3302] = 0 }, deserter = 9999999 })
    T.falsy(page.moment:IsShown())
    has(page.card.reason:GetText(), "You left a raid early. "); has(page.card.reason:GetText(), " sec", "with the time left")
    press(page, 3302)
    T.falsy(page.card.go.off)
    T.truthy(Q)
    clean()
end)

-- Scenarios ---------------------------------------------------------------------------

local function scenarios(queue, spec)
    spec = spec or {}
    spec.queue, spec.scenarios = queue, true
    local DUI = stub.Load({ game = "retail", before = LR.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    stub.Key(function() R.rail.rows.scenarios:Click() end)
    LR.Settle()
    return R, R.frame.pages.scenarios, LR.queue
end

T.test("lfg retail scenarios: a row only while the game has them", function()
    local R = open()
    T.falsy(R.rail.rows.scenarios)
    R = scenarios()
    T.truthy(R.rail.rows.scenarios)
    clean()
end)

T.test("lfg retail scenarios: a random one, its own queue, no roles", function()
    local R, page = scenarios()
    T.eq(page.pick, 900); has(card(page), "Any scenario.")
    T.falsy(page.card.roles, "the game asks for none here"); T.falsy(page.views.follower:IsShown())
    press(page, 901)
    has(card(page), "Any heroic scenario.")
    click(page.card.go)
    T.eq(args("SetLFGDungeon")[1], 4); T.eq(args("SetLFGDungeon")[2], 901); T.eq(args("JoinLFG")[1], 4)
    has(R.frame.sub:GetText(), "Queued for Random Heroic Scenario"); has(page.card.go.text:GetText(), "Leave Queue")
    T.eq(R.rail.rows.scenarios.spec.value.text, "0:00"); T.falsy(R.rail.rows.dungeons.spec.value)
    click(page.card.go)
    T.eq(args("LeaveLFG")[1], 4)
    clean()
end)

T.test("lfg retail scenarios: your own pick, and the dungeons page keeps its own", function()
    local R, page = scenarios({ members = { { name = "Ann", class = "MAGE" } } })
    click(page.views.specific)
    T.eq(page.card.reason:GetText(), "Tick at least one scenario.")
    press(page, 910); press(page, 911)
    T.eq(page.card.title:GetText(), "2 scenarios picked"); T.eq(page.card.go.text:GetText(), "Join as Group")
    click(page.card.go)
    T.eq(LR.Calls("SetLFGDungeon"), 2)
    stub.Key(function() R.rail.rows.dungeons:Click() end); LR.Settle()
    local d = R.frame.pages.dungeons
    T.truthy(d ~= page); T.eq(d.view, "random"); T.eq(d.card.go.text:GetText(), "Join as Party")
    clean()
end)

T.test("lfg retail scenarios: none for your level", function()
    local _, page = scenarios(nil, { level = 60 })
    T.eq(page.moment.title:GetText(), "Scenarios open at level 90."); T.falsy(page.card:IsShown())
    clean()
end)
