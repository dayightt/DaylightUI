local stub = require("stub")

-- Themes: a pack registers a whole look with the core (DUI.Themes), the player
-- picks its card in General > Appearance.

local function settle()
    stub.RunTimers()
    stub.RunTimers()
end

local function chatWith(word)
    local n = 0
    for _, m in ipairs(stub.chat) do if string.find(m, word, 1, true) then n = n + 1 end end
    return n
end

local function dusk(version)
    return { label = "Dusk", desc = "Indigo frames and a soft sunset sweep.", version = version or 1,
        settings = { borderPx = 3, cornerPx = 9, font = "barlow", accentColor = { 1, 0.48, 0.66 },
                     soundKinds = { windows = "none" } },
        palette = { ["ink.label"] = { 0.78, 0.66, 0.85 } } }
end

T.test("themes: a pack registers a theme before login and it is listed, Daylight first", function()
    local DUI = stub.Load({ login = false })
    T.truthy(DUI.Themes.Register("Dusk", dusk()))
    stub.FireEvent("PLAYER_LOGIN")
    settle()
    local list = DUI.Themes.List()
    T.eq(list[1].key, "daylight")
    T.eq(list[2].key, "Dusk")
    T.eq(list[2].label, "Dusk")
    T.isnil(list[2].owner, "one of Daylight UI's own has no maker")
    T.isnil(DUI.Themes.Current(), "registering picks nothing")
    T.eq(DUI:Get("general", "borderPx"), DUI.DB.GENERAL_DEFAULTS.borderPx)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("themes: an unknown key, a position, a behavior key or a wrong kind of value is left out with one chat line each, the rest applies", function()
    local DUI = stub.Load()
    local spec = dusk()
    spec.settings.noSuchKey = 4
    spec.settings.scale = 1.2          -- how big the UI is: the player's, never a theme's
    spec.settings.motion = false       -- a switch for how the UI behaves
    spec.settings.cornerPx = "round"   -- the wrong kind
    T.truthy(DUI.Themes.Register("Dusk", spec))
    T.eq(chatWith("noSuchKey"), 1)
    T.eq(chatWith("scale"), 1)
    T.eq(chatWith("motion"), 1)
    T.eq(chatWith("cornerPx"), 1)
    DUI.Themes.Use("Dusk")
    settle()
    T.eq(DUI:Get("general", "borderPx"), 3, "the rest applies")
    T.eq(DUI:Get("general", "cornerPx"), DUI.DB.GENERAL_DEFAULTS.cornerPx)
    T.eq(DUI:Get("general", "scale"), DUI.DB.GENERAL_DEFAULTS.scale)
    T.eq(DUI:Get("general", "motion"), DUI.DB.GENERAL_DEFAULTS.motion)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("themes: a theme needs a key and a label", function()
    local DUI = stub.Load()
    T.falsy(DUI.Themes.Register("Dusk", { settings = {} }))
    T.falsy(DUI.Themes.Register("", dusk()))
    T.eq(#DUI.Themes.List(), 1)
end)

T.test("themes: registering the same key again replaces it and says the list changed", function()
    local DUI = stub.Load()
    local heard = 0
    DUI.On("ThemesChanged", function() heard = heard + 1 end)
    DUI.Themes.Register("Dusk", dusk())
    local again = dusk(2)
    again.label = "Dusk II"
    DUI.Themes.Register("Dusk", again)
    T.eq(heard, 2)
    T.eq(#DUI.Themes.List(), 2)
    T.eq(DUI.Themes.Get("Dusk").label, "Dusk II")
end)

T.test("themes: using one says so to listeners, and an unknown one is refused", function()
    local DUI = stub.Load()
    DUI.Themes.Register("Dusk", dusk())
    local heard
    DUI.On("ThemeApplied", function(key) heard = key end)
    T.falsy(DUI.Themes.Use("Nope"))
    T.isnil(heard)
    T.truthy(DUI.Themes.Use("Dusk"))
    T.eq(heard, "Dusk")
    T.eq(DUI.Themes.Current(), "Dusk")
    T.truthy(DUI.Themes.Use(nil))
    T.eq(heard, "daylight")
    T.isnil(DUI.Themes.Current())
end)

local function findPicker(root)
    if type(root.cards) == "table" and root.cards.daylight and root:IsVisible() then return root end
    for _, child in ipairs({ root:GetChildren() }) do
        local p = findPicker(child)
        if p then return p end
    end
end

local function openAppearance(DUI)
    DUI.OptionsPanel.Show("appearance")
    settle()
    return findPicker(_G.DaylightUIOptions)
end

T.test("themes row: shows with one of Daylight UI's own themes and no plugin, marked built in", function()
    local DUI = stub.Load()
    DUI.Themes.Register("Dusk", dusk())
    local picker = openAppearance(DUI)
    T.truthy(picker, "the Themes row shows")
    T.truthy(picker.cards.Dusk)
    T.truthy(picker.cards.daylight.selected, "no theme: Daylight's card is the picked one")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("themes row: a click asks with a reload; yes puts the theme on and its card stays lit after the player edits", function()
    local DUI = stub.Load()
    DUI.Themes.Register("Dusk", dusk())
    local picker = openAppearance(DUI)
    picker.cards.Dusk:Click()
    T.isnil(DUI.Themes.Current(), "nothing before the answer")
    local asked = DUI.Widgets.Asking()
    T.truthy(asked and asked.reload, "yes is a reload")
    T.truthy(string.find(asked.text, "Dusk", 1, true))
    stub.ClickReload()
    settle()
    T.eq(DUI.Themes.Current(), "Dusk")
    T.eq(DUI:Get("general", "borderPx"), 3)
    DUI:Set("general", "cornerPx", 3)
    settle()
    picker = findPicker(_G.DaylightUIOptions)
    picker.Refresh()
    T.truthy(picker.cards.Dusk.selected, "still on Dusk with one thing changed")
    T.falsy(picker.cards.daylight.selected)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("themes: a plugin's theme lists under the plugin's name", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").AddTheme("neon", { label = "Neon", settings = { borderPx = 2 } })
    local t = DUI.Themes.Get("Neon:neon")
    T.truthy(t)
    T.eq(t.owner, "Neon")
    T.eq(DUI.API.Themes()[2].key, "Neon:neon")
end)

T.test("themes art: a theme's own image replaces Daylight UI's by file name, only on that theme", function()
    local DUI = stub.Load()
    local close = DUI.MEDIA .. "ui-close.png"
    local mine = "Interface\\AddOns\\DuskPack\\Media\\close.png"
    DUI.Themes.Register("Dusk", { label = "Dusk", settings = { borderPx = 3 }, art = { ["ui-close.png"] = mine, [5] = "x" } })
    T.eq(DUI.Art(close), close, "not on the theme: Daylight UI's")
    DUI.Themes.Use("Dusk")
    T.eq(DUI.Art(close), mine)
    T.eq(DUI.Art(DUI.MEDIA .. "ui-check.png"), DUI.MEDIA .. "ui-check.png", "a file the theme doesn't bring")
    T.eq(DUI.Art(136243), 136243, "a game icon goes straight back")
    T.isnil(DUI.Art(nil))
    local secret = stub.Secret and stub.Secret("icon") or nil
    if secret then T.truthy(issecretvalue(DUI.Art(secret)), "a secret icon is handed back untouched") end
    DUI.Themes.Use(nil)
    T.eq(DUI.Art(close), close)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("themes art: on a theme, the options window's close button draws the theme's image", function()
    local DUI = stub.Load()
    local mine = "Interface\\AddOns\\DuskPack\\Media\\close.png"
    DUI.Themes.Register("Dusk", { label = "Dusk", settings = { borderPx = 3 }, art = { ["ui-close.png"] = mine } })
    DUI.Themes.Use("Dusk")
    DUI.OptionsPanel.Show("appearance")
    settle()
    local found = false
    local function walk(f)
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetTexture and r:GetTexture() == mine then found = true end
        end
        for _, c in ipairs({ f:GetChildren() }) do walk(c) end
    end
    walk(_G.DaylightUIOptions)
    T.truthy(found, "the close X is the theme's file")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)
