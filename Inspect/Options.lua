-- The inspect window's options, as data.

local _, DUI = ...
DUI.Inspect = DUI.Inspect or {}
local ns = DUI.Inspect

local lookRows = DUI.Options.LookRows("frameStyle", nil)

ns.OPTIONS = { pages = {
    { id = "window", label = "Inspect",
      desc = DUI.ForGame("Another player's gear and talents in one window, in Daylight UI style.",
          "Another player's gear, talents, PvP ratings and guild in one window, in Daylight UI style."),
      groups = {
        { label = "Window", items = {
            { type = "toggle", key = "enabled", label = "Daylight UI style inspect window",
              desc = "Inspecting a player opens Daylight UI's window, with their gear and talents. Turn it off to use the game's own window, in Daylight UI's look. Each window also has a button to switch to the other." },
            { type = "slider", key = "scale", label = "Inspect window scale", min = 0.7, max = 1.3, step = 0.05, unit = "x",
              desc = "How big the window is." },
            { type = "toggle", key = "missingEnchants", label = "Missing enchants",
              desc = "An amber No enchant line under their gear that could carry an enchant but has none." },
            { type = "toggle", key = "stats", label = "Their stats beside the window",
              desc = "A panel beside the inspect window adds up what their gear gives: hit, crit, attack and spell power, stats and armor, with their attributes turned into what their class gets from them. The button on the window's header shows or hides it too." },
            DUI.NameStyleOption("inspect", "in the window's title"),
        } },
        { label = "Borders and background", items = lookRows },
    } },
} }
