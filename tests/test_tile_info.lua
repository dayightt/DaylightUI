-- What a party or raid tile says about its member: a big defensive on them,
-- lost max health, another phase.
local stub = require("stub")
local shows = require("aura_rules")

local MEMBER = { canAssist = true, groupMember = true }
local GOLD = { 0.941, 0.804, 0.400 }

local function login(game, before)
    local DUI, ns = stub.Load({ game = game, module = true, before = before })
    stub.RunTimers()
    return DUI, ns
end

-- A tile the raid's (or party's) header makes for unit.
local function tile(ns, unit, data, group)
    local h = (group or ns.Raid).header
    stub.units[unit] = data or { name = "Teft", isPlayer = true, class = "WARRIOR", health = 60, maxHealth = 80 }
    local b = CreateFrame("Button", h:GetName() .. "UnitButton1", h)
    b:SetAttribute("unit", unit)
    h.initialConfigFunction(h, b:GetName())
    stub.RunTimers()
    return b
end

local function shown(c, aura, unit)
    for key, g in pairs(c and c.__groups or {}) do
        if (g.max or 0) > 0 and shows(g, unit or MEMBER, aura) then return key end
    end
end

-- ---------------------------------------------------------------------
-- Big defensives
-- ---------------------------------------------------------------------

T.test("retail: a big defensive lights the tile's edge gold and sits on its corner", function()
    local _, ns = login("retail")
    for _, how in ipairs({ { ns.Raid, "raid3" }, { ns.Party, "party1" } }) do
        local b = tile(ns, how[2], nil, how[1])
        local icons, light = b.auraSet.defensives, b.defBox
        T.truthy(icons and light, how[2] .. ": both are there")
        T.eq(icons.__unit, how[2]); T.eq(light.__unit, how[2])
        local OWN = { spellId = 45438, duration = 10, bigDefensive = true }
        local GIVEN = { spellId = 33206, duration = 8, externalDefensive = true }
        local PLAIN = { spellId = 139, duration = 15, mine = true }
        for _, c in ipairs({ icons, light }) do
            T.eq(shown(c, OWN), "big"); T.eq(shown(c, GIVEN), "ext"); T.isnil(shown(c, PLAIN), "no other buff")
        end
        local p = ns.AuraGroups.Placed(icons)
        T.eq(p.s[1], 16); T.eq(p.spot, "topright"); T.eq(p.timeSize, 9); T.truthy(p.timers)
        local btn = b.defBtns[1]
        for _, t in ipairs(btn.highlight.strips) do
            local r, g, bl = t:GetVertexColor()
            T.near(r, GOLD[1], 0.01); T.near(g, GOLD[2], 0.01); T.near(bl, GOLD[3], 0.01)
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("out of sight a defensive's icon and light rest: the client would light any buff", function()
    local _, ns = login("retail")
    local b = tile(ns, "raid3")
    local far = { canAssist = true, groupMember = true, unseen = true }
    local PLAIN = { spellId = 139, duration = 15, mine = true }
    T.truthy(shown(b.defBox, PLAIN, far), "the client's rule, while the group counts")
    stub.units.raid3.visible = false
    ns.GroupParts.UpdateBuffsSeen(b)
    T.isnil(shown(b.defBox, PLAIN, far)); T.isnil(shown(b.auraSet.defensives, PLAIN, far))
end)

T.test("Forever: off, and nothing of a tile changes; switched on it goes by the spell list", function()
    local DUI, ns = login("forever")
    T.eq(DUI:Get("UnitFrames", "raid.auras.defensives.show"), false)
    T.eq(DUI:Get("UnitFrames", "party.auras.defensives.show"), false)
    local b = tile(ns, "raid3")
    T.isnil(b.auraSet.defensives, "not even made"); T.isnil(b.defBox)
    DUI:Set("UnitFrames", "raid.auras.defensives.show", true)
    stub.RunTimers()
    T.eq(shown(b.auraSet.defensives, { spellId = 871, duration = 10 }), "big", "Shield Wall")
    T.eq(shown(b.defBox, { spellId = 871, duration = 10 }), "big")
    T.isnil(shown(b.auraSet.defensives, { spellId = 139, duration = 15 }), "not Renew")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("switched on, recolored and switched off in a fight and in a PvP match: no locked button touched", function()
    local DUI, ns = login("retail")
    local b = tile(ns, "raid3")
    stub.SetRestriction("PvPMatch", true)
    DUI:Set("UnitFrames", "raid.auras.defensives.edgeColor", { 0, 1, 0 })
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    local _, g = b.defBtns[1].highlight.strips[1]:GetVertexColor()
    T.near(g, 1, 0.01, "recolored once it lifts")
    DUI:Set("UnitFrames", "raid.auras.defensives.edge", false)
    stub.RunTimers()
    T.isnil(shown(b.defBox, { spellId = 1, bigDefensive = true }), "the light is off")
    T.eq(shown(b.auraSet.defensives, { spellId = 1, bigDefensive = true }), "big", "the icon stays")
    DUI:Set("UnitFrames", "raid.auras.defensives.show", false)
    stub.RunTimers()
    T.isnil(shown(b.auraSet.defensives, { spellId = 1, bigDefensive = true }))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- Lost max health (retail)
-- ---------------------------------------------------------------------

local function fire(b, event) b:GetScript("OnEvent")(b, event, b.unitToken) end
-- What's easing (Motion's driver) moves on by dt.
local function step(dt)
    local d = DaylightUI.Motion.Driver()
    if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt) end
end
local function settle() for _ = 1, 30 do step(0.05) end stub.RunTimers() end
local function top(bar) local _, hi = bar:GetMinMaxValues(); return stub.Plain(hi) end

T.test("lost max health: a full bar ends where the stripes start, heals and shields keep their scale", function()
    local _, ns = login("retail")
    local b = tile(ns, "raid3", { name = "Teft", isPlayer = true, class = "WARRIOR", health = 80, maxHealth = 80 })
    T.eq(top(b.health), 80); T.isnil(b.lostArt, "nothing made until some is lost")
    stub.units.raid3.maxLost = 0.2
    fire(b, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED")
    settle()
    T.near(top(b.health), 100, 0.01); T.near(top(b.absorbs), 100, 0.01); T.near(top(b.heals), 100, 0.01)
    T.truthy(b.lostArt:IsShown())
    fire(b, "UNIT_HEALTH"); settle()
    T.near(top(b.health), 100, 0.01, "a health change keeps it")
    stub.units.raid3.maxLost = 0
    fire(b, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED")
    settle()
    T.near(top(b.health), 80, 0.01); T.eq(b.lostArt:IsShown(), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("lost max health coming and going with a shield on lands on the last one; the next member starts clean", function()
    local _, ns = login("retail")
    local b = tile(ns, "raid3", { name = "Teft", isPlayer = true, class = "WARRIOR", health = 80, maxHealth = 80, absorbs = 30 })
    for i = 1, 9 do
        stub.units.raid3.maxLost = i % 2 == 1 and 0.3 or 0
        fire(b, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED")
        fire(b, "UNIT_ABSORB_AMOUNT_CHANGED")
        step(0.03)
    end
    settle()
    T.near(b.lostNow, 0.3, 0.001); T.near(top(b.health), 80 / 0.7, 0.01)
    stub.units.raid7 = { name = "Rock", isPlayer = true, class = "HUNTER", health = 80, maxHealth = 80 }
    b:SetAttribute("unit", "raid7")
    b:GetScript("OnAttributeChanged")(b, "unit", "raid7")
    T.eq(b.lostNow, 0); T.near(top(b.health), 80, 0.01, "no leftover, at once")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a hidden answer to lost max health shows nothing, and Forever never asks", function()
    local DUI, ns = login("retail")
    local b = tile(ns, "raid3")
    local real = GetUnitTotalModifiedMaxHealthPercent
    GetUnitTotalModifiedMaxHealthPercent = function() return stub.Secret(0.4) end
    fire(b, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED"); settle()
    T.isnil(b.lostArt)
    GetUnitTotalModifiedMaxHealthPercent = real
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    DUI, ns = login("forever")
    local asked
    real = GetUnitTotalModifiedMaxHealthPercent
    GetUnitTotalModifiedMaxHealthPercent = function() asked = true; return 0.4 end
    DUI:Set("UnitFrames", "raid.showLost", true)   -- a profile from retail
    stub.RunTimers()
    b = tile(ns, "raid3"); settle()
    T.isnil(b.lostArt); T.isnil(asked)
    GetUnitTotalModifiedMaxHealthPercent = real
end)

-- ---------------------------------------------------------------------
-- Another phase
-- ---------------------------------------------------------------------

T.test("another phase: the swirl and a faded tile, only while they're near enough for it to matter", function()
    local _, ns = login("retail")
    local b = tile(ns, "raid3", { name = "Teft", isPlayer = true, class = "WARRIOR", health = 80, maxHealth = 80, raid = true, inRange = true })
    T.eq(b.phaseIcon:IsShown(), false)
    stub.units.raid3.phaseReason = 1
    fire(b, "UNIT_PHASE"); settle()
    T.truthy(b.phaseIcon:IsShown()); T.near(stub.Plain(b.phaseDim), 0.5, 0.001)
    stub.units.raid3.yards = 400
    ns.TileInfo.Tick(b); settle()
    T.eq(b.phaseIcon:IsShown(), false, "too far to matter"); T.isnil(b.phaseDim)
    stub.units.raid3.yards = 30
    ns.TileInfo.Tick(b); settle()
    T.truthy(b.phaseIcon:IsShown(), "back near")
    stub.units.raid3.phaseReason = nil
    fire(b, "UNIT_PHASE"); settle()
    T.eq(b.phaseIcon:IsShown(), false)
    stub.units.raid3.otherParty = true
    fire(b, "UNIT_OTHER_PARTY_CHANGED"); settle()
    T.truthy(b.phaseIcon:IsShown(), "another group in this instance")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("another phase and out of range: the lower opacity, never both at once", function()
    local _, ns = login("retail")
    local b = tile(ns, "raid3")
    b.rangeFade, b.rangeRead, b.rangeAlpha, b.phaseDim = true, "read", 0.4, 0.5
    b.rangeIn = false
    ns.UF.PaintFade(b, 1)
    T.near(stub.Plain(b:GetAlpha()), 0.4, 0.001)
    b.rangeAlpha = 0.7
    ns.UF.PaintFade(b, 1)
    T.near(stub.Plain(b:GetAlpha()), 0.5, 0.001)
    b.rangeIn = true
    ns.UF.PaintFade(b, 1)
    T.near(stub.Plain(b:GetAlpha()), 0.5, 0.001)
end)

T.test("another phase in a battleground or hidden by the client: nothing, no error", function()
    local _, ns = login("retail")
    local b = tile(ns, "raid3")
    local real = UnitPhaseReason
    UnitPhaseReason = function() return stub.Secret(1) end
    fire(b, "UNIT_PHASE"); settle()
    UnitPhaseReason = real
    T.eq(b.phaseIcon:IsShown(), false, "a hidden answer")
    -- Everyone in the other groups is in another party there.
    stub.instance = "pvp"
    stub.units.raid3.phaseReason, stub.units.raid3.otherParty = 1, true
    fire(b, "UNIT_PHASE"); settle()
    stub.instance = nil
    T.eq(b.phaseIcon:IsShown(), false, "a battleground")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a summon wins the spot only when both sit on it", function()
    local DUI, ns = login("retail")
    local b = tile(ns, "raid3")
    stub.units.raid3.phaseReason = 1
    fire(b, "UNIT_PHASE"); settle()
    b.summonStatus = 1
    ns.TileInfo.UpdatePhase(b); settle()
    T.truthy(b.phaseIcon:IsShown(), "their own spots: both")
    DUI:Set("UnitFrames", "raid.phasePos", "center")
    stub.RunTimers()
    b.summonStatus = 1
    ns.TileInfo.UpdatePhase(b); settle()
    T.eq(b.phaseIcon:IsShown(), false)
end)

T.test("Forever: another phase is off until it's switched on, then it works", function()
    local DUI, ns = login("forever")
    local b = tile(ns, "raid3")
    stub.units.raid3.phaseReason = 1
    fire(b, "UNIT_PHASE"); settle()
    T.eq(b.phaseIcon:IsShown(), false); T.isnil(b.phaseDim)
    DUI:Set("UnitFrames", "raid.showPhase", true)
    stub.RunTimers(); settle()
    T.truthy(b.phaseIcon:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- ---------------------------------------------------------------------
-- The settings
-- ---------------------------------------------------------------------

-- Every settings key a page's rows write.
local function rowKeys(page)
    local keys = {}
    for _, g in ipairs(page.groups or {}) do
        for _, it in ipairs(g.items or {}) do if type(it.key) == "string" then keys[it.key] = true end end
    end
    return keys
end

T.test("the new pieces have every row the Buffs group and the Summon icon have, party and raid", function()
    for _, game in ipairs({ "retail", "forever" }) do
        local DUI, ns = login(game)
        for _, id in ipairs({ "party", "raid" }) do
            local page
            for _, p in DUI.Options.Pages() do
                local keys = rowKeys(p)
                if keys[id .. ".auras.buffs.show"] then page = keys; break end
            end
            T.truthy(page, id .. "'s page")
            for _, f in ipairs({ "show", "spot", "grow", "size", "max", "rows", "perRow", "spacing", "x", "y", "timers", "shortTimers",
                                 "swipe", "tooltips", "timeSize", "countSize", "counts", "hide", "only", "timed" }) do
                if page[id .. ".auras.buffs." .. f] then
                    T.truthy(page[id .. ".auras.defensives." .. f], game .. " " .. id .. ": defensives " .. f)
                end
                T.truthy(ns.DEFAULTS[id].auras.defensives[f] ~= nil, id .. ": a default for " .. f)
            end
            for _, f in ipairs({ "edge", "edgeColor" }) do T.truthy(page[id .. ".auras.defensives." .. f], f) end
            for _, f in ipairs({ "showPhase", "phasePos", "phaseSize", "phaseX", "phaseY", "phaseFade", "phaseAlpha" }) do
                T.truthy(page[id .. "." .. f], game .. " " .. id .. ": " .. f)
            end
            for _, f in ipairs({ "showLost", "lostColor", "lostStrength", "lostLine" }) do
                T.eq(page[id .. "." .. f] == true, game == "retail", game .. " " .. id .. ": " .. f)
            end
        end
    end
end)

T.test("the new pieces move to every spot, on party and raid", function()
    local DUI, ns = login("retail")
    for _, how in ipairs({ { ns.Raid, "raid3", "raid" }, { ns.Party, "party1", "party" } }) do
        local b = tile(ns, how[2], nil, how[1])
        local seen = {}
        for _, spot in ipairs(ns.Spots.ORDER) do
            DUI:Set("UnitFrames", how[3] .. ".auras.defensives.spot", spot)
            DUI:Set("UnitFrames", how[3] .. ".phasePos", spot)
            stub.RunTimers()
            T.eq(ns.AuraGroups.Placed(b.auraSet.defensives).spot, spot)
            local p, rel, rp, x, y = b.phaseIcon:GetPoint(1)
            local at = table.concat({ tostring(p), tostring(rp), tostring(x), tostring(y) }, " ")
            T.isnil(seen[at], how[3] .. ": " .. spot .. " is a place of its own")
            seen[at] = true
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("test mode's tiles show the three pieces", function()
    local _, ns = login("retail")
    local list = ns.Raid.group:EnsurePreview()
    ns.Raid.group:FillSamples(list, 20, ns.Raid.group:Config())
    local seen = { def = 0, lost = 0, phase = 0 }
    for _, b in ipairs(list) do
        if b:IsShown() then
            if b.sampleDef:IsShown() then seen.def = seen.def + 1 end
            if b.lostArt and b.lostArt:IsShown() then seen.lost = seen.lost + 1 end
            if b.phaseIcon:IsShown() then seen.phase = seen.phase + 1 end
        end
    end
    T.eq(seen.def, 2); T.eq(seen.lost, 1); T.eq(seen.phase, 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
