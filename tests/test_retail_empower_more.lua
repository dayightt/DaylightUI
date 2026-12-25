-- Retail's empowered casts (hold the key to charge, let go to cast) beside the cast
-- bars: on a nameplate and on the cursor ring. test_retail_empower.lua has the cast bars.
local stub = require("stub")
local RW = require("retailworld")

local FIRE_BREATH = 357208
local charge   -- { unit, held, plain, empowered } or nil

local function span(from, to, secret)
    local d = C_DurationUtil.CreateDuration()
    if secret then from, to = stub.Secret(from), stub.Secret(to) end
    d:SetTimeSpan(from, to)
    return d
end

-- The client's answers: an empowered cast is a channel whose own length has the hold in it.
local function api()
    local saved = {}
    local fakes = {
        UnitChannelInfo = function(u)
            if not charge or charge.unit ~= u then return end
            return "Fire Breath", "Fire Breath", 1, 0, 3000, false, false, FIRE_BREATH, charge.empowered, 3, 7
        end,
        UnitChannelDuration = function(u) if charge and charge.unit == u then return charge.plain end end,
        UnitEmpoweredChannelDuration = function(u, hold)
            if charge and charge.unit == u and charge.empowered then return hold and charge.held or charge.plain end
        end,
    }
    for name, fn in pairs(fakes) do saved[name] = rawget(_G, name); _G[name] = fn end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for name in pairs(fakes) do _G[name] = saved[name] end
        charge = nil
    end
end

local function begin(unit, empowered, secret)
    local now = GetTime()
    charge = { unit = unit, empowered = empowered, plain = span(now, now + 3, secret), held = span(now, now + 4, secret) }
    return charge
end

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

T.test("empower: a nameplate's bar fills to the end of the hold, a channel's still drains", function()
    local np
    stub.Load({ game = "retail", nameplates = true, before = function()
        RW.Player({ class = "EVOKER" })
        api()
        _G.C_NamePlate = { GetNamePlateForUnit = function(u) return u == "nameplate1" and np or nil end }
        stub.units.nameplate1 = { name = "Foe", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 }
        _G.UnitCanAttack = function(_, u) return u == "nameplate1" end
        np = CreateFrame("Frame", "NamePlate1", UIParent)
        np.UnitFrame = CreateFrame("Button", nil, np)
        np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    end })
    stub.RunTimers()
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local p = stub.nameplates.Manager.Get and stub.nameplates.Manager.Get("nameplate1")
    if not p then stub.nameplates.Manager.Each(function(x) if x.unit == "nameplate1" then p = x end end) end
    T.truthy(p, "there's a plate")
    local dir = Enum.StatusBarTimerDirection
    for _, secret in ipairs({ false, true }) do
        local c = begin("nameplate1", true, secret)
        stub.FireEvent("UNIT_SPELLCAST_EMPOWER_START", "nameplate1", "Cast-1", FIRE_BREATH, 7)
        T.truthy(p.cast:IsShown())
        T.eq(p.cast.duration, c.held, "with the hold")
        T.falsy(p.cast.channel)
        T.eq(p.cast.bar.__timer[3], dir.ElapsedTime, "it fills")
    end
    local c = begin("nameplate1", false)
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "nameplate1", "Cast-2", FIRE_BREATH, 8)
    T.eq(p.cast.duration, c.plain)
    T.eq(p.cast.bar.__timer[3], dir.RemainingTime, "a channel drains")
    clean()
end)

T.test("empower: the cursor ring runs with your charge and ends with it", function()
    local DUI = stub.Load({ game = "retail", qol = true, before = function() RW.Player({ class = "EVOKER" }); api() end })
    DUI:Set("QoL", "cursorRing", true)
    stub.RunTimers()
    local ring
    local Ring = stub.qol.CursorRing
    ring = Ring.frame or (Ring.Frame and Ring.Frame()) or _G.DaylightUICursorRing
    T.truthy(ring, "the ring's frame")
    local got, cleared
    ring.cast.SetCooldownFromDurationObject = function(_, d) got = d end
    ring.cast.Clear = function() cleared = true end
    local c = begin("player", true)
    stub.FireEvent("UNIT_SPELLCAST_EMPOWER_START", "player", "Cast-1", FIRE_BREATH, 7)
    T.eq(got, c.held, "to the end of the hold")
    cleared, charge = nil, nil
    stub.FireEvent("UNIT_SPELLCAST_EMPOWER_STOP", "player", "Cast-1", FIRE_BREATH, true, nil, 7)
    T.truthy(cleared, "gone as you let go")
    clean()
end)
