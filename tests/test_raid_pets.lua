local stub = require("stub")

-- The raid's pet tiles (RaidPets.lua) on the game's pet header
-- (stub.PetHeaders: SecureGroupPetHeaders' rules, copied in tests/stub.lua).

local SPELLS = { [139] = { name = "Renew", top = 139 }, [2061] = { name = "Flash Heal", top = 2061 } }
local function spellWorld()
    _G.C_Spell.GetSpellName = function(id) return SPELLS[id] and SPELLS[id].name end
    _G.C_Spell.GetSpellInfo = function(q)
        for id, s in pairs(SPELLS) do
            if q == s.name or q == id then return { spellID = s.top, name = s.name } end
        end
    end
    _G.C_Spell.GetSpellTexture = function() return 135907 end
    _G.IsPlayerSpell = function(id) return SPELLS[id] ~= nil end
end

local function login(on, before)
    local DUI, ns = stub.Load({ module = true, before = function()
        stub.PetHeaders()
        spellWorld()
        if before then before() end
    end })
    spellWorld()
    if on then
        DUI:Set("UnitFrames", "raid.pets.show", true)
        stub.RunTimers()
    end
    return DUI, ns, ns.RaidPets
end

-- A raid of n: raid1 a hunter with a pet, raid2 a warlock, the rest priests.
-- pets: which owners have one out.
local function raid(n, pets, groups)
    stub.units.player = stub.units.player or { name = "Me", class = "PRIEST", isPlayer = true, health = 10, maxHealth = 10 }
    for i = 1, n do
        local class = i == 1 and "HUNTER" or (i == 2 and "WARLOCK" or "PRIEST")
        stub.units["raid" .. i] = { name = "Member" .. i, class = class, isPlayer = true, raid = true, health = 5, maxHealth = 10,
                                    subgroup = groups and groups[i] or math.ceil(i / 5) }
    end
    for _, i in ipairs(pets or {}) do
        stub.units["raidpet" .. i] = { name = "Pet" .. i, health = 3, maxHealth = 6, reaction = 5 }
    end
    stub.SetGroup(true, true, n)
    stub.SetConditions({ group = true, ["group:raid"] = true })
    stub.FireEvent("GROUP_ROSTER_UPDATE")
end

local function shownTiles(h)
    local out, i = {}, 1
    while h:GetAttribute("child" .. i) do
        local b = h:GetAttribute("child" .. i)
        if b:IsShown() and b:GetAttribute("unit") then out[#out + 1] = b end
        i = i + 1
    end
    return out
end

local SUFFIX = { LeftButton = "1", RightButton = "2" }
local function clickOn(f, button, mods)
    local prefix = (mods and mods ~= "") and (mods .. "-") or ""
    local t = f:GetAttribute(prefix, "type", SUFFIX[button])
    if t == "spell" then return "spell", f:GetAttribute(prefix, "spell", SUFFIX[button]) end
    return t
end

T.test("raid pets are off by default: no header is driven and no tile is made", function()
    local DUI, ns, RP = login(false)
    T.truthy(RP and RP.header, "the pet header exists")
    T.eq(DUI:Get("UnitFrames", "raid.pets.show"), false)
    raid(2, { 1 })
    T.isnil(RP.header.__stateDriver and RP.header.__stateDriver.visibility, "no visibility driver")
    T.falsy(RP.header:IsShown())
    T.isnil(RP.header:GetAttribute("child1"), "nothing made ahead")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("pets on: a hunter's pet gets a tile of the raid's build; left click targets, right click opens its menu", function()
    local DUI, ns, RP = login(true)
    T.eq(RP.header.__stateDriver.visibility, ns.Raid.group.opts.visibility(), "shows when the raid does")
    raid(2, { 1 })
    local tiles = shownTiles(RP.header)
    T.eq(#tiles, 1)
    local b = tiles[1]
    T.eq(b:GetAttribute("unit"), "raidpet1")
    T.truthy(b.health and b.spec, "dressed")
    T.eq(b.spec.group, "raid", "the raid tiles' look (textures, fonts, border)")
    T.isnil(b.roleIcon, "no role icon")
    T.isnil(b.leaderIcon, "no leader crown")
    T.falsy(b.auraSet, "no aura rows")
    T.isnil(b.dispel, "no dispel icon")
    T.eq(clickOn(b, "LeftButton"), "target")
    T.eq(clickOn(b, "RightButton"), "togglemenu")
    T.eq(b.nameText.__text ~= nil, true)
    T.truthy(b:IsVisible(), "on screen")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("click-cast bindings land on pet tiles and on the header for new ones", function()
    local DUI, ns, RP = login(true)
    raid(2, { 1 })
    ns.ClickCast.Bind("shift", "LeftButton", 139, "Renew")
    stub.RunTimers()
    local b = shownTiles(RP.header)[1]
    T.eq(select(2, clickOn(b, "LeftButton", "shift")), "Renew")
    T.eq(RP.header:GetAttribute("_initialAttribute-shift-spell1"), "Renew", "the header hands them to new tiles")
end)

T.test("a pet summoned mid-fight shows at once, dressed and sized", function()
    local DUI, ns, RP = login(true)
    raid(3, {})
    T.eq(#shownTiles(RP.header), 0)
    stub.EnterCombat()
    stub.units.raidpet2 = { name = "Imp", health = 3, maxHealth = 6, reaction = 5 }
    stub.FireEvent("UNIT_PET", "raid2")
    local b = shownTiles(RP.header)[1]
    T.truthy(b, "a tile shows")
    T.eq(b:GetAttribute("unit"), "raidpet2")
    T.truthy(b.health, "dressed in the fight")
    T.near(b:GetWidth(), DUI:Get("UnitFrames", "raid.width"), 1, "with its size")
    T.eq(b.ownerClass, "WARLOCK")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("hidden raid groups hide their pets too", function()
    local DUI, ns, RP = login(true)
    DUI:Set("UnitFrames", "raid.groups", 1)
    stub.RunTimers()
    raid(7, { 1, 6 })
    local units = {}
    for _, b in ipairs(shownTiles(RP.header)) do units[#units + 1] = b:GetAttribute("unit") end
    T.deq(units, { "raidpet1" }, "group 2's pet stays hidden")
end)

T.test("pets are ordered by raid index, five per line by default", function()
    local DUI, ns, RP = login(true)
    raid(12, { 11, 1, 6 })
    local units = {}
    for _, b in ipairs(shownTiles(RP.header)) do units[#units + 1] = b:GetAttribute("unit") end
    T.deq(units, { "raidpet1", "raidpet6", "raidpet11" })
    T.eq(RP.header:GetAttribute("unitsPerColumn"), 5)
    T.isnil(RP.header:GetAttribute("groupBy"), "not grouped: index order")
end)

T.test("a pet tile is painted in its owner's class color", function()
    local DUI, ns, RP = login(true)
    raid(2, { 1, 2 })
    local tiles = shownTiles(RP.header)
    T.eq(tiles[1].ownerClass, "HUNTER")
    T.eq(tiles[2].ownerClass, "WARLOCK")
    -- The roster moves someone else onto raid1: the tile takes the new owner's class.
    stub.units.raid1.class = "MAGE"
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    stub.RunTimers()
    T.eq(tiles[1].ownerClass, "MAGE")
end)

T.test("range fade reads a pet tile like a member's (by the heal spell)", function()
    local DUI, ns, RP = login(true)
    raid(2, { 1 })
    stub.knownSpells[2061] = true
    ns.UF.rangeSpell = 2061
    local b = shownTiles(RP.header)[1]
    T.truthy(b.rangeFade, "range fade is on for pet tiles")
    stub.units.raidpet1.spellRange = false
    ns.UF.UpdateRange(b)
    T.eq(b.rangeRead, "read")
    T.eq(b.rangeIn, false, "out of range")
    stub.units.raidpet1.spellRange = true
    ns.UF.UpdateRange(b)
    T.eq(b.rangeIn, true)
    -- No heal to check with: the game's UnitInRange isn't trusted on pets, so it stays as it is.
    ns.UF.rangeSpell = nil
    stub.units.raidpet1.inRange = false
    ns.UF.UpdateRange(b)
    T.eq(b.rangeRead, "unchecked")
end)

T.test("right of the raid by default, left when picked; attached pets follow the raid's holder", function()
    local DUI, ns, RP = login(true)
    local p, rel, rp, x = RP.holder:GetPoint(1)
    T.eq(rel, ns.Raid.holder, "hung on the raid, so it follows a move or a bigger raid")
    T.eq(p, "TOPLEFT"); T.eq(rp, "TOPRIGHT")
    T.truthy(x > 0, "a gap")
    T.truthy(DUI.Movers.Get(RP.KEY).suspended, "no handle of its own")
    DUI:Set("UnitFrames", "raid.pets.at", "left")
    stub.RunTimers()
    p, rel, rp, x = RP.holder:GetPoint(1)
    T.eq(rel, ns.Raid.holder); T.eq(p, "TOPRIGHT"); T.eq(rp, "TOPLEFT")
    T.truthy(x < 0)
    -- Growing up from the bottom: the pets line up with the raid's bottom.
    DUI:Set("UnitFrames", "raid.growUp", true)
    stub.RunTimers()
    p, rel, rp = RP.holder:GetPoint(1)
    T.eq(p, "BOTTOMRIGHT"); T.eq(rp, "BOTTOMLEFT")
    -- The raid moves: still hung on it.
    DUI.Movers.Reset("unitframes.raid")
    stub.RunTimers()
    T.eq(select(2, RP.holder:GetPoint(1)), ns.Raid.holder)
end)

T.test("Free: the pets get their own handle, starting beside the raid", function()
    local DUI, ns, RP = login(true)
    DUI:Set("UnitFrames", "raid.pets.at", "free")
    stub.RunTimers()
    local e = DUI.Movers.Get(RP.KEY)
    T.falsy(e.suspended, "its own handle")
    T.truthy(select(2, RP.holder:GetPoint(1)) ~= ns.Raid.holder, "not hung on the raid")
    -- The fake game can't place frames by their anchors, so the raid's spot is given.
    local position = DUI.Movers.Position
    DUI.Movers.Position = function(key) if key == "unitframes.raid" then return -300, 100 end return position(key) end
    local rx = -300
    local d = type(e.default) == "function" and e.default() or e.default
    DUI.Movers.Position = position
    T.truthy(d[4] > rx, "its first spot is right of the raid")
    DUI:Set("UnitFrames", "raid.pets.at", "right")
    stub.RunTimers()
    T.truthy(DUI.Movers.Get(RP.KEY).suspended)
end)

T.test("extra width and height change only the pet tiles", function()
    local DUI, ns, RP = login(true)
    DUI:Set("UnitFrames", "raid.pets.extraWidth", 20)
    DUI:Set("UnitFrames", "raid.pets.extraHeight", -6)
    stub.RunTimers()
    local w, h = DUI:Get("UnitFrames", "raid.width"), DUI:Get("UnitFrames", "raid.height")
    T.near(RP.header:GetAttribute("unitWidth"), w + 20, 1)
    T.near(RP.header:GetAttribute("unitHeight"), h - 6, 1)
    T.near(ns.Raid.header:GetAttribute("unitWidth"), w, 1, "raid tiles keep theirs")
end)

T.test("a raid growing to 40 in a fight swaps the pets to Raid 40's setup after it", function()
    local DUI, ns, RP = login(true)
    ns.Raid.SetFollow(40, false)
    DUI:Set("UnitFrames", "raid40.width", 50)
    stub.RunTimers()
    raid(8, { 1 })
    T.near(RP.header:GetAttribute("unitWidth"), DUI:Get("UnitFrames", "raid.width"), 1, "Raid 10's for now")
    stub.EnterCombat()
    raid(30, { 1 })
    T.near(RP.header:GetAttribute("unitWidth"), DUI:Get("UnitFrames", "raid.width"), 1, "nothing protected moves in the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.near(RP.header:GetAttribute("unitWidth"), 50, 1, "Raid 40's width")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("Raid 20 and 40 follow Raid 10's pets until they have their own", function()
    local DUI, ns, RP = login(false)
    T.eq(ns.Raid.MapKey("raid.pets.show", 20), "raid.pets.show", "follows 10")
    ns.Raid.SetFollow(20, false)
    stub.RunTimers()
    T.eq(ns.Raid.MapKey("raid.pets.show", 20), "raid20.pets.show")
end)

T.test("using raid frames in a party: your pet and the party's pets show", function()
    local DUI, ns, RP = login(true)
    DUI:Set("UnitFrames", "raid.showInParty", true)
    stub.RunTimers()
    stub.units.player = { name = "Me", class = "HUNTER", isPlayer = true, health = 10, maxHealth = 10 }
    stub.units.party1 = { name = "Ally", class = "WARLOCK", isPlayer = true, party = true, health = 10, maxHealth = 10 }
    stub.units.pet = { name = "Wolf", health = 5, maxHealth = 10, reaction = 5 }
    stub.units.partypet1 = { name = "Imp", health = 5, maxHealth = 10, reaction = 5 }
    stub.SetGroup(true, false, 2)
    stub.SetConditions({ group = true })
    stub.FireEvent("GROUP_ROSTER_UPDATE")
    local units = {}
    for _, b in ipairs(shownTiles(RP.header)) do units[#units + 1] = b:GetAttribute("unit") end
    T.deq(units, { "pet", "partypet1" })
    T.eq(shownTiles(RP.header)[1].ownerClass, "HUNTER", "your pet in your class color")
end)

T.test("test mode: the sample hunters and warlocks have pets beside the raid", function()
    local DUI, ns, RP = login(true)
    DUI.SetTestMode(true)
    local shown = 0
    for _, b in ipairs(RP.group.preview or {}) do
        if b:IsShown() then
            shown = shown + 1
            T.truthy(b.test.class == "HUNTER" or b.test.class == "WARLOCK", "an owner's class")
        end
    end
    T.truthy(shown > 0, "sample pets show")
    DUI.SetTestMode(false)
    for _, b in ipairs(RP.group.preview) do T.falsy(b:IsShown()) end
end)

T.test("test mode with pets off shows no sample pets", function()
    local DUI, ns, RP = login(false)
    DUI.SetTestMode(true)
    for _, b in ipairs(RP.group.preview or {}) do T.falsy(b:IsShown()) end
    DUI.SetTestMode(false)
end)

T.test("the Raid page preview shows a pet beside its tile while pets are on", function()
    local DUI, ns, RP = login(false)
    local box = CreateFrame("Frame", nil, UIParent)
    local s = ns.PageSample.New("raid", box, 10)
    s.Refresh(600, 120)
    T.truthy(s.pet, "the preview has a pet tile")
    T.falsy(s.pet:IsShown(), "hidden while pets are off")
    DUI:Set("UnitFrames", "raid.pets.show", true)
    stub.RunTimers()
    s.Refresh(600, 120)
    T.truthy(s.pet:IsShown())
    T.eq(select(2, s.pet:GetPoint(1)), s.members[1], "beside the raid tile")
    T.truthy(s.pet.test and s.pet.test.class, "in its owner's class color")
end)

T.test("the Raid pages have a Pets card", function()
    local DUI = login(false)
    local keys = {}
    for _, g in ipairs(DUI.Options.GetPage("UnitFrames.raid").groups) do
        for _, item in ipairs(g.items) do if item.key then keys[item.key] = true end end
    end
    for _, k in ipairs({ "raid.pets.show", "raid.pets.at", "raid.pets.perLine", "raid.pets.extraWidth", "raid.pets.extraHeight" }) do
        T.truthy(keys[k], k)
    end
end)
