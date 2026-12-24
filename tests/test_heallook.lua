local stub = require("stub")

-- The looks an incoming heal can wear (Look > Heals and shields > Incoming
-- heal look): Flat (the block, as ever), Glow tip and Flow.

local PLAYER = { unit = "player", label = "Player", power = true, slant = "right", tab = true }
local PCFG = { width = 220, height = 50, powerHeight = 13, showName = true, slant = true }
local TARGET = { unit = "target", label = "Target", power = true, slant = "left", tab = true }
local SQUARE = { unit = "focus", label = "Focus", power = true }
local SCFG = { width = 120, height = 30, powerHeight = 6, showName = true }

local function make(spec, cfg, colors)
    local _, ns = stub.Load({ module = true, login = false })
    ns.UF.colors = colors
    local f = ns.UF.Create(spec)
    ns.UF.Layout(f, cfg, ns.DEFAULTS.playerText)
    return f, ns
end

local function unit(health, incoming, mine)
    return { name = "Pal", isPlayer = true, class = "DRUID", health = health, maxHealth = 100, pct = health,
             incoming = incoming, incomingMine = mine, absorbs = 0 }
end

local function alphaOf(bar) return select(4, bar:GetStatusBarColor()) end
local function fillOf(bar) return bar:GetStatusBarTexture() end

-- Every point of a region hangs off rel.
local function hangsOff(region, rel)
    if region:GetNumPoints() == 0 then return false end
    for i = 1, region:GetNumPoints() do
        if select(2, region:GetPoint(i)) ~= rel then return false end
    end
    return true
end

local function mixWhite(c, k) return c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k end

T.test("a profile from the last release keeps the flat block and makes nothing new", function()
    local Check, data = require("release_check"), require("release_data")
    local DUI = Check.Load(data.saved)
    T.eq(DUI:Get("UnitFrames", "colors.healStyle"), "flat")
    for _, f in ipairs({ DaylightUIFrame_player, DaylightUIFrame_target }) do
        T.eq(f.healStyle, "flat")
        T.isnil(f.healLook, "nothing made")
        T.near(alphaOf(f.heals), 0.82, 1e-6, "the block as solid as before")
        T.near(alphaOf(f.heals.wedge), 0.82, 1e-6)
    end
end)

T.test("picking a look in the options repaints every frame and tile", function()
    local DUI, ns = stub.Load({ module = true })
    stub.HealCalc()
    local b = CreateFrame("Button", "DaylightUIRaidHeaderUnitButton1", ns.Raid.header)
    b:SetAttribute("unit", "raid3")
    stub.units.raid3 = unit(55, 22)
    stub.units.player = unit(46, 24)
    ns.Raid.header.initialConfigFunction(ns.Raid.header, b:GetName())
    local frames = { DaylightUIFrame_player, DaylightUIFrame_target, b }
    T.isnil(b.healLook, "flat: nothing made on a tile")
    DUI:Set("UnitFrames", "colors.healStyle", "glow"); stub.RunTimers()
    for _, f in ipairs(frames) do
        T.eq(f.healStyle, "glow")
        T.truthy(f.healLook.fit:IsShown(), "the fade shows")
        T.eq(alphaOf(f.heals), 0, "the block is gone")
    end
    T.eq(DaylightUIFrame_player.healLook.fit.__value, 24, "the heal already on its way is drawn at once")
    DUI:Set("UnitFrames", "colors.healStyle", "flow"); stub.RunTimers()
    for _, f in ipairs(frames) do
        T.eq(f.healStyle, "flow")
        T.falsy(f.healLook.fit:IsShown(), "the fade is put away")
        T.truthy(f.healLook.arrows:IsShown())
        T.near(alphaOf(f.heals), 0.3, 1e-6)
    end
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("switching back to flat hides every new piece and stops the drift", function()
    local DUI = stub.Load({ module = true })
    local f = DaylightUIFrame_player
    DUI:Set("UnitFrames", "colors.healStyle", "flow"); stub.RunTimers()
    local k = f.healLook
    T.truthy(k.arrows.drift:IsPlaying())
    DUI:Set("UnitFrames", "colors.healStyle", "glow"); stub.RunTimers()
    T.falsy(k.arrows:IsShown()); T.falsy(k.arrows.drift:IsPlaying(), "no drift under the fade")
    DUI:Set("UnitFrames", "colors.healStyle", "flat"); stub.RunTimers()
    for _, piece in ipairs({ k.fit, k.fit.wedge, k.fitOther, k.fitOther.wedge, k.lineGate, k.glowGate, k.spill, k.arrows, k.arrowsOther }) do
        T.falsy(piece:IsShown())
    end
    T.near(alphaOf(f.heals), 0.82, 1e-6, "the block is back")
    T.near(alphaOf(f.heals.wedge), 0.82, 1e-6)
    -- Heals switched off on the frame: no look either.
    DUI:Set("UnitFrames", "colors.healStyle", "glow"); stub.RunTimers()
    DUI:Set("UnitFrames", "player.predictHeals", false); stub.RunTimers()
    T.falsy(k.fit:IsShown()); T.falsy(k.lineGate:IsShown()); T.falsy(k.glowGate:IsShown())
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("glow tip: a heal fades in and ends in a lit line, amounts secret", function()
    local f, ns = make(PLAYER, PCFG, { healStyle = "glow" })
    local HL, hc = ns.HealLook, ns.UF.PREDICTION.heals.color
    stub.HealCalc()
    stub.units.player = unit(46, 24)
    stub.EnterCombat()
    ns.UF.UpdatePrediction(f)
    local k = f.healLook
    T.truthy(issecretvalue(k.fit.__value), "the secret amount goes straight in")
    T.eq(stub.Plain(k.fit.__value), 24); T.eq(stub.Plain(k.fit.__max), 100)
    T.eq(alphaOf(f.heals), 0, "no block")
    T.eq(alphaOf(f.heals.wedge), 0)
    T.near(alphaOf(k.fit.wedge), HL.GLOW.from, 1e-6, "the wedge as faint as the fade's start")
    -- The fade: laid over the fill, clear at the health, full at the heal's end.
    T.truthy(hangsOff(k.fit.fade, fillOf(k.fit)))
    local g = k.fit.fade.__gradient
    T.eq(g[1], "HORIZONTAL")
    T.near(g[2].a, 0.12, 1e-6); T.near(g[3].a, 0.9, 1e-6)
    T.near(g[2].r, hc[1], 1e-6); T.near(g[3].g, hc[2], 1e-6)
    -- The fade sits where the block sat.
    local p, rel, rp = k.fit:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, fillOf(f.health)); T.eq(rp, "TOPRIGHT")
    -- The line and its glow: in gates any amount fills and none empties.
    for _, gate in ipairs({ k.lineGate, k.glowGate }) do
        T.eq(gate.__min, 0); T.eq(gate.__max, 1)
        T.eq(stub.Plain(gate.__value), 24)
        T.eq(alphaOf(gate), 0, "the gate itself draws nothing")
        T.truthy(gate:IsShown())
    end
    T.truthy(hangsOff(k.line, fillOf(k.lineGate)), "no heal leaves the line no width")
    T.truthy(hangsOff(k.glow, fillOf(k.glowGate)))
    T.eq(k.line:GetNumPoints(), 2); T.eq(k.glow:GetNumPoints(), 2)
    T.near(k.lineGate:GetWidth(), 2); T.near(k.glowGate:GetWidth(), 16)
    local _, grel, grp, gx = k.lineGate:GetPoint(1)
    T.eq(grel, fillOf(k.fit)); T.eq(grp, "TOPRIGHT"); T.near(gx, 0, 1e-6, "the line ends where the heal ends")
    _, grel, grp, gx = k.glowGate:GetPoint(1)
    T.eq(grel, fillOf(k.fit)); T.near(gx, 5, 1e-6, "the glow reaches 5 past it")
    T.truthy(k.glow.__texture:find("heal%-tip"))
    -- Leaned like the fill's angled end.
    local _, cut = DaylightUI.Style.GetFillAngle(f.health)
    T.truthy(cut and cut > 0)
    for _, t in ipairs({ k.line, k.glow }) do
        T.near(t.__vertexOffsets[2][1], -cut); T.near(t.__vertexOffsets[4][1], -cut)
        T.near(t.__vertexOffsets[1][1], 0)
    end
    -- Not an overheal: the client's flag picks the green.
    local pick = k.line.__vertexFromBoolean
    T.truthy(issecretvalue(pick[1])); T.eq(stub.Plain(pick[1]), false)
    local r, gg, b = mixWhite(hc, 0.78)
    T.near(pick[3].r, r, 1e-6); T.near(pick[3].g, gg, 1e-6); T.near(pick[3].b, b, 1e-6)
    T.eq(stub.Plain(k.spillGate.__alphaFromBoolean[1]), false, "no spill")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("glow tip: an overheal turns the line and the spill gold from the client's flag alone", function()
    local f, ns = make(SQUARE, SCFG, { healStyle = "glow" })
    local HL, warn = ns.HealLook, DaylightUI.Style.INK.WARN
    local hc = stub.HealCalc()
    local fills = 0
    local fill = _G.UnitGetDetailedHealPrediction
    _G.UnitGetDetailedHealPrediction = function(...) fills = fills + 1; return fill(...) end
    stub.units.focus = unit(84, 40)
    stub.EnterCombat()
    ns.UF.UpdatePrediction(f)
    local k = f.healLook
    T.eq(#hc.made, 2, "a calculator of its own for where full health is")
    T.eq(fills, 2)
    T.eq(stub.Plain(k.fit.__value), 16, "the fade stops at full health")
    T.eq(stub.Plain(f.heals.__value), 40, "the heal's whole reach still places the spill and the shield")
    local pick = k.line.__vertexFromBoolean
    T.truthy(issecretvalue(pick[1]), "the flag is never read")
    T.eq(stub.Plain(pick[1]), true)
    T.near(pick[2].r, warn[1] + (1 - warn[1]) * HL.GLOW.goldWhite, 1e-6, "a pale gold line")
    pick = k.glow.__vertexFromBoolean
    T.eq(stub.Plain(pick[1]), true)
    T.near(pick[2].r, warn[1], 1e-6); T.near(pick[2].g, warn[2], 1e-6); T.near(pick[2].a, HL.GLOW.tipAlpha, 1e-6)
    -- The spill: from the health bar's end to the heal's end, gold fading out.
    T.truthy(issecretvalue(k.spillGate.__alphaFromBoolean[1]))
    T.eq(stub.Plain(k.spillGate.__alphaFromBoolean[1]), true)
    T.truthy(k.spill:IsShown())
    local p, rel, rp = k.spill:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, f.health); T.eq(rp, "TOPRIGHT")
    p, rel, rp = k.spill:GetPoint(2)
    T.eq(p, "BOTTOMRIGHT"); T.eq(rel, fillOf(f.heals)); T.eq(rp, "BOTTOMRIGHT")
    local g = k.spill.__gradient
    T.near(g[2].a, 0.95, 1e-6); T.near(g[3].a, 0.15, 1e-6); T.near(g[2].r, warn[1], 1e-6)
    -- Overheal switched off: nothing past full health, nothing gold, one read.
    ns.UF.colors.overheal = false
    ns.UF.LayoutPrediction(f)
    fills = 0
    ns.UF.UpdatePrediction(f)
    T.eq(fills, 1, "no second read")
    T.eq(stub.Plain(k.fit.__value), 16)
    T.falsy(k.spill:IsShown())
    T.isnil(k.line.__vertexFromBoolean, "the line keeps the heal's color")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("glow tip without the client's calculator: the whole heal, no gold", function()
    local f, ns = make(SQUARE, SCFG, { healStyle = "glow" })
    stub.units.focus = unit(84, 40)
    ns.UF.UpdatePrediction(f)
    local k = f.healLook
    T.eq(stub.Plain(k.fit.__value), 40)
    T.eq(stub.Plain(k.lineGate.__value), 40)
    T.falsy(k.spill:IsShown())
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("both looks follow the fill: leftward, flipped end, upward", function()
    -- The target fills leftward, its inner end flipped.
    local f, ns = make(TARGET, { width = 220, height = 50, powerHeight = 13, showName = true, slant = true, slantUnder = true },
        { healStyle = "glow" })
    local HL = ns.HealLook
    local k = f.healLook
    local edge, cut, under = DaylightUI.Style.GetFillAngle(f.health)
    T.eq(edge, "left"); T.eq(under, true)
    local g = k.fit.fade.__gradient
    T.near(g[2].a, 0.9, 1e-6, "the heal's end is on the left"); T.near(g[3].a, 0.12, 1e-6)
    local p, rel, rp, x = k.glowGate:GetPoint(1)
    T.eq(rp, "TOPLEFT"); T.near(x, -5, 1e-6)
    T.eq(k.lineGate.__reverse, true)
    T.near(k.line.__vertexOffsets[1][1], cut, 1e-6, "a flipped end: the top corners trail"); T.near(k.line.__vertexOffsets[2][1], 0)
    ns.UF.colors.healStyle = "flow"
    ns.UF.LayoutPrediction(f)
    T.truthy(k.arrows.__texture:find("heal%-flow%-l%.png"), "arrows pointing left")
    T.eq(k.arrows.drift, k.arrows.left)
    local u = k.arrows.drift:GetAnimations():GetOffset()
    T.eq(u, 1, "drifting left")
    -- A tile filling upward.
    local t, tns = make(SQUARE, SCFG, { healStyle = "glow" })
    t.health:SetOrientation("VERTICAL")
    tns.UF.LayoutPrediction(t)
    k = t.healLook
    g = k.fit.fade.__gradient
    T.eq(g[1], "VERTICAL"); T.near(g[2].a, 0.12, 1e-6); T.near(g[3].a, 0.9, 1e-6)
    T.eq(k.fit:GetOrientation(), "VERTICAL")
    p, rel, rp = k.lineGate:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, fillOf(k.fit)); T.eq(rp, "TOPLEFT", "the line ends where the heal ends")
    T.near(k.lineGate:GetHeight(), 2)
    p, rel, rp = k.spill:GetPoint(1)
    T.eq(p, "BOTTOMLEFT"); T.eq(rel, t.health); T.eq(rp, "TOPLEFT")
    tns.UF.colors.healStyle = "flow"
    tns.UF.LayoutPrediction(t)
    T.truthy(k.arrows.__texture:find("heal%-flow%-up%.png"), "arrows pointing up")
    T.eq(k.arrows.drift, k.arrows.rise)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("your heals apart: two stretches, one landing line", function()
    local own, all = { 1, 0.2, 0.2 }, { 0.2, 0.4, 1 }
    local f, ns = make(SQUARE, SCFG, { healStyle = "glow", ownHealPaint = "custom", ownHealColor = own, healColor = all })
    stub.HealCalc()
    stub.units.focus = unit(40, 24, 10)
    ns.UF.UpdatePrediction(f)
    local k = f.healLook
    T.eq(k.fit.__value, 10, "yours first"); T.eq(k.fitOther.__value, 14, "then everyone else's")
    T.truthy(k.fitOther:IsShown())
    local _, rel = k.fitOther:GetPoint(1)
    T.eq(rel, fillOf(k.fit))
    T.near(k.fit.fade.__gradient[3].r, own[1], 1e-6); T.near(k.fitOther.fade.__gradient[3].b, all[3], 1e-6)
    _, rel = k.lineGate:GetPoint(1)
    T.eq(rel, fillOf(k.fitOther), "one line, at the end of the whole heal")
    T.eq(k.lineGate.__value, 24, "lit by either")
    -- Yours alone would overheal: everyone else's has no room left.
    stub.units.focus = unit(95, 24, 10)
    ns.UF.UpdatePrediction(f)
    T.eq(k.fit.__value, 5); T.eq(k.fitOther.__value, 0)
    ns.UF.colors.healStyle = "flow"
    ns.UF.LayoutPrediction(f)
    ns.UF.UpdatePrediction(f)
    T.truthy(k.arrowsOther:IsShown())
    T.truthy(hangsOff(k.arrowsOther, fillOf(f.healsOther)))
    T.near(select(1, k.arrows:GetVertexColor()), own[1], 1e-6)
    _, rel = k.lineGate:GetPoint(1)
    T.eq(rel, fillOf(f.healsOther))
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("a raid tile: one read of each calculator a frame, however many heal events", function()
    local DUI, ns = stub.Load({ module = true })
    stub.HealCalc()
    DUI:Set("UnitFrames", "colors.healStyle", "glow"); stub.RunTimers()
    local b = CreateFrame("Button", "DaylightUIRaidHeaderUnitButton1", ns.Raid.header)
    b:SetAttribute("unit", "raid3")
    stub.units.raid3 = unit(55, 22)
    ns.Raid.header.initialConfigFunction(ns.Raid.header, b:GetName())
    stub.RunTimers()
    local fills = 0
    local fill = _G.UnitGetDetailedHealPrediction
    _G.UnitGetDetailedHealPrediction = function(u, ...) if u == "raid3" then fills = fills + 1 end; return fill(u, ...) end
    stub.EnterCombat()
    for _ = 1, 8 do stub.FireEvent("UNIT_HEAL_PREDICTION", "raid3") end
    stub.RunTimers()
    T.eq(fills, 2, "eight events, one read each of the heal and of where full health is")
    T.eq(stub.Plain(b.healLook.fit.__value), 22)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("flow: arrows drift toward where the health will land", function()
    local f, ns = make(PLAYER, PCFG, { healStyle = "flow" })
    local HL, hc = ns.HealLook, ns.UF.PREDICTION.heals.color
    stub.HealCalc()
    stub.units.player = unit(46, 24)
    stub.EnterCombat()
    ns.UF.UpdatePrediction(f)
    local k = f.healLook
    T.near(alphaOf(f.heals), 0.3, 1e-6, "a dim stretch"); T.near(alphaOf(f.heals.wedge), 0.3, 1e-6)
    local a = k.arrows
    T.truthy(hangsOff(a, fillOf(f.heals)), "laid over the heal")
    T.truthy(a.__texture:find("heal%-flow%.png")); T.eq(a.__wrap, "REPEAT")
    T.truthy(a:GetHorizTile(), "repeated, never stretched with the heal")
    local r, g, b, alpha = a:GetVertexColor()
    T.near(r, hc[1], 1e-6); T.near(alpha, 0.9, 1e-6)
    T.eq(a.drift, a.right); T.truthy(a.drift:IsPlaying())
    local anim = a.drift:GetAnimations()
    T.near(anim:GetDuration(), 64 / 16.7, 1e-6, "one tile every 3.8 s")
    T.eq((anim:GetOffset()), -1, "toward the right")
    T.falsy(a.left:IsPlaying())
    -- The landing line: 1 px, lit by any heal.
    T.near(k.lineGate:GetWidth(), 1)
    T.eq(stub.Plain(k.lineGate.__value), 24)
    local _, rel, rp, x = k.lineGate:GetPoint(1)
    T.eq(rel, fillOf(f.heals)); T.eq(rp, "TOPRIGHT"); T.near(x, 0, 1e-6)
    T.near(select(4, k.line:GetVertexColor()), 0.9, 1e-6)
    T.falsy(k.glowGate:IsShown(), "no glow"); T.falsy(k.fit:IsShown()); T.falsy(k.spill:IsShown())
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("flow: stands still with motion off and starts again on show", function()
    local DUI = stub.Load({ module = true })
    DUI:Set("UnitFrames", "colors.healStyle", "flow"); stub.RunTimers()
    local f = DaylightUIFrame_player
    local a = f.healLook.arrows
    T.truthy(a.drift:IsPlaying())
    DUI:Set("general", "motion", false); stub.RunTimers()
    T.falsy(a.drift:IsPlaying(), "motion off: the arrows stand still")
    T.truthy(a:IsShown(), "and still show")
    DUI:Set("general", "motion", true); stub.RunTimers()
    T.truthy(a.drift:IsPlaying())
    -- The client stops a hidden frame's animations.
    f:Hide(); a.drift:Stop()
    f:Show()
    T.truthy(a.drift:IsPlaying(), "shown again: drifting again")
    -- One started behind a loading screen can sit still while "playing".
    local plays = 0
    local play = a.drift.Play
    a.drift.Play = function(...) plays = plays + 1; return play(...) end
    stub.FireEvent("LOADING_SCREEN_DISABLED")
    T.eq(plays, 1, "started over once the screen is gone")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("test mode shows the picked look, an overheal in gold", function()
    local f, ns = make(SQUARE, SCFG, { healStyle = "glow" })
    f.test = { name = "Sample", class = "PRIEST", health = 90, heals = 30 }
    ns.UF.ShowSample(f)
    local k = f.healLook
    T.eq(k.fit.__value, 10, "the fade stops at full health")
    T.eq(k.lineGate.__value, 30)
    T.eq(k.spillGate:GetAlpha(), 1, "the spill shows")
    local warn = DaylightUI.Style.INK.WARN
    T.near(select(1, k.glow:GetVertexColor()), warn[1], 1e-6)
    f.test.health, f.test.heals = 50, 12
    ns.UF.ShowSample(f)
    T.eq(k.fit.__value, 12); T.eq(k.spillGate:GetAlpha(), 0)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- The mask holding a texture inside the health bar, or nil: its corners hang off
-- the health bar and nothing shows past it.
local function endMask(f, tex)
    for i = 1, tex:GetNumMaskTextures() do
        local m = tex:GetMaskTexture(i)
        if m:GetNumPoints() == 2 and hangsOff(m, f.health) then return m end
    end
end

-- How far past the health bar's right end the mask lets a texture show.
local function reachOf(m) return (select(4, m:GetPoint(2))) end

T.test("glow tip on a square end: the fade and its line stop at the health bar's end while the health still glides", function()
    -- The health glides down after a hit while the heal takes its new size at
    -- once, so only something pinned to the health bar can stop it there.
    local f, ns = make(SQUARE, SCFG, { healStyle = "glow" })
    local k, pad = f.healLook, ns.UF.END_PAD
    for what, tex in pairs({ fade = k.fit.fade, others = k.fitOther.fade, line = k.line }) do
        local m = endMask(f, tex)
        T.truthy(m, what .. ": held to the health bar")
        T.near(reachOf(m), pad, 1e-6, what)
        T.truthy(tex:GetNumMaskTextures() <= 3, what)
    end
    T.near(reachOf(endMask(f, k.glow)), pad + ns.HealLook.GLOW.ahead, 1e-6, "the soft glow keeps its reach")
    T.isnil(endMask(f, k.spill), "an overheal still runs past the end")
    T.isnil(endMask(f, fillOf(f.absorbs)), "a shield is never cut")
    -- The other looks draw as they always did.
    for _, style in ipairs({ "flat", "flow" }) do
        ns.UF.colors.healStyle = style
        ns.UF.LayoutPrediction(f)
        for what, tex in pairs({ heal = fillOf(f.heals), shield = fillOf(f.absorbs), line = k.line, fade = k.fit.fade }) do
            T.isnil(endMask(f, tex), style .. ": " .. what .. " not masked")
        end
    end
    -- Filling upward, the top is the end.
    ns.UF.colors.healStyle = "glow"
    f.health:SetOrientation("VERTICAL")
    ns.UF.LayoutPrediction(f)
    local _, _, _, x, y = endMask(f, k.glow):GetPoint(1)
    T.near(x, -pad, 1e-6); T.near(y, pad + ns.HealLook.GLOW.ahead, 1e-6)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("an end turned from square to angled and back never asks for a fourth mask", function()
    local f, ns = make(PLAYER, { width = 220, height = 50, powerHeight = 13, showName = true, slant = false }, { healStyle = "glow", overheal = false })
    local k, text = f.healLook, ns.DEFAULTS.playerText
    T.truthy(endMask(f, k.fit.fade), "square: held")
    ns.UF.Layout(f, { width = 220, height = 50, powerHeight = 13, showName = true, slant = true, slantOuter = true }, text)
    T.isnil(endMask(f, k.fit.fade), "angled: the end's own cut does it")
    for _, tex in ipairs({ k.fit.fade, k.line, k.glow, k.spill, fillOf(f.heals), fillOf(f.absorbs) }) do
        T.truthy(tex:GetNumMaskTextures() <= 3)
    end
    ns.UF.Layout(f, { width = 220, height = 50, powerHeight = 13, showName = true, slant = false }, text)
    T.truthy(endMask(f, k.fit.fade), "square again: held again")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("glow tip: a heal that fits shows no gold, though a gradient ignores its own alpha", function()
    local f, ns = make(SQUARE, SCFG, { healStyle = "glow" })
    stub.HealCalc()
    local k = f.healLook
    -- A player's picture: the line green (the flag said it fits), the gold still there.
    k.spill.SetAlpha = function() end
    k.spill.SetAlphaFromBoolean = function() end
    local function seen() return k.spill:IsShown() and stub.Plain(k.spill:GetParent():GetAlpha()) or 0 end
    stub.units.focus = unit(60, 32)
    stub.EnterCombat()
    ns.UF.UpdatePrediction(f)
    T.eq(seen(), 0, "fits: no gold")
    stub.units.focus = unit(90, 32)
    ns.UF.UpdatePrediction(f)
    T.eq(seen(), 1, "overheals: gold")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)
