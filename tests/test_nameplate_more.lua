local stub = require("stub")

-- Nameplate pieces built on the threat, cast and group answers: plate size by
-- threat, the interrupt-ready mark, execute icons, the group focus mark and the
-- cast's target.

local plates

local function newPlate(i)
    local np = CreateFrame("Frame", "NamePlate" .. i, UIParent)
    np.UnitFrame = CreateFrame("Button", nil, np)
    np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    function np:CanChangeHitTestPoints() return true end
    function np:SetAllHitTestPoints(f) self.__hit = f end
    function np:SetHitTestPoints() self.__hit = "the game's" end
    function np:ClearAllHitTestPoints() self.__hit = nil end
    function np:SetStackingBoundsFrame(f) self.__stack = f end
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
    _G.IsInInstance = function() return false end
    _G.UnitGroupRolesAssigned = function() return stub.role or "DAMAGER" end
    stub.units = {
        player = { name = "Me", class = "WARRIOR", isPlayer = true },
        nameplate1 = { name = "Searing Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 },
        nameplate2 = { name = "Dark Hound", hostile = true, reaction = 2, health = 90, maxHealth = 100, pct = 90 },
    }
end

local function login(before)
    stub.Load({ nameplates = true, before = function()
        world()
        if before then before() end
    end })
    stub.RunTimers()
    return stub.nameplates
end

local function added(unit)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", unit)
    stub.RunTimers()
    return stub.nameplates.Manager.byUnit[unit]
end

local function threatOn(unit, status, scaled)
    stub.units[unit].threatList = { player = { status = status, scaled = scaled or 0, raw = 0, value = 0 } }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", unit)
end

T.test("nameplates: plate size by threat is off as shipped and works without threat colors", function()
    local NP = login(function() stub.role = "TANK" end)
    T.eq(NP.DEFAULTS.threatSize, false, "off as shipped")
    local p = added("nameplate1")
    local ui = UIParent:GetEffectiveScale()
    stub.inGroup = true
    threatOn("nameplate1", 0, 40)
    T.near(p:GetScale(), ui, 1e-6, "off: normal size")
    DaylightUI:Set("Nameplates", "threat", false)
    DaylightUI:Set("Nameplates", "threatSize", true)
    stub.RunTimers()
    threatOn("nameplate1", 0, 40)
    T.near(p:GetScale(), ui * NP.DEFAULTS.threatSizeLost, 1e-6, "a tank who lost it: big")
    threatOn("nameplate1", 2, 100)
    T.near(p:GetScale(), ui * NP.DEFAULTS.threatSizeWarn, 1e-6, "about to lose it")
    threatOn("nameplate1", 3, 100)
    T.near(p:GetScale(), ui * NP.DEFAULTS.threatSizeAggro, 1e-6, "held: small")
    stub.units.nameplate1.threatList = nil
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.near(p:GetScale(), ui, 1e-6, "out of the fight: normal")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.inGroup = false
    stub.role = nil
end)

T.test("nameplates: a threat size change is one zoom, never a new layout, and your target keeps its own size", function()
    local NP = login(function() stub.role = "TANK" end)
    DaylightUI:Set("Nameplates", "threatSize", true)
    stub.RunTimers()
    local p = added("nameplate1")
    local ui = UIParent:GetEffectiveScale()
    stub.inGroup = true
    threatOn("nameplate1", 3, 100)
    local laid = p.laid
    local gen = laid.gen
    local layouts = 0
    local real = NP.Body.Layout
    NP.Body.Layout = function(...) layouts = layouts + 1; return real(...) end
    threatOn("nameplate1", 0, 40)
    NP.Body.Layout = real
    T.eq(layouts, 0, "no borders redrawn")
    T.eq(p.laid.gen, gen, "the layout cache kept")
    T.near(p:GetScale(), ui * NP.DEFAULTS.threatSizeLost, 1e-6)
    -- Your target: its own size wins.
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(p:GetScale(), ui * NP.DEFAULTS.target.scale, 1e-6, "the target's size, not the threat's")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.near(p:GetScale(), ui * NP.DEFAULTS.threatSizeLost, 1e-6, "no longer your target: back to its threat size")
    -- Switched off: every plate back to normal.
    DaylightUI:Set("Nameplates", "threatSize", false)
    stub.RunTimers()
    T.near(p:GetScale(), ui, 1e-6, "off: normal")
    stub.inGroup = false
    stub.role = nil
end)

T.test("nameplates: plate size by threat in a boss fight, where the numbers are secret", function()
    local NP = login(function() stub.role = "TANK" end)
    DaylightUI:Set("Nameplates", "threatSize", true)
    stub.RunTimers()
    local p = added("nameplate1")
    local ui = UIParent:GetEffectiveScale()
    stub.inGroup = true
    stub.units.nameplate1.boss = true
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    threatOn("nameplate1", 0, 40)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.near(p:GetScale(), ui * NP.DEFAULTS.threatSizeLost, 1e-6, "the state stays plain: sized")
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
    stub.units.nameplate1.boss = nil
    stub.inGroup = false
    stub.role = nil
end)

-- Your interrupt: Pummel known, berserker stance, its cooldown per test.
local function kicker(cd)
    stub.knownSpells[6552] = true
    _G.GetShapeshiftForm = function() return 3 end
    _G.C_Spell.GetSpellCooldown = function(id)
        return { isActive = cd.on == true, isOnGCD = cd.gcd, isEnabled = true, startTime = 0, duration = 0 }
    end
    _G.C_Spell.GetSpellCooldownDuration = function(id) return cd.d end
end

local function span(from, to, secret)
    local d = C_DurationUtil.CreateDuration()
    if secret then d:SetTimeSpan(stub.Secret(from), stub.Secret(to)) else d:SetTimeSpan(from, to) end
    return d
end

T.test("DUI.Interrupt: your class's interrupt, by rank and stance", function()
    login()
    local I = DaylightUI.Interrupt
    stub.knownSpells = {}
    stub.knownSpells[6552], stub.knownSpells[6554] = true, true
    stub.knownSpells[72] = true
    _G.GetShapeshiftForm = function() return 3 end
    stub.FireEvent("SPELLS_CHANGED")
    T.eq(I.Spell(), 6554, "berserker: the highest Pummel")
    _G.GetShapeshiftForm = function() return 2 end
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM")
    T.eq(I.Spell(), 72, "defensive: Shield Bash")
    _G.GetShapeshiftForm = function() return 1 end
    stub.knownSpells[72] = nil
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM")
    T.isnil(I.Spell(), "battle stance with no Shield Bash: none")
    T.isnil(I.Ready(), "no interrupt: no answer")
    stub.knownSpells = {}
    _G.GetShapeshiftForm = nil
end)

T.test("DUI.Interrupt: a global cooldown alone doesn't wake the cast bars", function()
    login()
    local cd = { on = false }
    kicker(cd)
    stub.FireEvent("SPELLS_CHANGED")
    local told = 0
    DaylightUI.On("InterruptChanged", function() told = told + 1 end)
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    T.eq(told, 1, "still ready: told once")
    cd.on = true
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    T.eq(told, 2, "used: told once more")
    local saved = _G.C_Spell.GetSpellCooldown
    _G.C_Spell.GetSpellCooldown = function()
        return { isActive = true, isEnabled = true, startTime = stub.Secret(1), duration = stub.Secret(2) }
    end
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    T.eq(told, 3, "secret times can't be compared: the first of a frame told at once")
    stub.RunTimers()
    T.eq(told, 4, "the rest of that frame folded into one more")
    _G.C_Spell.GetSpellCooldown = saved
    stub.knownSpells = {}
    _G.GetShapeshiftForm = nil
end)

T.test("nameplates: the interrupt mark sits where your interrupt comes back, only while it's on cooldown", function()
    local NP = login()
    local cd = { on = true }
    kicker(cd)
    stub.FireEvent("SPELLS_CHANGED")
    T.eq(NP.DEFAULTS.castKickMark, false, "off as shipped")
    DaylightUI:Set("Nameplates", "castKickMark", true)
    stub.RunTimers()
    local p = added("nameplate1")
    local now = GetTime()
    cd.d = span(now - 5, now + 1)
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, duration = span(now, now + 3) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local m = p.cast.kickMark
    T.truthy(m.clip:IsShown(), "on cooldown: the mark shows")
    local lo, hi = m.probe:GetMinMaxValues()
    T.eq(stub.Plain(lo), now, "over the cast's span (the cast's times are always secret)")
    T.eq(stub.Plain(hi), now + 3)
    T.eq(stub.Plain(m.probe:GetValue()), now + 1, "at the moment it's ready")
    T.eq(m.clip:GetNumPoints(), 4, "clipped to the part still to come")
    -- Ready now: no mark.
    cd.on = false
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.RunTimers()
    T.falsy(m.clip:IsShown(), "ready: gone")
    -- Only the global cooldown: ready too.
    cd.on, cd.gcd = true, true
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.falsy(m.clip:IsShown(), "the global cooldown alone: no mark")
    cd.gcd = nil
    -- Off: never.
    DaylightUI:Set("Nameplates", "castKickMark", false)
    stub.RunTimers()
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.falsy(m.clip:IsShown(), "switched off")
    DaylightUI:Set("Nameplates", "castKickMark", true)
    stub.RunTimers()
    -- The cast ends: the mark goes with it.
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.truthy(m.clip:IsShown())
    stub.units.nameplate1.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate1")
    stub.RunTimers()
    T.falsy(m.clip:IsShown(), "cast over: gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.knownSpells = {}
end)

T.test("nameplates: the interrupt mark in a boss fight, every time secret, is placed without touching them", function()
    login()
    DaylightUI:Set("Nameplates", "castKickMark", true)
    stub.RunTimers()
    local cd = { on = true }
    kicker(cd)
    stub.FireEvent("SPELLS_CHANGED")
    local p = added("nameplate1")
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    local now = GetTime()
    cd.d = span(now - 5, now + 1, true)
    stub.units.nameplate1.cast = { name = "Fireball", texture = 1, duration = span(now, now + 3, true) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local m = p.cast.kickMark
    T.truthy(m.clip:IsShown(), "shown")
    T.eq(stub.Plain(m.probe:GetValue()), now + 1, "the secret end time went in whole")
    -- Channels drain: the mark comes from the far end.
    stub.units.nameplate1.cast = nil
    stub.units.nameplate1.channel = { name = "Drain Life", texture = 1, duration = span(now, now + 3, true) }
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(m.probe:GetReverseFill(), "a channel's mark counts from the other end")
    stub.units.nameplate1.channel = nil
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
    stub.knownSpells = {}
end)

-- As in the client, the execute curve is evaluated inside the game and the answer
-- comes back secret. Runs fn(alpha) with that in place.
local function withExecuteCurves(fn)
    local saved = { curves = _G.C_CurveUtil, pct = _G.UnitHealthPercent }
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
    _G.UnitHealthPercent = function(u, predicted, curve)
        if type(curve) ~= "table" or not curve.Eval then return saved.pct(u, predicted, curve) end
        local x = stub.units[u]
        return stub.Secret(curve:Eval(stub.Plain(x.health) / stub.Plain(x.maxHealth)))
    end
    local function alpha(t)
        local a = t:GetAlpha()
        if type(a) == "table" then return stub.Plain(a) end
        return a
    end
    local ok, err = pcall(fn, alpha)
    _G.C_CurveUtil, _G.UnitHealthPercent = saved.curves, saved.pct
    if not ok then error(err, 0) end
end

-- The stub stores anchors without resolving a status bar's height.
local function fillPixels(p)
    local _, _, _, _, top = p.health:GetPoint(1)
    local _, _, _, _, bottom = p.health:GetPoint(2)
    return (p.hp:GetHeight() + top - bottom) / DaylightUI.Pixel.Unit(p.hp)
end

T.test("nameplates: learning Execute keeps fill on a compact target", function()
    local NP = login(function()
        stub.SetScreen(1366, 768, 1)
        stub.knownSpells = { [5308] = true }
        stub.units.nameplate1.health, stub.units.nameplate1.pct = 100, 100
    end)
    DaylightUI:Set("Nameplates", "execute", "auto")
    DaylightUI:Set("Nameplates", "height", 4)
    DaylightUI:Set("Nameplates", "target.scale", 0.5)
    stub.RunTimers()
    local p = added("nameplate1")
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(fillPixels(p) >= 1, "visible before training")
    stub.knownSpells[20658] = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    T.eq(NP.Plate.ExecuteSpell(), 20658)
    stub.knownSpells = {}
    T.truthy(fillPixels(p) >= 1, "visible after learning the next rank")
end)

T.test("nameplates: compact health fill survives a display height change", function()
    login(function() stub.SetScreen(2560, 1440, 1) end)
    DaylightUI:Set("Nameplates", "height", 4)
    DaylightUI:Set("Nameplates", "scale", 0.5)
    stub.RunTimers()
    local p = added("nameplate1")
    T.truthy(fillPixels(p) >= 1, "visible before the display changes")
    stub.SetScreen(1366, 768, 1)
    stub.FireEvent("DISPLAY_SIZE_CHANGED")
    stub.RunTimers()
    T.truthy(fillPixels(p) >= 1, "existing plate after repaint")
    T.truthy(fillPixels(added("nameplate2")) >= 1, "fresh plate at the new height")
end)

T.test("nameplates: execute range on Your class for a priest once Shadow Word: Death is known", function()
    login(function() stub.units.player.class = "PRIEST" end)
    stub.knownSpells = {}
    DaylightUI:Set("Nameplates", "execute", "auto")
    stub.RunTimers()
    local p = added("nameplate1")
    T.falsy(p.exec:IsShown(), "no Shadow Word: Death: nothing")
    stub.knownSpells[1309595] = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    T.truthy(p.exec:IsShown(), "learned: shown")
    T.eq(stub.nameplates.Plate.ExecuteSpell(), 1309595)
    stub.knownSpells = {}
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the execute range as your finisher's icon by the bar, lit only in range", function()
    withExecuteCurves(function(alpha)
        local NP = login()
        stub.knownSpells = {}
        stub.knownSpells[20660] = true
        local asked
        _G.C_Spell.GetSpellTexture = function(id) asked = id; return 1000 + id end
        DaylightUI:Set("Nameplates", "execute", "auto")
        DaylightUI:Set("Nameplates", "executeStyle", "icon")
        stub.RunTimers()
        local p = added("nameplate1")
        local f, e = p.execIcon, p.exec
        T.truthy(f:IsShown(), "the icon is there")
        T.eq(asked, 20660, "the rank you know")
        T.eq(f.icon:GetTexture(), 21660)
        T.eq(e.hotTex, f, "the icon is what lights")
        T.falsy(e.band:IsShown(), "no band")
        T.falsy(e.lit:IsShown(), "nothing else lights")
        T.truthy(e.line:IsShown(), "the line stays")
        T.eq(alpha(f), 0, "at 60%: unseen")
        stub.units.nameplate1.health = stub.Secret(15)
        stub.FireEvent("UNIT_HEALTH", "nameplate1")
        T.eq(alpha(f), 1, "at 15%: seen")
        -- It sits past the bar's end like the skull, which goes past it.
        local point, rel = f:GetPoint(1)
        T.eq(rel, p.hp, "beside the bar")
        T.eq(select(2, p.dotSkull:GetPoint(1)), f, "the DoT skull past it")
        DaylightUI:Set("Nameplates", "executeStyle", "band")
        stub.RunTimers()
        T.falsy(f:IsShown(), "another style: gone")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        stub.knownSpells = {}
    end)
end)

T.test("nameplates: the execute glow and spark light with the band, only in range", function()
    withExecuteCurves(function(alpha)
        local NP = login()
        DaylightUI:Set("Nameplates", "execute", "on")
        DaylightUI:Set("Nameplates", "executeGlow", true)
        DaylightUI:Set("Nameplates", "executeSpark", true)
        DaylightUI:Set("Nameplates", "executeTexture", "stripes")
        stub.RunTimers()
        local p = added("nameplate1")
        local e = p.exec
        T.truthy(e.glow and e.glow:IsShown(), "the glow is there")
        T.truthy(e.spark:IsShown(), "the spark is there")
        T.eq(e.lit:GetTexture(), NP.Plate.EXECUTE_FILES.stripes, "striped band")
        T.eq(e.lit.__wrap, "REPEAT", "the stripes tile")
        T.eq(alpha(e.glow), 0, "at 60%: no glow")
        T.eq(alpha(e.spark), 0, "at 60%: no spark")
        stub.units.nameplate1.health = stub.Secret(15)
        stub.FireEvent("UNIT_HEALTH", "nameplate1")
        T.eq(alpha(e.lit), 1, "at 15%: the band")
        T.eq(alpha(e.glow), 1, "at 15%: the glow")
        T.eq(alpha(e.spark), 1, "at 15%: the spark")
        -- Line only: no band, the extras still light.
        DaylightUI:Set("Nameplates", "executeStyle", "line")
        stub.RunTimers()
        T.eq(e.lights[1], e.glow, "the glow leads with no band")
        T.eq(alpha(e.spark), 1, "still lit")
        -- Bar texture: the execute range's own pick.
        DaylightUI:Set("Nameplates", "executeStyle", "band")
        DaylightUI:Set("Nameplates", "executeTexture", "bar")
        DaylightUI:Set("Nameplates", "media.execute", "glass")
        stub.RunTimers()
        T.eq(e.lit:GetTexture(), DaylightUI.Media.Fetch("statusbar", "glass"), "its own bar texture")
        T.falsy(e.lit.__wrap == "REPEAT", "stretched, not tiled")
        -- The faint band's brightness, up to full.
        local function bandAlpha() local _, _, _, a = e.band:GetVertexColor(); return a end
        T.eq(bandAlpha(), 0.1, "faint by default")
        DaylightUI:Set("Nameplates", "executeRestStrength", 1)
        stub.RunTimers()
        T.eq(bandAlpha(), 1, "full when turned all the way up")
        T.truthy(e.band:IsShown(), "shown out of range too")
        DaylightUI:Set("Nameplates", "executeGlow", false)
        DaylightUI:Set("Nameplates", "executeSpark", false)
        stub.RunTimers()
        T.falsy(e.glow:IsShown(), "glow off")
        T.falsy(e.spark:IsShown(), "spark off")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end)

T.test("nameplates: a new finisher rank updates its icon without laying every plate out again", function()
    local NP = login(function() stub.knownSpells = { [20658] = true } end)
    local oldTexture = C_Spell.GetSpellTexture
    C_Spell.GetSpellTexture = function(id) return 1000 + id end
    DaylightUI:Set("Nameplates", "execute", "auto")
    DaylightUI:Set("Nameplates", "executeStyle", "icon")
    stub.RunTimers()
    local p = added("nameplate1")
    T.eq(p.execIcon.icon:GetTexture(), 21658)
    local refreshes, oldRefresh = 0, NP.Manager.Refresh
    NP.Manager.Refresh = function(...) refreshes = refreshes + 1; return oldRefresh(...) end
    stub.knownSpells[20660] = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    local texture = p.execIcon.icon:GetTexture()
    NP.Manager.Refresh, C_Spell.GetSpellTexture, stub.knownSpells = oldRefresh, oldTexture, {}
    T.eq(texture, 21660, "the new rank's icon")
    T.eq(refreshes, 0, "no full refresh")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the execute band comes and goes with the finisher without a full refresh", function()
    local NP = login(function() stub.units.player.class = "PRIEST" end)
    stub.knownSpells = {}
    DaylightUI:Set("Nameplates", "execute", "auto")
    stub.RunTimers()
    local p = added("nameplate1")
    local refreshes, oldRefresh = 0, NP.Manager.Refresh
    NP.Manager.Refresh = function(...) refreshes = refreshes + 1; return oldRefresh(...) end
    stub.knownSpells[1309595] = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    local learned = p.exec:IsShown()
    stub.knownSpells = {}
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    NP.Manager.Refresh = oldRefresh
    T.truthy(learned, "learned: shown")
    T.falsy(p.exec:IsShown(), "unlearned: gone")
    T.eq(refreshes, 0, "no full refresh")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a plate added before its unit's name and health arrive reads them a frame later", function()
    login()
    local u = stub.units.nameplate1
    u.name, u.health, u.pct = nil, 0, 0
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
    local p = stub.nameplates.Manager.byUnit.nameplate1
    stub.FireEvent("UNIT_HEALTH", "nameplate1")
    stub.FireEvent("UNIT_NAME_UPDATE", "nameplate1")
    -- The data settles with no event of its own.
    u.name, u.health, u.pct = "Searing Whelp", 60, 60
    stub.RunTimers()
    T.eq(stub.Text(p.name), "Searing Whelp")
    T.eq(stub.Plain(p.health:GetValue()), 60)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the group focus mark goes over the enemy most of your party targets, counted after a burst", function()
    local NP = login()
    T.eq(NP.DEFAULTS.groupFocus, false, "off as shipped")
    DaylightUI:Set("Nameplates", "groupFocus", true)
    stub.RunTimers()
    local a, b = added("nameplate1"), added("nameplate2")
    stub.units.nameplate1.guid = "Creature-1"
    stub.units.nameplate2.guid = "Creature-2"
    stub.SetGroup(true)
    stub.units.party1 = { name = "Ann", isPlayer = true, class = "MAGE" }
    stub.units.party2 = { name = "Bo", isPlayer = true, class = "ROGUE" }
    stub.units.party1target = stub.units.nameplate2
    stub.units.party2target = stub.units.nameplate2
    stub.units.target = stub.units.nameplate1
    stub.FireEvent("UNIT_TARGET", "party1")
    stub.FireEvent("UNIT_TARGET", "party2")
    T.falsy(b.focusOn, "nothing at once: counted after the burst")
    stub.RunTimers()
    T.truthy(b.focusOn, "two on the hound: marked")
    T.falsy(a.focusOn, "your own target alone: no")
    T.truthy(b.focusMark[1]:IsShown())
    local r = b.focusMark[1]:GetVertexColor()
    T.near(r, (DaylightUI.Style.Accent()), 1e-6, "in the accent")
    -- A tie marks nothing.
    stub.units.party2target = stub.units.nameplate1
    stub.FireEvent("UNIT_TARGET", "party2")
    stub.RunTimers()
    T.truthy(a.focusOn, "you and Bo on the whelp: it")
    T.falsy(b.focusOn)
    stub.units.party3 = { name = "Cy", isPlayer = true, class = "PRIEST" }
    stub.units.party3target = stub.units.nameplate2
    stub.FireEvent("UNIT_TARGET", "party3")
    stub.RunTimers()
    T.falsy(a.focusOn, "two and two: no mark")
    T.falsy(b.focusOn)
    -- A mob changing its target doesn't count anything.
    local queued = 0
    local real = NP.Manager.CountFocus
    NP.Manager.CountFocus = function() queued = queued + 1; return real() end
    stub.FireEvent("UNIT_TARGET", "nameplate1")
    stub.RunTimers()
    T.eq(queued, 0, "a plate's own target change: ignored")
    NP.Manager.CountFocus = real
    -- Solo, or switched off: none.
    stub.units.party3target = stub.units.nameplate1
    stub.FireEvent("UNIT_TARGET", "party3")
    stub.RunTimers()
    T.truthy(a.focusOn)
    DaylightUI:Set("Nameplates", "groupFocus", false)
    stub.RunTimers()
    T.falsy(a.focusOn, "off: gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.SetGroup(false)
    for _, k in ipairs({ "party1", "party2", "party3", "party1target", "party2target", "party3target", "target" }) do stub.units[k] = nil end
end)

T.test("nameplates: no group focus mark in a battleground, where who's who is secret", function()
    login()
    DaylightUI:Set("Nameplates", "groupFocus", true)
    stub.RunTimers()
    local a = added("nameplate1")
    stub.units.nameplate1.guid = "Creature-1"
    stub.SetGroup(true)
    stub.units.party1 = { name = "Ann", isPlayer = true, class = "MAGE" }
    stub.units.party1target = stub.units.nameplate1
    stub.units.target = stub.units.nameplate1
    stub.SetRestriction("PvPMatch", true)
    stub.FireEvent("UNIT_TARGET", "party1")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(a.focusOn, "secret GUIDs match nothing")
    stub.SetRestriction("PvPMatch", false)
    stub.FireEvent("UNIT_TARGET", "party1")
    stub.RunTimers()
    T.truthy(a.focusOn, "out of it: marked")
    stub.SetGroup(false)
    stub.units.party1, stub.units.party1target, stub.units.target = nil, nil, nil
end)

T.test("nameplates: the cast bar names who the cast is aimed at, in their class color, secret names and all", function()
    local NP = login()
    T.eq(NP.DEFAULTS.castTarget, false, "off as shipped")
    DaylightUI:Set("Nameplates", "castTarget", true)
    stub.RunTimers()
    -- The client always answers these secret.
    local aimed = { name = "Jaina", class = "MAGE" }
    _G.UnitSpellTargetName = function() if aimed.name then return stub.Secret(aimed.name) end end
    _G.UnitSpellTargetClass = function() if aimed.class then return stub.Secret(aimed.class) end end
    local realColor = _G.C_ClassColor
    _G.C_ClassColor = { GetClassColor = function(cls)
        if stub.Plain(cls) == "MAGE" then return { r = stub.Secret(0.25), g = stub.Secret(0.78), b = stub.Secret(0.92) } end
    end }
    local p = added("nameplate1")
    stub.EnterCombat()
    stub.units.nameplate1.cast = { name = "Frostbolt", texture = 1, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local fs = p.cast.target
    T.truthy(fs:IsShown())
    T.eq(stub.Text(fs), "Jaina", "the secret name, written whole")
    local r, g = fs:GetTextColor()
    while type(g) == "table" do g = stub.Plain(g) end -- a secret color reads back secret
    T.near(g, 0.78, 1e-6, "in the game's class color")
    -- An NPC or no target: white, or empty.
    aimed.class = nil
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    local w = fs:GetTextColor()
    while type(w) == "table" do w = stub.Plain(w) end
    T.near(w, DaylightUI.Style.INK.VALUE[1], 1e-6, "no class: white")
    aimed.name = nil
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(stub.Text(fs), "", "an area spell: nothing")
    -- Off (settings apply after the fight): hidden, the spell name reaching the time again.
    stub.LeaveCombat()
    DaylightUI:Set("Nameplates", "castTarget", false)
    stub.RunTimers()
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.falsy(fs:IsShown(), "switched off")
    T.eq(select(2, p.cast.text:GetPoint(2)), p.cast.time, "the spell name runs to the time")
    _G.UnitSpellTargetName, _G.UnitSpellTargetClass, _G.C_ClassColor = nil, nil, realColor
    stub.units.nameplate1.cast = nil
end)

-- Who each mob is after (mobTarget): the name of the plate's unit's target.
local function mobTargets(unit, who)
    stub.units[unit .. "target"] = who and stub.units[who] or nil
    stub.FireEvent("UNIT_TARGET", unit)
end

T.test("nameplates: the mob's target is off as shipped and changes nothing on a plate", function()
    local NP = login()
    T.eq(NP.DEFAULTS.mobTarget, false, "off as shipped")
    local p = added("nameplate1")
    mobTargets("nameplate1", "player")
    T.falsy(p.mobTarget and p.mobTarget:IsShown(), "nothing shows while off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the mob's target name follows every change, in a fight too", function()
    local NP = login()
    stub.units.party1 = { name = "Jaina", class = "MAGE", isPlayer = true, reaction = 5 }
    stub.units.tankpet = { name = "Wolf", class = "WARRIOR", isPlayer = false, reaction = 5 }
    DaylightUI:Set("Nameplates", "mobTarget", true)
    stub.RunTimers()
    local p = added("nameplate1")
    local fs = p.mobTarget
    T.truthy(fs, "made on the plate")
    -- No target yet: nothing.
    T.falsy(fs:IsShown(), "no target: hidden")
    -- On you: your name in your class color.
    mobTargets("nameplate1", "player")
    T.truthy(fs:IsShown())
    T.eq(stub.Plain(fs:GetText()), "Me")
    local r, g, b = fs:GetTextColor()
    local cr, cg, cb = DaylightUI.Style.ClassTextColor("WARRIOR")
    T.near(r, cr, 1e-6, "your class color") ; T.near(g, cg, 1e-6) ; T.near(b, cb, 1e-6)
    -- Mid-fight it turns on a mage: her name, her color.
    stub.EnterCombat()
    mobTargets("nameplate1", "party1")
    T.eq(stub.Plain(fs:GetText()), "Jaina", "switched mid-fight")
    r = fs:GetTextColor()
    T.near(r, (DaylightUI.Style.ClassTextColor("MAGE")), 1e-6, "the mage's color")
    -- A pet (an NPC, which has a class too): plain white, never a class color.
    mobTargets("nameplate1", "tankpet")
    T.eq(stub.Plain(fs:GetText()), "Wolf")
    r = fs:GetTextColor()
    T.near(r, DaylightUI.Style.INK.VALUE[1], 1e-6, "an NPC: white")
    -- It drops its target: hidden again.
    mobTargets("nameplate1", nil)
    T.falsy(fs:IsShown(), "no target: hidden")
    stub.LeaveCombat()
    -- Other mobs' changes leave this plate alone.
    mobTargets("nameplate1", "player")
    local p2 = added("nameplate2")
    mobTargets("nameplate2", "party1")
    T.eq(stub.Plain(fs:GetText()), "Me", "another plate's change: this one kept")
    T.eq(stub.Plain(p2.mobTarget:GetText()), "Jaina")
    -- The plate goes to another mob: nothing of the last one's target is left.
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    stub.units.nameplate1target = nil
    added("nameplate1")
    T.falsy(fs:IsShown(), "a reused plate starts empty")
    -- Switched off again: hidden at once.
    mobTargets("nameplate2", "party1")
    DaylightUI:Set("Nameplates", "mobTarget", false)
    stub.RunTimers()
    T.falsy(p2.mobTarget:IsShown(), "off: hidden")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The client leaves out UNIT_TARGET for some plates' mobs (ticket: a pull of
-- harpies, only one showing who it was on). The mob's other events ask again.
T.test("nameplates: the mob's target shows though the client never sends UNIT_TARGET for it", function()
    login()
    DaylightUI:Set("Nameplates", "mobTarget", true)
    stub.RunTimers()
    stub.units.party1 = { name = "Jaina", class = "MAGE", isPlayer = true, reaction = 5 }
    local p1, p2 = added("nameplate1"), added("nameplate2")
    T.falsy(p1.mobTarget:IsShown(), "not on anyone yet")
    -- Both pull at once: health and threat arrive, no UNIT_TARGET.
    stub.EnterCombat()
    stub.units.nameplate1target = stub.units.player
    stub.units.nameplate2target = stub.units.player
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    stub.FireEvent("UNIT_HEALTH", "nameplate2")
    stub.FireEvent("UNIT_HEALTH", "nameplate1")
    stub.RunTimers()
    T.truthy(p1.mobTarget:IsShown(), "found after a threat update")
    T.eq(stub.Plain(p1.mobTarget:GetText()), "Me")
    T.truthy(p2.mobTarget:IsShown(), "found after a health tick")
    T.eq(stub.Plain(p2.mobTarget:GetText()), "Me")
    -- One turns on the mage, the other drops its target: still no UNIT_TARGET.
    stub.units.nameplate1target = stub.units.party1
    stub.units.nameplate2target = nil
    stub.FireEvent("UNIT_HEALTH", "nameplate2")
    stub.FireEvent("UNIT_FLAGS", "nameplate1")
    stub.RunTimers()
    T.eq(stub.Plain(p1.mobTarget:GetText()), "Jaina", "the new target, not the old name")
    T.falsy(p2.mobTarget:IsShown(), "no target: the old name is gone")
    -- A plate taken away before its ask runs leaves nothing on the next mob there.
    stub.units.nameplate2target = stub.units.player
    stub.FireEvent("UNIT_HEALTH", "nameplate2")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    stub.RunTimers()
    T.falsy(p2.mobTarget:IsShown(), "gone with its plate")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the mob's target in a PvP match, where an enemy's name and class are secret", function()
    login()
    stub.units.nameplate1 = { name = "Horde Rogue", hostile = true, reaction = 2, isPlayer = true, class = "ROGUE",
                              enemy = true, health = 60, maxHealth = 100, pct = 60 }
    stub.units.foe = { name = "Horde Mage", class = "MAGE", isPlayer = true, reaction = 2, enemy = true, classHidden = true }
    DaylightUI:Set("Nameplates", "mobTarget", true)
    stub.RunTimers()
    local p = added("nameplate1")
    stub.EnterCombat()
    stub.SetRestriction("PvPMatch", true)
    mobTargets("nameplate1", "foe")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(stub.Plain(p.mobTarget:GetText()), "Horde Mage", "the secret name written whole")
    stub.SetRestriction("PvPMatch", false)
    stub.LeaveCombat()
end)

-- In a dungeon fight the client answers a mob's target (a compound token like
-- nameplate1target) with a secret name and class, your own group's too, while
-- UnitIsPlayer stays plain (SecretPredicatesDocumentation.lua,
-- SecretWhenUnitIdentityRestricted).
T.test("nameplates: the mob's target keeps its class color when the game hides the class", function()
    login()
    stub.units.party1 = { name = "Jaina", class = "MAGE", isPlayer = true, reaction = 5 }
    DaylightUI:Set("Nameplates", "mobTarget", true)
    stub.RunTimers()
    local p = added("nameplate1")
    local fs = p.mobTarget
    local function color()
        local out = { fs:GetTextColor() }
        for i = 1, 3 do while type(out[i]) == "table" do out[i] = stub.Plain(out[i]) end end
        return out
    end
    -- Out of the fight the class is plain: the softened class color, as ever.
    mobTargets("nameplate1", "party1")
    T.rgb(color(), { DaylightUI.Style.ClassTextColor("MAGE") }, "plain class: softened")
    -- In it the same mage comes back secret.
    stub.EnterCombat()
    stub.units.hidden = { name = stub.Secret("Jaina"), class = "MAGE", isPlayer = true, reaction = 5, classHidden = true }
    mobTargets("nameplate1", "hidden")
    T.eq(stub.Plain(fs:GetText()), "Jaina")
    T.rgb(color(), { 0.25, 0.78, 0.92 }, "secret class: the game's class color")
    -- A setting other than class still wins, and an NPC stays white.
    stub.units.npc = { name = stub.Secret("Wolf"), class = "MAGE", isPlayer = false, reaction = 5, classHidden = true }
    mobTargets("nameplate1", "npc")
    T.near(color()[1], DaylightUI.Style.INK.VALUE[1], 1e-6, "an NPC: white")
    -- No color from the game: white, no error.
    local real = _G.C_ClassColor
    _G.C_ClassColor = { GetClassColor = function() return nil end }
    mobTargets("nameplate1", "hidden")
    T.rgb(color(), DaylightUI.Style.INK.VALUE, "no answer: white")
    _G.C_ClassColor = real
    -- Painting again and a new palette never read the secret color back.
    mobTargets("nameplate1", "hidden")
    DaylightUI.Fire("PaletteChanged")
    T.rgb(color(), { 0.25, 0.78, 0.92 }, "kept through a palette change")
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A color the game makes from a secret class can answer issecretvalue itself and
-- still hand out its numbers (reported from a dungeon; other addons read it so).
T.test("nameplates: the cast's target keeps its class color when the color itself counts as secret", function()
    login()
    DaylightUI:Set("Nameplates", "castTarget", true)
    stub.RunTimers()
    local realColor, realSecret = _G.C_ClassColor, _G.issecretvalue
    local col = { r = stub.Secret(0.25), g = stub.Secret(0.78), b = stub.Secret(0.92) }
    local refuse = false
    _G.issecretvalue = function(v) return rawequal(v, col) or realSecret(v) end
    _G.UnitSpellTargetName = function() return stub.Secret("Jaina") end
    _G.UnitSpellTargetClass = function() return stub.Secret("MAGE") end
    _G.C_ClassColor = { GetClassColor = function()
        if refuse then error("refused") end
        return col
    end }
    local p = added("nameplate1")
    stub.EnterCombat()
    stub.units.nameplate1.cast = { name = "Frostbolt", texture = 1, duration = stub.Duration(2) }
    local function red()
        stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
        local r = p.cast.target:GetTextColor()
        while type(r) == "table" do r = stub.Plain(r) end
        return r
    end
    local shown = red()
    refuse = true
    local refused = red()
    stub.LeaveCombat()
    _G.issecretvalue, _G.C_ClassColor = realSecret, realColor
    _G.UnitSpellTargetName, _G.UnitSpellTargetClass = nil, nil
    stub.units.nameplate1.cast = nil
    T.near(shown, 0.25, 1e-6, "the mage's color")
    T.near(refused, DaylightUI.Style.INK.VALUE[1], 1e-6, "refused: white")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- It's for anyone who wants to see who a mob is on, not only tanks: it sits with
-- the other texts on Health & Names, with the same color, size and font rows.
T.test("nameplates: the mob's target lives on Health & Names with its own color, size and font", function()
    local NP = login()
    local O = DaylightUI.Options
    local function card(pageId, label)
        for _, g in ipairs(O.GetPage(pageId).groups) do
            if g.label == label then return g end
        end
    end
    T.isnil(card("Nameplates.threat", "Enemy's target"), "no longer on the Threat page")
    local g = card("Nameplates.bars", "Enemy's target")
    T.truthy(g, "on Health & Names")
    local keys = {}
    for _, it in ipairs(g.items) do if it.key then keys[it.key] = it end end
    for _, k in ipairs({ "mobTarget", "mobTargetColor", "mobTargetCustom", "mobTargetSize", "media.mobTargetFont",
                         "mobTargetPos", "mobTargetX", "mobTargetY" }) do
        T.truthy(keys[k], "a row for " .. k)
    end
    -- Defaults keep what shipped: class color, the name's size share, the name's font.
    T.eq(NP.DEFAULTS.mobTargetColor, "class")
    T.eq(NP.DEFAULTS.mobTargetSize, 0)
    T.eq(NP.DEFAULTS.media.mobTargetFont, "general")
    stub.units.party1 = { name = "Jaina", class = "MAGE", isPlayer = true, reaction = 5 }
    DaylightUI:Set("Nameplates", "mobTarget", true)
    stub.RunTimers()
    local p = added("nameplate1")
    local fs = p.mobTarget
    mobTargets("nameplate1", "party1")
    local base = select(2, fs:GetFont())
    -- White, accent, one color: each repaints the name it shows now.
    DaylightUI:Set("Nameplates", "mobTargetColor", "white"); stub.RunTimers()
    T.near((fs:GetTextColor()), DaylightUI.Style.INK.VALUE[1], 1e-6, "white")
    DaylightUI:Set("Nameplates", "mobTargetColor", "accent"); stub.RunTimers()
    T.near((fs:GetTextColor()), (DaylightUI.Style.Pop()), 1e-6, "the accent")
    DaylightUI:Set("Nameplates", "mobTargetCustom", { 0.1, 0.9, 0.2 })
    DaylightUI:Set("Nameplates", "mobTargetColor", "custom"); stub.RunTimers()
    local r, gg = fs:GetTextColor()
    T.near(r, 0.1, 1e-6, "one color"); T.near(gg, 0.9, 1e-6)
    -- A new target keeps the picked color.
    mobTargets("nameplate1", "player")
    T.near((fs:GetTextColor()), 0.1, 1e-6, "kept on a new target")
    -- Its own size.
    DaylightUI:Set("Nameplates", "mobTargetSize", 18); stub.RunTimers()
    T.truthy(select(2, fs:GetFont()) ~= base, "its own size")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The cast bar's spell name and time, each set on its own (castSpell, castTime),
-- the unit frames' cast bar text way.
local function fontSize(fs) return select(2, fs:GetFont()) end
local function plain(v) while type(v) == "table" do v = stub.Plain(v) end return v end

T.test("nameplates: cast bar text left as shipped looks as it always did", function()
    local NP = login()
    local p = added("nameplate1")
    local c = p.cast
    T.eq(NP.DEFAULTS.castSpell.show, true)
    T.eq(NP.DEFAULTS.castTime.show, true)
    T.eq(NP.DEFAULTS.castTime.format, "left")
    local auto = math.max(8, math.floor(NP.cfg.castHeight * NP.Cast.TEXT + 0.5))
    T.eq(fontSize(c.text), auto, "spell name from the bar's height")
    T.eq(fontSize(c.time), auto, "time from the bar's height")
    T.eq(select(1, c.text:GetPoint(1)), "LEFT")
    T.eq(select(1, c.time:GetPoint(1)), "RIGHT")
    T.eq(select(2, c.text:GetPoint(2)), c.time, "the spell name runs to the time")
    T.near(plain((c.text:GetTextColor())), 1, 1e-6, "white")
    stub.units.nameplate1.cast = { name = "Frostbolt", texture = 1, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(stub.Text(c.time), "2.0", "time left")
    stub.units.nameplate1.cast = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: cast bar spell name and time each have their own switch, size, spot, nudge, color and format", function()
    local NP = login()
    local p = added("nameplate1")
    local c = p.cast
    local function set(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
    set("castSpell.size", 15)
    set("castTime.size", 11)
    T.eq(fontSize(c.text), 15, "spell name's own size")
    T.eq(fontSize(c.time), 11, "time's own size")
    set("castSpell.color", { 0.2, 0.4, 0.6 })
    local r, g = c.text:GetTextColor()
    T.near(plain(g), 0.4, 1e-6, "spell name's own color")
    set("castTime.color", { 0.9, 0.1, 0.1 })
    T.near(plain((c.time:GetTextColor())), 0.9, 1e-6, "time's own color")
    set("castSpell.pos", "center")
    T.eq(c.text:GetJustifyH(), "CENTER", "centered")
    set("castSpell.x", 7); set("castSpell.y", -3)
    local _, _, _, x, y = c.text:GetPoint(1)
    local _, _, _, x0 = c.text:GetPoint(2)
    T.eq(y, -3, "nudged down")
    set("castSpell.x", 0)
    local _, _, _, x1 = c.text:GetPoint(1)
    T.eq(x - x1, 7, "nudged right")
    set("castTime.pos", "left")
    T.eq(select(1, c.time:GetPoint(1)), "LEFT", "time on the left")
    -- The time's format, in a fight where the client hands the times over secret.
    set("castTime.pos", "right")
    set("castTime.format", "total")
    stub.EnterCombat()
    local d = C_DurationUtil.CreateDuration()
    d:SetTimeSpan(stub.Secret(GetTime()), stub.Secret(GetTime() + 2))
    stub.units.nameplate1.cast = { name = "Frostbolt", texture = 1, duration = d }
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(stub.Text(c.time), "2.0 / 2.0", "left out of the whole cast")
    stub.LeaveCombat()
    -- Off: hidden, and they stay hidden through a new cast and an interrupt.
    set("castTime.show", false)
    set("castSpell.show", false)
    stub.FireEvent("UNIT_SPELLCAST_START", "nameplate1")
    T.falsy(c.time:IsShown(), "time off")
    T.falsy(c.text:IsShown(), "spell name off")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1")
    T.falsy(c.text:IsShown(), "no Interrupted text either")
    stub.units.nameplate1.cast = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the cast target keeps clear when the time moves or goes", function()
    login()
    local p = added("nameplate1")
    local c = p.cast
    local function set(k, v) DaylightUI:Set("Nameplates", k, v); stub.RunTimers() end
    set("castTarget", true)
    T.eq(select(2, c.target:GetPoint(1)), c.time, "left of the time")
    T.eq(select(2, c.text:GetPoint(2)), c.target, "the spell name stops at the target")
    set("castTime.show", false)
    T.eq(select(2, c.target:GetPoint(1)), c.bar, "time off: at the bar's end itself")
    set("castTime.show", true)
    set("castTime.pos", "left")
    T.eq(select(2, c.target:GetPoint(1)), c.bar, "time on the left: at the bar's end")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: the options preview's cast follows the text settings", function()
    local NP = login()
    local p = added("nameplate1")
    DaylightUI:Set("Nameplates", "castTime.show", false); stub.RunTimers()
    NP.Cast.ShowSample(p, { text = "Shadow Bolt", icon = 1, value = 0.4, time = "1.4" })
    T.falsy(p.cast.time:IsShown(), "the preview's time is off too")
    T.truthy(p.cast.text:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Interrupt colors on the cast bars (castKickColor), with a world of their own that runs in both games.
do

local function newPlate(i)
    local np = CreateFrame("Frame", "NamePlate" .. i, UIParent)
    np.UnitFrame = CreateFrame("Button", nil, np)
    np.UnitFrame.castBar = CreateFrame("StatusBar", nil, np.UnitFrame)
    function np:CanChangeHitTestPoints() return true end
    function np:SetAllHitTestPoints(f) self.__hit = f end
    function np:SetHitTestPoints() self.__hit = "the game's" end
    function np:ClearAllHitTestPoints() self.__hit = nil end
    function np:SetStackingBoundsFrame(f) self.__stack = f end
    return np
end

local cd -- your interrupt's cooldown: { on = true } while it runs, secret = true in a boss fight

local function login(retail, opts)
    plates, cd = {}, { on = false }
    stub.Load({ nameplates = true, game = retail and "retail" or nil, before = function()
        _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
            local i = tonumber(string.match(unit, "%d+"))
            if not i or not stub.units[unit] then return nil end
            plates[i] = plates[i] or newPlate(i)
            return plates[i]
        end }
        _G.issecure = function() return false end
        _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
        _G.UnitReaction = function(u) local x = stub.units[u]; return x and x.reaction end
        _G.IsInInstance = function() return false end
        _G.UnitGroupRolesAssigned = function() return "DAMAGER" end
        -- The client's: takes a secret flag and hands the picked value back secret.
        _G.C_CurveUtil = _G.C_CurveUtil or {}
        _G.C_CurveUtil.EvaluateColorValueFromBoolean = function(v, t, f)
            local out = stub.Plain(v) and t or f
            return issecretvalue(v) and stub.Secret(out) or out
        end
        stub.units = {
            player = { name = "Me", class = "WARRIOR", isPlayer = true },
            nameplate1 = { name = "Searing Whelp", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 },
            nameplate2 = { name = "A Friend", hostile = false, reaction = 5, isPlayer = true, class = "MAGE",
                           health = 90, maxHealth = 100, pct = 90 },
        }
    end })
    stub.knownSpells = { [6552] = true }
    _G.GetShapeshiftForm = function() return 3 end
    _G.C_Spell.GetSpellCooldown = function()
        local start = cd.on and 1 or 0
        if cd.secret then start = stub.Secret(start) end
        return { isActive = cd.on == true, isOnGCD = cd.gcd, isEnabled = true, startTime = start, duration = start }
    end
    _G.C_Spell.GetSpellCooldownDuration = function() return nil end
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    if not (opts and opts.off) then
        DaylightUI:Set("Nameplates", "castKickColor", true)
        stub.RunTimers()
    end
    return stub.nameplates
end

local function added(unit)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", unit)
    stub.RunTimers()
    return stub.nameplates.Manager.byUnit[unit]
end

local function cast(p, ni, kind)
    local u = stub.units[p.unit]
    u.cast, u.channel = nil, nil
    u[kind or "cast"] = { name = "Shadow Bolt", texture = 1, notInterruptible = ni, duration = stub.Duration(2) }
    stub.FireEvent(kind == "channel" and "UNIT_SPELLCAST_CHANNEL_START" or "UNIT_SPELLCAST_START", p.unit)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end

local function interrupt(on)
    cd.on = on
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    stub.RunTimers()
    local d = DaylightUI.Motion.Driver() -- the blue eases in and out
    for _ = 1, 4 do if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end

-- What the player sees: is a layer over the fill showing?
local function shows(tex)
    return tex ~= nil and tex:IsShown() == true and (stub.Plain(tex:GetAlpha()) or 0) > 0.99
end
local function blue(p) return p.cast.look ~= nil and shows(p.cast.look.wait) end
local function gray(p) return p.cast.look ~= nil and shows(p.cast.look.lock) end
local function padlock(p) return p.cast.look ~= nil and shows(p.cast.look.icon) end

for _, retail in ipairs({ false, true }) do
    local game = retail and "retail" or "Forever"

    T.test("interrupt colors, " .. game .. ": off as shipped, and then nothing is drawn over a cast", function()
        local NP = login(retail, { off = true })
        T.eq(NP.DEFAULTS.castKickColor, false)
        local p = added("nameplate1")
        cd.on = true
        cast(p, true)
        T.isnil(p.cast.look and p.cast.look.wait, "no blue layer made")
        T.isnil(p.cast.look and p.cast.look.lock, "no gray layer made")
        T.falsy(padlock(p))
    end)

    T.test("interrupt colors, " .. game .. ": usual color while ready, blue while it cools down, back at once", function()
        login(retail)
        local p = added("nameplate1")
        cast(p, false)
        T.falsy(blue(p), "ready: the usual color")
        interrupt(true)
        T.truthy(blue(p), "used mid-cast: blue")
        interrupt(false)
        T.falsy(blue(p), "back mid-cast: the usual color")
        cd.on = true
        stub.FireEvent("SPELL_UPDATE_COOLDOWN")
        cast(p, false)
        T.truthy(blue(p), "a cast that starts while it cools down: blue at once")
        cd.gcd = true
        interrupt(true)
        T.falsy(blue(p), "only the global cooldown: still ready")
        cd.gcd = nil
        interrupt(true)
        cast(p, false, "channel")
        T.truthy(blue(p), "channels too")
        local bar, lay = p.cast.bar, p.cast.look.wait
        local _, rel = lay:GetPoint(1)
        T.eq(rel, bar:GetStatusBarTexture(), "it grows with the fill")
        DaylightUI:Set("Nameplates", "castKickColor", false)
        stub.RunTimers()
        cast(p, false)
        T.falsy(blue(p), "switched off: gone")
    end)

    T.test("interrupt colors, " .. game .. ": every plate casting changes in one go, and a friend's never", function()
        login(retail)
        DaylightUI:Set("Nameplates", "friendly.enabled", true)
        DaylightUI:Set("Nameplates", "friendly.cast", true)
        stub.units.nameplate3 = { name = "Second", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 }
        stub.RunTimers()
        local a, b, friend = added("nameplate1"), added("nameplate3"), added("nameplate2")
        cast(a, false); cast(b, false); cast(friend, false)
        T.truthy(friend.cast:IsShown(), "the friend's cast shows")
        interrupt(true)
        T.truthy(blue(a)); T.truthy(blue(b))
        T.falsy(blue(friend), "never yours to interrupt")
    end)

    T.test("interrupt colors, " .. game .. ": no interrupt known keeps the usual color", function()
        login(retail)
        stub.knownSpells = {}
        stub.FireEvent("SPELLS_CHANGED")
        local p = added("nameplate1")
        cd.on = true
        cast(p, false)
        T.falsy(blue(p))
    end)

    T.test("interrupt colors, " .. game .. ": an interrupted cast is plain red, no blue over it", function()
        login(retail)
        local p = added("nameplate1")
        cd.on = true
        stub.FireEvent("SPELL_UPDATE_COOLDOWN")
        cast(p, true)
        stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", 1, 1, "Player-1")
        T.falsy(blue(p)); T.falsy(gray(p)); T.falsy(padlock(p))
        interrupt(false)
        interrupt(true)
        T.falsy(blue(p), "a cooldown change doesn't paint over the red")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("interrupt colors, Forever: the game's 'can't interrupt' flag is never shown, it is wrong there", function()
    login(false)
    local p = added("nameplate1")
    cast(p, true)
    T.falsy(gray(p)); T.falsy(padlock(p))
    cd.on = true
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    cast(p, true)
    T.truthy(blue(p), "your cooldown still counts")
    T.falsy(p:IsEventRegistered("UNIT_SPELLCAST_NOT_INTERRUPTIBLE"))
end)

T.test("interrupt colors, retail: gray with a lock when nobody can interrupt it", function()
    login(true)
    local p = added("nameplate1")
    cast(p, true)
    T.truthy(gray(p), "gray"); T.truthy(padlock(p), "and the lock")
    cd.on = true
    stub.FireEvent("SPELL_UPDATE_COOLDOWN")
    cast(p, true)
    T.truthy(gray(p), "gray wins over blue")
    T.truthy(select(2, p.cast.look.lock:GetDrawLayer()) > select(2, p.cast.look.wait:GetDrawLayer()), "it lies on top")
    cast(p, false)
    T.falsy(gray(p)); T.falsy(padlock(p)); T.truthy(blue(p))
    -- A shield dropping mid-cast.
    cast(p, true)
    stub.units.nameplate1.cast.notInterruptible = false
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTIBLE", "nameplate1")
    T.falsy(gray(p), "it can be interrupted now: gone at once")
    stub.units.nameplate1.cast.notInterruptible = true
    stub.FireEvent("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "nameplate1")
    T.truthy(gray(p))
end)

T.test("interrupt colors, retail: in a boss fight, flag and cooldown secret, still right with no error", function()
    login(true)
    local p = added("nameplate1")
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    cd.secret = true
    cast(p, stub.Secret(true))
    T.truthy(gray(p)); T.truthy(padlock(p))
    T.eq(stub.Plain(p.cast.look.room:GetValue()), 1, "the name makes room for the lock")
    cast(p, stub.Secret(false))
    T.falsy(gray(p)); T.falsy(padlock(p))
    T.eq(stub.Plain(p.cast.look.room:GetValue()), 0, "no lock: no room")
    interrupt(true)
    T.truthy(blue(p), "used in the fight: blue")
    cast(p, stub.Secret(true))
    T.truthy(gray(p))
    interrupt(false)
    T.falsy(blue(p))
    cast(p, stub.Secret(true), "channel")
    T.truthy(gray(p))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
end)

T.test("interrupt colors, retail: the spell name moves right only where there is a lock to clear", function()
    login(true, { off = true })
    local p = added("nameplate1")
    cast(p, true)
    local _, rel = p.cast.text:GetPoint(1)
    T.eq(rel, p.cast.bar, "off: where it always was")
    DaylightUI:Set("Nameplates", "castKickColor", true)
    stub.RunTimers()
    _, rel = p.cast.text:GetPoint(1)
    T.eq(rel, p.cast.look.room:GetStatusBarTexture(), "on: after the lock's room")
end)

T.test("interrupt colors: a cooldown event that changes nothing repaints nothing", function()
    login(true)
    local p = added("nameplate1")
    stub.EnterCombat()
    cd.secret, cd.on = true, true
    cast(p, false)
    local n, set = 0, p.cast.look.wait.SetGradient
    p.cast.look.wait.SetGradient = function(...) n = n + 1; return set(...) end
    for _ = 1, 5 do interrupt(true) end
    T.eq(n, 0)
    stub.LeaveCombat()
end)

T.test("interrupt colors: the preview shows each state its chips pick", function()
    for _, retail in ipairs({ false, true }) do
        local NP = login(retail, { off = true })
        local s = NP.Sample.New("cast", UIParent)
        s.Refresh(400, 200)
        T.eq(#s.Views(), 0, "off: no chips")
        DaylightUI:Set("Nameplates", "castKickColor", true)
        stub.RunTimers()
        s.Refresh(400, 200)
        T.eq(#s.Views(), retail and 3 or 2)
        T.truthy(blue(s.p), "starts on cooldown, so the switch shows a change")
        s.SetView("kickready", true); s.Refresh(400, 200)
        T.falsy(blue(s.p))
        if retail then
            s.SetView("kicklocked", true); s.Refresh(400, 200)
            T.truthy(gray(s.p)); T.truthy(padlock(s.p))
        end
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end
end)
end
