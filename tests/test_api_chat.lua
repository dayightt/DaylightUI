local stub = require("stub")

-- DaylightUI.API 1.23: the chat box's tabs for a plugin that draws its own
-- way around the chat: read them, open one, hear them change, and take them
-- out of the row (the strip keeps its room for the plugin's).

local function load()
    local DUI = stub.Load({ module = true, chat = true })
    stub.RunTimers()
    return DUI, DUI.API, stub.chatModule.Box
end

T.test("api chat: the tabs in order, each with its count and which is open", function()
    local DUI, API, Box = load()
    local tabs = API.ChatTabs()
    T.truthy(#tabs >= 2, "the default tabs")
    T.eq(tabs[1].index, 1)
    T.eq(tabs[1].name, Box.Tabs()[1].name)
    T.eq(tabs[1].picked, true)
    T.eq(tabs[2].picked, false)
    T.eq(tabs[2].unread, 0)
end)

T.test("api chat: picking a tab opens it and tells listeners", function()
    local DUI, API, Box = load()
    local heard = 0
    API.On("ChatTabsChanged", function() heard = heard + 1 end, "Nav")
    T.eq(API.SelectChatTab(2), true)
    stub.RunTimers()
    T.eq(Box.Picked(), 2)
    T.eq(API.ChatTabs()[2].picked, true)
    T.truthy(heard > 0)
    T.eq(API.SelectChatTab(99), false, "no such tab")
end)

T.test("api chat: an unread count reaches the list and the event", function()
    local DUI, API, Box = load()
    local heard = 0
    API.On("ChatTabsChanged", function() heard = heard + 1 end, "Nav")
    local b = Box.main.buttons[2] or Box.side.buttons[2]
    Box.Alert(b, true)
    T.eq(API.ChatTabs()[2].unread, 1)
    T.truthy(heard > 0)
end)

T.test("api chat: hiding the tabs keeps the strip and the chat, and gives them back", function()
    local DUI, API, Box = load()
    local me = API.For("Nav")
    local strip = API.GetFrame("chattabs")
    T.eq(strip, Box.main.strip)
    T.eq(me.HideChatTabs(true), true)
    T.eq(Box.main.rail:IsShown(), false, "the tabs are out of sight")
    T.eq(Box.main.strip:IsMouseEnabled(), false, "and take no clicks")
    T.eq(Box.main.frame:IsShown(), true, "the chat keeps working")
    T.eq(API.For("Other").HideChatTabs(true), false, "one plugin at a time")
    T.eq(me.HideChatTabs(false), true)
    T.eq(Box.main.rail:IsShown(), true)
end)

-- DaylightUI.API 1.26: a chat a plugin draws whole. Daylight UI keeps the
-- engine (lines, filters, history, links, tabs, whispers), the plugin every
-- pixel. A small world: one game window with its typing box, so the box has
-- lines and somewhere to type.
local function world()
    local DUI = stub.Load({ module = true, chat = true, before = function()
        _G.CHAT_FRAMES = { "ChatFrame1" }
        local cf = CreateFrame("ScrollingMessageFrame", "ChatFrame1", UIParent)
        cf:GetID()
        local eb = CreateFrame("EditBox", "ChatFrame1EditBox", UIParent)
        cf.editBox = eb
        _G.DEFAULT_CHAT_FRAME = cf
    end })
    stub.RunTimers()
    local ns = stub.chatModule
    return DUI, DUI.API, ns.Box, ns
end

local function say(text)
    local args = { text, "Bob", n = 14 }
    ChatFrame1:AddMessage(text, 1, 1, 1, 3, nil, nil, "CHAT_MSG_SAY", args)
end

local function lineCount(f) return f:GetNumMessages() end

T.test("api chat: stand-in: the panel, rows, icons and the box's shell step aside, lines keep coming", function()
    local DUI, API, Box, ns = world()
    local me = API.For("Skin")
    T.truthy(ns.Chat.Panel():IsShown(), "the panel to start with")
    local h = me.StandIn("chat")
    T.truthy(h, "a handle")
    stub.RunTimers()
    T.eq(ns.Chat.Panel():IsShown(), false, "the chat's art steps aside")
    T.eq(Box.main.row:IsShown(), false, "the tab row and header icons with it")
    T.eq(Box.Field():IsVisible(), false, "the footer's shell too")
    local back = ns.Feel.InputBackOf(ChatFrame1EditBox)
    T.truthy(back, "the typing box has its shell")
    T.eq(back:IsShown(), false, "and it steps aside")
    T.eq(Box.main.frame:IsShown(), true, "the lines stay")
    local before = lineCount(Box.main.frame)
    say("hello there")
    T.eq(lineCount(Box.main.frame), before + 1, "a new line still lands")
    T.eq(API.For("Other").StandIn("chat"), nil, "one plugin per piece")
    API.Off(h)
    stub.RunTimers()
    T.eq(ns.Chat.Panel():IsShown(), true, "given back")
    T.eq(Box.main.row:IsShown(), true)
    T.eq(back:IsShown(), true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api chat: lines: the plugin's spot holds through layouts and typing", function()
    local DUI, API, Box, ns = world()
    local me = API.For("Skin")
    T.eq(API.ChatLines("main"), Box.main.frame)
    T.eq(API.ChatLines("side"), Box.side.frame)
    T.eq(API.ChatLines("nope"), nil)
    local h = me.StandIn("chat")
    local spot = CreateFrame("Frame", nil, UIParent)
    local f = API.ChatLines("main")
    f:ClearAllPoints()
    f:SetAllPoints(spot)
    ns.Chat.Layout()
    Box.Typing(true)
    stub.RunTimers()
    T.eq(select(2, f:GetPoint(1)), spot, "a layout leaves the plugin's spot alone")
    Box.SideLayout()
    API.Off(h)
    stub.RunTimers()
    T.eq(select(2, f:GetPoint(1)), ns.Chat.Area(), "given back to the chat's spot")
end)

T.test("api chat: tabs: rename, add, remove, move, side, channels", function()
    local DUI, API, Box, ns = world()
    local n = #API.ChatTabs()
    T.eq(API.RenameChatTab(1, "Main"), true)
    T.eq(API.ChatTabs()[1].name, "Main")
    T.eq(API.RenameChatTab(1, ""), false, "a name is needed")
    local i = API.AddChatTab()
    T.eq(i, n + 1, "a new tab at the end")
    T.eq(#API.ChatTabs(), n + 1)
    T.eq(API.MoveChatTab(i, 1), true)
    T.eq(API.ChatTabs()[1].name, Box.Tabs()[1].name)
    T.eq(Box.Tabs()[1].name ~= "Main", true, "the new tab is first now")
    T.eq(API.SetChatTabSide(1, true), true)
    T.eq(API.ChatTabs()[1].side, true)
    T.eq(API.SetChatTabSide(1, true), false, "already there")
    T.eq(API.ShowChatChannels(1), true)
    T.eq(ns.Filter.Tab(), 1, "the channels window, for that tab")
    T.truthy(ns.Filter.Frame():IsShown())
    T.eq(API.RemoveChatTab(1), true)
    T.eq(#API.ChatTabs(), n)
    T.eq(API.RemoveChatTab(99), false)
    T.eq(API.MoveChatTab(1, 99), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api chat: a picked tab sets where you talk, as a click does", function()
    local DUI, API, Box, ns = world()
    local talked
    local was = ns.Tabs.TalkHere
    ns.Tabs.TalkHere = function(i) talked = i end
    API.SelectChatTab(2)
    ns.Tabs.TalkHere = was
    T.eq(talked, 2)
end)

T.test("api chat: actions: each one runs, an unknown one is false", function()
    local DUI, API, Box, ns = world()
    local ran = {}
    ns.Hub.Toggle = function() ran.whispers = true end
    Box.ToggleVoice = function() ran.voice = true end
    ns.Copy.Show = function(f) ran.copy = f end
    DUI.OptionsPanel.Show = function(page) ran.options = page end
    for _, name in ipairs({ "whispers", "voice", "copy", "lock", "options" }) do
        T.eq(API.ChatAction(name), true, name)
    end
    T.eq(ran.whispers, true)
    T.eq(ran.voice, true)
    T.eq(ran.copy, Box.main.frame)
    T.eq(ran.options, "Chat.chat")
    T.eq(DUI:Get("Chat", "locked"), true, "lock flips the padlock")
    T.eq(API.ChatAction("menu"), false, "the chat menu is a button, not a call")
    T.eq(API.ChatAction("nope"), false)
    T.eq(API.ChatWhispersUnread(), 0)
end)

T.test("api chat: input: the game's box sits over the plugin's frame and comes back", function()
    local DUI, API, Box, ns = world()
    local me = API.For("Skin")
    local spot = CreateFrame("Frame", nil, UIParent)
    local h = me.ChatInput(spot)
    T.truthy(h)
    T.eq(select(2, ChatFrame1EditBox:GetPoint(1)), spot, "over the plugin's frame")
    ns.Chat.Layout()
    T.eq(select(2, ChatFrame1EditBox:GetPoint(1)), spot, "and stays there")
    T.eq(API.For("Other").ChatInput(CreateFrame("Frame")), nil, "one plugin at a time")
    API.Off(h)
    T.eq(select(2, ChatFrame1EditBox:GetPoint(1)), Box.Field(), "back in the footer")
end)

T.test("api chat: menu: the game's button sits over the plugin's frame", function()
    local DUI, API, Box, ns = world()
    local btn = CreateFrame("Button", "ChatFrameMenuButton", UIParent)
    ChatFrame1EditBox.languageID = 7
    local me = API.For("Skin")
    local icon = CreateFrame("Button", nil, UIParent)
    icon:Show()
    local h = me.ChatMenuButton(icon)
    T.truthy(h)
    ns.ChatMenu.Pass()
    T.eq(select(2, btn:GetParent():GetPoint(1)), icon, "seated over the plugin's icon")
    API.Off(h)
    ns.ChatMenu.Pass()
    T.eq(select(2, btn:GetParent():GetPoint(1)), Box.MenuIcon(), "back over Daylight UI's")
end)

T.test("api chat: channel: type, target and color, told when it changes", function()
    local DUI, API, Box, ns = world()
    _G.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 }, GUILD = { r = 0.25, g = 1, b = 0.25 } }
    ChatFrame1EditBox:SetAttribute("chatType", "SAY")
    local c = API.ChatChannel()
    T.eq(c.type, "SAY")
    T.eq(c.color[2], 1)
    local heard = 0
    API.On("ChatChannelChanged", function() heard = heard + 1 end, "Skin")
    ChatFrame1EditBox:SetAttribute("chatType", "GUILD")
    ns.Feel.InputColor(ChatFrame1EditBox, true)
    T.eq(heard, 1)
    T.eq(API.ChatChannel().type, "GUILD")
    T.eq(API.ChatChannel().color[1], 0.25)
end)

T.test("api chat: events: unread and whispers", function()
    local DUI, API, Box, ns = world()
    local unread, whispers = 0, 0
    API.On("ChatUnreadChanged", function() unread = unread + 1 end, "Skin")
    API.On("ChatWhispersChanged", function() whispers = whispers + 1 end, "Skin")
    Box.Alert(Box.main.buttons[2] or Box.side.buttons[2], true)
    T.eq(unread, 1)
    Box.PaintActions(2)
    T.eq(whispers, 1)
    Box.PaintActions(2)
    T.eq(whispers, 1, "only when the count changes")
end)

T.test("api chat: a stand-in taken in a fight steps aside once it ends, lines keep coming meanwhile", function()
    local DUI, API, Box, ns = world()
    stub.EnterCombat()
    local h = API.For("Skin").StandIn("chat")
    stub.RunTimers()
    local before = lineCount(Box.main.frame)
    say("mid fight")
    T.eq(lineCount(Box.main.frame), before + 1, "lines in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(ns.Chat.Panel():IsShown(), false, "stepped aside after the fight")
    API.Off(h)
    stub.RunTimers()
    T.eq(ns.Chat.Panel():IsShown(), true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api chat: the Classic look while held: the game's chat as always, back to the plugin's after", function()
    local DUI, API, Box, ns = world()
    local h = API.For("Skin").StandIn("chat")
    stub.RunTimers()
    DUI:Set("Chat", "style", "classic")
    stub.RunTimers()
    T.eq(Box.StoodIn(), false, "nothing to stand in for")
    T.eq(API.ChatLines("main"), nil)
    T.eq(API.ChatAction("copy"), false)
    DUI:Set("Chat", "style", "daylight")
    stub.RunTimers()
    T.eq(Box.StoodIn(), true)
    T.eq(Box.main.row:IsShown(), false, "the plugin's again")
    API.Off(h)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
