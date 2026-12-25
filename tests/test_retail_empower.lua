-- Retail's empowered casts (an Evoker holds the key to charge, lets go to cast)
-- on Daylight UI's cast bars. They come as a channel with events of their own:
-- UNIT_SPELLCAST_EMPOWER_START, _UPDATE and _STOP(unit, castGUID, spellID,
-- complete, interruptedBy, castBarID). For other units in a fight all of it but
-- castBarID, isEmpowered and the stage count is secret (UnitDocumentation.lua).
local stub = require("stub")
local RW = require("retailworld")

local FIRE_BREATH = 357208
local OVERRIDDEN = { "UnitChannelInfo", "UnitEmpoweredChannelDuration", "UnitEmpoweredStagePercentages" }

local function errors() return tostring(stub.errors[1]) end

-- The client's answers for an empowered channel, from stub.units[unit].channel:
-- empowered, duration (to full charge), held (with the hold at full charge),
-- parts (each stage's share, the hold last), barID.
local function empowerApi()
    local saved = {}
    for _, name in ipairs(OVERRIDDEN) do saved[name] = rawget(_G, name) end
    local function channel(u) return stub.units[u] and stub.units[u].channel end
    _G.UnitChannelInfo = function(u)
        local c = channel(u)
        if not c then return end
        return c.name, c.name, c.texture, c.from or 0, c.to or 0, false, c.notInterruptible, c.spellID or 1,
            c.empowered == true, c.parts and #c.parts - 1 or 0, c.barID
    end
    _G.UnitEmpoweredChannelDuration = function(u, hold)
        local c = channel(u)
        if not (c and c.empowered) then return end
        return hold and c.held or c.duration
    end
    _G.UnitEmpoweredStagePercentages = function(u, hold)
        local c = channel(u)
        if not (c and c.empowered and hold) then return end
        return c.parts
    end
    stub.WrapSecrets()   -- the docs' secret flags on the new functions too
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for _, name in ipairs(OVERRIDDEN) do _G[name] = saved[name] end
    end
end

local function world(game)
    local _, ns = stub.Load({ game = game or "retail", module = true, login = false, before = function()
        if (game or "retail") == "retail" then
            RW.Player({ class = "EVOKER" })
            empowerApi()
        end
    end })
    ns.CastBar.cfg.fill = "plain"
    return ns
end

local function bar(ns, unit, kind)
    local h = ns.CastBar.Create(unit)
    ns.CastBar.Layout(h, ns.DEFAULTS[(kind or unit) .. "Castbar"])
    h.bar:SetSize(200, 20)   -- the fake game doesn't size a bar from its anchors
    return h
end

local function span(from, to, secret)
    local d = C_DurationUtil.CreateDuration()
    if secret then from, to = stub.Secret(from), stub.Secret(to) end
    d:SetTimeSpan(from, to)
    return d
end

-- Three stages over 3 seconds, then a second held at full charge.
local function charging(more)
    local now = GetTime()
    local secret = more and more.secret
    local c = { name = "Fire Breath", texture = 4622458, spellID = FIRE_BREATH, notInterruptible = false, empowered = true,
                from = now * 1000, to = (now + 3) * 1000, barID = 7,
                duration = span(now, now + 3, secret), held = span(now, now + 4, secret),
                parts = { 0.3, 0.2, 0.25, 0.25 } }
    for k, v in pairs(more or {}) do c[k] = v end
    return c
end

local function start(unit, more)
    stub.units[unit] = stub.units[unit] or { name = "Foe", reaction = 2 }
    local c = charging(more)
    stub.units[unit].channel, stub.units[unit].cast = c, nil
    stub.FireEvent("UNIT_SPELLCAST_EMPOWER_START", unit, "Cast-E" .. c.barID, FIRE_BREATH, c.barID)
    return c
end
local function stop(unit, complete, by, barID)
    barID = barID or 7
    stub.FireEvent("UNIT_SPELLCAST_EMPOWER_STOP", unit, "Cast-E" .. barID, FIRE_BREATH, complete, by, barID)
end

local function fadeOut()
    local d = DaylightUI.Motion.Driver()
    for _ = 1, 30 do if d then stub.RunOnUpdate(d, 1 / 60) end end
end

-- The stage lines' spots along the fill.
local function lines(h)
    local at = {}
    for _, t in ipairs(h.tickLines or {}) do
        if t:IsShown() then at[#at + 1] = (select(4, t:GetPoint(1))) end
    end
    return at
end
local function linesAt(h, want, msg)
    local at = lines(h)
    T.eq(#at, #want, (msg or "lines") .. ": how many")
    for i, x in ipairs(want) do T.near(at[i], x, 0.01, (msg or "lines") .. " " .. i) end
end

local function red(ns, h)
    return h.bar:GetStatusBarTexture().__vertex[1] == ns.CastBar.cfg.interrupted[1]
end

local UP = function() return Enum.StatusBarTimerDirection.ElapsedTime end
local DOWN = function() return Enum.StatusBarTimerDirection.RemainingTime end

T.test("empower: your bar fills to the end of the hold, with a line where each stage ends", function()
    local ns = world()
    local h = bar(ns, "player")
    ns.CastBar.cfg.latency = true
    start("player")
    T.truthy(h:IsShown(), "the bar comes out")
    T.eq(h.bar.__timer[3], UP(), "it fills, it doesn't drain")
    T.near(h.bar.__timer[1]:GetTotalDuration(), 4, 1e-6, "the hold at full charge is part of it")
    T.eq(h.text.__text, "Fire Breath")
    T.falsy(h.channel, "in the cast color, not the channel's")
    linesAt(h, { 60, 100, 150 }, "stages")
    T.falsy(h.lagZone and h.lagZone:IsShown(), "no latency zone: you let go, you don't wait for the end")
    T.eq(#stub.errors, 0, errors())
end)

T.test("empower: a bar filling from the right has its stage lines from the right", function()
    local ns = world()
    local h = bar(ns, "player")
    h.bar:SetReverseFill(true)
    start("player")
    linesAt(h, { 140, 100, 50 }, "stages")
end)

T.test("empower: let go after a stage, the bar leaves as a finished cast", function()
    local ns = world()
    local h = bar(ns, "player")
    start("player")
    stub.Advance(1.5)
    stub.units.player.channel = nil
    stop("player", true)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-E7", FIRE_BREATH)
    T.falsy(h.holding, "no hold")
    T.truthy(h.text.__text ~= (INTERRUPTED or "Interrupted"))
    T.falsy(red(ns, h))
    stub.RunTimers()
    fadeOut()
    T.falsy(h:IsShown(), "gone")
    T.eq(#stub.errors, 0, errors())
end)

T.test("empower: let go before the first stage, or moved, it says interrupted, whichever event comes first", function()
    for _, order in ipairs({ "stop only", "interrupted first", "interrupted last" }) do
        local ns = world()
        local h = bar(ns, "player")
        start("player")
        stub.units.player.channel = nil
        if order == "interrupted first" then stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-E7", FIRE_BREATH) end
        stop("player", false)
        if order == "interrupted last" then stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-E7", FIRE_BREATH) end
        T.truthy(h.holding, order .. ": held a moment")
        T.eq(h.text.__text, INTERRUPTED or "Interrupted", order)
        T.truthy(red(ns, h), order .. ": red")
        stub.RunTimers()
        fadeOut()
        T.falsy(h:IsShown(), order .. ": then gone")
        T.eq(#stub.errors, 0, errors())
    end
end)

T.test("empower: with the interrupted hold off, a cut cast just leaves", function()
    local ns = world()
    local h = bar(ns, "player")
    ns.CastBar.cfg.flash = false
    start("player")
    T.truthy(h:IsShown())
    stub.units.player.channel = nil
    stop("player", false)
    T.falsy(h.holding)
    fadeOut()
    T.falsy(h:IsShown())
end)

T.test("empower: another spell's key pressed while charging leaves the bar alone", function()
    local ns = world()
    local h = bar(ns, "player")
    start("player")
    for _ = 1, 3 do stub.FireEvent("UNIT_SPELLCAST_FAILED", "player", "Cast-X", 361469) end
    stub.RunTimers()
    fadeOut()
    T.truthy(h:IsShown(), "still charging")
    T.falsy(h.holding)
    T.near(h.bar.__timer[1]:GetTotalDuration(), 4, 1e-6)
    linesAt(h, { 60, 100, 150 })
end)

T.test("empower: the stop never comes, the bar still goes once the client has no cast", function()
    local ns = world()
    local h = bar(ns, "player")
    start("player")
    T.truthy(h:IsShown())
    stub.units.player.channel = nil
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-E7", FIRE_BREATH)
    stub.RunTimers()
    fadeOut()
    T.falsy(h:IsShown())
end)

T.test("empower: a pushback moves the end and the stage lines", function()
    local ns = world()
    local h = bar(ns, "player")
    local c = start("player")
    local now = GetTime()
    c.held, c.parts = span(now, now + 5), { 0.4, 0.2, 0.2, 0.2 }
    stub.FireEvent("UNIT_SPELLCAST_EMPOWER_UPDATE", "player", "Cast-E7", FIRE_BREATH, 7)
    T.near(h.bar.__timer[1]:GetTotalDuration(), 5, 1e-6)
    T.eq(h.bar.__timer[3], UP(), "still filling")
    linesAt(h, { 80, 120, 160 })
end)

T.test("empower: in a boss fight, every value secret, an interrupt shows once with who did it", function()
    local ns = world()
    local h = bar(ns, "target")
    local kicks, last = 0, nil
    local kicked = ns.CastBar.Kicked
    ns.CastBar.Kicked = function(b, by) kicks, last = kicks + 1, by; return kicked(b, by) end
    stub.EnterCombat()
    stub.SetRestriction("Encounter", true)
    start("target", { secret = true })
    T.truthy(issecretvalue((UnitChannelInfo("target"))), "the name is secret")
    T.truthy(h:IsShown())
    T.eq(h.bar.__timer[3], UP())
    T.truthy(issecretvalue(h.bar.__timer[1]:GetTotalDuration()), "timed by the client alone")
    T.eq(stub.Text(h.text), "Fire Breath")
    linesAt(h, { 60, 100, 150 })
    stub.RunOnUpdate(h, 0.1)
    T.eq(stub.Text(h.time), "4.0")
    stub.units.target.channel = nil
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-E7", FIRE_BREATH, "Player-1-1", 7)
    stop("target", false, "Player-1-1")
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "target", "Cast-E7", FIRE_BREATH, "Player-1-1", 7)
    T.truthy(h.holding, "held red")
    T.eq(kicks, 1, "one kick for one interrupt")
    T.truthy(issecretvalue(last), "the interrupter goes on whole")
    T.eq(#stub.errors, 0, errors())
    -- The next one is let go: whether it finished is secret, but no one cut it.
    start("target", { secret = true, barID = 8 })
    T.falsy(h.holding, "a new cast takes the bar over")
    T.truthy(h:IsShown())
    stub.units.target.channel = nil
    stop("target", true, nil, 8)
    T.falsy(h.holding, "no interrupter, not called interrupted")
    T.eq(kicks, 1)
    fadeOut()
    T.falsy(h:IsShown())
    T.eq(#stub.errors, 0, errors())
    stub.SetRestriction("Encounter", false)
    stub.LeaveCombat()
end)

T.test("empower: stages kept secret leave the bar without lines", function()
    local ns = world()
    local h = bar(ns, "focus")
    start("focus", { parts = { stub.Secret(0.3), stub.Secret(0.2), stub.Secret(0.5) } })
    T.truthy(h:IsShown())
    T.near(h.bar.__timer[1]:GetTotalDuration(), 4, 1e-6)
    linesAt(h, {})
    T.eq(#stub.errors, 0, errors())
end)

T.test("empower: one already charging shows when you target the caster, reload, or a member takes the frame", function()
    local ns = world()
    local CB = ns.CastBar
    stub.units.target = { name = "Drake", reaction = 2, channel = charging() }
    stub.units.player.channel = charging()
    stub.units.party2 = { name = "Lift", isPlayer = true, class = "EVOKER", channel = charging() }
    local t = bar(ns, "target")
    CB.Refresh(t)
    local p = bar(ns, "player")   -- laid out with a cast under way, as after a /reload
    local m = CB.Create(nil, nil, nil, { kind = "party", parent = UIParent })
    CB.Layout(m, ns.DEFAULTS.partyCastbar)
    CB.SetUnit(m, "party2")
    for name, h in pairs({ target = t, player = p, party = m }) do
        T.truthy(h:IsShown(), name)
        T.eq(h.bar.__timer[3], UP(), name .. ": filling, not draining")
        T.near(h.bar.__timer[1]:GetTotalDuration(), 4, 1e-6, name)
    end
    -- The member's own events reach the bar after the swap.
    stub.units.party2.channel = nil
    stop("party2", true)
    fadeOut()
    T.falsy(m:IsShown(), "the member's stop is heard")
    -- A new target that casts nothing.
    stub.units.target = { name = "Dummy", reaction = 2 }
    CB.Refresh(t)
    fadeOut()
    T.falsy(t:IsShown())
end)

T.test("empower: a cast or channel right after takes the bar, and a late stop leaves it alone", function()
    local ns = world()
    local h = bar(ns, "player")
    start("player")
    T.eq(#lines(h), 3)
    local now = GetTime()
    stub.units.player.channel = nil
    stub.units.player.cast = { name = "Living Flame", spellID = 361469, notInterruptible = false, duration = span(now, now + 2) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-F", 361469)
    stop("player", false)   -- the empowered cast's own stop, after the next start
    T.falsy(h.holding, "the new cast isn't painted red")
    T.eq(h.text.__text, "Living Flame")
    T.near(stub.Plain(h.bar.__timer[1]:GetTotalDuration()), 2, 1e-6)
    linesAt(h, {}, "its stages are gone")
    -- That cast can be interrupted as before.
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-F", 361469)
    T.truthy(h.holding)
    -- A channel after an empowered cast drains again.
    start("player", { barID = 9 })
    T.falsy(h.holding)
    stub.units.player.channel = { name = "Disintegrate", spellID = 356995, notInterruptible = false, barID = 10, duration = span(now, now + 3) }
    stop("player", true, nil, 9)
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-D", 356995, 10)
    T.eq(h.text.__text, "Disintegrate")
    T.eq(h.bar.__timer[3], DOWN())
end)

T.test("empower: two in a row, the first one's late stop doesn't touch the second", function()
    local ns = world()
    local h = bar(ns, "player")
    start("player", { barID = 7 })
    start("player", { barID = 8 })
    stop("player", false, nil, 7)
    T.falsy(h.holding)
    fadeOut()
    T.truthy(h:IsShown(), "the second keeps charging")
    stub.units.player.channel = nil
    stop("player", false, nil, 8)
    T.truthy(h.holding, "its own stop counts")
end)

T.test("empower: at the stop the client can still name the cast; the bar goes anyway", function()
    local ns = world()
    local h = bar(ns, "target")
    start("target")
    T.truthy(h:IsShown())
    stop("target", true)   -- UnitChannelInfo still answers
    fadeOut()
    T.falsy(h:IsShown())
    start("target", { barID = 8 })
    T.truthy(h:IsShown(), "the next one shows")
end)

T.test("empower: letting go isn't shown as an instant of the same spell", function()
    local ns = world()
    local CB = ns.CastBar
    local h = bar(ns, "player")
    local cooldown, length = C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration
    C_Spell.GetSpellCooldown = function() return { isActive = true } end
    C_Spell.GetSpellCooldownDuration = function() return span(GetTime(), GetTime() + 1.5) end
    CB.cfg.instant = true
    start("player")
    T.truthy(h:IsShown())
    stub.units.player.channel = nil
    stop("player", true)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Release", FIRE_BREATH)
    local released = h.instant
    -- Later the same spell really is an instant (Tip the Scales).
    stub.Advance(5)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Tip", FIRE_BREATH)
    local tipped = h.instant
    C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration = cooldown, length
    T.isnil(released, "the bar goes with the cast")
    T.truthy(tipped, "a real instant still shows")
end)

T.test("empower: a boss frame shows one too", function()
    local _, ns = stub.Load({ game = "retail", module = true, before = function()
        RW.Player({ class = "MAGE" })
        empowerApi()
    end })
    stub.RunTimers()
    stub.units.boss1 = { name = "Boss 1", reaction = 2, enemy = true, boss = true, health = 60, maxHealth = 100 }
    stub.UnitWatch()
    stub.FireEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    stub.RunTimers()
    start("boss1")
    local h = ns.Boss.buttons[1].casts.inside
    T.truthy(h:IsShown())
    T.eq(h.bar.__timer[3], UP())
    T.near(h.bar.__timer[1]:GetTotalDuration(), 4, 1e-6)
    T.eq(#stub.errors, 0, errors())
end)

T.test("empower: retail's bars listen for it, Forever's register nothing new", function()
    for _, game in ipairs({ "retail", "forever" }) do
        local ns = world(game)
        local h = ns.CastBar.Create("target")
        for _, e in ipairs({ "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP" }) do
            T.eq(h:IsEventRegistered(e), game == "retail", game .. " " .. e)
        end
    end
end)
