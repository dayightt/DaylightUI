-- The options window played with a controller alone, on the game's own
-- navigation rules (tests/fake_smartnav.lua).
local stub = require("stub")
local Nav = require("fake_smartnav")

local function open(page, opts)
    opts = opts or {}
    local DUI = stub.Load({ module = true, actionbars = true, chat = true, buffs = true, nameplates = true, tooltip = true, infopanel = true, before = function() Nav.Install(opts.off ~= true) end })
    stub.RunTimers()
    -- A brand new profile opens the setup guide; these tests are about the options window.
    if _G.DaylightUIInstaller and DaylightUIInstaller:IsShown() then DaylightUIInstaller:Hide(); stub.RunTimers() end
    if opts.setup then opts.setup(DUI) end
    DUI.OptionsPanel.Show(page)
    Nav.Wait(1.5)
    return DUI, DUI.OptionsPanel
end

-- A stop's words, for a failure's message.
local function say(b)
    if not b then return "nothing" end
    local function textOf(f, depth)
        if f.text and f.text.GetText then
            local t = f.text:GetText()
            if type(t) == "string" and t ~= "" then return t end
        end
        for _, r in ipairs({ f:GetRegions() }) do
            if r:IsObjectType("FontString") and r:IsShown() then
                local t = stub.Text(r)
                if type(t) == "string" and t ~= "" then return t end
            end
        end
        if depth > 0 then
            for _, c in ipairs({ f:GetChildren() }) do
                local t = textOf(c, depth - 1)
                if t then return t end
            end
        end
    end
    local t = textOf(b, 2) or (b.item and b.item.label) or b:GetName() or "?"
    return string.format("%s '%s'", rawget(b, "__type") or "?", tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

local function W_Asking(DUI) return DUI.Widgets.Asking() end

-- The stop whose words are these (the first, left to right, top down).
local function stopNamed(words, minX, maxX)
    for _, b in ipairs(Nav.Stops()) do
        local x = Nav.Spot(b)
        if say(b):find("'" .. words .. "'", 1, true) and (not minX or x >= minX) and (not maxX or x <= maxX) then
            return b
        end
    end
end

local function goTo(b)
    T.truthy(b, "the stop is there")
    Nav.Select(b)
    Nav.Wait(0.3)
end

T.test("pad window: B clears the rail's search first, then closes the window", function()
    local DUI, P = open("appearance")
    P.ShowResults("border")
    Nav.Wait(0.5)
    Nav.Press("RIGHT"); Nav.Wait(0.3)
    T.truthy(P.Results():IsShown(), "the results show")
    Nav.Press("B"); Nav.Wait(0.5)
    T.truthy(P.IsShown(), "the first B keeps the window open")
    T.eq(P.SearchBox():GetText(), "", "and clears the search")
    T.falsy(P.Results():IsShown(), "the page comes back")
    Nav.Press("B"); Nav.Wait(1)
    T.falsy(P.IsShown(), "the next B closes the window")
end)

T.test("pad window: B clears what was typed on Home's line first", function()
    local DUI, P = open("home")
    local home = DUI.OptionsHome.Current()
    Nav.Wait(2)
    home.line:SetText("scale")
    home.line:ClearFocus()
    Nav.Wait(0.3)
    T.truthy(home.list:IsShown(), "the list shows")
    Nav.Press("B"); Nav.Wait(0.5)
    T.truthy(P.IsShown(), "the first B keeps the window open")
    T.eq(home.line:GetText(), "", "and clears the line")
    Nav.Press("B"); Nav.Wait(1)
    T.falsy(P.IsShown(), "the next B closes the window")
end)

T.test("pad window: turned on with the window already built, the X and scroll bars are no stops", function()
    local DUI, P = open("appearance", { off = true })
    P.Frame():Hide(); Nav.Wait(1)
    Nav.SetMode(true)
    P.Show("appearance"); Nav.Wait(1.5)
    T.eq(Nav.Active(), P.Frame(), "the window has the controller")
    for _, b in ipairs(Nav.Stops()) do
        local x, y = Nav.Spot(b)
        T.truthy(rawget(b, "__type") ~= "Frame" or b.padRow or b.smartNavigationCanFocus,
            "no bare frame is a stop: " .. say(b) .. " at " .. math.floor(x) .. "," .. math.floor(y))
    end
    T.falsy(stopNamed("?", 1200), "the X is no stop")
end)

T.test("pad window: a pick list row is two stops, its switch and its name", function()
    local DUI, P = open("ActionBars.barlayout")
    local n = 0
    for _, b in ipairs(Nav.Stops()) do
        local x, y = Nav.Spot(b)
        if math.abs(y - 560) < 2 and x < 600 then n = n + 1 end
    end
    T.eq(n, 2, "the first bar's row")
end)

T.test("pad window: a module's on and off is in reach from its row in the rail", function()
    local DUI, P = open("home")
    local row = stopNamed("Action bars", 200, 280)
    goTo(row)
    T.falsy(W_Asking(DUI), "nothing asks yet")
    local hints = {}
    for _, h in ipairs(DUI.Pad.HintList(P.Frame())) do hints[#hints + 1] = tostring(h[2]) end
    Nav.Press("X"); Nav.Wait(0.3)
    T.truthy(W_Asking(DUI), "X asks to turn it off; hints: " .. table.concat(hints, ", "))
end)

T.test("pad window: Home's search line is one stop, lit when the D-pad is on it, and A gives it the keyboard", function()
    local DUI, P = open("home")
    local home = DUI.OptionsHome.Current()
    Nav.Wait(2)
    local onLine = {}
    for _, b in ipairs(Nav.Stops()) do
        local x, y = Nav.Spot(b)
        local hx, hy = Nav.Spot(home.lineHit)
        if math.abs(x - hx) < 2 and math.abs(y - hy) < 2 then onLine[#onLine + 1] = b end
    end
    T.eq(#onLine, 1, "one stop on the line")
    T.eq(onLine[1], home.lineHit, "the line's holder")
    goTo(stopNamed("Fade"))
    Nav.Press("UP"); Nav.Wait(0.3)
    T.eq(Nav.Current(), home.lineHit, "Up from the quick actions lands on the line")
    T.truthy(home.line.padOn, "the line lights as under the mouse")
    Nav.Press("A"); Nav.Wait(0.2)
    T.truthy(home.line:HasFocus(), "A gives the line the keyboard")
end)

T.test("pad window: the icon picker's D-pad goes past the rows in view and back", function()
    local DUI = open("home")
    local W = DUI.Widgets
    -- A real game has thousands of icons: far more rows than the grid shows.
    local saved = _G.GetMacroIcons
    _G.GetMacroIcons = function(t) for i = 1, 400 do t[#t + 1] = 100000 + i end end
    W.PickIcon({ title = "Icons", onPick = function() end })
    Nav.Wait(1)
    local f = _G.DaylightUIIcons
    T.eq(Nav.Active(), f, "the picker has the controller")
    local tile = f.tiles[1]
    Nav.Select(tile); Nav.Wait(0.2)
    local _, max = 0, 0
    for i = 1, 12 do Nav.Press("DOWN"); Nav.Wait(0.2) end
    local at = Nav.Current()
    T.truthy(f.at > 0, "the grid scrolled: " .. f.at)
    T.truthy(at and at.iconValue ~= nil and at:IsShown(), "the D-pad is on an icon")
    local gl, gb, gw, gh = Nav.Rect(f.grid)
    local x, y = Nav.Spot(at)
    T.truthy(y > gb and y < gb + gh, "inside the grid's view")
    for i = 1, 14 do Nav.Press("UP"); Nav.Wait(0.2) end
    T.eq(f.at, 0, "back at the top")
    _G.GetMacroIcons = saved
end)

T.test("pad window: What's new walks every version by D-pad, each scrolled into view, and A folds it", function()
    local DUI, P = open("patchnotes")
    local Notes = DUI.PatchNotesUI or DUI.Notes
    local row = Notes.row
    Nav.Press("RIGHT"); Nav.Wait(0.3)
    local seen, heads = {}, 0
    for _, card in ipairs(row.cards) do if card:IsShown() then heads = heads + 1 end end
    for i = 1, heads * 2 do
        local c = Nav.Current()
        T.eq(P.Current(), "patchnotes", "the D-pad stays on the page (press " .. i .. ", on " .. say(c) .. ")")
        T.truthy(Nav.InView(c), "in view at press " .. i .. ": " .. say(c) .. " scroll " .. P.Scroll():GetVerticalScroll())
        seen[c] = true
        Nav.Press("DOWN"); Nav.Wait(0.3)
    end
    -- Down from the first column's top reaches every version in that column.
    local col1 = row.cards[1]:GetLeft()
    for _, card in ipairs(row.cards) do
        if card:IsShown() and math.abs(card:GetLeft() - col1) < 1 then
            T.truthy(seen[card.head], "reached " .. tostring(card.version))
        end
    end
    local c = Nav.Current()
    local version
    for _, card in ipairs(row.cards) do if card.head == c then version = card.version end end
    local was = Notes.IsOpen(version)
    Nav.Press("A"); Nav.Wait(0.4)
    T.eq(Notes.IsOpen(version), not was, "A folds or opens it")
end)

-- Every rail row's state that the D-pad must leave alone.
local function railState(P)
    local open = {}
    for _, b in ipairs(P.Nav().OpenPages()) do open[#open + 1] = b.pageId end
    return P.Current() .. "|" .. table.concat(open, ",")
end

local function railWalk(P, dir, n, gap)
    local was = railState(P)
    local passed = {}
    for i = 1, n do
        local c = Nav.Current()
        Nav.Press(dir); Nav.Wait(gap)
        local now = Nav.Current()
        if now == c then break end
        passed[#passed + 1] = say(now)
        T.eq(railState(P), was, "moving the D-pad over " .. say(now) .. " opens nothing")
        if gap > 0.1 then
            T.truthy(Nav.InView(now), "the rail keeps " .. say(now) .. " in view")
            if now.washKey then
                T.truthy(now.hover == true and now.washTo == 1, "the row under the D-pad is lit: " .. say(now))
            end
        end
    end
    return passed
end

T.test("pad window: up and down the rail only moves the cursor, a press at a time or held", function()
    local DUI, P = open("appearance")
    T.eq(Nav.Current(), P.RailRow("appearance"), "the D-pad starts on the page shown")
    local down = railWalk(P, "DOWN", 60, 0.3)
    T.truthy(#down > 10, "walked the rail: " .. table.concat(down, " > "))
    railWalk(P, "UP", 60, 0.3)
    -- Held: the game repeats the press quickly.
    railWalk(P, "DOWN", 60, 0.02)
    railWalk(P, "UP", 60, 0.02)
    T.eq(P.Current(), "appearance", "still the page that was open")
end)

T.test("pad window: A on a rail row opens it; on a group of several it unfolds, again folds", function()
    local DUI, P = open("appearance")
    local nav = P.Nav()
    local uf = stopNamed("Unit frames", 200, 280)
    goTo(uf)
    T.eq(P.Current(), "appearance", "landing on it opens nothing")
    Nav.Press("A"); Nav.Wait(0.5)
    T.truthy(#nav.OpenPages() > 1, "A unfolds Unit frames")
    local first = nav.OpenPages()[2]
    goTo(first)
    local id = first.pageId
    T.truthy(P.Current() ~= id or id == nil, "landing on a page row shows nothing new")
    Nav.Press("A"); Nav.Wait(0.5)
    T.eq(P.Current(), id, "A shows its page")
    T.truthy(Nav.Current() ~= first, "and goes into it")
    local prof = stopNamed("Profiles", 200, 280)
    goTo(prof)
    T.eq(P.Current(), id, "a pinned row opens nothing either")
    Nav.Press("A"); Nav.Wait(0.5)
    T.eq(P.Current(), "profiles", "A on it does")
end)

T.test("pad window: the D-pad never sits on something scrolled out of view (Supporters' Ko-fi button)", function()
    local DUI, P = open("donators")
    Nav.Press("RIGHT"); Nav.Wait(0.3)
    local c = Nav.Current()
    T.truthy(c and c ~= P.RailRow("donators"), "Right goes into the page: " .. say(c))
    T.truthy(Nav.InView(c), "and the page scrolls to show it: " .. say(c))
end)

T.test("pad window: the rail row under the D-pad stays lit through a fold, a page change and a repaint, and goes dark after", function()
    local DUI, P = open("appearance")
    local nav = P.Nav()
    local function lit(b) return b.hover == true and b.washTo == 1 end
    local uf = stopNamed("Unit frames", 200, 280)
    goTo(uf)
    T.truthy(lit(uf), "lit under the D-pad")
    Nav.Press("A"); Nav.Wait(0.6)
    T.eq(Nav.Current(), uf, "still on it after it unfolds")
    T.truthy(lit(uf), "still lit after it unfolds")
    Nav.Press("A"); Nav.Wait(0.6)
    T.truthy(lit(uf), "still lit after it folds")
    DUI.Fire("OptionsChanged"); P.Refresh(); Nav.Wait(0.6)
    T.truthy(lit(uf), "still lit after the rail repaints")
    -- A page row, then LB/RB change the page under it.
    Nav.Press("A"); Nav.Wait(0.6)
    local rowB = nav.OpenPages()[1]
    goTo(rowB)
    Nav.Press("RB"); Nav.Wait(0.6)
    local now = Nav.Current()
    T.truthy(now and lit(now), "the row under the D-pad is lit after RB: " .. say(now))
    for _, b in ipairs(nav.OpenPages()) do
        if b ~= now then T.falsy(b.hover, "no other row stays lit: " .. say(b)) end
    end
    T.falsy(uf.hover, "the group row went dark")
    goTo(stopNamed("Home", 200, 280))
    T.falsy(now.hover, "the row went dark as the D-pad left")
    T.falsy(now.washTo == 1 and not now.on, "and its wash with it")
end)

-- The first card on the page with its own switch on, and a row inside it.
local function switchedCard(P)
    for _, r in ipairs(P.PadRows()) do
        local card = r.card or (r:GetParent() and r:GetParent().switch and r:GetParent())
        if card and card.switch and card.switch:IsShown() and r ~= card.head and Nav.InView(r) then return card, r end
    end
end

T.test("pad window: a card switched off under the D-pad hands it to a stop that shows", function()
    local DUI, P = open("appearance")
    local card, row
    for _, pg in DUI.Options.Pages() do
        P.Show(pg.id); Nav.Wait(0.6)
        card, row = switchedCard(P)
        if card then break end
    end
    T.truthy(card, "a page with a card that has its own switch")
    goTo(row)
    card.switch:Click(); Nav.Wait(0.6)
    if row:IsVisible() then card.switch:Click(); Nav.Wait(0.6) end
    local c = Nav.Current()
    T.truthy(c and c:IsVisible() and Nav.InView(c), "the D-pad is on a stop that shows: " .. say(c))
end)

T.test("pad window: in a fight the game takes the controller back, after it the window has it again on the same row", function()
    local DUI, P = open("appearance")
    Nav.Press("RIGHT"); Nav.Wait(0.3)
    local row = Nav.Current()
    stub.EnterCombat(); Nav.Wait(0.3)
    T.truthy(P.IsShown(), "the window stays open")
    stub.LeaveCombat(); Nav.Wait(1)
    T.eq(Nav.Active(), P.Frame(), "the window has the controller again")
    T.eq(Nav.Current(), row, "on the same row")
    T.eq(#stub.errors, 0, "nothing errors")
end)

T.test("pad window: turning controller mode off and on with the window open keeps it working", function()
    local DUI, P = open("appearance")
    Nav.Press("RIGHT"); Nav.Wait(0.3)
    Nav.SetMode(false)
    T.eq(#stub.errors, 0, "nothing errors turning it off")
    Nav.SetMode(true); Nav.Wait(0.5)
    T.eq(Nav.Active(), P.Frame(), "the window has the controller")
    T.truthy(Nav.Current() and Nav.InView(Nav.Current()), "on a stop in view")
    Nav.Press("DOWN"); Nav.Wait(0.3)
    T.truthy(Nav.Current() and Nav.Current().padRow, "the D-pad moves between rows")
    T.eq(#stub.errors, 0, "nothing errors")
end)

T.test("pad window: Home's Ctrl F hint shows to keyboard players only, also when the mode changes with the window open", function()
    local DUI = open("home")
    local hint = DUI.OptionsHome.Current().line:GetParent().keyHint
    T.falsy(hint:IsShown(), "no key to press on a controller")
    Nav.SetMode(false)
    T.truthy(hint:IsShown(), "back with the mouse and keyboard")
    Nav.SetMode(true); Nav.Wait(0.5)
    T.falsy(hint:IsShown(), "gone again on a controller")
end)

-- A player's report: options opened and closed with the controller UI on, then no
-- action bar button did anything until another of the game's menus was opened and
-- closed. Daylight UI closes the game menu with a plain Hide, and the game takes a
-- window off its controller list only from HideUIPanel (UIParentPanelManager.lua),
-- so the hidden menu stayed listed. While anything is listed the game's catcher
-- holds the D-pad and face buttons (FrameControlsManager.lua FrameHidden).
local function openedFrom(name)
    local game
    local DUI, P = open("appearance", { setup = function()
        game = CreateFrame("Frame", name, UIParent)
        game:Show()
        GamepadMode.FrameControlsManager:FrameShown(game)
        DaylightUI.Win.HideGame(game)
    end })
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() _G[name] = nil end
    return DUI, P, game
end

for _, name in ipairs({ "GameMenuFrame", "SettingsPanel" }) do
    T.test("pad window: opened from " .. name .. " and closed, nothing keeps the buttons from the action bars", function()
        local DUI, P = openedFrom(name)
        local list = GamepadMode.FrameControlsManager.shownFrames
        T.eq(#list, 1, "only the options window is listed")
        T.eq(list[1], P.Frame())
        T.eq(Nav.Active(), P.Frame(), "and it has the D-pad")
        P.Toggle(); Nav.Wait(1)
        T.falsy(P.IsShown(), "closed")
        T.eq(#list, 0, "the game's list is empty, so the buttons are the action bars' again")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("pad window: the game menu left listed by an opening in a fight is dropped after it", function()
    local DUI, P = open("appearance")
    local list = GamepadMode.FrameControlsManager.shownFrames
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() _G.GameMenuFrame = nil end
    menu:Show()
    stub.EnterCombat(); Nav.Wait(0.3)
    list[#list + 1] = menu   -- the game's own code may list it in a fight
    DUI.Win.HideGame(menu)
    stub.LeaveCombat(); Nav.Wait(1)
    P.Toggle(); Nav.Wait(1)
    T.eq(#list, 0, "nothing is left on the game's list")
end)

T.test("pad window: a game menu opened over the window keeps the D-pad", function()
    local DUI, P = open("appearance")
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() _G.GameMenuFrame = nil end
    menu:Show()
    GamepadMode.FrameControlsManager:FrameShown(menu)
    Nav.Wait(0.5)
    T.eq(Nav.Active(), menu, "a menu that shows is left alone")
end)
