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

local state = { rows = {}, named = {}, ready = false, started = false }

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

-- Class and race names never change, and a roster asks for the same dozen on
-- every member, so each is kept once the client has answered.
local classes, races = {}, {}
local function classOf(id)
    if not id then return nil end
    local known = classes[id]
    if not known then
        local CI = type(C_CreatureInfo) == "table" and C_CreatureInfo or nil
        local info = CI and type(CI.GetClassInfo) == "function" and CI.GetClassInfo(id) or nil
        if type(info) ~= "table" then return nil end
        known = { str(info.classFile), str(info.className) }
        if known[1] and known[2] then classes[id] = known end
    end
    return known[1], known[2]
end

local function raceOf(id)
    if not id then return nil end
    if races[id] then return races[id] end
    local CI = type(C_CreatureInfo) == "table" and C_CreatureInfo or nil
    local info = CI and type(CI.GetRaceInfo) == "function" and CI.GetRaceInfo(id) or nil
    races[id] = type(info) == "table" and str(info.raceName) or nil
    return races[id]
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

-- The member ids to read, or nil when there is nothing to (the list is then empty).
local function memberIds()
    local id = Data.ClubId()
    if not id or not yes(IsInGuild) then
        state.rows, state.lockedRead = {}, false
        return nil
    end
    local ids = club().GetClubMembers(id)
    if type(ids) ~= "table" then state.rows = {}; return nil end
    return ids, id
end

-- Reads one member into rows. A secret means chat lockdown the client didn't
-- report: false, and the last read stays.
local function take(rows, id, memberId, i)
    local r = not secret(memberId) and row(club().GetMemberInfo(id, memberId), i) or nil
    if not r then state.lockedRead = true; return false end
    rows[#rows + 1] = r
    return true
end

local function finish(rows)
    state.lockedRead = false
    table.sort(rows, compareDefault)
    state.rows, state.hasRead = rows, true
end

local function read()
    local ids, id = memberIds()
    if not ids then return end
    local rows = {}
    for i, memberId in ipairs(ids) do
        if not take(rows, id, memberId, i) then return end
    end
    finish(rows)
end

-- Reads again only the members the client named. Each gets a new row in a new
-- list, so a row someone still holds never changes under them. A member not on
-- the list yet, or more than NAMED_MOST of them, means the whole list.
Data.NAMED_MOST = 20
local function readNamed()
    local names, count = state.named, 0
    state.named = {}
    for _ in pairs(names) do count = count + 1 end
    local id = Data.ClubId()
    if count > Data.NAMED_MOST or not id or not yes(IsInGuild) then return read() end
    local rows, fresh = {}, {}
    for _, was in ipairs(state.rows) do
        if was.id ~= nil and names[was.id] then
            local info = club().GetMemberInfo(id, was.id)
            if type(info) ~= "table" then return read() end
            local r = row(info, was.order)
            if not r then state.lockedRead = true; return end
            fresh[#fresh + 1] = r
        else
            rows[#rows + 1] = was
        end
    end
    if #fresh ~= count then return read() end
    for _, r in ipairs(fresh) do
        local at = #rows + 1
        for i = 1, #rows do
            if compareDefault(r, rows[i]) then at = i; break end
        end
        table.insert(rows, at, r)
    end
    state.rows = rows
end

-- The members as plain rows, in the game's default order. During chat lockdown
-- the last read (or none) stays. A lockdown the client didn't report is tried
-- again on the next change: the first secret id ends that try at once. A read
-- still running in the background is dropped for a whole one now.
function Data.Members()
    if state.ready and not chatLocked() then
        if state.dirty or state.job then
            -- With no roster events heard yet, nothing would say the list is old.
            state.dirty = not state.listening
            state.job, state.named = nil, {}
            read()
        elseif next(state.named) ~= nil then
            readNamed()
        end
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
-- seconds have passed since the last one, and for the end of a fight once there
-- is a list at all. It takes SLICE members a frame, and the new list replaces
-- the old one when it's whole.
Data.READ_EVERY = 30
Data.SLICE = 50

local function waiting() return state.dirty or next(state.named) ~= nil end
local function inUse() return ns.Window ~= nil and ns.Window.Ours() end
local function fighting() return state.hasRead and InCombatLockdown() end

local background
local function slice(job)
    if state.job ~= job then return end
    local held = fighting()
    if held or chatLocked() or Data.ClubId() ~= job.club then
        state.job, state.dirty = nil, true
        if held then DUI.AfterCombat(background, "guildRoster") end
        return
    end
    for _ = 1, Data.SLICE do
        local i = job.at + 1
        local memberId = job.ids[i]
        if type(memberId) == "nil" then
            state.job = nil
            return finish(job.rows)
        end
        if not take(job.rows, job.club, memberId, i) then state.job = nil; return end
        job.at = i
    end
    C_Timer.After(0, job.step)
end

function background()
    if not waiting() or state.job or not state.ready or chatLocked() or not inUse() then return end
    -- The open window reads as it draws, in a fight too.
    if fighting() and not state.watching then
        DUI.AfterCombat(background, "guildRoster")
        return
    end
    state.readAt = GetTime()
    if state.watching or not state.dirty then Data.Members(); return end
    state.dirty, state.named = false, {}
    local ids, id = memberIds()
    if not ids then return end
    local job = { ids = ids, club = id, rows = {}, at = 0 }
    job.step = function() slice(job) end
    state.job = job
    slice(job)
end

local function readLater()
    if state.readPending then return end
    local now = GetTime()
    local wait = math.max(0, (state.readAt or -math.huge) + Data.READ_EVERY - now)
    state.readPending = true
    C_Timer.After(wait, function()
        state.readPending = nil
        background()
    end)
end

-- What the events since the last frame asked for: the whole list, or only the
-- members they named.
local heard = { names = {} }
local changed = DUI.Soon(function()
    local locked = chatLocked()
    -- A chat lockdown that began or ended, or a read one cut short, leaves the
    -- whole list in doubt.
    if heard.all or state.lockedRead or locked ~= state.wasLocked then
        state.dirty = true
    else
        for id in pairs(heard.names) do state.named[id] = true end
    end
    heard.all, heard.names, state.wasLocked = nil, {}, locked
    DUI.Fire("GuildRoster")
    if state.ready and not locked and waiting() then readLater() end
end)

-- The whole list may have changed. With the game's own window picked it's only
-- marked old, and read when Daylight UI's is picked again.
local function changedAll()
    if not inUse() then state.dirty = true; return end
    heard.all = true
    changed()
end

local EVENTS = { "PLAYER_GUILD_UPDATE", "GUILD_RANKS_UPDATE" }
-- Sent for every community the player is in, the club's id first.
local CLUB_EVENTS = { "CLUB_MEMBERS_UPDATED", "CLUB_MEMBER_ADDED", "CLUB_MEMBER_REMOVED", "CLUB_UPDATED",
    "CLUB_ADDED", "CLUB_REMOVED", "CLUB_SELF_MEMBER_ROLE_UPDATED" }
-- These name the one member that changed, after the club.
local MEMBER_EVENTS = { "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED", "CLUB_MEMBER_ROLE_UPDATED" }

-- Surely another community's: an id that can't be read counts as the guild's.
local function otherClub(id)
    if secret(id) or type(id) == "nil" then return false end
    local mine = Data.ClubId()
    return mine ~= nil and id ~= mine
end

local function memberChanged(_, clubId, memberId)
    if otherClub(clubId) then return end
    local id = num(memberId)
    if not id or not inUse() then return changedAll() end
    heard.names[id] = true
    changed()
end

-- Hears the roster's own events: called when Daylight UI's guild window becomes
-- the one in use, at login or when it's switched on later.
function Data.Listen()
    if not state.listening then
        state.listening = true
        DUI.RegisterEvent("GUILD_ROSTER_UPDATE", function(_, canRequest)
            if canRequest == true and state.watching then Data.Request() end
            changedAll()
        end)
        for _, e in ipairs(EVENTS) do DUI.RegisterEvent(e, changedAll) end
        for _, e in ipairs(CLUB_EVENTS) do
            DUI.RegisterEvent(e, function(_, clubId) if not otherClub(clubId) then changedAll() end end)
        end
        for _, e in ipairs(MEMBER_EVENTS) do DUI.RegisterEvent(e, memberChanged) end
        -- Comes for fights and matches too: "changed" sees whether chat was among them.
        DUI.RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED", function() if inUse() then changed() end end)
    end
    if state.ready then changedAll() end
end

-- Whether the clubs are loaded, and the message of the day, are kept whichever
-- window is in use: the client sends both once, near login.
function Data.Start()
    if state.started then return end
    state.started = true
    state.dirty = true
    DUI.RegisterEvent("INITIAL_CLUBS_LOADED", function()
        state.ready = true
        if state.listening then changedAll() end
    end)
    -- After a /reload the clubs may already be loaded without the event coming
    -- again (a guess, not seen in game yet): C_Club answering at all says so.
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        local C = club()
        if not state.ready and C and type(C.IsEnabled) == "function" and C.IsEnabled() ~= nil then
            state.ready = true
            if state.listening then changedAll() end
        end
    end)
    DUI.RegisterEvent("GUILD_MOTD", function(_, text) Data.SetMotd(text) end)
end
