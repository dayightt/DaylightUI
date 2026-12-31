local stub = require("stub")

-- Chat: players' reports, each with the game's own behavior it hit. Kept apart
-- from test_chat.lua so two people fixing chat at once never share one file.

local CHAT_FRAME_TEXTURES_LIST = { "Background", "TopLeftTexture", "ButtonFrameBackground" }

-- A game chat window as tests/test_chat.lua makes it: its lines, history,
-- redraw and the fade calls of ScrollingMessageFrameSecureMixin.
local function chatWindow(i, docked)
    local name = "ChatFrame" .. i
    local cf = CreateFrame("Frame", name, UIParent)
    cf:SetFont("GameFont", 14, "")
    cf.isDocked = docked
    cf:EnableMouse(true)
    cf:EnableMouseWheel(true)
    for _, s in ipairs(CHAT_FRAME_TEXTURES) do cf:CreateTexture(name .. s):SetTexture("art") end
    cf.buttonFrame = CreateFrame("Frame", name .. "ButtonFrame", cf)
    cf.ScrollBar = CreateFrame("Frame", nil, cf)
    cf.ScrollToBottomButton = CreateFrame("Button", nil, cf)
    cf.clickAnywhereButton = CreateFrame("Button", name .. "ClickAnywhereButton", cf)
    cf.messageTypeList = { "SAY", "WHISPER", "BN_WHISPER", "GUILD", "SYSTEM", "CHANNEL" }
    function cf:ContainsMessageGroup(group)
        for _, g in pairs(self.messageTypeList) do if g == group then return true end end
        return false
    end
    cf.channelList, cf.zoneChannelList = {}, {}
    cf.lines = {}
    function cf:AddMessage(msg, r, g, b, ...)
        local extra = { n = select("#", ...), ... }
        table.insert(self.lines, { msg, extra[4], r, g, b, timestamp = GetTime(), extra = extra })
    end
    function cf:GetNumMessages() return #self.lines end
    function cf:GetMessageInfo(n)
        local l = self.lines[n]
        if not l then return end
        return l[1], l[3], l[4], l[5], unpack(l.extra, 1, l.extra.n)
    end
    function cf:GetID() return i end
    -- ScrollingMessageFrameMixin: 120 s from ChatFrameMixin:OnLoad, fading on.
    cf.timeVisibleSecs, cf.shouldFadeAfterInactivity, cf.fadeResets = 120, true, 0
    function cf:SetTimeVisible(t) self.timeVisibleSecs = t end
    function cf:GetTimeVisible() return self.timeVisibleSecs end
    function cf:SetFading(on) self.shouldFadeAfterInactivity = not not on end
    function cf:GetFading() return self.shouldFadeAfterInactivity end
    function cf:ResetAllFadeTimes() self.fadeResets = self.fadeResets + 1 end
    -- The game's FloatingChatFrameMixin (FloatingChatFrame.lua): the controller's
    -- focus shows every line, and losing it fades them again from now on.
    function cf:FocusGamepad() self:SetFading(false) end
    function cf:UnfocusGamepad()
        self:SetFading(true)
        self:ResetAllFadeTimes()
    end
    cf.visibleLines, cf.onDisplayRefreshedCallbacks = {}, {}
    function cf:AddOnDisplayRefreshedCallback(fn) table.insert(self.onDisplayRefreshedCallbacks, fn) end
    local tab = CreateFrame("Button", name .. "Tab", UIParent)
    for _, k in ipairs({ "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight" }) do
        tab[k] = tab:CreateTexture(); tab[k]:SetTexture("tab art")
    end
    tab.Text = tab:CreateFontString()
    tab.Text:SetFont("GameFont", 10, "")
    local eb = CreateFrame("EditBox", name .. "EditBox", UIParent)
    eb:SetFont("GameFont", 14, "")
    eb.header = eb:CreateFontString()
    eb.header:SetFont("GameFont", 14, "")
    for _, k in ipairs({ "Left", "Right", "Mid" }) do eb:CreateTexture(name .. "EditBox" .. k):SetTexture("box art") end
    eb.focusLeft = eb:CreateTexture(); eb.focusLeft:SetTexture("focus art")
    table.insert(CHAT_FRAMES, name)
    return cf
end

-- game: "retail", or WoW: Forever without it.
local function login(style, before, game)
    local DUI = stub.Load({ chat = true, game = game, before = function()
        _G.CHAT_FRAMES = {}
        _G.CHAT_FRAME_TEXTURES = CHAT_FRAME_TEXTURES_LIST
        _G.GeneralDockManager = CreateFrame("Frame", "GeneralDockManager", UIParent)
        _G.GENERAL_CHAT_DOCK = GeneralDockManager
        chatWindow(1, true)
        chatWindow(2, true)
        _G.FCFDock_GetSelectedWindow = function() return ChatFrame1 end
        stub.cvars = {}
        _G.GetCVar = function(k) return stub.cvars[k] end
        _G.SetCVar = function(k, v) stub.cvars[k] = v end
        _G.FCF_IsChatWindowIndexActive = function(id) return id <= 2 end
        _G.COMBATLOG = nil
        _G.ChatFrameUtil = { AddMessageEventFilter = function() end, RemoveMessageEventFilter = function() end }
        _G.EventRegistry = { RegisterCallback = function() end }
        _G.ChatTypeInfo = { SYSTEM = { id = 1, r = 1, g = 1, b = 0 }, WHISPER = { id = 7, r = 1, g = 0.5, b = 1 },
                            BN_WHISPER = { id = 9, r = 0, g = 1, b = 1 }, SAY = { id = 4, r = 1, g = 1, b = 1 } }
        if before then before() end
    end })
    DUI:Set("Chat", "style", style or "classic")
    stub.RunTimers()
    return DUI, stub.chatModule
end

-- Ticket: "In controller mode, chat text sometimes disappears even with fading
-- disabled or set to never." With the controller UI on the chat is the game's own
-- windows. Every time typing ends the game runs the chat window's UnfocusGamepad,
-- which turns the window's line fading back on and restarts every line's clock;
-- Daylight UI only told the window to stop fading when its own state changed, so
-- from then on each line faded after Daylight UI's short line time.
for _, hides in ipairs({ "never", "fightsIdle" }) do
    T.test("chat reports: lines stay after the controller hands the chat window back (hides " .. hides .. ")", function()
        local DUI, CH = login("classic")
        DUI:Set("Chat", "hides", hides)
        stub.RunTimers()
        CH.Chat.Pass()
        CH.Chat.UpdateFade()
        T.eq(ChatFrame1:GetFading(), false, "lines stay while the panel shows")
        -- Typing with the controller UI on: the game's focus, then its unfocus.
        ChatFrame1:FocusGamepad()
        CH.Chat.UpdateFade()
        ChatFrame1:UnfocusGamepad()
        T.eq(ChatFrame1:GetFading(), true, "the game turned fading back on")
        CH.Chat.UpdateFade()
        T.eq(ChatFrame1:GetFading(), false, "the next look keeps the lines")
        T.eq(ChatFrame2:GetFading(), false, "every docked window")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

-- Floating, the lines fade on their own: the game's unfocus is left as it is.
T.test("chat reports: a floating chat still lets its lines fade after the controller's unfocus", function()
    local DUI, CH = login("classic")
    DUI:Set("Chat", "hides", "always")
    stub.RunTimers()
    CH.Chat.Pass()
    CH.Chat.UpdateFade()
    ChatFrame1:FocusGamepad()
    ChatFrame1:UnfocusGamepad()
    CH.Chat.UpdateFade()
    T.eq(ChatFrame1:GetFading(), true, "floating lines still fade")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Ticket: "I used to have a BNET and a Whisper tab, now all bnet/whispers are one
-- again." The game's own chat settings have a Battle.net whisper switch apart
-- from Whispers (ChatConfigFrame.lua, BN_WHISPER), and so does the Show window.
T.test("chat reports: Battle.net whispers have their own switch again, beside Whispers", function()
    local DUI, CH = login("daylight")
    local Kinds = CH.Kinds
    DUI:Set("Chat", "tabs", {
        { name = "BNet", kinds = { bnet = true }, v = Kinds.VERSION },
        { name = "Whisper", kinds = { whisper = true }, v = Kinds.VERSION },
    })
    stub.RunTimers()
    local tabs = CH.Box.Tabs()
    T.truthy(Kinds.Shows(tabs[1], "bnet"), "the BNet tab shows Battle.net whispers")
    T.falsy(Kinds.Shows(tabs[1], "whisper"), "and not character whispers")
    T.truthy(Kinds.Shows(tabs[2], "whisper"), "the Whisper tab shows whispers")
    T.falsy(Kinds.Shows(tabs[2], "bnet"), "and not Battle.net ones")
    CH.Filter.Open(1)
    local row, whisperAt, bnetAt
    for n, b in ipairs(CH.Filter.Rows()) do
        if b.kind == "bnet" then row, bnetAt = b, n end
        if b.kind == "whisper" then whisperAt = n end
    end
    T.truthy(row, "the Show window has its Battle.net whispers row")
    T.eq(bnetAt, whisperAt + 1, "right under Whispers")
    T.eq(CH.Filter.TypeOf("bnet"), "BN_WHISPER", "in its own color")
    CH.Filter.Close()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Turning Whispers on or off takes Battle.net whispers along, so a new tab with
-- Whispers on doesn't miss a friend's whispers; the Battle.net switch alone only
-- changes itself.
T.test("chat reports: the Whispers switch takes Battle.net whispers along, their own switch only themselves", function()
    local DUI, CH = login("daylight")
    local Kinds = CH.Kinds
    DUI:Set("Chat", "tabs", { { name = "Talk", kinds = { say = true }, v = Kinds.VERSION } })
    stub.RunTimers()
    CH.Tabs.SetKind(1, "whisper", true)
    local tab = CH.Box.Tabs()[1]
    T.truthy(Kinds.Shows(tab, "whisper") and Kinds.Shows(tab, "bnet"), "Whispers on: both")
    CH.Tabs.SetKind(1, "bnet", false)
    tab = CH.Box.Tabs()[1]
    T.truthy(Kinds.Shows(tab, "whisper"), "whispers stay")
    T.falsy(Kinds.Shows(tab, "bnet"), "Battle.net whispers off alone")
    CH.Tabs.SetKind(1, "whisper", false)
    CH.Tabs.SetKind(1, "whisper", true)
    tab = CH.Box.Tabs()[1]
    T.truthy(Kinds.Shows(tab, "bnet"), "Whispers back on brings them back")
    CH.Tabs.SetKind(1, "whisper", false)
    tab = CH.Box.Tabs()[1]
    T.falsy(Kinds.Shows(tab, "whisper") or Kinds.Shows(tab, "bnet"), "Whispers off: both off")
    -- An everything tab the same way.
    DUI:Set("Chat", "tabs", { { name = "All", all = true, v = Kinds.VERSION } })
    stub.RunTimers()
    CH.Tabs.SetKind(1, "whisper", false)
    tab = CH.Box.Tabs()[1]
    T.falsy(Kinds.Shows(tab, "bnet"), "everything but whispers: no Battle.net whispers either")
    CH.Tabs.SetKind(1, "bnet", true)
    tab = CH.Box.Tabs()[1]
    T.truthy(Kinds.Shows(tab, "bnet"), "Battle.net whispers back alone")
    T.falsy(Kinds.Shows(tab, "whisper"), "whispers still off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Saved tabs: one saved while the two were one switch (tab version 9) gets a
-- Battle.net switch that matches its Whispers; one saved before that keeps the
-- Battle.net switch it had.
T.test("chat reports: saved tabs get their Battle.net whispers switch back as they had it", function()
    local DUI, CH = login("daylight")
    local Kinds = CH.Kinds
    DUI:Set("Chat", "tabs", {
        { name = "Merged on", kinds = { whisper = true, say = true }, v = 9 },
        { name = "Merged off", kinds = { say = true }, v = 9 },
        { name = "All merged off", all = true, kinds = { whisper = false }, v = 9 },
        { name = "All merged on", all = true, v = 9 },
        { name = "Old bnet only", kinds = { bnet = true }, v = 8 },
        { name = "Old whisper only", kinds = { whisper = true }, v = 8 },
        { name = "Old all, bnet off", all = true, kinds = { bnet = false }, v = 8 },
        { name = "Very old", kinds = { whisper = true }, v = 2 },
    })
    stub.RunTimers()
    local tabs = CH.Box.Tabs()
    local function both(i) return Kinds.Shows(tabs[i], "whisper"), Kinds.Shows(tabs[i], "bnet") end
    T.deq({ both(1) }, { true, true }, "merged, Whispers on: both")
    T.deq({ both(2) }, { false, false }, "merged, Whispers off: neither")
    T.deq({ both(3) }, { false, false }, "everything tab with Whispers off: neither")
    T.deq({ both(4) }, { true, true }, "everything tab: both")
    T.deq({ both(5) }, { false, true }, "a Battle.net tab from before keeps only Battle.net whispers")
    T.deq({ both(6) }, { true, false }, "a whisper tab from before keeps only whispers")
    T.deq({ both(7) }, { true, false }, "an everything tab that left Battle.net out keeps it out")
    T.deq({ both(8) }, { true, true }, "a tab from before the first split gets both")
    for i, tab in ipairs(tabs) do T.eq(tab.v, Kinds.VERSION, "tab " .. i .. " upgraded once") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A Battle.net whisper lands on the tab with Battle.net whispers on, a
-- character's whisper on the one with Whispers on.
T.test("chat reports: each whisper lands on its own tab", function()
    local DUI, CH = login("daylight")
    DUI:Set("Chat", "whispersIn", "chat")
    DUI:Set("Chat", "tabs", {
        { name = "BNet", kinds = { bnet = true }, v = CH.Kinds.VERSION },
        { name = "Whisper", kinds = { whisper = true }, v = CH.Kinds.VERSION },
    })
    stub.RunTimers()
    local box = DaylightUIChatBox
    local function texts()
        local out = {}
        for i = 1, box:GetNumMessages() do out[i] = (box:GetMessageInfo(i)) end
        return table.concat(out, "|")
    end
    ChatFrame1:AddMessage("[Kira]: hey", 0, 1, 1, 9, nil, nil, "CHAT_MSG_BN_WHISPER", { "hey", "Kira", n = 14 })
    ChatFrame1:AddMessage("[Bob] whispers: yo", 1, 0.5, 1, 7, nil, nil, "CHAT_MSG_WHISPER", { "yo", "Bob", n = 14 })
    CH.Box.Pick(1)
    T.eq(texts(), "[Kira]: hey")
    CH.Box.Pick(2)
    T.eq(texts(), "[Bob] whispers: yo")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- BNSendWhisper is only the game's deprecation fallback (Blizzard_DeprecatedBattleNet,
-- loaded only with the loadDeprecationFallbacks CVar on): without it a Battle.net
-- whisper typed in the card or Daylight UI's whisper box went nowhere. The real
-- call is C_BattleNet.SendWhisper (BattleNetDocumentation).
T.test("chat reports: a Battle.net whisper still sends without the game's old BNSendWhisper", function()
    local _, CH = login("daylight")
    local sent = {}
    local oldBN, oldB = _G.BNSendWhisper, _G.C_BattleNet
    _G.BNSendWhisper = nil
    _G.C_BattleNet = setmetatable({ SendWhisper = function(id, text) sent[#sent + 1] = { id, text } return true end },
        { __index = oldB })
    local ok = CH.Talk.Send({ key = "bn:7", bn = 7, name = "Kira" }, "hey")
    T.truthy(ok, "the card says it went")
    T.deq(sent[1], { 7, "hey" }, "sent through the game's Battle.net call")
    -- Daylight UI's own whisper box (Classic chat, or no card) too.
    local oldPrompt = DaylightUI.Widgets.Prompt
    local accept
    DaylightUI.Widgets.Prompt = function(_, _, onAccept) accept = onAccept end
    local oldWhisper = DaylightUI.ChatWhisper
    DaylightUI.ChatWhisper = nil
    DaylightUI.Pad.Whisper({ bn = 9, name = "Jaina" })
    T.truthy(accept, "the box asks for the words")
    accept("yo")
    DaylightUI.Widgets.Prompt, DaylightUI.ChatWhisper = oldPrompt, oldWhisper
    _G.BNSendWhisper, _G.C_BattleNet = oldBN, oldB
    T.deq(sent[2], { 9, "yo" }, "sent from the box as well")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A ticket (2.4.2): in a battleground a player couldn't whisper a Battle.net
-- friend and looked for a switch to allow it. Chat lockdown (battlegrounds,
-- dungeons, raids, boss fights) holds for the whole match, and the game refuses
-- whispers sent by addon code then (C_BattleNet.SendWhisper and SendChatMessage
-- are HasRestrictions in BattleNetDocumentation / ChatInfoDocumentation). The
-- game's own chat box still sends, so the card and Daylight UI's whisper box say
-- how to whisper anyway, and say it again on a later try, not once a session
-- with "this fight" while the battleground went on.
T.test("chat reports: locked chat says how to whisper anyway, every time you try", function()
    local _, CH = login("daylight")
    local sent, said = {}, {}
    local oldBN, oldB, oldInfo = _G.BNSendWhisper, _G.C_BattleNet, _G.C_ChatInfo
    local locked = true
    _G.C_ChatInfo = setmetatable({ InChatMessagingLockdown = function() return locked end }, { __index = oldInfo })
    local oldPrint = DaylightUI.Print
    _G.BNSendWhisper = nil
    _G.C_BattleNet = setmetatable({ SendWhisper = function(id, text) sent[#sent + 1] = { id, text } return true end },
        { __index = oldB })
    DaylightUI.Print = function(text) said[#said + 1] = text end
    local kira = { key = "bn:7", bn = 7, name = "Kira" }
    local ok = CH.Talk.Send(kira, "hey")
    T.falsy(ok, "the card keeps the words")
    T.eq(#sent, 0, "addon code never sends in chat lockdown")
    T.eq(#said, 1, "one line says why")
    T.truthy(said[1] and string.find(said[1], "/w", 1, true), "and how to whisper anyway: " .. tostring(said[1]))
    T.falsy(said[1] and string.find(said[1], "fight", 1, true), "a battleground isn't one fight: " .. tostring(said[1]))
    -- Enter pressed again at once: no second line.
    CH.Talk.Send(kira, "hey")
    T.eq(#said, 1, "not twice in a row")
    -- A later try, the same match or the next one, in the same session: said again.
    stub.Advance(DaylightUI.Pad.LOCK_GAP)
    CH.Talk.Send(kira, "hey")
    T.eq(#said, 2, "said again on a later try")
    -- Daylight UI's own whisper box (Classic chat, or no card) says the same.
    local oldPrompt, oldWhisper = DaylightUI.Widgets.Prompt, DaylightUI.ChatWhisper
    local accept
    DaylightUI.Widgets.Prompt = function(_, _, onAccept) accept = onAccept end
    DaylightUI.ChatWhisper = nil
    stub.Advance(DaylightUI.Pad.LOCK_GAP)
    DaylightUI.Pad.Whisper({ bn = 9, name = "Jaina" })
    T.truthy(accept, "the box asks for the words")
    accept("yo")
    DaylightUI.Widgets.Prompt, DaylightUI.ChatWhisper = oldPrompt, oldWhisper
    T.eq(#sent, 0, "the box doesn't send either")
    T.eq(#said, 3, "the box says it too")
    T.eq(said[3], said[1], "the same words")
    -- Unlocked again, the card sends.
    locked = false
    T.truthy(CH.Talk.Send(kira, "back"), "sent once chat is open")
    T.deq(sent[1], { 7, "back" })
    DaylightUI.Print = oldPrint
    _G.BNSendWhisper, _G.C_BattleNet, _G.C_ChatInfo = oldBN, oldB, oldInfo
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Ticket (2.5.3): "chat during combat doesnt send, and doesnt reserve history at
-- all, its like it didnt happen." In chat lockdown (C_ChatInfo.InChatMessagingLockdown:
-- boss fights, dungeons, battlegrounds) Up and Down can't put a sent line back in
-- the game's chat box: text put there by addon code gets that line refused. The
-- pause was said once a session, so for the rest of the dungeon or battleground
-- the arrows did nothing with no word why. It's said again on a later try.
T.test("chat reports: in locked chat, Up says again on a later try why it recalls nothing", function()
    local _, CH = login("daylight")
    local R = CH.Recall
    local eb = ChatFrame1EditBox
    eb.chatFrame = ChatFrame1
    local oldInfo = _G.C_ChatInfo
    local locked = true
    _G.C_ChatInfo = setmetatable({ InChatMessagingLockdown = function() return locked end }, { __index = oldInfo })
    local function notices()
        local n = 0
        for _, l in ipairs(ChatFrame1.lines) do if l[1] == R.Notice() then n = n + 1 end end
        return n
    end
    local function up() eb:GetScript("OnKeyDown")(eb, "UP") end
    R.Keep("inc left")
    eb:SetText("draft")
    up(); up()
    T.eq(eb:GetText(), "draft", "nothing is put in the box while chat is locked")
    T.eq(notices(), 1, "said once, not on every press")
    stub.Advance(R.NOTICE_GAP)
    up()
    T.eq(notices(), 2, "said again on a later try, in the same dungeon or the next")
    T.eq(eb:GetText(), "draft", "and still nothing put in the box")
    locked = false
    up()
    T.eq(eb:GetText(), "inc left", "the sent line comes back once chat opens")
    _G.C_ChatInfo = oldInfo
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The same ticket, in Daylight UI's whisper box (the Classic chat style, or no
-- whisper card): the question box closes as it's answered, so a whisper refused
-- in chat lockdown took the typed words with it. The box comes back holding them,
-- as the whisper card keeps them, and they go out once chat opens.
T.test("chat reports: in locked chat the whisper box keeps your words", function()
    login("classic")
    local W = DaylightUI.Widgets
    local oldInfo, oldPrint, oldWhisper = _G.C_ChatInfo, DaylightUI.Print, DaylightUI.ChatWhisper
    local locked, sent, said = true, {}, {}
    _G.C_ChatInfo = setmetatable({
        InChatMessagingLockdown = function() return locked end,
        SendChatMessage = function(text, kind, _, target) sent[#sent + 1] = { text, kind, target } end,
    }, { __index = oldInfo })
    DaylightUI.Print = function(text) said[#said + 1] = text end
    DaylightUI.ChatWhisper = nil
    DaylightUI.Pad.Whisper({ name = "Zata" })
    local ask = _G.DaylightUIAsk
    T.truthy(ask and W.Asking(), "the whisper box is up")
    ask.input:SetText("inv pls")
    ask.input:GetScript("OnEnterPressed")(ask.input)
    T.eq(#sent, 0, "nothing goes out from addon code while chat is locked")
    T.eq(#said, 1, "one line says why, and how to whisper anyway")
    T.truthy(W.Asking(), "the whisper box is back")
    T.eq(ask.input:GetText(), "inv pls", "holding your words")
    locked = false
    ask.input:GetScript("OnEnterPressed")(ask.input)
    T.deq(sent[1], { "inv pls", "WHISPER", "Zata" }, "sent once chat opens")
    T.eq(#sent, 1, "once")
    T.falsy(W.Asking(), "and the box closes")
    _G.C_ChatInfo, DaylightUI.Print, DaylightUI.ChatWhisper = oldInfo, oldPrint, oldWhisper
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- In a chat lockdown the game refuses a line an addon wrote in ("the game blocked
-- UNKNOWN()"). Every Shift-clicked link goes through DUI.InsertLink, and Daylight
-- UI's item rows go on to the game's own click when it says no, which would write
-- the link in the box all the same.
local function linkWorld(locked)
    login("classic")
    local was = { _G.C_ChatInfo, _G.IsModifiedClick, _G.HandleModifiedItemClick, DaylightUI.ShowError, DaylightUI.Widgets.OpenMenu }
    local w = { locked = locked, said = {}, sent = {}, menus = 0, gameClicks = 0, chat = stub.GameChat() }
    _G.C_ChatInfo = setmetatable({
        InChatMessagingLockdown = function() return w.locked end,
        SendChatMessage = function(text, kind) w.sent[#w.sent + 1] = { text, kind } end,
    }, { __index = was[1] })
    _G.IsModifiedClick = function(k) return k == "CHATLINK" end
    -- ItemButtonTemplate.lua: its link step is the game's insert.
    _G.HandleModifiedItemClick = function(link)
        w.gameClicks = w.gameClicks + 1
        return IsModifiedClick("CHATLINK") and ChatFrameUtil.InsertLink(link) or false
    end
    DaylightUI.ShowError = function(text) w.said[#w.said + 1] = text end
    DaylightUI.Widgets.OpenMenu = function(_, _, _, _, onPick) w.menus = w.menus + 1; w.pick = onPick end
    function w.done()
        w.chat.done()
        _G.C_ChatInfo, _G.IsModifiedClick, _G.HandleModifiedItemClick = was[1], was[2], was[3]
        DaylightUI.ShowError, DaylightUI.Widgets.OpenMenu = was[4], was[5]
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
    return w
end
local LINK = "|Hitem:6948|h[Hearthstone]|h"

T.test("chat reports: in locked chat an item link stays out of the open chat box and the line still sends", function()
    local w = linkWorld(true)
    w.chat.Open()
    w.chat.Type("who needs ")
    T.truthy(DaylightUI.Win.Parts.ItemClick(LINK), "the click is dealt with")
    T.eq(w.gameClicks, 0, "the game's click never runs from Daylight UI's code")
    T.eq(w.chat.box:GetText(), "who needs ")
    T.eq(#w.said, 1, "one line says why")
    DaylightUI.Pad.Share(LINK)
    T.eq(w.chat.box:GetText(), "who needs ", "Share holds it back too")
    T.eq(w.menus, 0)
    w.chat.Enter()
    T.deq(w.chat.blocked, {}, "nothing refused")
    T.deq(w.chat.sent, { "who needs " })
    -- Chat open again: links go in as before.
    w.locked = false
    w.chat.Open()
    T.truthy(DaylightUI.Win.Parts.ItemClick(LINK))
    w.chat.Enter()
    T.deq(w.chat.blocked, {})
    T.eq(w.chat.sent[2], LINK)
    w.done()
end)

T.test("chat reports: in locked chat Share with no chat box open says so instead of offering channels", function()
    local w = linkWorld(true)
    DaylightUI.Pad.Share(LINK)
    T.eq(w.menus, 0, "no channel to pick for nothing")
    T.eq(#w.said, 1)
    -- Chat locks while the menu is up.
    w.locked = false
    DaylightUI.Pad.Share(LINK)
    T.eq(w.menus, 1)
    w.locked = true
    w.pick("PARTY")
    T.eq(#w.sent, 0)
    T.eq(#w.said, 2)
    w.done()
end)

T.test("chat reports: in locked chat a link still goes into the macro being written", function()
    local w = linkWorld(true)
    w.chat.Open()
    w.chat.Away()
    local into
    local macro = CreateFrame("EditBox", "MacroFrameText", UIParent)
    macro.Insert = function(_, text) into = text end
    macro:SetFocus()
    local insert = ChatFrameUtil.InsertLink
    ChatFrameUtil.InsertLink = function(link)
        if MacroFrameText:HasFocus() then MacroFrameText:Insert(link) return true end
        return insert(link)
    end
    T.truthy(DaylightUI.InsertLink(LINK))
    T.eq(into, LINK, "a macro isn't a chat line")
    T.eq(#w.said, 0)
    macro:ClearFocus()
    _G.MacroFrameText = nil
    w.done()
end)

-- Each runs the game's insert from Daylight UI's own click: a tracked recipe, a
-- link in the guild window's chat and one in Daylight UI's chat.
T.test("chat reports: in locked chat a tracked recipe and a guild chat link stay out of the open chat box", function()
    local w = linkWorld(true)
    local refs, realRef, tradeskill = 0, _G.SetItemRef, _G.C_TradeSkillUI
    _G.SetItemRef = function() refs = refs + 1 end
    _G.C_TradeSkillUI = setmetatable({ GetRecipeLink = function() return "|Henchant:3915|h[Bolt]|h" end },
        { __index = tradeskill or {} })
    w.chat.Open()
    w.chat.Type("lf ")
    DaylightUI.Craft.Track.Click({ id = 3915 })
    DaylightUI.Guild.Chat.OnLink(UIParent, "item:6948", LINK, "LeftButton")
    T.eq(w.chat.box:GetText(), "lf ", "nothing written in the game's box")
    T.eq(refs, 0, "the game's own link click doesn't run either")
    T.eq(#w.said, 2, "each says why")
    w.chat.Enter()
    T.deq(w.chat.blocked, {})
    T.deq(w.chat.sent, { "lf " })
    _G.SetItemRef, _G.C_TradeSkillUI = realRef, tradeskill
    w.done()
end)

-- A secret whisper name leaves the chat box's focus secret after the lockdown too.
T.test("chat reports: a chat box whose focus can't be read still takes a link once chat opens", function()
    local w = linkWorld(false)
    w.chat.Open()
    w.chat.box.HasFocus = function() return stub.Secret(true) end
    T.truthy(DaylightUI.InsertLink(LINK))
    T.eq(w.chat.box:GetText(), LINK, "once")
    w.done()
end)

-- Ticket: "everytime after a /reload or simply logging into the game, both General
-- and Combat Log names arent fully shown even tho they fit ... The only way to
-- actually fix it is to click on them once". The game sizes a docked tab to its
-- words (PanelTemplates_TabResize) before Daylight UI gives them its bigger font,
-- and sizes them again only once its dock changes: a click.
T.test("chat reports: Classic tabs are as wide as their names after a login and a new tab text size", function()
    local function wide(fs) return #(fs:GetText() or "") * select(2, fs:GetFont()) end
    local resized = 0
    -- The game's, from SharedUIPanelTemplates.lua.
    local function gameResize(tab, padding)
        resized = resized + 1
        tab.Text:SetWidth(0)
        local textWidth = tab.Text:GetStringWidth()
        local width = textWidth + 20 + (padding or 0)
        tab.Text:SetWidth(textWidth)
        tab:SetWidth(width)
    end
    local keep = _G.PanelTemplates_TabResize
    stub.onReset[#stub.onReset + 1] = function() _G.PanelTemplates_TabResize, stub.measure = keep, nil end
    local DUI, CH = login("classic", function()
        stub.measure = function(fs, unbounded)
            local w, set = wide(fs), fs:GetWidth()
            if not unbounded and type(set) == "number" and set > 0 then w = math.min(w, set) end
            return w, 10
        end
        _G.PanelTemplates_TabResize = gameResize
        for i, name in ipairs({ "General", "Combat Log" }) do
            local tab = _G["ChatFrame" .. i .. "Tab"]
            tab.sizePadding = 0
            tab.Text:SetText(name)
            _G["ChatFrame" .. i].isStaticDocked = true
            gameResize(tab, 0)
        end
    end)
    CH.Chat.Pass()
    local function fits(why)
        for i = 1, 2 do
            local tab = _G["ChatFrame" .. i .. "Tab"]
            local b = CH.Chat.Label(tab)
            T.truthy(b.text:GetText() == tab.Text:GetText(), "the label shows the tab's name")
            T.truthy(tab:GetWidth() - 2 * CH.Chat.TAB_PAD >= wide(b.text),
                why .. ": " .. tab.Text:GetText() .. " needs " .. wide(b.text) .. ", tab " .. tab:GetWidth())
        end
    end
    fits("after a login")
    DUI:Set("Chat", "tabSize", 18)
    stub.RunTimers()
    CH.Chat.Pass()
    fits("bigger tab text")
    local n = resized
    CH.Chat.Pass()
    CH.Chat.Pass()
    T.eq(resized, n, "nothing is sized again while nothing changed")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's chat box and the taint of its text: a line an addon put there makes
-- Enter run tainted, and SendText then runs the command that way (ChatFrameEditBox.lua,
-- ParseText). /outfit is not one of the game's secure commands (SlashCommands.lua adds
-- it with CheckAddSlashCommand), so IsSecureCmd says no to it, yet what it calls,
-- C_TransmogOutfitInfo.ChangeToOutfit, is refused from tainted code. /cast is a
-- secure command and is refused the same way.
local function commandBox(eb)
    local box = { ran = {}, refused = {} }
    local put, wroteBy = eb.SetText, nil
    function eb:SetText(text) wroteBy = stub.AddonOnStack(); return put(self, text) end
    local function press(k) eb:GetScript("OnKeyDown")(eb, k) end
    box.press = press
    function box.Type(text) put(eb, (eb:GetText() or "") .. text) end
    function box.Enter()
        press("ENTER")
        local text = eb:GetText() or ""
        local into = wroteBy and box.refused or box.ran
        into[#into + 1] = text
        wroteBy = nil
        put(eb, "")
    end
    return box
end

for _, game in ipairs({ "forever", "retail" }) do
    local function boxed()
        local _, CH = login("daylight", function()
            _G.SLASH_TRANSMOG_OUTFIT1, _G.SLASH_TRANSMOG_OUTFIT2 = "/outfit", "/tenue"
            _G.SLASH_GUILD_INVITE1, _G.SLASH_GUILD_INVITE2 = "/guildinvite", "/ginvite"
            _G.IsSecureCmd = function(c) return string.lower(c) == "/cast" end
        end, game)
        stub.onReset = stub.onReset or {}
        stub.onReset[#stub.onReset + 1] = function()
            _G.SLASH_TRANSMOG_OUTFIT1, _G.SLASH_TRANSMOG_OUTFIT2, _G.IsSecureCmd = nil, nil, nil
            _G.SLASH_GUILD_INVITE1, _G.SLASH_GUILD_INVITE2 = nil, nil
        end
        return commandBox(ChatFrame1EditBox), CH, ChatFrame1EditBox
    end

    -- Ticket: "the game blocked ChangeToOutfit()", after using /outfit a second time.
    T.test("chat reports: Up never brings back /outfit, which the game would refuse (" .. game .. ")", function()
        for _, line in ipairs({ "/outfit 2", "/OUTFIT !2", "/tenue 2", "/outfit", "  /outfit 2", "/ginvite Ann" }) do
            local box, CH, eb = boxed()
            box.Type("hello"); box.Enter()
            CH.Recall.Keep("hello")
            box.Type(line); box.Enter()
            T.eq(box.ran[#box.ran], line, "typed by hand it runs")
            box.press("UP")
            T.eq(eb:GetText(), "hello", "Up skips it for the line before")
            box.Enter()
            for _, text in ipairs(box.refused) do T.truthy(text ~= line, "the game refused " .. text) end
            T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        end
    end)

    -- Up and then Down put the draft back, which is addon text too.
    T.test("chat reports: Up and Down leave a half-typed /cast or /outfit alone (" .. game .. ")", function()
        for _, line in ipairs({ "/cast Fireball", "/outfit 2" }) do
            local box, CH, eb = boxed()
            CH.Recall.Keep("hello")
            box.Type(line)
            box.press("UP"); box.press("DOWN")
            T.eq(eb:GetText(), line, "still what was typed")
            box.Enter()
            T.eq(#box.refused, 0, "the game refused " .. tostring(box.refused[1]))
            T.eq(box.ran[1], line, "and it runs")
            T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        end
    end)

    -- Ticket: "sometimes the original wow chat tab header is displayed, too." With the
    -- mouse over a window pulled out of the dock the game fades its tab in over 0.15 s,
    -- and out again over 2 s (FCF_FadeInChatFrame, FCF_FadeOutChatFrame), setting the
    -- tab's alpha every frame, so between two looks its name stood over Daylight UI's.
    T.test("chat reports: the game fading its own tab in never shows its name over the box (" .. game .. ")", function()
        local DUI = login("daylight", function()
            chatWindow(3, false)
            ChatFrame3Tab.Text:SetText("Loot / Trade")
        end, game)
        local function seen(tab) return tab:GetAlpha() * tab.Text:GetAlpha() end
        for _, tab in ipairs({ ChatFrame3Tab, ChatFrame1Tab }) do
            T.eq(seen(tab), 0, "out of sight at rest")
            for i = 1, 4 do
                tab:SetAlpha(i / 4)
                T.eq(seen(tab), 0, tab:GetName() .. " faded in to " .. i / 4)
            end
        end
        DUI:Set("Chat", "style", "classic")
        stub.RunTimers()
        T.eq(seen(ChatFrame3Tab), 1, "the classic style shows the pulled-out window's name")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end
