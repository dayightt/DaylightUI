local stub = require("stub")

T.test("no GameMenuFrame yet: nothing errors", function()
    T.noerror(function() stub.Load() end)
end)

T.test("a menu with its own button list: ours joins it, right above AddOns", function()
    local DUI = stub.Load({ login = false })
    _G.ADDONS = "AddOns"
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    local active, dirty = {}, false
    menu.buttonPool = { EnumerateActive = function() local i = 0 return function() i = i + 1 return active[i] end end }
    function menu:AddButton(text, fn)
        local b = CreateFrame("Button", nil, self)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        b.layoutIndex = #active + 1
        active[#active + 1] = b
        return b
    end
    function menu:MarkDirty() dirty = true end
    function menu:InitButtons()
        active = {}
        self:AddButton("Options"); self:AddButton("AddOns"); self:AddButton("Macros")
        active[2].topPadding = 20
    end
    -- The game's scripts (GameMenuFrame.lua): OnShow and OnEvent build the list.
    menu:Hide()
    menu:SetScript("OnShow", function(self) self:InitButtons() end)
    menu:SetScript("OnEvent", function(self) self:InitButtons() end)
    local init = menu.InitButtons
    stub.FireEvent("PLAYER_LOGIN")
    T.eq(menu.InitButtons, init, "no hook on the menu's InitButtons")
    menu:Show()
    T.eq(#active, 4, "ours added once")
    local ours = active[4]
    T.truthy(ours:GetText():find("|cff1e90ffD|r", 1, true), "in the title's gradient")
    T.eq(ours.layoutIndex, 1.5, "between Options and AddOns")
    T.eq(ours.topPadding, 20, "it takes the section's gap")
    T.isnil(active[2].topPadding, "AddOns doesn't keep it")
    T.truthy(dirty, "the menu lays itself out again")
    T.falsy(_G.DaylightUIGameMenuButton, "no free-standing button")
    menu:GetScript("OnEvent")(menu, "STORE_STATUS_CHANGED")   -- the game builds it again while open
    T.eq(#active, 4, "ours back in, once")
    active[4]:Click()
    T.falsy(menu:IsShown(), "a click closes the menu")
    T.truthy(DUI.OptionsPanel.IsShown(), "and opens our options")
end)

-- The menu as the game builds it (MainMenuFrameTemplates.lua AddButton): a
-- disabled button keeps its motion scripts and shows why on hover.
local function gameMenu()
    _G.ADDONS = "AddOns"
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    local active = {}
    menu.buttonPool = { EnumerateActive = function() local i = 0 return function() i = i + 1 return active[i] end end }
    function menu:AddButton(text, fn, isDisabled, disabledText)
        local b = CreateFrame("Button", nil, self)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        b:SetEnabled(not isDisabled)
        b.disabledText = isDisabled and disabledText or nil
        b.layoutIndex = #active + 1
        active[#active + 1] = b
        return b
    end
    function menu:MarkDirty() end
    function menu:InitButtons()
        active = {}
        self:AddButton("Options"); self:AddButton("AddOns"); self:AddButton("Macros")
        active[2].topPadding = 20
    end
    menu:Hide()
    menu:SetScript("OnShow", function(self) self:InitButtons() end)
    menu:SetScript("OnEvent", function(self) self:InitButtons() end)
    return menu, function() return active end
end

local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

local function cdmButton(active)
    for _, b in ipairs(active()) do
        if plain(b:GetText()) == "DUI Cooldown Manager" then return b end
    end
end

-- The game's settings window (CooldownViewerSettings.lua): ShowUIPanel opens it.
local function fakeSettings()
    local s = CreateFrame("Frame", "CooldownViewerSettings", UIParent)
    s:Hide()
    function s:ShowUIPanel() self:Show() end
    return s
end

T.test("a Cooldown Manager button sits under Daylight UI's and opens the game's settings when nothing of ours takes it", function()
    local DUI = stub.Load({ login = false })
    local menu, active = gameMenu()
    local settings = fakeSettings()
    stub.FireEvent("PLAYER_LOGIN")
    menu:Show()
    local b = cdmButton(active)
    T.truthy(b, "the button is there, named DUI Cooldown Manager")
    T.truthy(b:GetText():find("|cff1e90ffD|r", 1, true), "it starts in the title's blue")
    T.truthy(b:GetText():find("|cffff9a1fr|r", 1, true), "and ends in its orange")
    T.eq(#active(), 5, "both of ours added once")
    T.eq(b.layoutIndex, 1.75, "right under Daylight UI's, above AddOns")
    T.isnil(b.topPadding, "no gap of its own")
    T.truthy(b:IsEnabled(), "usable")
    menu:GetScript("OnEvent")(menu, "STORE_STATUS_CHANGED")
    T.eq(#active(), 5, "rebuilt once")
    cdmButton(active):Click()
    T.falsy(menu:IsShown(), "a click closes the menu")
    T.truthy(settings:IsShown(), "and opens the game's Cooldown Manager settings")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the Cooldown Manager button opens Daylight UI's layout when it takes it", function()
    local DUI = stub.Load({ login = false })
    local menu, active = gameMenu()
    local settings = fakeSettings()
    local opened = 0
    DUI.OpenCooldownManager = function() opened = opened + 1; return true end
    stub.FireEvent("PLAYER_LOGIN")
    menu:Show()
    cdmButton(active):Click()
    T.eq(opened, 1, "Daylight UI's opener ran")
    T.falsy(settings:IsShown(), "the game's window stays shut")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the Cooldown Manager button is grayed out with the game's reason when it isn't available", function()
    local DUI = stub.Load({ login = false })
    local menu, active = gameMenu()
    fakeSettings()
    _G.C_CooldownViewer = _G.C_CooldownViewer or {}
    local old = _G.C_CooldownViewer.IsCooldownViewerAvailable
    _G.C_CooldownViewer.IsCooldownViewerAvailable = function() return false, "Not yet" end
    stub.FireEvent("PLAYER_LOGIN")
    menu:Show()
    local b = cdmButton(active)
    T.falsy(b:IsEnabled(), "grayed out")
    T.eq(b.disabledText, "Not yet", "with the game's reason")
    _G.C_CooldownViewer.IsCooldownViewerAvailable = old
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The game's menu buttons (MainMenuFrameButtonTemplate) are 200 wide with the
-- game's large font and no width on the label, so "DUI Cooldown Manager" ran
-- past both ends of its button. Its label is held inside the button's ends.
T.test("the Daylight UI labels stay inside their buttons", function()
    stub.Load({ login = false })
    local menu, active = gameMenu()
    fakeSettings()
    local add = menu.AddButton
    function menu:AddButton(...)
        local b = add(self, ...)
        b:SetSize(200, 36)
        local fs = b:CreateFontString()
        fs:SetText(b:GetText())
        function b:GetFontString() return fs end
        return b
    end
    stub.FireEvent("PLAYER_LOGIN")
    menu:Show()
    local b = cdmButton(active)
    local fs = b:GetFontString()
    local w = fs:GetWidth()
    T.truthy(w > 0 and w <= 200 - 32, "held inside the button's ends")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("no Cooldown Manager at all: no button", function()
    stub.Load({ login = false })
    local menu, active = gameMenu()
    _G.CooldownViewerSettings = nil
    stub.FireEvent("PLAYER_LOGIN")
    menu:Show()
    T.isnil(cdmButton(active), "nothing to open")
    T.eq(#active(), 4, "Daylight UI's alone")
end)

-- A player's report, with the controller UI on: "the game blocked
-- SetPreferredGamepadInteractTarget()", then Back and interact refused until a
-- reload. The game menu's own AddButton (GameMenuFrame.lua) also puts each button
-- in its `buttons` list, and its OnHide walks that list with the controller UI on
-- (ResetGamepadButtons). A button put there from addon code is read as the menu
-- closes, so the close runs tainted, the controller's binding stack is rebuilt
-- tainted, and its interact icon's call is refused for the session. Faked line
-- for line: the shared template's AddButton (MainMenuFrameTemplates.lua) makes
-- the button, the game menu's adds it to the list.
T.test("controller UI: closing the game menu after Daylight UI's buttons were added runs clean", function()
    local DUI = stub.Load({ login = false })
    _G.ADDONS = "AddOns"
    local blocked = {}
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    local active = {}
    local mixin = {}
    function mixin.AddButton(self, text, fn, isDisabled, disabledText)
        local b = CreateFrame("Button", nil, self)
        b:SetText(text)
        b:SetScript("OnClick", fn)
        b:SetEnabled(not isDisabled)
        b.layoutIndex = #active + 1
        active[#active + 1] = b
        return b
    end
    _G.MainMenuFrameMixin = mixin
    stub.onReset = stub.onReset or {}
    stub.onReset[#stub.onReset + 1] = function() _G.MainMenuFrameMixin, _G.InputUtil = nil, nil end
    local menu = CreateFrame("Frame", "GameMenuFrame", UIParent)
    menu.buttonPool = { EnumerateActive = function() local i = 0 return function() i = i + 1 return active[i] end end }
    local listedBy = {}
    function menu:AddButton(...)
        local b = mixin.AddButton(self, ...)
        table.insert(self.buttons, b)
        listedBy[b] = stub.AddonOnStack() or false
        return b
    end
    function menu:MarkDirty() end
    function menu:InitButtons()
        self.buttons = {}
        active = {}
        self:AddButton("Options"); self:AddButton("AddOns"); self:AddButton("Macros")
        active[2].topPadding = 20
    end
    menu:Hide()
    menu:SetScript("OnShow", function(self) self:InitButtons() end)
    menu:SetScript("OnHide", function(self)
        if not InputUtil.IsGamepadUIEnabled() then return end
        for _, b in ipairs(self.buttons) do
            local by = listedBy[b]
            if by then
                blocked[#blocked + 1] = by
                stub.FireEvent("ADDON_ACTION_FORBIDDEN", by, "SetPreferredGamepadInteractTarget()")
            end
        end
    end)
    stub.FireEvent("PLAYER_LOGIN")
    menu:Show()
    T.truthy(#active >= 4, "Daylight UI's buttons are in the menu")
    T.eq(active[4].layoutIndex, 1.5, "Daylight UI's right above AddOns")
    menu:Hide()
    T.eq(#blocked, 0, "the menu's close read a button added by " .. tostring(blocked[1]))
    menu:Show()
    active[4]:Click()
    T.falsy(menu:IsShown(), "a click closes the menu")
    T.truthy(DUI.OptionsPanel.IsShown(), "and opens the options")
    T.eq(#blocked, 0, "the menu's close read a button added by " .. tostring(blocked[1]))
end)
