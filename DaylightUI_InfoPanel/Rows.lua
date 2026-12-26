-- A meter row: rank, spec or class icon, then a gradient bar with the name and
-- amount. No outline: the fill and its soft track are the row.
--
-- Rank and icon only use plain values (row index, specIconID, classFilename).
-- Name and amount may be secret and go straight into their text.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local Style, Pixel = DUI.Style, DUI.Pixel

local Rows = {}
ns.Rows = Rows

Rows.BORDER = 1               -- the bar's inset in its row, physical px
Rows.GAP = 3                  -- between the rank, the icon and the bar
Rows.RANK_DIGITS = "40"       -- the rank column is as wide as this
Rows.CUT = 0.45               -- the fill's angled edge, as a share of the bar's height (the slant default)


-- Daylight UI's own class icons, used when the unit frames are off.
local CLASS_ICON = {}
for _, c in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID",
    "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }) do
    CLASS_ICON[c] = DUI.MEDIA .. "class\\" .. string.lower(c) .. ".tga"
end

-- Who a meter's entry is, as DUI.ClassIcon takes it.
function Rows.Who(src)
    return src.sample and "sample" or src.unit or (ns.Meter.GuidOf(src))
end

-- A class's icon in the set picked in the unit frame settings (a Jiberish
-- style or a per-class pick too), else Daylight UI's own. File and texture
-- coordinates, or nil for anything that isn't a plain class token. src = the
-- meter's own entry for the player: shows their spec when that's picked there.
function Rows.ClassIcon(token, src)
    if type(token) ~= "string" or isSecret(token) then return nil end
    if DUI.ClassIcon then
        local file, l, r, t, b = DUI.ClassIcon(token, src and Rows.Who(src), src and src.specIconID)
        if type(file) ~= "nil" then return file, l, r, t, b end
    end
    if CLASS_ICON[token] then return CLASS_ICON[token], 0, 1, 0, 1 end
end

-- Puts a class's icon on a texture; false when there is none.
function Rows.PaintClassIcon(tex, token, src)
    local file, l, r, t, b = Rows.ClassIcon(token, src)
    local any = type(file) ~= "nil"
    if any then
        tex:SetTexture(file)
        tex:SetTexCoord(l, r, t, b)
    end
    tex:SetShown(any)
    return any
end

function Rows.New(parent, textSize, font)
    local row = CreateFrame("Frame", nil, parent)
    local bar = Style.Bar(row, nil, ns.MEDIA.bars.meter)
    row.bar = bar
    row.rank = Style.Text(row, Style.SIZE.tiny, "RIGHT", ns.MEDIA.fonts.meter)
    Style.InkText(row.rank, "LABEL")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:Hide()
    row.name = Style.Text(bar, textSize, "LEFT", font or ns.MEDIA.fonts.meter)
    row.amount = Style.Text(bar, textSize, "RIGHT", font or ns.MEDIA.fonts.meter)
    row.amount:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    row.name:SetPoint("LEFT", bar, "LEFT", 4, 0)
    row.name:SetPoint("RIGHT", row.amount, "LEFT", -4, 0)
    row.name:SetWordWrap(false)
    row.amount:SetWordWrap(false)
    -- The left end can be cut too (Rows.Layout): the fill's start and the
    -- track's start, on the bar's own outline.
    Style.Clip(bar, bar:GetStatusBarTexture(), "outer", nil, "left")
    Style.Clip(bar, Style.BarBack(bar), "outer", nil, "left")
    Style.Slant(bar, nil, 0)
    return row
end

-- Lays the row's pieces out for its height (call after sizing it): the
-- rank column (cfg.rank), the icon square (cfg.icons ~= "none"), the bar.
function Rows.Layout(row, cfg)
    local h = row:GetHeight()
    local T = Pixel.Px(row, Rows.BORDER)
    local x = T
    local rankOn = cfg.rank ~= false
    row.rank:SetShown(rankOn)
    row.rank:ClearAllPoints()
    if rankOn then
        local w = math.ceil(Style.SIZE.tiny * 0.62 * #Rows.RANK_DIGITS) + 2
        row.rank:SetPoint("LEFT", row, "LEFT", x, 0)
        row.rank:SetWidth(w)
        x = x + w + Rows.GAP
    end
    row.iconOn = cfg.icons ~= "none"
    row.icon:ClearAllPoints()
    if row.iconOn then
        local s = math.max(1, h - 2 * T)
        row.icon:SetPoint("LEFT", row, "LEFT", x, 0)
        row.icon:SetSize(s, s)
        x = x + s + Rows.GAP
    else
        row.icon:Hide()
    end
    row.barX = x
    row.bar:ClearAllPoints()
    row.bar:SetPoint("TOPLEFT", row, "TOPLEFT", x, -T)
    row.bar:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -T, T)
    -- Each end on its own: the right one is the fill's angled leading edge
    -- with the track's end at the same angle (cfg.angled), the left one the
    -- fill's and track's start (cfg.angledLeft); either can lean the other
    -- way (cfg.flipRight, cfg.flipLeft: its bottom corner out).
    local k = tonumber(cfg.slant)
    local full = math.max(1, math.floor((h - 2 * T) * ((k and k > 0) and k or Rows.CUT) + 0.5))
    local cut = cfg.angled ~= false and full or nil
    local flipRight = cut ~= nil and cfg.flipRight == true
    Style.AngleFill(row.bar, cut and "right", cut, flipRight)
    Style.AngleBack(row.bar, cut and "right", cut, flipRight)
    local left = cfg.angledLeft == true
    Style.Slant(row.bar, left and "left" or nil, left and full or 0, nil, (left and cfg.flipLeft == true) and "left" or nil)
    -- The amount ends where the slant crosses the middle of the bar, and the
    -- name starts there at an angled left end.
    row.amount:SetPoint("RIGHT", row.bar, "RIGHT", -4 - (cut and math.floor(cut / 2) or 0), 0)
    row.name:SetPoint("LEFT", row.bar, "LEFT", 4 + (left and math.floor(full / 2) or 0), 0)
end

-- How solid the empty track is (0: the fill alone).
function Rows.Track(row, a)
    a = type(a) == "number" and a or 1
    row.track = a
    local back = Style.BarBack(row.bar)
    if back then back:SetAlpha(a) end
end

-- The row's icon: the player's spec, else their class's, else none (a mob
-- keeps the empty square, so names still line up).
function Rows.SetIcon(row, src, cfg)
    if not row.iconOn then return end
    local file, l, r, t, b = Rows.ClassIcon(src.classFilename, src)
    -- Retail's spec icon can be drawn, not compared.
    if isSecret(file) then
        row.iconKey = nil
        row.icon:SetTexture(file)
        row.icon:SetTexCoord(l, r, t, b)
        row.icon:Show()
        return
    end
    -- A Jiberish style keeps every class on one sheet, so the cell is part of the key.
    local key = file and (file .. l .. t)
    if key ~= row.iconKey then
        row.iconKey = key
        if file then
            row.icon:SetTexture(file)
            row.icon:SetTexCoord(l, r, t, b)
        end
    end
    row.icon:SetShown(file ~= nil)
end

-- Your own row (kept for the pinned row's place; it draws no different).
function Rows.SetMine(row, on)
    row.mine = on == true
end
