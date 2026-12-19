local stub = require("stub")
local Fake = require("fake_padbars")

local ABW = require("abworld")

-- These are about the game's own controller bars: Daylight UI's own are off
-- (tests/test_padbars.lua has those).
local function world() ABW.newWorld({ ab = { padBars = { enabled = false } } }) end

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function setup(on)
    local main
    local DUI = stub.Load({ actionbars = true, before = function()
        world()
        main = Fake.Install()
        controller(on)
    end })
    stub.RunTimers()
    return DUI, main
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
end

local function Skin() return stub.actionbars.Skin end

T.test("padskin: a mouse player's game bars aren't touched", function()
    local DUI, main = setup(false)
    local b = main.PageUnit.actionBars.topBar.actionButtons[1]
    T.falsy(Skin().IsSkinned(b))
    T.eq(b:GetNormalTexture().__atlas, "gamepad-actionbar-squareslot-border-normal", "the game's art stays")
    done()
end)

T.test("padskin: every button of the game's bars wears the look, none moved or rebuilt", function()
    local DUI, main = setup(true)
    for _, bar in pairs(main.PageUnit.actionBars) do
        for i, b in ipairs(bar.actionButtons) do
            T.truthy(Skin().IsSkinned(b))
            T.eq(b:GetParent(), bar, "still the game's bar's")
            T.eq(b:GetNormalTexture():GetAlpha(), 0, "its border art is gone")
        end
        T.eq(bar.BackgroundFocus.__atlas, nil, "no gold haze behind the bar in focus")
    end
    T.eq(main.PageUnit.actionBars.stanceBar.BackgroundWatermark.__atlas, nil, "no wings behind the stance bar")
    T.truthy(Skin().IsSkinned(main.PageUnit.LeftClassAction), "a class's flyout button too")
    done()
end)

T.test("padskin: no range dot, which the font draws as a box; the icon fades instead", function()
    local DUI, main = setup(true)
    local b = main.PageUnit.actionBars.topBar.actionButtons[5]
    b.RangeIndicator:Show()
    T.eq(b.RangeIndicator:GetAlpha(), 0)
    done()
end)

T.test("padskin: the game's bars in the Daylight UI look take Button shapes too", function()
    local DUI, main = setup(true)
    local bar = main.PageUnit.actionBars.topBar
    DUI:Set("ActionBars", "padShape", "diamond")
    stub.RunTimers()
    T.eq(Skin().GetParts(bar.actionButtons[1]).shape, "diamond", "a D-pad button")
    T.eq(Skin().GetParts(bar.actionButtons[5]).shape, "diamond", "a face button")
    DUI:Set("ActionBars", "padShape", "square")
    stub.RunTimers()
    T.falsy(Skin().GetParts(bar.actionButtons[5]).shape, "a face button made square")
    done()
end)

T.test("padskin: the D-pad side is square, the face buttons round, as the game has them", function()
    local DUI, main = setup(true)
    local bar = main.PageUnit.actionBars.topBar
    T.falsy(Skin().GetParts(bar.actionButtons[1]).shape, "a D-pad button")
    T.eq(Skin().GetParts(bar.actionButtons[5]).shape, "circle", "a face button")
    done()
end)

T.test("padskin: a press keeps the look though the game writes its art again", function()
    local DUI, main = setup(true)
    local b = main.PageUnit.actionBars.topBar.actionButtons[5]
    local swipe = b.cooldown.__swipeTexture
    local pushed = b:GetPushedTexture().__color
    T.truthy(pushed, "our pressed color")
    b:ApplyPressedStyle(true)
    T.eq(b:GetNormalTexture():GetAlpha(), 0)
    T.eq(b:GetPushedTexture().__atlas, nil, "the game's pressed border isn't left on")
    T.truthy(b:GetPushedTexture().__color)
    T.eq(b:GetCheckedTexture().__atlas, nil)
    T.eq(b:GetHighlightTexture().__atlas, nil)
    T.eq(b.cooldown.__swipeTexture, swipe, "the look's sweep, not the game's")
    T.eq(Skin().GetParts(b).press:GetAlpha(), 1, "our pressed look shows")
    b:ApplyPressedStyle(false)
    T.eq(Skin().GetParts(b).press:GetAlpha(), 0)
    done()
end)

T.test("padskin: a bar in focus grows the game's way and keeps the look", function()
    local DUI, main = setup(true)
    local bar = main.PageUnit.actionBars.leftBar
    GamepadActionBarStyleUtil.ApplyExpandedActionBarStyle(bar)
    local b = bar.actionButtons[1]
    T.eq(b:GetWidth(), 40, "the game's size")
    T.eq(b:GetNormalTexture():GetAlpha(), 0)
    local icon = b.icon
    local p = b:GetCheckedTexture().__points
    T.eq(#p, 1); T.eq(p[1][1], "ALL"); T.eq(p[1][2], icon, "the checked wash stays on the icon")
    GamepadActionBarStyleUtil.ApplyCollapsedActionBarStyle(bar)
    T.eq(b:GetWidth(), 32)
    done()
end)

T.test("padskin: an empty slot still shows where it is, a special one is full", function()
    local DUI, main = setup(true)
    local top = main.PageUnit.actionBars.topBar
    T.truthy(Skin().GetParts(top.actionButtons[2]).back:GetAlpha() > 0, "the cross keeps its shape")
    local jump = top.actionButtons[8]
    jump.SpecialActionIcon:Show()
    Skin().UpdateEmpty(jump, true)
    T.eq(Skin().GetParts(jump).back:GetAlpha(), 1, "Jump isn't an empty slot")
    done()
end)

T.test("padskin: buttons keep no keybind text of ours: the game's button picture says it", function()
    local DUI, main = setup(true)
    local b = main.PageUnit.actionBars.topBar.actionButtons[1]
    b.HotKey:SetText("LT")
    Skin().UpdateKey(b)
    T.eq(Skin().GetParts(b).key:GetText() or "", "")
    done()
end)

T.test("padskin: switched on in a fight it waits for the fight's end", function()
    local DUI = stub.Load({ actionbars = true, before = world })
    local main = Fake.Install()
    controller(true)
    stub.EnterCombat()
    DUI.Fire("PadChanged")
    stub.RunTimers()
    local b = main.PageUnit.actionBars.topBar.actionButtons[1]
    T.falsy(Skin().IsSkinned(b))
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(Skin().IsSkinned(b))
    done()
end)

-- A player's report: a plugin's hook on the skin's Redress errored on every
-- controller press, and the error ran on inside the game's secure click
-- (TriggerSecureClick). Redress from the pad hooks is guarded: the error is
-- reported, the game's press goes on.
T.test("padskin: a plugin's error in Redress doesn't break the game's press", function()
    local DUI, main = setup(true)
    local b = main.PageUnit.actionBars.topBar.actionButtons[5]
    hooksecurefunc(Skin(), "Redress", function() error("a plugin's bug") end)
    stub.errors = {}
    local ok, err = pcall(b.ApplyPressedStyle, b, true)
    T.truthy(ok, "the press went on: " .. tostring(err))
    local bar = main.PageUnit.actionBars.leftBar
    ok, err = pcall(GamepadActionBarStyleUtil.ApplyExpandedActionBarStyle, bar)
    T.truthy(ok, "a bar's restyle went on: " .. tostring(err))
    T.truthy(#stub.errors > 0, "the error is still reported")
    done()
end)

-- A player's report: on a face button the game's template masks the auto attack
-- flash with both its shape masks, and the skin added its own shape: the client's
-- limit of three, so a plugin's mask on it errored on every redraw.
T.test("padskin: the flash keeps only the skin's own mask, however often the look goes on", function()
    local DUI, main = setup(true)
    local PadSkin = stub.actionbars.PadSkin
    local face = main.PageUnit.actionBars.rightBar.actionButtons[6]
    local dpad = main.PageUnit.actionBars.rightBar.actionButtons[1]
    for _ = 1, 5 do PadSkin.Apply() end
    T.eq(face.Flash:GetNumMaskTextures(), 1, "the round shape's mask only")
    T.eq(face.Flash:GetMaskTexture(1), Skin().GetParts(face).shapeMask)
    T.eq(dpad.Flash:GetNumMaskTextures(), 0, "a square button's flash, like its icon, takes none")
    T.eq(face.icon:GetNumMaskTextures(), 1, "the icon's masks don't pile up either")
    local ok, err = pcall(face.Flash.AddMaskTexture, face.Flash, face:CreateMaskTexture())
    T.truthy(ok, "room left for another mask: " .. tostring(err))
    done()
end)

-- The same report: a plugin's hook on the skin's Apply errored on one controller
-- button, and every button after it was left in the game's art.
T.test("padskin: a plugin's error in Apply on one button leaves the rest dressed", function()
    local DUI = stub.Load({ actionbars = true, before = world })
    local main = Fake.Install()
    controller(true)
    local bad = main.PageUnit.actionBars.rightBar.actionButtons[6]
    hooksecurefunc(Skin(), "Apply", function(b) if b == bad then error("a plugin's bug") end end)
    stub.errors = {}
    DUI.Fire("PadChanged")
    for _, b in ipairs(main.PageUnit.actionBars.bottomBar.actionButtons) do
        T.truthy(Skin().IsSkinned(b), "a later bar's button")
    end
    T.truthy(Skin().IsSkinned(main.PageUnit.RightClassAction), "the class flyout buttons too")
    T.truthy(#stub.errors > 0, "the error is still reported")
    done()
end)

local function findRow(label)
    for _, page in ipairs(stub.actionbars.OPTIONS.pages) do
        for _, g in ipairs(page.groups or {}) do
            for _, it in ipairs(g.items or {}) do if it.label == label then return it end end
        end
    end
end

T.test("padskin: the green L and red R targeting markers can be hidden, shown by default", function()
    local DUI, main = setup(true)
    local unit = main.PageUnit
    for _, key in ipairs(stub.actionbars.PadSkin.MARKS) do
        T.eq(unit[key]:GetAlpha(), 1, key .. " shown at first")
    end
    DUI:Set("ActionBars", "padTargetMarks", false)
    stub.RunTimers()
    for _, key in ipairs(stub.actionbars.PadSkin.MARKS) do
        T.eq(unit[key]:GetAlpha(), 0, key .. " hidden")
    end
    -- The game swaps the icons while a targeting bar is up and lights the pressed side.
    main:SetShoulderIcons("gamepad-targeting-shortcuts", "gamepad-targeting-hostile")
    main:UpdateShoulderHighlight(true, true)
    T.eq(unit.LeftShoulderIcon:GetAlpha(), 0, "still hidden after the game's swap")
    T.eq(unit.LeftShoulderHighlight:GetAlpha(), 0, "the pressed highlight too")
    DUI:Set("ActionBars", "padTargetMarks", true)
    stub.RunTimers()
    T.eq(unit.RightShoulderBackground:GetAlpha(), 1, "back on")
    done()
end)

T.test("padskin: the Targeting markers row shows in controller mode, in any profile", function()
    local DUI = setup(true)
    local row = findRow("Targeting markers")
    T.truthy(row, "listed")
    T.falsy(DaylightUI.DB.General().padFeatures, "a profile without the flag")
    T.falsy(row.hidden and row.hidden(function() end), "shown; its page comes and goes with the controller")
    done()
end)

T.test("padskin: the controller settings have a page of their own, only with the controller", function()
    local function shownTabs(P)
        local names = {}
        for _, b in ipairs(P.Tabs().buttons) do
            if b:IsShown() then names[b.text:GetText()] = true end
        end
        return names
    end
    local DUI = setup(true)
    DaylightUI.DB.General().padFeatures = true
    local P = DUI.OptionsPanel
    P.Show("ActionBars.bars")
    T.falsy(shownTabs(P).Controller, "no Controller tab on the Button look page")
    P.Show("ActionBars.controller")
    local lit = P.JumpTo({ "padTargetMarks" })
    T.eq(P.Current(), "ActionBars.controller", "the Targeting markers row is on Controller > Action Bars")
    T.eq(#lit, 1)
    P.JumpTo({ "padTriggerHints" })
    T.eq(P.Current(), "ActionBars.controller", "Trigger hints too")
    P.JumpTo({ "padClassHints" })
    T.eq(P.Current(), "ActionBars.controller", "Class button hints too")
    lit = P.JumpTo({ "padBarsFade.mode" })
    T.eq(P.Current(), "ActionBars.controller", "Controller bars fade with it")
    T.eq(#lit, 1)
    DaylightUI.DB.General().padFeatures = nil
    done()
    DUI = setup(false)
    T.isnil(DUI.Options.GetPage("ActionBars.controller"), "no Controller page for a mouse player")
    P = DUI.OptionsPanel
    P.Show("ActionBars.bars")
    T.falsy(shownTabs(P).Controller, "nor a Controller tab")
    done()
end)

T.test("padskin: the LT, RT and LT+RT hints can be hidden, shown by default", function()
    local DUI, main = setup(true)
    local unit = main.PageUnit
    for _, key in ipairs(stub.actionbars.PadSkin.HINTS) do
        T.eq(unit[key]:GetAlpha(), 1, key .. " shown at first")
    end
    DUI:Set("ActionBars", "padTriggerHints", false)
    stub.RunTimers()
    unit:ShowModifierIcons(false)
    unit:ShowModifierIcons(true)
    for _, key in ipairs(stub.actionbars.PadSkin.HINTS) do
        T.eq(unit[key]:GetAlpha(), 0, key .. " hidden, also after the game shows it again")
    end
    T.eq(unit.LeftShoulderIcon:GetAlpha(), 1, "the targeting markers have their own switch")
    DUI:Set("ActionBars", "padTriggerHints", true)
    stub.RunTimers()
    T.eq(unit.CenteredIcons:GetAlpha(), 1, "back on")
    done()
end)

T.test("padskin: the LB+LT and RB+RT class button hints can be hidden, shown by default", function()
    local DUI, main = setup(true)
    local unit = main.PageUnit
    for _, key in ipairs(stub.actionbars.PadSkin.CLASS_HINTS) do
        T.eq(unit[key]:GetAlpha(), 1, key .. " shown at first")
    end
    DUI:Set("ActionBars", "padClassHints", false)
    stub.RunTimers()
    unit.LeftInputPrompt:Show()
    unit.RightInputPrompt:Show()
    for _, key in ipairs(stub.actionbars.PadSkin.CLASS_HINTS) do
        T.eq(unit[key]:GetAlpha(), 0, key .. " hidden, also when its button shows it")
    end
    T.eq(unit.CenteredIcons:GetAlpha(), 1, "the trigger hints have their own switch")
    DUI:Set("ActionBars", "padClassHints", true)
    stub.RunTimers()
    T.eq(unit.LeftInputPrompt:GetAlpha(), 1, "back on")
    done()
end)
