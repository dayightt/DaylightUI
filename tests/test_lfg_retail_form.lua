local stub = require("stub")
local LR = require("lfgretail")
local FW = require("lfgfind")

-- Retail's group finder: listing a group of your own.

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function click(b) stub.Key(function() b:Click() end); LR.Settle(8) end
local function has(text, want, why) T.truthy(string.find(text or "", want, 1, true), (why or "") .. ": '" .. want .. "' in '" .. tostring(text) .. "'") end
local function boot(spec)
    local DUI = stub.Load({ game = "retail", before = FW.world(spec) })
    LR.Settle(3)
    LR.Key("dungeons")
    return DUI.Lfg.Retail, DUI
end
-- From a page of groups, through "Start your own group".
local function open(spec, id)
    local R, DUI = boot(spec)
    click(R.rail.rows[id or "find:2"])
    local find = R.frame.pages.find
    find:SetSize(R.frame:GetWidth() - 212, R.frame:GetHeight() - 63)
    click(find.start)
    local page = R.frame.pages.group
    page:SetSize(R.frame:GetWidth() - 212, R.frame:GetHeight() - 63)
    return R, page, DUI
end
-- A menu: its rows' words, and a click on one of them.
local function menu(DUI, b)
    click(b)
    local out = {}
    for i = 1, 30 do
        local r = DUI.Widgets.MenuRow(i)
        if r and r:IsShown() then out[#out + 1] = r end
    end
    return out
end
local function choose(DUI, b, word)
    for _, r in ipairs(menu(DUI, b)) do
        if r.text:GetText() == word then return click(r) end
    end
    error("no '" .. word .. "' in the menu", 2)
end
local function words(DUI, b)
    local out = {}
    for _, r in ipairs(menu(DUI, b)) do out[#out + 1] = r.text:GetText() end
    DUI.Widgets.CloseMenu(); LR.Settle(8)
    return table.concat(out, ",")
end
local function type_(box, text)
    stub.Key(function() box:SetFocus(); box:SetText(text); box:GetScript("OnTextChanged")(box, true) end)
    LR.Settle(3)
end
local function card(page)
    local out = { page.card.title:GetText(), page.card.sub:GetText() }
    for _, b in ipairs(page.card.body.pieces) do
        for _, k in ipairs({ "text", "label", "value", "name", "sub" }) do
            local fs = b[k]
            if type(fs) == "table" and fs.GetText and fs:IsShown() and fs:GetText() then out[#out + 1] = fs:GetText() end
        end
    end
    return table.concat(out, " | ")
end
-- Your group is listed: the people who sign up are there in place of the form.
local function mine(page) return page.mine:IsShown() and not page.form:IsShown() end
local function why(page) return page.why:GetText() end
local function ready(page) return page.go.off ~= true end
local function shownFields(R) return table.concat(R.Post.Fields(), " ") end

T.test("form: your key's dungeon is picked and named, and the game gets everything you filled in", function()
    local R, page, DUI = open({ key = 2, specRole = "TANK" })
    T.eq(R.Post.act, 2, "the key's dungeon")
    T.eq(page.thing.text:GetText(), "Voidscar Arena"); T.eq(page.level.text:GetText(), "Mythic Keystone")
    T.eq(FW.Name():GetText(), "Voidscar Arena s0")
    T.falsy(ready(page)); has(why(page), "", "a playstyle first"); T.truthy(page.how.right:IsShown(), "it says it has to be picked")
    click(page.styles[2])
    T.eq(FW.Name():GetText(), "Voidscar Arena s2", "the untouched name follows the playstyle")
    T.truthy(ready(page), why(page)); T.falsy(page.how.right:IsShown())
    FW.Type("no leavers", FW.Details())
    type_(page.fields.item.box, "20"); type_(page.fields.key.box, "2000")
    click(page.fields.voice); choose(DUI, page.fields.voice.menu, "Other")
    click(page.fields.private); click(page.fields.same)
    for _, w in ipairs({ "20+", "2000+", "Other", "Alliance", "Friends and guild", "no leavers", "Voidscar Arena s2", "1 / 5" }) do has(card(page), w, "card") end
    click(page.go)
    local d = FW.Last("Create").args[1]
    T.eq(d.activityIDs[1], 2); T.eq(d.generalPlaystyle, 2); T.eq(d.requiredItemLevel, 20); T.eq(d.requiredDungeonScore, 2000); T.eq(d.requiredPvpRating, 0)
    T.eq(d.voiceMode, 3); T.eq(d.isPrivateGroup, true); T.eq(d.isCrossFactionListing, false); T.eq(d.isAutoAccept, false); T.eq(d.playstyle, 0)
    T.eq(FW.state.sent.comment, "no leavers"); T.eq(FW.Last("Provider").args[1], 3, "your voice service follows")
    T.truthy(page.over:IsShown(), "waiting for the server"); T.falsy(FW.Name():HasFocus())
    click(page.go); T.eq(LR.Calls("Create"), 1, "never twice")
    FW.Listed()
    T.truthy(mine(page), "your group")
    T.eq(FW.Name():GetParent(), LFGListFrame.EntryCreation, "the game has its box back")
    clean()
end)

T.test("form: no key in your bags, an old season's key, and no key's dungeon outside dungeons", function()
    local R = open({})
    T.eq(R.Post.act, 1, "the best fit")
    R = open({ key = 2, before = 1 }); FW.state.oldKey = true
    click(R.rail.rows["find:3"]); click(R.rail.rows.group)
    T.eq(R.Post.act, 2, "a timewalking keystone counts too")
    local _, page = open({ key = 2 }, "find:3")
    T.eq(page.view.text:GetText(), "Current raids"); T.eq(page.thing.text:GetText(), "The Venomous Abyss"); T.eq(page.level.text:GetText(), "Heroic")
    clean()
end)

T.test("form: a name you typed stays, an automatic one follows the dungeon", function()
    local _, page, DUI = open({ key = 1 })
    click(page.styles[1]); FW.Type("my run", FW.Name()); click(page.styles[3])
    T.eq(FW.Name():GetText(), "my run", "the playstyle leaves it")
    choose(DUI, page.thing, "Voidscar Arena")
    T.eq(FW.Name():GetText(), "Voidscar Arena s3", "another key group is named anew, as in the game")
    choose(DUI, page.thing, "Altar of Fangs"); choose(DUI, page.level, "Heroic"); FW.Type("heroic fun", FW.Name())
    choose(DUI, page.level, "Mythic Keystone"); T.eq(FW.Name():GetText(), "Altar of Fangs s3")
    clean()
end)

T.test("form: opened by a key the name waits for a click, and the group can still be listed", function()
    local R, DUI = boot({ key = 1 })
    DUI:Set("GroupFinder", "playstyle", 2); LR.Settle(3)
    R.Show("group"); LR.Settle(5)
    local page = R.frame.pages.group
    T.eq(FW.Name():GetText(), "", "no name without a click"); clean()
    has(card(page), "Altar of Fangs"); T.truthy(ready(page), why(page))
    click(page.go)
    T.eq(FW.state.sent.name, "Altar of Fangs s2", "named in the click that lists it")
    clean()
end)

T.test("form: what each activity asks for", function()
    local R, page, DUI = open({ key = 1 })
    T.eq(shownFields(R), "item key voice private same")
    choose(DUI, page.level, "Heroic"); T.eq(shownFields(R), "item voice private same")
    T.falsy(page.fields.key:IsShown()); T.falsy(page.fields.key.box:IsShown())
    has(page.fields.item.label:GetText(), "Item level"); page.fields.item:GetScript("OnEnter")(page.fields.item); has(LR.Tip(), "230", "the suggested one")
    choose(DUI, page.view, "Arenas"); T.eq(shownFields(R), "pvpItem pvp voice private same")
    choose(DUI, page.view, "Questing"); T.falsy(page.thing:IsShown(), "nothing to pick there"); T.falsy(page.level:IsShown())
    clean()
end)

T.test("form: a number for a rating that isn't asked for any more is not sent", function()
    local _, page, DUI = open({ key = 1 })
    click(page.styles[1]); type_(page.fields.key.box, "2000"); choose(DUI, page.level, "Heroic"); FW.Type("hc", FW.Name())
    click(page.go)
    T.eq(FW.Last("Create").args[1].requiredDungeonScore, 0)
    clean()
end)

T.test("form: ticking a need, typing it and emptying it", function()
    local _, page = open({ key = 1 })
    local r = page.fields.item
    click(r); T.eq(r.tick.on, true); T.truthy(r.box:HasFocus(), "ready to type")
    stub.Key(function() r.box:ClearFocus() end); LR.Settle(3); T.eq(r.tick.on, false, "left empty it goes off")
    type_(r.box, "15"); T.eq(r.tick.on, true, "typing ticks it")
    click(r); T.eq(r.tick.on, false); T.eq(r.box:GetText(), "", "and off empties it")
    clean()
end)

T.test("form: a need above your own is refused and says so", function()
    local R, page, DUI = open({ key = 1 })
    _G.LFG_LIST_ILVL_ABOVE_YOURS = "Too high for you."
    click(page.styles[1])
    type_(page.fields.item.box, "26"); T.eq(why(page), "Too high for you."); T.falsy(ready(page))
    T.truthy(page.fields.item.warn:IsShown()); T.falsy(page.fields.item.tick:IsShown())
    type_(page.fields.item.box, "25"); T.truthy(ready(page), "your own is fine")
    type_(page.fields.key.box, "2542"); has(why(page), "above your own rating")
    choose(DUI, page.view, "Arenas"); FW.Type("2s", FW.Name()); T.truthy(ready(page), "a hidden row holds nothing back: " .. why(page))
    type_(page.fields.pvp.box, "1841"); has(why(page), "above your own rating")
    type_(page.fields.pvp.box, "1840"); T.truthy(ready(page))
    type_(page.fields.pvpItem.box, "26"); has(why(page), "PvP item level")
    _G.LFG_LIST_ILVL_ABOVE_YOURS = nil
    clean()
end)

T.test("form: your faction only: free, forced and gone", function()
    local acts = { [50] = { fullName = "One side (Normal)", categoryID = 2, group = 50, filters = 5, allowCrossFaction = false } }
    local R, page, DUI = open({ key = 1, acts = acts })
    click(page.fields.same); T.eq(R.Post.same, true)
    choose(DUI, page.level, "Heroic"); T.eq(R.Post.same, false, "another activity starts it over")
    choose(DUI, page.thing, "Dungeon 50"); T.eq(page.fields.same.tick.on, true, "one faction there")
    click(page.fields.same); T.eq(page.fields.same.tick.on, true, "and it can't be changed")
    click(page.styles[1]); FW.Type("x", FW.Name()); click(page.go)
    T.eq(FW.Last("Create").args[1].isCrossFactionListing, false)
    clean()
end)

T.test("form: the voice kinds, and Discord only where it is on", function()
    local R, page, DUI = open({ key = 1 })
    T.eq(R.Post.voice, false); T.eq(page.fields.voice.menu.off, true, "off until it is ticked")
    click(page.fields.voice); T.eq(words(DUI, page.fields.voice.menu), "Discord,In-game voice,Other"); T.eq(R.Post.kind, 2)
    FW.state.discord = false
    T.eq(words(DUI, page.fields.voice.menu), "In-game voice,Other")
    FW.state.talking = 1
    choose(DUI, page.view, "Current raids"); T.eq(R.Post.voice, true, "the voice you're in"); T.eq(R.Post.kind, 1)
    clean()
end)

local LONG = {}
for i = 60, 79 do LONG[i] = { fullName = "Old place " .. i .. " (Normal)", categoryID = 2, group = i, filters = 6, other = true } end
for i = 80, 88 do LONG[i] = { fullName = "Altar of Fangs (Way " .. i .. ")", shortName = "Way " .. i, categoryID = 2, group = 11, filters = 6, other = true } end

T.test("form: long lists show the recommended ones, the rest is a search away", function()
    local R, page, DUI = open({ key = 1, acts = LONG })
    T.eq(words(DUI, page.thing), "Altar of Fangs,Voidscar Arena,More...")
    T.eq(words(DUI, page.level), "Mythic Keystone,Heroic,More...")
    choose(DUI, page.thing, "More...")
    local p = page.picker
    T.truthy(p:IsShown()); T.truthy(p.input:HasFocus()); T.eq(p.at, p.list.rows[1].id, "the first is picked")
    type_(p.input, "voidscar"); T.eq(#p.list.rows, 1); T.eq(p.at, 2)
    stub.Key(function() p.input:GetScript("OnEnterPressed")(p.input) end); LR.Settle(10)
    T.falsy(p:IsShown()); T.eq(R.Post.act, 2, "Enter takes it"); T.eq(page.thing.text:GetText(), "Voidscar Arena")
    choose(DUI, page.thing, "Altar of Fangs"); choose(DUI, page.level, "More...")
    for _, d in ipairs(p.list.rows) do T.falsy(string.find(d.name, "Voidscar", 1, true), "only this dungeon's") end
    type_(p.input, "zzz"); T.eq(#p.list.rows, 0); T.truthy(p.none:IsShown()); T.eq(p.yes.off, true)
    stub.Key(function() p.input:GetScript("OnEscapePressed")(p.input) end); LR.Settle(5); T.truthy(p:IsShown(), "Escape empties the box first")
    stub.Key(function() p.input:GetScript("OnEscapePressed")(p.input) end); LR.Settle(10); T.falsy(p:IsShown()); T.eq(R.Post.group, 11, "nothing changed")
    clean()
end)

T.test("form: what you typed stays, for the same category", function()
    local R, page, DUI = open({ key = 1 })
    click(page.styles[2]); FW.Type("keep me", FW.Details()); type_(page.fields.item.box, "20"); click(page.fields.private)
    LR.Escape(); LR.Settle(10); T.eq(FW.Details():GetParent():GetParent(), LFGListFrame.EntryCreation, "closed: the game's again")
    LR.Key("dungeons"); click(R.rail.rows.group)
    T.eq(FW.Details():GetText(), "keep me"); T.eq(page.fields.item.box:GetText(), "20"); T.eq(page.fields.item.tick.on, true); T.eq(R.Post.private, true)
    choose(DUI, page.view, "Custom")
    T.eq(FW.Details():GetText(), ""); T.eq(page.fields.item.box:GetText(), ""); T.eq(R.Post.private, false)
    clean()
end)

T.test("swap: the game gets its boxes back, text kept", function()
    local R, page = open({ key = 1 })
    local name, d = FW.Name(), LFGListCreationDescription
    T.eq(name:GetParent(), page.name); T.eq(d:GetParent(), page.note)
    FW.Type("typed here", name); FW.Type("and here", FW.Details())
    stub.Key(function() R.swap.Use(false) end); LR.Settle(20)
    T.eq(name:GetParent(), LFGListFrame.EntryCreation); T.eq(d:GetParent(), LFGListFrame.EntryCreation)
    T.eq(select(4, name:GetPoint(1)), 25); T.eq(name:GetWidth(), 290); T.eq(d.EditBox:GetWidth(), 270)
    name:GetScript("OnTextChanged")(name); name:GetScript("OnEnter")(name); d:GetScript("OnMouseDown")(d)
    T.eq(name:GetText(), "typed here"); T.eq(FW.Details():GetText(), "and here")
    stub.Key(function() R.swap.Use(true) end); LR.Settle(20)
    clean()
end)

T.test("form: what holds the button back, in the game's order", function()
    local R, page = open({ leader = true })
    local P = R.Post
    local function is(want, note) LR.Event("GROUP_ROSTER_UPDATE"); has(why(page), want, note); T.falsy(ready(page), note) end
    _G.CENSORED_LFG_EDIT_UNCHANGED = "Change it."
    FW.state.battlefield, FW.state.censor, FW.state.auth, LR.state.members = "queued", { "bad", "" }, false, 5
    FW.Type("", FW.Name()); P.style = nil; type_(page.fields.item.box, "99"); type_(page.fields.key.box, "9999")
    is("fewer than 5", "1 too many"); LR.state.members = 1
    is("Pick how you play", "2 playstyle"); P.style = 1
    is("keystone", "3 a key group"); T.truthy(page.auth:IsShown(), "the way to an authenticator"); FW.state.auth = true
    is("name", "4 a name"); T.falsy(page.auth:IsShown()); FW.Type("bad", FW.Name())
    is("item level", "5 item level"); type_(page.fields.item.box, "")
    is("rating", "6 rating"); type_(page.fields.key.box, "")
    is("Change it.", "7 hidden words"); FW.Type("good", FW.Name())
    is("Not in a battleground.", "8 a queue"); FW.state.battlefield = nil
    LR.Event("UPDATE_BATTLEFIELD_STATUS"); T.truthy(ready(page), why(page))
    FW.state.follower = true; LR.state.members = 3; is("leader", "only the leader")
    _G.CENSORED_LFG_EDIT_UNCHANGED = nil
    clean()
end)

T.test("form: without an authenticator the boxes are locked, say why, and offer it", function()
    local _, page = open({ key = 1, auth = false })
    T.eq(FW.Name():IsEnabled(), false); T.eq(FW.Details():IsEnabled(), false); T.truthy(page.name.lock:IsShown())
    T.eq(FW.Name():GetText(), "Altar of Fangs s0", "the game still names it")
    page.name:GetScript("OnEnter")(page.name); has(LR.Tip(), "authenticator")
    page.name:GetScript("OnMouseDown")(page.name); LR.Settle(3)
    local W = DaylightUI.Widgets
    T.eq(W.Asking().key, "lfg:auth"); W.Answer(true); T.eq(FW.Last("URL").args[1], 41)
    click(page.styles[1]); T.truthy(ready(page), "with the key it can be listed: " .. why(page))
    FW.state.auth, FW.state.top = true, false; LR.Event("GROUP_ROSTER_UPDATE")
    T.eq(FW.Name():IsEnabled(), false, "nor below the top level"); page.name:GetScript("OnMouseDown")(page.name); LR.Settle(3); T.eq(W.Asking(), nil, "no authenticator helps there")
    FW.state.top = true; LR.Event("GROUP_ROSTER_UPDATE"); T.eq(FW.Name():IsEnabled(), true)
    clean()
end)

local MINE = { activityIDs = { 1 }, name = "old name", comment = "old words", requiredItemLevel = 20, requiredDungeonScore = 1500, voiceMode = 1, privateGroup = true,
    isCrossFactionListing = true, generalPlaystyle = 3, autoAccept = true }
local function listed(more)
    local e = {}
    for k, v in pairs(MINE) do e[k] = v end
    for k, v in pairs(more or {}) do e[k] = v end
    return e
end
local function group(spec)
    local R, DUI = boot(spec)
    click(R.rail.rows.group)
    return R, R.frame.pages.group, DUI
end

T.test("form: Edit fills in your listing, Done changes it", function()
    local R, page = group({ listing = listed() })
    T.truthy(mine(page)); click(page.mine.strip.change)
    T.falsy(mine(page) or page.over:IsShown()); T.eq(page.go.text:GetText(), "Done")
    T.eq(FW.Name():GetText(), "old name"); T.eq(FW.Details():GetText(), "old words"); T.eq(page.fields.item.box:GetText(), "20"); T.eq(page.fields.key.box:GetText(), "1500")
    T.eq(page.fields.voice.tick.on, true); T.eq(page.fields.private.tick.on, true); T.eq(page.fields.same.tick.on, false); T.eq(page.styles[3].active, true)
    T.eq(page.thing.off, true, "the dungeon stays"); T.eq(page.level.off, true); T.eq(page.view.off, true)
    FW.Type("new name", FW.Name()); click(page.go)
    local d = FW.Last("Update").args[1]
    T.eq(d.isAutoAccept, true, "auto accept stays"); T.eq(d.requiredItemLevel, 20); T.eq(FW.state.listing.name, "new name"); T.eq(LR.Calls("Remove"), 0)
    T.truthy(mine(page), "back at your group")
    clean()
end)

T.test("form: changing your faction only lists the group anew, and a refusal keeps the form", function()
    local R, page = group({ listing = listed() })
    click(page.mine.strip.change); click(page.fields.same); click(page.go)
    T.eq(LR.Calls("Remove"), 1); T.eq(FW.Last("Create").args[1].isCrossFactionListing, false); T.eq(LR.Calls("Update"), 0); T.eq(FW.Last("Create").args[1].isAutoAccept, true)
    T.truthy(page.over:IsShown()); FW.Listed(); T.truthy(mine(page), "your group"); clean()
    click(page.mine.strip.change); FW.state.refuse = true; click(page.fields.same); click(page.go)
    T.falsy(mine(page) or page.over:IsShown(), "the form again"); has(why(page), "couldn't be listed"); T.eq(FW.Name():GetText(), "old name", "nothing lost")
    FW.state.refuse = nil; click(page.go); FW.Listed(); T.truthy(FW.state.listing)
    clean()
end)

T.test("form: a refused listing says so and can be tried again", function()
    local _, page = open({ key = 1 })
    click(page.styles[1]); click(page.go); FW.Refused()
    T.falsy(mine(page) or page.over:IsShown()); has(why(page), "couldn't be listed"); T.truthy(ready(page))
    click(page.go); FW.Listed(); T.eq(LR.Calls("Create"), 2)
    clean()
end)

T.test("form: a quest's group: its name is fixed, its words are there", function()
    local _, page = group({ listing = listed({ activityIDs = { 7 }, questID = 77, name = "Quest", comment = "" }) })
    click(page.mine.strip.change)
    T.eq(FW.Name():IsEnabled(), false); T.eq(FW.Details():IsEnabled(), true); T.eq(page.note.hint:GetText(), "Slay ten boars 77")
    click(page.go); T.eq(FW.Last("Update").args[1].questID, 77)
    clean()
end)

T.test("form: hidden words hold Done back until they change, and leaving asks", function()
    local R, page = group({ listing = listed({ name = "bad" }) })
    FW.state.censor = { "bad", "old words" }
    click(page.mine.strip.change); T.falsy(ready(page)); has(why(page), "hidden")
    FW.Type("nice", FW.Name()); T.truthy(ready(page), why(page))
    local W = DaylightUI.Widgets
    click(page.back); T.eq(W.Asking().key, "lfg:hidden", "left unanswered it asks")
    stub.Key(function() W.Answer(true) end); LR.Settle(8); T.falsy(mine(page) or page.over:IsShown(), "to the form")
    click(page.back); stub.Key(function() W.Answer(false) end); T.eq(LR.Calls("Confirm"), 1, "kept as it is")
    FW.state.censor = { "bad", "old words" }
    LR.Call("LFGListUtil_OpenBestWindow", false); LR.Call("LFGListApplicationViewer_OpenEditMode"); LR.Settle(8)
    T.truthy(R.Post.edit, "the game's own question opens this form")
    LR.Escape(); LR.Settle(10); T.eq(W.Asking().key, "lfg:hidden", "closing the window asks too")
    stub.Key(function() C_LFGList.RemoveListing() end); LR.Settle(8); T.eq(W.Asking(), nil, "a group that is gone asks nothing")
    clean()
end)

T.test("form: a group for a quest or a scenario is listed at once", function()
    local R = boot({})
    LR.Call("LFGListUtil_FindQuestGroup", 77); LR.Settle(10)
    local find = R.frame.pages.find
    click(find.start)
    local d = FW.Last("Create").args[1]
    T.eq(d.questID, 77); T.eq(d.activityIDs[1], 7); T.eq(d.isAutoAccept, true); T.eq(d.generalPlaystyle, nil)
    T.eq(R.page, "group"); FW.Listed(); clean()
    R = boot({})
    LR.Call("LFGListUtil_FindScenarioGroup", 5); LR.Settle(10); click(R.frame.pages.find.start)
    T.eq(FW.Last("CreateScenario").args[5], 5); T.eq(FW.Last("CreateScenario").args[3], true)
    -- Looking for something else first: the ordinary form.
    for _, other in ipairs({ function() FW.Type("boars"); click(R.frame.pages.find.refresh) end, function() click(R.rail.rows["find:2"]); click(R.rail.rows["find:1"]) end,
        function() LR.Escape(); LR.Settle(10); LR.Key("dungeons"); click(R.rail.rows["find:1"]) end }) do
        R = boot({})
        LR.Call("LFGListUtil_FindQuestGroup", 77); LR.Settle(10)
        other(); click(R.frame.pages.find.start)
        T.eq(LR.Calls("Create"), 0); T.eq(R.page, "group")
    end
    clean()
end)

T.test("form: in a fight with everything hidden it opens, draws and says why Edit waits", function()
    local _, page = open({ key = 1 })
    click(page.styles[1]); FW.BossFight(true)
    LR.Event("GROUP_ROSTER_UPDATE"); LR.Event("LFG_LIST_AVAILABILITY_UPDATE"); T.truthy(page:IsShown())
    clean()
    local R
    R, page = group({ listing = listed() })
    FW.BossFight(true); C_LFGList.GetActiveEntryInfo = function() return stub.Secret({ activityIDs = { 1 } }) end
    LR.Event("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
    T.eq(page.mine.strip.change.off, true); T.eq(R.Post.Edit(), false)
    clean()
end)

T.test("form: losing the lead while editing goes back to your group", function()
    local R, page = group({ listing = listed(), members = 3, leader = true })
    click(page.mine.strip.change); T.truthy(R.Post.edit)
    FW.state.follower = true; LR.Event("PARTY_LEADER_CHANGED")
    T.eq(R.Post.edit, nil); T.truthy(mine(page)); T.falsy(page.mine.strip.change:IsShown()); T.falsy(page.mine.strip.delist:IsShown())
    clean()
end)

T.test("form: the card shows who is in and which roles are still wanted", function()
    local function places(page)
        local out = {}
        for _, d in ipairs(DaylightUI.Lfg.Retail.Find.Places({ info = DaylightUI.Lfg.Retail.Post.Info(), counts = (DaylightUI.Lfg.Retail.Post.Counts()), numMembers = select(2, DaylightUI.Lfg.Retail.Post.Counts()) })) do
            out[#out + 1] = d.open and "-" .. d.open or d.role .. ":" .. tostring(d.class)
        end
        return table.concat(out, " ")
    end
    local _, page = open({ key = 1, specRole = "TANK" })
    local class, role, mine = _G.UnitClass, _G.UnitGroupRolesAssigned, "WARRIOR"
    _G.UnitClass = function(u) if u == "party1" then return "Priest", "PRIEST" elseif u == "party2" then return "Mage", "MAGE" end return "Warrior", mine end
    T.eq(places(page), "TANK:" .. mine .. " -HEALER -DAMAGER -DAMAGER -DAMAGER")
    _G.UnitGroupRolesAssigned = function(u) return u == "party1" and "HEALER" or u == "party2" and "NONE" or role(u) end
    LR.state.members = 3; LR.Event("GROUP_ROSTER_UPDATE")
    local now = places(page)
    has(card(page), "3 / 5")
    _G.UnitClass, _G.UnitGroupRolesAssigned = class, role
    T.eq(now, "TANK:" .. mine .. " HEALER:PRIEST DAMAGER:MAGE -DAMAGER -DAMAGER", "no role counts as damage")
    clean()
end)

T.test("form: Tab goes round the boxes you can type in", function()
    local _, page = open({ key = 1 })
    local function tab(e) stub.Key(function() e:GetScript("OnTabPressed")(e) end) end
    T.truthy(FW.Name():HasFocus(), "it starts in the name")
    tab(FW.Name()); T.truthy(FW.Details():HasFocus()); tab(FW.Details()); T.truthy(page.fields.item.box:HasFocus())
    tab(page.fields.item.box); T.truthy(page.fields.key.box:HasFocus(), "the hidden PvP ones are passed over"); tab(page.fields.key.box); T.truthy(FW.Name():HasFocus())
    clean()
end)
