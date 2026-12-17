-- Starter Plugin: a small, complete Daylight UI plugin to copy from.
--
-- It shows the pieces a plugin that changes Daylight UI's look is made of:
--   1. registering as a plugin, with settings of its own in Daylight UI's
--      options and profiles
--   2. drawing one piece its own way (the XP bar) with StandIn, so neither
--      Daylight UI's bar nor the game's shows under it
--   3. a frame style for the unit frames, painted with Paint
--   4. a theme: a card in the Themes row on Look › Appearance
--   5. its own setup guide, shown once per character
--
-- Copy the folder, rename it and every "StarterPlugin" inside (the folder,
-- the .toc and NAME below), then change what you like. API.md beside
-- Daylight UI's files has every call.

local DUI = DaylightUI
local API = DUI and DUI.API
-- Needs the 1.24 calls. An older Daylight UI says so on its Plugins page.
if not API or API.major ~= 1 then return end

local NAME = "StarterPlugin"

DUI:RegisterPlugin(NAME, {
    needs = { 1, 24 },
    color = { 0.95, 0.7, 0.45 },
    short = "Starter",
    blurb = "Its own XP bar, a slim frame style and a theme.",
})
local me = API.For(NAME)

-- 1. Settings of its own. They live in the player's profile beside Daylight
-- UI's, and get a page under Plugins in the options window.
local Bar = {}
DUI:RegisterModule(NAME, {
    plugin = NAME,
    label = "Starter",
    defaults = { ownXpBar = true, height = 8 },
    options = { pages = { { id = "main", label = "Starter", desc = "The Starter Plugin's own pieces.",
        groups = { { label = "Experience bar", items = {
            { type = "toggle", key = "ownXpBar", label = "Starter's experience bar",
              desc = "Draw the experience bar the Starter way, in place of Daylight UI's.", reload = true },
            { type = "slider", key = "height", label = "Bar height", min = 4, max = 20, step = 1,
              desc = "How tall the experience bar is." },
        } } } } } },
    OnEnable = function() Bar.Build() end,
    OnSettingChanged = function(_, path)
        if path == "height" then Bar.Layout() end
    end,
})

-- 2. The XP bar, drawn its own way. me.Get reads the saved choice while this
-- file loads, before login: the stand-in is taken now, so Daylight UI never
-- builds its own bar and the game's never shows.
if me.Get(NAME, "ownXpBar") ~= false then
    me.StandIn("xpbar")
end

function Bar.Build()
    if Bar.frame or me.Get(NAME, "ownXpBar") == false then return end
    local f = CreateFrame("Frame", "StarterPluginXP", UIParent)
    API.Skin(f, {})
    local bar = API.Bar(f)
    bar:SetPoint("TOPLEFT", 2, -2)
    bar:SetPoint("BOTTOMRIGHT", -2, 2)
    local text = API.Text(f, "tiny", "CENTER")
    text:SetPoint("CENTER", f, "TOP", 0, 6)
    Bar.frame, Bar.bar, Bar.text = f, bar, text
    me.RegisterMover(f, "xp", "Starter: experience", { "BOTTOM", UIParent, "BOTTOM", 0, 120 })
    me.RegisterFade({ key = "xp", frames = function() return { f } end })
    f:RegisterEvent("PLAYER_XP_UPDATE")
    f:RegisterEvent("PLAYER_LEVEL_UP")
    f:SetScript("OnEvent", Bar.Update)
    Bar.Layout()
    Bar.Update()
end

function Bar.Layout()
    if not Bar.frame then return end
    Bar.frame:SetSize(360, me.Get(NAME, "height") or 8)
end

-- Experience is never secret, so it can be read and shown as a number.
function Bar.Update()
    local now, most = UnitXP("player"), UnitXPMax("player")
    if type(now) ~= "number" or type(most) ~= "number" or most <= 0 then return end
    Bar.bar:SetMinMaxValues(0, most)
    Bar.bar:SetValue(now)
    Bar.text:SetFormattedText("%d%%", math.floor(now / most * 100))
    Bar.text:SetTextColor(API.Accent())
end

-- 3. A frame style: it joins Daylight and Ribbon in every Frame style menu.
-- Its look comes from Paint, on the frames that wear it.
me.AddFrameStyle("slim", {
    label = "Slim",
    desc = "Slim: a thin bar with the name above it and the power as a line under it.",
    row = true, line = true,
    sizes = { player = { height = 18, powerHeight = 4, tabHeight = 14 } },
})
me.Paint("unit", function(_, parts)
    if parts.style ~= NAME .. ":slim" then return end
    if parts.name then parts.name:SetTextColor(API.Accent()) end
end)

-- 4. A theme: one card the player clicks to take a set of look settings.
me.AddTheme("soft", {
    label = "Soft",
    desc = "Thin, rounded borders and a long, soft shadow.",
    settings = { borderPx = 1, cornerPx = 10, shadowPx = 10, heavyBorder = false },
})

-- 5. A setup guide of its own, shown once per character after Daylight
-- UI's. Raise version to show it again after a big update.
me.AddInstaller({
    version = 1,
    pages = {
        { title = "Welcome to Starter", desc = "Two quick choices.",
          text = "Starter draws its own experience bar and adds a Slim frame style and a Soft theme.",
          buttons = { { text = "Use the Soft theme", onClick = function()
              API.ApplyTheme(NAME .. ":soft")
              return "Soft theme on"
          end } } },
        { title = "Experience bar", groups = { { label = "Experience bar", rows = { { NAME, "ownXpBar" } } } } },
    },
})

-- /dui starter opens the guide again.
me.RegisterCommand("starter", function() me.ShowInstaller() end, "/dui starter - the Starter Plugin's setup guide")
