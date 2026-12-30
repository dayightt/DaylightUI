-- PvP as retail's group finder reads it: the modes, the rated brackets, the training
-- grounds, what each pays, the season, your honor and conquest, and why a button is off.
-- The game's own PvP page works these out from its buttons, and it is only loaded when it
-- opens, so everything here asks the client instead.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style, Tips = DUI.Style, DUI.Tips
local Parts = DUI.Win.Parts
local Retail = DUI.Lfg.Retail
local Queue = Retail.Queue

local Pvp = { UNKNOWN = "Interface\\PVPFrame\\RandomPVPIcon" }
Retail.Pvp = Pvp

local function ask(space, name, ...)
    local t = _G[space]
    local fn = type(t) == "table" and t[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = DUI.SafeReturn(fn, ...)
    if ok then return a, b, c end
end
local function global(name, ...)
    local fn = _G[name]
    if type(fn) == "function" then return fn(...) end
end
local function words(text) return type(text) == "string" and text ~= "" and text or nil end
local function listOf(v) return type(v) == "table" and v or {} end

local function inGroup() return global("IsInGroup", _G.LE_PARTY_CATEGORY_HOME or 1) == true end
local function leads() return UnitIsGroupLeader("player", _G.LE_PARTY_CATEGORY_HOME or 1) == true end
local function size() return global("GetNumGroupMembers") or 0 end
local function lowest() return ask("PartyUtil", "GetMinLevel") or UnitLevel("player") end
local function top() return global("GetMaxLevelForPlayerExpansion") or UnitLevel("player") end
local function gear() return select(3, global("GetAverageItemLevel")) or 0 end
local function partyGear() return ask("C_PartyInfo", "GetMinItemLevel", Enum.AvgItemLevelCategories and Enum.AvgItemLevelCategories.PvP) end

-- Asking ---------------------------------------------------------------------------

-- The game's page asks for these when it opens, and it never opens while this window
-- stands in for it.
function Pvp.Ask()
    for _, name in ipairs({ "RequestPVPRewards", "RequestRandomBattlegroundInstanceInfo", "RequestRatedInfo", "RequestPVPOptionsEnabled" }) do global(name) end
end

-- Asked for once each: one the client can't find would answer and be asked for forever.
local loading = {}
local function fetch(space, name, id)
    if loading[name .. id] then return end
    loading[name .. id] = true
    ask(space, name, id)
end
function Pvp.Awaits(id) return loading["RequestLoadItemDataByID" .. tostring(id)] ~= nil end

-- Rewards ----------------------------------------------------------------------------

local function currency(id, count)
    local info = ask("C_CurrencyInfo", "GetCurrencyInfo", id)
    if type(info) ~= "table" then return nil end
    local r = { name = info.name, icon = info.iconFileID, quality = info.quality, count = count, currency = id }
    if Enum.ItemQuality and info.quality == Enum.ItemQuality.Artifact then
        local n
        r.name, r.icon, n, r.quality = CurrencyContainerUtil.GetCurrencyContainerInfo(id, count, r.name, r.icon, r.quality)
        r.count = n or 1
    end
    local c = global("GetColorForCurrencyReward", id, count)
    r.over = type(c) == "table" and type(c.r) == "number" and c.r > 0.9 and c.g < 0.5
    r.link = function() return (ask("C_CurrencyInfo", "GetCurrencyLink", id, count)) end
    r.tip = function(tip) tip:SetCurrencyByID(id, count) end
    return r
end

local function item(id, name, icon, count)
    local quality = ask("C_Item", "GetItemQualityByID", id)
    if quality == nil then fetch("C_Item", "RequestLoadItemDataByID", id) end
    return { name = words(name) or ask("C_Item", "GetItemNameByID", id), icon = icon or ask("C_Item", "GetItemIconByID", id), quality = quality,
        count = count or 1, item = id,
        link = function() return (select(2, ask("C_Item", "GetItemInfo", id))) end,
        tip = function(tip) tip:SetItemByID(id) end }
end

-- What a mode pays: a list the card draws, with short = the bonus for roles few people
-- queue as. Honor is only paid while there is no experience to earn.
function Pvp.Rewards(name, ...)
    local out = { money = 0, xp = 0 }
    local fn = type(C_PvP) == "table" and C_PvP[name]
    if type(fn) ~= "function" then return out end
    local ok, honor, xp, items, currencies, short = DUI.SafeReturn(fn, ...)
    if not ok then return out end
    local C = Constants and Constants.CurrencyConsts or {}
    if (xp or 0) > 0 then out.xp = xp
    elseif (honor or 0) > 0 and C.HONOR_CURRENCY_ID then out[1] = currency(C.HONOR_CURRENCY_ID, honor) end
    currencies = listOf(currencies)
    for _, r in ipairs(currencies) do
        if r.id ~= C.ECHOES_OF_NYALOTHA_CURRENCY_ID or #currencies == 1 then out[#out + 1] = currency(r.id, r.quantity) end
    end
    for _, r in ipairs(listOf(items)) do out[#out + 1] = item(r.id, r.name, r.texture, r.quantity) end
    if type(short) == "table" and type(short.validRoles) == "table" then
        out.short = { item = short.rewardItemID, spell = short.rewardSpellID }
        for _, role in ipairs(short.validRoles) do out.short[role] = true end
    end
    return out
end

local function spellText(id)
    local text = words((ask("C_Spell", "GetSpellDescription", id)))
    if not text then fetch("C_Spell", "RequestLoadSpellData", id) end
    return text
end

-- One of your class's specs has a role that is short, whatever spec you are in.
local function mine(short)
    local class = select(3, UnitClass("player"))
    for i = 1, ask("C_SpecializationInfo", "GetNumSpecializationsForClassID", class) or 0 do
        if short[select(5, GetSpecializationInfoForClassID(class, i)) or ""] then return true end
    end
    return false
end

-- The extra a mode pays now: { title, reward, text, icon } or nil. The two never run
-- together in the game's own window either.
local ENLISTMENT = 241260
function Pvp.Bonus(rewards, enlisted)
    if enlisted then
        local id = _G.BATTLEGROUND_ENLISTMENT_BONUS or ENLISTMENT
        return { title = ask("C_Spell", "GetSpellName", id) or L["Bonus"], text = spellText(id), icon = ask("C_Spell", "GetSpellTexture", id) }
    end
    local short = rewards and rewards.short
    if not short or not mine(short) then return nil end
    local names = {}
    for _, role in ipairs(Queue.ROLES) do if short[role] then names[#names + 1] = Retail.RoleName(role) end end
    local r = short.item and item(short.item)
    return { title = string.format(L["%s bonus"], table.concat(names, ", ")), reward = r, text = short.spell and spellText(short.spell),
        icon = r and r.icon, hover = _G.BATTLEGROUND_HOLIDAY }
end

-- Quick Match ----------------------------------------------------------------------------

local function plunder() return ask("C_LobbyMatchmakerInfo", "IsInQueue") == true end
-- Signed up for a group, or listing one: the server takes no PvP queue then.
local function listed()
    if Retail.Groups.Out() > 0 then return CANNOT_DO_THIS_WITH_LFGLIST_APP or L["You signed up for a group."] end
    if Retail.Data.Listed() then return CANNOT_DO_THIS_WHILE_LFGLIST_LISTED or L["You are listing a group."] end
end
function Pvp.JoinText() return inGroup() and (BATTLEFIELD_GROUP_JOIN or L["Join as group"]) or BATTLEFIELD_JOIN or L["Join battle"] end

local function levelText(level) return string.format(UNLOCKS_AT_LEVEL or L["Unlocks at level %d"], level) end
local function textTip(title, text)
    return function()
        Tips.Title(title)
        if words(text) then Tips.Text(text) end
    end
end

local function random(m, info, enlisted)
    info = type(info) == "table" and info or {}
    m.open, m.level, m.bg = info.canQueue == true, info.minLevel, info.bgID
    m.dim = not m.open
    if m.dim then
        if m.level and lowest() < m.level then m.sub = levelText(m.level) end
        m.state, m.ink = L["Locked@@not available"], "OFF"
    elseif info.hasRandomWinToday then m.state, m.ink = L["Done today"], "LABEL"
    else m.state, m.ink = L["First win waiting"], "GOOD" end
    m.bonus = Pvp.Bonus(m.rewards, enlisted)
    return m
end

local function tutorial(bit) return bit ~= nil and ask("C_CVar", "GetCVarBitfield", "closedInfoFrames", bit) == false end
local function brawl(m, info, enlisted, level, seen)
    m.info, m.level = info, level
    m.running = info ~= nil and info.canQueue == true
    m.open = m.running and level ~= nil and (m.special and lowest() >= level or not m.special and lowest() == level)
    m.dim = not m.open
    if m.running then
        m.name = info.name
        m.sub = words(info.shortDescription) or L["This week's rules"]
        if not info.shouldHideRewardIcon then
            m.rewards = Pvp.Rewards("GetBrawlRewards", info.brawlType)
            m.bonus = Pvp.Bonus(m.rewards, enlisted)
        end
        if m.dim then
            if lowest() < (level or 0) then m.sub = levelText(level) end
            m.state, m.ink = L["Locked@@not available"], "OFF"
        elseif tutorial(seen) then m.state, m.ink, m.seen = NEW or L["New"], "pop", seen end
    else
        local left = info and info.timeLeftUntilNextChange or 0
        m.sub = left > 0 and not m.special and string.format(L["Next brawl opens in %s"], SecondsToTime(left, false, false, 1)) or L["No brawl right now"]
        m.state, m.ink = L["Closed"], "OFF"
    end
    m.tip = function(tip) if m.special then tip:SetPvpBrawl(true) else tip:SetPvpBrawl() end end
    return m
end

function Pvp.Modes()
    local bgBonus, brawlBonus = ask("C_PvP", "IsBattlegroundEnlistmentBonusActive")
    local out = {}
    out[1] = random({ id = "random", name = BONUS_BUTTON_RANDOM_BG_TITLE or L["Random Battleground"], sub = L["Pays the first win of the day"], icon = 460871,
        rewards = Pvp.Rewards("GetRandomBGRewards"), words = BONUS_BUTTON_RANDOM_BG_DESC, press = "RandomBGButton" },
        ask("C_PvP", "GetRandomBGInfo"), bgBonus == true)
    out[2] = random({ id = "epic", name = BONUS_BUTTON_RANDOM_LARGE_BG_TITLE or L["Random Epic Battleground"], sub = L["Large battles"], icon = 791650,
        rewards = Pvp.Rewards("GetRandomEpicBGRewards"), words = BONUS_BUTTON_RANDOM_LARGE_BG_DESC, press = "RandomEpicBGButton" },
        ask("C_PvP", "GetRandomEpicBGInfo"), false)
    local pays = Pvp.Rewards("GetArenaSkirmishRewards")
    out[3] = { id = "skirmish", name = SKIRMISH or L["Arena Skirmish"], sub = L["2 or 3 players, unrated"], icon = 460867, open = true, arena = 4,
        rewards = pays, bonus = Pvp.Bonus(pays, false), words = BONUS_BUTTON_SKIRMISH_DESC,
        join = function() JoinSkirmish(4) end }
    for _, m in ipairs(out) do m.tip = textTip(m.name, m.words) end
    out[4] = brawl({ id = "brawl", name = L["Brawl of the week"], icon = 7852000, brawl = true, join = function() C_PvP.JoinBrawl() end },
        ask("C_PvP", "GetAvailableBrawlInfo"), brawlBonus == true, top(), _G.LE_FRAME_TUTORIAL_BRAWL)
    local event = ask("C_PvP", "GetSpecialEventBrawlInfo")
    if event then
        out[5] = brawl({ id = "event", name = event.name, icon = 7852000, brawl = true, special = true, join = function() C_PvP.JoinBrawl(true) end },
            event, brawlBonus == true, event.minLevel, _G.LE_FRAME_TUTORIAL_PVP_SPECIAL_EVENT)
    end
    return out
end
function Pvp.Seen(m) if m.seen then ask("C_CVar", "SetCVarBitfield", "closedInfoFrames", m.seen, true) end end

local function teams(n) return n and string.format(PVP_TEAMTYPE or "%dv%d", n, n) or nil end
local function ground(b, id)
    local kind = {}
    for _, text in ipairs({ teams(b.maxPlayers) or "", b.gameType or "" }) do if text ~= "" then kind[#kind + 1] = text end end
    return { id = id, name = b.name, sub = table.concat(kind, "  ·  "), icon = b.icon or Pvp.UNKNOWN, open = true, words = words(b.longDescription),
        short = words(b.shortDescription), tip = textTip(b.name, b.longDescription) }
end

-- Every single battleground you can enter.
function Pvp.Grounds()
    local out = {}
    for i = 1, global("GetNumBattlegroundTypes") or 0 do
        local b = ask("C_PvP", "GetBattlegroundInfo", i)
        if b and b.name and b.canEnter and not b.isRandom then
            local m = ground(b, b.battlegroundID)
            m.single = true
            out[#out + 1] = m
        end
    end
    return out
end

-- Below this level only single battlegrounds can be picked.
function Pvp.RandomLevel()
    local info = ask("C_PvP", "GetRandomBGInfo")
    local level = info and info.minLevel
    return level and UnitLevel("player") < level and level or nil
end

local function skirmishSize(id)
    local info, n = ask("C_PvP", "GetSkirmishInfo", id), size()
    if not info then return nil end
    if n > info.maxPlayers then return string.format(PVP_ARENA_NEED_LESS or L["%d players too many."], n - info.maxPlayers) end
    if n < info.minPlayers then return string.format(PVP_ARENA_NEED_MORE or L["You need %d more players."], info.minPlayers - n) end
end

local function brawlOff(m)
    local info = m.info
    if not m.running then return BRAWL_CLOSED or L["No brawl right now"] end
    if not m.open then
        if inGroup() then return string.format(QUEUE_UNAVAILABLE_PARTY_MIN_LEVEL or L["Everyone has to be level %d."], m.level) end
        return INSTANCE_UNAVAILABLE_SELF_LEVEL_TOO_LOW or levelText(m.level)
    end
    local needs = Enum.BrawlType and info.brawlType == Enum.BrawlType.SoloRbg and info.minItemLevel or nil
    if needs and gear() < needs then return string.format(INSTANCE_UNAVAILABLE_SELF_PVP_GEAR_TOO_LOW or L["You need PvP item level %d, yours is %d."], needs, gear()) end
    if not inGroup() then return nil end
    if needs and info.groupsAllowed and leads() then
        local least, who = partyGear()
        if least and least < needs then return string.format(INSTANCE_UNAVAILABLE_OTHER_GEAR_TOO_LOW or "%s: %d / %d", who or "", needs, least) end
    end
    if not info.groupsAllowed then return SOLO_BRAWL_CANT_QUEUE or L["Only on your own."] end
end

-- Why the button is off, in the game's order: "" when it has no words for it, nil when it
-- is on.
function Pvp.QuickOff(m)
    if plunder() then return WOW_LABS_CANNOT_ENTER_NON_PLUNDER_QUEUE or "" end
    if not m then return L["Pick a battleground first."] end
    local why = m.arena and skirmishSize(m.arena) or m.brawl and brawlOff(m) or nil
    if not why and not m.open then return m.level and lowest() < m.level and levelText(m.level) or "" end
    why = why or listed()
    if why then return why end
    if inGroup() then
        if not leads() then return ERR_NOT_LEADER end
        if m.brawl and not m.info.crossFactionAllowed and ask("C_PartyInfo", "IsCrossFactionParty") == true then return CROSS_FACTION_PVP_ERROR end
    end
end

-- Training Grounds -------------------------------------------------------------------------

function Pvp.TrainingModes()
    local function mode(id, name, text, icon, pays, call)
        return { id = id, name = name, sub = text, words = text, icon = icon, open = true, rewards = Pvp.Rewards(pays), tip = textTip(name, text),
            join = function() C_PvP[call]() end }
    end
    return {
        mode("trainbg", RANDOM_TRAINING_GROUNDS_BATTLEGROUNDS_LABEL or L["Random battleground"], BONUS_BUTTON_RANDOM_TRAINING_GROUND_DESC or L["Any battleground, against computer players"],
            460871, "GetRandomTrainingGroundBGRewards", "JoinRandomTrainingGroundBG"),
        mode("trainarena", RANDOM_TRAINING_GROUNDS_ARENAS_LABEL or L["Random arena"], RANDOM_TRAINING_GROUNDS_ARENA_DESC or L["Any arena, against computer players"],
            791650, "GetRandomTrainingGroundArenaRewards", "JoinRandomTrainingGroundArena"),
    }
end

function Pvp.TrainingGrounds()
    local out = {}
    for _, b in ipairs(listOf(ask("C_PvP", "GetTrainingGrounds"))) do
        if not b.isRandom and (select(2, global("IsLFGDungeonJoinable", b.lfgDungeonID))) then
            local id = b.lfgDungeonID
            local m = ground(b, id)
            m.join = function() C_PvP.JoinTrainingGround(id) end
            out[#out + 1] = m
        end
    end
    return out
end

function Pvp.TrainingOff(m)
    if ask("C_PvP", "AreTrainingGroundsEnabled") == false then return ERR_PVP_TRAINING_GROUNDS_DISABLED or L["Training Grounds are closed right now."] end
    if inGroup() and not leads() then return ERR_NOT_LEADER end
    if plunder() then return WOW_LABS_CANNOT_ENTER_NON_PLUNDER_QUEUE or "" end
    return listed() or not m and L["Pick a battleground first."] or nil
end

-- Roles --------------------------------------------------------------------------------------

-- One choice for all three pages, apart from the dungeons'. short: the picked mode's.
function Pvp.Roles(short)
    local saved = { global("GetPVPRoles") }
    local can = { ask("C_LFGList", "GetAvailableRoles") }
    local class = { true, true, true }
    if type(UnitGetAvailableRoles) == "function" then class = { UnitGetAvailableRoles("player") } end
    local out = {}
    for i, role in ipairs(Queue.ROLES) do
        local able = can[i] == true
        out[role] = { role = role, can = able, class = class[i] == true, on = able and saved[i] == true, works = 1, of = 1, why = {},
            coin = short and short[role] and 1 or nil, pulse = able }
    end
    return out
end
function Pvp.SetRole(which, on)
    local state = Pvp.Roles()
    state[which].on = on
    SetPVPRoles(state.TANK.on, state.HEALER.on, state.DAMAGER.on)
    Retail.Dungeons.Changed()
end

-- The season ------------------------------------------------------------------------------------

-- What the server lets you queue for, once it has answered.
local types
DUI.RegisterEvent("PVP_TYPES_ENABLED", function(_, _, grounds, arenas, shuffle, blitz)
    types = { grounds = grounds == true, arenas = arenas == true, shuffle = shuffle == true, blitz = blitz == true }
end)
function Pvp.Types() return types end

-- "on", "off" (between seasons, unrated), "before" (a new one is coming), "closed".
function Pvp.Season()
    local shut = types ~= nil and not (types.grounds or types.arenas or types.shuffle or types.blitz)
    if (global("GetCurrentArenaSeason") or 0) == 0 then return shut and "before" or "off" end
    return shut and "closed" or "on"
end
local function seasonRuns()
    local s = Pvp.Season()
    return s == "on" or s == "off"
end

-- "Player vs. Player (Midnight Season 1)", as the game's window is called on these pages.
function Pvp.SeasonTitle()
    local season = Pvp.Season()
    if season == "before" then return PLAYER_V_PLAYER_PRE_SEASON end
    if season == "off" then return PLAYER_V_PLAYER_OFF_SEASON end
    local n = ask("C_PvP", "GetUIDisplaySeason")
    return type(n) == "number" and PLAYER_V_PLAYER_SEASON and string.format(PLAYER_V_PLAYER_SEASON, n) or nil
end

-- A season you haven't seen yet: the game says so once.
function Pvp.NewSeason()
    local season, first = global("GetCurrentArenaSeason") or 0, _G.SL_START_SEASON or 30
    local seen = tonumber(ask("C_CVar", "GetCVar", "newPvpSeason") or "")
    return season >= first and seen ~= nil and seen < season
end
function Pvp.SeasonSeen() ask("C_CVar", "SetCVar", "newPvpSeason", tostring(GetCurrentArenaSeason())) end

-- { have, most, locked, idle, full, weekly } or nil while there is no cap.
function Pvp.Conquest()
    local id = Constants and Constants.CurrencyConsts and Constants.CurrencyConsts.CONQUEST_CURRENCY_ID
    local info = id and ask("C_CurrencyInfo", "GetCurrencyInfo", id)
    if not info or (info.maxQuantity or 0) <= 0 then return nil end
    local out = { most = info.maxQuantity, have = math.min(info.totalEarned or 0, info.maxQuantity) }
    if ask("GameRulesUtil", "IsPlayerAtEffectiveMaxLevel") == false then
        out.locked = string.format(FEATURE_BECOMES_AVAILABLE_AT_LEVEL or L["Unlocks at level %d"], global("GetMaxLevelForLatestExpansion") or top())
    end
    out.idle = not seasonRuns()
    out.full = out.have >= out.most
    local week, kinds = ask("C_WeeklyRewards", "GetConquestWeeklyProgress"), Enum.ConquestProgressBarDisplayType
    out.weekly = type(week) == "table" and kinds ~= nil and week.displayType ~= kinds.Seasonal
    return out
end

function Pvp.Honor()
    local level = global("UnitHonorLevel", "player")
    if type(level) ~= "number" then return nil end
    local out = { level = level, have = UnitHonor("player") or 0, most = UnitHonorMax("player") or 0 }
    out.next = ask("C_PvP", "GetNextHonorLevelForReward", level)
    local info = out.next and ask("C_PvP", "GetHonorRewardInfo", out.next)
    if info and info.achievementRewardedID then
        local _, name, _, _, _, _, _, _, _, icon, text = GetAchievementInfo(info.achievementRewardedID)
        out.reward = { name = name, icon = icon, text = words(text) }
    end
    return out
end

-- The season's reward: the first step of its achievements you haven't done.
function Pvp.SeasonReward()
    local id = ask("C_PvP", "GetPVPSeasonRewardAchievementID")
    if not id then return nil end
    while select(4, GetAchievementInfo(id)) do
        local more = listOf(ask("C_AchievementInfo", "GetSupercedingAchievements", id))[1]
        if not more then break end
        id = more
    end
    local reward = ask("C_AchievementInfo", "GetRewardItemID", id)
    local out = { id = id, item = reward and item(reward) }
    if (global("GetAchievementNumCriteria", id) or 0) > 0 then
        local text, _, done, have, need = GetAchievementCriteriaInfo(id, 1)
        out.text, out.done, out.have, out.need = words(text), done == true, have, need
    end
    return out
end

-- Rated ------------------------------------------------------------------------------------------

-- Combatant, Challenger, Rival, Duelist and Elite in the colors of item quality. The
-- second steps of the first three came later, as 6 to 8.
local TIER_QUALITY = { 2, 3, 3, 4, 5, 2, 3, 3 }
function Pvp.Tier(id)
    local info = id and ask("C_PvP", "GetPvpTierInfo", id)
    local n = info and info.pvpTierEnum
    if not n then return nil end
    return { enum = n, icon = info.tierIconID, name = _G["PVP_RANK_" .. n .. "_NAME"], text = words(_G["PVP_RANK_" .. n .. "_NEXT_RANK_DESC"]),
        color = TIER_QUALITY[n] and { Parts.QualityColor(TIER_QUALITY[n]) } or nil }
end
-- The item level a tier pays: at the end of a match, in the weekly chest.
function Pvp.TierGear(tier) return ask("C_PvP", "GetRewardItemLevelsByTierEnum", tier.enum) end

local BRACKETS = {
    { id = "shuffle", index = 7, on = "shuffle", icon = 460867, pays = "GetRatedSoloShuffleRewards", press = "RatedSoloShuffle", rounds = true,
        name = function() return PVP_RATED_SOLO_SHUFFLE or L["Solo Shuffle"] end, sub = L["6 players, everyone for themself"],
        words = function() return RATED_SOLO_SHUFFLE_MODE_DESCRIPTION end, specs = "GetPersonalRatedSoloShuffleSpecStats" },
    { id = "blitz", index = 9, on = "blitz", icon = 460871, pays = "GetRatedSoloRBGRewards", press = "RatedBGBlitz",
        name = function() return PVP_RATED_BG_BLITZ or L["Battleground Blitz"] end, sub = L["8 against 8, solo or as two"],
        words = function() return RATED_BG_BLITZ_MODE_DESCRIPTION end, specs = "GetPersonalRatedBGBlitzSpecStats" },
    { id = "2v2", index = 1, on = "arenas", icon = 791650, pays = "GetArenaRewards", size = 2, press = "Arena2v2",
        name = function() return ARENA_2V2 or "2v2" end, sub = ARENA or L["Arena"] },
    { id = "3v3", index = 2, on = "arenas", icon = 7852000, pays = "GetArenaRewards", size = 3, press = "Arena3v3",
        name = function() return ARENA_3V3 or "3v3" end, sub = ARENA or L["Arena"] },
    { id = "rbg", index = 4, on = "grounds", icon = 136322, pays = "GetRatedBGRewards", size = 10, press = "RatedBG",
        name = function() return PVP_RATED_BATTLEGROUNDS or L["Rated Battlegrounds"] end, sub = L["10 against 10"] },
}

function Pvp.Brackets()
    local out, season = {}, Pvp.Season()
    for i, b in ipairs(BRACKETS) do
        local v = { global("GetPersonalRatedInfo", b.index) }
        local m = { id = b.id, name = b.name(), sub = b.sub, icon = b.icon, index = b.index, press = b.press, size = b.size, rounds = b.rounds,
            open = types ~= nil and types[b.on], rating = v[1] or 0, tier = Pvp.Tier(v[10]), rank = v[11], words = b.words and words(b.words()),
            week = { best = v[3] or 0 }, season = { best = v[2] or 0 }, faint = season == "off" }
        if b.rounds then m.season.played, m.season.won, m.week.played, m.week.won = v[12] or 0, v[13] or 0, v[14] or 0, v[15] or 0
        else m.season.played, m.season.won, m.week.played, m.week.won = v[4] or 0, v[5] or 0, v[6] or 0, v[7] or 0 end
        local specs = b.specs and ask("C_PvP", b.specs)
        if type(specs) == "table" then
            local unit = b.rounds and "Rounds" or "Games"
            for _, at in ipairs({ "weekly", "season" }) do
                m[at == "weekly" and "week" or "season"].spec = { name = ask("PlayerUtil", "GetSpecNameBySpecID", specs[at .. "MostPlayedSpecID"]),
                    n = specs[at .. "MostPlayedSpec" .. unit] or 0 }
            end
        end
        if m.open then m.rewards = Pvp.Rewards(b.pays, b.size ~= 10 and b.size or nil) end
        m.dim = types ~= nil and not m.open
        out[i] = m
    end
    return out
end

-- The spec's own rank, in the two modes that rank each spec.
function Pvp.SpecRank(m)
    if not (m.rank and m.tier and (m.id == "shuffle" or m.id == "blitz")) then return nil end
    return string.format(PVP_SPECIALIZATION_RANK or "%s #%d", ask("PlayerUtil", "GetSpecName") or "", m.rank)
end

local function gearOff(need) return string.format(INSTANCE_UNAVAILABLE_SELF_PVP_GEAR_TOO_LOW or L["You need PvP item level %d, yours is %d."], need, gear()) end

local function teamOff(m)
    local n, need, rbg = size(), m.size, m.id == "rbg"
    if n == 0 then return PVP_NO_QUEUE_GROUP or L["You need a group for this."] end
    if not UnitIsGroupLeader("player") then return PVP_NOT_LEADER or ERR_NOT_LEADER end
    if n < need then return string.format(rbg and PVP_RATEDBG_NEED_MORE or PVP_ARENA_NEED_MORE or L["You need %d more players."], need - n) end
    if n > need then return string.format(rbg and PVP_RATEDBG_NEED_LESS or PVP_ARENA_NEED_LESS or L["%d players too many."], n - need) end
    local raid, level = n > (MAX_PARTY_MEMBERS or 4) + 1, global("GetMaxLevelForLatestExpansion") or top()
    for i = 1, raid and n or n - 1 do
        local unit = (raid and "raid" or "party") .. i
        if not UnitIsConnected(unit) then return PVP_NO_QUEUE_DISCONNECTED_GROUP or L["Someone in your group is offline."] end
        if UnitLevel(unit) < level then return string.format(QUEUE_UNAVAILABLE_PARTY_MIN_LEVEL or L["Everyone has to be level %d."], level) end
    end
    if not ask("C_SpecializationInfo", "GetSpecialization") then return SPELL_FAILED_CUSTOM_ERROR_122 or L["Pick a specialization first."] end
end

function Pvp.RatedOff(m)
    if plunder() then return WOW_LABS_CANNOT_ENTER_NON_PLUNDER_QUEUE or "" end
    if not (m and m.open and seasonRuns()) then return "" end
    if m.id == "shuffle" then
        local need = ask("C_PvP", "GetRatedSoloShuffleMinItemLevel") or 0
        return gear() < need and gearOff(need) or nil
    end
    local why = listed()
    if why then return why end
    if m.id ~= "blitz" then return teamOff(m) end
    local need, grouped, leader = ask("C_PvP", "GetRatedSoloRBGMinItemLevel") or 0, size() >= 1, UnitIsGroupLeader("player") == true
    if grouped and leader then
        local least, who = partyGear()
        if least and least < need then return string.format(INSTANCE_UNAVAILABLE_OTHER_GEAR_TOO_LOW or "%s: %d / %d", who or "", need, least) end
        return nil
    end
    if gear() < need then return gearOff(need) end
    return grouped and (PVP_NOT_LEADER or ERR_NOT_LEADER) or nil
end

-- What is running -----------------------------------------------------------------------------------

function Pvp.Queues()
    local out = {}
    for i = 1, global("GetMaxBattlefieldID") or 0 do
        local status, name, _, _, paused = GetBattlefieldStatus(i)
        if status == "queued" or status == "confirm" then
            out[#out + 1] = { name = words(name) or "", ready = status == "confirm", paused = paused == true,
                waited = status == "queued" and not paused and (GetBattlefieldTimeWaited(i) or 0) / 1000 or nil }
        end
    end
    return out
end
Queue.Waits[#Queue.Waits + 1] = function()
    for _, q in ipairs(Pvp.Queues()) do if q.waited then return true end end
    return false
end
for i = 1, 3 do
    Retail.Status[#Retail.Status + 1] = function()
        local q = Pvp.Queues()[i]
        if not q then return nil end
        if q.ready then return Queue.PHASE.proposal() end
        if q.paused then return Queue.PHASE.suspended() end
        return string.format(L["Queued for %s"], q.name) .. "  ·  " .. DUI.FormatClock(q.waited)
    end
end
