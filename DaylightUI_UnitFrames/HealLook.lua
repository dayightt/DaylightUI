-- The looks an incoming heal can wear instead of the flat block (Look > Heals
-- and shields > Incoming heal look).
--   Glow tip: the heal fades in from the health and ends in a lit line with a
--             soft glow. A heal bigger than the health missing turns the line
--             gold, and what runs past the end fades out in gold.
--   Flow:     a dim stretch with arrows drifting toward where the health will
--             land.
-- Heal amounts and the overheal flag can be secret, so nothing here reads
-- them. Amounts go to bars, the flag to the color and alpha setters that take
-- one. Nothing is made on a frame until a look is picked.

local _, ns = ...
local DUI = DaylightUI
local Style, BarFx = DUI.Style, DUI.BarFx
local UF = ns.UF

local HL = {}
ns.HealLook = HL

local WHITE = "Interface\\Buttons\\WHITE8x8"
HL.TIP = DUI.MEDIA .. "heal-tip.png"
HL.ARROWS = {
    right = DUI.MEDIA .. "heal-flow.png",
    left = DUI.MEDIA .. "heal-flow-l.png",
    up = DUI.MEDIA .. "heal-flow-up.png",
}
HL.STYLES = { flat = true, glow = true, flow = true }
HL.GLOW = {
    from = 0.12, to = 0.9,      -- the fade, from the health's edge to the heal's end
    line = 2, white = 0.78,     -- the landing line, the heal's color lifted toward white
    tipW = 16, ahead = 5,       -- the glow behind the line, and how far it reaches past it
    tipAlpha = 0.9,
    goldWhite = 0.65,           -- an overheal's line, the warning gold lifted toward white
    spillFrom = 0.95, spillTo = 0.15,
}
HL.FLOW = {
    base = 0.3, arrows = 0.9,
    tile = 64, speed = 16.7,    -- one arrow tile is 64 px, drifting 16.7 px a second
    line = 1, lineAlpha = 0.9,
}

-- How solid the heal's own block is under a look: gone under the fade, dim
-- under the arrows.
function HL.BlockAlpha(style, alpha)
    if style == "glow" then return 0 end
    if style == "flow" then return HL.FLOW.base end
    return alpha
end

local function lift(c, k) return c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k end

-- ---- The pieces ----

-- A bar that is full with any heal and empty with none. What it carries is
-- anchored to both ends of its fill, so with no heal it has no width. That is
-- the only way to show something "while a heal is on its way" without asking
-- how big the heal is.
local function gate(f)
    local g = CreateFrame("StatusBar", nil, f)
    g:SetStatusBarTexture(WHITE)
    g:SetStatusBarColor(1, 1, 1, 0)
    g:SetMinMaxValues(0, 1)
    g:SetValue(0)
    g:SetFrameLevel(f.health:GetFrameLevel() + 2)
    local t = g:CreateTexture(nil, "OVERLAY")
    local fill = g:GetStatusBarTexture()
    t:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
    if f.spec.slant then Style.Clip(f, t, "inner") end
    return g, t
end

-- A heal bar of its own for the fade: it stops at full health, where the
-- heal's own bar runs on past it.
local function fitBar(f)
    local s = UF.NewHealSegment(f)
    local t = s:CreateTexture(nil, "ARTWORK", nil, 1)
    t:SetTexture(WHITE)
    Style.FollowFill(s, t)
    Style.ClipLike(t, s:GetStatusBarTexture())
    s.fade = t
    return s
end

local function arrowsOn(bar)
    local t = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    -- Snapped to whole pixels, a slow drift moves in jumps.
    t:SetSnapToPixelGrid(false)
    t:SetTexelSnappingBias(0)
    Style.FollowFill(bar, t)
    Style.ClipLike(t, bar:GetStatusBarTexture())
    -- The client scrolls the tile. It makes these only from the core's XML.
    t.right = t:CreateAnimationGroup(nil, "DaylightUIBarFxDriftRight")
    t.left = t:CreateAnimationGroup(nil, "DaylightUIBarFxDriftLeft")
    t.rise = t:CreateAnimationGroup(nil, "DaylightUIBarFxRise")
    t.drift = t.right
    return t
end

local worn = setmetatable({}, { __mode = "k" })   -- frames whose arrows drift

local function still(t)
    t.right:Stop(); t.left:Stop(); t.rise:Stop()
end

-- Starts a frame's arrows over, or stops them with motion off.
local function drive(k)
    local on = k.style == "flow" and DUI.Motion.On()
    for _, t in ipairs(k.arrowList) do
        still(t)
        if on and t:IsShown() then t.drift:Play() end
    end
end

local function build(f)
    local k = { chain = {}, both = {} }
    k.fit, k.fitOther = fitBar(f), fitBar(f)
    k.chain[1] = k.fit
    k.both[1], k.both[2] = k.fit, k.fitOther
    -- On a frame of its own, which the overheal flag shows and hides: a
    -- texture painted as a gradient keeps its colors' own alpha, so the gold
    -- stayed on for a heal that fits.
    k.spillGate = CreateFrame("Frame", nil, k.fit)
    k.spillGate:SetAllPoints(f.health)
    k.spillGate:SetFrameLevel(k.fit:GetFrameLevel())
    k.spill = k.spillGate:CreateTexture(nil, "ARTWORK", nil, 2)
    k.spill:SetTexture(WHITE)
    if f.spec.slant then Style.Clip(f, k.spill, "inner") end
    k.lineGate, k.line = gate(f)
    k.line:SetTexture(WHITE)
    k.glowGate, k.glow = gate(f)
    k.glow:SetTexture(HL.TIP, "CLAMP", "CLAMP")
    k.glowGate:SetFrameLevel(k.lineGate:GetFrameLevel())
    k.glow:SetDrawLayer("OVERLAY", 0)
    k.line:SetDrawLayer("OVERLAY", 1)
    k.arrows, k.arrowsOther = arrowsOn(f.heals), arrowsOn(f.healsOther)
    k.arrowList = { k.arrows, k.arrowsOther }
    -- The client stops a hidden frame's animations.
    f.heals:HookScript("OnShow", function() if k.style == "flow" then drive(k) end end)
    -- The heal's own bar put away by itself (a sample without heals): the look
    -- goes with it until the next layout. Its frame hiding doesn't count.
    f.heals:HookScript("OnHide", function() if not f.heals:IsShown() then HL.Away(f) end end)
    f.healLook = k
    return k
end

local function hideGlow(k)
    k.fit:Hide(); k.fit.wedge:Hide()
    k.fitOther:Hide(); k.fitOther.wedge:Hide()
    k.glowGate:Hide()
    k.spill:Hide()
end

local function hideFlow(k)
    for _, t in ipairs(k.arrowList) do
        still(t)
        t:Hide()
    end
end

-- ---- Laying a look out ----

-- A gate at the end of a bar's fill: width along the fill, reaching ahead
-- past the end.
local function placeGate(g, last, width, ahead, growLeft, vertical)
    local fill = last:GetStatusBarTexture()
    g:ClearAllPoints()
    if vertical then
        g:SetOrientation("VERTICAL")
        g:SetReverseFill(false)
        g:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, ahead)
        g:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, ahead)
        g:SetHeight(width)
    else
        local lead, dir = growLeft and "LEFT" or "RIGHT", growLeft and -1 or 1
        g:SetOrientation("HORIZONTAL")
        g:SetReverseFill(growLeft)
        g:SetPoint("TOP" .. lead, fill, "TOP" .. lead, dir * ahead, 0)
        g:SetPoint("BOTTOM" .. lead, fill, "BOTTOM" .. lead, dir * ahead, 0)
        g:SetWidth(width)
    end
    g:Show()
end

-- A gradient running the way the heal grows: a at its start, b at its end.
local function ramp(t, c, a, b, growLeft, vertical)
    local from, to = CreateColor(c[1], c[2], c[3], a), CreateColor(c[1], c[2], c[3], b)
    if vertical then
        t:SetGradient("VERTICAL", from, to)
    elseif growLeft then
        t:SetGradient("HORIZONTAL", to, from)
    else
        t:SetGradient("HORIZONTAL", from, to)
    end
end

-- The line and glow in the heal's color, and no spill: how the tip looks
-- until the client says whether the heal overheals.
local function plainTip(k)
    local l, g = k.cLine, k.cGlow
    k.line:SetVertexColor(l.r, l.g, l.b, l.a)
    k.glow:SetVertexColor(g.r, g.g, g.b, g.a)
    k.spill:Hide()
    k.gold = nil
end

-- over: the client's "bigger than the health missing" flag (maybe secret), a
-- plain boolean for a sample, or nil when it can't be known.
local function paintTip(k, over)
    if type(over) == "nil" then
        if k.gold then plainTip(k) end
        return
    end
    k.gold = true
    k.line:SetVertexColorFromBoolean(over, k.cGoldLine, k.cLine)
    k.glow:SetVertexColorFromBoolean(over, k.cGoldGlow, k.cGlow)
    k.spill:Show()
    k.spillGate:SetAlphaFromBoolean(over, 1, 0)
end

local function fitPaint(s, c)
    local G = HL.GLOW
    s:SetStatusBarColor(c[1], c[2], c[3], 0)
    s.wedge:SetStatusBarColor(c[1], c[2], c[3], G.from)
end

local function layGlow(f, k, growLeft, cut, under, vertical)
    local G = HL.GLOW
    hideFlow(k)
    local split = f.splitHeals == true
    local list = split and k.both or k.chain
    if vertical then UF.LayChainUp(f, list) else UF.LayChain(f, list) end
    k.fit:Show()
    k.fitOther:SetShown(split)
    k.fit.wedge:SetShown(cut > 0 and not vertical)
    k.fitOther.wedge:SetShown(cut > 0 and not vertical and split)
    if not split then k.fitOther.wedge:Hide() end
    local heal = f.healPaint
    local first = split and f.ownHealPaint or heal
    fitPaint(k.fit, first)
    fitPaint(k.fitOther, heal)
    ramp(k.fit.fade, first, G.from, G.to, growLeft, vertical)
    ramp(k.fitOther.fade, heal, G.from, G.to, growLeft, vertical)

    -- The line where the health will land, and the glow behind it.
    local last = list[#list]
    local lead = growLeft and "LEFT" or "RIGHT"
    placeGate(k.lineGate, last, G.line, 0, growLeft, vertical)
    placeGate(k.glowGate, last, G.tipW, G.ahead, growLeft, vertical)
    BarFx.Lean(k.line, lead, vertical and 0 or cut, under == true)
    BarFx.Lean(k.glow, lead, vertical and 0 or cut, under == true)
    -- Here the line sits at full health at most, so both ends cut it again
    -- (Flow lets it out past the frame).
    if f.spec.slant then Style.Clip(f, k.line, "inner"); Style.LayoutSlant(f) end
    -- The glow's image fades across; on a fill growing upward it is turned.
    if vertical then k.glow:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1) else k.glow:SetTexCoord(0, 0, 0, 1, 1, 0, 1, 1) end
    local r, g, b = lift(heal, G.white)
    k.cLine = CreateColor(r, g, b, 1)
    k.cGlow = CreateColor(heal[1], heal[2], heal[3], G.tipAlpha)
    local gold = Style.INK.WARN
    r, g, b = lift(gold, G.goldWhite)
    k.cGoldLine = CreateColor(r, g, b, 1)
    k.cGoldGlow = CreateColor(gold[1], gold[2], gold[3], G.tipAlpha)

    -- What runs past full health: from the health bar's end to the end of the
    -- heal's own bar, fading out. On an angled end the fade before it stops at
    -- the frame's cut, a little short of the bar's end, so it starts there.
    local gap = UF.EndGap(f, growLeft and "left" or "right")
    local reach = (split and f.healsOther or f.heals):GetStatusBarTexture()
    k.spill:ClearAllPoints()
    if vertical then
        k.spill:SetPoint("BOTTOMLEFT", f.health, "TOPLEFT", 0, 0)
        k.spill:SetPoint("TOPRIGHT", reach, "TOPRIGHT", 0, 0)
    elseif growLeft then
        k.spill:SetPoint("TOPRIGHT", f.health, "TOPLEFT", gap, 0)
        k.spill:SetPoint("BOTTOMLEFT", reach, "BOTTOMLEFT", 0, 0)
    else
        k.spill:SetPoint("TOPLEFT", f.health, "TOPRIGHT", -gap, 0)
        k.spill:SetPoint("BOTTOMRIGHT", reach, "BOTTOMRIGHT", 0, 0)
    end
    ramp(k.spill, gold, G.spillFrom, G.spillTo, growLeft, vertical)
    -- Out past the frame it starts along the frame's angled end and ends at the
    -- heal's, so it leans at both.
    BarFx.Lean(k.spill, lead, vertical and 0 or cut, under == true)
    if not vertical then UF.ClipOverheal(f, k.spill, growLeft) end
    -- The fade and its line stop at full health, on a square end too.
    UF.HoldEnd(f, k.fit.fade)
    UF.HoldEnd(f, k.fitOther.fade)
    UF.HoldEnd(f, k.line)
    UF.HoldEnd(f, k.glow, G.ahead)
    plainTip(k)
end

local function layArrows(t, c, growLeft, vertical, shown)
    local F = HL.FLOW
    local file = vertical and HL.ARROWS.up or growLeft and HL.ARROWS.left or HL.ARROWS.right
    if t.file ~= file then
        t.file = file
        t:SetTexture(file, "REPEAT", "REPEAT")
    end
    -- Repeated at the tile's own size along the fill, stretched across it.
    t:SetHorizTile(not vertical)
    t:SetVertTile(vertical)
    t:SetVertexColor(c[1], c[2], c[3], F.arrows)
    t.drift = vertical and t.rise or growLeft and t.left or t.right
    t.drift:GetAnimations():SetDuration(F.tile / F.speed)
    t:SetShown(shown)
end

local function layFlow(f, k, growLeft, cut, under, vertical)
    local F, G = HL.FLOW, HL.GLOW
    hideGlow(k)
    local split = f.splitHeals == true
    local heal = f.healPaint
    layArrows(k.arrows, split and f.ownHealPaint or heal, growLeft, vertical, true)
    layArrows(k.arrowsOther, heal, growLeft, vertical, split)
    placeGate(k.lineGate, split and f.healsOther or f.heals, F.line, 0, growLeft, vertical)
    BarFx.Lean(k.line, growLeft and "LEFT" or "RIGHT", vertical and 0 or cut, under == true)
    -- The landing line rides the heal's end, out past the frame on an overheal.
    if not vertical then UF.ClipOverheal(f, k.line, growLeft) end
    local r, g, b = lift(heal, G.white)
    k.line:SetVertexColor(r, g, b, F.lineAlpha)
    k.gold = nil
end

function HL.Away(f)
    local k = f.healLook
    if not k then return end
    k.style = nil
    hideGlow(k); hideFlow(k)
    k.lineGate:Hide()
    worn[f] = nil
end

-- Dresses a frame's incoming heal in its look, or puts a look away. Runs at
-- the end of the heal bars' own layout.
function HL.Apply(f)
    local style = f.predictHeals and f.healStyle or "flat"
    local k = f.healLook
    if style == "flat" or not HL.STYLES[style] then return HL.Away(f) end
    k = k or build(f)
    local was = k.style
    k.style = style
    local vertical = f.health:GetOrientation() == "VERTICAL"
    local growLeft, cut, under = UF.FillLean(f)
    if style == "glow" then
        layGlow(f, k, growLeft, cut, under, vertical)
        worn[f] = nil
    else
        layFlow(f, k, growLeft, cut, under, vertical)
        worn[f] = true
    end
    -- The frame's angled end cuts the new pieces from this layout on.
    if f.spec.slant then Style.LayoutSlant(f) end
    drive(k)
    -- A look picked while a heal is on its way draws it at once.
    if was ~= style and not f.test and f.unitToken and UnitExists(f.unitToken) then
        DUI.SafeCall(UF.UpdatePrediction, f)
    end
end

-- The fade's bars are as long as the health bar, like the heal's own.
function HL.Size(f, w, h)
    local k = f.healLook
    if f.health:GetOrientation() == "VERTICAL" then
        k.fit:SetHeight(h); k.fitOther:SetHeight(h)
    else
        k.fit:SetWidth(w); k.fitOther:SetWidth(w)
    end
end

-- ---- Feeding a look ----

local function setFit(s, max, v)
    s:SetMinMaxValues(0, max)
    s:SetValue(v)
    s.wedge:SetValue(v)
end

local function setGlow(f, k, max, mine, others, whole, over)
    setFit(k.fit, max, mine)
    if f.splitHeals then setFit(k.fitOther, max, others) end
    k.lineGate:SetValue(whole)
    k.glowGate:SetValue(whole)
    paintTip(k, over)
end

-- The heal held to the health missing, and whether it is bigger than that,
-- from a calculator of the frame's own: the heal's own is set to run a
-- quarter bar past full health. Returns the whole, the healer's, the others'
-- and the flag, or nil when the client has no calculator.
local function fitOf(f, u)
    local calc = f.healFit
    if not calc then
        calc = CreateUnitHealPredictionCalculator()
        if not calc then return nil end
        local heal = Enum.UnitIncomingHealClampMode and Enum.UnitIncomingHealClampMode.MissingHealth
        if type(heal) == "number" and calc.SetIncomingHealClampMode then DUI.SafeCall(calc.SetIncomingHealClampMode, calc, heal) end
        if calc.SetIncomingHealOverflowPercent then DUI.SafeCall(calc.SetIncomingHealOverflowPercent, calc, 1) end
        f.healFit = calc
    end
    -- Heal absorbs eat into it the same way they do into the heal's own.
    local mode = f.healAbsorbMode
    if type(mode) == "number" and f.healFitMode ~= mode and calc.SetHealAbsorbMode then
        DUI.SafeCall(calc.SetHealAbsorbMode, calc, mode)
        f.healFitMode = mode
    end
    if not DUI.SafeCall(UnitGetDetailedHealPrediction, u, f.splitHeals and "player" or nil, calc) then return nil end
    return calc:GetIncomingHeals()
end

-- From the frame's prediction update, with the heal's own amounts: mine (the
-- whole heal unless your heals are apart), others, and the whole. hasCalc:
-- the client's calculator answered for them.
function HL.Feed(f, u, max, mine, others, whole, hasCalc)
    local k = f.healLook
    if k.style == "flow" then
        k.lineGate:SetValue(whole)
        return
    end
    local over
    if hasCalc and f.overhealOn ~= false then
        local all, own, rest, flag = fitOf(f, u)
        if type(all) ~= "nil" then
            whole, over = all, flag
            if not f.splitHeals then
                mine, others = all, 0
            elseif type(own) ~= "nil" and type(rest) ~= "nil" then
                mine, others = own, rest
            else
                mine, others = 0, all
            end
        end
    end
    setGlow(f, k, max, mine, others, whole, over)
end

-- A sample's heal, in plain numbers out of 100: missing health, your part of
-- the heal, the whole heal.
function HL.Sample(f, missing, mine, whole, max)
    local k = f.healLook
    if k.style == "flow" then
        k.lineGate:SetValue(whole)
        return
    end
    local fits = math.min(whole, math.max(missing, 0))
    local own = math.min(mine, fits)
    local over
    if f.overhealOn ~= false then over = whole > fits end
    setGlow(f, k, max or 100, own, fits - own, whole, over)
end

-- The look's own frames, for whatever moves or orders the health bar's parts.
function HL.Frames(f)
    local k = f.healLook
    if not k then return nil end
    return k.fit, k.fit.wedge, k.fitOther, k.fitOther.wedge, k.lineGate, k.glowGate
end

-- Its textures cut by the frame's angled end, for whatever moves that cut
-- (the fade and the arrows follow their bar's fill by themselves).
function HL.Clipped(f, add)
    local k = f.healLook
    add(k.fit:GetStatusBarTexture()); add(k.fit.wedge:GetStatusBarTexture())
    add(k.fitOther:GetStatusBarTexture()); add(k.fitOther.wedge:GetStatusBarTexture())
    add(k.spill); add(k.line); add(k.glow)
end

-- An animation started behind a loading screen can stay "playing" without
-- ever moving, and Play does nothing to one that thinks it's playing. Once the
-- screen is gone, each frame's arrows start over.
DUI.RegisterEvent("LOADING_SCREEN_DISABLED", function()
    for f in pairs(worn) do
        if f.healLook then drive(f.healLook) end
    end
end)
