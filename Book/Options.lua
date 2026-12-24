-- The spellbook and talents window's options, as data.

local _, DUI = ...
DUI.Book = DUI.Book or {}   -- the book window's own namespace
local ns = DUI.Book

local lookRows = DUI.Options.LookRows("frameStyle", nil)

ns.OPTIONS = { pages = {
    { id = "window", label = "Spellbook & talents",
      desc = "Your spellbook and talents in one window, in Daylight UI style.",
      groups = {
        { label = "Window", items = {
            { type = "toggle", key = "enabled", label = "Daylight UI style spellbook window",
              desc = "The spellbook and talent keys open Daylight UI's window. Turn it off to use the game's own window, in Daylight UI's look, for addons that build on it. Each window also has a button to switch to the other." },
            { type = "toggle", key = "fightBook", label = "Keep the spellbook in a fight", disabled = function(get) return get("enabled") == false end,
              desc = "In a fight the window stays: scroll it, switch tabs and click a spell to cast it. The search and section buttons wait until the fight ends. Turn it off to get the game's own book in a fight, where you can drag spells to your bars." },
            { type = "slider", key = "scale", label = "Spellbook scale", min = 0.7, max = 1.3, step = 0.05, unit = "x",
              desc = "How big the window is." },
        } },
        { label = "Borders and background", items = lookRows },
        { label = "Spellbook", items = {
            { type = "toggle", key = "hideLowRanks", invert = true, label = "Show lower spell ranks",
              hidden = function() return DaylightUI.IS_RETAIL end,
              desc = "The lower ranks of each spell sit under the highest, so you can cast an older rank for less mana. When off, the spellbook lists only the highest rank. The spellbook page has the same switch (Hide ranks)." },
            { type = "toggle", key = "hidePassives", invert = true, label = "Show passive spells", since = "2.4.3",
              desc = "Passive spells, like racial traits and armor skills, are listed with the rest. When off, the spellbook lists only spells you cast; a search still finds the others. The spellbook page has the same switch (Hide passives)." },
            { type = "toggle", key = "masterSpot", label = "Weapon master locations", since = "1.7.2",
              hidden = function() return DaylightUI.IS_RETAIL end,
              desc = "On the Training page, a weapon skill's tooltip names each weapon master's city and district, not just their name." },
        } },
    } },
} }
