-- Retail has four classes WoW: Forever never had. Each needs what the classic
-- nine have: a Daylight UI class icon (with and without its disc), a tile on
-- the Portrait icons page, and its layer for an enemy whose class the game hides.
local stub = require("stub")

local NEW = { DEATHKNIGHT = 6, MONK = 10, DEMONHUNTER = 12, EVOKER = 13 }

local function fileOf(path)
    return (path:gsub("^Interface\\AddOns\\DaylightUI\\", ""):gsub("\\", "/"))
end
local function exists(path)
    local f = io.open(fileOf(path), "rb")
    if f then f:close() end
    return f ~= nil
end

T.test("retail: every new class has Daylight UI's icon, with and without its disc", function()
    local DUI, ns = stub.Load({ game = "retail", module = true })
    local UF = ns.UF
    for token in pairs(NEW) do
        local file, l, r, t, b = UF.ClassIcon(token, "daylight")
        T.eq(file, DUI.MEDIA .. "class\\" .. token:lower() .. ".tga", token)
        T.truthy(exists(file), token .. ": the file is there")
        T.eq(l, 0); T.eq(r, 1); T.eq(t, 0); T.eq(b, 1)
        local bare = UF.ClassIcon(token, "daylightbare")
        T.eq(bare, DUI.MEDIA .. "class\\bare\\" .. token:lower() .. ".tga", token .. " bare")
        T.truthy(exists(bare), token .. ": the cut-out file is there")
        T.eq((DUI.Style.ClassIcon(token)), file, token .. ": every window gets the same icon")
    end
end)

T.test("retail: the core's own icon covers the new classes with unit frames off", function()
    local DUI = stub.Load({ game = "retail" })
    for token in pairs(NEW) do
        local file = DUI.Style.ClassIcon(token)
        T.eq(file, DUI.MEDIA .. "class\\" .. token:lower() .. ".tga", token)
    end
end)

T.test("retail: the Portrait icons page lists all thirteen classes, Forever its nine", function()
    local _, ns = stub.Load({ game = "retail", module = true })
    local list = ns.UF.ICON_CLASSES
    T.eq(#list, 13)
    local has = {}
    for _, token in ipairs(list) do has[token] = true end
    for token in pairs(NEW) do T.truthy(has[token], token) end
    _, ns = stub.Load({ module = true })
    T.eq(#ns.UF.ICON_CLASSES, 9, "Forever has no class it lacks")
end)

T.test("retail: a hidden class has a layer for each new class, Forever makes none for them", function()
    local DUI, ns = stub.Load({ game = "retail", module = true })
    for token, id in pairs(NEW) do
        T.eq(DUI.Gradients.CLASS_IDS[token], id, token)
        T.truthy(exists(DUI.Gradients.CLASS_SHEET .. id .. ".png"), token .. ": its sheet is there")
        T.truthy(id <= ns.UF.HIDDEN_MAX_ID, token .. ": the portrait's picker reaches it")
    end
    DUI, ns = stub.Load({ module = true })
    T.eq(DUI.Gradients.CLASS_IDS.MONK, nil)
    T.eq(DUI.Gradients.CLASS_IDS.EVOKER, nil)
    T.eq(ns.UF.HIDDEN_MAX_ID, 11)
end)
