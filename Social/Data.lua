-- Data for the social window: Battle.net friends, friend requests, recent allies,
-- ignores and the raid, read entry by entry into plain tables, plus the game's own
-- calls for each action (mirroring FriendsListUtil, FriendRequestsList,
-- Blizzard_RecentAllies and RaidFrameSocialView).
--
-- Friends are read with BNGetNumFriends + C_BattleNet.GetFriendAccountInfo(i), never
-- C_BattleNet.SearchFriends (flagged HasRestrictions); the search box filters what's
-- read. None of this is documented as secret, but a name that ever came back secret
-- would simply be left out.

local _, DUI = ...
DUI.Social = DUI.Social or {}
local ns = DUI.Social
local L = DUI.L

local Data = {}
ns.Data = Data

Data.CLIENT_WOW = "WoW"   -- BNET_CLIENT_WOW: a friend in some version of World of Warcraft
Data.GROUP_SIZE = 5       -- players per raid group (PLAYERS_PER_GROUP)
Data.GROUPS = 8           -- NUM_RAID_GROUPS

local secret = DUI.IsSecret
local function str(v) return type(v) == "string" and not secret(v) and v ~= "" and v or nil end
local function num(v) return type(v) == "number" and not secret(v) and v or nil end
local function plainBool(v) if type(v) == "boolean" and not secret(v) then return v end end

local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e, f, g, h, i, j, k, l = pcall(fn, ...)
    if ok then return a, b, c, d, e, f, g, h, i, j, k, l end
end

local function bn() return type(C_BattleNet) == "table" and C_BattleNet or nil end
local function allies() return type(C_RecentAllies) == "table" and C_RecentAllies or nil end
local function party() return type(C_PartyInfo) == "table" and C_PartyInfo or nil end

-- Seconds since a wall-clock time (lastOnlineTime, an interaction's timestamp).
local function ago(t)
    t = num(t)
    if not t or t <= 0 then return nil end
    return math.max(0, time() - t)
end

-- A duration as a count and its unit: minutes, hours, days or weeks.
local function span(seconds)
    if seconds < 3600 then return math.max(1, math.floor(seconds / 60)), "min" end
    if seconds < 86400 then return math.floor(seconds / 3600), "hour" end
    if seconds < 86400 * 14 then return math.floor(seconds / 86400), "day" end
    return math.floor(seconds / (86400 * 7)), "week"
end

-- A duration in words: "20 min", "2 hours", "3 days", "2 weeks".
function Data.Span(seconds)
    if type(seconds) ~= "number" then return "" end
    local n, unit = span(seconds)
    local fmt = unit == "min" and L["%d min"] or unit == "week" and L["%d weeks"]
        or unit == "hour" and (n == 1 and L["%d hour"] or L["%d hours"])
        or (n == 1 and L["%d day"] or L["%d days"])
    return string.format(fmt, n)
end

-- "3 days ago", "just now" (lastOnline, interactions). Each is a whole sentence
-- so a language can change the words around the number (German "vor 3 Tagen").
function Data.Ago(seconds)
    if type(seconds) ~= "number" then return "" end
    if seconds < 60 then return L["just now"] end
    local n, unit = span(seconds)
    local fmt = unit == "min" and L["%d min ago"] or unit == "week" and L["%d weeks ago"]
        or unit == "hour" and (n == 1 and L["%d hour ago"] or L["%d hours ago"])
        or (n == 1 and L["%d day ago"] or L["%d days ago"])
    return string.format(fmt, n)
end

-- Short age for a row's right edge: "20 min", "3 h", "2 d".
function Data.Short(seconds)
    if type(seconds) ~= "number" then return "" end
    if seconds < 3600 then return string.format(L["%d min"], math.max(1, math.floor(seconds / 60))) end
    if seconds < 86400 then return string.format(L["%d h"], math.floor(seconds / 3600)) end
    return string.format(L["%d d"], math.floor(seconds / 86400))
end

-- Friends (Battle.net, including title friends)

-- A friend's ruleset word ("PvP"), or the realm name whole when it has none.
function Data.Ruleset(realm) return DUI.Alts.RulesetOf(realm) or realm end

-- An unknown ruleset keeps the invite option: the game has the final say.
function Data.SameRuleset(realm) return DUI.Alts.SameRuleset(realm) end

Data.FACTIONS = { Alliance = true, Horde = true }

-- A faction as the game's token ("Alliance" or "Horde"): the Battle.net info gives that,
-- and a client that hands over the localized name gets it by the game's own words.
function Data.FactionOf(name)
    name = str(name)
    if not name then return nil end
    if Data.FACTIONS[name] then return name end
    if name == _G.FACTION_ALLIANCE then return "Alliance" end
    if name == _G.FACTION_HORDE then return "Horde" end
    return nil
end

-- Whether this server lets the two factions group (retail's cross-faction parties). The
-- game's party button asks this before it asks the friend's faction.
function Data.CanCrossFaction()
    local P = party()
    return P ~= nil and call(P.CanFormCrossFactionParties) == true
end

-- Same faction as the player's, as the game's party button asks, unless the server lets
-- the factions group. A friend whose faction isn't known is left to the game, like an
-- unknown ruleset.
function Data.SameFaction(f)
    local mine = type(UnitFactionGroup) == "function" and Data.FactionOf(UnitFactionGroup("player")) or nil
    return f == nil or f.faction == nil or mine == nil or f.faction == mine or Data.CanCrossFaction()
end

-- One game account's part of a friend: the character in this World of Warcraft, the
-- realm, or the other game they're in.
local function play(f, g)
    f.gameAccountID = num(g.gameAccountID)
    f.inGame = g.clientProgram == Data.CLIENT_WOW and (g.wowProjectID == nil or g.wowProjectID == WOW_PROJECT_ID)
    if f.inGame then
        f.char, f.class, f.level = str(g.characterName), str(g.classFilename), num(g.characterLevel)
        f.zone, f.race = str(g.areaName), str(g.raceName)
        f.faction = Data.FactionOf(g.factionName)
        -- What the game's party button reads besides: the game account to invite, its
        -- realm (0 = no info yet) and whether it's in this region.
        f.guid, f.realmID, f.region = str(g.playerGuid), num(g.realmID), plainBool(g.isInCurrentRegion)
        f.realmName = str(g.realmName)   -- to tell two players of one name apart
    end
    -- Like the game's own card: the display name, only within the player's region.
    if g.clientProgram == Data.CLIENT_WOW and g.isInCurrentRegion ~= false then
        f.realm = str(g.realmDisplayName) or str(g.realmName)
        f.ruleset = Data.Ruleset(f.realm)
    end
    if not f.char then f.game = str(g.richPresence) or (g.clientProgram == Data.CLIENT_WOW and L["World of Warcraft"]) or L["Battle.net"] end
    return f
end

-- The Battle.net app itself and its launcher count as game accounts too; the game's
-- own card leaves them out (BNET_CLIENT_APP, BNET_CLIENT_CLNT).
local function launcher(program)
    return program == (_G.BNET_CLIENT_APP or "App") or program == (_G.BNET_CLIENT_CLNT or "CLNT")
end

-- A friend can play on several game accounts at once (two copies of the game on one
-- Battle.net account). GetFriendAccountInfo gives only the one in focus; the rest are
-- read one by one, as the game's own friends card does.
local function accounts(index, focus)
    local B = bn()
    local n = index and B and num(call(B.GetFriendNumGameAccounts, index)) or 0
    if n < 2 then return nil end
    local out = {}
    for a = 1, n do
        local g = call(B.GetFriendGameAccountInfo, index, a)
        if type(g) == "table" and g.isOnline ~= false and g.hasFocus ~= true and not launcher(g.clientProgram)
            and not (focus and num(g.gameAccountID) == focus) then
            out[#out + 1] = play({}, g)
        end
    end
    return #out > 0 and out or nil
end

-- One friend: { id, account, tag, favorite, status ("on", "away", "busy", "off"),
-- inGame (in this World of Warcraft), char, class, level, zone, race, faction
-- ("Alliance" or "Horde"), ruleset, game (another game's name), lastOnline (seconds
-- ago), note, broadcast, gameAccountID, others (the other game accounts online, each
-- with the same character fields) }. index: its place in the friends list, to read
-- the other game accounts.
local function friend(info, index)
    if type(info) ~= "table" then return nil end
    local g = type(info.gameAccountInfo) == "table" and info.gameAccountInfo or {}
    local f = { id = num(info.bnetAccountID), account = str(info.accountName) or str(info.battleTag) or "?",
        tag = str(info.battleTag), favorite = info.isFavorite == true, note = str(info.note),
        broadcast = str(info.customMessage), gameAccountID = num(g.gameAccountID), friendLevel = num(info.friendLevel),
        tags = type(info.friendTags) == "table" and info.friendTags or nil }
    -- When the broadcast was sent: the game's card says it for one sent within a year.
    local sent = f.broadcast and ago(info.customMessageTime)
    if sent and sent < 365 * 86400 then f.broadcastAgo = sent end
    local online = g.isOnline == true
    if not online then
        f.status = "off"
        f.lastOnline = ago(info.lastOnlineTime)
        return f
    end
    if info.isDND == true or g.isGameBusy == true then f.status = "busy"
    elseif info.isAFK == true or g.isGameAFK == true then f.status = "away"
    else f.status = "on" end
    play(f, g)
    local others = accounts(index, f.gameAccountID)
    -- In focus is whatever they touched last: when that's another game and a character
    -- is in this one, the character leads, so the row, the filter and Invite see it.
    if others and not f.inGame then
        for i, o in ipairs(others) do
            if o.inGame then
                others[i] = play({}, g)
                for _, k in ipairs({ "inGame", "char", "class", "level", "zone", "race", "faction", "guid", "realmID",
                    "region", "realmName", "realm", "ruleset", "game", "gameAccountID" }) do
                    f[k] = o[k]
                end
                break
            end
        end
    end
    f.others = others
    return f
end

-- A friend from account info read elsewhere (a recruit's).
function Data.FriendOf(info) return friend(info) end

-- One friend by Battle.net account id (from a whisper conversation).
function Data.Friend(id)
    local B = C_BattleNet
    if type(B) == "table" and type(id) == "number" and type(B.GetAccountInfoByID) == "function" then
        -- Its place in the list too, so its other game accounts are read.
        local n, index = num(call(BNGetNumFriends)) or 0, nil
        for i = 1, n do
            local info = call(B.GetFriendAccountInfo, i)
            if type(info) == "table" and num(info.bnetAccountID) == id then index = i; break end
        end
        return friend(B.GetAccountInfoByID(id), index)
    end
end

-- Every friend in the client's order (online first).
function Data.Friends()
    local out = {}
    local B = bn()
    local n = call(BNGetNumFriends)
    if not (B and num(n)) then return out end
    for i = 1, n do
        local f = friend(call(B.GetFriendAccountInfo, i), i)
        if f then
            f.index = i
            out[#out + 1] = f
        end
    end
    return out
end

function Data.Online()
    local _, on = call(BNGetNumFriends)
    return num(on) or 0
end

function Data.Ignores()
    local out = {}
    local F = type(C_FriendList) == "table" and C_FriendList
    local n = F and num(call(F.GetNumIgnores)) or 0
    for i = 1, n do
        local name = str(call(F.GetIgnoreName, i))
        if name then out[#out + 1] = name end
    end
    return out
end

-- The player's own Battle.net status ("on", "away", "busy" or "hidden" when appearing
-- offline) and broadcast. BNGetInfo's 8th return says whether you appear offline, read
-- first like the game's own SocialUIUtil.GetPresenceTypeSelf.
function Data.Me()
    local _, tag, _, broadcast, afk, dnd, _, hidden = call(BNGetInfo)
    local status = hidden == true and "hidden" or afk == true and "away" or dnd == true and "busy" or "on"
    return status, str(broadcast), str(tag)
end

-- Only from a click (the calls are HasRestrictions). One call per click: two in a row (set Away, then
-- clear Busy) leave the game on Busy, and a later click can't undo it. Available clears the one that is
-- on; any pick while appearing offline shows you again first.
function Data.SetStatus(status)
    local B = bn()
    if not B then return end
    local now = Data.Me()
    if status == "hidden" then call(B.SetAppearOffline, true)
    elseif now == "hidden" then call(B.SetAppearOffline, false)
    elseif status == "away" then call(B.SetAFK, true)
    elseif status == "busy" then call(B.SetDND, true)
    elseif now == "away" then call(B.SetAFK, false)
    elseif now == "busy" then call(B.SetDND, false) end
end

function Data.Broadcast(text)
    local B = bn()
    if B then call(B.SetCustomMessage, text or "") end
end

-- Who a whisper to a friend goes to (Pad.Whisper, Pad.WhisperOver).
function Data.FriendWho(f)
    if not (f and f.account) then return nil end
    return { bn = f.id, name = f.account }
end

function Data.WhisperFriend(f)
    local who = Data.FriendWho(f)
    if who then DUI.Pad.Whisper(who) end
end

-- Invite when they're in this game, on the same ruleset and faction (or a server that
-- lets them group), with their realm and region known, like the game's party button
-- (FriendsFrame_GetInviteRestriction). That function can't be asked: its player's
-- faction and realm are set only when the game's own friends window is shown, and
-- ours takes its place.
function Data.CanInviteFriend(f)
    return f ~= nil and f.inGame == true and f.gameAccountID ~= nil
        and f.realmID ~= 0 and f.region ~= false
        and Data.SameRuleset(f.realm) and Data.SameFaction(f)
        and not Data.InGroup(f.char, f.realmName)
end

-- The game's FriendsFrame_InviteOrRequestToJoin: a friend who is already in a group is
-- asked to be invited ("request"), anyone else is invited. The type comes from the
-- game's GetDisplayedInviteType when this client has it.
-- What the button does for this friend: "INVITE", "SUGGEST_INVITE" (you're in a group you
-- don't lead: the leader is asked) or "REQUEST_INVITE" (ask to join theirs). The game's
-- cross-faction kinds ("..._CROSS_FACTION") count as their plain kind.
function Data.InviteKind(f)
    local kind = (f and f.guid and type(GetDisplayedInviteType) == "function") and str(call(GetDisplayedInviteType, f.guid)) or nil
    if kind and kind:find("^REQUEST_INVITE") then return "REQUEST_INVITE" end
    if kind and kind:find("^SUGGEST_INVITE") then return "SUGGEST_INVITE" end
    return "INVITE"
end

-- The game's FriendsListUtil.InviteOrRequestToJoin: a request goes to the friend, a
-- suggestion to a full party stops with the game's own message, anything else invites.
function Data.InviteFriend(f)
    local B = bn()
    if not (B and Data.CanInviteFriend(f)) then return end
    local kind = Data.InviteKind(f)
    if kind == "REQUEST_INVITE" and type(BNRequestInviteFriend) == "function" then
        call(BNRequestInviteFriend, f.gameAccountID)
        return
    end
    local P = party()
    if kind == "SUGGEST_INVITE" and P and call(P.IsPartyFull) == true then
        if UIErrorsFrame and ERR_GROUP_FULL then UIErrorsFrame:AddMessage(ERR_GROUP_FULL, 1, 0.1, 0.1) end
        return
    end
    call(B.InviteFriend, f.gameAccountID)
end

-- Recruit A Friend's summon (retail): to or from a recruit you're in a group with.
-- SummonFriend is what the game's own menu calls.
local function raf() return DUI.IS_RETAIL and type(C_RecruitAFriend) == "table" and C_RecruitAFriend or nil end
function Data.CanSummon(f)
    local R = raf()
    return R ~= nil and f ~= nil and f.guid ~= nil and f.inGame == true and call(R.IsRecruitAFriendLinked, f.guid) == true
end

-- Seconds until the next one, 0 when it's ready.
function Data.SummonWait()
    local R = raf()
    if not R then return 0 end
    local start, duration = R.GetSummonFriendCooldown()
    start, duration = num(start) or 0, num(duration) or 0
    return start > 0 and math.max(0, start + duration - GetTime()) or 0
end

function Data.SummonReady(f)
    return Data.CanSummon(f) and Data.SummonWait() <= 0 and call(raf().CanSummonFriend, f.guid) == true
end

function Data.SummonWord()
    local left = Data.SummonWait()
    if left > 0 then return string.format(RAF_SUMMON_WITH_COOLDOWN or L["Summon (%s)"], SecondsToTime(left, true)) end
    return RAF_SUMMON or L["Summon@@action"]
end

function Data.Summon(f)
    if not Data.SummonReady(f) then return end
    local name = f.char or ""
    if f.realmName and f.realmName ~= "" then name = name .. "-" .. f.realmName end
    raf().SummonFriend(f.guid, name)
end

-- Friend tags (retail): what a friend plays, set by you.
function Data.TagsOn()
    local B = bn()
    return DUI.IS_RETAIL and B ~= nil and call(B.AreFriendTagsEnabled) == true and type(SocialUIUtil) == "table"
end

-- Interests, then roles, in the game's order.
function Data.TagLists()
    if not Data.TagsOn() then return {}, {} end
    return SocialUIUtil.GetSupportedBattleNetFriendTagInterestsForCurrentGameType() or {},
        SocialUIUtil.GetSupportedBattleNetFriendTagRolesForCurrentGameType() or {}
end

function Data.TagWord(tag) return SocialUIUtil.GetLabelForBattleNetFriendTag(tag) or "" end

function Data.TagWords(f)
    if not (f and f.tags and Data.TagsOn()) then return nil end
    local out = {}
    for _, t in ipairs(f.tags) do
        local w = Data.TagWord(t)
        if w ~= "" then out[#out + 1] = w end
    end
    return #out > 0 and table.concat(out, LIST_DELIMITER or ", ") or nil
end

function Data.HasTag(f, tag)
    for _, t in ipairs(f.tags or {}) do if t == tag then return true end end
    return false
end

function Data.SetTags(f, tags) local B = bn(); if B and f and f.id then B.SetFriendTags(f.id, tags) end end

-- The queued or listed group a friend is in, by any of their characters.
function Data.QueueGroup(f)
    local Q = DUI.IS_RETAIL and type(C_SocialQueue) == "table" and C_SocialQueue or nil
    if not (Q and f and f.guid) then return nil end
    local guid = call(Q.GetGroupForPlayer, f.guid)
    local queues = guid and call(Q.GetGroupQueues, guid)
    return type(queues) == "table" and #queues > 0 and guid or nil
end

-- A World of Warcraft friend's own name for you to pick (retail), and asking one of them
-- to be a BattleTag friend.
Data.TITLE_FRIEND = 3   -- Enum.BattleNetFriendLevel.Title
function Data.IsTitleFriend(f)
    local B = bn()
    return DUI.IS_RETAIL and f ~= nil and f.friendLevel == Data.TITLE_FRIEND and B ~= nil and call(B.AreTitleFriendsEnabled) == true
end
function Data.CanNameFriend(f) return Data.IsTitleFriend(f) and call(bn().AreTitleFriendCustomNamesEnabled) == true end
function Data.FriendName(f) return str(call(bn().GetCustomTitleFriendName, f.id)) or "" end
function Data.NameFriend(f, text) bn().SetCustomTitleFriendName(f.id, text or "") end

-- Someone's houses (retail). The answer comes with VIEW_HOUSES_LIST_RECIEVED.
function Data.CanViewHouses(f)
    return DUI.IS_RETAIL and f ~= nil and f.guid ~= nil and type(C_Housing) == "table" and call(C_Housing.IsHousingServiceEnabled) == true
end
function Data.AskHouses(f) C_Housing.GetOthersOwnedHouses(f.guid, f.id, false) end
function Data.Visit(h) C_Housing.VisitHouse(h.neighborhoodGUID, h.houseGUID, h.plotID) end

-- Names the game would complete in its own Add friend box.
function Data.CompleteName(text, cursor)
    if not (DUI.IS_RETAIL and type(C_AutoComplete) == "table" and type(AUTOCOMPLETE_LIST) == "table") then return {} end
    text = str(text) or ""
    if #text < 2 or text:find("[#@]") then return {} end
    local out = {}
    local lists = AUTOCOMPLETE_LIST.ADDFRIEND
    for _, r in ipairs(call(C_AutoComplete.GetAutoCompleteResults, text, 6, cursor or #text, false, lists.include, lists.exclude) or {}) do
        local name = str(r.name)
        if name then out[#out + 1] = { insert = name, from = 1, to = #text, label = name } end
    end
    return out
end

-- The ones among your recent allies the client files under these categories: it alone
-- knows which activity is a dungeon and which a raid.
function Data.AlliesIn(category)
    local A = allies()
    local found = A and call(A.SearchRecentAllies, { searchText = "", isOnline = false, isAFK = false, isDND = false, isOffline = false,
        interactionCategoryFilters = { category } })
    local out = {}
    for _, a in ipairs(type(found) == "table" and found or {}) do
        local guid = type(a.characterData) == "table" and str(a.characterData.guid)
        if guid then out[guid] = true end
    end
    return out
end

local blockOf

-- Everyone a friend could be invited as: the character in focus and each other game
-- account, as the game's invite button lists them (FriendsListTemplates'
-- ShowPartyInviteTargetSelectionDropdown). Each: { acc (the account, as Data.InviteFriend
-- takes it), ok (can be invited now), why (or why not) }. Other games are listed too,
-- off, as the game's menu has them.
function Data.InviteTargets(f)
    local out = {}
    if not f or f.status == "off" then return out end
    local function add(a)
        if a.inGame or a.game then
            local ok = Data.CanInviteFriend(a)
            out[#out + 1] = { acc = a, ok = ok, why = not ok and blockOf(a) or nil }
        end
    end
    add(f)
    for _, o in ipairs(f.others or {}) do add(o) end
    return out
end

-- How many of them can be invited now: two or more and the game asks which.
function Data.Invitable(f)
    local n, first = 0, nil
    for _, t in ipairs(Data.InviteTargets(f)) do
        if t.ok then n = n + 1; first = first or t.acc end
    end
    return n, first
end

-- Why an online friend can't be invited, in the game's own words (FriendsListUtil's
-- GetGameAccountPartyInviteRestriction and its ERR_TRAVEL_PASS texts), or nil when they can
-- be, or are offline, or are already in the group.
-- One game account's reason, whatever their other accounts allow.
function blockOf(f)
    if not f or f.status == "off" or Data.CanInviteFriend(f) then return nil end
    if not f.inGame then return _G.ERR_TRAVEL_PASS_NOT_WOW or L["Not playing World of Warcraft"] end
    if f.char and Data.InGroup(f.char, f.realmName) then return nil end
    if not Data.SameFaction(f) then return _G.ERR_TRAVEL_PASS_NOT_ALLIED or L["Not of your faction"] end
    if f.realmID == 0 then return _G.ERR_TRAVEL_PASS_NO_INFO or L["No realm information yet"] end
    if f.region == false then return _G.ERR_TRAVEL_PASS_DIFFERENT_REGION or L["In another region"] end
    if not Data.SameRuleset(f.realm) then return L["On another ruleset"] end
    return nil
end

function Data.InviteBlock(f)
    -- Another of their accounts can be invited: nothing to explain on the friend.
    if f and f.others and Data.Invitable(f) > 0 then return nil end
    return blockOf(f)
end

-- Report a player through the game's own report window, as its menus do
-- (UnitPopupReportButtonMixin): a player location from the character's GUID, offered only
-- when the game says that player can be reported. kind: an Enum.ReportType name
-- ("Friend", "RecentAlly", "GroupMember").
local function location(guid)
    local PL = _G.PlayerLocation
    guid = str(guid)
    if not (guid and type(PL) == "table" and type(PL.CreateFromGUID) == "function") then return nil end
    return call(PL.CreateFromGUID, PL, guid)
end

function Data.CanReport(guid)
    local R = type(C_ReportSystem) == "table" and C_ReportSystem or nil
    local loc = R and location(guid)
    return loc ~= nil and call(R.CanReportPlayer, loc) == true
end

-- A request is reported by its Battle.net id, as the game's Decline menu does.
local function bnLocation(id)
    local PL = _G.PlayerLocation
    if not (num(id) and type(PL) == "table" and type(PL.CreateFromBattleNetID) == "function") then return nil end
    return call(PL.CreateFromBattleNetID, PL, id)
end

function Data.ReportRequest(r)
    local info, frame = _G.ReportInfo, _G.ReportFrame
    local types = Enum and Enum.ReportType
    local loc = r and bnLocation(r.id)
    if not (loc and type(info) == "table" and info.CreateReportInfoFromType and type(frame) == "table" and frame.InitiateReport and types and types.Friend) then return end
    DUI.SafeCall(function()
        local report = info:CreateReportInfoFromType(types.Friend)
        if report then frame:InitiateReport(report, r.account, loc, true) end
    end)
end

function Data.Report(kind, name, guid, bnet)
    if not Data.CanReport(guid) then return end
    local info, frame = _G.ReportInfo, _G.ReportFrame
    local types = Enum and Enum.ReportType
    if not (type(info) == "table" and info.CreateReportInfoFromType and type(frame) == "table" and frame.InitiateReport and types and types[kind]) then return end
    DUI.SafeCall(function()
        local report = info:CreateReportInfoFromType(types[kind])
        if report then frame:InitiateReport(report, name, location(guid), bnet == true) end
    end)
end

-- A whisper is reported as the game's player menu reports a name in chat: by its chat
-- line while the client still has it ("Report Chat"), else by the character ("Report
-- Player"; UnitPopupReportChatButtonMixin, UnitPopupReportFriendButtonMixin). Answers the
-- Enum.ReportType name and the player location, or nil when there is nothing the game
-- would report.
local function chatLocation(lineID)
    local PL, CI = _G.PlayerLocation, _G.C_ChatInfo
    lineID = num(lineID)
    if not (lineID and type(PL) == "table" and type(PL.CreateFromChatLineID) == "function"
        and type(CI) == "table" and type(CI.IsValidChatLine) == "function") then return nil end
    if call(CI.IsValidChatLine, lineID) ~= true then return nil end
    return call(PL.CreateFromChatLineID, PL, lineID)
end

function Data.WhisperReport(guid, lineID)
    local R = type(C_ReportSystem) == "table" and C_ReportSystem or nil
    if not R then return nil end
    local loc, kind = chatLocation(lineID), "Chat"
    if not loc then loc, kind = location(guid), "Friend" end
    if loc and call(R.CanReportPlayer, loc) == true then return kind, loc end
    return nil
end

function Data.ReportWhisper(name, guid, lineID)
    local kind, loc = Data.WhisperReport(guid, lineID)
    local info, frame = _G.ReportInfo, _G.ReportFrame
    local types = Enum and Enum.ReportType
    if not (kind and type(info) == "table" and info.CreateReportInfoFromType and type(frame) == "table" and frame.InitiateReport and types and types[kind]) then return end
    DUI.SafeCall(function()
        local report = info:CreateReportInfoFromType(types[kind])
        if report then frame:InitiateReport(report, name, loc, false) end
    end)
end

-- A character's name shown selected in a box, to copy with Ctrl+C (the game's Copy
-- Character Name: an addon can't write the clipboard). The name without its realm, as the
-- game copies it.
function Data.CopyName(name)
    name = str(name)
    if not name then return end
    DUI.Widgets.Ask({ key = "copyName", text = L["Press Ctrl+C to copy the name."], yes = CLOSE or L["Close"], no = false,
        input = { initial = (name:match("^([^%-]+)") or name), locked = true } })
end

-- Battle.net blocked players (BNGetNumBlocked, BNGetBlockedInfo): { id, name }.
function Data.Blocked()
    local out = {}
    local n = num(call(BNGetNumBlocked)) or 0
    for i = 1, n do
        local id, name = call(BNGetBlockedInfo, i)
        id, name = num(id), str(name)
        if id and name then out[#out + 1] = { id = id, name = name } end
    end
    return out
end

function Data.Unblock(id) local B = bn(); if B and id then call(B.SetBlocked, id, false) end end

-- The game's friends lists turned off for this account (parental controls and the like).
function Data.FriendsOff()
    local R = type(C_SocialRestrictions) == "table" and C_SocialRestrictions or nil
    return R ~= nil and call(R.IsFriendsDisabled) == true
end

-- Connected to Battle.net: without it there are no friends, requests or status.
function Data.Connected()
    if type(BNConnected) ~= "function" then return true end
    return call(BNConnected) == true
end

-- A friend's friends (the game's View friends, FriendsFriendsFrame): asked from
-- Battle.net, then read when BN_REQUEST_FOF_SUCCEEDED says they came. A World of
-- Warcraft (title) friend's can't be viewed.
function Data.CanViewFriends(f)
    return f ~= nil and f.id ~= nil and f.friendLevel ~= Data.TITLE_FRIEND and type(BNRequestFOFInfo) == "function"
end

function Data.AskFriendsOf(f) if Data.CanViewFriends(f) then call(BNRequestFOFInfo, f.id) end end

-- view: "all", "potential" (not your friends yet) or "mutual". { id, name, mutual }.
function Data.FriendsOf(f, view)
    local out = {}
    if not (f and f.id) then return out end
    local mutual, potential = call(BNGetNumFOF, f.id)
    mutual, potential = num(mutual) or 0, num(potential) or 0
    local showMutual = view ~= "potential"
    local showPotential = view ~= "mutual"
    local n = (showMutual and mutual or 0) + (showPotential and potential or 0)
    for i = 1, n do
        local id, name, isMutual = call(BNGetFOFInfo, showMutual, showPotential, i)
        id, name = num(id), str(name)
        if id and name then out[#out + 1] = { id = id, name = name, mutual = isMutual == true } end
    end
    return out
end

function Data.RequestFriend(id) if num(id) then call(BNSendFriendInviteByID, id) end end

function Data.SetNote(f, note) if f and f.id then call(BNSetFriendNote, f.id, note or "") end end
function Data.SetFavorite(f, on) if f and f.id then call(BNSetFriendFavoriteFlag, f.id, on == true) end end
function Data.Remove(f) if f and f.id then call(BNRemoveFriend, f.id) end end
function Data.Unignore(name) if type(C_FriendList) == "table" then call(C_FriendList.DelIgnore, name) end end

-- Add friend, in the game's order (AddFriendFrame_Accept): a BattleTag (or email) goes
-- to Battle.net, otherwise a title friend by character name, otherwise the old
-- character friends list.
function Data.AddFriend(text)
    text = str(text)
    if not text then return end
    local B = bn()
    local _, tag, _, _, _, _, realID = call(BNGetInfo)
    if (tag and text:find("#", 1, true)) or (realID and text:find("@", 1, true)) then
        call(BNSendFriendInvite, text, "")
    elseif B and call(B.AreTitleFriendsEnabled) then
        call(B.SendTitleFriendInviteByName, text)
    elseif type(C_FriendList) == "table" and call(C_FriendList.IsLegacyFriendSystemEnabled) then
        call(C_FriendList.AddFriend, text)
    end
end

-- Friend requests

function Data.Invites()
    local out = {}
    local B = bn()
    local n = num(call(BNGetNumFriendInvites)) or 0
    for i = 1, n do
        local info = B and call(B.GetFriendInviteInfo, i)
        if type(info) == "table" and num(info.inviteID) then
            -- level: Enum.BattleNetFriendLevel (1 BattleTag, 2 Real ID, 3 a World of Warcraft friend).
            out[#out + 1] = { id = info.inviteID, account = str(info.accountName) or "?", age = ago(info.creationTimestamp),
                level = num(info.friendLevel) }
        end
    end
    return out
end

function Data.Accept(id) call(BNAcceptFriendInvite, id) end
function Data.Decline(id) call(BNDeclineFriendInvite, id) end
-- The game offers Block only for a Battle.net request, never a World of Warcraft friend's
-- (FriendsListUtil.CanAddFriendRequestSenderToBattleNetBlockList).
Data.TITLE_FRIEND = 3
function Data.CanBlock(r) return r ~= nil and r.level ~= nil and r.level ~= Data.TITLE_FRIEND end

-- Same as CONFIRM_BLOCK_INVITES' OnAccept in the game's dialog defs.
function Data.Block(id)
    local B = bn()
    if B then call(B.SetBlocked, id, true) end
    call(BNDeclineFriendInvite, id)
end

-- Recent allies

-- Shared activity by the game's interaction types (Enum.RolodexType): the chip groups,
-- and row text when the game gives none.
Data.KIND = { [1] = "party", [2] = "party", [12] = "party", [13] = "party", [14] = "party", [15] = "party",
    [16] = "party", [17] = "party", [3] = "trade", [5] = "trade", [6] = "trade", [7] = "trade", [8] = "trade",
    [9] = "trade", [10] = "trade", [4] = "whisper", [23] = "legacy" }
DUI.WithLanguage(function()
    Data.KIND_WORDS = { party = L["Grouped with you"], trade = L["Traded with you"], whisper = L["Whispered"], legacy = L["Legacy friend"] }
end)

local function classToken(id)
    local info = id and type(C_CreatureInfo) == "table" and call(C_CreatureInfo.GetClassInfo, id)
    return type(info) == "table" and str(info.classFile) or nil
end

-- One ally: { guid, name, class, level, online, status, pinned, legacy,
-- kind, what, when (seconds ago), note, location }.
local function ally(a)
    if type(a) ~= "table" or type(a.characterData) ~= "table" then return nil end
    local c, s = a.characterData, type(a.stateData) == "table" and a.stateData or {}
    local i = type(a.interactionData) == "table" and a.interactionData or {}
    local last = type(i.interactions) == "table" and i.interactions[1] or nil
    local out = { guid = str(c.guid), name = str(c.fullName) or str(c.name), short = str(c.name), class = classToken(num(c.classID)),
        level = num(c.level), online = s.isOnline == true, pinned = num(s.pinExpirationDate) ~= nil,
        legacy = s.isConvertedLegacyFriend == true, note = str(i.note), location = str(s.currentLocation),
        realm = str(c.realmName) }
    -- The race and its faction, from the character's race id.
    local raceID = num(c.raceID)
    local C = type(C_CreatureInfo) == "table" and C_CreatureInfo or nil
    if raceID and C then
        local race = call(C.GetRaceInfo, raceID)
        if type(race) == "table" then out.race = str(race.raceName) end
        local faction = call(C.GetFactionInfo, raceID)
        if type(faction) == "table" then out.faction = Data.FactionOf(faction.groupTag) or Data.FactionOf(faction.name) end
    end
    if not (out.guid and out.name) then return nil end
    out.status = not out.online and "off" or s.isDND == true and "busy" or s.isAFK == true and "away" or "on"
    -- How long the pin keeps them (the game warns near the end), and a friend request sent
    -- to them this session.
    local pin = num(s.pinExpirationDate)
    local now = type(GetServerTime) == "function" and num(GetServerTime()) or time()
    if pin then out.pinLeft = math.max(1, pin - now) end
    out.requested = s.friendRequestSentThisSession == true
    if type(last) == "table" then
        out.kind = Data.KIND[last.type] or "other"
        -- The game's own line for it: where, the raid's difficulty, the item crafted.
        local U = _G.RecentAlliesUtil
        local context = type(U) == "table" and type(last.contextData) == "table" and str(call(U.GenerateContextStringForInteraction, last)) or nil
        out.what = context or str(last.description) or Data.KIND_WORDS[out.kind] or L["Met you"]
        out.when = ago(last.timestamp)
    else
        out.kind, out.what = out.legacy and "legacy" or "other", out.legacy and L["Legacy friend"] or L["Met you"]
    end
    return out
end

function Data.AlliesReady()
    local A = allies()
    return A ~= nil and call(A.IsRecentAllyDataReady) == true
end

-- The client's order (pinned, online, most recent).
function Data.Allies()
    local out = {}
    local A = allies()
    local list = A and call(A.GetRecentAllies)
    if type(list) ~= "table" then return out end
    for _, a in ipairs(list) do
        local x = ally(a)
        if x then out[#out + 1] = x end
    end
    return out
end

function Data.Pin(a, on) local A = allies(); if A and a then call(A.SetRecentAllyPinned, a.guid, on == true) end end
function Data.AllyNote(a, note) local A = allies(); if A and a then call(A.SetRecentAllyNote, a.guid, note or "") end end

-- Whispers and invites by character name (shared with the group finder)

-- A realm as the game spells it in a unit's name (no spaces or hyphens), so a display name
-- ("Area 52") and a unit's ("Area52") compare.
local function realmKey(r)
    r = str(r)
    return r and (r:gsub("[%s%-]", "")) or nil
end

-- The player's own realm, which a unit's name leaves out when it's the same.
local function myRealm()
    return realmKey(call(GetNormalizedRealmName)) or realmKey(call(GetRealmName))
end

-- A name and its realm: "Name-Realm" says it itself, else the realm given (nil: not known).
local function nameAndRealm(name, realm)
    local short, inlined = name:match("^([^%-]+)%-(.+)$")
    return short or name, realmKey(inlined) or realmKey(realm)
end

-- Is this character already in the player's party or raid? The name and, when the realm is
-- known, the realm too: another player of the same name on another realm isn't them.
function Data.InGroup(name, realm)
    name = str(name)
    if not name then return false end
    local short
    short, realm = nameAndRealm(name, realm)
    local mine = myRealm()
    local function same(unit)
        local n, r = call(UnitName, unit)
        n, r = str(n), str(r)
        if n ~= short then return false end
        if not realm then return true end
        local theirs = realmKey(r) or mine
        return theirs == nil or theirs == realm
    end
    if call(IsInRaid) == true then
        for i = 1, num(call(GetNumGroupMembers)) or 0 do
            if same("raid" .. i) then return true end
        end
    elseif call(IsInGroup) == true then
        for i = 1, 4 do
            if same("party" .. i) then return true end
        end
    end
    return false
end

-- Is this character already a friend: the character of a Battle.net friend, or an old
-- character friend. A name with no realm given is one of the player's own realm.
function Data.IsFriendName(name, realm)
    name = str(name)
    if not name then return false end
    local short
    short, realm = nameAndRealm(name, realm)
    local mine = myRealm()
    realm = realm or mine
    short = string.lower(short)
    for _, f in ipairs(Data.Friends()) do
        if f.char and string.lower(f.char) == short then
            local theirs = realmKey(f.realmName)
            if not (theirs and realm) or theirs == realm then return true end
        end
    end
    -- The old character friends are all of the player's realm.
    if realm ~= nil and mine ~= nil and realm ~= mine then return false end
    local FL = type(C_FriendList) == "table" and C_FriendList or nil
    return FL ~= nil and type(call(FL.GetFriendInfo, short)) == "table"
end

-- A recent ally who's online and isn't in the group yet.
function Data.CanInviteAlly(a)
    return a ~= nil and a.online == true and not Data.InGroup(a.name, a.realm)
end

-- A recent ally who isn't a friend yet (a legacy friend already is one).
function Data.CanFriendAlly(a)
    return a ~= nil and a.legacy ~= true and not Data.IsFriendName(a.name, a.realm)
end

function Data.Whisper(name) DUI.Lfg.Data.Whisper(name) end
function Data.Invite(name) DUI.Lfg.Data.Invite(name) end
function Data.Ignore(name)
    if type(C_FriendList) == "table" and type(name) == "string" then call(C_FriendList.AddIgnore, name) end
end

-- The raid

function Data.InRaid() return call(IsInRaid) == true end
function Data.Leads() return call(UnitIsGroupLeader, "player") == true end
function Data.CanMove() return Data.Leads() or call(UnitIsGroupAssistant, "player") == true end

-- Roster entries: { index, unit, name, rank (2 leader, 1 assistant), group, level,
-- class, token, zone, online, dead, role ("TANK", "HEALER", "DAMAGER" or nil), ready
-- ("ready", "notready", "waiting" or nil), duty ("MAINTANK", "MAINASSIST" or nil: the
-- raid's main tank or main assist) }.
function Data.Roster()
    local out = {}
    if not Data.InRaid() then return out end
    local n = num(call(GetNumGroupMembers)) or 0
    for i = 1, math.min(n, Data.GROUPS * Data.GROUP_SIZE) do
        local name, rank, group, level, class, token, zone, online, dead, duty, _, role = call(GetRaidRosterInfo, i)
        -- Nothing documents these as plain (legacy call), so a secret value is treated as
        -- online, alive, no role, and never compared.
        name = str(name)
        online, dead, role, duty = plainBool(online), plainBool(dead), str(role), str(duty)
        if name then
            local unit = "raid" .. i
            out[#out + 1] = { index = i, unit = unit, name = name, rank = num(rank) or 0, group = num(group) or 1,
                level = num(level), class = str(class), token = str(token), zone = str(zone), online = online ~= false,
                dead = dead == true, role = (role == "TANK" or role == "HEALER" or role == "DAMAGER") and role or nil,
                duty = (duty == "MAINTANK" or duty == "MAINASSIST") and duty or nil,
                ready = str(call(GetReadyCheckStatus, unit)) }
        end
    end
    return out
end

-- Tank, healer and damage counts, as the game counts them.
function Data.Counts()
    local c = call(GetGroupMemberCountsForDisplay)
    if type(c) ~= "table" then return 0, 0, 0 end
    return num(c.TANK) or 0, num(c.HEALER) or 0, num(c.DAMAGER) or 0
end

-- Move a member to a group, or swap two (the game's drag, out of combat only; the page
-- is frozen in combat). False when it can't.
function Data.Move(member, group)
    if InCombatLockdown() or not (member and Data.CanMove()) or member.group == group then return false end
    call(SetRaidSubgroup, member.index, group)
    return true
end

function Data.Swap(a, b)
    if InCombatLockdown() or not (a and b and Data.CanMove()) or a.group == b.group then return false end
    call(SwapRaidSubgroup, a.index, b.index)
    return true
end

function Data.EveryoneAssists()
    local P = party()
    return P ~= nil and call(P.IsEveryoneAssistant) == true
end

function Data.SetEveryoneAssists(on)
    local P = party()
    if P and Data.Leads() then call(P.SetEveryoneIsAssistant, on == true) end
end

function Data.CanConvert()
    local P = party()
    return P ~= nil and call(P.AllowedToDoPartyConversion, true) == true
end

function Data.Convert()
    local P = party()
    if P and Data.CanConvert() then call(P.ConvertToRaid) end
end

-- The game's Raid Info list: every saved instance, then saved world bosses.
-- { index, name, difficulty, reset (seconds left), killed, bosses, locked, extended,
-- expired, canExtend, worldBoss }. An expired lock stays listed, grayed, as the game has
-- it: its lock can still be brought back where the client lets it.
function Data.Saved()
    local out = {}
    local n = num(call(GetNumSavedInstances)) or 0
    for i = 1, n do
        local name, _, reset, _, locked, extended, _, _, _, difficulty, bosses, killed, extendDisabled = call(GetSavedInstanceInfo, i)
        if str(name) then
            locked, extended = locked == true, extended == true
            out[#out + 1] = { index = i, name = name, difficulty = str(difficulty), reset = num(reset), bosses = num(bosses),
                killed = num(killed), locked = locked, extended = extended, expired = not (locked or extended),
                canExtend = extendDisabled ~= true }
        end
    end
    for i = 1, num(call(GetNumSavedWorldBosses)) or 0 do
        local name, _, reset = call(GetSavedWorldBossInfo, i)
        if str(name) then
            out[#out + 1] = { index = i, name = name, difficulty = _G.RAID_INFO_WORLD_BOSS or L["World boss"], reset = num(reset),
                locked = true, worldBoss = true }
        end
    end
    return out
end

-- Extending a lock is a feature the client may not have (C_RaidLocks says).
function Data.ExtendSupported()
    local R = type(C_RaidLocks) == "table" and C_RaidLocks or nil
    return R ~= nil and call(R.IsRaidLockExtendFeatureSupported) == true
end

-- The game's Extend button: keep, release, or bring back a lock, then ask again.
function Data.Extend(r)
    if not (r and not r.worldBoss and r.canExtend and Data.ExtendSupported()) then return end
    call(SetSavedInstanceExtend, r.index, not r.extended)
    call(RequestRaidInfo)
end

function Data.SavedLink(r)
    if r and not r.worldBoss then return str(call(GetSavedInstanceChatLink, r.index)) end
end

function Data.AskSaved() call(RequestRaidInfo) end
