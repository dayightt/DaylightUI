-- Combo points on your target's plate for rogues and cat-form druids: a row of
-- small pips under its health bar (or above it, below the name), in the unit
-- frames' combo colors. On this client combo points belong to the target, so
-- there's one row that moves to whichever plate is your target; that plate's cast
-- bar drops below it, or its name rises above it.
-- Each pip is a tiny bar spanning (i - 1, i), so it fills once the count reaches
-- it and a secret count still draws.
-- On retail the same row holds whatever points your class has (Holy Power, runes,
-- soul shards...), read and filled by the core's ResourceKinds.lua.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local Style, Pixel = DUI.Style, DUI.Pixel
local K = DUI.ResourceKinds

local Combo = {}
ns.Combo = Combo

Combo.MAX = 5
Combo.MOST = DUI.ForGame(5, 7) -- pips a row is made with: retail's talents go past five
Combo.gen = 0 -- bumped on a style change so the pips get re-laid out
Combo.GAP = 3 -- gap between the health bar and the row (also the default pip spacing)
Combo.HEIGHT = 5 -- default pip height
Combo.BORDER_PX = 2 -- default outline
Combo.COLOR = DUI.Gradients.COMBO_COLOR -- the unit frames' combo gold
Combo.FULL_COLOR = DUI.Gradients.COMBO_FULL -- last pip fill when the unit frames set it red

-- Retail: a resource's colors from its card on the unit frames, or its own ones
-- with the unit frames off, in the shape PaintCombo reads.
local look, NONE = {}, {}
local function resourceLook(kind)
    local cfg = DUI:Get("UnitFrames", "resources." .. kind.id)
    cfg = type(cfg) == "table" and cfg or NONE
    local mode, pair = cfg.colorMode or "type", "RES_" .. string.upper(kind.id)
    if mode == "type" or (mode == "gradient" and not DUI.Gradients.Has(pair)) then
        look.colorMode, look.color = "color", K.PointColor(kind)
    else
        look.colorMode, look.color = mode, cfg.color or kind.color
    end
    look.pair, look.customGradient, look.fullColor = pair, cfg.customGradient, cfg.fullColor
    look.fullRed, look.fullAll = cfg.fullRed == true, cfg.fullAll == true
    return look, cfg
end

local function lift(x) return x + (1 - x) * K.READY_LIFT end

-- Retail: the points past what PaintCombo draws: a rogue's charged ones, Holy
-- Power once there's enough to spend, the essence on its way back.
local function paintResource(row)
    local kind = row.kind
    local colors, cfg = resourceLook(kind)
    DUI.Gradients.PaintCombo(row.pips, colors)
    for i, pip in ipairs(row.pips) do
        if row.charged and row.charged[i] then
            local c = cfg.chargedColor or K.CHARGED_COLOR
            local r, g, b = Style.Soften(c[1], c[2], c[3])
            Style.SetBarColor(pip.bar, r, g, b)
            pip.color, pip.pair = { r, g, b }, nil
            local dim = K.CHARGED_EMPTY
            Style.BarBack(pip.bar):SetVertexColor(r * dim, g * dim, b * dim, Style.BAR_BACK_ALPHA)
        end
        local c = pip.color
        if pip.ready then pip.ready:SetStatusBarColor(lift(c[1]), lift(c[2]), lift(c[3]), 1) end
        if pip.refill then pip.refill:SetStatusBarColor(c[1], c[2], c[3], 0.55) end
    end
end

-- Pip colors from the unit frames' combo settings (their defaults if the unit
-- frames are off), painted the same way.
function Combo.Paint(row)
    if row.kind then return paintResource(row) end
    DUI.Gradients.PaintCombo(row.pips, DUI:Get("UnitFrames", "combo"))
end

local plain = ns.Plate.Plain   -- a call's plain first return, or nil (Plate.lua loads first)

-- Retail: your class's points, or nil.
local function kindOf(class)
    if DUI.IS_RETAIL and not isSecret(class) then return K.PointsOf(class) end
end

-- Whether you play a class with combo points (retail: a spec with points).
function Combo.Mine()
    local _, class = UnitClass("player")
    if DUI.IS_RETAIL then
        local kind = kindOf(class)
        local s = K.Spec()
        return kind ~= nil and not (kind.specs and s and not kind.specs[s]), class
    end
    return class == "ROGUE" or class == "DRUID", class
end

-- One more bar over a pip's own, hidden until something fills it.
local function overlay(pip, up)
    local o = Style.Bar(pip, nil, ns.Plate.MEDIA.bars.combo)
    o:SetMinMaxValues(0, 1)
    o:SetValue(0)
    o:SetAllPoints(pip.bar)
    o:SetFrameLevel(pip.bar:GetFrameLevel() + up)
    Style.BarBack(o):SetAlpha(0)
    return o
end

-- A hidden row of pips on parent: the one on your target's plate (Combo.Create)
-- or the options preview's (Sample.lua).
function Combo.NewRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row.pips = {}
    row.kind = kindOf(select(2, UnitClass("player")))
    local kind = row.kind
    if kind then row.runes = {} end
    for i = 1, Combo.MOST do
        local pip = CreateFrame("Frame", nil, row)
        -- Shell look without masks (Body.lua).
        pip.body = ns.Body.New(pip, { borderPx = Combo.BORDER_PX })
        pip.bar = Style.Bar(pip, nil, ns.Plate.MEDIA.bars.combo)
        pip.bar:SetMinMaxValues(i - 1, i)
        pip.bar:SetValue(0)
        -- One more bar over the last point that fills only at max points, so the whole
        -- row can switch to the full color without reading the possibly secret count.
        -- Shown by Gradients.PaintCombo.
        pip.full = Style.Bar(pip, nil, ns.Plate.MEDIA.bars.combo)
        pip.full:SetMinMaxValues(Combo.MOST - 1, Combo.MOST)
        pip.full:SetValue(0)
        pip.full:SetAllPoints(pip.bar)
        pip.full:SetFrameLevel(pip.bar:GetFrameLevel() + 1)
        Style.BarBack(pip.full):SetAlpha(0)
        pip.full:Hide()
        if kind and kind.readyAt then pip.ready = overlay(pip, 1) end
        if kind and kind.refill then
            pip.refill = overlay(pip, 0)
            pip.refill:Hide()
        end
        row.pips[i] = pip
    end
    DUI.Gradients.ComboSweep(row) -- highlight at max points
    row.all = row.pips
    if Combo.MOST > Combo.MAX then Combo.Count(row, kind and kind.max or Combo.MAX) end
    if kind then K.SetRanges(row, 1) end
    row:Hide()
    return row
end

-- Retail: how many of the row's pips are in use (row.pips), when your most
-- points changes with a talent.
function Combo.Count(row, n)
    if type(n) ~= "number" or isSecret(n) or n < 1 or n > Combo.MOST or n == #row.pips then return false end
    row.pips = {}
    for i, pip in ipairs(row.all) do
        pip:SetShown(i <= n)
        pip.full:SetMinMaxValues(n - 1, n)
        if i <= n then row.pips[i] = pip end
    end
    row.pipW, row.ranged = nil, nil
    return true
end

-- Retail's own listening: only your resource's events, each reading it whole.
local UNIT_EVENTS = { "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_POINT_CHARGE",
    "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE", "PLAYER_SPECIALIZATION_CHANGED" }
local function listenRetail(row)
    local kind = row.kind
    for _, e in ipairs(UNIT_EVENTS) do DUI.SafeCall(row.RegisterUnitEvent, row, e, "player") end
    for _, e in ipairs({ "PLAYER_TALENT_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP", "PLAYER_REGEN_ENABLED" }) do
        DUI.SafeCall(row.RegisterEvent, row, e)
    end
    if kind.shape == "runes" then DUI.SafeCall(row.RegisterEvent, row, "RUNE_POWER_UPDATE") end
    row:SetScript("OnEvent", function(self, event, _, token)
        if event == "UNIT_POWER_FREQUENT" then
            if isSecret(token) or token == kind.token then Combo.Place(true) end
        elseif event == "RUNE_POWER_UPDATE" or event == "UNIT_POWER_POINT_CHARGE" then
            Combo.Place(true)
        else
            Combo.Count(self, K.Max(kind, self))
            Combo.Place()
        end
    end)
    -- Its card on the unit frames changed: repaint.
    DUI.On("SettingChanged", function(scope, path)
        if scope == "UnitFrames" and type(path) == "string" and path:find("^resources%." .. kind.id) then Combo.Paint(row) end
    end)
end

local function createRetail(class)
    if not kindOf(class) then return nil end
    local row = Combo.NewRow(UIParent)
    row.class = class
    Combo.Count(row, K.Max(row.kind, row))
    listenRetail(row)
    Combo.row = row
    Combo.Paint(row)
    return row
end

-- The row for a combo class, or nil for everyone else.
function Combo.Create()
    local mine, class = Combo.Mine()
    if DUI.IS_RETAIL then return createRetail(class) end
    if not mine then return nil end
    local row = Combo.NewRow(UIParent)
    row.class = class
    -- The game's own combo bar only listens to UNIT_POWER_FREQUENT for the
    -- "COMBO_POINTS" token (Blizzard_UnitFrame ClassPowerBar.lua,
    -- RogueComboPointBar.xml); UNIT_POWER_UPDATE is a slower copy. A finisher's spend
    -- arrives on the energy event, so every event reads the count but only a change
    -- moves the pips (Gradients.ComboSame); energy ticks leave the row alone.
    for _, e in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_DISPLAYPOWER", "UNIT_MAXPOWER" }) do
        DUI.SafeCall(row.RegisterUnitEvent, row, e, "player")
    end
    -- Points carried to a new target keep their count without a power event.
    DUI.SafeCall(row.RegisterEvent, row, "COMBO_TARGET_CHANGED")
    row:SetScript("OnEvent", function(self, event, _, powerType)
        if event == "UNIT_POWER_FREQUENT" and DUI.Gradients.ComboSame(self, powerType) then return end
        Combo.Place(true)
    end)
    -- Unit frames' combo colors changed: repaint.
    DUI.On("SettingChanged", function(scope, path)
        if scope == "UnitFrames" and type(path) == "string" and path:find("^combo") then
            Combo.Paint(row)
        end
    end)
    row:Hide()
    Combo.row = row
    Combo.Paint(row)
    return row
end

-- Settings, each with a default since older profiles may lack them.
local function opts()
    local c = ns.cfg or {}
    return {
        above = c.comboPosition == "above",
        height = c.comboHeight or Combo.HEIGHT,
        width = c.comboWidth or 1,
        gap = c.comboGap or Combo.GAP,
        border = c.comboBorder or Combo.BORDER_PX,
        slant = c.comboSlant == true,
    }
end

-- Should the row show: enabled, a combo class in the right form, and an
-- attackable target.
local function wanted()
    local row = Combo.row
    if not (row and ns.cfg and ns.cfg.comboPoints) then return false end
    if row.kind then
        if not K.Applies(row.kind, row.class) or K.InVehicle() then return false end
    elseif row.class == "DRUID" then
        local _, token = UnitPowerType("player")
        if not isSecret(token) and token ~= "ENERGY" then return false end
    end
    return plain(UnitCanAttack, "player", "target") == true
end

-- Lays the pips across a plate's health bar, under or over it, centered on the
-- bar's straight part when narrower.
local function layout(row, p)
    local o = opts()
    local hp = p.hp
    local w = hp:GetWidth()
    -- An angled end takes one of the bar's corners: the bottom one when it leans the
    -- usual way, the top one when flipped. Center on the straight part of the edge
    -- the row sits by.
    local e = p.ends or {}
    local cut = e.cut or 0
    local corner = o.above and "flip" or "usual"
    local inL = e.left == corner and cut or 0
    local inR = e.right == corner and cut or 0
    local full = w - inL - inR
    local n = #row.pips
    local span = math.max(n * 4, full * o.width)
    local pw = math.max(2, (span - (n - 1) * o.gap) / n)
    local x = inL + (full - span) / 2
    row:ClearAllPoints()
    if o.above then
        row:SetPoint("BOTTOMLEFT", hp, "TOPLEFT", x, Combo.GAP)
    else
        -- Below the power bar if the plate has one.
        row:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", x, -(Combo.GAP + ns.Power.Drop(p)))
    end
    row:SetSize(span, o.height)
    -- The pips only depend on these. A target switch between same-size plates just
    -- moves the row and keeps its five shells, slants and masks (rebuilding them
    -- cost thousands of calls per switch).
    local scale = row:GetEffectiveScale()
    -- Angled pips lean like the bar's ends: the right end the bar's way (the usual
    -- one when the bar's is straight), the left end only when the bar's is angled.
    local shape = o.slant and ((e.right == "flip" and "f" or "u") .. (e.left == "flip" and "f" or e.left and "u" or "-")) or "-"
    if row.pipW == pw and row.pipH == o.height and row.pipGap == o.gap and row.pipBorder == o.border
        and row.pipSlant == shape and row.pipScale == scale and row.pipGen == Combo.gen then
        return
    end
    row.pipW, row.pipH, row.pipGap, row.pipBorder, row.pipSlant, row.pipScale, row.pipGen =
        pw, o.height, o.gap, o.border, shape, scale, Combo.gen
    local pipCut = o.slant and Pixel.Snap(row, o.height * 0.5) or 0
    local rT, rB = 0, pipCut
    if e.right == "flip" then rT, rB = pipCut, 0 end
    local lT, lB = 0, 0
    if e.left == "usual" then lB = pipCut elseif e.left == "flip" then lT = pipCut end
    for i, pip in ipairs(row.pips) do
        pip:ClearAllPoints()
        pip:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * (pw + o.gap), 0)
        pip:SetSize(pw, o.height)
        pip.body.opts.borderPx, pip.body.opts.noBorder = o.border, o.border == 0
        -- Angled like the bar's own end.
        ns.Body.Layout(pip.body, rT, rB, lT, lB)
        ns.Body.FitBar(pip.body, pip.bar)
        -- The whole-row overlay on the last pip gets the same fill shape.
        local fillCut, under = ns.Body.InnerCut(pip.body)
        Style.AngleFill(pip.full, fillCut > 0 and "right" or nil, fillCut, under)
        ns.Body.ClipLeft(pip.full, ns.Body.InnerCut(pip.body, "l"))
        for _, o in ipairs({ pip.ready or pip.refill }) do
            Style.AngleFill(o, fillCut > 0 and "right" or nil, fillCut, under)
            ns.Body.ClipLeft(o, ns.Body.InnerCut(pip.body, "l"))
        end
    end
end
Combo.LayoutRow = layout

-- Whether a row is on plate p: your target's, or the preview's own (p.comboRow,
-- Sample.lua).
local function rowOn(p)
    if p.comboRow then return true end
    return Combo.row ~= nil and Combo.row.plate == p
end

-- Space the row takes under a plate's health bar (the cast bar drops by it).
function Combo.Drop(p)
    if not rowOn(p) then return 0 end
    local o = opts()
    return o.above and 0 or (o.height + Combo.GAP)
end

-- Space the row takes above a plate's health bar (the name rises by it).
function Combo.Lift(p)
    if not rowOn(p) then return 0 end
    local o = opts()
    return o.above and (o.height + Combo.GAP) or 0
end

-- The plate's unit went away, so the row goes too. The plate gets reused, and the
-- next unit's cast bar must not drop for a row it doesn't have.
function Combo.Leave(p)
    local row = Combo.row
    if not row or row.plate ~= p then return end
    row.plate = nil
    row:Hide()
end

-- Moves the row onto your target's plate (or away) and sets the count. countOnly
-- (power events, many per second): leave the pips alone unless the plate changed.
local found
local function findTarget(p)
    if p.isTarget and p.hp:IsShown() then found = p end
end

function Combo.Place(countOnly)
    local row = Combo.row
    if not row then return end
    local target
    if wanted() then
        -- A power tick (every frame while energy fills) on the same target: the row's
        -- plate hasn't changed, so skip walking every plate.
        local cur = row.plate
        if countOnly and cur and cur.isTarget and cur.unit and cur.hp:IsShown() then
            target = cur
        else
            found = nil
            ns.Manager.Each(findTarget)
            target, found = found, nil
        end
    end
    local old = row.plate
    if target ~= old then
        row.plate = target
        -- Cast bars under both plates, and the names above them, make room or close up.
        if old and old.unit then
            ns.Cast.Relayout(old)
            ns.Plate.PlaceSpots(old)
        end
        if target then
            ns.Cast.Relayout(target)
            ns.Plate.PlaceSpots(target)
        end
    end
    if not target then
        row:Hide()
        return
    end
    if target ~= old or not countOnly then
        row:SetParent(target)
        row:SetFrameLevel(target.hp:GetFrameLevel() + 2)
        Combo.Paint(row) -- follows the unit frames' combo colors
        layout(row, target)
    end
    local fresh = target ~= old or not countOnly
    if row.kind then
        if row.kind.shape == "runes" then
            K.FillRunes(row)
        else
            local n, recharge = K.FillPips(row, row.class)
            if recharge then Combo.Paint(row) end
            DUI.Gradients.PopCombo(row, n, fresh)
        end
        row:Show()
        return
    end
    -- No truth test on the count: it may be secret.
    local n = 0
    if GetComboPoints then n = GetComboPoints("player", "target") end
    -- A gained point flashes with five sweeps. Moving onto a plate (new target, or
    -- anything but a power tick) only records the count.
    DUI.Gradients.PopCombo(row, n, fresh)
    for _, pip in ipairs(row.pips) do
        pip.bar:SetValue(n)
        pip.full:SetValue(n)
    end
    row:Show()
end
