-- Retail's PvP for the tests, a part of tests/lfgretail.lua: the server's answers, and the
-- game's own PvP page as far as another addon's press can use it (Blizzard_PVPUI.lua).
--
-- P = LR.pvp holds the state a test changes (LR.world{ pvp = { ... } } sets it):
--   random, epic = { canQueue, hasRandomWinToday, minLevel, bgID }, brawl, event (or false),
--   enlist = { battleground, brawl }, pays[name] = { honor, xp, items, currencies, short },
--   grounds, training (lists), trainingOn, roles = { tank, healer, damage }, season,
--   types = { rbg, arenas, shuffle, blitz }, rated[bracket] = the 15 values, best = { tier, next },
--   gear, partyGear = { level, name }, needs = { shuffle, blitz }, conquest = { most, earned },
--   honor = { level, have, most }, watching, minLevel, queues = { { status, name, waited, paused } },
--   newSeason (the last season seen), offline, levels = { party1 = n }.
-- The page's own rules kept here: its rated buttons are off until PVP_TYPES_ENABLED comes in,
-- its Join takes what is picked on it, and a disabled button takes no click.
local stub = require("stub")

local M = { SPEC = 270 }
local HONOR, CONQUEST = 1792, 1602

M.STRINGS = {
    PVP_CONQUEST = "Conquest", CONQUEST_REQUIRES_PVP_SEASON = "No season is active.", CONQUEST_PVP_WEEK_NO_CONQUEST = "Earn conquest from rated PvP.",
    CONQUEST_PVP_WEEK_CONQUEST_COMPLETE = "You've earned all the conquest you can.", FEATURE_BECOMES_AVAILABLE_AT_LEVEL = "Available at level %d",
    UNLOCKS_AT_LEVEL = "Unlocks at level %d", BATTLEFIELD_JOIN = "Join Battle", BATTLEFIELD_GROUP_JOIN = "Join as Group", UNAVAILABLE = "Unavailable",
    BONUS_BUTTON_RANDOM_BG_TITLE = "Random Battleground", BONUS_BUTTON_RANDOM_BG_DESC = "Any battleground.",
    BONUS_BUTTON_RANDOM_LARGE_BG_TITLE = "Random Epic Battleground", BONUS_BUTTON_RANDOM_LARGE_BG_DESC = "A large battleground.",
    SKIRMISH = "Arena Skirmish", BONUS_BUTTON_SKIRMISH_DESC = "An unrated arena.", BRAWL_CLOSED = "The brawl is closed.", BRAWL_TUTORIAL = "A new brawl is here.",
    PVP_ARENA_NEED_LESS = "%d too many for this arena.", PVP_ARENA_NEED_MORE = "%d more needed for this arena.", PVP_RATEDBG_NEED_MORE = "%d more needed for a rated battleground.",
    PVP_RATEDBG_NEED_LESS = "%d too many for a rated battleground.", QUEUE_UNAVAILABLE_PARTY_MIN_LEVEL = "Everyone must be level %d.",
    INSTANCE_UNAVAILABLE_SELF_PVP_GEAR_TOO_LOW = "PvP item level %d needed, you have %d.",
    SOLO_BRAWL_CANT_QUEUE = "This brawl is for one.", CROSS_FACTION_PVP_ERROR = "Not with the other faction.", BATTLEGROUND_HOLIDAY = "Call to Arms",
    CANNOT_DO_THIS_WITH_LFGLIST_APP = "Not while signed up for a group.", CANNOT_DO_THIS_WHILE_LFGLIST_LISTED = "Not while your group is listed.",
    ERR_PVP_TRAINING_GROUNDS_DISABLED = "Training Grounds are closed.", RANDOM_TRAINING_GROUNDS_BATTLEGROUNDS_LABEL = "Random Battleground (Training)",
    RANDOM_TRAINING_GROUNDS_ARENAS_LABEL = "Random Arena (Training)", BONUS_BUTTON_RANDOM_TRAINING_GROUND_DESC = "Learn battlegrounds.", RANDOM_TRAINING_GROUNDS_ARENA_DESC = "Learn arenas.",
    PVP_RATED_SOLO_SHUFFLE = "Solo Shuffle", PVP_RATED_BG_BLITZ = "Battleground Blitz", ARENA_2V2 = "2v2", ARENA_3V3 = "3v3", PVP_RATED_BATTLEGROUNDS = "Rated Battlegrounds",
    RATED_SOLO_SHUFFLE_MODE_DESCRIPTION = "Six rounds.", RATED_BG_BLITZ_MODE_DESCRIPTION = "Eight a side.", PVP_NO_QUEUE_GROUP = "You need a group.", PVP_NOT_LEADER = "Only the leader can queue.",
    PVP_NO_QUEUE_DISCONNECTED_GROUP = "Someone is offline.", SPELL_FAILED_CUSTOM_ERROR_122 = "Pick a specialization.", PVP_SPECIALIZATION_RANK = "%s rank #%d",
    PVP_SEASON_HIGH = "Season best", PVP_LAST_SEASON_HIGH = "Last season's best", PVP_GEAR_REWARD_BY_RANK = "Weekly chest: item level %d", PVP_GEAR_REWARD_BY_NEXT_RANK = "Weekly chest there: item level %d",
    TOOLTIP_PVP_NEXT_RANK = "Next rank: %s", PVP_SEASON_REWARD = "Season reward", GOAL_COMPLETED = "Goal completed", LIFETIME_HONOR = "Lifetime Honor", LIFETIME_HONOR_DESC = "Never goes down.",
    SHOW_FACTION_ON_MAINSCREEN = "Show as experience bar", ARENA_MASTER_NO_SEASON_TEXT = "The season has not begun.", ARENA_RATED_QUEUES_DISABLED = "Rated queues are disabled.",
    NEW_SEASON_YAY = "A new season!", PLAYER_V_PLAYER_SEASON = "Player vs. Player (Midnight Season %d)", PLAYER_V_PLAYER_PRE_SEASON = "Player vs. Player (Preseason)", PLAYER_V_PLAYER_OFF_SEASON = "Player vs. Player (Off Season)", SL_PVP_SEASON_DESCRIPTION1 = "Fresh ratings.", SL_PVP_SEASON_DESCRIPTION2 = "New rewards.", ARENA = "Arena", PVP_TEAMTYPE = "%dv%d", NEW = "New",
    BATTLEGROUND_ENLISTMENT_BONUS = 241260, LE_FRAME_TUTORIAL_BRAWL = 40, LE_FRAME_TUTORIAL_PVP_SPECIAL_EVENT = 41, SL_START_SEASON = 30, MAX_PARTY_MEMBERS = 4,
}
for i, name in ipairs({ "Combatant", "Challenger", "Rival", "Duelist", "Elite", "Combatant II", "Challenger II", "Rival II" }) do
    M.STRINGS["PVP_RANK_" .. i .. "_NAME"] = name
    M.STRINGS["PVP_RANK_" .. i .. "_NEXT_RANK_DESC"] = "Reach " .. name .. "."
end

-- rating, season best, week best, season played, won, week played, won, last week, has won,
-- tier, rank, rounds: season played, won, week played, won
local function row(rating, tier, rank, more)
    local v = { rating, rating + 20, rating, 40, 22, 6, 4, 0, true, tier, rank, 0, 0, 0, 0 }
    for i, n in pairs(more or {}) do v[i] = n end
    return v
end

local function fresh(spec)
    local pays = { honor = 450 }
    local p = {
        random = { canQueue = true, bgID = 32, minLevel = 10, hasRandomWinToday = false }, epic = { canQueue = true, bgID = 901, minLevel = 80, hasRandomWinToday = false },
        brawl = { canQueue = true, name = "Arathi Blizzard", shortDescription = "Snow on the basin.", longDescription = "You can barely see.", minLevel = 90, groupsAllowed = true,
            crossFactionAllowed = false, timeLeftUntilNextChange = 0, brawlType = 2, minItemLevel = 0 },
        event = false, enlist = { false, false },
        pays = {
            GetRandomBGRewards = { pays.honor, 0, nil, { { id = CONQUEST, quantity = 30 } }, { validRoles = { "TANK" }, rewardItemID = 9001, rewardSpellID = 77 } },
            GetRandomEpicBGRewards = { 600, 0 }, GetArenaSkirmishRewards = { 200, 0 }, GetBrawlRewards = { 500, 0, { { id = 9002, name = "Brawler's Bag", texture = 7852000, quantity = 1 } } },
            GetRandomTrainingGroundBGRewards = { 150, 0 }, GetRandomTrainingGroundArenaRewards = { 90, 0 },
            GetRatedSoloShuffleRewards = { 0, 0, nil, { { id = CONQUEST, quantity = 25 } } }, GetRatedSoloRBGRewards = { 0, 0, nil, { { id = CONQUEST, quantity = 40 } } },
            GetArenaRewards = { 0, 0, nil, { { id = CONQUEST, quantity = 20 } } }, GetRatedBGRewards = { 0, 0, nil, { { id = CONQUEST, quantity = 60 } } },
        },
        grounds = {
            { name = "Random", isRandom = true, canEnter = true, battlegroundID = 32 },
            { name = "Warsong Gulch", icon = 460871, gameType = "Capture the Flag", maxPlayers = 10, battlegroundID = 2, canEnter = true, longDescription = "Two flags.", shortDescription = "Take the flag." },
            { name = "Arathi Basin", icon = 791650, gameType = "Resources", maxPlayers = 15, battlegroundID = 3, canEnter = true, longDescription = "Five bases." },
            { name = "Not yet", maxPlayers = 40, battlegroundID = 4, canEnter = false },
        },
        training = {
            { name = "Silvershard Mines", icon = 460871, gameType = "Escort", maxPlayers = 10, lfgDungeonID = 5001, longDescription = "Carts." },
            { name = "Nagrand Arena", gameType = "Arena", maxPlayers = 3, lfgDungeonID = 5002 }, { name = "Shut", lfgDungeonID = 5003, maxPlayers = 10 },
        },
        joinable = { [5001] = true, [5002] = true }, trainingOn = true, roles = { false, false, true },
        season = 42, types = { true, true, true, true },
        rated = { [7] = row(1840, 2, 312, { [2] = 1862, [3] = 1851, [12] = 210, [13] = 118, [14] = 54, [15] = 31 }), [9] = row(1622, 2), [1] = row(1455, 1), [2] = row(0, nil, nil, { [2] = 0, [3] = 0, [4] = 0, [5] = 0, [6] = 0, [7] = 0 }),
            [4] = row(0, nil, nil, { [2] = 0, [3] = 0, [4] = 0, [5] = 0, [6] = 0, [7] = 0 }) },
        best = { 2, 3 }, gear = 700, partyGear = { 690, "Alt" }, needs = { shuffle = 640, blitz = 640 }, conquest = { 4300, 2150 }, weekly = false,
        honor = { 87, 5200, 8800 }, watching = false, queues = {}, newSeason = 42, levels = {}, seen = { [40] = true, [41] = true }, spec = 3,
        achieved = {}, form = "bonus",
    }
    for k, v in pairs(spec or {}) do p[k] = v end
    return p
end

local PAYS = { "GetRandomBGRewards", "GetRandomEpicBGRewards", "GetArenaSkirmishRewards", "GetBrawlRewards", "GetRandomTrainingGroundBGRewards", "GetRandomTrainingGroundArenaRewards",
    "GetRatedSoloShuffleRewards", "GetRatedSoloRBGRewards", "GetArenaRewards", "GetRatedBGRewards" }

local function api(LR)
    local function P() return LR.pvp end
    local function record(kind, ...) if LR.state then table.insert(LR.state.calls, { kind = kind, args = { ... } }) end end
    local A = {}
    function A.JoinRatedBattlefield() if stub.SecureOnly("JoinRatedBattlefield()") then record("JoinRatedBattlefield") end end
    function A.JoinSkirmish(id) if stub.HardwareOnly("JoinSkirmish()") then record("JoinSkirmish", id) end end
    function A.SetPVPRoles(t, h, d) P().roles = { t, h, d }; record("SetPVPRoles", t, h, d); stub.FireEvent("PVP_ROLE_UPDATE") end
    function A.GetPVPRoles() return unpack(P().roles, 1, 3) end
    function A.RequestPVPOptionsEnabled() record("RequestPVPOptionsEnabled"); stub.FireEvent("PVP_TYPES_ENABLED", false, unpack(P().types, 1, 4)) end
    function A.RequestRatedInfo() record("RequestRatedInfo") end
    function A.RequestPVPRewards() record("RequestPVPRewards") end
    function A.RequestRandomBattlegroundInstanceInfo() record("RequestRandomBattlegroundInstanceInfo") end
    function A.GetNumBattlegroundTypes() return #P().grounds end
    function A.GetPersonalRatedInfo(i) return unpack(P().rated[i], 1, 15) end
    function A.GetCurrentArenaSeason() return P().season end
    function A.GetMaxBattlefieldID() return 3 end
    function A.GetBattlefieldStatus(i)
        local q = P().queues[i]
        if not q then return "none" end
        return q[1], q[2], 0, false, q[4]
    end
    function A.GetBattlefieldTimeWaited(i) return P().queues[i] and P().queues[i][3] * 1000 or 0 end
    function A.UnitHonor() return P().honor[2] end
    function A.UnitHonorMax() return P().honor[3] end
    function A.UnitHonorLevel() return P().honor[1] end
    function A.IsWatchingHonorAsXP() return P().watching end
    function A.SetWatchingHonorAsXP(on) P().watching = on end
    function A.GetAverageItemLevel() return 710, 705, P().gear end
    function A.GetMaxLevelForLatestExpansion() return 90 end
    function A.GetPvpRatingLink(name) return "|Hpvprating:" .. name .. "|h[Rating]|h" end
    function A.UnitIsConnected(u) return u ~= P().offline end
    function A.GetAchievementInfo(id)
        return id, "Achievement " .. id, 10, P().achieved[id] == true, 1, 1, 26, "Words " .. id, 0, 460867, id == 88 and "Title: Honored" or "Prestige mount"
    end
    function A.GetAchievementNumCriteria() return 1 end
    function A.GetAchievementCriteriaInfo(id) return "Win 50 games in the 3v3 bracket", 0, P().achieved[id] == true, 18, 50 end
    function A.GetSpecializationInfoForClassID(class, i) return i, "Spec" .. i, "", 1, ({ "TANK", "HEALER", "DAMAGER" })[i] end
    A.StatusTrackingBarManager = { UpdateBarsShown = function() record("UpdateBarsShown") end }
    A.PartyUtil = { GetMinLevel = function() return P().minLevel or LR.state.level end }
    A.PlayerUtil = setmetatable({ GetSpecNameBySpecID = function(id) return id == M.SPEC and "Mistweaver" or nil end, GetSpecName = function() return "Mistweaver" end }, { __index = LR.realPlayerUtil })
    A.C_WeeklyRewards = { GetConquestWeeklyProgress = function() return { progress = P().conquest[2], maxProgress = P().conquest[1], displayType = P().weekly and 1 or 2 } end }
    return A
end

function M.Names(names)
    for k in pairs(M.STRINGS) do names[#names + 1] = k end
    for k in pairs(api({})) do names[#names + 1] = k end
    for _, k in ipairs({ "SLASH_CLICK1", "C_CurrencyInfo", "C_SpecializationInfo", "C_PartyInfo", "C_AchievementInfo", "C_Reputation", "C_Spell", "C_Item", "Constants",
        "HonorFrameQueueButton", "ConquestJoinButton", "PVEFrameTab2", "LFDMicroButton", "IsLFGDungeonJoinable", "UnitLevel", "IsModifiedClick" }) do names[#names + 1] = k end
end

local function over(name, t) _G[name] = setmetatable(t, { __index = _G[name] }) end

function M.Fill(LR, spec)
    LR.realPlayerUtil = _G.PlayerUtil
    LR.pvp = fresh(spec)
    local function P() return LR.pvp end
    local function record(kind, ...) table.insert(LR.state.calls, { kind = kind, args = { ... } }) end
    for k, v in pairs(M.STRINGS) do if _G[k] == nil then _G[k] = v end end   -- the dungeon queue's words stay
    for k, v in pairs(api(LR)) do _G[k] = v end
    Enum.BrawlType = { None = 0, Battleground = 1, Arena = 2, LFG = 3, SoloShuffle = 4, SoloRbg = 5 }
    Enum.ConquestProgressBarDisplayType = { FirstChest = 0, AdditionalChest = 1, Seasonal = 2 }
    Enum.AvgItemLevelCategories = { Base = 0, EquippedBase = 1, EquippedEffective = 2, PvP = 3 }
    local C = _G.C_PvP
    for _, name in ipairs(PAYS) do C[name] = function() return unpack(P().pays[name] or { 0, 0 }, 1, 5) end end
    C.JoinBattlefield = function(id) if stub.SecureOnly("C_PvP.JoinBattlefield()") then record("JoinBattlefield", id) end end
    C.JoinBrawl = function(special) if stub.HardwareOnly("C_PvP.JoinBrawl()") then record("JoinBrawl", special) end end
    for _, name in ipairs({ "JoinRandomTrainingGroundBG", "JoinRandomTrainingGroundArena", "JoinTrainingGround" }) do
        C[name] = function(id) if stub.HardwareOnly("C_PvP." .. name .. "()") then record(name, id) end end
    end
    C.GetUIDisplaySeason = function() return 2 end
    C.GetRandomBGInfo = function() return P().random end
    C.GetRandomEpicBGInfo = function() return P().epic end
    C.GetAvailableBrawlInfo = function() return P().brawl or nil end
    C.GetSpecialEventBrawlInfo = function() return P().event or nil end
    C.IsBattlegroundEnlistmentBonusActive = function() return unpack(P().enlist, 1, 2) end
    C.GetBattlegroundInfo = function(i) return P().grounds[i] end
    C.GetTrainingGrounds = function() return P().training end
    C.AreTrainingGroundsEnabled = function() return P().trainingOn end
    C.GetSkirmishInfo = function() return { minPlayers = P().skirmishMin or 0, maxPlayers = 3 } end
    C.GetPvpTierInfo = function(id) return id and { pvpTierEnum = id, tierIconID = 2023600 + id } or nil end
    C.GetSeasonBestInfo = function() return unpack(P().best, 1, 2) end
    C.GetRewardItemLevelsByTierEnum = function(n) return 700 + n, 710 + n end
    C.GetRatedSoloShuffleMinItemLevel = function() return P().needs.shuffle end
    C.GetRatedSoloRBGMinItemLevel = function() return P().needs.blitz end
    C.GetPersonalRatedSoloShuffleSpecStats = function() return { weeklyMostPlayedSpecID = M.SPEC, weeklyMostPlayedSpecRounds = 54, seasonMostPlayedSpecID = M.SPEC, seasonMostPlayedSpecRounds = 190 } end
    C.GetPersonalRatedBGBlitzSpecStats = function() return { weeklyMostPlayedSpecID = 0, weeklyMostPlayedSpecGames = 0, seasonMostPlayedSpecID = M.SPEC, seasonMostPlayedSpecGames = 12 } end
    C.GetNextHonorLevelForReward = function(l) return l < 90 and 90 or nil end
    C.GetHonorRewardInfo = function() return { honorLevelName = "", badgeFileDataID = 1, achievementRewardedID = 88 } end
    C.GetPVPSeasonRewardAchievementID = function() return P().reward ~= false and 100 or nil end
    over("C_AchievementInfo", { GetSupercedingAchievements = function(id) return id < 102 and { id + 1 } or {} end, GetRewardItemID = function() return 9003 end })
    over("Constants", { CurrencyConsts = { HONOR_CURRENCY_ID = HONOR, CONQUEST_CURRENCY_ID = CONQUEST, ECHOES_OF_NYALOTHA_CURRENCY_ID = 1803 } })
    local money = { [HONOR] = { "Honor", 791650, 2 }, [CONQUEST] = { "Conquest", 460867, 4 }, [1803] = { "Echoes", 1, 3 }, [55] = { "Relic", 7852000, 6 } }
    Enum.ItemQuality = Enum.ItemQuality or {}
    Enum.ItemQuality.Artifact = Enum.ItemQuality.Artifact or 6
    over("C_CurrencyInfo", { GetCurrencyInfo = function(id)
        local m = money[id]
        if not m then return nil end
        return { name = m[1], iconFileID = m[2], quality = m[3], quantity = 0, maxQuantity = id == CONQUEST and P().conquest[1] or 0, totalEarned = id == CONQUEST and P().conquest[2] or 0 }
    end, GetCurrencyLink = function(id) return "|Hcurrency:" .. id .. "|h[" .. money[id][1] .. "]|h" end })
    local items = { [9001] = "Bonus bag for tanks", [9002] = "Brawler's Bag", [9003] = "Reins of the Vicious Wolf" }
    over("C_Item", { GetItemNameByID = function(id) return items[id] end, GetItemIconByID = function() return 7852000 end, GetItemQualityByID = function() return 4 end,
        GetItemQualityColor = function(q) local c = ({ { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } })[q] or { 1, 1, 1 } return c[1], c[2], c[3] end,
        GetItemInfo = function(id) return items[id], "|Hitem:" .. id .. "|h[" .. tostring(items[id]) .. "]|h" end })
    over("C_Spell", { GetSpellName = function(id) return id == 241260 and "Enlistment Bonus" or nil end, GetSpellDescription = function(id) return id == 241260 and "Fifty percent more honor." or "Tanks are needed." end,
        GetSpellTexture = function() return 460871 end })
    over("C_SpecializationInfo", { GetNumSpecializationsForClassID = function() return P().spec end, GetSpecialization = function() return not P().nospec and 1 or nil end })
    over("C_PartyInfo", { GetMinItemLevel = function() return unpack(P().partyGear) end })
    over("C_Reputation", { SetWatchedFactionByIndex = function(i) record("SetWatchedFactionByIndex", i) end })
    over("GameRulesUtil", { IsPlayerAtEffectiveMaxLevel = function() return LR.state.level >= 90 end })
    local joinable = _G.IsLFGDungeonJoinable
    _G.IsLFGDungeonJoinable = function(id) if id and id > 5000 then return true, P().joinable[id] == true end return joinable(id) end
    local level = _G.UnitLevel
    _G.UnitLevel = function(u) if u ~= "player" and (P().levels[u] or u:find("^party") or u:find("^raid")) then return P().levels[u] or 90 end return level(u) end
    -- The game's own globals of these names (CVarUtil.lua) call C_CVar.
    local cvar, old = setmetatable({}, { __index = _G.C_CVar }), _G.C_CVar
    local mine = { [40] = true, [41] = true }
    cvar.GetCVar = function(name) if name == "newPvpSeason" then return tostring(P().newSeason) end return old.GetCVar(name) end
    cvar.SetCVar = function(name, v) if name == "newPvpSeason" then P().newSeason = tonumber(v) return true end return old.SetCVar(name, v) end
    cvar.GetCVarBitfield = function(name, bit) if name == "closedInfoFrames" and mine[bit] then return P().seen[bit] == true end return old.GetCVarBitfield(name, bit) end
    cvar.SetCVarBitfield = function(name, bit, on) if name == "closedInfoFrames" and mine[bit] then P().seen[bit] = on return true end return old.SetCVarBitfield(name, bit, on) end
    _G.C_CVar = cvar
    local tip = _G.GameTooltip
    function tip:SetPvpBrawl(special) self:SetText(special and "Event: " .. P().event.name or "Brawl: " .. (P().brawl and P().brawl.name or "")) end
    tip.SetItemByID = tip.SetItemByID or function(self, id) self:SetText(items[id]) end
    tip.SetCurrencyByID = tip.SetCurrencyByID or function(self, id) self:SetText(money[id][1]) end
    -- /click (SlashCommands.lua): the frame of that name, a secure button through its template.
    _G.SLASH_CLICK1 = "/click"
    local before = SlashCmdList.CLICK
    SlashCmdList.CLICK = function(name)
        local b = _G[name]
        if not b then return end
        if b:GetAttribute("type") then return stub.SecureClick(b, "LeftButton", false) end
        if b:IsEnabled() then b:Click() end
    end
    stub.onReset[#stub.onReset + 1] = function() SlashCmdList.CLICK = before end
    local tab, micro = CreateFrame("Button", "PVEFrameTab2", UIParent), CreateFrame("Button", "LFDMicroButton", UIParent)
    tab:SetScript("OnClick", function() LR.Call("PVEFrame_ShowFrame", "PVPUIFrame") end)
    micro:SetScript("OnClick", function() LR.Call("ToggleGroupFinderFrame") end)
end

-- The page's own buttons, made when the game loads Blizzard_PVPUI.
function M.Page(LR)
    local function P() return LR.pvp end
    LR.pvpLoads = (LR.pvpLoads or 0) + 1
    if (stub.inSecure or 0) == 0 and not LR.game.running then LR.loadedByUs = true end
    local h = HonorFrame
    h.type = P().form
    h.QueueButton = CreateFrame("Button", "HonorFrameQueueButton", h)
    h.SpecificScrollBox = { rows = {}, FindFrameByPredicate = function(self, fn) for _, b in ipairs(self.rows) do if fn(b) then return b end end end }
    local function check()
        local pick = h.type == "bonus" and h.BonusFrame.selectedButton or h.type == "specific" and h.SpecificScrollBox.selectionID
        h.QueueButton:SetEnabled(pick ~= nil and pick ~= false)
    end
    local function mode(key, get)
        local b = CreateFrame("Button", nil, h)
        b:SetScript("OnClick", function(self) local i = get(); self.canQueue, self.bgID = i.canQueue, i.bgID; h.BonusFrame.selectedButton = self; check() end)
        h.BonusFrame[key] = b
    end
    mode("RandomBGButton", function() return P().random end); mode("RandomEpicBGButton", function() return P().epic end)
    for _, g in ipairs(P().grounds) do
        if g.canEnter and not g.isRandom then
            local b = CreateFrame("Button", nil, h)
            b.bgID = g.battlegroundID
            b:SetScript("OnClick", function(self) h.SpecificScrollBox.selectionID = self.bgID; check() end)
            table.insert(h.SpecificScrollBox.rows, b)
        end
    end
    check()
    h.QueueButton:SetScript("OnClick", function()
        if h.type == "specific" then C_PvP.JoinBattlefield(h.SpecificScrollBox.selectionID) else C_PvP.JoinBattlefield(h.BonusFrame.selectedButton.bgID) end
    end)
    _G.HonorFrameSpecificList_FindAndSelectBattleground = function(id) h.SpecificScrollBox.selectionID = id end
    PVPQueueFrame.CategoryButton1 = CreateFrame("Button", nil, PVPQueueFrame)
    PVPQueueFrame.CategoryButton1:SetScript("OnClick", function() LR.Call("PVEFrame_ShowFrame", "PVPUIFrame", HonorFrame) end)
    local c = ConquestFrame
    c.JoinButton = CreateFrame("Button", "ConquestJoinButton", c)
    c.JoinButton:Disable()
    local calls = { RatedSoloShuffle = function() JoinRatedSoloShuffle() end, RatedBGBlitz = function() C_PvP.JoinRatedBGBlitz() end, Arena2v2 = function() JoinArena() end,
        Arena3v3 = function() JoinArena() end, RatedBG = function() JoinRatedBattlefield() end }
    for key, call in pairs(calls) do
        local b = CreateFrame("Button", nil, c)
        b:Disable()
        b:SetScript("OnClick", function(self) c.selectedButton = self; c.JoinButton:Enable() end)
        b.call, c[key] = call, b
    end
    c.JoinButton:SetScript("OnClick", function() c.selectedButton.call() end)
    c:RegisterEvent("PVP_TYPES_ENABLED")
    c:SetScript("OnEvent", function(_, _, _, rbg, arenas, shuffle, blitz)
        c.RatedBG:SetEnabled(rbg); c.Arena2v2:SetEnabled(arenas); c.Arena3v3:SetEnabled(arenas); c.RatedSoloShuffle:SetEnabled(shuffle); c.RatedBGBlitz:SetEnabled(blitz)
    end)
end

-- The states the pictures of the pages show (tools/snap.lua).
function M.Sample(arg)
    if arg == "pvpclosed" then return { brawl = { canQueue = false, timeLeftUntilNextChange = 259200 }, epic = { canQueue = false, minLevel = 95 }, conquest = { 4300, 4300 } } end
    if arg == "ratedoff" then return { types = { false, false, false, false } } end
    if arg == "ratednew" then return { newSeason = 41 } end
    return nil
end

return M
