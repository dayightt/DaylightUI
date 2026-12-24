-- Lists Daylight UI keeps by hand for WoW: Forever, and what stands in for each
-- on retail. Where retail's client can pick the auras itself (its spell data
-- flags them), Daylight UI asks it and keeps no list.
local stub = require("stub")
local shows = require("aura_rules")

local ALLY = { canAssist = true, groupMember = true }
local ENEMY = { canAssist = false, groupMember = false }

local function plate(i)
    local np = CreateFrame("Frame", "NamePlate" .. i, UIParent)
    np.UnitFrame = CreateFrame("Frame", nil, np)
    np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    np.UnitFrame.WidgetContainer = CreateFrame("Frame", nil, np.UnitFrame)
    np.UnitFrame.name = np.UnitFrame:CreateFontString(nil, "OVERLAY")
    function np:CanChangeHitTestPoints() return true end
    function np:SetAllHitTestPoints() end
    function np:SetHitTestPoints() end
    function np:ClearAllHitTestPoints() end
    function np:SetStackingBoundsFrame() end
    function np.UnitFrame.UpdateHitTestArea() end
    return np
end

-- One hostile mob's plate on screen.
local function login(opts)
    local np
    opts.nameplates = true
    opts.before = function()
        _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
            if unit ~= "nameplate1" then return nil end
            np = np or plate(1)
            return np
        end }
        _G.issecure = function() return false end
        _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
        _G.UnitReaction = function(u) local x = stub.units[u]; return x and x.reaction end
        _G.UnitPlayerControlled = function(u) local x = stub.units[u]; return x ~= nil and x.isPlayer == true end
        _G.IsInInstance = function() return false end
        stub.units = {
            player = { name = "Me", class = "PRIEST", isPlayer = true },
            nameplate1 = { name = "Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 },
        }
    end
    stub.Load(opts)
    stub.RunTimers()
end

T.test("retail data: an enemy's big defensive is the client's pick, no spell list", function()
    stub.Load({ game = "retail", nameplates = true })
    local kind = stub.nameplates.Auras.KINDS.defensives
    T.eq(kind.filter, "HELPFUL|BIG_DEFENSIVE")
    T.eq(kind.candidateFilters, nil, "no id list: it would match nothing on an enemy anyway")
    local group = { filter = kind.filter, opts = { candidateFilters = kind.candidateFilters } }
    -- A spell no classic list holds, on an enemy whose auras are secret in a fight.
    T.truthy(shows(group, ENEMY, { spellId = 48792, bigDefensive = true, secret = true }), "Icebound Fortitude on an enemy Death Knight")
    T.truthy(shows(group, ALLY, { spellId = 115203, bigDefensive = true }), "Fortifying Brew on a friendly Monk")
    T.falsy(shows(group, ENEMY, { spellId = 1459 }), "an ordinary buff stays out")
end)

T.test("retail data: Forever keeps its named defensives", function()
    stub.Load({ nameplates = true })
    local kind = stub.nameplates.Auras.KINDS.defensives
    T.eq(kind.filter, "HELPFUL")
    T.truthy(kind.candidateFilters.includeSpellIDs[642], "Divine Shield")
end)

T.test("retail data: a plate going from a mob to a player and back swaps the slot's group", function()
    login({ game = "retail" })
    local NP = stub.nameplates
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    stub.RunTimers()
    local p = NP.Manager.byUnit.nameplate1
    local big = p.auras.defensives.__groups.big
    T.eq(big.filter, "HELPFUL|!DISPELLABLE", "a mob: its buffs nobody can dispel")
    stub.units.nameplate1.isPlayer, stub.units.nameplate1.class = true, "MAGE"
    NP.Auras.SetUnit(p, "nameplate1")
    T.eq(big.filter, "HELPFUL|BIG_DEFENSIVE", "an enemy player: the client's pick")
    T.eq(big.opts and big.opts.candidateFilters, nil, "and the mob's time limit is gone")
    stub.units.nameplate1.isPlayer = false
    NP.Auras.SetUnit(p, "nameplate1")
    T.eq(big.filter, "HELPFUL|!DISPELLABLE", "back on a mob")
end)

T.test("retail data: heals and shields on a party tile are the client's pick for every class", function()
    local _, ns = stub.Load({ game = "retail", module = true })
    local group
    for _, g in ipairs(ns.Auras.KINDS.tilebuff.groups) do if g.key == "heals" then group = g end end
    T.eq(group.filter, "HELPFUL|PLAYER|RAID_IN_COMBAT")
    T.eq(group.ids, nil, "no id list: a class without one would show nothing")
    local g = { filter = group.filter, opts = {} }
    T.truthy(shows(g, ALLY, { spellId = 119611, mine = true, raidInCombat = true }), "your Renewing Mist")
    T.falsy(shows(g, ALLY, { spellId = 119611, mine = false, raidInCombat = true }), "another Monk's")
    T.falsy(shows(g, ALLY, { spellId = 1459, mine = true }), "your Arcane Intellect is not a heal")
end)

T.test("retail data: Forever's heals and shields keep their list", function()
    local _, ns = stub.Load({ module = true })
    local group
    for _, g in ipairs(ns.Auras.KINDS.tilebuff.groups) do if g.key == "heals" then group = g end end
    T.eq(group.filter, "HELPFUL|PLAYER")
    T.eq(type(group.ids), "function")
    stub.units.player = { name = "Me", class = "PRIEST", isPlayer = true }
    T.truthy(group.ids()[139], "Renew")
end)

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE",
    "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }

-- A retail character who knows exactly these spells (id -> true).
local function knows(class, ids)
    stub.units.player = { name = "Me", class = class, isPlayer = true }
    _G.C_SpellBook = _G.C_SpellBook or {}
    _G.C_SpellBook.IsSpellKnown = function(id) return ids[id] == true end
end

T.test("retail data: every class has its interrupt", function()
    local DUI = stub.Load({ game = "retail" })
    for _, class in ipairs(CLASSES) do T.truthy(DUI.Interrupt.SPELLS[class], class) end
    knows("DEATHKNIGHT", { [47528] = true })
    stub.FireEvent("SPELLS_CHANGED")
    T.eq(DUI.Interrupt.Spell(), 47528, "Mind Freeze")
    -- A Fury warrior has no berserker stance to be in.
    knows("WARRIOR", { [6552] = true })
    _G.GetShapeshiftForm = function() return 0 end
    stub.FireEvent("SPELLS_CHANGED")
    T.eq(DUI.Interrupt.Spell(), 6552, "Pummel in any stance")
    -- Skull Bash needs cat or bear form.
    knows("DRUID", { [106839] = true })
    _G.GetShapeshiftFormID = function() return 31 end
    stub.FireEvent("SPELLS_CHANGED")
    T.eq(DUI.Interrupt.Spell(), nil, "not from moonkin form")
    _G.GetShapeshiftFormID = function() return 1 end
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM")
    T.eq(DUI.Interrupt.Spell(), 106839, "in cat form")
end)

T.test("retail data: each healer's first indicator squares are heals on its own list", function()
    local _, ns = stub.Load({ game = "retail", module = true })
    local H = ns.HealSpells
    for _, class in ipairs({ "PRIEST", "DRUID", "SHAMAN", "PALADIN", "MONK", "EVOKER" }) do
        stub.units.player = { name = "Me", class = class, isPlayer = true }
        T.truthy(#H.Mine() >= 4, class .. " has heals to pick from")
        for i, id in ipairs(H.PRESET[class]) do
            T.eq(H.SpellFor(i, "auto"), id, class)
            local listed
            for _, f in ipairs(H.CLASSES[class]) do listed = listed or f[1] == id end
            T.truthy(listed, class .. ": " .. id .. " is on its list")
        end
    end
    stub.units.player = { name = "Me", class = "EVOKER", isPlayer = true }
    T.truthy(H.Ranks(366155)[367364], "the Reversion an Echo leaves lights the same square")
end)

T.test("retail data: a monk's and an evoker's range is their heal's", function()
    local _, ns = stub.Load({ game = "retail", module = true })
    knows("MONK", { [116670] = true })
    ns.UF.ResolveRangeSpell()
    T.eq(ns.UF.rangeSpell, 116670)
    knows("EVOKER", { [361469] = true })
    ns.UF.ResolveRangeSpell()
    T.eq(ns.UF.rangeSpell, 361469, "Devastation has no Reversion")
end)

T.test("retail data: the global cooldown and channel ticks use retail's spells", function()
    local _, ns = stub.Load({ game = "retail", module = true })
    T.eq(ns.CastBar.GCD_SPELL, 61304)
    T.eq(ns.CastBar.CHANNEL_TICKS[356995], 3, "Disintegrate")
    T.eq(ns.CastBar.CHANNEL_TICKS[15407], 6, "Mind Flay ticks more often than Forever's")
    T.eq(ns.CastBar.CHANNEL_TICKS[689], nil, "Forever's Drain Life")
    _, ns = stub.Load({ module = true })
    T.eq(ns.CastBar.GCD_SPELL, 29515)
    T.eq(ns.CastBar.CHANNEL_TICKS[15407], 3)
end)

T.test("retail data: every class has attacks to judge an enemy's distance by", function()
    login({ game = "retail" })
    for _, class in ipairs(CLASSES) do T.truthy(stub.nameplates.Range.SPELLS[class], class) end
end)

T.test("retail data: the execute range opens where your finisher does", function()
    login({ game = "retail" })
    local Plate, ns = stub.nameplates.Plate, stub.nameplates
    local p = { friendly = false }
    ns.cfg.execute = "auto"
    knows("HUNTER", { [53351] = true })
    Plate.ExecuteSpellsChanged()
    T.eq(Plate.ExecutePct(p), 0.2, "Kill Shot")
    knows("DEATHKNIGHT", { [343294] = true })
    Plate.ExecuteSpellsChanged()
    T.eq(Plate.ExecutePct(p), 0.35, "Soul Reaper")
    -- Massacre puts another Execute in its place, open from 35%.
    knows("WARRIOR", { [163201] = true })
    _G.C_Spell.GetOverrideSpell = function(id) return id == 163201 and 281000 or id end
    Plate.ExecuteSpellsChanged()
    T.eq(Plate.ExecutePct(p), 0.35, "Massacre")
    ns.cfg.executePct = 0.25
    T.eq(Plate.ExecutePct(p), 0.25, "your own number wins")
    knows("ROGUE", {})
    Plate.ExecuteSpellsChanged()
    T.eq(Plate.ExecutePct(p), nil, "a class without one")
end)
