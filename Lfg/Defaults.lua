-- Default settings for the group finder window.

local _, DUI = ...
DUI.Lfg = DUI.Lfg or {}
local ns = DUI.Lfg

ns.DEFAULTS = {
    -- Daylight UI's window instead of the game's; switched from either window. Retail's
    -- is still being made, so there the game's opens.
    enabled = DaylightUI.ForGame(true, false),
    scale = 1,
    activitySort = "level",   -- List yourself: sort activities by suggested level ("level") or A to Z ("name")
    playstyle = 0,   -- List yourself: the playstyle picked last (Enum.LFGEntryGeneralPlaystyle), 0 = none yet
    showNotes = true,   -- Find a group: each group's note on its own line
    marks = true,       -- Find a group: a friend's or guild member's icon before the name
    soloSort = "newest",   -- Find a group: players listed alone, one of Order.SOLO_SORTS
    inviteMessage = "",    -- whispered after an Invite; "" = Say.INVITE_DEFAULT
    whisperLog = 200,      -- Whispers tab: how many whispers this session are kept, newest first (50-500)
    allLevels = "game",    -- the gear's "Show all levels": "game" follows the game's own switch, true/false once flipped here
    frameStyle = DaylightUI.Style.LookDefaults(), -- borders, shadows and background, or General's (Style.LookOf)
}
