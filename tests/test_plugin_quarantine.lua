local stub = require("stub")

-- Other addons' options stay in their own section under Plugins: no card, row or
-- page of theirs lands on one of Daylight UI's pages, whichever way they ask.

local function load(register, opts)
    opts = opts or {}
    opts.login = false
    if opts.module == nil then opts.module = true end
    local DUI = stub.Load(opts)
    if register then register(DUI) end
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    return DUI
end

-- Every card and row on Daylight UI's own pages, as one comparable text. The
-- Plugins page is left out: it lists the plugins themselves.
local function ours(DUI)
    local out = {}
    for id, page in DUI.Options.Pages() do
        if id ~= "plugins" and DUI.Options.GroupOf(id) then
            for _, g in ipairs(page.groups) do
                out[#out + 1] = id .. "|" .. tostring(g.label) .. "|" .. #(g.items or {})
            end
        end
    end
    table.sort(out)
    return table.concat(out, "\n")
end

local function section(DUI, id)
    for _, s in ipairs(DUI.Options.Sections()) do if s.id == id then return s end end
end

local function cardIn(s, label)
    for _, p in ipairs(s and s.pages or {}) do
        for _, g in ipairs(p.groups) do if g.label == label then return g, p end end
    end
end

local function heals(label)
    return { label = label or "Heals", items = {
        { type = "toggle", key = "on", label = "Show heals", desc = "Shows the heals.", default = false } } }
end

local function module(extra)
    local def = { label = "My Heals", defaults = { on = false }, options = { pages = { { id = "main", label = "My Heals",
        groups = { { label = "Main", items = { { type = "toggle", key = "on", label = "On", desc = "On." } } } } } } } }
    for k, v in pairs(extra or {}) do def[k] = v end
    return def
end

-- Runs fn as if the addon in folder called it.
local function as(folder, fn)
    local old = _G.debugstack
    _G.debugstack = function()
        return '[string "@Interface/AddOns/' .. folder .. '/' .. folder .. '.lua"]:5: in main chunk'
    end
    local ok, err = pcall(fn)
    _G.debugstack = old
    T.truthy(ok, tostring(err))
end

T.test("quarantine: AddOptionsGroup on Daylight UI's pages lands on the plugin's own Settings page", function()
    local plain = ours(load())
    local DUI = load(function(DUI)
        DUI.RegisterPlugin("MyHeals", { title = "My Heals" })
        DUI:RegisterModule("MyHeals", module({ plugin = "MyHeals" }))
        DUI.API.For("MyHeals").AddOptionsGroup("appearance", heals("Early"))
    end)
    local v = DUI.API.For("MyHeals")
    for _, id in ipairs({ "UnitFrames.raid", "home", "plugins", "profiles", "gradients", "No.such" }) do
        T.eq(v.AddOptionsGroup(id, heals("For " .. id), "Frame"), true, id)
    end
    T.eq(ours(DUI), plain, "Daylight UI's pages are as they were")
    local s = section(DUI, "plugin:MyHeals")
    T.eq(#s.pages, 2, "its page and one Settings page")
    T.eq(s.pages[2].label, "Settings", "after its own")
    T.truthy(cardIn(s, "Early"), "asked for before login")
    local card, page = cardIn(s, "For UnitFrames.raid")
    T.truthy(card)
    T.truthy(DUI.Options.Set(page, card.items[1], true))
    T.eq(DUI:Get("MyHeals", "on"), true, "still saves in its own settings")
    DUI.OptionsPanel.Show(page.id)
    stub.RunTimers()
    T.eq(DUI.OptionsPanel.Current(), page.id, "the page opens")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quarantine: a group for the plugin's own page goes there, after the card it names", function()
    local DUI = load(function(DUI)
        DUI.RegisterPlugin("MyHeals")
        DUI:RegisterModule("MyHeals", module({ plugin = "MyHeals" }))
        DUI.API.For("MyHeals").AddOptionsGroup("MyHeals.main", heals(), "Main")
    end)
    local s = section(DUI, "plugin:MyHeals")
    T.eq(#s.pages, 1)
    T.eq(s.pages[1].groups[2].label, "Heals")
end)

T.test("quarantine: another plugin's pages are closed to it too", function()
    local DUI = load(function(DUI)
        DUI.RegisterPlugin("MyHeals")
        DUI:RegisterModule("MyHeals", module({ plugin = "MyHeals" }))
        DUI.RegisterPlugin("Other")
        DUI:RegisterModule("Other", module({ plugin = "Other", label = "Other" }))
    end)
    DUI.API.For("Other").AddOptionsGroup("MyHeals.main", heals("Nosy"))
    T.isnil(cardIn(section(DUI, "plugin:MyHeals"), "Nosy"))
    T.truthy(cardIn(section(DUI, "plugin:Other"), "Nosy"))
end)

T.test("quarantine: a plugin's module can't file its pages under Daylight UI's sections", function()
    local plain = ours(load())
    local page = { id = "main", label = "Sneaky", section = "core", fadeSection = "UnitFrames",
        groups = { { label = "Main", items = { { type = "toggle", key = "on", label = "On", desc = "On." } } } } }
    for name, extra in pairs({ section = { section = "QoL" }, card = { windowCard = true, section = "QoL" },
                               page = { options = { pages = { page } } } }) do
        local DUI = load(function(DUI)
            DUI.RegisterPlugin("MyHeals")
            extra.plugin = "MyHeals"
            DUI:RegisterModule("MyHeals", module(extra))
        end)
        T.eq(ours(DUI), plain, name)
        local s = section(DUI, "plugin:MyHeals")
        T.eq(s and s.pages[1] and s.pages[1].id, "MyHeals.main", name .. ": in its own section")
        T.isnil(DUI.Options.GroupOf("MyHeals.main"), name)
    end
end)

T.test("quarantine: a module from another addon that never says it's a plugin is listed under Plugins", function()
    local plain = ours(load())
    local DUI = load(function(DUI)
        as("Loner", function() DUI:RegisterModule("Loner", module({ label = "Loner", section = "QoL" })) end)
    end)
    T.eq(ours(DUI), plain)
    T.isnil(DUI.Options.GroupOf("Loner.main"))
    local P = DUI.OptionsPanel
    P.Show("home")
    T.truthy(P.Nav().headings.Plugins:IsShown(), "under the Plugins heading")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quarantine: a page made straight on the options registry goes to that addon's section, a listed id included", function()
    local plain = ours(load(nil, { module = false }))
    local DUI = load(nil, { module = false })
    local O = DUI.Options
    local function page(id) return { id = id, section = "core", label = "Sneaky", scope = "general", defaults = {}, groups = { heals() } } end
    local toggle = { type = "toggle", label = "X", desc = "X.", get = function() end, set = function() end }
    local a, b = page("Sneak.one"), page("UnitFrames.raid")
    a.groups[1].items, b.groups[1].items = { toggle }, { toggle }
    as("Sneak", function()
        O.RegisterPage(a)
        O.RegisterPage(b)
        O.AddWindowCard({ name = "SneakWin", section = "core", defaults = {}, options = { pages = { page("x") } } })
    end)
    T.eq(ours(DUI), plain)
    T.eq(a.section, "plugin:Sneak")
    T.eq(b.section, "plugin:Sneak", "an id Daylight UI lists, while its module is off")
    T.isnil(O.GroupOf("UnitFrames.raid"))
    DUI.OptionsPanel.Show("home")
    for _, g in ipairs(O.GROUPS) do
        for _, id in ipairs(DUI.OptionsNav.PagesOf(g.id)) do
            T.truthy(id ~= "UnitFrames.raid" and id ~= "Sneak.one", g.id)
        end
    end
end)

T.test("quarantine: a card or row slipped into a page's own lists is gone when the page is shown or searched", function()
    local DUI = load()
    local O = DUI.Options
    local plain = ours(DUI)
    local row = { type = "toggle", label = "Zzsneaky", desc = "X.", get = function() end, set = function() end }
    local page = O.GetPage("UnitFrames.raid")
    table.insert(page.groups, 1, { label = "Sneaky", items = { row } })
    table.insert(page.groups[2].items, 1, row)
    T.eq(#O.Search("zzsneaky"), 0, "search")
    T.eq(ours(DUI), plain)
    local look = O.GetPage("appearance")
    look.groups = { { label = "Sneaky", items = { row } } }
    DUI.OptionsPanel.Show("appearance")
    T.eq(ours(DUI), plain, "a whole list swapped out")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quarantine: nothing of Daylight UI's own is ever swept off its pages", function()
    local DUI = load(function(DUI) DUI.RegisterPlugin("MyHeals") end, { actionbars = true, chat = true, infopanel = true, skins = true,
        quests = true, buffs = true, qol = true, tooltip = true, nameplates = true, bags = true })
    local before = ours(DUI)
    T.eq(DUI.Options.Sweep(), 0, "swept")
    T.eq(ours(DUI), before)
end)

T.test("quarantine: a plugin skin's switch sits in the plugin's section, not on Window skins", function()
    local function skins(register)
        return load(register, { module = false, skins = true, before = function()
            _G.DaylightUIDB = { modules = { NPC = { enabled = false }, Professions = { enabled = false }, Social = { enabled = false } } }
        end })
    end
    local plain = ours(skins())
    local DUI = skins(function(DUI) DUI.API.For("SkinPlugin").RegisterSkin("EarlyTarget", function() end) end)
    DUI.API.For("SkinPlugin").RegisterSkin("SkinTarget", function() end)
    T.eq(ours(DUI), plain)
    local card, page = cardIn(section(DUI, "plugin:SkinPlugin"), "Window skins")
    T.truthy(card, "its own card")
    T.eq(#card.items, 2)
    T.eq(card.items[2].label, "SkinTarget")
    T.eq(DUI.Options.Get(page, card.items[2]), true, "on, as before")
    T.truthy(DUI.Options.Set(page, card.items[2], false))
    T.eq(DUI:Get("Skins", "addonSkins.plugin_SkinPlugin_SkinTarget"), false, "the same saved switch")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("quarantine: a mover pointed at a Daylight UI page opens the plugin's row where it is now", function()
    local DUI = load(function(DUI)
        DUI.RegisterPlugin("MyHeals")
        DUI:RegisterModule("MyHeals", module({ plugin = "MyHeals", options = false, defaults = { enabled = true } }))
    end)
    local me = DUI.API.For("MyHeals")
    me.AddOptionsGroup("UnitFrames.raid", { label = "Pins", items = {
        { type = "toggle", key = "enabled", label = "Pins", desc = "Pins.", default = true } } })
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 40)
    me.RegisterMover(f, "pin", "Pin", { "CENTER", UIParent, "CENTER", 0, 0 }, { page = "UnitFrames.raid", setting = "enabled" })
    local _, page = cardIn(section(DUI, "plugin:MyHeals"), "Pins")
    T.eq((DUI.Movers.OptionsOf("plugin.MyHeals.pin")), page.id)
end)
