-- A retail character for the fake game (stub.Load({ game = "retail" })): its class
-- and specs the way retail's C_SpecializationInfo answers. Use inside stub.Load's
-- `before`:
--   RW.Player({ class = "PALADIN", spec = 3 })
-- RW.SetSpec(n) swaps spec the way the client does, with its events.
local stub = require("stub")

local RW = {}

-- Class id and specs (id, name), from the game's ChrSpecialization data.
RW.CLASSES = {
    WARRIOR = { id = 1, specs = { { 71, "Arms" }, { 72, "Fury" }, { 73, "Protection" } } },
    PALADIN = { id = 2, specs = { { 65, "Holy" }, { 66, "Protection" }, { 70, "Retribution" } } },
    ROGUE = { id = 4, specs = { { 259, "Assassination" }, { 260, "Outlaw" }, { 261, "Subtlety" } } },
    DEATHKNIGHT = { id = 6, specs = { { 250, "Blood" }, { 251, "Frost" }, { 252, "Unholy" } } },
    HUNTER = { id = 3, specs = { { 253, "Beast Mastery" }, { 254, "Marksmanship" }, { 255, "Survival" } } },
    PRIEST = { id = 5, specs = { { 256, "Discipline" }, { 257, "Holy" }, { 258, "Shadow" } } },
    SHAMAN = { id = 7, specs = { { 262, "Elemental" }, { 263, "Enhancement" }, { 264, "Restoration" } } },
    MAGE = { id = 8, specs = { { 62, "Arcane" }, { 63, "Fire" }, { 64, "Frost" } } },
    WARLOCK = { id = 9, specs = { { 265, "Affliction" }, { 266, "Demonology" }, { 267, "Destruction" } } },
    MONK = { id = 10, specs = { { 268, "Brewmaster" }, { 270, "Mistweaver" }, { 269, "Windwalker" } } },
    DRUID = { id = 11, specs = { { 102, "Balance" }, { 103, "Feral" }, { 104, "Guardian" }, { 105, "Restoration" } } },
    DEMONHUNTER = { id = 12, specs = { { 577, "Havoc" }, { 581, "Vengeance" }, { 1480, "Devourer" } } },
    EVOKER = { id = 13, specs = { { 1467, "Devastation" }, { 1468, "Preservation" }, { 1473, "Augmentation" } } },
}

-- Each spec's icon (file id), from the same data.
RW.SPEC_ICONS = { [62] = 135932, [63] = 135810, [64] = 135846, [65] = 135920, [66] = 236264, [70] = 135873, [71] = 132355,
    [72] = 132347, [73] = 132341, [102] = 136096, [103] = 132115, [104] = 132276, [105] = 136041, [250] = 135770,
    [251] = 135773, [252] = 135775, [253] = 461112, [254] = 236179, [255] = 461113, [256] = 135940, [257] = 237542,
    [258] = 136207, [259] = 236270, [260] = 236286, [261] = 132320, [262] = 136048, [263] = 237581, [264] = 136052,
    [265] = 136145, [266] = 136172, [267] = 136186, [268] = 608951, [269] = 608953, [270] = 608952, [577] = 1247264,
    [581] = 1247265, [1467] = 4511811, [1468] = 4511812, [1473] = 5198700, [1480] = 7455385 }

-- Retail's class colors the classic list lacks.
RW.CLASS_COLORS = { DEATHKNIGHT = { 0.77, 0.12, 0.23 }, MONK = { 0, 1, 0.6 }, DEMONHUNTER = { 0.64, 0.19, 0.79 }, EVOKER = { 0.2, 0.58, 0.5 } }

function RW.Player(opts)
    opts = opts or {}
    local class = opts.class or "PALADIN"
    local info = assert(RW.CLASSES[class], "retailworld: add " .. tostring(class) .. " to RW.CLASSES")
    RW.class, RW.info, RW.spec = class, info, opts.spec or 1
    stub.units.player = stub.units.player or {}
    local p = stub.units.player
    p.name, p.class, p.isPlayer, p.friend = opts.name or p.name or "Tester", class, true, true
    if opts.realm then stub.playerRealm = opts.realm end
    for token, c in pairs(RW.CLASS_COLORS) do RAID_CLASS_COLORS[token] = { r = c[1], g = c[2], b = c[3] } end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        _G.C_SpecializationInfo, _G.GetSpecializationInfoForClassID = nil, nil
        for token in pairs(RW.CLASS_COLORS) do RAID_CLASS_COLORS[token] = nil end
    end
    _G.UnitSex = _G.UnitSex or function() return 2 end
    -- Retail has one talent group; the spec is an index into the class's specs.
    _G.GetNumSpecGroups = function() return 1 end
    _G.C_SpecializationInfo = {
        GetActiveSpecGroup = function() return 1 end,
        GetSpecialization = function() return RW.spec end,
        GetNumSpecializationsForClassID = function(classID)
            for _, c in pairs(RW.CLASSES) do if c.id == classID then return #c.specs end end
            return 0
        end,
        GetSpecializationInfo = function(index)
            local s = info.specs[index]
            if s then return s[1], s[2] end
        end,
    }
    _G.GetSpecializationInfoForClassID = function(classID, index)
        for _, c in pairs(RW.CLASSES) do
            local s = c.id == classID and c.specs[index]
            if s then return s[1], s[2], "", RW.SPEC_ICONS[s[1]] end
        end
    end
end

-- The client's order when a spec changes (SpecializationFrame, live): the unit
-- event, then the player-only one.
function RW.SetSpec(n)
    RW.spec = n
    stub.FireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    stub.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
end

-- Retail's class resources, the way the client answers for them. Call inside
-- stub.Load's `before`, after RW.Player. The player's record holds them:
--   powers[type], maxPowers[type], powerMods[type] (Destruction's tenths),
--   partial[type] (0-999 toward the next point), regen[type] (points a second),
--   charged (a list of point indexes), runes[i] = { start, duration, ready },
--   stagger, vehicle. Auras come from stub.SetAuras("player", "HELPFUL", ...).
-- Each is secret when the game's docs say so (stub.WrapSecrets).
RW.POWER = { Mana = 0, Energy = 3, ComboPoints = 4, Runes = 5, SoulShards = 7, LunarPower = 8, HolyPower = 9,
             Maelstrom = 11, Chi = 12, Insanity = 13, ArcaneCharges = 16, Essence = 19 }
function RW.Resources(set)
    local p = stub.units.player
    p.powers, p.maxPowers, p.powerMods = p.powers or {}, p.maxPowers or {}, p.powerMods or {}
    p.partial, p.regen = p.partial or {}, p.regen or {}
    for k, v in pairs(set or {}) do p[k] = v end
    local me = function() return stub.units.player or {} end
    local made = {
        UnitPartialPower = function(u, kind) local x = me(); return u == "player" and x.partial and x.partial[kind] or 0 end,
        UnitPowerDisplayMod = function(kind) local x = me(); return x.powerMods and x.powerMods[kind] or 1 end,
        GetPowerRegenForPowerType = function(kind) local x = me(); return x.regen and x.regen[kind] or 0 end,
        GetUnitChargedPowerPoints = function(u) if u == "player" then return me().charged end end,
        -- Nothing at all for a slot the class doesn't have, like the client.
        GetRuneCooldown = function(i)
            local r = me().runes and me().runes[i]
            if not r then return end
            return r.start or 0, r.duration or 10, r.ready ~= false
        end,
        UnitStagger = function(u) if u == "player" then return me().stagger or 0 end end,
        UnitHasVehicleUI = function(u) return u == "player" and me().vehicle == true end,
        UnitPowerPercent = function(u, kind, _, curve)
            stub.lastPowerCurve = curve
            return me().powerPct or 0.5
        end,
        GetCollapsingStarCost = function() return me().starCost or 30 end,
    }
    local had = {}
    for name, fn in pairs(made) do had[name] = rawget(_G, name); _G[name] = fn end
    local A, S = _G.C_UnitAuras, _G.C_Spell
    local hadAura, hadMax = A.GetPlayerAuraBySpellID, S and S.GetSpellMaxCumulativeAuraApplications
    -- Quietly nothing while auras are secret, like the client (RequiresNonSecretAura).
    A.GetPlayerAuraBySpellID = function(spellID)
        if stub.AurasRestricted() then return nil end
        local list = stub.auras.player and stub.auras.player.HELPFUL
        for _, a in ipairs(list or {}) do
            if a.spellId == spellID then
                local out = {}
                for k, v in pairs(a) do out[k] = v end
                return out
            end
        end
    end
    if S then S.GetSpellMaxCumulativeAuraApplications = function() return me().maxStacks or 35 end end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        stub.UnwrapSecrets()
        for name in pairs(made) do _G[name] = had[name] end
        A.GetPlayerAuraBySpellID = hadAura
        if S then S.GetSpellMaxCumulativeAuraApplications = hadMax end
    end
    stub.WrapSecrets()
end

-- Sets one power and tells the frames, as the client does.
function RW.SetPower(kind, token, value)
    stub.units.player.powers[kind] = value
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", token)
end

return RW
