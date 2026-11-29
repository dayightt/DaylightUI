-- Your target and focus on the minimap. The game's own minimap tracking has a
-- Target and a Focus filter that draw them there, mobs included, but its
-- tracking menu only lists them with the hidden minimapTrackingShowAll setting
-- and the game turns them off at every login. Daylight UI sets them from the
-- minimap page's switches after each loading screen and whenever those change.

local _, ns = ...
local DUI = DaylightUI

local Track = {}
ns.MapTrack = Track

-- Setting under map. -> the game's Enum.MinimapTrackingFilter name.
Track.FILTERS = { target = "Target", focus = "Focus" }
-- Seconds after arriving: the client fills its list late, and can drop the
-- filters again a moment later, so they're set twice.
Track.WAITS = { 1, 3 }

local mod
local turn = 0       -- each arrival takes over from the one before it
local hooked = false

-- The filter's spot in the game's list, found by what it is: the list's order
-- changes with the class and what's learned.
local function indexOf(name)
    local M, E = C_Minimap, Enum and Enum.MinimapTrackingFilter
    local id = type(E) == "table" and E[name]
    if not id or type(M) ~= "table" or type(M.GetTrackingFilter) ~= "function" then return nil end
    for i = 1, M.GetNumTrackingTypes() or 0 do
        local f = M.GetTrackingFilter(i)
        if type(f) == "table" and f.filterID == id then return i end
    end
end

-- Only with Daylight UI's minimap on: with it off, the game's minimap or
-- another addon's owns the tracking.
function Track.Apply()
    local map = mod and mod.db and mod.db.map
    if type(map) ~= "table" or map.enabled ~= true then return end
    local M = C_Minimap
    if type(M) ~= "table" or type(M.SetTracking) ~= "function" then return end
    for key, name in pairs(Track.FILTERS) do
        local i = indexOf(name)
        local info = i and M.GetTrackingInfo(i)
        local want = map[key] == true
        if info and (info.active == true) ~= want then M.SetTracking(i, want) end
    end
end

-- Out of a fight only: arriving in one (a dungeon's first pull) waits.
local function applySoon()
    DUI.AfterCombat(Track.Apply, "infopanel:mapTrack")
end

local function arrive()
    turn = turn + 1
    local mine = turn
    for _, wait in ipairs(Track.WAITS) do
        C_Timer.After(wait, function()
            if mine == turn then applySoon() end
        end)
    end
end

function Track.Enable(m)
    mod = m
    if not hooked then
        hooked = true
        DUI.RegisterEvent("PLAYER_ENTERING_WORLD", arrive)
        arrive()
    end
    applySoon()
end
