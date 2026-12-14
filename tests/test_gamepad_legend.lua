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

-- With Daylight UI's controller HUD (the action bars' padHud.enabled), any
-- profile: no box, the words outlined.
local Fake = require("fake_padbars")
local ABW = require("abworld")

local function hudWorld(features, hud)
    local DUI = stub.Load({ actionbars = true, skins = true, before = function()
        ABW.newWorld({})
        DaylightUIDB.general = { padFeatures = features }
        Fake.Install()
        Fake.GamePad()
        _G.GamepadMode = { FrameControlsManager = { shownFrames = {}, FrameShown = function() end, FrameHidden = function() end } }
        _G.InputUtil = { IsGamepadUIEnabled = function() return true end }
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
        local saved = _G.GameFontNormal
        stub.onReset = stub.onReset or {}
        stub.onReset[#stub.onReset + 1] = function() _G.GameFontNormal = saved end
        -- The game's GameFontNormal (Fonts.xml): Friz Quadrata 12, gold.
        local font = CreateFont("GameFontNormal")
        font:SetFont("Fonts\\FRIZQT__.TTF", 12, "")
        font:SetTextColor(1, 0.82, 0)
    end })
    stub.RunTimers()
    DUI:Set("ActionBars", "padHud.enabled", hud)
    stub.RunTimers()
    return DUI
end

local function hudDone()
    _G.GamepadPersistentInputLegend = nil
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
end

-- The legend as GamepadPersistentInputLegend.lua builds it after variables
-- load: per group a background (GamepadPersistentInputLegendBackgroundTemplate,
-- HeaderTrim shown and desaturated in a group with a header), then its rows
-- (InputPromptOneIconWithTextTemplate: the glyph frame and the text, whose
-- OnLoad runs SetPromptFont("GameFontNormal")); a header row's words come
-- wrapped in WHITE_FONT_COLOR. ShowGroup shows one group and hides the rest.
local function legendOf()
    local legend = CreateFrame("Frame", "GamepadPersistentInputLegend", UIParent)
    legend.groups, legend.headers = {}, {}
    local function add(group, f)
        legend.groups[group] = legend.groups[group] or {}
        table.insert(legend.groups[group], f)
    end
    local function background(group, header)
        local f = CreateFrame("Frame", nil, legend)
        f:SetFrameStrata("BACKGROUND")
        f:Hide()
        f.Background = CreateFrame("Frame", nil, f)
        f.Background:SetAllPoints(f)
        f.HeaderTrim = f:CreateTexture(nil, "ARTWORK")
        f.HeaderTrim:SetAtlas("UI-World-Quest-golden-line")
        f.HeaderTrim:Hide()
        if header then
            f.HeaderTrim:Show()
            f.HeaderTrim:SetDesaturation(1.0)
        end
        add(group, f)
        return f
    end
    local function entry(group, text)
        local f = CreateFrame("Frame", nil, legend)
        f.InputIcon1 = CreateFrame("Frame", nil, f)
        f.InputIcons = { f.InputIcon1 }
        f.ControlDescText = CreateFrame("Frame", nil, f)
        f.ControlDescText.FontString = f.ControlDescText:CreateFontString(nil, "OVERLAY")
        f.ControlDescText.FontString:SetFontObject("GameFontNormal")
        f.ControlDescText.FontString:SetText(text)
        f.ControlDescText:SetAlpha(1) -- EnablePrompt
        add(group, f)
        return f
    end
    local parts = {}
    parts.gameplay = background("GAMEPLAY")
    parts.ping = entry("GAMEPLAY", "Ping")
    parts.run = entry("GAMEPLAY", "Auto Run")
    legend.headers.HOSTILE_TARGETING = true
    parts.hostile = background("HOSTILE_TARGETING", true)
    parts.header = entry("HOSTILE_TARGETING", "|cffffffffHostile Targeting Actions|r")
    parts.marker = entry("HOSTILE_TARGETING", "Apply Target Marker")
    parts.marker.ControlDescText:SetAlpha(0.5) -- DisablePrompt: no target
    -- ShowGroup("GAMEPLAY").
    for _, group in pairs(legend.groups) do
        for _, f in ipairs(group) do f:Hide() end
    end
    for _, f in ipairs(legend.groups.GAMEPLAY) do f:Show() end
    return legend, parts
end

local function legendSkin()
    for _, skin in ipairs(stub.skins.Engine.skins) do
        if skin.key == "gamepadlegend" then return skin end
    end
end

local function textOf(entry) return entry.ControlDescText.FontString end

local function outlined(DUI, fs, ink, what)
    local _, size, flags = fs:GetFont()
    T.truthy(type(flags) == "string" and flags:find("OUTLINE"), what .. ": outlined")
    T.near(size, DUI.Style.SIZE.small * DUI.DB.General().fontScale, 1e-6, what .. ": small text")
    local r, g, b = fs:GetTextColor()
    T.rgb({ r, g, b }, ink, what .. ": its ink")
end

local function gameFont(fs, what)
    local file, size = fs:GetFont()
    local gameFile, gameSize = GameFontNormal:GetFont()
    T.eq(file, gameFile, what .. ": the game's font")
    T.eq(size, gameSize, what .. ": the game's size")
    local r, g, b = fs:GetTextColor()
    T.rgb({ r, g, b }, { 1, 0.82, 0 }, what .. ": the game's gold")
end

T.test("controller legend: with the controller HUD on the legend has no box and outlined text", function()
    local DUI = hudWorld(false, true)
    T.truthy(DUI.Pad.HudOn(), "the HUD is on")
    T.falsy(DUI.Pad.Features(), "outside the Gamepad profile")
    local _, parts = legendOf()
    T.truthy(legendSkin().apply(stub.skins.Kit))
    local INK = DUI.Style.INK
    for _, key in ipairs({ "gameplay", "hostile" }) do
        T.eq(parts[key].Background:GetAlpha(), 0, key .. ": the dialog border is gone")
        T.eq(parts[key].HeaderTrim:GetAlpha(), 0, key .. ": the header line is gone")
        T.isnil(DUI.Style.GetShell(parts[key]), key .. ": no box of Daylight UI's either")
    end
    outlined(DUI, textOf(parts.ping), INK.TEXT, "a row")
    outlined(DUI, textOf(parts.marker), INK.TEXT, "a disabled row")
    outlined(DUI, textOf(parts.header), INK.VALUE, "the header row")
    -- Off again outside the Gamepad profile: the game's box and words.
    DUI:Set("ActionBars", "padHud.enabled", false)
    stub.RunTimers()
    T.eq(parts.gameplay.Background:GetAlpha(), 1, "the game's border is back")
    T.eq(parts.hostile.HeaderTrim:GetAlpha(), 1, "and its header line")
    T.isnil(DUI.Style.GetShell(parts.gameplay))
    gameFont(textOf(parts.ping), "a row")
    hudDone()
end)

T.test("controller legend: turning the controller HUD on takes an existing shell away", function()
    local DUI = hudWorld(true, false)
    local _, parts = legendOf()
    T.truthy(legendSkin().apply(stub.skins.Kit))
    local s = DUI.Style.GetShell(parts.gameplay)
    T.truthy(s and s:IsShown(), "the thin shell in the Gamepad profile")
    DUI:Set("ActionBars", "padHud.enabled", true)
    stub.RunTimers()
    T.falsy(DUI.Style.GetShell(parts.gameplay):IsShown(), "the shell is gone")
    T.falsy(DUI.Style.GetShell(parts.hostile):IsShown())
    T.eq(parts.gameplay.Background:GetAlpha(), 0, "and the game's border stays hidden")
    outlined(DUI, textOf(parts.run), DUI.Style.INK.TEXT, "a row")
    hudDone()
end)

T.test("controller legend: turning the controller HUD off puts the thin shell back in the Gamepad profile", function()
    local DUI = hudWorld(true, true)
    local _, parts = legendOf()
    T.truthy(legendSkin().apply(stub.skins.Kit))
    T.isnil(DUI.Style.GetShell(parts.gameplay), "no box with the HUD on")
    DUI:Set("ActionBars", "padHud.enabled", false)
    stub.RunTimers()
    local s = DUI.Style.GetShell(parts.gameplay)
    T.truthy(s and s:IsShown(), "the thin shell")
    T.eq(s.opts.borderPx, 1)
    T.eq(parts.gameplay.Background:GetAlpha(), 0, "over the game's hidden border")
    gameFont(textOf(parts.ping), "a row")
    gameFont(textOf(parts.header), "the header row")
    hudDone()
end)

T.test("controller legend: with the controller HUD on the prompt stays the game's", function()
    local DUI = hudWorld(false, true)
    local legend, parts = legendOf()
    T.truthy(legendSkin().apply(stub.skins.Kit))
    T.eq(parts.marker.ControlDescText:GetAlpha(), 0.5, "a disabled row keeps the game's half alpha")
    T.eq(parts.ping.ControlDescText:GetAlpha(), 1)
    for _, key in ipairs({ "ping", "run", "header", "marker" }) do
        local glyph = parts[key].InputIcon1
        T.isnil(DUI.Style.GetShell(glyph), key .. ": the glyph is the game's")
        T.eq(glyph:GetAlpha(), 1, key .. ": the glyph shows")
        T.isnil(DUI.Style.GetShell(parts[key]), key .. ": no box on the row")
    end
    T.truthy(parts.ping:IsShown(), "the group the game shows still shows")
    T.falsy(parts.marker:IsShown(), "and the ones it hides stay hidden")
    T.falsy(parts.hostile:IsShown())
    T.eq(textOf(parts.ping):GetText(), "Ping", "the game's words")
    local inside = stub.AddonScriptsInside(legend)
    T.eq(#inside, 0, "no script of Daylight UI's inside the legend:\n" .. table.concat(inside, "\n"))
    hudDone()
end)
