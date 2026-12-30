local stub = require("stub")
local BW = require("bossworld")

-- Fight-long work of the core that changed nothing on screen: the boss timeline
-- placing standing icons every frame, and the low health and mana warnings
-- painted for each other's events.

local function login(set)
    stub.Load({ game = "retail", before = function() BW.Install() end })
    stub.RunTimers()
    for k, v in pairs(set or {}) do DaylightUI:Set("general", "bossTimeline." .. k, v) end
    stub.RunTimers()
    return DaylightUI.BossTimeline.Live()
end

local function count(n, key, obj, ...)
    for _, name in ipairs({ ... }) do
        local real = obj[name]
        obj[name] = function(...)
            n[key] = (n[key] or 0) + 1
            return real(...)
        end
    end
end
local function alpha(r) return stub.Plain(r:GetAlpha()) end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

T.test("boss timeline speed: abilities standing still are neither placed, sized nor faded again", function()
    local v = login()
    BW.Fight(true)
    local far = BW.Add{ name = "Dark Pulse", time = 200 }
    local held = BW.Add{ name = "Tank Slam", time = 12 }
    local near = BW.Add{ name = "Void Rupture", time = 30 }
    BW.Set(held, "state", 1, "STATE_CHANGED")
    BW.Frames()
    local n = {}
    for key, id in pairs({ far = far, held = held, near = near }) do
        local e = v.entries[id]
        count(n, key .. "Place", e, "SetPoint", "ClearAllPoints")
        count(n, key .. "Size", e, "SetSize")
        count(n, key .. "Glow", e.glow, "SetPoint")
        for _, t in ipairs({ e.icon, e.edge, e.rim }) do count(n, key .. "Alpha", t, "SetAlpha") end
    end
    local _, _, _, _, before = v.entries[near]:GetPoint(1)
    for _ = 1, 3 do BW.Tick(1) end
    for _, key in ipairs({ "farPlace", "farSize", "farGlow", "farAlpha", "heldPlace", "heldSize", "heldGlow", "heldAlpha",
        "nearSize", "nearGlow", "nearAlpha" }) do
        T.eq(n[key] or 0, 0, key)
    end
    T.truthy(n.nearPlace > 0, "the moving one is placed")
    local _, _, _, _, after = v.entries[near]:GetPoint(1)
    T.truthy(after < before, "nearer")
    T.eq(v.entries[near].secs:GetText(), "27", "and counts down")
    clean()
end)

T.test("boss timeline speed: what does change still shows: landing, unpausing, a new color, a new size, an icon used again", function()
    local v = login()
    local BT = DaylightUI.BossTimeline
    BW.Fight(true)
    local id = BW.Add{ name = "Dark Pulse", time = 60 }
    BW.Frames()
    local e = v.entries[id]
    T.near(alpha(e.icon), BT.FAR_ALPHA, 1e-6, "waiting at the far end")
    -- Its new color puts the edge back to full in the game, so the fade is set again.
    local n = {}
    count(n, "edge", e.edge, "SetAlpha")
    BW.Set(id, "color", true, "COLOR_CHANGED")
    BW.Frames(1)
    T.truthy((n.edge or 0) > 0, "faded again after the color")
    T.near(alpha(e.edge), BT.FAR_ALPHA, 1e-6)
    BW.Tick(30)
    T.eq(alpha(e.icon), 1, "on the track: full")
    BW.Set(id, "state", 1, "STATE_CHANGED")
    BW.Frames()
    T.near(alpha(e.icon), BT.HELD_ALPHA, 1e-6, "paused: dimmed")
    BW.Set(id, "state", 0, "STATE_CHANGED")
    BW.Tick(27)
    T.eq(alpha(e.icon), 1)
    T.near(e:GetWidth(), 26 * BT.HOT_SIZE, 0.3, "about to land: grown")
    DaylightUI:Set("general", "bossTimeline.icon", 40)
    stub.RunTimers()
    BW.Frames()
    T.near(e:GetWidth(), 40 * BT.HOT_SIZE, 0.3, "the setting reaches it")
    -- Called off, then its icon used for the next ability.
    BW.State(id, "Canceled")
    BW.Frames()
    local again = BW.Add{ name = "Tank Slam", time = 20 }
    BW.Frames()
    local e2 = v.entries[again]
    T.eq(e2, e, "the same icon")
    T.near(e2:GetWidth(), 40, 0.3)
    T.eq(e2:GetNumPoints(), 1)
    local _, _, _, x, y = e2:GetPoint(1)
    T.eq(x, 0, "back on the track, not where it slid off")
    T.near(y, 600 * math.sqrt(20 / 45), 0.5)
    clean()
end)

-- ---------------------------------------------------------------------
-- The low health and mana warnings (CombatText/Feed.lua)
-- ---------------------------------------------------------------------

local function warnings(game, body)
    local power, health, curves, dead = _G.UnitPowerPercent, _G.UnitHealthPercent, _G.C_CurveUtil, _G.UnitIsDeadOrGhost
    local n = { health = 0, mana = 0, h = 0, m = 0, dead = false }
    stub.Load({ game = game, before = function()
        stub.units.player = { name = "Me", class = "DRUID", isPlayer = true, powerToken = "MANA" }
        _G.C_CurveUtil = { CreateCurve = function() return { AddPoint = function() end } end }
        _G.UnitIsDeadOrGhost = function() return n.dead end
        _G.Enum.PowerType = _G.Enum.PowerType or { Mana = 0 }
        _G.UnitHealthPercent = function(u, p, curve)
            if curve and DaylightUI and DaylightUI.CombatText and curve == DaylightUI.CombatText.Warn().curve then
                n.health = n.health + 1
                return n.h
            end
            return health(u, p, curve)
        end
        _G.UnitPowerPercent = function()
            n.mana = n.mana + 1
            return n.m
        end
    end })
    stub.RunTimers()
    n.health, n.mana = 0, 0
    local ok, err = pcall(body, n, DaylightUI.CombatText.Warn())
    _G.UnitPowerPercent, _G.UnitHealthPercent, _G.C_CurveUtil, _G.UnitIsDeadOrGhost = power, health, curves, dead
    if not ok then error(err, 0) end
    clean()
end

for _, game in ipairs({ "forever", "retail" }) do
    local g = game == "retail" and "retail" or nil
    T.test("combat text speed (" .. game .. "): health events paint health, mana events mana, rage and energy nothing", function()
        warnings(g, function(n, warn)
            n.h = 1
            stub.FireEvent("UNIT_HEALTH", "player")
            T.eq(n.health, 1); T.eq(n.mana, 0, "health only")
            T.eq(warn.health:GetAlpha(), 1, "low health shows")
            n.m = 1
            stub.FireEvent("UNIT_POWER_UPDATE", "player", "MANA")
            T.eq(n.health, 1, "mana only"); T.eq(n.mana, 1)
            T.eq(warn.mana:GetAlpha(), 1, "low mana shows")
            -- Cat Form: the mana warning goes at once, and energy paints nothing.
            stub.units.player.powerToken = "ENERGY"
            stub.FireEvent("UNIT_DISPLAYPOWER", "player")
            T.eq(warn.mana:GetAlpha(), 0, "no mana warning in a form")
            n.health, n.mana = 0, 0
            for _ = 1, 10 do stub.FireEvent("UNIT_POWER_UPDATE", "player", "ENERGY") end
            T.eq(n.health + n.mana, 0, "energy ticks")
            stub.units.player.powerToken = "MANA"
            stub.FireEvent("UNIT_DISPLAYPOWER", "player")
            T.eq(warn.mana:GetAlpha(), 1, "back out of it")
        end)
    end)

    T.test("combat text speed (" .. game .. "): dead, then up again with the news late, both warnings come back right", function()
        warnings(g, function(n, warn)
            n.dead = true
            stub.FireEvent("PLAYER_DEAD")
            T.falsy(warn.health:IsShown()); T.falsy(warn.mana:IsShown())
            -- The game still says dead as the event comes; the next health event knows.
            stub.FireEvent("PLAYER_ALIVE")
            T.falsy(warn.health:IsShown())
            n.dead, n.h, n.m = false, 1, 1
            stub.FireEvent("UNIT_HEALTH", "player")
            T.truthy(warn.health:IsShown()); T.truthy(warn.mana:IsShown())
            T.eq(warn.health:GetAlpha(), 1)
            T.eq(warn.mana:GetAlpha(), 1, "the mana warning with it")
        end)
    end)
end
