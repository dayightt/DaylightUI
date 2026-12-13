local stub = require("stub")

-- Plugins (Plugins.lua): other people's addons built on DaylightUI, each with one
-- or more modules under its own name. As in game, a plugin loads after the core
-- and before login, so here the core loads, the plugin registers, then login fires.

local function withPlugin(register)
    local DUI = stub.Load({ login = false })
    register(DUI)
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    return DUI
end

-- A small plugin module: one page, one setting.
local function barsModule(name, plugin, extra)
    local def = { plugin = plugin, label = "Bars", defaults = { size = 4 },
        options = { pages = { { id = "main", label = "Bars", desc = "The plugin's bars.",
            groups = { { label = "Size", items = { { type = "slider", key = "size", label = "Bar size",
                min = 1, max = 10, step = 1, desc = "How big the bars are." } } } } } } } }
    for k, v in pairs(extra or {}) do def[k] = v end
    return def
end

local function sectionOf(DUI, id)
    for _, s in ipairs(DUI.Options.Sections()) do
        if s.id == id then return s end
    end
end

T.test("plugins: what a plugin is comes from its .toc when it doesn't say, color codes taken out", function()
    local DUI = withPlugin(function(DUI)
        stub.addonMeta.MyPlugin = { Title = "|cff33ff99My|r Plugin", Author = "Ann", Version = "2.1",
            ["X-Website"] = "example.com/my", Notes = "Bars and more." }
        DUI.RegisterPlugin("MyPlugin")
    end)
    local p = DUI.Plugins.list.MyPlugin
    T.eq(p.title, "My Plugin")
    T.eq(p.author, "Ann")
    T.eq(p.version, "2.1")
    T.eq(p.website, "example.com/my")
    T.eq(p.desc, "Bars and more.")
    T.falsy(p.off, "made for this DaylightUI")
end)

T.test("plugins: the (DaylightUI Plugin) tag is left off the title shown, and a plugin without it is named on General > Plugins", function()
    local DUI = withPlugin(function(DUI)
        stub.addonMeta.Tagged = { Title = "|cff33ff99Raid Notes|r (DaylightUI Plugin)" }
        stub.addonMeta.Loose = { Title = "Loose Bars" }
        stub.addonMeta.NoToc = {}
        DUI.RegisterPlugin("Tagged")
        DUI.RegisterPlugin("Loose")
        DUI.RegisterPlugin("NoToc", { title = "Given (Daylight UI plugin)" })
    end)
    local P = DUI.Plugins
    T.eq(P.list.Tagged.title, "Raid Notes")
    T.falsy(P.list.Tagged.untagged)
    T.eq(P.list.Loose.title, "Loose Bars")
    T.truthy(P.list.Loose.untagged, "its AddOns list name lacks the tag")
    T.eq(P.list.NoToc.title, "Given", "the tag comes off a given title too")
    T.falsy(P.list.NoToc.untagged, "no .toc to judge")
    T.falsy(P.list.Loose.off, "still runs")
    local function says(name)
        for _, g in ipairs(DUI.Options.GetPage("plugins").groups) do
            if g.label == P.list[name].title then
                for _, it in ipairs(g.items) do
                    local t = type(it.label) == "function" and it.label() or it.label
                    if type(t) == "string" and t:find("(DaylightUI Plugin)", 1, true) then return t end
                end
            end
        end
    end
    T.eq(says("Loose"), 'Its name in the AddOns list should read "Loose Bars (DaylightUI Plugin)": every plugin\'s does.')
    T.isnil(says("Tagged"))
end)

T.test("plugins: one missing the AddOns list category, or filed under another addon, is told on General > Plugins", function()
    local DUI = withPlugin(function(DUI)
        stub.addonMeta.Filed = { Title = "Filed (DaylightUI Plugin)", Category = "DaylightUI Plugins", Group = "Filed" }
        stub.addonMeta.NoCat = { Title = "No Cat (DaylightUI Plugin)" }
        stub.addonMeta.Tucked = { Title = "Tucked (DaylightUI Plugin)", Category = "DaylightUI Plugins", Group = "DaylightUI" }
        stub.addonMeta.Bare = {}
        DUI.RegisterPlugin("Filed")
        DUI.RegisterPlugin("NoCat")
        DUI.RegisterPlugin("Tucked")
        DUI.RegisterPlugin("Bare")
    end)
    local P = DUI.Plugins
    T.falsy(P.list.Filed.unfiled)
    T.truthy(P.list.NoCat.unfiled, "no Category line")
    T.truthy(P.list.Tucked.unfiled, "grouped under DaylightUI, so its heading is lost")
    T.falsy(P.list.Bare.unfiled, "no .toc to judge")
    local function says(name)
        for _, g in ipairs(DUI.Options.GetPage("plugins").groups) do
            if g.label == P.list[name].title then
                for _, it in ipairs(g.items) do
                    local t = type(it.label) == "function" and it.label() or it.label
                    if type(t) == "string" and t:find("## Category", 1, true) then return t end
                end
            end
        end
    end
    T.eq(says("NoCat"), 'Its .toc should say "## Category: DaylightUI Plugins" and "## Group: NoCat", so it sits under the plugins\' heading in the AddOns list.')
    T.isnil(says("Filed"))
end)

T.test("plugins: a plugin's modules get its own section under the Plugins heading, their settings in the profile", function()
    local DUI = withPlugin(function(DUI)
        DaylightUI:RegisterPlugin("MyPlugin", { title = "My Plugin", author = "Ann", needs = { 1, 0 },
            icon = "Interface\\AddOns\\MyPlugin\\icon.png", color = "66cc99", short = "Mine" })
        DaylightUI:RegisterModule("MyBars", barsModule("MyBars", "MyPlugin"))
    end)
    local s = sectionOf(DUI, "plugin:MyPlugin")
    T.truthy(s, "its own section")
    T.eq(s.plugin, "MyPlugin")
    T.eq(s.pages[1].id, "MyBars.main", "the module's page in it")
    T.isnil(sectionOf(DUI, "MyBars"), "not a section of the module's own")
    local last = DUI.Options.Sections()
    T.eq(last[#last].id, "plugin:MyPlugin", "after all of ours")
    T.eq(DUI:Get("MyBars", "size"), 4)
    DUI:Set("MyBars", "size", 7)
    T.eq(DUI.DB.Active().modules.MyBars.size, 7, "kept in the profile, as ours are")
    T.eq(DUI.OptionsTheme.Section("plugin:MyPlugin").short, "Mine")
    T.eq(DUI.OptionsTheme.IconFile("Interface\\AddOns\\MyPlugin\\icon.png"), "Interface\\AddOns\\MyPlugin\\icon.png",
        "its own icon file")
    T.truthy(string.find(DUI.OptionsTheme.IconFile("home"), "ui-section-home", 1, true), "ours by name")
    -- The rail: the heading over the plugin's button.
    local Panel = DUI.OptionsPanel
    Panel.Show("home")
    local head, b = Panel.Nav().pluginsHead, Panel.NavButton("plugin:MyPlugin")
    T.truthy(head and head:IsShown(), "the Plugins heading")
    T.eq(stub.Text(head.text), "Plugins")
    T.truthy(b:IsShown())
    T.truthy(select(5, head:GetPoint()) > select(5, b:GetPoint()), "above the plugin's button")
    T.falsy(stub.ChatContains("Options ("), "its pages are valid")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("plugins: without one, no heading and no Plugins page", function()
    local DUI = stub.Load()
    local Panel = DUI.OptionsPanel
    Panel.Show("home")
    local head = Panel.Nav().pluginsHead
    T.truthy(head == nil or not head:IsShown(), "no heading")
    T.isnil(DUI.Options.GetPage("plugins"), "no page")
end)

T.test("plugins: one that needs a newer DaylightUI, or was made for an older one, stays off and says so", function()
    local api = { major = 1, minor = 0 }
    for _, case in ipairs({ { needs = { 1, 5 }, says = "newer" }, { needs = "2.0", says = "newer" },
                            { needs = 0, says = "older" } }) do
        local DUI = withPlugin(function(DUI)
            DUI.API.major, DUI.API.minor = api.major, api.minor
            DUI.RegisterPlugin("Later", { title = "Later Plugin", needs = case.needs })
            DUI:RegisterModule("LaterBars", barsModule("LaterBars", "Later"))
        end)
        local p = DUI.Plugins.list.Later
        T.truthy(p.off, "off")
        T.truthy(stub.ChatContains("Later Plugin"), "one line, naming it")
        T.truthy(string.find(p.why, case.says, 1, true), case.says)
        T.falsy(DUI:GetModule("LaterBars").enabled, "its module stays off")
        T.isnil(sectionOf(DUI, "plugin:Later"), "no section")
        T.eq(#stub.errors, 0, "never an error")
    end
end)

T.test("plugins: a mistake in the call is an error; a module naming a plugin that never registered is shown on its own", function()
    local DUI = withPlugin(function(DUI)
        T.errors(function() DUI.RegisterPlugin() end, "no name")
        DUI.RegisterPlugin("Once")
        T.errors(function() DUI.RegisterPlugin("Once") end, "the same name twice")
        T.errors(function() DUI.RegisterPlugin("Bad", "nope") end, "a string for its table")
        DUI:RegisterModule("Lost", barsModule("Lost", "NoSuchPlugin"))
    end)
    T.truthy(stub.ChatContains("NoSuchPlugin"), "said")
    T.truthy(DUI:GetModule("Lost").enabled, "still on")
    T.truthy(sectionOf(DUI, "Lost"), "in a section of its own")
end)

T.test("plugins: an error in a plugin's own code says the plugin's name", function()
    local DUI = withPlugin(function(DUI)
        DUI.RegisterPlugin("Oops", { title = "Oops UI" })
        DUI:RegisterModule("OopsBars", barsModule("OopsBars", "Oops", {
            OnEnable = function() error("broke") end,
            OnStyleChanged = function() error("broke again") end }))
        DUI:RegisterModule("Fine", barsModule("Fine", nil, { OnEnable = function() error("ours") end }))
    end)
    local plugin, ours
    for _, e in ipairs(stub.errors) do
        if string.find(e, "broke", 1, true) then plugin = e end
        if string.find(e, "ours", 1, true) then ours = e end
    end
    T.truthy(plugin and string.find(plugin, "^Oops UI: "), "starts with the plugin's name: " .. tostring(plugin))
    T.truthy(ours and not string.find(ours, "^Oops UI"), "a module of no plugin as before")
end)

T.test("plugins: General > Plugins lists every plugin and pack with who made it; Open goes to the plugin's pages", function()
    local DUI = withPlugin(function(DUI)
        DUI.RegisterPlugin("MyPlugin", { title = "My Plugin", author = "Ann", version = "2.1", website = "example.com/my" })
        DUI:RegisterModule("MyBars", barsModule("MyBars", "MyPlugin"))
        DUI.RegisterPlugin("Later", { title = "Later Plugin", needs = { 9, 0 } })
        DUI.RegisterPack("Pack", { label = "Pack UI", author = "Bo", profiles = { { name = "Pack UI", data = {} } } })
    end)
    local page = DUI.Options.GetPage("plugins")
    T.truthy(page, "the page")
    local labels = {}
    for i, g in ipairs(page.groups) do labels[i] = g.label end
    T.deq(labels, { "My Plugin", "Later Plugin", "Pack UI" })
    T.truthy(string.find(page.groups[1].desc, "By Ann. Version 2.1.", 1, true), "credited")
    T.truthy(string.find(page.groups[3].desc, "By Bo.", 1, true))
    local open = page.groups[1].items[1]
    T.eq(open.text, "Open")
    T.falsy(DUI.Options.IsHidden(page, open))
    T.truthy(string.find(page.groups[2].items[1].label(), "newer", 1, true), "why it's off")
    open.func()
    T.eq(DUI.OptionsPanel.Current(), "MyBars.main", "on the plugin's page")
    T.falsy(stub.ChatContains("Options ("), "the page is valid")
end)

-- DaylightUI.API 1.3: each plugin's card has a switch to turn it off for this
-- character (needs a reload) and a line on what it changes.
local function rowOf(group, kind)
    for _, it in ipairs(group.items) do if it.type == kind then return it end end
end

T.test("plugins page: a switch turns a plugin off for this character", function()
    local DUI = withPlugin(function(DUI)
        stub.installedAddOns.Neon = true
        stub.loadedAddOns.Neon = true
        DUI.RegisterPlugin("Neon", { title = "Neon" })
    end)
    local page = DUI.Options.GetPage("plugins")
    local sw = rowOf(page.groups[1], "toggle")
    T.truthy(sw, "a switch")
    T.eq(sw.reload, true, "takes a reload")
    T.eq(sw.get(), true, "on")
    sw.set(false)
    T.eq(stub.addonState.Neon[UnitGUID("player")], false, "off for this character")
    T.eq(sw.get(), false)
    T.falsy(stub.ChatContains("Options ("), "the page is valid")
end)

T.test("plugins page: a line says what a plugin changes", function()
    local DUI = withPlugin(function(DUI)
        DUI.RegisterPlugin("Neon", { title = "Neon" })
        local me = DUI.API.For("Neon")
        me.AddText("a", { label = "A", text = function() return "" end })
        me.Hook(DUI.Style, "Accent", function() end)
        me.Hook(DUI.Style, "Pop", function() end)
    end)
    DUI.APIReport.Parts("castbar", function() return {} end)   -- no unit frames loaded here
    local me = DUI.API.For("Neon")
    me.Paint("castbar", function() end)
    local page = DUI.Options.GetPage("plugins")
    local line
    for _, it in ipairs(page.groups[1].items) do
        if it.type == "text" and type(it.label) == "function" and string.find(it.label() or "", "Hooks", 1, true) then line = it.label() end
    end
    T.truthy(line, "the line")
    T.truthy(string.find(line, "Paints cast bars.", 1, true), line)
    T.truthy(string.find(line, "Adds 1 text.", 1, true), line)
    T.truthy(string.find(line, "Hooks 2 functions.", 1, true), line)
end)

T.test("plugins page: an addon that changes things without registering gets a card", function()
    local DUI = withPlugin(function(DUI)
        DUI.RegisterPlugin("Neon", { title = "Neon" })
    end)
    stub.installedAddOns.Loose = true
    DUI.APIReport.Parts("castbar", function() return {} end)   -- no unit frames loaded here
    DUI.API.For("Loose").Paint("castbar", function() end)
    DUI.API.For("NotAnAddon").Paint("castbar", function() end)
    local page = DUI.Options.GetPage("plugins")
    local byLabel = {}
    for _, g in ipairs(page.groups) do byLabel[g.label] = g end
    T.truthy(byLabel.Loose, "its card")
    T.falsy(DUI.Options.IsHidden(page, rowOf(byLabel.Loose, "toggle")), "an installed addon: a switch")
    T.truthy(byLabel.NotAnAddon, "a card")
    T.truthy(DUI.Options.IsHidden(page, rowOf(byLabel.NotAnAddon, "toggle")), "not an addon: no switch")
end)

-- Only real plugins run. An addon that requires Daylight UI must be named
-- "Name (DaylightUI Plugin)" in the AddOns list, and the DaylightUI_ folder
-- names are Daylight UI's own. Anything else is refused: whatever it asks of
-- Daylight UI does nothing, with one line in chat, and no error.

-- The client's call stack while an addon's file runs (the folder is what's read).
local function from(folder, ...)
    local lines = {}
    for _, f in ipairs({ ... }) do lines[#lines + 1] = '[string "@Interface/AddOns/' .. f .. '/Core.lua"]:12: in function <x>' end
    lines[#lines + 1] = '[string "@Interface/AddOns/' .. folder .. '/' .. folder .. '.lua"]:5: in main chunk'
    return table.concat(lines, "\n")
end

-- deps: addon -> its required addons, as GetAddOnDependencies returns them.
local function asAddon(stack, deps, fn)
    local oldStack, oldDeps = _G.debugstack, C_AddOns.GetAddOnDependencies
    _G.debugstack = function() return stack end
    C_AddOns.GetAddOnDependencies = function(n)
        if deps[n] then return unpack(deps[n]) end
    end
    local ok, err = pcall(fn)
    _G.debugstack = oldStack
    return ok, err, function() C_AddOns.GetAddOnDependencies = oldDeps end
end

local function chatCount(text)
    local n = 0
    for _, m in ipairs(stub.chat) do
        if string.find(m, text, 1, true) then n = n + 1 end
    end
    return n
end

T.test("plugins: a plugin that requires Daylight UI without the name in the AddOns list is refused, its modules never run", function()
    local enabled = false
    local ok, err, undo
    local DUI = withPlugin(function(DUI)
        stub.addonMeta.Rip = { Title = "Rip Bars" }
        ok, err, undo = asAddon(from("Rip"), { Rip = { "DaylightUI" } }, function()
            DUI.RegisterPlugin("Rip", { needs = { 1, 0 } })
            DUI:RegisterModule("RipBars", barsModule("RipBars", "Rip", { OnEnable = function() enabled = true end }))
        end)
    end)
    undo()
    T.truthy(ok, tostring(err))
    T.truthy(DUI.Plugins.list.Rip.off, "off")
    T.falsy(enabled, "its module never started")
    T.isnil(sectionOf(DUI, "plugin:Rip"), "no section")
    T.eq(chatCount("Rip Bars"), 1, "one line in chat")
    T.truthy(stub.ChatContains("(DaylightUI Plugin)"), "says how it should be named")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("plugins: a plugin named right, and an addon that only uses Daylight UI when it's there, both run", function()
    local ok1, ok2, undo1, undo2
    local DUI = withPlugin(function(DUI)
        stub.addonMeta.Good = { Title = "Good Bars (DaylightUI Plugin)" }
        stub.addonMeta.Maps = { Title = "Maps" }
        ok1, _, undo1 = asAddon(from("Good"), { Good = { "DaylightUI" } }, function() DUI.RegisterPlugin("Good") end)
        ok2, _, undo2 = asAddon(from("Maps"), { Maps = {} }, function() DUI.RegisterPlugin("Maps") end)
    end)
    undo1(); undo2()
    T.truthy(ok1 and ok2)
    T.falsy(DUI.Plugins.list.Good.off)
    T.falsy(DUI.Plugins.list.Maps.off, "optional: not a plugin, so not held to the name")
    T.truthy(DUI.Plugins.list.Maps.untagged, "still told on General > Plugins")
end)

T.test("plugins: an addon in a DaylightUI_ folder that isn't Daylight UI's gets nothing, without an error", function()
    local DUI = withPlugin(function() end)
    stub.addonMeta.DaylightUI_FakeIcons = { Title = "Fake Icons (DaylightUI Plugin)" }
    local me, handle
    local ok, err, undo = asAddon(from("DaylightUI_FakeIcons"), {}, function()
        me = DUI.API.For("FakeIcons")
        me.AddNpcPortraits("cats", { label = "Cats", friendly = "a.png", foes = "b.png", size = 256 })
        handle = DUI.API.On("Login", function() end)
        me.AddNpcPortraits("dogs", { label = "Dogs", friendly = "a.png", foes = "b.png", size = 256 })
    end)
    undo()
    T.truthy(ok, tostring(err))
    T.truthy(me, "a view, so its calls don't error")
    T.isnil(handle, "no listener")
    T.isnil(DUI.APIReport.Changes("FakeIcons"), "nothing added")
    T.eq(chatCount("Fake Icons"), 1, "one line, however many calls")
    T.truthy(stub.ChatContains("DaylightUI_"), "says why")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("plugins: a refused addon's module without a plugin isn't registered either", function()
    local ok, err, undo
    local DUI = withPlugin(function(DUI)
        stub.addonMeta.Loner = { Title = "Loner" }
        ok, err, undo = asAddon(from("Loner"), { Loner = { "DaylightUI", "DaylightUI_UnitFrames" } }, function()
            DUI:RegisterModule("LonerThing", { label = "Loner" })
        end)
    end)
    undo()
    T.truthy(ok, tostring(err))
    T.isnil(DUI:GetModule("LonerThing"))
end)

T.test("plugins: the addon judged is the first one on the stack that isn't Daylight UI's", function()
    local DUI = withPlugin(function() end)
    stub.addonMeta.Rip = { Title = "Rip" }
    stub.addonMeta.Good = { Title = "Good (DaylightUI Plugin)" }
    local deps = { Rip = { "DaylightUI" }, Good = { "DaylightUI" } }
    local a, b, c
    local _, _, u1 = asAddon(from("Rip", "DaylightUI", "DaylightUI_UnitFrames"), deps, function() a = DUI.API.On("Login", function() end) end)
    local _, _, u2 = asAddon(from("Good", "DaylightUI"), deps, function() b = DUI.API.On("Login", function() end) end)
    local _, _, u3 = asAddon(from("DaylightUI_UnitFrames"), deps, function() c = DUI.API.On("Login", function() end) end)
    u1(); u2(); u3()
    T.isnil(a, "called through Daylight UI's own code: still the plugin")
    T.truthy(b)
    T.truthy(c, "Daylight UI's own modules")
end)

T.test("plugins: Daylight UI's own folders are exactly the ones it ships", function()
    local DUI = withPlugin(function() end)
    local f = assert(io.open(".pkgmeta"))
    local text = f:read("*a")
    f:close()
    local shipped = { DaylightUI = true }
    for name in string.gmatch(text, "DaylightUI/(DaylightUI_%w+):") do shipped[name] = true end
    for name in pairs(shipped) do T.truthy(DUI.Plugins.Own(name), name) end
    T.falsy(DUI.Plugins.Own("DaylightUI_FakeIcons"))
    T.falsy(DUI.Plugins.Own("daylightui_unitframes2"))
end)
