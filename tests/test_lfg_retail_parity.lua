local stub = require("stub")
local LR = require("lfgretail")
local FW = require("lfgfind")

-- Retail's group finder against the game's own, detail by detail: what a line by line
-- comparison of the two turned up.

local G, A = FW.G, FW.A
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b, button) stub.Key(function() b:Click(button) end); LR.Settle(8) end
local function has(text, want, why) T.truthy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function hasnt(text, want, why) T.falsy(string.find(text or "", want, 1, true), (why or "") .. ": no '" .. want .. "' in '" .. tostring(text) .. "'") end
local function boot(spec)
    local DUI = stub.Load({ game = "retail", before = FW.world(spec or {}) })
    LR.Settle(3)
    LR.Key("dungeons")
    return DUI.Lfg.Retail, DUI
end
local function size(R, page)
    page:SetSize(R.frame:GetWidth() - 212, R.frame:GetHeight() - 63)
    if page.table then page.table:Layout() end
    return page
end
local function find(groups, spec, id)
    spec = spec or {}
    spec.groups = groups
    local R, DUI = boot(spec)
    click(R.rail.rows[id or "find:2"])
    local page = size(R, R.frame.pages.find)
    FW.Answer()
    return R, page, DUI
end
local function order(page) local out = {} for _, d in ipairs(page.table.rows) do out[#out + 1] = d.id end return table.concat(out, " ") end
local function row(page, id) for i, d in ipairs(page.table.rows) do if d.id == id then return page.table:Row(i), d end end end
local function hover(b) b:GetScript("OnEnter")(b); return LR.Tip() end
local function card(c)
    local out = { c.title:GetText(), c.sub:GetText() }
    for _, b in ipairs(c.body.pieces) do
        for _, k in ipairs({ "text", "label", "value" }) do
            local fs = b[k]
            if type(fs) == "table" and fs.GetText and fs:IsShown() and fs:GetText() then out[#out + 1] = tostring(fs:GetText()) end
        end
    end
    return table.concat(out, " | ")
end
local function mine(applicants, spec)
    spec = spec or {}
    spec.applicants, spec.listing, spec.leader = applicants, spec.listing or FW.Mine(), true
    local R, DUI = boot(spec)
    click(R.rail.rows.group)
    local page = size(R, R.frame.pages.group)
    page.mine:SetSize(page:GetWidth(), page:GetHeight())
    page.mine.table:Layout()
    return R, page.mine, DUI
end

-- Finding -----------------------------------------------------------------------------------

T.test("parity: the other faction and a key's pluses are said, though the game keeps both helpers to itself", function()
    local here = { mapName = "Altar of Fangs", bestRunLevel = 12, bestLevelIncrement = 2, finishedSuccess = true, mapScore = 300 }
    local R, page = find({ G(1, { leaderFactionGroup = 0, crossFactionListing = false, leaderOverallDungeonScore = 2000, leaderDungeonScoreInfo = { here } }) })
    click((row(page, 1)))
    local text = card(page.card)
    has(text, "(" .. (FACTION_HORDE or "Horde") .. ")"); has(text, "Only for"); has(text, "++12")
    here.bestLevelIncrement = 0; FW.Update(1); LR.Settle(5)
    hasnt(card(page.card), "+12", "out of time: no plus")
    clean()
end)

T.test("parity: someone who signed up shows their faction, their pluses, and the best run in its score's color", function()
    local run = { mapScore = 300, finishedSuccess = true, bestLevelIncrement = 3, bestRunLevel = 9, mapName = "Voidscar Arena" }
    local _, m = mine({ A(1, { { "Zul", "MAGE", 62, 270, "DAMAGER", "DAMAGER", { faction = 0, score = 2000, here = run, best = run } } }) })
    local text = card(m.card)
    has(text, FACTION_HORDE or "Horde"); has(text, "+++9"); has(text, "|cffff7f00Voidscar Arena", "by the score, not the level")
    clean()
end)

T.test("parity: rows keep their place when you pick one, tick a filter or someone joins; an answer sorts them", function()
    local R, page = find({ G(1, {}), G(2, {}), G(3, {}) })
    T.eq(order(page), "1 2 3")
    FW.App(1, "declined"); LR.Settle(5)
    T.eq(order(page), "1 2 3", "the one that turned you down stays put")
    click((row(page, 2))); T.eq(order(page), "1 2 3", "a pick")
    LR.Event("GROUP_ROSTER_UPDATE"); T.eq(order(page), "1 2 3", "a roster change")
    LR.Event("LFG_LIST_UPDATE_SEARCH_RESULTS"); T.eq(order(page), "2 3 1", "the game sorts here")
    clean()
end)

T.test("parity: with only your sign-up left, an empty or a failed search still says so", function()
    local R, page = find({ G(1, { missed = true }) }, { apps = { [1] = { "applied", nil, 200 } } })
    T.eq(order(page), "1"); T.truthy(page.note:IsShown()); T.eq(page.note.title:GetText(), "No groups yet")
    LR.Event("LFG_LIST_SEARCH_FAILED")
    T.truthy(page.note:IsShown()); T.eq(page.note.go.text:GetText(), "Try again (6)")
    clean()
end)

T.test("parity: turned down once, the other groups open up again at once", function()
    local groups, apps = {}, {}
    for i = 1, 6 do groups[i] = G(i, {}); if i < 6 then apps[i] = { "applied", nil, 200 } end end
    local R, page = find(groups, { apps = apps })
    click((row(page, 6)))
    has(page.card.reason:GetText(), "5"); T.near(row(page, 6).go:GetAlpha(), 0.5, 0.01)
    FW.App(1, "declined"); LR.Settle(8)
    T.eq(page.card.reason:GetText() or "", ""); T.near(row(page, 6).go:GetAlpha(), 1, 0.01)
    clean()
end)

T.test("parity: a hovered group's tooltip follows it, and a member can read why cancel is gray", function()
    local R, page = find({ G(1, {}) })
    local b = row(page, 1)
    hover(b)
    FW.Update(1, { isDelisted = true }); LR.Settle(5)
    has(LR.Tip(), "no longer listed")
    clean()
    R, page = find({ G(1, {}) }, { apps = { [1] = { "applied", nil, 200 } }, follower = true, members = 3 })
    b = row(page, 1)
    T.truthy(b.stop:IsShown()); T.truthy(b.stop:GetMotionScriptsWhileDisabled(), "a disabled X still answers the mouse")
    clean()
end)

T.test("parity: a guild mate inside lights the name, and a friend doesn't hide the guild mate", function()
    local R, page = find({ G(1, { numGuildMates = 1 }), G(2, { numGuildMates = 1, numBNetFriends = 1 }) })
    local r = row(page, 1).name:GetTextColor()
    T.near(r, BATTLENET_FONT_COLOR.r, 0.01)
    has(row(page, 2).sub:GetText(), "Friend in group"); has(row(page, 2).sub:GetText(), "Guild member in group")
    clean()
end)

T.test("parity: a raid half with nothing in it has no button", function()
    local R, page = find({}, nil, "find:3")
    local all = C_LFGList.GetAvailableActivities
    T.eq(#page.views, 2)
    C_LFGList.GetAvailableActivities = function(c, g, filter, text) if c == 3 and bit.band(filter or 0, 2) ~= 0 then return {} end return all(c, g, filter, text) end
    LR.Event("LFG_LIST_AVAILABILITY_UPDATE")
    T.eq(#page.views, 1); T.eq(page.views[1].name, "Current raids")
    clean()
end)

-- The server's list ------------------------------------------------------------------------------

T.test("parity: opening the window asks what can be listed; until the answer the pages say loading, then fill by themselves", function()
    local R = boot({ loading = true, key = 2 })
    T.truthy(LR.Calls("Request") > 0, "asked")
    R.ShowPage("group", true); LR.Settle(8)
    local page = size(R, R.frame.pages.group)
    T.eq(page.why:GetText(), LFG_LIST_LOADING or "Loading...")
    FW.state.loading = false
    LR.Event("LFG_LIST_AVAILABILITY_UPDATE")
    T.truthy(R.Post.view, "the form filled itself"); T.eq(R.Post.act, 2, "on your key")
    clean()
end)

T.test("parity: the pages of groups come with the server's list, and go without it", function()
    local R = boot({ loading = true, groups = { G(1, {}) } })
    T.falsy(R.rail.rows["find:2"] and R.rail.rows["find:2"]:IsShown(), "nothing to open yet")
    FW.state.loading = false
    LR.Event("LFG_LIST_AVAILABILITY_UPDATE")
    click(R.rail.rows["find:2"])
    local page = size(R, R.frame.pages.find)
    FW.Answer()
    T.eq(page.at.category, 2); T.eq(order(page), "1")
    FW.state.loading = true
    LR.Event("LFG_LIST_AVAILABILITY_UPDATE")
    T.eq(R.page, "dungeons", "a page that went leaves you on one that is there")
    clean()
end)

T.test("parity: a trial account reads why it can't look for groups", function()
    local R, page = find({}, { trial = true })
    T.truthy(page.note:IsShown()); has(page.note.text:GetText(), ERR_RESTRICTED_ACCOUNT_LFG_LIST_TRIAL or "trial"); T.truthy(page.refresh.off)
    clean()
end)

-- Your own group -----------------------------------------------------------------------------------

T.test("parity: the form keeps your pick when you look elsewhere; only starting anew picks your key again", function()
    local R = boot({ key = 2 })
    click(R.rail.rows["find:2"])
    local f = size(R, R.frame.pages.find)
    click(f.start)
    T.eq(R.Post.act, 2)
    stub.Key(function() R.Post.Select(1, true); R.Post.same = true end)
    click(R.rail.rows["find:2"]); click(R.rail.rows.group)
    T.eq(R.Post.act, 1, "still your pick"); T.truthy(R.Post.same, "and your ticks")
    click(R.rail.rows["find:2"]); click(f.start)
    T.eq(R.Post.act, 2, "started from the groups: your key")
    clean()
end)

T.test("parity: who left a key early is marked on your group's places too", function()
    local was = _G.UnitClass
    local _, m = mine({}, { leavers = 1, specRole = "DAMAGER" })
    _G.UnitClass = function() return "Mage", "MAGE", 8 end
    LR.Event("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    _G.UnitClass = was
    local marked = 0
    for _, s in ipairs(m.strip.places.spots) do if s:IsShown() and s.left:IsShown() then marked = marked + 1 end end
    T.eq(marked, 1)
    clean()
end)

T.test("parity: a sign-up's row doesn't move when your group changes, only when the list does", function()
    local R, m = mine({ A(1, { { "One", "MAGE", 62, 270, "DAMAGER", "DAMAGER" } }, { isNew = true }), A(2, { { "Two", "MAGE", 62, 270, "DAMAGER", "DAMAGER" } }, { isNew = true }) })
    T.eq(m.table.rows[1].id, 1)
    for _, a in ipairs(FW.state.applicants) do a.isNew = a.id == 1 end
    LR.Event("GROUP_ROSTER_UPDATE")
    T.eq(m.table.rows[1].id, 1, "still under the mouse")
    LR.Event("LFG_LIST_APPLICANT_LIST_UPDATED", false, false)
    T.eq(m.table.rows[1].id, 2)
    clean()
end)

T.test("parity: the eye calms on any page of groups, and one question about hidden words is enough", function()
    local R = mine({}, { censor = { "a", "b" } })
    click(R.rail.rows["find:2"])
    QueueStatusButton.EyeHighlightAnim:Play()
    FW.SignUp(A(5, { { "New", "MAGE", 62, 270, "DAMAGER", "DAMAGER" } }))
    T.falsy(QueueStatusButton.EyeHighlightAnim.playing, "you are looking at the finder")
    local was = _G.StaticPopup_Visible
    _G.StaticPopup_Visible = function(which) return which == "LFG_LIST_CREATE_CENSOR_WARNING" end
    R.Form.AskHidden(); T.falsy(DaylightUI.Widgets.Asking(), "the game's is still up")
    _G.StaticPopup_Visible = function() return nil end
    R.Form.AskHidden(); T.truthy(DaylightUI.Widgets.Asking())
    _G.StaticPopup_Visible = was
    clean()
end)

-- The queues -----------------------------------------------------------------------------------

local HEROIC, NORMAL = -189, -188
local function queue(spec, id)
    local DUI = stub.Load({ game = "retail", before = LR.world({ queue = spec }) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    if id then click(R.rail.rows[id]) end
    return R, R.frame.pages[id or "dungeons"], LR.queue
end
local function line(page, label) for _, b in ipairs(page.card.body.pieces) do if b.label and b.label:GetText() == label and b:IsShown() then return b end end end

T.test("parity: a heroic group wears the skull, and a dungeon far from your level its color", function()
    local _, page, Q = queue()
    Q.D[3102].rec, Q.D[3191].rec, Q.D[3191].scaling = 80, 80, true
    click(page.views.specific)
    T.truthy(row(page, HEROIC).skull:IsShown()); T.falsy(row(page, NORMAL).skull:IsShown())
    has(row(page, 3102).state:GetText(), "|cff808080", "far below you")
    hasnt(row(page, 3191).state:GetText(), "|c", "scaled to you"); hasnt(row(page, 3192).state:GetText(), "|c", "at your level")
    clean()
end)

T.test("parity: the gold says what it is, rewards take a right-click, and the sentence stands with them", function()
    local _, page, Q = queue()
    hover(line(page, "Gold")); has(LR.Tip(), LFG_TOOLTIP_MONEY_REWARD)
    has(card(page.card), LFD_RANDOM_REWARD_EXPLANATION2)
    Q.rewards[2747], Q.pays[2747] = nil, nil
    LR.Event("LFG_UPDATE_RANDOM_INFO")
    hasnt(card(page.card), LFD_RANDOM_REWARD_EXPLANATION2, "nothing to get, no sentence")
    T.eq(row(page, 2747).state:GetText() or "", "", "and nothing waits")
    Q.rewards[2747], Q.pays[2747] = { money = 5 }, { 1, false }
    LR.Event("LFG_UPDATE_RANDOM_INFO")
    has(row(page, 2747).state:GetText(), "Reward waiting")
    Q.pays[2747] = { 0, false }
    LR.Event("LFG_UPDATE_RANDOM_INFO")
    hasnt(row(page, 2747).state:GetText(), "Reward waiting", "no more runs pay")
    clean()
end)

T.test("parity: a holiday's own cooldown counts down under the button, with who else has to wait", function()
    local _, page = queue({ randoms = { 2747, 285 }, cooldown = GetTime() + 90, members = { { name = "Ann", class = "MAGE", cooldown = true } } })
    T.falsy(page.moment:IsShown())
    has(page.card.reason:GetText(), "90 sec"); has(page.card.reason:GetText(), "Ann")
    local later, was = GetTime() + 30, _G.GetTime
    _G.GetTime = function() return later end
    DaylightUI.Lfg.Retail.Queue.Tick()
    _G.GetTime = was
    has(page.card.reason:GetText(), "60 sec", "it ticks")
    clean()
end)

T.test("parity: your own wait is told even when someone else left early, and no sentence stands twice", function()
    local _, page = queue({ cooldown = GetTime() + 90, members = { { name = "Ann", class = "MAGE", deserter = true } } })
    T.eq(page.moment.title:GetText(), LFG_RANDOM_COOLDOWN_YOU); T.eq(page.moment.time:GetText(), "90 sec")
    T.truthy(page.moment.sub:IsShown())
    LFG_RANDOM_COOLDOWN_YOU = "You may queue for another in:"
    LR.Event("LFG_COOLDOWNS_UPDATED")
    T.falsy(page.moment.sub:IsShown(), "the game's sentence says it already")
    clean()
end)

T.test("parity: find more people goes away by itself once the group is full", function()
    local _, page, Q = queue({ backfill = { "Voidscar Arena", 3109 }, finder = 3109 })
    T.truthy(page.moment:IsShown())
    Q.backfill = nil
    LR.Event("GROUP_ROSTER_UPDATE")
    T.falsy(page.moment:IsShown())
    clean()
end)

T.test("parity: a role check and a group found still show your own ticks", function()
    local _, page, Q = queue({ ticked = { [3192] = true }, queued = { [3105] = true } })
    click(page.views.specific)
    local function on(id) return select(2, row(page, id)).on end
    T.truthy(on(3105)); T.falsy(on(3192))
    for _, phase in ipairs({ "rolecheck", "proposal" }) do
        Q.phase = phase
        LR.Event("LFG_UPDATE")
        T.truthy(on(3192), phase); T.falsy(on(3105), phase)
    end
    clean()
end)

T.test("parity: sent to a locked dungeon or wing, it is the one picked, and the button says why not", function()
    local R, page = queue()
    LR.Event("LFG_OPEN_FROM_GOSSIP", 2516)
    T.eq(page.pick, 2516); T.truthy(page.card.go.off); has(page.card.reason:GetText(), "Item level too low")
    click((row(page, 2746))); T.eq(page.pick, 2746, "a pick of yours takes over"); T.falsy(page.card.go.off)
    LR.queue.locks[3302] = { { 1, 4, 280, 250 } }
    LR.Event("AJ_RAID_ACTION", 3302)
    page = R.frame.pages.raidfinder
    T.eq(page.pick, 3302); T.truthy(page.card.go.off); has(page.card.reason:GetText(), "Item level too low")
    clean()
end)

T.test("parity: a role only some picks take is marked, and a role you can't take still says what it does", function()
    local locks = { [1] = { { reason_string = "Not there." } } }
    local _, page = queue({ ticked = { [3192] = true, [3109] = true }, roles = { false, false, false, true }, roleLocks = { [3109] = locks } })
    click(page.views.specific)
    T.truthy(page.card.roles.TANK.lock:IsShown(), "though it isn't ticked")
    T.near(page.card.roles.TANK.lock:GetVertexColor(), DaylightUI.Style.INK.WARN[1], 0.01)
    has(hover(page.card.roles.HEALER), ROLE_DESCRIPTION_HEALER)
    clean()
end)

T.test("parity: the bonus coin is gray while you are queued", function()
    local _, page, Q = queue({ short = { [2747] = { { tank = true, items = { { "Bag", 1, 1, "item", 9, 4 } } } } } })
    T.falsy(page.card.roles.TANK.coin.icon:IsDesaturated())
    Q.queued, Q.since = { [2747] = true }, 0
    LR.Event("LFG_UPDATE")
    T.truthy(page.card.roles.TANK.coin.icon:IsDesaturated())
    clean()
end)

T.test("parity: a random scenario that isn't yours is left out", function()
    local DUI = stub.Load({ game = "retail", before = LR.world({ scenarios = true, queue = { locks = { [901] = { { 1, 2 } } } } }) })
    LR.Settle(3); LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    click(R.rail.rows.scenarios)
    local page = R.frame.pages.scenarios
    T.truthy((row(page, 900))); T.falsy((row(page, 901)))
    clean()
end)

-- PvP, Mythic+ and the ways in --------------------------------------------------------------------

local function over() local b = _G.DaylightUILfgPress; return b and b:IsShown() and b or nil end
local function press(b)
    b.GetLeft, b.GetBottom = function() return 600 end, function() return 300 end
    b:GetScript("OnEnter")(b)
    local c = over()
    if c and c.row == b then stub.SecureClick(c, "LeftButton", false); LR.Settle(12) else click(b) end
end
local function pvp(id, state, spec)
    spec = spec or {}
    spec.pvp = state
    local DUI = stub.Load({ game = "retail", before = LR.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    press(R.rail.rows[id])
    return R, R.frame.pages[id], LR.pvp, DUI
end
local function sub(R) return R.frame.sub and R.frame.sub:GetText() or R.frame.header.sub:GetText() end

T.test("parity: the PvP pages name the season, between two of them as well", function()
    local R, _, P = pvp("rated")
    has(sub(R), "Midnight Season 2")
    P.season = 0
    LR.Event("ARENA_SEASON_WORLD_STATE")
    has(sub(R), "Off Season")
    click(R.rail.rows.dungeons)
    hasnt(sub(R), "Season")
    clean()
end)

T.test("parity: a new season's notice names it", function()
    local _, page = pvp("rated", { newSeason = 41 })
    T.truthy(page.moment:IsShown()); has(page.moment.sub:GetText(), "Midnight Season 2"); has(page.moment.sub:GetText(), "New rewards."); has(page.moment.sub:GetText(), "Season reward: ")
    clean()
end)

T.test("parity: the second steps of a tier take the color of the first", function()
    local R = pvp("rated")
    local function color(n) return table.concat(R.Pvp.Tier(n).color, " ") end
    T.eq(color(6), color(1)); T.eq(color(7), color(2)); T.eq(color(8), color(3))
    T.truthy(color(4) ~= color(3)); T.truthy(color(5) ~= color(4)); T.truthy(color(6) ~= color(5))
    clean()
end)

T.test("parity: a mode you picked stays picked when it closes, with the reason under Join", function()
    local _, page, P = pvp("quick")
    click((row(page, "brawl")))
    T.eq(page.pick.id, "brawl")
    P.brawl.canQueue = false
    LR.Event("PVP_BRAWL_INFO_UPDATED")
    T.eq(page.pick.id, "brawl"); T.truthy(page.card.go.off); T.truthy((page.card.reason:GetText() or "") ~= "")
    click((row(page, "random"))); click((row(page, "brawl")))
    T.eq(page.pick.id, "random", "a closed one can't be picked anew")
    clean()
end)

T.test("parity: Shift-click with no chat box open asks which channel your rating goes to", function()
    local _, page, _, DUI = pvp("rated")
    local mod, insert, shared = _G.IsModifiedClick, DUI.InsertLink, nil
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    DUI.InsertLink = function() return false end
    local share = DUI.Pad.Share
    DUI.Pad.Share = function(link, owner) shared = { link, owner } end
    click((row(page, page.list[1].id)))
    T.truthy(shared and shared[1] and shared[2], "the link, and where its menu goes")
    DUI.Pad.Share, DUI.InsertLink, _G.IsModifiedClick = share, insert, mod
    clean()
end)

T.test("parity: a battleground's link in chat picks it, though the page was never opened", function()
    local DUI = stub.Load({ game = "retail", before = LR.world({}) })
    LR.Settle(3)
    LR.game.Run(function() PVPUI_LoadUI() end)
    local id = LR.pvp.grounds[2].battlegroundID
    LR.Call("PVEFrame_ShowFrame", "PVPUIFrame", HonorFrame)
    HonorFrameSpecificList_FindAndSelectBattleground(id)
    LR.Settle()
    local page = DUI.Lfg.Retail.frame.pages.quick
    T.eq(DUI.Lfg.Retail.page, "quick"); T.eq(page.view, "pick"); T.eq(page.pick and page.pick.id, id)
    clean()
end)

T.test("parity: the minimap eye goes back to the PvP groups you signed up on", function()
    local R = find({ G(1, { act = 9 }) }, { apps = { [1] = { "applied", nil, 200 } } }, "find:pvp")
    click(R.rail.rows.dungeons)
    LR.Call("LFGListUtil_OpenBestWindow"); LR.Settle()
    T.eq(R.page, "find:pvp")
    FW.App(1, "cancelled")
    click(R.rail.rows.dungeons)
    LR.Call("LFGListUtil_OpenBestWindow"); LR.Settle()
    T.eq(R.page, "find:2", "nothing out there: the dungeon groups")
    clean()
end)

T.test("parity: the micro menu's button is down while the window is open", function()
    local DUI = stub.Load({ game = "retail", before = LR.world({}) })
    local b = CreateFrame("Button", nil, UIParent)
    b.Background, b.PushedBackground = b:CreateTexture(), b:CreateTexture()
    local state
    b.SetButtonState = function(_, s) state = s end
    _G.LFDMicroButton = b
    LR.Settle(3)
    LR.Key("dungeons")
    T.eq(state, "PUSHED"); T.truthy(b.PushedBackground:IsShown()); T.falsy(b.Background:IsShown())
    DUI.Lfg.Retail.Close(); LR.Settle(40)
    T.eq(state, "NORMAL"); T.falsy(b.PushedBackground:IsShown()); T.truthy(b.Background:IsShown())
    clean()
end)

T.test("parity: a next rank's gear line shows when a match there pays gear", function()
    local _, page = pvp("rated")
    local was = C_PvP.GetRewardItemLevelsByTierEnum
    C_PvP.GetRewardItemLevelsByTierEnum = function() return 700, 0 end
    local b
    for _, p in ipairs(page.card.body.pieces) do if p.label and p.label:GetText() == "Next rank" then b = p end end
    hover(b); has(LR.Tip(), string.sub(PVP_GEAR_REWARD_BY_NEXT_RANK, 1, 12))
    C_PvP.GetRewardItemLevelsByTierEnum = was
    clean()
end)

T.test("parity: late answers fill in by themselves: ranks' rewards, an item, the battleground list", function()
    local R = pvp("quick")
    local asked = 0
    _G.RequestRandomBattlegroundInstanceInfo = function() asked = asked + 1 end
    LR.Event("PVP_REWARDS_UPDATE"); LR.Event("PVP_WORLDSTATE_UPDATE")
    T.eq(asked, 2)
    click(R.rail.rows.dungeons)
    LR.Event("PVP_REWARDS_UPDATE")
    T.eq(asked, 2, "only while you look at it")
    click(R.rail.rows.rated)
    local fills, refill = 0, R.Refill
    R.Refill = function() fills = fills + 1; refill() end
    LR.Event("QUEST_LOG_UPDATE")
    T.eq(fills, 1)
    local quality = C_Item.GetItemQualityByID
    C_Item.GetItemQualityByID = function() return nil end
    LR.Event("QUEST_LOG_UPDATE")
    local waits
    for id = 1, 300000 do if R.Pvp.Awaits(id) then waits = id break end end
    T.truthy(waits, "an item the client had not loaded yet")
    C_Item.GetItemQualityByID = quality
    fills = 0
    LR.Event("ITEM_DATA_LOAD_RESULT", 299999, true)
    T.eq(fills, 0, "somebody else's item")
    LR.Event("ITEM_DATA_LOAD_RESULT", waits, true)
    T.eq(fills, 1)
    clean()
end)

T.test("parity: the vault's glow holds still under the mouse", function()
    local DUI = stub.Load({ game = "retail", before = LR.world({}) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    press(R.rail.rows.keys)
    local b, glow = R.frame.pages.keys.vault, nil
    local W, was = DUI.Widgets, DUI.Widgets.GlowAround
    W.GlowAround = function(_, on) glow = on end
    b.data = { state = "collect", done = 0, all = 3 }
    b.Glow(); T.eq(glow, true)
    b:GetScript("OnEnter")(b); T.eq(glow, false)
    b:GetScript("OnLeave")(b); T.eq(glow, true)
    W.GlowAround = was
    clean()
end)

T.test("parity: how hard a dungeon is, by its level", function()
    local DUI = stub.Load({ game = "retail", before = LR.world({}) })
    LR.Settle(3)
    local Hard, asked = DUI.Lfg.Retail.Queue.Hard, nil
    local old = _G.GetQuestDifficultyColor
    _G.GetQuestDifficultyColor = function(level) asked = level; return { r = 1, g = 0, b = 0 } end
    local d = { rec = 30, min = 30, max = 30, minLevel = 30, maxLevel = 30, timewalk = true }
    Hard(d); T.eq(asked, 30)
    Hard(d, true); T.eq(asked, UnitLevel("player"), "Timewalking inside a random")
    _G.GetQuestDifficultyColor = old
    clean()
end)

T.test("parity: a battleground out of sight in the game's list says where to pick it, then joins from here", function()
    local R, page = pvp("quick")
    click(page.views.pick)
    HonorFrame.type = "specific"
    local rows = HonorFrame.SpecificScrollBox.rows
    local id = page.list[#page.list].id
    click((row(page, id)))
    T.eq(page.pick.id, id)
    HonorFrame.SpecificScrollBox.rows = {}
    LR.Event("PVP_REWARDS_UPDATE")
    has(page.card.go.text:GetText(), "game's list")
    local note = ""
    for _, k in ipairs({ "reason", "note" }) do if page.card[k] then note = note .. (page.card[k]:GetText() or "") end end
    has(note, "further down")
    HonorFrame.SpecificScrollBox.selectionID = id
    LR.Event("PVP_REWARDS_UPDATE")
    T.falsy(page.gameList, "picked there: Join works from here")
    HonorFrame.SpecificScrollBox.rows = rows
    clean()
end)
