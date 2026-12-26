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

T.test("retail cdm: the game's layout string is never written", function()
    local writes = 0
    local _, AB, D = world()
    local CV = C_CooldownViewer
    local was = CV.SetLayoutData
    CV.SetLayoutData = function(...) writes = writes + 1; if was then return was(...) end end
    T.eq(AB.CdmSwitch.Wanted(), false)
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
