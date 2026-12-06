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

-- One rank up (by -1) or down (+1), answered by the server a moment later.
local function step(kind, name, by)
    record(kind, name)
    local m = find(name)
    if (S().drop or 0) > 0 then S().drop = S().drop - 1
    elseif m then m.rank = math.max(1, math.min(#GW.RANKS, (m.rank or 4) + by)) end
    C_Timer.After(0, function() stub.FireEvent("GUILD_ROSTER_UPDATE", false) end)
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
    -- The Invite button (CommunitiesFrame.xml, CommunitiesInviteButtonTemplate):
    -- disabled at load, set by UpdateCommunitiesButtons for the selected club
    -- once the window shows. OnShow picks the club in the lastSelectedClubId CVar
    -- (UpdateClubSelection). For the guild it opens the game's ADD_GUILDMEMBER
    -- box (CommunitiesUtil.OpenInviteDialog), whose Accept calls
    -- C_GuildInfo.Invite with the typed name as the game's own code.
    f.InviteButton = CreateFrame("Button", nil, f)
    f.InviteButton:Disable()
    f.InviteButton:SetScript("OnClick", function()
        if f.selectedClubId ~= GW.CLUB then record("CommunityInviteBox", f.selectedClubId); return end
        GW.popup = { which = "ADD_GUILDMEMBER", byGame = (stub.inSecure or 0) > 0 }
        record("GameInviteBox", GW.popup.byGame and "game" or "addon")
    end)
    f:SetScript("OnShow", function()
        -- Who ran it: the game's own code, or Daylight UI's (tainted).
        record("GameOnShow", (stub.inSecure or 0) > 0 and "game" or "addon")
        if S().inGuild then C_GuildInfo.GuildRoster() end
        local last = tonumber(S().cvars.lastSelectedClubId or "")
        f.selectedClubId = last or (S().inGuild and GW.CLUB or nil)
        f.InviteButton:SetEnabled(f.selectedClubId == GW.CLUB and CanGuildInvite() == true)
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

-- The player types a name in the game's ADD_GUILDMEMBER box and clicks Accept:
-- the game's StaticPopup OnAccept, run by the game. A box shown from Daylight
-- UI's code would run tainted and be refused.
function GW.AcceptInvite(name)
    local p = GW.popup
    GW.popup = nil
    if not p then return end
    if not p.byGame then stub.errors[#stub.errors + 1] = "ADDON_ACTION_FORBIDDEN: C_GuildInfo.Invite()"; return end
    stub.inSecure = (stub.inSecure or 0) + 1
    local ok, err = pcall(C_GuildInfo.Invite, name)
    stub.inSecure = stub.inSecure - 1
    if not ok then error(err, 0) end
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

-- The server asks for a new guild name (or says it's done).
function GW.RenameRequired(on)
    S().renameRequired = on == true
    stub.FireEvent("GUILD_RENAME_REQUIRED", on == true)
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


-- ---------------------------------------------------------------------
-- Guild chat: a channel's messages, what the client holds of them, and
-- the server sending more (Blizzard_Communities CommunitiesChatFrame.lua)
-- ---------------------------------------------------------------------

-- spec.chat = { [streamId] = { { who = name, text, at (epoch seconds), destroyed,
-- edited } } }, oldest first. The client holds spec.held (default 100) of the
-- newest; RequestMoreMessagesBefore downloads more a frame later.
local function chatOf(streamId)
    local c = S().chat[streamId]
    if not c then c = { list = {}, held = 0 }; S().chat[streamId] = c end
    return c
end
local function msgId(m) return { epoch = m.epoch, position = m.position } end
local function author(name)
    local m = find(name)
    if m then local info = GW.Member(m); info.clubType = Enum.ClubType.Guild; return info end
    return { name = name, memberId = 0, clubType = Enum.ClubType.Guild }
end
local function messageInfo(m)
    return { messageId = msgId(m), content = m.text, author = author(m.who), destroyed = m.destroyed == true,
        destroyer = m.destroyedBy and author(m.destroyedBy) or nil, edited = m.edited == true }
end
-- Connected to the server (always, unless spec.lateSubscribe holds it back).
local function subscribed(id, streamId)
    local known
    for _, st in ipairs(streamsOf(id)) do if st.id == streamId then known = true end end
    return known == true and (not S().lateSubscribe or S().subscribed[streamId] == true)
end
-- The messages the client holds, oldest first.
local function held(streamId)
    local c = chatOf(streamId)
    local out = {}
    for i = math.max(1, #c.list - c.held + 1), #c.list do out[#out + 1] = c.list[i] end
    return out
end
local function indexOf(streamId, id)
    for i, m in ipairs(chatOf(streamId).list) do
        if type(id) == "table" and m.epoch == id.epoch and m.position == id.position then return i end
    end
end

function GW.Chat(streamId) return chatOf(streamId) end

-- The game's news types (GuildUtil.lua) and which filter id hides each
-- (GuildNews.xml's checkboxes: 1 guild achievements, 2 achievements, 3 boss
-- kills, 4 epic loot, 5 epic purchases, 6 epic crafts, 9 legendary loot).
GW.NEWS = { GUILD_ACHIEVEMENT = 0, PLAYER_ACHIEVEMENT = 1, DUNGEON_ENCOUNTER = 2, ITEM_LOOTED = 3, ITEM_CRAFTED = 4,
    ITEM_PURCHASED = 5, GUILD_LEVEL = 6, GUILD_CREATE = 7, LEGENDARY_LOOTED = 8 }
GW.NEWS_FILTER = { [0] = 1, [1] = 2, [2] = 3, [3] = 4, [5] = 5, [4] = 6, [8] = 9 }

-- An officer changes the message of the day (GUILD_MOTD, secret in chat lockdown).
function GW.Motd(text)
    S().motd = text
    stub.FireEvent("GUILD_MOTD", text)
end

-- Someone says something (CLUB_MESSAGE_ADDED).
function GW.Say(streamId, who, text)
    local c = chatOf(streamId)
    local last = c.list[#c.list]
    local m = { who = who, text = text, epoch = (last and last.epoch or 1700000000000000) + 60000000, position = 1 }
    c.list[#c.list + 1] = m
    c.held = c.held + 1
    stub.FireEvent("CLUB_MESSAGE_ADDED", GW.CLUB, streamId, msgId(m))
    return m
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
        if b and b.__template and string.find(b.__template, "SecureActionButtonTemplate", 1, true) then
            stub.SecureClick(b, "LeftButton", false)
        elseif b and b.Click then b:Click() end
    end)
    -- /community join (SlashCommandsOverrides.lua:319-344): opens the communities
    -- window if it isn't shown, then the join-or-create dialog. Only the game's own
    -- code can open that dialog (its wrapper lives in Blizzard_Communities).
    -- The game's guild commands (SlashCommands.lua), each a straight call of the
    -- C_GuildInfo function with the words after it.
    for key, word in pairs({ GUILD_INVITE = "/ginvite", GUILD_UNINVITE = "/gremove", GUILD_PROMOTE = "/gpromote",
                             GUILD_DEMOTE = "/gdemote", GUILD_LEADER = "/gleader", GUILD_LEAVE = "/gquit" }) do
        set(_G, "SLASH_" .. key .. "1", word)
    end
    set(_G.SlashCmdList, "GUILD_INVITE", function(msg) C_GuildInfo.Invite(msg) end)
    set(_G.SlashCmdList, "GUILD_UNINVITE", function(msg) C_GuildInfo.Uninvite(msg) end)
    set(_G.SlashCmdList, "GUILD_PROMOTE", function(msg) C_GuildInfo.Promote(msg) end)
    set(_G.SlashCmdList, "GUILD_DEMOTE", function(msg) C_GuildInfo.Demote(msg) end)
    set(_G.SlashCmdList, "GUILD_LEADER", function(msg) C_GuildInfo.SetLeader(msg) end)
    set(_G.SlashCmdList, "GUILD_LEAVE", function() C_GuildInfo.Leave() end)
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
    set(_G, "C_SocialRestrictions", { CanReceiveChat = function() return S().canChat ~= false end,
        IsChatDisabled = function() return S().chatDisabled == true end,
        IsAgeVerificationRestricted = function() return S().ageRestricted == true end,
        IsAgeVerificationRestrictedMinor = function() return false end })
    -- Voice chat, as the game's headset button uses it (VoiceChatHeadsetButton.lua,
    -- ChannelFrame.lua:526-535). A channel's voice exists once joined:
    -- S().voiceChannels[streamId] = { id, active }.
    local function voiceOf(sid) return S().voiceChannels[sid] end
    set(_G, "C_VoiceChat", {
        IsEnabled = function() return S().voice == true end,
        CanPlayerUseVoiceChat = function() return S().voiceUsable ~= false end,
        IsParentalDisabled = function() return false end,
        GetJoinClubVoiceChannelError = function() return S().voiceError end,
        IsChannelJoinPending = function() return false end,
        GetChannelForCommunityStream = function(id, sid)
            local c = voiceOf(sid)
            return c and { channelID = c.id, isActive = c.active == true } or nil
        end,
        GetActiveChannelID = function()
            for _, c in pairs(S().voiceChannels) do if c.active then return c.id end end
        end,
        SetActiveVoiceProvider = function(p) record("VoiceProvider", p) end,
        RequestJoinAndActivateCommunityStreamChannel = function(id, sid)
            record("VoiceJoin", id, sid)
            for _, c in pairs(S().voiceChannels) do c.active = nil end
            S().voiceChannels[sid] = { id = 900 + sid, active = true }
            stub.FireEvent("VOICE_CHAT_CHANNEL_JOINED", 0, 900 + sid, 3, id, sid)
            stub.FireEvent("VOICE_CHAT_CHANNEL_ACTIVATED", 900 + sid)
        end,
        ActivateChannel = function(cid)
            record("VoiceActivate", cid)
            for _, c in pairs(S().voiceChannels) do c.active = c.id == cid or nil end
            stub.FireEvent("VOICE_CHAT_CHANNEL_ACTIVATED", cid)
        end,
        DeactivateChannel = function(cid)
            record("VoiceDeactivate", cid)
            for _, c in pairs(S().voiceChannels) do if c.id == cid then c.active = nil end end
            stub.FireEvent("VOICE_CHAT_CHANNEL_DEACTIVATED", cid)
        end,
    })
    set(_G, "C_ClubFinder", {
        IsEnabled = function() return S().finder == true end,
        IsCommunityFinderEnabled = function() return S().finder == true end,
        GetClubFinderDisableReason = function() return S().finderReason end,
    })
    -- The game's chat colors for guild and officer chat (ChatTypeInfo), and its
    -- timestamp setting (ChatFrameUtil.GetTimestampFormat: nil when off).
    set(_G, "ChatTypeInfo", setmetatable({ GUILD = { r = 0.25, g = 1, b = 0.25 }, OFFICER = { r = 0.25, g = 0.75, b = 0.25 },
        CHANNEL = { r = 1, g = 0.75, b = 0.75 } }, { __index = rawget(_G, "ChatTypeInfo") }))
    set(_G, "ChatFrameUtil", setmetatable({ GetTimestampFormat = function() return S().timestamps ~= false and "%H:%M " or nil end },
        { __index = rawget(_G, "ChatFrameUtil") }))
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
    -- The forced rename (CommunitiesFrame.lua:168, GUILD_RENAME_REQUIRED at :298).
    -- Factions as the game numbers a member's (Constants.lua), and you play Alliance.
    set(_G, "PLAYER_FACTION_GROUP", { [0] = "Horde", [1] = "Alliance" })
    set(_G, "FACTION_LABELS", { [0] = "Horde", [1] = "Alliance" })
    set(_G, "COMMUNITIES_CROSS_FACTION_BUTTON_TOOLTIP_TITLE", "%s Player")
    set(_G, "CROSS_FACTION_INVITE_TOOLTIP", "This player is %s. You can invite them to group, but not to battlegrounds.")
    local unitFaction = _G.UnitFactionGroup
    set(_G, "UnitFactionGroup", function(u)
        if u == "player" then return "Alliance" end
        return unitFaction(u)
    end)
    set(_G, "GetGuildRenameRequired", function() return S().inGuild and S().renameRequired == true end)
    -- The game's Social settings: Settings.OpenToCategory calls
    -- C_SettingsUtil.OpenSettingsPanel (Blizzard_Settings.lua:144), flagged
    -- HasRestrictions. From a click it opens; in a fight it's refused like GetMOTD
    -- (a guess: in-game check).
    set(_G, "C_SettingsUtil", { OpenSettingsPanel = function(id)
        if InCombatLockdown() then stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: C_SettingsUtil.OpenSettingsPanel() (fight)"; return end
        if not stub.HardwareOnly("C_SettingsUtil.OpenSettingsPanel()") then return end
        record("OpenSettings", id)
    end })
    set(_G, "Settings", { SOCIAL_CATEGORY_ID = 7, OpenToCategory = function(id, el) C_SettingsUtil.OpenSettingsPanel(id, el) end })
    -- The guild log (GuildInfo.lua's CommunitiesGuildLogFrame_Update): the server
    -- sends it a moment after QueryGuildEventLog; index 1 is the oldest. Each
    -- entry: type, player1, player2, rank, then years, months, days, hours ago.
    set(_G, "QueryGuildEventLog", function()
        record("QueryGuildEventLog")
        C_Timer.After(0, function()
            S().logSent = true
            stub.FireEvent("GUILD_EVENT_LOG_UPDATE")
        end)
    end)
    set(_G, "GetNumGuildEvents", function() return S().inGuild and S().logSent and #S().log or 0 end)
    set(_G, "GetGuildEventInfo", function(i)
        local e = S().logSent and S().log[i]
        if not e then return nil, nil, nil, nil, 0, 0, 0, 0 end
        return e[1], e[2], e[3], e[4], e[5] or 0, e[6] or 0, e[7] or 0, e[8] or 0
    end)
    set(_G, "GetMaxPlayerLevel", function() return 60 end)
    -- Guild news (GuildNews.lua, GuildUtil.lua): QueryGuildNews asks the server,
    -- GuildNewsSort(0) sorts by the filters and stickies and answers with
    -- GUILD_NEWS_UPDATE. spec.news: rows in the game's order, day heads included
    -- ({ isHeader = true, weekday, day, month } zero-based, as the game sends them).
    local function newsUpdate() C_Timer.After(0, function() stub.FireEvent("GUILD_NEWS_UPDATE") end) end
    set(_G, "QueryGuildNews", function() record("QueryGuildNews") end)
    set(_G, "GuildNewsSort", function(how) record("GuildNewsSort", how); S().newsSent = true; newsUpdate() end)
    local function shownNews()
        local out = {}
        for _, n in ipairs(S().news) do
            if n.isHeader or S().newsFilters[GW.NEWS_FILTER[n.newsType] or 0] ~= false then out[#out + 1] = n end
        end
        return out
    end
    set(_G, "GetNumGuildNews", function() return S().inGuild and S().newsSent and #shownNews() or 0 end)
    set(_G, "GetGuildNewsFilters", function()
        local f = S().newsFilters
        local out = {}
        -- An off filter comes back as nil: the game's own filter window only
        -- tests each one for truth (GuildNews.lua, FiltersFrame_OnShow).
        for i = 1, 9 do if f[i] ~= false then out[i] = true end end
        return unpack(out, 1, 9)
    end)
    set(_G, "SetGuildNewsFilter", function(id, on)
        record("SetGuildNewsFilter", id, on)
        S().newsFilters[id] = on == 1
        newsUpdate()
    end)
    set(_G, "GuildNewsSetSticky", function(i, on) record("GuildNewsSetSticky", i, on) end)
    set(_G, "ReplaceGuildMaster", function() record("ReplaceGuildMaster") end)
    set(_G, "CanShowAchievementUI", function() return true end)
    set(_G, "GetAchievementInfo", function(id) return id, "Achievement " .. id, 10, true, nil, nil, nil, "Do the thing." end)
    set(_G, "GetAchievementNumCriteria", function() return 0 end)
    set(_G, "C_AchievementInfo", { AreGuildAchievementsEnabled = function() return S().guildAchievements == true end })
    GW.ShownNews = shownNews
    set(_G, "GuildControlGetNumRanks", function() return S().inGuild and #GW.RANKS or 0 end)
    set(_G, "GuildControlGetRankName", function(i) return GW.RANKS[i] or "" end)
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
        GetGuildNewsInfo = function(i)
            local item = S().newsSent and shownNews()[i]
            if not item then return nil end
            local out = { isSticky = item.isSticky == true, isHeader = item.isHeader == true, newsType = item.newsType or 0,
                whoText = item.who, whatText = item.what, newsDataID = item.id or 0, data = item.data or {},
                weekday = item.weekday or 0, day = item.day or 0, month = item.month or 0, year = item.year or 0, guildMembersPresent = 0 }
            return out
        end,
        IsEncounterGuildNewsEnabled = function() return S().encounterNews == true end,
        -- HasRestrictions on the reads too. The probe read GetInfoText from a typed
        -- command; that it refuses outside a click or key, as SetAvatarTexture did
        -- from a ticker, is a guess (in-game check). In a fight it's refused even
        -- from a click (seen in game: the Info tab clicked mid-fight).
        GetMOTD = function()
            if InCombatLockdown() then stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: C_GuildInfo.GetMOTD() (fight)"; return "" end
            if not stub.HardwareOnly("C_GuildInfo.GetMOTD()") then return "" end
            record("GetMOTD")
            return S().inGuild and S().motd or ""
        end,
        GetInfoText = function()
            if InCombatLockdown() then stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: C_GuildInfo.GetInfoText() (fight)"; return "" end
            if not stub.HardwareOnly("C_GuildInfo.GetInfoText()") then return "" end
            record("GetInfoText")
            return S().inGuild and S().info or ""
        end,
        SetMOTD = function(text)
            if not stub.HardwareOnly("C_GuildInfo.SetMOTD()") then return end
            record("SetMOTD", text)
        end,
        SetInfoText = function(text)
            if not stub.HardwareOnly("C_GuildInfo.SetInfoText()") then return end
            record("SetInfoText", text)
        end,
        SetNote = function(guid, note, isPublic)
            if not stub.HardwareOnly("C_GuildInfo.SetNote()") then return end
            record("SetNote", guid, note, isPublic)
        end,
        -- Invite, Promote, Demote, Uninvite, SetLeader and Leave carry no flag in
        -- the game's docs, but the client refuses them from addon code even in a
        -- click (ADDON_ACTION_FORBIDDEN, seen in game with Invite and Promote): only
        -- the game's own code runs them, its secure slash commands among it. The
        -- server moves the member one rank (or drops them) and answers with a
        -- roster update a moment later; spec.drop = how many of these the server
        -- ignores (a guess at what a refused step looks like).
        Promote = function(name) if stub.SecureOnly("C_GuildInfo.Promote()") then step("Promote", name, -1) end end,
        Demote = function(name) if stub.SecureOnly("C_GuildInfo.Demote()") then step("Demote", name, 1) end end,
        Uninvite = function(name)
            if not stub.SecureOnly("C_GuildInfo.Uninvite()") then return end
            record("Uninvite", name)
            for i, m in ipairs(S().members) do
                if m.name == name then table.remove(S().members, i); break end
            end
            C_Timer.After(0, function()
                stub.FireEvent("CLUB_MEMBER_REMOVED", GW.CLUB)
                stub.FireEvent("GUILD_ROSTER_UPDATE", false)
            end)
        end,
        -- spec.authRanks = { [rankOrder] = true }: ranks that need an authenticator.
        IsGuildRankAssignmentAllowed = function(guid, rankOrder) return not (S().authRanks or {})[rankOrder] end,
        -- Refused from any macro too, even the game's own /ginvite in a secure
        -- macro button (seen in game: "A macro script has been blocked").
        Invite = function(name)
            if stub.NotFromMacro("C_GuildInfo.Invite()") and stub.SecureOnly("C_GuildInfo.Invite()") then record("GuildInvite", name) end
        end,
        SetLeader = function(name) if stub.SecureOnly("C_GuildInfo.SetLeader()") then record("SetLeader", name) end end,
        Leave = function() if stub.SecureOnly("C_GuildInfo.Leave()") then record("GuildLeave") end end,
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
            for _, st in ipairs(streamsOf(id)) do
                if st.id == streamId and st.marker then return st.marker end   -- the last read message's time
                if st.id == streamId and st.unread then return 1700000000 end
            end
            return nil
        end,
        AdvanceStreamViewMarker = function(id, streamId)
            record("AdvanceStreamViewMarker", id, streamId)
            for _, st in ipairs(streamsOf(id)) do if st.id == streamId then st.unread, st.marker = nil, nil end end
        end,
        GetStreamInfo = function(id, streamId)
            for _, st in ipairs(streamsOf(id)) do
                if st.id == streamId then return { streamId = st.id, name = st.name, streamType = st.type, leadersAndModeratorsOnly = st.type == 2 } end
            end
        end,
        IsSubscribedToStream = function(id, streamId) return subscribed(id, streamId) end,
        -- With spec.lateSubscribe a channel connects a moment after it's focused, as
        -- the game's window waits for (CLUB_STREAM_SUBSCRIBED, CommunitiesFrame.lua).
        FocusStream = function(id, streamId)
            record("FocusStream", id, streamId)
            if S().lateSubscribe and not S().subscribed[streamId] then
                C_Timer.After(0, function()
                    S().subscribed[streamId] = true
                    stub.FireEvent("CLUB_STREAM_SUBSCRIBED", id, streamId)
                end)
            end
            return true
        end,
        UnfocusStream = function(id, streamId) record("UnfocusStream", id, streamId) end,
        SetAutoAdvanceStreamViewMarker = function(id, streamId) record("AutoAdvance", id, streamId) end,
        ClearAutoAdvanceStreamViewMarker = function() record("ClearAutoAdvance") end,
        GetMessageRanges = function(id, streamId)
            local h = held(streamId)
            -- spec.emptyRange: the client holds one range with nothing in it
            -- (newest before oldest), which the game's RangeIsEmpty treats as none.
            if #h == 0 and S().emptyRange then
                return { { oldestMessageId = { epoch = 1, position = 1 }, newestMessageId = { epoch = 0, position = 0 } } }
            end
            if #h == 0 then return {} end
            return { { oldestMessageId = msgId(h[1]), newestMessageId = msgId(h[#h]) } }
        end,
        GetMessagesBefore = function(id, streamId, newest, count)
            local h, out = held(streamId), {}
            local stop
            for i, m in ipairs(h) do if m.epoch == newest.epoch and m.position == newest.position then stop = i end end
            if not stop then return out end
            for i = math.max(1, stop - count + 1), stop do out[#out + 1] = messageInfo(h[i]) end
            return out
        end,
        GetMessageInfo = function(id, streamId, messageId)
            local i = indexOf(streamId, messageId)
            return i and messageInfo(chatOf(streamId).list[i]) or nil
        end,
        IsBeginningOfStream = function(id, streamId, messageId)
            local first = chatOf(streamId).list[1]
            return first == nil or (messageId ~= nil and first.epoch == messageId.epoch and first.position == messageId.position)
        end,
        -- true when the client already holds them; else they come a moment later.
        RequestMoreMessagesBefore = function(id, streamId, messageId, count)
            record("RequestMore", streamId, count)
            -- A guess: a channel not yet connected sends nothing back. The game only
            -- asks once IsSubscribedToStream says yes, which suggests as much.
            if not subscribed(id, streamId) then return false end
            local c = chatOf(streamId)
            local want = math.min(#c.list, c.held + (count or 100))
            if messageId == nil and c.held > 0 then return true end
            C_Timer.After(0, function()
                c.held = want
                stub.FireEvent("CLUB_MESSAGE_HISTORY_RECEIVED", GW.CLUB, streamId)
            end)
            return false
        end,
        -- HasRestrictions: refused in chat lockdown (a guess at its rule, from how
        -- whispers behave there); sent from a key press.
        SendMessage = function(id, streamId, text)
            if locked() then stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: C_Club.SendMessage() (chat lockdown)"; return end
            if not stub.HardwareOnly("C_Club.SendMessage()") then return end
            record("SendMessage", id, streamId, text)
            C_Timer.After(0, function() GW.Say(streamId, me().name, text) end)
        end,
        DestroyMessage = function(id, streamId, messageId)
            if not stub.HardwareOnly("C_Club.DestroyMessage()") then return end
            record("DestroyMessage", streamId, messageId.epoch)
            local i = indexOf(streamId, messageId)
            if i then
                local m = chatOf(streamId).list[i]
                m.destroyed, m.destroyedBy = true, me().name
                stub.FireEvent("CLUB_MESSAGE_UPDATED", id, streamId, msgId(m))
            end
        end,
        GetClubPrivileges = function(id)
            local p = S().privileges or {}
            return { canDestroyOwnMessage = p.own ~= false, canDestroyOtherMessage = p.other == true }
        end,
        IsAccountMuted = function() return S().muted == true end,
        -- HasRestrictions, and blocked from addon code even out of a fight with
        -- no restriction on (seen in game, once per community card on open).
        SetAvatarTexture = function(tex, avatarId, clubType)
            stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: C_Club.SetAvatarTexture()"
        end,
        ShouldAllowClubType = function(t)
            if not loaded("ShouldAllowClubType") then return nil end
            return S().communitiesOn ~= false and t ~= Enum.ClubType.Guild
        end,
        SetFavorite = function(id, on) record("SetFavorite", id, on) end,
        GetClubCapacity = function()
            if not loaded("GetClubCapacity") then return nil end
            return S().capacity or 1000
        end,
        -- The game's member list asks for this on showing a club (OnClubSelected).
        FocusMembers = function(id) record("FocusMembers", id) end,
        AreMembersReady = function(id)
            if not loaded("AreMembersReady") then return nil end
            return id == GW.CLUB and S().ready ~= false
        end,
        GetClubMembers = function(id)
            if not loaded("GetClubMembers") then return nil end
            local out = {}
            if id == GW.CLUB and S().inGuild and S().ready ~= false then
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
-- room, C_Club.GetClubCapacity), cvars (the game's CVars, as strings),
-- drop (how many promote/demote steps the server ignores), authRanks ({ [rankOrder] = true }:
-- ranks that need an authenticator), motd, info (the guild's texts), log (the guild
-- log, oldest first: { type, player1, player2, rank, years, months, days, hours }).
-- news (the guild news, see GuildNewsSort), newsFilters ({ [id] = false }: off),
-- guildAchievements, encounterNews (the filters the game hides when off).
function GW.world(spec)
    spec = spec or {}
    return function()
        GW.popup = nil
        GW.state = { calls = {}, members = spec.members or GW.Members(), inGuild = spec.inGuild ~= false,
            guildName = spec.guildName or "Lanterns of the Vale", ready = spec.ready, loaded = spec.loaded,
            rights = spec.rights or { invite = true, promote = true, demote = true, remove = true, editNote = true,
                viewOfficer = true, editOfficer = true, motd = true, info = true, officer = true, speak = true },
            clubs = spec.clubs or {}, invitations = spec.invitations or {}, finder = spec.finder, finderReason = spec.finderReason, renameRequired = spec.renameRequired, voice = spec.voice, voiceError = spec.voiceError, voiceUsable = spec.voiceUsable, voiceChannels = {},
            communitiesOn = spec.communitiesOn, canChat = spec.canChat, drop = spec.drop, authRanks = spec.authRanks, chat = {}, motd = spec.motd or "", info = spec.info or "", log = spec.log or {}, news = spec.news or {},
            newsFilters = spec.newsFilters or {}, guildAchievements = spec.guildAchievements, encounterNews = spec.encounterNews, timestamps = spec.timestamps, privileges = spec.privileges, muted = spec.muted, chatDisabled = spec.chatDisabled, capacity = spec.capacity, cvars = spec.cvars or {},
            lateSubscribe = spec.lateSubscribe, subscribed = {}, emptyRange = spec.emptyRange,
            guildStreams = spec.guildStreams or { { id = 1, name = "Guild", type = 1 }, { id = 2, name = "Officer", type = 2 } } }
        local epoch = 1700000000000000
        for streamId, list in pairs(spec.chat or {}) do
            local c = { list = {}, held = 0 }
            for i, m in ipairs(list) do
                epoch = m.at and m.at * 1000000 or epoch + 60000000
                c.list[i] = { who = m.who, text = m.text, epoch = epoch, position = 1, destroyed = m.destroyed, edited = m.edited }
            end
            c.held = math.min(#c.list, spec.held or 100)
            GW.state.chat[streamId] = c
        end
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
