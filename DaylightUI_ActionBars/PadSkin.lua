-- The game's controller bars in the action bars' look. Nothing is rebuilt: the
-- buttons, their keys, positions, paging and growing stay the game's, and ns.Skin
-- dresses them the way it dresses the stance and pet buttons. The D-pad side stays
-- square and the face buttons round, as the game has them.
--
-- The game rewrites each button's art on every press and every time a bar grows or
-- shrinks, with no event for it. So the skin is reapplied from a post-hook on
-- GamepadActionBarStyleUtil, a plain table of functions that all of that passes
-- through (allowed in tests/guards_allow.lua).

local _, ns = ...
local DUI = DaylightUI

local PadSkin = {}
ns.PadSkin = PadSkin

PadSkin.BARS = { "topBar", "leftBar", "rightBar", "bottomBar", "possessBar", "stanceBar",
                 "friendlyTargetingBar", "hostileTargetingBar", "shortcutsBar" }
-- Art that only the XML sets, emptied once. An alpha set by the addon wouldn't hold, since the
-- game's focus animations end by setting theirs.
PadSkin.BLANK = { "CircleShadow", "CircleShadowFocus", "SquareShadow", "SquareShadowFocus",
                  "CircleGlowFocus", "SquareGlowFocus" }
-- The same for a bar's own art: its focus glow and the stance bar's winged backing.
PadSkin.BAR_BLANK = { "BackgroundFocus", "BackgroundWatermark" }
PadSkin.SINGLES = { "LeftClassAction", "RightClassAction" }
PadSkin.ROUND_FROM = 5     -- buttons from this index on are a bar's face buttons
-- The green L and red R targeting markers above the bars, hidden with the padTargetMarks
-- setting. The game only changes their atlas and shows or hides the pressed highlight,
-- never their alpha, so an alpha of 0 holds.
PadSkin.MARKS = { "LeftShoulderBackground", "RightShoulderBackground", "LeftShoulderIcon",
                  "RightShoulderIcon", "LeftShoulderHighlight", "RightShoulderHighlight" }
-- The LT, RT and LT+RT hints under the left, right and bottom bars, hidden with the
-- padTriggerHints setting. The game shows and hides them and plays its glows on
-- their own textures, never setting the frames' alpha, so an alpha of 0 holds.
-- An override bar borrows these same frames (GamepadOverrideBarMixin).
PadSkin.HINTS = { "LeftIcon", "RightIcon", "CenteredIcons" }
-- The LB+LT and RB+RT hints under the class buttons (paladin, druid and warrior
-- flyouts, hunter and warlock pets), hidden with the padClassHints setting. The game
-- only shows them with their button and hides them with it, so an alpha of 0 holds.
PadSkin.CLASS_HINTS = { "LeftInputPrompt", "RightInputPrompt" }
-- The game's two shape masks, which its template also puts on the auto attack flash.
PadSkin.FLASH_MASKS = { "CircleMask", "SquareMask" }

local hooked = false

local function unitOf()
    local main = _G.GamepadMainActionBarFrame
    local unit = type(main) == "table" and main.PageUnit
    return type(unit) == "table" and type(unit.actionBars) == "table" and unit or nil
end

local function each(bar, fn)
    local list = type(bar) == "table" and bar.actionButtons
    if type(list) ~= "table" then return end
    for i, b in ipairs(list) do fn(b, i) end
end

-- Guarded: these run inside the game's own press (TriggerSecureClick) and bar
-- restyles, and plugins may hook Redress. An error is reported, never left to
-- stop the game's press half way.
local function redressBar(bar)
    each(bar, function(b) DUI.SafeCall(ns.Skin.Redress, b) end)
end

local function hook()
    if hooked then return end
    hooked = true
    hooksecurefunc(GamepadActionBarStyleUtil, "ApplyExtraButtonStyles", function(button, state)
        DUI.SafeCall(ns.Skin.Redress, button, state == "PUSHED")
    end)
    hooksecurefunc(GamepadActionBarStyleUtil, "ApplyExpandedActionBarStyle", redressBar)
    hooksecurefunc(GamepadActionBarStyleUtil, "ApplyCollapsedActionBarStyle", redressBar)
end

-- Daylight UI paints the auto attack flash itself, as a wash over the icon in the
-- button's own shape (the icon already drops these masks). Left on, the game's two
-- plus the shape's filled the client's limit of three masks on a face button, so
-- nothing else could mask it. Only the game's are taken, and only while they're on.
function PadSkin.FreeFlash(b)
    local flash = b.Flash
    if type(flash) ~= "table" or not (flash.GetNumMaskTextures and flash.RemoveMaskTexture) then return end
    for _, key in ipairs(PadSkin.FLASH_MASKS) do
        local m = b[key]
        if type(m) == "table" then
            for n = flash:GetNumMaskTextures(), 1, -1 do
                if flash:GetMaskTexture(n) == m then flash:RemoveMaskTexture(m) end
            end
        end
    end
end

local function dress(b, i, bar)
    PadSkin.FreeFlash(b)
    for _, key in ipairs(PadSkin.BLANK) do
        local tex = b[key]
        if type(tex) == "table" and tex.SetTexture then tex:SetTexture(nil) end
    end
    -- The game's range dot is a bullet character the Daylight UI font has no glyph for,
    -- so it drew a box. Out of range already fades the icon. The game only shows, hides
    -- and tints the dot, so an alpha of 0 holds.
    local dot = b.RangeIndicator
    if type(dot) == "table" and dot.SetAlpha then dot:SetAlpha(0) end
    if bar.isGamepadPossessBar then ns.Skin.SetPet(b) end
    ns.Skin.SetPad(b, i >= PadSkin.ROUND_FROM)
    -- Plugins may hook Apply too. An error there is reported, and the buttons after
    -- this one still get dressed.
    DUI.SafeCall(ns.Skin.Apply, b)
end

-- Every bar's buttons, redone on a look change. Controller UI only; for a mouse
-- player the game keeps these frames as they are.
function PadSkin.Apply()
    if not DUI.Pad.On() then return end
    if InCombatLockdown() then
        DUI.AfterCombat(PadSkin.Apply, "actionbars:padskin")
        return
    end
    local unit = unitOf()
    if not unit or type(GamepadActionBarStyleUtil) ~= "table" then return end
    hook()
    for _, key in ipairs(PadSkin.BARS) do
        local bar = unit.actionBars[key]
        each(bar, function(b, i) dress(b, i, bar) end)
        for _, k in ipairs(PadSkin.BAR_BLANK) do
            local tex = type(bar) == "table" and bar[k]
            if type(tex) == "table" and tex.SetTexture then tex:SetTexture(nil) end
        end
    end
    local alpha = DUI:Get("ActionBars", "padTargetMarks") == false and 0 or 1
    for _, key in ipairs(PadSkin.MARKS) do
        local tex = unit[key]
        if type(tex) == "table" and tex.SetAlpha then tex:SetAlpha(alpha) end
    end
    alpha = DUI:Get("ActionBars", "padTriggerHints") == false and 0 or 1
    for _, key in ipairs(PadSkin.HINTS) do
        local hint = unit[key]
        if type(hint) == "table" and hint.SetAlpha then hint:SetAlpha(alpha) end
    end
    alpha = DUI:Get("ActionBars", "padClassHints") == false and 0 or 1
    for _, key in ipairs(PadSkin.CLASS_HINTS) do
        local hint = unit[key]
        if type(hint) == "table" and hint.SetAlpha then hint:SetAlpha(alpha) end
    end
    -- The shoulder and trigger buttons that open a class's flyouts have no bar of their own.
    for _, key in ipairs(PadSkin.SINGLES) do
        if type(unit[key]) == "table" then dress(unit[key], 1, unit) end
    end
    PadSkin.Layout()
end

-- Compact layout (padCompact). The game draws its four bars as a cross: the top
-- bar over the middle, LT's and RT's at its sides half a row lower, LT+RT's under
-- it, and the class buttons with their LB+LT and RB+RT hints hanging below that.
-- Compact puts LT's, the top and RT's bars side by side in one row, LT+RT's under
-- the top one, and the class buttons beside LT+RT's with their hints under them,
-- so everything takes two rows. LT+RT's bar stays where the game has it, so the
-- bars keep their bottom and the frames lifted above them (Movers.PadLift) sit lower.
-- The spacing fits a grown bar next to a shrunk one (only the bar in use grows);
-- sizes from the game's ActionBarStyles.lua. Only Daylight UI moves these, apart
-- from the game's own compact layout (Edit Mode), which puts the rows back and wins:
-- then this stays off. Out of combat only (the class buttons are secure).
PadSkin.BAR_EXPANDED = { 266, 86 }
PadSkin.BAR_COLLAPSED = { 208, 68 }
PadSkin.GAP = 6
PadSkin.HINT_DROP = 30      -- a class button's hint sits this far under it (MainActionBarFrame.xml)
PadSkin.CLASS_SIZE = 40

-- Where each piece goes, from LT+RT's bar's middle.
function PadSkin.CompactSpots()
    local ew, eh = PadSkin.BAR_EXPANDED[1], PadSkin.BAR_EXPANDED[2]
    local cw, ch = PadSkin.BAR_COLLAPSED[1], PadSkin.BAR_COLLAPSED[2]
    local g = PadSkin.GAP
    local up = (eh + ch) / 2 + g
    local side = (ew + cw) / 2 + g
    local classX = ew / 2 + g + PadSkin.CLASS_SIZE / 2
    return {
        TopCenteredAnchor = { 0, up }, LeftCenteredAnchor = { -side, up }, RightCenteredAnchor = { side, up },
        LeftClassAction = { -classX, 0 }, RightClassAction = { classX, 0 },
        LeftInputPrompt = { -classX, -PadSkin.HINT_DROP }, RightInputPrompt = { classX, -PadSkin.HINT_DROP },
        -- the box the buttons take: left, right, top, bottom
        box = { -(side + ew / 2), side + ew / 2, up + eh / 2, -math.max(eh / 2, PadSkin.HINT_DROP + 10) },
    }
end

PadSkin.MOVED = { "TopCenteredAnchor", "LeftCenteredAnchor", "RightCenteredAnchor",
                  "LeftClassAction", "RightClassAction", "LeftInputPrompt", "RightInputPrompt" }

local home = {}         -- [frame] = its points before the compact layout moved it
local compactOn = false -- what's laid out now

local function wantCompact(unit)
    local main = _G.GamepadMainActionBarFrame
    -- Pad.Features: the controller on, in the Gamepad profile, where its switch shows.
    return DUI:Get("ActionBars", "padCompact") == true and DUI.Pad.Features()
        and not (type(main) == "table" and main.useCompactLayout) and unit.BottomCenteredAnchor ~= nil
end

local function remember(f)
    if home[f] then return end
    local points = {}
    for i = 1, f:GetNumPoints() do points[i] = { f:GetPoint(i) } end
    home[f] = points
end

local function putBack(f)
    local points = home[f]
    if not points then return end
    home[f] = nil
    f:ClearAllPoints()
    for _, p in ipairs(points) do f:SetPoint(unpack(p)) end
end

-- Lays the bars out compact, or puts them back, as the setting says.
function PadSkin.Layout()
    local unit = unitOf()
    if not unit then return end
    if InCombatLockdown() then
        DUI.AfterCombat(PadSkin.Layout, "actionbars:padlayout")
        return
    end
    local want = wantCompact(unit)
    if want then
        local spots, base = PadSkin.CompactSpots(), unit.BottomCenteredAnchor
        for _, key in ipairs(PadSkin.MOVED) do
            local f = unit[key]
            if type(f) == "table" and f.SetPoint then
                remember(f)
                f:ClearAllPoints()
                f:SetPoint("CENTER", base, "CENTER", spots[key][1], spots[key][2])
            end
        end
    else
        for _, key in ipairs(PadSkin.MOVED) do
            local f = unit[key]
            if type(f) == "table" then putBack(f) end
        end
    end
    if want ~= compactOn then
        compactOn = want
        if DUI.Movers and DUI.Movers.RefreshPadLift then DUI.Movers.RefreshPadLift() end
    end
end

-- The box the compact bars take, for the frames lifted above them (Movers.PadLift).
function PadSkin.Box(bars)
    local unit = unitOf()
    if not compactOn or not unit then return nil end
    local base = unit.BottomCenteredAnchor
    local x, y = base:GetCenter()
    if not x then return nil end
    local k = base:GetEffectiveScale() / bars:GetEffectiveScale()
    local box = PadSkin.CompactSpots().box
    return (x + box[1]) * k, (x + box[2]) * k, (y + box[3]) * k, (y + box[4]) * k
end

if DUI.Movers then DUI.Movers.PadBarsBox = PadSkin.Box end

DUI.On("PadChanged", PadSkin.Apply)
-- The game puts its rows back from its saved spots when it sets up the bars and when
-- its own compact layout changes (PageUnit.lua RefreshCompactLayout).
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() C_Timer.After(0, PadSkin.Layout) end)
DUI.RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", function() C_Timer.After(0, PadSkin.Layout) end)
