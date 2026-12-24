-- Retail's skyriding charges as one more resource row. Midnight dropped the
-- game's own vigor bar: Surge Forward and Skyward Ascent share a pool of spell
-- charges, shown only as a number on the action button. Resources.lua draws
-- the row; this file says what it is and tells it when the charges change.
-- Nothing here runs on WoW: Forever.

local _, ns = ...
local DUI = DaylightUI

local Sky = {}
ns.Skyriding = Sky

local K = DaylightUI.ResourceKinds
if not (DUI.IS_RETAIL and K) then return end

local Style = DUI.Style
local isSecret = DUI.IsSecret
local plain = K.Plain

Sky.SPELL = 372608       -- Surge Forward; Skyward Ascent spends the same pool
Sky.MAX = 6              -- until the game says how many you have
Sky.WIDTH, Sky.HEIGHT = 214, 12
Sky.HOME_Y = -230        -- low in the middle of the screen, where the game's bar sat
Sky.CHARGE_EVENTS = { "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_COOLDOWN" }

-- The pool as the game gives it, or nil for a character who can't skyride
-- yet. In a fight the table's numbers are secret.
local function pool()
    local S = C_Spell
    if type(S) ~= "table" then return nil end
    local info = plain(S.GetSpellCharges, Sky.SPELL)
    if type(info) ~= "table" then return nil end
    return info
end

-- Whether you are on a skyriding mount, on the ground or in the air. A read
-- that comes back secret keeps the last answer.
function Sky.Mounted()
    local P = C_PlayerInfo
    if type(P) ~= "table" or type(P.GetGlidingInfo) ~= "function" then return false end
    local gliding, can = P.GetGlidingInfo()
    if isSecret(gliding) or isSecret(can) then return Sky.mounted == true end
    Sky.mounted = gliding == true or can == true
    return Sky.mounted
end

-- The Daylight sweep along the whole row: blue at the first charge, orange at
-- the last.
local function sweepStops()
    local s, out = Style.SWEEP, { count = #Style.SWEEP }
    for i = 1, Style.CUSTOM_STOPS_MAX do
        local c = s[math.min(i, #s)]
        out["c" .. i] = { c[1], c[2], c[3] }
    end
    return out
end

Sky.KIND = {
    id = "skyriding", label = "Skyriding Charges", shape = "pips", everyone = true, classes = {},
    max = Sky.MAX, refill = true,
    color = { 0.35, 0.70, 1.00 }, pair = { { 0.12, 0.56, 1.00 }, { 0.90, 0.35, 0.45 } },
    home = { "CENTER", nil, "CENTER", 0, Sky.HOME_Y },
    -- A piece of its own by default: it has no frame to ride on, and the
    -- player frame's fade at full health must not take it away mid-flight.
    defaults = { anchor = "free", stretch = false, width = Sky.WIDTH, height = Sky.HEIGHT, ownFade = true,
                 colorMode = "customGradient", customGradient = sweepStops() },
    shows = function() return Sky.Mounted() and pool() ~= nil end,
    -- The count, secret in a fight: it goes whole into the pips.
    count = function()
        local info = pool()
        return info and info.currentCharges or 0
    end,
    maxOf = function()
        local info = pool()
        local max = info and info.maxCharges
        if isSecret(max) or type(max) ~= "number" then return nil end
        return max
    end,
    -- The charge on its way back: the game's own duration object, which the
    -- pip's bar runs by itself.
    refillOf = function()
        local S = C_Spell
        if type(S) ~= "table" then return nil end
        return plain(S.GetSpellChargeDuration, Sky.SPELL)
    end,
}

do
    local kind = Sky.KIND
    K.LIST[#K.LIST + 1] = kind
    kind.order = #K.LIST
    kind.pips = true
    K.BY_ID[kind.id] = kind
end

local function row()
    local Res = ns.Resources
    return Res and Res.rows and Res.rows[Sky.KIND.id], Res
end

-- Charge events are heard only while the row shows.
local function listen(on)
    local ev = Sky.events
    if Sky.listening == on then return end
    Sky.listening = on
    for _, e in ipairs(Sky.CHARGE_EVENTS) do
        if on then DUI.SafeCall(ev.RegisterEvent, ev, e) else ev:UnregisterEvent(e) end
    end
end

-- On or off the mount, or a loading screen: show or hide the row.
function Sky.Refresh()
    local r, Res = row()
    if not r then return end
    local shown = Res.Reshow(r) == true
    listen(shown)
    if not shown then return end
    if K.Max(r.kind, r) ~= r.max then Res.Relayout() else Res.Update(r, true) end
end

local function onEvent(_, event)
    if event ~= "SPELL_UPDATE_CHARGES" and event ~= "SPELL_UPDATE_COOLDOWN" then return Sky.Refresh() end
    local r, Res = row()
    if not (r and r.shown) then return listen(false) end
    -- More or fewer charges than the row has pips: lay it out again.
    if K.Max(r.kind, r) ~= r.max then Res.Relayout() else Res.Update(r) end
end

Sky.events = CreateFrame("Frame")
Sky.events:SetScript("OnEvent", onEvent)
for _, e in ipairs({ "PLAYER_CAN_GLIDE_CHANGED", "PLAYER_IS_GLIDING_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    DUI.SafeCall(Sky.events.RegisterEvent, Sky.events, e)
end
