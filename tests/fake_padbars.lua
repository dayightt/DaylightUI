-- The game's controller bars in the fake game (Blizzard_GamepadActionBars):
-- GamepadMainActionBarFrame.PageUnit.actionBars, each bar's eight buttons on the
-- real action button template plus what GamepadActionBarButtonTemplate adds, and
-- GamepadActionBarStyleUtil's restyle as the game does it. On every press and
-- every expand or collapse it runs SetShapeToSquare/Circle (ActionBarButton.lua),
-- which writes the border, pushed, highlight and checked art again, plus the swipe
-- on the round ones. Sizes and spots come from ActionBarStyles.lua; where a whole
-- bar sits is only a plausible spot, for tools/snap.lua.

local F = {}

local SQUARE = { collapsed = 32, expanded = 40, shape = "SetShapeToSquare" }
local CIRCLE = { collapsed = 30, expanded = 38, shape = "SetShapeToCircle" }
local PUSHED = -4
-- left, top, right, bottom of each cross (ActionBarStyles.lua)
local SPOTS = {
    collapsed = { size = { 208, 68 }, left = { { -92, 0 }, { -58, 17 }, { -24, 0 }, { -58, -17 } },
                  right = { { 25, 0 }, { 55, 18 }, { 85, 0 }, { 55, -18 } } },
    expanded = { size = { 266, 86 }, left = { { -119, 0 }, { -75, 23 }, { -31, 0 }, { -75, -23 } },
                 right = { { 32, 0 }, { 70, 23 }, { 108, 0 }, { 70, -23 } } },
}
local SHADOWS = { "CircleShadow", "CircleShadowFocus", "SquareShadow", "SquareShadowFocus",
                  "CircleGlowFocus", "SquareGlowFocus" }

local function shapeTo(b, kind, circle)
    b.IconMask:Hide()
    b.CircleMask:SetShown(circle)
    b.SquareMask:SetShown(not circle)
    b.CircleShadow:SetShown(circle)
    b.SquareShadow:SetShown(not circle)
    b:SetNormalAtlas("gamepad-actionbar-" .. kind .. "slot-border-normal")
    b:SetPushedAtlas("gamepad-actionbar-" .. kind .. "slot-border-pressed")
    b.HighlightTexture:SetAtlas("gamepad-actionbar-" .. kind .. "slot-border-hover")
    b:SetCheckedTexture("gamepad-actionbar-" .. kind .. "slot-border-selected")
    if circle then b.cooldown:SetSwipeTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    b.Border:SetAtlas("gamepad-actionbar-" .. kind .. "slot-iconframe-border")
end

local function makeButton(parent, name)
    local b = CreateFrame("CheckButton", name, parent, "ActionBarButtonTemplate")
    b.__game = true
    b.CircleMask, b.SquareMask = b:CreateMaskTexture(), b:CreateMaskTexture()
    b.CircleMask:Hide(); b.SquareMask:Hide()
    b.icon:AddMaskTexture(b.CircleMask); b.icon:AddMaskTexture(b.SquareMask)
    -- The template masks the auto attack flash with both too (ActionBarButton.xml).
    b.Flash:AddMaskTexture(b.CircleMask); b.Flash:AddMaskTexture(b.SquareMask)
    b.SpecialActionIcon = b:CreateTexture(); b.SpecialActionIcon:Hide()
    b.SpecialActionIcon:AddMaskTexture(b.CircleMask)
    b.SpecialActionIcon.__points = { { "ALL", b } }
    for _, k in ipairs(SHADOWS) do
        b[k] = b:CreateTexture()
        b[k]:SetAtlas("gamepad-actionbar-" .. k)
        b[k]:Hide()
    end
    -- The game's range dot, shown on every range-checked slot (RefreshRange).
    b.RangeIndicator = b:CreateFontString()
    b.RangeIndicator:SetText(RANGE_INDICATOR or "ic")
    b.RangeIndicator:Hide()
    b.ButtonIcon = CreateFrame("Frame", nil, b)
    b.ButtonIcon.__w, b.ButtonIcon.__h = 15, 15
    b.ButtonIcon.__points = { { "TOPRIGHT", b, "TOPRIGHT", -1, -1 } }
    b.ButtonIcon.art = b.ButtonIcon:CreateTexture()
    b.ButtonIcon.art.__points = { { "ALL", b.ButtonIcon } }
    function b.cooldown:SetSwipeTexture(t) self.__swipeTexture = t end
    function b:SetNormalAtlas(a) self:GetNormalTexture():SetAtlas(a) end
    function b:SetPushedAtlas(a) self:GetPushedTexture():SetAtlas(a) end
    function b:SetCheckedTexture(a) self:GetCheckedTexture():SetAtlas(a) end
    function b:SetShapeToSquare() shapeTo(self, "square", false) end
    function b:SetShapeToCircle() shapeTo(self, "circle", true) end
    function b:IsPopupOpen() return false end
    function b:Collapse() end
    function b:Expand() end
    function b:ApplyPressedStyle(down) self:ApplyExtraButtonStylesForState(down and "PUSHED" or "NORMAL") end
    return b
end

local Util = {}

-- The steps of GamepadActionBarStyleUtil.ApplyExtraButtonStyles, line for line.
function Util.ApplyExtraButtonStyles(button, actionState, focusState, styleParams, anchorInfo)
    local size, method = styleParams.collapsed, "Collapse"
    local x, y = anchorInfo.x, anchorInfo.y
    if actionState == "PUSHED" then
        y = y + PUSHED / 2
        size = size + PUSHED
    end
    if focusState == "expanded" then
        size, method = styleParams.expanded, "Expand"
    end
    button[styleParams.shape](button)
    button:SetSize(size, size)
    button:ClearAllPoints()
    button:SetPoint("CENTER", anchorInfo.relativeTo, "CENTER", x, y)
    button[method](button)
end

local function restyle(bar, focus)
    local spots = SPOTS[focus]
    bar:SetSize(spots.size[1], spots.size[2])
    for i, b in ipairs(bar.actionButtons) do
        local round = i > 4
        local spot = round and spots.right[i - 4] or spots.left[i]
        function b.ApplyExtraButtonStylesForState(button, state)
            GamepadActionBarStyleUtil.ApplyExtraButtonStyles(button, state, focus, round and CIRCLE or SQUARE,
                { relativeTo = bar, x = spot[1], y = spot[2] })
        end
        b:ApplyExtraButtonStylesForState(b:GetButtonState())
        if focus == "expanded" then         -- the checked art grows past the button
            b.CheckedTexture:SetPoint("TOPLEFT", -4, 4)
            b.CheckedTexture:SetPoint("BOTTOMRIGHT", 4, -4)
        end
    end
end
function Util.ApplyExpandedActionBarStyle(bar) restyle(bar, "expanded") end
function Util.ApplyCollapsedActionBarStyle(bar) restyle(bar, "collapsed") end

local function makeBar(parent, name, x, y)
    local bar = CreateFrame("Frame", name, parent)
    bar:SetPoint("CENTER", parent, "CENTER", x, y)
    bar.BackgroundFocus = bar:CreateTexture()
    bar.BackgroundFocus:SetAtlas("gamepad-actionbar-focus-bg-section")
    bar.BackgroundFocus:Hide()
    bar.actionButtons = {}
    for i = 1, 8 do bar.actionButtons[i] = makeButton(bar, name .. "Button" .. i) end
    Util.ApplyCollapsedActionBarStyle(bar)
    return bar
end

-- The game's frames, with its controller UI on. Returns the main frame.
function F.Install()
    _G.GamepadActionBarStyleUtil = {
        ApplyExtraButtonStyles = Util.ApplyExtraButtonStyles,
        ApplyExpandedActionBarStyle = Util.ApplyExpandedActionBarStyle,
        ApplyCollapsedActionBarStyle = Util.ApplyCollapsedActionBarStyle,
    }
    local main = CreateFrame("Frame", "GamepadMainActionBarFrame", UIParent)
    main:SetSize(760, 202)
    main:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 60)
    main.PageUnit = CreateFrame("Frame", nil, main)
    main.PageUnit:SetAllPoints(main)
    -- Each set hangs on an anchor of the page unit, which names it as its Bar
    -- (PageUnit.lua). The bars that can take a set's place hang on an anchor too,
    -- hidden until the game swaps them in (recorded in game: the targeting,
    -- shortcuts and possess bars on the top anchor, the stance bar where its CVar says).
    local pu = main.PageUnit
    local function anchor(key, x, y)
        local a = CreateFrame("Frame", nil, pu)
        a:SetSize(2, 2)
        a:SetPoint("CENTER", pu, "CENTER", x, y)
        pu[key] = a
        return a
    end
    local top, left = anchor("TopCenteredAnchor", 0, 60), anchor("LeftCenteredAnchor", -240, 0)
    local right, bottom = anchor("RightCenteredAnchor", 240, 0), anchor("BottomCenteredAnchor", 0, -60)
    main.PageUnit.actionBars = {
        topBar = makeBar(top, "PadFakeTop", 0, 0),
        leftBar = makeBar(left, "PadFakeLeft", 0, 0),
        rightBar = makeBar(right, "PadFakeRight", 0, 0),
        bottomBar = makeBar(bottom, "PadFakeBottom", 0, 0),
        stanceBar = makeBar(right, "PadFakeStance", 0, 0),
        friendlyTargetingBar = makeBar(top, "PadFakeFriendly", 0, 0),
        hostileTargetingBar = makeBar(top, "PadFakeHostile", 0, 0),
        shortcutsBar = makeBar(top, "PadFakeShortcuts", 0, 0),
    }
    top.Bar, left.Bar = main.PageUnit.actionBars.topBar, main.PageUnit.actionBars.leftBar
    right.Bar, bottom.Bar = main.PageUnit.actionBars.rightBar, main.PageUnit.actionBars.bottomBar
    for _, name in ipairs(F.OVERRIDES) do
        local bar = main.PageUnit.actionBars[name]
        bar:Hide()
        for _, b in ipairs(bar.actionButtons) do
            b:SetID(0)
            b:SetAttribute("action", 0)
            b.IconOverlay = b:CreateTexture()
            b.IconOverlay:Hide()
        end
    end
    main.PageUnit.actionBars.stanceBar:Hide()
    -- The stance bar shows its winged backing from its OnLoad (StanceBar.lua).
    local stance = main.PageUnit.actionBars.stanceBar
    stance.BackgroundWatermark = stance:CreateTexture()
    stance.BackgroundWatermark:SetAtlas("gamepad-actionbar-stance-backing")
    main.PageUnit.LeftClassAction = makeButton(main.PageUnit, "PadFakeLeftClass")
    main.PageUnit.RightClassAction = makeButton(main.PageUnit, "PadFakeRightClass")
    -- Hung below both triggers' bar, as the game has them (MainActionBarFrame.xml).
    main.PageUnit.LeftClassAction:SetPoint("TOPRIGHT", bottom, "BOTTOMLEFT", 30, -4)
    main.PageUnit.RightClassAction:SetPoint("TOPLEFT", bottom, "BOTTOMRIGHT", -30, -4)
    -- The green L and red R targeting markers above the bars (MainActionBarFrame.xml):
    -- the game only changes their atlas and shows or hides the pressed highlight.
    local unit = main.PageUnit
    for _, side in ipairs({ "Left", "Right" }) do
        unit[side .. "ShoulderBackground"] = unit:CreateTexture()
        unit[side .. "ShoulderIcon"] = unit:CreateTexture()
        unit[side .. "ShoulderHighlight"] = unit:CreateTexture()
        unit[side .. "ShoulderHighlight"]:Hide()
    end
    function main:SetShoulderIcons(left, right)
        unit.LeftShoulderIcon:SetAtlas(left, true)
        unit.RightShoulderIcon:SetAtlas(right, true)
    end
    function main:UpdateShoulderHighlight(left, down)
        unit[(left and "Left" or "Right") .. "ShoulderHighlight"]:SetShown(down)
    end
    main:SetShoulderIcons("gamepad-targeting-friendly", "gamepad-targeting-hostile")
    -- The LT, RT and LT+RT hints (ActionBarTemplates.xml), moved onto their bars by
    -- PageUnit.lua and shown or hidden by ShowModifierIcons.
    local bars = unit.actionBars
    unit.LeftIcon = CreateFrame("Frame", nil, bars.leftBar)
    unit.RightIcon = CreateFrame("Frame", nil, bars.rightBar)
    unit.CenteredIcons = CreateFrame("Frame", nil, bars.bottomBar)
    unit.ModifierIcons = { unit.LeftIcon, unit.RightIcon, unit.CenteredIcons }
    function unit:ShowModifierIcons(show)
        for _, icon in pairs(self.ModifierIcons) do icon:SetShown(show) end
    end
    -- The LB+LT and RB+RT hints (MainActionBarFrame.xml), shown and hidden with their
    -- class button (ClassActionFlyout.lua).
    unit.LeftInputPrompt = CreateFrame("Frame", nil, unit)
    unit.RightInputPrompt = CreateFrame("Frame", nil, unit)
    unit.LeftInputPrompt:SetPoint("TOP", unit.LeftClassAction, "BOTTOM", 0, -6)
    unit.RightInputPrompt:SetPoint("TOP", unit.RightClassAction, "BOTTOM", 0, -6)
    unit.LeftInputPrompt:Hide()
    unit.RightInputPrompt:Hide()
    -- Each button's slot, as seen in game: the top bar's D-pad side holds the
    -- game's own Interact, Inspect, Back and Jump (no slot), its face buttons
    -- 181-184, then eight a bar.
    for name, first in pairs(F.FIRST) do
        for i, b in ipairs(bars[name].actionButtons) do
            local slot = name ~= "stanceBar" and first + i - 1 or 0
            -- The top bar's face buttons are the game's own Interact, Inspect, Back and
            -- Jump: no slot, a picture of their own (MainActionBarFrame.lua).
            if name == "topBar" and i > 4 then
                slot = 0
                b.SpecialActionIcon:SetTexture("special" .. (i - 4))
                b.SpecialActionIcon:Show()
                if i == 6 then b.SpecialActionIcon:SetTexCoord(0.25, 0.5, 0.5, 0.75) end      -- a raid mark's cell
                if i == 8 then b.SpecialActionIcon:SetAtlas("gamepad-ability-icon-jump") end
                -- The game draws Inspect 6 and Back 12 wider than the button, the
                -- others the button's own size (MainActionBarFrame.lua, seen in game).
                local w = b:GetWidth() + (i == 6 and 6 or i == 7 and 12 or 0)
                b.SpecialActionIcon:SetSize(w, w)
            end
            b.action = slot
            b:SetID(slot)
        end
    end
    unit.activeBar = bars.topBar
    return main
end

F.OVERRIDES = { "friendlyTargetingBar", "hostileTargetingBar", "shortcutsBar" }
F.FIRST = { topBar = 181, leftBar = 185, rightBar = 193, bottomBar = 201, stanceBar = 273 }
F.KEYS = { "PADLTRIGGER", "PADRTRIGGER" }
-- The controller's own state (C_GamePad): which buttons are down, by index.
F.PAD = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD1", "PAD2", "PAD3", "PAD4", "PADLTRIGGER", "PADRTRIGGER", "PADLSHOULDER", "PADRSHOULDER" }
function F.GamePad()
    local stub = require("stub")
    local index = {}
    for i, k in ipairs(F.PAD) do index[k] = i - 1 end
    _G.C_GamePad = {
        ButtonBindingToIndex = function(name) return index[name] end,
        GetDeviceMappedState = function()
            local buttons = {}
            for i, k in ipairs(F.PAD) do buttons[i] = stub.keysDown[k] == true end
            -- The sticks (stub.padSticks.Movement / .Camera = { x, y }), the left one first.
            local sticks = {}
            for i, name in ipairs({ "Movement", "Camera" }) do
                local st = stub.padSticks and stub.padSticks[name] or { 0, 0 }
                sticks[i] = { x = st[1], y = st[2], len = math.sqrt(st[1] * st[1] + st[2] * st[2]) }
            end
            return { buttons = buttons, sticks = sticks, stickCount = 2 }
        end,
        StickIndexToConfigName = function(i) return ({ [0] = "Movement", "Camera" })[i] end,
    }
end

-- Runs fn as the game's own code: allowed on its protected frames in a fight, and
-- an addon's hook reached from it runs tainted.
local function game(fn)
    local stub = require("stub")
    stub.inSecure, stub.inGame = (stub.inSecure or 0) + 1, (stub.inGame or 0) + 1
    local ok, err = pcall(fn)
    stub.inSecure, stub.inGame = stub.inSecure - 1, stub.inGame - 1
    if not ok then error(err, 0) end
end

-- The triggers held or let go, as PageUnit:ActionBarModKeyDownStateCheck does it:
-- the bar for them becomes the active one and grows, the others shrink, and the
-- game shows the active bar's buttons again (its own SetAlpha).
function F.Hold(main, lt, rt)
    local stub = require("stub")
    stub.keysDown.PADLTRIGGER, stub.keysDown.PADRTRIGGER = lt or nil, rt or nil
    local bars = main.PageUnit.actionBars
    local active = (lt and rt) and bars.bottomBar or (lt and bars.leftBar) or (rt and bars.rightBar) or bars.topBar
    main.PageUnit.activeBar = active
    game(function()
        for _, name in ipairs({ "topBar", "leftBar", "rightBar", "bottomBar" }) do
            local bar = bars[name]
            if bar == active then
                GamepadActionBarStyleUtil.ApplyExpandedActionBarStyle(bar)
                for _, b in ipairs(bar.actionButtons) do b:SetAlpha(1) end
            else
                GamepadActionBarStyleUtil.ApplyCollapsedActionBarStyle(bar)
            end
        end
    end)
end

-- LB or RB held for targeting: the side and bottom bars fade to 0.3, and go back
-- to 1 when it is let go (TargetActionBars/Shared.lua).
function F.Target(main, on)
    local bars = main.PageUnit.actionBars
    game(function()
        for _, name in ipairs({ "leftBar", "rightBar", "bottomBar" }) do bars[name]:SetAlpha(on and 0.3 or 1) end
    end)
end

-- A bar takes the top set's place, or gives it back (StaticOverrideActionBar.lua:
-- the set is hidden and the bar shown). setup(bar) dresses its buttons first.
function F.Override(main, name, on, setup)
    local bars = main.PageUnit.actionBars
    game(function()
        if on and setup then setup(bars[name]) end
        bars.topBar:SetShown(not on)
        bars[name]:SetShown(on)
    end)
end

-- The hostile targeting bar as the game sets it up with a target that has a target:
-- a raid mark, the target's target to assist (a portrait in a ring), the last
-- enemy, and its D-pad switched off (HostileTargetingActionBar.lua, Shared.lua).
function F.Hostile(bar)
    local b = bar.actionButtons
    for i = 1, 4 do b[i]:SetAlpha(0.3) end
    b[6].SpecialActionIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    b[6].SpecialActionIcon:SetTexCoord(0.75, 1, 0.25, 0.5)
    b[6].SpecialActionIcon:Show()
    b[7]:SetAttribute("type", "target")
    b[7]:SetAttribute("unit", "targettarget")
    SetPortraitTexture(b[7].SpecialActionIcon, "targettarget")
    b[7].SpecialActionIcon:Show()
    b[7].IconOverlay:SetAtlas("gamepad-targeting-overlay")
    b[7].IconOverlay:Show()
    b[8].SpecialActionIcon:SetAtlas("gamepad-targeting-last-hostile")
    b[8].SpecialActionIcon:Show()
end

-- A press of one button, as TriggerSecureClick restyles it.
function F.Press(main, bar, i, down)
    require("stub").keysDown[DaylightUI.Pad.BAR_BUTTONS[i]] = down or nil
    game(function() main.PageUnit.actionBars[bar].actionButtons[i]:ApplyPressedStyle(down) end)
end

return F
