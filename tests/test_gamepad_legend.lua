local stub = require("stub")

T.test("controller legend backgrounds are styled without changing prompts", function()
    local DUI = stub.Load({ skins = true })
    local def
    for _, skin in ipairs(stub.skins.Engine.skins) do
        if skin.key == "gamepadlegend" then def = skin end
    end
    T.truthy(def)
    _G.GamepadMode = { FrameControlsManager = { shownFrames = {}, FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    DUI.DB.General().padFeatures = true
    _G.GamepadPersistentInputLegend = nil
    T.falsy(def.apply(stub.skins.Kit), "wait for the game to create the groups")
    local old = CreateFrame("Frame", nil, UIParent)
    local background = CreateFrame("Frame", nil, UIParent)
    background.Background = old
    background.HeaderTrim = background:CreateTexture()
    local prompt = CreateFrame("Frame", nil, UIParent)
    GamepadPersistentInputLegend = { groups = { GAMEPLAY = { background, prompt } } }
    T.truthy(def.apply(stub.skins.Kit))
    T.eq(old:GetAlpha(), 0, "the game's border is hidden")
    T.truthy(DUI.Style.GetShell(background), "Daylight UI's border replaces it")
    T.eq(DUI.Style.GetShell(background).opts.borderPx, 1, "the legend has a thin border")
    T.truthy(prompt:IsShown(), "the prompt stays the game's")
    _G.GamepadPersistentInputLegend = nil
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

T.test("controller legend: in a profile without Controller features it stays the game's", function()
    local DUI = stub.Load({ skins = true })
    local def
    for _, skin in ipairs(stub.skins.Engine.skins) do
        if skin.key == "gamepadlegend" then def = skin end
    end
    _G.GamepadMode = { FrameControlsManager = { shownFrames = {}, FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    DUI.DB.General().padFeatures = false
    local background = CreateFrame("Frame", nil, UIParent)
    background.Background = CreateFrame("Frame", nil, UIParent)
    GamepadPersistentInputLegend = { groups = { GAMEPLAY = { background } } }
    T.falsy(def.apply(stub.skins.Kit))
    T.isnil(DUI.Style.GetShell(background), "the game's border")
    _G.GamepadPersistentInputLegend, _G.GamepadMode, _G.InputUtil = nil, nil, nil
end)

T.test("controller roll window: Daylight UI's window look, and a thin border on each roll in place of its toast art", function()
    local DUI = stub.Load({ skins = true })
    local def
    for _, skin in ipairs(stub.skins.Engine.skins) do
        if skin.key == "gamepadrolls" then def = skin end
    end
    T.truthy(def)
    _G.GamepadMode = { FrameControlsManager = { shownFrames = {}, FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    DUI.DB.General().padFeatures = true
    local f = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
    f.ScrollBox = CreateFrame("Frame", nil, f)
    local fill
    _G.ScrollUtil = { AddInitializedFrameCallback = function(box, fn) if box == f.ScrollBox then fill = fn end end }
    T.truthy(def.apply(stub.skins.Kit))
    T.truthy(stub.skins.Kit.TopLineOf(f), "the window has Daylight UI's look (its accent line)")
    T.truthy(fill, "follows the list as it fills")
    local roll = CreateFrame("Frame", nil, f.ScrollBox)
    local toast = roll:CreateTexture()
    roll.Background = toast
    local border = CreateFrame("Frame", nil, roll)
    border.TopLeftCorner = border:CreateTexture()
    local icon = CreateFrame("Button", nil, roll)
    roll.IconFrame = icon
    icon.Icon = icon:CreateTexture()
    roll.Name = roll:CreateFontString()
    fill(nil, roll)
    T.eq(toast:GetAlpha(), 0, "the toast art is hidden")
    T.eq(border.TopLeftCorner:GetAlpha(), 0, "and the dialog border")
    T.eq(icon.Icon:GetAlpha(), 1, "the item icon stays")
    T.eq(DUI.Style.GetShell(roll).opts.borderPx, 1, "a thin border instead")
    _G.ScrollUtil, _G.GamepadGroupLootRollFrame, _G.GamepadMode, _G.InputUtil = nil, nil, nil, nil
end)

T.test("controller roll window: in a profile without Controller features it stays the game's", function()
    local DUI = stub.Load({ skins = true })
    local def
    for _, skin in ipairs(stub.skins.Engine.skins) do
        if skin.key == "gamepadrolls" then def = skin end
    end
    _G.GamepadMode = { FrameControlsManager = { shownFrames = {}, FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
    DUI.DB.General().padFeatures = false
    local f = CreateFrame("Frame", "GamepadGroupLootRollFrame", UIParent)
    f.ScrollBox = CreateFrame("Frame", nil, f)
    T.falsy(def.apply(stub.skins.Kit))
    local roll = CreateFrame("Frame", nil, f.ScrollBox)
    def.dressRoll(stub.skins.Kit, roll)
    T.isnil(DUI.Style.GetShell(roll), "the game's look")
    _G.GamepadGroupLootRollFrame, _G.GamepadMode, _G.InputUtil = nil, nil, nil
end)
