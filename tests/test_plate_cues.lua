local stub = require("stub")

-- What needs you on an enemy's plate: important casts, casts aimed at you, your
-- focus, mobs that aren't in the fight, and debuffs ready to refresh.

local plates, aim, important, atYou, focus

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

local function login(game, set)
    plates, aim, important, atYou, focus = {}, { name = "Jaina", class = "MAGE" }, {}, {}, nil
    stub.Load({ nameplates = true, game = game, before = function()
        _G.C_NamePlate = { GetNamePlateForUnit = function(unit)
            stub.CheckPlateUnit(unit)
            if unit == "focus" then unit = focus or "" end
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
        _G.C_CurveUtil = _G.C_CurveUtil or {}
        _G.C_CurveUtil.EvaluateColorValueFromBoolean = function(v, t, f)
            local out = stub.Plain(stub.Plain(v) and t or f)
            if issecretvalue(v) or issecretvalue(t) or issecretvalue(f) then return stub.Secret(out) end
            return out
        end
        _G.UnitSpellTargetName = function() if aim.name then return stub.Secret(aim.name) end end
        _G.UnitSpellTargetClass = function() if aim.class then return stub.Secret(aim.class) end end
        _G.PlayerIsSpellTarget = function(u) return stub.Secret(atYou[u] == true) end
        _G.C_Spell = _G.C_Spell or {}
        _G.C_Spell.IsSpellImportant = function(id)
            local v = important[stub.Plain(id)] == true
            return issecretvalue(id) and stub.Secret(v) or v
        end
        stub.units = {
            player = { name = "Me", class = "WARRIOR", isPlayer = true },
            nameplate1 = { name = "Shadowguard Mage", hostile = true, reaction = 2, health = 60, maxHealth = 100, pct = 60 },
            nameplate2 = { name = "Dark Hound", hostile = true, reaction = 2, health = 90, maxHealth = 100, pct = 90 },
            nameplate3 = { name = "Rival", hostile = true, reaction = 2, isPlayer = true, class = "MAGE", health = 90, maxHealth = 100, pct = 90 },
        }
    end })
    stub.RunTimers()
    for k, v in pairs(set or {}) do DaylightUI:Set("Nameplates", k, v) end
    stub.RunTimers()
    return stub.nameplates
end

local function settle()
    for _ = 1, 30 do
        local d = DaylightUI.Motion.Driver()
        if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 0.05) end
    end
    stub.RunTimers()
end

local function added(unit)
    stub.FireEvent("NAME_PLATE_UNIT_ADDED", unit)
    stub.RunTimers()
    return stub.nameplates.Manager.byUnit[unit]
end

local function cast(unit, id)
    stub.units[unit].cast = { name = "Shadow Bolt", texture = 1, spellID = id or 686, duration = stub.Duration(2) }
    stub.FireEvent("UNIT_SPELLCAST_START", unit)
    settle()
end

local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function alpha(r) return stub.Plain(r:GetAlpha()) end
local function rgb(tex)
    local v = tex.__vertex or tex.__color or {}
    return stub.Plain(v[1]), stub.Plain(v[2]), stub.Plain(v[3])
end

T.test("plate cues: an important cast glows orange, another one doesn't, in a fight too", function()
    local NP = login("retail")
    important[100] = true
    local p = added("nameplate1")
    stub.EnterCombat()
    cast("nameplate1", 100)
    local cue = p.cast.cue
    T.truthy(cue and cue:IsShown(), "the light is up")
    T.near(alpha(cue.light), 1, 1e-6, "important: lit")
    local r = rgb(cue.glow.pieces.TOP)
    T.near(r, NP.DEFAULTS.importantColor[1], 0.01)
    T.eq(alpha(cue.you), 0, "not aimed at you: no YOU")
    cast("nameplate1", 200)
    T.near(alpha(cue.light), 0, 1e-6, "an ordinary cast: dark")
    clean()
    stub.LeaveCombat()
end)

T.test("plate cues: a cast aimed at you glows red and says YOU, over the orange", function()
    local NP = login("retail")
    important[100] = true
    atYou.nameplate1 = true
    local p = added("nameplate1")
    cast("nameplate1", 100)
    local cue = p.cast.cue
    T.near(alpha(cue.light), 1, 1e-6)
    local _, g = rgb(cue.line.pieces.LEFT)
    T.near(g, NP.DEFAULTS.youColor[2], 0.01, "red wins over orange")
    T.eq(alpha(cue.you), 1)
    T.eq(cue.you:GetText(), "YOU")
    T.eq(alpha(p.cast.target), 0, "your own name gives way to YOU")
    -- The same bar, now a cast at somebody else.
    atYou.nameplate1 = nil
    cast("nameplate1", 200)
    T.near(alpha(cue.light), 0, 1e-6)
    T.eq(alpha(cue.you), 0)
    T.eq(alpha(p.cast.target), 1)
    clean()
end)

T.test("plate cues: every aimed cast names its target, on for retail and off on Forever", function()
    local NP = login("retail")
    T.eq(NP.DEFAULTS.castTarget, true)
    local p = added("nameplate1")
    cast("nameplate1")
    T.eq(stub.Text(p.cast.target), "Jaina")
    NP = login()
    T.eq(NP.DEFAULTS.castTarget, false)
    clean()
end)

T.test("plate cues: an interrupted cast loses its light, and six casts at once each keep their own", function()
    login("retail")
    important[100], atYou.nameplate2 = true, true
    local a, b = added("nameplate1"), added("nameplate2")
    cast("nameplate1", 100)
    cast("nameplate2", 200)
    local red, orange = select(2, rgb(b.cast.cue.glow.pieces.TOP)), select(2, rgb(a.cast.cue.glow.pieces.TOP))
    T.truthy(red < orange, "one red, one orange")
    stub.units.nameplate1.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "nameplate1", "x", 100, "y")
    settle()
    T.falsy(a.cast.cue:IsShown() and alpha(a.cast.cue) > 0.01, "interrupted: the light is gone")
    T.truthy(b.cast.cue:IsShown(), "the other one stays")
    clean()
end)

T.test("plate cues: your focus has the purple edge and stripes and keeps its threat color", function()
    local NP = login("retail")
    local p, q = added("nameplate1"), added("nameplate2")
    local before = { rgb(p.health:GetStatusBarTexture()) }
    focus = "nameplate1"
    stub.FireEvent("PLAYER_FOCUS_CHANGED")
    settle()
    T.truthy(p.isFocus)
    T.eq(p.body.borderColor, DaylightUI:Get("Nameplates", "focusColor"), "the edge")
    T.truthy(p.focusCue.stripes:IsShown() and p.focusCue.glow:IsShown())
    T.eq((rgb(p.health:GetStatusBarTexture())), before[1], "the health color stays")
    T.falsy(q.isFocus)
    -- It walks out of view and back.
    stub.FireEvent("NAME_PLATE_UNIT_REMOVED", "nameplate1")
    T.falsy(p.isFocus)
    p = added("nameplate1")
    T.truthy(p.isFocus, "back in view, marked again")
    -- Threat on the border wins over the edge, the stripes stay.
    DaylightUI:Set("Nameplates", "threat", true)
    DaylightUI:Set("Nameplates", "threatBorder", true)
    stub.RunTimers()
    stub.SetGroup(true, false, 2)
    stub.units.nameplate1.threatList = { player = { status = 3, scaled = 100, raw = 0, value = 0 } }
    stub.FireEvent("UNIT_THREAT_LIST_UPDATE", "nameplate1")
    T.eq(p.body.borderColor, p.threatNow, "threat on the edge")
    T.truthy(p.focusCue.stripes:IsShown())
    focus = nil
    stub.FireEvent("PLAYER_FOCUS_CHANGED")
    settle()
    T.falsy(p.isFocus)
    T.falsy(p.focusCue.stripes:IsShown() or p.focusCue.glow:IsShown(), "no focus: gone")
    stub.SetGroup(false)
    clean()
    T.truthy(NP)
end)

T.test("plate cues: in a fight, a mob that isn't in it goes dull; out of a fight none do", function()
    local NP = login("retail")
    stub.units.nameplate1.combat = true
    local a, b, rival = added("nameplate1"), added("nameplate2"), added("nameplate3")
    T.falsy(b.idle, "out of a fight nothing is dull")
    stub.EnterCombat()
    stub.RunTimers()
    settle()
    T.truthy(b.idle)
    T.near(b:GetAlpha(), NP.DEFAULTS.dullAlpha, 0.01)
    T.falsy(a.idle, "the one you fight stays")
    T.near(a:GetAlpha(), 1, 0.01)
    T.falsy(rival.idle, "players are never dull")
    -- It starts casting: full opacity at once.
    cast("nameplate2")
    T.near(b:GetAlpha(), 1, 0.01, "a casting mob shows in full")
    stub.units.nameplate2.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "nameplate2")
    -- Pulled.
    stub.units.nameplate2.combat = true
    stub.FireEvent("UNIT_FLAGS", "nameplate2")
    settle()
    T.falsy(b.idle, "pulled: back to normal")
    T.near(b:GetAlpha(), 1, 0.01)
    -- It resets mid fight.
    stub.units.nameplate2.combat = false
    stub.FireEvent("UNIT_FLAGS", "nameplate2")
    T.truthy(b.idle)
    stub.units.target = stub.units.nameplate2
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.falsy(b.idle, "your target is never dull")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(b.idle)
    stub.LeaveCombat()
    stub.RunTimers()
    settle()
    T.falsy(b.idle)
    T.near(b:GetAlpha(), 1, 0.01)
    clean()
end)

T.test("plate cues: a debuff ready to refresh glows green, by the client, and follows its switch after a fight", function()
    login("retail")
    local p = added("nameplate1")
    local btn = p.auras.debuffs.buttons[1]
    T.eq(#btn.__pandemic, 2, "handed to the client")
    T.eq(p.auras.cc.buttons[1].__pandemic, nil, "only on your debuffs")
    stub.SetRestriction("PvPMatch", true)
    DaylightUI:Set("Nameplates", "refreshGlow", false)
    stub.RunTimers()
    T.eq(#btn.__pandemic, 2, "locked: left alone")
    stub.SetRestriction("PvPMatch", false)
    stub.RunTimers()
    T.eq(#btn.__pandemic, 0, "taken back once it unlocks")
    DaylightUI:Set("Nameplates", "refreshGlow", true)
    stub.RunTimers()
    T.eq(#btn.__pandemic, 2)
    clean()
end)

T.test("plate cues: on Forever everything is off, nothing made and nothing asked", function()
    local NP = login()
    local asked = 0
    _G.PlayerIsSpellTarget = function() asked = asked + 1 end
    _G.C_Spell.IsSpellImportant = function() asked = asked + 1 end
    for _, k in ipairs({ "importantGlow", "youGlow", "youText", "focusLook", "dullIdle", "refreshGlow" }) do
        T.eq(NP.DEFAULTS[k], false, k)
    end
    focus = "nameplate1"
    local p = added("nameplate1")
    stub.FireEvent("PLAYER_FOCUS_CHANGED")
    stub.EnterCombat()
    cast("nameplate1", 100)
    T.eq(p.cast.cue, nil)
    T.eq(p.focusCue, nil)
    T.eq(p.body.borderColor, nil)
    T.falsy(p.idle)
    T.eq(p.auras.debuffs.buttons[1].__pandemic, nil)
    T.eq(asked, 0)
    clean()
    stub.LeaveCombat()
    -- And they work there once picked.
    DaylightUI:Set("Nameplates", "youGlow", true)
    DaylightUI:Set("Nameplates", "focusLook", true)
    stub.RunTimers()
    T.truthy(p.cast.cue and p.focusCue)
    clean()
end)

-- Other players' debuffs on enemy plates.
for _, game in ipairs({ "forever", "retail" }) do
    local load = game == "retail" and "retail" or nil

    T.test("plate debuffs, " .. game .. ": only yours by default, and nothing is made for the others", function()
        local NP = login(load)
        T.eq(NP.DEFAULTS.debuffFilter, "mine")
        local p = added("nameplate1")
        T.eq(p.auras.debuffs.__groups.others, nil)
        T.eq(#p.auras.debuffs.buttons, stub.AURA_BATCH)
        clean()
    end)

    T.test("plate debuffs, " .. game .. ": mine first, then others, each up to its own count", function()
        login(load)
        local p = added("nameplate1")
        DaylightUI:Set("Nameplates", "refreshGlow", true)
        DaylightUI:Set("Nameplates", "debuffFilter", "all")
        stub.RunTimers()
        local c = p.auras.debuffs
        local mine, others = c.__groups.mine, c.__groups.others
        T.truthy(others, "added to a plate already up")
        T.eq(others.filter, "HARMFUL|!PLAYER|!CROWD_CONTROL", "never yours twice, nor the crowd control icon's")
        T.truthy(mine.layout.layoutIndex < others.layout.layoutIndex, "yours come first")
        T.eq(mine.max, 6)
        T.eq(others.max, 4)
        T.eq(others.layout.elementWidth, mine.layout.elementWidth)
        T.eq(#(mine.button.__pandemic or {}), 2, "yours can light up")
        T.eq(#(others.button.__pandemic or {}), 0, "you can't refresh someone else's")
        T.truthy(added("nameplate2").auras.debuffs.__groups.others, "and on a plate put up afterwards")
        DaylightUI:Set("Nameplates", "maxOtherDebuffs", 2)
        DaylightUI:Set("Nameplates", "debuffSize", 30)
        stub.RunTimers()
        T.eq(others.max, 2)
        T.near(others.button:GetWidth(), 30, 0.01, "they follow the size")
        DaylightUI:Set("Nameplates", "debuffs", false)
        stub.RunTimers()
        T.eq(mine.max + others.max, 0, "off with the row")
        DaylightUI:Set("Nameplates", "debuffs", true)
        DaylightUI:Set("Nameplates", "debuffFilter", "mine")
        stub.RunTimers()
        T.eq(mine.max, 6)
        T.eq(others.max, 0, "back to only yours")
        clean()
    end)

    T.test("plate debuffs, " .. game .. ": picked in a battleground, others' icons still get their look", function()
        login(load)
        local p = added("nameplate1")
        stub.SetRestriction("PvPMatch", true)
        DaylightUI:Set("Nameplates", "debuffFilter", "all")
        stub.RunTimers()
        local others = p.auras.debuffs.__groups.others
        T.truthy(others)
        T.eq(others.max, 4)
        T.near(others.button:GetWidth(), 24, 0.01)
        T.truthy(others.button.__icon and others.button.__time)
        DaylightUI:Set("Nameplates", "debuffSize", 30)
        stub.RunTimers()
        T.eq(stub.lockErrors, 0)
        T.near(others.button:GetWidth(), 24, 0.01, "locked until the match ends")
        stub.SetRestriction("PvPMatch", false)
        stub.RunTimers()
        T.near(others.button:GetWidth(), 30, 0.01)
        clean()
    end)

    T.test("plate debuffs, " .. game .. ": a full second line keeps clear of the buffs above it", function()
        local NP = login(load)
        local one = select(2, NP.Auras.Room("debuffs", 170))
        DaylightUI:Set("Nameplates", "debuffFilter", "all")
        stub.RunTimers()
        local across, up = NP.Auras.Room("debuffs", 170)
        T.truthy(across <= 170, "never wider than a line")
        T.truthy(up >= one * 2 - 1, "ten icons take two lines: " .. up)
        DaylightUI:Set("Nameplates", "maxDebuffs", 3)
        DaylightUI:Set("Nameplates", "maxOtherDebuffs", 3)
        T.eq(select(2, NP.Auras.Room("debuffs", 170)), one, "six fit on one")
        clean()
    end)

    T.test("plate debuffs, " .. game .. ": the preview shows others' after yours and wraps like the game", function()
        local NP = login(load)
        local s = NP.Sample.New("auras", CreateFrame("Frame", nil, UIParent))
        local function shown()
            s.Refresh(600, 200)
            local n = 0
            for _, icon in ipairs(s.p.sampleAuras.debuffs.icons) do if icon:IsShown() then n = n + 1 end end
            return n, s.p.sampleAuras.debuffs
        end
        T.eq(shown(), 3)
        DaylightUI:Set("Nameplates", "debuffFilter", "all")
        local n, row = shown()
        T.eq(n, 6)
        local flat = row:GetHeight()
        DaylightUI:Set("Nameplates", "maxDebuffs", 2)
        DaylightUI:Set("Nameplates", "maxOtherDebuffs", 1)
        T.eq(shown(), 3)
        DaylightUI:Set("Nameplates", "maxDebuffs", 6)
        DaylightUI:Set("Nameplates", "maxOtherDebuffs", 4)
        DaylightUI:Set("Nameplates", "debuffSize", 36)
        n, row = shown()
        T.eq(n, 6)
        T.truthy(row:GetWidth() <= 170, "no wider than the plate")
        T.truthy(row:GetHeight() > flat * 2, "on two lines")
        clean()
    end)
end
