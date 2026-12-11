local stub = require("stub")

-- Druid form bars (FormModel.lua, DruidBars.lua): the rage and energy each form
-- will start with (Forever's Furor), and mana while in a form.

local function druid(opts)
    opts = opts or {}
    return stub.Load({ module = true, before = function()
        stub.units.player = { name = "Leafy", isPlayer = true, class = "DRUID",
            powerType = opts.powerType or 0, powerToken = opts.powerToken or "MANA",
            mana = 800, maxMana = 1000, power = opts.power or 0, maxPower = 100 }
        stub.knownSpells[5487] = opts.bear ~= false or nil
        stub.knownSpells[768] = opts.cat ~= false or nil
        if opts.before then opts.before() end
    end })
end

-- The bars start off; most tests here are about a druid who turned them on.
local druidOff = druid
druid = function(opts)
    local DUI, ns = druidOff(opts)
    if not (opts and opts.off) then
        DUI:Set("UnitFrames", "druid.enabled", true)
        stub.RunTimers()
    end
    return DUI, ns
end

T.test("druid bars: off until the druid turns them on, mana in forms stays on", function()
    local DUI = druidOff()
    stub.RunTimers()
    T.eq(DUI:Get("UnitFrames", "druid.enabled"), false, "form bars off by default")
    T.eq(DUI:Get("UnitFrames", "player.druidMana"), true, "the player frame's mana in forms stays on")
end)

-- Furor, from the client's tooltip (foreverdb.net/spell/17056): at rank r a 20r%
-- chance of 10 Rage on entering Bear Form; entering Cat Form restores 20r% of
-- the Energy held on leaving it, plus 2r Energy a second outside Bear and Cat
-- Form, up to 20r.
T.test("furor model: cat form's energy from the energy left with, time out of form and the cap", function()
    local _, ns = druid()
    local M = ns.FormModel
    local s = M.NewEnergyState()
    M.Transition(s, nil, "cat", 100, 0)
    M.Transition(s, "cat", "caster", 100, 50)
    T.eq(M.PredictEnergy(s, 3, 104, 100).value, 54, "rank 3: 60% of 50 + 6 a second for 4 s")
    T.eq(M.PredictEnergy(s, 3, 120, 100).value, 60, "capped at 20 a rank")
    T.eq(M.PredictEnergy(s, 0, 120, 100).value, 0, "no Furor: Cat Form starts empty")
    T.eq(M.PredictEnergy(s, 5, 100, 100).value, 50, "rank 5 keeps all of it, at once")
    M.Transition(s, "caster", "bear", 102, 0)
    T.eq(M.PredictEnergy(s, 3, 110, 100).value, 42, "Bear Form stops the clock (2 s counted) and keeps the base")
    M.Transition(s, "bear", "caster", 110, 0)
    T.eq(M.PredictEnergy(s, 3, 111, 100).value, 48, "back out of Bear Form the clock runs on")
    T.eq(M.PredictEnergy(s, 1, 111, 100).value, 16, "rank 1: 20% of 50 + 2 a second for 3 s")
end)

T.test("furor model: bear form's rage is sure only at rank 5", function()
    local _, ns = druid()
    local M = ns.FormModel
    local r = M.PredictRage(5, 100)
    T.eq(r.guaranteed, 10); T.eq(r.possible, 10)
    r = M.PredictRage(2, 100)
    T.eq(r.guaranteed, 0, "a 40% chance is not sure"); T.eq(r.possible, 10, "but may come")
    r = M.PredictRage(0, 100)
    T.eq(r.guaranteed, 0); T.eq(r.possible, 0)
end)

T.test("furor model: a secret base (left Cat Form in a fight) never takes maths", function()
    local _, ns = druid()
    local M = ns.FormModel
    local s = M.NewEnergyState()
    M.Transition(s, "cat", "caster", 100, stub.Secret(50))
    local p = M.PredictEnergy(s, 3, 102, 100)
    T.isnil(p.value, "unknown while the base is secret")
    T.eq(p.gain, 12); T.eq(p.cap, 60); T.eq(p.fraction, 0.6)
    T.eq(M.LeastBase(p, 12), 0, "12 needs no stored energy")
    T.eq(M.LeastBase(p, 42), 50, "42 needs 50 stored")
    T.isnil(M.LeastBase(p, 61), "past the cap")
    T.eq(M.PredictEnergy(s, 3, 130, 100).value, 60, "once time alone reaches the cap it is known again")
end)

T.test("furor model: kept across a reload; time away counts only while the clock ran", function()
    local _, ns = druid()
    local M = ns.FormModel
    local s = M.NewEnergyState()
    M.Transition(s, "cat", "caster", 100, 40)
    local snap = M.Snapshot(s, 105)
    local back = M.Restore(snap, 500, 3)
    T.eq(M.SecondsOutside(back, 500), 8, "5 s before, 3 s away")
    T.eq(back.base, 40)
    M.Transition(s, "caster", "bear", 105, 0)
    back = M.Restore(M.Snapshot(s, 200), 500, 30)
    T.eq(M.SecondsOutside(back, 900), 5, "in Bear Form nothing is counted, away or not")
    s = M.NewEnergyState()
    M.Transition(s, "cat", "caster", 100, stub.Secret(40))
    T.eq(M.Snapshot(s, 101).base, 0, "a secret base can't be kept")
    T.eq(M.Restore(nil, 1, 1).base, 0, "nothing saved yet")
end)

-- A talent tree holding Furor at a rank (C_Traits, as the game's talent frame reads it).
local function furor(rank)
    _G.C_ClassTalents = { GetActiveConfigID = function() return 7 end }
    _G.C_Traits = {
        GetConfigInfo = function() return { treeIDs = { 1 } } end,
        GetTreeNodes = function() return { 100, 101 } end,
        GetNodeInfo = function(_, id) return { entryIDs = { id }, activeRank = id == 101 and rank or 1 } end,
        GetEntryInfo = function(_, id) return { definitionID = id } end,
        GetDefinitionInfo = function(id) return { spellID = id == 101 and 17056 or 5570 } end,
    }
end

local function shift(token)
    local ids = { MANA = 0, RAGE = 1, ENERGY = 3 }
    stub.units.player.powerType, stub.units.player.powerToken = ids[token], token
    stub.FireEvent("UPDATE_SHAPESHIFT_FORM")
    stub.FireEvent("UNIT_DISPLAYPOWER", "player")
    stub.RunTimers()
end

local function wanted(ns)
    local out = {}
    for _, i in ipairs(ns.DruidBars.Wanted()) do out[#out + 1] = ns.DruidBars.POWERS[i].token end
    return table.concat(out, ",")
end

local function row(ns, key)
    for _, r in ipairs(ns.DruidBars.Rows()) do if r.power.key == key then return r end end
end

T.test("druid bars: caster form shows Bear's rage and Cat's energy, a cat shows mana and rage, a bear mana and energy", function()
    local DUI, ns = druid({ before = function() furor(5) end })
    stub.RunTimers()
    local h = _G.DaylightUIDruidBars
    T.truthy(h and h:IsShown(), "on by default for a druid")
    T.eq(wanted(ns), "RAGE,ENERGY")
    shift("ENERGY")
    T.eq(wanted(ns), "MANA,RAGE", "a cat: mana and the rage Bear Form would give")
    shift("RAGE")
    T.eq(wanted(ns), "MANA,ENERGY", "a bear: mana and the energy Cat Form would give")
    DUI:Set("UnitFrames", "druid.showFormBar", true)
    stub.RunTimers()
    T.eq(wanted(ns), "MANA,RAGE,ENERGY", "the current form's own bar too")
    DUI:Set("UnitFrames", "druid.enabled", false)
    stub.RunTimers()
    T.falsy(h:IsShown(), "switched off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("druid bars: a form not learned yet has no bar, learning it adds one", function()
    local _, ns = druid({ cat = false })
    stub.RunTimers()
    T.eq(wanted(ns), "RAGE", "no Cat Form yet: no energy")
    stub.knownSpells[768] = true
    stub.FireEvent("SPELLS_CHANGED")
    T.eq(wanted(ns), "RAGE,ENERGY")
end)

T.test("druid bars: rage is what Bear Form will start with, never the number the client keeps", function()
    local DUI, ns = druid({ before = function() furor(5) end })
    stub.units.player.power = 73   -- the client's stale rage: never shown
    stub.RunTimers()
    local r = row(ns, "rage")
    T.eq(r.bar:GetValue(), 10, "Furor 5: a sure 10")
    T.eq(r.value:GetText(), "10")
    T.falsy(r.faint:IsShown(), "nothing left to chance")
    DUI:Set("UnitFrames", "druid.furor", 2)
    stub.RunTimers()
    T.eq(r.bar:GetValue(), 0, "rank 2: nothing sure")
    T.truthy(r.faint:IsShown(), "the 40% chance as a faint part")
    T.eq(r.faint:GetValue(), 10)
    T.eq(r.value:GetText(), "0", "the number is only the sure part")
end)

-- A player's frame rate dropped to nothing for half a second on every shift:
-- each spell or talent event walked the whole talent tree for Furor.
T.test("druid bars: a shift never walks the talent tree, a talent change reads Furor from its node", function()
    local DUI, ns = druid({ before = function() furor(5) end })
    stub.RunTimers()
    local walks, nodes = 0, 0
    local getTree, getNode = C_Traits.GetTreeNodes, C_Traits.GetNodeInfo
    C_Traits.GetTreeNodes = function(...) walks = walks + 1; return getTree(...) end
    C_Traits.GetNodeInfo = function(...) nodes = nodes + 1; return getNode(...) end
    for _, token in ipairs({ "ENERGY", "RAGE", "MANA", "ENERGY" }) do
        shift(token)
        stub.FireEvent("SPELLS_CHANGED")
        stub.FireEvent("SPELLS_CHANGED")
        stub.RunTimers()
    end
    T.eq(walks, 0, "no tree walk on a shift or a spell event")
    T.eq(nodes, 0, "no talent read at all on a shift")
    T.eq(wanted(ns), "MANA,RAGE", "the rows still follow the form")
    -- Furor dropped to rank 2: the next talent event reads only its own node.
    C_Traits.GetNodeInfo = function(_, id)
        nodes = nodes + 1
        return { entryIDs = { id }, activeRank = id == 101 and 2 or 1 }
    end
    stub.FireEvent("TRAIT_CONFIG_UPDATED", 7)
    stub.RunTimers()
    T.eq(walks, 0, "the node found before is read again, not the whole tree")
    T.eq(nodes, 1)
    T.eq(row(ns, "rage").bar:GetValue(), 0, "rank 2: nothing sure")
    T.truthy(row(ns, "rage").faint:IsShown(), "the new rank's chance shows")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    DUI:Set("UnitFrames", "druid.enabled", false)
end)

T.test("druid bars: cat form's energy comes back from what you left with and climbs while you're out of form, then stops ticking", function()
    local _, ns = druid({ powerType = 3, powerToken = "ENERGY", power = 50, before = function() furor(3) end })
    stub.RunTimers()
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY")
    shift("MANA")
    local r = row(ns, "energy")
    T.eq(r.bar:GetValue(), 30, "rank 3: 60% of 50 at once")
    T.truthy(ns.DruidBars.Ticking(), "the clock runs: it ticks")
    stub.Advance(4)
    stub.RunTickers()
    T.eq(r.bar:GetValue(), 54, "6 a second for 4 s")
    T.eq(r.value:GetText(), "54")
    T.truthy(r.faint:IsShown(), "faint up to Furor's cap while it climbs")
    T.eq(r.faint:GetValue(), 60)
    stub.Advance(30)
    stub.RunTickers()
    T.eq(r.bar:GetValue(), 60, "capped")
    T.falsy(ns.DruidBars.Ticking(), "capped: nothing runs any more")
    T.falsy(r.faint:IsShown())
end)

T.test("druid bars: shifting in a fight draws everything from secret power with no math error", function()
    local _, ns = druid({ powerType = 3, powerToken = "ENERGY", power = 50, before = function() furor(3) end })
    stub.RunTimers()
    stub.EnterCombat()
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY")
    shift("MANA")
    local r = row(ns, "energy")
    T.truthy(r.secret:IsShown(), "left Cat Form in a fight: drawn from the secret")
    T.eq(r.value:GetText(), "", "the plain number gives way to the steps")
    stub.Advance(1)
    stub.RunTickers()
    shift("RAGE")
    T.truthy(row(ns, "mana").on, "a bear in a fight: mana")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Without the mana row a caster has two rows and a cat one: each shift laid
-- every unit frame out again, raid included.
T.test("druid bars: a shift that changes the number of rows never lays every unit frame out again", function()
    local DUI, ns = druid({ before = function() furor(5) end })
    DUI:Set("UnitFrames", "druid.showMana", false)
    stub.RunTimers()
    local real, calls = ns.Refresh, 0
    ns.Refresh = function(...) calls = calls + 1; return real(...) end
    local h = ns.playerCastbar
    local before = ns.DruidBars.Room()
    shift("ENERGY")
    T.truthy(ns.DruidBars.Room() < before, "one row less")
    T.eq(calls, 0, "no full layout")
    T.eq(h.room, ns.DruidBars.Room(), "the cast bar still clears the rows")
    local lift = h.column and h.column.lift
    real(ns.module or DUI.modules and DUI.modules.UnitFrames or DaylightUI:GetModule("UnitFrames"))
    stub.RunTimers()
    T.eq(h.column and h.column.lift, lift, "right where a full layout puts it")
    shift("MANA")
    T.eq(h.room, ns.DruidBars.Room())
    T.eq(calls, 0)
    ns.Refresh = real
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Every rage or mana tick after leaving Cat Form in a fight set a hundred bars and
-- wrote a hundred texts again, all to the same thing.
T.test("druid bars: the secret energy's steps are only set when they change", function()
    local _, ns = druid({ powerType = 3, powerToken = "ENERGY", power = 50, before = function() furor(3) end })
    stub.RunTimers()
    stub.EnterCombat()
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY")
    shift("RAGE")
    local r = row(ns, "energy")
    T.truthy(r.secret:IsShown())
    local n = 0
    for _, s in ipairs(r.steps) do
        local set = s.th.SetValue
        s.th.SetValue = function(...) n = n + 1; return set(...) end
        if s.text then
            local w = s.text.SetFormattedText
            s.text.SetFormattedText = function(...) n = n + 1; return w(...) end
        end
    end
    for _ = 1, 5 do stub.FireEvent("UNIT_POWER_FREQUENT", "player", "RAGE") end
    T.eq(n, 0, "a bear's stored energy stands still")
    shift("ENERGY")
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY")
    n = 0
    shift("RAGE")
    T.truthy(n > 0, "left Cat Form again: the new energy is drawn")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("druid bars: the energy clock and the stored energy survive a reload", function()
    local DUI = druid({ powerType = 3, powerToken = "ENERGY", power = 40, before = function() furor(3) end })
    stub.RunTimers()
    stub.FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY")
    shift("MANA")
    stub.Advance(5)
    stub.FireEvent("PLAYER_LOGOUT")
    local s = DUI.DB.Character().druidForms
    T.eq(s.energy.base, 40, "the energy you left Cat Form with")
    T.eq(s.energy.seconds, 5)
    T.truthy(s.energy.accruing, "the clock was running")
    T.eq(s.furor, 3, "the rank read from the talents")
end)

T.test("druid bars: in a form the mana row shows and the thin strip steps aside; bars off brings the strip back", function()
    local DUI, ns = druid({ powerType = 1, powerToken = "RAGE" })
    stub.RunTimers()
    local f = ns.frames.player
    T.truthy(row(ns, "mana").on, "the mana row")
    T.falsy(f.altMana:IsShown(), "the strip steps aside")
    DUI:Set("UnitFrames", "druid.enabled", false)
    stub.RunTimers()
    T.truthy(f.altMana:IsShown(), "bars off: the strip again")
end)

T.test("druid bars: each layout places its rows (under, over, form icons); detached they take their own handle", function()
    local DUI, ns = druid()
    stub.RunTimers()
    local f, h = ns.frames.player, _G.DaylightUIDruidBars
    local r = row(ns, "rage")
    local p, rel, rp = r:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, f); T.eq(rp, "BOTTOMLEFT", "under: hung from the frame's bottom")
    T.truthy(ns.DruidBars.Room() > 0, "the hung cast bar gets room under them")
    T.eq(ns.playerCastbar.room, ns.DruidBars.Room())
    DUI:Set("UnitFrames", "druid.layout", "over")
    stub.RunTimers()
    p, rel, rp = h:GetPoint(1)
    T.eq(p, "BOTTOMRIGHT"); T.eq(rel, f); T.eq(rp, "TOPRIGHT", "over: the 2.4.1 spot")
    T.eq(r:GetWidth(), 94)
    T.eq(ns.DruidBars.Room(), 0, "nothing under the frame")
    DUI:Set("UnitFrames", "druid.layout", "pills")
    stub.RunTimers()
    T.truthy(r.icon:IsShown(), "form icons")
    T.eq(r:GetWidth(), 47)
    DUI:Set("UnitFrames", "druid.attach", false)
    DUI:Set("UnitFrames", "druid.width", 150)
    DUI:Set("UnitFrames", "druid.height", 10)
    stub.RunTimers()
    T.eq(r:GetWidth(), 150, "its own width")
    T.truthy(r:GetHeight() >= 10, "its own height")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Hung under the frame the rows draw under the portrait ring, like the hung
-- cast bar: over it, the mana row covered the portrait's bottom.
T.test("druid bars: hung under the frame, every row draws under the portrait", function()
    local DUI, ns = druid({ powerType = 1, powerToken = "RAGE", power = 10 })
    DUI:Set("UnitFrames", "druid.showFormBar", true)
    stub.RunTimers()
    local f = ns.frames.player
    T.truthy(f.portrait and f.portrait:IsShown(), "the player frame has its portrait")
    T.eq(_G.DaylightUIDruidBars:GetFrameStrata(), f:GetFrameStrata(), "the frame's strata")
    local function check(where)
        local ring = ns.Layers.LowOf(f.portrait)
        local seen = 0
        for _, r in ipairs(ns.DruidBars.Rows()) do
            if r.on then
                seen = seen + 1
                -- The bar, its Furor part, its texts and the secret energy pieces.
                for _, part in ipairs({ r.bar, r.faint, r.over, r.secret }) do
                    T.truthy(ns.Layers.TopOf(part) < ring, where .. ": " .. r.power.key .. " row reaches "
                        .. ns.Layers.TopOf(part) .. ", the portrait starts at " .. ring)
                end
                T.truthy(r:GetFrameLevel() >= f:GetFrameLevel(), where .. ": " .. r.power.key .. " row not under the frame")
            end
        end
        T.truthy(seen >= 2, "mana and the form rows show")
    end
    check("fresh")
    -- The frame on a much higher level than the rows' holder started at, as in game.
    f:SetFrameLevel(20)
    ns.UF.HomePortrait(f)
    DUI:Set("UnitFrames", "druid.height", 10)
    stub.RunTimers()
    check("frame raised")
    -- Moved on their own they go back to their own level.
    DUI:Set("UnitFrames", "druid.attach", false)
    stub.RunTimers()
    T.truthy(_G.DaylightUIDruidBars:GetFrameLevel() < 20, "detached: their own level")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("druid bars: nothing for other classes", function()
    local _, ns = stub.Load({ module = true, before = function()
        stub.units.player = { name = "Hunts", isPlayer = true, class = "HUNTER" }
    end })
    stub.RunTimers()
    T.falsy(_G.DaylightUIDruidBars:IsShown())
    T.eq(#ns.DruidBars.Wanted(), 0)
    T.falsy(ns.DruidBars.Ticking())
end)
