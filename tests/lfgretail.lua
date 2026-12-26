-- Retail's group finder for the tests, on the game's own PVEFrame.lua: its keys, its
-- pages and what decides whether a key opens, switches or closes.
--
-- LR.world(spec) is stub.Load's "before", with stub.Load({ game = "retail" }). spec:
--   level (90), max (90), season (false: Mythic+ is between seasons), remix, scenarios,
--   starter (a new player in the game's tutorial), fresh (never saw premade groups),
--   plunder (the event is on), locked = { lfd | lfr | premade | rated | training |
--   scenario | finder = reason }, listed, members, enabled (true: Daylight UI's window),
--   queue = { ... } (the dungeon queue, tests/lfgqueue.lua: LR.queue is its state),
--   pvp = { ... } (tests/lfgpvp.lua: LR.pvp is its state), event = { ... }
--   (Plunderstorm, tests/lfgplunder.lua: LR.plunder is its state), keys = { ... }
--   (Mythic+, tests/lfgkeys.lua: LR.keys is its state).
-- A test then plays LR.Key("finder" | "dungeons" | "pvp"), LR.Event(name, ...), and the
-- functions the game's own buttons call (LR.Call(name, ...)).
--
-- What the client does with an addon's calls here (tried in game):
--   * JoinLFG, SetLFGRoles, Search, CreateListing, RemoveListing, SetPVPRoles and
--     JoinSkirmish work from a click. RemoveListing from a timer is blocked.
--   * JoinBattlefield, JoinRatedSoloShuffle, JoinRatedBGBlitz and JoinArena are for the
--     game's own code alone; a secure press on the game's hidden button is that.
--   * A listing alone puts you in a group of one: IsInGroup() is true, one member.
local stub = require("stub")
local Blizz = require("blizzard")
local QW = require("lfgqueue")
local PW = require("lfgpvp")
local EW = require("lfgplunder")
local KW = require("lfgkeys")
local TW = require("lfgtalk")

local LR = {}

LR.CATEGORIES = {
    { 1, "Questing", 4 }, { 2, "Dungeons", 4 }, { 3, "Raids", 4, split = true }, { 121, "Delves", 4 }, { 6, "Custom", 12 },
    { 4, "Arenas", 8 }, { 8, "Battlegrounds", 8 }, { 9, "Rated Battlegrounds", 8 },
}
LR.PAGES = {
    GroupFinderFrame = { "LFDParentFrame", "ScenarioFinderFrame", "RaidFinderFrame", "LFGListPVEStub" },
    PVPUIFrame = { "HonorFrame", "ConquestFrame", "LFGListPVPStub", "TrainingGroundsFrame", "PlunderstormFrame" },
}
-- The globals the game's file writes that others call, and hooks sit on.
local SHARED = { "PVEFrame_ToggleFrame", "PVEFrame_ShowFrame", "ToggleLFDParentFrame", "GroupFinderFrame_ShowGroupFrame",
    "PVEFrame_TabOnClick" }
local BASE = { "PVEFrame", "PVEFrameLeftInset", "GroupFinderFrame", "PVPUIFrame", "PVPQueueFrame", "ChallengesFrame", "LFGListFrame",
    "ToggleGroupFinderFrame", "TogglePVPUI", "LFGListUtil_OpenBestWindow", "LFGListUtil_FindQuestGroup", "LFGListUtil_FindScenarioGroup",
    "LFGListFrame_BeginFindQuestGroup", "LFGListFrame_BeginFindScenarioGroup", "C_PvP", "C_LFGInfo", "C_LFGList", "C_MythicPlus",
    "C_GameRules", "C_LobbyMatchmakerInfo", "GameRulesUtil", "TimerunningUtil", "PlayerIsTimerunning", "GetMaxLevelForPlayerExpansion",
    "GetNumGroupMembers", "IsInGroup", "UnitLevel", "Kiosk", "JoinArena", "JoinRatedSoloShuffle", "JoinSkirmish",
    "HonorFrameSpecificList_FindAndSelectBattleground", "LFDMicroButton", "PVPUI_LoadUI", "ChallengeMode_LoadUI", "UnitFactionGroup", "HideUIPanel", "ShowUIPanel", "SCENARIOS_PVEFRAME",
    "RAID_FINDER_PVEFRAME", "MYTHIC_PLUS_TAB_DISABLE_TEXT", "GROUP_FINDER", "WOWLABS_SUB_REQUIRED", "FEATURE_NOT_YET_AVAILABLE",
    "IsTrialAccount", "IsVeteranTrialAccount", "SetPVPRoles", "C_CVar", "C_PlayerInfo", "LFG_LIST_TUTORIAL_ALERT", "EXPANSION_LEVEL" }

local function S() return LR.state end
local function record(kind, ...) table.insert(S().calls, { kind = kind, args = { ... } }) end
function LR.Calls(kind)
    local n = 0
    for _, c in ipairs(S().calls) do if c.kind == kind then n = n + 1 end end
    return n
end

local function can(key) return function() local why = S().locked[key]; return why == nil, why or "" end end

local function frame(name, parent)
    local f = CreateFrame("Frame", name, parent)
    f:SetSize(563, 428)
    f:Hide()
    return f
end

-- Selecting a page of the PvP panel (Blizzard_PVPUI.lua, PVPQueueFrame_ShowFrame).
local function pvpPage(f)
    f = f or PVPQueueFrame.selection or HonorFrame
    for _, name in ipairs(LR.PAGES.PVPUIFrame) do _G[name]:SetShown(_G[name] == f) end
    PVPQueueFrame.selection = f
    PVEFrame:SetWidth(740)
end

local function loadPvp()
    if _G.PVPUIFrame then return true end
    local f = frame("PVPUIFrame", PVEFrame)
    _G.PVPQueueFrame = frame("PVPQueueFrame", f)
    for _, name in ipairs(LR.PAGES.PVPUIFrame) do if not _G[name] then frame(name, PVPQueueFrame) end end
    f.getSelection = function() return PVPQueueFrame.selection end
    f.update = function(_, sel) pvpPage(sel) end
    HonorFrame.BonusFrame = {}
    PW.Page(LR)
    EW.Page(LR)
    pvpPage(HonorFrame)
    stub.FireEvent("ADDON_LOADED", "Blizzard_PVPUI")
    return true
end

local function api()
    _G.Enum = _G.Enum or {}
    Enum.LFGListFilter = { Recommended = 1, NotRecommended = 2, PvE = 4, PvP = 8, Timerunning = 16, CurrentExpansion = 32, CurrentSeason = 64, NotCurrentSeason = 128 }
    Enum.LFGListDisplayType = { RoleCount = 0, RoleEnumerate = 1, ClassEnumerate = 2, HideAll = 3, PlayerCount = 4, Comment = 5 }
    Enum.PremadeGroupFinderStyle = { Disabled = 0, Mainline = 1, Vanilla = 2 }
    Enum.EventRealmQueues = { None = 0, PlunderstormSolo = 1 }
    _G.C_LFGInfo = { CanPlayerUseGroupFinder = can("finder"), CanPlayerUseLFD = can("lfd"), CanPlayerUseLFR = can("lfr"),
        CanPlayerUsePremadeGroup = can("premade"), CanPlayerUseScenarioFinder = can("scenario"), CanPlayerUsePVP = can("pvp") }
    _G.C_PvP = { CanPlayerUseRatedPVPUI = can("rated"), CanPlayerUseTrainingGroundsUI = can("training"),
        JoinBattlefield = function() if stub.SecureOnly("C_PvP.JoinBattlefield()") then record("JoinBattlefield") end end,
        JoinRatedBGBlitz = function() if stub.SecureOnly("C_PvP.JoinRatedBGBlitz()") then record("JoinRatedBGBlitz") end end }
    _G.JoinArena = function() if stub.SecureOnly("JoinArena()") then record("JoinArena") end end
    _G.JoinRatedSoloShuffle = function() if stub.SecureOnly("JoinRatedSoloShuffle()") then record("JoinRatedSoloShuffle") end end
    _G.JoinSkirmish = function() if stub.HardwareOnly("JoinSkirmish()") then record("JoinSkirmish") end end
    _G.SetPVPRoles = function(...) record("SetPVPRoles", ...) end
    _G.C_MythicPlus = { IsMythicPlusActive = function() return S().season end }
    _G.C_GameRules = setmetatable({ GetCurrentEventRealmQueues = function() return S().plunder and 1 or 0 end }, { __index = _G.C_GameRules })
    _G.C_LobbyMatchmakerInfo = { GetQueueFromMainlineEnabled = function() return S().plunder end }
    _G.GameRulesUtil = { ScenariosEnabled = function() return S().scenarios end }
    _G.PlayerIsTimerunning = function() return S().remix end
    _G.TimerunningUtil = { TimerunningEnabledForPlayer = PlayerIsTimerunning }
    _G.GetMaxLevelForPlayerExpansion = function() return S().max end
    local level = _G.UnitLevel
    _G.UnitLevel = function(u) if u == "player" then return S().level end return level(u) end
    _G.UnitFactionGroup = function() return "Alliance" end
    _G.IsTrialAccount, _G.IsVeteranTrialAccount = function() return S().trial end, function() return false end
    _G.GetNumGroupMembers = function()
        if #LR.queue.members > 0 then return #LR.queue.members + 1 end
        return S().members > 0 and S().members or S().listed and 1 or 0
    end
    _G.IsInGroup = function() return GetNumGroupMembers() > 0 end
    Enum.FrameTutorialAccount = { LFGList = 3 }
    local cvar = setmetatable({}, { __index = _G.C_CVar })
    cvar.GetCVarBitfield = function(name, bit) return name == "closedInfoFramesAccountWide" and S().seen[bit] == true end
    cvar.SetCVarBitfield = function(name, bit, on) if name == "closedInfoFramesAccountWide" then S().seen[bit] = on end return true end
    _G.C_CVar = cvar
    _G.LFG_LIST_TUTORIAL_ALERT = "Find or list a group for anything."
    _G.C_PlayerInfo = setmetatable({ IsPlayerNPERestricted = function() return S().starter end }, { __index = _G.C_PlayerInfo })
    _G.Kiosk = { IsEnabled = function() return false end }
    _G.C_LFGList = {
        GetPremadeGroupFinderStyle = function() return Enum.PremadeGroupFinderStyle.Mainline end,
        GetAvailableCategories = function(filter)
            -- In Remix the game asks with 0 (PvE and Timerunning share no bit). A guess: the
            -- server's own list then, with no PvP in it.
            if filter == 0 then filter = 4 end
            local out = {}
            for _, c in ipairs(LR.CATEGORIES) do if bit.band(c[3], filter or 12) ~= 0 then out[#out + 1] = c[1] end end
            return out
        end,
        GetLfgCategoryInfo = function(id)
            for _, c in ipairs(LR.CATEGORIES) do if c[1] == id then return { name = c[2], separateRecommended = c.split == true } end end
        end,
        GetAvailableActivities = function() return { 1 } end,
        HasActiveEntryInfo = function() return S().listed end,
        GetActiveEntryInfo = function() return S().listed and { activityIDs = { 1 } } or nil end,
        GetActivityInfoTable = function() return { filters = 4, categoryID = 2 } end,
        Search = function(cat) if stub.HardwareOnly("C_LFGList.Search()") then record("Search", cat) end end,
        CreateListing = function()
            if not stub.HardwareOnly("C_LFGList.CreateListing()") then return false end
            S().listed = true
            stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
            return true
        end,
        RemoveListing = function()
            if not stub.HardwareOnly("C_LFGList.RemoveListing()") then return end
            S().listed = false
            stub.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
        end,
        RequestAvailableActivities = function() end,
    }
    _G.SCENARIOS_PVEFRAME, _G.RAID_FINDER_PVEFRAME, _G.GROUP_FINDER = "Scenarios", "Raid Finder", "Dungeons & Raids"
    _G.MYTHIC_PLUS_TAB_DISABLE_TEXT = "Mythic+ is not active between seasons."
    _G.WOWLABS_SUB_REQUIRED, _G.FEATURE_NOT_YET_AVAILABLE = "Requires a subscription.", "Not available yet."
end

-- The rest of the game's code around PVEFrame.lua, as short as it can be.
local function game()
    local g = Blizz.Game()
    LR.game = g
    QW.Game(g)
    local pve = frame("PVEFrame", UIParent)
    pve:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
    pve.shadows = CreateFrame("Frame", nil, pve)
    pve.CloseButton = CreateFrame("Button", nil, pve)
    pve.CloseButton:SetScript("OnClick", function() HideUIPanel(pve) end)
    pve.SetTitle, pve.SetPortraitAtlasRaw = function() end, function() end
    frame("PVEFrameLeftInset", pve)
    local group = frame("GroupFinderFrame", pve)
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, group)
        b.icon, b.bg, b.ring = b:CreateTexture(), b:CreateTexture(), b:CreateTexture()
        b.name = b:CreateFontString()
        b.name.SetFontObject = function() end
        b:SetID(i)
        group["groupButton" .. i] = b
    end
    for _, name in ipairs(LR.PAGES.GroupFinderFrame) do frame(name, group) end
    local list = frame("LFGListFrame", LFGListPVEStub)
    list.baseFilters = 4
    list.CategorySelection, list.SearchPanel = {}, {}
    _G.PVPUI_LoadUI, _G.ChallengeMode_LoadUI = loadPvp, function()
        if not _G.ChallengesFrame then KW.Page(LR, frame("ChallengesFrame", pve)) end
        return true
    end
    -- One window in the game's left slot, closed by Escape from there.
    _G.ShowUIPanel = function(f) S().slot = f; f:Show() end
    _G.HideUIPanel = function(f) if S().slot == f then S().slot = nil end f:Hide() end
    g.G.DISALLOW_FRAME_TOGGLING = false
    g.Load("PVEFrame.lua")
    for _, name in ipairs(SHARED) do _G[name], g.G[name] = g.G[name], nil end
    group.getSelection = g.G.GroupFinderFrame_GetSelection
    group.update = g.G.GroupFinderFrame_Update
    group:SetScript("OnShow", function() g.Run(g.G.GroupFinderFrame_OnShow, group) end)
    for k, v in pairs(g.G.PVEFrameMixin) do pve[k] = v end
    pve:SetScript("OnShow", function() g.Run(pve.OnShow, pve) end)
    pve:SetScript("OnHide", function() g.Run(pve.OnHide, pve) end)
    pve:SetScript("OnEvent", function(_, e, ...)
        -- LFDFrame.lua and RaidFinder.lua listen for these three on frames of their own.
        if e == "LFG_OPEN_FROM_GOSSIP" or e == "AJ_DUNGEON_ACTION" then return LR.Call("PVEFrame_ShowFrame", "GroupFinderFrame", LFDParentFrame) end
        if e == "AJ_RAID_ACTION" then return LR.Call("PVEFrame_ShowFrame", "GroupFinderFrame", RaidFinderFrame) end
        g.Run(pve.OnEvent, pve, e, ...)
    end)
    for _, e in ipairs({ "LFG_OPEN_FROM_GOSSIP", "AJ_DUNGEON_ACTION", "AJ_RAID_ACTION", "AJ_PVP_ACTION", "AJ_PVP_SPECIAL_BG_ACTION",
        "AJ_PVP_SKIRMISH_ACTION", "AJ_PVP_LFG_ACTION", "AJ_PVP_RBG_ACTION", "AJ_PVP_TRAINING_GROUNDS_ACTION", "AJ_PVE_LFG_ACTION" }) do
        pve:RegisterEvent(e)
    end
    -- Game.lua, Blizzard_PVPUI_Bootstrap.lua and LFGList.lua.
    _G.ToggleGroupFinderFrame = function(panel, sel) PVEFrame_ToggleFrame(panel, sel) end
    _G.TogglePVPUI = function() PVEFrame_ToggleFrame("PVPUIFrame", nil) end
    _G.LFGListUtil_OpenBestWindow = function(toggle)
        local fn = toggle and PVEFrame_ToggleFrame or PVEFrame_ShowFrame
        if S().listed or list.baseFilters == 4 then fn("GroupFinderFrame", "LFGListPVEStub") else fn("PVPUIFrame", "LFGListPVPStub") end
    end
    local function begin(category)
        return function(self)
            if S().listed then return end
            PVEFrame_ShowFrame("GroupFinderFrame", LFGListPVEStub)
            self.CategorySelection.selectedCategory, self.SearchPanel.categoryID = category, category
        end
    end
    _G.LFGListFrame_BeginFindQuestGroup, _G.LFGListFrame_BeginFindScenarioGroup = begin(1), begin(6)
    _G.LFGListUtil_FindQuestGroup = function(id, eye) LFGListFrame_BeginFindQuestGroup(LFGListFrame, id, eye) end
    _G.LFGListUtil_FindScenarioGroup = function(id, eye) LFGListFrame_BeginFindScenarioGroup(LFGListFrame, id, eye) end
end

-- The game's own code, called the way its buttons and keys do.
function LR.Call(name, ...) return LR.game.Run(_G[name], ...) end
function LR.Event(name, ...) stub.FireEvent(name, ...); LR.Settle() end
function LR.Key(which)
    if which == "finder" then LR.Call("ToggleGroupFinderFrame")
    elseif which == "dungeons" then LR.Call("ToggleGroupFinderFrame", "GroupFinderFrame", nil)
    elseif not PlayerIsTimerunning() then LR.Call("TogglePVPUI") end
    LR.Settle()
end

-- The game's Escape (CloseAllWindows): the window in its slot, then every frame in
-- UISpecialFrames that shows.
function LR.Escape()
    LR.game.Run(function()
        if S().slot then HideUIPanel(S().slot) end
        for _, name in ipairs(UISpecialFrames) do
            local f = _G[name]
            if f and f:IsShown() then f:Hide() end
        end
    end)
    LR.Settle()
end

LR.Tip = QW.Tip

function LR.Settle(n)
    for _ = 1, n or 20 do
        stub.RunTimers()
        DaylightUI.Win.Followers.Tick()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

function LR.world(spec)
    spec = spec or {}
    return function()
        local had = {}
        local names = {}
        for _, list in ipairs({ BASE, SHARED, LR.PAGES.GroupFinderFrame, LR.PAGES.PVPUIFrame }) do
            for _, name in ipairs(list) do names[#names + 1] = name end
        end
        QW.Names(names)
        PW.Names(names)
        EW.Names(names)
        KW.Names(names)
        TW.Names(names)
        for _, name in ipairs(names) do had[name] = rawget(_G, name) end
        stub.onReset = stub.onReset or {}
        stub.onReset[#stub.onReset + 1] = function() for _, name in ipairs(names) do rawset(_G, name, had[name]) end end
        for _, name in ipairs({ "PVPUIFrame", "PVPQueueFrame", "ChallengesFrame", "HonorFrameSpecificList_FindAndSelectBattleground", unpack(LR.PAGES.PVPUIFrame) }) do _G[name] = nil end
        LR.state = { calls = {}, level = spec.level or 90, max = spec.max or 90, season = spec.season ~= false, remix = spec.remix == true,
            scenarios = spec.scenarios == true or spec.remix == true, plunder = spec.plunder == true, trial = spec.trial == true,
            starter = spec.starter == true, seen = { [3] = spec.fresh ~= true },
            locked = spec.locked or {}, listed = spec.listed == true, members = spec.members or 0 }
        api()
        QW.Fill(LR, spec.queue)
        LR.loadedByUs = nil
        PW.Fill(LR, spec.pvp)
        EW.Fill(LR, spec.event)
        KW.Fill(LR, spec.keys)
        TW.Fill(LR, spec.talk)
        game()
        if spec.saved ~= false then
            DaylightUIDB = { profileData = { ["DPS/Tank"] = { modules = { GroupFinder = { enabled = spec.enabled ~= false } } } } }
        end
    end
end

return LR
