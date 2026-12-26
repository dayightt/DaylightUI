local stub = require("stub")
local LR = require("lfgretail")
local FW = require("lfgfind")

-- Retail's group finder: your listed group and the people who sign up for it.

local A = FW.A
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b, button) stub.Key(function() b:Click(button) end); LR.Settle(8) end
local function has(text, want, why) T.truthy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function hasnt(text, want, why) T.falsy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function open(applicants, spec, closed)
    spec = spec or {}
    spec.applicants = applicants or {}
    spec.listing = spec.listing or FW.Mine()
    if spec.leader == nil and not spec.assistant and not spec.follower then spec.leader = true end
    local DUI = stub.Load({ game = "retail", before = FW.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    local R = DUI.Lfg.Retail
    local page = R.frame.pages.group
    if not closed then click(R.rail.rows.group); page = R.frame.pages.group end
    if page then
        page:SetSize(R.frame:GetWidth() - 212, R.frame:GetHeight() - 63)
        page.mine:SetSize(page:GetWidth(), page:GetHeight())
        page.mine.table:Layout()
    end
    return R, page and page.mine, DUI
end
local function row(mine, id) for i, d in ipairs(mine.table.rows) do if d.id == id then return mine.table:Row(i), i end end end
local function ids(mine) local o = {} for i, d in ipairs(mine.table.rows) do o[i] = d.id end return table.concat(o, " ") end
local function card(mine)
    local out = { mine.card.title:GetText(), mine.card.sub:GetText() }
    for _, b in ipairs(mine.card.body.pieces) do
        for _, k in ipairs({ "text", "label", "value" }) do
            local fs = b[k]
            if type(fs) == "table" and fs.GetText and fs:IsShown() and fs:GetText() then out[#out + 1] = tostring(fs:GetText()) end
        end
    end
    return table.concat(out, " | ")
end
local function roles(m)
    local out = {}
    for k, r in ipairs(m.spots) do if r:IsShown() then out[#out + 1] = (m.roles[k] == m.who.role and "" or "-") .. m.roles[k] end end
    return table.concat(out, " ")
end
local function one(id, name, more, who) return A(id, { { name or "P" .. id, "ROGUE", 260, 270, "DAMAGER", "DAMAGER", who } }, more) end
local function menu(DUI)
    local out, by = {}, {}
    for i = 1, 10 do
        local r = DUI.Widgets.MenuRow(i)
        if r and r:IsShown() then out[#out + 1] = r.text:GetText(); by[r.text:GetText()] = r end
    end
    return table.concat(out, ","), by
end

T.test("my group: the listing, everyone on it and the card of the first, as in the mock-up", function()
    local R, mine = open(FW.Four())
    T.eq(mine.strip.title:GetText(), "Altar of Fangs +12")
    for _, w in ipairs({ "Mythic+", "Relaxed", "275+", "rating 2000+", "Discord" }) do has(mine.strip.sub:GetText(), w) end
    T.eq(ids(mine), "1 2 3"); has(mine.head:GetText(), "4", "people, not sign-ups")
    local b = row(mine, 1)
    local m = b.people[1]
    T.eq(m.name:GetText(), "Ilyndra"); has(m.sub:GetText(), "Preservation"); has(m.sub:GetText(), "Friend"); T.eq(m.ilvl:GetText(), "281", "rounded down"); T.eq(m.rating:GetText(), "2702")
    T.eq(roles(m), "HEALER -DAMAGER", "offered but not chosen is dim"); T.truthy(m.fresh:IsShown(), "New")
    T.eq(b.go.text:GetText(), "Invite"); T.truthy(b.no:IsShown())
    b = row(mine, 2)
    T.eq(#b.people, 2); T.eq(b.people[2].name:GetText(), "Korvane"); T.eq(b.go.text:GetText(), "Invite both"); T.eq(b:GetHeight(), 105, "one block")
    b = row(mine, 3)
    T.eq(b.state:GetText(), "Invited"); T.falsy(b.go:IsShown()); T.falsy(b.no:IsShown(), "an invite can't be taken back"); T.falsy(b.stop:IsShown())
    for _, w in ipairs({ "Ilyndra", "Level 90 Preservation Evoker", '"I know the skips."', "281", "2702", "+13 in time", "+14", "Voidscar Arena", "Friend" }) do has(card(mine), w, "card") end
    T.eq(R.rail.rows.group.spec.value.text, "3 new"); has(R.frame.sub and R.frame.sub:GetText() or R.frame.header.sub:GetText(), "4 signed up")
    clean()
end)

T.test("my group: leader, assistant and member each see what the game shows them", function()
    local _, mine = open({ one(1) })
    for _, r in ipairs({ mine.strip.change, mine.strip.delist, mine.browse, mine.auto, mine.head, (row(mine, 1)) }) do T.truthy(r:IsShown()) end
    T.falsy(mine.auto.off)
    _, mine = open({ one(1) }, { assistant = true, follower = true, members = 8, raid = true })
    T.falsy(mine.strip.change:IsShown()); T.falsy(mine.strip.delist:IsShown()); T.falsy(mine.browse:IsShown())
    T.truthy(mine.auto:IsShown()); T.eq(mine.auto.off, true); T.truthy(row(mine, 1).go:IsShown(), "an assistant answers too")
    local R
    R, mine = open({ one(1) }, { follower = true, members = 3 })
    T.falsy(mine.auto:IsShown(), "a member only sees the switch while it is on"); T.eq(#mine.table.rows, 0); T.falsy(mine.head:IsShown())
    has(mine.note:GetText(), "forming"); T.eq(R.rail.rows.group.spec.value, nil); T.falsy(mine.card.go:IsShown())
    FW.state.listing.autoAccept = true; LR.Event("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    T.truthy(mine.auto:IsShown()); T.eq(mine.auto.off, true); T.eq(mine.auto.on, true)
    _, mine = open({}, { canAuto = false }); T.falsy(mine.auto:IsShown()); has(mine.note:GetText(), "Nobody")
    clean()
end)

T.test("my group: leadership arrives in a fight, with everything hidden", function()
    local _, mine = open({ one(1), one(2) }, { follower = true, members = 3, chat = true })
    T.eq(#mine.table.rows, 0)
    stub.WrapSecrets(); FW.BossFight(true); stub.EnterCombat()
    FW.state.follower, FW.state.leader = false, true
    LR.Event("PARTY_LEADER_CHANGED"); LR.Event("GROUP_ROSTER_UPDATE")
    T.eq(#mine.table.rows, 2, "the sign-ups are there at once"); T.truthy(mine.strip.delist:IsShown()); T.truthy(row(mine, 1).go:IsShown())
    click(row(mine, 1).go); T.eq(LR.Calls("InviteApplicant"), 1)
    T.eq(row(mine, 1).state:GetText(), "Invite sent", "what became of it is hidden"); click(row(mine, 1)); clean()
    FW.state.chat = nil; FW.BossFight(false); stub.LeaveCombat(); LR.Event("LFG_LIST_APPLICANT_UPDATED", 1)
    T.eq(row(mine, 1).state:GetText(), "Invited")
    clean()
end)

T.test("my group: the note stays readable on the card while the game hides it", function()
    local _, mine = open({ one(1, "Ann", { comment = "my note" }) }, { chat = true })
    clean()
    local seen
    for _, b in ipairs(mine.card.body.pieces) do if b.text and DaylightUI.IsSecret(b.text:GetText()) then seen = true end end
    T.truthy(seen, "drawn as it is, never read")
    local m = row(mine, 1).people[1]
    m:GetScript("OnEnter")(m); clean()
end)

T.test("applicants: a block keeps together and says why it can't be invited", function()
    local four = {}
    for i = 1, 4 do four[i] = { "Q" .. i, "MAGE", nil, 270, "DAMAGER", "DAMAGER" } end
    local _, mine = open({ A(1, four), A(2, { four[1], four[2] }), one(3) }, { members = 2 })
    local b = row(mine, 1)
    T.eq(#b.people, 4); T.eq(b.go.text:GetText(), "Invite all 4"); T.eq(b.go.off, true, "2 + 4 is too many")
    b.go:GetScript("OnEnter")(b.go); has(LR.Tip(), "doesn't have room")
    stub.Key(function() DaylightUI.Lfg.Retail.Applicants.Invite(1) end); T.eq(LR.Calls("InviteApplicant"), 0)
    T.falsy(row(mine, 2).go.off); T.falsy(row(mine, 3).go.off)
    click(row(mine, 2).go)
    T.eq(row(mine, 2).state:GetText(), "Invited"); T.falsy(row(mine, 3).go.off, "2 + 2 invited + 1 is five")
    FW.SignUp(A(4, { four[3], four[4] }))
    T.eq(row(mine, 4).go.off, true); row(mine, 4).go:GetScript("OnEnter")(row(mine, 4).go); has(LR.Tip(), "already invited")
    FW.Became(2, "invitedeclined")
    T.falsy(row(mine, 4).go.off, "room again without the list being sorted anew")
    LR.state.members = 4; LR.Event("GROUP_ROSTER_UPDATE"); T.eq(row(mine, 4).go.off, true, "someone joined"); T.falsy(row(mine, 3).go.off)
    clean()
end)

T.test("applicants: the game's order, and a new one never moves the others", function()
    local R, mine = open({ one(1, nil, { order = 5 }), one(2, nil, { order = 3 }) })
    T.eq(ids(mine), "2 1"); T.eq(mine.card.a.id, 2, "the first is picked")
    click(row(mine, 1).people[1]); T.falsy(row(mine, 1).people[1].fresh:IsShown(), "looked at: not new any more")
    FW.SignUp(one(7, nil, { order = 1, isNew = true }))
    T.eq(ids(mine), "2 1 7", "new ones last"); T.eq(mine.card.a.id, 1, "your pick stays"); T.truthy(row(mine, 7).people[1].fresh:IsShown())
    FW.Became(1, "applied", { order = 0 }); T.eq(ids(mine), "2 1 7", "one row's news doesn't sort the list")
    T.eq(R.rail.rows.group.spec.value.text, "2 new")
    click(R.rail.rows["find:2"]); T.eq(R.rail.rows.group.spec.value, nil, "seen")
    FW.SignUp(one(8)); T.eq(R.rail.rows.group.spec.value.text, "1 new", "counted on another page")
    clean()
end)

T.test("applicants: the picked one leaves: nobody else is put under your mouse", function()
    local _, mine = open({ one(1), one(2) })
    T.eq(mine.card.a.id, 1); FW.Gone(1)
    T.eq(mine.card.a, nil); T.falsy(mine.card.go:IsShown()); has(card(mine), "Click someone")
    FW.Gone(2); FW.SignUp(one(3)); T.eq(mine.card.a.id, 3, "into an empty list it is safe")
    clean()
end)

T.test("applicants: every state the game has, and taking a finished one off", function()
    local _, mine = open({ one(1), one(2) })
    local b = row(mine, 1)
    for status, want in pairs({ inviteaccepted = "Invite accepted", invitedeclined = "Invite declined", declined = "Declined", declined_full = "Declined", declined_delisted = "Declined",
        timedout = "Timed out", cancelled = "Canceled", failed = "Canceled" }) do
        FW.Became(1, status)
        T.eq(b.state:GetText(), want, status); T.truthy(b.stop:IsShown(), status); T.falsy(b.go:IsShown()); T.eq(b.people[1].ilvl:GetText(), ""); T.eq(roles(b.people[1]), "", "no roles")
        T.falsy(mine.card.go:IsShown()); has(mine.card.reason:GetText(), want)
    end
    click(b.stop); T.eq(FW.Last("RemoveApplicant").args[1], 1); T.eq(LR.Calls("DeclineApplicant"), 0); T.eq(ids(mine), "2")
    FW.Became(2, "applied", { pending = "invited" }); T.eq(row(mine, 2).state:GetText(), "Waiting..."); T.falsy(row(mine, 2).go:IsShown())
    FW.Became(2, "applied"); FW.state.applicants[1].pending = nil; FW.Became(2, "applied")
    click(row(mine, 2).no); T.eq(FW.Last("DeclineApplicant").args[1], 2); T.eq(row(mine, 2).state:GetText(), "Declined")
    clean()
end)

T.test("applicants: a dim role is a click away, until they are invited", function()
    local _, mine = open({ FW.Four()[1] })
    local m = row(mine, 1).people[1]
    m.spots[2]:GetScript("OnEnter")(m.spots[2]); has(LR.Tip(), "Click")
    click(m.spots[1]); T.eq(LR.Calls("SetApplicantMemberRole"), 0, "already that")
    click(m.spots[2]); local c = FW.Last("SetApplicantMemberRole").args; T.eq(c[1], 1); T.eq(c[2], 1); T.eq(c[3], "DAMAGER"); T.eq(roles(m), "-HEALER DAMAGER")
    click(row(mine, 1).go); click(m.spots[1]); T.eq(LR.Calls("SetApplicantMemberRole"), 1, "locked once invited")
    clean()
end)

T.test("applicants: a sixth asks to make it a raid, and only then", function()
    local W
    local _, mine = open({ one(1), one(2) }, { listing = FW.Mine({ activityIDs = { 5 }, name = "Heroic" }), members = 5 })
    W = DaylightUI.Widgets
    click(row(mine, 1).go); T.eq(W.Asking().key, "lfg:raid"); T.eq(LR.Calls("InviteApplicant"), 0)
    stub.Key(function() W.Answer(false) end); LR.Settle(8); T.eq(LR.Calls("Raid"), 0); T.eq(LR.Calls("InviteApplicant"), 0)
    click(row(mine, 1).go); FW.Became(1, "cancelled"); T.eq(W.Asking(), nil, "they left: nothing to ask"); 
    click(row(mine, 2).go); stub.Key(function() W.Answer(true) end); LR.Settle(8)
    T.eq(LR.Calls("Raid"), 1); T.eq(FW.Last("InviteApplicant").args[1], 2)
    FW.SignUp(one(3)); click(row(mine, 3).go); T.eq(W.Asking(), nil, "a raid already"); T.eq(LR.Calls("InviteApplicant"), 2)
    clean()
end)

T.test("my group: invite everyone: the whole listing goes back with it", function()
    local _, mine = open({}, { listing = FW.Mine({ questID = nil, privateGroup = true, comment = "words", isCrossFactionListing = false }) })
    click(mine.auto)
    local d = FW.Last("Update").args[1]
    T.eq(d.isAutoAccept, true); T.eq(d.requiredItemLevel, 275); T.eq(d.requiredDungeonScore, 2000); T.eq(d.isPrivateGroup, true); T.eq(d.isCrossFactionListing, false)
    T.eq(d.generalPlaystyle, 2); T.eq(d.voiceMode, 2); T.eq(FW.state.sent.name, "Altar of Fangs +12"); T.eq(FW.state.sent.comment, "words")
    T.eq(mine.auto.on, true); click(mine.auto); T.eq(FW.Last("Update").args[1].isAutoAccept, false)
    clean()
end)

T.test("my group: browse other groups and come back, and delist", function()
    local R, mine = open({ one(1) }, { listing = FW.Mine({ activityIDs = { 5 }, name = "Heroic" }) })
    click(mine.browse)
    T.eq(R.page, "find:3"); T.eq(LR.Calls("Search"), 1, "searched at once"); T.eq(FW.Last("Search").args[1], 3); T.eq(R.frame.pages.find.at.name, "Current raids")
    FW.Answer(); click(R.frame.pages.find.start); T.eq(R.page, "group"); T.truthy(mine:IsShown())
    click(mine.strip.delist); T.eq(LR.Calls("Remove"), 1); T.falsy(mine:IsShown()); T.truthy(R.frame.pages.group.form:IsShown(), "the form again")
    T.eq(R.rail.rows.group.spec.value, nil)
    clean()
end)

T.test("applicants: the menu whispers, reports and ignores", function()
    local _, mine, DUI = open({ one(1, "Ann-Realm"), A(2, { { false, "MAGE", nil, 250, "DAMAGER", "DAMAGER" } }) })
    local told
    DUI.Lfg.Data.Whisper = function(name) told = name end
    click(row(mine, 1).people[1], "RightButton")
    local words, by = menu(DUI)
    T.eq(words, "ANN-REALM,Whisper,Report player,Ignore")
    click(by["Whisper"]); T.eq(told, "Ann-Realm")
    click(mine.card.more); _, by = menu(DUI); click(by["Report player"]); T.eq(FW.Last("ReportApplicant").args[2], "Ann-Realm")
    click(mine.card.more); _, by = menu(DUI); click(by["Ignore"]); T.eq(FW.Last("Ignore").args[1], "Ann-Realm"); T.eq(FW.Last("DeclineApplicant").args[1], 1)
    click(row(mine, 2).people[1]); T.eq(mine.card.whisper.off, true, "no name yet")
    click(mine.card.more); _, by = menu(DUI); click(by["Ignore"]); T.eq(LR.Calls("Ignore"), 1); DUI.Widgets.CloseMenu(); LR.Settle(8)
    FW.Became(2, nil, { who = { { "Bob", "MAGE", nil, 250, "DAMAGER", "DAMAGER" } } })
    T.eq(row(mine, 2).people[1].name:GetText(), "Bob", "the name came"); T.falsy(mine.card.whisper.off); has(card(mine), "Bob")
    clean()
end)

T.test("applicants: what the hover says, for keys and for rated PvP, and it follows the row", function()
    local _, mine = open({ one(1, "Ann", { comment = "hello" }, { leaver = true, relation = "guild", faction = 0, stats = { [23689] = 1, [23686] = 1, [23684] = 1 } }) })
    local m = row(mine, 1).people[1]
    m.IsMouseOver = function() return true end
    m:GetScript("OnEnter")(m)
    local tip = LR.Tip()
    for _, w in ipairs({ "Ann", "Level 90 Outlaw Rogue", "Horde", "hello", "270", "Guild member", "Left a key early", "Proving", "Damage: Gold", "Tank: Bronze", "None" }) do has(tip, w, "hover") end
    hasnt(tip, "Silver", "only the best medal")
    FW.Became(1, "applied", { who = { { "Annie", "ROGUE", 260, 275, "DAMAGER", "DAMAGER" } } }); has(LR.Tip(), "Annie", "drawn again under the mouse")
    _, mine = open({ one(1, "Ann", nil, { honor = 44, pvpIlvl = 288.9, pvp = { activityName = "2v2 Arena", rating = 1850, tier = 4 } }) }, { listing = FW.Mine({ activityIDs = { 9 }, requiredDungeonScore = 0, requiredPvpRating = 1500 }) })
    m = row(mine, 1).people[1]
    T.eq(m.ilvl:GetText(), "288", "the PvP one"); T.eq(m.rating:GetText(), "1850")
    m:GetScript("OnEnter")(m); for _, w in ipairs({ "44", "2v2 Arena", "1850", "Rival" }) do has(LR.Tip(), w) end
    hasnt(LR.Tip(), "Best run"); has(mine.strip.sub:GetText(), "PvP rating 1500+")
    _, mine = open({ one(1) }, { listing = FW.Mine({ activityIDs = { 3 } }) }); T.eq(row(mine, 1).people[1].rating:GetText(), "", "no rating outside those")
    clean()
end)

T.test("my group: the minimap eye rests while you look, and lights again after", function()
    local anim
    local R = open({}, {}, true)
    anim = QueueStatusButton.EyeHighlightAnim
    FW.SignUp(one(1)); T.truthy(anim.playing, "the game's"); T.eq(R.rail.rows.group.spec.value.text, "1 new")
    click(R.rail.rows.group); T.falsy(anim.playing, "seen")
    FW.SignUp(one(2)); T.falsy(anim.playing, "you're looking at them")
    LR.Escape(); LR.Settle(10); FW.SignUp(one(3)); T.truthy(anim.playing)
    R = open({}, { assistant = true, follower = true, members = 7, raid = true }, true)
    anim = QueueStatusButton.EyeHighlightAnim
    FW.SignUp(one(1)); click(R.rail.rows.group); T.falsy(anim.playing); LR.Escape(); LR.Settle(10)
    FW.SignUp(one(2)); T.truthy(anim.playing, "an assistant hears of the next one too")
    clean()
end)

T.test("my group: a name the game hid can be shown again", function()
    local _, mine = open({}, { listing = FW.Mine({ censored = true, name = "bad" }) })
    hasnt(mine.strip.title:GetText(), "bad"); T.truthy(mine.strip.show:IsShown()); has(mine.strip.sub:GetText(), "Others see it without")
    click(mine.strip.show); T.eq(mine.strip.title:GetText(), "bad"); T.falsy(mine.strip.show:IsShown())
    clean()
end)

T.test("my group: the strip says the rest on hover, with who left a key early", function()
    local _, mine = open({}, { leavers = 1, listing = FW.Mine({ comment = "bring food", privateGroup = true }) })
    mine.strip:GetScript("OnEnter")(mine.strip)
    for _, w in ipairs({ "Altar of Fangs +12", "bring food", "275+", "Friends and guild only", "Members", "left a key" }) do has(LR.Tip(), w) end
    clean()
end)

T.test("applicants: forty sign-ups: only what is in view is drawn, scroll stays", function()
    local list = {}
    for i = 1, 40 do list[i] = one(i) end
    local _, mine = open(list)
    T.eq(#mine.table.rows, 40); T.truthy(mine.table:Made("people1") < 20, tostring(mine.table:Made("people1")))
    mine.table:Scroll(400); FW.SignUp(one(41)); T.eq(mine.table.at, 400); T.eq(#mine.table.rows, 41)
    FW.Became(30, "cancelled"); T.eq(mine.table.at, 400)
    clean()
end)

T.test("my group: a new listing starts with nobody seen or kept", function()
    local R, mine = open({ one(1) })
    click(row(mine, 1).people[1]); click(mine.strip.delist)
    FW.state.applicants = { one(1, "Other") }; FW.state.sent = FW.Mine(); FW.Listed()
    T.truthy(mine:IsShown()); T.eq(row(mine, 1).people[1].name:GetText(), "Other"); T.truthy(row(mine, 1).people[1].fresh:IsShown(), "the number is used again: new all the same")
    clean()
end)

T.test("applicants: a button turned on and off in one moment doesn't stay lit", function()
    local _, _, DUI = open({})
    local b = DUI.Widgets.Button(UIParent, "x")
    b:SetSize(80, 24)
    b.SetActive(true); b.SetActive(false)
    LR.Settle(20)
    T.eq(b.trace.p, 0)
    clean()
end)

T.test("my group: the listing's own words hidden in a fight are never read", function()
    local _, mine = open({ one(1) }, { listing = FW.Mine({ comment = "bring food" }) })
    stub.WrapSecrets()
    FW.state.chat = true
    FW.BossFight(true)
    LR.Event("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    T.truthy(mine:IsShown())
    mine.strip:GetScript("OnEnter")(mine.strip)
    clean()
    click(mine.auto)
    clean()
end)
