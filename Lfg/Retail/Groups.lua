-- What the premade group search on retail knows: the groups found, in the game's order,
-- the state of each of your sign-ups, and what stops you from signing up. The rules are
-- the game's own (LFGList.lua). Nothing here draws.
--
-- In a boss fight every listing reads secret, so a group keeps what was last read about it.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local ns = DUI.Lfg
local L = DUI.L
local Retail = ns.Retail
local Data, Queue = Retail.Data, Retail.Queue
local ask, plain = ns.Data.Ask, ns.Data.Plain

local Groups = { rows = {}, known = {}, declines = {}, total = 0 }
Retail.Groups = Groups

local HOME = LE_PARTY_CATEGORY_HOME or 1
local MAX_OUT = MAX_LFG_LIST_APPLICATIONS or 5
Groups.MAX_OUT = MAX_OUT
Groups.WAIT = 6        -- s to hold back after the server refused a search
Groups.TIMEOUT = 15    -- s before a search without an answer counts as failed
Groups.FRESH = 10      -- s a page's groups stay good enough to come back to

local function global(name, ...)
    local fn = _G[name]
    if type(fn) == "function" then return fn(...) end
end
-- fn's answer when it is a plain yes.
local function yes(space, name, ...)
    local t = _G[space]
    local fn = type(t) == "table" and t[name]
    if type(fn) ~= "function" then return false end
    local ok, v = DUI.SafeReturn(fn, ...)
    return ok and plain(v) == true
end
Groups.Yes = yes

-- What can be searched ------------------------------------------------------------

-- The searches one rail page holds: { key, category, filters, side, name }. A split
-- category (raids) has a current and an older one, the PvP page every PvP category.
function Groups.Views(category)
    local F, out = Enum.LFGListFilter, {}
    local side = category == "pvp" and "PvP" or "PvE"
    local function add(c, filters, name)
        out[#out + 1] = { key = side .. ":" .. c.id .. ":" .. filters, category = c.id, filters = filters, side = side, name = name }
    end
    -- The game leaves out the half of a split category that has nothing in it.
    local function any(c, filters)
        local list = ask("GetAvailableActivities", c.id, nil, bit.bor(Groups.Base({ side = side }), filters))
        return type(list) ~= "table" or #list > 0
    end
    local list = Data.Categories(side)
    -- Custom belongs to both sides and comes last, wherever the server puts it.
    for i, c in ipairs(list) do if c.id == Data.CUSTOM then table.insert(list, table.remove(list, i)) break end end
    for _, c in ipairs(list) do
        if side == "PvP" or c.id == category then
            if c.split then
                local raids = c.id == Data.RAIDS
                if any(c, F.Recommended) then add(c, F.Recommended, raids and L["Current raids"] or string.format(L["%s: current"], c.name)) end
                if any(c, F.NotRecommended) then add(c, F.NotRecommended, raids and L["Older raids"] or string.format(L["%s: older"], c.name)) end
            -- Dungeons only ever list the recommended ones.
            else add(c, c.id == Data.DUNGEONS and F.Recommended or 0, c.name) end
        end
    end
    return out
end

-- The side of the finder a search or a listing belongs to.
function Groups.Base(view)
    local F = Enum.LFGListFilter
    local filter = F[view.side]
    if view.side == "PvE" and Data.Remix() then filter = bit.band(filter, F.Timerunning) end
    return filter
end

-- A search went out: Groups.Search's, or one the game sent by itself.
function Groups.Sent()
    Groups.searching, Groups.failed, Groups.asked = true, false, true
    Groups.sentAt, Groups.gotAt = GetTime(), nil
end
function Groups.Got()
    Groups.searching, Groups.failed = false, false
    Groups.gotAt, Groups.refusedAt = GetTime(), nil
end
-- refused: the server said no, instead of not answering.
function Groups.Fail(refused)
    Groups.searching, Groups.failed, Groups.asked, Groups.gotAt = false, true, true, nil
    if refused then Groups.refusedAt = GetTime() end
end

-- The seconds left before a search may go out again, 0 when it may. The server refuses
-- searches that come too fast, and asking again at once only gets refused again.
function Groups.Hold()
    return Groups.refusedAt and math.max(0, math.ceil(Groups.refusedAt + Groups.WAIT - GetTime())) or 0
end
function Groups.Late() return Groups.searching and GetTime() - (Groups.sentAt or 0) >= Groups.TIMEOUT end
function Groups.Fresh() return Groups.gotAt ~= nil and GetTime() - Groups.gotAt < Groups.FRESH end

-- Only from a click or a key: the client refuses it anywhere else.
function Groups.Search(view)
    if Groups.Hold() > 0 then return Groups.Fail() end
    local filter = view.category == Data.DUNGEONS and Retail.Filter.ForSearch() or nil
    Groups.guest = nil
    local ok = DUI.SafeCall(C_LFGList.Search, view.category, view.filters, Groups.Base(view), ask("GetLanguageSearchFilter"), nil, filter)
    if ok == false then Groups.Fail() else Groups.Sent() end
end

-- An empty page: another category's groups and words don't belong on it.
function Groups.Clear()
    ask("ClearSearchResults")
    ask("ClearSearchTextFields")
    Groups.rows, Groups.known, Groups.total = {}, {}, 0
    Groups.searching, Groups.failed, Groups.asked, Groups.gotAt = false, false, false, nil
end

-- One group -------------------------------------------------------------------------

local activities = {}
function Groups.Activity(id, war)
    if type(id) ~= "number" then return nil end
    local key = war and -id or id
    if activities[key] == nil then
        local info = ask("GetActivityInfoTable", id, nil, war == true)
        if type(info) ~= "table" then return nil end
        activities[key] = info
    end
    return activities[key]
end
function Groups.Forget() activities = {} end

local FIELDS = { "activityIDs", "leaderName", "voiceMode", "censored", "requiredItemLevel", "requiredHonorLevel", "hasSelf", "numMembers",
    "numBNetFriends", "numCharFriends", "numGuildMates", "isDelisted", "autoAccept", "isWarMode", "age", "questID",
    "leaderOverallDungeonScore", "leaderDungeonScoreInfo", "leaderBestDungeonScoreInfo", "leaderPvpRatingInfo", "requiredDungeonScore",
    "requiredPvpRating", "generalPlaystyle", "crossFactionListing", "leaderFactionGroup", "newPlayerFriendly", "partyGUID" }

local function counted(c, was)
    if type(c) ~= "table" then return was or {} end
    local out = {}
    for k, v in pairs(c) do
        if type(v) == "table" and not DUI.IsSecret(v) then
            out[k] = {}
            for k2, v2 in pairs(v) do
                if type(v2) == "table" and not DUI.IsSecret(v2) then
                    out[k][k2] = {}
                    for k3, v3 in pairs(v2) do out[k][k2][k3] = plain(v3) end
                else out[k][k2] = plain(v2) end
            end
        else out[k] = plain(v) end
    end
    if out.TANK == nil and was then return was end
    return out
end

-- The leader's class: the row shows the name in it. Only a member list says it.
local function leaderOf(id, n)
    for i = 1, n or 0 do
        local m = ask("GetSearchResultPlayerInfo", id, i)
        if type(m) == "table" and plain(m.isLeader) == true then return plain(m.classFilename) end
    end
end

-- A group as the page draws it, or nil when the client doesn't know it. title and note
-- can be secret: they only ever go to SetText.
function Groups.Read(id)
    local was = Groups.known[id]
    if ask("HasSearchResultInfo", id) == false then return was end
    local r = ask("GetSearchResultInfo", id)
    if type(r) ~= "table" or DUI.IsSecret(r) then return was end
    local g = { id = id, title = r.name, note = r.comment, voice = r.voiceChat, read = GetTime() }
    for _, key in ipairs(FIELDS) do
        g[key] = plain(r[key])
        if g[key] == nil and was and DUI.IsSecret(r[key]) then g[key] = was[key] end
    end
    if was and DUI.IsSecret(r.age) then g.read = was.read end
    g.act = type(g.activityIDs) == "table" and plain(g.activityIDs[1]) or nil
    g.info = Groups.Activity(g.act, g.isWarMode)
    g.counts = counted(ask("GetSearchResultMemberCounts", id), was and was.counts)
    g.leaderClass = was and was.numMembers == g.numMembers and was.leaderClass or leaderOf(id, g.numMembers)
    Groups.known[id] = g
    return g
end

-- Its name in the rows: "The Venomous Abyss (Heroic)".
function Groups.Place(g)
    local name = g.act and plain(ask("GetActivityFullName", g.act, nil, g.isWarMode == true))
    return name or g.info and g.info.fullName or ""
end

function Groups.Friends(g)
    return (g.numBNetFriends or 0) + (g.numCharFriends or 0), g.numGuildMates or 0
end

-- "TANK", "HEALER" or "DAMAGER": what your current spec plays.
function Groups.MyRole()
    local spec = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization and C_SpecializationInfo.GetSpecialization()
    local role = spec and plain(global("GetSpecializationRoleEnum", spec))
    local R = Enum.LFGRole
    if role == nil or not R then return nil end
    return role == R.Tank and "TANK" or role == R.Healer and "HEALER" or role == R.Damage and "DAMAGER" or nil
end

-- Your sign-up --------------------------------------------------------------------------

local DECLINED = { declined = true, declined_full = true, declined_delisted = true }
local OVER = { cancelled = true, failed = true, declined = true, declined_full = true, declined_delisted = true, timedout = true, invitedeclined = true }

local WORDS = {
    invited = function() return LFG_LIST_APP_INVITED or L["Invited"], "GOOD" end,
    inviteaccepted = function() return LFG_LIST_APP_INVITE_ACCEPTED or L["Invite accepted"], "GOOD" end,
    invitedeclined = function() return LFG_LIST_APP_INVITE_DECLINED or L["Invite declined"], "BAD" end,
    declined = function() return LFG_LIST_APP_DECLINED or L["Declined"], "BAD" end,
    declined_full = function() return LFG_LIST_APP_FULL or L["Group is full"], "BAD" end,
    timedout = function() return LFG_LIST_APP_TIMED_OUT or L["Timed out"], "BAD" end,
    cancelled = function() return LFG_LIST_APP_CANCELLED or L["Canceled"], "BAD" end,
}
WORDS.failed, WORDS.declined_delisted = WORDS.cancelled, WORDS.declined

-- Where your sign-up to a group stands: { app, on (you have one), over (it ended),
-- declined, text, ink, ends (its clock runs out), cancel (it can be taken back), role }.
function Groups.State(g)
    local _, app, pending, left, role = ask("GetApplicationInfo", g.id)
    app, pending, left = plain(app) or "none", plain(pending) or nil, plain(left)
    -- Turned down once, a party stays marked under a listing it makes anew.
    if not DECLINED[app] and g.partyGUID and Groups.declines[g.partyGUID] then app = Groups.declines[g.partyGUID] end
    local s = { app = app, on = app ~= "none" or pending ~= nil, over = OVER[app] or OVER[pending] or false, declined = DECLINED[app] == true,
        role = plain(role) }
    if pending == "applied" then
        if ask("GetRoleCheckInfo") then s.text, s.ink = LFG_LIST_ROLE_CHECK or L["Role check"], "WARN"
        else s.text, s.ink = L["Signing up"], "LABEL" end
    elseif pending == "cancelled" then s.text, s.ink = WORDS.cancelled()
    elseif WORDS[app] then s.text, s.ink = WORDS[app]()
    elseif s.on then
        s.text, s.ink, s.cancel = L["Applied"], "GOOD", true
        s.ends = type(left) == "number" and GetTime() + left or nil
    end
    return s
end

function Groups.CanPick(g)
    if not g or g.isDelisted then return false end
    return not Groups.State(g).on
end

-- How many sign-ups wait for an answer.
function Groups.Out() return plain((select(2, ask("GetNumApplications")))) or 0 end

-- The sign-ups waiting in the categories of one rail page.
function Groups.OutIn(category)
    local n = 0
    for _, id in ipairs(ask("GetApplications") or {}) do
        local g = Groups.known[id] or Groups.Read(id)
        local s = g and Groups.State(g)
        if s and s.on and not s.over and g.info then
            local pvp = bit.band(g.info.filters or 0, Enum.LFGListFilter.PvP) ~= 0
            if category == "pvp" and pvp or not pvp and g.info.categoryID == category then n = n + 1 end
        end
    end
    return n
end

-- A group's words into fs. Once a fight's hidden ones were in it, fs is made anew for
-- readable ones and has to be placed again: true says so.
function Groups.Say(fs, text)
    local fresh = not DUI.IsSecret(text) and DUI.Style.ClearSecret(fs)
    fs:SetText(text)
    return fresh
end

-- An answer to a sign-up. Returns true when only its row changes; anything else sorts
-- the list again.
function Groups.Answered(id, new)
    if not DECLINED[new] then return false end
    local g = Groups.Read(id)
    if g and g.partyGUID then Groups.declines[g.partyGUID] = new end
    return true
end

-- The list ----------------------------------------------------------------------------------

-- The game's order: the ones that turned you down last, a free place for your spec
-- first, then friends, guild members, your war mode, and the oldest.
local function sort(list)
    local role = Groups.MyRole()
    local war = yes("C_PvP", "IsWarModeDesired")
    local keys = {}
    for _, g in ipairs(list) do
        keys[g] = { Groups.State(g).declined and 0 or 1, role and (g.counts[role .. "_REMAINING"] or 0) > 0 and 1 or 0,
            g.numBNetFriends or 0, g.numCharFriends or 0, g.numGuildMates or 0, (g.isWarMode == true) == war and 1 or 0, -g.id }
    end
    table.sort(list, function(a, b)
        local x, y = keys[a], keys[b]
        for i = 1, #x do if x[i] ~= y[i] then return x[i] > y[i] end end
        return false
    end)
end

-- Reads the whole list again. A sign-up the search didn't find still belongs on it. The
-- order only changes for what the game sorts for (Groups.resort): anything else would
-- move rows under the mouse.
function Groups.Refresh()
    local at, n = {}, #Groups.rows
    if not Groups.resort then for i, g in ipairs(Groups.rows) do at[g.id] = i end end
    Groups.resort = nil
    local total, ids = ask("GetFilteredSearchResults")
    local out, seen = {}, {}
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local g = Groups.Read(id)
        if g and not seen[id] then seen[id] = true; out[#out + 1] = g end
    end
    sort(out)
    -- The group you came for from Quick Join, until you search.
    local guest = Groups.guest and not seen[Groups.guest] and Groups.Read(Groups.guest)
    if guest then seen[guest.id] = true; table.insert(out, 1, guest) end
    for _, id in ipairs(ask("GetApplications") or {}) do
        local g = not seen[id] and Groups.Read(id)
        if g then seen[id] = true; out[#out + 1] = g end
    end
    for i, g in ipairs(out) do at[g.id] = at[g.id] or n + i end
    table.sort(out, function(a, b) return at[a.id] < at[b.id] end)
    for id in pairs(Groups.known) do if not seen[id] then Groups.known[id] = nil end end
    Groups.rows, Groups.total = out, plain(total) or #out
end

-- What stops you ---------------------------------------------------------------------------------

local function gameWords(key, fallback) return _G[key] or fallback or L["You can't do that right now."] end

function Groups.Leads() return global("IsInGroup", HOME) ~= true or global("UnitIsGroupLeader", "player", HOME) == true end

-- Another queue or listing in the way (LFGListUtil_GetActiveQueueMessage). applying:
-- signing up, else starting a group.
function Groups.Busy(applying)
    if not applying and Groups.Out() > 0 then return gameWords("CANNOT_DO_THIS_WITH_LFGLIST_APP") end
    if applying and Data.Listed() then return gameWords("CANNOT_DO_THIS_WHILE_LFGLIST_LISTED") end
    for category = 1, NUM_LE_LFG_CATEGORYS or 7 do
        local mode = Queue.Mode(category)
        if mode == "lfgparty" then return gameWords("CANNOT_DO_THIS_IN_LFG_PARTY") end
        if mode == "rolecheck" or mode and not applying then return gameWords("CANNOT_DO_THIS_IN_PVE_QUEUE") end
    end
    local checking, _, _, _, _, battle = global("GetLFGRoleUpdate")
    if checking then return gameWords(battle and "CANNOT_DO_THIS_WHILE_PVP_QUEUING" or "CANNOT_DO_THIS_WHILE_PVE_QUEUING") end
    for i = 1, global("GetMaxBattlefieldID") or 0 do
        local status, _, _, _, _, _, _, _, _, _, _, solo = global("GetBattlefieldStatus", i)
        if status and status ~= "none" and (not solo or status == "active") then return gameWords("CANNOT_DO_THIS_IN_BATTLEGROUND") end
    end
end

-- Why you can't sign up to any group now, in the game's order, or nil.
function Groups.Blocked()
    local busy = Groups.Busy(true)
    if busy then return busy end
    if not Groups.Leads() then return gameWords("LFG_LIST_APP_UNEMPOWERED") end
    if global("IsInGroup", HOME) and ask("IsCurrentlyApplying") then return gameWords("LFG_LIST_APP_CURRENTLY_APPLYING") end
    if Groups.Out() >= MAX_OUT then return string.format(gameWords("LFG_LIST_HIT_MAX_APPLICATIONS", L["You can have %d sign-ups out."]), MAX_OUT) end
    if (global("GetNumGroupMembers", HOME) or 0) > (MAX_PARTY_MEMBERS or 4) + 1 then return gameWords("LFG_LIST_MAX_MEMBERS") end
    local tank, healer, damage = ask("GetAvailableRoles")
    if not (tank or healer or damage) then return gameWords("LFG_LIST_MUST_CHOOSE_SPEC") end
    if global("GroupHasOfflineMember", HOME) then return gameWords("LFG_LIST_OFFLINE_MEMBER") end
end

-- Why you can't sign up to g (nil: nothing picked), or nil.
function Groups.Why(g)
    local why = Groups.Blocked()
    if why then return why end
    local tank, healer, damage = ask("GetAvailableRoles")
    if not g then return gameWords("LFG_LIST_SELECT_A_SEARCH_RESULT", L["Pick a group."]) end
    if g.isDelisted then return gameWords("LFG_LIST_ENTRY_DELISTED", L["This group is no longer listed."]) end
    local saved = { global("GetLFGRoles") }
    if not (tank and saved[2] or healer and saved[3] or damage and saved[4]) then return gameWords("LFG_LIST_MUST_SELECT_ROLE", L["Pick a role."]) end
end

-- An account the game silenced can't look for groups either.
function Groups.WhyFind()
    if global("IsRestrictedAccount") == true and not Data.Listed() then return gameWords("ERR_RESTRICTED_ACCOUNT_LFG_LIST_TRIAL", L["Not on a trial account."]) end
    if yes("C_SocialRestrictions", "IsSilenced") then return gameWords("ERR_ACCOUNT_SILENCED") end
    if yes("C_SocialRestrictions", "IsSquelched") then return gameWords("ERR_USER_SQUELCHED") end
end

-- What a page says while the server has nothing to list, or hasn't said yet what there is.
function Groups.Nothing()
    if ask("HasActivityList") == false then return LFG_LIST_LOADING or L["Loading..."] end
    return gameWords("NO_LFG_LIST_AVAILABLE", L["There is nothing to list here now."])
end

-- Why you can't start a group of your own, or nil.
function Groups.WhyStart()
    if not Groups.Leads() then return gameWords("LFG_LIST_NOT_LEADER") end
    local busy = Groups.Busy(false)
    if busy then return busy end
    local quiet = Groups.WhyFind()
    if quiet then return quiet end
    if Data.Listed() then return gameWords("CANNOT_DO_THIS_WHILE_LFGLIST_LISTED") end
end

-- You left a key early, and this group wants one: it sees a mark on you.
function Groups.Flagged(g)
    if not (g and yes("C_InstanceLeaver", "IsPlayerLeaver")) then return false end
    for _, id in ipairs(g.activityIDs or {}) do
        local info = Groups.Activity(plain(id))
        if info and info.isMythicPlusActivity then return true end
    end
    return false
end

-- From a click only. The note in the game's own box goes with it.
function Groups.SignUp(g)
    local tank, healer, damage = ask("GetAvailableRoles")
    local _, t, h, d = global("GetLFGRoles")
    DUI.SafeCall(C_LFGList.ApplyToGroup, g.id, tank and t or false, healer and h or false, damage and d or false)
end
function Groups.Cancel(g) DUI.SafeCall(C_LFGList.CancelApplication, g.id) end
