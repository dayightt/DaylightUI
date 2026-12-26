local stub = require("stub")
local LR = require("lfgretail")

-- Retail's group finder: Quick Match, Rated and Training Grounds.

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(12) end
-- The mouse on something, then a press on whatever lies under it: the secure button that
-- covers it, or the thing itself.
local function over() local b = _G.DaylightUILfgPress; return b and b:IsShown() and b or nil end
local function hover(b)
    b.GetLeft, b.GetBottom = function() return 600 end, function() return 300 end   -- the fake game lays nothing out
    b:GetScript("OnEnter")(b)
    return LR.Tip()
end
local function press(b)
    hover(b)
    local c = over()
    if c and c.row == b then stub.SecureClick(c, "LeftButton", false); LR.Settle(12) else click(b) end
end
local function open(id, pvp, spec)
    spec = spec or {}
    spec.pvp = pvp
    LR.loadedByUs = nil
    local DUI = stub.Load({ game = "retail", before = LR.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    press(R.rail.rows[id])
    return R, R.frame.pages[id], LR.pvp
end
local function find(page, id) for i, d in ipairs(page.table.rows) do if d.id == id then return d, i end end end
local function row(page, id) local _, i = find(page, id); return page.table:Row(i) end
local function pick(page, id) click(row(page, id)) end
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
local function piece(page, text)
    for _, b in ipairs(page.card.body.pieces) do
        for _, k in ipairs({ "label", "name" }) do if type(b[k]) == "table" and b[k].GetText and b[k]:GetText() == text then return b end end
    end
end
local function args(kind) for i = #LR.state.calls, 1, -1 do if LR.state.calls[i].kind == kind then return LR.state.calls[i].args end end end
local function why(page) LR.Event("PVP_REWARDS_UPDATE"); return page.off == nil and "on" or page.card.reason:GetText() end
local function names(page) local out = {}; for _, d in ipairs(page.table.rows) do out[#out + 1] = d.id or d.text end return table.concat(out, " ") end

T.test("lfg retail pvp: the game's PvP page is loaded by the game's own code, once", function()
    local R, page = open("quick")
    T.truthy(PVPUIFrame, "loaded by the press on the rail")
    T.falsy(LR.loadedByUs, "never by Daylight UI")
    T.eq(R.frame.current, "quick"); T.truthy(R.frame:IsShown())
    hover(R.rail.rows.rated)
    T.falsy(over(), "the rail's rows are plain again")
    click(R.rail.rows.rated)
    T.eq(R.frame.current, "rated")
    T.falsy(page:IsShown())
    clean()
end)

T.test("lfg retail pvp: in a fight the page opens with its rows, and says why you can't join", function()
    local DUI = stub.Load({ game = "retail", before = LR.world({}) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    stub.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    click(R.rail.rows.quick)
    local page = R.frame.pages.quick
    T.eq(find(page, "random").name, "Random Battleground")
    hover(page.card.go)
    T.falsy(over())
    T.eq(page.card.reason:GetText(), "You can join once the fight is over.")
    pick(page, "skirmish")
    T.eq(page.off, nil, "a skirmish can be joined in a fight")
    click(page.card.go)
    T.eq(args("JoinSkirmish")[1], 4)
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED"); LR.Settle()
    pick(page, "random")
    T.falsy(PVPUIFrame)
    T.eq(page.card.go.text:GetText(), "Get PvP ready", "what that press does")
    press(page.card.go)
    T.eq(R.frame.current, "quick"); T.eq(page.card.go.text:GetText(), "Join Battle")
    T.truthy(PVPUIFrame, "the first press loads the game's page")
    T.falsy(LR.loadedByUs)
    press(page.card.go)
    T.eq(args("JoinBattlefield")[1], 32, "the next one joins")
    clean()
end)

T.test("lfg retail pvp: a fight starting under the mouse takes the secure button away", function()
    local _, page = open("quick")
    hover(page.card.go)
    T.truthy(over())
    stub.enteringCombat = true
    stub.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.enteringCombat = nil
    LR.Settle()
    T.falsy(over())
    click(page.card.go)
    T.eq(LR.Calls("JoinBattlefield"), 0)
    T.eq(page.card.reason:GetText(), "You can join once the fight is over.")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED"); LR.Settle()
    T.eq(page.off, nil)
    clean()
end)

T.test("lfg retail pvp: every mode with its rewards, its tooltip and its state", function()
    local _, page, P = open("quick")
    T.eq(names(page), "Modes random epic skirmish brawl")
    T.eq(page.pick.id, "random")
    T.eq(find(page, "random").state, "First win waiting")
    local text = card(page)
    has(text, "Honor"); has(text, "450"); has(text, "Conquest"); has(text, "30")
    has(text, "TANK BONUS"); has(text, "Bonus bag for tanks"); has(text, "Tanks are needed.")
    has(hover(row(page, "random")), "Any battleground.")
    pick(page, "epic")
    has(card(page), "600"); hasnt(card(page), "BONUS")
    pick(page, "brawl")
    has(card(page), "Brawler's Bag"); has(card(page), "You can barely see.")
    has(hover(row(page, "brawl")), "Brawl: Arathi Blizzard")
    P.random.hasRandomWinToday = true
    LR.Event("PVP_RATED_STATS_UPDATE")
    T.eq(find(page, "random").state, "Done today")
    clean()
end)

T.test("lfg retail pvp: experience shows in place of honor, artifact money as its box", function()
    local _, page, P = open("quick")
    P.pays.GetRandomBGRewards = { 450, 12000, nil, { { id = 55, quantity = 2 }, { id = 1803, quantity = 5 } } }
    LR.Event("PVP_REWARDS_UPDATE")
    hasnt(card(page), "Honor"); has(card(page), "Box of Relic"); hasnt(card(page), "Echoes")
    T.eq(page.pick.rewards.xp, 12000)
    P.pays.GetRandomBGRewards = { 450, 0, nil, { { id = 1803, quantity = 5 } } }
    LR.Event("PVP_REWARDS_UPDATE")
    has(card(page), "Echoes", "alone it shows"); has(card(page), "Honor")
    clean()
end)

T.test("lfg retail pvp: the role bonus only for a class that can take it, and never with the weekend's", function()
    local _, page, P = open("quick")
    T.eq(page.pick.bonus.title, "Tank bonus")
    P.spec = 0
    LR.Event("PVP_REWARDS_UPDATE")
    hasnt(card(page), "TANK BONUS", "a class without a tank spec")
    P.spec, P.enlist = 3, { true, true }
    LR.Event("PVP_REWARDS_UPDATE")
    hasnt(card(page), "TANK BONUS"); has(card(page), "ENLISTMENT BONUS"); has(card(page), "Fifty percent more honor.")
    T.truthy(find(page, "brawl").bonus, "the brawl has its own flag")
    T.falsy(find(page, "epic").bonus); T.falsy(find(page, "skirmish").bonus)
    clean()
end)

T.test("lfg retail pvp: a mode above your level says so", function()
    local _, page = open("quick", { epic = { canQueue = false, minLevel = 95, bgID = 901 }, minLevel = 90 })
    local d = find(page, "epic")
    T.truthy(d.dim); T.eq(d.sub, "Unlocks at level 95"); T.eq(d.state, "Locked")
    pick(page, "epic")
    T.eq(page.pick.id, "random", "a locked row can't be picked")
    clean()
end)

T.test("lfg retail pvp: below the random battleground's level only single ones can be picked", function()
    local _, page = open("quick", { random = { canQueue = false, minLevel = 92, bgID = 32 } })
    T.eq(page.view, "pick"); T.truthy(page.views.modes.off)
    click(page.views.modes)
    T.eq(page.view, "pick")
    page.views.modes:GetScript("OnEnter")(page.views.modes)
    clean()
end)

T.test("lfg retail pvp: the brawl open, closed with its time, and a special event", function()
    local _, page, P = open("quick", { brawl = { canQueue = false, timeLeftUntilNextChange = 259200, brawlType = 2 } })
    local d = find(page, "brawl")
    T.truthy(d.dim); T.eq(d.state, "Closed"); has(d.sub, "Next brawl opens in 259200 sec")
    P.brawl.timeLeftUntilNextChange = 0
    LR.Event("PVP_BRAWL_INFO_UPDATED")
    T.eq(find(page, "brawl").sub, "No brawl right now")
    P.brawl = false
    LR.Event("PVP_BRAWL_INFO_UPDATED")
    T.truthy(find(page, "brawl").dim, "nothing known about it yet")
    P.event = { canQueue = true, name = "Comp Stomp", shortDescription = "Against bots.", minLevel = 20, groupsAllowed = true, brawlType = 1 }
    P.seen[41] = false
    LR.Event("PVP_BRAWL_INFO_UPDATED")
    d = find(page, "event")
    T.eq(d.name, "Comp Stomp"); T.eq(d.state, "New")
    has(hover(row(page, "event")), "Event: Comp Stomp")
    T.eq(P.seen[41], true, "seen on hover")
    pick(page, "event")
    click(page.card.go)
    T.eq(args("JoinBrawl")[1], true)
    P.event = false
    LR.Event("PVP_BRAWL_INFO_UPDATED")
    T.falsy(find(page, "event")); T.eq(page.pick.id, "random", "its pick goes with it")
    clean()
end)

T.test("lfg retail pvp: a new brawl is New until it is picked", function()
    local _, page, P = open("quick", { seen = { [40] = false, [41] = true } })
    T.eq(find(page, "brawl").state, "New")
    has(hover(row(page, "brawl")), "A new brawl is here.")
    T.eq(P.seen[40], false)
    pick(page, "brawl")
    T.eq(P.seen[40], true); T.eq(find(page, "brawl").state, nil)
    click(page.card.go)
    T.eq(args("JoinBrawl")[1], nil); T.eq(LR.Calls("JoinBrawl"), 1)
    clean()
end)

T.test("lfg retail pvp: joining a random mode is the game's own press, the picked one", function()
    local _, page = open("quick")
    press(page.card.go)
    T.eq(args("JoinBattlefield")[1], 32)
    pick(page, "epic")
    press(page.card.go)
    T.eq(args("JoinBattlefield")[1], 901, "not the one picked before")
    pick(page, "skirmish")
    hover(page.card.go)
    T.falsy(over(), "a skirmish needs no secure press")
    press(page.card.go)
    T.eq(LR.Calls("JoinSkirmish"), 1); T.eq(LR.Calls("JoinBattlefield"), 2)
    clean()
end)

T.test("lfg retail pvp: a second press is the game's Join alone", function()
    for id, frame in pairs({ quick = "HonorFrame", rated = "ConquestFrame" }) do
        local _, page = open(id)
        local f = _G[frame]
        local go = f.QueueButton or f.JoinButton
        local game = id == "quick" and f.BonusFrame.RandomBGButton or f.RatedSoloShuffle
        local picks, joins = 0, 0
        game:HookScript("OnClick", function() picks = picks + 1 end)
        go:SetScript("OnClick", function() joins = joins + 1 end)
        press(page.card.go)
        T.eq(picks, 1); T.eq(joins, 1)
        stub.SecureClick(over(), "LeftButton", false); LR.Settle()
        T.eq(picks, 1, "already picked"); T.eq(joins, 2, "still under the mouse")
        go:Disable()
        page.Refill()
        stub.SecureClick(over(), "LeftButton", false)
        T.eq(picks, 2, "the game's Join is off: picked again, which makes the game look again")
        clean()
    end
end)

T.test("lfg retail pvp: the pick changed under a still mouse joins the new one", function()
    local _, page = open("quick")
    hover(page.card.go)
    T.truthy(over())
    page.mine.modes = "epic"
    page.Refill()
    stub.SecureClick(over(), "LeftButton", false)
    T.eq(args("JoinBattlefield")[1], 901)
    page.mine.modes = "skirmish"
    page.Refill()
    T.falsy(over(), "and goes away when it isn't needed")
    clean()
end)

T.test("lfg retail pvp: one battleground, joined from the game's list or that list opened", function()
    local R, page, P = open("quick")
    click(page.views.pick)
    T.eq(names(page), "Battlegrounds 2 3", "no random ones, none you can't enter")
    T.eq(page.card.reason:GetText(), "Pick a battleground first.")
    pick(page, 3)
    T.eq(page.card.title:GetText(), "Arathi Basin"); T.eq(find(page, 3).state, nil)
    has(hover(row(page, 2)), "Two flags.")
    has(find(page, 2).sub, "10v10"); has(find(page, 2).sub, "Capture the Flag")
    -- The game's page shows its random list: only its own menu can switch it.
    T.eq(page.card.go.text:GetText(), "Open the game's list")
    HonorFrame.type = "specific"
    page.Refill()
    T.eq(page.card.go.text:GetText(), "Join Battle")
    press(page.card.go)
    T.eq(args("JoinBattlefield")[1], 3)
    pick(page, 2)
    press(page.card.go)
    T.eq(args("JoinBattlefield")[1], 2)
    -- A random one now would join the list's pick, so it isn't offered.
    click(page.views.modes)
    T.eq(page.card.go.text:GetText(), "Open the game's list")
    T.eq(LR.Calls("JoinBattlefield"), 2)
    press(page.card.go)
    T.falsy(R.frame:IsShown(), "Daylight UI's window steps aside")
    T.truthy(PVEFrame:IsShown()); T.truthy(PVPUIFrame:IsShown()); T.eq(PVPQueueFrame.selection, HonorFrame)
    T.truthy(PVEFrame:GetParent() == UIParent, "on the screen itself")
    LR.Escape()
    LR.Key("dungeons")
    T.truthy(R.frame:IsShown(), "and is back the next time")
    T.eq(P.form, "bonus")
    clean()
end)

T.test("lfg retail pvp: why Quick Match is off, in the game's order", function()
    local R, page, P = open("quick")
    local Q = LR.queue
    Q.plunder = true
    T.eq(why(page), "You're queued for Plunderstorm.")
    Q.plunder = false
    LR.state.listed = true
    T.eq(why(page), "You can't do that while listed.")
    LR.state.listed = false
    Q.members, Q.leader = { { "Ana", "MAGE" } }, false
    T.eq(why(page), "You are not the party leader")
    T.eq(page.card.go.text:GetText(), "Join as Group")
    Q.leader = true
    T.eq(why(page), "on")
    pick(page, "skirmish")
    Q.members = { { "A" }, { "B" }, { "C" }, { "D" } }
    T.eq(why(page), "2 too many for this arena.")
    P.skirmishMin = 2; Q.members = {}
    T.eq(why(page), "2 more needed for this arena.", "alone counts as nobody, as in the game")
    P.skirmishMin = 0
    T.eq(why(page), "on")
    pick(page, "brawl")
    Q.members, Q.cross = { { "Ana" } }, "yes"
    T.eq(why(page), "Not with the other faction.")
    Q.cross = nil
    P.brawl.groupsAllowed = false
    T.eq(why(page), "This brawl is for one.")
    P.brawl.groupsAllowed, P.brawl.brawlType, P.brawl.minItemLevel = true, 5, 695
    has(why(page), "Alt")
    P.gear = 600
    T.eq(why(page), "PvP item level 695 needed, you have 600.")
    T.eq(LR.Calls("JoinBrawl"), 0)
    clean()
end)

T.test("lfg retail pvp: with no reason to give, the button is off and can't be pressed", function()
    local _, page = open("quick", { random = { canQueue = false, bgID = 32 }, epic = { canQueue = false }, brawl = false })
    T.eq(page.pick.id, "skirmish", "the first one open")
    hover(page.card.go)
    clean()
end)

T.test("lfg retail pvp: conquest bar on the way, full, for the week, locked and between seasons", function()
    local _, page, P = open("quick")
    local b = page.conquest
    T.eq(b.label:GetText(), "Conquest this season"); T.eq(b.value:GetText(), "2,150 / 4,300")
    has(hover(b), "Earn conquest")
    P.conquest = { 4300, 9000 }
    LR.Event("CURRENCY_DISPLAY_UPDATE")
    T.eq(b.value:GetText(), "4,300 / 4,300"); has(hover(b), "all the conquest you can")
    P.weekly = true
    LR.Event("WEEKLY_REWARDS_UPDATE")
    T.eq(b.label:GetText(), "Conquest this week")
    P.season = 0
    LR.Event("WEEKLY_REWARDS_UPDATE")
    T.eq(b.value:GetText(), "4,300 / 4,300", "between seasons it still counts, as in the game")
    P.types = { false, false, false, false }
    RequestPVPOptionsEnabled(); LR.Settle()
    T.eq(b.value:GetText(), "No season yet"); has(hover(b), "No season is active.")
    LR.state.level = 80
    LR.Event("PLAYER_LEVEL_UP")
    T.eq(b.value:GetText(), "Available at level 90")
    P.conquest = { 0, 0 }
    LR.Event("CURRENCY_DISPLAY_UPDATE")
    T.falsy(b:IsShown(), "no cap, no bar")
    clean()
end)

T.test("lfg retail pvp: honor ring, its hover and its right click", function()
    local R, page, P = open("quick")
    local r = page.ring
    T.truthy(r.prize:IsShown()); T.eq(r.prize:GetAlpha(), 0.6, "three levels away")
    T.eq(r.num:GetText(), "87"); T.eq(r.name:GetText(), "Honor level 87"); T.eq(r.next:GetText(), "Next reward at 90")
    local tip = hover(r)
    has(tip, "Lifetime Honor"); has(tip, "5,200 / 8,800"); has(tip, "Title: Honored")
    local W, given = DaylightUI.Widgets, nil
    local menu = W.OpenMenu
    W.OpenMenu = function(_, _, _, _, fn) given = fn end
    r:GetScript("OnClick")(r, "RightButton")
    given()
    T.truthy(P.watching); T.eq(args("SetWatchedFactionByIndex")[1], 0); T.eq(LR.Calls("UpdateBarsShown"), 1)
    given()
    T.falsy(P.watching); T.eq(LR.Calls("SetWatchedFactionByIndex"), 1)
    W.OpenMenu = menu
    local most, set = 0, r.ring.Set
    r.ring.Set = function(v) most = math.max(most, v); set(v) end
    P.honor = { 87, 8000, 8800 }
    LR.Event("HONOR_XP_UPDATE")
    T.truthy(most > 0.9, "it fills"); most = 0
    P.honor = { 89, 0, 8800 }
    LR.Event("HONOR_LEVEL_UPDATE")
    T.eq(most, 0, "a new level starts empty, it doesn't run backwards"); T.eq(r.prize:GetAlpha(), 1, "the next level pays it")
    for _, id in ipairs({ "rated", "training" }) do
        click(R.rail.rows[id])
        T.eq(R.frame.pages[id].ring.num:GetText(), "89", "the game shows it on all three pages")
    end
    T.eq(r.num:GetText(), "89"); T.eq(r.ring.at, 0)
    clean()
end)

T.test("lfg retail pvp: roles are the PvP ones, kept apart from the dungeons'", function()
    local _, page, P = open("quick")
    local coin = page.card.roles.TANK.coin
    T.truthy(coin:IsShown(), "tanks are short"); T.truthy(coin.breath:IsPlaying(), "and you could be one")
    click(page.card.roles.TANK)
    T.eq(LR.Calls("SetPVPRoles"), 1)
    T.falsy(coin.breath:IsPlaying(), "ticked, it rests"); T.truthy(coin:IsShown())
    T.eq(LR.Calls("SetLFGRoles"), 0)
    T.truthy(P.roles[1] and P.roles[3]); T.falsy(P.roles[2])
    click(page.card.roles.HEALER)
    T.eq(LR.Calls("SetPVPRoles"), 1, "a role your class can't take")
    click(page.card.roles.TANK); click(page.card.roles.DAMAGER)
    T.eq(page.off, nil, "no role ticked doesn't stop the button, as in the game")
    clean()
end)

T.test("lfg retail pvp: five brackets with rating, tier and rank", function()
    local _, page = open("rated")
    T.eq(names(page), "Brackets shuffle blitz 2v2 3v3 rbg")
    local b = row(page, "shuffle")
    T.eq(b.state:GetText(), "1840"); T.eq(b.tier:GetText(), "Challenger")
    T.eq(row(page, "3v3").tier:GetText(), "Not played yet"); T.eq(row(page, "rbg").tier:GetText(), "You need 10 players")
    T.eq(page.pick.id, "shuffle")
    local text = card(page)
    has(text, "Mistweaver rank #312"); has(text, "THIS WEEK"); has(text, "Rounds won | 31 of 54"); has(text, "118 of 210")
    has(text, "Most played | Mistweaver"); has(text, "Conquest"); has(text, "25")
    pick(page, "2v2")
    has(card(page), "Games won | 4 of 6"); hasnt(card(page), "Most played"); hasnt(card(page), "rank #")
    local tip = hover(row(page, "shuffle"))
    has(tip, "Challenger = 1840"); has(tip, "Rounds won = 31"); has(tip, "Rounds played = 210"); has(tip, "Mistweaver (54)"); has(tip, "Six rounds.")
    clean()
end)

T.test("lfg retail pvp: a rated join is the game's own press for the picked bracket", function()
    local _, page = open("rated")
    press(page.card.go)
    T.eq(LR.Calls("JoinRatedSoloShuffle"), 1)
    pick(page, "blitz")
    press(page.card.go)
    T.eq(LR.Calls("JoinRatedBGBlitz"), 1)
    pick(page, "2v2")
    T.eq(why(page), "You need a group.")
    hover(page.card.go)
    T.falsy(over(), "off is off for the secure button too")
    LR.queue.members = { { "Ana" } }
    LR.Event("GROUP_ROSTER_UPDATE")
    press(page.card.go)
    T.eq(LR.Calls("JoinArena"), 1); T.eq(LR.Calls("JoinRatedSoloShuffle"), 1)
    clean()
end)

T.test("lfg retail pvp: why Rated is off, in the game's order", function()
    local _, page, P = open("rated")
    local Q = LR.queue
    P.gear = 600
    T.eq(why(page), "PvP item level 640 needed, you have 600.")
    P.gear = 700
    LR.state.listed = true
    T.eq(why(page), "on", "Solo Shuffle doesn't mind a listing")
    pick(page, "blitz")
    T.eq(why(page), "You can't do that while listed.")
    LR.state.listed = false
    Q.members, P.partyGear = { { "Ana" } }, { 500, "Ana" }
    has(why(page), "Ana")
    Q.leader, P.partyGear = false, { 690, "Ana" }
    T.eq(why(page), "Only the leader can queue.")
    pick(page, "3v3")
    T.eq(why(page), "Only the leader can queue.")
    Q.leader = true
    T.eq(why(page), "1 more needed for this arena.")
    Q.members = { { "A" }, { "B" }, { "C" } }
    T.eq(why(page), "1 too many for this arena.")
    Q.members = { { "A" }, { "B" } }
    T.eq(why(page), "on")
    P.offline = "party2"
    T.eq(why(page), "Someone is offline.")
    P.offline, P.levels = nil, { party1 = 85 }
    T.eq(why(page), "Everyone must be level 90.")
    P.levels, P.nospec = {}, true
    T.eq(why(page), "Pick a specialization.")
    P.nospec = nil
    pick(page, "rbg")
    T.eq(why(page), "7 more needed for a rated battleground.")
    Q.plunder = true
    T.eq(why(page), "You're queued for Plunderstorm.")
    clean()
end)

T.test("lfg retail pvp: one bracket closed, all closed, between seasons, before one", function()
    local _, page, P = open("rated")
    P.types = { true, false, true, true }
    RequestPVPOptionsEnabled(); LR.Settle()
    T.truthy(find(page, "2v2").dim); T.eq(row(page, "2v2").tier:GetText(), "Closed"); T.falsy(find(page, "shuffle").dim)
    P.types = { false, false, false, false }
    RequestPVPOptionsEnabled(); LR.Settle()
    T.truthy(page.moment:IsShown()); T.eq(page.moment.sub:GetText(), "Rated queues are disabled.")
    hover(page.card.go)
    T.falsy(over())
    P.season = 0
    LR.Event("PVP_RATED_STATS_UPDATE")
    T.eq(page.moment.sub:GetText(), "The season has not begun.")
    P.types = { true, true, true, true }
    RequestPVPOptionsEnabled(); LR.Settle()
    T.falsy(page.moment:IsShown(), "between seasons the brackets stay open")
    has(card(page), "LAST SEASON'S BEST"); hasnt(card(page), "Next rank")
    T.eq(page.off, nil)
    clean()
end)

T.test("lfg retail pvp: a new season says so once", function()
    local _, page, P = open("rated", { newSeason = 41 })
    T.truthy(page.moment:IsShown()); T.eq(page.moment.title:GetText(), "A new season!"); has(page.moment.sub:GetText(), "Fresh ratings.")
    T.falsy(page.table.view:IsShown())
    click(page.moment.close)
    T.eq(P.newSeason, 42)
    T.falsy(page.moment:IsShown()); T.truthy(page.table.view:IsShown())
    clean()
end)

T.test("lfg retail pvp: season reward with its goal, its item and Ctrl click", function()
    local _, page, P = open("rated")
    local text = card(page)
    has(text, "SEASON REWARD"); has(text, "Reins of the Vicious Wolf"); has(text, "Win 50 games in the 3v3 bracket"); has(text, "18 / 50")
    has(text, "SEASON BEST"); has(text, "Challenger"); has(text, "Next rank | Rival")
    has(hover(piece(page, "Next rank")), "713"); has(hover(piece(page, "Next rank")), "Reach Rival.")
    local got
    local old = _G.HandleModifiedItemClick
    _G.HandleModifiedItemClick = function(link) got = link return true end
    click(piece(page, "Reins of the Vicious Wolf"))
    _G.HandleModifiedItemClick = old
    has(got, "item:9003")
    P.achieved = { [100] = true, [101] = true }
    LR.Event("PVP_REWARDS_UPDATE")
    T.eq(DaylightUI.Lfg.Retail.Pvp.SeasonReward().id, 102, "the first step not done")
    P.achieved[102] = true
    LR.Event("PVP_REWARDS_UPDATE")
    has(card(page), "Goal completed"); hasnt(card(page), "18 / 50")
    P.reward = false
    LR.Event("PVP_REWARDS_UPDATE")
    hasnt(card(page), "SEASON REWARD")
    clean()
end)

T.test("lfg retail pvp: Shift click links your rating and doesn't pick", function()
    local _, page = open("rated")
    local got
    local old, insert = _G.IsModifiedClick, DaylightUI.InsertLink
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    DaylightUI.InsertLink = function(link) got = link return true end
    pick(page, "2v2")
    _G.IsModifiedClick, DaylightUI.InsertLink = old, insert
    has(got, "pvprating"); T.eq(page.pick.id, "shuffle")
    clean()
end)

T.test("lfg retail pvp: training grounds, random or one picked, off again on a second click", function()
    local _, page, P = open("training")
    T.eq(names(page), "Training Grounds against computer players trainbg trainarena")
    has(card(page), "150")
    click(page.card.go)
    T.eq(LR.Calls("JoinRandomTrainingGroundBG"), 1)
    pick(page, "trainarena"); click(page.card.go)
    T.eq(LR.Calls("JoinRandomTrainingGroundArena"), 1)
    click(page.views.pick)
    T.eq(names(page), "Training Grounds against computer players 5001 5002", "the ones open to you")
    T.eq(page.card.reason:GetText(), "Pick a battleground first.")
    pick(page, 5001)
    T.eq(row(page, 5001).state:GetText(), "Picked")
    click(page.card.go)
    T.eq(args("JoinTrainingGround")[1], 5001)
    pick(page, 5001)
    T.eq(page.pick, nil); T.eq(page.card.reason:GetText(), "Pick a battleground first.")
    click(page.views.modes)
    LR.queue.members, LR.queue.leader = { { "Ana" } }, false
    T.eq(why(page), "You are not the party leader")
    P.trainingOn = false
    T.eq(why(page), "Training Grounds are closed.")
    clean()
end)

T.test("lfg retail pvp: two queues at once with their clocks, one ready", function()
    local R, page, P = open("quick")
    P.queues = { { "queued", "Random Battleground", 125 }, { "queued", "Solo Shuffle", 61 } }
    LR.Event("UPDATE_BATTLEFIELD_STATUS")
    has(R.frame.sub:GetText(), "Queued for Random Battleground  ·  2:05"); has(R.frame.sub:GetText(), "Queued for Solo Shuffle  ·  1:01")
    T.truthy(R.Queue.ticker, "the clocks move"); T.truthy(page.hint:IsShown())
    T.eq(page.off, nil, "the button stays, as in the game")
    P.queues = { { "confirm", "Random Battleground", 0 }, { "queued", "Solo Shuffle", 61, true } }
    LR.Event("UPDATE_BATTLEFIELD_STATUS")
    hasnt(R.frame.sub:GetText(), "Queued for")
    P.queues = {}
    LR.Event("UPDATE_BATTLEFIELD_STATUS")
    R.Queue.Tick()
    T.falsy(R.Queue.ticker, "nothing left to count"); T.falsy(page.hint:IsShown())
    clean()
end)

T.test("lfg retail pvp: the rail shows the bonus and your best rating", function()
    local R = open("quick")
    has(R.rail.rows.quick.spec.value.text, "bonus"); T.eq(R.rail.rows.rated.spec.value.text, "1840")
    LR.pvp.spec = 0
    LR.Event("PVP_REWARDS_UPDATE")
    T.falsy(R.rail.rows.quick.spec.value, "no bonus you can take")
    clean()
end)

T.test("lfg retail pvp: the adventure guide lands on what it asked for", function()
    local R, page = open("quick")
    LR.Event("AJ_PVP_ACTION", 3)
    T.eq(page.view, "pick"); T.eq(page.pick.id, 3)
    LR.Event("AJ_PVP_SKIRMISH_ACTION")
    T.eq(page.view, "modes"); T.eq(page.pick.id, "skirmish")
    LR.Event("AJ_PVP_RBG_ACTION")
    T.eq(page.pick.id, "random")
    LR.Event("AJ_PVP_TRAINING_GROUNDS_ACTION")
    T.eq(R.frame.current, "training")
    clean()
end)

T.test("lfg retail pvp: closing the window takes the secure button with it", function()
    local R, page = open("quick")
    hover(page.card.go)
    T.truthy(over())
    R.Close(); LR.Settle()
    T.falsy(over())
    clean()
end)

T.test("lfg retail pvp: Forever has none of it", function()
    local DUI = stub.Load({})
    T.eq(DUI.Lfg and DUI.Lfg.Retail and DUI.Lfg.Retail.Pvp, nil)
end)
