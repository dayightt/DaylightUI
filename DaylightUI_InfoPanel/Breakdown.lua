-- Hover breakdown. Resting the mouse on a meter row opens a small panel
-- next to the meter showing that player's spells (and targets, for damage
-- done) in the current mode.
--
-- The game looks up a player by GUID, but in combat other players' GUIDs
-- are secret and it won't accept a secret one. Meter.GuidOf finds a plain
-- GUID where it can (yours, or a class + spec map taken out of combat);
-- anyone else waits until combat ends. Combat amounts are secret too, so
-- they go straight into bars and text, and shares and targets are only
-- computed from plain values.

local _, ns = ...
local DUI = DaylightUI
local isSecret = DUI.IsSecret
local L = DUI.L
local Style, Pixel = DUI.Style, DUI.Pixel

local Breakdown = {}
ns.Breakdown = Breakdown

Breakdown.WIDTH = 240
Breakdown.ROWS = 8            -- max spells
Breakdown.TARGETS = 3         -- max targets
Breakdown.ROW = 16
Breakdown.GAP = 6             -- gap to the meter
Breakdown.PAD = 6
Breakdown.WAIT = DUI.L["Available after combat"]
Breakdown.ROW_CFG = { rank = false, icons = "class" }   -- icon slot shows the spell icon
Breakdown.TARGET_CFG = { rank = false, icons = "none" }

-- Test mode spells per mode. Amounts are fractions of the player's total.
Breakdown.SAMPLE = {
    damage = { { "Lashing Strike", 0.34 }, { "Shardblade", 0.24 }, { "Stormlight Surge", 0.17 },
               { "Windrunner Dive", 0.12 }, { "Melee", 0.08 }, { "Spren Bond", 0.05 } },
    healing = { { "Regrowth Surge", 0.41 }, { "Stormlight Mend", 0.27 }, { "Progression", 0.18 },
                { "Tension Ward", 0.09 }, { "Soulcast Salve", 0.05 } },
    taken = { { "Chasmfiend Bite", 0.38 }, { "Thunderclast Slam", 0.26 }, { "Parshendi Rhythm", 0.19 },
              { "Axehound Maul", 0.11 }, { "Falling Rock", 0.06 } },
    other = { { "Lashing Strike", 0.5 }, { "Shardblade", 0.3 }, { "Melee", 0.2 } },
}
-- Sample icons by place in the list (the game's own art), so a sample row
-- looks like a real one.
Breakdown.SAMPLE_ICONS = { 132355, 135131, 135807, 132169, 132147, 136048 }
Breakdown.SAMPLE.dps = Breakdown.SAMPLE.damage
Breakdown.SAMPLE.hps = Breakdown.SAMPLE.healing
Breakdown.SAMPLE.absorbs = Breakdown.SAMPLE.healing
Breakdown.SAMPLE_TARGETS = { { "Chasmfiend", 0.52 }, { "Axehound", 0.31 }, { "Whitespine", 0.17 } }

local frame, owner, rows, targetRows

-- Modes for damage dealt, which have targets.
local DEALT = { damage = true, dps = true }

-- ---------------------------------------------------------------------
-- What to show
-- ---------------------------------------------------------------------

-- The game's data for this source in the meter's mode and fight, or nil
-- and a reason.
local function sourceData(src, meter)
    local mode = meter.Mode()
    if mode.key == "deaths" then return nil end
    local guid, creature = ns.Meter.GuidOf(src)
    if guid == nil and creature == nil then return nil, Breakdown.WAIT end
    local E = Enum and Enum.DamageMeterType
    local kind = E and E[mode.type]
    if kind == nil or not C_DamageMeter then return nil end
    local ok, data
    if meter.fight then
        ok, data = pcall(C_DamageMeter.GetCombatSessionSourceFromID or error, meter.fight, kind, guid, creature)
    else
        ok, data = pcall(C_DamageMeter.GetCombatSessionSourceFromType or error, meter.SessionType(), kind, guid, creature)
    end
    if not ok or type(data) ~= "table" or type(data.combatSpells) ~= "table" then return nil end
    return data
end

-- A player's spells as { { name, icon, amount }, ... }, biggest first, or
-- nil and a reason. meter defaults to the panel's meter.
function Breakdown.Spells(src, meter)
    meter = meter or ns.Meter
    local mode = meter.Mode()
    if mode.key == "deaths" then return Breakdown.DeathHits(src) end
    if meter.Sample() then
        local list = Breakdown.SAMPLE[mode.key] or Breakdown.SAMPLE.other
        local out = {}
        for i, s in ipairs(list) do
            local amount = math.floor((src.totalAmount or 0) * s[2])
            out[i] = { name = s[1], amount = amount, rate = math.floor(amount / ns.Meter.SAMPLE_SECONDS),
                       icon = Breakdown.SAMPLE_ICONS[i] }
        end
        return out
    end
    local data, why = sourceData(src, meter)
    if not data then return nil, why end
    local out = {}
    for _, s in ipairs(data.combatSpells) do
        local id, name, icon = s.spellID, nil, nil
        if type(id) ~= "nil" and C_Spell then
            -- GetSpellName accepts a secret id; GetSpellTexture doesn't.
            if C_Spell.GetSpellName then
                local okN, n = pcall(C_Spell.GetSpellName, id)
                if okN then name = n end
            end
            if not isSecret(id) and C_Spell.GetSpellTexture then
                local okI, tex = pcall(C_Spell.GetSpellTexture, id)
                if okI then icon = tex end
            end
        end
        if type(name) == "nil" then name = s.creatureName end
        if type(name) == "nil" then name = DUI.L["Melee"] end
        local amount = s.totalAmount
        if type(amount) == "nil" then amount = 0 end
        out[#out + 1] = { name = name, icon = icon, amount = amount, rate = s.amountPerSecond, id = id, overkill = s.overkillAmount,
                          avoidable = s.isAvoidable, deadly = s.isDeadly, creature = s.creatureName }
    end
    return Breakdown.MergeSameName(Breakdown.FoldSwings(out))
end

-- Plain numbers added, or nil when either can't be (secret or missing).
local function addPlain(a, b)
    if type(a) ~= "number" or type(b) ~= "number" or isSecret(a) or isSecret(b) then return nil end
    return a + b
end

-- Whether every entry's name, id and amount can be compared and added. In a
-- fight they're secret, and the list has to stay as the game gave it.
local function allPlain(list)
    for _, s in ipairs(list) do
        if isSecret(s.amount) or isSecret(s.id) or isSecret(s.name) or isSecret(s.creature)
           or type(s.amount) ~= "number" or type(s.id) ~= "number" or type(s.name) ~= "string" then
            return false
        end
    end
    return true
end

Breakdown.ATTACK = 6603             -- the plain weapon swing
-- Procs whose extra swing is a spell of its own that hits with the weapon and
-- adds nothing. Found by name: every rank and each hand shares it, and no
-- other spell with these names deals damage.
Breakdown.SWING_PROCS = { 8516, 439440 }    -- Windfury Totem, Windfury Weapon
-- Every spell that only grants extra attacks (Hand of Justice, Sword
-- Specialization, Reckoning, Thrash, Ironfoe...). Found by spell id, since a
-- few share their name with a spell that deals damage by itself.
Breakdown.EXTRA_ATTACKS = {}
if DUI.IS_RETAIL then Breakdown.SWING_PROCS = {} end   -- there Windfury's hits are its own damage
for _, id in ipairs(DUI.IS_RETAIL and {} or { 3391, 8233, 8236, 10484, 15494, 15601, 15642, 16361, 16459, 16843, 18797, 18941,
                      19105, 19109, 20178, 21919, 25175, 27035, 369079, 407973, 414739, 461985, 468255,
                      469122, 469140, 1213381, 1232045, 1257049, 1290533 }) do
    Breakdown.EXTRA_ATTACKS[id] = true
end

-- The swings an extra-attack proc grants are plain weapon hits like any other,
-- but the game can list them under the proc's own name. They become Attack
-- entries here, which MergeSameName then adds to the Attack row.
function Breakdown.FoldSwings(list)
    local nameOf = C_Spell and C_Spell.GetSpellName
    if not nameOf or not allPlain(list) then return list end
    local attack = nameOf(Breakdown.ATTACK)
    if type(attack) ~= "string" or isSecret(attack) then return list end
    local procs = {}
    for _, id in ipairs(Breakdown.SWING_PROCS) do
        local name = nameOf(id)
        if type(name) == "string" and not isSecret(name) then procs[name] = true end
    end
    local icon
    for _, s in ipairs(list) do
        if procs[s.name] or Breakdown.EXTRA_ATTACKS[s.id] then
            if icon == nil then icon = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(Breakdown.ATTACK) or false end
            s.id, s.name, s.icon = Breakdown.ATTACK, attack, icon or s.icon
        end
    end
    return list
end

-- A flag true on either entry; a secret flag is kept as it is, never tested.
local function eitherTrue(a, b)
    if isSecret(a) or isSecret(b) then return a end
    return a == true or b == true
end

-- Some spells come back from the game as two entries with one name: a
-- dual-wield Whirlwind logs each hand's hits under its own spell id. Shown
-- apart they read as the same spell twice, so entries with the same name (and
-- the same pet, for a pet's spells) become one row with the amounts added,
-- biggest first again. Only plain names, ids and amounts can be compared and
-- added; in a fight, where they're secret, the list stays as the game gave it.
function Breakdown.MergeSameName(list)
    if not allPlain(list) then return list end
    local byKey, out = {}, {}
    for _, s in ipairs(list) do
        local key = s.name .. "\0" .. (type(s.creature) == "string" and s.creature or "")
        local into = byKey[key]
        if into then
            if s.amount > into.amount then into.id, into.icon = s.id, s.icon or into.icon end
            into.amount = into.amount + s.amount
            into.rate = addPlain(into.rate, s.rate)
            into.overkill = addPlain(into.overkill, s.overkill) or into.overkill or s.overkill
            into.avoidable = eitherTrue(into.avoidable, s.avoidable)
            into.deadly = eitherTrue(into.deadly, s.deadly)
        else
            byKey[key] = s
            out[#out + 1] = s
        end
    end
    if #out < #list then table.sort(out, function(a, b) return a.amount > b.amount end) end
    return out
end

-- A death's last hits, killing blow first, or nil and a reason.
function Breakdown.DeathHits(src)
    local log, why = ns.DeathLog.Read(src and src.deathRecapID)
    if not log then return nil, why end
    local out = {}
    for i = #log.events, 1, -1 do
        local e = log.events[i]
        out[#out + 1] = { name = e.spell, icon = e.icon, amount = e.amount, heal = e.heal, death = true }
    end
    return out
end

-- Damage per target, merged by name, biggest first, or nil and a reason.
-- Merging compares names, so this only works out of combat.
function Breakdown.Targets(src, meter)
    meter = meter or ns.Meter
    if meter.Sample() then
        local out = {}
        for i, t in ipairs(Breakdown.SAMPLE_TARGETS) do
            out[i] = { name = t[1], amount = math.floor((src.totalAmount or 0) * t[2]) }
        end
        return out
    end
    local data, why = sourceData(src, meter)
    if not data then return nil, why end
    local byName, out = {}, {}
    for _, s in ipairs(data.combatSpells) do
        local d = s.combatSpellDetails
        if type(d) == "table" then
            local name, amount = d.unitName, d.amount
            if type(amount) == "nil" then amount = s.totalAmount end
            if isSecret(name) or isSecret(amount) then return nil, Breakdown.WAIT end
            if type(name) == "string" and name ~= "" and type(amount) == "number" then
                local t = byName[name]
                if not t then
                    t = { name = name, class = d.unitClassFilename, amount = 0 }
                    byName[name] = t
                    out[#out + 1] = t
                end
                t.amount = t.amount + amount
            end
        end
    end
    table.sort(out, function(a, b) return a.amount > b.amount end)
    return out
end

-- ---------------------------------------------------------------------
-- The panel
-- ---------------------------------------------------------------------

local function newRow(list, i, cfg)
    local r = ns.Rows.New(frame, Style.SIZE.tiny)
    r.layoutCfg = cfg
    list[i] = r
    return r
end

local function build()
    frame = CreateFrame("Frame", "DaylightUIMeterBreakdown", UIParent)
    DUI.Movers.FollowScale(frame)
    frame:SetFrameStrata("TOOLTIP")
    frame:SetClampedToScreen(true)
    Style.Shell(frame)
    Breakdown.name = Style.Text(frame, Style.SIZE.small, "LEFT")
    Breakdown.name:SetWordWrap(false)
    Breakdown.total = Style.Text(frame, Style.SIZE.small, "RIGHT")
    Breakdown.sub = Style.Text(frame, Style.SIZE.tiny, "LEFT")
    Breakdown.sub:SetWordWrap(false)
    Breakdown.targetsHead = Style.Text(frame, Style.SIZE.tiny, "LEFT")
    Breakdown.hint = Style.Text(frame, Style.SIZE.tiny, "LEFT")
    Breakdown.hint:SetWordWrap(false)
    rows, targetRows = {}, {}
    Breakdown.rows, Breakdown.targetRows = rows, targetRows
    frame:Hide()
end

-- Left of the meter, or right of it when there's no room on the left.
local function place(bar)
    frame:ClearAllPoints()
    local inset = (ns.Panel.inset or 0) + Breakdown.GAP
    local left = bar:GetLeft()
    if type(left) == "number" and left * bar:GetEffectiveScale() / UIParent:GetEffectiveScale() < Breakdown.WIDTH + inset then
        frame:SetPoint("TOPLEFT", bar, "TOPRIGHT", inset, 0)
    else
        frame:SetPoint("TOPRIGHT", bar, "TOPLEFT", -inset, 0)
    end
end

-- Remembers the last layout. If nothing structural changed, a refresh only
-- updates numbers, names and colors.
local laid = { icons = {} }
local function sameLayout(key, spells, count)
    if laid.key ~= key then return false end
    for i = 1, count do
        if laid.icons[i] ~= (spells[i].icon ~= nil) then return false end
    end
    return true
end

local function hintText()
    local a = DUI.Win.Parts.Hex({ Style.Accent() })
    local t = DUI.Win.Parts.Hex(Style.INK.TEXT)
    return string.format(L["%sClick|r%s: details  ·  |r%sShift-click|r%s: report|r"], a, t, a, t)
end

function Breakdown.Show(bar)
    if not frame then build() end
    owner = bar
    laid.key = nil
    place(bar)
    Breakdown.Refresh()
end

-- Total of a list, or nil if any amount is secret.
local function plainTotal(list)
    local total = 0
    for i = 1, list and #list or 0 do
        local a = list[i].amount
        if type(a) ~= "number" or isSecret(a) then return nil end
        total = total + a
    end
    return total > 0 and total or nil
end

-- Each spell's bar gets its own color, so the rows tell apart at a glance.
-- A spell's color comes from its name, so it keeps the same one fight to
-- fight; when a spell above already has that color it takes the next free
-- one, so no two rows in the list ever match. There are as many colors as
-- rows (Breakdown.ROWS).
Breakdown.SPELL_COLORS = {
    { 0.90, 0.70, 0.45 },   -- tan
    { 0.38, 0.66, 0.95 },   -- sky
    { 0.95, 0.42, 0.36 },   -- coral
    { 0.40, 0.82, 0.66 },   -- teal
    { 0.68, 0.56, 0.95 },   -- violet
    { 1.00, 0.80, 0.32 },   -- amber
    { 0.92, 0.48, 0.66 },   -- rose
    { 0.62, 0.82, 0.40 },   -- green
}
DUI.Palette.Roles("info.spell", Breakdown.SPELL_COLORS)   -- a theme can replace them (Palette.lua)

local function nameSpot(name, n)
    if type(name) ~= "string" or isSecret(name) then return nil end
    local h = 5381
    for i = 1, #name do h = (h * 33 + name:byte(i)) % 16777216 end
    return h % n + 1
end

-- The color index of each of the first count spells. Clashes are settled in
-- name order, not by amount, so the same spells keep the same colors when
-- they swap places; a secret name (no color of its own) goes last.
local order = {}
local function byName(a, b)
    local na, nb = order[a], order[b]
    if na and nb then return na < nb end
    if na or nb then return na ~= nil end
    return a < b
end
function Breakdown.SpellColors(spells, count, out)
    out = out or {}
    local n = #Breakdown.SPELL_COLORS
    local used, idx = {}, {}
    for i = 1, count do
        local name = spells[i].name
        order[i] = (type(name) == "string" and not isSecret(name)) and name or nil
        idx[i] = i
    end
    table.sort(idx, byName)
    for _, i in ipairs(idx) do
        local at = nameSpot(order[i], n) or i
        for _ = 1, n do
            if not used[at] then break end
            at = at % n + 1
        end
        used[at] = true
        out[i] = at
    end
    for i = 1, count do order[i] = nil end
    return out
end

-- A spell's bar in its color, as a gradient when the meter's bars are
-- gradients, else flat.
local function paintSpell(bar, rgb, meter)
    local cfg = meter.Config and meter.Config() or {}
    if cfg.gradient == true and DUI.Gradients then
        DUI.Gradients.PaintFrom(bar, rgb)
    else
        Style.SetBarColor(bar, Style.Soften(rgb[1], rgb[2], rgb[3]))
    end
end

local function fillRow(row, s, top, total, paint, i)
    row.bar:SetMinMaxValues(0, top)
    row.bar:SetValue(s.amount)
    paint(row.bar, i)
    row.name:SetText(s.name)
    local amount = ns.Meter.Short(s.amount)
    if total and not isSecret(s.amount) then
        row.amount:SetText(string.format("%s  %d%%", amount, math.floor(s.amount / total * 100 + 0.5)))
    else
        row.amount:SetText(amount)
    end
end

function Breakdown.Refresh()
    if not (frame and owner) then return end
    local src = owner.src
    if not (owner:IsShown() and src) then return Breakdown.Hide() end
    local meter = owner.meter or ns.Meter
    local spells, reason = Breakdown.Spells(src, meter)
    if not spells and not reason then return Breakdown.Hide() end
    local targets
    if spells and DEALT[meter.Mode().key] then targets = Breakdown.Targets(src, meter) end
    local T = Pixel.Px(frame, Style.BorderPx(frame))
    local pad = Breakdown.PAD
    local scale = meter.TextScale()
    local rowH = math.floor(Breakdown.ROW * scale + 0.5)
    local count = spells and math.min(#spells, Breakdown.ROWS) or 0
    local tcount = targets and math.min(#targets, Breakdown.TARGETS) or 0
    local key = table.concat({ T, scale, count, tcount, reason or "" }, ":")
    local layout = not sameLayout(key, spells, count)
    local line = math.floor(Style.SIZE.small * scale + 4)
    local tiny = math.floor(Style.SIZE.tiny * scale + 4)
    local y = T + pad + line + tiny + 4
    if layout then
        laid.key = key
        for _, fs in ipairs({ Breakdown.name, Breakdown.total }) do Style.SetTextSize(fs, Style.SIZE.small * scale) end
        for _, fs in ipairs({ Breakdown.sub, Breakdown.targetsHead, Breakdown.hint }) do Style.SetTextSize(fs, Style.SIZE.tiny * scale) end
        Breakdown.total:ClearAllPoints()
        Breakdown.total:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(T + pad), -(T + pad))
        Breakdown.name:ClearAllPoints()
        Breakdown.name:SetPoint("TOPLEFT", frame, "TOPLEFT", T + pad, -(T + pad))
        Breakdown.name:SetPoint("RIGHT", Breakdown.total, "LEFT", -6, 0)
        Breakdown.sub:ClearAllPoints()
        Breakdown.sub:SetPoint("TOPLEFT", frame, "TOPLEFT", T + pad, -(T + pad + line))
        Breakdown.sub:SetPoint("RIGHT", frame, "RIGHT", -(T + pad), 0)
    end
    -- Colors are read every draw so style changes show up.
    local r, g, b = Style.ClassTextColor(src.classFilename)
    Breakdown.name:SetTextColor(r, g, b)
    Breakdown.name:SetText(owner.name:GetText())
    local st = src.totalAmount
    if type(st) == "nil" then st = 0 end
    Breakdown.total:SetText(ns.Meter.Short(st))
    Style.InkText(Breakdown.total, "pop")
    Breakdown.sub:SetText(string.format(L["%s · %s"], DUI.Style.Upper(L[meter.Mode().name]), (meter.FightTitle())))
    Style.InkText(Breakdown.sub, "LABEL")
    local paint = function(bar) meter.Paint(bar, src) end
    local spot = Breakdown.SpellColors(spells, count, laid.colors)
    laid.colors = spot
    local paintRow = function(bar, i) paintSpell(bar, Breakdown.SPELL_COLORS[spot[i]], meter) end
    local top = 1
    if count > 0 then top = spells[1].amount end   -- not `and/or`, the amount may be secret
    local total = plainTotal(spells)
    -- Death recaps show amounts but no shares, since heals and hits don't sum.
    if count > 0 and spells[1].death then
        total = nil
        for i = 2, count do
            local a = spells[i].amount
            if type(a) == "number" and a > top then top = a end
        end
    end
    local function lay(row, at)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame, "TOPLEFT", T + pad, -at)
        row:SetPoint("RIGHT", frame, "RIGHT", -(T + pad), 0)
        row:SetHeight(rowH)
        Style.SetTextSize(row.name, Style.SIZE.tiny * scale)
        Style.SetTextSize(row.amount, Style.SIZE.tiny * scale)
        ns.Rows.Track(row, 0.5)
        ns.Rows.Layout(row, row.layoutCfg)
    end
    for i = 1, math.max(count, #rows) do
        local row = rows[i] or (i <= count and newRow(rows, i, Breakdown.ROW_CFG))
        if row then
            local s = i <= count and spells[i]
            if layout then
                row:SetShown(s and true or false)
                if s then
                    lay(row, y + (i - 1) * (rowH + 2))
                    laid.icons[i] = s.icon ~= nil
                end
            end
            if s then
                row.icon:SetShown(s.icon ~= nil)
                if s.icon then
                    row.icon:SetTexture(s.icon)
                    Style.CropIcon(row.icon)
                end
                fillRow(row, s, top, total, paintRow, i)
            end
        end
    end
    if reason then
        -- Nothing to list, so show the reason in the first row.
        local row = rows[1] or newRow(rows, 1, Breakdown.TARGET_CFG)
        if layout then
            row:Show()
            lay(row, y)
            row.icon:Hide()
        end
        row.bar:SetMinMaxValues(0, 1)
        row.bar:SetValue(0)
        row.name:SetText(reason)
        row.amount:SetText("")
    end
    local bottom = y + (reason and 1 or count) * (rowH + 2)
    -- Targets (damage done, out of combat only).
    Breakdown.targetsHead:SetShown(tcount > 0)
    if tcount > 0 then
        if layout then
            Breakdown.targetsHead:ClearAllPoints()
            Breakdown.targetsHead:SetPoint("TOPLEFT", frame, "TOPLEFT", T + pad, -(bottom + 4))
        end
        Breakdown.targetsHead:SetText(DUI.Style.Upper(L["Targets"]))
        Style.InkText(Breakdown.targetsHead, "pop")
        bottom = bottom + tiny + 6
    end
    local ttop = 1
    if tcount > 0 then ttop = targets[1].amount end
    local ttotal = plainTotal(targets)
    for i = 1, math.max(tcount, #targetRows) do
        local row = targetRows[i] or (i <= tcount and newRow(targetRows, i, Breakdown.TARGET_CFG))
        if row then
            local t = i <= tcount and targets[i]
            if layout then
                row:SetShown(t and true or false)
                if t then lay(row, bottom + (i - 1) * (rowH + 2)) end
            end
            if t then fillRow(row, t, ttop, ttotal, paint) end
        end
    end
    bottom = bottom + tcount * (rowH + 2)
    if layout then
        Breakdown.hint:ClearAllPoints()
        Breakdown.hint:SetPoint("TOPLEFT", frame, "TOPLEFT", T + pad, -(bottom + 2))
    end
    Breakdown.hint:SetText(hintText())
    Breakdown.hint:Show()
    if layout then
        frame:SetSize(Breakdown.WIDTH, bottom + 2 + tiny + pad + T)
        Style.LayoutShell(Style.GetShell(frame))
        -- Fades in. Moving between rows keeps it up, and a fade-out in
        -- progress reverses from its current alpha.
        DUI.Motion.AlphaTo(frame, 1, DUI.Motion.FAST)
    end
end

-- Fades out and hides when the mouse leaves the meter.
function Breakdown.Hide()
    owner = nil
    laid.key = nil
    if frame then DUI.Motion.AlphaTo(frame, 0, DUI.Motion.FAST, true) end
end

function Breakdown.Frame() return frame end
