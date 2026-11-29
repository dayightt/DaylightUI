-- Skins Spoken (WoW: Forever's voiced quest text): its large and small player
-- windows and their round buttons, the small window's menu, the subtitle's words,
-- the Compendium and its tabs and pages, the contribute box and gathered lines,
-- the welcome and narrator windows, the profile transfer window, its prompts, the
-- minimap menu, and Spoken_Places' panel beside the world map.
-- How: Spoken fires no event when it builds a window, so each one is dressed after
-- the Spoken function that builds or repaints it. Those are methods on Lua tables:
-- its modules in _G.SpokenEnv (PlayerFrame, Actions, MinimalPlayer, Subtitle,
-- Welcome, NarratorOffer, Options, Minimap, Ellesmere), the Compendium in
-- _G.SpokenCompendium, its API in _G.Spoken, its layout kit in _G.SpokenLayout,
-- and _G.SpokenPlaces. None of the game's frames is hooked. SpokenEnv is not a
-- published contract, so every lookup is type-checked and a missing builder skips
-- its window.
-- Left alone: everything while Spoken wears its own EllesmereUI look
-- (SpokenEnv.Ellesmere:On()), the player drawn inside the DialogueUI window, the
-- subtitle band over the world (only its words change), and Spoken's settings
-- pages, which sit in the game's own settings window.

local _, ns = ...
local Engine = ns.Engine

local ADDON = "Spoken"
local PLACES = "Spoken_Places"

Engine.AddonSwitch({ key = "spoken", addon = ADDON, label = "Spoken",
    desc = "Its player windows, buttons, Compendium, contribute box and dialogs." })

local function isTable(x) return type(x) == "table" end
local function kind(x) return isTable(x) and x.GetObjectType and x:GetObjectType() or nil end

local SP = {}
ns.SpokenSkin = SP

-- One of Spoken's modules, or nil while Spoken doesn't expose it.
function SP.Module(name)
    local env = _G.SpokenEnv
    local module = isTable(env) and env[name]
    return isTable(module) and module or nil
end

-- Spoken's own EllesmereUI look wins: it is picked in EllesmereUI, which then paints the windows.
function SP.EllesmereOwnsLook()
    local ellesmere = SP.Module("Ellesmere")
    return ellesmere ~= nil and type(ellesmere.On) == "function" and ellesmere:On() == true
end

-- `dress`, skipped while the EllesmereUI look is on.
local function unlessEllesmere(dress)
    return function(...)
        if not SP.EllesmereOwnsLook() then dress(...) end
    end
end

-- Runs `fn` after `owner[method]`, when Spoken has that method.
local function after(def, owner, method, fn)
    if not (isTable(owner) and type(owner[method]) == "function") then return end
    hooksecurefunc(owner, method, Engine.Safe(def, fn))
end

local function fade(region)
    if isTable(region) and region.SetAlpha then region:SetAlpha(0) end
end

-- Daylight UI's font on `fs`, at the size Spoken chose for it.
local function refont(Kit, fs, color)
    if not (isTable(fs) and fs.GetFont) then return end
    local _, size = fs:GetFont()
    Kit.Font(fs, size, color)
end

-- Whether `frame` belongs to the DialogueUI window, which keeps DialogueUI's look.
local function insideDialogueUI(frame)
    local quest, book = _G.DUIQuestFrame, _G.DUIBookFrame
    while frame do
        if frame.spokenRound == true or frame == quest or frame == book then return true end
        frame = frame.GetParent and frame:GetParent() or nil
    end
    return false
end

-- What each window looks like. Each may run again after Spoken repaints a window: the
-- Kit dresses a frame once, the rest only fades Spoken's art.
local Look = {}
SP.Look = Look

function Look.RoundButton(Kit, button)
    if not isTable(button) or insideDialogueUI(button) then return end
    fade(button.ring)
    Kit.Button(button)
end

-- The large window: our shell behind the words; the portrait's own art gone, its model kept.
function Look.PlayerFrame(Kit, frame)
    if not isTable(frame) then return end
    Kit.Panel(frame)
    fade(frame.background)
    local portrait = frame.portrait
    if isTable(portrait) then
        fade(portrait.background)
        fade(isTable(portrait.border) and portrait.border.texture)
    end
    if isTable(frame.container) then refont(Kit, frame.container.name, Kit.TEXT) end
end

-- The small window: its panel in our shell, the rock or parchment gone, its words in our ink.
function Look.MinimalPlayer(Kit, player)
    local panel = player.panel
    if not isTable(panel) then return end
    Kit.Panel(panel)
    if panel.SetBackdrop then panel:SetBackdrop(nil) end
    fade(player.paper)
    refont(Kit, player.name, Kit.TEXT)
    if isTable(player.title) then refont(Kit, player.title.text, Kit.DIM) end
    for _, tail in ipairs({ player.stopped, player.count, player.held }) do refont(Kit, tail, Kit.DIM) end
    local transcript = SP.Module("Transcript")
    if transcript and type(transcript.SetStyle) == "function" then transcript:SetStyle({ color = Kit.TEXT }) end
end

function Look.Menu(Kit, menu)
    if not isTable(menu) then return end
    Kit.Panel(menu)
    Kit.Auto(menu, { controlsOnly = true })
end

-- The subtitle band keeps its gradient over the world; only its words change.
function Look.Subtitle(Kit, subtitle)
    refont(Kit, subtitle.title, Kit.TEXT)
    for _, part in ipairs({ subtitle.dot, subtitle.label, subtitle.pausedLabel, subtitle.heldDot,
        subtitle.held, subtitle.moreDot, subtitle.more }) do
        refont(Kit, part, Kit.DIM)
    end
end

function Look.Dialog(Kit, frame)
    if not isTable(frame) then return end
    Kit.Window(frame)
    Kit.Auto(frame)
end

-- The Compendium's tabs are named after it; the picked one is Spoken's key.
function Look.Compendium(Kit, window, isPicked)
    if not isTable(window) then return end
    Kit.Window(window)
    local name = window.GetName and window:GetName()
    if type(name) ~= "string" then return end
    local i = 1
    while isTable(_G[name .. "Tab" .. i]) do
        Kit.Tab(_G[name .. "Tab" .. i], isPicked)
        i = i + 1
    end
end

-- The game's red panel button, its art in three pieces.
local function panelButton(f)
    return kind(f) == "Button" and isTable(f.Left) and isTable(f.Middle) and isTable(f.Right)
end

-- A Compendium page keeps Spoken's own cards and rows; controlsOnly leaves buttons and
-- checkboxes alone, so they are dressed here.
local function pageControl(Kit, f)
    if kind(f) == "CheckButton" then
        Kit.Check(f)
    elseif panelButton(f) then
        Kit.Button(f)
    end
end

function Look.Page(Kit, page)
    if not isTable(page) then return end
    Kit.Auto(page, { controlsOnly = true, each = function(f) pageControl(Kit, f) end })
end

-- When each window is dressed: right away where it exists, and after Spoken builds or repaints it.

local function dressPlayerFrame(Kit, def)
    local player = SP.Module("PlayerFrame")
    local dress = unlessEllesmere(function()
        if player.frame and type(player.IsShowing) == "function" and player:IsShowing() then
            Look.PlayerFrame(Kit, player.frame)
        end
    end)
    after(def, player, "RefreshConfig", dress)
    dress()
end

local function dressRoundButtons(Kit, def)
    -- A caller that squares its own button adds its parts after RoundIcon returns: wait a frame.
    after(def, SP.Module("Actions"), "RoundIcon", unlessEllesmere(function(button)
        C_Timer.After(0, Engine.Safe(def, function() Look.RoundButton(Kit, button) end))
    end))
    local player = SP.Module("PlayerFrame")
    local built = player and isTable(player.frame) and player.frame.actions
    if not (isTable(built) and isTable(built.buttons)) then return end
    unlessEllesmere(function()
        for _, button in pairs(built.buttons) do Look.RoundButton(Kit, button) end
    end)()
end

local function dressMinimalPlayer(Kit, def)
    local minimal = SP.Module("MinimalPlayer")
    if not minimal then return end
    local dress = unlessEllesmere(function() Look.MinimalPlayer(Kit, minimal) end)
    local dressMenu = unlessEllesmere(function() Look.Menu(Kit, minimal.menu) end)
    after(def, minimal, "Dress", dress)
    after(def, minimal, "BuildMenu", dressMenu)
    if minimal.panel then dress() end
    if minimal.menu then dressMenu() end
end

local function dressSubtitle(Kit, def)
    local subtitle = SP.Module("Subtitle")
    if not subtitle then return end
    local dress = unlessEllesmere(function() Look.Subtitle(Kit, subtitle) end)
    after(def, subtitle, "Build", dress)
    if subtitle.frame then dress() end
end

-- A dialog Spoken builds under its global `name`, dressed after any of `owner`'s `methods`.
local function dressDialogAfter(Kit, def, name, owner, methods)
    local dress = unlessEllesmere(function() Look.Dialog(Kit, _G[name]) end)
    for _, method in ipairs(methods) do after(def, owner, method, dress) end
    if _G[name] then dress() end
end

local function dressDialogs(Kit, def)
    dressDialogAfter(Kit, def, "SpokenWelcomeFrame", SP.Module("Welcome"), { "Build" })
    dressDialogAfter(Kit, def, "SpokenNarratorOffer", SP.Module("NarratorOffer"), { "Show" })
    local contributing = { "ShowGatherInstructions", "ShowGatheredText", "ShowContribution", "ShowReport" }
    dressDialogAfter(Kit, def, "SpokenContributeBox", _G.Spoken, contributing)
    dressDialogAfter(Kit, def, "SpokenGatheredLines", _G.Spoken, contributing)
    dressDialogAfter(Kit, def, "SpokenProfileTransfer", SP.Module("Options"), { "ExportProfile" })
    dressDialogAfter(Kit, def, "SpokenLayoutPrompt", _G.SpokenLayout, { "Ask", "Confirm" })
end

local function dressMinimapMenu(Kit, def)
    after(def, SP.Module("Minimap"), "HandleClick", unlessEllesmere(function()
        Look.Menu(Kit, _G.SpokenMinimapMenu)
    end))
end

-- The profile import window is built by a local function of Spoken's, opened from its settings
-- pages: it is dressed the next time one of those pages shows. The pages themselves are left alone.
local function dressProfileImport(Kit, def)
    local watched = {}
    local dress = Engine.Safe(def, unlessEllesmere(function() Look.Dialog(Kit, _G.SpokenProfileTransfer) end))
    local function watch(page)
        if not isTable(page) or watched[page] or not page.HookScript then return end
        watched[page] = true
        page:HookScript("OnShow", function() C_Timer.After(0, dress) end)
    end
    local options = SP.Module("Options")
    after(def, options, "Setup", function() watch(_G.SpokenOptionsPanel) end)
    after(def, options, "AddPage", function(_, frame) watch(frame) end)
    watch(_G.SpokenOptionsPanel)
    for _, page in ipairs(options and isTable(options.pages) and options.pages or {}) do watch(page.frame) end
end

local function dressCompendium(Kit, def)
    local compendium = _G.SpokenCompendium
    if not isTable(compendium) then return end
    local picked
    local function isPicked(tab) return tab.key == picked end
    local dressWindow = unlessEllesmere(function() Look.Compendium(Kit, _G.SpokenCompendiumWindow, isPicked) end)
    after(def, compendium, "Window", dressWindow)
    after(def, compendium, "Select", unlessEllesmere(function(_, key)
        picked = key
        dressWindow()
        local tab = type(compendium.Tab) == "function" and compendium:Tab(key)
        if isTable(tab) then Look.Page(Kit, tab.panel) end
    end))
    if _G.SpokenCompendiumWindow then dressWindow() end
end

Engine.Register({ key = "spoken", pack = "addons", addon = ADDON, switch = "spoken", label = "Spoken",
    thirdParty = true, apply = function(Kit, def)
        if not SP.Module("PlayerFrame") then return false end
        dressPlayerFrame(Kit, def)
        dressRoundButtons(Kit, def)
        dressMinimalPlayer(Kit, def)
        dressSubtitle(Kit, def)
        dressDialogs(Kit, def)
        dressMinimapMenu(Kit, def)
        dressProfileImport(Kit, def)
        dressCompendium(Kit, def)
    end })

-- Spoken_Places' panel beside the world map, built the first time the map opens.
local function dressPlaces(Kit)
    if SP.EllesmereOwnsLook() then return end
    local panel = _G.SpokenPlacesPanel
    if not isTable(panel) then return end
    -- The quest log frame Spoken_Places draws round the page, over the panel's edge.
    fade(panel.rim)
    Look.Dialog(Kit, panel)
end

Engine.Register({ key = "spokenPlaces", pack = "addons", addon = PLACES, switch = "spoken", label = "Spoken: Places",
    thirdParty = true, apply = function(Kit, def)
        local places = _G.SpokenPlaces
        if not isTable(places) then return false end
        after(def, places, "SetupMapPanel", function() dressPlaces(Kit) end)
        dressPlaces(Kit)
    end })
