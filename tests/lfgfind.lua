-- Premade groups for the tests of retail's group finder, on top of tests/lfgretail.lua.
-- FW.world(spec) is stub.Load's "before", with stub.Load({ game = "retail" }). spec takes
-- LR.world's keys, and:
--   groups = { FW.G(id, { ... }), ... } (what a search answers), filter (the client's saved
--   filter), region ("EU"), silenced, spec (the current spec's number), specRole.
-- G = FW.state holds what a test changes: groups, apps[id] = { status, pending, left, role },
-- filter, languages, friends[id], bosses[id], can = { tank, healer, damage }.
-- FW.Answer() is the server's answer to a search, FW.Update(id) one group's news,
-- FW.Type(text) the player typing in the game's search box.
--
-- The game's rules held here: Search needs a click or a key; no addon may put text in the
-- search box or the note; the results are only what the server last answered.
local stub = require("stub")
local LR = require("lfgretail")

local FW = {}

local ACT = {
    [1] = { fullName = "Altar of Fangs (Mythic Keystone)", categoryID = 2, group = 11, isMythicPlusActivity = true, mapID = 501, filters = 5 },
    [2] = { fullName = "Voidscar Arena (Mythic Keystone)", categoryID = 2, group = 12, isMythicPlusActivity = true, mapID = 502, filters = 5 },
    [3] = { fullName = "Altar of Fangs (Heroic)", categoryID = 2, group = 11, isHeroicActivity = true, mapID = 501, filters = 5, ilvlSuggestion = 230 },
    [5] = { fullName = "The Venomous Abyss (Heroic)", categoryID = 3, group = 31, isHeroicActivity = true, mapID = 600, maxNumPlayers = 30, displayType = 0, filters = 5 },
    [6] = { fullName = "Castle Nathria (Normal)", categoryID = 3, group = 32, mapID = 601, maxNumPlayers = 30, displayType = 0, filters = 6, other = true },
    [7] = { fullName = "Questing", categoryID = 1, group = 0, displayType = 2, filters = 4 },
    [8] = { fullName = "Custom", categoryID = 6, group = 0, maxNumPlayers = 0, displayType = 4, filters = 4 },
    [9] = { fullName = "2v2 Arena", categoryID = 4, group = 0, maxNumPlayers = 2, displayType = 1, isPvpActivity = true, isRatedPvpActivity = true, useHonorLevel = true, filters = 8 },
}
for i = 21, 28 do ACT[i] = { fullName = "Matching dungeon " .. i, categoryID = 2, group = 11, minLevel = i == 24 and 90 or 80, ilvlSuggestion = i, filters = 5, hidden = true } end
FW.ACT = ACT
local NAMES = { [11] = "Altar of Fangs", [12] = "Voidscar Arena", [13] = "Den of Nalorakk", [31] = "The Venomous Abyss", [32] = "Castle Nathria" }

local function S() return FW.state end

-- A group: act, who = { { role, class, spec, leader, leaver }, ... } and any field of the client's.
function FW.G(id, g)
    g.id, g.act, g.who = id, g.act or 1, g.who or { { "TANK", "WARRIOR", "Protection", true } }
    return g
end
local function group(id) for _, g in ipairs(S().known) do if g.id == id then return g end end end

local ZERO = { "TANK", "HEALER", "DAMAGER", "NOROLE", "TANK_REMAINING", "HEALER_REMAINING", "DAMAGER_REMAINING" }
local function counts(g)
    local c = { classesByRole = {}, leaversByClass = {} }
    for _, k in ipairs(ZERO) do c[k] = 0 end
    for _, m in ipairs(g.who) do
        c[m[1]] = c[m[1]] + 1
        c[m[2]] = (c[m[2]] or 0) + 1
        c.classesByRole[m[1]] = c.classesByRole[m[1]] or {}
        c.classesByRole[m[1]][m[2]] = (c.classesByRole[m[1]][m[2]] or 0) + 1
        if m[5] then c.leaversByClass[m[2]] = (c.leaversByClass[m[2]] or 0) + 1 end
    end
    if (ACT[g.act].maxNumPlayers or 5) == 5 then
        c.TANK_REMAINING, c.HEALER_REMAINING, c.DAMAGER_REMAINING = math.max(0, 1 - c.TANK), math.max(0, 1 - c.HEALER), math.max(0, 3 - c.DAMAGER)
    end
    return c
end

local function info(id)
    local g = group(id)
    if not g then return nil end
    local lead
    for _, m in ipairs(g.who) do if m[4] then lead = m end end
    local r = { searchResultID = id, activityIDs = { g.act }, name = "Group " .. id, comment = "", voiceChat = "", voiceMode = 0, censored = false,
        requiredItemLevel = 0, requiredHonorLevel = 0, hasSelf = false, numMembers = #g.who, numBNetFriends = 0, numCharFriends = 0, numGuildMates = 0,
        isDelisted = false, autoAccept = false, isWarMode = false, age = 120, leaderDungeonScoreInfo = {}, leaderPvpRatingInfo = {},
        crossFactionListing = true, newPlayerFriendly = false, leaderFactionGroup = 1, partyGUID = "Party-" .. id, leaderName = lead and "Leader" .. id or nil }
    for k, v in pairs(g) do if k ~= "id" and k ~= "act" and k ~= "who" then r[k] = v end end
    if g.leaderName == false then r.leaderName = nil end
    return r
end

local SPECS = { TANK = 0, HEALER = 1, DAMAGER = 2 }
local function api(spec)
    Enum.LFGRole = { Tank = 0, Healer = 1, Damage = 2 }
    local C = C_LFGList
    C.GetLfgCategoryInfo = function(id)
        for _, c in ipairs(LR.CATEGORIES) do
            if c[1] == id then return { name = c[2], separateRecommended = c.split == true, allowCrossFaction = true, searchPromptOverride = id == 2 and "Search key numbers, dungeons..." or nil } end
        end
    end
    C.GetActivityInfoTable = function(id)
        local a = ACT[id]
        if not a then return nil end
        local out = { fullName = a.fullName, categoryID = 2, groupFinderActivityGroupID = a.group, maxNumPlayers = 5, displayType = 1, minLevel = 90,
            ilvlSuggestion = 200, filters = 4, mapID = 0, allowCrossFaction = true }
        for k, v in pairs(a) do out[k] = v end
        return out
    end
    C.GetActivityFullName = function(id) return ACT[id] and ACT[id].fullName end
    C.GetActivityGroupInfo = function(id) return NAMES[id], id end
    C.GetAvailableActivityGroups = function(category, filter)
        local F = Enum.LFGListFilter
        if bit.band(filter, F.CurrentSeason) ~= 0 then return { 11, 12 } end
        if bit.band(filter, F.CurrentExpansion) ~= 0 then return { 13, 99 } end   -- 99 has no name yet
        if bit.band(filter, F.NotCurrentSeason) ~= 0 then return {} end
        local out, seen = {}, {}
        for id, a in pairs(ACT) do
            if a.categoryID == category and a.group ~= 0 and not a.hidden and not seen[a.group] and not (a.other and bit.band(filter, F.Recommended) ~= 0) then
                seen[a.group] = true
                out[#out + 1] = a.group
            end
        end
        table.sort(out)
        return out
    end
    -- FW.state.loading: the server hasn't sent its list of activities yet.
    C.HasActivityList = function() return not S().loading end
    C.RequestAvailableActivities = function() FW.Record("Request") end
    local categories = C.GetAvailableCategories
    C.GetAvailableCategories = function(filter) return S().loading and {} or categories(filter) end
    C.GetAvailableActivities = function(category, group, filter, text)
        local out = {}
        if S().loading then return out end
        for id, a in pairs(ACT) do
            if (not category or a.categoryID == category) and (not group or a.group == group) and not (a.other and bit.band(filter or 0, 1) ~= 0) and not (bit.band(filter or 0, 2) ~= 0 and not a.other)
                and (text and text ~= "" and string.find(string.lower(a.fullName), string.lower(text), 1, true) or (text or "") == "" and not a.hidden) then out[#out + 1] = id end
        end
        table.sort(out)
        return out
    end
    C.Search = function(...)
        if not stub.HardwareOnly("C_LFGList.Search()") then return end
        table.insert(LR.state.calls, { kind = "Search", args = { ... }, text = FW.Box():GetText() })
    end
    C.ClearSearchResults = function() S().results, S().known = {}, S().known end
    C.HasSearchResultInfo = function(id) return group(id) ~= nil end
    C.GetFilteredSearchResults = function() return #S().results, { unpack(S().results) } end
    C.GetSearchResultInfo = info
    C.GetSearchResultMemberCounts = function(id) local g = group(id) return g and counts(g) end
    C.GetSearchResultPlayerInfo = function(id, i)
        local m = group(id) and group(id).who[i]
        return m and { assignedRole = m[1], classFilename = m[2], className = string.sub(m[2], 1, 1) .. string.lower(string.sub(m[2], 2)), specName = m[3],
            isLeader = m[4] == true, isLeaver = m[5] == true } or nil
    end
    C.GetSearchResultFriends = function(id) local f = S().friends[id] or {} return f[1] or {}, f[2] or {}, f[3] or {} end
    C.GetSearchResultEncounterInfo = function(id) return S().bosses[id] end
    C.RevealCensoredSearchResult = function(id) group(id).censored = false; FW.Record("Reveal", id) end
    C.ReportGroupAsAdvertisement = function() end
    C.GetApplications = function()
        local out = {}
        for id, a in pairs(S().apps) do if a[1] ~= "none" then out[#out + 1] = id end end
        table.sort(out)
        return out
    end
    C.GetNumApplications = function()
        local all, open = 0, 0
        for _, a in pairs(S().apps) do all = all + 1; if a[1] == "applied" or a[1] == "invited" then open = open + 1 end end
        return all, open
    end
    C.GetApplicationInfo = function(id) local a = S().apps[id] or {} return id, a[1] or "none", a[2], a[3] or 0, a[4] end
    C.IsCurrentlyApplying = function() return S().applying == true end
    C.GetRoleCheckInfo = function() return S().roleCheck == true end
    C.GetAvailableRoles = function() return unpack(S().can, 1, 3) end
    C.ApplyToGroup = function(id, ...)
        if not stub.HardwareOnly("C_LFGList.ApplyToGroup()") then return end
        FW.Record("Apply", id, ...)
        LR.state.calls[#LR.state.calls].note = FW.Note():GetText()
        S().apps[id] = { "none", "applied" }
        stub.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED", id)
    end
    C.CancelApplication = function(id)
        FW.Record("Cancel", id)
        FW.App(id, "cancelled")
    end
    C.GetAdvancedFilter = function() local f = {} for k, v in pairs(S().filter) do f[k] = v end return f end
    C.SaveAdvancedFilter = function(f) S().filter = f; FW.Record("SaveFilter") end
    C.GetLanguageSearchFilter = function() local f = {} for k, v in pairs(S().languages) do f[k] = v end return f end
    C.SaveLanguageSearchFilter = function(f) S().languages = f end
    C.GetAvailableLanguageSearchFilter = function() return { "enUS", "deDE", "frFR" } end
    C.GetDefaultLanguageSearchFilter = function() return { enUS = true } end
    C.SetSearchToActivity = function(id) FW.Record("SetSearchToActivity", id); FW.Put(FW.Box(), ACT[id].fullName) end
    C.ClearSearchTextFields = function() FW.Put(FW.Box(), "") end
    C.ClearApplicationTextFields = function() FW.Record("ClearNote"); FW.Put(FW.Note(), "") end

    FW.Creation(C)
    FW.Applicants(C)
    _G.GetCurrentRegionName = function() return S().region end
    _G.GetSpecializationRoleEnum = function() return SPECS[S().specRole] end
    _G.C_SpecializationInfo = setmetatable({ GetSpecialization = function() return 1 end }, { __index = _G.C_SpecializationInfo })
    _G.GameRulesUtil.IsPlayerAtEffectiveMaxLevel = function() return LR.state.level >= LR.state.max end
    _G.C_PvP.IsWarModeDesired = function() return false end
    _G.C_SocialRestrictions = { IsSilenced = function() return S().silenced end, IsSquelched = function() return false end }
    _G.C_InstanceLeaver = { IsPlayerLeaver = function() return S().leaver == true end }
    local color = function(r, g, b) return { r = r, g = g, b = b, GetRGB = function() return r, g, b end } end
    _G.C_ChallengeMode = setmetatable({
        GetMapTable = function() return { 41, 42 } end,
        GetMapUIInfo = function(id)
            for _, d in ipairs(FW.KEYS) do if d.keystone_instance == id then return d.name, id, 1800, 7956210 + id, 7956210, d.instance_map_id end end
            return "Map " .. id, id, 1800, 7956210 + id, 7956210, id == 41 and 501 or 502
        end,
        GetDungeonScoreRarityColor = function() return color(0.64, 0.21, 0.93) end,
        GetSpecificDungeonOverallScoreRarityColor = function(score) return score > 100 and color(1, 0.5, 0) or color(0, 0.44, 0.87) end,
        GetOverallDungeonScore = function() return S().score or 0 end,
    }, { __index = _G.C_ChallengeMode })
    _G.C_EncounterJournal = setmetatable({ GetInstanceForGameMap = function(map) return map == 600 and 77 or nil end }, { __index = _G.C_EncounterJournal })
    _G.EJ_GetInstanceInfo = function(id) return "The Venomous Abyss", "", 1, 7852001, 2, 3 end
    _G.EJ_GetEncounterInfoByIndex = function(i, id) return id == 77 and i <= 8 and "Boss " .. i or nil end
    _G.LFGVoiceChatUtil = { GetVoiceModeLabel = function(m) return ({ [0] = "None", "In-game voice", "Discord", "Other" })[m] end,
        GetDefaultVoiceMode = function() return S().talking or 0 end, UpdateLeaderVoiceProvider = function(m) FW.Record("Provider", m) end }
    _G.PLAYER_FACTION_GROUP = { [0] = "Horde", [1] = "Alliance" }
    _G.PVPUtil = { GetTierName = function() return "Rival" end }
    _G.GroupHasOfflineMember = function() return S().offline == true end
    _G.GetLFGRoleUpdate = function() return S().checking == true, nil, nil, nil, nil, S().battle == true end
    _G.GetMaxBattlefieldID = function() return 1 end
    _G.GetBattlefieldStatus = function() return S().battlefield or "none" end
    _G.LFGListUtil_GetQuestDescription = function(q) return "Slay ten boars " .. q end
    _G.LFGList_ReportListing = function(id, name) FW.Record("Report", id, name) end
    _G.LFGList_ReportAdvertisement = function(id) FW.Record("Advertisement", id) end
    local classes = {}
    for class, c in pairs({ WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 }, ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 },
        DEATHKNIGHT = { 0.77, 0.12, 0.23 }, SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, MONK = { 0, 1, 0.6 },
        DRUID = { 1, 0.49, 0.04 }, DEMONHUNTER = { 0.64, 0.19, 0.79 }, EVOKER = { 0.2, 0.58, 0.5 } }) do classes[class] = color(unpack(c)) end
    _G.RAID_CLASS_COLORS = classes
    _G.BATTLENET_FONT_COLOR = color(0.51, 0.773, 1)
    _G.FRIENDS_BNET_NAME_COLOR_CODE, _G.FRIENDS_WOW_NAME_COLOR_CODE = "|cff82c5ff", "|cfffde05c"
    _G.LFG_LIST_APP_UNEMPOWERED, _G.LFG_LIST_MUST_CHOOSE_SPEC = "Only the leader can sign up.", "Choose a spec first."
    _G.LFG_LIST_OFFLINE_MEMBER, _G.LFG_LIST_MAX_MEMBERS = "Someone is offline.", "Your group is too big."
    _G.LFG_LIST_HIT_MAX_APPLICATIONS, _G.LFG_LIST_APP_CURRENTLY_APPLYING = "You have %d sign-ups out.", "Already signing up."
    _G.CANNOT_DO_THIS_WHILE_LFGLIST_LISTED, _G.CANNOT_DO_THIS_IN_PVE_QUEUE = "Not while listed.", "Not in this queue."
    _G.CANNOT_DO_THIS_IN_BATTLEGROUND, _G.CANNOT_DO_THIS_WITH_LFGLIST_APP = "Not in a battleground.", "Not with a sign-up out."
    _G.ERR_ACCOUNT_SILENCED = "This account is silenced."
end

local GLOBALS = { "UnitIsGroupAssistant", "PlayerUtil", "QueueStatusButton", "LFGList_ReportApplicant", "C_PartyInfo", "C_FriendList", "Ambiguate", "IsInRaid", "LFGListCreationDescription", "IsRestrictedAccount", "GetGroupMemberCountsForDisplay", "C_Discord", "LoadURLIndex", "LFGListApplicationViewer_OpenEditMode", "UnitIsGroupLeader",
    "GetCurrentRegionName", "GetSpecializationRoleEnum", "C_SpecializationInfo", "C_SocialRestrictions", "C_InstanceLeaver", "C_ChallengeMode",
    "C_EncounterJournal", "EJ_GetInstanceInfo", "EJ_GetEncounterInfoByIndex", "LFGVoiceChatUtil", "PLAYER_FACTION_GROUP", "PVPUtil",
    "GroupHasOfflineMember", "GetLFGRoleUpdate", "GetMaxBattlefieldID", "GetBattlefieldStatus", "LFGListUtil_GetQuestDescription", "LFGList_ReportListing",
    "LFGList_ReportAdvertisement", "BATTLENET_FONT_COLOR", "FRIENDS_BNET_NAME_COLOR_CODE", "FRIENDS_WOW_NAME_COLOR_CODE", "LFG_LIST_APP_UNEMPOWERED",
    "LFG_LIST_MUST_CHOOSE_SPEC", "LFG_LIST_OFFLINE_MEMBER", "LFG_LIST_MAX_MEMBERS", "LFG_LIST_HIT_MAX_APPLICATIONS", "LFG_LIST_APP_CURRENTLY_APPLYING",
    "CANNOT_DO_THIS_WHILE_LFGLIST_LISTED", "CANNOT_DO_THIS_IN_PVE_QUEUE", "CANNOT_DO_THIS_IN_BATTLEGROUND", "CANNOT_DO_THIS_WITH_LFGLIST_APP",
    "ERR_ACCOUNT_SILENCED", "LFGListApplicationDialog", "GetAverageItemLevel", "RAID_CLASS_COLORS" }

function FW.Record(kind, ...) table.insert(LR.state.calls, { kind = kind, args = { ... } }) end
function FW.Last(kind) for i = #LR.state.calls, 1, -1 do if LR.state.calls[i].kind == kind then return LR.state.calls[i] end end end

-- The game's two boxes, with the scripts its window reads its own fields in.
local function closedBox(kind, name, parent)
    local e = CreateFrame(kind, name, parent)
    local set = e.SetText
    e.SetText = function(self, t)
        if (stub.inSecure or 0) == 0 then error("SetText: this edit box's text can't be set by addon code", 2) end
        return set(self, t)
    end
    e.Instructions = e:CreateFontString(nil, "ARTWORK")
    e.Left = e:CreateTexture(nil, "BACKGROUND")
    return e
end
local function boxes()
    local list = LFGListFrame
    local panel = CreateFrame("Frame", nil, list)
    panel.categoryID, panel.filters = 2, 0
    list.SearchPanel = panel
    local box = closedBox("EditBox", nil, panel)
    box:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -55)
    box:SetSize(228, 18)
    box.clearButton = CreateFrame("Button", nil, box)
    box.clearButton:Hide()
    local function own(what) return function(self) assert(self:GetParent() == panel, what .. ": the game's script ran outside its window") end end
    for _, script in ipairs({ "OnEnterPressed", "OnTextChanged", "OnEditFocusGained", "OnEditFocusLost", "OnTabPressed", "OnArrowPressed" }) do box:SetScript(script, own(script)) end
    panel.SearchBox = box
    local dialog = CreateFrame("Frame", "LFGListApplicationDialog", UIParent)
    dialog:Hide()
    local d = CreateFrame("ScrollFrame", nil, dialog)
    d:SetPoint("BOTTOM", dialog, "BOTTOM", 0, 60)
    d:SetSize(210, 34)
    d.ScrollBar = CreateFrame("Frame", nil, d)
    d.edge = d:CreateTexture(nil, "BACKGROUND")
    d.EditBox = closedBox("EditBox", nil, d)
    d.EditBox:SetWidth(200)
    d.EditBox:SetScript("OnTextChanged", function(self) assert(self:GetParent() == d, "the note left its frame"); S().noteSeen = self:GetText() end)
    dialog.Description = d
    FW.CreationBoxes(closedBox)
end
function FW.Box() return LFGListFrame.SearchPanel.SearchBox end
function FW.Note() return LFGListApplicationDialog.Description.EditBox end
-- Text put in by the player's keys or the game's own code.
function FW.Put(e, text)
    stub.inSecure = (stub.inSecure or 0) + 1
    e:SetText(text)
    stub.inSecure = stub.inSecure - 1
end
function FW.Type(text, e)
    e = e or FW.Box()
    stub.Key(function() e:SetFocus(); FW.Put(e, text) end)
    LR.Settle(3)
end
function FW.Press(script, ...)
    local args, e = { ... }, FW.Box()
    stub.Key(function() e:GetScript(script)(e, unpack(args)) end)
    LR.Settle(3)
end

-- Listing a group (LFGList.lua's EntryCreation). The client reads the name and the details
-- from its own two boxes; the server answers a new listing later: FW.Listed() or
-- FW.Refused(). FW.state.listing is the listing it knows.
function FW.Name() return LFGListFrame.EntryCreation.Name end
function FW.Details() return LFGListCreationDescription.EditBox end
function FW.CreationBoxes(closedBox)
    local page = CreateFrame("Frame", nil, LFGListFrame)
    LFGListFrame.EntryCreation = page
    local name = closedBox("EditBox", nil, page)
    name:SetPoint("TOPLEFT", page, "TOPLEFT", 25, -90)
    name:SetSize(290, 22)
    name.LockButton = CreateFrame("Button", nil, name)
    name.LockButton:Hide()
    for _, script in ipairs({ "OnTextChanged", "OnShow", "OnTabPressed", "OnEnter", "OnMouseDown", "OnEditFocusGained" }) do
        name:SetScript(script, function(self) assert(self:GetParent() == page, "name " .. script .. ": the game's script ran outside its window") end)
    end
    page.Name = name
    local d = CreateFrame("ScrollFrame", "LFGListCreationDescription", page)
    d:SetPoint("TOPLEFT", page, "TOPLEFT", 25, -140)
    d:SetSize(283, 46)
    d.ScrollBar = CreateFrame("Frame", nil, d)
    d.LockButton = CreateFrame("Button", nil, d)
    d.LockButton:Hide()
    d.EditBox = closedBox("EditBox", nil, d)
    d.EditBox:SetWidth(270)
    for _, script in ipairs({ "OnShow", "OnEnter", "OnMouseDown" }) do
        d:SetScript(script, function(self) assert(self:GetParent() == page, "details " .. script .. ": the game's script ran outside its window") end)
    end
end
local function title(act, style) return ACT[act].fullName:gsub(" %b()", "") .. " s" .. (style or 0) end
function FW.Creation(C)
    Enum.LFGEntryVoiceMode = { None = 0, Legacy = 1, Discord = 2, Custom = 3 }
    _G.C_Discord = { IsVoiceEnabled = function() return S().discord ~= false end }
    _G.IsRestrictedAccount = function() return S().trial == true end
    _G.LoadURLIndex = function(i) FW.Record("URL", i) end
    local leads = _G.UnitIsGroupLeader
    _G.UnitIsGroupLeader = function(...) if S().follower then return false end if S().leader then return true end return leads(...) end
    _G.LFGListApplicationViewer_OpenEditMode = function() end
    local info = C.GetActivityInfoTable
    C.GetActivityInfoTable = function(id)
        local out = info(id)
        if out then
            out.shortName = out.shortName or string.match(out.fullName, "%((.-)%)") or out.fullName
            out.orderIndex = out.orderIndex or id
        end
        return out
    end
    local category = C.GetLfgCategoryInfo
    C.GetLfgCategoryInfo = function(id)
        local out = category(id)
        if out then out.autoChooseActivity = id == 1; out.preferCurrentArea = id == 1 end
        return out
    end
    C.GetActivityInfoExpensive = function(id) return id == S().here end
    C.GetOwnedKeystoneActivityAndGroupAndLevel = function(old) if S().key and (old == true) == (S().oldKey == true) then return S().key, ACT[S().key].group, 12 end end
    C.GetKeystoneForActivity = function(id) if S().key == id then return 12 end end
    C.IsPlayerAuthenticatedForLFG = function() return S().auth end
    C.ListingUsesEndgameEditRestrictions = function() return true end
    C.IsPlayerValidForEndgameFieldEdits = function() return S().top end
    C.ValidateRequiredDungeonScore = function(n) return n <= 2541 end
    C.ValidateRequiredPvpRatingForActivity = function(_, n) return n <= 1840 end
    C.ClearCreationTextFields = function() FW.Record("ClearForm"); FW.Put(FW.Name(), ""); FW.Put(FW.Details(), "") end
    C.SetEntryTitle = function(act, group, _, style)
        assert(type(act) == "number" and type(group) == "number", "SetEntryTitle: activity and group")
        if stub.HardwareOnly("C_LFGList.SetEntryTitle()") then FW.Put(FW.Name(), title(act, style)) end
    end
    C.DoesEntryTitleMatchPrebuiltTitle = function(act, _, _, style) return FW.Name():GetText() == title(act, style) end
    C.IsCensoredActiveEntryUnresolved = function() return S().censor ~= nil end
    C.DoesCensoredTextMatch = function(name, note) return S().censor ~= nil and S().censor[1] == name and S().censor[2] == note end
    C.ConfirmCensoredActiveEntry = function() S().censor = nil; FW.Record("Confirm") end
    C.GetActivityIDForQuestID = function(q) return q == 77 and 7 or nil end
    C.HasActiveEntryInfo = function() return S().listing ~= nil or LR.state.listed end
    C.GetActiveEntryInfo = function()
        if not S().listing then return LR.state.listed and { activityIDs = { 1 } } or nil end
        local e = {}
        for k, v in pairs(S().listing) do e[k] = v end
        return e
    end
    C.CopyActiveEntryInfoToCreationFields = function() FW.Put(FW.Name(), S().listing.name); FW.Put(FW.Details(), S().listing.comment) end
    local function known(d)
        assert(type(d.activityIDs[1]) == "number", "activityIDs")
        S().sent = { activityIDs = d.activityIDs, questID = d.questID ~= 0 and d.questID or nil, autoAccept = d.isAutoAccept, isCrossFactionListing = d.isCrossFactionListing,
            privateGroup = d.isPrivateGroup, generalPlaystyle = d.generalPlaystyle, requiredItemLevel = d.requiredItemLevel, requiredDungeonScore = d.requiredDungeonScore,
            requiredPvpRating = d.requiredPvpRating, voiceMode = d.voiceMode, name = FW.Name():GetText(), comment = FW.Details():GetText() }
    end
    C.CreateListing = function(d)
        if not stub.HardwareOnly("C_LFGList.CreateListing()") then return false end
        assert(S().listing == nil, "CreateListing while listed")
        FW.Record("Create", d)
        if S().refuse then return false end
        known(d)
        return true
    end
    C.CreateScenarioListing = function(...)
        if not stub.HardwareOnly("C_LFGList.CreateScenarioListing()") then return false end
        FW.Record("CreateScenario", ...)
        known({ activityIDs = { (...) }, questID = 0 })
        return true
    end
    C.UpdateListing = function(d)
        if not stub.HardwareOnly("C_LFGList.UpdateListing()") then return false end
        FW.Record("Update", d)
        known(d)
        S().listing = S().sent
        stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
        return true
    end
    C.RemoveListing = function()
        if not stub.HardwareOnly("C_LFGList.RemoveListing()") then return end
        FW.Record("Remove")
        S().listing = nil
        LR.state.listed = false
        stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    end
end

-- Signing up for your group (LFGListApplicationViewer). FW.A(id, who, more): who = { {
-- name, class, spec id, item level, "TANK HEALER" (offered), role, { more fields } }, ... },
-- more = status, pending, isNew, order, comment. FW.SignUp(a) is one arriving, FW.Became(id,
-- status) the server's word on one. Names can come later than the sign-up (name = false).
local SPEC = { [1468] = "Preservation", [270] = "Mistweaver", [252] = "Unholy", [260] = "Outlaw", [73] = "Protection" }
function FW.A(id, who, more)
    local a = { id = id, who = who, status = "applied", isNew = false, order = id, comment = "" }
    for k, v in pairs(more or {}) do a[k] = v end
    return a
end
local function applicant(id) for i, a in ipairs(S().applicants) do if a.id == id then return a, i end end end
local function counting(status)
    local n = 0
    for _, a in ipairs(S().applicants) do if a.status == status then n = n + #a.who end end
    return n
end
function FW.Applicants(C)
    local function acts(name, fn)
        C[name] = function(id, ...)
            if not stub.HardwareOnly("C_LFGList." .. name .. "()") then return end
            assert(type(id) == "number" and applicant(id), name .. ": no such applicant")
            FW.Record(name, id, ...)
            fn(applicant(id), ...)
            stub.FireEvent("LFG_LIST_APPLICANT_UPDATED", id)
        end
    end
    C.GetApplicants = function()
        if not S().listing then return {} end
        local out = {}
        for i, a in ipairs(S().applicants) do out[i] = a.id end
        return out
    end
    C.GetApplicantInfo = function(id)
        local a = applicant(id)
        if not a then return nil end
        local hide = S().chat and stub.Secret or function(v) return v end
        return { applicantID = id, applicationStatus = hide(a.status), pendingApplicationStatus = hide(a.pending), numMembers = #a.who, isNew = hide(a.isNew),
            displayOrderID = hide(a.order), comment = hide(a.comment) }
    end
    C.GetApplicantMemberInfo = function(id, i)
        local m = applicant(id).who[i]
        local x = m[7] or {}
        local function offers(role) return string.find(m[5], role, 1, true) ~= nil end
        if m[1] == false then return nil, m[2], nil, 0, 0, 0, offers("TANK"), offers("HEALER"), offers("DAMAGER"), m[6] end
        return m[1], m[2], string.sub(m[2], 1, 1) .. string.lower(string.sub(m[2], 2)), 90, m[4] + 0.7, x.honor or 0, offers("TANK"), offers("HEALER"), offers("DAMAGER"), m[6],
            x.relation, x.score, x.pvpIlvl or 0, x.faction or 1, 1, m[3], x.leaver == true
    end
    C.GetApplicantDungeonScoreForListing = function(id, i, act) assert(type(act) == "number"); return (applicant(id).who[i][7] or {}).here end
    C.GetApplicantBestDungeonScore = function(id, i) return (applicant(id).who[i][7] or {}).best end
    C.GetApplicantPvpRatingInfoForListing = function(id, i, act) return ACT[act].isRatedPvpActivity and (applicant(id).who[i][7] or {}).pvp or nil end
    C.GetApplicantMemberStats = function(id, i) return (applicant(id).who[i][7] or {}).stats or {} end
    C.GetNumApplicants = function() local n = 0 for _, a in ipairs(S().applicants) do if a.status == "applied" then n = n + 1 end end return #S().applicants, n end
    C.GetNumInvitedApplicantMembers = function() return counting("invited") end
    C.GetNumPendingApplicantMembers = function() return counting("applied") end
    C.RefreshApplicants = function() FW.Record("Refresh"); stub.FireEvent("LFG_LIST_APPLICANT_LIST_UPDATED", false, false) end
    C.CanActiveEntryUseAutoAccept = function() return S().canAuto ~= false end
    C.GetGroupLeaverCountsByRole = function() return 0, S().healerLeft or 0, S().leavers or 0 end
    C.RevealCensoredActiveEntry = function() S().listing.censored = false; FW.Record("RevealOwn") end
    acts("InviteApplicant", function(a)
        assert(a.status == "applied", "InviteApplicant: " .. a.status)
        a.status = "invited"
    end)
    acts("DeclineApplicant", function(a) a.status = "declined" end)
    acts("SetApplicantMemberRole", function(a, i, role) assert(string.find(a.who[i][5], role, 1, true), "a role nobody offered"); a.who[i][6] = role end)
    C.RemoveApplicant = function(id)
        FW.Record("RemoveApplicant", id)
        assert(applicant(id).status ~= "applied" and applicant(id).status ~= "invited", "RemoveApplicant: still open")
        table.remove(S().applicants, (select(2, applicant(id))))
        stub.FireEvent("LFG_LIST_APPLICANT_LIST_UPDATED", false, false)
    end
    _G.UnitIsGroupAssistant = function() return S().assistant == true end
    _G.IsInRaid = function() return S().raid == true end
    _G.PlayerUtil = { GetSpecNameBySpecID = function(id) return SPEC[id] end }
    _G.LFGList_ReportApplicant = function(id, name) FW.Record("ReportApplicant", id, name) end
    _G.Ambiguate = function(name) return (string.gsub(name, "%-.*", "")) end
    _G.C_PartyInfo = setmetatable({ ConfirmConvertToRaid = function()
        if stub.HardwareOnly("C_PartyInfo.ConfirmConvertToRaid()") then FW.Record("Raid"); S().raid = true end
    end }, { __index = _G.C_PartyInfo })
    _G.C_FriendList = setmetatable({ AddIgnore = function(name) FW.Record("Ignore", name) end }, { __index = _G.C_FriendList })
    -- The minimap eye: a table of its own that no addon may write in.
    local eye = CreateFrame("Button", nil, UIParent)
    eye.EyeHighlightAnim = { playing = false, Play = function(self) self.playing = true end, Stop = function(self) self.playing = false end }
    _G.QueueStatusButton = eye
end
function FW.SignUp(a, unknown)
    table.insert(S().applicants, a)
    -- The game's window lights the eye, as it is never on screen here: an assistant's once.
    if (S().leader or S().assistant) and not unknown and not S().eyeOnce then
        QueueStatusButton.EyeHighlightAnim:Play()
        S().eyeOnce = not S().leader
    end
    LR.Event("LFG_LIST_APPLICANT_LIST_UPDATED", true, not unknown)
end
function FW.Became(id, status, more)
    local a = applicant(id)
    a.status = status or a.status
    for k, v in pairs(more or {}) do a[k] = v end
    LR.Event("LFG_LIST_APPLICANT_UPDATED", id)
end
function FW.Gone(id)
    table.remove(S().applicants, (select(2, applicant(id))))
    LR.Event("LFG_LIST_APPLICANT_LIST_UPDATED", false, false)
end
FW.LISTING = { activityIDs = { 1 }, name = "Altar of Fangs +12", comment = "", requiredItemLevel = 275, requiredDungeonScore = 2000, requiredPvpRating = 0, voiceMode = 2,
    privateGroup = false, isCrossFactionListing = true, generalPlaystyle = 2, autoAccept = false }
function FW.Mine(more)
    local e = {}
    for k, v in pairs(FW.LISTING) do e[k] = v end
    for k, v in pairs(more or {}) do e[k] = v end
    return e
end
-- The four of the picked mock-up.
function FW.Four()
    local A = FW.A
    local function run(n, name) return { mapScore = 300, finishedSuccess = true, bestLevelIncrement = 1, bestRunLevel = n, mapName = name } end
    return {
        A(1, { { "Ilyndra-Aerie", "EVOKER", 1468, 281, "HEALER DAMAGER", "HEALER", { score = 2702, relation = "friend", here = run(13, "Altar of Fangs"), best = run(14, "Voidscar Arena") } } }, { comment = "I know the skips." }),
        A(2, { { "Sunmei", "MONK", 270, 276, "TANK HEALER", "HEALER", { score = 2310 } }, { "Korvane", "DEATHKNIGHT", 252, 279, "TANK DAMAGER", "DAMAGER", { score = 2455 } } }),
        A(3, { { "Pellan", "ROGUE", 260, 274, "DAMAGER", "DAMAGER", { score = 1920 } } }, { status = "invited" }),
    }
end
function FW.Listed()
    S().listing = S().sent
    LR.Event("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
end
function FW.Refused() LR.Event("LFG_LIST_ENTRY_CREATION_FAILED") end

-- The server's answer: the groups it knows now.
function FW.Answer()
    S().known = {}
    S().results = {}
    for _, g in ipairs(S().groups) do S().known[#S().known + 1] = g; if not g.missed then S().results[#S().results + 1] = g.id end end
    LR.Event("LFG_LIST_SEARCH_RESULTS_RECEIVED")
end
function FW.Update(id, change)
    local g = group(id)
    for k, v in pairs(change or {}) do g[k] = v end
    stub.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED", id)
end
function FW.App(id, status, pending, left, role)
    local old = S().apps[id]
    S().apps[id] = { status, pending, left, role }
    stub.FireEvent("LFG_LIST_APPLICATION_STATUS_UPDATED", id, status, old and old[1] or "none", "")
    stub.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED", id)
    LR.Settle(3)
end
function FW.BossFight(on)
    stub.WrapSecrets()
    stub.SetRestriction("Encounter", on)
    stub.SetRestriction("Chat", on)
end

function FW.world(spec)
    spec = spec or {}
    local base = LR.world(spec)
    return function()
        local had = {}
        for _, name in ipairs(GLOBALS) do had[name] = rawget(_G, name) or false end
        stub.onReset = stub.onReset or {}
        stub.onReset[#stub.onReset + 1] = function() for _, name in ipairs(GLOBALS) do rawset(_G, name, had[name] or nil) end end
        base()
        FW.state = { groups = spec.groups or {}, known = {}, results = {}, apps = spec.apps or {}, friends = spec.friends or {}, bosses = spec.bosses or {},
            can = spec.can or { true, false, true }, filter = spec.filter or { activities = {}, minimumRating = 0 }, languages = spec.languages or {},
            region = spec.region or "US", silenced = spec.silenced == true, key = spec.key, leader = spec.leader, applicants = spec.applicants or {}, assistant = spec.assistant, raid = spec.raid, canAuto = spec.canAuto, chat = spec.chat, leavers = spec.leavers, healerLeft = spec.healerLeft, loading = spec.loading, trial = spec.trial, censor = spec.censor, auth = spec.auth ~= false, top = spec.top ~= false, listing = spec.listing, specRole = spec.specRole or "DAMAGER", score = spec.score }
        LR.queue.roles = spec.roles or { false, false, false, true }
        api(spec)
        _G.GetAverageItemLevel = function() return 25, 25, 25 end
        boxes()
        for id, a in pairs(spec.acts or {}) do
            ACT[id] = a
            NAMES[a.group] = NAMES[a.group] or "Dungeon " .. a.group
        end
        stub.onReset[#stub.onReset + 1] = function() for id in pairs(spec.acts or {}) do ACT[id] = nil end end
    end
end

-- The groups of the picked mock-up, for tools/snap.lua.
function FW.Sample()
    local G = FW.G
    local function g(id, act, name, note, rating, style, who, more)
        local r = { act = act, name = name, comment = note, leaderOverallDungeonScore = rating, generalPlaystyle = style, who = who }
        for k, v in pairs(more or {}) do r[k] = v end
        return G(id, r)
    end
    return FW.world({ apps = { [2] = { "applied", nil, 252 }, [3] = { "applied", nil, 65 } }, can = { true, false, true },
        queue = { queued = { [2747] = true }, since = 252 }, bosses = { [21] = { "Nek'zali the Soulcoiler", "Entombed Sentinels" } }, friends = { [21] = { { "Ilyndra" } } },
        filter = { needsDamage = true, activities = { 11, 12 }, minimumRating = 1900, difficultyMythicPlus = true, generalPlaystyle1 = true, generalPlaystyle2 = true, generalPlaystyle3 = true },
        groups = {
            g(1, 1, "+12 chill, know tactics", "have bl, need heals", 2684, 2, { { "TANK", "DRUID", "Guardian", true }, { "DAMAGER", "SHAMAN", "Elemental" }, { "DAMAGER", "PALADIN", "Retribution" } }, { leaderName = "Vaelira" }),
            g(2, 2, "+14 time or leave", "bl + br needed", 3012, 3, { { "TANK", "DEATHKNIGHT", "Blood", true }, { "HEALER", "PRIEST" }, { "DAMAGER", "EVOKER" } }, { leaderName = "Kordrak", numBNetFriends = 1 }),
            g(3, 1, "+10 vault key", "", 2310, 2, { { "HEALER", "MONK", "", true }, { "DAMAGER", "HUNTER" }, { "DAMAGER", "WARLOCK" } }, { leaderName = "Sunmei", age = 360 }),
            g(4, 2, "+11 first time here", "be nice", 1975, 1, { { "TANK", "DEMONHUNTER", "", true }, { "DAMAGER", "MAGE" } }, { leaderName = "Thessaly", newPlayerFriendly = true }),
            g(5, 1, "+12 two chest pace", "", 2790, 3, { { "TANK", "WARRIOR", "", true }, { "HEALER", "MAGE" }, { "DAMAGER", "WARLOCK" }, { "DAMAGER", "PRIEST" } }, { leaderName = "Brannoc", voiceMode = 2, age = 660 }),
            g(6, 2, "+8 learning run", "", 1410, 1, { { "TANK", "WARRIOR", "", true }, { "HEALER", "DRUID" }, { "DAMAGER", "HUNTER" } }, { leaderName = "Orsolin" }),
            g(7, 1, "x", "x", 0, 1, { { "DAMAGER", "ROGUE", "", true } }, { censored = true, isDelisted = true }),
        } })
end
-- The Raider.IO addon, as far as its public part goes (its public.lua and provider.lua):
-- GetProfile answers nil for a name it doesn't know, a secret one or none, and the same
-- table for the same name. It knows people by "Name-Realm"; a bare word can be read as a unit.
-- people[name] = { score, main, keys = { AOF = 13, KR = -11 (over time) }, raid, mainRaid =
-- { { raid's short name, difficulty (1 to 3), bosses down, { kills per boss } } }, blocked }
local function key(short, name, instance, map, act) return { shortName = short, name = name, keystone_instance = instance, instance_map_id = map, instance_map_ids = { map }, lfd_activity_ids = { act or instance + 1000 } } end
FW.KEYS = { key("KR", "Kings' Rest", 249, 1762), key("TOS", "Temple of Sethraliss", 250, 1877), key("RLP", "Ruby Life Pools", 399, 2521), key("MR", "Murder Row", 587, 2813),
    key("BV", "The Blinding Vale", 584, 2859), key("DON", "Den of Nalorakk", 586, 2825), key("VSA", "Voidscar Arena", 585, 502, 2), key("AOF", "Altar of Fangs", 588, 501, 1) }
for i, d in ipairs(FW.KEYS) do d.index = i end
FW.RAIDS = { VA = { mapId = 600, name = "The Venomous Abyss", shortName = "VA", bossCount = 8, ordinal = 1 }, UOK = { mapId = 3095, name = "The Unbinding of Kith'ix", shortName = "UOK", bossCount = 1, ordinal = 2 } }
function FW.Rio(people)
    local asked, cache = {}, {}
    local function progress(list)
        local out = {}
        for i, p in ipairs(list or {}) do out[i] = { raid = FW.RAIDS[p[1]], difficulty = p[2], progressCount = p[3], killsPerBoss = p[4] } end
        return out
    end
    local function build(p)
        local sorted = {}
        for i, d in ipairs(FW.KEYS) do
            local n = p.keys and p.keys[d.shortName] or 0
            sorted[i] = { dungeon = d, level = math.abs(n), chests = n > 0 and 1 or 0, fractionalTime = n > 0 and 2 or 3 }
        end
        table.sort(sorted, function(a, b) if a.level ~= b.level then return a.level > b.level end return a.dungeon.shortName < b.dungeon.shortName end)
        return { success = true,
            mythicKeystoneProfile = p.keys and { blocked = p.blocked, hasRenderableData = true, currentScore = p.score or 0, sortedDungeons = sorted,
                mplusCurrent = { score = p.score or 0, roles = {} }, mplusMainCurrent = { score = p.main or 0, roles = {} } } or nil,
            raidProfile = p.raid and { progress = progress(p.raid), mainProgress = p.mainRaid and progress(p.mainRaid) or nil } or nil }
    end
    _G.RaiderIO = setmetatable({}, { __metatable = false, __newindex = function() end, __index = function(_, k)
        if k ~= "GetProfile" then return nil end
        return function(name)
            asked[#asked + 1] = name
            if DaylightUI.IsSecret(name) then return end
            if type(name) ~= "string" or not name:find("-", 1, true) then error("Raider.IO was asked for " .. tostring(name)) end
            if not people[name] then return end
            cache[name] = cache[name] or build(people[name])
            return cache[name]
        end
    end })
    return asked
end
-- The mock-up's people.
FW.RIO = {
    ["Vaelira-Aerie"] = { score = 2684, main = 2950, keys = { AOF = 13, KR = 12, TOS = 11, RLP = -11, MR = 12, BV = 12, VSA = 10 }, raid = { { "VA", 2, 6 } } },
    ["Tarrowen-Aerie"] = { raid = { { "VA", 2, 8 }, { "VA", 3, 2 } }, mainRaid = { { "VA", 3, 5 } } },
    ["Ilyndra-Aerie"] = { score = 2702, main = 3120, keys = { AOF = 13, KR = 12, TOS = 12, RLP = -11, MR = 13, BV = 14, VSA = 10 }, raid = { { "VA", 2, 8 }, { "VA", 3, 3 } }, mainRaid = { { "VA", 3, 8 } } },
}
-- mine: as in the mock-up | minesmall: the smallest window | mineover: hidden words, a full group, finished ones
function FW.MineSample(arg)
    local four = FW.Four()
    local spec = { leader = true, listing = FW.Mine(), applicants = four, specRole = "TANK" }
    if arg == "mineover" then
        spec.members, spec.listing = 4, FW.Mine({ censored = true, autoAccept = true })
        four[1].status, four[3].status = "timedout", "inviteaccepted"
        four[1].who[1][7].leaver = true
        four[2].comment = "We heal and hit, both know every skip in here and bring a repair mount for afterwards."
    end
    local world = FW.world(spec)
    return function() world(); if arg == "minerio" then FW.Rio(FW.RIO) end end
end
function FW.ShowMine(DUI, arg)
    local R = DUI.Lfg.Retail
    LR.Key("finder")
    LR.Settle(20)
    stub.Key(function() R.rail.rows.group:Click() end)
    LR.Settle(30)
    if arg == "minesmall" then R.frame:SetSize(R.MIN_W, R.MIN_H); R.frame.goalW = R.MIN_W end
    local page = R.frame.pages.group
    local mine = page.mine
    page:SetSize(R.frame:GetWidth() - DUI.Win.RAIL_INSET - DUI.Win.RAIL_W, R.frame:GetHeight() - DUI.Win.HEADER - 1)
    mine:SetSize(page:GetWidth(), page:GetHeight())
    mine.table:Layout()
    R.Applicants.Fill(mine)
    if arg == "mineover" then R.Applicants.Pick(mine, 2, 1) end
    LR.Settle(30)
    return R.frame
end
-- form: filled in | formsmall: the smallest window | formwhy: what it refuses | formlist: the picker
function FW.FormSample()
    local acts = {}
    for i = 60, 79 do acts[i] = { fullName = "Old place " .. i .. " (Normal)", categoryID = 2, group = i, filters = 6, other = true } end
    return FW.world({ key = 1, acts = acts, specRole = "TANK" })
end
function FW.ShowForm(DUI, arg)
    local R = DUI.Lfg.Retail
    LR.Key("finder")
    LR.Settle(20)
    stub.Key(function() R.rail.rows.group:Click() end)
    LR.Settle(30)
    if arg == "formsmall" then R.frame:SetSize(R.MIN_W, R.MIN_H); R.frame.goalW = R.MIN_W end
    local page = R.frame.pages.group
    page:SetSize(R.frame:GetWidth() - DUI.Win.RAIL_INSET - DUI.Win.RAIL_W, R.frame:GetHeight() - DUI.Win.HEADER - 1)
    R.Form.Fill(page)
    local function put(key, text)
        page.fields[key].box:SetText(text)
        page.fields[key].box:GetScript("OnTextChanged")(page.fields[key].box, true)
    end
    if arg ~= "formwhy" then stub.Key(function() page.styles[2]:Click() end) end
    put("item", arg == "formwhy" and "275" or "25"); put("key", "2000")
    if arg ~= "formwhy" then
        page.fields.voice:Click()
        FW.Put(FW.Name(), "Altar of Fangs +12")
        R.Form.Check(page)
    end
    if arg == "formlist" then page.picker.box:SetSize(420, page:GetHeight() - 61); page.picker.Open(); page.picker.list:Layout() end
    if arg == "formsmall" then stub.Key(function() R.Post.kind = 1; R.Form.Check(page) end) end
    LR.Settle(30)
    return R.frame
end
function FW.Show(DUI, arg)
    local R = DUI.Lfg.Retail
    LR.Key("finder")
    LR.Settle(20)
    if arg == "raidgroups" or arg == "raidrio" then
        local function raid(id, act, name, style, t, h, d, more)
            local who = {}
            for i = 1, t do who[#who + 1] = { "TANK", "WARRIOR", "", i == 1 } end
            for _ = 1, h do who[#who + 1] = { "HEALER", "PRIEST" } end
            for _ = 1, d do who[#who + 1] = { "DAMAGER", "MAGE" } end
            local r = { act = act, name = name, generalPlaystyle = style, who = who }
            for k, v in pairs(more or {}) do r[k] = v end
            return FW.G(id, r)
        end
        S().groups, S().apps = { raid(21, 5, "Heroic full clear", 3, 2, 4, 11, { comment = "Bring flasks, Discord in chat.", leaderName = "Tarrowen", requiredItemLevel = 280, voiceMode = 2, numBNetFriends = 1, age = 840 }),
            raid(22, 5, "Normal fresh, all welcome", 2, 2, 3, 8, { leaderName = "Bellamir" }), raid(23, 6, "Quick one-boss kill", 2, 1, 2, 6, { leaderName = "Rukh" }) }, {}
    end
    stub.Key(function() R.rail.rows[(arg == "raidgroups" or arg == "raidrio") and "find:3" or "find:2"]:Click() end)
    LR.Settle(10)
    local page = R.frame.pages.find
    page:SetSize(R.frame:GetWidth() - DUI.Win.RAIL_INSET - DUI.Win.RAIL_W, R.frame:GetHeight() - DUI.Win.HEADER - 1)
    page.table:Layout()
    FW.Answer()
    if arg ~= "filters" then
        local b = page.table:Row(1)
        b:GetScript("OnClick")(b, "LeftButton")
    end
    -- With Raider.IO: the group its people lead.
    if arg == "findrio" or arg == "raidrio" then
        FW.Rio(FW.RIO)
        FW.Update(page.card.g.id, arg == "raidrio" and { leaderName = "Tarrowen-Aerie" } or { leaderName = "Vaelira-Aerie", act = 1, leaderOverallDungeonScore = 2684 })
    end
    LR.Settle(30)
    return R.frame
end

return FW
