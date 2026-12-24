-- Proc Alerts on retail: the game's own alert events for the procs it draws on
-- screen, the client's own buff frames for the ones it only lights a button for.
local stub = require("stub")
local RW = require("retailworld")

local CVAR = "displaySpellActivationOverlays"

local cvars
local function login(class, spec)
    cvars = { [CVAR] = "1" }
    stub.Load({ game = "retail", procs = true, before = function()
        stub.SpellReads()
        RW.Player({ class = class, spec = spec or 1 })
        local get, put = _G.GetCVar, _G.SetCVar
        _G.GetCVar = function(k) return cvars[k] end
        _G.SetCVar = function(k, v) cvars[k] = tostring(v) end
        stub.onReset[#stub.onReset + 1] = function() _G.GetCVar, _G.SetCVar = get, put end
    end })
    stub.RunTimers()
    return stub.procs
end
local function fire(event, id)
    stub.FireEvent("SPELL_ACTIVATION_OVERLAY_" .. event, id)
    stub.RunTimers()
end

T.test("retail procs: every class has some that start on, each with its own design", function()
    for class in pairs(RW.CLASSES) do
        local ns = login(class)
        local on, designs = 0, {}
        for _, p in ipairs(ns.Data.Mine()) do
            T.eq(p.class, class)
            T.truthy(ns.Data.MODES[p.mode], p.key); T.truthy(ns.Data.DESIGNS[p.design], p.key); T.truthy(ns.Data.ANIMS[p.anim], p.key)
            T.truthy(#(p.overlayIds or p.buffIds) > 0, p.key)
            if ns.Alerts.Get(p.key, "enabled") then on = on + 1; designs[#designs + 1] = p.design end
        end
        T.truthy(on >= 2, class .. " has " .. on)
        T.eq(#stub.errors, 0, class .. ": " .. tostring(stub.errors[1]))
    end
end)

T.test("retail procs: a two-charge proc stays lit until its last charge is gone", function()
    local ns = login("PALADIN")
    local key = "rInfusionOfLight"
    fire("SHOW", 54149); fire("SHOW", 458213)
    T.truthy(ns.Flares.Shown(key), "lit, out of a fight too")
    fire("HIDE", 458213)
    T.truthy(ns.Flares.Shown(key), "one charge left")
    -- The game says when it's over: longer than the buff's length is still a proc.
    stub.now = GetTime() + 60
    ns.Engine.Refresh()
    T.truthy(ns.Flares.Shown(key), "still up a minute later")
    fire("HIDE", 54149)
    T.falsy(ns.Flares.Shown(key), "gone")
    fire("SHOW", 54149); fire("HIDE", nil)
    T.falsy(ns.Flares.Shown(key), "the game cleared every alert")
end)

T.test("retail procs: the game's own art is off while the flares stand in, and back when they're off", function()
    login("MAGE")
    T.eq(cvars[CVAR], "0")
    DaylightUI:Set("Procs", "enabled", false)
    stub.RunTimers()
    T.eq(cvars[CVAR], "1")
end)

T.test("retail procs: nothing is checked in a loop, in a fight or out", function()
    local ns = login("WARRIOR", 2)
    stub.EnterCombat()
    stub.RunTimers()
    T.falsy(ns.Engine.Polling())
    fire("SHOW", 5302)
    T.truthy(ns.Flares.Shown("rRevenge"))
    T.falsy(ns.Engine.Polling())
    stub.LeaveCombat()
end)

T.test("retail procs: a proc the game only lights a button for is shown by the client from its buff", function()
    local ns = login("WARRIOR", 2)
    T.truthy(ns.Game.slots.rSuddenDeath and ns.Game.slots.rSuddenDeath[1], "Sudden Death has its slot")
    T.truthy(ns.Game.slots.rSuddenDeath[1].enabled, "on, out of a fight too")
    T.falsy(ns.Game.slots.rThunderBlast[1].enabled, "Thunder Blast waits to be switched on")
end)
