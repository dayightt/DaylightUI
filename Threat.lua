-- Threat for every module that shows it (unit frames, nameplates, the threat
-- meter): where you stand on a mob and whether you're the tank. Only plain
-- answers are read here. Against a boss the numbers can be secret (drawable,
-- never comparable), and then these return nothing and callers draw the
-- secret values directly.
--
-- UnitThreatSituation: 0 not tanking, below the tank. 1 not tanking, above the
-- tank (about to pull). 2 tanking but someone else is higher (losing it).
-- 3 tanking securely. UnitDetailedThreatSituation adds the scaled percent
-- (100 means it turns on you, which is 110% of the tank's threat in melee and
-- 130% at range), the raw percent of the tank's threat, and the threat value.

local _, DUI = ...

local Threat = {}
DUI.Threat = Threat

-- Scaled percent where you're close to pulling (orange) while still below the
-- tank, leaving room to stop before 100.
Threat.WARN_PCT = 80
-- The pull threshold as a share of the tank's threat when the game hasn't
-- given one (you have no threat yet). Uses melee's, the lower of the two.
Threat.PULL = 1.1

local isSecret = DUI.IsSecret

-- A plain number, or nil if missing, refused or secret.
local function number(v)
    if type(v) ~= "number" or isSecret(v) then return nil end
    return v
end
Threat.Number = number

-- Whether the game will hide unit's threat numbers (or state) on mob. Asks
-- the predicate first as the game's docs advise, otherwise checks the answers.
function Threat.ValuesSecret(unit, mob)
    local S = C_Secrets
    if type(S) == "table" and type(S.ShouldUnitThreatValuesBeSecret) == "function" then
        local ok, v = pcall(S.ShouldUnitThreatValuesBeSecret, unit, mob)
        if ok and not isSecret(v) then return v == true end
    end
    return false
end

-- Whether mob keeps a threat list. Players and what they control (pets, totems)
-- don't, though the game still answers threat for them in a fight, so an enemy
-- player in a battleground would read as a mob attacking you or someone else.
function Threat.HasList(mob)
    if type(UnitPlayerControlled) ~= "function" or type(mob) ~= "string" then return true end
    local v = UnitPlayerControlled(mob)
    return isSecret(v) or v ~= true
end

-- Your (or unit's) standing on mob from the plain answers: "aggro" (it's on
-- you), "warn" (close to pulling), "safe" (on its list, well below), or nil
-- (not on its list, or the game won't say). Returns the status second.
function Threat.Level(unit, mob)
    if type(UnitThreatSituation) ~= "function" or not Threat.HasList(mob) then return nil end
    local ok, status = pcall(UnitThreatSituation, unit, mob)
    status = ok and number(status) or nil
    if not status then return nil end
    if status >= 2 then return "aggro", status end
    if status == 1 then return "warn", status end
    if type(UnitDetailedThreatSituation) == "function" then
        local ok2, _, _, scaled = pcall(UnitDetailedThreatSituation, unit, mob)
        scaled = ok2 and number(scaled) or nil
        if scaled and scaled >= Threat.WARN_PCT then return "warn", status end
    end
    return "safe", status
end

-- Whether someone else could hold a mob: you're grouped or have a pet. Solo,
-- every mob is on you, so there's nothing worth showing.
function Threat.Shared()
    return IsInGroup() == true or UnitExists("pet") == true
end

-- Whether you're the tank: your assigned role, else your talents'. Asked on
-- every threat event, so it's cached and refreshed when role or talents may
-- have changed, and at the start of each fight.
local function plain(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or isSecret(v) then return nil end
    return v
end

local function readTank()
    if plain(UnitGroupRolesAssigned, "player") == "TANK" then return true end
    if GetSpecialization and GetSpecializationRole then
        local spec = plain(GetSpecialization)
        if spec then return plain(GetSpecializationRole, spec) == "TANK" end
    end
    return false
end

local tankCache
function Threat.IsTank()
    if tankCache == nil then tankCache = readTank() end
    return tankCache
end

-- The group's other tanks, as unit tokens: a tank role, or the raid's main tank
-- (raids on Forever often mark tanks that way instead). Never you. Read once
-- per roster or role change, not on every threat event.
local function isTank(unit, index)
    if plain(UnitGroupRolesAssigned, unit) == "TANK" then return true end
    if index and type(GetRaidRosterInfo) == "function" then
        local ok, _, _, _, _, _, _, _, _, _, duty = pcall(GetRaidRosterInfo, index)
        if ok and not isSecret(duty) and duty == "MAINTANK" then return true end
    end
    return false
end

local function readOtherTanks()
    local out = {}
    if plain(IsInRaid) == true then
        for i = 1, math.min(plain(GetNumGroupMembers) or 0, 40) do
            local unit = "raid" .. i
            if plain(UnitIsUnit, unit, "player") ~= true and isTank(unit, i) then out[#out + 1] = unit end
        end
    elseif plain(IsInGroup) == true then
        for i = 1, 4 do
            local unit = "party" .. i
            if isTank(unit) then out[#out + 1] = unit end
        end
    end
    return out
end

local otherTanks
function Threat.OtherTanks()
    if not otherTanks then otherTanks = readOtherTanks() end
    return otherTanks
end

-- Whether another tank holds mob (tanking it, securely or not). The state stays
-- plain for units in your group, so only a plain answer counts.
function Threat.OtherTankHolds(mob)
    if type(UnitThreatSituation) ~= "function" then return false end
    local list = Threat.OtherTanks()
    for i = 1, #list do
        local ok, status = pcall(UnitThreatSituation, list[i], mob)
        status = ok and number(status) or nil
        if status and status >= 2 then return true end
    end
    return false
end

function Threat.Forget() tankCache, otherTanks = nil, nil end
for _, e in ipairs({ "PLAYER_ROLES_ASSIGNED", "GROUP_ROSTER_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED",
                     "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD" }) do
    DUI.RegisterEvent(e, Threat.Forget)
end
