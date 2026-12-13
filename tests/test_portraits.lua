local stub = require("stub")

local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    return DUI, ns
end

-- Runs the motion kit's tweens a step, or to their end.
local function step(dt)
    local d = DaylightUI.Motion.Driver()
    if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt or 0.1) end
end

local function settle()
    for _ = 1, 60 do step(1 / 60) end
end

T.test("players get their class icon in a ring over the outer end", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local f = ns.frames.player
    local p = f.portrait
    ns.UF.UpdateAll(f, true)
    T.truthy(p:IsShown())
    T.eq(p.icon.__texture, DUI.MEDIA .. "class\\rogue.tga")
    T.falsy(p.model:IsShown())
    local pt, rel, rp = p:GetPoint(1)
    T.eq(pt, "CENTER"); T.eq(rel, f); T.eq(rp, "LEFT")
    T.truthy(f.__hitRect[1] < 0, "the ring is clickable")
    T.truthy(f.tabInset > ns.UF.TAB_INSET, "the name tab clears the ring")
    T.falsy(p.rim:IsShown())
    T.truthy(p.icon:GetWidth() > p.mask:GetWidth(), "overfills, cropped evenly by the round mask")
end)

T.test("NPCs with NPC portraits off, and players whose class is secret, show their face", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "portraits.npc", false)
    local f = ns.frames.target
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, class = "WARRIOR" }
    ns.UF.UpdateAll(f, true)
    T.eq(f.portrait.icon.__portraitUnit, "target")
    stub.units.target = { name = "X", isPlayer = stub.Secret(true), class = "MAGE" }
    f.portrait.icon.__portraitUnit = nil
    ns.UF.UpdateAll(f, true)
    T.eq(f.portrait.icon.__portraitUnit, "target")
end)

-- In a battleground the game hides a player's class, and the client refuses a
-- secret file name. The portrait gets a copy per class, each in the player's
-- icon style and class picks, each in a clipping window hung off a bar that
-- holds the secret class id: only the class's own window lands on the
-- portrait (the nameplates' trick for class-colored names).
local function hiddenCopies(f)
    local p = f.portrait
    local h = p.hiddenIcons
    T.truthy(h, "the copies are built")
    T.truthy(issecretvalue(h.sel.__value), "the secret id goes straight into the bar")
    for token, id in pairs(DaylightUI.Gradients.CLASS_IDS) do
        local win = h.wins[token]
        if win then
            T.truthy(win.__clips, token .. " window clips")
            local _, rel, _, x = win:GetPoint(1)
            T.eq(rel, h.sel:GetStatusBarTexture(), token .. " hangs off the fill's end")
            T.eq(x, -(id - 1) * h.slot, token .. " lands on the portrait only at its own id")
            local _, at = h.icons[token]:GetPoint(1)
            T.eq(at, p, "the picture stays on the portrait; only its window moves")
        end
    end
    return p, h
end

T.test("a battleground player whose class is hidden shows the picked class icon", function()
    local DUI, ns = login(function()
        stub.installedAddOns.JiberishIcons = true
    end)
    DUI:Set("UnitFrames", "portraits.icons", "fabledpixelsv2")
    DUI:Set("UnitFrames", "portraits.classIcons.WARRIOR", "spec:72")
    stub.RunTimers()
    local f = ns.frames.target
    stub.units.target = { name = "Moo", isPlayer = true, class = "WARRIOR", classHidden = true, reaction = 2 }
    ns.UF.UpdateAll(f, true)
    local p, h = hiddenCopies(f)
    T.eq(stub.Plain(h.sel.__value), 1, "the warrior's id")
    T.falsy(p.icon:IsShown(), "the plain icon steps aside")
    T.eq(p.icon.__portraitUnit, nil, "not the face")
    T.falsy(p.model:IsShown())
    local pack = "Interface\\AddOns\\JiberishIcons\\Media\\"
    T.eq(h.icons.WARRIOR.__texture, pack .. "Spec\\fabledspecializations.tga", "the warrior's own pick")
    T.eq(h.icons.MAGE.__texture, pack .. "Class\\fabledpixelsv2.tga", "the others in the icon style")
    T.truthy(h.wins.WARRIOR:IsShown() and h.icons.WARRIOR:IsShown())
    T.eq(h.icons.WARRIOR.__texCoord[1] > h.icons.WARRIOR.__texCoord[2], true, "mirrored on the target")
    T.eq(h.masks.WARRIOR.__texture, p.mask.__texture, "cropped like the portrait")
    T.eq(h.masks.WARRIOR:GetWidth(), p.mask:GetWidth())

    -- A plain class again: the copies go away.
    stub.units.target = { name = "Bob", isPlayer = true, class = "MAGE", reaction = 2 }
    ns.UF.UpdateAll(f, true)
    T.falsy(h.sel:IsShown())
    T.falsy(h.wins.WARRIOR:IsShown())
    T.truthy(p.icon:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("your own hidden class in a battleground shows on your portrait, not mirrored", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "DRUID", classHidden = true, health = 5, maxHealth = 10 }
    end)
    ns.UF.UpdateAll(ns.frames.player, true)
    local _, h = hiddenCopies(ns.frames.player)
    T.eq(stub.Plain(h.sel.__value), 11)
    T.eq(h.icons.DRUID.__texture, DUI.MEDIA .. "class\\druid.tga")
    T.eq(h.icons.DRUID.__texCoord[1], 0, "not mirrored")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("2D, 3D and no portrait", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE" }
    end)
    local f = ns.frames.player
    DUI:Set("UnitFrames", "player.portrait", "3d")
    T.truthy(f.portrait.model:IsShown())
    T.falsy(f.portrait.icon:IsShown())
    T.eq(f.portrait.model.__modelUnit, "player")
    T.eq(f.portrait.model.__camScale, ns.UF.MODEL_CLOSER, "a little closer")
    T.truthy(f.portrait.rim:IsShown(), "the bezel hides the model's square edges")
    DUI:Set("UnitFrames", "player.portrait", "2d")
    T.falsy(f.portrait.model:IsShown())
    T.eq(f.portrait.icon.__portraitUnit, "player")
    T.falsy(f.portrait.rim:IsShown(), "faces run up to the ring")
    DUI:Set("UnitFrames", "player.portrait", "none")
    T.falsy(f.portrait:IsShown())
    T.eq(f.tabInset, ns.UF.TAB_INSET)
    T.eq(f.__hitRect[1], 0)
end)

-- A 3D model ignores its parents' alpha, UIParent's too: the face stayed on
-- screen while its frame faded (fishing, the campfire, the AFK screen). The
-- model takes the portrait's real alpha itself.
T.test("a 3D portrait fades with its frame and with the whole UI", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE" }
    end)
    local f = ns.frames.player
    DUI:Set("UnitFrames", "player.portrait", "3d")
    local m = f.portrait.model
    local F = DUI.Fade
    local function run()
        for _ = 1, 20 do
            stub.Advance(0.5)
            F.Step()
            for _ = 1, 30 do stub.RunOnUpdate(F.driver, 1 / 60) end
        end
    end
    run()
    T.near(m:GetAlpha(), 1, 0.001, "shown with its frame")
    F.Hush("test", { "UnitFrames." })
    run()
    T.near(f:GetAlpha(), 0, 0.001, "the frame faded (a campfire or fishing hush)")
    T.near(m:GetAlpha(), 0, 0.001, "the face goes with it")
    F.Unhush("test", true)
    run()
    T.near(m:GetAlpha(), 1, 0.001, "and comes back with it")
    F.SetUIAlpha(0.25)
    T.near(m:GetAlpha(), 0.25, 0.001, "the whole UI fading (the AFK screen, the NPC scene) takes it too")
    F.SetUIAlpha(1)
    T.near(m:GetAlpha(), 1, 0.001)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A secret range answer gives the frame a secret alpha, and then the client
-- hands addon code no effective alpha at all: SetAlpha(nothing) errored on every
-- range tick in a party and every step of a whole-UI fade (a sleeping bag).
T.test("a 3D portrait follows a secret range fade and the whole UI", function()
    local DUI, ns = login()
    local f = ns.frames.target
    stub.units.target = { name = "Pal", isPlayer = true, class = "MAGE", friend = true, party = true,
        inRange = stub.Secret(false) }
    DUI:Set("UnitFrames", "target.portrait", "3d")
    ns.UF.UpdateAll(f, true)
    local m = f.portrait.model
    T.truthy(m:IsShown())
    ns.UF.UpdateRange(f)
    T.truthy(f.__alphaFromBoolean, "the frame's alpha came from the secret answer")
    local how = m.__alphaFromBoolean
    T.truthy(how, "the model takes the same secret answer")
    local own = f.__alphaFromBoolean
    T.eq(how[1], own[1])
    T.near(how[2], own[2], 0.001); T.near(how[3], own[3], 0.001)
    DUI.Fade.SetUIAlpha(0.5)
    how = m.__alphaFromBoolean
    T.near(how[2], own[2] * 0.5, 0.001, "times the whole UI's alpha")
    T.near(how[3], own[3] * 0.5, 0.001)
    DUI.Fade.SetUIAlpha(1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The full health wait hands the frame a secret alpha from a curve: the model
-- gets its own from the same curve.
T.test("a 3D portrait follows the full health wait's secret alpha", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE" }
    end)
    local f = ns.frames.player
    DUI:Set("UnitFrames", "player.portrait", "3d")
    DUI:Set("UnitFrames", "player.fade.fullHealth", true)
    local m = f.portrait.model
    stub.units.player.pct = stub.Secret(1)
    local had = _G.C_CurveUtil
    _G.C_CurveUtil = { CreateCurve = function()
        return { AddPoint = function() end, SetType = function() end }
    end }
    ns.UF.fullCurves = {}
    ns.UF.PaintFade(f, 0.3)
    T.truthy(issecretvalue(f.__alpha), "the frame's alpha is the curve's secret answer")
    T.truthy(issecretvalue(m.__alpha), "the model takes its own answer from the same curve")
    DUI.Fade.SetUIAlpha(0.5)
    T.truthy(issecretvalue(m.__alpha))
    DUI.Fade.SetUIAlpha(1)
    _G.C_CurveUtil = had
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("icon styles come from the icon pack only when it is installed", function()
    local _, ns = login()
    local UF = ns.UF
    local file, l, r, t, b = UF.ClassIcon("PRIEST", "fabledrealm")
    T.eq(file, DaylightUI.MEDIA .. "class\\priest.tga", "no pack: our own")
    T.eq(r, 1)
    stub.installedAddOns.JiberishIcons = true
    file, l, r, t, b = UF.ClassIcon("PRIEST", "fabledrealm")
    T.eq(file, "Interface\\AddOns\\JiberishIcons\\Media\\Class\\fabledrealm.tga")
    T.near(l, 0.25); T.near(r, 0.375); T.near(t, 0.125); T.near(b, 0.25)
    T.eq((UF.ClassIcon("PRIEST", "daylight")), DaylightUI.MEDIA .. "class\\priest.tga")
end)

T.test("a class's own pick beats the icon style", function()
    local _, ns = login()
    local UF = ns.UF
    stub.installedAddOns.JiberishIcons = true
    local picks = { PRIEST = "fabledregalia", MAGE = "daylight" }
    T.eq((UF.ClassIcon("PRIEST", "fabled", picks)), "Interface\\AddOns\\JiberishIcons\\Media\\Class\\fabledregalia.tga")
    T.eq((UF.ClassIcon("MAGE", "fabled", picks)), DaylightUI.MEDIA .. "class\\mage.tga")
    T.eq((UF.ClassIcon("ROGUE", "fabled", picks)), "Interface\\AddOns\\JiberishIcons\\Media\\Class\\fabled.tga", "no pick: the style")
end)

T.test("a spec pick uses that spec's square on the spec sheet", function()
    local _, ns = login()
    local UF = ns.UF
    stub.installedAddOns.JiberishIcons = true
    -- Shadow Priest is the 22nd icon, row 2 column 5 of the 8 x 8 sheet.
    local file, l, r, t, b = UF.ClassIcon("PRIEST", "daylight", { PRIEST = "spec:258" })
    T.eq(file, "Interface\\AddOns\\JiberishIcons\\Media\\Spec\\fabledspecializations.tga")
    T.near(l, 0.625); T.near(r, 0.75); T.near(t, 0.25); T.near(b, 0.375)
    -- Another class's spec is never used.
    T.eq((UF.ClassIcon("MAGE", "daylight", { MAGE = "spec:258" })), DaylightUI.MEDIA .. "class\\mage.tga")
end)

T.test("without the pack, picks fall back to our own icons", function()
    local _, ns = login()
    local UF = ns.UF
    T.eq((UF.ClassIcon("PRIEST", "fabled", { PRIEST = "spec:258" })), DaylightUI.MEDIA .. "class\\priest.tga")
    T.eq((UF.ClassIcon("PRIEST", "fabled", { PRIEST = "fabledmyth" })), DaylightUI.MEDIA .. "class\\priest.tga")
end)

T.test("a saved class pick shows on the player's portrait", function()
    local DUI, ns = login(function()
        stub.installedAddOns.JiberishIcons = true
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local p = ns.frames.player.portrait
    DUI:Set("UnitFrames", "portraits.classIcons.ROGUE", "spec:260")
    T.eq(p.icon.__texture, "Interface\\AddOns\\JiberishIcons\\Media\\Spec\\fabledspecializations.tga")
    DUI:Set("UnitFrames", "portraits.classIcons.ROGUE", nil)
    T.eq(p.icon.__texture, DUI.MEDIA .. "class\\rogue.tga", "back to the style")
end)

T.test("party tiles follow the icon style and the class picks too", function()
    local DUI, ns = login(function()
        stub.installedAddOns.JiberishIcons = true
    end)
    DUI:Set("UnitFrames", "portraits.icons", "fabledpixelsv2")
    stub.RunTimers()
    local h = ns.Party.group.header
    local b = CreateFrame("Button", "DaylightUIPartyHeaderUnitButton1", h)
    b:SetAttribute("unit", "party1")
    stub.units.party1 = { name = "Funs", isPlayer = true, class = "WARRIOR", health = 5, maxHealth = 10 }
    h.initialConfigFunction(h, b:GetName())
    ns.UF.UpdateAll(b, true)
    local pack = "Interface\\AddOns\\JiberishIcons\\Media\\"
    T.eq(b.portrait.icon.__texture, pack .. "Class\\fabledpixelsv2.tga", "the icon style")
    DUI:Set("UnitFrames", "portraits.classIcons.WARRIOR", "spec:72")
    stub.RunTimers()
    T.eq(b.portrait.icon.__texture, pack .. "Spec\\fabledspecializations.tga", "a class's pick")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("every class in the game has a row of choices", function()
    local _, ns = login()
    local UF = ns.UF
    stub.installedAddOns.JiberishIcons = true
    T.eq(#UF.ICON_CLASSES, 9)
    local keys = UF.ClassIconChoices("DRUID")
    T.eq(keys[1], "daylight")
    local specs = 0
    for _, k in ipairs(keys) do
        if k:sub(1, 5) == "spec:" then specs = specs + 1 end
        T.truthy(UF.ClassIconName(k), k)
    end
    T.eq(specs, 4, "four druid specs")
    T.eq(#keys, 1 + (#UF.ICON_STYLE_ORDER - 1) + 4)
end)

T.test("the icon pack's old folder name still counts as installed", function()
    local _, ns = login()
    local UF = ns.UF
    T.falsy(UF.HasIconPack())
    stub.installedAddOns.ElvUI_JiberishIcons = true
    T.truthy(UF.HasIconPack())
    T.eq((UF.ClassIcon("PRIEST", "fabled")), "Interface\\AddOns\\ElvUI_JiberishIcons\\Media\\Class\\fabled.tga")
end)

T.test("the icon pack's old folder never offers or draws what it doesn't have", function()
    local _, ns = login()
    local UF = ns.UF
    stub.installedAddOns.ElvUI_JiberishIcons = true
    local own = DaylightUI.MEDIA .. "class\\priest.tga"
    T.eq((UF.ClassIcon("PRIEST", "fabledregalia")), own, "no Regalia sheet there")
    T.eq((UF.ClassIcon("PRIEST", "fabledclass")), own, "no Fabled Class sheet there")
    T.eq((UF.ClassIcon("PRIEST", "fabled", { PRIEST = "spec:258" })), own, "no spec sheet there")

    local function has(list, key)
        for _, k in ipairs(list) do if k == key then return true end end
        return false
    end
    local _, order = UF.IconStyleChoices()
    T.truthy(has(order, "fabled"))
    T.truthy(has(order, "daylight"))
    T.falsy(has(order, "fabledregalia"))
    T.falsy(has(order, "fabledclass"))
    local keys = UF.ClassIconChoices("PRIEST")
    T.truthy(has(keys, "fabledrealm"))
    T.falsy(has(keys, "fabledregalia"))
    T.falsy(has(keys, "spec:258"))

    -- The new folder wins when both are there, and has them all.
    stub.installedAddOns.JiberishIcons = true
    _, order = UF.IconStyleChoices()
    T.eq(#order, #UF.ICON_STYLE_ORDER)
    T.truthy(has(UF.ClassIconChoices("PRIEST"), "spec:258"))
end)

T.test("Ribbon: an elite draws no edge line across the name row (it has no tab to edge)", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.style", "ribbon")
    local f = ns.frames.target
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    T.eq(f.style, "ribbon")
    T.truthy(f.crestShown)
    T.falsy(f.tabEdge:IsShown())
    DUI:Set("UnitFrames", "target.style", "daylight")
    ns.UF.UpdateAll(f, true)
    T.eq(f.style, "daylight")
    T.truthy(f.tabEdge:IsShown(), "back on the Daylight tab")
end)

T.test("elites and rares get the dragon round the normal ring; without a portrait, the badge", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.portraitRing", "light")
    local f = ns.frames.target
    local p = f.portrait
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite:IsShown())
    T.truthy(p.ring:IsShown(), "the very ring every portrait has stays, the dragon behind it")
    T.eq(p.elite.__texture, ns.UF.DRAGON_FILE)
    T.near(p.elite:GetWidth(), p.ring:GetWidth() / ns.UF.DRAGON_RING, DUI.Pixel.Unit(f) + 0.01,
        "drawn bigger so its ring lines up (rounded to whole pixels)")
    T.eq(p.elite.__texCoord[1], 0, "the target's ring is on the right: the dragon wraps it as drawn")
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "gold")
    T.falsy(f.crest:IsShown(), "no badge while the ring shows it")
    stub.units.target.classification = "rare"
    ns.UF.UpdateAll(f, true)
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.silver, "silver")
    stub.units.target.classification = "normal"
    ns.UF.UpdateAll(f, true)
    T.falsy(p.elite:IsShown()); T.truthy(p.ring:IsShown())
    DUI:Set("UnitFrames", "target.portrait", "none")
    stub.units.target.classification = "elite"
    ns.UF.UpdateAll(f, true)
    local _, rel = f.crest:GetPoint(1)
    T.eq(rel, f.tab)
    T.truthy(f.crest:IsShown())
end)

T.test("the bezel covers a 3D model's straight edges", function()
    local DUI, ns = login()
    -- Measures the classic ring, whose art fills the whole portrait.
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.portrait", "3d")
    stub.RunTimers()
    local p = ns.frames.player.portrait
    local R = p:GetWidth() / 2
    local solidFrom = p.rim:GetWidth() / 2 * 0.84
    T.truthy(solidFrom < p.model:GetWidth() / 2, "solid before the model's edge")
    T.truthy(p.rim:GetWidth() / 2 > R * ns.UF.RING_INNER, "tucked under the ring")
    T.truthy(p.model:GetWidth() / 2 * math.sqrt(2) < R, "model corners stay under the ring")
end)

T.test("the target's class icon is mirrored to face the player", function()
    local _, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN" }
    end)
    stub.units.target = { name = "You", isPlayer = true, class = "PALADIN", reaction = 5 }
    ns.UF.UpdateAll(ns.frames.target, true)
    ns.UF.UpdateAll(ns.frames.player, true)
    T.eq(ns.frames.target.portrait.icon.__texCoord[1], 1, "flipped")
    T.eq(ns.frames.target.portrait.icon.__texCoord[2], 0)
    T.eq(ns.frames.player.portrait.icon.__texCoord[1], 0, "the player's is not")
end)

T.test("threat: red only while it's on you", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    local red = ns.UF.THREAT_COLORS.aggro
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 3 }
    ns.UF.UpdateAll(f, true)
    T.truthy(p.threatBand:IsShown(), "the bright band over the plain ring")
    T.rgb(p.threatBand.__vertex, red, "aggro")
    T.truthy(p.ring:IsShown(), "the gray ring stays underneath")
    stub.units.target.threat = 0
    ns.UF.UpdateThreat(f)
    T.falsy(p.threatBand:IsShown(), "fighting it, but it's on someone else")
    stub.units.target.threat = nil
    ns.UF.UpdateThreat(f)
    T.falsy(p.threatBand:IsShown(), "not fighting it")
end)

T.test("aggro pulses (so it reads apart from a red enemy bar); orange and motion off don't", function()
    local DUI, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 3 }
    ns.UF.UpdateAll(f, true)
    T.truthy(p.pulseHold:IsShown(), "on you")
    T.truthy(p.pulseAnim:IsPlaying())
    T.truthy(p.halo:IsShown(), "a halo past the ring")
    T.truthy(p.haloAnim:IsPlaying())
    stub.units.target.threat = nil
    ns.UF.UpdateThreat(f)
    T.falsy(p.pulseHold:IsShown(), "gone with the aggro")
    T.falsy(p.pulseAnim:IsPlaying())
    T.falsy(p.halo:IsShown())
    DUI:Set("general", "motion", false)
    stub.units.target.threat = 3
    ns.UF.UpdateAll(f, true)
    T.truthy(p.threatBand:IsShown())
    T.falsy(p.pulseHold:IsShown(), "motion off: a still band")
end)

T.test("a square portrait's aggro halo glows as softly past the band as the ring's", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 3 }
    UF.UpdateAll(f, true)
    T.eq(p.haloPeak, UF.HALO_ALPHA, "round: the full halo")
    DUI:Set("UnitFrames", "target.portraitShape", "square")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.truthy(p.halo:IsShown())
    T.truthy(p.haloPeak < UF.HALO_ALPHA, "square: a lower peak for its longer edge and corners")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a secret tanking answer gates the pulse through the client", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    local flag = stub.Secret(true)
    local real = _G.UnitDetailedThreatSituation
    _G.UnitDetailedThreatSituation = function() return flag, stub.Secret(3) end
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2 }
    ns.UF.UpdateAll(f, true)
    _G.UnitDetailedThreatSituation = real
    T.eq(p.pulseHold.__alphaFromBoolean[1], flag)
end)

T.test("aggro on an elite: the ring alone goes red and pulses; the dragon keeps gold, its eyes catch fire", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.portraitRing", "light")
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite", threat = 2 }
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite:IsShown())
    T.truthy(p.ring:IsShown(), "the band, fill and pulse lie on the normal ring, which shows")
    T.truthy(p.threatBand:IsShown())
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.aggro)
    T.eq(p.threatBand:GetWidth(), p.ring:GetWidth(), "the red band covers the ring exactly")
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "the dragon stays gold")
    T.truthy(p.pulseHold:IsShown(), "the ring pulses")
    T.isnil(p.pulseElite, "no copy of the dragon to pulse")
    T.truthy(p.eye:IsShown(), "fiery eyes")
    T.truthy(p.eyeCore:IsShown(), "white-hot in the middle")
    T.near(p.eyeCore:GetWidth(), p.elite:GetWidth() * ns.UF.DRAGON_EYE.core, 0.01)
    T.rgb(p.eye.__vertex, ns.UF.EYE_FIRE)
    T.eq(p.eye.__blend, "BLEND", "paints over the gold: a light (ADD) on gold stays yellow")
    T.eq(p.eyeCore.__blend, "ADD", "a light in its middle")
    for _, c in ipairs({ ns.UF.EYE_FIRE, ns.UF.EYE_CORE }) do
        T.truthy(c[1] > c[2] * 3 and c[2] <= 0.2, "red, not orange or yellow")
    end
    T.truthy(p.pulseEye:IsShown(), "the eyes flare with the ring's pulse")
    T.near(p.eye:GetWidth(), p.elite:GetWidth() * ns.UF.DRAGON_EYE.size, 0.01, "sized by the dragon")
    local _, _, _, x, y = p.eye:GetPoint(1)
    T.near(x, p.elite:GetWidth() * ns.UF.DRAGON_EYE.x, 0.01, "on the eye")
    T.near(y, p.elite:GetWidth() * ns.UF.DRAGON_EYE.y, 0.01)
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 2 }
    ns.UF.UpdateAll(f, true)
    T.falsy(p.eye:IsShown(), "no dragon, no eyes")
    T.falsy(p.pulseEye:IsShown())
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite", threat = 2 }
    ns.UF.UpdateAll(f, true)
    stub.units.target.threat = nil
    ns.UF.UpdateThreat(f)
    T.falsy(p.threatBand:IsShown())
    T.falsy(p.eye:IsShown(), "the fire goes out")
    T.falsy(p.eyeCore:IsShown())
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "gold all along")
end)

T.test("the aggro color: the health bars' red, or your own", function()
    local DUI, ns = login()
    local S = DaylightUI.Style
    T.rgb(ns.UF.THREAT_COLORS.aggro, { S.ReactionColor(2) }, "a hostile health bar's red")
    DUI:Set("UnitFrames", "colors.threat", "custom")
    DUI:Set("UnitFrames", "colors.threatColor", { 1, 0, 1 })
    stub.RunTimers()
    T.rgb(ns.UF.THREAT_COLORS.aggro, { S.Soften(1, 0, 1) }, "your own")
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, threat = 2 }
    ns.UF.UpdateAll(f, true)
    T.rgb(p.threatBand.__vertex, { S.Soften(1, 0, 1) }, "on the ring")
end)

T.test("without a portrait, the name tab's border shows threat", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.portrait", "none")
    local f = ns.frames.target
    local s = DaylightUI.Style.GetShell(f.tab)
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 3 }
    ns.UF.UpdateAll(f, true)
    T.eq(s.opts.borderColor, ns.UF.THREAT_COLORS.aggro)
    T.rgb(s.border.TOP.__vertex, ns.UF.THREAT_COLORS.aggro, "outline")
    stub.units.target.threat = nil
    ns.UF.UpdateThreat(f)
    T.isnil(s.opts.borderColor)
    T.rgb(s.border.TOP.__vertex, DaylightUI.Style.BORDER, "back to normal")
end)

T.test("a secret tanking answer goes to the client's setters", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    local flag = stub.Secret(true)
    local real = _G.UnitDetailedThreatSituation
    _G.UnitDetailedThreatSituation = function() return flag, stub.Secret(3) end
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2 }
    ns.UF.UpdateAll(f, true)
    _G.UnitDetailedThreatSituation = real
    T.eq(p.threatBand.__alphaFromBoolean[1], flag)
end)

T.test("threat colors can be turned off", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.showThreat", false)
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 3 }
    ns.UF.UpdateAll(f, true)
    T.falsy(p.threatBand:IsShown())
end)

T.test("your own ring, or name tab, goes red while you're in combat", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", health = 5, maxHealth = 5 }
    end)
    local f = ns.frames.player
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    settle()
    T.truthy(f.portrait.threatBand:IsShown(), "in combat")
    T.rgb(f.portrait.threatBand.__vertex, ns.UF.THREAT_COLORS.aggro)
    stub.units.player.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.falsy(f.portrait.threatBand:IsShown(), "out of combat")
    DUI:Set("UnitFrames", "player.portrait", "none")
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.eq(DaylightUI.Style.GetShell(f.tab).opts.borderColor, ns.UF.THREAT_COLORS.aggro, "the name tab without a portrait")
    DUI:Set("UnitFrames", "player.showThreat", false)
    T.isnil(DaylightUI.Style.GetShell(f.tab).opts.borderColor, "turned off")
end)

-- The unit's combat flag can lag the combat events: still off when the fight
-- starts and still on when it ends. The ring follows the events, like the
-- game's own player frame.
T.test("your own red ring follows the fight, not the lagging combat flag", function()
    local _, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", health = 5, maxHealth = 5 }
    end)
    local p = ns.frames.player.portrait
    stub.units.player.combat = false
    stub.EnterCombat()
    settle()
    T.truthy(p.threatBand:IsShown(), "red as the fight starts")
    stub.units.player.combat = true
    stub.LeaveCombat()
    settle()
    T.falsy(p.threatBand:IsShown(), "back once it ends")
    T.falsy(p.fill:IsShown())
end)

T.test("status icons: leader crown, resting and level, on the ring or the tab", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 25, leader = true }
        stub.resting = true
    end)
    DUI:Set("UnitFrames", "player.showLevel", true)   -- off by default
    stub.RunTimers()
    local f = ns.frames.player
    local st = f.status
    ns.UF.UpdateAll(f, true)
    T.truthy(st.icons.leader:IsShown())
    T.truthy(st.icons.rest:IsShown())
    T.eq(st.levelText.__text, 25)
    T.rgb(st.levelText.__textColor, ns.UF.LEVEL_SELF_COLOR, "your own level in white")
    local _, rel = st.icons.leader:GetPoint(1)
    T.eq(rel, f.portrait, "on the ring")
    T.truthy(st.icons.leader:GetWidth() < f.portrait:GetWidth() / 2, "small")
    DUI:Set("UnitFrames", "player.portrait", "none")
    _, rel = st.icons.leader:GetPoint(1)
    T.eq(rel, f.tab, "over the name tab without a portrait")
    stub.resting = false
    stub.units.player.leader = false
    ns.UF.UpdateStatus(f)
    T.falsy(st.icons.leader:IsShown()); T.falsy(st.icons.rest:IsShown())
    stub.resting = nil
end)

T.test("the level badge moves to a spot of its own, circle and digits together", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    DUI:Set("UnitFrames", "player.showLevel", true)
    -- The classic ring keeps the badge on the portrait, so leaving and coming
    -- back shows in what it hangs off.
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.levelShape", "round")   -- the drawn badge
    stub.RunTimers()
    local f = ns.frames.player
    local st = f.status
    ns.UF.UpdateAll(f, true)
    local _, rel = st.icons.level:GetPoint(1)
    T.eq(rel, f.portrait, "at the portrait's foot to start")
    DUI:Set("UnitFrames", "player.levelPos", "outbottomleft")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    _, rel = st.icons.level:GetPoint(1)
    T.eq(rel, f, "on the frame's spot")
    T.truthy(st.levelBadge:IsShown(), "the badge comes along")
    T.truthy(st.icons.level:GetWidth() > 0)
    _, rel = st.levelText:GetPoint(1)
    T.eq(rel, st.icons.level, "the digits stay in it")
    DUI:Set("UnitFrames", "player.levelPos", "ring")
    stub.RunTimers()
    _, rel = st.icons.level:GetPoint(1)
    T.eq(rel, f.portrait, "back on the portrait")
end)

T.test("the crown, the PvP flag and the Zzz move to a spot of their own, or nudge from home", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    local f = ns.frames.player
    local icons = f.status.icons
    ns.UF.UpdateAll(f, true)
    for key, name in pairs({ leader = "leader", pvp = "pvp" }) do
        local _, rel, _, x, y = icons[key]:GetPoint(1)
        T.eq(rel, f.portrait, name .. " at the portrait to start")
        DUI:Set("UnitFrames", "player." .. key .. "X", 7)
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        local _, _, _, nx = icons[key]:GetPoint(1)
        T.eq(nx, x + 7, name .. " nudged from home")
        DUI:Set("UnitFrames", "player." .. key .. "X", 0)
        DUI:Set("UnitFrames", "player." .. key .. "Pos", "outbottomleft")
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        _, rel = icons[key]:GetPoint(1)
        T.eq(rel, f, name .. " on the frame's spot")
        DUI:Set("UnitFrames", "player." .. key .. "Pos", "home")
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        _, rel = icons[key]:GetPoint(1)
        T.eq(rel, f.portrait, name .. " back home")
    end
end)

T.test("the crown, PvP flag and Zzz take a size in pixels, and the page's sample shows them", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    local f = ns.frames.player
    local icons = f.status.icons
    ns.UF.UpdateAll(f, true)
    for _, key in ipairs({ "leader", "pvp", "rest" }) do
        T.truthy(ns.UF.IconSize("player", key) >= 1, key .. " reports its drawn size")
        DUI:Set("UnitFrames", "player." .. (key == "leader" and "leaderPx" or key .. "Px"), 23)
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        T.eq(icons[key]:GetWidth(), 23, key .. " 23 px wide")
        DUI:Set("UnitFrames", "player." .. (key == "leader" and "leaderPx" or key .. "Px"), 0)
    end
    T.truthy(ns.Sample.You().leader and ns.Sample.You().rest, "the sample leads and rests, so the icons show")
end)

T.test("the target's raid marker moves to a spot of its own", function()
    local DUI, ns = login(function() stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, raidTarget = 8 } end)
    local f = ns.frames.target
    ns.UF.UpdateAll(f, true)
    T.eq(select(2, f.marker:GetPoint(1)), f.tab, "in the name tab to start")
    DUI:Set("UnitFrames", "target.markerPos", "outbottomleft")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(f.markerSpot, "a spot of its own")
    DUI:Set("UnitFrames", "target.markerPos", "home")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(f.markerSpot, "back with the name")
end)

T.test("the threat tag takes a spot of its own, or stays where the frame puts it", function()
    local DUI, ns = login(function() stub.units.target = { name = "Grell", isPlayer = false, reaction = 2 } end)
    local f = ns.frames.target
    ns.UF.UpdateAll(f, true)
    local _, rel = f.threatTag:GetPoint(1)
    DUI:Set("UnitFrames", "target.threatTagPos", "outbottomleft")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local p, rel2 = f.threatTag:GetPoint(1)
    T.eq(rel2, f, "on the frame's spot")
    DUI:Set("UnitFrames", "target.threatTagPos", "home")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(f.threatTag:GetPoint(1), "back where the frame puts it")
end)

T.test("the resting Zzz moves to a spot of its own and comes back home", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    stub.resting = true
    local f = ns.frames.player
    local st = f.status
    ns.UF.UpdateAll(f, true)
    T.truthy(st.icons.rest:IsShown(), "resting shows")
    local _, rel = st.icons.rest:GetPoint(1)
    T.eq(rel, f.portrait, "a profile that never moved it keeps it on the ring")
    DUI:Set("UnitFrames", "player.restPos", "outtopleft")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    _, rel = st.icons.rest:GetPoint(1)
    T.eq(rel, f, "on the frame's spot")
    T.truthy(st.icons.rest:IsShown(), "still shows there")
    local _, _, _, x1, y1 = st.icons.rest:GetPoint(1)
    DUI:Set("UnitFrames", "player.restX", 7)
    DUI:Set("UnitFrames", "player.restY", -4)
    stub.RunTimers()
    local _, _, _, x2, y2 = st.icons.rest:GetPoint(1)
    T.eq(x2 - x1, 7, "nudged sideways"); T.eq(y2 - y1, -4, "nudged down")
    -- Without a portrait it still leaves the name tab for its spot.
    DUI:Set("UnitFrames", "player.portrait", "none")
    stub.RunTimers()
    _, rel = st.icons.rest:GetPoint(1)
    T.eq(rel, f, "a spot without a portrait too")
    DUI:Set("UnitFrames", "player.restPos", "home")
    stub.RunTimers()
    _, rel = st.icons.rest:GetPoint(1)
    T.eq(rel, f.tab, "back over the name tab")
    stub.resting = nil
end)

-- Off by default. On, red crossed swords take the Zzz's spot while you're in
-- combat, like the game's own player frame, and go when the fight ends.
T.test("the combat icon shows in the Zzz's spot while you fight, when switched on", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    stub.resting = true
    local f = ns.frames.player
    local st = f.status
    ns.UF.UpdateAll(f, true)
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    settle()
    T.falsy(st.icons.combat:IsShown(), "off by default")
    T.truthy(st.icons.rest:IsShown(), "the Zzz stays")
    DUI:Set("UnitFrames", "player.showCombat", true)
    stub.RunTimers()
    settle()
    T.truthy(st.icons.combat:IsShown(), "in combat: the swords")
    T.falsy(st.icons.rest:IsShown(), "in the Zzz's place")
    T.rgb(st.icons.combat.__vertex, ns.UF.STATUS.combat.color, "red")
    local _, rel = st.icons.combat:GetPoint(1)
    T.eq(rel, st.icons.rest, "on the Zzz's spot")
    T.near(st.icons.combat:GetWidth(), st.icons.rest:GetWidth())   -- the Zzz's size
    stub.units.player.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    settle()
    T.falsy(st.icons.combat:IsShown(), "the fight's over")
    T.truthy(st.icons.rest:IsShown(), "the Zzz is back")
    stub.resting = nil
end)

-- The swords drawn for it in the status icons' style, white so the red tint holds.
T.test("the combat icon uses Daylight UI's own crossed swords", function()
    local _, ns = login()
    T.eq(ns.UF.STATUS.combat.file, "status-combat.png")
    T.eq(ns.frames.player.status.icons.combat:GetTexture(), DaylightUI.MEDIA .. "status-combat.png")
    local png = io.open("Media/status-combat.png", "rb")
    T.truthy(png, "the art is in Media")
    if png then png:close() end
end)

-- Fight info never waits: the swords come at once. The end of a fight eases
-- them out and the Zzz back in, at the normal speed.
T.test("the combat icon comes at once and eases out when the fight ends", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    stub.resting = true
    DUI:Set("UnitFrames", "player.showCombat", true)
    stub.RunTimers()
    local st = ns.frames.player.status
    ns.UF.UpdateAll(ns.frames.player, true)
    settle()
    T.truthy(st.icons.rest:IsShown(), "resting: the Zzz")
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.truthy(st.icons.combat:IsShown(), "the swords, with no step of the motion kit")
    T.near(st.icons.combat:GetAlpha(), 1, 0.001, "fully there")
    T.falsy(st.icons.rest:IsShown(), "the Zzz gone at once too")
    stub.units.player.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.truthy(st.icons.combat:IsShown(), "the swords don't vanish in one frame")
    step(0.05)
    local a = st.icons.combat:GetAlpha()
    T.truthy(a > 0 and a < 1, "they fade: " .. tostring(a))
    T.truthy(st.icons.rest:IsShown(), "the Zzz on its way back")
    local z = st.icons.rest:GetAlpha()
    T.truthy(z > 0 and z < 1, "fading in: " .. tostring(z))
    settle()
    T.falsy(st.icons.combat:IsShown(), "gone")
    T.near(st.icons.rest:GetAlpha(), 1, 0.001, "the Zzz back")
    stub.resting = nil
end)

T.test("other units' levels are colored by difficulty; skull-level units show a skull", function()
    local _, ns = login()
    local f = ns.frames.target
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27, difficulty = 3 }
    ns.UF.UpdateAll(f, true)
    local c = QuestDifficultyColors.verydifficult
    T.rgb(f.status.levelText.__textColor, { DaylightUI.Style.Lighten(c.r, c.g, c.b, ns.UF.LEVEL_LIFT) }, "difficulty color, lifted")
    -- Use the server's answer, as the game's target frame does. Retail's level
    -- math (GetCreatureDifficultyColor) said grey for a level 42 looking at a 36,
    -- the server says green.
    local level = _G.UnitLevel
    _G.UnitLevel = function(u) if u == "player" then return 42 end return level(u) end
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 36 }
    ns.UF.UpdateStatus(f)
    _G.UnitLevel = level
    c = QuestDifficultyColors.standard
    T.rgb(f.status.levelText.__textColor, { DaylightUI.Style.Lighten(c.r, c.g, c.b, ns.UF.LEVEL_LIFT) }, "6 under a 42: green, not grey")
    stub.units.target.level = -1
    ns.UF.UpdateStatus(f)
    T.truthy(f.status.skull:IsShown(), "skull level")
    T.falsy(f.status.levelText:IsShown())
    T.truthy(f.status.levelBadge:IsShown() or f.levelTagged, "in the badge, or in the socket's tag")
    stub.units.target.level = stub.Secret(30)
    ns.UF.UpdateStatus(f)
    T.eq(f.status.levelText.__text.secretFormat, "%d", "a secret level still shows")
end)

T.test("Crest circle off: the helm alone, bigger, with its dark edge, on the tab and on a bare frame", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.portrait", "none")
    local f = ns.frames.target
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    local c = f.crest
    T.truthy(c.disc:IsShown() and c.ring:IsShown() and c.glow:IsShown(), "the circle by default")
    T.eq(c.emblem.__texture, DUI.MEDIA .. "emblem.png")
    local inside = c.emblem:GetWidth()
    DUI:Set("UnitFrames", "target.crestCircle", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(c:IsShown(), "the crest still shows")
    T.falsy(c.disc:IsShown()); T.falsy(c.ring:IsShown()); T.falsy(c.glow:IsShown())
    T.eq(c.emblem.__texture, DUI.MEDIA .. "emblem-edged.png", "the helm with its own dark edge")
    T.truthy(c.emblem:GetWidth() > inside, "it fills the crest's room, no ring to sit inside")
    T.rgb(c.emblem.__vertex, ns.UF.CREST_COLORS.gold, "still gold")
    stub.units.target.classification = "rare"
    ns.UF.UpdateAll(f, true)
    T.rgb(c.emblem.__vertex, ns.UF.CREST_COLORS.silver, "and silver for a rare")
    -- Name on the bar: the crest moves to the frame's corner, still circleless.
    DUI:Set("UnitFrames", "target.showName", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(c.disc:IsShown())
    DUI:Set("UnitFrames", "target.crestCircle", true)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(c.disc:IsShown() and c.ring:IsShown(), "back on")
    T.eq(c.emblem.__texture, DUI.MEDIA .. "emblem.png")
    T.near(c.emblem:GetWidth(), inside, 0.01)
end)

T.test("Elite outline off: a bare target frame keeps its usual border, the crest stays gold", function()
    local DUI, ns = login()
    local Style = DUI.Style
    DUI:Set("UnitFrames", "target.portrait", "none")
    DUI:Set("UnitFrames", "target.showName", false)
    stub.RunTimers()
    local f = ns.frames.target
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    local s = Style.GetShell(f)
    T.truthy(f.crest:IsShown(), "the crest at the corner")
    T.rgb(s.opts.borderColor, ns.UF.CREST_COLORS.gold, "gold outline by default")
    DUI:Set("UnitFrames", "target.eliteOutline", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.eq(s.opts.borderColor, nil, "the usual border")
    T.truthy(f.crest:IsShown(), "the crest still shows")
    T.rgb(f.crest.emblem.__vertex, ns.UF.CREST_COLORS.gold, "still gold")
    -- A rare, then back on.
    stub.units.target.classification = "rare"
    ns.UF.UpdateAll(f, true)
    T.eq(s.opts.borderColor, nil, "no silver outline either")
    DUI:Set("UnitFrames", "target.eliteOutline", true)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.rgb(s.opts.borderColor, ns.UF.CREST_COLORS.silver, "back on: silver for a rare")
end)

T.test("Elite dragon off: no dragon or gold frame, the crest on the portrait's outer top corner", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    local p = f.portrait
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite", level = 27 }
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite:IsShown(), "on by default: the dragon")
    T.falsy(f.crest:IsShown(), "and no crest beside it")
    DUI:Set("UnitFrames", "target.eliteDragon", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(p.elite:IsShown(), "no dragon")
    T.truthy(p.ring:IsShown(), "the ring stays")
    T.truthy(f.crest:IsShown(), "the crest shows instead")
    T.rgb(f.crest.emblem.__vertex, UF.CREST_COLORS.gold, "gold")
    local point, rel, relPoint, x, y = f.crest:GetPoint(1)
    T.eq(rel, p, "on the portrait")
    T.eq(point, "CENTER"); T.eq(relPoint, "CENTER")
    local R = p:GetWidth() / 2
    T.near(x, R * UF.CREST_RING, 0.01, "the target's ring is at the right end: its outer side is the right")
    T.near(y, R * UF.CREST_RING, 0.01, "the top corner")
    T.eq(f.crest:GetParent(), f.status, "it rides with the portrait's icons, so it follows a portrait on its own")
    T.eq(f.crest:GetWidth(), UF.CREST_SIZE, "the same crest, the same size")
    T.falsy(f.crestOnTab, "the name tab keeps no room for it")
    T.isnil(f.eliteEdge, "the frame's border stays usual: that's for a frame with no ring")
    -- Aggro: the ring goes red as on any mob, no eyes to light.
    stub.units.target.threat = 3
    stub.EnterCombat()
    stub.FireEvent("UNIT_THREAT_SITUATION_UPDATE", "player")
    T.falsy(p.eye:IsShown(), "no dragon, no eyes")
    T.truthy(f.crest:IsShown(), "the crest stays up in a fight")
    stub.LeaveCombat()
    stub.units.target.threat = nil
    -- A square portrait wears a gold frame for the dragon: off as well.
    DUI:Set("UnitFrames", "target.portraitShape", "square")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(p.elite:IsShown(), "no gold frame on a square")
    T.truthy(f.crest:IsShown())
    DUI:Set("UnitFrames", "target.portraitShape", "round")
    -- The name on the bar: no tab, the crest keeps its corner of the portrait.
    DUI:Set("UnitFrames", "target.nameOnBar", true)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local _, rel2 = f.crest:GetPoint(1)
    T.eq(rel2, p, "still on the portrait without a name tab")
    DUI:Set("UnitFrames", "target.nameOnBar", false)
    -- A rare is silver, a normal mob has none.
    stub.units.target.classification = "rare"
    ns.UF.UpdateAll(f, true)
    T.rgb(f.crest.emblem.__vertex, UF.CREST_COLORS.silver, "silver for a rare")
    stub.units.target.classification = "normal"
    ns.UF.UpdateAll(f, true)
    T.falsy(f.crest:IsShown(), "a normal mob: no crest")
    stub.units.target.classification = "elite"
    -- No portrait: on the name tab, as ever.
    DUI:Set("UnitFrames", "target.portrait", "none")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local _, rel3 = f.crest:GetPoint(1)
    T.eq(rel3, f.tab, "without a portrait it sits on the name tab")
    T.truthy(f.crestOnTab, "and the tab makes room")
    DUI:Set("UnitFrames", "target.portrait", "class")
    -- Back on: the dragon, no crest.
    DUI:Set("UnitFrames", "target.eliteDragon", true)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite:IsShown(), "the dragon is back")
    T.falsy(f.crest:IsShown(), "the crest gone")
end)

T.test("Elite dragon off, the portrait on its own: the crest goes with it, or stays on the frame with the icons", function()
    local DUI, ns = login()
    local f = ns.frames.target
    local p = f.portrait
    DUI:Set("UnitFrames", "target.eliteDragon", false)
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    T.truthy(f.crest:IsShown())
    local _, rel = f.crest:GetPoint(1)
    T.eq(rel, p, "on the portrait")
    T.eq(f.status:GetParent(), f.portraitHolder)
    T.eq(f.crest:GetParent(), f.status, "inside the holder with the icons, never anchored across")
    DUI:Set("UnitFrames", "target.portraitIconsStay", true)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    _, rel = f.crest:GetPoint(1)
    T.eq(rel, f.tab, "icons kept on the frame: the crest sits as with no portrait")
    T.truthy(f.crest:IsShown())
end)

T.test("the elite crest moves to a spot of its own and comes back home", function()
    local DUI, ns = login()
    local f = ns.frames.target
    local p = f.portrait
    DUI:Set("UnitFrames", "target.portrait", "none")
    stub.RunTimers()
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    local _, rel = f.crest:GetPoint(1)
    T.eq(rel, f.tab, "a profile that never moved it keeps it on the name tab")
    DUI:Set("UnitFrames", "target.crestPos", "outtopleft")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    _, rel = f.crest:GetPoint(1)
    T.eq(rel, f, "on the frame's spot")
    T.eq(f.crest:GetParent(), f.overlay, "out of the tab's clip")
    T.truthy(f.crest:IsShown(), "still shows there")
    T.falsy(f.crestOnTab, "the tab gives its room back")
    local _, _, _, x1, y1 = f.crest:GetPoint(1)
    DUI:Set("UnitFrames", "target.crestX", 7)
    DUI:Set("UnitFrames", "target.crestY", -4)
    stub.RunTimers()
    local _, _, _, x2, y2 = f.crest:GetPoint(1)
    T.eq(x2 - x1, 7, "nudged sideways"); T.eq(y2 - y1, -4, "nudged down")
    -- With a portrait and its dragon the crest stays away, spot or not.
    DUI:Set("UnitFrames", "target.portrait", "class")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite:IsShown(), "the dragon")
    T.falsy(f.crest:IsShown(), "no crest beside the dragon")
    -- Dragon off: the spot wins over the portrait's corner.
    DUI:Set("UnitFrames", "target.eliteDragon", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    _, rel = f.crest:GetPoint(1)
    T.eq(rel, f, "at its spot with a portrait too")
    T.truthy(f.crest:IsShown())
    DUI:Set("UnitFrames", "target.crestPos", "home")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    _, rel = f.crest:GetPoint(1)
    T.eq(rel, p, "home again: the portrait's corner")
end)

T.test("Level circle off: the number alone, outlined and a little bigger; the skull bigger", function()
    local DUI, ns = login()
    -- A texture has one alpha in game: an elite's gold must not bring the circle back.
    stub.AlphaRule = true
    local f = ns.frames.target
    local st = f.status
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    local size = st.levelText.__font[2]
    local skull = st.skull:GetWidth()
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    DUI:Set("UnitFrames", "target.levelShape", "round")   -- a drawn badge
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(st.levelBadge:IsShown(), "a drawn shape with the circle: the badge")
    T.eq(st.icons.level:GetAlpha(), 0, "the old art is never drawn under it")
    DUI:Set("UnitFrames", "target.levelCircle", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(st.levelText:IsShown())
    T.falsy(st.levelBadge:IsShown(), "no circle")
    T.eq(st.icons.level:GetAlpha(), 0, "and no art")
    T.truthy(tostring(st.levelText.__font[3]):find("OUTLINE"), "a dark edge round the digits")
    T.truthy(st.levelText.__font[2] > size, "a little bigger")
    stub.units.target.level = -1
    ns.UF.UpdateStatus(f)
    T.truthy(st.skull:IsShown())
    T.truthy(st.skull:GetWidth() > skull, "the skull fills the room too")
    -- A portrait set into its frame wears a tag, not a circle: gone too.
    for _, look in ipairs({ "classic", "socket" }) do
        DUI:Set("UnitFrames", "target.portraitLook", look)
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        T.eq(st.icons.level:GetAlpha(), 0, look)
        T.falsy(st.levelBadge:IsShown(), look)
    end
    DUI:Set("UnitFrames", "target.levelCircle", true)
    stub.RunTimers()
    stub.units.target.level = 27
    ns.UF.UpdateAll(f, true)
    T.eq(st.icons.level:GetAlpha(), 1, "back on: the socket's tag")
    T.falsy(st.levelBadge:IsShown(), "and not the badge")
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(st.levelBadge:IsShown(), "a classic portrait: the badge")
    T.eq(st.icons.level:GetAlpha(), 0)
    T.eq(st.levelText.__font[3], DUI.Style.Outline(), "the usual outline setting again")
    stub.AlphaRule = nil
end)

T.test("Level text size: 0 fits the badge, a picked size is used as it is", function()
    local DUI, ns = login()
    local f = ns.frames.target
    local st = f.status
    local scale = DUI.DB.General().fontScale or 1
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27 }
    ns.UF.UpdateAll(f, true)
    local fit = st.levelText.__font[2]
    DUI:Set("UnitFrames", "target.levelTextSize", 17)
    stub.RunTimers()
    T.eq(st.levelText.__font[2], 17 * scale, "the picked size")
    -- Circle off makes a fitted number bigger, never a picked one.
    DUI:Set("UnitFrames", "target.levelCircle", false)
    stub.RunTimers()
    T.eq(st.levelText.__font[2], 17 * scale, "the picked size without the circle too")
    T.truthy(tostring(st.levelText.__font[3]):find("OUTLINE"), "still its dark edge")
    DUI:Set("UnitFrames", "target.levelCircle", true)
    -- The round badge and the set-in portrait's tag fit the number differently:
    -- a picked size wins on both.
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    T.eq(st.levelText.__font[2], 17 * scale, "on the classic look's badge")
    DUI:Set("UnitFrames", "target.portraitLook", "socket")
    DUI:Set("UnitFrames", "target.levelTextSize", 0)
    stub.RunTimers()
    T.eq(st.levelText.__font[2], fit, "0 fits it to the badge again")
end)

T.test("Level text color: by difficulty until the frame picks white, the class color or one color", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "HUNTER", level = 25 }
    end)
    local Style = DUI.Style
    local f = ns.frames.target
    local st = f.status
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27, difficulty = 3 }
    ns.UF.UpdateAll(f, true)
    local c = QuestDifficultyColors.verydifficult
    local hard = { Style.Lighten(c.r, c.g, c.b, ns.UF.LEVEL_LIFT) }
    T.rgb(st.levelText.__textColor, hard, "by difficulty to start with")
    DUI:Set("UnitFrames", "target.levelCustom", { 0.2, 0.6, 0.9 })
    stub.RunTimers()
    T.rgb(st.levelText.__textColor, hard, "a custom color alone changes nothing")
    DUI:Set("UnitFrames", "target.levelColor", "custom")
    stub.RunTimers()
    T.rgb(st.levelText.__textColor, { 0.2, 0.6, 0.9 }, "one color")
    -- In a fight the level can be secret: the picked color still paints it.
    stub.units.target.level = stub.Secret(30)
    ns.UF.UpdateStatus(f)
    T.eq(st.levelText.__text.secretFormat, "%d", "a secret level still shows")
    T.rgb(st.levelText.__textColor, { 0.2, 0.6, 0.9 }, "in the picked color")
    stub.units.target.level = 27
    DUI:Set("UnitFrames", "target.levelColor", "white")
    stub.RunTimers()
    T.rgb(st.levelText.__textColor, ns.UF.LEVEL_SELF_COLOR, "white, whatever the difficulty")
    -- Class color: a player's class, lifted like the difficulty colors.
    stub.units.target = { name = "Frosty", isPlayer = true, class = "MAGE", level = 27 }
    DUI:Set("UnitFrames", "target.levelColor", "class")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    local mr, mg, mb = Style.ClassColor("MAGE")
    T.rgb(st.levelText.__textColor, { Style.Lighten(mr, mg, mb, ns.UF.LEVEL_LIFT) }, "the class color")
    DUI:Set("UnitFrames", "target.levelColor", "difficulty")
    stub.RunTimers()
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27, difficulty = 3 }
    ns.UF.UpdateAll(f, true)
    T.rgb(st.levelText.__textColor, hard, "back to difficulty")
    -- Your own frame: white by default, then its own pick, apart from the target's.
    local p = ns.frames.player
    DUI:Set("UnitFrames", "player.showLevel", true)
    stub.RunTimers()
    ns.UF.UpdateAll(p, true)
    T.rgb(p.status.levelText.__textColor, ns.UF.LEVEL_SELF_COLOR, "your own level in white")
    DUI:Set("UnitFrames", "player.levelColor", "custom")
    DUI:Set("UnitFrames", "player.levelCustom", { 1, 0.5, 0 })
    stub.RunTimers()
    T.rgb(p.status.levelText.__textColor, { 1, 0.5, 0 }, "your own pick")
    T.rgb(st.levelText.__textColor, hard, "the target keeps its own")
    DUI:Set("UnitFrames", "player.levelColor", "class")
    stub.RunTimers()
    local pr, pg, pb = Style.ClassColor("HUNTER")
    T.rgb(p.status.levelText.__textColor, { Style.Lighten(pr, pg, pb, ns.UF.LEVEL_LIFT) }, "your own class color")
    -- A class the game won't tell (a secret one in a fight) stays white, never the bars' gray.
    local class = _G.UnitClass
    _G.UnitClass = function(u) return stub.Secret("Hunter"), stub.Secret("HUNTER"), stub.Secret(3) end
    ns.UF.UpdateStatus(p)
    _G.UnitClass = class
    local w = Style.INK.VALUE
    T.rgb(p.status.levelText.__textColor, { Style.Lighten(w[1], w[2], w[3], ns.UF.LEVEL_LIFT) }, "an unknown class: white")
end)

T.test("Level text font: the name font until the level gets its own", function()
    local DUI, ns = login()
    local Style = DUI.Style
    local f = ns.frames.target
    local st = f.status
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27 }
    ns.UF.UpdateAll(f, true)
    T.eq(st.levelText:GetFont(), Style.FONT, "General's font to start with")
    DUI:Set("UnitFrames", "target.media.nameFont", "bangers")
    stub.RunTimers()
    T.eq(st.levelText:GetFont(), Style.FONTS.bangers.file, "the name font, as before")
    DUI:Set("UnitFrames", "target.media.levelFont", "lato")
    stub.RunTimers()
    T.eq(st.levelText:GetFont(), Style.FontFileOf("lato"), "its own font")
    T.eq(f.nameText:GetFont(), Style.FONTS.bangers.file, "the name keeps its own")
    DUI:Set("UnitFrames", "target.media.levelFont", "general")
    stub.RunTimers()
    T.eq(st.levelText:GetFont(), Style.FONTS.bangers.file, "General: back with the name font")
end)

T.test("Level text rows: a default and a row on every page with a level", function()
    local DUI = login()
    for _, id in ipairs({ "player", "target", "focus", "party", "targettarget", "pet" }) do
        for _, key in ipairs({ "levelTextSize", "levelColor", "levelCustom", "media.levelFont" }) do
            local path = id .. "." .. key
            T.truthy(DUI:Get("UnitFrames", path) ~= nil, path .. " has a default")
            T.truthy(DUI.Options.FindRow("UnitFrames", path), path .. " has a row")
        end
        T.eq(DUI:Get("UnitFrames", id .. ".levelTextSize"), 0, id .. ": fits the badge unless picked")
        T.eq(DUI:Get("UnitFrames", id .. ".levelColor"), "difficulty", id .. ": by difficulty unless picked")
        T.eq(DUI:Get("UnitFrames", id .. ".media.levelFont"), "general", id .. ": the name font unless picked")
    end
end)


-- What the level always looked like stays the default: the status art in the ring's dark metal
-- (an elite's gold), its digits nudged as ever, and no drawn badge.
T.test("the level's default is the classic badge: the art, its colors and the digits' old nudge", function()
    stub.AlphaRule = true
    local DUI, ns = login()
    local f = ns.frames.target
    local st = f.status
    T.eq(DUI:Get("UnitFrames", "target.levelShape"), "classic")
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27 }
    ns.UF.UpdateAll(f, true)
    T.falsy(st.levelBadge:IsShown(), "no drawn badge")
    T.eq(st.icons.level:GetAlpha(), 1, "the art")
    T.rgb(st.icons.level.__vertex, ns.UF.LEVEL_RING, "dark metal")
    local _, _, _, nx, ny = st.levelText:GetPoint(1)
    T.eq(nx, ns.UF.LEVEL_NUDGE[1], "the digits' old nudge on the ring")
    T.eq(ny, ns.UF.LEVEL_NUDGE[2])
    stub.units.target.classification = "elite"
    ns.UF.UpdateAll(f, true)
    T.rgb(st.icons.level.__vertex, ns.UF.ELITE_RING_COLORS.gold, "an elite's gold on the art")
    T.eq(st.icons.level:GetAlpha(), 1)
    local before = st.icons.level:GetWidth()
    DUI:Set("UnitFrames", "target.portraitScale", 1.5)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(st.icons.level:GetWidth() > before + 0.5, "it follows the portrait's size")
    DUI:Set("UnitFrames", "target.portraitScale", 1)
    DUI:Set("UnitFrames", "target.portrait", "none")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    _, _, _, nx, ny = st.levelText:GetPoint(1)
    T.eq(ny, ns.UF.LEVEL_NUDGE_BARE[2], "without a portrait: the old bare nudge")
    stub.AlphaRule = nil
end)

-- The sliders read what is drawn: the socket's tag, the number alone and a frame with no portrait
-- each have their own size, so the first step never jumps the digits.
T.test("the level sliders show the size actually drawn on the tag, the number alone and without a portrait", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 25 }
    end)
    DUI:Set("UnitFrames", "player.showLevel", true)
    local f = ns.frames.player
    local st = f.status
    local function drawn() return st.levelText.__font[2] end
    local function check(what)
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        local w, h, t = ns.UF.LevelAuto("player")
        T.eq(t, drawn(), what .. ": the digits")
        T.near(w, st.icons.level:GetWidth(), 1.01, what .. ": the width")
        T.near(h, st.icons.level:GetHeight(), 0.01, what .. ": the height")
    end
    DUI:Set("UnitFrames", "player.portraitLook", "socket")
    check("the socket's tag")
    DUI:Set("UnitFrames", "player.levelCircle", false)
    check("the number alone")
    DUI:Set("UnitFrames", "player.levelCircle", true)
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.portrait", "none")
    check("no portrait")
end)

T.test("the level-up swell reaches the socket's tag, the classic art and a drawn badge", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 25 }
    end)
    DUI:Set("UnitFrames", "player.showLevel", true)
    local f = ns.frames.player
    local bumped = {}
    local was = DUI.Motion.Bump
    DUI.Motion.Bump = function(obj) bumped[obj] = true end
    local ok, err = pcall(function()
        for _, case in ipairs({ { "socket", "classic" }, { "classic", "classic" }, { "classic", "round" } }) do
            DUI:Set("UnitFrames", "player.portraitLook", case[1])
            DUI:Set("UnitFrames", "player.levelShape", case[2])
            stub.RunTimers()
            stub.units.player.level = 25
            ns.UF.UpdateAll(f, true)
            bumped = {}
            stub.units.player.level = 26
            ns.UF.UpdateStatus(f, nil, true)
            T.truthy(bumped[f.status.icons.level], case[1] .. "/" .. case[2] .. ": the art swells")
            if case[2] ~= "classic" then T.truthy(bumped[f.status.levelBadge.ring], "and the drawn ring") end
        end
    end)
    DUI.Motion.Bump = was
    if not ok then error(err, 0) end
end)

T.test("the level badge matches the ring and keeps its size without a portrait", function()
    local DUI, ns = login()
    -- The drawn round badge: a portrait set into its frame wears a tag instead.
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    DUI:Set("UnitFrames", "target.levelShape", "round")
    stub.RunTimers()
    local f = ns.frames.target
    local badge, ring = f.status.icons.level, f.status.levelBadge.ring
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 10 }
    ns.UF.UpdateAll(f, true)
    T.rgb(ring.__vertex, ns.UF.LEVEL_RING, "dark metal")
    local w = badge:GetWidth()
    stub.units.target.classification = "elite"
    ns.UF.UpdateAll(f, true)
    T.rgb(ring.__vertex, ns.UF.ELITE_RING_COLORS.gold, "an elite's gold")
    DUI:Set("UnitFrames", "target.portrait", "none")
    T.near(badge:GetWidth(), w, nil, "same size without a portrait")
end)

T.test("a PvP-flagged unit shows crossed swords in its faction's color", function()
    local DUI, ns = login()
    local f = ns.frames.target
    local st = f.status
    stub.units.target = { name = "Moash", isPlayer = true, class = "WARRIOR", reaction = 2, pvp = true, faction = "Horde" }
    ns.UF.UpdateAll(f, true)
    T.truthy(st.icons.pvp:IsShown())
    T.rgb(st.icons.pvp.__vertex, ns.UF.PVP_COLORS.Horde, "horde red")
    stub.units.target.faction = "Alliance"
    ns.UF.UpdateStatus(f)
    T.rgb(st.icons.pvp.__vertex, ns.UF.PVP_COLORS.Alliance, "alliance blue")
    stub.units.target.pvp = false
    ns.UF.UpdateStatus(f)
    T.falsy(st.icons.pvp:IsShown())
    DUI:Set("UnitFrames", "target.showPvP", false)
    stub.units.target.pvp = true
    ns.UF.UpdateStatus(f)
    T.falsy(st.icons.pvp:IsShown(), "turned off")
end)

T.test("a frame with no unit yet (an empty group slot) skips its level", function()
    local DUI, ns = login()
    local f = ns.frames.target
    local real, unit = _G.UnitLevel, f.unitToken
    -- The client throws on a nil unit.
    _G.UnitLevel = function(u) assert(u ~= nil, "bad argument #1 to 'UnitLevel'"); return real(u) end
    f.unitToken = nil
    local ok, err = pcall(ns.UF.UpdateStatus, f)
    _G.UnitLevel, f.unitToken = real, unit
    T.truthy(ok, err)
    T.falsy(f.status.icons.level:IsShown())
end)

-- ---------------------------------------------------------------------
-- Threat in a group: the orange step and the threat % tag
-- ---------------------------------------------------------------------

local function onTarget(status, scaled, boss)
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, boss = boss,
                          threatList = { player = { status = status, scaled = scaled, raw = scaled, value = scaled * 10 } } }
end

T.test("threat: in a group the ring goes orange close to pulling and the tag shows your percent", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    local UF = ns.UF
    T.truthy(f.threatTag, "the target frame has a threat tag")
    stub.SetGroup(true)
    onTarget(0, 86.4)
    UF.UpdateAll(f, true)
    T.rgb(p.threatBand.__vertex, UF.THREAT_COLORS.warn, "orange: close to pulling")
    T.truthy(f.threatTag:IsShown())
    T.eq(f.threatTag.text:GetText(), "86%")
    T.rgb(f.threatTag.text.__textColor, UF.THREAT_COLORS.warn, "the tag in the same orange")
    onTarget(0, 40)
    UF.UpdateThreat(f)
    T.falsy(p.threatBand:IsShown(), "well below: no ring")
    T.eq(f.threatTag.text:GetText(), "40%")
    onTarget(3, 100)
    UF.UpdateThreat(f)
    settle()
    T.rgb(p.threatBand.__vertex, UF.THREAT_COLORS.aggro, "on you: red")
    T.rgb(f.threatTag.text.__textColor, UF.THREAT_COLORS.aggro)
    stub.units.target.threatList = nil
    UF.UpdateThreat(f)
    T.falsy(f.threatTag:IsShown(), "not on its list: no tag")
    stub.SetGroup(false)
end)

-- A mob's threat list updates many times a second in a group fight. The same
-- answer used to paint the ring, band, socket and border all over again.
T.test("threat: list updates with the same answer leave the frame alone; a change or a new layout draws it", function()
    local DUI, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    local UF = ns.UF
    stub.SetGroup(true)
    onTarget(0, 86.4)
    UF.UpdateAll(f, true)
    stub.RunTimers()
    local applied, real = 0, UF.ApplyThreat
    UF.ApplyThreat = function(g, ...) if g == f then applied = applied + 1 end; return real(g, ...) end
    stub.EnterCombat()
    for _ = 1, 5 do stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "target"); stub.RunTimers() end
    T.eq(applied, 0, "five updates, same level and percent")
    onTarget(0, 86.2)
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "target"); stub.RunTimers()
    T.eq(applied, 0, "the tag still reads 86%")
    onTarget(0, 88)
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "target"); stub.RunTimers()
    T.eq(applied, 1, "a new percent")
    T.eq(f.threatTag.text:GetText(), "88%")
    onTarget(3, 100)
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "target"); stub.RunTimers()
    T.eq(applied, 2, "pulled: drawn")
    settle()
    T.rgb(p.threatBand.__vertex, UF.THREAT_COLORS.aggro, "red")
    -- Turning the threat colors off reaches the frame at once.
    DUI:Set("UnitFrames", "target.showThreat", false)
    stub.LeaveCombat(); stub.RunTimers()
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "target"); stub.RunTimers()
    T.falsy(p.threatBand:IsShown(), "threat colors off: no ring")
    UF.ApplyThreat = real
    stub.SetGroup(false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("threat: alone with a pet the tag and the orange step show, as in a group", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    local UF = ns.UF
    stub.SetGroup(false)
    stub.units.pet = { name = "Spot", class = "WARRIOR" }
    onTarget(0, 86.4)
    UF.UpdateAll(f, true)
    T.rgb(p.threatBand.__vertex, UF.THREAT_COLORS.warn, "orange: about to take it from the pet")
    T.truthy(f.threatTag:IsShown())
    T.eq(f.threatTag.text:GetText(), "86%")
    stub.units.pet = nil
    UF.UpdateThreat(f)
    T.falsy(f.threatTag:IsShown(), "no pet: solo again")
end)

T.test("threat: solo there is no tag and no orange step (it's always on you)", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.SetGroup(false)
    onTarget(1, 95)
    ns.UF.UpdateAll(f, true)
    T.falsy(f.threatTag:IsShown())
    T.falsy(p.threatBand:IsShown())
    onTarget(3, 100)
    ns.UF.UpdateThreat(f)
    settle()
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.aggro, "the red ring stays, solo too")
    T.falsy(f.threatTag:IsShown())
end)

T.test("threat: on a boss the percent is secret: written whole, the ring from the plain state", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.SetGroup(true)
    onTarget(1, 92, true)
    stub.EnterCombat()
    ns.UF.UpdateAll(f, true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(f.threatTag:IsShown())
    T.eq(type(f.threatTag.text:GetText()), "table", "a secret, formatted by the client")
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.warn, "the state is plain: orange")
    stub.LeaveCombat()
    stub.SetGroup(false)
end)

T.test("threat: the tag and the orange are settings", function()
    local DUI, ns = login()
    local f = ns.frames.target
    DUI:Set("UnitFrames", "colors.threatWarn", { 0, 1, 0 })
    DUI:Set("UnitFrames", "target.threatTag", false)
    stub.RunTimers()
    T.rgb(ns.UF.THREAT_COLORS.warn, { DaylightUI.Style.Soften(0, 1, 0) })
    stub.SetGroup(true)
    onTarget(0, 90)
    ns.UF.UpdateAll(f, true)
    T.falsy(f.threatTag:IsShown(), "switched off")
    stub.SetGroup(false)
end)

T.test("threat: the tag goes on its own mover, and takes its size, font size, color, box and nudge", function()
    local DUI, ns = login()
    local f, UF = ns.frames.target, ns.UF
    local holder = f.threatHolder
    T.truthy(holder, "the target has a holder for the tag on its own")
    T.eq(f.threatTag:GetParent(), f, "on the frame by default")
    DUI:Set("UnitFrames", "target.threatTagX", 6)
    DUI:Set("UnitFrames", "target.threatTagWidth", 50)
    DUI:Set("UnitFrames", "target.threatTagHeight", 20)
    DUI:Set("UnitFrames", "target.threatTagSize", 15)
    DUI:Set("UnitFrames", "target.threatTagSlant", false)
    stub.RunTimers()
    local _, _, _, x = f.threatTag:GetPoint(1)
    T.eq(x, (f.cut or 0) + 6, "nudged sideways")
    T.near(f.threatTag:GetWidth(), 50, 1, "its width, straight ends")
    T.near(f.threatTag:GetHeight(), 20, 1)
    local _, size = f.threatTag.text:GetFont()
    T.eq(size, 15, "its own text size")
    DUI:Set("UnitFrames", "target.threatTagAt", "free")
    DUI:Set("UnitFrames", "target.threatTagBox", false)
    DUI:Set("UnitFrames", "target.threatTagColor", "white")
    stub.RunTimers()
    T.eq(f.threatTag:GetParent(), holder, "moved into its own holder")
    local _, rel = f.threatTag:GetPoint(1)
    T.eq(rel, holder, "never anchored to the frame")
    T.falsy(DaylightUI.Style.GetShell(f.threatTag):IsShown(), "no box: the number alone")
    stub.SetGroup(true)
    onTarget(3, 100)
    UF.UpdateAll(f, true)
    T.rgb(f.threatTag.text.__textColor, DaylightUI.Style.INK.VALUE, "white, though it's on you")
    f:Hide()
    T.falsy(holder:IsShown(), "hides with the frame")
    f:Show()
    T.truthy(holder:IsShown(), "and comes back with it")
    DUI:Set("UnitFrames", "target.threatTagAt", "frame")
    stub.RunTimers()
    T.eq(f.threatTag:GetParent(), f, "back on the frame")
    T.falsy(holder:IsShown())
    stub.SetGroup(false)
end)

-- ---------------------------------------------------------------------
-- The aggro ring fills: a red wipe runs round the ring behind a glow head
-- when aggro comes, and back when it goes.
-- ---------------------------------------------------------------------

local function wolf(threat)
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = threat }
end

T.test("ring fill: aggro gained fills the red round the ring, then the plain band", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    wolf(nil)
    ns.UF.UpdateAll(f, true)
    wolf(3)
    ns.UF.UpdateThreat(f)
    T.falsy(p.threatBand:IsShown(), "the plain band waits for the fill")
    T.truthy(p.fill:IsShown(), "the wipe")
    T.truthy(p.head:IsShown(), "the glow head")
    step(0.1)
    T.truthy(p.fillAt > 0 and p.fillAt < 1, "part of the way: " .. tostring(p.fillAt))
    T.truthy(p.fill.__cooldown, "drawn through the cooldown swipe")
    settle()
    T.eq(p.fillAt, 1)
    T.truthy(p.threatBand:IsShown(), "landed: the plain red band")
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.aggro)
    T.falsy(p.fill:IsShown())
    T.falsy(p.head:IsShown())
    ns.UF.UpdateThreat(f)
    T.truthy(p.threatBand:IsShown(), "a repeat threat event changes nothing")
    T.falsy(p.fill:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ring fill: aggro lost unwinds back to the gray ring", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    wolf(3)
    ns.UF.UpdateAll(f, true)
    T.truthy(p.threatBand:IsShown())
    wolf(0)
    ns.UF.UpdateThreat(f)
    T.falsy(p.threatBand:IsShown(), "the plain band goes, the wipe takes over")
    T.truthy(p.fill:IsShown())
    step(0.1)
    T.truthy(p.fillAt > 0 and p.fillAt < 1)
    settle()
    T.eq(p.fillAt, 0)
    T.falsy(p.fill:IsShown())
    T.falsy(p.head:IsShown())
    T.falsy(p.threatBand:IsShown(), "gray again")
end)

T.test("ring fill: lost mid-fill unwinds from where it got to", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    wolf(nil)
    ns.UF.UpdateAll(f, true)
    wolf(3)
    ns.UF.UpdateThreat(f)
    step(0.1)
    local at = p.fillAt
    wolf(nil)
    ns.UF.UpdateThreat(f)
    T.eq(p.fillAt, at, "starts where the fill was")
    step(0.05)
    T.truthy(p.fillAt < at, "and goes back")
    settle()
    T.eq(p.fillAt, 0)
    T.falsy(p.threatBand:IsShown())
end)

T.test("ring fill: a target swap snaps to the new target's state", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    wolf(nil)
    ns.UF.UpdateAll(f, true)
    wolf(3)
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(p.threatBand:IsShown(), "red at once")
    T.falsy(p.fill:IsShown())
    wolf(nil)
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(p.threatBand:IsShown(), "gray at once")
    T.falsy(p.fill:IsShown())
    T.isnil(f.threatFresh, "the mark is cleared after the swap")
end)

T.test("ring fill: the secret path and the orange step snap", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    wolf(nil)
    ns.UF.UpdateAll(f, true)
    wolf(3)
    ns.UF.UpdateThreat(f)
    step(0.1)
    local flag = stub.Secret(true)
    ns.UF.ApplyThreat(f, nil, flag)
    T.falsy(p.fill:IsShown(), "a running fill is cut")
    T.falsy(p.head:IsShown())
    T.truthy(p.threatBand:IsShown())
    T.eq(p.threatBand.__alphaFromBoolean[1], flag, "the client picks, as before")
    ns.UF.ApplyThreat(f, "warn")
    T.truthy(p.threatBand:IsShown(), "orange at once")
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.warn)
    T.falsy(p.fill:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ring fill: from orange the red fills over it, then lands", function()
    local _, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    ns.UF.ApplyThreat(f, "warn")
    ns.UF.ApplyThreat(f, "aggro")
    T.truthy(p.threatBand:IsShown(), "the orange stays under the wipe")
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.warn)
    T.truthy(p.fill:IsShown())
    settle()
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.aggro, "red once it lands")
    ns.UF.ApplyThreat(f, "warn")
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.warn, "red to orange: at once")
    T.falsy(p.fill:IsShown())
end)

T.test("ring fill: your own ring fills entering combat and unwinds leaving it", function()
    local _, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", health = 5, maxHealth = 5 }
    end)
    local p = ns.frames.player.portrait
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.truthy(p.fill:IsShown(), "fills")
    T.falsy(p.threatBand:IsShown())
    settle()
    T.truthy(p.threatBand:IsShown())
    stub.units.player.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.truthy(p.fill:IsShown(), "unwinds")
    T.falsy(p.threatBand:IsShown())
    settle()
    T.falsy(p.fill:IsShown())
    T.falsy(p.threatBand:IsShown())
end)

T.test("ring fill: motion off, or no portrait, snaps", function()
    local DUI, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    DaylightUI.DB.General().motion = false
    wolf(nil)
    ns.UF.UpdateAll(f, true)
    wolf(3)
    ns.UF.UpdateThreat(f)
    T.truthy(p.threatBand:IsShown(), "red at once")
    T.falsy(p.fill:IsShown())
    T.falsy(p.head:IsShown())
    DaylightUI.DB.General().motion = true
    wolf(nil)
    ns.UF.UpdateThreat(f)
    DUI:Set("UnitFrames", "target.portrait", "none")
    stub.RunTimers()
    wolf(3)
    ns.UF.UpdateThreat(f)
    T.falsy(p.fill:IsShown(), "no ring: nothing to fill")
    T.eq(DaylightUI.Style.GetShell(f.tab).opts.borderColor, ns.UF.THREAT_COLORS.aggro, "the tab goes red at once")
end)

T.test("ring color: the class gradient by default, light gray, or dark like the frame's border", function()
    local DUI, ns = login()
    -- Measures the classic ring's own art and sizes.
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.units.target = { name = "Zap", isPlayer = true, class = "MAGE", reaction = 2 }
    ns.UF.UpdateAll(f, true)
    T.eq(DUI:Get("UnitFrames", "target.portraitRing"), "class")
    DUI:Set("UnitFrames", "target.portraitRing", "light")
    ns.UF.UpdateAll(f, true)
    T.rgb(p.ring.__vertex, ns.UF.RING_COLOR, "the gray band")
    T.eq(p.ring.__texture, DUI.MEDIA .. "portrait-band.png")
    DUI:Set("UnitFrames", "target.portraitRing", "dark")
    ns.UF.UpdateAll(f, true)
    local g = p.ring.__gradient
    T.truthy(g, "the dark ring is a gradient")
    T.eq(g[1], "VERTICAL")
    T.near(g[2].r, DUI.Style.BAND[1]); T.near(g[3].r, DUI.Style.BAND_LIT[1], nil, "lit at the top")
    DUI:Set("UnitFrames", "target.portraitRing", "class")
    ns.UF.UpdateAll(f, true)
    local lo, hi = DUI.Gradients.Colors("MAGE")
    g = p.ring.__gradient
    T.eq(g[1], "VERTICAL"); T.eq(g[2], lo); T.eq(g[3], hi, "the mage pair, light end on top")
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2 }
    ns.UF.UpdateAll(f, true)
    lo = DUI.Gradients.Colors("HOSTILE")
    T.eq(p.ring.__gradient[2], lo, "an NPC: its reaction's pair")
    DUI:Set("UnitFrames", "target.portraitRing", "light")
    ns.UF.UpdateAll(f, true)
    T.rgb(p.ring.__vertex, ns.UF.RING_COLOR, "back to gray")
    T.isnil(p.ring.__gradient, "the gradient is cleared")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ring color: the accent on every frame, or the Daylight gradient", function()
    local DUI, ns = login()
    -- Measures the classic ring's own art and sizes.
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    local f, p = ns.frames.target, ns.frames.target.portrait
    stub.units.target = { name = "Zap", isPlayer = true, class = "MAGE", reaction = 2 }
    DUI:Set("general", "accent", "gradient")
    DUI:Set("UnitFrames", "target.portraitRing", "accent")
    ns.UF.UpdateAll(f, true)
    local a, b = DUI.Style.AccentPair()
    local g = p.ring.__gradient
    T.truthy(g, "a gradient accent: its pair")
    T.eq(g[1], "VERTICAL")
    T.near(g[2].r, a[1]); T.near(g[3].r, b[1], nil, "whatever the unit's class")
    T.eq(p.ring.__texture, ns.UF.RING_FILE)
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.2, 0.7, 0.4 })
    ns.UF.UpdateAll(f, true)
    T.rgb(p.ring.__vertex, { 0.2, 0.7, 0.4 }, "a one-color accent")
    T.isnil(p.ring.__gradient, "its gradient cleared")
    T.eq(p.ring.__texture, ns.UF.RING_LIT_FILE, "shaded by the texture")
    T.eq(p.fillFile, ns.UF.RING_LIT_FILE, "the red band shaded too")
    DUI:Set("UnitFrames", "target.portraitRing", "daylight")
    ns.UF.UpdateAll(f, true)
    local shape = DUI.Style.GRADIENT_SHAPE
    g = p.ring.__gradient
    T.truthy(g, "the Daylight gradient")
    T.near(g[2].r, shape[1][1]); T.near(g[3].r, shape[2][1], nil, "pink on top, whatever the accent")
    T.eq(p.ring.__texture, ns.UF.RING_FILE)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ring color: with a gradient ring the red ring is lit from above too", function()
    local DUI, ns = login()
    -- Measures the classic ring's own art and sizes.
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    local f, p = ns.frames.target, ns.frames.target.portrait
    DUI:Set("UnitFrames", "target.portraitRing", "light")
    ns.UF.UpdateAll(f, true)
    T.eq(p.threatBand.__texture, DUI.MEDIA .. "portrait-band.png", "light: the flat red band")
    T.eq(p.fillFile, DUI.MEDIA .. "portrait-band.png")
    DUI:Set("UnitFrames", "target.portraitRing", "class")
    wolf(nil)
    ns.UF.UpdateAll(f, true)
    T.eq(p.threatBand.__texture, ns.UF.RING_LIT_FILE, "the red band shaded top to bottom")
    T.eq(p.fillFile, ns.UF.RING_LIT_FILE, "and the red sweeping round")
    wolf(3)
    ns.UF.UpdateThreat(f)
    settle()
    T.truthy(p.threatBand:IsShown())
    T.rgb(p.threatBand.__vertex, ns.UF.THREAT_COLORS.aggro, "still the aggro red")
    DUI:Set("UnitFrames", "target.portraitRing", "dark")
    ns.UF.UpdateAll(f, true)
    T.eq(p.threatBand.__texture, ns.UF.RING_LIT_FILE, "the dark ring too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ring color: the ring takes the class gradient, an elite's dragon keeps its rank's color", function()
    local DUI, ns = login()
    local f, p = ns.frames.target, ns.frames.target.portrait
    DUI:Set("UnitFrames", "target.portraitRing", "class")
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite" }
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite:IsShown())
    local lo = DUI.Gradients.Colors("HOSTILE")
    T.eq(p.ring.__gradient[2], lo, "the ring: the pair")
    T.isnil(p.elite.__gradient, "the dragon: no gradient")
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "gold says elite at a glance")
    stub.units.target.threat = 2
    ns.UF.UpdateThreat(f)
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "aggro leaves it gold")
    T.truthy(p.eye:IsShown(), "only its eyes catch fire")
    stub.units.target.threat = nil
    ns.UF.UpdateThreat(f)
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "gold again")
    -- A secret "is tanking" value. The client decides whether the eyes light.
    ns.UF.ApplyThreat(f, nil, stub.Secret(true))
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "gold")
    T.truthy(p.eye:IsShown(), "the eyes, their alpha the client's pick")
    T.truthy(p.eye.__alphaFromBoolean, "alpha from the secret flag")
    ns.UF.ApplyThreat(f, nil, nil)
    T.falsy(p.eye:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("your own dragon: off by default; on, mirrored to the outer side, in your pick of color", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN" }
    end)
    local f, p = ns.frames.player, ns.frames.player.portrait
    ns.UF.UpdateAll(f, true)
    T.falsy(p.elite:IsShown(), "off by default")
    DUI:Set("UnitFrames", "player.portraitDragon", true)
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite:IsShown())
    T.truthy(p.ring:IsShown())
    T.eq(p.elite.__texCoord[1], 1, "the player's ring is on the left: mirrored")
    T.eq(p.elite.__texCoord[2], 0)
    local _, _, _, ex = p.eye:GetPoint(1)
    T.near(ex, -p.elite:GetWidth() * ns.UF.DRAGON_EYE.x, 0.01, "the eyes mirrored with it")
    local lo, hi = DUI.Gradients.Colors("PALADIN")
    T.eq(p.elite.__gradient[2], lo, "class gradient by default: your class pair")
    T.eq(p.elite.__gradient[3], hi)
    DUI:Set("UnitFrames", "player.portraitRing", "light")
    ns.UF.UpdateAll(f, true)
    T.eq(p.elite.__gradient[2], lo, "whatever the ring's color")
    DUI:Set("UnitFrames", "player.portraitDragonColor", "gold")
    ns.UF.UpdateAll(f, true)
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.gold, "gold")
    T.isnil(p.elite.__gradient)
    DUI:Set("UnitFrames", "player.portraitDragonColor", "silver")
    ns.UF.UpdateAll(f, true)
    T.rgb(p.elite.__vertex, ns.UF.ELITE_RING_COLORS.silver, "silver")
    DUI:Set("UnitFrames", "player.portraitDragonColor", "accent")
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.2, 0.6, 0.9 })
    ns.UF.UpdateAll(f, true)
    T.rgb(p.elite.__vertex, { 0.2, 0.6, 0.9 }, "a one-color accent")
    T.isnil(p.elite.__gradient)
    DUI:Set("general", "accent", "gradient")
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite.__gradient, "a gradient accent: its pair")
    DUI:Set("UnitFrames", "player.portraitDragonColor", "class")
    ns.UF.UpdateAll(f, true)
    T.truthy(p.elite.__gradient, "class again")
    ns.UF.ApplyThreat(f, "aggro")
    T.truthy(p.elite.__gradient, "in a fight it keeps your colors")
    T.truthy(p.eye:IsShown(), "its eyes catch fire")
    ns.UF.ApplyThreat(f, nil)
    T.falsy(p.eye:IsShown(), "and go out")
    DUI:Set("UnitFrames", "player.portraitDragon", false)
    ns.UF.UpdateAll(f, true)
    T.falsy(p.elite:IsShown(), "off again")
    T.falsy(p.eye:IsShown())
    DUI:Set("UnitFrames", "player.portraitDragon", true)
    DUI:Set("UnitFrames", "player.portrait", "none")
    ns.UF.UpdateAll(f, true)
    T.falsy(p:IsShown(), "no portrait, no dragon")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ring color: an enemy whose class the game hides gets its class color", function()
    local DUI, ns = login()
    -- Measures the classic ring's own art and sizes.
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    DUI:Set("UnitFrames", "target.portraitRing", "class")
    stub.units.target = { name = "Rival", isPlayer = true, class = "MAGE", classHidden = true, reaction = 2 }
    local f, p = ns.frames.target, ns.frames.target.portrait
    ns.UF.UpdateAll(f, true)
    T.truthy(issecretvalue(p.ring.__vertex[1]), "the client's secret class color, straight to the texture")
    T.eq(p.ring.__texture, ns.UF.RING_LIT_FILE, "shaded by the texture, since a secret can't make a pair")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("ring thickness and its middle line: the ring and everything drawn on it (red band, sweep, pulse, arrival light) take the same art; the picture inside follows the opening", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    -- Measures the classic ring's own art and sizes.
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    local UF = ns.UF
    local f = ns.frames.player
    local p = f.portrait
    UF.UpdateAll(f, true)
    T.truthy(p.ring:GetTexture():find("portrait-band.png", 1, true), "normal, with its line, by default")
    local R = p:GetWidth() / 2
    T.near(p.radius, R * (1 + UF.RING_WIDTHS.normal) / 2, 1e-6)
    local normalMask = p.mask:GetWidth()
    DUI:Set("UnitFrames", "player.portraitRingWidth", "thick")
    DUI:Set("UnitFrames", "player.portraitRingLine", false)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    UF.UpdateAll(ns.frames.target, true)
    T.eq(ns.frames.target.ringFile, UF.RingFiles("normal", true), "each frame its own: the target's stays normal")
    local file, lit = UF.RingFiles("thick", false)
    T.truthy(file:find("portrait-band-thick-smooth.png", 1, true))
    local used = { [file] = true, [lit] = true }
    T.truthy(used[p.ring:GetTexture()], "the ring")
    T.truthy(used[p.threatBand:GetTexture()], "the red aggro band")
    T.truthy(used[p.pulse:GetTexture()], "the pulse")
    T.truthy(used[p.fillFile], "the aggro sweep")
    T.near(p.radius, R * (1 + UF.RING_WIDTHS.thick) / 2, 1e-6, "the sweep's light runs down the thick band's middle")
    T.truthy(p.mask:GetWidth() < normalMask, "a smaller picture inside")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("upgrade step 18: a shared ring thickness and line move onto every frame with a portrait", function()
    local _, ns = login()
    local uf = { portraits = { icons = "game", ringWidth = "thin", ringLine = false }, target = { width = 200 } }
    ns.UPGRADE_STEPS[18](uf)
    for _, key in ipairs({ "player", "target", "focus", "party", "arena" }) do
        T.eq(uf[key].portraitRingWidth, "thin", key)
        T.eq(uf[key].portraitRingLine, false, key)
    end
    T.eq(uf.target.width, 200, "the frame's other settings stay")
    T.eq(uf.portraits.ringWidth, nil); T.eq(uf.portraits.ringLine, nil)
    T.eq(uf.portraits.icons, "game", "the icon style stays shared")
    uf = { portraits = { icons = "game" } }
    ns.UPGRADE_STEPS[18](uf)
    T.eq(uf.player, nil, "nothing changed from the defaults: no frame settings written")
end)

T.test("square and angled portraits: every layer takes the shape's art, lights ride its outline, elites get the gold frame", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    -- Measures the classic ring's own art and sizes.
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "target.portraitLook", "classic")
    stub.RunTimers()
    local UF = ns.UF
    local f, p = ns.frames.target, ns.frames.target.portrait
    wolf(nil)
    UF.UpdateAll(f, true)
    T.eq(p.mask.__texture, DUI.MEDIA .. "crest-disc.png", "round by default")
    T.falsy(p.corners)
    DUI:Set("UnitFrames", "target.portraitShape", "square")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local file, lit = UF.RingFiles("normal", true, "square")
    local used = { [file] = true, [lit] = true }
    T.truthy(file:find("portrait-square-band.png", 1, true))
    T.truthy(used[p.ring:GetTexture()], "the band")
    T.truthy(used[p.threatBand:GetTexture()], "the red aggro band")
    T.truthy(used[p.pulse:GetTexture()], "the pulse")
    T.truthy(used[p.fillFile], "the aggro sweep")
    T.eq(p.mask.__texture, DUI.MEDIA .. "portrait-square-hole.png", "the picture cropped square")
    T.eq(p.halo.__texture, DUI.MEDIA .. "portrait-square-glow.png", "a square halo")
    UF.UpdateAll(ns.frames.player, true)
    T.falsy(ns.frames.player.portrait.shapeArt, "each frame has its own shape: the player's stays round")
    -- Half way between top and right, the light sits on the square's corner.
    local x, y = UF.RingPoint(p, math.pi / 4)
    T.near(x, p.radius, 1e-6); T.near(y, p.radius, 1e-6)
    x, y = UF.RingPoint(p, 0)
    T.near(x, 0, 1e-6); T.near(y, p.radius, 1e-6, "the top edge's middle")
    -- Aggro fills round it, the head on the outline.
    wolf(3)
    UF.UpdateThreat(f)
    step(0.1)
    T.truthy(p.fill:IsShown() and p.head:IsShown())
    settle()
    T.truthy(p.threatBand:IsShown(), "landed: the red band in the square's art")
    -- An elite: the gold frame, no dragon, no eyes even with aggro.
    stub.units.target.classification = "elite"
    UF.UpdateAll(f, true)
    UF.UpdateThreat(f)
    T.truthy(p.elite:IsShown())
    T.eq(p.elite.__texture, DUI.MEDIA .. "portrait-square-elite.png")
    T.falsy(p.eye:IsShown(), "only the dragon has eyes")
    T.rgb(p.elite.__vertex, UF.ELITE_RING_COLORS.gold, "the frame stays gold with aggro")
    -- Angled: the target's portrait sits on the frame's right end, the player's on its left.
    DUI:Set("UnitFrames", "target.portraitShape", "angled")
    DUI:Set("UnitFrames", "player.portraitShape", "angled")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.truthy(p.ring:GetTexture():find("portrait-angled-r-band", 1, true), "the target: leaning right")
    T.eq(p.elite.__texture, DUI.MEDIA .. "portrait-angled-r-elite.png")
    local pp = ns.frames.player.portrait
    UF.UpdateAll(ns.frames.player, true)
    T.truthy(pp.ring:GetTexture():find("portrait-angled-l-band", 1, true), "the player: leaning left")
    -- The lean: below the middle, the outer (right) side is tucked in.
    local lx = UF.RingPoint(p, math.pi * 0.75)
    T.truthy(lx < p.radius - 1e-6, "the tucked-in corner is closer in")
    -- Back to round: the dragon and the round crop.
    DUI:Set("UnitFrames", "target.portraitShape", "round")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.eq(p.elite.__texture, UF.DRAGON_FILE)
    T.eq(p.mask.__texture, DUI.MEDIA .. "crest-disc.png")
    T.falsy(p.corners)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the game's own class icons: its classicon atlas, Daylight UI's own when the client has none", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local _, order = UF.IconStyleChoices()
    T.eq(order[2], "game", "in the menu with no icon pack installed")
    local had = C_Texture and C_Texture.GetAtlasInfo
    _G.C_Texture = _G.C_Texture or {}
    C_Texture.GetAtlasInfo = function(name)
        if name == "classicon-rogue" then
            return { file = 12345, leftTexCoord = 0.1, rightTexCoord = 0.2, topTexCoord = 0.3, bottomTexCoord = 0.4 }
        end
    end
    local file, l, r = UF.ClassIcon("ROGUE", "game")
    T.eq(file, 12345, "the atlas's file")
    T.eq(l, 0.1); T.eq(r, 0.2)
    file = UF.ClassIcon("MAGE", "game")
    T.truthy(type(file) == "string" and file:find("mage", 1, true), "no atlas: Daylight UI's own")
    C_Texture.GetAtlasInfo = had
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait on its own leaves the frame for its own movable holder", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10, level = 20 }
    end)
    stub.RunTimers()
    local UF, f = ns.UF, ns.frames.player
    local p, h, key = f.portrait, f.portraitHolder, UF.PORTRAIT_FREE.player
    T.truthy(h, "player, target and focus each get a holder")
    T.truthy(DUI.Movers.Get(key).suspended, "no handle while it sits on the frame")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.eq(p:GetParent(), h)
    T.truthy(p:IsShown()); T.truthy(h:IsShown())
    T.falsy(DUI.Movers.Get(key).suspended)
    local _, rel = p:GetPoint(1)
    T.eq(rel, h, "centered in its holder, never on the frame")
    T.eq(f.status:GetParent(), h, "the icons riding on the ring go along")
    T.eq(f.__hitRect[1], 0, "the frame's hit rect is its own again")
    T.eq(f.tabInset, UF.TAB_INSET, "the name tab no longer clears a ring")
    T.eq(f.ringReach, 0)
    T.eq(p.icon.__texture, DUI.MEDIA .. "class\\rogue.tga", "still drawn")
    f:Hide()
    T.falsy(h:IsShown(), "hides with its frame")
    f:Show()
    T.truthy(h:IsShown())
    DUI:Set("UnitFrames", "player.portrait", "none")
    stub.RunTimers()
    T.falsy(h:IsShown())
    T.truthy(DUI.Movers.Get(key).suspended, "no handle for a portrait that isn't there")
    DUI:Set("UnitFrames", "player.portrait", "class")
    DUI:Set("UnitFrames", "player.portraitAt", "frame")
    stub.RunTimers()
    T.eq(p:GetParent(), f, "back on the frame")
    T.eq(f.status:GetParent(), f)
    T.truthy(f.__hitRect[1] < 0, "the ring is clickable again")
    T.falsy(h:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the target's portrait on its own comes and goes with its target, skull and all", function()
    local DUI, ns = login()
    stub.RunTimers()
    local f = ns.frames.target
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    T.eq(f.dotSkull:GetParent(), f.portraitHolder, "the DoT skull rides on the ring")
    T.falsy(f.portraitHolder:IsShown(), "no target, no portrait")
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2 }
    f:Show()
    ns.UF.UpdateAll(f, true)
    T.truthy(f.portraitHolder:IsShown())
    f:Hide()
    T.falsy(f.portraitHolder:IsShown())
    DUI:Set("UnitFrames", "target.portraitAt", "frame")
    stub.RunTimers()
    T.eq(f.dotSkull:GetParent(), f.overlay)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait on its own can leave its icons on the frame", function()
    local DUI, ns = login()
    stub.RunTimers()
    local f = ns.frames.target
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    DUI:Set("UnitFrames", "target.portraitIconsStay", true)
    stub.RunTimers()
    T.eq(f.portrait:GetParent(), f.portraitHolder, "the ring still goes")
    T.eq(f.status:GetParent(), f, "crown, Zzz, PvP and level stay")
    T.eq(f.dotSkull:GetParent(), f.overlay, "so does the DoT skull")
    local _, rel = f.status.icons.rest:GetPoint(1)
    T.eq(rel, f.tab, "the Zzz sits by the name tab, as with no portrait")
    local _, srel = f.dotSkull:GetPoint(1)
    T.eq(srel, f, "the skull past the frame's end")
    DUI:Set("UnitFrames", "target.portraitIconsStay", false)
    stub.RunTimers()
    T.eq(f.status:GetParent(), f.portraitHolder)
    _, rel = f.status.icons.rest:GetPoint(1)
    T.eq(rel, f.portrait)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("no portrait and no name tab: icons beside the frame, combat and elite on its border", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", leader = true, pvp = true,
                              faction = "Alliance" }
        stub.resting = true
    end)
    for _, u in ipairs({ "player", "target" }) do
        DUI:Set("UnitFrames", u .. ".portrait", "none")
        DUI:Set("UnitFrames", u .. ".nameOnBar", true)
    end
    stub.RunTimers()
    local f = ns.frames.player
    T.falsy(f.tab:IsShown())
    local icons = f.status.icons
    for _, key in ipairs({ "leader", "rest", "pvp" }) do
        local pt, rel, rp = icons[key]:GetPoint(1)
        T.eq(rel, f, key .. " hangs off the frame, not the hidden tab")
        T.truthy(pt:find("RIGHT") and rp:find("LEFT"), key .. " beside the outer end")
    end
    local shell = DaylightUI.Style.GetShell(f)
    stub.EnterCombat()
    T.rgb(shell.opts.borderColor, ns.UF.THREAT_COLORS.aggro, "in a fight the frame's border goes red")
    stub.LeaveCombat()
    T.isnil(shell.opts.borderColor, "and back")

    local t = ns.frames.target
    stub.units.target = { name = "Grell", isPlayer = false, reaction = 2, classification = "elite", level = 20 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    ns.UF.UpdateAll(t, true)
    local ts = DaylightUI.Style.GetShell(t)
    T.truthy(t.crest:IsShown(), "no tab, but the badge still shows")
    local cp, crel, crp = t.crest:GetPoint(1)
    T.eq(cp, "CENTER"); T.eq(crel, t, "on the frame itself")
    T.eq(crp, "TOPRIGHT", "on its outer top corner, the level badge's end")
    T.eq(t.crest:GetParent(), t.overlay, "outside the tab's clip, so none of it is cut off")
    T.rgb(ts.opts.borderColor, ns.UF.CREST_COLORS.gold, "the elite's gold on the border at rest")
    -- In a fight the border turns red for aggro: the badge is what still says elite.
    stub.units.target.threat = 3
    stub.FireEvent("UNIT_THREAT_SITUATION_UPDATE", "player")
    ns.UF.UpdateThreat(t)
    T.rgb(ts.opts.borderColor, ns.UF.THREAT_COLORS.aggro, "aggro takes the border")
    T.truthy(t.crest:IsShown(), "and the badge stays up through it")
    stub.units.target.threat = 0
    ns.UF.UpdateThreat(t)
    -- With no level badge below, the crown still clears the elite badge above.
    DUI:Set("UnitFrames", "target.showLevel", false)
    stub.RunTimers()
    local _, _, _, cx = t.status.icons.leader:GetPoint(1)
    T.truthy(cx >= ns.UF.CREST_SIZE / 2, "the crown starts past the badge: " .. tostring(cx))
    DUI:Set("UnitFrames", "target.showLevel", true)
    stub.RunTimers()
    DUI:Set("UnitFrames", "target.nameOnBar", false)
    stub.RunTimers()
    ns.UF.UpdateAll(t, true)
    T.truthy(t.crest:IsShown(), "with the tab back, the badge is back")
    T.isnil(ts.opts.borderColor, "and the border is plain")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the level's own look: size, nudge on the portrait, number only, color, ring and font", function()
    -- A texture has one alpha in game: the old art stays hidden through its color's alpha.
    stub.AlphaRule = true
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 25 }
    end)
    DUI:Set("UnitFrames", "player.showLevel", true)
    -- The badge is the classic portrait's; the socket's tag takes no shape or ring.
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    local f = ns.frames.player
    local st = f.status
    ns.UF.UpdateAll(f, true)
    local w, h = st.icons.level:GetSize()
    local _, _, _, x0, y0 = st.icons.level:GetPoint(1)
    local R = f.portrait:GetWidth() / 2
    local fit = ns.UF.LevelTextSize(f, R)
    local aw, ah, at = ns.UF.LevelAuto("player")
    T.truthy(aw > 0 and at >= 8, "the sliders show what it comes to on its own")
    local page = DUI.Options.GetPage("UnitFrames.player")
    local item
    for _, g in ipairs(page.groups) do for _, it in ipairs(g.items) do if it.key == "player.levelWidthPx" then item = it end end end
    T.truthy(item, "the width slider")
    T.eq(DUI.Options.Get(page, item), aw, "it reads that, not 0")
    T.eq(DUI.Options.Default(page, item), aw, "and that is its default")
    DUI.Options.Set(page, item, aw)
    T.eq(DUI:Get("UnitFrames", "player.levelWidthPx"), 0, "picking the same number keeps it following the portrait")
    DUI.Options.Set(page, item, aw + 5)
    T.eq(DUI:Get("UnitFrames", "player.levelWidthPx"), aw + 5, "another number is kept")
    DUI.Options.Set(page, item, 0)
    DUI:Set("UnitFrames", "player.levelWidthPx", 40)
    DUI:Set("UnitFrames", "player.levelHeightPx", 30)
    stub.RunTimers()
    local w2, h2 = st.icons.level:GetSize()
    T.truthy(math.abs(w2 - 40) < 0.01 and math.abs(h2 - 30) < 0.01, "width and height in pixels, on their own")
    T.eq(ns.UF.LevelTextSize(f, R), fit, "the digits keep their size when the badge's size changes")
    DUI:Set("UnitFrames", "player.levelWidthPx", 0)
    DUI:Set("UnitFrames", "player.levelHeightPx", 0)
    -- Stale offsets (from Design mode) don't move it while it sits on the portrait.
    DUI:Set("UnitFrames", "player.levelX", 7)
    DUI:Set("UnitFrames", "player.levelY", -4)
    stub.RunTimers()
    local _, _, _, x1, y1 = st.icons.level:GetPoint(1)
    T.eq(x1, x0, "home on the portrait: defaults")
    T.eq(y1, y0)
    DUI:Set("UnitFrames", "player.levelTextSize", 21)
    stub.RunTimers()
    T.eq(ns.UF.LevelTextSize(f, R), 21, "digits at the pixels asked")
    DUI:Set("UnitFrames", "player.levelTextSize", 0)
    DUI:Set("UnitFrames", "player.levelShape", "square")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(st.levelBadge:IsShown() and st.icons.level:GetAlpha() == 0, "the badge is drawn, not the old art")
    T.eq(st.levelBadge.ring.__texture, ns.UF.RingFiles("thin", false, "square"), "a square wears the square ring, thin")
    DUI:Set("UnitFrames", "player.levelRingWidth", "thick")
    DUI:Set("UnitFrames", "player.levelShape", "angled")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.eq(st.levelBadge.ring.__texture, ns.UF.RingFiles("thick", false, "angled-l"), "angled and thick: that art")
    DUI:Set("UnitFrames", "player.levelShape", "round")
    DUI:Set("UnitFrames", "player.levelRingWidth", "thin")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.eq(st.levelBadge.ring.__texture, ns.UF.RingFiles("thin", false, nil), "round, thin: the portrait's round band")
    local pw = st.icons.level:GetWidth()
    DUI:Set("UnitFrames", "player.portraitScale", 1.5)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(st.icons.level:GetWidth() > pw + 0.5, "the level follows the portrait's size, as it always did")
    DUI:Set("UnitFrames", "player.portraitScale", 1)
    DUI:Set("UnitFrames", "player.levelCircle", false)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(st.levelBadge:IsShown(), "no ring in number only")
    T.truthy(st.levelText:IsShown(), "the digits stay")
    DUI:Set("UnitFrames", "player.levelColor", "custom")
    DUI:Set("UnitFrames", "player.levelCustom", { 0.2, 0.4, 0.6 })
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.rgb(st.levelText.__textColor, { 0.2, 0.4, 0.6 }, "a picked color")
    DUI:Set("UnitFrames", "player.levelColor", "white")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.rgb(st.levelText.__textColor, ns.UF.LEVEL_SELF_COLOR, "plain white")
    DUI:Set("UnitFrames", "player.levelCircle", true)
    DUI:Set("UnitFrames", "player.levelRing", "custom")
    DUI:Set("UnitFrames", "player.levelRingCustom", { 0.9, 0.1, 0.1 })
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.rgb(st.levelBadge.ring.__vertex, { 0.9, 0.1, 0.1 }, "a picked ring color")
    T.truthy(ns.UF.MEDIA.player.fonts.level, "a font slot of its own")
    T.eq(DUI.Media.SLOTS[ns.UF.MEDIA.player.fonts.level].parent, ns.UF.MEDIA.player.fonts.name, "following the name's font")
    stub.AlphaRule = nil
end)

T.test("shell join: pieces in the shell's own border layers, painted with it", function()
    local DUI, ns = login()
    local Style = DUI.Style
    local f = ns.frames.player
    local s = Style.GetShell(f)
    local j = Style.ShellJoin(f)
    T.truthy(j, "a unit frame's shell takes a join")
    T.eq(Style.ShellJoin(f), j, "made once")
    T.eq(j.outline:GetParent(), s); T.eq(j.band:GetParent(), s); T.eq(j.shadow:GetParent(), s)
    local layer, sub = j.outline:GetDrawLayer(); T.eq(layer, "BORDER"); T.eq(sub, 0)
    layer, sub = j.band:GetDrawLayer(); T.eq(layer, "BORDER"); T.eq(sub, 3, "above the shell's band and lit line, so they never cross it")
    layer, sub = j.shadow:GetDrawLayer(); T.eq(layer, "BACKGROUND"); T.eq(sub, -8)
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.falsy(j.outline:IsShown() or j.band:IsShown() or j.shadow:IsShown(), "hidden until its owner lays it out")
    Style.PaintShellColors(s)
    local r, g, b, a = j.outline:GetVertexColor()
    T.near(r, Style.BORDER[1], 1e-6); T.near(a, DUI:Get("general", "borderAlpha"), 1e-6)
end)

T.test("shell join: its own band color for aggro, and back", function()
    local DUI, ns = login()
    local Style = DUI.Style
    local f = ns.frames.player
    local s, j = Style.GetShell(f), Style.ShellJoin(f)
    Style.SetJoinBand(j, s, { 1, 0, 0 })
    local r, g, b = j.band:GetVertexColor()
    T.near(r, 1, 1e-6); T.near(g, 0, 1e-6)
    T.falsy(s.opts.bandColor, "the bar's own border keeps its color")
    Style.SetJoinBand(j, s, nil)
    T.falsy(j.color)
    Style.JoinBandFromBoolean(j, s, true, { 1, 0, 0 })
    T.truthy(j.band.__vertexFromBoolean, "the client picks the color from a secret flag")
end)

T.test("shell join: a set that lives elsewhere is painted with a shell's colors", function()
    local DUI, ns = login()
    local Style = DUI.Style
    local f = ns.frames.player
    local own = { outline = f:CreateTexture(), band = f:CreateTexture(), shadow = f:CreateTexture(), side = "left" }
    Style.PaintJoin(own, Style.GetShell(f))
    local r, _, _, a = own.outline:GetVertexColor()
    T.near(r, Style.BORDER[1], 1e-6); T.near(a, DUI:Get("general", "borderAlpha"), 1e-6)
end)

T.test("shell join: follows a see-through border and a gradient border", function()
    local DUI, ns = login()
    local Style = DUI.Style
    local f = ns.frames.target
    local j = Style.ShellJoin(f)
    j.side = "right"
    DUI:Set("general", "borderAlpha", 0.5)
    stub.RunTimers()
    Style.PaintShellColors(Style.GetShell(f))
    local _, _, _, a = j.outline:GetVertexColor()
    T.near(a, 0.5, 1e-6)
    DUI:Set("general", "gradientBorder", true)
    stub.RunTimers()
    Style.PaintShellColors(Style.GetShell(f))
    local _, hi = Style.AccentPair()
    if hi then
        local r = j.band:GetVertexColor()
        T.near(r, hi[1], 1e-6, "the right end takes the sweep's right color")
    end
end)

T.test("socket: crop and join math", function()
    local _, ns = login()
    local S = ns.Socket
    -- A circle of 10 at (0, 20), a box from x 4..100, y 4..36.
    local x0, x1, y0, y1, u0, u1, v0, v1 = S.Crop(0, 20, 10, 4, 100, 4, 36)
    T.near(x0, 4, 1e-9); T.near(x1, 10, 1e-9); T.near(y0, 10, 1e-9); T.near(y1, 30, 1e-9)
    T.near(u0, 0.7, 1e-9); T.near(u1, 1, 1e-9); T.near(v0, 0, 1e-9); T.near(v1, 1, 1e-9)
    T.falsy(S.Crop(-50, 20, 10, 4, 100, 4, 36), "no overlap")
    T.near(S.JoinX(10, 6, 3, false), 5, 1e-9)       -- sqrt(100 - 36) - 3
    T.near(S.JoinX(10, 6, 3, true), 7, 1e-9)
    T.falsy(S.JoinX(5, 6, 3, false), "a ring shorter than the bar has no join")
end)

T.test("socket: by default the ring's outer band is part of the frame's border", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Style, Pixel = ns.UF, DUI.Style, DUI.Pixel
    local f = ns.frames.player
    local p = f.portrait
    UF.UpdateAll(f, true)
    local one, T_ = Pixel.Px(f, 1), Pixel.Px(f, Style.BorderPx(f))
    local j = Style.GetShell(f).join
    T.truthy(f.socketOn)
    T.truthy(j.outline:IsShown() and j.band:IsShown() and j.shadow:IsShown())
    T.eq(j.outline.__texture, DUI.MEDIA .. "socket-disc.png")
    T.near(j.outline:GetWidth(), p:GetWidth(), 1e-6, "as big as the portrait")
    T.near(j.band:GetWidth(), p:GetWidth() - 2 * one, 1e-6, "one pixel of outline round the band")
    T.falsy(p.shadow:IsShown(), "one shadow, under the join")
    -- The mock-up's measurements, built out from the classic ring's radius.
    local S = ns.Socket
    local Rb = DaylightUI.Pixel.Snap(f, f:GetHeight() * UF.PORTRAIT_SIZE * S.SIZE / 2)
    local outside = (S.PICTURE + S.HAIR) * Rb / S.RING_WIDTHS.normal
    -- Classic's size, 0.755 of its radius, less what keeps the black gap
    -- inside the line whole pixels wide.
    local picture = math.min(S.PICTURE * Rb, (S.PICTURE + S.HAIR) * Rb - Pixel.Px(f, S.GAP_PX))
    T.near(p.mask:GetWidth() / 2, picture, 1e-6, "the picture")
    T.near(p.ring:GetWidth() * S.RING_OUTER / 2, outside, 1e-6, "the line's outside")
    T.near(outside - (S.PICTURE + S.HAIR) * Rb, 0.09 * Rb, 0.002 * Rb, "the line is 0.09 of the radius thick")
    T.near(p:GetWidth() / 2, outside + T_, 1e-6, "then the frame's whole border")
    T.near(p.disc:GetWidth() / 2, outside + one, 1e-6, "one pixel of black between the line and the band")
    T.truthy(p.ring:GetTexture():find("socket-ring-normal", 1, true), "the socket's own thin line")
    T.truthy(f.socket.gap:IsShown(), "the bar is cut back")
    T.truthy(f.socket.gap:GetWidth() <= f:GetWidth() - 2 * T_ + 1e-6, "only inside the border")
    T.truthy(f.socket.gap:GetHeight() <= f:GetHeight() - 2 * T_ + 1e-6)
    T.truthy(p.vignette:IsShown())
    T.truthy(f.__hitRect[1] < 0, "still clickable")
end)

T.test("socket: Classic is the ring as it was", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    local p = f.portrait
    UF.UpdateAll(f, true)
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local j = DUI.Style.GetShell(f).join
    T.falsy(f.socketOn)
    T.falsy(j.outline:IsShown() or j.band:IsShown() or j.shadow:IsShown())
    T.falsy(f.socket.gap:IsShown()); T.falsy(p.vignette:IsShown())
    T.truthy(p.shadow:IsShown())
    local R = DaylightUI.Pixel.Snap(f, f:GetHeight() * UF.PORTRAIT_SIZE / 2)
    T.near(p:GetWidth(), 2 * R, 1e-6, "the classic ring's own size")
    T.near(p.ring:GetWidth(), 2 * R / UF.RING_OUTER, 1e-6)
    T.eq(p.ring:GetTexture(), (UF.RingFiles("normal", true)))
    T.near(f.ringReach, R + R * UF.PORTRAIT_OUT, 1e-6)
end)

T.test("socket: a taller frame grows the portrait, the band stays the border's thickness", function()
    local DUI, ns = login()
    local UF, Pixel = ns.UF, DUI.Pixel
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local before = f.portrait:GetWidth()
    DUI:Set("UnitFrames", "player.height", 70)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local j, one = DUI.Style.GetShell(f).join, Pixel.Px(f, 1)
    T.truthy(f.portrait:GetWidth() > before)
    T.near(j.outline:GetWidth(), f.portrait:GetWidth(), 1e-6)
    T.near(j.outline:GetWidth() - j.band:GetWidth(), 2 * one, 1e-6)
    T.truthy(f.socket.gap:GetHeight() <= f:GetHeight() + 1e-6)
end)

T.test("socket: square and angled use their own shape for every piece", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    stub.units.target = { name = "Wolf", health = 5, maxHealth = 10 }
    for _, shape in ipairs({ "square", "angled" }) do
        DUI:Set("UnitFrames", "target.portraitShape", shape)
        stub.RunTimers()
        UF.UpdateAll(f, true)
        local art = UF.ShapeArt(shape, true)
        local j = DUI.Style.GetShell(f).join
        T.eq(j.outline.__texture, DUI.MEDIA .. "portrait-" .. art .. "-hole.png", shape)
        T.eq(j.band.__texture, DUI.MEDIA .. "portrait-" .. art .. "-hole.png")
        T.eq(j.shadow.__texture, DUI.MEDIA .. "portrait-" .. art .. "-shadow.png")
        T.eq(f.socket.gap.__texture, DUI.MEDIA .. "portrait-" .. art .. "-hole.png")
        T.eq(j.side, "right", "the target's portrait is at its right end")
    end
end)

T.test("socket: a thin border has no band; no portrait, no socket", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    DUI:Set("general", "borderPx", 2)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local j = DUI.Style.GetShell(f).join
    T.truthy(j.outline:IsShown()); T.falsy(j.band:IsShown(), "a plain border is all outline")
    DUI:Set("UnitFrames", "player.portrait", "none")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.falsy(f.socketOn); T.falsy(j.outline:IsShown()); T.falsy(f.socket.gap:IsShown())
end)

T.test("socket: a portrait on its own is a whole ring, and leaves its frame whole", function()
    local DUI, ns = login()
    local UF, Style, Pixel = ns.UF, DUI.Style, DUI.Pixel
    local f = ns.frames.player
    local p = f.portrait
    UF.UpdateAll(f, true)
    local s = Style.GetShell(f)
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    -- The portrait: the same band, closed, on the portrait itself.
    T.truthy(f.socketOn); T.truthy(f.portraitFree)
    local own = p.own
    T.eq(ns.Socket.Join(f), own)
    T.eq(own.outline:GetParent(), p); T.eq(own.band:GetParent(), p)
    T.truthy(own.outline:IsShown() and own.band:IsShown() and own.shadow:IsShown())
    local one = Pixel.Px(f.portraitHolder, 1)
    T.near(own.outline:GetWidth(), p:GetWidth(), 1e-6)
    T.near(own.band:GetWidth(), p:GetWidth() - 2 * one, 1e-6)
    T.truthy(p.vignette:IsShown())
    T.falsy(p.shadow:IsShown(), "one shadow, its own")
    T.truthy(p.top:GetFrameLevel() > p:GetFrameLevel(), "the inner ring stays over its own band in the holder")
    T.truthy(p.model:GetFrameLevel() > p:GetFrameLevel())
    local r = own.outline:GetVertexColor()
    T.near(r, Style.BORDER[1], 1e-6, "in its frame's border color")
    -- The frame: nothing left behind.
    T.falsy(s.join.outline:IsShown() or s.join.band:IsShown() or s.join.shadow:IsShown(), "no band left on the frame")
    T.falsy(f.socket.gap:IsShown(), "no cut-back")
    T.falsy(f.socket.cast:IsShown(), "no cast shadow")
    T.falsy(s.opts.coveredEnd, "its rounded corners are back")
    T.eq(f.ringInset, 0); T.eq(f.ringReach, 0)
    T.falsy(f.socketJoinX)
    local _, rel = f.status.icons.level:GetPoint(1)
    T.eq(rel, p, "the level badge rides at the ring's foot")
    -- And back on the frame, with no reload.
    DUI:Set("UnitFrames", "player.portraitAt", "frame")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.falsy(own.outline:IsShown() or own.band:IsShown() or own.shadow:IsShown(), "its own ring is put away")
    T.truthy(s.join.outline:IsShown() and f.socket.gap:IsShown(), "the socket is back")
    T.eq(ns.Socket.Join(f), s.join)
end)

T.test("socket: a portrait on its own in Classic is the old ring", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.falsy(f.socketOn); T.truthy(f.portrait.shadow:IsShown())
    T.falsy(f.portrait.own and f.portrait.own.outline:IsShown())
end)

T.test("socket: a 3D model stays inside the inner ring", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    DUI:Set("UnitFrames", "player.portrait", "3d")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local p = f.portrait
    local inner = p.ring:GetWidth() * UF.RING_OUTER / 2
    T.truthy(p.model:IsShown())
    T.truthy(p.model:GetWidth() * math.sqrt(2) / 2 <= inner + 1e-6, "its corners end under the ring, not over the band")
    local _, _, opening = UF.RingFiles("slim")
    T.truthy(p.rim:GetWidth() / 2 >= inner * (opening - 0.01) - 1e-6, "the bezel reaches the thin ring's opening")
end)

-- Nothing hanging under the player frame, so the socket's level tag has its edge.
local function nothingUnder(DUI)
    DUI:Set("UnitFrames", "playerCastbar.at", "above")
    DUI:Set("UnitFrames", "swing.enabled", false)
    stub.RunTimers()
end

T.test("socket: the level badge sits where the ring meets the bar's bottom edge", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", level = 60, health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    nothingUnder(DUI)
    UF.UpdateAll(f, true)
    local pt, rel, rp, x, y = f.status.icons.level:GetPoint(1)
    T.eq(pt, "CENTER"); T.eq(rel, f); T.eq(rp, "BOTTOMLEFT")
    T.near(x, f.socketJoinX, 1e-6); T.near(y, 0, 1e-6)
    T.truthy(x > 0, "on the bar, past its end")
    local badge = f.status.icons.level
    local R = f.portrait:GetWidth() / 2
    T.eq(badge.__texture, ns.UF.LEVEL_TAG_FILE, "a slanted tag")
    T.near(badge:GetWidth(), 0.7 * R, 1e-6); T.near(badge:GetHeight(), 0.4 * R, 1e-6)
    local Rb = f.portrait.mask:GetWidth() / 2 / ns.Socket.PICTURE
    local off = DUI.Pixel.Snap(f, Rb * ns.UF.PORTRAIT_OUT)
    T.near(x, 0.7 * R - off, 1e-6, "0.7 of the radius past the ring's middle (on a whole pixel)")
    T.rgb(badge.__vertex, { 1, 1, 1 }, "its own colors, untinted")
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    pt, rel = f.status.icons.level:GetPoint(1)
    T.eq(rel, f.portrait, "Classic keeps it at the ring's foot")
    T.eq(f.status.icons.level.__texture, DaylightUI.MEDIA .. "status-level.png", "and round")
end)

T.test("socket: the smallest portrait still meets the bar's edges, the tag on its join", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    nothingUnder(DUI)
    DUI:Set("UnitFrames", "player.portraitScale", 0.6)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.truthy(f.socketOn); T.truthy(f.socketJoinX)
    local _, rel = f.status.icons.level:GetPoint(1)
    T.eq(rel, f)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: the level tag stays on the join under a cast bar until moved by choice", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", level = 60, health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    local function spot()
        stub.RunTimers()
        UF.UpdateAll(f, true)
        local _, rel = f.status.icons.level:GetPoint(1)
        return rel
    end
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    T.eq(spot(), f, "a cast bar under the frame: still the tag on the join")
    T.eq(f.status.icons.level.__texture, UF.LEVEL_TAG_FILE, "the slanted tag, not the round badge")
    DUI:Set("UnitFrames", "player.levelPos", "foot")
    T.eq(spot(), f.portrait, "picked under the portrait")
    T.truthy(f.status.icons.level.__texture ~= UF.LEVEL_TAG_FILE, "round there")
    local t = ns.frames.target
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27 }
    DUI:Set("UnitFrames", "targetCastbar.at", "slide")
    stub.RunTimers()
    UF.UpdateAll(t, true)
    local _, trel = t.status.icons.level:GetPoint(1)
    T.eq(trel, t, "the target's sliding cast bar leaves the tag too")
end)

T.test("socket: aggro reddens the whole ring, outer band too, and leaves the bar's border", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    wolf(3)
    UF.UpdateAll(f, true)
    UF.UpdateThreat(f)
    local s = DUI.Style.GetShell(f)
    local red = UF.THREAT_COLORS.aggro
    T.truthy(s.join.color, "the outer band goes red at once")
    T.near(s.join.color[1], red[1], 1e-6)
    T.truthy(f.socket.gapBand:IsShown(), "the band over the bar shows")
    T.rgb(f.socket.gapBand.__vertex, red, "and goes red with the rest of the ring")
    T.falsy(s.opts.bandColor, "the bar's border stays calm")
    wolf(nil)
    UF.UpdateThreat(f)
    T.falsy(s.join.color, "and comes back")
end)

T.test("socket: a secret tanking answer goes to the client for the band too", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    wolf(nil)
    UF.UpdateAll(f, true)
    UF.ApplyThreat(f, nil, stub.Secret(true))
    local j = DUI.Style.GetShell(f).join
    T.truthy(j.band.__vertexFromBoolean); T.truthy(j.flag ~= nil)
    UF.ApplyThreat(f, nil, nil)
    T.isnil(j.flag)
end)

T.test("socket: a portrait on its own goes red on its own ring, never on the frame it left", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    wolf(3)
    UF.UpdateAll(f, true)
    UF.UpdateThreat(f)
    local s = DUI.Style.GetShell(f)
    T.truthy(f.portrait.own.color, "its own band is red")
    T.falsy(s.join and s.join.color, "nothing on the frame")
    T.falsy(s.opts.bandColor)
end)

T.test("socket: each frame's Portrait card has the look, for a portrait on its own too", function()
    local DUI, ns = login()
    for _, id in ipairs({ "player", "target", "focus", "party" }) do
        T.eq(DUI:Get("UnitFrames", id .. ".portraitLook"), "socket", id)
    end
    DUI.OptionsPanel.Show("UnitFrames.player")
    local item
    for _, card in ipairs(DUI.OptionsPanel.PageFrame().cards) do
        for _, row in ipairs(card.rows) do
            if row.item.label == "Portrait look" then item = row.item end
        end
    end
    T.truthy(item, "a row on the Player page")
    local get = function(key) return DUI:Get("UnitFrames", key) end
    T.falsy(item.disabled(get))
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    T.falsy(item.disabled(get), "a portrait on its own picks its look too")
    DUI:Set("UnitFrames", "player.portrait", "none")
    T.truthy(item.disabled(get))
end)

T.test("upgrade step 23: a profile from before keeps the classic ring; a new one starts set into the frame", function()
    local _, ns = login()
    local p = { modules = { UnitFrames = { groupFrames = 20, target = { portraitLook = "socket" } } } }
    ns.UpgradeGroupFrames(p)
    local uf = p.modules.UnitFrames
    for _, id in ipairs({ "player", "target", "focus", "party", "arena" }) do
        T.eq(uf[id].portraitLook, "classic", id)
    end
    -- A player from several releases back runs every older step first, then this.
    p = { modules = { UnitFrames = { groupFrames = 12 } } }
    ns.UpgradeGroupFrames(p)
    T.eq(p.modules.UnitFrames.player.portraitLook, "classic")
    p = {}
    ns.UpgradeGroupFrames(p)
    T.isnil(p.modules.UnitFrames.player, "a new profile reads the default")
    local DUI = login()
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "socket")
end)

-- A player updating from before Socket portraits: their profile has run the
-- unit frames' upgrade steps up to 20.
local function returning(player)
    local DUI, ns = stub.Load({ module = true, before = function()
        DaylightUIDB = { version = "1.9.6", notesSeen = "1.9.6", installerSeen = true,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                                         modules = { UnitFrames = { groupFrames = 20, player = player } } } } }
    end })
    stub.Dismiss()
    return DUI, ns
end

T.test("new portrait mode: a returning player is asked once, sees both looks, and keeps what they pick", function()
    local DUI, ns = returning()
    local S = ns.Socket
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic", "the upgrade kept the classic ring")
    T.truthy(S.ShouldAsk())
    S.Ask()
    local asking = DUI.Widgets.Asking()
    T.eq(asking.key, S.ASK_KEY)
    T.eq(asking.title, "New portrait mode")
    T.truthy(DaylightUIAsk.preview:IsShown(), "the box shows the two looks")
    local box = S.askBox
    T.truthy(box.frames.socket.socketOn, "one sample is set into its frame")
    T.falsy(box.frames.classic.socketOn, "the other is the classic ring")
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic", "showing it changes nothing")
    stub.Answer(true)
    for _, id in ipairs({ "player", "target", "focus", "party" }) do
        T.eq(DUI:Get("UnitFrames", id .. ".portraitLook"), "socket", id)
    end
    T.truthy(DUI.DB.Root().portraitLookAsked)
    T.falsy(S.ShouldAsk(), "never again on this account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("new portrait mode: Keep Classic changes nothing; a new player is never asked; not in a fight", function()
    local DUI, ns = returning()
    ns.Socket.Ask()
    stub.Answer(false)
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic")
    T.falsy(ns.Socket.ShouldAsk())
    local _, fresh = login()
    T.falsy(fresh.Socket.ShouldAsk(), "a new profile starts set into the frame")
    DUI, ns = returning()
    stub.EnterCombat()
    ns.Socket.Ask()
    T.isnil(stub.Asked(), "nothing opens in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(stub.Asked(), ns.Socket.ASK_KEY, "it comes once the fight ends")
end)

T.test("socket: aggro stays on the ring when it detaches or re-attaches, and through a repaint", function()
    local DUI, ns = login()
    local UF, Style = ns.UF, DUI.Style
    local f = ns.frames.target
    wolf(3)
    UF.UpdateAll(f, true)
    UF.UpdateThreat(f)
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    T.truthy(f.portrait.own.color, "the ring on its own is still red")
    DUI:Set("UnitFrames", "target.portraitAt", "frame")
    stub.RunTimers()
    local s = Style.GetShell(f)
    T.truthy(s.join.color, "and red again back on the frame")
    UF.ApplyThreat(f, nil, stub.Secret(true))
    local picks = 0
    local pick = s.join.band.SetVertexColorFromBoolean
    s.join.band.SetVertexColorFromBoolean = function(...) picks = picks + 1; return pick(...) end
    Style.PaintShellColors(s)
    T.eq(picks, 1, "a repaint hands the secret flag to the client again")
end)

T.test("a light made on the portrait after it was first placed keeps its place over it", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local late = CreateFrame("Frame", nil, f.portrait)
    late:SetFrameLevel(f.portrait:GetFrameLevel() + 4)
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    T.eq(late:GetFrameLevel(), f.portrait:GetFrameLevel() + 4)
end)

T.test("new portrait mode: the two samples show a portrait even with the player's off", function()
    local _, ns = returning({ portrait = "none" })
    ns.Socket.Ask()
    T.eq(stub.Asked(), ns.Socket.ASK_KEY, "the target's classic ring still asks")
    T.truthy(ns.Socket.askBox.frames.socket.portrait:IsShown())
    T.truthy(ns.Socket.askBox.frames.classic.portrait:IsShown())
end)

T.test("socket: the border curves on into the bar the same at the top and the bottom", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local j = DUI.Style.GetShell(f).join
    for i = 1, 2 do
        T.truthy(j.bands[i]:IsShown(), "a fillet at the top and the bottom edge, one piece with its own edge")
        T.falsy(j.outlines[i]:IsShown())
        T.eq(j.bands[i].__texture, DUI.MEDIA .. "socket-fillet.png")
    end
    local s = DUI.Style.GetShell(f)
    T.falsy(s.lit:IsShown(), "no lit line on top that the bottom doesn't have")
    local _, _, _, _, top = j.bands[1]:GetPoint(1)
    local _, _, _, _, bottom = j.bands[2]:GetPoint(2)
    T.near(top, f:GetHeight() - bottom, 1e-6, "the same at the top and the bottom")
    T.truthy(f.socket.gapBand:IsShown(), "inside the bar the ring keeps its band")
    T.eq(f.socket.gapBand:GetVertexColor(), (j.band:GetVertexColor()), "in the band's color")
    DUI:Set("UnitFrames", "player.portraitShape", "square")
    stub.RunTimers()
    T.falsy(j.bands[1]:IsShown() or j.bands[2]:IsShown(), "square: a clean right angle, no fillet")
    T.truthy(f.socket.gapBand:IsShown(), "and its band all the way round")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    T.falsy(j.outlines[1]:IsShown() or j.bands[1]:IsShown(), "on its own, nothing left on the frame")
    T.truthy(DUI.Style.GetShell(f).lit:IsShown(), "and the frame's lit line is back")
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: a fillet's box follows the ring and the bar's edge", function()
    local _, ns = login()
    local S = ns.Socket
    local x0, x1, y0, y1 = S.FilletBox(1, 0.75)
    T.near(x0, 0.3735, 1e-3); T.near(x1, 1.0614, 1e-3); T.near(y0, 0.75, 1e-9); T.near(y1, 0.9276, 1e-3)
    T.falsy(S.FilletBox(0.7, 0.75), "no fillet without a join")
end)

T.test("socket: with a border as thin as the mock-up's the measurements are its own", function()
    local DUI, ns = login()
    DUI:Set("general", "borderPx", 5)
    stub.RunTimers()
    local f = ns.frames.player
    ns.UF.UpdateAll(f, true)
    local p, S = f.portrait, ns.Socket
    local Rb = DUI.Pixel.Snap(f, f:GetHeight() * ns.UF.PORTRAIT_SIZE * S.SIZE / 2)
    local one = DUI.Pixel.Px(f, 1)
    T.near(p.mask:GetWidth() / 2, math.min(0.755 * Rb, 0.785 * Rb - DUI.Pixel.Px(f, S.GAP_PX)), 1e-6, "the picture")
    T.near(p.ring:GetWidth() * S.RING_OUTER / 2, 0.875 * Rb, 0.002 * Rb, "the line's outside")
    local T_ = DUI.Pixel.Px(f, DUI.Style.BorderPx(f))
    T.near(p:GetWidth() / 2, 0.875 * Rb + T_, 0.002 * Rb, "the line, then the frame's whole border")
end)

T.test("new portrait mode: the two samples are the standard frame, not the player's own setup", function()
    local DUI, ns = returning({ portrait = "3d", portraitRing = "light", height = 60, nameOnBar = true })
    local box = ns.Sample.Looks(UIParent)
    box.Refresh(340)
    for _, key in ipairs({ "socket", "classic" }) do
        local f = box.frames[key]
        T.eq(f.portraitMode, ns.DEFAULTS.player.portrait, key .. ": the default picture")
        T.near(f:GetHeight(), ns.DEFAULTS.player.height, 1, key .. ": the default height, not the player's 60")
    end
    T.eq(DUI:Get("UnitFrames", "player.height"), 60, "the player's own settings untouched")
    T.falsy(box.frames.socket.status.icons.pvp:IsShown(), "no PvP badge on the looks")
    for _, key in ipairs({ "socket", "classic" }) do
        local f = box.frames[key]
        T.falsy((f.heals and f.heals:IsShown()) or (f.absorbs and f.absorbs:IsShown())
            or (f.overshield and f.overshield:IsShown()), key .. ": no heal or shield bars at the health's end")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: no bar of the frame draws over the ring, and it holds still while the portrait pops in", function()
    local DUI, ns = login()
    local f = ns.frames.target
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 3 }
    ns.UF.UpdateAll(f, true)
    local p = f.portrait
    for _, bar in ipairs({ f.health, f.power }) do
        if bar then T.truthy(bar:GetFrameLevel() < f.socket:GetFrameLevel(), "the bars sit under the ring's part over the bar") end
    end
    T.truthy(f.socket:GetFrameLevel() < p:GetFrameLevel(), "and the portrait, with its glow, over it")
    local _, _, _, x = f.socket.gap:GetPoint(1)
    ns.UF.PlacePortrait(f, 0.5)
    local _, _, _, x2 = f.socket.gap:GetPoint(1)
    T.eq(f.socket.gap:GetParent(), f.socket, "not on the portrait, which pops")
    T.near(x2, x, 1e-9, "unmoved mid-pop")
    ns.UF.PlacePortrait(f, 1)
end)

T.test("socket: square, no lit line on the bar to end at the square's side", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "player.portraitShape", "square")
    stub.RunTimers()
    local f = ns.frames.player
    T.falsy(DUI.Style.GetShell(f).lit:IsShown())
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    T.truthy(DUI.Style.GetShell(f).lit:IsShown(), "Classic keeps the frame's lit line")
end)

T.test("target of target, focus target and pet: a portrait when picked, off by default", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "HUNTER", health = 5, maxHealth = 10 }
        stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, health = 5, maxHealth = 10 }
        stub.units.targettarget = { name = "Stabby", isPlayer = true, class = "HUNTER", health = 5, maxHealth = 10 }
        stub.units.pet = { name = "Cat", isPlayer = false, reaction = 5, health = 5, maxHealth = 10 }
    end)
    for _, unit in ipairs({ "targettarget", "focustarget", "pettarget", "pet" }) do
        local f = ns.frames[unit]
        T.truthy(f.portrait, unit .. " has the pieces")
        T.eq(DUI:Get("UnitFrames", unit .. ".portrait"), "none", unit .. " off by default")
        T.falsy(DUI:Get("UnitFrames", unit .. ".showLevel"), "no level badge out of the blue")
    end
    local tot, pet = ns.frames.targettarget, ns.frames.pet
    ns.UF.UpdateAll(tot, true); ns.UF.UpdateAll(pet, true)
    T.falsy(tot.portrait:IsShown()); T.falsy(pet.portrait:IsShown())
    DUI:Set("UnitFrames", "targettarget.portrait", "class")
    DUI:Set("UnitFrames", "pet.portrait", "2d")
    stub.RunTimers()
    ns.UF.UpdateAll(tot, true); ns.UF.UpdateAll(pet, true)
    T.truthy(tot.portrait:IsShown(), "the class icon ring on the target of target")
    T.eq(tot.portrait.icon.__texture, DUI.MEDIA .. "class\\hunter.tga")
    T.truthy(pet.portrait:IsShown(), "the pet's face")
    T.truthy(tot.__hitRect[1] < 0 or tot.__hitRect[2] < 0, "the ring is clickable")
end)

-- Mid-fight the target and target of target showed the focus's face (a tank)
-- or the player's own. The client redraws its portrait images and says so
-- with PORTRAITS_UPDATED; a face not drawn again keeps what it left behind.
T.test("in a fight, every frame draws its own face again when the client redraws portraits", function()
    local TANK, HEAL, OGRE = "Player-1-TANK", "Player-1-HEAL", "Creature-0-OGRE"
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
        stub.units.focus = { name = "Tanky", guid = TANK, isPlayer = true, class = "WARRIOR", reaction = 5, health = 5, maxHealth = 10 }
        stub.units.target = { name = "Ogre", guid = OGRE, isPlayer = false, reaction = 2, health = 5, maxHealth = 10 }
        stub.units.targettarget = { name = "Healy", guid = HEAL, isPlayer = true, class = "PRIEST", reaction = 5, health = 5, maxHealth = 10 }
    end)
    -- The target keeps its default (an NPC's face, with NPC portraits off); the others show faces too.
    DUI:Set("UnitFrames", "portraits.npc", false)
    DUI:Set("UnitFrames", "focus.portrait", "2d")
    DUI:Set("UnitFrames", "targettarget.portrait", "2d")
    stub.RunTimers()
    local target, tot, focus = ns.frames.target, ns.frames.targettarget, ns.frames.focus
    stub.EnterCombat()
    -- Out of order, as a fight sends them.
    stub.FireEvent("UNIT_TARGET", "target")
    stub.FireEvent("PLAYER_FOCUS_CHANGED")
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "focus")
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "player")
    for _, f in ipairs({ target, tot, focus }) do T.truthy(f:IsShown() and f.portrait:IsShown(), f.unitToken .. " shows a portrait") end
    local function own(why)
        T.eq(target.portrait.icon.__portraitWho, OGRE, "the target's face " .. why)
        T.eq(tot.portrait.icon.__portraitWho, HEAL, "the target of target's face " .. why)
        T.eq(focus.portrait.icon.__portraitWho, TANK, "the focus's face " .. why)
    end
    own("after the swaps")
    for _, who in ipairs({ TANK, stub.PLAYER_GUID }) do
        stub.PortraitsReused(who)
        stub.FireEvent("PORTRAITS_UPDATED")
        own("once the client redrew portraits")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- At a UI scale like 0.71 on a 1080-line screen, the ring's middle sat half a
-- pixel off and its picture an odd number of pixels wide at some Portrait
-- sizes (100, 105, 110 %), so one side drew a pixel wider than the other.
T.test("the ring's middle and picture land on whole pixels at any portrait size and UI scale", function()
    local DUI, ns = login(function()
        stub.physW, stub.physH = 2560, 1080
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Pixel = ns.UF, DUI.Pixel
    Pixel.Refresh()
    UIParent:SetScale(0.71)
    local f = ns.frames.player
    local p = f.portrait
    local function whole(v, what)
        local px = v / Pixel.Unit(f)
        T.near(px, math.floor(px + 0.5), 1e-3, what .. " is " .. px .. " px")
    end
    for _, look in ipairs({ "classic", "socket" }) do
        DUI:Set("UnitFrames", "player.portraitLook", look)
        for _, scale in ipairs({ 0.95, 1, 1.05, 1.1, 1.15, 1.2 }) do
            DUI:Set("UnitFrames", "player.portraitScale", scale)
            stub.RunTimers()
            UF.UpdateAll(f, true)
            local _, _, _, x, y = p:GetPoint(1)
            local label = look .. " at " .. scale
            whole(x, label .. ": the middle across")
            whole(y, label .. ": the middle up")
            -- Centered on a whole pixel, the ring's picture draws the same on both sides.
            local rp, rrel, rrp, rx, ry = p.ring:GetPoint(1)
            T.eq(rp, "CENTER"); T.eq(rrel, p); T.eq(rrp, "CENTER"); T.eq(rx, 0); T.eq(ry, 0)
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game on elites, rares and bosses: a thin sliver of the dragon showed
-- between the portrait ring and its glow on one side. The dragon's opening
-- must sit exactly on the ring's outer edge, on the same whole pixels, at any
-- Portrait size and UI scale. Rounding the dragon's own size moves its opening
-- off the ring by a fraction of a pixel.
T.test("the dragon's opening lands on the ring's own whole pixels at any size and UI scale", function()
    local DUI, ns = login(function()
        stub.physW, stub.physH = 2560, 1080
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Pixel = ns.UF, DUI.Pixel
    local f = ns.frames.player
    local p = f.portrait
    DUI:Set("UnitFrames", "player.portraitDragon", true)
    for _, ui in ipairs({ 0.64, 0.71, 0.8, 0.9, 1 }) do
        UIParent:SetScale(ui)
        Pixel.Refresh()
        for _, look in ipairs({ "classic", "socket" }) do
            DUI:Set("UnitFrames", "player.portraitLook", look)
            for _, scale in ipairs({ 0.8, 0.9, 0.95, 1, 1.05, 1.1, 1.15, 1.2, 1.3 }) do
                DUI:Set("UnitFrames", "player.portraitScale", scale)
                stub.RunTimers()
                UF.UpdateAll(f, true)
                local label = look .. " at " .. scale .. ", UI scale " .. ui
                T.truthy(p.elite:IsShown(), label .. ": the dragon shows")
                -- Both pictures are centered on the portrait's middle.
                local ep, erel, erp, ex, ey = p.elite:GetPoint(1)
                T.eq(ep, "CENTER"); T.eq(erel, p); T.eq(erp, "CENTER"); T.eq(ex, 0); T.eq(ey, 0)
                local u = Pixel.Unit(f)
                local ring = p.ring:GetWidth() * UF.RING_OUTER / 2 / u
                local opening = p.elite:GetWidth() * UF.DRAGON_RING * UF.RING_OUTER / 2 / u
                T.near(opening, ring, 1e-3, label .. ": the dragon's opening is " .. opening
                    .. " px from the middle, the ring's edge " .. ring .. " px")
                if look == "classic" then
                    T.near(ring, math.floor(ring + 0.5), 1e-3, label .. ": the ring's edge on a whole pixel")
                end
            end
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game on elites and rares with the 2.0 look, at every Portrait size:
-- a thin light line between the ring and the dragon's dark outline. The 2.0
-- line ends right at the dragon's opening with no dark edge of its own, so
-- the dragon's metal just past the opening sat beside it, and the client's
-- texture filtering drew it as a line of its own. The classic band has a
-- dark outline out to a little further, which hid it there. So the dragon
-- must be dark outline from its opening to a pixel past the thinnest ring's
-- edge: whichever ring sits on top, only outline shows beside it.
T.test("the dragon is dark outline wherever it meets any portrait ring", function()
    local _, ns = login()
    local UF, Socket = ns.UF, ns.Socket
    local png = require("png")
    local function file(path) return "Media/" .. path:match("([^\\/]+)$") end
    -- How far out a picture's opaque part reaches, as a share of its half-size.
    local function reach(img, scale)
        local c, far = img.width / 2, 0
        for y = 0, img.height - 1 do
            for x = 0, img.width - 1 do
                local _, _, _, a = img:get(x, y)
                if a >= 128 then
                    local r = math.sqrt((x + 0.5 - c) ^ 2 + (y + 0.5 - c) ^ 2) / (c * scale)
                    if r > far then far = r end
                end
            end
        end
        return far
    end
    local edges, thinnest = {}, math.huge
    for _, width in ipairs({ "thin", "normal", "thick" }) do
        for _, line in ipairs({ true, false }) do
            local band = UF.RingFiles(width, line)
            edges[#edges + 1] = file(band)
        end
        edges[#edges + 1] = file((Socket.RingFiles(width)))
    end
    for _, path in ipairs(edges) do
        local e = reach(png.read(path), 1)
        T.truthy(e >= UF.RING_OUTER - 0.01, path .. " covers the dragon's opening (reaches " .. e .. ")")
        thinnest = math.min(thinnest, e)
    end
    -- The 2.0 line's outer edge is about 30 screen pixels from the middle at
    -- 100%, where it is 0.6 of the art's half-size: 0.02 more is a whole pixel.
    local dark = thinnest + 0.02
    local dragon = png.read(file(UF.DRAGON_FILE))
    local c = dragon.width / 2
    local bad, first = 0, nil
    for y = 0, dragon.height - 1 do
        for x = 0, dragon.width - 1 do
            local r, g, b, a = dragon:get(x, y)
            -- In the ring's terms: the ring fills DRAGON_RING of the dragon.
            local at = math.sqrt((x + 0.5 - c) ^ 2 + (y + 0.5 - c) ^ 2) / (c * UF.DRAGON_RING)
            if a >= 40 and at < dark and r + g + b >= 240 then
                bad = bad + 1
                first = first or string.format("(%d, %d) at %.3f: %d %d %d", x, y, at, r, g, b)
            end
        end
    end
    T.eq(bad, 0, "light dragon pixels inside " .. dark .. " of the ring's half-size, first " .. tostring(first))
end)

-- Seen in game: specks of bright color sat in the socket's black gap round
-- many class icons. The gap was a share of the ring's size, under one screen
-- pixel at normal sizes, so the picture's soft cut edge lay over it and the
-- bright parts of the art showed there. The gap must be whole pixels wide.
T.test("socket: the picture keeps two screen pixels of black from the ring's line", function()
    local DUI, ns = login(function()
        stub.physW, stub.physH = 2560, 1080
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Pixel, Socket = ns.UF, DUI.Pixel, ns.Socket
    Pixel.Refresh()
    local function gapPx(f, what)
        local p = f.portrait
        T.truthy(f.socketOn, what .. ": the socket look is on")
        local s = p.shapeArt and UF.SQUARE or 1
        local ratio = Socket.RING_WIDTHS[DUI:Get("UnitFrames", "player.portraitRingWidth")]
        local lineInside = p.ring:GetWidth() / 2 * UF.RING_OUTER * ratio * s
        local picture = p.mask:GetWidth() / 2
        local gap = (lineInside - picture) / Pixel.Unit(f)
        T.truthy(gap >= 2 - 1e-3, what .. ": the black gap is " .. gap .. " px")
        -- Seen in game after that: a ring of bright specks still sat on the
        -- picture's edge. The dark shading over the picture was cut by the
        -- same round mask, so the picture's soft edge pixels were shaded
        -- less than the pixels just inside them. The shading reaches past the
        -- picture's edge into the black, and never onto the line.
        local shade = p.vignetteMask:GetWidth() / 2
        T.near(p.vignette:GetWidth() / 2, shade, 1e-6, what .. ": the shading fills its mask")
        local past = (shade - picture) / Pixel.Unit(f)
        T.truthy(past >= 2 - 1e-3, what .. ": the shading reaches " .. past .. " px past the picture")
        T.truthy(shade <= lineInside + 1e-6, what .. ": the shading stays inside the line")
    end
    for _, ui in ipairs({ 0.71, 1 }) do
        UIParent:SetScale(ui)
        for _, shape in ipairs({ "round", "square" }) do
            for _, width in ipairs({ "thin", "normal", "thick" }) do
                for _, size in ipairs({ 0.6, 1, 1.5 }) do
                    DUI:Set("UnitFrames", "player.portraitShape", shape)
                    DUI:Set("UnitFrames", "player.portraitRingWidth", width)
                    DUI:Set("UnitFrames", "player.portraitScale", size)
                    stub.RunTimers()
                    local f = ns.frames.player
                    UF.UpdateAll(f, true)
                    gapPx(f, "player, " .. shape .. ", " .. width .. " at " .. size .. ", UI scale " .. ui)
                end
            end
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's ask: with the portrait on its own, a right click on it opened
-- nothing; only the health bar opened the unit's menu.
T.test("a portrait on its own targets and opens the unit's menu, and follows its holder", function()
    local DUI, ns = login()
    stub.RunTimers()
    local f = ns.frames.target
    T.isnil(f.portraitClick, "nothing made while the portrait sits on the frame")
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    local b, h = f.portraitClick, f.portraitHolder
    T.truthy(b, "a click button over the portrait")
    T.eq(b:GetParent(), f, "inside the secure frame, so it shows with the unit")
    T.truthy(b:IsProtected())
    T.eq(b:GetAttribute("useparent-unit"), true)
    T.eq(b:GetAttribute("*type1"), "target")
    T.eq(b:GetAttribute("*type2"), "togglemenu")
    local _, rel = b:GetPoint(1)
    T.truthy(rel ~= h, "never anchored to the holder")
    T.near(b:GetWidth() * b:GetEffectiveScale(), h:GetWidth() * h:GetEffectiveScale())
    -- Moved in unlock mode: the click goes along.
    DUI.DB.Positions()[ns.UF.PORTRAIT_FREE.target] = { 300, -50 }
    DUI.Movers.Apply(ns.UF.PORTRAIT_FREE.target)
    stub.RunTimers()
    local hp, hrel, hrp, hx, hy = h:GetPoint(1)
    local bp, brel, brp, bx, by = b:GetPoint(1)
    T.eq(bp, hp); T.eq(brel, hrel); T.eq(brp, hrp)
    local k = h:GetEffectiveScale() / b:GetEffectiveScale()
    T.near(bx, hx * k); T.near(by, hy * k)
    -- In a fight a move waits, nothing protected is touched.
    stub.EnterCombat()
    DUI.DB.Positions()[ns.UF.PORTRAIT_FREE.target] = { 100, 0 }
    DUI.Movers.Apply(ns.UF.PORTRAIT_FREE.target)
    stub.LeaveCombat()
    stub.RunTimers()
    _, _, _, bx = b:GetPoint(1)
    T.near(bx, (select(4, h:GetPoint(1))) * k)  -- caught up after the fight
    DUI:Set("UnitFrames", "target.portraitAt", "frame")
    stub.RunTimers()
    T.falsy(b:IsShown(), "back on the frame, the frame's own click is enough")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- How far in from the frame's outer end a bar's side starts, following its
-- anchors back to the frame (the target's health hangs off the separator).
local function sideGap(f, region, side)
    for i = 1, region:GetNumPoints() do
        local pt, rel, rp, x = region:GetPoint(i)
        if pt:find(side) and rp:find(side) then
            local gap = side == "LEFT" and x or -x
            if rel == f then return gap end
            return gap + sideGap(f, rel, side)
        end
    end
    error("no " .. side .. " point")
end

-- The ring's outline, measured from the frame's outer end, on the row y up from
-- the frame's bottom. A square or angled portrait has a straight inner side.
local function ringEdge(f, y, square)
    local half = (f.ringInset + f.ringReach) / 2
    local off = (f.ringReach - f.ringInset) / 2
    local dy = math.abs(y - (f:GetHeight() / 2 + (f.portraitY or 0)))
    if dy >= half then return 0 end
    if square then return half - off end
    return math.sqrt(half * half - dy * dy) - off
end

T.test("a portrait never hides the end of the health or power bar", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
        stub.units.target = { name = "Wolf", reaction = 2, health = 5, maxHealth = 10, power = 1, maxPower = 2 }
        stub.units.focus = { name = "Wolf", reaction = 2, health = 5, maxHealth = 10, power = 1, maxPower = 2 }
    end)
    for _, look in ipairs({ "socket", "classic" }) do
        for _, shape in ipairs({ "round", "square", "angled" }) do
            for _, id in ipairs({ "player", "target", "focus" }) do
                DUI:Set("UnitFrames", id .. ".portraitLook", look)
                DUI:Set("UnitFrames", id .. ".portraitShape", shape)
                DUI:Set("UnitFrames", id .. ".healthTextPos", "center")
                stub.RunTimers()
                local f = ns.frames[id]
                local what = look .. " " .. shape .. " " .. id
                T.truthy(f.portrait:IsShown() and f.ringInset > 0, what .. ": the ring sits on the frame")
                local side = f.spec.slant == "left" and "RIGHT" or "LEFT"
                local H, T0 = f:GetHeight(), -select(5, f.health:GetPoint(1))
                local ph = f.power:GetHeight() + f.separator:GetHeight()
                -- Each bar starts where the ring's outline crosses the bar's
                -- edge farthest from the ring's middle: its empty end is the
                -- first thing past the ring, and a full bar still meets it.
                local sq = shape ~= "round"
                local function starts(y0, y1)
                    return math.max(T0, math.min(ringEdge(f, y0, sq), ringEdge(f, y1, sq)))
                end
                T.near(sideGap(f, f.health, side), starts(T0 + ph, H - T0), 0.6,
                    what .. ": the health bar starts at the ring")
                T.near(sideGap(f, f.power, side), starts(T0, T0 + f.power:GetHeight()), 0.6,
                    what .. ": the power bar starts at the ring")
                -- Less than a few pixels of either bar is left under the ring.
                T.truthy(ringEdge(f, (T0 + ph + H - T0) / 2, sq) - sideGap(f, f.health, side) < 4.5,
                    what .. ": next to nothing of the health bar hides under the ring")
                -- Centered health text sits on the bar, so it is centered on
                -- what shows.
                local pt, rel = f.percentText:GetPoint(1)
                T.eq(pt, "CENTER"); T.eq(rel, f.health)
                -- The empty part still reaches the border under the ring, so
                -- the frame looks as it did.
                T.near(sideGap(f, DUI.Style.BarBack(f.health), side), T0, 0.01,
                    what .. ": the health bar's empty part runs on under the ring")
                T.near(sideGap(f, f.separator, side), T0, 0.01, what .. ": the line between the bars runs on under the ring")
            end
        end
    end
    -- Ribbon: the ring covers the power line under the frame too.
    DUI:Set("UnitFrames", "player.portraitLook", "socket")
    DUI:Set("UnitFrames", "player.portraitShape", "round")
    ns.SetStyle("look.style", "ribbon")
    stub.RunTimers()
    local f = ns.frames.player
    local line = f.line
    T.truthy(line:IsShown(), "Ribbon hangs the power line")
    local _, _, _, lx, ly = line.set.power:GetPoint(1)
    -- The line hangs gap below the frame: its top and bottom rows in the frame's terms.
    local gap = -select(5, line:GetPoint(1))
    local edge = math.min(ringEdge(f, -gap + ly, false), ringEdge(f, -gap - line:GetHeight() - ly, false))
    T.truthy(edge > -ly, "the ring reaches over the line's end")
    T.near(lx, edge, 0.6, "Ribbon's power line starts at the ring")
    local T0 = -select(5, f.health:GetPoint(1))
    T.near(sideGap(f, f.health, "LEFT"), math.min(ringEdge(f, f:GetHeight() - T0, false), ringEdge(f, T0, false)), 0.6,
        "Ribbon's health starts at the ring")
    T.near(sideGap(f, DUI.Style.BarBack(line.set.power), "LEFT"), -ly, 0.01, "the line's empty part runs on under the ring")
    ns.SetStyle("look.style", "daylight")
    stub.RunTimers()
    -- On its own, the portrait leaves the bars their whole length.
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    T.near(sideGap(f, f.health, "LEFT"), -select(5, f.health:GetPoint(1)), 0.01, "a portrait on its own")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: the ring's join and its cut in the bar wear General's border color", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Style = ns.UF, DUI.Style
    local red, blue = { 0.9, 0.1, 0.1 }, { 0.1, 0.2, 0.9 }
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", red)
    DUI:Set("general", "shadowColor", "custom")
    DUI:Set("general", "shadowCustom", blue)
    stub.RunTimers()
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local j = Style.GetShell(f).join
    T.truthy(f.socketOn)
    T.rgb({ j.outline:GetVertexColor() }, red, "the join's outline")
    T.rgb({ j.shadow:GetVertexColor() }, blue, "the join's shadow")
    T.rgb({ f.socket.gap:GetVertexColor() }, red, "the ring's cut inside the bar")
end)

T.test("socket: the picture's edge shading can be switched off, on every frame with a portrait", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
        stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, health = 5, maxHealth = 10 }
        stub.units.targettarget = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    -- Every frame that can wear the 2.0 look has the switch, on by default,
    -- so a profile that never touched it keeps the shading.
    local frames = 0
    for key, d in pairs(ns.DEFAULTS) do
        if type(d) == "table" and d.portraitLook ~= nil then
            T.eq(d.portraitShade, true, key .. " has the switch, on")
            frames = frames + 1
        end
    end
    T.truthy(frames >= 8, "player, target, focus, party, the small frames")
    DUI:Set("UnitFrames", "targettarget.portrait", "class")
    stub.RunTimers()
    local f, tgt, tot = ns.frames.player, ns.frames.target, ns.frames.targettarget
    for _, x in ipairs({ f, tgt, tot }) do UF.UpdateAll(x, true) end
    for _, x in ipairs({ f, tgt, tot }) do
        T.truthy(x.socketOn and x.portrait.vignette:IsShown(), x.unitToken .. " shaded as before")
    end
    -- One frame off leaves the others alone.
    DUI:Set("UnitFrames", "player.portraitShade", false)
    DUI:Set("UnitFrames", "targettarget.portraitShade", false)
    stub.RunTimers()
    for _, x in ipairs({ f, tgt, tot }) do UF.UpdateAll(x, true) end
    T.falsy(f.portrait.vignette:IsShown(), "the player's picture unshaded")
    T.falsy(tot.portrait.vignette:IsShown(), "the target of target's too")
    T.truthy(tgt.portrait.vignette:IsShown(), "the target keeps its own")
    T.truthy(f.socketOn and f.socket.gap:IsShown(), "the rest of the 2.0 look stays")
    -- A portrait on its own, and back on the frame, keeps the pick.
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers(); UF.UpdateAll(f, true)
    T.truthy(f.portraitFree and f.socketOn)
    T.falsy(f.portrait.vignette:IsShown(), "on its own too")
    DUI:Set("UnitFrames", "player.portraitAt", "frame")
    DUI:Set("UnitFrames", "player.portraitShade", true)
    stub.RunTimers(); UF.UpdateAll(f, true)
    T.truthy(f.portrait.vignette:IsShown(), "switched back on, it returns")
    -- The party's tiles take theirs.
    DUI:Set("UnitFrames", "party.portraitShade", false)
    stub.RunTimers()
    local h = ns.Party.group.header
    local b = CreateFrame("Button", "DaylightUIPartyHeaderUnitButton1", h)
    b:SetAttribute("unit", "party1")
    stub.units.party1 = { name = "Funs", isPlayer = true, class = "WARRIOR", health = 5, maxHealth = 10 }
    h.initialConfigFunction(h, b:GetName())
    UF.UpdateAll(b, true)
    T.truthy(b.portrait:IsShown() and b.socketOn, "a party tile in the 2.0 look")
    T.falsy(b.portrait.vignette:IsShown(), "unshaded")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait on its own can have its own fade", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10, level = 20 }
    end)
    stub.RunTimers()
    local function run() for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end end
    local function settle(secs)
        stub.Advance(secs or 3)
        stub.RunTimers()
        DUI.Fade.Step()
        run()
    end
    local function alpha(fr) return fr:GetAlpha() end
    local f = ns.frames.player
    local h = f.portraitHolder
    T.eq(DUI:Get("UnitFrames", "player.portraitOwnFade"), false, "off by default: it fades with the frame, as before")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    DUI:Set("UnitFrames", "player.fade.mode", "always")
    DUI:Set("UnitFrames", "player.fade.alpha", 0)
    DUI:Set("UnitFrames", "player.fade.delay", 0)
    settle()
    T.eq(alpha(f), 0, "the frame fades")
    T.eq(alpha(h), 0, "its own fade off: the portrait goes with it")

    -- Its own fade on, set to never fade: it stays while the frame is faded.
    DUI:Set("UnitFrames", "player.portraitOwnFade", true)
    settle()
    T.eq(alpha(f), 0, "the frame still fades")
    T.eq(alpha(h), 1, "the portrait keeps its own fade")

    -- The other way round: the frame stays, the portrait fades by its own rules.
    DUI:Set("UnitFrames", "player.fade.mode", "never")
    DUI:Set("UnitFrames", "player.portraitFade.mode", "always")
    DUI:Set("UnitFrames", "player.portraitFade.alpha", 0.3)
    DUI:Set("UnitFrames", "player.portraitFade.delay", 0)
    settle()
    T.eq(alpha(f), 1, "the frame stays")
    T.near(alpha(h), 0.3, 0.01, "the portrait rests at its own faded opacity")

    -- The frame's full health wait is the frame's: it doesn't hold the portrait.
    DUI:Set("UnitFrames", "player.fade.mode", "always")
    DUI:Set("UnitFrames", "player.fade.fullHealth", true)
    settle()
    T.near(alpha(h), 0.3, 0.01, "hurt, the frame waits; the portrait follows its own fade")

    -- Off again: back with the frame.
    DUI:Set("UnitFrames", "player.fade.fullHealth", false)
    DUI:Set("UnitFrames", "player.portraitOwnFade", false)
    settle()
    T.eq(alpha(h), alpha(f), "back to fading with the frame")

    -- On the frame, its own fade does nothing: the portrait is part of the frame.
    DUI:Set("UnitFrames", "player.portraitOwnFade", true)
    DUI:Set("UnitFrames", "player.portraitAt", "frame")
    settle()
    T.eq(f.portrait:GetParent(), f)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait's own fade card shows only while the portrait is on its own", function()
    local DUI, ns = login()
    stub.RunTimers()
    for _, unit in ipairs({ "player", "target", "focus" }) do
        local page = DUI.Options.FindRow("UnitFrames", unit .. ".portraitAt").page
        local row, card
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items or {}) do
                if item.key == unit .. ".portraitOwnFade" then row, card = item, g end
            end
        end
        T.truthy(row, unit .. ": the switch is there")
        T.eq(card.label, "Portrait fade")
        local function anyShown()
            for _, item in ipairs(card.items) do
                if not DUI.Options.IsHidden(page, item) then return true end
            end
            return false
        end
        T.falsy(anyShown(), unit .. ": hidden while the portrait sits on the frame")
        DUI:Set("UnitFrames", unit .. ".portraitAt", "free")
        T.truthy(anyShown(), unit .. ": shown once it's on its own")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait on its own can join a fade group, own fade switch on or off", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 10, maxHealth = 10, level = 20 }
    end)
    stub.RunTimers()
    local F = DUI.Fade
    local function run() for _ = 1, 120 do stub.RunOnUpdate(F.driver, 1 / 60) end end
    local function settle()
        stub.Advance(3)
        stub.RunTimers()
        F.Step()
        run()
    end
    local f, h = ns.frames.player, ns.frames.player.portraitHolder
    local id = F.NewGroup("Faces")
    local member = "UnitFrames:player.portraitFade"
    local function offered() for _, k in ipairs((F.AddMenu(id))) do if k == member then return true end end return false end
    T.falsy(offered(), "on the frame: not offered")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    T.truthy(offered(), "on its own: offered, its own fade switch still off")
    T.eq(select(2, F.AddMenu(id))[member], "Player portrait")

    -- The frame never fades; the group fades away.
    settle()
    F.JoinGroup(id, member)
    local list = DUI:Get("general", "fadeGroups")
    for _, g in ipairs(list) do
        if g.id == id then g.fade.mode, g.fade.alpha, g.fade.delay, g.fade.mouseover = "always", 0, 0, false end
    end
    DUI:Set("general", "fadeGroups", list)
    settle()
    T.eq(f:GetAlpha(), 1, "the frame keeps its own fade")
    T.eq(h:GetAlpha(), 0, "the portrait fades with its group")

    F.LeaveGroup(id, member)
    settle()
    T.eq(h:GetAlpha(), 1, "out of the group: back with its frame")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("classic ring on a thick border: the corner caps it covers don't draw over it, its glow sits centered", function()
    local DUI, ns = login()
    local UF, Style = ns.UF, DUI.Style
    -- A player's party: a hairline classic ring on a 7 px border rounded 10 px,
    -- its own soft glow. The caps sit inside the border, so the ring covered
    -- them, yet they drew over the class icon at the frame's end.
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.portraitRingWidth", "hairline")
    DUI:Set("UnitFrames", "player.portraitScale", 0.95)
    DUI:Set("UnitFrames", "player.portraitX", -1)
    DUI:Set("UnitFrames", "player.height", 36)
    DUI:Set("UnitFrames", "player.shell.own", true)
    DUI:Set("UnitFrames", "player.shell.borderPx", 7)
    DUI:Set("UnitFrames", "player.shell.cornerPx", 10)
    DUI:Set("UnitFrames", "player.glowPortrait.glowPart", "soft")
    stub.RunTimers()
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local s = Style.GetShell(f)
    T.truthy(s.over and s.over:GetFrameLevel() > f.portrait:GetFrameLevel(), "the caps are over the ring")
    local inner = f.spec.slant == "left" and "RIGHT" or "LEFT"
    for key, cap in pairs(s.fillet) do
        if string.find(key, inner) then T.falsy(cap:IsShown(), key .. ": hidden under the ring") end
    end
    -- The glow reaches as far past the ring at the top as at the bottom.
    local p = f.portrait
    T.truthy(p.shadow:IsShown())
    local _, _, _, x, y = p.shadow:GetPoint(1)
    T.eq(x, 0); T.eq(y, 0, "centered on the ring")
    -- Its dark shadow keeps the drop.
    DUI:Set("UnitFrames", "player.glowPortrait.glowPart", "off")
    DUI:Set("UnitFrames", "player.portraitShadowFixed", true)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.truthy(p.shadow:IsShown())
    _, _, _, x, y = p.shadow:GetPoint(1)
    T.eq(y, -1, "a shadow falls a pixel down")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
