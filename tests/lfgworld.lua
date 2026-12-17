-- The fake game's group finder for the group finder window's tests, as Forever has
-- it (Blizzard_GroupFinder_VanillaStyle, plus what was seen in game):
--   * LFGParentFrame (UIPanelWindows left) holds three pages: LFGListingFrame,
--     LFGBrowseFrame, LFGWhoListFrame. LFGVanilla_ToggleFrame(tab) shows it on
--     that tab (selectedTab), or hides it when that tab already shows. It's made
--     on the first open (ADDON_LOADED "Blizzard_GroupFinder_VanillaStyle").
--   * The note box LFGListingComment.EditBox is the game's secure one. Addon code
--     may not SetText it (SetSecurityDisableSetText); the player types in it, and
--     CreateListing reads it. The game's page grays it out and says why
--     (LFG_AUTHENTICATOR_DESCRIPTION_BOX) for an account without an authenticator
--     (IsPlayerAuthenticatedForLFG false, LFGListingActivityView_OnShow); the player
--     can't type in a grayed box. That the client then drops a note from such an
--     account is a guess (world{ secured = false }).
--   * The game's listing page hears LFG_LIST_ACTIVE_ENTRY_UPDATE(created). A new
--     listing switches the game to its browse tab and searches the listing's
--     activities (LFGParentFrame_SearchActiveEntry).
--   * Search answers a frame later (LFG_LIST_SEARCH_RESULTS_RECEIVED, 0.4 s in
--     game). GetFilteredSearchResults returns the last search's results.
--   * SendWho answers a frame later (WHO_LIST_UPDATE). SetWhoToUi is one switch
--     for the whole client (FriendListDocumentation). A quoted name ('"Mira
--     Dawnsong"') finds that player (LW.PEOPLE and LW.WHO), with or without a
--     "-Realm" after the name: LFG Forever found that in the client. Whether others
--     come with them (a guild or zone holding the same words) is UNKNOWN:
--     world{ whoExtra = rows } adds them. Anything else answers world{ who } or
--     LW.WHO, and a /who typed in chat answers LW.CROWD (or LW.ChatWho's rows).
--     With SetWhoToUi off an answer with no rows goes to chat lines only, no
--     WHO_LIST_UPDATE (seen in game, `/dui lfgprobe whochat`); a big one
--     fires the event (a typed /who opens the window, seen in game). One of 1 to
--     LW.WHO_TO_CHAT rows is UNKNOWN: world{ smallToChat = true } sends it to chat,
--     the default fires the event. world{ whoHold = true } holds every answer until LW.WhoAnswer().
--   * The game's Who list (WhoList.lua LFGWhoListMixin) listens to WHO_LIST_UPDATE
--     from its OnLoad and ends every answer with PanelTemplates_SetTab(LFGParentFrame,
--     3) and ShowUIPanel(LFGParentFrame) when C_SocialUI.IsSystemEnabled() is false
--     (UpdateWhoList; false here, as the window opening in game shows); its page's
--     OnShow/OnHide flip SetWhoToUi.
--     LFGParentFrame's OnShow shows the page of its selectedTab
--     (Blizzard_LFGVanilla_ParentFrame.lua). Taken away with UnregisterEvent, the
--     event isn't delivered.
--   * C_GameRules.IsGameRuleActive(Enum.GameRule.IngameWhoListDisabled): the game's
--     /who does nothing while it's on (SlashCommands.lua). LW.state.rules[rule] = true.
--   * A new listing needs a playstyle (Enum.LFGEntryGeneralPlaystyle 1-4). The
--     game's page keeps List off without one (GROUP_FINDER_PLAYSTYLE_REQUIRED);
--     that the client refuses one without it (LFG_LIST_ENTRY_CREATION_FAILED) is a
--     guess. Results and your listing carry generalPlaystyle.
--
-- LW.world(spec) is stub.Load's "before". A test then plays LW.Toggle(tab),
-- LW.Close(), LW.Type(text) (the player types a note), LW.Group(n, leader), and
-- reads LW.Calls(kind).
local stub = require("stub")

local LW = {}

local function S() return LW.state end
local function record(kind, ...) table.insert(S().calls, { kind = kind, args = { ... } }) end
function LW.Calls(kind)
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
LW.AsGame = asGame

-- Categories and activities as read in game at level 14 (Dungeons, Quests & Zones,
-- Custom), plus a raid out of your level's reach.
LW.CATEGORIES = {
    [2] = { name = "Dungeons", groups = { 285 } },
    [114] = { name = "Raids", groups = { 290 } },
    [116] = { name = "Quests & Zones", groups = { 300 } },
    [120] = { name = "Custom", autoChooseActivity = true, groups = { 0 } },
}
LW.GROUPS = { [285] = { "Dungeons", 20 }, [290] = { "Raids", 30 }, [300] = { "Zones", 10 }, [0] = { "Custom", 1 } }
LW.ACTIVITIES = {
    [798] = { fullName = "Ragefire Chasm", shortName = "", categoryID = 2, groupFinderActivityGroupID = 285, minLevelSuggestion = 13, maxLevelSuggestion = 18, maxNumPlayers = 5, displayType = 1, orderIndex = 0 },
    [799] = { fullName = "Wailing Caverns", shortName = "", categoryID = 2, groupFinderActivityGroupID = 285, minLevelSuggestion = 12, maxLevelSuggestion = 25, maxNumPlayers = 5, displayType = 1, orderIndex = 1 },
    [800] = { fullName = "Scarlet Monastery", shortName = "", categoryID = 2, groupFinderActivityGroupID = 285, minLevelSuggestion = 26, maxLevelSuggestion = 45, maxNumPlayers = 5, displayType = 1, orderIndex = 2 },
    [801] = { fullName = "Upper Blackrock Spire", shortName = "", categoryID = 2, groupFinderActivityGroupID = 285, minLevelSuggestion = 55, maxLevelSuggestion = 60, maxNumPlayers = 10, displayType = 1, orderIndex = 3 },
    [839] = { fullName = "Molten Core", shortName = "", categoryID = 114, groupFinderActivityGroupID = 290, minLevelSuggestion = 60, maxLevelSuggestion = 60, maxNumPlayers = 40, displayType = 2, orderIndex = 0 },
    [950] = { fullName = "The Barrens", shortName = "", categoryID = 116, groupFinderActivityGroupID = 300, minLevelSuggestion = 10, maxLevelSuggestion = 25, maxNumPlayers = 5, displayType = 1, orderIndex = 0 },
    [990] = { fullName = "Custom", shortName = "", categoryID = 120, groupFinderActivityGroupID = 0, minLevelSuggestion = 0, maxLevelSuggestion = 0, maxNumPlayers = 0, displayType = 6, orderIndex = 0 },
}

-- Listings out there: a group of three (tank, healer, damage), and two players alone.
function LW.Sample()
    return {
        { id = 17, activityIDs = { 798 }, age = 26, comment = "need dps", generalPlaystyle = 2,
          members = { { name = "Gorrak Stonefist", classFilename = "WARRIOR", level = 15, assignedRole = "TANK", areaName = "Westfall" },
                      { name = "Mira Dawnsong", classFilename = "PRIEST", level = 14, assignedRole = "HEALER" },
                      { name = "Tuk", classFilename = "HUNTER", level = 15, assignedRole = "DAMAGER" } } },
        { id = 18, activityIDs = { 798 }, age = 1218, comment = "",
          members = { { name = "Ularanu Seachaser", classFilename = "HUNTER", level = 15, assignedRole = "DAMAGER", lfgRoles = { tank = false, healer = false, dps = true } } } },
        { id = 19, activityIDs = { 799 }, age = 40, comment = "heals or dps",
          members = { { name = "Sela", classFilename = "DRUID", level = 16, assignedRole = "HEALER", areaName = "The Barrens", lfgRoles = { tank = true, healer = true, dps = false } } } },
    }
end

LW.WHO = {
    { fullName = "Daemon Process", fullGuildName = "", level = 14, raceStr = "Orc", classStr = "Warlock", area = "Agama'gor", filename = "WARLOCK" },
    { fullName = "Lava Flows", fullGuildName = "Stormcallers", level = 14, raceStr = "Windshaper Skyborne", classStr = "Shaman", area = "Boulder Lode Mine", filename = "SHAMAN" },
}

-- Players online that only a /who by name finds (a whisper's sender). The server
-- sends a name with a realm on the end for some ("-Forever"), and an empty zone
-- for one it can't place.
LW.PEOPLE = {
    { fullName = "Mira Dawnsong", fullGuildName = "", level = 14, raceStr = "Human", classStr = "Priest", area = "Westfall", filename = "PRIEST" },
    { fullName = "Tuk Ironhide-Forever", fullGuildName = "", level = 15, raceStr = "Dwarf", classStr = "Hunter", area = "Loch Modan", filename = "HUNTER" },
    { fullName = "Sela Moonbrook", fullGuildName = "", level = 16, raceStr = "Night Elf", classStr = "Druid", area = "", filename = "DRUID" },
}

-- What a /who typed in chat answers: enough rows that the game shows its Who list
-- rather than chat lines.
LW.CROWD = {}
for i = 1, 6 do
    LW.CROWD[i] = { fullName = "Crowd Member" .. string.char(64 + i), fullGuildName = "", level = 60, raceStr = "Orc",
        classStr = "Warrior", area = "Orgrimmar", filename = "WARRIOR" }
end
LW.WHO_TO_CHAT = 3

local function result(id)
    for _, r in ipairs(S().results) do if r.id == id then return r end end
    return nil
end

local function counts(r)
    local c = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0 }
    for _, m in ipairs(r.members) do c[m.assignedRole] = (c[m.assignedRole] or 0) + 1 end
    c.TANK_REMAINING = math.max(0, 1 - c.TANK)
    c.HEALER_REMAINING = math.max(0, 1 - c.HEALER)
    c.DAMAGER_REMAINING = math.max(0, 3 - c.DAMAGER)
    -- A listing may say what it still wants itself (a ten-player group asking for one more tank).
    for role, n in pairs(r.remaining or {}) do c[role .. "_REMAINING"] = n end
    local lead = r.members[1].lfgRoles or {}
    c.LEADER_ROLE_TANK, c.LEADER_ROLE_HEALER, c.LEADER_ROLE_DAMAGER = lead.tank == true, lead.healer == true, lead.dps == true
    return c
end

local function frame()
    if _G.LFGParentFrame then return _G.LFGParentFrame end
    local p = CreateFrame("Frame", "LFGParentFrame", UIParent)
    p:Hide()
    p.selectedTab = 1
    local listing = CreateFrame("Frame", "LFGListingFrame", p)
    local browse = CreateFrame("Frame", "LFGBrowseFrame", p)
    local who = CreateFrame("Frame", "LFGWhoListFrame", p)
    listing.ActivityView = CreateFrame("Frame", "LFGListingFrameActivityView", listing)
    local comment = CreateFrame("ScrollFrame", "LFGListingComment", listing.ActivityView)
    comment:SetPoint("BOTTOM", listing.ActivityView, "BOTTOM", 0, 150)
    comment:SetSize(394, 47)
    comment.EditBox = CreateFrame("EditBox", nil, comment)
    local set = comment.EditBox.SetText
    comment.EditBox.SetText = function(self, t)   -- SetSecurityDisableSetText: only the game's code may
        if (stub.inSecure or 0) == 0 then error("SetText: this edit box's text can't be set by addon code", 2) end
        return set(self, t)
    end
    comment.EditBox.Instructions = comment.EditBox:CreateFontString(nil, "ARTWORK")
    comment.EditBox.Instructions:SetText(DESCRIPTION_OF_YOUR_GROUP)
    listing.ActivityView.Comment = comment
    p.ListingFrame, p.BrowseFrame, p.WhoFrame = listing, browse, who
    -- The game's listing page (LFGListingMixin:OnEvent): a new listing searches
    -- its activities on the browse tab.
    listing:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
    listing:SetScript("OnEvent", function(_, _, created)
        local e = S().entry
        if e and created then
            asGame(function()
                LW.SetTab(2)
                C_LFGList.Search(LW.ACTIVITIES[e.activityIDs[1]].categoryID, 0, 0, nil, false, nil, e.activityIDs)
            end)
        end
    end)
    who:SetScript("OnShow", function() C_FriendList.SetWhoToUi(true) end)
    who:SetScript("OnHide", function() C_FriendList.SetWhoToUi(false) end)
    -- LFGParentFrameMixin:OnShow: the page of the tab picked last shows.
    p:SetScript("OnShow", function(self) LW.SetTab(self.selectedTab or 1) end)
    -- LFGWhoListMixin: every answer, asked by anyone, turns the window to Who and shows it.
    who:RegisterEvent("WHO_LIST_UPDATE")
    who:SetScript("OnEvent", function()
        if C_SocialUI.IsSystemEnabled() then return end
        asGame(function()
            record("GameWhoList")
            p.selectedTab = 3   -- PanelTemplates_SetTab: only the tab, not the page
            ShowUIPanel(p)
        end)
    end)
    record("Loaded")
    stub.FireEvent("ADDON_LOADED", "Blizzard_GroupFinder_VanillaStyle")
    return p
end

function LW.Load() return frame() end

-- LFGParentFrame_SetActiveTab: the game's pages, one shown at a time.
function LW.SetTab(tab)
    local p = frame()
    p.selectedTab = tab
    p.ListingFrame:SetShown(tab == 1)
    p.BrowseFrame:SetShown(tab == 2)
    p.WhoFrame:SetShown(tab == 3)
end

-- LFGVanilla_ToggleFrame(tab): the key (tab 1), the micro button, the eye.
function LW.Toggle(tab)
    asGame(function()
        local p = frame()
        local pages = { p.ListingFrame, p.BrowseFrame, p.WhoFrame }
        local current = tab and pages[tab] and pages[tab]:IsShown() and tab == p.selectedTab
        if (p:IsShown() and not tab) or (p:IsShown() and current) then
            HideUIPanel(p)
        else
            ShowUIPanel(p)
            LW.SetTab(tab or p.selectedTab)
        end
    end)
end

function LW.Close() asGame(function() HideUIPanel(frame()) end) end

-- /who typed in chat (SlashCommands.lua): the game's own SendWho, origin Chat. Its
-- answer (rows, LW.CROWD by default) comes a frame later, and the game's Who list
-- puts its window on the Who tab and shows it.
-- The client no longer has this chat line (see the report window above).
function LW.ChatLineGone(id) S().goneLines[id] = true end
function LW.Unreportable(on) S().unreportable = on end

function LW.ChatWho(rows, text)
    frame()
    S().chatRows = rows or LW.CROWD
    asGame(function() C_FriendList.SendWho(text or "60", Enum.SocialWhoOrigin.Chat) end)
end

-- Who a /who asks about answers. A quoted name finds that player only, also when
-- the server adds a "-Realm".
local function whoRows(text, origin)
    if origin == Enum.SocialWhoOrigin.Chat then return S().chatRows or LW.CROWD end
    local name = type(text) == "string" and text:match('^"(.*)"$')
    if not name then return S().who or LW.WHO end
    name = name:lower()
    local out = {}
    for _, list in ipairs({ LW.WHO, S().people }) do
        for _, w in ipairs(list) do
            local full = w.fullName:lower()
            if full == name or full:match("^(.-)%-[^%-]*$") == name then out[#out + 1] = w end
        end
    end
    for _, w in ipairs(S().whoExtra or {}) do out[#out + 1] = w end
    return out
end

-- The server's answer arrives: the client's one result list is replaced, then it
-- comes as WHO_LIST_UPDATE, or with SetWhoToUi off as chat lines when it has no rows
-- (or, with world{ smallToChat }, a few).
local function whoAnswer(q)
    S().whoResults = whoRows(q.text, q.origin)
    local n = #S().whoResults
    if not S().whoToUi and (n == 0 or (S().smallToChat and n <= LW.WHO_TO_CHAT)) then
        record("WhoChat", q.text)
        return
    end
    stub.FireEvent("WHO_LIST_UPDATE")
end

-- world{ whoHold = true }: the oldest held answer arrives now.
function LW.WhoAnswer()
    local q = table.remove(S().whoQueue, 1)
    if q then whoAnswer(q) end
    return q ~= nil
end

-- The player types a note into the game's box (a hardware event, in the game's code).
function LW.Type(text)
    local box = frame().ListingFrame.ActivityView.Comment.EditBox
    if not box:IsEnabled() then return end   -- a grayed box takes no typing
    asGame(function() box:SetText(text) end)
end
function LW.Note() return frame().ListingFrame.ActivityView.Comment.EditBox:GetText() end

-- In a group of n (you lead it, or not).
function LW.Group(n, lead)
    S().group = n
    S().lead = lead ~= false
    stub.FireEvent("GROUP_ROSTER_UPDATE")
end

-- The client hands you a group role by itself. Seen in game: Damage for everyone when a
-- group forms (DBM's role check says the same of this client).
function LW.ClientRole(role)
    S().role = role
    stub.FireEvent("PLAYER_ROLES_ASSIGNED")
end

-- A listing out there changes (a member joins, it's delisted).
function LW.Update(id, change)
    local r = result(id)
    for k, v in pairs(change) do r[k] = v end
    stub.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED", id)
end

-- A boss fight starts (on) or ends: the encounter restriction and chat lockdown, as
-- in game. In chat lockdown every listing read reads secret by the game's docs
-- (SecretInChatMessagingLockdown on GetSearchResultInfo and GetSearchResultPlayerInfo),
-- all but the ids GetFilteredSearchResults hands out.
function LW.BossFight(on)
    stub.WrapSecrets()   -- the faked C_LFGList answers secrets like the client's
    stub.SetRestriction("Encounter", on)
    stub.SetRestriction("Chat", on)
end

local original = {}
local function keep(t, name)
    local key = tostring(t) .. name
    if original[key] == nil then original[key] = t[name] or false end
    return original[key] or nil
end

local function filtered(cat)
    local out = {}
    for id, a in pairs(LW.ACTIVITIES) do
        if a.categoryID == cat then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

local function entryInfo()
    local e = S().entry
    if not e then return nil end
    return { activityIDs = { unpack(e.activityIDs) }, comment = e.comment, newPlayerFriendly = e.newPlayerFriendly,
        generalPlaystyle = e.generalPlaystyle, voiceMode = e.voiceMode or 0, duration = 1800 }
end

local function setEntry(t, created)
    local style = (t.generalPlaystyle and t.generalPlaystyle ~= 0) and t.generalPlaystyle or (S().entry and S().entry.generalPlaystyle)
    S().entry = { activityIDs = { unpack(t.activityIDs) }, comment = S().secured and LW.Note() or "", newPlayerFriendly = t.newPlayerFriendly == true, generalPlaystyle = style,
        voiceMode = t.voiceMode or 0 }
    local me = { id = 99, activityIDs = S().entry.activityIDs, age = 0, comment = S().entry.comment, hasSelf = true, generalPlaystyle = style,
        members = { { name = "Sunwalker", classFilename = "SHAMAN", level = 14, assignedRole = "DAMAGER", lfgRoles = S().roles } } }
    for i, r in ipairs(S().results) do if r.id == 99 then table.remove(S().results, i); break end end
    -- lag: the server's search hasn't caught up with a listing made a moment ago.
    if not S().lag then table.insert(S().results, me) end
    C_Timer.After(0, function()
        stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", created)
        -- The game's own listing page on a new listing (LFGParentFrame_SearchActiveEntry
        -- in Blizzard_LFGVanilla_Browse.lua): its untainted code searches only your
        -- listing's activities (SetSelectedSearchActivities, then LFGBrowse_DoSearch).
        if created then
            local a = LW.ACTIVITIES[S().entry.activityIDs[1]]
            record("GameSearch", a and a.categoryID, S().entry.activityIDs)
            S().searched = { cat = a and a.categoryID, acts = { unpack(S().entry.activityIDs) } }
            C_Timer.After(0, function() stub.FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED") end)
        end
    end)
    return true
end

-- The game's own Browse search (LFGBrowse_DoSearch, Blizzard_LFGVanilla_Browse.lua) on a
-- click of its own button: with nothing ticked it reads the level switch through
-- LFGUtil_GetFilteredActivities, from the CVar cache. A tainted slot taints the rest of
-- the click, and C_LFGList.Search (HasRestrictions) is then refused.
function LW.GameBrowseSearch(cat)
    local cache = CVarCallbackRegistry.cvarValueCache
    local secure, by = issecurevariable(cache, "disableSuggestedLevelActivityFilter")
    if not secure then
        stub.errors[#stub.errors + 1] = "ADDON_ACTION_BLOCKED: " .. tostring(by) .. " tainted C_LFGList.Search (the level switch's cached value)"
        return false
    end
    asGame(function()
        record("GameSearch", cat, filtered(cat))
        S().searched = { cat = cat }
    end)
    return true
end

-- The game's older dungeon list, by id: { name, type, subtype, minimum, maximum, recommended,
-- recommended minimum, recommended maximum }, as GetLFGDungeonInfo returns them. An id with
-- no instance returns nothing, like the game's.
LW.DUNGEONS = {}

local function install()
    _G.GetLFGDungeonInfo = function(id)
        local d = LW.DUNGEONS[id]
        if d then return unpack(d, 1, 8) end
    end
    _G.ShowUIPanel = function(f) record("ShowUIPanel", f:GetName()); f:Show() end
    _G.HideUIPanel = function(f) record("HideUIPanel", f:GetName()); f:Hide() end
    _G.GetRealZoneText = function() return "Barrens" end
    -- The player's level and group are the test's only while it sets them
    -- (LW.Group); otherwise they're the world's (the hostile sweep's battleground).
    local level, inGroup, members, leader = keep(_G, "UnitLevel"), keep(_G, "IsInGroup"), keep(_G, "GetNumGroupMembers"), keep(_G, "UnitIsGroupLeader")
    _G.UnitLevel = function(u)
        if u == "player" and S().level then return S().level end
        return level and level(u) or 1
    end
    _G.LE_PARTY_CATEGORY_HOME = 1
    _G.UnitGetAvailableRoles = function() return false, true, true end   -- a shaman's class roles
    _G.IsInGroup = function(cat, ...)
        if S().instanceGroup then return cat ~= LE_PARTY_CATEGORY_HOME end
        if S().group then return S().group > 1 end
        return inGroup and inGroup(cat, ...) or false
    end
    _G.GetNumGroupMembers = function(...)
        if S().group then return S().group end
        return members and members(...) or 0
    end
    _G.UnitIsGroupLeader = function(u, ...)
        if S().group then return u == "player" and S().group > 1 and S().lead end
        return leader and leader(u, ...) or false
    end
    _G.UnitIsGroupAssistant = _G.UnitIsGroupAssistant or function() return false end
    -- Your role in a group. The game's listing page menu calls UnitSetRole and the game
    -- answers with the event. No click needed: DBM sets it from a timer after a group
    -- forms, out of combat only (HasRestrictions in the docs).
    _G.UnitGroupRolesAssigned = function(u) return u == "player" and S().role or "NONE" end
    _G.UnitSetRole = function(u, role)
        if InCombatLockdown() then return false end
        record("UnitSetRole", u, role)
        S().role = role
        stub.FireEvent("PLAYER_ROLES_ASSIGNED")
        return true
    end
    local cvar = keep(_G, "GetCVarBool")
    _G.GetCVarBool = function(k)
        if S().cvars[k] ~= nil then return S().cvars[k] == "1" end
        return cvar and cvar(k) or false
    end
    -- The game's voice chat: its words, Discord on, the voice channel you are in (none, Discord's
    -- or Legacy's) and the voiceProvider setting its page writes (read in game: 1 after List me
    -- with Discord, 0 with Legacy).
    Enum.VoiceProviderID = Enum.VoiceProviderID or { Legacy = 0, Discord = 1 }
    _G.C_VoiceChat = { GetActiveChannelID = function() return S().channel and 7 or nil end,
        GetActiveVoiceProviderID = function()
            return S().channel == "discord" and Enum.VoiceProviderID.Discord or Enum.VoiceProviderID.Legacy
        end }
    Enum.LFGEntryVoiceMode = Enum.LFGEntryVoiceMode or { None = 0, Legacy = 1, Discord = 2, Custom = 3 }
    _G.VOICE_CHAT = "Voice Chat"
    _G.VOICE_CHAT_MODE_NONE, _G.VOICE_CHAT_MODE_DISCORD = "None", "Discord"
    _G.VOICE_CHAT_MODE_LEGACY, _G.VOICE_CHAT_MODE_CUSTOM = "Voice chat (Legacy)", "Other"
    _G.C_Discord = { IsVoiceEnabled = function() return S().discord ~= false end }
    _G.GetCVar = function(k) return S().cvars[k] or "0" end
    -- The client tells everyone a CVar changed (CVAR_UPDATE, name and value). The game's
    -- CVarCallbackRegistry (CvarUtil.lua) keeps the finder's level switch in its cache
    -- (Blizzard_LFGVanilla_ParentFrame.lua: SetCVarCachable) and stores the new value
    -- in the event without checking issecure(): written from add-on code, the slot
    -- stays tainted, and every later read by the game's finder runs tainted.
    local cache = {}
    _G.CVarCallbackRegistry = { cvarValueCache = cache, cachable = { disableSuggestedLevelActivityFilter = true } }
    -- Its readers, as CvarUtil.lua's: other code loaded with this world (the action
    -- buttons' countdown switch) reads through them.
    function CVarCallbackRegistry:GetCVarValue(k)
        local v = self.cvarValueCache[k]
        if v == nil then v = S().cvars[k] end
        return v
    end
    function CVarCallbackRegistry:GetCVarValueBool(k)
        local v = self:GetCVarValue(k)
        return v ~= nil and v ~= "0"
    end
    _G.SetCVar = function(k, v)
        S().cvars[k] = tostring(v == true and "1" or v == false and "0" or v)
        if CVarCallbackRegistry.cachable[k] then
            cache[k] = S().cvars[k]
            stub.Mark(cache, k, (stub.inSecure or 0) == 0 and "DaylightUI" or nil)
        end
        stub.FireEvent("CVAR_UPDATE", k, S().cvars[k])
    end
    -- The game's playstyle words (GlobalStrings, as the dropdown shows them in game).
    _G.GROUP_FINDER_PLAYSTYLE_REQUIRED = "Select Playstyle (required)"
    _G.GROUP_FINDER_GENERAL_PLAYSTYLE1, _G.GROUP_FINDER_GENERAL_PLAYSTYLE2 = "Learning", "Relaxed"
    _G.GROUP_FINDER_GENERAL_PLAYSTYLE3, _G.GROUP_FINDER_GENERAL_PLAYSTYLE4 = "Competitive", "Carry Offered"
    _G.DESCRIPTION_OF_YOUR_GROUP = "Write a description of your group."
    _G.DESCRIPTION_OF_YOUR_GROUP_MANDATORY = "Write a description of your group (required)."
    _G.LFG_AUTHENTICATOR_DESCRIPTION_BOX = "Attach an Authenticator to your account to write a description."
    _G.CreateAtlasMarkup = function(atlas, w, h) return "|A:" .. atlas .. ":" .. (h or 0) .. ":" .. (w or 0) .. "|a" end
    _G.ChatFrameUtil = { SendTell = function(name) record("SendTell", name) end }
    _G.C_PartyInfo = _G.C_PartyInfo or {}
    C_PartyInfo.InviteUnit = function(name) record("InviteUnit", name) end
    _G.C_LFGInfo = { CanPlayerUsePremadeGroup = function() return true end }
    _G.C_LFGListRoles = {
        GetRoles = function() local r = S().roles; return { tank = r.tank, healer = r.healer, dps = r.dps } end,
        GetSavedRoles = function() local r = S().roles; return { tank = r.tank, healer = r.healer, dps = r.dps } end,
        -- The game's rule: LFG_LIST_ROLE_UPDATE is synchronous, and false means not taken.
        SetRoles = function(t)
            record("SetRoles", t)
            if S().rolesRefused then return false end
            S().roles = { tank = t.tank == true, healer = t.healer == true, dps = t.dps == true }
            stub.FireEvent("LFG_LIST_ROLE_UPDATE")
            return true
        end,
    }
    _G.C_LFGList = {
        GetPremadeGroupFinderStyle = function() return 2 end,
        IsPremadeGroupFinderEnabled = function() return true end,
        GetAvailableCategories = function() return { 2, 114, 116, 120 } end,
        GetLfgCategoryInfo = function(id)
            local c = LW.CATEGORIES[id]
            return c and { name = c.name, autoChooseActivity = c.autoChooseActivity == true, separateRecommended = false } or nil
        end,
        GetAvailableActivityGroups = function(cat) local c = LW.CATEGORIES[cat]; return c and { unpack(c.groups) } or {} end,
        GetActivityGroupInfo = function(gid) local g = LW.GROUPS[gid]; if g then return g[1], g[2] end end,
        GetAvailableActivities = function(cat) return filtered(cat) end,
        GetActivityInfoTable = function(id) local a = LW.ACTIVITIES[id]; if not a then return nil end; local t = {}; for k, v in pairs(a) do t[k] = v end; return t end,
        IsPlayerAuthenticatedForLFG = function() return S().secured end,
        -- What your spec does (the dungeon finder grays the rest). The listing
        -- page never asks it, so a warrior in Arms can still list as a tank.
        GetAvailableRoles = function() return false, false, true end,
        HasActiveEntryInfo = function() return S().entry ~= nil end,
        GetActiveEntryInfo = entryInfo,
        -- HasRestrictions: a guess that they need a click or a key like retail's
        -- (in game they were only tried from a typed command).
        CreateListing = function(t)
            if not stub.HardwareOnly("C_LFGList.CreateListing") then return false end
            record("CreateListing", t)
            local style = t.generalPlaystyle
            if type(style) ~= "number" or style < 1 or style > 4 then
                C_Timer.After(0, function() stub.FireEvent("LFG_LIST_ENTRY_CREATION_FAILED") end)
                return false
            end
            return setEntry(t, true)
        end,
        UpdateListing = function(t)
            if not stub.HardwareOnly("C_LFGList.UpdateListing") then return false end
            record("UpdateListing", t); return setEntry(t, false)
        end,
        RemoveListing = function()
            record("RemoveListing")
            S().entry = nil
            for i, r in ipairs(S().results) do if r.id == 99 then r.isDelisted = true end end
            C_Timer.After(0, function() stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE") end)
        end,
        Search = function(cat, filter, preferred, lang, cross, adv, acts)
            if not stub.HardwareOnly("C_LFGList.Search") then return end
            record("Search", cat, acts, lang)
            S().searched = { cat = cat, acts = acts }
            if not S().silentSearch then C_Timer.After(0, function() stub.FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED") end) end
        end,
        -- The game's languages, as its own menu reads them (LFGList.lua,
        -- LFGListSearchPanel_SetupLanguageFilter): a list of locale codes, and a set of
        -- the ones always searched (shown ticked and locked).
        GetAvailableLanguageSearchFilter = function() return { unpack(S().languages) } end,
        GetDefaultLanguageSearchFilter = function()
            local out = {}
            for k, v in pairs(S().defaultLanguages) do out[k] = v end
            return out
        end,
        GetFilteredSearchResults = function()
            local q = S().searched
            local ids = {}
            if q then
                for _, r in ipairs(S().results) do
                    local a = LW.ACTIVITIES[r.activityIDs[1]]
                    local want = not q.acts or #q.acts == 0
                    for _, id in ipairs(q.acts or {}) do if id == r.activityIDs[1] then want = true end end
                    if a.categoryID == q.cat and want then ids[#ids + 1] = r.id end
                end
            end
            return #ids, ids
        end,
        GetSearchResultInfo = function(id)
            local r = result(id)
            if not r then return nil end
            local lead = r.members[1]
            return { searchResultID = id, activityIDs = { unpack(r.activityIDs) }, leaderName = lead.name, comment = r.comment,
                numMembers = #r.members, age = r.age, isDelisted = r.isDelisted == true, hasSelf = r.hasSelf == true,
                newPlayerFriendly = r.newPlayerFriendly == true, generalPlaystyle = r.generalPlaystyle, voiceMode = 0 }
        end,
        GetSearchResultMemberCounts = function(id) local r = result(id); return r and counts(r) or nil end,
        GetSearchResultPlayerInfo = function(id, i)
            local r = result(id)
            local m = r and r.members[i]
            if not m then return nil end
            return { name = m.name, level = m.level, areaName = m.areaName, classFilename = m.classFilename, assignedRole = m.assignedRole,
                lfgRoles = m.lfgRoles or { tank = false, healer = false, dps = false }, isLeader = i == 1 }
        end,
        GetSearchResultEncounterInfo = function() return nil end,
        ClearCreationTextFields = function() record("ClearCreationTextFields") end,
        RequestAvailableActivities = function() end,
    }
    local who = keep(_G, "C_FriendList")
    _G.C_FriendList = setmetatable({
        SendWho = function(text, origin, filters)
            if issecretvalue(text) then error("SendWho: secret argument", 2) end
            if not stub.HardwareOnly("C_FriendList.SendWho") then return end
            record("SendWho", text, origin, filters)
            if S().silentWho then return end
            local q = { text = text, origin = origin }
            if S().whoHold then table.insert(S().whoQueue, q); return end
            C_Timer.After(0, function() whoAnswer(q) end)
        end,
        GetNumWhoResults = function() return #S().whoResults, #S().whoResults end,
        -- The game's own race filter list (what its who page's race menu shows).
        GetWhoRaceFilters = function()
            return { { name = "Orc", ID = 2 }, { name = "Night Elf", ID = 4 }, { name = "Human", ID = 1 } }
        end,
        GetWhoInfo = function(i) return S().whoResults[i] end,
        SetWhoToUi = function(on) record("SetWhoToUi", on); S().whoToUi = on end,
        -- Sorts the client's one list and answers with WHO_LIST_UPDATE (seen in game,
        -- `/dui lfgprobe whosort`; the game's own Sort menu relies on it:
        -- WhoList.lua InitSortOptions calls only SortWho).
        SortWho = function(mode, up)
            if issecretvalue(mode) then error("SortWho: secret argument", 2) end
            record("SortWho", mode, up)
            local key = { name = "fullName", class = "classStr", level = "level" }
            local field = key[mode]
            if not field then return end
            local list = {}
            for i, w in ipairs(S().whoResults) do list[i] = w end
            table.sort(list, function(a, b)
                if a[field] == b[field] then return a.fullName < b.fullName end
                if up == false then return a[field] > b[field] end
                return a[field] < b[field]
            end)
            S().whoResults = list
            stub.FireEvent("WHO_LIST_UPDATE")
        end,
    }, { __index = who or nil })
    local social = keep(_G, "C_SocialUI")
    _G.C_SocialUI = setmetatable({ IsSystemEnabled = function() return false end }, { __index = social or nil })
    Enum.SocialWhoOrigin = Enum.SocialWhoOrigin or { Unknown = 0, Social = 1, Chat = 2, Item = 3 }
    -- The game's world map (zones for Who's zone filter) and its classes.
    Enum.UIMapType = Enum.UIMapType or { Cosmic = 0, World = 1, Continent = 2, Zone = 3 }
    _G.C_Map = _G.C_Map or {}
    local maps = {
        [947] = { { mapID = 1414, name = "Kalimdor", mapType = 2 }, { mapID = 1415, name = "Eastern Kingdoms", mapType = 2 },
                  { mapID = 1500, name = "Zephras", mapType = 3 } },
        [1414] = { { mapID = 1411, name = "Durotar", mapType = 3 }, { mapID = 1454, name = "Orgrimmar", mapType = 3 } },
        [1415] = { { mapID = 1429, name = "Elwynn Forest", mapType = 3 } },
    }
    C_Map.GetMapChildrenInfo = function(id, kind)
        local out = {}
        for _, m in ipairs(maps[id] or {}) do if kind == nil or m.mapType == kind then out[#out + 1] = m end end
        return out
    end
    _G.C_CreatureInfo = _G.C_CreatureInfo or {}
    local classes = { [1] = { "Warrior", "WARRIOR" }, [8] = { "Mage", "MAGE" }, [9] = { "Warlock", "WARLOCK" } }
    C_CreatureInfo.GetClassInfo = function(id)
        local c = classes[id]
        return c and { className = c[1], classFile = c[2], classID = id } or nil
    end
    -- The classes the game's own who filter lists; 3 is one the client has no info for.
    _G.C_SpecializationInfo = _G.C_SpecializationInfo or {}
    C_SpecializationInfo.GetAllClassIDs = function() return { 1, 3, 8, 9 } end
    -- The game's report window. A chat line's player location (PlayerLocation.lua
    -- CreateFromChatLineID) or a character's (CreateFromGUID); ReportType numbers from
    -- ReportSystemConstantsDocumentation. When the client stops counting a chat line as
    -- valid (C_ChatInfo.IsValidChatLine) is UNKNOWN: LW.ChatLineGone(id) drops one.
    Enum.ReportType = Enum.ReportType or {}
    Enum.ReportType.Chat, Enum.ReportType.Friend = 0, 8
    _G.PlayerLocation = {
        CreateFromChatLineID = function(_, id) return { chatLineID = id } end,
        CreateFromGUID = function(_, guid) return { guid = guid } end,
    }
    _G.C_ReportSystem = { CanReportPlayer = function(loc)
        if issecretvalue(loc) or type(loc) ~= "table" then error("CanReportPlayer: bad location") end
        return not S().unreportable
    end }
    _G.ReportInfo = { CreateReportInfoFromType = function(_, t) return { reportType = t } end }
    _G.ReportFrame = { InitiateReport = function(_, info, name, loc, bnet) record("Report", info.reportType, name, loc, bnet) end }
    local chat = keep(_G, "C_ChatInfo")
    _G.C_ChatInfo = setmetatable({ IsValidChatLine = function(id)
        if issecretvalue(id) then error("IsValidChatLine: secret") end
        return type(id) == "number" and not S().goneLines[id]
    end }, { __index = chat or nil })
    -- The game's rules (C_GameRules): the world's own for the Who list's switch, the
    -- rest passed on. The rule's number is made up; only its name is the game's.
    Enum.GameRule = Enum.GameRule or {}
    Enum.GameRule.IngameWhoListDisabled = Enum.GameRule.IngameWhoListDisabled or 9001
    local rules = keep(_G, "C_GameRules")
    _G.C_GameRules = setmetatable({
        IsGameRuleActive = function(rule)
            if issecretvalue(rule) then error("IsGameRuleActive: secret argument", 2) end
            if S().rules[rule] ~= nil then return S().rules[rule] == true end
            return rules and rules.IsGameRuleActive and rules.IsGameRuleActive(rule) or false
        end,
    }, { __index = rules or nil })
end

-- spec: results (default LW.Sample()), level (14), roles, enabled (the module's
-- switch, default true here since the tests are about Daylight UI's window), lag (a
-- search right after you list leaves your listing out), secured (false: an account
-- without an authenticator), discord (false: the game has Discord voice off), channel (the voice
-- channel you are in: "discord" or "legacy", none by default), languages and
-- defaultLanguages (the search's language lists; your own alone by default).
function LW.world(spec)
    spec = spec or {}
    return function()
        LW.DUNGEONS = {}
        LW.state = { calls = {}, results = spec.results or LW.Sample(), level = (spec.level == nil) and 14 or (spec.level or nil),
            roles = spec.roles or { tank = false, healer = false, dps = true }, cvars = {}, lag = spec.lag == true,
            secured = spec.secured ~= false, discord = spec.discord, channel = spec.channel,
            goneLines = {}, whoResults = spec.who or LW.WHO, who = spec.who, whoExtra = spec.whoExtra, smallToChat = spec.smallToChat == true,
            people = spec.people or LW.PEOPLE, whoHold = spec.whoHold == true, whoQueue = {}, rules = {},
            languages = spec.languages or { "enUS" }, defaultLanguages = spec.defaultLanguages or { enUS = true } }
        _G.LFGParentFrame, _G.LFGListingFrame, _G.LFGBrowseFrame, _G.LFGWhoListFrame, _G.LFGListingComment = nil, nil, nil, nil, nil
        install()
        DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { GroupFinder = { enabled = spec.enabled ~= false } } } } }
    end
end

return LW
