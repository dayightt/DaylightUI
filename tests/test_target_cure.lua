local stub = require("stub")

-- The target's debuffs from others are two client groups: the ones you can
-- dispel (cure, by the client's RAID_PLAYER_DISPELLABLE) and the rest. With
-- the rows short of room the rest used to claim it all, so on a friend a curse
-- a mage can remove (cure for the mage, rest for a warrior) showed on the
-- warrior's frame and never on the mage's. The other way round, everyone else's
-- never showed on a friend at all: the three take turns there now.

-- 30 px icons, 3 px gap, 6 a row, 2 rows: room for 12. Your 8 first, then 4.
local CFG = { debuffSize = 30, debuffSpacing = 3, debuffs = true, debuffFilter = "all", maxDebuffs = 8,
              maxOtherDebuffs = 4, debuffRows = 2, debuffPerRow = 6, buffSize = 18, buffs = true, maxBuffs = 6 }

local FRIEND = { name = "Ally", isPlayer = true, class = "WARRIOR", reaction = 5 }
local ENEMY = { name = "Defias Pillager", isPlayer = false, reaction = 2 }

local function setup()
    local _, ns = stub.Load({ module = true, login = false })
    local target = CreateFrame("Frame", "FakeTarget", UIParent)
    target:SetSize(220, 48)
    target.spec = { slant = "left" }
    local set = ns.Auras.Create(target, "left")
    ns.Auras.Apply(set, CFG)
    ns.Auras.Place(set, target)
    return set, ns, target
end

local function counts(set)
    local g = set.debuffs.__groups
    return g.mine.max, g.cure.max, g.rest.max
end

T.test("short rows on a friend: the debuffs you can dispel get room before the rest", function()
    local set, ns = setup()
    stub.units.target = FRIEND
    ns.Auras.Refresh(set)
    local mine, cure, rest = counts(set)
    T.eq(cure, 4, "the curse a mage can remove has room")
    T.eq(rest, 4, "and so do the ones nobody can")
    T.eq(mine, 4, "yours take what's left")
end)

T.test("short rows on an enemy: the rest keep every icon they had", function()
    local set, ns = setup()
    stub.units.target = ENEMY
    ns.Auras.Refresh(set)
    local mine, cure, rest = counts(set)
    T.eq(mine, 8); T.eq(rest, 4); T.eq(cure, 0)
end)

T.test("yourself as the target counts as a friend", function()
    local set, ns = setup()
    stub.units.target = { name = "Me", isPlayer = true, class = "MAGE", reaction = 5 }
    ns.Auras.Refresh(set)
    local _, cure = counts(set)
    T.eq(cure, 4)
end)

T.test("switching between a friend and an enemy swaps the two counts; the rows keep their height", function()
    local set, ns, target = setup()
    stub.units.target = ENEMY
    ns.Auras.Refresh(set)
    local h = ns.Auras.Height(set, "debuff")
    local top = ns.Auras.Place(set, target)
    stub.units.target = FRIEND
    ns.Auras.Refresh(set)
    T.eq(ns.Auras.Height(set, "debuff"), h, "same reserved rows")
    T.eq(ns.Auras.Place(set, target), top, "nothing above moves")
    local _, cure, rest = counts(set)
    T.eq(cure, 4); T.eq(rest, 4)
    stub.units.target = ENEMY
    ns.Auras.Refresh(set)
    _, cure, rest = counts(set)
    T.eq(cure, 0); T.eq(rest, 4, "back as it always was")
end)

T.test("with room for all, a friend's rows are what they always were", function()
    local set, ns = setup()
    stub.units.target = FRIEND
    local cfg = {}
    for k, v in pairs(CFG) do cfg[k] = v end
    cfg.debuffRows = 6
    ns.Auras.Apply(set, cfg)
    ns.Auras.Refresh(set)
    local mine, cure, rest = counts(set)
    T.eq(mine, 8); T.eq(cure, 4); T.eq(rest, 4)
end)

T.test("no target: the order stays the list's", function()
    local set, ns = setup()
    stub.units.target = nil
    ns.Auras.Refresh(set)
    local _, cure, rest = counts(set)
    T.eq(rest, 4); T.eq(cure, 0)
end)

T.test("the real target frame: a friend picked mid-fight gets its dispellable debuffs counted at once", function()
    local DUI, ns = stub.Load({ module = true })
    DUI:Set("UnitFrames", "targetAuras.debuffPerRow", 4)
    DUI:Set("UnitFrames", "targetAuras.debuffRows", 3)
    stub.RunTimers()
    local g = ns.auras.debuffs.__groups
    -- 4 a row, 3 rows: room for 12, your 8 first.
    T.eq(g.mine.max, 8)
    stub.units.target = ENEMY
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(g.rest.max, 4); T.eq(g.cure.max, 0)
    stub.EnterCombat()
    stub.units.target = FRIEND
    T.noerror(function() stub.FireEvent("PLAYER_TARGET_CHANGED") end)
    T.eq(g.cure.max, 4, "counts may change in a fight")
    T.eq(g.rest.max, 4)
    stub.LeaveCombat()
end)
