local stub = require("stub")

-- The game's nameplates: a plate frame per unit, each with the game's own
-- unit frame on it.
local plates

local function newPlate(i)
    local np = CreateFrame("Frame", "NamePlate" .. i, UIParent)
    np.UnitFrame = CreateFrame("Button", nil, np)
    np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    np.UnitFrame.WidgetContainer = CreateFrame("Frame", nil, np.UnitFrame)
    np.UnitFrame.name = np.UnitFrame:CreateFontString(nil, "OVERLAY")
    np.UnitFrame:RegisterEvent("UNIT_HEALTH")
    np.UnitFrame.castBar:RegisterEvent("UNIT_SPELLCAST_START")
    function np:CanChangeHitTestPoints() return true end
    function np:SetAllHitTestPoints(f) self.__hit = f end
    function np:SetHitTestPoints() self.__hit = "the game's" end
    function np:ClearAllHitTestPoints() self.__hit = nil end
    function np:SetStackingBoundsFrame(f) self.__stack = f end
    -- The game's own click area, hung from its frame's pieces (UpdateHitTestArea).
    function np.UnitFrame.UpdateHitTestArea() np:SetHitTestPoints({}) end
    return np
end

local function world()
    plates = {}
    _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
        local i = tonumber(string.match(unit, "%d+"))
        if not i or not stub.units[unit] then return nil end
        plates[i] = plates[i] or newPlate(i)
        return plates[i]
    end }
    _G.issecure = function() return false end
    _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
    _G.UnitReaction = function(u) local x = stub.units[u]; return x and x.reaction end
    -- Players and what they control (pets, totems): `controlled` marks the rest.
    _G.UnitPlayerControlled = function(u)
        local x = stub.units[u]
        return x ~= nil and (x.isPlayer == true or x.controlled == true)
    end
    _G.IsInInstance = function() return false end
    _G.UnitGroupRolesAssigned = function() return stub.role or "DAMAGER" end
    Enum.TooltipDataLineType = { QuestObjective = 8, QuestTitle = 17, QuestPlayer = 18 }
    _G.C_TooltipInfo = { GetUnit = function(u) return stub.tooltips and stub.tooltips[u] end }
    -- The game's own wording of a tooltip's level line.
    _G.TOOLTIP_UNIT_LEVEL, _G.TOOLTIP_UNIT_LEVEL_TYPE = "Level %s", "Level %s (%s)"
    _G.TOOLTIP_UNIT_LEVEL_RACE, _G.TOOLTIP_UNIT_LEVEL_RACE_TYPE = "Level %s %s", "Level %s %s (%s)"
    stub.units = {
        player = { name = "Me", class = "PRIEST", isPlayer = true },
        nameplate1 = { name = "Searing Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 },
        nameplate2 = { name = "Jaina", isPlayer = true, class = "MAGE", reaction = 5, health = 90, maxHealth = 100 },
    }
end

local function login(before)
    stub.Load({ nameplates = true, before = function()
        world()
        if before then before() end
    end })
    stub.RunTimers()
    -- The shipped default is the class gradient; most tests are about plain colors.
    DaylightUI:Set("Nameplates", "healthColor", "class")
    DaylightUI:Set("Nameplates", "nameColor", "class")
    DaylightUI:Set("Nameplates", "friendly.nameColor", "class")
    DaylightUI:Set("Nameplates", "friendly.healthColor", "class")
    -- Off as shipped (tested below). The threat tests want them on.
    DaylightUI:Set("Nameplates", "threat", true)
    stub.RunTimers()
    return stub.nameplates
end

-- A plate put up, and the frame after it, when its level, guild or job line,
-- quest mark and raid marker arrive (Plate.UpdateFirst).
local function added(unit)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", unit)
    stub.RunTimers()
    return stub.nameplates.Manager.byUnit[unit]
end

-- The bar's fill color, whichever way it was set.
local function fillRed(p)
    local tex = p.health:GetStatusBarTexture()
    if tex and tex.__vertex then return tex.__vertex[1] end
    return p.health.__barColor and p.health.__barColor[1]
end

T.test("nameplates: a plate that came up while a fight held another UI scale follows the saved one after", function()
    local NP = login()
    local p = added("nameplate1")
    DaylightUI.Pixel.SetUIScale(.8)
    stub.RunTimers()
    T.eq(p:GetEffectiveScale(), .8)
    stub.EnterCombat()
    stub.SetScreen(stub.physW, stub.physH, .64)
    stub.FireEvent("UI_SCALE_CHANGED")
    stub.RunTimers()
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.eq(added("nameplate1"), p)
    T.eq(p.laid.base, .64, "laid out at the passing scale")
    local gen = NP.Plate.gen
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(UIParent:GetEffectiveScale(), .8)
    T.eq(p.laid.base, .8, "laid out again at the saved scale")
    T.eq(p:GetEffectiveScale(), .8)
    T.eq(NP.Plate.gen, gen, "only that plate, not a full refresh")
end)

T.test("nameplates: the game's plate is put away and ours shows the unit", function()
    local NP = login()
    local p = added("nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local np = plates[1]
    local uf = np.UnitFrame
    -- Platynator's way: the game's frame comes off its plate altogether, so none of
    -- it draws or runs under ours.
    T.falsy(uf:GetParent() == np, "the game's plate frame taken off its plate")
    T.falsy(uf:IsVisible(), "where it can't be seen")
    T.falsy(uf.castBar:IsVisible(), "nor any piece of it")
    -- Switched off, not just hidden. Left running under the addon's plate it
    -- answered ~46 events per plate and rebuilt its aura icons on every aura change.
    T.falsy(uf:IsEventRegistered("UNIT_HEALTH"), "its events stopped")
    T.falsy(uf.castBar:IsEventRegistered("UNIT_SPELLCAST_START"), "and its cast bar's")
    T.falsy(uf:IsEventRegistered("PLAYER_TARGET_CHANGED"), "nothing at all (its soft-target icon is the game's driver's)")
    T.eq(uf.WidgetContainer:GetParent(), np, "its widgets stay in view, on the game's plate")
    T.truthy(uf.WidgetContainer:IsVisible())
    -- Where it's clicked is a frame of ours covering the game's plate, since the
    -- game hangs its own from the frame that's gone.
    local click = NP.Manager.clickOf[np]
    T.truthy(click, "a click frame for this game plate")
    T.eq(np.__hit, click, "the plate is clicked on it")
    T.eq(click:GetParent(), np, "on the game's plate itself")
    T.eq(np.__stack, p.stack, "it stacks by our shape")
    T.truthy(p:IsShown())
    T.eq(p.name.__text, "Searing Whelp")
    T.eq(stub.Plain(p.health:GetValue()), 60)
    T.eq(stub.Text(p.percent), "60%")
    -- Nothing is given back as the unit leaves: the game takes its frame back to
    -- its pool, and the next plate it's handed to decides.
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(uf:IsEventRegistered("UPDATE_MOUSEOVER_UNIT"), "still off")
    T.truthy(NP.Manager.IsHeld(uf))
    added("nameplate1")
    T.falsy(uf:GetParent() == np, "off its plate again under ours")
    T.eq(np.__hit, click, "the same click frame, which never left that game plate")
end)

T.test("nameplates: the game's plates (what takes the clicks) cover ours, centered on them", function()
    local size
    login(function()
        C_NamePlate.SetNamePlateSize = function(w, h) size = { w, h } end
    end)
    local c = stub.nameplates.cfg
    T.truthy(size, "set at login")
    local function expected()
        local pad = c.clickPad
        local up = c.offsetY + c.height / 2 + c.nameSize + stub.nameplates.Plate.NAME_GAP + 2
        local down = c.offsetY - c.height / 2
        return (c.width + 2 * pad) * c.scale, 2 * (math.max(math.abs(up), math.abs(down)) + pad) * c.scale
    end
    local w, h = expected()
    T.eq(size[1], w, "the bar's width and the click margin"); T.eq(size[2], h, "up to the name, either way from the center")
    local p = added("nameplate1")
    local point, rel, relPoint, x, y = p:GetPoint(1)
    T.eq(point, "CENTER"); T.eq(rel, plates[1]); T.eq(relPoint, "CENTER")
    T.eq(x, 0); T.eq(y, stub.nameplates.cfg.offsetY, "centered, raised by the Height offset")
    -- The game's plate grows both ways from its center, so it's taller than the bar
    -- and name. Only those take the clicks: the box from the name's top to the bar's
    -- bottom, never the empty half the other side (over the mob itself).
    local function clickBox()
        local pad, s = c.clickPad, c.scale
        local top = c.offsetY + c.height / 2 + c.nameSize + stub.nameplates.Plate.NAME_GAP + 2 + pad
        local bottom = c.offsetY - c.height / 2 - pad
        return (c.width + 2 * pad) * s, top * s, (top - bottom) * s
    end
    local click = stub.nameplates.Manager.clickOf[plates[1]]
    T.eq(plates[1].__hit, click)
    local function checkClick(why)
        local cw, ctop, ch = clickBox()
        T.eq(click:GetNumPoints(), 1, why .. ": one anchor, not the whole game plate")
        local cp, crel, crp, cx, cy = click:GetPoint(1)
        T.eq(cp, "TOP"); T.eq(crel, plates[1]); T.eq(crp, "CENTER"); T.eq(cx, 0)
        T.eq(cy, ctop, why .. ": its top at the name's top")
        T.eq(click:GetWidth(), cw, why .. ": as wide as the bar and margin")
        T.eq(click:GetHeight(), ch, why .. ": down to the bar's bottom and margin")
        T.truthy(ch < size[2], why .. ": smaller than the game's plate")
    end
    checkClick("default")
    DaylightUI:Set("Nameplates", "height", 20)
    stub.RunTimers()
    T.eq(size[2], select(2, expected()), "again when the bar changes")
    DaylightUI:Set("Nameplates", "offsetY", 10)
    stub.RunTimers()
    local _, _, _, _, y2 = p:GetPoint(1)
    T.eq(y2, 10, "the height setting nudges it")
    checkClick("raised plate")
    DaylightUI:Set("Nameplates", "scale", 1.5)
    stub.RunTimers()
    checkClick("scaled plate")
end)

T.test("nameplates: the level at the bar's left end, in its difficulty color; ?? and + as the game shows them", function()
    -- Use the server's answer for the unit, as the game's target frame does.
    -- Retail's level math (GetCreatureDifficultyColor) said grey for a level 42
    -- looking at a 36, the server says green.
    local lvl, class = 36, "normal"
    login(function()
        _G.UnitLevel = function(u) if u == "player" then return 42 end return lvl end
        _G.UnitClassification = function() return class end
    end)
    local p = added("nameplate1")
    T.truthy(p.level:IsShown())
    T.eq(p.level.__text, "36")
    T.truthy(p.level.__textColor[2] > p.level.__textColor[1], "green: 6 under a 42, not grey")
    lvl, class = 47, "elite"
    stub.FireEvent("UNIT_LEVEL", "nameplate1")
    T.eq(p.level.__text, "47+", "an elite")
    T.truthy(p.level.__textColor[1] > p.level.__textColor[2], "red: a hard one")
    lvl = -1
    stub.FireEvent("UNIT_CLASSIFICATION_CHANGED", "nameplate1")
    T.eq(p.level.__text, "??")
    local friend = added("nameplate2")
    T.falsy(friend.level:IsShown(), "not on friendly plates")
end)

T.test("nameplates: the level's own color and size (levelColor, levelCustom, levelSize); ?? stays red", function()
    local lvl = 12
    login(function()
        _G.UnitLevel = function() return lvl end
        _G.UnitClassification = function() return "normal" end
        _G.GetCreatureDifficultyColor = function() return { r = 0.25, g = 0.75, b = 0.25 } end
    end)
    local p = added("nameplate1")
    DaylightUI:Set("Nameplates", "levelColor", "custom")
    DaylightUI:Set("Nameplates", "levelCustom", { 0.2, 0.4, 0.9 })
    stub.RunTimers()
    T.eq(p.level.__textColor[3], 0.9, "the picked color")
    DaylightUI:Set("Nameplates", "levelColor", "white")
    stub.RunTimers()
    local w = DaylightUI.Style.INK.VALUE
    T.eq(p.level.__textColor[1], w[1], "white")
    lvl = -1
    stub.FireEvent("UNIT_LEVEL", "nameplate1")
    T.truthy(p.level.__textColor[1] > p.level.__textColor[2], "?? keeps its red")
    DaylightUI:Set("Nameplates", "levelSize", 17)
    stub.RunTimers()
    T.eq(select(2, p.level:GetFont()), 17, "its own size")
end)

T.test("nameplates: a friendly level is never gray by difficulty: class and reaction by default, or the picked color", function()
    login(function()
        _G.UnitLevel = function(u) if u == "player" then return 60 end return 10 end
        _G.UnitClassification = function() return "normal" end
        stub.units.nameplate3 = { name = "Stormwind Guard", reaction = 5, health = 100, maxHealth = 100 }
    end)
    local set = function(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
    set("friendly.enabled", true)
    set("friendly.level", true)
    local Style = DaylightUI.Style
    local mage, guard, mob = added("nameplate2"), added("nameplate3"), added("nameplate1")
    local function same(fs, what, r, g, b)
        local c = fs.__textColor
        T.truthy(math.abs(c[1] - r) < 1e-6 and math.abs(c[2] - g) < 1e-6 and math.abs(c[3] - b) < 1e-6, what)
    end
    T.eq(mage.level.__text, "10")
    same(mage.level, "a level 10 mage seen at 60: her class color, not gray", Style.ClassTextColor("MAGE"))
    local rr, rg, rb = Style.ReactionColor(5)
    same(guard.level, "a friendly NPC: its reaction color, as its name", Style.Lighten(rr, rg, rb, stub.nameplates.Plate.NAME_LIGHTEN))
    local gray = mob.level.__textColor
    T.truthy(math.abs(gray[1] - gray[2]) < 0.05, "the enemy at level 10 keeps the game's gray")
    set("friendly.levelColor", "white")
    same(mage.level, "white", Style.INK.VALUE[1], Style.INK.VALUE[2], Style.INK.VALUE[3])
    set("friendly.levelColor", "custom")
    set("friendly.levelCustom", { 0.2, 0.4, 0.9 })
    same(mage.level, "one picked color", 0.2, 0.4, 0.9)
    set("levelColor", "white")
    same(mage.level, "the enemy setting leaves friends be", 0.2, 0.4, 0.9)
end)

T.test("nameplates: friendly plates are just the name by default, no casts or auras", function()
    login()
    local p = added("nameplate2")
    T.truthy(p.friendly)
    T.falsy(p.hp:IsShown(), "just the name")
    T.falsy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "no casts")
    for _, c in pairs(p.auras) do T.falsy(c:IsShown(), "no auras") end
    DaylightUI:Set("Nameplates", "friendly.enabled", true)
    stub.RunTimers()
    T.truthy(p.hp:IsShown(), "or a thin bar under it")
    T.eq(p.hp:GetHeight(), DaylightUI:Get("Nameplates", "friendly.height"))
    -- Its border never swallows the whole thin bar. Some fill stays visible.
    T.truthy(2 * p.body.T < p.hp:GetHeight(), "room left for the fill")
end)

T.test("nameplates: Friendly cast bar shows a friend's cast under the bar, with no kick mark", function()
    login()
    local DUI = DaylightUI
    local set = function(k, v) DUI:Set("Nameplates", k, v); stub.RunTimers() end
    local p = added("nameplate2")
    stub.units.nameplate2.cast = { name = "Flash Heal", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    set("castKickMark", true)
    set("friendly.enabled", true)
    T.falsy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "off by default: no casts")
    T.falsy(p.cast:IsShown())
    local marks, show = 0, DUI.Interrupt.ShowMark
    DUI.Interrupt.ShowMark = function(...) marks = marks + 1; return show(...) end
    set("friendly.cast", true)
    T.truthy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "switched on: listened to")
    T.truthy(p.cast:IsShown(), "the cast going on shows at once")
    T.eq(p.cast.text.__text, "Flash Heal")
    local _, rel = p.cast:GetPoint(1)
    T.eq(rel, p.hp, "under the health bar")
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate2")
    T.eq(marks, 0, "never a mark for your interrupt on a friend")
    DUI.Interrupt.ShowMark = show
    set("friendly.enabled", false)
    T.falsy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "just the name again: no casts")
    T.falsy(p.cast.duration, "the bar let go")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: Friendly cast bar can show only in a fight, or only out of one", function()
    login()
    local DUI = DaylightUI
    local set = function(k, v) DUI:Set("Nameplates", k, v); stub.RunTimers() end
    local items = {}
    for _, page in ipairs(stub.nameplates.OPTIONS.pages) do
        for _, g in ipairs(page.groups or {}) do
            for _, it in ipairs(g.items or {}) do if it.key then items[it.key] = it end end
        end
    end
    local get = function(k) return DUI:Get("Nameplates", k) end
    local p = added("nameplate2")
    stub.units.nameplate2.cast = { name = "Flash Heal", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    set("friendly.enabled", true)
    T.eq(get("friendly.castWhen"), "always", "always by default")
    T.truthy(items["friendly.castWhen"].disabled(get), "not usable with Friendly cast bar off")
    set("friendly.cast", true)
    T.falsy(items["friendly.castWhen"].disabled(get), "usable with it on")
    set("friendly.castWhen", "combat")
    T.falsy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "in a fight only: none out of one")
    T.falsy(p.cast.duration, "the bar let go")
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.truthy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "a fight: listened to")
    T.truthy(p.cast.duration and p.cast:IsShown(), "the cast going on shows at once")
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.falsy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "after it: none again")
    T.falsy(p.cast.duration, "the bar let go")
    set("friendly.castWhen", "nocombat")
    T.truthy(p.cast.duration and p.cast:IsShown(), "out of a fight only: shows now")
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.falsy(p:IsEventRegistered("UNIT_SPELLCAST_START"), "but not in a fight")
    T.falsy(p.cast.duration, "the bar let go")
    set("friendly.castWhen", "always")
    T.truthy(p.cast.duration and p.cast:IsShown(), "always: in a fight too")
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.truthy(p.cast.duration, "and out of one")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: friendly plates have their own width, health text, level, name size and buffs", function()
    login()
    local set = function(k, v) DaylightUI:Set("Nameplates", k, v) end
    set("friendly.enabled", true)
    set("friendly.width", 90)
    set("friendly.nameSize", 10)
    stub.RunTimers()
    local p, mob = added("nameplate2"), added("nameplate1")
    T.eq(p.hp:GetWidth(), 90, "its own width")
    T.eq(mob.hp:GetWidth(), DaylightUI:Get("Nameplates", "width"), "enemies keep theirs")
    T.falsy(p.percent:IsShown(), "no health text by default")
    T.falsy(p.level:IsShown(), "no level by default")
    set("friendly.percent", true)
    set("friendly.level", true)
    stub.RunTimers()
    T.truthy(p.percent:IsShown()); T.truthy(p.level:IsShown())
    set("percent", false)
    stub.RunTimers()
    T.truthy(p.percent:IsShown(), "the enemy switch leaves friends be")
    T.falsy(mob.percent:IsShown())
    -- Your buffs: only on friendly plates, only when on.
    T.falsy(p.auras.helps:IsShown())
    set("friendly.myBuffs", true)
    stub.RunTimers()
    T.truthy(p.auras.helps:IsShown(), "your buffs on a friend")
    T.falsy(mob.auras.helps:IsShown(), "never on an enemy")
    T.falsy(p.auras.debuffs:IsShown(), "no enemy auras on a friend")
end)

T.test("nameplates: a friendly plate's health bar is filled and follows health changes", function()
    login()
    DaylightUI:Set("Nameplates", "friendly.enabled", true)
    stub.RunTimers()
    local p = added("nameplate2")
    T.truthy(p.hp:IsShown())
    T.eq(stub.Plain(p.health:GetValue()), stub.units.nameplate2.health)
    stub.units.nameplate2.health = 40
    stub.FireEvent("UNIT_HEALTH", "nameplate2")
    T.eq(stub.Plain(p.health:GetValue()), 40, "updates on health changes")
end)

T.test("nameplates: incoming heals and an absorb shield show on the health bar, and can be turned off", function()
    login()
    local p = added("nameplate1")
    stub.units.nameplate1.incoming = 20
    stub.units.nameplate1.absorbs = 10
    stub.FireEvent("UNIT_HEAL_PREDICTION", "nameplate1")
    T.truthy(p.heals:IsShown())
    T.eq(stub.Plain(p.heals:GetValue()), 20)
    T.truthy(p.absorbs:IsShown())
    T.eq(stub.Plain(p.absorbs:GetValue()), 10)
    DaylightUI:Set("Nameplates", "predictHeals", false)
    stub.RunTimers()
    T.falsy(p.heals:IsShown())
    T.truthy(p.absorbs:IsShown(), "the shield stays on its own setting")
    stub.units.nameplate1.incoming = 30
    DaylightUI:Set("Nameplates", "predictHeals", true)
    stub.RunTimers()
    stub.FireEvent("UNIT_HEAL_PREDICTION", "nameplate1")
    T.truthy(p.heals:IsShown(), "back on")
    T.eq(stub.Plain(p.heals:GetValue()), 30, "with the amount now")
end)

T.test("nameplates: a ring that never lit costs nothing when its plate leaves", function()
    login()
    local p = added("nameplate2")
    T.falsy(p.glow:IsShown())
    local writes, set = 0, p.glow.pieces.RIGHT.SetAlpha
    p.glow.pieces.RIGHT.SetAlpha = function(...) writes = writes + 1; return set(...) end
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    p.glow.pieces.RIGHT.SetAlpha = set
    T.eq(writes, 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a targeted name-only plate gets no outline or glow round its hidden bar", function()
    login()
    local p = added("nameplate2")
    T.falsy(p.hp:IsShown(), "name only")
    stub.units.target = stub.units.nameplate2
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(p.outline:IsShown(), "no outline round nothing")
    DaylightUI:Set("Nameplates", "targetStyle", "glow")
    stub.RunTimers()
    T.falsy(p.glow:IsShown(), "no glow either")
    stub.units.target = nil
end)

T.test("nameplates: the name draws over the bar, the target outline and the border's caps", function()
    login()
    DaylightUI:Set("Nameplates", "namePos", "center")   -- on the bar
    stub.RunTimers()
    local p = added("nameplate1")
    local top = p.name:GetParent()
    T.eq(top, p.nameFrame)
    T.eq(p.sub:GetParent(), top, "the guild line too")
    T.truthy(top:GetFrameLevel() > p.health:GetFrameLevel(), "over the fill")
    T.truthy(top:GetFrameLevel() > p.outline:GetFrameLevel(), "over the target outline")
    T.truthy(top:GetFrameLevel() > p.body.over:GetFrameLevel(), "over the corner caps")
    -- Name-only: the bar hides, the name stays.
    local f = added("nameplate2")
    T.falsy(f.hp:IsShown())
    T.truthy(f.nameFrame:IsVisible() and f.name:IsShown(), "the name still shows")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a game object (fishing bobber) shows its name with no health bar", function()
    login()
    stub.units.nameplate3 = { name = "Fishing Bobber", hostile = true, reaction = 2, health = 1, maxHealth = 1 }
    local old = UnitIsGameObject
    UnitIsGameObject = function(unit) return unit == "nameplate3" end
    local p = added("nameplate3")
    UnitIsGameObject = old
    T.falsy(p.hp:IsShown(), "no bar")
    T.falsy(p.level:IsShown(), "no level")
    local enemy = added("nameplate1")
    T.truthy(enemy.hp:IsShown(), "a real enemy keeps its bar")
end)

T.test("nameplates: every plate is the UI's size times Scale, whatever the game scales its plate to", function()
    login()
    local p = added("nameplate1")
    T.truthy(p:IsIgnoringParentScale(), "the game shrinks simplified plates (minions, totems) to 0.3: not ours")
    T.near(p:GetScale(), UIParent:GetEffectiveScale(), 1e-6)
    DaylightUI:Set("Nameplates", "scale", 1.5)
    stub.RunTimers()
    T.near(p:GetScale(), UIParent:GetEffectiveScale() * 1.5, 1e-6)
end)

T.test("nameplates: our plates are built ahead, away from the game's, then moved onto one", function()
    local NP = login()
    local before = NP.Manager.Spares()
    T.eq(before, NP.Manager.PREPARE - 2, "built at login; the two plates already up took theirs")
    stub.units.nameplate3 = { name = "Wolf", hostile = true, reaction = 2 }
    local p = added("nameplate3")
    T.eq(NP.Manager.Spares(), before - 1, "one of those taken, not a new one made on the plate")
    T.eq(p:GetParent(), plates[3], "moved onto the game's plate")
    T.eq(select(2, p:GetPoint(1)), plates[3], "centered on it")
end)

T.test("nameplates: your target's plate grows in one step; the game's own plate scaling is pinned off", function()
    local cvars = {}
    login(function() _G.SetCVar = function(k, v) cvars[k] = v end end)
    T.eq(cvars.nameplateMinScale, "1", "the game's distance scaling off")
    T.eq(cvars.nameplateMaxScale, "1")
    T.eq(cvars.nameplateSelectedScale, "1", "and its own target zoom (ours does it)")
    DaylightUI:Set("Nameplates", "others.scale", 0.85); stub.RunTimers()   -- the others shrink too (off by default)
    local a, b = added("nameplate1"), added("nameplate2")
    local ui = UIParent:GetEffectiveScale()
    T.near(a:GetScale(), ui, 1e-6, "no target: normal size")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(a:GetScale(), ui * 1.15, 1e-6, "the target grows, at once")
    T.near(b:GetScale(), ui * 0.85, 1e-6, "the rest shrink, at once")
    DaylightUI:Set("Nameplates", "targetScale", false); stub.RunTimers()
    T.near(a:GetScale(), ui, 1e-6, "off: all normal")
    T.near(b:GetScale(), ui, 1e-6)
    DaylightUI:Set("Nameplates", "targetScale", true); stub.RunTimers()
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.near(b:GetScale(), ui, 1e-6, "the target's plate gone: back to normal")
    stub.units.target = nil
end)

T.test("nameplates: a target switch sets each size once and runs nothing per frame", function()
    login()
    DaylightUI:Set("Nameplates", "others.scale", 0.85); stub.RunTimers()   -- the others shrink too (off by default)
    local P = stub.nameplates.Plate
    local a, b = added("nameplate1"), added("nameplate2")
    T.isnil(P.ScaleDriver, "no glide driver: the game zooms the target")
    local calls = {}
    for _, p in ipairs({ a, b }) do
        local set = p.SetScale
        p.SetScale = function(self, v) calls[self] = (calls[self] or 0) + 1; return set(self, v) end
    end
    for i = 1, 10 do
        stub.units.target = (i % 2 == 0) and stub.units.nameplate1 or stub.units.nameplate2
        stub.FireEvent("PLAYER_TARGET_CHANGED")
    end
    T.truthy(calls[a] <= 10 and calls[b] <= 10, "at most one size per switch, no steps in between")
    T.truthy(calls[a] >= 9 and calls[b] >= 9, "(an unchanged size is skipped)")
    stub.units.target = nil
    a.SetScale, b.SetScale = nil, nil
end)

T.test("nameplates: the target outline draws on from left to right over 0.5 s, and back off; no clipping", function()
    login()
    local a = added("nameplate1")
    local ring = a.outline
    local e = ring.pieces
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(ring:IsShown(), "the outline is up at once")
    T.eq(ring:GetParent(), a, "no clipping window: clipping is costly to draw")
    T.eq(e.TOP:GetNumPoints(), 1, "the top edge grows from its left end")
    T.eq(e.RIGHT:GetAlpha(), 0, "the right end isn't there yet")
    T.eq(e.LEFT:GetAlpha(), 1, "the left end is")
    local full = a.hp:GetWidth()
    local d = DaylightUI.Motion.Driver()
    stub.RunOnUpdate(d, 0.1)
    local w = e.TOP:GetWidth()
    T.truthy(w > 0 and w < full, "part of the way across")
    for _ = 1, 40 do if d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
    T.eq(e.TOP:GetNumPoints(), 2, "then pinned at both ends again, following the bar")
    T.eq(e.RIGHT:GetAlpha(), 1, "the right end in")
    -- Untargeted: it runs back, right to left, then hides.
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(ring:IsShown(), "still there as it runs back")
    stub.RunOnUpdate(d, 0.1)
    w = e.TOP:GetWidth()
    T.truthy(w > 0 and w < full, "part of the way back")
    T.eq(e.RIGHT:GetAlpha(), 0, "the right end gone first")
    -- Targeted again halfway back: it turns round from where it is.
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(e.TOP:GetWidth(), w, 1e-6, "no jump")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    for _ = 1, 60 do if d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
    T.falsy(ring:IsShown(), "gone once it's back")
    T.eq(e.TOP:GetNumPoints(), 2, "and laid out whole for next time")
    DaylightUI.DB.General().motion = false
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(ring:IsShown()); T.eq(e.TOP:GetNumPoints(), 2, "motion off: all at once")
    T.eq(e.RIGHT:GetAlpha(), 1)
    stub.units.target = nil
end)

T.test("nameplates: the target's plate and the others can have their own width, height and scale", function()
    local NP = login(function() stub.units.nameplate3 = { name = "Wolf", hostile = true, reaction = 2 } end)
    local a, b = added("nameplate1"), added("nameplate3")
    local c = stub.nameplates.cfg
    -- Defaults: same width and height as everyone, only the scale differs,
    -- so the look stays exactly as before.
    T.eq(a.hp:GetWidth(), c.width, "no width change by default")
    T.eq(b.hp:GetWidth(), c.width)
    T.eq(b.hp:GetHeight(), c.height)
    DaylightUI:Set("Nameplates", "target.width", 1.5)
    DaylightUI:Set("Nameplates", "target.height", 2)
    DaylightUI:Set("Nameplates", "others.width", 0.5)
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(a.hp:GetWidth(), c.width * 1.5, "the target's own width")
    T.eq(a.hp:GetHeight(), c.height * 2, "and height")
    T.eq(b.hp:GetWidth(), c.width * 0.5, "an other plate's own width")
    T.eq(b.hp:GetHeight(), c.height, "others.height unset: unchanged")
    -- The cast bar and the debuff row line up with the (now wider) bar.
    T.eq(a.cast:GetWidth(), a.hp:GetWidth())
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(a.hp:GetWidth(), c.width, "no target: back to the plain size")
end)

T.test("nameplates: ours comes off a game plate when its unit goes, and a marked one is never reused", function()
    local NP = login()
    local p = added("nameplate1")
    local spares = NP.Manager.Spares()
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(p:GetParent() == plates[1], "off the game's plate")
    T.eq(NP.Manager.Spares(), spares + 1, "back with the spares")
    -- One that became forbidden anyway is left out.
    function p:IsForbidden() return true end
    local q = added("nameplate1")
    T.falsy(q == p, "a fresh one instead")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a plate that makes ours unusable once it's on is given up, and the game's stays", function()
    local NP = login()
    stub.units.nameplate4 = { name = "Guard", hostile = true, reaction = 2 }
    local np = C_NamePlate.GetNamePlateForUnit("nameplate4")
    -- The next spare can't be read once it's on this plate, as the client
    -- does with some plates that don't say they're forbidden.
    local p = NP.Manager.Take()
    function p:GetEffectiveScale() if self:GetParent() == np then error("forbidden") end return 1 end
    NP.Manager.Release(p)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate4")
    T.isnil(NP.Manager.byUnit.nameplate4, "not ours")
    T.eq(np.UnitFrame:GetAlpha(), 1, "the game's plate still showing")
    T.eq(np.UnitFrame:GetParent(), np, "the never-held frame stays on its plate")
    T.truthy(np.UnitFrame:IsVisible(), "the native frame remains visible")
    T.truthy(np.UnitFrame:IsEventRegistered("UNIT_HEALTH"), "its events stay registered")
    T.falsy(NP.Manager.IsHeld(np.UnitFrame), "the rejected attach never claimed it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a plate the game keeps from addons is left alone", function()
    local NP = login()
    stub.units.nameplate3 = { name = "Guard", reaction = 5 }
    local np = C_NamePlate.GetNamePlateForUnit("nameplate3")
    function np:IsForbidden() return true end
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate3")
    T.isnil(NP.Manager.byUnit.nameplate3)
    T.eq(np.UnitFrame:GetAlpha(), 1, "the game's plate untouched")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: cast times are written at once, then every 0.05 s by one shared ticker", function()
    local NP = login()
    stub.units.nameplate3 = { name = "Wolf", hostile = true, reaction = 2 }
    local p, q = added("nameplate1"), added("nameplate3")
    local ticker = NP.Cast.Ticker
    T.falsy(ticker:IsShown(), "nothing casting: nothing runs")
    T.isnil(p.cast:GetScript("OnUpdate"), "no OnUpdate per plate")
    local writes = 0
    for _, c in ipairs({ p.cast, q.cast }) do
        local real = c.time.SetFormattedText
        c.time.SetFormattedText = function(self, ...) writes = writes + 1; return real(self, ...) end
    end
    -- Time left on each cast, moved by hand between ticks.
    local left = 2
    local function counting() return { GetRemainingDuration = function() return left end } end
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = counting() }
    stub.units.nameplate3.cast = { name = "Howl", texture = 1, notInterruptible = false, duration = counting() }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate3")
    T.eq(writes, 2, "each new cast writes its time at once")
    T.truthy(ticker:IsShown(), "the ticker runs while something casts")
    local tick = ticker:GetScript("OnUpdate")
    tick(ticker, 0.016); tick(ticker, 0.016)
    T.eq(writes, 2, "not again within 0.05 s")
    left = 1.9
    tick(ticker, 0.03)
    T.eq(writes, 4, "then every casting plate, once")
    T.eq(stub.Text(p.cast.time), "1.9")
    -- The text shows tenths and the ticker runs twice a tenth: a tenth that
    -- didn't change isn't written again.
    left = 1.88
    tick(ticker, 0.06)
    T.eq(writes, 4, "still 1.9: nothing written")
    left = 1.84
    tick(ticker, 0.06)
    T.eq(writes, 6, "1.8: written")
    T.eq(stub.Text(p.cast.time), "1.8")
    stub.units.nameplate1.cast, stub.units.nameplate3.cast = nil, nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate1")
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate3")
    tick(ticker, 0.06)
    T.falsy(ticker:IsShown(), "nothing casting: it stops")
    T.eq(NP.Cast.TIME_EVERY, 0.05)
end)

T.test("nameplates: the cast time sits inside the bar's angled end", function()
    local NP = login()
    local p = added("nameplate1")
    local c, g = p.cast, p.cast.body.geo
    T.truthy(g and g.cutBottom > 0, "the cast bar is angled")
    local _, _, _, x = c.time:GetPoint(1)
    local slantAtTextBottom = g.cutTop + g.lean * (0.5 + NP.Cast.TEXT * 0.5)
    T.truthy(-x >= slantAtTextBottom + c.body.T, "the time's right edge is in from the slant at its bottom")
end)

T.test("nameplates: a cast shows steady, whatever the interruptible flag says", function()
    login()
    local p = added("nameplate1")
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local c = p.cast
    T.truthy(c:IsShown())
    T.eq(c.text.__text, "Fireball")
    T.eq(c.pulse, nil, "nothing to flash with")
    T.eq(c.light:GetAlpha(), 0, "the fill unlit")
    stub.units.nameplate1.cast.notInterruptible = stub.Secret(true)
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(c.light:GetAlpha(), 0, "a secret flag: still unlit")
    T.falsy(c.light.__vertexFromBoolean, "and never asked")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
    T.eq(c.text.__text, INTERRUPTED or "Interrupted")
    stub.units.nameplate1.cast = nil
    stub.RunTimers()
    T.truthy(c:IsShown(), "fading out")
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 30 do stub.RunOnUpdate(d, 1 / 60) end
    T.falsy(c:IsShown(), "then gone")
end)

T.test("nameplates: the name sits above the bar; the cast bar is attached under it", function()
    login()
    local p = added("nameplate1")
    local point, rel, relPoint = p.name:GetPoint(1)
    T.eq(point, "BOTTOM"); T.eq(rel, p.hp); T.eq(relPoint, "TOP", "the name above the bar")
    local _, crel, crelPoint = p.cast:GetPoint(1)
    T.eq(crel, p.hp); T.eq(crelPoint, "TOPLEFT", "the cast bar hangs from the bar")
    T.eq(select(5, p.cast:GetPoint(1)), -(p.hp:GetHeight() + stub.nameplates.Cast.GAP), "under it, a small gap between")
    local g = p.cast.body.geo
    T.truthy(g.angled, "carrying the bar's angled end on")
    local cut, hh = p.hpCut, p.hp:GetHeight()
    T.near(g.cutTop, cut * (hh + stub.nameplates.Cast.GAP) / hh, 1e-6, "the line at its top: where the bar's line has got to")
    T.near(g.cutBottom - g.cutTop, cut * p.cast:GetHeight() / hh, 1e-6, "and on down at the same angle")
    -- Its interrupt highlight is flat light on its own fill, in its shape.
    local light = p.cast.light
    T.eq(select(2, light:GetPoint(1)), p.cast.bar:GetStatusBarTexture(), "on the fill, no lines round it")
    T.eq(light.__texture, "Interface\\Buttons\\WHITE8x8", "flat, not the shaded bar texture")
    T.truthy(light.__masks and #light.__masks == 1, "cut by the fill's angled edge (which is also the bar's end)")
end)

T.test("nameplates: the spell icon is off by default; on, it sits left of the cast bar", function()
    login()
    local p = added("nameplate1")
    local c = p.cast
    T.falsy(c.iconBox:IsShown(), "off by default")
    T.eq(select(2, c.bar:GetPoint(1)), c, "the bar takes the whole cast bar")
    DaylightUI:Set("Nameplates", "castIcon", true)
    stub.RunTimers()
    T.truthy(c.iconBox:IsShown())
    local point, rel, relPoint = c.iconBox:GetPoint(1)
    T.eq(point, "TOPRIGHT"); T.eq(rel, c); T.eq(relPoint, "TOPLEFT", "outside, left of the bar")
end)

T.test("nameplates: your target's plate wears the accent", function()
    login()
    DaylightUI:Set("general", "accent", "daylight")
    local p = added("nameplate1")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(p.outline:IsShown(), "outlined")
    T.near(p.outline.pieces.TOP.__vertex[1], 0.72, 1e-3, "in the Daylight accent")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(p.outline:IsShown())
end)

T.test("nameplates: the outline light runs round your target's outline when picked", function()
    login()
    local p = added("nameplate1")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(p.outline.glowDriver, nil, "off by default: nothing made")
    DaylightUI:Set("Nameplates", "targetLight", "circle")
    stub.RunTimers()
    local ring = p.outline
    T.truthy(ring.glowDriver and ring.glowDriver:IsShown(), "the lights run on the target")
    T.eq(ring.glowFrame, p.hp, "round the health bar")
    T.near(ring.glowCut, p.ends.rB, 1e-6, "following its angled end")
    -- Walk a light round: it stays on the outline, leaning in along the angled end.
    local dot = ring.glowDots[1]
    local W = DaylightUI.Widgets
    local w, h = p.hp:GetWidth(), p.hp:GetHeight()
    local seen = {}
    for _ = 1, 40 do
        ring.glowDriver.__scripts.OnUpdate(ring.glowDriver, W.GLOW.lap / 40)
        local _, rel, _, x, y = dot:GetPoint(1)
        T.eq(rel, p.hp)
        T.truthy(x >= -3 and x <= w + 3 and y <= 3 and y >= -h - 3, "on the outline")
        seen[#seen + 1] = x
    end
    T.truthy(math.max(unpack(seen)) > w - 2, "reaches the right end")
    T.near(ring.glowSize, h * 0.9, 1e-6, "lights sized by the bar's height")
    -- Untargeted: the lights go with the outline.
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    for _ = 1, 5 do stub.RunOnUpdate(DaylightUI.Motion.Driver(), 0.1) end
    T.eq(ring.glowDriver:IsShown(), false, "gone with the target")
    -- Only with the outline style.
    stub.units.target = stub.units.nameplate1
    DaylightUI:Set("Nameplates", "targetStyle", "glow")
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(ring.glowDriver:IsShown(), false, "not with the glow style")
    stub.units.target = nil
end)

T.test("nameplates: the target outline's corners follow the border's rounding", function()
    login()
    local p = added("nameplate1")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local e = p.outline.pieces
    local R = p.body.radius
    T.truthy(R > 0, "the plate's border is rounded")
    T.truthy(p.outline.round.TOPLEFT, "the square end's corners curve")
    T.eq(p.body.layers.band.TOPLEFT.__wrap, "CLAMP", "the corner art never blends across its edges")
    T.eq(p.body.fillet.TOPLEFT.__wrap, "CLAMP", "nor do its caps")
    T.truthy(e.TOPLEFT:GetWidth() > e.LEFT:GetWidth(), "wider than the line, round the curve")
    T.falsy(e.TOPLEFT.__texture == e.LEFT.__texture, "a curved piece, not the plain line")
    T.falsy(p.outline.round.TOPRIGHT, "the angled end stays sharp")
    T.eq(select(5, e.TOP:GetPoint(1)), 0, "the top starts at the bar's top")
    T.truthy(select(4, e.TOP:GetPoint(1)) > 0, "past the corner")
    T.truthy(select(4, e.TOP:GetPoint(1)) < R, "a little inside the curve, so no step where they meet")
    -- Square corners in the look settings: square outline corners again.
    DaylightUI:Set("general", "cornerPx", 0)
    stub.RunTimers()
    T.falsy(p.outline.round.TOPLEFT, "follows a new corner rounding")
    T.eq(e.TOPLEFT.__texture, e.LEFT.__texture, "back to the plain line")
    stub.units.target = nil
end)

T.test("nameplates: a soft gleam rides the front of the outline as it draws on, then goes", function()
    login()
    local a = added("nameplate1")
    local gl = a.outline.gleams
    T.truthy(gl and gl.TOP and gl.BOTTOM, "a gleam per edge")
    T.falsy(gl.TOP.blob:IsShown(), "none at rest")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local d = DaylightUI.Motion.Driver()
    stub.RunOnUpdate(d, 0.15)
    T.truthy(gl.TOP.blob:IsShown() and gl.BOTTOM.blob:IsShown(), "riding the edges mid-sweep")
    T.eq(select(2, gl.TOP.blob:GetPoint(1)), a.outline.pieces.TOP, "on the top edge's front")
    T.eq(select(3, gl.TOP.blob:GetPoint(1)), "RIGHT")
    T.truthy(gl.TOP.blob:GetAlpha() > 0.5, "bright while it travels")
    T.eq(gl.TOP.blob.__blend, "ADD", "light, added")
    for _ = 1, 60 do if d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
    T.falsy(gl.TOP.blob:IsShown(), "gone once the outline is whole")
    T.falsy(gl.TOP.tail:IsShown())
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    for _ = 1, 60 do if d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
    DaylightUI.DB.General().motion = false
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(gl.TOP.blob:IsShown(), "motion off: no sweep, no gleam")
    stub.units.target = nil
end)

T.test("nameplates: a target mark's right end draws on only once the sweep reaches it, and ends whole", function()
    login()
    local p = added("nameplate1")
    local Plate = stub.nameplates.Plate
    local w = p.hp:GetWidth()
    T.truthy(w > 0, "a bar to sweep across")
    local radius = p.body.radius
    -- cuts: how far in the right end sits at the top and bottom. The glow has square corners.
    for _, case in ipairs({ { p.glow, 12, 0, 10 }, { p.glow, 12, 0, 0 }, { p.outline, 2, 0, 10, radius }, { p.outline, 2, 0, 0, radius } }) do
        local ring, depth, topCut, bottomCut, r = case[1], case[2], case[3], case[4], case[5]
        Plate.LayoutRing(ring, p.hp, depth, topCut, bottomCut, r)
        -- A corner's curve starts this far in: only a square outline end has one.
        local bend = bottomCut == 0 and r or 0
        local e, g = ring.pieces, ring.edges
        local whole = {}
        for _, key in ipairs({ "TOPRIGHT", "BOTTOMRIGHT", "RIGHT" }) do
            whole[key] = { w = e[key]:GetWidth(), tc = { e[key]:GetTexCoord() } }
        end
        local function drawn(tex) return tex:GetAlpha() > 0 and tex:GetWidth() > 0.01 end
        local last = 0
        for i = 0, 100 do
            Plate.WipeStep(ring, i / 100)
            -- Short of the corner's start, nothing of the right end shows.
            local topAt = g.topStart + e.TOP:GetWidth()
            local bottomAt = g.bottomStart + e.BOTTOM:GetWidth()
            if topAt < w - topCut - bend - 0.01 then T.falsy(drawn(e.TOPRIGHT), "top corner early at " .. i) end
            if bottomAt < w - bottomCut - bend - 0.01 then T.falsy(drawn(e.BOTTOMRIGHT), "bottom corner early at " .. i) end
            if topAt < w - topCut - bend - 0.01 then T.falsy(drawn(e.RIGHT), "right side early at " .. i) end
            T.truthy(e.TOPRIGHT:GetWidth() >= last - 1e-6, "it only grows")
            last = e.TOPRIGHT:GetWidth()
        end
        for key, was in pairs(whole) do
            T.near(e[key]:GetWidth(), was.w, 1e-6, key .. " at its full width")
            T.eq(e[key]:GetAlpha(), 1, key .. " at full strength")
            local tc = { e[key]:GetTexCoord() }
            if #was.tc == 4 then
                for n = 1, 4 do T.near(tc[n], was.tc[n], 1e-6, key .. " with its art whole") end
            end
        end
        Plate.WipeStep(ring, 1)
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the target can be marked with an outline, a glow or nothing, in a chosen color", function()
    login()
    local p = added("nameplate1")
    stub.units.target = stub.units.nameplate1
    DaylightUI:Set("Nameplates", "targetAccent", false)
    DaylightUI:Set("Nameplates", "targetOutline", { 1, 0.8, 0.25 })
    stub.RunTimers()
    T.near(p.outline.pieces.RIGHT.__vertex[2], 0.8, 1e-6, "a gold outline")
    T.falsy(p.glow:IsShown())
    DaylightUI:Set("Nameplates", "targetStyle", "glow")
    DaylightUI:Set("Nameplates", "targetGlow", { 0.3, 0.6, 1 })
    stub.RunTimers()
    T.falsy(p.outline:IsShown(), "no outline")
    T.truthy(p.glow:IsShown(), "a glow")
    T.near(p.glow.pieces.TOP.__vertex[3], 1, 1e-6, "in blue")
    T.eq(p.glow.pieces.TOP.__texture, stub.nameplates.Plate.GLOW, "a soft glow, not a shadow")
    T.eq(select(2, p.glow.pieces.TOP:GetPoint(1)), p.hp, "spreading out from the bar's edge")
    DaylightUI:Set("Nameplates", "targetStyle", "none")
    stub.RunTimers()
    T.falsy(p.outline:IsShown())
    T.falsy(p.glow:IsShown(), "nothing")
    -- Both follow the angled end: the right side leans with the cut.
    local lean = p.glow.pieces.RIGHT.__vertexOffsets
    T.truthy(lean and lean[2] and lean[2][1] < 0, "the glow's right side leans in at the bottom")
    stub.units.target = nil
end)

T.test("nameplates: threat colors are off until you turn them on", function()
    local NP = login(function() stub.role = "TANK" end)
    T.eq(NP.DEFAULTS.threat, false, "off as shipped")
    DaylightUI:Set("Nameplates", "threat", false)
    stub.RunTimers()
    local p = added("nameplate1")
    stub.inGroup = true
    local normal = fillRed(p)
    stub.units.nameplate1.threatList = { player = { status = 3, scaled = 100, raw = 0, value = 0 } }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), normal, 1e-6, "no threat color")
    T.isnil(p.threatState)
    stub.inGroup = false
    stub.role = nil
end)

T.test("nameplates: threat colors the bar in a group", function()
    login()
    local p = added("nameplate1")
    stub.inGroup = true
    local real = _G.UnitThreatSituation
    _G.UnitThreatSituation = function() return 3 end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), DaylightUI.Style.Soften(0.92, 0.2, 0.18), 1e-6, "you have it: red")
    stub.role = "TANK"
    stub.FireEvent("PLAYER_ROLES_ASSIGNED")   -- the game says so when a role changes
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    stub.role = nil
    _G.UnitThreatSituation = real
    T.near(fillRed(p), DaylightUI.Style.Soften(0.92, 0.2, 0.18), 1e-6, "a tank holding it: red")
end)

-- Threat on a plate's mob, per the game's two answers (stub threatList).
local function threatOn(unit, status, scaled)
    stub.units[unit].threatList = { player = { status = status, scaled = scaled or 0, raw = 0, value = 0 } }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", unit)
end

T.test("nameplates: threat for damage and healers: yellow on someone else, orange close to pulling, red once it's on you, never solo", function()
    login(function() stub.role = "DAMAGER" end)
    local p = added("nameplate1")
    local S = DaylightUI.Style
    local normal = fillRed(p)
    stub.inGroup = false
    threatOn("nameplate1", 3, 100)
    T.near(fillRed(p), normal, 1e-6, "solo: every mob you fight is on you, no color")
    stub.inGroup = true
    threatOn("nameplate1", 0, 40)
    T.near(fillRed(p), S.Soften(0.98, 0.84, 0.26), 1e-6, "well below the tank: yellow")
    stub.units.nameplate1.threatList = nil
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), normal, 1e-6, "not on its list: normal")
    threatOn("nameplate1", 0, 85)
    T.near(fillRed(p), S.Soften(1.0, 0.55, 0.12), 1e-6, "most of the way to the pull line: orange")
    threatOn("nameplate1", 1, 95)
    T.near(fillRed(p), S.Soften(1.0, 0.55, 0.12), 1e-6, "above the tank: orange")
    threatOn("nameplate1", 2, 100)
    T.near(fillRed(p), S.Soften(0.92, 0.2, 0.18), 1e-6, "it's on you: red")
    stub.inGroup = false
end)

T.test("nameplates: enemy players and their pets keep their colors in a battleground, never threat's", function()
    login(function()
        stub.role = "DAMAGER"
        stub.units.nameplate4 = { name = "Tommy Ashbringer", isPlayer = true, hostile = true, class = "PALADIN",
                                  reaction = 2, health = 70, maxHealth = 100 }
        stub.units.nameplate5 = { name = "Wolf", controlled = true, hostile = true, reaction = 2, health = 70, maxHealth = 100 }
    end)
    DaylightUI:Set("Nameplates", "threatPct", true)
    stub.RunTimers()
    stub.inGroup = true   -- a battleground puts you in a raid
    local enemy, pet = added("nameplate4"), added("nameplate5")
    local classColor, petColor = fillRed(enemy), fillRed(pet)
    -- The game still answers threat for them mid-fight: on you, and on someone else.
    for _, status in ipairs({ 3, 0, 1 }) do
        threatOn("nameplate4", status, 100)
        threatOn("nameplate5", status, 100)
        T.near(fillRed(enemy), classColor, 1e-6, "status " .. status .. ": the enemy player keeps the class color")
        T.isnil(enemy.threatState, "no threat state on a player")
        T.falsy(enemy.threatPct:IsShown(), "no threat % on a player")
        T.near(fillRed(pet), petColor, 1e-6, "status " .. status .. ": their pet keeps its color")
        T.isnil(pet.threatState)
    end
    DaylightUI:Set("Nameplates", "threatSolo", true)
    stub.inGroup = false
    stub.RunTimers()
    threatOn("nameplate4", 3, 100)
    T.near(fillRed(enemy), classColor, 1e-6, "solo world PvP: attacking you, still the class color")
    -- A mob in the same fight still shows threat.
    stub.inGroup = true
    local mob = added("nameplate1")
    threatOn("nameplate1", 0, 40)
    T.eq(mob.threatState, "lost", "a mob keeps its threat color")
    stub.inGroup = false
    stub.role = nil
end)

T.test("nameplates: threat colors when solo: a mob on you turns red, the rest stay normal, no pulse", function()
    login(function() stub.role = "DAMAGER" end)
    local p = added("nameplate1")
    local S = DaylightUI.Style
    local normal = fillRed(p)
    stub.inGroup = false
    threatOn("nameplate1", 3, 100)
    T.near(fillRed(p), normal, 1e-6, "switch off: solo stays normal")
    DaylightUI:Set("Nameplates", "threatSolo", true)
    stub.RunTimers()
    threatOn("nameplate1", 3, 100)
    T.near(fillRed(p), S.Soften(0.92, 0.2, 0.18), 1e-6, "attacking you: red")
    T.isnil(stub.nameplates.Plate.ThreatBreath("aggro"), "solo never breathes")
    threatOn("nameplate1", 0, 40)
    T.near(fillRed(p), normal, 1e-6, "not on you: normal, never yellow")
    stub.units.nameplate1.threatList = nil
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), normal, 1e-6, "not fighting: normal")
    stub.role = nil
end)

T.test("nameplates: names can be hidden on enemy and friendly plates separately", function()
    login()
    local set = function(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
    set("friendly.enabled", true)
    local e, f = added("nameplate1"), added("nameplate2")
    T.truthy(e.name:IsShown(), "enemy name shown by default")
    T.truthy(f.name:IsShown(), "friendly name shown by default")
    set("showName", false)
    T.falsy(e.name:IsShown(), "enemy name hidden")
    T.truthy(f.name:IsShown(), "friendly name untouched")
    set("friendly.showName", false)
    T.falsy(f.name:IsShown(), "friendly name hidden")
    set("friendly.enabled", false)
    T.truthy(f.name:IsShown(), "a name-only plate keeps its name")
end)

T.test("nameplates: with names off, the guild or job line under them goes too", function()
    login(function()
        _G.GetGuildInfo = function(u) if u == "nameplate4" or u == "nameplate2" then return "Something Else" end end
        stub.units.nameplate4 = { name = "Tommy Ashbringer", isPlayer = true, hostile = true, class = "PALADIN",
                                  reaction = 2, health = 70, maxHealth = 100 }
        stub.units.nameplate5 = { name = "Rand Rhobart", hostile = true, reaction = 2, health = 70, maxHealth = 100 }
        stub.tooltips = { nameplate5 = { lines = { { leftText = "Rand Rhobart" }, { leftText = "Skinner" }, { leftText = "Level 13" } } } }
    end)
    local set = function(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
    set("friendly.enabled", true)
    local enemy, mob, friend = added("nameplate4"), added("nameplate5"), added("nameplate2")
    T.truthy(enemy.sub:IsShown(), "an enemy player's guild under the name")
    T.truthy(mob.sub:IsShown(), "a mob's job under the name")
    set("showName", false)
    T.falsy(enemy.name:IsShown(), "the enemy player's name hidden")
    T.falsy(enemy.sub:IsShown(), "and the guild line with it, as on a mob")
    T.falsy(mob.sub:IsShown(), "a mob's job line goes too")
    T.truthy(friend.sub:IsShown(), "friendly plates keep theirs")
    set("friendly.showName", false)
    T.falsy(friend.sub:IsShown(), "a friendly plate's guild goes with its name")
    set("friendly.enabled", false)
    T.truthy(friend.name:IsShown(), "a name-only plate keeps its name")
    T.truthy(friend.sub:IsShown(), "and its guild line")
    set("showName", true)
    T.truthy(enemy.sub:IsShown(), "back on: the guild line returns")
    stub.tooltips = nil
    _G.GetGuildInfo = nil
end)

T.test("nameplates: alone with a pet, threat colors the bar as in a group", function()
    login(function() stub.role = "DAMAGER" end)
    local p = added("nameplate1")
    local S = DaylightUI.Style
    local normal = fillRed(p)
    stub.inGroup = false
    stub.units.pet = { name = "Spot", class = "WARRIOR" }
    threatOn("nameplate1", 0, 40)
    T.near(fillRed(p), S.Soften(0.98, 0.84, 0.26), 1e-6, "the pet holds it: yellow")
    threatOn("nameplate1", 1, 95)
    T.near(fillRed(p), S.Soften(1.0, 0.55, 0.12), 1e-6, "about to take it from the pet: orange")
    threatOn("nameplate1", 2, 100)
    T.near(fillRed(p), S.Soften(0.92, 0.2, 0.18), 1e-6, "it's on you: red")
    -- The pet leaves: back to solo at once, with no threat event to say so.
    stub.units.pet = nil
    stub.FireEvent("UNIT_PET", "player")
    stub.RunTimers()
    T.near(fillRed(p), normal, 1e-6, "no pet: no color")
end)

T.test("nameplates: a tank sees what they hold in red, loose adds in yellow", function()
    login(function() stub.role = "TANK" end)
    local p = added("nameplate1")
    local S = DaylightUI.Style
    stub.inGroup = true
    stub.FireEvent("PLAYER_ROLES_ASSIGNED")
    threatOn("nameplate1", 3, 100)
    T.near(fillRed(p), S.Soften(0.92, 0.2, 0.18), 1e-6, "held: red")
    threatOn("nameplate1", 2, 100)
    T.near(fillRed(p), S.Soften(1.0, 0.55, 0.12), 1e-6, "slipping: orange")
    threatOn("nameplate1", 0, 60)
    T.near(fillRed(p), S.Soften(0.98, 0.84, 0.26), 1e-6, "on someone else: yellow")
    stub.inGroup = false
    stub.role = nil
end)

-- Roles per unit for the other-tank tests: you're the tank, the others say their own.
local function rolesPerUnit(me)
    _G.UnitGroupRolesAssigned = function(u)
        if u == "player" then return me or "TANK" end
        local x = stub.units[u]
        return (x and x.role) or "NONE"
    end
end

T.test("nameplates: a tank sees a mob another tank holds in its own color, not as a loose add", function()
    login(function() stub.role = "TANK" end)
    rolesPerUnit("TANK")
    stub.units.party1 = { name = "Brick", isPlayer = true, class = "WARRIOR", role = "TANK" }
    stub.units.party2 = { name = "Zap", isPlayer = true, class = "MAGE", role = "DAMAGER" }
    stub.SetGroup(true, false, 3)
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    local p = added("nameplate1")
    local S = DaylightUI.Style
    local list = function(who, status)
        stub.units.nameplate1.threatList = { player = { status = 0, scaled = 40, raw = 0, value = 0 },
                                             [who] = { status = status, scaled = 100, raw = 100, value = 0 } }
        stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    end
    list("party1", 3)
    T.near(fillRed(p), S.Soften(0.19, 0.76, 0.81), 1e-6, "the other tank has it: teal")
    T.eq(p.threatState, "offtank")
    T.falsy(p.threatLight:IsShown(), "held by a tank: calm, no pulse")
    list("party2", 3)
    T.near(fillRed(p), S.Soften(0.98, 0.84, 0.26), 1e-6, "the mage has it: still yellow")
    list("party1", 3)
    stub.units.nameplate1.threatList.player = { status = 3, scaled = 100, raw = 100, value = 0 }
    stub.units.nameplate1.threatList.party1.status = 0
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), S.Soften(0.92, 0.2, 0.18), 1e-6, "taunted back: red")
    -- The other tank drops their role with nothing else changing: the plate follows.
    list("party1", 3)
    stub.units.party1.role = "DAMAGER"
    stub.FireEvent("PLAYER_ROLES_ASSIGNED"); stub.RunTimers()
    T.near(fillRed(p), S.Soften(0.98, 0.84, 0.26), 1e-6, "no longer a tank: yellow")
    stub.SetGroup(false, false, 0)
    stub.role = nil
end)

T.test("nameplates: in a raid the main tank counts as a tank, and you never count as your own other tank", function()
    login(function() stub.role = "TANK" end)
    rolesPerUnit("TANK")
    stub.units.raid1 = stub.units.player
    stub.units.raid2 = { name = "Brick", isPlayer = true, class = "WARRIOR", duty = "MAINTANK" }
    stub.units.raid3 = { name = "Zap", isPlayer = true, class = "MAGE", role = "DAMAGER" }
    stub.SetGroup(true, true, 3)
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    local p = added("nameplate1")
    local S = DaylightUI.Style
    stub.units.nameplate1.threatList = { player = { status = 0, scaled = 40, raw = 0, value = 0 },
                                         raid1 = { status = 0, scaled = 40, raw = 0, value = 0 },
                                         raid2 = { status = 3, scaled = 100, raw = 100, value = 0 } }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), S.Soften(0.19, 0.76, 0.81), 1e-6, "the main tank has it: teal")
    stub.units.nameplate1.threatList.raid2.status = 0
    stub.units.nameplate1.threatList.raid3 = { status = 3, scaled = 100, raw = 100, value = 0 }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), S.Soften(0.98, 0.84, 0.26), 1e-6, "a mage has it: yellow")
    stub.SetGroup(false, false, 0)
    stub.role = nil
end)

T.test("nameplates: damage and healers see no other-tank color", function()
    login(function() stub.role = "DAMAGER" end)
    rolesPerUnit("DAMAGER")
    stub.units.party1 = { name = "Brick", isPlayer = true, class = "WARRIOR", role = "TANK" }
    stub.SetGroup(true, false, 2)
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    local p = added("nameplate1")
    stub.units.nameplate1.threatList = { player = { status = 0, scaled = 40, raw = 0, value = 0 },
                                         party1 = { status = 3, scaled = 100, raw = 100, value = 0 } }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), DaylightUI.Style.Soften(0.98, 0.84, 0.26), 1e-6, "on the tank: yellow, as always")
    stub.SetGroup(false, false, 0)
    stub.role = nil
end)

T.test("nameplates: the other tank's color is a setting, and a pair with the gradient style", function()
    local NP = login(function() stub.role = "TANK" end)
    rolesPerUnit("TANK")
    stub.units.party1 = { name = "Brick", isPlayer = true, class = "WARRIOR", role = "TANK" }
    stub.SetGroup(true, false, 2)
    stub.FireEvent("GROUP_ROSTER_UPDATE"); stub.RunTimers()
    local p = added("nameplate1")
    DaylightUI:Set("Nameplates", "threatOffTank", { 0.5, 0, 1 })
    stub.units.nameplate1.threatList = { player = { status = 0, scaled = 40, raw = 0, value = 0 },
                                         party1 = { status = 3, scaled = 100, raw = 100, value = 0 } }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(fillRed(p), DaylightUI.Style.Soften(0.5, 0, 1), 1e-6, "your color")
    T.eq(NP.Plate.THREAT_PAIR.offtank, "THREAT_OFFTANK")
    T.truthy(DaylightUI.Gradients.Colors("THREAT_OFFTANK"), "its gradient is on the Gradients page")
    stub.SetGroup(false, false, 0)
    stub.role = nil
end)

T.test("nameplates: only the threat state that needs you breathes", function()
    local NP = login(function() stub.role = "DAMAGER" end)
    local p = added("nameplate1")
    local P = NP.Plate
    stub.inGroup = true
    threatOn("nameplate1", 0, 40)
    T.falsy(p.threatLight:IsShown(), "damage, on someone else: calm")
    threatOn("nameplate1", 3, 100)
    T.eq(p.threatPulseTime, P.THREAT_PULSE.aggro, "damage, on you: it breathes")
    threatOn("nameplate1", 0, 85)
    T.eq(p.threatPulseTime, P.THREAT_PULSE.warn, "close to pulling: quicker")
    stub.role = "TANK"
    stub.FireEvent("PLAYER_ROLES_ASSIGNED")
    threatOn("nameplate1", 3, 100)
    T.falsy(p.threatLight:IsShown(), "tank, holding it: calm")
    threatOn("nameplate1", 0, 60)
    T.eq(p.threatPulseTime, P.THREAT_PULSE.aggro, "tank, lost it: it breathes")
    stub.inGroup = false
    stub.role = nil
end)

T.test("nameplates: threat can be a two-color gradient, the Gradients page's pairs", function()
    local NP = login(function() stub.role = "DAMAGER" end)
    local DUI = DaylightUI
    local G = DUI.Gradients
    local p = added("nameplate1")
    stub.inGroup = true
    DUI:Set("Nameplates", "healthColor", "class")
    DUI:Set("Nameplates", "threatFill", "pair")
    DUI:Set("Nameplates", "threatBorder", true)
    stub.RunTimers()
    threatOn("nameplate1", 3, 100)
    local fill = p.health:GetStatusBarTexture()
    local lo, hi = G.Colors("THREAT_ON")
    T.truthy(fill.__gradient, "a gradient, on a bar that's one color otherwise")
    T.near(fill.__gradient[2].r, lo.r, 1e-6, "its dark end")
    T.near(fill.__gradient[3].r, hi.r, 1e-6, "its light end")
    local _, light = G.RGB("THREAT_ON")
    T.eq(p.threatNow, light, "border and glow take the light end")
    threatOn("nameplate1", 0, 40)
    lo = G.Colors("THREAT_LOST")
    T.near(fill.__gradient[2].r, lo.r, 1e-6, "not attacking you: its own pair")
    T.eq(p.threatState, "lost")
    -- A changed pair reaches the plate.
    G.SetPair("THREAT_LOST", { 0, 0, 1 }, { 0, 1, 1 })
    stub.RunTimers()
    T.near(fill.__gradient[2].b, (G.Colors("THREAT_LOST")).b, 1e-6, "your pair")
    T.truthy(fill.__gradient[2].b > fill.__gradient[2].r, "blue now")
    G.ResetAll()
    DUI:Set("Nameplates", "threatFill", "plain")
    DUI:Set("Nameplates", "threatBorder", false)
    DUI:Set("Nameplates", "healthColor", "classGradient")
    stub.RunTimers()
    stub.inGroup = false
    stub.role = nil
end)

T.test("nameplates: on a boss the threat numbers are secret; the plate reads only the plain state", function()
    login(function() stub.role = "DAMAGER" end)
    local p = added("nameplate1")
    stub.inGroup = true
    stub.units.nameplate1.boss = true
    stub.EnterCombat()
    T.truthy(C_Secrets.ShouldUnitThreatValuesBeSecret("player", "nameplate1"), "the game says the numbers are hidden")
    T.falsy(C_Secrets.ShouldUnitThreatStateBeSecret("player", "nameplate1"), "but not your state")
    threatOn("nameplate1", 0, 85)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.near(fillRed(p), DaylightUI.Style.Soften(0.98, 0.84, 0.26), 1e-6, "no plain percent to go on: on someone else")
    threatOn("nameplate1", 2, 100)
    T.near(fillRed(p), DaylightUI.Style.Soften(0.92, 0.2, 0.18), 1e-6, "the state still says it's on you")
    stub.LeaveCombat()
    stub.inGroup = false
end)

T.test("nameplates: the threat % shows your threat by the bar in a group, colored only when the mob needs you", function()
    local NP = login(function() stub.role = "DAMAGER" end)
    T.eq(NP.DEFAULTS.threatPct, false, "off as shipped")
    DaylightUI:Set("Nameplates", "threat", false)       -- its own switch, so no threat colors are needed
    DaylightUI:Set("Nameplates", "threatPct", true)
    stub.RunTimers()
    local p = added("nameplate1")
    local fs, INK = p.threatPct, DaylightUI.Style.INK
    stub.inGroup = false
    threatOn("nameplate1", 3, 100)
    T.falsy(fs:IsShown(), "solo: no number")
    stub.inGroup = true
    threatOn("nameplate1", 0, 40)
    T.truthy(fs:IsShown(), "in a group: shown")
    T.eq(fs:GetText(), "40%")
    T.near(select(1, fs:GetTextColor()), INK.VALUE[1], 1e-6, "on someone else: calm white")
    threatOn("nameplate1", 0, 85)
    T.eq(fs:GetText(), "85%")
    T.near(select(2, fs:GetTextColor()), 0.55, 1e-6, "close to pulling: orange")
    threatOn("nameplate1", 2, 100)
    T.near(select(2, fs:GetTextColor()), 0.2, 1e-6, "on you: red")
    stub.units.nameplate1.threatList = nil
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.falsy(fs:IsShown(), "off its list: gone")
    -- A boss: the number comes secret and is written whole, never compared.
    stub.units.nameplate1.boss = true
    stub.EnterCombat()
    threatOn("nameplate1", 0, 85)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(fs:IsShown(), "a secret number still shows")
    stub.LeaveCombat()
    stub.units.nameplate1.boss = nil
    -- Off again: hidden.
    DaylightUI:Set("Nameplates", "threatPct", false)
    stub.RunTimers()
    T.falsy(fs:IsShown(), "switched off")
    stub.inGroup = false
    stub.role = nil
end)

T.test("nameplates: threat can show on the border or as a glow instead of (or with) the bar", function()
    local NP = login()
    local p = added("nameplate1")
    local S = DaylightUI.Style
    stub.inGroup = true
    local real = _G.UnitThreatSituation
    _G.UnitThreatSituation = function() return 3 end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    -- Default: the bar only, as it always worked.
    T.near(fillRed(p), S.Soften(0.92, 0.2, 0.18), 1e-6, "on the bar by default")
    T.isnil(p.body.borderColor, "not the border")
    T.falsy(p.threatGlow:IsShown(), "no glow")
    DaylightUI:Set("Nameplates", "threatBar", false)
    DaylightUI:Set("Nameplates", "threatBorder", true)
    DaylightUI:Set("Nameplates", "threatGlow", true)
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.near(fillRed(p), S.ReactionColor(2), 1e-6, "the bar off: back to normal")
    T.rgb(p.body.borderColor, { 0.92, 0.2, 0.18 }, "the border, on")
    T.near(p.body.layers.outline.mid.__vertex[1], 0.92, 1e-6, "painted on the outline")
    T.near(p.body.layers.band.mid.__vertex[1], 0.92 * NP.Plate.THREAT_BAND_DIM, 1e-6, "and the band, dimmed")
    T.truthy(p.threatGlow:IsShown(), "and a glow")
    T.near(p.threatGlow.pieces.TOP.__vertex[1], 0.92, 1e-6, "in the threat color")
    -- Threat gone: both let go.
    _G.UnitThreatSituation = function() return nil end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.isnil(p.body.borderColor, "border back to normal")
    T.near(p.body.layers.band.mid.__vertex[1], S.BAND[1], 1e-6, "the band's own color again")
    T.falsy(p.threatGlow:IsShown(), "glow gone")
    _G.UnitThreatSituation = real
end)

T.test("nameplates: threat breathes (its own switch): a light on the fill, faster when it's about to switch", function()
    local NP = login()
    local p = added("nameplate1")
    stub.inGroup = true
    local P = NP.Plate
    local real = _G.UnitThreatSituation
    _G.UnitThreatSituation = function() return 3 end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.truthy(p.threatLight:IsShown(), "on by default: a light over the fill")
    T.truthy(p.threatPulse:IsPlaying(), "breathing")
    T.near(p.threatLight.__vertex[1], 0.92, 1e-6, "in the threat color")
    T.eq(p.threatPulseTime, P.THREAT_PULSE.aggro, "aggro: the slow breath")
    -- About to switch (tank losing it): a faster breath.
    local tank = DaylightUI.Threat.IsTank
    DaylightUI.Threat.IsTank = function() return true end
    _G.UnitThreatSituation = function() return 2 end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.eq(p.threatPulseTime, P.THREAT_PULSE.warn, "warn: quicker")
    T.truthy(P.THREAT_PULSE.warn < P.THREAT_PULSE.aggro)
    DaylightUI.Threat.IsTank = tank
    -- The glow, when on, breathes too.
    DaylightUI:Set("Nameplates", "threatGlow", true)
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.truthy(p.threatGlowPulse:IsPlaying(), "the glow breathes")
    -- Its own switch.
    DaylightUI:Set("Nameplates", "threatPulse", false)
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.falsy(p.threatLight:IsShown(), "off: no light")
    T.falsy(p.threatPulse:IsPlaying(), "and no breath")
    T.falsy(p.threatGlowPulse:IsPlaying(), "the glow holds still")
    T.truthy(p.threatGlow:IsShown(), "but still shows")
    DaylightUI:Set("Nameplates", "threatPulse", true)
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    -- Bar, border and glow all off: no mark, so nothing breathes either.
    DaylightUI:Set("Nameplates", "threatBar", false)
    DaylightUI:Set("Nameplates", "threatGlow", false)
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.falsy(p.threatLight:IsShown(), "no mark on: no light")
    T.falsy(p.threatPulse:IsPlaying(), "no breath")
    DaylightUI:Set("Nameplates", "threatBar", true)
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.truthy(p.threatLight:IsShown(), "the bar back: the light too")
    -- Threat gone: it stops.
    _G.UnitThreatSituation = function() return nil end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.falsy(p.threatLight:IsShown(), "threat gone: no light")
    T.falsy(p.threatPulse:IsPlaying(), "stopped")
    T.falsy(p.threatGlowPulse:IsPlaying())
    _G.UnitThreatSituation = real
    stub.inGroup = false
end)

T.test("nameplates: threat on the border also colors your target's outline round it", function()
    login()
    local p = added("nameplate1")
    stub.inGroup = true
    stub.units.target = stub.units.nameplate1
    DaylightUI:Set("Nameplates", "targetAccent", false)
    DaylightUI:Set("Nameplates", "targetOutline", { 0.3, 0.6, 1 })
    DaylightUI:Set("Nameplates", "threatBorder", true)
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(p.outline.pieces.TOP.__vertex[3], 1, 1e-6, "no threat: the outline's own blue")
    local real = _G.UnitThreatSituation
    _G.UnitThreatSituation = function() return 3 end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(p.outline.pieces.TOP.__vertex[1], 0.92, 1e-6, "threat: the outline turns the threat color")
    T.near(p.outline.pieces.RIGHT.__vertex[3], 0.18, 1e-6, "every piece of it")
    T.truthy(p.outline:IsShown(), "still marking the target")
    _G.UnitThreatSituation = function() return nil end
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(p.outline.pieces.TOP.__vertex[3], 1, 1e-6, "threat gone: blue again")
    _G.UnitThreatSituation = real
    stub.units.target = nil
    stub.inGroup = false
end)

T.test("nameplates: NPC names wear their reaction color; guilds and jobs go under names", function()
    login(function()
        _G.GetGuildInfo = function(u) if u == "nameplate2" then return "Daylight Crew" end end
        stub.units.nameplate3 = { name = "Rand Rhobart", reaction = 5 }
        stub.tooltips = { nameplate3 = { lines = { { leftText = "Rand Rhobart" }, { leftText = "Skinner" }, { leftText = "Level 13" } } },
                          nameplate1 = { lines = { { leftText = "Searing Whelp" }, { leftText = "Level 8 Dragonkin" } } } }
    end)
    local friend = added("nameplate3")
    local r, g, b = DaylightUI.Style.ReactionColor(5)
    local want = DaylightUI.Style.Lighten(r, g, b, stub.nameplates.Plate.NAME_LIGHTEN)
    T.near(friend.name.__textColor[1], want, 1e-6, "a friendly NPC's name is green")
    T.truthy(friend.sub:IsShown())
    T.eq(friend.sub.__text, "Skinner", "its job under its name")
    local mob = added("nameplate1")
    T.falsy(mob.sub:IsShown(), "a level line isn't a job")
    local player = added("nameplate2")
    T.eq(player.sub.__text, "<Daylight Crew>", "a player's guild")
    T.near(player.sub.__textColor[1], DaylightUI.Style.ClassColor("MAGE"), 1e-6, "in their class color")
    -- Both are friendly: their own switches (the enemy ones leave them be).
    DaylightUI:Set("Nameplates", "guild", false)
    DaylightUI:Set("Nameplates", "role", false)
    stub.RunTimers()
    T.truthy(player.sub:IsShown(), "the enemy switch leaves friends be")
    DaylightUI:Set("Nameplates", "friendly.guild", false)
    DaylightUI:Set("Nameplates", "friendly.role", false)
    stub.RunTimers()
    T.falsy(player.sub:IsShown()); T.falsy(friend.sub:IsShown(), "both can be turned off")
    stub.tooltips = nil
    _G.GetGuildInfo = nil
end)

T.test("nameplates: a level line isn't a job on a Russian client", function()
    local levels = { "Уровень 32", "Уровень 32 (элита)", "Гуманоид 32-го уровня", "Гуманоид 32-го уровня (элита)" }
    login(function()
        -- The client's own strings: the creature type goes before the level.
        _G.TOOLTIP_UNIT_LEVEL, _G.TOOLTIP_UNIT_LEVEL_TYPE = "Уровень %s", "Уровень %s (%s)"
        _G.TOOLTIP_UNIT_LEVEL_RACE = "%2$s %1$s-го уровня"
        _G.TOOLTIP_UNIT_LEVEL_RACE_TYPE = "%2$s %1$s-го уровня (%3$s)"
        stub.tooltips = { nameplate1 = { lines = { { leftText = "Searing Whelp" }, { leftText = "Хозяин таверны" } } } }
    end)
    local p = added("nameplate1")
    T.eq(p.sub.__text, "Хозяин таверны", "a job shows")
    for _, text in ipairs(levels) do
        stub.tooltips.nameplate1.lines[2].leftText = text
        T.isnil(stub.nameplates.Plate.RoleOf("nameplate1"), text)
    end
    stub.tooltips = nil
end)

T.test("nameplates: a quest target gets the gold mark until it's done", function()
    login(function()
        stub.tooltips = { nameplate1 = { lines = {
            { type = 17, leftText = "Wolves at the Door" },
            { type = 8, leftText = "Wolf Pelt: 3/8" },
        } } }
    end)
    local p = added("nameplate1")
    T.truthy(p.quest:IsShown())
    local point, rel, relPoint = p.quest:GetPoint(1)
    T.eq(point, "RIGHT"); T.eq(rel, p.hp); T.eq(relPoint, "LEFT", "just left of the bar")
    T.eq(select(2, p.marker:GetPoint(1)), p.questCount, "the raid marker beyond it and its count")
    stub.tooltips.nameplate1.lines[2].leftText = "Wolf Pelt: 8/8"
    stub.FireEvent("QUEST_LOG_UPDATE")
    T.truthy(p.quest:IsShown(), "quest-log events are gathered for a moment")
    stub.RunTimers()
    T.falsy(p.quest:IsShown())
    T.falsy(p.questCount:IsShown())
    stub.tooltips = nil
end)

-- The game's own tooltip lists quest lines inside dungeons too (seen in game),
-- so the mark shows there; a line that reads secret is skipped.
T.test("nameplates: a quest mob in a dungeon still gets the mark", function()
    login(function()
        _G.IsInInstance = function() return true, "party" end
        stub.tooltips = { nameplate1 = { lines = {
            { type = 17, leftText = "Twilight Mementos" },
            { type = 8, leftText = "Twilight Bangle: 0/8" },
        } } }
    end)
    local p = added("nameplate1")
    T.truthy(p.quest:IsShown(), "marked inside the dungeon")
    T.eq(p.questCount:GetText(), "0/8")
    stub.tooltips.nameplate1.lines[2].leftText = stub.Secret("Twilight Bangle: 0/8")
    stub.FireEvent("QUEST_LOG_UPDATE"); stub.RunTimers()
    T.falsy(p.quest:IsShown(), "a secret line counts for nothing")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    _G.IsInInstance = function() return false end
    stub.tooltips = nil
end)

-- In a group the game puts each member's name over their objectives. This
-- client's players have last names: the line can carry the whole name while
-- UnitName gives only the first.
T.test("nameplates: in a party your own objectives still mark the mob, a friend's don't", function()
    for _, mine in ipairs({ "Tester", "Tester Daylight", "|cffffd200Tester Daylight|r", " Tester " }) do
        login(function()
            stub.units.player = { name = "Tester", lastName = "Daylight", isPlayer = true }
            stub.tooltips = { nameplate1 = { lines = {
                { type = 17, leftText = "Wolves at the Door" },
                { type = 18, leftText = "Bone Money" },
                { type = 8, leftText = "Wolf Pelt: 8/8" },
                { type = 18, leftText = mine },
                { type = 8, leftText = "Wolf Pelt: 2/3" },
            } } }
        end)
        local p = added("nameplate1")
        T.truthy(p.quest:IsShown(), "marked: " .. mine)
        T.eq(p.questCount:GetText(), "2/3", "your own count: " .. mine)
    end
    login(function()
        stub.units.player = { name = "Tester", lastName = "Daylight", isPlayer = true }
        stub.tooltips = { nameplate1 = { lines = {
            { type = 17, leftText = "Wolves at the Door" },
            { type = 18, leftText = "Tester Daylight" },
            { type = 8, leftText = "Wolf Pelt: 3/3" },
            { type = 18, leftText = "Testerson Money" },
            { type = 8, leftText = "Wolf Pelt: 1/3" },
        } } }
    end)
    T.falsy(added("nameplate1").quest:IsShown(), "only the friend still needs it")
    stub.tooltips = nil
end)

T.test("nameplates: the quest count sits beside the mark and follows its switch", function()
    login(function()
        stub.tooltips = { nameplate1 = { lines = {
            { type = 17, leftText = "Wolves at the Door" },
            { type = 8, leftText = "Wolf Pelt: 8/8" },
            { type = 8, leftText = "Gray Wolf slain: 4/10" },
        } } }
    end)
    local p = added("nameplate1")
    T.truthy(p.questCount:IsShown())
    T.eq(p.questCount:GetText(), "4/10", "the first objective still to do")
    local point, rel, relPoint = p.questCount:GetPoint(1)
    T.eq(point, "RIGHT"); T.eq(rel, p.quest); T.eq(relPoint, "LEFT", "just left of the !")
    stub.tooltips.nameplate1.lines[3].leftText = "Explore the den: 45%"
    stub.FireEvent("QUEST_LOG_UPDATE")
    stub.RunTimers()
    T.eq(p.questCount:GetText(), "45%")
    DaylightUI:Set("Nameplates", "questCount", false)
    stub.RunTimers()
    T.truthy(p.quest:IsShown()); T.falsy(p.questCount:IsShown(), "switched off: the ! alone")
    T.eq(select(2, p.marker:GetPoint(1)), p.quest)
    stub.tooltips = nil
end)

-- A region's first anchor as one line: "POINT rel RELPOINT x y".
local function pointOf(r, names)
    local point, rel, relPoint, x, y = r:GetPoint(1)
    return string.format("%s %s %s %g %g", tostring(point), names[rel] or tostring(rel), tostring(relPoint), x or 0, y or 0)
end

T.test("nameplates: every piece's default spot is where it always was", function()
    local ns = login(function()
        stub.tooltips = { nameplate1 = { lines = {
            { type = 17, leftText = "Wolves at the Door" },
            { type = 8, leftText = "Gray Wolf slain: 4/10" },
        } } }
    end)
    DaylightUI:Set("Nameplates", "role", false)    -- the tooltip's lines would read as a job
    stub.units.nameplate1.raidTarget = 8
    local p = added("nameplate1")
    stub.tooltips = nil
    local names = { [p.hp] = "hp", [p.quest] = "quest", [p.questCount] = "count", [p.sub] = "sub", [p.name] = "name" }
    -- Counted by hand from before the pieces moved (Plate.PlaceNames,
    -- Auras.Anchor, Plate.PlaceMarker): the name 2 over the bar, the rows over
    -- a 1 px line at the name's top (2 + 13 + 1), the buffs past the debuffs'
    -- icons and times (2 + 21 + 2 + 6).
    T.eq(pointOf(p.name, names), "BOTTOM hp TOP 0 2", "the name just over the bar")
    T.eq(pointOf(p.auras.debuffs, names), "BOTTOM hp TOP 0 18", "your debuffs over the name")
    T.eq(pointOf(p.auras.buffs, names), "BOTTOMRIGHT hp TOPRIGHT 0 47", "the purgeable buffs over them, from the right")
    T.eq(pointOf(p.auras.cc, names), "LEFT hp RIGHT 4 0", "crowd control beside the bar's end")
    T.eq(pointOf(p.auras.defensives, names), "LEFT hp RIGHT 42 0", "a big defensive past it")
    T.eq(pointOf(p.quest, names), "RIGHT hp LEFT -3 0", "the quest mark left of the bar")
    T.eq(pointOf(p.questCount, names), "RIGHT quest LEFT -1 0", "its count left of the !")
    T.truthy(p.marker:IsShown())
    T.eq(pointOf(p.marker, names), "RIGHT count LEFT -2 0", "the raid marker past both")
    T.eq(p.auras.buffs:GetWidth(), p.hp:GetWidth(), "the buffs' row as wide as the bar")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: friendly guild and job lines take their own color and size", function()
    login(function()
        _G.GetGuildInfo = function(u) if u == "nameplate2" then return "Daylight Crew" end end
        stub.units.nameplate3 = { name = "Rand Rhobart", reaction = 5 }
        stub.tooltips = { nameplate3 = { lines = { { leftText = "Rand Rhobart" }, { leftText = "Skinner" } } } }
    end)
    local DUI, Style = DaylightUI, DaylightUI.Style
    local job, guild = added("nameplate3"), added("nameplate2")
    T.eq(job.sub.__font[2], 9, "by default a share of the name")
    T.eq(guild.sub.__font[2], 9)
    T.rgb(job.sub.__textColor, { Style.INK.LABEL[1], Style.INK.LABEL[2], Style.INK.LABEL[3] }, "a job stays tan")

    DUI:Set("Nameplates", "friendly.guildColor", "white")
    DUI:Set("Nameplates", "friendly.guildSize", 14)
    DUI:Set("Nameplates", "friendly.roleColor", "custom")
    DUI:Set("Nameplates", "friendly.roleCustom", { 0.1, 0.2, 0.3 })
    DUI:Set("Nameplates", "friendly.roleSize", 11)
    stub.RunTimers()
    T.rgb(guild.sub.__textColor, { Style.INK.VALUE[1], Style.INK.VALUE[2], Style.INK.VALUE[3] }, "a white guild")
    T.eq(guild.sub.__font[2], 14, "the guild's own size")
    T.rgb(job.sub.__textColor, { 0.1, 0.2, 0.3 }, "the job's own color")
    T.eq(job.sub.__font[2], 11, "the job's own size")
    T.eq(stub.nameplates.Plate.SubSize(stub.nameplates.cfg), 9, "enemy plates have their own")
    DUI:Set("Nameplates", "guildSize", 12)
    DUI:Set("Nameplates", "roleSize", 10)
    T.eq(stub.nameplates.Plate.SubSize(stub.nameplates.cfg), 12, "an enemy guild's size")
    T.eq(stub.nameplates.Plate.SubSize(stub.nameplates.cfg, true), 10, "an enemy job's size")
    T.eq(guild.sub.__font[2], 14, "friends keep theirs")

    stub.tooltips = nil
    _G.GetGuildInfo = nil
end)

T.test("nameplates: a guild or job line goes between the name and the bar, the rows over both", function()
    local ns = login()
    local p = added("nameplate1")
    p.sub:Show()
    ns.Plate.PlaceSpots(p)    -- the line showing is enough to place again
    local names = { [p.hp] = "hp", [p.sub] = "sub" }
    T.eq(pointOf(p.sub, names), "BOTTOM hp TOP 0 2")
    T.eq(pointOf(p.name, names), "BOTTOM sub TOP 0 1")
    T.eq(pointOf(p.auras.debuffs, names), "BOTTOM hp TOP 0 28", "over the name and its line (2 + 13 + 1 + 9 + 1, + 2)")
end)

T.test("nameplates: pieces follow their spot settings", function()
    local ns = login()
    local p = added("nameplate1")
    local names = { [p.hp] = "hp", [p.quest] = "quest", [p.questCount] = "count", [p.marker] = "marker" }
    DaylightUI:Set("Nameplates", "namePos", "below")
    DaylightUI:Set("Nameplates", "nameX", 5)
    stub.RunTimers()
    local c = ns.cfg
    local below = ns.Cast.GAP + c.castHeight + ns.Plate.NAME_GAP
    T.eq(pointOf(p.name, names), "TOP hp BOTTOM 5 " .. -below, "under the cast bar's room, nudged")
    T.eq(pointOf(p.auras.debuffs, names), "BOTTOM hp TOP 0 2", "the debuffs close down onto the bar")
    DaylightUI:Set("Nameplates", "namePos", "left")
    stub.RunTimers()
    local point, _, relPoint = p.name:GetPoint(1)
    T.eq(point, "LEFT"); T.eq(relPoint, "LEFT", "on the bar, at its left end")
    T.eq(p.name:GetJustifyH(), "LEFT", "justified to its side")
    T.truthy(p.name:GetWidth() < p.hp:GetWidth(), "no wider than the room on the bar")
    DaylightUI:Set("Nameplates", "debuffSpot", "below")
    DaylightUI:Set("Nameplates", "debuffGrow", "right")
    stub.RunTimers()
    T.eq(pointOf(p.auras.debuffs, names), "TOPLEFT hp BOTTOMLEFT 0 " .. -(ns.Cast.GAP + c.castHeight + 2),
        "under the cast bar's room, from the left")
    T.eq(p.auras.debuffs.__anchorPoint, "TOPLEFT", "its flow from the left, downward")
    DaylightUI:Set("Nameplates", "ccSpot", "outleft")
    DaylightUI:Set("Nameplates", "markerPos", "outright")
    stub.RunTimers()
    T.eq(pointOf(p.auras.cc, names), "RIGHT hp LEFT -4 0", "crowd control by the bar's left end")
    DaylightUI:Set("Nameplates", "debuffSpot", "center")
    stub.RunTimers()
    T.eq(pointOf(p.auras.debuffs, names), "BOTTOMLEFT hp TOPLEFT 0 2", "a row never goes on the bar: its default spot, still from the left")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the big defensive never pushes what was placed beside the bar before it", function()
    local ns = login()
    local p = added("nameplate1")
    local names = { [p.hp] = "hp" }
    DaylightUI:Set("Nameplates", "level", true)
    DaylightUI:Set("Nameplates", "levelPos", "outright")
    DaylightUI:Set("Nameplates", "defensives", false)
    stub.RunTimers()
    local level, exec = pointOf(p.level, names), pointOf(p.execIcon, names)
    DaylightUI:Set("Nameplates", "defensives", true)
    stub.RunTimers()
    T.eq(pointOf(p.level, names), level, "the level text stays where it was before big defensives existed")
    T.eq(pointOf(p.execIcon, names), exec, "so does the execute icon")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a mark showing or hiding moves only what lines up with it, once", function()
    local ns = login()
    local p = added("nameplate1")
    local placed = 0
    local P = ns.Plate
    local place = P.PlaceSpots
    local names = { [p.hp] = "hp" }
    T.falsy(p.marker:IsShown())
    T.eq(pointOf(p.marker, names), "RIGHT hp LEFT -4 0", "alone beside the bar")
    -- Counted through the anchors the placement sets on the name.
    local setPoint = p.name.SetPoint
    p.name.SetPoint = function(...) placed = placed + 1; return setPoint(...) end
    stub.units.nameplate1.raidTarget = 8
    stub.FireEvent("RAID_TARGET_UPDATE")
    stub.RunTimers()
    T.truthy(p.marker:IsShown())
    T.eq(placed, 1, "placed again once")
    placed = 0
    stub.FireEvent("RAID_TARGET_UPDATE")
    stub.RunTimers()
    T.eq(placed, 0, "nothing changed: nothing placed")
    p.name.SetPoint = setPoint
end)

-- The Design preview always shows a skull, so a player who puts it over the bar
-- nudges the debuffs down into the gap it leaves. With no mark on the mob that
-- nudge laid them over the name.
T.test("nameplates: debuffs nudged for a raid marker over the bar stay off the name when there's no marker", function()
    local ns = login()
    local p = added("nameplate1")
    local names = { [p.hp] = "hp" }
    local free = pointOf(p.auras.debuffs, names)
    local function set(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
    local function mark(i)
        stub.units.nameplate1.raidTarget = i
        stub.FireEvent("RAID_TARGET_UPDATE")
        stub.RunTimers()
    end
    set("markerPos", "above")
    set("markerSize", 24)
    T.eq(pointOf(p.auras.debuffs, names), free, "no nudge: right over the name, as ever")
    set("debuffY", -26)
    T.eq(pointOf(p.auras.debuffs, names), free, "no marker: no lower than that")
    mark(8)
    T.eq(pointOf(p.auras.debuffs, names), free, "the marker up: its 24 and the gap, less the nudge")
    mark(nil)
    T.eq(pointOf(p.auras.debuffs, names), free, "and the same once it's gone")
    set("debuffY", 10)
    local up = pointOf(p.auras.debuffs, names)
    T.truthy(up ~= free, "a nudge away from the bar still counts in full")
    set("markerPos", "outleft")
    T.eq(pointOf(p.auras.debuffs, names), up, "the same nudge with the marker elsewhere")
    set("debuffY", -5)
    T.truthy(pointOf(p.auras.debuffs, names) ~= free, "with the marker elsewhere a nudge down is the player's own")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: your debuffs, crowd control and purgeable buffs have their containers", function()
    login()
    local p = added("nameplate1")
    T.eq(p.auras.debuffs.__groups.mine.filter, "HARMFUL|PLAYER|!CROWD_CONTROL")
    T.eq(p.auras.debuffs.__groups.mine.max, DaylightUI:Get("Nameplates", "maxDebuffs"))
    T.eq(p.auras.cc.__groups.cc.filter, "HARMFUL|CROWD_CONTROL")
    T.eq(p.auras.cc.__groups.cc.max, 1, "one round icon")
    -- The client tags none of the classic defensives as BIG_DEFENSIVE (seen in
    -- game: Divine Shield, Ice Block, Evasion... all false), so the slot names them.
    -- The client matches that list only on someone you can help (or a spell it
    -- marks never secret); an enemy player's plate keeps the same list
    -- (test_nameplates_tickets). A mob's slot takes its buffs nobody can dispel
    -- instead, since the list could never match there.
    local big = p.auras.defensives.__groups.big
    T.eq(big.filter, "HELPFUL|!DISPELLABLE", "a mob: its buffs nobody can dispel")
    local kind = stub.nameplates.Auras.KINDS.defensives
    T.eq(kind.filter, "HELPFUL", "anyone else: every buff, narrowed by the list")
    local shows = require("aura_rules")
    local group = { filter = kind.filter, opts = { candidateFilters = kind.candidateFilters } }
    local ally = { canAssist = true, groupMember = true }
    local enemy = { canAssist = false, groupMember = false }
    T.truthy(shows(group, ally, { spellId = 1020 }), "Divine Shield rank 2 on someone you can help")
    T.truthy(shows(group, ally, { spellId = 11958 }), "Ice Block")
    T.falsy(shows(group, ally, { spellId = 1459 }), "Arcane Intellect is not a big defensive")
    T.falsy(shows(group, enemy, { spellId = 642 }), "an enemy: the client won't match buffs by id there")
    T.truthy(shows(group, enemy, { spellId = 642, neverSecret = true }), "unless the spell is never secret")
    T.eq(big.max, 1, "one big defensive icon")
    T.eq(p.auras.defensives.__unit, "nameplate1")
    DaylightUI:Set("Nameplates", "defensives", false)
    T.eq(p.auras.defensives.__groups.big.max, 0, "switched off: none shown")
    DaylightUI:Set("Nameplates", "defensives", true)
    T.eq(p.auras.buffs.__groups.steal.filter, "HELPFUL|RAID_PLAYER_DISPELLABLE", "the client picks them, so it works when enemy auras are secret")
    T.eq(p.auras.buffs.__groups.steal.opts.candidateFilters, nil, "a candidate filter reads aura data, secret in PvP: it would show nothing")
    T.eq(p.auras.debuffs.__unit, "nameplate1")
    local point, rel, relPoint = p.auras.debuffs:GetPoint(1)
    T.eq(point, "BOTTOM"); T.eq(rel, p.hp); T.eq(relPoint, "TOP", "centered above the name, growing both ways")
    local btn = p.auras.debuffs.__groups.mine.button
    local s = DaylightUI:Get("Nameplates", "debuffSize")
    T.eq(btn:GetWidth(), s)
    T.eq(btn:GetHeight(), math.floor(s * 0.88 + 0.5), "a little wider than tall, like the target's")
    T.truthy(btn.__dispel, "edged by dispel type")
    T.eq(btn.__dispel.opts.style, Enum.CustomAuraButtonDispelTypeTextureStyle.CustomAsset)
    T.truthy(btn.__cooldown, "the client's time runs through our quiet cooldown")
    local steal = p.auras.buffs.__groups.steal.button
    local halo = steal and steal.__dispels and steal.__dispels[2]
    T.truthy(halo, "a purgeable buff gets a halo")
    T.eq(halo.opts.stealableFilter, nil, "every buff in this row can be removed: each gets the halo")
    T.falsy(btn.__dispels[2], "your debuffs: no halo")
    for _, m in ipairs(stub.chat) do T.falsy(string.find(m, "Options (", 1, true), m) end
end)

T.test("nameplates: aura edges use the dispel colors picked on the unit frames' Colors page", function()
    stub.Load({ nameplates = true, module = true, before = world })
    stub.RunTimers()
    local A = stub.nameplates.Auras
    T.deq(A.DispelColor("Magic"), A.DISPEL_COLORS.Magic, "the default matches")
    DaylightUI:Set("UnitFrames", "colors.dispelMagic", { 1, 0, 0 })
    T.deq(A.DispelColor("Magic"), { 1, 0, 0 }, "a picked color carries over")
    T.deq(A.DispelColor("Bleed"), A.DISPEL_COLORS.Bleed, "no picker: ours")
    T.deq(A.DispelColor("None"), A.NO_DISPEL, "no type: the wine")
    DaylightUI:Set("UnitFrames", "colors.dispelMagic", nil)
end)

T.test("nameplates: a plate that goes away stops listening", function()
    local NP = login()
    local p = added("nameplate1")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(p:IsShown())
    T.falsy(p:IsEventRegistered("UNIT_HEALTH"))
    T.isnil(NP.Manager.byUnit.nameplate1)
end)

T.test("nameplates: the target colors are color-wheel settings: pick, cancel, reset", function()
    login()
    local picked = { 0.2, 0.9, 0.4 }
    local info
    _G.ColorPickerFrame = CreateFrame("Frame", "ColorPickerFrame", UIParent)
    function ColorPickerFrame:SetupColorPickerAndShow(i) info = i end
    function ColorPickerFrame:GetColorRGB() return picked[1], picked[2], picked[3] end
    DaylightUI:Set("Nameplates", "targetAccent", false)   -- its own color, so the swatch is live
    stub.RunTimers()
    DaylightUI.OptionsPanel.Show("Nameplates.target")
    local pf = DaylightUI.OptionsPanel.PageFrame()
    local row
    for _, card in ipairs(pf.cards) do
        for _, r in ipairs(card.rows) do if r.item.key == "targetOutline" then row = r end end
    end
    T.truthy(row, "an Outline color row")
    local d = DaylightUI:Get("Nameplates", "targetOutline")
    T.near(row.control.fill.__vertex[1], d[1], 1e-6, "its swatch shows the color")
    row.control:GetScript("OnClick")(row.control)
    T.near(info.r, d[1], 1e-6, "the picker opens on it")
    info.swatchFunc()
    stub.RunTimers()
    T.near(DaylightUI:Get("Nameplates", "targetOutline")[2], 0.9, 1e-6, "a pick is kept")
    info.cancelFunc()
    stub.RunTimers()
    T.near(DaylightUI:Get("Nameplates", "targetOutline")[2], d[2], 1e-6, "a cancel puts it back")
    DaylightUI:Set("Nameplates", "targetOutline", { 1, 1, 1 })
    DaylightUI.Options.ResetItem(row.page, row.item)
    local now = DaylightUI:Get("Nameplates", "targetOutline")
    T.near(now[1], d[1], 1e-6, "reset to the default")
    now[1] = 0
    T.near(stub.nameplates.DEFAULTS.targetOutline[1], d[1], 1e-6, "the default itself untouched")
end)

T.test("nameplates: an aura icon the game has closed off is skipped on relayout, not an error", function()
    login()
    local p = added("nameplate1")
    local btn = p.auras.debuffs.__groups.mine.button
    local function refuse() error("Attempt to access forbidden object from code tainted by an AddOn") end
    btn.GetEffectiveScale, btn.SetSize = refuse, refuse
    DaylightUI:Set("Nameplates", "debuffSize", 30)
    stub.RunTimers()
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    added("nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    -- A font change doesn't reach into it either.
    DaylightUI:Set("general", "font", "lato")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the range setting sets the game's plate distance, after combat if need be", function()
    local cvars = {}
    login(function() _G.SetCVar = function(k, v) cvars[k] = v end end)
    T.eq(cvars.nameplateMaxDistance, "60", "the most, at login")
    stub.combat = true
    DaylightUI:Set("Nameplates", "range", 40)
    T.eq(cvars.nameplateMaxDistance, "60", "not in combat")
    stub.LeaveCombat()
    T.eq(cvars.nameplateMaxDistance, "40", "once it's over")
end)

T.test("nameplates: name-only friendly plates ask the game for its light name-only plate", function()
    local cvars = {}
    login(function() _G.SetCVar = function(k, v) cvars[k] = v end end)
    local K = "nameplateShowOnlyNameForFriendlyPlayerUnits"
    T.eq(cvars[K], "1", "name only by default")
    stub.combat = true
    DaylightUI:Set("Nameplates", "friendly.enabled", true)
    T.eq(cvars[K], "1", "not in combat")
    stub.LeaveCombat()
    T.eq(cvars[K], "0", "health bar on: the game's full plate again")
end)

T.test("nameplates: the cast bar wears a slim plain border", function()
    login()
    local p = added("nameplate1")
    T.near(p.cast.body.T, DaylightUI.Pixel.Px(p.cast, 2), 1e-6, "2 px")
    T.falsy(p.cast.body.heavy, "no warm band")
    T.falsy(p.cast.body.layers.band.mid:IsShown())
end)

T.test("nameplates: the target's mark follows the accent color by default", function()
    login()
    local p = added("nameplate1")
    stub.units.target = stub.units.nameplate1
    DaylightUI:Set("general", "accent", "custom")
    DaylightUI:Set("general", "accentColor", { 0.2, 0.7, 0.4 })
    stub.RunTimers()
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(p.outline.pieces.TOP.__vertex[2], 0.7, 1e-6, "in the accent")
    DaylightUI:Set("Nameplates", "targetOutline", { 1, 0.8, 0.25 })
    stub.RunTimers()
    T.near(p.outline.pieces.TOP.__vertex[2], 0.7, 1e-6, "its own color only when asked")
end)

T.test("nameplates: a rogue's combo points under the target's plate; its cast bar drops below them", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    local p = added("nameplate1")
    local other = added("nameplate2")
    local row = ns.Combo.row
    T.truthy(row, "a row for a rogue")
    T.falsy(row:IsShown(), "no target: hidden")
    local _, _, _, _, castY = p.cast:GetPoint(1)
    stub.comboPoints = 3
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(row:IsShown(), "on the target's plate")
    T.eq(row:GetParent(), p)
    local _, rel, rp = row:GetPoint(1)
    T.eq(rel, p.hp); T.eq(rp, "BOTTOMLEFT", "under its health bar")
    T.eq(row.pips[3].bar:GetValue(), 3, "three points")
    -- A hidden cast bar moves when it next shows, so there's no layout per target switch.
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.truthy(p.cast:IsShown())
    local _, _, _, _, dropped = p.cast:GetPoint(1)
    T.eq(dropped, castY - ns.Combo.HEIGHT - ns.Combo.GAP, "the cast bar below the pips")
    stub.units.nameplate1.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate1")
    stub.comboPoints = 5
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    T.eq(row.pips[5].bar:GetValue(), 5, "follows the count")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(row:IsShown(), "no target: gone")
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local _, _, _, _, back = p.cast:GetPoint(1)
    T.eq(back, castY, "and the cast bar back up")
    -- A cast showing while the row comes moves at once.
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local _, _, _, _, now = p.cast:GetPoint(1)
    T.eq(now, castY - ns.Combo.HEIGHT - ns.Combo.GAP, "a showing cast bar drops at once")
    stub.units.target, stub.units.nameplate1.cast = nil, nil
    T.truthy(other)
end)

-- Runs the motion kit's tweens to their end (a fade out hides at its end).
local function settle()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 60 do
        if not (d and d:GetScript("OnUpdate")) then return end
        stub.RunOnUpdate(d, 1 / 60)
    end
end

T.test("nameplates: the power bar: off as shipped; on, under a caster's health bar, the cast bar below it, secret power drawn whole", function()
    local ns = login()
    DaylightUI:Set("general", "smoothBars", false)
    local mob = stub.units.nameplate1
    mob.power, mob.maxPower = 40, 100     -- a mana user (the fake game's default power type)
    local p = added("nameplate1")
    T.falsy(p.power:IsShown(), "off by default")
    T.falsy(p:IsEventRegistered("UNIT_POWER_UPDATE"), "and nothing listened to")
    local _, _, _, _, castY = p.cast:GetPoint(1)
    DaylightUI:Set("Nameplates", "power", true)
    stub.RunTimers()
    T.truthy(p.power:IsShown(), "on: a caster gets one")
    T.eq(p.power:GetAlpha(), 1)
    local _, rel, rp, _, y = p.power:GetPoint(1)
    T.eq(rel, p.hp); T.eq(rp, "TOPLEFT")
    T.eq(y, -(p.hp:GetHeight() + ns.Power.GAP), "just under the health bar")
    T.eq(stub.Plain(p.power.bar:GetValue()), 40)
    T.truthy(p:IsEventRegistered("UNIT_POWER_UPDATE"), "its events while it shows")
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local _, _, _, _, dropped = p.cast:GetPoint(1)
    T.eq(dropped, castY - ns.Power.HEIGHT - ns.Power.GAP, "the cast bar below it")
    -- In a fight the amounts are secret, so they go straight into the bar, never read.
    mob.power, mob.maxPower = stub.Secret(25), stub.Secret(100)
    stub.FireEvent("UNIT_MAXPOWER", "nameplate1", "MANA")
    stub.FireEvent("UNIT_POWER_UPDATE", "nameplate1", "MANA")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(stub.Plain(p.power.bar:GetValue()), 25, "a secret amount drawn")
    -- A warrior mob uses rage, so it isn't under "players and mana users".
    mob.power, mob.maxPower = 10, 100
    mob.powerType, mob.powerToken = 1, "RAGE"
    stub.FireEvent("UNIT_DISPLAYPOWER", "nameplate1")
    settle()
    T.falsy(p.power:IsShown(), "rage: gone")
    T.falsy(p:IsEventRegistered("UNIT_POWER_UPDATE"), "and its events with it")
    local _, _, _, _, back = p.cast:GetPoint(1)
    T.eq(back, castY, "the cast bar back up")
    DaylightUI:Set("Nameplates", "powerShow", "all")
    stub.RunTimers()
    T.truthy(p.power:IsShown(), "everyone with power: rage too")
    local player = added("nameplate2")
    T.falsy(player.power:IsShown(), "a friendly plate: its own switch, off")
    DaylightUI:Set("Nameplates", "powerShow", "target")
    stub.RunTimers()
    settle()
    T.falsy(p.power:IsShown(), "your target only: not targeted")
    stub.units.target = mob
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.RunTimers()
    T.truthy(p.power:IsShown(), "targeted: it comes")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    settle()
    T.falsy(p.power:IsShown(), "and goes with the target")
    -- The plate reused for another unit starts with none.
    DaylightUI:Set("Nameplates", "powerShow", "all")
    stub.RunTimers()
    T.truthy(p.power:IsShown())
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(p.power:IsShown(), "gone with its unit")
    T.falsy(p:IsEventRegistered("UNIT_POWER_UPDATE"))
    stub.units.nameplate1.cast = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a small power bar keeps a pixel of fill inside a thick border", function()
    login(function() stub.SetScreen(1366, 768, 1) end)
    DaylightUI:Set("general", "borderPx", 8)
    DaylightUI:Set("Nameplates", "power", true)
    DaylightUI:Set("Nameplates", "scale", 0.5)
    DaylightUI:Set("Nameplates", "target.scale", 0.5)
    stub.RunTimers()
    local p = added("nameplate1")
    T.truthy(p.power:IsShown())
    local unit = DaylightUI.Pixel.Unit(p.power)
    local heightPx = p.power:GetHeight() / unit
    local borderPx = p.power.body.T / unit
    T.truthy(heightPx - 2 * borderPx >= 1 - 1e-6,
        ("fill %.2f px (bar %.2f px, border %.2f px)"):format(heightPx - 2 * borderPx, heightPx, borderPx))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the power bar's color: the power type's pair, or one color", function()
    login()
    DaylightUI:Set("general", "smoothBars", false)
    DaylightUI:Set("Nameplates", "power", true)
    stub.RunTimers()
    stub.units.nameplate1.power, stub.units.nameplate1.maxPower = 50, 100
    local p = added("nameplate1")
    T.truthy(p.power:IsShown())
    local lo, hi = DaylightUI.Gradients.Colors("MANA")
    local fill = p.power.bar:GetStatusBarTexture()
    T.truthy(fill.__gradient, "a gradient")
    T.near(fill.__gradient[2].r, lo.r, 1e-6, "mana's pair: its dark end")
    T.near(fill.__gradient[3].r, hi.r, 1e-6, "its light end")
    DaylightUI:Set("Nameplates", "powerColor", "custom")
    DaylightUI:Set("Nameplates", "powerCustom", { 1, 0, 0 })
    stub.RunTimers()
    fill = p.power.bar:GetStatusBarTexture()
    T.truthy(fill.__gradient, "one color, made a gradient")
    T.truthy(fill.__gradient[3].r > 0.5 and fill.__gradient[3].b < 0.5, "a red one")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a reused plate starts clean: no old outline fading, its cast bar not dropped for old combo points", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    DaylightUI:Set("Nameplates", "targetScale", false)   -- the target at the same size keeps the plate's layout
    stub.RunTimers()
    local p = added("nameplate1")
    local _, _, _, _, castY = p.cast:GetPoint(1)
    stub.comboPoints = 3
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(p.outline:IsShown())
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    -- The target's plate goes away (out of range), then your target is gone.
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(p.outline:IsShown(), "the outline gone with its unit")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    -- The plate comes back for another mob, casting.
    stub.units.nameplate1 = { name = "Another", hostile = true, reaction = 2, health = 5, maxHealth = 5,
        cast = { name = "Frostbolt", texture = 1, notInterruptible = false, duration = stub.Duration(2) } }
    local again = added("nameplate1")
    T.eq(again, p, "the same plate, reused")
    T.falsy(p.outline:IsShown(), "no old target's outline fading away")
    T.truthy(p.cast:IsShown())
    local _, _, _, _, y = p.cast:GetPoint(1)
    T.eq(y, castY, "the cast bar right under the bar")
    stub.units.nameplate1.cast = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: combo pop: a point gained flashes its pip, five sweeps the row, a new target only seeds", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    stub.units.nameplate3 = { name = "Whelp", hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50 }
    added("nameplate1"); added("nameplate3")
    local row = ns.Combo.row
    local function settle() local d = DaylightUI.Motion.Driver(); if d then stub.RunOnUpdate(d, 1) end end
    local function lit(pip)
        local c, p = pip.bar.__barColor, pip.color
        return (c[1] + c[2] + c[3]) - (p[1] + p[2] + p[3])
    end
    stub.comboPoints = 3
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    settle()
    T.near(lit(row.pips[3]), 0, 1e-6, "onto a target: seeded, no flash")
    stub.comboPoints = 4
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    T.truthy(lit(row.pips[4]) > 0.1, "pip 4 flashes")
    T.near(lit(row.pips[3]), 0, 1e-6, "pip 3 doesn't")
    settle()
    stub.comboPoints = 5
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    T.truthy(row.sweep:IsShown(), "five: the light runs")
    T.eq(#(row.sweep.__masks or {}), 0, "no mask: it fades at its ends")
    T.truthy(row.glow:IsShown(), "and the row glows once")
    T.eq(#(row.glow.__masks or {}) + #(row.pips[5].burst.__masks or {}), 0, "the glows: no masks")
    settle()
    T.falsy(row.sweep:IsShown())
    stub.comboPoints = 0
    -- A finisher's spend comes with its energy, no COMBO_POINTS event (seen in game).
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY")
    T.eq(row.pips[5].bar:GetValue(), 0, "spent: the pips empty")
    stub.comboPoints = 0
    stub.units.target = stub.units.nameplate3
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.comboPoints = 5
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(row.sweep:IsShown(), "a swap to a target at five: no sweep")
    T.near(lit(row.pips[5]), 0, 1e-6, "nor a flash")
    stub.comboPoints = stub.Secret(5)
    T.noerror(function() stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS") end)
    stub.comboPoints, stub.units.target = nil, nil
end)

T.test("nameplates: no combo row for other classes; none on a friendly target", function()
    local ns = login()
    T.falsy(ns.Combo.row, "a priest has none")
    ns = login(function() stub.units.player.class = "ROGUE" end)
    added("nameplate2")
    stub.units.target = stub.units.nameplate2
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(ns.Combo.row:IsShown(), "a friend: no combo points on it")
end)

T.test("nameplates: combo points above the bar lift the name, leave the cast bar; size settings apply", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    local DUI = DaylightUI
    local p = added("nameplate1")
    local _, _, _, _, castY = p.cast:GetPoint(1)
    local _, _, _, _, nameY = p.name:GetPoint(1)
    DUI:Set("Nameplates", "comboPosition", "above")
    DUI:Set("Nameplates", "comboHeight", 10)
    DUI:Set("Nameplates", "comboWidth", 0.5)
    DUI:Set("Nameplates", "comboBorder", 1)
    DUI:Set("Nameplates", "comboSlant", true)
    stub.RunTimers()
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local row = ns.Combo.row
    T.truthy(row:IsShown())
    local pt, rel, rp, x, y = row:GetPoint(1)
    T.eq(pt, "BOTTOMLEFT"); T.eq(rel, p.hp); T.eq(rp, "TOPLEFT", "over the bar")
    T.eq(y, ns.Combo.GAP)
    T.eq(row:GetHeight(), 10, "taller pips")
    T.near(row:GetWidth(), p.hp:GetWidth() * 0.5, 1e-6, "half the bar")
    T.near(x, p.hp:GetWidth() * 0.25, 1e-6, "centred")
    local _, _, _, _, castNow = p.cast:GetPoint(1)
    T.eq(castNow, castY, "the cast bar stays up")
    local _, _, _, _, nameNow = p.name:GetPoint(1)
    T.eq(nameNow, nameY + 10 + ns.Combo.GAP, "the name rises over the pips")
    stub.comboPoints = 2
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    T.eq(row.pips[2].bar:GetValue(), 2, "the count still follows")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    local _, _, _, _, nameBack = p.name:GetPoint(1)
    T.eq(nameBack, nameY, "no target: the name back down")
end)

T.test("nameplates: combo pips follow the unit frames' combo color", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    local S = DaylightUI.Style
    local row = ns.Combo.row
    local real = DaylightUI.Get
    DaylightUI.Get = function(self, scope, key)
        if scope == "UnitFrames" and key == "combo" then
            return { color = { 0.2, 0.6, 0.9 }, fullRed = false, colorMode = "color" }
        end
        return real(self, scope, key)
    end
    ns.Combo.Paint(row)
    T.rgb(row.pips[1].bar.__barColor, { S.Soften(0.2, 0.6, 0.9) }, "pip 1")
    T.rgb(row.pips[5].bar.__barColor, { S.Soften(0.2, 0.6, 0.9) }, "no red")
    DaylightUI.Get = function(self, scope, key)
        if scope == "UnitFrames" and key == "combo" then return { fullAll = true, colorMode = "class" } end
        return real(self, scope, key)
    end
    ns.Combo.Paint(row)
    DaylightUI.Get = real
    T.rgb(row.pips[2].bar.__barColor, { S.ClassColor("ROGUE") }, "class color")
    T.truthy(row.pips[1].full:IsShown(), "the whole row at full points")
end)

T.test("nameplates: health text formats, size, one-color bars, white names and cast colors", function()
    local NP = login()
    local DUI = DaylightUI
    local S = DUI.Style
    local p = added("nameplate1")
    DUI:Set("Nameplates", "healthFormat", "value")
    DUI:Set("Nameplates", "healthSize", 15)
    stub.RunTimers()
    NP.Plate.UpdateHealth(p, true)
    T.eq(stub.Text(p.percent), "60", "the value")
    T.eq(p.percent.__font[2], 15, "its own size")
    DUI:Set("Nameplates", "healthColor", "custom")
    DUI:Set("Nameplates", "healthCustom", { 0, 0, 1 })
    DUI:Set("Nameplates", "nameColor", "white")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.rgb(p.health.__barColor, { S.Soften(0, 0, 1) }, "one color")
    T.eq(p.name.__textColor[1], DUI.Style.INK.VALUE[1], "white name: warm white")
    DUI:Set("Nameplates", "castColor", { 0, 1, 0 })
    stub.units.nameplate1.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(p.cast.bar.__barColor[2], 1, "the cast color")
end)

T.test("nameplates: cast fill choices, one look for every cast", function()
    local NP = login()
    local DUI = DaylightUI
    local p = added("nameplate1")
    local u = stub.units.nameplate1
    DUI:Set("Nameplates", "castFill", "pair")
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local lo, hi = DUI.Gradients.Colors("CAST")
    local grad = p.cast.bar:GetStatusBarTexture().__gradient
    T.truthy(grad, "cast gradient set")
    T.eq(grad[2], lo); T.eq(grad[3], hi)
    -- a channel takes the Channel pair
    u.cast = nil
    u.channel = { name = "Drain", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    lo, hi = DUI.Gradients.Colors("CHANNEL")
    grad = p.cast.bar:GetStatusBarTexture().__gradient
    T.eq(grad[2], lo, "channel pair"); T.eq(grad[3], hi)
    u.channel = nil
    -- can't be interrupted: the same color
    DUI:Set("Nameplates", "castFill", "plain")
    DUI:Set("Nameplates", "castColor", { 0, 1, 0 })
    u.cast = { name = "Fireball", notInterruptible = true, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.rgb(p.cast.bar.__barColor, { 0, 1, 0 }, "no gray for uninterruptible")
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    -- interrupted: red, even over a gradient
    DUI:Set("Nameplates", "castFill", "pair")
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
    T.rgb(p.cast.bar:GetStatusBarTexture().__vertex, NP.Cast.INTERRUPTED, "red")
end)

-- The interrupt's white flash lies over the fill in ADD blend. It must be
-- cleared on every cast, or the whole bar reads white (seen in game).
T.test("nameplates: the interrupt flash is off while a cast runs", function()
    stub.AlphaRule = true    -- a texture's one alpha, as in game
    local ok, err = pcall(function()
    login()
    local p = added("nameplate1")
    local u = stub.units.nameplate1
    T.eq(p.cast.light:GetAlpha(), 0, "off on a new plate")
    u.cast = { name = "Fireball", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(p.cast.light:GetAlpha(), 0, "off on the first cast")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
    T.truthy(p.cast.light:GetAlpha() > 0, "the hit flashes")
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(p.cast.light:GetAlpha(), 0, "off again on the next cast")
    end)
    stub.AlphaRule = nil
    if not ok then error(err, 0) end
end)

T.test("nameplates: class gradient paints the unit's pair; threat bar wins", function()
    local NP = login()
    local DUI = DaylightUI
    local p = added("nameplate1")
    DUI:Set("Nameplates", "healthColor", "classGradient")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    local lo, hi = DUI.Gradients.Colors("HOSTILE")
    local grad = p.health:GetStatusBarTexture().__gradient
    T.truthy(grad, "gradient set")
    T.eq(grad[2], lo); T.eq(grad[3], hi)
    -- a threat color on the bar replaces it
    DUI:Set("Nameplates", "threat", true)
    DUI:Set("Nameplates", "threatBar", true)
    local old = NP.Plate.ThreatColor
    NP.Plate.ThreatColor = function() return { 1, 0, 0 } end
    p.health:GetStatusBarTexture().__gradient = nil
    NP.Plate.UpdateColor(p)
    local tg = p.health:GetStatusBarTexture().__gradient
    T.truthy(tg, "threat color keeps a gradient")
    T.truthy(tg[2] ~= lo or tg[3] ~= hi, "but not the class pair")
    -- a flat health mode keeps the flat threat color
    DUI:Set("Nameplates", "healthColor", "class")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.rgb(p.health.__barColor, { DUI.Style.Soften(1, 0, 0) }, "flat threat color")
    NP.Plate.ThreatColor = old
end)

T.test("nameplates: bosses, rares and casters in their own colors (off by default; threat wins)", function()
    local NP = login(function()
        -- An earlier test swaps it: the fake game's own again.
        _G.UnitClassification = function(u) local x = stub.units[u]; return x and x.classification or "normal" end
    end)
    local DUI = DaylightUI
    local S = DUI.Style
    local p = added("nameplate1")
    local u = stub.units.nameplate1
    u.powerType, u.powerToken = 1, "RAGE"
    DUI:Set("Nameplates", "healthColor", "class")
    stub.RunTimers()
    -- Off by default: a rare looks like any mob.
    u.classification = "rare"
    NP.Plate.UpdateColor(p)
    T.eq(p.kind, nil, "off by default")
    T.rgb(p.health.__barColor, { S.ReactionColor(u.reaction) }, "reaction color")
    -- On: the rare in its color.
    DUI:Set("Nameplates", "rareBar", true)
    DUI:Set("Nameplates", "rareColor", { 0, 0, 1 })
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.eq(p.kind, "rare")
    T.rgb(p.health.__barColor, { S.Soften(0, 0, 1) }, "rare color")
    -- A boss wins over a rare.
    DUI:Set("Nameplates", "bossBar", true)
    DUI:Set("Nameplates", "bossColor", { 1, 0, 0 })
    stub.RunTimers()
    u.boss = true
    NP.Plate.UpdateColor(p)
    T.eq(p.kind, "boss", "UnitIsBossMob")
    u.boss, u.classification = nil, "worldboss"
    NP.Plate.UpdateColor(p)
    T.eq(p.kind, "boss", "a world boss")
    T.rgb(p.health.__barColor, { S.Soften(1, 0, 0) }, "boss color")
    -- Only a mana user counts as a caster. A druid's form change repaints.
    u.classification = "normal"
    DUI:Set("Nameplates", "casterBar", true)
    DUI:Set("Nameplates", "casterColor", { 0, 1, 0 })
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.eq(p.kind, nil, "rage: not a caster")
    u.powerType, u.powerToken = 0, "MANA"
    stub.FireEvent("UNIT_DISPLAYPOWER", "nameplate1")
    T.eq(p.kind, "caster", "mana now")
    T.rgb(p.health.__barColor, { S.Soften(0, 1, 0) }, "caster color")
    -- On a gradient bar it stays a gradient, made from its color.
    DUI:Set("Nameplates", "healthColor", "classGradient")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    local lo, hi = DUI.Gradients.Colors("HOSTILE")
    local grad = p.health:GetStatusBarTexture().__gradient
    T.truthy(grad and (grad[2] ~= lo or grad[3] ~= hi), "a gradient, not the class pair")
    -- Threat on the bar wins.
    DUI:Set("Nameplates", "healthColor", "class")
    DUI:Set("Nameplates", "threat", true)
    DUI:Set("Nameplates", "threatBar", true)
    stub.RunTimers()
    local old = NP.Plate.ThreatColor
    NP.Plate.ThreatColor = function() return { 1, 1, 0 } end
    NP.Plate.UpdateColor(p)
    T.rgb(p.health.__barColor, { S.Soften(1, 1, 0) }, "threat over it")
    NP.Plate.ThreatColor = old
    -- Never on players.
    u.isPlayer, u.class = true, "MAGE"
    NP.Plate.UpdateColor(p)
    T.eq(p.kind, nil, "a player is never a caster")
    u.isPlayer, u.class = nil, nil
end)

T.test("nameplates: quest mobs in their own color (off by default), with or without the quest mark, until done", function()
    login(function()
        stub.tooltips = { nameplate1 = { lines = {
            { type = 17, leftText = "Wolves at the Door" },
            { type = 8, leftText = "Wolf Pelt: 3/8" },
        } } }
    end)
    local DUI = DaylightUI
    local S = DUI.Style
    local p = added("nameplate1")
    local u = stub.units.nameplate1
    DUI:Set("Nameplates", "healthColor", "class")
    stub.RunTimers()
    T.eq(p.kind, nil, "off by default")
    T.rgb(p.health.__barColor, { S.ReactionColor(u.reaction) }, "reaction color")
    DUI:Set("Nameplates", "questBar", true)
    DUI:Set("Nameplates", "questColor", { 0, 1, 1 })
    stub.RunTimers()
    T.eq(p.kind, "quest")
    T.rgb(p.health.__barColor, { S.Soften(0, 1, 1) }, "quest color")
    -- The mark switched off: the color still follows the quest.
    DUI:Set("Nameplates", "quest", false)
    stub.RunTimers()
    T.falsy(p.quest:IsShown(), "no mark")
    T.eq(p.kind, "quest", "still colored")
    -- Done: back to its usual color once the quest log says so.
    stub.tooltips.nameplate1.lines[2].leftText = "Wolf Pelt: 8/8"
    stub.FireEvent("QUEST_LOG_UPDATE")
    stub.RunTimers()
    T.eq(p.kind, nil, "done")
    T.rgb(p.health.__barColor, { S.ReactionColor(u.reaction) }, "reaction color again")
    stub.tooltips = nil
end)

local function gradientVisitor()
    login(function()
        stub.units.nameplate3 = { name = "Town visitor", isPlayer = true, class = "PRIEST", classHidden = true,
            hostile = true, reaction = 2, health = 70, maxHealth = 100 }
    end)
    DaylightUI:Set("Nameplates", "nameColor", "classGradient")
    local p = added("nameplate3")
    T.truthy(p.classText and p.classText.sel:IsVisible(), "the gradient artwork is active on its owner")
    return p, p.classText.sel
end

T.test("nameplates: a recycled enemy hides the previous name-art helper on assignment", function()
    local p, helper = gradientVisitor()
    local visitor = stub.units.nameplate3
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    stub.units.nameplate3 = stub.units.nameplate1
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate3")
    T.eq(stub.nameplates.Manager.byUnit.nameplate3, p)
    T.eq(p.name:GetAlpha(), 1)
    T.falsy(helper:IsShown(), "hide the inactive helper before the first frame")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate3")
    stub.units.nameplate3 = visitor
    T.eq(added("nameplate3"), p)
    T.eq(p.classText.sel, helper)
    T.truthy(helper:IsVisible(), "the same helper returns for the next eligible occupant")
end)

T.test("nameplates: disabling gradient names hides their helper on the current plate", function()
    local p, helper = gradientVisitor()
    DaylightUI:Set("Nameplates", "nameColor", "reaction")
    stub.RunTimers()
    T.eq(p.name:GetAlpha(), 1)
    T.falsy(helper:IsVisible(), "the inactive artwork left the visible tree")
    DaylightUI:Set("Nameplates", "nameColor", "classGradient")
    stub.RunTimers()
    T.eq(p.classText.sel, helper)
    T.truthy(helper:IsVisible(), "reselecting gradient names restores their artwork")
end)

T.test("nameplates: a hidden class (battlegrounds) still shows its own colors", function()
    local NP = login(function()
        stub.units.nameplate3 = { name = "Rival", isPlayer = true, class = "MAGE", classHidden = true,
            reaction = 2, hostile = true, health = 80, maxHealth = 100 }
    end)
    local DUI = DaylightUI
    local p = added("nameplate3")
    DUI:Set("Nameplates", "healthColor", "classGradient")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    local mage, other = p.classLayers.MAGE, p.classLayers.ROGUE
    T.truthy(mage:IsShown(), "class layers shown")
    T.truthy(issecretvalue(mage.__cell), "the secret id goes straight to the sheet")
    T.eq(mage.__cell.__value, 8, "mage's cell")
    T.truthy(string.find(mage:GetTexture(), "classcell-8.png", 1, true), "mage's sheet")
    local lo, hi = DUI.Gradients.Colors("MAGE")
    T.eq(mage.__gradient[2], lo, "the mage pair"); T.eq(mage.__gradient[3], hi)
    lo = DUI.Gradients.Colors("ROGUE")
    T.eq(other.__gradient[2], lo, "each layer its own class's pair")
    -- The name and guild get a copy per class in its own window, hung off a bar
    -- holding the secret id. The plain ones step aside.
    _G.GetGuildInfo = function(u) if u == "nameplate3" then return "Horde Crew" end end
    DUI:Set("Nameplates", "nameColor", "classGradient")
    stub.RunTimers()
    NP.Plate.UpdateSub(p)
    NP.Plate.UpdateColor(p)
    -- A guild picked its own color: it stays on the plain line.
    NP.cfg.guildColor = "white"
    NP.Plate.UpdateSub(p)
    NP.Plate.UpdateColor(p)
    T.eq(p.sub:GetAlpha(), 1, "a guild in its own color isn't a class copy")
    NP.cfg.guildColor = "class"
    NP.Plate.UpdateSub(p)
    NP.Plate.UpdateColor(p)
    local ct = p.classText
    T.truthy(ct, "class text built")
    T.truthy(issecretvalue(ct.sel.__value), "the secret id goes straight into the bar")
    T.eq(ct.sel.__value.__value, 8)
    T.eq(p.name:GetAlpha(), 0, "plain name steps aside")
    T.eq(p.sub:GetAlpha(), 0, "plain guild steps aside")
    local name = ct.name.MAGE
    T.eq(name.__text, DUI.Gradients.Text("MAGE", "Rival"), "the mage pair's letters, as anywhere else")
    T.eq(ct.name.ROGUE.__text, DUI.Gradients.Text("ROGUE", "Rival"), "each copy its own class")
    T.truthy(name:IsShown() and ct.wins.MAGE:IsShown())
    T.eq(ct.sub.MAGE.__text, "<Horde Crew>")
    T.rgb(ct.sub.MAGE.__textColor, { DUI.Style.ClassColor("MAGE") }, "guild in the class color")
    DUI:Set("Nameplates", "nameColor", "class")
    stub.RunTimers()
    NP.Plate.UpdateSub(p)
    NP.Plate.UpdateColor(p)
    -- A flat class color needs no copies. The game's own (secret) color goes
    -- straight onto the name and guild line, no windows.
    T.falsy(ct.wins.MAGE:IsShown(), "no windows for a flat class color")
    T.eq(p.name:GetAlpha(), 1, "the plain name shows")
    T.truthy(issecretvalue(p.name.__textColor[1]), "in the game's class color, secret")
    T.eq(p.name.__textColor[1].__value, RAID_CLASS_COLORS.MAGE.r, "mage")
    T.truthy(issecretvalue(p.sub.__textColor[1]), "the guild line too")
    T.eq(p.sub:GetAlpha(), 1)
    _G.GetGuildInfo = nil
    -- flat class colors: each layer in its class color
    DUI:Set("Nameplates", "healthColor", "class")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.rgb(mage.__vertex, { DUI.Style.ClassColor("MAGE") }, "flat mage color")
    -- other modes, or a class that isn't hidden: no layers
    DUI:Set("Nameplates", "healthColor", "gradient")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.falsy(mage:IsShown(), "hidden in health-gradient mode")
    DUI:Set("Nameplates", "healthColor", "class")
    stub.RunTimers()
    stub.units.nameplate3.classHidden = nil
    NP.Plate.UpdateColor(p)
    T.falsy(mage:IsShown(), "a known class paints the bar itself")
    T.rgb(p.health.__barColor, { DUI.Style.ClassColor("MAGE") }, "mage")
    T.falsy(ct.wins.MAGE:IsShown(), "and the name itself")
    T.eq(p.name:GetAlpha(), 1)
end)

T.test("nameplates: class gradient names color each letter", function()
    local NP = login()
    local DUI = DaylightUI
    local p = added("nameplate1")
    DUI:Set("Nameplates", "nameColor", "classGradient")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    local t = p.name.__text
    T.truthy(t:find("|cff%x%x%x%x%x%x%S|r"), "letters colored")
    T.eq(t:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""), "Searing Whelp", "same words")
    T.eq(p.name.__textColor[1], 1, "drawn on white")
    DUI:Set("Nameplates", "nameColor", "white")
    stub.RunTimers()
    NP.Plate.UpdateColor(p)
    T.eq(p.name.__text, "Searing Whelp", "plain again")
end)

T.test("nameplates: threat colors are settings", function()
    local NP = login(function() stub.role = "DAMAGER" end)
    local DUI = DaylightUI
    DUI:Set("Nameplates", "threatAggro", { 0, 1, 1 })
    stub.RunTimers()
    local p = added("nameplate1")
    _G.IsInGroup = function() return true end
    _G.UnitThreatSituation = function() return 3 end
    NP.Plate.UpdateColor(p)
    T.rgb(p.health.__barColor, { DUI.Style.Soften(0, 1, 1) }, "pulled, in your color")
    DUI:Set("Nameplates", "threatLost", { 1, 0, 1 })
    stub.RunTimers()
    _G.UnitThreatSituation = function() return 0 end
    NP.Plate.UpdateColor(p)
    T.rgb(p.health.__barColor, { DUI.Style.Soften(1, 0, 1) }, "on someone else, in your color")
    _G.UnitThreatSituation = nil
end)

T.test("nameplates: the last combo pip fills red, its empty part gold like the rest", function()
    local ns = login(function() stub.units.player.class = "ROGUE" end)
    local S = DaylightUI.Style
    local row = ns.Combo.row
    local red = { S.Soften(ns.Combo.FULL_COLOR[1], ns.Combo.FULL_COLOR[2], ns.Combo.FULL_COLOR[3]) }
    local gold = { S.Soften(ns.Combo.COLOR[1], ns.Combo.COLOR[2], ns.Combo.COLOR[3]) }
    T.rgb(row.pips[5].bar.__barColor, red, "the fifth fills red")
    T.rgb(row.pips[4].bar.__barColor, gold)
    T.near(S.BarBack(row.pips[5].bar).__vertex[1], gold[1] * S.BAR_BACK_DIM, 1e-6, "its empty part gold")
end)

T.test("nameplates: the click margin widens the game's plate, in and out of combat alike", function()
    local size
    login(function()
        C_NamePlate.SetNamePlateSize = function(w, h) size = { w, h } end
    end)
    local before = size[1]
    DaylightUI:Set("Nameplates", "clickPad", DaylightUI:Get("Nameplates", "clickPad") + 5)
    stub.RunTimers()
    T.eq(size[1], before + 10 * stub.nameplates.cfg.scale, "5 more each side")
    added("nameplate1")
    T.eq(plates[1].__hit, stub.nameplates.Manager.clickOf[plates[1]], "clicked on the frame covering the game's plate")
end)

T.test("nameplates: stacking or overlapping, the game's own setting", function()
    local set = {}
    login(function()
        Enum.NamePlateStackType = { None = 0, Enemy = 1, Friendly = 2 }
        _G.C_CVar = { SetCVarBitfield = function(name, i, v) set[name .. i] = v end }
    end)
    DaylightUI:Set("Nameplates", "stacking", "stack")
    T.eq(set["nameplateStackingTypes1"], true, "enemies stack")
    T.eq(set["nameplateStackingTypes2"], false)
    DaylightUI:Set("Nameplates", "stacking", "overlap")
    T.eq(set["nameplateStackingTypes1"], false, "they overlap")
end)

-- The game's stacking setting, kept in a table the way the client keeps it.
local function stackWorld(bits)
    Enum.NamePlateStackType = { None = 0, Enemy = 1, Friendly = 2 }
    _G.C_CVar = {
        SetCVarBitfield = function(_, i, v) bits[i] = v end,
        GetCVarBitfield = function(_, i) return bits[i] == true end,
    }
end

T.test("nameplates: enemy plates stack unless you choose otherwise, friendly ones don't", function()
    local bits = {}
    login(function() stackWorld(bits) end)
    T.eq(bits[1], true, "enemies stack as shipped")
    T.falsy(bits[2], "friendly plates overlap")
end)

T.test("nameplates: every plate hands the game its stacking frame, as Platynator does", function()
    local bits = {}
    login(function() stackWorld(bits) end)
    local foe, friend = added("nameplate1"), added("nameplate2")
    T.eq(plates[1].__stack, foe.stack, "an enemy plate hands its frame over")
    T.truthy(foe.stack:IsShown())
    T.eq(plates[2].__stack, friend.stack, "a friendly plate too, though the game doesn't stack those")
    T.truthy(friend.stack:IsShown())
end)

T.test("nameplates: with plates set to overlap the game still has the stacking frame", function()
    local bits = {}
    login(function() stackWorld(bits) end)
    DaylightUI:Set("Nameplates", "stacking", "overlap")
    stub.RunTimers()
    stub.units.nameplate3 = { name = "Scalding Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 }
    local foe = added("nameplate3")
    T.eq(plates[3].__stack, foe.stack, "handed over")
    T.truthy(foe.stack:IsShown())
end)

T.test("nameplates: stacking switched off in the game's own menu leaves the frames handed over", function()
    local bits = {}
    login(function() stackWorld(bits) end)
    local foe = added("nameplate1")
    bits[1] = false
    stub.FireEvent("CVAR_UPDATE", "nameplateStackingTypes")
    stub.RunTimers()
    T.eq(plates[1].__stack, foe.stack)
    T.truthy(foe.stack:IsShown())
end)

T.test("nameplates: a plate reused for another unit shows nothing of the last one, even for a frame", function()
    local realMarker, realGuild = _G.GetRaidTargetIndex, _G.GetGuildInfo
    login(function()
        _G.GetRaidTargetIndex = function(u) if u == "nameplate2" then return 8 end end
        _G.GetGuildInfo = function(u) if u == "nameplate2" then return "Daylight Crew" end end
    end)
    local p = added("nameplate2")
    T.truthy(p.marker:IsShown() and p.sub:IsShown(), "the last unit's marker and guild")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    stub.units.nameplate3 = { name = "Wolf", hostile = true, reaction = 2, health = 50, maxHealth = 100, pct = 50 }
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate3")      -- the frame it comes up: no timers yet
    local q = stub.nameplates.Manager.byUnit.nameplate3
    T.eq(q, p, "the same plate, reused")
    T.falsy(q.marker:IsShown(), "no old raid marker")
    T.falsy(q.sub:IsShown(), "no old guild line")
    T.eq(q.level.__text, "", "no old level")
    T.falsy(q.quest:IsShown())
    T.isnil(q.guild)
    T.eq(q.name.__text, "Wolf", "its own name at once")
    stub.RunTimers()
    T.truthy(q.level.__text ~= "", "its own level the frame after")
    _G.GetRaidTargetIndex, _G.GetGuildInfo = realMarker, realGuild
end)

T.test("nameplates: the bar's end can be straight", function()
    local NP = login()
    DaylightUI:Set("Nameplates", "slant", false)
    stub.RunTimers()
    local p = added("nameplate1")
    T.eq(p.hpCut, 0)
end)

T.test("nameplates: the game setting a new plate's click area keeps it (no hook on the plate)", function()
    login()
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local np = plates[1]
    np:SetHitTestPoints({})   -- the game's own setup, as the plate comes up
    stub.RunTimers()
    T.eq(np.__hit, "the game's", "left as the game set it")
    T.isnil(rawget(np, "__hooked_SetHitTestPoints"))
end)

T.test("nameplates: the game's click insets are cleared, so the whole click frame can be clicked", function()
    local got = {}
    login(function()
        Enum.NamePlateType = { Enemy = 0, Friendly = 1 }
        _G.C_NamePlateManager = { SetNamePlateHitTestInsets = function(k, l, r, t, b) got[k] = { l, r, t, b } end }
    end)
    T.eq(got[0][1], 0); T.eq(got[1][4], 0)
    _G.C_NamePlateManager = nil
end)

T.test("nameplates: the stacking frame carries an unseen fill, so the game can measure it", function()
    login()
    local p = added("nameplate1")
    T.truthy(p.stack.fill, "a fill")
    T.eq(p.stack.fill.__color[4], 0, "never seen")
    T.eq(plates[1].__stack, p.stack)
end)

T.test("nameplates: a friendly player shown by name only, or a corpse, can't be clicked, as in the game", function()
    local cv = {}
    login(function() _G.GetCVar = function(k) return cv[k] end end)
    cv.nameplateShowOnlyNameForFriendlyPlayerUnits = "1"
    stub.units.nameplate2.friend = true
    local friend = added("nameplate2")
    T.truthy(friend)
    T.isnil(plates[2].__hit, "no click area, as the game gives a name-only plate")
    -- Friendly bars on: the game shows the whole plate, and it can be clicked.
    cv.nameplateShowOnlyNameForFriendlyPlayerUnits = "0"
    stub.FireEvent("CVAR_UPDATE", "nameplateShowOnlyNameForFriendlyPlayerUnits")
    T.eq(plates[2].__hit, stub.nameplates.Manager.clickOf[plates[2]], "clickable once it's a whole plate")
    -- A mob that dies with loot: the game shows only its widgets there.
    local foe = added("nameplate1")
    T.truthy(plates[1].__hit)
    stub.units.nameplate1.widgetsOnly = true
    stub.nameplates.Plate.UpdateCorpse(foe)
    T.isnil(plates[1].__hit, "a lootable corpse's plate can't be clicked")
    _G.GetCVar = nil
end)

-- The game shares plate frames from a pool and hands one out as a plate gets
-- its unit, which can be after the addon's event handler ran. Its OnEvent
-- hands the frame out. The last argument stands in for the pool's choice so
-- a test can pick the frame. As in the game's Blizzard_NamePlates: handing a
-- frame out puts it on the plate (AcquireUnitFrame), its SetUnit registers its
-- unit events and sets the plate's click area from its pieces; the options update
-- (UpdateNamePlateOptions, on DISPLAY_SIZE_CHANGED, VARIABLES_LOADED and its
-- option CVars) does the last two for every plate.
local function driver()
    local d = CreateFrame("Frame")
    d.optionCVars = { nameplateShowClassColor = true, nameplateShowFriendlyClassColor = true }
    for _, e in ipairs({ "NAME_PLATE_UNIT_REMOVED", "DISPLAY_SIZE_CHANGED", "VARIABLES_LOADED", "CVAR_UPDATE" }) do
        d:RegisterEvent(e)
    end
    local function setUnit(np)
        np.UnitFrame:RegisterEvent("UNIT_HEALTH")
        np:SetHitTestPoints({})
    end
    function d:OnNamePlateAdded(unit, uf)
        local np = C_NamePlate.GetNamePlateForUnit(unit)
        np.UnitFrame = uf or CreateFrame("Button", nil, np)
        np.UnitFrame:SetParent(np)
        np.UnitFrame:SetAllPoints(np)
        setUnit(np)
    end
    function d:UpdateNamePlateOptions()
        -- The game sets its own plate size here (UpdateNamePlateSize).
        if C_NamePlate.SetNamePlateSize then C_NamePlate.SetNamePlateSize(110, 45) end
        for _, np in pairs(plates) do
            if np.UnitFrame then setUnit(np) end
        end
    end
    d:SetScript("OnEvent", function(self, event, unit, uf)
        if event == "NAME_PLATE_UNIT_ADDED" then self:OnNamePlateAdded(unit, uf)
        elseif event == "DISPLAY_SIZE_CHANGED" or event == "VARIABLES_LOADED" then self:UpdateNamePlateOptions()
        elseif event == "CVAR_UPDATE" and self.optionCVars[unit] then self:UpdateNamePlateOptions()
        end
    end)
    _G.NamePlateDriverFrame = d
end
local function handOut(unit, uf)
    NamePlateDriverFrame:GetScript("OnEvent")(NamePlateDriverFrame, "NAME_PLATE_UNIT_ADDED", unit, uf)
end
local function driverEvent(event, ...)
    NamePlateDriverFrame:GetScript("OnEvent")(NamePlateDriverFrame, event, ...)
end

T.test("nameplates: the frame the game hands a plate after our handler is taken off too", function()
    login(driver)
    added("nameplate1")
    handOut("nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local np, uf = plates[1], plates[1].UnitFrame
    T.falsy(uf:GetParent() == np, "the game's new frame off its plate under ours")
    T.falsy(uf:IsEventRegistered("UNIT_HEALTH"), "and quiet")
    T.eq(np.__hit, stub.nameplates.Manager.clickOf[np], "the click area set by the game is ours again")
    -- The same frame handed to the same plate again: the game puts it back, the addon doesn't.
    handOut("nameplate1", uf)
    T.falsy(uf:GetParent() == np, "and kept off")
    T.eq(np.__hit, stub.nameplates.Manager.clickOf[np])
end)

T.test("nameplates: the game's driver keeps its events and our plates are taken back after it", function()
    local NP = login(driver)
    for _, e in ipairs({ "DISPLAY_SIZE_CHANGED", "CVAR_UPDATE", "NAME_PLATE_UNIT_REMOVED" }) do
        T.truthy(NamePlateDriverFrame:IsEventRegistered(e), e .. " left to the game")
    end
    added("nameplate1")
    added("nameplate2")
    -- Each options update gives every frame its click area back, and it's taken off again right after.
    for _, args in ipairs({ { "VARIABLES_LOADED" }, { "DISPLAY_SIZE_CHANGED" }, { "CVAR_UPDATE", "nameplateShowClassColor" } }) do
        driverEvent(unpack(args))
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        for i = 1, 2 do
            T.falsy(plates[i].UnitFrame:IsEventRegistered("UNIT_HEALTH"), args[1] .. " " .. i .. ": quiet again")
            T.eq(plates[i].__hit, NP.Manager.clickOf[plates[i]], args[1] .. " " .. i .. ": clicked on ours again")
            T.falsy(plates[i].UnitFrame:GetParent() == plates[i], args[1] .. " " .. i .. ": still off its plate")
        end
    end
    -- Any other CVar leaves the plates alone.
    local reclaim, ran = NP.Manager.Reclaim, 0
    NP.Manager.Reclaim = function() ran = ran + 1 end
    driverEvent("CVAR_UPDATE", "cameraDistanceMaxZoomFactor")
    NP.Manager.Reclaim = reclaim
    T.eq(ran, 0, "not taken back for a CVar the driver ignores")
end)

T.test("nameplates: the screen or UI scale changing keeps the plate size, written once", function()
    local sizes = 0
    login(function() C_NamePlate.SetNamePlateSize = function() sizes = sizes + 1 end end)
    for _, e in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do
        local before = sizes
        stub.FireEvent(e)
        stub.RunTimers()
        T.eq(sizes, before, e .. ": the same size, nothing written")
    end
    -- The game sets its own size again from these two settings (its CVar callbacks).
    local before = sizes
    stub.FireEvent("CVAR_UPDATE", "nameplateAuraScale")
    stub.RunTimers()
    T.truthy(sizes > before, "after the aura scale changed")
end)

T.test("nameplates: no hook on the game's plate frame's own methods", function()
    login(driver)
    local real = _G.hooksecurefunc
    local hooked = {}
    _G.hooksecurefunc = function(a, b, ...)
        if type(a) == "table" then hooked[#hooked + 1] = tostring(b) end
        return real(a, b, ...)
    end
    added("nameplate1")
    handOut("nameplate1")
    _G.hooksecurefunc = real
    T.eq(#hooked, 0, "hooked: " .. tostring(hooked[1]))
end)

T.test("nameplates: a held frame handed to a plate without ours is the game's again", function()
    login(driver)
    added("nameplate1")
    local uf = plates[1].UnitFrame
    T.falsy(uf:IsEventRegistered("UNIT_HEALTH"), "off under ours")
    T.eq(uf.WidgetContainer:GetParent(), plates[1])
    -- The game takes the plate back before the addon hears of it, and gives its
    -- frame to a plate the addon doesn't take (the unit is gone).
    stub.units.nameplate3 = { name = "Searing Whelp", hostile = true, reaction = 2, health = 50, maxHealth = 100 }
    handOut("nameplate3", uf)
    T.falsy(stub.nameplates.Manager.byUnit.nameplate3, "ours isn't on it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(uf:GetParent(), plates[3], "on the plate the game gave it")
    T.truthy(uf:IsVisible(), "drawn")
    T.truthy(uf:IsEventRegistered("UNIT_HEALTH"), "its unit events, from the game")
    T.truthy(uf:IsEventRegistered("UPDATE_MOUSEOVER_UNIT"), "and those it registered when it was made")
    T.eq(uf.WidgetContainer:GetParent(), uf, "its widgets back on it")
    T.eq(plates[3].__hit, "the game's", "clicked where the game says")
    T.falsy(stub.nameplates.Manager.IsHeld(uf))
end)

T.test("nameplates: refusing an attach gives back a native frame held by an earlier handout", function()
    local NP = login(function()
        stub.units.nameplate2 = nil -- one game plate and one existing assignment
        driver()
    end)
    local M, P = NP.Manager, NP.Plate
    local old = M.byUnit.nameplate1
    T.truthy(old and old:IsVisible(), "an assignment is still present at handout")
    local np = plates[1]
    handOut("nameplate1")
    local uf = np.UnitFrame
    T.eq(M.byUnit.nameplate1, old, "the driver handout has not replaced our assignment yet")
    T.truthy(M.IsHeld(uf), "the handout parked the current native frame under ours")
    T.falsy(uf:IsVisible())

    -- Attach succeeds, but its usability check fails without reporting an error.
    -- Inject only after attach: removal must first return the old frame to the pool.
    local attach, attempts = P.Attach, 0
    local rejected, getScale
    P.Attach = function(p, nameplate)
        attempts = attempts + 1
        attach(p, nameplate)
        if attempts == 1 then
            rejected, getScale = p, p.GetEffectiveScale
            function p:GetEffectiveScale()
                if self:GetParent() == nameplate then error("forbidden") end
                return getScale(self)
            end
        end
    end
    M.Added("nameplate1")
    -- End the refusal before Sync: the refusal cache, not an ongoing API failure,
    -- must prevent retrying this game plate on every reconciliation pass.
    if rejected then rejected.GetEffectiveScale = getScale end
    M.Sync()
    M.Sync()
    P.Attach = attach

    T.eq(rejected, old, "the previous assignment was removed and its frame reused")
    T.eq(attempts, 1, "two sync passes do not retry a refused plate")
    T.isnil(M.byUnit.nameplate1, "no own plate was installed")
    T.truthy(uf:IsVisible(), "the held native frame is visible after the rejected attach")
    T.eq(uf:GetParent(), np, "the current native frame is back on its game plate")
    T.falsy(M.IsHeld(uf), "ownership was returned to the game")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: giving an active frame back restores its nameplate-specific events", function()
    local NP = login()
    local p = added("nameplate1")
    local np, uf = p.nameplate, p.gameFrame
    uf.unit = "nameplate1"
    NP.Manager.GiveBackFrame(uf, np)
    T.truthy(uf:IsEventRegistered("UNIT_FACTION"), "faction changes are observed again")
    T.eq(uf.__unitEvents.UNIT_FACTION[1], "nameplate1", "filtered to this unit")
    T.eq(uf.__unitEvents.UNIT_FACTION[2], "player", "and the player")
    T.truthy(uf:IsEventRegistered("NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED"), "camera changes are observed again")
    T.eq(uf.__unitEvents.NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED[1], "nameplate1", "filtered to this unit")
    T.truthy(uf:IsEventRegistered("PLAYER_FOCUS_CHANGED"), "focus changes are observed again")
    T.truthy(uf:IsEventRegistered("RAID_TARGET_UPDATE"), "raid target changes are observed again")
end)

T.test("options: nameplates are split into tabs and every setting has one home", function()
    login()
    local section
    for _, s in ipairs(DaylightUI.Options.Sections()) do
        if s.id == "Nameplates" then section = s end
    end
    T.truthy(section, "a Nameplates section")
    T.truthy(#section.pages >= 5, "several tabs")
    local seen = {}
    for _, page in ipairs(section.pages) do
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items) do
                if item.key then
                    T.falsy(seen[item.key], "only once: " .. item.key)
                    seen[item.key] = true
                end
            end
        end
    end
    T.truthy(seen.targetOutline and seen["friendly.myBuffs"] and seen.kickStyle, "nothing dropped")
end)

T.test("options: nameplates are split into tabs and every setting has one home", function()
    login()
    local section
    for _, s in ipairs(DaylightUI.Options.Sections()) do
        if s.id == "Nameplates" then section = s end
    end
    T.truthy(section, "a Nameplates section")
    T.truthy(#section.pages >= 5, "several tabs")
    local seen = {}
    for _, page in ipairs(section.pages) do
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items) do
                if item.key then
                    T.falsy(seen[item.key], "only once: " .. item.key)
                    seen[item.key] = true
                end
            end
        end
    end
    T.truthy(seen.targetOutline and seen["friendly.myBuffs"] and seen.kickStyle, "nothing dropped")
end)
