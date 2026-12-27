-- Time left on the reactive strikes: spells the game lets you cast for a few
-- seconds after something happens in a fight (Overpower after the target
-- dodges, Revenge after you block, dodge or parry, Riposte and Counterattack
-- after a parry, Mongoose Bite after you dodge). The game keeps that window as
-- a hidden buff that addons can't see (an aura container never showed it, seen
-- in game), so the countdown starts the moment the Cooldown Manager lights the
-- spell up, and starts over when the same thing happens again while it's lit.
-- An icon gets a line in the accent running out round its edge with the seconds
-- in the middle; a cooldown bar drains, with the seconds at its right end.

local _, ns = ...
local DUI = DaylightUI
local Style, Pixel = DUI.Style, DUI.Pixel
local secret = DUI.IsSecret

local CW = {}
ns.CdmWindow = CW

-- Overpower's window is 5 s on Forever. The game's data doesn't give the
-- others, so they take Classic's 5 s too.
CW.LENGTH = 5
CW.THICK = 0.08   -- the line's width as a share of the icon's short side
CW.TEXT = 0.42    -- the seconds' size as a share of the icon's short side

-- unit = whose UNIT_COMBAT starts it again; on = the actions that do.
local FAMILIES = {
    overpower = { ids = { 7384, 7887, 11584, 11585 }, unit = "target", on = { DODGE = true } },
    revenge = { ids = { 6572, 6574, 7379, 11600, 11601, 25288 }, unit = "player",
                on = { DODGE = true, PARRY = true, BLOCK = true }, blockedHit = true },
    riposte = { ids = { 14251 }, unit = "player", on = { PARRY = true } },
    counterattack = { ids = { 19306, 1242634, 20909, 20910 }, unit = "player", on = { PARRY = true } },
    mongoose = { ids = { 1495, 14269, 14270, 14271 }, unit = "player", on = { DODGE = true } },
}
-- These are WoW: Forever's strikes. Retail's spells with the same ids open no window.
if DaylightUI.IS_RETAIL then FAMILIES = {} end
local familyOf = {}
for key, fam in pairs(FAMILIES) do
    for _, id in ipairs(fam.ids) do familyOf[id] = key end
end
CW.FAMILIES = FAMILIES

function CW.FamilyOf(sid)
    if type(sid) ~= "number" or secret(sid) then return nil end
    return familyOf[sid]
end

local weak = { __mode = "k" }
local open = setmetatable({}, weak)    -- item -> { at, family, kind }
local spent = setmetatable({}, weak)   -- item -> true: its time ran out while the game still says yes
local parts = setmetatable({}, weak)   -- item -> what's drawn on it
-- family -> when its window opened or was last renewed. A stance swap makes the
-- game say "not usable" for a moment, which closes the count; lit again inside
-- the same window, it carries on from here rather than starting over.
local openedAt = {}

local driver = CreateFrame("Frame")
CW.driver = driver

local function shortSide(item)
    local w, h = item:GetWidth(), item:GetHeight()
    if type(w) ~= "number" or secret(w) or w <= 0 then w = 36 end
    if type(h) ~= "number" or secret(h) or h <= 0 then h = w end
    return math.min(w, h)
end

local function iconParts(item)
    local p = parts[item]
    if p and p.icon then return p end
    p = { icon = true }
    -- Sized by hand, not by its points: a frame just anchored has no size yet,
    -- and the line is measured the moment the spell lights.
    local f = CreateFrame("Frame", nil, item)
    f:SetPoint("CENTER", item, "CENTER", 0, 0)
    f:SetFrameLevel(item:GetFrameLevel() + 7)
    p.frame = f
    p.text = Style.Text(f, 14, "CENTER")
    p.text:SetPoint("CENTER", f, "CENTER", 0, 0)
    f:Hide()
    parts[item] = p
    return p
end

local function barParts(item)
    local p = parts[item]
    if p and p.bar then return p end
    p = { bar = true }
    local text = Style.Text(item.Bar, 12, "RIGHT")
    text:SetPoint("RIGHT", item.Bar, "RIGHT", -4, 0)
    Style.FullSize(item.Bar, text)
    text:SetAlpha(0)
    p.text = text
    parts[item] = p
    return p
end

-- A cooldown bar of Daylight UI's own (CdmBars) drains; anything else is an icon.
local function isBar(item, kind)
    return kind == "bar" and item.ownBar == "cooldown" and type(item.Bar) == "table"
end

local function lay(item, w)
    local p = w.bar and barParts(item) or iconParts(item)
    if w.bar then
        -- The bar's own time numbers, so the seconds match them.
        local fs = type(item.Timer) == "table" and item.Timer.GetCountdownFontString
            and item.Timer:GetCountdownFontString()
        local font, size, flags
        if type(fs) == "table" and fs.GetFont then font, size, flags = fs:GetFont() end
        if type(font) == "string" and type(size) == "number" and not secret(size) then
            p.text:SetFont(font, size, flags)
        end
        Style.InkText(p.text, "VALUE")
        DUI.Motion.Fade(p.text, 0, 1, DUI.Motion.FAST)
        return
    end
    local side = shortSide(item)
    local iw, ih = item:GetWidth(), item:GetHeight()
    if type(iw) ~= "number" or secret(iw) or iw <= 0 then iw = side end
    if type(ih) ~= "number" or secret(ih) or ih <= 0 then ih = side end
    p.frame:SetSize(iw, ih)
    local thick = math.max(Pixel.Px(item, 1), Pixel.Snap(item, side * CW.THICK))
    if p.thick ~= thick then
        -- A new size gets a new line; the old one is drawn away.
        if p.trace then p.trace.Draw(0) end
        p.thick = thick
        p.trace = DUI.Widgets.Trace(p.frame, 0, thick, "OVERLAY", true)
    end
    Style.SetTextSize(p.text, math.max(10, math.floor(side * CW.TEXT + 0.5)))
    Style.InkText(p.text, "VALUE")
    -- At once (a fight needs it now); this also stops a fade-out still playing.
    DUI.Motion.Fade(p.frame, 1, 1, DUI.Motion.FAST)
    p.frame:Show()
end

local function draw(item, w, now)
    local p = parts[item]
    if not p then return end
    local left = math.max(0, CW.LENGTH - (now - w.at))
    local share = left / CW.LENGTH
    local shown
    if w.bar then
        item.Bar:SetMinMaxValues(0, 1)
        item.Bar:SetValue(share)
        shown = string.format("%.1f", left)
    else
        p.trace.Draw(share)
        shown = tostring(math.ceil(left))
    end
    if p.shown ~= shown then p.shown = shown; p.text:SetText(shown) end
end

local function stopDriver()
    if next(open) == nil then driver:SetScript("OnUpdate", nil) end
end

local function close(item, now)
    local w = open[item]
    if not w then return end
    open[item] = nil
    local p = parts[item]
    if p then
        p.shown = nil
        if w.bar then
            p.text:SetAlpha(0)
            p.text:SetText("")
            -- Back to the bar's own fill (full while the spell is ready).
            if ns.CdmBars then DUI.SafeCall(ns.CdmBars.UpdateCooldown, item) end
        elseif now and DUI.Motion.On() then
            DUI.Motion.Fade(p.frame, 1, 0, DUI.Motion.FAST)
        else
            p.frame:Hide()
        end
    end
    stopDriver()
end

local function tick()
    local now = GetTime()
    for item, w in pairs(open) do
        if now - w.at >= CW.LENGTH then
            spent[item] = true
            close(item, now)
        else
            draw(item, w, now)
        end
    end
end

local function start(item, family, kind, now)
    local w = open[item]
    if not w then
        w = { family = family }
        open[item] = w
    end
    local at = openedAt[family]
    if not at or now - at >= CW.LENGTH then
        at = now
        openedAt[family] = at
    end
    w.at, w.bar = at, isBar(item, kind)
    spent[item] = nil
    lay(item, w)
    draw(item, w, now)
    driver:SetScript("OnUpdate", tick)
end

-- From the Cooldown Manager's effects on each refresh: on = the game (or the
-- dodge it heard) says the spell can be cast now and it's off cooldown.
function CW.Set(item, sid, on, kind)
    local family = on and CW.FamilyOf(sid) or nil
    if not family then
        spent[item] = nil
        close(item, true)
        return
    end
    if open[item] or spent[item] then return end
    start(item, family, kind, GetTime())
end

function CW.Clear(item)
    spent[item] = nil
    close(item, false)
end

-- What an item shows now, for tests and plugins: seconds left, or nil.
function CW.Left(item)
    local w = open[item]
    if not w then return nil end
    return math.max(0, CW.LENGTH - (GetTime() - w.at))
end

function CW.Parts(item) return parts[item] end

-- The same thing happening again while the spell is lit gives it its full time
-- back. The target's dodge counts only when it was your attack (DUI.Dodges):
-- in a group the target dodges everyone's.
local function matches(fam, unit, action, flag)
    if not fam or fam.unit ~= unit then return false end
    if fam.on[action] then return true end
    return fam.blockedHit == true and action == "WOUND" and not secret(flag) and flag == "BLOCK"
end

local function renewed(unit, action, flag, when)
    if secret(action) then return end
    local now = when or GetTime()
    for key, at in pairs(openedAt) do
        if now - at >= CW.LENGTH then
            openedAt[key] = nil
        elseif matches(FAMILIES[key], unit, action, flag) then
            openedAt[key] = now
        end
    end
    for item, w in pairs(open) do
        if matches(FAMILIES[w.family], unit, action, flag) then
            w.at = now
            draw(item, w, now)
        end
    end
    for item in pairs(spent) do
        local key = CW.FamilyOf(ns.CdmEffects.SpellOf(item))
        if matches(key and FAMILIES[key], unit, action, flag) then
            spent[item] = nil
            ns.CdmEffects.Refresh(item)
        end
    end
end

local function idle() return next(open) == nil and next(spent) == nil and next(openedAt) == nil end

local events = CreateFrame("Frame")
if not DaylightUI.IS_RETAIL then
    events:RegisterUnitEvent("UNIT_COMBAT", "player")
    -- Casting the strike uses its window up: the next one is new.
    events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    events:RegisterEvent("PLAYER_TARGET_CHANGED")
end
events:SetScript("OnEvent", function(_, event, unit, action, flag)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        local key = CW.FamilyOf(flag)
        if key then openedAt[key] = nil end
        return
    end
    if event == "PLAYER_TARGET_CHANGED" then
        -- A window opened by the old target's dodge isn't the new target's.
        for key, fam in pairs(FAMILIES) do
            if fam.unit == "target" then openedAt[key] = nil end
        end
        return
    end
    if idle() then return end
    renewed(unit, action, flag)
end)
-- at = when the point came: the game's 5 s start there, up to a second before
-- the dodge is reported. Kept even with nothing lit, so a count starting from
-- it on the next refresh starts from the point.
DUI.On("TargetDodgedYou", function(at)
    openedAt.overpower = at
    renewed("target", "DODGE", nil, at)
end)
