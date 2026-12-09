local stub = require("stub")

-- DaylightUI.API 1.28: the small icon buttons in Daylight UI's rows (the chat
-- header, the meter's tools, the bags' tool row, a window's header) for a
-- plugin to hide, move within the row, or give another picture and words.

local function world(opts)
    opts = opts or {}
    opts.module, opts.chat = true, true
    local before = opts.before
    opts.before = function()
        _G.CHAT_FRAMES = { "ChatFrame1" }
        local cf = CreateFrame("ScrollingMessageFrame", "ChatFrame1", UIParent)
        cf:GetID()
        cf.editBox = CreateFrame("EditBox", "ChatFrame1EditBox", UIParent)
        _G.DEFAULT_CHAT_FRAME = cf
        if before then before() end
    end
    local DUI = stub.Load(opts)
    stub.RunTimers()
    local ns = stub.chatModule
    -- The end of each fade and glide.
    DUI.Motion.On = function() return false end
    return DUI, DUI.API, ns.Box, ns
end

-- An icon's right edge, in pixels left of its row's right end.
local function spot(b) return -select(4, b:GetPoint()) end

local function keys(list)
    local out = {}
    for i, e in ipairs(list) do out[i] = e.key end
    return table.concat(out, " ")
end

local function stripEnd(P)
    for i = 1, P.strip:GetNumPoints() do
        local point, _, _, x = P.strip:GetPoint(i)
        if point == "RIGHT" then return P.actions:GetWidth() - x end
    end
end

T.test("api icons: the rows and their icons, left to right", function()
    local DUI, API, Box = world()
    T.eq(DUI.API.minor >= 28, true, "1.28")
    local rows = table.concat(API.IconRows(), " ")
    T.truthy(string.find(" " .. rows .. " ", " chat ", 1, true), "the chat's row: " .. rows)
    local icons = API.Icons("chat")
    T.eq(keys(icons), "whispers voice menu copy lock options")
    T.eq(icons[1].shown, true)
    T.eq(icons[2].shown, false, "the headset is off by default")
    T.isnil(icons[1].heldBy)
    T.eq(#API.Icons("nope"), 0, "an unknown row: nothing")
    T.eq(#API.Icons(nil), 0)
end)

T.test("api icons: a hidden icon leaves, the tabs get its room, API.Off brings it back", function()
    local DUI, API, Box = world()
    local me = API.For("Neon")
    local icons = Box.main.icons
    local tabsEnd = stripEnd(Box.main)
    T.eq(spot(icons.whispers), 4 * 26)
    local h = me.HideIcon("chat", "copy")
    T.truthy(h, "a handle")
    T.falsy(icons.copy:IsShown(), "copy is gone")
    T.eq(spot(icons.menu), 2 * 26, "the chat menu moved into its place")
    T.eq(spot(icons.whispers), 3 * 26)
    T.eq(stripEnd(Box.main), tabsEnd - 26, "the tabs got the room")
    local list = API.Icons("chat")
    T.eq(list[4].key, "copy")
    T.eq(list[4].shown, false)
    T.eq(list[4].heldBy, "Neon")
    -- The click it made room for still works from the plugin's own button.
    T.eq(API.ChatAction("copy"), true)
    API.Off(h)
    T.truthy(icons.copy:IsShown(), "back")
    T.eq(spot(icons.whispers), 4 * 26)
    T.eq(stripEnd(Box.main), tabsEnd)
    T.isnil(API.Icons("chat")[4].heldBy)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api icons: a moved icon takes its place, the rest close up, and goes back", function()
    local DUI, API, Box = world()
    local me = API.For("Neon")
    local icons = Box.main.icons
    local h = me.MoveIcon("chat", "options", 1)
    T.truthy(h)
    T.eq(keys(API.Icons("chat")), "options whispers voice menu copy lock")
    T.eq(spot(icons.lock), 0, "the padlock is now at the right end")
    T.eq(spot(icons.options), 4 * 26, "options leftmost of the five that show")
    T.eq(spot(icons.whispers), 3 * 26)
    -- The bubble switched off under the move: the order holds among the rest.
    DUI:Set("Chat", "whispersButton", false)
    stub.RunTimers()
    T.eq(spot(icons.options), 3 * 26)
    T.eq(spot(icons.menu), 2 * 26)
    DUI:Set("Chat", "whispersButton", true)
    stub.RunTimers()
    -- The same plugin changes its mind.
    T.truthy(me.MoveIcon("chat", "options", 3))
    T.eq(keys(API.Icons("chat")), "whispers voice options menu copy lock")
    API.Off(h)
    T.eq(keys(API.Icons("chat")), "whispers voice menu copy lock options")
    T.eq(spot(icons.options), 0)
    T.isnil(me.MoveIcon("chat", "options", "first"), "a place is a number")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api icons: a changed picture and name, kept through the lock's own swap", function()
    local DUI, API, Box = world()
    local me = API.For("Neon")
    local lock = Box.main.icons.lock
    local media = DUI.MEDIA
    T.eq(lock.icon:GetTexture(), media .. "ui-unlock.png")
    local h = me.SetIcon("chat", "lock", {
        icon = function(file) return file == "ui-lock.png" and "Interface\\AddOns\\Neon\\shut.tga" or "Interface\\AddOns\\Neon\\open.tga" end,
        tip = "Neon lock", desc = function() return "Neon's line" end,
    })
    T.truthy(h)
    T.eq(lock.icon:GetTexture(), "Interface\\AddOns\\Neon\\open.tga")
    DUI:Set("Chat", "locked", true)
    stub.RunTimers()
    T.eq(lock.icon:GetTexture(), "Interface\\AddOns\\Neon\\shut.tga", "the padlock shut: the plugin's shut picture")
    T.eq(Box.main.actions.Say("lock", "tip", "Own"), "Neon lock")
    T.eq(Box.main.actions.Say("lock", "desc", "Own"), "Neon's line")
    -- Its click is still Daylight UI's.
    lock:GetScript("OnClick")(lock, "LeftButton")
    T.eq(DUI:Get("Chat", "locked"), false)
    stub.RunTimers()
    -- Called again with less: what's left out goes back to Daylight UI's.
    T.truthy(me.SetIcon("chat", "lock", { tip = "Only the name" }))
    T.eq(lock.icon:GetTexture(), media .. "ui-unlock.png")
    T.eq(Box.main.actions.Say("lock", "tip", "Own"), "Only the name")
    T.eq(Box.main.actions.Say("lock", "desc", "Own"), "Own")
    -- Either handle lets go of what the plugin still holds on that icon.
    API.Off(h)
    T.eq(Box.main.actions.Say("lock", "tip", "Own"), "Own")
    T.isnil(me.SetIcon("chat", "lock", {}), "nothing to change: no handle")
    T.isnil(me.SetIcon("chat", "lock", { icon = 5 }))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api icons: a plugin's words that error leave Daylight UI's, and the error is the plugin's", function()
    local DUI, API, Box = world()
    local me = API.For("Neon")
    T.truthy(me.SetIcon("chat", "copy", { tip = function() error("neon bug") end }))
    T.eq(Box.main.actions.Say("copy", "tip", "Own"), "Own")
    T.eq(#stub.errors, 1, "reported once")
    T.truthy(string.find(tostring(stub.errors[1]), "neon bug", 1, true))
    stub.errors = {}
end)

T.test("api icons: one plugin per icon and thing, with a line in chat", function()
    local DUI, API, Box = world()
    local said = {}
    local print = DUI.Print
    DUI.Print = function(text) said[#said + 1] = text end
    local neon, brutal = API.For("Neon"), API.For("Brutal")
    local h = neon.HideIcon("chat", "copy")
    T.isnil(brutal.HideIcon("chat", "copy"))
    T.eq(#said, 1)
    T.truthy(string.find(said[1], "Neon", 1, true) and string.find(said[1], "Brutal", 1, true), said[1])
    T.truthy(brutal.MoveIcon("chat", "copy", 1), "another thing on the same icon is free")
    T.truthy(neon.SetIcon("chat", "lock", { tip = "N" }))
    T.isnil(brutal.SetIcon("chat", "lock", { icon = "ui-copy.png", tip = "B" }), "refused whole")
    T.eq(Box.main.icons.lock.icon:GetTexture(), DUI.MEDIA .. "ui-unlock.png", "nothing of it applied")
    API.Off(h)
    T.truthy(brutal.HideIcon("chat", "copy"), "free again")
    DUI.Print = print
end)

T.test("api icons: the player's switch under a hold, a fight, and a stand-in", function()
    local DUI, API, Box, ns = world()
    local me = API.For("Neon")
    local icons = Box.main.icons
    local h = me.HideIcon("chat", "copy")
    DUI:Set("Chat", "copyButton", false)
    stub.RunTimers()
    DUI:Set("Chat", "copyButton", true)
    stub.RunTimers()
    T.falsy(icons.copy:IsShown(), "the player's switch back on: still held away")
    DUI:Set("Chat", "copyButton", false)
    stub.RunTimers()
    API.Off(h)
    T.falsy(icons.copy:IsShown(), "let go: it follows the switch, which is off")
    DUI:Set("Chat", "copyButton", true)
    stub.RunTimers()
    T.truthy(icons.copy:IsShown())

    -- In a fight the icons are plain frames: the hide runs at once.
    stub.EnterCombat()
    local inFight = me.HideIcon("chat", "lock")
    T.falsy(icons.lock:IsShown(), "hidden in the fight")
    T.eq(spot(icons.copy), 26)
    stub.LeaveCombat()
    stub.RunTimers()

    -- A chat drawn whole by a plugin: the rows are away, the holds wait.
    local stand = me.StandIn("chat")
    stub.RunTimers()
    T.eq(Box.main.row:IsShown(), false)
    local moved = me.MoveIcon("chat", "options", 1)
    API.Off(stand)
    stub.RunTimers()
    T.eq(Box.main.row:IsShown(), true)
    T.falsy(icons.lock:IsShown(), "still hidden after the stand-in")
    T.eq(API.Icons("chat")[1].key, "options", "and the move made meanwhile shows")
    API.Off(inFight)
    API.Off(moved)
    T.truthy(icons.lock:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api icons: the chat menu's icon hidden hands the game's button back, and seats it again after", function()
    local btn
    local DUI, API, Box, ns = world({ before = function()
        btn = CreateFrame("Button", "ChatFrameMenuButton", UIParent)
    end })
    ChatFrame1EditBox.languageID = 7
    ns.ChatMenu.Pass()
    T.truthy(btn:IsMouseEnabled(), "seated on the icon")
    local me = API.For("Neon")
    local h = me.HideIcon("chat", "menu")
    T.isnil(Box.MenuIcon(), "no icon to sit on")
    T.falsy(btn:IsMouseEnabled(), "the game's button takes no clicks meanwhile")
    API.Off(h)
    T.eq(Box.MenuIcon(), Box.main.icons.menu)
    T.truthy(btn:IsMouseEnabled(), "back on its icon")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api icons: the second panel's row, held before the panel shows", function()
    local DUI, API, Box, ns = world()
    local me = API.For("Neon")
    T.falsy(Box.SideOn(), "no second panel yet")
    local h = me.HideIcon("chatside", "copy")
    T.truthy(h, "held ahead of time")
    ns.Tabs.ShowSide(true)
    stub.RunTimers()
    T.eq(keys(API.Icons("chatside")), "copy lock options")
    T.falsy(Box.side.icons.copy:IsShown(), "hidden as soon as the panel is made")
    T.truthy(Box.main.icons.copy:IsShown(), "the corner panel's copy is its own")
    T.eq(spot(Box.side.icons.lock), 26)
    API.Off(h)
    T.truthy(Box.side.icons.copy:IsShown())
    T.eq(spot(Box.side.icons.lock), 26)
    T.eq(spot(Box.side.icons.copy), 52)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api icons: Classic chat and back: the holds are still there", function()
    local DUI, API, Box = world()
    local me = API.For("Neon")
    local h = me.HideIcon("chat", "copy")
    DUI:Set("Chat", "style", "classic")
    stub.RunTimers()
    DUI:Set("Chat", "style", "daylight")
    stub.RunTimers()
    T.falsy(Box.main.icons.copy:IsShown())
    T.eq(spot(Box.main.icons.menu), 2 * 26)
    API.Off(h)
    T.truthy(Box.main.icons.copy:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The other rows take the same calls.

local PW = require("panelworld")

T.test("api icons: the meter's header buttons, on every meter window", function()
    local DUI = PW.login()
    local API, me = DUI.API, DUI.API.For("Neon")
    DUI.Motion.On = function() return false end
    local h = stub.infopanel.Meter.header
    T.eq(keys(API.Icons("meter")), "report reset new options")
    local hide = me.HideIcon("meter", "new")
    T.falsy(h.buttons.new:IsShown(), "gone")
    T.eq(spot(h.buttons.options), 0)
    T.eq(spot(h.buttons.reset), 20, "the rest close up")
    T.eq(spot(h.buttons.report), 40)
    T.eq(h.tools:GetWidth(), 60, "the strip is as wide as what's left")
    local move = me.MoveIcon("meter", "options", 1)
    T.eq(keys(API.Icons("meter")), "options report reset new")
    T.eq(spot(h.buttons.reset), 0)
    T.eq(spot(h.buttons.options), 40)
    -- A window made after takes the holds too.
    local id = API.AddMeterWindow("healing")
    stub.RunTimers()
    T.truthy(id)
    local rows = DUI.Widgets.IconRowsOf("meter")
    T.truthy(#rows >= 2, "each meter window has its row")
    for i, row in ipairs(rows) do
        T.falsy(row.icons.new:IsShown(), "window " .. i .. ": hidden")
        T.eq(table.concat(row.Order(), " "), "options report reset new")
    end
    API.Off(hide)
    API.Off(move)
    T.truthy(h.buttons.new:IsShown())
    T.eq(h.tools:GetWidth(), 80)
    T.eq(spot(h.buttons.report), 60)
    -- Its click is still the meter's.
    h.buttons.new:GetScript("OnClick")(h.buttons.new)
    T.eq(DUI.Widgets.menuOwner, h.buttons.new)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api icons: a window's header icons: hidden or moved, the tabs and title follow; held before the window is made", function()
    local DUI = stub.Load()
    local Win, API = DUI.Win, DUI.API
    DUI.Motion.On = function() return false end
    local me = API.For("Neon")
    local early = me.HideIcon("DaylightUILateWindow", "swap")
    T.truthy(early, "a window not made yet takes the hold")

    local name = "DaylightUIHeadWindow"
    local f = Win.New({ name = name, w = 500, h = 300 })
    local voiceOn = true
    local swap = Win.HeaderIcon(f, "ui-swap.png", "Swap", function() end, "swap")
    local gear = Win.HeaderIcon(f, "ui-options.png", "Options", function() end, "options")
    local voice = Win.HeaderIcon(f, "ui-voice.png", "Voice", function() end, "voice",
        { wanted = function() return voiceOn end, keep = true })
    Win.Tabs(f, { { id = "a", text = "Alpha" }, { id = "b", text = "Beta" } }, function() end)
    local tabs = f.tabs[1]:GetWidth() + f.tabs[2]:GetWidth() + 2 * Win.TAB_GAP
    local function titleRight()
        for i = 1, f.title:GetNumPoints() do
            local p, _, _, px = f.title:GetPoint(i)
            if p == "RIGHT" then return px end
        end
    end
    local function tabOn() return select(2, f.tabs[2]:GetPoint(1)) end
    T.eq(keys(API.Icons(name)), "voice options swap")
    T.eq(tabOn(), voice)

    -- The window leaving one out itself keeps its room, as it always has.
    voiceOn = false
    f.headerIcons.Layout()
    T.falsy(voice:IsShown())
    T.eq(f.headerRoom, 78, "its room stays")
    T.eq(tabOn(), voice, "and the tabs don't move")
    voiceOn = true
    f.headerIcons.Layout()
    T.truthy(voice:IsShown())

    -- A plugin hiding one closes the gap: the tabs and the title take the room.
    local h = me.HideIcon(name, "voice")
    T.falsy(voice:IsShown(), "gone")
    T.eq(f.headerRight, gear)
    T.eq(f.headerRoom, 52)
    T.eq(tabOn(), gear, "the tabs hang on the next icon")
    T.eq(select(4, f.tabs[2]:GetPoint(1)), -Win.TAB_GAP)
    T.eq(titleRight(), -(40 + 52 + tabs))
    API.Off(h)
    T.truthy(voice:IsShown(), "back")
    T.eq(f.headerRight, voice)
    T.eq(tabOn(), voice)
    T.eq(titleRight(), -(40 + 78 + tabs))

    local m = me.MoveIcon(name, "swap", 1)
    T.eq(keys(API.Icons(name)), "swap voice options")
    T.eq(spot(gear), 0, "the gear is now by the X")
    T.eq(spot(swap), 52)
    T.eq(f.headerRight, swap)
    T.eq(tabOn(), swap)
    API.Off(m)
    T.eq(spot(swap), 0)
    T.eq(tabOn(), voice)

    local all = { me.HideIcon(name, "voice"), me.HideIcon(name, "options"), me.HideIcon(name, "swap") }
    T.isnil(f.headerRight, "no icon left")
    T.eq(f.headerRoom, 0)
    T.eq(tabOn(), f.close, "the tabs hang on the X")
    T.eq(titleRight(), -(40 + tabs))
    for _, x in ipairs(all) do API.Off(x) end
    T.eq(f.headerRoom, 78)
    T.eq(tabOn(), voice)

    -- The window made after its hold.
    local g = Win.New({ name = "DaylightUILateWindow", w = 400, h = 300 })
    local late = Win.HeaderIcon(g, "ui-swap.png", "Swap", function() end, "swap")
    T.falsy(late:IsShown(), "hidden from the start")
    T.isnil(g.headerRight)
    T.eq(g.headerRoom, 0)
    API.Off(early)
    T.truthy(late:IsShown())
    T.eq(g.headerRight, late)
    T.eq(g.headerRoom, 26)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
