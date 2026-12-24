-- Draws the damage your DoTs still have left to do on a health bar (data from
-- Dots.lua). Nothing here compares health; the client's StatusBars do it.
--
-- The veil is a bar the client fills from the unit's max health (secret on
-- every mob) and the damage left. It hangs off the health fill's moving edge
-- and covers the part of the fill the DoTs will still take. It sits in a
-- clipping frame the size of the health bar, so a lethal amount stops at the
-- bar's start.
--
-- The skull uses Does It Die's trick: a 10000 px bar filled with the damage
-- left out of current health (secret), inside a window as wide as the skull.
-- The skull rides the end of that fill, so it only enters the window once
-- the damage reaches the health. It pops in instead of fading because there's
-- no way to know when it becomes visible.

local _, DUI = ...
local Dots = DUI.Dots
local Style = DUI.Style

local WHITE = "Interface\\Buttons\\WHITE8x8"
Dots.TINT = { 0, 0, 0, 0.45 } -- the veil, a soft darker shade
Dots.SKULL_COLOR = { 0.92, 0.36, 0.3 } -- warm red, so it never looks like the raid marker's white skull
DUI.Palette.Role("dots.skull", Dots.SKULL_COLOR)   -- a theme can replace it (Palette.lua)
Dots.SKULL_BAR = 10000
-- The dark line where the damage stops. Kept soft so it reads as the end of
-- the shade rather than a mark on the bar; a hard near-black line looked like
-- a glitch.
local EDGE_ALPHA = 0.55
local EDGE_PX = 2

local isSecret = DUI.IsSecret

-- The veil color: the unit frames' Colors page pick, else the default.
function Dots.Tint()
    local c = DUI:Get("UnitFrames", "colors.dotTint")
    return type(c) == "table" and c or Dots.TINT
end

function Dots.TintVeil(veil, c)
    c = type(c) == "table" and c or Dots.TINT
    local r, g, b, a = c[1] or 0, c[2] or 0, c[3] or 0, c[4] or Dots.TINT[4]
    veil.bar:SetStatusBarColor(r, g, b, a)
    veil.wedge:SetVertexColor(r, g, b, a)
end

-- A hidden veil over bar. veil.bar is the client's bar, veil.edge the line.
function Dots.NewVeil(bar, level)
    local veil = CreateFrame("Frame", nil, bar)
    veil:SetAllPoints(bar)
    veil:SetClipsChildren(true)
    veil:SetFrameLevel(bar:GetFrameLevel() + (level or 1))
    local v = CreateFrame("StatusBar", nil, veil)
    v:SetStatusBarTexture(WHITE)
    v:SetMinMaxValues(0, 1)
    v:SetValue(0)
    veil.bar = v
    -- The band's angled back end: a wedge laid behind it (Dots.LayoutVeil).
    local w = v:CreateTexture(nil, "ARTWORK")
    w:SetTexture(WHITE)
    w.mask = v:CreateMaskTexture()
    w:AddMaskTexture(w.mask)
    w:Hide()
    veil.wedge = w
    veil.edge = v:CreateTexture(nil, "OVERLAY")
    veil.edge:SetColorTexture(0, 0, 0, EDGE_ALPHA)
    Dots.TintVeil(veil, Dots.TINT)
    veil:Hide()
    return veil
end

-- Hangs the veil off bar's moving edge (growLeft = fill grows leftward), as
-- wide as the bar and growing back into the fill. It shares the fill's angled
-- edge mask so it ends exactly where the fill does. Its other end, where the
-- damage stops, leans the same way, so the band keeps parallel sides and is
-- as thick as the damage left all the way down. The band's square back gets
-- a wedge behind it, a cut wide, filling out that lean, as the heal and
-- shield bars do; the line runs along the wedge's slope. Cutting the lean out
-- of the band instead put the line a whole cut ahead of the shade, and with
-- little damage left it stood alone past the fill, on the bar's empty part.
function Dots.LayoutVeil(veil, bar, growLeft)
    local v = veil.bar
    local lead = growLeft and "LEFT" or "RIGHT"
    local back = growLeft and "RIGHT" or "LEFT"
    local fill = bar:GetStatusBarTexture()
    v:ClearAllPoints()
    v:SetPoint("TOP" .. lead, fill, "TOP" .. lead, 0, 0)
    v:SetPoint("BOTTOM" .. lead, fill, "BOTTOM" .. lead, 0, 0)
    v:SetWidth(math.max(bar:GetWidth(), 1))
    v:SetReverseFill(not growLeft)
    local tex = v:GetStatusBarTexture()
    local side, cut, under = Style.GetFillAngle(bar)
    local m = side and Style.GetFillMask(bar) or nil
    local w = veil.wedge
    if veil.mask ~= m then
        if veil.mask then
            tex:RemoveMaskTexture(veil.mask)
            w:RemoveMaskTexture(veil.mask)
        end
        if m then
            tex:AddMaskTexture(m)
            -- With less damage left than the cut, the wedge reaches past the
            -- fill's leaning edge: the edge cuts it back.
            w:AddMaskTexture(m)
        end
        veil.mask = m
    end
    w:ClearAllPoints()
    if m then
        w:SetPoint("TOP" .. lead, tex, "TOP" .. back, 0, 0)
        w:SetPoint("BOTTOM" .. lead, tex, "BOTTOM" .. back, 0, 0)
        w:SetWidth(cut)
        w.mask:SetTexture(Style.SlantImage(true, side, under, cut, bar), "CLAMP", "CLAMP")
        w.mask:ClearAllPoints()
        w.mask:SetPoint("TOP" .. back, w, "TOP" .. back, 0, 0)
        w.mask:SetPoint("BOTTOM" .. back, w, "BOTTOM" .. back, 0, 0)
        w.mask:SetWidth(4 * cut)
    end
    w:SetShown(m ~= nil)
    local e = veil.edge
    e:ClearAllPoints()
    e:SetPoint("TOP", tex, "TOP" .. back, 0, 0)
    e:SetPoint("BOTTOM", tex, "BOTTOM" .. back, 0, 0)
    e:SetWidth(DUI.Pixel.Px(bar, EDGE_PX))
    -- Vertex 1 is upper left, 3 upper right, 2 and 4 the lower ones. The corner
    -- that trails on the fill's edge (the bottom, or the top on an edge leaning
    -- under) moves back along the cut.
    if e.SetVertexOffset then
        local lean = m and (side == "right" and -cut or cut) or 0
        local top, bottom = 0, lean
        if under then top, bottom = lean, 0 end
        DUI.SafeCall(e.SetVertexOffset, e, 1, top, 0)
        DUI.SafeCall(e.SetVertexOffset, e, 3, top, 0)
        DUI.SafeCall(e.SetVertexOffset, e, 2, bottom, 0)
        DUI.SafeCall(e.SetVertexOffset, e, 4, bottom, 0)
    end
end

-- A hidden skull window on parent. The caller positions it.
function Dots.NewSkull(parent, size)
    local skull = CreateFrame("Frame", nil, parent)
    skull:SetClipsChildren(true)
    local b = CreateFrame("StatusBar", nil, skull)
    b:SetPoint("RIGHT", skull, "RIGHT", 0, 0)
    b:SetStatusBarTexture(WHITE)
    b:SetStatusBarColor(0, 0, 0, 0)
    b:SetMinMaxValues(0, 1)
    b:SetValue(0)
    local icon = b:CreateTexture(nil, "OVERLAY")
    icon:SetTexture(DUI.MEDIA .. "kill-skull.png")
    DUI.Palette.Paint(icon, "SetVertexColor", Dots.SKULL_COLOR, 1)
    icon:SetPoint("RIGHT", b:GetStatusBarTexture(), "RIGHT", 0, 0)
    skull.bar, skull.icon = b, icon
    Dots.SizeSkull(skull, size)
    skull:Hide()
    return skull
end

function Dots.SizeSkull(skull, size)
    skull:SetSize(size, size)
    skull.bar:SetSize(Dots.SKULL_BAR, size)
    skull.icon:SetSize(size, size)
end

local function dead(unit)
    local ok, d = pcall(UnitIsDead, unit)
    return ok and not isSecret(d) and d == true
end

-- Draws unit's DoTs on a veil and a skull (either may be nil). Health and max
-- health go to the bars unchanged since they may be secret. Returns whether
-- anything shows.
function Dots.Paint(unit, veil, skull)
    local left = not DUI.IS_RETAIL and unit and not dead(unit) and Dots.Left(unit)
    if not left then
        if veil then veil:Hide() end
        if skull then skull:Hide() end
        return false
    end
    if veil then
        veil.bar:SetMinMaxValues(0, UnitHealthMax(unit))
        veil.bar:SetValue(left)
        veil:Show()
    end
    if skull then
        skull.bar:SetMinMaxValues(0, UnitHealth(unit))
        skull.bar:SetValue(left)
        skull:Show()
    end
    return true
end

-- A sample for test mode and option previews, from plain numbers. lethal fills the skull.
-- Retail never tracks DoTs, so its samples show none either.
function Dots.PaintSample(veil, skull, max, left, lethal)
    if DUI.IS_RETAIL then
        if veil then veil:Hide() end
        if skull then skull:Hide() end
        return
    end
    if veil then
        veil.bar:SetMinMaxValues(0, max)
        veil.bar:SetValue(left)
        veil:Show()
    end
    if skull then
        skull.bar:SetMinMaxValues(0, 1)
        skull.bar:SetValue(lethal and 1 or 0)
        skull:SetShown(lethal == true)
    end
end
