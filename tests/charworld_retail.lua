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
    "CR_VERSATILITY_DAMAGE_DONE", "CR_VERSATILITY_DAMAGE_TAKEN", "C_SpecializationInfo", "MAX_REPUTATION_REACTION", "GetCombatRating", "STAT_AVERAGE_ITEM_LEVEL", "PAPERDOLL_SIDEBAR_STATS", "STAT_AVERAGE_ITEM_LEVEL_TOOLTIP",
    "RENOWN_LEVEL_LABEL", "REPUTATION_SORT_TYPE_SHOW_ALL", "REPUTATION_SORT_TYPE_ACCOUNT", "REPUTATION_CHECKBOX_SHOW_LEGACY_REPUTATIONS",
    "GetExpansionLevel", "GetServerExpansionLevel", "LE_EXPANSION_CLASSIC", "RenownRewardUtil", "ReputationUtil", "EmbeddedItemTooltip",
    "EJMicroButton", "EncounterJournal", "OpenEncounterJournalToJourney", "GetSpecializationInfoByID", "IsPlayerAtEffectiveMaxLevel" }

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
    _G.GetSpecializationInfoByID = function(id)
        for class, list in pairs(CR.SPECS) do
            for _, s in ipairs(list) do if s[1] == id then return id, s[2], "", 1, s[3], class, class end end
        end
    end
    _G.GetSpecializationRole = function(index) return specs[index] and specs[index][3] end
    _G.LE_UNIT_STAT_STRENGTH, _G.LE_UNIT_STAT_AGILITY, _G.LE_UNIT_STAT_STAMINA, _G.LE_UNIT_STAT_INTELLECT = 1, 2, 3, 4

    -- A set's spec: spec.sets[i].spec = the spec's number.
    local function setById(id)
        for _, s in ipairs(S.sets) do if s.id == id then return s end end
    end
    C_EquipmentSet.GetEquipmentSetAssignedSpec = function(id) return setById(id) and setById(id).spec end
    C_EquipmentSet.AssignSpecToEquipmentSet = function(id, index) CW.record("AssignSpec", { id, index }); setById(id).spec = index end
    C_EquipmentSet.UnassignEquipmentSetSpec = function(id) CW.record("UnassignSpec", id); setById(id).spec = nil end

    -- The sheet's Enhancements (Mainline PaperDollFrame.lua).
    _G.CR_VERSATILITY_DAMAGE_DONE, _G.CR_VERSATILITY_DAMAGE_TAKEN = 29, 31
    local rating = _G.GetCombatRatingBonus
    _G.GetCombatRatingBonus = function(cr)
        if cr == 29 then return secret(S.retail.versatility) end
        if cr == 31 then return secret(S.retail.versatility / 2) end
        -- What a stat's rating gives, after the game's own steps (S.retail.bonus).
        if S.retail.bonus and S.retail.bonus[cr] then return secret(S.retail.bonus[cr]) end
        return rating(cr)
    end
    _G.GetVersatilityBonus = function() return secret(S.retail.versatilityFlat) end
    _G.GetHaste = function() return secret(S.retail.haste) end
    _G.GetMasteryEffect = function() return secret(S.retail.mastery), secret(S.retail.masteryCoef or 1) end
    _G.GetLifesteal = function() return secret(S.retail.leech) end
    _G.GetAvoidance = function() return secret(S.retail.avoidance) end
    _G.GetSpeed = function() return secret(S.retail.speed) end
    _G.GetShieldBlock = function() return 0 end
    -- A rating behind a percent (CR_* ids: 9 crit, 14 speed, 17 leech, 18 haste, 21
    -- avoidance, 26 mastery, 29 versatility). A test fills S.retail.ratings.
    _G.GetCombatRating = function(id) return secret((S.retail.ratings or {})[id] or 0) end
    -- Overall, equipped, PvP (the PvP one equals the overall unless a test says otherwise).
    local levels = _G.GetAverageItemLevel
    _G.GetAverageItemLevel = function()
        local overall, equipped = levels()
        return overall, equipped, S.retail.pvpLevel or overall
    end
    _G.STAT_AVERAGE_ITEM_LEVEL = "Item Level"
    _G.PAPERDOLL_SIDEBAR_STATS = "Character Stats"
    _G.STAT_AVERAGE_ITEM_LEVEL_TOOLTIP = "The average item level of your best equipment."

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
    local oldTrade
    local oldWeek = { [1] = _G.C_WeeklyRewards, [2] = _G.C_ChallengeMode, [3] = _G.C_MythicPlus, [4] = Enum.WeeklyRewardChestThresholdType }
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
                 renownLevelThreshold = f.renown.threshold, isUnlocked = f.renown.unlocked == true, unlockDescription = "Do the story first." }
    end
    C_MajorFactions.HasMaximumRenown = function(id)
        local f = factionById(id)
        return f ~= nil and f.renown ~= nil and f.renown.max == true
    end
    -- A friendship's ranks (friend.level of friend.levels), and paragon caches:
    -- .paragon = { value, threshold, pending, low }.
    C_GossipInfo.GetFriendshipReputationRanks = function(id)
        local f = factionById(id)
        return { currentLevel = f and f.friend and f.friend.level or 0, maxLevel = f and f.friend and f.friend.levels or 0 }
    end
    C_Reputation.IsFactionParagonForCurrentPlayer = function(id)
        local f = factionById(id)
        return f ~= nil and f.paragon ~= nil
    end
    C_Reputation.GetFactionParagonInfo = function(id)
        local p = factionById(id) and factionById(id).paragon
        if p then return p.value, p.threshold, 1, p.pending == true, p.low == true, 0 end
    end
    C_Reputation.RequestFactionParagonPreloadRewardData = function(id) CW.record("ParagonPreload", id) end
    C_Reputation.IsAccountWideReputation = function(id) return factionById(id) ~= nil and factionById(id).warband == true end
    S.retail.sort, S.retail.legacy = 0, false
    C_Reputation.GetReputationSortType = function() return S.retail.sort end
    C_Reputation.SetReputationSortType = function(v) CW.record("SetSort", v); S.retail.sort = v end
    C_Reputation.AreLegacyReputationsShown = function() return S.retail.legacy end
    C_Reputation.SetLegacyReputationsShown = function(on) CW.record("SetLegacy", on); S.retail.legacy = on end
    _G.Enum = _G.Enum or {}
    Enum.ReputationSortType = { None = 0, Account = 1, Character = 2 }
    _G.REPUTATION_SORT_TYPE_SHOW_ALL, _G.REPUTATION_SORT_TYPE_ACCOUNT = "All", "Warband"
    _G.REPUTATION_CHECKBOX_SHOW_LEGACY_REPUTATIONS = "Show Legacy Reputations"
    _G.GetExpansionLevel, _G.GetServerExpansionLevel, _G.LE_EXPANSION_CLASSIC = function() return 11 end, function() return 11 end, 0
    _G.RenownRewardUtil = { AddMajorFactionToTooltip = function(tip, id) CW.record("RenownTip", id); tip:SetText("renown") end }
    _G.ReputationUtil = { AddParagonRewardsToTooltip = function(_, id) CW.record("ParagonTip", id) end }
    local paragonTip = {}
    for _, m in ipairs({ "SetOwner", "Show", "Hide" }) do paragonTip[m] = function() end end
    paragonTip.IsOwned = function() return true end
    _G.EmbeddedItemTooltip = paragonTip
    -- The currency page (Blizzard_TokenUI/Mainline): what the list holds is the game's filter.
    Enum.CurrencyFilterType = { DiscoveredOnly = 1, DiscoveredAndAllAccountTransferable = 2 }
    S.retail.currencyFilter = 1
    C_CurrencyInfo.GetCurrencyFilter = function() return S.retail.currencyFilter end
    C_CurrencyInfo.SetCurrencyFilter = function(v) CW.record("CurrencyFilter", v); S.retail.currencyFilter = v end
    C_CurrencyInfo.DoesCurrentFilterRequireAccountCurrencyData = function() return S.retail.currencyFilter == 2 end
    -- The journal is a game addon loaded on demand; its micro button toggles it.
    _G.EJMicroButton = CreateFrame("Button", nil, UIParent)
    _G.EncounterJournal = nil
    function CW.LoadJournal()
        _G.EncounterJournal = CreateFrame("Frame", nil, UIParent)
        _G.OpenEncounterJournalToJourney = function(id) CW.record("Journey", id) end
    end

    -- What retail tells about a worn item (C_Item, C_TradeSkillUI). An item's fields:
    -- track = { "Hero", 974, 6, 6 } (word, its id, rank, highest rank), sockets = { gem id
    -- or false for an empty one }, bonus = { ids in its link }, craftedQuality, enchantId.
    -- loading = true: the client hasn't got its data yet and answers with nothing.
    _G.GetInventoryItemLink = function(_, id)
        local x = S.items[id]
        if not x then return nil end
        local f = { CW.ItemId(x), x.enchantId or "" }
        for i = 1, 4 do f[#f + 1] = x.sockets and x.sockets[i] or "" end
        for _, v in ipairs({ "", "", 90, 105, "", "" }) do f[#f + 1] = v end
        f[#f + 1] = x.bonus and #x.bonus or ""
        for _, b in ipairs(x.bonus or {}) do f[#f + 1] = b end
        return "|cnIQ4:|Hitem:" .. table.concat(f, ":") .. ":::|h[" .. x.name .. "]|h|r"
    end
    local function worn(link)
        if issecretvalue(link) then error("bad argument: secret", 2) end
        for _, x in pairs(S.items) do
            if type(link) == "string" and link:find("[" .. x.name .. "]", 1, true) then return x end
        end
    end
    local function loaded(link) local x = worn(link); return x and not x.loading and x or nil end
    local itemInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(link)
        local x = worn(link)
        if x and x.loading then return nil end
        return itemInfo(link)
    end
    C_Item.GetItemUpgradeInfo = function(link)
        local x = loaded(link)
        if not (x and x.track) then return nil end
        return { trackString = x.track[1], trackStringID = x.track[2], currentLevel = x.track[3], maxLevel = x.track[4], maxItemLevel = 0 }
    end
    C_Item.GetItemNumSockets = function(link) local x = loaded(link); return x and x.sockets and #x.sockets or 0 end
    C_Item.GetItemGemID = function(link, i) local x = loaded(link); return x and x.sockets and x.sockets[i] or nil end
    C_Item.GetItemIconByID = function(id) return "icon:gem" .. tostring(id) end
    oldTrade = _G.C_TradeSkillUI
    _G.C_TradeSkillUI = setmetatable({
        GetItemCraftedQualityByItemInfo = function(link) local x = loaded(link); return x and x.craftedQuality end,
    }, { __index = oldTrade })
    _G.IsPlayerAtEffectiveMaxLevel = function() return spec.leveling ~= true end

    -- The week. S.week = { vault = { { type, threshold, progress } }, waiting, rating,
    -- crests = { [id] = { name, quantity, earned, cap } }, tier = { [set id] = true } }.
    -- The vault's types are retail's (3 raid, 1 dungeons, 6 world, 2 ranked PvP); the
    -- game hands its rows out in no set order, so here they come last first.
    S.week = spec.week or {}
    Enum.WeeklyRewardChestThresholdType = { None = 0, Activities = 1, RankedPvP = 2, Raid = 3, World = 6 }
    _G.C_WeeklyRewards = {
        HasAvailableRewards = function() return S.week.waiting == true end,
        GetActivities = function()
            local out, seen = {}, {}
            for _, a in ipairs(S.week.vault or {}) do
                seen[a[1]] = (seen[a[1]] or 0) + 1
                table.insert(out, 1, { type = a[1], index = seen[a[1]], threshold = a[2], progress = a[3], rewards = {} })
            end
            return out
        end,
    }
    _G.C_ChallengeMode = { GetOverallDungeonScore = function() return S.week.rating or 0 end }
    _G.C_MythicPlus = { RequestMapInfo = function() CW.record("RequestMapInfo") end }
    C_CurrencyInfo.GetCurrencyInfo = function(id)
        local c = (S.week.crests or {})[id]
        if c then return { currencyID = id, name = c[1], quantity = c[2], totalEarned = c[3], maxQuantity = c[4] or 0, useTotalEarnedForMaxQty = true } end
    end
    -- Nothing for a set without bonuses for that spec (MayReturnNothing).
    C_Item.GetSetBonusesForSpecializationByItemID = function(_, itemID)
        for _, x in pairs(S.items) do
            if CW.ItemId(x) == itemID and x.set and (S.week.tier or {})[x.set] then return { 1, 2 } end
        end
    end

    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for _, name in ipairs(GLOBALS) do _G[name] = nil end
        _G.C_GossipInfo = oldGossip
        _G.C_TradeSkillUI = oldTrade
        _G.C_WeeklyRewards, _G.C_ChallengeMode, _G.C_MythicPlus = oldWeek[1], oldWeek[2], oldWeek[3]
        Enum.WeeklyRewardChestThresholdType = oldWeek[4]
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
