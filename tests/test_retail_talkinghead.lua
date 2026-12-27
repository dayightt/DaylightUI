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

-- The small version

local LONG = THRALL .. " Go to the Earthen Ring at once, and tell them what you have seen here. Do not come back without an answer."

-- Words as tall as the real font would make them in the small version's width.
local function measured(fs)
    function fs:GetStringHeight()
        local _, size = self:GetFont()
        local chars = math.floor(self:GetWidth() / (size * 0.45))
        return math.ceil(#(self:GetText() or "") / chars) * (size + 3)
    end
end

local function small(on) DaylightUI:Set("Skins", "talkingHeadSize", on and "small" or "normal"); stub.RunTimers() end

T.test("talking head: small has the picked mock-up's numbers, and the game's box shrinks with it", function()
    local Head, g = login()
    small(true)
    measured(Head.frame.text)
    say({ new = true, text = "Meet me at its edge." })
    settle()
    local f = Head.frame
    T.near(f.panel:GetWidth(), 340, 1); T.near(f.panel:GetHeight(), 58, 1)
    T.near(g.MainFrame.Model:GetWidth(), 88, 1)
    T.near(f.tab:GetHeight(), 22, 1); T.near(f.bar:GetHeight(), 4, 1)
    T.truthy(g:GetWidth() <= 370 and g:GetHeight() <= 125, "no clicks taken around it")
    T.eq(select(2, f.text:GetFont()), 12)
    small(false)
    T.near(f.panel:GetWidth(), 516, 1); T.near(f.panel:GetHeight(), 96, 1)
    T.eq(g:GetWidth(), 570); T.eq(g:GetHeight(), 155)
    T.near(g.MainFrame.Model:GetWidth(), 142, 1)
    T.eq(select(2, f.text:GetFont()), 15)
    clean()
end)

T.test("talking head: small grows for a long line, goes back for a short one, and never leaves the game's box", function()
    local Head, g = login()
    small(true)
    local f = Head.frame
    measured(f.text)
    say({ new = true, text = "Go." })
    settle()
    T.near(f.panel:GetHeight(), 58, 1)
    say({ line = 1, text = LONG })
    settle()
    local tall = f.panel:GetHeight()
    T.truthy(tall > 80, "taller: " .. tall)
    T.truthy(f.text:GetStringHeight() <= f.room, "every word fits")
    T.truthy(4 + tall + 17 <= g:GetHeight(), "the tab stays inside the game's box")
    say({ line = 1, text = LONG .. " " .. LONG })
    settle()
    T.truthy(4 + f.panel:GetHeight() + 17 <= g:GetHeight(), "the longest too")
    T.eq(select(2, f.text:GetFont()), 10)
    say({ line = 1, text = "Go." })
    settle()
    T.near(f.panel:GetHeight(), 58, 1)
    clean()
end)

T.test("talking head: small and normal swapped in the middle of a talk keep the words, the name and the layers", function()
    local Head, g = login()
    say({ new = true })
    settle()
    small(true)
    T.eq(Head.frame.text:GetText(), THRALL)
    T.near(Head.frame.panel:GetWidth(), 340, 1)
    stacked(Head, g, "small")
    small(false)
    T.near(Head.frame.panel:GetWidth(), 516, 1)
    stacked(Head, g, "normal")
    clean()
end)

T.test("talking head: small closed by its X leaves a small copy, and secret words don't error", function()
    local Head, g = login()
    small(true)
    say({ new = true })
    settle()
    g.MainFrame.CloseButton:GetScript("OnClick")(g.MainFrame.CloseButton)
    T.near(Head.ghost.panel:GetWidth(), 340, 1)
    say({ new = true })
    HW.line = { display = 1, duration = stub.Secret(4), line = stub.Secret(1), lines = stub.Secret(2),
                name = stub.Secret("Thrall"), text = stub.Secret(LONG), new = true }
    Head.Line()
    settle()
    T.truthy(4 + Head.frame.panel:GetHeight() + 17 <= g:GetHeight())
    clean()
end)

T.test("talking head: the test mode sample follows the size", function()
    local Head = login()
    DaylightUI.SetTestMode(true)
    T.near(Head.sample.panel:GetWidth(), 516, 1)
    small(true)
    T.near(Head.sample.panel:GetWidth(), 340, 1)
    T.near(Head.sample.model:GetWidth(), 88, 1)
    T.truthy(Head.sample.holder:GetWidth() <= 370)
    DaylightUI.SetTestMode(false)
    clean()
end)

T.test("talking head: the unlock handle shows, is as big as the version in use, and the wheel sizes it", function()
    local _, g = login({ before = function() Enum.EditModeSystem = Enum.EditModeSystem or {}; Enum.EditModeSystem.TalkingHeadFrame = 7 end })
    local Movers = DaylightUI.Movers
    Movers.Unlock()
    local h = Movers.Handle("game.TalkingHeadFrame")
    T.truthy(h and h:IsShown())
    T.near(h:GetWidth(), 570, 1)
    small(true)
    T.near(h:GetWidth(), g:GetWidth(), 1); T.near(h:GetHeight(), g:GetHeight(), 1)
    h:GetScript("OnMouseWheel")(h, -1)
    T.truthy(g:GetScale() < 1, "smaller")
    Movers.Lock()
    clean()
end)

-- The sample's or handle's spot from the middle of the screen, in screen units.
local function spotOf(f)
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    return x * f:GetScale(), y * f:GetScale()
end

T.test("talking head: in unlock mode the small sample goes where its handle goes, at the handle's size", function()
    local Head, g = login({ before = function() Enum.EditModeSystem = Enum.EditModeSystem or {}; Enum.EditModeSystem.TalkingHeadFrame = 7 end })
    local Movers, key = DaylightUI.Movers, "game.TalkingHeadFrame"
    -- The layout in use, as the game keeps it, with the head where it was put.
    local entry = { system = 7, isInDefaultPosition = true, settings = {}, anchorInfo = {} }
    DaylightUI.EditMode.ActiveLayout = function() return { systems = { entry } } end
    small(true)
    DaylightUI.SetTestMode(true)
    Movers.Unlock()
    local s, h = Head.sample.holder, Movers.Handle(key)
    -- While it is dragged, before anything is saved.
    h.GetCenter = function() return UIParent:GetWidth() / 2 - 300, UIParent:GetHeight() / 2 + 120 end
    h:GetScript("OnDragStart")(h)
    h:GetScript("OnUpdate")(h, 0.01)
    local x, y = spotOf(s)
    T.near(x, -300, 1, "follows the drag"); T.near(y, 120, 1)
    h:GetScript("OnDragStop")(h)
    settle()
    local saved = DaylightUI.DB.Positions()[key]
    x, y = spotOf(s)
    T.near(x, saved[1], 1, "dropped with it"); T.near(y, saved[2], 1)
    -- The wheel sizes it with the frame, and it stays put.
    h:GetScript("OnMouseWheel")(h, -1)
    T.truthy(g:GetScale() < 1)
    T.near(s:GetScale(), g:GetScale(), 0.001)
    x, y = spotOf(s)
    T.near(x, saved[1], 1); T.near(y, saved[2], 1)
    -- Locked, whatever the Edit Mode layout says: the head itself is there too.
    Movers.Lock()
    entry.isInDefaultPosition = true
    DaylightUI.SetTestMode(false); DaylightUI.SetTestMode(true)
    x, y = spotOf(s)
    T.near(x, saved[1], 1, "still there once locked"); T.near(y, saved[2], 1)
    DaylightUI.SetTestMode(false)
    clean()
end)

-- The game's bottom column, as in ManagedFrameSystem.lua: each time the head shows at its
-- default place, the column takes it back and lays it out. Edit Mode's own SetPoint and
-- ClearAllPoints stand over the plain ones (EditModeSystemTemplates.lua) and must stay the
-- game's to call. where.default = false: placed in Edit Mode, out of the column.
local function column(where)
    return function()
        Enum.EditModeSystem = Enum.EditModeSystem or {}
        Enum.EditModeSystem.TalkingHeadFrame = 7
        local g = HW.frame
        local box = CreateFrame("Frame", "BottomManagedFrameContainer", UIParent)
        where.box, where.wrapped = box, 0
        g.isManagedFrame = true
        g.SetPointBase, g.ClearAllPointsBase = g.SetPoint, g.ClearAllPoints
        g.SetPoint = function(self, ...) where.wrapped = where.wrapped + 1; return self:SetPointBase(...) end
        g.ClearAllPoints = function(self) where.wrapped = where.wrapped + 1; return self:ClearAllPointsBase() end
        g:HookScript("OnShow", function()
            if where.default == false then return end
            g:SetParent(box)
            g:ClearAllPointsBase()
            g:SetPointBase("BOTTOM", box, "BOTTOM", 0, 96)
        end)
        g.GetCenter = function(self)
            local p, _, _, x, y = self:GetPoint(1)
            local w, h = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
            if p == "CENTER" then return w + x, h + y end
            return w + (x or 0), (y or 0) + self:GetHeight() / 2
        end
    end
end

local KEY = "game.TalkingHeadFrame"

local function dragHead(x, y, during)
    local h = DaylightUI.Movers.Handle(KEY)
    h.GetCenter = function() return UIParent:GetWidth() / 2 + x, UIParent:GetHeight() / 2 + y end
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    h:GetScript("OnUpdate")(h, 0.01)
    if during then during() end
    h:GetScript("OnDragStop")(h)
    settle()
    stub.RunTimers()
end

for _, layout in ipairs({ "none", "own", "ours" }) do
    T.test("talking head: goes where its handle is, with no reload, on any Edit Mode layout: " .. layout, function()
        local where, saves = {}, 0
        local _, g = login({ before = column(where) })
        local EM, Movers = DaylightUI.EditMode, DaylightUI.Movers
        local entry = { system = 7, isInDefaultPosition = true, settings = {}, anchorInfo = {} }
        local l = { systems = { entry } }
        EM.ActiveLayout = function() return layout ~= "none" and l or nil end
        EM.IsActive = function() return layout == "ours" end
        EM.Ours = function() return layout == "ours" and l or nil end
        EM.WriteActive = function(fill) saves = saves + 1; fill(l); return true end
        EM.Write = function() saves = saves + 1; return true end
        DaylightUI.DB.General().gridSnap, DaylightUI.DB.General().magnet = false, false
        say({ new = true })
        T.eq(g:GetParent(), where.box, "the game's place until it is moved")
        Movers.Unlock()
        where.wrapped = 0
        dragHead(-700, -100, function()
            local x, y = spotOf(g)
            T.near(x, -700, 1, "along with the drag"); T.near(y, -100, 1)
        end)
        local x, y = spotOf(g)
        T.near(x, -700, 1, "where it was dropped"); T.near(y, -100, 1)
        Movers.Lock()
        stub.RunTimers()
        T.eq(saves, 0, "nothing to write"); T.isnil(stub.Asked(), "no reload to ask for")
        -- The next talk: the game puts it back in its column as it shows.
        HW.Close(); HW.Faded()
        say({ new = true })
        stub.RunTimers()
        x, y = spotOf(g)
        T.near(x, -700, 1, "the next talk too"); T.near(y, -100, 1)
        T.eq(g:GetParent(), UIParent, "out of the column")
        stub.FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
        stub.RunTimers()
        spotOf(g)
        T.eq(where.wrapped, 0, "Edit Mode's own functions are never called")
        -- A reset gives it back to the game.
        Movers.Unlock()
        Movers.Reset(KEY)
        T.eq(g:GetParent(), where.box); T.eq((g:GetPoint(1)), "BOTTOM")
        local _, _, _, _, hy = Movers.Handle(KEY):GetPoint(1)
        T.near(hy, 96 + 155 / 2 - UIParent:GetHeight() / 2, 1, "its handle there too")
        Movers.Lock()
        stub.RunTimers()
        T.isnil(stub.Asked())
        clean()
    end)
end

T.test("talking head: a spot saved before the head could follow it is used at the next talk, no drag needed", function()
    local where = {}
    local _, g = login({ before = column(where) })
    DaylightUI.DB.Positions()[KEY] = { -696, -104 }
    say({ new = true })
    stub.RunTimers()
    local x, y = spotOf(g)
    T.near(x, -696, 1); T.near(y, -104, 1)
    clean()
end)

T.test("talking head: one placed in the game's Edit Mode and never by its handle stays there", function()
    local where = { default = false }
    local _, g = login({ before = column(where) })
    g:ClearAllPointsBase()
    g:SetPointBase("TOPLEFT", UIParent, "TOPLEFT", 30, -40)
    say({ new = true })
    stub.RunTimers()
    T.eq((g:GetPoint(1)), "TOPLEFT")
    DaylightUI.Movers.Unlock(); DaylightUI.Movers.Lock()
    T.eq((g:GetPoint(1)), "TOPLEFT")
    DaylightUI.Movers.ResetAll()
    T.eq((g:GetPoint(1)), "TOPLEFT", "a reset of everything leaves it too")
    clean()
end)

T.test("talking head: moved in the middle of a talk, every piece stays on its layer", function()
    local where = {}
    local Head, g = login({ before = column(where) })
    DaylightUI.DB.General().gridSnap, DaylightUI.DB.General().magnet = false, false
    say({ new = true })
    -- A new parent makes the client deal new levels to what is inside.
    local real = g.SetParent
    g.SetParent = function(self, p) real(self, p); HW.Reparent() end
    DaylightUI.Movers.Unlock()
    dragHead(-300, 50)
    T.eq(g.MainFrame.Model:GetFrameLevel(), g:GetFrameLevel() + Head.MODEL)
    T.eq(g.MainFrame.CloseButton:GetFrameLevel(), g:GetFrameLevel() + Head.X)
    clean()
end)

T.test("talking head: normal until a player picks small", function()
    local Head = login()
    T.eq(DaylightUI:Get("Skins", "talkingHeadSize"), "normal")
    T.eq(Head.game:GetWidth(), 570)
    T.eq(stub.skins.DEFAULTS.talkingHeadSize, "normal")
end)

T.test("talking head: the size row sits by the talking head switches, and only does something with a head to size", function()
    for _, game in ipairs({ "retail", "forever" }) do
        stub.Load({ game = game, skins = true, qol = true, before = function() if game == "retail" then HW.Install() end end })
        local O = DaylightUI.Options
        local page, row = O.GetPage("QoL.qol")
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items) do if item.key == "talkingHeadSize" then row = item end end
        end
        T.eq(O.IsHidden(page, row), game == "forever", game)
        if game == "retail" then
            T.falsy(O.IsDisabled(page, row))
            O.Set(page, row, "small")
            T.eq(DaylightUI:Get("Skins", "talkingHeadSize"), "small")
            stub.RunTimers()
            T.near(stub.skins.TalkingHead.frame.panel:GetWidth(), 340, 1)
            DaylightUI:Set("QoL", "hideTalkingHead", true)
            T.truthy(O.IsDisabled(page, row), "no talking heads, nothing to size")
        end
        clean()
    end
end)

T.test("forever has no talking head: no frame, no switch, no test part", function()
    local Head = login({ game = "forever" })
    T.isnil(Head.frame)
    for _, s in ipairs(stub.skins.SWITCHES) do T.truthy(s.key ~= "talkinghead") end
    for _, p in ipairs(DaylightUI.TestBox.parts) do T.truthy(p.key ~= "talkinghead") end
end)
