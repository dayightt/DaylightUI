local stub = require("stub")

-- What's new in 3.0 (Welcome.lua): one page, shown once to every account, with
-- the offer to try the Daylight Special as a profile of its own.

local function press(b) b:GetScript("OnClick")(b, "LeftButton") end
local function closeWindow()
    press(DaylightUIInstaller.close)
    DaylightUI.Motion.SettleFade(DaylightUIInstaller)
end

local function copyOf(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = copyOf(v) end
    return out
end
local function same(a, b, path)
    if type(a) ~= "table" or type(b) ~= "table" then
        T.eq(a, b, path)
        return
    end
    for k, v in pairs(a) do same(v, b[k], path .. "." .. tostring(k)) end
    for k in pairs(b) do T.truthy(a[k] ~= nil, path .. "." .. tostring(k) .. " was added") end
end

-- A player of 2.8.6 who saw every page so far, or (welcome) only an older one.
local function saw28(opts)
    opts = opts or {}
    local DUI = stub.Load({ welcome = true, module = true, before = function()
        if opts.before then opts.before() end
        DaylightUIDB = { version = "2.8.6", notesSeen = "2.8.6", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, specIconsAsked = true, welcome = opts.welcome ~= "none" and (opts.welcome or 8) or nil,
                         profileData = { ["DPS/Tank"] = { general = { accent = "class" }, positions = {},
                                                          modules = { UnitFrames = { groupFrames = 20 }, ActionBars = opts.ab } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

T.test("what's new: an account from 2.8 gets the 3.0 page once, with both cards and the offer", function()
    local DUI = saw28()
    T.truthy(DUI.Welcome.Due())
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "up at login")
    local page = DUI.Welcome.Page()
    T.truthy(string.find(page.greet:GetText(), "New in Daylight UI", 1, true))
    T.eq(#page.cards, 3)
    T.falsy(page.pad.switch:IsShown(), "a mouse player isn't asked about the controller")
    press(page.go)
    T.falsy(DUI.Welcome.Running())
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("what's new: Try it adds a new profile and leaves the old one exactly as it was", function()
    local DUI = saw28()
    stub.RunTimers()
    local root = DUI.DB.Root()
    local old = DUI.DB.ActiveName()
    local was = copyOf(root.profileData[old])
    T.isnil(root.profileData["Daylight Special"])
    press(DUI.Welcome.Page().offer.go)
    T.falsy(DUI.Welcome.Running())
    T.truthy(type(root.profileData["Daylight Special"]) == "table", "made")
    same(was, root.profileData[old], old)
    T.eq(DUI.Profiles.Chosen(DUI.Profiles.CurrentSlot()), "Daylight Special", "this character uses it")
    T.falsy(DUI.Welcome.Due())
    stub.RunTimers()
    local ask = DUI.Widgets.Asking()
    T.truthy(ask and ask.reload, "asks for the reload")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("what's new: Keep my setup and the X change nothing; the X asks again next login", function()
    local DUI = saw28()
    stub.RunTimers()
    local root = DUI.DB.Root()
    local old = DUI.DB.ActiveName()
    local was = copyOf(root.profileData[old])
    closeWindow()
    same(was, root.profileData[old], old)
    T.truthy(DUI.Welcome.Due(), "comes back")
    SlashCmdList.DAYLIGHTUI("whatsnew")
    T.truthy(DUI.Welcome.Running(), "/dui whatsnew opens it")
    press(DUI.Welcome.Page().go)
    same(was, root.profileData[old], old)
    T.isnil(root.profileData["Daylight Special"], "no profile made")
    T.eq(DUI.DB.ActiveName(), old)
    T.falsy(DUI.Welcome.Due())
end)

T.test("what's new: Try it clicked as a fight starts waits for the end of it", function()
    local DUI = saw28()
    stub.RunTimers()
    local go = DUI.Welcome.Page().offer.go
    stub.combat = true
    press(go)
    T.isnil(DUI.DB.Root().profileData["Daylight Special"], "nothing in the fight")
    stub.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    stub.RunTimers()
    T.truthy(DUI.DB.Root().profileData["Daylight Special"], "made after it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("what's new: no offer for a character already on the Daylight Special", function()
    local DUI = saw28()
    local active = DUI.DB.ActiveName
    DUI.DB.ActiveName = function() return "Daylight Special" end
    stub.RunTimers()
    local page = DUI.Welcome.Page()
    T.eq(#page.cards, 2)
    T.isnil(page.offer)
    DUI.DB.ActiveName = active
end)

T.test("what's new: Open options opens the options window", function()
    local DUI = saw28()
    stub.RunTimers()
    press(DUI.Welcome.Page().options.open)
    T.truthy(DUI.OptionsPanel.IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The controller question. A profile from before 3.0, with the game's
-- controller mode on or off.
local Fake = require("fake_padbars")
local ABW = require("abworld")

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function padPlayer(on)
    local DUI = stub.Load({ welcome = true, module = true, actionbars = true, before = function()
        ABW.newWorld({ ab = { barsUpgrade = 2 } })
        DaylightUIDB.welcome, DaylightUIDB.installerSeen, DaylightUIDB.version = 8, true, "2.8.6"
        Fake.Install()
        Fake.GamePad()
        controller(on)
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    DUI.DB.fresh = nil
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    return DUI
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
end

local function offered(DUI)
    local spec = DUI.Widgets.Asking()
    return spec ~= nil and spec.key == stub.actionbars.PadHud.OFFER_KEY
end

T.test("what's new: a controller player is asked about the controller bars on the card, not twice", function()
    local DUI = padPlayer(true)
    T.eq(DUI:Get("ActionBars", "padOffer"), true, "still to be asked")
    if not DUI.Welcome.Running() then DUI.Welcome.Show() end
    T.falsy(offered(DUI), "no pop-up beside it")
    local pad = DUI.Welcome.Page().pad
    T.truthy(pad.switch:IsShown())
    T.falsy(pad.switch.on, "off until they say so")
    press(pad.switch)
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false, "nothing written yet")
    press(DUI.Welcome.Page().go)
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), true)
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), true)
    T.isnil(DUI:Get("ActionBars", "padOffer"), "answered")
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    T.falsy(offered(DUI), "and not asked after")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    done()
end)

T.test("what's new: the controller switch left off keeps the game's bars; the X leaves the question open", function()
    local DUI = padPlayer(true)
    if not DUI.Welcome.Running() then DUI.Welcome.Show() end
    press(DUI.Welcome.Page().pad.switch)
    closeWindow()
    T.eq(DUI:Get("ActionBars", "padOffer"), true, "still open")
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false)
    DUI.Welcome.Show()
    T.falsy(DUI.Welcome.Page().pad.switch.on, "starts off again")
    press(DUI.Welcome.Page().go)
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false)
    T.eq(DUI:Get("ActionBars", "padHud.enabled"), false)
    T.isnil(DUI:Get("ActionBars", "padOffer"))
    done()
end)

T.test("what's new: with the controller off the question stays for the day it's on", function()
    local DUI = padPlayer(false)
    if not DUI.Welcome.Running() then DUI.Welcome.Show() end
    T.falsy(DUI.Welcome.Page().pad.switch:IsShown())
    press(DUI.Welcome.Page().go)
    T.eq(DUI:Get("ActionBars", "padOffer"), true)
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false)
    done()
end)

-- Everyone gets this page and nothing older.
T.test("what's new: an account from any version gets this one page, never an older one", function()
    for _, was in ipairs({ "none", 2, 4, 6 }) do
        local DUI = saw28({ welcome = was })
        stub.RunTimers()
        T.truthy(DUI.Welcome.Running(), "welcome " .. was)
        T.eq(#DUI.Welcome.Page().cards, 3)
        press(DUI.Welcome.Page().go)
        stub.RunTimers()
        T.falsy(DUI.InstallerUI.IsShown(), "nothing after it, welcome " .. was)
        T.isnil(stub.Asked() or nil, "and no question, welcome " .. was)
        T.falsy(DUI.Welcome.Due())
    end
end)

T.test("what's new: a new account gets the setup guide first, then this", function()
    local DUI = stub.Load({ welcome = true, module = true })
    stub.RunTimers()
    T.truthy(DUI.Installer.flow, "the guide is up")
    T.falsy(DUI.Welcome.Running(), "not over the guide")
    closeWindow()
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "once the guide has gone")
    T.eq(DUI.InstallerUI.IsShown(), true)
    press(DUI.Welcome.Page().go)
    T.falsy(DUI.Welcome.Due(), "once")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("what's new: a setup guide that opens late still goes first", function()
    local DUI = stub.Load({ welcome = true, module = true })
    local show = DUI.Installer.Show
    DUI.Installer.Show = function() end
    stub.RunTimers()
    T.falsy(DUI.Welcome.Running(), "waits for a guide that isn't up yet")
    DUI.Installer.Show = show
    show()
    closeWindow()
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running())
end)

T.test("what's new: a fight at login holds it back, and one while it's up brings it back after", function()
    local DUI = saw28()
    stub.EnterCombat()
    stub.RunTimers()
    T.falsy(DUI.InstallerUI.IsShown(), "not in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(DUI.InstallerUI.IsShown(), "once it ends")
    stub.EnterCombat()
    T.falsy(DUI.InstallerUI.IsShown())
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(DUI.InstallerUI.IsShown() and DUI.Welcome.Page():IsShown(), "back with its page")
end)

T.test("what's new: the tour's question waits until the page has gone", function()
    local DUI = saw28()
    DUI.DB.Root().tourDone = nil
    DUI.DB.Character().tourOffer = true
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running())
    T.falsy(DUI.Tour.AskShown(), "not both at once")
    press(DUI.Welcome.Page().go)
    DUI.Motion.SettleFade(DaylightUIInstaller)
    stub.RunTimers()
    T.truthy(DUI.Tour.AskShown(), "asked after")

    -- Both held back by a fight at login.
    DUI = saw28()
    DUI.DB.Root().tourDone = nil
    DUI.DB.Character().tourOffer = true
    stub.EnterCombat()
    stub.RunTimers()
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running())
    T.falsy(DUI.Tour.AskShown(), "nor after a fight")
end)

-- Seen in game: the plaque's left line had one end at the window's middle
-- height, and the game drew it there, across the cards.
T.test("what's new: both ends of each line beside the version plaque sit at the plaque's height", function()
    local DUI = saw28()
    DUI.Welcome.Show()
    local k = DUI.Welcome.Page().chrome
    local _, _, _, _, y = k.plaque:GetPoint(1)
    local far = 0
    for _, name in ipairs({ "lineL", "lineR" }) do
        for i = 1, k[name]:GetNumPoints() do
            local _, rel, at, _, ly = k[name]:GetPoint(i)
            if rel ~= k.plaque then
                far = far + 1
                T.truthy(string.find(at, "^TOP"), name .. ": measured from the window's top, not its middle")
            end
        end
    end
    T.eq(far, 2)
    T.truthy(y < 0)
end)

-- A wide font cut the cards' words off with "...".
T.test("what's new: words too long for their card in a wide font get a smaller size, not an ellipsis", function()
    local DUI = saw28()
    DUI.Welcome.Show()
    local page = DUI.Welcome.Page()
    for _, c in ipairs(page.cards) do
        c.text.IsTruncated = function(self) local _, size = self:GetFont(); return size > 10 end
    end
    page.Refresh()
    for _, c in ipairs(page.cards) do
        local _, size = c.text:GetFont()
        T.eq(size, 10)
    end
end)

-- Played with a controller alone, on the game's own navigation rules.
T.test("what's new: the D-pad stops only on what can be pressed, and reaches all of it", function()
    local Nav = require("fake_smartnav")
    for _, asks in ipairs({ false, true }) do
        local DUI = saw28({ before = function() Nav.Install(true) end })
        DUI.Installer.MarkPad("installed")
        DUI.Welcome.PadOpen = function() return asks end
        DUI.Welcome.Show()
        Nav.Wait(3)
        local page = DUI.Welcome.Page()
        local open, try, keep = page.options.open, page.offer.go, page.go
        T.eq(#Nav.Stops(), asks and 4 or 3)
        local function go(from, dir, to, what)
            Nav.Select(from)
            Nav.Press(dir)
            Nav.Wait(0.3)
            T.truthy(Nav.Current() == to, what)
        end
        go(open, "DOWN", try, "Open options, down to Try it")
        go(try, "DOWN", keep, "down to Keep my setup")
        go(keep, "UP", try, "and up again")
        go(try, "UP", open, "back to Open options")
        if asks then
            go(open, "LEFT", page.pad, "the controller card")
            go(page.pad, "RIGHT", open, "and back")
            Nav.Select(page.pad)
            Nav.Press("A")
            T.truthy(page.pad.on, "A flips its switch")
        end
        Nav.Select(keep)
        Nav.Press("A")
        Nav.Wait(1)
        T.falsy(DUI.Welcome.Running(), "A on Keep my setup closes it")
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
        Nav.Remove()
    end
end)
