-- What retail's social window has on top of Forever's, for the fake game
-- (tests/socialworld.lua does the rest). From the game's own code (live):
--   * Quick Join: C_SocialQueue. SOCIAL_QUEUE_UPDATE(guid) when a group changes; a
--     group that is gone answers nothing any more, its members and queues included.
--   * Recruit a Friend: C_RecruitAFriend. Claiming, the link, removing a recruit and
--     asking for the link again are HasRestrictions (only from a real click).
--   * Friend tags and rafLinkType on a Battle.net friend, SetFriendTags.
--   * Each tab's system can be off or go off (IsSystemEnabled and its event).
--
-- SR.world(spec) is stub.Load's "before", with stub.Load({ game = "retail" }).
-- Extra spec fields: groups, raf (false: none yet), off = { quickjoin = true ... }.

local stub = require("stub")
local SW = require("socialworld")

local SR = {}
local function S() return SW.state end
local function later(event, ...)
    local args = { ... }
    C_Timer.After(0, function() stub.FireEvent(event, unpack(args)) end)
end
local function record(kind, ...) table.insert(S().calls, { kind = kind, args = { ... } }) end

SR.PEOPLE = {
    ["Player-2-A"] = { "Wren", "ROGUE", friend = 1 }, ["Player-2-B"] = { "Aldous", "MAGE", guild = true },
    ["Player-2-C"] = { "Stranger", "WARRIOR", realm = "Area52" }, ["Player-2-D"] = { "Bryn", "PALADIN", guild = true },
}

local function queue(id, data, extra)
    local q = { clientID = id, eligible = true, needTank = true, needHealer = false, needDamage = true, isAutoAccept = false, queueData = data }
    for k, v in pairs(extra or {}) do q[k] = v end
    return q
end

function SR.Groups()
    return {
        { guid = "Party-1", leader = "Player-2-A", members = { { guid = "Player-2-C" }, { guid = "Player-2-B" }, { guid = "Player-2-A" } },
          canJoin = true, needTank = true, needHealer = false, needDamage = true,
          queues = { queue(1, { queueType = "lfg", lfgIDs = { 11 } }), queue(2, { queueType = "lfg", lfgIDs = { 12 } }) } },
        { guid = "Party-2", leader = "Player-2-D", members = { { guid = "Player-2-D" } }, canJoin = true, needTank = false, needHealer = true, needDamage = false,
          queues = { queue(3, { queueType = "lfglist", lfgListID = 77 }) } },
    }
end

-- Two reward versions, the newest first, as GetRAFInfo gives them.
function SR.Raf()
    local function reward(id, name, months, extra)
        local r = { rewardID = id, rafVersion = 2, itemID = 5000 + id, rewardType = 1, mountInfo = { spellID = id, mountID = id }, canClaim = false,
            claimed = false, canAfford = false, repeatable = false, repeatableClaimCount = 1, monthsRequired = 0, monthCost = months, availableInMonths = months, iconID = 132000 + id }
        for k, v in pairs(extra or {}) do r[k] = v end
        SR.MOUNTS[id] = name
        return r
    end
    local next = reward(2, "Swift Zhevra", 3, { availableInMonths = 1 })
    local old = reward(9, "Old Rocket", 1, { rafVersion = 1, canClaim = true, canAfford = true, availableInMonths = 0 })
    return {
        versions = {
            { rafVersion = 2, monthCount = { lifetimeMonths = 4, spentMonths = 1, availableMonths = 2 }, numAffordableRewards = 0, numRecruits = 2, nextReward = next,
              rewards = { reward(1, "Explorer's Jungle Hopper", 1, { claimed = true }), next } },
            { rafVersion = 1, monthCount = { lifetimeMonths = 9, spentMonths = 8, availableMonths = 1 }, numAffordableRewards = 1, numRecruits = 1, nextReward = old, rewards = { old } },
        },
        recruitmentInfo = nil, claimInProgress = false,
        recruits = {
            { bnetAccountID = 6, wowAccountGUID = "WowAccount-0-2", battleTag = "Pip#6666", monthsRemaining = 12, subStatus = 2, acceptanceID = "acc2", versionRecruited = 2,
              activities = { { activityID = 1, rewardQuestID = 901, state = 0 } } },
            { bnetAccountID = 1, wowAccountGUID = "WowAccount-0-1", battleTag = "Mara#1111", monthsRemaining = 9, subStatus = 1, acceptanceID = "acc1", versionRecruited = 2,
              activities = { { activityID = 1, rewardQuestID = 901, state = 1 }, { activityID = 2, rewardQuestID = 902, state = 0 }, { activityID = 3, rewardQuestID = 903, state = 2 } } },
        },
    }
end
SR.MOUNTS = {}

local QUEUE_NAMES = { [11] = "Ara-Kara", [12] = "The Dawnbreaker" }

local function group(guid) for _, g in ipairs(S().groups) do if g.guid == guid then return g end end end
SR.Group = group

local SYSTEM = {   -- tab -> the namespace, the calls and the event its status travels by
    friends = { "C_BattleNet", "IsBattleNetFriendsListSupported", "IsBattleNetFriendsListEnabled", "SOCIAL_UI_FRIENDS_LIST_SYSTEM_STATUS_UPDATED" },
    allies = { "C_RecentAllies", "IsSystemSupported", "IsSystemEnabled", "RECENT_ALLIES_SYSTEM_STATUS_UPDATED" },
    quickjoin = { "C_SocialQueue", "IsSystemSupported", "IsSystemEnabled", "SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED" },
    recruit = { "C_RecruitAFriend", "IsSystemSupported", "IsSystemEnabled", "RAF_SYSTEM_ENABLED_STATUS" },
    raid = { "C_PartyInfo", "IsRaidListSupported", "IsRaidListEnabled", "SOCIAL_UI_RAID_LIST_SYSTEM_STATUS_UPDATED" },
}

-- A system goes on or off while playing.
function SR.System(tab, on)
    S().off[tab] = not on or nil
    stub.FireEvent(SYSTEM[tab][4], on)
end

-- A group changes: patch = nil takes it away.
function SR.GroupIs(guid, patch)
    local g = group(guid)
    if not patch then
        for i, x in ipairs(S().groups) do if x.guid == guid then table.remove(S().groups, i); break end end
    elseif g then for k, v in pairs(patch) do g[k] = v end
    else patch.guid = guid; table.insert(S().groups, patch) end
    stub.FireEvent("SOCIAL_QUEUE_UPDATE", guid)
end

local function copy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = copy(v) end
    return o
end

-- A HasRestrictions call: only from a click, and not at all when the test says
-- the game refuses it to addons (S().refuse[name]).
local function allowed(name)
    if S().refuse and S().refuse[name] then
        stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: " .. name
        return false
    end
    return SW.Hardware(name)
end

local KEPT = { "C_SocialQueue", "C_RecruitAFriend", "GetPlayerInfoByGUID", "GetLFGDungeonInfo", "WillAcceptInviteRemoveQueues", "IsGuildMember",
    "SocialQueueUtil_GetQueueName", "SocialQueueUtil_GetRelationshipInfo", "SocialQueueUtil_HasRelationshipWithLeader",
    "SocialUIUtil", "RecentAlliesUtil", "RecruitAFriendRewardsFrame", "RecruitAFriendRecruitmentFrame", "LFGListApplicationDialog", "LFGListApplicationDialog_Show",
    "WowTokenRedemptionFrame_ShowDialog", "LFGListUtil_SetSearchEntryTooltip", "DifficultyUtil", "TitleUtil", "C_MountJournal", "StaticPopupSpecial_Show", "StaticPopupSpecial_Hide", "BNRequestInviteFriend",
    "C_LFGList", "GetLFGRoles", "SetLFGRoles", "SocialQueueUtil_SortGroupMembers", "SocialQueueUtil_GetHeaderName", "C_QuestLog", "C_Item", "SOUNDKIT", "PlaySound",
    "FormatShortDate", "GameTooltip_AddQuestRewardsToTooltip", "SecondsToTime", "C_Housing",
    "GetCVarBool", "GetCVarBitfield", "SetCVarBitfield", "UnitCanCooperate", "UnitIsHumanPlayer", "NameUtil", "C_AutoComplete", "AUTOCOMPLETE_LIST",
    "LE_FRAME_TUTORIAL_FRIENDS_LIST_QUICK_JOIN" }

local function install()
    local was = {}
    for _, k in ipairs(KEPT) do was[k] = _G[k] end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() for _, k in ipairs(KEPT) do _G[k] = was[k] end end

    _G.C_SocialQueue = {
        GetAllGroups = function() local out = {}; for i, g in ipairs(S().groups) do out[i] = g.guid end return out end,
        GetGroupInfo = function(guid)
            local g = group(guid)
            if g then return g.canJoin, #g.queues, g.needTank, g.needHealer, g.needDamage, false, false, g.leader end
        end,
        GetGroupMembers = function(guid) local g = group(guid); return g and copy(g.members) end,
        GetGroupQueues = function(guid) local g = group(guid); return g and copy(g.queues) end,
        GetGroupForPlayer = function(guid)
            for _, g in ipairs(S().groups) do for _, m in ipairs(g.members) do if m.guid == guid then return g.guid, false end end end
        end,
        RequestToJoin = function(guid, t, h, d) record("RequestToJoin", guid, t, h, d); return group(guid) ~= nil and S().joinFails ~= true end,
    }
    _G.C_RecruitAFriend = {
        GetRAFInfo = function() return copy(S().raf) end,
        GetRAFSystemInfo = function() if S().raf then return { maxRecruits = 10, maxRecruitMonths = 12, maxRecruitmentUses = 4, daysInCycle = 30 } end end,
        IsRecruitingEnabled = function() return S().recruiting ~= false end,
        GetRecruitActivityRequirementsText = function() return { "Finish a dungeon together" } end,
        IsRecruitAFriendLinked = function(guid)
            for _, f in ipairs(S().friends) do if f.gameAccountInfo.playerGuid == guid then return (f.rafLinkType or 0) ~= 0 end end
            return false
        end,
        SummonFriend = function(guid, name) record("SummonFriend", guid, name) end,
        CanSummonFriend = function() return S().canSummon ~= false, 0 end,
        GetSummonFriendCooldown = function() return S().summonAt or 0, S().summonAt and 1800 or 0, true end,
        ClaimActivityReward = function(id, acc)
            if not allowed("C_RecruitAFriend.ClaimActivityReward") then return end
            record("ClaimActivityReward", id, acc); later("RAF_INFO_UPDATED", copy(S().raf)); return true
        end,
        ClaimNextReward = function(v) if not allowed("C_RecruitAFriend.ClaimNextReward") then return end record("ClaimNextReward", v); return true end,
        GenerateRecruitmentLink = function()
            if not allowed("C_RecruitAFriend.GenerateRecruitmentLink") then return end
            record("GenerateRecruitmentLink"); return true
        end,
        RequestUpdatedRecruitmentInfo = function() if not allowed("C_RecruitAFriend.RequestUpdatedRecruitmentInfo") then return end record("RequestUpdatedRecruitmentInfo") end,
        RemoveRAFRecruit = function(guid) if not allowed("C_RecruitAFriend.RemoveRAFRecruit") then return end record("RemoveRAFRecruit", guid); return true end,
    }
    _G.GetPlayerInfoByGUID = function(guid)
        local p = SR.PEOPLE[guid]
        if p then return p[2], p[2], "Human", "Human", 2, p[1], p.realm or "" end
    end
    _G.IsGuildMember = function(guid) return SR.PEOPLE[guid] ~= nil and SR.PEOPLE[guid].guild == true end
    _G.WillAcceptInviteRemoveQueues = function() return S().dropsQueues == true end
    _G.BNRequestInviteFriend = function(id) record("BNRequestInviteFriend", id) end
    -- SocialQueue.lua, cut to what the tests' groups use.
    _G.SocialQueueUtil_GetQueueName = function(q)
        if q.queueType == "lfg" then
            local out = {}
            for i, id in ipairs(q.lfgIDs) do out[i] = QUEUE_NAMES[id] or ("Queue " .. id) end
            return table.concat(out, "\n")
        end
        return S().delisted and UNKNOWNOBJECT or "Weekly key, chill"
    end
    _G.SocialQueueUtil_GetRelationshipInfo = function(guid)
        local p = SR.PEOPLE[guid]
        if not p then return "Unknown", "|cffffffff", nil, nil end
        return p[1] .. (p.realm and ("-" .. p.realm) or ""), "|cffffffff", p.friend and "bnfriend" or p.guild and "guild" or nil, "|Hplayer:" .. p[1] .. "|h[" .. p[1] .. "]|h"
    end
    _G.SocialQueueUtil_HasRelationshipWithLeader = function(guid)
        local g = group(guid)
        return g ~= nil and select(3, SocialQueueUtil_GetRelationshipInfo(g.leader)) ~= nil
    end
    local function rank(guid) local r = select(3, SocialQueueUtil_GetRelationshipInfo(guid)); return r == "bnfriend" and 1 or r == "guild" and 3 or 10 end
    _G.SocialQueueUtil_SortGroupMembers = function(list)
        table.sort(list, function(a, b) return rank(a.guid) < rank(b.guid) end)
        return list
    end
    -- Applying is a real click's only, as in the game.
    _G.C_LFGList = setmetatable({
        GetAvailableRoles = function() return unpack(S().roles or { true, true, true }) end,
        HasSearchResultInfo = function() return S().delisted ~= true end,
        ApplyToGroup = function(...) if allowed("C_LFGList.ApplyToGroup") then record("ApplyToGroup", ...) end end,
    }, { __index = was.C_LFGList })
    _G.GetLFGRoles = function() return false, unpack(S().picked or { false, true, true }) end
    _G.SetLFGRoles = function(_, t, h, d) S().picked = { t, h, d } end
    _G.LFGListUtil_SetSearchEntryTooltip = function(tip, id) record("SearchEntryTooltip", id); tip:AddLine("Weekly key, chill") end
    _G.LFGListApplicationDialog = CreateFrame("Frame", nil, UIParent)
    _G.LFGListApplicationDialog_Show = function(_, id) record("ApplicationDialog", id) end
    _G.StaticPopupSpecial_Show = function(f) f:Show() end
    _G.StaticPopupSpecial_Hide = function(f) f:Hide() end
    _G.WowTokenRedemptionFrame_ShowDialog = function(which, v) record("TokenDialog", which, v) end
    _G.C_MountJournal = setmetatable({ GetMountInfoByID = function(id) return SR.MOUNTS[id] end }, { __index = was.C_MountJournal })
    local QUESTS = { [901] = "Explore Together", [902] = "Conquer Together" }   -- 903 isn't loaded yet
    _G.C_QuestLog = setmetatable({ GetTitleForQuestID = function(id) return QUESTS[id] end,
        RequestLoadQuestByID = function(id) QUESTS[id] = "Train Together"; later("QUEST_DATA_LOAD_RESULT", id, true) end }, { __index = was.C_QuestLog })
    _G.C_Item = setmetatable({ GetItemNameByID = function(id) return "Item " .. id end, RequestLoadItemDataByID = function() end,
        GetItemInfo = function(id) return "Item " .. id, "|Hitem:" .. id .. "|h[Item]|h" end }, { __index = was.C_Item })
    _G.SOUNDKIT = setmetatable({ RAF_RECRUIT_REWARD_CLAIM = 158548 }, { __index = was.SOUNDKIT })
    _G.PlaySound = was.PlaySound or function() end
    _G.FormatShortDate = was.FormatShortDate or function(d, m, y) return m .. "/" .. d .. "/" .. y end
    _G.SecondsToTime = was.SecondsToTime or function(n) return math.floor(n / 60) .. " Min" end
    _G.GameTooltip_AddQuestRewardsToTooltip = function(tip, id) tip:AddLine("rewards of " .. id) end
    _G.TitleUtil = { GetNameFromTitleMaskID = function() return "the Recruiter" end }
    _G.DifficultyUtil = setmetatable({ InStoryRaid = function() return S().storyRaid == true end }, { __index = was.DifficultyUtil })
    for _, name in ipairs({ "RecruitAFriendRewardsFrame", "RecruitAFriendRecruitmentFrame" }) do
        _G[name] = nil
        CreateFrame("Frame", name, UIParent):Hide()
    end

    Enum.BattleNetFriendTag = { Professions = 0, PvP = 1, Raiding = 2, Dungeons = 3, TankRole = 8, HealerRole = 9 }
    Enum.RafLinkType = { None = 0, Recruit = 1, Friend = 2, Both = 3 }
    Enum.RecruitAFriendFailure = Enum.RecruitAFriendFailure or { SummonCooldown = 6 }
    Enum.RecentAlliesInteractionCategoryFilter = { Raiding = 2, Dungeons = 3 }
    local TAG = { [0] = "Professions", [1] = "PvP", [2] = "Raiding", [3] = "Dungeons", [8] = "Tank", [9] = "Healer" }
    _G.SocialUIUtil = {
        GetLabelForBattleNetFriendTag = function(t) return TAG[t] or "" end,
        GetSupportedBattleNetFriendTagInterestsForCurrentGameType = function() return { 0, 1, 2, 3 } end,
        GetSupportedBattleNetFriendTagRolesForCurrentGameType = function() return { 9, 8 } end,
    }
    _G.RecentAlliesUtil = {
        GetSupportedInteractionCategoryFiltersForCurrentGameType = function() return { 2, 3 } end,
        GetLabelForInteractionCategoryFilter = function(t) return t == 2 and "Raiding" or "Dungeons" end,
    }
    C_RecentAllies.SearchRecentAllies = function(info)
        local out = {}
        for _, a in ipairs(C_RecentAllies.GetRecentAllies()) do
            local i = a.interactionData.interactions[1]
            for _, c in ipairs(info.interactionCategoryFilters) do
                if c == 3 and i and i.type == 1 then out[#out + 1] = a end
            end
        end
        return out
    end
    _G.C_Housing = { IsHousingServiceEnabled = function() return true end,
        GetOthersOwnedHouses = function(guid, id, guild)
            record("GetOthersOwnedHouses", guid, id, guild)
            later("VIEW_HOUSES_LIST_RECIEVED", S().houses or {})
        end,
        VisitHouse = function(...) if allowed("C_Housing.VisitHouse") then record("VisitHouse", ...) end end }
    _G.LE_FRAME_TUTORIAL_FRIENDS_LIST_QUICK_JOIN = 76
    _G.GetCVarBitfield = function(_, bit) return S().bits ~= nil and S().bits[bit] == true end
    _G.SetCVarBitfield = function(_, bit, on) S().bits = S().bits or {}; S().bits[bit] = on end
    _G.GetCVarBool = function(k) if k == "pendingInviteInfoShown" then return S().realIDSeen == true end; return was.GetCVarBool and was.GetCVarBool(k) end
    _G.UnitCanCooperate = function() return S().target ~= nil end
    _G.UnitIsHumanPlayer = function() return S().target ~= nil end
    _G.NameUtil = { GetUnmodifiedUnitFullName = function() return S().target end }
    _G.C_AutoComplete = { GetAutoCompleteResults = function(text) return { { name = text .. "wen", priority = 1 } } end }
    _G.AUTOCOMPLETE_LIST = { ADDFRIEND = { include = 1, exclude = 0 } }
    C_BattleNet.AreTitleFriendsEnabled = function() return true end
    C_BattleNet.AreTitleFriendCustomNamesEnabled = function() return true end
    C_BattleNet.GetCustomTitleFriendName = function() return "Old" end
    C_BattleNet.SetCustomTitleFriendName = function(id, text) record("SetCustomTitleFriendName", id, text) end
    C_BattleNet.AreFriendTagsEnabled = function() return S().tagsOff ~= true end
    C_BattleNet.SetFriendTags = function(id, tags)
        record("SetFriendTags", id, tags)
        for _, f in ipairs(S().friends) do if f.bnetAccountID == id then f.friendTags = tags end end
        later("BN_FRIEND_INFO_CHANGED")
    end
    C_BattleNet.GetAccountInfoByID = function(id) for _, f in ipairs(S().friends) do if f.bnetAccountID == id then return copy(f) end end end
    for tab, s in pairs(SYSTEM) do
        _G[s[1]][s[2]] = function() return not (S().unsupported and S().unsupported[tab]) end
        _G[s[1]][s[3]] = function() return not S().off[tab] end
    end
end

-- The window from before Blizzard_SocialUI (Mainline/FriendsFrame.lua). While the social
-- system is off (spec.system = false) every way in opens it: O, ToggleRaidFrame, the
-- Quick Join toast. While it's on only a /who answer does. As the game has it:
--   * a tab is asked for with PanelTemplates_SetTab before the window shows
--   * Recent allies and Recruit are tabs inside its first one (ToggleFriendsSubPanel)
--   * its Ignore list is a child that a plain Hide of the window leaves marked shown
--   * the battle.net and raid lists' own switches belong to the new window and can be off
local function oldWindow()
    local was = {}
    local NAMES = { "FriendsFrame", "PanelTemplates_SetTab", "ToggleFriendsFrame", "ToggleRaidFrame", "ToggleFriendsSubPanel",
        "ToggleIgnorePanel", "ShowWhoPanel", "FriendsTabHeader" }
    for _, k in ipairs(NAMES) do was[k] = rawget(_G, k) or false end
    stub.onReset[#stub.onReset + 1] = function() for _, k in ipairs(NAMES) do _G[k] = was[k] or nil end end
    local f = CreateFrame("Frame", "FriendsFrame", UIParent)
    _G.FriendsFrame = f
    f:Hide()
    f:SetSize(385, 424)
    f.selectedTab = 1
    f.IgnoreListWindow = CreateFrame("Frame", nil, f)
    f.IgnoreListWindow:Hide()
    f:SetScript("OnShow", function() record("OldOnShow") end)
    f:SetScript("OnHide", function(self) self.IgnoreListWindow:Hide() end)
    _G.FriendsTabHeader = { friendsTabID = 1, recentAlliesTabID = 2, recruitAFriendTabID = 3 }
    _G.PanelTemplates_SetTab = function(frame, id) frame.selectedTab = id end
    local function on() return C_SocialUI.IsSystemEnabled() end
    local NEW = { [1] = 1, [3] = 4, [4] = 3 }
    _G.ToggleFriendsFrame = function(tab)
        if on() then return SW.Toggle(tab and NEW[tab]) end
        if not tab then return ToggleUIPanel(f) end
        if tab == f.selectedTab and f:IsShown() then return HideUIPanel(f) end
        PanelTemplates_SetTab(f, tab)
        if not f:IsShown() then ShowUIPanel(f) end
    end
    _G.ToggleRaidFrame = function() ToggleFriendsFrame(3) end
    _G.ToggleFriendsSubPanel = function(sub)
        PanelTemplates_SetTab(f, 1)
        ShowUIPanel(f)
    end
    _G.ShowWhoPanel = function()
        PanelTemplates_SetTab(f, 2)
        if not f:IsShown() then ShowUIPanel(f) end
    end
    _G.ToggleIgnorePanel = function()
        if on() then return SW.ToggleIgnore() end
        local shown = f:IsShown()
        if shown and not f.IgnoreListWindow:IsShown() then return f.IgnoreListWindow:Show() end
        if shown then HideUIPanel(f) else ShowUIPanel(f) end
        f.IgnoreListWindow:SetShown(f:IsShown())
    end
end

-- The game's own call, untainted, as a key or its button runs it.
function SR.Game(name, ...)
    local args = { ... }
    SW.AsGame(function() _G[name](unpack(args)) end)
end

-- Blizzard switches the whole social system on or off while playing (at login too).
function SR.Social(on)
    S().enabled = on
    if not on and SocialUIFrame:IsShown() then SocialUIFrame:Hide() end
    stub.FireEvent("SOCIAL_UI_SYSTEM_STATUS_UPDATED")
end

function SR.world(spec)
    spec = spec or {}
    local base = SW.world(spec)
    return function()
        base()
        local s = SW.state
        s.groups = spec.groups or SR.Groups()
        if spec.raf == nil then s.raf = SR.Raf() elseif spec.raf then s.raf = spec.raf end
        s.off = spec.off or {}
        for i, f in ipairs(s.friends) do f.friendTags = f.friendTags or {}; f.rafLinkType = f.rafLinkType or (i == 1 and 1 or 0) end
        if not spec.friends then s.friends[1].friendTags = { 3, 9 } end
        SW.ORDER = { 1, 6, 3, 2, 5, 4 }
        stub.onReset = stub.onReset or {}
        stub.onReset[#stub.onReset + 1] = function() SW.ORDER = { 1, 6, 2, 4 } end
        install()
        oldWindow()
    end
end

return SR
