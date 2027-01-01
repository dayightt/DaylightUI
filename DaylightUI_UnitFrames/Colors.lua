-- Unit frame colors and text formats, as set on the Colors page and each
-- frame's own page.
--
-- Health mode, for all frames (db.colors.health) or per frame
-- (<frame>.colorHealth, UF.HealthMode(f); power uses <frame>.colorPower):
--   classGradient  (default) the unit's color pair from General's gradients
--                  (DUI.Gradients), by class or reaction
--   class          players by class, NPCs by reaction
--   gradient       by health: green full, yellow at half, red low. The client
--                  reads the color off a curve, so secret health still works.
--   custom         a single custom color
--   customGradient two to five colors picked for it (Gradients.PaintStops)
--   dark           a near-black fill with the missing part in the unit's color
--   daylight, accent  your own frame only: the Daylight gradient, or your
--                  accent from General (gradient accents included)
-- Power: by power type, its gradient, one color or a custom gradient. Names:
-- white or the unit's color.
-- The text formats and the health gradient come from the core (Health.lua).

local _, ns = ...
local DUI = DaylightUI
local Style, Health = DUI.Style, DUI.Health
local UF = ns.UF

local isSecret = DUI.IsSecret

UF.DARK_FILL = { 0.14, 0.14, 0.14 }
DUI.Palette.Role("unit.darkFill", UF.DARK_FILL)   -- Dark health mode: a theme can replace it (Palette.lua)
UF.HEALTH_FORMATS, UF.HEALTH_FORMAT_ORDER = Health.FORMATS, Health.FORMAT_ORDER
UF.POWER_FORMATS = Health.POWER_FORMATS
UF.POWER_FORMAT_ORDER = Health.POWER_FORMAT_ORDER
UF.POWER_TEXT_POS = { inner = "Inner end", center = "Center", outer = "Outer end" }
UF.POWER_TEXT_POS_ORDER = { "inner", "center", "outer" }
UF.GradientAt = Health.GradientAt
UF.WriteSampleHealth = Health.WriteSample

function UF.WriteHealth(fs, format, u, sign, hideFull) Health.Write(fs, format, u, sign, hideFull) end

-- Copies db.colors, refreshed every time. The aggro color (rings, name tabs,
-- raid tiles) is set here too: a hostile unit's health bar red, or a custom one.
function UF.ConfigureColors(c)
    UF.colors = c
    local r, g, b
    if c and c.threat == "custom" and type(c.threatColor) == "table" then
        r, g, b = Style.Soften(c.threatColor[1], c.threatColor[2], c.threatColor[3])
    else
        r, g, b = UF.ReactionColor(2)
    end
    UF.THREAT_COLORS.aggro = { r, g, b }
    -- Close to pulling aggro (in a group): orange, or a custom color.
    local w = c and type(c.threatWarn) == "table" and c.threatWarn or { 1.0, 0.55, 0.12 }
    UF.THREAT_COLORS.warn = { Style.Soften(w[1], w[2], w[3]) }
    -- Dispel type colors for the aura borders and the tile's dispel icon.
    -- Borders already on screen pick up a change on the next /reload.
    local dc = ns.Auras and ns.Auras.DISPEL_COLORS
    if dc and c then
        for key, field in pairs(UF.DISPEL_FIELDS) do
            if type(c[field]) == "table" then dc[key] = c[field] end
        end
    end
end

UF.DISPEL_FIELDS = { Magic = "dispelMagic", Curse = "dispelCurse", Disease = "dispelDisease", Poison = "dispelPoison" }

-- A color from the Colors page, or the fallback triple when it isn't set.
local function pick(field, fallback)
    local t = UF.colors and UF.colors[field]
    if type(t) == "table" then return t end
    return fallback
end

-- Dead and offline units (ghosts count as dead), and tapped NPCs.
function UF.StateColor(state)
    local c = pick(state == "offline" and "offline" or "dead", Style.NEUTRAL)
    return c[1], c[2], c[3]
end

function UF.TappedColor()
    local c = pick("tapped", Style.NEUTRAL)
    return c[1], c[2], c[3]
end

-- An NPC's color by reaction from the Colors page, softened like the built-in
-- ones, which are also the defaults.
function UF.ReactionColor(reaction)
    if isSecret(reaction) or reaction == nil then return Style.Neutral() end
    local field = reaction <= 3 and "hostile" or reaction == 4 and "neutral" or "friendly"
    local c = pick(field, Style.REACTION[field])
    return Style.Soften(c[1], c[2], c[3])
end

-- The faded opacity for a frame. Tiles and party can have their own.
function UF.RangeAlpha(range, grouped)
    if grouped and range.groupOwn == true and type(range.alphaGroup) == "number" then return range.alphaGroup end
    return range.alpha
end

-- A frame's own health color from its page, else the Colors page's.
function UF.HealthMode(f)
    local own = f and f.healthMode
    if own and own ~= "global" then return own end
    return UF.colors and UF.colors.health or "class"
end

-- The custom color the active mode uses: the frame's own, or the Colors page's.
local function customHealth(f)
    if f.healthMode == "custom" and type(f.healthCustom) == "table" then return f.healthCustom end
    return UF.colors.healthColor
end

-- The custom gradient the active mode uses: the frame's own, or the Colors page's.
function UF.HealthStops(f)
    if f.healthMode == "customGradient" and type(f.healthStops) == "table" then return f.healthStops end
    return UF.colors and UF.colors.healthGradient
end

-- A piece of f claimed by a plugin (DaylightUI.API's Paint: "healthFill",
-- "powerFill", "name"...) is left to the plugin and never colored here.
-- Reads from an empty table while no plugin claims anything.
function UF.Owned(f, part)
    local R = DUI.APIReport
    return type(R) == "table" and R.OwnedOn(f, part) == true
end

-- What a plugin took over from the frame as a whole. Its shell (or its power
-- line's): the plugin draws that edge, so Daylight UI's is hidden. The name's
-- or health text's font: Daylight UI stops setting it. Asked again at every
-- paint: a tile made in a fight is painted long before it can be laid out.
function UF.SyncClaims(f)
    Style.HideShell(Style.GetShell(f), UF.Owned(f, "shell"))
    if f.line then Style.HideShell(Style.GetShell(f.line), UF.Owned(f, "lineShell")) end
    if f.nameText then Style.HoldFont(f.nameText, UF.Owned(f, "nameFont")) end
    if f.percentText then Style.HoldFont(f.percentText, UF.Owned(f, "percentFont")) end
end

-- f was just painted (identity, sample, layout), so plugins that paint unit
-- frames apply their look. Never called from a health or power tick.
function UF.Painted(f)
    UF.SyncClaims(f)
    local R = DUI.APIReport
    if type(R) == "table" then R.PaintedFrame(f, type(f.unitToken) == "string" and f.unitToken or nil) end
end

-- Only a bar's background, when a plugin holds the fill (UF.PaintHealth).
-- Its frame's own look (bar.backLook, from UF.ApplyBack) wins over the Colors
-- page's, opacity included.
function UF.SetBackColor(bar, r, g, b)
    local back = Style.BarBack(bar)
    if not back then return end
    local own, c = bar.backLook, UF.colors
    local a = own and own.alpha or UF.BackAlpha()
    local mode = own and own.mode or (c and c.backMode)
    local color = own and own.color or (c and c.backColor)
    if mode == "custom" and type(color) == "table" then
        DUI.Palette.Paint(back, "SetVertexColor", color, a)
    else
        local k = own and own.bright or (c and c.backBrightness) or Style.BAR_BACK_DIM
        back:SetVertexColor(r * k, g * k, b * k, a)
    end
end

-- A bar's fill, and its background (the missing part) at the Colors page's
-- brightness.
function UF.SetBarColor(bar, r, g, b)
    bar:SetStatusBarColor(r, g, b, 1)
    Style.NoteFillRGB(bar:GetStatusBarTexture(), r, g, b)
    UF.SetBackColor(bar, r, g, b)
end

-- Gradient mode: the fill color for the unit's current health.
function UF.ApplyGradient(f)
    if UF.HealthMode(f) ~= "gradient" or f.state or f.test then return end
    if UF.Owned(f, "healthFill") then return end
    Health.ApplyGradient(f.health, f.unitToken)
end

-- The unit's gradient pair (in test mode, the sample's class or reaction).
local function gradientKey(f)
    local s = f.test
    if not s then
        -- A party pet in its owner's colors (PartyPets.lua).
        if f.ownerClass and DUI.Gradients.Has(f.ownerClass) then return f.ownerClass end
        local key = DUI.Gradients.KeyFor(UF.LookUnit(f))
        -- A class hidden here but readable from the unit's group token.
        local isPlayer = key == "FALLBACK" and UnitIsPlayer(UF.LookUnit(f))
        if not isSecret(isPlayer) and isPlayer == true then
            local token = UF.ClassOf(UF.LookUnit(f))
            if token and DUI.Gradients.Has(token) then return token end
        end
        return key
    end
    if s.class and DUI.Gradients.Has(s.class) then return s.class end
    return s.reaction and s.reaction <= 3 and "HOSTILE" or s.reaction == 4 and "NEUTRAL" or "FRIENDLY"
end
-- For the border glow in the unit's own colors.
UF.GradientKey = gradientKey

-- Colors the health bar. r, g, b is the unit's own color (or gray while dead
-- or away). pct is a sample's health percent in test mode.
-- Returns true when the unit's color is on the bar (class mode), so the
-- tapped and hidden-class adjustments apply.
function UF.PlayerGradient(f)
    return UF.LookUnit(f) == "player" and not f.state and f.healthMode == "daylight"
end

-- Your own bar in your accent (the player page's Health bar color).
function UF.PlayerAccent(f)
    return UF.LookUnit(f) == "player" and not f.state and f.healthMode == "accent"
end

-- The target's side runs its class gradient in the other direction.
function UF.MirrorGradient(f)
    return (f.unitToken == "target" or f.unitToken == "targettarget") and not (UF.colors and UF.colors.mirrorGradient == false)
end

-- The ghost bar's own color (UnitFrames.lua, UF.PaintGhost), for a fill whose
-- painted colors don't say it. nil: the ghost reads the fill's.
local function ghostColor(bar, r, g, b)
    local st = bar.ghost
    if st then st.r, st.g, st.b = r, g, b end
end

local paintHealth

function UF.PaintHealth(f, r, g, b, pct)
    ghostColor(f.health)
    local classed = paintHealth(f, r, g, b, pct)
    UF.PaintGhost(f.health)
    return classed
end

function paintHealth(f, r, g, b, pct)
    -- A plugin's fill: white under its texture, no gradient. The missing part
    -- stays in the unit's color unless the plugin holds that too.
    if UF.Owned(f, "healthFill") then
        Style.SetBarGradient(f.health, false)
        Style.ClearBarStops(f.health)
        f.health:SetStatusBarColor(1, 1, 1, 1)
        ghostColor(f.health, 1, 1, 1)
        if not UF.Owned(f, "healthBack") then UF.SetBackColor(f.health, r, g, b) end
        return false
    end
    -- A hunter pet's bar in its mood color, when that option is on.
    local mr, mg, mb = ns.Happiness.BarColor(ns.happiness, f)
    if mr then
        Style.SetBarGradient(f.health, false)
        UF.SetBarColor(f.health, mr, mg, mb)
        return false
    end
    -- Your own bar in the Daylight gradient (the player page's Health bar
    -- color, regardless of the mode for other frames): blue to orange across
    -- the fill, the missing part in the gradient's purple, keeping the bar texture.
    if UF.PlayerGradient(f) then
        local m = Style.GRADIENT_MID
        local sweep = Style.SetBarGradient(f.health, true)
        UF.SetBarColor(f.health, m[1], m[2], m[3])
        if sweep then f.health:SetStatusBarColor(1, 1, 1, 1) end
        return false
    end
    if UF.PlayerAccent(f) then
        Style.PaintAccentBar(f.health, UF.SetBarColor)
        return false
    end
    Style.SetBarGradient(f.health, false)
    local mode = UF.HealthMode(f)
    -- Class gradient: the unit's pair (in test mode, the sample's class or
    -- reaction). Painted last, returning false so no plain color clears it.
    if mode == "classGradient" and not f.state and DUI.Gradients then
        DUI.Gradients.Paint(f.health, gradientKey(f), UF.SetBarColor, UF.MirrorGradient(f))
        return false
    end
    if mode == "customGradient" and not f.state and DUI.Gradients then
        DUI.Gradients.PaintStops(f.health, UF.HealthStops(f), UF.SetBarColor, UF.MirrorGradient(f))
        return false
    end
    if f.state or mode == "class" then
        UF.SetBarColor(f.health, r, g, b)
        return true
    end
    if mode == "custom" then
        local c = customHealth(f)
        UF.SetBarColor(f.health, Style.Soften(c[1], c[2], c[3]))
    elseif mode == "dark" then
        local d = UF.DARK_FILL
        f.health:SetStatusBarColor(d[1], d[2], d[3], 1)
        Style.NoteFillRGB(f.health:GetStatusBarTexture(), d[1], d[2], d[3])
        -- The health lost is missing health, so its ghost takes the missing part's color.
        ghostColor(f.health, r, g, b)
        -- Dark: the missing health in the unit's full color, unless the
        -- frame's page gives the empty part its own look.
        local back = Style.BarBack(f.health)
        if f.health.backLook then UF.SetBackColor(f.health, r, g, b)
        elseif back then back:SetVertexColor(r, g, b, UF.BackAlpha()) end
    else
        -- Dark, plain background. The fill follows the health.
        UF.SetBarColor(f.health, Style.Neutral())
        if pct then
            f.health:SetStatusBarColor(Health.GradientAt(pct / 100))
            Style.NoteFillRGB(f.health:GetStatusBarTexture(), Health.GradientAt(pct / 100))
        else
            UF.ApplyGradient(f)
        end
    end
    return false
end

-- Rage by stance (colors.rageStance): a warrior's own rage takes a color per
-- stance. The game numbers stances by their place on the stance bar, 1 Battle,
-- 2 Defensive, 3 Berserker. A druid's Bear Form is form 1 on rage too, so only
-- a warrior counts, and only your own rage: the game doesn't say another
-- warrior's stance.
UF.STANCE_KEYS = { "rageBattle", "rageDefensive", "rageBerserker" }
-- On retail each spec has two of the three, so the place says nothing: the
-- stance's spell does.
UF.STANCE_SPELLS = { [386164] = "rageBattle", [386208] = "rageDefensive", [386196] = "rageBerserker" }

-- Your class can read secret under the client's restrictions, so the last
-- plain answer is kept.
local playerClass
local function isWarrior()
    local _, class = UnitClass("player")
    if type(class) == "string" and not isSecret(class) then playerClass = class end
    return playerClass == "WARRIOR"
end

-- Your stance's place on the stance bar, or nil when it can't be read.
function UF.Stance()
    if type(GetShapeshiftForm) ~= "function" then return nil end
    local n = GetShapeshiftForm()
    if isSecret(n) or type(n) ~= "number" then return nil end
    return n
end

-- The { r, g, b } your rage paints in, or nil to paint it like any power.
function UF.StanceColor(token, unit)
    local c = UF.colors
    if not (c and c.rageStance == true) or unit ~= "player" then return nil end
    if isSecret(token) or token ~= "RAGE" or not isWarrior() then return nil end
    local n = UF.Stance()
    -- 0 is no stance: a new warrior has none yet, and the game errors when asked about it.
    if not n or n < 1 then return nil end
    local key = UF.STANCE_KEYS[n]
    if DUI.IS_RETAIL then
        local _, _, _, spell = GetShapeshiftFormInfo(n)
        key = type(spell) == "number" and not isSecret(spell) and UF.STANCE_SPELLS[spell]
    end
    local rgb = key and c[key]
    return type(rgb) == "table" and rgb or nil
end

-- The stance change: the new color is painted at once, then the old one is
-- wiped off from left to right under a bright band in the new color, so a
-- glance catches the switch. A horizontal gradient keeps the old pair while
-- it wipes; a vertical one fades the old color's middle out.
local function stanceLayers(bar)
    if bar.stanceOld then return bar.stanceOld, bar.stanceBand end
    local old = bar:CreateTexture(nil, "ARTWORK", nil, 1)
    Style.FollowFill(bar, old)
    old:Hide()
    local band = bar:CreateTexture(nil, "OVERLAY", nil, 6)
    band:SetTexture(DUI.MEDIA .. "glow.png")
    band:SetBlendMode("ADD")
    band:Hide()
    bar.stanceOld, bar.stanceBand = old, band
    return old, band
end

UF.STANCE_EDGE = 0.35   -- how soft the wipe's edge is, as a share of the bar
local function sweepStance(bar, was, now)
    local fill = bar:GetStatusBarTexture()
    if not DUI.Motion.On() or not bar:IsVisible() or type(fill) ~= "table" then return end
    local old, band = stanceLayers(bar)
    local a, b = was[1], was[2]
    old:SetTexture(fill:GetTexture())
    old:SetVertexColor(1, 1, 1, 1)
    old:Show()
    local flat = DUI.Gradients.Orientation() ~= "HORIZONTAL"
    local w = UF.STANCE_EDGE
    DUI.Motion.Tween(old, 0, 1, DUI.Motion.SLOW, function(p)
        -- The wipe's edge runs from just before the start to just past the end.
        local e = p * (1 + 2 * w) - w
        local l = math.min(1, math.max(0, (0 - e) / w + 0.5))
        local r = math.min(1, math.max(0, (1 - e) / w + 0.5))
        if flat then
            old:SetVertexColor((a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2, (l + r) / 2)
        else
            Style.Gradient(old, "HORIZONTAL", a[1], a[2], a[3], l, b[1], b[2], b[3], r)
        end
    end, function() old:Hide() end)
    -- Across the whole bar: the fill's own size is secret while the bar holds
    -- a secret value, the bar's never is.
    local h = bar:GetHeight()
    band:SetHeight(isSecret(h) and 1 or math.max(1, h or 1))
    DUI.Motion.Sweep(band, bar, { width = 28, dur = DUI.Motion.SLOW, color = now[2], alpha = 0.9 })
end

local function paintStance(bar, rgb, mode)
    Style.ClearBarStops(bar)
    local a, b
    if mode == "gradient" or mode == "customGradient" then
        local lo, hi = DUI.Gradients.PairFrom(rgb)
        UF.SetBarColor(bar, DUI.Gradients.MidOf(lo, hi))
        bar:SetStatusBarColor(1, 1, 1, 1)
        DUI.Gradients.PaintPair(bar:GetStatusBarTexture(), lo, hi)
        a, b = DUI.Gradients.PaintRGBOf(lo, hi)
    else
        local r, g, bl = Style.Soften(rgb[1], rgb[2], rgb[3])
        UF.SetBarColor(bar, r, g, bl)
        a = { r, g, bl }
        b = a
    end
    -- Whichever paint first sees the new stance runs the sweep: a rage change
    -- can arrive before the stance event.
    local n, was = UF.Stance(), bar.stanceEnds
    if was and bar.stanceN ~= n then sweepStance(bar, was, { a, b }) end
    bar.stanceN, bar.stanceEnds = n, { a, b }
end

-- Repaints your own rage bars when the stance changes (the player frame,
-- the free power bar is the same bar, and the personal display).
function UF.StanceChanged()
    local c = UF.colors
    if not (c and c.rageStance == true) or not isWarrior() then return end
    local _, token = UnitPowerType("player")
    local f = ns.frames and ns.frames.player
    if type(f) == "table" and f.power and not f.test and f.power:IsShown() then
        UF.PaintPower(f.power, token, "player", f)
    end
    if ns.Personal and ns.Personal.UpdatePower then ns.Personal.UpdatePower() end
end
DUI.RegisterEvent("UPDATE_SHAPESHIFT_FORM", function() UF.StanceChanged() end)

-- unit: the bar's unit, so the target's gradient mirrors like its health.
-- f (optional): its frame, whose own power color wins.
function UF.PaintPower(bar, token, unit, f)
    ghostColor(bar)
    if f and bar == f.power and UF.Owned(f, "powerFill") then
        Style.ClearBarStops(bar)
        bar:SetStatusBarColor(1, 1, 1, 1)
        ghostColor(bar, 1, 1, 1)
        if not UF.Owned(f, "powerBack") then UF.SetBackColor(bar, Style.PowerColor(token)) end
        UF.PaintGhost(bar)
        return
    end
    local mode, custom = UF.colors and UF.colors.power, UF.colors and UF.colors.powerColor
    local stops = UF.colors and UF.colors.powerGradient
    if f and f.powerMode and f.powerMode ~= "global" then
        mode = f.powerMode
        if mode == "custom" and type(f.powerCustom) == "table" then custom = f.powerCustom end
        if mode == "customGradient" and type(f.powerStops) == "table" then stops = f.powerStops end
    end
    local stance = UF.StanceColor(token, unit)
    if stance then return paintStance(bar, stance, mode) end
    bar.stanceN, bar.stanceEnds = nil, nil
    local mirror = (unit == "target" or unit == "targettarget") and not (UF.colors and UF.colors.mirrorGradient == false)
    if mode == "gradient" and DUI.Gradients then
        DUI.Gradients.Paint(bar, DUI.Gradients.PowerKey(token), UF.SetBarColor, mirror)
    elseif mode == "customGradient" and DUI.Gradients then
        DUI.Gradients.PaintStops(bar, stops, UF.SetBarColor, mirror)
    elseif mode == "custom" and type(custom) == "table" then
        local c = custom
        UF.SetBarColor(bar, Style.Soften(c[1], c[2], c[3]))
    else
        UF.SetBarColor(bar, Style.PowerColor(token))
    end
    UF.PaintGhost(bar)
end

-- Cuts to n whole letters. A UTF-8 letter starts with any byte outside 0x80-0xBF.
local function cutLetters(s, n)
    local count, i = 0, 1
    while i <= #s do
        local b = string.byte(s, i)
        if b < 0x80 or b >= 0xC0 then
            count = count + 1
            if count > n then return string.sub(s, 1, i - 1) end
        end
        i = i + 1
    end
    return s
end

-- A name over the letter limit is cut short (off by default). A secret name
-- can't be measured or cut, so it goes to SetText exactly as the client gives
-- it, like everywhere else a secret name is used.
-- n: the frame's letter limit (Max name length, 0 for no limit).
function UF.LimitName(name, n)
    if isSecret(name) or type(name) ~= "string" then return name end
    if type(n) ~= "number" or n <= 0 or #name <= n then return name end
    return cutLetters(name, n)
end

-- A frame's own color setting (white, class, custom), or for names the global
-- one. Class falls back to white while the class color isn't known.
local function textColor(mode, custom, r, g, b, lighten)
    if mode == "custom" and type(custom) == "table" then
        return custom[1], custom[2], custom[3]
    elseif mode == "class" and r then
        if lighten then return Style.Lighten(r, g, b, 0.3) end
        return r, g, b
    end
    return 1, 1, 1
end

-- Class gradient: UF.NameText writes each letter in the unit's pair, over the
-- pair's middle color, which is what a secret name (can't be split) shows in.
-- A dead, ghost or offline unit's name uses its plain color, like the bar.
function UF.PaintName(f, r, g, b)
    local mode = f.nameColorMode
    if mode == nil or mode == "global" then mode = UF.colors and UF.colors.name or "white" end
    f.nameKey = nil
    -- A plugin's name keeps its color and letters. The health text is still Daylight UI's.
    if UF.Owned(f, "name") then
        UF.PaintPercent(f, r, g, b)
        return
    end
    -- A class the game hides (battlegrounds) gets its flat class color.
    local hr, hg, hb
    if mode == "class" or mode == "classGradient" then hr, hg, hb = UF.HiddenClassColor(f) end
    local hidden = type(hr) ~= "nil"
    if mode == "classGradient" then
        if not f.state and not hidden and DUI.Gradients then f.nameKey = gradientKey(f) end
        mode = "class"
    end
    if mode == "white" then
        DUI.Palette.Paint(f.nameText, "SetTextColor", UF.NAME_COLOR, 1)
    elseif hidden then
        f.nameText:SetTextColor(hr, hg, hb)
    elseif f.nameKey then
        f.nameText:SetTextColor(DUI.Gradients.Mid(f.nameKey))
    else
        f.nameText:SetTextColor(textColor(mode, f.nameCustom, r, g, b, true))
    end
    UF.PaintPercent(f, r, g, b)
end

-- The name as written, in the pair's letters when UF.PaintName chose one.
function UF.NameText(f, name)
    if f.nameKey then return DUI.Gradients.Text(f.nameKey, name) end
    return name
end

-- The health text color: white (matching the large number), the unit's class
-- color, or a chosen one.
function UF.PaintPercent(f, r, g, b)
    -- A plugin's health text keeps its color. Daylight UI still writes the text.
    if UF.Owned(f, "percent") then return end
    local mode = f.percentColorMode
    local hr, hg, hb
    if mode == "class" then hr, hg, hb = UF.HiddenClassColor(f) end
    if f.state then
        -- DEAD / GHOST / OFFLINE: a warm label instead of a number.
        Style.InkText(f.percentText, "LABEL")
    elseif type(hr) ~= "nil" then
        f.percentText:SetTextColor(hr, hg, hb)
    elseif mode == "class" or mode == "custom" then
        f.percentText:SetTextColor(textColor(mode, f.percentCustom, r, g, b))
    else
        local c = f.bigNumber and UF.BIG_NUMBER_COLOR or UF.WHITE
        DUI.Palette.Paint(f.percentText, "SetTextColor", c, 1)
    end
end

-- hideFull: the text's alpha from the core's full curve (0 at full), which
-- works with secret power. A cast bar lying over the power bar keeps the text
-- hidden (fs.underCast, set by CastBar.lua): every power change would bring it
-- back over the spell name.
local function powerAtFull(fs, u, hideFull)
    if fs.underCast then return end
    local curve = hideFull and UnitPowerPercent and Health.FullCurve()
    if curve then
        fs:SetAlpha(UnitPowerPercent(u, nil, false, curve))
        return
    end
    fs:SetAlpha(1)
end

-- UF.WritePower as a format and its values, for a text built from several
-- parts (Texts.lua).
UF.PowerFormat = Health.PowerFormat

-- UF.WritePower for test mode samples. pct is the sample's power percent.
-- value counts only for mana; rage, energy and focus run 0 to 100.
function UF.WriteSamplePower(fs, format, pct, value, sign, hideFull, token)
    pct = pct or 0
    if token and token ~= "MANA" then value = nil end
    fs:SetFormattedText(Health.FormatSample(format or "value", pct, value, sign))
    if not fs.underCast then fs:SetAlpha((hideFull and pct >= 100) and 0 or 1) end
end

-- The power text's own alpha again, once a cast bar stops covering it.
UF.PowerTextAlpha = powerAtFull

function UF.WritePower(fs, format, u, hideFull, sign)
    powerAtFull(fs, u, hideFull)
    fs:SetFormattedText(UF.PowerFormat(format, u, sign))
end
