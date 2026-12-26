-- Automatic combat logging: starts the game's combat log in the kinds of
-- instance you ticked and stops it when you leave. A log somebody else started
-- (you with /combatlog, another addon) is never stopped, and one you turn off
-- by hand stays off until you leave.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L

local CombatLog = {}
ns.CombatLog = CombatLog
ns.features[#ns.features + 1] = CombatLog

CombatLog.DELAY = 1   -- seconds after arriving: the instance's difficulty comes late
CombatLog.RETRY = 5   -- seconds before asking again when the game didn't start the log
CombatLog.TRIES = 3

local KEYSTONE = 8    -- the difficulty of a dungeon with a key running
local SETTING = {
    dungeon = "combatLogDungeons", raid = "combatLogRaids", key = "combatLogKeys",
    battleground = "combatLogBattlegrounds", arena = "combatLogArenas",
}

local mod, listening, mine, was, toldAdvanced
local tries, turn = 0, 0

local function enabled() return mod and mod.db and mod.db.combatLog == true end

-- What this has done, kept per account so a /reload inside a raid still knows whose
-- log it is: ours = started here, off = the instance it was turned off in by hand.
local function state()
    local root = DUI.DB.Root()
    if type(root.combatLog) ~= "table" then root.combatLog = {} end
    return root.combatLog
end

-- The kind of instance you're in (nil in the open world) and its id.
local function where()
    if type(GetInstanceInfo) ~= "function" then return nil end
    local _, kind, difficulty, _, _, _, _, id = GetInstanceInfo()
    if kind == "raid" then return "raid", id end
    if kind == "pvp" then return "battleground", id end
    if kind == "arena" then return "arena", id end
    if kind == "party" then
        -- A garrison calls itself a dungeon.
        local G = C_Garrison
        if G and type(G.IsOnGarrisonMap) == "function" and G.IsOnGarrisonMap() == true then return nil end
        return difficulty == KEYSTONE and "key" or "dungeon", id
    end
    return nil
end

local function logging()
    local C = C_ChatInfo
    if C and type(C.IsLoggingCombat) == "function" then return (C.IsLoggingCombat()) == true end
    return LoggingCombat() == true
end

local function switch(on)
    local now
    mine = true
    DUI.SafeCall(function() now = LoggingCombat(on) end)
    mine = false
    return now == true
end

local function sayStarted()
    DUI.Print(COMBATLOGENABLED or L["Combat log started."])
    if toldAdvanced or type(GetCVar) ~= "function" or GetCVar("advancedCombatLogging") ~= "0" then return end
    toldAdvanced = true
    DUI.Print(L["%s is off, so sites that read combat logs will miss details. You can turn it on in the game's options, under %s."]
        :format(ADVANCED_COMBAT_LOGGING or L["Advanced Combat Logging"], NETWORK_LABEL or L["Network"]))
end

local later

local function update()
    if type(LoggingCombat) ~= "function" then return end
    if not enabled() and type(DUI.DB.Root().combatLog) ~= "table" then return end
    local s = state()
    local kind, id = where()
    -- A ghost running back to the instance hasn't left it.
    if kind == nil and enabled() and (s.ours or s.off) and UnitIsDeadOrGhost("player") == true then return end
    local want = enabled() and kind ~= nil and mod.db[SETTING[kind]] == true
    if s.off and (not want or s.off ~= id) then s.off = nil end
    if not want then
        tries = 0
        if s.ours then
            s.ours = nil
            if logging() then
                switch(false)
                DUI.Print(COMBATLOGDISABLED or L["Combat log stopped."])
            end
        end
        return
    end
    if s.off or logging() then return end   -- off by hand, or running already
    if switch(true) or logging() then
        s.ours = true
        tries = 0
        sayStarted()
    else
        s.ours = nil
        tries = tries + 1
        if tries < CombatLog.TRIES then later(CombatLog.RETRY) end
    end
end

-- The newest event wins, so a run of loading screens looks only once.
function later(seconds)
    turn = turn + 1
    local at = turn
    C_Timer.After(seconds, function()
        if at == turn then update() end
    end)
end

local function arrive()
    tries = 0
    later(CombatLog.DELAY)
end

-- Someone else switched the log. Turned off, it stays off in this instance.
local function switched(on)
    if mine or type(on) == "nil" or not enabled() then return end
    local s = state()
    if on then
        s.off = nil
    else
        local _, id = where()
        s.ours, s.off = nil, id
    end
end

local function listen()
    if listening or type(LoggingCombat) ~= "function" then return end
    listening = true
    hooksecurefunc("LoggingCombat", switched)
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_DIFFICULTY_CHANGED",
                             "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        DUI.RegisterEvent(event, arrive)
    end
    -- A key starts inside the dungeon, with no loading screen.
    if DUI.IS_RETAIL then DUI.RegisterEvent("CHALLENGE_MODE_START", arrive) end
end

function CombatLog.Enable(m)
    mod = m
    was = enabled()
    -- Also while off, once, for a log started before it was turned off elsewhere.
    if was then listen() end
    if was or type(DUI.DB.Root().combatLog) == "table" then arrive() end
end

function CombatLog.Refresh(m)
    mod = m
    local on = enabled()
    if on and not was then
        listen()
        state().off = nil   -- turning it on by hand means you want a log here
    end
    was = on
    tries = 0
    update()
end
