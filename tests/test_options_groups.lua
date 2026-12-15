local stub = require("stub")

-- The options window's rail lists pages by group (Options.GROUPS in
-- Options/Groups.lua): what a player looks for on screen, not which module
-- made the page. Page ids, card labels and saved keys never change; only
-- where a page is listed, and sometimes the name it is listed under.

local ALL = { "module", "actionbars", "buffs", "skins", "bags", "nameplates", "tooltip", "procs", "qol",
              "auctionhouse", "chat", "infopanel", "quests" }

-- The game's controller mode, as tests/test_padbars.lua fakes it.
local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function done()
    _G.GamepadMode, _G.InputUtil = nil, nil
end

-- Every test clears the controller fake even when it fails, so the next file
-- in a plain run never starts in controller mode.
local function test(name, fn)
    T.test(name, function()
        local ok, err = pcall(fn)
        done()
        if not ok then error(err, 0) end
    end)
end

-- A plugin's module, as tests/test_plugins.lua makes one: one page, one setting.
local function barsModule()
    return { plugin = "MyPlugin", label = "Bars", defaults = { size = 4 },
        options = { pages = { { id = "main", label = "Bars", desc = "The plugin's bars.",
            groups = { { label = "Size", items = { { type = "slider", key = "size", label = "Bar size",
                min = 1, max = 10, step = 1, desc = "How big the bars are." } } } } } } } }
end

-- The core and every module, as in game a plugin loads after them and before login.
-- opts.pad: the game's controller mode on. opts.plugin: a plugin with a page
-- of its own (it also brings General > Plugins).
local function loadAll(opts)
    opts = opts or {}
    local spec = { login = false, before = function() controller(opts.pad == true) end }
    for _, name in ipairs(ALL) do spec[name] = true end
    local DUI = stub.Load(spec)
    if opts.plugin then
        DaylightUI:RegisterPlugin("MyPlugin", { title = "My Plugin", author = "Ann", needs = { 1, 0 },
            icon = "Interface\\AddOns\\MyPlugin\\icon.png", color = "66cc99", short = "Mine" })
        DaylightUI:RegisterModule("MyBars", barsModule())
    end
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    return DUI
end

-- The groups must exist before anything else here means anything.
local function groups(O)
    T.truthy(type(O.GROUPS) == "table", "Options.GROUPS is a list of groups")
    T.truthy(type(O.GroupOf) == "function", "Options.GroupOf(pageId) exists")
    return O.GROUPS
end

local function groupLabel(g)
    return type(g) == "table" and g.label or nil
end

-- Today's page ids (every page of the window before the regroup), each of
-- which the setup guide, the tour, plugins and /dui commands may open by id.
local TODAY = {
    "home", "appearance", "fade", "damage", "combattext", "gradients", "layout", "profiles", "donators",
    "UnitFrames.player", "UnitFrames.target", "UnitFrames.focus", "UnitFrames.party", "UnitFrames.raid",
    "UnitFrames.raid20", "UnitFrames.raid40", "UnitFrames.arena", "UnitFrames.targettarget",
    "UnitFrames.focustarget", "UnitFrames.partyTarget", "UnitFrames.pet", "UnitFrames.pettarget",
    "UnitFrames.colors", "UnitFrames.portraits", "UnitFrames.castbars", "UnitFrames.swing",
    "UnitFrames.druidbars", "UnitFrames.personal", "UnitFrames.extras", "UnitFrames.clickcast",
    "UnitFrames.auralists",
    "ActionBars.bars", "ActionBars.barlayout", "ActionBars.menus", "cdm.layout",
    "ActionBars.controller", "ActionBars.controllerhud", "controllerlayout", "Tooltip.controller",
    "InfoPanel.panel", "InfoPanel.xp", "InfoPanel.meter", "InfoPanel.map", "InfoPanel.data", "InfoPanel.databar",
    "InfoPanel.tracker",
    "Quests.tracker", "Quests.navigation", "Quests.map", "Quests.colors",
    "Bags.bags", "Bags.bags_bank", "Bags.bags_viewer", "Bags.bags_categories",
    "Nameplates.plates", "Nameplates.target", "Nameplates.bars", "Nameplates.threat", "Nameplates.cast",
    "Nameplates.auras", "Nameplates.friendly",
    "Buffs.buffs", "Buffs.debuffs", "Buffs.categories",
    "Procs.alerts", "Procs.general",
    "Tooltip.tooltip", "Chat.chat",
    "AuctionHouse.window", "AuctionHouse.trade", "AuctionHouse.prices",
    "QoL.qol", "QoL.loot", "QoL.flight", "QoL.zone", "QoL.scenes", "UnitFrames.leader",
    "Character.window", "NPC.window", "windows", "Skins.skins", "Skins.rolls",
    "patchnotes",
}

-- The rail, top to bottom: each group's name, the heading over it (a run of
-- groups starts under "On screen" or "Windows") and its pages in order.
local UNIT_FRAMES = {
    "UnitFrames.player", "UnitFrames.target", "UnitFrames.focus", "UnitFrames.party", "UnitFrames.raid",
    "UnitFrames.raid20", "UnitFrames.raid40", "UnitFrames.arena", "UnitFrames.targettarget",
    "UnitFrames.focustarget", "UnitFrames.partyTarget", "UnitFrames.pet", "UnitFrames.pettarget",
    "UnitFrames.colors", "UnitFrames.portraits", "UnitFrames.castbars", "UnitFrames.swing",
    "UnitFrames.druidbars", "UnitFrames.personal", "UnitFrames.extras", "UnitFrames.clickcast",
    "UnitFrames.auralists", "UnitFrames.leader",
}
local RAIL = {
    { label = "Home", pages = { "home" } },
    { label = "Look", pages = { "appearance", "gradients", "fade", "layout" } },
    { label = "Unit frames", heading = "On screen", pages = UNIT_FRAMES, anyOrder = true },
    { label = "Action bars", pages = { "ActionBars.barlayout", "ActionBars.bars", "ActionBars.menus", "cdm.layout" } },
    { label = "Nameplates", pages = { "Nameplates.plates", "Nameplates.target", "Nameplates.bars",
        "Nameplates.threat", "Nameplates.cast", "Nameplates.auras", "Nameplates.friendly" } },
    { label = "Buffs and alerts", pages = { "Buffs.buffs", "Buffs.debuffs", "Buffs.categories",
        "Procs.alerts", "Procs.general", "combattext", "damage" } },
    { label = "Minimap and info", pages = { "InfoPanel.map", "InfoPanel.panel", "InfoPanel.xp", "InfoPanel.meter",
        "InfoPanel.data", "InfoPanel.databar", "QoL.loot", "QoL.zone", "QoL.flight" } },
    { label = "Quests", pages = { "Quests.tracker", "Quests.navigation", "Quests.map", "Quests.colors",
        "InfoPanel.tracker" } },
    { label = "Chat", pages = { "Chat.chat" } },
    { label = "Tooltips", pages = { "Tooltip.tooltip" } },
    { label = "Bags", heading = "Windows", pages = { "Bags.bags", "Bags.bags_bank", "Bags.bags_viewer",
        "Bags.bags_categories" } },
    { label = "Game windows", pages = { "Character.window", "NPC.window", "windows", "AuctionHouse.window",
        "AuctionHouse.trade", "AuctionHouse.prices", "Skins.skins", "Skins.rolls" } },
    { label = "Automations", pages = { "QoL.qol", "QoL.scenes" } },
    { label = "Controller", pages = { "ActionBars.controller", "ActionBars.controllerhud", "controllerlayout",
        "Tooltip.controller" } },
    { label = "Profiles", pages = { "profiles" }, anyHeading = true },
    { label = "Plugins", pages = { "plugins" }, anyHeading = true },
    { label = "What's new", pages = { "patchnotes" } },
    { label = "Supporters", pages = { "donators" } },
}

test("every page of the options window is listed in a group, with a mouse or a controller", function()
    for _, pad in ipairs({ false, true }) do
        local DUI = loadAll({ pad = pad })
        local O = DUI.Options
        groups(O)
        local missing, n = {}, 0
        for id in O.Pages() do
            n = n + 1
            if O.GroupOf(id) == nil then missing[#missing + 1] = id end
        end
        T.truthy(n > 60, "every module's pages were registered (" .. n .. ")")
        if pad then T.truthy(O.GetPage("controllerlayout"), "the Controller pages are there in controller mode") end
        T.eq(#missing, 0, "controller " .. tostring(pad) .. ", in no group: " .. table.concat(missing, ", "))
        done()
    end
end)

test("every page is listed once", function()
    local DUI = loadAll({ pad = true })
    local list = groups(DUI.Options)
    local seen, twice = {}, {}
    for _, g in ipairs(list) do
        T.truthy(type(g.pages) == "table", tostring(g.label) .. " has a page list")
        for _, id in ipairs(g.pages) do
            if seen[id] then twice[#twice + 1] = id .. " (" .. seen[id] .. " and " .. tostring(g.label) .. ")" end
            seen[id] = seen[id] or tostring(g.label)
        end
    end
    T.eq(#twice, 0, "listed twice: " .. table.concat(twice, ", "))
end)

-- A module that is off registers no pages, so a group may name pages that
-- aren't there in a given game. Here every module is on, the controller mode
-- too and a plugin brings General > Plugins: every page a group may list is
-- registered, so an id that still opens nothing is a typo.
test("a group only lists pages that exist when everything is on", function()
    local DUI = loadAll({ pad = true, plugin = true })
    local O = DUI.Options
    local bad = {}
    for _, g in ipairs(groups(O)) do
        for _, id in ipairs(g.pages or {}) do
            if type(id) ~= "string" or not O.GetPage(id) then
                bad[#bad + 1] = tostring(g.label) .. ": " .. tostring(id)
            end
        end
    end
    T.eq(#bad, 0, "no such page: " .. table.concat(bad, ", "))
end)

test("the groups come in the rail's order with their headings, each holding its pages", function()
    local DUI = loadAll({ pad = true, plugin = true })
    local list = groups(DUI.Options)
    local got, want = {}, {}
    for i, g in ipairs(list) do got[i] = tostring(g.label) end
    for i, g in ipairs(RAIL) do want[i] = g.label end
    T.eq(table.concat(got, ", "), table.concat(want, ", "), "the rail, top to bottom")
    local ids = {}
    for i, expect in ipairs(RAIL) do
        local g = list[i]
        T.truthy(type(g.id) == "string" and g.id ~= "", expect.label .. " has an id")
        T.isnil(ids[g.id], "group id " .. tostring(g.id) .. " used once")
        ids[g.id] = true
        if not expect.anyHeading then
            T.eq(g.heading, expect.heading, expect.label .. "'s heading")
        end
        local pages = {}
        for j, id in ipairs(g.pages or {}) do pages[j] = id end
        local w = {}
        for j, id in ipairs(expect.pages) do w[j] = id end
        if expect.anyOrder then
            table.sort(pages)
            table.sort(w)
        end
        T.eq(table.concat(pages, ", "), table.concat(w, ", "), expect.label .. "'s pages")
    end
end)

test("pages keep their ids and open as before, each listed in a group", function()
    local DUI = loadAll({ pad = true })
    local O = DUI.Options
    groups(O)
    for _, id in ipairs(TODAY) do
        local page = O.GetPage(id)
        T.truthy(page, id .. " still opens by its id")
        T.eq(page.id, id)
        T.truthy(O.GroupOf(id), id .. " is listed in a group")
    end
end)

test("a page can be listed under a clearer name without changing its own", function()
    local DUI = loadAll()
    local O = DUI.Options
    groups(O)
    T.truthy(type(O.PageLabel) == "function", "Options.PageLabel(pageId) exists")
    local renamed = {
        ["UnitFrames.colors"] = { "Shared look", "Look" },
        ["InfoPanel.panel"] = { "Info panel", "General" },
        ["Procs.general"] = { "Every alert", "General" },
    }
    for id, names in pairs(renamed) do
        T.eq(O.PageLabel(id), names[1], id .. " is listed as")
        T.eq(O.GetPage(id).label, names[2], id .. "'s own label is unchanged")
    end
    T.eq(O.PageLabel("UnitFrames.player"), "Player", "a page with no other name keeps its own")
    T.eq(O.PageLabel("Chat.chat"), O.GetPage("Chat.chat").label)
end)

-- Plugin sections stay their own rail entries after Daylight UI's groups, as
-- today: no group takes them in. A plugin's card placed after a named card
-- on one of Daylight UI's pages still lands there when that page moved group.
test("a plugin's section still lists after ours, and its cards still land on pages that moved", function()
    local DUI = loadAll({ plugin = true })
    local O = DUI.Options
    groups(O)
    local sections = O.Sections()
    local last = sections[#sections]
    T.eq(last.id, "plugin:MyPlugin", "the plugin's section comes last")
    T.eq(last.plugin, "MyPlugin")
    T.eq(last.pages[1].id, "MyBars.main", "with its page")
    T.isnil(O.GroupOf("MyBars.main"), "no group swallows a plugin's page")
    for _, g in ipairs(O.GROUPS) do
        for _, id in ipairs(g.pages or {}) do T.truthy(id ~= "MyBars.main", tostring(g.label) .. " lists no plugin page") end
    end
    T.truthy(DUI.OptionsTheme.SECTIONS["plugin:MyPlugin"], "its icon and color are kept")
    T.eq(groupLabel(O.GroupOf("plugins")), "Plugins", "General > Plugins has a row of its own")

    -- The Zone title page moves from Extras to "Minimap and info".
    -- Only errors from here on count: the bags log one at login in a game with no bag API.
    local before = #stub.errors
    local ok = DUI.API.For("MyBars").AddOptionsGroup("QoL.zone", { label = "Heals", items = {
        { type = "toggle", key = "on", label = "Show heals", desc = "Shows the heals.", default = false } } }, "Zone title")
    T.eq(ok, true)
    local page, at, after = O.GetPage("QoL.zone"), nil, nil
    for i, g in ipairs(page.groups) do
        if g.label == "Zone title" then after = i end
        if string.find(tostring(g.label), "Heals", 1, true) then at = i end
    end
    T.truthy(after and at, "both cards are on the page")
    T.eq(at, after + 1, "the plugin's card right after the one it named")
    T.eq(groupLabel(O.GroupOf("QoL.zone")), "Minimap and info")
    T.eq(#stub.errors, before, tostring(stub.errors[before + 1]))
end)

test("the zone title animation switch is listed once", function()
    local DUI = loadAll()
    local where = {}
    for id, page in DUI.Options.Pages() do
        if page.scope == "QoL" then
            for _, g in ipairs(page.groups) do
                for _, item in ipairs(g.items or {}) do
                    if item.key == "zoneTitle" then where[#where + 1] = id .. " > " .. tostring(g.label) end
                end
            end
        end
    end
    T.eq(#where, 1, "on: " .. table.concat(where, ", "))
    T.eq(where[1], "QoL.zone > Zone title", "on the Zone title page")
end)

test("Proc Alerts has no two cards with the same title", function()
    local DUI = loadAll()
    local seen, twice = {}, {}
    for id, page in DUI.Options.Pages() do
        if page.scope == "Procs" then
            for _, g in ipairs(page.groups) do
                local label = tostring(g.label)
                if seen[label] then twice[#twice + 1] = label .. " (" .. seen[label] .. " and " .. id .. ")" end
                seen[label] = seen[label] or id
            end
        end
    end
    T.eq(#twice, 0, "twice: " .. table.concat(twice, ", "))
end)

test("no card is empty", function()
    local DUI = loadAll({ pad = true })
    local empty = {}
    for id, page in DUI.Options.Pages() do
        for _, g in ipairs(page.groups) do
            if type(g.items) ~= "table" or #g.items == 0 then empty[#empty + 1] = id .. " > " .. tostring(g.label) end
        end
    end
    T.eq(#empty, 0, "empty: " .. table.concat(empty, ", "))
end)
