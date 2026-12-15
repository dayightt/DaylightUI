-- The game's controller loot roll list, GamepadGroupLootRollFrame, as
-- Blizzard_UIPanels_Game/Mainline/GroupLootFrame.xml builds it (the list on
-- DefaultPanelFlatTemplate, each card GamepadGroupLootRollFrameTemplate on
-- GroupLootFrameBaseTemplate) and as GroupLootFrame.lua drives it: the list's
-- mixin (AddRoll, RemoveRoll, DoFullRefresh, OnShow, OnHide, OnEvent), the
-- element initializer, GroupLootFrame_SetupItemDisplay, the need roll
-- animation and the roll buttons' OnClick. Each step writes what the game's Lua
-- writes at that moment.
--
-- Stand-ins, not the game's code: the ScrollBox (frames acquired and shown,
-- then every initializer followed by OnInitializedFrame, then OnUpdate, the
-- order of ScrollBoxListView.lua; the pool hands back the frame released last),
-- SmartNavigation (focus is only noted), and the 5 s callback container
-- (a plain C_Timer function). The card's own CANCEL_LOOT_ROLL handling, which
-- goes through GroupLootContainer, isn't copied: the list removes its rolls.
local stub = require("stub")

local PR = {}

local EXTENT, SPACING, PAD, BASE_HEIGHT = 67, 8, 7, 45
local MAX_ITEMS = 4
local BAR_FILE = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar"

-- The game's item quality colors (ColorManager), the ones the tests use.
PR.QUALITY = {
    [2] = { r = 0.12, g = 1, b = 0 },
    [3] = { r = 0, g = 0.44, b = 0.87 },
    [4] = { r = 0.64, g = 0.21, b = 0.93 },
}

local boxes = setmetatable({}, { __mode = "k" }) -- ScrollBox -> its stand-in state

-- What the tests check the game's own scripts against.
PR.scripts = {}

local function rollButton(container, key, id, kind)
    local b = CreateFrame("Button", nil, container)
    b:SetSize(32, 32)
    b:SetID(id)
    local normal = b:CreateTexture(nil, "ARTWORK")
    normal:SetAtlas("lootroll-toast-icon-" .. kind .. "-up")
    normal:SetAllPoints(b)
    local high = b:CreateTexture(nil, "HIGHLIGHT")
    high:SetAtlas("lootroll-toast-icon-" .. kind .. "-highlight")
    high:SetBlendMode("ADD")
    high:SetAllPoints(b)
    local pushed = b:CreateTexture(nil, "ARTWORK")
    pushed:SetAtlas("lootroll-toast-icon-" .. kind .. "-down")
    pushed:SetAllPoints(b)
    pushed:Hide()
    -- The client's Button getters for the XML's Normal/Highlight/PushedTexture.
    function b:GetNormalTexture() return normal end
    function b:GetHighlightTexture() return high end
    function b:GetPushedTexture() return pushed end
    function b:GetDisabledTexture() return nil end
    -- LootRollButtonTemplate.
    local function click(self) _G.RollOnLoot(self:GetParent():GetParent().rollID, self:GetID()) end
    b:SetScript("OnClick", click)
    b:SetScript("OnEnter", function() end)
    b:SetScript("OnLeave", function() end)
    PR.scripts[b] = click
    container[key] = b
    container.LootButtons = container.LootButtons or {}
    table.insert(container.LootButtons, b)
    return b
end

local function enableButton(button)
    button:Enable()
    button:SetAlpha(1.0)
    button:GetNormalTexture():SetDesaturated(false)
end

local function disableButton(button)
    button:Disable()
    button:SetAlpha(0.35)
    button:GetNormalTexture():SetDesaturated(true)
end

-- GroupLootFrame_SetupItemDisplay, line for line.
function PR.SetupItemDisplay(self)
    if not self.rollID then return false end
    local texture, name, count, quality, _, canNeed, canGreed, _, reasonNeed, reasonGreed, _, _, canTransmog = GetLootRollItemInfo(self.rollID)
    if name == nil then return false end
    self.IconFrame.Icon:SetTexture(texture)
    self.IconFrame.Border:SetAtlas(ColorManager.GetAtlasDataForLootBorderItemQuality(quality) or ColorManager.GetAtlasDataForLootBorderItemQuality(Enum.ItemQuality.Uncommon))
    self.Name:SetText(name)
    local colorData = ColorManager.GetColorDataForItemQuality(quality)
    if colorData then
        self.Name:SetVertexColor(colorData.r, colorData.g, colorData.b)
        self.Border:SetVertexColor(colorData.r, colorData.g, colorData.b)
    end
    if count > 1 then
        self.IconFrame.Count:SetText(count)
        self.IconFrame.Count:Show()
    else
        self.IconFrame.Count:Hide()
    end
    local box = self.LootButtonContainer
    if canNeed then
        enableButton(box.NeedButton)
        box.NeedButton.reason = nil
    else
        disableButton(box.NeedButton)
        box.NeedButton.reason = "reason" .. tostring(reasonNeed)
    end
    if canTransmog then
        box.TransmogButton:Show()
        box.GreedButton:Hide()
    else
        box.TransmogButton:Hide()
        box.GreedButton:Show()
        if canGreed then
            enableButton(box.GreedButton)
            box.GreedButton.reason = nil
        else
            disableButton(box.GreedButton)
            box.GreedButton.reason = "reason" .. tostring(reasonGreed)
        end
    end
    self.Timer:SetFrameLevel(self:GetFrameLevel() - 1)
    self.canNeed = canNeed
    self.canGreed = canGreed
    self.canTransmog = canTransmog
    return true
end

local function stopNeedAnimation(self)
    for _, button in ipairs(self.LootButtonContainer.LootButtons) do button:Show() end
    self.NeedRollAnim:Hide()
    self.NeedRollAnim.Animation:Stop()
    if self.NeedRollAnimFinishedCallback then
        self.NeedRollAnimFinishedCallback:Cancel()
        self.NeedRollAnimFinishedCallback = nil
    end
end

-- GroupLootFrame_StartNeedAnimation.
function PR.StartNeedAnimation(self, roll, isWinning)
    self.Timer:SetValue(0)
    for _, button in ipairs(self.LootButtonContainer.LootButtons) do button:Hide() end
    PlaySound(isWinning and SOUNDKIT.UI_NEED_ROLL_POSITIVE or SOUNDKIT.UI_NEED_ROLL_NEGATIVE)
    self.NeedRollAnim:Show()
    local color = isWinning and GREEN_FONT_COLOR or RED_FONT_COLOR
    self.NeedRollAnim.RollNumber:SetText(color:WrapTextInColorCode(roll))
    self.NeedRollAnim.Animation:Restart()
    local cb = { Cancel = function(c) c.cancelled = true end }
    self.NeedRollAnimFinishedCallback = cb
    C_Timer.After(5, function() if not cb.cancelled then PR.removedByAnim = (PR.removedByAnim or 0) + 1 end end)
end

-- GamepadGroupLootRollFrameTemplate.
local function card(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:Hide()
    f:SetSize(277, 67)
    f.smartNavigationIgnored = true
    -- DefaultDialogPanelTemplate.
    f.FrameGlow = CreateFrame("Frame", nil, f)
    f.FrameGlow:Hide()
    f.Background = f:CreateTexture(nil, "BACKGROUND")
    f.Background:SetTexture("Interface\\LootFrame\\LootToast")
    f.Background:SetAllPoints(f)
    f.Border = f:CreateTexture(nil, "BORDER")
    f.Border:SetTexture("Interface\\LootFrame\\LootToast")
    f.Border:SetSize(286, 76)
    f.Border:SetPoint("CENTER", f, "CENTER", 0, 0)
    f.Name = f:CreateFontString(nil, "ARTWORK")
    f.Name:SetFontObject(_G.GameFontNormal)
    f.Name:SetSize(125, 30)
    f.Name:SetPoint("TOPLEFT", f.Background, "TOPLEFT", 60, -15)
    f.Name:SetText("Item Name")

    local icon = CreateFrame("Button", nil, f)
    icon:SetSize(34, 34)
    icon:SetPoint("TOPLEFT", f.Background, "TOPLEFT", 10, -11)
    icon.Icon = icon:CreateTexture(nil, "ARTWORK")
    icon.Icon:SetSize(34, 34)
    icon.Icon:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    icon.Count = icon:CreateFontString(nil, "OVERLAY")
    icon.Count:SetFontObject(_G.GameFontNormal)
    icon.Count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -5, 0)
    icon.Count:Hide()
    icon.Border = icon:CreateTexture(nil, "OVERLAY")
    icon.Border:SetAtlas("loottoast-itemborder-green")
    icon.Border:SetSize(42, 42)
    icon.Border:SetPoint("CENTER", icon, "CENTER", 0, -2)
    icon.hasItem = 1
    icon:SetScript("OnEnter", function() end)
    icon:SetScript("OnLeave", function() end)
    f.IconFrame = icon

    local timer = CreateFrame("StatusBar", nil, f)
    timer:SetSize(190, 8)
    timer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 3, 2)
    timer.Background = timer:CreateTexture(nil, "BACKGROUND")
    timer.Background:SetAllPoints(timer)
    timer.Background:SetColorTexture(0, 0, 0)
    timer:SetStatusBarTexture(BAR_FILE)
    timer:SetStatusBarColor(1.0, 1.0, 0)
    timer:SetMinMaxValues(0, 60000)
    timer:SetValue(0)
    f.Timer = timer

    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("LEFT", f.Name, "RIGHT", 3, 0)
    box:SetPoint("TOP", f, "TOP", 0, 0)
    box:SetPoint("BOTTOMRIGHT", f.Background, "BOTTOMRIGHT", 0, 0)
    f.LootButtonContainer = box
    rollButton(box, "NeedButton", 1, "need"):SetPoint("BOTTOM", box, "BOTTOM", 0, 1)
    rollButton(box, "PassButton", 0, "pass"):SetPoint("RIGHT", box, "RIGHT", -3, 10)
    rollButton(box, "GreedButton", 2, "greed"):SetPoint("LEFT", box, "LEFT", 10, 10)
    rollButton(box, "TransmogButton", 4, "transmog"):SetPoint("LEFT", box, "LEFT", 10, 10)

    local anim = CreateFrame("Frame", nil, f)
    anim:Hide()
    anim:SetSize(128, 128)
    anim:SetPoint("CENTER", box.NeedButton, "CENTER", 5, 0)
    anim.RollNumber = anim:CreateFontString(nil, "ARTWORK")
    anim.RollNumber:SetPoint("CENTER", anim, "CENTER", 13, -13)
    anim.DiceGlow = anim:CreateTexture(nil, "ARTWORK")
    anim.DiceGlow:SetAtlas("lootroll-animdiceglow")
    anim.DiceRoll = anim:CreateTexture(nil, "ARTWORK")
    anim.DiceRoll:SetAtlas("lootroll-animdice")
    anim.Animation = anim:CreateAnimationGroup()
    -- The client's Restart: stop, then play from the start.
    function anim.Animation:Restart() self:Stop(); self:Play() end
    f.NeedRollAnim = anim

    -- GroupLootFrame_OnShow / OnHide (the card's own events aren't copied: see the top).
    f:SetScript("OnShow", function(self) PR.SetupItemDisplay(self) end)
    f:SetScript("OnHide", function(self)
        stopNeedAnimation(self)
        self.canNeed = nil
        self.canGreed = nil
        self.canTransmog = nil
        if InputUtil and InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:FrameHidden(self) end
    end)
    PR.made = (PR.made or 0) + 1
    return f
end

-- GamepadGroupLootFrame_SetupGamepad: what it writes on the card (its footer,
-- built from the game's prompted bindings, is only stood in for).
local function setupGamepad(self)
    self.gamepadFooter = { stand = true }
    self.FocusEnter = function() end
    self.FocusExit = function() end
end

local function scrollBox(list)
    local b = CreateFrame("Frame", nil, list)
    b:SetPoint("TOPLEFT", list, "TOPLEFT", 6, -25)
    b:SetPoint("BOTTOMRIGHT", list, "BOTTOMLEFT", 300, 4)
    b:SetSize(294, 316)
    b.ScrollTarget = CreateFrame("Frame", nil, b)
    b.ScrollTarget:SetAllPoints(b)
    local s = { frames = {}, pool = {}, callbacks = {}, data = {} }
    boxes[b] = s
    -- CallbackRegistryMixin.
    function b:RegisterCallback(event, fn, owner)
        s.callbacks[event] = s.callbacks[event] or {}
        s.callbacks[event][owner] = fn
    end
    function b:TriggerEvent(event, ...)
        for owner, fn in pairs(s.callbacks[event] or {}) do fn(owner, ...) end
    end
    function b:GetView() return s.view end
    function b:ForEachFrame(fn) for _, f in ipairs(s.frames) do fn(f) end end
    function b:FindFrameByPredicate(pred)
        for _, f in ipairs(s.frames) do if pred(f) then return f end end
    end
    function b:GetDataProviderSize() return #s.data end
    function b:FindElementData(i) return s.data[i] end
    function b:FindFrame(data)
        for i, f in ipairs(s.frames) do if s.data[i] == data then return f end end
    end
    function b:ScrollToElementDataIndex() end
    function b:GetScrollPercentage() return 0 end
    function b:SetScrollPercentage() end
    local function release()
        for _, f in ipairs(s.frames) do
            f:Hide()
            f:ClearAllPoints()
            s.pool[#s.pool + 1] = f
        end
        s.frames = {}
    end
    function b:RemoveDataProvider()
        release()
        s.data = {}
    end
    function b:SetDataProvider(data)
        release()
        s.data = data
        for i = 1, #data do
            local f = table.remove(s.pool) or card(b.ScrollTarget)
            s.frames[i] = f
            f:SetSize(294 - 2 * PAD, EXTENT)
            f:Show()
            b:TriggerEvent("OnAcquiredFrame", f, data[i])
        end
        for i, f in ipairs(s.frames) do
            f:SetPoint("TOPLEFT", b.ScrollTarget, "TOPLEFT", PAD, -PAD - (i - 1) * (EXTENT + SPACING))
        end
        for i, f in ipairs(s.frames) do
            s.initializer(f, data[i])
            b:TriggerEvent("OnInitializedFrame", f, data[i])
        end
        b:TriggerEvent("OnUpdate")
    end
    return b
end

-- GamepadGroupLootRollFrame and GamepadGroupLootRollFrameMixin.
local function list()
    local f = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
    f:Hide()
    f:SetSize(300, 345)
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 38, -347)
    f.panelWidth = 300
    f.layoutType = "ButtonFrameTemplateNoPortrait"
    -- DefaultPanelBaseTemplate + DefaultPanelFlatTemplate.
    f.NineSlice = CreateFrame("Frame", nil, f)
    f.NineSlice:SetAllPoints(f)
    f.FrameGlow = CreateFrame("Frame", nil, f)
    f.FrameGlow:Hide()
    f.TitleContainer = CreateFrame("Frame", nil, f)
    f.TitleContainer:SetPoint("TOPLEFT", f, "TOPLEFT", 30, -1)
    f.TitleContainer:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -1)
    f.TitleContainer:SetHeight(20)
    f.TitleContainer.TitleText = f.TitleContainer:CreateFontString("GamepadGroupLootRollFrameTitleText", "OVERLAY")
    f.TitleContainer.TitleText:SetFontObject(_G.GameFontNormal)
    f.Bg = CreateFrame("Frame", "GamepadGroupLootRollFrameBg", f)
    f.Bg:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -20)
    f.Bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
    f.Bg.TopSection = f.Bg:CreateTexture(nil, "BACKGROUND")
    f.ScrollBox = scrollBox(f)
    f.ScrollBar = CreateFrame("Frame", nil, f)

    local function clamp(self)
        local n = #self.waitingRolls
        if n == 0 then self.selectedRollIndex = nil return end
        if not self.selectedRollIndex or self.selectedRollIndex < 1 then
            self.selectedRollIndex = 1
        elseif self.selectedRollIndex > n then
            self.selectedRollIndex = n
        end
    end
    function f:DoFullRefresh()
        local data, shown = {}, 0
        for i, d in ipairs(self.waitingRolls) do
            if i > MAX_ITEMS then break end
            data[#data + 1] = { rollID = d.rollID, rollTime = d.rollTime }
            shown = shown + 1
        end
        self:SetHeight(BASE_HEIGHT + shown * (EXTENT + SPACING))
        self.ScrollBox:SetDataProvider(data)
    end
    function f:FocusGamepad() PR.focused = (PR.focused or 0) + 1 end
    function f:UnfocusGamepad() GameTooltip:Hide() end
    function f:AddRoll(rollID, rollTime)
        table.insert(self.waitingRolls, { rollID = rollID, rollTime = rollTime })
        clamp(self)
    end
    function f:GetNumWaitingRolls() return #self.waitingRolls end
    function f:RemoveRoll(rollID)
        for i, d in ipairs(self.waitingRolls) do
            if d.rollID == rollID then
                table.remove(self.waitingRolls, i)
                self.selectedRollIndex = i - 1
                break
            end
        end
        clamp(self)
        if self:GetNumWaitingRolls() == 0 then
            self:Hide()
            return
        end
        if self:IsShown() then
            self:UnfocusGamepad()
            self:DoFullRefresh()
            self:FocusGamepad()
        end
    end
    function f:RemoveAllRolls()
        self.waitingRolls = {}
        self.selectedRollIndex = nil
        self:Hide()
    end

    -- OnLoad: InitRegions, InitScrollBox (the element initializer below).
    f.waitingRolls = {}
    f.selectedRollIndex = 1
    f.TitleContainer.TitleText:SetText(LOOT_ROLLS)
    boxes[f.ScrollBox].view = { stand = true }
    boxes[f.ScrollBox].initializer = function(frame, data)
        frame.rollID = data.rollID
        frame.rollTime = data.rollTime
        frame.rollListFrame = f
        frame.Timer:SetMinMaxValues(0, data.rollTime)
        if not frame.gamepadFooter then setupGamepad(frame) end
        PR.SetupItemDisplay(frame)
    end
    f.ScrollBar:Hide()

    f:SetScript("OnShow", function(self)
        GamepadMode.FrameControlsManager:AddToFrameGroup(self, "NeedGreed")
        GamepadMode.FrameControlsManager:SkipGamepadAutoFocus(self)
        self:DoFullRefresh()
        GamepadMode.FrameControlsManager:FrameShown(self, true)
        self:FocusGamepad()
    end)
    f:SetScript("OnHide", function(self)
        GamepadMode.FrameControlsManager:FrameHidden(self)
        self.ScrollBox:RemoveDataProvider()
    end)
    local function dragStart(self) self:StartMoving() end
    local function dragStop(self) self:StopMovingOrSizing() end
    f:SetScript("OnDragStart", dragStart)
    f:SetScript("OnDragStop", dragStop)
    PR.scripts[f] = { dragStart, dragStop }
    f:SetScript("OnEvent", function(self, event, ...)
        if event == "START_LOOT_ROLL" then
            local rollID, rollTime = ...
            if rollID and rollTime then
                self:AddRoll(rollID, rollTime)
                if not self:IsShown() then
                    self:Show()
                else
                    self:UnfocusGamepad()
                    self:DoFullRefresh()
                    self:FocusGamepad()
                end
            end
        elseif event == "PLAYER_ENTERING_WORLD" then
            -- Rolls still open come back through GetActiveLootRollIDs, which the
            -- fake world answers empty (no roll survives a test's zone change).
            self.waitingRolls = {}
            self.selectedRollIndex = nil
        elseif event == "CANCEL_LOOT_ROLL" then
            self:RemoveRoll((...))
        elseif event == "CANCEL_ALL_LOOT_ROLLS" then
            self:RemoveAllRolls()
        elseif event == "MAIN_SPEC_NEED_ROLL" then
            local rollID, roll, isWinning = ...
            local c = self.ScrollBox:FindFrameByPredicate(function(frame) return frame.rollID == rollID end)
            if c then PR.StartNeedAnimation(c, roll, isWinning) end
            C_Timer.After(5, function() self:RemoveRoll(rollID) end)
        end
    end)
    -- InitializeGamepad: FrameUtil.RegisterFrameForEvents(self, GameplayGroupLootEvents).
    for _, e in ipairs({ "START_LOOT_ROLL", "PLAYER_ENTERING_WORLD", "CANCEL_LOOT_ROLL", "CANCEL_ALL_LOOT_ROLLS", "MAIN_SPEC_NEED_ROLL" }) do
        f:RegisterEvent(e)
    end
    return f
end

-- The controller UI on, with the frame controls manager the list talks to.
function PR.Controller()
    _G.GamepadMode = { FrameControlsManager = {
        shownFrames = {},
        FrameShown = function() end,
        FrameHidden = function() end,
        AddToFrameGroup = function() end,
        SkipGamepadAutoFocus = function() end,
    } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
end

-- Run inside stub.Load's `before`: the game makes the list with its other loot
-- frames, before any addon loads.
function PR.Install()
    PR.items, PR.left, PR.rolled, PR.sounds, PR.scripts = {}, {}, {}, {}, {}
    PR.made, PR.removedByAnim, PR.focused = 0, 0, 0
    local saved = {}
    for _, k in ipairs({ "ScrollBoxListMixin", "ColorManager", "GetLootRollItemInfo", "GetLootRollTimeLeft", "RollOnLoot",
        "PlaySound", "SOUNDKIT", "GREEN_FONT_COLOR", "RED_FONT_COLOR", "LOOT_ROLLS", "GameFontNormal", "GameTooltip" }) do
        saved[k] = _G[k]
    end
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function()
        for k, v in pairs(saved) do _G[k] = v end
        _G.GamepadGroupLootRollFrame = nil
    end
    _G.ScrollBoxListMixin = { Event = { OnUpdate = "OnUpdate", OnInitializedFrame = "OnInitializedFrame",
        OnAcquiredFrame = "OnAcquiredFrame" } }
    Enum.ItemQuality = Enum.ItemQuality or {}
    Enum.ItemQuality.Uncommon = Enum.ItemQuality.Uncommon or 2
    _G.ColorManager = {
        GetAtlasDataForLootBorderItemQuality = function(q) return "loottoast-itemborder-" .. tostring(q) end,
        GetColorDataForItemQuality = function(q) return PR.QUALITY[q] end,
    }
    -- GetLootRollItemInfo's returns: texture, name, count, quality, bindOnPickUp,
    -- canNeed, canGreed, canDisenchant, reasonNeed, reasonGreed, reasonDisenchant,
    -- deSkillRequired, canTransmog.
    _G.GetLootRollItemInfo = function(id)
        local i = PR.items[id]
        if not i then return nil end
        return i.icon or 134400, i.name, i.count or 1, i.quality or 2, i.bop == true, i.canNeed ~= false,
            i.canGreed ~= false, false, 0, 0, 0, 0, i.canTransmog == true
    end
    _G.GetLootRollTimeLeft = function(id) return PR.left[id] or 0 end
    _G.RollOnLoot = function(id, kind) PR.rolled[#PR.rolled + 1] = { id, kind } end
    _G.PlaySound = function(kit) PR.sounds[#PR.sounds + 1] = kit end
    _G.SOUNDKIT = setmetatable({ UI_NEED_ROLL_POSITIVE = 211001, UI_NEED_ROLL_NEGATIVE = 211002 }, { __index = saved.SOUNDKIT })
    local function wrap(hex) return { WrapTextInColorCode = function(_, text) return "|cff" .. hex .. tostring(text) .. "|r" end } end
    _G.GREEN_FONT_COLOR, _G.RED_FONT_COLOR = wrap("19ff19"), wrap("ff2020")
    _G.LOOT_ROLLS = "Loot Rolls"
    if type(_G.GameTooltip) ~= "table" then _G.GameTooltip = CreateFrame("Frame", "GameTooltip", UIParent) end
    -- The game's GameFontNormal (Fonts.xml): Friz Quadrata 12, gold.
    local font = CreateFont("GameFontNormal")
    font:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
    font:SetTextColor(1, 0.82, 0)
    if not _G.GroupLootContainer then CreateFrame("Frame", "GroupLootContainer", UIParent) end
    PR.list = list()
    return PR.list
end

-- A roll's item, as GetLootRollItemInfo will answer for it.
function PR.Item(rollID, info) PR.items[rollID] = info end

-- The server's events, delivered as the client does.
function PR.Start(rollID, rollTime) stub.FireEvent("START_LOOT_ROLL", rollID, rollTime or 60000) end
function PR.Cancel(rollID) stub.FireEvent("CANCEL_LOOT_ROLL", rollID) end
function PR.NeedRoll(rollID, roll, isWinning) stub.FireEvent("MAIN_SPEC_NEED_ROLL", rollID, roll, isWinning) end

-- The cards the list shows now, top first.
function PR.Cards()
    local out = {}
    PR.list.ScrollBox:ForEachFrame(function(f) out[#out + 1] = f end)
    return out
end

-- The card showing a roll.
function PR.CardOf(rollID)
    return PR.list.ScrollBox:FindFrameByPredicate(function(f) return f.rollID == rollID end)
end

-- Every field on a frame and its keyed pieces (not the fake game's own "__"
-- ones), as "path.key", to compare what was written on them.
function PR.Fields(root, name, depth)
    local out, seen = {}, {}
    local function walk(obj, path, d)
        seen[obj] = true
        for k, v in pairs(obj) do
            if type(k) == "string" and k:sub(1, 2) ~= "__" then
                out[path .. "." .. k] = true
                if type(v) == "table" and not seen[v] and d > 0 and rawget(v, "__type") then walk(v, path .. "." .. k, d - 1) end
            end
        end
    end
    seen[PR.list] = root ~= PR.list or nil
    walk(root, name, depth or 4)
    return out
end

return PR
