-- Default settings for the guild window.

local _, DUI = ...
DUI.Guild = DUI.Guild or {}
local ns = DUI.Guild

ns.DEFAULTS = {
    enabled = DaylightUI.ForGame(true, false),   -- Daylight UI's window instead of the game's; switched from either window
    scale = 1,
    frameStyle = DaylightUI.Style.LookDefaults(), -- borders, shadows and background, or General's (Style.LookOf)
}
