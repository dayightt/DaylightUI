local stub = require("stub")
local Fake = require("fake_padbars")
local ABW = require("abworld")

-- Extra controller buttons (PadExtra.lua): L3 and R3 on every set, through
-- secure routers that read the triggers at the press. LB and RB stay the game's.

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local cvars, savedGet, savedSet

local function setup(opts)
    opts = opts or {}
    local DUI
    DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ ab = { padBars = { extra = opts.extra ~= false } }, slots = {} })
        DaylightUIDB.general = { padFeatures = true }
        Fake.Install()
        Fake.GamePad()
        controller(true)
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
        cvars = { GamePadEmulateCtrl = "PADLSHOULDER", GamePadEmulateShift = "none", GamePadEmulateAlt = opts.alt or "none" }
        savedGet, savedSet = _G.GetCVar, _G.SetCVar
        _G.GetCVar = function(name) return cvars[name] end
        _G.SetCVar = function(name, v) cvars[name] = v end
    end })
    stub.RunTimers()
    return DUI
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
    _G.GetCVar, _G.SetCVar = savedGet, savedSet
end

local function PE() return stub.actionbars.PadExtra end

-- A press on the router for key, with the triggers held as given; returns the
-- spell it cast (or nil).
local function press(key, lt, rt)
    stub.keysDown.PADLTRIGGER, stub.keysDown.PADRTRIGGER = lt or nil, rt or nil
    local cast
    stub.CastSpell = function(spell) cast = tonumber(spell) end
    stub.SecureClick(PE().Router(key), "LeftButton", true)
    stub.SecureClick(PE().Router(key), "LeftButton", false)
    stub.CastSpell = nil
    return cast
end

local function routerAttr(key, name) return PE().Router(key):GetAttribute(name) end


T.test("padextra: off by default, nothing bound and the shoulders stay as the game has them", function()
    setup({ extra = false })
    T.falsy(PE().On())
    for _, k in ipairs({ "PADLSTICK", "PADRSTICK", "PADLSHOULDER", "PADRSHOULDER" }) do T.eq(stub.overrides[k], nil, k) end
    T.eq(cvars.GamePadEmulateCtrl, "PADLSHOULDER")
    T.falsy(PE().Row("top") and PE().Row("top"):IsShown())
    T.truthy(stub.actionbars.PadBars.Mark("left"):IsShown(), "the targeting markers show")
    done()
end)

T.test("padextra: a trigger held puts L3 and R3 on their routers, LB and RB and their markers stay the game's", function()
    setup()
    T.truthy(PE().On())
    stub.keysDown.PADLTRIGGER = true
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3")
    T.eq(stub.overrides.PADRSTICK.click, PE().ROUTER .. "R3")
    stub.keysDown.PADLTRIGGER = nil
    PE().Sync()
    T.eq(stub.overrides.PADLSHOULDER, nil)
    T.eq(stub.overrides.PADRSHOULDER, nil)
    T.truthy(stub.actionbars.PadBars.Mark("left"):IsShown(), "LB still targets")
    T.eq(cvars.GamePadEmulateCtrl, "PADLSHOULDER", "LB stays Ctrl")
    done()
end)

T.test("padextra: with no trigger out of a fight the sticks are the game's own (autorun, ping wheel), a fight puts them on the routers", function()
    setup()
    T.eq(stub.overrides.PADLSTICK, nil, "L3 autoruns")
    T.eq(stub.overrides.PADRSTICK, nil, "R3 opens the ping wheel")
    T.eq(PE().Bound("L3"), "game")
    stub.EnterCombat()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3", "nothing can move it once the fight is on")
    T.eq(stub.overrides.PADRSTICK.click, PE().ROUTER .. "R3")
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3", "stays in the fight")
    stub.LeaveCombat()
    T.eq(stub.overrides.PADLSTICK, nil, "the game's again after")
    -- An action put on the no-trigger L3 keeps it on the router.
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3")
    T.eq(stub.overrides.PADRSTICK, nil, "R3 untouched")
    PE().Put("top", "R3", nil)
    PE().Sync()
    T.eq(stub.overrides.PADRSTICK.click, PE().ROUTER .. "R3", "emptied is changed too")
    done()
end)

T.test("padextra: out of a fight the game keeps the sticks while it uses them: its own windows, its menu wheel, LB held", function()
    setup()
    -- Both no-trigger sticks hold the player's own actions, so they'd be on the routers.
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    PE().Put("top", "R3", { kind = "spell", id = 101 })
    PE().Sync()
    T.eq(PE().Bound("R3"), "router")
    -- The game's Professions window has the D-pad: R3 sets how many to make there.
    local m = _G.GamepadMode.FrameControlsManager
    local professions = CreateFrame("Frame", "ProfessionsFrame", UIParent)
    m.isUIFocused = true
    function m:GetActiveFrame() return professions end
    PE().Sync()
    T.eq(PE().Bound("R3"), "game", "R3 is the window's")
    T.eq(PE().Bound("L3"), "game")
    T.eq(stub.overrides.PADRSTICK, nil, "nothing of ours on it")
    -- One of Daylight UI's own windows instead: no use of the sticks there.
    local mine = CreateFrame("Frame", nil, UIParent)
    DaylightUI.Pad.Follow(mine)
    function m:GetActiveFrame() return mine end
    PE().Sync()
    T.eq(PE().Bound("R3"), "router", "Daylight UI's windows leave the extras alone")
    m.isUIFocused = false
    -- The game's menu wheel: R3 cancels a pick.
    _G.GamepadRadial = CreateFrame("Frame", "GamepadRadial", UIParent)
    PE().Sync()
    T.eq(PE().Bound("R3"), "game", "on the menu wheel")
    _G.GamepadRadial:Hide()
    PE().Sync()
    T.eq(PE().Bound("R3"), "router", "back once it closes")
    -- LB held: L3 and R3 move the camera.
    stub.keysDown.PADLSHOULDER = true
    PE().Sync()
    T.eq(PE().Bound("L3"), "game", "LB held")
    -- A fight: the routers, as before.
    stub.EnterCombat()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3", "a fight keeps them on the routers")
    stub.LeaveCombat()
    stub.keysDown.PADLSHOULDER = nil
    PE().Sync()
    T.eq(PE().Bound("L3"), "router")
    _G.GamepadRadial = nil
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    done()
end)

T.test("padextra: each key presses its own set's action, the triggers picking the set, in a fight too", function()
    setup()
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    PE().Put("left", "L3", { kind = "spell", id = 101 })
    PE().Put("right", "L3", { kind = "spell", id = 102 })
    PE().Put("bottom", "L3", { kind = "spell", id = 103 })
    PE().Put("left", "R3", { kind = "spell", id = 301 })
    PE().Put("bottom", "R3", { kind = "spell", id = 402 })
    stub.RunTimers()
    stub.EnterCombat()
    T.eq(press("L3"), 100, "no trigger: the set with none")
    T.eq(press("L3", true), 101, "LT")
    T.eq(press("L3", false, true), 102, "RT")
    T.eq(press("L3", true, true), 103, "LT+RT")
    T.eq(press("R3", true), 301)
    T.eq(press("R3", true, true), 402)
    T.eq(press("R3", false, true), nil, "nothing on RT's R3")
    done()
end)

T.test("padextra: in a fight with no trigger R3 pings and L3 does nothing (autorun has no command)", function()
    setup()
    press("R3")
    T.eq(routerAttr("R3", "type"), "macro")
    T.eq(routerAttr("R3", "macrotext"), "/ping")
    press("L3")
    T.eq(routerAttr("L3", "type"), nil, "no command for autorun")
    T.eq(press("R3", true), nil, "LT's R3 starts empty")
    done()
end)

T.test("padextra: a default can be replaced or emptied, and Reset brings it back", function()
    setup()
    PE().Put("top", "R3", { kind = "spell", id = 55 })
    stub.RunTimers()
    T.eq(press("R3"), 55)
    PE().Put("top", "R3", nil)
    stub.RunTimers()
    press("R3")
    T.eq(routerAttr("R3", "type"), nil, "emptied")
    PE().Reset()
    stub.RunTimers()
    press("R3")
    T.eq(routerAttr("R3", "macrotext"), "/ping")
    done()
end)

T.test("padextra: a stick the game treats as a modifier is freed while on and given back after", function()
    local DUI = setup({ alt = "PADRSTICK" })
    T.eq(cvars.GamePadEmulateAlt, "none")
    T.eq(cvars.GamePadEmulateCtrl, "PADLSHOULDER", "the shoulder is left alone")
    DUI:Set("ActionBars", "padBars.extra", false)
    stub.RunTimers()
    T.eq(cvars.GamePadEmulateAlt, "PADRSTICK")
    T.eq(stub.overrides.PADLSTICK, nil)
    done()
end)

T.test("padextra: actions are kept per talent set", function()
    local DUI = setup()
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    local was = DUI.DB.SpecGroup
    DUI.DB.SpecGroup = function() return 2 end
    T.eq(PE().Get("top", "L3").kind, "game", "the default on the other talent set")
    PE().Put("top", "L3", { kind = "spell", id = 900 })
    DUI.DB.SpecGroup = was
    T.eq(PE().Get("top", "L3").id, 100)
    done()
end)

T.test("padextra: an item and a macro become the router's own action", function()
    setup()
    PE().Put("top", "L3", { kind = "item", id = 5512 })
    PE().Put("top", "R3", { kind = "macro", name = "Mount" })
    stub.RunTimers()
    press("L3")
    T.eq(routerAttr("L3", "type"), "item")
    T.eq(routerAttr("L3", "item"), "item:5512")
    press("R3")
    T.eq(routerAttr("R3", "type"), "macro")
    T.eq(routerAttr("R3", "macro"), "Mount")
    T.eq(routerAttr("R3", "macrotext"), nil)
    done()
end)

T.test("padextra: every set shows L3 left of its D-pad's up and R3 right of its face buttons' up", function()
    setup()
    for _, set in ipairs({ "top", "left", "right", "bottom" }) do
        local row = PE().Row(set)
        T.truthy(row and row:IsShown(), set)
        T.eq(#row.spots, 2, set)
        local PB = stub.actionbars.PadBars
        local p, rel, to = row.spots[1]:GetPoint(1)
        T.eq(p, "TOPRIGHT", set); T.eq(rel, PB.Copy(set, 2), set); T.eq(to, "TOPLEFT", set)
        p, rel, to = row.spots[2]:GetPoint(1)
        T.eq(p, "TOPLEFT", set); T.eq(rel, PB.Copy(set, 6), set); T.eq(to, "TOPRIGHT", set)
        T.truthy(row.spots[1]:GetWidth() < PB.Copy(set, 2):GetWidth(), "smaller than the button")
    end
    done()
end)

T.test("padextra: a set in one row has L3 at its left end and R3 at its right end", function()
    local DUI = setup()
    local PB = stub.actionbars.PadBars
    DUI:Set("ActionBars", "padBars.sets.left.shape", "row")
    stub.RunTimers()
    local row = PE().Row("left")
    local p, rel, to = row.spots[1]:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(rel, PB.Copy("left", 1)); T.eq(to, "LEFT")
    p, rel, to = row.spots[2]:GetPoint(1)
    T.eq(p, "LEFT"); T.eq(rel, PB.Copy("left", 8)); T.eq(to, "RIGHT")
    p, rel = PE().Row("top").spots[1]:GetPoint(1)
    T.eq(rel, PB.Copy("top", 2), "the other sets keep the cross places")
    DUI:Set("ActionBars", "padBars.sets.left.shape", "cross")
    stub.RunTimers()
    p, rel = row.spots[1]:GetPoint(1)
    T.eq(rel, PB.Copy("left", 2), "back beside the D-pad's up")
    done()
end)

T.test("padextra: the bind prompt puts the spell on L3 or R3 of the set the triggers pick, LB and RB still page", function()
    local DUI = setup()
    _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 200 end }
    _G.GamepadMainActionBarFrame = _G.GamepadMainActionBarFrame or { PageUnit = { PageTracker = { currentPage = 1 } } }
    local Pad = DUI.Pad
    local f = DUI.Win.New({ name = "PadExtraBind", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    T.eq(stub.overrides.PADLSTICK.click, Pad.BIND_BUTTON .. "L3")
    stub.PressKey("PADLSTICK")
    T.eq(PE().Get("top", "L3").id, 585)
    T.falsy(Pad.prompt)
    stub.RunTimers()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3", "L3 back on its router after the prompt")
    T.truthy(Pad.BindAction({ name = "Heal", pickup = function() C_Spell.PickupSpell(2050) end }))
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PADRSTICK")
    stub.keysDown.PADLTRIGGER = nil
    T.eq(PE().Get("left", "R3").id, 2050)
    T.falsy(Pad.prompt)
    T.truthy(Pad.BindAction({ name = "Heal", pickup = function() C_Spell.PickupSpell(2050) end }))
    stub.PressKey("PADRSHOULDER")
    T.truthy(Pad.prompt, "RB still pages in the prompt")
    Pad.EndBind()
    -- Select, then L3: the top set's L3 emptied (not back to autorun).
    T.truthy(Pad.BindAction({ name = "Heal", pickup = function() C_Spell.PickupSpell(2050) end }))
    stub.PressKey("PADBACK")
    stub.PressKey("PADLSTICK")
    T.isnil(PE().Get("top", "L3"), "emptied")
    T.falsy(Pad.prompt)
    T.isnil(stub.cursor)
    T.eq(PE().Get("left", "R3").id, 2050, "the others untouched")
    _G.C_GamepadUI = nil
    done()
end)

T.test("padextra: mounts, toys and pets from the collections go on as their own actions", function()
    setup()
    local savedJ, savedToy, savedP = _G.C_MountJournal, _G.PlayerHasToy, _G.C_PetJournal
    _G.C_MountJournal = { GetMountInfoByID = function(id) if id == 7 then return "Horse", 458 end end }
    _G.PlayerHasToy = function(id) return id == 6000 end
    _G.C_PetJournal = { GetPetInfoByPetID = function() return 1, nil, 1, 0, 0, 0, false, "Mouse", 12345 end }
    stub.cursor = { "mount", 7 }
    T.deq(PE().FromCursor(), { kind = "spell", id = 458 }, "a mount is its spell")
    stub.cursor = { "mount", PE().RANDOM_MOUNT }
    T.deq(PE().FromCursor(), { kind = "spell", id = PE().RANDOM_MOUNT_SPELL }, "random favorite")
    stub.cursor = { "item", 6000 }
    T.deq(PE().FromCursor(), { kind = "toy", id = 6000 }, "a toy is used from the toy box")
    stub.cursor = { "item", 5512 }
    T.eq(PE().FromCursor().kind, "item")
    stub.cursor = { "battlepet", "BattlePet-0-1" }
    local pet = PE().FromCursor()
    T.eq(pet.text, "/summonpet BattlePet-0-1"); T.eq(pet.name, "Mouse"); T.eq(pet.icon, 12345)
    stub.cursor = nil
    -- A mount is cast by name: by number it does nothing.
    _G.C_MountJournal.GetMountFromSpell = function(id) if id == 458 then return 7 end end
    local savedName = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) return ({ [458] = "Brown Horse", [100] = "Charge" })[id] end
    PE().Put("left", "R3", { kind = "spell", id = 458 })
    PE().Put("right", "R3", { kind = "spell", id = 100 })
    stub.RunTimers()
    press("R3", true)
    T.eq(routerAttr("R3", "type"), "macro")
    T.eq(routerAttr("R3", "macrotext"), "/cast Brown Horse")
    T.eq(press("R3", false, true), 100, "any other spell by number")
    C_Spell.GetSpellName = savedName
    PE().Put("top", "L3", { kind = "toy", id = 6000 })
    stub.RunTimers()
    press("L3")
    T.eq(routerAttr("L3", "type"), "toy")
    T.eq(routerAttr("L3", "toy"), 6000)
    _G.C_MountJournal, _G.PlayerHasToy, _G.C_PetJournal = savedJ, savedToy, savedP
    done()
end)

T.test("padextra: the bind prompt shows the extra buttons of the set the triggers pick, beside the crosses' up", function()
    local DUI = setup()
    _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 200 end }
    _G.GamepadMainActionBarFrame = _G.GamepadMainActionBarFrame or { PageUnit = { PageTracker = { currentPage = 1 } } }
    local Pad = DUI.Pad
    local f = DUI.Win.New({ name = "PadExtraBind2", title = "Test" })
    f:Show()
    stub.RunTimers()
    local savedTex = C_Spell.GetSpellTexture
    C_Spell.GetSpellTexture = function(id) return "spell-" .. id end
    PE().Put("left", "R3", { kind = "spell", id = 100 })
    stub.RunTimers()
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    local p = Pad.prompt
    T.truthy(p.extras.L3:IsShown() and p.extras.R3:IsShown())
    T.eq(p.extras.L3.icon:GetTexture(), PE().DEFAULTS["top.L3"].icon, "no trigger: autorun")
    stub.keysDown.PADLTRIGGER = true
    _G[Pad.BIND_BUTTON .. "LT"]:Click("LeftButton", true)
    T.eq(p.extras.R3.icon:GetTexture(), "spell-100", "LT's R3 has its spell")
    T.falsy(p.extras.L3.icon:IsShown(), "LT's L3 is empty")
    stub.keysDown.PADLTRIGGER = nil
    -- Left of the D-pad's up and right of the face buttons' up.
    local _, _, _, ux, uy = p.cells[2]:GetPoint(1)
    local _, _, _, lx, ly = p.extras.L3:GetPoint(1)
    T.truthy(lx < ux and ly == uy)
    local _, _, _, fx, fy = p.cells[6]:GetPoint(1)
    local _, _, _, rx, ry = p.extras.R3:GetPoint(1)
    T.truthy(rx > fx and ry == fy)
    Pad.EndBind()
    DUI:Set("ActionBars", "padBars.extra", false)
    stub.RunTimers()
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    T.falsy(Pad.prompt.extras.L3:IsShown(), "hidden with the extras off")
    Pad.EndBind()
    C_Spell.GetSpellTexture = savedTex
    _G.C_GamepadUI = nil
    done()
end)

T.test("padextra: the sticks' pictures follow each set's Button prompts settings", function()
    local DUI = setup()
    local function glyph(set, n) return PE().Row(set).spots[n].glyph end
    T.truthy(glyph("top", 1):IsShown(), "the set up now shows them (while held)")
    T.truthy(string.find(glyph("top", 1):GetText(), "glyph-PADLSTICK", 1, true))
    T.truthy(string.find(glyph("top", 2):GetText(), "glyph-PADRSTICK", 1, true))
    T.falsy(glyph("left", 1):IsShown(), "not while LT's set is at rest")
    DUI:Set("ActionBars", "padBars.sets.left.glyphs", "all")
    DUI:Set("ActionBars", "padBars.sets.top.glyphs", "none")
    DUI:Set("ActionBars", "padBars.sets.left.glyphCorner", "TOPLEFT")
    stub.RunTimers()
    T.truthy(glyph("left", 1):IsShown(), "always")
    T.falsy(glyph("top", 1):IsShown(), "never")
    local p, rel, to = glyph("left", 1):GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, PE().Row("left").spots[1]); T.eq(to, "TOPLEFT")
    done()
end)

T.test("padextra: each page of the controller bars (LB+RB) has its own extras; a fight keeps the page it began on", function()
    setup()
    local unit = _G.GamepadMainActionBarFrame.PageUnit
    unit.PageTracker = unit.PageTracker or {}
    local tracker = unit.PageTracker
    local function turn(n) tracker.currentPage = n; PE().Apply() end
    turn(1)
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    turn(2)
    T.eq(PE().Get("top", "L3").kind, "game", "page 2 starts as the game's")
    PE().Put("top", "L3", { kind = "spell", id = 200 })
    PE().Put("left", "R3", { kind = "spell", id = 201 })
    PE().Apply()
    T.eq(press("L3"), 200)
    T.eq(press("R3", true), 201)
    turn(1)
    T.eq(press("L3"), 100)
    T.eq(press("R3", true), nil, "page 1's LT R3 is empty")
    T.eq(PE().Get("top", "L3", 2).id, 200, "asked for by page")
    turn(2)
    stub.EnterCombat()
    tracker.currentPage = 1
    T.eq(press("L3"), 200, "in a fight the page it began on")
    stub.LeaveCombat()
    stub.RunTimers()
    PE().Apply()
    T.eq(press("L3"), 100, "after the fight, the page up now")
    PE().Reset()
    T.eq(PE().Get("top", "L3", 2).kind, "game", "Reset covers every page")
    done()
end)

-- The picture of the no-trigger set's L3.
local function spot(set, key)
    for _, f in ipairs(PE().Row(set).spots) do if f.key == key then return f end end
end

T.test("padextra: in a fight a spell's cooldown runs from the game's duration object, with no error", function()
    setup()
    stub.SpellReads()
    stub.spellCooldowns[100] = true
    local durations = {}
    C_Spell.GetSpellCooldownDuration = function(id) local d = { spell = id }; durations[#durations + 1] = d; return d end
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    stub.RunTimers()
    local cd = spot("top", "L3").cd
    T.truthy(cd.__cooldown, "out of a fight: the plain times")
    T.eq(cd.__cooldown[2], 10)
    stub.EnterCombat()
    stub.secretCooldownErrors = 0
    cd.__cooldown, cd.__duration = nil, nil
    PE().Paint()
    T.eq(stub.secretCooldownErrors, 0, "SetCooldown never gets the hidden times")
    T.truthy(cd.__duration, "the duration object instead")
    T.eq(cd.__duration.spell, 100)
    stub.spellCooldowns[100] = nil
    PE().Paint()
    T.eq(stub.secretCooldownErrors, 0)
    stub.LeaveCombat()
    C_Spell.GetSpellCooldownDuration = nil
    done()
end)

T.test("padextra: a new rank of a spell moves onto the extra buttons holding the rank below; lower ones kept on purpose stay", function()
    setup()
    stub.spells = stub.spells or {}
    stub.spells[200] = { name = "Holy Light", rank = "Rank 1" }
    stub.spells[201] = { name = "Holy Light", rank = "Rank 2" }
    stub.spells[202] = { name = "Holy Light", rank = "Rank 3" }
    local savedName = C_Spell.GetSpellName
    C_Spell.GetSpellName = function(id) local s = stub.spells[id]; return s and s.name end
    PE().Put("top", "L3", { kind = "spell", id = 201 })
    PE().Put("left", "R3", { kind = "spell", id = 201 }, 2)
    PE().Put("right", "L3", { kind = "spell", id = 200 })
    stub.RunTimers()
    T.eq(PE().RankUp(202), 2, "both rank 2s, on page 1 and page 2")
    T.eq(PE().Get("top", "L3").id, 202)
    T.eq(PE().Get("left", "R3", 2).id, 202)
    T.eq(PE().Get("right", "L3").id, 200, "rank 1 kept on purpose")
    -- Through the bars' own rank-up, as a trainer teaches it.
    PE().Put("top", "R3", { kind = "spell", id = 200 })
    stub.RunTimers()
    stub.actionbars.RankUp.Learned(201)
    stub.RunTimers()
    T.eq(PE().Get("top", "R3").id, 201, "the bars' rank-up reaches the extras too")
    C_Spell.GetSpellName = savedName
    done()
end)

T.test("padextra: a picture shows when its spell is out of range or short of power, as the bars' buttons do", function()
    setup()
    stub.SpellReads()
    local inRange, short = true, false
    local savedRange, savedExists = C_Spell.IsSpellInRange, _G.UnitExists
    C_Spell.IsSpellInRange = function() return inRange end
    _G.UnitExists = function(u) return u == "target" end
    C_Spell.IsSpellUsable = function() return not short, short end
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    stub.RunTimers()
    local f = spot("top", "L3")
    local Skin = stub.actionbars.Skin
    T.falsy(f.out)
    T.eq(f.icon:GetAlpha(), 1)
    inRange = false
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.truthy(f.out, "out of range")
    T.truthy(f.icon:GetAlpha() < 1 or f.icon:GetVertexColor() ~= 1, "and it shows")
    inRange, short = true, true
    PE().TintAll()
    T.falsy(f.out)
    T.truthy(f.noPower, "short of mana")
    T.truthy(f.icon:GetAlpha() < 1 or f.icon:GetVertexColor() ~= 1, "and it shows")
    short = false
    PE().TintAll()
    T.falsy(f.noPower)
    T.eq(f.icon:GetAlpha(), 1, "fine again")
    C_Spell.IsSpellInRange, _G.UnitExists = savedRange, savedExists
    done()
end)

T.test("padextra: one check runs for all eight pictures, and none once it's off", function()
    local DUI = setup()
    local tickers = 0
    for _, set in ipairs(PE().SETS) do
        for _, f in ipairs(PE().Row(set).spots) do
            T.eq(f.__scripts.OnUpdate, nil, "no picture runs its own")
        end
    end
    T.truthy(PE().Keys():IsShown(), "the one check runs while on")
    DUI:Set("ActionBars", "padBars.extra", false)
    stub.RunTimers()
    T.falsy(PE().Keys():IsShown(), "and stops when off")
    DUI:Set("ActionBars", "padBars.extra", true)
    stub.RunTimers()
    T.truthy(PE().Keys():IsShown(), "back on")
    done()
end)

T.test("padextra: the game's Shift, Ctrl and Alt settings are kept account-wide and given back at every logout", function()
    setup({ alt = "PADRSTICK" })
    T.eq(cvars.GamePadEmulateAlt, "none", "taken while on")
    T.deq(DaylightUIDB.padExtraEmulate, { GamePadEmulateAlt = "PADRSTICK" }, "what it was, account-wide")
    stub.FireEvent("PLAYER_LOGOUT")
    T.eq(cvars.GamePadEmulateAlt, "PADRSTICK", "given back as the session ends")
    T.eq(DaylightUIDB.padExtraEmulate, nil)
    done()
    -- The next login (or reload) takes it again while on.
    setup({ alt = "PADRSTICK" })
    T.eq(cvars.GamePadEmulateAlt, "none")
    done()
end)
