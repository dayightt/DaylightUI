-- Riding a vehicle that brings its own unit frame: your player frame shows the
-- vehicle's health, power, name and portrait, and the pet frame shows you, like
-- the game's PlayerFrame.lua. The frame's look, level, leader, role, marker and
-- combat glow stay yours. Retail only: Forever has no such vehicles.

local _, ns = ...
local DUI = DaylightUI
local UF = ns.UF

local Vehicle = {}
ns.Vehicle = Vehicle

local riding, petHidden = false, false

local function ask(fn)
    if type(fn) ~= "function" then return false end
    local v = fn("player")
    return not (issecretvalue and issecretvalue(v)) and v == true
end

-- Whether your frame shows a vehicle right now.
function Vehicle.On() return riding end

-- Some vehicles hide the pet frame altogether.
function Vehicle.HidesPet() return petHidden end

-- The frame ("player" or "pet") that shows this unit now.
function Vehicle.FrameOf(unit)
    if unit == "vehicle" then return "player" end
    if riding and unit == "player" then return "pet" end
    return unit
end

local function point(f, unit)
    if not f or f.unitToken == unit then return end
    f.unitToken = unit
    UF.RegisterUnitEvents(f)
end

-- The clicks need nothing here: the game swaps them itself (toggleForVehicle).
function Vehicle.Update()
    local me, pet = ns.frames.player, ns.frames.pet
    if not me then return end
    local on = ask(UnitHasVehiclePlayerFrameUI)
    local was = riding
    riding = on
    me.riding = on or nil
    point(me, on and "vehicle" or "player")
    point(pet, on and "player" or "pet")
    if on or was then
        UF.UpdateAll(me, true)
        UF.UpdateCost(me)
        ns.WatchHealth(on)
        if pet then UF.UpdateAll(pet, true) end
        if ns.petAuras then
            for _, c in ipairs({ ns.petAuras.debuffs or false, ns.petAuras.buffs or false }) do
                if c then ns.Auras.Point(c, on and "player" or "pet") end
            end
        end
    end
    -- Hiding it is protected, so in a fight it waits for the end.
    local hide = ask(UnitInVehicleHidesPetFrame)
    if hide ~= petHidden and pet then
        petHidden = hide
        DUI.AfterCombat(function()
            local db = ns.module and ns.module.db
            if pet.test or not db then return end
            ns.SetEnabled(pet, db.pet.enabled ~= false)
        end, "vehicle.pet")
    end
end

function Vehicle.Create()
    if not DUI.IS_RETAIL then return end
    DUI.AfterCombat(function()
        for _, unit in ipairs({ "player", "pet" }) do
            local f = ns.frames[unit]
            if f then f:SetAttribute("toggleForVehicle", true) end
        end
    end)
    local function mine(_, unit) if unit == "player" then Vehicle.Update() end end
    for _, e in ipairs({ "UNIT_ENTERED_VEHICLE", "UNIT_EXITING_VEHICLE", "UNIT_EXITED_VEHICLE" }) do DUI.RegisterEvent(e, mine) end
    DUI.RegisterEvent("PLAYER_ENTERING_WORLD", Vehicle.Update)
    Vehicle.Update()
end
