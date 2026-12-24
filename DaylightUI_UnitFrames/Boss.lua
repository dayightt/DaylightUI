-- Boss frames, retail only: the encounter's units (boss1 to boss5) on Daylight
-- UI's own frames in place of the game's. Forever has no boss units, so nothing
-- is made there.

local _, ns = ...
local DUI = DaylightUI

local I = "Interface\\Icons\\"
local CAST = { text = DUI.L["Shadow Bolt"], value = 0.55, icon = I .. "Spell_Shadow_ShadowBolt", kick = 0.8 }

local Boss = ns.Stacks.New{
    key = "boss",
    MAX = 5,     -- the game's own container has five
    SLOTS = 3,   -- most fights have fewer
    SAMPLES = {
        { name = "Odium", reaction = 2, health = 72, healthValue = 1840000, power = 60, powerToken = "MANA", level = -1, marker = 8,
          classification = "worldboss", threat = "aggro", cast = CAST },
        { name = "Moash", reaction = 2, health = 41, healthValue = 960000, power = 85, powerToken = "ENERGY", level = -1, cast = CAST },
        { name = "Lezian", reaction = 2, health = 88, healthValue = 2210000, power = 20, powerToken = "RAGE", level = -1 },
    },
    Spec = function(i)
        return { unit = "boss" .. i, label = "Boss Frame", power = true, slant = "left", tab = true, marker = true,
                 portrait = true, range = true, threat = true, styled = true, breath = true }
    end,
}
ns.Boss = Boss

function Boss.Create()
    if not DUI.IS_RETAIL then return end
    Boss:Build("DaylightUIBossHolder", "Boss Frames", { "TOPRIGHT", nil, "RIGHT", -240, 64 })   -- under your debuffs, over the target
    -- A fight started or its next phase put someone else on a boss token, or one
    -- can be targeted again: the token stays, so the frame is read again.
    DUI.RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function() Boss:UnitChanged() end)
    DUI.RegisterEvent("UNIT_TARGETABLE_CHANGED", function(_, unit)
        if ns.OurUnit(unit) and string.find(unit, "^boss%d") then Boss:UnitChanged(unit) end
    end)
end

if DUI.IS_RETAIL then
    DUI.RegisterTestPart("boss", "Boss frames", 34, function()
        local d = ns.module and ns.module.db
        return d ~= nil and Boss:On(d)
    end)
end
