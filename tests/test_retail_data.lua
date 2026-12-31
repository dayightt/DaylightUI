-- Lists Daylight UI keeps by hand for WoW: Forever, and what stands in for each
-- on retail. Where retail's client can pick the auras itself (its spell data
-- flags them), Daylight UI asks it and keeps no list.
local stub = require("stub")
local shows = require("aura_rules")
local RW = require("retailworld")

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
local function login(opts, extra)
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
        if extra then extra() end
    end
    stub.Load(opts)
    stub.RunTimers()
end

-- The same on retail, playing a class.
local function world(me, extra)
    login({ game = "retail" }, function()
        stub.units.player.class = me.class
        extra()
    end)
    return stub.nameplates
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

local function category(BL, id)
    local get = C_Spell.GetSpellName
    -- The client names a spell; the fake one names each by its id.
    C_Spell.GetSpellName = function(i) return "spell " .. i end
    BL.Data.Forget()
    local cat = BL.Data.Lookup("spell " .. id)
    local shared = BL.Data.Shared("spell " .. id)
    C_Spell.GetSpellName = get
    return cat, shared
end

T.test("retail data: buffs sort into retail's classes, food and flasks", function()
    stub.Load({ game = "retail", buffs = true })
    local BL = stub.buffs
    for id, want in pairs({ [1459] = "mage", [21562] = "priest", [1126] = "druid", [6673] = "warrior",
        [462854] = "shaman", [381732] = "evoker", [119611] = "monk", [48792] = "deathknight",
        [104280] = "consumable", [1235110] = "consumable", [1234969] = "consumable" }) do
        local cat = category(BL, id)
        T.eq(cat, want, "spell " .. id)
    end
    local valid = {}
    for _, def in ipairs(BL.Categories.DEFAULTS) do valid[def.id] = true end
    for cat in pairs(BL.SEED_SPELLS) do T.truthy(valid[cat], cat .. " is a category") end
end)

T.test("retail data: Forever's buff categories stay as they were", function()
    stub.Load({ buffs = true })
    local BL = stub.buffs
    T.eq(#BL.Categories.DEFAULTS, 13)
    T.eq(BL.Categories.Get("monk"), nil)
    T.eq(BL.SEED_SPELLS.monk, nil)
end)

T.test("retail data: a Forever profile on retail gains the four classes once, before Weapon", function()
    stub.Load({ game = "retail", buffs = true })
    local BL = stub.buffs
    local C = BL.Categories
    T.truthy(C.Get("deathknight") and C.Get("evoker"), "a new profile has them")
    T.eq(C.Label("deathknight"), "Death Knight")
    -- What a profile brought over from Forever holds: nine classes, one of them renamed.
    BL.DB.retailClasses = nil
    for _, id in ipairs({ "deathknight", "monk", "demonhunter", "evoker" }) do
        BL.DB.categories[id] = nil
        for i = #BL.DB.categoryOrder, 1, -1 do
            if BL.DB.categoryOrder[i] == id then table.remove(BL.DB.categoryOrder, i) end
        end
    end
    BL.DB.categories.mage.name = "Wizards"
    C.Seed()
    local at = {}
    for i, id in ipairs(C.Order()) do T.isnil(at[id], id .. " is listed once"); at[id] = i end
    T.truthy(at.monk and at.monk < at.weapon and at.monk > at.druid, "with the other classes")
    T.eq(C.Get("mage").name, "Wizards", "what the player changed stays")
    -- Deleting one is the player's choice: it doesn't come back.
    BL.DB.categories.monk = nil
    table.remove(BL.DB.categoryOrder, at.monk)
    C.Seed()
    T.isnil(C.Get("monk"))
end)

T.test("retail data: retail's totems are badges in their element's color", function()
    local names = { [192058] = "Capacitor Totem", [98008] = "Spirit Link Totem", [108280] = "Healing Tide Totem",
        [192222] = "Liquid Magma Totem", [51485] = "Earthgrab Totem" }
    local ns = world({ class = "SHAMAN" }, function()
        C_Spell.GetSpellName = function(id) return names[id] end
    end)
    stub.units.nameplate1 = { name = "Capacitor Totem", enemy = true }
    T.eq(ns.Minion.Element("nameplate1"), "air")
    for name, element in pairs({ ["Spirit Link Totem"] = "air", ["Healing Tide Totem"] = "water",
        ["Liquid Magma Totem"] = "fire", ["Earthgrab Totem"] = "earth" }) do
        stub.units.nameplate1.name = name
        T.eq(ns.Minion.Element("nameplate1"), element, name)
    end
end)

T.test("retail data: a rogue with seven combo points has seven pips on the target's plate, a new one five", function()
    local most = 7
    local ns = world({ class = "ROGUE" }, function()
        local max = UnitPowerMax
        _G.UnitPowerMax = function(u, kind) if kind == 4 then return most end return max(u, kind) end
        stub.onReset[#stub.onReset + 1] = function() _G.UnitPowerMax = max end
    end)
    local row = ns.Combo.row
    T.truthy(row, "a rogue has the row")
    ns.Combo.Place()
    T.eq(#row.pips, 7)
    most = 5
    stub.FireEvent("UNIT_MAXPOWER", "player", "COMBO_POINTS")
    T.eq(#row.pips, 5, "the talent dropped")
    T.falsy(row.all[6]:IsShown(), "no empty sixth pip")
    local _, top = row.pips[5].full:GetMinMaxValues()
    T.eq(top, 5, "the full color comes at the new most")
    most = stub.Secret(7)
    stub.FireEvent("UNIT_MAXPOWER", "player", "COMBO_POINTS")
    T.eq(#row.pips, 5, "a hidden most keeps the last one")
end)

T.test("retail data: a hearthstone toy answers the Hearthstone text; the plain stone wins", function()
    stub.Load({ game = "retail", infopanel = true, module = true })
    local DT = stub.infopanel.DataTexts
    local toys, bags = { [193588] = true }, {}
    local had, count, box = _G.PlayerHasToy, C_Item.GetItemCount, _G.C_ToyBox
    _G.PlayerHasToy = function(id) return toys[id] == true end
    _G.C_ToyBox = { IsToyUsable = function(id) return id ~= 184353 end }
    C_Item.GetItemCount = function(id) return bags[id] or 0 end
    T.eq(DT.HearthItem(), 193588)
    toys = { [184353] = true }
    T.isnil(DT.HearthItem(), "a toy you can't use doesn't count")
    toys, bags = { [193588] = true }, { [6948] = 1 }
    T.eq(DT.HearthItem(), 6948)
    _G.PlayerHasToy, C_Item.GetItemCount, _G.C_ToyBox = had, count, box
end)

T.test("retail data: the data texts offer retail's stats, not classic's", function()
    stub.Load({ game = "retail", infopanel = true, module = true })
    local DT = stub.infopanel.DataTexts
    local has = {}
    for _, k in ipairs(DT.ORDER) do has[k] = true; T.truthy(DT.TEXTS[k], k); T.truthy(DT.NAMES[k], k) end
    for _, k in ipairs({ "crit", "haste", "mastery", "versatility" }) do T.truthy(has[k], k) end
    for _, k in ipairs({ "hit", "ap", "sp", "ammo", "shards" }) do
        T.falsy(has[k], k)
        T.isnil(DT.TEXTS[k], k .. " from a Forever profile leaves its slot out")
    end
    stub.Load({ infopanel = true, module = true })
    DT = stub.infopanel.DataTexts
    T.truthy(DT.TEXTS.hit and DT.TEXTS.ammo)
    T.isnil(DT.TEXTS.haste, "Forever's list is as it was")
end)

T.test("retail data: gear's Haste, Mastery and Versatility have colors in any language", function()
    ITEM_MOD_MASTERY_RATING_SHORT = "Meisterschaft"
    stub.Load({ game = "retail", tooltip = true, module = true })
    local Tip = stub.tooltip.Tooltip
    local num, name, c = Tip.ReadStat("+241 Meisterschaft")
    T.eq(num, "+241"); T.eq(name, "Meisterschaft"); T.truthy(c, "mastery is colored")
    ITEM_MOD_MASTERY_RATING_SHORT = nil
    for _, n in ipairs({ "Haste", "Mastery", "Versatility", "Critical Strike", "Leech", "Avoidance", "Speed" }) do
        T.truthy(Tip.StatColor(n), n)
        T.eq(Tip.StatColor(n), DaylightUI.Style.STAT_COLORS[n], "the character window paints from the same table: " .. n)
    end
end)

T.test("retail data: a warrior's stance is told by its spell, wherever it sits on the stance bar", function()
    local _, ns = stub.Load({ game = "retail", module = true, before = function()
        RW.Player({ class = "WARRIOR", spec = 2 })
    end })
    local UF = ns.UF or ns
    local spells = { 386208, 386196 }   -- Fury: Defensive, then Berserker
    local form, info = GetShapeshiftForm, GetShapeshiftFormInfo
    local at = 2
    _G.GetShapeshiftForm = function() return at end
    _G.GetShapeshiftFormInfo = function(i) return 1, i == at, true, spells[i] end
    UF.colors = UF.colors or {}
    UF.colors.rageStance = true
    UF.colors.rageDefensive, UF.colors.rageBerserker = { 0, 0, 1 }, { 1, 0, 0 }
    T.eq(UF.StanceColor("RAGE", "player")[1], 1, "Berserker Stance")
    at = 1
    T.eq(UF.StanceColor("RAGE", "player")[3], 1, "Defensive Stance")
    _G.GetShapeshiftForm, _G.GetShapeshiftFormInfo = form, info
end)

T.test("retail data: a shield's bar fills by the shield left, for retail's own shields", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local retail = game == "retail"
        stub.Load({ game = retail and "retail" or nil, module = true, actionbars = true })
        local AB = stub.actionbars
        local of = AB.CdmOwn.SpellOf
        AB.CdmOwn.SpellOf = function(id) return id end
        T.truthy(AB.CdmBars.IsShield(17), game .. ": Power Word: Shield")
        T.eq(AB.CdmBars.IsShield(190456), retail, game .. ": Ignore Pain")
        T.eq(AB.CdmBars.IsShield(48707), retail, game .. ": Anti-Magic Shell")
        T.eq(AB.CdmBars.IsShield(6143), not retail, game .. ": Frost Ward")
        AB.CdmOwn.SpellOf = of
    end
end)

T.test("retail data: every hearthstone item goes in the Hearthstone group", function()
    for _, game in ipairs({ "forever", "retail" }) do
        local retail = game == "retail"
        stub.Load({ game = retail and "retail" or nil, bags = true })
        local Cat = stub.bags.Categories
        T.truthy(Cat.TESTS.hearthstone({ itemID = 6948 }), game)
        T.eq(Cat.TESTS.hearthstone({ itemID = 140192 }), retail, game .. ": Dalaran's")
        T.falsy(Cat.TESTS.hearthstone({}), game .. ": an item not loaded yet")
        local fishing
        for _, b in ipairs(stub.bags.Items.BAG_COLORS) do fishing = fishing or b.bit == 32768 end
        T.eq(fishing == true, retail, game .. ": a tackle box has a color")
    end
end)

T.test("retail data: quest tags use retail's numbers, and tag 1 says Group", function()
    local old = GROUP
    GROUP = "Group"
    for _, game in ipairs({ "forever", "retail" }) do
        local retail = game == "retail"
        stub.Load({ game = retail and "retail" or nil })
        local Data = DaylightUI.Npc.Data
        T.eq(Data.TAGS[81], "dungeon", game); T.eq(Data.TAGS[62], "raid", game); T.eq(Data.TAGS[1], "elite", game)
        T.eq(Data.TAGS[89], retail and "raid" or nil, game .. ": a 25-player raid")
        T.eq(Data.TAG_WORDS.elite() == "Group", retail, game)
    end
    GROUP = old
end)

T.test("retail data: a retail power's word colors only the number right before it", function()
    local words = { RUNIC_POWER = "Runic Power", FURY = "Fury", CHI = "Chi", HOLY_POWER = "Holy Power" }
    local old = {}
    for k, v in pairs(words) do old[k] = _G[k]; _G[k] = v end
    for _, game in ipairs({ "forever", "retail" }) do
        local retail = game == "retail"
        stub.Load({ game = retail and "retail" or nil })
        local Tips = DaylightUI.Tips
        T.eq(Tips.PowerIn("35 Runic Power"), retail and "RUNIC_POWER" or nil, game)
        T.eq(Tips.PowerIn("2 Chi"), retail and "CHI" or nil, game)
        T.isnil(Tips.PowerIn("Hits 2 Children"), game .. ": not a word that starts the same")
        T.isnil(Tips.PowerIn("Fury of the Aspects (2/5)"), game .. ": not a name")
    end
    for k in pairs(words) do _G[k] = old[k] end
end)

T.test("retail data: right-click fishing is left out, since the pole is always worn there", function()
    stub.Load({ game = "retail", qol = true })
    local row
    for _, page in pairs({ DaylightUI.Options.GetPage("QoL.general") }) do
        for _, g in ipairs(page.groups or {}) do
            for _, i in ipairs(g.items or {}) do if i.key == "fishClick" then row = i end end
        end
    end
    T.truthy(row == nil or row.hidden(), "no dead switch")
end)

-- Retail ticket: a level 2 warrior on the Daylight Special profile (Rage color by
-- stance on) got a half built player frame, no target frame and the game's own
-- frames. Without a stance GetShapeshiftForm says 0, and asking about form 0 errors.
T.test("retail data: a warrior with no stance yet still gets every unit frame", function()
    local form, info = GetShapeshiftForm, GetShapeshiftFormInfo
    local DUI, ns = stub.Load({ game = "retail", module = true, before = function()
        RW.Player({ class = "WARRIOR", spec = 1 })
        stub.units.player.powerToken, stub.units.player.power, stub.units.player.maxPower = "RAGE", 0, 100
        _G.DaylightUIDB = { modules = { UnitFrames = { colors = { rageStance = true } } } }
        _G.GetShapeshiftForm = function() return 0 end
        _G.GetShapeshiftFormInfo = function(i)
            if i < 1 then error("bad argument #1 to 'GetShapeshiftFormInfo' (outside of expected range)") end
        end
    end })
    T.eq(DUI:Get("UnitFrames", "colors.rageStance"), true, "the switch is on")
    for _, unit in ipairs({ "player", "target", "focus", "pet" }) do T.truthy(ns.frames[unit], unit) end
    ns.UF.UpdateAll(ns.frames.player, true)
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM")
    stub.RunTimers()
    _G.GetShapeshiftForm, _G.GetShapeshiftFormInfo = form, info
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
