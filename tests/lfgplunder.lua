-- Plunderstorm and battlemasters for the tests, a part of tests/lfgretail.lua.
--
-- E = LR.plunder holds the state a test changes (LR.world{ event = { ... } } sets it):
--   bits (the modes that run: 1 solo, 2 duo, 4 trio, 8 practice), leader, size, playlist
--   (the party's mode), entry (the one queued for), state (1 queued, 2 proposed, 3
--   suspended), since, coins = { amount, most } or false, store (the store is open).
-- The game's own rules kept here:
--   * QueueStatusFrame:HasNonPlunderstormQueue() is named backwards: false says that
--     something else is queued. nil until the eye was first drawn.
--   * Its New mark walks from the micro menu to its Plunderstorm page: the state is 3 once
--     PlunderstormFrame:IsShown(), looked at whenever the micro menu is drawn.
--   * BATTLEFIELDS_SHOW with Blizzard_PVPUI not loaded joins that battleground at once and
--     opens nothing (PVPHelper.lua). Loaded, the game's window opens on its page with its
--     list on that battleground. BATTLEFIELDS_CLOSED hides the game's window whenever its
--     PvP side is the one picked, seen or not.
local stub = require("stub")

local M = {}
M.STRINGS = {
    WOW_LABS_PLUNDERSTORM_CATEGORY = "Plunderstorm", FRONT_END_LOBBY_PRACTICE = "Practice", FRONT_END_LOBBY_SOLOS = "Solos", FRONT_END_LOBBY_DUOS = "Duos",
    FRONT_END_LOBBY_TRIOS = "Trios", WOW_LABS_JOIN_QUEUE = "Join Queue", WOW_LABS_LEAVE_QUEUE = "Leave Queue", PLUNDERSTORM_PLUNDER_STORE_TITLE = "Plunderstore",
    PLUNDERSTORM_QUEUE_TOOLTIP_ERROR = "You can't queue for Plunderstorm while in other queues.", WOW_LABS_PLUNDER_HEADER = "Plunder",
    WOW_LABS_PLUNDER_LFG_DESC = "Collect Plunder and shop for rewards in the Plunderstore!", WOWLABS_GAME_BASICS_TITLE = "Plunderstorm Basics",
    WOWLABS_GAME_BASICS_BODY = "|cffffffff1.|r Win by being the last one standing.\n\n|cffffffff2.|r Kill creatures and enemies to level up and acquire spells.\n\n"
        .. "|cffffffff3.|r Upgrade spells by looting more copies of them.\n\n|cffffffff4.|r Use your heal ability when low on health.\n\n"
        .. "|cffffffff5.|r Spend your Plunder in the Plunderstore to unlock rewards.",
    ACCOUNT_STORE_CURRENCY_MAX_TOOLTIP_FORMAT = "Max %s reached", ACCOUNT_STORE_CURRENCY_APPROACHING_MAX_TOOLTIP_FORMAT = "Approaching max %s",
    ACCOUNT_STORE_UNAVAILABLE = "Temporarily unavailable. Try again later.",
}

function M.Names(names)
    for k in pairs(M.STRINGS) do names[#names + 1] = k end
    for _, k in ipairs({ "C_WoWLabsMatchmaking", "C_AccountStore", "PLUNDERSTORM_QUEUE_FROM_MAINLINE_TUTORIAL_STATE", "QueueStatusFrame", "ClearBattlemaster", "UIErrorsFrame", "UnitInParty" }) do
        names[#names + 1] = k
    end
end

function M.Fill(LR, spec)
    spec = spec or {}
    local E = { bits = 15, size = 0, playlist = 0, coins = { 1200, 5000 }, store = true, talking = false }
    for k, v in pairs(spec) do E[k] = v end
    LR.plunder = E
    local function record(kind, ...) table.insert(LR.state.calls, { kind = kind, args = { ... } }) end
    for k, v in pairs(M.STRINGS) do if _G[k] == nil then _G[k] = v end end
    Enum.EventRealmQueues = { None = 0, PlunderstormSolo = 1, PlunderstormDuo = 2, PlunderstormTrio = 4, PlunderstormTraining = 8 }
    Enum.PlunderstormQueueState = { None = 0, Queued = 1, Proposed = 2, Suspended = 3 }
    Enum.AccountStoreState = { Unavailable = 0, Available = 1 }
    C_GameRules.GetCurrentEventRealmQueues = function() return LR.state.plunder and E.bits or 0 end
    local I = C_LobbyMatchmakerInfo
    I.IsInQueue = function() return LR.queue.plunder == true or E.entry ~= nil end
    I.GetCurrQueuePlaylistEntry = function() return E.entry or 0 end
    I.GetCurrQueueState = function() return E.entry and (E.state or 1) or 0 end
    I.GetQueueStartTime = function() return E.since or 0 end
    I.EnterQueue = function(entry)
        assert(type(entry) == "number", "EnterQueue needs a mode")
        record("EnterQueue", entry)
        E.entry, E.state, E.since = entry, 1, GetTime()
        stub.FireEvent("LOBBY_MATCHMAKER_QUEUE_STATUS_UPDATE")
    end
    I.AbandonQueue = function()
        record("AbandonQueue")
        E.entry = nil
        stub.FireEvent("LOBBY_MATCHMAKER_QUEUE_ABANDONED")
    end
    _G.C_WoWLabsMatchmaking = { IsPartyLeader = function() return E.leader ~= false end, GetPartySize = function() return E.size end,
        GetPartyPlaylistEntry = function() return E.playlist end }
    Constants.AccountStoreConsts = { PlunderstormStoreFrontID = 7 }
    _G.C_AccountStore = {
        GetCurrencyIDForStore = function(id) return id == 7 and E.coins and 41 or nil end,
        GetCurrencyInfo = function(id) return id == 41 and { id = 41, name = "Plunder", amount = E.coins[1], maxQuantity = E.coins[2], icon = 5211 } or nil end,
        GetStoreFrontState = function(id) return id == 7 and E.store and 1 or 0 end,
    }
    _G.PLUNDERSTORM_QUEUE_FROM_MAINLINE_TUTORIAL_STATE = E.mark or 0
    _G.QueueStatusFrame = { HasNonPlunderstormQueue = function() return E.alone end }
    local party = _G.UnitInParty
    _G.UnitInParty = function(u) if u == "player" then return #LR.queue.members > 0 end return party(u) end
    _G.UIErrorsFrame = _G.UIErrorsFrame or { AddMessage = function() end }
    -- The server ends the talk and says so.
    _G.ClearBattlemaster = function()
        record("ClearBattlemaster")
        if E.talking then E.talking = false; E.owed = true end
    end
    -- PVPHelper.lua and Blizzard_PVPUI.lua listen on frames of their own.
    local npc = CreateFrame("Frame")
    npc:RegisterEvent("BATTLEFIELDS_SHOW"); npc:RegisterEvent("BATTLEFIELDS_CLOSED")
    npc:SetScript("OnEvent", function(_, event, arena, id)
        if event == "BATTLEFIELDS_CLOSED" then
            if _G.PVPUIFrame and PVPUIFrame:IsShown() then PVEFrame:Hide() end
        elseif not _G.PVPUIFrame then
            if #LR.queue.members > 0 and not UnitIsGroupLeader("player") then return record("NotLeader") end
            record("GameJoined", id)
        else
            LR.Call("PVEFrame_ShowFrame", "PVPUIFrame", arena and ConquestFrame or HonorFrame)
            if not arena then HonorFrame.type = "specific"; HonorFrame.SpecificScrollBox.selectionID = id; HonorFrame.QueueButton:Enable() end
        end
    end)
end

-- The game's page: its fifth button and the store's.
function M.Page(LR)
    local b = CreateFrame("Button", nil, PVPQueueFrame)
    b:SetScript("OnClick", function() PVPQueueFrame.selection = PlunderstormFrame; PlunderstormFrame:Show() end)
    PVPQueueFrame.CategoryButton5 = b
    local store = CreateFrame("Button", nil, PVPQueueFrame)
    store:SetScript("OnClick", function() if stub.SecureOnly("the Plunderstore, untainted") then table.insert(LR.state.calls, { kind = "Store", args = {} }) end end)
    PVPQueueFrame.HonorInset = { PlunderstormPanel = { PlunderstoreButton = store } }
end

-- The micro menu drawn again (MainMenuBarMicroButtons.lua).
function M.Micro()
    if _G.PlunderstormFrame and PlunderstormFrame:IsShown() then _G.PLUNDERSTORM_QUEUE_FROM_MAINLINE_TUTORIAL_STATE = 3 end
end

function M.Talk(LR, arena, id) LR.plunder.talking = true; LR.Event("BATTLEFIELDS_SHOW", arena, id) end
function M.WalkAway(LR) LR.plunder.talking = false; LR.Event("BATTLEFIELDS_CLOSED") end
-- What the server owes for a talk ended by the player.
function M.Answer(LR) if LR.plunder.owed then LR.plunder.owed = nil; LR.Event("BATTLEFIELDS_CLOSED") end end

function M.Sample(arg)
    if arg == "plunderqueued" then return { entry = 1, since = GetTime() - 83, size = 2, coins = { 4100, 5000 } } end
    if arg == "plunderteam" then return { size = 3, playlist = 2, coins = { 5000, 5000 }, store = false, bits = 13 } end
    return nil
end

return M
