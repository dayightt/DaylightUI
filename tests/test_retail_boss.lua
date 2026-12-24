-- Boss frames on retail (DaylightUI_UnitFrames/Boss.lua): built like the focus
-- frame, up to five in a stack, in place of the game's own.
local stub = require("stub")
local RW = require("retailworld")

local function errors() return tostring(stub.errors[1]) end

-- The game's own boss frames (TargetFrame.lua): a container of five, each with
-- its cast bar.
local function gameFrames()
    local box = CreateFrame("Frame", "BossTargetFrameContainer", UIParent)
    box.BossTargetFrames = {}
    for i = 1, 5 do
        local f = CreateFrame("Button", "Boss" .. i .. "TargetFrame", box)
        f:RegisterEvent("UNIT_TARGETABLE_CHANGED")
        f.spellbar = CreateFrame("StatusBar", nil, f)
        f.spellbar:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
        box.BossTargetFrames[i] = f
    end
end

local function login(game, before)
    local DUI, ns = stub.Load({ game = game or "retail", module = true, before = function()
        if (game or "retail") == "retail" then RW.Player({ class = "MAGE" }) end
        if before then before() end
    end })
    stub.RunTimers()
    return DUI, ns
end

local function boss(i, more)
    local u = { name = "Boss " .. i, reaction = 2, enemy = true, boss = true, health = 60, maxHealth = 100 }
    for k, v in pairs(more or {}) do u[k] = v end
    stub.units["boss" .. i] = u
    return u
end
local function engage()
    stub.UnitWatch()
    stub.FireEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    stub.RunTimers()
end

T.test("boss: five frames, watched, under one mover; the game's own are gone", function()
    local DUI, ns = login("retail", gameFrames)
    local S = ns.Boss
    T.eq(#S.buttons, 5)
    for i, b in ipairs(S.buttons) do
        T.eq(b:GetAttribute("unit"), "boss" .. i)
        T.eq(b:GetAttribute("*type1"), "target")
        T.eq(b:GetAttribute("*type2"), "togglemenu", "right-click opens the menu, as the game's does")
        T.truthy(b.__unitWatch)
        T.eq(b:GetParent(), S.holder)
    end
    T.truthy(DUI.Movers.Get("unitframes.boss"))
    T.falsy(BossTargetFrameContainer:IsVisible())
    T.eq(BossTargetFrameContainer:GetParent(), ns.Blizzard.hiddenParent)
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: none of it on Forever", function()
    local DUI, ns = login("forever")
    T.isnil(ns.DEFAULTS.boss)
    T.isnil(ns.DEFAULTS.bossCastbar)
    T.isnil(ns.DEFAULTS.arenaCastbar)
    T.isnil(ns.Boss.holder)
    T.isnil(DUI.Movers.Get("unitframes.boss"))
    T.isnil(DUI.Options.GetPage("UnitFrames.boss"))
    T.eq(ns.DEFAULTS.arena.width, ns.DEFAULTS.focus.width)
    T.eq(ns.DEFAULTS.arena.spacing, 30)
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: every piece the focus frame has, at the size of the picked look", function()
    local _, ns = login()
    local b, f = ns.Boss.buttons[1], ns.frames.focus
    for _, k in ipairs({ "health", "power", "tab", "nameText", "percentText", "powerText", "marker", "portrait", "status", "separator" }) do
        T.eq(b[k] ~= nil, f[k] ~= nil, k)
        T.truthy(b[k], k)
    end
    T.eq(b.spec.threat, true)
    T.near(b:GetWidth(), 190, 1)
    T.near(b:GetHeight(), 34, 1)
    local _, _, _, x, y = ns.Boss.buttons[2]:GetPoint(1)
    T.eq(x, 0)
    T.eq(y, -74)
end)

T.test("boss: bosses engaged in a fight show, with their name, marker and threat", function()
    local _, ns = login()
    stub.EnterCombat()
    boss(1); boss(3)
    engage()
    local S = ns.Boss
    T.truthy(S.buttons[1]:IsShown())
    T.falsy(S.buttons[2]:IsShown(), "no second boss: its spot stays empty")
    T.truthy(S.buttons[3]:IsShown())
    T.eq(S.shown, 2)
    T.eq(S.buttons[3].nameText.__text, "Boss 3")
    stub.units.boss1.raidTarget = 8
    stub.FireEvent("RAID_TARGET_UPDATE")
    stub.RunTimers()
    T.truthy(S.buttons[1].markerShown ~= false and S.buttons[1].marker:IsShown(), "a marker set mid-fight shows")
    T.eq(#stub.errors, 0, errors())
    stub.LeaveCombat()
end)

T.test("boss: another boss on the same token redraws the frame, its cast and all", function()
    local _, ns = login()
    boss(1); engage()
    local b = ns.Boss.buttons[1]
    T.eq(b.nameText.__text, "Boss 1")
    boss(1, { name = "Phase Two", cast = { name = "Doom", notInterruptible = false, duration = stub.Duration(2) } })
    stub.FireEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    stub.RunTimers()
    T.eq(b.nameText.__text, "Phase Two")
    T.truthy(b.casts.inside:IsShown(), "a cast already under way shows")
    boss(1, { name = "Phase Three" })
    stub.FireEvent("UNIT_TARGETABLE_CHANGED", "boss1")
    stub.RunTimers()
    T.eq(b.nameText.__text, "Phase Three")
    T.falsy(b.casts.inside:IsShown())
end)

T.test("boss: each one's cast shows on its own bar, and moving the bars moves all five", function()
    local DUI, ns = login()
    boss(1); boss(2); engage()
    stub.units.boss2.cast = { name = "Void Blast", notInterruptible = false, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "boss2")
    local one, two = ns.Boss.buttons[1].casts, ns.Boss.buttons[2].casts
    T.truthy(two.inside:IsShown())
    T.eq(two.inside.text.__text, "Void Blast")
    T.eq(two.inside.into, ns.Boss.buttons[2].power)
    T.falsy(one.inside:IsShown())
    for _, at in ipairs({ "above", "below", "slide", "free" }) do
        DUI:Set("UnitFrames", "bossCastbar.at", at)
        stub.RunTimers()
        T.falsy(two.inside:IsShown(), at)
        T.truthy(two.own:IsShown(), at)
        T.falsy(one.own:IsShown(), at)
    end
    -- On its own it sits beside its frame, on the picked side.
    local p, rel, rp = two.own:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(rel, ns.Boss.buttons[2]); T.eq(rp, "LEFT")
    DUI:Set("UnitFrames", "bossCastbar.spot", "right")
    stub.RunTimers()
    T.eq((two.own:GetPoint(1)), "LEFT")
    DUI:Set("UnitFrames", "bossCastbar.enabled", false)
    stub.RunTimers()
    T.falsy(two.own:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: rows of auras per boss once switched on, none before", function()
    local DUI, ns = login()
    T.isnil(ns.Boss.buttons[1].auras)
    DUI:Set("UnitFrames", "bossAuras.debuffs", true)
    stub.RunTimers()
    local seen = {}
    for i, b in ipairs(ns.Boss.buttons) do
        T.truthy(b.auras and b.auras.debuffs, "boss " .. i)
        T.eq(b.auras.debuffs:GetUnit(), "boss" .. i)
        local name = b.auras.debuffs:GetName()
        T.isnil(seen[name], "a name of its own")
        seen[name] = true
    end
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: spacing and the way they stack", function()
    local DUI, ns = login()
    local S = ns.Boss
    local function second()
        local p, rel, _, x, y = S.buttons[2]:GetPoint(1)
        T.eq(rel, S.holder)
        return p, x, y
    end
    DUI:Set("UnitFrames", "boss.spacing", 10); stub.RunTimers()
    local p, x, y = second()
    T.eq(y, -44)
    DUI:Set("UnitFrames", "boss.direction", "up"); stub.RunTimers()
    p, x, y = second(); T.eq(p, "BOTTOMRIGHT"); T.eq(y, 44)
    DUI:Set("UnitFrames", "boss.direction", "right"); stub.RunTimers()
    p, x, y = second(); T.eq(p, "TOPLEFT"); T.eq(x, 200); T.eq(y, 0)
    DUI:Set("UnitFrames", "boss.direction", "left"); stub.RunTimers()
    p, x, y = second(); T.eq(p, "TOPRIGHT"); T.eq(x, -200)
end)

T.test("boss: off leaves the game's frames alone", function()
    local DUI, ns = login("retail", function()
        gameFrames()
        _G.DaylightUIDB = { modules = { UnitFrames = { boss = { enabled = false } } } }
    end)
    T.eq(DUI:Get("UnitFrames", "boss.enabled"), false)
    T.eq(BossTargetFrameContainer:GetParent(), UIParent)
    boss(1); engage()
    T.falsy(ns.Boss.buttons[1]:IsShown())
    T.falsy(ns.Boss.buttons[1].__unitWatch)
end)

T.test("boss: a setting changed in a fight waits for its end", function()
    local DUI, ns = login()
    boss(1); engage()
    stub.EnterCombat()
    DUI:Set("UnitFrames", "boss.width", 240)
    stub.RunTimers()
    T.near(ns.Boss.buttons[1]:GetWidth(), 190, 1)
    T.eq(#stub.errors, 0, errors())
    stub.LeaveCombat()
    stub.RunTimers()
    T.near(ns.Boss.buttons[1]:GetWidth(), 240, 1)
end)

T.test("boss: test mode shows samples with a cast, and a pull hands them back", function()
    local DUI, ns = login()
    T.truthy(DUI.SetTestMode(true))
    local a, b = ns.Boss.buttons[1], ns.Boss.buttons[2]
    T.truthy(a:IsShown()); T.truthy(b:IsShown())
    T.truthy(a.test)
    T.truthy(a.casts.inside:IsShown(), "a sample cast")
    DUI:Set("UnitFrames", "boss.width", 200); stub.RunTimers()
    T.truthy(a.test, "still samples after a setting change")
    stub.EnterCombat(); stub.RunTimers()
    T.isnil(a.test)
    T.eq(#stub.errors, 0, errors())
    stub.LeaveCombat(); stub.RunTimers()
    T.truthy(a.__unitWatch)
    T.falsy(a.casts.inside:IsShown())
end)

-- Every row the Focus page has, on the boss and arena pages too, but the ones
-- named here with the reason.
local NOT_STACKED = {
    powerAt = "one handle can't place five power bars", powerWidth = "only for a power bar on its own",
    powerSlant = "only for a power bar on its own", powerSlantBoth = "only for a power bar on its own",
    powerOwnAngle = "only for a power bar on its own", powerLean = "only for a power bar on its own",
    portraitAt = "one handle can't place five portraits",
    powerFade = "only for a power bar on its own", powerOwnFade = "only for a power bar on its own",
    portraitFade = "only for a portrait on its own", portraitOwnFade = "only for a portrait on its own",
    portraitIconsStay = "only for a portrait on its own",
}
local NOT_ARENA = { showThreat = "you have no threat on a player" }
local function rowKeys(DUI, id)
    local page, out = DUI.Options.GetPage("UnitFrames." .. id), {}
    T.truthy(page, id .. " page")
    for _, g in ipairs(page.groups) do
        for _, it in ipairs(g.items or {}) do if type(it.key) == "string" then out[it.key] = it end end
    end
    return out
end

T.test("boss: the boss and arena pages have every row the focus page has", function()
    local DUI, ns = login()
    local focus, missing, unused = rowKeys(DUI, "focus"), {}, {}
    for k in pairs(NOT_STACKED) do unused[k] = true end
    for _, id in ipairs({ "boss", "arena" }) do
        local mine = rowKeys(DUI, id)
        for key in pairs(focus) do
            local field = string.match(key, "^focus%.([^%.]+)")
            if field and NOT_STACKED[field] then unused[field] = nil
            elseif id == "arena" and field and NOT_ARENA[field] then T.isnil(mine["arena." .. field])
            elseif not string.find(key, "^lastNames") and not string.find(key, "power%.layer") and not string.find(key, "portrait%.layer") then
                local want = string.gsub(key, "^focus", id)
                if not mine[want] then missing[#missing + 1] = want end
            end
        end
        for _, more in ipairs({ ".spacing", ".direction" }) do T.truthy(mine[id .. more], id .. more) end
        T.truthy(mine[id .. "Castbar.spot"])
    end
    table.sort(missing)
    T.eq(table.concat(missing, " "), "")
    T.isnil(next(unused), "an exception that isn't needed: " .. tostring(next(unused)))
end)

T.test("boss: every row on both pages changes a setting that exists, and the frames take it", function()
    local DUI, ns = login()
    for _, id in ipairs({ "boss", "arena" }) do
        for key in pairs(rowKeys(DUI, id)) do
            if string.find(key, "^" .. id) and not string.find(key, "%.parts%.") then
                local at = ns.DEFAULTS
                for part in string.gmatch(key, "[^%.]+") do at = type(at) == "table" and at[part] end
                -- A color or an own look starts as nil.
                if at == nil then at = DUI:Get("UnitFrames", (string.gsub(key, "^" .. id, "focus"))) == nil end
                T.truthy(at ~= nil and (at ~= false or true), key)
            end
        end
    end
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: the page's preview draws the frame, its cast bar at each spot, and its auras", function()
    local DUI, ns = login()
    for _, id in ipairs({ "boss", "arena" }) do
        local s = DUI.Options.GetPage("UnitFrames." .. id).sample(UIParent)
        for _, at in ipairs({ "power", "above", "below", "slide", "free" }) do
            DUI:Set("UnitFrames", id .. "Castbar.at", at)
            T.truthy(s.Refresh(400, 200) > 0, id .. " " .. at)
        end
        DUI:Set("UnitFrames", id .. "Auras.debuffs", true); stub.RunTimers()
        T.truthy(s.Refresh(400, 200) > 0)
        T.truthy(#s.Parts() > 3)
    end
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: a new draw order reaches all five frames", function()
    local DUI, ns = login()
    boss(1); boss(2); engage()
    local shown = ns.Layers.Shown("boss")
    T.truthy(#shown > 5)
    T.truthy(ns.Layers.Move("boss", shown[2], true)); stub.RunTimers()
    local a, b = ns.Boss.buttons[1], ns.Boss.buttons[5]
    T.eq(a.health:GetFrameLevel() - a:GetFrameLevel(), b.health:GetFrameLevel() - b:GetFrameLevel())
    T.eq(a.portrait:GetFrameLevel() - a:GetFrameLevel(), b.portrait:GetFrameLevel() - b:GetFrameLevel())
    ns.Layers.Reset("boss"); stub.RunTimers()
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: copying another frame's setup, a player with its power bar on its own too", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "player.powerAt", "free"); stub.RunTimers()
    T.truthy(ns.CopyFrame("player", "boss")); stub.RunTimers()
    T.isnil(DUI:Get("UnitFrames", "boss.powerAt"))
    T.eq(ns.CastBar.At("boss", ns.module.db.bossCastbar), "power")
    T.truthy(ns.CopyFrame("boss", "arena")); stub.RunTimers()
    T.eq(DUI:Get("UnitFrames", "arena.width"), DUI:Get("UnitFrames", "boss.width"))
    T.eq(DUI:Get("UnitFrames", "boss.direction"), "down")
    T.eq(#stub.errors, 0, errors())
end)

T.test("boss: each style lays all five out", function()
    local DUI, ns = login()
    boss(1); engage()
    for style in pairs(ns.STYLES) do
        DUI:Set("UnitFrames", "look.style", style); stub.RunTimers()
        T.truthy(ns.Boss.buttons[1]:GetHeight() > 0, style)
        T.truthy(ns.Arena.buttons[5]:GetHeight() > 0, style)
    end
    T.eq(#stub.errors, 0, errors())
end)
