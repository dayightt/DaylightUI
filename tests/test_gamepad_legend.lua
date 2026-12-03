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
