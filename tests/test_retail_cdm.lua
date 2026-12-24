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
