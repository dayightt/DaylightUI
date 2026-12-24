-- The fake character world as retail has it (stub.Load({ game = "retail" })), on
-- top of charworld.lua. Each rule is from retail's own code (Gethe/wow-ui-source,
-- live: Blizzard_UIPanels_Game Mainline and Standard):
--   three pages (CHARACTERFRAME_SUBFRAMES: character, reputation, currency);
--   no ranged or ammo slot: the buttons exist, hidden, without a slot id
--   (PaperDollItemSlotButton_OnLoad leaves before SetID when
--   C_PaperDollInfo.IsRangedSlotShown() says no);
--   the old globals GetInventorySlotInfo, GetSpecialization and
--   GetSpecializationInfo only exist with the loadDeprecationFallbacks setting on
--   (Deprecated_PaperDoll, Blizzard_DeprecatedSpecialization): off here;
--   the sheet's own stat calls (PAPERDOLL_STATINFO): GetHaste, GetMasteryEffect,
--   versatility, GetLifesteal, GetAvoidance, GetSpeed, stagger, the lowest item level.
-- CR.world(spec) returns stub.Load's "before". spec adds: class and specIndex
-- (CR.SPECS), plus everything charworld's spec takes.
local stub = require("stub")
local CW = require("charworld")

local CR = {}

-- A class's specs as C_SpecializationInfo.GetSpecializationInfo gives them:
-- id, name, role, primary stat (LE_UNIT_STAT: 1 Strength, 2 Agility, 4 Intellect).
CR.SPECS = {
    WARRIOR = { { 71, "Arms", "DAMAGER", 1 }, { 72, "Fury", "DAMAGER", 1 }, { 73, "Protection", "TANK", 1 } },
    PALADIN = { { 65, "Holy", "HEALER", 4 }, { 66, "Protection", "TANK", 1 }, { 70, "Retribution", "DAMAGER", 1 } },
    ROGUE = { { 259, "Assassination", "DAMAGER", 2 }, { 260, "Outlaw", "DAMAGER", 2 }, { 261, "Subtlety", "DAMAGER", 2 } },
    MONK = { { 268, "Brewmaster", "TANK", 2 }, { 270, "Mistweaver", "HEALER", 4 }, { 269, "Windwalker", "DAMAGER", 2 } },
    MAGE = { { 62, "Arcane", "DAMAGER", 4 }, { 63, "Fire", "DAMAGER", 4 }, { 64, "Frost", "DAMAGER", 4 } },
}

CR.PAGE_FRAMES = { "PaperDollFrame", "ReputationFrame", "TokenFrame" }
CR.NOT_ON_RETAIL = { SkillsFrame = true, PVPRankFrame = true, StatisticsFrame = true }
-- The slot names the game never asks about on retail.
CR.NO_SLOT = { RangedSlot = true, AmmoSlot = true }

-- A level 80 character's retail numbers, beside charworld's. A test changes
-- CW.state.retail.
function CR.defaultStats()
    return { haste = 12.4, mastery = 31.25, versatility = 4.5, versatilityFlat = 0, leech = 0, avoidance = 0, speed = 2.1,
             stagger = 0, minLevel = 0 }
end

local function secret(v)
    if CW.state.secret and type(v) == "number" then return stub.Secret(v) end
    return v
end

local GLOBALS = { "GetHaste", "GetMasteryEffect", "GetVersatilityBonus", "GetLifesteal", "GetAvoidance", "GetSpeed",
    "GetShieldBlock", "LE_UNIT_STAT_STRENGTH", "LE_UNIT_STAT_AGILITY", "LE_UNIT_STAT_STAMINA", "LE_UNIT_STAT_INTELLECT",
    "CR_VERSATILITY_DAMAGE_DONE", "CR_VERSATILITY_DAMAGE_TAKEN", "C_SpecializationInfo", "MAX_REPUTATION_REACTION",
    "RENOWN_LEVEL_LABEL" }

local function install(spec)
    local S = CW.state
    S.retail = CR.defaultStats()
    S.specIndex = spec.specIndex
    local specs = CR.SPECS[spec.class or "WARRIOR"] or {}

    -- The slot buttons the game leaves hidden, without an id.
    for _, name in ipairs({ "CharacterRangedSlot", "CharacterAmmoSlot" }) do
        local b = _G[name]
        b.__cwId = 0
        b:Hide()
    end
    local slotInfo = _G.GetInventorySlotInfo
    _G.GetInventorySlotInfo = nil
    C_PaperDollInfo.GetInventorySlotInfo = function(name)
        if CR.NO_SLOT[name] then
            CW.record("badSlot", name)   -- the game's own window never asks for these
            return nil
        end
        return slotInfo(name)
    end
    C_PaperDollInfo.IsRangedSlotShown = function() return false end
    C_PaperDollInfo.AmmoNeeded = function() return false end
    C_PaperDollInfo.GetMinItemLevel = function() return S.retail.minLevel end
    C_PaperDollInfo.GetStaggerPercentage = function() return secret(S.retail.stagger) end
    _G.UnitUsesAmmo = function() return false end

    -- Specs: only the namespaced calls, and the role by its own global.
    _G.GetSpecialization, _G.GetSpecializationInfo = nil, nil
    _G.C_SpecializationInfo = {
        GetSpecialization = function() return S.specIndex end,
        GetSpecializationInfo = function(index)
            local s = specs[index]
            if s then return s[1], s[2], "", 1, s[3], s[4] end
        end,
    }
    _G.GetSpecializationRole = function(index) return specs[index] and specs[index][3] end
    _G.LE_UNIT_STAT_STRENGTH, _G.LE_UNIT_STAT_AGILITY, _G.LE_UNIT_STAT_STAMINA, _G.LE_UNIT_STAT_INTELLECT = 1, 2, 3, 4

    -- The sheet's Enhancements (Mainline PaperDollFrame.lua).
    _G.CR_VERSATILITY_DAMAGE_DONE, _G.CR_VERSATILITY_DAMAGE_TAKEN = 29, 31
    local rating = _G.GetCombatRatingBonus
    _G.GetCombatRatingBonus = function(cr)
        if cr == 29 then return secret(S.retail.versatility) end
        if cr == 31 then return secret(S.retail.versatility / 2) end
        return rating(cr)
    end
    _G.GetVersatilityBonus = function() return secret(S.retail.versatilityFlat) end
    _G.GetHaste = function() return secret(S.retail.haste) end
    _G.GetMasteryEffect = function() return secret(S.retail.mastery), secret(1) end
    _G.GetLifesteal = function() return secret(S.retail.leech) end
    _G.GetAvoidance = function() return secret(S.retail.avoidance) end
    _G.GetSpeed = function() return secret(S.retail.speed) end
    _G.GetShieldBlock = function() return 0 end

    -- Reputation (Mainline ReputationFrame.lua): a faction is a friendship
    -- (spec.factions[i].friend = { reaction, standing, reactionThreshold,
    -- nextThreshold }), a renown one (.renown = { level, earned, threshold, max })
    -- or a standard one, full at MAX_REPUTATION_REACTION.
    local function factionById(id)
        for _, f in ipairs(spec.factions or {}) do
            if f.factionID == id then return f end
        end
    end
    _G.MAX_REPUTATION_REACTION = 8
    _G.RENOWN_LEVEL_LABEL = "Renown %d"
    _G.BLUE_FONT_COLOR = _G.BLUE_FONT_COLOR or { r = 0, g = 0.749, b = 0.953 }
    local oldGossip = _G.C_GossipInfo
    _G.C_GossipInfo = setmetatable({
        GetFriendshipReputation = function(id)
            local f = factionById(id)
            local d = { friendshipFactionID = 0, standing = 0, maxRep = 0, reaction = "", reversedColor = false }
            if f and f.friend then
                d.friendshipFactionID = id
                for k, v in pairs(f.friend) do d[k] = v end
            end
            return d
        end,
    }, { __index = oldGossip })
    C_Reputation.IsMajorFaction = function(id)
        local f = factionById(id)
        return f ~= nil and f.renown ~= nil
    end
    C_MajorFactions.GetMajorFactionData = function(id)
        local f = factionById(id)
        if not (f and f.renown) then return nil end
        return { factionID = id, name = f.name, renownLevel = f.renown.level, renownReputationEarned = f.renown.earned,
                 renownLevelThreshold = f.renown.threshold }
    end
    C_MajorFactions.HasMaximumRenown = function(id)
        local f = factionById(id)
        return f ~= nil and f.renown ~= nil and f.renown.max == true
    end

    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for _, name in ipairs(GLOBALS) do _G[name] = nil end
        _G.C_GossipInfo = oldGossip
    end
end

function CR.world(spec)
    spec = spec or {}
    spec.missing = spec.missing or CR.NOT_ON_RETAIL
    local base = CW.world(spec)
    return function()
        base()
        install(spec)
    end
end

return CR
