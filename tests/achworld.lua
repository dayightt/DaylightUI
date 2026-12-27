-- The fake game's achievements window, as retail has it (Blizzard_AchievementUI):
--   * It loads on demand: ToggleAchievementFrame(stats), InspectAchievements(unit) and
--     ShowAchievementFrameForAchievement(id) (the bootstrap, always there) load it, then
--     call its global functions, looked up at that moment.
--   * Its key closes it only when its own tab matches the one asked for, else goes there.
--   * Comparing keeps the other player set while its comparison shows (OnHide clears).
--   * GetAchievementInfo gives done ones first in a category. Category counts with their
--     children come with a second argument. Search answers a moment later, per tab.
--
-- AW.world(spec) is stub.Load's "before". A test then plays AW.Key(), AW.Stats(),
-- AW.Link(id), AW.Tracker(id), AW.GuildRewards(), AW.Compare(unit), AW.Escape(),
-- AW.Earn(id), and reads AW.Calls(kind).

local stub = require("stub")

local AW = {}

local function S() return AW.state end
local function record(kind, ...) table.insert(S().calls, { kind = kind, n = select("#", ...), ... }) end
function AW.Calls(kind)
    local out = {}
    for _, c in ipairs(S().calls) do if c.kind == kind then out[#out + 1] = c end end
    return out
end

local function asGame(fn, ...)
    stub.inSecure = (stub.inSecure or 0) + 1
    local ok, err = pcall(fn, ...)
    stub.inSecure = stub.inSecure - 1
    if not ok then error(err, 2) end
end

local ACCOUNT, SHOW_MEMBERS = 0x20000, 0x2000

-- { id, name, parent }
function AW.Categories()
    return {
        mine = { { 92, "Characters", -1 }, { 96, "Quests", -1 }, { 97, "Exploration", -1 }, { 168, "Dungeons & Raids", -1 }, { 14808, "Classic", 168 },
            { 14922, "Lich King Raid", 168 }, { 201, "Reputation", -1 }, { 81, "Feats of Strength", -1 } },
        guild = { { 15076, "Guild", -1 }, { 15088, "General", 15076 }, { 15079, "Dungeons & Raids", 15076 }, { 15093, "Guild Feats of Strength", 15076 } },
        stats = { { 130, "Character", 1 }, { 140, "Wealth", 130 }, { 128, "Kills", 1 }, { 122, "Deaths", 1 } },
    }
end

-- { id, cat, name, pts, done = { m, d, y }, mine (this character), by, text, reward, item,
-- flags, prev, steps = { { text, done, have, need, meta, who } }, theirs = { m, d, y } }
function AW.Achievements()
    local today = date("*t")
    local now = { today.month, today.day, today.year - 2000 }
    return {
        { id = 6, cat = 92, name = "Level 10", pts = 10, done = { 1, 2, 9 }, mine = true, text = "Reach level 10.", theirs = { 3, 4, 10 } },
        { id = 7, cat = 92, name = "Level 20", pts = 10, prev = 6, done = { 1, 9, 9 }, mine = true, text = "Reach level 20." },
        { id = 8, cat = 92, name = "Level 30", pts = 10, prev = 7, text = "Reach level 30.", steps = { { text = "", have = 24, need = 30 } } },
        { id = 9, cat = 92, name = "Level 40", pts = 10, prev = 8, text = "Reach level 40." },
        { id = 503, cat = 96, name = "50 Quests Completed", pts = 10, text = "Complete 50 quests.", steps = { { text = "Complete 50 quests", have = 47, need = 50 } } },
        { id = 1681, cat = 96, name = "The Loremaster", pts = 10, text = "Complete the quests below.", reward = "Title Reward: Loremaster",
            steps = { { text = "Kalimdor", done = true }, { text = "Northrend", done = true }, { text = "Outland" } } },
        { id = 776, cat = 97, name = "Explore Elwynn Forest", pts = 10, done = now, mine = false, by = "Altman", flags = ACCOUNT, text = "Explore Elwynn Forest." },
        { id = 2136, cat = 168, name = "Glory of the Hero", pts = 10, text = "Complete the achievements listed below.", reward = "Reward: Red Proto-Drake", item = 44160,
            steps = { { text = "", done = true, meta = 1919 }, { text = "", meta = 2150 } } },
        { id = 1919, cat = 14808, name = "On The Rocks", pts = 10, done = now, mine = true, text = "Defeat Keristrasza.", theirs = { 2, 2, 22 } },
        { id = 2150, cat = 14808, name = "Split Personality", pts = 10, text = "Defeat Keristrasza quickly.", steps = { { text = "Keristrasza" } }, theirs = { 2, 3, 22 } },
        { id = 621, cat = 201, name = "Represent", pts = 10, text = "Equip a tabard.", reward = "Reward: Tabard of the Achiever", item = 40643 },
        { id = 2336, cat = 81, name = "Insane in the Membrane", pts = 0, done = { 5, 5, 20 }, mine = true, text = "Be insane." },
        { id = 5362, cat = 15088, guild = true, name = "Everyone Needs a Logo", pts = 10, done = { 6, 1, 11 }, flags = SHOW_MEMBERS, text = "Get a guild tabard.", members = { "Ann", "Bo" } },
        { id = 4860, cat = 15088, guild = true, name = "We Are Legendary", pts = 10, text = "Craft legendaries.", rep = { false, 8 } },
        { id = 60, cat = 130, stat = true, name = "Total deaths", value = "1302" },
        { id = 328, cat = 140, stat = true, name = "Total gold acquired", value = "88104" },
        { id = 1197, cat = 128, stat = true, name = "Total kills", value = "9120" },
        { id = 112, cat = 122, stat = true, name = "Deaths from drowning", value = "4" },
    }
end

-- A fuller world, for pictures of the window.
function AW.Sample()
    local cats = { mine = { { 92, "Characters", -1 }, { 96, "Quests", -1 }, { 97, "Exploration", -1 }, { 15606, "Housing", -1 }, { 15522, "Delves", -1 },
        { 95, "Player vs. Player", -1 }, { 168, "Dungeons & Raids", -1 }, { 14808, "Classic", 168 }, { 14805, "The Burning Crusade", 168 },
        { 14806, "Lich King Dungeon", 168 }, { 14922, "Lich King Raid", 168 }, { 169, "Professions", -1 }, { 201, "Reputation", -1 }, { 155, "World Events", -1 },
        { 15117, "Pet Battles", -1 }, { 15246, "Collections", -1 }, { 15301, "Expansion Features", -1 }, { 81, "Feats of Strength", -1 }, { 15234, "Legacy", -1 } },
        guild = AW.Categories().guild, stats = AW.Categories().stats }
    local list = AW.Achievements()
    local raid = { { "Glory of the Raider", 25, 9, 12, "Complete the raid achievements listed below.", "Reward: Plagued Proto-Drake", 44160 },
        { "The Fall of the Lich King", 25, true, 0, "Defeat every boss in Icecrown Citadel.", "Title Reward: Kingslayer" }, { "Bane of the Fallen King", 25, 0, 0, "Defeat the Lich King on Heroic difficulty." },
        { "The Secrets of Ulduar", 10, true, 0, "Defeat the bosses in Ulduar." }, { "Observed", 10, 0, 0, "Defeat Algalon the Observer." },
        { "The Fall of Naxxramas", 10, true, 0, "Defeat every boss in Naxxramas." }, { "Onyxia's Lair", 10, true, 0, "Defeat Onyxia." },
        { "Heroic: Storming the Citadel", 10, 3, 4, "Defeat the first four bosses in Icecrown Citadel on Heroic difficulty, without anyone dying." },
        { "A Tribute to Insanity", 25, 1, 5, "Complete the Trial of the Grand Crusader with 50 attempts remaining." } }
    for i, r in ipairs(raid) do
        local a = { id = 4600 + i, cat = 14922, name = r[1], pts = r[2], text = r[5], reward = r[6], item = r[7], mine = r[3] == true, done = r[3] == true and { i, 2 * i, 20 + i % 5 } or nil,
            theirs = i % 3 > 0 and { i, 3, 22 } or nil }
        if r[4] > 0 then
            a.steps = {}
            for k = 1, r[4] do a.steps[k] = { text = "Boss number " .. k .. " defeated the hard way", done = k <= r[3] } end
        end
        list[#list + 1] = a
    end
    local today, id = date("*t"), 7000
    for _, c in ipairs(cats.mine) do
        for i = 1, 12 do
            id = id + 1
            local t = date("*t", time() - ((id * 7) % 45) * 86400)
            local done = (id * 5) % 11 < 4
            list[#list + 1] = { id = id, cat = c[1], name = c[2] .. " deed " .. i, pts = 10, text = "Do what it takes in " .. c[2] .. ".", mine = done,
                done = done and { t.month, t.day, t.year - 2000 } or nil, steps = not done and { { text = "", have = (id * 13) % 97, need = 100 } } or nil }
        end
    end
    for i, n in ipairs({ "Total damage done", "Total damage received", "Total healing done", "Largest hit dealt", "Largest heal cast" }) do
        list[#list + 1] = { id = 9000 + i, cat = 130, stat = true, name = n, value = tostring(911204 * i) }
    end
    return { cats = cats, list = list, tracked = { [503] = true, [4601] = true, [2136] = true }, today = today }
end

function AW.Ach(id) for _, a in ipairs(S().list) do if a.id == id then return a end end end

local function frame() return _G.AchievementFrame end

-- The game's window

local function selectTab(i) frame().selectedTab = i end

local function defineUI()
    _G.AchievementFrameBaseTab_OnClick = function(i) selectTab(i) end
    _G.AchievementFrameTab_OnClick = _G.AchievementFrameBaseTab_OnClick
    _G.AchievementFrame_ToggleAchievementFrame = function(stats, guild)
        AchievementFrameComparison:Hide()
        if S().rules.AchievementsPanelDisabled then return end
        if not stats then
            if frame():IsShown() and frame().selectedTab == 1 then HideUIPanel(frame())
            else ShowUIPanel(frame()); selectTab(guild and 2 or 1) end
            return
        end
        if frame():IsShown() and frame().selectedTab == 3 then HideUIPanel(frame())
        else ShowUIPanel(frame()); selectTab(3) end
    end
    _G.AchievementFrame_SelectAchievement = function(id, force)
        if (not frame():IsShown() and not force) or not AW.Ach(id) then return end
        -- Its list exists only while it really shows.
        if not frame():IsVisible() then error("ScrollBox: attempt to index a nil value") end
        AchievementFrameAchievements.selection = id
    end
    _G.AchievementFrame_DisplayComparison = function(unit)
        selectTab(1)
        ShowUIPanel(frame())
        AchievementFrameComparison:Show()
        ClearAchievementComparisonUnit()
        SetAchievementComparisonUnit(unit)
    end
end

local function load()
    if frame() then return true end
    record("LoadUI")
    local f = CreateFrame("Frame", "AchievementFrame", UIParent)
    f:Hide()
    f:SetSize(808, 520)
    f.selectedTab = 1
    CreateFrame("Frame", "AchievementFrameAchievements", f)
    local c = CreateFrame("Frame", "AchievementFrameComparison", f)
    c:Hide()
    c:SetScript("OnHide", function()
        f.selectedTab = nil
        ClearAchievementComparisonUnit()
    end)
    f:SetScript("OnShow", function() C_AchievementTelemetry.ShowAchievements() end)
    defineUI()
    stub.loadedAddOns.Blizzard_AchievementUI = true
    stub.FireEvent("ADDON_LOADED", "Blizzard_AchievementUI")
    return true
end
AW.Load = load

-- Its ways in

function AW.Key(stats) asGame(function() ToggleAchievementFrame(stats or false) end) end
function AW.Stats() AW.Key(true) end
function AW.Link(id) asGame(function() ShowAchievementFrameForAchievement(id) end) end
function AW.GuildRewards() asGame(function() load() AchievementFrame_ToggleAchievementFrame(false, true) end) end
function AW.Compare(unit) asGame(function() InspectAchievements(unit) end) end
function AW.Tracker(id)
    asGame(function()
        load()
        if not frame():IsShown() then
            AchievementFrame_ToggleAchievementFrame()
            AchievementFrame_SelectAchievement(id)
        elseif AchievementFrameAchievements.selection ~= id then AchievementFrame_SelectAchievement(id)
        else AchievementFrame_ToggleAchievementFrame() end
    end)
end
-- Escape: the game's own open panels, then every shown name in UISpecialFrames.
function AW.Escape()
    asGame(function()
        if frame() and frame():IsShown() then HideUIPanel(frame()) end
        for _, name in ipairs(UISpecialFrames) do local f = _G[name]; if f and f:IsShown() then f:Hide() end end
    end)
end

function AW.Earn(id)
    local t = date("*t")
    local a = AW.Ach(id)
    a.done, a.mine = { t.month, t.day, t.year - 2000 }, true
    stub.FireEvent("ACHIEVEMENT_EARNED", id, false)
end

-- The client

local function listOf(cat)
    local out = {}
    for pass = 1, 2 do
        for _, a in ipairs(S().list) do
            if a.cat == cat and (a.done ~= nil) == (pass == 1) then out[#out + 1] = a end
        end
    end
    return out
end
local function under(cat)
    local ids = { cat }
    for _, list in pairs(S().cats) do for _, c in ipairs(list) do if c[3] == cat then ids[#ids + 1] = c[1] end end end
    return ids
end
local function count(cat, kids, field)
    local total, done = 0, 0
    for _, id in ipairs(kids and under(cat) or { cat }) do
        for _, a in ipairs(listOf(id)) do total = total + 1; if a[field or "done"] then done = done + 1 end end
    end
    return total, done
end

local function install()
    for name, kind in pairs({ GetCategoryList = "mine", GetGuildCategoryList = "guild", GetStatisticsCategoryList = "stats" }) do
        _G[name] = function()
            local out = {}
            for _, c in ipairs(S().cats[kind]) do if c[1] ~= 15076 then out[#out + 1] = c[1] end end
            return out
        end
    end
    _G.GetCategoryInfo = function(id)
        for _, list in pairs(S().cats) do for _, c in ipairs(list) do if c[1] == id then return c[2], c[3] == 1 and -1 or c[3], 0 end end end
    end
    _G.GetCategoryNumAchievements = function(cat, kids)
        local total, done = count(cat, kids)
        return total, done, 0
    end
    local function all(guild)
        local total, done, points = 0, 0, 0
        for _, a in ipairs(S().list) do
            if not a.stat and (a.guild == true) == guild then
                total = total + 1
                if a.done then done, points = done + 1, points + a.pts end
            end
        end
        return total, done, points
    end
    _G.GetNumCompletedAchievements = function(guild) local t, d = all(guild == true); return t, d end
    _G.GetTotalAchievementPoints = function(guild) return (select(3, all(guild == true))) end
    _G.GetAchievementInfo = function(cat, i)
        S().reads = (S().reads or 0) + 1
        local a
        if i then a = listOf(cat)[i] else a = AW.Ach(cat) end
        if not a then return nil end
        local d = a.done or {}
        return a.id, a.name, a.pts or 0, a.done ~= nil, d[1], d[2], d[3], a.text, a.flags or 0, 3000 + a.id, a.reward or "", a.guild == true,
            a.mine == true, a.by or "", a.stat == true
    end
    _G.GetAchievementCategory = function(id) local a = AW.Ach(id); return a and a.cat end
    _G.GetPreviousAchievement = function(id) local a = AW.Ach(id); return a and a.prev end
    _G.GetNextAchievement = function(id)
        for _, a in ipairs(S().list) do if a.prev == id then return a.id, a.done ~= nil end end
    end
    _G.GetAchievementNumCriteria = function(id) return #(AW.Ach(id).steps or {}) end
    _G.GetAchievementCriteriaInfo = function(id, i)
        local s = AW.Ach(id).steps[i]
        return s.text, s.meta and 8 or 0, s.done == true, s.have or (s.done and 1 or 0), s.need or 1, s.who, s.need and 1 or 0, s.meta or 0,
            s.need and (s.have .. " / " .. s.need) or ""
    end
    _G.EVALUATION_TREE_FLAG_PROGRESS_BAR, _G.CRITERIA_TYPE_ACHIEVEMENT = 1, 8
    _G.ACHIEVEMENT_FLAGS_ACCOUNT, _G.ACHIEVEMENT_FLAGS_SHOW_GUILD_MEMBERS = ACCOUNT, SHOW_MEMBERS
    _G.GetLatestCompletedAchievements = function(guild)
        local done = {}
        for _, a in ipairs(S().list) do if a.done and not a.stat and (a.guild == true) == (guild == true) then done[#done + 1] = a end end
        table.sort(done, function(x, y) return x.done[3] * 400 + x.done[1] * 31 + x.done[2] > y.done[3] * 400 + y.done[1] * 31 + y.done[2] end)
        local ids = {}
        for i = 1, math.min(5, #done) do ids[i] = done[i].id end
        return unpack(ids)
    end
    _G.GetAchievementLink = function(id) return "|cffffff00|Hachievement:" .. id .. ":0|h[" .. AW.Ach(id).name .. "]|h|r" end
    _G.SetFocusedAchievement = function(id) record("Focus", id) end
    _G.GetAchievementGuildRep = function(id) local r = AW.Ach(id).rep; if r then return true, r[1], r[2] end return false end
    _G.GetGuildAchievementNumMembers = function(id) return S().asked[id] and #(AW.Ach(id).members or {}) or 0 end
    _G.GetGuildAchievementMemberInfo = function(id, i) return AW.Ach(id).members[i] end
    _G.GetGuildAchievementMembers = function(id)
        record("AskMembers", id)
        S().asked[id] = true
        C_Timer.After(0.1, function() stub.FireEvent("RECEIVED_ACHIEVEMENT_MEMBER_LIST", id) end)
    end
    _G.FormatShortDate = function(d, m, y) return m .. "/" .. d .. "/" .. (y < 100 and string.format("%02d", y) or y) end
    _G.GetUnitName = _G.GetUnitName or function(u) return (UnitName(u)) end

    -- Statistics: value, skip, id by category and index, or a value by id.
    _G.GetStatistic = function(cat, i)
        if i then
            local a = listOf(cat)[i]
            return a.value, a.skip == true, a.id
        end
        return AW.Ach(cat).value
    end

    -- Search: one for the whole client, over the tab picked last.
    local TAB = { "mine", "guild", "stats" }
    _G.SwitchAchievementSearchTab = function(i) S().searchTab = i end
    _G.SetAchievementSearchString = function(text)
        record("Search", text, S().searchTab)
        S().filtered = nil
        C_Timer.After(0, function()
            S().filtered = {}
            for _, a in ipairs(S().list) do
                local kind = a.stat and "stats" or a.guild and "guild" or "mine"
                if kind == TAB[S().searchTab] and a.name:lower():find(text:lower(), 1, true) then table.insert(S().filtered, a.id) end
            end
            stub.FireEvent("ACHIEVEMENT_SEARCH_UPDATED")
        end)
        return false
    end
    _G.GetNumFilteredAchievements = function() return S().filtered and #S().filtered or 0 end
    _G.GetFilteredAchievementID = function(i) return S().filtered[i] end
    _G.GetAchievementSearchSize = function() return 100 end
    _G.GetAchievementSearchProgress = function() return 40 end
    _G.MIN_CHARACTER_SEARCH = 3

    -- Comparing
    _G.SetAchievementComparisonUnit = function(unit) S().unit = unit; record("CompareWith", unit) end
    _G.ClearAchievementComparisonUnit = function() if S().unit then record("CompareEnd") end S().unit = nil end
    _G.GetAchievementComparisonInfo = function(id)
        local t = S().unit and S().ready and AW.Ach(id).theirs
        if t then return true, t[1], t[2], t[3] end
        return false
    end
    _G.GetComparisonAchievementPoints = function() return S().ready and 120 or 0 end
    _G.GetComparisonCategoryNumAchievements = function(cat) return S().ready and select(2, count(cat, false, "theirs")) or 0 end
    _G.GetComparisonStatistic = function() return S().ready and "77" or "--" end

    _G.Enum = _G.Enum or {}
    Enum.ContentTrackingType = Enum.ContentTrackingType or { Appearance = 0, Mount = 1, Achievement = 2 }
    Enum.ContentTrackingStopType = Enum.ContentTrackingStopType or { Invalidated = 0, Collected = 1, Manual = 2 }
    Enum.GameRule = Enum.GameRule or {}
    local RULES = { AchievementsPanelDisabled = 9001, TrackAchievementsDisabled = 9002, RestrictedAchievementCategoryID = 9003 }
    for k, v in pairs(RULES) do Enum.GameRule[k] = v end
    local function rule(id) for k, v in pairs(RULES) do if v == id then return S().rules[k] end end end
    local rules = _G.C_GameRules or {}
    _G.C_GameRules = setmetatable({
        IsGameRuleActive = function(id)
            if type(id) == "number" and id > 9000 and id < 9004 then return rule(id) ~= nil end
            return rules.IsGameRuleActive and rules.IsGameRuleActive(id) or false
        end,
        GetGameRuleAsFloat = function(id) return rule(id) or 0 end,
    }, { __index = rules })
    _G.C_ContentTracking = setmetatable({
        IsTracking = function(_, id) return S().tracked[id] == true end,
        StartTracking = function(_, id) record("Track", id); S().tracked[id] = true; stub.FireEvent("CONTENT_TRACKING_UPDATE", 2, id, true) end,
        StopTracking = function(_, id) record("Untrack", id); S().tracked[id] = nil; stub.FireEvent("CONTENT_TRACKING_UPDATE", 2, id, false) end,
        GetTrackedIDs = function()
            local out = {}
            for id in pairs(S().tracked) do out[#out + 1] = id end
            table.sort(out)
            return out
        end,
    }, { __index = _G.C_ContentTracking })
    _G.C_AchievementInfo = setmetatable({
        IsValidAchievement = function(id) return AW.Ach(id) ~= nil end,
        IsGuildAchievement = function(id) return AW.Ach(id).guild == true end,
        GetRewardItemID = function(id) return AW.Ach(id).item end,
        SetPortraitTexture = function() record("Face") end,
    }, { __index = _G.C_AchievementInfo })
    _G.C_AchievementTelemetry = setmetatable({ ShowAchievements = function() record("Telemetry") end }, { __index = _G.C_AchievementTelemetry })
    _G.C_MountJournal = setmetatable({ GetMountFromItem = function(item) if item == 44160 then return 263 end end }, { __index = _G.C_MountJournal })
    _G.C_Item = _G.C_Item or {}
    local instant, info = C_Item.GetItemInfoInstant, C_Item.GetItemInfo
    C_Item.GetItemInfoInstant = function(item)
        if item == 40643 then return item, "Armor", "Miscellaneous", "INVTYPE_TABARD", 1, 4, 0 end
        if instant then return instant(item) end
    end
    local NAMES = { [44160] = "Reins of the Red Proto-Drake", [40643] = "Tabard of the Achiever" }
    C_Item.GetItemInfo = function(item)
        if NAMES[item] then
            if S().unloaded then return nil end
            return NAMES[item], "|cffa335ee|Hitem:" .. item .. "|h[" .. NAMES[item] .. "]|h|r", 4
        end
        if info then return info(item) end
    end
    C_Item.GetItemIconByID = C_Item.GetItemIconByID or function(item) return item end
    C_Item.RequestLoadItemDataByID = function(item) record("LoadItem", item) end
    _G.DressUpLink = function(link) record("DressUp", link) end

    local show, hide = _G.ShowUIPanel, _G.HideUIPanel
    _G.ShowUIPanel = function(f) stub.PlacePanel(f); if show then show(f) else f:Show() end end
    _G.HideUIPanel = function(f) if hide then hide(f) else f:Hide() end end
    _G.ToggleAchievementFrame = function(stats) if load() then AchievementFrame_ToggleAchievementFrame(stats) end end
    _G.InspectAchievements = function(unit) if load() then AchievementFrame_DisplayComparison(unit) end end
    _G.ShowAchievementFrameForAchievement = function(id)
        record("GameOpens", id)
        load()
        if not frame():IsShown() then AchievementFrame_ToggleAchievementFrame(false, C_AchievementInfo.IsGuildAchievement(id)) end
        AchievementFrame_SelectAchievement(id)
    end
end

-- spec: list, cats, rules ({ RestrictedAchievementCategoryID = 92 }), tracked, enabled,
-- unloaded (item names not there yet), ready (the compared player's data is in).
function AW.world(spec)
    spec = spec or {}
    return function()
        AW.state = { calls = {}, list = spec.list or AW.Achievements(), cats = spec.cats or AW.Categories(), rules = spec.rules or {}, tracked = spec.tracked or {},
            asked = {}, unloaded = spec.unloaded, ready = spec.ready ~= false }
        for _, name in ipairs({ "AchievementFrame", "AchievementFrameAchievements", "AchievementFrameComparison", "AchievementFrame_ToggleAchievementFrame",
            "AchievementFrame_SelectAchievement", "AchievementFrame_DisplayComparison" }) do _G[name] = nil end
        install()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Achievements = { enabled = spec.enabled ~= false } } } } }
    end
end

return AW
