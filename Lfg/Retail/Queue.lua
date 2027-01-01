-- The game's queue for dungeons, raids and scenarios as the group finder on retail reads it: what there is to
-- queue for, what is locked and why, the rewards, the roles, and joining and leaving.
-- The game's own lists (LFGLockList, LFGEnabledList and the rest) belong to its hidden
-- pages, so everything here asks the client for a copy of its own.

local _, DUI = ...
if not DUI.IS_RETAIL then return end
local L = DUI.L
local Style = DUI.Style
local Retail = DUI.Lfg.Retail
local Data = Retail.Data

local Queue = { ROLES = { "TANK", "HEALER", "DAMAGER" } }
Retail.Queue = Queue

local function ask(space, name, ...)
    local t = _G[space]
    local fn = type(t) == "table" and t[name]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = DUI.SafeReturn(fn, ...)
    if ok then return a, b, c end
end

local function global(name, ...)
    local fn = _G[name]
    if type(fn) == "function" then return fn(...) end
end

local function words(text) return type(text) == "string" and text ~= "" and text or nil end

-- The three queues. Raid Finder is one per wing: there every question also names the wing.
function Queue.Category() return _G.LE_LFG_CATEGORY_LFD or 1 end
function Queue.Raid() return _G.LE_LFG_CATEGORY_RF or 3 end
function Queue.Scenario() return _G.LE_LFG_CATEGORY_SCENARIO or 4 end

-- What the queue is doing: "queued", "rolecheck", "proposal", "suspended", "listed", or
-- nil. In a dungeon with a group from the finder it is something else again.
local IN = { queued = true, rolecheck = true, proposal = true, suspended = true, listed = true }
local LEAVE = { queued = true, rolecheck = true, proposal = true, suspended = true }
function Queue.Mode(category, id)
    local mode = global("GetLFGMode", category or Queue.Category(), id)
    return IN[mode] and mode or nil
end

-- One dungeon ---------------------------------------------------------------

local kept = {}
function Queue.Info(id)
    local d = kept[id]
    if d then return d end
    local name, kind, sub, minLevel, maxLevel, rec, minRec, maxRec, expansion, group, texture, difficulty, _, text, holiday, _, need, timewalk, raid, _, scaling, map =
        global("GetLFGDungeonInfo", id)
    if not name then return nil end
    d = { id = id, name = name, random = kind == (_G.TYPEID_RANDOM_DUNGEON or 6), sub = sub, min = minLevel or 0, max = maxLevel or 0,
        rec = rec or 0, scaling = scaling == true, minRec = minRec or 0, maxRec = maxRec or 0, expansion = expansion or 0, group = group or 0, texture = texture, difficulty = difficulty,
        text = words(text), holiday = holiday == true, need = need, timewalk = timewalk == true,
        raid = words(raid), map = map }
    kept[id] = d
    return d
end
-- The recommended levels follow yours, and the server fills in names late.
function Queue.Forget() wipe(kept) end

function Queue.Level(d)
    if d.min == d.max or d.max == 0 then return string.format(LFD_LEVEL_FORMAT_SINGLE or L["Level %d"], d.min) end
    return string.format(LFD_LEVEL_FORMAT_RANGE or L["Level %d - %d"], d.min, d.max)
end

-- The same, in the game's color for how hard it is. At your level, or scaled to it, it
-- needs none. inside: one of a random's, where Timewalking counts as your level.
function Queue.Hard(d, inside)
    local text, level = Queue.Level(d), d.rec
    if inside and d.timewalk then level = UnitLevel("player") end
    if d.scaling and not inside then return text end
    local c = global("GetQuestDifficultyColor", level)
    if type(c) ~= "table" or type(c.r) ~= "number" or c == (QuestDifficultyColors or {}).difficult then return text end
    return DUI.Win.Parts.Hex({ c.r, c.g, c.b }) .. text .. "|r"
end

-- "Midnight · Heroic"
function Queue.Kind(d)
    local parts = {}
    parts[1] = words(_G["EXPANSION_NAME" .. d.expansion])
    if d.difficulty and d.difficulty > 0 then parts[#parts + 1] = words((global("GetDifficultyInfo", d.difficulty))) end
    return table.concat(parts, "  ·  ")
end

-- A random dungeon has no picture of its own: it borrows one from a dungeon in it.
function Queue.Picture(id)
    local d = Queue.Info(id)
    if d and d.texture and d.texture ~= 0 then return d.texture end
    for _, held in ipairs(Queue.Inside(id)) do
        local h = Queue.Info(held)
        if h and h.texture and h.texture ~= 0 then return h.texture end
    end
    return nil
end

function Queue.Inside(id)
    local out = {}
    for i = 1, global("GetNumDungeonForRandomSlot", id) or 0 do out[#out + 1] = GetDungeonForRandomSlot(id, i) end
    return out
end

function Queue.Bosses(id)
    local n, dead = global("GetLFGDungeonNumEncounters", id)
    local out = { dead = dead or 0 }
    for i = 1, n or 0 do
        local name, _, killed = GetLFGDungeonEncounterInfo(id, i)
        out[i] = { name = name, dead = killed == true }
    end
    return out
end

-- Locks -----------------------------------------------------------------------

-- A few words for a row, by the client's reason; the whole sentence is in the hover.
local SHORT = {
    [1] = L["Expansion needed"], [2] = L["Level too low"], [3] = L["Level too high"], [4] = L["Item level too low"],
    [5] = L["Item level too high"], [6] = L["Already done"], [9] = L["Not explored yet"], [11] = L["No role for it"],
}
local NEEDS = { [1] = L["Level too low"], [2] = L["Level too high"], [22] = L["Quest needed"], [25] = L["Item needed"], [34] = L["Achievement needed"] }

local function condition(reason) return Enum.LFGSlotInvalidReason ~= nil and reason == Enum.LFGSlotInvalidReason.PlayerConditionFailed end

-- A reason as the game says it: its own words first, else by code. Reasons that hold
-- for everyone (not open yet) leave the name out.
local TOO_SOON = { [29] = true, [30] = true, [31] = true }
local function sentence(who, name, reason, sub1, sub2, text)
    if words(text) then return text end
    if condition(reason) and TOO_SOON[sub1] then return INSTANCE_UNAVAILABLE_OTHER_TOO_SOON, true end
    local code
    if condition(reason) then code = (LFG_INSTANCE_CONDITION_FAILED_CODES or {})[sub1]
    else code = (LFG_INSTANCE_INVALID_CODES or {})[reason] end
    local form = _G["INSTANCE_UNAVAILABLE_" .. who .. "_" .. (code or "OTHER")] or _G["INSTANCE_UNAVAILABLE_" .. who .. "_OTHER"]
    if not form then return L["Locked@@not available"] end
    local ok, said = DUI.SafeReturn(string.format, form, name or "", sub1 or 0, sub2 or 0)
    return ok and said or form
end

-- Everyone who can't go: the sentences, a few words for the row, and the item level you
-- need when that is what's missing.
function Queue.Why(id)
    local lines, short, soon, gear = {}, nil, false, nil
    for i = 1, global("GetLFDLockPlayerCount") or 0 do
        local name, reason, sub1, sub2, _, text = GetLFDLockInfo(id, i)
        if reason and reason ~= 0 then
            local d = Queue.Info(id)
            local said, all = sentence(i == 1 and "SELF" or "OTHER", i == 1 and (d and d.name) or name, reason, sub1, sub2, text)
            if not (all and soon) then lines[#lines + 1] = said end
            soon = soon or all == true
            if not short then
                if i == 1 and reason == 4 and type(sub1) == "number" and sub1 > 0 then gear = sub1 end
                if all then short = L["Not open yet"]
                elseif i > 1 then short = L["Someone in your party can't go"]
                else short = condition(reason) and NEEDS[sub1] or SHORT[reason] or L["Locked@@not available"] end
            end
        end
    end
    return lines, short or L["Locked@@not available"], gear
end

-- Every lock at once, once per redraw: { [id] = { reason, hide } }.
function Queue.Locks()
    local out = {}
    for _, s in ipairs(ask("C_LFGInfo", "GetLFDLockStates") or {}) do out[s.lfgID] = { reason = s.reason, hide = s.hideEntry == true } end
    return out
end

-- The lists --------------------------------------------------------------------

local function scenarios(category) return category == Queue.Scenario() end
local function order(category) return global(scenarios(category) and "GetScenariosChoiceOrder" or "GetLFDChoiceOrder") or {} end

-- The random dungeons, or scenarios: { id, info, locked }.
function Queue.Randoms(category)
    local out = {}
    local count, get = "GetNumRandomDungeons", "GetLFGRandomDungeonInfo"
    if scenarios(category) then count, get = "GetNumRandomScenarios", "GetRandomScenarioInfo" end
    for i = 1, global(count) or 0 do
        local id = global(get, i)
        local d = id and Queue.Info(id)
        if d then
            local all, mine, hide = IsLFGDungeonJoinable(id)
            if mine or not hide and not scenarios(category) then out[#out + 1] = { id = id, info = d, locked = not all } end
        end
    end
    return out
end

function Queue.Follower(id) return ask("C_LFGInfo", "IsLFGFollowerDungeon", id) == true end
function Queue.HasFollowers() return ask("GameRulesUtil", "ShouldShowFollowerDungeonOptionInLFG") == true end

-- A locked dungeon is listed when its lock is something you could change.
local WRONG_FACTION = 10
local function listed(d, lock)
    if not lock then return true end
    if lock.hide or lock.reason == WRONG_FACTION or d.group == 0 then return false end
    if d.expansion > (_G.EXPANSION_LEVEL or global("GetExpansionLevel") or 0) then return false end
    local level = UnitLevel("player")
    if level < d.minRec or level > d.maxRec then return false end
    local _, mine, hide = IsLFGDungeonJoinable(d.id)
    return mine or not hide
end

-- What is ticked and which groups are folded away. The client saves both for the next
-- login, but its answer can still be the login's after a change (the game's own page asks
-- once and keeps a list of its own), so what you changed since is kept here on top.
local ticks, folds = {}, {}
local function with(changes, name)
    local out = {}
    for id, on in pairs(global(name, {}) or {}) do out[id] = on == true end
    for id, on in pairs(changes) do out[id] = on end
    return out
end
function Queue.Ticked() return with(ticks, "GetLFDChoiceEnabledState") end
function Queue.SetTicked(id, on)
    ticks[id] = on == true
    SetLFGDungeonEnabled(id, on == true)
end
function Queue.Folded() return with(folds, "GetLFDChoiceCollapseState") end
function Queue.Fold(id, on)
    folds[id] = on == true
    SetLFGHeaderCollapsed(id, on == true)
end

-- The dungeons to tick, in the game's groups. While queued the ticks are the queue's.
function Queue.Groups(follower, category)
    local locks = Queue.Locks()
    local ticked = Queue.Ticks(category) or Queue.Ticked()
    local closed = Queue.Folded()
    local out, group = {}, nil
    for _, id in ipairs(order(category)) do
        local d = Queue.Info(id)
        if id < 0 then
            group = { id = id, name = d and d.name or "", heroic = d ~= nil and d.sub == (_G.LFG_SUBTYPEID_HEROIC or 2), closed = closed[id] == true, on = 0, open = 0 }
            out[#out + 1] = group
        elseif d and Queue.Follower(id) == follower and listed(d, locks[id]) then
            if not group then group = { id = 0, name = scenarios(category) and L["Scenarios"] or L["Dungeons"], on = 0, open = 0 }; out[#out + 1] = group end
            local e = { id = id, info = d, locked = locks[id] ~= nil, on = ticked[id] == true and locks[id] == nil }
            group[#group + 1] = e
            if not e.locked then group.open = group.open + 1 end
            if e.on then group.on = group.on + 1 end
        end
    end
    for i = #out, 1, -1 do if #out[i] == 0 then table.remove(out, i) end end
    return out
end

-- What is queued for, by id.
function Queue.List(category) return global("GetLFGQueuedList", category or Queue.Category(), {}) or {} end

-- The queue's own ticks, or nil when yours count: a role check and a group found still
-- show what you picked.
local ITS = { queued = true, listed = true, suspended = true }
function Queue.Ticks(category) return ITS[Queue.Mode(category)] and Queue.List(category) or nil end

-- Every wing, and one queued for that isn't among them (an old raid's, from its NPC).
local function wingIDs()
    local out, has = {}, {}
    for i = 1, global("GetNumRFDungeons") or 0 do
        local id = GetRFDungeonInfo(i)
        if id then out[#out + 1] = id; has[id] = true end
    end
    for id in pairs(Queue.List(Queue.Raid())) do if not has[id] then out[#out + 1] = id end end
    return out
end

-- Raid Finder's wings, each raid's together, in the client's order:
-- { id, info, locked, mode }. The game hides one when the server says so, or when it is
-- neither for you nor of your level.
function Queue.Wings()
    local out, last = {}, {}
    local level, owned = UnitLevel("player"), _G.EXPANSION_LEVEL or global("GetExpansionLevel") or 0
    for _, id in ipairs(wingIDs()) do
        local d = Queue.Info(id)
        if d then
            local all, mine, hide = IsLFGDungeonJoinable(id)
            local mode = Queue.Mode(Queue.Raid(), id)
            local fits = level >= d.min and level <= d.max and owned >= d.expansion
            if mode or (all or not hide) and (all or mine or fits) then
                local raid = d.raid or d.name
                local at = last[raid] and last[raid] + 1 or #out + 1
                table.insert(out, at, { id = id, info = d, raid = raid, locked = not all, mode = mode })
                for name, n in pairs(last) do if n >= at then last[name] = n + 1 end end
                last[raid] = at
            end
        end
    end
    return out
end

-- Is there a raid for your level, and if not, the level of the next one?
function Queue.RaidLevel()
    local level, nearest = UnitLevel("player"), nil
    for i = 1, global("GetNumRFDungeons") or 0 do
        local d = Queue.Info((GetRFDungeonInfo(i)))
        if d and level >= d.min and level <= d.max then return true end
        if d and level < d.min then nearest = math.min(nearest or d.min, d.min) end
    end
    return false, nearest
end

-- The same for scenarios, by the lowest level in the party.
function Queue.ScenarioLevel()
    local level, nearest = ask("C_PartyInfo", "GetMinLevel") or UnitLevel("player"), nil
    local ids = {}
    for i = 1, global("GetNumRandomScenarios") or 0 do ids[#ids + 1] = (GetRandomScenarioInfo(i)) end
    for _, id in ipairs(order(Queue.Scenario())) do if id > 0 then ids[#ids + 1] = id end end
    for _, id in ipairs(ids) do
        local d = Queue.Info(id)
        if d and level >= d.min and level <= d.max then return true end
        if d and level < d.min then nearest = math.min(nearest or d.min, d.min) end
    end
    return false, nearest
end

-- A season's affix on a raid: its icon and its words, or nil.
function Queue.Affix(map)
    if not map then return nil end
    local a = ask("C_ModifiedInstance", "GetModifiedInstanceInfoFromMapID", map)
    if type(a) ~= "table" then return nil end
    return global("GetFinalNameFromTextureKit", "%s-small", a.uiTextureKit), words(a.description)
end

-- The wings something is going on with: { id, mode, waited }, and the longest wait.
function Queue.Raids()
    local out, longest = {}, nil
    for _, id in ipairs(wingIDs()) do
        local mode = Queue.Mode(Queue.Raid(), id)
        if mode then
            local waited = Queue.Waited(Queue.Raid(), id)
            out[#out + 1] = { id = id, mode = mode, waited = waited }
            if waited and waited > (longest or -1) then longest = waited end
        end
    end
    return out, longest
end

-- Why no follower dungeon can be entered: the first one's reason, or nil.
function Queue.FollowersLocked()
    local why
    local locks = Queue.Locks()
    for _, id in ipairs(global("GetLFDChoiceOrder") or {}) do
        if id >= 0 and Queue.Follower(id) then
            if not locks[id] then return nil end
            why = why or Queue.Why(id)[1]
        end
    end
    return why or L["Locked@@not available"]
end

local function seenBit() return _G.LE_FRAME_TUTORIAL_FOLLOWER_DUNGEON_SEEN end
function Queue.FollowersNew() return seenBit() ~= nil and global("GetCVarBitfield", "closedInfoFrames", seenBit()) == false end
function Queue.FollowersSeen() if Queue.FollowersNew() then global("SetCVarBitfield", "closedInfoFrames", seenBit(), true) end end

-- Rewards -----------------------------------------------------------------------

local function reward(id, name, texture, count, bonus, kind, rewardID, quality)
    if bonus then return nil end
    if kind == "currency" and ask("C_CurrencyInfo", "IsCurrencyContainer", rewardID, count) then
        name, texture, count, quality = CurrencyContainerUtil.GetCurrencyContainerInfo(rewardID, count, name, texture, quality)
    end
    local r = { name = name, icon = texture, count = count, quality = quality }
    if kind == "currency" and type(GetColorForCurrencyReward) == "function" then
        local c = GetColorForCurrencyReward(rewardID, count)
        r.over = type(c) == "table" and type(c.r) == "number" and c.r > 0.9 and c.g < 0.5
    end
    return r
end

function Queue.Rewards(id)
    local done, money, _, xp, _, n = global("GetLFGDungeonRewards", id)
    local out = { done = done == true, money = money or 0, xp = xp or 0 }
    for i = 1, n or 0 do
        local r = reward(id, GetLFGDungeonRewardInfo(id, i))
        if r then
            r.link = function() return global("GetLFGDungeonRewardLink", id, i) end
            r.tip = function(tip) tip:SetLFGDungeonReward(id, i) end
            out[#out + 1] = r
        end
    end
    out.again, out.weekly = Queue.PaysAgain(id)
    return out
end

-- How many more runs still pay their currency, and whether that is by the week.
function Queue.PaysAgain(id)
    local currency, each, have, most, allHave, allMost, purse, purseMost, _, _, weekly = global("GetLFGDungeonRewardCapInfo", id)
    if not currency or not each or each <= 0 then return nil end
    local left = math.min(most - have, allMost - allHave)
    if purseMost and purseMost ~= 0 then left = math.min(left, purseMost - purse) end
    return math.max(0, math.ceil(left / each)), weekly == true
end

-- The bonus for roles in short supply, only for a player on their own:
-- { index, TANK, HEALER, DAMAGER, money, xp, items }.
function Queue.Short(id)
    local out = {}
    if not id or global("IsInGroup", _G.LE_PARTY_CATEGORY_HOME) then return out end
    for i = 1, _G.LFG_ROLE_NUM_SHORTAGE_TYPES or 3 do
        local on, tank, healer, damage, n, money, xp = global("GetLFGRoleShortageRewards", id, i)
        if on and ((n or 0) > 0 or (money or 0) > 0 or (xp or 0) > 0) then
            local s = { index = i, TANK = tank == true, HEALER = healer == true, DAMAGER = damage == true, money = money or 0, xp = xp or 0 }
            for k = 1, n or 0 do
                local r = reward(id, GetLFGDungeonShortageRewardInfo(id, i, k))
                if r then
                    r.link = function() return global("GetLFGDungeonShortageRewardLink", id, i, k) end
                    r.tip = function(tip) tip:SetLFGDungeonShortageReward(id, i, k) end
                    s[#s + 1] = r
                end
            end
            out[#out + 1] = s
        end
    end
    return out
end

-- Roles ------------------------------------------------------------------------

local function roleReasons(id, index, into, seen)
    for _, r in ipairs(global("GetLFDRoleLockInfo", id, index) or {}) do
        local d = Queue.Info(id)
        local said = words(r.reason_string) or (r.reason_id and sentence("SELF", d and d.name, r.reason_id, r.sub_reason))
        if said and not seen[said] then
            seen[said] = true
            into[#into + 1] = said
        end
    end
end

-- The three roles and the lead tick for the dungeons picked (ids). category, wing: the
-- queue they are for, the dungeons' without one.
--   on: ticked and usable · saved: ticked in the client · can, class: the spec's and the
--   class's · locked: none of the dungeons takes it · works: how many of them do
--   why: the reasons · coin: the shortage bonus it earns (1 to 3).
function Queue.Roles(ids, noLocks, shortFor, category, wing)
    category = category or Queue.Category()
    local mode = Queue.Mode(category, wing)
    local saved = { global("GetLFGRoles") }
    local live = saved
    if mode == "queued" or mode == "listed" or mode == "suspended" then
        live = { select(9, global("GetLFGInfoServer", category, wing or next(Queue.List(category)))) }
    end
    local can = { true, true, true }
    if type(C_LFGList) == "table" and type(C_LFGList.GetAvailableRoles) == "function" then can = { C_LFGList.GetAvailableRoles() } end
    local class = { true, true, true }
    if type(UnitGetAvailableRoles) == "function" then class = { UnitGetAvailableRoles("player") } end
    local shorts = Queue.Short(shortFor)
    local out = { frozen = mode ~= nil }
    for i, role in ipairs(Queue.ROLES) do
        local r = { role = role, saved = saved[i + 1] == true, can = can[i] == true, class = class[i] == true, works = #ids, of = #ids, why = {} }
        if r.can and not noLocks then
            local seen = {}
            for _, id in ipairs(ids) do
                if (select(i, GetLFDRoleRestrictions(id))) then
                    r.works = r.works - 1
                    roleReasons(id, i, r.why, seen)
                end
            end
        end
        r.locked = #ids > 0 and r.works == 0
        r.on = live[i + 1] == true and (mode ~= nil or (r.can and not r.locked))
        for _, s in ipairs(shorts) do if s[role] then r.coin = s.index end end
        out[role] = r
    end
    local leads = not Data.Grouped() or UnitIsGroupLeader("player") == true
    out.lead = { on = live[1] == true and (mode ~= nil or leads), can = leads }
    return out
end

-- Saves a tick. A role the class can't take goes with it; one only this dungeon refuses
-- stays ticked for the next.
function Queue.SetRole(which, on)
    local lead, tank, healer, damage = GetLFGRoles()
    local now = { LEAD = lead == true, TANK = tank == true, HEALER = healer == true, DAMAGER = damage == true }
    now[which] = on
    local state = Queue.Roles({})
    for _, role in ipairs(Queue.ROLES) do now[role] = now[role] and state[role].can end
    SetLFGRoles(now.LEAD, now.TANK, now.HEALER, now.DAMAGER)
end

-- Joining ------------------------------------------------------------------------

local function size() return Data.Grouped() and GetNumGroupMembers() or 1 end

local function crossFaction(ids)
    if ask("C_PartyInfo", "IsCrossFactionParty") ~= true then return nil end
    for _, id in ipairs(ids) do
        if ask("C_LFGInfo", "AreCrossFactionGroupQueuesAllowed", id) == false then
            return #ids > 1 and ERR_LFG_NO_CROSS_FACTION_PARTIES_MULTIPLE or ERR_LFG_NO_CROSS_FACTION_PARTIES
        end
    end
    for _, id in ipairs(ids) do
        if ask("C_LFGInfo", "DoesCrossFactionQueueRequireFullPremade", id) == true
            and ask("C_LFGInfo", "DoesActivePartyMeetPremadeLaunchCount", id) ~= true then
            return CROSS_FACTION_RAID_DUNGEON_FINDER_NOT_ENOUGH_MEMBERS_ERROR
        end
    end
end

-- Is there a role to queue with, in every dungeon picked?
local function rolesFit(ids, noLocks)
    local state = Queue.Roles(ids, noLocks)
    local any = false
    for _, role in ipairs(Queue.ROLES) do any = any or (state[role].saved and state[role].can) end
    if not any or noLocks then return any end
    for _, id in ipairs(ids) do
        local one = false
        for i, role in ipairs(Queue.ROLES) do
            one = one or (state[role].saved and state[role].can and not (select(i, GetLFDRoleRestrictions(id))))
        end
        if not one then return false end
    end
    return true
end

-- Why the main button is off, or nil: the game's reasons in the game's order, then the
-- ones it only tells after the click. spec: category, wing (a raid's), noLocks (every role
-- goes), noRoles (no role is asked for), held (what covers the list), none (the words for
-- nothing picked).
function Queue.Off(ids, spec)
    if ask("C_LobbyMatchmakerInfo", "IsInQueue") == true then return WOW_LABS_CANNOT_ENTER_NON_PLUNDER_QUEUE end
    local mode, may = Queue.Mode(spec.category, spec.wing), global("LFD_IsEmpowered") ~= false
    if mode == "proposal" then return L["Your group is ready. Answer the game's question first."] end
    if LEAVE[mode] then return not may and ERR_NOT_LEADER or nil end
    local raid = spec.category == Queue.Raid()
    if not raid and not spec.noRoles and not rolesFit(ids, spec.noLocks) then return INSTANCE_ROLE_WARNING_TITLE end
    if Data.Listed() then return CANNOT_DO_THIS_WHILE_LFGLIST_LISTED end
    if raid and ask("C_PartyInfo", "IsCrossFactionParty") == true then return CROSS_FACTION_RAID_DUNGEON_FINDER_ERROR end
    local cross = crossFaction(ids)
    if cross then return cross end
    if not may then return ERR_NOT_LEADER end
    if spec.held then return spec.held end
    if #ids == 0 then return spec.none end
    if raid then return nil end
    for _, id in ipairs(ids) do
        local d = Queue.Info(id)
        if d and d.need and d.need > 0 and d.need ~= size() then
            return string.format(ERR_LFG_MEMBERS_REQUIRED or L["You need %d players."], d.need)
        end
    end
end

function Queue.Leaving(category, wing) return LEAVE[Queue.Mode(category, wing)] == true end

-- From a click only: the client refuses both elsewhere.
function Queue.Join(ids, category)
    category = category or Queue.Category()
    ClearAllLFGDungeons(category)
    for _, id in ipairs(ids) do SetLFGDungeon(category, id) end
    JoinLFG(category)
end
function Queue.Leave(category) LeaveLFG(category or Queue.Category()) end
-- One wing joins or leaves by itself; the others stay queued.
function Queue.JoinWing(id)
    ClearAllLFGDungeons(Queue.Raid())
    SetLFGDungeon(Queue.Raid(), id)
    JoinSingleLFG(Queue.Raid(), id)
end
function Queue.LeaveWing(id) LeaveSingleLFG(Queue.Raid(), id) end

-- The clock ------------------------------------------------------------------------

-- Seconds in the queue, or nil while it isn't running.
function Queue.Waited(category, id)
    category = category or Queue.Category()
    if Queue.Mode(category, id) ~= "queued" then return nil end
    id = id or next(Queue.List(category))
    if not id then return nil end
    local has, since = global("GetLFGQueueStats", category, id), select(17, GetLFGQueueStats(category, id))
    if not has or type(since) ~= "number" then return nil end
    return math.max(0, GetTime() - since)
end

function Queue.Clock(category, id)
    local s = Queue.Waited(category, id)
    return s and DUI.FormatClock(s) or nil
end

function Queue.Expires(name)
    local at = global(name)
    return type(at) == "number" and at > GetTime() and at or nil
end

-- Once a second while the window is open and something counts: the queue, or the wait
-- before the next one.
local expired
Queue.Waits = {}   -- more to wait for: a function each, true while it counts
local function waiting()
    for _, fn in ipairs(Queue.Waits) do if fn() then return true end end
    -- Your sign-ups run out as well, and only their page shows it.
    if Data.Kind(Retail.page or "") == "find" and Retail.Groups.Out() > 0 then return true end
    return Queue.Waited() ~= nil or Queue.Waited(Queue.Scenario()) ~= nil or select(2, Queue.Raids()) ~= nil
end
function Queue.Tick()
    local deserter, wait = Queue.Expires("GetLFGDeserterExpiration"), Queue.Expires("GetLFGRandomCooldownExpiration")
    local counting = waiting() or deserter ~= nil or wait ~= nil
    local open = Retail.frame ~= nil and Retail.frame:IsVisible()
    local over = expired and not (deserter or wait)
    expired = (deserter or wait) ~= nil
    if not counting or not open then
        if Queue.ticker then Queue.ticker:Cancel(); Queue.ticker = nil end
        if open and over then Retail.Refill() end
        return
    end
    if over then return Retail.Refill() end
    Retail.Header()
    Queue.Badges()
    local def = Retail.Pages[Data.Kind(Retail.page)]
    if def and def.tick then def.tick(Retail.frame.pages[Retail.frame.current]) end
end

function Queue.Watch()
    expired = (Queue.Expires("GetLFGDeserterExpiration") or Queue.Expires("GetLFGRandomCooldownExpiration")) ~= nil
    if not Queue.ticker and (expired or waiting()) then Queue.ticker = C_Timer.NewTicker(1, Queue.Tick) end
end

local PHASE = {
    rolecheck = function() return QUEUED_STATUS_ROLE_CHECK_IN_PROGRESS or L["Role check"] end,
    proposal = function() return QUEUED_STATUS_PROPOSAL or L["Group found"] end,
    suspended = function() return QUEUED_STATUS_SUSPENDED or L["Queue paused"] end,
}
Queue.PHASE = PHASE

-- The rail's end for a queue: what it asks, or its clock.
function Queue.Badge(category)
    local mode = Queue.Mode(category)
    if PHASE[mode] then return { text = PHASE[mode](), ink = "WARN" } end
    local clock = Queue.Clock(category)
    return clock and { text = clock, ink = "GOOD" } or nil
end
function Queue.Badges() for _, id in ipairs({ "dungeons", "scenarios", "raidfinder", "plunder" }) do Retail.Badge(id) end end

local function said(name, waited)
    local text = string.format(L["Queued for %s"], name)
    return waited and text .. "  ·  " .. DUI.FormatClock(waited) or text
end

local function status(category, many)
    local mode = Queue.Mode(category)
    if PHASE[mode] then return PHASE[mode]() end
    if mode ~= "queued" then return nil end
    local n, name = 0, nil
    for id in pairs(Queue.List(category)) do
        local d = Queue.Info(id)
        n, name = n + 1, d and d.name
    end
    if n == 0 then return nil end
    return said(n == 1 and name or string.format(many, n), Queue.Waited(category))
end

-- The header's line: "Queued for Random Heroic · 4:12".
Retail.Status[#Retail.Status + 1] = function()
    Queue.Watch()
    return status(Queue.Category(), L["%d dungeons"])
end
Retail.Status[#Retail.Status + 1] = function() return status(Queue.Scenario(), L["%d scenarios"]) end
-- Several wings can wait at once, one of them already asking something.
Retail.Status[#Retail.Status + 1] = function()
    local wings, longest = Queue.Raids()
    local out, n, name = {}, 0, nil
    for _, w in ipairs(wings) do
        local d = Queue.Info(w.id)
        if PHASE[w.mode] then out[#out + 1] = PHASE[w.mode]()
        elseif w.mode == "queued" then n, name = n + 1, d and d.name end
    end
    if n > 0 then out[#out + 1] = said(n == 1 and name or string.format(L["%d raid wings"], n), longest) end
    return #out > 0 and table.concat(out, "  ·  ") or nil
end
