-- The Classic theme (General `classicTheme`): every border in painted bronze, on
-- plain dark brown. It changes what frames are made of, never where they are, so
-- every border and corner setting keeps working.
--
-- The switch is read once at login and holds until the next /reload, because
-- much of the UI picks its art as it's built. The player's own border colors, glows
-- and accent would hide the metal, so they're put aside when it goes on and come
-- back when it goes off.
--
-- A border is a whole number of screen pixels, so its art is made once per
-- thickness and corner size (tools/make_gilt.py) and shown pixel for pixel. Each
-- image has a gray twin: a border showing some color (a picked one, threat, a
-- glow) is the twin in that color, since bronze can't be tinted cleanly.

local _, DUI = ...
local Style = DUI.Style

local Gilt = {}
DUI.Gilt = Gilt

local MEDIA = DUI.MEDIA
local FILES = {
    bronze = { edge = MEDIA .. "gilt-edge.png", side = MEDIA .. "gilt-side.png", corner = MEDIA .. "gilt-corner.png" },
    gray = { edge = MEDIA .. "gilt-edge-gray.png", side = MEDIA .. "gilt-side-gray.png", corner = MEDIA .. "gilt-corner-gray.png" },
}

-- The metal as one flat color, for pieces too thin or too odd for the art.
Gilt.METAL = { 0.728, 0.534, 0.294 }
-- What makes the gray twin look like bronze again.
Gilt.ON_GRAY = { 0.95, 0.68, 0.36 }

-- The theme's colors, by Palette role. A player's or a theme's palette lies over them.
local COLORS = {
    border = { 0.082, 0.039, 0.016 }, -- the dark lip around the metal
    band = Gilt.METAL,
    bandLit = { 0.95, 0.78, 0.50 },
    background = { 0.122, 0.090, 0.071 }, -- #1F1712
    neutral = { 0.56, 0.41, 0.23 },
    accent = { 0.941, 0.776, 0.455 }, -- #F0C674
    ["ink.title"] = { 0.941, 0.776, 0.455 },
    ["ink.value"] = { 1, 0.973, 0.918 }, -- #FFF8EA
    ["ink.text"] = { 0.914, 0.875, 0.804 }, -- #E9DFCD
    ["ink.label"] = { 0.702, 0.608, 0.486 }, -- #B39B7C
    -- the options window and the setup guide
    ["options.window"] = { 0.122, 0.090, 0.071 },
    ["options.sidebar"] = { 0.094, 0.067, 0.051 },
    ["options.list"] = { 0.106, 0.078, 0.059 },
    ["options.stage"] = { 0.071, 0.051, 0.039 },
    ["options.card"] = { 0.153, 0.114, 0.090 },
    ["options.cardEdge"] = { 0.353, 0.259, 0.157 },
    ["options.cardLit"] = { 0.475, 0.353, 0.212 },
    ["options.control"] = { 0.075, 0.051, 0.039 },
    ["options.controlHover"] = { 0.200, 0.145, 0.106 },
    ["options.track"] = { 0.067, 0.043, 0.031 },
    -- buttons: the fill is a painted picture, these shade it from top to bottom
    ["button.band"] = { 0.40, 0.29, 0.17 },
    ["button.bandMain"] = Gilt.METAL,
    ["button.bandOff"] = { 0.22, 0.165, 0.11 },
    ["button.fillTop"] = { 0.235, 0.125, 0.082 },
    ["button.fillBottom"] = { 0.165, 0.086, 0.057 },
    ["button.lit"] = { 1, 0.80, 0.50 },
    ["scroll.track"] = { 0, 0, 0, 0.45 },
    ["scroll.thumb"] = { 0.728, 0.534, 0.294, 0.85 },
    ["scroll.thumbHover"] = { 0.95, 0.76, 0.46, 1 },
    -- slots and edges around items
    ["slot.empty_edge"] = { 0.353, 0.259, 0.157 },
    ["bags.empty"] = { 0.353, 0.259, 0.157 },
    ["bags.well"] = { 0.071, 0.051, 0.039 },
    ["bags.common"] = Gilt.METAL,
    ["bags.poor"] = { 0.42, 0.33, 0.22 },
    ["kit.controlBorder"] = { 0.56, 0.41, 0.23 },
    ["kit.disabledBorder"] = { 0.27, 0.20, 0.13 },
    ["kit.emptySlot"] = { 0.353, 0.259, 0.157 },
    ["bars.border"] = Gilt.METAL,
    ["book.talent.locked"] = { 0.27, 0.20, 0.13 },
    ["book.talent.available"] = { 0.56, 0.41, 0.23 },
    ["book.arrow.off"] = { 0.27, 0.20, 0.13 },
    ["patchnotes.improved"] = { 0.200, 0.145, 0.106 },
    -- portraits
    ["unit.ring"] = { 0.80, 0.57, 0.31 },
    ["unit.eliteRing.gold"] = { 0.86, 0.60, 0.32 },
}

local on = false
function Gilt.On() return on end

-- ---------------------------------------------------------------------
-- The player's own colors, put aside while the theme is on
-- ---------------------------------------------------------------------

-- What General's color settings are while the theme starts. They can be changed from
-- there like any other time.
local OWN = { accent = "daylight", borderColor = "shell", gradientBorder = false, glow = "off", windowTint = "daylight" }
-- The same in the modules' settings, wherever one of these keys is.
local PARTS = { borderColor = "shell", gradientBorder = false, glow = "off", windowTint = "daylight",
                glowPart = "general", portraitRing = "light" }

local function aside(list, scope, keys, t, key, value)
    local path = {}
    for i, k in ipairs(keys) do path[i] = k end
    path[#path + 1] = key
    list[#list + 1] = { scope = scope, path = path, value = t[key] }
    t[key] = value
end

-- raw: what's saved, without defaults yet (modules fill theirs in later).
local function walk(list, scope, keys, raw, defaults)
    for key, value in pairs(PARTS) do
        local now = raw[key]
        if now == nil and defaults then now = defaults[key] end
        if now ~= nil and now ~= value and type(now) == type(value) then aside(list, scope, keys, raw, key, value) end
    end
    local seen = {}
    local function into(k)
        if seen[k] then return end
        seen[k] = true
        local r, d = raw[k], defaults and defaults[k]
        if r ~= nil and type(r) ~= "table" then return end
        if type(d) ~= "table" then d = nil end
        if not (r or d) then return end
        local made = r == nil
        if made then r = {} end
        keys[#keys + 1] = k
        walk(list, scope, keys, r, d)
        keys[#keys] = nil
        if made and next(r) ~= nil then raw[k] = r end
    end
    local names = {}
    for k in pairs(raw) do names[#names + 1] = k end
    for k in pairs(defaults or {}) do names[#names + 1] = k end
    for _, k in ipairs(names) do into(k) end
end

local function putAside(profile)
    local g, list = profile.general, {}
    for key, value in pairs(OWN) do
        if g[key] ~= value then aside(list, "general", {}, g, key, value) end
    end
    if type(g.palette) == "table" and next(g.palette) ~= nil then aside(list, "general", {}, g, "palette", {}) end
    for _, mod in DUI.Modules() do
        local raw = profile.modules[mod.name]
        if type(raw) ~= "table" then raw = {}; profile.modules[mod.name] = raw end
        walk(list, mod.name, {}, raw, mod.defaults)
    end
    g.classicWas = list
end

local function bringBack(profile)
    local list = profile.general.classicWas
    profile.general.classicWas = nil
    for _, e in ipairs(list) do
        local t = e.scope == "general" and profile.general or profile.modules[e.scope]
        for i = 1, #e.path - 1 do t = type(t) == "table" and t[e.path[i]] or nil end
        if type(t) == "table" then
            local key = e.path[#e.path]
            t[key] = e.value
            -- (General's defaults are filled in already.)
            if e.value == nil and e.scope == "general" then t[key] = DUI.DB.Copy(DUI.DB.GENERAL_DEFAULTS[key]) end
        end
    end
end

-- A switch's pill when it's on.
Gilt.PILL_ON = { 0.55, 0.37, 0.18 }
-- The name "Daylight UI" in text, light gold to bronze (0 to 255).
Gilt.SWEEP = { { 242, 200, 124 }, { 186, 136, 75 } }

-- At login, once the character's profile is known and before any module reads its settings.
function Gilt.Start()
    if on then return end
    local profile = DUI.DB.Active()
    local g = profile.general
    if g.classicTheme ~= true then
        if type(g.classicWas) == "table" then bringBack(profile) end
        return
    end
    if type(g.classicWas) ~= "table" then putAside(profile) end
    on = true
    -- Each section of the options has a color of its own: all gold here.
    for id in pairs(DUI.OptionsTheme and DUI.OptionsTheme.SECTIONS or {}) do COLORS["options.section." .. id] = COLORS.accent end
    DUI.Palette.SetBase(COLORS)
    Style.BRAND_SHAPE = { { 0.95, 0.76, 0.46 }, { 0.56, 0.41, 0.23 } }
    Style.BRAND_MID = COLORS.accent
    for s in Style.Shells() do Style.LayoutShell(s) end
end

-- ---------------------------------------------------------------------
-- Where each piece lies in the images. The same walk as make_gilt.py.
-- ---------------------------------------------------------------------

Gilt.THICK, Gilt.ROUND = 14, 24
Gilt.EDGE_W, Gilt.EDGE_H = 128, 512
Gilt.SIDE_W, Gilt.SIDE_H = 256, 128
Gilt.CORNER_W, Gilt.CORNER_H = 512, 512
local PAD = 2

function Gilt.MaxRound(n) return math.min(Gilt.ROUND, math.floor(3.4 * (n + 2) + 0.999)) end

local stripAt, allStrips = {}, 0
for n = 1, Gilt.THICK do
    stripAt[n] = allStrips + PAD
    allStrips = allStrips + n + 2 * PAD
end

local cornerAt = {}
do
    local x, y, tall = 0, 0, 0
    for n = 1, Gilt.THICK do
        cornerAt[n] = {}
        for r = 0, Gilt.MaxRound(n) do
            local K = math.max(n, r)
            local w = 2 * (K + 2)
            if x + w > Gilt.CORNER_W then x, y, tall = 0, y + tall, 0 end
            cornerAt[n][r] = { x + 1, y + 1, K }
            x, tall = x + w, math.max(tall, K + 2)
        end
    end
end

-- A straight piece n pixels thick: left, top, right, bottom in its image.
-- The ends of a strip are left out, where its neighbor would bleed in.
function Gilt.EdgeCoords(key, n)
    local a = stripAt[n]
    if key == "TOP" then return 2 / 128, a / Gilt.EDGE_H, 126 / 128, (a + n) / Gilt.EDGE_H end
    if key == "BOTTOM" then
        a = a + allStrips
        return 2 / 128, a / Gilt.EDGE_H, 126 / 128, (a + n) / Gilt.EDGE_H
    end
    local l, r = a / Gilt.SIDE_W, (a + n) / Gilt.SIDE_W
    if key == "RIGHT" then l, r = r, l end
    return l, 2 / 128, r, 126 / 128
end

-- A corner of a border n pixels thick, rounded by r, for SetTexCoord, and its
-- size in pixels. from: only its part past that many pixels from both outer sides
-- (the cap that lies over a frame's contents).
function Gilt.CornerCoords(key, n, r, from)
    local at = cornerAt[n][math.min(r, Gilt.MaxRound(n))]
    local x, y, K = at[1], at[2], at[3]
    from = math.min(from or 0, K)
    local top = key == "TOPLEFT" or key == "TOPRIGHT"
    if not top then x = x + K + 2 end
    local l, rr = (x + from) / Gilt.CORNER_W, (x + K) / Gilt.CORNER_W
    local t, b = y + from, y + K
    if not top then t, b = y, y + K - from end
    if key == "TOPRIGHT" or key == "BOTTOMRIGHT" then l, rr = rr, l end
    return l, rr, t / Gilt.CORNER_H, b / Gilt.CORNER_H, K
end

-- ---------------------------------------------------------------------
-- A shell's border
-- ---------------------------------------------------------------------

-- How a shell shows its metal: "rim" (on the heavy border's band), "line" (the
-- whole of a border that has no band, as with Heavy border off), "thin" (one flat
-- color, under three pixels) or nil (no border).
function Gilt.Level(s, borderPx, heavy)
    if not on or s.opts.noBorder then return nil end
    if heavy and not s.lean then return "rim" end -- (a lean shell has no band)
    return borderPx >= 3 and "line" or "thin"
end

-- Picks a shell's art for a border of T pixels rounded by R (pixels too), before
-- it's laid out. Returns the level and how big a corner piece is, in pixels.
function Gilt.Fit(s, T, R, heavy)
    local level = Gilt.Level(s, T, heavy)
    s.giltLevel = level
    if level ~= "rim" and level ~= "line" then return level end
    local n, r = T, R
    if level == "rim" then n, r = T - 2, math.max(0, R - 1) end
    -- A border past the largest art shows it enlarged.
    local k = math.max(1, n / Gilt.THICK, r / Gilt.ROUND)
    s.giltN = math.max(1, math.min(Gilt.THICK, math.floor(n / k + 0.5)))
    s.giltR = math.min(Gilt.MaxRound(s.giltN), math.max(0, math.floor(r / k + 0.5)))
    return level, math.max(n, r)
end

local EDGES = { TOP = "edge", BOTTOM = "edge", LEFT = "side", RIGHT = "side" }

local function dress(tex, files, key, n, r, from)
    local kind = EDGES[key]
    if kind then
        tex:SetTexture(files[kind], "CLAMP", "CLAMP")
        local l, t, rr, b = Gilt.EdgeCoords(key, n)
        tex:SetTexCoord(l, rr, t, b)
        return
    end
    tex:SetTexture(files.corner, "CLAMP", "CLAMP")
    local l, rr, t, b = Gilt.CornerCoords(key, n, r, from)
    tex:SetTexCoord(l, rr, t, b)
end

-- Puts the art on a shell's pieces, bronze or its gray twin. Only what changed is
-- set: plates and icons are painted often.
function Gilt.Dress(s, gray)
    local level = s.giltLevel
    if level ~= "rim" and level ~= "line" then
        if s.giltWas then
            s.giltWas = nil
            Style.PlainShell(s)
        end
        return
    end
    local n, r = s.giltN, s.giltR
    gray = gray == true
    local capped = 0
    for _ in pairs(level == "rim" and s.bandCap or s.fillet) do capped = capped + 1 end
    local was = s.giltWas
    if was and was.level == level and was.n == n and was.r == r and was.gray == gray and was.capped == capped then return end
    if was and was.level ~= level then Style.PlainShell(s) end
    was = was or {}
    s.giltWas = was
    was.level, was.n, was.r, was.gray, was.capped = level, n, r, gray, capped
    local files = gray and FILES.gray or FILES.bronze
    for key, tex in pairs(level == "rim" and s.band or s.border) do dress(tex, files, key, n, r) end
    for key, tex in pairs(level == "rim" and s.bandCap or s.fillet) do dress(tex, files, key, n, r, n) end
end

-- The metal along an angled end: the side's own strip, sheared so its rows run with
-- the cut. The masks that cut the end trim it to the border.
function Gilt.DressSlant(s, gray)
    local level, geo = s.giltLevel, s.geo
    if (level ~= "rim" and level ~= "line") or not (geo and geo.angled and s.bandSlant) then return end
    local cut, refH, H, T = geo.cut or 0, geo.refH or 1, geo.H or 1, geo.T
    local unit = DUI.Pixel.Px(s, 1)
    local off = level == "rim" and unit or 0         -- how deep the art starts
    local depth = T - 2 * off
    if cut <= 0 or refH <= 0 or depth <= 0 then return end
    local slope = math.sqrt(refH * refH + cut * cut) / refH
    local perPx = s.giltN / depth / Gilt.SIDE_W
    local a = stripAt[s.giltN] / Gilt.SIDE_W
    local wide = cut + 3 * T
    local file = (gray and FILES.gray or FILES.bronze).side
    for side, tex in pairs(level == "rim" and s.bandSlant or s.slantFill) do
        if geo.angled[side] then
            local under = geo.under == side or geo.under == "both"
            -- The piece's top and bottom, down from where the cut starts.
            local top, bottom = refH - H + off, refH - off
            local function u(x, y)
                local lean = cut * (under and (1 - y / refH) or y / refH)
                return a + ((x - lean) / slope - off) * perPx
            end
            -- Cut like a picture frame: its ends run from the outer corner to the inner
            -- one, so its metal turns into the top's and bottom's with no seam.
            local bend = under and -cut / refH or cut / refH
            local function corner(y, down)
                local lean = cut * (under and (1 - y / refH) or y / refH) + off * slope
                local deep = depth + unit
                return lean, lean + deep * (slope + (down and bend or -bend)), y + (down and deep or -deep)
            end
            local ox1, ix1, iy1 = corner(top, true)
            local ox2, ix2, iy2 = corner(bottom, false)
            tex:SetTexture(file, "CLAMP", "CLAMP")
            local v0, v1 = 2 / 128, 126 / 128
            local function v(y) return v0 + (v1 - v0) * (y - top) / math.max(bottom - top, 1e-6) end
            local ut, ub = u(ox1, top), u(ox2, bottom)
            local it, ib = u(ix1, iy1), u(ix2, iy2)
            local left = side == "left"
            local sign = left and 1 or -1
            local upOut, lowOut = left and 1 or 3, left and 2 or 4
            local upIn, lowIn = left and 3 or 1, left and 4 or 2
            tex:SetVertexOffset(upOut, sign * ox1, 0)
            tex:SetVertexOffset(lowOut, sign * ox2, 0)
            tex:SetVertexOffset(upIn, sign * (ix1 - wide), top - iy1)
            tex:SetVertexOffset(lowIn, sign * (ix2 - wide), bottom - iy2)
            if left then tex:SetTexCoord(ut, v0, ub, v1, it, v(iy1), ib, v(iy2))
            else tex:SetTexCoord(it, v(iy1), ib, v(iy2), ut, v0, ub, v1) end
        end
    end
end

-- The pieces a many-colored gradient splits an edge into show the same metal.
function Gilt.DressSplit(s)
    local level = s.giltLevel
    if level ~= "rim" and level ~= "line" then return end
    local list = level == "rim" and s.band or s.border
    for _, key in ipairs({ "TOP", "BOTTOM" }) do
        for _, t in ipairs(Style.SplitPieces(list[key]) or {}) do dress(t, FILES.gray, key, s.giltN, s.giltR) end
    end
end

local function light(c) return c[1] + c[2] + c[3] end

-- The one color a rim shows: a highlight's (the brighter of its outline and band
-- colors), else the player's own border color, else the metal. The lip around it
-- stays dark, so a colored border is still one rim and not two thin lines.
function Gilt.RimColor(border, band, restBorder, restBand)
    if border and band then return light(border) > light(band) and border or band end
    if border or band then return border or band end
    return restBorder ~= Style.BORDER and restBorder or restBand
end

-- Whether a layer painted in this color is showing plain metal: the theme's own, not a
-- palette's or a picked one.
function Gilt.IsMetal(c)
    local m = Gilt.METAL
    return on and c[1] == m[1] and c[2] == m[2] and c[3] == m[3]
end

-- ---------------------------------------------------------------------
-- Everything that isn't a shell: rings, icon shapes, badges, controls
-- ---------------------------------------------------------------------

local PLAIN = { 1, 1, 1 }

-- An image of the theme's (nil with the theme off): bronze, or its gray twin.
function Gilt.File(name, gray)
    if not on then return nil end
    return MEDIA .. "gilt-" .. name .. (gray and "-gray" or "") .. ".png"
end

-- Paints tex with one of the theme's images: bronze for the metal's own color, the
-- gray twin in any other. Returns false with the theme off.
function Gilt.Paint(tex, name, c, alpha)
    if not on then return false end
    local metal = c == nil or Gilt.IsMetal(c)
    tex:SetTexture(Gilt.File(name, not metal))
    DUI.Palette.Paint(tex, "SetVertexColor", metal and PLAIN or c, alpha or 1)
    return true
end

-- Paints a filled shape (a diamond, a shield...) as a border: the whole of it with no
-- band, else its dark outline with the band in metal. border, band: a highlight's.
function Gilt.PaintShape(outer, inner, name, border, band, lit)
    if not on then return false end
    local rb, rn = Style.RestColorsOf(nil, true)
    local c = Gilt.RimColor(border, band, rb, rn)
    local metal = inner and inner:IsShown() and inner or outer
    if metal ~= outer then
        outer:SetTexture(DUI.MEDIA .. "shape-" .. name .. ".png")
        DUI.Palette.Paint(outer, "SetVertexColor", Style.BORDER, 1)
    end
    Gilt.Paint(metal, "shape-" .. name, c)
    if lit then metal:SetTexture(Gilt.File("shape-" .. name, true)) end
    return true
end

-- The ring art for a border T thick round a shape reaching half from its middle.
-- shape: nil (round), "square", "angled-l", "angled-r", "wide" or "tall".
Gilt.RINGS = { 0.05, 0.075, 0.11, 0.16, 0.23, 0.33 }   -- make_gilt_parts.py's
function Gilt.RingName(shape, T, half)
    local share, best, near = T / math.max(half, 1), 1, nil
    for i, r in ipairs(Gilt.RINGS) do
        local d = math.abs(math.log(math.max(share, 0.001) / r))
        if not near or d < near then best, near = i, d end
    end
    return "ring-" .. (shape or "round") .. "-" .. best
end

-- The four rubies on a portrait's ring, at the middle of each side. ring: its
-- half-size, how much wider it is on each side, its border and, for an angled one,
-- how far its leaning side's middle comes in (and which side).
function Gilt.Rubies(p, parent, ring)
    local set = p.rubies
    if not (on and ring) then
        for _, t in ipairs(set or {}) do t:Hide() end
        return
    end
    if not set then
        set = {}
        p.rubies = set
        for i = 1, 4 do
            set[i] = parent:CreateTexture(nil, "OVERLAY", nil, 6)
            set[i]:SetTexture(Gilt.File("ruby"))
        end
    end
    local half, wide = ring.half, ring.wide or 0
    local size = math.max(DUI.Pixel.Px(p, 6), 0.22 * half)
    local at = half - ring.T * 0.4
    local l, r = -(at + wide), at + wide
    if ring.lean == "left" then l = l + ring.leanBy elseif ring.lean == "right" then r = r - ring.leanBy end
    for i, spot in ipairs({ { 0, at }, { 0, -at }, { l, 0 }, { r, 0 } }) do
        set[i]:SetSize(size, size)
        set[i]:ClearAllPoints()
        set[i]:SetPoint("CENTER", p, "CENTER", spot[1], spot[2])
        set[i]:Show()
    end
end

-- Asks a player who was here before the theme whether to try it, once per account. New
-- players pick on the setup guide's first page instead. No changes nothing.
Gilt.ASK = true
Gilt.ASK_DELAY = 8 -- after a loading screen
Gilt.ASK_W = 560

local function previews(holder)
    if holder.themes then return end
    holder.themes = {}
    local L, W, SIZE = DUI.L, DUI.Widgets, Style.SIZE
    for i, d in ipairs({ { "theme-modern.png", L["Modern"] }, { "theme-classic.png", L["Classic"] } }) do
        local pic = holder:CreateTexture(nil, "ARTWORK")
        pic:SetTexture(DUI.MEDIA .. d[1])
        local left = i == 1
        pic:SetPoint(left and "TOPLEFT" or "TOPRIGHT", holder, left and "TOPLEFT" or "TOPRIGHT", 0, 0)
        pic:SetSize((Gilt.ASK_W - 52) / 2, (Gilt.ASK_W - 52) / 4)
        local name = W.Font(holder, W.BODY, SIZE.body, Style.INK.LABEL, "CENTER")
        name:SetPoint("TOP", pic, "BOTTOM", 0, -6)
        name:SetText(d[2])
        holder.themes[i] = pic
    end
end

function Gilt.Ask()
    local I, Root, L = DUI.Installer, DUI.DB.Root(), DUI.L
    if Root.classicAsked then return end
    if DUI:Get("general", "classicTheme") == true then Root.classicAsked = true return end
    -- The setup guide or What's new goes first: asked at a later loading screen then.
    if I.State() == nil and I.PadState() == nil or I.Needed() or DUI.InstallerUI.IsShown() then return end
    if DUI.Welcome.Running() or DUI.Welcome.Due() or IsInInstance() then return end
    DUI.Widgets.Ask({
        key = "classicTheme", width = Gilt.ASK_W, reload = true,
        text = L["Try the new Classic theme? Painted bronze on dark brown, with your settings as they are. Border and accent colors you picked come back when you switch back, any time under Look › Appearance."],
        yes = L["Try Classic"], no = L["Keep Modern"],
        preview = { height = (Gilt.ASK_W - 52) / 4 + 26, show = previews },
        onYes = function()
            Root.classicAsked = true
            DUI:Set("general", "classicTheme", true)
        end,
        onNo = function() Root.classicAsked = true end,
    })
end

DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if not Gilt.ASK or DUI.DB.Root().classicAsked then return end
    C_Timer.After(Gilt.ASK_DELAY, function()
        DUI.AfterCombat(function() DUI.SafeCall(Gilt.Ask) end, "classic theme ask")
    end)
end)
