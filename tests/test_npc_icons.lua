local stub = require("stub")

-- NPC icons: with Daylight UI's own icon style, an NPC's portrait shows an icon
-- for its creature type (attackable) or the friendly icon, in place of its face.

local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    return DUI, ns
end

local function show(ns, unit, data)
    stub.units[unit] = data
    local f = ns.frames[unit]
    f.portrait.icon.__portraitUnit = nil
    ns.UF.UpdateAll(f, true)
    return f, f.portrait.icon
end

T.test("npc icons: a foe shows its creature type's cell, mirrored at the frame's right end", function()
    local DUI, ns = login()
    local f, icon = show(ns, "target", { name = "Wolf", isPlayer = false, reaction = 2,
        creatureType = "Beast", creatureTypeID = 1 })
    local mirror = f.spec.slant == "left"
    T.eq(icon.__texture, DUI.MEDIA .. (mirror and "npc\\sheet-flip.png" or "npc\\sheet.png"))
    T.eq(icon.__cell, 1, "beast is cell 1")
    T.eq(icon.__sheet[1], 4); T.eq(icon.__sheet[2], 4)
    T.falsy(icon.__wholeSheet, "the cell size is given, or the whole sheet draws")
    T.eq(icon.__portraitUnit, nil, "not the face")
    T.truthy(icon:IsShown())
    T.falsy(f.portrait.model:IsShown())
    T.eq(icon:GetWidth(), f.portrait.classSize, "sized like a class icon")
end)

T.test("npc icons: friendly NPCs get the friendly icon", function()
    local DUI, ns = login()
    local _, icon = show(ns, "target", { name = "Innkeeper", isPlayer = false, reaction = 5,
        creatureType = "Humanoid", creatureTypeID = 7 })
    T.eq(icon.__texture, DUI.MEDIA .. "npc\\friendly.png")
end)

T.test("npc icons: a secret creature type still picks its cell, an unknown one the hostile icon", function()
    local _, ns = login()
    local secret = stub.Secret(6)
    local _, icon = show(ns, "target", { name = "Ghoul", isPlayer = false, reaction = 2,
        creatureType = stub.Secret("Undead"), creatureTypeID = secret })
    T.eq(icon.__cell, secret, "the secret goes straight to the sheet")
    _, icon = show(ns, "target", { name = "Thing", isPlayer = false, reaction = 2 })
    T.eq(icon.__cell, 10, "no type: the plain hostile icon")
    _, icon = show(ns, "target", { name = "Odd", isPlayer = false, reaction = 2, creatureTypeID = 40 })
    T.eq(icon.__cell, 10, "a type past the sheet: hostile")
end)

T.test("npc icons: off, or another icon style, shows the face; players keep their class", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "portraits.npcIcons", false)
    local _, icon = show(ns, "target", { name = "Wolf", isPlayer = false, reaction = 2, creatureTypeID = 1 })
    T.eq(icon.__portraitUnit, "target", "the face")
    DUI:Set("UnitFrames", "portraits.npcIcons", true)
    DUI:Set("UnitFrames", "portraits.icons", "game")
    _, icon = show(ns, "target", { name = "Wolf", isPlayer = false, reaction = 2, creatureTypeID = 1 })
    T.eq(icon.__portraitUnit, "target", "Classic icons have no NPC set")
    DUI:Set("UnitFrames", "portraits.icons", "daylight")
    _, icon = show(ns, "target", { name = "Bob", isPlayer = true, class = "MAGE", reaction = 2 })
    T.eq(icon.__texture, DUI.MEDIA .. "class\\mage.tga")
end)

T.test("npc icons: an NPC turning hostile swaps to its creature icon", function()
    local DUI, ns = login()
    local f, icon = show(ns, "target", { name = "Guard", isPlayer = false, reaction = 5, creatureTypeID = 7 })
    T.eq(icon.__texture, DUI.MEDIA .. "npc\\friendly.png")
    stub.units.target.reaction = 2
    stub.FireEvent("UNIT_FACTION", "target")
    T.eq(icon.__cell, 7, "humanoid")
    T.truthy(icon.__texture:find("npc\\sheet", 1, true))
end)

T.test("npc icons: profiles from before keep faces, Chibi profiles keep their NPC icons", function()
    local _, ns = login()
    T.eq(ns.DEFAULTS.portraits.npcIcons, true, "on for new profiles")
    local old = { modules = { UnitFrames = { groupFrames = 29 } }, positions = {}, general = {} }
    ns.UpgradeGroupFrames(old)
    T.eq(old.modules.UnitFrames.portraits.npcIcons, false, "pinned off")
    local chibi = { modules = { UnitFrames = { groupFrames = 29, portraits = { icons = "chibi" } } }, positions = {}, general = {} }
    ns.UpgradeGroupFrames(chibi)
    T.eq(chibi.modules.UnitFrames.portraits.npcIcons, nil, "Chibi already showed NPC icons")
    local fresh = { modules = {}, positions = {}, general = {} }
    ns.UpgradeGroupFrames(fresh)
    local pt = fresh.modules.UnitFrames.portraits
    T.truthy(pt == nil or pt.npcIcons == nil, "a new profile gets the default")
end)
