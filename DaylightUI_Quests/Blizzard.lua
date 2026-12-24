-- Stops the game's quest tracker before it starts so this one is the only one.
-- The game sets up its tracker once, after PLAYER_ENTERING_WORLD and
-- VARIABLES_LOADED (ObjectiveTrackerManager:Init), through three functions nothing
-- else calls: AddContainer, AssignModulesOrder and SetModuleContainer. Emptied
-- while this addon loads, no container is ever registered, so the game's tracker
-- never gets its sections and never draws. UpdateAll is left alone: Edit Mode's
-- text size calls it, and with no container it loops over nothing. The tracker
-- frame's own events (sorting the watch list on zone change, watching a quest on
-- accept) keep running. Never Hide() it: it's a managed frame and its OnHide would
-- re-lay out the right-side frames from addon code. What's left goes to alpha 0
-- and stops taking the mouse.

local _, ns = ...
local DUI = DaylightUI

local B = {}
ns.Blizzard = B

-- On: this tracker draws.
B.ENABLED = true
B.EMPTIED = { "AddContainer", "AssignModulesOrder", "SetModuleContainer" }
-- Trackers that replace the game's. With one loaded, this one stays off. They load
-- first because the .toc lists them as OptionalDeps.
B.CLASHES = DUI.InstallerPages.ClashesFor("Quests")   -- the setup guide's list

local function noop() end

function B.Clash()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if type(loaded) ~= "function" then return nil end
    for _, c in ipairs(B.CLASHES) do
        if loaded(c.addon) then return c end
    end
    return nil
end

-- True when the game's tracker won't start.
function B.Starve()
    if B.starved then return true end
    local m = ObjectiveTrackerManager
    if type(m) ~= "table" or B.Clash() then return false end
    for _, name in ipairs(B.EMPTIED) do m[name] = noop end
    if DUI.Taint then
        local known = DUI.Taint.KNOWN.ObjectiveTrackerManager or {}
        for _, name in ipairs(B.EMPTIED) do known[name] = true end
        DUI.Taint.KNOWN.ObjectiveTrackerManager = known
    end
    B.starved = true
    DUI.questsOwnTracker = true
    return true
end

local muted = setmetatable({}, { __mode = "k" })
local function mute(f)
    if type(f) ~= "table" or type(f.EnableMouse) ~= "function" or muted[f] then return end
    muted[f] = true
    f:EnableMouse(false)
end

-- The empty frame left behind: transparent and click-through. again: another
-- addon turned it back on, so every piece is muted again.
function B.Mute(again)
    local f = ObjectiveTrackerFrame
    if not (B.starved and type(f) == "table") then return end
    if again then muted = setmetatable({}, { __mode = "k" }) end
    f:SetAlpha(0)
    -- Its background too. Only the emptied AddContainer would have set it to the Edit
    -- Mode opacity, so it sits at full alpha and full frame height: a big black box
    -- whenever the frame returns to alpha 1 (seen on a new character with controller
    -- mode on).
    if type(f.NineSlice) == "table" and f.NineSlice.SetAlpha then f.NineSlice:SetAlpha(0) end
    mute(f)
    if type(f.Header) == "table" then
        mute(f.Header)
        mute(f.Header.MinimizeButton)
    end
    mute(QuestTimerFrame)
    -- Retail's key timer listens by itself and would count every frame for a block
    -- that is never set up.
    if DUI.IS_RETAIL and type(ScenarioTimerFrame) == "table" then
        ScenarioTimerFrame:UnregisterAllEvents()
        ScenarioTimerFrame:Hide()
    end
end

-- The profile's "Use Daylight UI's quest tracker" switch, read from the saved
-- settings themselves: the game's tracker must be stopped while addons load,
-- before the module's settings are ready. Only a saved false counts.
function B.SwitchedOff()
    local DB = DUI.DB
    if type(DB) ~= "table" or type(DB.Root) ~= "function" then return false end
    DB.Root()
    local p = DB.Active()
    local q = type(p) == "table" and type(p.modules) == "table" and p.modules.Quests
    return type(q) == "table" and q.tracker == false
end

-- The addon that put one of the emptied setup functions back, if one did.
function B.Culprit()
    local m = ObjectiveTrackerManager
    if type(m) ~= "table" then return nil end
    for _, name in ipairs(B.EMPTIED) do
        if m[name] ~= noop then
            local by = DUI.Watchdog.Owner(m, name)
            if by then return by end
        end
    end
    return nil
end

local function readable(v) return type(v) == "boolean" or (type(v) == "number" and not DUI.IsSecret(v)) end

-- What another addon can undo, for the core's watchdog. Each answer is what
-- broke (English, for /dui bug), the addon when the game knows it, and how to
-- put it right.
function B.Check()
    if not B.starved then return nil end
    local m, f = ObjectiveTrackerManager, ObjectiveTrackerFrame
    -- The game's tracker got set up after all: an addon put the setup functions
    -- back, or ran them before this addon emptied them. Muting it again hides
    -- it, but it keeps running, so this is always reported.
    if type(m) == "table" and type(m.containers) == "table" and type(f) == "table" and m.containers[f] then
        return "the game's tracker was set up", B.Culprit(), function() B.Mute(true) end
    end
    if type(f) == "table" then
        local a, mouse = f:GetAlpha(), f:IsMouseEnabled()
        if (readable(a) and a > 0) or (readable(mouse) and mouse) then
            return "the game's tracker was shown again", nil, function() B.Mute(true) end
        end
    end
    local T = ns.Tracker
    if not (T and T.built and not T.instanceAway and not T.petBattle and not T.going and T.Wanted()) then return nil end
    local h = T.holder
    if h:GetParent() ~= UIParent then
        return "the tracker was moved into another frame", DUI.Watchdog.Owner(h, "SetParent"), function()
            h:SetParent(UIParent)
        end
    end
    if not h:IsShown() then
        return "the tracker was hidden", DUI.Watchdog.Owner(h, "Hide") or DUI.Watchdog.Owner(h, "Show"), function()
            h:Show()
            if ns.Items and ns.Items.holder then ns.Items.holder:Show() end
        end
    end
    return nil
end

local function questieLoaded()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    return type(loaded) == "function" and loaded("Questie") == true
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        -- Switched off with Questie on means Questie's tracker, so the game's
        -- still steps aside. ADDON_LOADED comes before the game sets its tracker up.
        if name == "Questie" then
            events:UnregisterEvent("ADDON_LOADED")
            B.Starve()
        end
        return
    end
    B.Mute()
end)

-- Switched off without Questie: the game's own tracker runs untouched.
if B.ENABLED then
    if not B.SwitchedOff() or questieLoaded() then
        B.Starve()
    else
        events:RegisterEvent("ADDON_LOADED")
    end
end

DUI.Watchdog.Register("Quests", { label = DUI.L["quest tracker"], check = B.Check })
