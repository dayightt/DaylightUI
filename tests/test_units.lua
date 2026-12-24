local stub = require("stub")

T.test("unit frame options validate against their defaults", function()
    local DUI, ns = stub.Load({ module = true, login = false })
    local errs = DUI.Options.Validate(ns.OPTIONS, ns.DEFAULTS)
    T.eq(#errs, 0, table.concat(errs, "; "))
end)

local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    return DUI, ns
end

T.test("login builds every frame with a mover and unit watch", function()
    local DUI, ns = login()
    for _, unit in ipairs({ "player", "target", "targettarget", "pet", "focus" }) do
        T.truthy(ns.frames[unit], unit)
        T.eq(_G["DaylightUIFrame_" .. unit], ns.frames[unit])
        T.truthy(DUI.Movers.Get("unitframes." .. unit), unit .. " mover")
    end
    T.truthy(DUI.Movers.Get("unitframes.playerCastbar"))
    T.truthy(ns.frames.target.__unitWatch)
    T.falsy(ns.frames.player.__unitWatch)
    T.truthy(DUI.Options.GetPage("UnitFrames.player"))
end)

T.test("frames take their default places", function()
    local _, ns = login()
    local p, rel, rp, x, y = ns.frames.player:GetPoint(1)
    local d = DaylightUI.Movers.DEFAULTS["unitframes.player"]
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER", "where the UI was built with it")
    T.near(x, d[1], 0.01); T.near(y, d[2], 0.01)
    DaylightUI.Movers.DEFAULTS["unitframes.player"] = nil   -- none: the module's own default
    DaylightUI.Movers.Apply("unitframes.player")
    stub.RunTimers()
    p, rel, rp, x, y = ns.frames.player:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rel, UIParent); T.eq(rp, "BOTTOM"); T.eq(x, -200); T.eq(y, 240)
    DaylightUI.Movers.DEFAULTS["unitframes.player"] = d
    local _, totRel = ns.frames.targettarget:GetPoint(1)
    T.eq(totRel, ns.frames.target)
end)

T.test("a saved position accounts for a non-default scale at login", function()
    local _, ns = stub.Load({ module = true, before = function()
        DaylightUIDB = { general = { scale = 2 }, positions = { ["unitframes.player"] = { 100, 50 } } }
    end })
    local p, rel, rp, x, y = ns.frames.player:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.near(x, 100 / 2); T.near(y, 50 / 2)
end)

T.test("changing target updates the target and its target", function()
    local _, ns = login()
    stub.units.target = { name = "Whelp", isPlayer = false, reaction = 2, health = 5, maxHealth = 10, pct = 50 }
    stub.units.targettarget = { name = "Me", isPlayer = true, class = "MAGE" }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(ns.frames.target.nameText.__text, "Whelp")
    T.eq(ns.frames.targettarget.nameText.__text, "Me")
end)

T.test("turning a frame off removes its unit watch and hides it", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "focus.enabled", false)
    T.falsy(ns.frames.focus.__unitWatch)
    T.falsy(ns.frames.focus:IsShown())
end)

T.test("a size changed in combat applies after combat", function()
    local DUI, ns = login()
    local f = ns.frames.player
    stub.EnterCombat()
    DUI:Set("UnitFrames", "player.width", 300)
    T.near(f:GetWidth(), 2 * DUI.Pixel.Snap(f, 187 / 2))
    stub.LeaveCombat()
    T.near(f:GetWidth(), 2 * DUI.Pixel.Snap(f, 300 / 2))
end)

T.test("the target aura settings reach the container", function()
    local DUI, ns = login()
    local g = ns.auras.debuffs.__groups
    T.eq(g.rest.max, 4, "others' debuffs as before")
    T.truthy(g.cure.max > 0, "the ones you can dispel get what the rows have left")
    DUI:Set("UnitFrames", "targetAuras.debuffFilter", "mine")
    T.eq(g.cure.max, 0); T.eq(g.rest.max, 0)
    T.eq(ns.auras.debuffs.__groups.mine.max, 8)
end)

T.test("the target cast bar covers the target's power bar and follows the angle", function()
    local _, ns = login()
    local _, rel = ns.targetCastbar:GetPoint(1)
    T.eq(rel, ns.frames.target.power)
    -- The power bar's empty part carries just the frame's cut (its fill also
    -- has its own moving edge).
    local fill = ns.targetCastbar.bar:GetStatusBarTexture()
    T.eq(#(fill.__masks or {}), #(DaylightUI.Style.BarBack(ns.frames.target.power).__masks or {}),
         "clipped to the angled end, as the power bar")
end)

T.test("Blizzard's frames are hidden at login", function()
    local _, ns = login()
    T.eq(PlayerFrame:GetParent(), ns.Blizzard.hiddenParent)
    T.eq(TargetFrame:GetParent(), ns.Blizzard.hiddenParent)
end)

T.test("logging in during combat builds when combat ends", function()
    local _, ns = login(function() stub.combat = true end)
    T.isnil(ns.frames.player)
    stub.LeaveCombat()
    T.truthy(ns.frames.player)
end)

T.test("player: angled right end clips the bars, tab sits over the left end", function()
    local _, ns = login()
    local f = ns.frames.player
    local fill = f.health:GetStatusBarTexture()
    T.eq(#(fill.__masks or {}), 2, "fill is masked at the frame end and its moving edge")
    local mask = fill.__masks[1]
    T.truthy(mask.__texture:find("mask%-slant%-r%-sharp"), "a crisp slant-r cut")
    T.eq(mask.__wrap, "CLAMP")
    local p, rel = mask:GetPoint(1)
    T.eq(p, "TOPRIGHT"); T.eq(rel, f)
    T.truthy(f.tab:IsShown())
    local tp, trel, trp = f.tab:GetPoint(1)
    T.eq(tp, "BOTTOMLEFT"); T.eq(trel, f); T.eq(trp, "TOPLEFT")
    T.eq(f.nameText:GetParent(), f.tab, "the name lives in the tab")
end)

T.test("target mirrors the player: left cut, reverse fill, tab on the right", function()
    local _, ns = login()
    local f = ns.frames.target
    T.truthy(f.health.__reverse)
    T.truthy(f.health:GetStatusBarTexture().__masks[1].__texture:find("mask%-slant%-l%-sharp"), "a crisp slant-l cut")
    T.eq((f.tab:GetPoint(1)), "BOTTOMRIGHT")
end)

T.test("the tab fits the name, and a secret name gets the whole frame, uncut", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "targetAuras.debuffs", false)  -- no column cap here
    local f = ns.frames.target
    stub.units.target = { name = "Whelp", isPlayer = false, reaction = 2, health = 5, maxHealth = 10, pct = 50 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local short = f.tab:GetWidth()
    stub.units.target.name = "Deadwood Pathfinder"
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(f.tab:GetWidth() > short, "longer name, wider tab")
    stub.units.target.name = stub.Secret("Boss")
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(f.tab:GetWidth(), DaylightUI.Pixel.Snap(f, f:GetWidth() - (f.tabInset or 0) - (f.cut or 0)))
    T.eq(f.nameText:GetWidth(), 0, "no width, so the client never ends it in \"...\"")
end)

T.test("the big health number sits in the inner corner", function()
    local _, ns = login()
    local f = ns.frames.player
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE", health = 9, maxHealth = 10, pct = 97 }
    ns.UF.UpdateAll(f, true)
    T.eq(stub.Text(f.percentText), "9", "player shows its health value")
    T.eq(f.percentText.__font[2], 20)
    local p, rel, rp = f.percentText:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(rel, f.health); T.eq(rp, "RIGHT")
end)

T.test("turning the slant off removes the masks", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "player.slant", false)
    T.eq(#(ns.frames.player.health:GetStatusBarTexture().__masks or {}), 0)
end)

T.test("the target's debuffs start at the same spot whatever the name", function()
    local _, ns = login()
    local f = ns.frames.target
    stub.units.target = { name = "Whelp", isPlayer = false, reaction = 2, health = 5, maxHealth = 10, pct = 50 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local row, x = ns.auras.debuffs.__lineSize, select(4, ns.auras.debuffs:GetPoint(1))
    stub.units.target.name = "Deadwood Pathfinder of the Long Name"
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(ns.auras.debuffs.__lineSize, row)
    T.eq(select(4, ns.auras.debuffs:GetPoint(1)), x)
end)

T.test("switching straight to another target re-reads both aura rows", function()
    local _, ns = login()
    local before = ns.auras.debuffs.__refreshes or 0
    stub.units.target = { name = "Whelp", isPlayer = false, reaction = 2, health = 5, maxHealth = 10, pct = 50 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(ns.auras.debuffs.__refreshes, before + 1)
    T.eq(ns.auras.buffs.__refreshes, (before) + 1)
end)

T.test("target cast text starts after the angled cut and fits the power bar", function()
    local _, ns = login()
    local h, f = ns.targetCastbar, ns.frames.target
    local _, _, _, x = h.text:GetPoint(1)
    T.near(x, ns.CastBar.PAD + f.cut, nil, "clear of the cut")
    local fit = ns.CastBar.FitText(ns.DEFAULTS.target.powerHeight)
    T.eq(h.text.__font[2], math.min(ns.DEFAULTS.targetCastbar.spell.size, fit), "sized to fit the power bar")
end)

T.test("no line along the health bar's top", function()
    local _, ns = login()
    T.eq(ns.frames.target.rim, nil)
    T.eq(ns.frames.player.rim, nil)
end)

T.test("the player's big number is its shortened health; the target's is a percent", function()
    local _, ns = login()
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE", health = 4120, maxHealth = 5000, pct = 82 }
    ns.UF.UpdateAll(ns.frames.player, true)
    T.eq(stub.Text(ns.frames.player.percentText), "4.1K")
    stub.units.target = { name = "Whelp", isPlayer = false, reaction = 2, health = 5, maxHealth = 10, pct = 50 }
    ns.UF.UpdateAll(ns.frames.target, true)
    T.eq(stub.Text(ns.frames.target.percentText), "50")
end)

T.test("a secret health value goes straight to the shortener and the text", function()
    local _, ns = login()
    local hp = stub.Secret(4120)
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE", health = hp, maxHealth = stub.Secret(5000), pct = stub.Secret(82) }
    ns.UF.UpdateAll(ns.frames.player, true)
    local t = ns.frames.player.percentText.__text
    T.eq(type(t) == "table" and t.secretFormat, "%s", "still secret: whole to the client's formatting")
    T.eq(stub.Text(ns.frames.player.percentText), "4.1K")
end)

T.test("target of target angles like the target, pet like the player, cast bar on the right", function()
    local _, ns = login()
    local tot = ns.frames.targettarget.health:GetStatusBarTexture()
    T.eq(#tot.__masks, 2); T.truthy(tot.__masks[1].__texture:find("mask%-slant%-l%-sharp"), "a crisp slant-l cut")
    T.truthy(ns.frames.targettarget.health.__reverse, "mirrors the target's fill")
    local pet = ns.frames.pet.health:GetStatusBarTexture()
    T.eq(#pet.__masks, 2); T.truthy(pet.__masks[1].__texture:find("mask%-slant%-r%-sharp"), "a crisp slant-r cut")
    local cast = ns.playerCastbar.bar:GetStatusBarTexture()
    T.eq(#cast.__masks, 2); T.eq(cast.__masks[1].__texture, DaylightUI.MEDIA .. "mask-slant-r-sharp.png")
end)

T.test("the player cast bar hangs under the player and shares its angled line", function()
    local DUI, ns = login()
    local f, h = ns.frames.player, ns.playerCastbar
    local fT = DUI.Pixel.Px(f, DUI.DB.General().borderPx)
    local p, rel, rp, x, y = h:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, f); T.eq(rp, "BOTTOMLEFT")
    T.near(y, fT, nil, "borders overlap")
    T.eq(x, 0, "the whole width, its left end under the portrait ring")
    T.eq(h:GetWidth(), f:GetWidth())
    T.truthy(h:GetFrameLevel() < f.portrait:GetFrameLevel(), "the ring covers it")
    T.falsy(h.icon:IsShown(), "no spell icon while attached: that corner's under the ring")
    local _, _, _, tx = h.text:GetPoint(1)
    T.eq(tx, ns.CastBar.PAD, "the text 3px in from the bar's edge")
    local _, brel, _, bx = h.bar:GetPoint(1)
    T.eq(brel, h); T.truthy(bx < f.ringInset, "the fill runs the whole length, under the ring too")
    DUI:Set("UnitFrames", "player.portrait", "none")
    _, _, _, x = h:GetPoint(1)
    T.eq(x, 0, "no ring: as wide as the frame")
    T.eq(h:GetWidth(), f:GetWidth())
    DUI:Set("UnitFrames", "player.portrait", "class")
    T.truthy(h:GetFrameLevel() > f:GetFrameLevel(), "drawn over the join")
    local sl = DUI.Style.GetSlant(h)
    T.eq(sl.side, "right")
    T.eq(sl.ref.frame, f, "measured from the frame")
    local total = f:GetHeight() + h:GetHeight() - fT
    T.near(sl.ref.height, total)
    T.near(sl.cut / total, f.cut / f:GetHeight(), 1e-9, "same slope as the frame")
    local mask = h.bar:GetStatusBarTexture().__masks[1]
    local mp, mrel, mrp = mask:GetPoint(1)
    T.eq(mp, "TOPRIGHT"); T.eq(mrel, f); T.eq(mrp, "TOPRIGHT")
    T.near(mask:GetHeight(), total)
end)

T.test("detaching the player cast bar hands it back to its mover", function()
    local DUI, ns = login()
    local h = ns.playerCastbar
    DUI:Set("UnitFrames", "playerCastbar.at", "free")
    local p, rel = h:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rel, UIParent)
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    local _, rel2 = h:GetPoint(1)
    T.eq(rel2, ns.frames.player)
end)

T.test("the joined cast bar casts no shadow along its top", function()
    local DUI, ns = login()
    local s = DUI.Style.GetShell(ns.playerCastbar)
    T.falsy(s.shadow.TOP:IsShown())
    T.falsy(s.shadow.TOPLEFT:IsShown())
    T.falsy(s.shadow.TOPRIGHT:IsShown())
    T.truthy(s.shadow.BOTTOM:IsShown(), "still shadowed underneath")
end)

T.test("focus gets an angled inner end on the right", function()
    local _, ns = login()
    local sl = DaylightUI.Style.GetSlant(ns.frames.focus)
    T.eq(sl.side, "right")
    T.truthy(sl.cut > 0)
end)

T.test("target cast text stops short of the portrait ring", function()
    local DUI, ns = login()
    local h, target = ns.targetCastbar, ns.frames.target
    local _, _, _, x = h.time:GetPoint(1)
    -- Measured from the frame's end: the power bar itself starts past the ring.
    local _, _, _, bx = target.power:GetPoint(2)
    T.truthy(-x - bx > target.ringInset, "time clears the ring")
    DUI:Set("UnitFrames", "target.portrait", "none")
    _, _, _, x = h.time:GetPoint(1)
    T.truthy(-x < 10)
end)

T.test("target of target and pet start clear of the rings and the cast bar", function()
    local _, ns = login()
    local tot, pet = ns.SPECS[3].default, ns.SPECS[4].default
    local R = 50 * ns.UF.PORTRAIT_SIZE / 2
    T.truthy(tot[4] > R * (1 + ns.UF.PORTRAIT_OUT), "right of the target's ring")
    T.truthy(-pet[5] > ns.DEFAULTS.playerCastbar.height, "below the attached cast bar")
end)

T.test("friendly units out of range fade; unchecked ones and enemies don't", function()
    local DUI, ns = login()
    local f = ns.frames.target
    stub.units.target = { name = "Pal", isPlayer = true, class = "MAGE", friend = true, party = true, inRange = false }
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 0.45)
    T.truthy(f.fadeWhole, "dims as one picture, not layer by layer")
    stub.units.target.inRange = true
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1)
    T.truthy(f.fadeWhole, "stays ready: it can't change in a fight")
    stub.units.target = { name = "Stranger", isPlayer = true, class = "MAGE", friend = true }
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "not in the group: the game can't check, so no fade")
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, friend = false, inRange = false }
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "enemies never fade")
    stub.units.target = { name = "Pal", isPlayer = true, class = "MAGE", friend = true, party = true, inRange = stub.Secret(false) }
    ns.UF.UpdateRange(f)
    T.eq(f.__alphaFromBoolean[3], 0.45, "a secret answer goes to the client's setter")
    DUI:Set("UnitFrames", "range.enabled", false)
    stub.units.target = { name = "Pal", isPlayer = true, class = "MAGE", friend = true, party = true, inRange = false }
    -- (The refresh found a target for the hidden frame: it arrived, fading in.)
    for _ = 1, 20 do DUI.Fade.Animate(0.1) end
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "off")
end)

T.test("the range ticker checks fading frames and never the player", function()
    local _, ns = login()
    T.falsy(ns.frames.player.rangeFade)
    T.truthy(ns.frames.focus.rangeFade)
    stub.units.focus = { name = "Pal", isPlayer = true, class = "MAGE", friend = true, raid = true, inRange = false }
    ns.frames.focus:Show()
    stub.RunOnUpdate(ns.RangeTicker(), 0.25)
    T.eq(stub.Plain(ns.frames.focus:GetAlpha()), 0.45)
end)

T.test("yourself and ungrouped allies never fade, whatever the game answers", function()
    local _, ns = login()
    local f = ns.frames.target
    stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", friend = true, inRange = false }
    stub.units.target = stub.units.player
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "self-target")
    stub.units.pet = { name = "Wolf", friend = true, party = true, inRange = false }
    stub.units.target = stub.units.pet
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "your pet, targeted")
    stub.units.target = { name = "Stranger", isPlayer = true, class = "MAGE", friend = true, inRange = stub.Secret(false) }
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "not grouped: a secret answer is not trusted")
    T.isnil(f.__alphaFromBoolean)
end)

T.test("a picked range spell fades an enemy target out of its reach", function()
    local DUI, ns = login()
    local f = ns.frames.target
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE", friend = true }
    stub.units.target = { name = "Boar", friend = false, spellRange = false }
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "nothing picked: strangers never fade")
    stub.knownSpells[116] = true
    DUI:Set("UnitFrames", "range.spell", "116")
    T.eq(f.rangePick, 116)
    stub.Advance(3)
    DUI.Fade.Step()
    for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 0.45, "out of the spell's reach")
    stub.units.target.spellRange = true
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "in reach")
    stub.units.target.spellRange = stub.Secret(false)
    ns.UF.UpdateRange(f)
    T.eq(f.__alphaFromBoolean[3], 0.45, "a secret answer goes to the client's setter")
    f.__alphaFromBoolean = nil
    stub.units.target.spellRange = nil
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "a spell that can't be cast on them leaves them alone")
    stub.knownSpells[116] = nil
    stub.units.target.spellRange = false
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "a pick this character doesn't know does nothing")
end)

T.test("the target's free pieces, aura rows and cast bar dim out of range with it", function()
    local DUI, ns = login()
    local f = ns.frames.target
    DUI:Set("UnitFrames", "target.powerAt", "free")
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE", friend = true }
    stub.units.target = { name = "Boar", friend = false, spellRange = false }
    stub.knownSpells[116] = true
    DUI:Set("UnitFrames", "range.spell", "116")
    stub.Advance(3)
    DUI.Fade.Step()
    for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 0.45, "the frame")
    local parts = { power = f.pieces[2], portrait = f.portraitHolder, debuffs = ns.auras.debuffs,
                    buffs = ns.auras.buffs, castbar = ns.targetCastbarFree }
    for what, part in pairs(parts) do
        T.truthy(part, what .. " exists")
        T.eq(stub.Plain(part:GetAlpha()), 0.45, what .. " dims with it")
    end
    T.eq(stub.Plain(ns.targetCastbar:GetAlpha()), 1, "the bar inside the frame takes the frame's own dim")
    stub.units.target.spellRange = true
    ns.UF.UpdateRange(f)
    for what, part in pairs(parts) do T.eq(stub.Plain(part:GetAlpha()), 1, what .. " back in reach") end
    stub.units.target.spellRange = stub.Secret(false)
    ns.UF.UpdateRange(f)
    T.eq(parts.power.__alphaFromBoolean and parts.power.__alphaFromBoolean[3], 0.45, "a secret answer goes to each piece's setter")
    stub.knownSpells[116] = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the focus's aura rows and free cast bar dim out of range with it", function()
    local DUI, ns = login()
    local f = ns.frames.focus
    DUI:Set("UnitFrames", "focusAuras.debuffs", true)
    DUI:Set("UnitFrames", "focusAuras.buffs", true)
    DUI:Set("UnitFrames", "focusCastbar.at", "free")
    stub.RunTimers()
    stub.units.player = { name = "Me", isPlayer = true, class = "MAGE", friend = true }
    stub.units.focus = { name = "Boar", friend = false, spellRange = false }
    stub.knownSpells[116] = true
    DUI:Set("UnitFrames", "range.spell", "116")
    stub.Advance(3)
    DUI.Fade.Step()
    for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 0.45, "the frame")
    local parts = { debuffs = ns.focusAuras and ns.focusAuras.debuffs, buffs = ns.focusAuras and ns.focusAuras.buffs,
                    castbar = ns.focusCastbarFree }
    for what, part in pairs(parts) do
        T.truthy(part, what .. " exists")
        T.eq(stub.Plain(part:GetAlpha()), 0.45, what .. " dims with it")
    end
    stub.units.focus.spellRange = true
    ns.UF.UpdateRange(f)
    for what, part in pairs(parts) do T.eq(stub.Plain(part:GetAlpha()), 1, what .. " back in reach") end
    stub.knownSpells[116] = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the player's and pet's aura rows fade with their frames", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "playerAuras.debuffs", true)
    DUI:Set("UnitFrames", "petAuras.debuffs", true)
    stub.RunTimers()
    T.truthy(ns.playerAuras and ns.playerAuras.debuffs.fadeOf == ns.frames.player, "player rows fade with the player")
    T.truthy(ns.petAuras and ns.petAuras.debuffs.fadeOf == ns.frames.pet, "pet rows fade with the pet")
    stub.SetUnits({ player = { name = "Me", class = "WARRIOR", isPlayer = true, health = 10, maxHealth = 10 } })
    DUI:Set("UnitFrames", "player.fade.mode", "ooc")
    DUI:Set("UnitFrames", "player.fade.delay", 0)
    stub.Advance(3)
    DUI.Fade.Step()
    for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
    T.eq(stub.Plain(ns.frames.player:GetAlpha()), 0, "out of combat the player fades")
    T.eq(stub.Plain(ns.playerAuras.debuffs:GetAlpha()), 0, "and its debuff row with it")
    stub.EnterCombat()
    for _ = 1, 30 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
    T.eq(stub.Plain(ns.playerAuras.debuffs:GetAlpha()), 1, "a fight brings the row back")
    stub.LeaveCombat()
end)

T.test("a free portrait sits over a free power bar, so its level badge shows", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.powerAt", "free")
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    local f = ns.frames.target
    T.truthy(f.portraitHolder:GetFrameLevel() > f.pieces[2]:GetFrameLevel(), "portrait above power")
end)

T.test("the target's cast bar draws with the target by default, or in its own pick", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "target.strata", "HIGH")
    DUI:Set("UnitFrames", "targetCastbar.at", "free")
    stub.RunTimers()
    T.eq(ns.targetCastbarFree:GetFrameStrata(), "HIGH", "same as the target")
    DUI:Set("UnitFrames", "targetCastbar.strata", "LOW")
    stub.RunTimers()
    T.eq(ns.targetCastbarFree:GetFrameStrata(), "LOW", "its own pick")
end)

T.test("a healer's range follows their heal, not the game's fixed check", function()
    local DUI, ns = login()
    local f = ns.frames.target
    stub.units.player = { name = "Me", isPlayer = true, class = "PRIEST", friend = true }
    stub.knownSpells[2050] = true
    ns.UF.ResolveRangeSpell()
    stub.units.target = { name = "Pal", isPlayer = true, class = "MAGE", friend = true, party = true,
        inRange = false, spellRange = true }
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 1, "inside Lesser Heal's range though UnitInRange says no")
    stub.units.target.spellRange = false
    stub.units.target.inRange = true
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 0.45, "outside the heal's range")
    stub.units.target.spellRange = stub.Secret(false)
    ns.UF.UpdateRange(f)
    T.eq(f.__alphaFromBoolean[3], 0.45, "a secret answer goes to the client's setter")
    f.__alphaFromBoolean = nil
    stub.units.target.spellRange = nil
    stub.units.target.inRange = false
    ns.UF.UpdateRange(f)
    T.eq(stub.Plain(f:GetAlpha()), 0.45, "an invalid spell check falls back to the game's check")
    stub.knownSpells[2050] = nil
    stub.units.player.class = "WARRIOR"
    ns.UF.ResolveRangeSpell()
    T.isnil(ns.UF.rangeSpell, "no heal: the game's check")
end)

T.test("unlock mode draws frames piece by piece so a dragged frame never vanishes", function()
    local DUI, ns = login()
    local f = ns.frames.target
    stub.units.target = { name = "Pal", isPlayer = true, class = "MAGE", friend = true, party = true, inRange = false }
    ns.UF.UpdateRange(f)
    T.truthy(f.fadeWhole, "dims as one picture while locked")
    DUI.Movers.Unlock()
    T.falsy(f.fadeWhole, "off its own buffer while frames can be dragged")
    ns.UF.UpdateRange(f)
    T.falsy(f.fadeWhole, "a repaint while unlocked keeps it off")
    DUI.Movers.Lock()
    T.truthy(f.fadeWhole, "back to one picture once locked")
end)

T.test("a power bar on its own can have its own fade", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10, level = 20 }
    end)
    stub.RunTimers()
    local function settle()
        stub.Advance(3)
        stub.RunTimers()
        DUI.Fade.Step()
        for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
    end
    local f = ns.frames.player
    local h = f.freePower
    T.eq(DUI:Get("UnitFrames", "player.powerOwnFade"), false, "off by default: it fades with the frame, as before")
    DUI:Set("UnitFrames", "player.powerAt", "free")
    DUI:Set("UnitFrames", "player.fade.mode", "always")
    DUI:Set("UnitFrames", "player.fade.alpha", 0)
    DUI:Set("UnitFrames", "player.fade.delay", 0)
    settle()
    T.eq(f:GetAlpha(), 0, "the frame fades")
    T.eq(h:GetAlpha(), 0, "its own fade off: the power bar goes with it")

    -- Its own fade on, set to never fade: it stays while the frame is faded.
    DUI:Set("UnitFrames", "player.powerOwnFade", true)
    settle()
    T.eq(f:GetAlpha(), 0, "the frame still fades")
    T.eq(h:GetAlpha(), 1, "the power bar keeps its own fade")

    -- The other way round: the frame stays, the bar fades by its own rules.
    DUI:Set("UnitFrames", "player.fade.mode", "never")
    DUI:Set("UnitFrames", "player.powerFade.mode", "always")
    DUI:Set("UnitFrames", "player.powerFade.alpha", 0.3)
    DUI:Set("UnitFrames", "player.powerFade.delay", 0)
    settle()
    T.eq(f:GetAlpha(), 1, "the frame stays")
    T.near(h:GetAlpha(), 0.3, 0.01, "the power bar rests at its own faded opacity")

    -- The frame's full health wait is the frame's: it doesn't hold the bar.
    DUI:Set("UnitFrames", "player.fade.mode", "always")
    DUI:Set("UnitFrames", "player.fade.fullHealth", true)
    settle()
    T.near(h:GetAlpha(), 0.3, 0.01, "hurt, the frame waits; the power bar follows its own fade")

    -- Both pieces out with their own fades: each keeps its own, the frame its.
    DUI:Set("UnitFrames", "player.fade.fullHealth", false)
    DUI:Set("UnitFrames", "player.fade.mode", "always")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    DUI:Set("UnitFrames", "player.portraitOwnFade", true)
    settle()
    T.eq(f:GetAlpha(), 0, "the frame fades")
    T.eq(f.portraitHolder:GetAlpha(), 1, "the portrait keeps its own")
    T.near(h:GetAlpha(), 0.3, 0.01, "the power bar keeps its own")

    -- Off again: back with the frame.
    DUI:Set("UnitFrames", "player.powerOwnFade", false)
    settle()
    T.eq(h:GetAlpha(), f:GetAlpha(), "back to fading with the frame")

    -- Inside the frame, its own fade does nothing.
    DUI:Set("UnitFrames", "player.powerOwnFade", true)
    DUI:Set("UnitFrames", "player.powerAt", "inside")
    settle()
    T.falsy(h:IsShown(), "the bar on its own is gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a power bar on its own can fade when empty or when full, in a fight too", function()
    local DUI, ns = stub.Load({ module = true })
    -- Power is plain out of a fight and secret in one, where the game reads
    -- it through a curve (UnitPowerPercent).
    local function plain(v) if type(v) == "table" then return rawget(v, "__value") end return v end
    local me = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 10, maxHealth = 10, level = 20,
                 powerType = 3, powerToken = "ENERGY", power = 100, maxPower = 100 }
    stub.SetUnits({ player = me })
    local saved = { curves = _G.C_CurveUtil, pct = _G.UnitPowerPercent }
    _G.C_CurveUtil = { CreateCurve = function()
        local c = { pts = {} }
        function c:AddPoint(x, y) self.pts[#self.pts + 1] = { x, y } end
        function c:Eval(x)
            for i = 2, #self.pts do
                local a, b = self.pts[i - 1], self.pts[i]
                if x <= b[1] then return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1]) end
            end
            return self.pts[#self.pts][2]
        end
        return c
    end }
    _G.UnitPowerPercent = function(u, _, _, curve)
        local x = stub.units[u]
        return curve:Eval(x.power / x.maxPower)
    end
    stub.WrapSecrets()
    stub.RunTimers()
    local function run() for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end end
    local function settle(secs)
        stub.Advance(secs or 3)
        stub.RunTimers()
        DUI.Fade.Step()
        run()
    end
    local function setPower(v, token)
        me.power = v
        stub.FireEvent("UNIT_POWER_FREQUENT", "player", token or me.powerToken)
        stub.FireEvent("UNIT_POWER_UPDATE", "player", token or me.powerToken)
    end
    local ok, err = pcall(function()
        local f = ns.frames.player
        local h = f.freePower
        local function alpha() return plain(h:GetAlpha()) end
        T.eq(DUI:Get("UnitFrames", "player.powerFade.empty"), false, "off by default")
        T.eq(DUI:Get("UnitFrames", "player.powerFade.full"), false, "off by default")
        DUI:Set("UnitFrames", "player.powerAt", "free")
        DUI:Set("UnitFrames", "player.powerOwnFade", true)
        DUI:Set("UnitFrames", "player.powerFade.alpha", 0.2)
        DUI:Set("UnitFrames", "player.powerFade.delay", 2)
        settle()
        T.eq(alpha(), 1, "Visible on Always, both off: full energy stays")

        -- Its own trigger: fades at full whatever Visible says, after the delay.
        DUI:Set("UnitFrames", "player.powerFade.full", true)
        settle(0)
        settle(1)
        T.eq(alpha(), 1, "full: waits for the delay first")
        settle()
        T.near(alpha(), 0.2, 0.01, "full energy: faded to its faded opacity")
        setPower(60)
        settle(0)
        T.eq(alpha(), 1, "spent: back at once")
        settle()
        T.eq(alpha(), 1, "short and steady: stays")
        setPower(0)
        settle()
        T.eq(alpha(), 1, "empty with only Fade when full on: stays")
        DUI:Set("UnitFrames", "player.powerFade.empty", true)
        settle(0)
        settle()
        T.near(alpha(), 0.2, 0.01, "empty with Fade when empty on: faded")

        -- The mouse still brings it back.
        h.__over = true
        settle(0)
        T.eq(alpha(), 1, "under the mouse: shown")
        h.__over = nil

        -- In a fight power is secret: the game's curve decides, nothing compared.
        stub.EnterCombat()
        setPower(60)
        settle()
        T.eq(alpha(), 1, "in a fight, short and steady (secret): shown")
        T.eq(h.paintHow, "ends", "in a fight the curve decides, nothing compared")
        setPower(100)
        settle(0)
        settle(1)
        T.eq(alpha(), 1, "in a fight, full (secret): waits for the delay")
        settle()
        T.near(alpha(), 0.2, 0.01, "in a fight, full and quiet (secret): faded")
        setPower(40)
        settle(0)
        T.eq(alpha(), 1, "in a fight, spent (secret): back at once")
        stub.LeaveCombat()

        -- Visible's own fade still works in the middle of the bar.
        DUI:Set("UnitFrames", "player.powerFade.mode", "always")
        DUI:Set("UnitFrames", "player.powerFade.delay", 0)
        setPower(50)
        settle()
        T.near(alpha(), 0.2, 0.01, "Fade until mouseover, half energy: faded by Visible")
        DUI:Set("UnitFrames", "player.powerFade.mode", "never")

        DUI:Set("UnitFrames", "player.powerFade.empty", false)
        DUI:Set("UnitFrames", "player.powerFade.full", false)
        setPower(100)
        settle()
        T.eq(alpha(), 1, "both off again: stays at full")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
    _G.C_CurveUtil, _G.UnitPowerPercent = saved.curves, saved.pct
    if not ok then error(err, 0) end
end)

T.test("in a fade group with its own fade off, a power bar's empty and full switches rest", function()
    local DUI, ns = stub.Load({ module = true })
    local function plain(v) if type(v) == "table" then return rawget(v, "__value") end return v end
    local me = { name = "Stabby", class = "ROGUE", isPlayer = true, health = 10, maxHealth = 10, level = 20,
                 powerType = 3, powerToken = "ENERGY", power = 100, maxPower = 100 }
    stub.SetUnits({ player = me })
    local saved = { curves = _G.C_CurveUtil, pct = _G.UnitPowerPercent }
    -- Full or empty is all this test needs from the game's curve.
    _G.C_CurveUtil = { CreateCurve = function()
        local c = { pts = {} }
        function c:AddPoint(x, y) self.pts[#self.pts + 1] = { x, y } end
        return c
    end }
    _G.UnitPowerPercent = function(u, _, _, curve)
        local x = stub.units[u]
        return curve.pts[x.power >= x.maxPower and #curve.pts or x.power <= 0 and 1 or 2][2]
    end
    stub.WrapSecrets()
    stub.RunTimers()
    local function settle()
        for _ = 1, 2 do
            stub.Advance(3)
            stub.RunTimers()
            DUI.Fade.Step()
            for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end
        end
    end
    local ok, err = pcall(function()
        local h = ns.frames.player.freePower
        local function alpha() return plain(h:GetAlpha()) end
        DUI:Set("UnitFrames", "player.powerAt", "free")
        DUI:Set("UnitFrames", "player.powerOwnFade", true)
        DUI:Set("UnitFrames", "player.powerFade.alpha", 0.2)
        DUI:Set("UnitFrames", "player.powerFade.delay", 1)
        DUI:Set("UnitFrames", "player.powerFade.empty", true)
        DUI:Set("UnitFrames", "player.powerFade.full", true)
        settle()
        T.near(alpha(), 0.2, 0.01, "its own fade on: faded at full")

        -- The report: its own fade off again, the bar in a group that stays shown.
        DUI:Set("UnitFrames", "player.powerOwnFade", false)
        local id = DUI.Fade.NewGroup("Bars")
        DUI.Fade.JoinGroup(id, "UnitFrames:player.powerFade")
        settle()
        T.eq(alpha(), 1, "full energy: stays with its group")
        T.isnil(ns.powerEnds.player, "nothing left watching its power")
        me.power = 0
        settle()
        T.eq(alpha(), 1, "empty: stays with its group")
        T.eq(DUI:Get("UnitFrames", "player.powerFade.full"), true, "the saved switches are left alone")

        -- The group's own fade still takes it along.
        DUI.Fade.SetGroupField(id, "mode", "always")
        settle()
        T.near(alpha(), 0.2, 0.01, "the group fades: so does the bar")
        DUI.Fade.SetGroupField(id, "mode", "never")

        -- Its own fade on while in the group: the switches are live on its page.
        me.power = 100
        DUI:Set("UnitFrames", "player.powerOwnFade", true)
        settle()
        T.near(alpha(), 0.2, 0.01, "its own fade on: faded at full again")

        -- Switched off mid-fight, where the power is secret: nothing stays behind.
        stub.EnterCombat()
        settle()
        T.near(alpha(), 0.2, 0.01, "in a fight, full: the curve fades it")
        DUI:Set("UnitFrames", "player.powerOwnFade", false)
        settle()
        T.eq(alpha(), 1, "off mid-fight: back with its group")
        T.isnil(ns.powerEnds.player)
        stub.LeaveCombat()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
    _G.C_CurveUtil, _G.UnitPowerPercent = saved.curves, saved.pct
    if not ok then error(err, 0) end
end)

T.test("the power bar's empty and full rows wake its faded opacity and delay", function()
    local DUI = login()
    stub.RunTimers()
    local page = DUI.Options.FindRow("UnitFrames", "player.powerAt").page
    local rows = {}
    for _, g in ipairs(page.groups) do
        for _, item in ipairs(g.items or {}) do
            if item.key then rows[item.key] = item end
        end
    end
    T.truthy(rows["player.powerFade.empty"], "Fade when empty row")
    T.truthy(rows["player.powerFade.full"], "Fade when full row")
    DUI:Set("UnitFrames", "player.powerAt", "free")
    DUI:Set("UnitFrames", "player.powerOwnFade", true)
    local function get(k) return DUI:Get("UnitFrames", k) end
    T.truthy(rows["player.powerFade.alpha"].disabled(get), "Visible on Always: faded opacity dimmed")
    DUI:Set("UnitFrames", "player.powerFade.full", true)
    T.falsy(rows["player.powerFade.alpha"].disabled(get), "Fade when full on: faded opacity works")
    T.falsy(rows["player.powerFade.delay"].disabled(get), "and the delay")
end)

T.test("the target's power bar on its own fades by its own rules, and joins a fade group", function()
    local DUI, ns = login(function()
        stub.units.target = { name = "Boar", class = "WARRIOR", health = 10, maxHealth = 10, level = 10, canAttack = true }
    end)
    stub.RunTimers()
    local F = DUI.Fade
    local function settle()
        stub.Advance(3)
        stub.RunTimers()
        F.Step()
        for _ = 1, 120 do stub.RunOnUpdate(F.driver, 1 / 60) end
    end
    local f = ns.frames.target
    DUI:Set("UnitFrames", "target.powerAt", "free")
    DUI:Set("UnitFrames", "target.powerOwnFade", true)
    DUI:Set("UnitFrames", "target.powerFade.mode", "always")
    DUI:Set("UnitFrames", "target.powerFade.alpha", 0.4)
    DUI:Set("UnitFrames", "target.powerFade.delay", 0)
    settle()
    T.near(f.freePower:GetAlpha(), 0.4, 0.01, "its own faded opacity")

    -- Offered in a fade group while it's out, its own switch on or off.
    DUI:Set("UnitFrames", "target.powerOwnFade", false)
    local id = F.NewGroup("Bars")
    local member = "UnitFrames:target.powerFade"
    local function offered() for _, k in ipairs((F.AddMenu(id))) do if k == member then return true end end return false end
    T.truthy(offered(), "on its own: offered")
    DUI:Set("UnitFrames", "target.powerAt", "inside")
    T.falsy(offered(), "inside the frame: not offered")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a power bar's own fade card shows only while the bar is on its own", function()
    local DUI = login()
    stub.RunTimers()
    for _, unit in ipairs({ "player", "target", "focus" }) do
        local page = DUI.Options.FindRow("UnitFrames", unit .. ".powerAt").page
        local row, card
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items or {}) do
                if item.key == unit .. ".powerOwnFade" then row, card = item, g end
            end
        end
        T.truthy(row, unit .. ": the switch is there")
        T.eq(card.label, "Power bar fade")
        local function anyShown()
            for _, item in ipairs(card.items) do
                if not DUI.Options.IsHidden(page, item) then return true end
            end
            return false
        end
        T.falsy(anyShown(), unit .. ": hidden while the bar is inside the frame")
        DUI:Set("UnitFrames", unit .. ".powerAt", "free")
        T.truthy(anyShown(), unit .. ": shown once it's on its own")
        DUI:Set("UnitFrames", unit .. ".showPower", false)
        T.falsy(anyShown(), unit .. ": hidden with the power bar off")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
