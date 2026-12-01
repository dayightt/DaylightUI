-- What each druid form's power will be the moment you shift into it, from
-- WoW: Forever's Furor (the client's tooltip, build 1.60.1). At rank r:
-- a 20r% chance of 10 Rage on entering Bear or Dire Bear Form; entering Cat
-- Form restores 20r% of the Energy held when Cat Form was last left, plus 2r
-- Energy a second spent outside Bear, Cat and Dire Bear Form, up to 20r in all.
-- Bear Form keeps the stored Energy but stops the clock.
-- The model follows Formwise (MIT), which worked these rules out against the
-- game. Pure functions: DruidBars.lua feeds them the client's state.

local _, ns = ...
local DUI = DaylightUI

local Model = {}
ns.FormModel = Model

Model.FUROR_MAX_RANK = 5
Model.FUROR_RAGE = 10

local isSecret = DUI.IsSecret

-- Whole Energy, forgiving float drift in the clock (2.9999 seconds is 3).
local function whole(v)
    return math.floor(v + 1e-6)
end

-- Form kinds: "cat", "bear" or "caster" (any form whose power is mana).
-- base: the Energy held on leaving Cat Form (a secret when that was in a
-- fight); accrued: seconds banked outside Cat Form; since: when the clock last
-- started, nil while it is stopped (in Cat or Bear Form).
function Model.NewEnergyState()
    return { base = 0, accrued = 0, since = nil }
end

function Model.SecondsOutside(state, now)
    return state.accrued + (state.since and math.max(0, now - state.since) or 0)
end

-- from is nil at login. energy is the Energy just before the shift, read only
-- when leaving Cat Form.
function Model.Transition(state, from, to, now, energy)
    if from == to then return end
    if from == "cat" then
        state.base, state.accrued = energy, 0
    end
    if to == "caster" then
        state.since = state.since or now
    else
        state.accrued = Model.SecondsOutside(state, now)
        state.since = nil
    end
end

-- The Energy Cat Form would start with:
--   value     the prediction, nil while it depends on a secret base
--   gain, cap the part from time, and the most Furor gives back
--   base, fraction  the stored Energy and the share of it restored, for
--                   drawing a secret base without math
-- into (optional): a table to fill and return instead of a new one, for a
-- caller asking ten times a second.
function Model.PredictEnergy(state, rank, now, maxEnergy, into)
    local p = into or {}
    if rank <= 0 then
        p.value, p.gain, p.cap, p.base, p.fraction = 0, 0, 0, 0, 0
        return p
    end
    local fraction = rank / Model.FUROR_MAX_RANK
    local cap = math.min(20 * rank, maxEnergy)
    local gain = math.min(cap, 2 * rank * Model.SecondsOutside(state, now))
    p.gain, p.cap, p.base, p.fraction, p.value = gain, cap, state.base, fraction, nil
    if gain >= cap then
        p.value = whole(cap)
    elseif not isSecret(state.base) then
        p.value = whole(math.min(cap, fraction * state.base + gain))
    end
    return p
end

-- For a secret base: the least whole stored Energy that makes Cat Form start
-- with value or more, nil past Furor's cap. The bars test the secret against it
-- with a StatusBar, never in Lua.
function Model.LeastBase(p, value)
    if value > p.cap then return nil end
    return math.max(0, math.ceil((value - p.gain - 1e-6) / p.fraction))
end

-- The Rage Bear Form would start with: sure, and the most it may be (Furor's
-- chance below rank 5).
function Model.PredictRage(rank, maxRage, into)
    local chance = math.max(0, math.min(rank, Model.FUROR_MAX_RANK)) * 20
    local sure = chance >= 100 and Model.FUROR_RAGE or 0
    local possible = chance > 0 and Model.FUROR_RAGE or 0
    local p = into or {}
    p.guaranteed, p.possible, p.chance = math.min(sure, maxRage), math.min(possible, maxRage), chance
    return p
end

-- A copy saved variables can hold. A secret base can't be known later, so it
-- is kept as 0.
function Model.Snapshot(state, now)
    local base = state.base
    if isSecret(base) or type(base) ~= "number" then base = 0 end
    return { base = base, seconds = Model.SecondsOutside(state, now), accruing = state.since ~= nil }
end

-- Rebuilds a state after away seconds logged out or reloading. Time away only
-- counts if the clock was running (not in Cat or Bear Form).
function Model.Restore(snap, now, away)
    local state = Model.NewEnergyState()
    if type(snap) ~= "table" then return state end
    state.base = tonumber(snap.base) or 0
    state.accrued = (tonumber(snap.seconds) or 0) + (snap.accruing and math.max(0, tonumber(away) or 0) or 0)
    if snap.accruing then state.since = now end
    return state
end
