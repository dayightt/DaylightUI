-- The border glow: the border itself lit in the glow's colors, with a tight
-- light around it in place of the shadow. With Light the border off the border
-- keeps its own colors and only the light around it is lit. Soft is the lit border and one halo;
-- Neon is brighter and wider, with a tight halo and, when its slider is
-- raised, a thin white line along the middle of the border. General picks the style for everything, and each
-- part (a unit frame piece, a bar, a window section) can follow it, switch it
-- off or wear a style, color, size and strength of its own.
--
-- The rings sit exactly where the shadow does (Style.PlaceSoftRing), and are
-- only made once a glow is on, so a shell with the glow off is drawn exactly
-- as it always was.

local _, DUI = ...
local Style = DUI.Style
local Pixel = DUI.Pixel

local Glow = {}
DUI.ShellGlow = Glow

-- Each style's own size and strength, written into the sliders when picked.
Glow.PRESETS = { soft = { px = 8, a = 0.5 }, neon = { px = 16, a = 0.6 } }
-- Neon's tight halo reaches this share of the wide one (2 px at least).
Glow.TIGHT_K = 0.23
Glow.TIGHT_MIN = 2
-- A part's own keys. Everything else (blend, the lit border, drop shadow, Neon's layers) is General's.
Glow.PART_KEYS = { "glowPart", "glowColor", "glowCustom", "glowCustom2", "glowPx", "glowAlpha" }

-- Neon's tight halo's reach in screen pixels.
function Glow.TightPx(spec)
    return math.max(Glow.TIGHT_MIN, math.floor(spec.px * Glow.TIGHT_K + 0.5))
end

-- A ring's halo (a portrait): one image for each shape, the shape solid to a
-- share of the image (its core, in percent) and fading from there to the
-- image's edge the way a frame's halo does. The one whose core is nearest
-- half / (half + reach) drawn 2 * (half + reach) across reaches exactly
-- `reach` past a ring of half-size `half`. shape: nil (round), "square",
-- "angled-l" or "angled-r".
Glow.RING_CORES = { 20, 30, 40, 50, 55, 60, 65, 70, 75, 80, 85, 90, 95 }
function Glow.RingArt(shape, half, reach)
    local want = 100 * half / math.max(half + reach, 1e-6)
    local best, gap
    for _, core in ipairs(Glow.RING_CORES) do
        local d = math.abs(core - want)
        if not gap or d < gap then best, gap = core, d end
    end
    return DUI.MEDIA .. "halo-" .. (shape or "disc") .. "-" .. best .. ".png"
end

local CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
local EDGES = { "TOP", "BOTTOM", "LEFT", "RIGHT" }
local LEFT_END = { TOPLEFT = true, BOTTOMLEFT = true, LEFT = true }
-- The halo strip is full along its bottom row: each edge turns it to face out
-- (upper left, lower left, upper right, lower right).
local EDGE_COORDS = {
    TOP = { 0, 0, 0, 1, 1, 0, 1, 1 },
    BOTTOM = { 0, 1, 0, 0, 1, 1, 1, 0 },
    LEFT = { 0, 0, 1, 0, 0, 1, 1, 1 },
    RIGHT = { 0, 1, 1, 1, 0, 0, 1, 0 },
}

local function num(v, d, lo, hi)
    if type(v) ~= "number" then v = d end
    if lo and v < lo then v = lo end
    if hi and v > hi then v = hi end
    return v
end

local function general() return DUI.DB and DUI.DB.General and DUI.DB.General() end

-- One table kept per look or part, so painting makes no garbage.
local specs = setmetatable({}, { __mode = "k" })
local function specFor(key)
    local t = specs[key]
    if not t then
        t = { one = {} }
        specs[key] = t
    end
    return t
end

-- Fills a spec: the style, colors, size and strength from `own`, the rest
-- (blend, the lit border, drop shadow, Neon's layers) from General's look g.
-- lit: the border itself is painted in the glow's colors. A look saved before
-- the switch existed has no value for it and stays lit.
local function fill(t, style, own, g)
    local neon = style == "neon"
    t.style = style
    t.px = num(own.glowPx, Glow.PRESETS[style].px, 1, 64)
    t.a = num(own.glowAlpha, Glow.PRESETS[style].a, 0, 1)
    t.color = own.glowColor or "border"
    t.custom, t.custom2 = own.glowCustom, own.glowCustom2
    t.blend = g.glowBlend == "bright" and "ADD" or "BLEND"
    t.lit = g.glowLit ~= false
    t.shadow = g.glowShadow == true
    t.core = neon and num(g.glowCore, 0, 0, 1) or 0
    t.tight = neon and num(g.glowTight, 0.6, 0, 1) or 0
    return t
end

-- What a whole look's glow is (General's, or a theme card's own table), or nil
-- when it's off.
function Glow.OfLook(look)
    if type(look) ~= "table" then return nil end
    local style = look.glow
    if style ~= "soft" and style ~= "neon" then return nil end
    return fill(specFor(look), style, look, look)
end

-- What a part's glow is, or nil. Its Border glow menu (glowPart) follows
-- General, switches it off, or picks a style with the part's own color, size
-- and strength.
function Glow.OfPart(part)
    local g = general()
    local style = type(part) == "table" and part.glowPart or nil
    if style == "off" then return nil end
    if style ~= "soft" and style ~= "neon" then return Glow.OfLook(g) end
    return fill(specFor(part), style, part, type(g) == "table" and g or part)
end

-- The part a shell belongs to: the table its owner named (opts.glowFrom: a
-- unit frame piece, a bar; or a function giving it), else its section's own settings, whether or not
-- that section wears the global style. nil: it just follows General.
-- A look with no scope (a theme card drawing a theme) comes back as `whole`.
local function partOf(o)
    local from = o.glowFrom
    if type(from) == "function" then from = from() end
    if type(from) == "table" then return from end
    local look = o.look or (type(o.window) == "string" and o.window) or nil
    if look == nil then return nil end
    if type(look) == "table" and look[1] == nil then return nil, look end
    local scope, path = Style.LookPath(look)
    local t = scope and DUI:Get(scope, path)
    if type(t) == "table" then return t end
    return nil
end

-- The glow a shell draws, or nil. A frame drawn with no shadow at all (bag
-- slots, chat bubbles, the data bar) gets none, nor one its owner keeps plain
-- (opts.glowOff: the buttons of a bar whose background wears the glow), nor
-- one inside a window: the window wears the glow, its cards stay plain.
function Glow.Of(s)
    local o = s and s.opts
    if not o or o.glowOff == true or s.glowInside then return nil end
    local part, whole = partOf(o)
    -- A named part that picked Soft or Neon itself glows with its shadow off too.
    if o.shadowAlpha == 0 and not (o.glowFrom and part and (part.glowPart == "soft" or part.glowPart == "neon")) then
        return nil
    end
    if whole then return Glow.OfLook(whole) end
    if part then return Glow.OfPart(part) end
    return Glow.OfLook(general())
end

-- The glow of a join-shaped set painted with shell s (a portrait's ring): its
-- own part when its owner named one (set.glowFrom), else the shell's.
function Glow.OfJoin(j, s)
    if type(j.glowFrom) == "table" then return Glow.OfPart(j.glowFrom) end
    return Glow.Of(s)
end

-- Whether a shell sits inside a Daylight UI window (and isn't one itself).
-- A piece its owner named a part for (opts.glowFrom) has a Border glow of its
-- own and is never one of a window's cards.
-- Worked out when it is laid out with a glow on, never while painting.
local function insideWindow(s)
    if s.opts.window or s.lean or s.opts.glowFrom then return false end
    local owner = s:GetParent()
    local parent = owner and owner:GetParent()
    return parent ~= nil and Style.WindowSlotOf(parent) ~= nil
end

-- The lit border's two ends for a shell at rest ({ r, g, b } each, the same
-- table for one color), or nil: no glow, Light the border off, or a highlight
-- on the shell (a hover, a selection, aggro), which shows in its own color.
function Glow.Lit(s)
    local spec = Glow.Of(s)
    if not (spec and spec.lit) then return nil end
    local o = s.opts
    if o.borderColor or o.bandColor or o.borderPair then return nil end
    -- (litOver: the border's colors part way through a fuse, Glow.Fuse.)
    return Glow.Colors(spec, s, o.litOver or o.glowOver)
end

local function isColor(c)
    return type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number"
end

-- One color as both ends, in the spec's own table.
local function single(spec, r, g, b)
    local one = spec.one
    one[1], one[2], one[3] = r, g, b
    return one, one
end

local function accentEnds(spec)
    local lo, hi = Style.AccentPair()
    if lo then return lo, hi end
    return single(spec, Style.Accent())
end

local function classToken()
    local _, token = UnitClass("player")
    if token == nil or DUI.IsSecret(token) or type(token) ~= "string" then return nil end
    return token
end

-- A gradient's middle while Gradients are off (General > Gradients).
local function maybeFlat(spec, lo, hi)
    if DUI.Gradients and DUI.Gradients.Flat() then
        return single(spec, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2, (lo[3] + hi[3]) / 2)
    end
    return lo, hi
end

-- A gradient pair (a class, a reaction) as the glow draws it: its dark end
-- lifted toward the light one like the class gradient accent's, so that end
-- still glows. The same tables are kept until the pair's numbers change.
local unitPairs = {}
local function unitPair(key)
    local G = DUI.Gradients
    if not G or type(key) ~= "string" or key == "FALLBACK" or not G.Has(key) then return nil end
    local lo, hi = G.RGB(key)
    local c = unitPairs[key]
    local raw = c and c.raw
    if not c or raw[1] ~= lo[1] or raw[2] ~= lo[2] or raw[3] ~= lo[3]
        or raw[4] ~= hi[1] or raw[5] ~= hi[2] or raw[6] ~= hi[3] then
        local k = Style.CLASS_LIFT
        c = { raw = { lo[1], lo[2], lo[3], hi[1], hi[2], hi[3] },
              lo = { lo[1] + (hi[1] - lo[1]) * k, lo[2] + (hi[2] - lo[2]) * k, lo[3] + (hi[3] - lo[3]) * k },
              hi = { hi[1], hi[2], hi[3] } }
        unitPairs[key] = c
    end
    return c
end

-- The glow's two ends ({ r, g, b } each, left and right; the same table for
-- one color). Never written into. over: a color its owner lights it in for
-- now, whatever the Glow color (a unit frame's red in a fight), or a pair
-- of them ({ lo =, hi = }).
function Glow.Colors(spec, s, over)
    if isColor(over) then return over, over end
    if type(over) == "table" and isColor(over.lo) and isColor(over.hi) then return over.lo, over.hi end
    local mode = spec.color
    if mode == "accent" then return accentEnds(spec) end
    -- The unit's own pair: its owner names the pair (opts.glowKey, a key of
    -- DUI.Gradients or a function giving one). Unknown, it glows in the accent.
    if mode == "unit" then
        local key = s and s.opts and s.opts.glowKey
        if type(key) == "function" then key = key() end
        local c = unitPair(key)
        if c then return maybeFlat(spec, c.lo, c.hi) end
        return accentEnds(spec)
    end
    if mode == "class" then
        local token = classToken()
        local r, g, b
        if token then r, g, b = Style.ClassColor(token) end
        if r then return single(spec, r, g, b) end
        return accentEnds(spec)
    end
    if mode == "classGradient" then
        local c = classToken() and Style.ClassPair()
        if c then return maybeFlat(spec, c.lo, c.hi) end
        return accentEnds(spec)
    end
    if mode == "daylight" then
        return maybeFlat(spec, Style.GRADIENT_SHAPE[1], Style.GRADIENT_SHAPE[2])
    end
    if mode == "custom" then
        if isColor(spec.custom) then return spec.custom, spec.custom end
        return accentEnds(spec)
    end
    if mode == "custom2" then
        if isColor(spec.custom) and isColor(spec.custom2) then return spec.custom, spec.custom2 end
        return accentEnds(spec)
    end
    -- Match the border: a highlight on the shell first (hover, selection,
    -- aggro), then the border's own sweep, then its color. Daylight UI's own
    -- dark outline would glow black, so it glows in the accent.
    if not s then return accentEnds(spec) end
    local o = s.opts
    if CreateColor and type(o.borderPair) == "table" then return o.borderPair[1], o.borderPair[2] end
    if isColor(o.borderColor) then return o.borderColor, o.borderColor end
    local look = o.colorsFrom or Style.ShellLook(s)
    local _, sweepBorder, sweepBand = Style.ShellSweeps(s)
    local pair = sweepBorder or sweepBand
    if pair then return pair[1], pair[2] end
    local bc = type(look) == "table" and look.borderColor
    if bc == "accent" or bc == "class" or bc == "custom" then
        local rb = Style.RestColors(s)
        return rb, rb
    end
    return accentEnds(spec)
end

-- A ring's eight textures on the shell, under its border, in the halo art.
-- uncut: a frame that draws its own border (a plate's body), never cut.
local function makeRing(s, uncut)
    local art = Style.SHELL_ART.HALO
    local set = {}
    for _, k in ipairs(CORNERS) do
        -- (The placement gives each corner its art: it depends on the reach.)
        set[k] = s:CreateTexture(nil, "BACKGROUND", nil, -8)
    end
    for _, k in ipairs(EDGES) do
        local t = s:CreateTexture(nil, "BACKGROUND", nil, -8)
        t:SetTexture(art.edge, "CLAMP", "CLAMP")
        t:SetTexCoord(unpack(EDGE_COORDS[k]))
        set[k] = t
    end
    -- A cut corner (Style.CutShell) cuts the ring with the shadow.
    local cut = not uncut and Style.GetCut(s:GetParent()) or 0
    if cut > 0 then Style.CutCorner(s:GetParent(), cut, set.BOTTOM, set.RIGHT, set.BOTTOMRIGHT) end
    return set
end
Glow.MakeRing = makeRing

-- The core line: 1 px white along the middle of the border, on the border's
-- own layer above the band.
local function makeCore(s)
    local set = {}
    for _, k in ipairs(EDGES) do
        local t = s:CreateTexture(nil, "BORDER", nil, 4)
        t:SetTexture("Interface\\Buttons\\WHITE8x8")
        set[k] = t
    end
    for _, k in ipairs(CORNERS) do set[k] = s:CreateTexture(nil, "BORDER", nil, 4) end
    local cut = Style.GetCut(s:GetParent())
    if cut > 0 then Style.CutCorner(s:GetParent(), cut, set.BOTTOM, set.RIGHT, set.BOTTOMRIGHT) end
    return set
end

local function hideSet(set)
    if not set then return end
    for _, t in pairs(set) do Style.ShowEdge(t, false) end
end

local NONE = {}
-- Every texture of a shell's glow (a shell style hiding "shadow" hides them).
function Glow.Pieces(s, out)
    local g = s.glow
    if not g then return out end
    for _, name in ipairs({ "wide", "tight", "alarm", "alarmTight", "core" }) do
        for _, t in pairs(g[name] or {}) do
            out[#out + 1] = t
            for _, piece in ipairs(Style.EdgePieces(t) or NONE) do out[#out + 1] = piece end
        end
    end
    return out
end

-- Masks a ring's textures wear (a fuse's copies), for pieces made later.
local ringMasks = setmetatable({}, { __mode = "k" })

-- A ring's top or bottom through three or more colors, in the same pieces the
-- border's edges are split into.
local function paintStops(set, k, stops, a, blend)
    local pieces, made = Style.PaintEdge(set[k], stops, a, Style.SHELL_ART.HALO.edge, EDGE_COORDS[k])
    for _, t in ipairs(pieces) do
        t:SetBlendMode(blend)
        if made then
            for _, m in ipairs(ringMasks[set] or NONE) do t:AddMaskTexture(m) end
        end
    end
end

-- Paints one ring: each side its end of the pair, the top and bottom running
-- across. lo == hi paints one color. stops: the colors the top and bottom run
-- through when there are more than the two ends (Style.StopsBetween).
local function paintRing(set, lo, hi, a, blend, stops)
    for k, t in pairs(set) do
        if k == "TOP" or k == "BOTTOM" then
            if stops and lo ~= hi then
                paintStops(set, k, stops, a, blend)
            else
                -- Clear under its pieces until now: its own strength back.
                if Style.JoinEdge(t) then t:SetVertexColor(1, 1, 1, a) end
                if lo == hi then
                    t:SetVertexColor(lo[1], lo[2], lo[3], a)
                else
                    Style.Gradient(t, "HORIZONTAL", lo[1], lo[2], lo[3], a, hi[1], hi[2], hi[3], a)
                end
            end
        else
            local c = LEFT_END[k] and lo or hi
            t:SetVertexColor(c[1], c[2], c[3], a)
        end
        t:SetBlendMode(blend)
    end
end
Glow.PaintRing = paintRing

-- One texture of baked art (a shaped button's ring, a portrait's): swept left
-- to right across the pair, or one color.
function Glow.PaintOne(tex, lo, hi, a)
    if lo == hi or not CreateColor then
        tex:SetVertexColor(lo[1], lo[2], lo[3], a)
    else
        Style.Gradient(tex, "HORIZONTAL", lo[1], lo[2], lo[3], a, hi[1], hi[2], hi[3], a)
    end
end

-- Colors only, no layout: after a highlight, a color or strength change.
function Glow.Paint(s)
    local g = s and s.glow
    if not g or not g.on then return end
    local spec = Glow.Of(s)
    if not spec then return end
    local lo, hi = Glow.Colors(spec, s, s.opts.glowOver)
    local stops = Style.StopsBetween(lo, hi)
    paintRing(g.wide, lo, hi, spec.a, spec.blend, stops)
    if g.tight and spec.tight > 0 then paintRing(g.tight, lo, hi, spec.tight, spec.blend, stops) end
    if g.core then
        for _, t in pairs(g.core) do
            t:SetVertexColor(1, 1, 1, spec.core)
            t:SetBlendMode("BLEND")
        end
    end
    Glow.PaintAlarm(s, spec)
end

-- Neon's core line on the middle of the border's colored layer: the band's
-- middle on a heavy border, else the outline's. Whole pixels, so it stays one
-- crisp pixel.
local function layoutCore(s, g, geo)
    local one = Pixel.Px(s, 1)
    local T, R, angled = geo.T, geo.R, geo.angled
    local d
    if Style.IsHeavy(s) then
        local Tb = math.max(0, T - 2 * one)
        d = one + math.floor(math.max(0, Tb / one - 1) / 2 + 1e-6) * one
    else
        d = math.floor(math.max(0, T / one - 1) / 2 + 1e-6) * one
    end
    local c = g.core
    local rc = R - d          -- the core's curve, outside edge
    local round = rc > one + 1e-6
    local H = geo.H or 1
    local cut = geo.cut or 0
    for _, key in ipairs(CORNERS) do
        local t = c[key]
        local sharp = angled[(key:find("LEFT") and "left" or "right")]
        if round and not sharp then
            Style.RingCorner(t, key, rc - one, Style.SHELL_ART.CORNER)
            local sx = key:find("LEFT") and d or -d
            local sy = key:find("TOP") and -d or d
            t:ClearAllPoints()
            t:SetSize(rc, rc)
            t:SetPoint(key, s, key, sx, sy)
            t:Show()
        else
            t:Hide()
        end
    end
    -- How far in from each end the top and bottom run: past the corner's curve
    -- at a square end, to where the cut crosses the line at an angled one.
    local function stop(side, edge)
        if angled[side] then
            local under = geo.under ~= nil and (geo.under == side or geo.under == "both")
            local atTop = edge == "TOP"
            -- The cut is widest at the bottom (at the top when it leans under).
            local share = (atTop ~= under) and (d / H) or (1 - d / H)
            return cut * share + d
        end
        return round and R or d
    end
    local L, Rt = stop("left", "TOP"), stop("right", "TOP")
    c.TOP:ClearAllPoints()
    c.TOP:SetPoint("TOPLEFT", s, "TOPLEFT", L, -d)
    c.TOP:SetPoint("TOPRIGHT", s, "TOPRIGHT", -Rt, -d)
    c.TOP:SetHeight(one)
    L, Rt = stop("left", "BOTTOM"), stop("right", "BOTTOM")
    c.BOTTOM:ClearAllPoints()
    c.BOTTOM:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", L, d)
    c.BOTTOM:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -Rt, d)
    c.BOTTOM:SetHeight(one)
    local v = round and R or (d + one)
    c.LEFT:ClearAllPoints()
    c.LEFT:SetPoint("TOPLEFT", s, "TOPLEFT", d, -v)
    c.LEFT:SetPoint("BOTTOMLEFT", s, "BOTTOMLEFT", d, v)
    c.LEFT:SetWidth(one)
    c.RIGHT:ClearAllPoints()
    c.RIGHT:SetPoint("TOPRIGHT", s, "TOPRIGHT", -d, -v)
    c.RIGHT:SetPoint("BOTTOMRIGHT", s, "BOTTOMRIGHT", -d, v)
    c.RIGHT:SetWidth(one)
    c.TOP:Show(); c.BOTTOM:Show()
    c.LEFT:SetShown(not angled.left)
    c.RIGHT:SetShown(not angled.right)
end

-- Called at the end of every shell layout, after the shadow is placed.
function Glow.Layout(s, geo)
    local g = s.glow
    -- Checked only while some glow could show: a parent walk per layout is not
    -- free, and with every glow off no shell needs it.
    s.glowInside = nil
    local spec = Glow.Of(s)
    if spec and insideWindow(s) then
        s.glowInside = true
        spec = nil
    end
    -- A small icon's shell (lean) is lit along its line and gets no halo.
    if not spec or s.lean then
        if g then
            g.on = false
            hideSet(g.wide); hideSet(g.tight); hideSet(g.core)
            hideSet(g.alarm); hideSet(g.alarmTight)
        end
        return
    end
    if not (g and g.wide) then
        g = g or {}
        g.wide = makeRing(s)
        s.glow = g
    end
    g.on = true
    local art = Style.SHELL_ART.HALO
    Style.PlaceSoftRing(s, g.wide, Pixel.Px(s, spec.px), geo, art)
    -- Neon's tight halo.
    if spec.tight > 0 then
        if not g.tight then g.tight = makeRing(s) end
        local px = Glow.TightPx(spec)
        Style.PlaceSoftRing(s, g.tight, Pixel.Px(s, px), geo, art)
    else
        hideSet(g.tight)
    end
    -- Neon's core line, on a border that shows.
    local border = not s.opts.noBorder and (geo.T or 0) > 0
        and (s.opts.borderAlpha or Style.ShellLook(s).borderAlpha or 1) > 0
    if spec.core > 0 and border then
        if not g.core then g.core = makeCore(s) end
        layoutCore(s, g, geo)
    else
        hideSet(g.core)
    end
    -- A frame whose border aggro may color from a secret flag gets its alarm
    -- rings now, out of the fight (Glow.FromBoolean).
    if s.opts.glowAlarm and not g.alarm and spec.color == "border" and not DUI.Restricted() then
        g.alarm, g.alarmTight = makeRing(s), makeRing(s)
    end
    if g.alarm then Glow.LayoutAlarm(s, g, spec, geo) end
    -- The glow takes the shadow's place, unless the player keeps both. (The
    -- shell paints the colors right after: Style.PaintShellColors.)
    if not spec.shadow then hideSet(s.shadow) end
end

-- A fuse: a new glow color runs along a shell from one side, like a lit
-- fuse (a unit frame lighting up red in a fight). Copies of its rings draw it,
-- the new colors behind the front and the old ahead, each masked to its side
-- of the front by a soft-edged mask that moves with it; a spark lights the
-- stretch just behind. The shell's own rings wait hidden until Glow.FuseEnd.
Glow.FUSE_SPARK = { 1, 0.925, 0.784 }
Glow.FUSE_EDGE = 20 / 512           -- the masks' soft edge, a share of their width
Glow.FUSE_BAND = 0.14               -- the spark's stretch, a share of the shell's width
local FUSE_MASK = { [1] = DUI.MEDIA .. "mask-fuse-l.png", [-1] = DUI.MEDIA .. "mask-fuse-r.png" }
local FUSE_RINGS = { "newWide", "newTight", "oldWide", "oldTight", "spark" }

local function maskedRing(s, a, b)
    local set = makeRing(s)
    ringMasks[set] = { a, b }
    for _, t in pairs(set) do
        t:AddMaskTexture(a)
        if b then t:AddMaskTexture(b) end
        t:Hide()
    end
    return set
end

-- A copy shows the pieces its ring shows (a cut or angled end hides some).
local function shownLike(f, set, from, on)
    for k, t in pairs(set) do
        Style.ShowEdge(t, on and from ~= nil and from[k] ~= nil and f.shown[from[k]] == true)
    end
end

-- The middle colors of a pair handed to a fuse. The run keeps copies of the
-- shell's own colors, so they are known by their numbers.
local function fuseStops(spec, s, lo, hi)
    local ownLo, ownHi = Glow.Colors(spec, s, nil)
    for i = 1, 3 do
        if ownLo[i] ~= lo[i] or ownHi[i] ~= hi[i] then return nil end
    end
    return Style.StopsBetween(ownLo, ownHi)
end

-- Readies a fuse on shell s running toward dir (1 rightward, -1 leftward):
-- bLo/bHi the pair behind the front, aLo/aHi ahead. False when the shell has
-- no glow showing to run along, or the client picks its colors from a secret
-- flag.
function Glow.FuseStart(s, dir, bLo, bHi, aLo, aHi)
    local g = s and s.glow
    local spec = g and g.on and s.geo and Glow.Of(s)
    if not spec or type(g.flag) ~= "nil" then return false end
    local f = s.fuse
    if not f then
        f = { behind = s:CreateMaskTexture(), ahead = s:CreateMaskTexture(), trail = s:CreateMaskTexture() }
        f.newWide, f.newTight = maskedRing(s, f.behind), maskedRing(s, f.behind)
        f.oldWide, f.oldTight = maskedRing(s, f.ahead), maskedRing(s, f.ahead)
        f.spark = maskedRing(s, f.behind, f.trail)
        s.fuse = f
    end
    dir = dir == -1 and -1 or 1
    f.dir, f.on = dir, true
    f.behind:SetTexture(FUSE_MASK[dir], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    f.ahead:SetTexture(FUSE_MASK[-dir], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    f.trail:SetTexture(FUSE_MASK[-dir], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    local art, px = Style.SHELL_ART.HALO, Pixel.Px(s, spec.px)
    local tight = spec.tight > 0 and g.tight ~= nil
    for _, k in ipairs(FUSE_RINGS) do
        local wide = k ~= "newTight" and k ~= "oldTight"
        if wide or tight then
            Style.PlaceSoftRing(s, f[k], wide and px or Pixel.Px(s, Glow.TightPx(spec)), s.geo, art)
        end
    end
    local bStops, aStops = fuseStops(spec, s, bLo, bHi), fuseStops(spec, s, aLo, aHi)
    paintRing(f.newWide, bLo, bHi, spec.a, spec.blend, bStops)
    paintRing(f.oldWide, aLo, aHi, spec.a, spec.blend, aStops)
    if tight then
        paintRing(f.newTight, bLo, bHi, spec.tight, spec.blend, bStops)
        paintRing(f.oldTight, aLo, aHi, spec.tight, spec.blend, aStops)
    end
    f.shown = f.shown or {}
    for _, set in ipairs({ g.wide, g.tight }) do
        for _, t in pairs(set or {}) do
            if t:IsShown() then f.shown[t] = true end
        end
    end
    shownLike(f, f.newWide, g.wide, true); shownLike(f, f.oldWide, g.wide, true)
    shownLike(f, f.spark, g.wide, true)
    shownLike(f, f.newTight, g.tight, tight); shownLike(f, f.oldTight, g.tight, tight)
    f.reach = px + Pixel.Px(s, 4)
    f.a, f.blend = spec.a, spec.blend
    return true
end

-- A shell's width (it fills its frame, which knows it before it's drawn).
function Glow.Width(s)
    local w = s:GetWidth()
    if type(w) ~= "number" or w <= 0 then
        local owner = s:GetParent()
        w = owner and owner:GetWidth()
    end
    return type(w) == "number" and w or 0
end

local function placeMask(m, s, c, half, reach)
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", s, "TOPLEFT", c - half, reach)
    m:SetPoint("BOTTOMRIGHT", s, "BOTTOMLEFT", c + half, -reach)
end

-- Moves the front to x (the shell's own units from its left edge); spark
-- (0 to 1) lights the stretch behind it.
function Glow.FuseAt(s, x, spark)
    local f, g = s and s.fuse, s and s.glow
    if not (f and f.on and g) then return end
    -- A layout while the fuse runs shows the shell's rings again.
    for _, set in ipairs({ g.wide, g.tight }) do
        for _, t in pairs(set or {}) do
            if t:IsShown() then
                f.shown[t] = true
                Style.ShowEdge(t, false)
            end
        end
    end
    local w = Glow.Width(s)
    local half = w * 1.2 + 2 * f.reach + 8
    local edge = Glow.FUSE_EDGE * 2 * half
    local dir = f.dir
    placeMask(f.behind, s, x, half, f.reach)
    placeMask(f.ahead, s, x + dir * edge, half, f.reach)
    placeMask(f.trail, s, x - dir * Glow.FUSE_BAND * w, half, f.reach)
    f.x = x
    local c = Glow.FUSE_SPARK
    paintRing(f.spark, c, c, f.a * math.max(0, math.min(1, spark or 0)), "ADD")
end

-- The fuse is done: the copies go and the shell's own rings come back, painted
-- in whatever its colors now are.
function Glow.FuseEnd(s)
    local f, g = s and s.fuse, s and s.glow
    if not (f and f.on) then return end
    f.on, f.x = false, nil
    for _, k in ipairs(FUSE_RINGS) do hideSet(f[k]) end
    for t in pairs(f.shown or {}) do Style.ShowEdge(t, true) end
    f.shown = nil
    if g and not g.on then hideSet(g.wide); hideSet(g.tight) end
end

-- A shell whose border color the client picks from a secret flag (aggro in a
-- boss fight): the glow can't read it either, so a second ring in the alarm
-- color is laid over the first and the client picks which one shows.
function Glow.LayoutAlarm(s, g, spec, geo)
    local art = Style.SHELL_ART.HALO
    Style.PlaceSoftRing(s, g.alarm, Pixel.Px(s, spec.px), geo, art)
    if g.alarmTight then
        if spec.tight > 0 then
            local px = Glow.TightPx(spec)
            Style.PlaceSoftRing(s, g.alarmTight, Pixel.Px(s, px), geo, art)
        else
            hideSet(g.alarmTight)
        end
    end
end

local function eachAlpha(set, flag, on, off)
    if not set then return end
    for _, t in pairs(set) do
        -- An edge in pieces is clear itself; the pieces are what shows.
        local pieces = Style.SplitPieces(t)
        if pieces then
            for _, piece in ipairs(pieces) do piece:SetAlphaFromBoolean(flag, on, off) end
        elseif t.SetAlphaFromBoolean then
            t:SetAlphaFromBoolean(flag, on, off)
        end
    end
end

-- The alarm ring's color and which ring the flag shows. Only on Match the
-- border: any other glow color ignores highlights.
function Glow.PaintAlarm(s, spec)
    local g = s.glow
    if not (g and g.alarm) then return end
    local flag = g.flag
    if type(flag) == "nil" or spec.color ~= "border" then
        hideSet(g.alarm); hideSet(g.alarmTight)
        return
    end
    -- A texture has one alpha (the vertex color's is the same number), so the
    -- flag picks between the glow's own strength and none.
    local c = g.alarmColor
    paintRing(g.alarm, c, c, spec.a, spec.blend)
    for k, t in pairs(g.alarm) do t:SetShown(g.wide[k]:IsShown()) end
    eachAlpha(g.wide, flag, 0, spec.a)
    eachAlpha(g.alarm, flag, spec.a, 0)
    if g.alarmTight and g.tight and spec.tight > 0 then
        paintRing(g.alarmTight, c, c, spec.tight, spec.blend)
        for k, t in pairs(g.alarmTight) do t:SetShown(g.tight[k]:IsShown()) end
        eachAlpha(g.tight, flag, 0, spec.tight)
        eachAlpha(g.alarmTight, flag, spec.tight, 0)
    elseif g.alarmTight then
        hideSet(g.alarmTight)
    end
end

-- The secret flag's color: the resting ring shows while it's false, the alarm
-- ring while it's true. The alarm ring is made the first time, never while
-- restricted (a fight): until then the glow just keeps its resting colors.
function Glow.FromBoolean(s, flag, color)
    local g = s and s.glow
    if not (g and g.on) then return end
    local spec = Glow.Of(s)
    if not spec or spec.color ~= "border" then return end
    if not g.alarm then
        if DUI.Restricted() then return end
        Glow.PrepareAlarm(s)
    end
    g.flag, g.alarmColor = flag, color
    Glow.PaintAlarm(s, spec)
end

-- Makes the alarm rings ahead of a fight (a raid tile laid out with the glow on).
function Glow.PrepareAlarm(s)
    local g = s and s.glow
    if not (g and g.on) or g.alarm or DUI.Restricted() then return end
    local spec = Glow.Of(s)
    if not spec or spec.color ~= "border" then return end
    g.alarm = makeRing(s)
    g.alarmTight = makeRing(s)
    hideSet(g.alarm); hideSet(g.alarmTight)
    if s.geo then Glow.LayoutAlarm(s, g, spec, s.geo) end
    hideSet(g.alarm); hideSet(g.alarmTight)
end

-- Back to plain colors: the flag is dropped and the resting ring shows.
function Glow.ClearBoolean(s)
    local g = s and s.glow
    if not g or type(g.flag) == "nil" then return end
    g.flag = nil
    local spec = Glow.Of(s)
    if spec then Glow.PaintAlarm(s, spec) end
end

-- Shells the global repaint leaves alone (aura buttons the client owns,
-- Style.Untrack): a glow setting change reaches them here, once restrictions
-- lift, and only those whose glow is changing.
local untracked = setmetatable({}, { __mode = "k" })

local NO_COLOR = {}
local function note(seen, i, v)
    if seen[i] == v then return false end
    seen[i] = v
    return true
end

-- Records what a shell's glow is now, and says whether that differs from the
-- last time it was asked.
local function glowMoved(s)
    local spec = Glow.Of(s)
    local seen = s.glowSeen
    if not seen then
        seen = {}
        s.glowSeen = seen
    end
    if not spec then return note(seen, 1, false) end
    local c1 = type(spec.custom) == "table" and spec.custom or NO_COLOR
    local c2 = type(spec.custom2) == "table" and spec.custom2 or NO_COLOR
    local moved = note(seen, 1, spec.style)
    moved = note(seen, 2, spec.px) or moved
    moved = note(seen, 3, spec.a) or moved
    moved = note(seen, 4, spec.color) or moved
    moved = note(seen, 5, spec.blend) or moved
    moved = note(seen, 6, spec.shadow) or moved
    moved = note(seen, 7, spec.core) or moved
    moved = note(seen, 8, spec.tight) or moved
    for i = 1, 3 do
        moved = note(seen, 8 + i, c1[i]) or moved
        moved = note(seen, 11 + i, c2[i]) or moved
    end
    moved = note(seen, 15, spec.lit) or moved
    return moved
end

function Glow.Untracked(s)
    untracked[s] = true
    glowMoved(s)
end

local GLOW_KEYS = {}
for _, k in ipairs({ "glow", "glowPart", "glowColor", "glowCustom", "glowCustom2", "glowPx", "glowAlpha", "glowBlend",
                     "glowLit", "glowShadow", "glowCore", "glowTight" }) do GLOW_KEYS[k] = true end

local function relayUntracked()
    for s in pairs(untracked) do
        if glowMoved(s) then DUI.SafeCall(Style.LayoutShell, s) end
    end
end

-- A slider held down writes its setting at every step, many times a frame, and
-- laying out every aura button's border at each one froze the game. So a
-- General change waits for the style repaint (which itself waits for the
-- slider to be let go), and a part's change is paced like the modules are.
local generalMoved, queued = false, false
local function relaySoon()
    if queued then return end
    queued = true
    local held = DUI.Options and DUI.Options.sliderHeld
    C_Timer.After(held and DUI.HELD_EVERY or 0, function()
        queued = false
        DUI.AfterRestrictions(relayUntracked, "glow:untracked")
    end)
end

DUI.On("SettingChanged", function(scope, path)
    if type(path) ~= "string" or next(untracked) == nil then return end
    local key = path:match("([^%.]+)$")
    if not GLOW_KEYS[key] then return end
    if scope == "general" then
        generalMoved = true
    else
        relaySoon()
    end
end)

DUI.On("StyleChanged", function()
    if not generalMoved then return end
    generalMoved = false
    DUI.AfterRestrictions(relayUntracked, "glow:untracked")
end)
