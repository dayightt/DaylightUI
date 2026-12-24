-- The game's controller loot roll list (GamepadGroupLootRollFrame, only with the
-- controller UI on) in the Daylight UI look while the controller HUD is on: the
-- windows' panel in place of the game's (Controller › HUD: Panel behind the
-- game's controller pop-ups; with it off, no panel), no card art, the item's
-- icon in a thin shell edged in its quality
-- color, the name outlined, the timer a thin gradient line along each card's
-- bottom edge. Daylight UI's own roll cards stay off with the controller UI on
-- (RollStack.On), so this list is what a controller player rolls in.
--
-- The game still does everything: the cards, their buttons, the D-pad footer,
-- the need roll animation, the drag. Nothing is written on the game's frames;
-- what Daylight UI keeps for a card lives in tables here, keyed by the card.

local _, ns = ...
local DUI = DaylightUI
local Kit = ns.Kit
local Style, Pixel = DUI.Style, DUI.Pixel

local PadRolls = {
    FRAME = "GamepadGroupLootRollFrame",
    TIMER = 2,      -- the timer line's height, px
    TRACK = 0.5,    -- the timer's empty part (the game's black track), alpha
    -- The game's own look for what this changes (GroupLootFrame.xml), put back
    -- when the HUD is switched off.
    GAME_TIMER = { file = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar", w = 190, h = 8, x = 3, y = 2,
        color = { 1, 1, 0 } },
    GAME_ICON = 34,
    GAME_BUTTON = 32,
}
ns.PadRolls = PadRolls

local cards = setmetatable({}, { __mode = "k" }) -- card -> what Daylight UI added to it
local lists = setmetatable({}, { __mode = "k" }) -- list -> { on } once wired
local erasers = setmetatable({}, { __mode = "k" }) -- frame -> its see-through mask

function PadRolls.On()
    return DUI.Pad.HudOn ~= nil and DUI.Pad.HudOn() == true
end

-- For tests.
function PadRolls.Of(card) return cards[card] end

-- Art the game paints again on every refresh (a card's border takes the quality
-- color each time, which brings its alpha back) is hidden by a see-through
-- mask, which holds whatever the game does and comes off again.
local function erase(tex, on)
    if type(tex) ~= "table" or not tex.AddMaskTexture then return end
    local owner = tex:GetParent()
    local mask = erasers[owner]
    if on and not mask then
        mask = owner:CreateMaskTexture()
        mask:SetTexture(Kit.ERASE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(owner)
        erasers[owner] = mask
    end
    if not mask then return end
    local has = false
    for i = 1, tex:GetNumMaskTextures() do
        if tex:GetMaskTexture(i) == mask then has = true end
    end
    if on and not has then
        tex:AddMaskTexture(mask)
    elseif not on and has then
        tex:RemoveMaskTexture(mask)
    end
end

local function outline(fs)
    Style.HoldFont(fs, false)
    Style.DressText(fs, Style.SIZE.small, { outline = "OUTLINE" })
end

-- Back to the font the game's template gives it.
local function gameFont(fs, ink)
    Style.HoldFont(fs, true)
    local font = _G.GameFontNormal
    if type(font) ~= "table" then return end
    fs:SetFontObject(font)
    if ink and font.GetTextColor then fs:SetTextColor(font:GetTextColor()) end
end

-- For tests.
function PadRolls.Back(list) return lists[list] and lists[list].back end

-- The panel is on (padHud.panels, shared with the spell and pet wheels' disc).
function PadRolls.BackOn() return DUI:Get("ActionBars", "padHud.panels") ~= false end

-- The panel fades in as the list comes up, and out after it goes.
local function showBack(l, list, on)
    local back = l.back
    local want = on and PadRolls.BackOn() and list:IsShown()
    local M = DUI.Motion
    if want then
        if back:IsShown() and not l.leaving then return end
        l.leaving = nil
        M.Tween(back, 0, 0, 0)
        back:Show()
        M.Fade(back, 0, 1, M.FAST)
    elseif back:IsShown() and not l.leaving then
        if not M.On() then back:Hide(); return end
        l.leaving = true
        M.Tween(back, back:GetAlpha(), 0, M.FAST, function(a) back:SetAlpha(a) end, function()
            if l.leaving then l.leaving = nil; back:Hide(); back:SetAlpha(1) end
        end)
    end
end
PadRolls.ShowBack = showBack

-- The list's panel: its art out of sight, its title a quiet label.
function PadRolls.List(list)
    local l = lists[list]
    if not l then return end
    local on = PadRolls.On()
    local title = type(list.TitleContainer) == "table" and list.TitleContainer.TitleText
    -- The windows' panel (background, border, opacity: General's look) under the
    -- cards. A frame of Daylight UI's outside the list (a shell's own scripts
    -- inside the list would make the game go over it again), held on the list's
    -- spot, a step below it. Made once, out of a fight.
    if on and not l.back and not (InCombatLockdown and InCombatLockdown()) then
        local back = CreateFrame("Frame", nil, UIParent)
        back:SetAllPoints(list)
        back:SetFrameStrata(list:GetFrameStrata())
        back:SetFrameLevel(math.max(0, list:GetFrameLevel() - 1))
        Style.Shell(back, { window = true })
        l.back = back
    end
    if l.back then showBack(l, list, on) end
    if on then
        Kit.Hide(list.NineSlice)
        Kit.Hide(list.Bg)
        if type(title) == "table" then
            outline(title)
            Style.InkText(title, "LABEL")
        end
    elseif l.on then
        for _, key in ipairs({ "NineSlice", "Bg" }) do
            if type(list[key]) == "table" then list[key]:SetAlpha(1) end
        end
        if type(title) == "table" then gameFont(title, true) end
    end
    l.on = on
end

-- The game positions the timer only in its XML, and its Lua never places it
-- again (only its level, range and value), so it can lie along the bottom edge.
local function timerLine(card, timer)
    timer:ClearAllPoints()
    timer:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 0, 0)
    timer:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 0, 0)
    timer:SetHeight(Pixel.Px(card, PadRolls.TIMER))
    if type(timer.Background) == "table" then timer.Background:SetAlpha(PadRolls.TRACK) end
    -- With General's gradients off the gradient is a flat color on Daylight UI's fill.
    if not Style.SetBarGradient(timer, true) then timer:SetStatusBarTexture(Style.BarFile()) end
end

local function gameTimer(card, timer)
    local g = PadRolls.GAME_TIMER
    Style.SetBarGradient(timer, false)
    timer:SetStatusBarTexture(g.file)
    timer:SetStatusBarColor(g.color[1], g.color[2], g.color[3])
    timer:ClearAllPoints()
    timer:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", g.x, g.y)
    timer:SetSize(g.w, g.h)
    if type(timer.Background) == "table" then timer.Background:SetAlpha(1) end
end

local function buttonsOf(card)
    local box = card.LootButtonContainer
    if type(box) ~= "table" then return {} end
    return { box.NeedButton, box.GreedButton, box.TransmogButton, box.PassButton }
end

-- The pieces that make frames: once per card, never inside the list's own
-- refresh (each frame made inside a window on the controller's list makes the
-- game go over that whole window again) and never in a fight.
local function make(card, c, list)
    if c.shell or (InCombatLockdown and InCombatLockdown()) then return end
    local icon = card.IconFrame
    if type(icon) ~= "table" then return end
    c.shell = Style.Shell(icon, { lean = true, borderPx = 1, quiet = true })
    -- The roll buttons as the mouse popups' (Packs/System.lua), quietly: the
    -- game shows, hides, enables and disables them inside its own refresh.
    local pad = ns.LootRoll and ns.LootRoll.BUTTON_PAD
    for _, b in ipairs(buttonsOf(card)) do Kit.ArtButton(b, pad, list) end
end

-- The shell draws its edge behind what's on the icon's frame, and the game's icon
-- covers that whole frame, so the icon moves in by the edge's width. The game
-- stands the roll buttons close together, with only empty art overlapping; the
-- boxes made that show, so they take the mouse popups' smaller size.
local function fit(card, c, on)
    local frame = card.IconFrame
    local px = on and Pixel.Px(frame, 1) or 0   -- changes with the UI scale
    if (c.fit or 0) == px then return end
    c.fit = px
    local icon = frame.Icon
    if type(icon) == "table" then
        icon:ClearAllPoints()
        if on then
            icon:SetPoint("TOPLEFT", frame, "TOPLEFT", px, -px)
            icon:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -px, px)
        else
            icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            icon:SetSize(PadRolls.GAME_ICON, PadRolls.GAME_ICON)
        end
    end
    local size = on and ns.LootRoll and ns.LootRoll.BUTTON or PadRolls.GAME_BUTTON
    for _, b in pairs(buttonsOf(card)) do b:SetSize(size, size) end
end

-- One card, every time the list fills it. full: the list's pass the frame after
-- (allowed to make the card's pieces); otherwise the game is filling it now.
function PadRolls.Card(card, list, full)
    if type(card) ~= "table" or not card.GetObjectType then return end
    if card.IsForbidden and card:IsForbidden() then return end
    local c = cards[card]
    if not PadRolls.On() then
        if c and c.on then PadRolls.Undress(card, c) end
        return
    end
    if not c then
        c = {}
        cards[card] = c
    end
    if full then
        make(card, c, list)
        if c.shell then fit(card, c, true) end
        if not c.shell and InCombatLockdown and InCombatLockdown() then
            DUI.AfterCombat(PadRolls.Refresh, "skins:padrolls")
        end
    end
    local icon = card.IconFrame
    erase(card.Background, true)
    erase(card.Border, true)
    if type(icon) == "table" then
        erase(icon.Border, true)
        if type(icon.Icon) == "table" then Style.CropIcon(icon.Icon) end
    end
    -- The quality color, as the game painted the name with it just now.
    if c.shell and type(card.Name) == "table" then
        local r, g, b = card.Name:GetVertexColor()
        if type(r) == "number" then
            Style.HideShell(c.shell, false)
            -- A table of its own: the shell keeps the one it's given.
            Style.SetShellColors(c.shell, { r, g, b })
        end
    end
    if not c.on then
        if type(card.Name) == "table" then outline(card.Name) end
        if type(card.Timer) == "table" then timerLine(card, card.Timer) end
        c.on = true
    elseif type(card.Timer) == "table" then
        -- A General change can turn the gradient into a flat color and back.
        if not Style.SetBarGradient(card.Timer, true) then card.Timer:SetStatusBarTexture(Style.BarFile()) end
    end
end

-- The HUD switched off: the card as the game draws it. The roll buttons keep
-- the button look until a reload (it has no way back).
function PadRolls.Undress(card, c)
    c.on = false
    local icon = card.IconFrame
    erase(card.Background, false)
    erase(card.Border, false)
    if type(icon) == "table" then
        erase(icon.Border, false)
        if type(icon.Icon) == "table" then icon.Icon:SetTexCoord(0, 1, 0, 1) end
    end
    Style.HideShell(c.shell, true)
    if c.shell then fit(card, c, false) end
    if type(card.Name) == "table" then gameFont(card.Name, false) end
    if type(card.Timer) == "table" then gameTimer(card, card.Timer) end
end

local function wire(list)
    if lists[list] then return end
    lists[list] = {}
    local box = list.ScrollBox
    if type(box) ~= "table" then return end
    -- The frame after each list update, every card shown: the list's own
    -- callbacks, never a hook on its methods.
    Kit.EachRow(box, function(card) PadRolls.Card(card, list, true) end, "padrolls")
    -- As the game fills each card, so a reused card never shows the last
    -- roll's quality for a frame. Run by the list after its initializer.
    local mixin = _G.ScrollBoxListMixin
    local event = type(mixin) == "table" and type(mixin.Event) == "table" and mixin.Event.OnInitializedFrame
    if event and type(box.RegisterCallback) == "function" then
        box:RegisterCallback(event, function(_, card) DUI.SafeCall(PadRolls.Card, card, list, false) end, PadRolls)
    end
    if list.HookScript then
        list:HookScript("OnShow", function() DUI.SafeCall(PadRolls.List, list) end)
        -- The panel outside the list goes with it.
        list:HookScript("OnHide", function()
            local l = lists[list]
            if l and l.back then DUI.SafeCall(showBack, l, list, false) end
        end)
    end
end

function PadRolls.Refresh()
    local list = _G[PadRolls.FRAME]
    if type(list) ~= "table" or not list.GetObjectType then return end
    if list.IsForbidden and list:IsForbidden() then return end
    if PadRolls.On() then wire(list) end
    if not lists[list] then return end
    PadRolls.List(list)
    local box = list.ScrollBox
    if type(box) ~= "table" or not box.ForEachFrame then return end
    -- A list never filled has no view yet, and the game's ForEachFrame asks it.
    if box.GetView and not box:GetView() then return end
    box:ForEachFrame(function(card) DUI.SafeCall(PadRolls.Card, card, list, true) end)
end

DUI.On("PadHudChanged", function() DUI.SafeCall(PadRolls.Refresh) end)
DUI.On("StyleChanged", function() DUI.SafeCall(PadRolls.Refresh) end)
DUI.On("SettingChanged", function(scope, path)
    if scope == "ActionBars" and path == "padHud.panels" then DUI.SafeCall(PadRolls.Refresh) end
end)
DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function() DUI.SafeCall(PadRolls.Refresh) end)
