-- Retail's skyriding, the way the client answers for it since Midnight: no
-- vigor widget, Surge Forward (372608) and Skyward Ascent (372610) share one
-- pool of spell charges. Call SW.Install() inside stub.Load's `before`.
--   SW.state = { charges, max, start, duration, known, mounted, flying, speed }
-- Each call is secret when the game's docs say so (stub.WrapSecrets):
-- GetSpellCharges in a fight or under restrictions, the rest never.
local stub = require("stub")

local SW = {}
SW.SURGE, SW.ASCENT = 372608, 372610
SW.state = {}

local function ours(id) return id == SW.SURGE or id == SW.ASCENT end

function SW.Install(set)
    local s = { charges = 6, max = 6, start = 0, duration = 10, known = true, mounted = false, flying = false, speed = 0 }
    for k, v in pairs(set or {}) do s[k] = v end
    SW.state = s
    local S, PI = _G.C_Spell, _G.C_PlayerInfo
    local had = { S.GetSpellCharges, S.GetSpellChargeDuration, PI.GetGlidingInfo }
    S.GetSpellCharges = function(id)
        if not (ours(id) and s.known) then
            if had[1] then return had[1](id) end
            return
        end
        local refilling = s.charges < s.max
        return { currentCharges = s.charges, maxCharges = s.max, cooldownStartTime = refilling and s.start or 0,
                 cooldownDuration = refilling and s.duration or 0, chargeModRate = 1 }
    end
    -- A duration object the client made: always there for a known spell, an
    -- empty span while nothing is coming back.
    S.GetSpellChargeDuration = function(id)
        if not (ours(id) and s.known) then
            if had[2] then return had[2](id) end
            return
        end
        local d = C_DurationUtil.CreateDuration()
        if s.charges < s.max then d:SetTimeFromStart(s.start, s.duration) end
        d.fromGame = true
        return d
    end
    PI.GetGlidingInfo = function() return s.mounted and s.flying, s.mounted, s.flying and s.speed or 0 end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        stub.UnwrapSecrets()
        S.GetSpellCharges, S.GetSpellChargeDuration, PI.GetGlidingInfo = had[1], had[2], had[3]
    end
    stub.WrapSecrets()
end

-- On or off a skyriding mount, in the client's order: can-glide first, then
-- is-gliding when you are in the air.
function SW.Mount(on, flying)
    local s = SW.state
    local wasFlying = s.mounted and s.flying
    s.mounted, s.flying = on == true, on == true and flying == true
    stub.FireEvent("PLAYER_MOUNT_DISPLAY_CHANGED")
    stub.FireEvent("PLAYER_CAN_GLIDE_CHANGED", s.mounted)
    if wasFlying ~= s.flying then stub.FireEvent("PLAYER_IS_GLIDING_CHANGED", s.flying) end
    stub.RunTimers()
end

-- Sets the pool and tells the frames, as the client does. A pool below its
-- max is coming back from now.
function SW.SetCharges(n, max)
    local s = SW.state
    s.charges, s.max = n, max or s.max
    s.start = GetTime()
    stub.FireEvent("SPELL_UPDATE_CHARGES")
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.RunTimers()
end

return SW
