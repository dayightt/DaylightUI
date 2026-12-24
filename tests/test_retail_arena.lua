-- Arena opponents on retail (DaylightUI_UnitFrames/Arena.lua, ArenaParts.lua):
-- the focus frame's look, with the game's own extras beside each one.
local stub = require("stub")
local RW = require("retailworld")

local function errors() return tostring(stub.errors[1]) end
local ENGAGED = 3

-- The game's arena frame (CompactArenaFrame.lua), each member with its tray of
-- diminishing returns, and the match state it reads (UnitFrameUtil.lua).
local match
local function arenaWorld()
    match = { arena = true, active = false, over = false, state = 0, specs = 0, opponents = 0, spells = {}, asked = {} }
    local game = CreateFrame("Frame", "CompactArenaFrame", UIParent)
    game.memberUnitFrames = {}
    for i = 1, 5 do
        local m = CreateFrame("Button", "CompactArenaFrameMember" .. i, game)
        m.SpellDiminishStatusTray = CreateFrame("Frame", nil, m)
        m.SpellDiminishStatusTray:SetSize(60, 26)
        m.SpellDiminishStatusTray:SetPoint("TOPLEFT", m, "TOPRIGHT")
        game.memberUnitFrames[i] = m
    end
    Enum.PvPMatchState = Enum.PvPMatchState or { Inactive = 0, Waiting = 1, StartUp = 2, Engaged = ENGAGED, PostRound = 4, Complete = 5 }
    _G.C_PvP = _G.C_PvP or {}
    C_PvP.IsMatchConsideredArena = function() return match.arena end
    C_PvP.IsMatchActive = function() return match.active end
    C_PvP.IsMatchComplete = function() return match.over end
    C_PvP.GetActiveMatchState = function() return match.state end
    C_PvP.GetArenaCrowdControlInfo = function(u) return match.spells[u] end
    C_PvP.GetArenaCrowdControlDuration = function(u) return stub.Duration(match.left or 0) end
    C_PvP.RequestCrowdControlSpell = function(u) match.asked[u] = (match.asked[u] or 0) + 1 end
    _G.GetNumArenaOpponentSpecs = function() return match.specs end
    _G.GetNumArenaOpponents = function() return match.opponents end
    _G.C_Spell = _G.C_Spell or {}
    C_Spell.GetSpellTexture = function(id) return id, id end
    _G.UnitFrameUtil = {
        GetArenaOpponentSpecDisplayInfo = function(i)
            local s = match.secret and stub.Secret or function(v) return v end
            return { hasSpec = s(true), specName = s("Frost " .. i), className = s("Mage"), specIcon = s(135846),
                     barColorR = s(0.2), barColorG = s(0.8), barColorB = s(0.9) }
        end,
        UpdateArenaOpponentSpecDisplay = function(e) e.roleIcon:SetTexture(1) end,
    }
end

local function login(before)
    local DUI, ns = stub.Load({ game = "retail", module = true, before = function()
        RW.Player({ class = "MAGE" })
        arenaWorld()
        if before then before() end
    end })
    stub.RunTimers()
    return DUI, ns
end

local function enemy(i, more)
    local u = { name = "Enemy " .. i, class = "WARRIOR", isPlayer = true, enemy = true, reaction = 2, health = 40, maxHealth = 100 }
    for k, v in pairs(more or {}) do u[k] = v end
    stub.units["arena" .. i] = u
end
local function seen(i, what)
    stub.UnitWatch()
    stub.FireEvent("ARENA_OPPONENT_UPDATE", "arena" .. i, what or "seen")
    stub.RunTimers()
end

T.test("arena: five opponents like the focus frame, the game's own hidden", function()
    local DUI, ns = login()
    local S = ns.Arena
    T.eq(#S.buttons, 5)
    T.near(S.buttons[1]:GetWidth(), 190, 1)
    T.near(S.buttons[1]:GetHeight(), 34, 1)
    T.eq(select(5, S.buttons[2]:GetPoint(1)), -84)
    T.eq(S.buttons[1]:GetAttribute("*type2"), "focus", "right-click sets focus, as the game's does")
    T.eq(CompactArenaFrame:GetParent(), ns.Blizzard.hiddenParent)
    T.falsy(DUI.Movers.Get("unitframes.arena").suspended)
    enemy(2); stub.EnterCombat(); seen(2)
    T.truthy(S.buttons[2]:IsShown())
    T.eq(S.buttons[2].nameText.__text, "Enemy 2")
    T.eq(#stub.errors, 0, errors())
    stub.LeaveCombat()
end)

T.test("arena: the game's diminishing returns move under Daylight UI's frames", function()
    local DUI, ns = login()
    for i, b in ipairs(ns.Arena.buttons) do
        local tray = CompactArenaFrame.memberUnitFrames[i].SpellDiminishStatusTray
        T.eq(tray:GetParent(), b.dr, "tray " .. i)
        T.near(tray:GetScale(), 16 / 26, 0.001)
        T.truthy(b.dr:IsShown())
        T.eq(select(2, b.dr:GetPoint(1)), b)
    end
    -- A cast bar under the frame pushes them down.
    local y = select(5, ns.Arena.buttons[1].dr:GetPoint(1))
    DUI:Set("UnitFrames", "arenaCastbar.at", "below"); stub.RunTimers()
    T.truthy(select(5, ns.Arena.buttons[1].dr:GetPoint(1)) < y)
    DUI:Set("UnitFrames", "arena.dr.show", false); stub.RunTimers()
    T.falsy(ns.Arena.buttons[1].dr:IsShown())
end)

T.test("arena: a game arena frame made in a fight gives up its trays once it's over", function()
    local game
    local DUI, ns = login(function() game = CompactArenaFrame; _G.CompactArenaFrame = nil end)
    stub.EnterCombat()
    _G.CompactArenaFrame = game
    enemy(1); seen(1)
    T.eq(game.memberUnitFrames[1].SpellDiminishStatusTray:GetParent(), game.memberUnitFrames[1])
    T.eq(#stub.errors, 0, errors())
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(game.memberUnitFrames[1].SpellDiminishStatusTray:GetParent(), ns.Arena.buttons[1].dr)
end)

T.test("arena: the trinket shows with its cooldown, secret spell or not", function()
    local DUI, ns = login()
    enemy(1); seen(1)
    local t = ns.Arena.buttons[1].trinket
    T.falsy(t:IsShown(), "not known yet")
    T.truthy((match.asked.arena1 or 0) > 0, "asked for")
    match.left = 90
    t:GetScript("OnEvent")(t, "ARENA_CROWD_CONTROL_SPELL_UPDATE", "arena1", stub.Secret(336126))
    T.truthy(t:IsShown())
    T.eq(t.cd.__duration:GetRemainingDuration(), 90)
    match.left = 30
    t:GetScript("OnEvent")(t, "ARENA_COOLDOWNS_UPDATE")
    T.eq(t.cd.__duration:GetRemainingDuration(), 30)
    t:GetScript("OnEvent")(t, "ARENA_CROWD_CONTROL_SPELL_UPDATE", "arena1", 0)
    T.falsy(t:IsShown(), "none equipped")
    t:GetScript("OnEvent")(t, "ARENA_CROWD_CONTROL_SPELL_UPDATE", "arena1", 336126)
    DUI:Set("UnitFrames", "arena.trinket.show", false); stub.RunTimers()
    T.falsy(t:IsShown())
    DUI:Set("UnitFrames", "arena.trinket.show", true); stub.RunTimers()
    T.truthy(t:IsShown())
    T.eq(#stub.errors, 0, errors())
end)

T.test("arena: crowd control on them is one square icon off the left end", function()
    local DUI, ns = login()
    local names = {}
    for i, b in ipairs(ns.Arena.buttons) do
        local c = b.cc.box
        T.eq(c:GetUnit(), "arena" .. i)
        T.isnil(names[c:GetName()]); names[c:GetName()] = true
        T.near(c:GetWidth(), 30, 0.5); T.near(c:GetHeight(), 30, 0.5)
        local p, rel, rp, x = b.cc:GetPoint(1)
        T.eq(p, "RIGHT"); T.eq(rel, b); T.eq(rp, "LEFT"); T.eq(x, -6)
    end
    DUI:Set("UnitFrames", "arena.cc.size", 40); stub.RunTimers()
    T.near(ns.Arena.buttons[1].cc.box:GetWidth(), 40, 0.5)
    T.eq(#stub.errors, 0, errors())
end)

T.test("arena: a cast bar beside the frame clears the icons on that side", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "arenaCastbar.at", "free"); stub.RunTimers()
    local b = ns.Arena.buttons[1]
    local near = select(4, b.casts.own:GetPoint(1))
    T.truthy(near <= -(6 + 30), "past the crowd control icon")
    DUI:Set("UnitFrames", "arena.cc.show", false); stub.RunTimers()
    T.eq(select(4, b.casts.own:GetPoint(1)), near + 36)
end)

T.test("arena: specs show before the match, and give way to the opponents", function()
    local _, ns = login()
    local AP = ns.ArenaParts
    match.active, match.state, match.specs, match.secret = true, 2, 3, true
    stub.FireEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS"); stub.RunTimers()
    for i = 1, 3 do
        T.truthy(AP.rows[i] and AP.rows[i]:IsShown(), "row " .. i)
        T.eq(AP.rows[i].what, "prep")
    end
    T.falsy(AP.rows[4] and AP.rows[4]:IsShown())
    -- The gates open in a fight: one is seen, the others are stealthed.
    match.state = ENGAGED
    stub.EnterCombat()
    enemy(1); seen(1)
    stub.FireEvent("PVP_MATCH_STATE_CHANGED"); stub.RunTimers()
    T.falsy(AP.rows[1]:IsShown(), "seen: the real frame")
    T.eq(AP.rows[2].what, "unseen")
    T.truthy(AP.rows[2]:IsShown())
    T.eq(#stub.errors, 0, errors())
    match.active, match.arena = false, false
    stub.FireEvent("PVP_MATCH_STATE_CHANGED"); stub.RunTimers()
    T.falsy(AP.rows[2]:IsShown(), "gone after the match")
    stub.LeaveCombat()
end)

T.test("arena: an opponent out of sight dims in the fight, and comes back", function()
    local DUI, ns = login()
    match.active, match.state, match.opponents = true, ENGAGED, 1
    enemy(1); seen(1)
    local b = ns.Arena.buttons[1]
    stub.EnterCombat()
    seen(1, "unseen")
    T.near(b:GetAlpha(), 0.55, 0.01)
    seen(1, "seen")
    T.near(b:GetAlpha(), 1, 0.01)
    stub.LeaveCombat()
    DUI:Set("UnitFrames", "arena.showUnseen", false); stub.RunTimers()
    seen(1, "unseen")
    T.near(b:GetAlpha(), 1, 0.01)
    T.eq(#stub.errors, 0, errors())
end)

T.test("arena: no rows in a battleground", function()
    local _, ns = login()
    match.arena, match.active, match.state, match.specs = false, true, ENGAGED, 3
    stub.FireEvent("PVP_MATCH_STATE_CHANGED"); stub.RunTimers()
    T.isnil(next(ns.ArenaParts.rows))
end)

T.test("arena: test mode shows every extra, never the game's tray, and a pull clears them", function()
    local DUI, ns = login()
    local b = ns.Arena.buttons[1]
    T.truthy(DUI.SetTestMode(true))
    T.truthy(b:IsShown()); T.truthy(b.trinket:IsShown())
    T.truthy(b.drSamples[1]:IsShown())
    T.falsy(b.dr:IsShown(), "the tray's holder")
    DUI:Set("UnitFrames", "arena.dr.size", 24); stub.RunTimers()
    T.near(b.drSamples[1]:GetWidth(), 24, 0.5)
    T.falsy(b.dr:IsShown(), "still, after a change")
    stub.EnterCombat(); stub.RunTimers()
    T.falsy(b.trinket:IsShown()); T.falsy(b.drSamples[1]:IsShown())
    T.eq(#stub.errors, 0, errors())
    stub.LeaveCombat(); stub.RunTimers()
    T.truthy(b.dr:IsShown()); T.truthy(b.__unitWatch)
end)

T.test("arena: turned off, the game's frames and trays stay the game's", function()
    local DUI, ns = login(function()
        _G.DaylightUIDB = { modules = { UnitFrames = { arena = { enabled = false } } } }
    end)
    T.eq(DUI:Get("UnitFrames", "arena.enabled"), false)
    T.eq(CompactArenaFrame:GetParent(), UIParent)
    for i = 1, 5 do
        local m = CompactArenaFrame.memberUnitFrames[i]
        T.eq(m.SpellDiminishStatusTray:GetParent(), m)
    end
    for _, b in ipairs(ns.Arena.buttons) do T.falsy(b.__unitWatch) end
    match.active, match.state, match.specs = true, 2, 3
    stub.FireEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS"); stub.RunTimers()
    T.isnil(next(ns.ArenaParts.rows))
end)

T.test("arena: a locked match, with settings changed in and between its fights, breaks nothing", function()
    local DUI, ns = login()
    match.active, match.state, match.specs, match.secret = true, 2, 3, true
    stub.SetRestriction("PvPMatch", true)
    stub.FireEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
    -- Between fights but still locked: the client's aura buttons can't be restyled.
    DUI:Set("UnitFrames", "arena.cc.size", 44)
    DUI:Set("UnitFrames", "arenaAuras.debuffs", true)
    DUI:Set("UnitFrames", "arenaCastbar.at", "free")
    stub.RunTimers()
    match.state = ENGAGED
    stub.EnterCombat()
    for i = 1, 3 do enemy(i); seen(i) end
    DUI:Set("UnitFrames", "arena.dr.size", 30)
    DUI:Set("UnitFrames", "arena.trinket.size", 40)
    seen(2, "unseen"); seen(2, "destroyed"); seen(2, "seen")
    stub.RunTimers()
    T.eq(#stub.errors, 0, errors())
    T.near(ns.Arena.buttons[1].trinket:GetWidth(), 24, 0.5, "waits for the fight's end")
    stub.LeaveCombat(); stub.SetRestriction("PvPMatch", false); stub.RunTimers()
    T.near(ns.Arena.buttons[1].trinket:GetWidth(), 40, 0.5)
    T.near(ns.Arena.buttons[1].dr.tray:GetScale(), 30 / 26, 0.001)
    T.eq(#stub.errors, 0, errors())
end)
