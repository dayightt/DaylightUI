-- The options window's three shared pieces: the slanted page tab, the More
-- line at the bottom of a card, and the module dot in the rail. Each is
-- tested alone, the way a player meets it: its size, its looks at rest, on
-- hover, picked or open, off, after an accent change, and on a controller.
local stub = require("stub")

local WARRIOR = { 0.776, 0.608, 0.427 }   -- a mid accent: picked text must be dark on it
local ROGUE = { 1, 0.96, 0.41 }

-- A fixed accent, flat (no gradient pair), so fills read back as one color.
local function useAccent(DUI, c)
    DUI.Style.Accent = function() return c[1], c[2], c[3] end
    DUI.Style.AccentPair = function() return nil end
end

-- A General change as the player makes it, so the repaint runs the real way.
local function changeAccent(DUI, c)
    useAccent(DUI, c)
    local now = DUI:Get("general", "accent")
    DUI:Set("general", "accent", now == "class" and "daylight" or "class")
    stub.RunTimers()
end

local function settle(DUI)
    for _ = 1, 60 do
        local d = DUI.Motion.Driver()
        if not d then return end
        stub.RunOnUpdate(d, 0.05)
    end
end

local function clicksHeard(DUI)
    local heard = {}
    local old = DUI.Sound.Play
    DUI.Sound.Play = function(name, ...) heard[#heard + 1] = name; return old(name, ...) end
    return heard, function() DUI.Sound.Play = old end
end

local function has(list, v)
    for _, x in ipairs(list) do if x == v then return true end end
    return false
end

-- A texture painted in a color: its tint, or both ends of a gradient.
local function tintOf(tex)
    if tex.__gradient then
        local a = tex.__gradient[2]
        return { a.r, a.g, a.b, a.a }
    end
    return tex.__vertex or { 1, 1, 1, 1 }
end

local function seen(tex)
    if not tex or not tex:IsShown() then return false end
    local a = (tex:GetAlpha() or 1) * (tintOf(tex)[4] or 1)
    return a > 0.01
end

local function dark(c)
    return c[1] < 0.15 and c[2] < 0.15 and c[3] < 0.15
end

local function fontSize(fs) return fs.__font and fs.__font[2] end

-- ---------------------------------------------------------------------
-- The slanted page tab
-- ---------------------------------------------------------------------

T.test("a slanted tab is 28 px tall, body text, as wide as its text plus 16 px each side", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.SlantTab), "function", "W.SlantTab exists")
    T.eq(W.SLANT_TAB_H, 28, "28 px tall")
    T.eq(W.SLANT_TAB_SLANT, 8, "an 8 px slant at each end")
    T.eq(W.SLANT_TAB_PAD, 16, "16 px between the text and each end")
    T.eq(W.SLANT_TAB_GAP, 2, "2 px between tabs")
    local t = W.SlantTab(UIParent, "Messages")
    T.eq(t:GetHeight(), 28)
    T.eq(t.text:GetText(), "Messages")
    T.eq(fontSize(t.text), DUI.Style.SIZE.body, "text 13")
    t.FitWidth()
    T.eq(t:GetWidth(), math.ceil(t.text:GetStringWidth()) + 32, "the text plus 32")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a slanted tab rests on the card fill in tan, lights white on hover, picked fills with the accent and dark text", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.SlantTab), "function", "W.SlantTab exists")
    useAccent(DUI, WARRIOR)
    local t = W.SlantTab(UIParent, "Panel")
    t.FitWidth()
    T.rgb(t.text.__textColor, DUI.Style.INK.LABEL, "tan at rest")
    T.rgb(tintOf(t.bg), W.COLORS.card, "the card fill at rest")
    local rest = tintOf(t.bg)
    t:GetScript("OnEnter")(t)
    settle(DUI)
    T.rgb(t.text.__textColor, DUI.Style.INK.VALUE, "white on hover")
    local hover = tintOf(t.bg)
    T.truthy(hover[1] ~= rest[1] or hover[2] ~= rest[2] or hover[3] ~= rest[3], "the fill lifts on hover")
    t:GetScript("OnLeave")(t)
    settle(DUI)
    T.rgb(t.text.__textColor, DUI.Style.INK.LABEL, "tan again once the pointer leaves")
    t.Pick(true)
    T.truthy(t.picked, "picked")
    T.rgb(tintOf(t.bg), WARRIOR, "the accent fill")
    T.truthy(seen(t.bg), "the fill shows")
    T.truthy(dark(t.text.__textColor), "dark text on the accent")
    t.Pick(false)
    T.rgb(tintOf(t.bg), W.COLORS.card, "unpicked: back to the card fill")
    T.rgb(t.text.__textColor, DUI.Style.INK.LABEL, "and tan text")
end)

T.test("a slanted tab's Pick lands at once with motion off, and settles in the accent with motion on", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.SlantTab), "function", "W.SlantTab exists")
    useAccent(DUI, WARRIOR)
    DUI:Set("general", "motion", false)
    stub.RunTimers()
    local t = W.SlantTab(UIParent, "Panel")
    t.Pick(true, true)
    T.rgb(tintOf(t.bg), WARRIOR, "motion off: filled at once")
    T.truthy(dark(t.text.__textColor), "motion off: dark text at once")
    t.Pick(false, true)
    T.rgb(tintOf(t.bg), W.COLORS.card, "motion off: unpicked at once")
    DUI:Set("general", "motion", true)
    stub.RunTimers()
    t.Pick(true, true)
    settle(DUI)
    T.rgb(tintOf(t.bg), WARRIOR, "motion on: settles in the accent")
    T.truthy(dark(t.text.__textColor), "and dark text")
    t.Pick(false)
    T.rgb(tintOf(t.bg), W.COLORS.card, "a refill (no animate) lands at once even with motion on")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a slanted tab that's off is dimmed, takes no clicks and doesn't light under the mouse", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.SlantTab), "function", "W.SlantTab exists")
    local t = W.SlantTab(UIParent, "Whispers")
    t.SetOff(true)
    T.falsy(t:IsEnabled(), "off: no clicks")
    T.rgb(t.text.__textColor, DUI.Style.INK.OFF, "off: dim text")
    T.truthy(seen(t.bg), "the fill still shows")
    T.truthy((t.bg:GetAlpha() or 1) * (tintOf(t.bg)[4] or 1) < 0.9, "at a lower opacity")
    t:GetScript("OnEnter")(t)
    settle(DUI)
    T.rgb(t.text.__textColor, DUI.Style.INK.OFF, "no hover while off")
    t.SetOff(false)
    T.truthy(t:IsEnabled(), "on again")
    T.rgb(t.text.__textColor, DUI.Style.INK.LABEL, "tan again")
end)

T.test("clicking a slanted tab runs its handler and plays the click sound", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.SlantTab), "function", "W.SlantTab exists")
    local heard, undo = clicksHeard(DUI)
    local t = W.SlantTab(UIParent, "Messages")
    local hits = 0
    t:SetScript("OnClick", function() hits = hits + 1 end)
    t:Click()
    undo()
    T.eq(hits, 1, "the handler ran")
    T.truthy(has(heard, "click"), "the click sound")
end)

T.test("a picked slanted tab repaints in the new accent after the accent setting changes", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.SlantTab), "function", "W.SlantTab exists")
    useAccent(DUI, WARRIOR)
    local t = W.SlantTab(UIParent, "Panel")
    t.Pick(true)
    T.rgb(tintOf(t.bg), WARRIOR)
    changeAccent(DUI, ROGUE)
    settle(DUI)
    T.rgb(tintOf(t.bg), ROGUE, "the new accent, read when painting")
    T.truthy(dark(t.text.__textColor), "dark text on the light accent too")
end)

-- ---------------------------------------------------------------------
-- The More line
-- ---------------------------------------------------------------------

-- Distinct lengths, given out of order: shortest first is then one order.
local NAMES = { "background", "ends", "animation", "angle", "texture", "shadow", "position" }
local SORTED = { "ends", "angle", "shadow", "texture", "position", "animation", "background" }

-- The names a closed line shows, in order, from "More: a, b, c" (a trailing
-- ellipsis allowed).
local function shownNames(text)
    local rest = text:match("^More: (.*)$")
    if not rest then return nil end
    rest = rest:gsub("%s*…$", ""):gsub("%s*%.%.%.$", ""):gsub(",%s*$", "")
    local out = {}
    for name in rest:gmatch("[^,]+") do out[#out + 1] = (name:gsub("^%s+", ""):gsub("%s+$", "")) end
    return out
end

T.test("a closed More line is 30 px, names the hidden rows shortest first in tan, the count at the right", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.MoreLine), "function", "W.MoreLine exists")
    local m = W.MoreLine(UIParent)
    m:SetWidth(620)
    m.Set(NAMES, #NAMES)
    T.eq(m:GetHeight(), 30, "30 px tall")
    T.truthy(m:IsShown(), "shown with rows behind it")
    T.eq(fontSize(m.text), DUI.Style.SIZE.small, "words 12")
    T.eq(fontSize(m.count), DUI.Style.SIZE.small, "count 12")
    T.rgb(m.text.__textColor, DUI.Style.INK.LABEL, "words tan")
    T.rgb(m.count.__textColor, DUI.Style.INK.OFF, "count dim")
    T.eq(m.count:GetText(), tostring(#NAMES), "the count of hidden rows")
    T.eq(m.text:GetText(), "More: " .. table.concat(SORTED, ", "), "every name fits a wide card, shortest first")
    local p = select(1, m.count:GetPoint(1))
    T.truthy(p == "RIGHT" or p == "TOPRIGHT" or p == "BOTTOMRIGHT", "the count sits at the right")
end)

T.test("a More line too narrow for every name cuts at a whole name and stays inside the line", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.MoreLine), "function", "W.MoreLine exists")
    local m = W.MoreLine(UIParent)
    m:SetWidth(200)
    m.Set(NAMES, #NAMES)
    local text = m.text:GetText()
    local names = shownNames(text)
    T.truthy(names, "starts with More: (" .. tostring(text) .. ")")
    T.truthy(#names >= 1 and #names < #SORTED, "some names, not all (" .. text .. ")")
    for i, name in ipairs(names) do
        T.eq(name, SORTED[i], "a whole name, in order, never cut mid-word")
    end
    local room = 200 - 2 * 14 - m.count:GetStringWidth()
    T.truthy(m.text:GetStringWidth() <= room, "never wider than the line (" .. m.text:GetStringWidth() .. " of " .. room .. ")")
end)

T.test("an open More line reads Less; a click toggles it, tells the card and plays the click sound", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.MoreLine), "function", "W.MoreLine exists")
    local m = W.MoreLine(UIParent)
    m:SetWidth(420)
    m.Set(NAMES, #NAMES)
    local told = {}
    m.onToggle = function(open) told[#told + 1] = open end
    m.SetOpen(true)
    T.eq(m.text:GetText(), "Less", "open")
    T.eq(#told, 0, "SetOpen from the card doesn't call back")
    m.SetOpen(false)
    T.truthy(m.text:GetText():find("^More: "), "closed again")
    local heard, undo = clicksHeard(DUI)
    m:Click()
    T.eq(told[1], true, "a click opens it and says so")
    T.eq(m.text:GetText(), "Less")
    m:Click()
    undo()
    T.eq(told[2], false, "a second click closes it")
    T.truthy(m.text:GetText():find("^More: "))
    T.truthy(has(heard, "click"), "the click sound")
end)

T.test("a More line lights white under the mouse, its count tan", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.MoreLine), "function", "W.MoreLine exists")
    local m = W.MoreLine(UIParent)
    m:SetWidth(420)
    m.Set(NAMES, #NAMES)
    m:GetScript("OnEnter")(m)
    settle(DUI)
    T.rgb(m.text.__textColor, DUI.Style.INK.VALUE, "words white")
    T.rgb(m.count.__textColor, DUI.Style.INK.LABEL, "count tan")
    m:GetScript("OnLeave")(m)
    settle(DUI)
    T.rgb(m.text.__textColor, DUI.Style.INK.LABEL, "tan again")
    T.rgb(m.count.__textColor, DUI.Style.INK.OFF)
end)

T.test("a More line with nothing behind it is hidden", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.MoreLine), "function", "W.MoreLine exists")
    local m = W.MoreLine(UIParent)
    m:SetWidth(420)
    m.Set({}, 0)
    T.falsy(m:IsShown(), "no hidden rows: no line")
    m.Set({ "ends" }, 1)
    T.truthy(m:IsShown(), "back once a row hides behind it")
    T.eq(m.text:GetText(), "More: ends")
end)

T.test("a More line's words go through the translation table", function()
    local DUI = stub.Load{ locale = function(L)
        setmetatable(L, { __index = function(_, k) return "«" .. tostring(k) .. "»" end })
    end }
    local W = DUI.Widgets
    T.eq(type(W.MoreLine), "function", "W.MoreLine exists")
    local m = W.MoreLine(UIParent)
    m:SetWidth(620)
    m.Set({ "«ends»", "«angle»" }, 2)
    local text = m.text:GetText() or ""
    T.truthy(text:find("«", 1, true), "translated: " .. text)
    local left = text
    repeat local before = left; left = left:gsub("«[^«»]*»", "") until left == before
    T.falsy(left:find("More", 1, true), "no English 'More' outside the translation: " .. text)
    m.SetOpen(true)
    T.eq(m.text:GetText(), "«Less»", "Less is translated")
end)

-- ---------------------------------------------------------------------
-- The module dot
-- ---------------------------------------------------------------------

T.test("a module dot that's on is a 7 px accent fill and follows an accent change", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.ModuleDot), "function", "W.ModuleDot exists")
    useAccent(DUI, WARRIOR)
    local d = W.ModuleDot(UIParent)
    d.Set("on")
    settle(DUI)
    T.truthy(d:IsShown(), "shown")
    T.truthy(seen(d.fill), "filled")
    T.eq(d.fill:GetWidth(), 7, "7 px")
    T.eq(d.fill:GetHeight(), 7)
    T.rgb(tintOf(d.fill), WARRIOR, "in the accent")
    changeAccent(DUI, ROGUE)
    settle(DUI)
    T.rgb(tintOf(d.fill), ROGUE, "the new accent, read when painting")
end)

T.test("a module dot that's off is a 1 px ring in the off color, not filled", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.ModuleDot), "function", "W.ModuleDot exists")
    local d = W.ModuleDot(UIParent)
    d.Set("on")
    settle(DUI)
    d.Set("off")
    settle(DUI)
    T.truthy(d:IsShown(), "still shown")
    T.falsy(seen(d.fill), "the fill is gone")
    T.truthy(seen(d.ring), "the ring shows")
    T.eq(d.ring:GetWidth(), 7, "the same 7 px")
    T.rgb(tintOf(d.ring), DUI.Style.INK.OFF, "in the off color")
    d.Set("on")
    settle(DUI)
    T.truthy(seen(d.fill), "on again: filled")
end)

T.test("a module dot for a module that isn't installed is hidden and takes no clicks", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.ModuleDot), "function", "W.ModuleDot exists")
    local d = W.ModuleDot(UIParent)
    local hits = 0
    d.onClick = function() hits = hits + 1 end
    d.Set("missing")
    settle(DUI)
    T.falsy(d:IsShown(), "no dot")
    T.truthy(not d:IsShown() or not d:IsMouseEnabled(), "nothing there to click")
    d.Set("off")
    T.truthy(d:IsShown(), "back once it's installed")
end)

T.test("clicking a module dot calls onClick and shows what a click does in the tooltip", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.ModuleDot), "function", "W.ModuleDot exists")
    local tips = {}
    local oldTip = W.Tooltip
    W.Tooltip = function(owner, title, desc) tips[#tips + 1] = { owner = owner, title = title, desc = desc } end
    local d = W.ModuleDot(UIParent)
    d.Set("off")
    local hits = 0
    d.onClick = function() hits = hits + 1 end
    d:Click()
    T.eq(hits, 1, "onClick ran")
    d:GetScript("OnEnter")(d)
    W.Tooltip = oldTip
    T.truthy(#tips >= 1 and tips[#tips].owner == d, "our tooltip, on the dot")
    T.truthy(tips[#tips] and tips[#tips].desc ~= nil, "with a line saying what a click does")
end)

T.test("a module dot is easy to hit: its click area is at least 20 px, though it draws 7", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.ModuleDot), "function", "W.ModuleDot exists")
    local d = W.ModuleDot(UIParent)
    d.Set("on")
    local r = d.__hitRect or { 0, 0, 0, 0 }
    local w = d:GetWidth() - r[1] - r[2]
    local h = d:GetHeight() - r[3] - r[4]
    T.truthy(w >= 20, "at least 20 px wide (" .. w .. ")")
    T.truthy(h >= 20, "at least 20 px tall (" .. h .. ")")
    T.truthy(d:IsMouseEnabled(), "takes the mouse")
end)

-- ---------------------------------------------------------------------
-- Controller
-- ---------------------------------------------------------------------

T.test("the slanted tab, the More line and the module dot are each a D-pad stop that lights like a hover", function()
    local DUI = stub.Load()
    local W = DUI.Widgets
    T.eq(type(W.SlantTab), "function", "W.SlantTab exists")
    T.eq(type(W.MoreLine), "function", "W.MoreLine exists")
    T.eq(type(W.ModuleDot), "function", "W.ModuleDot exists")
    useAccent(DUI, WARRIOR)
    local ignored = {}
    _G.SmartNavigation_MarkFrameIgnored = function(f) if f then ignored[f] = true end end

    local t = W.SlantTab(UIParent, "Messages")
    T.eq(t:GetObjectType(), "Button", "the tab is a button the game's cursor stops on")
    T.truthy(t:IsMouseEnabled(), "and takes the cursor")
    T.eq(type(t.OnSmartNavSelect), "function", "the tab answers the D-pad")
    t.OnSmartNavSelect(t)
    settle(DUI)
    T.rgb(t.text.__textColor, DUI.Style.INK.VALUE, "landing on the tab lights it as a hover")
    T.eq(type(t.OnSmartNavDeselect), "function", "and to the D-pad leaving")
    t.OnSmartNavDeselect(t)
    settle(DUI)
    T.rgb(t.text.__textColor, DUI.Style.INK.LABEL, "leaving it rests it")

    local m = W.MoreLine(UIParent)
    m:SetWidth(420)
    m.Set(NAMES, #NAMES)
    T.truthy(m:IsMouseEnabled(), "the More line takes the cursor")
    T.eq(type(m.OnSmartNavSelect), "function", "the More line answers the D-pad")
    T.eq(type(m.OnSmartNavClick), "function", "and A")
    local told
    m.onToggle = function(open) told = open end
    m.OnSmartNavSelect(m)
    settle(DUI)
    T.rgb(m.text.__textColor, DUI.Style.INK.VALUE, "landing on the More line lights it")
    m.OnSmartNavClick(m)
    T.eq(told, true, "A opens it")
    T.eq(m.text:GetText(), "Less")

    local d = W.ModuleDot(UIParent)
    d.Set("off")
    T.truthy(d:IsMouseEnabled(), "the dot takes the cursor")
    T.eq(type(d.OnSmartNavSelect), "function", "the dot is its own D-pad stop")
    T.eq(type(d.OnSmartNavClick), "function", "and A")
    local hits = 0
    d.onClick = function() hits = hits + 1 end
    d.OnSmartNavClick(d)
    T.eq(hits, 1, "A on the dot does what a click does")

    T.falsy(ignored[t] or ignored[m] or ignored[d], "none is skipped by the D-pad")
    _G.SmartNavigation_MarkFrameIgnored = nil
end)
