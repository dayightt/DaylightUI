-- The fake game's guild for the guild window's tests, as the client has it
-- (Gethe/wow-ui-source, branch forever, Blizzard_Communities and its docs):
--   * The guild key and the micro button call ToggleGuildFrame() (Bindings
--     TOGGLEGUILDTAB, GuildMicroButton OnClick). With clubs enabled and not
--     restricted it calls ToggleCommunitiesFrame(), which is ToggleFrame(
--     CommunitiesFrame) (Game.lua:1-26, CommunitiesFrame.lua:540-546). The game's
--     code runs it, so here it runs as the game (GW.Toggle).
--   * CommunitiesFrame registers its events and asks for the roster only in its
--     OnShow (CommunitiesFrame.lua:132-171, 1346-1437): parked under a hidden
--     frame, the OnShow never runs and nothing is asked (GW.Calls("GameOnShow")).
--   * C_Club answers nothing until the clubs have loaded (every call carries
--     RequiresClubsInitialized, FailureMode ReturnNothing: ClubDocumentation).
--     INITIAL_CLUBS_LOADED says they have (GW.ClubsLoad).
--   * The guild is a club of Enum.ClubType.Guild. GetClubMembers hands back the
--     member ids in the server's name order (CommunitiesUtil.GetMemberIdsSortedByName),
--     GetMemberInfo one ClubMemberInfo. Both answer secrets in chat lockdown
--     (SecretInChatMessagingLockdown: stub.WrapSecrets wraps them from the docs),
--     and GetMemberInfo refuses a secret member id from addon code (its
--     SecretArguments = "AllowedWhenUntainted").
--   * C_GuildInfo's writes are HasRestrictions: only inside a click or key
--     (stub.HardwareOnly).
--   * Chat lockdown is stub.SetRestriction("Chat", true); C_ChatInfo answers it.
--
-- GW.world(spec) is stub.Load's "before". A test then plays GW.ClubsLoad(),
-- GW.Toggle(), GW.Close(), GW.Presence(name, presence), GW.Roster(), and reads
-- GW.Calls(kind).

local stub = require("stub")

local GW = {}

local function S() return GW.state end
local function record(kind, ...) table.insert(S().calls, { kind = kind, args = { ... } }) end
function GW.Calls(kind)
    local out = {}
    for _, c in ipairs(S().calls) do if c.kind == kind then out[#out + 1] = c.args end end
    return out
end

local function asGame(fn, ...)
    stub.inSecure = (stub.inSecure or 0) + 1
    local ok, err = pcall(fn, ...)
    stub.inSecure = stub.inSecure - 1
    if not ok then error(err, 2) end
end
GW.AsGame = asGame

GW.CLUB = 9001
GW.PRESENCE = { Unknown = 0, Online = 1, OnlineMobile = 2, Offline = 3, Away = 4, Busy = 5 }   -- ClubDocumentation
GW.CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local CLASS_OF = {}
for token, id in pairs(GW.CLASS_ID) do CLASS_OF[id] = token end
local CLASS_WORD = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
    SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
GW.RACE = { [1] = "Human", [3] = "Dwarf", [4] = "Night Elf", [7] = "Gnome" }
GW.RANKS = { "Guild Master", "Officer", "Veteran", "Member", "Initiate" }

-- One member as GetMemberInfo hands it over. off = { y, m, d, h } since last online.
function GW.Member(m)
    local p = m.presence or "Online"
    local info = {
        isSelf = m.isSelf == true, memberId = m.id, name = m.name, role = m.role or (m.rank == 1 and 1 or 4),
        presence = GW.PRESENCE[p], clubType = 2, guid = "Player-1-" .. string.format("%08X", m.id),
        memberNote = m.note, officerNote = m.officerNote, classID = GW.CLASS_ID[m.class], race = m.race or 1,
        level = m.level, zone = m.zone, guildRankOrder = m.rank or 4, guildRank = GW.RANKS[m.rank or 4],
        isRemoteChat = m.remote, faction = m.faction or 1,
    }
    if m.off then
        info.lastOnlineYear, info.lastOnlineMonth, info.lastOnlineDay, info.lastOnlineHour = m.off[1], m.off[2], m.off[3], m.off[4]
    end
    return info
end

-- A guild of twelve: you (an officer), the guild master, online, away, busy, on
-- the mobile app, and offline for an hour up to two months.
function GW.Members()
    return {
        { id = 1, name = "Sunwalker", class = "SHAMAN", level = 58, zone = "Stranglethorn Vale", rank = 2, isSelf = true, note = "Resto, Thu raids" },
        { id = 2, name = "Aldric", class = "WARRIOR", level = 60, zone = "Ironforge", rank = 1, note = "GM", officerNote = "Founder" },
        { id = 3, name = "Ysella", class = "PRIEST", level = 60, zone = "Ironforge", rank = 2, note = "Heals" },
        { id = 4, name = "Brannoc", class = "WARRIOR", level = 52, zone = "Badlands", rank = 3 },
        { id = 5, name = "Thessaly", class = "MAGE", level = 60, zone = "Winterspring", rank = 4, presence = "Away" },
        { id = 6, name = "Dorrik", class = "HUNTER", level = 44, zone = "Tanaris", rank = 4, presence = "Busy" },
        { id = 7, name = "Lirien", class = "DRUID", level = 60, zone = "Moonglade", rank = 3, presence = "OnlineMobile" },
        { id = 8, name = "Corvin", class = "PALADIN", level = 60, zone = "Stormwind City", rank = 3 },
        { id = 9, name = "Odessa", class = "ROGUE", level = 38, rank = 5, presence = "Offline", off = { 0, 0, 0, 3 } },
        { id = 10, name = "Fenwick", class = "WARLOCK", level = 60, rank = 4, presence = "Offline", off = { 0, 0, 2, 5 } },
        { id = 11, name = "Garrett", class = "MAGE", level = 27, rank = 5, presence = "Offline", off = { 0, 2, 3, 0 } },
        { id = 12, name = "Halvar", class = "WARRIOR", level = 60, rank = 4, presence = "Offline", off = { 0, 0, 0, 1 }, officerNote = "Alt of Aldric" },
    }
end

local function byName(a, b) return a.name < b.name end

local function members()
    local out = {}
    for _, m in ipairs(S().members) do out[#out + 1] = m end
    table.sort(out, byName)   -- the server hands ids over in name order
    return out
end

local function find(name)
    for _, m in ipairs(S().members) do if m.name == name then return m end end
end
local function me()
    for _, m in ipairs(S().members) do if m.isSelf then return m end end
end

-- ---------------------------------------------------------------------
-- CommunitiesFrame and how the game opens it
-- ---------------------------------------------------------------------

local function frame()
    if _G.CommunitiesFrame then return _G.CommunitiesFrame end
    if not stub.loadedAddOns.Blizzard_Communities then return nil end
    local f = CreateFrame("Frame", "CommunitiesFrame", UIParent)
    f:Hide()
    f:SetSize(814, 426)
    f:SetScript("OnShow", function()
        -- Who ran it: the game's own code, or Daylight UI's (tainted).
        record("GameOnShow", (stub.inSecure or 0) > 0 and "game" or "addon")
        if S().inGuild then C_GuildInfo.GuildRoster() end
    end)
    f:SetScript("OnHide", function() record("GameOnHide") end)
    -- The window's maximize/minimize button beside its X (CommunitiesFrame.xml).
    f.CloseButton = CreateFrame("Button", nil, f)
    f.CloseButton:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    f.MaximizeMinimizeFrame = CreateFrame("Frame", nil, f)
    f.MaximizeMinimizeFrame:SetPoint("RIGHT", f.CloseButton, "LEFT", 0, 0)
    return f
end
GW.Frame = frame

-- Blizzard_Communities loads on demand: the frame exists once it has. Whether the
-- client loads it at login or at the first key press isn't in the source read
-- (a guess); the worst case for Daylight UI is the late one, so that's the default.
function GW.LoadCommunities()
    if stub.loadedAddOns.Blizzard_Communities then return end
    stub.loadedAddOns.Blizzard_Communities = true
    frame()
    stub.FireEvent("ADDON_LOADED", "Blizzard_Communities")
end

-- The player's guild key (the game's ToggleGuildFrame, as the game runs it).
function GW.Toggle()
    asGame(function()
        GW.LoadCommunities()
        _G.ToggleGuildFrame()
    end)
end
function GW.Close() asGame(function() HideUIPanel(frame()) end) end
-- Escape: the game's CloseWindows hides the open left panel (UIParentPanelManager).
function GW.Escape() asGame(function() if _G.CommunitiesFrame and CommunitiesFrame:IsShown() then HideUIPanel(CommunitiesFrame) end end) end

-- The clubs finish loading (INITIAL_CLUBS_LOADED, after login).
function GW.ClubsLoad()
    S().loaded = true
    stub.FireEvent("INITIAL_CLUBS_LOADED")
end

-- A member's presence changes (CLUB_MEMBER_PRESENCE_UPDATED, as the client sends it).
function GW.Presence(name, presence)
    local m = assert(find(name), name)
    m.presence = presence
    stub.FireEvent("CLUB_MEMBER_PRESENCE_UPDATED", GW.CLUB, m.id, GW.PRESENCE[presence])
end

-- The server's answer to a roster request.
function GW.Roster() stub.FireEvent("GUILD_ROSTER_UPDATE", false) end

-- ---------------------------------------------------------------------
-- The client's functions
-- ---------------------------------------------------------------------

local function loaded(what)
    record("C_Club", what)
    if not S().loaded then record("C_Club.early", what) end
    return S().loaded
end

local function locked() return stub.restrictions[Enum.AddOnRestrictionType.Chat] == true end

-- Communities and invitations: { id, name, type ("Character" or "BattleNet"),
-- favorite (time), joined (time), avatar, streams = { { id, name, type, unread, filter } } }.
local function clubOf(id)
    for _, c in ipairs(S().clubs) do if c.id == id then return c end end
    for _, c in ipairs(S().invitations) do if c.id == id then return c end end
end
local function clubInfo(c)
    return { clubId = c.id, name = c.name, clubType = Enum.ClubType[c.type or "Character"], avatarId = c.avatar or 1,
        favoriteTimeStamp = c.favorite, joinTime = c.joined or 0, memberCount = c.count or 5, description = "", broadcast = "" }
end
local function streamsOf(id)
    if id == GW.CLUB and S().inGuild then return S().guildStreams end
    local c = clubOf(id)
    return c and c.streams or {}
end

-- Something new is said in a club's channel (STREAM_VIEW_MARKER_UPDATED).
function GW.Unread(clubId, streamId, on)
    for _, st in ipairs(streamsOf(clubId)) do if st.id == streamId then st.unread = on ~= false or nil end end
    stub.FireEvent("STREAM_VIEW_MARKER_UPDATED", clubId, streamId, on ~= false and 1700000000 or nil)
end

local function install()
    local undo = {}
    local function set(owner, key, value)
        local was = rawget(owner, key)
        undo[#undo + 1] = function() owner[key] = was end
        owner[key] = value
    end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() for i = #undo, 1, -1 do undo[i]() end end

    _G.Enum.ClubType = { BattleNet = 0, Character = 1, Guild = 2, Other = 3 }
    _G.Enum.ClubMemberPresence = GW.PRESENCE
    _G.Enum.ClubRoleIdentifier = { Owner = 1, Leader = 2, Moderator = 3, Member = 4 }
    _G.Enum.ClubStreamType = { General = 0, Guild = 1, Officer = 2, Discord = 3, Other = 4 }
    _G.Enum.ClubRestrictionReason = { None = 0, Unavailable = 1 }

    set(_G, "ShowUIPanel", function(f) record("ShowUIPanel", f:GetName()); f:Show() end)
    set(_G, "HideUIPanel", function(f)
        record("HideUIPanel", f:GetName())
        if stub.combat and (stub.inSecure or 0) == 0 then return end
        f:Hide()
    end)
    set(_G, "ToggleFrame", function(f) if f:IsShown() then HideUIPanel(f) else ShowUIPanel(f) end end)
    set(_G, "ToggleCommunitiesFrame", function() if frame() then ToggleFrame(frame()) end end)
    set(_G, "ToggleGuildFrame", function()
        record("ToggleGuildFrame", (stub.inSecure or 0) > 0 and "game" or "addon")
        if C_Club.IsEnabled() and C_Club.IsRestricted() == Enum.ClubRestrictionReason.None then
            ToggleCommunitiesFrame()
        end
    end)
    -- Loading a game addon from Daylight UI's code loads it tainted (Guild Control
    -- then refuses its C_Discord calls): recorded so a test can say it never happens.
    local addons = rawget(_G, "C_AddOns")
    if type(addons) == "table" then
        local real = addons.LoadAddOn
        set(addons, "LoadAddOn", function(name, ...)
            if (stub.inSecure or 0) == 0 then record("AddonLoad", name) end
            if real then return real(name, ...) end
        end)
    end
    set(_G, "UIParentLoadAddOn", function(name) if (stub.inSecure or 0) == 0 then record("AddonLoad", name) end end)
    -- The micro button (MicroButtons.lua: its OnClick calls ToggleGuildFrame) and the
    -- game's /click (SlashCommands.lua: clicks the named button inside the macro).
    local micro = rawget(_G, "GuildMicroButton") or CreateFrame("Button", "GuildMicroButton", UIParent)
    micro:SetScript("OnClick", function() _G.ToggleGuildFrame() end)
    set(_G, "SLASH_CLICK1", "/click")
    _G.SlashCmdList = _G.SlashCmdList or {}
    set(_G.SlashCmdList, "CLICK", function(msg)
        local b = _G[msg]
        if b and b.Click then b:Click() end
    end)
    -- /community join (SlashCommandsOverrides.lua:319-344): opens the communities
    -- window if it isn't shown, then the join-or-create dialog. Only the game's own
    -- code can open that dialog (its wrapper lives in Blizzard_Communities).
    set(_G, "SLASH_COMMUNITY1", "/community")
    set(_G, "COMMUNITY_COMMAND_JOIN", "join")
    set(_G.SlashCmdList, "COMMUNITY", function(msg)
        local command = string.match(string.lower(msg or ""), "^(%S+)")
        if command ~= "join" then return end
        if not (_G.CommunitiesFrame and CommunitiesFrame:IsShown()) then _G.ToggleCommunitiesFrame() end
        record("AddCommunitiesFlow", (stub.inSecure or 0) > 0 and "game" or "addon")
    end)
    set(_G, "C_CVar", setmetatable({
        GetCVar = function(name) return S().cvars[name] end,
        GetCVarBool = function(name) return S().cvars[name] == "1" end,
        SetCVar = function(name, value) S().cvars[name] = value ~= nil and tostring(value) or nil; return true end,
    }, { __index = rawget(_G, "C_CVar") }))
    set(_G, "C_SocialRestrictions", { CanReceiveChat = function() return S().canChat ~= false end })
    set(_G, "C_ClubFinder", {
        IsEnabled = function() return S().finder == true end,
        IsCommunityFinderEnabled = function() return S().finder == true end,
        GetClubFinderDisableReason = function() return S().finderReason end,
    })
    set(_G, "IsInGuild", function() return S().inGuild end)
    set(_G, "GetGuildInfo", function(unit)
        if unit ~= "player" or not S().inGuild then return nil end
        local m = me()
        return S().guildName, m and GW.RANKS[m.rank or 4], m and ((m.rank or 4) - 1)
    end)
    set(_G, "IsGuildLeader", function() local m = me(); return S().inGuild and m ~= nil and m.rank == 1 end)
    local function rights(key) return function() return S().inGuild and S().rights[key] == true end end
    set(_G, "CanEditPublicNote", rights("editNote"))
    set(_G, "CanGuildInvite", rights("invite"))
    set(_G, "CanGuildPromote", rights("promote"))
    set(_G, "CanGuildDemote", rights("demote"))
    set(_G, "CanGuildRemove", rights("remove"))
    set(_G, "CanEditMOTD", rights("motd"))
    set(_G, "CanEditGuildInfo", rights("info"))
    set(_G, "CanReplaceGuildMaster", rights("impeach"))
    set(_G, "strcmputf8i", function(a, b)
        a, b = string.lower(a), string.lower(b)
        return a < b and -1 or a > b and 1 or 0
    end)

    set(_G, "C_GuildInfo", {
        GuildRoster = function() record("GuildRoster") end,
        CanViewOfficerNote = rights("viewOfficer"),
        CanEditOfficerNote = rights("editOfficer"),
        CanSpeakInGuildChat = rights("speak"),
        IsGuildOfficer = rights("officer"),
        SetNote = function(guid, note, isPublic)
            if not stub.HardwareOnly("C_GuildInfo.SetNote()") then return end
            record("SetNote", guid, note, isPublic)
        end,
        Invite = function(name) record("GuildInvite", name) end,
        SetLeader = function(name) record("SetLeader", name) end,
        Leave = function() record("GuildLeave") end,
    })
    set(_G, "C_ChatInfo", setmetatable({ InChatMessagingLockdown = function() return locked() end },
        { __index = rawget(_G, "C_ChatInfo") }))
    set(_G, "C_CreatureInfo", {
        GetClassInfo = function(id)
            local token = CLASS_OF[id]
            if token then return { className = CLASS_WORD[token], classFile = token, classID = id } end
        end,
        GetRaceInfo = function(id) if GW.RACE[id] then return { raceName = GW.RACE[id], raceID = id } end end,
    })
    set(_G, "C_Club", {
        IsEnabled = function()
            if not S().loaded then return nil end   -- ReturnNothing before the clubs load
            return S().clubsOn ~= false
        end,
        IsRestricted = function() return Enum.ClubRestrictionReason.None end,
        GetGuildClubId = function()
            if not loaded("GetGuildClubId") then return nil end
            return S().inGuild and GW.CLUB or nil
        end,
        GetClubInfo = function(id)
            if not loaded("GetClubInfo") then return nil end
            if id == GW.CLUB and S().inGuild then
                return { clubId = GW.CLUB, name = S().guildName, clubType = Enum.ClubType.Guild, memberCount = #S().members, avatarId = 0 }
            end
            local c = clubOf(id)
            if c then return clubInfo(c) end
        end,
        -- The guild and every community you're in, unsorted (the window sorts them,
        -- CommunitiesUtil.SortClubs).
        GetSubscribedClubs = function()
            if not loaded("GetSubscribedClubs") then return nil end
            local out = {}
            for _, c in ipairs(S().clubs) do out[#out + 1] = clubInfo(c) end
            if S().inGuild then
                out[#out + 1] = { clubId = GW.CLUB, name = S().guildName, clubType = Enum.ClubType.Guild, memberCount = #S().members, avatarId = 0 }
            end
            return out
        end,
        GetInvitationsForSelf = function()
            if not loaded("GetInvitationsForSelf") then return nil end
            local out = {}
            for _, inv in ipairs(S().invitations) do
                out[#out + 1] = { invitationId = inv.id, club = clubInfo(inv), inviter = { name = inv.inviter or "Someone" }, leaders = {} }
            end
            return out
        end,
        GetMemberInfoForSelf = function(id)
            if not loaded("GetMemberInfoForSelf") then return nil end
            if id == GW.CLUB and S().inGuild then return GW.Member(me()) end
            if clubOf(id) then return { isSelf = true, name = "Sunwalker", role = Enum.ClubRoleIdentifier.Member } end
        end,
        GetStreams = function(id)
            if not loaded("GetStreams") then return nil end
            local out = {}
            for _, st in ipairs(streamsOf(id)) do out[#out + 1] = { streamId = st.id, name = st.name, streamType = st.type } end
            return out
        end,
        GetClubStreamNotificationSettings = function(id)
            if not loaded("GetClubStreamNotificationSettings") then return nil end
            local out = {}
            for _, st in ipairs(streamsOf(id)) do out[#out + 1] = { streamId = st.id, filter = st.filter or 2 } end
            return out
        end,
        -- nil once read; a time while something new waits (Util.lua:200-227).
        GetStreamViewMarker = function(id, streamId)
            if not loaded("GetStreamViewMarker") then return nil end
            for _, st in ipairs(streamsOf(id)) do if st.id == streamId and st.unread then return 1700000000 end end
            return nil
        end,
        AdvanceStreamViewMarker = function(id, streamId)
            record("AdvanceStreamViewMarker", id, streamId)
            for _, st in ipairs(streamsOf(id)) do if st.id == streamId then st.unread = nil end end
        end,
        SetAvatarTexture = function(tex, avatarId, clubType) record("SetAvatarTexture", avatarId, clubType) end,
        ShouldAllowClubType = function(t)
            if not loaded("ShouldAllowClubType") then return nil end
            return S().communitiesOn ~= false and t ~= Enum.ClubType.Guild
        end,
        SetFavorite = function(id, on) record("SetFavorite", id, on) end,
        GetClubCapacity = function()
            if not loaded("GetClubCapacity") then return nil end
            return S().capacity or 1000
        end,
        AreMembersReady = function(id)
            if not loaded("AreMembersReady") then return nil end
            return id == GW.CLUB and S().ready ~= false
        end,
        GetClubMembers = function(id)
            if not loaded("GetClubMembers") then return nil end
            local out = {}
            if id == GW.CLUB and S().inGuild then
                for _, m in ipairs(members()) do out[#out + 1] = m.id end
            end
            return out
        end,
        GetMemberInfo = function(id, memberId)
            -- SecretArguments = "AllowedWhenUntainted": addon code may not pass a secret.
            if issecretvalue(id) or issecretvalue(memberId) then error("bad argument #2 to 'GetMemberInfo' (secret value)", 2) end
            if not loaded("GetMemberInfo") then return nil end
            record("GetMemberInfo", memberId)
            if id ~= GW.CLUB then return nil end
            for _, m in ipairs(S().members) do if m.id == memberId then return GW.Member(m) end end
        end,
    })
end

-- spec: members (default GW.Members()), inGuild (default true), guildName,
-- rights (a set: invite, promote, demote, remove, editNote, viewOfficer,
-- editOfficer, motd, info, officer, speak, impeach; default an officer's),
-- loaded (the clubs already loaded at login), ready (members ready, default true),
-- clubs and invitations (see clubOf), guildStreams, finder (the club finder on),
-- finderReason, communitiesOn (false: no character or Battle.net communities),
-- canChat (false: C_SocialRestrictions says no chat), capacity (the guild's
-- room, C_Club.GetClubCapacity), cvars (the game's CVars, as strings).
function GW.world(spec)
    spec = spec or {}
    return function()
        GW.state = { calls = {}, members = spec.members or GW.Members(), inGuild = spec.inGuild ~= false,
            guildName = spec.guildName or "Lanterns of the Vale", ready = spec.ready, loaded = spec.loaded,
            rights = spec.rights or { invite = true, promote = true, demote = true, remove = true, editNote = true,
                viewOfficer = true, editOfficer = true, motd = true, info = true, officer = true, speak = true },
            clubs = spec.clubs or {}, invitations = spec.invitations or {}, finder = spec.finder, finderReason = spec.finderReason,
            communitiesOn = spec.communitiesOn, canChat = spec.canChat, capacity = spec.capacity, cvars = spec.cvars or {},
            guildStreams = spec.guildStreams or { { id = 1, name = "Guild", type = 1 }, { id = 2, name = "Officer", type = 2 } } }
        _G.CommunitiesFrame = nil
        install()
        if spec.communities then GW.LoadCommunities() end   -- loaded before Daylight UI
        stub.WrapSecrets()   -- C_Club's reads answer secrets in chat lockdown, by the docs
        if spec.enabled ~= nil then
            DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { Guild = { enabled = spec.enabled } } } } }
        end
    end
end

return GW
