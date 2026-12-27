local stub = require("stub")

-- Two epics and the group from the mockups, used by every roll test below.
local RING = "|cffa335ee|Hitem:17063|h[Band of Accuria]|h|r"
local ROBE = "|cffa335ee|Hitem:19145|h[Robe of Volatile Power]|h|r"
local SEVEN = {
    { name = "Bram Holloway", class = "WARRIOR" },
    { name = "Kaelith Dawnmere", class = "MAGE" },
    { name = "Mira Calloway", class = "HUNTER", self = true },
    { name = "Tomas Reed", class = "ROGUE" },
    { name = "Sera Voss", class = "PRIEST" },
    { name = "Ilyra Fenwick", class = "DRUID" },
    { name = "Doran Ashby", class = "PALADIN" },
}

-- Logs in with the skins and a fake loot roll world. opts.history = false is the
-- world where C_LootHistory knows nothing; opts.enabled = false switches the
-- Daylight UI roll window off before load.
local function rollsLogin(opts)
    opts = opts or {}
    local RW = require("rollworld")
    stub.Load({ skins = true, game = opts.game, before = function()
        RW.Install()
        RW.GameFrames()
        if opts.history == false then RW.UseHistory(false) end
        if opts.enabled == false then
            _G.DaylightUIDB = { modules = { Skins = { rolls = { enabled = false } } } }
        end
        if opts.before then opts.before() end
    end })
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    return stub.skins, RW
end

T.test("rollworld: a drop starts a roll the way the game does", function()
    local RW = require("rollworld")
    stub.Load({ skins = true, before = function() RW.Install(); RW.GameFrames() end })
    local rollID, historyID = RW.Drop({ name = "Band of Accuria", link = "|cffa335ee|Hitem:17063::::::::60:::::|h[Band of Accuria]|h|r", quality = 4, bop = true,
        players = { { name = "Bram", class = "WARRIOR" }, { name = "Mira", class = "HUNTER", self = true } } })
    local _, name, _, quality, bop, canNeed = GetLootRollItemInfo(rollID)
    T.eq(name, "Band of Accuria"); T.eq(quality, 4); T.eq(bop, true); T.eq(canNeed, true)
    T.eq(GetActiveLootRollIDs()[1], rollID)
    T.eq(C_LootHistory.GetSortedInfoForDrop(1, historyID).rollInfos[1].state, Enum.EncounterLootDropRollState.NoRoll)
    RollOnLoot(rollID, 1)
    T.eq(RW.rolled[1].id, 1, "Need is 1")
end)


T.test("rolls quiet: the game's popups are unseen and take no mouse", function()
    local S, RW = rollsLogin()
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local f = _G.GroupLootFrame1
    T.truthy(f:IsShown(), "the game's popup still runs")
    T.eq(f:GetAlpha(), 0)
    T.eq(f:IsMouseEnabled(), false)
    T.eq(f.LootButtonContainer.NeedButton:IsMouseEnabled(), false)
    T.eq(f.LootButtonContainer.PassButton:IsMouseEnabled(), false)
    T.eq(f.IconFrame:IsMouseEnabled(), false)
    stub.RunTimers()
    T.isnil(S.LootRoll.Of(f), "the old popup skin stays off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The popups stand in a column of the game's own: a button nobody can see, as
-- wide as a popup and a popup tall for each roll.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("rolls quiet: the unseen column behind the popups takes no mouse, " .. game, function()
        local S, RW = rollsLogin({ game = game == "retail" and "retail" or nil })
        local c = _G.GroupLootContainer
        local ids = {}
        for i = 1, 2 do
            ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (980 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN })
        end
        T.truthy(c:IsShown(), "the column is up while the group rolls")
        T.eq(c:IsMouseEnabled(), false, "and lets the mouse through")
        -- Another addon hands it the mouse, then the next popup goes up.
        c:EnableMouse(true)
        RollOnLoot(ids[1], 0)
        RW.Drop({ name = "Item 3", link = "|cffa335ee|Hitem:983|h[Item 3]|h|r", players = SEVEN })
        T.eq(c:IsMouseEnabled(), false, "still through with the next roll")
        -- Cards that failed to draw give the game its column back as it was.
        S.RollStack.GiveBack()
        T.eq(c:IsMouseEnabled(), true)
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

-- The game hangs a boss's bonus roll, and what it won, in the same column.
-- Daylight UI has no card for those, so they must stay in sight and clickable.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("rolls quiet: a bonus roll in the same column stays, " .. game, function()
        local _, RW = rollsLogin({ game = game == "retail" and "retail" or nil })
        local bonus = CreateFrame("Frame", "BonusRollFrame", UIParent)
        bonus:SetSize(286, 76)
        bonus.PromptFrame = CreateFrame("Frame", nil, bonus)
        bonus.PromptFrame.RollButton = CreateFrame("Button", nil, bonus.PromptFrame)
        bonus:Hide()
        GroupLootContainer_AddFrame(GroupLootContainer, bonus)
        RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
        T.truthy(bonus:IsShown())
        T.eq(bonus:GetAlpha(), 1, "in sight")
        T.eq(bonus.PromptFrame.RollButton:IsMouseEnabled(), true, "and its button can be clicked")
        T.eq(GroupLootFrame1:GetAlpha(), 0, "the roll popup beside it is still quiet")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("rolls quiet: with the switch off the game's popups are skinned as before", function()
    local S, RW = rollsLogin({ enabled = false })
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.RunTimers()
    T.eq(_G.GroupLootFrame1:IsMouseEnabled(), true)
    T.truthy(S.LootRoll.Of(_G.GroupLootFrame1))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls quiet: with both switches off the game's popups are the game's own", function()
    local S, RW = rollsLogin({ enabled = false, before = function()
        DaylightUIDB.modules.Skins.rolls.popups = false
    end })
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.RunTimers()
    local f = _G.GroupLootFrame1
    T.truthy(f:IsShown())
    T.eq(f:GetAlpha(), 1)
    T.eq(f:IsMouseEnabled(), true)
    T.isnil(S.LootRoll.Of(f), "not restyled")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls popups: each button counts the players who picked it", function()
    local S, RW = rollsLogin({ enabled = false })
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.RunTimers()
    local f = _G.GroupLootFrame1
    local r = S.LootRoll.Of(f)
    T.truthy(r and r.counts and r.counts.need, "the buttons have counts")
    T.eq(r.counts.need:IsShown(), false, "nobody picked yet: no number")
    RW.Pick(id, "Bram Holloway", "need")
    RW.Pick(id, "Kaelith Dawnmere", "need")
    RW.Pick(id, "Sera Voss", "greed")
    RW.Pick(id, "Ilyra Fenwick", "disenchant")
    RW.Pick(id, "Doran Ashby", "pass")
    stub.RunTimers()
    T.eq(r.counts.need:GetText(), "2")
    T.eq(r.counts.need:IsShown(), true)
    T.eq(r.counts.greed:GetText(), "2", "disenchant counts as greed")
    T.eq(r.counts.pass:GetText(), "1")
    -- Your pick ends the popup, and its roll data with it.
    RollOnLoot(id, 1)
    stub.RunTimers()
    T.isnil(S.RollData.drops[id], "the roll's data is let go once its popup is gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls popups: a popup reused for the next roll starts at nothing", function()
    local S, RW = rollsLogin({ enabled = false })
    local first = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(first, "Bram Holloway", "need")
    stub.RunTimers()
    RollOnLoot(first, 0)
    stub.RunTimers()
    RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    stub.RunTimers()
    local r = S.LootRoll.Of(_G.GroupLootFrame1)
    T.eq(r.counts.need:IsShown(), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls quiet: the controller UI keeps the game's own roll window", function()
    local S = rollsLogin({ before = function()
        _G.InputUtil = _G.InputUtil or {}
        InputUtil.IsGamepadUIEnabled = function() return true end
    end })
    T.eq(S.RollStack.On(), false)
    InputUtil.IsGamepadUIEnabled = function() return false end
    T.eq(S.RollStack.On(), true)
end)
T.test("rolls chat: every English roll line parses with its drop id", function()
    local C = rollsLogin().RollChat
    local link = RING
    local l = C.Parse(LOOT_ROLL_NEED:format(41, "Bram Holloway", link))
    T.eq(l.kind, "pick"); T.eq(l.pick, "need"); T.eq(l.who, "Bram Holloway"); T.eq(l.link, link); T.eq(l.historyID, 41)
    l = C.Parse(LOOT_ROLL_ROLLED_GREED:format(41, 98, link, "Sera Voss"))
    T.eq(l.kind, "roll"); T.eq(l.pick, "greed"); T.eq(l.roll, 98); T.eq(l.who, "Sera Voss")
    l = C.Parse(LOOT_ROLL_YOU_WON:format(41, link)); T.eq(l.kind, "won"); T.eq(l.self, true); T.isnil(l.who)
    l = C.Parse(LOOT_ROLL_WON:format(41, "Kaelith Dawnmere", link)); T.eq(l.kind, "won"); T.eq(l.who, "Kaelith Dawnmere")
    l = C.Parse(LOOT_ROLL_WON_NO_SPAM_NEED:format(41, "Bram Holloway", 91, link)); T.eq(l.kind, "won"); T.eq(l.pick, "need"); T.eq(l.roll, 91)
    l = C.Parse(LOOT_ROLL_YOU_WON_NO_SPAM_GREED:format(41, 55, link)); T.eq(l.kind, "won"); T.eq(l.self, true); T.eq(l.pick, "greed"); T.eq(l.roll, 55)
    l = C.Parse(LOOT_ROLL_PASSED_AUTO:format("Doran", link)); T.eq(l.pick, "pass"); T.isnil(l.historyID); T.eq(l.who, "Doran")
    l = C.Parse(LOOT_ROLL_PASSED_SELF_AUTO:format(41, link)); T.eq(l.pick, "pass"); T.eq(l.self, true)
    l = C.Parse(LOOT_ROLL_PASSED:format(41, "Doran Ashby", link)); T.eq(l.pick, "pass"); T.eq(l.who, "Doran Ashby")
    l = C.Parse(LOOT_ROLL_NEED_SELF:format(41, link)); T.eq(l.kind, "pick"); T.eq(l.pick, "need"); T.eq(l.self, true)
    l = C.Parse(LOOT_ROLL_ROLLED_DE:format(12, link, "Ilyra Fenwick")); T.eq(l.kind, "roll"); T.eq(l.pick, "disenchant"); T.eq(l.roll, 12)
    l = C.Parse(LOOT_ROLL_LOST_ROLL:format(41, NEED, 37, link)); T.eq(l.kind, "roll"); T.eq(l.self, true); T.eq(l.pick, "need"); T.eq(l.roll, 37)
    l = C.Parse(LOOT_ROLL_ALL_PASSED:format(41, link)); T.eq(l.kind, "allpassed"); T.eq(l.historyID, 41)
    l = C.Parse(LOOT_ROLL_STARTED:format(41, link)); T.eq(l.kind, "started"); T.eq(l.link, link)
    l = C.Parse(LOOT_ROLL_NEED:format(41, "Bram Holloway-Stormrage", link)); T.eq(l.who, "Bram Holloway", "the realm is cut")
    T.isnil(C.Parse("Bram receives loot: " .. link), "a loot line is not a roll line")
end)

T.test("rolls chat: positional holes in another language", function()
    local C = rollsLogin().RollChat
    _G.LOOT_ROLL_ROLLED_NEED = "|HlootHistory:%1$d|h[Beute]|h: Bedarf - %2$d für %3$s von %4$s"
    _G.LOOT_ROLL_WON = "|HlootHistory:%1$d|h[Beute]|h: %3$s gewonnen von %2$s"
    C.Build()
    local l = C.Parse("|HlootHistory:7|h[Beute]|h: [Ring] gewonnen von Bram")
    T.eq(l.kind, "won"); T.eq(l.who, "Bram"); T.eq(l.link, "[Ring]"); T.eq(l.historyID, 7)
    l = C.Parse("|HlootHistory:7|h[Beute]|h: Bedarf - 64 für [Ring] von Bram")
    T.eq(l.roll, 64); T.eq(l.who, "Bram")
end)

T.test("rolls chat: a secret line is skipped without an error", function()
    local C = rollsLogin().RollChat
    T.isnil(C.Parse(stub.Secret(LOOT_ROLL_NEED:format(1, "Bram", "[Ring]"))))
    T.isnil(C.Parse(nil))
    T.eq(#stub.errors, 0)
end)

T.test("rolls chat: a name's first word", function()
    local C = rollsLogin().RollChat
    local first, full = C.Names("Bram Holloway")
    T.eq(first, "Bram"); T.eq(full, "Bram Holloway")
    T.eq((C.Names("Doran")), "Doran")
end)
T.test("rolls data: picks, rolls and the winner from chat", function()
    local S, RW = rollsLogin({ history = false })
    local D = S.RollData
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(id, "Bram Holloway", "need"); RW.Pick(id, "Sera Voss", "greed"); RW.Pick(id, "Doran Ashby", "pass")
    local d = D.drops[id]
    T.truthy(d, "the roll is held")
    T.eq(d.name, "Band of Accuria"); T.eq(d.duration, 60)
    T.eq(d.players.Bram.pick, "need"); T.eq(d.players.Sera.pick, "greed"); T.eq(d.players.Doran.pick, "pass")
    RW.Roll(id, "Bram Holloway", 91); RW.Roll(id, "Sera Voss", 98)
    T.eq(d.players.Bram.roll, 91)
    RW.Win(id, "Bram Holloway")
    T.eq(d.winner, "Bram"); T.eq(d.done, true); T.eq(d.players.Bram.won, true)
    local order = D.Sorted(d, "best")
    T.eq(order[1].first, "Bram", "Need 91 beats Greed 98")
    T.eq(order[2].first, "Sera")
    T.eq(order[3].pick, "pass", "a pass below the rolls")
    T.eq(#order, 4, "chat alone knows only who spoke, and you")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls data: two copies keep their own picks by history id", function()
    local S, RW = rollsLogin({ history = false })
    local D = S.RollData
    local a = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local b = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(b, "Bram Holloway", "need"); RW.Pick(a, "Bram Holloway", "pass")
    T.eq(D.drops[a].players.Bram.pick, "pass"); T.eq(D.drops[b].players.Bram.pick, "need")
    T.eq((D.TwinIndex(D.drops[a])), 1); T.eq((D.TwinIndex(D.drops[b])), 2)
    T.eq(select(2, D.TwinIndex(D.drops[a])), 2)
    T.eq(D.Twins(D.drops[a])[1], D.drops[b])
    RW.Win(a, "Kaelith Dawnmere")
    T.eq(D.drops[b].players.Kaelith.hasOne, true, "her twin knows she has one")
end)

T.test("rolls data: the history path fills states, rolls and the winner", function()
    local S, RW = rollsLogin()
    local D = S.RollData
    -- The picks below change only the history, with no chat line.
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local d = D.drops[id]
    T.eq(d.lootListKey, RW.drops[id].historyID, "paired with its history drop")
    T.eq(d.players.Mira.self, true, "you, from the history")
    T.eq(d.players.Kaelith.class, "MAGE")
    RW.drops[id].players[1].state = Enum.EncounterLootDropRollState.NeedOffSpec
    RW.drops[id].players[5].state = Enum.EncounterLootDropRollState.Greed
    stub.FireEvent("LOOT_HISTORY_UPDATE_DROP", 1, RW.drops[id].historyID)
    T.eq(d.players.Bram.pick, "need"); T.eq(d.players.Bram.offSpec, true); T.eq(d.players.Sera.pick, "greed")
    T.isnil(d.players.Tomas.pick, "still choosing")
    RW.drops[id].players[1].roll = 91; RW.drops[id].players[1].won = true
    stub.FireEvent("LOOT_HISTORY_UPDATE_DROP", 1, RW.drops[id].historyID)
    T.eq(d.players.Bram.roll, 91); T.eq(d.winner, "Bram"); T.eq(d.done, true)
end)

T.test("rolls data: a history drop with a bare [Name] pairs by the name", function()
    local S, RW = rollsLogin()
    local D = S.RollData
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local d = D.drops[id]
    d.lootListKey, d.historyID = nil, nil
    RW.drops[id].link = "[Band of Accuria]"
    RW.drops[id].historyID = 900
    RW.drops[id].players[2].state = Enum.EncounterLootDropRollState.Greed
    stub.FireEvent("LOOT_HISTORY_UPDATE_DROP", 1, 900)
    T.eq(d.lootListKey, 900); T.eq(d.players.Kaelith.pick, "greed")
end)

T.test("rolls data: a reload rebuilds open rolls from the game", function()
    local S, RW = rollsLogin({ history = false })
    local D = S.RollData
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.Advance(20)
    for k in pairs(D.drops) do D.drops[k] = nil end
    D.Rebuild(GetTime())
    local d = D.drops[id]
    T.truthy(d, "back")
    T.near(d.start + d.duration - GetTime(), 40, 0.5, "the time left is the game's")
end)

T.test("rolls data: a secret chat line is skipped", function()
    local S, RW = rollsLogin({ history = false })
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    -- The game's docs don't mark CHAT_MSG_LOOT secret in chat lockdown; a secret
    -- line handed over anyway must still be skipped quietly.
    stub.FireEvent("CHAT_MSG_LOOT", stub.Secret(LOOT_ROLL_NEED:format(RW.drops[id].historyID, "Bram Holloway", RING)), "")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local p = S.RollData.drops[id].players.Bram
    T.isnil(p and p.pick)
end)

T.test("rolls data: a roll with no result expires", function()
    local S, RW = rollsLogin({ history = false })
    local D = S.RollData
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN, time = 60000 })
    stub.Advance(60 + D.GRACE - 1)
    D.Expire(GetTime())
    T.falsy(D.drops[id].done)
    stub.Advance(1.1)
    D.Expire(GetTime())
    T.eq(D.drops[id].done, true); T.eq(D.drops[id].expired, true)
end)

T.test("rolls data: your Need number shows before the chat line", function()
    local S, RW = rollsLogin({ history = false })
    local D = S.RollData
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN, myNeed = 64 })
    D.Mine(id, "need")
    RollOnLoot(id, D.ID.need)
    T.eq(D.drops[id].myRoll, 64)
    T.eq(D.drops[id].mine, "need"); T.falsy(D.drops[id].timedOut)
end)

T.test("rolls data: time running out passes for you", function()
    local S, RW = rollsLogin({ history = false })
    local D = S.RollData
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.FireEvent("CANCEL_LOOT_ROLL", id)
    T.eq(D.drops[id].mine, "pass"); T.eq(D.drops[id].timedOut, true)
end)

T.test("rolls data: leaving the group ends every roll", function()
    local S, RW = rollsLogin({ history = false })
    local D = S.RollData
    local a = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local b = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    RW.CancelAll()
    T.eq(D.drops[a].done, true); T.eq(D.drops[b].done, true)
end)

T.test("rolls data: every change is told", function()
    local S, RW = rollsLogin({ history = false })
    local seen = {}
    DaylightUI.On("RollChanged", function(id, what) seen[#seen + 1] = what end)
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91); RW.Win(id, "Bram Holloway")
    local text = table.concat(seen, " ")
    T.truthy(text:find("start", 1, true)); T.truthy(text:find("pick", 1, true))
    T.truthy(text:find("roll", 1, true)); T.truthy(text:find("won", 1, true))
end)

T.test("rolls data: the Loot History seating the group is told, so the card shows everyone", function()
    local S, RW = rollsLogin()
    local seen = {}
    DaylightUI.On("RollChanged", function(_, what) seen[#seen + 1] = what end)
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    T.truthy(table.concat(seen, " "):find("seat", 1, true), "told")
    local card = S.RollStack.Cards()[1]
    T.eq(card.sum:GetText(), DaylightUI.L["Pick Need, Greed or Pass"], "nobody has picked yet")
    RW.Pick(id, "Bram Holloway", "need")
    T.eq(card.sum:GetText(), DaylightUI.L["%d of %d picked"]:format(1, 7), "counted out of all seven")
    T.eq(S.RollData.drops[id].lootListKey ~= nil, true)
end)
T.test("widgets: a button with an icon keeps the icon's colors and centers the pair", function()
    rollsLogin()
    local W = DaylightUI.Widgets
    local b = W.Button(UIParent, NEED, 30)
    b:SetWidth(120)
    W.ButtonIcon(b, "roll-need.png")
    T.truthy(b.icon, "an icon on it")
    T.truthy(b.icon:GetTexture():find("roll%-need%.png"), "our art")
    T.eq(select(1, b.icon:GetVertexColor()), 1, "no tint")
    T.eq(b.icon:GetWidth(), 22, "the button's height less 8")
    -- The pair sits in the middle: icon left of the word, the word right of it.
    local _, _, _, ix = b.icon:GetPoint(1)
    local _, _, _, tx = b.text:GetPoint(1)
    T.truthy(ix < 0 and tx > 0, "icon left, word right, around the middle")
    b.SetOff(true)
    T.eq(b.icon:IsDesaturated(), true, "off grays it")
    T.eq(b.icon:GetAlpha(), 0.5)
    b.SetOff(false)
    T.eq(b.icon:IsDesaturated(), false)
    -- No word: the icon alone in the middle.
    b.SetWords("")
    local _, _, _, alone = b.icon:GetPoint(1)
    T.eq(alone, 0)
    T.eq(b.text:GetText(), "")
    -- The game's own icon by its atlas.
    b.SetIcon("lootroll-toast-icon-need-up", true)
    T.eq(b.icon:GetAtlas(), "lootroll-toast-icon-need-up")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("widgets: a button's icon grows and tilts under the mouse, and settles back", function()
    rollsLogin()
    local W = DaylightUI.Widgets
    local b = W.Button(UIParent, GREED, 30)
    W.ButtonIcon(b, "roll-greed.png")
    local function settle() local d = DaylightUI.Motion.Driver(); if d then stub.RunOnUpdate(d, 1) end end
    stub.MouseEnter(b)
    settle()
    T.near(b.icon:GetWidth(), 22 * W.BUTTON_ICON_HOVER, 0.01)
    T.truthy((b.icon.__rotation or 0) ~= 0, "tilted")
    stub.MouseLeave(b)
    settle()
    T.near(b.icon:GetWidth(), 22, 0.01); T.near(b.icon.__rotation or 0, 0, 1e-6)
end)
-- One card filled from a held roll, the way the stack draws it.
local function cardOf(S, id, look)
    local card = S.RollCard.New(UIParent)
    look = look or {}
    look.settings = look.settings or S.RollStack.Settings()
    S.RollCard.Fill(card, S.RollData.drops[id], look)
    return card, look
end
local function settle()
    for _ = 1, 30 do
        local d = DaylightUI.Motion.Driver()
        if d then stub.RunOnUpdate(d, 0.1) end
    end
end
local function rgbOf(fs) local c = fs.__textColor or {}; return { c[1], c[2], c[3] } end
-- A pick's line as plain words (nil when it isn't shown), the kinds shown in
-- order, and whether a name is on any line.
local function plain(t) return ((t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function lineOf(card, kind)
    local g = card.groups[kind]
    if g and g.frame:IsShown() then return plain(g.text:GetText()) end
end
local function kinds(card)
    local out = {}
    for _, g in ipairs(card.shownGroups) do out[#out + 1] = g.kind end
    return table.concat(out, " ")
end
local function onLine(card, text)
    for kind in pairs(card.groups) do
        local l = lineOf(card, kind)
        if l and l:find(text, 1, true) then return kind end
    end
end

T.test("rolls card: buttons follow what the game lets you roll", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, canNeed = false, reasonNeed = 2, players = SEVEN })
    local card = cardOf(S, id)
    T.eq(card.buttons.need.off, true, "Need off")
    T.eq(card.buttons.need.reason, LOOT_ROLL_INELIGIBLE_REASON2, "and why, for its tooltip")
    T.truthy(card.buttons.greed:IsShown()); T.falsy(card.buttons.transmog:IsShown())
    T.falsy(card.buttons.disenchant:IsShown())
    T.truthy(card.buttons.pass:IsShown())
    T.eq(card.name:GetText(), "Robe of Volatile Power")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game (Spanish): "Rodela de degollador de ag..." (an item name is the game's own words
-- and can be long). It shrinks, then takes a second row, rather than end in dots.
T.test("rolls card: a long item name shrinks, then wraps, instead of ending in dots", function()
    local S, RW = rollsLogin()
    stub.measure = function(fs, unbounded)
        local w = #(fs.__text or "") * (fs.__font and fs.__font[2] or 12) * 0.5
        local set = fs:GetWidth() or 0
        if unbounded or set <= 0 or fs.__wrap == false then return w, 14 end
        local lines = math.max(1, math.ceil(w / set))
        return math.min(w, set), lines * 14
    end
    local short = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local sc = cardOf(S, short)
    local size = DaylightUI.Style.SIZE.body
    T.eq(sc.name.__font[2], size, "a short name keeps its size")
    T.falsy(sc.name.__wrap, "and one row")
    local mid = RW.Drop({ name = "Rodela de degollador de aguas", link = RING, players = SEVEN })
    local mc = cardOf(S, mid)
    T.truthy(mc.name.__font[2] < size and mc.name.__font[2] >= size * S.RollCard.NAME_MIN - 0.01, "a long name shrinks, to a floor")
    local long = RW.Drop({ name = "Rodela de degollador de aguasoscuras del abismo infinito", link = RING, players = SEVEN })
    local lc = cardOf(S, long)
    T.truthy(lc.name.__wrap ~= false and lc.name.__maxLines == 2, "one still too long takes a second row")
    T.near(lc.name.__font[2], size * S.RollCard.NAME_MIN, 0.01, "at the floor")
    T.truthy((lc.nameExtra or 0) > 0 and lc:GetHeight() > sc:GetHeight(), "and the card grows for it")
    T.eq(sc.nameExtra or 0, 0, "a one row name adds nothing")
    stub.measure = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game (Spanish and German): the words in the roll buttons ran past the button.
T.test("rolls card: the words in the buttons fit them, with the icon, without it, or leave the icon alone", function()
    local S, RW = rollsLogin()
    local factor = 0.55
    stub.measure = function(fs, unbounded)
        return #(fs.__text or "") * (fs.__font and fs.__font[2] or 12) * factor, 14
    end
    local function words(card, shown)
        local out = {}
        for _, kind in ipairs(shown) do out[#out + 1] = card.buttons[kind] end
        return out
    end
    local function width(b) return #b.text:GetText() * b.text.__font[2] * factor end
    local function inside(card, n)
        return (card:GetWidth() - 2 * S.RollCard.PAD - S.RollCard.GAP * (n - 1)) / n - 2 * S.RollCard.BUTTON_PAD
    end
    -- Words that fit with their icons: both stay, at the size they come at.
    factor = 0.3
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardOf(S, id)
    local need = card.buttons.need
    T.truthy(need.baseWord, "the size the words come at")
    T.truthy(need.icon:IsShown() and need.text:GetText() ~= "", "icon and word together")
    T.eq(need.text.__font[2], need.baseWord, "at full size")
    -- Too wide beside the icon, not alone: the word stays, the icon goes.
    factor = 1
    local c2 = cardOf(S, (RW.Drop({ name = "Ring of Accuria", link = RING, players = SEVEN })))
    for _, b in ipairs(words(c2, { "need", "greed", "pass" })) do
        if b.text:GetText() ~= "" then
            T.truthy(width(b) <= inside(c2, 3) + 0.5, "the word fits its button")
            T.falsy(b.icon:IsShown() and width(b) > inside(c2, 3) - 28 - 6 + 0.5, "never over the icon")
        end
    end
    T.eq(c2.buttons.need.icon:IsShown(), false, "no icon: the word has the button")
    T.truthy(c2.buttons.need.text:GetText() ~= "", "the word stays")
    T.eq(c2.buttons.need.text.__font[2], c2.buttons.pass.text.__font[2], "the same size on every button")
    T.eq(c2.buttons.need.icon:IsShown(), c2.buttons.pass.icon:IsShown(), "the same on every button")
    -- Wider than any button: the icons stand alone.
    factor = 2
    local c3 = cardOf(S, (RW.Drop({ name = "Band of Accuria", link = RING, canDisenchant = true, players = SEVEN })))
    T.eq(c3.buttons.need.text:GetText(), "", "icons alone when no word fits")
    T.truthy(c3.buttons.need.icon:IsShown(), "and the icon is shown")
    stub.measure = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls card: a long summary line shrinks, then takes a second row", function()
    local S, RW = rollsLogin()
    local factor = 0.3
    stub.measure = function(fs, unbounded)
        local t = (fs.__text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        local w = #t * (fs.__font and fs.__font[2] or 12) * factor
        if not unbounded and fs.__wrap ~= false and (fs.__maxLines or 0) > 0 then return math.min(w, 250), math.ceil(w / 250) * 14 end
        return w, 14
    end
    local function won()
        local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
        RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91)
        RW.Pick(id, "Mira Calloway", "greed"); RW.Roll(id, "Mira Calloway", 40)
        RW.Win(id, "Bram Holloway")
        return cardOf(S, id)
    end
    local short = won()
    T.eq(short.sumExtra or 0, 0, "fits: one row")
    -- A little too wide: the letters shrink, the row stays.
    factor = 0.55
    local mid = won()
    T.eq(mid.sumExtra or 0, 0, "shrunk, one row")
    T.truthy(mid.sum.__font[2] < DaylightUI.Style.SIZE.small, "smaller letters")
    -- Far too wide: a second row, the box taller by what it needs.
    factor = 1.5
    local long = won()
    T.truthy((long.sumExtra or 0) > 0, "two rows")
    T.near(long.sumBox:GetHeight(), S.RollCard.SUM + long.sumExtra, 1, "its box grew")
    T.truthy(long.sum.__font[2] >= DaylightUI.Style.SIZE.small * S.RollCard.SUM_MIN - 0.01, "not past the least")
    stub.measure = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls card: the result line takes the pips' room once they're gone", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardOf(S, id)
    local function rightOf()
        for i = 1, card.sum:GetNumPoints() do
            local point, rel = card.sum:GetPoint(i)
            if point == "RIGHT" then return rel end
        end
    end
    T.eq(rightOf(), card.ticks, "it stops at the pips while they show")
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91)
    RW.Pick(id, "Mira Calloway", "greed"); RW.Roll(id, "Mira Calloway", 40)
    RW.Win(id, "Bram Holloway")
    S.RollCard.Fill(card, S.RollData.drops[id], card.look)
    T.falsy(card.ticks:IsShown(), "the pips are gone")
    T.eq(rightOf(), card.sumBox, "the line runs to the card's edge")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls card: the item's tooltip redraws while hovered, so Shift compares", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local icon = cardOf(S, id).icon
    local drawn, compared, shift = 0, 0, false
    local shop = { shown = false }
    function shop:IsShown() return self.shown end
    function shop:Hide() self.shown = false end
    local realTip, realCompare, realMod, realUtil = _G.GameTooltip, _G.GameTooltip_ShowCompareItem, _G.IsModifiedClick, _G.TooltipUtil
    _G.TooltipUtil = nil
    _G.GameTooltip = { SetOwner = function() end, Show = function() end, Hide = function() end, IsOwned = function() return true end,
        shoppingTooltips = { shop },
        SetLootRollItem = function() drawn = drawn + 1 end, SetHyperlink = function() drawn = drawn + 1 end }
    _G.GameTooltip_ShowCompareItem = function() compared = compared + 1; shop.shown = true end
    _G.IsModifiedClick = function(what) return what == "COMPAREITEMS" and shift end
    icon:GetScript("OnEnter")(icon)
    T.eq(compared, 0, "no compare without Shift")
    T.eq(type(icon.UpdateTooltip), "function", "the game's tooltip timer has something to call")
    shift = true
    icon:UpdateTooltip()
    T.eq(drawn, 2, "it draws the item again")
    T.eq(compared, 1, "Shift pressed mid-hover compares")
    shift = false
    icon:UpdateTooltip()
    T.falsy(shop.shown, "letting go of Shift takes the compare away")
    icon:GetScript("OnLeave")(icon)
    T.isnil(icon.UpdateTooltip, "nothing left to redraw once the mouse leaves")
    _G.GameTooltip, _G.GameTooltip_ShowCompareItem, _G.IsModifiedClick, _G.TooltipUtil = realTip, realCompare, realMod, realUtil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls card: a button's tooltip shows only when it adds something", function()
    local S, RW = rollsLogin()
    stub.measure = function(fs) return #(fs.__text or "") * 4, 14 end
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardOf(S, id)
    local b = card.buttons.need
    local shown = false
    local realTip, realTips = _G.GameTooltip, DaylightUI.Tips
    _G.GameTooltip = { SetOwner = function() end, Show = function() shown = true end,
        Hide = function() shown = false end, IsShown = function() return shown end }
    DaylightUI.Tips = { Clear = function() end, Title = function() end, Text = function() end, Flush = function() end }
    local function hover()
        shown = false
        b:GetScript("OnEnter")(b)
        return shown
    end
    T.truthy(b.text:GetText() ~= "", "the word is on the button")
    T.falsy(hover(), "no tooltip repeating the word")
    b.reason = "Your class cannot roll Need."
    T.truthy(hover(), "a reason is worth one")
    b.reason = nil
    b.SetWords("")
    T.truthy(hover(), "an icon alone says what it is")
    _G.GameTooltip, DaylightUI.Tips = realTip, realTips
    stub.measure = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)


T.test("rolls card: Transmog takes Greed's place when the game offers it", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, canTransmog = true, players = SEVEN })
    local card = cardOf(S, id)
    T.truthy(card.buttons.transmog:IsShown()); T.falsy(card.buttons.greed:IsShown())
end)

T.test("rolls card: a press rolls with the game's number and the buttons go", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card, look = cardOf(S, id)
    local before = S.RollCard.Height(card, look)
    card.buttons.greed:Click()
    T.eq(RW.rolled[1].rollID, id); T.eq(RW.rolled[1].id, 2, "Greed is 2")
    local d = S.RollData.drops[id]
    T.eq(d.mine, "greed"); T.falsy(d.timedOut, "a pick, not a timeout")
    T.eq(card.buttons.greed.active, true)
    settle()
    T.near(card.buttonBox:GetHeight(), 0, 0.01, "the button row folds")
    for kind, b in pairs(card.buttons) do
        if b:IsShown() then
            T.near(b:GetAlpha(), 0, 0.01, kind .. " gone")
            T.falsy(b:IsMouseEnabled(), kind .. " takes no clicks")
        end
    end
    T.eq(kinds(card), "", "the lines wait for everyone")
    T.truthy(card.ticks:IsShown(), "the pips say how the group stands")
    T.truthy(S.RollCard.Height(card, look) < before, "the card is smaller")
    T.near(card:GetHeight(), S.RollCard.Height(card, look), 0.01, "drawn at it")
    T.truthy(card.sum:GetText():find(GREED, 1, true), "says what you picked")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls card: a line per pick, best roll first, the winner's roll in the accent", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local picks = { { "Bram Holloway", "need", 91 }, { "Kaelith Dawnmere", "need", 64 }, { "Mira Calloway", "need", 72 },
        { "Tomas Reed", "greed", 37 }, { "Sera Voss", "greed", 98 }, { "Ilyra Fenwick", "greed", 22 }, { "Doran Ashby", "pass" } }
    for _, p in ipairs(picks) do RW.Pick(id, p[1], p[2]) end
    for _, p in ipairs(picks) do if p[3] then RW.Roll(id, p[1], p[3]) end end
    RW.Win(id, "Bram Holloway")
    stub.measure = function(fs) return #plain(fs.__text) * 5, 12 end
    local card = cardOf(S, id)
    local Style = DaylightUI.Style
    local You = DaylightUI.L["You"]
    T.eq(kinds(card), "need greed pass", "Need, then Greed, then Pass")
    T.eq(lineOf(card, "need"), "Bram 91   " .. You .. " 72   Kaelith 64", "best first, you as You")
    T.eq(lineOf(card, "greed"), "Sera 98   Tomas 37   Ilyra 22")
    T.eq(lineOf(card, "pass"), "Doran", "a pass has no number")
    local pop = DaylightUI.Win.Parts.Hex({ Style.Pop() })
    -- The accent can be your own class's colors: a winner of another class keeps theirs.
    local warrior = DaylightUI.Win.Parts.Hex({ Style.ClassTextColor("WARRIOR") })
    T.truthy(warrior ~= pop, "the accent here differs from the winner's class")
    T.truthy(card.groups.need.text:GetText():find(warrior .. "Bram|r " .. pop .. "91", 1, true),
        "the winner's name in their class color, their roll in the accent")
    T.near(card.groups.pass.frame:GetAlpha(), S.RollCard.DIM, 0.01, "the Pass line dimmed")
    T.truthy(card.sum:GetText():find("Bram", 1, true))
    DaylightUI:Set("general", "lastNames.rolls", true)
    S.RollCard.Fill(card, S.RollData.drops[id], { settings = S.RollStack.Settings() })
    T.truthy(lineOf(card, "need"):find("Bram Holloway 91", 1, true), "full names when asked")
    DaylightUI:Set("general", "lastNames.rolls", "initialLast")
    S.RollCard.Fill(card, S.RollData.drops[id], { settings = S.RollStack.Settings() })
    T.truthy(lineOf(card, "need"):find("B. Holloway 91", 1, true), "a short style")
    DaylightUI:Set("Skins", "rolls.showPass", false)
    S.RollCard.Fill(card, S.RollData.drops[id], { settings = S.RollStack.Settings() })
    T.isnil(lineOf(card, "pass"), "passes left out when asked")
    stub.measure = nil
end)

T.test("rolls card: text colors follow the look rules", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91)
    RW.Pick(id, "Mira Calloway", "need")
    local card = cardOf(S, id)
    local Style = DaylightUI.Style
    local Hex = DaylightUI.Win.Parts.Hex
    local t = card.groups.need.text:GetText()
    T.truthy(t:find(Hex(Style.INK.VALUE) .. "91", 1, true), "a roll is a value")
    T.rgb(rgbOf(card.sum), Style.INK.LABEL, "the summary is a label")
    T.rgb(rgbOf(card.time), { Style.Pop() }, "time left pops")
    stub.Advance(50)
    S.RollCard.Tick(card, GetTime())
    T.rgb(rgbOf(card.time), Style.INK.WARN, "the last quarter warns")
end)

T.test("rolls card: the quality line is the card's top edge", function()
    local S, RW = rollsLogin()
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.RunTimers()
    local card = S.RollStack.Cards()[1]
    local Style = DaylightUI.Style
    local b = Style.GetShell(card).border
    T.eq(b.TOP:GetAlpha(), 0, "no border line above the quality line")
    local _, rel = card.line:GetPoint(1)
    T.eq(rel, b.TOP, "the line lies where the top border was")
    local function tinted(what)
        local r1, g1, b1 = b.TOPLEFT:GetVertexColor()
        local r2, g2, b2 = b.TOPRIGHT:GetVertexColor()
        local border = Style.BORDER
        T.truthy(not (r1 == border[1] and g1 == border[2] and b1 == border[3]), what .. ": the top left corner is the line's")
        T.truthy(not (r2 == border[1] and g2 == border[2] and b2 == border[3]), what .. ": the top right too")
    end
    tinted("shown")
    -- A General change repaints every shell's colors, then the rolls.
    DaylightUI:Set("general", "borderAlpha", 0.8)
    stub.RunTimers()
    tinted("after a repaint")
    T.eq(b.TOP:GetAlpha(), 0)
    DaylightUI:Set("Skins", "rolls.qualityLine", false)
    stub.RunTimers()
    T.eq(b.TOP:GetAlpha(), 1, "no quality line: the top border is back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A thick border with the glow on: the line is the whole top edge, as thick as
-- the corners it rounds into, which fade from it into the sides however the
-- shell is painted.
T.test("rolls card: the quality line is as thick as a thick border, glow on", function()
    local S, RW = rollsLogin()
    local D = DaylightUI
    D:Set("general", "borderPx", 4)
    D:Set("general", "heavyBorder", false)
    D:Set("general", "glow", "soft")
    stub.RunTimers()
    RW.Drop({ name = "Traveler's Leggings", quality = 2, players = SEVEN })
    stub.RunTimers()
    local card = S.RollStack.Cards()[1]
    local Style = D.Style
    local s = Style.GetShell(card)
    local b = s.border
    local function check(what)
        -- Its top and its bottom both lie on the top border's.
        local up, down = false, false
        for i = 1, card.line:GetNumPoints() do
            local point, rel, relPoint, x, y = card.line:GetPoint(i)
            if rel == b.TOP and (x or 0) == 0 and (y or 0) == 0 then
                if point:find("^TOP") and relPoint:find("^TOP") then up = true end
                if point:find("^BOTTOM") and relPoint:find("^BOTTOM") then down = true end
            end
        end
        T.truthy(up, what .. ": the line starts at the top border's top")
        T.truthy(down, what .. ": and fills it to its bottom")
        local lo, hi = D.Gradients.PairFrom(S.LootRoll.QualityColor(card.drop.quality) or Style.INK.VALUE)
        local a, z = D.Gradients.PaintRGBOf(lo, hi)
        -- Each top corner fades down from the line's end into its side's
        -- color: no hard edge where the curve meets the side.
        local function fades(corner, side, c, name)
            local gr = rawget(corner, "__gradient")
            T.truthy(gr and gr[1] == "VERTICAL", what .. ": the " .. name .. " corner fades top to bottom")
            T.rgb({ gr[3].r, gr[3].g, gr[3].b }, c, what .. ": the " .. name .. " corner's top is the line's end")
            local sr, sg, sb, sa = side:GetVertexColor()
            T.rgb({ gr[2].r, gr[2].g, gr[2].b }, { sr, sg, sb }, what .. ": its bottom is its side's color")
            T.near(gr[2].a, sa, 1e-6, what .. ": and its side's strength")
        end
        fades(b.TOPLEFT, b.LEFT, a, "top left")
        fades(b.TOPRIGHT, b.RIGHT, z, "top right")
    end
    check("shown")
    -- The border grows: the line grows with it.
    D:Set("general", "borderPx", 6)
    stub.RunTimers()
    check("a thicker border")
    -- The shell repainted by itself (a highlight cleared, a glow repaint).
    Style.PaintShellColors(s)
    check("a repaint of the shell alone")
    Style.LayoutShell(s)
    check("a layout of the shell alone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls card: everyone passed, a tie and no result each say so", function()
    local S, RW = rollsLogin()
    local C = S.RollCard
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.AllPass(id)
    local card = cardOf(S, id)
    T.eq(card.sum:GetText(), DaylightUI.L[C.TEXT.allPassed])
    local d = S.RollData.drops[id]
    d.allPassed, d.tied, d.done = nil, true, nil
    C.Fill(card, d, { settings = S.RollStack.Settings() })
    T.eq(card.sum:GetText(), DaylightUI.L[C.TEXT.tied])
    d.tied, d.done, d.expired = nil, true, true
    C.Fill(card, d, { settings = S.RollStack.Settings() })
    T.eq(card.sum:GetText(), DaylightUI.L[C.TEXT.noResult])
end)

T.test("rolls lines: pips until everyone's in, so nothing grows while you pick", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card, look = cardOf(S, id)
    local h = S.RollCard.Height(card, look)
    T.eq(#card.tickBars, 7, "a pip per player")
    T.truthy(card.ticks:IsShown(), "pips shown")
    RW.Pick(id, "Bram Holloway", "need"); RW.Pick(id, "Sera Voss", "greed"); RW.Pick(id, "Doran Ashby", "pass")
    S.RollCard.Fill(card, S.RollData.drops[id], look)
    settle()
    T.eq(kinds(card), "", "no lines yet")
    T.near(card.groupBox:GetHeight(), 0, 0.5, "no room taken")
    T.near(S.RollCard.Height(card, look), h, 0.01, "the card holds its size while the group picks")
    T.truthy(card.buttons.need:IsMouseEnabled(), "your buttons still there")
    card.buttons.greed:Click()
    for _, n in ipairs({ "Kaelith Dawnmere", "Tomas Reed", "Ilyra Fenwick" }) do RW.Pick(id, n, "greed") end
    S.RollCard.Fill(card, S.RollData.drops[id], look)
    settle()
    T.eq(kinds(card), "need greed pass", "everyone's in: the lines open")
    T.falsy(card.ticks:IsShown(), "and the pips go")
    T.truthy(lineOf(card, "greed"):find(DaylightUI.L["You"], 1, true), "you on the Greed line")
    RW.Roll(id, "Sera Voss", 40); RW.Roll(id, "Mira Calloway", 88)
    S.RollCard.Fill(card, S.RollData.drops[id], look)
    T.truthy(lineOf(card, "greed"):find(DaylightUI.L["You"] .. " 88", 1, true), "rolls next to the names")
end)

T.test("rolls lines: a raid's pips sit in rows of ten, whole pixels, the summary on one line", function()
    local S, RW = rollsLogin()
    local raid = {}
    for i = 1, 40 do raid[i] = { name = "Raider" .. i, class = "WARRIOR", self = i == 3 } end
    local id = RW.Drop({ name = "Imbued Plate Greaves", link = RING, players = raid })
    for i = 1, 6 do RW.Pick(id, "Raider" .. i + 10, "greed") end
    RW.Pick(id, "Raider20", "pass")
    local card, look = cardOf(S, id)
    card.buttons.greed:Click()
    for i = 21, 28 do RW.Pick(id, "Raider" .. i, "need") end
    S.RollCard.Fill(card, S.RollData.drops[id], look)
    settle()
    local u = DaylightUI.Pixel.Unit(card.ticks)
    local function whole(v) return math.abs(v / u - math.floor(v / u + 0.5)) < 0.01 end
    local rows, cols = {}, {}
    for i = 1, 40 do
        local t = card.tickBars[i]
        T.truthy(t:IsShown(), "a pip per player")
        T.truthy(whole(t:GetWidth()), "pip " .. i .. " is a whole pixel wide")
        local _, _, _, x, y = t:GetPoint(1)
        T.truthy(whole(x) and whole(y), "pip " .. i .. " sits on a pixel")
        rows[y] = true; cols[x] = true
    end
    local nr, nc = 0, 0
    for _ in pairs(rows) do nr = nr + 1 end
    for _ in pairs(cols) do nc = nc + 1 end
    T.eq(nr, 4, "four rows")
    T.eq(nc, 10, "of ten")
    T.truthy(card.ticks:GetWidth() <= 42, "the grid stays narrow: " .. card.ticks:GetWidth())
    T.eq(card.sumExtra or 0, 0, "the summary keeps one line")
end)

T.test("rolls lines: the first roll opens them when the group isn't known", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local d = S.RollData.drops[id]
    local card, look = cardOf(S, id)
    RW.Pick(id, "Bram Holloway", "need")
    d.lootListKey = nil
    S.RollCard.Fill(card, d, look)
    T.eq(kinds(card), "", "shut while picks come in")
    RW.Roll(id, "Bram Holloway", 50)
    d.lootListKey = nil
    S.RollCard.Fill(card, d, look)
    T.eq(kinds(card), "need", "a roll means everyone's in")
end)

T.test("rolls lines: room between the timer and the first line", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 50)
    local card = cardOf(S, id)
    local _, _, _, _, y = card.groups.need.frame:GetPoint(1)
    T.near(y, -S.RollCard.LINES_TOP, 0.01, "the first line sits below a gap")
end)

T.test("rolls lines: forty players take at most two rows a line", function()
    local S, RW = rollsLogin()
    local players = {}
    for i = 1, 40 do players[i] = { name = "Player" .. i .. " Name", class = "MAGE", self = i == 33 or nil } end
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = players })
    for i = 1, 30 do RW.Pick(id, players[i].name, i % 3 == 0 and "pass" or "greed") end
    RW.Roll(id, players[1].name, 50)
    stub.measure = function(fs) return #plain(fs.__text) * 6, 12 end
    local card, look = cardOf(S, id)
    local C = S.RollCard
    T.near(card.groups.greed.frame:GetHeight(), C.MAX_LINES * C.LINE, 0.01, "greed: two rows")
    local n = tonumber(lineOf(card, "greed"):match("%+(%d+)$"))
    local _, names = lineOf(card, "greed"):gsub("Player", "")
    T.eq(n + names, 20, "+N counts the greed picks not shown")
    T.truthy(C.Height(card, look) < 260, "small: " .. C.Height(card, look))
    stub.measure = nil
end)

T.test("rolls lines: a new line fades in", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card, look = cardOf(S, id)
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 50)
    S.RollCard.Fill(card, S.RollData.drops[id], look)
    local f = card.groups.need.frame
    T.truthy(f:GetAlpha() < 1, "starts faded")
    settle()
    T.eq(f:GetAlpha(), 1, "in")
end)

T.test("rolls card: motion off snaps every change", function()
    local S, RW = rollsLogin()
    DaylightUI:Set("general", "motion", false)
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardOf(S, id)
    card.buttons.need:Click()
    T.near(card.buttons.greed:GetAlpha(), 0, 0.01, "gone at once")
    T.near(card.buttonBox:GetHeight(), 0, 0.01, "folded at once")
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91)
    S.RollCard.Fill(card, S.RollData.drops[id], { settings = S.RollStack.Settings() })
    T.truthy(lineOf(card, "need"):find("Bram 91", 1, true), "the number at once")
    T.eq(card.groups.need.frame:GetAlpha(), 1, "the line at once")
end)
local function cardFor(S, id)
    for i, d in ipairs(S.RollStack.Shown()) do
        if d.rollID == id then return S.RollStack.Cards()[i] end
    end
end
local function tick(S, seconds)
    local steps = math.max(1, math.floor(seconds / 0.1 + 0.5))
    for _ = 1, steps do
        stub.Advance(seconds / steps)
        local f = S.RollStack.frame
        if f and f:GetScript("OnUpdate") then stub.RunOnUpdate(f, seconds / steps) end
    end
end

-- Seen in game: Need on a book for another class sat dimmed, did nothing when
-- pressed and said nothing under the mouse. The client runs a disabled
-- button's OnEnter only after SetMotionScriptsWhileDisabled(true); the game's
-- own roll buttons have it (GroupLootFrame.xml) and show the reason in red.
-- Hovered through the real enter, not by calling the script, while the group
-- keeps picking and the card fills again under the mouse.
T.test("rolls card: an off roll button says why under the mouse, while the group picks", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Book: Gift of the Wild", link = "|cff0070dd|Hitem:17682|h[Book: Gift of the Wild]|h|r",
        quality = 3, canNeed = false, reasonNeed = 1, players = SEVEN })
    local card = cardFor(S, id)
    local need = card.buttons.need
    T.eq(need.off, true, "Need is off for this class")
    T.falsy(need:IsEnabled(), "and takes no clicks")
    local shown, owner, lines = false, nil, {}
    local realTip, realTips = _G.GameTooltip, DaylightUI.Tips
    _G.GameTooltip = { SetOwner = function(_, o) owner = o end, Show = function() shown = true end,
        Hide = function() shown = false end, IsShown = function() return shown end,
        IsOwned = function(_, o) return owner == o end }
    DaylightUI.Tips = { Clear = function() lines = {} end, Title = function(t) lines[#lines + 1] = t end,
        Text = function(t) lines[#lines + 1] = t end, Flush = function() end }
    local rest = need.icon:GetWidth()
    stub.MouseEnter(need)
    T.truthy(shown and owner == need, "the off Need shows its tooltip")
    T.eq(lines[#lines], LOOT_ROLL_INELIGIBLE_REASON1, "with the game's reason")
    RW.Pick(id, "Bram Holloway", "greed")
    T.truthy(shown and owner == need, "still up while the group picks")
    settle()
    T.eq(need.trace.p, 0, "an off button doesn't light up under the mouse")
    T.near(need.icon:GetWidth(), rest, 0.01, "nor does its icon grow")
    stub.MouseLeave(need)
    T.falsy(shown, "gone when the mouse leaves")
    _G.GameTooltip, DaylightUI.Tips = realTip, realTips
    card.buttons.greed:Click()
    local drop = S.RollData.drops[id]
    T.truthy(drop.pending == "greed" or drop.mine == "greed", "Greed still rolls")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls stack: one roll shows with your buttons", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local St = S.RollStack
    T.truthy(St.frame:IsShown())
    St.Cards()[1].buttons.need:Click()
    T.eq(S.RollData.drops[id].mine, "need")
    T.eq(#St.Cards(), 1)
    T.truthy(St.Cards()[1]:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Another addon's panel in the same strata, already high (OneForAll's loot list
-- under its dungeon tracker opens itself as a roll starts and takes the mouse):
-- the stack comes up over it, or its buttons can't be clicked.
T.test("rolls stack: a new roll comes up over another addon's panel", function()
    local S, RW = rollsLogin()
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(60)
    panel:EnableMouse(true)
    panel:Show()
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local St = S.RollStack
    T.truthy(St.frame:GetFrameLevel() > panel:GetFrameLevel(), "the stack is above the panel")
    panel:SetFrameLevel(St.frame:GetFrameLevel() + 5)
    RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    T.truthy(St.frame:GetFrameLevel() > panel:GetFrameLevel(), "and again for the next roll")
end)

T.test("rolls stack: a click on a card changes nothing; a right-click puts a picked one away", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = St.Cards()[1]
    settle()
    local h = card:GetHeight()
    card:GetScript("OnMouseUp")(card, "LeftButton")
    settle()
    T.near(card:GetHeight(), h, 0.01, "nothing opens")
    card:GetScript("OnMouseUp")(card, "RightButton")
    T.truthy(S.RollData.drops[id], "not before your pick")
    card.buttons.pass:Click()
    card:GetScript("OnMouseUp")(card, "RightButton")
    T.isnil(S.RollData.drops[id], "put away once picked")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)


T.test("rolls stack: a fifth drop waits its turn", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local ids = {}
    for i = 1, 5 do ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN }) end
    T.eq(#St.Shown(), 4); T.eq(St.Waiting(), 1)
    T.truthy(St.waiting:IsShown()); T.eq(St.waiting:GetText(), DaylightUI.L["%d more waiting"]:format(1))
    RW.AllPass(ids[1])
    tick(S, St.Settings().linger + 0.5)
    T.isnil(S.RollData.drops[ids[1]], "the finished one left")
    T.eq(St.Shown()[4].rollID, ids[5], "the fifth shows")
    T.eq(St.Waiting(), 0)
end)

T.test("rolls stack: twins sit together with a bracket", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local a = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local b = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    local a2 = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local order = St.Shown()
    T.eq(order[1].rollID, a); T.eq(order[2].rollID, a2); T.eq(order[3].rollID, b)
    T.eq(cardFor(S, a).dup:GetText(), DaylightUI.L["%d of %d"]:format(1, 2))
    T.truthy(St.brackets[1] and St.brackets[1]:IsShown(), "a bracket joins them")
    T.truthy(St.brackets[1]:GetAlpha() < 1, "it fades in with the cards, not at once")
    settle()
    T.near(St.brackets[1]:GetAlpha(), 1, 0.01, "then whole")
    RW.Win(a, "Bram Holloway"); RW.Win(a2, "Bram Holloway")
    tick(S, St.Settings().linger + 2); settle()
    T.falsy(St.brackets[1]:IsShown(), "gone with its cards")
end)

T.test("rolls stack: a finished roll stays for its linger, longer under the mouse", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91); RW.Win(id, "Bram Holloway")
    tick(S, 4.9)
    T.truthy(S.RollData.drops[id], "still up")
    local card = cardFor(S, id)
    stub.MouseEnter(card)
    tick(S, 3)
    T.truthy(S.RollData.drops[id], "held under the mouse")
    stub.MouseLeave(card)
    tick(S, 0.3)
    T.isnil(S.RollData.drops[id], "gone once the mouse leaves")
end)

T.test("rolls stack: an expired roll leaves", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    tick(S, 60 + S.RollData.GRACE + 0.3)
    T.eq(card.sum:GetText(), S.RollCard.TEXT.noResult)
    tick(S, S.RollStack.Settings().linger + 0.3)
    T.isnil(S.RollData.drops[id])
end)

T.test("rolls stack: in a fight a pick shows at once", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    stub.EnterCombat()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    RW.Pick(id, "Bram Holloway", "need")
    T.near(card.tickBars[1]:GetHeight(), 8, 0.5, "Bram's pip, at once")
    card.buttons.pass:Click()
    T.eq(S.RollData.drops[id].mine, "pass")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)




-- Seen in game: clicking a roll folded that card's buttons, the cards above
-- slid down under the mouse, and the next click landed on the wrong card.
-- The button row now folds only once the mouse is off the rolls, and a
-- finished roll waits for the mouse to move off too.
T.test("rolls stack: nothing moves under the mouse while you roll", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local ids = {}
    for i = 1, 3 do ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (980 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN }) end
    local cards = {}
    for i = 1, 3 do cards[i] = cardFor(S, ids[i]) end
    settle()
    local function spots()
        local out = {}
        for i = 1, 3 do out[i] = { cards[i].y, cards[i]:GetHeight() } end
        return out
    end
    local before = spots()
    St.frame.__over = true
    cards[1].buttons.greed:Click()
    tick(S, 1); settle()
    local after = spots()
    for i = 1, 3 do
        T.near(after[i][1], before[i][1], 0.5, "card " .. i .. " stays put after the click")
        T.near(after[i][2], before[i][2], 0.5, "card " .. i .. " keeps its size")
    end
    T.near(cards[1].buttons.greed:GetAlpha(), 0, 0.01, "your buttons gone")
    T.eq(S.RollData.drops[ids[1]].mine, "greed", "the pick is taken")
    -- A roll ending under the mouse waits to open, and doesn't leave.
    RW.Pick(ids[2], "Bram Holloway", "need"); RW.Roll(ids[2], "Bram Holloway", 70); RW.Win(ids[2], "Bram Holloway")
    tick(S, St.Settings().linger + 2); settle()
    T.truthy(S.RollData.drops[ids[2]], "a finished roll stays while the mouse is on the rolls")
    -- The mouse leaves: the finished roll goes.
    St.frame.__over = nil
    tick(S, 0.2); settle()
    T.isnil(S.RollData.drops[ids[2]], "the finished roll leaves once the mouse is off")
    T.near(cards[1].buttonBox:GetHeight(), 0, 0.01, "and the picked card's button row folds")
    T.near(cards[1]:GetHeight(), S.RollCard.Height(cards[1], cards[1].look), 0.01, "to its new size")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls stack: the top card folds at once after a pick, the mouse on it", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    RW.Drop({ name = "Item 1", link = "|cffa335ee|Hitem:991|h[Item 1]|h|r", players = SEVEN })
    local id = RW.Drop({ name = "Item 2", link = "|cffa335ee|Hitem:992|h[Item 2]|h|r", players = SEVEN })
    local card = cardFor(S, id)
    T.eq(St.Cards()[#St.Cards()], card, "the last card, nothing beyond it")
    St.frame.__over = true
    card.buttons.greed:Click()
    settle()
    for kind, b in pairs(card.buttons) do if b:IsShown() then T.near(b:GetAlpha(), 0, 0.01, kind .. " gone") end end
    T.near(card.buttonBox:GetHeight(), 0, 0.01, "nothing beyond it to slide, so it folds")
    St.frame.__over = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: a leaving card faded where it stood while the next card slid
-- over it, the two drawn through each other.
T.test("rolls stack: a leaving card fades fast and keeps its level", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local a = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local b = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    local leaving, staying = cardFor(S, a), cardFor(S, b)
    local own = leaving:GetFrameLevel()
    -- The client lifts a child up to its parent's level once the parent's
    -- level moves (a guess from the card seen dark in game: its background
    -- drew over the words after being reused).
    local setLevel = leaving.SetFrameLevel
    leaving.SetFrameLevel = function(self, l)
        setLevel(self, l)
        for _, kid in ipairs({ self:GetChildren() }) do
            if kid:GetFrameLevel() <= l then kid:SetFrameLevel(l + 1) end
        end
    end
    local shell = DaylightUI.Style.GetShell(leaving)
    local faded
    local real = DaylightUI.Motion.AlphaTo
    DaylightUI.Motion.AlphaTo = function(region, to, dur, hide)
        if region == leaving and to == 0 then faded = dur end
        return real(region, to, dur, hide)
    end
    S.RollData.Remove(a)
    St.Layout()
    DaylightUI.Motion.AlphaTo = real
    T.eq(faded, DaylightUI.Motion.FAST, "fades fast")
    T.eq(leaving:GetFrameLevel(), own, "its level stays put")
    -- Back from the spares for a new roll, it's level with the others again.
    RW.Drop({ name = "Item 9", link = "|cffa335ee|Hitem:999|h[Item 9]|h|r", players = SEVEN })
    St.Layout()
    own = leaving:GetFrameLevel()
    T.truthy(shell:GetFrameLevel() < own, "its background back under its words")
    T.truthy(shell.over:GetFrameLevel() > own, "its rounded corners back over them")
end)

T.test("rolls stack: cards come back after PLAYER_ENTERING_WORLD", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.Advance(20)
    for k in pairs(S.RollData.drops) do S.RollData.drops[k] = nil end
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    local d = S.RollData.drops[id]
    T.truthy(d, "back")
    T.near(d.start + d.duration - GetTime(), 40, 0.5)
    T.truthy(cardFor(S, id), "with its card")
end)

T.test("rolls stack: no driver while nothing is open", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    T.truthy(St.frame:GetScript("OnUpdate"), "running while a roll is up")
    RW.AllPass(id)
    tick(S, St.Settings().linger + 0.5)
    T.isnil(St.frame:GetScript("OnUpdate"), "stopped")
end)

T.test("rolls stack: follows the Loot Rolls handle's scale", function()
    local S, RW = rollsLogin()
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local want = DaylightUI.Movers.Scale("game.GroupLootContainer")
    T.near(S.RollStack.frame:GetScale(), want, 0.001)
    local gm = false
    for _, spec in ipairs(DaylightUI.GameMovers.FRAMES) do
        if spec.name == "GroupLootContainer" then
            for _, n in ipairs(spec.pieces) do if n == "DaylightUIRollStack" then gm = true end end
        end
    end
    T.truthy(gm, "a piece of the Loot Rolls handle, so its wheel and the master Scale reach it")
end)

T.test("rolls stack: grow down puts new rolls under the handle", function()
    local S, RW = rollsLogin()
    DaylightUI:Set("Skins", "rolls.grow", "down")
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local point = S.RollStack.frame:GetPoint(1)
    T.eq(point, "TOP")
    DaylightUI:Set("Skins", "rolls.grow", "up")
    stub.RunTimers()
    T.eq((S.RollStack.frame:GetPoint(1)), "BOTTOM")
end)

T.test("rolls stack: the game's popup clicks pass through where no card sits", function()
    local S, RW = rollsLogin()
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    T.eq(S.RollStack.frame:IsMouseEnabled(), false, "the stack's own frame takes no mouse")
end)
T.test("rolls options: every setting changes the window", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RW.Pick(id, "Doran Ashby", "pass"); RW.Pick(id, "Bram Holloway", "need"); RW.Pick(id, "Mira Calloway", "need")
    local St = S.RollStack
    local card = St.Cards()[1]
    local function set(key, v) DaylightUI:Set("Skins", "rolls." .. key, v); stub.RunTimers() end
    set("width", 360); T.near(card:GetWidth(), 360, 0.5, "width")
    set("buttonWords", false); T.eq(card.buttons.need.text:GetText(), "", "button words")
    set("icons", "game"); T.eq(card.buttons.need.icon:GetAtlas(), "lootroll-toast-icon-need-up", "the game's icons")
    set("buttonSize", 36); T.eq(card.buttons.need:GetHeight(), 36, "button size")
    set("timerText", false); T.falsy(card.time:IsShown(), "seconds left")
    set("qualityLine", false); T.falsy(card.line:IsShown(), "quality line")
    RW.Roll(id, "Bram Holloway", 50); stub.RunTimers()
    T.eq(onLine(card, "Doran"), "pass", "a pass has its line")
    set("showPass", false)
    T.isnil(onLine(card, "Doran"), "a pass left out")
    set("showPass", true)
    set("grow", "down"); T.eq((St.frame:GetPoint(1)), "TOP", "grow direction")
    set("spacing", 12)
    RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    set("maxShown", 1); T.eq(#St.Shown(), 1); T.eq(St.Waiting(), 1, "max shown")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls options: the page and its sample", function()
    local S = rollsLogin()
    local page
    for _, p in ipairs(S.OPTIONS and S.OPTIONS.pages or {}) do if p.id == "rolls" then page = p end end
    T.truthy(page, "an options page")
    local keys = {}
    for _, g in ipairs(page.groups) do for _, it in ipairs(g.items) do if it.key then keys[it.key] = it end end end
    for key in pairs(S.DEFAULTS.rolls) do T.truthy(keys["rolls." .. key], "a row for rolls." .. key) end
    local s = S.RollSample.New(UIParent)
    local h = s.Refresh(400, 600)
    T.truthy(h > 100, "it has a height")
    for _, part in ipairs(s.Parts()) do
        T.truthy(part.region, "a part's region")
        for _, k in ipairs(part.keys) do T.truthy(keys[k], "the part's key is a row: " .. k) end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

local function testOn(on)
    DaylightUI.testMode = on
    DaylightUI.Fire("TestModeChanged", on)
    stub.RunTimers()
end

local function testPart()
    for _, p in ipairs(DaylightUI.TestBox.parts) do if p.key == "rolls" then return p end end
end

T.test("rolls test mode: the sample rolls stand in the real stack and leave with test mode", function()
    local S = rollsLogin()
    local St = S.RollStack
    T.truthy(testPart(), "Loot rolls is a test mode part")
    T.eq(#St.Shown(), 0)
    testOn(true)
    T.eq(#St.Shown(), 3, "the three made-up rolls")
    T.truthy(St.frame:IsShown(), "the stack is up")
    for _, card in ipairs(St.Cards()) do T.truthy(card.drop.sample, "every card is a sample") end
    T.eq(St.Cards()[1].drop.twin[1], 1, "the two rings stand next to each other")
    T.eq(St.Cards()[2].drop.twin[2], 2)
    T.eq(next(S.RollData.drops), nil, "no roll data was made")
    testOn(false)
    T.eq(#St.Shown(), 0, "gone with test mode")
    local d = DaylightUI.Motion.Driver()
    if d then stub.RunOnUpdate(d, 1) end
    T.falsy(St.frame:IsShown(), "the stack hides once its cards have faded")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls test mode: its box choice, the feature's switch and the controller UI", function()
    local S = rollsLogin()
    local St = S.RollStack
    testOn(true)
    DaylightUI.SetTestPartShown("rolls", false)
    stub.RunTimers()
    T.eq(#St.Shown(), 0, "unticked in the box")
    DaylightUI.SetTestPartShown("rolls", true)
    T.eq(#St.Shown(), 3)
    DaylightUI.testMode = false
    InputUtil = InputUtil or {}
    local was = InputUtil.IsGamepadUIEnabled
    InputUtil.IsGamepadUIEnabled = function() return true end
    T.falsy(testPart().available(), "no part while the game's own controller window rolls")
    testOn(true)
    T.eq(#St.Shown(), 0, "none over the controller UI")
    InputUtil.IsGamepadUIEnabled = was
    testOn(false)
    local off = rollsLogin({ enabled = false })
    T.falsy(testPart().available(), "no part with the roll window switched off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls test mode: a sample can't become a real roll, and its timer holds", function()
    local S = rollsLogin()
    local St = S.RollStack
    local rolled = {}
    S.RollCard.roll = function(id, kind) rolled[#rolled + 1] = { id, kind } end
    testOn(true)
    local open = St.Cards()[2]
    for _, kind in ipairs({ "need", "greed", "pass" }) do
        local b = open.buttons and open.buttons[kind]
        if b and b.Click then b:Click() end
    end
    T.eq(#rolled, 0, "no button reaches the game")
    local d = open.drop
    local t0 = GetTime()
    St.Tick(t0 + 500)
    T.truthy(d.start + d.duration > t0 + 500, "the sample's clock stands still")
    T.eq(next(S.RollData.drops), nil)
    testOn(false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls test mode: a real roll ends the sample at once, and a fight keeps it away", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    testOn(true)
    T.eq(#St.Shown(), 3)
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    stub.RunTimers()
    local shown = St.Shown()
    T.eq(#shown, 1, "only the real roll")
    T.eq(shown[1].rollID, id)
    T.falsy(shown[1].sample)
    RW.Pick(id, "Mira Calloway", "need")
    RollOnLoot(id, 1)
    S.RollData.Remove(id)
    stub.RunTimers()
    T.eq(#St.Shown(), 3, "back once the real roll is gone, test mode still on")
    stub.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.eq(#St.Shown(), 0, "none in a fight")
    stub.combat = false
    testOn(false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Fixes from the review.
T.test("rolls stack: a roll still waiting on your pick always shows", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local ids = {}
    for i = 1, 5 do ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN }) end
    for i = 1, 4 do cardFor(S, ids[i]).buttons.greed:Click() end
    local shown = {}
    for _, d in ipairs(St.Shown()) do shown[d.rollID] = true end
    T.truthy(shown[ids[5]], "the fifth, not picked yet, takes a place before picked ones still rolling")
    T.eq(#St.Shown(), 4)
end)

T.test("rolls card: cancelling the game's bind box keeps your buttons", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, bop = true, players = SEVEN })
    local card = cardFor(S, id)
    card.buttons.need:Click()
    T.eq(RW.confirming, id, "the game asks first: it binds")
    settle()
    T.truthy(card.buttonBox:GetHeight() > 0, "the buttons stay until the game takes the pick")
    T.eq(card.buttons.need.active, true, "Need shows as pressed")
    card.buttons.greed:Click()
    T.eq(RW.rolled[2].id, 2, "you can pick again after saying no")
    RW.Confirm(id)
    local d = S.RollData.drops[id]
    T.eq(d.mine, "greed"); T.falsy(d.timedOut)
    settle()
    T.near(card.buttons.need:GetAlpha(), 0, 0.01, "gone once the game took it")
    T.near(card.buttonBox:GetHeight(), 0, 0.01, "and folded")
end)

T.test("rolls data: your own line from the game wins over what you pressed", function()
    local S, RW = rollsLogin()
    local D = S.RollData
    local id = RW.Drop({ name = "Band of Accuria", link = RING, bop = true, players = SEVEN })
    D.Press(id, "need")
    stub.FireEvent("CANCEL_LOOT_ROLL", id)    -- time ran out with the bind box still open
    RW.Pick(id, "Mira Calloway", "pass")
    T.eq(D.drops[id].mine, "pass")
end)

-- Two copies whose history keys run the other way from their roll ids: the first
-- guess pairs them backwards. Your pick and the win on one copy must not end the
-- other, which you haven't rolled on yet.
local function crossedTwins(history)
    local S, RW = rollsLogin({ history = history })
    local a = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN, announce = false })
    local b = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN, announce = false })
    RW.Announce(b); RW.Announce(a)
    T.eq(S.RollData.drops[a].historyID, RW.drops[b].historyID, "the first guess pairs them backwards")
    return S, RW, a, b
end

for _, history in ipairs({ true, false }) do
    local how = history and "history" or "chat only"
    T.test("rolls data: crossed twins, winning one leaves the other open (" .. how .. ")", function()
        local S, RW, a, b = crossedTwins(history)
        local D = S.RollData
        RW.Pick(a, "Bram Holloway", "need"); RW.Pick(b, "Bram Holloway", "greed")
        cardFor(S, a).buttons.need:Click()
        T.eq(D.drops[a].mine, "need", "your pick stays on the card you clicked")
        T.isnil(D.drops[b].mine, "the other copy still waits on you")
        RW.Roll(a, "Mira Calloway", 40); RW.Roll(a, "Bram Holloway", 90)
        RW.Win(a, "Bram Holloway")
        T.eq(D.drops[a].done, true); T.eq(D.drops[a].winner, "Bram")
        T.falsy(D.drops[b].done, "the copy you haven't rolled on isn't over")
        T.isnil(D.drops[b].winner)
        T.eq(D.drops[b].players.Bram.pick, "greed", "Bram's pick on the other copy follows it")
        tick(S, 10)
        local card = cardFor(S, b)
        T.truthy(card, "its card is still up")
        T.truthy(card.buttons.need:IsShown(), "with its buttons")
        card.buttons.greed:Click()
        T.eq(D.drops[b].mine, "greed")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("rolls data: two copies' history records pair in order, whichever comes first", function()
    local S, RW = rollsLogin()
    local D = S.RollData
    local a = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local b = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    for _, id in ipairs({ a, b }) do D.drops[id].lootListKey, D.drops[id].encounterID, D.drops[id].historyID = nil, nil, nil end
    RW.drops[b].players[1].state = Enum.EncounterLootDropRollState.Greed
    stub.FireEvent("LOOT_HISTORY_UPDATE_DROP", 1, RW.drops[b].historyID)
    T.eq(D.drops[b].lootListKey, RW.drops[b].historyID, "the second record to the second copy")
    T.eq(D.drops[b].players.Bram.pick, "greed"); T.isnil(D.drops[a].players.Bram and D.drops[a].players.Bram.pick)
end)

T.test("rolls stack: a roll you already picked comes back after a reload", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    cardFor(S, id).buttons.need:Click()
    for k in pairs(S.RollData.drops) do S.RollData.drops[k] = nil end
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    local back
    for _, d in pairs(S.RollData.drops) do back = d end
    T.truthy(back, "back from the Loot History")
    T.eq(back.mine, "need", "with your pick")
    T.eq(back.name, "Band of Accuria")
    T.eq(#S.RollStack.Cards(), 1)
end)

T.test("rolls data: a picked roll rebuilt after a reload keeps the time it had left", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN, time = 180000 })
    cardFor(S, id).buttons.greed:Click()
    stub.Advance(60)
    for k in pairs(S.RollData.drops) do S.RollData.drops[k] = nil end
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    local back
    for _, d in pairs(S.RollData.drops) do back = d end
    T.truthy(back, "back from the Loot History")
    local left = back.start + back.duration - GetTime()
    T.truthy(left > 115 and left < 125, "about two minutes left, not " .. tostring(left))
end)

T.test("rolls data: a picked roll whose time ran out stays gone after a reload", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN, time = 180000 })
    cardFor(S, id).buttons.greed:Click()
    stub.Advance(400)
    for k in pairs(S.RollData.drops) do S.RollData.drops[k] = nil end
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    T.isnil(next(S.RollData.drops), "no card for a roll that is over")
end)

T.test("rolls stack: leaving the group ends every roll and its card leaves", function()
    local S, RW = rollsLogin()
    local a = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local b = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    cardFor(S, b).buttons.greed:Click()
    RW.LeaveGroup()
    T.eq(S.RollData.drops[a].done, true, "the roll waiting on you ended")
    T.eq(S.RollData.drops[b].done, true, "the roll you picked ended")
    T.eq(cardFor(S, a).sum:GetText(), S.RollCard.TEXT.leftGroup)
    tick(S, S.RollStack.Settings().linger + 0.5)
    T.isnil(next(S.RollData.drops), "no card stays")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The group breaks up while the client still counts you in it when GROUP_LEFT
-- comes: the roster clears only with the update after it.
T.test("rolls stack: a group that breaks up ends the roll once the roster clears", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Demonic Rune", link = RING, players = SEVEN })
    cardFor(S, id).buttons.pass:Click()
    stub.FireEvent("GROUP_LEFT", 1, "Party-1")      -- still listed as grouped
    stub.SetGroup(false)
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    T.eq(S.RollData.drops[id].done, true, "the roll ended")
    T.eq(cardFor(S, id).sum:GetText(), S.RollCard.TEXT.leftGroup)
    tick(S, S.RollStack.Settings().linger + 0.5)
    T.isnil(next(S.RollData.drops), "no card stays")
end)

-- The dungeon's group ends while you're still in your own party: its rolls die
-- with it, even though IsInGroup() with no category still says yes.
T.test("rolls stack: leaving the instance group ends its rolls while a home party remains", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Demonic Rune", link = RING, players = SEVEN })
    cardFor(S, id).buttons.pass:Click()
    local real = _G.IsInGroup
    _G.IsInGroup = function(category) return category ~= 2 end
    stub.FireEvent("GROUP_LEFT", 2, "Party-2")
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    _G.IsInGroup = real
    T.eq(S.RollData.drops[id].done, true, "the roll ended")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls data: after leaving the group a reload brings no roll back", function()
    local S, RW = rollsLogin()
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local b = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    cardFor(S, b).buttons.greed:Click()
    RW.LeaveGroup()
    for k in pairs(S.RollData.drops) do S.RollData.drops[k] = nil end
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    T.isnil(next(S.RollData.drops), "nothing rebuilt while you're not in a group")
end)

T.test("rolls stack: a right-click puts away a roll you've picked, never one waiting on you", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    card:GetScript("OnMouseUp")(card, "RightButton")
    T.truthy(S.RollData.drops[id], "still waiting on your pick")
    card.buttons.greed:Click()
    card:GetScript("OnMouseUp")(card, "RightButton")
    T.isnil(S.RollData.drops[id], "put away")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    T.isnil(next(S.RollData.drops), "a zone change doesn't bring it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls stack: if a card can't be drawn the game's popup comes back", function()
    local S, RW = rollsLogin()
    local fill = S.RollCard.Fill
    S.RollCard.Fill = function() error("broken") end
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    S.RollCard.Fill = fill
    T.truthy(#stub.errors > 0, "the error is reported")
    for k in pairs(stub.errors) do stub.errors[k] = nil end
    T.eq(_G.GroupLootFrame1:GetAlpha(), 1, "the game's popup in sight again")
    T.eq(_G.GroupLootFrame1:IsMouseEnabled(), true)
    T.eq(_G.GroupLootFrame1.LootButtonContainer.NeedButton:IsMouseEnabled(), true, "its buttons work")
end)

T.test("rolls data: two players with one first name keep their own rows", function()
    local S, RW = rollsLogin()
    local players = { { name = "Bram Holloway", class = "WARRIOR" }, { name = "Bram Stone", class = "MAGE" },
        { name = "Mira Calloway", class = "HUNTER", self = true } }
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = players })
    RW.Pick(id, "Bram Holloway", "need"); RW.Pick(id, "Bram Stone", "pass")
    local d, n = S.RollData.drops[id], 0
    for _ in pairs(d.players) do n = n + 1 end
    T.eq(n, 3, "two Brams")
    local picks = {}
    for _, p in pairs(d.players) do if p.name then picks[p.name] = p.pick end end
    T.eq(picks["Bram Holloway"], "need"); T.eq(picks["Bram Stone"], "pass")
end)
T.test("rolls card: a roll that ends while time is low stops its timer's pulse", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    stub.Advance(50)
    S.RollCard.Tick(card, GetTime())
    T.eq(card.timer.low, true)
    RW.AllPass(id)
    T.falsy(card.timer.low, "no longer low once done")
    T.eq(card.bar.fill:GetAlpha(), 1)
end)

T.test("rolls card: a reused card keeps no rows for players it no longer shows", function()
    local S, RW = rollsLogin()
    local card = S.RollCard.New(UIParent)
    local look = { settings = S.RollStack.Settings() }
    for i = 1, 3 do
        local players = {}
        for j = 1, 5 do players[j] = { name = "Player" .. i .. "x" .. j .. " Name", class = "MAGE" } end
        local id = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = players })
        for j = 1, 5 do RW.Pick(id, players[j].name, "greed") end
        S.RollCard.Fill(card, S.RollData.drops[id], look)
    end
    T.eq(kinds(card), "greed", "one line")
    T.falsy(lineOf(card, "greed"):find("Player1x", 1, true), "no names from an old roll")
    local n = 0
    for _ in pairs(card.groups) do n = n + 1 end
    T.truthy(n <= 5, "a line per pick kind, never more: " .. n)
end)
T.test("rolls stack: the stack stays on screen", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local room = 320
    St.Room = function() return room end
    local ids = {}
    for i = 1, 4 do ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN }) end
    cardFor(S, ids[1]).buttons.greed:Click()
    local total = 0
    for _, card in ipairs(St.Cards()) do total = total + S.RollCard.Height(card, card.look) + St.Settings().spacing end
    T.truthy(total <= room, "the cards fit the room: " .. total)
    T.truthy(#St.Cards() < 4, "the rest wait")
    T.truthy(St.waiting:IsShown()); T.eq(St.waiting:GetText(), DaylightUI.L["%d more waiting"]:format(4 - #St.Cards()))
    for _, card in ipairs(St.Cards()) do T.falsy(card.drop.mine, "rolls you still have to pick keep their place") end
    room = 2000
    St.Layout()
    T.eq(#St.Cards(), 4, "all four with room")
    T.truthy(St.frame:IsClampedToScreen(), "kept inside the screen as a last guard")
end)

T.test("rolls stack: a new roll raising the stack leaves every card's background under its buttons", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    -- Another addon's panel up in the same strata, so each new roll lifts the stack.
    local other = CreateFrame("Frame", nil, UIParent)
    other:SetFrameStrata("DIALOG")
    other:SetFrameLevel(50)
    local ids = {}
    for i = 1, 3 do
        ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN })
        other:SetFrameLevel(St.frame:GetFrameLevel() + 20)
    end
    tick(S, 1); settle()
    for i, card in ipairs(St.Cards()) do
        local shell = DaylightUI.Style.GetShell(card)
        T.truthy(shell:GetFrameLevel() < card:GetFrameLevel(), "card " .. i .. ": background under the card")
        T.truthy(card.buttons.need:GetFrameLevel() > shell:GetFrameLevel(), "card " .. i .. ": buttons over the background")
        T.truthy(card.groupBox:GetFrameLevel() > shell:GetFrameLevel(), "card " .. i .. ": pick lines over the background")
    end
end)

T.test("rolls card: a button left faded comes back on the next fill of an unpicked roll", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local id = RW.Drop({ name = "Traveler's Helm", link = RING, players = SEVEN })
    tick(S, 1); settle()
    local card = cardFor(S, id)
    local b = card.buttons.need
    -- Faded with a goal left behind and nothing running toward it.
    b:SetAlpha(0)
    b.__duiAlphaKey.goal = 1
    RW.Pick(id, "Bram Holloway", "need")
    tick(S, 1); settle()
    T.eq(b:GetAlpha(), 1, "back in sight")
    T.truthy(b:IsMouseEnabled(), "and clickable")
end)

-- A battleground or raid roll: forty players.
local function forty()
    local list = {}
    for i = 1, 40 do list[i] = { name = "Player" .. i .. " Name", class = "MAGE", self = i == 33 or nil } end
    return list
end

T.test("rolls card: a forty player roll keeps you among the few shown", function()
    local S, RW = rollsLogin()
    local players = forty()
    local id = RW.Drop({ name = "Item 1", link = "|cffa335ee|Hitem:901|h[Item 1]|h|r", players = players })
    for i = 1, 19 do RW.Pick(id, players[i].name, "need") end
    RW.Pick(id, players[33].name, "greed")
    RW.Roll(id, players[1].name, 50)
    local card = S.RollCard.New(UIParent)
    S.RollCard.Fill(card, S.RollData.drops[id], { settings = S.RollStack.Settings() })
    T.truthy(card.groups.need.frame:GetHeight() <= S.RollCard.MAX_LINES * S.RollCard.LINE, "two rows at most")
    T.eq(onLine(card, DaylightUI.L["You"]), "greed", "you on your line")
    T.truthy(S.RollCard.Height(card, card.look) <= 200, "a forty player card stays small: " .. S.RollCard.Height(card, card.look))
end)

T.test("rolls stack: the mouse over a card changes nothing", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local ids = {}
    for i = 1, 2 do ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN }) end
    for i = 1, 2 do cardFor(S, ids[i]).buttons.greed:Click() end
    tick(S, 1); settle()
    local card = cardFor(S, ids[1])
    local h = card:GetHeight()
    for round = 1, 3 do
        stub.MouseEnter(card)
        tick(S, 0.2); settle()
        T.near(card:GetHeight(), h, 0.01, "hover " .. round .. ": the same card")
        stub.MouseLeave(card); card:GetScript("OnLeave")(card)
    end
end)

-- Whether anything on a frame, or inside it, takes the mouse.
local function takesMouse(f)
    if f:IsMouseEnabled() then return true end
    for _, child in ipairs({ f:GetChildren() }) do
        if child:IsShown() and takesMouse(child) then return true end
    end
    return false
end

-- Every card of the stack that is in sight but not one of its placed cards:
-- one fading out where it stood is fine, as long as nothing on it takes a
-- click meant for the card gliding into its spot.
local function strayCards(St)
    local placed, out = {}, {}
    for _, card in ipairs(St.Cards()) do placed[card] = true end
    for _, child in ipairs({ St.frame:GetChildren() }) do
        if child.buttons and not placed[child] and child:IsShown() and child:GetAlpha() > 0
            and (not child.leaving or takesMouse(child)) then
            out[#out + 1] = child
        end
    end
    return out
end

T.test("rolls stack: with room for two, three to five drops never leave a card over another", function()
    for n = 3, 5 do
        local S, RW = rollsLogin()
        local St = S.RollStack
        local one = RW.Drop({ name = "Item 0", link = "|cffa335ee|Hitem:900|h[Item 0]|h|r", players = SEVEN })
        St.Layout()
        local h = S.RollCard.Height(St.Cards()[1], St.Cards()[1].look)
        S.RollData.Remove(one)
        tick(S, 1); settle()
        local room = 2 * (h + St.Settings().spacing) + DaylightUI.Style.SIZE.small + St.Settings().spacing + 1
        St.Room = function() return room end
        local ids = {}
        -- All at once, the way a boss's loot comes, then out of order: a pick
        -- from someone else on the newest while the others wait.
        for i = 1, n do ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN }) end
        RW.Pick(ids[n], "Bram Holloway", "need")
        tick(S, 1); settle()
        T.eq(#St.Cards(), 2, n .. " drops: two fit")
        T.eq(#strayCards(St), 0, n .. " drops: only the placed cards show once settled")
        -- The mouse going over a card, and more picks from the group: each lays
        -- the stack out again.
        for round = 1, 3 do
            stub.MouseEnter(St.Cards()[1])
            T.eq(#strayCards(St), 0, n .. " drops, hover " .. round .. ": no card comes back over the others")
            stub.MouseLeave(St.Cards()[1]); St.Cards()[1]:GetScript("OnLeave")(St.Cards()[1])
            RW.Pick(ids[1], SEVEN[round].name, "greed")
            T.eq(#strayCards(St), 0, n .. " drops, pick " .. round .. ": no card comes back over the others")
        end
        -- Each placed card sits on its own row, under the next one.
        local cards = St.Cards()
        for i = 2, #cards do
            T.truthy(cards[i].y >= cards[i - 1].y + cards[i - 1]:GetHeight(), n .. " drops: card " .. i .. " clear of the one below")
        end
        -- Your buttons on a waiting roll still work.
        local drop = cards[1].drop
        cards[1].buttons.need:Click()
        T.truthy(drop.pending or drop.mine, n .. " drops: the press is taken")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)

-- OneForAll makes the game's roll popups draggable at its own login, which runs
-- after Daylight UI has quieted them: by their item picture (6.6 on), or the
-- whole popup (6.5). Unseen, right where the cards hang, a popup that takes the
-- mouse takes the clicks meant for Need and Greed and drags the game's roll
-- column instead; holding the button down long enough moved it out of the way.
T.test("rolls quiet: a popup another addon gave the mouse back takes none once a roll shows", function()
    local S, RW = rollsLogin()
    for i = 1, 4 do
        local f = _G["GroupLootFrame" .. i]
        f.IconFrame:EnableMouse(true)
        if i > 2 then f:EnableMouse(true) end
    end
    local ids = {}
    for i = 1, 5 do
        ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (960 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN })
    end
    local function check(when)
        for i = 1, 4 do
            local f = _G["GroupLootFrame" .. i]
            if f:IsShown() then
                T.eq(f:GetAlpha(), 0, when .. ": popup " .. i .. " unseen")
                T.eq(f.IconFrame:IsMouseEnabled(), false, when .. ": popup " .. i .. "'s item picture takes no click")
                T.eq(takesMouse(f), false, when .. ": nothing on popup " .. i .. " takes the mouse")
            end
        end
    end
    check("four popups up")
    -- The fifth roll's popup opens from the game's waiting list once a spot frees.
    RollOnLoot(ids[1], 2)
    T.truthy(_G.GroupLootFrame1:IsShown() and _G.GroupLootFrame1.rollID == ids[5], "the waiting roll got the freed popup")
    check("the waiting roll's popup")
    -- Your clicks go to the cards, and the game takes them.
    local card = cardFor(S, ids[2])
    card.buttons.greed:Click()
    T.eq(S.RollData.drops[ids[2]].mine, "greed")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- If the cards fail, the game's popups come back with the mouse on exactly what
-- had it, the other addon's handle too.
T.test("rolls quiet: giving the popups back turns on only what had the mouse", function()
    local S, RW = rollsLogin()
    local f = _G.GroupLootFrame1
    f.IconFrame:EnableMouse(true)
    f.Timer:EnableMouse(false)
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    T.eq(f.IconFrame:IsMouseEnabled(), false)
    S.RollStack.GiveBack()
    T.eq(f:GetAlpha(), 1)
    T.eq(f.IconFrame:IsMouseEnabled(), true, "the item picture as it was")
    T.eq(f.LootButtonContainer.GreedButton:IsMouseEnabled(), true, "the game's buttons work")
    T.eq(f.Timer:IsMouseEnabled(), false, "nothing that never had the mouse gets it")
end)

T.test("rolls card: a folded part is never sized 0 and hides its pieces", function()
    -- The game reads a size of 0 as no size: what hangs below it loses its place
    -- and the clipping stops, so a fold is a sliver, then hidden.
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    local sizes = {}
    local set = card.buttonBox.SetHeight
    card.buttonBox.SetHeight = function(self, h) sizes[#sizes + 1] = h; return set(self, h) end
    card.buttons.greed:Click()
    settle()
    for _, h in ipairs(sizes) do T.truthy(h > 0, "never 0: " .. tostring(h)) end
    for _, box in ipairs(card.boxes) do T.truthy(box:GetHeight() > 0, "no part at 0") end
end)

-- Whether a frame has a place on screen: every point leads, frame by frame, to
-- UIParent. A frame with no points has none, and nothing hung from it shows.
local function placed(f, seen)
    seen = seen or {}
    if f == UIParent then return true end
    if seen[f] or f:GetNumPoints() == 0 then return false end
    seen[f] = true
    for i = 1, f:GetNumPoints() do
        local _, rel = f:GetPoint(i)
        if not placed(rel or f:GetParent(), seen) then return false end
    end
    return true
end

T.test("rolls stack: the result stays on screen when the game's popups are all gone", function()
    -- The last pick ends the roll at once (seen in game): the game drops its last
    -- popup, hides its roll container and clears the container's points.
    local S, RW = rollsLogin()
    local St = S.RollStack
    local FIVE = {
        { name = "Faera Duskveil", class = "PRIEST" }, { name = "Saki Shimmergloom", class = "MAGE" },
        { name = "Kevin Shiver", class = "ROGUE" }, { name = "Adorias Ashvale", class = "HUNTER" },
        { name = "Raging Daylight", class = "WARRIOR", self = true },
    }
    local id = RW.Drop({ name = "Jouster's Wristguards", quality = 2, canNeed = false, players = FIVE })
    T.truthy(placed(St.frame), "on screen while the game's popup is up")
    for _, n in ipairs({ "Faera Duskveil", "Saki Shimmergloom", "Kevin Shiver", "Adorias Ashvale" }) do RW.Pick(id, n, "greed") end
    cardFor(S, id).buttons.greed:Click()
    T.falsy(_G.GroupLootContainer:IsShown(), "the game's container is gone")
    T.truthy(placed(St.frame), "still on screen after your pick")
    RW.Roll(id, "Saki Shimmergloom", 95); RW.Roll(id, "Raging Daylight", 5)
    RW.Win(id, "Saki Shimmergloom")
    tick(S, 1); settle()
    T.truthy(St.frame:IsShown()); T.truthy(placed(St.frame), "the result shows")
    T.truthy(onLine(cardFor(S, id), "Saki 95"), "with everyone's rolls")
end)

T.test("rolls stack: a moved Loot Rolls handle keeps the rolls at its spot", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    DaylightUI.DB.Positions()["game.GroupLootContainer"] = { 330, 147 }
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    cardFor(S, id).buttons.pass:Click()
    T.truthy(placed(St.frame), "on screen with the container gone")
    local point, rel, rp, x, y = St.frame:GetPoint(1)
    T.eq(point, "BOTTOM"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.near(x, 330, 0.5); T.near(y, 147 - 50, 0.5, "the bottom of the handle's first slot")
end)

T.test("rolls stack: in unlock mode the Loot Rolls handle stays one slot and the rolls follow it", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local key = "game.GroupLootContainer"
    DaylightUI.DB.Positions()[key] = { 330, 147 }
    T.truthy(DaylightUI.Movers.Unlock())
    local h = DaylightUI.Movers.Handle(key)
    T.truthy(h and h:IsShown(), "the handle is up")
    for i = 1, 3 do RW.Drop({ name = "Band of Accuria " .. i, link = RING, players = SEVEN }) end
    T.near(_G.GroupLootContainer:GetHeight(), 300, 0.5, "the game's container grew a slot per popup")
    DaylightUI.Movers.PlaceHandle(DaylightUI.Movers.Get(key), h)
    T.near(h:GetHeight(), 100, 0.5, "the handle stays the first slot, where the rolls hang")
    local _, _, _, hx, hy = h:GetPoint(1)
    local _, _, _, x, y = St.frame:GetPoint(1)
    T.near(x, hx, 0.5); T.near(y, hy - 50, 0.5, "the rolls start at the handle's bottom")
    -- Dragged: the rolls come along each frame, not on the next roll change.
    -- The fake game has no layout, so the handle is told where it is.
    h.GetCenter = function() return UIParent:GetWidth() / 2 - 200, UIParent:GetHeight() / 2 + 40 end
    h:GetScript("OnDragStart")(h)
    h:GetScript("OnUpdate")(h, 0.016)
    _, _, _, x, y = St.frame:GetPoint(1)
    T.near(x, -200, 0.5); T.near(y, 40 - 50, 0.5, "the rolls follow while it's dragged")
    h:GetScript("OnDragStop")(h)
    stub.RunTimers()
    local saved = DaylightUI.DB.Positions()[key]
    _, _, _, x, y = St.frame:GetPoint(1)
    T.near(x, saved[1], 0.5); T.near(y, saved[2] - 50, 0.5, "and stay at the spot it was dropped on")
    DaylightUI.Movers.Lock()
end)

T.test("rolls stack: an unmoved Loot Rolls handle stands over where the rolls hang", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local key = "game.GroupLootContainer"
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    T.truthy(DaylightUI.Movers.Unlock())
    local h = DaylightUI.Movers.Handle(key)
    local _, _, _, hx, hy = h:GetPoint(1)
    local _, _, _, x, y = St.frame:GetPoint(1)
    T.near(x, hx, 0.5); T.near(y, hy - h:GetHeight() / 2, 0.5)
    DaylightUI.Movers.Lock()
end)

T.test("rolls stack: the last roll fades out before the stack hides", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91); RW.Win(id, "Bram Holloway")
    settle()
    tick(S, St.Settings().linger + 0.2)
    T.isnil(S.RollData.drops[id], "the roll left")
    T.truthy(St.frame:IsShown(), "the stack stays up while its card fades")
    T.truthy(card:IsShown() and card:GetAlpha() > 0, "the card is still fading")
    settle()
    T.near(card:GetAlpha(), 0, 0.01, "faded out")
    T.falsy(St.frame:IsShown(), "then the stack hides")
end)

-- The game's "You won" toast (LOOT_ITEM_ROLL_WON): AlertFrame_ShowNewAlert and a
-- loot toast the way AlertFrames.lua and LootWonAlertFrame_SetUp leave it.
local function gameToasts()
    _G.LootAlertSystem, _G.MoneyWonAlertSystem = {}, {}
    _G.AlertFrame_ShowNewAlert = function(f) f:Show(); f.animIn:Play() end
end
local function lootToast(link, roll)
    local t = CreateFrame("Button", nil, UIParent)
    t:Hide()
    t.queue = LootAlertSystem
    t.animIn, t.waitAndAnimOut = t:CreateAnimationGroup(), t:CreateAnimationGroup()
    t.RollTypeIcon, t.RollValue = t:CreateTexture(), t:CreateFontString()
    t.RollTypeIcon:SetShown(roll ~= nil); t.RollValue:SetShown(roll ~= nil)
    t.hyperlink = link
    return t
end

T.test("rolls stack: the game's won toast stays away while the card shows the win", function()
    local S, RW = rollsLogin({ before = gameToasts })
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    cardFor(S, id).buttons.greed:Click()
    RW.Roll(id, "Mira Calloway", 77)
    RW.Win(id, "Mira Calloway")
    tick(S, 0.5)
    local won = lootToast(RING, 77)
    AlertFrame_ShowNewAlert(won)
    T.falsy(won:IsShown(), "the card already says you won: no second box over it")
    -- A toast for an item no card shows, or plain loot, is the game's as always.
    local other = lootToast(ROBE, 50)
    AlertFrame_ShowNewAlert(other)
    T.truthy(other:IsShown(), "a roll no card holds keeps its toast")
    local plain = lootToast(RING, nil)
    AlertFrame_ShowNewAlert(plain)
    T.truthy(plain:IsShown(), "looted, not rolled: the toast stays")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls stack: with the roll window off the won toast stays", function()
    local _, RW = rollsLogin({ enabled = false, before = gameToasts })
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    RollOnLoot(id, 2)
    RW.Win(id, "Mira Calloway")
    local won = lootToast(RING, 77)
    AlertFrame_ShowNewAlert(won)
    T.truthy(won:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- DaylightUI.API 1.13: another addon finds the roll cards, hears them come
-- and go, and paints them.
T.test("rolls api: a card is told to plugins, found by its roll and painted", function()
    local S, RW = rollsLogin()
    local API = DaylightUI.API
    local me = API.For("Lootbook")
    local log, calls = {}, {}
    for _, ev in ipairs({ "FrameMade", "FrameUnitChanged", "FrameRemoved" }) do
        me.On(ev, function(kind, _, unit) if kind == "rollcard" then log[#log + 1] = ev .. ":" .. tostring(unit) end end)
    end
    T.truthy(me.Paint("rollcard", function(_, parts, info)
        calls[#calls + 1] = { parts = parts, info = info }
        parts.line:SetVertexColor(0, 1, 0, 1)
        parts.name:SetTextColor(0, 1, 0)
    end, { owns = { "line", "name" } }))
    T.eq(API.GetFrame("rolls"), S.RollStack.frame, "the cards' holder by name")
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    T.eq(API.GetRollCard(id), card, "found by the game's roll id")
    T.eq(log[1], "FrameMade:" .. id)
    local last = calls[#calls]
    T.truthy(last, "painted")
    T.eq(last.parts.card, card)
    T.eq(last.parts.name, card.name)
    T.eq(last.parts.buttons.need, card.buttons.need)
    T.eq(last.info.rollID, id)
    T.eq(last.info.link, RING)
    T.eq(#last.info.players, 7, "the whole group")
    T.eq(rgbOf(card.name)[2], 1, "a claimed name keeps the plugin's color")
    -- Picks and rolls repaint it, with the list's rows once it opens.
    card.buttons.need:Click()
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 91); RW.Win(id, "Bram Holloway")
    last = calls[#calls]
    T.eq(last.info.done, true)
    T.eq(last.info.winner, "Bram Holloway")
    T.truthy(#last.parts.rows > 0, "the pick lines")
    T.eq(last.parts.rows[1].kind, "need", "Need first")
    -- Gone once it leaves.
    tick(S, S.RollStack.Settings().linger + 0.5)
    T.isnil(API.GetRollCard(id), "not found after it left")
    T.eq(log[#log], "FrameRemoved:" .. id)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls api: a painter that stops gives the card its own colors back", function()
    local S, RW = rollsLogin()
    local me = DaylightUI.API.For("Lootbook")
    local id = RW.Drop({ name = "Band of Accuria", link = RING, quality = 4, players = SEVEN })
    local card = cardFor(S, id)
    local own = rgbOf(card.name)
    local h = me.Paint("rollcard", function(_, parts) parts.name:SetTextColor(0, 1, 0) end, { owns = { "name" } })
    T.eq(rgbOf(card.name)[2], 1, "painted on a card already up")
    DaylightUI.API.Off(h)
    T.eq(rgbOf(card.name)[1], own[1]); T.eq(rgbOf(card.name)[2], own[2])
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls api: the options page's sample cards are previews, never found", function()
    local S = rollsLogin()
    local made = {}
    DaylightUI.API.On("FrameMade", function(kind, f, _, isPreview) if kind == "rollcard" then made[f] = isPreview end end)
    local sample = S.RollSample.New(UIParent)
    sample.Refresh(300, 400)
    local n = 0
    for _, isPreview in pairs(made) do n = n + 1; T.eq(isPreview, true) end
    T.eq(n, 2)
    T.isnil(DaylightUI.API.GetRollCard(-1))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- In a raid every player's pick sends a Loot History update and a chat line;
-- each one used to fill every card on screen again.
T.test("rolls speed: a pick on one roll fills only its own card again", function()
    local S, RW = rollsLogin()
    local ids = {}
    for i = 1, 4 do ids[i] = RW.Drop({ name = "Item " .. i, link = "|cffa335ee|Hitem:" .. (900 + i) .. "|h[Item " .. i .. "]|h|r", players = SEVEN }) end
    local fills, others = 0, 0
    local Fill = S.RollCard.Fill
    S.RollCard.Fill = function(card, drop, look)
        if drop.rollID == ids[4] then fills = fills + 1 else others = others + 1 end
        return Fill(card, drop, look)
    end
    RW.Pick(ids[4], "Bram Holloway", "need")
    RW.Pick(ids[4], "Tomas Reed", "greed")
    S.RollCard.Fill = Fill
    T.truthy(fills > 0, "the picked roll's card is filled")
    T.eq(others, 0, "the other three cards are left as they are")
    local d = S.RollData.drops[ids[4]]
    T.eq(d.players[(S.RollChat.Names("Tomas Reed"))].pick, "greed")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls speed: the stack reads its settings once, not every frame", function()
    local S, RW = rollsLogin()
    RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local DUI = DaylightUI
    local gets, Get = 0, DUI.Get
    DUI.Get = function(self, scope, ...)
        if scope == "Skins" then gets = gets + 1 end
        return Get(self, scope, ...)
    end
    tick(S, 1)   -- ten frames
    DUI.Get = Get
    T.eq(gets, 0, "no setting read while the roll only ticks")
    DUI:Set("Skins", "rolls.linger", 9)
    stub.RunTimers()
    T.eq(S.RollStack.Settings().linger, 9, "a changed setting is read again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("rolls speed: reading a loot line makes no table per pattern", function()
    local S = rollsLogin()
    local line = "You receive loot: |cff9d9d9d|Hitem:2589|h[Linen Cloth]|h|rx2."
    S.RollChat.Parse(line)
    local KB = require("helpers").garbageMadeBy(function() S.RollChat.Parse(line) end, 200)
    T.truthy(KB < 4, "about nothing per plain loot line, got " .. KB .. " KB for 200")
end)


-- The game's bind box asks before it takes the pick: say no and the
-- buttons must still be there to press.
T.test("rolls card: while the game's bind box asks, the buttons stay in reach", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, bop = true, players = SEVEN })
    local card = cardFor(S, id)
    card.buttons.need:Click()
    settle()
    for _, kind in ipairs({ "need", "greed", "pass" }) do
        local b = card.buttons[kind]
        T.near(b:GetAlpha(), 1, 0.01, kind .. " still shows")
        T.truthy(b:IsMouseEnabled(), kind .. " still takes a click")
    end
    RW.Confirm(id)
    settle()
    T.near(card.buttons.greed:GetAlpha(), 0, 0.01, "gone once the game took it")
end)

-- A pick the game took counts before its own chat line arrives.
T.test("rolls card: your pick shows before the game's chat line", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    S.RollData.Press(id, "greed")
    settle()
    T.truthy((card.sum:GetText() or ""):find(_G.GREED or "Greed", 1, true), "the line says Greed: " .. tostring(card.sum:GetText()))
    T.near(card.buttons.need:GetAlpha(), 0, 0.01, "the buttons go")
end)


-- Seen in game: a new roll's card came up with no buttons at all. A card is
-- reused: the buttons gone on its last roll must come back whole for the next.
T.test("rolls stack: a reused card shows its buttons for the next roll", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local function round(n)
        local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
        local card = cardFor(S, id)
        settle()
        for _, kind in ipairs({ "need", "greed", "pass" }) do
            T.near(card.buttons[kind]:GetAlpha(), 1, 0.01, "round " .. n .. ": " .. kind .. " shows")
            T.truthy(card.buttons[kind]:IsMouseEnabled(), "round " .. n .. ": " .. kind .. " takes a click")
            T.truthy(card.buttons[kind]:IsVisible(), "round " .. n .. ": " .. kind .. " is drawn")
        end
        T.truthy(card.buttonBox:GetHeight() > 1, "round " .. n .. ": the row is open")
        card.buttons.greed:Click()
        settle()
        T.near(card.buttons.need:GetAlpha(), 0, 0.01, "round " .. n .. ": gone after the pick")
        RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 90)
        RW.Win(id, "Bram Holloway")
        tick(S, St.Settings().linger + 2)
        settle()
    end
    for n = 1, 3 do round(n) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)


-- Seen in game: a new roll came up with an empty band where its buttons
-- should be, after cards had left. Moving a leaving card's level let its own
-- background draw over its buttons; only the stack's raise moves it now.
T.test("rolls stack: a card leaves and comes back at the same level", function()
    local S, RW = rollsLogin()
    local St = S.RollStack
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    local own = card:GetFrameLevel()
    local moved = false
    local set = card.SetFrameLevel
    card.SetFrameLevel = function(self, l) if l ~= own then moved = true end; return set(self, l) end
    card.buttons.greed:Click()
    RW.Pick(id, "Bram Holloway", "need"); RW.Roll(id, "Bram Holloway", 90)
    RW.Win(id, "Bram Holloway")
    tick(S, St.Settings().linger + 2); settle()
    local again = cardFor(S, RW.Drop({ name = "Fresh", link = RING, players = SEVEN }))
    T.eq(again, card, "the same card, reused")
    T.falsy(moved, "nothing of Daylight UI's sets its level")
    T.truthy(DaylightUI.Style.GetShell(again):GetFrameLevel() < again:GetFrameLevel(), "its background under it")
end)

T.test("rolls lines: a click on the item's name opens them early, again shuts them", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Band of Accuria", link = RING, players = SEVEN })
    local card = cardFor(S, id)
    RW.Pick(id, "Bram Holloway", "need")
    tick(S, 0.2); settle()
    T.eq(kinds(card), "")
    stub.MouseEnter(card.nameHit); stub.MouseLeave(card.nameHit)
    T.eq(kinds(card), "", "hovering opens nothing")
    card.nameHit:GetScript("OnMouseUp")(card.nameHit, "LeftButton")
    T.eq(kinds(card), "need", "open early")
    T.truthy(card.groupBox:GetHeight() > 0 or card.groupBox.goal > 0)
    card.nameHit:GetScript("OnMouseUp")(card.nameHit, "LeftButton")
    T.eq(kinds(card), "", "shut again")
    card.buttons.pass:Click()
    card.nameHit:GetScript("OnMouseUp")(card.nameHit, "RightButton")
    tick(S, 0.5); settle()
    T.falsy(card:IsShown() and card.drop and card.drop.rollID == id, "a right-click on the name still puts it away")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's roll icon (GroupLootFrame.xml) asks GetLootRollItemLink at the
-- moment of the click and hands it to HandleModifiedItemClick (Mainline
-- ItemButtonTemplate.lua): Ctrl opens the dressing room. Its OnUpdate runs
-- CursorOnUpdate, so holding Ctrl over it shows the try-on cursor. Here the
-- link isn't known yet when the roll starts, only later, as with an item the
-- client hasn't cached.
T.test("rolls card: Ctrl-clicking the item opens the dressing room", function()
    local S, RW = rollsLogin()
    local gameLink = _G.GetLootRollItemLink
    local known = false
    _G.GetLootRollItemLink = function(rollID) if known then return gameLink(rollID) end end
    local id = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    tick(S, 0.5); settle()
    known = true
    local card = cardFor(S, id)
    T.truthy(card, "the roll has a card")
    local tried, cursor
    local was = { _G.HandleModifiedItemClick, _G.DressUpLink, _G.ShowInspectCursor, _G.ResetCursor }
    _G.DressUpLink = function(link) tried = link; return true end
    _G.HandleModifiedItemClick = function(link)
        if not link then return false end
        if IsModifiedClick("DRESSUP") then return DressUpLink(link) end
        return false
    end
    _G.ShowInspectCursor = function() cursor = "inspect" end
    _G.ResetCursor = function() cursor = "normal" end
    stub.ctrl = true
    stub.MouseEnter(card.icon); card.icon:GetScript("OnEnter")(card.icon)
    T.eq(cursor, "inspect", "Ctrl over the item shows the try-on cursor")
    card.icon:Click("LeftButton")
    T.eq(tried, ROBE, "the dressing room got the item")
    stub.MouseLeave(card.icon); card.icon:GetScript("OnLeave")(card.icon)
    T.eq(cursor, "normal", "leaving it puts the cursor back")
    stub.ctrl = nil
    _G.HandleModifiedItemClick, _G.DressUpLink, _G.ShowInspectCursor, _G.ResetCursor = was[1], was[2], was[3], was[4]
    _G.GetLootRollItemLink = gameLink
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game shows the dressing room through ShowUIPanel, which turns addons away
-- in a fight (CheckProtectedFunctionsAllowed, UIParentPanelManager.lua). Closed,
-- it opens with the item once the fight ends; open, the item goes on at once.
T.test("rolls card: Ctrl-clicking the item in a fight opens the dressing room after it", function()
    local S, RW = rollsLogin()
    local id = RW.Drop({ name = "Robe of Volatile Power", link = ROBE, players = SEVEN })
    tick(S, 0.5); settle()
    local card = cardFor(S, id)
    local tried = {}
    local was = { _G.HandleModifiedItemClick, _G.DressUpLink, _G.DressUpFrame }
    _G.DressUpFrame = CreateFrame("Frame")
    _G.DressUpFrame:Hide()
    _G.DressUpLink = function(link)
        -- The game's DressUpFrame_Show: ShowUIPanel refuses addon code in a fight.
        if InCombatLockdown() and not DressUpFrame:IsShown() then return true end
        DressUpFrame:Show()
        tried[#tried + 1] = link
        return true
    end
    _G.HandleModifiedItemClick = function(link)
        if not link then return false end
        if IsModifiedClick("DRESSUP") then return DressUpLink(link) end
        return false
    end
    stub.EnterCombat()
    stub.ctrl = true
    card.icon:Click("LeftButton")
    stub.ctrl = nil
    T.eq(#tried, 0, "nothing opens in the fight")
    stub.LeaveCombat()
    T.eq(tried[1], ROBE, "the dressing room opens with the item once the fight ends")
    -- Already open: the item goes on in the fight too.
    stub.EnterCombat()
    stub.ctrl = true
    card.icon:Click("LeftButton")
    stub.ctrl = nil
    T.eq(#tried, 2, "an open dressing room takes the item at once")
    stub.LeaveCombat()
    T.eq(#tried, 2, "and nothing more after the fight")
    _G.HandleModifiedItemClick, _G.DressUpLink, _G.DressUpFrame = was[1], was[2], was[3]
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
