-- The options window: its look, the rail and page list, the cards' columns
-- and chips, and search results. test_options.lua covers the registry.
local stub = require("stub")

local ALL = { module = true, actionbars = true, buffs = true, bags = true, nameplates = true, tooltip = true, procs = true,
              qol = true, chat = true, infopanel = true, skins = true, quests = true }

local function rowFor(pf, key)
    for _, card in ipairs(pf.cards) do
        for _, row in ipairs(card.rows) do
            if row.item.key == key then return row end
        end
    end
end

local function withLocale(locale, fn)
    local before = _G.GetLocale
    _G.GetLocale = function() return locale end
    local ok, err = pcall(fn)
    _G.GetLocale = before
    if not ok then error(err, 0) end
end

-- ---------------------------------------------------------------------
-- Look
-- ---------------------------------------------------------------------

T.test("every section has a color, an icon and a short name; an unknown one gets a fallback", function()
    local DUI = stub.Load(ALL)
    local Theme = DUI.OptionsTheme
    for _, s in ipairs(DUI.Options.Sections()) do
        T.truthy(Theme.SECTIONS[s.id], "a look for " .. s.id)
        local look = Theme.Section(s.id)
        T.eq(#look.color, 3, s.id .. " color")
        T.truthy(type(look.icon) == "string" and look.icon ~= "", s.id .. " icon")
        T.truthy(#look.short <= 8, s.id .. " short name fits the rail")
    end
    DUI.Options.RegisterSection("BuffLedger", "Buff Ledger", 135)
    local look = Theme.Section("BuffLedger")
    T.eq(look.icon, Theme.FALLBACK_ICON)
    T.eq(look.short, "Buff Ledger")
    T.eq(#look.color, 3)
    T.rgb(Theme.GradientAt(0), Theme.SWEEP[1], "the sweep starts blue")
    T.rgb(Theme.GradientAt(1), Theme.SWEEP[#Theme.SWEEP], "and ends orange")
end)

T.test("the body font follows the Appearance font on Latin-alphabet clients, Arial Narrow on the others", function()
    for _, locale in ipairs({ "enUS", "deDE" }) do
        withLocale(locale, function()
            local DUI = stub.Load()
            DUI:Set("general", "font", "fira")
            DUI.Style.PickFont()
            T.eq(DUI.Widgets.BODY, DUI.Style.FONTS.fira.file, locale .. " follows the chosen font")
            T.eq(DUI.Widgets.TITLE, DUI.Style.FONTS.fira.file)
            DUI:Set("general", "font", "poppins")
            DUI.Style.PickFont()
            T.eq(DUI.Widgets.BODY, DUI.Style.FONTS.poppins.file, locale .. " follows a change")
        end)
    end
    withLocale("ruRU", function()
        local DUI = stub.Load()
        DUI:Set("general", "font", "fira")
        DUI.Style.PickFont()
        T.eq(DUI.Widgets.BODY, "Fonts\\ARIALN.TTF", "a font that may lack Cyrillic is not used for the body")
    end)
    -- Korean and Chinese clients use the game's own font (their "Use my
    -- language's font" is on from the start).
    withLocale("koKR", function()
        _G.STANDARD_TEXT_FONT = "Fonts\\2002.TTF"
        local DUI = stub.Load()
        DUI:Set("general", "localFont", true)
        DUI.Style.PickFont()
        T.eq(DUI.Widgets.BODY, "Fonts\\2002.TTF")
        _G.STANDARD_TEXT_FONT = nil
    end)
end)

T.test("a font chosen in Appearance reaches the open options window at once", function()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("UnitFrames.player")
    local pf = DUI.OptionsPanel.PageFrame()
    local row = rowFor(pf, "player.width")
    local slider = row.control.box
    DUI:Set("general", "font", "fira")
    stub.RunTimers()
    local fira = DUI.Style.FONTS.fira.file
    T.eq(row.label.__font[1], fira, "a row's label")
    T.eq(pf.cards[1].title.__font[1], fira, "a card's title")
    T.eq(slider.__font[1], fira, "a slider's number box")
    T.eq(row.label.__font[2], 13, "the size is kept")
end)

T.test("a switch that's on fills with the player's accent (as every control); off, the plain track", function()
    local DUI = stub.Load({ module = true })
    DUI.Style.Accent = function() return 1, 0.96, 0.41 end      -- a rogue's yellow accent
    DUI.Style.AccentPair = function() return { 1, 0.9, 0.3 }, { 1, 0.96, 0.41 } end
    DUI.OptionsPanel.Show("UnitFrames.player")
    local row = rowFor(DUI.OptionsPanel.PageFrame(), "player.enabled")
    local track = row.control.track
    track.__gradient = nil
    row.control.Refresh()
    T.truthy(row.control.on, "the player frame is on")
    T.truthy(track.__gradient, "on: the gradient")
    local a = track.__gradient[2]
    T.near(a.r, 1, 1e-6, "the accent's own pair")
    DUI.Options.Set(row.page, row.item, false)
    row.control.Refresh()
    T.rgb(track.__vertex, DUI.Widgets.COLORS.track, "off: the plain track")
end)

T.test("a switch at rest slides nothing on a refresh; only a flip slides the knob (Motion), then stops", function()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("UnitFrames.player")
    local row = rowFor(DUI.OptionsPanel.PageFrame(), "player.enabled")
    local b = row.control
    local function run() for _ = 1, 60 do stub.RunOnUpdate(DUI.Motion.Driver(), 0.05) end end
    if DUI.Motion.Driver() then run() end
    local at = b.pos
    b.Refresh()
    T.eq(b.pos, at, "unchanged: nothing to slide")
    T.isnil(b:GetScript("OnUpdate"), "no OnUpdate of its own")
    DUI.Options.Set(row.page, row.item, false)
    b.Refresh()
    local from = b.pos
    b.Refresh()
    T.eq(b.goal ~= from, true, "flipped: the knob has somewhere to go")
    run()
    T.eq(b.pos, b.goal, "and gets there")
    T.truthy(b.pos ~= at, "the other end")
end)

T.test("a button is a small shell: the mouse traces the band in the accent, a press pushes in, off takes no clicks", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    DUI.Style.Accent = function() return 1, 0.96, 0.41 end
    DUI.Style.AccentPair = function() return nil end
    local b = W.Button(UIParent, "Go", 24)
    b:SetWidth(100)
    local function settle() for _ = 1, 40 do stub.RunOnUpdate(DUI.Motion.Driver(), 0.02) end end
    T.rgb(b.band.__vertex, W.BUTTON.band, "warm band at rest")
    T.falsy(b.trace.top:IsShown(), "no trace at rest")
    b:GetScript("OnEnter")(b)
    stub.RunOnUpdate(DUI.Motion.Driver(), 0.03)
    T.truthy(b.trace.top:IsShown() and b.trace.left:IsShown(), "two lights leave the top-left corner")
    T.truthy(b.trace.gleams[1]:IsShown(), "with a light on each end")
    T.truthy(b.trace.top:GetWidth() < 90, "partway")
    settle()
    T.eq(b.trace.p, 1, "traced all round")
    T.near(b.trace.top:GetWidth(), 98, 1, "the top full")
    T.truthy(b.trace.right:IsShown() and b.trace.bottom:IsShown(), "and the far sides")
    T.rgb(b.trace.right.__vertex, { 1, 0.96, 0.41 }, "in the player's accent")
    T.falsy(b.trace.gleams[1]:IsShown(), "the lights go once the ends meet")
    b:GetScript("OnMouseDown")(b)
    T.falsy(b.lit:IsShown(), "pressed: the lit line goes")
    b:GetScript("OnMouseUp")(b)
    T.truthy(b.lit:IsShown(), "let go: lit again")
    b:GetScript("OnLeave")(b)
    settle()
    T.eq(b.trace.p, 0, "leaving draws it back")
    T.falsy(b.trace.top:IsShown(), "dark again")
    b.SetActive(true)
    settle()
    T.eq(b.trace.p, 1, "switched on: lit all round")
    T.rgb(b.text.__textColor, W.COLORS.value, "white text")
    b.SetActive(false)
    settle()
    T.rgb(b.text.__textColor, W.BUTTON.text, "warm text")
    b.SetOff(true)
    T.falsy(b:IsEnabled(), "off: no clicks")
    T.rgb(b.band.__vertex, W.BUTTON.bandOff, "off: a dim band")
    b:GetScript("OnEnter")(b)
    settle()
    T.eq(b.trace.p, 0, "off: the mouse lights nothing")
    b.SetOff(false)
    T.truthy(b:IsEnabled(), "on again")
end)

T.test("the close X: warm at rest, the accent under the mouse, dim while pressed, calls back", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    DUI.Style.Accent = function() return 1, 0.96, 0.41 end
    local hit = 0
    local x = W.Close(UIParent, function() hit = hit + 1 end)
    T.rgb(x.icon.__vertex, DUI.Style.INK.LABEL, "warm tan at rest")
    x:GetScript("OnEnter")(x)
    T.rgb(x.icon.__vertex, { 1, 0.96, 0.41 }, "accent on hover")
    x:GetScript("OnMouseDown")(x)
    T.near(x.icon:GetAlpha(), 0.6, 0.01, "dimmer while pressed")
    x:GetScript("OnMouseUp")(x)
    x:GetScript("OnClick")(x)
    T.eq(hit, 1, "calls back")
    local r = x.__hitRect
    T.truthy(r and r[2] <= -W.CLOSE_REACH and r[3] <= -W.CLOSE_REACH and r[4] <= -W.CLOSE_REACH,
        "takes clicks past what it draws, easy to hit again and again")
    local game = CreateFrame("Button", nil, UIParent)
    W.DressClose(game)
    T.truthy(game.__hitRect and game.__hitRect[2] < 0, "the game's X dressed as ours reaches as far")
end)

-- While a game window shows a secret, its close button's IsMouseOver answers a
-- secret too (the game's API docs: secret when anchoring is secret), which can't
-- be compared. The X still stays lit after a click while the pointer is on it.
T.test("the game's X dressed as ours keeps its hover after a click when the button reads secret", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    DUI.Style.Accent = function() return 1, 0.96, 0.41 end
    local game = CreateFrame("Button", nil, UIParent)
    local x = W.DressClose(game)
    local asked = false
    function game:IsMouseOver() asked = true return stub.Secret(true) end
    game:GetScript("OnEnter")(game)
    game:GetScript("OnMouseDown")(game)
    game:GetScript("OnMouseUp")(game)
    T.rgb(x.__vertex, { 1, 0.96, 0.41 }, "still the accent: the pointer never left")
    T.falsy(asked, "the secret answer is never asked for")
    T.near(x:GetAlpha(), 1, 0.01, "no longer dimmed")
    game:GetScript("OnLeave")(game)
    T.rgb(x.__vertex, DUI.Style.INK.LABEL, "tan once the pointer leaves")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a tab: tan at rest, light on hover, picked in the accent with its line, off takes no clicks", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    DUI.Style.Accent = function() return 1, 0.96, 0.41 end
    DUI.Style.AccentPair = function() return nil end
    local t = W.Tab(UIParent, "Spells")
    t:SetWidth(60)
    T.rgb(t.text.__textColor, DUI.Style.INK.LABEL, "tan at rest")
    T.falsy(t.line:IsShown(), "no line")
    t:GetScript("OnEnter")(t)
    T.rgb(t.text.__textColor, DUI.Style.INK.VALUE, "light on hover")
    t.Pick(true)
    T.truthy(t.line:IsShown(), "picked: the line")
    T.rgb(t.line.__vertex, { 1, 0.96, 0.41 }, "in the accent")
    t.SetOff(true)
    T.falsy(t:IsEnabled(), "off: no clicks")
end)

T.test("a changed setting shows the reset arrow and no dot; resetting hides it", function()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("UnitFrames.player")
    local row = rowFor(DUI.OptionsPanel.PageFrame(), "player.width")
    T.falsy(row.reset:IsShown(), "default: no reset")
    DUI.Options.Set(row.page, row.item, row.item.min)
    T.truthy(row.reset:IsShown(), "changed: the reset arrow")
    T.falsy(row.dot, "no changed dot")
    row.reset:GetScript("OnClick")(row.reset)
    T.falsy(row.reset:IsShown(), "reset: no arrow")
end)

-- A row with its own set saves outside DUI:Set, so no SettingChanged redraws
-- the window: whatever resets the row has to redraw it, and the rows that dim
-- on it.
T.test("a row with its own set is redrawn by the reset arrow, the pad's Y and Reset page", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    local value = "b"
    DUI.Options.RegisterSection("Test", "Test", 500)
    DUI.Options.RegisterPage({ id = "test.own", section = "Test", label = "Own", scope = "Test",
        groups = { { label = "G", items = {
            { type = "dropdown", label = "Own", values = { a = "First", b = "Second" }, order = { "a", "b" },
              get = function() return value end, set = function(v) value = v end,
              default = function() return "a" end },
            { type = "toggle", label = "Hangs on it", get = function() return true end, set = function() end,
              disabled = function() return value == "b" end },
        } } } })
    P.Show("test.own")
    local rows = P.PageFrame().cards[1].rows
    local row, hangs = rows[1], rows[2]
    local y
    for _, e in ipairs(P.Frame().padKeys) do if e.key == "Y" then y = e end end
    local reset = P.ResetButton()
    local ways = {
        { "the arrow", function() row.reset:GetScript("OnClick")(row.reset) end },
        { "the pad's Y", function() y.run(row) end },
        { "Reset page", function()
            reset:Click()
            stub.Advance(1)   -- past W.CONFIRM_GAP: a real second click
            reset:Click()
        end },
    }
    for _, way in ipairs(ways) do
        value = "b"
        P.Refresh()
        T.eq(row.control.text:GetText(), "Second", way[1])
        T.truthy(row.reset:IsShown(), way[1] .. ": off its default")
        T.truthy(hangs.disabled, way[1] .. ": the row that hangs on it is off")
        way[2]()
        T.eq(value, "a", way[1] .. ": reset")
        T.eq(row.control.text:GetText(), "First", way[1] .. ": the box shows it")
        T.falsy(hangs.disabled, way[1] .. ": and the row that hangs on it wakes")
        stub.RunOnUpdate(DUI.Motion.Driver(), 1)   -- the arrow fades out
        T.falsy(row.reset:IsShown(), way[1] .. ": the arrow leaves")
    end
end)

T.test("rows are 30 px and grow for a label that wraps", function()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("UnitFrames.player")
    local row = rowFor(DUI.OptionsPanel.PageFrame(), "player.width")
    T.eq(row:GetHeight(), 30)
    row.label.GetStringHeight = function() return 30 end    -- two lines
    row.Measure()
    T.eq(row:GetHeight(), 42)
end)

T.test("a card's title is INK.TITLE, with an outline and the lit top line", function()
    local DUI = stub.Load({ module = true })
    DUI.OptionsPanel.Show("UnitFrames.player")
    local card = DUI.OptionsPanel.PageFrame().cards[1]
    T.rgb(card.title.__textColor, DUI.Style.INK.TITLE, "card heading")
    T.rgb(card.edge.__vertex, DUI.Widgets.COLORS.cardEdge, "outline")
    T.rgb(card.lit.__color, DUI.Widgets.COLORS.cardLit, "lit top line")
end)

T.test("a General change refreshes the open window once (the style repaint), a module change at once", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("appearance")
    stub.RunTimers()
    local n, orig = 0, P.Refresh
    P.Refresh = function(...) n = n + 1; return orig(...) end
    DUI:Set("general", "motion", false)
    T.eq(n, 0, "waits for the repaint the frame after")
    stub.RunTimers()
    T.eq(n, 1, "once, not twice")
    n = 0
    DUI:Set("UnitFrames", "player.width", 250)
    T.eq(n, 1, "a module's setting: at once")
    n = 0
    stub.EnterCombat()
    DUI:Set("general", "motion", true)
    T.eq(n, 1, "in a fight the repaint waits, so the window doesn't")
    stub.LeaveCombat()
    P.Refresh = orig
end)

-- ---------------------------------------------------------------------
-- The rail, the page list, the header and the window's size
-- ---------------------------------------------------------------------

-- The rail's rows, the header's plaque and title: tests/test_options_rail.lua.
T.test("a group opens again on the page it was left on this session", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.player")
    local target = P.PageButton("UnitFrames.target")
    target:GetScript("OnClick")(target)
    T.eq(P.Current(), "UnitFrames.target")
    P.GroupButton("home"):GetScript("OnClick")(P.GroupButton("home"))
    T.eq(P.Current(), "home")
    -- The other group's pages fold away with the rail's motion.
    stub.RunTimers()
    for _ = 1, 20 do stub.RunOnUpdate(DUI.Motion.Driver(), 0.05) end
    T.falsy(P.PageButton("UnitFrames.player"):IsShown(), "the other group's pages put away")
    P.GroupButton("unitframes"):GetScript("OnClick")(P.GroupButton("unitframes"))
    T.eq(P.Current(), "UnitFrames.target", "and comes back to the page it was left on")
end)

T.test("searching counts matches on the rail's groups and pages; ones without any dim", function()
    local DUI = stub.Load({ module = true })
    local P, INK = DUI.OptionsPanel, DUI.Style.INK
    P.Show("home")
    P.Search("height")
    T.truthy(tonumber(P.GroupButton("unitframes").count:GetText()) > 0, "counted on a closed group")
    P.Search("")
    P.Show("UnitFrames.player")
    P.Search("height")
    T.truthy(tonumber(P.PageButton(P.Current()).count:GetText()) > 0, "an open group's pages carry the counts")
    T.eq(P.GroupButton("unitframes").count:GetText(), "", "not its own row too")
    P.Search("debuffs from others")
    local none = P.GroupButton("supporters")
    T.truthy(none.empty, "Supporters has none")
    stub.RunOnUpdate(DUI.Motion.Driver(), 1)   -- a row's words ease to their color
    T.rgb(none.text.__textColor, INK.OFF, "dimmed")
    T.truthy(P.PageButton("UnitFrames.player").empty, "nor has the Player page")
    P.Search("")
    T.eq(P.GroupButton("unitframes").count:GetText(), "", "no counts once cleared")
    T.falsy(none.empty)
    stub.RunOnUpdate(DUI.Motion.Driver(), 1)
    T.rgb(none.text.__textColor, INK.LABEL)
end)

T.test("the header: the group's plaque, the page's title, its description", function()
    local DUI = stub.Load({ module = true })
    local P, Spaced = DUI.OptionsPanel, DUI.InstallerChrome.Spaced
    P.Show("UnitFrames.raid")
    local h = P.Header()
    T.eq(h.title:GetText(), "Raid 10")
    T.eq(stub.Text(h.plaque.text), Spaced("Unit frames"))
    T.eq(h.desc:GetText(), DUI.Options.GetPage("UnitFrames.raid").desc)
    T.isnil(h.section, "no section name beside the title")
    P.Show("patchnotes")
    T.eq(stub.Text(h.plaque.text), Spaced("What's new"))
end)

T.test("the window opens at 1000 x 680, resizes within limits, and keeps its size for the account", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.player")
    local f = P.Frame()
    T.eq(f:GetWidth(), 1000)
    T.eq(f:GetHeight(), 680)
    T.eq(P.PageFrame():GetWidth(), P.ContentWidth(), "the page as wide as its area")
    P.Resize(500, 300)
    T.eq(f:GetWidth(), 860, "no narrower than the least")
    T.eq(f:GetHeight(), 560)
    P.Resize(5000, 5000)
    T.eq(f:GetWidth(), math.floor(UIParent:GetWidth() + 0.5), "no bigger than the screen")
    P.Resize(1240, 720)
    T.eq(f:GetWidth(), 1240)
    T.eq(P.PageFrame():GetWidth(), P.ContentWidth(), "the page follows")
    T.eq(P.CONTENT_WIDTH, P.ContentWidth())
    T.deq(DUI.DB.Root().optionsWindow, { w = 1240, h = 720 }, "kept")

    DUI = stub.Load({ module = true, before = function() end })
    DUI.DB.Root().optionsWindow = { w = 1100, h = 700 }
    DUI.OptionsPanel.Show("home")
    T.eq(DUI.OptionsPanel.Frame():GetWidth(), 1100, "opened at the size kept")
end)

T.test("Ctrl + the wheel scales the options window, over its lists too", function()
    local DUI = stub.Load({ module = true, before = function() end })
    local P = DUI.OptionsPanel
    P.Show("home")
    local f = P.Frame()
    T.eq(f:GetScale(), 1)
    f:GetScript("OnMouseWheel")(f, 1)
    T.eq(f:GetScale(), 1, "no Ctrl: nothing")
    _G.IsControlKeyDown = function() return true end
    f:GetScript("OnMouseWheel")(f, 1)
    T.near(f:GetScale(), 1.05, 1e-6, "a step up")
    local sf = P.Scroll()
    sf:GetScript("OnMouseWheel")(sf, -1)
    sf:GetScript("OnMouseWheel")(sf, -1)
    T.near(f:GetScale(), 0.95, 1e-6, "the page's scroll hands it up")
    for _ = 1, 20 do f:GetScript("OnMouseWheel")(f, 1) end
    T.near(f:GetScale(), P.SCALE_MAX, 1e-6, "kept within its range")
    _G.IsControlKeyDown = nil
    T.near(DUI.DB.Root().optionsWindow.scale, P.SCALE_MAX, 1e-6, "kept")
    P.Resize(1000, 600)
    T.near(DUI.DB.Root().optionsWindow.scale, P.SCALE_MAX, 1e-6, "a resize keeps it")
    T.truthy(f:GetWidth() * P.SCALE_MAX <= UIParent:GetWidth() + 1, "still fits the screen")
end)

-- ---------------------------------------------------------------------
-- Cards in columns (the whole layout: test_options_page)
-- ---------------------------------------------------------------------

-- A column is at least W.COLUMN_MIN wide; as many as fit share the width
-- equally, with W.CARD_GAP between them, and one alone is at most 620.
local function columnWidth(W, width)
    local n = W.Columns(width)
    return math.min(620, (width - (n - 1) * W.CARD_GAP) / n), n
end

T.test("a page gets as many columns of at least 380 px as fit, no limit on how many", function()
    local W = stub.Load().Widgets
    T.eq(W.COLUMN_MIN, 380, "W.COLUMN_MIN")
    T.eq(W.CARD_GAP, 8, "W.CARD_GAP")
    T.eq(W.Columns(300), 1, "never none")
    T.eq(W.Columns(700), 1)
    T.eq(W.Columns(767), 1, "two of 380 and a gap need 768")
    T.eq(W.Columns(768), 2)
    T.eq(W.Columns(796), 2, "the default window's page")
    T.eq(W.Columns(1156), 3)
    T.eq(W.Columns(1600), 4)
    T.eq(W.Columns(2400), 6, "no maximum")
end)

T.test("cards go into the shortest column, in page order", function()
    local DUI = stub.Load({ module = true })
    local P, W = DUI.OptionsPanel, DUI.Widgets
    P.Show("UnitFrames.target")
    local pf = P.PageFrame()
    local colW, n = columnWidth(W, pf:GetWidth())
    T.eq(n, 2, "two columns at the default size")
    local bottoms = { 0, 0 }
    for _, card in ipairs(pf.cards) do
        if card:IsShown() then
            T.falsy(card.wide, card.group.label)
            local col = (card.offsetX or 0) < 1 and 1 or 2
            local other = col == 1 and 2 or 1
            T.near(card:GetWidth(), colW, 1, card.group.label .. " a column wide")
            T.near(card.offsetX or 0, col == 1 and 0 or colW + W.CARD_GAP, 1, card.group.label .. " at its column's left")
            T.near(card.offsetY, bottoms[col], 0.5, card.group.label .. " right under its column's last card")
            T.truthy(bottoms[col] <= bottoms[other], card.group.label .. " in the shorter column, the left one on a tie")
            if bottoms[col] == bottoms[other] then T.eq(col, 1, card.group.label .. " a tie goes left") end
            bottoms[col] = card.offsetY + (card.goalH or card:GetHeight()) + W.CARD_GAP
        end
    end
    T.truthy(bottoms[2] > 0, "the second column is in use")
    T.truthy(pf:GetHeight() >= math.max(bottoms[1], bottoms[2]) - W.CARD_GAP - 0.5, "the page as tall as its taller column")
end)

T.test("a card with a module's own content or a color pair spans every column", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("gradients")
    local pf = P.PageFrame()
    local colW, n = columnWidth(DUI.Widgets, pf:GetWidth())
    T.truthy(n > 1, "the page has columns")
    local wide = 0
    for _, card in ipairs(pf.cards) do
        if card:IsShown() and card.wide then
            wide = wide + 1
            T.eq(card:GetWidth(), pf:GetWidth(), card.group.label .. " full width")
            T.eq(card.offsetX, 0)
        elseif card:IsShown() then
            T.near(card:GetWidth(), colW, 1, card.group.label .. " a column wide")
        end
    end
    T.truthy(wide > 0, "the color pairs' cards are wide")
    T.truthy(DUI.Widgets.IsWide({ wide = true, items = {} }), "a group can ask")
end)

T.test("a color pair hidden right now leaves its card narrow; showing it widens the card", function()
    local DUI = stub.Load({ nameplates = true })
    local P = DUI.OptionsPanel
    P.Show("Nameplates.threat")
    local pf = P.PageFrame()
    pf.Layout("")
    local look
    for _, card in ipairs(pf.cards) do
        if card.group.label == "Threat colors" then look = card end
    end
    T.truthy(look, "Threat colors card")
    T.falsy(look.wide, "pairs hidden: a narrow card")
    T.near(look:GetWidth(), (columnWidth(DUI.Widgets, pf:GetWidth())), 1, "it sits in a column")
    T.truthy(look:GetWidth() < pf:GetWidth(), "narrower than the page")
    DUI:Set("Nameplates", "threatFill", "pair")
    pf.Layout()
    T.truthy(look.wide, "pairs shown: a wide card")
    T.eq(look:GetWidth(), pf:GetWidth())
end)

T.test("a narrow page is one column; a wide window three", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.colors")
    local pf = P.PageFrame()
    pf:SetWidth(500)
    pf.Layout("")
    local y = 0
    for _, card in ipairs(pf.cards) do
        if card:IsShown() then
            T.eq(card:GetWidth(), 500)
            T.eq(card.offsetX or 0, 0, "one column")
            T.eq(card.offsetY, y, "stacked")
            y = y + card:GetHeight() + DUI.Widgets.CARD_GAP
        end
    end
    -- One column on a page wider than 620 stays 620, at the left.
    pf:SetWidth(700)
    pf.Layout("")
    for _, card in ipairs(pf.cards) do
        if card:IsShown() and not card.wide then
            T.eq(card:GetWidth(), 620, card.group.label .. " capped alone")
            T.eq(card.offsetX or 0, 0)
        end
    end
    P.Resize(1365, 700)
    T.eq(DUI.Widgets.Columns(pf:GetWidth()), 3, "content " .. pf:GetWidth())
    local lefts, n = {}, 0
    for _, card in ipairs(pf.cards) do
        if card:IsShown() and not card.wide then
            local x = math.floor((card.offsetX or 0) + 0.5)
            if not lefts[x] then lefts[x] = true; n = n + 1 end
        end
    end
    T.eq(n, 3, "a third column in use")
end)

-- One list per page: no chips to pick a card, so every card with rows shows.
T.test("a page shows every card with rows to show; no chips pick one", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.colors")
    T.isnil(P.Chips, "no chips")
    local pf = P.PageFrame()
    for _, card in ipairs(pf.cards) do
        T.eq(card:IsShown(), (card.count or 0) > 0, card.group.label)
    end
    P.Show("UnitFrames.player")
    P.Show("UnitFrames.colors")
    T.isnil(pf.focus, "a page opens with all its cards")
end)

T.test("a card with nothing to show right now is left out", function()
    local DUI = stub.Load()
    local O = DUI.Options
    O.RegisterSection("Test", "Test", 500)
    O.RegisterPage({ id = "test.page", section = "Test", label = "Test", scope = "Test",
        defaults = { a = true, b = true, c = true }, groups = {
            { label = "One", items = { { type = "toggle", key = "a", label = "A" } } },
            { label = "Two", items = { { type = "toggle", key = "b", label = "B" } } },
            { label = "Hidden", items = { { type = "toggle", key = "c", label = "C", hidden = function() return true end } } },
        } })
    DUI.OptionsPanel.Show("test.page")
    local pf = DUI.OptionsPanel.PageFrame()
    T.truthy(pf.cards[1]:IsShown() and pf.cards[2]:IsShown(), "One and Two")
    T.falsy(pf.cards[3]:IsShown(), "not Hidden")
end)

-- Tabs: a long page's cards split into tabs, Basics first.
local function tabPage(DUI)
    local O = DUI.Options
    O.RegisterSection("Test", "Test", 500)
    O.RegisterPage({ id = "test.tabs", section = "Test", label = "Tabs", scope = "Test",
        defaults = { a = true, b = true, c = true, d = true }, groups = {
            { label = "Size", tab = "Basics", items = { { type = "toggle", key = "a", label = "A", desc = "A." } } },
            { label = "Health", items = { { type = "toggle", key = "b", label = "B", desc = "B." } } },
            { label = "Words", tab = "Text", items = { { type = "toggle", key = "c", label = "C", desc = "C." } } },
            { label = "Icons", tab = "Extras", items = { { type = "toggle", key = "d", label = "D", desc = "D." } } },
        } })
end

T.test("tabs: a page with tabs shows them instead of chips, its first tab's cards only", function()
    local DUI = stub.Load()
    tabPage(DUI)
    local P = DUI.OptionsPanel
    P.Show("test.tabs")
    local pf, tabs = P.PageFrame(), P.Tabs()
    T.truthy(tabs:IsShown(), "the tab row")
    T.eq(#pf.tabs, 3)
    T.eq(tabs.buttons[1].text:GetText(), "Basics")
    T.truthy(tabs.buttons[1].picked, "Basics picked first")
    T.eq(pf.tab, "Basics")
    T.eq(pf.cards[2].tab, "Basics", "a card without a tab sits on the one before it")
    T.truthy(pf.cards[1]:IsShown() and pf.cards[2]:IsShown())
    T.eq(#pf.cards, 2, "other tabs' cards not made yet")
    tabs.buttons[2]:Click()
    T.eq(pf.tab, "Text")
    T.truthy(tabs.buttons[2].picked and not tabs.buttons[1].picked)
    T.truthy(pf.cards[3]:IsShown())
    T.falsy(pf.cards[1]:IsShown())
    T.eq(pf.cards[3].offsetY, 0, "at the top")
end)

T.test("tabs: a jump, a search result and reopening the page pick the right tab", function()
    local DUI = stub.Load()
    tabPage(DUI)
    local P = DUI.OptionsPanel
    P.Show("test.tabs")
    local pf = P.PageFrame()
    local lit = P.JumpTo({ "d" })
    T.eq(pf.tab, "Extras", "the jump went to the row's tab")
    T.eq(#lit, 1, "its row lit")
    P.Show("UnitFrames.player")
    P.Show("test.tabs")
    T.eq(pf.tab, "Basics", "a page opens on its first tab")
    P.Search("words")
    T.falsy(P.Tabs():IsShown(), "no tabs while searching")
    P.OpenResult("test.tabs", { "c" })
    T.eq(pf.tab, "Text", "a result opens on its tab")
    T.truthy(P.Tabs():IsShown())
end)

-- The nameplates' sample is the same on every page, so a click on its level
-- or buffs points at settings kept on another of the module's pages.
T.test("jump: a sample's piece whose settings sit on another page of the module opens that page", function()
    local DUI = stub.Load()
    tabPage(DUI)
    DUI.Options.RegisterPage({ id = "test.other", section = "Test", label = "Other", scope = "Test",
        defaults = { e = true }, groups = {
            { label = "Level", items = { { type = "toggle", key = "e", label = "E", desc = "E." } } },
        } })
    local P = DUI.OptionsPanel
    P.Show("test.tabs")
    local lit = P.JumpTo({ "e" })
    T.eq(P.Current(), "test.other", "the page with the setting opened")
    T.eq(#lit, 1, "its row lit")
    P.Show("test.tabs")
    P.JumpTo({ "nowhere" })
    T.eq(P.Current(), "test.tabs", "a key no page has stays put")
end)

-- Lock after Unlock put the window back through Panel.Show, which opens a
-- page on its first tab: the scroll spot of tab 3 landed on tab 1.
T.test("tabs: locking again puts the window back on the tab and scroll spot you left", function()
    local DUI = stub.Load()
    tabPage(DUI)
    local P = DUI.OptionsPanel
    P.Show("test.tabs")
    P.SetTab("Extras")
    local scroll = P.PageFrame():GetParent()
    scroll:SetVerticalScroll(42)
    DUI.Movers.Unlock()
    DUI.Movers.Lock()
    T.eq(P.Current(), "test.tabs")
    T.eq(P.PageFrame().tab, "Extras", "the tab it was left on")
    T.eq(scroll:GetVerticalScroll(), 42)
end)

-- The one Reset page button stayed armed across a page switch: the next
-- page reset in one click.
T.test("Reset page armed on one page is plain again on the next", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.player")
    DUI:Set("UnitFrames", "player.width", 300)
    P.Refresh()
    local b = P.ResetButton()
    b:Click()
    T.truthy(b.armed)
    P.Show("UnitFrames.target")
    T.falsy(b.armed, "a page switch disarms it")
    T.eq(b.text:GetText(), "Reset page")
    b:Click()
    T.truthy(b.armed, "one click arms it again, resets nothing")
    b:Hide()
    T.falsy(b.armed, "hidden: disarmed")
end)

T.test("tabs: the frame pages open on Basics, the rest in Bars, Name, Text, Cast bar, Auras and Extras", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.party")
    local pf = P.PageFrame()
    T.deq(pf.tabs, { "Basics", "Bars", "Portrait", "Name", "Text", "Cast bar", "Auras", "Extras" })
    T.eq(pf.tab, "Basics")
    T.eq(pf.Find("party.width").tab, "Basics", "size in Basics")
    T.eq(pf.Find("party.direction").tab, "Basics", "layout in Basics")
    T.eq(pf.Find("party.fade.mode").tab, "Basics", "visibility in Basics")
    T.eq(pf.Find("party.media.health").tab, "Bars", "bar texture out of Basics")
    T.eq(pf.Find("party.showPercent").tab, "Text")
    T.eq(pf.Find("party.nameColor").tab, "Name", "the name's rows on their own tab")
    T.eq(pf.Find("partyCastbar.at").tab, "Cast bar", "the cast bar's rows on theirs")
    T.eq(pf.Find("party.indicators.show").tab, "Auras")
    local rows = 0
    for _, card in ipairs(pf.cards) do
        if card:IsShown() then rows = rows + (card.count or 0) end
    end
    T.truthy(rows <= 30, "Basics is short: " .. rows .. " rows")
    for _, id in ipairs({ "player", "target", "focus", "pet", "targettarget", "raid" }) do
        P.Show("UnitFrames." .. id)
        T.eq(P.PageFrame().tabs[1], "Basics", id)
        T.truthy(P.Tabs():IsShown(), id .. " tab row")
    end
end)

T.test("tabs: Raid 20 following Raid 10 shows only its Raid size card", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.raid20")
    local pf = P.PageFrame()
    local shown = {}
    for _, card in ipairs(pf.cards) do if card:IsShown() then shown[#shown + 1] = card.group.label end end
    T.deq(shown, { "Raid size" })
    T.falsy(P.Tabs():IsShown(), "no tabs with one card")
    for _, hit in ipairs(DUI.Options.Search("tiles per line")) do
        T.eq(hit.page.id, "UnitFrames.raid", "search skips the following sizes' copies")
    end
    DUI.Options.GetPage("UnitFrames.raid20").groups[1].items[1].set(false)
    P.Refresh()
    T.truthy(P.Tabs():IsShown(), "its own setup: all its tabs")
end)

-- Picker cards: one card editing one of several alike things ("Settings for").
local function pickPage(DUI)
    local O = DUI.Options
    O.RegisterSection("Test", "Test", 500)
    local saved = {}
    DUI.pickSaved = saved
    local function rows(n)
        return { { type = "slider", key = "s" .. n .. ".size", label = "Square size", min = 1, max = 9, desc = "Size.",
                   get = function() return saved[n] or 2 end, set = function(v) saved[n] = v end,
                   default = function() return 2 end },
                 { type = "toggle", key = "s" .. n .. ".on", label = "Square glow", desc = "Glow." } }
    end
    local defaults = {}
    for n = 1, 3 do defaults["s" .. n] = { size = 2, on = false } end
    local card = O.PickCard({ label = "Squares", desc = "The squares.", pickDesc = "Which square the rows below set.",
        choices = { { id = "1", label = "Square 1", items = rows(1) }, { id = "2", label = "Square 2", items = rows(2) },
                    { id = "3", label = "Square 3", items = rows(3) } },
        copy = { label = "Copy from", desc = "Another square.", button = "Copy the square", buttonDesc = "Copies it.",
                 fn = function(from, to) saved[tonumber(to)] = saved[tonumber(from)] end } })
    O.RegisterPage({ id = "test.pick", section = "Test", label = "Pick", scope = "Test", defaults = defaults,
        groups = { card } })
    return card
end

T.test("picker card: a Settings for row, only the picked thing's rows show", function()
    local DUI = stub.Load()
    pickPage(DUI)
    DUI.Options.Validate({}, {})
    local errors = DUI.Options.ValidatePage(DUI.Options.GetPage("test.pick"))
    T.eq(#errors, 0, table.concat(errors, "; "))
    local P = DUI.OptionsPanel
    P.Show("test.pick")
    local pf = P.PageFrame()
    local card, row1 = pf.Find("s1.size")
    local _, row2 = pf.Find("s2.size")
    T.truthy(row1:IsShown(), "square 1 first")
    T.falsy(row2:IsShown())
    local picker = card.rows[1]
    T.eq(picker.item.label, "Settings for")
    picker.item.set("2")
    P.Refresh()
    T.truthy(row2:IsShown())
    -- the row going away fades first, then hides
    for _ = 1, 60 do
        local d = DUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 60) end
    end
    T.falsy(row1:IsShown())
    -- A jump to square 3's row picks square 3.
    local lit = P.JumpTo({ "s3.on" })
    T.eq(#lit, 1)
    T.eq(picker.item.get(), "3")
end)

T.test("picker card: search finds the picked one's rows; Reset page and Copy reach every one", function()
    local DUI = stub.Load()
    pickPage(DUI)
    local O = DUI.Options
    T.eq(#O.Search("square glow"), 1, "one row, not three")
    local saved = DUI.pickSaved
    saved[3] = 7
    local page = O.GetPage("test.pick")
    local card = page.groups[1]
    card.items[1].set("1")
    local from = card.items[2]
    T.eq(from.label, "Copy from")
    from.set("3")
    card.items[3].func()
    T.eq(saved[1], 7, "copied onto the picked one")
    O.ResetPage(page)
    T.eq(saved[3], 2, "Reset page: a hidden one too")
    T.eq(saved[1], 2)
end)

T.test("picker card: picking a Copy from source wakes the Copy button", function()
    local DUI = stub.Load()
    local spec = pickPage(DUI)
    local O, P = DUI.Options, DUI.OptionsPanel
    P.Show("test.pick")
    local card = P.PageFrame().Find("s1.size")
    local button
    for _, row in ipairs(card.rows) do
        if row.item and row.item.label == "Copy the square" then button = row end
    end
    T.truthy(button, "the Copy row")
    T.truthy(button.disabled, "off until a source is picked")
    O.Set(O.GetPage("test.pick"), spec.items[2], "3")
    T.falsy(button.disabled, "on once one is")
end)

T.test("no tabs while searching; they come back after", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.target")
    T.truthy(P.Tabs():IsShown(), "a page with tabs")
    P.Search("width")
    T.falsy(P.Tabs():IsShown(), "searching")
    P.Search("")
    T.truthy(P.Tabs():IsShown())
end)

T.test("a click on a frame's part opens its tab and lights its rows", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.target")
    local pf = P.PageFrame()
    local card = pf.Find("target.showName")
    local text = pf.Find("targetText.name")
    T.eq(card, text, "the name's settings share a card")
    local lit = P.JumpTo({ "target.showName", "targetText.name" })
    T.eq(pf.tab, "Name", "its tab")
    T.isnil(pf.focus, "a tabbed page shows the whole tab")
    T.truthy(card:IsShown())
    T.eq(#lit, 2, "both rows lit")
    P.JumpTo({ "target.width", "target.showName" })
    T.eq(pf.tab, "Basics", "the first setting's tab")
end)

T.test("a click on a part of a page without tabs lights its rows with every card still shown", function()
    local DUI = stub.Load()
    local O = DUI.Options
    O.RegisterSection("Test", "Test", 500)
    O.RegisterPage({ id = "test.focus", section = "Test", label = "Focus", scope = "Test",
        defaults = { a = true, b = true, c = true }, groups = {
            { label = "One", items = { { type = "toggle", key = "a", label = "A", desc = "A." },
                                       { type = "toggle", key = "b", label = "B", desc = "B." } } },
            { label = "Two", items = { { type = "toggle", key = "c", label = "C", desc = "C." } } },
        } })
    local P = DUI.OptionsPanel
    P.Show("test.focus")
    local pf = P.PageFrame()
    local lit = P.JumpTo({ "a", "b" })
    T.isnil(pf.focus, "no card alone: nothing would bring the others back")
    T.truthy(pf.cards[1]:IsShown() and pf.cards[2]:IsShown(), "every card")
    T.eq(#lit, 2, "both rows lit")
    lit = P.JumpTo({ "c" })
    T.eq(#lit, 1, "a row of the other card lit")
end)

-- ---------------------------------------------------------------------
-- Search
-- ---------------------------------------------------------------------

T.test("starting a search closes an open dropdown list", function()
    local DUI = stub.Load({ module = true })
    local P, W = DUI.OptionsPanel, DUI.Widgets
    P.Show("UnitFrames.player")
    local dropdown
    for _, card in ipairs(P.PageFrame().cards) do
        for _, row in ipairs(card.rows) do
            if row.item.type == "dropdown" and not dropdown then dropdown = row.control end
        end
    end
    dropdown:Click()
    T.eq(W.menuOwner, dropdown, "open")
    P.Search("width")
    T.isnil(W.menuOwner, "closed")
end)

local function resultBlock(P, pageId)
    for _, b in ipairs(P.Results().blocks) do
        if b:IsShown() and b.heading.pageId == pageId then return b end
    end
end

T.test("two letters or more: every matching setting, live, in a card per page", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.player")
    P.Search("w")
    T.falsy(P.Results():IsShown(), "one letter: still the page")
    P.Search("width")
    local res = P.Results()
    T.truthy(res:IsShown(), "the results")
    T.falsy(P.PageFrame():IsShown(), "in the page's place")
    T.falsy(P.Strip():IsShown(), "no sample")
    T.eq(P.Header().title:GetText(), "Search")
    local hits = DUI.Options.Search("width")
    T.eq(P.Header().desc:GetText(), #hits .. " settings match.")
    -- A few rows a page until its heading is clicked.
    local perPage = {}
    for _, h in ipairs(hits) do perPage[h.page.id] = (perPage[h.page.id] or 0) + 1 end
    local want = 0
    for _, n in pairs(perPage) do want = want + math.min(n, DUI.OptionsResults.PER_PAGE) end
    T.eq(#res.shown, want, "up to 5 rows for each page")
    local b = resultBlock(P, "UnitFrames.player")
    T.eq(b.heading.text:GetText(), "Unit frames › Player")
    T.rgb(b.heading.text.__textColor, DUI.OptionsTheme.SECTIONS.UnitFrames.color)
    T.truthy(res.Row("player.width"), "the player's width among them")
    T.truthy(res.Row("raid.width"), "and the raid's")
end)

-- The results flow by the page's own column rule: columns of at least 380,
-- one alone at most 620, and a lone block stays a column wide.
T.test("search results use the page's columns, a lone block a column wide", function()
    local DUI = stub.Load({ module = true })
    local P, W, O = DUI.OptionsPanel, DUI.Widgets, DUI.Options
    -- A setting no other page has, for a search with one block.
    O.RegisterSection("Test", "Test", 500)
    O.RegisterPage({ id = "test.lone", section = "Test", label = "Test", scope = "Test",
        defaults = { a = true }, groups = {
            { label = "One", items = { { type = "toggle", key = "a", label = "Zephyrquill" } } },
        } })
    P.Show("UnitFrames.player")
    local function check(where)
        local res = P.Results()
        local width = res:GetWidth()
        local n = W.Columns(width)
        local colW = math.min(620, (width - (n - 1) * W.CARD_GAP) / n)
        local count = 0
        for _, b in ipairs(res.blocks) do
            if b:IsShown() then
                count = count + 1
                T.near(b:GetWidth(), colW, 1, where .. ": a block is one of " .. n .. " columns' width")
                local _, _, _, x = b:GetPoint(1)
                local col = math.floor(x / (colW + W.CARD_GAP) + 0.5)
                T.near(x, col * (colW + W.CARD_GAP), 1, where .. ": at a column's left")
                T.truthy(col < n, where .. ": inside the columns")
            end
        end
        return count, n
    end
    P.Search("width")
    local many, n = check("width")
    T.truthy(many > n, "more blocks than columns")
    P.Search("")
    P.Show("UnitFrames.player")
    P.Search("zephyrquill")
    local one = check("one block")
    T.eq(one, 1, "one block")
    P.Resize(1365, 700)
    P.Search("width")
    local _, wide = check("1365 wide")
    T.eq(wide, 3, "three columns at 1365")
end)

T.test("options: a custom row's search words find it", function()
    local DUI = stub.Load({ module = true })
    local built = 0
    local function custom(search)
        return { type = "custom", label = "Message boxes", search = search,
            build = function(row) built = built + 1; row.box = CreateFrame("Frame", nil, row) end,
            height = function() return 40 end }
    end
    local worded, bare = custom("zephyr message"), custom(nil)
    DUI.Options.RegisterSection("Test", "Test", 900)
    DUI.Options.RegisterPage({ id = "Test.custom", section = "Test", label = "Custom", scope = "general", defaults = {},
        groups = { { label = "Whispers", items = { worded, bare } } } })
    local function mine(query)
        local out = {}
        for _, hit in ipairs(DUI.Options.Search(query)) do
            if hit.page.id == "Test.custom" then out[#out + 1] = hit.item end
        end
        return out
    end
    local hits = mine("zephyr")
    T.eq(#hits, 1, "only the row that names its words")
    T.eq(hits[1], worded)
    T.eq(#mine("Message boxes"), 1, "its label too, once it is searchable")
    local P = DUI.OptionsPanel
    P.Show("Test.custom")
    P.Search("zephyr")
    T.eq(#P.Results().shown, 1, "the results show it")
    T.truthy(P.Results().shown[1].box, "drawn by its own build")
    T.eq(P.Results().shown[1]:GetHeight(), 40, "at its own height")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("searching paging finds the bars' page rows, though their labels say only page", function()
    local DUI = stub.Load({ module = true, actionbars = true })
    local keys = {}
    for _, hit in ipairs(DUI.Options.Search("paging")) do keys[#keys + 1] = hit.item.key or "" end
    local joined = table.concat(keys, " ")
    T.truthy(joined:find("bars.main.paging.shift", 1, true), "bar 1's Shift page: " .. joined)
    T.truthy(joined:find("bars.main.autoPage", 1, true), "bar 1's forms switch")
end)

T.test("a setting shared by two pages (the Quick actions) gets a row in each card: no empty card", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    for _, query in ipairs({ "reset", "frames" }) do
        P.Search(query)
        local res = P.Results()
        local n = 0
        for _, b in ipairs(res.blocks) do
            if b:IsShown() then
                local rows = 0
                for _, row in ipairs(res.shown) do
                    if row:GetParent() == b and row:IsShown() then rows = rows + 1 end
                end
                T.truthy(rows > 0, query .. ": " .. b.heading.text:GetText() .. " " .. b.heading.card:GetText() .. " has rows")
                n = n + rows
            end
        end
        T.eq(n, #res.shown, query .. ": every result row sits in a card")
    end
end)

T.test("the counts on the page list match the results (hidden settings left out of both)", function()
    local DUI = stub.Load(ALL)
    local O = DUI.Options
    for _, query in ipairs({ "font", "reset", "frames", "show", "width" }) do
        local perPage = {}
        for _, hit in ipairs(O.Search(query)) do
            perPage[hit.page] = (perPage[hit.page] or 0) + 1
        end
        for _, page in O.Pages() do
            T.eq(O.CountMatches(page, query), perPage[page] or 0, query .. " on " .. page.id)
        end
    end
end)

T.test("a change made in the results is made at once", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    P.Search("width")
    local row = P.Results().Row("player.width")
    local box = row.control.box
    box:SetText("200")
    box:GetScript("OnEnterPressed")(box)
    T.eq(DUI.Options.Get(row.page, row.item), 200)
    T.truthy(P.Results().Row("player.width").reset:IsShown(), "shown changed")
end)

T.test("a setting changed elsewhere while the results show is shown changed there", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    P.Search("width")
    local row = P.Results().Row("player.width")
    T.falsy(row.reset:IsShown(), "default at first")
    DUI:Set("UnitFrames", "player.width", row.item.min)
    local driver = DUI.Motion.Driver()   -- the number rolls to its new value
    for _ = 1, 20 do stub.RunOnUpdate(driver, 0.05) end
    row = P.Results().Row("player.width")
    T.truthy(row.reset:IsShown(), "re-read after the change")
    T.eq(row.control.box:GetText(), DUI.Widgets.FormatValue(row.item, row.item.min))
end)

T.test("a result's heading opens its page there and lights the settings", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    P.Nav().searchBox:SetText("width")
    stub.RunTimers()
    local b = resultBlock(P, "UnitFrames.raid")
    b.heading:Click()
    T.eq(P.Current(), "UnitFrames.raid")
    T.falsy(P.Results():IsShown(), "the search over")
    T.eq(P.Nav().searchBox:GetText(), "", "and its box empty")
    local _, row = P.PageFrame().Find("raid.width")
    T.truthy(row.flash and row.flash:IsShown(), "lit up")
end)

T.test("at most 60 results; a line says how many more", function()
    local DUI = stub.Load(ALL)
    local P = DUI.OptionsPanel
    P.Show("home")
    local hits = DUI.Options.Search("show")
    T.truthy(#hits > DUI.OptionsResults.MAX, #hits .. " matches")
    P.Search("show")
    local res = P.Results()
    T.truthy(#res.shown <= DUI.OptionsResults.MAX, #res.shown .. " rows")
    T.truthy(res.more:IsShown())
    -- The line counts the rows of pages left off the list.
    local listed = {}
    for _, b in ipairs(res.blocks) do
        if b:IsShown() then listed[b.heading.pageId] = true end
    end
    local away = 0
    for _, h in ipairs(hits) do if not listed[h.page.id] then away = away + 1 end end
    T.truthy(away > 0)
    T.eq(res.more:GetText(), "And " .. away .. " more: keep typing to narrow it down.")
end)

T.test("results from the page you're on come first", function()
    local DUI = stub.Load(ALL)
    local P = DUI.OptionsPanel
    local hits = DUI.Options.Search("fade")
    -- A section whose matches come late in window order.
    local here = hits[#hits].page
    P.Show(here.id)
    P.Search("fade")
    local shown = P.Results().shown
    T.eq(shown[1].page.id, here.id, "your page first")
    local left = false
    for _, row in ipairs(shown) do
        if row.page.id ~= here.id then left = true
        else T.falsy(left, "no result of this page after another's") end
    end
    T.truthy(left, "the other pages still follow")
end)

T.test("nothing matching says so", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    P.Search("zzzz")
    T.truthy(P.EmptyText():IsShown())
    T.eq(P.EmptyText():GetText(), "No settings match \"zzzz\".")
    T.eq(P.Header().desc:GetText(), "0 settings match.")
    P.Search("")
    T.falsy(P.EmptyText():IsShown())
end)

T.test("clearing the search goes back to the page, scrolled where it was", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.target")
    local scroll = P.PageFrame():GetParent()
    scroll:SetVerticalScroll(40)
    P.Search("width")
    T.eq(scroll:GetVerticalScroll(), 0, "results from the top")
    P.Search("")
    T.eq(P.Current(), "UnitFrames.target")
    T.truthy(P.PageFrame():IsShown())
    T.eq(scroll:GetScrollChild(), P.PageFrame())
    T.eq(scroll:GetVerticalScroll(), 40, "where it was")
    T.eq(P.Header().title:GetText(), "Target")
    T.truthy(P.Strip():IsShown(), "its sample back")
end)

T.test("clicking a page while searching ends the search and opens it", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("UnitFrames.player")
    P.Nav().searchBox:SetText("width")
    stub.RunTimers()
    local raid = P.PageButton("UnitFrames.raid")
    raid:Click()
    T.eq(P.Current(), "UnitFrames.raid")
    T.falsy(P.Results():IsShown())
    T.eq(P.Nav().searchBox:GetText(), "")
end)

T.test("dragging the corner pins the window's top-left, so the corner follows the mouse", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    local f = P.Frame()
    f.GetLeft = function() return 300 end
    f.GetTop = function() return 900 end
    local grip = f.grip   -- the window kit's (Win.Grip)
    T.truthy(grip, "the grip")
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    local point, rel, relPoint, x, y = f:GetPoint(1)
    T.eq(point, "TOPLEFT")
    T.eq(rel, UIParent)
    T.eq(relPoint, "BOTTOMLEFT")
    T.eq(x, 300)
    T.eq(y, 900)
end)

T.test("dragging the corner grows the window by the mouse's move, never past the screen", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    local f = P.Frame()
    f:SetSize(1000, 680)
    f.GetLeft = function() return 300 end
    f.GetTop = function() return 900 end
    local grip = f.grip   -- the window kit's (Win.Grip)
    local cx, cy = 1300, 220
    local old = GetCursorPosition
    GetCursorPosition = function() return cx, cy end
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    cx, cy = 1350, 200
    grip:GetScript("OnUpdate")(grip, 0.01)
    T.eq(f:GetWidth(), 1050, "50 px right")
    T.eq(f:GetHeight(), 700, "20 px down")
    cx, cy = 99999, -99999
    grip:GetScript("OnUpdate")(grip, 0.01)
    T.truthy(f:GetWidth() <= UIParent:GetWidth() - 300, "stops at the screen's right edge")
    T.truthy(f:GetHeight() <= 900, "stops at the screen's bottom")
    grip:GetScript("OnMouseUp")(grip, "LeftButton")
    T.falsy(grip:GetScript("OnUpdate"), "let go: no more sizing")
    GetCursorPosition = old
end)

-- The window closing mid-drag (Escape) kept no size: the next open came
-- back at the old one.
T.test("closing the window mid-drag keeps the size it was dragged to", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show("home")
    local f = P.Frame()
    f:SetSize(1000, 680)
    f.GetLeft = function() return 300 end
    f.GetTop = function() return 900 end
    local grip = f.grip
    stub.cursorPos = { 1300, 220 }
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    stub.cursorPos = { 1340, 220 }
    grip:GetScript("OnUpdate")(grip, 0.01)
    f:Hide()
    T.falsy(grip:GetScript("OnUpdate"), "no more sizing")
    T.eq(DUI.DB.Root().optionsWindow.w, 1040, "kept for the account")
end)

T.test("a dropdown list grows to fit its longest choice, so none is cut off", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    local owner = CreateFrame("Button", nil, UIParent)
    owner:SetSize(150, 26)
    local long = "Horizontal (light at the left, dark at the right)"
    W.OpenMenu(owner, { "a", "b" }, { a = "Short", b = long }, "a", function() end)
    local row = W.MenuRow(2)
    T.truthy(row:GetParent():GetWidth() >= #long * 7 + 42, "the list as wide as the long choice")
    W.CloseMenu()
    W.OpenMenu(owner, { "a" }, { a = "Short" }, "a", function() end)
    T.eq(W.MenuRow(1):GetParent():GetWidth(), 150, "never narrower than the dropdown")
    W.CloseMenu()
end)

-- A new frame starts shown: built shown, the first open is no change, so
-- its OnShow (the fade in) never ran after a reload.
T.test("the very first open after a reload fades in, like every later one", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show()
    T.truthy(DUI.Motion.Fading(P.Frame()), "the fade in plays on the first open")
end)

-- Closing fades the window out first (Motion.Vanish); the fade's end (its
-- OnFinished) stands in for the time passing.
T.test("the window fades out on close; Escape goes through the motion kit; a toggle mid-fade opens it again", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    P.Show()
    local f = P.Frame()
    local function fadeDone() DUI.Motion.SettleFade(f) end
    for _, n in ipairs(UISpecialFrames) do T.truthy(n ~= "DaylightUIOptions", "Escape is the stand-in's, not the window's") end
    P.Toggle()
    T.truthy(f:IsShown(), "still on screen while it fades")
    T.falsy(P.IsShown(), "but counts as closed")
    P.Toggle()
    T.truthy(P.IsShown(), "a toggle mid-fade opens it again")
    T.eq(f:GetAlpha(), 1)
    -- Escape: the game hides the stand-in; the window fades, then hides.
    for _, n in ipairs(UISpecialFrames) do
        local fr = _G[n]
        if fr and fr:IsShown() then fr:Hide() end
    end
    T.truthy(f:IsShown())
    T.falsy(P.IsShown())
    fadeDone()
    T.falsy(f:IsShown(), "gone once the fade ends")
end)

-- Switching pages: the new page's cards lift in (test_options_motion has the
-- timing); opening the window and the same page again leave them be.
T.test("a page switched to lifts its cards in; opening the window or the same page again doesn't", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    local a, b = "appearance", "gradients"
    local function first(id)
        for _, c in ipairs(P.PageFrame(id).cards) do if c:IsShown() then return c end end
    end
    P.Show(a)
    T.eq(first(a):GetAlpha(), 1, "opening the window: its own fade, the cards at rest")
    P.Show(b)
    T.eq(first(b):GetAlpha(), 0, "the new page's cards wait to lift in")
    local m = P.PageFrame(b).__duiMotion
    T.falsy(m and m.slideIn and m.slideIn:IsPlaying(), "no animation group on the page")
    stub.RunTimers()
    stub.RunOnUpdate(DUI.Win.Feel.Driver(), 1)
    T.eq(first(b):GetAlpha(), 1, "in")
    P.Show(b)
    T.eq(first(b):GetAlpha(), 1, "the same page again: nothing")
end)

-- With the page: its header text and its sample fade in (the old ones go at
-- once); the search results slide in when a search starts, not per letter.
T.test("a page switch swaps the header words and fades the sample in; the first search slides the results in", function()
    local DUI = stub.Load({ module = true })
    local P = DUI.OptionsPanel
    local function fading(r) local m = r.__duiMotion; return m and m.fade and m.fade:IsPlaying() == true end
    local function stop(r) if r.__duiMotion and r.__duiMotion.fade then r.__duiMotion.fade:Stop() end end
    local function swapping(fs) return fs.__duiGhost ~= nil and fs.__duiGhost:IsShown() end
    P.Show("appearance")   -- Home has no header to swap from
    local h = P.Header()
    local texts = { h.plaque.text, h.title, h.desc }
    for _, fs in ipairs(texts) do T.falsy(swapping(fs), "opening the window: its own fade") end
    P.Show("UnitFrames.player")
    for _, fs in ipairs(texts) do
        T.truthy(swapping(fs), "the old words lift out as the page's lift in")
        T.eq(fs:GetAlpha(), 1, "and rests at full")
    end
    local strip = P.Strip()
    T.truthy(strip:IsShown(), "the frame page has a sample")
    T.truthy(DUI.Motion.FadingIn(strip), "the sample fades in too")
    T.falsy(fading(strip), "stepped by hand, never an alpha animation over its pieces")
    for _ = 1, 30 do stub.RunOnUpdate(DUI.Motion.Driver(), 0.05) end
    T.eq(strip:GetAlpha(), 1, "and rests at full")
    -- Search: the results come in once, as the search starts.
    local res = P.Results()
    local function sliding() local m = res.__duiMotion; return m and m.slideIn and m.slideIn:IsPlaying() == true end
    P.Search("w")
    T.falsy(sliding(), "one letter: no results yet")
    P.Search("wi")
    T.truthy(sliding(), "the results slide in")
    T.eq(res.__duiMotion.slideIn.dy, -P.SLIDE, "up from below, like a page")
    res.__duiMotion.slideIn:Stop()
    P.Search("wid")
    T.falsy(sliding(), "another letter doesn't replay it")
    P.Search("")
    -- Motion off: everything at full at once, nothing playing.
    DUI:Set("general", "motion", false)
    P.Show("home")
    for _, fs in ipairs(texts) do stop(fs) end
    stop(strip)
    P.Show("UnitFrames.player")
    for _, fs in ipairs(texts) do
        T.falsy(fading(fs), "motion off: no fade")
        T.eq(fs:GetAlpha(), 1)
    end
    T.falsy(fading(strip))
    T.eq(strip:GetAlpha(), 1)
    P.Search("wi")
    T.falsy(sliding(), "motion off: no slide")
    T.eq(res:GetAlpha(), 1)
end)

-- Design mode drops used to land in "random" places. A dot is only a marker,
-- and each spot anchors the piece its own way (a row's pinned end, its grow
-- side), so an offset worked out from the dot jumped by that gap. The piece
-- must land where it was let go, whichever dot is nearest.
T.test("a Design mode drop leaves the piece where it was let go, on any spot", function()
    local DUI, UF = stub.Load({ module = true })
    local cfg = { spot = "a", x = 0, y = 0 }
    -- Owner px from its top left, y down; the screen is the same px, y up.
    local owner = CreateFrame("Frame", nil, UIParent)
    owner.GetLeft = function() return 0 end
    owner.GetTop = function() return 200 end
    owner.GetEffectiveScale = function() return 1 end
    local dots = { { spot = "a", x = 50, y = 50 }, { spot = "b", x = 150, y = 50 } }
    -- Each spot puts the piece's middle somewhere else than its dot.
    local OFF = { a = { 40, 0 }, b = { -25, 15 } }
    local piece = CreateFrame("Frame", nil, owner)
    local mid
    local function lay()
        local d = cfg.spot == "a" and dots[1] or dots[2]
        mid = { d.x + OFF[cfg.spot][1] + cfg.x, d.y + OFF[cfg.spot][2] - cfg.y }
    end
    piece.GetEffectiveScale = function() return 1 end
    piece.GetRect = function() return mid[1] - 10, 200 - mid[2] - 5, 20, 10 end
    piece.GetCenter = function() return mid[1], 200 - mid[2] end
    piece.SetPoint = function(_, _, _, _, x, y) mid = { x, 200 - y } end   -- the drag carries it
    piece.ClearAllPoints = function() end
    local sample = { frame = CreateFrame("Frame", nil, UIParent) }
    function sample.Refresh() lay(); return 100 end
    function sample.Parts()
        return { { label = "Debuffs", keys = {}, region = piece,
                   move = { spotKey = "spot", xKey = "x", yKey = "y", owner = owner, dots = dots,
                            drop = function(x, y) return UF.Spots.Drop(dots, x, y) end } } }
    end
    local strip = DUI.SampleStrip.New(UIParent, function() end, function(changes)
        for _, c in ipairs(changes) do cfg[c[1]] = c[2] end
    end)
    strip.SetPage({ id = "fake", sample = function() return sample end })
    strip.SetDesign(true)
    strip.Redraw(600, 300)
    local b = strip.Hotspots()[1]
    local cx, cy = 0, 0
    local old = GetCursorPosition
    GetCursorPosition = function() return cx, cy end
    local function drag(fromX, fromY, toX, toY)
        cx, cy = fromX, 200 - fromY
        b:GetScript("OnMouseDown")(b, "LeftButton")
        cx, cy = toX, 200 - toY
        strip:GetScript("OnUpdate")(strip, 0.01)
        b:GetScript("OnMouseUp")(b, "LeftButton")
        b = strip.Hotspots()[1]
    end
    -- Grabbed off its middle, carried right next to dot b (a new spot).
    lay()
    local gx, gy = mid[1] + 6, mid[2] - 3          -- the grab, from the middle: (6, -3)
    drag(gx, gy, 140, 80)
    T.eq(cfg.spot, "b")
    T.near(mid[1], 134, 0.5, "x where let go")
    T.near(mid[2], 83, 0.5, "y where let go")
    -- Again from there, a little up: it moves by just that, no creep.
    drag(140, 80, 140, 70)
    T.near(mid[1], 134, 0.5); T.near(mid[2], 73, 0.5)
    -- Dropped within the magnet of dot a, the piece used to jump to spot a's own
    -- anchor, 40 px off the dot. It must sit on the dot.
    lay()
    drag(mid[1], mid[2], 52, 49)
    T.eq(cfg.spot, "a")
    T.near(mid[1], 50, 0.5, "snapped: middle on the dot (x)")
    T.near(mid[2], 50, 0.5, "snapped: middle on the dot (y)")
    -- Just past the magnet it stays where it was let go, so small moves by
    -- dragging still work.
    lay()
    drag(mid[1], mid[2], 54, 50)
    T.near(mid[1], 54, 0.5, "free: x where let go")
    T.near(mid[2], 50, 0.5, "free: y where let go")
    GetCursorPosition = old
end)

-- W.Scroll, the shared scroll bar.
local function settle()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 60 do
        if not (d and d:GetScript("OnUpdate")) then return end
        stub.RunOnUpdate(d, 1 / 60)
    end
end

local function scrollWorld(childH)
    local DUI = stub.Load({})
    local W = DUI.Widgets
    local host = CreateFrame("Frame", nil, UIParent)
    local sf = CreateFrame("ScrollFrame", nil, host)
    sf:SetHeight(100)
    local child = CreateFrame("Frame", nil, sf)
    child:SetHeight(childH)
    sf:SetScrollChild(child)
    local bar = W.Scroll(sf)
    bar:SetHeight(100)
    return W, sf, bar, child
end

T.test("scroll bar: softly shown at rest, the wheel glides and lights it, it dims after a while", function()
    local W, sf, bar = scrollWorld(400)
    stub.RunOnUpdate(bar, 1)
    T.eq(bar:GetAlpha(), W.SCROLL.rest, "at rest: shown softly (more below)")
    sf:GetScript("OnMouseWheel")(sf, -1)
    T.eq(bar:GetAlpha(), 1, "woke")
    T.truthy(sf:GetVerticalScroll() < W.SCROLL.step, "still gliding")
    settle()
    T.eq(sf:GetVerticalScroll(), W.SCROLL.step, "glided one notch")
    -- Two notches before the glide lands add up.
    sf:GetScript("OnMouseWheel")(sf, -1)
    sf:GetScript("OnMouseWheel")(sf, -1)
    settle()
    T.eq(sf:GetVerticalScroll(), 3 * W.SCROLL.step)
    -- The thumb: a quarter of the bar (100 of 400 shown), its spot by the scroll.
    T.near(bar.thumb:GetHeight(), 25, 0.01)
    stub.Advance(W.SCROLL.linger + 0.1)
    stub.RunOnUpdate(bar, 1)
    T.eq(bar:GetAlpha(), W.SCROLL.rest, "back to rest once the list sat still")
end)

T.test("scroll bar: never past the end, hover shows it, a short list has none", function()
    local W, sf, bar, child = scrollWorld(150)
    for _ = 1, 5 do sf:GetScript("OnMouseWheel")(sf, -1) end
    settle()
    T.eq(sf:GetVerticalScroll(), 50, "stops at the end")
    stub.Advance(5)
    sf.IsMouseOver = function() return true end
    stub.RunOnUpdate(bar, 1)
    T.eq(bar:GetAlpha(), 1, "the mouse over the list shows it")
    child:SetHeight(80)
    stub.RunOnUpdate(bar, 1)
    T.eq(sf:GetVerticalScroll(), 0, "back to the top")
    T.eq(bar:GetAlpha(), 0, "nothing to scroll: no bar")
    T.falsy(bar:IsMouseEnabled())
end)

T.test("scroll bar: a refill mid-glide wins, motion off steps", function()
    local W, sf, bar = scrollWorld(400)
    sf:GetScript("OnMouseWheel")(sf, -2)
    bar.Stop()
    sf:SetVerticalScroll(0)
    settle()
    T.eq(sf:GetVerticalScroll(), 0, "the glide stopped")
    DaylightUI.DB.General().motion = false
    sf:GetScript("OnMouseWheel")(sf, -1)
    T.eq(sf:GetVerticalScroll(), W.SCROLL.step, "at once")
end)

T.test("menu: several ticks, headings, and staying open for switches", function()
    local DUI = stub.Load({})
    local W = DUI.Widgets
    local on = { a = true, b = false }
    local picked = {}
    local owner = CreateFrame("Button", nil, UIParent)
    owner:SetSize(20, 20)
    W.OpenMenu(owner, { "head", "a", "b" }, { head = "Things", a = "Apple", b = "Pear" }, nil,
        function(k) picked[#picked + 1] = k; on[k] = not on[k] end, nil,
        { checked = function(k) return on[k] == true end, titles = { head = true }, keepOpen = true })
    T.falsy(W.MenuRow(1).check:IsShown(), "a heading has no tick")
    T.truthy(W.MenuRow(2).check:IsShown(), "Apple on")
    T.falsy(W.MenuRow(3).check:IsShown(), "Pear off")
    W.MenuRow(1):Click()
    T.eq(#picked, 0, "a heading does nothing")
    W.MenuRow(3):Click()
    T.eq(picked[1], "b")
    T.truthy(W.menuOwner, "still open")
    T.truthy(W.MenuRow(3).check:IsShown(), "its tick follows")
    W.CloseMenu()
end)

T.test("map button: round, the accent under the mouse, clicks", function()
    local DUI = stub.Load({})
    local W = DUI.Widgets
    local n = 0
    local b = W.MapButton(UIParent, "ui-search.png", function() n = n + 1 end)
    T.eq(b:GetWidth(), W.MAP_BUTTON)
    b:GetScript("OnEnter")(b)
    local r = DUI.Style.Accent()
    T.eq(b.icon.__vertex[1], r, "the accent under the mouse")
    b:GetScript("OnClick")(b, "LeftButton")
    T.eq(n, 1)
end)

-- The game's AddOns settings page holds one button of ours: our own
-- W.Button (no game template dressed after), opening the window.
T.test("the game's AddOns settings: our own button opens the options", function()
    local cat
    local DUI = stub.Load({ module = true, before = function()
        _G.Settings = {
            RegisterCanvasLayoutCategory = function(f, name) return { frame = f, name = name } end,
            RegisterAddOnCategory = function(c) cat = c end,
        }
    end })
    _G.Settings = nil
    T.truthy(cat, "registered")
    T.eq(cat.name, "DaylightUI")
    local b = ({ cat.frame:GetChildren() })[1]
    T.truthy(b and b.SetActive, "a W.Button")
    T.falsy(b.__template, "no game template under it")
    T.eq(b.text:GetText(), "Open DaylightUI options")
    b:Click()
    T.truthy(DUI.OptionsPanel.IsShown())
end)

T.test("a long note wraps at its card's width, so the row below never sits on its last line", function()
    local DUI = stub.Load({ actionbars = true })
    DUI.OptionsPanel.Show("ActionBars.barlayout")
    local note, card
    for _, c in ipairs(DUI.OptionsPanel.PageFrame().cards) do
        for _, row in ipairs(c.rows) do
            local label = DUI.Options.Label(row.item)
            if row.item.type == "text" and label:find("^This bar can show another page") then note, card = row, c end
        end
    end
    T.truthy(note, "the Paging note")
    -- The client wraps text at a width it has already worked out. A width that
    -- only comes from anchors set this frame isn't, so the text measures as one
    -- long line unless it's given its width by hand.
    local fs = note.label
    fs.GetStringHeight = function(self)
        local w = self.__w
        if type(w) ~= "number" or w <= 0 then return 15 end
        return 15 * math.ceil(#self.__text * 6 / w)
    end
    note.Measure()
    local cw = card:GetWidth()
    T.truthy(cw > 100, "the card has its width")
    T.eq(fs:GetWidth(), cw - 2 * DUI.Widgets.PAD, "the note spans the card")
    T.eq(note:GetHeight(), 15 * math.ceil(#fs.__text * 6 / (cw - 2 * DUI.Widgets.PAD)) + 16, "tall enough for every line")
end)
