-- The Cooldown Manager on retail, against retail's own Cooldown Manager code and
-- catalogue (tests/cdmworld.lua with the fake game as retail): one layout per
-- spec, and none of WoW: Forever's spell data.
local stub = require("stub")
local CW = require("cdmworld")
local RW = require("retailworld")

local BLADE, WAKE, WINGS, HOJ, SHOCK, SHIELD = 184575, 255937, 31884, 853, 20473, 642
local ESSENTIAL, UTILITY, BUFFS = 0, 1, 2
local RET, HOLY = 3, 1

-- A paladin; the game's rows are the spec's own set, as the client hands them out.
local function world(opts)
    opts = opts or {}
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ game = "retail", actionbars = true, before = function()
        RW.Player({ class = "PALADIN", spec = opts.spec or RET })
        stub.SetUnits({ player = stub.units.player, target = { name = "Boar", reaction = 2 },
                        focus = { name = "Anduin", isPlayer = true, friend = true, reaction = 5 } })
        CW.Install({ with = (opts.spec or RET) == HOLY and SHOCK or BLADE,
                     known = opts.known or { BLADE, WAKE, WINGS, HOJ, SHOCK, SHIELD }, showAll = true })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    return DUI, AB, AB.CdmData, AB.CdmRows
end
local function pass(AB) AB.CdmData.Changed(); AB.CdmRows.Refresh(); stub.RunTimers() end
local function pieceFrame(g, id) return _G["DaylightUICdmPiece" .. g .. "_" .. id] end

T.test("retail cdm: a paladin's pieces are claimed from the game's rows, one layout per spec", function()
    local _, AB, D, R = world()
    T.eq(D.Count(), 3, "a paladin has three specs")
    T.eq(D.Active(), RET)
    T.eq(D.CurrentIndex(), RET)
    local id = CW.ID(BLADE, ESSENTIAL)
    T.truthy(CW.Item(id), "the game made Blade of Justice's item")
    local set = D.Ensure(D.CurrentIndex())
    D.AddPiece(set, id, "icon", 0, 0)
    pass(AB)
    T.truthy(D.Use(RET), "the layout is saved under spec 3")
    T.isnil(D.Use(1)); T.isnil(D.Use(2))
    local item = CW.Item(id)
    local _, rel = item:GetPoint(1)
    T.eq(rel, pieceFrame(RET, id), "the game's item sits in spec 3's piece")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: in a fight, Holy Shock out of charges stops its usable glow until one is back", function()
    local _, AB, D = world({ spec = HOLY })
    local id = CW.ID(SHOCK, ESSENTIAL)
    local set = D.Ensure(HOLY)
    D.AddPiece(set, id, "icon", 0, 0)
    set.pieces[id].usableGlow = true
    local oldCharges, oldCooldown, oldUsable = C_Spell.GetSpellCharges, C_Spell.GetSpellCooldown, C_Spell.IsSpellUsable
    local cur, active = 2, false
    local function hide(v) return stub.combat and stub.inGame == 0 and stub.Secret(v) or v end
    C_Spell.IsSpellUsable = function() return true, false end
    C_Spell.GetSpellCharges = function(sid)
        if sid ~= SHOCK then return nil end
        return { currentCharges = hide(cur), maxCharges = 2, cooldownStartTime = hide(cur < 2 and 1 or 0),
                 cooldownDuration = hide(8), chargeModRate = 1, isActive = cur < 2 }
    end
    C_Spell.GetSpellCooldown = function(sid)
        local on = sid == SHOCK and active
        return { startTime = hide(on and GetTime() or 0), duration = hide(on and 8 or 0), modRate = 1,
                 isEnabled = true, isActive = on, isOnGCD = false }
    end
    local function now(c, a)
        cur, active = c, a
        stub.FireEvent("SPELL_UPDATE_CHARGES")
        stub.FireEvent("SPELL_UPDATE_COOLDOWN", SHOCK, SHOCK); stub.RunTimers()
    end
    pass(AB)
    local item, Fx = CW.Item(id), AB.CdmEffects
    T.truthy(Fx.GlowShown(item), "both charges: glows")
    stub.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED"); stub.RunTimers()
    now(1, false)
    T.truthy(Fx.GlowShown(item), "one left: still glows")
    now(0, true)
    T.falsy(Fx.GlowShown(item), "none left: no glow")
    now(1, false)
    T.truthy(Fx.GlowShown(item), "a charge is back: glows")
    stub.combat = false
    C_Spell.GetSpellCharges, C_Spell.GetSpellCooldown, C_Spell.IsSpellUsable = oldCharges, oldCooldown, oldUsable
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: spec swap", function()
    local _, AB, D, R = world()
    local id = CW.ID(BLADE, ESSENTIAL)
    D.AddPiece(D.Ensure(RET), id, "icon", 0, 0)
    pass(AB)
    local retProfile = D.Use(RET)
    T.truthy(pieceFrame(RET, id):IsVisible(), "shown in Retribution")
    RW.SetSpec(HOLY)
    T.eq(D.Active(), HOLY)
    T.eq(D.CurrentIndex(), HOLY, "the layout follows the spec by itself")
    T.falsy(pieceFrame(RET, id):IsVisible(), "Retribution's piece is gone in Holy")
    T.isnil(D.Use(HOLY), "Holy has its own, still empty")
    T.falsy(D.HasPieces(D.Current()))
    RW.SetSpec(RET)
    T.eq(D.Use(RET), retProfile, "back in Retribution: the same layout")
    T.truthy(pieceFrame(RET, id):IsVisible())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: a spec swap in a fight waits for its end, nothing moves in combat", function()
    local _, AB, D = world()
    local id = CW.ID(BLADE, ESSENTIAL)
    D.AddPiece(D.Ensure(RET), id, "icon", 0, 0)
    pass(AB)
    stub.EnterCombat(); stub.RunTimers()
    RW.SetSpec(HOLY)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.LeaveCombat(); stub.RunTimers()
    T.eq(D.CurrentIndex(), HOLY)
    T.falsy(pieceFrame(RET, id):IsVisible())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: the layout menu lists the specs by name, the one in use marked", function()
    local _, _, D = world()
    T.eq(D.SetName(1), "Holy"); T.eq(D.SetName(2), "Protection"); T.eq(D.SetName(3), "Retribution")
    T.truthy(D.SetName(RET, true):find("Retribution", 1, true))
    T.truthy(D.SetName(RET, true):find("in use", 1, true), D.SetName(RET, true))
    T.falsy(D.Assign(4, nil), "a paladin has no fourth spec")
    T.truthy(D.Assign(1, nil))
end)

T.test("retail cdm: the tray lists only the game's own rows, none of Forever's spells, seals, blessings, totems or weapon stones", function()
    local _, AB = world()
    local C = AB.CdmCustom
    T.eq(#C.Tray(), 0, "no spell-list pieces on retail: " .. tostring((C.Tray()[1] or {}).id))
    T.eq(#C.Unlearned(), 0)
    T.isnil(C.Fact(6673), "no Forever spell facts")
    T.eq(next(AB.CdmSpells.FACTS), nil)
    for class, list in pairs(AB.CdmSpells) do
        if class ~= "FACTS" then T.eq(#list, 0, class) end
    end
end)

T.test("retail cdm: the game's layout string isn't written with no hidden buff placed", function()
    local writes = 0
    local _, AB, D = world()
    local CV = C_CooldownViewer
    local was = CV.SetLayoutData
    CV.SetLayoutData = function(...) writes = writes + 1; if was then return was(...) end end
    stub.FireEvent("PLAYER_ENTERING_WORLD", true, false); stub.RunTimers()
    RW.SetSpec(HOLY); RW.SetSpec(RET)
    stub.FireEvent("PLAYER_LOGOUT"); stub.RunTimers()
    T.eq(writes, 0)
end)

T.test("retail cdm: a buff on a friendly target read with the retail filter lights its piece", function()
    local _, AB, D, R = world()
    local id = CW.ID(SHIELD, BUFFS)
    T.truthy(id, "Divine Shield's buff row")
    D.AddPiece(D.Ensure(RET), id, "icon", 0, 0)
    D.Current().pieces[id].track = "buff"
    pass(AB)
    local item = CW.Item(id)
    T.truthy(item, "the game's buff item")
    T.falsy(item.isActive)
    CW.Aura("player", SHIELD); stub.RunTimers()
    T.truthy(item.isActive, "the buff lands: active")
    T.eq(R.DrawnBy(id), "game")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever cdm: two talent sets, named as before", function()
    stub.neverSecretAuras = {}
    stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true } })
        CW.Install({ with = 6673, known = { 6673 }, showAll = true })
    end })
    local D = stub.actionbars.CdmData
    T.eq(D.Count(), 2); T.eq(D.Active(), 1)
    T.eq(D.SetName(2), "Talent set 2")
    T.eq(D.SetName(1, true), "Talent set 1 (in use)")
    T.falsy(D.Assign(3, nil))
    T.truthy(next(stub.actionbars.CdmSpells.FACTS), "Forever keeps its spell facts")
end)

T.test("retail cdm options: a row per spec the class has, the game's spec named", function()
    local DUI, _, D = world()
    local rows, text = {}, nil
    for _, g in ipairs(DUI.Options.GetPage("cdm.layout").groups) do
        for _, it in ipairs(g.items) do
            if it.key and it.key:match("^cdm%.use%d$") then rows[it.key] = it end
            if it.type == "text" and g.label == "Profiles" then text = it end
        end
    end
    for g = 1, 3 do T.falsy(rows["cdm.use" .. g].hidden(), "spec " .. g .. " has a row") end
    T.truthy(rows["cdm.use4"].hidden(), "a paladin has no fourth spec")
    T.truthy(text.label():find("Retribution", 1, true), text.label())
    rows["cdm.use1"].set(D.NewProfile("Healing"))
    T.truthy(D.Use(1)); T.isnil(D.Use(3))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: an imported layout goes to the spec in use and is said by the spec's name", function()
    local DUI, AB, D = world()
    local said = {}
    local was = DUI.Print
    DUI.Print = function(text) said[#said + 1] = text end
    local id = D.NewProfile("Borrowed")
    D.Assign(D.Active(), id)
    AB.CdmImport.Say(id, D.Active())
    DUI.Print = was
    T.truthy(said[1]:find("Retribution", 1, true), said[1])
    T.falsy(said[1]:find("talent set", 1, true), said[1])
end)

-- The layout menu as the editor opens it.
local function layoutMenu(DUI, AB)
    local got
    local W = DUI.Widgets
    local was = W.OpenMenu
    W.OpenMenu = function(_, keys, values, _, onPick, _, opts)
        got = { keys = keys, values = values, pick = onPick, opts = opts }
    end
    AB.CdmEditor.LayoutMenu(UIParent)
    W.OpenMenu = was
    return got
end

T.test("retail cdm: each spec has its own layouts, as many as you like, made from the menu", function()
    local DUI, AB, D = world()
    local Ed = AB.CdmEditor
    Ed.Open()
    local first = D.Use(RET)
    T.truthy(first, "opening the editor saves a layout for the spec in use")
    T.eq(D.Profile(first).name, "Layout", "not named after the class, the same for every spec")
    local W = DUI.Widgets
    local was, answer = W.Prompt, nil
    W.Prompt = function(_, _, onAccept) onAccept(answer) end
    answer = "Raid"
    layoutMenu(DUI, AB).pick("3:new")
    local raid = D.Use(RET)
    T.truthy(raid ~= first, "a second layout for Retribution, picked at once")
    T.eq(D.Profile(raid).name, "Raid")
    -- Another spec: the same name is free there, and the editor goes to it.
    layoutMenu(DUI, AB).pick("1:new")
    W.Prompt = was
    local holy = D.Use(HOLY)
    T.eq(D.Profile(holy).name, "Raid")
    T.eq(Ed.Group(), HOLY, "the editor shows the new one")
    T.eq(D.Use(RET), raid, "Retribution keeps its own")
    local m = layoutMenu(DUI, AB)
    T.eq(table.concat(m.keys, " "), table.concat({ "set1", "1:" .. holy, "1:new", "set2", "2:new",
        "set3", "3:" .. first, "3:" .. raid, "3:new" }, " "), "each spec lists only its own")
    T.truthy(m.opts.checked("3:" .. raid)); T.falsy(m.opts.checked("3:" .. first)); T.falsy(m.opts.checked("2:new"))
    m.pick("3:" .. first)
    T.eq(D.Use(RET), first, "back to the first with one click")
    T.eq(D.Use(HOLY), holy)
    Ed.Close()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: a layout two specs shared becomes one for each, both looking as before", function()
    local DUI, AB, D = world()
    local id = CW.ID(BLADE, ESSENTIAL)
    local c = D.Store()
    DUI.DB.Root().cdmProfiles.p9 = { name = "Paladin", class = "PALADIN",
        set = { v = D.FORMAT, pieces = { [id] = { shape = "icon", x = 5, y = 7 } }, chains = {} } }
    c.use[HOLY], c.use[RET] = "p9", "p9"
    D.Changed()
    AB.CdmRows.Refresh(); stub.RunTimers()
    T.truthy(D.Use(HOLY) and D.Use(RET), "both still have one")
    T.truthy(D.Use(HOLY) ~= D.Use(RET), "but not the same one")
    T.truthy(D.Get(HOLY).pieces[id] and D.Get(RET).pieces[id], "with the same spells")
    T.eq(D.Get(HOLY).pieces[id].x, 5); T.eq(D.Get(RET).pieces[id].x, 5)
    D.Get(HOLY).pieces[id].x = 50
    T.eq(D.Get(RET).pieces[id].x, 5, "a change in Holy leaves Retribution alone")
    local n = 0
    for _ in pairs(DUI.DB.Root().cdmProfiles) do n = n + 1 end
    AB.CdmRows.Refresh(); D.Store()
    for _ in pairs(DUI.DB.Root().cdmProfiles) do n = n - 1 end
    T.eq(n, 0, "split once, not on every pass")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm options: a spec's row lists that spec's layouts; New, Copy and Import stay with it", function()
    local DUI, AB, D = world()
    local rows = {}
    for _, g in ipairs(DUI.Options.GetPage("cdm.layout").groups) do
        for _, it in ipairs(g.items) do if it.key then rows[it.key] = it end end
    end
    local W = DUI.Widgets
    local was = W.Prompt
    W.Prompt = function(_, _, onAccept) onAccept("Raid") end
    rows["cdm.new"].func()
    local made = D.Use(RET)
    rows["cdm.copy"].func()
    W.Prompt = was
    local copied = D.Use(RET)
    T.eq(D.Profile(copied).name, "Raid 2")
    local own = AB.CdmImport.TakeOwn({ name = "Shared", set = { v = D.FORMAT, pieces = {}, chains = {} } }, HOLY)
    local ret, holy = rows["cdm.use3"].choices(), rows["cdm.use1"].choices()
    T.truthy(ret[made] and ret[copied]); T.isnil(ret[own])
    T.truthy(holy[own]); T.isnil(holy[made]); T.isnil(holy[copied])
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever cdm: both talent sets still pick from all the class's layouts, and may share one", function()
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true } })
        CW.Install({ with = 6673, known = { 6673 }, showAll = true })
    end })
    local AB = stub.actionbars
    local D = AB.CdmData
    local a = D.NewProfile("Fury")
    D.Assign(1, a); D.Assign(2, a); D.Store()
    T.eq(D.Use(1), a); T.eq(D.Use(2), a)
    T.isnil(D.Profile(a).spec)
    T.eq(table.concat(layoutMenu(DUI, AB).keys, " "), "set1 1:" .. a .. " set2 2:" .. a, "the menu as it was")
end)

T.test("retail cdm: Delete in the top bar takes the layout shown, then the spec's next one, then an empty one", function()
    local DUI, AB, D = world()
    local Ed = AB.CdmEditor
    local keep = D.NewProfile("Holy one", nil, nil, HOLY)
    D.Assign(HOLY, keep)
    local a, b, c = D.NewProfile("A", nil, nil, RET), D.NewProfile("B", nil, nil, RET), D.NewProfile("C", nil, nil, RET)
    D.Assign(RET, b)
    Ed.Open()
    local del = Ed.PillButton("delete")
    T.truthy(del and del:IsShown(), "a Delete button")
    local wide, n = 14 * 3, 0
    for _, x in ipairs({ Ed.Pill():GetChildren() }) do
        if x:IsShown() and x:GetObjectType() == "Button" then wide = wide + x:GetWidth(); n = n + 1 end
    end
    T.eq(n, 10); T.truthy(Ed.Pill():GetWidth() >= wide + (n - 1) * 8, "the bar holds them all")
    del:Click()
    T.truthy(D.Profile(b), "the first click only asks")
    stub.Advance(1)
    -- Another layout picked while it asks: that one was never asked about.
    layoutMenu(DUI, AB).pick("3:" .. a)
    T.falsy(del.armed, "picking another layout takes the question back")
    layoutMenu(DUI, AB).pick("3:" .. b)
    local function delete() del:Click(); stub.Advance(1); del:Click() end
    delete()
    T.isnil(D.Profile(b), "gone")
    T.eq(D.Use(RET), c, "the next in the list takes its place")
    delete()
    T.isnil(D.Profile(c)); T.eq(D.Use(RET), a, "the last one gone: the one before it")
    delete()
    local fresh = D.Use(RET)
    T.truthy(fresh and fresh ~= a, "none left: a new empty one, so edits have a place")
    T.falsy(D.HasPieces(D.Get(RET)))
    T.eq(D.Use(HOLY), keep, "other specs' layouts stay")
    -- Another spec's, without switching to that spec.
    Ed.SetGroup(HOLY)
    delete()
    T.isnil(D.Profile(keep)); T.eq(Ed.Group(), HOLY); T.eq(D.Use(RET), fresh)
    Ed.Close()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("forever cdm: the editor's top bar has no Delete", function()
    stub.neverSecretAuras = {}
    stub.Load({ actionbars = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "WARRIOR", friend = true } })
        CW.Install({ with = 6673, known = { 6673 }, showAll = true })
    end })
    local Ed = stub.actionbars.CdmEditor
    Ed.Open()
    T.truthy(Ed.PillButton("rename")); T.isnil(Ed.PillButton("delete"))
end)

T.test("retail cdm: the top bar shrinks to stay on a narrow screen with long names", function()
    local _, AB, D = world()
    local Ed = AB.CdmEditor
    Ed.Open()
    local pill = Ed.Pill()
    local was = UIParent.GetWidth
    UIParent.GetWidth = function() return 2200 end
    Ed.Draw()
    T.eq(pill:GetScale(), 1, "full size where it fits")
    UIParent.GetWidth = function() return pill:GetWidth() - 40 end
    D.RenameProfile(D.Use(RET), "Mythic raid, second tank, long fights")
    Ed.Draw()
    local room = UIParent:GetWidth()
    UIParent.GetWidth = was
    T.truthy(pill:GetWidth() * pill:GetScale() <= room, "all of it on screen")
    Ed.Draw()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A tracked proc and the spell that uses it (Rime and Howling Blast). The rows are the
-- talents (59057, 51128), linked to the buffs (59052, 51124), as in the game's data.
local RIME, KM, HOWL, OBLIT, SCYTHE = 59057, 51128, 49184, 49020, 207230
local DK_NAMES = { [RIME] = "Rime", [59052] = "Rime", [KM] = "Killing Machine", [51124] = "Killing Machine",
                   [HOWL] = "Howling Blast", [OBLIT] = "Obliterate", [SCYTHE] = "Frostscythe", [777001] = "Glacial Blast" }
local function dk(hidden)
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ game = "retail", actionbars = true, before = function()
        RW.Player({ class = "DEATHKNIGHT", spec = 2 })
        CW.Install({ with = RIME, known = { RIME, KM, HOWL, OBLIT, SCYTHE }, showAll = not hidden })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    C_Spell.GetSpellName = function(id) return DK_NAMES[id] end
    C_Spell.GetSpellTexture = function(id) return id end
    local AB = stub.actionbars
    local D = AB.CdmData
    return DUI, AB, D, D.Ensure(D.CurrentIndex())
end
local function onBar(AB, slots)
    for i = 1, 12 do stub.slots[i], stub.bindings["ACTIONBUTTON" .. i] = nil, nil end
    for i, s in pairs(slots) do
        stub.slots[i] = { texture = "t", spellID = s[1] }
        stub.bindings["ACTIONBUTTON" .. i] = { s[2] }
    end
    AB.Keys.OnEvent("UPDATE_BINDINGS"); stub.RunTimers()
end
local function keyOn(AB, item)
    local l = AB.Cooldowns.KeyLabel(item)
    return l and l:IsShown() and l.text:GetText() or nil
end
local function buff(spell)
    CW.Aura("player", spell, { duration = 15 })
    stub.RunTimers()
end

T.test("retail cdm: Rime shows Howling Blast's key, and Killing Machine the key of the spell on your bars", function()
    local DUI, AB, D, set = dk()
    local rime, km = CW.ID(RIME, BUFFS), CW.ID(KM, BUFFS)
    D.AddPiece(set, rime, "icon", 0, 0); D.AddPiece(set, km, "icon", 100, 0)
    set.pieces[rime].missing, set.pieces[km].missing = true, true
    onBar(AB, { [1] = { HOWL, "3" }, [2] = { SCYTHE, "5" }, [4] = { OBLIT, "R" } })
    pass(AB)
    buff(59052)
    T.isnil(keyOn(AB, CW.Item(rime)), "keybinds are off")
    DUI:Set("ActionBars", "cdmKeybinds", true); pass(AB)
    T.eq(AB.CdmOwn.UseKey(rime), "3"); T.eq(AB.CdmOwn.UseKey(km), "R", "Obliterate before Frostscythe")
    T.eq(keyOn(AB, CW.Item(rime)), "3", "on Rime's icon")
    onBar(AB, { [1] = { HOWL, "3" }, [2] = { SCYTHE, "5" } })
    T.eq(AB.CdmOwn.UseKey(km), "5", "only Frostscythe on the bars")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: a proc's pick holds while the bars can't be read in a fight, and follows a renamed button", function()
    local DUI, AB, D, set = dk()
    local km, rime = CW.ID(KM, BUFFS), CW.ID(RIME, BUFFS)
    D.AddPiece(set, km, "icon", 0, 0)
    onBar(AB, { [1] = { OBLIT, "R" }, [2] = { SCYTHE, "5" } })
    pass(AB)
    T.eq(AB.CdmOwn.UseSpell(km), OBLIT)
    onBar(AB, { [1] = { SCYTHE, "5" }, [2] = { HOWL, "3" } })
    T.eq(AB.CdmOwn.UseSpell(km), SCYTHE, "Obliterate left the bars")
    -- In the fight every slot reads secret: nothing is known to have changed.
    local real = _G.GetActionInfo
    _G.GetActionInfo = function(...) local a, b, c = real(...); return stub.Secret(a), stub.Secret(b), c end
    AB.Keys.OnEvent("ACTIONBAR_SLOT_CHANGED"); stub.RunTimers()
    T.eq(AB.CdmOwn.UseSpell(km), SCYTHE, "still Frostscythe, not back to the first")
    _G.GetActionInfo = real
    -- The proc turns the button into another spell: the key is still the button's.
    local over = C_Spell.GetOverrideSpell
    C_Spell.GetOverrideSpell = function(id) return id == HOWL and 777001 or id end
    onBar(AB, { [2] = { 777001, "3" } })
    T.eq(AB.CdmOwn.UseKey(rime), "3", "the button's new name")
    C_Spell.GetOverrideSpell = over
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: a proc's icon can be the spell that uses it, kept while the game redraws its own in a fight", function()
    local DUI, AB, D, set = dk()
    local rime = CW.ID(RIME, BUFFS)
    D.AddPiece(set, rime, "icon", 0, 0)
    onBar(AB, { [1] = { HOWL, "3" } })
    pass(AB)
    buff(59052)
    local item, CD = CW.Item(rime), AB.Cooldowns
    T.isnil(CD.UseShown(item), "off by default: Rime's own icon")
    T.truthy(D.SetSpellValue(set, rime, "useIcon", true)); pass(AB)
    T.eq(CD.UseShown(item), HOWL, "Howling Blast's icon")
    stub.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    buff(59052)
    T.eq(CD.UseShown(item), HOWL, "in a fight")
    local use = CD.Parts(item).use
    local _, over = use:GetPoint(1)
    T.eq(use:GetDrawLayer(), "ARTWORK"); T.eq(over, CD.IconOf(item), "it covers the game's icon")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    T.truthy(D.SetSpellValue(set, rime, "useIcon", false)); pass(AB)
    T.isnil(CD.UseShown(item), "off again")
    -- The piece goes: the game's item, free for another spell, has its own look back.
    D.SetSpellValue(set, rime, "useIcon", true); pass(AB)
    T.eq(CD.UseShown(item), HOWL)
    D.RemovePiece(set, rime); pass(AB)
    T.isnil(CD.UseShown(item), "given back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: the proc's other icon as a bar, on the button the client makes and locks", function()
    local DUI, AB, D, set = dk()
    local rime = CW.ID(RIME, BUFFS)
    D.AddPiece(set, rime, "bar", 0, 0)
    set.pieces[rime].useIcon, set.pieces[rime].missing = true, true
    onBar(AB, { [1] = { HOWL, "3" } })
    stub.combat = true                     -- made in a fight: no second chance to dress it
    pass(AB)
    local h = AB.CdmBars.AuraFrame(rime)
    T.truthy(h, "drawn by Daylight UI's bar")
    T.eq(h.Icon.Icon:GetTexture(), HOWL, "the empty bar's icon")
    local n = 0
    for _, parts in pairs(h.parts or {}) do
        n = n + 1
        T.truthy(parts.use, "the client's button has it from the start")
        T.eq(parts.use:GetTexture(), HOWL); T.eq(parts.use:GetAlpha(), 1)
    end
    T.truthy(n > 0, "the client made buttons")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    set.pieces[rime].useIcon = nil; pass(AB)
    T.eq(h.Icon.Icon:GetTexture(), 59057, "off: the proc's own")
    for _, parts in pairs(h.parts) do T.eq(parts.use:GetAlpha(), 0) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: Rime the game doesn't show has the other icon too, on a button made in a fight", function()
    local DUI, AB, D, set = dk(true)
    local rime = CW.ID(RIME, BUFFS)
    D.AddPiece(set, rime, "icon", 0, 0)
    set.pieces[rime].useIcon, set.pieces[rime].missing = true, true
    stub.combat = true
    pass(AB)
    local h = AB.CdmAuras.Frame(rime)
    T.truthy(h, "drawn by Daylight UI's holder, not " .. tostring(AB.CdmRows.DrawnBy(rime)))
    T.eq(h.under:GetTexture(), HOWL, "the grayed icon while it's down")
    local n = 0
    for _, parts in pairs(h.parts or {}) do
        n = n + 1
        T.eq(parts.use and parts.use:GetTexture(), HOWL)
    end
    T.truthy(n > 0)
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED"); stub.RunTimers()
    set.pieces[rime].useIcon = nil; pass(AB)
    T.eq(h.under:GetTexture(), RIME)
    for _, parts in pairs(h.parts) do T.eq(parts.use:GetAlpha(), 0) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: the card offers the other spell's icon on a proc only", function()
    local DUI, AB, D, set = dk()
    local rime, howl = CW.ID(RIME, BUFFS), CW.ID(HOWL, ESSENTIAL)
    T.truthy(AB.CdmOwn.Uses(rime))
    T.isnil(howl and AB.CdmOwn.Uses(howl), "Howling Blast itself has none")
    local row
    for _, r in ipairs(AB.CdmCard.ROWS.look) do if r.item and r.item.key == "cdm.card.useIcon" then row = r end end
    T.truthy(row, "the row")
    T.truthy(row.show(set, rime, { shape = "icon" })); T.truthy(row.show(set, rime, { shape = "bar" }))
    if howl then T.falsy(row.show(set, howl, { shape = "icon" })) end
end)

T.test("retail cdm: every spell in the list of what uses a proc is a real row's buff", function()
    local _, AB = dk()
    local buffs = {}
    for _, r in ipairs(CW.Catalogue()) do
        if r.category == 2 or r.category == 3 then
            buffs[r.spell] = true
            for _, l in ipairs(r.links) do buffs[l] = true end
        end
    end
    local n = 0
    for id, list in pairs(AB.CdmOwn.USES) do
        n = n + 1
        T.truthy(buffs[id], id .. " is a tracked buff"); T.truthy(#list > 0)
    end
    T.truthy(n > 100, "retail's list, " .. n)
end)

T.test("retail cdm: the grayed stand-in while Rime is down wears the other icon, and gives it back", function()
    local DUI, AB, D, set = dk()
    local rime = CW.ID(RIME, BUFFS)
    D.AddPiece(set, rime, "icon", 0, 0)
    set.pieces[rime].missing, set.pieces[rime].useIcon = true, true
    pass(AB)
    local function drawn()
        local R = AB.CdmRows
        local by = R.DrawnBy(rime)
        if by == "game" then return AB.Cooldowns.UseShown(CW.Item(rime)) end
        if by == "stand-in" then return AB.CdmOwn.PlaceholderFrame(rime, "icon").Icon:GetTexture() end
        return AB.CdmAuras.Frame(rime).under:GetTexture()
    end
    T.eq(drawn(), HOWL, "down, drawn by " .. tostring(AB.CdmRows.DrawnBy(rime)))
    buff(59052)
    T.eq(drawn(), HOWL, "up, drawn by " .. tostring(AB.CdmRows.DrawnBy(rime)))
    CW.Unaura("player", 59052); stub.RunTimers()
    T.eq(drawn(), HOWL, "down again")
    set.pieces[rime].useIcon = nil; pass(AB)
    T.truthy(drawn() ~= HOWL, "off: its own again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Rime and Killing Machine with no icon of the game's, side by side from the middle.
-- The client never runs an addon's script on its aura buttons (UntrustedScriptExecution
-- in Blizzard_AuraButton.xml), so nothing here plays a button's animations: in a fight
-- the game's own spell alert is all there is.
local function procPair(before)
    local DUI, AB, D, set = dk(true)
    local rime, km = CW.ID(RIME, BUFFS), CW.ID(KM, BUFFS)
    D.AddChain(set, { rime, km }, "icon", 0, 0)
    for _, id in ipairs({ rime, km }) do set.pieces[id].upGlow = true end
    set.chains[rime] = set.chains[rime] or {}
    set.chains[rime].grow = "center"
    onBar(AB, { [1] = { HOWL, "1" }, [2] = { OBLIT, "2" } })
    set.pieces[rime].look, set.pieces[km].look = { keyShown = true }, { keyShown = true }
    if before then before(set, rime, km) end
    pass(AB)
    local function x(id)
        for i = 0, 9 do
            local f = _G["DaylightUICdmPiece" .. i .. "_" .. id]
            if f and f:IsShown() then return f.goalX end
        end
    end
    local function lit(id) return AB.CdmEffects.GlowShown(AB.CdmAuras.Frame(id)) end
    local function alert(on, spell)
        if on then stub.FireEvent("SPELL_ACTIVATION_OVERLAY_SHOW", spell, 458740, 3, 1, 255, 255, 255)
        else stub.FireEvent("SPELL_ACTIVATION_OVERLAY_HIDE", spell) end
        stub.RunTimers(); stub.RunTimers()
    end
    return { AB = AB, D = D, set = set, rime = rime, km = km, x = x, lit = lit, alert = alert,
             h = function(id) return AB.CdmAuras.Frame(id) end }
end

T.test("retail cdm: procs the game has no icon for glow, sit side by side and center in a fight", function()
    local w = procPair()
    T.eq(w.AB.CdmRows.DrawnBy(w.km), "aura icon")
    stub.EnterCombat()
    CW.Aura("player", 51124, { duration = 10 }); w.alert(true, 51124)
    T.truthy(w.lit(w.km), "Killing Machine glows")
    T.falsy(w.lit(w.rime), "Rime is down")
    local alone = w.x(w.km)
    CW.Aura("player", 59052, { duration = 15 }); w.alert(true, 59052)
    T.truthy(w.lit(w.km)); T.truthy(w.lit(w.rime), "both glow")
    T.truthy(w.x(w.km) - w.x(w.rime) >= w.D.Dims(w.set, w.km), "side by side: " .. tostring(w.x(w.rime)) .. ", " .. tostring(w.x(w.km)))
    T.truthy(w.x(w.rime) < alone and alone < w.x(w.km), "one alone sits in the middle of where two sit")
    -- A second Killing Machine is an alert of its own.
    w.alert(true, 438833); w.alert(false, 438833)
    T.truthy(w.lit(w.km), "one charge spent, one left")
    CW.Unaura("player", 51124); w.alert(false, 51124)
    T.falsy(w.lit(w.km), "spent"); T.truthy(w.lit(w.rime))
    CW.Unaura("player", 59052); w.alert(false, nil)
    T.falsy(w.lit(w.rime), "all alerts gone")
    stub.LeaveCombat(); stub.RunTimers()
    T.falsy(w.lit(w.rime)); T.falsy(w.lit(w.km))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: a proc up at the pull and spent in the fight is down at once", function()
    local w = procPair()
    CW.Aura("player", 59052, { duration = 15 }); w.alert(true, 59052)
    T.truthy(w.lit(w.rime), "read plainly in town")
    stub.EnterCombat(); stub.RunTimers()
    T.truthy(w.lit(w.rime), "still up")
    CW.Unaura("player", 59052); w.alert(false, 59052)
    T.falsy(w.lit(w.rime), "not up until its fifteen seconds are over")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: a proc's key never stands without its icon", function()
    local w = procPair(function(set, rime) set.pieces[rime].collapse = false end)
    local CD = w.AB.Cooldowns
    local function alone(id)
        local l = CD.KeyLabel(w.h(id))
        return l ~= nil and l:IsShown()
    end
    local function onButton(id, key)
        local n = 0
        for _, parts in pairs(w.h(id).parts) do
            n = n + 1
            T.eq(parts.key and parts.key:GetText(), key, "on the client's button")
        end
        T.truthy(n > 0)
    end
    for _, id in ipairs({ w.rime, w.km }) do T.falsy(alone(id), "no key beside a proc that's down") end
    onButton(w.rime, "1"); onButton(w.km, "2")
    stub.EnterCombat()
    w.alert(true, 59052)
    T.falsy(alone(w.rime)); onButton(w.rime, "1")
    stub.LeaveCombat(); stub.RunTimers()
    -- Show when missing has a grayed icon for the key to sit on.
    w.set.pieces[w.rime].missing = true; pass(w.AB)
    T.truthy(alone(w.rime)); onButton(w.rime, "")
    w.set.pieces[w.rime].missing = nil; w.set.pieces[w.rime].look.keyShown = false; pass(w.AB)
    T.falsy(alone(w.rime)); onButton(w.rime, "")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: a proc that gave up its spot keeps its key and the other icon for when it lands", function()
    local w = procPair(function(set, rime) set.pieces[rime].useIcon = true end)
    pass(w.AB); pass(w.AB)
    stub.EnterCombat()
    for _, parts in pairs(w.h(w.rime).parts) do
        T.eq(parts.use and parts.use:GetTexture(), HOWL); T.eq(parts.use:GetAlpha(), 1)
        T.eq(parts.key and parts.key:GetText(), "1")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: buttons made in a fight have the key from the start", function()
    local DUI, AB, D, set = dk(true)
    local rime = CW.ID(RIME, BUFFS)
    onBar(AB, { [1] = { HOWL, "1" } })
    D.AddPiece(set, rime, "icon", 0, 0)
    set.pieces[rime].look = { keyShown = true }
    stub.combat = true
    pass(AB)
    local n = 0
    for _, parts in pairs(AB.CdmAuras.Frame(rime).parts) do n = n + 1; T.eq(parts.key and parts.key:GetText(), "1") end
    T.truthy(n > 0)
    stub.combat = false
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Obliterate placed for Killing Machine: there only while the game lights it up.
T.test("retail cdm: Proc only shows a cooldown just while its proc is up, in a fight", function()
    local DUI, AB, D, set = dk(false)
    local id, howl = CW.ID(OBLIT, ESSENTIAL), CW.ID(HOWL, ESSENTIAL)
    D.AddChain(set, { id, howl }, "icon", 0, 0)
    local lit, can = {}, true
    C_Spell.IsSpellUsable = function() return can, not can end
    pass(AB)
    local item, Fx = CW.Item(id), AB.CdmEffects
    _G.ActionButtonSpellAlertManager = { HasAlert = function(_, i) return i == item and lit[OBLIT] == true end }
    local function proc(on)
        lit[OBLIT] = on or nil
        stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_" .. (on and "SHOW" or "HIDE"), OBLIT); stub.RunTimers()
    end
    T.eq(item:GetAlpha(), 1, "Cooldown: always there")
    T.truthy(D.SetSpellValue(set, id, "track", "proc")); pass(AB)
    T.eq(item:GetAlpha(), 0, "no proc: hidden")
    T.truthy(Fx.Gone(item), "and its spot closes up")
    stub.EnterCombat()
    proc(true)
    T.eq(item:GetAlpha(), 1, "Killing Machine: there"); T.falsy(Fx.Gone(item)); T.truthy(Fx.GlowShown(item), "and lit")
    can = false; stub.FireEvent("SPELL_UPDATE_USABLE"); stub.RunTimers()
    T.eq(item:GetAlpha(), 1, "too few runes: still there")
    T.truthy(AB.Cooldowns.IconOf(item):GetVertexColor() < 1, "but tinted")
    set.pieces[id].onShort = "hide"; stub.FireEvent("SPELL_UPDATE_USABLE"); stub.RunTimers()
    T.eq(item:GetAlpha(), 0, "Short of power: Hide still counts")
    set.pieces[id].onShort = nil; can = true
    stub.FireEvent("SPELL_UPDATE_USABLE"); stub.RunTimers()
    T.eq(item:GetAlpha(), 1)
    proc(false)
    T.eq(item:GetAlpha(), 0, "used: gone again")
    -- A pick from before that its card no longer shows.
    set.pieces[id].onReady = "hide"; proc(true)
    T.eq(item:GetAlpha(), 1, "an old When ready pick rests")
    set.pieces[id].onReady = nil; proc(false)
    stub.LeaveCombat(); stub.RunTimers()
    DUI.testMode = true; DUI.Fire("TestModeChanged"); stub.RunTimers()
    T.eq(item:GetAlpha(), 1, "test mode shows it")
    DUI.testMode = nil; DUI.Fire("TestModeChanged"); stub.RunTimers()
    T.truthy(D.SetSpellValue(set, id, "track", "cooldown")); pass(AB)
    T.eq(item:GetAlpha(), 1, "back on Cooldown")
    _G.ActionButtonSpellAlertManager = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("retail cdm: every ability a proc is used on can be Proc only, from the game's list or added by ID", function()
    local DUI, AB, D, set = dk(false)
    AB.CdmCustom.Learned = function(key) return tonumber(key:match("%d+")) end
    AB.CdmOwn.Forget()
    local rows = {}
    for _, r in ipairs(CW.Catalogue()) do if r.category == 0 or r.category == 1 then rows[r.spell] = true end end
    local seen, listed, byID = {}, 0, 0
    for _, list in pairs(AB.CdmOwn.USES) do
        for _, sid in ipairs(list) do
            if not seen[sid] then
                seen[sid] = true
                if rows[sid] then listed = listed + 1
                else
                    byID = byID + 1
                    local key = "s" .. sid
                    set.pieces[key] = { shape = "icon", x = 0, y = 0 }
                    T.truthy(AB.CdmCustom.CanTrack(key), key .. " picks what it shows")
                    T.truthy(D.SetTrack(set, key, "proc"), key)
                    T.eq(AB.CdmCustom.Track(key, set), "cooldown"); T.truthy(AB.CdmEffects.ProcOnly(set.pieces[key]))
                    set.pieces[key] = nil
                end
            end
        end
    end
    T.truthy(listed > 100, listed .. " in the game's list"); T.truthy(byID > 0, byID .. " by ID")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's alert manager only knows its own icons, so one Daylight UI draws asks
-- the game about the spell.
T.test("retail cdm: Proc only on an ability added by its ID, in a fight", function()
    local DUI, AB, D, set = dk(false)
    AB.CdmCustom.Learned = function(key) return tonumber(key:match("%d+")) end
    AB.CdmOwn.Forget()
    local key = "s234153"
    D.AddPiece(set, key, "icon", 0, 0)
    set.pieces[key].track = "proc"
    pass(AB)
    local item = AB.CdmOwn.Frame(key)
    T.truthy(item, "drawn by Daylight UI: " .. tostring(AB.CdmRows.DrawnBy(key)))
    T.eq(item:GetAlpha(), 0, "no proc: hidden")
    stub.EnterCombat()
    stub.overlay[234153] = true
    stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 234153); stub.RunTimers()
    T.eq(item:GetAlpha(), 1, "lit: there"); T.truthy(AB.CdmEffects.GlowShown(item))
    stub.overlay[234153] = nil
    stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 234153); stub.RunTimers()
    T.eq(item:GetAlpha(), 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

for _, shape in ipairs({ "icon", "bar" }) do
    T.test("retail cdm: Glow on proc lights " .. shape .. "s Daylight UI draws, in a fight", function()
        local DUI, AB, D, set = dk(false)
        AB.CdmCustom.Learned = function(key) return tonumber(key:match("%d+")) end
        AB.CdmOwn.Forget()
        local key, Fx = "s234153", AB.CdmEffects
        D.AddPiece(set, key, shape, 0, 0)
        set.pieces[key].track = "cooldown"
        pass(AB)
        local item = shape == "icon" and AB.CdmOwn.Frame(key) or AB.CdmBars.Cooldown(key, pieceFrame(D.CurrentIndex(), key))
        local function proc(on)
            stub.overlay[234153] = on or nil
            stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_" .. (on and "SHOW" or "HIDE"), 234153); stub.RunTimers()
        end
        T.falsy(Fx.GlowShown(item), "no proc")
        stub.EnterCombat()
        proc(true)
        T.truthy(Fx.GlowShown(item), "lit"); T.eq(item:GetAlpha(), 1)
        proc(false)
        T.falsy(Fx.GlowShown(item), "used"); T.eq(item:GetAlpha(), 1, "a plain cooldown stays")
        set.pieces[key].glow = false
        proc(true)
        T.falsy(Fx.GlowShown(item), "Glow on proc off")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

-- The game makes its gold ring the first time an icon procs, and keeps it.
local function gameRing(lit)
    _G.ActionButtonSpellAlertManager = {
        HasAlert = function(_, b) return lit[b] == true end,
        ShowAlert = function(_, b)
            b.SpellActivationAlert = b.SpellActivationAlert or CreateFrame("Frame", nil, b)
            b.SpellActivationAlert:Show(); lit[b] = true
            stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", OBLIT); stub.RunTimers()
        end,
        HideAlert = function(_, b)
            b.SpellActivationAlert:Hide(); lit[b] = nil
            stub.FireEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", OBLIT); stub.RunTimers()
        end,
    }
    return ActionButtonSpellAlertManager
end

T.test("retail cdm: only Daylight UI's glow shows on a proc, never the game's ring over it", function()
    local DUI, AB, D, set = dk(false)
    local id = CW.ID(OBLIT, ESSENTIAL)
    D.AddPiece(set, id, "icon", 0, 0)
    pass(AB)
    local item, Fx, M = CW.Item(id), AB.CdmEffects, gameRing({})
    stub.EnterCombat()
    M:ShowAlert(item)
    local ring = item.SpellActivationAlert
    T.truthy(Fx.GlowShown(item), "Daylight UI's"); T.eq(ring:GetAlpha(), 0, "the game's")
    M:HideAlert(item); M:ShowAlert(item)
    T.eq(ring:GetAlpha(), 0, "the next proc too")
    set.pieces[id].glow = false; Fx.Refresh(item)
    T.falsy(Fx.GlowShown(item), "Glow on proc off"); T.eq(ring:GetAlpha(), 0, "off is off")
    stub.LeaveCombat(); stub.RunTimers()
    Fx.Clear(item)
    T.eq(ring:GetAlpha(), 1, "let go: the game's is back")
    _G.ActionButtonSpellAlertManager = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

for _, shape in ipairs({ "icon", "bar" }) do
for _, fight in ipairs({ false, true }) do
T.test("retail cdm: hidden while ready and on cooldown, it still shows while the buff is up ("
    .. shape .. ", fight " .. tostring(fight) .. ")", function()
    local _, AB, D, R = world()
    local id = CW.ID(SHIELD, UTILITY) or CW.ID(SHIELD, ESSENTIAL)
    T.truthy(id, "Divine Shield's row")
    local set = D.Ensure(D.CurrentIndex())
    D.AddPiece(set, id, shape, 0, 0)
    local p = set.pieces[id]
    p.track, p.onReady, p.onCd = "both", "hide", "hide"
    pass(AB)
    local function item()
        if R.DrawnBy(id) == "game" then return CW.Item(id) end
        return shape == "bar" and AB.CdmBars.AuraFrame(id) or AB.CdmOwn.Frame(id)
    end
    T.eq(item():GetAlpha(), 0, "ready: hidden")
    if fight then stub.EnterCombat(); stub.RunTimers() end
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", SHIELD)
    CW.Cooldown(SHIELD, 300)
    CW.Aura("player", SHIELD, { duration = 8 }); stub.RunTimers()
    T.eq(item():GetAlpha(), 1, "the buff is up: shown")
    CW.Unaura("player", SHIELD); stub.RunTimers()
    T.eq(item():GetAlpha(), 0, "the buff is gone: hidden")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
end
end

-- The client moves a bar's fill one whole unit of the bar's own scale at a time, and its
-- hard edge lands on whole pixels, so a long time ticked down (a player's videos). Seen
-- in game: only a bar at an eighth of the scale with a soft end glides. Everything on
-- the bar has to stay its normal size, and with Smooth bars off it's all undone.
local function fineBar(DUI, bar, on, what, texts)
    local fill = bar:GetStatusBarTexture()
    T.eq(bar:GetScale(), on and 1 / 8 or 1, what .. ": the bar's own scale")
    T.eq(fill:GetNumMaskTextures(), on and 1 or 0, what .. ": the soft end")
    if on then
        local m = fill:GetMaskTexture(1)
        T.eq(m.__texture, DUI.MEDIA .. "mask-soft-end.png", what)
        T.near(m:GetWidth() / 8, 8 * DUI.Pixel.Px(bar:GetParent(), 1), 0.001, what .. ": one pixel of it is soft")
    end
    for name, part in pairs(texts) do
        T.near(part:GetEffectiveScale(), bar:GetParent():GetEffectiveScale(), 0.0001, what .. ": normal size: " .. name)
    end
end

T.test("retail cdm bars: Smooth bars glides: fine steps and a soft end, aura and cooldown bars", function()
    local DUI, AB, D = world()
    DUI.DB.General().motion = true
    local a, c = CW.ID(SHIELD, UTILITY) or CW.ID(SHIELD, ESSENTIAL), CW.ID(HOJ, UTILITY) or CW.ID(HOJ, ESSENTIAL)
    local set = D.Ensure(D.CurrentIndex())
    D.AddPiece(set, a, "bar", 0, 0); set.pieces[a].track = "buff"
    D.AddPiece(set, c, "bar", 0, -96); set.pieces[c].track = "cooldown"
    pass(AB)
    local h, f = AB.CdmBars.AuraFrame(a), AB.CdmBars.CooldownFrame(c)
    T.truthy(h and f, "both bars are there")
    local parts = h.parts[h.containers[1].c.__groups.a.button]
    local function both(on, what)
        fineBar(DUI, parts.bar, on, "aura bar, " .. what, { time = parts.time, name = parts.name })
        fineBar(DUI, f.Bar, on, "cooldown bar, " .. what, { time = f.Timer, name = f.Bar.Name })
    end
    both(true, "on")
    DUI.DB.General().smoothBars = false
    DUI:NotifyStyleChanged(); stub.RunTimers(); pass(AB)
    both(false, "off")
    DUI.DB.General().smoothBars = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Dark Transformation's row links an aura on you that the game keeps off the buff
-- frames. The game's item asks for those too (INCLUDE_NAME_PLATE_ONLY), so a bar of
-- Daylight UI's own must.
T.test("retail cdm bars: a buff on you kept off the buff frames still fills its bar", function()
    local shows = require("aura_rules")
    local DARK, TIMER, TRACKED_BARS = 1233448, 1235391, 3
    stub.neverSecretAuras = {}
    local DUI = stub.Load({ game = "retail", actionbars = true, before = function()
        RW.Player({ class = "DEATHKNIGHT", spec = 3 })
        stub.SetUnits({ player = stub.units.player, target = { name = "Boar", reaction = 2 } })
        CW.Install({ with = DARK, known = { DARK }, showAll = true })
    end })
    stub.RunTimers()
    DUI.DB.General().motion = false
    local AB = stub.actionbars
    local D = AB.CdmData
    local id = CW.ID(DARK, 0) or CW.ID(DARK, TRACKED_BARS)
    local set = D.Ensure(D.CurrentIndex())
    D.AddPiece(set, id, "bar", 0, 0)
    set.pieces[id].track = "buff"
    pass(AB)
    local h = AB.CdmBars.AuraFrame(id)
    T.truthy(h, "Daylight UI's bar draws it")
    local timer = { spellId = TIMER, mine = true, fromPlayer = true, duration = 15, nameplateOnly = true }
    local seen = false
    for _, k in ipairs(h.containers) do
        if k.unit == "player" and shows(k.c.__groups.a, { canAssist = true, groupMember = true }, timer) then seen = true end
    end
    T.truthy(seen, "the bar takes the aura on you, as the game's item does")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
