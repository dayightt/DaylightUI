-- Data for the guild window: the guild's club, its members read into plain rows,
-- the player's guild rights, and the game's own sort rules for the roster.
--
-- The guild is a club (C_Club). Its member list and every member's fields are
-- secret in chat lockdown (boss fights, battlegrounds), and the client then also
-- refuses the secret member ids back from addon code. So the list is read only
-- while chat isn't locked down; during a lockdown the last plain read stays,
-- Locked() says so, and nothing is asked again until it ends.
--
-- C_Club answers nothing until the clubs have loaded (INITIAL_CLUBS_LOADED), so
-- nothing is asked before that.

local _, DUI = ...
DUI.Guild = DUI.Guild or {}
local ns = DUI.Guild

local Data = {}
ns.Data = Data

local secret = DUI.IsSecret
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function yes(fn, ...) return type(fn) == "function" and fn(...) == true end

local function club() return type(C_Club) == "table" and C_Club or nil end
local function guildInfo() return type(C_GuildInfo) == "table" and C_GuildInfo or nil end

-- The game's presence values (Enum.ClubMemberPresence) as words, and the default
-- order's place for each (CommunitiesUtil PRESENCE_SORT_ORDER).
local PRESENCE = { Unknown = "unknown", Online = "online", OnlineMobile = "mobile", Offline = "offline", Away = "away", Busy = "busy" }
Data.PRESENCE_ORDER = { online = 1, mobile = 2, away = 3, busy = 4, offline = 5, unknown = 6 }
local presenceWord
local function presenceOf(v)
    if not presenceWord then
        presenceWord = {}
        for name, value in pairs(type(Enum) == "table" and Enum.ClubMemberPresence or {}) do presenceWord[value] = PRESENCE[name] end
    end
    return presenceWord[num(v)] or "unknown"
end

local state = { rows = {}, ready = false, started = false }

-- Whether the client has loaded the clubs: C_Club answers nothing before.
function Data.Ready() return state.ready end

local function chatLocked()
    return type(C_ChatInfo) == "table" and type(C_ChatInfo.InChatMessagingLockdown) == "function"
        and C_ChatInfo.InChatMessagingLockdown() == true
end

-- Chat lockdown: the roster can't be read now (the last plain read stays shown).
function Data.Locked()
    return chatLocked() or state.lockedRead == true
end

function Data.ClubId()
    if not state.ready then return nil end
    local C = club()
    local id = C and type(C.GetGuildClubId) == "function" and C.GetGuildClubId() or nil
    if secret(id) then return nil end
    return id
end

-- The guild: its club id and name, or nil when not in one.
function Data.Club()
    if not yes(IsInGuild) then return nil end
    local id = Data.ClubId()
    local info = id and club().GetClubInfo(id)
    local name = type(info) == "table" and str(info.name) or nil
    if not name and type(GetGuildInfo) == "function" then name = str((GetGuildInfo("player"))) end
    return { id = id, name = name }
end

-- Elapsed time since a member was last online, in hours, from the client's
-- year/month/day/hour fields (each one "time since", TimeUtil.GetRecentTimeDate).
local function hoursSince(info)
    local y, m, d, h = num(info.lastOnlineYear), num(info.lastOnlineMonth), num(info.lastOnlineDay), num(info.lastOnlineHour)
    if not (y or m or d or h) then return nil end
    return (y or 0) * 8760 + (m or 0) * 730 + (d or 0) * 24 + (h or 0)
end

local function classOf(id)
    local CI = type(C_CreatureInfo) == "table" and C_CreatureInfo or nil
    local info = id and CI and type(CI.GetClassInfo) == "function" and CI.GetClassInfo(id) or nil
    return type(info) == "table" and str(info.classFile) or nil, type(info) == "table" and str(info.className) or nil
end

local function raceOf(id)
    local CI = type(C_CreatureInfo) == "table" and C_CreatureInfo or nil
    local info = id and CI and type(CI.GetRaceInfo) == "function" and CI.GetRaceInfo(id) or nil
    return type(info) == "table" and str(info.raceName) or nil
end

-- One member as a plain row; nil when the client handed back secrets.
local function row(info, order)
    if type(info) ~= "table" or secret(info.name) then return nil end
    local r = {
        id = num(info.memberId), name = str(info.name), guid = str(info.guid), classID = num(info.classID),
        level = num(info.level), zone = str(info.zone), rankOrder = num(info.guildRankOrder), rank = str(info.guildRank),
        note = str(info.memberNote), officerNote = str(info.officerNote), presence = presenceOf(info.presence),
        isSelf = info.isSelf == true, faction = num(info.faction), role = num(info.role), remote = info.isRemoteChat == true,
        race = raceOf(num(info.race)), order = order,
    }
    r.class, r.className = classOf(r.classID)
    r.online = r.presence ~= "offline" and r.presence ~= "unknown"
    if not r.online then
        r.lastOnline = hoursSince(info)
        if r.lastOnline then
            r.since = { num(info.lastOnlineYear) or 0, num(info.lastOnlineMonth) or 0, num(info.lastOnlineDay) or 0, num(info.lastOnlineHour) or 0 }
        end
    end
    return r
end

-- CommunitiesUtil CompareMembers: presence, then level (highest first), rank
-- order, role, name, member id.
local function compareDefault(a, b)
    local pa, pb = Data.PRESENCE_ORDER[a.presence], Data.PRESENCE_ORDER[b.presence]
    if pa ~= pb then return pa < pb end
    if a.level and b.level and a.level ~= b.level then return a.level > b.level end
    if a.rankOrder and b.rankOrder and a.rankOrder ~= b.rankOrder then return a.rankOrder < b.rankOrder end
    if (a.role or 0) ~= (b.role or 0) then return (a.role or 0) < (b.role or 0) end
    if a.name and b.name and a.name ~= b.name then return a.name < b.name end
    if (a.name ~= nil) ~= (b.name ~= nil) then return a.name ~= nil end
    return (a.id or 0) < (b.id or 0)
end
Data.CompareDefault = compareDefault

local function read()
    local id = Data.ClubId()
    if not id or not yes(IsInGuild) then
        state.rows, state.lockedRead = {}, false
        return
    end
    local ids = club().GetClubMembers(id)
    if type(ids) ~= "table" then state.rows = {}; return end
    local rows = {}
    for i, memberId in ipairs(ids) do
        -- A secret id means chat lockdown the client didn't report: keep the last read.
        if secret(memberId) then state.lockedRead = true; return end
        local r = row(club().GetMemberInfo(id, memberId), i)
        if not r then state.lockedRead = true; return end
        rows[#rows + 1] = r
    end
    state.lockedRead = false
    table.sort(rows, compareDefault)
    state.rows = rows
end

-- The members as plain rows, in the game's default order. During chat lockdown
-- the last read (or none) stays. A lockdown the client didn't report is tried
-- again on the next change: the first secret id ends that try at once.
function Data.Members()
    if state.dirty and state.ready and not chatLocked() then
        state.dirty = false
        read()
    end
    return state.rows
end

-- CommunitiesMemberList CompareMembersByAttribute: nil last, strings with the
-- client's compare, numbers highest first.
local function compareBy(a, b, key)
    local x, y = a[key], b[key]
    if x == nil and y == nil then return nil end
    if x == nil then return false end
    if y == nil then return true end
    if type(x) == "string" then
        local c = type(strcmputf8i) == "function" and strcmputf8i(x, y) or (x < y and -1 or x > y and 1 or 0)
        if c == 0 then return nil end
        return c < 0
    end
    if type(x) == "number" then
        if x == y then return nil end
        return x > y
    end
    return nil
end

-- A sorted copy of rows by a column, as the game's column header sorts
-- (CommunitiesMemberListMixin:SortByColumnIndex): "name" is the server's own
-- order; "zone" puts members with a last-online time first, longest away first;
-- any other key compares the two the other way round unless reversed, so a
-- number column starts lowest first; ties fall back to the default order.
function Data.Sort(rows, key, reverse)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r end
    if key == "name" then
        table.sort(out, function(a, b) return (a.order or 0) < (b.order or 0) end)
        if reverse then
            local n = #out
            for i = 1, math.floor(n / 2) do out[i], out[n - i + 1] = out[n - i + 1], out[i] end
        end
        return out
    end
    if key == "zone" then
        table.sort(out, function(a, b)
            if reverse then a, b = b, a end
            if a.lastOnline and b.lastOnline then
                if a.lastOnline ~= b.lastOnline then return a.lastOnline > b.lastOnline end
                return compareDefault(a, b)
            elseif a.lastOnline then return true
            elseif b.lastOnline then return false end
            local c = compareBy(a, b, "zone")
            if c == nil then return compareDefault(a, b) end
            return c
        end)
        return out
    end
    table.sort(out, function(a, b)
        local c
        if reverse then c = compareBy(a, b, key) else c = compareBy(b, a, key) end
        if c == nil then return compareDefault(a, b) end
        return c
    end)
    return out
end

-- The player's guild rights, each a plain true or false.
function Data.Rights()
    local G = guildInfo() or {}
    local inGuild = yes(IsInGuild)
    local function can(fn) return inGuild and yes(fn) end
    return {
        invite = can(CanGuildInvite), promote = can(CanGuildPromote), demote = can(CanGuildDemote),
        remove = can(CanGuildRemove), editNote = can(CanEditPublicNote), motd = can(CanEditMOTD),
        info = can(CanEditGuildInfo), impeach = can(CanReplaceGuildMaster), leader = can(IsGuildLeader),
        viewOfficer = can(G.CanViewOfficerNote), editOfficer = can(G.CanEditOfficerNote),
        officer = can(G.IsGuildOfficer), speak = can(G.CanSpeakInGuildChat),
    }
end

-- Asks the server for a fresh roster (the game's window does this on show).
function Data.Request()
    local G = guildInfo()
    if G and type(G.GuildRoster) == "function" and yes(IsInGuild) then G.GuildRoster() end
    -- The game's member list focuses the club's members when it shows one, so
    -- the client keeps their presence current.
    local C, id = club(), Data.ClubId()
    if C and id ~= nil and state.ready and type(C.FocusMembers) == "function" then C.FocusMembers(id) end
end

-- Whether the client has the guild's members yet (the game shows a spinner until then).
function Data.MembersReady()
    local C, id = club(), Data.ClubId()
    if not (state.ready and C and id ~= nil and type(C.AreMembersReady) == "function") then return state.ready end
    return C.AreMembersReady(id) ~= false
end

-- The message of the day as last seen plain. C_GuildInfo.GetMOTD is a restricted
-- call, read only inside a click (Data.ReadMotd); the game's GUILD_MOTD event
-- brings each new one, secret in chat lockdown, when the last plain one stays.
function Data.Motd() return state.motd end
function Data.SetMotd(text)
    if type(text) ~= "string" or secret(text) or text == state.motd then return end
    state.motd = text
    DUI.Fire("GuildMotd", text)
end
-- From a click or key handler only, and never in a fight or under the client's
-- restrictions: the game blocks it there even from a click (seen in game).
function Data.ReadMotd()
    if DUI.Restricted() then return end
    local G = guildInfo()
    if G and type(G.GetMOTD) == "function" and yes(IsInGuild) then Data.SetMotd(G.GetMOTD()) end
end

-- While the window shows, the server's "you may ask again" is taken up, as the
-- game's window does on GUILD_ROSTER_UPDATE.
function Data.Watch(on) state.watching = on and true or nil end

-- The roster is also read while the window is closed, so a battleground or boss
-- fight that starts before it was ever opened still has a list to show. A big
-- guild's presence changes come often, so that read waits until READ_EVERY
-- seconds have passed since the last one.
Data.READ_EVERY = 30
local function readLater()
    if state.readPending then return end
    local now = GetTime()
    local wait = math.max(0, (state.readAt or -math.huge) + Data.READ_EVERY - now)
    state.readPending = true
    C_Timer.After(wait, function()
        state.readPending = nil
        if not state.dirty then return end
        state.readAt = GetTime()
        Data.Members()
    end)
end

local changed = DUI.Soon(function()
    state.dirty = true
    DUI.Fire("GuildRoster")
    if state.ready and not chatLocked() then readLater() end
end)

local EVENTS = { "PLAYER_GUILD_UPDATE", "GUILD_RANKS_UPDATE", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED",
    "CLUB_MEMBERS_UPDATED", "CLUB_MEMBER_ADDED", "CLUB_MEMBER_REMOVED", "CLUB_MEMBER_ROLE_UPDATED", "CLUB_UPDATED",
    "CLUB_ADDED", "CLUB_REMOVED", "CLUB_SELF_MEMBER_ROLE_UPDATED", "ADDON_RESTRICTION_STATE_CHANGED" }

function Data.Start()
    if state.started then return end
    state.started = true
    state.dirty = true
    DUI.RegisterEvent("INITIAL_CLUBS_LOADED", function()
        state.ready = true
        changed()
    end)
    -- After a /reload the clubs may already be loaded without the event coming
    -- again (a guess, not seen in game yet): C_Club answering at all says so.
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        local C = club()
        if not state.ready and C and type(C.IsEnabled) == "function" and C.IsEnabled() ~= nil then
            state.ready = true
            changed()
        end
    end)
    DUI.RegisterEvent("GUILD_ROSTER_UPDATE", function(_, canRequest)
        if canRequest == true and state.watching then Data.Request() end
        changed()
    end)
    for _, e in ipairs(EVENTS) do DUI.RegisterEvent(e, function() changed() end) end
    DUI.RegisterEvent("GUILD_MOTD", function(_, text) Data.SetMotd(text) end)
end
