local stub = require("stub")

-- DaylightUI.API 1.7: what plugins reached into Daylight UI's insides for
-- before: frames by name, movers, previews, motion, media, a setting changed
-- for a while, the vendor's shelf, the AFK screen, a frame being placed.

local function load(opts)
    opts = opts or {}
    opts.module = true
    local DUI = stub.Load(opts)
    stub.RunTimers()
    return DUI, DUI.API
end

T.test("api more: frames by name, the mover's frame, unlock and previews, motion and media", function()
    local DUI, API = load({ infopanel = true })
    T.eq(API.GetFrame("infopanel"), _G.DaylightUIInfoPanelBody)
    T.isnil(API.GetFrame("bags"), "a module that isn't loaded: nil")
    T.isnil(API.GetFrame("nope"))
    T.truthy(#API.FRAME_NAMES >= 10)
    T.eq(API.GetMoverFrame("infopanel"), DUI.Movers.Get("infopanel").frame)
    T.isnil(API.GetMoverFrame("nope"))
    T.eq(API.MotionOn(), true)
    DUI:Set("general", "motion", false)
    T.eq(API.MotionOn(), false)
    T.eq(API.Media("ui-mail.png"), DUI.MEDIA .. "ui-mail.png")
    T.isnil(API.Media("../x.png"), "only inside the media folder")
    local me = API.For("Boxes")
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 20)
    me.RegisterMover(f, "box", "Box", { "CENTER", UIParent, "CENTER", 0, 0 })
    me.RegisterTestPart("box", "Box")
    T.eq(me.IsPreviewing("box"), false)
    DUI.Movers.Unlock()
    T.eq(API.IsUnlocked(), true)
    T.eq(me.IsPreviewing("box"), true, "unlocked")
    DUI.Movers.Lock()
    DUI.SetTestMode(true)
    T.eq(me.IsPreviewing("box"), true, "test mode with its part ticked")
    DUI.SetTestMode(false)
    T.eq(me.SuspendMover("box", true), true)
    T.eq(me.SuspendMover("box", false), true)
    local placed
    API.On("FramePlaced", function(key) placed = key end)
    DUI.Fire("MoverApplied", "plugin.Boxes.box")
    T.eq(placed, "plugin.Boxes.box")
end)

T.test("api more: a setting changed for a while comes back, never saved, and the player wins", function()
    local DUI, API = load({ qol = true })
    local me = API.For("Fisher")
    local was = DUI:Get("general", "motion")
    local h = me.Override("general", "motion", not was)
    T.truthy(h)
    T.eq(DUI:Get("general", "motion"), not was)
    T.isnil(API.For("Other").Override("general", "motion", was), "one plugin per setting")
    API.Off(h)
    T.eq(DUI:Get("general", "motion"), was, "back as it was")
    -- Logging out with one held: the player's value is what's saved.
    me.Override("general", "motion", not was)
    stub.FireEvent("PLAYER_LOGOUT")
    DUI.DB.Fill(DUI.DB.Active()) -- the test plays on after logout, which the game never does
    T.eq(DUI:Get("general", "motion"), was)
    -- The player changing it themself takes it over.
    local h2 = me.Override("general", "motion", not was)
    DUI:Set("general", "motion", was)
    API.Off(h2)
    T.eq(DUI:Get("general", "motion"), was, "their pick stays")
    T.isnil(me.Override("Nope", "x", 1), "a module that isn't there")
end)

T.test("api more: shop filters leave items off the shelf, and stop", function()
    local DUI, API = load()
    local R = DUI.APIReport
    local list = { { index = 1, name = "Grimoire of Firebolt" }, { index = 2, name = "Bread" } }
    T.eq(#R.FilterShop(list), 2, "no filter: all")
    local me = API.For("Books")
    local h = me.FilterShop(function(item) return string.find(item.name, "Grimoire", 1, true) ~= nil end)
    local out = R.FilterShop(list)
    T.eq(#out, 1); T.eq(out[1].index, 1)
    API.For("Broken").FilterShop(function() error("nope") end)
    T.eq(#R.FilterShop(list), 1, "a broken filter keeps everything it can't judge")
    API.Off(h)
    T.eq(#R.FilterShop(list), 2)
end)

T.test("api more: the AFK screen tells plugins when it comes and goes", function()
    local DUI, API = load({ qol = true })
    local log = {}
    API.On("AfkScreenShown", function() log[#log + 1] = "shown" end)
    API.On("AfkScreenHidden", function() log[#log + 1] = "hidden" end)
    local Afk = stub.qol and stub.qol.Afk
    T.truthy(Afk, "the AFK screen")
    T.eq(Afk.Show(true), true, "the preview shows")
    T.eq(API.IsAfkScreen(), true)
    Afk.Leave(true)
    T.eq(log[1], "shown"); T.eq(log[2], "hidden")
end)

-- DaylightUI.API 1.18: the rest of the window kit's pieces, so a plugin's
-- window is built from the same parts as Daylight UI's own.
T.test("api more: the window kit's pieces, each the same one Daylight UI uses", function()
    local DUI, API = load()
    T.truthy(API.minor >= 18, "API 1.18")
    local W, Win, Parts = DUI.Widgets, DUI.Win, DUI.Win.Parts
    local parent = CreateFrame("Frame", nil, UIParent)
    parent:SetSize(300, 200)

    local sf = CreateFrame("ScrollFrame", nil, parent)
    sf:SetAllPoints(parent)
    local bar = API.Scroll(sf, { step = 30 })
    T.truthy(type(bar) == "table" and type(bar.Update) == "function", "a scroll pill with Update")

    local rule = API.Rule(parent)
    T.eq(rule:GetObjectType(), "Texture", "a divider")
    local light = parent:CreateTexture(nil, "HIGHLIGHT")
    light:SetColorTexture(1, 1, 1, 0.06)
    API.Light(light, true, true)
    T.eq(light:IsShown(), true, "the row lights")
    API.Light(light, false, true)
    T.eq(light:IsShown(), false, "and goes out")

    local tab = API.Tab(parent, "Spells")
    T.truthy(type(tab.Pick) == "function", "a whole tab")
    local own = CreateFrame("Button", nil, parent)
    local label = API.Text(own, "body")
    local look = API.TabLook(own, nil, label)
    T.truthy(type(look.Pick) == "function" and type(look.Paint) == "function", "the tab look on a button of yours")

    local link = API.Link(parent)
    T.truthy(type(link.SetLabel) == "function", "a link")
    local chip = API.Chip(parent, "All")
    T.truthy(type(chip.SetOn) == "function" and type(chip.FitWidth) == "function", "a chip")
    T.eq(API.Icon(parent, "gear-small.png", 14):GetObjectType(), "Texture", "an icon")
    local ib = API.IconButton(parent, "gear-small.png", "Options", function() end)
    T.truthy(type(ib.SetIcon) == "function" and type(ib.SetOff) == "function", "an icon button")

    local pbar = API.ProgressBar(parent, 6)
    T.eq(pbar:GetObjectType(), "StatusBar")
    T.eq(pbar:GetHeight(), 6)
    T.eq(API.BarAccent(pbar), true, "painted in the accent")
    T.eq(API.BarAccent({}), false, "not a progress bar")

    local win = CreateFrame("Frame", nil, UIParent)
    win:SetSize(400, 300)
    local grip = API.Grip(win, { min = { 200, 150 } })
    T.truthy(grip and win.grip == grip, "a resize grip")

    local colors = API.CardColors()
    T.deq(colors.card, { W.COLORS.card[1], W.COLORS.card[2], W.COLORS.card[3], W.COLORS.card[4] })
    T.truthy(colors.card ~= W.COLORS.card, "a copy")

    local t = parent:CreateTexture()
    T.eq(API.PaintAccent(t, 0.5), true)
    T.eq(API.PaintAccent(nil), false)
    T.eq(API.LINE, Win.LINE)

    local caster = API.Caster({ name = "TesterCast", above = function() return parent end })
    T.truthy(type(caster.Over) == "function" and type(caster.Hide) == "function", "a secure cast overlay")
    T.eq(API.Caster({}), nil, "no name: no secure button")

    local coins = API.Money(parent)
    coins.Set(12345)
    T.eq(coins.Copper(), 12345, "a money box that reads back what it was set to")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- 1.23: what a whole-UI plugin (a HUD suite restyling Daylight UI) needed from Override.

T.test("api more: override a table of settings in one call, one redraw per module", function()
    local DUI, API = load({ qol = true })
    local mod = DUI:GetModule("QoL")
    local told, batches = 0, 0
    local was = mod.OnSettingChanged
    mod.OnSettingChanged = function(...) told = told + 1 return was and was(...) end
    local wasMany = mod.OnSettingsChanged
    mod.OnSettingsChanged = function(m, paths) batches = batches + 1; if wasMany then return wasMany(m, paths) end end
    local me = API.For("Hud")
    local h = me.Override("QoL", { zoneTitle = false, afkScreen = false })
    stub.RunTimers()
    T.truthy(h)
    T.eq(DUI:Get("QoL", "zoneTitle"), false)
    T.eq(DUI:Get("QoL", "afkScreen"), false)
    T.eq(batches, 1, "one redraw for both")
    T.eq(told, 0)
    API.Off(h)
    stub.RunTimers()
    T.eq(DUI:Get("QoL", "zoneTitle"), true, "both back")
    T.eq(DUI:Get("QoL", "afkScreen"), true)
    mod.OnSettingChanged, mod.OnSettingsChanged = was, wasMany
end)

T.test("api more: override a color, the player's color comes back whole", function()
    local DUI, API = load({ nameplates = true })
    local me = API.For("Hud")
    local before = DUI:Get("Nameplates", "questColor")
    local copy = { before[1], before[2], before[3] }
    local h = me.Override("Nameplates", "questColor", { 1, 0.42, 0.74 })
    T.truthy(h, "tables are taken")
    T.near(DUI:Get("Nameplates", "questColor")[2], 0.42)
    API.Off(h)
    T.deq(DUI:Get("Nameplates", "questColor"), copy)
end)

T.test("api more: override before login waits for its module", function()
    local DUI = stub.Load({ module = true, qol = true, login = false })
    local me = DUI.API.For("Hud")
    local h = me.Override("QoL", "zoneTitle", false)
    T.truthy(h, "a handle at once")
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    T.eq(DUI:Get("QoL", "zoneTitle"), false, "set once QoL is up")
    T.eq(DUI.APIReport.HeldBy("QoL", "zoneTitle"), "Hud")
    DUI.API.Off(h)
    T.eq(DUI:Get("QoL", "zoneTitle"), true)
end)

T.test("api more: an override left by a crash is put back at the next login", function()
    local DUI, API = load({ qol = true })
    API.For("Hud").Override("QoL", "zoneTitle", false)
    T.eq(DUI:Get("QoL", "zoneTitle"), false)
    -- The game crashes: no PLAYER_LOGOUT. The saved data goes into the next session as it is.
    local saved = _G.DaylightUIDB
    local DUI2 = stub.Load({ module = true, qol = true, login = false, before = function() _G.DaylightUIDB = saved end })
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    T.eq(DUI2:Get("QoL", "zoneTitle"), true, "the player's own value")
    T.isnil(_G.DaylightUIDB.pluginHolds, "nothing left held")
end)

T.test("api more: an option row says which plugin holds its setting", function()
    local DUI, API = load({ qol = true })
    local page = { scope = "QoL" }
    local item = { key = "zoneTitle", desc = "Shows the zone's name." }
    T.eq(DUI.Options.Desc(page, item), "Shows the zone's name.")
    local h = API.For("Hud").Override("QoL", "zoneTitle", false)
    T.truthy(string.find(DUI.Options.Desc(page, item), "Hud sets this for now", 1, true))
    API.Off(h)
    T.eq(DUI.Options.Desc(page, item), "Shows the zone's name.")
end)

T.test("api more: a plugin standing in for the player frame keeps the game's hidden too", function()
    -- Held before login, as a plugin does as it loads: Daylight UI's frame is
    -- off from the start, and the game's would come back without the stand-in.
    local DUI, UF = stub.Load({ module = true, login = false })
    -- The pet frame turned off by a plain override: the game's comes back for it.
    local plain = DUI.API.For("Plain").Override("UnitFrames", "pet.enabled", false)
    local h = DUI.API.For("Hud").StandIn("player")
    T.truthy(h)
    stub.FireEvent("PLAYER_LOGIN")
    stub.RunTimers()
    T.eq(DUI:Get("UnitFrames", "player.enabled"), false, "Daylight UI's player frame is off")
    T.eq(_G.PlayerFrame:GetParent(), UF.Blizzard.hiddenParent, "the game's stays parked")
    T.truthy(_G.PetFrame:GetParent() ~= UF.Blizzard.hiddenParent, "a plain override lets the game's come back")
    T.isnil(DUI.API.For("Other").StandIn("player"), "one plugin at a time")
    T.isnil(DUI.API.For("Hud").StandIn("nope"))
    DUI.API.Off(h)
    T.eq(DUI:Get("UnitFrames", "player.enabled"), true, "given back")
    DUI.API.Off(plain)
end)

T.test("api more: a plugin standing in for the campfire's count", function()
    local DUI = load({ qol = true })
    local h = DUI.API.For("Hud").StandIn("campfireCount")
    T.truthy(h)
    T.eq(DUI.APIReport.StoodIn("campfireCount"), true)
    DUI.API.Off(h)
    T.eq(DUI.APIReport.StoodIn("campfireCount"), false)
end)

T.test("api more: a plugin's own settings, read before login and saved after", function()
    local DUI = stub.Load({ module = true, login = false, before = function()
        _G.DaylightUIDB = nil
    end })
    local me = DUI.API.For("Hud")
    DUI.RegisterPlugin("Hud", { needs = { 1, 23 } })
    DUI:RegisterModule("HudLook", { plugin = "Hud", defaults = { font = "auto", size = { w = 2 } } })
    T.eq(me.Get("HudLook", "font"), "auto", "before login: the default")
    T.eq(me.Set("HudLook", "font", "game"), false, "nothing saves before login")
    stub.FireEvent("PLAYER_LOGIN")
    T.eq(me.Set("HudLook", "font", "game"), true)
    T.eq(me.Get("HudLook", "font"), "game")
    T.eq(me.Get("HudLook", "size").w, 2)
    T.isnil(me.Get("UnitFrames", "player.enabled"), "not its module")
    T.eq(me.Set("UnitFrames", "player.enabled", false), false)
end)

T.test("api more: a plugin's switch saved off reads as off before login too", function()
    local DUI = stub.Load({ module = true, login = false })
    local me = DUI.API.For("Hud")
    DUI.DB.Active().modules.HudLook = { on = false, bar = { shown = false } }
    DUI.RegisterPlugin("Hud", { needs = { 1, 23 } })
    T.eq(me.Get("HudLook", "on"), false, "before the module is registered")
    DUI:RegisterModule("HudLook", { plugin = "Hud", defaults = { on = true, bar = { shown = true }, glow = true } })
    T.eq(me.Get("HudLook", "on"), false, "before login: the saved false, not the default")
    T.eq(me.Get("HudLook", "bar.shown"), false, "nested too")
    T.eq(me.Get("HudLook", "glow"), true, "nothing saved: the default")
    stub.FireEvent("PLAYER_LOGIN")
    T.eq(me.Get("HudLook", "on"), false, "after login")
end)

T.test("api more: a renamed plugin keeps the spots saved under its old name", function()
    local DUI = stub.Load({ module = true, login = false })
    DUI.DB.Positions()["plugin.Hairline.hud"] = { "CENTER", "UIParent", "CENTER", 10, -40 }
    DUI.DB.Positions()["plugin.Hairline.cast"] = { "CENTER", "UIParent", "CENTER", 0, -90 }
    DUI.DB.Positions()["plugin.Iko.cast"] = { "CENTER", "UIParent", "CENTER", 0, 5 }
    DUI.RegisterPlugin("Iko", { needs = { 1, 23 }, formerly = "Hairline" })
    stub.FireEvent("PLAYER_LOGIN")
    local spots = DUI.DB.Positions()
    T.eq(spots["plugin.Iko.hud"][5], -40, "carried over")
    T.eq(spots["plugin.Iko.cast"][5], 5, "a spot under the new name stays")
    T.truthy(spots["plugin.Hairline.hud"], "the old one stays too")
end)

T.test("api more: open the options at a page and a row; setup window events", function()
    local DUI, API = load({ qol = true })
    T.eq(API.OpenOptions("nope.nope"), false)
    T.eq(API.OpenOptions(), true)
    T.eq(API.IsOptionsShown(), true)
    local page
    for _, s in ipairs(DUI.Options.Sections()) do
        if not page and s.pages[1] then page = s.pages[1].id end
    end
    T.eq(API.OpenOptions(page), true)
    API.RefreshOptions()
    DUI.InstallerUI.QuietHide() -- a new character's guide may be up already
    local log = {}
    API.On("SetupShown", function() log[#log + 1] = "shown" end, "Hud")
    API.On("SetupClosed", function() log[#log + 1] = "closed" end, "Hud")
    DUI.InstallerUI.Open({})
    T.eq(API.IsSetupShown(), true)
    DUI.InstallerUI.QuietHide()
    T.deq(log, { "shown", "closed" })
end)

T.test("api more: bar animations on a plugin's own bar, and the client's font", function()
    local DUI, API = load()
    local bar = CreateFrame("StatusBar", nil, UIParent)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local values, order = API.BarMotions()
    T.truthy(values.flow and order[1] == "none")
    T.eq(API.BarMotion(bar, "health", "flow", "player"), true)
    T.eq(API.BarMotion(bar, "health", "nope"), false)
    T.eq(API.BarMotion(bar, "mana", "flow"), false, "not a kind")
    T.eq(API.BarMotion(bar, "health", "none"), true)
    T.truthy(type(API.ClientFont()) == "string")
end)

T.test("api more: the new named frames", function()
    local DUI, API = load({ qol = true })
    T.eq(API.GetFrame("zonetitle"), _G.DaylightUIZoneTitle)
    for _, n in ipairs({ "buffs", "debuffs", "zonetitle", "campfire", "chattabs" }) do
        local listed = false
        for _, x in ipairs(API.FRAME_NAMES) do if x == n then listed = true end end
        T.truthy(listed, n)
    end
end)

T.test("api more: a plugin switches this character to its pack's profile", function()
    local DUI, API = load()
    API.RegisterPack("HudPack", { label = "Hud UI", profiles = { { name = "Hud UI", data = {} } } })
    local me = API.For("Hud")
    local ok, why = me.UsePack("Nope")
    T.eq(ok, false); T.truthy(why)
    T.eq(me.UsePack("Hud UI"), true)
    T.eq(DUI.DB.Pick(), "Hud UI", "picked for this character, after the reload")
    T.truthy(DUI.DB.Root().profileData["Hud UI"], "made as a profile of its own")
end)

-- 1.25: a plugin sizes, resets and saves its own mover.
T.test("api more: a plugin's mover: its own size, back to its default, and saved after a resize", function()
    local DUI, API = load()
    local me = API.For("Boxes")
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 20)
    me.RegisterMover(f, "box", "Box", { "CENTER", UIParent, "CENTER", 0, 0 })
    local key = "plugin.Boxes.box"
    T.eq(me.SetMoverScale("box", 1.33), true)
    T.eq(DUI.Movers.PieceScale(key), 1.35, "rounded to a step")
    T.truthy(math.abs(f:GetScale() - DUI.Movers.Scale(key)) < 0.001, "drawn at it now")
    T.eq(me.SetMoverScale("box", 9), true)
    T.eq(DUI.Movers.PieceScale(key), DUI.Movers.MAX, "held to the most")
    T.eq(me.SetMoverScale("unitframes.player", 2), false, "Daylight UI's own pieces are the player's")
    T.eq(me.SetMoverScale("nope", 1), false)
    -- Pinned by its top left: grown wider, that corner stays and the saved
    -- center moves with it. (The fake game doesn't lay frames out: the test
    -- puts the frame's center where the game would.)
    T.eq(me.SetMoverScale("box", 1), true)
    local W, H = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { W + 100, H + 50 }
    DUI.Movers.SetCorner(key, "TOPLEFT")
    local saved = DUI.DB.Positions()[key]
    local function near(a, b) return math.abs(a - b) < 1 end
    T.truthy(near(saved[1], 100), "saved where it stands"); T.eq(saved.at, "TOPLEFT")
    local ax = saved.ax
    f:SetWidth(80)
    f.__center = { W + 120, H + 50 }
    T.eq(me.SaveMover("box"), true)
    saved = DUI.DB.Positions()[key]
    T.truthy(near(saved[1], 120), "the saved center follows the growth: " .. tostring(saved[1]))
    T.truthy(near(saved.ax, ax), "the pinned corner stays where it was")
    T.eq(me.ResetMover("box"), true)
    T.isnil(DUI.DB.Positions()[key], "back on its default")
    T.eq(DUI.Movers.PieceScale(key), 1, "its own size gone")
    T.eq(me.ResetMover("nope"), false)
    -- In a fight a frame that's protected waits.
    stub.EnterCombat()
    T.noerror(function() me.SetMoverScale("box", 1.5) end)
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
