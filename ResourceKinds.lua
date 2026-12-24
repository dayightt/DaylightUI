-- Retail's class resources, one entry each: who has it, how it is drawn and
-- how its value is read. The unit frames build a row from each entry your
-- class can have, and the nameplates put its points on your target's plate.
-- Nothing here runs on WoW: Forever.
--
-- shape "pips": one small bar per point. The count goes whole into every pip,
-- each spanning one point, so a secret count still fills the right ones.
-- shape "runes": six bars, each filled by the client while its rune recharges.
-- shape "bar": one bar. shape "aura": one bar the client fills from a buff.

local _, DUI = ...

local K = {}
DUI.ResourceKinds = K

local isSecret = DUI.IsSecret
local PT = type(Enum) == "table" and Enum.PowerType or {}

K.POWER = {
    Mana = PT.Mana or 0, ComboPoints = PT.ComboPoints or 4, Runes = PT.Runes or 5, SoulShards = PT.SoulShards or 7,
    LunarPower = PT.LunarPower or 8, HolyPower = PT.HolyPower or 9, Maelstrom = PT.Maelstrom or 11, Chi = PT.Chi or 12,
    Insanity = PT.Insanity or 13, ArcaneCharges = PT.ArcaneCharges or 16, Essence = PT.Essence or 19,
}

-- Spells the aura-driven bars watch (the game's own ids).
K.EBON_MIGHT = 395296
K.EBON_MIGHT_SPAN = 20          -- seconds a full bar stands for, as the game's
K.DARK_HEART = 1225789          -- Devourer's stacks outside Void Metamorphosis
K.VOID_META = 1217607           -- the form itself
K.SILENCE_WHISPERS = 1227702    -- and the stacks inside it
K.STAGGER_YELLOW, K.STAGGER_RED = 0.3, 0.6   -- shares of your health, as the game's
K.ESSENCE_REFILL = 5            -- seconds per essence when the regen can't be read
K.RUNES = 6
K.RUNE_DIM = 0.45               -- a recharging rune that can't be timed
K.READY_LIFT = 0.45             -- how far holy power's ready pips move toward white
K.CHARGED_COLOR = { 0.44, 0.77, 1.00 }
K.CHARGED_EMPTY = 0.5           -- a rogue's charged point while empty

-- A game call whose answer may be missing or secret: the plain value, or nil.
local function plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local v = fn(...)
    if isSecret(v) or type(v) == "nil" then return nil end
    return v
end
K.Plain = plain

-- Your main power type right now, or nil while it reads secret.
local function mainPower()
    return plain(UnitPowerType, "player")
end

local function spec()
    local S = C_SpecializationInfo
    local get = type(S) == "table" and S.GetSpecialization or GetSpecialization
    return plain(get)
end
K.Spec = spec

-- The colors are the game's own bar colors where it has one (PowerBarColor);
-- runes, essence and arcane charges are Daylight UI's picks, since the game
-- draws those with art.
K.LIST = {
    { id = "holyPower", label = "Holy Power", classes = { PALADIN = true }, shape = "pips",
      power = K.POWER.HolyPower, token = "HOLY_POWER", max = 5, readyAt = 3,
      color = { 0.95, 0.90, 0.60 }, pair = { { 0.60, 0.45, 0.10 }, { 1.00, 0.95, 0.65 } } },
    { id = "comboPoints", label = "Combo Points", classes = { ROGUE = true, DRUID = true }, shape = "pips",
      power = K.POWER.ComboPoints, token = "COMBO_POINTS", max = 5, charged = { ROGUE = true },
      color = { 1.00, 0.96, 0.41 }, pair = { { 0.55, 0.38, 0.02 }, { 1.00, 0.85, 0.30 } },
      -- A druid has them only while on energy, whatever the spec.
      shows = function(class)
          if class ~= "DRUID" then return true end
          local p = mainPower()
          return p == nil or p == (PT.Energy or 3)
      end },
    { id = "runes", label = "Runes", classes = { DEATHKNIGHT = true }, shape = "runes", max = K.RUNES,
      color = { 0.55, 0.75, 0.85 }, pair = { { 0.20, 0.40, 0.55 }, { 0.70, 0.90, 1.00 } },
      specColors = { { 0.85, 0.20, 0.22 }, { 0.35, 0.72, 1.00 }, { 0.45, 0.80, 0.30 } } },
    { id = "soulShards", label = "Soul Shards", classes = { WARLOCK = true }, shape = "pips",
      power = K.POWER.SoulShards, token = "SOUL_SHARDS", max = 5, minLevel = 10, partialSpec = 3,
      color = { 0.62, 0.42, 0.78 }, pair = { { 0.30, 0.14, 0.42 }, { 0.78, 0.55, 0.95 } } },
    { id = "chi", label = "Chi", classes = { MONK = true }, specs = { [3] = true }, shape = "pips",
      power = K.POWER.Chi, token = "CHI", max = 5,
      color = { 0.71, 1.00, 0.92 }, pair = { { 0.15, 0.55, 0.45 }, { 0.75, 1.00, 0.92 } } },
    { id = "arcaneCharges", label = "Arcane Charges", classes = { MAGE = true }, specs = { [1] = true }, shape = "pips",
      power = K.POWER.ArcaneCharges, token = "ARCANE_CHARGES", max = 4, unmodified = true,
      color = { 0.55, 0.50, 1.00 }, pair = { { 0.22, 0.16, 0.70 }, { 0.72, 0.62, 1.00 } } },
    { id = "essence", label = "Essence", classes = { EVOKER = true }, shape = "pips",
      power = K.POWER.Essence, token = "ESSENCE", max = 5, refill = true,
      color = { 0.30, 0.78, 0.68 }, pair = { { 0.08, 0.40, 0.36 }, { 0.45, 0.92, 0.80 } } },
    { id = "stagger", label = "Stagger", classes = { MONK = true }, specs = { [1] = true }, shape = "bar",
      color = { 0.52, 1.00, 0.52 }, pair = { { 0.16, 0.50, 0.18 }, { 0.60, 1.00, 0.58 } },
      steps = { { 0.52, 1.00, 0.52 }, { 1.00, 0.98, 0.72 }, { 1.00, 0.42, 0.42 } } },
    { id = "soulFragments", label = "Soul Fragments", classes = { DEMONHUNTER = true }, specs = { [3] = true }, shape = "bar",
      color = { 0.35, 0.25, 0.73 }, pair = { { 0.16, 0.10, 0.42 }, { 0.50, 0.40, 0.92 } },
      formColor = { 0.11, 0.34, 0.71 } },
    { id = "ebonMight", label = "Ebon Might", classes = { EVOKER = true }, specs = { [3] = true }, shape = "aura",
      spell = K.EBON_MIGHT, span = K.EBON_MIGHT_SPAN,
      color = { 0.90, 0.55, 0.30 }, pair = { { 0.50, 0.24, 0.08 }, { 1.00, 0.68, 0.40 } } },
    { id = "mana", label = "Extra Mana Bar", classes = { PRIEST = true, SHAMAN = true }, shape = "bar",
      power = K.POWER.Mana, token = "MANA", gradient = "MANA",
      color = { 0.25, 0.45, 1.00 }, pair = { { 0.14, 0.10, 0.55 }, { 0.55, 0.55, 1.00 } },
      -- Only while your main bar shows the spec's own power instead of mana.
      -- A druid's is the mana strip under the player frame's power bar.
      shows = function()
          local p = mainPower()
          return p == K.POWER.Insanity or p == K.POWER.Maelstrom
      end },
}

K.BY_ID = {}
for i, kind in ipairs(K.LIST) do
    kind.order = i
    K.BY_ID[kind.id] = kind
    kind.pips = kind.shape == "pips" or kind.shape == "runes"
end

K.HEIGHT, K.GAP, K.BORDER_PX = 8, 3, 2   -- a pip's height, the gap between two, its border

-- One resource's default settings (resources.<id>). A new profile shows it on
-- the player frame, above, as wide as the frame.
function K.Defaults(kind)
    local c = kind.color
    local d = {
        enabled = true, anchor = "player", side = "above", align = "center", x = 0, y = 0,
        stretch = true, width = 200, height = K.HEIGHT, gap = K.GAP,
        shell = { own = false, borderPx = K.BORDER_PX, cornerPx = 2, shadowPx = 2 },
        slant = true, slantOuter = true, slantUnder = false, slantUnderOuter = true, ownAngle = false, lean = 0.21,
        colorMode = "type", color = { c[1], c[2], c[3] }, customGradient = DUI.Style.DefaultStops(),
        back = "dim", backBright = 0.4, backColor = { 0.10, 0.10, 0.11 }, backAlpha = 0.8,
        showText = false, textFormat = "value", textHideFull = false, textPos = "center", textSize = 0, textX = 0, textY = 0,
        ownFade = false, fade = DUI.Fade.Defaults({ empty = false, full = false }),
        barFx = DUI.BarFx.Defaults(),
        media = { bar = "general", barBack = "general", font = "general" },
    }
    if kind.shape == "pips" then
        d.fullRed, d.fullAll, d.fullColor = false, false, { 0.95, 0.22, 0.2 }
    end
    if kind.charged then local c = K.CHARGED_COLOR; d.chargedColor = { c[1], c[2], c[3] } end
    -- The seconds until a rune or a point is back, on the pip itself.
    if K.Timed(kind) then d.showTime, d.timeSize, d.timeX, d.timeY = false, 0, 0, 0 end
    -- A kind that starts somewhere else (kind.defaults) says so itself.
    for k, v in pairs(kind.defaults or {}) do d[k] = v end
    return d
end

-- Whether its points come back on a timer a number can count down.
function K.Timed(kind) return kind.shape == "runes" or kind.refill == true end

-- Whether a class can ever have the resource (decides what is built at all).
-- everyone: a kind every class has.
function K.ForClass(kind, class)
    return kind.everyone == true or (kind.classes ~= nil and kind.classes[class] == true)
end

-- Whether it applies right now: spec, level, form. A secret or unread spec
-- counts as a match, so a restriction never hides a resource you have.
function K.Applies(kind, class)
    if not K.ForClass(kind, class) then return false end
    if kind.specs then
        local s = spec()
        if s ~= nil and not kind.specs[s] then return false end
    end
    if kind.minLevel then
        local level = plain(UnitLevel, "player")
        if level ~= nil and level < kind.minLevel then return false end
    end
    if kind.shows and not kind.shows(class) then return false end
    return true
end

-- How many points a pip resource has now. The player's own maximum reads
-- plain by the game's rule; if it doesn't, the last one seen stands.
function K.Max(kind, row)
    -- A kind that isn't a power counts its own points (kind.maxOf).
    if kind.maxOf then
        local m = kind.maxOf(row)
        if type(m) == "number" and m > 0 then
            row.lastMax = m
            return m
        end
        return row.lastMax or kind.max
    end
    if kind.shape == "runes" then return kind.max end
    local max = plain(UnitPowerMax, "player", kind.power)
    if type(max) == "number" and max > 0 then
        row.lastMax = max
        return max
    end
    return row.lastMax or kind.max
end

-- Warlock shards come in tenths for Destruction: how many power units one
-- shard is, or 1 when each pip is a whole point.
function K.PartialMod(kind)
    if not kind.partialSpec or spec() ~= kind.partialSpec then return 1 end
    local mod = plain(UnitPowerDisplayMod, kind.power)
    if type(mod) == "number" and mod > 1 then return mod end
    return 1
end

-- The count to hand to the pips, possibly secret. unmodified = in tenths.
function K.Count(kind, unmodified)
    if kind.count then
        local n = kind.count()
        if type(n) == "nil" then return 0 end
        return n
    end
    return UnitPower("player", kind.power, unmodified or kind.unmodified or false)
end

-- A rogue's charged points as a set { [index] = true }, or nil while the list
-- is secret or the game gives none.
function K.Charged(kind, class)
    if not (kind.charged and kind.charged[class]) or type(GetUnitChargedPowerPoints) ~= "function" then return nil end
    local list = GetUnitChargedPowerPoints("player")
    if isSecret(list) or type(list) ~= "table" then return nil end
    local set = {}
    for _, index in ipairs(list) do
        if isSecret(index) then return nil end
        set[index] = true
    end
    return set
end

-- Runes: start, duration and ready for each, plain or nil, then the order the
-- game shows them in (ready first, then the one back soonest). When any rune
-- can't be read plain the order is left as it is.
function K.Runes(out)
    local sortable = true
    for i = 1, K.RUNES do
        local r = out[i] or {}
        out[i] = r
        local start, duration, ready = GetRuneCooldown(i)
        r.index = i
        r.secretReady = isSecret(ready) and ready or nil
        r.start = (not isSecret(start) and type(start) == "number") and start or nil
        r.duration = (not isSecret(duration) and type(duration) == "number") and duration or nil
        if isSecret(ready) or type(ready) ~= "boolean" then
            r.ready = nil
            sortable = false
        else
            r.ready = ready
            if not ready and not (r.start and r.duration) then sortable = false end
        end
    end
    if sortable then
        table.sort(out, function(a, b)
            if a.ready ~= b.ready then return a.ready end
            if not a.ready and a.start ~= b.start then return a.start < b.start end
            return a.index < b.index
        end)
    end
    return out, sortable
end

-- Essence: seconds until the next one and how long a whole one takes, or nil
-- when either read is secret (the pips then show whole points only).
function K.EssenceRefill(kind)
    local partial = plain(UnitPartialPower, "player", kind.power)
    if type(partial) ~= "number" then return nil end
    local regen = plain(GetPowerRegenForPowerType, kind.power)
    local period = (type(regen) == "number" and regen > 0) and (1 / regen) or K.ESSENCE_REFILL
    local done = math.max(0, math.min(1, partial / 1000))
    return period * (1 - done), period
end

-- Filling a row's pips. A row holds kind, pips (each { bar, full?, ready?,
-- refill? }) and, for runes, a runes table.

function K.SetAll(r, value)
    for _, pip in ipairs(r.pips) do
        pip.bar:SetValue(value)
        if pip.full then pip.full:SetValue(value) end
        if pip.ready then pip.ready:SetValue(value) end
    end
end

-- Each pip's range. mod: power units per pip (10 for Destruction's shards).
function K.SetRanges(r, mod)
    local n = #r.pips
    local at = r.kind.readyAt
    for i, pip in ipairs(r.pips) do
        pip.bar:SetMinMaxValues((i - 1) * mod, i * mod)
        if pip.full then pip.full:SetMinMaxValues((n - 1) * mod, n * mod) end
        if pip.ready then
            local from = math.max(i, at)
            pip.ready:SetMinMaxValues((from - 1) * mod, from * mod)
        end
    end
    r.mod = mod
end

local function sameSet(a, b)
    if a == b then return true end
    if not (a and b) then return false end
    for k in pairs(a) do if not b[k] then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
end

function K.Timer(bar, start, duration, remaining)
    local d = bar.duration or C_DurationUtil.CreateDuration()
    bar.duration = d
    d:SetTimeFromStart(start, duration)
    local dir = Enum.StatusBarTimerDirection
    bar:SetTimerDuration(d, Enum.StatusBarInterpolation.Immediate, remaining and dir.RemainingTime or dir.ElapsedTime)
    bar.timed = true
    -- Kept for a countdown number over the bar.
    bar.timerStart, bar.timerLength, bar.timerObject = start, duration, nil
end

function K.Untimed(bar, value)
    bar.timed = nil
    bar.timerStart, bar.timerLength, bar.timerObject = nil, nil, nil
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(value)
end

-- A pip row's count, handed whole to each pip. Returns the whole points
-- (possibly secret) and whether the charged points changed (r.charged), which
-- wants a repaint.
function K.FillPips(r, class)
    local kind = r.kind
    local mod = K.PartialMod(kind)
    if mod ~= r.mod or r.ranged ~= #r.pips then
        K.SetRanges(r, mod)
        r.ranged = #r.pips
    end
    local value = K.Count(kind, mod > 1)
    K.SetAll(r, value)
    local recharge = false
    if kind.charged then
        local charged = K.Charged(kind, class)
        if not sameSet(charged, r.charged) then
            r.charged = charged
            recharge = true
        end
    end
    local points = value
    if mod > 1 then points = K.Count(kind, false) end
    if not (isSecret(points) or type(points) ~= "number") then points = math.floor(points) end
    if kind.refill then
        -- The next point coming back: timed here from the regen, or on a
        -- duration object the kind hands over (kind.refillOf).
        local period, left, duration
        if not isSecret(points) and type(points) == "number" and points < #r.pips then
            if kind.refillOf then duration = kind.refillOf(r, points) else left, period = K.EssenceRefill(kind) end
        end
        for i, pip in ipairs(r.pips) do
            local o = pip.refill
            if duration and i == points + 1 then
                o:SetMinMaxValues(0, 1)
                o:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.ElapsedTime)
                o.timed = true
                o.timerStart, o.timerLength, o.timerObject = nil, nil, duration
                o:Show()
            elseif period and i == points + 1 then
                K.Timer(o, GetTime() - (period - left), period)
                o:Show()
            else
                o.timed = nil
                o.timerStart, o.timerLength, o.timerObject = nil, nil, nil
                o:Hide()
            end
        end
    end
    return points, recharge
end

-- A rune row: ready ones full, the rest filled by the client as they come
-- back. Returns how many are ready; r.sorted = every one could be read.
function K.FillRunes(r)
    local runes, sorted = K.Runes(r.runes)
    local ready = 0
    for slot, pip in ipairs(r.pips) do
        local rune = runes[slot]
        local bar = pip.bar
        bar:SetAlpha(1)
        if rune.ready == true then
            K.Untimed(bar, 1)
            ready = ready + 1
        elseif rune.ready == false and rune.start and rune.duration and rune.duration > 0 then
            bar:SetMinMaxValues(0, 1)
            K.Timer(bar, rune.start, rune.duration)
        elseif rune.secretReady ~= nil then
            -- Can't be timed or read: full, bright or dim by the game's own flag.
            K.Untimed(bar, 1)
            bar:SetAlphaFromBoolean(rune.secretReady, 1, K.RUNE_DIM)
        else
            K.Untimed(bar, 0)
        end
    end
    r.sorted = sorted
    return ready
end

-- The color a resource drawn as points has in the game: by spec for runes.
function K.PointColor(kind)
    return kind.specColors and kind.specColors[spec() or 0] or kind.color
end

-- The one resource of a class drawn as points, or nil.
function K.PointsOf(class)
    for _, kind in ipairs(K.LIST) do
        if kind.pips and kind.classes and kind.classes[class] then return kind end
    end
end

function K.InVehicle()
    return plain(UnitHasVehicleUI, "player") == true
end

-- Stagger: the value (maybe secret) and your health maximum (plain or nil).
function K.Stagger()
    local value = 0
    if type(UnitStagger) == "function" then
        local v = UnitStagger("player")
        if type(v) ~= "nil" then value = v end
    end
    return value, plain(UnitHealthMax, "player")
end

-- Which of the three stagger colors a plain value takes: 1 green, 2 yellow, 3 red.
function K.StaggerStep(value, max)
    if isSecret(value) or type(value) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    local share = value / max
    if share >= K.STAGGER_RED then return 3 end
    if share >= K.STAGGER_YELLOW then return 2 end
    return 1
end

local function auraOf(spellID)
    local A = C_UnitAuras
    if type(A) ~= "table" or type(A.GetPlayerAuraBySpellID) ~= "function" then return nil end
    -- The client refuses an aura read outright while auras are secret.
    local ok, aura = pcall(A.GetPlayerAuraBySpellID, spellID)
    if not ok or isSecret(aura) or type(aura) ~= "table" then return nil end
    return aura
end
K.AuraOf = auraOf

-- Devourer's fragments: stacks, maximum and whether Void Metamorphosis is up.
-- The game hides an aura from addons while it is secret, so in a fight the
-- read can come back empty with the buff still up: then nothing is returned
-- and the bar keeps what it showed.
function K.Fragments(inFight)
    local form = auraOf(K.VOID_META) ~= nil
    local aura = auraOf(form and K.SILENCE_WHISPERS or K.DARK_HEART)
    local stacks = aura and aura.applications
    if isSecret(stacks) then return stacks, nil, form end
    if type(stacks) ~= "number" then
        if inFight then return nil end
        stacks = 0
    end
    local max
    if form then
        max = plain(GetCollapsingStarCost)
    elseif type(C_Spell) == "table" then
        max = plain(C_Spell.GetSpellMaxCumulativeAuraApplications, K.DARK_HEART)
    end
    return stacks, (type(max) == "number" and max > 0) and max or nil, form
end
