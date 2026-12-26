-- Action bar parts made for WoW: Forever alone stay off on retail: the totem bar's
-- sets and timers, new ranks taking a slot, and the bar pages by form.
local stub = require("stub")
local ABW = require("abworld")

local function login(game, class)
    return stub.Load({ game = game, actionbars = true, before = function()
        ABW.newWorld({ class = class or "SHAMAN", totemSlots = 4 })
        stub.MultiCast({})
        stub.knownSpells = { [66842] = true }
    end })
end
-- The options row with this key, wherever it sits (pages, cards, a bar's own cards).
local function row(key)
    local seen = {}
    local function walk(t)
        if type(t) ~= "table" or seen[t] then return end
        seen[t] = true
        if rawget(t, "key") == key and rawget(t, "type") ~= nil then return t end
        for _, v in pairs(t) do
            local hit = walk(v)
            if hit then return hit end
        end
    end
    return walk(stub.actionbars.OPTIONS)
end
local function hidden(key)
    local it = row(key)
    return it ~= nil and it.hidden ~= nil and it.hidden(function(k) return DaylightUI:Get("ActionBars", k) end) == true
end

T.test("retail off: the game's totem timers are left where the game puts them, no sets, with both switched on", function()
    local DUI = login("retail")
    local AB = stub.actionbars
    DUI:Set("ActionBars", "bars.totem.sets", true)
    DUI:Set("ActionBars", "totemTimers", true)
    local parent = TotemFrame:GetParent()
    stub.RunTimers()
    T.falsy(AB.Totems.IsShaman(), "no Forever totem bar")
    T.falsy(AB.TotemSets.On())
    T.falsy(AB.Totems.TimersOn())
    T.eq(TotemFrame:GetParent(), parent, "the game's totem frame stays the game's")
    DUI:Set("ActionBars", "totemTimers", false); stub.RunTimers()
    T.eq(TotemFrame:GetParent(), parent, "switched off: still not hidden")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever: a shaman's totem sets and timers still turn on", function()
    local DUI = login("forever")
    local AB = stub.actionbars
    DUI:Set("ActionBars", "bars.totem.sets", true); stub.RunTimers()
    T.truthy(AB.Totems.IsShaman()); T.truthy(AB.TotemSets.On()); T.truthy(AB.Totems.TimersOn())
end)

T.test("retail off: a learned spell never rewrites a bar slot", function()
    local DUI = login("retail", "PRIEST")
    local RU = stub.actionbars.RankUp
    stub.spells[331] = { name = "Healing Wave", rank = "Rank 1" }
    stub.spells[332] = { name = "Healing Wave", rank = "Rank 2" }
    stub.slots[1] = { texture = "tex331", spellID = 331 }
    T.falsy(RU.On())
    stub.FireEvent("LEARNED_SPELL_IN_SKILL_LINE", 332)
    stub.FireEvent("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
    stub.RunTimers(); stub.RunTimers()
    T.eq(stub.slots[1].spellID, 331, "the slot is the player's")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail off: bar pages follow the game's bonus bar, not Forever's form list", function()
    login("retail", "DRUID")
    T.isnil(stub.actionbars.Paging.FormConds())
    login("retail", "PRIEST")
    T.isnil(stub.actionbars.Paging.FormConds())
    login("forever", "PRIEST")
    T.truthy(stub.actionbars.Paging.FormConds(), "Forever keeps its priest pages")
end)

T.test("retail off: the rows for these are left off the options, and stay on Forever", function()
    login("retail")
    T.truthy(hidden("rankUp"))
    T.truthy(row("totemTimers"), "retail's summons use the timers too"); T.truthy(hidden("totemTimersElements"))
    login("forever")
    T.truthy(row("rankUp")); T.falsy(hidden("rankUp"))
    T.truthy(row("totemTimers")); T.truthy(row("totemTimersSize"))
end)
