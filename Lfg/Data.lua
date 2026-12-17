-- What the group finder window reads from C_LFGList, mirroring
-- Blizzard_GroupFinder_VanillaStyle: categories with activities at the player's level,
-- the player's listing, search results (friends and guild members first, Order.Sort), and the who list.
-- Names, notes and leaders come back secret during the client's chat lockdown. Secret
-- fields are left out (never compared or used as keys), and results whose basics are
-- secret are skipped.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local Style = DUI.Style

local Data = {}
ns.Data = Data

Data.MAX_ACTIVITIES = 16   -- Constants.LFGConstsExposed.GROUP_FINDER_MAX_ACTIVITY_CAPACITY
Data.MAX_WHO = 50          -- MAX_WHOS_FROM_SERVER
Data.ROLES = { "TANK", "HEALER", "DAMAGER" }
Data.ROLE_KEY = { TANK = "tank", HEALER = "healer", DAMAGER = "dps" }   -- C_LFGListRoles field names
-- A dungeon's slots (LFGBROWSE_DUNGEON_NUM_*_EXPECTED): one tank, one healer, three damage.
Data.DUNGEON = { TANK = 1, HEALER = 1, DAMAGER = 3 }

local secret = DUI.IsSecret
function Data.Plain(v) if secret(v) then return nil end return v end
local plain = Data.Plain

local function api() return type(C_LFGList) == "table" and C_LFGList or nil end

-- Guarded call to C_LFGList[name]; returns everything, or nil.
function Data.Ask(name, ...)
    local L = api()
    local fn = L and L[name]
    if type(fn) ~= "function" then return nil end
    local res = { pcall(fn, ...) }
    if not res[1] then return nil end
    return select(2, unpack(res))
end
local ask = Data.Ask

function Data.Level()
    local l = UnitLevel and plain(UnitLevel("player"))
    return type(l) == "number" and l or 1
end

-- Activities and categories

Data.activities = {}   -- id -> the game's info table, read once

function Data.Activity(id)
    if type(id) ~= "number" then return nil end
    local a = Data.activities[id]
    if a then return a end
    a = ask("GetActivityInfoTable", id)
    if type(a) ~= "table" then return nil end
    Data.activities[id] = a
    return a
end

-- Short name when there is one, like LFGUtil_GetActivityInfoName.
function Data.ActivityName(id)
    local a = Data.Activity(id)
    if not a then return "" end
    local short = plain(a.shortName)
    return (type(short) == "string" and short ~= "") and short or (plain(a.fullName) or "")
end

-- "13-18", "60", or nothing (LFD_LEVEL_FORMAT_RANGE / _SINGLE).
function Data.Levels(a)
    local lo, hi = a.minLevelSuggestion or 0, a.maxLevelSuggestion or 0
    if lo == 0 and hi == 0 then return "" end
    if lo == hi or hi == 0 then return tostring(lo) end
    return lo .. "-" .. hi
end

-- Activity color relative to the player's level (like the game's trivial and difficult
-- fonts): too low is dimmed, too high warns, otherwise plain.
function Data.LevelColor(a)
    local me = Data.Level()
    local lo, hi = a.minLevelSuggestion or 0, a.maxLevelSuggestion or 0
    if hi ~= 0 and hi < me then return Style.INK.OFF end
    if lo ~= 0 and lo > me then return Style.INK.WARN end
    return Style.INK.VALUE
end

-- The gear's "Show all levels" (Window.lua: Lfg.AllLevels).
local function filterOff()
    return ns.Window ~= nil and ns.Window.AllLevels() == true
end

-- A category's activities at the player's level (LFGUtil_GetFilteredActivities): the
-- suggested range must include it unless that filter is off. The player's listed
-- activities always stay.
function Data.Filtered(cat)
    local ids = ask("GetAvailableActivities", cat)
    if type(ids) ~= "table" then return {} end
    local listed = {}
    local entry = Data.Entry()
    for _, id in ipairs(entry and entry.activityIDs or {}) do listed[id] = true end
    local me, keepAll = Data.Level(), filterOff()
    local out = {}
    for _, id in ipairs(ids) do
        local a = Data.Activity(id)
        if a then
            local lo, hi = a.minLevelSuggestion or 0, a.maxLevelSuggestion or 0
            if keepAll or listed[id] or not ((lo > 0 and lo > me) or (hi > 0 and hi < me)) then out[#out + 1] = id end
        end
    end
    return out
end

-- What the categories were read for: level, level filter, listed activities. Any change
-- re-reads them, and so does LFG_LIST_AVAILABILITY_UPDATE (Data.Forget).
local cats, catsFor
local byName   -- activity name -> the game's info table, for every available activity
local byMap    -- instance map id -> the same table
local legacy   -- instance name -> { low, high } from the older dungeon list; read once, it does not change while you play
local function catsStamp()
    local e = Data.Entry()
    return Data.Level() .. "|" .. tostring(filterOff()) .. "|" .. table.concat(e and e.activityIDs or {}, ",")
end

function Data.Forget()
    Data.activities = {}
    byName, byMap = nil, nil   -- the older dungeon list (legacy) is kept
    cats, catsFor = nil, nil
end

-- The activity with this name (full or short, as the game words it in this language),
-- whatever the player's level: how an outside list, like a map's dungeon entrances,
-- finds the suggested levels. Read once, again after Data.Forget.
local function readNames()
    if not byName then
        byName, byMap = {}, {}
        for _, cat in ipairs(ask("GetAvailableCategories") or {}) do
            for _, id in ipairs(ask("GetAvailableActivities", cat) or {}) do
                local a = Data.Activity(id)
                if a then
                    for _, n in ipairs({ plain(a.fullName), plain(a.shortName) }) do
                        if type(n) == "string" and n ~= "" and not byName[n] then byName[n] = a end
                    end
                    local m = plain(a.mapID)
                    if type(m) == "number" and m > 0 and not byMap[m] then byMap[m] = a end
                end
            end
        end
    end
end

function Data.ActivityByName(name)
    if type(name) ~= "string" or name == "" then return nil end
    readNames()
    return byName[name]
end

-- The activity for this instance map id, the same way.
function Data.ActivityByMap(mapID)
    if type(mapID) ~= "number" then return nil end
    readNames()
    return byMap[mapID]
end

-- The group finder has no raids on Forever, but the game's older dungeon list still
-- knows every instance by id: GetLFGDungeonInfo returns name, type, subtype, then the
-- levels (minimum, maximum, recommended, recommended range). Read once, by name. An id with no
-- instance returns nothing, so 3000 is only a ceiling that keeps the scan finite, not a count.
local function legacyLevels()
    if legacy then return legacy end
    legacy = {}
    if type(GetLFGDungeonInfo) ~= "function" then return legacy end
    for id = 1, 3000 do
        local name, _, _, minLevel, maxLevel, _, minRec, maxRec = GetLFGDungeonInfo(id)
        name, minLevel, maxLevel, minRec, maxRec = plain(name), plain(minLevel), plain(maxLevel), plain(minRec), plain(maxRec)
        if type(name) == "string" and name ~= "" and not legacy[name] then
            local lo, hi = minRec, maxRec
            if not (type(lo) == "number" and type(hi) == "number" and lo > 0 and hi > 0) then lo, hi = minLevel, maxLevel end
            if type(lo) == "number" and type(hi) == "number" and lo > 0 and hi > 0 then legacy[name] = { lo, hi } end
        end
    end
    return legacy
end

-- The suggested levels of the instance with this name: { low, high }, from the group
-- finder when it has the activity, else from the game's older dungeon list (raids). raid: the
-- name may be inside the zone's, which a dungeon the group finder doesn't list must not match.
function Data.LevelsByName(name, raid, mapID)
    local a = Data.ActivityByMap(mapID)
    if not a and (type(name) ~= "string" or name == "") then return nil end
    a = a or Data.ActivityByName(name)
    if a then
        local lo, hi = a.minLevelSuggestion or 0, a.maxLevelSuggestion or 0
        if lo == 0 and hi == 0 then return nil end
        if lo == 0 then lo = hi elseif hi == 0 then hi = lo end
        return { lo, hi }
    end
    local list = legacyLevels()
    if list[name] then return list[name] end
    if not raid then return nil end
    -- The list says "Onyxia" where the zone is "Onyxia's Lair" (Guarida de Onyxia): the
    -- longest listed name inside the zone's name.
    local best, bestLen = nil, 3
    for key, range in pairs(list) do
        if #key > bestLen and name:find(key, 1, true) then best, bestLen = range, #key end
    end
    return best
end

-- Categories with something to do at the player's level: { id, name, auto }. Cached and
-- returned as the same table until an input changes, since every note keystroke and
-- roster change repaints the listing page.
function Data.Categories()
    local stamp = catsStamp()
    if cats and catsFor == stamp then return cats end
    local out = {}
    for _, id in ipairs(ask("GetAvailableCategories") or {}) do
        local c = ask("GetLfgCategoryInfo", id)
        if type(c) == "table" and #Data.Filtered(id) > 0 then
            out[#out + 1] = { id = id, name = plain(c.name) or "", auto = c.autoChooseActivity == true }
        end
    end
    cats, catsFor = out, stamp
    return out
end

function Data.Category(id)
    for _, c in ipairs(Data.Categories()) do if c.id == id then return c end end
    return nil
end

-- How List yourself (and Find's activity menu) sorts a category's activities: "level"
-- by suggested level (lowest first, none last) or "name" A to Z, from the
-- `activitySort` setting. Ties keep the game's order.
Data.SORTS = { "level", "name" }

local function levelKey(a)
    local lo, hi = a.minLevelSuggestion or 0, a.maxLevelSuggestion or 0
    if lo == 0 and hi == 0 then return math.huge, math.huge end
    if lo == 0 then lo = hi end
    if hi == 0 then hi = lo end
    return lo, hi
end

local function gameOrder(x, y)
    local ox, oy = x.info.orderIndex or 0, y.info.orderIndex or 0
    if ox ~= oy then return ox < oy end
    if x.name ~= y.name then return x.name < y.name end
    return x.id < y.id
end

local ORDER = {
    level = function(x, y)
        local xl, xh = levelKey(x.info)
        local yl, yh = levelKey(y.info)
        if xl ~= yl then return xl < yl end
        if xh ~= yh then return xh < yh end
        return gameOrder(x, y)
    end,
    name = function(x, y)
        local xn, yn = x.name:lower(), y.name:lower()
        if xn ~= yn then return xn < yn end
        return gameOrder(x, y)
    end,
}

function Data.SortMode()
    local mode = ns.Setting and ns.Setting("activitySort")
    return ORDER[mode] and mode or "level"
end

-- What Find's activity menu offers: the category's activities at the player's level,
-- plus favorites the server still lists at any level.
function Data.Offered(cat)
    local out = Data.Filtered(cat)
    local fav = ns.Filters and ns.Filters.Favorites()
    if not fav or not next(fav) then return out end
    local seen = {}
    for _, id in ipairs(out) do seen[id] = true end
    for _, id in ipairs(ask("GetAvailableActivities", cat) or {}) do
        id = plain(id)
        if fav[id] and not seen[id] and Data.Activity(id) then out[#out + 1] = id end
    end
    return out
end

-- A category's activities under their groups (groups in the game's order,
-- LFGUtil_SortActivityGroupIDs), each group sorted by Data.SortMode. offered: Find's
-- menu, with favorites at any level, listed first.
function Data.Groups(cat, offered)
    local byGroup, groups = {}, {}
    for _, id in ipairs(offered and Data.Offered(cat) or Data.Filtered(cat)) do
        local a = Data.Activity(id)
        local gid = a.groupFinderActivityGroupID or 0
        if not byGroup[gid] then
            local name, order = ask("GetActivityGroupInfo", gid)
            byGroup[gid] = { id = gid, name = plain(name) or "", order = plain(order) or 0, acts = {} }
            groups[#groups + 1] = byGroup[gid]
        end
        table.insert(byGroup[gid].acts, { id = id, name = Data.ActivityName(id), info = a })
    end
    table.sort(groups, function(x, y)
        if x.order ~= y.order then return x.order < y.order end
        if x.name ~= y.name then return x.name < y.name end
        return x.id < y.id
    end)
    local order = ORDER[Data.SortMode()]
    local fav = offered and ns.Filters and ns.Filters.Favorites() or {}
    local function sort(x, y)
        local fx, fy = fav[x.id] == true, fav[y.id] == true
        if fx ~= fy then return fx end
        return order(x, y)
    end
    for _, g in ipairs(groups) do table.sort(g.acts, sort) end
    return groups
end

-- The player's listing and group

-- The player's listing (plain), or nil.
function Data.Entry()
    if not ask("HasActiveEntryInfo") then return nil end
    local e = ask("GetActiveEntryInfo")
    if type(e) ~= "table" or secret(e.activityIDs) or type(e.activityIDs) ~= "table" then return nil end
    return e
end

-- LFGListingUtil_CanEditListing: solo, or group leader.
function Data.CanEdit()
    if not (IsInGroup and IsInGroup()) then return true end
    return UnitIsGroupLeader ~= nil and UnitIsGroupLeader("player") == true
end

function Data.GroupSize()
    if not (IsInGroup and IsInGroup()) then return 1 end
    local n = GetNumGroupMembers and plain(GetNumGroupMembers())
    return type(n) == "number" and n or 1
end

-- In a group of their own. The game's listing page checks the home party, so an
-- instance group alone still lists solo.
function Data.Grouped()
    return IsInGroup ~= nil and IsInGroup(LE_PARTY_CATEGORY_HOME) == true
end

-- Roles the player lists with (C_LFGListRoles), and the ones the game recommends for
-- the class (UnitGetAvailableRoles). Recommendations only; the game's page offers all
-- three to everyone. Never C_LFGList.GetAvailableRoles, which is spec-based, and an
-- Arms warrior can still list as a tank.
function Data.Roles()
    local R = type(C_LFGListRoles) == "table" and C_LFGListRoles or nil
    local ok, r = false, nil
    if R and R.GetRoles then ok, r = pcall(R.GetRoles) end
    r = (ok and type(r) == "table") and r or {}
    return { tank = r.tank == true, healer = r.healer == true, dps = r.dps == true }
end

function Data.SetRoles(roles)
    local R = type(C_LFGListRoles) == "table" and C_LFGListRoles or nil
    if not (R and R.SetRoles) then return false end
    local ok, took = DUI.SafeReturn(R.SetRoles, { tank = roles.tank == true, healer = roles.healer == true, dps = roles.dps == true })
    return ok and took == true
end

-- In a group the role is a single pick (the game's listing menu calls UnitSetRole and
-- the answer is PLAYER_ROLES_ASSIGNED). nil: none, or secret.
function Data.GroupRole()
    return UnitGroupRolesAssigned and plain(UnitGroupRolesAssigned("player")) or nil
end

function Data.SetGroupRole(role)
    if type(UnitSetRole) == "function" then pcall(UnitSetRole, "player", role) end
end

function Data.Recommended()
    local t, h, d
    if type(UnitGetAvailableRoles) == "function" then t, h, d = UnitGetAvailableRoles("player") end
    t, h, d = plain(t), plain(h), plain(d)
    if t == nil and h == nil and d == nil then return { tank = true, healer = true, dps = true } end
    return { tank = t == true, healer = h == true, dps = d == true }
end

-- Playstyles (Enum.LFGEntryGeneralPlaystyle). A new listing needs one
-- (GROUP_FINDER_PLAYSTYLE_REQUIRED) and results carry theirs.

Data.PLAYSTYLES = { 1, 2, 3, 4 }   -- Learning, FunRelaxed, FunSerious, Expert

-- Voice chat (Enum.LFGEntryVoiceMode): what a listing says its group talks on, in the game's own
-- words (VOICE_CHAT_MODE_*), in the game's order. Discord is offered only while the game has it on
-- (C_Discord.IsVoiceEnabled), as its own page does.
function Data.VoiceWord(mode)
    local e = Enum.LFGEntryVoiceMode
    local words = { [e.None] = VOICE_CHAT_MODE_NONE, [e.Discord] = VOICE_CHAT_MODE_DISCORD,
        [e.Legacy] = VOICE_CHAT_MODE_LEGACY, [e.Custom] = VOICE_CHAT_MODE_CUSTOM }
    return words[mode]
end

function Data.VoiceModes()
    local e = type(Enum) == "table" and Enum.LFGEntryVoiceMode
    if type(e) ~= "table" then return {} end
    local out = { e.None }
    if type(C_Discord) == "table" and type(C_Discord.IsVoiceEnabled) == "function" and C_Discord.IsVoiceEnabled() then
        out[#out + 1] = e.Discord
    end
    out[#out + 1] = e.Legacy
    out[#out + 1] = e.Custom
    return out
end

-- Where the choice starts, as the game's page does (LFGListingMixin:OnShow): the voice channel
-- you are in, Discord's or Legacy's by its provider, else None.
function Data.StartVoice()
    local e = type(Enum) == "table" and Enum.LFGEntryVoiceMode
    if type(e) ~= "table" then return nil end
    if type(C_VoiceChat) ~= "table" or not C_VoiceChat.GetActiveChannelID or not C_VoiceChat.GetActiveChannelID() then
        return e.None
    end
    local discord = type(Enum.VoiceProviderID) == "table" and Enum.VoiceProviderID.Discord
    if C_VoiceChat.GetActiveVoiceProviderID and C_VoiceChat.GetActiveVoiceProviderID() == discord then return e.Discord end
    return e.Legacy
end

-- Writes the pick to voiceProvider as the game does when List me / Update goes out: only for
-- Discord or Legacy (None and Other leave it), only when it differs, never mid-fight.
function Data.SaveVoice(mode)
    local e = type(Enum) == "table" and Enum.LFGEntryVoiceMode
    if type(e) ~= "table" or type(SetCVar) ~= "function" or InCombatLockdown() then return end
    if mode ~= e.Discord and mode ~= e.Legacy then return end
    local providers = Enum.VoiceProviderID
    if type(providers) ~= "table" then return end
    local want = mode == e.Discord and providers.Discord or providers.Legacy
    if tonumber(GetCVar("voiceProvider")) ~= want then DUI.SafeCall(SetCVar, "voiceProvider", want) end
end

function Data.NoVoice()
    local e = type(Enum) == "table" and Enum.LFGEntryVoiceMode
    return e and e.None
end

-- The game's label ("Learning", "Relaxed", "Competitive", "Carry Offered"), or nil.
function Data.PlaystyleWord(id)
    if type(id) ~= "number" or id < 1 or id > 4 then return nil end
    if type(GetGeneralPlaystyleString) == "function" then
        local ok, s = pcall(GetGeneralPlaystyleString, id)
        s = ok and plain(s) or nil
        if type(s) == "string" and s ~= "" then return s end
    end
    local s = _G["GROUP_FINDER_GENERAL_PLAYSTYLE" .. id]
    if type(s) == "string" and s ~= "" then return s end
    return DUI.L[({ "Learning", "Relaxed", "Competitive", "Carry Offered" })[id]]
end

-- Playstyle color by meaning: easygoing green, serious soft red, carry gold. Unknown
-- ones get none.
local STYLE_INK = { "GOOD", "GOOD", "DAMAGE", "MONEY" }
function Data.PlaystyleInk(id)
    local role = id and STYLE_INK[id]
    return role and Style.INK[role] or nil
end

-- Search results

-- A listing's size (the largest among its activities,
-- LFGBrowseUtil_GetBestDisplayTypeForActivityIDs) and the names of its activities.
local function named(out)
    local size, names = 0, {}
    for _, aid in ipairs(out.acts) do
        local a = Data.Activity(aid)
        if a and (a.maxNumPlayers or 0) > size then size = a.maxNumPlayers end
        names[#names + 1] = Data.ActivityName(aid)
    end
    out.size = size
    out.text = #names == 1 and names[1] or table.concat(names, ", ")
    return out
end

-- One listing as the window shows it, or nil (gone, or its basics are secret).
-- { id, acts (ids), text (activity), leader { name, class, level },
-- members { { name, class, level, role, leader } }, solo, size (activity's max, 0 none),
-- counts (the game's), roles (a solo player's lfgRoles), note, age, mine, delisted,
-- newcomers, style (playstyle label), styleInk (its color) }
-- Members and leader carry zone (the client's areaName; a solo player is their own
-- leader), nil when not given.
function Data.Result(id)
    local r = ask("GetSearchResultInfo", id)
    if type(r) ~= "table" then return nil end
    local n, acts = plain(r.numMembers), plain(r.activityIDs)
    if type(n) ~= "number" or type(acts) ~= "table" then return nil end
    local out = { id = id, acts = acts, mine = plain(r.hasSelf) == true, delisted = plain(r.isDelisted) == true,
        age = plain(r.age), note = plain(r.comment), newcomers = plain(r.newPlayerFriendly) == true,
        style = Data.PlaystyleWord(plain(r.generalPlaystyle)), styleInk = Data.PlaystyleInk(plain(r.generalPlaystyle)),
        styleID = plain(r.generalPlaystyle), solo = n <= 1, members = {} }
    if type(out.note) == "string" and out.note == "" then out.note = nil end
    for i = 1, n do
        local m = ask("GetSearchResultPlayerInfo", id, i)
        if type(m) == "table" then
            local zone = plain(m.areaName)
            out.members[#out.members + 1] = { name = plain(m.name), class = plain(m.classFilename), level = plain(m.level),
                role = plain(m.assignedRole), leader = plain(m.isLeader) == true or i == 1, zone = zone ~= "" and zone or nil }
            if i == 1 then
                local lr = plain(m.lfgRoles)
                if type(lr) == "table" then out.roles = { tank = plain(lr.tank) == true, healer = plain(lr.healer) == true, dps = plain(lr.dps) == true } end
            end
        end
    end
    local lead = out.members[1] or {}
    out.leader = { name = lead.name or plain(r.leaderName), class = lead.class, level = lead.level, zone = lead.zone }
    local c = ask("GetSearchResultMemberCounts", id)
    out.counts = type(c) == "table" and c or {}
    return named(out)
end

-- The player's own listing as a result, read from the listing itself. A search made
-- right after listing can come back without it (the server hasn't caught up), and the
-- player should never have to Refresh to see that they're listed. nil when not listed.
function Data.Mine()
    local e = Data.Entry()
    if not e then return nil end
    local acts = {}
    for _, aid in ipairs(e.activityIDs) do
        local v = plain(aid)
        if type(v) == "number" then acts[#acts + 1] = v end
    end
    if #acts == 0 then return nil end
    local style = plain(e.generalPlaystyle)
    local out = { id = "mine", acts = acts, mine = true, note = plain(e.comment), newcomers = plain(e.newPlayerFriendly) == true,
        style = Data.PlaystyleWord(style), styleInk = Data.PlaystyleInk(style), styleID = style, members = {}, counts = {} }
    if type(out.note) ~= "string" or out.note == "" then out.note = nil end
    if type(Data.listedAt) == "number" then out.age = math.max(0, GetTime() - Data.listedAt) end
    -- The home group, the way the game lists it; alone, just the player.
    local units = { "player" }
    if Data.Grouped() then
        local n = Data.GroupSize()
        local raid = IsInRaid and IsInRaid() == true
        for i = 1, raid and n or n - 1 do units[#units + 1] = (raid and "raid" or "party") .. i end
    end
    local seen = {}
    for _, unit in ipairs(units) do
        if unit == "player" or (plain(UnitExists(unit)) == true and plain(UnitIsUnit(unit, "player")) ~= true) then
            local name = plain(DUI.UnitName(unit))
            local _, class = UnitClass(unit)
            local role = plain(UnitGroupRolesAssigned(unit))
            local m = { name = name, class = plain(class), level = plain(UnitLevel(unit)), role = role,
                leader = plain(UnitIsGroupLeader(unit)) == true }
            if unit == "player" then
                local zone = plain(GetRealZoneText())
                m.zone = (type(zone) == "string" and zone ~= "") and zone or nil
            end
            out.members[#out.members + 1] = m
            if type(role) == "string" then seen[role] = (seen[role] or 0) + 1 end
        end
    end
    for _, role in ipairs(Data.ROLES) do out.counts[role] = seen[role] or 0 end
    out.solo = #out.members <= 1
    if out.solo then out.roles = Data.Roles() end
    local lead = out.members[1]
    for _, m in ipairs(out.members) do if m.leader then lead = m; break end end
    out.leader = { name = lead.name, class = lead.class, level = lead.level, zone = lead.zone }
    return named(out)
end

-- How many of each role a group has and still wants, plus how many more places are open
-- to anyone: have, open, free. The wanted roles are the game's REMAINING counts.
function Data.Places(r)
    local have, open = {}, {}
    local wanted = 0
    for _, role in ipairs(Data.ROLES) do
        have[role] = plain(r.counts[role]) or 0
        open[role] = plain(r.counts[role .. "_REMAINING"]) or 0
        wanted = wanted + open[role]
    end
    -- The game's remaining counts can be off for an activity (four tanks, five
    -- healers and two damage still wanted by a five-player group of four). Its own
    -- list draws only the activity's size, so the places never add up to more than
    -- the room left. A five-player group's come from the usual shape. A bigger group's
    -- have no shape to go by: its places stay open to anyone, as the game's list draws
    -- them (an empty slot with no role), never trimmed in role order (all tanks).
    local room = math.max(0, (r.size or 0) - #(r.members or {}))
    if (r.size or 0) > 0 and wanted > room then
        for _, role in ipairs(Data.ROLES) do
            open[role] = r.size == 5 and math.max(0, Data.FIVE_SHAPE[role] - have[role]) or 0
        end
        local left = room
        for _, role in ipairs(Data.ROLES) do
            open[role] = math.min(open[role], left)
            left = left - open[role]
        end
        wanted = room - left
    end
    local free = (r.size or 0) > 0 and math.max(0, room - wanted) or 0
    return have, open, free
end
Data.FIVE_SHAPE = { TANK = 1, HEALER = 1, DAMAGER = 3 }

-- Who comes first (Order.Sort): groups and players listed alone each in their own
-- order, your listing, friends and guild members before the rest. Browse splits them
-- into their sections again, keeping this order.
function Data.Sort(list)
    local groups, solo = {}, {}
    for _, r in ipairs(list) do
        if r.solo then solo[#solo + 1] = r else groups[#groups + 1] = r end
    end
    ns.Order.Sort(groups, false)
    ns.Order.Sort(solo, true)
    for i = #list, 1, -1 do list[i] = nil end
    for _, r in ipairs(groups) do list[#list + 1] = r end
    for _, r in ipairs(solo) do list[#list + 1] = r end
    return list
end

-- In a boss fight (chat lockdown) the client hides every listing: each reads secret
-- but its id. Judged by the first listing that answers, as its member count is never
-- missing otherwise.
local function hiddenNow(ids)
    for _, id in ipairs(ids) do
        local v = plain(id)
        local info = v and ask("GetSearchResultInfo", v)
        if type(info) ~= "nil" then
            return type(info) ~= "table" or secret(info.numMembers)
        end
    end
    return false
end

-- The last search's results (GetFilteredSearchResults), read and sorted, and whether
-- the client is hiding them (a boss fight): then the list is empty.
function Data.Results()
    local _, ids = ask("GetFilteredSearchResults")
    ids = type(ids) == "table" and ids or {}
    if hiddenNow(ids) then return {}, true end
    local out = {}
    for _, id in ipairs(ids) do
        local r = plain(id) and Data.Result(id)
        if r then out[#out + 1] = r end
    end
    return Data.Sort(out), false
end

-- Invite: a solo listed player, when the player is alone, leads or assists
-- (LFGBrowseUtil_GetInviteActionForResult).
-- The player's own side of it: alone, or leading or assisting a group.
function Data.MayInvite()
    if not (IsInGroup and IsInGroup()) then return true end
    return (UnitIsGroupLeader and UnitIsGroupLeader("player") == true) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player") == true) or false
end

function Data.CanInvite(r)
    if not (r and r.solo and not r.mine and r.leader.name) then return false end
    return Data.MayInvite()
end

-- Invite someone from the Who list: the same side of it, and not yourself.
function Data.CanInviteName(name)
    if type(name) ~= "string" or name == "" then return false end
    if UnitName and name == UnitName("player") then return false end
    return Data.MayInvite()
end

-- Whispers and invites, done the game's way

function Data.Whisper(name)
    if type(name) ~= "string" or name == "" then return end
    DUI.Pad.Whisper({ name = name })
end

function Data.Invite(name)
    if type(name) ~= "string" or name == "" then return end
    if type(C_PartyInfo) == "table" and type(C_PartyInfo.InviteUnit) == "function" then
        C_PartyInfo.InviteUnit(name)
    elseif type(InviteUnit) == "function" then
        InviteUnit(name)
    end
end

-- Who list

-- { { name, guild, level, race, class (label), token, zone } }, plus the total the
-- server found (more than 50 come back as 50).
function Data.Who()
    local F = type(C_FriendList) == "table" and C_FriendList or nil
    if not (F and F.GetNumWhoResults and F.GetWhoInfo) then return {}, 0 end
    local ok, num, total = pcall(F.GetNumWhoResults)
    num, total = ok and plain(num) or 0, ok and plain(total) or 0
    local out = {}
    for i = 1, (type(num) == "number" and num or 0) do
        local w = F.GetWhoInfo(i)
        if type(w) == "table" then
            out[#out + 1] = { name = plain(w.fullName), guild = plain(w.fullGuildName), level = plain(w.level), race = plain(w.raceStr),
                class = plain(w.classStr), token = plain(w.filename), zone = plain(w.area) }
        end
    end
    return out, type(total) == "number" and total or #out
end
