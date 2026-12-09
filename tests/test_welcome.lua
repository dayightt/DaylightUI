local stub = require("stub")

-- The 2.0 welcome (Welcome.lua): once per account for a player who had
-- Daylight UI before, in the setup guide's window: what's new, then the
-- portrait and tooltip looks side by side (InstallerLooks.lua), written only
-- at Finish. The tour's pages carry the same two choices.

local function press(b) b:GetScript("OnClick")(b, "LeftButton") end
-- The X: the window fades out, then tells the welcome.
local function closeWindow()
    press(DaylightUIInstaller.close)
    DaylightUI.Motion.SettleFade(DaylightUIInstaller)
end

-- A player updating from 1.9.6: the unit frames' upgrade kept the classic ring.
local function returning(uf)
    local DUI = stub.Load({ module = true, tooltip = true, before = function()
        local mods = { UnitFrames = { groupFrames = 20 } }
        for k, v in pairs(uf or {}) do mods.UnitFrames[k] = v end
        DaylightUIDB = { version = "1.9.6", notesSeen = "1.9.6", installerSeen = true, barFxAsked = true,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {}, modules = mods } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

local function nextShown(DUI) return DUI.InstallerUI.Frame().next:IsShown() end
-- Past the last pick: the bar animations slide needs none; the border glow,
-- instant casts, NPC icons and the latency zone come last and are left off.
local LAST = { borderGlow = true, instantCasts = true, npcIcons = true, latencyZone = true }
local function toEnd(DUI)
    for _ = 1, 10 do
        if not DUI.Welcome.Running() then return end
        local slide = DUI.Welcome.Slide()
        if LAST[slide] then press(DUI.Welcome.Page().picker.cards.off) end
        DUI.Welcome.Next()
    end
end

T.test("welcome: a returning player gets it at login, and the portrait question stays away", function()
    local DUI = returning()
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown")
    T.truthy(DUI.InstallerUI.IsShown())
    T.eq(DUI.Welcome.Slide(), "news")
    T.isnil(stub.Asked(), "no second question on top of it")
    T.truthy(DUI.DB.Root().portraitLookAsked, "the welcome asks about portraits itself")
    local page = DUI.Welcome.Page()
    T.eq(#page.cards, #DUI.Welcome.NEWS)
    T.truthy(page.go.fill:GetNumMaskTextures() >= 2, "the button's fill is cut to both angled ends")
    -- Nothing flashes in whole first: each piece is hidden until its turn,
    -- then rises in.
    do
        DUI.Welcome.Go(1)
        for _, piece in ipairs({ page.greet, page.cards[1], page.cards[#page.cards], page.go }) do
            T.eq(piece:GetAlpha(), 0, "hidden until its turn")
        end
        local d = DUI.Win.Feel.Driver()
        for _ = 1, 60 do
            local tick = d and d:GetScript("OnUpdate")
            if tick then tick(d, 0.05) end
        end
        stub.RunTimers()
        T.eq(page.cards[#page.cards]:GetAlpha(), 1, "then risen in")
    end
    T.truthy(string.find(page.greet:GetText(), "Welcome to Daylight UI", 1, true))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: each look must be picked, both are drawn, and nothing is written before Finish", function()
    local DUI = returning()
    DUI.Welcome.Show()
    press(DUI.Welcome.Page().go)
    T.eq(DUI.Welcome.Slide(), "portraitLook")
    T.falsy(nextShown(DUI), "Next waits for a pick")
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "portraitLook", "and can't be skipped")
    local picker = DUI.Welcome.Page().picker
    T.truthy(picker.box.frames.socket.socketOn, "one sample is set into its frame")
    T.falsy(picker.box.frames.classic.socketOn, "the other is the classic ring")
    press(picker.cards.socket)
    T.truthy(nextShown(DUI), "picked: Next")
    T.truthy(picker.cards.socket.selected)
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic", "not written yet")
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "tooltipStyle")
    picker = DUI.Welcome.Page().picker
    -- The pair rises as one piece: nothing inside it (a card, a shrunk
    -- drawing, a name) slides on its own, so nothing lands out of step.
    picker.Play()
    local function glides(r) return r.__feelAt ~= nil end
    T.truthy(glides(picker), "the pair rises")
    for _, k in ipairs({ "rich", "simple" }) do
        T.falsy(glides(picker.cards[k]), k .. "'s card doesn't slide on its own")
        T.falsy(glides(picker.box.cards[k].wrap), k .. "'s drawing doesn't either")
        T.falsy(glides(picker.box.names[k]), k .. "'s name doesn't either")
    end
    local rich = picker.box.cards.rich.card
    T.truthy(DUI:GetModule("Tooltip").ns.RichPanel.Get(rich):IsShown(), "the rich card is drawn by the card's own code")
    T.truthy(#picker.box.cards.simple.card.lines > 4, "the simple one has the game's lines")
    press(picker.cards.rich)
    T.truthy(nextShown(DUI), "picked: Next")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running(), "done")
    for _, id in ipairs({ "player", "target", "focus", "party" }) do
        T.eq(DUI:Get("UnitFrames", id .. ".portraitLook"), "socket", id)
    end
    T.eq(DUI:Get("Tooltip", "style"), "rich")
    T.eq(DUI.DB.Root().welcome, DUI.Welcome.VERSION)
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: the new portraits leave a frame with its portrait off alone; the old looks keep everything", function()
    local DUI = returning({ focus = { portrait = "none" } })
    DUI.Welcome.Show()
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.socket)
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.simple)
    toEnd(DUI)
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "socket")
    T.eq(DUI:Get("UnitFrames", "focus.portraitLook"), "classic", "no portrait there, so nothing changed")
    T.eq(DUI:Get("Tooltip", "style"), "simple")

    DUI = returning()
    DUI.Welcome.Show()
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.classic)
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.simple)
    toEnd(DUI)
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic")
    T.falsy(DUI.Welcome.Due())
end)

T.test("welcome: closing it early writes nothing and it comes back; /dui welcome opens it", function()
    local DUI = returning()
    DUI.Welcome.Show()
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.socket)
    closeWindow()
    T.falsy(DUI.Welcome.Running())
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic")
    T.truthy(DUI.Welcome.Due(), "asks again next time")
    SlashCmdList.DAYLIGHTUI("welcome")
    T.truthy(DUI.Welcome.Running())
    T.eq(DUI.Welcome.Slide(), "news", "from the start")
end)

T.test("welcome: never on a brand-new account, never in a fight", function()
    local DUI = stub.Load({ module = true, tooltip = true })
    stub.RunTimers()
    T.falsy(DUI.Welcome.Running())
    T.eq(DUI.DB.Root().welcome, DUI.Welcome.VERSION, "a first install never sees it")
    DUI = returning()
    stub.EnterCombat()
    DUI.Welcome.Show()
    T.falsy(DUI.InstallerUI.IsShown(), "not in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "once it ends")
end)

T.test("guide: the portrait and tooltip questions pick through the draft, with both looks drawn", function()
    local DUI = stub.Load({ module = true, tooltip = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("portrait")
    T.truthy(q, "the portrait question")
    T.eq(I.Answer(q), "socket", "a new player starts on the new look")
    I.Go("q:portrait")
    T.truthy(I.pages.duel.span, "both looks drawn across the two columns")
    I.Pick(q, "classic")
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic")
    T.truthy(D.Picked("UnitFrames", "player.portraitLook"))
    q = I.QuestionById("tooltip")
    local was = I.Answer(q)
    local other = was == "rich" and "simple" or "rich"
    I.Pick(q, other)
    T.eq(DUI:Get("Tooltip", "style"), other)
    T.truthy(D.Picked("Tooltip", "style"))
    D.Revert()
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "socket", "closing the guide puts it back")
    T.eq(DUI:Get("Tooltip", "style"), was)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player updating from 1.9.6 with the nameplates on too.
local function returningWithPlates(plates)
    local DUI = stub.Load({ module = true, tooltip = true, nameplates = true, before = function()
        DaylightUIDB = { version = "1.9.6", notesSeen = "1.9.6", installerSeen = true, barFxAsked = true,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                             modules = { UnitFrames = { groupFrames = 20 }, Nameplates = plates } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

local function throughToPlates(DUI)
    DUI.Welcome.Show()
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.classic)
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.simple)
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "plateClassIcon", "a third pick: class icons on friendly plates")
    return DUI.Welcome.Page().picker
end

T.test("welcome: class icons on friendly nameplates, both drawn, picked like the others", function()
    local DUI = returningWithPlates()
    local picker = throughToPlates(DUI)
    local crowd = picker.box.frames
    T.truthy(crowd.above.people[1].icon:IsShown(), "one crowd has the icons")
    local _, over, at = crowd.above.people[1].icon:GetPoint(1)
    T.eq(over, crowd.above.people[1].name, "each over its name")
    T.eq(at, "TOP", "above it")
    T.falsy(crowd.none.people[1].icon:IsShown(), "the other is names only")
    T.falsy(nextShown(DUI), "Next waits for a pick")
    press(picker.cards.above)
    T.truthy(nextShown(DUI), "picked: Next")
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "none", "not written yet")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running())
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "above", "Class icons puts them above the name")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: an icon already placed keeps its spot; Names only turns it off", function()
    local DUI = returningWithPlates({ friendly = { classIcon = "before" } })
    local picker = throughToPlates(DUI)
    press(picker.cards.above)
    toEnd(DUI)
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "before", "kept before the name")
    DUI = returningWithPlates({ friendly = { classIcon = "after" } })
    picker = throughToPlates(DUI)
    press(picker.cards.none)
    toEnd(DUI)
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "none")
end)

T.test("guide: the class icons question picks through the draft", function()
    local DUI = stub.Load({ module = true, nameplates = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("plateIcons")
    T.truthy(q, "the class icons question")
    T.eq(I.Answer(q), "none", "off to start")
    I.Pick(q, "above")
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "above")
    T.truthy(D.Picked("Nameplates", "friendly.classIcon"))
    D.Revert()
    T.eq(DUI:Get("Nameplates", "friendly.classIcon"), "none", "closing the guide puts it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Proc Alerts came after the 2.0 welcome. An account that saw it (welcome = 2)
-- updates with its profile from before: Proc Alerts start off there, and the
-- welcome comes back with only their slide.
local function sawWelcome(opts)
    opts = opts or {}
    local DUI = stub.Load({ module = true, tooltip = true, procs = opts.procs ~= false, before = function()
        stub.SetUnits({ player = { name = "Me", class = opts.class or "WARRIOR", isPlayer = true } })
        DaylightUIDB = { version = "2.2.7", notesSeen = "2.2.7", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, welcome = opts.welcome or 2,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                             modules = { UnitFrames = { groupFrames = 20 }, Procs = opts.procsSaved } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

T.test("welcome: after the 2.0 welcome, an update brings Proc Alerts first, with them off until picked", function()
    local DUI = sawWelcome()
    T.eq(DUI:Get("Procs", "enabled"), false, "a profile from before starts with Proc Alerts off")
    T.truthy(DUI.Welcome.Due(), "the welcome is due again")
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown at login")
    T.eq(#DUI.Welcome.Slides(2), 6, "Proc Alerts, then the bar animations, the border glow, instant casts, NPC icons and the latency zone")
    T.eq(DUI.Welcome.Slide(), "procAlerts", "no news, no looks picked before")
    T.isnil(stub.Asked(), "no second question on top of it")
    local picker = DUI.Welcome.Page().picker
    local box = picker.box
    T.eq(box.stages.on.portrait.__portraitUnit, "player", "your portrait in the On card")
    T.eq(box.stages.off.portrait.__portraitUnit, "player", "and in the Off card")
    local flare = box.stages.on.flare
    T.truthy(flare and flare.key, "a flare in the On card")
    T.eq(DUI:GetModule("Procs").ns.Data.BY[flare.key].class, "WARRIOR", "one of your class's procs")
    T.truthy(flare.parts[1].tex:GetTexture() ~= nil, "drawn")
    T.isnil(box.stages.off.flare, "none in the Off card")
    T.falsy(DUI.InstallerUI.Frame().back:IsShown(), "no Back on the only slide")
    T.falsy(nextShown(DUI), "Next waits for a pick")
    T.truthy(picker.cards.on.tag and picker.cards.on.tag:IsShown(), "On wears the New tag")
    press(picker.cards.on)
    T.truthy(nextShown(DUI), "picked: Next")
    T.eq(DUI:Get("Procs", "enabled"), false, "not written yet")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running(), "done")
    T.eq(DUI:Get("Procs", "enabled"), true, "On turns them on")
    T.eq(DUI.DB.Root().welcome, DUI.Welcome.VERSION)
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: Off keeps Proc Alerts off; closing it early writes nothing and asks again", function()
    local DUI = sawWelcome()
    DUI.Welcome.Show(2)
    press(DUI.Welcome.Page().picker.cards.on)
    closeWindow()
    T.eq(DUI:Get("Procs", "enabled"), false, "nothing written")
    T.truthy(DUI.Welcome.Due(), "asks again next time")
    DUI.Welcome.Show(2)
    press(DUI.Welcome.Page().picker.cards.off)
    toEnd(DUI)
    T.eq(DUI:Get("Procs", "enabled"), false, "Off keeps them off")
    T.falsy(DUI.Welcome.Due())
    -- /dui welcome shows everything again, news first, the bar animations last.
    SlashCmdList.DAYLIGHTUI("welcome")
    T.eq(DUI.Welcome.Slide(), "news")
    local list = DUI.Welcome.Slides()
    T.eq(list[#list - 5], "procAlerts")
    T.eq(list[#list - 4], "barFx")
    T.eq(list[#list - 3], "borderGlow")
    T.eq(list[#list - 2], "instantCasts")
    T.eq(list[#list - 1], "npcIcons")
    T.eq(list[#list], "latencyZone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: an update from before 2.0 gets the news, every look, then Proc Alerts", function()
    local DUI = sawWelcome({ welcome = 0 })
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "news")
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.classic)
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.simple)
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "procAlerts")
    T.truthy(DUI.InstallerUI.Frame().back:IsShown(), "Back to the looks")
    press(DUI.Welcome.Page().picker.cards.on)
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running())
    T.eq(DUI:Get("Procs", "enabled"), true)
    T.eq(DUI:Get("Tooltip", "style"), "simple")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: with Proc Alerts switched off in the AddOns list, only the bar animations come after the 2.0 welcome", function()
    local DUI = sawWelcome({ procs = false })
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "barFx", "no Proc Alerts slide")
    T.eq(#DUI.Welcome.Slides(2), 5, "the bar animations, then the border glow, instant casts, NPC icons and the latency zone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: a profile that already had Proc Alerts switched on keeps them on", function()
    local DUI = sawWelcome({ procsSaved = { enabled = true } })
    T.eq(DUI:Get("Procs", "enabled"), true)
    stub.RunTimers()
    local picker = DUI.Welcome.Page().picker
    T.falsy(picker.cards.off.selected, "nothing picked for them")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: Make it mine asks about Proc Alerts, both drawn, picked through the draft", function()
    local DUI = stub.Load({ module = true, procs = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "MAGE", isPlayer = true } })
    end })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("procs")
    T.truthy(q, "the Proc Alerts question")
    T.eq(q.part, "Proc Alerts", "on a page of its own")
    T.eq(I.Answer(q), "on", "a new player starts with them on")
    I.Go("q:procs")
    local box = I.pages.duel.span
    T.truthy(box, "both looks drawn across the two columns")
    T.truthy(box.stages.on.flare.parts[1].tex:GetTexture() ~= nil, "a flare lit in the On look")
    T.eq(DUI:GetModule("Procs").ns.Data.BY[box.stages.on.flare.key].class, "MAGE", "one of your class's")
    I.Pick(q, "off")
    T.eq(DUI:Get("Procs", "enabled"), false)
    T.truthy(D.Picked("Procs", "enabled"))
    D.Revert()
    T.eq(DUI:Get("Procs", "enabled"), true, "closing the guide puts it back")
    I.Start("quick", "DPS/Tank")
    T.isnil(I.QuestionById("procs"), "Quick setup leaves it on without asking")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: no Proc Alerts question while the module is switched off", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local I = DUI.Installer
    if not I.flow then I.Show() end
    I.Start("tour")
    T.isnil(I.QuestionById("procs"))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("chrome: a plaque is as wide as its words and their padding, and spaced capitals skip other alphabets", function()
    local DUI = returning()
    local Chrome = DUI.InstallerChrome
    local p = Chrome.Plaque(UIParent)
    p.Set(Chrome.Spaced("First light"))
    T.eq(p:GetHeight(), 34)
    T.eq(p:GetWidth(), math.ceil(p.text:GetStringWidth()) + 2 * 44)
    T.eq(Chrome.Spaced("ab c"), "A B   C")
    T.eq(Chrome.Spaced("привет"), DUI.Style.Upper("привет"), "left alone outside the Latin alphabet")
    local t = Chrome.Title(UIParent)
    t.Set("Good evening")
    T.eq(t.ruleL:GetWidth(), 200)
    T.eq(DUI.InstallerUI.SHOW_W, 900); T.eq(DUI.InstallerUI.SHOW_H, 625)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The bar animations that came after the last welcome (Welcome.BAR_STYLES):
-- an account that saw it (welcome = 3) gets one slide showing each of them
-- moving on a sample health bar, and where to pick one. Nothing to pick there.
local function sawProcs(opts)
    opts = opts or {}
    local DUI = stub.Load({ module = opts.frames ~= false, tooltip = true, procs = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "PRIEST", isPlayer = true } })
        DaylightUIDB = { version = "2.3.0", notesSeen = "2.3.0", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, welcome = opts.welcome or 3,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                             modules = { UnitFrames = { groupFrames = 20 }, Procs = { enabled = true } } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

T.test("welcome: an update shows each new bar animation moving in your accent, and where to pick one", function()
    local DUI = sawProcs()
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.2, 0.8, 0.4 })
    local before = DUI:Get("UnitFrames", "player.barFx.health.style")
    T.truthy(DUI.Welcome.Due(), "due after the update")
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown at login")
    T.eq(DUI.Welcome.Slide(), "barFx", "only the new slide")
    local page = DUI.Welcome.Page()
    local shown = DUI.Welcome.BarStyles()
    T.truthy(#shown >= 4, "Daybreak and the three pixel styles at least")
    T.eq(#page.cards, #shown, "a card for each one")
    for i, key in ipairs(shown) do
        local c = page.cards[i]
        T.eq(DUI.BarFx.StyleOf(c.sample.bars[1].bar), key, "each card's bar wears its own animation: " .. key)
        T.truthy(c.title:GetText() ~= nil and c.title:GetText() ~= "", "named")
        T.truthy(c.text:GetText() ~= nil and c.text:GetText() ~= "", "and a line about it")
        T.falsy(c:IsMouseEnabled(), "nothing to click")
        local lo = DUI.Style.FillColors(c.sample.bars[1].bar:GetStatusBarTexture())
        T.truthy(lo and math.abs(lo[1] - 0.2) < 0.01 and math.abs(lo[2] - 0.8) < 0.01, "filled with your accent: " .. key)
    end
    local frame = DUI.InstallerUI.Frame()
    T.truthy(frame.later:IsShown(), "a link to where they're picked")
    T.truthy(string.find(frame.later.text:GetText() or "", "Bars tab", 1, true), frame.later.text:GetText())
    press(frame.later)
    local Panel = DUI.OptionsPanel
    T.truthy(Panel.IsShown and Panel.IsShown() or DaylightUIOptions and DaylightUIOptions:IsShown(), "the link opens the options")
    T.eq(frame.next.text:GetText(), NEXT or "Next", "no pick needed, the border glow after it")
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "borderGlow")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running(), "done")
    T.eq(DUI:Get("UnitFrames", "player.barFx.health.style"), before, "nothing written")
    T.eq(DUI.DB.Root().welcome, DUI.Welcome.VERSION)
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: the bar animations come after Proc Alerts for an account that missed both", function()
    local DUI = sawProcs({ welcome = 2 })
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "procAlerts")
    press(DUI.Welcome.Page().picker.cards.on)
    T.eq(DUI.InstallerUI.Frame().next.text:GetText(), NEXT or "Next")
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "barFx")
    T.truthy(DUI.InstallerUI.Frame().back:IsShown(), "Back to Proc Alerts")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: with the unit frames switched off, no bar animations slide", function()
    local DUI = sawProcs({ frames = false })
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "borderGlow", "only the border glow is left")
    T.eq(#DUI.Welcome.Slides(3), 1)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: closing the bar animations early brings them back", function()
    local DUI = sawProcs()
    stub.RunTimers()
    closeWindow()
    T.truthy(DUI.Welcome.Due(), "asks again next login")
    DUI.Welcome.Show(3)
    T.eq(DUI.Welcome.Slide(), "barFx", "the bar animations again")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Due())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: the spell costs question starts off and picks through the draft", function()
    local DUI = stub.Load({ module = true, actionbars = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("barCosts")
    T.truthy(q, "the spell costs question")
    T.eq(q.look, "spellCosts")
    T.eq(I.Answer(q), "off", "off by default")
    -- Its drawing: both looks, the costs only on the first.
    local box = DUI.InstallerLooks.KINDS.spellCosts.box(UIParent)
    box.Refresh(460)
    T.truthy(box.frames.on and box.frames.off, "a strip of buttons for each look")
    T.truthy(#box.frames.on.costs > 0, "costs drawn on the first")
    T.eq(#box.frames.off.costs, 0, "none on the second")
    I.Pick(q, "on")
    T.eq(DUI:Get("ActionBars", "look.costs"), true)
    T.truthy(D.Picked("ActionBars", "look.costs"))
    D.Revert()
    T.eq(DUI:Get("ActionBars", "look.costs"), false, "closing the guide puts it back")
    T.falsy(tContains(DUI.Welcome.CHOICES, "spellCosts"), "no welcome slide: it stays off for everyone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The 2.4.2 page: an account that saw the bar animations (welcome = 4) gets one
-- page on the banner, a card each for XP orbs and missing buffs, each playing
-- its preview with a switch. The switches start as the settings are and are
-- written only at Done.
local PW = require("panelworld")
local function saw24(opts)
    opts = opts or {}
    local DUI = stub.Load({ module = true, tooltip = true, procs = true,
        infopanel = opts.infopanel ~= false, buffs = opts.buffs ~= false, before = function()
        if opts.infopanel ~= false then PW.world() end
        stub.SetUnits({ player = { name = "Me", class = "PRIEST", isPlayer = true, level = 20 } })
        local mods = { UnitFrames = { groupFrames = 20 }, Procs = { enabled = true } }
        for k, v in pairs(opts.mods or {}) do mods[k] = v end
        DaylightUIDB = { version = "2.4.1", notesSeen = "2.4.1", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, welcome = 4,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {}, modules = mods } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

local function cardOf(page, kind)
    for _, c in ipairs(page.cards) do if c.kind == kind then return c end end
end

-- Frames pass: timers and every shown OnUpdate.
local function frames(seconds)
    for _ = 1, math.floor(seconds * 30) do
        stub.RunTimers()
        stub.Advance(1 / 30)
        local f = EnumerateFrames()
        while f do
            local fn = rawget(f, "__scripts") and f.__scripts.OnUpdate
            if fn and f:IsVisible() then fn(f, 1 / 30) end
            f = EnumerateFrames(f)
        end
    end
end

T.test("welcome 2.4.2: one page with XP orbs and missing buffs, each switched from the window, written at Done", function()
    local DUI = saw24()
    T.truthy(DUI.Welcome.Due(), "due after the update")
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown at login")
    T.eq(DUI.Welcome.Slide(), "news25", "only the 2.4.2 page")
    local page = DUI.Welcome.Page()
    T.eq(#page.cards, 2, "a card each")
    local orbs, buffs = cardOf(page, "xpOrbs"), cardOf(page, "buffReminder")
    T.truthy(orbs and buffs)
    T.truthy(orbs.switch.on and buffs.switch.on, "both start on, as the settings are")
    T.truthy(orbs.text:GetText() ~= "" and buffs.text:GetText() ~= "", "each says what it does")
    T.falsy(string.find(orbs.text:GetText(), "mob", 1, true), "the orbs don't start at the mob, so it isn't promised")
    -- Off from the switch, and the buffs off by a click on the card itself.
    press(orbs.switch)
    T.falsy(orbs.switch.on, "the switch moves")
    press(buffs)
    T.falsy(buffs.switch.on, "a click on the card flips it too")
    T.eq(DUI:Get("InfoPanel", "xpGain"), true, "nothing written yet")
    T.eq(DUI:Get("Buffs", "settings.reminder.enabled"), true, "nothing written yet")
    -- Back on, and off again: the last pick wins.
    press(buffs.switch)
    press(buffs.switch)
    press(page.go)
    T.eq(DUI.Welcome.Slide(), "borderGlow", "on to the border glow")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running(), "the last one closes it")
    T.eq(DUI:Get("InfoPanel", "xpGain"), false, "XP orbs off")
    T.eq(DUI:Get("Buffs", "settings.reminder.enabled"), false, "missing buffs off")
    T.eq(DUI.DB.Root().welcome, DUI.Welcome.VERSION)
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome 2.4.2: a switch starts off when the player had turned it off, and on writes it back", function()
    local DUI = saw24({ mods = { InfoPanel = { xpGain = false }, Buffs = { settings = { reminder = { enabled = false } } } } })
    stub.RunTimers()
    local page = DUI.Welcome.Page()
    local orbs, buffs = cardOf(page, "xpOrbs"), cardOf(page, "buffReminder")
    T.falsy(orbs.switch.on, "orbs start off")
    T.falsy(buffs.switch.on, "missing buffs start off")
    T.truthy(orbs.demo:GetAlpha() < 1, "a preview switched off is dimmed")
    -- Closing early writes nothing and asks again.
    press(orbs.switch)
    closeWindow()
    T.eq(DUI:Get("InfoPanel", "xpGain"), false, "the X writes nothing")
    T.truthy(DUI.Welcome.Due(), "asks again next login")
    SlashCmdList.DAYLIGHTUI("whatsnew")
    T.eq(DUI.Welcome.Slide(), "latencyZone", "/dui whatsnew opens the newest slide")
    T.eq(#DUI.Welcome.Slides(DUI.Welcome.VERSION - 1), 1)
    closeWindow()
    DUI.Welcome.Show(4)
    T.eq(DUI.Welcome.Slide(), "news25", "the 2.4.2 page for a player who missed it")
    page = DUI.Welcome.Page()
    T.falsy(cardOf(page, "xpOrbs").switch.on, "a new run starts from the settings again")
    press(cardOf(page, "xpOrbs").switch)
    toEnd(DUI)
    T.eq(DUI:Get("InfoPanel", "xpGain"), true, "on is written")
    T.eq(DUI:Get("Buffs", "settings.reminder.enabled"), false, "the one left alone stays off")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome 2.4.2: with Buffs switched off, the XP orbs card stands alone in the middle", function()
    local DUI = saw24({ buffs = false })
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "news25")
    local page = DUI.Welcome.Page()
    T.eq(#page.cards, 1)
    T.eq(page.cards[1].kind, "xpOrbs")
    local _, _, _, x = page.cards[1]:GetPoint(1)
    T.truthy(math.abs(x + page.cards[1]:GetWidth() / 2 - page:GetWidth() / 2) < 1, "centered")
    DUI.Welcome.Next()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome 2.4.2: with neither module, nothing is due", function()
    local DUI = saw24({ buffs = false, infopanel = false })
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "borderGlow", "no 2.4.2 page, only the border glow, instant casts, NPC icons and the latency zone")
    T.eq(#DUI.Welcome.Slides(4), 4)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome 2.4.2: the XP orbs card plays orbs into its own bar, never the real one, and stops when hidden", function()
    local DUI = saw24()
    stub.RunTimers()
    local O = stub.infopanel.XPOrbs
    local box = cardOf(DUI.Welcome.Page(), "xpOrbs").preview
    local owed = O.owed
    local before = box.value
    T.truthy(box.ticker ~= nil, "a ticker plays it while shown")
    box.Fire()
    local mine
    for _, b in ipairs(O.bursts) do if b.layer == box.layer then mine = b end end
    T.truthy(mine, "a burst on the card's own layer")
    T.eq(mine.orbs[1].halo:GetParent(), box.layer, "its orbs draw in the card, at the card's scale")
    -- A real burst ending (the bar hidden) leaves the preview flying.
    O.Drop()
    local still = false
    for _, b in ipairs(O.bursts) do if b == mine then still = true end end
    T.truthy(still, "the real bar's drop leaves the preview's burst")
    frames(3)
    T.truthy(box.value > before, "the fill stepped up as the orbs landed")
    T.eq(O.owed, owed, "the real bar owes nothing for it")
    -- Hidden: its bursts end at once and the ticker stops.
    box.Fire()
    local ticker = box.ticker
    DUI.Welcome.Next()
    T.falsy(box:IsVisible())
    T.truthy(ticker.cancelled, "the ticker is cancelled")
    O.Step(1 / 30)
    for _, b in ipairs(O.bursts) do T.truthy(b.layer ~= box.layer, "no burst left for a hidden preview") end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome 2.4.2: the missing buffs card shows the real sample icons, rising in, nothing clickable", function()
    local DUI = saw24()
    stub.RunTimers()
    local box = cardOf(DUI.Welcome.Page(), "buffReminder").preview
    local Row, Reminder = stub.buffs.ReminderRow, stub.buffs.Reminder
    T.eq(#box.tiles, #stub.buffs.ReminderData.SAMPLE, "a tile per sample buff")
    frames(2)
    for _, t in ipairs(box.tiles) do
        T.truthy(t:IsVisible(), "shown")
        T.truthy(t:GetAlpha() > 0.99, "risen in")
        T.truthy(t.icon:GetTexture() ~= nil, "its icon")
        T.falsy(Row.Clickable(t.entry), "nothing to click")
    end
    T.eq(box.tiles[1].count:GetText(), "3/5", "the count a giver sees")
    T.eq(#Row.tiles, 0, "the row above you is untouched")
    -- A middle-click hides nothing.
    box.tiles[2]:GetScript("OnMouseUp")(box.tiles[2], "MiddleButton")
    T.falsy(next(Reminder.hidden), "no buff hidden by the preview")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: XP orbs and missing buffs are asked in Make it mine, through the draft", function()
    local DUI = stub.Load({ module = true, infopanel = true, buffs = true, before = PW.world })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    for _, spec in ipairs({ { "xpOrbs", "InfoPanel", "xpGain" }, { "buffReminder", "Buffs", "settings.reminder.enabled" } }) do
        local q = I.QuestionById(spec[1])
        T.truthy(q, "asked: " .. spec[1])
        T.eq(q.look, spec[1])
        T.eq(I.Answer(q), "on", "on by default")
        local box = DUI.InstallerLooks.KINDS[spec[1]].box(UIParent)
        box.Refresh(460)
        T.truthy(box.frames.on and box.frames.off, "a drawing for each")
        T.truthy(box.frames.on.art ~= nil, "the On one draws the preview")
        I.Pick(q, "off")
        T.eq(DUI:Get(spec[2], spec[3]), false)
        T.truthy(D.Picked(spec[2], spec[3]))
    end
    D.Revert()
    T.eq(DUI:Get("InfoPanel", "xpGain"), true, "closing the guide puts it back")
    T.eq(DUI:Get("Buffs", "settings.reminder.enabled"), true, "closing the guide puts it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- 2.7.0: the border glow, off for everyone until picked. An account that saw
-- the 2.4.2 page (welcome = 5) gets only its slide.
local function saw25(general)
    local DUI = stub.Load({ module = true, tooltip = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "PRIEST", isPlayer = true, level = 20 } })
        DaylightUIDB = { version = "2.6.4", notesSeen = "2.6.4", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, welcome = 5,
                         profileData = { ["DPS/Tank"] = { general = general or {}, positions = {},
                             modules = { UnitFrames = { groupFrames = 20 } } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

T.test("welcome 2.7.0: a returning player is asked about the border glow, both drawn, Soft written at Finish", function()
    local DUI = saw25()
    T.eq(DUI:Get("general", "glow"), "off", "off until picked")
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown at login")
    T.eq(DUI.Welcome.Slide(), "borderGlow", "no news, nothing seen before")
    T.eq(#DUI.Welcome.Slides(5), 4, "then instant casts, NPC icons and the latency zone")
    local picker = DUI.Welcome.Page().picker
    local S = DUI.Style
    local soft = S.GetShell(picker.box.frames.soft.art)
    local off = S.GetShell(picker.box.frames.off.art)
    T.truthy(soft.glow and soft.glow.wide.TOP:IsShown(), "the Soft card's frame glows")
    T.falsy(off.glow and off.glow.on, "the Off card's doesn't")
    T.truthy(off.shadow.TOP:IsShown(), "it keeps its shadow")
    T.truthy(picker.cards.soft.tag and picker.cards.soft.tag:IsShown(), "Soft wears the New tag")
    T.falsy(nextShown(DUI), "Next waits for a pick")
    press(picker.cards.soft)
    T.eq(DUI:Get("general", "glow"), "off", "not written yet")
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "instantCasts", "instant casts after it")
    toEnd(DUI)
    T.falsy(DUI.Welcome.Running(), "done")
    T.eq(DUI:Get("general", "glow"), "soft", "Soft is written")
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome 2.7.0: Off writes nothing, closing early writes nothing and asks again", function()
    local DUI = saw25()
    stub.RunTimers()
    press(DUI.Welcome.Page().picker.cards.soft)
    closeWindow()
    T.eq(DUI:Get("general", "glow"), "off", "the X writes nothing")
    T.truthy(DUI.Welcome.Due(), "asks again next login")
    DUI.Welcome.Show(5)
    toEnd(DUI)
    T.eq(DUI:Get("general", "glow"), "off")
    stub.FireEvent("PLAYER_LOGOUT")
    local p = DaylightUIDB.profileData["DPS/Tank"]
    T.isnil(p.general.glow, "nothing saved")
    T.falsy(DUI.Welcome.Due())
end)

T.test("welcome 2.7.0: Soft leaves a style already picked alone", function()
    local DUI = saw25({ glow = "neon" })
    stub.RunTimers()
    press(DUI.Welcome.Page().picker.cards.soft)
    DUI.Welcome.Next()
    T.eq(DUI:Get("general", "glow"), "neon", "Neon kept")
end)

T.test("guide: the border glow question picks through the draft", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("borderGlow")
    T.truthy(q, "the border glow question, in Make it mine")
    T.eq(I.Answer(q), "off", "off to start")
    I.Pick(q, "soft")
    T.eq(DUI:Get("general", "glow"), "soft")
    T.truthy(D.Picked("general", "glow"))
    D.Revert()
    T.eq(DUI:Get("general", "glow"), "off", "closing the guide puts it back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- 2.8: instant casts on your cast bar, off for everyone until picked. An
-- account that saw 2.7's welcome is asked once; a new player in Make it mine.
local function saw27()
    local DUI = stub.Load({ module = true, tooltip = true, procs = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "MAGE", isPlayer = true } })
        DaylightUIDB = { version = "2.7", notesSeen = "2.7", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, welcome = 6,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                             modules = { UnitFrames = { groupFrames = 20 }, Procs = { enabled = true } } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

T.test("welcome: after 2.7's welcome only the instant casts slide shows, and Show them switches it on", function()
    local DUI = saw27()
    T.eq(DUI:Get("UnitFrames", "casts.instant"), false, "off until picked")
    T.truthy(DUI.Welcome.Due(), "due after the update")
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown at login")
    T.eq(DUI.Welcome.Slide(), "instantCasts", "no news, only what's new since")
    T.eq(#DUI.Welcome.Slides(6), 3, "then NPC icons and the latency zone")
    local box = DUI.Welcome.Page().picker.box
    T.truthy(box.bars and box.bars.on, "your cast bar drawn in the On look")
    T.eq(box.bars.on.bar.__timer and box.bars.on.bar.__timer[3], Enum.StatusBarTimerDirection.RemainingTime,
        "playing an instant: full, then emptying")
    -- The fake game runs every timer at once, so the preview's end has come:
    -- play one more, as the card's ticker does in play.
    DUI:GetModule("UnitFrames").ns.CastBar.PlayInstant(box.bars.on, true)
    local d = DUI.Motion.Driver()
    for _ = 1, 12 do if d then stub.RunOnUpdate(d, 1 / 60) end end
    T.truthy(box.bars.on:IsVisible(), "the bar shows while it plays")
    T.truthy(box.bars.on:GetAlpha() > 0.5, "faded in: " .. tostring(box.bars.on:GetAlpha()))
    T.eq(#(box.bars.on.tickLines or {}) == 0 or not box.bars.on.tickLines[1]:IsShown(), true, "no channel ticks on it")
    -- Closing early writes nothing and asks again.
    press(DUI.Welcome.Page().picker.cards.on)
    closeWindow()
    T.eq(DUI:Get("UnitFrames", "casts.instant"), false, "nothing written before Finish")
    T.truthy(DUI.Welcome.Due(), "asks again next login")
    DUI.Welcome.Show(6)
    T.eq(DUI.Welcome.Slide(), "instantCasts")
    press(DUI.Welcome.Page().picker.cards.on)
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "npcIcons", "NPC icons after it")
    press(DUI.Welcome.Page().picker.cards.off)
    DUI.Welcome.Next()
    T.eq(DUI.Welcome.Slide(), "latencyZone", "then the latency zone")
    press(DUI.Welcome.Page().picker.cards.off)
    DUI.Welcome.Next()
    T.falsy(DUI.Welcome.Running(), "done")
    T.eq(DUI:Get("UnitFrames", "casts.instant"), true, "Show them switches it on")
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("guide: Make it mine asks about instant casts, Quick setup doesn't", function()
    local DUI = stub.Load({ module = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "ROGUE", isPlayer = true } })
    end })
    stub.RunTimers()
    local I, D = DUI.Installer, DUI.InstallerDraft
    if not I.flow then I.Show() end
    I.Start("tour")
    local q = I.QuestionById("instantCasts")
    T.truthy(q, "the instant casts question")
    T.eq(q.part, "Frames", "with the cast bar")
    T.eq(I.Answer(q), "off", "a new player starts with it off")
    I.Pick(q, "on")
    T.eq(DUI:Get("UnitFrames", "casts.instant"), true)
    T.truthy(D.Picked("UnitFrames", "casts.instant"))
    D.Revert()
    T.eq(DUI:Get("UnitFrames", "casts.instant"), false, "closing the guide puts it back")
    I.Start("quick", "DPS/Tank")
    T.isnil(I.QuestionById("instantCasts"), "Quick setup leaves it off without asking")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- 2.8 put creature icons on NPC portraits; profiles from before keep NPC faces.
-- An account that saw 2.8's welcome is asked once, but only where the icons
-- fit: a frame showing class icons in Daylight UI's or a Jiberish style, and
-- no frame showing 2D or 3D faces.
local function saw28(uf)
    local DUI = stub.Load({ module = true, tooltip = true, procs = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "MAGE", isPlayer = true } })
        local mods = { groupFrames = 99, portraits = { npc = false } }
        for k, v in pairs(uf or {}) do mods[k] = v end
        DaylightUIDB = { version = "2.8", notesSeen = "2.8", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, welcome = 7,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                             modules = { UnitFrames = mods, Procs = { enabled = true } } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

T.test("welcome: after 2.8's welcome, class icon users are asked about NPC icons; Show them turns them on", function()
    local DUI = saw28()
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), false, "faces until picked")
    T.truthy(DUI.Welcome.Due(), "due after the update")
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown at login")
    T.eq(DUI.Welcome.Slide(), "npcIcons", "only what's new since")
    T.eq(#DUI.Welcome.Slides(7), 2, "then the latency zone")
    local box = DUI.Welcome.Page().picker.box
    T.truthy(box.frames and box.frames.on and box.frames.off, "both looks drawn")
    -- Closing early writes nothing and asks again.
    press(DUI.Welcome.Page().picker.cards.on)
    closeWindow()
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), false, "nothing written before Finish")
    T.truthy(DUI.Welcome.Due(), "asks again next login")
    DUI.Welcome.Show(7)
    press(DUI.Welcome.Page().picker.cards.on)
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.off)
    DUI.Welcome.Next()
    T.falsy(DUI.Welcome.Running(), "done")
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), true, "NPC icons on")
    T.eq(DUI:Get("UnitFrames", "portraits.npcLook"), "daylight")
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: Keep faces leaves NPC portraits off", function()
    local DUI = saw28()
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "npcIcons")
    press(DUI.Welcome.Page().picker.cards.off)
    DUI.Welcome.Next()
    press(DUI.Welcome.Page().picker.cards.off)
    DUI.Welcome.Next()
    T.falsy(DUI.Welcome.Running())
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), false)
    T.falsy(DUI.Welcome.Due())
end)

T.test("welcome: a Jiberish icon style is asked about NPC icons too", function()
    local DUI = saw28({ portraits = { npc = false, icons = "fabledrealm" } })
    T.truthy(DUI.Welcome.Due())
    T.eq(DUI.Welcome.Slides(7)[1], "npcIcons")
end)

T.test("welcome: no NPC icons question with 2D or 3D faces, Classic icons, or icons already on", function()
    local cases = {
        { "a 2D target", { target = { portrait = "2d" } } },
        { "a 3D focus", { focus = { portrait = "3d" } } },
        { "Classic icons", { portraits = { npc = false, icons = "game" } } },
        { "a plugin's icons", { portraits = { npc = false, icons = "ChibiPortraits:chibi" } } },
        { "NPC icons already on", { portraits = { npc = true } } },
        { "class icons only where no NPC shows up", { target = { portrait = "none" }, focus = { portrait = "none" } } },
    }
    for _, c in ipairs(cases) do
        local DUI = saw28(c[2])
        local list = DUI.Welcome.Slides(7)
        T.eq(#list, 1, c[1] .. ": not asked")
        T.eq(list[1], "latencyZone", c[1] .. ": only the latency zone, which came after")
    end
end)

T.test("welcome: a new profile in 2.8's style has NPC icons on and is never asked", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    T.eq(DUI:Get("UnitFrames", "portraits.npc"), true)
    T.falsy(DUI.Welcome.Running())
end)

-- 2.8.4: the latency zone on your cast bar, off for everyone until picked. An
-- account that saw 2.8.1's welcome (8) is asked once, while its unit frames
-- and cast bar are on.
local function saw281(opts)
    opts = opts or {}
    local DUI = stub.Load({ module = opts.frames ~= false, tooltip = true, procs = true, before = function()
        stub.SetUnits({ player = { name = "Me", class = "MAGE", isPlayer = true } })
        local uf = { groupFrames = 99 }
        for k, v in pairs(opts.uf or {}) do uf[k] = v end
        DaylightUIDB = { version = "2.8.1", notesSeen = "2.8.1", installerSeen = true, barFxAsked = true,
                         portraitLookAsked = true, welcome = 8,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                             modules = { UnitFrames = uf, Procs = { enabled = true } } } } }
    end })
    DUI.Installer.Mark("installed")
    DUI.Installer.MarkSeen()
    stub.Dismiss()
    return DUI
end

T.test("welcome: after 2.8.1's welcome only the latency zone slide shows, both bars drawn, Show it switches it on", function()
    local DUI = saw281()
    T.eq(DUI:Get("UnitFrames", "casts.latency"), false, "off until picked")
    T.truthy(DUI.Welcome.Due(), "due after the update")
    stub.RunTimers()
    T.truthy(DUI.Welcome.Running(), "shown at login")
    T.eq(DUI.Welcome.Slide(), "latencyZone", "no news, only what's new since")
    T.eq(#DUI.Welcome.Slides(8), 1)
    local picker = DUI.Welcome.Page().picker
    T.truthy(picker.cards.on.tag and picker.cards.on.tag:IsShown(), "Show it wears the New tag")
    local box = picker.box
    local CB = DUI:GetModule("UnitFrames").ns.CastBar
    local on, off = box.bars.on, box.bars.off
    T.truthy(on and off, "a cast bar in each look")
    T.truthy(on.lagZone and on.lagZone:IsShown(), "the On bar is tinted at its end")
    T.near(on.lagZone:GetValue(), CB.LAG_SAMPLE, 1e-6)
    T.eq(on.lagZone:GetReverseFill(), true, "at the end the fill reaches last")
    T.falsy(off.lagZone and off.lagZone:IsShown(), "the Off bar isn't")
    T.eq(on.bar.__timer and on.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime, "a cast filling up")
    T.eq(off.bar.__timer and off.bar.__timer[3], Enum.StatusBarTimerDirection.ElapsedTime)
    -- The card's ticker plays it again; the zone stays.
    CB.PlayCast(on, CB.LAG_SAMPLE)
    T.truthy(on.lagZone:IsShown())
    -- Closing early writes nothing and asks again.
    press(picker.cards.on)
    closeWindow()
    T.eq(DUI:Get("UnitFrames", "casts.latency"), false, "nothing written before Finish")
    T.truthy(DUI.Welcome.Due(), "asks again next login")
    SlashCmdList.DAYLIGHTUI("whatsnew")
    T.eq(DUI.Welcome.Slide(), "latencyZone", "/dui whatsnew opens it")
    press(DUI.Welcome.Page().picker.cards.on)
    DUI.Welcome.Next()
    T.falsy(DUI.Welcome.Running(), "done")
    T.eq(DUI:Get("UnitFrames", "casts.latency"), true, "Show it switches it on")
    T.eq(DUI.DB.Root().welcome, DUI.Welcome.VERSION)
    T.falsy(DUI.Welcome.Due(), "once per account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("welcome: Leave it off keeps the latency zone off", function()
    local DUI = saw281()
    stub.RunTimers()
    T.eq(DUI.Welcome.Slide(), "latencyZone")
    T.falsy(nextShown(DUI), "Next waits for a pick")
    press(DUI.Welcome.Page().picker.cards.off)
    DUI.Welcome.Next()
    T.falsy(DUI.Welcome.Running())
    T.eq(DUI:Get("UnitFrames", "casts.latency"), false)
    T.falsy(DUI.Welcome.Due())
end)

T.test("welcome: no latency zone question with your cast bar or the unit frames off", function()
    for _, c in ipairs({
        { "your cast bar off", { uf = { playerCastbar = { enabled = false } } } },
        { "the unit frames off", { frames = false } },
    }) do
        local DUI = saw281(c[2])
        T.eq(#DUI.Welcome.Slides(8), 0, c[1] .. ": not asked")
        T.falsy(DUI.Welcome.Due(), c[1] .. ": nothing due")
        stub.RunTimers()
        T.falsy(DUI.Welcome.Running(), c[1] .. ": not shown")
        T.eq(DUI.DB.Root().welcome, DUI.Welcome.VERSION, c[1] .. ": marked seen")
    end
end)

T.test("welcome: a new account is never asked about the latency zone", function()
    local DUI = stub.Load({ module = true })
    stub.RunTimers()
    T.eq(DUI:Get("UnitFrames", "casts.latency"), false, "off as shipped")
    T.falsy(DUI.Welcome.Running())
    T.falsy(DUI.Welcome.Due())
end)
