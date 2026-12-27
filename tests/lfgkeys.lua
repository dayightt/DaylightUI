-- Mythic+ for the tests, a part of tests/lfgretail.lua.
--
-- K = LR.keys holds the state a test changes (LR.world{ keys = { ... } } sets it):
--   score, owned (the keystone's level), affixes = { id, ... }, season, display, seen (the
--   season the notice was closed for), collect (vault rewards wait), vault = { { threshold,
--   progress }, ... }, runs = { heroic, mythic, plus }, history = { level, ... }, maps =
--   { { id, name, intime = { level, sec, score }, over = { ... }, total, fast = { level,
--   sec, late } }, ... }.
-- The game's own rules kept here:
--   * Its chest is a plain frame that opens the Great Vault on a left click let go over it,
--     and hides itself for someone who never had a key. The vault opened by an addon's code
--     would hand out items as an addon's.
--   * Its strings number their holes (%1$d), which only the client's format knows: plain here.
--   * Affix and dungeon names come nil until the client has them.
local stub = require("stub")

local M = {}
M.STRINGS = {
    CHALLENGES = "Mythic+ Dungeons", CHALLENGE_MODE_THIS_WEEK = "This Week", MYTHIC_PLUS_SEASON_BEST = "Season Best", DUNGEON_SCORE = "Mythic+ Rating",
    DUNGEON_SCORE_DESC = "An overall score based on your best runs for each dungeon.|n|n|cff1eff00<Shift Click to Link to Chat>|r",
    DUNGEON_SCORE_OVERTIME_TIME = "%s (over time)", LFG_LIST_BEST_RUN = "Best Run", MYTHIC_DUNGEON_SEASON = "Mythic+ Dungeons (%s Season %d)",
    MYTHIC_PLUS_COLLECT_GREAT_VAULT = "Visit the Great Vault to collect your reward!", GREAT_VAULT_REWARDS = "Great Vault Rewards",
    MYTHIC_PLUS_MISSING_KEYSTONE_MESSAGE = "In Mythic difficulty, each dungeon you complete increases the difficulty and the rewards of the next dungeon.\n\n"
        .. "Each week you'll receive a selection of rewards based on the Mythic dungeons you completed.\n\nTo get started, set your dungeon difficulty to Mythic and complete any of the dungeons below.",
    GREAT_VAULT_REWARDS_MYTHIC_INCOMPLETE = "Complete a Heroic or Mythic max level dungeon this week to unlock a Great Vault reward.",
    GREAT_VAULT_REWARDS_MYTHIC_COMPLETED_FIRST = "Complete %d more to unlock a second Great Vault reward.",
    GREAT_VAULT_REWARDS_MYTHIC_COMPLETED_SECOND = "Complete %d more to unlock a third Great Vault reward.",
    GREAT_VAULT_REWARDS_MYTHIC_COMPLETED_THIRD = "You've unlocked all available rewards for this week.", GREAT_VAULT_IMPROVE_REWARD = "Improve Your Reward",
    GREAT_VAULT_REWARDS_MYTHIC_IMPROVE = "Complete %d Mythic Level %d or higher dungeons.", GREAT_VAULT_REWARDS_HEROIC_IMPROVE = "Complete %d dungeons on Mythic difficulty.",
    GREAT_VAULT_REWARDS_WAITING = "You have rewards waiting for you at the Great Vault.", WEEKLY_REWARDS_CLICK_TO_PREVIEW_INSTRUCTIONS = "Click to preview the Great Vault",
    MYTHIC_PLUS_SEASON_DESC1 = "Item level of dungeon rewards has increased!", MYTHIC_PLUS_SEASON_DESC2 = "Enemies have grown more powerful!",
    MYTHIC_PLUS_SEASON_DESC3 = "New Seasonal Affix: %s", NEW_SEASON_YAY = "NEW SEASON!", EXPANSION_NAME11 = "Midnight",
}
M.AFFIXES = { [9] = { "Tyrannical", 236401 }, [10] = { "Fortified", 463829 }, [147] = { "Xal'atath's Guile", 135994, 17 }, [148] = { "Xal'atath's Bargain", 1035055 } }

function M.Names(names)
    for k in pairs(M.STRINGS) do names[#names + 1] = k end
    for _, k in ipairs({ "C_ChallengeMode", "C_WeeklyRewards", "WeeklyRewards_ShowUI", "GetDungeonScoreLink", "strcmputf8i", "GetExpansionLevel", "PVEFrameTab3" }) do names[#names + 1] = k end
end

local function color(r, g, b) return { r = r, g = g, b = b, GetRGB = function() return r, g, b end } end
local function run(t) return t and { level = t[1], durationSec = t[2], dungeonScore = t[3] } or nil end

function M.Maps()
    return {
        { 1, "Murder Row" }, { 2, "Voidscar Arena", over = { 12, 2200, 310 }, intime = { 10, 1700, 300 }, total = 310, fast = { 10, 1700 } },
        { 3, "Altar of Fangs", intime = { 12, 1880, 331 }, total = 331, fast = { 12, 1880 } }, { 4, "Kings' Rest", intime = { 12, 1982, 329 }, total = 329 },
        { 5, "Ruby Life Pools", intime = { 11, 1731, 305 }, total = 305 }, { 6, "Temple of Sethraliss", intime = { 10, 2050, 290 }, total = 290 },
        { 7, "Den of Nalorakk", intime = { 10, 1784, 289 }, total = 289 }, { 8, "The Blinding Vale", intime = { 9, 1812, 270 }, total = 270 },
    }
end

function M.Fill(LR, spec)
    local K = { score = 2541, owned = 12, affixes = { 9, 10, 147, 148 }, season = 17, display = 1, seen = 17, vault = { { 1, 1 }, { 4, 3 }, { 8, 3 } },
        runs = { 0, 0, 3 }, history = { 12, 11, 10 }, maps = M.Maps() }
    for k, v in pairs(spec or {}) do K[k] = v end
    LR.keys = K
    local function record(kind, ...) table.insert(LR.state.calls, { kind = kind, args = { ... } }) end
    for k, v in pairs(M.STRINGS) do if _G[k] == nil then _G[k] = v end end
    local function map(id) for _, m in ipairs(K.maps) do if m[1] == id then return m end end end
    Enum.WeeklyRewardChestThresholdType = { Activities = 1, RankedPvP = 2, Raid = 3, World = 6 }
    _G.GetExpansionLevel = function() return 11 end
    _G.strcmputf8i = function(a, b) a, b = a:lower(), b:lower() return a < b and -1 or a > b and 1 or 0 end
    _G.GetDungeonScoreLink = function(score, name) return "|Hdungeonscore:" .. score .. "|h[" .. name .. ": Mythic+ Rating]|h" end
    _G.C_ChallengeMode = setmetatable({
        GetMapTable = function() local out = {}; for i, m in ipairs(K.maps) do out[i] = m[1] end return out end,
        GetMapUIInfo = function(id) local m = map(id); if m then return m[2], id, 1800, m.icon or 7956210 + id, m.art or 7956300 + id, 500 + id end end,
        GetAffixInfo = function(id) local a = M.AFFIXES[id]; if a then return a[1], a[1] .. " makes it harder.", a[2] end end,
        GetOverallDungeonScore = function() return K.score end,
        GetDungeonScoreRarityColor = function(n) if n > 0 then return color(0.64, 0.21, 0.93) end end,
        GetSpecificDungeonOverallScoreRarityColor = function(n) return n >= 320 and color(1, 0.5, 0) or color(0.64, 0.21, 0.93) end,
        RequestLeaders = function() end,
    }, { __index = _G.C_ChallengeMode })
    for k, v in pairs({
        GetSeasonBestForMap = function(id) local m = map(id); if m then return run(m.intime), run(m.over) end end,
        GetSeasonBestAffixScoreInfoForMap = function(id)
            local m = map(id)
            if not m.total then return end
            local runs = {}
            for _, r in ipairs({ m.intime or false, m.over or false }) do if r then runs[#runs + 1] = { name = "Best", level = r[1], durationSec = r[2], score = r[3], overTime = r == m.over } end end
            return runs, m.total
        end,
        GetCurrentAffixes = function() if K.affixes then local out = {}; for i, id in ipairs(K.affixes) do out[i] = { id = id, seasonID = M.AFFIXES[id][3] or 0 } end return out end end,
        GetOwnedKeystoneLevel = function() return K.owned or nil end, GetCurrentSeason = function() return K.season end,
        GetCurrentUIDisplaySeason = function() return K.display end,
        GetRunHistory = function() local out = {}; for i, l in ipairs(K.history) do out[i] = { level = l } end return out end,
        RequestCurrentAffixes = function() record("RequestCurrentAffixes") end, RequestMapInfo = function() record("RequestMapInfo") end,
    }) do C_MythicPlus[k] = v end
    _G.C_WeeklyRewards = setmetatable({
        HasAvailableRewards = function() return K.collect == true end, GetNumCompletedDungeonRuns = function() return unpack(K.runs) end,
        GetActivities = function() local out = {}; for i, a in ipairs(K.vault) do table.insert(out, 1, { type = 1, index = i, threshold = a[1], progress = a[2] }) end return out end,
    }, { __index = _G.C_WeeklyRewards })
    local get, set = C_CVar.GetCVar, C_CVar.SetCVar
    C_CVar.GetCVar = function(name) if name == "newMythicPlusSeason" then return tostring(K.seen) end return get and get(name) end
    C_CVar.SetCVar = function(name, v) if name == "newMythicPlusSeason" then K.seen = tonumber(v) return true end return set and set(name, v) end
    _G.WeeklyRewards_ShowUI = function() record((stub.inSecure or 0) > 0 and "Vault" or "VaultByAddon") end
    local tab = CreateFrame("Button", "PVEFrameTab3", UIParent)
    tab:SetScript("OnClick", function() LR.Call("PVEFrame_ShowFrame", "ChallengesFrame") end)
end

-- What its page is made of when the game loads Blizzard_ChallengesUI.
function M.Page(LR, f)
    LR.keysByUs = (stub.inSecure or 0) == 0 and not LR.game.running
    f.WeeklyInfo = CreateFrame("Frame", nil, f)
    f.WeeklyInfo.Child = CreateFrame("Frame", nil, f.WeeklyInfo)
    local c = CreateFrame("Frame", nil, f.WeeklyInfo.Child)
    f.WeeklyInfo.Child.WeeklyChest = c
    c:SetSize(67, 67)
    c:SetPoint("CENTER", f.WeeklyInfo.Child, "CENTER", 0, -5)
    c:SetScript("OnEnter", function() end)
    c:SetScript("OnLeave", function() end)
    c:SetScript("OnMouseUp", function(_, button, inside) if button == "LeftButton" and inside then WeeklyRewards_ShowUI() end end)
    c:Hide()
end
-- The player's own click on it.
function M.Chest() return ChallengesFrame.WeeklyInfo.Child.WeeklyChest end
function M.ClickChest()
    stub.inSecure = (stub.inSecure or 0) + 1
    M.Chest():GetScript("OnMouseUp")(M.Chest(), "LeftButton", true)
    stub.inSecure = stub.inSecure - 1
end

-- The states the pictures are taken in (tools/snap.lua).
function M.Sample(arg)
    if arg == "mplusnew" then
        local maps = M.Maps()
        for i, m in ipairs(maps) do maps[i] = { m[1], m[2] } end
        return { score = 0, owned = false, maps = maps, vault = { { 1, 0 }, { 4, 0 }, { 8, 0 } } }
    end
    if arg == "mpluscollect" then return { collect = true, vault = { { 1, 0 }, { 4, 0 }, { 8, 0 } } } end
    if arg == "mplusseason" then return { seen = 16 } end
end

return M
