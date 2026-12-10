local stub = require("stub")

-- The live layer: a profile remembers its theme. What the player changed is
-- theirs, everything else follows the theme, also when the pack changes later.

local function settle()
    stub.RunTimers()
    stub.RunTimers()
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

local function dusk(version)
    return { label = "Dusk", version = version or 1,
        settings = { borderPx = 3, cornerPx = 9, font = "barlow", accentColor = { 1, 0.48, 0.66 },
                     soundKinds = { windows = "none" } },
        modules = { Demo = { ["bar.height"] = 30, ["bar.color"] = { 0.2, 0.3, 0.4 } } },
        palette = { ["ink.label"] = { 0.78, 0.66, 0.85 } } }
end

local DEMO = { defaults = { enabled = true, bar = { height = 20, width = 200, color = { 1, 1, 1 }, x = 0 } } }

-- A session: the saved data from the one before (nil: a new player), the pack
-- registering as its add-on loads, then login.
local function session(sv, pack, opts)
    opts = opts or {}
    local DUI = stub.Load({ login = false, before = function() if sv then _G.DaylightUIDB = copy(sv) end end })
    if not opts.noDemo then DUI:RegisterModule("Demo", copy(DEMO)) end
    if pack then DUI.Themes.Register("Dusk", pack) end
    stub.FireEvent("PLAYER_LOGIN")
    settle()
    if not sv then DUI.Profiles.AddPreset("DPS/Tank") end   -- installed: saved from now on
    return DUI
end

local function logout()
    stub.FireEvent("PLAYER_LOGOUT")
    return copy(_G.DaylightUIDB)
end

local function active(sv, DUI) return sv.profileData[DUI.DB.ActiveName()] end

T.test("layer: a player's own border size survives picking a theme, every untouched look key takes the theme's", function()
    local DUI = session(nil, dusk())
    DUI:Set("general", "borderPx", 5)
    DUI.Themes.Use("Dusk")
    settle()
    T.eq(DUI:Get("general", "borderPx"), 5, "the player's own")
    T.eq(DUI:Get("general", "cornerPx"), 9)
    T.eq(DUI:Get("general", "font"), "barlow")
    T.eq(DUI:Get("general", "soundKinds.windows"), "none")
    T.eq(DUI:Get("general", "soundKinds.clicks"), DUI.DB.GENERAL_DEFAULTS.soundKinds.clicks)
    T.eq(DUI:Get("Demo", "bar.height"), 30)
    T.eq(DUI:Get("Demo", "bar.width"), 200)
    T.eq(DUI.DB.General().palette["ink.label"][1], 0.78)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("layer: a color swaps whole, never channel by channel", function()
    local DUI = session(nil, dusk())
    DUI:Set("Demo", "bar.color", { 1, 0, 1 })   -- the player changed only green
    DUI.Themes.Use("Dusk")
    settle()
    local c = DUI:Get("Demo", "bar.color")
    T.eq(c[1], 1); T.eq(c[2], 0); T.eq(c[3], 1)
    local a = DUI:Get("general", "accentColor")
    T.eq(a[1], 1); T.eq(a[2], 0.48); T.eq(a[3], 0.66)
end)

T.test("layer: theme, then Daylight: everything is as on a never-themed profile except what the player changed", function()
    local DUI = session(nil, dusk())
    DUI.Themes.Use("Dusk")
    settle()
    DUI:Set("general", "cornerPx", 4)
    DUI.Themes.Use(nil)
    settle()
    local D = DUI.DB.GENERAL_DEFAULTS
    T.eq(DUI:Get("general", "cornerPx"), 4, "the player's own stays")
    T.eq(DUI:Get("general", "borderPx"), D.borderPx)
    T.eq(DUI:Get("general", "font"), D.font)
    T.eq(DUI:Get("general", "soundKinds.windows"), D.soundKinds.windows)
    T.eq(DUI:Get("Demo", "bar.height"), 20)
    T.isnil(DUI.DB.General().palette["ink.label"])
    local sv = logout()
    T.isnil(active(sv, DUI).theme)
    T.isnil(active(sv, DUI).themeData)
end)

T.test("layer: logout saves the theme and only what the player changed", function()
    local DUI = session(nil, dusk())
    DUI.Themes.Use("Dusk")
    settle()
    DUI:Set("general", "shadowPx", 9)
    local p = active(logout(), DUI)
    T.eq(p.theme, "Dusk")
    T.eq(p.themeData.general.borderPx, 3, "what it was last drawn with")
    T.isnil(p.general.borderPx, "untouched: the theme's value isn't saved as the player's")
    T.isnil(p.general.font)
    T.isnil(p.general.palette)
    T.eq(p.general.shadowPx, 9)
    T.isnil(p.modules.Demo and p.modules.Demo.bar)
end)

T.test("layer: a saved profile on version 1 loads with the pack at version 2: untouched keys show 2, the player's own stay", function()
    local DUI = session(nil, dusk())
    DUI.Themes.Use("Dusk")
    settle()
    DUI:Set("general", "cornerPx", 4)
    local sv = logout()
    local v2 = dusk(2)
    v2.settings.borderPx = 1                    -- changed
    v2.settings.font = nil                      -- dropped: back to Daylight's
    v2.settings.shadowPx = 7                    -- new
    v2.modules.Demo["bar.height"] = 34
    v2.palette["ink.label"] = { 0.5, 0.6, 0.7 }
    DUI = session(sv, v2)
    T.eq(DUI.Themes.Current(), "Dusk")
    T.eq(DUI:Get("general", "borderPx"), 1)
    T.eq(DUI:Get("general", "font"), DUI.DB.GENERAL_DEFAULTS.font)
    T.eq(DUI:Get("general", "shadowPx"), 7)
    T.eq(DUI:Get("general", "cornerPx"), 4, "the player's own")
    T.eq(DUI:Get("Demo", "bar.height"), 34)
    T.eq(DUI.DB.General().palette["ink.label"][1], 0.5)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("layer: the pack is off for a session and back the next: the look and the player's changes are the same", function()
    local DUI = session(nil, dusk())
    DUI.Themes.Use("Dusk")
    settle()
    DUI:Set("general", "cornerPx", DUI.DB.GENERAL_DEFAULTS.cornerPx)   -- put back to Daylight's by hand
    local sv = logout()
    DUI = session(sv, nil)                       -- the pack's add-on is off
    T.eq(DUI.Themes.Current(), "Dusk", "the profile still names it")
    T.eq(DUI:Get("general", "borderPx"), 3, "its values stay without the pack")
    T.eq(DUI:Get("general", "cornerPx"), DUI.DB.GENERAL_DEFAULTS.cornerPx)
    T.eq(DUI:Get("Demo", "bar.height"), 30)
    sv = logout()
    DUI = session(sv, dusk())
    T.eq(DUI:Get("general", "borderPx"), 3)
    T.eq(DUI:Get("general", "cornerPx"), DUI.DB.GENERAL_DEFAULTS.cornerPx, "the player's own pick survived the session without the pack")
    T.eq(DUI:Get("Demo", "bar.height"), 30)
end)

T.test("layer: a module that is off keeps the theme's values for when it is switched on", function()
    local DUI = session(nil, dusk(), { noDemo = true })
    DUI.Themes.Use("Dusk")
    settle()
    local sv = logout()
    DUI = session(sv, dusk())                    -- Demo is on now
    T.eq(DUI:Get("Demo", "bar.height"), 30)
    sv = logout()
    DUI = session(sv, dusk(), { noDemo = true })
    DUI.Themes.Use(nil)
    settle()
    sv = logout()
    DUI = session(sv, dusk())
    T.eq(DUI:Get("Demo", "bar.height"), 20, "Daylight was picked while the module was off")
end)

T.test("layer: picked in a fight, the look lands once the fight ends", function()
    local DUI = session(nil, dusk())
    stub.EnterCombat()
    DUI.Themes.Use("Dusk")
    settle()
    local repaints = 0
    DUI.On("RepaintCore", function() repaints = repaints + 1 end)
    stub.LeaveCombat()
    settle()
    T.eq(DUI:Get("general", "borderPx"), 3)
    T.eq(repaints, 1, "one repaint")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("layer: a share string carries the themed look and the theme's name", function()
    local DUI = session(nil, dusk())
    DUI.Themes.Use("Dusk")
    settle()
    local shared = DUI.Profiles.Snapshot()
    T.eq(shared.theme, "Dusk")
    T.eq(shared.general.borderPx, 3, "someone without the pack still gets the look")
    local name = DUI.Profiles.Create("Copy", shared)
    local p = DUI.DB.Root().profileData[name]
    T.eq(p.theme, "Dusk")
    T.eq(p.general.borderPx, 3)
end)

T.test("layer: a profile switch shows each profile's own look", function()
    local DUI = session(nil, dusk())
    DUI.Profiles.Create("Plain")
    DUI.Themes.Use("Dusk")
    settle()
    -- A switch is a reload onto the other profile.
    DUI.Profiles.Choose(DUI.Profiles.CurrentSlot(), "Plain")
    DUI = session(logout(), dusk())
    T.eq(DUI.DB.ActiveName(), "Plain")
    T.isnil(DUI.Themes.Current())
    T.eq(DUI:Get("general", "borderPx"), DUI.DB.GENERAL_DEFAULTS.borderPx)
    T.eq(DUI:Get("Demo", "bar.height"), 20)
    DUI.Profiles.Choose(DUI.Profiles.CurrentSlot(), "DPS/Tank")
    DUI = session(logout(), dusk())
    T.eq(DUI.Themes.Current(), "Dusk")
    T.eq(DUI:Get("general", "borderPx"), 3)
    T.eq(DUI:Get("Demo", "bar.height"), 30)
end)

T.test("layer: the options' default for a row is the theme's value while a theme is on", function()
    local DUI = session(nil, dusk())
    DUI.Themes.Use("Dusk")
    settle()
    T.eq(DUI.DB.Default("general", "borderPx"), 3)
    T.eq(DUI.DB.Default("Demo", "bar.height"), 30)
    T.eq(DUI.DB.Default("general", "shadowPx"), DUI.DB.GENERAL_DEFAULTS.shadowPx)
    DUI.Themes.Use(nil)
    settle()
    T.eq(DUI.DB.Default("general", "borderPx"), DUI.DB.GENERAL_DEFAULTS.borderPx)
end)

T.test("layer: a saved profile from the last release loads with no theme and nothing named", function()
    local data = require("release_data")
    local DUI = session(data.saved, dusk())
    T.isnil(DUI.Themes.Current())
    for _, p in pairs(DUI.DB.Root().profileData) do
        T.isnil(p.theme)
        T.isnil(p.themeData)
    end
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("layer: importing into the profile in use: Appearance taken from a plain share drops the theme, positions alone keep it", function()
    local DUI = session(nil, dusk())
    local plain = DUI.Profiles.Snapshot()
    DUI.Themes.Use("Dusk")
    settle()
    DUI.Profiles.ImportInto(copy(plain), { positions = true })
    settle()
    T.eq(DUI.Themes.Current(), "Dusk", "positions alone leave the look")
    T.eq(DUI:Get("general", "borderPx"), 3)
    DUI.Profiles.ImportInto(copy(plain), { general = true })
    settle()
    T.isnil(DUI.Themes.Current(), "the shared look had no theme")
    T.eq(DUI:Get("general", "borderPx"), DUI.DB.GENERAL_DEFAULTS.borderPx)
    T.isnil(DUI.DB.Active().themeData)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("layer: a pack update landing while the setup guide's draft is open: closing the guide still puts its picks back", function()
    local DUI = session(nil, dusk())
    DUI.Themes.Use("Dusk")
    settle()
    DUI.InstallerDraft.Begin()
    DUI.InstallerDraft.Set("general", "cornerPx", 2)
    local v2 = dusk(2)
    v2.settings.borderPx = 1
    DUI.Themes.Register("Dusk", v2)
    settle()
    T.eq(DUI:Get("general", "borderPx"), 1)
    DUI.InstallerDraft.Revert()
    settle()
    T.eq(DUI:Get("general", "cornerPx"), 9, "the guide's pick is undone")
    T.eq(DUI:Get("general", "borderPx"), 1, "the pack's update stays")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("layer: picked in a battleground under the client's restrictions, nothing errors and it lands after", function()
    local DUI = session(nil, dusk())
    stub.SetRestriction("PvPMatch", true)
    stub.EnterCombat()
    DUI.Themes.Use("Dusk")
    settle()
    stub.LeaveCombat()
    stub.SetRestriction("PvPMatch", false)
    settle()
    T.eq(DUI.Themes.Current(), "Dusk")
    T.eq(DUI:Get("general", "cornerPx"), 9)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)
