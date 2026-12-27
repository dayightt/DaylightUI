-- Who a cast is aimed at, on the target, focus, boss and arena cast bars
-- (CastBar.lua's CB.WriteAim, the core's CastTarget.lua).
local stub = require("stub")
local RW = require("retailworld")

local function errors() return tostring(stub.errors[1]) end

-- aim: who every unit's cast is aimed at, { name, class, you }. The client
-- answers all three secret, in a fight or not.
local aim = {}
local function login(game)
    local DUI, ns = stub.Load({ game = game or "retail", module = true, before = function()
        if (game or "retail") == "retail" then RW.Player({ class = "MAGE" }) end
        for _, u in ipairs({ "target", "focus", "boss1", "arena1" }) do
            stub.units[u] = { name = "Odium", enemy = true, reaction = 2, health = 5, maxHealth = 10 }
        end
    end })
    stub.RunTimers()
    aim = { name = "Navani", class = "MAGE" }
    local was = { UnitSpellTargetName, UnitSpellTargetClass, PlayerIsSpellTarget }
    _G.UnitSpellTargetName = function() if aim.name then return stub.Secret(aim.name) end end
    _G.UnitSpellTargetClass = function() if aim.class then return stub.Secret(aim.class) end end
    _G.PlayerIsSpellTarget = function() return stub.Secret(aim.you == true) end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        _G.UnitSpellTargetName, _G.UnitSpellTargetClass, _G.PlayerIsSpellTarget = was[1], was[2], was[3]
    end
    return DUI, ns
end

local function cast(unit)
    stub.units[unit].cast = { name = "Shadow Bolt", texture = 1, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", unit)
end
local function seen(fs) return stub.Plain(fs:GetAlpha()) end

T.test("cast target: the target's cast bar names who the cast is aimed at, beside the time", function()
    local _, ns = login()
    stub.UnitWatch()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.EnterCombat()
    cast("target")
    local h = ns.targetCastbar.enabled and ns.targetCastbar or ns.targetCastbarFree
    T.eq(stub.Text(h.aim), "Navani")
    T.eq(seen(h.aim), 1)
    T.eq(seen(h.aimYou), 0)
    local point, to = h.aim:GetPoint(1)
    T.eq(point, "RIGHT"); T.eq(to, h.time)
    T.eq(select(2, h.text:GetPoint(2)), h.aim, "the spell name stops at it")
    T.eq(#stub.errors, 0, errors())
end)

T.test("cast target: aimed at you it says You in red and the name is gone, then the next cast is someone else's", function()
    local _, ns = login()
    stub.FireEvent("PLAYER_FOCUS_CHANGED")
    stub.EnterCombat()
    aim.you = true
    cast("focus")
    local h = ns.focusCastbar.enabled and ns.focusCastbar or ns.focusCastbarFree
    T.eq(h.aimYou:GetText(), YOU or "You")
    T.eq(seen(h.aimYou), 1); T.eq(seen(h.aim), 0)
    T.near(h.aimYou:GetTextColor(), 1, 0.01)
    aim.you = false
    cast("focus")
    T.eq(seen(h.aimYou), 0); T.eq(seen(h.aim), 1)
    T.eq(#stub.errors, 0, errors())
end)

T.test("cast target: a spell with no one target after one with shows nobody", function()
    local _, ns = login()
    cast("target")
    local h = ns.targetCastbar.enabled and ns.targetCastbar or ns.targetCastbarFree
    aim = {}
    cast("target")
    T.eq(stub.Text(h.aim) or h.aim:GetText(), "")
    T.eq(seen(h.aimYou), 0)
end)

T.test("cast target: a read the game refuses leaves it empty, never an error", function()
    local _, ns = login()
    _G.UnitSpellTargetName = function() error("refused") end
    _G.PlayerIsSpellTarget = function() error("refused") end
    cast("target")
    local h = ns.targetCastbar.enabled and ns.targetCastbar or ns.targetCastbarFree
    T.eq(h.aim:GetText(), "")
    T.eq(seen(h.aimYou), 0)
    T.eq(#stub.errors, 0, errors())
end)

T.test("cast target: an interrupted cast is aimed at nobody", function()
    local _, ns = login()
    aim.you = true
    cast("target")
    local h = ns.targetCastbar.enabled and ns.targetCastbar or ns.targetCastbarFree
    ns.CastBar.Interrupted(h)
    T.eq(stub.Text(h.aim), "")
    T.eq(seen(h.aimYou), 0)
end)

T.test("cast target: boss and arena bars name it too", function()
    local _, ns = login()
    stub.UnitWatch()
    stub.FireEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    stub.RunTimers()
    cast("boss1")
    local b = ns.Boss.buttons[1]
    local h = b.casts.inside.enabled and b.casts.inside or b.casts.own
    T.eq(stub.Text(h.aim), "Navani")
    local a = ns.Arena.buttons and ns.Arena.buttons[1]
    if a and a.casts then
        stub.FireEvent("ARENA_OPPONENT_UPDATE", "arena1", "seen")
        cast("arena1")
        h = a.casts.inside.enabled and a.casts.inside or a.casts.own
        T.eq(stub.Text(h.aim), "Navani")
    end
    T.eq(#stub.errors, 0, errors())
end)

T.test("cast target: yours and your party's bars have none", function()
    local _, ns = login()
    T.isnil(ns.DEFAULTS.playerCastbar.target)
    T.isnil(ns.DEFAULTS.partyCastbar.target)
    T.isnil(ns.playerCastbar.aim)
end)

T.test("cast target: every position keeps the three texts apart", function()
    local DUI, ns = login()
    local h = ns.targetCastbarFree
    local C = "targetCastbar."
    DUI:Set("UnitFrames", C .. "at", "free")
    for _, sPos in ipairs({ "left", "center", "right" }) do
        for _, tPos in ipairs({ "left", "center", "right" }) do
            for _, aPos in ipairs({ "left", "center", "right" }) do
                DUI:Set("UnitFrames", C .. "spell.pos", sPos)
                DUI:Set("UnitFrames", C .. "time.pos", tPos)
                DUI:Set("UnitFrames", C .. "target.pos", aPos)
                stub.RunTimers()
                local _, to = h.aim:GetPoint(1)
                if aPos == tPos and aPos ~= "center" then T.eq(to, h.time, sPos .. tPos .. aPos) end
                if sPos ~= "center" and aPos ~= "center" then
                    local _, l = h.text:GetPoint(1)
                    local _, r = h.text:GetPoint(2)
                    T.truthy(l == h.aim or r == h.aim, "the name stops at it: " .. sPos .. tPos .. aPos)
                end
            end
        end
    end
    T.eq(#stub.errors, 0, errors())
end)

T.test("cast target: on Forever it is off, and the bar's texts are where they were", function()
    local DUI, ns = login("forever")
    T.eq(ns.DEFAULTS.targetCastbar.target.show, false)
    cast("target")
    local h = ns.targetCastbar.enabled and ns.targetCastbar or ns.targetCastbarFree
    T.isnil(h.aim, "nothing is made")
    T.eq(select(2, h.text:GetPoint(2)), h.time)
    DUI:Set("UnitFrames", "targetCastbar.target.show", true)
    stub.RunTimers()
    cast("target")
    T.eq(stub.Text(h.aim), "Navani", "and it works once switched on")
    DUI:Set("UnitFrames", "targetCastbar.target.show", false)
    stub.RunTimers()
    T.eq(select(2, h.text:GetPoint(2)), h.time)
    T.eq(#stub.errors, 0, errors())
end)

T.test("cast target: every bar that has it has every row", function()
    local DUI = login()
    for page, bar in pairs({ target = "targetCastbar", focus = "focusCastbar", boss = "bossCastbar", arena = "arenaCastbar" }) do
        local have = {}
        for _, g in ipairs(DUI.Options.GetPage("UnitFrames." .. page).groups) do
            for _, i in ipairs(g.items) do if i.key then have[i.key] = true end end
        end
        for _, k in ipairs({ "show", "size", "pos", "x", "y", "color", "custom", "you", "youColor" }) do
            T.truthy(have[bar .. ".target." .. k], page .. ": " .. k)
        end
    end
end)
