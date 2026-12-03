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
