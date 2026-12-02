-- The guild window's options, as data.

local _, DUI = ...
DUI.Guild = DUI.Guild or {}
local ns = DUI.Guild

local lookRows = DUI.Options.LookRows("frameStyle", nil)

ns.OPTIONS = { pages = {
    { id = "window", label = "Guild",
      desc = "Your guild's roster, chat, news and information in one window, in Daylight UI style.",
      groups = {
        { label = "Window", items = {
            { type = "toggle", key = "enabled", label = "Daylight UI style guild window",
              desc = "Pressing the guild key shows Daylight UI's window: a roster you can sort, search and filter, a member's card beside it, guild chat, news and information. Turn it off to use the game's own window, in Daylight UI's look. Each window also has a button to switch to the other." },
            { type = "slider", key = "scale", label = "Guild window scale", min = 0.7, max = 1.3, step = 0.05, unit = "x",
              desc = "How big the window is." },
        } },
        { label = "Borders and background", items = lookRows },
    } },
} }
