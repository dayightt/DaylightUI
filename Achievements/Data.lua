-- Everything the achievements window reads from the game: categories, achievements, steps,
-- chains, rewards, tracking, statistics, search and the player being compared with. None
-- of it is secret, and none of it needs the game's own window to be loaded.
--
-- An achievement is a plain table: { id, name, points, done, mine, day, month, year, text,
-- flags, icon, reward, guild, by, stat }. done is what the game shows as done: earned by
-- the warband or by this character.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements
local L = DUI.L

local Data = {}
ns.Data = Data

Data.GUILD_ROOT = 15076        -- the guild list's own root (GUILD_CATEGORY_ID)
Data.TALLY = -1                -- "every category" for the compare counts
-- These only count what you have, never "out of": nobody can earn all of them any more.
Data.FEATS, Data.GUILD_FEATS, Data.OLD = 81, 15093, 15234
Data.NO_TOTAL = { [Data.FEATS] = true, [Data.GUILD_FEATS] = true, [Data.OLD] = true }
Data.SEARCH_TAB = { mine = 1, guild = 2, stats = 3 }
Data.CLOSE_MIN = 0.01          -- less done than this isn't "almost there"
-- What the game suggests while nothing was earned yet.
Data.FIRST = { mine = { 6, 503, 116, 545, 1017 }, guild = { 5362, 4860, 4989, 4947 } }

local function answer(ok, ...) if ok then return ... end return nil end
-- A game function that may be missing. Its error is reported and read as no answer.
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return answer(DUI.SafeReturn(fn, ...))
end
Data.call = call

local function api(space, name)
    local t = _G[space]
    return type(t) == "table" and t[name] or nil
end
Data.api = api

local function num(v) return type(v) == "number" and v or 0 end
local function has(flags, flag) return type(flags) == "number" and bit.band(flags, flag) == flag end

local function flagOf(name, else_) local v = _G[name]; return type(v) == "number" and v or else_ end
function Data.AccountWide(a) return has(a.flags, flagOf("ACHIEVEMENT_FLAGS_ACCOUNT", 0x20000)) end

-- Game rules

local function rule(name)
    local E = Enum and Enum.GameRule
    local id = type(E) == "table" and E[name] or nil
    if id == nil or call(api("C_GameRules", "IsGameRuleActive"), id) ~= true then return nil end
    return id
end

function Data.Allowed() return rule("AchievementsPanelDisabled") == nil end
function Data.CanTrack() return rule("TrackAchievementsDisabled") == nil end
-- The one category an event realm may be limited to, or nil.
function Data.Only()
    local id = rule("RestrictedAchievementCategoryID")
    return id and call(api("C_GameRules", "GetGameRuleAsFloat"), id) or nil
end

-- Categories

local LISTS = { mine = "GetCategoryList", guild = "GetGuildCategoryList", stats = "GetStatisticsCategoryList" }

-- kind's categories as the game orders them: { { id, name, kids = { ... } } }, and all of
-- them by id. Names don't change, so they're read once.
local trees = {}
function Data.Tree(kind)
    local t = trees[kind]
    if t then return t.roots, t.by end
    local ids = call(_G[LISTS[kind]])
    t = { roots = {}, by = {} }
    if type(ids) ~= "table" or #ids == 0 then return t.roots, t.by end
    for _, id in ipairs(ids) do
        local name, parent = call(GetCategoryInfo, id)
        t.by[id] = { id = id, name = name or "", parent = parent, kids = {}, kind = kind }
    end
    for _, id in ipairs(ids) do
        local c = t.by[id]
        local up = c.parent ~= -1 and c.parent ~= Data.GUILD_ROOT and t.by[c.parent] or nil
        c.up = up
        local list = up and up.kids or t.roots
        list[#list + 1] = c
    end
    trees[kind] = t
    return t.roots, t.by
end
function Data.Forget() trees = {} end

function Data.Category(kind, id)
    local _, by = Data.Tree(kind)
    return by[id]
end

-- done, total: a category, with everything under it.
function Data.Count(id)
    local total, done = call(GetCategoryNumAchievements, id, true)
    return num(done), num(total)
end

-- done, total of the whole list, and its points.
function Data.Totals(guild)
    local total, done = call(GetNumCompletedAchievements, guild == true)
    return num(done), num(total)
end
function Data.Points(guild) return num(call(GetTotalAchievementPoints, guild == true)) end

-- "Dungeons & Raids > Classic"
function Data.Path(id)
    local out, guard = nil, 0
    while type(id) == "number" and id ~= -1 and id ~= Data.GUILD_ROOT and guard < 5 do
        local name, parent = call(GetCategoryInfo, id)
        if type(name) ~= "string" then break end
        out = out and (name .. " › " .. out) or name
        id, guard = parent, guard + 1
    end
    return out or ""
end

function Data.CategoryOf(id)
    local cat = call(GetAchievementCategory, id)
    return type(cat) == "number" and cat or nil
end

-- Achievements

local function read(a, b)
    local id, name, points, done, month, day, year, text, flags, icon, reward, guild, mine, by, stat = GetAchievementInfo(a, b)
    if type(id) ~= "number" then return nil end
    return { id = id, name = name or "", points = num(points), done = done == true or mine == true, warband = done == true, mine = mine == true,
        month = month, day = day, year = year, text = text or "", flags = num(flags), icon = icon, reward = reward or "",
        guild = guild == true, by = by, stat = stat == true }
end

function Data.Info(id)
    if type(id) ~= "number" then return nil end
    if C_AchievementInfo and call(C_AchievementInfo.IsValidAchievement, id) == false then return nil end
    return call(read, id)
end

-- The i-th one of a category.
function Data.At(cat, i) return call(read, cat, i) end

-- One category's own list, in the game's order: done ones first.
function Data.List(cat)
    local out = {}
    local total = num(call(GetCategoryNumAchievements, cat))
    for i = 1, total do
        local a = Data.At(cat, i)
        if a then out[#out + 1] = a end
    end
    return out
end

function Data.Date(a)
    if type(a) ~= "table" or not (a.day and a.month and a.year) then return nil end
    return call(FormatShortDate, a.day, a.month, a.year)
end
-- A number that grows with the date, for sorting. 0 without one.
function Data.When(a)
    if not (a.day and a.month and a.year) then return 0 end
    return a.year * 10000 + a.month * 100 + a.day
end

-- An achievement that follows others shows all their points together.
function Data.ChainPoints(a)
    local sum, id, guard = a.points, a.id, 0
    while guard < 30 do
        id = call(GetPreviousAchievement, id)
        if not id then break end
        local _, _, points = call(GetAchievementInfo, id)
        sum, guard = sum + num(points), guard + 1
    end
    return sum
end

-- The stages of a finished chain, first to last, or nil when it isn't one.
function Data.Stages(a)
    if not (a.warband and call(GetPreviousAchievement, a.id)) then return nil end
    local out, id = { a }, a.id
    while #out < 30 do
        id = call(GetPreviousAchievement, id)
        local one = id and Data.Info(id)
        if not one then break end
        table.insert(out, 1, one)
    end
    return out
end

-- Which one of a chain to show for id: the first stage not done, or the last one done.
function Data.Displayed(id)
    local function done(x) local _, _, _, d = call(GetAchievementInfo, x); return d == true end
    local guard = 0
    if not done(id) then
        local before = call(GetPreviousAchievement, id)
        while before and not done(before) and guard < 30 do
            id, guard = before, guard + 1
            before = call(GetPreviousAchievement, id)
        end
        return id
    end
    return Data.Newest(id)
end

function Data.Newest(id)
    local guard = 0
    local after, done = call(GetNextAchievement, id)
    while after and done and guard < 30 do
        id, guard = after, guard + 1
        after, done = call(GetNextAchievement, id)
    end
    return id
end

function Data.IsGuild(id)
    local fn = api("C_AchievementInfo", "IsGuildAchievement")
    return call(fn, id) == true
end

function Data.Focus(id) call(_G.SetFocusedAchievement, id) end

-- The latest earned, newest first. first: what to try when there are none yet.
function Data.Recent(guild)
    local ids = { call(GetLatestCompletedAchievements, guild == true) }
    local out = {}
    for _, id in ipairs(ids) do
        local a = Data.Info(id)
        if a then out[#out + 1] = a end
    end
    return out
end
function Data.Suggested(guild)
    local out = {}
    for _, id in ipairs(guild and Data.FIRST.guild or Data.FIRST.mine) do
        local a = Data.Info(id)
        if a and not a.warband then out[#out + 1] = a end
    end
    return out
end

-- Steps

-- { text, done, have, need (a counted step), words ("12/50"), meta (an achievement), who }
function Data.Steps(id)
    local out = {}
    local BAR, META = flagOf("EVALUATION_TREE_FLAG_PROGRESS_BAR", 1), flagOf("CRITERIA_TYPE_ACHIEVEMENT", 8)
    for i = 1, num(call(GetAchievementNumCriteria, id)) do
        local text, kind, done, have, need, who, flags, asset, words = call(GetAchievementCriteriaInfo, id, i)
        local s = { text = text or "", done = done == true, who = type(who) == "string" and who ~= "" and who or nil }
        if kind == META and type(asset) == "number" and asset > 0 then
            s.meta = Data.Info(asset)
            if s.meta then s.text = s.meta.name end
        elseif has(flags, BAR) and num(need) > 0 then
            s.have, s.need = math.max(0, math.min(num(have), need)), need
            s.words = type(words) == "string" and words ~= "" and words or nil
        end
        out[#out + 1] = s
    end
    return out
end

-- How far an unfinished one is: { have, need, share (0 to 1), counted }. nil with nothing
-- to count: no steps, or a single one that isn't a number. least: stop reading, with nil,
-- once it can't come this far.
local function progress(id, least)
    local n = num(GetAchievementNumCriteria(id))
    if n == 0 then return nil end
    local spare = least and n - math.ceil(least * n) or n   -- steps that may be missing
    local BAR = flagOf("EVALUATION_TREE_FLAG_PROGRESS_BAR", 1)
    local done = 0
    for i = 1, n do
        local _, _, ok, have, need, _, flags = GetAchievementCriteriaInfo(id, i)
        if n == 1 then
            if not has(flags, BAR) or num(need) <= 1 then return nil end
            have = math.max(0, math.min(num(have), need))
            return { have = have, need = need, share = have / need, counted = true }
        end
        if ok then done = done + 1 end
        if i - done > spare then return nil end
    end
    return { have = done, need = n, share = done / n }
end
function Data.Progress(id, least) return call(progress, id, least) end

-- "25 of 30 steps", or "47 of 50" for a counted one.
function Data.ProgressWords(p)
    local pop = DUI.Win.Parts.Hex({ DUI.Style.Pop() })
    return string.format(p.counted and L["%s of %s"] or L["%s of %s steps"], pop .. Data.Big(p.have) .. "|r", Data.Big(p.need))
end

function Data.Big(n)
    if type(BreakUpLargeNumbers) == "function" then return BreakUpLargeNumbers(n) end
    return tostring(n)
end

-- Guild reputation an unfinished guild one asks for: words, met. nil: none.
function Data.GuildRep(id)
    local asks, met, level = call(_G.GetAchievementGuildRep, id)
    if not asks then return nil end
    local rank = type(GetText) == "function" and GetText("FACTION_STANDING_LABEL" .. tostring(level), UnitSex("player")) or tostring(level)
    return string.format(ACHIEVEMENT_REQUIRES_GUILD_REPUTATION or L["Requires guild reputation: %s"], rank or ""), met == true
end

-- Who in the guild earned it: names, or nil. The first ask goes to the server, which answers
-- with RECEIVED_ACHIEVEMENT_MEMBER_LIST.
function Data.Members(a)
    if not (a.guild and a.warband and has(a.flags, flagOf("ACHIEVEMENT_FLAGS_SHOW_GUILD_MEMBERS", 0x2000))) then return nil end
    local n = num(call(GetGuildAchievementNumMembers, a.id))
    if n == 0 then
        call(GetGuildAchievementMembers, a.id)
        return nil
    end
    local out = {}
    for i = 1, n do
        local name = call(GetGuildAchievementMemberInfo, a.id, i)
        if type(name) == "string" then out[#out + 1] = name end
    end
    return out
end
-- Each finished step with who did it.
function Data.StepMembers(a)
    if not (a.guild and has(a.flags, flagOf("ACHIEVEMENT_FLAGS_SHOW_CRITERIA_MEMBERS", 0x4000))) then return nil end
    local out = {}
    for _, s in ipairs(Data.Steps(a.id)) do if s.done and s.who then out[#out + 1] = s end end
    return #out > 0 and out or nil
end

-- Rewards

-- "Reward: Plagued Proto-Drake" without its lead.
local function bare(text)
    local rest = string.match(text, "^[^:\239]+:%s*(.+)$") or string.match(text, "^.-\239\188\154%s*(.+)$")
    return rest or text
end

local function titleWord(text)
    text = string.lower(text)
    for _, w in ipairs({ L["Title"], "Title" }) do
        if string.find(text, string.lower(w), 1, true) then return true end
    end
    return false
end

-- What an item reward is, in a word.
local function kindOf(item)
    if call(api("C_MountJournal", "GetMountFromItem"), item) then return MOUNT or L["Mount"] end
    if call(api("C_PetJournal", "GetPetInfoByItemID"), item) then return PET or L["Pet"] end
    if call(api("C_ToyBox", "GetToyInfo"), item) then return TOY or L["Toy"] end
    local _, _, _, slot, _, class = call(api("C_Item", "GetItemInfoInstant"), item)
    if slot == "INVTYPE_TABARD" then return INVTYPE_TABARD or L["Tabard"] end
    if Enum and Enum.ItemClass and Enum.ItemClass.Housing and class == Enum.ItemClass.Housing then return L["Decor"] end
    return nil
end

-- { tag, words, item, name, quality, icon, link }, or nil without a reward. An item the
-- client hasn't loaded has its words from the achievement until it has.
local tags = {}
function Data.Reward(a)
    if a.reward == "" then return nil end
    local r = { words = bare(a.reward) }
    local item = call(api("C_AchievementInfo", "GetRewardItemID"), a.id)
    if type(item) == "number" and item > 0 then
        r.item = item
        local name, link, quality = call(api("C_Item", "GetItemInfo"), item)
        r.name, r.link, r.quality = name, link, quality
        r.icon = call(api("C_Item", "GetItemIconByID"), item)
        if type(name) ~= "string" then call(api("C_Item", "RequestLoadItemDataByID"), item) end
        r.tag = tags[item] or kindOf(item) or REWARD or L["Reward"]
        tags[item] = r.tag
    else
        r.tag = titleWord(a.reward) and L["Title"] or REWARD or L["Reward"]
    end
    return r
end

-- Tracking

local function kindID() return Enum and Enum.ContentTrackingType and Enum.ContentTrackingType.Achievement end

function Data.Tracked(id) return call(api("C_ContentTracking", "IsTracking"), kindID(), id) == true end
function Data.TrackedIDs()
    local ids = call(api("C_ContentTracking", "GetTrackedIDs"), kindID())
    return type(ids) == "table" and ids or {}
end
function Data.MaxTracked()
    local C = type(Constants) == "table" and Constants.ContentTrackingConsts
    return type(C) == "table" and C.MaxTrackedAchievements or 10
end
-- Still worth following: not done, or done by another character only.
function Data.Trackable(a)
    if not Data.CanTrack() or a.stat then return false end
    return not a.warband or (not a.mine and not a.guild)
end

local function say(text) if UIErrorsFrame and text then UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1, 1) end end

-- Follow it or stop. The game's own words when it can't.
function Data.ToggleTracked(id)
    if not Data.CanTrack() then return end
    local function tick(on)
        if PlaySound and SOUNDKIT then PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) end
    end
    if Data.Tracked(id) then
        call(api("C_ContentTracking", "StopTracking"), kindID(), id, Enum.ContentTrackingStopType and Enum.ContentTrackingStopType.Manual)
        tick(false)
        return
    end
    local most = Data.MaxTracked()
    if #Data.TrackedIDs() >= most then return say(string.format(ACHIEVEMENT_WATCH_TOO_MANY or L["You can only track %d achievements at a time."], most)) end
    local a = Data.Info(id)
    if not a then return end
    if (a.warband and a.guild) or a.mine then return say(ERR_ACHIEVEMENT_WATCH_COMPLETED or L["You've already earned that."]) end
    local err = call(api("C_ContentTracking", "StartTracking"), kindID(), id)
    if err then
        if type(ContentTrackingUtil) == "table" then call(ContentTrackingUtil.DisplayTrackingError, err) end
        return
    end
    tick(true)
end

-- Links

-- The game counts links that go to a whisper or a community.
local function tell(id)
    local T = _G.C_AchievementTelemetry
    local U = _G.ChatFrameUtil
    if type(T) ~= "table" or type(U) ~= "table" then return end
    local kind = call(U.GetActiveChatType)
    if kind == "WHISPER" then return call(T.LinkAchievementInWhisper, id) end
    if kind == "CHANNEL" then
        local box = call(U.GetActiveWindow)
        local target = type(box) == "table" and call(box.GetChannelTarget, box)
        local _, _, _, community = call(GetChannelName, target)
        if community then call(T.LinkAchievementInClub, id) end
    end
end

-- Into the open chat line. true when one took it.
function Data.Link(id)
    local link = call(GetAchievementLink, id)
    if type(link) ~= "string" or not DUI.InsertLink(link) then return false end
    tell(id)
    return true
end
-- The Link button: with no chat line open, a menu asks where to.
function Data.Share(id, owner)
    if Data.Link(id) then return end
    local link = call(GetAchievementLink, id)
    if type(link) == "string" then DUI.Pad.Share(link, owner) end
end

function Data.Web(id) return "https://www.wowhead.com/achievement=" .. tostring(id) end

-- Statistics

-- A category's statistics, then each one under it: { { head, id } or { id, name, value } }.
function Data.Stats(cat)
    local out = {}
    local function add(c)
        out[#out + 1] = { head = c.name, id = c.id }
        for i = 1, num(call(GetCategoryNumAchievements, c.id)) do
            local value, skip, id = call(GetStatistic, c.id, i)
            if not skip and type(id) == "number" then
                local _, name = call(GetAchievementInfo, id)
                out[#out + 1] = { id = id, name = name or "", value = value }
            end
        end
    end
    local c = Data.Category("stats", cat)
    if not c then return out end
    add(c)
    for _, k in ipairs(c.kids) do add(k) end
    return out
end

function Data.Stat(id)
    local v = call(GetStatistic, id)
    if type(v) == "nil" or v == "" then return "--" end
    return v
end

-- Search

Data.found = {}   -- ids, once the client has them all
function Data.SearchMin() return flagOf("MIN_CHARACTER_SEARCH", 3) end

-- Asks for text in kind's list. done(ids) comes at once or a moment later. The client has
-- one search for all, so a new one replaces it.
function Data.Search(kind, text, done)
    Data.asked = done
    call(_G.SwitchAchievementSearchTab, Data.SEARCH_TAB[kind])
    if call(SetAchievementSearchString, text) == true then Data.SearchDone() end
end
function Data.StopSearch() Data.asked = nil end

function Data.SearchDone()
    local done = Data.asked
    if not done then return end
    local ids = {}
    for i = 1, num(call(GetNumFilteredAchievements)) do
        local id = call(GetFilteredAchievementID, i)
        if type(id) == "number" then ids[#ids + 1] = id end
    end
    done(ids)
end

-- 0 to 1 while the client is still looking.
function Data.SearchShare()
    local size = num(call(_G.GetAchievementSearchSize))
    if size <= 0 then return 1 end
    return math.min(1, num(call(_G.GetAchievementSearchProgress)) / size)
end

-- The compared player. The game's window sets them and lets them go.

function Data.Theirs(id)
    local done, month, day, year = call(GetAchievementComparisonInfo, id)
    return { done = done == true, month = month, day = day, year = year }
end
function Data.TheirPoints() return num(call(GetComparisonAchievementPoints)) end
function Data.TheirCount(cat) return num(call(GetComparisonCategoryNumAchievements, cat)) end
function Data.TheirStat(id)
    local v = call(GetComparisonStatistic, id)
    if type(v) == "nil" or v == "" then return "--" end
    return v
end
function Data.TheirFace(tex) call(api("C_AchievementInfo", "SetPortraitTexture"), tex) end
