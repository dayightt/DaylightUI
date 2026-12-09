local stub = require("stub")
local Fake = require("fake_padbars")

local ABW = require("abworld")

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function setup(on)
    local main
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.world()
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

T.test("padskin: the D-pad side is square, the face buttons round, as the game has them", function()
    local DUI, main = setup(true)
    local bar = main.PageUnit.actionBars.topBar
    T.falsy(Skin().GetParts(bar.actionButtons[1]).shape, "a D-pad button")
    T.eq(Skin().GetParts(bar.actionButtons[5]).shape, "circle", "a face button")
    done()
end)

T.test("padskin: the controller bars have a look and button shapes of their own", function()
    local DUI, main = setup(true)
    local bar = main.PageUnit.actionBars.topBar
    local dpad, face, own = bar.actionButtons[1], bar.actionButtons[5], _G.DaylightUIBar1Button2
    T.eq(DaylightUI.Style.BorderPx(dpad), 3, "every bar's look at first")
    DUI:Set("ActionBars", "barLooks.pad.border", 5)
    stub.RunTimers()
    T.eq(DaylightUI.Style.BorderPx(dpad), 5, "the controller bars' own border")
    T.eq(DaylightUI.Style.BorderPx(face), 5, "the face buttons' too")
    T.eq(DaylightUI.Style.BorderPx(own), 3, "Daylight UI's own bars keep every bar's")
    T.falsy(Skin().GetParts(dpad).shape, "Mixed: the D-pad side square")
    T.eq(Skin().GetParts(face).shape, "circle", "and the face buttons round")
    DUI:Set("ActionBars", "padShape", "circle")
    stub.RunTimers()
    T.eq(Skin().GetParts(dpad).shape, "circle", "All round")
    T.eq(Skin().GetParts(face).shape, "circle")
    DUI:Set("ActionBars", "padShape", "square")
    stub.RunTimers()
    T.falsy(Skin().GetParts(dpad).shape, "All square")
    T.falsy(Skin().GetParts(face).shape, "the face buttons too")
    DUI:Set("ActionBars", "padShape", "hexagon")
    stub.RunTimers()
    T.eq(Skin().GetParts(dpad).shape, "hexagon", "one shape for every button")
    T.eq(Skin().GetParts(face).shape, "hexagon")
    T.falsy(Skin().GetParts(own).shape, "not on Daylight UI's bars")
    DUI:Set("ActionBars", "look.shape", "diamond")
    stub.RunTimers()
    T.eq(Skin().GetParts(dpad).shape, "hexagon", "every bar's shape doesn't change theirs")
    T.eq(Skin().GetParts(own).shape, "diamond")
    -- Mixed, the default, keeps what they had before: the shape picked for All bars.
    DUI:Set("ActionBars", "padShape", "mixed")
    stub.RunTimers()
    T.eq(Skin().GetParts(dpad).shape, "diamond", "Mixed follows a shape picked for All bars")
    T.eq(Skin().GetParts(face).shape, "diamond", "the face buttons too: nobody's shape changes on updating")
    DUI:Set("ActionBars", "look.shape", "square")
    DUI:Set("ActionBars", "barLooks.pad", {})
    stub.RunTimers()
    T.eq(DaylightUI.Style.BorderPx(dpad), 3, "none of their own: every bar's again")
    T.eq(Skin().GetParts(face).shape, "circle", "no shape for All bars: the game's round face buttons")
    T.falsy(Skin().GetParts(dpad).shape, "and square D-pad sides")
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
    local DUI = stub.Load({ actionbars = true, before = ABW.world })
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
    local DUI = stub.Load({ actionbars = true, before = ABW.world })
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

T.test("padskin: the Targeting markers row shows in the Gamepad profile only", function()
    local DUI = setup(true)
    local row = findRow("Targeting markers")
    T.truthy(row, "listed")
    T.truthy(row.hidden(function() end), "not in another profile")
    DaylightUI.DB.General().padFeatures = true
    T.falsy(row.hidden(function() end), "in the Gamepad profile")
    _G.InputUtil.IsGamepadUIEnabled = function() return false end
    T.truthy(row.hidden(function() end), "not with the game's controller mode off")
    DaylightUI.DB.General().padFeatures = nil
    done()
end)

T.test("padskin: the controller settings have a tab of their own, only with the controller", function()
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
    local pf = P.PageFrame()
    T.truthy(shownTabs(P).Controller, "a Controller tab")
    P.SetTab("Controller")
    P.Show("ActionBars.bars")
    local lit = P.JumpTo({ "padTargetMarks" })
    T.eq(pf.tab, "Controller", "the Targeting markers row is on it")
    T.eq(#lit, 1)
    P.JumpTo({ "padTriggerHints" })
    T.eq(pf.tab, "Controller", "Trigger hints too")
    P.JumpTo({ "padClassHints" })
    T.eq(pf.tab, "Controller", "Class button hints too")
    lit = P.JumpTo({ "padBarsFade.mode" })
    T.eq(pf.tab, "Controller", "Controller bars fade with it")
    DaylightUI.DB.General().padFeatures = nil
    done()
    DUI = setup(false)
    P = DUI.OptionsPanel
    P.Show("ActionBars.bars")
    T.falsy(shownTabs(P).Controller, "no Controller tab for a mouse player")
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

T.test("padskin: compact bars take two rows, class buttons beside LT+RT's, and the lifted frames come down", function()
    local DUI, main = setup(true)
    local unit = main.PageUnit
    DaylightUI.DB.General().padFeatures = true
    local PadSkin = stub.actionbars.PadSkin
    -- Where a piece sits from the bars' middle, through the CENTER anchors the game uses.
    local function at(f)
        if f == unit or f == main then return { 0, 0 } end
        local p, rel, _, x, y = f:GetPoint(1)
        T.eq(p, "CENTER")
        local base = at(rel)
        return { base[1] + (x or 0), base[2] + (y or 0) }
    end
    -- The stub doesn't lay frames out: the bars' box and the bottom anchor's middle, as the game measures them.
    local w = UIParent:GetWidth()
    function main:GetLeft() return w / 2 - 328 end
    function main:GetRight() return w / 2 + 328 end
    function main:GetBottom() return 0 end
    function main:GetTop() return 202 end
    function unit.BottomCenteredAnchor:GetCenter() return w / 2, 101 - 58 end
    local keys = { "TopCenteredAnchor", "LeftCenteredAnchor", "RightCenteredAnchor", "BottomCenteredAnchor",
                   "LeftClassAction", "RightClassAction", "LeftInputPrompt", "RightInputPrompt" }
    local before = {}
    for _, k in ipairs(keys) do before[k] = at(unit[k]) end
    local boxBefore = DUI.Movers.PadBars()
    T.truthy(boxBefore, "the bars' box")
    DUI:Set("ActionBars", "padCompact", true)
    stub.RunTimers()
    local top, left, right, bottom = at(unit.TopCenteredAnchor), at(unit.LeftCenteredAnchor),
        at(unit.RightCenteredAnchor), at(unit.BottomCenteredAnchor)
    T.eq(bottom[1], before.BottomCenteredAnchor[1]); T.eq(bottom[2], before.BottomCenteredAnchor[2], "LT+RT's bar stays put")
    T.eq(left[2], top[2]); T.eq(right[2], top[2], "LT, top and RT in one row")
    T.eq(top[1], bottom[1], "the top bar right over LT+RT's")
    T.truthy(top[2] < before.TopCenteredAnchor[2], "the row is lower than the game's top bar")
    local ew, eh = PadSkin.BAR_EXPANDED[1], PadSkin.BAR_EXPANDED[2]
    local cw, ch = PadSkin.BAR_COLLAPSED[1], PadSkin.BAR_COLLAPSED[2]
    T.truthy(top[1] - left[1] >= (ew + cw) / 2, "a grown bar never runs into the one beside it")
    T.truthy(right[1] - top[1] >= (ew + cw) / 2)
    T.truthy(top[2] - bottom[2] >= (eh + ch) / 2, "nor into the one under it")
    local lc, rc = at(unit.LeftClassAction), at(unit.RightClassAction)
    T.eq(lc[2], bottom[2]); T.eq(rc[2], bottom[2], "class buttons beside LT+RT's bar")
    T.truthy(bottom[1] - lc[1] >= ew / 2 + PadSkin.CLASS_SIZE / 2, "clear of it, even grown")
    T.truthy(rc[1] - bottom[1] >= ew / 2 + PadSkin.CLASS_SIZE / 2)
    T.truthy(top[2] - eh / 2 > lc[2] + PadSkin.CLASS_SIZE / 2, "and under the row above")
    T.truthy(lc[2] - PadSkin.CLASS_SIZE / 2 > before.LeftClassAction[2], "higher than the game hangs them")
    local lp = at(unit.LeftInputPrompt)
    T.eq(lp[1], lc[1]); T.eq(lp[2], lc[2] - PadSkin.HINT_DROP, "each hint under its class button")
    local box = DUI.Movers.PadBars()
    T.truthy(box.t < boxBefore.t, "the frames lifted above the bars sit lower")
    T.truthy(box.l < boxBefore.l and box.r > boxBefore.r, "the wider row is in the box")
    -- Another profile: its switch is hidden there, so it's off.
    DaylightUI.DB.General().padFeatures = nil
    PadSkin.Layout()
    T.eq(at(unit.TopCenteredAnchor)[2], before.TopCenteredAnchor[2], "put back outside the Gamepad profile")
    T.isnil(PadSkin.Box(main), "no compact box for the lift")
    DaylightUI.DB.General().padFeatures = true
    PadSkin.Layout()
    T.eq(at(unit.LeftCenteredAnchor)[2], top[2], "compact again in the Gamepad profile")
    -- The game's own compact layout (Edit Mode) wins.
    main.useCompactLayout = true
    PadSkin.Layout()
    T.eq(at(unit.TopCenteredAnchor)[2], before.TopCenteredAnchor[2], "put back for the game's compact layout")
    T.eq(DUI.Movers.PadBars().t, boxBefore.t)
    main.useCompactLayout = nil
    PadSkin.Layout()
    T.eq(at(unit.LeftCenteredAnchor)[2], top[2], "compact again")
    -- Not in a fight: the class buttons are secure.
    stub.EnterCombat()
    DUI:Set("ActionBars", "padCompact", false)
    stub.RunTimers()
    T.eq(at(unit.LeftClassAction)[2], lc[2], "waits for the fight's end")
    stub.LeaveCombat()
    stub.RunTimers()
    for _, k in ipairs(keys) do
        local now = at(unit[k])
        T.eq(now[1], before[k][1], k .. " back"); T.eq(now[2], before[k][2], k .. " back")
    end
    T.eq(DUI.Movers.PadBars().t, boxBefore.t, "the lift as before")
    DaylightUI.DB.General().padFeatures = nil
    done()
end)

T.test("padskin: the compact switch is on the Controller tab, in the Gamepad profile", function()
    local DUI = setup(true)
    DaylightUI.DB.General().padFeatures = true
    local P = DUI.OptionsPanel
    P.Show("ActionBars.bars")
    local lit = P.JumpTo({ "padCompact" })
    T.eq(#lit, 1)
    DaylightUI.DB.General().padFeatures = nil
    done()
end)
