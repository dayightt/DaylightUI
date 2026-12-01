local stub = require("stub")

T.test("controller legend backgrounds are styled without changing prompts", function()
    local DUI = stub.Load({ skins = true })
    local def
    for _, skin in ipairs(stub.skins.Engine.skins) do
        if skin.key == "gamepadlegend" then def = skin end
    end
    T.truthy(def)
    _G.GamepadPersistentInputLegend = nil
    T.falsy(def.apply(stub.skins.Kit), "wait for Blizzard to create the groups")
    local old = CreateFrame("Frame", nil, UIParent)
    local background = CreateFrame("Frame", nil, UIParent)
    background.Background = old
    background.HeaderTrim = background:CreateTexture()
    local prompt = CreateFrame("Frame", nil, UIParent)
    GamepadPersistentInputLegend = { groups = { GAMEPLAY = { background, prompt } } }
    T.truthy(def.apply(stub.skins.Kit))
    T.eq(old:GetAlpha(), 0, "Blizzard's border is hidden")
    T.truthy(DUI.Style.GetShell(background), "Daylight's border replaces it")
    T.eq(DUI.Style.GetShell(background).opts.borderPx, 1, "the legend has a thin border")
    T.truthy(prompt:IsShown(), "the prompt remains controlled by Blizzard")
    _G.GamepadPersistentInputLegend = nil
end)
