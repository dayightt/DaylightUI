-- What needs you on an enemy's plate, as light: an important cast (orange), a cast
-- aimed at you (red, with YOU beside the bar), your focus (a purple edge and
-- stripes) and, in a fight, mobs that aren't in it (dull and see-through).
-- The light on a debuff ready to refresh is the client's own (Auras.lua).
--
-- Whether a cast is important or aimed at you can be secret, so neither is ever
-- tested: both go whole into one alpha and one color choice. Each piece is made
-- the first time its setting is on, and never on a plate during a fight.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel, Motion = DUI.Style, DUI.Pixel, DUI.Motion

local Cues = {}
ns.Cues = Cues

Cues.REACH = 9          -- how far a glow spreads from its bar
Cues.CAST_ALPHA = 0.85  -- the glow round a cast bar
Cues.FOCUS_ALPHA = 0.5  -- the glow round your focus
Cues.STRIPES = 0.16     -- the stripes on your focus's health
Cues.YOU_GAP = 4        -- between the cast bar and YOU
-- A dull mob keeps this much of its color, over a gray: its dark end, then its light end.
Cues.DULL = { keep = 0.34, dark = 0.14, light = 0.29, dim = 0.42 }

local function canMake(p) return p.isSample or not p.nameplate or not InCombatLockdown() end

local function paintRing(ring, c, a)
    for _, tex in pairs(ring.pieces) do DUI.Palette.Paint(tex, "SetVertexColor", c, a) end
end

-- ---------------------------------------------------------------------
-- Casts
-- ---------------------------------------------------------------------

function Cues.CastOn(c)
    return c.importantGlow == true or c.youGlow == true or c.youText == true
end

-- cue fades with the cast, cue.light carries the secret answer's alpha.
local function newCast(c)
    local cue = CreateFrame("Frame", nil, c)
    cue:SetAllPoints(c)
    cue:Hide()
    cue.light = CreateFrame("Frame", nil, cue)
    cue.light:SetAllPoints(c)
    cue.glow = ns.Plate.Ring(cue.light, c, ns.Plate.GLOW, "ADD", "BACKGROUND")
    cue.line = ns.Plate.Ring(cue.light, c, ns.Plate.LINE, "BLEND", "OVERLAY")
    cue.glow:Show()
    cue.line:Show()
    cue.you = Style.Text(cue, 11, "LEFT", ns.Plate.MEDIA.fonts.cast)
    cue.you:SetText(DUI.L["YOU"])
    return cue
end

-- With the cast bar's own layout (Cast.Layout).
function Cues.LayoutCast(p)
    local c, cfg = p.cast, ns.cfg
    if not c.cue then
        if not (Cues.CastOn(cfg) and canMake(p)) then return end
        c.cue = newCast(c)
    end
    local cue, g = c.cue, c.body.geo
    if not g then return end
    ns.Plate.LayoutRing(cue.glow, c, Cues.REACH, g.r.top, g.r.bottom, nil, g.l.top, g.l.bottom)
    ns.Plate.LayoutRing(cue.line, c, Pixel.Px(c, 1), g.r.top, g.r.bottom, c.body.radius, g.l.top, g.l.bottom)
    Style.SetTextSize(cue.you, tonumber(cfg.youTextSize) or 11)
    DUI.Palette.Paint(cue.you, "SetTextColor", cfg.youColor, 1)
    cue.you:ClearAllPoints()
    local right = cfg.castIcon and cfg.castIconPos == "outright" and c.iconBox or c
    cue.you:SetPoint("LEFT", right, "RIGHT", Cues.YOU_GAP, 0)
end

-- One answer the game may refuse or not have (nil then).
local function important(spell)
    local fn = type(C_Spell) == "table" and C_Spell.IsSpellImportant
    if type(fn) ~= "function" or type(spell) == "nil" then return nil end
    local ok, v = pcall(fn, spell)
    if ok then return v end
    return nil
end

local function pick(flag, yes, no)
    local fn = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
    if fn then return fn(flag, yes, no) end
    if DUI.IsSecret(flag) then return 0 end
    return flag and yes or no
end

-- Color objects for the choice between red and orange, kept while the picks hold.
local made = {}
local function colorOf(key, c, a)
    local k = made[key]
    if not (k and k.r == c[1] and k.g == c[2] and k.b == c[3]) then
        k = { r = c[1], g = c[2], b = c[3], obj = CreateColor(c[1], c[2], c[3], a) }
        made[key] = k
    end
    return k.obj
end

local function paintCast(cue, you, imp, cfg)
    local red, orange = type(you) ~= "nil", type(imp) ~= "nil"
    for name, ring in pairs({ glow = cue.glow, line = cue.line }) do
        local a = name == "glow" and Cues.CAST_ALPHA or 1
        if red and orange then
            local r, o = colorOf(name .. "you", cfg.youColor, a), colorOf(name .. "imp", cfg.importantColor, a)
            for _, tex in pairs(ring.pieces) do tex:SetVertexColorFromBoolean(you, r, o) end
        elseif red or orange then
            paintRing(ring, red and cfg.youColor or cfg.importantColor, a)
        end
    end
    -- Aimed at you lights it, else whether the cast is important.
    local lit = 0
    if orange then lit = pick(imp, 1, 0) end
    if red then lit = pick(you, 1, lit) end
    cue.light:SetAlpha(lit)
end

-- A cast began or changed (Cast.Update): an enemy's only.
function Cues.ShowCast(p)
    local c, cfg = p.cast, ns.cfg
    local cue = c.cue
    c.target:SetAlpha(1)
    if not cue then return end
    if c.friendly or not Cues.CastOn(cfg) then cue:Hide() return end
    -- Kept to plain ifs on the settings: "on and you or nil" would test the secret.
    local you, glowYou, imp
    if cfg.youGlow == true or cfg.youText == true then you = DUI.CastTarget.AtYou(p.unit) end
    if cfg.youGlow == true then glowYou = you end
    if cfg.importantGlow == true then imp = important(c.spellID) end
    paintCast(cue, glowYou, imp, cfg)
    if cfg.youText == true and type(you) ~= "nil" then
        cue.you:SetAlphaFromBoolean(you, 1, 0)
        c.target:SetAlphaFromBoolean(you, 0, 1)
    else
        cue.you:SetAlpha(0)
    end
    Motion.AlphaTo(cue, 1, Motion.FAST)
end

-- The cast ended or was interrupted.
function Cues.EndCast(p, snap)
    local cue = p.cast.cue
    if cue then Motion.AlphaTo(cue, 0, snap and 0 or Motion.FAST, true) end
end

-- The preview: "you", "important" or nil for neither.
function Cues.SampleCast(p, view)
    local c, cfg = p.cast, ns.cfg
    local cue = c.cue
    c.target:SetAlpha(1)
    if not cue then return end
    local you, imp = view == "you", view == "important"
    if not (Cues.CastOn(cfg) and view) then cue:Hide() return end
    paintCast(cue, cfg.youGlow == true and you or nil, cfg.importantGlow == true and imp or nil, cfg)
    local text = you and cfg.youText == true
    cue.you:SetAlpha(text and 1 or 0)
    c.target:SetAlpha(text and 0 or 1)
    Motion.AlphaTo(cue, 1, 0)
end

-- ---------------------------------------------------------------------
-- Your focus
-- ---------------------------------------------------------------------

local function newFocus(p)
    local f = {}
    f.glow = ns.Plate.Ring(p, p.hp, ns.Plate.GLOW, "ADD", "BACKGROUND")
    f.stripes = p.health:CreateTexture(nil, "ARTWORK", nil, 2)
    ns.Plate.SetExecuteTexture(f.stripes, ns.Plate.EXECUTE_FILES.stripes, true)
    Style.FollowFill(p.health, f.stripes)
    Style.SameMasks(f.stripes, p.health:GetStatusBarTexture())
    f.stripes:SetAlpha(0)
    f.stripes:Hide()
    return f
end

-- With the plate's other marks (Plate.LayoutMarks).
function Cues.LayoutFocus(p)
    if not p.focusCue then
        if not (ns.cfg.focusLook == true and canMake(p)) then return end
        p.focusCue = newFocus(p)
    end
    local e = p.ends or {}
    ns.Plate.LayoutRing(p.focusCue.glow, p.hp, Cues.REACH, e.rT, e.rB, nil, e.lT, e.lB)
end

-- The border's highlight for your focus, or nil. Threat on the border comes first
-- (Plate.ApplyThreatBorder).
function Cues.Edge(p)
    return p.isFocus and ns.cfg.focusLook == true and ns.cfg.focusColor or nil
end

function Cues.PaintFocus(p, snap)
    local f, c = p.focusCue, ns.cfg
    if not f then return end
    local on = p.isFocus == true and c.focusLook == true and p.hp:IsShown()
    if on then paintRing(f.glow, c.focusColor, Cues.FOCUS_ALPHA) end
    local speed = snap and 0 or on and Motion.FAST or Motion.NORMAL
    Motion.AlphaTo(f.glow, on and c.focusGlow ~= false and 1 or 0, speed, true)
    Motion.AlphaTo(f.stripes, on and c.focusStripes ~= false and Cues.STRIPES or 0, speed, true)
end

-- The game's plate your focus is on, or nil. Asking for the plate stays plain
-- where comparing the units doesn't (a battleground).
local function focusPlate()
    local get = C_NamePlate and C_NamePlate.GetNamePlateForUnit
    if ns.cfg.focusLook ~= true or not get then return nil end
    local ok, np = pcall(get, "focus", issecure and issecure() or false)
    if ok and type(np) == "table" then return np end
    return nil
end

local function setFocus(p, np)
    local on = np ~= nil and p.nameplate == np
    if on == (p.isFocus == true) then return false end
    p.isFocus = on or nil
    return true
end

function Cues.FocusChanged()
    local np = focusPlate()
    ns.Manager.Each(function(p)
        if not (p.unit and setFocus(p, np)) then return end
        Cues.PaintFocus(p)
        if not Cues.Idle(p) then ns.Plate.UpdateBarColor(p) end
    end)
end

-- ---------------------------------------------------------------------
-- Not in the fight
-- ---------------------------------------------------------------------

-- Mobs only, and only during your own fight: out of one, every mob in the world
-- isn't pulled. Your target and focus stay as they are.
local function idle(p)
    if ns.cfg.dullIdle ~= true or not ns.Plate.inFight or p.friendly or p.isTarget or p.isFocus then return false end
    if ns.Plate.Plain(UnitIsPlayer, p.unit) == true then return false end
    return ns.Plate.Plain(UnitAffectingCombat, p.unit) == false
end

-- Reads it again. Returns true if it changed (and the plate was repainted).
function Cues.Idle(p)
    local now = idle(p)
    if now == (p.idle == true) then return false end
    p.idle = now or nil
    ns.Plate.Dim(p)
    ns.Plate.UpdateBarColor(p)
    return true
end

function Cues.FightChanged()
    if ns.cfg.dullIdle ~= true or not ns.Manager then return end
    ns.Manager.Each(function(p) if p.unit then Cues.Idle(p) end end)
end

-- A dull bar: r, g, b with most of the color taken out, dark to light.
local dullStops = { count = 2, c1 = {}, c2 = {} }
function Cues.PaintDull(bar, r, g, b, paintBack)
    local D = Cues.DULL
    local a, z = dullStops.c1, dullStops.c2
    a[1], a[2], a[3] = r * D.dim * D.keep + D.dark, g * D.dim * D.keep + D.dark, b * D.dim * D.keep + D.dark
    z[1], z[2], z[3] = r * D.keep + D.light, g * D.keep + D.light, b * D.keep + D.light
    DUI.Gradients.PaintStops(bar, dullStops, paintBack)
end

-- ---------------------------------------------------------------------

-- A plate got its unit, or a setting changed: before its colors are painted.
function Cues.Read(p)
    if p.isSample then return end
    setFocus(p, focusPlate())
    p.idle = idle(p) or nil
end

function Cues.Leave(p)
    p.isFocus, p.idle = nil, nil
    Cues.PaintFocus(p, true)
end
