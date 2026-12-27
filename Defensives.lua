-- The big defensives by spell id, every rank, for the client that tags none of
-- its own spells as one (WoW: Forever). Retail's client knows them itself and
-- answers through its BIG_DEFENSIVE filter. Used by nameplates and the party
-- and raid tiles.

local _, DUI = ...

local Defensives = { SPELLS = {} }
DUI.Defensives = Defensives

for _, id in ipairs({
    642, 1020,              -- Divine Shield
    498, 5573,              -- Divine Protection
    1022, 5599, 10278,      -- Blessing of Protection
    19752,                  -- Divine Intervention
    11958, 45438,           -- Ice Block
    5277, 26669,            -- Evasion
    31224,                  -- Cloak of Shadows
    871,                    -- Shield Wall
    12975,                  -- Last Stand
    23920,                  -- Spell Reflection
    22812,                  -- Barkskin
    19263,                  -- Deterrence
    33206,                  -- Pain Suppression
    3169,                   -- Limited Invulnerability Potion
}) do Defensives.SPELLS[id] = true end
