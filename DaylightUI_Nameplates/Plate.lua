-- A nameplate in the Daylight UI look: a bar (border, angled right end, soft
-- colors) with the health percent on it, the name under it, a gold mark on quest
-- targets and the raid marker beside it, the cast bar under the name, and auras
-- above (Auras.lua). Your target's plate gets the accent on its border; the one
-- under the mouse brightens. Friendly plates are simpler: a thin bar (or just the
-- name), no casts or auras.
--
-- Anything read from a unit may be secret on this client, so values go straight
-- into bars and text (which accept them) and are only compared when plain.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel = DUI.Style, DUI.Pixel

local Plate = {}
Plate.MEDIA = DUI.Media.RegisterArea("plates", "Nameplates", ns.MEDIA_BARS, ns.MEDIA_FONTS)
ns.Plate = Plate
-- Threat % font: "general" uses the health text's.
Plate.MEDIA.fonts.threatPct = "plates.font.threatPct"
DUI.Media.RegisterSlot(Plate.MEDIA.fonts.threatPct, "Nameplates", "media.threatPctFont", "font", Plate.MEDIA.fonts.health)
-- Level font: "general" uses the health text's too.
Plate.MEDIA.fonts.level = "plates.font.level"
DUI.Media.RegisterSlot(Plate.MEDIA.fonts.level, "Nameplates", "media.levelFont", "font", Plate.MEDIA.fonts.health)
-- The mob's target's font: "general" uses the name's.
Plate.MEDIA.fonts.mobTarget = "plates.font.mobTarget"
DUI.Media.RegisterSlot(Plate.MEDIA.fonts.mobTarget, "Nameplates", "media.mobTargetFont", "font", Plate.MEDIA.fonts.name)
-- The execute range's own bar texture (its "Bar texture" fill).
Plate.MEDIA.bars.execute = "plates.execute"
DUI.Media.RegisterSlot(Plate.MEDIA.bars.execute, "Nameplates", "media.execute", "bar")

-- Never thicker than half the bar's own height, or a thin bar (friendly ones by
-- default) is all border and no visible fill.
-- General's border is sized for windows: a plate wears half of it, never under 3.
function Plate.GeneralBorder(px) return math.max(3, math.floor(px * 0.5 + 0.5)) end
-- The plates' own Border thickness is the real one.
Plate.BORDER = function(px, h)
    local t = Style.LookOwn(ns.Body.LOOK) and px or Plate.GeneralBorder(px)
    if type(h) == "number" and h > 0 then
        t = math.min(t, math.max(1, math.floor((h - 2) / 2)))
    end
    return t
end
Plate.SLANT = 0.6 -- angled end cut, as a fraction of bar height (the slantAngle default)
-- The health bar's angled end, as a share of its height: the player's Slant angle.
function Plate.Slant(c)
    local v = tonumber(c and c.slantAngle)
    return (v and v > 0) and v or Plate.SLANT
end

-- How each end of an enemy plate's health bar is cut: nil (straight), "usual"
-- (its top corner out) or "flip" (its bottom corner out). Left end first.
-- Friendly plates stay square.
function Plate.EndsOf(c, friendly)
    if friendly or not c then return nil, nil end
    local left = c.slantLeft == true and (c.slantUnderLeft == true and "flip" or "usual") or nil
    local right = c.slant ~= false and (c.slantUnder == true and "flip" or "usual") or nil
    return left, right
end

-- An end's cut in from its edge at the bar's top and bottom.
local function endCuts(mode, cut)
    if mode == "usual" then return 0, cut end
    if mode == "flip" then return cut, 0 end
    return 0, 0
end

-- A bar hung under the health bar (power, cast) carries each angled end on: its
-- line at the same slope from the health bar's top corner, or from its bottom
-- corner under a flipped end, so the two lean back in like a chevron (the unit
-- frames' UF.HangEnds way). top, bottom: the bar's top and bottom, down from the
-- health bar's top. ref: the bar's own table for a see-through border's shell.
-- Returns the right end's cuts at the bar's top and bottom, then the left's.
function Plate.Hang(p, top, bottom, ref)
    local e, hh = p.ends, p.hp:GetHeight()
    local k = (e and type(hh) == "number" and hh > 0) and (e.cut or 0) / hh or 0
    ref.frame, ref.height, ref.cut = p.hp, bottom, k * bottom
    local drop = ref.drop or {}
    ref.drop = drop
    drop.left = (e and e.left == "flip") and hh or nil
    drop.right = (e and e.right == "flip") and hh or nil
    local function along(mode)
        if not mode or k <= 0 then return 0, 0 end
        local d = mode == "flip" and hh or 0
        return k * (top - d), k * (bottom - d)
    end
    local rT, rB = along(e and e.right)
    local lT, lB = along(e and e.left)
    return rT, rB, lT, lB
end
Plate.NAME_GAP = 2 -- gap between the bar and the name
Plate.HOVER = 0.15 -- mouseover brighten
Plate.MARKER = 16
-- A cell of the 4 x 2 raid marker sheet; SetSpriteSheetCell accepts a secret index.
Plate.MARKER_SHEET = DUI.MEDIA .. "markers.png"
Plate.MARKER_ROWS, Plate.MARKER_COLS = 2, 4
Plate.QUEST_COLOR = { 1, 0.82, 0.1 }
DUI.Palette.Role("plates.quest", Plate.QUEST_COLOR)   -- a theme can replace it (Palette.lua)
-- Heal and absorb prediction use the unit frames' colors (UF.PREDICTION).
Plate.PREDICTION = {
    heals = { color = { 0.55, 0.95, 0.6 }, alpha = 0.5 },
    absorbs = { color = { 0.85, 0.92, 1.0 }, alpha = 0.55 },
}
-- Ways to mark your target's plate, and the colors offered.
Plate.TARGET_STYLES = { outline = "Outline", glow = "Glow", none = "Nothing" }
-- Arrows pointing at your target's plate (targetArrows, off by default): beside
-- it, above it, or none. The chevron art points down; the side ones are rotated
-- to point inward.
Plate.TARGET_ARROWS = { none = "None", sides = "Beside it", top = "Over it" }
Plate.TARGET_ARROW_ORDER = { "none", "sides", "top" }
Plate.ARROW_ART = DUI.MEDIA .. "ui-chevron.png"
-- Group focus (groupFocus): a double chevron over the enemy most of your group
-- targets, each chevron FOCUS_SIZE px, the second FOCUS_STEP px over the first.
Plate.FOCUS_SIZE = 14
Plate.FOCUS_STEP = 6
Plate.ARROW_GAP = 4 -- from the bar, or from whatever already sits on that side
Plate.ARROW_TURN = { left = math.pi / 2, right = -math.pi / 2, top = 0 }
Plate.TARGET_STYLE_ORDER = { "outline", "glow", "none" }
Plate.GLOW = DUI.MEDIA .. "glow.png"
Plate.GLOW_REACH = 12 -- how far the glow spreads from the bar
Plate.GLOW_ALPHA = 0.9
Plate.OUTLINE_PX = 2 -- outline thickness in screen pixels
-- The animated lights on the target outline (targetLight): a light's size as a
-- share of the bar's height, so a taller plate gets bigger lights.
Plate.CIRCLE_SCALE = { size = 0.9, thick = 0 }
Plate.LINE = "Interface\\Buttons\\WHITE8x8"

-- Target mark color: the accent (read each time so an accent change repaints it),
-- or the plate's own color setting when chosen.
function Plate.TargetColor(c, ownColor)
    if not c.targetAccent and type(ownColor) == "table" and type(ownColor[1]) == "number" then
        return ownColor[1], ownColor[2], ownColor[3]
    end
    return Style.Accent()
end
Plate.SUB_COLOR = DUI.Style.INK.LABEL -- guild or title line under the name
Plate.SUB_SCALE = 0.7 -- its text size as a fraction of the name's, unless guildSize/roleSize are set
Plate.NAME_OVER = 11 -- how far the name frame sits over the bar holder: past the border's corner caps (Body, +10)
Plate.NAME_LIGHTEN = 0.45 -- NPC names: reaction color, lightened to stand out from the bar
-- Threat: red while a mob is attacking you, yellow while it's on someone else,
-- orange when it's about to switch. Where it shows is a setting (threatBar,
-- threatBorder, threatGlow, any combination; bar color alone is the default).
-- Each state has a color setting, plus a pair for threatFill "pair":
Plate.THREAT = { aggro = { 0.92, 0.2, 0.18 }, warn = { 1.0, 0.55, 0.12 }, lost = { 0.98, 0.84, 0.26 },
                 offtank = { 0.19, 0.76, 0.81 } }
DUI.Palette.Roles("plates.threat", Plate.THREAT)   -- a theme can replace them (Palette.lua)
Plate.THREAT_KEY = { aggro = "threatAggro", warn = "threatWarn", lost = "threatLost", offtank = "threatOffTank" }
Plate.THREAT_PAIR = { aggro = "THREAT_ON", warn = "THREAT_WARN", lost = "THREAT_LOST", offtank = "THREAT_OFFTANK" }
Plate.THREAT_BAND_DIM = 0.45 -- border band strength, as a fraction of the threat color
-- Threat pulse (threatPulse): a light over the fill in the threat color (peak
-- alpha), and the glow ring dimming to glowLow. Seconds per brighten or dim,
-- faster while a mob is about to switch.
Plate.THREAT_PULSE = { strength = 0.25, aggro = 0.7, warn = 0.4, glowLow = 0.35 }
-- Execute range: the bar's low end up to the execute %, in the accent. "auto"
-- shows it for classes whose finisher only works there: each class's finisher,
-- ranks low to high (the "icon" style shows the one you know). Execute and Hammer
-- of Wrath are in this client's trainer lists and always count. Shadow Word: Death
-- isn't, so a priest only gets it once the spell is known.
Plate.EXECUTE_CLASSES = {
    WARRIOR = { 5308, 20658, 20660, 20661, 20662, always = true }, -- Execute
    PALADIN = { 24275, 24274, 24239, always = true }, -- Hammer of Wrath
    PRIEST = { 1309595, 1309633, 1309635, 1309636 }, -- Shadow Word: Death (this game's own ids, not retail's)
}
-- Retail's finishers, and the health one opens at when it isn't 20%.
Plate.EXECUTE_AT = {}
if DUI.IS_RETAIL then
    Plate.EXECUTE_CLASSES = {
        WARRIOR = { 5308, 163201 },           -- Execute (Massacre turns it into 280735 or 281000)
        PALADIN = { 24275 },                  -- Hammer of Wrath
        HUNTER = { 53351, 466930 },           -- Kill Shot, Black Arrow
        PRIEST = { 32379 },                   -- Shadow Word: Death
        WARLOCK = { 17877 },                  -- Shadowburn
        DEATHKNIGHT = { 343294 },             -- Soul Reaper
        MAGE = { 2948 },                      -- Scorch
        MONK = { 322109 },                    -- Touch of Death
    }
    Plate.EXECUTE_AT = { [281000] = 0.35, [280735] = 0.35, [343294] = 0.35, [2948] = 0.3, [322109] = 0.15 }
end
Plate.EXECUTE_ICON = 5308 -- the icon for "Always" on a class with no finisher (Execute's)
Plate.EXECUTE_ICON_SIZE = 1.25 -- the icon, in bar heights
Plate.EXECUTE_LINE = 0.85 -- the line at its edge (executeLineSize px)
-- "pulse": the lit band dims down to low, seconds per brighten or dim (the threat
-- pulse's slow speed).
Plate.EXECUTE_PULSE = { low = 0.35, time = 0.7 }
-- Its own fills (tools/make_execute_textures.py). Stripes tile at their own pixel
-- size so they keep their width on any bar; the neon tube stretches.
Plate.EXECUTE_FILES = { stripes = DUI.MEDIA .. "exec-stripes.png", neon = DUI.MEDIA .. "exec-neon.png" }
Plate.EXECUTE_TILED = { stripes = true }
-- The spark on the line (executeSpark), in bar heights, and the glow round the
-- bar (executeGlow), which takes the target glow's reach.
Plate.EXECUTE_SPARK = { width = 1.4, height = 2.6 }
Plate.EXECUTE_GLOW = 0.8

local isSecret = DUI.IsSecret
local NONE, WHITE = {}, { 1, 1, 1 } -- never written

-- A call's plain first return, or nil (on an error or a secret result).
local function plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or isSecret(v) then return nil end
    return v
end
Plate.Plain = plain

-- Whether a plate's unit is a game object (a fishing bobber, a chest the interact
-- key targets). Those have no health, so they show only the name.
function Plate.IsObject(unit)
    local obj = plain(UnitIsGameObject, unit)
    if obj ~= nil then return obj == true end
    local guid = plain(UnitGUID, unit)
    return type(guid) == "string" and string.find(guid, "^GameObject") ~= nil
end

-- Corpses: a lootable mob keeps its plate (the engine leaves it for the loot
-- sparkle and interact icon), and the game's plate then only shows its widgets
-- (UnitNameplateShowsWidgetsOnly, Blizzard_NamePlateUnitFrame). The Daylight UI
-- plate shows nothing there; the game's widgets and soft-target icon stay in view on its
-- plate (Manager.HideGameFrame). Dead players keep theirs.
function Plate.IsCorpse(unit)
    if plain(UnitNameplateShowsWidgetsOnly, unit) == true then return true end
    return plain(UnitIsDead, unit) == true and plain(UnitIsPlayer, unit) ~= true
end

-- The game also gives a plate to the unit you're facing (the soft interact or
-- soft friend target, used by the interact key and a controller),
-- even when that kind of plate is switched off in its options. A friendly unit
-- whose plates the player turned off then shows no Daylight UI plate, as if it had
-- none. An object (a mailbox, a herb) only ever gets a plate this way, for its
-- interact icon: its name shows only while friendly NPC plates are on.
Plate.SOFT_UNITS = { "softinteract", "softfriend" }
Plate.FRIENDLY_SHOW = { player = "nameplateShowFriendlyPlayers", npc = "nameplateShowFriendlyNpcs" }

local function cvarOff(name)
    if type(GetCVar) ~= "function" then return false end
    local ok, v = pcall(GetCVar, name)
    return ok and v == "0"
end

function Plate.SoftOnly(p)
    local unit = p.unit
    if not unit then return false end
    if p.object then return cvarOff(Plate.FRIENDLY_SHOW.npc) end
    if not p.friendly then return false end
    local kind = plain(UnitIsPlayer, unit) == true and "player" or "npc"
    if not cvarOff(Plate.FRIENDLY_SHOW[kind]) then return false end
    for _, soft in ipairs(Plate.SOFT_UNITS) do
        if plain(UnitIsUnit, unit, soft) == true then return true end
    end
    return false
end

-- The plate is shown unless it's on a corpse, only there as your soft target,
-- outside your group with Only my group's players on, or hidden for a test.
function Plate.ShowNow(p)
    p:SetShown(not p.corpse and not p.softOnly and not p.groupHidden and not (ns.Manager and ns.Manager.testHidden))
end

-- Once hidden it stays hidden until the plate goes, unless recheck is set (a show
-- switch or friendliness changed). When you turn away, the soft target can change
-- a moment before the game takes the plate back, and it would blink up meanwhile.
function Plate.UpdateSoftOnly(p, recheck)
    if p.softOnly and not recheck then return end
    local now = Plate.SoftOnly(p)
    if now == p.softOnly then return end
    p.softOnly = now
    Plate.ShowNow(p)
end

-- Died (or resurrected) under the plate: hide at once, as if leaving view.
function Plate.UpdateCorpse(p)
    local now = p.unit ~= nil and Plate.IsCorpse(p.unit)
    if now == p.corpse then return end
    p.corpse = now
    Plate.ShowNow(p)
    if ns.Manager then ns.Manager.OwnClicks(p) end -- a corpse's plate can't be clicked, as in the game
end

-- Friendly bars can wait for a reason to show (friendly.barWhen): "combat"
-- keeps the plate name-only until you're in a fight; "hurt" keeps the bar laid
-- out but see-through at full health out of a fight (Plate.UpdateHurtBar),
-- since health is always secret and can't be compared.
Plate.inFight = false

local function waitsForFight(p, c)
    local f = c.friendly
    return p.friendly and f.enabled and f.barWhen == "combat" and not Plate.inFight and not p.isSample
end

-- Name-only plates: game objects, and friendly plates while friendly bars are off
-- or waiting for a fight.
function Plate.NameOnly(p, c)
    return p.object or (p.friendly and not c.friendly.enabled) or waitsForFight(p, c) or false
end

-- What goes with the bar when "hurt" hides it: your target's outline (and its
-- light), its glow, the target arrows and the group focus mark. All draw on
-- the plate, not the bar.
local function setHeldAlpha(p, a)
    DUI.SafeCall(p.hp.SetAlpha, p.hp, a)
    DUI.SafeCall(p.outline.SetAlpha, p.outline, a)
    DUI.SafeCall(p.glow.SetAlpha, p.glow, a)
    if p.arrowHost then DUI.SafeCall(p.arrowHost.SetAlpha, p.arrowHost, a) end
end

-- "hurt": out of a fight the bar's alpha comes from the full-health curve,
-- 1 below full and 0 at full, handed straight to SetAlpha.
function Plate.UpdateHurtBar(p, c)
    c = c or Plate.Cfg(p)
    local f = c.friendly
    local hold = p.friendly and f.enabled and f.barWhen == "hurt" and not Plate.inFight and not p.isSample and p.unit
    if not hold then
        if p.hurtHeld then
            p.hurtHeld = nil
            setHeldAlpha(p, 1)
        end
        return
    end
    p.hurtHeld = true
    local a, curve = 1, DUI.Health.FullCurve()
    if curve and UnitHealthPercent then
        local ok, v = DUI.SafeReturn(UnitHealthPercent, p.unit, true, curve)
        if ok and type(v) ~= "nil" then a = v end
    end
    setHeldAlpha(p, a)
end

-- A fight started or ended: friendly plates that wait for one change.
function Plate.FightChanged(inFight)
    Plate.inFight = inFight
    ns.Cues.FightChanged()
    if not (ns.Manager and ns.cfg.friendly and ns.cfg.friendly.enabled) then return end
    local f = ns.cfg.friendly
    -- Friendly cast bars shown only in or out of a fight (friendly.castWhen).
    if f.cast == true and (f.castWhen == "combat" or f.castWhen == "nocombat") then ns.Cast.FriendlyChanged() end
    local when = f.barWhen
    if when ~= "combat" and when ~= "hurt" then return end
    ns.Manager.Each(function(p)
        if not (p.unit and p.friendly) then return end
        if when == "combat" then
            Plate.Layout(p)
            Plate.UpdateAll(p)
        else
            Plate.UpdateHurtBar(p)
        end
    end)
end

-- Whether the plate shows its name. A name-only plate keeps it, or it would be empty.
function Plate.NameShown(p, c)
    return c.showName ~= false or Plate.NameOnly(p, c)
end

local function cfg() return ns.cfg end

-- A plate's settings. Friendly plates read their own (cfg.friendly) where set;
-- the rest is shared with enemies.
local friendlyCfg = setmetatable({}, { __index = function(_, k)
    local c = ns.cfg
    local f = c.friendly
    if type(f) == "table" and f[k] ~= nil then return f[k] end
    return c[k]
end })
function Plate.Cfg(p) return p and p.friendly and friendlyCfg or ns.cfg end

-- A plate's bar animation settings for one bar (kind "health" | "power" |
-- "cast"), read live so a friendly plate and a profile change are followed.
function Plate.FxCfg(p, kind)
    return DUI.BarFx.Reader(function()
        local c = Plate.Cfg(p)
        local fx = c and c.barFx
        return type(fx) == "table" and fx[kind] or nil
    end)
end

-- Name size: your target's own (target.nameSize, 0 = same as the rest; only while
-- targetScale sizes it separately), else Name size.
function Plate.NameSize(p, c)
    local t = p and p.sizeGroup == "target" and c and c.target
    local own = t and tonumber(t.nameSize)
    if own and own > 0 then return own end
    return c.nameSize
end

-- Missing health opacity (backAlpha, every plate): nil at the default
-- (Style.BAR_BACK_ALPHA, the usual plate), else how solid the empty part and the
-- plate's dark backing are (Body.Layout's see-through shell).
function Plate.Clear()
    local a = ns.cfg and tonumber(ns.cfg.backAlpha)
    if not a or a >= Style.BAR_BACK_ALPHA then return nil end
    return math.max(0, a)
end

-- A bar's empty part at that opacity, under whatever color it's painted.
function Plate.BackAlpha(bar)
    Style.SetBackAlpha(bar, Plate.Clear())
end

-- A piece claimed by a plugin (DaylightUI.API's Paint, kind "nameplate":
-- "healthFill", "name", "level"...) is left to it and never colored here.
-- Every plate is the same kind, so this is one table read.
function Plate.Owned(part)
    local R = DUI.APIReport
    return type(R) == "table" and R.Owned("nameplate", part) == true
end

-- p was just painted (a new unit, a recolor, the level or guild line, a
-- setting), so plugins that paint nameplates apply their look on top. Never
-- called from a health tick.
function Plate.Painted(p)
    local R = DUI.APIReport
    if not (type(R) == "table" and R.Painting("nameplate")) then return end
    -- A plate not yet handed to the API (still being set up) is painted once it is.
    if not p.apiSeen then return end
    R.Painted("nameplate", p, p.unit)
end

-- Only the empty part's color: a dimmed copy of the bar's color r, g, b, or the
-- one color picked (Bar background color, every plate's health and power bar).
function Plate.SetBackColor(bar, r, g, b)
    local back = Style.BarBack(bar)
    if not back then return end
    local c, a = ns.cfg, Style.BackAlphaOf(bar)
    if c and c.backMode == "custom" and type(c.backColor) == "table" then
        DUI.Palette.Paint(back, "SetVertexColor", c.backColor, a)
        return
    end
    local k = c and tonumber(c.backBrightness) or Style.BAR_BACK_DIM
    back:SetVertexColor(r * k, g * k, b * k, a)
end

-- A bar's fill, and its empty part as Plate.SetBackColor paints it. Also the
-- paintBack handed to the gradient painters.
function Plate.SetBarColor(bar, r, g, b)
    bar:SetStatusBarColor(r, g, b, 1)
    Style.NoteFillRGB(bar:GetStatusBarTexture(), r, g, b)
    Plate.SetBackColor(bar, r, g, b)
end

-- ---------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------

-- Live plates normally draw as one batch. /dui flatoff can switch that off
-- for the session when a player is checking why plates disappear.
function Plate.ApplyFlattening(p)
    if p.SetFlattensRenderLayers and not p.isSample then
        p:SetFlattensRenderLayers(not Plate.flatteningOff)
    end
end

-- Built away from the game's plates (under the manager's own parent), then moved onto one
-- when needed (Plate.Attach): a frame created as a child of a game plate in combat
-- comes out forbidden to addons.
-- sample: the options preview (Sample.lua). It never has a unit, so no client aura
-- containers (stand-ins instead), and it uses its parent's scale.
function Plate.Create(parent, sample)
    local p = CreateFrame("Frame", nil, parent)
    p.isSample = sample == true
    -- The game scales each plate its own way (simplified ones way down). This one
    -- is the UI scale times the Scale setting (Plate.ApplyScale).
    if p.SetIgnoreParentScale and not p.isSample then p:SetIgnoreParentScale(true) end
    Plate.ApplyFlattening(p)
    p:SetSize(1, 1)

    local hp = CreateFrame("Frame", nil, p)
    -- Border: the shell look without masks (Body.lua).
    p.body = ns.Body.New(hp, { borderPx = Plate.BORDER, clear = Plate.Clear })
    local bar = Style.Bar(hp, nil, Plate.MEDIA.bars.health)
    p.hover = bar:CreateTexture(nil, "OVERLAY")
    p.hover:SetColorTexture(1, 1, 1, Plate.HOVER)
    p.hover:SetAllPoints(bar)
    p.hover:Hide()
    p.hp, p.health = hp, bar
    DUI.BarFx.Track(bar, "health", "plate", nil, nil, Plate.FxCfg(p, "health"))
    -- One layer per class over the fill, for hidden classes (Plate.PaintClassLayers).
    p.classLayers = DUI.Gradients.ClassLayers(bar)

    -- Incoming heals and absorb shield: two plain bars continuing where the health
    -- fill ends, in the unit frames' colors. No secret math: amounts go straight into
    -- SetValue.
    for _, key in ipairs({ "heals", "absorbs" }) do
        local s = Style.Bar(hp, "seamless", Plate.MEDIA.bars.health)
        Style.BarBack(s):Hide()
        s:SetFrameLevel(bar:GetFrameLevel() + 1)
        local c = Plate.PREDICTION[key].color
        s:SetStatusBarColor(c[1], c[2], c[3], Plate.PREDICTION[key].alpha)
        s:SetMinMaxValues(0, 1)
        s:SetValue(0)
        p[key] = s
    end
    -- Your DoTs' remaining damage (DUI.Dots): a veil over the part of the fill they'll
    -- still take, and a skull past the bar's end when it's lethal. Built with the
    -- plate (never on a plate in combat), hidden until used.
    p.dotVeil = DUI.Dots.NewVeil(bar, 2)
    p.dotSkull = DUI.Dots.NewSkull(hp, 14)
    -- Execute range (Plate.UpdateExecute), hidden until laid out, and its "icon"
    -- style: your finisher's icon by the bar.
    p.exec = Plate.NewExecute(bar)
    p.execIcon = Plate.NewExecuteIcon(hp)
    -- Target marks: a soft glow spreading from the bar's edge, or a crisp outline
    -- around it. Both are rings of eight pieces (four corners, four sides) that follow
    -- the bar's shape, with the right side sheared to match its angled end
    -- (Plate.LayoutRing).
    p.glow = Plate.Ring(p, hp, Plate.GLOW, "ADD", "BACKGROUND")
    p.outline = Plate.Ring(p, hp, Plate.LINE, "BLEND", "OVERLAY")
    Plate.AddGleam(p.outline)
    -- Threat glow: same shape, but its own ring so it never fights the target mark
    -- over one.
    p.threatGlow = Plate.Ring(p, hp, Plate.GLOW, "ADD", "BACKGROUND")
    -- Threat pulse: a light on the fill itself (clipped to its shape, like the cast
    -- bar's interrupt hit), plus the glow ring's own alpha. It wears every mask the
    -- fill wears, kept in step as they change: with only the moving edge's, an
    -- angled left end showed a square corner of light past the border.
    local P = Plate.THREAT_PULSE
    p.threatLight = bar:CreateTexture(nil, "ARTWORK", nil, 3)
    p.threatLight:SetTexture(Plate.LINE)
    p.threatLight:SetBlendMode("ADD")
    Style.FollowFill(bar, p.threatLight)
    Style.SameMasks(p.threatLight, bar:GetStatusBarTexture())
    p.threatLight:Hide()
    p.threatPulse = p.threatLight:CreateAnimationGroup()
    p.threatPulseAnim = p.threatPulse:CreateAnimation("Alpha")
    p.threatPulseAnim:SetFromAlpha(1)
    p.threatPulseAnim:SetToAlpha(0)
    p.threatPulse:SetLooping("BOUNCE")
    p.threatGlowPulse = p.threatGlow:CreateAnimationGroup()
    p.threatGlowPulseAnim = p.threatGlowPulse:CreateAnimation("Alpha")
    p.threatGlowPulseAnim:SetFromAlpha(1)
    p.threatGlowPulseAnim:SetToAlpha(P.glowLow)
    p.threatGlowPulse:SetLooping("BOUNCE")

    -- Elite dragon around the bar's end, claws over the bar: above the fill and heal
    -- bars, below the text (Plate.LayoutDragon).
    local hold = CreateFrame("Frame", nil, hp)
    hold:SetAllPoints(hp)
    hold:SetFrameLevel(bar:GetFrameLevel() + 2)
    p.dragon = hold:CreateTexture(nil, "ARTWORK")
    p.dragon:SetTexture(Plate.DRAGON.file)
    p.dragon:Hide()

    -- Text over the bar, above its fill.
    local over = CreateFrame("Frame", nil, hp)
    over:SetAllPoints(hp)
    over:SetFrameLevel(bar:GetFrameLevel() + 3)
    p.percent = Style.Text(over, 10, "RIGHT", Plate.MEDIA.fonts.health)
    p.level = Style.Text(over, 10, "LEFT", Plate.MEDIA.fonts.level)
    -- Your threat on the mob as a % (threatPct), see Plate.UpdateThreatPct.
    p.threatPct = Style.Text(over, 10, "CENTER", Plate.MEDIA.fonts.threatPct)
    p.threatPct:Hide()
    -- Who the mob is attacking (mobTarget), see Plate.UpdateMobTarget.
    p.mobTarget = Style.Text(over, 10, "CENTER", Plate.MEDIA.fonts.mobTarget)
    p.mobTarget:Hide()

    -- Name and guild line on their own frame above everything on the bar (fill,
    -- target outline, border corner caps), so a name placed on the bar reads over it.
    -- A child of the plate, not the bar, since name-only plates hide the bar.
    local words = CreateFrame("Frame", nil, p)
    words:SetAllPoints(p)
    words:SetFrameLevel(hp:GetFrameLevel() + Plate.NAME_OVER)
    -- Group marks: small diamonds by a group member's name (friendly.partyMark).
    p.groupMarks = {}
    for _, side in ipairs({ "before", "after" }) do
        local m = words:CreateTexture(nil, "OVERLAY")
        m:SetTexture(Plate.GROUP_MARK_ART)
        m:Hide()
        p.groupMarks[side] = m
    end
    -- Opposite faction crest by a player's name (factionIcon).
    p.factionIcon = words:CreateTexture(nil, "OVERLAY")
    p.factionIcon:Hide()
    -- A friendly player's class icon by the name (friendly.classIcon), on a soft
    -- dark halo so it reads over a bright sky or a busy city.
    local cls = CreateFrame("Frame", nil, words)
    cls.halo = cls:CreateTexture(nil, "ARTWORK")
    cls.halo:SetTexture(Plate.GLOW)
    cls.halo:SetVertexColor(0, 0, 0, Plate.CLASS_ICON_HALO)
    cls.halo:SetPoint("CENTER")
    cls.icon = cls:CreateTexture(nil, "OVERLAY")
    cls.icon:SetAllPoints(cls)
    -- Cuts a square picture (retail's spec icons) round, like the halo.
    cls.round = cls:CreateMaskTexture()
    cls.round:SetTexture(DUI.MEDIA .. "crest-disc.png", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    cls.round:SetAllPoints(cls)
    cls:Hide()
    p.classIcon = cls
    p.nameFrame = words
    p.name = Style.Text(words, 11, "CENTER", Plate.MEDIA.fonts.name)
    p.name:SetWordWrap(false)
    -- An unseen copy of the name with no width of its own, so it's exactly as wide
    -- as the letters. The group mark and faction crest sit against its edges and
    -- the name's width is never read, which may be secret.
    p.nameEdge = Style.Text(words, 11, "CENTER", Plate.MEDIA.fonts.name)
    p.nameEdge:SetAlpha(0)
    p.sub = Style.Text(words, 9, "CENTER", Plate.MEDIA.fonts.name)
    p.sub:SetWordWrap(false)
    local sc = Plate.SUB_COLOR
    DUI.Palette.Paint(p.sub, "SetTextColor", sc, 1)
    p.quest = Style.Text(over, 14, "LEFT", Plate.MEDIA.font)
    p.quest:SetText("!")
    DUI.Palette.Paint(p.quest, "SetTextColor", Plate.QUEST_COLOR)
    p.quest:Hide()
    -- Quest mark using the quest tracker's objective symbols (questIcon): the symbol on a frame just
    -- over the text, which holds the mark's place with the symbol's dark edge drawn
    -- inline (Plate.UpdateQuest).
    p.questArt = CreateFrame("Frame", nil, over)
    p.questArt:SetFrameLevel(over:GetFrameLevel() + 1)
    p.questArt:SetPoint("CENTER", p.quest, "CENTER")
    p.questArt:SetSize(14, 14)
    p.questArt.icon = p.questArt:CreateTexture(nil, "ARTWORK")
    p.questArt.icon:SetAllPoints()
    p.questArt:Hide()
    p.questCount = Style.Text(over, 10, "RIGHT", Plate.MEDIA.font)
    DUI.Palette.Paint(p.questCount, "SetTextColor", Plate.QUEST_COLOR)
    p.questCount:Hide()
    p.marker = p:CreateTexture(nil, "OVERLAY")
    p.marker:SetTexture(Plate.MARKER_SHEET)
    p.marker:SetSize(Plate.MARKER, Plate.MARKER)
    p.marker:Hide()
    -- The arrows and the group focus mark sit on their own frame so a hidden
    -- friendly bar can take them along (Plate.UpdateHurtBar) without fighting their own fades.
    p.arrowHost = CreateFrame("Frame", nil, p)
    p.arrowHost:SetAllPoints(p)
    p.arrows = {}
    for key, turn in pairs(Plate.ARROW_TURN) do
        local a = p.arrowHost:CreateTexture(nil, "OVERLAY")
        a:SetTexture(Plate.ARROW_ART)
        a:SetRotation(turn)
        a:Hide()
        p.arrows[key] = a
    end
    p.focusMark = {}
    for i = 1, 2 do
        local a = p.arrowHost:CreateTexture(nil, "OVERLAY")
        a:SetTexture(Plate.ARROW_ART)
        a:SetRotation(Plate.ARROW_TURN.top)
        a:SetAlpha(0)
        a:Hide()
        p.focusMark[i] = a
    end

    p:SetScript("OnEvent", Plate.OnEvent)
    ns.Minion.Create(p)
    ns.Cast.Create(p)
    ns.Power.Create(p)
    if p.isSample then p.auras = {} else ns.Auras.Create(p) end
    p:Hide()
    return p
end

-- A hidden ring of eight textures around the bar. The glow texture is cut into
-- quarter corners and middle strips; a plain texture is used whole.
local RING_COORDS = {
    TOPLEFT = { 0, 0.5, 0, 0.5 }, TOPRIGHT = { 0.5, 1, 0, 0.5 },
    BOTTOMLEFT = { 0, 0.5, 0.5, 1 }, BOTTOMRIGHT = { 0.5, 1, 0.5, 1 },
    TOP = { 0.5, 0.5, 0, 0.5 }, BOTTOM = { 0.5, 0.5, 0.5, 1 },
    LEFT = { 0, 0.5, 0.5, 0.5 }, RIGHT = { 0.5, 1, 0.5, 0.5 },
}
local RING_SIDES = { TOP = true, BOTTOM = true, LEFT = true, RIGHT = true }

-- parent owns the ring; around is the frame it surrounds (its level decides the
-- ring's: above it for an outline, below for a glow).
function Plate.Ring(parent, around, file, blend, layer)
    local ring = CreateFrame("Frame", nil, parent)
    ring:SetFrameLevel(layer == "OVERLAY" and around:GetFrameLevel() + 2 or math.max(0, around:GetFrameLevel() - 1))
    ring.pieces = {}
    local soft = file == Plate.GLOW
    ring.soft = soft
    for key, tc in pairs(RING_COORDS) do
        -- Sides draw over the corners (they reach into the ends of a curve).
        local tex = ring:CreateTexture(nil, layer, nil, RING_SIDES[key] and 1 or 0)
        tex:SetTexture(file)
        if soft then tex:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
        tex:SetBlendMode(blend)
        ring.pieces[key] = tex
    end
    ring:Hide()
    return ring
end

-- The leading gleam: a soft warm light with a short tail riding the front of each
-- edge as the outline draws on (and off). It fades in at once and out as the
-- angled end closes. Shown only during the sweep.
Plate.GLEAM = { width = 20, height = 8, tail = 22, color = { 1, 0.95, 0.85 }, alpha = 0.9, tailAlpha = 0.55 }
local gleamTail
function Plate.AddGleam(ring)
    local G = Plate.GLEAM
    local c = G.color
    if not gleamTail and CreateColor then
        gleamTail = { CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], G.tailAlpha) }
    end
    ring.gleams = {}
    for _, key in ipairs({ "TOP", "BOTTOM" }) do
        local tail = ring:CreateTexture(nil, "OVERLAY", nil, 2)
        tail:SetTexture(Plate.LINE)
        tail:SetBlendMode("ADD")
        if gleamTail then tail:SetGradient("HORIZONTAL", gleamTail[1], gleamTail[2]) end
        tail:Hide()
        local blob = ring:CreateTexture(nil, "OVERLAY", nil, 3)
        blob:SetTexture(Plate.GLOW)
        blob:SetBlendMode("ADD")
        DUI.Palette.Paint(blob, "SetVertexColor", c, 1)
        blob:Hide()
        ring.gleams[key] = { tail = tail, blob = blob }
    end
end

-- Hung on the edges' right ends, so they ride along as the edges grow.
local function hangGleams(ring)
    local G = Plate.GLEAM
    for key, gl in pairs(ring.gleams or {}) do
        local edge = ring.pieces[key]
        gl.blob:ClearAllPoints()
        gl.blob:SetPoint("CENTER", edge, "RIGHT", 0, 0)
        gl.blob:SetSize(G.width, G.height)
        gl.tail:ClearAllPoints()
        gl.tail:SetPoint("TOPRIGHT", edge, "TOPRIGHT", 0, 0)
        gl.tail:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT", 0, 0)
    end
end

-- One edge's gleam at strength a, its edge drawn `width` far. The tail is never
-- longer than that, or it would poke out past the plate's left end as the sweep starts.
local function stepGleam(gl, a, width)
    local tail = math.max(0.001, math.min(Plate.GLEAM.tail, width))
    if gl.tailWidth ~= tail then
        gl.tailWidth = tail
        gl.tail:SetWidth(tail)
    end
    if gl.alpha == a then return end
    gl.alpha = a
    gl.blob:SetAlpha(a)
    gl.tail:SetAlpha(a)
    if gl.lit == (a > 0) then return end
    gl.lit = a > 0
    gl.blob:SetShown(gl.lit)
    gl.tail:SetShown(gl.lit)
end

local function hideGleams(ring)
    for _, gl in pairs(ring.gleams or {}) do
        gl.alpha, gl.lit = nil, nil
        gl.blob:Hide()
        gl.tail:Hide()
    end
end

-- Lays a ring around a frame, depth deep: corners out from its corners, sides along
-- its edges. The right end may be angled: topCut and bottomCut are how far in from
-- the frame's right edge that end is at the top and bottom (a health bar's cut
-- starts at its top corner, so 0 and cut; the cast bar under it continues the
-- line further down). Top and bottom stop where the angle starts and the right
-- side leans with it (its corners moved in by the cut), so the ring follows the
-- real outline.
-- radius (outline only): the border's corner curve. A square end's corners become
-- curved pieces around it (an angled end's stay sharp like the border's);
-- ring.round records which.
function Plate.LayoutRing(ring, frame, depth, topCut, bottomCut, radius, leftTop, leftBottom)
    topCut, bottomCut = topCut or 0, bottomCut or 0
    leftTop, leftBottom = leftTop or 0, leftBottom or 0
    local e = ring.pieces
    local angled = topCut ~= 0 or bottomCut ~= 0
    local leftAngled = leftTop ~= 0 or leftBottom ~= 0
    local function curve(key)
        if not radius or radius <= 0 then return 0 end
        if (angled and key:find("RIGHT")) or (leftAngled and key:find("LEFT")) then return 0 end
        return radius
    end
    ring.round = ring.round or {}
    local function corner(key, x, y, dx)
        local t, r = e[key], curve(key)
        t:ClearAllPoints()
        t:SetSize(depth + r, depth + r)
        t:SetPoint(key, frame, key, x * depth + (dx or 0), y * depth)
        if radius then Style.RingCorner(t, key, r, Plate.LINE) end
        ring.round[key] = r > 0
    end
    corner("TOPLEFT", -1, 1, leftTop)
    corner("TOPRIGHT", 1, 1, -topCut)
    corner("BOTTOMLEFT", -1, -1, leftBottom)
    corner("BOTTOMRIGHT", 1, -1, -bottomCut)
    -- Sides start a little inside the corner curves. A curve's ends fade (its edge is
    -- soft, the line's isn't), which showed as a step where they met. A quarter of the
    -- way in, the curve is still within a fifth of a pixel of the straight line (at
    -- the default rounding), so the overlap doesn't show.
    local rl, rr = curve("TOPLEFT") * 0.75, curve("TOPRIGHT") * 0.75
    ring.edges = { frame = frame, topStart = leftTop + rl, bottomStart = leftBottom + rl,
                   topEnd = topCut + rr, bottomEnd = bottomCut + rr,
                   topCut = topCut, bottomCut = bottomCut, depth = depth, r = curve("TOPRIGHT") }
    e.TOP:ClearAllPoints()
    e.TOP:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", leftTop + rl, 0)
    e.TOP:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -topCut - rr, 0)
    e.TOP:SetHeight(depth)
    e.BOTTOM:ClearAllPoints()
    e.BOTTOM:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", leftBottom + rl, 0)
    e.BOTTOM:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -bottomCut - rr, 0)
    e.BOTTOM:SetHeight(depth)
    e.LEFT:ClearAllPoints()
    e.LEFT:SetPoint("TOPRIGHT", frame, "TOPLEFT", leftTop, -rl)
    e.LEFT:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", leftTop, rl)
    e.LEFT:SetWidth(depth)
    -- The left side leans the same way: its lower corners moved along the cut.
    local leftLean = leftBottom - leftTop
    if e.LEFT.SetVertexOffset then
        DUI.SafeCall(e.LEFT.SetVertexOffset, e.LEFT, 2, leftLean, 0)
        DUI.SafeCall(e.LEFT.SetVertexOffset, e.LEFT, 4, leftLean, 0)
    end
    e.RIGHT:ClearAllPoints()
    e.RIGHT:SetPoint("TOPLEFT", frame, "TOPRIGHT", -topCut, -rr)
    e.RIGHT:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", -topCut, rr)
    e.RIGHT:SetWidth(depth)
    -- Lean the right side with the angle: move its two lower corners in by the rest
    -- of the cut.
    local lean = bottomCut - topCut
    if e.RIGHT.SetVertexOffset then
        DUI.SafeCall(e.RIGHT.SetVertexOffset, e.RIGHT, 2, -lean, 0)   -- lower left
        DUI.SafeCall(e.RIGHT.SetVertexOffset, e.RIGHT, 4, -lean, 0)   -- lower right
    end
    -- A sweep in progress keeps its position (a target switch re-lays out the plate
    -- just after the sweep starts).
    if ring.wipeDir and Plate.WipeStep then Plate.WipeStep(ring, ring.wipeP or 0) end
end

-- The target and threat marks round the health bar, following both its ends
-- (p.ends, set by Plate.Layout).
function Plate.LayoutMarks(p)
    local e = p.ends or {}
    local rT, rB, lT, lB = e.rT or 0, e.rB or 0, e.lT or 0, e.lB or 0
    Plate.LayoutRing(p.glow, p.hp, Plate.GLOW_REACH, rT, rB, nil, lT, lB)
    Plate.LayoutRing(p.outline, p.hp, Pixel.Px(p.hp, Plate.OUTLINE_PX), rT, rB, p.body.radius, lT, lB)
    Plate.LayoutRing(p.threatGlow, p.hp, Plate.GLOW_REACH, rT, rB, nil, lT, lB)
    ns.Cues.LayoutFocus(p)
end

-- A plate's scale: the UI scale times the Scale setting, times its size group's
-- zoom (Target: on your target, Others: on the rest while you have a target), set
-- in one step. It ignores the game plate's own scale. The game shrinks
-- "simplified" plates (minions, totems, minor mobs, friendlies:
-- nameplateSimplifiedScale, 0.3) and the target's (nameplateSelectedScale), and
-- Manager.ApplyScales pins its scales to 1 so its frames never resize underneath.
-- No glide: SetScale re-lays out the whole plate, and gliding through the sizes
-- (up to 60 a second) made target switches costly and slowed the game over time. The stacking box keeps its own fixed size (Layout).
local function setScale(p, v)
    if p.scaleSet == v then return end
    p.scaleSet = v
    p:SetScale(v)
end

-- Plate size by threat (threatSize): each threat state is a size group of its
-- own, a zoom only (width and height stay), so a state change is one SetScale on
-- that plate and never a new layout.
Plate.THREAT_SIZE_KEY = { aggro = "threatSizeAggro", warn = "threatSizeWarn", lost = "threatSizeLost" }
local threatGroups = {}

-- The settings of a size group ("target", "others", a threat state, or nil).
function Plate.SizeGroup(c, group)
    if not group then return nil end
    local key = Plate.THREAT_SIZE_KEY[group]
    if key then
        local g = threatGroups[group]
        if not g then
            g = {}
            threatGroups[group] = g
        end
        g.scale = tonumber(c[key]) or 1
        return g
    end
    local t = c[group]
    return type(t) == "table" and t or nil
end

-- The threat state this plate is sized by, or nil. Enemies with a bar only (pets
-- and totems keep their badge size).
function Plate.UpdateThreatSize(p)
    local state
    if cfg().threatSize == true and p.unit and not (p.friendly or p.isSample or p.minion or p.minionBar) then
        state = Plate.ThreatStateOf(p.unit)
    end
    if state == p.threatSize then return end
    p.threatSize = state
    if ns.Manager and ns.Manager.Resize then ns.Manager.Resize(p) end
end

function Plate.ApplyScale(p)
    if p.isSample then return end -- the preview fits itself to its space (Sample.lua)
    local c = cfg()
    local group = Plate.SizeGroup(c, p.sizeGroup)
    local zoom = group and group.scale or 1
    setScale(p, UIParent:GetEffectiveScale() * (c.scale or 1) * zoom)
end

-- Attaches to the game's plate, the bar centered on it. The game's plate is sized
-- to the bar (Manager.ApplySize) and sits on the unit, so the bar sits just over
-- the unit and the game's damage numbers (drawn under all UI) rise above it. The
-- game's own taller plate put its center, and the bar, up where they start. The
-- Height setting offsets it from there.
function Plate.Anchor(p)
    local nameplate = p.nameplate
    if not nameplate then return end
    p:ClearAllPoints()
    p:SetPoint("CENTER", nameplate, "CENTER", 0, cfg().offsetY or 0)
end

function Plate.Attach(p, nameplate)
    p.nameplate = nameplate
    if p:GetParent() ~= nameplate then p:SetParent(nameplate) end
    Plate.Anchor(p)
end

-- The frame the game uses to keep this plate apart from others belongs to the
-- game's plate, not to this one (Manager.StackFrame): it sits on that plate and
-- is pinned to it for good, as Platynator's is, so no game plate is ever spaced
-- by a frame that has moved on to another. This plate only gives it its size
-- and height while it's there (p.stack). Placed on every attach, since Layout
-- returns early for a plate that looks the same.
-- Every game plate is handed its stacking frame, whether the game stacks that
-- kind of plate or not. /dui platefix can try the plates spaced by themselves.
function Plate.NoStack()
    local M = ns.Manager
    return M ~= nil and M.fixWithout == "stack"
end

function Plate.PlaceStack(p)
    local np, M = p.nameplate, ns.Manager
    if type(np) ~= "table" or p.isSample or not M then return end
    local s = M.StackFrame(np)
    p.stack = s
    if not s then return end
    if Plate.NoStack() then
        s:Hide()
        if np.SetStackingBoundsFrame then DUI.SafeCall(np.SetStackingBoundsFrame, np, np) end
        return
    end
    -- Only what changed is set: every new size makes the game space its plates again.
    local scale, w, h, y = p.stackScale or 1, p.stackW or 1, p.stackH or 1, p.stackY or 0
    if s.scale ~= scale then
        s.scale = scale
        s:SetScale(scale)
    end
    if s.w ~= w or s.h ~= h then
        s.w, s.h = w, h
        s:SetSize(w, h)
    end
    if s.y ~= y then
        s.y = y
        s:ClearAllPoints()
        s:SetPoint("CENTER", np, "CENTER", 0, y)
    end
    s:Show()
    if np.SetStackingBoundsFrame then DUI.SafeCall(np.SetStackingBoundsFrame, np, s) end
end

-- ---------------------------------------------------------------------
-- Layout
-- ---------------------------------------------------------------------

-- p.sizeGroup ("target", "others", a threat state, or nil for normal size) picks
-- the width and height multipliers, set by Manager.UpdateTargets.
-- Plate.gen is bumped when settings or style change (Manager.Refresh); a plate
-- already laid out for the same size, kind and settings is left alone.
Plate.gen = 0

-- How a unit's plate will be laid out, asked before it has one, and whether a
-- spare is laid out that way already (Manager.Take). A pet or totem never finds
-- one: its plate is always laid out again (Minion.Clear).
local asks = {}
function Plate.ShapeFor(unit)
    asks.unit, asks.friendly, asks.object = unit, Plate.IsFriendly(unit), Plate.IsObject(unit)
    local c = Plate.Cfg(asks)
    asks.nameOnly, asks.kind = Plate.NameOnly(asks, c), ns.Minion.Is(asks, c)
    asks.w, asks.h, asks.nameSize = c.width, c.height, Plate.NameSize(asks, c)
    return asks
end

function Plate.HasShape(p, s)
    local L = p.laid
    return L ~= nil and L.gen == Plate.gen and L.friendly == s.friendly and L.nameOnly == s.nameOnly
        and L.minion == s.kind and L.w == s.w and L.h == s.h and L.nameSize == s.nameSize
end

function Plate.Layout(p)
    local c = Plate.Cfg(p)
    local friendly = p.friendly
    local group = Plate.SizeGroup(c, p.sizeGroup)
    Plate.ApplyScale(p)
    Plate.Anchor(p)
    local nameOnly = Plate.NameOnly(p, c)
    if p.unit then Plate.ListenBar(p, nameOnly) end
    -- Enemy pet or totem: a round badge instead of the bar and name, or a slim bar
    -- with its portrait.
    local kind = ns.Minion.Is(p, c)
    local minion = kind == "badge"
    local slim = kind == "bar"
    p.minion, p.minionBar = minion, slim
    local w = c.width * (group and group.width or 1)
    local h = c.height * (group and group.height or 1)
    if slim then
        w = math.floor(w * ns.Minion.BAR_W + 0.5)
        h = math.max(4, math.floor(h * ns.Minion.BAR_H + 0.5))
    end
    -- Nothing that affects the shape changed (a reused plate for another unit of the
    -- same kind, a target switch that only zooms), so no new layout. Laying out a
    -- plate redraws its borders, and in a crowd plates come and go every time the
    -- camera turns. Pixel sizes stay at the normal size, as a gliding zoom always
    -- left them.
    local base = UIParent:GetEffectiveScale() * (c.scale or 1)
    local nameSize = Plate.NameSize(p, c)
    local L = p.laid
    if L and L.gen == Plate.gen and L.w == w and L.h == h and L.nameOnly == nameOnly
        and L.friendly == friendly and L.base == base and L.minion == kind and L.nameSize == nameSize then
        Plate.RefreshExecuteSpell(p)
        return
    end
    L = L or {}
    p.laid = L
    L.gen, L.w, L.h, L.nameOnly, L.friendly, L.base = Plate.gen, w, h, nameOnly, friendly, base
    L.nameSize = nameSize
    L.minion = kind
    local hp = p.hp
    hp:ClearAllPoints()
    hp:SetPoint("CENTER", p, "CENTER", 0, 0)
    hp:SetSize(w, h)
    hp:SetShown(not nameOnly and not minion)
    p.name:SetShown(not minion and Plate.NameShown(p, c))
    ns.Minion.Layout(p, c, kind, h)
    -- Keep the usual border, but leave at least one physical pixel for health.
    -- A repaint can change the pixel size even when the layout height is unchanged.
    if p.shellH ~= h then
        p.shellH = h
        p.body.opts.borderPx = function(px)
            local heightPx = h / Pixel.Unit(hp)
            local maxBorder = math.max(0, math.floor((heightPx - 1) / 2))
            return math.min(Plate.BORDER(px, h), maxBorder)
        end
    end
    local leftEnd, rightEnd = Plate.EndsOf(c, friendly)
    local cut = (leftEnd or rightEnd) and Pixel.Snap(hp, h * Plate.Slant(c)) or 0
    local ends = p.ends or {}
    p.ends = ends
    ends.left, ends.right, ends.cut = leftEnd, rightEnd, cut
    local rT, rB = endCuts(rightEnd, cut)
    local lT, lB = endCuts(leftEnd, cut)
    ends.rT, ends.rB, ends.lT, ends.lB = rT, rB, lT, lB
    ns.Body.Layout(p.body, rT, rB, lT, lB)
    local T = p.body.T
    -- Fill inside the border, its moving edge leaning with the right end (its one
    -- mask) and an angled left end cut by one more, on the layers over it too. The
    -- background and mouseover light are leaned without a mask.
    local clips = p.leftClips
    if not clips then
        clips = { p.dotVeil.bar:GetStatusBarTexture(), p.dotVeil.wedge }
        for _, tex in pairs(p.classLayers or {}) do clips[#clips + 1] = tex end
        p.leftClips = clips
    end
    local reverse = c.reverseFill == true
    p.health:SetReverseFill(reverse)
    local fillCut, fillUnder, leftCut, leftUnder = ns.Body.FitBar(p.body, p.health, { p.hover }, clips, reverse)
    ends.leftCut, ends.leftUnder = leftCut, leftUnder
    ends.rightCut, ends.rightUnder = fillCut, fillUnder
    if reverse then fillCut, fillUnder = leftCut, leftUnder end
    local lead, back = reverse and "LEFT" or "RIGHT", reverse and "RIGHT" or "LEFT"
    Plate.BackAlpha(p.health)
    Plate.LayoutMarks(p)
    -- Heals, then a shield, starting where the health fill (or the previous bar)
    -- ends, their moving edges leaning like the fill's. Each is as wide as the whole
    -- health bar so an amount draws at the same scale as health; the heal
    -- calculator keeps them inside the missing health (Plate.UpdatePrediction).
    local anchor = p.health:GetStatusBarTexture()
    local full = p.health:GetWidth()
    for _, key in ipairs({ "heals", "absorbs" }) do
        local s = p[key]
        s:ClearAllPoints()
        s:SetReverseFill(reverse)
        s:SetPoint("TOP" .. back, anchor, "TOP" .. lead, 0, 0)
        s:SetPoint("BOTTOM" .. back, anchor, "BOTTOM" .. lead, 0, 0)
        s:SetWidth(full)
        Style.AngleFill(s, fillCut > 0 and (reverse and "left" or "right") or nil, fillCut, fillUnder)
        anchor = s:GetStatusBarTexture()
    end
    -- Your DoTs' veil from the fill's moving edge back, and the skull's size (placed
    -- by Plate.PlaceSpots, past the bar's right end by default).
    DUI.Dots.LayoutVeil(p.dotVeil, p.health, reverse)
    DUI.Dots.TintVeil(p.dotVeil, DUI.Dots.Tint())
    DUI.Dots.SizeSkull(p.dotSkull, math.max(10, math.floor(h * 0.9 + 0.5)))
    Plate.LayoutExecute(p, not (nameOnly or kind))

    p.percent:SetShown(c.percent and not nameOnly and not kind)
    local hs = c.healthSize or 0
    Style.SetTextSize(p.percent, hs > 0 and hs or math.max(8, math.floor(h * 0.8 + 0.5)))
    p.level:SetShown(c.level and not nameOnly and not kind)
    Plate.LayoutDragon(p, h, c.eliteDragon ~= false and not friendly and not nameOnly and not kind)
    local ls = c.levelSize or 0
    Style.SetTextSize(p.level, ls > 0 and ls or math.max(8, math.floor(h * 0.8 + 0.5)))
    p.threatPctOn = c.threatPct == true and not friendly and not nameOnly and not kind
    local ts = c.threatPctSize or 0
    Style.SetTextSize(p.threatPct, ts > 0 and ts or math.max(8, math.floor(h * 0.8 + 0.5)))
    if not p.threatPctOn then p.threatPct:Hide() end
    p.mobTargetOn = c.mobTarget == true and not friendly and not nameOnly and not kind
    Style.SetTextSize(p.mobTarget, Plate.MobTargetSize(p, c))
    if not p.mobTargetOn then p.mobTarget:Hide() end

    Style.SetTextSize(p.name, nameSize)
    Style.SetTextSize(p.nameEdge, nameSize)
    Plate.SizeSub(p, c)
    local qs = math.max(10, math.floor(h * 1.1 + 0.5))
    Style.SetTextSize(p.quest, qs)
    p.questArt:SetSize(qs, qs)
    Style.SetTextSize(p.questCount, math.max(8, math.floor(h * 0.8 + 0.5)))

    -- Stacking spaces plates by everything they draw: the name (and the line under it)
    -- down to the cast bar, following the name above or below the bar.
    local nameSpot, _, _, nameY = Plate.SpotOf(p, "name")
    if nameOnly then nameSpot, nameY = "above", 0 end
    local over, under = Plate.ABOVE[nameSpot], nameSpot == "below"
    local nameRoom = nameSize + Plate.NAME_GAP
    -- Space for the power bar while its setting is on (shown or not).
    local powerRoom = ns.Power.Room(c)
    local castRoom = ns.Cast.GAP + c.castHeight + powerRoom
    -- Either line can show up on this plate later, so reserve room for the larger.
    local subRoom = math.max(c.guild and Plate.SubSize(c) or 0, c.role and Plate.SubSize(c, true) or 0)
    if subRoom > 0 then subRoom = subRoom + 1 end
    -- The stacking box keeps the plate's normal size, never the target zoom, with
    -- its own scale and size and one anchor. Pinned to the bar's corners it would
    -- resize with every plate on a target switch, and the game would restack them
    -- all, sliding plates around for seconds in a crowd.
    local nameBlock = nameSize + subRoom + Plate.NAME_GAP
    local top, bottom = (over and nameBlock or 0) + 4, c.castHeight + 4 + powerRoom + (under and nameBlock or 0)
    -- It takes the game plate's scale, as EllesmereUI's does, instead of a copy of
    -- the UI scale: alt-tab can change that for a moment, and a copy taken then
    -- stayed wrong, so the game stacked every plate by a box of the wrong size.
    p.stackScale = cfg().scale or 1
    p.stackW, p.stackH = w, h + top + bottom
    p.stackY = (cfg().offsetY or 0) + (top - bottom) / 2
    Plate.PlaceStack(p)
    p.hpCut = cut
    -- Power bar first, since the cast bar drops below it.
    if p.powerOn then ns.Power.Layout(p) end
    ns.Cast.Layout(p)
    ns.Auras.Layout(p)
    local ms = c.markerSize or Plate.MARKER
    p.marker:SetSize(ms, ms)
    -- Last: the name, marks and aura rows around the bar at its new size.
    p.spotsStale = true
    Plate.PlaceSpots(p)
end

-- ---------------------------------------------------------------------
-- What it shows
-- ---------------------------------------------------------------------

-- The bar's range: set on plate setup and UNIT_MAXHEALTH only, not every health
-- event (max health is secret on mobs, so it's passed whole and never compared).
function Plate.UpdateHealthMax(p)
    Style.SetBarRange(p.health, 0, UnitHealthMax(p.unit))
end

-- instant: a freshly set up plate (its range is set too, the fill snaps).
function Plate.UpdateHealth(p, instant)
    local u, c = p.unit, Plate.Cfg(p)
    if instant then Plate.UpdateHealthMax(p) end
    Style.SetBarValue(p.health, UnitHealth(u), instant)
    -- The gradient follows health, unless a threat color is showing.
    if c.healthColor == "gradient" and not p.threatColored and not p.kindColored and not p.tapped
        and not Plate.Owned("healthFill") then
        DUI.Health.ApplyGradient(p.health, u)
    end
    if p.percent:IsShown() then DUI.Health.Write(p.percent, c.healthFormat or "percent", u, c.percentSign ~= false) end
    -- The skull compares against current health, so feed it again, but only while
    -- something of your DoTs shows (~1,000 health events a second in a fight).
    if p.dotVeil:IsShown() or p.dotSkull:IsShown() then Plate.UpdateDots(p) end
    if p.execOn then Plate.UpdateExecute(p) end
    if p.friendly or p.hurtHeld then Plate.UpdateHurtBar(p, c) end
end

local function amount(fn, u)
    if type(fn) ~= "function" then return 0 end
    local ok, v = pcall(fn, u)
    if not ok or type(v) == "nil" then return 0 end
    return v
end

-- The plate's heal prediction calculator, filled for its unit, or nil when the
-- client has none. Heals and shields are both held to the missing health, so
-- neither runs past the end of the bar. One per plate, made the first time.
local function filledCalc(p, u)
    if type(CreateUnitHealPredictionCalculator) ~= "function" or type(UnitGetDetailedHealPrediction) ~= "function" then
        return nil
    end
    local calc = p.healCalc
    if not calc then
        local ok, made = pcall(CreateUnitHealPredictionCalculator)
        if not ok or not made then return nil end
        calc = made
        local mode = Enum.UnitDamageAbsorbClampMode and Enum.UnitDamageAbsorbClampMode.MissingHealth
        if type(mode) == "number" and calc.SetDamageAbsorbClampMode then DUI.SafeCall(calc.SetDamageAbsorbClampMode, calc, mode) end
        local heal = Enum.UnitIncomingHealClampMode and Enum.UnitIncomingHealClampMode.MissingHealth
        if type(heal) == "number" and calc.SetIncomingHealClampMode then DUI.SafeCall(calc.SetIncomingHealClampMode, calc, heal) end
        if calc.SetIncomingHealOverflowPercent then DUI.SafeCall(calc.SetIncomingHealOverflowPercent, calc, 1) end
        p.healCalc = calc
    end
    if not pcall(UnitGetDetailedHealPrediction, u, nil, calc) then return nil end
    return calc
end

local function fromCalc(calc, method)
    if not (calc and calc[method]) then return nil end
    local ok, v = pcall(calc[method], calc)
    if ok then return v end
end

-- Incoming heals and absorb shield: whole amounts (maybe secret) go straight into
-- the bars, never compared or tested. This runs on every prediction event of
-- every plate, so no tables, show/hide only when the setting changes, and
-- nothing is read for a bar that's off.
function Plate.UpdatePrediction(p)
    local u = p.unit
    local c = cfg()
    local heals, absorbs = c.predictHeals == true, c.predictAbsorbs == true
    if p.healsOn ~= heals then p.healsOn = heals; p.heals:SetShown(heals) end
    if p.absorbsOn ~= absorbs then p.absorbsOn = absorbs; p.absorbs:SetShown(absorbs) end
    if not (heals or absorbs) then return end
    local max = UnitHealthMax(u)
    local calc = filledCalc(p, u)
    if heals then
        local v = fromCalc(calc, "GetIncomingHeals")
        if type(v) == "nil" then v = amount(UnitGetIncomingHeals, u) end
        p.heals:SetMinMaxValues(0, max)
        p.heals:SetValue(v)
    end
    if absorbs then
        local v = fromCalc(calc, "GetDamageAbsorbs")
        if type(v) == "nil" then v = amount(UnitGetTotalAbsorbs, u) end
        p.absorbs:SetMinMaxValues(0, max)
        p.absorbs:SetValue(v)
    end
end

-- ---------------------------------------------------------------------
-- Execute range
-- ---------------------------------------------------------------------

-- A band over the bar's low end as wide as the execute %, a line at its edge, and
-- a lit copy of the band that lights once the unit is in range. Health is secret
-- on every mob, so the client evaluates it through a curve (1 at or under the %,
-- 0 above) and that result becomes the lit piece's alpha. The lit band sits on its
-- own frame (e.hot) so the "pulse" style can animate that frame's alpha while the
-- curve drives the band's.
function Plate.NewExecute(bar)
    local e = CreateFrame("Frame", nil, bar)
    e:SetAllPoints(bar)
    e:SetFrameLevel(bar:GetFrameLevel() + 2)
    e.hot = CreateFrame("Frame", nil, e)
    e.hot:SetAllPoints(e)
    e.band = e:CreateTexture(nil, "ARTWORK")
    e.lit = e.hot:CreateTexture(nil, "ARTWORK", nil, 1)
    e.line = e:CreateTexture(nil, "OVERLAY")
    for _, t in ipairs({ e.band, e.lit, e.line }) do t:SetTexture(Plate.LINE) end
    e.lit:SetAlpha(0)
    -- The spark rides the line, over everything on the bar, and breathes with the
    -- band (it sits on e.hot).
    e.spark = e.hot:CreateTexture(nil, "OVERLAY", nil, 2)
    e.spark:SetTexture(Plate.GLOW, "CLAMP", "CLAMP")
    e.spark:SetBlendMode("ADD")
    e.spark:SetAlpha(0)
    e.spark:Hide()
    e.pulse = e.hot:CreateAnimationGroup()
    e.pulseAnim = e.pulse:CreateAnimation("Alpha")
    e.pulseAnim:SetFromAlpha(1)
    e.pulseAnim:SetToAlpha(Plate.EXECUTE_PULSE.low)
    e.pulseAnim:SetDuration(Plate.EXECUTE_PULSE.time)
    e.pulse:SetLooping("BOUNCE")
    e:Hide()
    return e
end

-- "Whole bar": a light over the health fill itself, clipped to its shape (every
-- mask the fill wears, its angled left end too, like the threat light). Created
-- on first use.
function Plate.ExecuteFill(p)
    local e = p.exec
    if not e.fill then
        local bar = p.health
        e.fill = bar:CreateTexture(nil, "ARTWORK", nil, 4)
        Style.FollowFill(bar, e.fill)
        Style.SameMasks(e.fill, bar:GetStatusBarTexture())
        e.fill:SetAlpha(0)
    end
    return e.fill
end

-- Execute color: the accent (its pair for a gradient accent, read at paint time)
-- or the player's own. fade: from transparent at the bar's low end to full at the line.
function Plate.ExecuteColors(c)
    if c.executeAccent ~= false then
        local lo, hi = Style.AccentPair()
        if lo then return lo, hi end
        local r, g, b = Style.Accent()
        lo = { r, g, b }
        return lo, lo
    end
    local own = type(c.executeColor) == "table" and c.executeColor or ns.DEFAULTS.executeColor
    return own, own
end

function Plate.PaintExecute(tex, alpha, c, fade)
    local lo, hi = Plate.ExecuteColors(c)
    if (fade or lo ~= hi) and tex.SetGradient and CreateColor then
        tex:SetVertexColor(1, 1, 1, alpha)
        local lowAlpha, highAlpha = fade and 0 or alpha, alpha
        if c.reverseFill == true then
            lo, hi = hi, lo
            lowAlpha, highAlpha = highAlpha, lowAlpha
        end
        Style.Gradient(tex, "HORIZONTAL", lo[1], lo[2], lo[3], lowAlpha, hi[1], hi[2], hi[3], highAlpha)
        return
    end
    DUI.Palette.Paint(tex, "SetVertexColor", lo, alpha)
end

-- Your finisher's spell id for "auto": your class's, if it always counts or you
-- know a rank (the highest known), or nil. Kept until your spells change.
local finisher, finisherRead = nil, false
function Plate.ExecuteSpell()
    if finisherRead then return finisher end
    finisherRead, finisher = true, nil
    local _, token = UnitClass("player")
    local list = type(token) == "string" and not isSecret(token) and Plate.EXECUTE_CLASSES[token]
    if not list then return nil end
    local book = C_SpellBook
    if type(book) == "table" and type(book.IsSpellKnown) == "function" then
        for i = #list, 1, -1 do
            local ok, yes = pcall(book.IsSpellKnown, list[i])
            if ok and yes == true then
                finisher = list[i]
                -- A retail talent can put another spell in its place.
                local swap = DUI.IS_RETAIL and plain(C_Spell and C_Spell.GetOverrideSpell, finisher)
                if type(swap) == "number" and swap > 0 then finisher = swap end
                return finisher
            end
        end
    end
    if list.always then finisher = list[1] end
    return finisher
end

local function setExecuteIcon(f, spell)
    local id = spell or Plate.EXECUTE_ICON
    local tex = type(C_Spell) == "table" and type(C_Spell.GetSpellTexture) == "function"
        and C_Spell.GetSpellTexture(id) or nil
    f.icon:SetTexture(tex or "Interface\\Icons\\INV_Sword_48")
end

-- Brings one plate's execute piece up to date with the finisher you know now.
-- A plate kept aside while your spells changed catches up when it is laid out.
function Plate.RefreshExecuteSpell(p)
    local laid = p.laid
    local now = finisher
    if not laid or p.execSpell == now then return end
    local show = not (laid.nameOnly or laid.minion)
    local on = show and Plate.ExecutePct(p) ~= nil
    if on ~= (p.execOn == true) then
        local hadIcon = p.execIconOn
        Plate.LayoutExecute(p, show)
        if hadIcon ~= p.execIconOn then
            p.spotsStale = true
            Plate.PlaceSpots(p)
        end
    elseif p.execIconOn then
        setExecuteIcon(p.execIcon, now)
    end
    p.execSpell = now
end

-- Spells learned: a new rank only changes the execute piece, so only that is
-- redone on the plates that are up, never a whole new layout.
function Plate.ExecuteSpellsChanged()
    local was = finisher
    finisherRead = false
    if Plate.ExecuteSpell() == was or not ns.Manager or not ns.cfg or ns.cfg.execute == "off" then return end
    ns.Manager.Each(Plate.RefreshExecuteSpell)
end

-- The execute fraction for this plate (0.2 = 20%), or nil. Enemies only.
function Plate.ExecutePct(p)
    if p.friendly then return nil end
    local c = cfg()
    local mode = c.execute
    if mode == "off" then return nil end
    if mode ~= "on" and not Plate.ExecuteSpell() then return nil end
    local pct = tonumber(c.executePct) or 0.2
    -- "Auto" opens where your finisher does, until you set the slider yourself.
    if mode == "auto" and pct == ns.DEFAULTS.executePct then pct = Plate.EXECUTE_AT[Plate.ExecuteSpell()] or pct end
    return math.max(0.01, math.min(0.99, pct))
end

-- One curve per %: 1 at or under it, 0 above (like Health.FullCurve).
local execCurves = {}
function Plate.ExecuteCurve(pct)
    local c = execCurves[pct]
    if c == nil then
        c = false
        if C_CurveUtil and C_CurveUtil.CreateCurve then
            local ok, made = pcall(C_CurveUtil.CreateCurve)
            if ok and made then
                if Enum.LuaCurveType and made.SetType then DUI.SafeCall(made.SetType, made, Enum.LuaCurveType.Linear) end
                made:AddPoint(0, 1)
                made:AddPoint(pct, 1)
                made:AddPoint(math.min(1, pct + 0.001), 0)
                if pct + 0.001 < 1 then made:AddPoint(1, 0) end
                c = made
            end
        end
        execCurves[pct] = c
    end
    return c
end

-- The "icon" style's piece: your finisher's icon on a black edge, placed past the
-- bar like the DoT skull (Plate.PlaceSpots). Its alpha is the execute curve's.
function Plate.NewExecuteIcon(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.back = f:CreateTexture(nil, "BACKGROUND")
    f.back:SetColorTexture(0, 0, 0, 1)
    f.back:SetAllPoints(f)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    Style.CropIcon(f.icon)
    f:SetAlpha(0)
    f:Hide()
    return f
end

-- The icon's size for a bar this tall.
function Plate.ExecuteIconSize(h)
    return math.max(12, math.floor(h * Plate.EXECUTE_ICON_SIZE + 0.5))
end

-- Sizes and shows the icon for the "icon" style (on), else hides it.
function Plate.LayoutExecuteIcon(p, on, h)
    local f = p.execIcon
    p.execIconOn = on
    if not on then
        f:SetAlpha(0)
        f:Hide()
        return
    end
    local size = Plate.ExecuteIconSize(h)
    f:SetSize(size, size)
    local T = Pixel.Px(f, 1)
    f.icon:ClearAllPoints()
    f.icon:SetPoint("TOPLEFT", f, "TOPLEFT", T, -T)
    f.icon:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -T, T)
    setExecuteIcon(f, Plate.ExecuteSpell())
    f:Show()
end

-- Sizes and paints it (from Plate.Layout). show false: a name-only plate, or an
-- enemy pet or totem.
function Plate.LayoutExecute(p, show)
    local e = p.exec
    local pct = show and Plate.ExecutePct(p) or nil
    p.execOn = pct ~= nil
    local c = cfg()
    local style = c.executeStyle or "band"
    Plate.LayoutExecuteIcon(p, pct ~= nil and style == "icon", p.hp:GetHeight())
    p.execSpell = finisher
    if not pct then
        e:Hide()
        e.pulse:Stop()
        if e.fill then e.fill:Hide() end
        return
    end
    local bar = p.health
    local reverse = c.reverseFill == true
    local origin = reverse and "RIGHT" or "LEFT"
    local x = Pixel.Snap(bar, bar:GetWidth() * pct)
    -- Its right edge leans like the fill's moving edge: top corner at the %,
    -- bottom pulled back. Leaned the other way it read a slant's width past it.
    -- Flipped, the top corner is the one pulled back. Its left end is cut like the
    -- fill's (Body.FitBar), so the band never pokes past an angled left end.
    local side, cut, under = Style.GetFillAngle(bar)
    local lean = side == "right" and cut or side == "left" and -cut or 0
    lean = math.max(-x, math.min(lean, x))
    local ends = p.ends or {}
    local lc = math.min(ends.leftCut or 0, x)
    local ul, ll = ends.leftUnder and lc or 0, ends.leftUnder and 0 or lc
    local ur, lr = under and -lean or 0, under and 0 or -lean
    if reverse then
        local rc = math.min(ends.rightCut or 0, x)
        ul, ll = ur, lr
        ur, lr = ends.rightUnder and -rc or 0, ends.rightUnder and 0 or -rc
    end
    local file, tiled = Plate.ExecuteFile(c)
    local fade = c.executeTexture == "fade"
    for _, t in ipairs({ e.band, e.lit }) do
        t:ClearAllPoints()
        t:SetPoint("TOP" .. origin, bar, "TOP" .. origin, 0, 0)
        t:SetPoint("BOTTOM" .. origin, bar, "BOTTOM" .. origin, 0, 0)
        t:SetWidth(math.max(x, 1))
        Plate.SetExecuteTexture(t, file, tiled)
        ns.Body.Shape(t, ul, ll, ur, lr)
    end
    local l = e.line
    local px = tonumber(c.executeLineSize) or 2
    local offset = reverse and -x or x
    l:ClearAllPoints()
    l:SetPoint("TOP", bar, "TOP" .. origin, offset, 0)
    l:SetPoint("BOTTOM", bar, "BOTTOM" .. origin, offset, 0)
    l:SetWidth(Pixel.Px(bar, math.max(px, 1)))
    if l.SetVertexOffset then
        DUI.SafeCall(l.SetVertexOffset, l, 2, -lean, 0)
        DUI.SafeCall(l.SetVertexOffset, l, 4, -lean, 0)
    end
    l:SetShown(px > 0)
    local strength = tonumber(c.executeStrength) or 0.45
    local lined = style == "line" or style == "icon"
    e.band:SetShown(not lined and c.executeRest ~= false)
    Plate.PaintExecute(e.band, tonumber(c.executeRestStrength) or ns.DEFAULTS.executeRestStrength, c, fade)
    Plate.PaintExecute(e.line, Plate.EXECUTE_LINE, c, false)
    -- The piece that lights: the band or the whole fill; none for "line".
    local hot
    if style == "bar" then
        hot = Plate.ExecuteFill(p)
        Plate.SetExecuteTexture(hot, file, tiled)
        e.lit:Hide()
    elseif not lined then
        hot = e.lit
        if e.fill then e.fill:Hide() end
    else
        e.lit:Hide()
        if e.fill then e.fill:Hide() end
    end
    e.hotTex = hot
    if hot then
        Plate.PaintExecute(hot, strength, c, fade)
        hot:Show()
    elseif style == "icon" then
        e.hotTex = p.execIcon -- the icon lights instead
    end
    -- "pulse": the lit band pulses; motion off holds it still.
    if style == "pulse" and DUI.Motion.On() then
        if not e.pulse:IsPlaying() then e.pulse:Play() end
    else
        e.pulse:Stop()
    end
    -- The extras that light with it, in any style: a glow round the bar and a
    -- spark on the line.
    local h = bar:GetHeight()
    local lights = e.lights or {}
    e.lights = lights
    for i = #lights, 1, -1 do lights[i] = nil end
    if e.hotTex then lights[1] = e.hotTex end
    local _, hi = Plate.ExecuteColors(c)
    if c.executeGlow == true then
        e.glow = e.glow or Plate.Ring(e.hot, p.hp, Plate.GLOW, "ADD", "BACKGROUND")
        local ends = p.ends or {}
        Plate.LayoutRing(e.glow, p.hp, Plate.GLOW_REACH, ends.rT, ends.rB, nil, ends.lT, ends.lB)
        for _, t in pairs(e.glow.pieces) do DUI.Palette.Paint(t, "SetVertexColor", hi, Plate.EXECUTE_GLOW) end
        e.glow:Show()
        lights[#lights + 1] = e.glow
    elseif e.glow then
        e.glow:Hide()
    end
    if c.executeSpark == true then
        local S, sp = Plate.EXECUTE_SPARK, e.spark
        sp:ClearAllPoints()
        sp:SetSize(math.max(6, h * S.width), math.max(8, h * S.height))
        sp:SetPoint("CENTER", bar, origin, offset - lean / 2, 0)
        DUI.Palette.Paint(sp, "SetVertexColor", hi, 1)
        sp:Show()
        lights[#lights + 1] = sp
    else
        e.spark:Hide()
    end
    e.curve = Plate.ExecuteCurve(pct)
    e:Show()
    if p.unit then Plate.UpdateExecute(p) end
end

-- The execute range's fill: the picked bar texture ("bar", its own media slot),
-- one of its own (Plate.EXECUTE_FILES), or plain. Returns the file and whether it tiles.
function Plate.ExecuteFile(c)
    local kind = c.executeTexture
    if kind == "bar" then return Style.BarFile("fill", Plate.MEDIA.bars.execute), false end
    local own = Plate.EXECUTE_FILES[kind]
    if own then return own, Plate.EXECUTE_TILED[kind] == true end
    return Plate.LINE, false
end

function Plate.SetExecuteTexture(t, file, tiled)
    if tiled then
        t:SetTexture(file, "REPEAT", "REPEAT")
    else
        t:SetTexture(file)
    end
    if t.SetHorizTile then
        t:SetHorizTile(tiled)
        t:SetVertTile(tiled)
    end
end

-- Lights it while the unit is in range. The curve's result (maybe secret) goes
-- straight to SetAlpha, never tested.
function Plate.UpdateExecute(p)
    local e = p.exec
    local lights = e.lights
    if not lights or not lights[1] then return end
    local a = 0
    if e.curve and UnitHealthPercent then
        local ok, got = pcall(UnitHealthPercent, p.unit, true, e.curve)
        if ok then a = got end
    end
    for i = 1, #lights do lights[i]:SetAlpha(a) end
end

-- Your DoTs on this plate's unit (DUI.Dots): enemies only, each piece by its switch.
function Plate.UpdateDots(p)
    local c = cfg()
    local tint, skull = c.dotTint ~= false, c.dotSkull ~= false
    if p.friendly or not p.unit or not (tint or skull) then
        p.dotVeil:Hide()
        p.dotSkull:Hide()
        return
    end
    DUI.Dots.Paint(p.unit, tint and p.dotVeil or nil, skull and p.dotSkull or nil)
    if not tint then p.dotVeil:Hide() end
    if not skull then p.dotSkull:Hide() end
end

-- Class color for players, reaction color for everyone else.
function Plate.BaseColor(u)
    if plain(UnitIsPlayer, u) == true then
        local _, token = UnitClass(u)
        return Style.ClassColor(token)
    end
    return Style.ReactionColor(UnitReaction(u, "player"))
end

-- An enemy's own bar color (enemyPlayerBar/bossBar/rareBar/questBar/casterBar on):
-- "player" for a player you can attack, "boss", "rare", "quest" or "caster" for an
-- NPC, or nil. Never minions or friendly plates. Classification, UnitIsBossMob and power type stay plain in
-- combat; a secret or missing answer counts as no. A quest mob is one the quest
-- mark's tooltip read found (p.questUnit, Plate.UpdateQuest). c: the plate's
-- settings (Plate.Cfg).
Plate.KIND_COLOR = { player = "enemyPlayerColor", boss = "bossColor", rare = "rareColor", quest = "questColor",
                     caster = "casterColor" }
Plate.RARE = { rare = true, rareelite = true }
function Plate.MobKind(p, c)
    if p.friendly or p.minion or not p.unit then return nil end
    if not (c.enemyPlayerBar or c.bossBar or c.rareBar or c.questBar or c.casterBar) then return nil end
    local u = p.unit
    if plain(UnitIsPlayer, u) == true then return c.enemyPlayerBar and "player" or nil end
    local class = plain(UnitClassification, u)
    if c.bossBar and (class == "worldboss" or plain(UnitIsBossMob, u) == true) then return "boss" end
    if c.rareBar and Plate.RARE[class or ""] then return "rare" end
    if c.questBar and p.questUnit then return "quest" end
    -- Enum.PowerType.Mana is 0.
    if c.casterBar and plain(UnitPowerType, u) == 0 then return "caster" end
    return nil
end

-- In battlegrounds the game hides enemy players' class (secret), so the bar's
-- class layers carry the color (DUI.Gradients, hidden classes).
Plate.CLASS_IDS = DUI.Gradients.CLASS_IDS

-- Whether the game hides a player's class: true plus the (secret) class id, else
-- false. Never test the id itself.
function Plate.HiddenClass(u)
    if plain(UnitIsPlayer, u) ~= true then return false end
    local id = DUI.Gradients.HiddenClassID(u)
    if type(id) == "nil" then return false end
    return true, id
end

-- Shows the class layers for a hidden class id in mode "class" (flat) or
-- "classGradient"; mode nil hides them.
function Plate.PaintClassLayers(p, id, mode)
    DUI.Gradients.PaintClassLayers(p.classLayers, id, mode)
end

-- Text can't use the sprite trick, so for a hidden class the name and guild line
-- are selected by position: one copy of each per class, in that class's colors,
-- inside its own clip window. The windows sit side by side CLASS_SLOT apart, hung
-- off the end of an invisible bar whose value is the secret class id (bars accept
-- secrets; the heal bars hang off a secret health fill the same way), so only the
-- unit's own class's window lands over the name.
Plate.CLASS_SLOT = 1000 -- window width: wider than any name
Plate.CLASS_SLOT_H = 400 -- window height: covers the name and guild line wherever they sit
Plate.CLASS_MAX = DUI.ForGame(12, 14) -- bar range: past the highest class id

local function classText(p)
    if p.classText then return p.classText end
    local W = Plate.CLASS_SLOT
    local sel = CreateFrame("StatusBar", nil, p)
    sel:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    sel:SetStatusBarColor(0, 0, 0, 0)
    sel:SetMinMaxValues(0, Plate.CLASS_MAX)
    sel:SetSize(Plate.CLASS_MAX * W, Plate.CLASS_SLOT_H)
    sel:SetPoint("LEFT", p, "CENTER", -W / 2, 0)
    local fill = sel:GetStatusBarTexture()
    local ct = { sel = sel, wins = {}, name = {}, sub = {} }
    for token, id in pairs(Plate.CLASS_IDS) do
        -- Class id's window ends (id - 1) slots before the fill's end, so it's right over
        -- the name exactly when the fill ends at id.
        local win = CreateFrame("Frame", nil, p.nameFrame) -- over the bar, like the name
        win:SetClipsChildren(true)
        win:SetPoint("TOPRIGHT", fill, "TOPRIGHT", -(id - 1) * W, 0)
        win:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", -(id - 1) * W, 0)
        win:SetWidth(W)
        local inner = CreateFrame("Frame", nil, win)
        inner:SetAllPoints(win)
        ct.name[token] = Style.Text(inner, 11, "CENTER", Plate.MEDIA.fonts.name)
        ct.name[token]:SetAllPoints(p.name)
        ct.name[token]:SetWordWrap(false)
        ct.sub[token] = Style.Text(inner, 9, "CENTER", Plate.MEDIA.fonts.name)
        ct.sub[token]:SetAllPoints(p.sub)
        ct.sub[token]:SetWordWrap(false)
        ct.wins[token] = win
    end
    p.classText = ct
    return ct
end

-- Name and guild line in the unit's class colors when the game hides its class.
-- A flat class color goes straight onto the text as the game's own secret color
-- values (a secret can't be softened; the unit frames do the same). Only
-- per-letter class gradients ("classGradient" names) need the windowed copies;
-- doing it for everything meant ten clip windows with two texts each on every
-- enemy player plate in a battleground.
function Plate.UpdateClassText(p)
    local u, c = p.unit, Plate.Cfg(p)
    local hidden, id = Plate.HiddenClass(u)
    -- A name or guild line a plugin holds keeps its own color, no copies over it.
    local nameMine, subMine = not Plate.Owned("name") and not Plate.RedEnemyName(p), not Plate.Owned("guild")
    local copies = hidden and nameMine and c.nameColor == "classGradient" and not p.groupName
        and Plate.NameShown(p, c)
    local classy = Plate.GuildInClass(c)
    local subOn = copies and subMine and classy and p.guild ~= nil and p.sub:IsShown()
    p.name:SetAlpha(copies and 0 or 1)
    p.sub:SetAlpha(subOn and 0 or 1)
    if hidden and not copies then
        local r, g, b = DUI.Gradients.HiddenClassColor(u)
        if type(r) ~= "nil" then
            if nameMine and c.nameColor == "class" and not p.groupName then p.name:SetTextColor(r, g, b) end
            if subMine and p.guild ~= nil and classy then p.sub:SetTextColor(r, g, b) end
        end
    end
    if not copies then
        if p.classText then
            p.classText.sel:Hide()
            for _, win in pairs(p.classText.wins) do win:Hide() end
        end
        return
    end
    local ct = classText(p)
    ct.sel:SetValue(id)
    ct.sel:Show()
    local name = Plate.ShortName(DUI.UnitName(u, "nameplates"), Plate.Cfg(p))
    for token, win in pairs(ct.wins) do
        win:Show()
        local fs, sub = ct.name[token], ct.sub[token]
        Style.CopyFace(fs, p.name)
        fs:SetJustifyH(p.nameJustify or "CENTER") -- the name's side of its spot (Plate.PlaceSpots)
        fs:SetText(DUI.Gradients.Text(token, name))
        fs:SetTextColor(1, 1, 1) -- the letters carry their own colors
        fs:Show()
        Style.CopyFace(sub, p.sub)
        sub:SetJustifyH(p.nameJustify or "CENTER")
        if subOn then pcall(sub.SetFormattedText, sub, "<%s>", p.guild[1]) end
        sub:SetTextColor(Style.ClassTextColor(token))
        sub:SetShown(subOn)
    end
end

-- Your standing on a mob: "aggro" (attacking you), "warn" (about to switch),
-- "lost" (you're on its list, it's on someone else), "offtank" (a tank only:
-- another tank in the group holds it), or nil (normal color). Only
-- in a group or with a pet (solo, every mob you fight is on you anyway), and only
-- while the game reports it (DUI.Threat reads plain answers only). One rule for
-- every role except who "about to switch" means: for a tank, losing it; for
-- anyone else, getting close to pulling (above the tank, or most of the way to
-- the pull threshold).
function Plate.ThreatState(u)
    local c = cfg()
    if not c.threat then return nil end
    if c.threatSolo and not DUI.Threat.Shared() then return Plate.SoloThreatState(u) end
    return Plate.ThreatStateOf(u)
end

-- Solo (threatSolo): a mob attacking you is "aggro", every other one keeps its
-- normal color, so solo plates read like they do in a group.
function Plate.SoloThreatState(u)
    local level = DUI.Threat.Level("player", u)
    if level == "aggro" then return "aggro" end
    return nil
end

-- Same, whether or not Threat colors are on (for the threat % color).
function Plate.ThreatStateOf(u)
    if not DUI.Threat.Shared() then return nil end
    local level, status = DUI.Threat.Level("player", u)
    if not level then return nil end
    if DUI.Threat.IsTank() then
        if status == 3 then return "aggro" end
        if status == 2 then return "warn" end
        -- A mob the other tank holds is fine; a loose one on a healer isn't.
        if DUI.Threat.OtherTankHolds(u) then return "offtank" end
        return "lost"
    end
    if level == "aggro" then return "aggro" end
    if level == "warn" then return "warn" end
    return "lost"
end

-- A state's color { r, g, b } (the pair's light end for threatFill "pair"). Returns
-- the setting's own table while it's valid, so a plate can compare it. No table
-- per call: this runs on every threat event of every plate.
function Plate.ThreatColorOf(state)
    if not state then return nil end
    local c = cfg()
    if c.threatFill == "pair" then
        local _, hi = DUI.Gradients.RGB(Plate.THREAT_PAIR[state])
        return hi
    end
    return c[Plate.THREAT_KEY[state]] or Plate.THREAT[state]
end

-- A threat color, or nil for normal; then the state.
function Plate.ThreatColor(u)
    local state = Plate.ThreatState(u)
    return Plate.ThreatColorOf(state), state
end

-- A threat color on the bar (p.threatNow, p.threatState) as a gradient: its pair,
-- or on a gradient bar the same color as a gradient, so the plate keeps its look.
-- c: the plate's settings (Plate.Cfg).
function Plate.PaintThreatBar(p, c)
    local G = DUI.Gradients
    if not G then return end
    if cfg().threatFill == "pair" then
        G.Paint(p.health, Plate.THREAT_PAIR[p.threatState], Plate.SetBarColor)
    elseif Plate.GradientBar(c) then
        G.PaintFrom(p.health, p.threatNow, Plate.SetBarColor)
    end
end

-- Whether a plate's health bar color is a gradient, so a single color laid
-- over it (threat, a special mob) becomes one too.
function Plate.GradientBar(c)
    local m = c.healthColor
    return m == "classGradient" or m == "gradient" or m == "customGradient"
end

-- An enemy player's or special mob's color on the bar (Plate.MobKind). On a gradient bar (class
-- gradient, by health) it becomes a gradient, as threat's single color does
-- (Plate.PaintThreatBar); otherwise flat, already set. bar: the health bar (a
-- real plate's or the preview's).
function Plate.PaintKindBar(bar, c, rgb)
    if DUI.Gradients and Plate.GradientBar(c) then
        DUI.Gradients.PaintFrom(bar, rgb, Plate.SetBarColor)
    end
end

-- Threat on the bar's border: outline and warm band in the threat color, or back
-- to normal. The dimmed band is cached per color, since threat events come many
-- times a second.
local bandOf = setmetatable({}, { __mode = "k" })
function Plate.ApplyThreatBorder(p, t)
    if t and cfg().threatBorder then
        local band = bandOf[t]
        if not band then
            local k = Plate.THREAT_BAND_DIM
            band = { t[1] * k, t[2] * k, t[3] * k }
            bandOf[t] = band
        end
        ns.Body.SetColors(p.body, t, band)
    else
        ns.Body.SetColors(p.body, ns.Cues.Edge(p), nil)
    end
    -- Your target's outline sits around the border, so it takes the threat color too;
    -- otherwise it would box the warning in.
    if p.isTarget and p.markThreat ~= (cfg().threatBorder and t or nil) then Plate.UpdateTarget(p) end
end

-- Threat as a glow around the bar, on its own ring (Plate.Create).
function Plate.ApplyThreatGlow(p, t)
    local on = t ~= nil and cfg().threatGlow == true
    if on then
        for _, tex in pairs(p.threatGlow.pieces) do DUI.Palette.Paint(tex, "SetVertexColor", t, Plate.GLOW_ALPHA) end
    end
    p.threatGlow:SetShown(on)
end

-- Pulse speed for a state, or nil to hold still. Only states that need you pulse:
-- about to switch always, a mob you lost as a tank, a mob on you otherwise. The
-- everyday state, every mob in a pull, stays calm.
function Plate.ThreatBreath(state)
    local P = Plate.THREAT_PULSE
    -- Solo every fight is on you: a pulse there would never stop.
    if not DUI.Threat.Shared() then return nil end
    if state == "warn" then return P.warn end
    if state == (DUI.Threat.IsTank() and "lost" or "aggro") then return P.aggro end
    return nil
end

-- Who the mob is attacking (mobTarget, enemy plates with a bar): its target's
-- name, by default a player's in their class color and anyone else's white, so
-- you see at a glance who each mob is on. In a dungeon fight or a PvP match the
-- name and class can be secret: the name goes whole to SetText, the class through
-- the game's own class color.
-- Redrawn on the mob's own UNIT_TARGET, and asked again after its other events
-- (Plate.MobTargetSoon), since the client doesn't send UNIT_TARGET for every
-- plate's mob. Nothing runs while the mob does nothing.
function Plate.MobTargetSize(p, c)
    local own = tonumber(c.mobTargetSize) or 0
    if own > 0 then return own end
    return math.max(8, math.floor(Plate.NameSize(p, c) * Plate.SUB_SCALE + 0.5))
end

-- mobTargetColor: "class" (players by class, others white), "white", "accent", "custom".
function Plate.PaintMobTarget(fs, unit)
    local c = cfg()
    local mode = c.mobTargetColor or "class"
    if mode == "accent" then return Style.InkText(fs, "pop") end
    if mode == "custom" and type(c.mobTargetCustom) == "table" then
        local t = c.mobTargetCustom
        return DUI.Palette.Paint(fs, "SetTextColor", t, 1)
    end
    if mode == "class" and plain(UnitIsPlayer, unit) == true then
        -- The game's own color as secret numbers, which can be painted but not softened.
        local r, g, b = DUI.Gradients.HiddenClassColor(unit)
        if type(r) ~= "nil" then return fs:SetTextColor(r, g, b) end
        return fs:SetTextColor(Style.ClassTextColor(plain(UnitClassBase, unit)))
    end
    Style.InkText(fs, "VALUE")
end

function Plate.UpdateMobTarget(p)
    local fs = p.mobTarget
    if not (fs and p.mobTargetOn and p.unit) then
        if fs then fs:Hide() end
        return
    end
    local tu = p.unit .. "target"
    local name = plain(UnitExists, tu) == true and DUI.UnitName(tu, "nameplates") or nil
    if type(name) == "nil" then
        fs:SetText("")
        fs:Hide()
        return
    end
    fs:SetText(name)
    Plate.PaintMobTarget(fs, tu)
    fs:Show()
end

-- The client leaves out UNIT_TARGET for some plates' mobs, so a mob that pulled
-- or turned on someone else kept no line or the old name. Its health, threat,
-- flag and cast events (Plate.MOB_TARGET_HINTS) ask again, every plate that
-- had one at most once per MOB_TARGET_GAP, together on one timer.
Plate.MOB_TARGET_GAP = 0.2
Plate.MOB_TARGET_HINTS = {
    UNIT_HEALTH = true, UNIT_THREAT_LIST_UPDATE = true, UNIT_FLAGS = true,
    UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_STOP = true,
    UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_STOP = true,
}
local targetDue, targetQueued = {}, false

local function recheckTargets()
    targetQueued = false
    for p, unit in pairs(targetDue) do
        targetDue[p] = nil
        if p.unit == unit then DUI.SafeCall(Plate.UpdateMobTarget, p) end
    end
end

function Plate.MobTargetSoon(p)
    if not p.mobTargetOn or targetDue[p] then return end
    targetDue[p] = p.unit
    if not targetQueued then
        targetQueued = true
        C_Timer.After(Plate.MOB_TARGET_GAP, recheckTargets)
    end
end

-- A plate leaving forgets its pending ask.
function Plate.ForgetMobTarget(p)
    targetDue[p] = nil
end

-- Your threat on the mob as a % (threatPct, enemy plates only): the game's scaled
-- percent (100 = it turns on you), only in a group or with a pet (solo every mob
-- is on you), hidden while you're not on its list. A boss can return a secret
-- value, which is written whole in white and never compared. Colored
-- (threatPctColor "threat") only while the state needs you (Plate.ThreatBreath),
-- otherwise white. A number that appears fades in FAST so it's there at once.
function Plate.UpdateThreatPct(p)
    local fs = p.threatPct
    if not p.threatPctOn then return end
    local pct
    if DUI.Threat.Shared() and DUI.Threat.HasList(p.unit) and type(UnitDetailedThreatSituation) == "function" then
        local ok, _, _, scaled = pcall(UnitDetailedThreatSituation, "player", p.unit)
        if ok then pct = scaled end
    end
    if type(pct) == "nil" then fs:Hide(); return end
    local mode, state = cfg().threatPctColor or "threat", nil
    if isSecret(pct) then
        fs:SetFormattedText("%.0f%%", pct)
    else
        fs:SetFormattedText("%d%%", math.floor(pct + 0.5))
        if mode == "threat" then state = Plate.ThreatStateOf(p.unit) end
    end
    Plate.PaintThreatPct(fs, mode, state)
    if not fs:IsShown() then
        fs:Show()
        local M = DUI.Motion
        M.Tween("plates:threatPct:" .. tostring(p), 0, 1, M.FAST, function(a) fs:SetAlpha(a) end)
    end
end

-- Number color: the state's threat color while it needs you, the accent, the
-- player's own (threatPctCustom), or white.
function Plate.PaintThreatPct(fs, mode, state)
    if mode == "accent" then return Style.InkText(fs, "pop") end
    if mode == "custom" then
        local t = cfg().threatPctCustom
        if type(t) == "table" then return DUI.Palette.Paint(fs, "SetTextColor", t, 1) end
    end
    local t = state and Plate.ThreatBreath(state) and Plate.ThreatColorOf(state)
    if t then DUI.Palette.Paint(fs, "SetTextColor", t, 1) else Style.InkText(fs, "VALUE") end
end

-- Threat pulse (threatPulse, Plate.THREAT_PULSE): on while the plate's threat state
-- needs you (Plate.ThreatBreath), whichever way it shows. Motion off holds it
-- still. With bar, border and glow all off there's nothing to pulse.
-- Threat events only reach here on a change (Plate.UpdateBarColor).
function Plate.ApplyThreatPulse(p, t)
    local c = cfg()
    local P = Plate.THREAT_PULSE
    local marked = c.threatBar ~= false or c.threatBorder == true or c.threatGlow == true
    local time = t ~= nil and marked and c.threatPulse ~= false and DUI.Motion.On() and Plate.ThreatBreath(p.threatState)
    local on = time and true or false
    if on then
        if p.threatPulseTime ~= time then
            p.threatPulseTime = time
            p.threatPulseAnim:SetDuration(time)
            p.threatGlowPulseAnim:SetDuration(time)
            -- A new speed takes effect on the next play.
            p.threatPulse:Stop()
            p.threatGlowPulse:Stop()
        end
        DUI.Palette.Paint(p.threatLight, "SetVertexColor", t, P.strength)
        p.threatLight:Show()
        if not p.threatPulse:IsPlaying() then p.threatPulse:Play() end
    else
        p.threatLight:Hide()
        p.threatPulse:Stop()
        p.threatPulseTime = nil
    end
    if on and p.threatGlow:IsShown() then
        if not p.threatGlowPulse:IsPlaying() then p.threatGlowPulse:Play() end
    else
        p.threatGlowPulse:Stop()
    end
end

-- Bar color and threat marks (threat, combat, roster and flag events), then the
-- name's color and text (Plate.UpdateNameColor).
function Plate.UpdateColor(p)
    Plate.UpdateBarColor(p)
    Plate.UpdateNameColor(p)
end

-- Threat lists change many times a second in combat and every plate is recolored
-- on combat and roster changes, so the name, which none of those affect, is left
-- alone.
-- Tapped and untapped colors for a secret "tapped" answer: color objects cached,
-- not created on every threat and roster event.
local tappedObj, tappedFor
local function tappedColor()
    local n = Style.NEUTRAL
    if tappedFor ~= n then tappedObj, tappedFor = CreateColor(n[1], n[2], n[3], 1), n end
    return tappedObj
end
local untappedObj, uR, uG, uB
local function untappedColor(r, g, b)
    if not (untappedObj and uR == r and uG == g and uB == b) then
        untappedObj, uR, uG, uB = CreateColor(r, g, b, 1), r, g, b
    end
    return untappedObj
end

-- What UNIT_FLAGS can change on the bar: tapped state and reaction. nil when
-- either answer is secret (then it always repaints).
function Plate.FlagSig(u)
    local tapped, react = UnitIsTapDenied(u), UnitReaction(u, "player")
    if isSecret(tapped) or isSecret(react) then return nil end
    return (tapped == true and 100 or 0) + (type(react) == "number" and react or 0)
end

function Plate.UpdateBarColor(p)
    local u = p.unit
    p.flagSig = Plate.FlagSig(u)
    local c = Plate.Cfg(p)
    local r, g, b = Plate.BaseColor(u)
    if c.healthColor == "custom" then r, g, b = Style.Soften(c.healthCustom[1], c.healthCustom[2], c.healthCustom[3]) end
    local t, state = Plate.ThreatColor(u)
    p.threatNow, p.threatState, p.colored = t, state, true
    local onBar = t ~= nil and c.threatBar
    p.threatColored = onBar
    -- Enemy player, boss, rare or caster in its own color (threat still wins).
    p.kind = Plate.MobKind(p, c)
    local kc = p.kind and not onBar and c[Plate.KIND_COLOR[p.kind]] or nil
    p.kindColored = kc ~= nil
    if kc then r, g, b = Style.Soften(kc[1], kc[2], kc[3]) end
    if onBar then r, g, b = Style.Soften(t[1], t[2], t[3]) end
    -- A plugin's fill: white under its texture, no gradient, no class layers. The
    -- border, glow and pulse are still threat's, and the empty part keeps the
    -- unit's color unless the plugin holds that too.
    if Plate.Owned("healthFill") then
        Style.SetBarGradient(p.health, false)
        Style.ClearBarStops(p.health)
        p.health:GetStatusBarTexture():SetVertexColor(1, 1, 1, 1)
        if not Plate.Owned("healthBack") then Plate.SetBackColor(p.health, r, g, b) end
        if not p.layersOff then
            Plate.PaintClassLayers(p, nil, nil)
            p.layersOff = true
        end
        p.tapped = false
        Plate.ApplyThreatBorder(p, t)
        Plate.ApplyThreatGlow(p, t)
        Plate.ApplyThreatPulse(p, t)
        Plate.UpdateThreatPct(p)
        Plate.UpdateThreatSize(p)
        return Plate.Painted(p)
    end
    Plate.SetBarColor(p.health, r, g, b)
    if c.healthColor == "gradient" and not onBar and not kc then
        Plate.SetBarColor(p.health, Style.Neutral())
        DUI.Health.ApplyGradient(p.health, u)
    end
    -- Class gradient: the unit's pair, painted last so nothing plain clears it. A
    -- tapped mob (below) still goes gray.
    if c.healthColor == "classGradient" and not onBar and not kc and DUI.Gradients then
        DUI.Gradients.PaintUnit(p.health, u, Plate.SetBarColor)
    end
    local own = c.healthColor == "customGradient" and not onBar and not kc and DUI.Gradients
    if own then DUI.Gradients.PaintStops(p.health, c.healthGradient, Plate.SetBarColor) end
    if kc then Plate.PaintKindBar(p.health, c, kc) end
    if onBar then Plate.PaintThreatBar(p, c) end
    -- A player whose class the game hides: the class layers carry the color, unless
    -- enemy players have their own.
    local hidden, classID = Plate.HiddenClass(u)
    local classMode = hidden and not onBar and not kc and (c.healthColor == "class" or c.healthColor == "classGradient")
    -- Already hidden (every plate outside battlegrounds): nothing to touch.
    if classMode or not p.layersOff then
        Plate.PaintClassLayers(p, classID, classMode and c.healthColor or nil)
        p.layersOff = not classMode
    end
    if p.minionBar and not onBar then ns.Minion.PaintBar(p) end
    -- A mob that isn't in your fight: its color mostly gone, threat still wins.
    local dull = p.idle == true and not onBar
    if dull then ns.Cues.PaintDull(p.health, r, g, b, Plate.SetBarColor) end
    Plate.ApplyThreatBorder(p, t)
    Plate.ApplyThreatGlow(p, t)
    Plate.ApplyThreatPulse(p, t)
    Plate.UpdateThreatPct(p)
    Plate.UpdateThreatSize(p)
    -- A mob tagged by someone else goes gray (the answer may be secret).
    local tapped = UnitIsTapDenied(u)
    p.tapped = not isSecret(tapped) and tapped == true
    if isSecret(tapped) then
        local fill = p.health:GetStatusBarTexture()
        if fill and fill.SetVertexColorFromBoolean then
            -- A custom gradient's colors lie over a white fill, so untapped
            -- stays white; tapped, they shade the gray instead.
            if own or dull then r, g, b = 1, 1, 1 end
            pcall(fill.SetVertexColorFromBoolean, fill, tapped, tappedColor(), untappedColor(r, g, b))
        end
    elseif tapped then
        Plate.SetBarColor(p.health, Style.Neutral())
    end
    Plate.Painted(p)
end

-- A friendly plate on someone in your party or raid, with Group names on: the name
-- uses that one color (friendly.partyCustom) over Name color. A secret answer
-- (under restrictions) counts as not in the group.
function Plate.InGroupName(p)
    return Plate.Cfg(p).partyName == true and Plate.InGroup(p)
end

-- Someone else in your party or raid, on a friendly plate (a secret answer counts
-- as no).
function Plate.InGroup(p)
    if not p.friendly or p.isSample then return false end
    local u = p.unit
    if not u or plain(UnitIsPlayer, u) ~= true or plain(UnitIsUnit, u, "player") == true then return false end
    return plain(UnitInParty, u) == true or type(plain(UnitInRaid, u)) == "number"
end

-- An attackable player is a PvP enemy, including when their PvP flag is secret.
function Plate.RedEnemyName(p)
    return cfg().redEnemyPlayers == true and not p.friendly and plain(UnitIsPlayer, p.unit) == true
end

-- Players' names in their class color, NPCs' in their reaction color (green
-- friendly, yellow neutral, red hostile), slightly lighter. "reaction" applies to
-- players too, so an enemy player reads red. Or all white. Group members get
-- their own color when that's on. Red enemy players overrides these choices
-- with Blizzard's unsoftened hostile player color.
local function paintNameColor(p, c, u)
    if Plate.RedEnemyName(p) then
        p.name:SetTextColor(unpack(Style.REACTION.hostilePlayer))
    elseif p.groupName then
        local t = c.partyCustom
        DUI.Palette.Paint(p.name, "SetTextColor", t, 1)
    elseif c.nameColor == "white" then
        Style.InkText(p.name, "VALUE")
    elseif c.nameColor == "custom" then
        local t = Plate.CustomNameColor(c, plain(UnitIsPlayer, u) == true, Plate.OtherFaction(u) ~= nil)
        DUI.Palette.Paint(p.name, "SetTextColor", t, 1)
    elseif c.nameColor == "classGradient" and DUI.Gradients then
        p.name:SetTextColor(1, 1, 1) -- the letters carry their own colors
    elseif c.nameColor ~= "reaction" and plain(UnitIsPlayer, u) == true then
        local _, token = UnitClass(u)
        p.name:SetTextColor(Style.ClassTextColor(token))
    else
        local nr, ng, nb = Style.ReactionColor(UnitReaction(u, "player"))
        p.name:SetTextColor(Style.Lighten(nr, ng, nb, Plate.NAME_LIGHTEN))
    end
end

-- With friendly.groupOnly on, a friendly player outside your party or raid gets no
-- plate and no click area. Friendly NPCs are left to the game's own switch.
function Plate.GroupHidden(p)
    if not p.friendly or p.isSample or p.object or not p.unit then return false end
    if Plate.Cfg(p).groupOnly ~= true or plain(UnitIsPlayer, p.unit) ~= true then return false end
    return not Plate.InGroup(p)
end

-- Returns true if the answer changed.
function Plate.UpdateGroupHidden(p)
    local now = Plate.GroupHidden(p)
    if now == (p.groupHidden == true) then return false end
    p.groupHidden = now
    Plate.ShowNow(p)
    if ns.Manager then ns.Manager.OwnClicks(p) end
    return true
end

function Plate.UpdateNameColor(p)
    local u = p.unit
    local c = Plate.Cfg(p)
    p.groupName = Plate.InGroupName(p)
    -- A plugin's name (DaylightUI.API's Paint) keeps its color.
    if not Plate.Owned("name") then paintNameColor(p, c, u) end
    Plate.UpdateName(p)
    Plate.UpdateClassText(p)
    Plate.ShowGroupMark(p, (c.partyMark or "none") ~= "none" and Plate.InGroup(p))
    Plate.ShowClassIcon(p, Plate.ClassIconToken(p))
    -- The PvP crest warns that attacking would flag you, so only on a plate you can attack.
    Plate.ShowFaction(p, (c.factionIcon == true and Plate.OtherFaction(u))
        or (c.pvpIcon == true and not p.friendly and Plate.PvPFaction(u)))
    Plate.Painted(p)
end

-- Shorten long names: a name longer than SHORT_AT letters keeps its last word
-- whole and the capitalized words before it as initials, so "Scarlet Crusade
-- Commander" reads "S. C. Commander"; small words like "of" go. A secret name
-- can't be looked at and is left as it is (placeName still cuts it to its room).
Plate.SHORT_AT = 16
Plate.SHORT_ROOM = 0.22 -- share of the bar kept for the health text (each end for a centered name)
function Plate.ShortName(text, c)
    if not (c and c.shortNames == true) or type(text) ~= "string" or isSecret(text) then return text end
    if (strlenutf8 and strlenutf8(text) or #text) <= Plate.SHORT_AT then return text end
    return DUI.ShortenName(text)
end

-- The name, each letter in the unit's gradient when chosen (not on a name a
-- plugin holds: the letters would carry Daylight UI's colors over its own).
function Plate.UpdateName(p)
    local text = Plate.ShortName(DUI.UnitName(p.unit, "nameplates"), Plate.Cfg(p))
    -- A secret name is there, just unreadable; only a plain empty one is missing.
    if p.retryName and (isSecret(text) or (type(text) == "string" and text ~= "")) then
        p.retryName = nil
    end
    if Plate.Cfg(p).nameColor == "classGradient" and DUI.Gradients and not p.groupName and not Plate.RedEnemyName(p)
        and not Plate.Owned("name") then
        text = DUI.Gradients.Text(DUI.Gradients.KeyFor(p.unit), text)
    end
    p.name:SetText(text)
    -- Things next to the name follow its new width.
    if p.groupMarkOn then Plate.PlaceGroupMark(p) end
    if p.classIconOn then Plate.PlaceClassIcon(p) end
    if p.factionOn then Plate.PlaceFaction(p) end
end

-- Elite dragon (plate-dragon.png), drawn for a 32 px bar. All sizes below are in
-- bar heights, so it follows the plate's Height and zoom without stretching.
-- Pinned by the bar's top-right corner (endX in from the image's left, topY down
-- from its top).
Plate.DRAGON = { file = DUI.MEDIA .. "plate-dragon.png", tex = 128, px = 32,
                 w = 3.15625, h = 2.4375, endX = 2.2636, topY = 1.1636 }
-- The unit frames' elite colors (UF.ELITE_RING_COLORS); bosses are gold too.
Plate.DRAGON_COLORS = { gold = { 1.0, 0.8, 0.33 }, silver = { 0.84, 0.87, 0.92 } }
DUI.Palette.Roles("plates.dragon", Plate.DRAGON_COLORS)   -- a theme can replace them (Palette.lua)
Plate.DRAGON_KIND = { elite = "gold", rareelite = "silver", worldboss = "gold", rare = "silver" }

function Plate.LayoutDragon(p, h, allowed)
    local D, t = Plate.DRAGON, p.dragon
    p.dragonAllowed = allowed
    t:SetSize(D.w * h, D.h * h)
    t:SetTexCoord(0, D.w * D.px / D.tex, 0, D.h * D.px / D.tex)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", p.hp, "TOPRIGHT", -D.endX * h, D.topY * h)
    if not allowed then t:Hide() end
end

-- A plain classification (nil when unknown or secret, so no dragon).
function Plate.PaintDragon(p, classification)
    local kind = p.dragonAllowed and Plate.DRAGON_KIND[classification or ""]
    if not kind then p.dragon:Hide() return end
    local c = Plate.DRAGON_COLORS[kind]
    if not Plate.Owned("dragon") then DUI.Palette.Paint(p.dragon, "SetVertexColor", c, 1) end
    p.dragon:Show()
end

function Plate.UpdateDragon(p)
    Plate.PaintDragon(p, plain(UnitClassification, p.unit))
end

-- The unit's level in the game's difficulty color (softened like the rest of the
-- plate) or the player's choice (levelColor). "??" for one far above you, "+" for
-- an elite.
Plate.ELITE = { elite = true, rareelite = true, worldboss = true }
Plate.SKULL = { 1, 0.15, 0.15 }

function Plate.UpdateLevel(p)
    if not p.level:IsShown() then return end
    local u = p.unit
    local lvl = plain(UnitLevel, u)
    if type(lvl) ~= "number" then
        p.level:SetText("")
        return
    end
    Plate.PaintLevel(p, lvl, plain(UnitClassification, u), u)
end

-- A friendly unit's level says nothing about danger, so it never takes the
-- difficulty colors (a low-level friend read gray). Class and reaction like the
-- name, white, the accent or one color. The preview has no unit, only its
-- sample's class and reaction.
function Plate.PaintFriendLevel(p, unit, sample)
    local c = Plate.Cfg(p)
    local mode, t = c.levelColor, c.levelCustom
    if mode == "white" then
        Style.InkText(p.level, "VALUE")
    elseif mode == "accent" then
        Style.InkText(p.level, "pop")
    elseif mode == "custom" and type(t) == "table" then
        DUI.Palette.Paint(p.level, "SetTextColor", t, 1)
    else
        local token, reaction
        if sample then
            token, reaction = sample.class, sample.reaction
        elseif unit then
            if plain(UnitIsPlayer, unit) == true then token = select(2, UnitClass(unit)) end
            reaction = plain(UnitReaction, unit, "player")
        end
        if token then
            p.level:SetTextColor(Style.ClassTextColor(token))
        else
            local r, g, b = Style.ReactionColor(reaction)
            p.level:SetTextColor(Style.Lighten(r, g, b, Plate.NAME_LIGHTEN))
        end
    end
end

-- A plain level and classification ("elite"...) into the level text. Also used by
-- the preview's sample, which has no unit token, just its level and the sample.
function Plate.PaintLevel(p, lvl, classification, unit, sample)
    local text, r, g, b
    if lvl <= 0 then
        text = "??"
        r, g, b = Plate.SKULL[1], Plate.SKULL[2], Plate.SKULL[3]
    else
        text = tostring(lvl)
        if Plate.ELITE[classification or ""] then text = text .. "+" end
        local c = DUI.LevelColor(unit, lvl) or plain(GetQuestDifficultyColor, lvl)
        if type(c) == "table" and c.r then r, g, b = c.r, c.g, c.b end
    end
    p.level:SetText(text)
    -- A plugin's level (DaylightUI.API's Paint) keeps its color.
    local owned = Plate.Owned("level")
    if not owned and p.friendly then
        Plate.PaintFriendLevel(p, unit, sample)
    elseif not owned then
        -- "??" keeps its skull red whatever the setting: danger is what the glance needs.
        local mode = lvl > 0 and Plate.Cfg(p).levelColor or "difficulty"
        local t = mode == "custom" and Plate.Cfg(p).levelCustom
        if mode == "white" then
            Style.InkText(p.level, "VALUE")
        elseif mode == "accent" then
            Style.InkText(p.level, "pop")
        elseif type(t) == "table" then
            DUI.Palette.Paint(p.level, "SetTextColor", t, 1)
        elseif r then
            p.level:SetTextColor(Style.Soften(r, g, b))
        end
    end
    Plate.Painted(p)
end

-- Level lines the tooltip's second line can hold instead of a title (built once,
-- on first use, when the game's strings exist).
local LEVEL_PATTERNS
local function levelPatterns()
    local out = {}
    -- The line comes from the unit's tooltip, so match the tooltip's own level wording.
    for _, key in ipairs({ "TOOLTIP_UNIT_LEVEL", "TOOLTIP_UNIT_LEVEL_TYPE", "TOOLTIP_UNIT_LEVEL_RACE",
        "TOOLTIP_UNIT_LEVEL_RACE_TYPE" }) do
        local pattern = DUI.GamePattern(_G[key])
        if pattern then out[#out + 1] = "^" .. pattern .. "$" end
    end
    return out
end

-- A unit's tooltip data. Reading it is slow and allocates a big table, so while a
-- plate is set up (Plate.UpdateAll) the title line and quest mark share one read.
local tipOpen, tipFor, tipInfo = false, nil, nil
local tipReads = 0 -- reads so far this frame (finishTips)
local function unitTooltip(u)
    if tipOpen and tipFor == u then return tipInfo end
    tipReads = tipReads + 1
    local get = C_TooltipInfo and C_TooltipInfo.GetUnit
    local info = get and plain(get, u)
    if tipOpen then tipFor, tipInfo = u, info end
    return info
end

-- An NPC's title from the second line of its tooltip, outside instances.
function Plate.RoleOf(u)
    if plain(IsInInstance) == true then return nil end
    local info = unitTooltip(u)
    if type(info) ~= "table" or type(info.lines) ~= "table" then return nil end
    local line = info.lines[2]
    if type(line) ~= "table" or isSecret(line) then return nil end
    local text = line.leftText
    if isSecret(text) or type(text) ~= "string" or text == "" then return nil end
    LEVEL_PATTERNS = LEVEL_PATTERNS or levelPatterns()
    for _, pat in ipairs(LEVEL_PATTERNS) do
        if string.find(text, pat) then return nil end
    end
    return text
end

-- ---------------------------------------------------------------------
-- Where the pieces sit
-- ---------------------------------------------------------------------

-- Movable pieces (Design mode in the options preview, or each one's Position on
-- its page) sit at a spot around the health bar (DaylightUI.Spots, the unit frames'
-- rule) plus a nudge; aura rows also have a grow direction. Pieces sharing a spot
-- stack outward from the bar in this order (beside the bar the name goes last,
-- past the marks): above it the name, your debuffs, then purgeable buffs; left of
-- it the quest mark, then the raid marker. Spots under the bar start below the
-- cast bar's space, so nothing jumps when a cast starts. Settings go through
-- Plate.Cfg (friendly plates have their own name spot); your buffs' row is the
-- Friendly page's. A name-only friendly plate keeps the name centered.
-- The bar's texts, the execute icon and the DoT skull go last (Plate.SPOT_LAST): they sit past
-- whatever shares their spot and push nothing. The skull never takes space at
-- all, since its frame shows with any DoT up and only a secret-safe clip decides
-- whether you see it, so nothing can line up against it.
-- The big defensive came later and goes after the older pieces: a row keeps its
-- room with no aura up, so anywhere earlier it would push pieces players had
-- already placed beside the bar. It still goes before the skull, which steps
-- back over the rows' room.
Plate.SPOT_ORDER = { "name", "quest", "marker", "debuffs", "helps", "buffs", "cc" }
-- The mob's target came after them all, so turning it on moves nothing already placed.
Plate.SPOT_LAST = { "percent", "level", "threatPct", "execIcon", "defensives", "skull", "mobTarget" }
Plate.SPOT_KEYS = {
    name = { spot = "namePos", x = "nameX", y = "nameY" },
    quest = { spot = "questPos", x = "questX", y = "questY" },
    marker = { spot = "markerPos", x = "markerX", y = "markerY" },
    debuffs = { spot = "debuffSpot", grow = "debuffGrow", x = "debuffX", y = "debuffY" },
    helps = { spot = "myBuffSpot", grow = "myBuffGrow", x = "myBuffX", y = "myBuffY", friendly = true },
    buffs = { spot = "buffSpot", grow = "buffGrow", x = "buffX", y = "buffY" },
    cc = { spot = "ccSpot", x = "ccX", y = "ccY" },
    defensives = { spot = "defensiveSpot", x = "defensiveX", y = "defensiveY" },
    percent = { spot = "percentPos", x = "percentX", y = "percentY" },
    level = { spot = "levelPos", x = "levelX", y = "levelY" },
    threatPct = { spot = "threatPctPos", x = "threatPctX", y = "threatPctY" },
    skull = { spot = "dotSkullPos", x = "dotSkullX", y = "dotSkullY" },
    execIcon = { spot = "executeIconPos", x = "executeIconX", y = "executeIconY" },
    mobTarget = { spot = "mobTargetPos", x = "mobTargetX", y = "mobTargetY" },
}
Plate.ROWS = { debuffs = true, helps = true, buffs = true, cc = true, defensives = true } -- outside spots only
Plate.OUTSIDE = {}
for _, s in ipairs(ns.OUTSIDE_SPOTS) do Plate.OUTSIDE[s] = true end
Plate.ABOVE = { above = true, outtopleft = true, outtopright = true }
-- Distance from the bar's end to the first piece beside it (where the marks always
-- were), and between pieces sharing a spot.
Plate.BESIDE_GAP = { name = 2, quest = 3, marker = 4, debuffs = 4, helps = 4, buffs = 4, cc = 4, defensives = 4,
                     percent = 3, level = 3, threatPct = 3, skull = 3, execIcon = 3, mobTarget = 3 }
Plate.CHAIN_GAP = 2

local Spots = DUI.Spots
local BESIDE = { outleft = true, outright = true }
-- Pieces that are a single region of the plate.
local SINGLE = { marker = "marker", percent = "percent", level = "level", threatPct = "threatPct", skull = "dotSkull",
                 execIcon = "execIcon", mobTarget = "mobTarget" }
local BAR_TEXT = { percent = true, level = true, threatPct = true }

-- A piece's spot, grow direction (an aura row's own; the name and marks follow
-- their spot's side) and nudge.
function Plate.SpotOf(p, piece)
    local k = Plate.SPOT_KEYS[piece]
    local c = k.friendly and ns.cfg.friendly or Plate.Cfg(p)
    if type(c) ~= "table" then c = {} end
    local spot = c[k.spot]
    if not Spots.Valid(spot) or (Plate.ROWS[piece] and not Plate.OUTSIDE[spot]) then
        spot = (k.friendly and ns.DEFAULTS.friendly or ns.DEFAULTS)[k.spot]
    end
    local grow = k.grow and c[k.grow]
    if not grow then
        grow = "center"
        if not spot:find("^out") then
            if spot:find("left$") then grow = "right" elseif spot:find("right$") then grow = "left" end
        end
    end
    return spot, grow, tonumber(c[k.x]) or 0, tonumber(c[k.y]) or 0
end

-- Which way an aura row off one of the bar's corners runs (Spots.CORNER_GROW_ORDER).
function Plate.CornerGrow(p, piece)
    local k = Plate.SPOT_KEYS[piece]
    if not k.grow then return nil end
    local c = k.friendly and ns.cfg.friendly or Plate.Cfg(p)
    return type(c) == "table" and c[(k.grow:gsub("Grow$", "CornerGrow"))] or nil
end

-- The health bar as a Spots box (into: a table to fill, else a new one). Spots on
-- it are kept clear of its border, level text and angled end.
function Plate.SpotBox(p, into)
    local box, hp = into or {}, p.hp
    local T = p.body and p.body.T or 0
    box.w, box.h = hp:GetWidth(), hp:GetHeight()
    local ends = p.ends or {}
    box.padX, box.padY = T + 3, T
    box.cutR = ends.right and ends.cut or 0
    box.cutL = ends.left and ends.cut or 0
    box.above, box.below, box.outL, box.outR = 0, 0, 0, 0
    return box
end

local function textWidth(fs, fallback)
    local ok, v = pcall(fs.GetStringWidth, fs)
    if ok and type(v) == "number" and not isSecret(v) and v > 0 then return v end
    return fallback
end

-- Group member names marked (friendly.partyMark), since Group names replaces the
-- class color: a small diamond before the name, or one on each side, in the group
-- color while the name keeps its own color.
function Plate.ShowGroupMark(p, on)
    local marks = p.groupMarks
    if not marks then return end
    local c = Plate.Cfg(p)
    local mode = on and c.partyMark or "none"
    p.groupMarkOn = mode ~= "none"
    if p.groupMarkOn then
        local t = c.partyCustom
        for _, m in pairs(marks) do DUI.Palette.Paint(m, "SetVertexColor", t, 1) end
        if not Plate.PlaceGroupMark(p) then p.groupMarkOn, mode = false, "none" end
    end
    local M = DUI.Motion
    for side, m in pairs(marks) do
        local want = (mode == "around") or (mode == "before" and side == "before")
        if want or m:IsShown() then M.AlphaTo(m, want and 1 or 0, M.FAST, true) end
    end
end

Plate.GROUP_MARK_ART = DUI.MEDIA .. "shape-diamond.png"
Plate.GROUP_MARK_SCALE = 0.6 -- size, as a fraction of the name's
Plate.GROUP_MARK_GAP = 3
-- The name's unseen copy (p.nameEdge), given the name's text and set on the same
-- side of the name's box, so its edges are the letters' edges. The text may be
-- secret: it's only handed on, never looked at.
function Plate.PlaceNameEdge(p)
    local edge, name = p.nameEdge, p.name
    if not edge then return nil end
    edge:SetText(name:GetText())
    local H = p.nameJustify or "CENTER"
    edge:ClearAllPoints()
    if H == "LEFT" or H == "RIGHT" then
        edge:SetPoint(H, name, H, 0, 0)
    else
        edge:SetPoint("CENTER", name, "CENTER", 0, 0)
    end
    return edge
end

function Plate.PlaceGroupMark(p)
    local marks = p.groupMarks
    local edge = marks and Plate.PlaceNameEdge(p)
    if not edge then return false end
    local size = math.max(6, math.floor(Plate.NameSize(p, Plate.Cfg(p)) * Plate.GROUP_MARK_SCALE + 0.5))
    local gap = Plate.GROUP_MARK_GAP
    local before, after = marks.before, marks.after
    before:SetSize(size, size)
    after:SetSize(size, size)
    before:ClearAllPoints()
    after:ClearAllPoints()
    before:SetPoint("RIGHT", edge, "LEFT", -gap, 0)
    after:SetPoint("LEFT", edge, "RIGHT", gap, 0)
    return true
end

-- Opposite faction crest by a player's name (factionIcon): Alliance or Horde, using
-- the game's own unit frame crests, so the other side is obvious at a glance,
-- flagged or not. A secret answer gets none.
Plate.FACTION_ATLAS = {
    Alliance = "UI-HUD-UnitFrame-Player-PVP-AllianceIcon",
    Horde = "UI-HUD-UnitFrame-Player-PVP-HordeIcon",
}
Plate.FACTION_SCALE = 1.15 -- usual size, as a fraction of the name's
Plate.FACTION_GAP = 3

-- Name color "custom" (friendly plates): the chosen color for a player, an NPC or
-- an opposite-faction player.
function Plate.CustomNameColor(c, isPlayer, other)
    local t = (other and c.nameOther) or (isPlayer and c.namePlayer) or (not isPlayer and c.nameNpc)
    return type(t) == "table" and t or WHITE
end

-- The unit's faction if it's a player of the other faction, else nil.
function Plate.OtherFaction(u)
    if not u or plain(UnitIsPlayer, u) ~= true then return nil end
    local theirs, mine = plain(UnitFactionGroup, u), plain(UnitFactionGroup, "player")
    if type(theirs) ~= "string" or type(mine) ~= "string" then return nil end
    if theirs ~= mine and Plate.FACTION_ATLAS[theirs] and Plate.FACTION_ATLAS[mine] then return theirs end
    return nil
end

-- The faction of a unit flagged for PvP (player or NPC: a town guard you'd
-- flag yourself attacking), else nil. Hidden in a PvP match, where it's secret.
function Plate.PvPFaction(u)
    if not u or plain(UnitIsPVP, u) ~= true then return nil end
    local theirs = plain(UnitFactionGroup, u)
    return type(theirs) == "string" and Plate.FACTION_ATLAS[theirs] and theirs or nil
end

function Plate.ShowFaction(p, faction)
    local icon = p.factionIcon
    if not icon then return end
    local atlas = faction and p.name:IsShown() and Plate.FACTION_ATLAS[faction]
    if atlas then
        icon:SetAtlas(atlas)
        p.factionOn = Plate.PlaceFaction(p)
    else
        p.factionOn = false
    end
    -- A big one takes room from what stacks past the name (your debuffs).
    if p.spotSig and p.spotSig.crest ~= Plate.FactionRoom(p, Plate.Cfg(p)) then Plate.PlaceSpots(p) end
    if p.factionOn or icon:IsShown() then
        local M = DUI.Motion
        M.AlphaTo(icon, p.factionOn and 1 or 0, M.FAST, true)
    end
end

-- The crest's size (factionIconScale), and how much bigger than usual that is.
function Plate.FactionSize(p, c)
    local nameSize = Plate.NameSize(p, c)
    local usual = math.max(8, math.floor(nameSize * Plate.FACTION_SCALE + 0.5))
    local size = math.max(8, math.floor(nameSize * (c.factionIconScale or Plate.FACTION_SCALE) + 0.5))
    return size, math.max(0, size - usual)
end

-- The room a big crest takes past the name.
function Plate.FactionRoom(p, c)
    return p.factionOn and select(2, Plate.FactionSize(p, c)) or 0
end

-- Left of the name (past the group mark when that sits before it). Over or under
-- the bar, a big one grows away from it, so it never covers the health.
function Plate.PlaceFaction(p)
    local icon = p.factionIcon
    local edge = icon and Plate.PlaceNameEdge(p)
    if not edge then return false end
    local c = Plate.Cfg(p)
    local size, extra = Plate.FactionSize(p, c)
    local gap = Plate.FACTION_GAP
    gap = gap + Plate.GroupMarkRoom(p, c, "before") + Plate.ClassIconRoom(p, c, "before")
    local spot = Plate.NameOnly(p, c) and "above" or (Plate.SpotOf(p, "name"))
    local y = 0
    if Plate.ABOVE[spot] then y = extra / 2 elseif Plate.OUTSIDE[spot] and not BESIDE[spot] then y = -extra / 2 end
    icon:SetSize(size, size)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", edge, "LEFT", -gap, y)
    return true
end

-- How far the group mark reaches out from the name on one side, with its gap.
function Plate.GroupMarkRoom(p, c, side)
    local mode = c.partyMark
    if not (p.groupMarkOn and p.groupMarks) then return 0 end
    if not ((mode == "around" and side ~= "above") or (mode == "before" and side == "before")) then return 0 end
    return math.max(6, math.floor(Plate.NameSize(p, c) * Plate.GROUP_MARK_SCALE + 0.5)) + Plate.GROUP_MARK_GAP
end

-- Class icon by a friendly player's name (friendly.classIcon "before" or "after"):
-- the icon picked for that class in the unit frames' Class icons setting, so it
-- matches the party and raid frames. NPCs have no class and get none.
Plate.CLASS_ICON_GAP = 3
Plate.CLASS_ICON_HALO = 0.55 -- the dark halo's strength
Plate.CLASS_ICON_HALO_SIZE = 1.7 -- the halo's size, as a fraction of the icon's
Plate.CLASS_ICON_LIFT = 1 -- above the name: the gap under it
Plate.CLASS_ICON_SIDES = { before = true, after = true, above = true }

-- The file and coordinates for a class's icon: the unit frames' pick, or
-- Daylight UI's own set when that module is off. who = the unit, whose spec's
-- icon it is when that's picked (retail). The last return: a square picture.
function Plate.ClassIconArt(token, who)
    if type(DUI.ClassIcon) == "function" then
        local file, l, r, t, b, square = DUI.ClassIcon(token, who)
        if file then return file, l or 0, r or 1, t or 0, b or 1, square end
    end
    if type(token) ~= "string" or not DUI.Gradients.CLASS_IDS[token] then return nil end
    return DUI.MEDIA .. "class\\" .. string.lower(token) .. ".tga", 0, 1, 0, 1
end

-- The side the icon goes on for this plate, or nil.
-- "above" only where the name has open sky over it (name-only, or a spot over
-- the bar); on or under the bar it would sit on the bar, so it goes before the name.
function Plate.ClassIconSide(p, c)
    if not p.friendly then return nil end
    local side = c.classIcon
    if not Plate.CLASS_ICON_SIDES[side] then return nil end
    if side == "above" and not (Plate.NameOnly(p, c) or Plate.ABOVE[c.namePos]) then return "before" end
    return side
end

-- The class of a friendly player plate's unit when it's plain, else nil. Where the
-- game hides it the plate shows no icon: a hidden class can't pick a file.
function Plate.ClassIconToken(p)
    local u = p.unit
    if not u or plain(UnitIsPlayer, u) ~= true then return nil end
    local token = plain(UnitClassBase, u)
    return type(token) == "string" and token or nil
end

function Plate.ClassIconSize(p, c)
    -- A share of the name's size, so it follows the name as that changes.
    return math.max(6, math.floor(Plate.NameSize(p, c) * (c.classIconScale or 1.3) + 0.5))
end

-- How far the class icon reaches out from the name on one side, with its gap
-- (for what sits past it: the faction crest).
function Plate.ClassIconRoom(p, c, side)
    if not p.classIconOn or Plate.ClassIconSide(p, c) ~= side then return 0 end
    return Plate.ClassIconSize(p, c) + (side == "above" and Plate.CLASS_ICON_LIFT or Plate.CLASS_ICON_GAP)
end

-- token: the unit's class, or nil for none. who: a sample, not the plate's unit.
function Plate.ShowClassIcon(p, token, who)
    local cls = p.classIcon
    if not cls then return end
    local c = Plate.Cfg(p)
    local file, l, r, t, b, square
    if token and Plate.ClassIconSide(p, c) and p.name:IsShown() then
        file, l, r, t, b, square = Plate.ClassIconArt(token, who or p.unit)
    end
    if file then
        square = square == true
        if cls.square ~= square then
            cls.square = square
            if square then cls.icon:AddMaskTexture(cls.round) else cls.icon:RemoveMaskTexture(cls.round) end
        end
        cls.icon:SetTexture(file)
        cls.icon:SetTexCoord(l, r, t, b)
        p.classIconOn = Plate.PlaceClassIcon(p)
    else
        p.classIconOn = false
    end
    -- Over the name it takes room from what stacks above it (your buffs).
    local up = Plate.ClassIconRoom(p, c, "above")
    if p.spotSig and p.spotSig.classUp ~= up then Plate.PlaceSpots(p) end
    if p.classIconOn or cls:IsShown() then
        local M = DUI.Motion
        M.AlphaTo(cls, p.classIconOn and 1 or 0, M.FAST, true)
    end
end

-- Beside the name, past the group mark on that side.
function Plate.PlaceClassIcon(p)
    local cls = p.classIcon
    local edge = cls and Plate.PlaceNameEdge(p)
    if not edge then return false end
    local c = Plate.Cfg(p)
    local side = Plate.ClassIconSide(p, c)
    if not side then return false end
    local size = Plate.ClassIconSize(p, c)
    local gap = Plate.CLASS_ICON_GAP + Plate.GroupMarkRoom(p, c, side)
    cls:SetSize(size, size)
    local halo = math.floor(size * Plate.CLASS_ICON_HALO_SIZE + 0.5)
    cls.halo:SetSize(halo, halo)
    cls:ClearAllPoints()
    if side == "above" then
        cls:SetPoint("BOTTOM", edge, "TOP", 0, Plate.CLASS_ICON_LIFT)
    elseif side == "before" then
        cls:SetPoint("RIGHT", edge, "LEFT", -gap, 0)
    else
        cls:SetPoint("LEFT", edge, "RIGHT", gap, 0)
    end
    return true
end

-- Whether a piece takes space now and how much: across (beside the bar) and up
-- (above or below it). Text widths only matter for the preview's fit.
local function room(p, piece, c, w, h)
    if piece == "name" then
        if not p.name:IsShown() then return false end
        -- One pixel above the name too, where the rows have always started.
        local up = Plate.NameSize(p, c) + 1 + math.max(Plate.ClassIconRoom(p, c, "above"), Plate.FactionRoom(p, c))
        if p.sub:IsShown() then up = up + 1 + p.subPx end
        return true, p.isSample and math.min(w + 20, textWidth(p.name, w)) or w + 20, up
    elseif piece == "quest" then
        if not p.quest:IsShown() then return false end
        local across = 0
        if p.isSample then
            across = textWidth(p.quest, 6) + (p.questCount:IsShown() and 1 + textWidth(p.questCount, 20) or 0)
        end
        return true, across, math.max(10, math.floor(h * 1.1 + 0.5))
    elseif piece == "marker" then
        if not p.marker:IsShown() then return false end
        local ms = c.markerSize or Plate.MARKER
        return true, ms, ms
    elseif BAR_TEXT[piece] then
        local fs = p[piece]
        -- The threat % reserves its space while enabled, shown or not: it comes and goes
        -- with every pull and nothing should jump.
        if piece == "threatPct" then
            if not p.threatPctOn then return false end
        elseif not fs:IsShown() then return false end
        local size = (piece == "percent" and (c.healthSize or 0)) or (piece == "threatPct" and (c.threatPctSize or 0))
            or (piece == "level" and (c.levelSize or 0)) or 0
        if size <= 0 then size = math.max(8, math.floor(h * 0.8 + 0.5)) end
        return true, p.isSample and textWidth(fs, 20) or 0, size
    elseif piece == "mobTarget" then
        -- Its space is kept while switched on, a target or not, so nothing moves as the
        -- mob picks one up and drops it.
        if not p.mobTargetOn then return false end
        return true, p.isSample and textWidth(p.mobTarget, 40) or 0, Plate.MobTargetSize(p, c)
    elseif piece == "execIcon" then
        -- Its space is kept while the style is on, lit or not, so nothing moves as the
        -- enemy drops into range (its alpha may be secret).
        if not p.execIconOn then return false end
        local size = Plate.ExecuteIconSize(h)
        return true, size, size
    elseif piece == "skull" then
        if DUI.IS_RETAIL or not p.isSample or p.friendly or c.dotSkull == false then return false end -- for the preview's fit
        local size = p.dotSkull:GetWidth()
        return true, size, size
    end
    local all = ns.cfg
    local on
    if piece == "helps" then
        on = p.friendly == true and type(all.friendly) == "table" and all.friendly.myBuffs == true
    else
        on = not p.friendly and all[piece] == true
    end
    if not on then return false end
    return true, ns.Auras.Room(piece, w)
end

-- The side of a spot's anchor point ("LEFT", "RIGHT" or "" for centered).
local function sideOf(point)
    return (point:find("LEFT") and "LEFT") or (point:find("RIGHT") and "RIGHT") or ""
end

-- The name and its guild or title line as one block: above the bar the line sits
-- closest to it, anywhere else under the name. Justified to the spot's side; on
-- the bar as wide as the space there.
local function placeName(p, L, rel, spot, nameOnly, nx, ny)
    local name, sub = p.name, p.sub
    name:ClearAllPoints()
    sub:ClearAllPoints()
    -- Off the bar a name keeps its whole length on one line, even past the plate's
    -- edges; on the bar it's held to the room there and cut short instead.
    if nameOnly then
        name:SetWidth(0)
        sub:SetWidth(0)
        p.nameJustify = "CENTER"
        name:SetJustifyH("CENTER")
        sub:SetJustifyH("CENTER")
        name:SetPoint("CENTER", p, "CENTER", nx, ny)
        sub:SetPoint("TOP", name, "BOTTOM", 0, -1)
        if p.groupMarkOn then Plate.PlaceGroupMark(p) end
        if p.classIconOn then Plate.PlaceClassIcon(p) end
        if p.factionOn then Plate.PlaceFaction(p) end
        return
    end
    local H = sideOf(L.point)
    local width = Plate.OUTSIDE[spot] and 0 or L.line
    -- With Shorten long names, a name on the bar leaves the health text its end of
    -- the bar (cut short by the client, so a secret name works too).
    local c = Plate.Cfg(p)
    if width > 0 and c.shortNames == true and p.percent:IsShown()
        and not Plate.OUTSIDE[c.percentPos or "right"] then
        local share = H == "" and 1 - 2 * Plate.SHORT_ROOM or 1 - Plate.SHORT_ROOM
        width = math.max(1, width * share)
    end
    name:SetWidth(width)
    sub:SetWidth(width)
    -- Kept to pass along (to the class text copies), since nothing should read it back
    -- from a text that may hold a secret name.
    p.nameJustify = H == "" and "CENTER" or H
    name:SetJustifyH(p.nameJustify)
    sub:SetJustifyH(p.nameJustify)
    if sub:IsShown() and Plate.ABOVE[spot] then
        sub:SetPoint(L.point, rel, L.relPoint, L.x, L.y)
        name:SetPoint("BOTTOM" .. H, sub, "TOP" .. H, 0, 1)
    else
        name:SetPoint(L.point, rel, L.relPoint, L.x, L.y)
        sub:SetPoint("TOP" .. H, name, "BOTTOM" .. H, 0, -1)
    end
    if p.groupMarkOn then Plate.PlaceGroupMark(p) end
    if p.classIconOn then Plate.PlaceClassIcon(p) end
    if p.factionOn then Plate.PlaceFaction(p) end
end

-- The quest mark, with its count on the side away from the bar (left of the ! when
-- centered).
local function placeQuest(p, L, rel)
    p.quest:ClearAllPoints()
    p.quest:SetPoint(L.point, rel, L.relPoint, L.x, L.y)
    p.questCount:ClearAllPoints()
    if sideOf(L.point) == "LEFT" then
        p.questCount:SetPoint("LEFT", p.quest, "RIGHT", 1, 0)
    else
        p.questCount:SetPoint("RIGHT", p.quest, "LEFT", -1, 0)
    end
end

-- The preview always shows the quest mark and the raid marker, so a row sharing
-- their spot is nudged back toward the bar to close the gap they leave there. On
-- a mob with no mark that gap is gone, and the same nudge laid the row over the
-- name. The room of each mark that's away is noted here...
local function noteMissing(p, x, piece, spot, lead)
    local size
    if piece == "marker" then size = x.c.markerSize or Plate.MARKER
    elseif piece == "quest" and x.c.quest ~= false and not BESIDE[spot] then
        size = math.max(10, math.floor(x.h * 1.1 + 0.5))
    end
    if size and Plate.OUTSIDE[spot] then x.missing[spot] = (x.missing[spot] or 0) + lead + size end
end

-- ...and taken off the row's nudge toward the bar, down to none of it. A nudge
-- away from the bar, or with every mark up, stays as set.
local function unmarked(x, spot, nx, ny)
    local gone = x.missing[spot]
    if not gone then return nx, ny end
    if spot == "outleft" then
        if nx > 0 then nx = math.max(0, nx - gone) end
    elseif spot == "outright" then
        if nx < 0 then nx = math.min(0, nx + gone) end
    elseif Plate.ABOVE[spot] then
        if ny < 0 then ny = math.min(0, ny + gone) end
    elseif ny > 0 then
        ny = math.max(0, ny - gone)
    end
    return nx, ny
end

local function place(p, x, piece)
    local spot, grow, nx, ny = Plate.SpotOf(p, piece)
    -- A name-only plate has no bar to place the name around, so it stays centered,
    -- but a friendly plate's name nudges still move it: the game puts the plate high
    -- over some models.
    if piece == "name" and x.nameOnly then
        spot, grow = "above", "center"
        if not p.friendly then nx, ny = 0, 0 end
    end
    local on, across, up = room(p, piece, x.c, x.w, x.h)
    if Plate.ROWS[piece] then nx, ny = unmarked(x, spot, nx, ny) end
    local box = x.box
    box.above, box.below, box.outL, box.outR = 0, 0, 0, 0
    local rel, lead = p.hp, piece == "name" and Plate.NAME_GAP or Plate.CHAIN_GAP
    local b = BESIDE[spot] and x.side[spot]
    if b then
        -- Beside the bar: past the last mark there (its far side, so a count's width
        -- counts) and any rows since. Not past the skull: a row's space is there with no
        -- aura showing, so it would float away.
        if piece == "skull" then b.dist, b.px = b.dist - b.px, 0 end
        lead = (b.rel == p.hp and b.px == 0) and Plate.BESIDE_GAP[piece] or Plate.CHAIN_GAP
        local off = b.px + lead - Spots.GAP
        if spot == "outleft" then box.outL = off else box.outR = off end
        rel = b.rel
    elseif x.used[spot] then
        -- Above or below the bar, or off a corner: past the earlier pieces.
        local off = x.used[spot] + lead - Spots.GAP
        if Plate.ABOVE[spot] then box.above = off else box.below = off end
    end
    -- The bar's texts: centering the text box leaves digits a pixel low (room for
    -- descenders), so both move up a pixel, the health text a bit further into the
    -- angled end than the rest.
    local cutR = box.cutR
    if piece == "percent" then box.cutR = cutR * 0.5 - 1 end
    local L = Spots.Layout(spot, grow, box, { x = nx, y = ny + (BAR_TEXT[piece] and Pixel.Px(p.hp, 1) or 0),
                                              line = Plate.ROWS[piece] and x.w or nil,
                                              icon = Plate.ROWS[piece] and ns.Auras.IconSize(piece) or nil,
                                              cornerGrow = Plate.CornerGrow(p, piece) })
    box.cutR = cutR
    if piece == "name" then
        placeName(p, L, rel, spot, x.nameOnly, nx, ny)
    elseif piece == "quest" then
        placeQuest(p, L, rel)
    elseif SINGLE[piece] then
        local region = p[SINGLE[piece]]
        region:ClearAllPoints()
        region:SetPoint(L.point, rel, L.relPoint, L.x, L.y)
    else
        -- A row: the client's container or the preview's stand-in (Auras.ShowSample
        -- places a new one from here).
        local at = p.spotAt[piece] or {}
        p.spotAt[piece] = at
        at.L, at.rel = L, rel
        local f = p.auras and p.auras[piece]
        if f then ns.Auras.Place(f, piece, at, p) end
        f = p.sampleAuras and p.sampleAuras[piece]
        if f then ns.Auras.Place(f, piece, at, p) end
    end
    if not on then
        noteMissing(p, x, piece, spot, lead)
        return
    end
    local r = x.reach
    if b then
        if Plate.ROWS[piece] then
            b.px = b.px + lead + across
        else
            b.rel = (piece == "quest" and p.questCount:IsShown() and p.questCount) or (piece == "quest" and p.quest)
                or (SINGLE[piece] and p[SINGLE[piece]]) or p.name
            b.px = 0
        end
        b.dist = b.dist + lead + across
        if r then
            local k = spot == "outleft" and "left" or "right"
            r[k] = math.max(r[k], b.dist + math.abs(nx))
            local over = math.max(0, up / 2 - x.h / 2)
            r.up, r.down = math.max(r.up, over + math.max(0, ny)), math.max(r.down, over + math.max(0, -ny))
        end
    elseif x.used[spot] then
        local far = x.used[spot] + lead + up
        x.used[spot] = far
        if r and piece == "name" and x.nameOnly then
            -- A name-only plate's name sits on the plate's middle, not over the bar: the
            -- class icon reaches up from it, the guild line down.
            local half = Plate.NameSize(p, x.c) / 2 - x.h / 2
            r.up = math.max(r.up, half + Plate.ClassIconRoom(p, x.c, "above") + math.max(0, ny))
            r.down = math.max(r.down, half + (p.sub:IsShown() and 1 + p.subPx or 0) + math.max(0, -ny))
        elseif r then
            if Plate.ABOVE[spot] then r.up = math.max(r.up, far + math.max(0, ny))
            else r.down = math.max(r.down, far + math.max(0, -ny)) end
            if spot ~= "above" and spot ~= "below" then
                local k = spot:find("left$") and "left" or "right"
                r[k] = math.max(r[k], Spots.GAP + across + math.abs(nx))
            end
        end
    end
end

-- Places every piece at its spot. Called from Plate.Layout (p.spotsStale, every
-- time), and when something it lines up with shows or hides (guild line, quest
-- mark or count, raid marker) or the combo points arrive or leave; otherwise it
-- returns at once. The preview plate also records how far the pieces reach
-- (p.spotReach, Sample.lua).
function Plate.PlaceSpots(p)
    local c = Plate.Cfg(p)
    if not c then return end
    local Combo = ns.Combo
    local lift = Combo and Combo.Lift(p) or 0
    local drop = (Combo and Combo.Drop(p) or 0) + ns.Power.Drop(p)
    local sub, quest, count, marker = p.sub:IsShown(), p.quest:IsShown(), p.questCount:IsShown(), p.marker:IsShown()
    local classUp, crest = Plate.ClassIconRoom(p, c, "above"), Plate.FactionRoom(p, c)
    local s = p.spotSig
    if not s then
        s = {}
        p.spotSig = s
        p.spotsStale = true
    end
    if not p.spotsStale and s.sub == sub and s.subPx == p.subPx and s.quest == quest and s.count == count and s.marker == marker
        and s.lift == lift and s.drop == drop and s.classUp == classUp and s.crest == crest then
        return
    end
    p.spotsStale = nil
    s.sub, s.subPx, s.quest, s.count, s.marker, s.lift, s.drop = sub, p.subPx, quest, count, marker, lift, drop
    s.classUp, s.crest = classUp, crest

    local x = p.spotCtx
    if not x then
        x = { used = {}, side = { outleft = {}, outright = {} }, box = {}, missing = {} }
        p.spotCtx = x
    end
    local hp = p.hp
    x.c, x.w, x.h = c, hp:GetWidth(), hp:GetHeight()
    x.nameOnly = Plate.NameOnly(p, c)
    local u = x.used
    u.above, u.below = lift, ns.Cast.GAP + drop + c.castHeight
    u.outtopleft, u.outtopright, u.outbottomleft, u.outbottomright = 0, 0, 0, 0
    for k in pairs(x.missing) do x.missing[k] = nil end
    for _, b in pairs(x.side) do b.rel, b.px, b.dist = hp, 0, 0 end
    Plate.SpotBox(p, x.box)
    x.reach = nil
    if p.isSample then x.reach = { up = 0, down = 0, left = 0, right = 0 } end
    p.spotAt = p.spotAt or {}

    local nameLast = not x.nameOnly and BESIDE[(Plate.SpotOf(p, "name"))]
    if not nameLast then place(p, x, "name") end
    for i = 2, #Plate.SPOT_ORDER do place(p, x, Plate.SPOT_ORDER[i]) end
    if nameLast then place(p, x, "name") end
    for _, piece in ipairs(Plate.SPOT_LAST) do place(p, x, piece) end
    p.spotReach = x.reach
    -- The target arrows go past everything placed around the bar.
    p.arrowUp, p.arrowL, p.arrowR = u.above, x.side.outleft.dist, x.side.outright.dist
    Plate.PlaceArrows(p)
    Plate.PlaceFocus(p)
end

-- Target arrow size and position: above the bar past what sits there, or beside
-- it past what's on each side.
function Plate.PlaceArrows(p)
    local c = cfg()
    local arrows = p.arrows
    if not (arrows and c) or (c.targetArrows or "none") == "none" then return end
    local size = tonumber(c.targetArrowSize) or 16
    local gap, hp = Plate.ARROW_GAP, p.hp
    for _, a in pairs(arrows) do
        a:SetSize(size, size)
        a:ClearAllPoints()
    end
    arrows.top:SetPoint("BOTTOM", hp, "TOP", 0, (p.arrowUp or 0) + gap)
    -- The preview fits what's over the bar, the top arrow too.
    local reach = p.isSample and p.spotReach
    if reach and c.targetArrows == "top" then reach.up = math.max(reach.up, (p.arrowUp or 0) + gap + size) end
    arrows.left:SetPoint("RIGHT", hp, "LEFT", -((p.arrowL or 0) + gap), 0)
    arrows.right:SetPoint("LEFT", hp, "RIGHT", (p.arrowR or 0) + gap, 0)
end

-- Shows the arrows pointing at your target (on: it's your target and has a bar),
-- fading in FAST and out, in the accent or their own color.
function Plate.ShowArrows(p, on)
    local arrows = p.arrows
    if not arrows then return end
    local c = cfg()
    local mode = on and c and c.targetArrows or "none"
    if mode ~= "none" then
        Plate.PlaceArrows(p)
        local r, g, b
        local own = c.targetArrowColor
        if c.targetArrowPaint == "custom" and type(own) == "table" and type(own[1]) == "number" then
            r, g, b = own[1], own[2], own[3]
        else
            r, g, b = Style.Accent()
        end
        for _, a in pairs(arrows) do a:SetVertexColor(r, g, b, 1) end
    end
    local M = DUI.Motion
    for key, a in pairs(arrows) do
        local want = (mode == "sides" and key ~= "top") or (mode == "top" and key == "top")
        if want or a:IsShown() then M.AlphaTo(a, want and 1 or 0, M.FAST, true) end
    end
    Plate.PlaceFocus(p) -- over your target's top arrow, if any
end

-- The group focus mark over the bar, past what sits above it and past your
-- target's top arrow on the same plate.
function Plate.PlaceFocus(p)
    local m = p.focusMark
    if not (m and p.focusOn) then return end
    local c = cfg()
    local gap = Plate.ARROW_GAP
    local up = (p.arrowUp or 0) + gap
    if p.markOn and c and c.targetArrows == "top" then up = up + (tonumber(c.targetArrowSize) or 16) + gap end
    for i, a in ipairs(m) do
        a:SetSize(Plate.FOCUS_SIZE, Plate.FOCUS_SIZE)
        a:ClearAllPoints()
        a:SetPoint("BOTTOM", p.hp, "TOP", 0, up + (i - 1) * Plate.FOCUS_STEP)
    end
    local reach = p.isSample and p.spotReach
    if reach then reach.up = math.max(reach.up, up + (#m - 1) * Plate.FOCUS_STEP + Plate.FOCUS_SIZE) end
end

-- Shows the group focus mark (on: most of your group targets this enemy) in the
-- accent, fading FAST in and out. Never on a plate with no bar.
function Plate.ShowFocus(p, on)
    local m = p.focusMark
    if not m then return end
    on = on == true and p.hp:IsShown()
    local was = p.focusOn == true
    p.focusOn = on
    if on then
        Plate.PlaceFocus(p)
        local r, g, b = Style.Accent()
        for _, a in ipairs(m) do a:SetVertexColor(r, g, b, 1) end
    end
    if on == was then return end
    local M = DUI.Motion
    for _, a in ipairs(m) do M.AlphaTo(a, on and 1 or 0, M.FAST, true) end
end

-- Guild or title line text size: its own setting, else a fraction of the name's.
-- job: the NPC title's, else the guild's.
function Plate.SubSize(c, job)
    local size = c.guildSize
    if job then size = c.roleSize end
    if type(size) == "number" and size > 0 then return size end
    return math.max(8, math.floor(c.nameSize * Plate.SUB_SCALE + 0.5))
end

-- Sizes the line for what it holds now (p.subJob). Guild and title share one text,
-- so a plate reused for another kind of unit changes here.
function Plate.SizeSub(p, c)
    local px = Plate.SubSize(c, p.subJob)
    if p.subPx == px then return end
    p.subPx = px
    Style.SetTextSize(p.sub, px)
end

-- Whether the guild uses its player's class color (the default).
function Plate.GuildInClass(c)
    return c.guildColor ~= "white" and c.guildColor ~= "custom"
end

-- White or one chosen color. False: the caller sets the line's color. A line a
-- plugin holds (DaylightUI.API's Paint, "guild") is left as it is.
function Plate.PaintSub(p, mode, custom)
    if Plate.Owned("guild") then return true end
    if mode == "white" then
        Style.InkText(p.sub, "VALUE")
    elseif mode == "custom" and type(custom) == "table" then
        DUI.Palette.Paint(p.sub, "SetTextColor", custom, 1)
    else
        return false
    end
    return true
end

-- With the name: a player's <guild>, or an NPC's title.
-- noClassText: the caller runs Plate.UpdateColor next, which redoes it.
function Plate.UpdateSub(p, noClassText)
    local c, u = Plate.Cfg(p), p.unit
    local shown = false
    p.guild = nil -- the guild shown (maybe secret), for Plate.UpdateClassText
    local isPlayer = plain(UnitIsPlayer, u) == true
    p.subJob = not isPlayer
    Plate.SizeSub(p, c)
    if isPlayer then
        -- Guild in the player's class color, an NPC title in tan. Either can have its own
        -- color instead.
        if not Plate.PaintSub(p, c.guildColor, c.guildCustom) then
            local _, token = UnitClass(u)
            p.sub:SetTextColor(Style.ClassTextColor(token))
        end
        if c.guild and GetGuildInfo then
            local guild = GetGuildInfo(u)
            if isSecret(guild) then
                shown = pcall(p.sub.SetFormattedText, p.sub, "<%s>", guild)
            elseif type(guild) == "string" and guild ~= "" then
                p.sub:SetFormattedText("<%s>", guild)
                shown = true
            end
            if shown then p.guild = { guild } end
        end
    elseif c.role then
        if not Plate.PaintSub(p, c.roleColor, c.roleCustom) then
            local sc = Plate.SUB_COLOR
            DUI.Palette.Paint(p.sub, "SetTextColor", sc, 1)
        end
        local role = Plate.RoleOf(u)
        if role then
            p.sub:SetText(role)
            shown = true
        end
    end
    -- The line belongs to the name: with names off it goes too, or a player's guild
    -- would float over a bar with no name above it.
    p.sub:SetShown(shown and not (p.minion or p.minionBar) and Plate.NameShown(p, c))
    Plate.PlaceSpots(p)
    if not noClassText then Plate.UpdateClassText(p) end
    Plate.Painted(p)
end

-- arrive: from RAID_TARGET_UPDATE, a newly set marker fades in FAST (like the unit
-- frames' UF.MarkerIn; the index is always secret, so only "none to one" can be
-- detected). A freshly shown plate snaps.
function Plate.UpdateMarker(p, arrive)
    local i = GetRaidTargetIndex(p.unit)
    local shown = false
    if isSecret(i) then
        -- Can't test a secret; picking the cell fails if there's no marker.
        shown = pcall(p.marker.SetSpriteSheetCell, p.marker, i, Plate.MARKER_ROWS, Plate.MARKER_COLS)
    elseif type(i) == "number" then
        p.marker:SetSpriteSheetCell(i, Plate.MARKER_ROWS, Plate.MARKER_COLS)
        shown = true
    end
    local was = p.marker:IsShown()
    p.marker:SetShown(shown)
    if arrive and shown and not was then
        local M = DUI.Motion
        M.Tween(p.marker, 0, 1, M.FAST, function(a) p.marker:SetAlpha(a) end)
    end
    Plate.PlaceSpots(p) -- pieces lined up with it close up or make room
end

-- Whether a unit is part of one of your quests with something left to do, from
-- its tooltip, outside instances (where the game makes it secret). Second value:
-- the first unfinished objective's progress ("4/10", "45%").
-- How many quests are in your log (plain), or nil when the game won't say.
function Plate.QuestCount()
    local QL = C_QuestLog
    if type(QL) ~= "table" or type(QL.GetNumQuestLogEntries) ~= "function" then return nil end
    local ok, _, n = pcall(QL.GetNumQuestLogEntries)
    if not ok or isSecret(n) or type(n) ~= "number" then return nil end
    return n
end

-- Your log's completion state as one string: each quest's id and its objectives'
-- finished flags. Changes when an objective finishes or reopens (you sold or
-- destroyed some of the items), not on a progress tick. nil when the game won't
-- say; secret parts read "?".
local sigParts = {}
function Plate.QuestSig()
    local QL = C_QuestLog
    if type(QL) ~= "table" or type(QL.GetNumQuestLogEntries) ~= "function"
        or type(QL.GetInfo) ~= "function" or type(QL.GetQuestObjectives) ~= "function" then return nil end
    local ok, n = pcall(QL.GetNumQuestLogEntries)
    if not ok or isSecret(n) or type(n) ~= "number" then return nil end
    local k = 0
    for i = 1, n do
        local okI, info = pcall(QL.GetInfo, i)
        local id = okI and type(info) == "table" and info.questID
        if type(id) == "number" and not isSecret(id) and not isSecret(info.isHeader) and info.isHeader ~= true then
            k = k + 1
            sigParts[k] = id
            local okO, objs = pcall(QL.GetQuestObjectives, id)
            if okO and type(objs) == "table" then
                for _, o in ipairs(objs) do
                    local done = type(o) == "table" and o.finished
                    k = k + 1
                    sigParts[k] = isSecret(done) and "?" or (done == true and "1" or "0")
                end
            end
        end
    end
    for j = #sigParts, k + 1, -1 do sigParts[j] = nil end
    return table.concat(sigParts, ",", 1, k)
end

-- Whether your quest log is empty (then no plate needs its tooltip read). Unknown
-- answers count as "has quests".
function Plate.NoQuests()
    return Plate.QuestCount() == 0
end

-- Whether a tooltip's quest player line (in a group, each member's name above their
-- objectives) is you. me is your first name; the line can include the last name
-- too, so only the first word is compared.
function Plate.IsMyQuestLine(text, me)
    if type(text) ~= "string" or type(me) ~= "string" or me == "" then return false end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:match("^%s*(.-)%s*$")
    if text:sub(1, #me) ~= me then return false end
    local rest = text:sub(#me + 1)
    return rest == "" or rest:find("^[%s%-]") ~= nil
end

-- Read inside dungeons too: the game's tooltip lists quest lines there, and any
-- line that comes back secret is skipped below.
function Plate.IsQuestUnit(u)
    -- Players are never quest targets, so their tooltips aren't read.
    if plain(UnitIsPlayer, u) == true or Plate.NoQuests() then return false end
    if C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret and plain(C_Secrets.ShouldUnitIdentityBeSecret, u) ~= false then
        return false
    end
    local info = unitTooltip(u)
    local types = Enum and Enum.TooltipDataLineType
    if type(info) ~= "table" or type(info.lines) ~= "table" or not types then return false end
    local me = plain(UnitName, "player")
    local mine = true
    for _, line in ipairs(info.lines) do
        local kind, text = line.type, line.leftText
        if not isSecret(kind) and not isSecret(text) then
            if kind == types.QuestTitle then
                mine = true
            elseif kind == types.QuestPlayer then
                mine = Plate.IsMyQuestLine(text, me)
            elseif kind == types.QuestObjective and mine and type(text) == "string" then
                local have, need = string.match(text, "(%d+)/(%d+)")
                if have and have ~= need then return true, have .. "/" .. need end
                local pct = string.match(text, "(%d+)%%")
                if pct and pct ~= "100" then return true, pct .. "%" end
            end
        end
    end
    return false
end

-- What the Quests module says this unit is needed for (questIcon): kind (kill,
-- loot, use, explore) and the quest's color. Uses the GUID only when plain.
function Plate.QuestKind(p)
    local fn = DUI.QuestKindForUnit
    if type(fn) ~= "function" or p.isSample then return nil end
    local guid = UnitGUID(p.unit)
    if type(guid) ~= "string" or isSecret(guid) then return nil end
    local ok, kind, r, g, b = pcall(fn, guid)
    if not ok or type(kind) ~= "string" then return nil end
    return kind, r, g, b
end

function Plate.UpdateQuest(p)
    local c = cfg()
    local isQuest, progress = false, nil
    if (c.quest or c.questBar) and not p.friendly then isQuest, progress = Plate.IsQuestUnit(p.unit) end
    p.questUnit = isQuest
    -- Quest mobs in their own color (questBar): repaint only when that changed.
    if p.colored and Plate.MobKind(p, Plate.Cfg(p)) ~= p.kind then Plate.UpdateBarColor(p) end
    local shown = isQuest and c.quest and true or false
    -- The count ("4/10") just left of the !, the raid marker past both.
    local counted = shown and cfg().questCount and progress ~= nil or false
    local text = counted and progress or ""
    local kind, r, g, b
    if shown and cfg().questIcon ~= false then kind, r, g, b = Plate.QuestKind(p) end
    -- Runs on every plate for every quest log burst, so only touch it on a change
    -- (the count is a plain string read from the tooltip).
    if p.questShownNow == shown and p.questTextNow == text and p.questKindNow == kind and p.questRNow == r then return end
    local appear = shown and not p.questShownNow
    p.questShownNow, p.questTextNow, p.questKindNow, p.questRNow = shown, text, kind, r
    if kind then
        -- A see-through image drawn inline holds the mark's space; the symbol
        -- (its dark edge is part of its own image) goes over it.
        p.quest:SetText("|T" .. DUI.MEDIA .. "mask-none.png:0|t")
        p.questArt.icon:SetTexture(DUI.MEDIA .. "objective-" .. kind .. ".png")
        p.questArt.icon:SetVertexColor(r or 1, g or 1, b or 1)
    else
        p.quest:SetText("!")
    end
    p.quest:SetShown(shown)
    p.questArt:SetShown(kind ~= nil)
    p.questCount:SetText(text)
    p.questCount:SetShown(counted)
    -- A new mark fades in FAST, since it matters in combat too.
    if appear then
        local M = DUI.Motion
        M.Tween("plates:quest:" .. tostring(p), 0, 1, M.FAST, function(a)
            p.quest:SetAlpha(a)
            p.questArt:SetAlpha(a)
        end)
    end
    Plate.PlaceSpots(p)
end

-- Other plates fade while your target is on a plate (dimOthers, to dimAlpha); your
-- target and any casting plate stay full. Plate.hasTarget is set by
-- Manager.UpdateTargets. Back up FAST (a cast must be seen at once), down at
-- NORMAL; snaps for a freshly shown plate. An enemy out of your reach fades the
-- same way (rangeFade, p.outOfRange from Range.lua), to the lower of the two.
Plate.hasTarget = false
function Plate.Dim(p, snap)
    local c = cfg()
    local goal = 1
    local full = p.isTarget or ns.Cast.Shown(p)
    if c.dimOthers and Plate.hasTarget and not full then
        goal = c.dimAlpha or 0.5
    end
    if c.rangeFade and p.outOfRange and not full then
        goal = math.min(goal, c.rangeAlpha or 0.5)
    end
    if p.idle and not full then goal = math.min(goal, c.dullAlpha or 0.6) end
    if p.dimGoal == goal then return end
    local from = p.dimGoal or 1
    p.dimGoal = goal
    local M = DUI.Motion
    M.Tween(p, snap and goal or from, goal,
        goal > from and M.FAST or M.NORMAL, function(v) p:SetAlpha(v) end)
end

local queueContent -- set with the next-frame queue below

-- Marks your target as configured: a colored outline, a colored glow, or nothing.
function Plate.UpdateTarget(p)
    local target
    if p.isSample then target = p.sampleTarget == true else target = plain(UnitIsUnit, p.unit, "target") == true end
    local was = p.isTarget == true
    p.isTarget = target
    if target and not was and not p.isSample and p.unit then queueContent(p) end
    if was ~= target and p.unit and p.colored then ns.Cues.Idle(p) end
    -- Power bar on your target only: it comes and goes with the target.
    if p.powerSet and was ~= target then ns.Power.Refresh(p) end
    ns.Minion.Target(p, target)
    local c = cfg()
    -- A name-only plate has no bar to mark (the ring would outline nothing).
    local style = (target and p.hp:IsShown()) and c.targetStyle or "none"
    -- Called for every plate whenever a plate comes or goes. If nothing changed (and
    -- no setting or style change since), there's nothing to repaint.
    -- Threat on the border also colors the outline around it (ApplyThreatBorder).
    local threat = c.threatBorder and p.threatNow or nil
    local marked = target and p.hp:IsShown()
    if p.markStyle == style and p.markGen == Plate.gen and p.markThreat == threat and p.markOn == marked then return end
    p.markStyle, p.markGen, p.markThreat, p.markOn = style, Plate.gen, threat, marked
    if style == "outline" then
        local r, g, b = Plate.TargetColor(c, c.targetOutline)
        if threat then r, g, b = threat[1], threat[2], threat[3] end
        local sweep = not threat and c.targetAccent and Style.AccentSweep()
        local lo, hi
        if sweep and sweep ~= "daylight" then lo, hi = Style.AccentPair() end
        local round = p.outline.round or NONE
        for key, tex in pairs(p.outline.pieces) do
            local long = key == "TOP" or key == "BOTTOM"
            -- A curved corner keeps its own texture (Plate.LayoutRing).
            if not round[key] then
                tex:SetTexture((sweep == "daylight" and long) and Style.GRADIENT_FILE or Plate.LINE)
            end
            if sweep then
                -- Long edges carry the whole sweep (Daylight's image, or the class pair across a
                -- plain line); the ends take its first and last colors.
                local right = key:find("RIGHT") ~= nil
                local a = sweep == "daylight" and Style.GRADIENT[right and 2 or 1] or (right and hi or lo)
                if long and lo and tex.SetGradient then
                    tex:SetVertexColor(1, 1, 1, 1)
                    Style.Gradient(tex, "HORIZONTAL", lo[1], lo[2], lo[3], 1, hi[1], hi[2], hi[3], 1)
                else
                    if long and sweep == "daylight" then a = WHITE end
                    DUI.Palette.Paint(tex, "SetVertexColor", a, 1)
                end
            else
                tex:SetVertexColor(r, g, b, 1)
            end
        end
    end
    Plate.ShowRing(p.outline, style == "outline")
    Plate.ShowCircle(p, style == "outline" and c.targetLight ~= "none" and c.targetLight, c, threat)
    if style == "glow" then
        local r, g, b = Plate.TargetColor(c, c.targetGlow)
        for _, tex in pairs(p.glow.pieces) do tex:SetVertexColor(r, g, b, Plate.GLOW_ALPHA) end
    end
    Plate.ShowRing(p.glow, style == "glow")
    Plate.ShowArrows(p, marked)
end

-- An animated light on your target's outline in the picked style (on = its key),
-- the main buttons' glow laid round the bar's angled end. They take the threat color when the border shows threat,
-- else the accent's two ends, or the outline color with the accent off.
-- The health bar's corners for W.GlowAround: how far in each sits (p.ends).
function Plate.GlowCuts(p)
    local e, t = p.ends or {}, p.glowCuts or {}
    p.glowCuts = t
    t.tl, t.tr, t.br, t.bl = e.lT or 0, e.rT or 0, e.rB or 0, e.lB or 0
    return t
end

-- Which outline corners are curved (Plate.LayoutRing) and how much, so the lights
-- turn them on the curve. Filled in place: the light reads it every frame.
function Plate.GlowRound(p)
    local round, r, t = p.outline.round or {}, p.body and p.body.radius or 0, p.glowRound or {}
    p.glowRound = t
    t.tl = round.TOPLEFT and r or 0
    t.tr = round.TOPRIGHT and r or 0
    t.br = round.BOTTOMRIGHT and r or 0
    t.bl = round.BOTTOMLEFT and r or 0
    return t
end

function Plate.ShowCircle(p, on, c, threat)
    local W = DUI.Widgets
    if not W or not W.GlowAround then return end
    if not on then W.GlowAround(p.outline, false); return end
    local lo
    if threat then lo = threat
    elseif not c.targetAccent then lo = c.targetOutline end
    local depth = Pixel.Px(p.hp, Plate.OUTLINE_PX)
    W.GlowAround(p.outline, true, {
        style = on, frame = p.hp, inset = -depth, thick = depth, cuts = Plate.GlowCuts(p), round = Plate.GlowRound(p),
        scale = Plate.CIRCLE_SCALE,
        lo = lo, parent = p.outline, layer = "OVERLAY", sub = 4,
    })
end

-- A target ring draws on from left to right over WIPE_TIME, eased out, starting
-- the frame you target so the information is never late. On untarget it runs back
-- right to left, then hides; either way it reverses from where it is (ring.wipeP,
-- 0 to 1). Drawn with the ring's own pieces: left side and corners at once, top and
-- bottom edges growing (one anchor plus a width), then the right side and corners
-- growing on from where the edges end (capStep). No clip frame: clipping is
-- expensive to draw and cost frames on every target switch. Motion off: all at once.
Plate.WIPE_TIME = 0.5 -- a bit slower than SLOW (0.4 felt fast)
Plate.WIPE_RIGHT = 0.85 -- how far across the sweep is when the gleams start to fade

local WHOLE = { 0, 1, 0, 1 }

-- One piece of the right end, k of its width drawn, cropped so its art stays put.
-- Shown and hidden by alpha, whole at 1.
local function crop(tex, tc, width, k)
    tex:SetWidth(math.max(0.001, width * k))
    tex:SetTexCoord(tc[1], tc[1] + (tc[2] - tc[1]) * k, tc[3], tc[4])
    tex:SetAlpha(k > 0 and 1 or 0)
end

local function capCoords(ring, key)
    return (ring.soft and RING_COORDS[key]) or (ring.edges.r > 0 and Style.SHELL_ART.CORNER_COORDS[key]) or WHOLE
end

-- The right corners, hung by their left edges so they grow outward.
local function capHang(ring)
    local e, g = ring.pieces, ring.edges
    e.TOPRIGHT:ClearAllPoints()
    e.TOPRIGHT:SetPoint("TOPLEFT", g.frame, "TOPRIGHT", -g.topCut - g.r, g.depth)
    e.BOTTOMRIGHT:ClearAllPoints()
    e.BOTTOMRIGHT:SetPoint("BOTTOMLEFT", g.frame, "BOTTOMRIGHT", -g.bottomCut - g.r, -g.depth)
end

-- The right end with the front `run` past where its corners begin.
local function capStep(ring, run)
    local e, g = ring.pieces, ring.edges
    local depth, size = g.depth, g.depth + g.r
    local k = size > 0 and math.max(0, math.min(1, run / size)) or 1
    crop(e.TOPRIGHT, capCoords(ring, "TOPRIGHT"), size, k)
    crop(e.BOTTOMRIGHT, capCoords(ring, "BOTTOMRIGHT"), size, k)
    crop(e.RIGHT, ring.soft and RING_COORDS.RIGHT or WHOLE, depth,
        depth > 0 and math.max(0, math.min(1, (run - g.r) / depth)) or 1)
end

-- One long edge: `at` of the way to the right corner, then `run` on under its
-- curve. Returns how far it's drawn.
local function edgeStep(ring, tex, room, full, at, run)
    local width = math.min(full, room * at + run)
    local drawn = math.max(0.001, width)
    tex:SetWidth(drawn)
    -- A gradient edge keeps its colors in place: cropped, not squeezed.
    if not ring.soft then tex:SetTexCoord(0, full > 0 and math.max(0, width / full) or 1, 0, 1) end
    return drawn
end

-- Everything about a sweep that stays the same from one frame to the next: the
-- anchors, and how far each edge has to go. Kept on ring.edges, which
-- Plate.LayoutRing makes anew, so a new layout is hung again.
local function wipeHang(ring, g, w)
    local e = ring.pieces
    g.hung, g.run = w, nil
    g.top = w - g.topStart - g.topCut - g.r
    g.bottom = w - g.bottomStart - g.bottomCut - g.r
    g.along, g.cap = math.max(0, (g.top + g.bottom) / 2), g.depth + g.r
    e.TOP:ClearAllPoints()
    e.TOP:SetPoint("BOTTOMLEFT", g.frame, "TOPLEFT", g.topStart, 0)
    e.BOTTOM:ClearAllPoints()
    e.BOTTOM:SetPoint("TOPLEFT", g.frame, "BOTTOMLEFT", g.bottomStart, 0)
    capHang(ring)
    hangGleams(ring)
end

-- Runs every frame of a sweep, on your old and new target's plates at once, so
-- it only touches what moved.
local function wipeStep(ring, p)
    ring.wipeP = p
    local e, g = ring.pieces, ring.edges
    if not g then return end
    local w = g.frame:GetWidth()
    if g.hung ~= w then wipeHang(ring, g, w) end
    -- The edges run to the corners, then the right end takes over at the same speed.
    local along, cap = g.along, g.cap
    local front = (along + cap) * p
    local at = along > 0 and math.min(1, front / along) or 1
    local run = p >= 1 and cap or math.max(0, front - along)
    local top = edgeStep(ring, e.TOP, g.top, w - g.topStart - g.topEnd, at, run)
    local bottom = edgeStep(ring, e.BOTTOM, g.bottom, w - g.bottomStart - g.bottomEnd, at, run)
    if g.run ~= run then
        g.run = run
        capStep(ring, run)
    end
    local gl = ring.gleams
    if not gl then return end
    local a = 1
    if p < 0.08 then a = p / 0.08
    elseif p > Plate.WIPE_RIGHT then a = math.max(0, 1 - (p - Plate.WIPE_RIGHT) / (1 - Plate.WIPE_RIGHT)) end
    a = a * Plate.GLEAM.alpha
    stepGleam(gl.TOP, a, top)
    stepGleam(gl.BOTTOM, a, bottom)
end

Plate.WipeStep = wipeStep

-- Back to the ring's own layout (both edges pinned at both ends).
local function wipeDone(ring)
    local e, g = ring.pieces, ring.edges
    hideGleams(ring)
    if not g then return end
    g.hung = nil
    capHang(ring)
    capStep(ring, g.depth + g.r)
    if not ring.soft then e.TOP:SetTexCoord(0, 1, 0, 1); e.BOTTOM:SetTexCoord(0, 1, 0, 1) end
    e.TOP:ClearAllPoints()
    e.TOP:SetPoint("BOTTOMLEFT", g.frame, "TOPLEFT", g.topStart, 0)
    e.TOP:SetPoint("BOTTOMRIGHT", g.frame, "TOPRIGHT", -g.topEnd, 0)
    e.BOTTOM:ClearAllPoints()
    e.BOTTOM:SetPoint("TOPLEFT", g.frame, "BOTTOMLEFT", g.bottomStart, 0)
    e.BOTTOM:SetPoint("TOPRIGHT", g.frame, "BOTTOMRIGHT", -g.bottomEnd, 0)
end

-- Off at once, no sweep: the unit is gone, and a reused plate must never play the
-- previous unit's outline fading away.
function Plate.DropRing(ring)
    -- Never lit (most plates, each time one leaves): nothing to restore.
    if not ring:IsShown() and not ring.wipeDir then return end
    if ring.glowDriver then DUI.Widgets.GlowAround(ring, false) end
    ring.wipeToken = nil
    DUI.Motion.Tween(ring, 0, 0, 0) -- stops a sweep in progress
    ring.wipeDir, ring.wipeP = nil, 0
    wipeDone(ring)
    ring:Hide()
end

function Plate.ShowRing(ring, on)
    local showing = ring:IsShown() and ring.wipeDir ~= "out"
    if on == showing then return end
    ring.wipeToken = nil
    if not DUI.Motion.On() then
        DUI.Motion.Tween(ring, 0, 0, 0) -- stops a sweep in progress
        ring.wipeDir, ring.wipeP = nil, on and 1 or 0
        wipeDone(ring)
        ring:SetShown(on)
        return
    end
    local from = ring:IsShown() and (ring.wipeP or 1) or 0
    local to = on and 1 or 0
    wipeStep(ring, from)
    ring:Show()
    ring.wipeDir = on and "in" or "out"
    local token = {}
    ring.wipeToken = token
    DUI.Motion.Tween(ring, from, to, Plate.WIPE_TIME * math.abs(to - from), function(v)
        if ring.wipeToken ~= token then return end
        ring.wipeP = v
        wipeStep(ring, v)
    end, function()
        if ring.wipeToken ~= token then return end
        ring.wipeToken, ring.wipeDir, ring.wipeP = nil, nil, to
        wipeDone(ring)
        if not on then ring:Hide() end
    end)
end

-- Mouseover highlight strength, 0 to 1 (hoverLight setting).
function Plate.HoverLight()
    local k = ns.cfg and tonumber(ns.cfg.hoverLight)
    return k and math.max(0, math.min(1, k)) or Plate.HOVER
end

-- Plate.hovered: the one plate lit for the mouse (Manager clears it).
function Plate.UpdateHover(p)
    local on = plain(UnitIsUnit, p.unit, "mouseover") == true
    -- Brightness from hoverLight (0 = never lit). Its alpha is the color's alpha; the
    -- client treats them as one number.
    local k = Plate.HoverLight()
    p.hover:SetAlpha(k)
    p.hover:SetShown(on and k > 0)
    ns.Minion.Hover(p, on and k > 0, k)
    if on then Plate.hovered = p elseif Plate.hovered == p then Plate.hovered = nil end
end

-- Calls fn(p) with the unit's tooltip read at most once (title line and quest mark
-- share it).
local function withTooltip(fn, p)
    tipOpen, tipFor, tipInfo = true, nil, nil
    local ok, err = pcall(fn, p)
    tipOpen, tipFor, tipInfo = false, nil, nil
    if not ok then error(err, 0) end
end

-- What you see first: the bar, its colors, the name, the target mark, a cast.
local function updateNow(p)
    ns.Cues.Read(p)
    Plate.UpdateHealth(p, true)
    Plate.UpdatePrediction(p)
    ns.Minion.Update(p)
    Plate.UpdateDots(p)
    Plate.UpdateColor(p)
    Plate.UpdateTarget(p)
    Plate.UpdateHover(p)
    Plate.UpdateMobTarget(p)
    ns.Power.Refresh(p, true)
    ns.Cast.Update(p)
    ns.Cues.PaintFocus(p)
end

-- The rest: level, raid marker.
local function updateRest(p)
    Plate.UpdateLevel(p)
    Plate.UpdateDragon(p)
    Plate.UpdateMarker(p)
end

-- What may need the unit's tooltip: guild or title line, quest mark.
-- colorNext: Plate.UpdateColor runs right after (it redoes the class text).
local function updateTold(p, colorNext)
    Plate.UpdateSub(p, colorNext)
    Plate.UpdateQuest(p)
end

-- Everything at once (a settings change). New plate pieces go in updateNow (seen
-- first), updateRest (the frame after a plate appears) or updateTold (that frame
-- or a few later, in a crowd); all run here.
local function updateAll(p)
    updateRest(p)
    updateTold(p, true)
    updateNow(p)
end

-- A new plate shows the essentials at once and does the rest the next frame, in
-- one pass for every plate that appeared meanwhile. Turning the camera in a crowd
-- shows many plates at once, and each one's tooltip read and text were the spike.
-- Nothing shows late: the pass runs before the next frame is drawn. Only what a
-- tooltip says waits its turn (finishTips).
local later, laterQueued = {}, false

-- Tooltips read in one frame for new plates: a big pull's all at once was a hitch.
-- The rest wait for the next frames, longest waiting first, your target before all.
Plate.TIPS_PER_FRAME = 4
local tipQueue = {} -- plates whose p.tipLater (their unit) is still to be told

-- The unit's name and health can still be missing when the plate first reads them,
-- and no event may follow. One more read the next frame catches them.
local function rereadContent(p)
    Plate.UpdateHealthMax(p)
    Plate.UpdateHealth(p)
    Plate.UpdatePrediction(p)
    Plate.UpdateName(p)
end

local function tell(p)
    local unit = p.tipLater
    p.tipLater = nil
    if p.unit == unit and (not ns.Manager or ns.Manager.Usable(p)) then
        DUI.SafeCall(withTooltip, updateTold, p)
    end
end

-- Returns whether any plate is still waiting. A plate whose unit left has no
-- p.tipLater and drops out. Players' tooltips are never read, so they don't wait.
local function finishTips()
    tipReads = 0
    for _, p in ipairs(tipQueue) do
        if p.tipLater and p.isTarget then tell(p) break end
    end
    local waiting = 0
    for i = 1, #tipQueue do
        local p = tipQueue[i]
        tipQueue[i] = nil
        if p.tipLater then
            if tipReads < Plate.TIPS_PER_FRAME or plain(UnitIsPlayer, p.tipLater) == true then
                tell(p)
            else
                waiting = waiting + 1
                tipQueue[waiting] = p
            end
        end
    end
    return waiting > 0
end

local function finishLater()
    laterQueued = false
    for p, unit in pairs(later) do
        later[p] = nil
        local content, details = p.rereadLater, p.detailsLater
        p.rereadLater, p.detailsLater = nil, nil
        if p.unit == unit and (not ns.Manager or ns.Manager.Usable(p)) then
            if content then DUI.SafeCall(rereadContent, p) end
            if details then
                DUI.SafeCall(updateRest, p)
                p.tipLater = unit
                tipQueue[#tipQueue + 1] = p
            end
        end
    end
    if finishTips() and not laterQueued then
        laterQueued = true
        C_Timer.After(0, finishLater)
    end
end

local function queueLater(p, content, details)
    if content then p.rereadLater = true end
    if details then p.detailsLater = true end
    later[p] = p.unit
    if not laterQueued then
        laterQueued = true
        C_Timer.After(0, finishLater)
    end
end

queueContent = function(p) queueLater(p, true, false) end

function Plate.UpdateAll(p)
    withTooltip(updateAll, p)
    if p.unit and not p.isSample then queueContent(p) end
end

function Plate.UpdateFirst(p)
    p.retryName = true
    updateNow(p)
    queueLater(p, p.retryName, true)
end

-- ---------------------------------------------------------------------
-- Its unit
-- ---------------------------------------------------------------------

Plate.UNIT_EVENTS = {
    UNIT_HEALTH = "health", UNIT_MAXHEALTH = "health",
    UNIT_HEAL_PREDICTION = "predict", UNIT_ABSORB_AMOUNT_CHANGED = "predict",
    UNIT_NAME_UPDATE = "name", UNIT_FACTION = "color", UNIT_FLAGS = "color",
    UNIT_LEVEL = "level", UNIT_CLASSIFICATION_CHANGED = "level",
    -- A mob changing power type (a druid's form): a caster color comes or goes.
    UNIT_DISPLAYPOWER = "kind",
    -- A totem just put down often has no portrait yet: the client draws it once
    -- the model has loaded and says so with these.
    UNIT_PORTRAIT_UPDATE = "portrait", UNIT_MODEL_CHANGED = "portrait",
    -- Not UNIT_THREAT_SITUATION_UPDATE: it names the unit whose situation changed
    -- (you, a party member; the game's UnitFrame.lua matches it to the frame's
    -- feedbackUnit "player"), never the mob a plate shows.
    UNIT_THREAT_LIST_UPDATE = "color",
    -- The mob picked a new target (mobTarget).
    UNIT_TARGET = "mobTarget",
}

local THREAT_EVENTS = { UNIT_THREAT_LIST_UPDATE = true }

function Plate.OnEvent(p, event, unit, ...)
    if not p.unit then return end
    if p.mobTargetOn and Plate.MOB_TARGET_HINTS[event] then Plate.MobTargetSoon(p) end
    local what = Plate.UNIT_EVENTS[event]
    if what == "health" then
        Plate.UpdateCorpse(p)
        if p.retryName then
            p.retryName = nil
            queueContent(p)
        end
        -- Just a name: no bar to fill. Showing one fills it afresh (Plate.UpdateAll).
        if p.barDeaf then
            if p.hurtHeld then Plate.UpdateHurtBar(p) end
            return
        end
        if event == "UNIT_MAXHEALTH" then Plate.UpdateHealthMax(p) end
        Plate.UpdateHealth(p)
        -- The heal and absorb bars only follow the max (their amounts have their own
        -- events, and they hang off the fill's end on their own).
        if event == "UNIT_MAXHEALTH" then Plate.UpdatePrediction(p) end
    elseif what == "predict" then
        Plate.UpdatePrediction(p)
    elseif what == "mobTarget" then
        Plate.UpdateMobTarget(p)
    elseif what == "portrait" then
        if p.minion or p.minionBar then ns.Minion.Update(p) end
    elseif what == "name" then
        Plate.UpdateSub(p, true)
        Plate.UpdateColor(p) -- the name and its class copies
        queueContent(p)
    elseif what == "color" then
        -- Pulled, or dropped out of the fight.
        if event == "UNIT_FLAGS" or p.idle then ns.Cues.Idle(p) end
        -- Threat lists change many times a second in combat; the plate only changes when
        -- the threat color does. The threat % follows every update (it changes while the
        -- color holds).
        if THREAT_EVENTS[event] and p.colored and Plate.ThreatColor(p.unit) == p.threatNow then
            Plate.UpdateThreatPct(p)
            Plate.UpdateThreatSize(p)
            return
        end
        -- Friend or foe can change under a plate; then everything is redone.
        if not THREAT_EVENTS[event] and Plate.UpdateFriendly(p) then return end
        -- Flags change for many reasons (combat, PvP, sitting...); only repaint the bar
        -- when tapped or reaction changed.
        if event == "UNIT_FLAGS" and p.colored then
            local sig = Plate.FlagSig(p.unit)
            if sig ~= nil and sig == p.flagSig then return end
        end
        -- Only a faction change can recolor the name.
        if event == "UNIT_FACTION" then Plate.UpdateColor(p) else Plate.UpdateBarColor(p) end
    elseif what == "level" or what == "kind" then
        if what == "level" then
            Plate.UpdateLevel(p)
            Plate.UpdateDragon(p)
        end
        -- Its special color, only when that changed.
        if p.colored and Plate.MobKind(p, Plate.Cfg(p)) ~= p.kind then Plate.UpdateBarColor(p) end
        -- New power type: update the power bar's color, or show or hide it.
        if what == "kind" and p.powerSet then ns.Power.Refresh(p) end
    elseif event == "UNIT_POWER_UPDATE" then
        ns.Power.Value(p)
    elseif event == "UNIT_MAXPOWER" then
        ns.Power.Update(p)
    elseif ns.Cast.EVENTS[event] then
        ns.Cast.OnEvent(p, event, unit, ...)
    end
end

-- A friendly plate is one you can't attack. While dead you can't attack anything,
-- so then the game's own check decides (its plate asks UnitIsFriend); otherwise
-- every mob seen on the corpse run would be name-only.
function Plate.IsFriendly(unit)
    if plain(UnitCanAttack, "player", unit) ~= false then return false end
    if plain(UnitIsDeadOrGhost, "player") == true then
        return plain(UnitIsFriend, "player", unit) == true
    end
    return true
end

local function listen(p, unit)
    p:UnregisterAllEvents()
    p.powerEvents = nil -- the power bar's own, re-registered by Power.Refresh
    p.barDeaf = Plate.NameOnly(p, Plate.Cfg(p))
    for event, what in pairs(Plate.UNIT_EVENTS) do
        if event == "UNIT_FACTION" then -- your own changing counts too (a duel, PvP), as on the game's plate
            DUI.SafeCall(p.RegisterUnitEvent, p, event, unit, "player")
        elseif not (what == "predict" and p.barDeaf) then -- as in Plate.ListenBar
            DUI.SafeCall(p.RegisterUnitEvent, p, event, unit)
        end
    end
    Plate.ListenCasts(p)
end

-- Heals and shields only show on the bar, so a plate that's just a name doesn't
-- listen for them. Health still comes in there: it tells a corpse, and brings a
-- name that was missing.
function Plate.ListenBar(p, nameOnly)
    if p.barDeaf == nameOnly then return end
    p.barDeaf = nameOnly
    for event, what in pairs(Plate.UNIT_EVENTS) do
        if what == "predict" then
            if nameOnly then
                DUI.SafeCall(p.UnregisterEvent, p, event)
            else
                DUI.SafeCall(p.RegisterUnitEvent, p, event, p.unit)
            end
        end
    end
    -- What it missed meanwhile, before the next frame is drawn.
    if not nameOnly then queueContent(p) end
end

-- Casts: always on an enemy plate, on a friendly one only with Friendly cast bar
-- on and at its time (a city full of players casts all the time).
function Plate.ListenCasts(p)
    local c = Plate.Cfg(p)
    local on = not p.friendly or (c.cast == true and c.enabled == true and ns.Cast.RightTime(p, c))
    for event in pairs(ns.Cast.EVENTS) do
        if on then
            DUI.SafeCall(p.RegisterUnitEvent, p, event, p.unit)
        else
            DUI.SafeCall(p.UnregisterEvent, p, event)
        end
    end
end

-- Checked again whenever the answer can change (a mob turning hostile, dying or
-- resurrecting, a loading screen: Manager.Recheck). Returns true if it changed,
-- and the plate is then set up again as the other kind.
function Plate.UpdateFriendly(p)
    local unit = p.unit
    if not unit then return false end
    Plate.UpdateCorpse(p)
    local now = Plate.IsFriendly(unit)
    if now == p.friendly then return false end
    p.friendly = now
    Plate.UpdateSoftOnly(p, true)
    Plate.UpdateGroupHidden(p)
    listen(p, unit)
    if now then ns.Cast.Stop(p, true) end
    Plate.Layout(p)
    ns.Auras.SetUnit(p, unit)
    Plate.UpdateAll(p)
    if p.isTarget and ns.Manager then ns.Manager.UpdateTargets() end
    return true
end

function Plate.Install(p, unit)
    p.unit = unit
    DUI.BarFx.SetUnit(p.health, unit)
    p.friendly = Plate.IsFriendly(unit)
    p.object = Plate.IsObject(unit)
    listen(p, unit)
    Plate.Layout(p)
    ns.Auras.SetUnit(p, unit)
    Plate.UpdateFirst(p)
    Plate.PlaceStack(p)
    p.corpse = Plate.IsCorpse(unit)
    p.softOnly = Plate.SoftOnly(p)
    p.groupHidden = Plate.GroupHidden(p)
    Plate.ShowNow(p)
end

function Plate.Uninstall(p)
    later[p], p.rereadLater, p.detailsLater, p.tipLater, p.retryName = nil, nil, nil, nil, nil
    p:UnregisterAllEvents()
    -- The next unit starts clean: no size group, no known color or mark, nothing of
    -- this unit left showing. Its level, guild or title line, quest mark and raid
    -- marker arrive the frame after it's shown (Plate.UpdateFirst).
    p.sizeGroup, p.colored, p.corpse, p.softOnly, p.threatSize, p.groupHidden = nil, nil, nil, nil, nil, nil
    p.guild, p.questShownNow, p.questTextNow, p.questUnit = nil, nil, nil, nil
    p.questKindNow, p.questRNow = nil, nil
    p.level:SetText("")
    p.threatPct:Hide()
    Plate.ForgetMobTarget(p)
    p.mobTarget:SetText("")
    p.mobTarget:Hide()
    p.dragon:Hide()
    p.sub:SetText("")
    p.sub:Hide()
    p.quest:Hide()
    p.questArt:Hide()
    p.questCount:Hide()
    -- No longer your target: its marks go now, with no sweep out on the next unit.
    p.isTarget, p.markStyle = nil, nil
    p.focusOn = nil
    for _, a in ipairs(p.focusMark) do
        DUI.Motion.AlphaTo(a, 0, 0, true)
    end
    Plate.DropRing(p.outline)
    Plate.DropRing(p.glow)
    ns.Cues.Leave(p)
    -- The combo row leaves, and its cast bar is laid out fresh for the next unit (it
    -- may have dropped below the row).
    if ns.Combo and ns.Combo.Leave then ns.Combo.Leave(p) end
    ns.Power.Leave(p)
    p.castStale = true
    p.marker:Hide()
    p.dotVeil:Hide()
    p.dotSkull:Hide()
    p.exec.lit:SetAlpha(0)
    p.execIcon:SetAlpha(0)
    ns.Auras.SetUnit(p, nil)
    ns.Cast.Stop(p, true)
    ns.Cast.Unkick(p)
    DUI.BarFx.ClearReaction(p.health)
    DUI.Motion.KickTagOff(p.kickTag)
    ns.Minion.Clear(p)
    DUI.Motion.Tween(p, 1, 1, 0) -- stops a fade in progress
    p.dimGoal, p.outOfRange = nil, nil
    p:SetAlpha(1)
    p.unit = nil
    p:Hide()
end

-- What plugins get from a plate (DaylightUI.API's Paint, kind "nameplate"),
-- and how a plate gets its own look back when a plugin lets go of a piece.
if DUI.APIReport then
    DUI.APIReport.Parts("nameplate", function(p)
        local pw = p.power and p.power.bar
        return {
            health = p.health, healthFill = p.health:GetStatusBarTexture(), healthBack = Style.BarBack(p.health),
            healthText = p.percent, power = pw, powerFill = pw and pw:GetStatusBarTexture(),
            powerBack = pw and Style.BarBack(pw), name = p.name, guild = p.sub, level = p.level,
            dragon = p.dragon, marker = p.marker, cast = p.cast,
            -- 1.23: the quest mark ("!" or the objective's icon frame, its .icon) and its count.
            quest = p.quest, questArt = p.questArt, questCount = p.questCount,
        }
    end)
    DUI.APIReport.Repainter("nameplate", function(p)
        -- Remove a plugin's fill texture from the bars it let go.
        if not Plate.Owned("healthFill") then Style.ResetBarFill(p.health) end
        local pw = p.power and p.power.bar
        if pw and not Plate.Owned("powerFill") then Style.ResetBarFill(pw) end
        if p.isSample then
            if p.sampleRepaint then p.sampleRepaint() end
            return
        end
        if not p.unit then return end
        Plate.UpdateAll(p)
    end)
end
