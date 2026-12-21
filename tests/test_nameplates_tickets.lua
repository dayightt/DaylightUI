local stub = require("stub")

-- Nameplate crests and the plates the game gives to what you face, as players
-- reported them.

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
        player = { name = "Me", class = "WARRIOR", isPlayer = true, faction = "Alliance" },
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

-- An NPC you couldn't attack (your soft target, friendly NPC plates off) that
-- turns attackable: its plate was set up friendly and hidden, and nothing on
-- the plate's own events asked again.
local function roadTarget(attackable)
    login(function()
        local shown = { nameplateShowFriendlyPlayers = "0", nameplateShowFriendlyNpcs = "0" }
        _G.GetCVar = function(k) return shown[k] end
        _G.SetCVar = function(k, v) shown[k] = v end
    end)
    local mob = { name = "Road NPC", reaction = 2, hostile = attackable, health = 181, maxHealth = 281 }
    stub.units.nameplate1, stub.units.softinteract = mob, mob
    return mob, added("nameplate1")
end

T.test("nameplates: a soft target that turned attackable shows once you target it", function()
    local mob, p = roadTarget(false)
    T.truthy(p.softOnly and not p:IsShown())
    mob.hostile = true
    stub.units.target = mob
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(p.isTarget and not p.friendly and not p.softOnly and p:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: turning attackable and back redoes the plate, by any token for the unit", function()
    local mob, p = roadTarget(false)
    stub.units.target = mob
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    mob.hostile = true
    stub.FireEvent("UNIT_TARGETABLE_CHANGED", "nameplate1")
    T.truthy(not p.friendly and p:IsShown())
    mob.hostile = false
    stub.FireEvent("UNIT_TARGETABLE_CHANGED", "target")
    T.truthy(p.friendly and p.softOnly and not p:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("nameplates: a targetable change for another unit leaves the plates alone", function()
    local mob, p = roadTarget(false)
    local neighbor = { name = "Other", reaction = 2, hostile = true, health = 77, maxHealth = 155 }
    stub.units.nameplate2 = neighbor
    local other = added("nameplate2")
    mob.hostile, neighbor.hostile = true, false
    stub.FireEvent("UNIT_TARGETABLE_CHANGED", "player")
    stub.FireEvent("UNIT_TARGETABLE_CHANGED", nil)
    T.truthy(p.friendly and not other.friendly)
    stub.units.mouseover = mob
    stub.FireEvent("UNIT_TARGETABLE_CHANGED", "mouseover")
    T.truthy(not p.friendly and not other.friendly and p:IsShown())
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The PvP crest says "attacking this flags you", which means nothing on a player
-- of your own faction you can't attack. With "Other faction's crest" off, a
-- flagged guildmate still wore a crest, and the switch looked broken.
T.test("nameplates: the PvP flag crest stays off friendly plates you can't attack", function()
    login()
    local DUI = DaylightUI
    DUI:Set("Nameplates", "factionIcon", false)
    DUI:Set("Nameplates", "pvpIcon", true)
    stub.RunTimers()
    stub.units.nameplate1 = { name = "Oscovo", isPlayer = true, class = "SHAMAN", reaction = 5, faction = "Alliance",
        pvp = true, health = 100, maxHealth = 100 }
    stub.units.nameplate2 = { name = "Grukk", isPlayer = true, class = "WARRIOR", reaction = 2, hostile = true,
        faction = "Horde", pvp = true, health = 100, maxHealth = 100 }
    local friend, foe = added("nameplate1"), added("nameplate2")
    T.truthy(friend.friendly, "a friendly plate")
    T.falsy(friend.factionIcon:IsShown(), "a flagged player of your own faction: no crest")
    T.truthy(foe.factionIcon:IsShown(), "a flagged enemy you could attack keeps it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game hands the object you face (a mailbox, a herb) a plate for its
-- interact icon. With friendly NPC plates switched off, Daylight UI still wrote
-- the object's name over it.
T.test("nameplates: an object you face shows no name while friendly NPC plates are off", function()
    local cvars = { nameplateShowFriendlyPlayers = "0", nameplateShowFriendlyNpcs = "0" }
    login(function()
        _G.SetCVar = function(k, v) cvars[k] = v end
        _G.GetCVar = function(k) return cvars[k] end
    end)
    local mailbox = { name = "Mailbox", guid = "GameObject-0-1-2-3-4-5", reaction = 4, health = 0, maxHealth = 0 }
    stub.units.nameplate3 = mailbox
    stub.units.softinteract = mailbox
    local p = added("nameplate3")
    T.truthy(p == nil or not p:IsShown(), "friendly NPC plates off: nothing of Daylight UI's on the mailbox")
    cvars.nameplateShowFriendlyNpcs = "1"
    stub.FireEvent("CVAR_UPDATE", "nameplateShowFriendlyNpcs", "1")
    stub.RunTimers()
    T.truthy(p and p:IsShown(), "switched on: its name shows")
    stub.units.softinteract = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Friendly NPC names without the health bar sat high over the model, and the
-- name nudges that could lower them were grayed out with the bar off.
T.test("nameplates: the friendly name nudges move a name-only plate's name, and stay usable", function()
    login()
    local DUI = DaylightUI
    DUI:Set("Nameplates", "friendly.enabled", false)
    stub.RunTimers()
    stub.units.nameplate1 = { name = "Guard Hammond", reaction = 5, health = 100, maxHealth = 100 }
    local p = added("nameplate1")
    T.truthy(p.friendly and stub.nameplates.Plate.NameOnly(p, stub.nameplates.cfg), "a name-only friendly plate")
    local _, _, _, x0, y0 = p.name:GetPoint(1)
    DUI:Set("Nameplates", "friendly.nameY", -30)
    DUI:Set("Nameplates", "friendly.nameX", 5)
    stub.RunTimers()
    local point, rel, _, x, y = p.name:GetPoint(1)
    T.eq(point, "CENTER", "still centered on the plate")
    T.eq(rel, p)
    T.eq(y, y0 - 30, "down / up moves it")
    T.eq(x, x0 + 5, "left / right moves it")
    local items = {}
    for _, page in ipairs(stub.nameplates.OPTIONS.pages) do
        for _, g in ipairs(page.groups or {}) do
            for _, it in ipairs(g.items or {}) do if it.key then items[it.key] = it end end
        end
    end
    local get = function(k) return DUI:Get("Nameplates", k) end
    T.falsy(items["friendly.nameY"].disabled and items["friendly.nameY"].disabled(get), "up / down usable without the bar")
    T.falsy(items["friendly.nameX"].disabled and items["friendly.nameX"].disabled(get), "left / right usable without the bar")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The client only matches a buff by spell id on someone you can help (or a
-- spell it marks never secret), so an enemy player's Divine Protection shows
-- only when the client lets the list match it. The slot keeps the list on
-- every enemy: no filter string narrows their buffs to defensives (the next
-- test).
T.test("nameplates: an enemy player's Divine Protection shows only as the client allows", function()
    login()
    local shows = require("aura_rules")
    stub.units.nameplate1 = { name = "Rand Rhobart", reaction = 2, hostile = true, health = 100, maxHealth = 100 }
    stub.units.nameplate2 = { name = "Tommy Ashbringer", isPlayer = true, class = "PALADIN", reaction = 2, hostile = true,
        faction = "Horde", pvp = true, health = 100, maxHealth = 100 }
    stub.EnterCombat()
    stub.RunTimers()
    local enemy = { canAssist = false, groupMember = false }
    -- Divine Protection rank 2, read through secret aura data in a fight.
    local dp = { spellId = 5573, duration = 8, secret = true }
    local function showing(p)
        local c = p.auras.defensives
        for _, key in ipairs(c.__groupOrder) do
            local g = c.__groups[key]
            if (g.max or 0) > 0 and shows({ filter = g.filter, opts = g.opts }, enemy, dp) then return true end
        end
        return false
    end
    local paladin = added("nameplate2")
    T.eq(paladin.auras.defensives.__unit, "nameplate2")
    T.eq(paladin.auras.defensives.__groups.big.filter, "HELPFUL", "an enemy player keeps the named list")
    T.falsy(showing(paladin), "the client won't match it by id on an enemy")
    dp.neverSecret = true
    T.truthy(showing(paladin), "unless it marks the spell never secret")
    dp.neverSecret = nil
    -- A plate set up for a mob first, then handed to the paladin, mid-fight.
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    local mob = added("nameplate1")
    -- A mob's slot keeps only short buffs, and the client can't read the length
    -- of a buff whose data is secret in a fight.
    T.falsy(showing(mob), "a secret buff fails the mob slot's duration limit")
    dp.secret = false
    T.truthy(showing(mob), "a mob's own shield fills it (the client won't match a mob's buff by id)")
    dp.dispellable = true
    T.falsy(showing(mob), "a buff anyone could dispel never takes it on a mob")
    dp.dispellable = nil
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    stub.units.nameplate3, stub.units.nameplate1 = stub.units.nameplate2, nil
    local reused = added("nameplate3")
    T.truthy(reused == mob, "the same plate, now the paladin's")
    T.eq(reused.auras.defensives.__groups.big.filter, "HELPFUL", "a plate reused from a mob keeps the list")
    dp.neverSecret = true
    T.truthy(showing(reused), "and shows it as the client allows")
    -- Setting changes wait for the fight to end.
    stub.LeaveCombat()
    DaylightUI:Set("Nameplates", "defensives", false)
    stub.RunTimers()
    T.falsy(showing(reused), "switched off: none shown")
    DaylightUI:Set("Nameplates", "defensives", true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Players' report: Commander Springvale's Divine Shield never showed on his
-- Shadowfang Keep plate with Big defensives on, in 10+ runs. The client only
-- tests a buff's spell id on someone you can help, so the named list never
-- matched anything on a mob.
T.test("nameplates: a boss's Divine Shield shows in the big defensive spot", function()
    login()
    local shows = require("aura_rules")
    stub.units.nameplate4 = { name = "Commander Springvale", reaction = 2, hostile = true, level = 24,
        classification = "elite", health = 100, maxHealth = 100 }
    local mob = { canAssist = false, groupMember = false }
    local p = added("nameplate4")
    local c = p.auras.defensives
    local function showing(aura)
        for _, key in ipairs(c.__groupOrder) do
            local g = c.__groups[key]
            if (g.max or 0) > 0 and shows({ filter = g.filter, opts = g.opts }, mob, aura) then return true end
        end
        return false
    end
    -- His own rank, as the player's check found it, and any other id: neither
    -- readable by the client on a mob. In the fight his buffs are secret, and
    -- the slot's duration limit (which keeps mobs' passives out) can't read them.
    for _, id in ipairs({ 642, 13874 }) do
        T.truthy(showing({ spellId = id, duration = 12, secret = false }), "out of a fight: " .. id)
        stub.EnterCombat()
        stub.RunTimers()
        T.falsy(showing({ spellId = id, duration = 12, secret = true }), "in the fight: " .. id)
        stub.LeaveCombat()
    end
    T.falsy(showing({ spellId = 10938, duration = 1800, dispellable = true }), "a dispellable buff stays out")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: an Anvilrage Guardsman's permanent thorns aura (449669) filled
-- the big defensive spot. A mob's slot takes buffs nobody can dispel, and many
-- mobs carry a passive like that, so the slot keeps only short buffs.
T.test("nameplates: a mob's passive or long buff never takes the big defensive spot", function()
    login()
    local shows = require("aura_rules")
    stub.units.nameplate5 = { name = "Anvilrage Guardsman", reaction = 2, hostile = true, level = 54,
        classification = "elite", health = 100, maxHealth = 100 }
    local mob = { canAssist = false, groupMember = false }
    local c = added("nameplate5").auras.defensives
    local function showing(aura)
        for _, key in ipairs(c.__groupOrder) do
            local g = c.__groups[key]
            if (g.max or 0) > 0 and shows({ filter = g.filter, opts = g.opts }, mob, aura) then return true end
        end
        return false
    end
    T.falsy(showing({ spellId = 449669, duration = 0 }), "a permanent passive stays out")
    T.falsy(showing({ spellId = 6673, duration = 120 }), "a two-minute shout stays out")
    T.truthy(showing({ spellId = 642, duration = 12 }), "a short shield still shows")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's report: with Big defensives on, enemy players' plates showed
-- Blessing of Kings, Mark of the Wild and the like in the defensive spot. The
-- game's HELPFUL|INCLUDE_NAME_PLATE_ONLY is every buff (the game's own enemy
-- buff list uses it, then narrows in Lua by spell), and with no defensive up
-- the one running out soonest was a blessing.
T.test("nameplates: an enemy player's long buffs never take the big defensive spot", function()
    login()
    local shows = require("aura_rules")
    stub.units.nameplate2 = { name = "Final Mercy", isPlayer = true, class = "PALADIN", reaction = 2, hostile = true,
        faction = "Horde", pvp = true, health = 100, maxHealth = 100 }
    local enemy = { canAssist = false, groupMember = false }
    local buffs = {
        { spellId = 20217, duration = 1800, name = "Blessing of Kings" },
        { spellId = 1126, duration = 1800, name = "Mark of the Wild" },
        { spellId = 21562, duration = 3600, name = "Power Word: Fortitude" },
        { spellId = 2983, duration = 15, name = "Sprint" },
    }
    local p = added("nameplate2")
    local c = p.auras.defensives
    T.eq(c.__unit, "nameplate2")
    for _, fight in ipairs({ false, true }) do
        if fight then stub.EnterCombat() stub.RunTimers() end
        for _, a in ipairs(buffs) do
            local aura = { spellId = a.spellId, duration = a.duration, secret = fight }
            for _, key in ipairs(c.__groupOrder) do
                local g = c.__groups[key]
                T.falsy((g.max or 0) > 0 and shows({ filter = g.filter, opts = g.opts }, enemy, aura),
                    a.name .. (fight and " in a fight" or " out of a fight") .. " is no big defensive")
            end
        end
    end
    stub.LeaveCombat()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The client can't match an enemy player's buff by spell, so a switch of its own,
-- off until picked, shows their short buffs nobody can dispel, as on a mob.
T.test("nameplates: Short buffs on enemy players fills the big defensive spot with the short ones only", function()
    login()
    local shows = require("aura_rules")
    stub.units.nameplate2 = { name = "Final Mercy", isPlayer = true, class = "PALADIN", reaction = 2, hostile = true,
        faction = "Horde", pvp = true, health = 100, maxHealth = 100 }
    stub.units.nameplate6 = { name = "Hogger", reaction = 2, hostile = true, health = 100, maxHealth = 100 }
    local enemy = { canAssist = false, groupMember = false }
    local p = added("nameplate2")
    local c = p.auras.defensives
    local function showing(aura, on)
        local g = (on or c).__groups.big
        return (g.max or 0) > 0 and shows({ filter = g.filter, opts = g.opts }, enemy, aura)
    end
    local bubble = { spellId = 1020, duration = 12 }
    T.eq(DaylightUI:Get("Nameplates", "defensivesShort"), false, "off for everyone")
    T.falsy(showing(bubble), "off: only what the client lets the list match")
    DaylightUI:Set("Nameplates", "defensivesShort", true)
    stub.RunTimers()
    T.eq(c.__unit, "nameplate2", "the plate already up follows the switch")
    T.truthy(showing(bubble), "Divine Shield")
    T.truthy(showing({ spellId = 5277, duration = 15 }), "Evasion")
    T.truthy(showing({ spellId = 12976, duration = 20 }), "Last Stand")
    T.falsy(showing({ spellId = 20217, duration = 300 }), "a blessing stays out")
    T.falsy(showing({ spellId = 139, duration = 15, dispellable = true }), "Renew stays out")
    T.falsy(showing({ spellId = 1784, duration = 0 }), "a permanent buff stays out")
    T.falsy(showing({ spellId = 6229, duration = 30 }), "half a minute is too long for a player")
    -- The same plate goes to a mob and back, mid-fight.
    stub.EnterCombat()
    stub.RunTimers()
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    local mob = added("nameplate6")
    T.truthy(showing({ spellId = 871, duration = 50 }, mob.auras.defensives), "a mob keeps its own minute")
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate6")
    p = added("nameplate2")
    c = p.auras.defensives
    T.falsy(showing({ spellId = 871, duration = 50 }), "and a player theirs")
    T.truthy(showing(bubble))
    stub.LeaveCombat()
    DaylightUI:Set("Nameplates", "defensivesShort", false)
    stub.RunTimers()
    T.falsy(showing(bubble), "off again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Players' report: with an outline light on, each pass showed the plate's
-- square corners outside its rounded outline before fading. The lights' strips
-- ran into the corners. Every style, a whole turn, must stay inside the curve.
T.test("nameplates: the target outline light never shows square corners past the rounded outline", function()
    login()
    local DUI = DaylightUI
    local NP = stub.nameplates
    local mob = { name = "Defias Cutpurse", reaction = 2, hostile = true, health = 100, maxHealth = 100 }
    stub.units.nameplate1 = mob
    local p = added("nameplate1")
    stub.units.target = mob
    local runs = {}
    for _, style in ipairs(DUI.Widgets.GLOW_STYLE_ORDER) do
        runs[#runs + 1] = { style, true }
        runs[#runs + 1] = { style, false }
    end
    for _, run in ipairs(runs) do
        local style = run[1]
        -- Both the angled right end and a square one (every corner rounded).
        DUI:Set("Nameplates", "slant", run[2])
        DUI:Set("Nameplates", "targetLight", style)
        stub.RunTimers()
        stub.FireEvent("PLAYER_TARGET_CHANGED")
        stub.RunTimers()
        local ring = p.outline
        T.truthy(ring.glowDriver and ring.glowDriver:IsShown(), style .. ": the light runs")
        T.truthy(ring.round and ring.round.TOPLEFT, "the outline's corners are rounded")
        local KEYS = { "TOPLEFT", "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMLEFT" }
        local w, h = p.hp:GetWidth(), p.hp:GetHeight()
        local T_ = ring.glowThick
        local r = p.body.radius

        -- Each corner's box (x0, x1, top y, bottom y) round the bar, frame TOPLEFT origin.
        local boxes = {
            { -T_, r, T_, -r }, { w - r, w + T_, T_, -r },
            { w - r, w + T_, -h + r, -h - T_ }, { -T_, r, -h + r, -h - T_ },
        }
        local centers = { { r, -r }, { w - r, -r }, { w - r, -h + r }, { r, -h + r } }
        -- A corner an angled end makes sharp has no curve to keep inside.
        for k, key in ipairs(KEYS) do
            if not ring.round[key] then boxes[k], centers[k] = { 0, 0, 0, 0 }, { 0 / 0, 0 / 0 } end
        end
        local tick = ring.glowDriver:GetScript("OnUpdate")
        for _ = 1, 200 do
            tick(ring.glowDriver, 0.023)
            for _, t in ipairs(ring.glowStrips) do
                if t:IsShown() and t:GetAlpha() > 0 then
                    local _, _, _, x, y = t:GetPoint(1)
                    local tw, th = t:GetSize()
                    for k, b in ipairs(boxes) do
                        local ox = math.min(x + tw, b[2]) - math.max(x, b[1])
                        local oy = math.min(y, b[3]) - math.max(y - th, b[4])
                        T.truthy(ox <= 0.01 or oy <= 0.01, style .. ": a strip in corner " .. k)
                    end
                end
            end
            for _, t in ipairs(ring.glowDots) do
                if t:IsShown() then
                    local _, _, _, x, y = t:GetPoint(1)
                    for k, c in ipairs(centers) do
                        local outX = (k == 1 or k == 4) and x < c[1] or (k == 2 or k == 3) and x > c[1]
                        local outY = (k == 1 or k == 2) and y > c[2] or (k == 3 or k == 4) and y < c[2]
                        if outX and outY then
                            local d = math.sqrt((x - c[1]) ^ 2 + (y - c[2]) ^ 2)
                            T.truthy(d <= r + T_ / 2 + 0.01, style .. ": a light off the curve at corner " .. k)
                        end
                    end
                end
            end
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's report: in a packed city some friendly players kept the game's
-- look, the more players in view the worse. The client numbers its plates up to
-- nameplate150, while the plates already up at a /reload and the check after a
-- loading screen, death or layer swap looked at the first 40 only.
T.test("nameplates: every plate in a crowd of more than 40 is Daylight UI's, after a reload and a resync", function()
    local crowd = 60
    local function player(i)
        return { name = "Crowd" .. i, isPlayer = true, class = "MAGE", reaction = 5, faction = "Alliance",
            health = 100, maxHealth = 100 }
    end
    login(function()
        for i = 1, crowd do stub.units["nameplate" .. i] = player(i) end
    end)
    local M = stub.nameplates.Manager
    local missing = {}
    for i = 1, crowd do
        if not M.byUnit["nameplate" .. i] then missing[#missing + 1] = i end
    end
    T.eq(#missing, 0, "already up at the reload: " .. table.concat(missing, ","))
    -- Plates that came up while the plates were handed back (a loading screen).
    for i = 1, crowd do stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate" .. i) end
    M.Sync()
    missing = {}
    for i = 1, crowd do
        local p = M.byUnit["nameplate" .. i]
        if not (p and p:IsShown()) then missing[#missing + 1] = i end
    end
    T.eq(#missing, 0, "taken again by the check: " .. table.concat(missing, ","))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
