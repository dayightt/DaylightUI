local stub = require("stub")

-- DaylightUI.API 1.3: plugins add settings to Daylight UI's modules (me.AddDefaults),
-- saved with Daylight UI's and kept while the plugin is off.

T.test("api defaults: added before the module turns on, read like any setting", function()
    stub.Load({ module = true, login = false })
    local DUI = DaylightUI
    T.eq(DUI.API.For("Neon").AddDefaults("UnitFrames", { neonGlow = 0.5, neon = { color = { 1, 0, 1 } } }), true)
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    T.eq(DUI:Get("UnitFrames", "neonGlow"), 0.5)
    T.eq(DUI:Get("UnitFrames", "neon.color")[2], 0)
    T.eq(DUI.DB.PluginKeys().UnitFrames.neonGlow, "Neon", "its owner kept")
end)

T.test("api defaults: added after the module is on, merged at once", function()
    stub.Load({ module = true })
    local DUI = DaylightUI
    T.eq(DUI.API.For("Neon").AddDefaults("UnitFrames", { neonGlow = 0.25 }), true)
    T.eq(DUI:Get("UnitFrames", "neonGlow"), 0.25)
end)

T.test("api defaults: a key Daylight UI already has is refused, nothing changed", function()
    stub.Load({ module = true })
    local DUI = DaylightUI
    local before = DUI:Get("UnitFrames", "player.width")
    T.eq(DUI.API.For("Neon").AddDefaults("UnitFrames", { player = { width = 999 } }), false)
    T.eq(DUI:Get("UnitFrames", "player.width"), before)
    local n = 0
    for _, m in ipairs(stub.chat) do if string.find(m, "Neon", 1, true) then n = n + 1 end end
    T.eq(n, 1, "one line")
end)

T.test("api defaults: a plugin's saved setting outlives the plugin being off", function()
    stub.Load({ module = true })
    local DUI = DaylightUI
    DUI.API.For("Neon").AddDefaults("UnitFrames", { neonGlow = 0.5 })
    DUI:Set("UnitFrames", "neonGlow", 0.9)
    DUI.DB.Active().unsaved = nil   -- a profile the setup guide finished (the stand-in is never saved)
    DUI.DB.OnLogout()
    local saved = DaylightUIDB
    -- Next session without the plugin.
    stub.Load({ module = true, before = function() _G.DaylightUIDB = saved end })
    local p = DaylightUI.DB.Active()
    T.eq(p.modules.UnitFrames.neonGlow, 0.9, "still saved")
    DaylightUI.DB.OnLogout()
    T.eq(DaylightUIDB.profileData[DaylightUI.DB.ActiveName()].modules.UnitFrames.neonGlow, 0.9, "and kept at logout")
end)

T.test("api defaults: bad asks are refused", function()
    stub.Load({ module = true })
    local me = DaylightUI.API.For("Neon")
    T.eq(me.AddDefaults(nil, {}), false)
    T.eq(me.AddDefaults("UnitFrames", nil), false)
end)

-- DaylightUI.API 1.26: Daylight UI's settings shown and saved from a plugin's
-- own window, the way the options window shows and saves them.

local function find(rows, path)
    for _, r in ipairs(rows) do if r.path == path then return r end end
end

local function rowOf(DUI, pageId, key)
    local page = DUI.Options.GetPage(pageId)
    for _, g in ipairs(page.groups) do
        for _, item in ipairs(g.items) do
            if item.key == key then return page, item end
        end
    end
end

T.test("settings: rows as data, in window order", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local API = DUI.API
    local rows = API.SettingRows("general")
    T.truthy(#rows > 20, "every General row")
    for i, r in ipairs(rows) do
        T.eq(r.order, i)
        T.eq(r.scope, "general")
        T.truthy(type(r.path) == "string" and type(r.label) == "string" and type(r.page) == "string", r.path)
    end
    local scale = find(rows, "scale")
    T.eq(scale.type, "slider")
    T.eq(scale.min, 0.5); T.eq(scale.max, 2); T.eq(scale.step, 0.05); T.eq(scale.unit, "x")
    T.eq(scale.label, "Daylight UI scale")
    T.truthy(scale.desc:find("bigger or smaller", 1, true), "its description")
    T.eq(scale.page, "appearance")
    T.eq(scale.value, DUI:Get("general", "scale"))
    T.eq(scale.default, DUI.DB.GENERAL_DEFAULTS.scale)
    T.eq(scale.isDefault, true)
    local accent = find(rows, "accent")
    T.eq(accent.type, "dropdown")
    T.eq(#accent.choices, #DUI.Style.ACCENT_ORDER, "the menu's choices")
    T.eq(accent.choices[1].key, DUI.Style.ACCENT_ORDER[1], "in the menu's order")
    T.eq(accent.choices[1].text, DUI.Style.ACCENTS[DUI.Style.ACCENT_ORDER[1]])
    T.truthy(#find(rows, "font").choices > 5, "a menu that fetches its choices")
    T.truthy(scale.order < accent.order, "Appearance's rows in its order")
    local color = find(rows, "accentColor")
    T.eq(color.type, "color")
    T.eq(color.disabled, DUI:Get("general", "accent") ~= "custom", "grayed out as in the window")
    T.eq(find(rows, "gameText").reload, true)
    T.eq(find(rows, "gradients.off").invert, true)
    accent.choices[1].key = "changed"
    color.default[1] = 9
    T.eq(find(API.SettingRows("general"), "accent").choices[1].key, DUI.Style.ACCENT_ORDER[1], "a copy")
    T.truthy(DUI.DB.GENERAL_DEFAULTS.accentColor[1] ~= 9, "the default a copy too")
    local one = API.SettingInfo("general", "scale")
    T.eq(one.order, scale.order)
    T.eq(one.label, scale.label)
    T.isnil(API.SettingInfo("general", "nothing.here"))
    T.truthy(#API.SettingRows("UnitFrames") > 20, "a module's rows")
    T.eq(#API.SettingRows("Nope"), 0)
end)

T.test("settings: a plugin saves a row as the player would", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local me = DUI.API.For("Pinline")
    T.eq(me.SetSetting("general", "scale", 1.23), true)
    T.eq(DUI:Get("general", "scale"), 1.25, "on the slider's step")
    T.eq(DUI.API.IsDefault("general", "scale"), false)
    T.eq(me.SetSetting("UnitFrames", "raid.width", 120), true)
    T.eq(DUI:Get("UnitFrames", "raid.width"), 120)
    DUI:Set("general", "accent", "custom")
    local c = { 0.2, 0.4, 0.6 }
    T.eq(me.SetSetting("general", "accentColor", c), true)
    c[1] = 1
    T.eq(DUI:Get("general", "accentColor")[1], 0.2, "a copy is saved")
    T.eq(me.SetSetting("general", "gradients.off", false), true)
    T.eq(DUI:Get("general", "gradients.off"), true, "Gradients shown as off saves gradients.off as true")
    T.eq(DUI.API.SettingInfo("general", "gradients.off").value, false)
    local sv = DaylightUIDB
    DUI = stub.Load({ module = true, before = function() DaylightUIDB = sv end })
    stub.RunTimers()
    T.eq(DUI:Get("general", "scale"), 1.25, "kept in the profile")
    T.eq(DUI:Get("UnitFrames", "raid.width"), 120)
end)

T.test("settings: refused where the options window refuses", function()
    local DUI = stub.Load({ module = true, infopanel = true })
    stub.RunTimers()
    local me = DUI.API.For("Pinline")
    local fired = 0
    DUI.API.On("SettingChanged", function() fired = fired + 1 end, "Test")
    local scale = DUI:Get("general", "scale")
    local function no(why, ...)
        local ok, reason = me.SetSetting(...)
        T.eq(ok, false, why)
        T.eq(reason, why)
    end
    no("value", "general", "scale", "big")
    no("value", "general", "scale", 5)
    no("value", "general", "scale", 0 / 0)
    no("value", "general", "accent", "purple")
    no("value", "general", "gameText", 1)
    no("disabled", "general", "accentColor", { 1, 0, 0 })
    no("locked", "InfoPanel", "threat.mode", "dps")
    no("no row", "general", "nothing.here", 1)
    no("no row", "Nope", "x", 1)
    no("no row", "Bags", "enabled", true)
    no("no row", "UnitFrames", "raid20.width", 100)
    T.eq(fired, 0, "nothing heard")
    T.eq(DUI:Get("general", "scale"), scale, "nothing saved")
    DUI:Set("general", "accent", "customGradient")
    fired = 0
    no("hidden", "general", "accentColor", { 1, 0, 0 })
    DUI:Set("general", "accent", "custom")
    fired = 0
    no("value", "general", "accentColor", { 1, "x", 0 })
    no("value", "general", "accentColor", { 1, 0 })
    T.eq(fired, 0)
end)

T.test("settings: a reload row asks for the reload", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local asked = 0
    DUI.EditMode.AskReload = function() asked = asked + 1 end
    T.eq(DUI.API.For("Pinline").SetSetting("general", "gameText", not DUI:Get("general", "gameText")), true)
    T.eq(asked, 1)
end)

T.test("settings: default, is default, reset", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local API, me = DUI.API, DUI.API.For("Pinline")
    T.eq(API.GetDefault("general", "scale"), DUI.DB.GENERAL_DEFAULTS.scale)
    T.eq(API.IsDefault("general", "scale"), true)
    me.SetSetting("general", "scale", 1.5)
    T.eq(API.IsDefault("general", "scale"), false)
    local got
    API.On("SettingChanged", function(_, path, _, source) if path == "scale" then got = source end end, "Test")
    T.eq(me.ResetSetting("general", "scale"), true)
    T.eq(DUI:Get("general", "scale"), DUI.DB.GENERAL_DEFAULTS.scale)
    T.eq(got, "plugin:Pinline")
    T.eq(API.IsDefault("general", "scale"), true)
    local d = API.GetDefault("general", "accentColor")
    d[1] = 9
    T.truthy(API.GetDefault("general", "accentColor")[1] ~= 9, "a copy")
    T.eq(API.GetDefault("general", "gradients.off"), not DUI.DB.GENERAL_DEFAULTS.gradients.off, "in the switch's shown sense")
    T.isnil(API.GetDefault("general", "nothing.here"))
    T.isnil(API.IsDefault("general", "nothing.here"))
    T.eq(select(2, me.ResetSetting("general", "nothing.here")), "no row")
end)

T.test("settings: SettingChanged says who changed it", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local API, O = DUI.API, DUI.Options
    local seen
    API.On("SettingChanged", function(_, _, _, source) seen = source or "none" end, "Test")
    local function last() local s = seen; seen = nil; return s end
    local page, item = rowOf(DUI, "appearance", "scale")
    O.Set(page, item, 1.5)
    T.eq(last(), "player", "a row of the options window")
    O.ResetItem(page, item)
    T.eq(last(), "player", "its reset arrow")
    local me = API.For("Pinline")
    local motion = DUI:Get("general", "motion")
    local h = me.Override("general", "motion", not motion)
    T.eq(last(), "hold")
    API.Off(h)
    T.eq(last(), "hold", "given back")
    me.Override("general", "motion", not motion)
    last()
    local row = O.FindRow("general", "motion")
    O.Set(row.page, row.item, motion)
    T.eq(last(), "player", "the player taking it back")
    T.isnil(DUI.APIReport.HeldBy("general", "motion"), "and the hold is gone")
    me.SetSetting("general", "scale", 1.1)
    T.eq(last(), "plugin:Pinline")
    DUI.WithSource("plugin:Pinline", O.Set, page, item, 1.3)
    T.eq(last(), "plugin:Pinline", "a plugin writing through a row stays the plugin")
    DUI:Set("general", "scale", 1.2)
    T.eq(last(), "none", "Daylight UI itself")
    local errors = #stub.errors
    DUI.WithSource("plugin:Pinline", function() error("boom") end)
    T.eq(#stub.errors, errors + 1, "the error reported")
    stub.errors[#stub.errors] = nil
    DUI:Set("general", "scale", 1.0)
    T.eq(last(), "none", "an error leaves no source behind")
end)

T.test("settings: plugin rows and window cards resolve by their real setting", function()
    local DUI = stub.Load({ module = true, login = false })
    local me = DUI.API.For("Neon")
    me.AddDefaults("UnitFrames", { neonGlow = 0.5 })
    me.AddOptionsGroup("UnitFrames.player", { label = "Neon", scope = "UnitFrames", items = {
        { type = "slider", key = "neonGlow", label = "Neon glow", min = 0, max = 1, step = 0.1 } } })
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    local info = DUI.API.SettingInfo("UnitFrames", "neonGlow")
    T.truthy(info, "a plugin's row for one of Daylight UI's modules")
    T.eq(info.page, "Neon.added", "on the plugin's own page")
    T.eq(info.value, 0.5)
    T.eq(DUI.API.For("Pinline").SetSetting("UnitFrames", "neonGlow", 0.8), true)
    T.eq(DUI:Get("UnitFrames", "neonGlow"), 0.8)
    local book = DUI.API.SettingInfo("Book", "scale")
    T.truthy(book, "a More windows card's row")
    T.eq(book.label, "Spellbook scale")
    T.eq(DUI.API.For("Pinline").SetSetting("Book", "scale", 1.1), true)
    T.eq(DUI:Get("Book", "scale"), 1.1)
    DUI:Set("UnitFrames", "raid20.follow", false)
    local raid20 = DUI.API.SettingInfo("UnitFrames", "raid20.width")
    T.truthy(raid20, "Raid 20's own width once it has its own setup")
    T.eq(raid20.page, "UnitFrames.raid20")
end)

T.test("settings: a meter window's rows by its id, the page's pick untouched", function()
    local DUI = stub.Load({ module = true, infopanel = true })
    stub.RunTimers()
    local API, me = DUI.API, DUI.API.For("Pinline")
    local id = API.AddMeterWindow("healing")
    stub.RunTimers()
    local win
    for _, w in ipairs(API.MeterWindows()) do if w.id == id then win = w end end
    T.eq(win.path, "meters.windows." .. id, "MeterWindows gives each window's settings path")
    DUI.OptionsPanel.Show("InfoPanel.meter")
    local MO = stub.infopanel.MeterOptions
    T.eq(MO.picked, "main")
    local rows = API.SettingRows("InfoPanel", id)
    local height = find(rows, win.path .. ".rowHeight")
    T.truthy(height, "the window's own bar height")
    T.isnil(find(rows, "meter.rowHeight"), "not the panel meter's")
    T.eq(height.type, "slider")
    T.eq(API.SettingInfo("InfoPanel", win.path .. ".rowHeight").label, height.label)
    local mainBefore = DUI:Get("InfoPanel", "meter.rowHeight")
    local want = mainBefore == 24 and 25 or 24
    T.eq(me.SetSetting("InfoPanel", win.path .. ".rowHeight", want), true)
    T.eq(DUI:Get("InfoPanel", win.path .. ".rowHeight"), want)
    T.eq(DUI:Get("InfoPanel", "meter.rowHeight"), mainBefore, "the panel's meter untouched")
    T.eq(MO.picked, "main", "the page's own pick put back")
    T.eq(API.SettingInfo("InfoPanel", "threat.mode").locked, true, "a row the threat meter doesn't have")
    T.eq(#API.SettingRows("InfoPanel", "nope"), 0)
end)
