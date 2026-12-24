-- Who comes first in the group finder's lists: your own listing, friends, guild members,
-- then the rest; groups newest first, solo players by the "Sort solo players by" setting.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg
local L = DUI.L

local Order = {}
ns.Order = Order

local secret = DUI.IsSecret

-- Only plain arguments are ever passed, so an error here is a real one and is reported.
local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = DUI.SafeReturn(fn, ...)
    if ok then return a end
end

local function plainString(v)
    if secret(v) or type(v) ~= "string" or v == "" then return nil end
    return v
end

local function plainNumber(v)
    if secret(v) or type(v) ~= "number" or v ~= v then return nil end
    return v
end

-- A realm as the game spells it in a unit's name, so "Area 52" and "Area52" match.
local function realmKey(r)
    r = plainString(r)
    return r and (r:gsub("[%s%-]", "")):lower() or nil
end

-- Friends and guild members

-- name -> "guild" | "friend" | false. Kept until the friend list or the guild roster
-- changes, so one list asks about each leader once.
local known = {}
-- Characters of Battle.net friends in this game, "name" or "name-realm" lowercased.
-- Read once per cache, as a scan of every friend for every row would be slow.
local bnet

function Order.Forget()
    known = {}
    bnet = nil
end

-- Only the finder's own lists ask, so there's nothing to keep fresh on retail.
if not DUI.IS_RETAIL then
    for _, e in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_INFO_CHANGED",
        "BN_CONNECTED", "BN_DISCONNECTED", "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE" }) do
        DUI.RegisterEvent(e, Order.Forget)
    end
end

local function addChar(set, f)
    local char = f and f.inGame and plainString(f.char)
    if not char then return end
    char = char:lower()
    local realm = realmKey(f.realmName)
    set[realm and (char .. "-" .. realm) or char] = true
end

-- The Social window already reads Battle.net friends (their focused and other game
-- accounts); the group finder reuses it rather than a second copy.
local function bnetChars()
    if bnet then return bnet end
    bnet = {}
    local S = DUI.Social and DUI.Social.Data
    local list = S and type(S.Friends) == "function" and S.Friends() or {}
    for _, f in ipairs(list) do
        addChar(bnet, f)
        for _, o in ipairs(f.others or {}) do addChar(bnet, o) end
    end
    return bnet
end

local function isBnetFriend(name)
    local set = bnetChars()
    if not next(set) then return false end
    local short, realm = name:match("^([^%-]+)%-(.+)$")
    short = (short or name):lower()
    realm = realmKey(realm) or realmKey(call(GetNormalizedRealmName))
    if realm and set[short .. "-" .. realm] then return true end
    -- A friend whose realm the client hasn't told yet.
    return set[short] == true
end

local function isLegacyFriend(name)
    local FL = type(C_FriendList) == "table" and C_FriendList or nil
    if not FL then return false end
    if type(FL.IsLegacyFriendSystemEnabled) == "function" and call(FL.IsLegacyFriendSystemEnabled) ~= true then
        return false
    end
    return type(call(FL.GetFriendInfo, name)) == "table"
end

local function isGuildMember(name)
    if call(IsInGuild) ~= true then return false end
    local G = type(C_GuildInfo) == "table" and C_GuildInfo or nil
    return G ~= nil and call(G.MemberExistsByName, name) == true
end

-- "guild", "friend" or nil. Guild wins when someone is both. Only a plain name is
-- ever asked about: the friend and guild calls refuse a secret one.
function Order.Kind(name)
    name = plainString(name)
    if not name then return nil end
    if ns.Setting and ns.Setting("marks") == false then return nil end
    local k = known[name]
    if k == nil then
        if isGuildMember(name) then k = "guild"
        elseif isLegacyFriend(name) or isBnetFriend(name) then k = "friend"
        else k = false end
        known[name] = k
    end
    return k or nil
end

-- The same by a character's guid, for a whisper, which carries one (a listing carries
-- only names). The calls the game's own social code asks (SocialQueue.lua:
-- IsGuildMember, C_FriendList.IsFriend while the friend system is on) and a Battle.net
-- account playing this game (Camelot FriendsFrame.lua's test). Each refuses a secret
-- guid, so only a plain one is asked about.
local function inThisGame(info)
    if type(info) ~= "table" then return false end
    local wow = _G.BNET_CLIENT_WOW or (DUI.Social and DUI.Social.Data and DUI.Social.Data.CLIENT_WOW) or "WoW"
    return info.clientProgram == wow and info.wowProjectID == WOW_PROJECT_ID
end

function Order.KindOfGuid(guid)
    guid = plainString(guid)
    if not guid then return nil end
    if ns.Setting and ns.Setting("marks") == false then return nil end
    local k = known[guid]
    if k == nil then
        local FL = type(C_FriendList) == "table" and C_FriendList or nil
        local BN = type(C_BattleNet) == "table" and C_BattleNet or nil
        if call(IsInGuild) == true and call(_G.IsGuildMember, guid) == true then k = "guild"
        elseif FL and call(FL.IsLegacyFriendSystemEnabled) == true and call(FL.IsFriend, guid) == true then k = "friend"
        elseif BN and inThisGame(call(BN.GetGameAccountInfoByGUID, guid)) then k = "friend"
        else k = false end
        known[guid] = k
    end
    return k or nil
end

-- Asks the server for the guild roster when the finder opens: the client may have
-- none until a guild window has shown, and then no guild member would be marked.
-- The answer comes back as GUILD_ROSTER_UPDATE, which clears the cache.
Order.WAKE_REST = 10   -- seconds; the server answers no sooner anyway
local wokeAt

function Order.Wake()
    if ns.Setting and ns.Setting("marks") == false then return end
    if call(IsInGuild) ~= true then return end
    local G = type(C_GuildInfo) == "table" and C_GuildInfo or nil
    if not (G and type(G.GuildRoster) == "function") then return end
    local now = type(GetTime) == "function" and GetTime() or 0
    if wokeAt and now - wokeAt < Order.WAKE_REST then return end
    wokeAt = now
    call(G.GuildRoster)
end

function Order.Word(kind)
    if kind == "friend" then return plainString(_G.FRIEND) or L["Friend"] end
    if kind == "guild" then return plainString(_G.GUILD) or L["Guild"] end
    return nil
end

-- Buckets, top of the list first.
Order.MINE, Order.FRIEND, Order.GUILD, Order.REST = 1, 2, 3, 4

function Order.Rank(r)
    if r.mine then return Order.MINE end
    local kind = Order.Kind(r.leader and r.leader.name)
    if kind == "friend" then return Order.FRIEND end
    if kind == "guild" then return Order.GUILD end
    return Order.REST
end

-- Solo player order

Order.SOLO_SORTS = { "newest", "oldest", "levelHigh", "levelLow", "class", "role" }

local SORT_WORDS = {
    newest = function() return L["Newest first"] end,
    oldest = function() return L["Oldest first"] end,
    levelHigh = function() return L["Highest level first"] end,
    levelLow = function() return L["Lowest level first"] end,
    class = function() return plainString(_G.CLASS) or L["Class"] end,
    role = function() return plainString(_G.ROLE) or L["Role"] end,
}

function Order.SortWord(key)
    local f = SORT_WORDS[key]
    return f and f() or nil
end

function Order.SoloSort()
    local v = ns.Setting and ns.Setting("soloSort")
    return SORT_WORDS[v] and v or "newest"
end

local function className(token)
    token = plainString(token)
    if not token then return nil end
    local names = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE or {}
    return plainString(names[token]) or token
end

local function roleRank(roles)
    if type(roles) ~= "table" then return nil end
    if roles.tank == true then return 1 end
    if roles.healer == true then return 2 end
    if roles.dps == true then return 3 end
    return nil
end

-- What a listing is ordered by, after its bucket, as a list of values compared in turn.
-- nil sorts after any value, so a missing age or level goes last instead of erroring.
local function keys(r, solo, mode)
    local lead = r.leader or {}
    local age = plainNumber(r.age)
    -- Counted by hand: a nil value leaves a hole that # can't be trusted across.
    local out, n = {}, 0
    local function add(v) n = n + 1; out[n] = v end
    add(Order.Rank(r))
    if solo then
        local level = plainNumber(lead.level)
        if mode == "oldest" then add(age and -age)
        elseif mode == "levelHigh" then add(level and -level)
        elseif mode == "levelLow" then add(level)
        elseif mode == "class" then
            local c, who = className(lead.class), plainString(lead.name)
            add(c and c:lower())
            add(who and who:lower())
        elseif mode == "role" then add(roleRank(r.roles)) end
    end
    add(age)
    -- The id ends every tie: a number, or "mine" for a listing read from your own.
    local id = r.id
    add(type(id) == "number" and plainNumber(id) or nil)
    add(id ~= nil and not secret(id) and tostring(id) or nil)
    out.n = n
    return out
end

local function before(ka, kb)
    for i = 1, math.max(ka.n, kb.n) do
        local a, b = ka[i], kb[i]
        if a ~= b then
            if a == nil then return false end
            if b == nil then return true end
            if type(a) ~= type(b) then return type(a) == "number" end
            return a < b
        end
    end
    return false
end

-- Sorts the listings in place and returns them. solo: a list of players listed alone.
function Order.Sort(list, solo)
    if type(list) ~= "table" then return list end
    local mode = solo and Order.SoloSort() or nil
    local of = {}
    for i, r in ipairs(list) do
        local k = keys(r, solo, mode)
        -- Two listings with the same keys keep the order they came in.
        k.n = k.n + 1
        k[k.n] = i
        of[r] = k
    end
    table.sort(list, function(a, b) return before(of[a], of[b]) end)
    return list
end
