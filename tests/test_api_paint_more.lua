local stub = require("stub")

-- DaylightUI.API: Paint opened on more of Daylight UI's frames (windows on the
-- kit, the game's skinned windows, aura buttons, chat, the info panel, data
-- texts, the XP bar, combat text).

-- Records every texture Style.PaintAccent paints until stop() is called.
local function spyAccent(DUI)
    local painted = {}
    local real = DUI.Style.PaintAccent
    DUI.Style.PaintAccent = function(tex, ...)
        painted[tex] = (painted[tex] or 0) + 1
        return real(tex, ...)
    end
    return painted, function() DUI.Style.PaintAccent = real end
end

local function restyle(DUI)
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.9, 0.2, 0.3 })
    stub.RunTimers()
    stub.RunTimers()
end

-- ---------------------------------------------------------------------
-- Windows on the kit
-- ---------------------------------------------------------------------

T.test("api paint window: a painter runs on kit windows, again after a style change, and keeps a claimed top line", function()
    local DUI = stub.Load()
    local f = DUI.Win.New({ name = "TestPaintWindow" })
    local calls = {}
    DUI.API.For("Neon").Paint("window", function(w, parts, info)
        calls[#calls + 1] = { w, parts, info }
        if w == f then parts.topLine:SetVertexColor(1, 0, 0, 1) end
    end, { owns = { "topLine" } })
    local mine = 0
    for _, c in ipairs(calls) do
        if c[1] == f then
            mine = mine + 1
            T.eq(c[2].topLine, f.topLine, "the top line is a part")
            T.eq(c[2].title, f.title, "the title is a part")
            T.eq(c[2].close, f.close, "the close X is a part")
            T.eq(c[2].shell, DUI.Style.GetShell(f), "the shell is a part")
            T.eq(c[3] and c[3].name, "TestPaintWindow", "info names the window")
        end
    end
    T.truthy(mine >= 1, "a window made before the painter is painted at once")
    local painted, stop = spyAccent(DUI)
    local before = #calls
    restyle(DUI)
    stop()
    T.isnil(painted[f.topLine], "a claimed top line is never painted in the accent")
    T.truthy(#calls > before, "painted again after the style change")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api paint window: windows made after the painter are painted as they're made", function()
    local DUI = stub.Load()
    local seen = {}
    DUI.API.For("Neon").Paint("window", function(w) seen[w] = (seen[w] or 0) + 1 end)
    local f = DUI.Win.New({ name = "TestPaintLate" })
    T.truthy(seen[f], "painted once made")
    DUI.Win.SetTitle(f, "Hello")
    T.truthy(seen[f] >= 2, "painted again after a new title")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api paint window: stopping gives the top line back to Daylight UI at once", function()
    local DUI = stub.Load()
    local f = DUI.Win.New({ name = "TestPaintStop" })
    local h = DUI.API.For("Neon").Paint("window", function() end, { owns = { "topLine" } })
    local painted, stop = spyAccent(DUI)
    DUI.API.Off(h)
    stop()
    T.truthy(painted[f.topLine], "repainted in the accent")
end)

-- The Ask box, the icon picker, the bug report, the quest choice and the meter
-- breakdown never repainted their accent line on a style change.
T.test("window kit: every kit window repaints its top line on an accent change", function()
    local DUI = stub.Load()
    DUI.Widgets.Ask({ key = "t", text = "Sure?" })
    local ask = _G.DaylightUIAsk
    T.truthy(ask and ask.topLine, "the Ask box is open")
    local plain = DUI.Win.New({ name = "TestPaintPlain" })
    local painted, stop = spyAccent(DUI)
    restyle(DUI)
    stop()
    T.truthy(painted[ask.topLine], "the Ask box's top line follows the new accent")
    T.truthy(painted[plain.topLine], "a window no module repaints follows it too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- The game's windows the Skins module dresses
-- ---------------------------------------------------------------------

local function gameWindow(name)
    local f = CreateFrame("Frame", name, UIParent)
    f.TitleText = f:CreateFontString(nil, "OVERLAY")
    f.CloseButton = CreateFrame("Button", nil, f)
    f:SetSize(300, 300)
    return f
end

T.test("api paint gamewindow: a painter runs on each dressed game window and after a style change", function()
    local DUI = stub.Load({ skins = true })
    local Kit = stub.skins.Kit
    local f = gameWindow("TestGameWindowFrame")
    local calls = {}
    DUI.API.For("Neon").Paint("gamewindow", function(w, parts, info)
        calls[#calls + 1] = { w, parts, info }
        parts.topLine:SetVertexColor(1, 0, 0, 1)
        parts.title:SetTextColor(1, 0, 0)
    end, { owns = { "topLine", "title" } })
    Kit.Window(f)
    T.eq(#calls >= 1 and calls[#calls][1], f, "painted once dressed")
    local parts = calls[#calls][2]
    T.eq(parts.topLine, Kit.TopLineOf(f), "its accent line")
    T.eq(parts.title, f.TitleText, "its title")
    T.eq(parts.close, f.CloseButton, "its close X")
    T.truthy(parts.shell, "its shell")
    T.eq(calls[#calls][3] and calls[#calls][3].name, "TestGameWindowFrame", "info names it")
    local painted, stop = spyAccent(DUI)
    local before = #calls
    restyle(DUI)
    stop()
    T.isnil(painted[f.TitleText], "nothing paints the claimed title")
    T.isnil(painted[Kit.TopLineOf(f)], "nor the claimed top line")
    T.truthy(#calls > before, "painted again after the style change")
    local r = f.TitleText:GetTextColor()
    f:Hide(); f:Show()
    T.eq(f.TitleText:GetTextColor(), r, "showing it again leaves the claimed title's color alone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api paint gamewindow: a forbidden window is never dressed nor painted", function()
    local DUI = stub.Load({ skins = true })
    local f = gameWindow("TestForbiddenWindow")
    f.IsForbidden = function() return true end
    local n = 0
    DUI.API.For("Neon").Paint("gamewindow", function() n = n + 1 end)
    stub.skins.Kit.Window(f)
    T.eq(n, 0)
end)

-- ---------------------------------------------------------------------
-- Aura buttons (the buff bars, unit frames and raid tiles)
-- ---------------------------------------------------------------------

local function loadBuffs()
    stub.Load({ buffs = true, before = function()
        _G.GameTooltip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
        CreateFrame("Frame", "BuffFrame", UIParent)
        CreateFrame("Frame", "DebuffFrame", UIParent)
        stub.units = { player = { name = "Me", class = "PRIEST" } }
    end })
    stub.RunTimers()
    return DaylightUI
end

T.test("api paint aura: a painter started in a PvP match touches nothing until it ends, then paints every button", function()
    local DUI = loadBuffs()
    local btn = DaylightUIBuffs.__groups.priest.button
    stub.SetRestriction("PvPMatch", true)
    local whileLocked, seen = 0, {}
    DUI.API.For("Neon").Paint("aura", function(b, parts, info)
        if DUI.Restricted() then whileLocked = whileLocked + 1 end
        seen[b] = info
        parts.edge:SetVertexColor(0, 1, 0, 1)
    end, { owns = { "edge" } })
    DUI:Set("Buffs", "settings.iconSize", 22)
    stub.RunTimers()
    T.eq(whileLocked, 0, "nothing painted on a locked button")
    T.isnil(seen[btn])
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    T.eq(whileLocked, 0)
    T.truthy(seen[btn], "painted once the match ended")
    T.eq(seen[btn].bar, "buffs", "info says which bar")
    T.eq(seen[btn].helpful, true)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api paint aura: a claimed buff edge keeps the plugin's color through a restyle", function()
    local DUI = loadBuffs()
    local btn = DaylightUIBuffs.__groups.priest.button
    DUI.API.For("Neon").Paint("aura", function(b, parts)
        if parts.edge then parts.edge:SetVertexColor(0, 1, 0, 1) end
    end, { owns = { "edge" } })
    local real, edged = DaylightUI:GetModule("Buffs").ns.Widgets.PaintButtonEdge, {}
    DaylightUI:GetModule("Buffs").ns.Widgets.PaintButtonEdge = function(b, ...) edged[b] = true; return real(b, ...) end
    DUI:Set("Buffs", "settings.iconSize", 24)
    stub.RunTimers()
    DaylightUI:GetModule("Buffs").ns.Widgets.PaintButtonEdge = real
    T.isnil(edged[btn], "Daylight UI leaves a claimed edge alone")
    local r, g = btn.Edge:GetVertexColor()
    T.eq(r, 0); T.eq(g, 1)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api paint aura: the target's and raid tiles' aura buttons are painted too, with their border", function()
    local DUI, ns = stub.Load({ module = true })
    local btn = ns.auras.buffs.__groups.buffs.button
    local got
    DUI.API.For("Neon").Paint("aura", function(b, parts, info)
        if b == btn then got = { parts = parts, info = info } end
    end, { owns = { "border" } })
    stub.RunTimers()
    T.truthy(got, "the target's buff button is painted")
    T.truthy(got.parts.icon and got.parts.border, "its icon and border are parts")
    T.eq(got.info.helpful, true)
    local s = DUI.Style.GetShell(btn)
    local before = { s.border.TOP:GetVertexColor() }
    DUI:Set("UnitFrames", "targetAuras.iconBorder.buff", "class")
    DUI.UnitFramesRepaint = nil
    ns.Auras.RepaintBorders()
    stub.RunTimers()
    T.deq({ s.border.TOP:GetVertexColor() }, before, "a claimed border isn't recolored")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------

T.test("api paint chat: a painter runs on the chat, again after a style change, and keeps a claimed panel border", function()
    local DUI = stub.Load({ chat = true })
    stub.RunTimers()
    local calls = {}
    DUI.API.For("Neon").Paint("chat", function(f, parts, info)
        calls[#calls + 1] = { f, parts, info }
    end, { owns = { "panel", "boxTopLine" } })
    T.truthy(#calls >= 1, "painted at once")
    local parts = calls[#calls][2]
    T.eq(calls[#calls][1], _G.DaylightUIChat, "the chat's holder")
    T.eq(parts.panel, DUI.Style.GetShell(_G.DaylightUIChatPanel), "the corner panel's shell")
    T.truthy(calls[#calls][3].style == "daylight" or calls[#calls][3].style == "classic", "info says the chat style")
    local recolored, real = {}, DUI.Style.SetShellColors
    DUI.Style.SetShellColors = function(s, ...) recolored[s] = true; return real(s, ...) end
    local accent, stop = spyAccent(DUI)
    local before = #calls
    restyle(DUI)
    stop()
    DUI.Style.SetShellColors = real
    T.isnil(recolored[parts.panel], "a claimed panel border isn't recolored")
    if parts.boxTopLine then T.isnil(accent[parts.boxTopLine], "nor a claimed top line") end
    T.truthy(#calls > before, "painted again after the style change")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- The info panel, minimap and data bar
-- ---------------------------------------------------------------------

T.test("api paint infopanel: a painter runs on the panel, keeps a claimed ring and clock, and runs after a style change", function()
    local PW = require("panelworld")
    PW.login()
    local DUI = DaylightUI
    local calls = {}
    DUI.API.For("Neon").Paint("infopanel", function(f, parts)
        calls[#calls + 1] = parts
        if parts.ring then parts.ring:SetVertexColor(0, 1, 0, 1) end
        if parts.clock then parts.clock:SetTextColor(0, 0, 1) end
    end, { owns = { "ring", "clock" } })
    T.truthy(#calls >= 1, "painted at once")
    local parts = calls[#calls]
    T.eq(parts.body, DUI.Style.GetShell(_G.DaylightUIInfoPanelBody), "the panel's shell")
    local before = #calls
    DUI:Set("InfoPanel", "map.shape", "round")
    restyle(DUI)
    PW.settle()
    T.truthy(#calls > before, "painted again")
    parts = calls[#calls]
    -- Daylight UI's own small repaints (a minimap re-fit, the texts' colors) leave claimed pieces alone.
    local Map = stub.infopanel.Minimap or DaylightUI:GetModule("InfoPanel").ns.Minimap
    Map.PaintRing(true, false)
    Map.PaintTexts()
    if parts.ring then
        local r, g = parts.ring:GetVertexColor()
        T.eq(r, 0); T.eq(g, 1, "the claimed ring keeps the plugin's color")
    end
    if parts.clock then
        local _, _, b = parts.clock:GetTextColor()
        T.eq(b, 1, "the claimed clock keeps the plugin's color")
    end
    T.truthy(parts.ring or parts.clock, "a ring or a clock to check")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- Data texts
-- ---------------------------------------------------------------------

T.test("api paint datatext: a claimed text is drawn with no color codes, then gets them back", function()
    local PW = require("panelworld")
    PW.login()
    local DUI = DaylightUI
    local D = stub.infopanel.DataTexts
    local seen = {}
    local h = DUI.API.For("Neon").Paint("datatext", function(s, parts, info)
        seen[s] = info
        parts.text:SetTextColor(info.ink())
    end, { owns = { "text" } })
    local slot
    for _, s in ipairs(D.slots) do if s:IsShown() and s.text:GetText() then slot = s break end end
    T.truthy(slot, "a slot showing")
    T.truthy(seen[slot] and seen[slot].key, "info names its text")
    T.isnil(string.find(slot.text:GetText(), "|c", 1, true), "no color codes on a claimed text")
    local r = seen[slot].ink()
    T.eq(type(r), "number", "ink gives Daylight UI's number color")
    DUI.API.Off(h)
    PW.settle()
    T.truthy(string.find(slot.text:GetText(), "|c", 1, true), "codes back once the claim ends")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api paint datatext: a poll that changes nothing paints nothing", function()
    local PW = require("panelworld")
    PW.login()
    local n = 0
    DaylightUI.API.For("Neon").Paint("datatext", function() n = n + 1 end)
    local D = stub.infopanel.DataTexts
    local start = n
    for _ = 1, 5 do D.Update(true) end
    T.eq(n, start, "no paint while the texts stay the same")
end)

-- ---------------------------------------------------------------------
-- The XP bar
-- ---------------------------------------------------------------------

T.test("api paint xpbar: a claimed fill keeps the plugin's color through XP gains", function()
    local PW = require("panelworld")
    PW.login()
    local DUI = DaylightUI
    local XP = stub.infopanel.XP or DUI:GetModule("InfoPanel").ns.XP
    local seen = 0
    local info
    DUI.API.For("Neon").Paint("xpbar", function(f, parts, i)
        if f ~= XP.frame then return end
        seen, info = seen + 1, i
        parts.bar:SetStatusBarColor(0, 1, 0, 1)
    end, { owns = { "fill" } })
    T.truthy(seen >= 1, "painted at once")
    local painted, real = {}, DUI.Style.SetBarColor
    DUI.Style.SetBarColor = function(bar, ...) painted[bar] = true; return real(bar, ...) end
    local before = seen
    XP.Update()
    stub.FireEvent("PLAYER_XP_UPDATE", "player")
    stub.RunTimers()
    DUI.Style.SetBarColor = real
    T.isnil(painted[XP.bar], "Daylight UI leaves the claimed fill alone")
    T.truthy(seen > before, "painted again after an XP change")
    T.truthy(info and (info.which == "xp" or info.which == "rep"), "info says what it shows")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- Scrolling combat text
-- ---------------------------------------------------------------------

T.test("api paint combattext: every line is painted, its claimed text keeps the plugin color through the school color", function()
    local DUI = stub.Load()
    local CT = DUI.CombatText
    local s = CT.Sample(CreateFrame("Frame"))
    s.Refresh(600, 300)
    local kinds = {}
    DUI.API.For("Neon").Paint("combattext", function(f, parts, info)
        if info and info.kind then kinds[info.kind] = true end
        parts.text:SetTextColor(0, 1, 0)
    end, { owns = { "text" } })
    local lines = {}
    for n = 1, #CT.DEMO do lines[#lines + 1] = CT.DemoStep(s.stage, n) end
    T.truthy(next(kinds), "painters are told each line's kind")
    for i, line in ipairs(lines) do
        local r, g = line.fs:GetTextColor()
        T.eq(r, 0, "line " .. i); T.eq(g, 1, "line " .. i .. " keeps the plugin's color")
    end
    -- The pooled lines again: Daylight UI never sets a claimed text's color, the school's included.
    local root = s.stage.root
    for _ = 1, 150 do
        stub.Advance(1 / 30)
        local fn = root:GetScript("OnUpdate")
        if fn then fn(root, 1 / 30) end
    end
    T.truthy(#s.stage.spare > 0, "the lines went back to the pool")
    local others = 0
    for _, line in ipairs(lines) do
        local fs, real = line.fs, line.fs.SetTextColor
        fs.SetTextColor = function(self, r, g, b, ...)
            if not (r == 0 and g == 1 and b == 0) then others = others + 1 end
            return real(self, r, g, b, ...)
        end
    end
    for n = 1, #CT.DEMO do CT.DemoStep(s.stage, n) end
    T.eq(others, 0, "only the plugin colors a claimed text")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api paint combattext: no painter, a burst of lines, no paint call", function()
    local DUI = stub.Load()
    local CT = DUI.CombatText
    local s = CT.Sample(CreateFrame("Frame"))
    s.Refresh(600, 300)
    local R, painted, made = DUI.APIReport, 0, 0
    local realPainted, realMade = R.Painted, R.Made
    R.Painted = function(kind, ...) if kind == "combattext" then painted = painted + 1 end; return realPainted(kind, ...) end
    R.Made = function(kind, ...) if kind == "combattext" then made = made + 1 end; return realMade(kind, ...) end
    for i = 1, 200 do CT.DemoStep(s.stage, i) end
    R.Painted, R.Made = realPainted, realMade
    -- A new pooled line is reported once as it's made; showing a line again asks nothing.
    T.eq(painted, made, "only the reports of lines made, none per line shown")
    T.truthy(made < 200, "lines are pooled")
end)
