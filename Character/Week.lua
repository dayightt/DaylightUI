-- What a retail week looks like: the Great Vault's choices, the Mythic+ rating,
-- the crest your gear needs next and the pieces of a class set. No frames here.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char
if not DUI.IS_RETAIL then ns.Week = false; return end   -- false, not missing: Module.lua lists it

local Week = {}
ns.Week = Week

local function ask(space, name, ...)
    local fn = type(space) == "table" and space[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b = DUI.SafeReturn(fn, ...)
    if ok and not DUI.IsSecret(a) then return a, b end
end

-- { waiting, rows }: rows are raid, dungeons and world (or PvP, which takes the
-- world's place when the game has no world row), each { kind, have, need, done }.
function Week.Vault()
    local T = Enum.WeeklyRewardChestThresholdType or {}
    local byType = {}
    for _, a in ipairs(ask(C_WeeklyRewards, "GetActivities") or {}) do
        byType[a.type] = byType[a.type] or {}
        table.insert(byType[a.type], a)
    end
    local function row(kind, id)
        local list, r = id and byType[id] or {}, { kind = kind, done = 0 }
        table.sort(list, function(a, b) return a.index < b.index end)
        for _, a in ipairs(list) do
            r.have, r.need = math.min(a.progress, a.threshold), a.threshold
            if a.progress < a.threshold then break end
            r.done = r.done + 1
        end
        return r
    end
    local pvp = not (T.World and byType[T.World]) and T.RankedPvP and byType[T.RankedPvP]
    return { waiting = ask(C_WeeklyRewards, "HasAvailableRewards") == true,
        rows = { row("raid", T.Raid), row("dungeons", T.Activities), pvp and row("pvp", T.RankedPvP) or row("world", T.World) } }
end

function Week.Rating() return ask(C_ChallengeMode, "GetOverallDungeonScore") or 0 end

-- The season's crests by the upgrade track they raise, lowest first. The game has
-- no call that says which is which, so a new season brings new ids.
Week.CRESTS = { { 971, 3442 }, { 972, 3443 }, { 973, 3444 }, { 974, 3445 }, { 978, 3446 } }

-- infos: GearInfo.Read per slot. The crest of the best track you wear that still
-- has ranks to go, or of the best one when every piece is finished.
function Week.Crest(infos)
    local open, best
    for i, c in ipairs(Week.CRESTS) do
        for _, info in pairs(infos) do
            if info.trackID == c[1] then
                best = i
                if info.rank and info.max and info.rank < info.max then open = i end
            end
        end
    end
    local pick = Week.CRESTS[open or best]
    local c = pick and ask(C_CurrencyInfo, "GetCurrencyInfo", pick[2])
    if type(c) ~= "table" or (c.name or "") == "" then return nil end
    local cap = (c.maxQuantity or 0) > 0 and c.maxQuantity or nil
    -- A season's cap counts what you have earned, not what is left after spending.
    return { id = pick[2], name = c.name, n = cap and c.useTotalEarnedForMaxQty and c.totalEarned or c.quantity, cap = cap }
end

-- all: Gear.All. Only a set with bonuses for your spec counts, so matching
-- jewelry never does. The one with the most pieces wins.
Week.TIER_PIECES = 4
function Week.Tier(all)
    local S = C_SpecializationInfo
    local index = ask(S, "GetSpecialization")
    local spec = index and ask(S, "GetSpecializationInfo", index)
    local counts, best = {}, nil
    if not spec then return { n = 0, all = Week.TIER_PIECES } end
    for _, e in pairs(all) do
        if not e.empty and type(e.link) == "string" and not DUI.IsSecret(e.link) then
            local itemID = tonumber(string.match(e.link, "item:(%d+)"))
            local ok, id = DUI.SafeReturn(function() return (select(16, C_Item.GetItemInfo(e.link))) end)
            local spells = ok and id and itemID and ask(C_Item, "GetSetBonusesForSpecializationByItemID", spec, itemID)
            if type(spells) == "table" and #spells > 0 then
                counts[id] = (counts[id] or 0) + 1
                if not best or counts[id] > counts[best] then best = id end
            end
        end
    end
    return { n = math.min(best and counts[best] or 0, Week.TIER_PIECES), all = Week.TIER_PIECES,
             name = best and ask(C_Item, "GetItemSetInfo", best) or nil }
end

-- The rating is only known once the season's dungeons have been asked for.
local asked = false
function Week.Request()
    if asked then return end
    asked = true
    ask(C_MythicPlus, "RequestMapInfo")
end
