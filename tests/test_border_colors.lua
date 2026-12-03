local stub = require("stub")

-- Border color and shadow color: General's, a section's own, and what reads them.

local RED, BLUE = { 0.9, 0.1, 0.1 }, { 0.1, 0.2, 0.9 }

local function shellOn(opts)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 100)
    return DaylightUI.Style.Shell(f, opts), f
end

local function rgbOf(tex)
    local r, g, b = tex:GetVertexColor()
    return { r, g, b }
end

T.test("border colors: the defaults paint exactly the old colors", function()
    local DUI = stub.Load()
    local S = DUI.Style
    T.eq(DUI:Get("general", "borderColor"), "shell")
    T.eq(DUI:Get("general", "shadowColor"), "black")
    local s = shellOn({ window = true })
    T.rgb(rgbOf(s.border.TOP), S.BORDER, "outline")
    T.rgb(rgbOf(s.fillet.TOPLEFT), S.BORDER, "fillet")
    T.rgb(rgbOf(s.band.TOP), S.BAND, "band")
    T.rgb(rgbOf(s.shadow.TOPLEFT), { 0, 0, 0 }, "shadow corner")
    T.rgb({ s.shadow.TOP.__gradient[2].r, s.shadow.TOP.__gradient[2].g, s.shadow.TOP.__gradient[2].b }, { 0, 0, 0 }, "shadow edge")
    local j = S.ShellJoin(s:GetParent())
    T.rgb(rgbOf(j.outline), S.BORDER, "join outline")
    T.rgb(rgbOf(j.shadow), { 0, 0, 0 }, "join shadow")
end)

T.test("border colors: General's One color paints the outline, a darker band and the shadow", function()
    local DUI = stub.Load()
    local S = DUI.Style
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", RED)
    DUI:Set("general", "shadowColor", "custom")
    DUI:Set("general", "shadowCustom", BLUE)
    stub.RunTimers()
    local s = shellOn({ window = true })
    T.rgb(rgbOf(s.border.TOP), RED, "outline")
    T.rgb(rgbOf(s.fillet.TOPLEFT), RED, "fillet")
    local k = S.BAND_K
    T.rgb(rgbOf(s.band.TOP), { RED[1] * k, RED[2] * k, RED[3] * k }, "band")
    T.rgb(rgbOf(s.shadow.TOPLEFT), BLUE, "shadow corner")
    T.near(s.shadow.TOP.__gradient[2].b, BLUE[3], 1e-6, "shadow edge")
    local j = S.ShellJoin(s:GetParent())
    T.rgb(rgbOf(j.outline), RED, "a join's outline")
    T.rgb(rgbOf(j.shadow), BLUE, "a join's shadow")
    DUI:Set("general", "heavyBorder", false)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.TOP), RED, "a plain line takes it too")
end)

T.test("border colors: accent and class read at paint time and repaint", function()
    local DUI = stub.Load()
    local S = DUI.Style
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE" }
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.3, 0.6, 0.2 })
    DUI:Set("general", "borderColor", "accent")
    DUI:Set("general", "shadowColor", "class")
    stub.RunTimers()
    local s = shellOn({ window = true })
    T.rgb(rgbOf(s.border.TOP), { S.Accent() }, "the accent")
    T.rgb(rgbOf(s.shadow.TOPLEFT), { S.ClassColor("MAGE") }, "the class")
    DUI:Set("general", "accentColor", { 0.8, 0.5, 0.1 })
    stub.RunTimers()
    T.rgb(rgbOf(s.border.TOP), { S.Accent() }, "a new accent repaints")
    T.near(s.border.TOP.__vertex[1], 0.8, 0.2, "the new one")
    stub.units.player.class = "PRIEST"
    S.RepaintAll()
    T.rgb(rgbOf(s.shadow.TOPLEFT), { S.ClassColor("PRIEST") }, "another class repaints")
end)

T.test("border colors: a highlight wins, and nil goes back to the resting color", function()
    local DUI = stub.Load()
    local S = DUI.Style
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", RED)
    stub.RunTimers()
    local s = shellOn({ window = true })
    S.LightShell(s)
    T.rgb(rgbOf(s.border.LEFT), { S.Accent() }, "lit in the accent")
    S.SetShellColors(s, nil)
    T.rgb(rgbOf(s.border.LEFT), RED, "back to the picked color, not the old black")
    S.ShellColorsFromBoolean(s, stub.Secret(true), { 1, 0, 0 }, { 0.5, 0, 0 })
    local off = s.border.LEFT.__vertexFromBoolean[3]
    T.near(off.r, RED[1], 1e-6); T.near(off.b, RED[3], 1e-6, "a secret flag's off color is the picked one")
    local band = s.band.TOP.__vertexFromBoolean[3]
    T.near(band.r, RED[1] * S.BAND_K, 1e-6, "and the band's")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("border colors: the gradient border still sweeps with every choice", function()
    local DUI = stub.Load()
    local S = DUI.Style
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE" }
    DUI:Set("general", "accent", "classGradient")
    DUI:Set("general", "gradientBorder", true)
    DUI:Set("general", "heavyBorder", false)
    stub.RunTimers()
    local s = shellOn({ window = true })
    T.truthy(s.border.TOP.__gradient, "Daylight UI's border sweeps")
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", RED)
    stub.RunTimers()
    T.truthy(s.border.TOP.__gradient, "a picked color still sweeps")
    DUI:Set("general", "heavyBorder", true)
    stub.RunTimers()
    T.truthy(s.band.TOP.__gradient, "heavy: the band sweeps")
    T.rgb(rgbOf(s.border.LEFT), RED, "and the outline wears the picked color")
    DUI:Set("general", "gradientBorder", false)
    DUI:Set("general", "borderColor", "accent")
    stub.RunTimers()
    T.truthy(s.border.TOP.__gradient, "a gradient accent sweeps the outline by itself")
end)

-- At a thin heavy border the band's top is one pixel, the same pixel as its lit
-- line: a flat lit line there hid the band's color along the whole top edge.
T.test("border colors: the heavy band's lit top line lights the band's own color", function()
    local DUI = stub.Load()
    DUI:Set("general", "accent", "gradient")
    DUI:Set("general", "gradientBorder", true)
    DUI:Set("general", "heavyBorder", true)
    DUI:Set("general", "borderPx", 3)
    stub.RunTimers()
    local s = shellOn({ window = true })
    T.truthy(s.band.TOP.__gradient, "the band sweeps")
    T.truthy(s.lit:IsShown(), "the lit line is drawn")
    T.eq(s.lit.__blend, "ADD", "it brightens the band under it instead of covering it")
    -- On the plain band it still comes out as the old lit color.
    local lit, band = rgbOf(s.lit), DUI.Style.BAND
    T.near(band[1] + lit[1], DUI.Style.BAND_LIT[1], 0.01, "the plain look keeps its lit line")
end)

T.test("border colors: a section's own color, General's while global, copied when switched off", function()
    local DUI = stub.Load({ qol = true })
    local S = DUI.Style
    local s = shellOn({ look = { "QoL", "flightFrame" } })
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", BLUE)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), BLUE, "on the global style: General's")
    DUI:Set("QoL", "flightFrame.global", false)
    stub.RunTimers()
    T.eq(DUI:Get("QoL", "flightFrame.borderColor"), "custom", "switching off starts from General's")
    T.rgb(DUI:Get("QoL", "flightFrame.borderCustom"), BLUE)
    T.rgb(rgbOf(s.border.LEFT), BLUE, "nothing jumps")
    local laid = 0
    local layout = S.LayoutShell
    S.LayoutShell = function(x, ...) if x == s then laid = laid + 1 end return layout(x, ...) end
    DUI:Set("QoL", "flightFrame.borderCustom", RED)
    DUI:Set("QoL", "flightFrame.shadowColor", "custom")
    DUI:Set("QoL", "flightFrame.shadowCustom", BLUE)
    S.LayoutShell = layout
    T.rgb(rgbOf(s.border.LEFT), RED, "its own color")
    T.rgb(rgbOf(s.shadow.TOPLEFT), BLUE, "its own shadow color")
    T.eq(laid, 0, "a color change repaints without a re-layout")
    DUI:Set("general", "borderCustom", { 0.5, 0.5, 0.1 })
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), RED, "General's change doesn't reach it now")
    DUI:Set("QoL", "flightFrame.global", true)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), { 0.5, 0.5, 0.1 }, "back on the global style")
end)

T.test("border colors: a profile that never picked one saves nothing new", function()
    local DUI = stub.Load()
    DUI.Profiles.AddPreset("DPS/Tank")
    DUI:Set("general", "softness", 0.5)
    stub.RunTimers()
    stub.FireEvent("PLAYER_LOGOUT")
    local p = DaylightUIDB.profileData[DUI.DB.DEFAULT]
    for _, k in ipairs({ "borderColor", "borderCustom", "shadowColor", "shadowCustom" }) do
        T.isnil(p.general[k], k)
    end
end)

T.test("border colors: chat, loot feed and flight timer picks move into their looks", function()
    local DUI = stub.Load()
    -- Saved data from several releases back: chat's old flat border with its own
    -- color, the loot feed's quality border, the flight timer's own color.
    local p = { general = {}, modules = {
        Chat = { border = "flat", borderSize = 2, borderColor = "custom", borderCustom = { 0.2, 0.4, 0.6 } },
        QoL = { lootFeedBorderColor = "quality", flightBorderColor = "custom", flightBorderCustom = { 0.1, 0.9, 0.2 } },
    } }
    DUI.DB.SectionLooks(p)
    local chat, qol = p.modules.Chat, p.modules.QoL
    T.eq(chat.frameStyle.global, false, "chat keeps its own look")
    T.eq(chat.frameStyle.heavyBorder, false)
    T.eq(chat.frameStyle.borderColor, "custom", "its color pick")
    T.rgb(chat.frameStyle.borderCustom, { 0.2, 0.4, 0.6 })
    T.isnil(chat.borderColor); T.isnil(chat.borderCustom)
    T.eq(qol.lootFeedFrame.global, false)
    T.eq(qol.lootFeedFrame.borderColor, "quality", "the loot feed's quality border")
    T.isnil(qol.lootFeedBorderColor)
    T.eq(qol.flightFrame.borderColor, "custom")
    T.rgb(qol.flightFrame.borderCustom, { 0.1, 0.9, 0.2 })
    T.isnil(qol.flightBorderColor); T.isnil(qol.flightBorderCustom)
    -- A chat that had a color but its global style back on: nothing changes.
    local q = { general = {}, modules = { Chat = { borderColor = "shell", borderCustom = { 1, 1, 1 } },
                                         QoL = { lootFeedBorderColor = "normal" } } }
    DUI.DB.SectionLooks(q)
    T.isnil(q.modules.Chat.frameStyle, "Default changes nothing")
    T.isnil(q.modules.Chat.borderColor)
    T.isnil(q.modules.QoL.lootFeedFrame)
    local before = DUI.DB.Copy(p)
    DUI.DB.SectionLooks(p)
    T.deq(p, before, "a second run changes nothing")
end)

T.test("border colors: General's rows and every section's rows", function()
    local DUI = stub.Load()
    local found = {}
    for _, item in ipairs(DUI.Options.LookRows("frameStyle")) do found[item.key] = item end
    for _, k in ipairs({ "borderColor", "borderCustom", "shadowColor", "shadowCustom" }) do
        T.truthy(found["frameStyle." .. k], "section row " .. k)
    end
    T.truthy(found["frameStyle.borderCustom"].disabled(function(key)
        return key == "frameStyle.borderColor" and "shell" or nil end), "the picker waits for One color")
    local keys = {}
    for _, pg in DUI.Options.Pages() do
        if pg.scope == "general" then
            for _, g in ipairs(pg.groups or {}) do
                for _, item in ipairs(g.items or {}) do if item.key then keys[item.key] = g.label end end
            end
        end
    end
    T.eq(keys.borderColor, "Borders and shadows", "General's border color row")
    T.eq(keys.shadowCustom, "Borders and shadows", "General's shadow color picker")
end)

T.test("border colors: a unit frame's own border has its own opacity and colors", function()
    local DUI, ns = stub.Load({ module = true })
    local S = DUI.Style
    local f = ns.frames.target
    local s = S.GetShell(f)
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", BLUE)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), BLUE, "off: General's color")
    DUI:Set("UnitFrames", "target.shell.own", true)
    DUI:Set("UnitFrames", "target.shell.borderColor", "custom")
    DUI:Set("UnitFrames", "target.shell.borderCustom", RED)
    DUI:Set("UnitFrames", "target.shell.shadowColor", "custom")
    DUI:Set("UnitFrames", "target.shell.shadowCustom", BLUE)
    DUI:Set("UnitFrames", "target.shell.borderAlpha", 0.5)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), RED, "its own color")
    T.near(s.border.LEFT.__vertex[4], 0.5, 1e-6, "its own opacity")
    T.rgb(rgbOf(s.shadow.TOPLEFT), BLUE, "its own shadow color")
    T.rgb(rgbOf(S.GetShell(ns.frames.player).border.LEFT), BLUE, "only that frame")
    DUI:Set("UnitFrames", "target.shell.own", false)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), BLUE, "off again: General's")
    T.near(s.border.LEFT.__vertex[4], DUI:Get("general", "borderAlpha"), 1e-6)
end)

T.test("border colors: an own border switched on before keeps the opacity it showed", function()
    local DUI, ns = stub.Load({ module = true })
    local p = { general = { borderAlpha = 0.4 }, positions = {}, modules = { UnitFrames = { groupFrames = 20,
        target = { shell = { own = true, borderPx = 3 } }, player = { shell = { own = false } } } } }
    ns.UpgradeGroupFrames(p)
    T.near(p.modules.UnitFrames.target.shell.borderAlpha, 0.4, 1e-6, "pinned to General's")
    T.isnil(p.modules.UnitFrames.player.shell.borderAlpha, "an own border not in use follows the default")
    local fresh = { general = { borderAlpha = 0.4 }, positions = {}, modules = {} }
    ns.UpgradeGroupFrames(fresh)
    T.isnil(fresh.modules.UnitFrames.target, "a new profile gets nothing")
end)

T.test("border colors: the XP bar's own border has its own opacity and colors", function()
    local DUI = stub.Load({ infopanel = true })
    local S = DUI.Style
    local P = stub.infopanel.Panel
    local s = S.GetShell(P.xp)
    DUI:Set("InfoPanel", "xp.shell.own", true)
    DUI:Set("InfoPanel", "xp.shell.borderColor", "custom")
    DUI:Set("InfoPanel", "xp.shell.borderCustom", RED)
    DUI:Set("InfoPanel", "xp.shell.borderAlpha", 0.5)
    stub.RunTimers()
    T.rgb(rgbOf(s.border.LEFT), RED, "its own color")
    T.near(s.border.LEFT.__vertex[4], 0.5, 1e-6, "its own opacity")
    local p = { general = { borderAlpha = 0.3 }, modules = { InfoPanel = { xp = { shell = { own = true } } } } }
    stub.infopanel.UpgradeShellAlpha(p)
    T.near(p.modules.InfoPanel.xp.shell.borderAlpha, 0.3, 1e-6, "an old own border keeps the opacity it showed")
    p.modules.InfoPanel.xp.shell.borderAlpha = nil
    stub.infopanel.UpgradeShellAlpha(p)
    T.isnil(p.modules.InfoPanel.xp.shell.borderAlpha, "once only")
end)
