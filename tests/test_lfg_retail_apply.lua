local stub = require("stub")
local LR = require("lfgretail")
local FW = require("lfgfind")

-- Retail's group finder: the card of a premade group and signing up to it.

local G = FW.G
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(8) end
local function find(page, id) for i, d in ipairs(page.table.rows) do if d.id == id then return d, i end end end
local function row(page, id) local _, i = find(page, id); return i and page.table:Row(i) end
local function has(text, want, why) T.truthy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function hasnt(text, want, why) T.falsy(string.find(text or "", want, 1, true), (why or "") .. ": no '" .. want .. "' in '" .. tostring(text) .. "'") end
local function card(page)
    local out = { page.card.title:GetText(), page.card.sub:GetText() }
    for _, b in ipairs(page.card.body.pieces) do
        for _, k in ipairs({ "text", "label", "value" }) do
            local fs = b[k]
            if type(fs) == "table" and fs.GetText and fs:IsShown() and fs:GetText() then out[#out + 1] = fs:GetText() end
        end
    end
    return table.concat(out, " | ")
end
local function open(groups, spec, pick, id)
    spec = spec or {}
    spec.groups = groups
    local DUI = stub.Load({ game = "retail", before = FW.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    click(R.rail.rows[id or "find:2"])
    local page = R.frame.pages.find
    page:SetSize(R.frame:GetWidth() - 212, R.frame:GetHeight() - 63)
    page.table:Layout()
    FW.Answer()
    if pick then click(row(page, pick)) end
    return R, page, DUI
end
local function reason(page) return page.card.reason:GetText() end

local FULL = { name = "+12 chill", comment = "bring flasks", requiredItemLevel = 280, requiredDungeonScore = 2000, voiceMode = 2, generalPlaystyle = 3,
    leaderOverallDungeonScore = 2684, newPlayerFriendly = true, autoAccept = true, numBNetFriends = 1, numGuildMates = 1,
    leaderDungeonScoreInfo = { { mapName = "Altar of Fangs", bestRunLevel = 11, bestLevelIncrement = 1 } }, leaderBestDungeonScoreInfo = { mapName = "Murder Row", bestRunLevel = 14, bestLevelIncrement = 1 },
    crossFactionListing = false,
    who = { { "TANK", "DRUID", "Guardian", true }, { "DAMAGER", "MAGE", "Frost" }, { "DAMAGER", "ROGUE", "Outlaw", false, true } } }

T.test("sign up: the card says everything the game's tooltip says, and so does the hover", function()
    local _, page = open({ G(1, FULL) }, { friends = { [1] = { { "Pat" }, {}, { "Guildy" } } } }, 1)
    local list = { "+12 chill", "Altar of Fangs (Mythic Keystone)", "bring flasks", "280+", "2000+", "Leader1", "2684", "+11", "Murder Row", "+14", "Discord",
        "Only for", "Alliance", "Pat", "Guildy", "Guardian", "Frost", "Outlaw", "Left a key", "wanted", "New player friendly" }
    local text = card(page)
    for _, w in ipairs(list) do has(text, w, "card") end
    row(page, 1):GetScript("OnEnter")(row(page, 1))
    local tip = LR.Tip()
    for _, w in ipairs(list) do has(tip, w, "hover") end
    clean()
end)

T.test("sign up: a raid's bosses, a PvP rating, a quest's words, the other faction", function()
    local R, page = open({ G(1, { act = 5, who = { { "TANK", "WARRIOR", "", true }, { "DAMAGER", "MAGE" } } }) }, { bosses = { [1] = { "Nek'zali", "Sentinels" } } }, 1, "find:3")
    has(card(page), "2 / 8"); has(card(page), "Nek'zali"); has(card(page), "Sentinels")
    T.truthy(page.card.art:IsShown(), "the raid's picture")
    FW.state.groups = { G(2, { act = 7, questID = 5, leaderFactionGroup = 0 }) }
    click(R.rail.rows["find:1"]); FW.Answer(); click(row(page, 2))
    has(card(page), "Slay ten boars 5"); has(card(page), "Leader2|r (Horde)")
    FW.state.groups = { G(3, { act = 9, requiredHonorLevel = 40, requiredPvpRating = 1600, requiredItemLevel = 250, leaderPvpRatingInfo = { { activityName = "2v2", rating = 1840, tier = 4 } } }) }
    click(R.rail.rows["find:pvp"]); FW.Answer(); click(row(page, 3))
    for _, w in ipairs({ "40+", "1600+", "PvP item level", "250+", "1840", "Rival" }) do has(card(page), w) end
    clean()
end)

T.test("sign up: only your spec's roles, a note, and the call the game makes", function()
    local _, page = open({ G(1, {}), G(2, {}), G(3, { act = 2 }) }, { can = { true, false, true } }, 1)
    local c = page.card
    T.truthy(c.roles.TANK:IsShown()); T.falsy(c.roles.HEALER:IsShown()); T.truthy(c.roles.DAMAGER:IsShown())
    T.eq(c.box.roles.DAMAGER.active, true); T.eq(FW.Note():GetParent(), LFGListApplicationDialog.Description)
    T.eq(LFGListApplicationDialog.Description:GetParent(), c.note)
    click(c.roles.TANK); LR.Event("LFG_ROLE_UPDATE")
    FW.Type("lust and brez", FW.Note())
    T.falsy(c.note.hint:IsShown()); T.eq(FW.state.noteSeen, "lust and brez", "the game's own script still runs")
    click(row(page, 2))
    T.eq(FW.Note():GetText(), "lust and brez", "another group of the same dungeon keeps it")
    click(c.go)
    local a = FW.Last("Apply")
    T.eq(a.args[1], 2); T.eq(a.args[2], true); T.eq(a.args[3], false); T.eq(a.args[4], true); T.eq(a.note, "lust and brez")
    click(row(page, 3))
    T.eq(FW.Note():GetText(), "", "another dungeon starts empty")
    T.truthy(c.note.hint:IsShown())
    clean()
end)

T.test("sign up: from the row at once, or the card says what is in the way", function()
    local _, page = open({ G(1, {}), G(2, {}) })
    T.truthy(page.panel:IsShown())
    click(row(page, 1).go)
    T.eq(FW.Last("Apply").args[1], 1); T.truthy(page.panel:IsShown(), "the filters stay")
    LR.queue.roles = { false, false, false, false }; LR.Event("LFG_ROLE_UPDATE")
    click(row(page, 2).go)
    T.eq(LR.Calls("Apply"), 1); T.truthy(page.card:IsShown()); T.eq(reason(page), LFG_LIST_MUST_SELECT_ROLE or "Pick a role.")
    click(page.card.roles.DAMAGER); LR.Event("LFG_ROLE_UPDATE")
    T.eq(reason(page), "")
    click(page.card.go)
    T.eq(FW.Last("Apply").args[1], 2)
    clean()
end)

T.test("sign up: every state in its own words, with its clock, on the row and the card", function()
    local _, page = open({ G(1, {}) }, nil, 1)
    local function now(want, ink)
        local s = row(page, 1).state
        has(s:GetText(), want)
    end
    FW.App(1, "none", "applied"); now("Signing up"); T.truthy(page.card.go.off); T.falsy(row(page, 1).stop:IsShown())
    FW.state.roleCheck = true; FW.Update(1); LR.Settle(3); now(LFG_LIST_ROLE_CHECK or "Role check")
    FW.state.roleCheck = nil
    T.falsy(page.card.note:IsVisible(), "no empty note box behind the roles")
    FW.App(1, "applied", nil, 252); now("4:12"); T.truthy(row(page, 1).stop:IsShown())
    has(page.card.go.text:GetText(), "4:12")
    FW.state.apps[1][3] = 251
    page.win.defs.find.Fill = page.win.defs.find.Fill
    DaylightUI.Lfg.Retail.Queue.Tick()
    now("4:11"); has(page.card.go.text:GetText(), "4:11", "the card counts too")
    FW.App(1, "invited", nil, 60); now(LFG_LIST_APP_INVITED or "Invited"); T.falsy(row(page, 1).stop:IsShown())
    for _, e in ipairs({ { "inviteaccepted", LFG_LIST_APP_INVITE_ACCEPTED or "Invite accepted" }, { "invitedeclined", LFG_LIST_APP_INVITE_DECLINED or "Invite declined" },
        { "timedout", LFG_LIST_APP_TIMED_OUT or "Timed out" }, { "failed", LFG_LIST_APP_CANCELLED or "Canceled" }, { "declined_full", LFG_LIST_APP_FULL or "Group is full" } }) do
        FW.App(1, e[1]); now(e[2]); T.truthy(page.card.go.off, e[1])
        T.falsy(row(page, 1).go:IsShown())
    end
    clean()
end)

T.test("sign up: taken back from the row and from the card, by the leader only", function()
    local R, page = open({ G(1, {}), G(2, {}) }, { apps = { [1] = { "applied", nil, 200 }, [2] = { "applied", nil, 100 } } }, 1)
    has(R.frame.sub:GetText(), "2 of 5 sign-ups out"); T.eq(R.rail.rows["find:2"].spec.value.text, "2")
    click(page.card.go)
    T.eq(FW.Last("Cancel").args[1], 1); has(R.frame.sub:GetText(), "1 of 5 sign-ups out")
    LR.queue.members, LR.queue.leader = { { name = "Pat", class = "MAGE" } }, false
    LR.Event("GROUP_ROSTER_UPDATE")
    T.falsy(row(page, 2).stop:IsEnabled())
    click(row(page, 2))
    T.eq(reason(page), "Only the leader can sign up."); T.truthy(page.card.go.off)
    LR.queue.leader = true
    LR.Event("PARTY_LEADER_CHANGED")
    click(row(page, 2).stop)
    T.eq(FW.Last("Cancel").args[1], 2)
    T.falsy(R.rail.rows["find:2"].spec.value)
    clean()
end)

T.test("sign up: what stops you, in the game's order", function()
    local _, page = open({ G(1, {}) }, nil, 1)
    local G, Q = FW.state, LR.queue
    local function why(want, event) LR.Event(event or "GROUP_ROSTER_UPDATE"); T.eq(reason(page), want); T.truthy(page.card.go.off) end
    G.can = { false, false, false }; why("Choose a spec first.", "PLAYER_SPECIALIZATION_CHANGED")
    Q.members = { { name = "A", class = "MAGE" }, { name = "B", class = "MAGE" }, { name = "C", class = "MAGE" }, { name = "D", class = "MAGE" }, { name = "E", class = "MAGE" } }
    why("Your group is too big.")
    for i = 11, 15 do G.apps[i] = { "applied", nil, 100 } end
    why("You have 5 sign-ups out.")
    G.applying = true; why("Already signing up.")
    Q.leader = false; why("Only the leader can sign up.", "PARTY_LEADER_CHANGED")
    G.battlefield = "queued"; why("Not in a battleground.", "UPDATE_BATTLEFIELD_STATUS")
    LR.state.listed = true; why("Not while listed.", "LFG_LIST_ACTIVE_ENTRY_UPDATE")
    LR.state.listed, G.battlefield, G.applying, G.apps, Q.leader, Q.members, G.can = false, nil, nil, {}, true, { { name = "A", class = "MAGE" } }, { true, false, true }
    G.offline = true; why("Someone is offline.", "UNIT_CONNECTION")
    G.offline = nil; LR.Event("UNIT_CONNECTION")
    T.eq(reason(page), ""); T.falsy(page.card.go.off)
    clean()
end)

T.test("sign up: queued for a dungeon you still can, and your ticks stay yours", function()
    local _, page = open({ G(1, {}) }, { queue = { queued = { [2747] = true } } }, 1)
    T.eq(reason(page), "")
    T.falsy(page.card.roles.TANK.off, "the queue doesn't freeze these")
    click(page.card.go)
    T.eq(FW.Last("Apply").args[1], 1)
    clean()
end)

T.test("sign up: nobody but a sign-up hears the leader's name, and Whisper says so", function()
    local _, page = open({ G(1, { leaderName = false }) }, nil, 1)
    T.truthy(page.card.side.off)
    FW.App(1, "applied", nil, 200)
    FW.Update(1, { leaderName = "Tarrowen" }); LR.Settle(3)
    T.falsy(page.card.side.off); has(card(page), "Tarrowen")
    clean()
end)

T.test("sign up: you left a key: the card warns before a key group", function()
    local _, page = open({ G(1, {}), G(2, { act = 3 }) }, nil, 1)
    T.falsy(page.card.warn:IsShown())
    FW.state.leaver = true
    click(row(page, 2)); T.falsy(page.card.warn:IsShown(), "not for a heroic")
    click(row(page, 1)); T.truthy(page.card.warn:IsShown())
    clean()
end)

T.test("sign up: the group goes away mid-note", function()
    local _, page = open({ G(1, {}), G(2, {}) }, nil, 1)
    FW.Type("I can he", FW.Note())
    FW.Update(1, { isDelisted = true }); LR.Settle(3)
    T.truthy(FW.Note():HasFocus(), "you can go on typing"); T.eq(FW.Note():GetText(), "I can he")
    T.truthy(page.card.go.off); has(reason(page), "no longer listed")
    -- Gone from the client altogether.
    table.remove(FW.state.groups, 1); FW.state.known = { FW.state.groups[1] }; FW.state.results = { 2 }
    LR.Event("LFG_LIST_UPDATE_SEARCH_RESULTS")
    T.eq(page.card.g.id, 1); T.truthy(page.card.go.off); T.eq(FW.Note():GetText(), "I can he")
    click(page.card.go)
    T.eq(LR.Calls("Apply"), 0)
    click(row(page, 2))
    T.eq(reason(page), ""); T.eq(FW.Note():GetText(), "I can he", "the note goes to the next one")
    clean()
end)

T.test("sign up: declined while the card is open", function()
    local _, page = open({ G(1, {}) }, { apps = { [1] = { "applied", nil, 90 } } }, 1)
    FW.App(1, "declined")
    T.truthy(page.card.go.off); T.eq(reason(page), LFG_LIST_APP_DECLINED or "Declined")
    T.eq(LFGListApplicationDialog.Description:GetParent(), LFGListApplicationDialog, "no note to a group that said no")
    clean()
end)

T.test("sign up: the clock comes through though the client leaves out what's before it", function()
    local _, _, DUI = open({ G(1, {}) }, { apps = { [1] = { "applied", nil, 125 } } })
    -- Often enough for LuaJIT to compile it: it then counts a list with gaps another way.
    local lost = 0
    for _ = 1, 1000 do if select(4, DUI.Lfg.Data.Ask("GetApplicationInfo", 1)) ~= 125 then lost = lost + 1 end end
    T.eq(lost, 0)
    clean()
end)

T.test("sign up: two invites and a queue, each row says its own state", function()
    local R, page = open({ G(1, {}), G(2, {}), G(3, {}), G(4, {}) }, { queue = { queued = { [2747] = true }, since = 100 },
        apps = { [1] = { "invited", nil, 60 }, [2] = { "invited", nil, 50 }, [3] = { "applied", nil, 125 } } })
    T.eq(row(page, 1).state:GetText(), LFG_LIST_APP_INVITED or "Invited"); T.eq(row(page, 2).state:GetText(), LFG_LIST_APP_INVITED or "Invited")
    has(row(page, 3).state:GetText(), "2:05"); T.truthy(row(page, 4).go:IsShown())
    has(R.frame.sub:GetText(), "Queued for"); has(R.frame.sub:GetText(), "3 of 5 sign-ups out")
    FW.App(1, "inviteaccepted")
    T.eq(row(page, 1).state:GetText(), LFG_LIST_APP_INVITE_ACCEPTED or "Invite accepted"); T.eq(row(page, 2).state:GetText(), LFG_LIST_APP_INVITED or "Invited")
    clean()
end)

T.test("sign up: the note box goes home on close, on another page and on a swap", function()
    local R, page = open({ G(1, {}) }, nil, 1)
    local d = LFGListApplicationDialog.Description
    T.eq(d:GetParent(), page.card.note); T.near(d.EditBox:GetWidth(), 224, 1)
    R.Close(); LR.Settle()
    T.eq(d:GetParent(), LFGListApplicationDialog); T.eq(d.EditBox:GetWidth(), 200); T.eq(d.edge:GetAlpha(), 1); T.eq(d.ScrollBar:GetAlpha(), 1)
    LR.Key("finder"); click(R.rail.rows["find:2"]); FW.Answer(); click(row(page, 1))
    T.eq(d:GetParent(), page.card.note)
    click(R.rail.rows.dungeons)
    T.eq(d:GetParent(), LFGListApplicationDialog); T.eq(FW.Box():GetParent(), LFGListFrame.SearchPanel)
    click(R.rail.rows["find:2"]); FW.Answer(); click(row(page, 1))
    R.swap.Use(false); LR.Settle()
    T.eq(d:GetParent(), LFGListApplicationDialog); T.eq(FW.Box():GetParent(), LFGListFrame.SearchPanel)
    clean()
end)

T.test("sign up: in a fight the card draws what the client hides and signs up", function()
    local _, page = open({ G(1, FULL), G(2, {}) })
    FW.BossFight(true)
    FW.Update(1); LR.Settle(3)
    click(row(page, 1))
    T.truthy(page.card:IsShown()); T.truthy(DaylightUI.IsSecret(page.card.title:GetText()))
    click(page.card.go)
    T.eq(FW.Last("Apply").args[1], 1)
    clean()
    FW.BossFight(false)
    FW.Update(1); LR.Settle(3)
    has(card(page), "+12 chill"); has(card(page), "bring flasks")
    clean()
end)
