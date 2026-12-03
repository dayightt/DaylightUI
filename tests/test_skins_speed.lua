local stub = require("stub")
local H = require("helpers")

-- The skins' walks run every time a game window shows (and every frame while a
-- pop-up menu is open). A walk that makes a new table for each frame it visits
-- leaves that garbage behind on every open; these count it.

local function login(before)
    stub.Load({ skins = true, before = before })
    stub.RunTimers()
    return stub.skins
end

-- A window-shaped tree: ten panels of five pieces, each with a texture.
local function tree()
    local root = CreateFrame("Frame", nil, UIParent)
    for _ = 1, 10 do
        local panel = CreateFrame("Frame", nil, root)
        panel:CreateTexture()
        for _ = 1, 5 do
            local piece = CreateFrame("Frame", nil, panel)
            piece:CreateTexture()
        end
    end
    return root
end

T.test("skins speed: lighting a window's text again makes no table per frame it walks", function()
    local Kit = login().Kit
    local root = tree()
    Kit.LightAll(root, nil, 8)
    local KB = H.garbageMadeBy(function() Kit.LightAll(root, nil, 8, true) end, 50)
    T.truthy(KB < 8, "61 frames walked 50 times, got " .. KB .. " KB")
end)

T.test("skins speed: a window's shape is read without tables", function()
    local Kit = login().Kit
    local root = tree()
    local shape = Kit.Shape(root)
    local KB = H.garbageMadeBy(function() Kit.Shape(root) end, 50)
    T.truthy(KB < 4, "got " .. KB .. " KB")
    T.eq(Kit.Shape(root), shape, "the same shape every time")
    CreateFrame("Frame", nil, root)
    T.truthy(Kit.Shape(root) ~= shape, "a new piece changes it")
end)

T.test("skins speed: the game's text is inked again without a table per frame", function()
    local Kit = login().Kit
    local f = CreateFrame("Frame", nil, UIParent)
    for _ = 1, 10 do f:CreateFontString():SetTextColor(1, 0.82, 0) end
    Kit.InkGameText(f)
    local KB = H.garbageMadeBy(function() Kit.InkGameText(f) end, 200)
    T.truthy(KB < 4, "got " .. KB .. " KB")
end)

T.test("skins speed: a repeat pass over a shown window makes no table per frame", function()
    local Kit = login().Kit
    local big, small = tree(), CreateFrame("Frame", nil, UIParent)
    Kit.Auto(big, {})
    Kit.Auto(small, {})
    local bigKB = H.garbageMadeBy(function() Kit.Auto(big, { shownOnly = true }) end, 20)
    local smallKB = H.garbageMadeBy(function() Kit.Auto(small, { shownOnly = true }) end, 20)
    T.truthy((bigKB - smallKB) / 20 < 1, "61 frames cost " .. (bigKB - smallKB) / 20 .. " KB a pass more than one")
end)

T.test("skins speed: an open pop-up menu is checked every frame without new tables", function()
    local callbacks = {}
    local S = login(function()
        _G.EventRegistry = {
            RegisterCallback = function(_, event, fn, owner) callbacks[event] = function(...) fn(owner, ...) end end,
        }
    end)
    local Kit = S.Kit
    local menu = CreateFrame("Frame", nil, UIParent)
    menu:CreateTexture()
    for i = 1, 8 do
        local row = CreateFrame("Button", nil, menu)
        row:CreateTexture()
        row:CreateFontString():SetText("Entry " .. i)
    end
    callbacks["MenuProxy.OnShow"](menu)
    stub.RunTimers()
    local holder
    for _, c in ipairs({ UIParent:GetChildren() }) do
        local _, rel = c:GetPoint(1)
        if Kit.ShellOf(c) and rel == menu then holder = c end
    end
    T.truthy(holder, "the menu has its look")
    T.truthy(holder:GetScript("OnUpdate"), "and checks it while it shows")
    for _ = 1, 20 do stub.RunOnUpdate(holder, 0.02) end
    local KB = H.garbageMadeBy(function() stub.RunOnUpdate(holder, 0.02) end, 100)
    T.truthy(KB < 8, "100 frames with the menu open, got " .. KB .. " KB")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
