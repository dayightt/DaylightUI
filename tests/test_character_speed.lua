local stub = require("stub")
local CW = require("charworld")
local CR = require("charworld_retail")

-- An open character window redraws only its stats when only a stat moved.

local HUNTER_PET = { name = "Fang", level = 58, family = "Wolf", hunter = true, loyalty = "Loyalty Level 3",
                     xp = 1200, xpNeed = 5000, mood = 3, damage = 125, rate = 1 }

local function open(game, spec)
    local world = (game == "retail" and CR or CW).world(spec or { class = game == "retail" and "PALADIN" or "WARRIOR", specIndex = 2,
        items = { Head = CW.item("Helm", { level = 60 }) } })
    stub.Load({ character = true, game = game, before = world })
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false)
    stub.RunTimers()
    local ns = stub.character
    if game == "retail" then DaylightUI:Set("Character", "enabled", true); stub.RunTimers() end
    ToggleCharacter("PaperDollFrame")
    ns.Follow.Tick()
    stub.RunTimers()
    return ns, ns.window.pages.character
end

local function count(t, name, work)
    local n, real = 0, t[name]
    t[name] = function(...) n = n + 1; return real(...) end
    local ok, err = pcall(work)
    t[name] = real
    if not ok then error(err, 0) end
    return n
end

local function valueOf(page, group, id)
    for _, r in ipairs(page.stats.groups[group].rows) do
        if r.row and r.row.id == id and r:IsShown() then return r.value:GetText() end
    end
end

local STATS = { "UNIT_STATS", "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER", "UNIT_ATTACK_SPEED", "UNIT_DAMAGE", "UNIT_RANGEDDAMAGE",
    "UNIT_RESISTANCES", "COMBAT_RATING_UPDATE", "UNIT_MAXHEALTH", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_SPELL_HASTE",
    "SPELL_POWER_CHANGED" }

T.test("character speed: a stat event reads no gear again, and the stat still follows", function()
    local ns, page = open()
    for i, e in ipairs(STATS) do
        CW.state.stats.crit = 20 + i
        T.eq(count(ns.Gear, "All", function() stub.FireEvent(e, "player"); stub.RunTimers() end), 0, e)
        T.eq(valueOf(page, "attack", "crit"), string.format("%.2f%%", 20 + i), e)
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("character speed: the same on retail, main stats and the big numbers both", function()
    local ns, page = open("retail")
    for i, e in ipairs(STATS) do
        CW.state.retail.haste, CW.state.stats.stat[1][2] = 20 + i, 500 + i
        T.eq(count(ns.Gear, "All", function() stub.FireEvent(e, "player"); stub.RunTimers() end), 0, e)
        T.eq(valueOf(page, "enhancements", "haste"), string.format("%.1f%%", 20 + i), e)
        T.eq(valueOf(page, "attributes", "str"), tostring(500 + i), e)
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("character speed: gear and its stats changing together draw the page once, whichever came first", function()
    local ns, page = open()
    for i, order in ipairs({ { "UNIT_STATS", "UPDATE_INVENTORY_DURABILITY" }, { "UPDATE_INVENTORY_DURABILITY", "UNIT_STATS" } }) do
        CW.state.stats.crit = 30 + i
        local gear = 0
        local stats = count(ns.CharacterPage, "RefreshStats", function()
            gear = count(ns.Gear, "All", function()
                for _, e in ipairs(order) do stub.FireEvent(e, "player") end
                stub.RunTimers()
            end)
        end)
        T.eq(gear .. " / " .. stats, "1 / 1")
        T.eq(valueOf(page, "attack", "crit"), string.format("%.2f%%", 30 + i))
    end
end)

T.test("character speed: a stat moving right after a whole refresh is still drawn", function()
    local ns, page = open()
    stub.FireEvent("UNIT_STATS", "player")
    ns.Window.Refresh(true)
    CW.state.stats.crit = 44
    stub.FireEvent("COMBAT_RATING_UPDATE")
    stub.RunTimers()
    T.eq(valueOf(page, "attack", "crit"), "44.00%")
end)

T.test("character speed: the item level in the footer follows on its own event", function()
    local _, page = open()
    CW.state.stats.avg = CW.state.stats.avg + 7
    stub.FireEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")
    stub.RunTimers()
    T.eq(page.foot.levelShown, math.floor(CW.state.stats.avg))
end)

T.test("character speed: a level that counts only after its event still reaches the header", function()
    local ns = open()
    local level = UnitLevel("player")
    stub.FireEvent("PLAYER_LEVEL_UP", level + 1)
    stub.RunTimers()
    stub.units.player.level = level + 1
    stub.FireEvent("UNIT_MAXHEALTH", "player")
    stub.RunTimers()
    T.truthy(ns.window.sub:GetText():find(tostring(level + 1), 1, true), ns.window.sub:GetText())
    stub.units.player.level = level
end)

T.test("character speed: stats hidden in a fight draw without an error and come back after it", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local _, page = open(game ~= "forever" and game or nil)
        CW.state.secret = true
        stub.EnterCombat()
        stub.RunTimers()
        for _, e in ipairs(STATS) do stub.FireEvent(e, "player") end
        stub.RunTimers()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        CW.state.secret = false
        CW.state.stats.crit, CW.state.stats.rcrit = 33, 33
        stub.LeaveCombat()
        stub.RunTimers()
        local shown = game == "retail" and valueOf(page, "enhancements", "crit") or valueOf(page, "attack", "crit")
        T.eq(shown, game == "retail" and "33.0%" or "33.00%")
    end
end)

T.test("character speed: the Pet page is still filled whole by a stat event", function()
    local ns = open(nil, { class = "HUNTER", pet = HUNTER_PET })
    ns.Window.ShowPage("pet")
    stub.RunTimers()
    local pet = ns.Window.pages.pet
    for _, unit in ipairs({ "pet", "player" }) do
        T.eq(count(pet, "Refresh", function() stub.FireEvent("UNIT_ATTACK_POWER", unit); stub.RunTimers() end), 1, unit)
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
