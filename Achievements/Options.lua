-- The achievements window's options, as data.

local _, DUI = ...
DUI.Achievements = DUI.Achievements or {}
local ns = DUI.Achievements

-- Rows of a part made for retail alone, left off the options on Forever.
local function retailOnly(items)
    if not DUI.IS_RETAIL then
        for _, item in ipairs(items) do item.hidden = function() return true end end
    end
    return items
end

ns.OPTIONS = { pages = {
    { id = "window", label = "Achievements",
      desc = "Your achievements, your guild's and your statistics in one window, in Daylight UI style, with what you're closest to finishing up front.",
      groups = {
        { label = "Window", items = retailOnly({
            { type = "toggle", key = "enabled", label = "Daylight UI style achievements window",
              desc = "The achievements button shows Daylight UI's window: what you're close to finishing, your progress and rewards in the lists, and comparing with other players. Turn it off to use the game's own window, in Daylight UI's look. Each window also has a button to switch to the other." },
            { type = "slider", key = "scale", label = "Achievements window scale", min = 0.7, max = 1.3, step = 0.05, unit = "x",
              desc = "How big the window is." },
        }) },
        { label = "Borders and background", items = retailOnly(DUI.Options.LookRows("frameStyle", nil)) },
    } },
} }
