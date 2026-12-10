local stub = require("stub")

-- DaylightUI.API 1.21: themes. A plugin bundles look settings; the player
-- applies one from General > Appearance's Themes cards.

local function settle()
    stub.RunTimers()
    stub.RunTimers()
end

local function chatWith(word)
    local n = 0
    for _, m in ipairs(stub.chat) do if string.find(m, word, 1, true) then n = n + 1 end end
    return n
end

local NEON = { label = "Neon", desc = "Glowing borders and a synth accent.", settings = {
    accent = "customGradient", font = "barlow", barTexture = "glass", borderPx = 2, cornerPx = 10,
    heavyBorder = false, shellStyle = "Neon:glow", windowMotion = "Neon:swoop", soundKinds = { windows = "none" },
} }

T.test("api theme: applying sets every look setting it holds, with one repaint", function()
    local DUI = stub.Load()
    settle()
    T.truthy(DUI.API.For("Neon").AddTheme("neon", NEON))
    local repaints = 0
    DUI.On("RepaintCore", function() repaints = repaints + 1 end)
    T.truthy(DUI.API.ApplyTheme("Neon:neon"))
    settle()
    T.eq(DUI:Get("general", "accent"), "customGradient")
    T.eq(DUI:Get("general", "font"), "barlow")
    T.eq(DUI:Get("general", "barTexture"), "glass")
    T.eq(DUI:Get("general", "borderPx"), 2)
    T.eq(DUI:Get("general", "heavyBorder"), false)
    T.eq(DUI:Get("general", "shellStyle"), "Neon:glow", "a style whose plugin isn't loaded is still set")
    T.eq(DUI:Get("general", "soundKinds.windows"), "none")
    T.eq(DUI:Get("general", "soundKinds.clicks"), "soft", "sound kinds it doesn't name are left")
    T.eq(repaints, 1, "one repaint, not one per setting")
    T.truthy(DUI.APIReport.ThemeInUse("Neon:neon"))
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api theme: everything stays editable after, and Daylight's card puts the look back but keeps the player's own changes", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").AddTheme("neon", NEON)
    DUI:Set("general", "fontScale", 1.2)
    DUI.API.ApplyTheme("Neon:neon")
    DUI:Set("general", "borderPx", 5)
    settle()
    T.eq(DUI:Get("general", "borderPx"), 5, "the player's own change holds")
    T.eq(DUI:Get("general", "font"), "barlow", "the rest of the theme stays")
    T.truthy(DUI.APIReport.ThemeInUse("Neon:neon"), "still on the theme after an edit")
    DUI.API.ApplyTheme("daylight")
    settle()
    T.eq(DUI:Get("general", "font"), DUI.DB.GENERAL_DEFAULTS.font)
    T.eq(DUI:Get("general", "borderPx"), 5, "what the player set themselves is theirs")
    T.eq(DUI:Get("general", "soundKinds.windows"), "soft")
    T.eq(DUI:Get("general", "fontScale"), 1.2, "nothing outside the look is touched")
    T.truthy(DUI.APIReport.ThemeInUse("daylight"))
end)

T.test("api theme: a key outside the look, a wrong kind of value or an unknown font is left out with a chat line", function()
    local DUI = stub.Load()
    T.truthy(DUI.API.For("Neon").AddTheme("odd", { label = "Odd", settings = {
        accent = "gradient", motion = false, scale = 2, borderPx = "thick", font = "nope",
    } }))
    T.eq(chatWith("not motion"), 1, "a setting that isn't a look one")
    T.eq(chatWith("not scale"), 1)
    T.eq(chatWith("borderPx was left out"), 1, "a value of the wrong kind")
    T.eq(chatWith("font was left out"), 1, "a font Daylight UI doesn't know")
    DUI.API.ApplyTheme("Neon:odd")
    T.eq(DUI:Get("general", "accent"), "gradient", "the rest applies")
    T.eq(DUI:Get("general", "motion"), true)
    T.eq(DUI.API.For("Neon").AddTheme("bad", { label = "Bad" }), false)
    T.eq(DUI.API.ApplyTheme("Nope:x"), false)
end)

T.test("api theme: applied in a fight, the look lands once the fight ends", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").AddTheme("neon", NEON)
    local repaints = 0
    DUI.On("RepaintCore", function() repaints = repaints + 1 end)
    stub.EnterCombat()
    DUI.API.ApplyTheme("Neon:neon")
    settle()
    T.eq(repaints, 0, "not in the fight")
    stub.LeaveCombat()
    settle()
    T.eq(repaints, 1, "once after")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- The Themes row in General > Appearance
-- ---------------------------------------------------------------------

-- The card picker on the open options window, or nil.
local function findPicker(root)
    if type(root) ~= "table" or not root.GetChildren then return nil end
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

T.test("api theme row: Daylight's card first, then each theme, each drawn in its own border sizes", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").AddTheme("neon", NEON)
    DUI.API.For("Brutal").AddTheme("brutal", { label = "Brutal", settings = { borderPx = 4, cornerPx = 0 } })
    local picker = openAppearance(DUI)
    T.truthy(picker, "the Themes row shows")
    T.truthy(picker.cards["Neon:neon"] and picker.cards["Brutal:brutal"], "a card per theme")
    local d, n = picker.cards.daylight, picker.cards["Neon:neon"]
    local dx = select(4, d:GetPoint(1))
    local nx = select(4, n:GetPoint(1))
    T.truthy(dx < nx, "Daylight's card comes first")
    T.eq(n.label:GetText(), "Neon")
    T.truthy(n.maker and string.find(n.maker:GetText(), "Neon", 1, true), "it says who made it")
    T.eq(math.floor(d:GetHeight() + 0.5), 100, "cards are 100 tall, three to a row")
    -- Each sample's shell wears the theme's own sizes.
    local function sampleShell(card, px)
        local found
        local function walk(f)
            local s = DUI.Style.GetShell(f)
            if s and s.opts.borderPx == px and s.opts.shellStyle then found = s end
            for _, c in ipairs({ f:GetChildren() }) do walk(c) end
        end
        walk(card)
        return found
    end
    T.truthy(sampleShell(picker.cards["Brutal:brutal"], 4), "Brutal's sample has its 4 px border")
    T.truthy(sampleShell(n, 2), "Neon's its 2 px one")
    T.truthy(d.selected, "Daylight's card is lit on an untouched profile")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api theme row: a click asks first; yes applies it and lights its card", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").AddTheme("neon", NEON)
    local picker = openAppearance(DUI)
    picker.cards["Neon:neon"]:Click()
    T.eq(DUI:Get("general", "font"), DUI.DB.GENERAL_DEFAULTS.font, "nothing is set before the answer")
    local ask = _G.DaylightUIAsk
    T.truthy(ask and ask:IsShown(), "the question box asks")
    T.truthy(string.find(ask.text:GetText(), "Neon", 1, true))
    ask.foot.buttons[2]:Click()
    T.eq(DUI:Get("general", "font"), DUI.DB.GENERAL_DEFAULTS.font, "no leaves everything")
    picker.cards["Neon:neon"]:Click()
    _G.DaylightUIAsk.foot.buttons[1]:Click()
    settle()
    T.eq(DUI:Get("general", "font"), "barlow", "yes applies it")
    picker = findPicker(_G.DaylightUIOptions)
    picker.Refresh()
    T.truthy(picker.cards["Neon:neon"].selected, "its card is lit")
    T.falsy(picker.cards.daylight.selected)
    DUI:Set("general", "cornerPx", 3)
    picker.Refresh()
    T.truthy(picker.cards["Neon:neon"].selected, "an edit leaves the profile on the theme")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api theme row: no themes, no row and nothing set", function()
    local DUI = stub.Load()
    T.isnil(openAppearance(DUI), "no Themes row")
    T.eq(#DUI.API.Themes(), 1, "only Daylight")
end)

-- The small window on a theme's card, drawn by the card itself.
local function cardWindow(DUI, key)
    local card = { inner = CreateFrame("Frame", nil, UIParent) }
    local a = DUI.InstallerCards.Draw.theme(card, key, 240, 60)
    for _, child in ipairs({ a:GetChildren() }) do
        local s = DUI.Style.GetShell(child)
        if s and s.opts.window then return s end
    end
end

local function rgbOf(tex) local v = tex.__vertex; return { v[1], v[2], v[3] } end
local function isRgb(tex, c, why)
    local v = rgbOf(tex)
    T.truthy(math.abs(v[1] - c[1]) < 0.01 and math.abs(v[2] - c[2]) < 0.01 and math.abs(v[3] - c[3]) < 0.01,
        string.format("%s: got %.2f %.2f %.2f", why, v[1], v[2], v[3]))
end

T.test("api theme: a card's window wears the theme's border, not the player's", function()
    local DUI = stub.Load()
    settle()
    DUI.API.For("Neon").AddTheme("red", { label = "Red", settings = {
        borderColor = "custom", borderCustom = { 0.9, 0.1, 0.1 }, gradientBorder = false, heavyBorder = false } })
    DUI.API.For("Neon").AddTheme("green", { label = "Green", settings = {
        accent = "custom", accentColor = { 0.1, 0.8, 0.2 }, borderColor = "accent", gradientBorder = false, heavyBorder = false } })
    -- The player's own look: a gradient accent border.
    DUI:Set("general", "gradientBorder", true)
    DUI:Set("general", "borderColor", "accent")
    DUI:Set("general", "heavyBorder", false)
    settle()
    local red = cardWindow(DUI, "Neon:red")
    T.truthy(red, "the card draws a window")
    isRgb(red.border.LEFT, { 0.9, 0.1, 0.1 }, "its own custom border color")
    isRgb(red.border.RIGHT, { 0.9, 0.1, 0.1 }, "no sweep from the player's gradient border")
    local green = cardWindow(DUI, "Neon:green")
    isRgb(green.border.LEFT, { 0.1, 0.8, 0.2 }, "an accent border in the theme's accent")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api theme: the player's plain look leaves a gradient theme's card its sweep", function()
    local DUI = stub.Load()
    settle()
    DUI.API.For("Neon").AddTheme("sweep", { label = "Sweep", settings = {
        accent = "customGradient", accentGradient = { count = 2, c1 = { 1, 0, 0 }, c2 = { 0, 0, 1 } },
        gradientBorder = true, heavyBorder = false } })
    DUI:Set("general", "gradientBorder", false)
    settle()
    local s = cardWindow(DUI, "Neon:sweep")
    local l, r = rgbOf(s.border.LEFT), rgbOf(s.border.RIGHT)
    T.falsy(l[1] == r[1] and l[2] == r[2] and l[3] == r[3], "the two sides take the sweep's two ends")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)
