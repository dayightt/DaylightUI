-- Retail's talking head in Daylight UI's look (DaylightUI_Skins/Packs/TalkingHead.lua),
-- over the game's own code (tests/headworld.lua).
local stub = require("stub")
local HW = require("headworld")

local THRALL = "The elements are restless, champion. Something stirs beneath the Maelstrom, and they will not name it."

local function login(opts)
    opts = opts or {}
    local g
    stub.Load({ game = opts.game or "retail", skins = true, before = function()
        if opts.game ~= "forever" then g = HW.Install() end
        if opts.before then opts.before() end
    end })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    return stub.skins.TalkingHead, g
end

local function settle()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 40 do if d then stub.RunOnUpdate(d, 0.05) end end
end

local function say(l)
    HW.Say({ name = l.name or "Thrall", text = l.text or THRALL, line = l.line or 0, lines = l.lines or 2,
             new = l.new, duration = l.duration, display = l.display, kit = l.kit })
end

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

T.test("talking head: the game's art is gone and Daylight UI's bar shows the name and words", function()
    local Head, g = login()
    say({ new = true, kit = "TalkingHeads-Horde" })
    settle()
    clean()
    T.truthy(g:IsShown(), "the game still runs it")
    for _, key in ipairs({ "BackgroundFrame", "PortraitFrame", "NameFrame", "TextFrame" }) do
        T.eq(g[key]:GetAlpha(), 0, key .. " unseen")
    end
    T.eq(g.MainFrame.Overlay:GetAlpha(), 0, "its glows unseen")
    for _, t in ipairs({ g.MainFrame.Sheen, g.MainFrame.TextSheen, g.MainFrame.Model.PortraitBg }) do
        T.eq(t:GetNumPoints(), 0, "no place to draw in, whatever the game sets on it")
    end
    local f = Head.frame
    T.truthy(f:IsShown() and f:GetAlpha() == 1)
    T.eq(f.text:GetText(), THRALL)
    T.truthy(string.find((f.name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "Thrall", 1, true), "the name on its tab")
    T.eq(g.MainFrame.Model.__display, 4527, "the game's own live head")
    T.eq(#HW.sounds, 1, "and its voice")
end)

T.test("talking head: the picked mock-up's numbers", function()
    local Head, g = login()
    say({ new = true })
    settle()
    local f = Head.frame
    T.eq(g:GetWidth(), 570, "the game's box stays, toasts stack on it"); T.eq(g:GetHeight(), 155)
    T.near(f.panel:GetWidth(), 516, 1); T.near(f.panel:GetHeight(), 96, 1)
    T.near(g.MainFrame.Model:GetWidth(), 142, 1)
    T.truthy(DaylightUI.Style.GetShell(f.panel) and DaylightUI.Style.GetShell(f.tab))
    T.near(f.tab:GetHeight(), 27, 1)
    T.near(f.bar:GetHeight(), 6, 1)
    T.truthy(g.MainFrame:DoesClipChildren(), "the head is cut at the voice line")
end)

-- What is drawn over what, from the back.
local function stacked(Head, g, when)
    local Style, f, main = DaylightUI.Style, Head.frame, g.MainFrame
    local order = { { "the panel's background", Style.GetShell(f.panel) }, { "the panel", f.panel }, { "the head", main.Model },
                    { "the shade", f.shade }, { "the voice line", f.bar }, { "the words", f.words } }
    for i = 2, #order do
        local under, over = order[i - 1], order[i]
        T.truthy(stub.DrawnLevel(over[2]) > stub.DrawnLevel(under[2]), when .. ": " .. over[1] .. " over " .. under[1])
        T.eq(over[2]:GetFrameStrata(), g:GetFrameStrata(), when .. ": " .. over[1] .. " in the frame's strata")
    end
    T.truthy(stub.DrawnLevel(main.CloseButton) > stub.DrawnLevel(f.panel), when .. ": the X over the panel")
    T.truthy(main.CloseButton:GetFrameLevel() > f.words:GetFrameLevel(), when .. ": the X takes the click")
    T.truthy(f.tab:GetFrameLevel() > Style.GetShell(f.tab):GetFrameLevel(), when .. ": the name over its tab")
end

T.test("talking head: the head stands in front of the panel, wherever the game moves its frame", function()
    local Head, g = login()
    say({ new = true })
    settle()
    stacked(Head, g, "a first talk")
    HW.Close(true); settle(); HW.Faded()
    say({ new = true, text = "Again." })
    settle()
    stacked(Head, g, "a second talk")
    -- The whole UI hidden and back (a film, Alt-Z) in the middle of a line.
    UIParent:Hide(); UIParent:Show()
    HW.Reparent()
    stub.RunTimers()
    stacked(Head, g, "the UI back mid-line")
    -- Raised, and Daylight UI's own pieces shuffled with it.
    g:SetFrameLevel(7)
    for _, h in ipairs({ Head.frame, Head.frame.panel, Head.frame.tab }) do
        h:SetFrameLevel(8)
        DaylightUI.Style.LevelShell(h)
    end
    DaylightUI.Style.GetShell(Head.frame.panel):SetFrameLevel(30)
    g.MainFrame.Model:SetFrameStrata("LOW")
    say({ line = 1, text = "Moved." })
    stacked(Head, g, "moved to another level")
    clean()
end)

T.test("talking head: the voice line runs for the line's length, on the client's own clock", function()
    local Head = login()
    say({ new = true, duration = 7 })
    local t = Head.frame.bar.__timer
    T.near(t[1]:GetTotalDuration(), 7, 0.01)
    T.eq(t[3], Enum.StatusBarTimerDirection.ElapsedTime, "it fills")
    say({ line = 1, text = "Meet me at its edge.", duration = 3 })
    T.near(Head.frame.bar.__timer[1]:GetTotalDuration(), 3, 0.01, "the next line has its own")
    clean()
end)

T.test("talking head: a diamond per line, lit up to the one being spoken, whether the game counts from 0 or 1", function()
    for _, first in ipairs({ 0, 1 }) do
        local Head = login()
        say({ new = true, line = first, lines = 3 })
        T.eq(Head.Lit(Head.frame), 1, "first line, counting from " .. first)
        say({ line = first + 1, lines = 3, text = "Second." })
        T.eq(Head.Lit(Head.frame), 2)
        say({ line = first + 2, lines = 3, text = "Third." })
        T.eq(Head.Lit(Head.frame), 3)
        T.eq(Head.Pips(Head.frame), 3)
        say({ new = true, line = first, lines = 1, text = "Just one." })
        T.eq(Head.Pips(Head.frame), 0, "nothing to count in a talk of one line")
        clean()
    end
end)

T.test("talking head: joined in the middle of a talk, its lines still count", function()
    local Head = login()
    say({ line = 2, lines = 3 })
    T.eq(Head.Lit(Head.frame), 3, "counting from 0 until a first line says otherwise")
    say({ line = 9, lines = 3, text = "Out of range." })
    T.eq(Head.Lit(Head.frame), 3, "never more than there are")
    clean()
end)

T.test("talking head: another speaker mid-talk takes the tab, and the head rises again", function()
    local Head, g = login()
    say({ new = true })
    settle()
    local rises = Head.rises
    say({ line = 1, name = "Jaina Proudmoore", text = "We are with you.", display = 2970 })
    settle()
    T.truthy(string.find((Head.frame.name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "Jaina Proudmoore", 1, true))
    T.eq(Head.frame.text:GetText(), "We are with you.")
    T.eq(g.MainFrame.Model.__display, 2970)
    T.eq(Head.rises, rises + 1)
    T.eq(Head.frame:GetAlpha(), 1)
    clean()
end)

T.test("talking head: it leaves with the game's fade, and a new talk in the middle of that fade comes back whole", function()
    local Head, g = login()
    say({ new = true })
    settle()
    HW.Close(true)
    settle()
    T.eq(Head.frame:GetAlpha(), 0, "faded")
    T.truthy(g:IsShown(), "the game's fade hasn't ended yet")
    say({ new = true, name = "Magni", text = "Champion!" })
    settle()
    T.eq(Head.frame:GetAlpha(), 1, "back for the new talk")
    T.eq(Head.frame.text:GetText(), "Champion!")
    HW.Close(true)
    settle()
    HW.Faded()
    T.falsy(g:IsShown(), "gone with the game's")
    T.falsy(Head.ghost and Head.ghost:IsVisible(), "already faded: no ghost to bring it back")
    clean()
end)

T.test("talking head: the X is the game's own button, stops the voice at once and leaves a fading copy", function()
    local Head, g = login()
    say({ new = true })
    settle()
    local x = g.MainFrame.CloseButton
    x:GetScript("OnClick")(x, "LeftButton")
    T.falsy(g:IsShown(), "closed at once")
    T.eq(HW.ignored, 1); T.eq(#HW.stopped, 1, "the voice stops")
    T.truthy(Head.ghost and Head.ghost:IsVisible(), "a copy fades")
    T.eq(Head.ghost.text:GetText(), THRALL)
    say({ new = true, text = "Again." })
    settle()
    T.eq(Head.frame:GetAlpha(), 1)
    clean()
end)

T.test("talking head: right-click anywhere closes it as before, nothing of Daylight UI's takes the mouse", function()
    local Head, g = login()
    say({ new = true })
    T.falsy(Head.frame:IsMouseEnabled()); T.falsy(Head.frame.panel:IsMouseEnabled()); T.falsy(Head.frame.tab:IsMouseEnabled())
    HW.game.Run(function() g:OnClick("RightButton") end)
    T.falsy(g:IsShown())
    clean()
end)

T.test("talking head: long words get smaller until they fit, short ones come back to full size", function()
    local Head = login()
    local Style = DaylightUI.Style
    local lines = { [Style.SIZE.head] = 7, [Style.SIZE.body] = 5, [Style.SIZE.small] = 4 }
    local long = true
    local fs = (function() say({ new = true, text = "Hi." }); return Head.frame.text end)()
    fs.GetStringHeight = function(self) local s = self.__duiSize or select(2, self:GetFont()); return (long and lines[Head.size] or 1) * (Head.size + 3) end
    say({ line = 1, text = string.rep("many words ", 30) })
    T.eq(Head.size, Style.SIZE.small)
    long = false
    say({ line = 1, text = "Short." })
    T.eq(Head.size, Style.SIZE.head)
    clean()
end)

T.test("talking head: in a fight and under a restriction, with secret words, nothing errors", function()
    local Head = login()
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    say({ new = true })
    T.eq(Head.frame.text:GetText(), THRALL)
    HW.line = { display = 1, duration = stub.Secret(4), line = stub.Secret(1), lines = stub.Secret(2),
                name = stub.Secret("Thrall"), text = stub.Secret("Hidden words"), new = true }
    Head.Line()
    settle()
    T.eq(stub.Plain(Head.frame.text:GetText()), "Hidden words")
    clean()
    T.eq(stub.secretArgErrors or 0, 0, "nothing refused")
    stub.LeaveCombat()
end)

T.test("talking head: with motion off it is there and gone at once", function()
    local Head, g = login({ before = function() _G.DaylightUIDB = _G.DaylightUIDB or {} end })
    DaylightUI:Set("general", "motion", false)
    stub.RunTimers()
    say({ new = true })
    T.eq(Head.frame:GetAlpha(), 1)
    T.near(Head.frame.panel:GetWidth(), 516, 1)
    HW.Close(true)
    T.eq(Head.frame:GetAlpha(), 0)
    clean()
end)

T.test("talking head: another addon that keeps the game's from showing keeps this one away too", function()
    local Head, g = login()
    g:UnregisterAllEvents()
    say({ new = true })
    T.falsy(g:IsShown())
    T.falsy(Head.up, "nothing started")
    clean()
end)

T.test("talking head: nothing runs while nobody talks", function()
    local Head = login()
    T.isnil(Head.frame:GetScript("OnUpdate"))
    say({ new = true })
    settle()
    T.isnil(Head.frame:GetScript("OnUpdate"), "the client runs the voice line")
end)

T.test("talking head: on for a profile from 3.1 too, and its switch gives the game's own back", function()
    local Head = login({ before = function()
        local windows = _G.DaylightUIDB and _G.DaylightUIDB.modules and _G.DaylightUIDB.modules.Skins
        if windows and windows.windows then windows.windows.talkinghead = nil end
    end })
    T.eq(DaylightUI:Get("Skins", "windows.talkinghead"), true)
    T.truthy(Head.frame)
    local off, g = login({ before = function()
        _G.DaylightUIDB = _G.DaylightUIDB or {}
        _G.DaylightUIDB.modules = _G.DaylightUIDB.modules or {}
        _G.DaylightUIDB.modules.Skins = { windows = { talkinghead = false } }
    end })
    T.isnil(off.frame)
    say({ new = true })
    T.eq(g.BackgroundFrame:GetAlpha(), 1, "the game's art still shows")
    clean()
end)

T.test("talking head: test mode shows a sample where the game puts it", function()
    local Head = login()
    DaylightUI.SetTestMode(true)
    T.truthy(Head.sample and Head.sample:IsShown())
    DaylightUI.SetTestPartShown("talkinghead", false)
    T.falsy(Head.sample:IsShown())
    DaylightUI.SetTestPartShown("talkinghead", true)
    DaylightUI.SetTestMode(false)
    T.falsy(Head.sample:IsShown())
    clean()
end)

T.test("talking head: a color or border change repaints it", function()
    local Head = login()
    say({ new = true })
    settle()
    DaylightUI:Set("general", "accent", "custom")
    DaylightUI:Set("general", "borderPx", 8)
    stub.RunTimers()
    T.near(Head.frame.panel:GetWidth(), 516, 1)
    clean()
end)

T.test("talking head: unlock mode has a handle for it", function()
    login({ before = function() Enum.EditModeSystem = Enum.EditModeSystem or {}; Enum.EditModeSystem.TalkingHeadFrame = 7 end })
    T.truthy(DaylightUI.Movers.Get("game.TalkingHeadFrame"))
end)

T.test("forever has no talking head: no frame, no switch, no test part", function()
    local Head = login({ game = "forever" })
    T.isnil(Head.frame)
    for _, s in ipairs(stub.skins.SWITCHES) do T.truthy(s.key ~= "talkinghead") end
    for _, p in ipairs(DaylightUI.TestBox.parts) do T.truthy(p.key ~= "talkinghead") end
end)
