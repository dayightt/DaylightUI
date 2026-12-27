-- Riding a vehicle that has its own unit frame (DaylightUI_UnitFrames/Vehicle.lua):
-- your player frame shows the vehicle and the pet frame shows you, as the game's
-- own frames do.
local stub = require("stub")
local RW = require("retailworld")

local function errors() return tostring(stub.errors[1]) end

-- set = { ["player.healthColor"] = "class" }: options changed after login.
local function login(game, before, set)
    local DUI, ns = stub.Load({ game = game or "retail", module = true, before = function()
        if (game or "retail") == "retail" then RW.Player({ class = "MAGE" }) end
        stub.units.player = stub.units.player or { name = "Navani", class = "MAGE", isPlayer = true }
        local me = stub.units.player
        me.name, me.health, me.maxHealth, me.level = "Navani", 900, 1000, 80
        if before then before() end
    end })
    for path, v in pairs(set or {}) do DUI:Set("UnitFrames", path, v) end
    stub.RunTimers()
    return DUI, ns
end

-- The client gives the vehicle the "vehicle" and the "pet" token.
local function seat(more)
    local v = { name = "Drill Rig", reaction = 5, health = 30, maxHealth = 50, power = 7, maxPower = 20, powerType = 3, powerToken = "ENERGY", level = 80 }
    for k, x in pairs(more or {}) do v[k] = x end
    stub.units.vehicle, stub.units.pet = v, v
    stub.vehicle, stub.vehicleFrame = true, true
    return v
end
local function enter(more)
    local v = seat(more)
    stub.FireEvent("UNIT_PET", "player")
    stub.FireEvent("UNIT_ENTERED_VEHICLE", "player", true, true, 0, "Vehicle-1", true, false)
    stub.UnitWatch()
    stub.RunTimers()
    return v
end
local function leave()
    stub.units.vehicle, stub.units.pet = nil, nil
    stub.vehicle, stub.vehicleFrame, stub.vehicleHidesPet = nil, nil, nil
    stub.FireEvent("UNIT_EXITED_VEHICLE", "player")
    stub.FireEvent("UNIT_PET", "player")
    stub.UnitWatch()
    stub.RunTimers()
end

local function range(bar) local _, max = bar:GetMinMaxValues(); return stub.Plain(max) end

T.test("vehicle: the player frame shows the vehicle's health, power and name", function()
    local _, ns = login()
    local f = ns.frames.player
    T.eq(range(f.health), 1000)
    local v = enter()
    T.eq(range(f.health), 50, "the vehicle's health bar")
    T.eq(range(f.power), 20, "and its power")
    T.eq(f.nameText:GetText(), "Drill Rig")
    v.health = 12
    stub.FireEvent("UNIT_HEALTH", "vehicle")
    T.eq(stub.Plain(f.health:GetValue()), 12, "it follows the vehicle's own events")
    T.eq(#stub.errors, 0, errors())
end)

T.test("vehicle: the frame keeps your color, your fight and no level", function()
    local _, ns = login(nil, nil, { ["player.healthColor"] = "class", ["player.showLevel"] = true, ["player.showCombat"] = true })
    local f = ns.frames.player
    local r, g, b = f.health:GetStatusBarColor()
    enter()
    local r2, g2, b2 = f.health:GetStatusBarColor()
    T.near(r, r2, 0.001); T.near(g, g2, 0.001); T.near(b, b2, 0.001)
    T.falsy(f.status.levelText:IsShown(), "the game shows no level on a vehicle")
    stub.EnterCombat()
    T.truthy(f.status.icons.combat:IsShown(), "you are the one fighting")
    T.eq(#stub.errors, 0, errors())
end)

T.test("vehicle: a click on the frame targets the vehicle, and the pet's targets you", function()
    local _, ns = login()
    T.eq(ns.frames.player:GetAttribute("toggleForVehicle"), true)
    T.eq(ns.frames.pet:GetAttribute("toggleForVehicle"), true)
end)

T.test("vehicle: the pet frame shows you while you ride", function()
    local _, ns = login()
    enter()
    local p = ns.frames.pet
    T.truthy(p:IsShown())
    T.eq(range(p.health), 1000, "your health")
    T.eq(p.nameText:GetText(), "Navani")
    leave()
    T.falsy(p:IsShown(), "no pet out: gone with the vehicle")
    T.eq(#stub.errors, 0, errors())
end)

T.test("vehicle: one that hides the pet frame hides it, and it is back after", function()
    local _, ns = login(nil, function() stub.units.pet = { name = "Boar", health = 5, maxHealth = 10, reaction = 5 } end)
    stub.UnitWatch()
    local p = ns.frames.pet
    T.truthy(p:IsShown())
    stub.vehicle, stub.vehicleHidesPet = true, true
    stub.FireEvent("UNIT_ENTERED_VEHICLE", "player", false, true, 0, "Vehicle-1", true, false)
    stub.UnitWatch()
    T.falsy(p:IsShown())
    T.eq(range(ns.frames.player.health), 1000, "a seat with no frame of its own: still you")
    stub.vehicle, stub.vehicleHidesPet = nil, nil
    stub.FireEvent("UNIT_EXITED_VEHICLE", "player")
    stub.UnitWatch()
    T.truthy(p:IsShown())
    T.eq(p.nameText:GetText(), "Boar")
end)

T.test("vehicle: getting in and out in a fight touches nothing protected", function()
    local _, ns = login()
    stub.EnterCombat()
    enter()
    T.eq(range(ns.frames.player.health), 50)
    stub.vehicleHidesPet = true
    stub.FireEvent("UNIT_ENTERED_VEHICLE", "player", true, true, 0, "Vehicle-1", true, false)
    leave()
    T.eq(range(ns.frames.player.health), 1000, "yours again")
    T.eq(ns.frames.player.nameText:GetText(), "Navani")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(ns.frames.pet.__unitWatch, "the pet frame is watched again")
    T.eq(#stub.errors, 0, errors())
end)

T.test("vehicle: secret health in a fight goes straight to the bar", function()
    local _, ns = login()
    stub.EnterCombat()
    enter({ secret = true })
    stub.FireEvent("UNIT_HEALTH", "vehicle")
    stub.FireEvent("UNIT_POWER_FREQUENT", "vehicle", "ENERGY")
    T.eq(#stub.errors, 0, errors())
end)

T.test("vehicle: a reload inside one comes up as the vehicle", function()
    local _, ns = login(nil, function() seat() end)
    stub.FireEvent("PLAYER_ENTERING_WORLD", false, true)
    stub.RunTimers()
    T.eq(range(ns.frames.player.health), 50)
    T.eq(ns.frames.player.nameText:GetText(), "Drill Rig")
end)

T.test("vehicle: Fade until full health waits for the vehicle's health", function()
    local _, ns = login(nil, nil, { ["player.fade.fullHealth"] = true })
    enter()
    stub.now = (stub.now or 0) + 10
    T.eq(ns.HealthWake("player"), false)
    stub.FireEvent("UNIT_HEALTH", "vehicle")
    T.eq(ns.HealthWake("player"), true, "the frame shows the vehicle, so its health wakes it")
end)

T.test("vehicle: the pet frame switched off stays off", function()
    local _, ns = login(nil, nil, { ["pet.enabled"] = false })
    enter()
    T.falsy(ns.frames.pet:IsShown())
end)

T.test("vehicle: on Forever nothing listens and nothing changes", function()
    local _, ns = login("forever")
    T.isnil(ns.frames.player:GetAttribute("toggleForVehicle"))
    T.falsy(ns.Vehicle.On())
    stub.units.vehicle = { name = "Ship", health = 1, maxHealth = 2 }
    stub.vehicleFrame = true
    stub.FireEvent("UNIT_ENTERED_VEHICLE", "player")
    T.eq(range(ns.frames.player.health), 1000)
    T.eq(#stub.errors, 0, errors())
end)
