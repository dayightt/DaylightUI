-- The dungeon queue of retail's group finder for the tests, a part of tests/lfgretail.lua.
-- Every function here answers in the order and with the meaning the game's own
-- LFDFrame.lua and LFGFrame.lua read it in. The queue's modes come from the game's own
-- LFGUtilShared.lua (GetLFGMode), so a test sets what the server says, not the mode.
--
-- Q = LR.queue holds the state a test changes:
--   randoms, order (the lists, by id), D[id] (what a dungeon is), locks[id] = { { who, reason,
--   sub1, sub2, text }, ... } (who 1 = you), hidden[id], notJoinable[id], done[id], pays[id],
--   rewards[id], short[id], bosses[id], ticked, collapsed, queued = { id = true } with since,
--   phase ("rolecheck" | "proposal" | "suspended"), roles = { leader, tank, healer, dps },
--   can = { tank, healer, dps }, class, roleLocks[id] = { [1 tank | 2 healer | 3 damage] = { reasons } },
--   members = { { name, class, deserter, cooldown } }, leader, raid, finder, cross, deserter, cooldown,
--   backfill = { name, id }, plunder.
-- Raid Finder: raids (the wings, by id), rf[id] = when it was queued, rfCheck and rfFound =
-- the wing in a role check or with a group found, bestRaid, affix[map] = { kit, text }.
-- Scenarios: scenarios (the randoms, by id), scenarioOrder, scen = { id = true } queued for, scenSince, bestScenario.
local stub = require("stub")

local M = {}

-- name, type, subtype, level, group, difficulty, texture, more
local function dungeon(name, group, more)
    local d = { name = name, type = 1, sub = 1, min = 90, max = 90, rec = 90, lo = 80, hi = 90, expansion = 11, group = group,
        texture = 7480225, difficulty = 2 }
    for k, v in pairs(more or {}) do d[k] = v end
    return d
end

local HEROIC, NORMAL, FOLLOWER = -189, -188, -197

local function fresh(spec)
    local D = {
        [HEROIC] = { name = "Midnight Heroic", type = 1, sub = 2, group = 0 },
        [NORMAL] = { name = "Midnight", type = 1, sub = 1, group = 0 },
        [FOLLOWER] = { name = "Follower Dungeons", type = 1, sub = 1, group = 0 },
        [3192] = dungeon("Altar of Fangs", HEROIC, { texture = 7956210 }),
        [3105] = dungeon("The Blinding Vale", HEROIC, { texture = 7480222 }),
        [3109] = dungeon("Voidscar Arena", HEROIC, { texture = 7480221 }),
        [3052] = dungeon("Den of Nalorakk", HEROIC, { texture = 7480226 }),
        [3091] = dungeon("Murder Row", HEROIC),
        [3057] = dungeon("Nexus-Point Xenas", HEROIC, { texture = 7570503 }),
        [3191] = dungeon("Altar of Fangs", NORMAL, { difficulty = 1, texture = 7956210, min = 80 }),
        [3102] = dungeon("The Blinding Vale", NORMAL, { difficulty = 1, texture = 7480222, min = 80 }),
        [3190] = dungeon("Altar of Fangs", FOLLOWER, { difficulty = 205, follower = true, texture = 7956210 }),
        [3075] = dungeon("The Blinding Vale", FOLLOWER, { difficulty = 205, follower = true, texture = 7480222 }),
        [2747] = dungeon("Random Heroic (Midnight)", HEROIC, { type = 6, texture = false }),
        [2746] = dungeon("Random Dungeon (Midnight)", NORMAL, { type = 6, difficulty = 1, texture = false }),
        [744] = dungeon("Random Timewalking Dungeon", 0, { type = 6, texture = false, timewalk = true, holiday = true }),
        [285] = dungeon("The Headless Horseman", 0, { texture = 337490, holiday = true, description = "He rides again." }),
        [3301] = dungeon("The Soulcoilers", 0, { sub = 3, difficulty = 17, map = 2900, raid = "The Venomous Abyss", description = "The outer halls." }),
        [3302] = dungeon("The Essence of Venom", 0, { sub = 3, difficulty = 17, map = 2900, raid = "The Venomous Abyss", description = "The poison wells." }),
        [3303] = dungeon("The Serpent Warren", 0, { sub = 3, difficulty = 17, map = 2900, raid = "The Venomous Abyss" }),
        [3304] = dungeon("The Tomb of Ula'tek", 0, { sub = 3, difficulty = 17, map = 2900, raid = "The Venomous Abyss" }),
        [3310] = dungeon("The Tidebound Grotto", 0, { sub = 3, difficulty = 17, map = 2910, raid = "The Tidebound Grotto" }),
        [900] = dungeon("Random Scenario", 0, { type = 6, sub = 4, difficulty = 12, texture = false }),
        [901] = dungeon("Random Heroic Scenario", 0, { type = 6, sub = 4, difficulty = 11, texture = false }),
        [-300] = { name = "Pandaria", type = 1, sub = 4, group = 0 },
        [910] = dungeon("Brewmoon Festival", -300, { sub = 4, difficulty = 12 }),
        [911] = dungeon("Crypt of Forgotten Kings", -300, { sub = 4, difficulty = 12 }),
        [2516] = dungeon("Random Heroic (The War Within)", 0, { type = 6, texture = false, expansion = 10 }),
    }
    local q = {
        D = D, randoms = { 2747, 2746, 744, 2516 }, inside = { [2747] = { 3192, 3105, 3057 }, [2746] = { 3102, 3191 }, [744] = {}, [2516] = {} },
        order = { HEROIC, 3192, 3105, 3109, 3052, 3091, 3057, NORMAL, 3191, 3102, FOLLOWER, 3190, 3075 },
        locks = { [3057] = { { 1, 4, 280, 250 } }, [2516] = { { 1, 4, 280, 250 } } },
        hidden = {}, notJoinable = {}, done = { [744] = true }, pays = {}, best = 2747,
        rewards = {
            [2747] = { money = 410000, xp = 0, { "Satchel of Goods", 134143, 1, "item", 5001, 4 }, { "Season Currency", 463446, 15, "currency", 3008, 3 } },
            [2746] = { money = 200000, xp = 1200 }, [744] = { money = 100000, xp = 0 },
        },
        raids = { 3301, 3302, 3310, 3303 }, rf = {}, bestRaid = 3301, affix = {},
        scenarios = { 900, 901 }, scenarioOrder = { -300, 910, 911 }, scen = {}, bestScenario = 900,
        short = {}, bosses = {}, ticked = {}, collapsed = {}, queued = {}, since = nil,
        roles = { false, true, false, true }, can = { true, false, true }, classCan = { true, false, true }, roleLocks = {},
        members = {}, leader = true, seenFollower = false, requests = 0,
    }
    for k, v in pairs(spec or {}) do q[k] = v end
    return q
end

M.STRINGS = {
    ERR_ROLE_UNAVAILABLE = "Role unavailable", INSTANCE_ROLE_WARNING_TITLE = "You can't use the picked role.",
    INSTANCE_ROLE_WARNING_TEXT = "Some dungeons don't allow it.", YOUR_CLASS_MAY_NOT_PERFORM_ROLE = "Your class may not perform this role.",
    YOU_ARE_NOT_SPECIALIZED_IN_ROLE = "You are not specialized in this role.", ROLE_DESCRIPTION_TANK = "Tanks take the hits.",
    ROLE_DESCRIPTION_HEALER = "Healers keep people alive.", ROLE_DESCRIPTION_DAMAGER = "Damage dealers deal damage.",
    GUIDE_TOOLTIP = "Shows that you're willing to lead.", LFG_CALL_TO_ARMS = "Call to Arms: %s", LFG_CALL_TO_ARMS_EXPLANATION = "A bonus for a role in need.",
    INSTANCE_UNAVAILABLE_SELF_GEAR_TOO_LOW = "%s: item level %d needed, you have %d.", INSTANCE_UNAVAILABLE_OTHER_GEAR_TOO_LOW = "%s: item level %d needed, has %d.",
    INSTANCE_UNAVAILABLE_SELF_OTHER = "%s can't go there.", INSTANCE_UNAVAILABLE_OTHER_OTHER = "%s can't go.",
    INSTANCE_UNAVAILABLE_SELF_LEVEL_TOO_LOW = "%s: level too low.", INSTANCE_UNAVAILABLE_OTHER_LEVEL_TOO_LOW = "%s is too low.",
    INSTANCE_UNAVAILABLE_SELF_QUEST_NOT_COMPLETED = "%s: a quest is missing.", INSTANCE_UNAVAILABLE_OTHER_QUEST_NOT_COMPLETED = "%s misses a quest.",
    INSTANCE_UNAVAILABLE_OTHER_TOO_SOON = "Not open yet.",
    LEAVE_QUEUE = "Leave Queue", JOIN_AS_PARTY = "Join as Party", FIND_A_GROUP = "Find Group",
    ERR_NOT_LEADER = "You are not the party leader", WOW_LABS_CANNOT_ENTER_NON_PLUNDER_QUEUE = "You're queued for Plunderstorm.",
    CANNOT_DO_THIS_WHILE_LFGLIST_LISTED = "You can't do that while listed.", ERR_LFG_MEMBERS_REQUIRED = "You need %d players.",
    ERR_LFG_NO_CROSS_FACTION_PARTIES = "Not with both factions.", ERR_LFG_NO_CROSS_FACTION_PARTIES_MULTIPLE = "One of them isn't for both factions.",
    CROSS_FACTION_RAID_DUNGEON_FINDER_NOT_ENOUGH_MEMBERS_ERROR = "Both factions need a full group.",
    LFG_DESERTER_YOU = "You left a group early.", LFG_DESERTER_OTHER = "Someone in your party left a group early.",
    LFG_RANDOM_COOLDOWN_YOU = "You joined a random dungeon a moment ago.", LFG_RANDOM_COOLDOWN_OTHER = "Someone in your party has to wait.",
    DESERTER = "Deserter", ON_COOLDOWN = "On Cooldown", READY = "Ready", LFG_OFFER_CONTINUE = "Find more people for %s?", YES = "Yes", HIDE = "Hide",
    LFG_TYPE_RANDOM_DUNGEON = "Random Dungeon", LFG_TYPE_FOLLOWER_DUNGEON = "Follower Dungeons", SPECIFIC_DUNGEONS = "Specific Dungeons",
    LFD_RANDOM_EXPLANATION = "A random dungeon with others.", LFD_TIMEWALKER_RANDOM_EXPLANATION = "An older dungeon at its old level.",
    LFD_FOLLOWER_EXPLANATION = "Go in with followers.", LFD_HOLIDAY_REWARD_EXPLANATION1 = "The first win of the day pays more.",
    LFD_HOLIDAY_REWARD_EXPLANATION2 = "You had today's.", LFG_TOOLTIP_MONEY_REWARD = "Money for finishing it.",
    LFD_RANDOM_REWARD_EXPLANATION2 = "You will receive this:", INCLUDED_DUNGEONS = "Dungeons in it", INCLUDED_DUNGEONS_SUBTEXT = "You get one of these.", INCLUDED_DUNGEONS_EMPTY = "None you can enter.",
    INCLUDED_DUNGEONS_TIMEWALKER_EMPTY = "None this week.", ERR_LOOT_GONE = "%d of %d bosses looted", LFD_LEVEL_FORMAT_SINGLE = "Level %d",
    LFD_LEVEL_FORMAT_RANGE = "Level %d - %d", YOU_MAY_NOT_QUEUE_FOR_THIS = "You can't queue for this.", YOU_MAY_NOT_QUEUE_FOR_DUNGEON = "You can't queue for this dungeon.",
    QUEUED_STATUS_ROLE_CHECK_IN_PROGRESS = "Role check", QUEUED_STATUS_PROPOSAL = "Group found", QUEUED_STATUS_SUSPENDED = "Queue paused",
    NO_SCENARIO_AVAILABLE_WITH_NEXT_LEVEL = "Scenarios open at level %d.", YOU_MAY_NOT_QUEUE_FOR_SCENARIO = "You can't queue for this scenario.",
    SCENARIO_RANDOM_EXPLANATION = "Any scenario.", SCENARIO_RANDOM_HEROIC_EXPLANATION = "Any heroic scenario.", JOIN_AS_GROUP = "Join as Group",
    INCLUDED_SCENARIOS_SUBTEXT = "One of these.", SPECIFIC_SCENARIOS = "Specific Scenarios",
    NO_RF_AVAILABLE = "No raid for you.", NO_RF_AVAILABLE_WITH_NEXT_LEVEL = "The next raid opens at level %d.", RAID_BOSSES = "Raid bosses",
    CROSS_FACTION_RAID_DUNGEON_FINDER_ERROR = "Not in a group of both factions.", RF_DESERTER_YOU = "You left a raid early.",
    RF_DESERTER_OTHER = "Someone here left a raid early.", RF_COOLDOWN_ADDITIONAL_PEOPLE = "And %d more",
    RF_REWARD_EXPLANATION1 = "The first clear pays more.", RF_REWARD_EXPLANATION2 = "You had this week's.",
    EXPANSION_NAME10 = "The War Within", EXPANSION_NAME11 = "Midnight", TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage",
}
M.CONST = {
    LE_LFG_CATEGORY_LFD = 1, LE_LFG_CATEGORY_LFR = 2, LE_LFG_CATEGORY_RF = 3, LE_LFG_CATEGORY_SCENARIO = 4, NUM_LE_LFG_CATEGORYS = 7,
    LE_LFG_CATEGORY_FLEXRAID = 5, LE_LFG_CATEGORY_WORLDPVP = 6, LE_LFG_CATEGORY_BATTLEFIELD = 7,
    LFG_SUBTYPEID_DUNGEON = 1, LFG_SUBTYPEID_HEROIC = 2, LFG_SUBTYPEID_RAID = 3, LFG_SUBTYPEID_SCENARIO = 4, LFG_SUBTYPEID_FLEXRAID = 5, TYPEID_RANDOM_DUNGEON = 6,
    LFG_ROLE_NUM_SHORTAGE_TYPES = 3, LE_PARTY_CATEGORY_HOME = 1, LE_PARTY_CATEGORY_INSTANCE = 2, LE_FRAME_TUTORIAL_FOLLOWER_DUNGEON_SEEN = 77,
    LFG_INSTANCE_INVALID_CODES = { "EXPANSION_TOO_LOW", "LEVEL_TOO_LOW", "LEVEL_TOO_HIGH", "GEAR_TOO_LOW", "GEAR_TOO_HIGH", "RAID_LOCKED", nil, nil,
        "AREA_NOT_EXPLORED", nil, "NO_VALID_ROLES", "ENGAGED_IN_PVP", "NO_SPEC", "CANNOT_RUN_ANY_CHILD_DUNGEON", [10000] = "TEMPORARILY_DISABLED" },
    LFG_INSTANCE_CONDITION_FAILED_CODES = { [1] = "LEVEL_TOO_LOW", [2] = "LEVEL_TOO_HIGH", [22] = "QUEST_NOT_COMPLETED", [25] = "MISSING_ITEM",
        [34] = "ACHIEVEMENT_NOT_COMPLETED" },
}

M.CONDITION = 26   -- Enum.LFGSlotInvalidReason.PlayerConditionFailed; only its name is used

local function api(LR)
    local A = {}
    local function Q() return LR.queue end
    local function call(kind, ...) table.insert(LR.state.calls, { kind = kind, args = { ... } }) end
    local function groupSize() return #Q().members > 0 and #Q().members + 1 or 0 end

    A.GetLFGDungeonInfo = function(id)
        if id == nil then error("Usage: GetLFGDungeonInfo(dungeonID)", 2) end
        local d = Q().D[id]
        if not d then return nil end
        return d.name, d.type, d.sub, d.min or 0, d.max or 0, d.rec or 0, d.lo or 0, d.hi or 0, d.expansion or 0, d.group, d.texture or nil,
            d.difficulty or 0, 5, d.description or "", d.holiday == true, 0, d.need, d.timewalk == true, d.raid or d.name, 0, d.scaling == true, d.map
    end
    A.GetNumRandomScenarios = function() return #Q().scenarios end
    A.GetRandomScenarioInfo = function(i) return Q().scenarios[i], GetLFGDungeonInfo(Q().scenarios[i]) end
    A.GetRandomScenarioBestChoice = function() return Q().bestScenario end
    A.GetScenariosChoiceOrder = function() local t = {}; for i, id in ipairs(Q().scenarioOrder) do t[i] = id end return t end
    A.GetNumRFDungeons = function() return #Q().raids end
    A.GetRFDungeonInfo = function(i) return Q().raids[i], GetLFGDungeonInfo(Q().raids[i]) end
    A.GetBestRFChoice = function() return Q().bestRaid end
    A.C_ModifiedInstance = { GetModifiedInstanceInfoFromMapID = function(map)
        local a = Q().affix[map]
        if a then return { uiTextureKit = a[1], description = a[2] } end
    end }
    A.GetFinalNameFromTextureKit = function(form, kit) return string.format(form, kit) end
    A.GetNumRandomDungeons = function() return #Q().randoms end
    A.GetLFGRandomDungeonInfo = function(i) local id = Q().randoms[i]; return id, id and Q().D[id].name end
    -- all of the group, you, and whether to leave it out when you can't
    A.IsLFGDungeonJoinable = function(id)
        local all, mine = true, true
        for _, l in ipairs(Q().locks[id] or {}) do all = false; if l[1] == 1 then mine = false end end
        return all, mine, Q().notJoinable[id] == true
    end
    A.GetRandomDungeonBestChoice = function() return Q().best end
    A.DungeonAppearsInRandomLFD = function(id) for _, r in ipairs(Q().randoms) do if r == id then return 1 end end return nil end
    A.GetLFDChoiceOrder = function() local t = {}; for i, id in ipairs(Q().order) do t[i] = id end return t end
    -- The game asks for these two once and keeps its own list from then on ("We
    -- maintain this list in Lua", LFGFrame.lua), and a player's ticks never came back
    -- from the client: a change made since the login isn't in the answer.
    local function asAtLogin(was, t) for id, v in pairs(was or {}) do t[id] = v end return t end
    local function change(now, was, id, on)
        Q()[was] = Q()[was] or {}
        if Q()[was][id] == nil then Q()[was][id] = Q()[now][id] or false end
        Q()[now][id] = on or nil
    end
    A.GetLFDChoiceEnabledState = function(t)
        t = t or {}
        for id, on in pairs(Q().ticked) do t[id] = on end
        return asAtLogin(Q().wasTicked, t)
    end
    A.GetLFDChoiceCollapseState = function(t)
        t = t or {}
        for id, d in pairs(Q().D) do t[id] = Q().collapsed[id] or Q().collapsed[d.group] or false end
        return asAtLogin(Q().wasCollapsed, t)
    end
    A.SetLFGDungeonEnabled = function(id, on) change("ticked", "wasTicked", id, on) end
    A.SetLFGHeaderCollapsed = function(id, on) change("collapsed", "wasCollapsed", id, on) end
    A.GetLFGQueuedList = function(cat, t)
        t = t or {}
        for k in pairs(t) do t[k] = nil end
        if cat == 1 then for id in pairs(Q().queued) do t[id] = true end end
        if cat == 4 then for id in pairs(Q().scen) do t[id] = true end end
        if cat == 3 then for id in pairs(Q().rf) do t[id] = true end end
        return t
    end
    A.GetLFDLockPlayerCount = function() return 1 + #Q().members end
    A.GetLFDLockInfo = function(id, i)
        local who = i == 1 and "Testy" or Q().members[i - 1] and Q().members[i - 1].name
        for _, l in ipairs(Q().locks[id] or {}) do if l[1] == i then return who, l[2], l[3], l[4], nil, l[5] end end
        return who, 0
    end
    A.GetLFGRoles = function() return unpack(Q().roles, 1, 4) end
    A.SetLFGRoles = function(...)
        if not stub.HardwareOnly("SetLFGRoles()") then return end
        Q().roles = { ... }
        call("SetLFGRoles", ...)
        stub.FireEvent("LFG_ROLE_UPDATE")
    end
    A.UnitGetAvailableRoles = function() return unpack(Q().classCan, 1, 3) end
    A.GetLFDRoleRestrictions = function(id)
        local r = Q().roleLocks[id] or {}
        return r[1] ~= nil, r[2] ~= nil, r[3] ~= nil
    end
    A.GetLFDRoleLockInfo = function(id, role) return (Q().roleLocks[id] or {})[role] or {} end
    A.GetLFGRoleShortageRewards = function(id, i)
        local s = (Q().short[id] or {})[i]
        if not s then return false, false, false, false, 0, 0, 0 end
        return true, s.tank == true, s.healer == true, s.dps == true, s.items and #s.items or 0, s.money or 0, 0
    end
    local function item(r) if r then return r[1], r[2], r[3], r.bonus == true, r[4], r[5], r[6] end end
    A.GetLFGDungeonShortageRewardInfo = function(id, i, n) return item(Q().short[id][i].items[n]) end
    A.GetLFGDungeonRewards = function(id)
        local r = Q().rewards[id] or {}
        return Q().done[id] == true, r.money or 0, 0, r.xp or 0, 0, #r, nil
    end
    A.GetLFGDungeonRewardInfo = function(id, n) return item((Q().rewards[id] or {})[n]) end
    A.GetLFGDungeonRewardLink = function(id, n) return "|Hreward:" .. id .. ":" .. n .. "|h" end
    A.GetLFGDungeonShortageRewardLink = function(id, i, n) return "|Hshort:" .. id .. ":" .. i .. ":" .. n .. "|h" end
    -- pays[id] = { left, weekly }: how many more runs pay, 15 of the currency each
    A.GetLFGDungeonRewardCapInfo = function(id)
        local p = Q().pays[id]
        if not p then return nil end
        return 3008, 15, 0, p[1] * 15 - 5, 0, 9999, 0, 0, 0, 0, p[2] == true
    end
    A.GetColorForCurrencyReward = function(id, n)
        if Q().capped == id then return CreateColor(1, 0.1, 0.1) end
        return CreateColor(1, 1, 1)
    end
    A.CurrencyContainerUtil = { GetCurrencyContainerInfo = function(id, n, name, icon, quality) return "Box of " .. name, icon, 1, 4 end }
    A.GetNumDungeonForRandomSlot = function(id) return #(Q().inside[id] or {}) end
    A.GetDungeonForRandomSlot = function(id, i) return Q().inside[id][i] end
    A.GetLFGDungeonNumEncounters = function(id)
        local b, dead = Q().bosses[id] or {}, 0
        for _, e in ipairs(b) do if e[2] then dead = dead + 1 end end
        return #b, dead
    end
    A.GetLFGDungeonEncounterInfo = function(id, i) local e = Q().bosses[id][i]; return e[1], nil, e[2] == true end
    A.QuestDifficultyColors = { difficult = { r = 1, g = 0.8, b = 0 }, trivial = { r = 0.5, g = 0.5, b = 0.5 } }
    A.GetQuestDifficultyColor = function(level) return QuestDifficultyColors[level < 85 and "trivial" or "difficult"] end
    A.GetDifficultyInfo = function(d) return ({ [1] = "Normal", [2] = "Heroic", [205] = "Follower" })[d] or "Other", "party", d == 2 or d == 11 end

    -- The queue as the server tells it; the game's GetLFGMode reads these.
    local function phase(p) return Q().phase == p end
    A.GetLFGProposal = function()
        if Q().rfFound then return true, Q().rfFound, 1, 3, "", nil, "TANK", false, 0, 0, 25, false, false, 3 end
        return phase("proposal"), 2747, 6, 1, "", nil, "TANK", false, 0, 0, 5, false, false, 1
    end
    A.GetLFGInfoServer = function(cat, id)
        local on = cat == 1 and next(Q().queued) ~= nil
        if cat == 3 then on = Q().rf[id] ~= nil elseif cat == 4 then on = next(Q().scen) ~= nil end
        local r = Q().queuedRoles or Q().roles
        return false, on, on and (cat ~= 1 or not Q().phase), false, nil, "", 0, cat, r[1], r[2], r[3], r[4]
    end
    A.GetLFGRoleUpdate = function()
        if Q().rfCheck then return true, 1, 1, 3, Q().rfCheck, false end
        return phase("rolecheck"), 1, 1, 1, nil, false
    end
    A.GetPartyLFGID = function() return Q().finder end
    A.GetLFGCategoryForID = function() return 1 end
    A.IsPartyLFG = function() return Q().finder ~= nil end
    A.HasLFGRestrictions = A.IsPartyLFG
    A.IsAllowedToUserTeleport, A.IsLFGComplete, A.IsInLFGDungeon = function() return false end, function() return false end, function() return false end
    A.GetLFGQueueStats = function(cat, id)
        if cat == 3 then
            local w = Q().D[id]
            if not (w and Q().rf[id]) then return false end
            return true, 0, 1, 1, 3, 2, 5, 18, w.type, w.sub, w.name, 300, 60, 200, 600, 480, Q().rf[id], id
        end
        if cat == 4 and Q().scen[id] then return true, 0, 0, 0, 3, 0, 0, 3, 6, 4, Q().D[id].name, 300, 60, 200, 600, 480, Q().scenSince, id end
        local one = next(Q().queued)
        if cat ~= 1 or not one or Q().phase then return false end
        id = id or one
        local d = Q().D[id]
        return true, 0, 1, 1, 3, 1, 1, 3, d.type, d.sub, d.name, 300, 60, 200, 600, 480, Q().since, id
    end
    -- LFGUtil.lua's own.
    A.LFD_IsEmpowered = function()
        if groupSize() == 0 or Q().leader then return true end
        return HasLFGRestrictions() and not IsInRaid() or false
    end
    A.ClearAllLFGDungeons = function(cat) call("ClearAllLFGDungeons", cat); Q().asked = {} end
    A.SetLFGDungeon = function(cat, id) call("SetLFGDungeon", cat, id); Q().asked[id] = true end
    A.JoinLFG = function(cat)
        if not stub.HardwareOnly("JoinLFG()") then return end
        call("JoinLFG", cat)
        if cat == 4 then Q().scen, Q().scenSince = Q().asked, GetTime()
        elseif next(Q().asked or {}) then Q().queued, Q().since = Q().asked, GetTime() end
        stub.FireEvent("LFG_UPDATE")
    end
    A.LeaveLFG = function(cat)
        if not stub.HardwareOnly("LeaveLFG()") then return end
        call("LeaveLFG", cat)
        if cat == 4 then Q().scen = {} else Q().queued, Q().phase = {}, nil end
        stub.FireEvent("LFG_UPDATE")
    end
    A.JoinSingleLFG = function(cat, id)
        if not stub.HardwareOnly("JoinSingleLFG()") then return end
        call("JoinSingleLFG", cat, id)
        if Q().asked[id] then Q().rf[id] = GetTime() end
        stub.FireEvent("LFG_UPDATE")
    end
    A.LeaveSingleLFG = function(cat, id)
        if not stub.HardwareOnly("LeaveSingleLFG()") then return end
        call("LeaveSingleLFG", cat, id)
        Q().rf[id] = nil
        stub.FireEvent("LFG_UPDATE")
    end
    A.RequestLFDPlayerLockInfo = function() Q().requests = Q().requests + 1 end
    A.RequestLFDPartyLockInfo = function() end

    local function member(unit) return Q().members[tonumber(string.match(unit or "", "%d+$"))] end
    A.GetLFGDeserterExpiration = function() return Q().deserter end
    A.GetLFGRandomCooldownExpiration = function() return Q().cooldown end
    A.UnitHasLFGDeserter = function(u) return member(u) ~= nil and member(u).deserter == true end
    A.UnitHasLFGRandomCooldown = function(u) return member(u) ~= nil and member(u).cooldown == true end
    A.GetNumSubgroupMembers = function() return #Q().members end
    A.UnitSex = function() return 2 end
    A.GetText = function(key) return _G[key] end
    A.SecondsToTime = function(s) return s .. " sec" end
    A.CanPartyLFGBackfill = function() return Q().backfill ~= nil end
    A.GetPartyLFGBackfillInfo = function() return Q().backfill[1], Q().backfill[2], 1 end
    A.PartyLFGStartBackfill = function() if stub.HardwareOnly("PartyLFGStartBackfill()") then call("PartyLFGStartBackfill") end end
    A.GetCVarBitfield = function(name, bit) return name == "closedInfoFrames" and bit == 77 and Q().seenFollower end
    A.SetCVarBitfield = function(name, bit, on) if name == "closedInfoFrames" and bit == 77 then Q().seenFollower = on end end

    local unitClass, unitName, leader = _G.UnitClass, _G.UnitName, _G.UnitIsGroupLeader
    A.UnitClass = function(u) if member(u) and u ~= "player" then return member(u).class, member(u).class end return unitClass(u) end
    A.UnitName = function(u) if member(u) and u ~= "player" then return member(u).name end return unitName(u) end
    A.UnitIsGroupLeader = function(u, c) if u == "player" then return groupSize() > 0 and Q().leader end return leader(u, c) end
    A.IsInRaid = function() return Q().raid == true end

    A.C_PartyInfo = setmetatable({ IsCrossFactionParty = function() return Q().cross ~= nil end }, { __index = _G.C_PartyInfo })
    A.C_CurrencyInfo = setmetatable({ IsCurrencyContainer = function(id) return Q().container == id end }, { __index = _G.C_CurrencyInfo })
    A.EventRegistry = { calls = {}, RegisterCallback = function(self, name, fn) self.calls[name] = fn end, TriggerEvent = function(self, name, ...)
        if self.calls[name] then self.calls[name](nil, ...) end end }
    return A
end

local NAMES = { "UnitFullName" }

-- A tooltip that keeps its lines, the game's rewards named by what filled them.
local function tooltip()
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    tip.rows = {}
    function tip:SetOwner(o) self.rows, self.__owner = {}, o end
    function tip:IsOwned(o) return self.__owner == o end
    function tip:ClearLines() self.rows = {} end
    function tip:SetText(t) self.rows = { t }; self:Show() end
    function tip:AddLine(t) self.rows[#self.rows + 1] = t end
    function tip:AddDoubleLine(a, b) self.rows[#self.rows + 1] = a .. " = " .. tostring(b) end
    function tip:SetLFGDungeonReward(id, i) self.rows = { "reward " .. id .. " " .. i } end
    function tip:SetLFGDungeonShortageReward(id, s, i) self.rows = { "bonus " .. id .. " " .. s .. " " .. i } end
    return tip
end
function M.Tip() return table.concat(GameTooltip.rows, " | ") end

-- Called while the group finder's world is made: names to put back, then the queue itself.
function M.Names(names)
    for _, t in ipairs({ M.STRINGS, M.CONST }) do for k in pairs(t) do names[#names + 1] = k end end
    for k in pairs(api({ queue = fresh(), state = { calls = {} } })) do names[#names + 1] = k end
    for _, k in ipairs({ "GameTooltip", "GetLFGMode", "IsLFGModeActive", unpack(NAMES) }) do names[#names + 1] = k end
end

function M.Fill(LR, spec)
    LR.queue = fresh(spec)
    for _, t in ipairs({ M.STRINGS, M.CONST, api(LR) }) do for k, v in pairs(t) do _G[k] = v end end
    Enum.LFGSlotInvalidReason = { PlayerConditionFailed = M.CONDITION }
    local info, list = _G.C_LFGInfo, _G.C_LFGList
    info.GetLFDLockStates = function()
        local out = {}
        for id in pairs(LR.queue.D) do
            for _, l in ipairs(LR.queue.locks[id] or {}) do
                out[#out + 1] = { lfgID = id, reason = l[2], hideEntry = LR.queue.hidden[id] == true }
                break
            end
        end
        return out
    end
    info.IsLFGFollowerDungeon = function(id) return LR.queue.D[id] ~= nil and LR.queue.D[id].follower == true end
    info.AreCrossFactionGroupQueuesAllowed = function() return LR.queue.cross ~= "no" end
    info.DoesCrossFactionQueueRequireFullPremade = function() return LR.queue.cross == "full" end
    info.DoesActivePartyMeetPremadeLaunchCount = function() return false end
    list.GetAvailableRoles = function() return unpack(LR.queue.can, 1, 3) end
    _G.C_LobbyMatchmakerInfo.IsInQueue = function() return LR.queue.plunder == true end
    _G.GameRulesUtil.ShouldShowFollowerDungeonOptionInLFG = function() return not LR.state.remix end
    _G.EXPANSION_LEVEL = 11
    _G.GameTooltip = tooltip()
end

-- After the game's code can run: its own reading of the queue.
function M.Game(g)
    g.Load("LFGUtilShared.lua")
    for _, name in ipairs({ "GetLFGMode", "IsLFGModeActive" }) do _G[name], g.G[name] = g.G[name], nil end
end

return M
