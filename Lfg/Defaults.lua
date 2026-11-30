-- Default settings for the group finder window.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg

ns.DEFAULTS = {
    enabled = true,   -- Daylight UI's window instead of the game's; switched from either window
    scale = 1,
    activitySort = "level",   -- List yourself: sort activities by suggested level ("level") or A to Z ("name")
    playstyle = 0,   -- List yourself: the playstyle picked last (Enum.LFGEntryGeneralPlaystyle), 0 = none yet
    frameStyle = DaylightUI.Style.LookDefaults(), -- borders, shadows and background, or General's (Style.LookOf)
}
