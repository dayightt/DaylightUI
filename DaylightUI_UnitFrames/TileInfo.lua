-- Two more things a party or raid tile says about its member: how much of their
-- max health a boss has taken (retail), and that they're in another phase or
-- another instance group, so nothing you cast reaches them.

local _, ns = ...
local DUI = DaylightUI
local Motion = DUI.Motion
local Pixel, Style = DUI.Pixel, DUI.Style
local isSecret = DUI.IsSecret

local TI = {}
ns.TileInfo = TI

-- ---------------------------------------------------------------------
-- Lost max health
-- ---------------------------------------------------------------------
-- The unit's max health is already the smaller one, so a full bar would look like
-- any other. The bar's range is stretched instead: full health stops where the
-- lost part starts, and heals and shields keep their scale. A group member's max
-- health is never secret. If it were, the stripes still show over the bar's end.

TI.BASE = { 0.102, 0.063, 0.071 }
TI.LINE = { 0.890, 0.325, 0.302 }
TI.LINE_PX = 1.6
TI.LEAST = 0.015   -- the game's own frames draw nothing under this
TI.MOST = 0.9      -- something of the bar is always left

-- The share of unit's max health that's gone, 0 to TI.MOST.
function TI.Loss(unit)
    if not DUI.IS_RETAIL or type(unit) ~= "string" then return 0 end
    local v = GetUnitTotalModifiedMaxHealthPercent(unit)
    if isSecret(v) or type(v) ~= "number" or v < TI.LEAST then return 0 end
    return math.min(v, TI.MOST)
end

-- max stretched so the bar ends where f's lost part starts.
function TI.Range(f, max)
    local loss = f.lostNow
    if not loss or loss <= 0 or isSecret(max) or type(max) ~= "number" then return max end
    return max / (1 - loss)
end

-- How far f's bar ends short of its frame, in pixels, for what grows from that end.
function TI.Shift(f)
    if (f.lostNow or 0) <= 0 then return 0 end
    local along = f.health:GetOrientation() == "VERTICAL" and f.health:GetHeight() or f.health:GetWidth()
    return along * f.lostNow
end

-- Made for the first loss a tile shows: most never see one.
local function lostArt(f)
    local a = f.lostArt
    if a then return a end
    a = CreateFrame("Frame", nil, f)
    a:SetFrameLevel(f.health:GetFrameLevel() + 2)
    a:EnableMouse(false)
    -- An unseen bar as long as the lost part, so the art follows the bar's size.
    a.bar = CreateFrame("StatusBar", nil, a)
    a.bar:SetAllPoints(a)
    a.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
    a.bar:SetStatusBarColor(0, 0, 0, 0)
    a.bar:SetMinMaxValues(0, 1)
    a.line = a:CreateTexture(nil, "ARTWORK", nil, 0)
    a.base = a:CreateTexture(nil, "ARTWORK", nil, 1)
    a.stripes = a:CreateTexture(nil, "ARTWORK", nil, 2)
    a.stripes:SetTexture(DUI.MEDIA .. "exec-stripes.png", "REPEAT", "REPEAT")
    a.stripes:SetHorizTile(true)
    a.stripes:SetVertTile(true)
    a.list = { a.line, a.base, a.stripes }
    if f.spec.slant then
        for _, t in ipairs(a.list) do Style.Clip(f, t, "inner") end
    end
    f.lostArt = a
    return a
end

-- Paints and places the lost part at the end f's health grows toward. On an
-- angled bar it starts along the same lean as the health's own edge.
local function placeLost(f)
    local loss = f.lostNow or 0
    if loss <= 0 then
        if f.lostArt then f.lostArt:Hide() end
        return
    end
    local a, bar = lostArt(f), f.health
    local vertical = bar:GetOrientation() == "VERTICAL"
    local growLeft, cut, under = ns.UF.FillLean(f)
    cut = not vertical and cut or 0
    local line = f.lostLine and Pixel.Snap(f, TI.LINE_PX) or 0
    a:SetAllPoints(bar)
    DUI.Palette.Paint(a.line, "SetColorTexture", TI.LINE, 1)
    a.line:SetShown(line > 0)
    DUI.Palette.Paint(a.base, "SetColorTexture", TI.BASE, 1)
    local c = f.lostColor
    if c then a.stripes:SetVertexColor(c[1], c[2], c[3], f.lostStrength) end
    local far, near = growLeft and "LEFT" or "RIGHT", growLeft and "RIGHT" or "LEFT"
    a.bar:SetOrientation(vertical and "VERTICAL" or "HORIZONTAL")
    a.bar:SetReverseFill(vertical or not growLeft)
    a.bar:SetValue(loss)
    local fill = a.bar:GetStatusBarTexture()
    local out = growLeft and 1 or -1
    for _, t in ipairs(a.list) do
        local more = t == a.line and line or 0
        t:ClearAllPoints()
        if vertical then
            t:SetPoint("TOPLEFT", a, "TOPLEFT")
            t:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, -more)
        else
            t:SetPoint("TOP" .. far, a, "TOP" .. far)
            t:SetPoint("BOTTOM" .. near, fill, "BOTTOM" .. near, out * (cut + more), 0)
            if cut > 0 then
                t.lean = t.lean or a:CreateMaskTexture()
                t.lean:SetTexture(Style.SlantImage(true, growLeft and "left" or "right", under, cut, bar), "CLAMP", "CLAMP")
                t.lean:ClearAllPoints()
                t.lean:SetPoint("TOP" .. near, t, "TOP" .. near)
                t.lean:SetPoint("BOTTOM" .. near, t, "BOTTOM" .. near)
                t.lean:SetWidth(4 * cut)
            end
        end
        local want = cut > 0
        if t.lean and want ~= (t.leaning == true) then
            if want then t:AddMaskTexture(t.lean) else t:RemoveMaskTexture(t.lean) end
            t.leaning = want
        end
    end
    a:Show()
    if f.spec.slant then Style.LayoutSlant(f) end
end

-- The bars at the loss shown right now.
local function rescale(f)
    placeLost(f)
    if f.test then return end
    local u = f.unitToken
    if type(u) ~= "string" or not UnitExists(u) then return end
    local max = TI.Range(f, UnitHealthMax(u))
    Style.SetBarRange(f.health, 0, max)
    ns.UF.GhostRange(f.health, max)
    ns.UF.PredictSoon(f)
    ns.UF.ShiftOvershield(f)
end

-- instant: the unit changed, or it's a sample.
function TI.UpdateLost(f, instant)
    if not (f.spec and f.spec.group) then return end
    local to = 0
    if f.lostOn then
        if f.test then to = DUI.IS_RETAIL and tonumber(f.test.lost) or 0 else to = TI.Loss(f.unitToken) end
    end
    if f.lostTo == to and not instant then return end
    local from = f.lostNow or 0
    f.lostTo = to
    if from == to and to == 0 then return end
    Motion.Tween(f.lostKey, (instant or f.test) and to or from, to, Motion.NORMAL, function(v)
        f.lostNow = v
        rescale(f)
    end)
end

-- ---------------------------------------------------------------------
-- Another phase
-- ---------------------------------------------------------------------

TI.PHASE_COLOR = { 0.435, 0.816, 0.784 }
TI.DISC = 0.55      -- the dark disc behind the swirl, and how far it reaches past it
TI.DISC_PAD = 1.5
-- The game only says so within this many yards: further off, being out of reach is
-- no news.
TI.NEAR = 250

local function inPvP()
    local inside, kind = IsInInstance()
    return inside and (kind == "pvp" or kind == "arena")
end

-- Why f's member can't be reached: "phase" with the game's reason, "group" for
-- another group in this instance, or nil. A secret answer is nil.
local function apart(f)
    local u = f.unitToken
    if type(u) ~= "string" or not UnitExists(u) or inPvP() then return nil end
    local reason = UnitPhaseReason(u)
    if not isSecret(reason) and type(reason) == "number" then
        f.phaseAsk = true
        local d, checked = UnitDistanceSquared(u)
        if not isSecret(d) and not isSecret(checked) and checked and d < TI.NEAR * TI.NEAR then return "phase", reason end
    else
        f.phaseAsk = nil
    end
    local other = UnitInOtherParty(u)
    if not isSecret(other) and other == true then return "group" end
    return nil
end

local function fadeIcon(icon, on, instant)
    if icon.wanted == on and not instant then return end
    icon.wanted = on
    local to = on and 1 or 0
    icon:Show()
    icon.back:Show()
    icon.twin:Show()
    Motion.Tween(icon, instant and to or icon.at or 0, to, on and Motion.FAST or Motion.NORMAL,
        function(a) icon.at = a; icon:SetAlpha(a); icon.back:SetAlpha(a * TI.DISC); icon.twin:SetAlpha(icon.dimmed and a or 0) end,
        function() if not icon.wanted then icon:Hide(); icon.back:Hide(); icon.twin:Hide() end end)
end

function TI.UpdatePhase(f, instant)
    local icon = f.phaseIcon
    if not icon then return end
    local why, reason
    if f.phaseOn then
        if f.test then why = f.test.phase else why, reason = apart(f) end
    end
    f.phaseWhy, f.phaseReason = why, reason
    DUI.Palette.Paint(icon, "SetVertexColor", TI.PHASE_COLOR, 1)
    DUI.Palette.Paint(icon.twin, "SetVertexColor", TI.PHASE_COLOR, 1)
    icon.dimmed = f.phaseFade ~= nil
    -- A summon or a rez on the same spot says more.
    local covered = (f.summonStatus and f.summonAt == f.phaseAt) or (f.rezIcon and f.rezIcon:IsShown() and f.rezAt == f.phaseAt)
    fadeIcon(icon, why ~= nil and not covered, instant == true or f.test ~= nil)
    local dim = why ~= nil and f.phaseFade or nil
    if f.phaseDim ~= dim then
        f.phaseDim = dim
        if not f.test then ns.UF.PaintFade(f, f.fadeNow) end
    end
end

-- From the range ticker: how near a phased member is, and nothing for the rest.
function TI.Tick(f)
    if f.phaseAsk and f.phaseOn then TI.UpdatePhase(f) end
end

-- The reason, on the unit's tooltip.
function TI.AddTip(f)
    local why = f.phaseWhy
    if not why then return end
    local text
    if why == "phase" then
        text = PartyUtil.GetPhasedReasonString(f.phaseReason, f.unitToken)
    else
        text = PARTY_IN_PUBLIC_GROUP_MESSAGE
    end
    if type(text) ~= "string" or text == "" then return end
    local c = Style.INK.WARN
    GameTooltip:AddLine(text, c[1], c[2], c[3], true)
end

-- ---------------------------------------------------------------------

-- Events only a tile with one of these on asks for.
TI.EVENTS = {
    UNIT_PHASE = TI.UpdatePhase,
    UNIT_CTR_OPTIONS = TI.UpdatePhase,
    UNIT_OTHER_PARTY_CHANGED = TI.UpdatePhase,
}
if DUI.IS_RETAIL then TI.EVENTS.UNIT_MAX_HEALTH_MODIFIERS_CHANGED = TI.UpdateLost end

function TI.Register(f)
    if not (f.spec and f.spec.group) or f.test or type(f.unitToken) ~= "string" then return end
    for event, fn in pairs(TI.EVENTS) do
        local on = f.phaseOn
        if fn == TI.UpdateLost then on = f.lostOn end
        if on then
            DUI.SafeCall(f.RegisterUnitEvent, f, event, f.unitToken)
        else
            f:UnregisterEvent(event)
        end
    end
end

function TI.Create(f, badges)
    f.lostKey = {}
    f.phaseIcon = badges:CreateTexture(nil, "OVERLAY", nil, 3)
    f.phaseIcon:SetTexture(DUI.MEDIA .. ns.UF.SUMMON_FILE)
    f.phaseIcon:Hide()
    local back = badges:CreateTexture(nil, "OVERLAY", nil, 2)
    back:SetTexture(DUI.MEDIA .. "halo-disc-90.png")
    back:SetVertexColor(0, 0, 0)
    back:SetPoint("TOPLEFT", f.phaseIcon, "TOPLEFT", -TI.DISC_PAD, TI.DISC_PAD)
    back:SetPoint("BOTTOMRIGHT", f.phaseIcon, "BOTTOMRIGHT", TI.DISC_PAD, -TI.DISC_PAD)
    back:Hide()
    f.phaseIcon.back = back
    -- Drawn a second time while the tile is faded: the swirl fades with it, and one
    -- alone is hard to see.
    local twin = badges:CreateTexture(nil, "OVERLAY", nil, 4)
    twin:SetTexture(DUI.MEDIA .. ns.UF.SUMMON_FILE)
    twin:SetAllPoints(f.phaseIcon)
    twin:Hide()
    f.phaseIcon.twin = twin
end

-- After the frame's health bar is laid out.
function TI.Layout(f, cfg)
    local icon = f.phaseIcon
    if not icon then return end
    f.lostOn = DUI.IS_RETAIL and cfg.showLost == true
    f.lostColor = type(cfg.lostColor) == "table" and cfg.lostColor or nil
    f.lostStrength = tonumber(cfg.lostStrength) or 1
    f.lostLine = cfg.lostLine ~= false
    f.phaseOn = cfg.showPhase == true
    f.phaseFade = cfg.phaseFade ~= false and (tonumber(cfg.phaseAlpha) or 0.5) or nil
    f.phaseAt = cfg.phasePos or "topright"
    f.summonAt, f.rezAt = cfg.summonPos or "center", cfg.rezPos or "left"
    local size = tonumber(cfg.phaseSize) or 14
    icon:SetSize(size, size)
    -- An angled end only pushes it in where it cuts that corner: this one rides the edge.
    local sl = Style.GetSlant(f)
    local under = sl and (sl.under == f.spec.slant or sl.under == "both")
    local pad = ns.UF.CornerPad(f, f.phaseAt)
    if (string.find(f.phaseAt, "^top") ~= nil) ~= (under == true) then pad = math.min(pad, 1) end
    ns.UF.PlaceSpot(icon, f, f.health, f.phaseAt, pad, 0, cfg.phaseX, cfg.phaseY)
    TI.Register(f)
    TI.UpdateLost(f, true)
    TI.UpdatePhase(f, true)
end
