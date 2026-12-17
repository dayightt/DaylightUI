local stub = require("stub")

-- DaylightUI.API 1.22: a switch for each plugin's skin, a plugin mover that opens
-- its own settings, and custom rows on a plugin's pages.

local function skinsWorld()
    local DUI = stub.Load({ skins = true, before = function()
        _G.DaylightUIDB = { modules = { NPC = { enabled = false }, Professions = { enabled = false }, Social = { enabled = false } } }
    end })
    stub.RunTimers()
    return DUI
end

local function findRow(DUI, pageId, key)
    local page = DUI.Options.GetPage(pageId)
    for _, g in ipairs(page and page.groups or {}) do
        for _, item in ipairs(g.items or {}) do
            if item.key == key then return item, g end
        end
    end
end

local function findSwitch(DUI, pageId, path)
    local page = DUI.Options.GetPage(pageId)
    for _, g in ipairs(page and page.groups or {}) do
        for _, item in ipairs(g.items) do
            if item.saves and item.saves[2] == path then return item, g end
        end
    end
end

local SWITCH = "addonSkins.plugin_SkinPlugin_SkinTarget"

T.test("api skins: a plugin's skin gets its own switch on its Settings page, on by default", function()
    local DUI = skinsWorld()
    local me = DUI.API.For("SkinPlugin")
    local ran = 0
    T.truthy(me.RegisterSkin("SkinTarget", function() ran = ran + 1 end))
    local row, group = findSwitch(DUI, "SkinPlugin.added", SWITCH)
    T.truthy(row, "a switch row in the plugin's section")
    T.eq(group and group.label, "Window skins")
    T.isnil(findRow(DUI, "Skins.skins", SWITCH), "not on Daylight UI's page")
    T.eq(row.label, "SkinTarget")
    T.eq(DUI:Get("Skins", SWITCH), true, "on for everyone, as before")
    stub.installedAddOns.SkinTarget = true
    stub.loadedAddOns.SkinTarget = true
    stub.FireEvent("ADDON_LOADED", "SkinTarget")
    stub.RunTimers()
    T.eq(ran, 1, "an existing profile is skinned exactly as before")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api skins: switched off, a plugin's skin never runs; the other plugin's still does", function()
    local DUI = skinsWorld()
    DUI:Set("Skins", SWITCH, false)
    local ran, other = 0, 0
    T.truthy(DUI.API.For("SkinPlugin").RegisterSkin("SkinTarget", function() ran = ran + 1 end))
    T.truthy(DUI.API.For("Another").RegisterSkin("SkinTarget", function() other = other + 1 end))
    stub.installedAddOns.SkinTarget = true
    stub.loadedAddOns.SkinTarget = true
    stub.FireEvent("ADDON_LOADED", "SkinTarget")
    stub.RunTimers()
    T.eq(ran, 0, "switched off: left alone")
    T.eq(other, 1, "another plugin's skin has its own switch")
    T.truthy(findSwitch(DUI, "Another.added", "addonSkins.plugin_Another_SkinTarget"))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api skins: a skin registered before the Skins load still gets its switch", function()
    local DUI = stub.Load({ login = false, before = function()
        _G.DaylightUIDB = { modules = { NPC = { enabled = false }, Professions = { enabled = false }, Social = { enabled = false } } }
    end })
    stub.installedAddOns.DaylightUI_Skins = true
    stub.addonState.DaylightUI_Skins = { ["*"] = true }
    T.truthy(DUI.API.For("EarlyPlugin").RegisterSkin("EarlyTarget", function() end))
    stub.loadedAddOns.DaylightUI_Skins = true
    local SK = {}
    stub.LoadFiles("DaylightUI_Skins/", stub.SKINS_FILES, "DaylightUI_Skins", SK)
    stub.FireEvent("ADDON_LOADED", "DaylightUI_Skins")
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    local found = false
    for _, s in ipairs(SK.Engine.ADDON_SWITCHES) do
        if s.key == "plugin_EarlyPlugin_EarlyTarget" then found = true end
    end
    T.truthy(found, "its switch is there")
end)

-- A plugin with a page of its own and a group meant for Daylight UI's Raid page,
-- whose row's key ("enabled") the Raid page has rows for too.
local function pinPlugin()
    local DUI = stub.Load({ login = false, module = true })
    DUI:RegisterPlugin("Pin", { needs = { 1, 22 } })
    DUI:RegisterModule("Pin", { plugin = "Pin", label = "Pin", defaults = { size = 4, enabled = true },
        options = { pages = { { id = "main", label = "Pin", desc = "The pin's frame.",
            groups = { { label = "Look", items = {
                { type = "toggle", key = "glow", label = "Glow", desc = "A glow round the pin." },
                { type = "slider", key = "size", label = "Pin size", min = 1, max = 10, step = 1, desc = "How big the pin is." },
            } } } } } } })
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    local me = DUI.API.For("Pin")
    me.AddOptionsGroup("UnitFrames.raid", { label = "Pins", items = {
        { type = "toggle", key = "enabled", label = "Pins on raid tiles", desc = "A pin on each tile.", default = true },
    } })
    return DUI, me
end

local function openedAt(DUI, moverKey)
    local panel = DUI.OptionsPanel
    local jump, got = panel.JumpTo, nil
    panel.JumpTo = function(keys) got = jump(keys); return got end
    DUI.Movers.Unlock()
    DUI.Movers.OpenOptions(moverKey)
    panel.JumpTo = jump
    local row = got and got[1]
    return panel.Current(), row and row.item
end

T.test("api movers: a plugin's mover opens its own page at its row", function()
    local DUI, me = pinPlugin()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 40)
    T.truthy(me.RegisterMover(f, "pin", "Pin", { "CENTER", UIParent, "CENTER", 0, 0 }, { page = "Pin.main", setting = "size" }))
    local page, key = DUI.Movers.OptionsOf("plugin.Pin.pin")
    T.eq(page, "Pin.main", "the handle has a settings button")
    T.eq(key, "size")
    local at, item = openedAt(DUI, "plugin.Pin.pin")
    T.eq(at, "Pin.main")
    T.eq(item and item.label, "Pin size", "the row is lit")
    T.falsy(DUI.Movers.unlocked, "unlock mode ends")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api movers: a plugin row meant for Daylight UI's page is found in the plugin's section, not mixed up with the page's", function()
    local DUI, me = pinPlugin()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 40)
    T.truthy(me.RegisterMover(f, "raidpin", "Raid pin", { "CENTER", UIParent, "CENTER", 0, 0 }, { page = "UnitFrames.raid", setting = "enabled" }))
    local at, item = openedAt(DUI, "plugin.Pin.raidpin")
    T.eq(at, "Pin.added")
    T.eq(item and item.label, "Pins on raid tiles", "the plugin's row, not the Raid page's own")
end)

T.test("api movers: no settings without a page; a bad one refused", function()
    local DUI, me = pinPlugin()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 40)
    T.truthy(me.RegisterMover(f, "plain", "Plain", { "CENTER", UIParent, "CENTER", 0, 0 }))
    T.isnil(DUI.Movers.OptionsOf("plugin.Pin.plain"), "as before: no settings button")
    T.eq(me.RegisterMover(f, "bad", "Bad", { "CENTER", UIParent, "CENTER", 0, 0 }, { setting = "size" }), false)
    T.truthy(stub.ChatContains("a mover's settings need a page id"))
    T.truthy(me.RegisterMover(f, "gone", "Gone", { "CENTER", UIParent, "CENTER", 0, 0 }, { page = "Pin.nothing" }))
    T.isnil(DUI.Movers.OptionsOf("plugin.Pin.gone"), "a page that isn't there: no button")
end)

-- Custom rows and a live sample on a plugin's own page, like Daylight UI's pages.
local function drawPlugin(groups, sample)
    local DUI = stub.Load({ login = false })
    DUI:RegisterPlugin("Draw", { needs = { 1, 22 } })
    DUI:RegisterModule("Draw", { plugin = "Draw", label = "Draw", defaults = { size = 4 },
        options = { pages = { { id = "main", label = "Draw", desc = "The plugin's page.", sample = sample,
            groups = groups } } } })
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.errors = {}
    return DUI
end

local function rowsOf(DUI)
    local pf = DUI.OptionsPanel.PageFrame()
    local list = {}
    for _, card in ipairs(pf and pf.cards or {}) do
        for _, row in ipairs(card.rows) do list[#list + 1] = row end
    end
    return list
end

T.test("api pages: a plugin's custom row draws into its row, sized and refreshed", function()
    local built, updated = nil, 0
    local DUI = drawPlugin({ { label = "List", items = {
        { type = "custom", label = "Spells", build = function(row) built = row end,
          update = function() updated = updated + 1 end, height = function() return 120 end },
        { type = "slider", key = "size", label = "Size", min = 1, max = 10, desc = "How big it is." },
    } } })
    DUI.OptionsPanel.Show("Draw.main")
    stub.RunTimers()
    T.truthy(built, "build got its row")
    T.eq(built:GetHeight(), 120, "the height it asked for")
    T.truthy(updated >= 1, "update runs on a refresh")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api pages: a custom row that errors is reported and the page still works", function()
    local DUI = drawPlugin({ { label = "List", items = {
        { type = "custom", label = "Broken", build = function() error("plugin build") end,
          height = function() error("plugin height") end },
        { type = "slider", key = "size", label = "Size", min = 1, max = 10, desc = "How big it is." },
    } } })
    DUI.OptionsPanel.Show("Draw.main")
    stub.RunTimers()
    T.eq(DUI.OptionsPanel.Current(), "Draw.main")
    local labels = {}
    for _, row in ipairs(rowsOf(DUI)) do labels[#labels + 1] = row.item.label end
    T.truthy(table.concat(labels, ","):find("Size", 1, true), "the other rows are there")
    T.truthy(#stub.errors >= 1, "the error is reported")
    for _, e in ipairs(stub.errors) do T.truthy(tostring(e):find("plugin", 1, true), tostring(e)) end
end)

T.test("api pages: a plugin page's sample shows above it; a broken one shows none", function()
    local refreshed
    local DUI = drawPlugin({ { label = "Look", items = {
        { type = "slider", key = "size", label = "Size", min = 1, max = 10, desc = "How big it is." },
    } } }, function(parent)
        local f = CreateFrame("Frame", nil, parent)
        return { frame = f, Refresh = function(width) refreshed = width; f:SetSize(width, 60); return 60 end }
    end)
    DUI.OptionsPanel.Show("Draw.main")
    stub.RunTimers()
    T.truthy(refreshed, "the sample was drawn")
    T.truthy(DUI.OptionsPanel.Strip():IsShown(), "the strip shows")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))

    local DUI2 = drawPlugin({ { label = "Look", items = {
        { type = "slider", key = "size", label = "Size", min = 1, max = 10, desc = "How big it is." },
    } } }, function() error("plugin sample") end)
    DUI2.OptionsPanel.Show("Draw.main")
    stub.RunTimers()
    T.eq(DUI2.OptionsPanel.Current(), "Draw.main", "the page still opens")
    T.falsy(DUI2.OptionsPanel.Strip():IsShown(), "no strip")
    T.truthy(#stub.errors >= 1, "the error is reported")
end)

T.test("api pages: a custom row in an added group is guarded too", function()
    local DUI, me = pinPlugin()
    stub.errors = {}
    me.AddOptionsGroup("UnitFrames.raid", { label = "Pin list", items = {
        { type = "custom", label = "Pins", build = function() error("plugin group build") end },
    } })
    DUI.OptionsPanel.Show("Pin.added")
    stub.RunTimers()
    T.eq(DUI.OptionsPanel.Current(), "Pin.added", "the page still opens")
    T.truthy(#stub.errors >= 1)
    for _, e in ipairs(stub.errors) do T.truthy(tostring(e):find("plugin", 1, true), tostring(e)) end
end)
