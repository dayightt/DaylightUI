-- Game calls and events Daylight UI uses that retail's API docs don't have, each
-- with the guard that keeps it from running there. tests/test_retail_api.lua
-- fails on a name that is neither in retail's docs nor here.
return {
    functions = {
        ["C_SwingTimer.EnableRangeCheck"] = "Swing.lua: ST.Supported() is false on retail",
        ["C_SwingTimer.IsTargetWithinSwingRange"] = "Swing.lua: ST.Supported() is false on retail",
    },
    events = {
        PLAYER_SWING = "Swing.lua: registered only when ST.Supported()",
        PLAYER_SWING_RANGE_UPDATE = "Swing.lua: registered only when ST.Supported()",
    },
}
