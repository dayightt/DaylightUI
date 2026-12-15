-- The rest of the game's controller HUD in the fake game, as its XML builds it and
-- its Lua writes it:
--  * the reticle's swing ring (Blizzard_Gamepad/UI/Reticle/GamepadReticle.xml and
--    .lua): GamepadReticle.SwingTimer with its ten textures, two half masks and
--    three animation groups; a swing (PLAYER_SWING) and the off hand changing
--    (RefreshOffHand) write what the game's mixin writes;
--  * the bar page marks (Blizzard_GamepadActionBars ActionBarTemplates.xml, the
--    tracker and its two slot templates; PageUnit.lua SetupPageTracker, the slot
--    mixins, RefreshPageTracker, SetCurrentPage, ShowActionBarPageTracker, the
--    special slot): GamepadMainActionBarFramePageUnitPageTracker, and the Edit
--    Action Bar's own copy, which always shows (ActionBarEditFrame.lua).
-- Every write here is one the game's code makes, run as the game's code. F.Fields
-- lists a table's own fields, so a test can show none were added by Daylight UI.

local F = {}

local function game(fn)
    local stub = require("stub")
    stub.inSecure, stub.inGame = (stub.inSecure or 0) + 1, (stub.inGame or 0) + 1
    local ok, err = pcall(fn)
    stub.inSecure, stub.inGame = stub.inSecure - 1, stub.inGame - 1
    if not ok then error(err, 0) end
end
F.Game = game

-- The fields a table holds, but the fake game's own bookkeeping ("__" keys).
function F.Fields(t)
    local out = {}
    for k, v in pairs(t) do
        if not (type(k) == "string" and k:sub(1, 2) == "__") then out[k] = v end
    end
    return out
end

-- Every field added, removed or changed since a F.Fields snapshot.
function F.Changed(t, before)
    local now, diff = F.Fields(t), {}
    for k, v in pairs(now) do if before[k] ~= v then diff[#diff + 1] = tostring(k) end end
    for k in pairs(before) do if now[k] == nil then diff[#diff + 1] = tostring(k) end end
    table.sort(diff)
    return diff
end

---------------------------------------------------------------------------
-- The swing ring
---------------------------------------------------------------------------

F.RING = {
    -- parentKey, layer, atlas, shown at load
    { "LoadBarBG", "BACKGROUND", "gamepad-press&hold-loadBar-BG", true },
    { "LoadBarGlow", "BACKGROUND", "gamepad-press&hold-loadBar-glw-BG", true },
    { "LeftSideLoadBarGlow", "BACKGROUND", "gamepad-press&hold-loadBar-glw-BG", false },
    { "RightSideLoadBarGlow", "BACKGROUND", "gamepad-press&hold-loadBar-glw-BG", false },
    { "LoadBar", "ARTWORK", "gamepad-press&hold-loadBar", true },
    { "LeftSideLoadBar", "ARTWORK", "gamepad-press&hold-loadBar", false },
    { "RightSideLoadBar", "ARTWORK", "gamepad-press&hold-loadBar", false },
    { "SpinnerTip", "ARTWORK", "gamepad-press&hold-spinnerTip", true },
    { "LeftSideSpinnerTip", "ARTWORK", "gamepad-press&hold-spinnerTip", false },
    { "RightSideSpinnerTip", "ARTWORK", "gamepad-press&hold-spinnerTip", false },
}
F.FILL = { "LoadBarBG", "LoadBarGlow", "LeftSideLoadBarGlow", "RightSideLoadBarGlow",
           "LoadBar", "LeftSideLoadBar", "RightSideLoadBar" }
F.TIPS = { "SpinnerTip", "LeftSideSpinnerTip", "RightSideSpinnerTip" }
-- The animation groups: each turns its tip, fills its bar and fades its glow in.
F.ANIMS = {
    FullCircleAnim = { tip = "SpinnerTip", bar = "LoadBar", glow = "LoadBarGlow", degrees = -360 },
    LeftSideAnim = { tip = "LeftSideSpinnerTip", bar = "LeftSideLoadBar", glow = "LeftSideLoadBarGlow", degrees = -180 },
    RightSideAnim = { tip = "RightSideSpinnerTip", bar = "RightSideLoadBar", glow = "RightSideLoadBarGlow", degrees = 180 },
}
F.OFF_HAND = 2    -- Enum.PlayerSwingType.OffHand

function F.Reticle()
    local ret = CreateFrame("Frame", "GamepadReticle", UIParent)
    ret:SetSize(32, 32)
    ret:SetPoint("CENTER", UIParent, "CENTER", 0, 90)
    ret:Hide()
    local t = CreateFrame("Frame", nil, ret)
    ret.SwingTimer = t
    t:SetSize(26, 26)
    t:SetPoint("CENTER")
    t:Hide()
    for _, def in ipairs(F.RING) do
        local tex = t:CreateTexture(nil, def[2])
        tex:SetAtlas(def[3])
        tex:SetAllPoints(t)
        if not def[4] then tex:Hide() end
        -- The client's rotation getter, which the fake game lacks.
        function tex:GetRotation() return rawget(self, "__rotation") or 0 end
        t[def[1]] = tex
    end
    -- rotation="180" on both half tips, the right one mirrored too.
    t.LeftSideSpinnerTip:SetRotation(math.pi)
    t.RightSideSpinnerTip:SetRotation(math.pi)
    t.RightSideSpinnerTip:SetTexCoord(1, 0, 0, 1)
    -- The two half masks (unnamed in the XML).
    local left, right = t:CreateMaskTexture(), t:CreateMaskTexture()
    for _, k in ipairs({ "LeftSideLoadBarGlow", "LeftSideLoadBar", "LeftSideSpinnerTip" }) do t[k]:AddMaskTexture(left) end
    for _, k in ipairs({ "RightSideLoadBarGlow", "RightSideLoadBar", "RightSideSpinnerTip" }) do t[k]:AddMaskTexture(right) end
    for key, def in pairs(F.ANIMS) do
        local g = t:CreateAnimationGroup()
        for _, kind in ipairs({ "Rotation", "RadialProgress", "Alpha" }) do
            local a = g:CreateAnimation(kind)
            a:SetDuration(1)
        end
        function g:Restart() self:Stop(); self:Play() end
        function g:Pause() self.__paused = true end
        g.__def = def
        t[key] = g
    end
    t.enabled, t.enabledCursorVis, t.hasOffHand = true, true, false
    -- InitForGamepad: the reticle shows with the controller UI.
    ret:Show()
    return ret
end

-- PLAYER_SWING(duration, type), as GamepadReticleSwingTimerMixin:OnEvent and
-- PlaySwingAnim do it. The animation's alpha step lands on the glow (the
-- group is setToFinalAlpha): shown here at its end, 1.
function F.Swing(ret, duration, kind)
    local t = ret.SwingTimer
    game(function()
        local anim = t.FullCircleAnim
        if t.hasOffHand then
            anim = kind == F.OFF_HAND and t.LeftSideAnim or t.RightSideAnim
        end
        for _, a in ipairs({ anim:GetAnimations() }) do a:SetDuration(duration or 2) end
        anim:Restart()
        anim.isPlaying = true
        local def = rawget(anim, "__def")
        t[def.glow]:SetAlpha(0)
        t[def.glow]:SetAlpha(1)
        t:Show()
        t:SetAlpha(1)
    end)
end

-- RefreshOffHand when the off hand weapon comes or goes.
function F.DualWield(ret, on)
    local t = ret.SwingTimer
    on = on and true or false
    if t.hasOffHand == on then return end
    game(function()
        t.hasOffHand = on
        t.LoadBarGlow:SetShown(not on)
        t.LoadBar:SetShown(not on)
        t.SpinnerTip:SetShown(not on)
        t.LeftSideLoadBarGlow:SetShown(on)
        t.LeftSideLoadBar:SetShown(on)
        t.LeftSideSpinnerTip:SetShown(on)
        t.RightSideLoadBarGlow:SetShown(on)
        t.RightSideLoadBar:SetShown(on)
        t.RightSideSpinnerTip:SetShown(on)
        t:Hide()
    end)
end

---------------------------------------------------------------------------
-- The page marks
---------------------------------------------------------------------------

F.PAGES, F.STANDARD, F.SPECIAL = 4, 3, 4      -- Constants.GamepadActionBarConstants
F.ACTIVE, F.EMPTY, F.DISABLED = 1, 2, 3       -- PageSlotState
local PAD, IMAGE_PAD = 5, 10
local TEXT_COLORS = { [1] = { 1, 0.82, 0 }, [2] = { 1, 1, 1 }, [3] = { 0.5, 0.5, 0.5 } }

-- What the fake's pages hold: a page with nothing on any bar is drawn disabled.
-- `special` = the possess bar is up with a special page (IsSpecialPageAvailableForSelection).
local units = {}
local function info(unit)
    units[unit] = units[unit] or { empty = { [1] = false, [2] = false, [3] = true, [4] = true }, special = false }
    return units[unit]
end

local function setSlotState(slot, state)
    if slot.currentState == state then return end
    local old = slot.currentState
    if slot.stateTextures then
        slot.stateTextures[old]:Hide()
        slot.stateTextures[state]:Show()
    else
        local c = TEXT_COLORS[state]
        slot.text:SetVertexColor(c[1], c[2], c[3], 1)
        if old == F.ACTIVE then slot.ActiveHighlight:Hide() end
        if state == F.ACTIVE then slot.ActiveHighlight:Show() end
    end
    slot.currentState = state
end

local function imageSlot(tracker, i)
    local slot = CreateFrame("Frame", nil, tracker)
    slot:SetSize(30, 30)
    for _, key in ipairs({ "NormalTexture", "SelectedTexture", "DisabledTexture" }) do
        local tex = slot:CreateTexture(nil, "BACKGROUND")
        tex:SetAtlas("gamepad-actionbar-numericalpage-1-" .. key:gsub("Texture", ""):lower())
        tex:SetAllPoints(slot)
        tex:Hide()
        slot[key] = tex
    end
    -- GamepadActionBarPageTrackerSlotImageMixin:Initialize
    slot.currentState = F.DISABLED
    for key, name in pairs({ DisabledTexture = "disabled", NormalTexture = "normal", SelectedTexture = "selected" }) do
        slot[key]:SetAtlas("gamepad-actionbar-numericalpage-" .. i .. "-" .. name)
        slot[key]:ClearAllPoints()
        slot[key]:SetPoint("TOPLEFT", -IMAGE_PAD, IMAGE_PAD)
        slot[key]:SetPoint("BOTTOMRIGHT", IMAGE_PAD, -IMAGE_PAD)
    end
    slot.stateTextures = { [F.DISABLED] = slot.DisabledTexture, [F.EMPTY] = slot.NormalTexture, [F.ACTIVE] = slot.SelectedTexture }
    setSlotState(slot, F.DISABLED)
    return slot
end

local function textSlot(tracker, id)
    local slot = CreateFrame("Frame", nil, tracker)
    slot:SetSize(30, 30)
    slot.Background = slot:CreateTexture(nil, "BACKGROUND")
    slot.Background:SetAtlas("gamepad-actionbar-slot-bg-empty")
    slot.Background:SetAllPoints(slot)
    slot.ActiveHighlight = slot:CreateTexture(nil, "ARTWORK")
    slot.ActiveHighlight:SetAtlas("gamepad-actionbar-slot-frame-select")
    slot.ActiveHighlight:SetAllPoints(slot)
    slot.ActiveHighlight:Hide()
    slot.text = slot:CreateFontString(nil, "ARTWORK")
    slot.text:SetText("1")
    slot.text:SetPoint("CENTER", slot, "CENTER", 0, 0)
    slot.text:SetVertexColor(0.5, 0.5, 0.5)
    -- GamepadActionBarPageTrackerSlotTextMixin:Initialize
    slot.currentState = F.DISABLED
    slot:SetPoint("TOP", 0, -6)
    slot.text:SetText(id)
    setSlotState(slot, F.DISABLED)
    return slot
end

local function refresh(unit)
    local tr, st = unit.PageTracker, info(unit)
    for _, slot in pairs(tr.slots) do
        if slot.num == tr.currentPage then
            setSlotState(slot, F.ACTIVE)
        elseif not st.empty[slot.num] then
            setSlotState(slot, F.EMPTY)
        else
            setSlotState(slot, F.DISABLED)
        end
    end
end

local function specialShown(unit)
    local tr = unit.PageTracker
    tr.specialSlot:SetShown(info(unit).special)
    local w = 2 * PAD
    for i = 1, F.PAGES do
        if tr.slots[i]:IsShown() then w = w + tr.slots[i]:GetWidth() end
    end
    tr:SetWidth(w)
end

-- The tracker on a page unit, as the XML and SetupPageTracker build it, then
-- SetInitialPageDisplay's RefreshPageTracker.
local function tracker(unit, name)
    local tr = CreateFrame("Frame", name, unit)
    unit.PageTracker = tr
    tr:SetSize(98, 40)
    tr:SetPoint("BOTTOM", unit, "TOP", 0, 20)
    tr:Hide()
    tr.SwitchPagePrompt = CreateFrame("Frame", nil, tr)
    tr.SwitchPagePrompt:SetPoint("RIGHT", tr, "LEFT", -5, 0)
    tr.currentPage = 1
    tr.pageChangeCallbacks = {}
    tr.slots = {}
    for i = 1, F.PAGES do
        local slot = i <= F.STANDARD and imageSlot(tr, i) or textSlot(tr, "S")
        slot:SetPoint("LEFT", tr, "LEFT", (i - 1) * 30 + PAD, 0)
        tr.slots[#tr.slots + 1] = slot
        slot.num = i
        if i <= F.STANDARD then tr["standardSlot" .. i] = slot end
    end
    tr.specialSlot = tr.slots[F.SPECIAL]
    tr.ChangePageButton = CreateFrame("Button", nil, tr)
    function unit:AddPageChangeCallback(cb) table.insert(self.PageTracker.pageChangeCallbacks, cb) end
    function unit:GetCurrentPage() return self.PageTracker.currentPage end
    refresh(unit)
    return tr
end

-- The main bar's tracker. `main` is fake_padbars' GamepadMainActionBarFrame,
-- or a bare one made here.
function F.Tracker(main)
    main = main or _G.GamepadMainActionBarFrame
    if not main then
        main = CreateFrame("Frame", "GamepadMainActionBarFrame", UIParent)
        main.PageUnit = CreateFrame("Frame", nil, main)
        main.PageUnit.actionBars = {}
    end
    local tr
    game(function() tr = tracker(main.PageUnit, "GamepadMainActionBarFramePageUnitPageTracker") end)
    return tr, main.PageUnit
end

-- The Edit Action Bar: its own page unit, whose tracker always shows
-- (ShowActionBarPageTracker overridden to true). The window starts shut.
function F.EditFrame()
    local f = CreateFrame("Frame", "GamepadActionBarEditFrame", UIParent)
    f:Hide()
    f.PageUnit = CreateFrame("Frame", "GamepadActionBarEditFramePageUnit", f)
    local tr
    game(function()
        tr = tracker(f.PageUnit, "GamepadActionBarEditFramePageUnitPageTracker")
        tr:Show()
        specialShown(f.PageUnit)
    end)
    return tr, f
end

-- LB+RB held or let go: GamepadMode's input modifier callback runs
-- ShowActionBarPageTracker(down).
function F.HoldBoth(unit, on)
    game(function()
        unit.PageTracker:SetShown(on and true or false)
        specialShown(unit)
    end)
end

-- SetCurrentPage(n): a page the special slot can't take is stepped past, the
-- way ChangePageButton_OnClick moves on from it.
function F.SetPage(unit, n)
    game(function()
        local tr = unit.PageTracker
        if n == F.SPECIAL and not info(unit).special then n = 1 end
        if n == tr.currentPage then return end
        tr.currentPage = n
        for _, cb in ipairs(tr.pageChangeCallbacks) do cb() end
        refresh(unit)
    end)
end

-- A possess or bonus bar with a special page comes up or goes:
-- RefreshPageTrackerSpecialPageSlotVisibility, and HandleSpecialPageActiveStateChange
-- sends the bars back to page 1 when it goes while on it.
function F.Special(unit, on)
    info(unit).special = on and true or false
    game(function() specialShown(unit) end)
    if not on and unit.PageTracker.currentPage == F.SPECIAL then F.SetPage(unit, 1) end
end

-- A page gains or loses its last action: the next RefreshPageTracker draws it
-- disabled (nothing on it) or normal.
function F.Fill(unit, page, filled)
    info(unit).empty[page] = not filled
    game(function() refresh(unit) end)
end

-- Forget the fake's page contents (between tests).
function F.Reset() units = {} end

return F
