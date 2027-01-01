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
        -- A class with no class buttons (the class button test shows one).
        local unit = _G.GamepadMainActionBarFrame.PageUnit
        if not opts.classShown then
            unit.LeftClassAction:Hide()
            unit.RightClassAction:Hide()
        end
        -- The game's spell wheel, closed; protected as in the game.
        local wheel = CreateFrame("Frame", "GamepadSpellFlyout", UIParent)
        wheel.__protected = true
        wheel:Hide()
        for i, k in ipairs({ "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }) do
            stub.bindings["GAMEPADACTIONBUTTON" .. i] = { k }
        end
        controller(true)
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
        cvars = { GamePadEmulateCtrl = "PADLSHOULDER", GamePadEmulateShift = "none", GamePadEmulateAlt = opts.alt or "none",
                  GamePadStickAxisButtons = opts.axis or "0" }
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
    _G.GamepadSpellFlyout = nil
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


-- A trigger pressed or let go on the pad (its key is ours while this is on).
local function trigger(which, down)
    stub.keysDown[which == "LT" and "PADLTRIGGER" or "PADRTRIGGER"] = down or nil
    stub.SecureClick(_G["DaylightUIPadTrigger" .. which], "LeftButton", down)
end

local function gameButton(bar, i)
    return _G.GamepadMainActionBarFrame.PageUnit.actionBars[bar].actionButtons[i]:GetName()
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

T.test("padextra: the triggers are taken: one held puts its set's D-pad and face buttons on that set's own buttons, and a stick on its router once that set has something there; LB and RB stay the game's", function()
    setup()
    T.truthy(PE().On())
    T.truthy(PE().Taken(), "the triggers are ours")
    T.eq(stub.overrides.PADLTRIGGER.click, "DaylightUIPadTriggerLT")
    T.eq(stub.overrides.PADRTRIGGER.click, "DaylightUIPadTriggerRT")
    trigger("LT", true)
    local function sends(key, i)
        local pass = _G[stub.overrides[key].click]
        stub.SecureClick(pass, "LeftButton", true)
        local text = pass:GetAttribute("macrotext")
        stub.SecureClick(pass, "LeftButton", false)
        return text
    end
    T.eq(sends("PAD1"), "/click " .. gameButton("leftBar", 8) .. " LeftButton true", "LT's A")
    T.eq(sends("PADDLEFT"), "/click " .. gameButton("leftBar", 1) .. " LeftButton true", "LT's D-pad left")
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3", "LT's L3 is empty: it does nothing (autorun is the no-trigger set's)")
    T.eq(stub.overrides.PADRSTICK.click, PE().ROUTER .. "R3", "LT's R3 is empty: no ping wheel")
    trigger("RT", true)
    T.eq(sends("PAD1"), "/click " .. gameButton("bottomBar", 8) .. " LeftButton true", "both: the bottom set")
    trigger("RT", false)
    PE().Put("left", "L3", { kind = "spell", id = 100 })
    PE().Put("left", "R3", { kind = "spell", id = 101 })
    PE().Apply()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3")
    T.eq(stub.overrides.PADRSTICK.click, PE().ROUTER .. "R3")
    T.eq(press("L3", true), 100)
    trigger("LT", false)
    T.eq(stub.overrides.PADLSTICK, nil, "no trigger: the game's autorun again")
    T.eq(stub.overrides.PAD1.click, PE().PASS .. "8", "A passes on to the game's button showing")
    T.eq(stub.overrides.PADLSHOULDER, nil)
    T.eq(stub.overrides.PADRSHOULDER, nil)
    T.truthy(stub.actionbars.PadBars.Mark("left"):IsShown(), "LB still targets")
    T.eq(cvars.GamepadEmulateCtrl or cvars.GamePadEmulateCtrl, "PADLSHOULDER", "LB stays Ctrl")
    done()
end)

T.test("padextra: while one of the game's wheels is up a press of the eight keys only closes it, with or without a trigger, in a fight too", function()
    setup()
    local function wheel(on)    -- the game opens and closes it from its own secure code
        stub.inSecure = (stub.inSecure or 0) + 1
        _G.GamepadSpellFlyout:SetShown(on)
        stub.inSecure = stub.inSecure - 1
    end
    trigger("LT", true)
    local pass = _G[stub.overrides.PAD2.click]
    stub.EnterCombat()
    wheel(true)
    stub.SecureClick(pass, "LeftButton", true)
    T.eq(pass:GetAttribute("macrotext"), nil, "LT's B not pressed while the auras' wheel is up")
    stub.SecureClick(pass, "LeftButton", false)
    T.eq(pass:GetAttribute("macrotext"), nil, "nor its release")
    wheel(false)
    stub.SecureClick(pass, "LeftButton", true)
    T.eq(pass:GetAttribute("macrotext"), "/click " .. gameButton("leftBar", 7) .. " LeftButton true", "closed: LT's B again")
    stub.SecureClick(pass, "LeftButton", false)
    trigger("LT", false)
    wheel(true)
    stub.SecureClick(pass, "LeftButton", true)
    T.eq(pass:GetAttribute("macrotext"), "/click " .. gameButton("leftBar", 7) .. " LeftButton false", "no trigger: B only closes it too")
    stub.SecureClick(pass, "LeftButton", false)
    wheel(false)
    stub.LeaveCombat()
    done()
end)

T.test("padextra: with no trigger the eight keys pass each press and release on to the top set's button, in a fight too", function()
    setup()
    T.eq(stub.overrides.PAD1, nil, "the game's until a trigger is used")
    trigger("RT", true)
    trigger("RT", false)
    local pass = _G[PE().PASS .. "8"]
    stub.EnterCombat()
    stub.SecureClick(pass, "LeftButton", true)
    T.eq(pass:GetAttribute("macrotext"), "/click " .. gameButton("topBar", 8) .. " LeftButton true")
    stub.SecureClick(pass, "LeftButton", false)
    T.eq(pass:GetAttribute("macrotext"), "/click " .. gameButton("topBar", 8) .. " LeftButton false", "the release to the same button")
    stub.LeaveCombat()
    done()
end)

T.test("padextra: with nothing put on them the sticks are the game's own on every set, in a fight too; something on the no-trigger L3, or emptied, puts it on its router", function()
    setup()
    T.eq(stub.overrides.PADLSTICK, nil, "L3 autoruns")
    T.eq(stub.overrides.PADRSTICK, nil, "R3 opens the ping wheel")
    PE().Put("bottom", "R3", { kind = "spell", id = 101 })
    PE().Apply()
    stub.EnterCombat()
    T.eq(stub.overrides.PADLSTICK, nil, "autorun in a fight")
    T.eq(stub.overrides.PADRSTICK, nil, "the ping wheel in a fight with no trigger")
    trigger("LT", true)
    trigger("RT", true)
    T.eq(stub.overrides.PADRSTICK.click, PE().ROUTER .. "R3", "LT+RT's R3 in a fight")
    trigger("RT", false)
    trigger("LT", false)
    T.eq(stub.overrides.PADRSTICK, nil)
    T.truthy(PE().Shown("top", "L3"), "the autorun picture stays in a fight")
    stub.LeaveCombat()
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    PE().Apply()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3")
    T.eq(stub.overrides.PADRSTICK, nil, "R3 untouched")
    PE().Put("top", "R3", nil)
    PE().Apply()
    T.eq(stub.overrides.PADRSTICK.click, PE().ROUTER .. "R3", "emptied is changed too")
    done()
end)

T.test("padextra: out of a fight the game keeps the triggers and sticks while it uses them: its own windows, its menu wheel, LB held", function()
    setup()
    PE().Put("top", "L3", { kind = "spell", id = 100 })
    PE().Apply()
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3")
    -- The game's Professions window has the D-pad: R3 sets how many to make there.
    local m = _G.GamepadMode.FrameControlsManager
    local professions = CreateFrame("Frame", "ProfessionsFrame", UIParent)
    m.isUIFocused = true
    function m:GetActiveFrame() return professions end
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK, nil, "the window's")
    T.eq(stub.overrides.PADLTRIGGER, nil, "LT steps through the game's windows")
    -- One of Daylight UI's own windows instead: no use of the sticks there.
    local mine = CreateFrame("Frame", nil, UIParent)
    DaylightUI.Pad.Follow(mine)
    function m:GetActiveFrame() return mine end
    PE().Sync()
    T.eq(stub.overrides.PADLTRIGGER, nil, "LT and RT step between windows there too (a vendor and the bags)")
    T.eq(stub.overrides.PADDLEFT, nil, "the window's D-pad")
    m.isUIFocused = false
    PE().Sync()
    trigger("LT", true)
    T.eq(stub.overrides.PADDLEFT.click, PE().PASS .. "1", "no window: LT's D-pad again")
    trigger("LT", false)
    -- The menu wheel.
    local wheel = CreateFrame("Frame", "GamepadRadial", UIParent)
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK, nil, "the wheel's")
    wheel:Hide()
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3")
    -- LB held: the game's camera.
    stub.keysDown.PADLSHOULDER = true
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK, nil)
    stub.keysDown.PADLSHOULDER = nil
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK.click, PE().ROUTER .. "L3")
    -- LB alone frees the sticks only; LB then LT (the class button's wheel) or
    -- LT then LB: the triggers and keys stay ours, so a press under the wheel
    -- can be held back.
    stub.keysDown.PADLSHOULDER = true
    PE().Sync()
    T.eq(stub.overrides.PADLSTICK, nil, "LB + L3 is the game's autorun")
    T.eq(stub.overrides.PADLTRIGGER.click, "DaylightUIPadTriggerLT", "the triggers stay ours under LB")
    trigger("LT", true)
    T.eq(stub.overrides.PAD2.click, PE().PASS .. "7", "LB then LT: LT's B ours")
    trigger("LT", false)
    stub.keysDown.PADLSHOULDER = nil
    PE().Sync()
    trigger("LT", true)
    stub.keysDown.PADLSHOULDER = true
    PE().Sync()
    T.eq(stub.overrides.PADLTRIGGER.click, "DaylightUIPadTriggerLT")
    T.eq(stub.overrides.PAD2.click, PE().PASS .. "7", "LT's B still ours")
    stub.keysDown.PADLSHOULDER = nil
    trigger("LT", false)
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

T.test("padextra: autorun and ping start on the no-trigger set only, and can be put on any extra button", function()
    setup()
    T.eq(stub.overrides.PADLSTICK, nil, "no trigger: the game's autorun")
    T.eq(stub.overrides.PADRSTICK, nil, "and its ping wheel")
    press("R3", true)
    T.eq(routerAttr("R3", "type"), nil, "LT's R3 starts empty")
    T.falsy(PE().Get("left", "L3"))
    T.truthy(PE().Put("left", "LB", PE().Command("TOGGLEAUTORUN")))
    T.truthy(PE().Put("right", "R3", PE().Command("TOGGLEPINGSYSTEM")))
    T.falsy(PE().Put("left", "RB", { kind = "bind", command = "JUMP" }) and PE().Get("left", "RB"), "only the game's commands offered")
    stub.RunTimers()
    T.eq(PE().Look(PE().Get("left", "LB")), PE().AUTORUN.icon)
    trigger("LT", true)
    T.eq(stub.overrides.PADLSHOULDER.command, "TOGGLEAUTORUN", "LT + LB: the game's autorun binding")
    trigger("LT", false)
    trigger("RT", true)
    T.eq(stub.overrides.PADRSTICK.command, "TOGGLEPINGSYSTEM", "RT + R3: the ping wheel")
    trigger("RT", false)
    stub.EnterCombat()
    trigger("LT", true)
    T.eq(stub.overrides.PADLSHOULDER.command, "TOGGLEAUTORUN", "in a fight too")
    trigger("LT", false)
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
    T.eq(stub.overrides.PADRSTICK, nil, "the game's ping wheel again")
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

T.test("padextra: every set shows L3 left of its D-pad's down and R3 right of its face buttons' down; the trigger sets LB and RB beside their up", function()
    setup()
    local PB = stub.actionbars.PadBars
    for _, set in ipairs({ "top", "left", "right", "bottom" }) do
        local row = PE().Row(set)
        T.truthy(row and row:IsShown(), set)
        T.eq(#row.spots, set == "top" and 2 or 4, set)
        local p, rel, to = row.byKey.L3:GetPoint(1)
        T.eq(p, "BOTTOMRIGHT", set); T.eq(rel, PB.Copy(set, 4), set); T.eq(to, "BOTTOMLEFT", set)
        p, rel, to = row.byKey.R3:GetPoint(1)
        T.eq(p, "BOTTOMLEFT", set); T.eq(rel, PB.Copy(set, 8), set); T.eq(to, "BOTTOMRIGHT", set)
        T.truthy(row.byKey.L3:GetWidth() < PB.Copy(set, 4):GetWidth(), "smaller than the button")
        if set == "top" then
            T.eq(row.byKey.LB, nil, "no LB or RB with no trigger: the game's")
        else
            p, rel, to = row.byKey.LB:GetPoint(1)
            T.eq(p, "TOPRIGHT", set); T.eq(rel, PB.Copy(set, 2), set); T.eq(to, "TOPLEFT", set)
            p, rel, to = row.byKey.RB:GetPoint(1)
            T.eq(p, "TOPLEFT", set); T.eq(rel, PB.Copy(set, 6), set); T.eq(to, "TOPRIGHT", set)
        end
    end
    done()
end)

T.test("padextra: a set in one row has L3 then LB past its left end, R3 then RB past its right end", function()
    local DUI = setup()
    local PB = stub.actionbars.PadBars
    DUI:Set("ActionBars", "padBars.sets.left.shape", "row")
    stub.RunTimers()
    local row = PE().Row("left")
    local p, rel, to = row.byKey.L3:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(rel, PB.Copy("left", 1)); T.eq(to, "LEFT")
    p, rel, to = row.byKey.R3:GetPoint(1)
    T.eq(p, "LEFT"); T.eq(rel, PB.Copy("left", 8)); T.eq(to, "RIGHT")
    p, rel, to = row.byKey.LB:GetPoint(1)
    T.eq(p, "RIGHT"); T.eq(rel, row.byKey.L3); T.eq(to, "LEFT")
    p, rel, to = row.byKey.RB:GetPoint(1)
    T.eq(p, "LEFT"); T.eq(rel, row.byKey.R3); T.eq(to, "RIGHT")
    p, rel = PE().Row("top").byKey.L3:GetPoint(1)
    T.eq(rel, PB.Copy("top", 4), "the other sets keep the cross places")
    DUI:Set("ActionBars", "padBars.sets.left.shape", "cross")
    stub.RunTimers()
    p, rel = row.byKey.L3:GetPoint(1)
    T.eq(rel, PB.Copy("left", 4), "back beside the D-pad's down")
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
    -- Options' Autorun > Put on a button: the game's autorun onto LT's L3; a bar
    -- button can't take it.
    T.truthy(PE().BindCommand("TOGGLEAUTORUN"))
    T.truthy(Pad.prompt.text:GetText():find("extra button", 1, true), "says to press an extra button")
    T.eq(Pad.prompt:GetFrameStrata(), "FULLSCREEN_DIALOG", "over the options window")
    stub.PressKey("PAD1")
    T.truthy(Pad.prompt, "a bar button can't take a game command")
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PADLSTICK")
    stub.keysDown.PADLTRIGGER = nil
    T.eq(PE().Get("left", "L3").command, "TOGGLEAUTORUN")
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

T.test("padextra: the bind prompt shows the extra buttons of the set the triggers pick, beside the crosses", function()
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
    T.falsy(p.extras.LB:IsShown() or p.extras.RB:IsShown(), "no trigger: LB and RB page")
    T.eq(p.extras.L3.icon:GetTexture(), PE().DEFAULTS["top.L3"].icon, "no trigger: autorun")
    stub.keysDown.PADLTRIGGER = true
    _G[Pad.BIND_BUTTON .. "LT"]:Click("LeftButton", true)
    T.eq(p.extras.R3.icon:GetTexture(), "spell-100", "LT's R3 has its spell")
    T.truthy(p.extras.L3.icon:GetTexture() ~= PE().AUTORUN.icon, "LT's L3 starts empty")
    T.truthy(p.extras.LB:IsShown() and p.extras.RB:IsShown(), "LT's LB and RB")
    stub.keysDown.PADLTRIGGER = nil
    -- LB and RB left of the D-pad's up and right of the face buttons' up, L3 and
    -- R3 the same beside their down.
    local function at(c) local _, _, _, x, y = c:GetPoint(1); return x, y end
    local ux, uy = at(p.cells[2]); local lx, ly = at(p.extras.LB)
    T.truthy(lx < ux and ly == uy)
    local fx, fy = at(p.cells[6]); local rx, ry = at(p.extras.RB)
    T.truthy(rx > fx and ry == fy)
    ux, uy = at(p.cells[4]); lx, ly = at(p.extras.L3)
    T.truthy(lx < ux and ly == uy)
    fx, fy = at(p.cells[8]); rx, ry = at(p.extras.R3)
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

T.test("padextra: LB and RB with a trigger held are that set's extra buttons once something is put there; empty or with no trigger they stay the game's", function()
    setup()
    T.falsy(PE().Put("top", "LB", { kind = "spell", id = 100 }), "no LB extra with no trigger")
    trigger("RT", true)
    T.eq(stub.overrides.PADLSHOULDER, nil, "RT's LB is empty: the game's")
    trigger("RT", false)
    T.truthy(PE().Put("right", "LB", { kind = "spell", id = 102 }))
    T.truthy(PE().Put("left", "RB", { kind = "spell", id = 103 }))
    PE().Apply()
    trigger("RT", true)
    T.eq(stub.overrides.PADLSHOULDER.click, PE().ROUTER .. "LB")
    T.eq(stub.overrides.PADRSHOULDER, nil, "RT's RB is empty")
    T.eq(press("LB", nil, true), 102)
    trigger("RT", false)
    T.eq(stub.overrides.PADLSHOULDER, nil, "no trigger: LB targets")
    stub.EnterCombat()
    trigger("LT", true)
    T.eq(stub.overrides.PADRSHOULDER.click, PE().ROUTER .. "RB", "in a fight too")
    T.eq(press("RB", true), 103)
    trigger("LT", false)
    stub.LeaveCombat()
    done()
end)

T.test("padextra: while the class has a class button, LB with LT (or RB with RT) is left to it", function()
    setup()
    local class = _G.GamepadMainActionBarFrame.PageUnit.LeftClassAction
    T.truthy(PE().Put("left", "LB", { kind = "spell", id = 102 }))
    T.truthy(PE().Put("left", "RB", { kind = "spell", id = 103 }))
    class:Show()
    PE().Apply()
    T.falsy(PE().Has("left", "LB"), "the auras' button has LB + LT")
    T.falsy(PE().Has("bottom", "LB"), "and LB + LT + RT")
    T.truthy(PE().Has("right", "LB"))
    T.truthy(PE().Has("left", "RB"))
    T.falsy(PE().Put("left", "LB", { kind = "spell", id = 104 }), "nothing more goes on it")
    T.falsy(PE().Row("left").byKey.LB:IsShown(), "its picture hidden")
    trigger("LT", true)
    T.eq(stub.overrides.PADLSHOULDER, nil, "LB + LT is the game's class button")
    T.eq(stub.overrides.PADRSHOULDER.click, PE().ROUTER .. "RB")
    trigger("LT", false)
    class:Hide()
    PE().Apply()
    trigger("LT", true)
    T.eq(stub.overrides.PADLSHOULDER.click, PE().ROUTER .. "LB", "no class button: what was put there is back")
    trigger("LT", false)
    done()
end)

T.test("padextra: with the game's class buttons off they are hidden out of a fight and LB and RB are extras with every trigger", function()
    local DUI = setup({ classShown = true })   -- a paladin: the auras' button there from the start
    local unit = _G.GamepadMainActionBarFrame.PageUnit
    local class = unit.LeftClassAction
    unit.RightClassAction:Hide()
    T.falsy(PE().Has("left", "LB"), "the auras' button has LB + LT")
    DUI:Set("ActionBars", "padBars.classButtons", false)
    stub.RunTimers()
    PE().Sync()
    T.falsy(class:IsShown(), "hidden")
    T.truthy(PE().Has("left", "LB") and PE().Has("bottom", "LB"), "LB + LT and LB + LT + RT are extras")
    T.truthy(PE().Row("left").byKey.LB:IsShown() and PE().Row("bottom").byKey.LB:IsShown(), "with their pictures")
    T.truthy(PE().Put("bottom", "LB", { kind = "spell", id = 100 }))
    PE().Apply()
    trigger("LT", true); trigger("RT", true)
    T.eq(stub.overrides.PADLSHOULDER.click, PE().ROUTER .. "LB")
    trigger("RT", false); trigger("LT", false)
    -- The game brings it back in a fight: it goes once the fight ends.
    stub.EnterCombat()
    stub.inSecure = (stub.inSecure or 0) + 1    -- the game's own code shows it
    class:Show()
    stub.inSecure = stub.inSecure - 1
    PE().Sync()
    T.truthy(class:IsShown(), "nothing moves in a fight")
    stub.LeaveCombat()
    PE().Sync()
    T.falsy(class:IsShown(), "hidden again after it")
    DUI:Set("ActionBars", "padBars.classButtons", true)
    stub.RunTimers()
    T.truthy(class:IsShown(), "back when switched on")
    T.falsy(PE().Has("bottom", "LB"))
    done()
end)

T.test("padextra: a wheel of the player's own: made, put on an extra button, filled from the bind prompt, held up and used with the right stick, in a fight too", function()
    local DUI = setup()
    _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 200 end }
    local Pad = DUI.Pad
    local f = DUI.Win.New({ name = "PadExtraWheel", title = "Test" })
    f:Show()
    stub.RunTimers()
    local id = PE().NewWheel()
    T.truthy(PE().Wheel(id))
    -- Onto LT + LB, from the options' Put on.
    T.truthy(Pad.BindAction({ action = PE().WheelAction(id), name = "Wheel" }))
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PADLSHOULDER")
    stub.keysDown.PADLTRIGGER = nil
    T.eq(PE().Get("left", "LB").kind, "wheel")
    T.falsy(Pad.prompt)
    -- A spell's Bind: hold LT + LB, the wheel comes up over LT's LB, the right
    -- stick points up and right, let go: Smite in the top right place.
    stub.RunTimers()
    local wheel = _G.DaylightUIPadCustomWheel
    local function aim(x, y)
        for _, c in ipairs({ wheel:GetChildren() }) do
            local fn = c.GetScript and c:GetScript("OnGamePadStick")
            if fn then return fn(c, "Camera", x, y) end
        end
    end
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    stub.keysDown.PADLTRIGGER = true
    stub.KeyDown("PADLSHOULDER")
    T.truthy(wheel:IsShown(), "the wheel up while LB is held")
    T.eq(Pad.WheelFill(), id)
    T.truthy(Pad.prompt.text:GetText():find("right stick", 1, true))
    -- Over its button's middle (the stub lays out no frames: the screen's middle).
    local pt, rel, to = wheel:GetPoint(1)
    T.eq(pt, "CENTER"); T.eq(rel, UIParent); T.eq(to, "BOTTOMLEFT")
    T.eq(wheel:GetWidth(), 2 * PE().WHEEL_RADIUS + PE().WHEEL_CELL, "the game's wheels' size")
    T.eq(aim(0.7, 0.7), false, "the stick turns no camera meanwhile")
    stub.KeyUp("PADLSHOULDER")
    stub.keysDown.PADLTRIGGER = nil
    T.falsy(wheel:IsShown())
    T.falsy(Pad.prompt)
    T.eq(PE().WheelSlot(id, 2).id, 585, "the top right place")
    -- The stick in the middle: the wheel stays up; a tilt let go puts it on.
    T.truthy(Pad.BindAction({ name = "Heal", pickup = function() C_Spell.PickupSpell(2050) end }))
    stub.keysDown.PADLTRIGGER = true
    stub.KeyDown("PADLSHOULDER")
    aim(0, 0)
    stub.KeyUp("PADLSHOULDER")
    stub.keysDown.PADLTRIGGER = nil
    T.truthy(Pad.prompt, "nothing picked: the prompt stays")
    T.truthy(wheel:IsShown(), "and the wheel")
    aim(0, -1)
    aim(0, 0)
    T.eq(PE().WheelSlot(id, 5).id, 2050, "the bottom place")
    -- Its picture: the first place's, or one picked.
    local tex = C_Spell.GetSpellTexture
    C_Spell.GetSpellTexture = function(sid) return "spell-" .. sid end
    T.eq(PE().WheelIcon(id), "spell-585")
    PE().SetWheelIcon(id, "p5")
    T.eq(PE().WheelIcon(id), PE().Look(PE().WheelSlot(id, 5)))
    PE().SetWheelIcon(id, "gear")
    T.eq(PE().WheelIcon(id), PE().WHEEL_ICONS[1].icon)
    C_Spell.GetSpellTexture = tex
    stub.RunTimers()
    f:Hide()
    stub.RunTimers()
    -- Held up in a fight: shown while LB is held; the stick up and right uses Smite.
    stub.EnterCombat()
    local router = PE().Router("LB")
    local cast
    stub.CastSpell = function(spell) cast = tonumber(spell) end
    trigger("LT", true)
    T.eq(stub.overrides.PADLSHOULDER.click, PE().ROUTER .. "LB")
    stub.SecureClick(router, "LeftButton", true)
    T.truthy(wheel:IsShown(), "up while held")
    T.eq(cast, nil, "nothing on the press")
    -- LT let go first: LB still reaches the wheel.
    trigger("LT", false)
    T.eq(stub.overrides.PADLSHOULDER.click, PE().ROUTER .. "LB", "LB stays the wheel's while it's up")
    stub.padSticks = { Camera = { 0.7, 0.7 } }
    stub.SecureClick(router, "LeftButton", false)
    T.falsy(wheel:IsShown(), "gone when let go")
    T.eq(cast, 585, "the place pointed at")
    T.falsy(stub.overrides.PADLSHOULDER and stub.overrides.PADLSHOULDER.click == PE().ROUTER .. "LB", "LB the game's again with no trigger")
    -- Let go with the stick in the middle: the wheel stays up, as the game's do,
    -- with the stick's tilts on keys; a tilt let go uses the place last pointed at.
    cast = nil
    stub.padSticks = { Camera = { 0.1, -0.1 } }
    trigger("LT", true)
    stub.SecureClick(router, "LeftButton", true)
    stub.SecureClick(router, "LeftButton", false)
    T.eq(cast, nil, "nothing picked")
    T.truthy(wheel:IsShown(), "still up")
    T.eq(stub.overrides.PADRSTICKDOWN.click, PE().WHEEL_DIR_BUTTON .. "DOWN")
    local downDir, rightDir = _G[PE().WHEEL_DIR_BUTTON .. "DOWN"], _G[PE().WHEEL_DIR_BUTTON .. "RIGHT"]
    stub.padSticks = { Camera = { 0.6, -0.8 } }
    stub.SecureClick(downDir, "LeftButton", true)
    stub.SecureClick(rightDir, "LeftButton", true)
    stub.padSticks = { Camera = { 0.1, -0.9 } }
    stub.SecureClick(rightDir, "LeftButton", false)
    T.eq(cast, nil, "a tilt still held")
    T.truthy(wheel:IsShown())
    stub.padSticks = { Camera = { 0, -0.2 } }
    stub.SecureClick(downDir, "LeftButton", false)
    T.eq(cast, 2050, "back in the middle: the bottom place, last pointed at")
    T.falsy(wheel:IsShown())
    T.falsy(stub.overrides.PADRSTICKDOWN, "the stick's keys freed")
    -- Pressed again while up: put away, nothing used.
    cast = nil
    stub.padSticks = { Camera = { 0, 0 } }
    stub.SecureClick(router, "LeftButton", true)
    stub.SecureClick(router, "LeftButton", false)
    T.truthy(wheel:IsShown())
    stub.SecureClick(router, "LeftButton", true)
    T.falsy(wheel:IsShown(), "pressed again: away")
    stub.padSticks = { Camera = { 0, -1 } }
    stub.SecureClick(router, "LeftButton", false)
    T.eq(cast, nil, "and its release does nothing")
    -- Held and let go pointing: used on the release.
    stub.SecureClick(router, "LeftButton", true)
    stub.SecureClick(router, "LeftButton", false)
    T.eq(cast, 2050, "down: the bottom place")
    trigger("LT", false)
    stub.CastSpell, stub.padSticks = nil, nil
    -- A normal extra button after a wheel acts on the press again.
    stub.LeaveCombat()
    PE().Put("left", "RB", { kind = "spell", id = 77 })
    stub.RunTimers()
    T.eq(press("RB", true), 77)
    T.eq(PE().WheelPick(0, 1), 1)
    T.eq(PE().WheelPick(-1, 0), 7)
    -- Removed: off the button too.
    T.truthy(PE().RemoveWheel(id))
    T.eq(PE().Get("left", "LB"), nil)
    done()
end)

T.test("padextra: in the bind prompt LB and RB with a trigger held put the spell on that set's LB or RB, and never turn the page", function()
    local DUI = setup()
    _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 200 end }
    _G.GamepadMainActionBarFrame = _G.GamepadMainActionBarFrame or { PageUnit = { PageTracker = { currentPage = 1 } } }
    local Pad = DUI.Pad
    local f = DUI.Win.New({ name = "PadExtraBind3", title = "Test" })
    f:Show()
    stub.RunTimers()
    T.truthy(Pad.BindAction({ name = "Smite", pickup = function() C_Spell.PickupSpell(585) end }))
    stub.PressKey("PADRSHOULDER")
    T.truthy(Pad.prompt, "no trigger: RB does nothing")
    T.truthy(string.find(Pad.prompt.page:GetText(), "1", 1, true), "the page stays the one up")
    stub.keysDown.PADRTRIGGER = true
    stub.PressKey("PADLSHOULDER")
    stub.keysDown.PADRTRIGGER = nil
    T.falsy(Pad.prompt)
    T.eq(PE().Get("right", "LB", 1).id, 585, "RT's LB on the page up")
    stub.RunTimers()
    _G.C_GamepadUI = nil
    done()
end)

T.test("padextra: the pictures show the cooldown's countdown numbers as the controller bars' buttons do", function()
    local DUI = setup()
    local f = PE().Row("top").byKey.L3
    T.falsy(f.cd.__hideNumbers, "numbers shown")
    local fs = f.cd:GetCountdownFontString()
    local _, size = fs:GetFont()
    T.truthy(type(size) == "number" and size >= PE().MIN_NUMBERS, "sized for the smaller picture")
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
    local w = PE().NewWheel()
    PE().PutWheel(w, 3, { kind = "spell", id = 201 })
    stub.RunTimers()
    T.eq(PE().RankUp(202), 3, "both rank 2s, on page 1 and page 2, and the wheel's")
    T.eq(PE().WheelSlot(w, 3).id, 202, "a wheel's place moves up too")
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


T.test("padextra: the sticks' tilts are keys only while the player has a wheel, and nothing errors at login", function()
    local DUI = setup()
    T.deq(stub.errors, {}, "logged in with the extras on")
    T.eq(cvars.GamePadStickAxisButtons, "0", "no wheel: left as the player has it")
    local id = PE().NewWheel(); stub.RunTimers()
    T.eq(cvars.GamePadStickAxisButtons, "1", "a wheel: the tilts are keys")
    T.eq(DaylightUIDB.padExtraEmulate.GamePadStickAxisButtons, "0", "what it was, kept")
    PE().RemoveWheel(id); stub.RunTimers()
    T.eq(cvars.GamePadStickAxisButtons, "0", "the last wheel gone: given back")
    T.isnil(DaylightUIDB.padExtraEmulate, "nothing left kept")
    PE().NewWheel(); stub.RunTimers()
    T.eq(cvars.GamePadStickAxisButtons, "1")
    DUI:Set("ActionBars", "padBars.extra", false); stub.RunTimers()
    T.eq(cvars.GamePadStickAxisButtons, "0", "the extras off: given back, the wheel kept")
    DUI:Set("ActionBars", "padBars.extra", true); stub.RunTimers()
    T.eq(cvars.GamePadStickAxisButtons, "1", "on again with its wheel")
    -- A player who has it on already: nothing to keep or give back.
    cvars.GamePadStickAxisButtons = "1"; DaylightUIDB.padExtraEmulate = nil
    DUI:Set("ActionBars", "padBars.extra", false); stub.RunTimers()
    T.eq(cvars.GamePadStickAxisButtons, "1", "theirs, left on")
    T.deq(stub.errors, {})
    done()
end)

T.test("padextra: the game's own wheels (blessings) keep the stick's tilts while they are up, so a tilt doesn't close them", function()
    setup()
    PE().NewWheel(); stub.RunTimers()
    T.eq(cvars.GamePadStickAxisButtons, "1", "a wheel of the player's: the tilts are keys")
    GamepadSpellFlyout:Show()
    T.eq(cvars.GamePadStickAxisButtons, "0", "the game's wheel up: a tilt is no press that closes it")
    GamepadSpellFlyout:Hide()
    T.eq(cvars.GamePadStickAxisButtons, "1", "closed: the tilts are keys again")
    -- In a fight only when the game lets it change then. The game itself shows
    -- its wheel there (inSecure: as from the game's own code).
    stub.combat = true
    stub.inSecure = (stub.inSecure or 0) + 1
    local savedCVar = _G.C_CVar
    _G.C_CVar = { GetCVarInfo = function() return "1", "0", false, false, false, true end }
    GamepadSpellFlyout:Show()
    T.eq(cvars.GamePadStickAxisButtons, "1", "locked in a fight: left alone")
    GamepadSpellFlyout:Hide()
    _G.C_CVar = { GetCVarInfo = function() return "1", "0", false, false, false, false end }
    GamepadSpellFlyout:Show()
    T.eq(cvars.GamePadStickAxisButtons, "0", "free in a fight: changed there too")
    GamepadSpellFlyout:Hide()
    T.eq(cvars.GamePadStickAxisButtons, "1")
    stub.inSecure = stub.inSecure - 1
    _G.C_CVar = savedCVar
    stub.combat = false
    T.deq(stub.errors, {})
    done()
end)

T.test("padextra: the Wheels page makes wheels, each with its own button to put it on an extra button", function()
    local DUI = setup()
    _G.C_GamepadUI = { GetFirstGamepadActionStorageSlotIndex = function() return 200 end }
    DUI.OptionsPanel.Show("ActionBars.controllerwheels")
    stub.RunTimers()
    local function row(text)
        local hit
        local function label(f)
            for _, r in ipairs({ f:GetRegions() }) do
                if r.GetText and r:IsVisible() and stub.Text(r) == text then return true end
            end
        end
        local function find(f, depth)
            if hit or depth > 14 then return end
            if f.control and f:IsVisible() and label(f) then hit = f; return end
            for _, c in ipairs({ f:GetChildren() }) do find(c, depth + 1) end
        end
        find(UIParent, 0)
        return hit
    end
    local function says(r)
        local c = r.control
        if c.text and c.text.GetText then return stub.Text(c.text) end
        for _, g in ipairs({ c:GetRegions() }) do
            if g.GetText and g:IsVisible() then return stub.Text(g) end
        end
    end
    local new = row("New wheel")
    T.truthy(new, "New wheel shown")
    T.falsy(row("Wheel 1"), "no wheel yet")
    new.control:Click()
    stub.RunTimers()
    T.eq(#PE().Wheels(), 1, "a wheel made")
    local one = row("Wheel 1")
    T.truthy(one, "its own row")
    T.eq(says(one), "Put on a button", "not on a button yet")
    new.control:Click()
    stub.RunTimers()
    T.truthy(row("Wheel 2"), "a second one")
    -- Its button: the bind prompt for an extra button; LT + LB.
    one.control:Click()
    stub.RunTimers()
    local Pad = DUI.Pad
    T.truthy(Pad.prompt, "the bind prompt")
    stub.keysDown.PADLTRIGGER = true
    stub.PressKey("PADLSHOULDER")
    stub.keysDown.PADLTRIGGER = nil
    T.eq(PE().Get("left", "LB").kind, "wheel")
    T.eq(PE().WheelPlace(PE().Wheels()[1].id), "LT + LB")
    DUI.Fire("OptionsChanged")
    stub.RunTimers()
    T.eq(says(row("Wheel 1")), "LT + LB", "the row says where it is")
    done()
end)

T.test("padextra: a wheel of the player's own always shows its empty places, even with the game's wheels' hidden", function()
    local DUI = setup()
    local savedTex = C_Spell.GetSpellTexture
    C_Spell.GetSpellTexture = function(id) return "spell-" .. id end
    local w = PE().NewWheel()
    PE().PutWheel(w, 1, { kind = "spell", id = 100 })
    DUI:Set("ActionBars", "padHud.wheelEmpty", 0)
    stub.RunTimers()
    T.truthy(PE().WheelOpen(w, "top", "L3"))
    local cells = _G.DaylightUIPadCustomWheel.cells
    T.eq(cells[1]:GetAlpha(), 1, "a filled place")
    for i = 2, 8 do
        T.truthy(cells[i]:IsShown(), "empty place " .. i .. " shown")
        T.near(cells[i]:GetAlpha(), PE().WHEEL_EMPTY, 1e-6)
    end
    T.deq(stub.errors, {})
    C_Spell.GetSpellTexture = savedTex
    done()
end)

T.test("padextra: a wheel's places show how many of an item are in the bags and their cooldowns, kept up to date while it is up", function()
    setup()
    stub.SpellReads()
    stub.BagReads()
    stub.bagItems[5350] = 12      -- Conjured Water
    stub.bagItems[118] = 1        -- one potion: no number, as on the bars
    stub.spellCooldowns[100] = true
    local w = PE().NewWheel()
    PE().PutWheel(w, 1, { kind = "item", id = 5350 })
    PE().PutWheel(w, 2, { kind = "item", id = 118 })
    PE().PutWheel(w, 3, { kind = "spell", id = 100 })
    stub.RunTimers()
    T.truthy(PE().WheelOpen(w, "top", "L3"))
    local wheel = _G.DaylightUIPadCustomWheel
    local cells = wheel.cells
    T.eq(cells[1].Count:GetText(), "12", "the water's count")
    T.eq(cells[2].Count:GetText(), "", "one potion: no number")
    T.eq(cells[4].Count:GetText(), "", "an empty place: none")
    T.truthy(cells[3].cooldown.__cooldown, "the spell's cooldown")
    T.falsy(cells[1].cooldown.__cooldown, "the water ready")
    -- Drinking one: the potion's cooldown starts and the count drops, the place
    -- pointed at stays.
    for _, c in ipairs({ wheel:GetChildren() }) do
        local fn = c.GetScript and c:GetScript("OnGamePadStick")
        if fn then fn(c, "Camera", 1, 0) end
    end
    T.eq(wheel.pick, 3)
    stub.bagItems[5350] = 11
    stub.itemCooldowns[5350] = { GetTime(), 30 }
    stub.FireEvent("BAG_UPDATE_DELAYED")
    stub.FireEvent("BAG_UPDATE_COOLDOWN")
    T.eq(cells[1].Count:GetText(), "11")
    T.truthy(cells[1].cooldown.__cooldown, "the water's cooldown")
    T.eq(cells[1].cooldown.__cooldown[2], 30)
    T.eq(wheel.pick, 3, "still pointed at")
    T.eq(#stub.errors, 0)
    PE().WheelClose()
    done()
end)

T.test("padextra: the Wheels page has the wheels' look, which changes only the wheels", function()
    local DUI = setup()
    local page
    for _, p in ipairs(stub.actionbars.OPTIONS.pages) do if p.id == "controllerwheels" then page = p end end
    local card
    for _, g in ipairs(page.groups) do if g.label == "Wheel look" then card = g end end
    T.truthy(card, "a Wheel look card")
    local rows = {}
    for _, it in ipairs(card.items) do rows[it.label] = it end
    T.truthy(rows["Empty places"] and rows["Button shape"] and rows["Border thickness"], "its rows")
    T.falsy(rows["Keybind color"], "no keybind rows: wheel buttons have none")
    T.truthy(rows["Stack count size"] and rows["Stack count color"], "the item counts' rows")
    DUI:Set("ActionBars", "look.shape", "square")
    T.eq(rows["Button shape"].get(), "circle", "round until changed")
    rows["Button shape"].set("diamond")
    T.eq(DUI:Get("ActionBars", "barLooks.padWheel.shape"), "diamond")
    T.eq(DUI:Get("ActionBars", "look.shape"), "square", "the bars untouched")
    rows["Border thickness"].set(DUI:Get("ActionBars", "look.border"))
    T.eq(DUI:Get("ActionBars", "barLooks.padWheel.border"), nil, "same as All bars: follows them")
    rows["Reset the wheel look"].func()
    T.eq(rows["Button shape"].get(), "circle")
    done()
end)
