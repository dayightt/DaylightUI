local stub = require("stub")
local PW = require("panelworld")

-- Your target and focus on the minimap: the game's own Target and Focus
-- tracking filters. Its tracking menu hides them and the game turns them off
-- at every login, so Daylight UI keeps them as the minimap page says.

local F = Enum.MinimapTrackingFilter

-- The game's list, the way it comes back after a login: both filters off.
-- Herbs sits first so a filter is found by what it is, not its spot.
local function load(more)
    local list
    PW.login(function()
        stub.tracking = {
            { name = "Find Herbs", spellID = 2383, active = false },
            { name = "Flight Master", filterID = F.TaxiNode, active = true },
            { name = "Target", filterID = F.Target, active = false },
            { name = "Focus", filterID = F.Focus, active = false },
        }
        list = stub.tracking
        if more then more(list) end
    end)
    return list
end

local function arrive()
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.RunTimers()
end

T.test("map target: after logging in your target is on the minimap, focus stays off", function()
    local list = load()
    arrive()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(list[3].active, true, "Target on")
    T.eq(list[4].active, false, "Focus off")
    T.eq(list[1].active, false, "other tracking untouched")
    T.eq(list[2].active, true, "other tracking untouched")
end)

T.test("map target: the game dropping it again right after the loading screen brings it back", function()
    local list = load()
    -- The fake game runs every timer at once; here each waits its seconds.
    local waiting, now = {}, 0
    local after = C_Timer.After
    C_Timer.After = function(wait, fn) waiting[#waiting + 1] = { at = now + wait, fn = fn } end
    local function upTo(t)
        now = t
        for _, w in ipairs(waiting) do
            if not w.done and w.at <= t then w.done = true; w.fn() end
        end
    end
    list[3].active = false
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    upTo(1.5)
    T.eq(list[3].active, true, "on a moment after arriving")
    -- The game resets tracking again a moment later.
    list[3].active = false
    upTo(5)
    C_Timer.After = after
    T.eq(list[3].active, true, "back on")
end)

T.test("map target: every loading screen, not just the login", function()
    local list = load()
    arrive()
    list[3].active = false
    stub.FireEvent("PLAYER_LEAVING_WORLD")
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, false)
    stub.RunTimers()
    T.eq(list[3].active, true)
end)

T.test("map target: the switches turn target off and focus on at once", function()
    local list = load()
    arrive()
    DaylightUI:Set("InfoPanel", "map.target", false)
    DaylightUI:Set("InfoPanel", "map.focus", true)
    stub.RunTimers()
    T.eq(list[3].active, false, "Target off")
    T.eq(list[4].active, true, "Focus on")
    -- And it stays that way through the next loading screen.
    arrive()
    T.eq(list[3].active, false)
    T.eq(list[4].active, true)
end)

T.test("map target: arriving in a fight waits until it ends", function()
    local list = load()
    stub.EnterCombat()
    list[3].active = false
    arrive()
    T.eq(list[3].active, false, "not in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(list[3].active, true)
end)

T.test("map target: with Daylight UI's minimap off, the game's tracking is left alone", function()
    local list = load()
    DaylightUI:Set("InfoPanel", "map.enabled", false)
    stub.RunTimers()
    list[3].active = false
    arrive()
    T.eq(list[3].active, false)
end)

T.test("map target: nothing is set when it's already right, and no event loop", function()
    local list = load()
    arrive()
    local sets = stub.trackingSets
    T.truthy(sets > 0, "it was turned on")
    stub.FireEvent("MINIMAP_UPDATE_TRACKING")
    arrive()
    stub.Advance(10)
    stub.RunTimers()
    T.eq(stub.trackingSets, sets, "no more sets")
    T.eq(list[3].active, true)
end)

T.test("map target: a client without the filters is fine", function()
    load(function(list) table.remove(list, 4); table.remove(list, 3) end)
    arrive()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("map target: the minimap page has both switches", function()
    load()
    local found = {}
    for _, page in ipairs(stub.infopanel.OPTIONS.pages) do
        for _, group in ipairs(page.groups or {}) do
            for _, item in ipairs(group.items or {}) do
                if item.key == "map.target" or item.key == "map.focus" then found[item.key] = item end
            end
        end
    end
    T.truthy(found["map.target"], "target switch")
    T.truthy(found["map.focus"], "focus switch")
end)
