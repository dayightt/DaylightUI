local stub = require("stub")
local CW = require("cdmworld")
local RW = require("retailworld")
local ABW = require("abworld")
local Fake = require("fake_padbars")

-- Work the Cooldown Manager and the controller bars repeated for things an event
-- wasn't about. Each test counts what its fix removes, then checks the worst case
-- still shows: another rank, an override, hidden ids, several events in one frame.

local SHOUT, REND, BLOCK, RAGE, CLAP, WALL = 6673, 772, 2565, 2687, 6343, 871
local BLADE, HOJ = 184575, 853
local ESSENTIAL, UTILITY, BUFFS = 0, 1, 2
local OTHER_REND = 990772   -- a rank no row links

local function pass(AB) AB.CdmData.Changed(); AB.CdmRows.Refresh(); stub.RunTimers() end

-- Every row's spells by name, ranks too, as the client answers.
local function names()
    local by = { [OTHER_REND] = "Rend" }
    for _, r in ipairs(CW.Catalogue()) do
        by[r.spell] = by[r.spell] or r.name
        for _, id in ipairs(r.links) do by[id] = by[id] or r.name end
    end
    C_Spell.GetSpellName = function(id) return by[id] end
end

-- A warrior: Rend on the game's icon, Thunder Clap on Daylight UI's own (or its bar).
local function cdm(shape)
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true },
                        target = { name = "Boar", reaction = 2 } })
        CW.Install({ with = SHOUT, known = { SHOUT, REND, BLOCK, RAGE, CLAP, WALL }, showAll = true })
    end })
    stub.RunTimers()
    names()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local set = AB.CdmData.Current()
    AB.CdmData.AddPiece(set, CW.ID(REND, ESSENTIAL), "icon", 0, 0)
    AB.CdmData.AddPiece(set, CW.ID(CLAP, ESSENTIAL), shape or "icon", 60, 0)
    pass(AB)
    return DUI, AB
end

-- Counts calls of t[key] by its first argument. Returns the count and the undo.
local function count(t, key)
    local by, real = {}, t[key]
    t[key] = function(id, ...)
        local plain = type(id) ~= "table" and id or "table"
        by[plain] = (by[plain] or 0) + 1
        by.all = (by.all or 0) + 1
        return real(id, ...)
    end
    return function(id) return by[id or "all"] or 0 end, function() t[key] = real end, function() wipe(by) end
end

local function event(...) stub.FireEvent("SPELL_UPDATE_COOLDOWN", ...); stub.RunTimers() end
local function quiet() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end

T.test("cdm speed: a cooldown event refreshes only the spell it names", function()
    local _, AB = cdm()
    local Fx = AB.CdmEffects
    local rend, clap = CW.Item(CW.ID(REND, ESSENTIAL)), AB.CdmOwn.Frame(CW.ID(CLAP, ESSENTIAL))
    T.truthy(rend and clap, "one on the game's icon, one on its own")
    local reads, undo, reset = count(C_Spell, "IsSpellUsable")
    CW.Cooldown(REND, 10); stub.RunTimers()
    T.eq(reads(REND), 1, "Rend read")
    T.eq(reads(CLAP), 0, "Thunder Clap left alone")
    T.eq(Fx.State(rend).onCooldown, true)
    -- Both in one frame.
    reset()
    CW.Cooldown(REND, nil); CW.Cooldown(CLAP, 6); stub.RunTimers()
    T.eq(reads(REND), 1); T.eq(reads(CLAP), 1)
    T.eq(Fx.State(rend).onCooldown, false, "Rend is back")
    T.eq(Fx.State(clap).onCooldown, true, "Thunder Clap started")
    undo(); quiet()
end)

T.test("cdm speed: an event that can't be tied to one spell refreshes everything", function()
    local _, AB = cdm()
    local reads, undo, reset = count(C_Spell, "IsSpellUsable")
    local function all(what, ...)
        reset(); event(...)
        T.truthy(reads(REND) >= 1 and reads(CLAP) >= 1, what)
    end
    all("no spell named")
    all("a hidden spell", stub.Secret(REND))
    all("a hidden base spell", REND, stub.Secret(REND))
    all("a shared category", REND, nil, 1153)
    all("a hidden category", REND, nil, stub.Secret(0))
    all("another recovery category", REND, nil, nil, 9999)
    all("an item", REND, nil, nil, nil, 5512)
    all("a spell with no name yet", 987654321)
    undo(); quiet()
end)

T.test("cdm speed: an event naming another rank still moves the piece", function()
    local _, AB = cdm()
    local rend = CW.Item(CW.ID(REND, ESSENTIAL))
    local reads, undo = count(C_Spell, "IsSpellUsable")
    stub.spellCooldowns = stub.spellCooldowns or {}
    stub.spellCooldowns[REND] = true
    event(OTHER_REND)
    T.eq(AB.CdmEffects.State(rend).onCooldown, true, "known by its name")
    T.eq(reads(CLAP), 0)
    undo(); quiet()
end)

T.test("cdm speed: a piece whose cooldown is shared by a category follows any event", function()
    local _, AB = cdm()
    local D, id = AB.CdmData, CW.ID(CLAP, ESSENTIAL)
    local clap = AB.CdmOwn.Frame(id)
    local real = D.Info
    D.Info = function(i)
        local info = real(i)
        if i ~= id or not info then return info end
        local out = {}
        for k, v in pairs(info) do out[k] = v end
        out.spellCategoryID = 1153
        return out
    end
    stub.spellCooldowns = stub.spellCooldowns or {}
    stub.spellCooldowns[CLAP] = true
    event(REND)
    T.eq(AB.CdmEffects.State(clap).onCooldown, true, "the other potion started it")
    D.Info = real
    quiet()
end)

T.test("cdm speed: a global cooldown still sweeps every icon, and one cut short is redone", function()
    local had = _G.Constants
    local _, AB = cdm()
    _G.Constants = CW.G.Constants
    local clap = AB.CdmOwn.Frame(CW.ID(CLAP, ESSENTIAL))
    local updates, undo, reset = count(AB.CdmOwn, "Update")
    local reads, undoReads = count(C_Spell, "IsSpellUsable")
    CW.Cooldown(REND, 1.5, true); stub.RunTimers()
    T.eq(updates("table"), 1, "Thunder Clap's own icon draws the global cooldown")
    T.eq(AB.CdmEffects.State(clap).onCooldown, false, "which isn't a cooldown")
    -- Nothing but Rend named: the icon isn't touched.
    reset(); event(REND)
    T.eq(updates(), 0)
    -- The cast is cut short: the global cooldown ends on every icon at once.
    reset()
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player", "Cast-1", REND)
    stub.RunTimers()
    T.eq(updates("table"), 1, "redone")
    reset(); event(REND)
    T.eq(updates("table"), 1, "and so is the event that follows it")
    T.truthy(reads() > 0)
    undo(); undoReads()
    _G.Constants = had
    quiet()
end)

T.test("cdm speed: a charge event refreshes only spells with charges, and one coming back shows", function()
    local _, AB = cdm()
    local Fx, clap = AB.CdmEffects, AB.CdmOwn.Frame(CW.ID(CLAP, ESSENTIAL))
    local cur, hidden = 0, false
    local realCharges = C_Spell.GetSpellCharges
    C_Spell.GetSpellCharges = function(sid)
        if sid ~= CLAP then return nil end
        return { currentCharges = hidden and stub.Secret(cur) or cur, maxCharges = 2, isActive = cur < 2 }
    end
    local reads, undo = count(C_Spell, "IsSpellUsable")
    stub.FireEvent("SPELL_UPDATE_CHARGES"); stub.RunTimers()
    T.eq(reads(REND), 0, "Rend has none")
    T.eq(Fx.State(clap).onCooldown, true, "none left")
    cur = 1
    stub.FireEvent("SPELL_UPDATE_CHARGES"); stub.RunTimers()
    T.eq(Fx.State(clap).onCooldown, false, "one is back")
    hidden, cur = true, 2
    stub.FireEvent("SPELL_UPDATE_CHARGES"); stub.RunTimers()
    T.eq(Fx.State(clap).onCooldown, false, "full, with the count hidden")
    undo()
    C_Spell.GetSpellCharges = realCharges
    quiet()
end)

T.test("cdm speed: an item whose cooldown frame just ended is read at the next event, whatever it names", function()
    local _, AB = cdm()
    local clap = AB.CdmOwn.Frame(CW.ID(CLAP, ESSENTIAL))
    CW.Cooldown(CLAP, 6); stub.RunTimers()
    stub.Advance(6)
    CW.cooldowns[CLAP], stub.spellCooldowns[CLAP] = nil, nil
    local done = clap.Cooldown:GetScript("OnCooldownDone")
    if done then done(clap.Cooldown) end
    T.eq(AB.CdmEffects.State(clap).onCooldown, false)
    local reads, undo = count(C_Spell, "IsSpellUsable")
    event(REND)
    T.eq(reads(CLAP), 1)
    undo(); quiet()
end)

T.test("cdm speed: one refresh reads a spell's cooldown once, and the next reads it again", function()
    local _, AB = cdm("bar")
    local id = CW.ID(CLAP, ESSENTIAL)
    local bar = AB.CdmBars.CooldownFrame(id) or AB.CdmBars.AuraFrame(id)
    T.truthy(bar, "drawn as a bar")
    local reads, undo, reset = count(C_Spell, "GetSpellCooldown")
    event()
    T.eq(reads(CLAP), 1, "its state and its bar, one read")
    reset()
    stub.spellCooldowns = stub.spellCooldowns or {}
    stub.spellCooldowns[CLAP] = true
    event()
    T.eq(reads(CLAP), 1)
    T.eq(AB.CdmEffects.State(bar).onCooldown, true, "nothing older was used")
    -- An error halfway: nothing is left over.
    local Own = AB.CdmOwn
    local real = Own.UpdateAll
    Own.UpdateAll = function() error("halfway") end
    event()
    Own.UpdateAll = real
    T.truthy(#stub.errors > 0, "the error is reported")
    wipe(stub.errors)
    reset()
    AB.CdmEffects.CooldownOf(CLAP); AB.CdmEffects.CooldownOf(CLAP)
    T.eq(reads(CLAP), 2, "outside a refresh the game is always asked")
    undo(); quiet()
end)

T.test("cdm speed: a spell's base cooldown is asked once until the spells change, a hidden one every time", function()
    local _, AB = cdm()
    local Own, had = AB.CdmOwn, _G.GetSpellBaseCooldown
    local asked, ms = 0, 9000
    _G.GetSpellBaseCooldown = function() asked = asked + 1; return ms end
    T.truthy(Own.HasCooldown(424242)); T.truthy(Own.HasCooldown(424242))
    T.eq(asked, 1)
    ms = 0
    stub.FireEvent("SPELLS_CHANGED")
    asked = 0
    T.falsy(Own.HasCooldown(424242), "a talent took it away")
    stub.FireEvent("PLAYER_TALENT_UPDATE")
    ms, asked = stub.Secret(9000), 0
    Own.HasCooldown(424242); Own.HasCooldown(424242)
    T.eq(asked, 2, "a hidden answer isn't kept")
    ms = 9000
    T.truthy(Own.HasCooldown(424242), "nor in the way of a plain one")
    _G.GetSpellBaseCooldown = had
    stub.RunTimers(); quiet()
end)

T.test("cdm speed: whether a row shows its aura is worked out once per row's data", function()
    local _, AB = cdm()
    local D, A, C = AB.CdmData, AB.CdmAuras, AB.CdmCustom
    local info = { spellID = REND, flags = 0, hasAura = false, linkedSpellIDs = { 424242 } }
    local realInfo = D.Info
    D.Info = function() return info end
    local facts, undo, reset = count(C, "Fact")
    T.falsy(A.Follows(77)); T.falsy(A.Follows(77))
    T.eq(facts(424242), 1)
    info = { spellID = REND, flags = 0, hasAura = true, linkedSpellIDs = {} }
    T.truthy(A.Follows(77), "new data, new answer")
    info = { spellID = REND, flags = 0, hasAura = false, linkedSpellIDs = { 424242, stub.Secret(1) } }
    reset()
    A.Follows(77); A.Follows(77)
    T.eq(facts(424242), 2, "partly hidden: never kept")
    undo()
    D.Info = realInfo
    quiet()
end)

T.test("cdm speed: a key is shortened once, and again when the key names change", function()
    local _, AB = cdm()
    local Skin, had = AB.Skin, _G.KEY_BUTTON4
    Skin.localRules = nil
    local gsub, n = string.gsub, 0
    string.gsub = function(...) n = n + 1; return gsub(...) end
    local first = Skin.Shorten("SHIFT-Mouse Button 4")
    local once = n
    local again = Skin.Shorten("SHIFT-Mouse Button 4")
    local twice = n
    string.gsub = gsub
    T.eq(first, "SM4"); T.eq(again, "SM4")
    T.truthy(once > 0); T.eq(twice, once, "the second is looked up")
    _G.KEY_BUTTON4, Skin.localRules = "Maus vier", nil
    T.eq(Skin.Shorten("Maus vier"), "M4")
    _G.KEY_BUTTON4, Skin.localRules = had, nil
    quiet()
end)

T.test("cdm speed: a key label is written only when its key or its look changed", function()
    local _, AB = cdm()
    local CD, id = AB.Cooldowns, CW.ID(REND, ESSENTIAL)
    local item, key = CW.Item(id), "Q"
    local realKey = AB.Keys.CastKey
    AB.Keys.CastKey = function() return key end
    local block = { iconText = { keyShown = true } }
    local styles, undo = count(CD, "StyleKey")
    CD.PaintKey(item, block, "Rend", id); CD.PaintKey(item, block, "Rend", id)
    T.eq(styles(), 1)
    local text = CD.KeyLabel(item).text
    T.eq(text:GetText(), "Q")
    key = "E"
    CD.PaintKey(item, block, "Rend", id)
    T.eq(text:GetText(), "E", "a new key")
    block.iconText.keySize = 21
    CD.PaintKey(item, block, "Rend", id)
    T.eq(styles(), 3, "a new size")
    block.iconText.keySpot = "bl"
    CD.PaintKey(item, block, "Rend", id)
    T.eq(styles(), 4, "a new spot")
    undo()
    AB.Keys.CastKey = realKey
    quiet()
end)

T.test("cdm speed: an unchanged buff bar builds no layout key; a new color lays it out", function()
    local _, AB = cdm()
    local D, CD, id = AB.CdmData, AB.Cooldowns, CW.ID(SHOUT, BUFFS)
    local set = D.Current()
    D.AddPiece(set, id, "bar", 0, 90)
    pass(AB)
    local h = AB.CdmBars.AuraFrame(id)
    T.truthy(h and h.fitBar, "Daylight UI draws it")
    local function fit() h.fitBar(h, h.w, h.h, AB.CdmRows.BlockOf(h), set.pieces[id]) end
    fit()
    local keys, undo = count(CD, "BackOf")
    fit(); fit()
    T.eq(keys(), 0)
    undo()
    local before = h.fitAs
    T.truthy(D.SetSpellValue(set, id, "barMode", "solid"))
    T.truthy(D.SetSpellValue(set, id, "barColor", { 1, 0, 0 }))
    AB.CdmRows.Refresh(); stub.RunTimers()
    T.truthy(h.fitAs ~= before, "laid out for the new color")
    before = h.fitAs
    h.fitBar(h, h.w + 20, h.h, AB.CdmRows.BlockOf(h), set.pieces[id])
    T.truthy(h.fitAs ~= before, "and for a new width")
    quiet()
end)

T.test("cdm speed: a burst of SPELLS_CHANGED reads the buffs' spells once, before the fight if one starts", function()
    local _, AB = cdm()
    local A = AB.CdmAuras
    local calls, real = 0, A.Rebuild
    A.Rebuild = function() calls = calls + 1; return real() end
    for _ = 1, 3 do stub.FireEvent("SPELLS_CHANGED") end
    stub.RunTimers()
    T.eq(calls, 1)
    calls = 0
    stub.FireEvent("SPELLS_CHANGED")
    stub.EnterCombat()
    T.eq(calls, 1, "not left until the filters are locked")
    stub.LeaveCombat(); stub.RunTimers()
    A.Rebuild = real
    quiet()
end)

T.test("cdm speed: a spell's rows are found by one walk until the rows change", function()
    local _, AB = cdm()
    local A, D, id = AB.CdmAuras, AB.CdmData, CW.ID(REND, ESSENTIAL)
    local asked, undo, reset = count(C_Spell, "GetSpellName")
    local ids = A.SpellIDs(id)
    local walk = asked()
    T.truthy(walk > 5, "every row looked at")
    reset()
    local again = A.SpellIDs(id)
    T.truthy(asked() <= 2, "then only its own name")
    T.deq(again, ids, "the same spells")
    reset()
    D.ForgetInfo()
    T.deq(A.SpellIDs(id), ids)
    T.truthy(asked() > 5, "the rows changed: walked again")
    undo(); quiet()
end)

-- Retail: the event names the spell that took the button's place, with its base.
T.test("cdm speed: on retail an override's cooldown moves its base spell's piece alone", function()
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ game = "retail", actionbars = true, before = function()
        RW.Player({ class = "PALADIN", spec = 3 })
        stub.SetUnits({ player = stub.units.player, target = { name = "Boar", reaction = 2 } })
        CW.Install({ with = BLADE, known = { BLADE, HOJ }, showAll = true })
    end })
    stub.RunTimers()
    names()
    local realName = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) return id == 990001 and "Another Blade" or realName(id) end
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local D = AB.CdmData
    local set = D.Ensure(D.CurrentIndex())
    local blade, hoj = CW.ID(BLADE, ESSENTIAL), CW.ID(HOJ, UTILITY)
    D.AddPiece(set, blade, "icon", 0, 0)
    if hoj then D.AddPiece(set, hoj, "icon", 60, 0) end
    pass(AB)
    local reads, undo, reset = count(C_Spell, "IsSpellUsable")
    event(990001, BLADE)
    T.eq(reads(BLADE), 1, "by the base spell")
    T.eq(reads(HOJ), 0)
    reset(); event(stub.Secret(990001), stub.Secret(BLADE))
    T.truthy(reads(BLADE) >= 1, "hidden: everything")
    undo(); quiet()
end)

-- The controller's bars.
T.test("cdm speed: other units' targets and portraits don't redraw the controller bars", function()
    local main
    stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ ab = {}, slots = {} })
        DaylightUIDB.general = { padFeatures = true, motion = false }
        main = Fake.Install()
        Fake.GamePad()
        _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    end })
    stub.RunTimers()
    local P = stub.actionbars.PadBars
    T.truthy(P.On(), "the controller bars are up")
    local syncs, undo, reset = count(P, "Sync")
    local function after(name, unit)
        reset(); stub.FireEvent(name, unit); stub.RunTimers()
        return syncs()
    end
    T.eq(after("UNIT_TARGET", "nameplate3"), 0, "no portrait shown")
    T.eq(after("UNIT_PORTRAIT_UPDATE", "raid5"), 0)
    -- A party member's portrait on the targeting bar.
    stub.units.party1 = { name = "Ann", friend = true, guid = "Player-1" }
    stub.units.raid1 = stub.units.party1
    stub.units.raid5 = { name = "Bo", friend = true, guid = "Player-5" }
    local function face(unit)
        Fake.Override(main, "hostileTargetingBar", true, function(bar)
            Fake.Hostile(bar)
            bar.actionButtons[7]:SetAttribute("unit", unit)
        end)
        P.Sync()
    end
    face("party1")
    T.eq(after("UNIT_PORTRAIT_UPDATE", "raid5"), 0, "someone else's")
    T.eq(after("UNIT_TARGET", "raid5"), 0)
    T.truthy(after("UNIT_PORTRAIT_UPDATE", "party1") >= 1, "hers")
    T.truthy(after("UNIT_PORTRAIT_UPDATE", "raid1") >= 1, "hers by another name")
    T.truthy(after("UNIT_PORTRAIT_UPDATE", nil) >= 1, "nobody named")
    T.truthy(after("GROUP_ROSTER_UPDATE") >= 1, "the group moved")
    face("targettarget")
    T.truthy(after("UNIT_TARGET", "raid5") >= 1, "a target's target can be anyone's doing")
    undo()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.C_GamePad = nil
    quiet()
end)
