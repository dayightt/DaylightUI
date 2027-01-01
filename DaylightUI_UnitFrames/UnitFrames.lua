-- Shared unit frame builder: a secure unit button in the core shell, with a
-- textured health bar and optional power bar. Player and target get the
-- DaylightUI silhouette: a soft angled inner end, the name in a tab above the
-- outer end and a big health number in the inner corner. Smaller frames keep
-- the name centered on the bar. Any value read from a unit may be secret, and
-- secrets only ever go into widget setters that accept them.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel = DUI.Style, DUI.Pixel

local UF = {}
ns.UF = UF

-- Each frame picks its own bar textures and fonts on its page (settings
-- <frame>.media.*, Defaults.lua; "general" follows General > Appearance).
-- UF.MEDIA[frame] = { bars = { health, power }, fonts = { name, health, power } }
-- slot ids. The cast bars (UF.MEDIA.cast[unit]), swing timer and combo points
-- have their own ({ bar, font }).
UF.MEDIA = { cast = {} }
local Media = DUI.Media
for _, k in ipairs(ns.MEDIA_FRAMES) do
    local p, m = "uf." .. k, { bars = {}, fonts = {} }
    for _, b in ipairs({ "health", "power" }) do
        m.bars[b] = p .. "." .. b
        Media.RegisterBar(m.bars[b], "UnitFrames", k .. ".media." .. b, k .. ".media." .. b .. "Back")
    end
    for _, t in ipairs({ "name", "health", "power" }) do
        m.fonts[t] = p .. ".font." .. t
        Media.RegisterSlot(m.fonts[t], "UnitFrames", k .. ".media." .. t .. "Font", "font")
    end
    -- The level badge's number, on frames that have one. With "general" it uses the name font.
    if type(ns.DEFAULTS[k].levelCircle) == "boolean" then
        m.fonts.level = p .. ".font.level"
        Media.RegisterSlot(m.fonts.level, "UnitFrames", k .. ".media.levelFont", "font", m.fonts.name)
    end
    UF.MEDIA[k] = m
end
local function barAndFont(id, key)
    Media.RegisterBar(id, "UnitFrames", key .. ".media.bar", key .. ".media.barBack")
    Media.RegisterSlot(id .. ".font", "UnitFrames", key .. ".media.font", "font")
    return { bar = id, font = id .. ".font" }
end
for _, u in ipairs({ "player", "target", "focus", "party", "boss", "arena" }) do
    if ns.DEFAULTS[u .. "Castbar"] then UF.MEDIA.cast[u] = barAndFont("uf.cast." .. u, u .. "Castbar") end
end
UF.MEDIA.swing = barAndFont("uf.swing", "swing")
-- The target's threat % tag. With "general" it uses the health font.
UF.MEDIA.target.fonts.threat = "uf.target.font.threat"
Media.RegisterSlot(UF.MEDIA.target.fonts.threat, "UnitFrames", "target.media.threatFont", "font", UF.MEDIA.target.fonts.health)

-- You as a sample (test mode, the options pages, the setup guide): a copy of
-- base with your own class and your name as the element shows it
-- (DUI.UnitName). fallbackClass is used when the class can't be read.
function UF.You(element, base, fallbackClass)
    local _, class = UnitClass("player")
    local name = DUI.UnitName("player", element)
    local s = {}
    for k, v in pairs(base) do s[k] = v end
    s.class = type(class) == "string" and class or fallbackClass
    s.name = type(name) == "string" and name or DUI.L["You"]
    s.portraitClass = s.class
    s.spec = ns.UnitSpec.Yours()
    return s
end
UF.MEDIA.combo = { bar = "uf.combo" }
Media.RegisterBar(UF.MEDIA.combo.bar, "UnitFrames", "combo.media.bar", "combo.media.barBack")
-- The personal display's bars. With "general" they use the player frame's.
UF.MEDIA.personal = { bars = { health = "uf.personal.health", power = "uf.personal.power" },
                      fonts = { health = "uf.personal.font.health", power = "uf.personal.font.power" } }
for _, b in ipairs({ "health", "power" }) do
    Media.RegisterBar(UF.MEDIA.personal.bars[b], "UnitFrames", "personal.media." .. b, "personal.media." .. b .. "Back",
                      UF.MEDIA.player.bars[b])
    Media.RegisterSlot(UF.MEDIA.personal.fonts[b], "UnitFrames", "personal.media." .. b .. "Font", "font", UF.MEDIA.player.fonts[b])
end

-- The settings key a frame's spec reads (player... party, raid, partyPet, partyTarget).
function UF.FrameKey(spec)
    if spec.group then return spec.group end
    local u = spec.unit or "player"
    if string.find(u, "^partypet") then return "partyPet" end
    if string.find(u, "^party%dtarget$") then return "partyTarget" end
    if string.find(u, "^arena%d") then return "arena" end
    if string.find(u, "^boss%d") then return "boss" end
    return u
end

-- A frame's slots (UF.MEDIA): its own, or the player's for a unit without a page.
function UF.MediaOf(spec)
    return UF.MEDIA[UF.FrameKey(spec)] or UF.MEDIA.player
end

UF.NAME_COLOR = DUI.Style.INK.VALUE   -- names: a warm soft white
UF.SLANT = 0.21         -- width of the angled end, as a share of frame height

-- A frame's angle: its own when it has one switched on, else the shared Slant
-- angle. own is its ownAngle switch, v its lean (cut width per height).
function UF.AngleOf(own, v)
    v = tonumber(v)
    if own == true and v and v > 0 then return v end
    return UF.SLANT
end

-- A unit frame's angle (cut per height), from its own settings table.
function UF.FrameSlope(cfg)
    if type(cfg) ~= "table" then return UF.SLANT end
    return UF.AngleOf(cfg.ownAngle, cfg.lean)
end

-- Which angled ends lean under (bottom corner out), for Style.Slant's under:
-- right and left say which ends are angled, flipRight and flipLeft which flip.
function UF.UnderOf(right, left, flipRight, flipLeft)
    local r, l = right and flipRight == true, left and flipLeft == true
    return r and l and "both" or r and "right" or l and "left" or nil
end

-- A frame's two ends (Defaults.lua, ns.END_FRAMES): Style.Slant's side and
-- under, and whether the inner end (spec.slant, the one the bars fill toward)
-- and the outer end are angled. The outer end stays square under a portrait
-- sitting on the frame, since the ring covers it.
function UF.FrameEnds(f, cfg)
    local inner = f.spec.slant
    if not inner then return nil, nil, false, false end
    local innerOn = cfg.slant ~= false
    local outerOn = cfg.slantOuter == true
    if outerOn and UF.PortraitMode(f, cfg) ~= "none"
        and not (UF.PORTRAIT_FREE[f.spec.unit] and cfg.portraitAt == "free") then
        outerOn = false
    end
    local innerFlip, outerFlip = cfg.slantUnder == true, cfg.slantUnderOuter == true
    local side, under
    if inner == "right" then
        side, under = Style.EndsOf(outerOn, outerFlip, innerOn, innerFlip)
    else
        side, under = Style.EndsOf(innerOn, innerFlip, outerOn, outerFlip)
    end
    return side, under, innerOn, outerOn
end

-- side when the frame's end on that side is flipped (its bottom corner out),
-- for a tab on that end to lean the same way; else nil.
function UF.FlipAt(f, side)
    local u = f.under
    if side and u and (u == side or u == "both") then return side end
    return nil
end

-- How a piece hung under f (a cast bar, the swing bars, Ribbon's power line)
-- continues f's ends. total is the height from f's top down to the piece's
-- bottom, and ref a table kept by the piece (filled here, for Style.Slant). Each
-- end f has angled is cut at f's slope over total; an end f flips is continued
-- from f's bottom corner instead (ref.drop), so the piece leans back in and the
-- two make a chevron. f carries ends, under and endCut (its cut over fH, its
-- height). Returns the ends and the cut, or nil and 0.
function UF.HangEnds(f, total, ref, fH)
    fH = fH or f:GetHeight()
    local ends = f.ends
    local k = (ends and type(fH) == "number" and fH > 0) and (f.endCut or f.cut or 0) / fH or 0
    ref.frame, ref.height = f, total
    local drop = ref.drop or {}
    ref.drop = drop
    drop.left = UF.FlipAt(f, "left") and fH or nil
    drop.right = UF.FlipAt(f, "right") and fH or nil
    local cut = k * total
    if cut <= 0 then return nil, 0 end
    return ends, cut
end

-- How far a bar inside a hung piece must stop short of the piece's end_ so a
-- full bar ends where the angled edge does. The edge carries on the frame's
-- slope, so this far down it is well inside the piece's own width: a fill run
-- to the piece's border filled its last stretch out of sight, and a cast bar
-- looked done before the cast was. ref, ends, cut: from UF.HangEnds; top: how
-- far below the frame's top the bar's top edge is; T: the piece's border.
function UF.HangFillInset(ref, ends, cut, end_, top, T)
    if not ref or not UF.HasEnd(ends, end_) or type(cut) ~= "number" or cut <= 0 then return 0 end
    local total = ref.height
    if type(total) ~= "number" or total <= 0 then return 0 end
    local drop = (type(ref.drop) == "table" and ref.drop[end_]) or 0
    -- Style.LayoutSlant keeps the contents a border's width in, measured square
    -- to the edge, so a little more across.
    local inner = T * math.sqrt(total * total + cut * cut) / total
    return math.max(0, inner + cut * math.max(0, top - drop) / total - T)
end

-- Whether ends (Style.Slant's side) includes end_.
function UF.HasEnd(ends, end_) return ends == "both" or (type(end_) == "string" and ends == end_) end

-- A layer hung off the fill's moving edge and growing back into it (the DoT
-- veil, the cost shade) wears the fill's edge and its own back edge, so with
-- both of the frame's ends angled a clip at each end would be a fourth mask (a
-- texture takes three). Only the end the fill starts from can reach it, so it
-- keeps that end's clip alone. Run before the frame's Style.Slant.
function UF.ClipToStart(f)
    local start = f.growLeft and "right" or "left"
    if f.dotVeil then
        Style.ClipSpan(f.dotVeil.bar:GetStatusBarTexture(), nil, nil, start)
        Style.ClipSpan(f.dotVeil.wedge, nil, nil, start)
    end
    if f.cost then
        Style.ClipSpan(f.cost:GetStatusBarTexture(), nil, nil, start)
        Style.ClipSpan(f.cost.wedge, nil, nil, start)
    end
end

-- Whether the fill's moving edge (from UF.UnderOf's ends) leans under.
function UF.EdgeUnder(under, edge)
    if not edge then return nil end
    return (under == "both" or under == edge) or nil
end

UF.TAB_HEIGHT = 16
UF.TAB_INSET = 10       -- tab distance from the outer end
UF.TAB_PAD = 8
UF.BIG_NUMBER_COLOR = DUI.Style.INK.VALUE
UF.WHITE = { 1, 1, 1 }
UF.BIG_NUMBER_INSET = 3   -- gap from the angled end
UF.BIG_NUMBER_DROP = 1.5  -- below center, since the digits sit high in their line
-- Elite, rare and boss units get a crest on the name tab's outer corner: a
-- dark disc with a ring and a horned helm emblem, gold or silver, glowing.
UF.CREST = { elite = "gold", worldboss = "gold", rareelite = "silver", rare = "silver" }
UF.CREST_COLORS = { gold = { 0.94, 0.77, 0.31 }, silver = { 0.84, 0.86, 0.90 } }
-- With neither a portrait nor a name tab, the frame's own border carries the
-- crest's color instead, and the status icons stand this far off its outer end.
UF.BARE_ICON_GAP = 3
UF.CREST_SIZE = 22
-- With the elite dragon off the crest sits on the portrait's outer top corner,
-- this share of the ring's radius out and up: the PvP flag's spot, mirrored.
UF.CREST_RING = 0.82
-- The helm as a share of the crest: inside the ring, or alone (its art's helm
-- is 52 of 64 px, so the helm itself spans the whole crest).
UF.CREST_EMBLEM = 0.72
UF.CREST_EMBLEM_BARE = 64 / 52
-- With Level circle off: the digits and the skull grow into the circle's room.
UF.LEVEL_BARE_TEXT = 1.2
UF.LEVEL_BARE_SKULL = 0.8
-- The level tag on a socket's join (tools/make_socket_art.py): its height and
-- width as shares of the ring's radius. It wears its own colors, the frame
-- border's, so the badge's tint is left off it.
UF.LEVEL_TAG = 0.4
UF.LEVEL_TAG_W = 0.7
UF.LEVEL_TAG_FILE = DUI.MEDIA .. "socket-tag.png"
-- Portrait rings are flat graphic bands (tools/make_elite_ring.py), their
-- outer edge at RING_OUTER of the image's half-size. An elite's dragon wraps
-- the same ring from behind (tools/make_dragon_border.py). It has no ring of
-- its own, so the ring, its colors and the aggro fill are shared by every
-- portrait. The dragon image is bigger, with the ring filling DRAGON_RING of it.
UF.RING_OUTER = 0.60
UF.DRAGON_FILE = DUI.MEDIA .. "portrait-dragon.png"
UF.DRAGON_RING = 0.75
-- Aggro leaves the dragon's color alone (only the ring goes red and pulses).
-- Its eyes catch fire instead, a soft light flaring with the ring's pulse.
-- The eye position from the image's middle and the light's size are fractions
-- of the dragon image's width (x is for a ring on the right).
UF.DRAGON_EYE = { x = -0.0996, y = 0.285, size = 0.13, core = 0.06 }
-- The fire is painted (BLEND), not added: adding red to gold leaves it gold,
-- since gold's red channel is already full. The core and pulse add light on top.
UF.EYE_FIRE = { 0.8, 0.05, 0.03 }    -- the fire around the eye
UF.EYE_CORE = { 0.6, 0.15, 0.08 }    -- its hot middle, added to the fire for a bright red
UF.RING_COLOR = { 0.34, 0.34, 0.36 }
-- The plain ring's color (<frame>.portraitRing, UF.PaintRing). light: the gray
-- above. dark: the frame border's warm band, lit at the top like the shell.
-- class: the unit's gradient pair (same as the health bars: class, else
-- reaction), light end on top. accent: your accent on every frame (a gradient
-- accent's pair, else its single color on RING_LIT_FILE). daylight: the
-- Daylight gradient, oriented like the accent. With anything but light, the
-- red aggro band and its sweep use RING_LIT_FILE (the band shaded top to
-- bottom) so the flat red reads as a gradient too.
UF.RING_COLORS = { light = "Light", dark = "Dark", class = "Class gradient",
    accent = "Accent color", daylight = "Daylight gradient" }
UF.RING_COLOR_ORDER = { "light", "dark", "class", "accent", "daylight" }
UF.RING_FILE = DUI.MEDIA .. "portrait-band.png"
UF.RING_LIT_FILE = DUI.MEDIA .. "portrait-band-lit.png"
-- The ring's thickness (<frame>.portraitRingWidth): its opening as a fraction of its
-- outer edge, each with its own art (tools/make_elite_ring.py), with or without
-- the groove around its middle (<frame>.portraitRingLine). Every layer on the ring
-- (red band, sweep, pulse, arrival light) uses the same file, so each fits
-- whichever ring is picked.
UF.RING_WIDTHS = { thin = 0.85, normal = 0.772, thick = 0.68 }
UF.RING_WIDTH_NAMES = { none = "None", hairline = "Hairline", thin = "Thin@@thickness", normal = "Normal@@thickness", thick = "Thick@@thickness" }
UF.RING_WIDTH_ORDER = { "none", "hairline", "thin", "normal", "thick" }
-- Hairline and None have no art: the ring is a solid shape in the ring's color
-- under the picture, one screen pixel of it showing round the edge (none for
-- None). A wide or tall square is drawn that way too, at its thickness's width.
UF.FLAT_WIDTHS = { hairline = 1, none = 0 }
-- A square portrait's box (<frame>.portraitBox): its width over its height.
-- The height stays the square's, so the frame's top and bottom are untouched.
UF.PORTRAIT_BOXES = { square = "Square", wide = "Wide", tall = "Tall" }
UF.PORTRAIT_BOX_ORDER = { "square", "wide", "tall" }
UF.BOX_WIDTH = { square = 1, wide = 1.35, tall = 0.75 }
UF.SOLID_FILE = "Interface\\Buttons\\WHITE8x8"
-- The classic ring's soft shadow was drawn for the frame shadow's default
-- size, so it grows and shrinks with the frame's own from there.
UF.SHADOW_BASE_PX = 4
-- A 3D model on a portrait at the frame's right end turns this far (radians)
-- toward the bar, as its 2D face is mirrored.
UF.MODEL_TURN = 0.45
-- art: a square shape's art name (UF.ShapeArt), nil for the round ring.
function UF.RingFiles(width, line, art)
    width = UF.RING_WIDTHS[width] and width or "normal"
    local painted = DUI.Gilt and DUI.Gilt.File("band-" .. (art and art .. "-" or "") .. width, true)
    if painted then return painted, painted, UF.RING_WIDTHS[width] end
    local base = DUI.MEDIA .. "portrait-" .. (art and art .. "-" or "") .. "band"
        .. (width == "normal" and "" or "-" .. width) .. (line == false and "-smooth" or "")
    return base .. ".png", base .. "-lit.png", UF.RING_WIDTHS[width]
end
-- The portrait's shape (portraits.shape). Square and angled have their own
-- art (tools/make_square_portrait.py) in the round band's image size, so
-- every layer on the ring (red band, sweep, pulse, arrival light) is sized
-- the same way. A square's half-side is SQUARE of the ring's radius, which
-- gives it the circle's area. Angled leans its outer side like the frames'
-- ends (SQUARE_LEAN across per unit of height, top out), so it has art for a
-- portrait on either end.
UF.PORTRAIT_SHAPES = { round = "Round", square = "Square", angled = "Angled" }
UF.PORTRAIT_SHAPE_ORDER = { "round", "square", "angled" }
UF.SQUARE = 0.886
UF.SQUARE_LEAN = 0.21
function UF.ShapeArt(shape, outerRight)
    if shape == "square" then return "square" end
    if shape == "angled" then return outerRight and "angled-r" or "angled-l" end
    return nil
end
-- The shape's corners, as fractions of its half-side (y up), for finding
-- where a light running round it is (UF.RingPoint). nil = round.
function UF.ShapeCorners(art)
    local k = 2 * UF.SQUARE_LEAN
    if art == "square" then return { { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } } end
    if art == "angled-l" then return { { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1 + k, -1 } } end
    if art == "angled-r" then return { { -1, 1 }, { 1, 1 }, { 1 - k, -1 }, { -1, -1 } } end
    return nil
end
-- Where the band's middle is at a turn clockwise from the top (radians),
-- from the portrait's middle: on the circle, or where that direction leaves
-- the square's outline. The aggro fill's head and the arrival light ride it.
function UF.RingPoint(p, turn)
    local dx, dy = math.sin(turn), math.cos(turn)
    local r = p.radius or 0
    local c = p.corners
    if not c then return dx * r, dy * r end
    local best
    for i = 1, #c do
        local a, b = c[i], c[i % #c + 1]
        local ex, ey = b[1] - a[1], b[2] - a[2]
        local den = dx * ey - dy * ex
        if den ~= 0 then
            local t = (a[1] * ey - a[2] * ex) / den
            local u = (a[1] * dy - a[2] * dx) / den
            if t > 0 and u >= -1e-9 and u <= 1 + 1e-9 and (not best or t < best) then best = t end
        end
    end
    best = best or 1
    return dx * best * r, dy * best * r
end
UF.ELITE_RING_COLORS = { gold = { 1.0, 0.8, 0.33 }, silver = { 0.84, 0.87, 0.92 } }
-- Your own dragon's color (player.portraitDragonColor): an elite's gold or
-- silver, the accent (its pair, light end on top, for a gradient accent), or
-- your class gradient like the class ring.
UF.DRAGON_COLORS = { gold = "Gold", silver = "Silver", accent = "Accent color", class = "Class gradient" }
UF.DRAGON_COLOR_ORDER = { "gold", "silver", "accent", "class" }
-- Aggro on a target or focus ring (and your own when entering combat) fills
-- red clockwise behind a glowing head, and unwinds when it ends. Drawn with a
-- Cooldown swipe using the band as its texture (makeFill/drawFill). The
-- SetReverse direction for a clockwise fill was verified in game.
UF.RING_FILL_REVERSE = true
UF.RING_FILL_TIME = 0.57  -- a full turn; a partial turn takes its fraction
-- Threat: red while the unit is attacking you (and on your own frame while
-- you're in combat). With a portrait it's a bright band laid over the ring (an
-- elite's spikes stay gold), without one it's the name tab's border. In a
-- group the target's ring turns orange first as you near the pull threshold
-- (warn), and a small tag on its top inner corner shows your threat as a
-- percent of the pull (100 means it turns on you).
UF.THREAT_COLORS = { aggro = { 0.92, 0.2, 0.18 }, warn = { 1.0, 0.55, 0.12 } }
UF.PULSE_TIME = 0.6    -- aggro pulse: half a breath in seconds, bouncing
UF.PULSE_ALPHA = 0.75  -- its peak alpha
UF.HALO_ALPHA = 0.9    -- the halo past the ring, at its peak
UF.HALO_SIZE = 3.1     -- the halo's width, in ring radii
UF.SQUARE_HALO = 3.6   -- a square's halo image, in half-sides (its shape fills half of it)
-- A square's halo has more edge and corners than a ring's, so it peaks lower
-- to glow as softly past the band as the round one does.
UF.SQUARE_HALO_DIM = 0.6
UF.THREAT_BAND_DIM = 0.45   -- the tab's band, as a fraction of the color
UF.THREAT_TAG_W = 36        -- the threat tag's width (fits "100%" and its angled end)

-- Status icons (tools/make_flat_icons.py), flat like the markers: a crown for
-- the group leader on top of the ring, Zzz on your ring's upper outer shoulder
-- while resting, and a level badge at the ring's foot (colored by difficulty
-- on other units). Sizes are fractions of the ring's radius.
UF.STATUS = {
    leader = { file = "status-leader.png", size = 0.52, color = { 1.0, 0.8, 0.33 } },
    rest = { file = "status-rest.png", size = 0.48, color = { 0.6, 0.75, 1.0 } },
    level = { file = "status-level.png", size = 0.8 },
    pvp = { file = "status-pvp.png", size = 0.66 },
    -- In combat (your own frame, Combat icon on): crossed swords in red, in
    -- the Zzz's spot and size, unlike the PvP flag's bold badge.
    combat = { file = "status-combat.png", size = 0.48, color = { 0.9, 0.2, 0.2 } },
}
-- PvP flagged: crossed swords, tinted by faction (Horde red, Alliance blue,
-- neither or unknown a soft gray).
UF.PVP_COLORS = { Horde = { 0.85, 0.2, 0.2 }, Alliance = { 0.25, 0.55, 0.95 } }
UF.PVP_NEUTRAL = { 0.65, 0.65, 0.68 }
-- Role icons (tank, healer, damage): flat badges from the role the member
-- picked (UnitGroupRolesAssigned). Party frames and raid tiles only
-- (spec.role). Unknown or none shows nothing.
UF.ROLE_ICON_TEXTURE = DUI.MEDIA .. "roles.png"
-- Each role's quarter of that 2 x 2 sheet.
UF.ROLE_COORDS = {
    TANK = { 0, 0.5, 0, 0.5 },
    HEALER = { 0.5, 1, 0, 0.5 },
    DAMAGER = { 0, 0.5, 0.5, 1 },   -- the game's word (UnitGroupRolesAssigned)
}
UF.ROLE_SIZE = 0.62      -- as a fraction of the portrait ring's radius
UF.LEVEL_SELF_COLOR = DUI.Style.INK.VALUE  -- warm white, like names and the big number
UF.LEVEL_NUDGE = { 1, -0.75 }
-- Without a portrait the badge is smaller, and the digits sat low in it.
UF.LEVEL_NUDGE_BARE = { 1, 0.75 }
UF.LEVEL_NUDGE_TAG = { 0, 0 }   -- the socket's tag: its middle is the art's
UF.LEVEL_UP_BUMP = 1.4  -- how big the level badge swells as you gain a level, easing back (SLOW)
UF.LEVEL_LIFT = 0.3     -- difficulty colors eased toward white so they read on the dark badge
UF.SKULL_SIZE = 0.62    -- the skull, as a fraction of the badge
-- The badge's rim matches the portrait ring: dark gray, or an elite's gold or
-- a rare's silver.
UF.LEVEL_RING = UF.RING_COLOR
UF.MARKER_SIZE = 13
UF.CORNER_ICON = 11          -- a tile's raid marker and role icon, in the health bar's corners
UF.TALL_TILE = 36            -- a tile this tall stacks its name over its health text
-- The raid marker is a cell of the 4 x 2 marker sheet. SetSpriteSheetCell
-- accepts the client's secret index (a target's often is), while inline text
-- built from a secret index draws nothing with custom icons.
UF.MARKER_SHEET = DUI.MEDIA .. "markers.png"
UF.MARKER_ROWS, UF.MARKER_COLS = 2, 4
UF.CORNER_CROWN = 11
-- The marker, crown and role icon's "home" spot (the party's default) is with
-- the name tab or portrait. A frame with neither puts them at these corners.
UF.ICON_HOME = "home"
UF.HOME_CORNER = { markerPos = "bottomright", leaderPos = "topleft", rolePos = "bottomleft" }

-- An icon's spot (a Spots spot), or nil for home. home: the frame currently
-- has one. Only party buttons (spec.cornerIcons) move an icon away from home.
-- The player's and target's marker always stays with the name.
function UF.IconSpot(f, cfg, key, home)
    local spot = cfg[key]
    local valid = ns.Spots.Valid(spot)
    if home and not (valid and f.spec.cornerIcons) then return nil end
    return valid and spot or UF.HOME_CORNER[key]
end

UF.NO_NUDGE = { x = 0, y = 0 }

-- A size the player picked, or nil while it's still the default (an icon at
-- home then takes the size that fits there, like the marker in a tab).
function UF.PickedSize(v, default)
    local n = tonumber(v)
    return n and n ~= default and n or nil
end

-- A ready check answer on a group tile (UF.UpdateReady): flat white icons,
-- tinted by meaning. They stay READY_HOLD seconds after the check ends (the
-- game's own stay 11), then ease away.
UF.READY = {
    ready = { file = "status-ready.png", ink = "GOOD" },
    notready = { file = "status-notready.png", ink = "BAD" },
    waiting = { file = "status-waiting.png", ink = "WARN" },
}
UF.READY_SIZE = 14
-- A summon on its way to a group member (UF.UpdateSummon), keyed by the
-- client's Enum.SummonStatus: waiting in the accent, then the answer.
UF.SUMMON = { [1] = "pop", [2] = "GOOD", [3] = "BAD" }
UF.SUMMON_FILE = "status-summon.png"
UF.SUMMON_SIZE = 18
-- A rez on its way to a dead member (UF.UpdateRez): the angel in the accent
-- while it's cast, then green while they have the offer to accept.
UF.REZ = { cast = "pop", offer = "GOOD" }
UF.REZ_FILE = "status-rez.png"
UF.REZ_SIZE = 18
-- How long the game leaves a rez offer open, in seconds.
UF.REZ_OFFER = 60
UF.READY_HOLD = 10
UF.TAB_MAX = 0.6  -- fraction of the frame; longer names lose letters (UF.WriteName)
-- The name tab's border: half the frame's, but never too thin for the band.
UF.TAB_BORDER = function(px) return math.max(3, math.floor(px / 2 + 0.5)) end

-- Portraits: a ring over the outer end, its center pushed past the end by
-- PORTRAIT_OUT of its radius. The ring's inside is RING_INNER of its outer
-- edge. A 3D model is a square whose corners stay hidden under the ring.
UF.PORTRAIT_SIZE = 1.33   -- diameter, as a fraction of frame height
UF.PORTRAIT_OUT = 0.35
UF.RING_INNER = 0.772
-- A dark bezel just inside the ring (outer edge at RIM_OUTER of the radius,
-- solid in to 84% of that), covering a 3D model's straight edges. Only the 3D
-- portrait needs it. Icons and faces run right up to the ring.
UF.RIM_OUTER = 0.80
UF.RIM_SOLID = 0.84
-- Class icons overfill the opening so the round mask crops them evenly at the
-- ring. Width as a fraction of the opening's radius (2 fills it exactly).
UF.CLASS_ICON_FILL = 2.3
UF.MODEL_CLOSER = 0.92    -- 3D camera distance, slightly closer than the game's portrait framing
UF.PORTRAIT_MODES = { none = "None", class = "Icon", ["2d"] = "2D portrait", ["3d"] = "3D portrait" }
UF.PORTRAIT_ORDER = { "none", "class", "2d", "3d" }

UF.MIN_PORTRAIT_HEIGHT = 20   -- shorter frames get no ring, it would swamp them

-- The frame styles and the pieces each one has are in Defaults.lua (ns.STYLES).
-- A row (style.row) is the name tab with its shell hidden, holding the name and
-- health number above the bar; a line (style.line) is the power hung under the
-- frame (PowerBar.lua), with the angle carried through it.
UF.LINE_GAP = 2           -- gap between the bar and its line, when unset
UF.ROW_TEXT_LIFT = 1      -- the row's texts sit this far above the bar's top edge
UF.ROW_NUMBER_INSET = 2   -- the health number's inset from the row's inner end
UF.ROW_NAME_SHARE = 0.62  -- the fraction of the row the name may take (the number gets the rest)
UF.STRIP_HEIGHT = 8       -- a backdrop's health strip, when unset
UF.CARD_PAD = 5           -- the name's inset from a backdrop's top outer corner
UF.CARD_TEXT_LIFT = 2     -- the health number sits this far above the strip
UF.CARD_NAME_SHARE = 0.72 -- the fraction of the frame's width the name may take
UF.CARD_FADE = 0.45       -- the inner share of a face or class icon that melts into the wash
UF.CARD_SHADE = 0.5       -- how far down (and up) the shades for the name and number reach
UF.CARD_SHADE_ALPHA = 0.7 -- how dark they start
UF.CARD_WASH_ALPHA = 0.45 -- the unit's color behind the art
UF.CARD_ZOOM = 0.85       -- the model's zoom: head and shoulders

-- The style a frame's settings ask for: its own pick, or with "global" the one
-- for every frame (look.style). Settings without a style key (raid tiles,
-- target of target, pet) are always Daylight, and so is a pick no style has.
function UF.StyleOf(cfg)
    local own = type(cfg) == "table" and cfg.style or nil
    if type(own) ~= "string" then return "daylight" end
    if own == "global" then
        local db = ns.module and ns.module.db
        own = db and db.look and db.look.style
        -- A plugin's style made for some frames is never the one for every frame.
        if ns.STYLES[own] and ns.STYLES[own].frames then return "daylight" end
    end
    return ns.STYLES[own] and own or "daylight"
end

-- The style's pieces for these settings (ns.STYLES).
function UF.StyleDef(cfg)
    return ns.STYLES[UF.StyleOf(cfg)]
end

-- The style a frame wears: its settings' pick when the frame can take one
-- (spec.styled), else Daylight.
function UF.FrameStyle(f, cfg)
    if type(f.spec) == "table" and f.spec.styled == true then return UF.StyleOf(cfg) end
    return "daylight"
end

-- Whether a frame with these settings draws its power bar (its own Power bar
-- switch). The personal display has its own instead.
function UF.ShowsPower(cfg)
    return cfg.showPower ~= false
end

-- Whether a style's name row is kept with these settings: while the name sits
-- on it or the health number does. A plugin's style can keep it always
-- (rowAlways) or leave the number on the bar (rowNumber false).
function UF.RowOn(style, cfg)
    if style.row ~= true then return false end
    if style.rowAlways then return true end
    return (cfg.showName ~= false and cfg.nameOnBar ~= true)
        or (cfg.showPercent == true and style.rowNumber ~= false)
end

-- How far a frame with these settings reaches above its top and below its
-- bottom: its style's name row (f.hitTop) and power line (f.foot, with the
-- border UF.ApplyShell gives it), in the frame's units. 0, 0 for a style with
-- neither. For code that sizes room before the frame is laid out (the party's
-- holder, Group:Pads).
function UF.StyleReach(cfg, frame)
    local style = UF.StyleDef(cfg)
    local up, down = 0, 0
    if UF.RowOn(style, cfg) then
        up = tonumber(cfg.tabHeight) or UF.TAB_HEIGHT
    end
    if style.line and UF.ShowsPower(cfg) then
        local own = type(cfg.shell) == "table" and cfg.shell.own == true and tonumber(cfg.shell.borderPx)
        local px = own and (own > 0 and UF.TAB_BORDER(own) or 0) or UF.TAB_BORDER(DUI.DB.General().borderPx)
        down = Pixel.Snap(frame, tonumber(cfg.ribbonGap) or UF.LINE_GAP) + Pixel.Snap(frame, tonumber(cfg.powerHeight) or 4)
            + 2 * Pixel.Px(frame, px)
    end
    return up, down
end

-- The height a portrait is measured against: the frame's, or for a style
-- whose ring spans the whole frame (style.ring), its row, bar and line.
function UF.PortraitHeight(f, cfg)
    local h = tonumber(cfg.height) or 0
    local style = ns.STYLES[UF.FrameStyle(f, cfg)]
    if not style.ring then return h end
    if style.row then h = h + (tonumber(cfg.tabHeight) or UF.TAB_HEIGHT) end
    if style.line and UF.ShowsPower(cfg) then
        h = h + (tonumber(cfg.ribbonGap) or UF.LINE_GAP) + (tonumber(cfg.powerHeight) or 0)
    end
    return h
end

-- The portrait ring a frame shows: its setting, or none on a frame that's too
-- short, and none in a style whose portrait fills the frame instead (backdrop,
-- UF.BackdropMode), so everything that rides on the ring finds its usual place
-- on a frame without one.
function UF.PortraitMode(f, cfg)
    if not f.portrait then return "none" end
    if ns.STYLES[UF.FrameStyle(f, cfg)].backdrop then return "none" end
    local mode = UF.PORTRAIT_MODES[cfg.portrait] and cfg.portrait or "none"
    if mode ~= "none" and UF.PortraitHeight(f, cfg) < UF.MIN_PORTRAIT_HEIGHT then return "none" end
    return mode
end

-- What the backdrop shows (the portrait setting), or nil when the frame's style
-- has none.
function UF.BackdropMode(f, cfg)
    if not (f.portrait and ns.STYLES[UF.FrameStyle(f, cfg)].backdrop) then return nil end
    return UF.PORTRAIT_MODES[cfg.portrait] and cfg.portrait or "none"
end

-- Class icons: Daylight UI's own set, or a style from the Jiberish Fabled Icons
-- pack when that addon is installed. Its sheets are read in place from its own
-- folder, never copied, since its license forbids redistribution.
UF.CLASS_ICONS = {
    WARRIOR = "class\\warrior.tga", PALADIN = "class\\paladin.tga", HUNTER = "class\\hunter.tga",
    ROGUE = "class\\rogue.tga", PRIEST = "class\\priest.tga", SHAMAN = "class\\shaman.tga",
    MAGE = "class\\mage.tga", WARLOCK = "class\\warlock.tga", DRUID = "class\\druid.tga",
    DEATHKNIGHT = "class\\deathknight.tga", MONK = "class\\monk.tga", DEMONHUNTER = "class\\demonhunter.tga",
    EVOKER = "class\\evoker.tga",
}
-- The pack's folder names, newest first. It used to be ElvUI_JiberishIcons.
UF.ICON_PACKS = { "JiberishIcons", "ElvUI_JiberishIcons" }
UF.ICON_STYLES = {
    daylight = "DaylightUI", daylightbare = "DaylightUI no background", game = "Classic", fabled = "Fabled", fabledcore = "Fabled Core", fableddimension = "Fabled Dimension",
    fabledmyth = "Fabled Myth", fabledpixels = "Fabled Pixels", fabledpixelsv2 = "Fabled Pixels v2",
    fabledrealm = "Fabled Realm", fabledrealmv2 = "Fabled Realm v2", intothevoid = "Into the Void",
    fabledclass = "Fabled Class", fabledregalia = "Fabled Regalia",
    gamespec = "World of Warcraft", daylightspec = "DaylightUI", daylightspecbare = "DaylightUI no background", fabledspec = "Fabled",
}
UF.ICON_STYLE_ORDER = { "daylight", "daylightbare", "game", "fabled", "fabledclass", "fabledcore", "fableddimension", "fabledmyth",
    "fabledpixels", "fabledpixelsv2", "fabledrealm", "fabledrealmv2", "fabledregalia", "intothevoid" }
-- Sheets only the new folder has (the old one has no spec sheet either). The
-- old folder is never asked for them, since a missing file draws nothing.
UF.ICON_NEW_PACK_ONLY = { fabledclass = true, fabledregalia = true }
-- The classes in this game, for the per-class picks.
UF.ICON_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
if DUI.IS_RETAIL then
    for _, token in ipairs({ "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }) do
        UF.ICON_CLASSES[#UF.ICON_CLASSES + 1] = token
    end
end
-- The pack's spec sheet (8 x 8, filled row by row): this game's classes' specs,
-- keyed by spec ID, with their square on the sheet.
UF.ICON_SPECS = {
    [102] = { 4, DUI.L["Balance"], "DRUID" }, [103] = { 5, DUI.L["Feral"], "DRUID" },
    [104] = { 6, DUI.L["Guardian"], "DRUID" }, [105] = { 7, DUI.L["Restoration"], "DRUID" },
    [253] = { 8, DUI.L["Beast Mastery"], "HUNTER" }, [254] = { 9, DUI.L["Marksmanship"], "HUNTER" }, [255] = { 10, DUI.L["Survival"], "HUNTER" },
    [62] = { 11, DUI.L["Arcane"], "MAGE" }, [63] = { 12, DUI.L["Fire"], "MAGE" }, [64] = { 13, DUI.L["Frost"], "MAGE" },
    [65] = { 17, DUI.L["Holy"], "PALADIN" }, [66] = { 18, DUI.L["Protection"], "PALADIN" }, [70] = { 19, DUI.L["Retribution"], "PALADIN" },
    [256] = { 20, DUI.L["Discipline"], "PRIEST" }, [257] = { 21, DUI.L["Holy"], "PRIEST" }, [258] = { 22, DUI.L["Shadow@@specialization"], "PRIEST" },
    [259] = { 23, DUI.L["Assassination"], "ROGUE" }, [260] = { 24, DUI.L["Outlaw"], "ROGUE" }, [261] = { 25, DUI.L["Subtlety"], "ROGUE" },
    [262] = { 26, DUI.L["Elemental"], "SHAMAN" }, [263] = { 27, DUI.L["Enhancement"], "SHAMAN" }, [264] = { 28, DUI.L["Restoration"], "SHAMAN" },
    [265] = { 29, DUI.L["Affliction"], "WARLOCK" }, [266] = { 30, DUI.L["Demonology"], "WARLOCK" }, [267] = { 31, DUI.L["Destruction"], "WARLOCK" },
    [71] = { 32, DUI.L["Arms"], "WARRIOR" }, [72] = { 33, DUI.L["Fury"], "WARRIOR" }, [73] = { 34, DUI.L["Protection"], "WARRIOR" },
}
-- Retail's other classes, for the spec icon sets (UnitSpec.lua), which take
-- the names from the game.
if DUI.IS_RETAIL then
    for id, cell in pairs({ [250] = 1, [251] = 2, [252] = 3, [268] = 14, [270] = 15, [269] = 16, [577] = 35, [581] = 36,
                            [1467] = 37, [1468] = 38, [1473] = 39, [1480] = 40 }) do
        UF.ICON_SPECS[id] = { cell }
    end
end
-- Where each class sits on the pack's sheets: an 8 x 8 grid, column and row.
UF.ICON_PACK_CELLS = {
    WARRIOR = { 0, 0 }, MAGE = { 1, 0 }, ROGUE = { 2, 0 }, DRUID = { 3, 0 }, EVOKER = { 4, 0 },
    HUNTER = { 0, 1 }, SHAMAN = { 1, 1 }, PRIEST = { 2, 1 }, WARLOCK = { 3, 1 },
    PALADIN = { 0, 2 }, DEATHKNIGHT = { 1, 2 }, MONK = { 2, 2 }, DEMONHUNTER = { 3, 2 },
}

-- The installed pack's folder name, or nil.
function UF.IconPack()
    local api = C_AddOns
    if not (api and api.DoesAddOnExist) then return nil end
    for _, name in ipairs(UF.ICON_PACKS) do
        if api.DoesAddOnExist(name) == true then return name end
    end
    return nil
end

function UF.HasIconPack() return type(UF.IconPack()) == "string" end

local function specOf(key)
    local id = type(key) == "string" and tonumber(key:match("^spec:(%d+)$"))
    return id and UF.ICON_SPECS[id]
end

-- Whether the installed pack is the old folder and lacks this style or spec.
local function oldPackLacks(key)
    if UF.IconPack() ~= UF.ICON_PACKS[2] then return false end
    return UF.ICON_NEW_PACK_ONLY[key] or specOf(key)
end

-- Styles that need no pack: Daylight UI's own and the game's.
UF.ICON_BUILT_IN = { daylight = true, daylightbare = true, game = true }

-- Plugins' class icon sets (DaylightUI.API's AddClassIcons), and one by its key.
local function pluginIconSets()
    local R = DUI.APIReport
    return type(R) == "table" and R.ClassIcons and R.ClassIcons() or {}
end

local function pluginIconSet(key)
    for _, s in ipairs(pluginIconSets()) do
        if s.key == key then return s end
    end
end
UF.PluginIconSets, UF.PluginIconSet = pluginIconSets, pluginIconSet

-- The sets there are to pick from: the built-in ones, the ones the installed
-- pack has, then plugins'.
function UF.IconStyleChoices()
    local order = {}
    local pack = UF.HasIconPack()
    for _, style in ipairs(UF.ICON_STYLE_ORDER) do
        if UF.ICON_BUILT_IN[style] or (pack and not oldPackLacks(style)) then order[#order + 1] = style end
    end
    for _, s in ipairs(pluginIconSets()) do
        if next(s.icons) then order[#order + 1] = s.key end
    end
    return UF.ICON_STYLES, order
end

-- The addon a picture comes from: its folder and its title. Daylight UI's own
-- pictures and the game's are "Daylight UI".
function UF.IconSource(file)
    local folder = type(file) == "string" and string.match(file, "[\\/][Aa]dd[Oo]ns[\\/]([^\\/]+)")
    if not folder or folder == "DaylightUI" then return "DaylightUI", "Daylight UI" end
    return UF.AddOnSource(folder)
end

function UF.AddOnSource(folder)
    local title = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(folder, "Title")
    if type(title) ~= "string" or title == "" then return folder, folder end
    return folder, (title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("%s*%(DaylightUI Plugin%)%s*$", ""))
end

-- Where a set's icons come from. A plugin's own set counts as that plugin's,
-- wherever its pictures are. Returns the addon's folder, its title and the
-- plugin's own group for the set (nil without one).
function UF.IconStyleSource(style)
    local s = pluginIconSet(UF.PluginSpecKey(style) or style)
    if s then
        local folder, title = UF.AddOnSource(s.owner)
        return folder, title, s.group
    end
    return UF.IconSource((UF.ClassIcon("WARRIOR", style)))
end

-- The game's own round class icon (its classicon-<class> atlas): file and
-- coordinates, or nil when this client has none.
function UF.GameClassIcon(token)
    if type(token) ~= "string" or not (C_Texture and C_Texture.GetAtlasInfo) then return nil end
    local info = C_Texture.GetAtlasInfo("classicon-" .. string.lower(token))
    if type(info) ~= "table" or type(info.file) == "nil" then return nil end
    return info.file, info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
end

function UF.ClassIconName(key)
    local spec = specOf(key)
    if spec then return string.format(DUI.L["%s (spec)"], spec[2]) end
    if UF.ICON_STYLES[key] then return UF.ICON_STYLES[key] end
    local set = pluginIconSet(UF.PluginSpecKey(key) or key)
    return set and set.label
end

-- The file and texture coordinates for a class's icon: its own pick in picks
-- (a style or "spec:<id>") if it has one, else the style.
function UF.ClassIcon(token, style, picks)
    local pick = type(picks) == "table" and picks[token]
    local bare = style == "daylightbare" or type(style) == "string" and style:match("^daylightspecbare") == "daylightspecbare"
    if type(pick) == "string" and pick ~= "" then style = pick end
    local art, l, r, t, b = UF.SpecArt(token, style)
    if art then return art, l, r, t, b end
    style = l or style   -- a spec that isn't known, or has no picture: its class
    if style == "game" then
        local file, l, r, t, b = UF.GameClassIcon(token)
        if file then return file, l, r, t, b end
    end
    local set = pluginIconSet(style)
    art = set and set.icons[token]
    if art then return art[1], art[2], art[3], art[4], art[5] end
    local pack = style and not UF.ICON_BUILT_IN[style] and not oldPackLacks(style) and UF.IconPack()
    local spec = pack and specOf(style)
    if spec and spec[3] == token then
        local i = spec[1] - 1
        local x, y = (i % 8) / 8, math.floor(i / 8) / 8
        return "Interface\\AddOns\\" .. pack .. "\\Media\\Spec\\fabledspecializations.tga", x, x + 0.125, y, y + 0.125
    end
    local cell = UF.ICON_PACK_CELLS[token]
    if pack and UF.ICON_STYLES[style] and cell then
        local x, y = cell[1] / 8, cell[2] / 8
        return "Interface\\AddOns\\" .. pack .. "\\Media\\Class\\" .. style .. ".tga", x, x + 0.125, y, y + 0.125
    end
    local own = UF.CLASS_ICONS[token]
    -- The same art cut out of its circle, in a folder of its own. Also for a pick
    -- whose addon is gone when the set is the one without circles.
    if own and (style == "daylightbare" or bare and style ~= "daylight") then own = "class\\bare\\" .. own:sub(7) end
    if own then return DUI.MEDIA .. own, 0, 1, 0, 1 end
end

-- A class icon for a player whose class the game keeps secret (battlegrounds).
-- The class can't pick a file or look up the player's icon picks, and the
-- client refuses a secret file name. So the portrait gets a copy per class,
-- each with that class's icon, each in a clipping window hung off the end of
-- an invisible bar whose value is the secret class id. Class X's window sits
-- (id - X) slots right of the portrait, so only the right class's window
-- covers it; the pictures stay on the portrait and the others clip away.
-- Built the first time a hidden class shows, so only in battlegrounds.
UF.HIDDEN_MAX_ID = DUI.ForGame(11, 13) -- the highest class id (druid, or retail's evoker)

local function hiddenIcons(p)
    if p.hiddenIcons then return p.hiddenIcons end
    local sel = CreateFrame("StatusBar", nil, p)
    sel:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    sel:SetStatusBarColor(0, 0, 0, 0)
    sel:SetMinMaxValues(0, UF.HIDDEN_MAX_ID)
    local h = { sel = sel, wins = {}, icons = {}, masks = {}, slot = 0 }
    local fill = sel:GetStatusBarTexture()
    for token in pairs(DUI.Gradients.CLASS_IDS) do
        if UF.CLASS_ICONS[token] then
            local win = CreateFrame("Frame", nil, p)
            win:SetClipsChildren(true)
            local icon = win:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("CENTER", p, "CENTER", 0, 0)
            local mask = win:CreateMaskTexture()
            mask:SetPoint("CENTER", p, "CENTER", 0, 0)
            icon:AddMaskTexture(mask)
            h.wins[token], h.icons[token], h.masks[token] = win, icon, mask
        end
    end
    h.fill = fill
    p.hiddenIcons = h
    return h
end

function UF.HideHiddenIcons(p)
    local h = p.hiddenIcons
    if not h then return end
    h.sel:Hide()
    for _, win in pairs(h.wins) do win:Hide() end
end

-- Shows the copies for secret class id on f's portrait.
function UF.ShowHiddenIcons(f, id)
    local p = f.portrait
    local h = hiddenIcons(p)
    -- A slot as big as anything the crop lets show, so a window covers it.
    local slot = math.ceil(math.max(p.classSize or 0, p.maskW or 0, p.maskH or 0)) + 2
    if slot ~= h.slot then
        h.slot = slot
        h.sel:SetSize(UF.HIDDEN_MAX_ID * slot, slot)
        h.sel:ClearAllPoints()
        h.sel:SetPoint("LEFT", p, "CENTER", -slot / 2, 0)
        for token, win in pairs(h.wins) do
            local off = -(DUI.Gradients.CLASS_IDS[token] - 1) * slot
            win:ClearAllPoints()
            win:SetPoint("TOPRIGHT", h.fill, "TOPRIGHT", off, 0)
            win:SetPoint("BOTTOMRIGHT", h.fill, "BOTTOMRIGHT", off, 0)
            win:SetWidth(slot)
        end
    end
    h.sel:SetValue(id)
    h.sel:Show()
    local mirror = f.spec.slant == "left"
    for token, win in pairs(h.wins) do
        local icon, mask = h.icons[token], h.masks[token]
        local file, l, r, t, b = UF.ClassIcon(token, f.iconStyle, f.classIcons)
        icon:SetTexture(file)
        if mirror then l, r = r, l end
        icon:SetTexCoord(l or 0, r or 1, t or 0, b or 1)
        icon:SetSize(p.classSize, p.classSize)
        mask:SetTexture(p.maskFile, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetSize(p.maskW, p.maskH)
        icon:Show()
        -- Over the portrait's own icon, under the ring.
        win:SetFrameLevel(p:GetFrameLevel() + 1)
        win:Show()
    end
end

local function isSecret(v) return issecretvalue ~= nil and issecretvalue(v) end

-- NPC icons: what NPCs show on a frame whose portrait is set to Icon, a set
-- picked on the Portrait Icons page (Daylight UI's own, or a plugin's from
-- DaylightUI.API's AddNpcPortraits). An icon set is a creature icon for anything you can
-- attack, by its creature type, and one friendly icon for the rest. The type
-- icons sit on a 4 x 4 sheet where cell N is creature type ID N, so a type the
-- game keeps secret (PvP, restricted maps) still picks its cell, since
-- SetSpriteSheetCell takes a secret cell. Types without an icon of their own
-- share the nearest one, and "Not specified" is the plain hostile icon. A
-- mirrored copy of the sheet serves a portrait at a frame's right end.
UF.NPC_CELLS, UF.NPC_UNKNOWN = 16, 10
UF.NPC_ICONS = {
    daylight = { friendly = DUI.MEDIA .. "npc\\friendly.png", foes = DUI.MEDIA .. "npc\\sheet.png",
                 foesMirror = DUI.MEDIA .. "npc\\sheet-flip.png", size = 256 },
    daylightbare = { friendly = DUI.MEDIA .. "npc\\bare\\friendly.png", foes = DUI.MEDIA .. "npc\\bare\\sheet.png",
                     foesMirror = DUI.MEDIA .. "npc\\bare\\sheet-flip.png", size = 256 },
}
-- Menu words, translated by the options window like every menu's.
UF.NPC_LOOKS = { daylight = "Daylight UI icons", daylightbare = "DaylightUI no background" }
UF.NPC_LOOK_ORDER = { "daylight", "daylightbare" }

local function pluginNpcSets()
    local R = DUI.APIReport
    return type(R) == "table" and R.NpcPortraits and R.NpcPortraits() or {}
end

-- The NPC icon sets: the built-in ones, then each plugin's sets. A saved
-- pick whose plugin is off still reads by its name.
function UF.NpcLookChoices()
    local values, order = {}, {}
    for _, k in ipairs(UF.NPC_LOOK_ORDER) do values[k], order[#order + 1] = UF.NPC_LOOKS[k], k end
    for _, s in ipairs(pluginNpcSets()) do values[s.key], order[#order + 1] = s.label, s.key end
    local saved = DUI:Get("UnitFrames", "portraits.npcLook")
    if type(saved) == "string" and not values[saved] then values[saved] = saved:match(":(.+)$") or saved end
    return values, order
end

-- The icon set for a pick: Daylight UI's own, or a plugin's. A plugin that's
-- off leaves Daylight UI's in its place until it's back.
function UF.NpcIconSet(look)
    for _, s in ipairs(pluginNpcSets()) do
        if s.key == look then return s end
    end
    return UF.NPC_ICONS[look] or UF.NPC_ICONS.daylight
end

-- What u shows in f's portrait as an NPC: "icons" on a frame set to Icon, or
-- nil when it shows the frame's own face or model (or is a player or a
-- sample). A frame from when the NPC pick covered every frame keeps what its
-- NPCs showed then (npcFace: "2d", "3d" or "icons") until its menu is used.
function UF.NpcLook(f, u)
    if f.test or type(u) ~= "string" then return nil end
    local mode = f.backdropMode or f.portraitMode
    local look = f.npcFace
    if not look and mode == "class" and type(f.npcLook) == "string" then look = "icons" end
    if not look then return nil end
    local isPlayer = UnitIsPlayer(u)
    if isSecret(isPlayer) or isPlayer ~= false or UnitExists(u) ~= true then return nil end
    return look
end

-- Puts u's NPC icon from f's picked set on tex.
function UF.NpcIcon(f, tex, u, mirror)
    local set = UF.NpcIconSet(f.npcLook)
    local attack = UnitCanAttack("player", u)
    if isSecret(attack) or attack ~= true then
        tex:SetTexture(set.friendly)
        if mirror then tex:SetTexCoord(1, 0, 0, 1) else tex:SetTexCoord(0, 1, 0, 1) end
        return
    end
    local _, id = UnitCreatureType(u)
    if not isSecret(id) and (type(id) ~= "number" or id < 1 or id > UF.NPC_CELLS or id % 1 ~= 0) then
        id = UF.NPC_UNKNOWN
    end
    tex:SetTexture(mirror and set.foesMirror or set.foes)
    tex:SetSpriteSheetCell(id, 4, 4, set.size, set.size)
end

-- Hands a frame the portrait settings it draws with (portraits = the saved
-- portraits table, nil for none).
function UF.WearIcons(f, portraits)
    local p = type(portraits) == "table" and portraits or nil
    f.iconStyle, f.classIcons, f.specIcons = p and p.icons, p and p.classIcons, p and p.specIcons
    f.npcLook = p and p.npc == true and (p.npcLook or "daylight") or nil
end

-- Incoming heals and absorbs: bars hung off the end of the health fill (heals
-- first, absorbs after), fed the client's amounts untouched since they may be
-- secret. Each starts with the frame's angle. A small wedge bar fills the
-- triangle between the fill's angled edge and the segment's square start. The
-- wedge's range is 0..1, so any amount fills it and none empties it, with no
-- comparison needed. With your heals in a color of their own, yours come first
-- (f.heals) and everyone else's after (f.healsOther). A heal absorb runs back
-- from the fill's edge over the health, as the game's frames draw it.
UF.PREDICTION = {
    -- Mostly solid: at half strength the green mixed with the bar's dark back
    -- into a muddy gray-green beside the bright fill.
    heals = { color = { 0.55, 0.95, 0.6 }, alpha = 0.82 },
    ownHeals = { color = { 0.5, 1, 0 }, alpha = 0.82 },          -- the healer role's green
    absorbs = { color = { 0.85, 0.92, 1.0 }, alpha = 0.55 },     -- the overshield's stripes, the same way
    -- The game's shield stripes are blue art that a color can't tint, so heal
    -- absorbs wear Daylight UI's white stripes, which take any.
    -- The bad color itself, so a theme's follows.
    healAbsorbs = { color = Style.INK.BAD, alpha = 0.55, stripes = DUI.MEDIA .. "exec-stripes.png" },
}
-- The frames' own colors by name, so a theme can replace them (Palette.lua).
do
    local P = DUI.Palette
    for _, k in ipairs({ "heals", "ownHeals", "absorbs" }) do P.Role("unit." .. k, UF.PREDICTION[k].color) end
    P.Role("unit.ring", UF.RING_COLOR)
    P.Role("unit.eyeFire", UF.EYE_FIRE)
    P.Role("unit.eyeCore", UF.EYE_CORE)
    P.Roles("unit.crest", UF.CREST_COLORS)
    P.Roles("unit.eliteRing", UF.ELITE_RING_COLORS)
    P.Roles("unit.threat", UF.THREAT_COLORS)
    P.Roles("unit.pvp", UF.PVP_COLORS)
    P.Role("unit.pvp.neutral", UF.PVP_NEUTRAL)
    P.Role("unit.leader", UF.STATUS.leader.color)
    P.Role("unit.rest", UF.STATUS.rest.color)
    P.Role("unit.combat", UF.STATUS.combat.color)
end
-- An overshield: a shield bigger than the missing health. The part that doesn't
-- fit runs back over the health from the frame's end, striped like any shield,
-- with a bright line where it starts.
UF.OVERSHIELD = {
    stripes = "Interface\\RaidFrame\\Shield-Overlay",
    glow = "Interface\\RaidFrame\\Shield-Overshield",
    alpha = 0.55,            -- the stripes over the health (also a shield's alpha)
    glowWidth = 10,
}

-- Every unit button (these and the group headers' buttons) uses this template.
-- PingableUnitFrameTemplate is the game's own (its unit frames use it), so the
-- ping key over a frame pings its unit. The game's ping code reads
-- `self.unit or self:GetAttribute("unit")`, and these buttons keep their unit
-- as `unitToken`, so a ping always follows the secure attribute.
UF.BUTTON_TEMPLATE = "SecureUnitButtonTemplate, PingableUnitFrameTemplate"

function UF.Create(spec)
    local f = CreateFrame("Button", "DaylightUIFrame_" .. spec.unit, UIParent, UF.BUTTON_TEMPLATE)
    f:SetAttribute("unit", spec.unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    -- Clique (and anything else that click-casts) finds its targets here. Only
    -- write into its existing table, never create it: a global by that name
    -- would taint the game's frames that read it.
    if type(ClickCastFrames) == "table" then ClickCastFrames[f] = true end
    -- Set before its parts are made (each takes the frame's level plus its
    -- own), so a frame whose portrait can reach over another (spec.level)
    -- draws fully above it, never the other's bar over the ring.
    if spec.level then f:SetFrameLevel(spec.level) end
    return UF.Build(f, spec)
end

-- Sets up a button as a unit frame: shell, bars, text and whatever extras its
-- spec asks for. The button may be one from UF.Create or one a secure group
-- header made (raid frames), whose unit changes with the roster. Hovering a
-- frame shows its unit's tooltip, placed the way the game places world
-- tooltips (or at the cursor, when the tooltip options say so).
function UF.OnEnter(self)
    local unit = self.unitToken
    if type(unit) ~= "string" or not UnitExists(unit) then return end
    GameTooltip_SetDefaultAnchor(GameTooltip, self)
    GameTooltip:SetUnit(unit)
    if ns.Happiness then ns.Happiness.AddTip(self) end
    ns.TileInfo.AddTip(self)
    GameTooltip:Show()
end

function UF.OnLeave()
    GameTooltip:Hide()
end

-- Scripts on a secure button can't be set in combat (a raid tile can be created
-- then), so this waits for combat to end if needed.
function UF.HookTooltip(f)
    DUI.AfterCombat(function()
        if f.tooltipHooked then return end
        f.tooltipHooked = true
        f:HookScript("OnEnter", UF.OnEnter)
        f:HookScript("OnLeave", UF.OnLeave)
    end)
end

function UF.Build(f, spec)
    f.unitToken, f.spec = f.unitToken or spec.unit, spec
    UF.HookTooltip(f)
    -- Its own copy of the spec's shell options, since UF.ApplyShell and the
    -- aggro colors write into them and raid tiles share one spec.
    local opts = {}
    for key, v in pairs(spec.shell or {}) do opts[key] = v end
    -- Aggro can color its border from a secret flag: the border glow readies
    -- its alarm ring before a fight.
    opts.glowAlarm = true
    Style.Shell(f, opts)
    local media = UF.MediaOf(spec)
    f.media = media
    f.health = Style.Bar(f, nil, media.bars.health)
    f.fxWhere = spec.group == "raid" and "raid" or nil
    DUI.BarFx.Track(f.health, "health", f.fxWhere, spec.unit, nil, UF.FxCfg(f, "health"))
    if spec.power then
        f.power = Style.Bar(f, nil, media.bars.power)
        DUI.BarFx.Track(f.power, "power", f.fxWhere, spec.unit, nil, UF.FxCfg(f, "power"))
        f.separator = Style.Separator(f)
        -- Every power bar, however its frame is wired (unit events, a secure
        -- header's attributes...), see UF.PollPower. Your own polls every
        -- frame, everyone else's share one driver (UF.WatchPower).
        if spec.unit == "player" then
            f:SetScript("OnUpdate", function(self, dt) UF.PollPower(self, dt) end)
        else
            UF.WatchPower(f)
        end
    end
    if spec.slant then
        -- Register the shell first, then everything inside the border.
        Style.Slant(f, nil, 0)
        local inner = { f.health:GetStatusBarTexture(), Style.BarBack(f.health) }
        if f.power then
            inner[#inner + 1] = f.power:GetStatusBarTexture()
            inner[#inner + 1] = Style.BarBack(f.power)
            inner[#inner + 1] = f.separator
        end
        for _, tex in ipairs(inner) do Style.Clip(f, tex, "inner") end
        -- The target mirrors the player: its bars fill from the inner end
        -- (set again in Layout, which can reverse it).
        f.growLeft = spec.slant == "left"
        f.health:SetReverseFill(f.growLeft)
        if f.power then f.power:SetReverseFill(f.growLeft) end
    end
    local overlay = CreateFrame("Frame", nil, f)
    overlay:SetAllPoints(f)
    overlay:SetFrameLevel(f.health:GetFrameLevel() + 3)
    f.overlay = overlay
    -- Icons that sit in the frame's corners need to be over the shell's rounded
    -- corner caps (frame level + 10), or the corner's curve draws across them.
    local badges = CreateFrame("Frame", nil, f)
    badges:SetAllPoints(f)
    badges:SetFrameLevel(f:GetFrameLevel() + 11)
    f.badges = badges
    f.percentText = Style.Text(overlay, 12, "RIGHT", media.fonts.health)
    if f.power then
        -- A small number on the power bar's inner end (off by default).
        f.powerText = Style.Text(overlay, 10, spec.slant == "left" and "LEFT" or "RIGHT", media.fonts.power)
        f.powerText:Hide()
    end
    if spec.unit == "player" and f.power then
        -- Druid forms hide your mana, so show a thin strip of it along the
        -- bottom of the power bar while they do.
        f.altMana = UF.CreateAltMana(f, f.power, media.bars.power, spec.slant and true or false, spec.slant == "left")
        UF.CreateCost(f, spec)
    end
    -- The power line a style can hang under the frame, created with the frame
    -- (a party button may be created mid-fight). Hidden until a style needs it.
    if spec.styled and f.power then ns.PowerBar.CreateLine(f) end
    if spec.tab then
        -- Frames with a tab only show the name there. The tab lives in a frame
        -- that clips it at the body's top edge, so it can slide up from behind
        -- the body (Arrive.lua).
        f.tabClip = CreateFrame("Frame", nil, f)
        f.tabClip:SetFrameLevel(overlay:GetFrameLevel() + 1)
        f.tab = CreateFrame("Frame", nil, f.tabClip)
        f.tab:SetFrameLevel(overlay:GetFrameLevel() + 1)
        Style.Shell(f.tab, { borderPx = UF.TAB_BORDER, glowAlarm = true })
        if spec.slant then Style.Slant(f.tab, nil, 0) end
        f.nameText = Style.Text(f.tab, 12, "CENTER", media.fonts.name)
    else
        f.nameText = Style.Text(overlay, 13, "CENTER", media.fonts.name)
    end
    if spec.marker then
        -- The raid marker sits in the name tab, before the name.
        f.marker = (f.tab or badges):CreateTexture(nil, "OVERLAY")
        f.marker:SetTexture(UF.MARKER_SHEET)
        f.marker:SetSize(UF.MARKER_SIZE, UF.MARKER_SIZE)
        f.marker:Hide()
        f.markerNudge = { x = 0, y = 0 }   -- UF.Layout's markerX/Y
    end
    UF.CreatePrediction(f)
    if spec.dots then UF.CreateDots(f) end
    if spec.leaderIcon or spec.cornerIcons then
        f.leaderIcon = badges:CreateTexture(nil, "OVERLAY", nil, 2)
        f.leaderIcon:SetTexture(DUI.MEDIA .. UF.STATUS.leader.file)
        local c = UF.STATUS.leader.color
        DUI.Palette.Paint(f.leaderIcon, "SetVertexColor", c, 1)
        f.leaderIcon:Hide()
    end
    -- A ready check answer (UF.UpdateReady), for party and raid buttons.
    if spec.group then
        f.readyIcon = badges:CreateTexture(nil, "OVERLAY", nil, 3)
        f.readyIcon:Hide()
        f.summonIcon = badges:CreateTexture(nil, "OVERLAY", nil, 3)
        f.summonIcon:SetTexture(DUI.MEDIA .. UF.SUMMON_FILE)
        f.summonIcon:Hide()
        f.rezIcon = badges:CreateTexture(nil, "OVERLAY", nil, 3)
        f.rezIcon:SetTexture(DUI.MEDIA .. UF.REZ_FILE)
        f.rezIcon:Hide()
        ns.TileInfo.Create(f, badges)
    end
    -- A tile has no portrait to hang the role icon from, so it gets its own
    -- badge in a free corner. A portrait frame's lives in the status set below,
    -- next to the others.
    if spec.role and (not spec.portrait or spec.cornerIcons) then
        f.roleIcon = badges:CreateTexture(nil, "OVERLAY", nil, 2)
        f.roleIcon:SetTexture(UF.ROLE_ICON_TEXTURE)
        f.roleIcon:Hide()
    end

    if spec.portrait then
        UF.CreatePortrait(f)
        UF.CreateStatus(f)
        -- A style's backdrop (Card), made with the frame like the power line.
        if spec.styled then UF.CreateBackdrop(f) end
    end
    if spec.classification and f.tab then
        UF.CreateCrest(f)
    end
    if spec.threatTag then UF.CreateThreatTag(f) end
    return f
end

-- The threat tag: a small tab like the name's, on the frame's inner end.
function UF.CreateThreatTag(f)
    local tag = CreateFrame("Frame", nil, f)
    tag:SetFrameLevel(f.overlay:GetFrameLevel() + 1)
    Style.Shell(tag, { borderPx = UF.TAB_BORDER })
    if f.spec.slant then Style.Slant(tag, nil, 0) end
    local fonts = UF.MediaOf(f.spec).fonts
    tag.text = Style.Text(tag, 10, "CENTER", fonts.threat or fonts.health)
    tag.text:SetPoint("CENTER", tag, "CENTER", 0, 0)
    tag:Hide()
    f.threatTag = tag
end

-- A piece moved off its frame (a free power bar, portrait or threat tag) lives
-- on UIParent at its default level. The target frame sits much higher (spec
-- level 30), so one dragged over it drew underneath. It goes above the frame
-- and everything on it, as on the player frame.
UF.PIECE_LIFT = 15
-- A free portrait sits over the other free pieces, as the ring sits over the
-- frame's own bars, so its level badge stays on top of a free power bar.
UF.PORTRAIT_LIFT = 5
function UF.LiftPiece(h, f, over)
    h:SetFrameLevel(f:GetFrameLevel() + UF.PIECE_LIFT + (over or 0))
end

-- The standalone tag (target.threatTagAt = "free"): a holder on UIParent with
-- its own mover, the tag moved into it. Never anchored to the protected frame.
-- It shows and hides with the frame through its scripts, and fades with it
-- (the frame's fade list, Units.lua).
UF.THREAT_KEY = "unitframes.targetThreat"
function UF.CreateThreatHolder(f)
    local h = CreateFrame("Frame", "DaylightUIThreatTag_target", UIParent)
    UF.LiftPiece(h, f)
    h:SetSize(UF.THREAT_TAG_W, UF.TAB_HEIGHT)
    h:Hide()
    f.threatHolder = h
    f:HookScript("OnShow", function()
        if f.threatTag:GetParent() == h then h:Show() end
    end)
    f:HookScript("OnHide", function() h:Hide() end)
    return h
end

-- A portrait of its own (<unit>.portraitAt = "free"): a holder on UIParent with
-- its own mover, the portrait and the icons riding on it moved into it. Built
-- like the threat tag's: never anchored to the frame, shown and hidden with it,
-- faded with it (the frame's fade list, Units.lua).
UF.PORTRAIT_FREE = { player = "unitframes.playerPortrait", target = "unitframes.targetPortrait",
                     focus = "unitframes.focusPortrait" }
function UF.CreatePortraitHolder(f)
    local unit = f.spec.unit
    local h = CreateFrame("Frame", "DaylightUIPortrait_" .. unit, UIParent)
    UF.LiftPiece(h, f, UF.PORTRAIT_LIFT)
    h:SetSize(40, 40)
    h.key = UF.PORTRAIT_FREE[unit]
    h:Hide()
    f.portraitHolder = h
    f:HookScript("OnShow", function() if h.want then h:Show() end end)
    f:HookScript("OnHide", function() h:Hide() end)
    return h
end

-- A portrait on its own still targets on a left click and opens the unit's menu
-- on a right click, like the frame. The holder is a plain frame of Daylight UI's
-- (it hides and shows in a fight), so the click is a secure button inside the
-- frame laid over the holder's spot: never anchored to the holder, since a
-- protected frame can't be. It shows with its frame, so the unit watch drives it.
-- Placed out of combat only: after a layout and after the holder's mover applies.
function UF.PlacePortraitClick(f)
    if InCombatLockdown() then return end
    local h, b = f.portraitHolder, f.portraitClick
    if not h then return end
    if not f.portraitFree then
        if b then b:Hide() end
        return
    end
    if not b then
        b = CreateFrame("Button", nil, f, "SecureUnitButtonTemplate")
        b:SetAttribute("useparent-unit", true)
        b:SetAttribute("*type1", "target")
        b:SetAttribute("*type2", "togglemenu")
        b:RegisterForClicks("AnyUp")
        b:SetScript("OnEnter", function() UF.OnEnter(f) end)
        b:SetScript("OnLeave", UF.OnLeave)
        if type(ClickCastFrames) == "table" then ClickCastFrames[b] = true end
        f.portraitClick = b
    end
    -- The holder's offsets are in its own scale, the button's in the frame's.
    local k = h:GetEffectiveScale() / b:GetEffectiveScale()
    b:ClearAllPoints()
    local placed = false
    for i = 1, h:GetNumPoints() do
        local point, rel, relPoint, x, y = h:GetPoint(i)
        -- Only onto frames the button may anchor to: the screen or a secure frame.
        if type(rel) == "nil" or rel == UIParent or (type(rel) == "table" and rel.IsProtected and rel:IsProtected()) then
            b:SetPoint(point, rel or UIParent, relPoint, (x or 0) * k, (y or 0) * k)
            placed = true
        end
    end
    if not placed then
        -- Held by another piece of Daylight UI's: stand on the same spot of the screen.
        local cx, cy = h:GetCenter()
        if not cx then b:Hide() return end
        b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * k, cy * k)
    end
    b:SetSize(h:GetWidth() * k, h:GetHeight() * k)
    b:SetFrameStrata(h:GetFrameStrata())
    b:SetFrameLevel(h:GetFrameLevel() + 20)
    b:Show()
end

-- Each frame inside the portrait keeps its place above the portrait when the
-- portrait changes level: its offset is noted the first time it is seen, before
-- the portrait moves, and set again outright, so the ring stays over the band
-- whether or not the client moves children along with their parent.
-- A frame's level, or nil for one the game has locked: its own frames can sit
-- inside Daylight UI's (an aura icon it draws there) and refuse every call from
-- an addon while auras are secret. Those are left where the game puts them.
local function levelOf(frame)
    local ok, level = pcall(frame.GetFrameLevel, frame)
    if ok and type(level) == "number" and not isSecret(level) then return level end
end
local function noteLevels(frame)
    for _, c in ipairs({ frame:GetChildren() }) do
        local level = levelOf(c)
        if level then
            if type(c.levelOffset) == "nil" then c.levelOffset = level - frame:GetFrameLevel() end
            noteLevels(c)
        end
    end
end
-- A frame a player placed in Layers keeps its level (c.layerOwn).
local function relevel(frame)
    for _, c in ipairs({ frame:GetChildren() }) do
        if c.levelOffset and not c.layerOwn and levelOf(c) then
            c:SetFrameLevel(frame:GetFrameLevel() + c.levelOffset)
            relevel(c)
        end
    end
end
UF.NoteLevels, UF.Relevel, UF.LevelOf = noteLevels, relevel, levelOf

-- Puts the portrait, and the status icons that ride on it, on the frame or in
-- its holder. Pieces inside the secure frame can't be anchored to a frame of
-- the addon's own, so the icons go along with the ring.
function UF.HomePortrait(f)
    local p = f.portrait
    local home = f.portraitFree and f.portraitHolder or f
    noteLevels(p)
    if p:GetParent() ~= home then p:SetParent(home) end
    p:SetFrameLevel(home:GetFrameLevel() + (home == f and 6 or 1))
    relevel(p)
    local st = f.status
    if st then
        -- The player can keep the icons on the frame instead (portraitIconsStay).
        if f.iconsStay then home = f end
        if st:GetParent() ~= home then
            st:SetParent(home)
            st:ClearAllPoints()
            st:SetAllPoints(home)
        end
        st:SetFrameLevel(p:GetFrameLevel() + 6)
    end
end

function UF.LayoutThreatTag(f, cfg, side)
    local tag = f.threatTag
    f.showThreatTag = cfg.threatTag ~= false and f.showThreat
    f.threatTagColor = cfg.threatTagColor or "threat"
    local holder = f.threatHolder
    local free = holder and cfg.threatTagAt == "free" or false
    if holder then DUI.Movers.Suspend(UF.THREAT_KEY, not (free and f.showThreatTag)) end
    local inner = f.spec.slant == "left" and "LEFT" or "RIGHT"
    local h = tonumber(cfg.threatTagHeight) or 0
    if h <= 0 then h = tonumber(cfg.tabHeight) or UF.TAB_HEIGHT end
    if cfg.threatTagSlant == false then side = nil end
    local cut = side and Pixel.Snap(f, h * UF.FrameSlope(cfg)) or 0
    local w = Pixel.Snap(f, (tonumber(cfg.threatTagWidth) or UF.THREAT_TAG_W) + cut)
    local nx, ny = tonumber(cfg.threatTagX) or 0, tonumber(cfg.threatTagY) or 0
    tag:ClearAllPoints()
    if free then
        if tag:GetParent() ~= holder then tag:SetParent(holder) end
        holder:SetScale(DUI.Movers.Scale(UF.THREAT_KEY))
        holder:SetSize(w, h)
        tag:SetFrameLevel(holder:GetFrameLevel() + 1)
        tag:SetPoint("CENTER", holder, "CENTER", 0, 0)
        holder:SetShown(f:IsShown())
    else
        if tag:GetParent() ~= f then tag:SetParent(f) end
        if holder then holder:Hide() end
        tag:SetFrameLevel(f.overlay:GetFrameLevel() + 1)
        if f.nameRow then
            -- Off the bar's inner end, level with it (the name row's inner end
            -- holds the health number).
            local away = inner == "LEFT" and "RIGHT" or "LEFT"
            tag:SetPoint(away, f, inner, (inner == "LEFT" and -1 or 1) * 3 + nx, ny)
        elseif f.tabAt == "inner" and f.tab and f.tab:IsShown() then
            -- The name tab took the inner corner, so go just outward of it.
            local outer = inner == "LEFT" and "RIGHT" or "LEFT"
            tag:SetPoint("BOTTOM" .. inner, f.tab, "BOTTOM" .. outer, (inner == "LEFT" and 1 or -1) * 2 + nx, ny)
        else
            -- Clear of the frame's angled end, outlines overlapping like the name tab.
            tag:SetPoint("BOTTOM" .. inner, f, "TOP" .. inner, (inner == "LEFT" and 1 or -1) * (f.cut or 0) + nx, -Pixel.Px(f, 1) + ny)
        end
    end
    tag:SetSize(w, h)
    if f.spec.slant then Style.Slant(tag, side, cut, nil, UF.FlipAt(f, side)) end
    local shell = Style.GetShell(tag)
    Style.LayoutShell(shell)
    shell:SetShown(cfg.threatTagBox ~= false)
    local size = tonumber(cfg.threatTagSize) or 0
    if size <= 0 then size = math.max(8, math.floor(h * 0.62 + 0.5)) end
    Style.SetTextSize(tag.text, size)
    tag.text:ClearAllPoints()
    -- Centered in the part that's clear of its angled end.
    tag.text:SetPoint("CENTER", tag, "CENTER", (inner == "LEFT" and 1 or -1) * cut / 2, 0)
    if not f.showThreatTag then tag:Hide() end
end

-- The tag's number color (target.threatTagColor): "threat" is orange close to
-- pulling and red once it's on you, or "white", or "accent". level: plain or nil.
local function paintTag(f, level)
    local fs, mode = f.threatTag.text, f.threatTagColor
    if mode == "accent" then return Style.InkText(fs, "pop") end
    local c = mode ~= "white" and level and UF.THREAT_COLORS[level]
    if c then DUI.Palette.Paint(fs, "SetTextColor", c, 1) else Style.InkText(fs, "VALUE") end
end

-- Your threat on the unit as a percent of the pull: a plain number, a secret
-- one (a boss, written whole in white), or nil to hide the tag.
function UF.ShowThreatTag(f, pct, level)
    local tag = f.threatTag
    if not tag then return end
    if not f.showThreatTag or type(pct) == "nil" then
        tag:Hide()
        return
    end
    if isSecret(pct) then
        tag.text:SetFormattedText("%.0f%%", pct)
        paintTag(f, nil)
    else
        tag.text:SetFormattedText("%d%%", math.floor(pct + 0.5))
        paintTag(f, level)
    end
    tag:Show()
end

-- A tile name's alignment setting to its justify value.
UF.NAME_ALIGN = { left = "LEFT", center = "CENTER", right = "RIGHT" }

-- Places a text where the layout wants it plus the player's own nudge (nx, ny).
-- Never read it back with GetPoint: a text showing a secret (health in combat
-- or a battleground) has secret anchoring, and its offsets come back secret.
function UF.PlaceText(fs, p, rel, rp, x, y, nx, ny)
    fs:SetPoint(p, rel, rp, x + (tonumber(nx) or 0), y + (tonumber(ny) or 0))
end

-- Where a frame's health text sits along its bar (healthTextPos inner |
-- center | outer). Returns the anchor's side ("LEFT", "RIGHT" or "" for the
-- middle), the direction that points inward from it, and a function giving
-- the room the angled end needs there (only the inner end is angled).
function UF.HealthTextSpot(f, cfg)
    local inner = f.spec.slant == "left" and "LEFT" or "RIGHT"
    local outer = inner == "LEFT" and "RIGHT" or "LEFT"
    local pos = cfg.healthTextPos
    if pos == "center" then return "", 0, function() return 0 end end
    local h = pos == "outer" and outer or inner
    local dir = h == "LEFT" and 1 or -1
    -- At the outer end it keeps clear of that end's own angle, when it has one.
    if h == outer then return h, dir, function() return f.outerCut or 0 end end
    return h, dir, function(cut) return cut or 0 end
end

-- The nine spots a tile icon can sit in (role, marker, leader, dispel). sx/sy
-- point inward from that spot, so one padding insets any of them.
UF.ICON_SPOTS = {
    topleft = { "TOPLEFT", 1, -1 }, top = { "TOP", 0, -1 }, topright = { "TOPRIGHT", -1, -1 },
    left = { "LEFT", 1, 0 }, center = { "CENTER", 0, 0 }, right = { "RIGHT", -1, 0 },
    bottomleft = { "BOTTOMLEFT", 1, 1 }, bottom = { "BOTTOM", 0, 1 }, bottomright = { "BOTTOMRIGHT", -1, 1 },
}

-- Puts a texture, text or frame at a named spot of rel, padX/padY in from it,
-- nudged by nx/ny.
function UF.PlaceIcon(obj, rel, spot, padX, padY, nx, ny)
    local s = UF.ICON_SPOTS[spot] or UF.ICON_SPOTS.center
    obj:ClearAllPoints()
    obj:SetPoint(s[1], rel, s[1], s[2] * (padX or 0) + (tonumber(nx) or 0), s[3] * (padY or 0) + (tonumber(ny) or 0))
end

-- A frame's own icon (marker, crown, role, dispel) at a spot: one of the nine
-- on rel, padX/padY in from it (UF.PlaceIcon), or one of the eight around the
-- frame f itself (Spots: above, below, beside, off a corner), nudged by nx/ny.
function UF.PlaceSpot(obj, f, rel, spot, padX, padY, nx, ny)
    if UF.ICON_SPOTS[spot] or not ns.Spots.Valid(spot) then
        return UF.PlaceIcon(obj, rel, spot, padX, padY, nx, ny)
    end
    local L = ns.Spots.Layout(spot, "center", { w = f:GetWidth() }, { x = nx, y = ny })
    obj:ClearAllPoints()
    obj:SetPoint(L.point, f, L.relPoint, L.x, L.y)
end

-- How far in from its spot a corner icon sits: 1px, plus the angled end's width
-- on that side so it never sits in the cut (f.cut, from UF.Layout).
function UF.CornerPad(f, spot)
    local s = UF.ICON_SPOTS[spot] or UF.ICON_SPOTS.center
    local cut = f.cut or 0
    if cut > 0 and ((f.spec.slant == "right" and s[2] < 0) or (f.spec.slant == "left" and s[2] > 0)) then
        return 1 + cut
    end
    return 1
end

-- The room a small frame's name leaves for its health text: samples of the
-- chosen format (Health.FormatSample) for a full bar of UF.HEALTH_ROOM_VALUE
-- and for one hurt to UF.HEALTH_ROOM_HURT percent ("Missing health" reads "-0"
-- when full but "-3.2K" in a fight), the wider measured in the health text's
-- font, plus a gap, and never less than UF.HEALTH_ROOM (what a percent alone
-- always had). A sample is plain text, so it measures in combat too, when the
-- real health may be secret.
UF.HEALTH_ROOM, UF.HEALTH_ROOM_VALUE, UF.HEALTH_ROOM_GAP, UF.HEALTH_ROOM_HURT = 26, 10000, 4, 68
function UF.HealthTextRoom(f, cfg)
    if not f.percentText then return UF.HEALTH_ROOM end
    local format, sign = cfg.healthText or "percent", cfg.percentSign == true
    local widest
    for _, pct in ipairs({ 100, UF.HEALTH_ROOM_HURT }) do
        local fmt, a, b = DUI.Health.FormatSample(format, pct, UF.HEALTH_ROOM_VALUE * pct / 100, sign)
        local w = UF.MeasureText(f.percentText, fmt:format(a, b))
        if w and (not widest or w > widest) then widest = w end
    end
    if not widest then return UF.HEALTH_ROOM end
    return math.max(UF.HEALTH_ROOM, math.ceil(widest) + UF.HEALTH_ROOM_GAP)
end

-- A tile's name: inside the health bar, clear of the angled end. A tall tile
-- (UF.TALL_TILE or more) puts it along the top and the health text along the
-- bottom so the two never meet. SetTileName stores what PlaceTileName needs (a
-- party button places it later, from UF.SizeTab).
function UF.SetTileName(f, cfg, text)
    -- Clear of each angled end: the inner one (cut) and the outer one, set on its own.
    local ends, _, innerOn, outerOn = UF.FrameEnds(f, cfg)
    local slope = UF.FrameSlope(cfg)
    local full = ends and Pixel.Snap(f, cfg.height * slope) or 0
    local cut, outerCut = innerOn and full or 0, outerOn and full or 0
    local inner = f.spec.slant
    local cutL = inner == "left" and cut or (inner == "right" and outerCut) or 0
    local cutR = inner == "right" and cut or (inner == "left" and outerCut) or 0
    local pos = ((f.spec.group or ns.Spots.Valid(cfg.namePos)) and cfg.namePos) or "bar"
    f.tileName = {
        cutL = cutL, cutR = cutR,
        showPercent = cfg.showPercent == true,
        -- The health text at the outer end hands the name the inner half.
        healthOuter = cfg.healthTextPos == "outer",
        x = tonumber(cfg.nameX) or 0, y = tonumber(cfg.nameY) or 0,
        justify = (f.spec.group and UF.NAME_ALIGN[cfg.nameAlign]) or "CENTER",
        -- "bar": across the bar (above). Otherwise a Spots spot (namePos). A
        -- big frame (player, target...) only comes here for a spot.
        pos = pos,
        box = { w = cfg.width, h = cfg.height, padX = 3, padY = 2,
                cutL = cutL, cutR = cutR },
        -- A group tile's name outside the tile sits on a name tab (nameTag).
        -- A style with a name row has that row above the frame instead.
        tag = (f.spec.group and not f.nameRow and cfg.nameTag ~= false and UF.TAG_SPOTS[pos]) == true,
        cut = cut > 0 and f.spec.slant or nil,
        slope = slope,
        flip = innerOn and cfg.slantUnder == true,
    }
    if f.tileName.tag then
        local size = text and tonumber(text.name) or 12
        f.tileName.tagH = Pixel.Snap(f, math.max(tonumber(cfg.tabHeight) or UF.TAB_HEIGHT, size + 6))
        if not f.nameTag then
            UF.CreateNameTag(f)
            UF.ApplyShell(f, cfg)   -- give the new tab this frame's tab border
        end
    end
    f.tileName.healthRoom = UF.HealthTextRoom(f, cfg)
    f.tallTile = (f.spec.group and cfg.height >= UF.TALL_TILE) == true
    -- A frame that isn't a compact tile keeps its health text at the inner end
    -- (a tall one without the big number puts it along the bottom), so the name
    -- stays in the outer half, as UF.PlaceBarName does.
    f.tileName.outerHalf = not f.spec.compact and (cfg.bigNumber == true or not f.tallTile)
end

-- A tile name at a spot (namePos), with a single anchor so it may run past the
-- tile. Outside left or right, the room beside the tile is up to the player.
local NAME_GROW = { topleft = "right", left = "right", bottomleft = "right", topright = "left", right = "left",
                    bottomright = "left", top = "center", center = "center", bottom = "center",
                    above = "center", below = "center", outtopleft = "left", outbottomleft = "left",
                    outtopright = "right", outbottomright = "right" }
local NAME_JUSTIFY = { right = "LEFT", left = "RIGHT", center = "CENTER" }

-- Outside spots, where a tile's name gets the name tab behind it.
UF.TAG_SPOTS = { above = true, below = true, outleft = true, outright = true, outtopleft = true,
                 outtopright = true, outbottomleft = true, outbottomright = true }

-- The name tab of a group tile whose name sits outside it: the same dark tab
-- the player and target wear, made the first time it's wanted.
function UF.CreateNameTag(f)
    local tag = CreateFrame("Frame", nil, f.overlay)
    tag:SetFrameLevel(f.overlay:GetFrameLevel() + 1)
    Style.Shell(tag, { borderPx = UF.TAB_BORDER })
    Style.Slant(tag, nil, 0)
    tag:Hide()
    f.nameTag = tag
    return tag
end

-- Shows or hides the tile's name tab, fading either way.
function UF.ShowNameTag(f, on)
    local tag = f.nameTag
    if not tag or f.nameTagOn == on then return end
    f.nameTagOn = on
    DUI.Motion.AlphaTo(tag, on and 1 or 0, DUI.Motion.NORMAL, true)
end

-- A secret name (anyone in a restricted instance or a PvP match) can't be cut
-- to the Max name length, so its text gets the width of that many letters and
-- the client cuts it short with "...". w is the width it has otherwise (0 =
-- none). Plain names are cut by letters (UF.LimitName) and keep w.
local measure
-- How wide a plain text is in fs's font, or nil. It's measured on a text of
-- its own: once a frame's text has shown a secret name (anyone in an instance
-- or a PvP match), the client can answer a secret width for it even after a
-- plain name, and the tab fell back to half the frame.
function UF.MeasureText(fs, text)
    if type(text) ~= "string" or isSecret(text) then return nil end
    local font, size, flags = fs:GetFont()
    if not font then return nil end
    measure = measure or UIParent:CreateFontString(nil, "BACKGROUND")
    measure:Hide()
    if measure:SetFont(font, size, flags) == false then return nil end
    measure:SetText(text)
    local sw = measure:GetStringWidth()
    if type(sw) == "number" and not isSecret(sw) then return sw end
end

-- The room a name has, kept as it's given: read back from the text it can
-- come back secret once the text has shown a secret name. A secret name
-- can't be measured or shortened, so it gets no width at all and the client
-- never cuts it with "..." (the game hides only first names, which fit),
-- unless Max name length caps it.
function UF.NameWidth(f, w)
    f.nameRoom = w
    local n = f.nameLimitLen
    if f.nameSecret and not (f.spec and f.spec.group) and not (type(n) == "number" and n > 0) then w = 0 end
    f.nameText:SetWidth(w)
end

-- Writes a unit's name and sizes what holds it. A name too wide for its room
-- loses whole letters off its end, never ending in "...".
function UF.WriteName(f, full)
    local function write(text)
        local name = UF.NameText(f, UF.LimitName(text, f.nameLimitLen))
        f.nameSecret = isSecret(name)
        f.nameText:SetText(name)
        if f.tab then UF.SizeTab(f, name) elseif f.nameTag then UF.SizeNameTag(f, name) end
        return name
    end
    local name = write(full)
    if isSecret(full) or type(full) ~= "string" then return name end
    local function fits(text)
        local sw, room = UF.MeasureText(f.nameText, text), f.nameRoom
        return not sw or type(room) ~= "number" or room <= 1 or sw <= room
    end
    local plain = UF.LimitName(full, f.nameLimitLen)
    if fits(plain) then return name end
    for n = (strlenutf8 and strlenutf8(plain) or #plain) - 1, 1, -1 do
        local cut = UF.LimitName(plain, n)
        if fits(cut) or n == 1 then return write(cut) end
    end
    return name
end

function UF.NameCap(f, w)
    local n = f.nameLimitLen
    if not f.nameSecret or type(n) ~= "number" or n <= 0 then return w end
    local size = select(2, f.nameText:GetFont())
    local sample = string.rep(UF.NAME_SAMPLE, math.ceil(n / #UF.NAME_SAMPLE)):sub(1, n)
    local cap = UF.MeasureText(f.nameText, sample)
    if cap and cap <= 0 then cap = nil end
    cap = (cap or n * (size or 12) * 0.55) + 2
    if w and w > 0 then return math.min(w, cap) end
    return cap
end
-- Letters of an everyday width, to size n of them.
UF.NAME_SAMPLE = "Sandfurh"

-- The tab fits the name, up to the tile's width. A secret name can't be
-- measured, so it takes the tile's width.
function UF.SizeNameTag(f, name)
    local tag, t = f.nameTag, f.tileName
    if not (tag and t and t.tag) then return end
    local sl = Style.GetSlant(tag)
    local extra = 2 * UF.TAB_PAD + ((sl and sl.side) and sl.cut or 0)
    local fw = f:GetWidth()
    if not isSecret(name) and name == nil then name = f.nameText:GetText() end
    local w = fw
    local cap = isSecret(name) and UF.NameCap(f, 0) or 0
    if cap > 0 then w = math.min(fw, cap + extra) end
    if not isSecret(name) and name ~= nil then
        local sw = UF.MeasureText(f.nameText, name)
        if sw then w = math.min(sw + extra, fw) end
    end
    w = Pixel.Snap(f, math.max(30, w))
    tag:SetWidth(w)
    UF.NameWidth(f, math.max(1, w - extra + 2))
end

-- The tab sits where the name would, flush on the tile's edge above or below
-- it (outlines overlapping, as the player's tab), and the name in its middle.
local function placeNameTag(f, t)
    local tag, fs = f.nameTag, f.nameText
    local h = t.tagH or UF.TAB_HEIGHT
    tag:SetHeight(h)
    tag:ClearAllPoints()
    local px = Pixel.Px(f, 1)
    if t.pos == "above" or t.pos == "below" then
        local up = t.pos == "above"
        tag:SetPoint(up and "BOTTOM" or "TOP", f, up and "TOP" or "BOTTOM", t.x, (up and -px or px) + t.y)
    elseif t.pos == "outleft" or t.pos == "outright" then
        local left = t.pos == "outleft"
        tag:SetPoint(left and "RIGHT" or "LEFT", f, left and "LEFT" or "RIGHT", (left and -2 or 2) + t.x, t.y)
    else
        local L = ns.Spots.Layout(t.pos, NAME_GROW[t.pos] or "center", t.box, { x = t.x, y = t.y })
        tag:SetPoint(L.point, f.health or f, L.relPoint, L.x, L.y)
    end
    -- Angled like the tile, at the same end, leaning the same way.
    Style.Slant(tag, t.cut, t.cut and Pixel.Snap(f, h * (t.slope or UF.SLANT)) or 0, nil,
        (t.cut and t.flip) and t.cut or nil)
    Style.LayoutShell(Style.GetShell(tag))
    fs:SetPoint("CENTER", tag, "CENTER", 0, 0)
    fs:SetJustifyH("CENTER")
    UF.SizeNameTag(f)
end

local function placeNameAtSpot(f, t)
    local fs = f.nameText
    fs:ClearAllPoints()
    fs:SetWidth(UF.NameCap(f, 0))
    if t.tag and f.nameTag then return placeNameTag(f, t) end
    if t.pos == "outleft" or t.pos == "outright" then
        local left = t.pos == "outleft"
        fs:SetPoint(left and "RIGHT" or "LEFT", f, left and "LEFT" or "RIGHT", (left and -4 or 4) + t.x, t.y)
        fs:SetJustifyH(left and "RIGHT" or "LEFT")
        return
    end
    local grow = NAME_GROW[t.pos] or "center"
    local L = ns.Spots.Layout(t.pos, grow, t.box, { x = t.x, y = t.y })
    fs:SetPoint(L.point, f.health or f, L.relPoint, L.x, L.y)
    fs:SetJustifyH(NAME_JUSTIFY[grow])
end

function UF.PlaceTileName(f)
    local t = f.tileName
    -- The name lives in its tab while it has one, else back on the tile.
    if f.nameTag then f.nameText:SetParent(t.tag and f.nameTag or f.overlay) end
    if t.pos ~= "bar" and ns.Spots.Valid(t.pos) then return placeNameAtSpot(f, t) end
    local leftPad = 3 + (t.cutL or 0)
    local rightPad = 3 + (t.cutR or 0)
    -- Target of target and pet: clear of the health text, when it's shown, as
    -- wide as its format makes it ("4,100 | 62%" needs far more than "62").
    local textLeft = (f.spec.slant == "left") ~= (t.healthOuter == true)
    if not f.spec.group and t.showPercent then
        local room = t.healthRoom or UF.HEALTH_ROOM
        if textLeft then leftPad = leftPad + room else rightPad = rightPad + room end
    end
    if t.outerHalf then
        local half = f:GetWidth() * 0.5
        if textLeft then leftPad = math.max(leftPad, half)
        else rightPad = math.max(rightPad, half) end
    end
    local top = f.tallTile and -3 or 0
    local a, b = f.tallTile and "TOPLEFT" or "LEFT", f.tallTile and "TOPRIGHT" or "RIGHT"
    f.nameText:ClearAllPoints()
    f.nameText:SetPoint(a, f.health, a, leftPad + t.x, top + t.y)
    f.nameText:SetPoint(b, f.health, b, -rightPad + t.x, top + t.y)
    f.nameText:SetJustifyH(t.justify)
end

-- The frame's own border, corners and shadow (<frame>.shell, own = true), or
-- General > Appearance's (the spec's own for raid tiles). Its name and threat
-- tabs and Ribbon's power line keep half the frame's border, as they do with
-- General's. Laid out by the caller (UF.Layout lays out every shell it touches).
-- Also applies the Colors page's empty part opacity (colors.backAlpha) to the
-- frame's own dark inside. Below Style.BAR_BACK_ALPHA (the default) both thin
-- together, so the world shows through the missing health and power, like the
-- classic UI. The bar backgrounds are painted at it (UF.SetBackColor, used by
-- gradients and Dark mode too) unless the frame's page gives them their own.
function UF.BackAlpha()
    local a = UF.colors and tonumber(UF.colors.backAlpha)
    if not a then return Style.BAR_BACK_ALPHA end
    return math.max(0, math.min(1, a))
end

-- A frame's own empty-part look for one bar ("Health" or "Power"), or nil
-- when its page leaves it to the Colors page.
function UF.BackLook(cfg, bar)
    local mode = type(cfg) == "table" and cfg["back" .. bar]
    if mode ~= "dim" and mode ~= "custom" then return nil end
    local alpha = tonumber(cfg["back" .. bar .. "Alpha"]) or Style.BAR_BACK_ALPHA
    local color = cfg["back" .. bar .. "Color"]
    return { mode = mode, color = type(color) == "table" and color or nil,
             bright = tonumber(cfg["back" .. bar .. "Bright"]) or Style.BAR_BACK_DIM,
             alpha = math.max(0, math.min(1, alpha)) }
end

-- Every power bar the frame may show (inside, on its own, Ribbon's line), so
-- the look is there whichever one PowerBar.Pick hands out later.
local function powerBars(f)
    local list, seen = {}, {}
    local function add(bar)
        if type(bar) == "table" and not seen[bar] then seen[bar] = true; list[#list + 1] = bar end
    end
    add(f.power)
    add(type(f.insidePower) == "table" and f.insidePower.power)
    add(type(f.freePower) == "table" and type(f.freePower.set) == "table" and f.freePower.set.power)
    add(type(f.line) == "table" and type(f.line.set) == "table" and f.line.set.power)
    return list
end

-- The backs' opacity rides in their vertex color (UF.SetBackColor): a texture
-- has one alpha in this client, so SetAlpha and the color's alpha overwrite
-- each other. The frame's repaint after a layout puts it on.
function UF.ApplyBack(f, s, cfg)
    local a = UF.BackAlpha()
    local parts = { { "Health", { f.health } }, { "Power", powerBars(f) } }
    for _, part in ipairs(parts) do
        local look = UF.BackLook(cfg, part[1])
        for _, bar in ipairs(part[2]) do bar.backLook = look end
        if look and #part[2] > 0 then a = math.min(a, look.alpha) end
    end
    if s then
        local clear = a < Style.BAR_BACK_ALPHA and math.min(Style.BACKGROUND_ALPHA, a) or nil
        if s.opts.bgAlpha ~= clear then
            s.opts.bgAlpha = clear
            if s.bg then Style.PaintBack(s) end
        end
    end
end

-- A piece's own border, corners and shadow (<piece>.shell with own on: the
-- player's cast bar, the swing timer), else nil for General > Appearance's.
function UF.OwnShell(cfg)
    local s = type(cfg) == "table" and cfg.shell
    if type(s) == "table" and s.own == true then return s end
end

-- Writes a piece's own (or General's, for nil) border, corners and shadow into
-- shell s. The next Slant lays it out. Returns its border in px.
-- part: the piece's border settings, own or not: its Border glow menu lives
-- there and is read whichever border it wears.
function UF.WriteShell(s, own, part)
    if s then
        s.opts.glowFrom = type(part) == "table" and part or nil
        s.opts.borderPx = own and tonumber(own.borderPx) or nil
        s.opts.cornerPx = own and tonumber(own.cornerPx) or nil
        s.opts.shadowPx = own and tonumber(own.shadowPx) or nil
        s.opts.borderAlpha = own and tonumber(own.borderAlpha) or nil
        -- Its own Border color and Shadow color (Style.RestColors).
        s.opts.colorsFrom = own
    end
    return own and tonumber(own.borderPx) or DUI.DB.General().borderPx
end

function UF.ApplyShell(f, cfg)
    local s = Style.GetShell(f)
    if not s then return end
    UF.ApplyBack(f, s, cfg)
    local own = type(cfg.shell) == "table" and cfg.shell.own == true and cfg.shell or nil
    local base = f.spec.shell or {}   -- none for the personal display's body
    s.opts.borderPx = own and tonumber(own.borderPx) or base.borderPx
    s.opts.cornerPx = own and tonumber(own.cornerPx) or base.cornerPx
    s.opts.shadowPx = own and tonumber(own.shadowPx) or base.shadowPx
    s.opts.borderAlpha = own and tonumber(own.borderAlpha) or base.borderAlpha
    -- Its own Border color and Shadow color (Style.RestColors).
    s.opts.colorsFrom = own
    -- Its Border glow menu, read whether or not the border is its own.
    local part = type(cfg.shell) == "table" and cfg.shell or nil
    s.opts.glowFrom = part
    -- Glow color "the unit's class or reaction" asks which pair that is.
    f.glowKeyOf = f.glowKeyOf or function() return UF.GradientKey(f) end
    s.opts.glowKey = f.glowKeyOf
    local tabPx = UF.TAB_BORDER
    if own then
        local px = tonumber(own.borderPx) or 0
        tabPx = px > 0 and UF.TAB_BORDER(px) or 0
    end
    -- The name tab's own look (<frame>.tab, own = true), also used by the
    -- threat tag so the two still match. Ribbon's line keeps the frame's.
    local look = UF.TabLook(cfg)
    for _, tab in pairs({ f.tab or false, f.threatTag or false, f.line or false, f.nameTag or false }) do
        local ts = tab and Style.GetShell(tab)
        if ts then
            if look and tab ~= f.line then
                ts.opts.borderPx = tonumber(look.borderPx) or 0
                ts.opts.cornerPx = tonumber(look.cornerPx)
                ts.opts.shadowPx = tonumber(look.shadowPx)
            else
                ts.opts.borderPx = tabPx
                ts.opts.cornerPx = own and tonumber(own.cornerPx) or nil
                ts.opts.shadowPx = nil
            end
            -- The tab and tags wear the frame's border colors and its glow; a
            -- style's power line wears the power bar's.
            ts.opts.colorsFrom = own
            ts.opts.glowFrom = tab == f.line and (type(cfg.glowPower) == "table" and cfg.glowPower or nil) or part
            ts.opts.borderAlpha = own and tonumber(own.borderAlpha) or nil
        end
    end
    local ts = f.tab and Style.GetShell(f.tab)
    if ts then
        ts.opts.bgColor = UF.TabColor(cfg)
        Style.PaintBack(ts)
    end
end

-- The name tab's background (<frame>.tab.color): dark (the shell's own, nil
-- here), your class, the accent, or a color picked. Class and accent are
-- darkened so the white name on it stays easy to read; a picked color is
-- taken as it is. Read at every layout, so an accent change repaints it.
UF.TAB_TINT = 0.55
function UF.TabColor(cfg)
    local t = type(cfg) == "table" and type(cfg.tab) == "table" and cfg.tab or nil
    local mode = t and t.color
    local r, g, b
    if mode == "class" then
        local _, token = UnitClass("player")
        if DUI.IsSecret(token) then token = nil end
        r, g, b = Style.ClassColor(token)
    elseif mode == "accent" then
        r, g, b = Style.Accent()
    elseif mode == "custom" and type(t.colorCustom) == "table" and type(t.colorCustom[1]) == "number" then
        return t.colorCustom
    else
        return nil
    end
    local k = UF.TAB_TINT
    return { r * k, g * k, b * k }
end

-- The name tab's own settings when it has its own look, else nil.
function UF.TabLook(cfg)
    local t = type(cfg) == "table" and cfg.tab
    if type(t) == "table" and t.own == true then return t end
end

-- Where the name tab sits and how wide it is (a style's name row keeps its
-- place). Stored on the frame for UF.PlaceTab and UF.SizeTab.
UF.TAB_AT = { outer = true, middle = true, inner = true }
UF.TAB_WIDTHS = { fit = true, full = true, fixed = true }
UF.TAB_ALIGNS = { left = "LEFT", center = "CENTER", right = "RIGHT" }
function UF.ReadTab(f, cfg)
    local t = (not f.nameRow and type(cfg.tab) == "table") and cfg.tab or {}
    f.tabWidth = UF.TAB_WIDTHS[t.width] and t.width or "fit"
    f.tabWidthPx = tonumber(t.widthPx) or 90
    -- A full-width tab runs from past the portrait, so always at the outer end.
    f.tabAt = (f.tabWidth ~= "full" and UF.TAB_AT[t.at]) and t.at or "outer"
    f.tabX, f.tabY = tonumber(t.x) or 0, tonumber(t.y) or 0
    f.tabAlign = UF.TAB_ALIGNS[t.align] and t.align or "center"
    f.tabSlant = (t.slant == "on" or t.slant == "off") and t.slant or "frame"
end

-- The frame's height: its own, but never so low that the border eats the bars
-- inside. The border is whole screen pixels (8 by default), so on a small
-- screen it's more UI units. A 20-high pet frame at 1080p only kept its power
-- bar with 0 height of health. In that case the frame grows just enough for
-- the border, the power bar inside, the line between and UF.MIN_HEALTH of
-- health (like the breath bar, the border goes around, not into it).
UF.MIN_HEALTH = 6
-- The line between the health and an inside power bar: the frame's own
-- separatorPx, else the usual. Returns it in the frame's units.
UF.SEP_MAX = 20
function UF.SepPx(f, cfg)
    local n = type(cfg) == "table" and tonumber(cfg.separatorPx) or nil
    n = n and math.max(0, math.min(UF.SEP_MAX, n)) or Style.SEPARATOR_PX
    f.sepPx = n
    return Pixel.Px(f, n)
end
function UF.OuterHeight(f, cfg, T)
    local h = 2 * Pixel.Snap(f, cfg.height / 2)
    local inner = Pixel.Snap(f, UF.MIN_HEALTH)
    if f.power and UF.ShowsPower(cfg) and (ns.PowerBar.Pick(f, cfg) or "inside") == "inside" then
        inner = inner + Pixel.Snap(f, cfg.powerHeight) + UF.SepPx(f, cfg)
    end
    return math.max(h, inner + 2 * T)
end

-- Protected, so only call through DUI.AfterCombat.
-- keepSize: leave the button's own size and scale alone (the raid header sizes
-- its buttons, and may create them during combat).
function UF.Layout(f, cfg, text, keepSize)
    UF.FreeEnds(f)
    local g = DUI.DB.General()
    if not keepSize then
        f:SetScale(f.moverKey and DUI.Movers.Scale(f.moverKey) or g.scale)
        f:SetSize(2 * Pixel.Snap(f, cfg.width / 2), 2 * Pixel.Snap(f, cfg.height / 2))
    end
    UF.ApplyShell(f, cfg)
    local T = Pixel.Px(f, Style.BorderPx(f))
    if not keepSize then f:SetHeight(UF.OuterHeight(f, cfg, T)) end
    -- The style's pieces (ns.STYLES): a name row above and a power line below.
    -- Their room (f.hitTop, f.foot) is read by everything placed above or
    -- below the frame.
    f.style = UF.FrameStyle(f, cfg)
    local style = ns.STYLES[f.style]
    f.nameRow = style.row == true
    f.powerLine = style.line == true
    f.ringShare = style.ring
    f.backdropOn = style.backdrop == true and type(f.backdrop) == "table"
    f.foot = 0
    local rowOn = type(f.tab) == "table" and UF.RowOn(style, cfg)
    f.rowNumber = f.nameRow and style.rowNumber ~= false
    f.lineSquare = style.lineEnds == "square"
    f.hitTop = rowOn and (tonumber(cfg.tabHeight) or UF.TAB_HEIGHT) or 0
    -- Work out the angled end first, since corner icons keep clear of it.
    -- Each end is set on its own (UF.FrameEnds). side is the inner end when
    -- it's angled, as everything placed clear of it expects; ends and under
    -- are the whole shape.
    local ends, under, innerOn, outerOn = UF.FrameEnds(f, cfg)
    local side = innerOn and f.spec.slant or nil
    -- Its own angle, or the shared Slant angle. Pieces placed off the frame
    -- later (the middle cast bar, the swing bars under it) read f.slope.
    f.slope = UF.FrameSlope(cfg)
    local fullCut = ends and Pixel.Snap(f, cfg.height * f.slope) or 0
    local cut = side and fullCut or 0
    f.cut = cut
    f.outerCut = outerOn and fullCut or 0
    -- Read by what hangs under the frame (UF.HangEnds).
    f.ends, f.under, f.endCut = ends, under, fullCut
    -- Party buttons with neither a portrait nor a name tab showing carry their
    -- icons in the corners, like tiles.
    -- A backdrop carries the name on its art, so there's no tab.
    local tabOn = f.tab and not f.backdropOn and ((cfg.showName ~= false and cfg.nameOnBar ~= true) or f.hitTop > 0) or false
    f.cornerMode = f.spec.cornerIcons == true and UF.PortraitMode(f, cfg) == "none" and not tabOn

    f.health:ClearAllPoints()
    -- A happiness stripe inside the pet frame takes a strip off one end
    -- (Happiness.Prepare). The bars stop short of it on a straight edge.
    local band = ns.Happiness and ns.Happiness.Prepare(f, cfg) or nil
    local insetL, insetR = T, T
    if band then
        local reserve = band.w + band.gap + (band.cut or 0)
        if band.side == "left" then insetL = T + reserve else insetR = T + reserve end
    end
    -- Tiles can optionally fill health bottom to top instead of across.
    f.health:SetOrientation(cfg.fillVertical == true and "VERTICAL" or "HORIZONTAL")
    -- The player's power bar may stand on its own, and in Ribbon every power
    -- bar is a line under the frame (PowerBar.lua). Then the frame is all
    -- health and f.power is that bar (laid out further down).
    local where = f.power and ns.PowerBar.Pick(f, cfg) or "inside"
    local freePower, hung = where == "free", where == "line"
    local showPower = f.power and UF.ShowsPower(cfg)
        and (where == "inside" or (freePower and type(f.freePower) == "table") or (hung and type(f.line) == "table"))
    if f.power then
        local was = f.power:IsShown()
        f.power:SetShown(showPower)
        f.separator:SetShown(showPower and where == "inside")
        if f.spec.unit ~= "player" then UF.WatchPower(f, showPower and true or false) end
        -- Power events skip a hidden bar, which catches up when it comes back.
        if showPower and not was and not f.test and type(f.unitToken) == "string" and UnitExists(f.unitToken) then
            UF.UpdatePower(f, true)
        end
    end
    local inside = showPower and where == "inside"
    -- A tile sized by its header can't grow, so a tall power bar stops where
    -- it would leave less than UF.MIN_HEALTH of health.
    local sep = UF.SepPx(f, cfg)
    local powerH = 0
    if inside then
        local room = f:GetHeight() - 2 * T - sep - Pixel.Snap(f, UF.MIN_HEALTH)
        powerH = math.max(Pixel.Px(f, 1), math.min(Pixel.Snap(f, cfg.powerHeight), Pixel.Snap(f, room)))
    end
    -- A portrait on the frame sits over the outer end, and a bar running on
    -- under it hid the last tenth of its range (a centered text sat off the
    -- middle of what shows). Each bar starts where the ring's outline crosses
    -- the bar's edge farthest from the ring's middle: a full bar still meets
    -- the ring with no dark sliver, and a round ring hides only the sliver its
    -- curve takes off a straight end. The empty part and the line between the
    -- bars still run on under the ring, so the frame looks the same.
    -- A ring sized on the frame with its power line (Ribbon) needs the line's
    -- room now, which PowerBar.LayoutLine sets again further down.
    if hung and showPower then
        local lineH, gap = ns.PowerBar.LineSize(f, cfg)
        f.foot = gap + lineH
    end
    local ring = f.portrait and not f.backdropOn and UF.RingShape(f, cfg) or nil
    if ring and (ring.mode == "none" or ring.free) then ring = nil end
    f.ringShape = ring
    local outerIn = (ring and ring.outerRight) and insetR or insetL
    local function clear(y0, y1)
        if not ring then return 0 end
        return math.max(0, math.min(UF.RingEdge(f, ring, y0), UF.RingEdge(f, ring, y1)) - outerIn)
    end
    f.healthRing = clear(T + (inside and (powerH + sep) or 0), f:GetHeight() - T)
    f.powerRing = inside and clear(T, T + powerH) or 0
    local function sides(more)
        if ring and ring.outerRight then return insetL, insetR + more end
        return insetL + more, insetR
    end
    local hL, hR = sides(f.healthRing)
    f.health:SetPoint("TOPLEFT", f, "TOPLEFT", hL, -T)
    if inside then
        local pL, pR = sides(f.powerRing)
        f.power:ClearAllPoints()
        f.power:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", pL, T)
        f.power:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -pR, T)
        f.power:SetHeight(powerH)
        f.separator:ClearAllPoints()
        f.separator:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", insetL, T + powerH)
        f.separator:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -insetR, T + powerH)
        -- At 0 it stays as the health's anchor, too thin to see and not drawn.
        f.separator:SetHeight(math.max(sep, 0.001))
        f.separator:SetAlpha(sep > 0 and 1 or 0)
        f.health:SetPoint("BOTTOMRIGHT", f.separator, "TOPRIGHT", insetR - hR, 0)
    else
        f.health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -hR, T)
    end
    -- Under the ring the empty part runs on to the border, as it did before
    -- the bars stepped clear of it.
    UF.BackToBorder(f.health, ring, f.healthRing)
    local ownPower = type(f.insidePower) == "table" and f.insidePower.power or f.power
    if ownPower then UF.BackToBorder(ownPower, ring, inside and f.powerRing or 0) end
    -- With a backdrop the health is a strip along the foot, over the power,
    -- and the art takes the rest (UF.LayoutBackdrop).
    if f.backdropOn then
        f.health:ClearAllPoints()
        local under = (showPower and where == "inside") and f.separator or nil
        if under then
            f.health:SetPoint("BOTTOMLEFT", under, "TOPLEFT", 0, 0)
            f.health:SetPoint("BOTTOMRIGHT", under, "TOPRIGHT", 0, 0)
        else
            f.health:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", insetL, T)
            f.health:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -insetR, T)
        end
        f.health:SetHeight(Pixel.Snap(f, tonumber(cfg.stripHeight) or UF.STRIP_HEIGHT))
    end

    -- Where the marker, crown and role icon sit (UF.IconSpot). nil means home,
    -- with the name tab or portrait.
    f.markerSpot = f.marker and UF.IconSpot(f, cfg, "markerPos", f.tab and not f.cornerMode) or nil
    f.leaderSpot = f.leaderIcon and UF.IconSpot(f, cfg, "leaderPos", f.status and not f.cornerMode) or nil
    f.roleSpot = f.roleIcon and UF.IconSpot(f, cfg, "rolePos",
        f.status and f.status.icons.role and not f.cornerMode) or nil
    -- At home, the nudges move them from there.
    f.markerNudge = { x = tonumber(cfg.markerX) or 0, y = tonumber(cfg.markerY) or 0 }
    f.leaderNudge = { x = tonumber(cfg.leaderX) or 0, y = tonumber(cfg.leaderY) or 0 }
    f.roleNudge = { x = tonumber(cfg.roleX) or 0, y = tonumber(cfg.roleY) or 0 }
    f.leaderPicked = UF.PickedSize(cfg.leaderPx, UF.CORNER_CROWN)
    f.rolePicked = UF.PickedSize(cfg.roleSize, UF.CORNER_ICON)
    f.showMarker, f.showClassification = cfg.showMarker, cfg.showClassification
    f.crestCircle = cfg.crestCircle ~= false
    f.eliteOutline = cfg.eliteOutline ~= false
    f.eliteDragon = cfg.eliteDragon ~= false
    if f.markerSpot then
        -- At a spot (tiles, a party button in corner mode, or moved): small.
        f.markerSize = cfg.markerSize or UF.CORNER_ICON
        local spot = f.markerSpot
        UF.PlaceSpot(f.marker, f, f.health, spot, UF.CornerPad(f, spot), 1, cfg.markerX, cfg.markerY)
    elseif f.marker then
        -- In a name tab: the usual size unless the player picked another.
        f.markerSize = UF.PickedSize(cfg.markerSize, UF.MARKER_SIZE)
    end
    if f.marker then
        local px = f.markerSize or UF.MARKER_SIZE
        f.marker:SetSize(px, px)
    end
    f.hideLeaderFight = cfg.leaderHideInCombat == true
    if f.leaderSpot then
        local size = cfg.leaderPx or UF.CORNER_CROWN
        f.leaderIcon:SetSize(size, size)
        local pos = f.leaderSpot
        if pos == "topleft" then
            -- The crown's own spot: on the corner, slightly above the frame.
            UF.PlaceIcon(f.leaderIcon, f, pos, T - 0.5, -4.5, cfg.leaderX, cfg.leaderY)
        else
            UF.PlaceSpot(f.leaderIcon, f, f.health, pos, UF.CornerPad(f, pos), 1, cfg.leaderX, cfg.leaderY)
        end
    end
    if f.leaderIcon then f.showLeader = cfg.showLeader ~= false end
    if f.readyIcon then
        local size = cfg.readySize or UF.READY_SIZE
        f.readyIcon:SetSize(size, size)
        local pos = cfg.readyPos or "right"
        UF.PlaceSpot(f.readyIcon, f, f.health, pos, UF.CornerPad(f, pos), 0, cfg.readyX, cfg.readyY)
        f.showReady = cfg.showReady ~= false
    end
    if f.summonIcon then
        local size = cfg.summonSize or UF.SUMMON_SIZE
        f.summonIcon:SetSize(size, size)
        local pos = cfg.summonPos or "center"
        UF.PlaceSpot(f.summonIcon, f, f.health, pos, UF.CornerPad(f, pos), 0, cfg.summonX, cfg.summonY)
        f.showSummon = cfg.showSummon ~= false
    end
    if f.rezIcon then
        local size = cfg.rezSize or UF.REZ_SIZE
        f.rezIcon:SetSize(size, size)
        local pos = cfg.rezPos or "left"
        UF.PlaceSpot(f.rezIcon, f, f.health, pos, UF.CornerPad(f, pos), 0, cfg.rezX, cfg.rezY)
        f.showRez = cfg.showRez ~= false
    end
    f.showRole = cfg.showRole ~= false
    f.roleHideDamage, f.roleHideFight = cfg.roleHideDamage == true, cfg.roleHideInCombat == true
    if f.roleSpot then
        -- A tile's own corner, clear of the marker, leader crown and dispel
        -- icon (top-left, top-right).
        local size = cfg.roleSize or UF.CORNER_ICON
        f.roleIcon:SetSize(size, size)
        local spot = f.roleSpot
        UF.PlaceSpot(f.roleIcon, f, f.health, spot, UF.CornerPad(f, spot), 1, cfg.roleX, cfg.roleY)
    end
    local compact = f.spec.compact
    Style.SetTextSize(f.nameText, text.name)
    Style.SetTextSize(f.percentText, text.percent)

    f.tallTile, f.tileName = false, nil
    -- A party button with its name on the bar and no portrait is named like a
    -- tile, and UF.SizeTab places it once the tab block below has moved it.
    -- With a portrait it keeps the bar name (UF.PlaceBarName). Any frame with
    -- its name on the bar at a spot (namePos) is named the same way, while at
    -- "bar" a frame with a portrait keeps UF.PlaceBarName. A small frame (the
    -- pet) with its name on the bar is named as before, regardless of its tab.
    if f.tab and cfg.nameOnBar == true and not f.backdropOn
        and ((f.spec.group and UF.PortraitMode(f, cfg) == "none") or f.spec.compact or ns.Spots.Valid(cfg.namePos)) then
        UF.SetTileName(f, cfg, text)
    end
    f.barNameX, f.barNameY = tonumber(cfg.nameX) or 0, tonumber(cfg.nameY) or 0
    f.nameText:ClearAllPoints()
    if f.tab then
        f.nameText:SetPoint("CENTER", f.tab, "CENTER", 0, 0)  -- refined by UF.SizeTab
    elseif compact then
        UF.SetTileName(f, cfg, text)
        UF.PlaceTileName(f)
    else
        local side = cfg.showPercent and 30 or 4
        f.nameText:SetPoint("BOTTOMLEFT", f.health, "BOTTOMLEFT", side, 2)
        f.nameText:SetPoint("BOTTOMRIGHT", f.health, "BOTTOMRIGHT", -side, 2)
        f.nameText:SetJustifyH("CENTER")
    end
    f.nameText:SetWordWrap(false)
    f.nameText:SetShown(cfg.showName ~= false)
    UF.ShowNameTag(f, (f.tileName and f.tileName.tag and cfg.showName ~= false) == true)

    -- Which end the bars fill from: the frame's own direction, or reversed.
    f.flipped = cfg.reverseFill == true
    f.growLeft = (f.spec.slant == "left") ~= f.flipped
    f.health:SetReverseFill(f.growLeft)
    if f.power then f.power:SetReverseFill(f.growLeft) end
    if f.altMana then f.altMana:SetReverseFill(f.growLeft) end
    if f.spec.slant then
        UF.ClipToStart(f)
        Style.Slant(f, ends, fullCut, nil, under)
        -- Each fill's moving edge takes the shape of the end it runs toward: the
        -- inner end, or the outer one when reversed.
        local H = f:GetHeight()
        local ph = (showPower and where == "inside") and (f.power:GetHeight() + sep) or 0
        local toward = f.growLeft and "left" or "right"
        local angled = (toward == f.spec.slant) and innerOn or (toward ~= f.spec.slant and outerOn)
        f.healthCut = angled and fullCut * (H - 2 * T - ph) / H or 0
        f.healthTop = T   -- how far down the frame the health starts (UF.EndGap)
        if f.backdropOn then
            local h = f.health:GetHeight()
            f.healthCut = angled and fullCut * h / H or 0
            f.healthTop = H - T - ph - h
        end
        -- The stripe owns the angled end, so the bars' fill stays square.
        local fillSide = (angled and cfg.fillVertical ~= true and not (band and band.along)) and toward or nil
        local fillUnder = UF.EdgeUnder(under, fillSide)
        Style.AngleFill(f.health, fillSide, f.healthCut, fillUnder)
        if f.power and where == "inside" then Style.AngleFill(f.power, fillSide, fullCut * f.power:GetHeight() / H, fillUnder) end
    end

    f.predictHeals, f.predictAbsorbs = cfg.predictHeals ~= false, cfg.predictAbsorbs ~= false
    if freePower and f.freePower then
        ns.PowerBar.Layout(f, cfg, text)
    elseif hung then
        ns.PowerBar.LayoutLine(f, cfg, text, side, cut, showPower)
    elseif not freePower then
        UF.LayoutPowerExtras(f, cfg, text, side, cut)
    elseif f.power then
        -- A sample frame: its power stands apart in game, so none here.
        f.powerText:Hide()
        if f.altMana then f.altMana:Hide() end
        if f.cost then f.cost:Hide() end
    end
    f.showThreat = cfg.showThreat ~= false
    f.threatGlow, f.threatRingGlow = cfg.threatGlow == true, cfg.threatRingGlow == true
    f.threatKept = nil   -- a new layout or setting: the threat look is drawn again
    UF.LayoutPrediction(f)
    ns.TileInfo.Layout(f, cfg)

    f.percentText:ClearAllPoints()
    f.bigNumber = cfg.bigNumber == true
    f.healthFormat = cfg.healthText or "percent"
    f.percentSign = cfg.percentSign == true
    f.hideFullHealth = cfg.hideFullHealth == true
    f.showDead = cfg.showDead ~= false
    f.powerFormat = cfg.powerFormat or "value"
    f.powerPercentSign = cfg.powerPercentSign == true
    f.hideFullPower = cfg.hideFullPower == true
    f.nameColorMode, f.nameCustom = cfg.nameColor, cfg.nameCustom
    f.percentColorMode, f.percentCustom = cfg.percentColor, cfg.percentCustom
    f.nameLimitLen = cfg.nameLimitLen
    -- Its own bar colors ("global" or nil uses the Colors page, Colors.lua).
    f.healthMode, f.healthCustom, f.healthStops = cfg.colorHealth, cfg.colorHealthCustom, cfg.colorHealthGradient
    f.powerMode, f.powerCustom, f.powerStops = cfg.colorPower, cfg.colorPowerCustom, cfg.colorPowerGradient
    UF.PaintPercent(f)
    -- Either size sits at the end healthTextPos picks: the inner end (clear of
    -- the angled edge), the middle, or the outer end. The nudges go on top.
    local h, dir, pad = UF.HealthTextSpot(f, cfg)
    local nx, ny = cfg.healthTextX, cfg.healthTextY
    -- With a name row: on the row above the bar (bigger with the large
    -- number), sliding in with the row.
    local onRow = f.rowNumber and f.tab
    f.percentText:SetParent(onRow or f.overlay)
    if onRow then
        Style.SetTextSize(f.percentText, f.bigNumber and text.big or text.percent)
        UF.PlaceText(f.percentText, "BOTTOM" .. h, f.tab, "BOTTOM" .. h, dir * UF.ROW_NUMBER_INSET,
            UF.ROW_TEXT_LIFT, nx, ny)
    elseif f.backdropOn then
        -- On the art at its bottom, just over the health strip.
        Style.SetTextSize(f.percentText, f.bigNumber and text.big or text.percent)
        UF.PlaceText(f.percentText, "BOTTOM" .. h, f.health, "TOP" .. h, dir * (pad(cut) + UF.BIG_NUMBER_INSET),
            UF.CARD_TEXT_LIFT, nx, ny)
    elseif f.bigNumber then
        Style.SetTextSize(f.percentText, text.big)
        UF.PlaceText(f.percentText, h == "" and "CENTER" or h, f.health, h == "" and "CENTER" or h,
            dir * (pad(cut) + UF.BIG_NUMBER_INSET), -UF.BIG_NUMBER_DROP, nx, ny)
    elseif f.tallTile then
        -- Along the bottom, under the name along the top.
        UF.PlaceText(f.percentText, "BOTTOM" .. h, f.health, "BOTTOM" .. h, dir * (pad(cut) + 3), 3, nx, ny)
    else
        UF.PlaceText(f.percentText, h == "" and "CENTER" or h, f.health, h == "" and "CENTER" or h,
            dir * (pad(cut) + 4), 0, nx, ny)
    end
    f.percentText:SetJustifyH(h == "" and "CENTER" or h)
    f.percentText:SetShown(cfg.showPercent == true)

    UF.LayoutPortrait(f, cfg)
    UF.PlacePortraitClick(f)
    if f.backdrop then UF.LayoutBackdrop(f, cfg, side, cut) end
    -- The crest at home: nowhere beside the dragon, on the portrait's corner with
    -- the dragon off, else on the name tab, which then keeps room for it.
    f.crestSpot = ns.Spots.Valid(cfg.crestPos) and cfg.crestPos or nil
    f.crestNudge = { x = tonumber(cfg.crestX) or 0, y = tonumber(cfg.crestY) or 0, piece = cfg.crestSpotOld ~= true }
    local ringed = ((f.portrait and f.portrait:IsShown()) or f.portraitAway) and true or false
    f.crestOnRing = ringed and not f.eliteDragon and not f.iconsStay and not f.crestSpot
    f.crestOnTab = not f.crestSpot and not f.crestOnRing and not (ringed and f.eliteDragon)
    f.showLevel, f.showLeader, f.showResting = cfg.showLevel ~= false, cfg.showLeader ~= false, cfg.showResting ~= false
    f.showCombat = cfg.showCombat == true
    f.levelCircle = cfg.levelCircle ~= false
    f.showPvP = cfg.showPvP ~= false
    -- "ring" means on the portrait (the socket's tag on the join), "foot" the
    -- ring's foot (both the frame's corner without one), else a Spots spot.
    f.levelSpot = ns.Spots.Valid(cfg.levelPos) and cfg.levelPos or nil
    f.levelFoot = cfg.levelPos == "foot"
    -- A profile that had the badge on an inside spot before those were centered
    -- on their dot keeps the old placement (levelSpotOld) until a spot is picked.
    f.levelNudge = { x = tonumber(cfg.levelX) or 0, y = tonumber(cfg.levelY) or 0, piece = cfg.levelSpotOld ~= true }
    -- The level number's own size (0 fits it to the badge) and color.
    f.levelPx = tonumber(cfg.levelTextSize) or 0
    f.levelColorMode, f.levelCustom = cfg.levelColor, cfg.levelCustom
    -- The resting Zzz: at home on the ring or name tab, or any Spots spot.
    f.restSpot = ns.Spots.Valid(cfg.restPos) and cfg.restPos or nil
    f.restNudge = { x = tonumber(cfg.restX) or 0, y = tonumber(cfg.restY) or 0, piece = cfg.restSpotOld ~= true }
    f.iconScale = { leader = (cfg.leaderSize or 1), rest = (cfg.restSize or 1), pvp = (cfg.pvpSize or 1) }
    if f.tab then
        f.tabHeight = tonumber(cfg.tabHeight) or UF.TAB_HEIGHT
        f.nameOnBar = cfg.nameOnBar == true
        -- The name (and marker) move between the tab and the bar's overlay.
        local home = (f.nameOnBar or f.cornerMode or f.backdropOn) and f.overlay or f.tab
        f.nameText:SetParent(home)
        if f.marker then f.marker:SetParent(f.markerSpot and f.overlay or home) end
        -- A name row is the tab with its shell hidden. It shows while the
        -- name or the health number is on it.
        f.tab:SetShown(not f.backdropOn and ((cfg.showName ~= false and not f.nameOnBar) or f.hitTop > 0))
        Style.GetShell(f.tab):SetShown(not f.nameRow)
        if f.tabEdge then f.tabEdge:SetShown((f.crestShown and not f.nameRow) or false) end
        -- Everything above the body's top edge, outlines overlapping.
        f.tabClip:ClearAllPoints()
        f.tabClip:SetPoint("TOPLEFT", f, "TOPLEFT", -UF.TAB_CLIP_PAD, UF.TAB_CLIP_PAD)
        f.tabClip:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", UF.TAB_CLIP_PAD, -Pixel.Px(f, 1))
        UF.ReadTab(f, cfg)
        UF.PlaceTab(f)
        f.tab:SetHeight(f.tabHeight)
        -- Its angled end: the frame's, or its own (<frame>.tab.slant).
        local tabSide = side
        if f.tabSlant == "on" then tabSide = f.spec.slant elseif f.tabSlant == "off" then tabSide = nil end
        -- On a flipped end it leans the same way.
        if f.spec.slant then
            Style.Slant(f.tab, tabSide, tabSide and Pixel.Snap(f, f.tabHeight * f.slope) or 0, nil, UF.FlipAt(f, tabSide))
        end
        Style.LayoutShell(Style.GetShell(f.tab))
        UF.SizeTab(f)
    end
    if f.threatTag then UF.LayoutThreatTag(f, cfg, side) end
    if f.dotVeil then UF.LayoutDots(f, cfg) end

    if f.status then UF.LayoutStatus(f, cfg) end
    if f.crest then
        -- The badge sits on the name tab's outer corner. With a portrait the
        -- ring shows elite status instead.
        local outerRight = f.spec.slant == "left"
        f.crest:ClearAllPoints()
        if f.crestSpot then
            -- Moved to a spot of its own, like the level badge.
            local at = ns.Spots.Layout(f.crestSpot, "center", ns.AuraGroups.Box(f, cfg), f.crestNudge)
            f.crest:SetParent(f.overlay)
            f.crest:SetPoint(at.point, f, at.relPoint, at.x, at.y)
            f.crest:SetFrameLevel(f.tab:GetFrameLevel() + 4)
        elseif f.crestOnRing then
            -- It rides with the portrait's icons, so it follows a portrait placed
            -- on its own.
            local p = f.portrait
            local R = p:GetWidth() / 2
            f.crest:SetParent(f.status)
            f.crest:SetPoint("CENTER", p, "CENTER", (outerRight and 1 or -1) * R * UF.CREST_RING, R * UF.CREST_RING)
            f.crest:SetFrameLevel(f.status:GetFrameLevel() + 1)
        else
            -- With no tab showing (a backdrop, or the name on the bar) the badge sits
            -- on the frame's own outer corner, out of the tab's clip so none of it is
            -- cut off. It is the elite's one sign there in a fight, when aggro takes
            -- the border.
            local onFrame = f.backdropOn or not f.tab:IsShown()
            local on = onFrame and f or f.tab
            f.crest:SetParent(onFrame and f.overlay or f.tabClip)
            f.crest:SetPoint("CENTER", on, "TOP" .. (outerRight and "RIGHT" or "LEFT"), 0, 0)
            f.crest:SetFrameLevel(f.tab:GetFrameLevel() + 4)
        end
        f.crest:SetSize(UF.CREST_SIZE, UF.CREST_SIZE)
        UF.CrestLook(f)
    end
    -- Extra texts (Add piece), placed like any piece and written below.
    ns.Texts.Layout(f, cfg)
    Style.LayoutShell(Style.GetShell(f))
    -- The style changed since the last layout, so the frame arrives in its new
    -- shape (ns.Refresh, Arrive.lua).
    f.restyled = type(f.styleSeen) == "string" and f.styleSeen ~= f.style
    f.styleSeen = f.style
    -- Bar animation reads the settings the frame was laid out with, so a
    -- preview or another raid size wears its own.
    f.fxCfg = cfg
    DUI.BarFx.Apply(f.health)
    if f.power then DUI.BarFx.Apply(f.power) end
    -- The ghost bars take the new shape (UF.LayGhost).
    UF.LayGhost(f.health)
    if f.power then UF.LayGhost(f.power) end
    UF.Painted(f)
end

-- The bar animation settings a frame's bar follows (kind "health" | "power"):
-- those of its last layout.
function UF.FxCfg(f, kind)
    f.fxCfgs = f.fxCfgs or {}
    local fn = f.fxCfgs[kind]
    if not fn then
        fn = DUI.BarFx.Reader(function()
            local c = f.fxCfg
            return c and c.barFx and c.barFx[kind]
        end)
        f.fxCfgs[kind] = fn
    end
    return fn
end

-- The name tab on the frame: at its outer end clear of any portrait, in the
-- middle, or at the inner end clear of the angled end (UF.ReadTab), nudged.
-- drop is px lower (it slides up as the frame arrives).
UF.TAB_CLIP_PAD = 300
function UF.PlaceTab(f, drop)
    local outer = f.spec.slant == "left" and "RIGHT" or "LEFT"
    local inner = outer == "LEFT" and "RIGHT" or "LEFT"
    local inward = outer == "LEFT" and 1 or -1
    local x, y = f.tabX or 0, (f.tabY or 0) - Pixel.Px(f, 1) - (drop or 0)
    f.tab:ClearAllPoints()
    if f.tabAt == "middle" then
        f.tab:SetPoint("BOTTOM", f, "TOP", x, y)
    elseif f.tabAt == "inner" then
        f.tab:SetPoint("BOTTOM" .. inner, f, "TOP" .. inner, -inward * (f.cut or 0) + x, y)
    else
        f.tab:SetPoint("BOTTOM" .. outer, f, "TOP" .. outer, inward * f.tabInset + x, y)
    end
end

-- How far the tab slides up as the frame arrives: from behind the body,
-- however high it was lifted.
function UF.TabDrop(f)
    return (f.tabHeight or UF.TAB_HEIGHT) + 1 + math.max(0, f.tabY or 0)
end

-- Design mode's dots for the tab (owner px, top left, y down): its three
-- positions along the top, each where the tab's middle would be.
function UF.TabDots(f)
    local fw, w = f:GetWidth(), f.tab:GetWidth()
    local y = -(f.tabHeight or UF.TAB_HEIGHT) / 2
    local outerX, innerX = (f.tabInset or 0) + w / 2, fw - (f.cut or 0) - w / 2
    if f.spec.slant == "left" then outerX, innerX = fw - outerX, fw - innerX end
    return { { spot = "outer", x = outerX, y = y }, { spot = "middle", x = fw / 2, y = y },
             { spot = "inner", x = innerX, y = y } }
end

function UF.CreateCrest(f)
    local c = CreateFrame("Frame", nil, f.tabClip)
    c:SetFrameLevel(f.tab:GetFrameLevel() + 4)
    local function layer(file, level, sub, scale)
        local t = c:CreateTexture(nil, level, nil, sub)
        t:SetTexture(DUI.MEDIA .. file)
        t:SetPoint("CENTER", c, "CENTER", 0, 0)
        t.scale = scale
        return t
    end
    c.glow = layer("crest-glow.png", "BACKGROUND", 0, 2.0)
    c.disc = layer("crest-disc.png", "ARTWORK", 0, 1.0)
    c.ring = layer("crest-ring.png", "ARTWORK", 1, 1.0)
    c.emblem = layer("emblem.png", "OVERLAY", 0, UF.CREST_EMBLEM)
    local b = Style.BORDER
    DUI.Palette.Paint(c.disc, "SetVertexColor", b, 1)
    c:SetScript("OnSizeChanged", function(self, w)
        for _, t in ipairs({ self.glow, self.disc, self.ring, self.emblem }) do
            t:SetSize(w * t.scale, w * t.scale)
        end
    end)
    -- A thin line along the tab's top, in the crest's color.
    f.tabEdge = f.tab:CreateTexture(nil, "OVERLAY", nil, 7)
    f.tabEdge:SetTexture("Interface\\Buttons\\WHITE8x8")
    f.tabEdge:SetPoint("TOPLEFT", f.tab, "TOPLEFT", 0, 0)
    f.tabEdge:SetPoint("TOPRIGHT", f.tab, "TOPRIGHT", 0, 0)
    f.tabEdge:SetHeight(Pixel.Px(f.tab, 1))
    f.tabEdge:Hide()
    c:Hide()
    f.crest = c
end

-- With Crest circle off the helm stands alone, the size of the whole crest, in
-- art that carries its own dark edge so it reads on the tab and on the world.
-- Sized here as well as in OnSizeChanged, which a same-size SetSize never fires.
function UF.CrestLook(f)
    local c, circle = f.crest, f.crestCircle ~= false
    c.disc:SetShown(circle)
    c.ring:SetShown(circle)
    c.glow:SetShown(circle)
    c.emblem:SetTexture(DUI.MEDIA .. (circle and "emblem.png" or "emblem-edged.png"))
    c.emblem.scale = circle and UF.CREST_EMBLEM or UF.CREST_EMBLEM_BARE
    local w = c:GetWidth()
    for _, t in ipairs({ c.glow, c.disc, c.ring, c.emblem }) do
        t:SetSize(w * t.scale, w * t.scale)
    end
end

-- The aggro fill's drawing, kept in one place so the technique can change on
-- its own. A paused-looking Cooldown over the ring (a long one, reset each step
-- to show fraction v of its swipe), and a glow head on its own frame above it.
-- UF.LayoutPortrait sizes both and stores the band's middle in p.radius.
local FILL_D = 1000
local function makeFill(p)
    local cd = CreateFrame("Cooldown", nil, p.top)
    cd:SetPoint("CENTER", p, "CENTER", 0, 0)
    cd:SetFrameLevel(p.top:GetFrameLevel() + 1)
    cd:SetSwipeTexture(UF.RING_FILE)
    cd:SetDrawEdge(false)
    cd:SetDrawBling(false)
    cd:SetHideCountdownNumbers(true)
    cd:SetReverse(UF.RING_FILL_REVERSE)
    cd:Hide()
    local top = CreateFrame("Frame", nil, p.top)
    top:SetAllPoints(p)
    top:SetFrameLevel(cd:GetFrameLevel() + 1)
    local head = top:CreateTexture(nil, "OVERLAY")
    head:SetTexture(DUI.MEDIA .. "glow.png")
    head:SetBlendMode("ADD")
    head:Hide()
    p.fill, p.head = cd, head
    p.fillFile = UF.RING_FILE
    p.fillAt, p.fillGoal = 0, 0
end

-- v is how far around the red reaches (0-1, clockwise from the top), a is the
-- head's alpha. nil v hides both.
local function drawFill(p, v, a)
    -- A flat ring's line is under the picture: a sweep over it would cover it.
    if not v or p.flatOn then
        p.fill:Hide()
        p.head:Hide()
        return
    end
    local red = UF.THREAT_COLORS.aggro
    p.fill:SetSwipeColor(red[1], red[2], red[3], 1)
    -- A full cooldown would be finished and draw nothing, so stop just short.
    p.fill:SetCooldown(GetTime() - math.min(v, 0.999) * FILL_D, FILL_D)
    p.fill:Show()
    local x, y = UF.RingPoint(p, v * 2 * math.pi)
    p.head:ClearAllPoints()
    p.head:SetPoint("CENTER", p, "CENTER", x, y)
    p.head:SetAlpha(a)
    p.head:Show()
end

function UF.CreatePortrait(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetFrameLevel(f:GetFrameLevel() + 6)
    p.shadow = p:CreateTexture(nil, "BACKGROUND", nil, -8)
    p.shadow:SetTexture(DUI.MEDIA .. "crest-glow.png")
    p.shadow:SetVertexColor(0, 0, 0, 0.8)
    p.shadow:SetPoint("CENTER", p, "CENTER", 0, -1)
    -- The aggro pulse's halo, a soft red reaching past the ring (UF.Pulse).
    -- Behind the portrait, breathing in step with the band's light.
    p.halo = p:CreateTexture(nil, "BACKGROUND", nil, -7)
    p.halo:SetTexture(DUI.MEDIA .. "crest-glow.png")
    p.halo:SetBlendMode("ADD")
    p.halo:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.halo:SetAlpha(0)
    p.halo:Hide()
    p.disc = p:CreateTexture(nil, "BACKGROUND")
    p.disc:SetTexture(DUI.MEDIA .. "crest-disc.png")
    p.disc:SetVertexColor(0.02, 0.02, 0.02, 1)
    p.disc:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.mask = p:CreateMaskTexture()
    p.mask:SetTexture(DUI.MEDIA .. "crest-disc.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    p.mask:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.icon:AddMaskTexture(p.mask)
    p.model = CreateFrame("PlayerModel", nil, p)
    p.model:SetFrameLevel(p:GetFrameLevel() + 1)
    p.model:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.model:Hide()
    -- Above the model: the bezel, then the ring.
    p.top = CreateFrame("Frame", nil, p)
    p.top:SetAllPoints(p)
    p.top:SetFrameLevel(p:GetFrameLevel() + 3)
    p.rim = p.top:CreateTexture(nil, "ARTWORK", nil, 1)
    p.rim:SetTexture(DUI.MEDIA .. "portrait-rim.png")
    p.rim:SetVertexColor(0.02, 0.02, 0.02, 1)
    p.rim:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.ring = p.top:CreateTexture(nil, "OVERLAY")
    p.ring:SetTexture(UF.RING_FILE)
    DUI.Palette.Paint(p.ring, "SetVertexColor", UF.RING_COLOR, 1)
    p.ring:SetPoint("CENTER", p, "CENTER", 0, 0)
    -- The dragon behind the ring and the bezel (UF.ApplyCrest, UF.ApplyDragon).
    p.elite = p.top:CreateTexture(nil, "ARTWORK", nil, -2)
    p.elite:SetTexture(UF.DRAGON_FILE)
    p.elite:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.elite:Hide()
    p.eye = p.top:CreateTexture(nil, "OVERLAY", nil, 4)
    p.eye:SetTexture(DUI.MEDIA .. "glow.png")
    p.eye:SetBlendMode("BLEND")
    DUI.Palette.Paint(p.eye, "SetVertexColor", UF.EYE_FIRE, 1)
    p.eye:Hide()
    p.eyeCore = p.top:CreateTexture(nil, "OVERLAY", nil, 5)
    p.eyeCore:SetTexture(DUI.MEDIA .. "glow.png")
    p.eyeCore:SetBlendMode("ADD")
    DUI.Palette.Paint(p.eyeCore, "SetVertexColor", UF.EYE_CORE, 1)
    p.eyeCore:Hide()
    -- Threat: the plain band in red, over the ring.
    p.threatBand = p.top:CreateTexture(nil, "OVERLAY", nil, 2)
    p.threatBand:SetTexture(UF.RING_FILE)
    p.threatBand:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.threatBand:Hide()
    -- The art ring and band; a flat ring (UF.FlatRing) takes their place.
    p.ringArt, p.bandArt = p.ring, p.threatBand
    -- Aggro pulse: a light copy of the band breathing over the red, so "on you"
    -- reads differently from a red enemy bar. The animation runs on the glow
    -- frame's alpha, while whether it shows (possibly a secret flag) is set on
    -- its holder. A dragon's eyes flare with it (p.pulseEye).
    p.pulseHold = CreateFrame("Frame", nil, p.top)
    p.pulseHold:SetAllPoints(p)
    local glow = CreateFrame("Frame", nil, p.pulseHold)
    glow:SetAllPoints(p)
    p.pulse = glow:CreateTexture(nil, "OVERLAY", nil, 3)
    p.pulse:SetTexture(UF.RING_FILE)
    p.pulse:SetBlendMode("ADD")
    p.pulse:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.pulseEye = glow:CreateTexture(nil, "OVERLAY", nil, 4)
    p.pulseEye:SetTexture(DUI.MEDIA .. "glow.png")
    p.pulseEye:SetBlendMode("ADD")
    DUI.Palette.Paint(p.pulseEye, "SetVertexColor", UF.EYE_FIRE, 1)
    local anim = glow:CreateAnimationGroup()
    local a = anim:CreateAnimation("Alpha")
    a:SetFromAlpha(0)
    a:SetToAlpha(UF.PULSE_ALPHA)
    a:SetDuration(UF.PULSE_TIME)
    a:SetSmoothing("IN_OUT")
    anim:SetLooping("BOUNCE")
    p.pulseAnim = anim
    local haloAnim = p.halo:CreateAnimationGroup()
    local h = haloAnim:CreateAnimation("Alpha")
    h:SetFromAlpha(0)
    h:SetToAlpha(UF.HALO_ALPHA)
    h:SetDuration(UF.PULSE_TIME)
    h:SetSmoothing("IN_OUT")
    haloAnim:SetLooping("BOUNCE")
    p.haloAnim = haloAnim
    p.haloFade = h
    p.haloPeak = UF.HALO_ALPHA
    p.pulseHold:Hide()
    makeFill(p)
    p:Hide()
    f.portrait = p
end

-- A hit rect is protected on a secure button, so in combat (a party button made
-- mid-fight) it waits until combat ends. Ribbon's row above and line below are
-- clickable like the frame too (f.hitTop, f.foot from UF.Layout). Nested
-- raid or party tiles give up f.nestInset at each end (Group:LayoutButton).
function UF.SetHitRect(f, l, r)
    local t, b = -(f.hitTop or 0), -(f.foot or 0)
    local nest = tonumber(f.nestInset) or 0
    l, r = l + nest, r + nest
    if InCombatLockdown() then
        DUI.AfterCombat(function() f:SetHitRectInsets(l, r, t, b) end, "hitrect:" .. tostring(f))
        return
    end
    f:SetHitRectInsets(l, r, t, b)
end

-- The portrait's size and place, from the settings and the frame's size alone,
-- so UF.Layout can keep the bars clear of it before the portrait itself is
-- laid out. A portrait on its own takes its holder's scale here, since the
-- socket's border is measured in the holder's pixels.
-- Returns { mode, free, outerRight, socket, portraitScale, R, Rb, off, half,
-- shapeArt, y }; only mode and free when there's no portrait to show.
function UF.RingShape(f, cfg)
    local mode = UF.PortraitMode(f, cfg)
    local holder = f.portraitHolder
    local free = UF.PORTRAIT_FREE[f.spec.unit] and cfg.portraitAt == "free"
    -- An options preview has no holder, so a portrait on its own leaves it,
    -- as a power bar on its own does.
    -- away: the portrait it leaves off, so what rides with it (the crest) stays
    -- off the preview too instead of falling back onto the bar.
    local away = (free and not holder and mode ~= "none" and cfg.enabled ~= false) and true or false
    if free and not holder then mode = "none" end
    free = (free and mode ~= "none" and cfg.enabled ~= false) and true or false
    local ring = { mode = mode, free = free, away = away }
    if mode == "none" then return ring end
    local outerRight = f.spec.slant == "left"
    local portraitScale = tonumber(cfg.portraitScale) or 1
    local socket = ns.Socket.Wanted(f, cfg, mode)
    -- The socket's portrait is drawn a size bigger at the same Portrait size.
    local scale = portraitScale * (socket and ns.Socket.SIZE or 1)
    local R, y
    if f.ringShare then
        -- As tall as the whole frame with its row and line, centered on it.
        local up, down = f.hitTop or 0, f.foot or 0
        R = Pixel.Snap(f, (f:GetHeight() + up + down) * f.ringShare * scale)
        y = Pixel.Snap(f, (up - down) / 2)
    else
        R = Pixel.Snap(f, f:GetHeight() * UF.PORTRAIT_SIZE * scale / 2)
        y = 0
    end
    if free then
        y = 0
        holder:SetScale(DUI.Movers.Scale(holder.key))
    end
    -- Its middle sits where the classic ring's does, on a whole pixel: half a
    -- pixel off, the ring drew a pixel wider on one side.
    local off = Pixel.Snap(f, R * UF.PORTRAIT_OUT)
    local shapeArt = UF.ShapeArt(cfg.portraitShape, outerRight)
    -- A classic portrait on the frame can be nudged off its place (Design
    -- mode). Set into the frame it can't: the border runs on round it.
    ring.nudge = not free and not socket and (cfg.portraitLook == "classic" or cfg.portraitLook == "bare")
    if ring.nudge then
        local nx, ny = Pixel.Snap(f, tonumber(cfg.portraitX) or 0), Pixel.Snap(f, tonumber(cfg.portraitY) or 0)
        off = off + (outerRight and nx or -nx)
        y = y + ny
    end
    -- Set into the frame, the ring is built from the inside out on the classic
    -- ring's radius: the picture keeps its size and the frame's border goes
    -- round the socket's thin line, so a thicker border makes the whole ring a
    -- little bigger, as it makes the bar heavier. R becomes its outer edge.
    local Rb = R
    if socket then R = ns.Socket.Outer(f, Rb, cfg.portraitRingWidth, shapeArt, free) end
    ring.outerRight, ring.socket, ring.portraitScale = outerRight, socket, portraitScale
    ring.R, ring.Rb, ring.off, ring.shapeArt, ring.y = R, Rb, off, shapeArt, y
    -- A square's half-side, or the ring's radius: how far it reaches each way.
    ring.half = shapeArt and R * UF.SQUARE or R
    -- Wide and tall squares: how much more (or less) it reaches each way
    -- along the bar than up and down.
    local kx = shapeArt == "square" and UF.BOX_WIDTH[cfg.portraitBox] or 1
    ring.wide = ring.half * (kx - 1)
    ring.halfW = ring.half + ring.wide
    return ring
end

-- How far in from the frame's outer end the ring's outline is on the row y
-- (up from the frame's bottom). A square or angled portrait's inner side is
-- straight. 0 where the ring doesn't reach that row.
function UF.RingEdge(f, ring, y)
    local dy = math.abs(y - (f:GetHeight() / 2 + ring.y))
    if dy >= ring.half then return 0 end
    if ring.shapeArt then return ring.halfW - ring.off end
    return math.sqrt(ring.half * ring.half - dy * dy) - ring.off
end

-- A bar's empty part, reaching more past the bar's outer end (the end under
-- the portrait), or just the bar.
function UF.BackToBorder(bar, ring, more)
    local back = Style.BarBack(bar)
    if not back then return end
    back:ClearAllPoints()
    if not ring or more <= 0 then
        back:SetAllPoints(bar)
        return
    end
    local l, r = -more, 0
    if ring.outerRight then l, r = 0, more end
    back:SetPoint("TOPLEFT", bar, "TOPLEFT", l, 0)
    back:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", r, 0)
end

-- The hit rect waits for combat to end (UF.SetHitRect).
function UF.LayoutPortrait(f, cfg)
    local p = f.portrait
    f.tabInset = UF.TAB_INSET
    f.ringInset = 0
    f.ringReach = 0
    f.portraitOverlap = 0
    f.portraitAway = nil
    local shell = Style.GetShell(f)
    if shell then shell.opts.coveredEnd, shell.opts.noLit = nil, nil end
    if not p then
        ns.Socket.Layout(f, nil)
        return
    end
    local holder = f.portraitHolder
    local ring = UF.RingShape(f, cfg)
    local mode = ring.mode
    f.portraitFree = ring.free
    f.portraitAway = ring.away or nil
    f.iconsStay = (f.portraitFree or f.portraitAway) and cfg.portraitIconsStay == true
    UF.HomePortrait(f)
    if holder then
        holder.want = f.portraitFree
        DUI.Movers.Suspend(holder.key, not f.portraitFree)
        if not f.portraitFree then holder:Hide() end
    end
    f.portraitMode, f.npcFace = mode, cfg.npcFace
    if mode == "none" then
        p:Hide()
        ns.Socket.Layout(f, nil)
        UF.SetHitRect(f, 0, 0)
        return
    end
    f.ringColor = cfg.portraitRing
    local outerRight = ring.outerRight
    f.portraitScale = ring.portraitScale
    local socket = ring.socket
    local R, Rb, off, shapeArt, half = ring.R, ring.Rb, ring.off, ring.shapeArt, ring.half
    local D = ring.wide   -- how much wider than tall each layer is, per side
    f.portraitY = ring.y
    f.portraitNudge = ring.nudge
    if f.portraitFree then holder:SetSize(2 * R + 2 * D, 2 * R) end
    p.shapeArt = shapeArt
    p.corners = UF.ShapeCorners(shapeArt)
    f.portraitOverlap = half + D - off  -- how far the ring reaches over the bar
    local s = shapeArt and UF.SQUARE or 1
    local flatPx = UF.FLAT_WIDTHS[cfg.portraitRingWidth]
    local flat = type(flatPx) == "number" or D ~= 0
    local at = f.portraitFree and holder or f
    local px = Pixel.Px(at, 1) / s   -- one screen pixel, in the radius's terms
    local Rk, ratio, inner
    if socket then
        Rk, ratio, inner = ns.Socket.RingSize(Rb, cfg.portraitRingWidth, px)
        f.ringFile, f.ringLitFile = ns.Socket.RingFiles(cfg.portraitRingWidth, shapeArt)
        -- The black gap between the picture and the line is a share of the
        -- ring, under a pixel at normal sizes: the picture's soft edge then
        -- lay over it and bright art showed there as loose specks. Keep it
        -- whole screen pixels wide.
        local gap = Pixel.Px(at, ns.Socket.GAP_PX) / s
        inner = math.min(inner, Rk * ratio - gap)
    else
        Rk = R
        f.ringFile, f.ringLitFile, ratio = UF.RingFiles(cfg.portraitRingWidth, cfg.portraitRingLine, shapeArt)
        if flatPx then ratio = 1 - flatPx * px / Rk end
        inner = Rk * ratio
    end
    local k = Rk / R
    p:SetSize(2 * R, 2 * R)
    f.portraitEdge, f.portraitX = outerRight and "RIGHT" or "LEFT", outerRight and off or -off
    UF.PlacePortrait(f, 1)
    local art = 2 * Rk / UF.RING_OUTER
    -- The dragon's opening is cut to the ring's outer edge, so its picture is
    -- sized from the ring and never rounded on its own: rounding it moved the
    -- opening a fraction of a pixel off the ring and a sliver of dragon showed
    -- beside it.
    p.ringArt:SetSize(art, art)
    if shapeArt then
        -- A square elite wears a gold frame with corner thorns, drawn in the
        -- band's image size, one for each end like the band; stretched with a
        -- wide or tall box.
        p.elite:SetTexture(DUI.MEDIA .. "portrait-" .. shapeArt .. "-elite.png")
        p.elite:SetSize(art * (half + D) / half, art)
        p.elite:SetTexCoord(0, 1, 0, 1)
    else
        -- The dragon wraps the outer side. Drawn for a ring on the right, mirrored
        -- for one on the left.
        local dragon, l, r = art / UF.DRAGON_RING, 0, 1
        if not outerRight then l, r = 1, 0 end
        p.elite:SetTexture(UF.DRAGON_FILE)
        p.elite:SetSize(dragon, dragon)
        p.elite:SetTexCoord(l, r, 0, 1)
    end
    local dragon = art / UF.DRAGON_RING
    local E = UF.DRAGON_EYE
    local ex, ey = (outerRight and 1 or -1) * E.x * dragon, E.y * dragon
    for _, t in ipairs({ p.eye, p.pulseEye, p.eyeCore }) do
        local k = t == p.eyeCore and E.core or E.size
        t:SetSize(k * dragon, k * dragon)
        t:ClearAllPoints()
        t:SetPoint("CENTER", p, "CENTER", ex, ey)
    end
    f.ownDragon = f.spec.unit == "player" and cfg.portraitDragon == true
    f.dragonColor = cfg.portraitDragonColor
    p.bandArt:SetSize(art, art)
    p.pulse:SetSize(art, art)
    p.fill:SetSize(art, art)
    p.head:SetSize(0.8 * Rk, 0.8 * Rk)
    p.radius = half * k * (1 + ratio) / 2   -- the band's middle
    -- The bezel reaches the ring's opening (a thin ring's opening is wider than
    -- the bezel, and a 3D model's corners showed in the gap), and the model's
    -- straight edges stay where the bezel is solid. A flat ring's line is
    -- under the model, so there the model stops at the opening.
    local rimOuter = flat and ratio or math.max(UF.RIM_OUTER, ratio - 0.01)
    p.rim:SetSize(2 * Rk * rimOuter, 2 * Rk * rimOuter)
    p.model:ClearAllPoints()
    -- How big the ring's soft shadow is next to the one it was drawn with.
    local shadowK = UF.RingShadow(f, cfg)
    -- The border glow takes the shadow's place round the classic ring, in a
    -- halo drawn for the ring's shape that reaches the glow's size past it.
    -- The shadow's own art scaled up lit half the frame.
    f.glowPortrait = type(cfg.glowPortrait) == "table" and cfg.glowPortrait or nil
    local ringGlow = not socket and UF.RingGlow(f, true) or nil
    local glowReach = ringGlow and Pixel.Px(at, ringGlow.px)
    local edge = flat and 0 or 2
    if shapeArt then
        -- The opening is the outer shape scaled down, so one image of it
        -- fills its box (the mask and the dark backing); the glow image holds
        -- the shape at half its size. A wide or tall box is a plain rectangle.
        local hole = D ~= 0 and UF.SOLID_FILE or DUI.MEDIA .. "portrait-" .. shapeArt .. "-hole.png"
        local glow = DUI.MEDIA .. "portrait-" .. shapeArt .. "-glow.png"
        local box = 2 * inner * UF.SQUARE
        p.mask:SetTexture(hole, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        p.disc:SetTexture(hole)
        p.shadow:SetTexture(glow)
        p.halo:SetTexture(glow)
        p.mask:SetSize(box + 2 * D, box)
        -- A plain copy of the crop, for a hidden class's icon copies.
        p.maskFile, p.maskW, p.maskH = hole, box + 2 * D, box
        p.disc:SetSize(box + edge + 2 * D, box + edge)
        if socket then
            -- Black from the frame's band in to the picture: the gap and the
            -- hairlines on either side of the socket's thin line.
            local back = 2 * math.max(0, half - ns.Socket.Inset(f))
            p.disc:SetSize(back + 2 * D, back)
        end
        local shadow = half * (2 + 2.2 * (shadowK or 0))
        if ringGlow then
            shadow = 2 * (half + glowReach)
            p.shadow:SetTexture(DUI.ShellGlow.RingArt(shapeArt, half, glowReach))
        end
        p.shadow:SetSize(shadow + 2 * D, shadow)
        p.halo:SetSize(UF.SQUARE_HALO * half + 2 * D, UF.SQUARE_HALO * half)
        p.haloPeak = UF.HALO_ALPHA * UF.SQUARE_HALO_DIM
        -- A model can't be masked: it fills the opening's straight part, its
        -- edges under the band. Angled trims the tucked-in corner's side.
        local trim = shapeArt == "square" and 0 or UF.SQUARE_LEAN * box
        p.model:SetSize(box - trim + 2 * D, box)
        p.model:SetPoint("CENTER", p, "CENTER", (outerRight and -trim or trim) / 2, 0)
        p.classSize = UF.CLASS_ICON_FILL * (inner * UF.SQUARE + math.max(0, D))
        p.faceW, p.faceH = box + 2 * D, box
    else
        p.mask:SetTexture(DUI.MEDIA .. "crest-disc.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        p.disc:SetTexture(DUI.MEDIA .. "crest-disc.png")
        p.shadow:SetTexture(DUI.MEDIA .. "crest-glow.png")
        p.halo:SetTexture(DUI.MEDIA .. "crest-glow.png")
        local shadow = R * (2 + 0.6 * (shadowK or 0))
        if ringGlow then
            shadow = 2 * (R + glowReach)
            p.shadow:SetTexture(DUI.ShellGlow.RingArt(nil, R, glowReach))
        end
        p.shadow:SetSize(shadow, shadow)
        p.halo:SetSize(UF.HALO_SIZE * R, UF.HALO_SIZE * R)
        p.haloPeak = UF.HALO_ALPHA
        p.disc:SetSize(2 * inner + edge, 2 * inner + edge)
        if socket then
            local back = 2 * math.max(0, R - ns.Socket.Inset(f))
            p.disc:SetSize(back, back)
            -- A disc made for this size: the old small one shows its steps.
            p.disc:SetTexture(ns.Socket.DISC)
            p.mask:SetTexture(ns.Socket.DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        end
        p.mask:SetSize(2 * inner, 2 * inner)
        p.maskFile = socket and ns.Socket.DISC or DUI.MEDIA .. "crest-disc.png"
        p.maskW, p.maskH = 2 * inner, 2 * inner
        -- The model's corners reach just under the ring's outer edge.
        -- Never past the ring's outer edge, where the frame's band begins.
        local side = 2 * Rk * math.min(1 / math.sqrt(2), math.max(0.97 / math.sqrt(2), UF.RIM_SOLID * rimOuter + 0.001))
        if flat then side = side * ratio end
        p.model:SetSize(side, side)
        p.model:SetPoint("CENTER", p, "CENTER", 0, 0)
        p.classSize = UF.CLASS_ICON_FILL * inner
        p.faceW, p.faceH = 2 * inner, 2 * inner
    end
    local swapped = UF.FlatRing(f, p, flat and {
        file = D ~= 0 and UF.SOLID_FILE or shapeArt and DUI.MEDIA .. "portrait-" .. shapeArt .. "-hole.png" or ns.Socket.DISC,
        outer = 2 * Rk * s, inside = 2 * Rk * ratio * s, wide = 2 * D, line = flatPx ~= 0 } or nil)
    -- The band in the art just picked, even on a frame with no unit to paint
    -- yet. UF.PaintRing colors it (and picks the lit art) on the next update.
    if swapped or p.bandFile ~= f.ringFile then
        p.bandFile = f.ringFile
        p.ring:SetTexture(f.ringFile)
        p.fillFile = f.ringFile
        p.threatBand:SetTexture(f.ringFile)
        p.pulse:SetTexture(f.ringFile)
        p.fill:SetSwipeTexture(f.ringFile)
    end
    -- One shadow: the socket's, under the join, replaces the ring's own.
    local casts = type(shadowK) == "number" and not (DUI.Gilt and DUI.Gilt.On())
    p.shadow:SetShown(not socket and (ringGlow or casts) and true or false)
    if ringGlow then
        -- The ring sweeps the glow's two colors across itself, its light too.
        local lo, hi = DUI.ShellGlow.Colors(ringGlow, Style.GetShell(f), f.ringGlowOver)
        DUI.ShellGlow.PaintOne(p.shadow, lo, hi, ringGlow.a)
        p.shadow:SetBlendMode(ringGlow.blend)
    else
        p.shadow:SetVertexColor(0, 0, 0, 0.8)
        p.shadow:SetBlendMode("BLEND")
    end
    -- A shadow falls a pixel down; a glow is light all round, as thick on top.
    p.shadow:ClearAllPoints()
    p.shadow:SetPoint("CENTER", p, "CENTER", 0, ringGlow and 0 or -1)
    -- The socket's black backing reaches out to the frame's band, so the aggro
    -- glow goes above it there, or the backing hides it right round the ring.
    p.halo:SetDrawLayer("BACKGROUND", socket and 1 or -7)
    local geo = socket and { R = R, half = half, wide = D, off = off, outerRight = outerRight, shapeArt = shapeArt,
        opening = shapeArt and inner * UF.SQUARE or inner, free = f.portraitFree } or nil
    UF.BarePortrait(f, p, cfg, R)
    p:Show()
    if f.portraitFree then
        -- On its own: the frame keeps its whole length and its own hit rect.
        holder:SetShown(f:IsShown())
        ns.Socket.Layout(f, geo)
        UF.SetHitRect(f, 0, 0)
        return
    end
    -- The tab starts clear of the ring, and the ring is clickable like the frame.
    f.ringInset = half + D - off
    f.tabInset = f.ringInset + 8
    local reach = math.max(0, half + D + off)
    f.ringReach = reach   -- how far the ring reaches past the outer end
    -- The shell's corner caps sit above the ring (Style.Shell's s.over). At the
    -- ring's end they're removed once the ring reaches past the corner's curve
    -- along the bar's top and bottom edges (a small ring leaves them showing).
    -- A square's inner side is straight, so it covers them all the way down.
    -- The caps sit inside the border, so a thick border's are well within a
    -- ring that doesn't reach past the corner along the frame's outer edge.
    local T = shell and Pixel.Px(f, Style.BorderPx(f)) or 0
    local top = f:GetHeight() / 2 + math.abs(f.portraitY) - T
    local corner = Pixel.Px(f, shell and shell.opts.cornerPx or DUI:Get("general", "cornerPx") or 0)
    local along = shapeArt and (half + D) or math.sqrt(math.max(0, R * R - top * top))
    if shell and half > top and along - off >= corner then
        shell.opts.coveredEnd = outerRight and "right" or "left"
    end
    ns.Socket.Layout(f, geo)
    UF.SetHitRect(f, outerRight and 0 or -reach, outerRight and -reach or 0)
end

-- The No background look: the picture floats on its own, as big as the ring
-- was, with no ring, dark backing or round crop. Icon art is see-through
-- round its subject, so it gets a shadow in its own shape and, if chosen, a
-- soft glow behind it in the ring's color. The game's 2D face has its
-- background baked in, so it keeps its crop (UF.UpdatePortrait). Aggro goes
-- to the frame's border, as with no ring.
UF.BARE_DROP_ALPHA = 0.6
UF.BARE_GLOW_SIZE = 2.2    -- across, in the ring's radius
UF.BARE_GLOW_ALPHA = 0.55

function UF.BarePortrait(f, p, cfg, R)
    local bare = cfg.portraitLook == "bare"
    p.bare = bare or nil
    if not bare then
        p.dropOn, p.glowOn = nil, nil
        if p.drop then p.drop:Hide() end
        if p.backGlow then p.backGlow:Hide() end
        p.disc:Show()
        return
    end
    p.ring:Hide()
    p.threatBand:Hide()
    p.pulse:Hide()
    if p.flat then p.flat:Hide(); p.flatRed:Hide(); p.flatIn:Hide() end
    p.noRing = true
    p.disc:Hide()
    p.shadow:Hide()
    p.classSize = 2 * R
    p.model:ClearAllPoints()
    p.model:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.model:SetSize(2 * R, 2 * R)
    -- Hidden class icons (battlegrounds) take their crop from these: a plain
    -- square bigger than the icon cuts nothing.
    p.maskFile, p.maskW, p.maskH = UF.SOLID_FILE, 2 * R + 2, 2 * R + 2
    if not p.drop then
        p.drop = p:CreateTexture(nil, "BACKGROUND", nil, -6)
        p.drop:SetVertexColor(0, 0, 0, UF.BARE_DROP_ALPHA)
        p.drop:Hide()
        p.backGlow = p:CreateTexture(nil, "BACKGROUND", nil, -8)
        p.backGlow:SetTexture(DUI.MEDIA .. "crest-glow.png")
        p.backGlow:SetPoint("CENTER", p, "CENTER", 0, 0)
        p.backGlow:Hide()
    end
    local at = f.portraitFree and f.portraitHolder or f
    p.drop:ClearAllPoints()
    p.drop:SetPoint("CENTER", p, "CENTER", Pixel.Px(at, 1), -Pixel.Px(at, 2))
    p.drop:SetSize(p.classSize, p.classSize)
    p.backGlow:SetSize(UF.BARE_GLOW_SIZE * R, UF.BARE_GLOW_SIZE * R)
    p.dropOn = cfg.portraitDrop ~= false and not (DUI.Gilt and DUI.Gilt.On())
    p.glowOn = cfg.portraitGlow == true
    p.backGlow:SetShown(p.glowOn)
end

-- Fades a portrait's icon in, its shadow with it. A picture the game hasn't
-- loaded yet would miss most of the fade, so that waits for it a moment.
UF.ICON_LOAD_TRIES = 8
local function fadeIcon(p, tries)
    local M = DUI.Motion
    if not M.On() then return end
    p.icon:SetAlpha(0)
    if p.drop then p.drop:SetAlpha(0) end
    local ready = type(p.icon.IsObjectLoaded) ~= "function" or p.icon:IsObjectLoaded()
    if not ready and tries > 0 then
        local wait = {}
        p.iconWaits = wait
        C_Timer.After(0.03, function()
            if p.iconWaits == wait then fadeIcon(p, tries - 1) end
        end)
        return
    end
    p.iconWaits = nil
    M.Fade(p.icon, 0, 1, M.SLOW)
    if p.drop then M.Fade(p.drop, 0, 1, M.SLOW) end
end

-- The same person's icon changing (their spec got known, or another set was
-- picked): the one from before fades out under the new one. Someone else's is
-- there at once.
local function easeIcon(p, unit, file, l, r, t, b)
    local guid = UnitGUID(unit)
    if isSecret(guid) or isSecret(file) then guid = nil end
    local was, now = p.iconArt, guid and { file, l, r, t, b, of = guid } or nil
    p.iconArt = now
    if was and now and was.of == guid and was[1] == file and was[2] == l and was[4] == t then return end
    local g = p.iconWas
    if not (was and now and was.of == guid and p:IsVisible()) then
        if g then g:Hide() end
        return
    end
    if not g then
        g = p:CreateTexture(nil, "ARTWORK", nil, -1)
        g:SetPoint("CENTER", p.icon, "CENTER", 0, 0)
        p.iconWas = g
    end
    g:SetTexture(was[1])
    g:SetTexCoord(was[2], was[3], was[4], was[5])
    g:SetSize(p.icon:GetSize())
    local masked = p.icon:GetNumMaskTextures() > 0
    if masked ~= (p.wasMasked == true) then
        if masked then g:AddMaskTexture(p.mask) else g:RemoveMaskTexture(p.mask) end
        p.wasMasked = masked
    end
    g:Show()
    DUI.Motion.Fade(g, 1, 0, DUI.Motion.SLOW)
    fadeIcon(p, UF.ICON_LOAD_TRIES)
end

-- Someone whose spec was asked about this moment: their icon waits for the
-- answer, so it comes in once instead of changing while you look at it.
local function holdIcon(f, p, unit)
    local guid = UnitGUID(unit)
    if DUI.IS_RETAIL or isSecret(guid) or not DUI.Specs.Asking(guid) then return false end
    p.icon:Hide()
    UF.BareIcon(p, false)
    p.iconArt = nil
    if p.iconWas then p.iconWas:Hide() end
    p.iconHeld = guid
    if p.holdTimer ~= guid then
        p.holdTimer = guid
        C_Timer.After(DUI.Specs.HOLD + 0.02, function()
            if p.holdTimer == guid then p.holdTimer = nil end
            if p.iconHeld == guid then UF.UpdatePortrait(f) end
        end)
    end
    return true
end

-- Under No background, the icon goes uncropped with its shadow; anything
-- else (a face, a model, every other look) keeps the crop and no shadow.
function UF.BareIcon(p, icon)
    local float = p.bare and icon or false
    local masked = p.icon:GetNumMaskTextures() > 0
    if float and masked then p.icon:RemoveMaskTexture(p.mask)
    elseif not float and not masked then p.icon:AddMaskTexture(p.mask) end
    if not p.drop then return end
    if float and p.dropOn then
        p.drop:SetTexture(p.icon:GetTexture())
        p.drop:SetTexCoord(p.icon:GetTexCoord())
        p.drop:Show()
    else
        p.drop:Hide()
    end
end

-- How big the classic ring's soft shadow is next to the one it was drawn
-- with: the frame's shadow size over the default. nil = no shadow. A profile
-- from before it followed the frame keeps the old one (portraitShadowFixed).
function UF.RingShadow(f, cfg)
    if cfg.portraitShadowFixed == true then return 1 end
    local shell = Style.GetShell(f)
    local S = tonumber(shell and shell.opts.shadowPx) or tonumber(DUI:Get("general", "shadowPx")) or UF.SHADOW_BASE_PX
    if S <= 0 then return nil end
    return S / UF.SHADOW_BASE_PX
end

-- A ring with no art (hairline, none, a wide or tall box): a solid shape in
-- the ring's color under the picture with the black opening over it, so only
-- the line round the edge shows; the red aggro band is the same shape. The
-- ring and band the rest of the code paints are swapped for these.
-- spec = { file, outer, inside, wide, line }, nil for the art ring. Returns
-- whether the ring changed between the two.
function UF.FlatRing(f, p, spec)
    local was = p.flatOn
    if not spec then
        p.flatOn, p.noRing = nil, nil
        p.ring, p.threatBand = p.ringArt, p.bandArt
        p.ringArt:Show()
        p.pulse:Show()
        if p.flat then p.flat:Hide(); p.flatRed:Hide(); p.flatIn:Hide() end
        return was == true
    end
    if not p.flat then
        p.flat = p:CreateTexture(nil, "BACKGROUND", nil, 2)
        p.flatRed = p:CreateTexture(nil, "BACKGROUND", nil, 3)
        p.flatIn = p:CreateTexture(nil, "BACKGROUND", nil, 4)
        for _, t in ipairs({ p.flat, p.flatRed, p.flatIn }) do
            t:SetPoint("CENTER", p, "CENTER", 0, 0)
            t:Hide()
        end
    end
    p.flatOn = true
    p.noRing = not spec.line or nil
    p.bandArt:Hide()
    p.ring, p.threatBand = p.flat, p.flatRed
    p.ringArt:Hide()
    -- The pulse's light would lie over the picture: the halo breathes alone.
    p.pulse:Hide()
    f.ringFile, f.ringLitFile = spec.file, spec.file
    p.flat:SetSize(spec.outer + spec.wide, spec.outer)
    p.flatRed:SetSize(spec.outer + spec.wide, spec.outer)
    p.flatIn:SetSize(spec.inside + spec.wide, spec.inside)
    p.flatIn:SetTexture(spec.file)
    p.flatIn:SetVertexColor(0.02, 0.02, 0.02, 1)
    p.flat:SetShown(spec.line)
    p.flatIn:SetShown(spec.line)
    if not spec.line then p.flatRed:Hide() end
    return not was
end

-- The portrait at scale s (popping in as the frame arrives), its middle where
-- it rests, since a frame's offsets are in its own scale.
function UF.PlacePortrait(f, s)
    local p = f.portrait
    p:SetScale(s)
    p:ClearAllPoints()
    if f.portraitFree then
        p:SetPoint("CENTER", f.portraitHolder, "CENTER", 0, 0)
        return
    end
    p:SetPoint("CENTER", f, f.portraitEdge, f.portraitX / s, (f.portraitY or 0) / s)
end

-- The plain ring in the frame's ring color (UF.RING_COLORS), and the aggro band
-- and its sweep in the matching texture. A player whose class the game hides
-- gets the client's class color (secret numbers) on the lit band, since a
-- secret can't pick a pair. A sample shows its sample class.
-- Returns the ring's colors: mode, then a pair (lo, hi) or a single r, g, b for
-- the lit band (a hidden class's, secret, or a one-color accent), or neither
-- (the plain gray). mode: a ring color other than the frame's (your dragon's
-- class gradient).
-- The ring's own pairs are refilled on each paint rather than made: a pair is
-- handed straight to SetGradient and never kept.
local ringPair = {}
local function pairOf(mode, a, b)
    local c = ringPair[mode]
    if not c then
        c = { CreateColor(a[1], a[2], a[3], 1), CreateColor(b[1], b[2], b[3], 1) }
        ringPair[mode] = c
    else
        local lo, hi = c[1], c[2]
        lo.r, lo.g, lo.b, lo.a = a[1], a[2], a[3], 1
        hi.r, hi.g, hi.b, hi.a = b[1], b[2], b[3], 1
    end
    return c[1], c[2]
end
local function ringColors(f, mode)
    mode = mode or f.ringColor
    mode = UF.RING_COLORS[mode] and mode or "light"
    local Grad = DUI.Gradients
    local lo, hi, sr, sg, sb
    if mode == "dark" then
        lo, hi = pairOf("dark", Style.BAND, Style.BAND_LIT)
    elseif mode == "class" then
        if f.test then
            lo, hi = Grad.Colors(f.test.portraitClass or "HOSTILE")
        else
            local look = UF.LookUnit(f)
            sr, sg, sb = Grad.HiddenClassColor(look)
            if type(sr) == "nil" then lo, hi = Grad.Colors(Grad.KeyFor(look)) end
        end
    elseif mode == "accent" then
        local a, b = Style.AccentPair()
        if a then
            lo, hi = pairOf("accent", a, b)
        else
            sr, sg, sb = Style.Accent()
        end
    elseif mode == "daylight" then
        lo, hi = pairOf("daylight", Style.GRADIENT_SHAPE[1], Style.GRADIENT_SHAPE[2])
    end
    return mode, lo, hi, sr, sg, sb
end

-- The classic ring's border glow: the portrait's own menu, else the frame's.
-- nil with the 2.0 look (its ring is the frame's border, lit there).
function UF.RingGlow(f, classic)
    local Glow = DUI.ShellGlow
    local s = Style.GetShell(f)
    if not (Glow and s) or (f.socketOn and not classic) then return nil end
    if f.glowPortrait then return Glow.OfPart(f.glowPortrait) end
    return Glow.Of(s)
end

-- A glow in the unit's own colors follows the unit: a new target, a changed
-- reaction. Colors only, so it runs in a fight too.
function UF.PaintUnitGlow(f)
    local key = UF.GradientKey(f)
    if f.glowKeySeen == key then return end
    f.glowKeySeen = key
    local s = Style.GetShell(f)
    if not s then return end
    local body, ring = s.opts.glowFrom, f.glowPortrait
    if not ((type(body) == "table" and body.glowColor == "unit") or (ring and ring.glowColor == "unit")) then return end
    Style.PaintShellColors(s)
    ns.Socket.Repaint(f)
end

function UF.PaintRing(f)
    local p = f.portrait
    if not (p and p:IsShown()) then return end
    local mode, lo, hi, sr, sg, sb = ringColors(f)
    local file, lit = f.ringFile or UF.RING_FILE, f.ringLitFile or UF.RING_LIT_FILE
    local glow = not UF.Owned(f, "ring") and UF.RingGlow(f)
    local glo, ghi
    if glow then
        -- The ring's light, which the layout painted for the unit it had then.
        glo, ghi = DUI.ShellGlow.Colors(glow, Style.GetShell(f), f.ringGlowOver)
        DUI.ShellGlow.PaintOne(p.shadow, glo, ghi, glow.a)
    end
    if UF.Owned(f, "ring") then
        -- A plugin colors the ring; the threat band and pulse over it stay.
    elseif glow and glow.lit then
        -- The border glow lights the ring itself, in its two colors.
        p.ring:SetTexture(lit)
        DUI.ShellGlow.PaintOne(p.ring, glo, ghi, 1)
    elseif type(sr) ~= "nil" then
        p.ring:SetTexture(lit)
        p.ring:SetVertexColor(sr, sg, sb, 1)
    elseif lo then
        p.ring:SetTexture(file)
        p.ring:SetVertexColor(1, 1, 1, 1)
        p.ring:SetGradient("VERTICAL", lo, hi)   -- last, since a plain color clears it
    else
        local c = UF.RING_COLOR
        p.ring:SetTexture(file)
        DUI.Palette.Paint(p.ring, "SetVertexColor", c, 1)
    end
    if p.glowOn and p.backGlow then
        -- No background's glow wears the ring's color, which it replaces.
        local g = p.backGlow
        g:SetAlpha(UF.BARE_GLOW_ALPHA)
        if type(sr) ~= "nil" then
            g:SetVertexColor(sr, sg, sb, 1)
        elseif lo then
            g:SetVertexColor(1, 1, 1, 1)
            g:SetGradient("VERTICAL", lo, hi)
        else
            DUI.Palette.Paint(g, "SetVertexColor", UF.RING_COLOR, 1)
        end
    end
    local red = mode == "light" and file or lit
    if p.fillFile ~= red then
        p.fillFile = red
        p.threatBand:SetTexture(red)
        p.pulse:SetTexture(red)
        p.fill:SetSwipeTexture(red)
    end
    UF.ApplyDragon(f)   -- your own dragon's class gradient follows the unit's
end

-- A backdrop style's art (Card): the portrait filling the frame above its
-- strips, over a wash of the unit's color, with a shade at the top for the
-- name and at the foot for the number. Hidden until a style needs it.
function UF.CreateBackdrop(f)
    local b = CreateFrame("Frame", nil, f)
    b:SetFrameLevel(f.health:GetFrameLevel())
    b.wash = b:CreateTexture(nil, "BACKGROUND")
    b.wash:SetTexture("Interface\\Buttons\\WHITE8x8")
    b.wash:SetAllPoints(b)
    b.art = b:CreateTexture(nil, "ARTWORK")
    -- The face or class icon's inner side melts into the wash.
    b.fade = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.fade:SetTexture("Interface\\Buttons\\WHITE8x8")
    b.art:Hide()
    b.fade:Hide()
    b.model = CreateFrame("PlayerModel", nil, b)
    b.model:SetFrameLevel(b:GetFrameLevel() + 1)
    b.model:Hide()
    b.top = CreateFrame("Frame", nil, b)
    b.top:SetAllPoints(b)
    b.top:SetFrameLevel(b:GetFrameLevel() + 2)
    b.shadeTop = b.top:CreateTexture(nil, "ARTWORK")
    b.shadeFoot = b.top:CreateTexture(nil, "ARTWORK")
    for _, t in ipairs({ b.shadeTop, b.shadeFoot }) do t:SetTexture("Interface\\Buttons\\WHITE8x8") end
    b.shadeTop:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.shadeTop:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
    b.shadeFoot:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.shadeFoot:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    if f.spec.slant then
        for _, t in ipairs({ b.wash, b.shadeTop, b.shadeFoot }) do Style.Clip(f, t, "inner") end
    end
    b:Hide()
    f.backdrop = b
end

-- Places the backdrop over the frame above its strips. The model can't be
-- masked, so it stops before the angled end; the face or class icon is a
-- square at the outer end, fading into the wash.
function UF.LayoutBackdrop(f, cfg, side, cut)
    local b = f.backdrop
    local mode = f.backdropOn and UF.BackdropMode(f, cfg) or nil
    f.backdropMode = mode
    if mode then f.npcFace = cfg.npcFace end
    if not mode then
        b:Hide()
        return
    end
    local T = Pixel.Px(f, Style.BorderPx(f))
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", f, "TOPLEFT", T, -T)
    b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -T, -T)
    b:SetPoint("BOTTOM", f.health, "TOP", 0, 0)
    local ph = (f.separator and f.separator:IsShown()) and (f.power:GetHeight() + Pixel.Px(f, f.sepPx or Style.SEPARATOR_PX)) or 0
    local bh = math.max(1, f:GetHeight() - 2 * T - f.health:GetHeight() - ph)
    local bw = math.max(1, f:GetWidth() - 2 * T)
    local outerRight = f.spec.slant == "left"
    local outer = outerRight and "RIGHT" or "LEFT"
    local inward = outerRight and -1 or 1
    b.art:ClearAllPoints()
    b.art:SetPoint("TOP" .. outer, b, "TOP" .. outer, 0, 0)
    b.art:SetSize(bh, bh)
    b.fade:ClearAllPoints()
    b.fade:SetPoint("TOP" .. outer, b.art, "TOP" .. outer, inward * bh * (1 - UF.CARD_FADE), 0)
    b.fade:SetSize(bh * UF.CARD_FADE, bh)
    b.model:ClearAllPoints()
    b.model:SetPoint("TOP" .. outer, b, "TOP" .. outer, 0, 0)
    b.model:SetSize(math.max(1, bw - (cut or 0)), bh)
    b.shadeTop:SetHeight(bh * UF.CARD_SHADE)
    b.shadeFoot:SetHeight(bh * UF.CARD_SHADE)
    local k = Style.BACKGROUND
    local dark, clear = CreateColor(k[1], k[2], k[3], UF.CARD_SHADE_ALPHA), CreateColor(k[1], k[2], k[3], 0)
    b.shadeTop:SetVertexColor(1, 1, 1, 1)
    b.shadeTop:SetGradient("VERTICAL", clear, dark)
    b.shadeFoot:SetVertexColor(1, 1, 1, 1)
    b.shadeFoot:SetGradient("VERTICAL", dark, clear)
    b:Show()
    UF.UpdateBackdrop(f)
end

-- The wash in the unit's color pair (a sample's sample class; a class the
-- game hides comes as one secret color), then the face, class icon or model.
function UF.UpdateBackdrop(f)
    local b = f.backdrop
    if not (b and f.backdropMode and b:IsShown()) then return end
    local sample = f.test
    local u = sample and "player" or f.unitToken
    local Grad = DUI.Gradients
    local lo, hi, sr, sg, sb
    if sample then
        lo, hi = Grad.Colors(sample.portraitClass or "HOSTILE")
    else
        sr, sg, sb = Grad.HiddenClassColor(u)
        if type(sr) == "nil" then lo, hi = Grad.Colors(Grad.KeyFor(u)) end
    end
    local a = UF.CARD_WASH_ALPHA
    local outerRight = f.spec.slant == "left"
    if type(sr) ~= "nil" then
        b.wash:SetVertexColor(sr, sg, sb, a)
    elseif lo then
        b.wash:SetVertexColor(1, 1, 1, 1)
        -- Last, since a plain color clears it.
        if outerRight then
            Style.Gradient(b.wash, "HORIZONTAL", hi.r, hi.g, hi.b, a * 0.4, lo.r, lo.g, lo.b, a)
        else
            Style.Gradient(b.wash, "HORIZONTAL", lo.r, lo.g, lo.b, a, hi.r, hi.g, hi.b, a * 0.4)
        end
    else
        local n = Style.NEUTRAL
        DUI.Palette.Paint(b.wash, "SetVertexColor", n, a)
    end
    local k = Style.BACKGROUND
    b.fade:SetVertexColor(1, 1, 1, 1)
    if outerRight then
        Style.Gradient(b.fade, "HORIZONTAL", k[1], k[2], k[3], 1, k[1], k[2], k[3], 0)
    else
        Style.Gradient(b.fade, "HORIZONTAL", k[1], k[2], k[3], 0, k[1], k[2], k[3], 1)
    end
    local mode = f.backdropMode
    -- An NPC on an Icon frame wears the picked NPC icons.
    local npc = not sample and mode ~= "none" and UF.NpcLook(f, u)
    if npc == "icons" then
        UF.NpcIcon(f, b.art, u, outerRight)
        b.model:Hide()
        b.art:Show()
        b.fade:Show()
        return
    elseif npc then
        mode = npc
    end
    if mode == "class" then
        local isPlayer, token
        if sample then
            isPlayer, token = true, sample.portraitClass
        else
            isPlayer = UnitIsPlayer(u)
            token = select(2, UnitClass(u))
        end
        local known = not isSecret(isPlayer) and isPlayer == true and not isSecret(token) and type(token) == "string"
        local file, l, r, t, bt
        if known then file, l, r, t, bt = UF.PortraitIcon(f, u, token, sample) end
        if file then
            b.model:Hide()
            b.art:SetTexture(file)
            if outerRight then l, r = r, l end
            b.art:SetTexCoord(l, r, t, bt)
            b.art:Show()
            b.fade:Show()
            return
        end
        mode = "2d"
    end
    if mode == "3d" then
        b.model:Show()
        if UF.SetModel(b.model, u) then
            b.art:Hide()
            b.fade:Hide()
            DUI.SafeCall(b.model.SetPortraitZoom, b.model, UF.CARD_ZOOM)
            UF.FollowModels(f)
            return
        end
        mode = "2d"
    end
    b.model:Hide()
    if mode == "2d" then
        DUI.SafeCall(SetPortraitTexture, b.art, u)
        Style.CropIcon(b.art)
        b.art:Show()
        b.fade:Show()
        return
    end
    b.art:Hide()
    b.fade:Hide()
end

-- Puts a unit's 3D model on; false when the game has none to give. A player too
-- far away has no model loaded, and SetUnit then leaves the last unit's one up.
function UF.SetModel(m, u)
    local near = UnitIsVisible(u)
    if not isSecret(near) and near == false then return false end
    -- Only for someone new: the same unit's refresh would blink.
    local who = UnitGUID(u)
    if isSecret(who) or who ~= m.wearer then
        if m.ClearModel then DUI.SafeCall(m.ClearModel, m) end
        m.wearer = not isSecret(who) and who or nil
    end
    local ok, set = DUI.SafeReturn(m.SetUnit, m, u)
    return ok and (isSecret(set) or set ~= false)
end

-- Class icons for players, the picked NPC icons for NPCs, faces when the
-- class is secret.
function UF.UpdatePortrait(f)
    if f.backdrop then UF.UpdateBackdrop(f) end
    local p = f.portrait
    if not (p and p:IsShown()) then return end
    UF.PaintRing(f)
    local sample = f.test
    -- A sample shows its class icon. Faces and models come from you.
    local u = sample and "player" or f.unitToken
    local mode = f.portraitMode
    UF.HideHiddenIcons(p)
    -- Redrawn while its picture still loads: someone else's icon is there at once.
    if p.iconWaits and (sample or not p.iconArt or isSecret(UnitGUID(u)) or UnitGUID(u) ~= p.iconArt.of) then
        p.iconWaits = nil
        p.icon:SetAlpha(1)
        if p.drop then p.drop:SetAlpha(1) end
    end
    if mode ~= "class" or sample then
        p.iconArt = nil
        if p.iconWas then p.iconWas:Hide() end
    end
    -- An NPC on an Icon frame wears the picked NPC icons.
    local npc = not sample and UF.NpcLook(f, u)
    if npc == "icons" then
        UF.NpcIcon(f, p.icon, u, f.spec.slant == "left")
        p.model:Hide()
        p.rim:Hide()
        p.icon:SetSize(p.classSize, p.classSize)
        p.icon:Show()
        UF.BareIcon(p, true)
        return
    elseif npc then
        mode = npc
    end
    if mode == "class" then
        local isPlayer, token
        if sample then
            isPlayer, token = true, sample.portraitClass
        else
            isPlayer = UnitIsPlayer(u)
            token = select(2, UnitClass(u))
        end
        local known = not isSecret(isPlayer) and isPlayer == true and not isSecret(token) and type(token) == "string"
        local file, l, r, t, b, square
        local arena = not sample and UF.ArenaSpecIcon(f, u)
        if type(arena) ~= "nil" and arena ~= false then
            local c = Style.ICON_CROP
            file, l, r, t, b, square = arena, c[1], c[2], c[3], c[4], true
        elseif known then
            file, l, r, t, b, square = UF.PortraitIcon(f, u, token, sample)
        end
        if type(file) ~= "nil" then
            p.model:Hide()
            p.rim:Hide()
            if not sample and known and UF.SpecMatters(token, f.iconStyle, f.classIcons, f.specIcons) and holdIcon(f, p, u) then return end
            local held = p.iconHeld
            if held then
                local guid = UnitGUID(u)
                held = not isSecret(guid) and held == guid
            end
            p.iconHeld = nil
            p.icon:SetTexture(file)
            -- A ring on the right (the target) mirrors its icon to face inward.
            if f.spec.slant == "left" then l, r = r, l end
            p.icon:SetTexCoord(l, r, t, b)
            p.icon:SetSize(p.classSize, p.classSize)
            p.icon:Show()
            UF.BareIcon(p, not square)
            if sample then p.iconArt = nil else easeIcon(p, u, file, l, r, t, b) end
            if held then fadeIcon(p, UF.ICON_LOAD_TRIES) end
            return
        end
        local hiddenID
        if not sample then hiddenID = DUI.Gradients.HiddenClassID(u) end
        if type(hiddenID) ~= "nil" and p.maskFile then
            p.model:Hide()
            p.rim:Hide()
            p.icon:Hide()
            UF.BareIcon(p, false)
            UF.ShowHiddenIcons(f, hiddenID)
            return
        end
        mode = "2d"
    end
    if mode == "3d" then
        p.model:Show()
        if UF.SetModel(p.model, u) then
            p.icon:Hide()
            UF.BareIcon(p, false)
            -- A square's straight band already covers the model's edges, and
            -- with no background the model has nothing round it.
            p.rim:SetShown(not p.shapeArt and not p.bare)
            DUI.SafeCall(p.model.SetPortraitZoom, p.model, 1)
            DUI.SafeCall(p.model.SetCamDistanceScale, p.model, UF.MODEL_CLOSER)
            -- At the frame's right end the model turns toward its bar.
            DUI.SafeCall(p.model.SetFacing, p.model, f.spec.slant == "left" and -UF.MODEL_TURN or 0)
            UF.FollowModels(f)
            return
        end
    end
    p.model:Hide()
    p.rim:Hide()
    DUI.SafeCall(SetPortraitTexture, p.icon, u)
    UF.FaceCoords(p, f.spec.slant == "left")
    p.icon:SetSize(p.faceW, p.faceH)
    p.icon:Show()
    UF.BareIcon(p, false)
end

-- The face cropped like an icon, then to the opening's shape so a wide or
-- tall box isn't stretched; a portrait at the frame's right end is mirrored
-- so the face looks toward its bar, as the class icon does.
function UF.FaceCoords(p, mirror)
    local c = Style.ICON_CROP
    local l, r, t, b = c[1], c[2], c[3], c[4]
    local w, h = p.faceW or 1, p.faceH or 1
    if w > h then
        local cut = (b - t) * (1 - h / w) / 2
        t, b = t + cut, b - cut
    elseif h > w then
        local cut = (r - l) * (1 - w / h) / 2
        l, r = l + cut, r - cut
    end
    if mirror then l, r = r, l end
    p.icon:SetTexCoord(l, r, t, b)
end

-- Name on the bar: inside the health bar at the portrait's end, with the raid
-- marker before it. The big health number keeps the inner end.
function UF.PlaceBarName(f)
    local outerRight = f.spec.slant == "left"
    local outer = outerRight and "RIGHT" or "LEFT"
    local sign = outerRight and -1 or 1
    local p = f.portrait
    local pad = 4
    if p and p:IsShown() then
        -- The bar already starts at the ring (f.healthRing), so only what's left.
        pad = pad + math.max(0, (f.portraitOverlap or 0) - (f.healthRing or 0))
    end
    local markerW = f.markerShown and not f.markerSpot and ((f.markerSize or UF.MARKER_SIZE) + 4) or 0
    if f.marker and not f.markerSpot then
        f.marker:ClearAllPoints()
        f.marker:SetPoint(outer, f.health, outer, sign * pad + f.markerNudge.x, f.markerNudge.y)
    end
    f.nameText:ClearAllPoints()
    UF.PlaceText(f.nameText, outer, f.health, outer, sign * (pad + markerW), 0, f.barNameX, f.barNameY)
    UF.NameWidth(f, UF.NameCap(f, math.max(1, f:GetWidth() * 0.5 - pad - markerW)))
    f.nameText:SetJustifyH(outer)
end

-- A name row: the name at the row's outer end, after the raid marker (and the crest
-- when it sits there), level with the health number at the inner end, which
-- keeps the rest of the row. A long name loses letters to fit (UF.WriteName).
function UF.PlaceRowName(f)
    local outerRight = f.spec.slant == "left"
    local outer = outerRight and "RIGHT" or "LEFT"
    local sign = outerRight and -1 or 1
    local markerW = f.markerShown and not f.markerSpot and ((f.markerSize or UF.MARKER_SIZE) + 4) or 0
    local crestW = (f.crestShown and f.crestOnTab ~= false) and (UF.CREST_SIZE / 2) or 0
    if f.marker and not f.markerSpot then
        f.marker:ClearAllPoints()
        f.marker:SetPoint(outer, f.tab, outer, sign * crestW + f.markerNudge.x, f.markerNudge.y)
    end
    f.nameText:ClearAllPoints()
    f.nameText:SetPoint("BOTTOM" .. outer, f.tab, "BOTTOM" .. outer, sign * (crestW + markerW), UF.ROW_TEXT_LIFT)
    UF.NameWidth(f, UF.NameCap(f, math.max(1, f.tab:GetWidth() * UF.ROW_NAME_SHARE - crestW - markerW)))
    f.nameText:SetJustifyH(outer)
end

-- A backdrop: the name on the art at its top outer corner, after the raid
-- marker (and past the crest there), cut short before the inner end.
function UF.PlaceCardName(f)
    local outerRight = f.spec.slant == "left"
    local outer = outerRight and "RIGHT" or "LEFT"
    local sign = outerRight and -1 or 1
    local pad = UF.CARD_PAD
    local markerW = f.markerShown and not f.markerSpot and ((f.markerSize or UF.MARKER_SIZE) + 3) or 0
    local crestW = (f.crestShown and f.crestOnTab ~= false) and (UF.CREST_SIZE / 2) or 0
    local T = Pixel.Px(f, Style.BorderPx(f))
    if f.marker and not f.markerSpot then
        f.marker:ClearAllPoints()
        f.marker:SetPoint("TOP" .. outer, f, "TOP" .. outer, sign * (T + pad + crestW) + f.markerNudge.x,
            -(T + pad - 1) + f.markerNudge.y)
    end
    f.nameText:ClearAllPoints()
    f.nameText:SetPoint("TOP" .. outer, f, "TOP" .. outer, sign * (T + pad + crestW + markerW) + f.barNameX,
        -(T + pad) + f.barNameY)
    UF.NameWidth(f, UF.NameCap(f, math.max(1, f:GetWidth() * UF.CARD_NAME_SHARE - crestW - markerW)))
    f.nameText:SetJustifyH(outer)
end

-- The tab fits the name, plus the raid marker before it and room for the crest
-- at the outer corner. A secret name can't be measured, so it gets a fixed
-- fraction of the frame instead.
function UF.SizeTab(f, name)
    if not f.tab then return end
    -- A name row runs from past the ring to the frame's inner end.
    if f.nameRow then f.tab:SetWidth(Pixel.Snap(f, math.max(30, f:GetWidth() - (f.tabInset or 0)))) end
    if f.backdropOn then
        UF.PlaceCardName(f)
        if f.onTabSized then f.onTabSized(f) end
        return
    end
    if f.nameOnBar then
        if f.tileName then
            UF.PlaceTileName(f)
            -- At a spot, the raid marker rides just before the name.
            if f.marker and not f.markerSpot and f.tileName.pos ~= "bar" then
                f.marker:ClearAllPoints()
                f.marker:SetPoint("RIGHT", f.nameText, "LEFT", -3 + f.markerNudge.x, f.markerNudge.y)
            end
        else
            UF.PlaceBarName(f)
        end
        if f.onTabSized then f.onTabSized(f) end
        return
    end
    if f.nameRow then
        UF.PlaceRowName(f)
        if f.onTabSized then f.onTabSized(f) end
        return
    end
    local fw = f:GetWidth()
    local sl = Style.GetSlant(f.tab)
    local tabCut = (sl and sl.side) and sl.cut or 0
    if not isSecret(name) and name == nil then name = f.nameText:GetText() end
    local markerW = f.markerShown and not f.markerSpot and ((f.markerSize or UF.MARKER_SIZE) + 4) or 0
    local crestW = (f.crestShown and f.crestOnTab ~= false) and (UF.CREST_SIZE / 2) or 0
    local extra = 2 * UF.TAB_PAD + tabCut + markerW + crestW
    local w
    if f.tabWidth == "full" then
        -- Past the portrait to where the frame's top ends (its angled end).
        w = fw - (f.tabInset or 0) - (f.cut or 0)
    elseif f.tabWidth == "fixed" then
        w = math.min(f.tabWidthPx or 90, fw)
    elseif isSecret(name) then
        -- Can't be measured: the whole frame, so it shows whole (UF.NameWidth).
        w = fw - (f.tabInset or 0) - (f.cut or 0)
        local cap = UF.NameCap(f, 0)
        if cap > 0 then w = math.min(w, cap + extra) end
    elseif type(name) == "nil" then
        w = fw * 0.5
    else
        -- Measure the name at its natural width, then fit it to the tab.
        local sw = UF.MeasureText(f.nameText, name)
        w = sw and (sw + extra) or fw * 0.5
        w = math.min(w, fw * UF.TAB_MAX)
    end
    w = Pixel.Snap(f, math.max(30, w))
    f.tab:SetWidth(w)
    UF.NameWidth(f, math.max(1, w - extra + 2))
    -- The marker sits at the tab's inner end and the crest at its outer end.
    -- The name is centered in what's left, or held to one side of it.
    local outerRight = f.spec.slant == "left"
    local sign = outerRight and 1 or -1
    local align = UF.TAB_ALIGNS[f.tabAlign] or "CENTER"
    f.nameText:ClearAllPoints()
    if align == "CENTER" then
        f.nameText:SetPoint("CENTER", f.tab, "CENTER", sign * (markerW - crestW) / 2, 0)
    else
        local innerRoom, outerRoom = tabCut + markerW, crestW
        local leftRoom = outerRight and innerRoom or outerRoom
        local rightRoom = outerRight and outerRoom or innerRoom
        f.nameText:SetPoint(align, f.tab, align,
            align == "LEFT" and (UF.TAB_PAD + leftRoom) or -(UF.TAB_PAD + rightRoom), 0)
    end
    f.nameText:SetJustifyH(align)
    if f.marker and not f.markerSpot then
        f.marker:ClearAllPoints()
        -- Inward from the tab's inner end, past its angled cut.
        local inner = outerRight and "LEFT" or "RIGHT"
        f.marker:SetPoint(inner, f.tab, inner, sign * (tabCut + 5) + f.markerNudge.x, f.markerNudge.y)
    end
    if sl and sl.side then Style.RelaySlant(f.tab) end
    if f.onTabSized then f.onTabSized(f) end
end

-- Which group member a unit is ("player", "party2", "raid14") when the client
-- will say. nil when it won't, or the unit isn't in the group. One
-- UpdateIdentity asks this up to 4 times for the same unit (a hidden class in a
-- battleground: color, name, ring, class layers), so the answer is cached for
-- that pass (identityUnit, set and cleared by UF.UpdateIdentity).
local PARTY_TOKENS, RAID_TOKENS = {}, {}
for i = 1, 4 do PARTY_TOKENS[i] = "party" .. i end
for i = 1, 40 do RAID_TOKENS[i] = "raid" .. i end
local function sameUnit(unit, g)
    if not UnitExists(g) then return false end
    local r = UnitIsUnit(unit, g)
    return not isSecret(r) and r == true
end
local function findGroupToken(unit)
    if sameUnit(unit, "player") then return "player" end
    local list = (IsInRaid and IsInRaid()) and RAID_TOKENS or PARTY_TOKENS
    for i = 1, #list do
        if sameUnit(unit, list[i]) then return list[i] end
    end
end
local identityUnit, identityAt, identityToken   -- identityToken: false means asked, none found
function UF.GroupToken(unit)
    if unit == identityUnit and identityAt == GetTime() and type(identityToken) ~= "nil" then
        return identityToken or nil
    end
    local g = findGroupToken(unit)
    if unit == identityUnit then identityAt, identityToken = GetTime(), g or false end
    return g
end

-- A unit's class, read from its group token when the client hides it for this
-- one (in an instance, the target's target). nil when unknown, and for a
-- group tile waiting with no unit: the game refuses a missing one.
local function classOf(unit)
    if type(unit) ~= "string" then return nil end
    local _, token = UnitClass(unit)
    if isSecret(token) then
        token = nil
        local g = UF.GroupToken(unit)
        if g then _, token = UnitClass(g) end
    end
    if isSecret(token) then return nil end
    return token
end
UF.ClassOf = classOf

-- Whose look a frame wears: its unit's, but yours while it shows the vehicle you
-- ride (Vehicle.lua).
function UF.LookUnit(f) return f.riding and "player" or f.unitToken end

function UF.UnitColor(unit)
    local isPlayer = UnitIsPlayer(unit)
    if isSecret(isPlayer) then
        -- Anyone in the group is a player, whatever else is hidden.
        local g = UF.GroupToken(unit)
        if not g then return Style.Neutral() end
        local _, token = UnitClass(g)
        return Style.ClassColor(token)
    end
    if isPlayer then return Style.ClassColor(classOf(unit)) end
    local tapped = UnitIsTapDenied(unit)
    if not isSecret(tapped) and tapped then return UF.TappedColor() end
    return UF.ReactionColor(UnitReaction(unit, "player"))
end

-- A shield's bar uses the overshield's stripes, so a shield looks the same
-- whether it fits in the missing health or runs past it. Not the Bar texture
-- setting, since stripes are what say "shield".
local function striped(f)
    local O = UF.OVERSHIELD
    local s = CreateFrame("StatusBar", nil, f)
    s:SetStatusBarTexture(O.stripes)
    local tex = s:GetStatusBarTexture()
    tex:SetTexture(O.stripes, "REPEAT", "REPEAT")
    if tex.SetHorizTile then tex:SetHorizTile(true); tex:SetVertTile(true) end
    return s
end

local function predictionBar(f, kind)
    if kind ~= "heals" then return striped(f) end
    local s = Style.Bar(f, "seamless", UF.MediaOf(f.spec).bars.health)
    Style.BarBack(s):Hide()
    return s
end

local function segment(f, kind, level)
    local c = UF.PREDICTION[kind]
    local s = predictionBar(f, kind)
    s:SetFrameLevel(f.health:GetFrameLevel() + level)
    s:SetStatusBarColor(c.color[1], c.color[2], c.color[3], c.alpha)
    s:SetMinMaxValues(0, 1)
    s:SetValue(0)
    local w = predictionBar(f, kind)
    w:SetFrameLevel(f.health:GetFrameLevel() + level)
    w:SetStatusBarColor(c.color[1], c.color[2], c.color[3], c.alpha)
    w:SetMinMaxValues(0, 1)
    w:SetValue(0)
    w.mask = w:CreateMaskTexture()
    w:GetStatusBarTexture():AddMaskTexture(w.mask)
    s.wedge = w
    -- Nothing past the frame's own angled end.
    if f.spec.slant then
        Style.Clip(f, s:GetStatusBarTexture(), "inner")
        Style.Clip(f, w:GetStatusBarTexture(), "inner")
    end
    return s
end

-- A bar like the incoming heal's own (angled end, wedge), for a heal look to
-- draw with.
function UF.NewHealSegment(f) return segment(f, "heals", 1) end

function UF.CreatePrediction(f)
    f.heals = segment(f, "heals", 1)
    f.healsOther = segment(f, "heals", 1)
    f.healsOther:Hide()
    f.healsOther.wedge:Hide()
    f.absorbs = segment(f, "absorbs", 1)
    local ha = predictionBar(f, "healAbsorbs")
    ha:SetFrameLevel(f.health:GetFrameLevel() + 1)
    ha:SetMinMaxValues(0, 1)
    ha:SetValue(0)
    ha:Hide()
    f.healAbsorbs = ha
    UF.CreateOvershield(f)
    -- The bars are as long as the health bar and kept in sync whenever it
    -- resizes, so one laid out before its tile had a size (0 px) still shows.
    f.health:HookScript("OnSizeChanged", function(bar, w, h)
        if bar:GetOrientation() == "VERTICAL" then
            f.heals:SetHeight(h); f.healsOther:SetHeight(h); f.absorbs:SetHeight(h); f.healAbsorbs:SetHeight(h)
        else
            f.heals:SetWidth(w); f.healsOther:SetWidth(w); f.absorbs:SetWidth(w); f.healAbsorbs:SetWidth(w)
        end
        if f.healLook then ns.HealLook.Size(f, w, h) end
    end)
end

-- The bars chained off the fill's end: the heals (yours, then everyone
-- else's when they're apart), then the shield.
local function chainOf(f)
    if f.splitHeals then return { f.heals, f.healsOther, f.absorbs } end
    return { f.heals, f.absorbs }
end

function UF.CreateOvershield(f)
    local O, c = UF.OVERSHIELD, UF.PREDICTION.absorbs.color
    local o = CreateFrame("StatusBar", nil, f)
    o:SetFrameLevel(f.health:GetFrameLevel() + 2)
    o:SetStatusBarTexture(O.stripes)
    local tex = o:GetStatusBarTexture()
    tex:SetTexture(O.stripes, "REPEAT", "REPEAT")
    if tex.SetHorizTile then tex:SetHorizTile(true); tex:SetVertTile(true) end
    o:SetStatusBarColor(c[1], c[2], c[3], O.alpha)
    o:SetMinMaxValues(0, 1)
    o:SetValue(0)
    o:SetAlpha(0)
    o.glow = o:CreateTexture(nil, "OVERLAY")
    o.glow:SetTexture(O.glow)
    o.glow:SetBlendMode("ADD")
    if f.spec.slant then
        Style.Clip(f, tex, "inner")
        Style.Clip(f, o.glow, "inner")
    end
    f.overshield = o
end

-- Health filling bottom to top (fillVertical): heals and shields stack upward
-- from the fill's top edge and the overshield comes down from the top. No
-- angled ends on a tile.
function UF.LayChainUp(f, list)
    local h = f.health:GetHeight()
    local anchor = f.health:GetStatusBarTexture()
    for _, s in ipairs(list) do
        s:ClearAllPoints()
        s:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 0)
        s:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 0)
        s:SetHeight(h)
        s:SetOrientation("VERTICAL")
        s:SetReverseFill(false)
        Style.AngleFill(s, nil, 0)
        s.wedge:Hide()
        anchor = s:GetStatusBarTexture()
    end
end

-- The overshield lies over the health bar, whose end moves in while some max
-- health is lost (TileInfo.lua).
function UF.ShiftOvershield(f)
    local o = f.overshield
    if not o then return end
    local by, x, y = f.overshieldReverse and 0 or ns.TileInfo.Shift(f), 0, 0
    if f.health:GetOrientation() == "VERTICAL" then y = -by else x = UF.FillLean(f) and by or -by end
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", f.health, "TOPLEFT", x, y)
    o:SetPoint("BOTTOMRIGHT", f.health, "BOTTOMRIGHT", x, y)
end

local function layoutPredictionVertical(f)
    local h = f.health:GetHeight()
    UF.LayChainUp(f, chainOf(f))
    local o = f.overshield
    if o then
        UF.ShiftOvershield(f)
        o:SetOrientation("VERTICAL")
        -- From the top down, or reversed from the bottom up.
        local fromTop = not f.overshieldReverse
        o:SetReverseFill(fromTop)
        local edge = fromTop and "BOTTOM" or "TOP"
        local fill = o:GetStatusBarTexture()
        o.glow:ClearAllPoints()
        o.glow:SetPoint("LEFT", fill, edge .. "LEFT", 0, 0)
        o.glow:SetPoint("RIGHT", fill, edge .. "RIGHT", 0, 0)
        o.glow:SetHeight(UF.OVERSHIELD.glowWidth)
        -- The game's art is an upright line, rotated to lie along the top
        -- (stretched as is, it smeared into a blob).
        o.glow:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
        o:SetShown(f.predictAbsorbs and f.overshieldOn)
    end
    -- A heal absorb comes down from the fill's top.
    local ha, fill = f.healAbsorbs, f.health:GetStatusBarTexture()
    ha:ClearAllPoints()
    ha:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    ha:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
    ha:SetHeight(h)
    ha:SetOrientation("VERTICAL")
    ha:SetReverseFill(true)
    f.heals:SetShown(f.predictHeals)
    f.healsOther:SetShown(f.predictHeals and f.splitHeals)
    f.absorbs:SetShown(f.predictAbsorbs)
    ha:SetShown(f.healAbsorbsOn)
    ns.HealLook.Apply(f)
end

-- The shield's texture per the Colors page: stripes (the default, and the
-- fallback when a shared bar isn't registered), plain, or "lsm:<name>".
-- Returns the file and whether it tiles.
function UF.ShieldTexture(style)
    if style == "plain" then return "Interface\\Buttons\\WHITE8x8", false end
    local shared = DUI.Media and DUI.Media.Fetch("statusbar", style)
    if shared then return shared, false end
    return UF.OVERSHIELD.stripes, true
end

-- The heal and shield colors and the shield's texture, from db.colors. The
-- wedge bars follow the shield, and so does the overshield unless the Colors
-- page gives it its own color (overshieldPaint) or texture (overshieldStyle).
-- Also stores on the frame whether it shows (overshield) and which end it fills
-- from (overshieldReverse), whether your heals are apart (splitHeals) and
-- whether it shows heal absorbs (healAbsorbsOn, only with its heals on), for
-- LayoutPrediction and UpdatePrediction.
local function paintSegment(s, c, a)
    s:SetStatusBarColor(c[1], c[2], c[3], a)
    s.wedge:SetStatusBarColor(c[1], c[2], c[3], a)
    if s.lip then s.lip:SetStatusBarColor(c[1], c[2], c[3], a) end
end
function UF.StylePrediction(f)
    local c = UF.colors or {}
    local P = UF.PREDICTION
    local hc = type(c.healColor) == "table" and c.healColor or P.heals.color
    local ac = type(c.absorbColor) == "table" and c.absorbColor or P.absorbs.color
    local oc = c.overshieldPaint == "custom" and type(c.overshieldColor) == "table" and c.overshieldColor or ac
    f.overshieldOn = c.overshield ~= false
    f.overhealOn = c.overheal ~= false
    f.overshieldReverse = c.overshieldReverse == true
    f.splitHeals = c.ownHealPaint == "custom"
    f.healAbsorbsOn = c.healAbsorbs == true and f.predictHeals == true
    -- The look a heal wears (flat: this block), and the colors it paints with.
    local HL = ns.HealLook
    f.healStyle = HL.STYLES[c.healStyle] and c.healStyle or "flat"
    f.healPaint, f.ownHealPaint = hc, nil
    if f.heals then
        if f.splitHeals then
            f.ownHealPaint = type(c.ownHealColor) == "table" and c.ownHealColor or P.ownHeals.color
            paintSegment(f.heals, f.ownHealPaint, HL.BlockAlpha(f.healStyle, P.ownHeals.alpha))
            paintSegment(f.healsOther, hc, HL.BlockAlpha(f.healStyle, P.heals.alpha))
        else
            paintSegment(f.heals, hc, HL.BlockAlpha(f.healStyle, P.heals.alpha))
        end
    end
    local file, tile = UF.ShieldTexture(c.absorbStyle)
    if f.healAbsorbsOn then
        local hac = type(c.healAbsorbColor) == "table" and c.healAbsorbColor or P.healAbsorbs.color
        local ha = f.healAbsorbs
        ha:SetStatusBarColor(hac[1], hac[2], hac[3], P.healAbsorbs.alpha)
        -- The shield texture setting, but white stripes for the game's blue ones.
        local hf, ht = file, tile
        if hf == UF.OVERSHIELD.stripes then hf = P.healAbsorbs.stripes end
        local tex = ha:GetStatusBarTexture()
        tex:SetTexture(hf, ht and "REPEAT" or nil, ht and "REPEAT" or nil)
        if tex.SetHorizTile then tex:SetHorizTile(ht); tex:SetVertTile(ht) end
    end
    local oFile, oTile = file, tile
    local os = c.overshieldStyle
    if type(os) == "string" and os ~= "shield" then oFile, oTile = UF.ShieldTexture(os) end
    local bars = { f.absorbs, f.absorbs and f.absorbs.wedge, f.overshield }
    for i = 1, 3 do
        local s = bars[i]
        if s then
            local over = i == 3
            local col = over and oc or ac
            s:SetStatusBarColor(col[1], col[2], col[3], over and UF.OVERSHIELD.alpha or P.absorbs.alpha)
            local tex = s:GetStatusBarTexture()
            if type(tex) == "table" then
                local fl, tl = file, tile
                if over then fl, tl = oFile, oTile end
                tex:SetTexture(fl, tl and "REPEAT" or nil, tl and "REPEAT" or nil)
                if tex.SetHorizTile then tex:SetHorizTile(tl); tex:SetVertTile(tl) end
            end
        end
    end
end

-- Which way a frame's health fills, and its fill's angled edge as AngleFill
-- last set it: growLeft, cut (0 when square), under, edge.
function UF.FillLean(f)
    local growLeft = f.growLeft
    if type(growLeft) ~= "boolean" then growLeft = f.spec.slant == "left" end
    local edge, c, under = Style.GetFillAngle(f.health)
    return growLeft, edge and c or 0, under, edge
end

-- With Overheal on, a heal runs on past the frame's end, so only the end it
-- starts from cuts it. Its own fill leans at the same angle as that end, so
-- the overheal keeps the frame's shape. Overheal off: both ends cut it.
function UF.ClipOverheal(f, tex, growLeft)
    if not f.spec.slant then return end
    local only = f.overhealOn ~= false and (growLeft and "right" or "left") or nil
    Style.Clip(f, tex, "inner", nil, only)
    Style.LayoutSlant(f)
end

-- The frame's angled end toward end_ cuts the bars a little before the health
-- bar's own angled end does: the two lines lean the same but start at different
-- heights. Returns how far apart they are across, or 0.
function UF.EndGap(f, end_)
    local sl = f.spec.slant and Style.GetSlant(f)
    if not sl or sl.ref or not UF.HasEnd(sl.side, end_) then return 0 end
    local H, T, cut = f:GetHeight(), Pixel.Px(f, Style.BorderPx(f)), sl.cut
    if H <= 0 then return 0 end
    local at = cut * (f.healthTop or T) / H
    -- A flipped end's cut is measured up from the bottom corner.
    if UF.EdgeUnder(sl.under, end_) then at = cut - at - (f.healthCut or 0) end
    return math.max(0, T * (math.sqrt(H * H + cut * cut) / H - 1) + at)
end

-- The sliver of health the frame's angled end cuts off, filled by a heal that
-- runs on past it. It wears the health fill's own edge, so with room left in
-- the bar the fill never reaches the sliver and nothing shows.
function UF.LayLip(f, s, growLeft, cut)
    local sl = f.spec.slant and Style.GetSlant(f)
    local toward = growLeft and "left" or "right"
    local edge = Style.GetFillMask(f.health)
    local on = f.overhealOn ~= false and cut > 0 and edge and edge.added
        and sl and not sl.ref and UF.HasEnd(sl.side, toward)
    local lip = s.lip
    if not on then
        if lip then lip:Hide() end
        return
    end
    if not lip then
        lip = Style.Bar(s.wedge, "seamless", UF.MediaOf(f.spec).bars.health)
        Style.BarBack(lip):Hide()
        -- Both heals start at full health's end, so your own goes on top.
        lip:SetFrameLevel(s.wedge:GetFrameLevel() + (s == f.heals and 1 or 0))
        lip:SetMinMaxValues(0, 1)
        lip:SetValue(s:GetValue())
        lip:SetStatusBarColor(s:GetStatusBarColor())
        lip.mask = lip:CreateMaskTexture()
        lip:GetStatusBarTexture():AddMaskTexture(lip.mask)
        lip:GetStatusBarTexture():AddMaskTexture(edge)
        s.lip = lip
    end
    local lead, back = growLeft and "LEFT" or "RIGHT", growLeft and "RIGHT" or "LEFT"
    local dir = growLeft and 1 or -1
    local one = Pixel.Px(f, 1)
    lip:ClearAllPoints()
    -- On the fill, not the bar: the edge's mask is solid again past the fill.
    local fill = f.health:GetStatusBarTexture()
    lip:SetPoint("TOP" .. lead, fill, "TOP" .. lead, 0, 0)
    lip:SetPoint("BOTTOM" .. lead, fill, "BOTTOM" .. lead, 0, 0)
    lip:SetWidth(cut + UF.EndGap(f, toward) + one)
    -- The frame's end line, a pixel in: two soft edges on one line would let the
    -- world show through between them.
    local H = f:GetHeight()
    local x = (Pixel.Px(f, Style.BorderPx(f)) + one) * math.sqrt(H * H + sl.cut * sl.cut) / H + sl.cut
    local m = lip.mask
    m:SetTexture(Style.SlantImage(true, toward, UF.EdgeUnder(sl.under, toward), sl.cut, f),
        "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    m:ClearAllPoints()
    m:SetPoint("TOP" .. back, f, "TOP" .. lead, dir * x, 0)
    m:SetPoint("BOTTOM" .. back, f, "BOTTOM" .. lead, dir * x, 0)
    m:SetWidth(4 * sl.cut)
    lip:Show()
end

-- A square end has no angled cut, so nothing stopped Glow tip's fade there. The
-- health glides to a new value while the heal takes its own at once, and until
-- it caught up the fade stuck out past the frame by all the health just lost. A
-- mask the health bar's size holds it. tex: the texture. ahead: how far past
-- the end it may still reach (a soft glow). Never for shields: cutting those at
-- the bar's end hid them at full health in game.
UF.END_PAD = 1   -- into the border on every side, clear of the mask's soft rim
function UF.HoldEnd(f, tex, ahead)
    local growLeft = UF.FillLean(f)
    local vertical = f.health:GetOrientation() == "VERTICAL"
    local sl = f.spec.slant and Style.GetSlant(f)
    -- An angled end cuts them already, and a texture takes only three masks.
    if sl and not vertical and UF.HasEnd(sl.side, growLeft and "left" or "right") then return end
    if tex:GetNumMaskTextures() >= 3 then return end
    ahead = ahead or 0
    f.endMasks, f.endHeld = f.endMasks or {}, f.endHeld or {}
    local m = f.endMasks[ahead]
    if not m then
        m = f.health:CreateMaskTexture()
        m:SetTexture(Style.MASK_SOLID, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        f.endMasks[ahead] = m
    end
    local pad = UF.END_PAD
    local far = pad + ahead
    m:ClearAllPoints()
    m:SetPoint("TOPLEFT", f.health, "TOPLEFT", (growLeft and not vertical) and -far or -pad, vertical and far or pad)
    m:SetPoint("BOTTOMRIGHT", f.health, "BOTTOMRIGHT", (growLeft or vertical) and pad or far, -pad)
    if f.endHeld[tex] == m then return end
    if f.endHeld[tex] then tex:RemoveMaskTexture(f.endHeld[tex]) end
    tex:AddMaskTexture(m)
    f.endHeld[tex] = m
end

-- Takes those masks off before a layout: an end turned angled needs their room.
function UF.FreeEnds(f)
    if not f.endHeld then return end
    for tex, m in pairs(f.endHeld) do
        tex:RemoveMaskTexture(m)
        f.endHeld[tex] = nil
    end
end

-- Lays bars end to end off the health fill's edge, each with its wedge.
-- Returns the edge's cut and whether the fill grows leftward.
function UF.LayChain(f, list)
    -- Each segment's edge copies the health fill's own (laid out just before):
    -- which end it runs toward, how far it leans, and whether it's flipped.
    local growLeft, c, under, edge = UF.FillLean(f)
    local lead = growLeft and "LEFT" or "RIGHT"
    local back = growLeft and "RIGHT" or "LEFT"
    local w = f.health:GetWidth()
    local anchor = f.health:GetStatusBarTexture()
    for _, s in ipairs(list) do
        s:SetOrientation("HORIZONTAL")
        s:ClearAllPoints()
        s:SetPoint("TOP" .. back, anchor, "TOP" .. lead, 0, 0)
        s:SetPoint("BOTTOM" .. back, anchor, "BOTTOM" .. lead, 0, 0)
        s:SetWidth(w)
        s:SetReverseFill(growLeft)
        Style.AngleFill(s, edge, c, under)
        local wedge = s.wedge
        wedge:ClearAllPoints()
        wedge:SetPoint("TOP" .. lead, anchor, "TOP" .. lead, 0, 0)
        wedge:SetPoint("BOTTOM" .. lead, anchor, "BOTTOM" .. lead, 0, 0)
        wedge:SetWidth(math.max(c, 0.01))
        wedge.mask:SetTexture(Style.SlantImage(true, growLeft and "left" or "right", under, c, f.health), "CLAMP", "CLAMP")
        -- The mask's line runs from the fill's edge at the top to a cut back at
        -- the bottom (the other way round on a flipped edge), so it hangs off the
        -- wedge's back side.
        wedge.mask:ClearAllPoints()
        wedge.mask:SetPoint("TOP" .. back, wedge, "TOP" .. back, 0, 0)
        wedge.mask:SetPoint("BOTTOM" .. back, wedge, "BOTTOM" .. back, 0, 0)
        wedge.mask:SetWidth(4 * math.max(c, 0.01))
        -- The wedge is also cut by this segment's own angled end. Without it, a
        -- heal smaller than the slant filled the whole triangle while its end
        -- stopped partway, and a square step showed below the end.
        -- A texture takes three masks, so the wedge keeps only the clip of the
        -- end the fill runs toward: it sits at the fill's edge, never near the
        -- end the fill starts from. An overheal's wedge goes out past that end
        -- with its heal: cut there, a heal at full health began in an upright
        -- line, off the health's angled end.
        local heal = s == f.heals or s == f.healsOther
        if heal then UF.ClipOverheal(f, s:GetStatusBarTexture(), growLeft) end
        local wtex, em = wedge:GetStatusBarTexture(), Style.GetFillMask(s)
        if heal and f.overhealOn ~= false then
            UF.ClipOverheal(f, wtex, growLeft)
        elseif f.spec.slant then
            Style.Clip(f, wtex, "inner", nil, growLeft and "left" or "right")
            Style.LayoutSlant(f)
        end
        if not (em and em.added) then em = nil end
        if wedge.edgeMask and wedge.edgeMask ~= em then
            wtex:RemoveMaskTexture(wedge.edgeMask)
            wedge.edgeMask = nil
        end
        if em and not wedge.edgeMask and wtex:GetNumMaskTextures() < 3 then
            wtex:AddMaskTexture(em)
            wedge.edgeMask = em
        end
        if heal then UF.LayLip(f, s, growLeft, c) end
        -- The next segment starts where this one's fill ends.
        anchor = s:GetStatusBarTexture()
    end
    return c, growLeft
end

-- Lays the heals, shields and overshield over f.health, whose fill's edge
-- (Style.AngleFill, set just before) they copy.
function UF.LayoutPrediction(f)
    UF.FreeEnds(f)
    UF.StylePrediction(f)
    if f.health:GetOrientation() == "VERTICAL" then return layoutPredictionVertical(f) end
    for _, s in ipairs({ f.heals, f.healsOther, f.absorbs, f.overshield, f.healAbsorbs }) do s:SetOrientation("HORIZONTAL") end
    local c, growLeft = UF.LayChain(f, chainOf(f))
    local lead = growLeft and "LEFT" or "RIGHT"
    local w = f.health:GetWidth()
    -- The overshield fills from the frame's end back over the health (or, when
    -- reversed, from where the health starts). Its line sits on the edge it
    -- grows from.
    local o = f.overshield
    if o then
        UF.ShiftOvershield(f)
        local fromEnd = not f.overshieldReverse
        o:SetReverseFill(growLeft ~= fromEnd)
        local free = (growLeft == fromEnd) and "RIGHT" or "LEFT"
        local fill = o:GetStatusBarTexture()
        o.glow:ClearAllPoints()
        o.glow:SetPoint("TOP", fill, "TOP" .. free, 0, 0)
        o.glow:SetPoint("BOTTOM", fill, "BOTTOM" .. free, 0, 0)
        o.glow:SetWidth(UF.OVERSHIELD.glowWidth)
        o.glow:SetTexCoord(0, 0, 0, 1, 1, 0, 1, 1)
        o:SetShown(f.predictAbsorbs and f.overshieldOn)
    end
    -- A heal absorb runs from the fill's edge back over it, wearing the fill's
    -- masks so its start leans with that edge.
    local ha, fill = f.healAbsorbs, f.health:GetStatusBarTexture()
    if f.healAbsorbsOn then
        ha:ClearAllPoints()
        ha:SetPoint("TOP" .. lead, fill, "TOP" .. lead, 0, 0)
        ha:SetPoint("BOTTOM" .. lead, fill, "BOTTOM" .. lead, 0, 0)
        ha:SetWidth(w)
        ha:SetReverseFill(not growLeft)
        Style.SameMasks(ha:GetStatusBarTexture(), fill)
    end
    local others = f.predictHeals and f.splitHeals
    f.heals:SetShown(f.predictHeals)
    f.healsOther:SetShown(others)
    f.absorbs:SetShown(f.predictAbsorbs)
    ha:SetShown(f.healAbsorbsOn)
    f.heals.wedge:SetShown(c > 0 and f.predictHeals)
    f.healsOther.wedge:SetShown(c > 0 and others)
    f.absorbs.wedge:SetShown(c > 0 and f.predictAbsorbs)
    ns.HealLook.Apply(f)
end

-- Your DoTs' remaining damage (DUI.Dots): a veil over the end of the health
-- fill they'll still take, and a skull on the portrait (or past the frame's
-- outer end) once they're enough to kill. Only the target has these.
function UF.CreateDots(f)
    local Dots = DUI.Dots
    f.dotVeil = Dots.NewVeil(f.health, 1)
    -- Nothing past the frame's own angled end (a reversed fill starts there).
    if f.spec.slant then
        Style.Clip(f, f.dotVeil.bar:GetStatusBarTexture(), "inner")
        Style.Clip(f, f.dotVeil.wedge, "inner")
    end
    f.dotSkull = Dots.NewSkull(f.overlay, 18)
    f.dotSkull:SetFrameLevel(f:GetFrameLevel() + 12)   -- above the portrait's ring
    f.health:HookScript("OnSizeChanged", function()
        if f.dotCfg then UF.LayoutDots(f, f.dotCfg) end
    end)
end

function UF.LayoutDots(f, cfg)
    local Dots = DUI.Dots
    f.dotCfg = cfg
    f.dotTint = cfg.dotTint ~= false
    f.dotSkullOn = cfg.dotSkull ~= false
    Dots.Want("unitframes", f.dotTint or f.dotSkullOn)
    Dots.LayoutVeil(f.dotVeil, f.health, f.growLeft == true)
    Dots.TintVeil(f.dotVeil, Dots.Tint())
    local s = f.dotSkull
    s:ClearAllPoints()
    -- With the portrait on its own, the skull goes along with it, unless the
    -- icons were asked to stay on the frame.
    local home = (f.portraitFree and not f.iconsStay) and f.portraitHolder or f.overlay
    if s:GetParent() ~= home then s:SetParent(home) end
    s:SetFrameLevel((home == f.overlay and f or home):GetFrameLevel() + 12)
    local p = f.portrait
    if p and f.portraitMode and f.portraitMode ~= "none" and not f.iconsStay then
        Dots.SizeSkull(s, math.max(12, math.floor(p:GetHeight() * 0.55 + 0.5)))
        s:SetPoint("CENTER", p, "CENTER", 0, 0)
    else
        -- The outer end is the one without the angle, however the bars fill.
        Dots.SizeSkull(s, 16)
        if f.spec.slant == "left" then
            s:SetPoint("LEFT", f, "RIGHT", 4, 0)
        else
            s:SetPoint("RIGHT", f, "LEFT", -4, 0)
        end
    end
    UF.UpdateDots(f)
end

function UF.UpdateDots(f)
    if not f.dotVeil then return end
    local Dots = DUI.Dots
    local veil = f.dotTint and f.dotVeil or nil
    local skull = f.dotSkullOn and f.dotSkull or nil
    if f.test then
        local s = f.test
        Dots.PaintSample(veil, skull, 100, s.dots or 0, s.dotSkull == true)
    else
        Dots.Paint(f.unitToken, veil, skull)
    end
    if not veil then f.dotVeil:Hide() end
    if not skull then f.dotSkull:Hide() end
end

local function amount(fn, u)
    if type(fn) ~= "function" then return 0 end
    local v = fn(u)
    if type(v) == "nil" then return 0 end
    return v
end

local function setPredictBar(s, max, v)
    s:SetMinMaxValues(0, max)
    s:SetValue(v)
    s.wedge:SetValue(v)
    if s.lip then s.lip:SetValue(v) end
end

-- Runs on every health change of every frame and tile, so no tables per call.
-- heals is yours alone while your heals are apart, and others is everyone
-- else's. others and healAbsorbs are only read while their bars are on.
function UF.SetPrediction(f, max, heals, absorbs, others, healAbsorbs)
    setPredictBar(f.heals, max, heals)
    setPredictBar(f.absorbs, max, absorbs)
    if f.splitHeals then setPredictBar(f.healsOther, max, others) end
    if f.healAbsorbsOn then
        f.healAbsorbs:SetMinMaxValues(0, max)
        f.healAbsorbs:SetValue(healAbsorbs)
    end
end

-- The frame's heal prediction calculator (one per frame, never shared), filled
-- for the unit. nil when the client has none or it can't be read. Heals are
-- capped by the client at the missing health plus UF.HEAL_OVERFLOW's fraction
-- of the bar (the game's raid frames use 1.05), so an overheal still shows past
-- the health's end but never longer than that (a 5 health totem once showed
-- one a whole frame long). With overheal off the heal stops at the missing
-- health. Absorbs fit in the missing health, and what doesn't fit is the
-- overshield. A heal absorb never runs past the health, and while heal absorbs
-- show, heals and heal absorbs eat into each other as they will in play; with
-- them off the calculator keeps the client's own mode. With your heals apart
-- the calculator is filled with you as the healer.
UF.HEAL_OVERFLOW = 1.25
local function filledCalc(f, u)
    if type(CreateUnitHealPredictionCalculator) ~= "function" or type(UnitGetDetailedHealPrediction) ~= "function" then
        return nil
    end
    local calc = f.healCalc
    if not calc then
        local made = CreateUnitHealPredictionCalculator()
        if not made then return nil end
        calc = made
        local mode = Enum.UnitDamageAbsorbClampMode and Enum.UnitDamageAbsorbClampMode.MissingHealth
        if type(mode) == "number" and calc.SetDamageAbsorbClampMode then DUI.SafeCall(calc.SetDamageAbsorbClampMode, calc, mode) end
        local heal = Enum.UnitIncomingHealClampMode and Enum.UnitIncomingHealClampMode.MissingHealth
        if type(heal) == "number" and calc.SetIncomingHealClampMode then DUI.SafeCall(calc.SetIncomingHealClampMode, calc, heal) end
        local clamp = Enum.UnitHealAbsorbClampMode and Enum.UnitHealAbsorbClampMode.CurrentHealth
        if type(clamp) == "number" and calc.SetHealAbsorbClampMode then DUI.SafeCall(calc.SetHealAbsorbClampMode, calc, clamp) end
        f.healAbsorbModeWas = calc.GetHealAbsorbMode and calc:GetHealAbsorbMode() or nil
        f.healAbsorbMode = f.healAbsorbModeWas
        f.healCalc = calc
    end
    local overflow = f.overhealOn == false and 1 or UF.HEAL_OVERFLOW
    if f.healOverflow ~= overflow and calc.SetIncomingHealOverflowPercent then
        DUI.SafeCall(calc.SetIncomingHealOverflowPercent, calc, overflow)
        f.healOverflow = overflow
    end
    local want = f.healAbsorbModeWas
    if f.healAbsorbsOn then want = Enum.UnitHealAbsorbMode and Enum.UnitHealAbsorbMode.ReducedByIncomingHeals end
    if type(want) == "number" and f.healAbsorbMode ~= want and calc.SetHealAbsorbMode then
        DUI.SafeCall(calc.SetHealAbsorbMode, calc, want)
        f.healAbsorbMode = want
    end
    local healer = f.splitHeals and "player" or nil
    if not DUI.SafeCall(UnitGetDetailedHealPrediction, u, healer, calc) then return nil end
    return calc
end

-- The absorbs that fit in the missing health, and whether there's more (an
-- overshield), from the client's heal prediction calculator. Both may be secret,
-- so they only go to the bars and the alpha setter. Without the calculator:
-- the whole shield and no overshield. calc: one already filled.
function UF.Absorbs(f, u, calc)
    calc = calc or filledCalc(f, u)
    if not calc then return amount(UnitGetTotalAbsorbs, u), nil end
    local fits, over = calc:GetDamageAbsorbs()
    if type(fits) == "nil" then return amount(UnitGetTotalAbsorbs, u), nil end
    return fits, over
end

-- The incoming heal, capped at UF.HEAL_OVERFLOW, and 0 for others. With your
-- heals apart: yours, then everyone else's, and with no split to be had the
-- whole heal as everyone else's. The third is the whole heal either way. May
-- be secret, so they only go to the bars. Without the calculator, the whole
-- heal.
function UF.Heals(f, u, calc)
    local all
    if calc and calc.GetIncomingHeals then
        local fits, mine, others = calc:GetIncomingHeals()
        if type(fits) ~= "nil" then
            if f.splitHeals and type(mine) ~= "nil" and type(others) ~= "nil" then return mine, others, fits end
            all = fits
        end
    end
    if type(all) == "nil" then all = amount(UnitGetIncomingHeals, u) end
    if f.splitHeals then return 0, all, all end
    return all, 0, all
end

-- The heal absorb left after incoming heals, held to the health. May be
-- secret. Without the calculator, none.
function UF.HealAbsorbs(calc)
    if not (calc and calc.GetHealAbsorbs) then return 0 end
    local v = calc:GetHealAbsorbs()
    if type(v) == "nil" then return 0 end
    return v
end

-- max: the unit's max health when the caller already read it.
function UF.UpdatePrediction(f, max)
    if f.test then return end
    local u = f.unitToken
    -- No "x and amount or 0": an amount may be secret and can't be tested.
    local heals, absorbs, over, others, healAbsorbs, whole = 0, 0, nil, 0, 0, 0
    local calc = (f.predictHeals or f.predictAbsorbs) and filledCalc(f, u) or nil
    if f.predictHeals then heals, others, whole = UF.Heals(f, u, calc) end
    if f.predictAbsorbs then absorbs, over = UF.Absorbs(f, u, calc) end
    if f.healAbsorbsOn then healAbsorbs = UF.HealAbsorbs(calc) end
    if type(max) == "nil" then max = ns.TileInfo.Range(f, UnitHealthMax(u)) end
    UF.SetPrediction(f, max, heals, absorbs, others, healAbsorbs)
    local look = f.healLook
    if look and look.style then ns.HealLook.Feed(f, u, max, heals, others, whole, type(calc) ~= "nil") end
    local o = f.overshield
    if o then
        if f.predictAbsorbs and f.overshieldOn ~= false and type(over) ~= "nil" then
            o:SetMinMaxValues(0, max)
            o:SetValue(amount(UnitGetTotalAbsorbs, u))
            if not pcall(o.SetAlphaFromBoolean, o, over, 1, 0) then o:SetAlpha(0) end
        else
            o:SetAlpha(0)
        end
    end
end

-- A tile's heals and absorbs, read once per frame. A heal landing sends its
-- health and prediction events together, and 40 tiles get hundreds per second.
-- Other frames read immediately, and so does a new unit (UpdateHealth's
-- instant). max: same as UpdatePrediction's.
local predictDue, predictArmed = {}, false
local function flushPrediction()
    predictArmed = false
    for f in pairs(predictDue) do
        predictDue[f] = nil
        -- The header can remove the member from a tile before this read (a
        -- release, a roster shuffle), leaving no unit to read. A new one redraws
        -- the whole tile.
        if UnitExists(f.unitToken) then DUI.SafeCall(UF.UpdatePrediction, f) end
    end
end
function UF.PredictSoon(f, max)
    if not (f.spec and f.spec.group) then return UF.UpdatePrediction(f, max) end
    predictDue[f] = true
    if predictArmed then return end
    predictArmed = true
    C_Timer.After(0, flushPrediction)
end

-- Turns the aggro pulse on (true, or a secret "is tanking" flag the client
-- turns into shown or hidden) or off. Motion off keeps the band still.
function UF.Pulse(p, on)
    local secret = type(on) ~= "nil" and issecretvalue and issecretvalue(on)
    if type(on) == "nil" or (not secret and not on) or not DUI.Motion.On() then
        p.pulseAnim:Stop()
        p.pulseHold:Hide()
        p.haloAnim:Stop()
        p.halo:Hide()
        return
    end
    -- The halo's alpha belongs to its animation, so a secret answer can't gate
    -- it. In that case only the band's light pulses.
    if secret then
        p.haloAnim:Stop()
        p.halo:Hide()
    else
        local red = UF.THREAT_COLORS.aggro
        DUI.Palette.Paint(p.halo, "SetVertexColor", red, 1)
        p.haloFade:SetToAlpha(p.haloPeak or UF.HALO_ALPHA)
        p.halo:Show()
    end
    local red = UF.THREAT_COLORS.aggro
    local r, g, b = math.min(1, red[1] + 0.3), math.min(1, red[2] + 0.3), math.min(1, red[3] + 0.3)
    p.pulse:SetVertexColor(r, g, b, 1)
    p.pulseEye:SetShown(p.elite:IsShown() and not p.shapeArt)
    p.pulseHold:Show()
    if secret then p.pulseHold:SetAlphaFromBoolean(on, 1, 0) else p.pulseHold:SetAlpha(1) end
    if not p.pulseAnim:IsPlaying() then
        p.pulseAnim:Play()
        if not secret then p.haloAnim:Play() end
    elseif not secret and not p.haloAnim:IsPlaying() then
        p.pulseAnim:Stop()   -- start both together, in step
        p.pulseAnim:Play()
        p.haloAnim:Play()
    end
end

-- The red ring filling (on) or unwinding (off) from wherever it is. snap (or
-- Motion off) lands immediately. Once full, the plain red band takes over.
-- Unwinding, the band goes at the start and the wipe removes the red. While a
-- fill runs, any band shown before it (orange) stays underneath.
function UF.RingFill(f, on, snap)
    local p = f.portrait
    local goal = on and 1 or 0
    if p.fillGoal == goal and (p.fillAt == goal or not snap) then
        if p.fillAt == 1 then
            local red = UF.THREAT_COLORS.aggro   -- the color may have changed
            DUI.Palette.Paint(p.threatBand, "SetVertexColor", red, 1)
            UF.Pulse(p, true)
        end
        return
    end
    p.fillGoal = goal
    if p.flatOn then snap = true end
    if not on then p.threatBand:Hide(); UF.Pulse(p, nil) end
    local from = p.fillAt
    DUI.Motion.Tween(p, from, goal, snap and 0 or UF.RING_FILL_TIME * math.abs(goal - from), function(v)
        p.fillAt = v
        -- The head fades over the last 15% of the way.
        drawFill(p, v, math.min(1, math.abs(goal - v) / 0.15))
    end, function()
        drawFill(p, nil)
        if goal == 1 then
            local red = UF.THREAT_COLORS.aggro
            DUI.Palette.Paint(p.threatBand, "SetVertexColor", red, 1)
            p.threatBand:SetAlpha(1)
            p.threatBand:Show()
            UF.Pulse(p, true)
        end
    end)
end

-- One shell's glow in color c for now, or its own colors again (nil).
local function glowOver(s, c)
    if not s or s.opts.glowOver == c then return end
    s.opts.glowOver = c
    Style.PaintShellColors(s)
end

-- Your frame's glows in the fight's color, each by its own switch and apart
-- from the red outline: the frame's and its name tab's (threatGlow), the
-- portrait's wherever it sits (threatRingGlow). c nil: their own colors. A
-- secret flag can't be shown on them, so they keep their own colors then.
-- Lighting up and going out run along the glow (Ignite); this is where the
-- run ends, and with motion off it happens at once.
function UF.LightGlows(f, c)
    local body = f.threatGlow and c or nil
    local ring = f.threatRingGlow and c or nil
    local wasBody, wasRing = f.litBody, f.litRing
    if body == wasBody and ring == wasRing then
        if not ns.Ignite.Running(f) then UF.SetGlows(f, body, ring) end
        return
    end
    f.litBody, f.litRing = body, ring
    if not ns.Ignite.Run(f, body, ring, wasBody, wasRing) then UF.SetGlows(f, body, ring) end
end

-- The glows' colors at once: body for the frame and its tab, ring for the
-- portrait.
function UF.SetGlows(f, body, ring)
    glowOver(Style.GetShell(f), body)
    if f.tab then glowOver(Style.GetShell(f.tab), body) end
    local p = f.portrait
    if not p then return end
    local s = Style.GetShell(f)
    -- Both joins, so a portrait moved in or out of the frame keeps no stale
    -- color. The one showing is painted by Socket.Threat right after.
    if s and s.join then s.join.glowOver = ring end
    if p.own then p.own.glowOver = ring end
    if f.ringGlowOver ~= ring then
        f.ringGlowOver = ring
        if not f.socketOn then UF.PaintRing(f) end   -- the classic ring lights itself
    end
end

-- level is "aggro" or nil. flag (used instead) is a secret "is tanking"
-- boolean, which the client's setters turn into aggro or nothing.
function UF.ApplyThreat(f, level, flag)
    f.threatKept = nil
    local p = f.portrait
    -- With no ring drawn (None) the frame's border or tab takes the color.
    local ring = p and p:IsShown() and not p.noRing
    local red = UF.THREAT_COLORS.aggro
    UF.LightGlows(f, level and UF.THREAT_COLORS[level] or nil)
    if not f.showThreat then level, flag = nil, nil end
    -- Plugins that draw the frame's edge themselves hear what is shown now.
    if DUI.APIReport then DUI.APIReport.Threat(f, level) end
    local c = level and UF.THREAT_COLORS[level]
    if p then
        -- Plain red fills around the ring on the target, focus and you. A swap,
        -- a sample, orange and the secret path (Lua can't see what the client
        -- picks) land at once.
        local fill = ring and level == "aggro" and type(flag) == "nil"
        local calm = f.threatFresh or f.test or not (f.spec.threat or f.spec.combat)
        UF.RingFill(f, fill, calm or (not fill and (c or type(flag) ~= "nil" or not ring)))
        -- The same bright band over either ring, so the red is equally punchy.
        if fill then
            -- The fill controls the band's visibility (UF.RingFill).
        elseif type(flag) ~= "nil" and ring then
            DUI.Palette.Paint(p.threatBand, "SetVertexColor", red, 1)
            p.threatBand:Show()
            p.threatBand:SetAlphaFromBoolean(flag, 1, 0)
            UF.Pulse(p, flag)
        elseif c and ring then
            DUI.Palette.Paint(p.threatBand, "SetVertexColor", c, 1)
            p.threatBand:SetAlpha(1)
            p.threatBand:Show()
            UF.Pulse(p, level == "aggro")
        else
            p.threatBand:Hide()
            UF.Pulse(p, nil)
        end
        -- An elite's dragon keeps its color and its eyes catch fire (UF.PaintElite).
        f.threatNow = (c and ring) and c or nil
        -- The flag can be secret, so it's handed over without being tested.
        f.threatFlag = nil
        if ring then f.threatFlag = flag end
        UF.PaintElite(f)
        ns.Socket.Threat(f, f.threatNow, f.threatFlag)
    end
    -- No portrait: the name tab's border while it shows, else the frame's own
    -- (tiles, party buttons without a tab, a name row, which has none, and a
    -- frame with neither a ring nor a tab, which would show nothing at all).
    local tabOn = f.tab and f.tab:IsShown() and not f.nameRow or false
    local s = (tabOn and Style.GetShell(f.tab))
        or ((f.spec.threatOnFrame or f.nameRow or f.backdropOn or (f.spec.group and not tabOn) or not (tabOn or ring)) and Style.GetShell(f))
        or nil
    f.threatOn = (c or type(flag) ~= "nil") and true or false
    -- A style change can move it, so reset the shell it left.
    if f.threatShell and f.threatShell ~= s then
        if f.threatSecret then Style.PaintShellColors(f.threatShell) end
        Style.SetShellColors(f.threatShell, nil, nil)
        f.threatSecret = nil
    end
    f.threatShell = s
    if not s then return end
    local k = UF.THREAT_BAND_DIM
    if type(flag) ~= "nil" and not ring then
        Style.SetShellColors(s, nil, nil)
        Style.ShellColorsFromBoolean(s, flag, red, { red[1] * k, red[2] * k, red[3] * k })
        f.threatSecret = true
        return
    end
    -- Colors the client picked stay until the shell is painted again.
    if f.threatSecret then
        f.threatSecret = nil
        Style.PaintShellColors(s)
    end
    if c and not ring then
        f.threatBand = f.threatBand or {}
        local band = f.threatBand
        band[1], band[2], band[3] = c[1] * k, c[2] * k, c[3] * k
        Style.SetShellColors(s, c, band)
    else
        UF.PaintEliteEdge(f, s)
    end
end

-- The frame's border at rest: an elite's gold or silver outline when it has
-- neither a ring nor a tab to show its crest (UF.ApplyCrest), else the usual.
function UF.PaintEliteEdge(f, s)
    local e = s == Style.GetShell(f) and f.eliteEdge or nil
    if e then
        local k = UF.THREAT_BAND_DIM
        f.eliteBand = f.eliteBand or {}
        local band = f.eliteBand
        band[1], band[2], band[3] = e[1] * k, e[2] * k, e[3] * k
        Style.SetShellColors(s, e, band)
    else
        Style.SetShellColors(s, nil, nil)
    end
end

local function plainThreat(fn, ...)
    if type(fn) ~= "function" then return nil end
    return fn(...)
end

-- The dragon: an elite's gold or silver (its rank at a glance, whatever the
-- ring's color), or your own (eliteColor "own") in your chosen color
-- (UF.DRAGON_COLORS). Aggro never recolors it, its eyes catch fire instead (a
-- secret "is tanking" lights them through the client). A square's elite
-- frame has no eyes and keeps its color.
local function paintEliteBase(f, p, rc)
    if UF.Owned(f, "dragon") then return end
    if rc ~= "own" then
        DUI.Palette.Paint(p.elite, "SetVertexColor", rc, 1)
        return
    end
    local pick = UF.DRAGON_COLORS[f.dragonColor] and f.dragonColor or "class"
    local metal = UF.ELITE_RING_COLORS[pick]
    if metal then
        DUI.Palette.Paint(p.elite, "SetVertexColor", metal, 1)
        return
    end
    if pick == "accent" then
        local a, b = Style.AccentPair()
        if a then
            p.elite:SetVertexColor(1, 1, 1, 1)
            Style.Gradient(p.elite, "VERTICAL", a[1], a[2], a[3], 1, b[1], b[2], b[3], 1)
            return
        end
        local r, g, bl = Style.Accent()
        p.elite:SetVertexColor(r, g, bl, 1)
        return
    end
    local _, lo, hi, sr, sg, sb = ringColors(f, "class")
    if type(sr) ~= "nil" then
        p.elite:SetVertexColor(sr, sg, sb, 1)
        return nil
    elseif lo then
        p.elite:SetVertexColor(1, 1, 1, 1)
        p.elite:SetGradient("VERTICAL", lo, hi)   -- last, since a plain color clears it
        return
    end
    local g = UF.RING_COLOR
    DUI.Palette.Paint(p.elite, "SetVertexColor", g, 1)
end

-- One of the dragon's eyes: lit by aggro (a plain one, or the client's from a
-- secret flag), else out.
local function lightEye(f, p, t)
    if not p.elite:IsShown() or p.shapeArt then
        t:Hide()
    elseif f.threatNow then
        t:SetAlpha(1)
        t:Show()
    elseif type(f.threatFlag) ~= "nil" then
        t:Show()
        t:SetAlphaFromBoolean(f.threatFlag, 1, 0)
    else
        t:Hide()
    end
end

function UF.PaintElite(f)
    local p = f.portrait
    local rc = p and p.eliteColor
    if not rc then return end
    lightEye(f, p, p.eye)
    lightEye(f, p, p.eyeCore)
    if not p.elite:IsShown() then return end
    paintEliteBase(f, p, rc)
end

-- Your own frame's dragon (player.portraitDragon): no rank, your chosen color.
function UF.ApplyDragon(f)
    local p = f.portrait
    if f.ownDragon then
        p.elite:Show()
        p.eliteColor = "own"
        UF.PaintElite(f)
    elseif p.eliteColor == "own" then
        p.elite:Hide()
        p.eye:Hide()
        p.eyeCore:Hide()
        p.eliteColor = nil
    end
end

-- What the threat pass last drew on a frame. A mob's threat list updates many
-- times a second in a group fight, and each update used to paint the ring,
-- band and border again with the same answer. Any other paint of the threat
-- look (a full update, your own combat state, a sample) forgets it.
local function sameThreat(f, level, pct)
    return f.threatKept == true and f.threatKeptLevel == level and f.threatKeptPct == pct
end
local function keepThreat(f, level, pct)
    f.threatKept, f.threatKeptLevel, f.threatKeptPct = true, level, pct
end
function UF.ForgetThreat(f) f.threatKept = nil end

function UF.UpdateThreat(f)
    if f.test then return end
    if f.spec.groupThreat then
        -- A tile the header just emptied has no unit, and the game refuses a nil one.
        if not f.unitToken then UF.ApplyThreat(f, nil); return end
        -- A party member: red while anything is attacking them.
        local status = UnitThreatSituation(f.unitToken)
        if isSecret(status) then status = nil end
        local level = (status == 2 or status == 3) and "aggro" or nil
        if sameThreat(f, level, nil) then return end
        UF.ApplyThreat(f, level)
        keepThreat(f, level, nil)
        return
    end
    if not f.spec.threat then return end
    -- The tag and the orange step only in a group or with a pet. Alone, aggro is always on you.
    local grouped = DUI.Threat.Shared()
    local tanking, status, scaled = plainThreat(UnitDetailedThreatSituation, "player", f.unitToken)
    if isSecret(status) or isSecret(tanking) then
    -- A boss: the numbers are secret, but the state can stay plain.
        local level = DUI.Threat.Level("player", f.unitToken)
        if isSecret(tanking) and level == nil then
            -- Only the "is tanking" answer is usable, straight into the setters.
            -- It can't be compared, so it is handed over every time.
            UF.ApplyThreat(f, nil, tanking)
        else
            local lit = (level == "aggro" or (level == "warn" and grouped)) and level or nil
            if not sameThreat(f, lit, "secret") then
                UF.ApplyThreat(f, lit)
                keepThreat(f, lit, "secret")
            end
        end
        UF.ShowThreatTag(f, grouped and scaled or nil)
        return
    end
    local level = (status == 2 or status == 3) and "aggro" or nil
    if not level and grouped and type(status) == "number" then
        if status == 1 or (type(scaled) == "number" and not isSecret(scaled) and scaled >= DUI.Threat.WARN_PCT) then
            level = "warn"
        end
    end
    -- The tag shows whole percents, so that's what counts as a change.
    local pct = grouped and scaled or nil
    local plainPct = type(pct) == "nil" or (type(pct) == "number" and not isSecret(pct))
    local shown = plainPct and pct and math.floor(pct + 0.5) or nil
    if plainPct and sameThreat(f, level, shown) then return end
    UF.ApplyThreat(f, level)
    UF.ShowThreatTag(f, pct, level)
    if plainPct then keepThreat(f, level, shown) end
end

function UF.CreateStatus(f)
    local st = CreateFrame("Frame", nil, f)
    st:SetAllPoints(f)
    st:SetFrameLevel(f.portrait:GetFrameLevel() + 6)
    st.icons = {}
    for key, s in pairs(UF.STATUS) do
        local t = st:CreateTexture(nil, "ARTWORK")
        t:SetTexture(DUI.MEDIA .. s.file)
        if s.color then DUI.Palette.Paint(t, "SetVertexColor", s.color, 1) end
        t:Hide()
        st.icons[key] = t
    end
    local m = UF.LEVEL_RING
    DUI.Palette.Paint(st.icons.level, "SetVertexColor", m, 1)
    local n = UF.PVP_NEUTRAL
    DUI.Palette.Paint(st.icons.pvp, "SetVertexColor", n, 1)
    -- Your PvP flag's countdown under the crossed swords, like the game's own
    -- player frame shows once the flag is on its way off (UF.UpdatePvPTimer).
    if f.spec.unit == "player" then
        st.pvpTimer = Style.Text(st, Style.SIZE.tiny, "CENTER", UF.MediaOf(f.spec).fonts.name)
        st.pvpTimer:SetPoint("TOP", st.icons.pvp, "BOTTOM", 0, 2)
        st.pvpTimer:Hide()
    end
    -- Units too high to show a level get a skull in the badge instead.
    st.skull = st:CreateTexture(nil, "OVERLAY")
    st.skull:SetTexture(DUI.MEDIA .. "status-skull.png")
    st.skull:SetPoint("CENTER", st.icons.level, "CENTER", 0, 0)
    st.skull:Hide()
    local fonts = UF.MediaOf(f.spec).fonts
    st.levelText = Style.Text(st, 10, "CENTER", fonts.level or fonts.name)
    -- The font's digits carry extra space on their right and sit high in the
    -- line, so the box is nudged to center the glyphs themselves.
    st.levelText:SetPoint("CENTER", st.icons.level, "CENTER", UF.LEVEL_NUDGE[1], UF.LEVEL_NUDGE[2])
    st.levelText:Hide()
    -- Role icons only where spec.role asks for them (party frames). Uses the
    -- badge sheet (UF.ROLE_ICON_TEXTURE), not one of the recolored status
    -- icons, and isn't sized by UF.STATUS like the rest (UF.LayoutStatus sizes
    -- it separately).
    if f.spec.role then
        local t = st:CreateTexture(nil, "ARTWORK")
        t:SetTexture(UF.ROLE_ICON_TEXTURE)
        t:Hide()
        st.icons.role = t
    end
    f.status = st
end

-- Every paint of the level circle goes through here. A texture has one alpha
-- in game, shared by SetAlpha and its vertex color, so Level circle off rides
-- in the color's alpha or the next paint (an elite's gold) brings it back.
function UF.PaintLevelBadge(f, c)
    local st = f.status
    st.levelBadgeColor = c
    local Gilt = DUI.Gilt
    if Gilt and Gilt.On() then
        local own = c == UF.LEVEL_RING or c == UF.WHITE
        st.icons.level:SetTexture(Gilt.File(f.levelTagged and "tag" or "badge", not own and not f.levelTagged))
        if own then c = UF.WHITE end
    end
    DUI.Palette.Paint(st.icons.level, "SetVertexColor", c, f.levelCircle == false and 0 or 1)
end

-- Whether a cast bar or swing timer hangs from this frame's bottom edge.
local HUNG = { player = true, target = true, focus = true, boss = true, arena = true }
function UF.BarUnder(f)
    local unit = f.spec and UF.FrameKey(f.spec)
    local db = ns.module and ns.module.db
    if type(db) ~= "table" or not HUNG[unit] then return false end
    local cast = db[unit .. "Castbar"]
    if type(cast) ~= "table" then return false end
    local at = ns.CastBar.At(unit, cast)
    -- The player's bar can hang from a power bar standing on its own instead.
    local fromPower = unit == "player" and cast.from == "power"
        and type(db.player) == "table" and db.player.powerAt == "free"
    if cast.enabled ~= false and not fromPower and (at == "below" or at == "slide") then return true end
    -- The swing timers hang under the player frame unless they fan out under
    -- the middle cast bar, stand under the personal display, are detached or
    -- sit inside the cast bar, wherever that is. Retail has none.
    if DUI.IS_RETAIL then return false end
    local swing = db.swing
    return unit == "player" and type(swing) == "table" and swing.enabled ~= false and swing.attach ~= false
        and not (swing.inCast == true and cast.enabled ~= false)
        and (at ~= "middle" or cast.enabled == false) and not fromPower and not ns.Personal.Docks("swing")
end

-- With a portrait: crown on top, Zzz on the outer shoulder, PvP at the outer
-- hip (clear of an attached cast bar and swing timers), level at the foot.
-- Without: crown and Zzz above the name tab, the PvP flag beside the tab, level
-- at the frame's outer bottom corner.
function UF.LayoutStatus(f, cfg)
    local st, p = f.status, f.portrait
    local textPx
    local outerRight = f.spec.slant == "left"
    local out = outerRight and 1 or -1
    local icons = st.icons
    local scale = f.iconScale or {}
    for _, t in pairs(icons) do t:ClearAllPoints() end
    -- The round badge, unless the portrait's socket gives it a tag below.
    icons.level:SetTexture(DUI.MEDIA .. UF.STATUS.level.file)
    icons.level:SetTexCoord(0, 1, 0, 1)
    if f.levelTagged or (DUI.Gilt and DUI.Gilt.On()) then
        f.levelTagged = nil
        local m = f.levelRing or UF.LEVEL_RING
        UF.PaintLevelBadge(f, m)
    end
    -- The crown and role icon at home are nudged from there (leaderX/Y,
    -- roleX/Y), and sized by Corner crown / Role icon size once picked.
    local ln, rn = f.leaderNudge or UF.NO_NUDGE, f.roleNudge or UF.NO_NUDGE
    -- Icons kept on the frame while the portrait is on its own sit as if there
    -- were no portrait.
    local onRing = p:IsShown() and not f.iconsStay
    if onRing then
        local R = p:GetWidth() / 2
        for key, t in pairs(icons) do
            if key ~= "role" then
                local z = R * UF.STATUS[key].size * (scale[key] or 1)
                t:SetSize(z, z)
            end
        end
        icons.leader:SetPoint("CENTER", p, "CENTER", ln.x, R * 0.98 + ln.y)
        icons.rest:SetPoint("CENTER", p, "CENTER", out * R * 0.82, R * 0.82)
        icons.pvp:SetPoint("CENTER", p, "CENTER", out * R * 0.82, -R * 0.82)
        -- A cast bar or swing timer hanging from the bottom edge would lie
        -- under the tag there, so it takes the top join instead.
        local edge, joinX = "BOTTOM", f.socketJoinX
        if f.socketOn and not f.levelFoot and f.socketJoinTopX and UF.BarUnder(f) then
            edge, joinX = "TOP", f.socketJoinTopX
        end
        if f.socketOn and joinX and not f.levelFoot then
            -- Set into the frame: a slanted tag on the join, where the ring
            -- meets the bar's edge, leaning like the frame's end.
            local outer = outerRight and "RIGHT" or "LEFT"
            icons.level:SetPoint("CENTER", f, edge .. outer, -out * joinX, 0)
            if not f.levelSpot then
                local z = R * (scale.level or 1)
                icons.level:SetTexture(UF.LEVEL_TAG_FILE)
                icons.level:SetTexCoord(outerRight and 1 or 0, outerRight and 0 or 1, 0, 1)
                icons.level:SetSize(UF.LEVEL_TAG_W * z, UF.LEVEL_TAG * z)
                f.levelTagged = true
                UF.PaintLevelBadge(f, UF.WHITE)
            end
            textPx = math.max(8, math.floor(R * 0.25 + 0.5))
        else
            icons.level:SetPoint("CENTER", p, "CENTER", 0, -R * 0.9)
            textPx = math.max(8, math.floor(R * 0.38 + 0.5))
        end
        if icons.role then
            local z = f.rolePicked or R * UF.ROLE_SIZE
            icons.role:SetSize(z, z)
            -- The inner shoulder: rest's spot, mirrored to the other side.
            icons.role:SetPoint("CENTER", p, "CENTER", -out * R * 0.82 + rn.x, R * 0.82 + rn.y)
        end
    elseif not (f.tab and f.tab:IsShown()) then
        -- Neither a portrait nor a name tab: the icons stand in a column beside
        -- the frame's outer end, where the portrait would be, so they still show
        -- with the name on the bar.
        local H = f:GetHeight()
        local z = math.min((f.tabHeight or UF.TAB_HEIGHT) * 0.9, H / 3)
        local outer = outerRight and "RIGHT" or "LEFT"
        local inner = outerRight and "LEFT" or "RIGHT"
        icons.leader:SetSize(z * (scale.leader or 1), z * (scale.leader or 1))
        icons.rest:SetSize(z * (scale.rest or 1), z * (scale.rest or 1))
        icons.pvp:SetSize(z * 1.15 * (scale.pvp or 1), z * 1.15 * (scale.pvp or 1))
        local R = Pixel.Snap(f, H * UF.PORTRAIT_SIZE * (f.portraitScale or 1) / 2)
        icons.level:SetSize(R * UF.STATUS.level.size, R * UF.STATUS.level.size)
        -- Past the level badge, which sticks out of the outer bottom corner.
        local badge = (f.showLevel ~= false and not f.levelSpot) and icons.level:GetWidth() / 2 or 0
        local gap = out * (badge + UF.BARE_ICON_GAP)
        -- The crown is level with the elite badge on the outer top corner.
        local crest = (f.crest and f.showClassification and not f.crestSpot) and UF.CREST_SIZE / 2 or 0
        local top = out * (math.max(badge, crest) + UF.BARE_ICON_GAP)
        icons.leader:SetPoint("TOP" .. inner, f, "TOP" .. outer, top + ln.x, ln.y)
        icons.rest:SetPoint(inner, f, outer, gap, 0)
        icons.pvp:SetPoint("BOTTOM" .. inner, f, "BOTTOM" .. outer, gap, 0)
        icons.level:SetPoint("CENTER", f, "BOTTOM" .. outer, 0, 0)
        textPx = math.max(8, math.floor(R * 0.38 + 0.5))
        if icons.role then
            local r = f.rolePicked or z
            icons.role:SetSize(r, r)
            icons.role:SetPoint(inner, f, outer, gap + rn.x, rn.y)
        end
    else
        -- Crown and Zzz at name text size. The level badge as big as it would
        -- be on a portrait of this frame.
        local s = f.tabHeight or UF.TAB_HEIGHT
        local sl, sr, sp = s * 0.9 * (scale.leader or 1), s * 0.9 * (scale.rest or 1), s * 1.15 * (scale.pvp or 1)
        icons.leader:SetSize(sl, sl)
        icons.rest:SetSize(sr, sr)
        icons.pvp:SetSize(sp, sp)
        local R = Pixel.Snap(f, f:GetHeight() * UF.PORTRAIT_SIZE * (f.portraitScale or 1) / 2)
        icons.level:SetSize(R * UF.STATUS.level.size, R * UF.STATUS.level.size)
        local outer = outerRight and "RIGHT" or "LEFT"
        local inner = outerRight and "LEFT" or "RIGHT"
        icons.leader:SetPoint("BOTTOM", f.tab, "TOP", ln.x, -3 + ln.y)
        icons.rest:SetPoint("BOTTOM" .. outer, f.tab, "TOP" .. outer, 0, -2)
        -- The PvP flag beside the name tab, level with it, on its outer side.
        icons.pvp:SetPoint(inner, f.tab, outer, (outerRight and 1 or -1) * 3, 0)
        icons.level:SetPoint("CENTER", f, "BOTTOM" .. outer, 0, 0)
        textPx = math.max(8, math.floor(R * 0.38 + 0.5))
        if icons.role then
            local z = f.rolePicked or s * 0.9
            icons.role:SetSize(z, z)
            -- Rest's spot, mirrored to the tab's inner side.
            icons.role:SetPoint("BOTTOM" .. inner, f.tab, "TOP" .. inner, rn.x, -2 + rn.y)
        end
    end
    -- Moved to its own spot (Design mode, levelPos): the badge goes with its
    -- size and digits.
    if f.leaderPicked then
        local z = f.leaderPicked * (scale.leader or 1)
        icons.leader:SetSize(z, z)
    end
    if f.levelSpot then
        local at = ns.Spots.Layout(f.levelSpot, "center", ns.AuraGroups.Box(f, cfg), f.levelNudge)
        icons.level:ClearAllPoints()
        icons.level:SetPoint(at.point, f, at.relPoint, at.x, at.y)
    end
    if f.restSpot then
        local at = ns.Spots.Layout(f.restSpot, "center", ns.AuraGroups.Box(f, cfg), f.restNudge)
        icons.rest:ClearAllPoints()
        icons.rest:SetPoint(at.point, f, at.relPoint, at.x, at.y)
    end
    -- The combat swords stand in the Zzz's place, at its size, wherever it is.
    local rw, rh = icons.rest:GetSize()
    icons.combat:SetSize(rw, rh)
    icons.combat:ClearAllPoints()
    icons.combat:SetPoint("CENTER", icons.rest, "CENTER", 0, 0)
    local nudge = f.levelTagged and UF.LEVEL_NUDGE_TAG or onRing and UF.LEVEL_NUDGE or UF.LEVEL_NUDGE_BARE
    st.levelText:ClearAllPoints()
    st.levelText:SetPoint("CENTER", icons.level, "CENTER", nudge[1], nudge[2])
    -- Level circle off: the circle (or the set-in portrait's tag) goes see-through
    -- and stays as the anchor; the digits get a dark edge and the room it left.
    local bare = f.levelCircle == false
    UF.PaintLevelBadge(f, st.levelBadgeColor or UF.LEVEL_RING)
    if st.levelBare ~= bare then
        st.levelBare = bare
        Style.DressText(st.levelText, nil, bare and { outline = "OUTLINE" } or nil)
    end
    -- A picked size is used as it is, on the badge, the tag or alone.
    if (f.levelPx or 0) > 0 then
        textPx = f.levelPx
    elseif bare then
        textPx = math.floor(textPx * UF.LEVEL_BARE_TEXT + 0.5)
    end
    Style.SetTextSize(st.levelText, textPx)
    local b = icons.level:GetHeight() * (bare and UF.LEVEL_BARE_SKULL or UF.SKULL_SIZE)
    st.skull:SetSize(b, b)
end

local function plainFlag(fn, ...)
    if type(fn) ~= "function" then return false end
    local v = fn(...)
    return not isSecret(v) and v == true
end

-- A call's plain first return, or nil on errors or a secret answer.
local function plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local v = fn(...)
    if isSecret(v) then return nil end
    return v
end

-- The PvP flag's countdown: the game's player frame starts it from GetPVPTimer
-- (milliseconds left) on PVP_TIMER_UPDATE and at login, and shows it only
-- while the flag icon is up. A quarter-second ticker runs only while it counts.
local function pvpTick(f)
    local st = f.status
    local fs = st.pvpTimer
    local left = st.pvpEnd and st.pvpEnd - GetTime()
    if not left or left <= 0 then
        st.pvpEnd = nil
        if st.pvpTicker then st.pvpTicker:Cancel(); st.pvpTicker = nil end
        if fs:IsShown() then DUI.Motion.AlphaTo(fs, 0, DUI.Motion.FAST, true) end
        return
    end
    local s = math.floor(left)
    if type(SecondsToTimeAbbrev) == "function" then
        fs:SetFormattedText(SecondsToTimeAbbrev(s))
    else
        fs:SetFormattedText("%d", s)
    end
    Style.InkText(fs, "pop")
    if not st.pvpTicker then
        DUI.Motion.AlphaTo(fs, 1, DUI.Motion.FAST, true)
        st.pvpTicker = C_Timer.NewTicker(0.25, function() pvpTick(f) end)
    end
end

function UF.UpdatePvPTimer(f)
    local st = f and f.status
    if not (st and st.pvpTimer) then return end
    local left = st.pvpOn and plainFlag(IsPVPTimerRunning) and plain(GetPVPTimer)
    st.pvpEnd = (type(left) == "number" and left > 0) and GetTime() + left / 1000 or nil
    pvpTick(f)
end

-- sample: a test mode unit { level, leader, pvp } instead of the real one.
-- A status icon appearing or disappearing eases (NORMAL) when the same unit's
-- state changed (animate: resting, a new leader, the PvP flag), and changes
-- instantly on a unit swap, a setting or a sample.
local function showIcon(tex, on, animate)
    -- Already resting where it's asked to be (no fade under way): the status
    -- pass asks every icon of every frame and tile, and almost none change.
    local key = tex.__duiAlphaKey
    if not (key and type(key.goal) ~= "nil") then
        if not on then
            if not tex:IsShown() then return end
        elseif tex:IsShown() then
            local a = tex:GetAlpha()
            if not isSecret(a) and a == 1 then return end
        end
    end
    DUI.Motion.AlphaTo(tex, on and 1 or 0, animate and DUI.Motion.NORMAL or 0, true)
end

-- animate: a state change on the same unit (Units.lua's status pass,
-- UNIT_LEVEL). Icons ease and a level gained bumps the badge.
function UF.UpdateStatus(f, sample, animate)
    local st = f.status
    if not st then return end
    -- Icons in the corners (UF.UpdateLeader, UF.UpdateRole), so none on the set.
    if f.cornerMode then
        for _, t in pairs(st.icons) do t:Hide() end
        st.skull:Hide()
        st.levelText:Hide()
        st.pvpOn = false
        UF.UpdatePvPTimer(f)
        return
    end
    local u = UF.LookUnit(f)
    local leader, resting, pvp, faction, fighting
    if sample then
        leader = sample.leader == true
        resting = sample.rest == true
        fighting = sample.combat == true
        pvp = sample.pvp == true
        faction = sample.faction
    elseif u then
        -- An empty group slot has no unit, and these checks refuse a nil one.
        leader = plainFlag(UnitIsGroupLeader, u)
        resting = u == "player" and plainFlag(IsResting)
        fighting = u == "player" and UF.fighting == true
        pvp = plainFlag(UnitIsPVP, u)
        faction = pvp and select(1, plain(UnitFactionGroup, u))
    end
    -- When moved to a spot, the crown is the corner one (UF.UpdateLeader).
    showIcon(st.icons.leader, f.showLeader and leader and not f.leaderSpot
        and not (f.hideLeaderFight and UF.fighting), animate)
    -- In a fight the combat swords take the Zzz's place, as on the game's frame.
    local swords = f.showCombat and fighting == true
    showIcon(st.icons.combat, swords, animate)
    showIcon(st.icons.rest, f.showResting and resting == true and not swords, animate)
    showIcon(st.icons.pvp, f.showPvP and pvp, animate)
    if f.showPvP and pvp then
        local c = (faction and UF.PVP_COLORS[faction]) or UF.PVP_NEUTRAL
        DUI.Palette.Paint(st.icons.pvp, "SetVertexColor", c, 1)
    end
    if st.pvpTimer then
        -- The game shows no countdown with a free-for-all flag or a sample.
        st.pvpOn = (f.showPvP and pvp and not sample and u == "player"
            and not plainFlag(UnitIsPVPFreeForAll, u)) or false
        UF.UpdatePvPTimer(f)
    end
    -- Level: enemies by how hard they'd be for you, everyone else in white.
    local level
    -- An empty group slot has no unit yet, so no level.
    if sample then level = sample.level elseif u then level = UnitLevel(u) end
    local show = f.showLevel and not f.riding and type(level) ~= "nil"
    st.icons.level:SetShown(show)
    local skull = show and not isSecret(level) and level < 1
    st.skull:SetShown(skull)
    st.levelText:SetShown(show and not skull)
    if not show or skull then return end
    if isSecret(level) then
        st.shownLevel = nil
        st.levelText:SetFormattedText("%d", level)
    else
        -- A level gained: the badge and its number bump (only for the same
        -- unit, a swap passes no animate).
        if animate and type(st.shownLevel) == "number" and level > st.shownLevel then
            DUI.Motion.Bump(st.levelText, UF.LEVEL_UP_BUMP, DUI.Motion.SLOW)
            DUI.Motion.Bump(st.icons.level, UF.LEVEL_UP_BUMP, DUI.Motion.SLOW)
        end
        st.shownLevel = level
        st.levelText:SetText(level)
    end
    UF.PaintLevel(f, u, sample, level)
end

-- How hard a unit you can attack is for you, as r, g, b. Nil for yourself and
-- friends, where it means nothing. A sample has no unit, just a reaction.
function UF.LevelDanger(u, level, sample)
    if sample then
        if (sample.reaction or 5) > 4 then return nil end
        u = nil
    elseif type(u) ~= "string" or not plainFlag(UnitCanAttack, "player", u) then
        return nil
    end
    local c = DUI.LevelColor(u, level)
    if c then return Style.Lighten(c.r, c.g, c.b, UF.LEVEL_LIFT) end
end

-- The level number's color. The frame's own pick (white, the class color or
-- one color) wins; otherwise it shows how hard an enemy would be for you, and
-- you and your friends are white. Painted straight away: the status pass runs for every
-- frame and tile.
function UF.PaintLevel(f, u, sample, level)
    local fs, mode = f.status.levelText, f.levelColorMode
    if mode == "custom" and type(f.levelCustom) == "table" then
        fs:SetTextColor(f.levelCustom[1], f.levelCustom[2], f.levelCustom[3])
        return
    elseif mode == "class" then
        local r, g, b
        if sample then
            if sample.class then r, g, b = Style.ClassTextColor(sample.class) else r, g, b = UF.ReactionColor(sample.reaction) end
        elseif u then
            -- A class the game hides (battlegrounds) comes as secret numbers,
            -- which can be painted but not lightened.
            local hr, hg, hb = UF.HiddenClassColor(f)
            if type(hr) ~= "nil" then
                fs:SetTextColor(hr, hg, hb)
                return
            end
            local isPlayer = UnitIsPlayer(u)
            if isSecret(isPlayer) or isPlayer then
                -- A class that can't be read stays white, never the bars' gray.
                r, g, b = Style.ClassTextColor(classOf(u))
            else
                -- An NPC has no class: its reaction color, like its name.
                local reaction = UnitReaction(u, "player")
                if not isSecret(reaction) and reaction ~= nil then r, g, b = UF.UnitColor(u) end
            end
        end
        if type(r) == "number" and not isSecret(r) then
            fs:SetTextColor(Style.Lighten(r, g, b, UF.LEVEL_LIFT))
            return
        end
    elseif mode ~= "white" and not isSecret(level) then
        local r, g, b = UF.LevelDanger(u, level, sample)
        if r then
            fs:SetTextColor(r, g, b)
            return
        end
    end
    DUI.Palette.Paint(fs, "SetTextColor", UF.LEVEL_SELF_COLOR, 1)
end

-- The corner crown (frames without a status set, like raid tiles). animate:
-- the same unit's crown changing (a new leader, combat starting with
-- hideLeaderFight), so it eases.
function UF.UpdateLeader(f, sample, animate)
    if not f.leaderIcon then return end
    -- A frame with a status set shows its crown there, unless it sits at a
    -- spot (corner mode, or moved, see UF.IconSpot).
    local leader
    -- A tile the header just emptied has no unit, and the game refuses a nil one.
    if sample then
        leader = sample.leader == true
    elseif f.unitToken then
        leader = plainFlag(UnitIsGroupLeader, UF.LookUnit(f))
    end
    local hide = f.hideLeaderFight and UF.fighting
    if not f.leaderSpot then
        f.leaderIcon:Hide()
        -- Its crown at home also hides in combat (Show leader crown in combat).
        if f.status and f.status.icons.leader then
            showIcon(f.status.icons.leader, f.showLeader ~= false and leader and not hide, animate)
        end
        return
    end
    showIcon(f.leaderIcon, f.showLeader ~= false and leader and not hide, animate)
end

-- A ready check answer, from the check's start until READY_HOLD seconds after
-- it ends (UF.readyCheck = "running" | "finished" | nil, Units.lua). Once it's
-- over, no answer counts as not ready (the game's rule). The icon fades in,
-- bumps when the answer changes, and eases away. A sample shows instantly
-- unless animate is set (the leader drawer's practice check).
function UF.UpdateReady(f, sample, animate)
    local icon = f.readyIcon
    if not icon then return end
    local status
    if sample then
        status = sample.ready
    elseif UF.readyCheck then
        status = plain(GetReadyCheckStatus, f.unitToken)
        if status == "waiting" and UF.readyCheck == "finished" then status = "notready" end
    end
    local look = f.showReady ~= false and type(status) == "string" and UF.READY[status]
    if not look then
        if f.readyStatus and icon:IsShown() and (animate or not sample) and DUI.Motion.On() then
            f.readyStatus = nil
            -- Its own alpha as last set. GetAlpha reads as secret on a tile the
            -- range fade dims by a secret answer.
            DUI.Motion.Tween(icon, f.readyAlpha or 1, 0, DUI.Motion.NORMAL, function(a) f.readyAlpha = a; icon:SetAlpha(a) end,
                function() if not f.readyStatus then icon:Hide() end end)
        else
            f.readyStatus = nil
            icon:Hide()
        end
        return
    end
    if f.readyStatus == status and icon:IsShown() then return end
    local fresh = not icon:IsShown() or not f.readyStatus
    -- Answering ready: the tile shines once (Moments.lua).
    if status == "ready" and f.readyStatus ~= "ready" and (animate or not sample) and not UF.readyRipple then ns.Moments.Ready(f) end
    f.readyStatus = status
    icon:SetTexture(DUI.MEDIA .. look.file)
    local c = Style.INK[look.ink]
    DUI.Palette.Paint(icon, "SetVertexColor", c, 1)
    icon:Show()
    if (sample and not animate) or not DUI.Motion.On() then
        f.readyAlpha = 1
        icon:SetAlpha(1)
    elseif fresh then
        DUI.Motion.Tween(icon, 0, 1, DUI.Motion.FAST, function(a) f.readyAlpha = a; icon:SetAlpha(a) end)
    else
        f.readyAlpha = 1
        icon:SetAlpha(1)
        DUI.Motion.Bump(icon, 1.3)
    end
end

-- A summon on its way to this member: the swirl in the accent while it waits,
-- then green or red for their answer, until the client drops it. It fades in,
-- bumps when the answer comes, and eases away, like the ready check answer.
function UF.UpdateSummon(f, sample)
    local icon = f.summonIcon
    if not icon then return end
    local status
    -- A tile the header just emptied has no unit, and the game refuses a nil one.
    if sample then
        status = sample.summon
    elseif f.unitToken and C_IncomingSummon and plain(C_IncomingSummon.HasIncomingSummon, f.unitToken) then
        status = plain(C_IncomingSummon.IncomingSummonStatus, f.unitToken)
    end
    local ink = f.showSummon ~= false and type(status) == "number" and UF.SUMMON[status]
    if not ink then
        if f.summonStatus and icon:IsShown() and not sample and DUI.Motion.On() then
            f.summonStatus = nil
            -- Its own alpha as last set: a range-faded tile reads GetAlpha as secret.
            DUI.Motion.Tween(icon, f.summonAlpha or 1, 0, DUI.Motion.NORMAL, function(a) f.summonAlpha = a; icon:SetAlpha(a) end,
                function() if not f.summonStatus then icon:Hide() end end)
        else
            f.summonStatus = nil
            icon:Hide()
        end
        return
    end
    -- Painted every time, so a new accent reaches an icon already up.
    if ink == "pop" then
        local r, g, b = Style.Pop()
        icon:SetVertexColor(r, g, b, 1)
    else
        DUI.Palette.Paint(icon, "SetVertexColor", Style.INK[ink], 1)
    end
    if f.summonStatus == status and icon:IsShown() then return end
    local fresh = not icon:IsShown() or not f.summonStatus
    f.summonStatus = status
    icon:Show()
    if sample or not DUI.Motion.On() then
        f.summonAlpha = 1
        icon:SetAlpha(1)
    elseif fresh then
        DUI.Motion.Tween(icon, 0, 1, DUI.Motion.FAST, function(a) f.summonAlpha = a; icon:SetAlpha(a) end)
    else
        f.summonAlpha = 1
        icon:SetAlpha(1)
        DUI.Motion.Bump(icon, 1.3)
    end
end

-- The rez icon's state for this member: "cast" while someone is casting a rez
-- on them, then "offer" once it lands, while they're still dead. The game only
-- says a rez is being cast, so its end is read as the offer, kept until they
-- come back to life or the offer runs out. A cast stopped early reads the same,
-- and clears the same way.
local function rezState(f)
    local u = f.unitToken
    -- A tile the header just emptied has no unit, and the game refuses a nil one.
    if not u then
        f.rezCast, f.rezUntil = nil, nil
        return nil
    end
    if plain(UnitHasIncomingResurrection, u) == true then
        f.rezCast, f.rezUntil = true, nil
        return "cast"
    end
    local state = UF.UnitState(u)
    local dead = state == "dead" or state == "ghost"
    if f.rezCast then
        f.rezCast = nil
        if dead then
            local untilAt = GetTime() + UF.REZ_OFFER
            f.rezUntil = untilAt
            C_Timer.After(UF.REZ_OFFER + 0.1, function()
                if f.rezUntil == untilAt then UF.UpdateRez(f) end
            end)
        end
    end
    if f.rezUntil and (not dead or GetTime() >= f.rezUntil) then f.rezUntil = nil end
    return f.rezUntil and "offer" or nil
end

-- A rez on its way to this member: the angel fades in, in the accent while
-- it's cast, bumps to green when it lands, and eases away once they accept.
function UF.UpdateRez(f, sample)
    local icon = f.rezIcon
    if not icon then return end
    local status
    if sample then status = sample.rez else status = rezState(f) end
    local ink = f.showRez ~= false and status and UF.REZ[status]
    if not ink then
        if f.rezStatus and icon:IsShown() and not sample and DUI.Motion.On() then
            f.rezStatus = nil
            -- Its own alpha as last set: a range-faded tile reads GetAlpha as secret.
            DUI.Motion.Tween(icon, f.rezAlpha or 1, 0, DUI.Motion.NORMAL, function(a) f.rezAlpha = a; icon:SetAlpha(a) end,
                function() if not f.rezStatus then icon:Hide() end end)
        else
            f.rezStatus = nil
            icon:Hide()
        end
        return
    end
    -- Painted every time, so a new accent reaches an icon already up.
    if ink == "pop" then
        local r, g, b = Style.Pop()
        icon:SetVertexColor(r, g, b, 1)
    else
        DUI.Palette.Paint(icon, "SetVertexColor", Style.INK[ink], 1)
    end
    if f.rezStatus == status and icon:IsShown() then return end
    local fresh = not icon:IsShown() or not f.rezStatus
    f.rezStatus = status
    icon:Show()
    if sample or not DUI.Motion.On() then
        f.rezAlpha = 1
        icon:SetAlpha(1)
    elseif fresh then
        DUI.Motion.Tween(icon, 0, 1, DUI.Motion.FAST, function(a) f.rezAlpha = a; icon:SetAlpha(a) end)
    else
        f.rezAlpha = 1
        icon:SetAlpha(1)
        DUI.Motion.Bump(icon, 1.3)
    end
end

-- Tank, healer or damage, from the role the member picked. Unknown or "NONE"
-- shows nothing. Uses f.roleIcon (tiles) or f.status.icons.role (party frames),
-- whichever this frame has.
function UF.UpdateRole(f, sample)
    local icon
    local home = f.status and f.status.icons.role
    if home and not f.roleSpot then
        icon = home
        if f.roleIcon then f.roleIcon:Hide() end
    else
        icon = f.roleIcon or home
        if home and icon ~= home then home:Hide() end
    end
    if not icon then return end
    local role
    if sample then
        role = sample.role
    else
        role = plain(UnitGroupRolesAssigned, UF.LookUnit(f))
    end
    local hidden = (f.roleHideDamage and role == "DAMAGER") or (f.roleHideFight and UF.fighting)
    local c = f.showRole ~= false and not hidden and type(role) == "string" and UF.ROLE_COORDS[role]
    if c then icon:SetTexCoord(c[1], c[2], c[3], c[4]) end
    icon:SetShown(c and true or false)
end

-- Your own frame goes red while you're in combat, the way a target's does
-- while it's on you. It follows the fight's start and end events, like the
-- game's own player frame: the unit's combat flag can lag them, still off as
-- the fight starts and still on after it ends.
function UF.UpdateCombat(f)
    if not f.spec.combat or f.test then return end
    UF.ApplyThreat(f, UF.fighting and "aggro" or nil)
end

-- Dead, ghost or offline, or nil. Each flag may be secret, and a secret one
-- can't be tested, so the frame then just shows the unit as it is.
local function flag(fn, u)
    if type(fn) ~= "function" then return false end
    local v = fn(u)
    if isSecret(v) then return false end
    return v == true
end

UF.STATE_TEXT = { offline = DUI.L["OFFLINE"], ghost = DUI.L["GHOST"], dead = DUI.L["DEAD"] }

-- The word a health text shows for this state, or nil when the frame's Show DEAD is off.
function UF.StateWord(f, state)
    if state == "dead" and f.showDead == false then return nil end
    return UF.STATE_TEXT[state]
end

-- Also returns whether the unit has no life to show: a ghost, or dead and
-- not a hunter feigning it, offline or not.
function UF.UnitState(u)
    local ghost, dead = flag(UnitIsGhost, u), flag(UnitIsDead, u)
    local lifeless = ghost or (dead and not flag(UnitIsFeignDeath, u))
    local isPlayer = UnitIsPlayer(u)
    local player = not isSecret(isPlayer) and isPlayer == true
    -- Only players go offline. The call means nothing for NPCs.
    if player then
        local on = UnitIsConnected(u)
        if not isSecret(on) and on == false then return "offline", lifeless end
    end
    if ghost then return "ghost", lifeless end
    if dead then return "dead", lifeless end
    return nil, false
end

-- The health a bar shows. The game reports health for a ghost, and a bar
-- part full on someone dead reads as alive, so a lifeless unit's bar is
-- empty.
function UF.ShownHealth(u, lifeless)
    if type(lifeless) == "nil" then lifeless = select(2, UF.UnitState(u)) end
    if lifeless then return 0 end
    return UnitHealth(u)
end

-- Ghost bar (Look > Ghost bar): when a health or power bar drops, the part
-- just lost stays behind the fill for a moment, then drains or fades away.
-- A helper bar of the same shape, never seen, keeps the old value: the
-- game's values go straight into its SetValue, so a secret one is never read.
-- The ghost is two textures under the fill (BORDER) over the helper's fill,
-- in the bar's own colors with a white lift over them. Only the part past
-- the fill shows, so a rise shows nothing. Built the first time it's on.
--
-- Only the game's value events start a wait (UF.GhostHit); polls and other
-- updates only move where it ends (UF.GhostTrack). The wait is a game timer
-- and the drain is the client's own glide, so no Lua runs per frame except
-- for a fade's few steps.
local Motion = DUI.Motion

UF.GHOST_ALPHA = 0.35 -- the ghost's opacity, so the bar's empty part still shows through
UF.GHOST_LIFT = 0.3   -- the white lift's share of it
UF.GHOST_FADE = Motion.SLOW
UF.GHOST_DEMO = { every = 2.5, hit = 0.2 } -- a sample's made-up hit: how often, and how much of the bar
local GHOST_HELPER = "Interface\\Buttons\\WHITE8X8"

-- power: a power bar, which "Power" and "Health and power" cover.
function UF.GhostOn(power)
    local w = UF.colors and UF.colors.ghost
    return w == "both" or w == (power and "power" or "health")
end

local function ghostDelay()
    local d = UF.colors and UF.colors.ghostDelay
    return type(d) == "number" and d or 0
end

-- The ghost's masks: the helper's angled end, then the fill's own (its
-- clipped ends) but not the fill's angled end, which sits where the ghost
-- starts. A texture takes three at most.
local ghostMasks = {}
local function maskGhost(st, tex)
    local fill = st.bar:GetStatusBarTexture()
    local edge = Style.GetFillMask(st.bar)
    for m in pairs(ghostMasks) do ghostMasks[m] = nil end
    local n = 0
    for _, from in ipairs({ st.helper:GetStatusBarTexture(), fill }) do
        for i = 1, from:GetNumMaskTextures() do
            local m = from:GetMaskTexture(i)
            if m and m ~= edge and not ghostMasks[m] and n < 3 then
                ghostMasks[m] = true
                n = n + 1
            end
        end
    end
    for i = tex:GetNumMaskTextures(), 1, -1 do
        local m = tex:GetMaskTexture(i)
        if m and not ghostMasks[m] then tex:RemoveMaskTexture(m) elseif m then ghostMasks[m] = false end
    end
    for m, add in pairs(ghostMasks) do
        if add then tex:AddMaskTexture(m) end
    end
end

-- The helper lies the bar's way, with the bar's angled end: once built, and
-- after each layout of its frame (UF.Layout, the personal display's).
local function layGhost(st)
    local bar, h = st.bar, st.helper
    h:SetOrientation(bar:GetOrientation())
    h:SetReverseFill(bar:GetReverseFill() == true)
    Style.AngleFill(h, Style.GetFillAngle(bar))
    maskGhost(st, st.tex)
    maskGhost(st, st.lift)
end

function UF.LayGhost(bar)
    local st = bar.ghost
    if st and st.on then layGhost(st) end
end

-- The bar's colors as last painted: the color its painter gave the ghost
-- (st.r, g, b), the sweep's middle, the fill's pair, or a color the client
-- keeps secret, passed straight back. k: how far a fade has left it (1 when
-- unfaded). The alpha rides in the color, since the client drops SetAlpha on
-- a texture wearing a gradient.
local function paintGhost(st, k)
    local bar, t = st.bar, st.tex
    local a = UF.GHOST_ALPHA * (k or 1)
    st.lift:SetVertexColor(1, 1, 1, a * UF.GHOST_LIFT)
    local _, sweep = Style.BarGrainOf(bar)
    local lo, hi = Style.FillColors(bar:GetStatusBarTexture())
    if type(st.r) ~= "nil" then
        t:SetVertexColor(st.r, st.g, st.b, a)
    elseif sweep then
        local r, g, b = Style.FlatSweep()
        t:SetVertexColor(r, g, b, a)
    elseif lo and lo[1] == hi[1] and lo[2] == hi[2] and lo[3] == hi[3] then
        t:SetVertexColor(lo[1], lo[2], lo[3], a)
    elseif lo then
        local o = DUI.Gradients and DUI.Gradients.Orientation() or "HORIZONTAL"
        Style.Gradient(t, o, lo[1], lo[2], lo[3], a, hi[1], hi[2], hi[3], a)
    else
        local r, g, b = bar:GetStatusBarColor()
        t:SetVertexColor(r, g, b, a)
    end
end

-- After a paint of the bar (UF.PaintHealth, UF.PaintPower). A fading ghost
-- takes the new colors at its next fade step; a clear one at its next hit.
function UF.PaintGhost(bar)
    local st = bar.ghost
    if st and st.on and not (st.fading or st.clear) then paintGhost(st) end
end

-- Hidden until the next hit. The helper's new value draws a frame late, so a
-- ghost lit again now would flash at its old size.
local function clearGhost(st)
    st.fading, st.clear = nil, true
    st.tex:Hide()
    st.lift:Hide()
end

-- One game timer per ghost at a time. st.due is when the wait ends: a later
-- due only moves it, and the timer, once it fires, waits out what's left.
-- st.gen drops a timer that was stopped.
local function wake(st)
    local gen = st.gen
    C_Timer.After(math.max(0, st.due - GetTime()), function()
        if st.gen ~= gen or not st.due then return end
        if st.due > GetTime() then return wake(st) end
        st.due = nil
        st.onDue(st)
    end)
end

local function waitGhost(st, delay, fn)
    st.onDue = fn
    local waiting = type(st.due) == "number"
    st.due = GetTime() + delay
    if not waiting then wake(st) end
end

local function stopGhost(st)
    st.gen, st.due, st.holding = (st.gen or 0) + 1, nil, nil
    if st.fading then
        Motion.Tween(st, 0, 0, 0)
        clearGhost(st)
    end
end

local holdGhost

-- A sample's next made-up hit, while it's on screen.
local function demoLater(st)
    if not (st.demo and Motion.On()) then return end
    waitGhost(st, UF.GHOST_DEMO.every, function()
        if not (st.demo and st.on and st.helper:IsVisible()) then return end
        local max = st.demoMax
        st.helper:SetValue(math.min(max, st.to + max * UF.GHOST_DEMO.hit))
        holdGhost(st)
    end)
end

-- The wait is over: the helper glides down to the bar's value (the client's
-- glide), or the ghost fades and the helper then takes the value, clear.
local function drainGhost(st)
    st.holding = nil
    if UF.colors and UF.colors.ghostDrain == "fade" then
        st.fading = true
        Motion.Tween(st, 1, 0, UF.GHOST_FADE, function(k) paintGhost(st, k) end, function()
            clearGhost(st)
            st.helper:SetValue(st.to)
            demoLater(st)
        end)
        return
    end
    Style.GlideBar(st.helper, st.to)
    demoLater(st)
end

function holdGhost(st)
    st.holding, st.fading, st.clear = true, nil, nil
    st.tex:Show()
    st.lift:Show()
    paintGhost(st)
    waitGhost(st, ghostDelay(), drainGhost)
end

local function buildGhost(bar)
    local h = CreateFrame("StatusBar", nil, bar)
    h:SetAllPoints(bar)
    h:SetAlpha(0)
    h:SetStatusBarTexture(GHOST_HELPER)
    h:SetMinMaxValues(0, 1)
    h:SetValue(0)
    local st = { bar = bar, helper = h }
    for i, key in ipairs({ "tex", "lift" }) do
        local t = bar:CreateTexture(nil, "BORDER", nil, i - 1)
        Style.TrackBar(t, "fill", Style.BarSlot(bar))
        t:SetAllPoints(h:GetStatusBarTexture())
        st[key] = t
    end
    st.lift:SetBlendMode("ADD")
    h:SetScript("OnShow", function() if st.demo and not st.due then demoLater(st) end end)
    bar.ghost = st
    return st
end

-- The bar's range, set wherever the bar's is. The first time the option is
-- on it builds the ghost; once it's off it puts it away.
function UF.GhostRange(bar, max, power)
    local st = bar.ghost
    if not UF.GhostOn(power) then
        if st and st.on then
            stopGhost(st)
            st.on, st.demo = false, nil
            st.tex:Hide()
            st.lift:Hide()
        end
        return
    end
    st = st or buildGhost(bar)
    if not st.on then
        st.on, st.fresh, st.clear = true, true, nil
        st.tex:Show()
        st.lift:Show()
        layGhost(st)
        paintGhost(st)
    end
    st.helper:SetMinMaxValues(0, max)
end

-- The helper takes the fill's value with no ghost: a new unit, a sample, a
-- fill growing in. glide: the fill glides there, so the helper does too.
function UF.GhostFollow(bar, v, glide)
    local st = bar.ghost
    if not (st and st.on) then return end
    st.to, st.fresh, st.demo = v, nil, nil
    stopGhost(st)
    if glide then Style.GlideBar(st.helper, v) else st.helper:SetValue(v) end
end

-- A plain rise needs no ghost: the helper already lies under the fill.
local function rose(st, v)
    local was = st.to
    return type(v) == "number" and type(was) == "number" and not isSecret(v) and not isSecret(was) and v >= was
end

-- A game event moved the bar to v (maybe secret). The helper keeps the old
-- value until the wait is over, so a drop shows the part just lost; a heal
-- can't be told apart while secret, but it hides behind the fill. A hit
-- while it waits only moves where it ends, so the ghost drains one wait
-- after the hit that started it, even under steady hits and heals.
function UF.GhostHit(bar, v)
    local st = bar.ghost
    if not (st and st.on) then return end
    if st.fresh or not Motion.On() then return UF.GhostFollow(bar, v) end
    if rose(st, v) then return UF.GhostTrack(bar, v) end
    st.to = v
    if not (st.holding or st.fading) then holdGhost(st) end
end

-- Any other update of the bar (a poll, a max change): it starts no wait. A
-- ghost waiting or fading ends at v; otherwise the helper is there already.
function UF.GhostTrack(bar, v)
    local st = bar.ghost
    if not (st and st.on) then return end
    st.to = v
    if not (st.holding or st.fading or st.demo) then st.helper:SetValue(v) end
end

-- A power bar's type. A new one (a druid form) is a different bar, so the
-- helper takes its value at once.
function UF.GhostToken(bar, token, v)
    local st = bar.ghost
    if not (st and st.on) or isSecret(token) then return end
    if type(st.token) ~= "nil" and st.token ~= token then UF.GhostFollow(bar, v) end
    st.token = token
end

-- A test mode or options sample: plain numbers of ours. A sample never
-- changes, so it shows a made-up hit every few seconds.
function UF.GhostSample(bar, max, v, power)
    UF.GhostRange(bar, max, power)
    local st = bar.ghost
    if not (st and st.on) then return end
    if st.demo and st.to == v and st.demoMax == max then return end
    UF.GhostFollow(bar, v)
    st.demo, st.demoMax = true, max
    demoLater(st)
end

-- hit: UNIT_HEALTH, the only update that starts a ghost's wait.
function UF.UpdateHealth(f, instant, hit)
    local u = f.unitToken
    -- A new unit (a swap): the previous one's death fade must not carry over.
    if instant and f.moments then ns.Moments.Still(f) end
    local max = ns.TileInfo.Range(f, UnitHealthMax(u))
    Style.SetBarRange(f.health, 0, max)
    UF.GhostRange(f.health, max)
    local state, lifeless = UF.UnitState(u)
    local hp = UF.ShownHealth(u, lifeless)
    -- Arriving (Arrive.lua): the fill keeps growing whatever comes in.
    if f.arriving and GetTime() < f.arriving then
        Style.GlideBar(f.health, hp)
        UF.GhostFollow(f.health, hp, true)
    else
        Style.SetBarValue(f.health, hp, instant)
        if instant then
            UF.GhostFollow(f.health, hp)
        elseif hit then
            UF.GhostHit(f.health, hp)
        else
            UF.GhostTrack(f.health, hp)
        end
    end
    UF.ApplyGradient(f)
    -- A change of state recolors the bar (gray while dead or away).
    if instant then UF.UpdatePrediction(f, max) else UF.PredictSoon(f, max) end
    if f.dotVeil then UF.UpdateDots(f) end
    -- Your target, your focus or a boss dying before your eyes (not a swap to a corpse).
    local died = state == "dead" and not f.state and not instant and (u == "target" or u == "focus" or f.spec.breath)
    if state ~= f.state then
        f.state = state
        UF.UpdateIdentity(f)
        -- Back on their feet: the rez offer is over.
        if f.rezIcon then UF.UpdateRez(f) end
    end
    ns.Texts.Update(f, "health")
    -- DEAD fades in with the breath. With motion off (no breath) it just shows.
    local fading = died and ns.Moments.Breath(f)
    if not f.percentText:IsShown() then return end
    if state then
        if not fading and not ns.Moments.Breathing(f) then f.percentText:SetAlpha(1) end
        f.percentText:SetText(UF.StateWord(f, state) or "")
    else
        -- The client does the formatting (4.1K, 62), so a secret value is fine.
        UF.WriteHealth(f.percentText, f.healthFormat, u, f.percentSign, f.hideFullHealth)
    end
end

-- H: the height the angle is measured over (the frame's, or the free power
-- bar's in PowerBar.lua, with free set).
-- endPad (optional): how far in from either end the power text sits (Ribbon's
-- line, far down the frame's angle).
function UF.LayoutPowerExtras(f, cfg, text, side, cut, H, free, endPad)
    if not f.power then return end
    H = H or f:GetHeight()
    local ph = f.power:GetHeight()
    -- Things riding on the bar are parented to the frame, so they don't leave with it.
    local on = UF.ShowsPower(cfg)
    -- Power text: inside the power bar, clear of its angled end.
    local inner = f.spec.slant == "left" and "LEFT" or "RIGHT"
    local pad = endPad or ((side and cut * (ph + Pixel.Px(f, 2)) / H or 0) + 4)
    -- Under the big health number, it lines up with it.
    if not free and cfg.bigNumber == true and cfg.showPercent == true and (cfg.healthTextPos or "inner") == "inner" then
        pad = (cut or 0) + UF.BIG_NUMBER_INSET
    end
    local pos = cfg.powerTextPos or "inner"
    local nx, ny = cfg.powerTextX, cfg.powerTextY
    f.powerText:ClearAllPoints()
    if pos == "center" then
        UF.PlaceText(f.powerText, "CENTER", f.power, "CENTER", 0, Pixel.Px(f, 1), nx, ny)
        f.powerText:SetJustifyH("CENTER")
    elseif pos == "outer" then
        local outer = inner == "LEFT" and "RIGHT" or "LEFT"
        -- An angled outer end (the frame's own, set on its own) keeps the text clear of it.
        local ocut = (not free and (f.outerCut or 0) > 0) and f.outerCut or (side and cut or 0)
        local opad = endPad and 4 or (ocut * (ph + Pixel.Px(f, 2)) / H + 4)
        UF.PlaceText(f.powerText, outer, f.power, outer, (outer == "LEFT" and 1 or -1) * opad, Pixel.Px(f, 1), nx, ny)
        f.powerText:SetJustifyH(outer)
    else
        UF.PlaceText(f.powerText, inner, f.power, inner, (inner == "LEFT" and 1 or -1) * pad, Pixel.Px(f, 1), nx, ny)
        f.powerText:SetJustifyH(inner)
    end
    local psize = text.power
    if type(psize) ~= "number" or psize <= 0 then
        psize = math.min(text.percent, math.floor(cfg.powerHeight * 0.85 + 0.5))
    end
    Style.SetTextSize(f.powerText, psize)
    f.powerText:SetShown(on and cfg.showPowerText == true)
    if f.altMana then
        UF.LayoutAltMana(f.altMana, f.power, cfg.powerHeight)
        f.druidMana = on and cfg.druidMana ~= false
    end
    if f.cost then
        UF.LayoutCost(f, cfg)
        if not on then
            f.costPreview = false
            f.cost:Hide()
        end
    end
end

-- The spell cost shade over f.power (the player frame's and the personal
-- display's). cfg is the frame's costPreview, costColor and costAlpha.
function UF.LayoutCost(f, cfg)
    local lead = f.growLeft == true and "LEFT" or "RIGHT"
    local fill = f.power:GetStatusBarTexture()
    f.cost:ClearAllPoints()
    -- Lead edge on the fill's lead edge, growing back over the fill.
    f.cost:SetPoint("TOP" .. lead, fill, "TOP" .. lead, 0, 0)
    f.cost:SetPoint("BOTTOM" .. lead, fill, "BOTTOM" .. lead, 0, 0)
    f.cost:SetWidth(f.power:GetWidth())
    f.cost:SetReverseFill(f.growLeft ~= true)
    -- The band's lead end copies the fill's own moving edge (laid out just
    -- before this), under included.
    local dir, c, under = Style.GetFillAngle(f.power)
    Style.AngleFill(f.cost, dir, c, under)
    UF.LayoutCostWedge(f, lead, dir, c, under)
    local color = cfg.costColor or { 0, 0, 0 }
    local a = cfg.costAlpha or 0.45
    f.cost:SetStatusBarColor(color[1], color[2], color[3], a)
    f.cost.wedge:SetVertexColor(color[1], color[2], color[3], a)
    f.costPreview = cfg.costPreview ~= false
    if not f.costPreview then f.cost:Hide() end
    ns.PowerBar.PlaceRegen(f)
end

-- The cost shade's back end, leaning with its lead end. A band with two
-- parallel angled ends spans its width plus the cut, so the back end is a
-- wedge a cut wide behind the band, as the DoT veil's (Dots.LayoutVeil). Cut
-- off the band itself, the shade lost a whole cut of its width.
function UF.LayoutCostWedge(f, lead, side, cut, under)
    local back = lead == "LEFT" and "RIGHT" or "LEFT"
    local tex, w = f.cost:GetStatusBarTexture(), f.cost.wedge
    local edge = Style.GetFillMask(f.cost)
    if not (edge and edge.added) then edge = nil end
    if w.edge ~= edge then
        if w.edge then w:RemoveMaskTexture(w.edge) end
        -- With a cost smaller than the cut, the wedge reaches past the fill's
        -- leaning edge: the edge cuts it back.
        if edge then w:AddMaskTexture(edge) end
        w.edge = edge
    end
    w:ClearAllPoints()
    if not edge then w:Hide(); return end
    w:SetTexture(tex:GetTexture())
    w:SetPoint("TOP" .. lead, tex, "TOP" .. back, 0, 0)
    w:SetPoint("BOTTOM" .. lead, tex, "BOTTOM" .. back, 0, 0)
    w:SetWidth(cut)
    w.mask:SetTexture(Style.SlantImage(true, side, under, cut, f.power), "CLAMP", "CLAMP")
    w.mask:ClearAllPoints()
    w.mask:SetPoint("TOP" .. back, w, "TOP" .. back, 0, 0)
    w.mask:SetPoint("BOTTOM" .. back, w, "BOTTOM" .. back, 0, 0)
    w.mask:SetWidth(4 * cut)
    w:Show()
end

local MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0

function UF.UpdatePower(f, instant)
    ns.Texts.Update(f, "power")   -- a power text shows even with the bar off
    -- Power bar off (common on raid tiles): nothing to show, and every power
    -- event for every tile is skipped. The druid mana strip still needs it.
    if not f.power or (not f.power:IsShown() and not f.altMana) then return end
    local u = f.unitToken
    local max = UnitPowerMax(u)
    f.power:SetMinMaxValues(0, max)
    UF.GhostRange(f.power, max, true)
    local v = UnitPower(u)
    UF.FeedPower(f, v, instant, "track")
    local _, token = UnitPowerType(u)
    UF.GhostToken(f.power, token, v)
    UF.PaintPower(f.power, token, u, f)
    DUI.BarFx.SetPower(f.power, token, f.fxWhere, u, UF.FxCfg(f, "power"))
    if f.powerText:IsShown() then UF.WritePower(f.powerText, f.powerFormat, u, f.hideFullPower, f.powerPercentSign) end
    if f.altMana then
        -- The druid form bars' mana bar takes its place while it shows.
        UF.UpdateAltMana(f.altMana, f.druidMana and not f.riding and not (ns.DruidBars and ns.DruidBars.ShowsMana()), token, instant)
    end
end

-- Druid forms hide your mana, so a thin strip of it rides along the bottom of
-- the power bar while they do: the player frame's, its free power bar's and
-- the personal display's. holder owns the clip (an angled shell), power is
-- the bar it sits on.
function UF.CreateAltMana(holder, power, texture, clip, reverse)
    local bar = Style.Bar(holder, nil, texture)
    bar:SetFrameLevel(power:GetFrameLevel() + 1)
    if clip then
        Style.Clip(holder, bar:GetStatusBarTexture(), "inner")
        Style.Clip(holder, Style.BarBack(bar), "inner")
    end
    bar:SetReverseFill(reverse and true or false)
    bar:Hide()
    return bar
end

-- Along the bottom of the power bar, a third of its height, its moving edge
-- copying the power fill's (which must be laid out first), flip included.
function UF.LayoutAltMana(bar, power, powerHeight)
    local h = math.max(2, Pixel.Snap(bar, (tonumber(powerHeight) or 0) * 0.3))
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", power, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", power, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(h)
    local edge, pc, pu = Style.GetFillAngle(power)
    local pH = power:GetHeight()
    Style.AngleFill(bar, edge, (edge and pH > 0) and pc * h / pH or 0, pu)
    Style.SetBarColor(bar, Style.PowerColor("MANA"))
end

-- Shown only while on, your power isn't mana (a form) and you're a druid.
-- token is the player's power token, which may be secret.
function UF.UpdateAltMana(bar, on, token, instant)
    local shown = on and not isSecret(token) and token ~= "MANA" and token ~= nil
    if shown then
        local _, class = UnitClass("player")
        shown = class == "DRUID"
    end
    bar:SetShown(shown and true or false)
    if shown then
        bar:SetMinMaxValues(0, UnitPowerMax("player", MANA))
        Style.SetBarValue(bar, UnitPower("player", MANA), instant)
    end
    return shown and true or false
end

-- The strip's value alone, on a plain power change.
function UF.FeedAltMana(bar)
    if bar:IsShown() then Style.SetBarValue(bar, UnitPower("player", MANA)) end
end

-- A plain power change (UNIT_POWER_FREQUENT, every tile, hundreds per second in
-- a raid fight): only the value and its text update. The max, color and druid
-- strip visibility change with UNIT_MAXPOWER/UNIT_DISPLAYPOWER
-- (UF.UpdatePower), and a new unit runs UpdateAll.
function UF.UpdatePowerValue(f)
    ns.Texts.Update(f, "power")
    if not f.power or (not f.power:IsShown() and not f.altMana) then return end
    local u = f.unitToken
    UF.FeedPower(f, UnitPower(u), nil, "hit")
    if f.powerText:IsShown() then UF.WritePower(f.powerText, f.powerFormat, u, f.hideFullPower, f.powerPercentSign) end
    if f.altMana then UF.FeedAltMana(f.altMana) end
end

-- The part of the power a cast in progress, or a queued next-swing attack, will
-- spend: a shade over the end of the fill, from the spell's cost (see
-- UF.UpdateCost).
function UF.CreateCost(f, spec)
    f.costHolder, f.cost = UF.CostBar(f, f.power, spec.slant and f or nil)
    local h = CreateFrame("Frame", nil, f)
    for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED" }) do
        DUI.SafeCall(h.RegisterUnitEvent, h, e, "player")
    end
    DUI.SafeCall(h.RegisterEvent, h, "ACTIONBAR_UPDATE_STATE")
    h:SetScript("OnEvent", function(_, event, _, castGUID, spellID)
        if f.test then return end
        if event == "UNIT_SPELLCAST_START" then
            f.costCast, f.costGUID = spellID, castGUID
        elseif event ~= "ACTIONBAR_UPDATE_STATE" then
            -- Only this cast's own end clears it. A hunter's Auto Shot lands
            -- and a key pressed mid-cast fails while Aimed Shot runs on.
            local mine = isSecret(castGUID) or isSecret(f.costGUID) or type(f.costGUID) == "nil"
                or castGUID == f.costGUID
            if mine then f.costCast, f.costGUID = nil, nil end
        end
        -- Turned off, so don't ask the client (this fires often).
        if not f.costPreview then f.cost:Hide(); return end
        UF.UpdateCost(f, f.costCast or UF.QueuedSwingSpell())
    end)
    f.costEvents = h
end

-- The shade itself over power bar bar, owned by owner. A holder clips it so a
-- cost above your current power can't poke out. clip is the shell whose angle
-- it takes, if any. Returns holder, shade.
function UF.CostBar(owner, bar, clip)
    local holder = CreateFrame("Frame", nil, owner)
    holder:SetAllPoints(bar)
    holder:SetFrameLevel(bar:GetFrameLevel() + 1)
    if holder.SetClipsChildren then holder:SetClipsChildren(true) end
    local cost = Style.Bar(holder, "seamless", Style.BarSlot(bar))   -- the power bar's texture
    Style.BarBack(cost):Hide()
    cost:SetMinMaxValues(0, 1)
    cost:SetValue(0)
    cost:Hide()
    if clip then Style.Clip(clip, cost:GetStatusBarTexture(), "inner") end
    -- The band's angled back end: a wedge laid behind it (UF.LayoutCost).
    local w = cost:CreateTexture(nil, "ARTWORK")
    w.mask = cost:CreateMaskTexture()
    w:AddMaskTexture(w.mask)
    w:Hide()
    if clip then Style.Clip(clip, w, "inner") end
    cost.wedge = w
    return holder, cost
end

-- The cost of spellID in the bar's power type, or nil. The amount may be
-- secret, so it's only ever passed to SetValue.
function UF.SpellCost(spellID, powerType)
    local api = C_Spell and C_Spell.GetSpellPowerCost
    if type(api) ~= "function" or type(spellID) == "nil" then return nil end
    local costs = api(spellID)
    if type(costs) ~= "table" then return nil end
    for _, c in ipairs(costs) do
        if type(c) == "table" and not isSecret(c.type) and c.type == powerType then
            local aura, has = c.requiredAuraID, c.hasRequiredAura
            local needsAura = not isSecret(aura) and type(aura) == "number" and aura ~= 0
            if not (needsAura and not isSecret(has) and has ~= true) then return c.cost end
        end
    end
    return nil
end

-- The next-swing attack queued now (Heroic Strike, Cleave, Maul) as a spell ID,
-- or nil. The swing timer's single check (Swing.lua ST.Queued).
function UF.QueuedSwingSpell()
    local queued = ns.Swing and ns.Swing.Queued
    if type(queued) ~= "function" then return nil end
    return (queued())
end

function UF.UpdateCost(f, spellID)
    if not f.cost then return end
    -- A vehicle's power isn't what your spells cost.
    if not f.costPreview or f.riding then f.cost:Hide(); return end
    local cost = UF.SpellCost(spellID, (UnitPowerType("player")))
    if type(cost) == "nil" then f.cost:Hide(); return end
    f.cost:SetMinMaxValues(0, UnitPowerMax("player"))
    f.cost:SetValue(cost)
    f.cost:Show()
end

-- What a tile's look depends on from its flags: a number to compare, or nil
-- when an answer is secret (then it always repaints). Same as Plate.FlagSig.
function UF.FlagSig(u)
    local tapped, react = UnitIsTapDenied(u), UnitReaction(u, "player")
    if isSecret(tapped) or isSecret(react) then return nil end
    return (tapped == true and 100 or 0) + (type(react) == "number" and react or 0)
end

function UF.UpdateIdentity(f)
    local u = f.unitToken
    if f.health then DUI.BarFx.SetUnit(f.health, u) end
    if f.spec and f.spec.group then f.flagSig = UF.FlagSig(u) end
    identityUnit, identityToken = type(u) == "string" and u or nil, nil
    local r, g, b = UF.UnitColor(UF.LookUnit(f))
    -- A party pet in its owner's class color (PartyPets.lua).
    if f.ownerClass then r, g, b = Style.ClassColor(f.ownerClass) end
    if f.state then r, g, b = UF.StateColor(f.state) end
    UF.PaintHealth(f, r, g, b)
    UF.ApplyHiddenClass(f)
    UF.PaintUnitGlow(f)
    UF.PaintRing(f)   -- a tapped or changed reaction changes its pair
    UF.PaintName(f, r, g, b)
    -- A group button reads its group's switch (your own button included).
    local element = f.spec and (f.spec.group or f.spec.names) or nil
    UF.ApplyCrest(f, UnitClassification(UF.LookUnit(f)))
    local name = UF.WriteName(f, DUI.UnitName(u, element))
    if f.nameCapped ~= f.nameSecret and not f.tab and f.tileName then
        -- A small frame's name (target of target, pet, tiles) placed at a spot.
        f.nameCapped = f.nameSecret
        UF.PlaceTileName(f)
    end
    ns.Texts.Update(f, "identity")
    identityUnit, identityToken = nil, nil
    UF.Painted(f)
end

-- UNIT_FLAGS and UNIT_FACTION fire for many things that don't affect a tile
-- (combat starting, sitting), for all 40, so a tile only repaints when tapped
-- or its reaction changed. Other frames always repaint (a mob being tagged).
function UF.FlagsChanged(f)
    if f.spec and f.spec.group then
        if f.phaseOn then ns.TileInfo.UpdatePhase(f) end   -- war mode is a flag
        local sig = UF.FlagSig(f.unitToken)
        if type(sig) == "number" and sig == f.flagSig then return end
    end
    UF.UpdateIdentity(f)
    -- An NPC that turns hostile (or friendly) swaps its NPC icon. Only an NPC
    -- wearing icons redraws: a model reset on every combat flag would flicker.
    if UF.NpcLook(f, f.unitToken) == "icons" then UF.UpdatePortrait(f) end
end

-- A player outside the group whose class the client hides (enemies in a
-- battleground): its secret class id, else nil (also for samples and dead or
-- offline units).
local function hiddenClassID(f)
    local look = UF.LookUnit(f)
    if f.state or f.test or classOf(look) then return nil end
    return DUI.Gradients.HiddenClassID(look)
end

-- That player's class color as secret numbers, for text. Otherwise nil.
function UF.HiddenClassColor(f)
    if type(hiddenClassID(f)) == "nil" then return nil end
    return DUI.Gradients.HiddenClassColor(f.unitToken)
end

-- Its health bar: the class layers over the fill (DUI.Gradients, hidden
-- classes) in the class color modes, created the first time a frame needs them.
function UF.ApplyHiddenClass(f)
    local mode = UF.HealthMode(f)
    local id    -- no "and/or" here, that would truth-test the secret
    -- A plugin's fill takes no class layers over it.
    if (mode == "class" or mode == "classGradient") and not UF.Owned(f, "healthFill") then id = hiddenClassID(f) end
    if type(id) == "nil" then
        if f.classLayers then DUI.Gradients.PaintClassLayers(f.classLayers, nil, nil) end
        return
    end
    if not f.classLayers then
        f.classLayers = DUI.Gradients.ClassLayers(f.health, f.spec.slant and function(tex) Style.Clip(f, tex, "inner") end)
    end
    local flip = UF.MirrorGradient(f) and DUI.Gradients.Orientation() == "HORIZONTAL"
    DUI.Gradients.PaintClassLayers(f.classLayers, id, mode, flip)
end

-- c is a classification, possibly secret (then no crest).
function UF.ApplyCrest(f, c)
    if f.crest then
        local kind = not isSecret(c) and UF.CREST[c]
        f.crestShown = (kind and f.showClassification) and true or false
        if f.crestShown then
            local col = UF.CREST_COLORS[kind]
            DUI.Palette.Paint(f.crest.ring, "SetVertexColor", col, 1)
            DUI.Palette.Paint(f.crest.emblem, "SetVertexColor", col, 1)
            DUI.Palette.Paint(f.crest.glow, "SetVertexColor", col, 0.8)
            DUI.Palette.Paint(f.tabEdge, "SetVertexColor", col, 1)
        end
        -- With a portrait a dragon wraps the ring and the badge stays away. With
        -- the dragon switched off the badge shows there too.
        local p = f.portrait
        local ringed = ((p and p:IsShown()) or f.portraitAway) and true or false
        local onRing = (f.crestShown and ringed and f.eliteDragon) and true or false
        if p then
            p.elite:SetShown(onRing)
            p.eliteColor = onRing and UF.ELITE_RING_COLORS[kind] or nil
            if not onRing then p.eye:Hide(); p.eyeCore:Hide() end
            UF.PaintElite(f)
        end
        local tabShown = f.tab:IsShown() or f.backdropOn == true
        -- A preview without its portrait on its own leaves that portrait's crest off.
        f.crest:SetShown(f.crestShown and not onRing and not (f.portraitAway and f.crestOnRing))
        -- With no ring and no tab the frame's own border takes the badge's color
        -- too, until aggro paints it.
        local edge = (f.crestShown and f.eliteOutline and not ringed and not tabShown) and UF.CREST_COLORS[kind] or nil
        if edge ~= f.eliteEdge then
            f.eliteEdge = edge
            if f.threatShell and not f.threatOn then UF.PaintEliteEdge(f, f.threatShell) end
        end
        if f.status then
            local m = f.crestShown and UF.ELITE_RING_COLORS[kind] or UF.LEVEL_RING
            f.levelRing = m
            if not f.levelTagged then UF.PaintLevelBadge(f, m) end
        end
        -- The tab's lit top edge. A name row has no shell to edge.
        f.tabEdge:SetShown(f.crestShown and not f.nameRow)
    end
end

-- A newly placed raid marker fades in FAST (it's for the fight). Its index is
-- always secret (SecretReturns), so only "none to one" can be detected, and a
-- marker replacing another swaps in place. Only from RAID_TARGET_UPDATE
-- (arrive). A unit swap snaps.
function UF.MarkerIn(tex)
    local M = DUI.Motion
    M.Tween(tex, 0, 1, M.FAST, function(a) tex:SetAlpha(a) end)
end

function UF.UpdateMarker(f, arrive)
    if not f.marker then return end
    -- A raid tile can be waiting for its unit.
    if type(f.unitToken) ~= "string" then f.marker:Hide() return end
    local i = GetRaidTargetIndex(UF.LookUnit(f))
    local shown = false
    if f.showMarker then
        if isSecret(i) then
            -- A secret can't be tested. Picking the cell fails if there's no marker.
            shown = pcall(f.marker.SetSpriteSheetCell, f.marker, i, UF.MARKER_ROWS, UF.MARKER_COLS)
        elseif type(i) == "number" then
            f.marker:SetSpriteSheetCell(i, UF.MARKER_ROWS, UF.MARKER_COLS)
            shown = true
        end
    end
    f.marker:SetShown(shown)
    if arrive and shown and not f.markerShown then UF.MarkerIn(f.marker) end
    if f.markerShown ~= shown then
        f.markerShown = shown
        if f.tab then UF.SizeTab(f) end
    end
end

-- Range fade: friendly units the game can range-check (group members) dim when
-- out of range. Anyone it can't check stays at full strength rather than
-- guessing. A secret answer goes straight to the client's boolean alpha setter.
UF.RANGE_INTERVAL = 0.2

-- Set from PLAYER_REGEN_DISABLED / ENABLED (Units.lua).
UF.fighting = false

-- The fade on top. The fade engine ("UnitFrames.<unit>", "UnitFrames.party",
-- "UnitFrames.raid") hands its alpha to UF.PaintFade, and the range fade
-- multiplies it (a secret range answer still goes to SetAlphaFromBoolean).
function UF.CombatAlpha(f)
    local o = f.fadeOf or f
    if o.test then return 1 end
    local n = f.fadeNow
    if type(n) ~= "number" then n = o.fadeNow end
    -- dimmed: an arena opponent out of sight (ArenaParts.lua).
    return (type(n) == "number" and n or 1) * (o.dimmed or 1)
end

-- While the fade engine eases (every frame, every tile) the range isn't asked
-- again. The alpha is reapplied with the answer the range ticker cached
-- (UF.UpdateRange, 5 times a second; a secret answer is cached as is).
-- 3D models ignore their parents' alpha, UIParent's too, so a shown model
-- takes the alpha its frame really shows at: the fade, the range, a hush, the
-- whole UI fading.
-- Once a frame's alpha came from a secret (a range answer, the full health
-- curve), the client hands addon code no effective alpha at all for anything
-- under it. Then the model is painted the way the frame was (paintAlpha keeps
-- how on f.paintHow), times the alpha of everything above that frame.
local function copyPaint(m, host)
    local up = host:GetParent()
    local k = up and up:GetEffectiveAlpha()
    if isSecret(k) or type(k) ~= "number" then k = 1 end
    local how = host.paintHow
    if how == "bool" then
        m:SetAlphaFromBoolean(host.paintA, host.paintB * k, host.paintC * k)
    elseif how == "full" then
        local u, a, hi = host.paintUnit, host.paintA * k, host.paintB * k
        local v
        if host.paintMana then v = UF.FullManaAlpha(u, a, hi, host.paintHealth) else v = UF.FullHealthAlpha(u, a, hi) end
        m:SetAlpha(v)
    elseif how == "ends" then
        m:SetAlpha(UF.PowerEndsAlpha(host.paintUnit, host.paintA * k, host.paintB * k, host.paintEmpty, host.paintFull))
    elseif how == "plain" then
        m:SetAlpha(host.paintA * k)
    end
end

local function followModel(m, from)
    if not (m and from and m:IsShown()) then return end
    local a = from:GetEffectiveAlpha()
    if type(a) ~= "nil" then m:SetAlpha(a) return end
    local host = from
    while host and not host.paintHow do host = host:GetParent() end
    if host then copyPaint(m, host) end
end

function UF.FollowModels(f)
    local p, b = f.portrait, f.backdrop
    if p then followModel(p.model, p) end
    if type(b) == "table" then followModel(b.model, b) end
end

-- The whole UI fading (the AFK screen, the NPC scene) moves every model at once.
DUI.On("UIAlpha", function()
    for _, f in pairs(ns.frames or {}) do UF.FollowModels(f) end
    if ns.Stacks then ns.Stacks.EachShown(UF.FollowModels) end
    if ns.Group then for _, b in ns.Group.Buttons() do UF.FollowModels(b) end end
end)

local paintRange
function UF.PaintFade(f, a)
    f.fadeNow = a
    if f.rangeRead then paintRange(f) else UF.UpdateRange(f) end
end

-- "Only at full health" (player, pet): the faded look only at full health.
-- Health is secret here even out of combat, so the game decides through a curve
-- over the health fraction: hi below full (the frame's opacity, 1 if not
-- given) and a at full. One curve per step of a and hi.
UF.fullCurves = {}
local function fullCurve(a, hi)
    local lo, top = math.floor(a * 100 + 0.5), math.floor(hi * 100 + 0.5)
    local key = top * 1000 + lo
    local c = UF.fullCurves[key]
    if type(c) == "nil" then
        c = false
        if C_CurveUtil and C_CurveUtil.CreateCurve then
            local made = C_CurveUtil.CreateCurve()
            if made then
                if Enum and Enum.LuaCurveType and made.SetType then DUI.SafeCall(made.SetType, made, Enum.LuaCurveType.Linear) end
                made:AddPoint(0, top / 100)
                made:AddPoint(0.999, top / 100)
                made:AddPoint(1, lo / 100)
                c = made
            end
        end
        UF.fullCurves[key] = c
    end
    return c
end

function UF.FullHealthAlpha(u, a, hi)
    hi = type(hi) == "number" and hi or 1
    local c = fullCurve(a, hi)
    if c and UnitHealthPercent then
        return UnitHealthPercent(u, true, c)
    end
    -- No curves: plain numbers can be compared, a secret one stays shown.
    local hp, max = UnitHealth(u), UnitHealthMax(u)
    if isSecret(hp) or isSecret(max) then return hi end
    return hp >= max and a or hi
end

-- "Only at full mana" (player): the same wait over the mana, only while the
-- frame shows mana (not for a warrior, a rogue or a druid in a form).
UF.MANA = MANA
function UF.ShowsMana(u)
    local kind = UnitPowerType(u)
    return not isSecret(kind) and kind == MANA
end

-- Plain mana is read as is. Secret mana (in a fight, and for some players
-- out of one too) goes through the curve like health. With the health wait on
-- too, two secret answers can't be combined into one alpha, so health takes
-- the curve and the mana waits by its own changes instead (ns.ManaWake).
function UF.FullManaAlpha(u, a, hi, health)
    hi = type(hi) == "number" and hi or 1
    local cur, max = UnitPower(u, MANA), UnitPowerMax(u, MANA)
    if type(cur) == "number" and type(max) == "number" and not isSecret(cur) and not isSecret(max) then
        if cur < max then return hi end
        if health then return UF.FullHealthAlpha(u, a, hi) end
        return a
    end
    if health then return UF.FullHealthAlpha(u, a, hi) end
    local c = fullCurve(a, hi)
    if c and UnitPowerPercent then
        return UnitPowerPercent(u, MANA, false, c)
    end
    return hi
end

-- "Fade when empty" / "Fade when full" on a power bar with its own fade, while
-- its power reads secret (ns.PowerEndsCap): lo at each end that's on, hi in
-- between, so the game decides where the power is. One curve per step of lo and hi.
local secretAlpha   -- below, with paintAlpha
UF.endsCurves = {}
local function endsCurve(lo, hi, empty, full)
    local l, t = math.floor(lo * 100 + 0.5), math.floor(hi * 100 + 0.5)
    local key = ((empty and 2 or 0) + (full and 1 or 0)) * 1000000 + t * 1000 + l
    local c = UF.endsCurves[key]
    if type(c) == "nil" then
        c = false
        if C_CurveUtil and C_CurveUtil.CreateCurve then
            local made = C_CurveUtil.CreateCurve()
            if made then
                if Enum and Enum.LuaCurveType and made.SetType then DUI.SafeCall(made.SetType, made, Enum.LuaCurveType.Linear) end
                made:AddPoint(0, (empty and l or t) / 100)
                made:AddPoint(0.001, t / 100)
                made:AddPoint(0.999, t / 100)
                made:AddPoint(1, (full and l or t) / 100)
                c = made
            end
        end
        UF.endsCurves[key] = c
    end
    return c
end

function UF.PowerEndsAlpha(u, lo, hi, empty, full, powerType)
    local c = endsCurve(lo, hi, empty, full)
    if c and UnitPowerPercent then return UnitPowerPercent(u, powerType, false, c) end
    return hi
end

-- A curve's answer is secret, and a frame that can't take one keeps its plain
-- alpha instead: true when it was set.
local function setCurved(f, a) return pcall(f.SetAlpha, f, a) end

-- The free power bar's paint while its power is secret and it may be fading
-- at an end. When its own Visible rule fades it anyway, the plain alpha does.
local function paintEnds(f, owner, m)
    local unit = owner.spec and owner.spec.unit
    local s = unit and ns.powerEnds and ns.powerEnds[unit]
    if not (s and s.on and s.secret) then return false end
    local hi = DUI.Fade.Opacity("UnitFrames", unit .. ".powerFade")
    if m >= hi or (type(s.goal) == "number" and s.goal < hi) then return false end
    local u = owner.unitToken or unit
    local a = UF.PowerEndsAlpha(u, m, hi, s.empty, s.full)
    if not setCurved(f, a) then return false end
    f.paintHow, f.paintA, f.paintB = "ends", m, hi
    f.paintUnit, f.paintEmpty, f.paintFull = u, s.empty, s.full
    secretAlpha(f, hi, true)
    return true
end

-- Sets a frame the range check leaves alone; m is the fade's alpha. The full
-- health and mana waits are only for the player and pet frames and the pieces
-- that fade with them (f.fadeOf: a free power bar, a portrait on its own). A
-- party or raid tile on "player" fades by its group's settings.
local fullPaths = {}   -- unit -> { "<unit>.fade.fullHealth", "<unit>.fade", "<unit>.fade.fullMana" }
local function setFaded(f, m)
    local owner = f.fadeOf or f
    local u = owner.unitToken
    -- A piece with a fade of its own isn't held by the frame's wait.
    if f ~= owner and ns.FadesAlone(owner, f) then
        u = nil
        if f == owner.freePower and not owner.test and paintEnds(f, owner, m) then return end
    end
    -- Whose fade settings: in a vehicle the frames show someone else's unit.
    local key = ns.Vehicle.FrameOf(u)
    if not owner.test and not owner.group and type(u) == "string" and (ns.FADE_FULL_HEALTH[key] or ns.FADE_FULL_MANA[key]) then
        local paths = fullPaths[key]
        if not paths then
            paths = { key .. ".fade.fullHealth", key .. ".fade", key .. ".fade.fullMana" }
            fullPaths[key] = paths
        end
        local health = ns.FADE_FULL_HEALTH[key] and DUI:Get("UnitFrames", paths[1]) == true
        local mana = ns.FADE_FULL_MANA[key] and DUI:Get("UnitFrames", paths[3]) == true and UF.ShowsMana(u)
        if health or mana then
            local hi = DUI.Fade.Opacity("UnitFrames", paths[2])
            if m < hi then
                local a
                if mana then a = UF.FullManaAlpha(u, m, hi, health) else a = UF.FullHealthAlpha(u, m, hi) end
                if setCurved(f, a) then
                    f.paintHow, f.paintA, f.paintB = "full", m, hi
                    f.paintUnit, f.paintMana, f.paintHealth = u, mana, health
                    secretAlpha(f, hi, true)
                    return
                end
            end
        end
    end
    f:SetAlpha(m)
    f.paintHow, f.paintA = "plain", m
    secretAlpha(f, nil, false)
end

-- A group member's pet token (raidpet3, partypet1), shown by the raid's pet
-- tiles. Your own pet's token is "pet", which isn't one.
local function groupPet(u)
    if type(u) ~= "string" then return false end
    return (u:find("^raidpet%d+$") or u:find("^partypet%d$")) and true or false
end

-- Your party or raid, the units the game range-checks, and their pets. Not
-- you, and not your pet, since the check reads pets as out of range even
-- right beside you.
function UF.InGroup(u)
    if plain(UnitIsUnit, u, "player") == true or plain(UnitIsUnit, u, "pet") == true then return false end
    if groupPet(u) then return true end
    -- UnitInRaid returns the raid slot number.
    return plain(UnitInParty, u) == true or type(plain(UnitInRaid, u)) == "number"
end

-- The same answer, cached per frame between roster changes (UF.rosterGen,
-- incremented on GROUP_ROSTER_UPDATE in Units.lua). Who is on "party2" or
-- "raid17" only changes with the roster, and the range ticker asks for every
-- tile 5 times a second. Target, focus and target of target change without a
-- roster update, so they ask each time, as does an answer read while the game
-- hides the group (a secret UnitInParty/UnitInRaid under restrictions reads false).
UF.rosterGen = 0
local function rosterToken(u)   -- u: a plain unit token
    return u == "player" or u:find("^party%d+$") or u:find("^raid%d+$") or groupPet(u)
end
local function inGroupCached(f, u)
    if f.groupFor == u and f.groupGen == UF.rosterGen then return f.inGroup end
    local yes = UF.InGroup(u)
    if rosterToken(u) and (yes or not DUI.Restricted()) then
        f.groupFor, f.groupGen, f.inGroup = u, UF.rosterGen, yes
    else
        f.groupFor = nil
    end
    return yes
end

-- A healer's range is their heal's. The game's UnitInRange uses a fixed
-- distance a little short of 40 yd, so members you could still heal faded.
-- Best spell first. A class with none (or before it's learned) keeps UnitInRange.
UF.RANGE_SPELLS = {
    PRIEST  = { 2061, 2050 },   -- Flash Heal, Lesser Heal
    PALADIN = { 19750, 635 },   -- Flash of Light, Holy Light
    SHAMAN  = { 8004, 331 },    -- Lesser Healing Wave, Healing Wave
    DRUID   = { 8936, 5185 },   -- Regrowth, Healing Touch
}
if DUI.IS_RETAIL then
    UF.RANGE_SPELLS = {
        PRIEST  = { 2061 },     -- Flash Heal
        PALADIN = { 19750 },    -- Flash of Light
        SHAMAN  = { 8004 },     -- Healing Surge
        DRUID   = { 8936 },     -- Regrowth
        MONK    = { 116670 },   -- Vivify
        EVOKER  = { 366155, 361469 },   -- Reversion, Living Flame: an evoker's heals only reach 25 to 30 yd
    }
end

-- Picks UF.rangeSpell from the spellbook (at login and on SPELLS_CHANGED).
function UF.ResolveRangeSpell()
    UF.rangeSpell = nil
    local list = UF.RANGE_SPELLS[select(2, UnitClass("player"))]
    if not (list and C_Spell and C_Spell.IsSpellInRange and C_SpellBook and C_SpellBook.IsSpellKnown) then return end
    for _, id in ipairs(list) do
        if C_SpellBook.IsSpellKnown(id) then
            UF.rangeSpell = id
            return
        end
    end
end

-- The spell picked on the Range fade card, as a number, or nil for none.
-- Target, focus and the PvP frames use it for anyone outside your group.
function UF.RangePick(range)
    local id = type(range) == "table" and tonumber(range.spell)
    if id and C_Spell and C_Spell.IsSpellInRange then return id end
end

-- Reads the range and stores the answer on the frame. f.rangeRead is "none"
-- (no range check, just the fade), "unchecked" (the game couldn't tell, so
-- full), or "read" with the answer in f.rangeIn (possibly secret, never
-- compared here).
local function readRange(f)
    -- A piece shows its frame's answer (paintAlpha).
    if f.fadeOf then return end
    if not f.rangeFade or f.test then
        f.rangeRead = "none"
        return
    end
    local u = f.unitToken
    -- Only units the game really range-checks, i.e. your group. Anyone else
    -- (you, your pet, strangers, enemies) gives no usable answer.
    if type(u) ~= "string" or not inGroupCached(f, u) then
        -- Outside the group only the picked spell can tell. nil = it can't be
        -- cast on them at all (or isn't known here), so they stay as they are.
        local inRange
        if f.rangePick and type(u) == "string" then inRange = C_Spell.IsSpellInRange(f.rangePick, u) end
        if isSecret(inRange) or inRange ~= nil then
            f.rangeRead, f.rangeIn = "read", inRange
        else
            f.rangeRead = "none"
        end
        return
    end
    local inRange, checked
    if UF.rangeSpell then
        inRange = C_Spell.IsSpellInRange(UF.rangeSpell, u)
        -- nil means the check was invalid this time, so use the game's check.
        if not isSecret(inRange) and inRange == nil then inRange = nil else checked = true end
    end
    -- Pets read as out of range to UnitInRange (see UF.InGroup), so without
    -- a heal to check by a pet tile stays as it is.
    if not checked and groupPet(u) then
        f.rangeRead, f.rangeIn = "unchecked", nil
        return
    end
    if not checked then inRange, checked = UnitInRange(u) end
    if not isSecret(checked) and checked ~= true then
        f.rangeRead, f.rangeIn = "unchecked", nil
        return
    end
    f.rangeRead, f.rangeIn = "read", inRange
end

-- Whether a part needs the alpha set on it: the game's aura containers don't
-- pass their parent's alpha on, and a part outside the frame never gets it.
local function ownAlpha(part, f)
    if part.GetObjectType and part:GetObjectType() == "AuraContainer" then return true end
    local p = part:GetParent()
    for _ = 1, 6 do
        if type(p) == "nil" then return true end
        if p == f then return false end
        p = p:GetParent()
    end
    return true
end

local NO_KIDS = {}   -- read-only, for a frame with no parts fading with it
-- The fade's alpha times the kept range answer. A frame repaints its pieces
-- (f.pieces past the first) and the parts that fade with it (f.fadeKids).
local paintAlpha
function paintRange(f)
    paintAlpha(f)
    UF.FollowModels(f.fadeOf or f)
    if f.fadeOf then return end
    local pieces = f.pieces
    if pieces then for i = 2, #pieces do paintAlpha(pieces[i]) end end
    for _, part in ipairs(f.fadeKids or NO_KIDS) do
        -- Never read its alpha back. It can be secret after a secret dim.
        if ownAlpha(part, f) then paintAlpha(part) else part:SetAlpha(1) end
    end
end

-- A frame whose alpha comes from a secret hides every alpha under it, and the
-- client draws a bar's multiplied (MOD) colors at full strength whatever the
-- alpha. cap: the most the alpha can be, so Style.FollowMods can still fade them.
-- whole: drawn as one picture, for an alpha that may be anywhere up to the cap
-- (the health curve), which keeps those colors inside the frame's own picture.
function secretAlpha(f, cap, whole)
    Style.AlphaCap(f, cap)
    if not f.fadeOf then DUI.Fade.Whole(f, "full", whole == true) end
end

-- In a group bigger than this, tiles fade piece by piece. Drawn as one picture,
-- each tile is a drawing target of its own, and forty took an older graphics
-- card from 45 fps to 5.
UF.ONE_PICTURE_MAX = 10
local crowdGen, crowd
local function crowded()
    if crowdGen ~= UF.rosterGen then
        crowdGen = UF.rosterGen
        local n = GetNumGroupMembers()
        crowd = type(n) == "number" and not isSecret(n) and n > UF.ONE_PICTURE_MAX
    end
    return crowd
end

function paintAlpha(f)
    local m = UF.CombatAlpha(f)
    if f.group and not f.fadeOf and (f.inCrowd == true) ~= crowded() then
        f.inCrowd = crowd
        DUI.Fade.NotWhole(f, "crowd", crowd)
    end
    -- A piece reads its frame's range answer.
    local o = f.fadeOf or f
    local r = o.rangeRead
    -- Another phase fades a tile too (TileInfo.lua). Out of range as well, the lower
    -- of the two counts, not both.
    local apart = o.phaseDim
    -- A secret answer can't tell when it dims, so it's on for as long as it's asked.
    if not f.fadeOf then DUI.Fade.Whole(f, "range", r == "read" and f.rangeFade == true and not f.test) end
    if r == "none" or not o.rangeFade or o.test then
        setFaded(f, m * (apart or 1))
        return
    end
    if r == "unchecked" then
        m = m * (apart or 1)
        f:SetAlpha(m)
        f.paintHow, f.paintA = "plain", m
        secretAlpha(f, nil, false)
        return
    end
    local inRange, dim = o.rangeIn, o.rangeAlpha
    if apart then
        dim = math.min(1, dim / apart)
        m = m * apart
    end
    if isSecret(inRange) then
        if f.SetAlphaFromBoolean then
            f:SetAlphaFromBoolean(inRange, m, m * dim)
            f.paintHow, f.paintA, f.paintB, f.paintC = "bool", inRange, m, m * dim
            secretAlpha(f, m, false)   -- the range dims it below m at most
        else
            f:SetAlpha(m)
            f.paintHow, f.paintA = "plain", m
            secretAlpha(f, nil, false)
        end
        return
    end
    local a = m * (inRange == true and 1 or dim)
    f:SetAlpha(a)
    f.paintHow, f.paintA = "plain", a
    secretAlpha(f, nil, false)
end

function UF.UpdateRange(f)
    readRange(f)
    paintRange(f)
end

-- A sample's heals, shields and heal absorb (plain numbers of ours) on f's
-- bars, out of 100. With your heals apart, half the heal is yours. A sample's
-- overshield is its whole shield where that's more than its missing health.
function UF.SamplePrediction(f, s)
    local heals = f.predictHeals and (s.heals or 0) or 0
    local mine = heals
    if f.splitHeals then mine = heals / 2 end
    local max = ns.TileInfo.Range(f, 100)
    UF.SetPrediction(f, max, mine, f.predictAbsorbs and (s.absorbs or 0) or 0, heals - mine, s.healAbsorbs or 0)
    local look = f.healLook
    if look and look.style then ns.HealLook.Sample(f, 100 - (s.health or 100), mine, heals, max) end
    local o = f.overshield
    if not o then return end
    local over = f.predictAbsorbs and f.overshieldOn ~= false and type(s.overshield) == "number"
    if over then
        o:SetMinMaxValues(0, max)
        o:SetValue(s.overshield)
    end
    o:SetAlpha(over and 1 or 0)
end

-- Draws the frame from f.test, a sample unit (test mode), instead of a real
-- one: { name, class | reaction, health, healthValue, power, powerToken,
-- classification, marker, portraitClass }.
function UF.ShowSample(f)
    local s = f.test
    local r, g, b
    if s.class then r, g, b = Style.ClassColor(s.class) else r, g, b = UF.ReactionColor(s.reaction) end
    f.state = nil
    UF.PaintHealth(f, r, g, b, s.health)
    UF.ApplyHiddenClass(f)
    UF.PaintUnitGlow(f)
    ns.TileInfo.UpdateLost(f, true)
    Style.SetBarRange(f.health, 0, ns.TileInfo.Range(f, 100))
    Style.SetBarValue(f.health, s.health, true)
    UF.GhostSample(f.health, ns.TileInfo.Range(f, 100), s.health)
    UF.SamplePrediction(f, s)
    UF.UpdateDots(f)
    if f.power then
        f.power:SetMinMaxValues(0, 100)
        Style.SetBarValue(f.power, s.power or 0, true)
        UF.GhostSample(f.power, 100, s.power or 0, true)
        UF.PaintPower(f.power, s.powerToken or "MANA", f.unitToken, f)
        if f.powerText:IsShown() then
            UF.WriteSamplePower(f.powerText, f.powerFormat, s.power, s.powerValue, f.powerPercentSign, f.hideFullPower,
                s.powerToken)
        end
    end
    UF.PaintName(f, r, g, b)
    if f.percentText:IsShown() then
        UF.WriteSampleHealth(f.percentText, f.healthFormat, s.health, s.healthValue, f.percentSign, f.hideFullHealth)
    end
    if f.marker then
        local shown = f.showMarker and type(s.marker) == "number"
        if shown then f.marker:SetSpriteSheetCell(s.marker, UF.MARKER_ROWS, UF.MARKER_COLS) end
        f.marker:SetShown(shown)
        f.markerShown = shown
    end
    UF.ApplyCrest(f, s.classification)
    UF.WriteName(f, s.name)
    UF.UpdatePortrait(f)
    UF.ApplyThreat(f, s.threat)
    UF.ShowThreatTag(f, s.threatPct, s.threat)
    UF.UpdateStatus(f, s)
    UF.UpdateLeader(f, s)
    UF.UpdateReady(f, s)
    UF.UpdateSummon(f, s)
    UF.UpdateRez(f, s)
    ns.TileInfo.UpdatePhase(f, true)
    UF.UpdateRole(f, s)
    ns.Texts.ShowSample(f, s)
    -- The page's one tile shows every piece at once, so it stays clear.
    f:SetAlpha(not f.fullSample and f.phaseDim or 1)
    UF.Painted(f)
end

-- instant snaps the bars instead of gliding (the unit itself changed).
function UF.UpdateAll(f, instant)
    f.paintedWho = nil
    if f.test then
        UF.ShowSample(f)
        return
    end
    if not UnitExists(f.unitToken) then return end
    UF.UpdateIdentity(f)
    ns.TileInfo.UpdateLost(f, instant)
    UF.UpdateHealth(f, instant)
    UF.UpdatePower(f, instant)
    UF.UpdateMarker(f)
    UF.UpdatePortrait(f)
    UF.UpdateRange(f)
    -- A new unit (a target swap): the aggro ring lands at once with no fill.
    f.threatFresh = instant
    UF.ForgetThreat(f)
    UF.UpdateThreat(f)
    UF.UpdateCombat(f)
    f.threatFresh = nil
    UF.UpdateStatus(f)
    UF.UpdateLeader(f)
    UF.UpdateReady(f)
    UF.UpdateSummon(f)
    UF.UpdateRez(f)
    ns.TileInfo.UpdatePhase(f, instant)
    UF.UpdateRole(f)
end

-- A target picked with none before it comes in twice at one moment: its event,
-- then the unit watch showing the frame. The event's handler notes who it just
-- painted, and the show skips its own pass when that is still who's there. Used
-- once. A hidden GUID can't be compared, so it is never noted. Whatever would have
-- redrawn part of the frame but passes hidden ones by clears paintedWho instead.
function UF.NotePaint(f)
    f.paintedWho = nil
    local u = f.unitToken
    if f.test or type(u) ~= "string" or not UnitExists(u) then return end
    local who = UnitGUID(u)
    if isSecret(who) or type(who) ~= "string" then return end
    f.paintedWho, f.paintedUnit, f.paintedAt = who, u, GetTime()
end

-- A model given its unit while hidden may not draw once shown, so a frame with one
-- is always painted again.
local function wearsModel(f)
    local p, b = f.portrait, f.backdrop
    if p and p:IsShown() and p.model and p.model:IsShown() then return true end
    if type(b) ~= "table" or not f.backdropMode or not b:IsShown() then return false end
    return type(b.model) == "table" and b.model:IsShown()
end

function UF.PaintShown(f)
    local who, u = f.paintedWho, f.unitToken
    f.paintedWho = nil
    if who and not f.test and f.paintedUnit == u and f.paintedAt == GetTime() and not wearsModel(f) then
        local now = UnitGUID(u)
        if not isSecret(now) and now == who then return end
    end
    UF.UpdateAll(f, true)
end

local UNIT_EVENTS = {
    UNIT_HEALTH = function(f) UF.UpdateHealth(f, nil, true) end,
    UNIT_MAXHEALTH = UF.UpdateHealth,
    -- Fires on every change. UNIT_POWER_UPDATE is a slower copy of it and isn't
    -- wired, since it doubled the work. This keeps the color, text and druid
    -- mana strip (which the OnUpdate poll below doesn't touch) as current as
    -- the fill. Only the value here; the max and color come with the two
    -- events after it.
    UNIT_POWER_FREQUENT = UF.UpdatePowerValue,
    UNIT_MAXPOWER = UF.UpdatePower,
    UNIT_DISPLAYPOWER = UF.UpdatePower,
    UNIT_NAME_UPDATE = UF.UpdateIdentity,
    UNIT_FACTION = UF.FlagsChanged,
    UNIT_FLAGS = UF.FlagsChanged,       -- tagging a mob changes its flags
    UNIT_CONNECTION = UF.UpdateHealth,  -- offline is part of the health state
    UNIT_CLASSIFICATION_CHANGED = UF.UpdateIdentity,
    UNIT_PORTRAIT_UPDATE = UF.UpdatePortrait,
    UNIT_HEAL_PREDICTION = UF.PredictSoon,
    UNIT_LEVEL = function(f)
        UF.UpdateStatus(f, nil, true)
        ns.Texts.Update(f, "identity")
    end,
    UNIT_ABSORB_AMOUNT_CHANGED = UF.PredictSoon,
    UNIT_HEAL_ABSORB_AMOUNT_CHANGED = function(f) if f.healAbsorbsOn then UF.PredictSoon(f) end end,
    PLAYER_FLAGS_CHANGED = function(f) ns.Texts.Update(f, "flags") end,   -- AFK, DND (extra texts)
    UNIT_MODEL_CHANGED = UF.UpdatePortrait,
}

-- Events unknown to this client are skipped rather than breaking the frame.
function UF.RegisterUnitEvents(f)
    f:UnregisterAllEvents()
    if type(f.unitToken) ~= "string" then return end
    for event in pairs(UNIT_EVENTS) do DUI.SafeCall(f.RegisterUnitEvent, f, event, f.unitToken) end
    ns.TileInfo.Register(f)
end

-- On this client power doesn't wait for a tick to move. The game's own frames
-- read it fresh every frame, so it fills continuously instead of in steps.
-- This does the same: while the frame is shown, poll UnitPower and pass it
-- straight to the bar untouched (fine even if secret) through
-- Style.SetBarValue, so a jump (a spell cast, a big gain) still glides with
-- Smooth bars on. The max is left to UNIT_MAXPOWER, since setting it every
-- frame would cut the glide short.
-- At most UF.POWER_POLL times a second (the easing fills in between), and only
-- when the value moved. A secret value can't be compared, so it's passed on
-- every time.
-- Only your own power moves between the game's events. Everyone else's comes
-- with UNIT_POWER_FREQUENT (every frame and tile listens for it), so their poll
-- is a slow safety net (UF.POWER_POLL_OTHERS). 40 raid tiles at 20 a second
-- each was 800 bar writes a second in combat. Nothing is polled while the
-- power bar itself is hidden (Power bar off).
UF.POWER_POLL = 0.05
UF.POWER_POLL_OTHERS = 0.25
function UF.PollPower(f, dt)
    dt = dt or UF.POWER_POLL
    if f.glideTo then UF.StepGlide(f, dt) end
    f.powerWait = (f.powerWait or 0) - dt
    if f.powerWait > 0 then return end
    f.powerWait = f.unitToken == "player" and UF.POWER_POLL or UF.POWER_POLL_OTHERS
    UF.PollOnce(f)
end

function UF.PollOnce(f)
    if f.test or not f.power or not f:IsShown() or not f.power:IsShown() then return end
    local u = f.unitToken
    if type(u) ~= "string" or not UnitExists(u) then return end
    UF.FeedPower(f, UnitPower(u))
end

-- The game only fills in your own power between ticks. Everyone else's (target,
-- focus, party...) arrives in steps, one per server tick, so a gain on another
-- unit is spread over UF.POWER_GLIDE seconds (about a tick), keeping the bar
-- moving until the next one lands. It runs a tick behind but never jumps.
-- Drops (a spell, rage decay) and secret values go straight to the bar.
UF.POWER_GLIDE = 2
local watched, gliding = {}, {}   -- UF.WatchPower's frames, and the ones currently gliding
-- The power bar's ghost. ghost: "hit" from UNIT_POWER_FREQUENT (UF.GhostHit),
-- "track" from the other events (UF.GhostTrack), nil from the polls, which
-- leave it alone: the event for the same change does it.
local function ghostPower(f, v, instant, ghost)
    if instant then
        UF.GhostFollow(f.power, v)
    elseif ghost == "hit" then
        UF.GhostHit(f.power, v)
    elseif ghost then
        UF.GhostTrack(f.power, v)
    end
end

function UF.FeedPower(f, v, instant, ghost)
    -- The ghost first, since a poll may have fed this value already. A gain
    -- that glides in leaves it alone until it lands (UF.StepGlide).
    local old = f.polledPower
    local gain = not instant and not isSecret(v) and old and v > old and f.unitToken ~= "player"
    if not gain then ghostPower(f, v, instant, ghost) end
    if isSecret(v) then
        f.polledPower, f.glideTo = nil, nil
        Style.SetBarValue(f.power, v, instant)
        return
    end
    if v == f.polledPower and not instant then return end
    f.polledPower = v
    if not instant and old and v > old and f.unitToken ~= "player" then
        local from = f.glideTo and f.glideShown or old
        f.glideShown, f.glideTo = from, v
        f.glideRate = (v - from) / UF.POWER_GLIDE
        gliding[f] = true
        return
    end
    f.glideTo = nil
    Style.SetBarValue(f.power, v, instant)
end

function UF.StepGlide(f, dt)
    local shown = f.glideShown + f.glideRate * dt
    local landed = shown >= f.glideTo
    if landed then
        shown, f.glideTo = f.glideTo, nil
    end
    f.glideShown = shown
    f.power:SetValue(shown)
    if landed then UF.GhostTrack(f.power, shown) end
end

-- Everyone else's power bars (target, focus, party, 40 raid tiles) share one
-- driver instead of a script per frame. Each frame it only steps the bars that
-- are gliding (a frame hidden mid-glide lands at once, unseen), and every
-- UF.POWER_POLL_OTHERS it polls them all once. on false means no longer watched
-- (its power bar is off), so a frame whose bar is off costs nothing.
local driver, waited
function UF.WatchPower(f, on)
    if on == false then
        if not f.powerWatched then return end
        f.powerWatched = nil
        for i = #watched, 1, -1 do if watched[i] == f then table.remove(watched, i) end end
        return
    end
    if f.powerWatched then return end
    f.powerWatched = true
    watched[#watched + 1] = f
    if driver then return end
    driver, waited = CreateFrame("Frame"), 0
    driver:SetScript("OnUpdate", function(_, dt)
        for g in pairs(gliding) do
            if not g.glideTo then
                gliding[g] = nil
            elseif g:IsShown() then
                UF.StepGlide(g, dt)
            else
                g.power:SetValue(g.glideTo)   -- out of sight, so land at once
                UF.GhostTrack(g.power, g.glideTo)
                g.glideTo, gliding[g] = nil, nil
            end
        end
        waited = waited + dt
        if waited < UF.POWER_POLL_OTHERS then return end
        waited = 0
        for i = 1, #watched do UF.PollOnce(watched[i]) end
    end)
end
UF.watchedPower, UF.glidingPower = watched, gliding

-- Float: a health change brings its frame (or its group) back for a while.
-- Power doesn't. In combat the frame is already shown, and outside combat mana
-- or energy ticking up or rage draining kept it from ever fading.
local WAKES = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true }

function UF.Wire(f)
    UF.RegisterUnitEvents(f)
    f:SetScript("OnEvent", function(self, event)
        if self.test then return end
        local fn = UNIT_EVENTS[event] or ns.TileInfo.EVENTS[event]
        if fn then fn(self) end
        local wake = WAKES[event]
        if wake then
            -- Kept, since health can fire many times a second.
            local key = self.wakeKey
            if not key then
                key = "UnitFrames." .. tostring(self.group and self.group.key or self.spec.unit)
                self.wakeKey = key
            end
            DUI.Fade.Wake(key)
        end
    end)
    -- Shown means a unit appeared where there was none (a target swap keeps it shown).
    f:HookScript("OnShow", function(self)
        if self.group and self.group.making then return end   -- Group:MakeAhead
        UF.PaintShown(self)
        if self.spec.arrive then ns.Arrive.Start(self) end
    end)
    if f.spec.arrive then
        f:HookScript("OnHide", function(self) ns.Arrive.Finish(self) end)
        ns.Arrive.Wire(f)
    end
end

-- For units with no change events (target of target). Health, power and threat
-- every interval. The rest (name, marker, portrait, status) changes with who it
-- is, which UNIT_TARGET and PLAYER_TARGET_CHANGED redo at once, so the full
-- pass is just a safety net every UF.POLL_FULL intervals.
UF.POLL_FULL = 5
function UF.EnablePolling(f, interval)
    local elapsed, n = 0, 0
    f:SetScript("OnUpdate", function(self, dt)
        elapsed = elapsed + dt
        if elapsed < interval then return end
        elapsed = 0
        n = n % UF.POLL_FULL
        if n == 0 or self.test then
            UF.UpdateAll(self)
        elseif UnitExists(self.unitToken) then
            UF.UpdateHealth(self)
            UF.UpdatePower(self)
            UF.UpdateThreat(self)
        end
        n = n + 1
    end)
end

-- A party member the game plays (a delve companion, a follower dungeon's). Their
-- tile can't count on unit events, so it's read on the range ticker, the way the
-- game's own party frame reads health every frame. One made anew keeps the same
-- unit token without a roster change, so who it is gets checked too.
function UF.ReadCompanion(f)
    local u = f.unitToken
    if f.test or type(u) ~= "string" or not UnitExists(u) then return end
    if not flag(UnitInPartyIsAI, u) then return end
    local who = ns.WhoOn(u)
    if who and who ~= f.rosterWho then
        f.rosterWho = who
        UF.RedrawTile(f)
        return
    end
    UF.UpdateHealth(f)
    UF.UpdatePower(f)
    UF.UpdateThreat(f)
    f.companionReads = (f.companionReads or 0) % UF.POLL_FULL + 1
    if f.companionReads == 1 then
        ns.TileInfo.UpdateLost(f)
        UF.UpdateIdentity(f)
        UF.UpdateStatus(f)
        UF.UpdateRole(f)
    end
end

-- What plugins get from a unit frame or group tile (DaylightUI.API's Paint,
-- kinds "unit", "party", "raid", "partypet"), and how one gets its own look back
-- when a plugin releases a piece. A piece the frame doesn't have is nil.
if DUI.APIReport then
    local function parts(f)
        local shell = Style.GetShell(f)
        local p = f.portrait
        return {
            health = f.health, healthFill = f.health and f.health:GetStatusBarTexture(),
            healthBack = f.health and Style.BarBack(f.health),
            power = f.power, powerFill = f.power and f.power:GetStatusBarTexture(),
            powerBack = f.power and Style.BarBack(f.power),
            name = f.nameText, percent = f.percentText, level = f.status and f.status.levelText,
            texts = f.extraTexts, portrait = p, classIcon = p and p.icon,
            ring = p and p.ring, dragon = p and p.elite, model = p and p.model,
            crest = f.crest, badges = f.status and f.status.icons,
            border = shell and shell.border, band = shell and shell.band,
            -- The whole shells, for a plugin that draws the edge itself (claims
            -- "shell" and "lineShell" hide them).
            shell = shell, lineShell = f.line and Style.GetShell(f.line) or nil,
            -- Its frame style's key and pieces, so a plugin's style paints only
            -- the frames wearing it.
            style = f.style or "daylight",
            row = f.nameRow and f.hitTop and f.hitTop > 0 and f.tab or nil,
            line = f.powerLine and f.line and f.line:IsShown() and f.line or nil,
        }
    end
    local function repaintFrame(f)
        UF.SyncClaims(f)
        -- Remove a plugin's fill texture from the bars it released.
        if f.health and not UF.Owned(f, "healthFill") then Style.ResetBarFill(f.health) end
        if f.power and not UF.Owned(f, "powerFill") then Style.ResetBarFill(f.power) end
        if f.test then return UF.ShowSample(f) end
        if type(f.unitToken) ~= "string" then return end
        UF.UpdateIdentity(f)
        if f.power then UF.UpdatePower(f, true) end
    end
    for _, kind in ipairs({ "unit", "party", "raid", "partypet" }) do
        DUI.APIReport.Parts(kind, parts)
        DUI.APIReport.Repainter(kind, repaintFrame)
        DUI.APIReport.State(kind, function(f) return f.state end)
        -- A member or tile: everything its settings can put around it. A unit
        -- frame: its name tab or row, its power line and its portrait ring.
        DUI.APIReport.Reach(kind, function(f)
            local g = f.group
            if g and g.Config then
                local cfg, text = g:Config()
                if type(cfg) == "table" then return ns.Group.Reach(f, cfg, text) end
            end
            local tab = f.tab
            local up = f.hitTop or 0
            if up == 0 and tab and tab:IsShown() and not f.nameRow then up = (f.tabHeight or 0) + math.max(0, f.tabY or 0) end
            local ring = f.ringReach or 0
            local outerLeft = not (f.spec and f.spec.slant == "left")
            return up, f.foot or 0, outerLeft and ring or 0, outerLeft and 0 or ring
        end)
    end
end
