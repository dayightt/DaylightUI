-- Enemy players the game shows as arena units (arena1, arena2...): on Forever a
-- battleground's flag and orb carriers, on retail your opponents in an arena too.
-- Daylight UI's frames replace the game's CompactArenaFrame: built like the focus
-- frame, angled like the target's (Stacks.lua; settings `arena`, `arenaText`).
-- Right-click sets focus, like the game's.

local _, ns = ...
local DUI = DaylightUI

local LEVEL = DUI.ForGame(20, 90)
local I = "Interface\\Icons\\"

local Arena = ns.Stacks.New{
    key = "arena",
    -- Forever: a flag or orb per team with room to spare. Retail: the game's own count.
    MAX = DUI.ForGame(3, 5),
    SLOTS = 3,
    SAMPLES = {
        { name = "Dalinar", class = "WARRIOR", reaction = 2, health = 58, healthValue = 2600, power = 30, powerToken = "RAGE",
          portraitClass = "WARRIOR", level = LEVEL, pvp = true, marker = 8,
          cast = { text = DUI.L["Shadow Bolt"], value = 0.35, icon = I .. "Spell_Shadow_ShadowBolt", kick = 0.8 } },
        { name = "Vivenna", class = "DRUID", reaction = 2, health = 86, healthValue = 1900, power = 64, powerValue = 1600, powerToken = "MANA",
          portraitClass = "DRUID", level = LEVEL, pvp = true },
    },
    Spec = function(i)
        return { unit = "arena" .. i, label = "PvP Frame", power = true, slant = "left", tab = true, marker = true,
                 portrait = true, range = true, styled = true, breath = DUI.IS_RETAIL or nil }
    end,
    -- The game's arena frames set focus on right-click (CompactArenaFrame.lua).
    Made = function(b) b:SetAttribute("*type2", "focus") end,
}
ns.Arena = Arena

function Arena.Create()
    Arena:Build("DaylightUIArenaHolder", DUI.ForGame("PvP Frames", "Arena Frames"),
        DUI.ForGame({ "TOPRIGHT", nil, "RIGHT", -240, 160 }, { "TOPRIGHT", nil, "RIGHT", -240, -44 }))
    -- One appeared, went out of sight or left. Redraw their frame.
    DUI.RegisterEvent("ARENA_OPPONENT_UPDATE", function(_, unit, what)
        local d = ns.module and ns.module.db
        if d and d.arena.enabled then ns.Blizzard.HideArena() end
        Arena:UnitChanged(unit)
        if DUI.IS_RETAIL then ns.ArenaParts.Seen(unit, what) end
    end)
    if DUI.IS_RETAIL then ns.ArenaParts.Start() end
end

DUI.RegisterTestPart("arena", DUI.ForGame("PvP frames", "Arena frames"), 35, function()
    local d = ns.module and ns.module.db
    return d ~= nil and Arena:On(d)
end)
