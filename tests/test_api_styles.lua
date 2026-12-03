local stub = require("stub")

-- DaylightUI.API: looks other addons add for players to pick in General
-- (shell styles, window motions, accents, sound sets).

local function settle()
    stub.RunTimers()
    stub.RunTimers()
end

local function chatWith(word)
    local n = 0
    for _, m in ipairs(stub.chat) do if string.find(m, word, 1, true) then n = n + 1 end end
    return n
end

-- ---------------------------------------------------------------------
-- Shell styles
-- ---------------------------------------------------------------------

local function hardStyle(DUI, calls, extra)
    local spec = { label = "Hard", hide = { "border", "band" }, layout = function(layer, look)
        calls[#calls + 1] = { layer = layer, look = look, px = look.borderPx }
        layer.edge = layer.edge or layer:CreateTexture()
    end }
    for k, v in pairs(extra or {}) do spec[k] = v end
    return DUI.API.For("Neon").AddShellStyle("hard", spec)
end

T.test("api shell: a picked style hides Daylight UI's border and band and draws on every shell, again on a change", function()
    local DUI = stub.Load()
    local calls = {}
    T.truthy(hardStyle(DUI, calls))
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 40)
    local s = DUI.Style.Shell(f, {})
    T.truthy(s.border.TOP:IsShown(), "Daylight's own while it isn't picked")
    T.eq(#calls, 0)
    DUI:Set("general", "shellStyle", "Neon:hard")
    settle()
    T.falsy(s.border.TOP:IsShown(), "the outline is the style's")
    T.falsy(s.band.TOP:IsShown() and DUI.Style.IsHeavy(s), "so is the band")
    T.truthy(s.shadow.TOP:IsShown(), "the shadow it didn't take stays")
    local mine
    for _, c in ipairs(calls) do if c.layer:GetParent() == s then mine = c end end
    T.truthy(mine, "its layout ran on the shell")
    T.truthy(mine.layer:IsShown())
    T.eq(mine.look.frame, f, "told which frame")
    T.eq(type(mine.look.border[4]), "number", "and the player's border color")
    local px = mine.px
    DUI:Set("general", "borderPx", 9)
    settle()
    local last
    for _, c in ipairs(calls) do if c.layer:GetParent() == s then last = c end end
    T.truthy(last.px > px, "laid out again with the new thickness")
    DUI:Set("general", "shellStyle", "daylight")
    settle()
    T.truthy(s.border.TOP:IsShown(), "Daylight's outline is back")
    T.falsy(mine.layer:IsShown(), "and the style's layer gone")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api shell: no style, no row and nothing drawn differently (an existing profile)", function()
    local DUI = stub.Load()
    T.eq(#DUI.Style.SHELL_STYLE_ORDER, 1, "only Daylight")
    T.eq(DUI:Get("general", "shellStyle"), "daylight", "a profile that never picked one draws Daylight")
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(100, 30)
    local s = DUI.Style.Shell(f, {})
    T.truthy(s.border.TOP:IsShown())
    T.isnil(s.styleLayer, "no layer made")
end)

T.test("api shell: a style whose addon is gone draws Daylight and keeps the pick", function()
    local DUI = stub.Load()
    DUI:Set("general", "shellStyle", "Gone:hard")
    settle()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(100, 30)
    local s = DUI.Style.Shell(f, {})
    T.truthy(s.border.TOP:IsShown(), "drawn as Daylight")
    T.eq(DUI:Get("general", "shellStyle"), "Gone:hard", "the saved pick is never rewritten")
end)

T.test("api shell: a style that errors is said once and Daylight is drawn from then on", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").AddShellStyle("bad", { label = "Bad", hide = { "border" },
        layout = function() error("boom-shell") end })
    DUI:Set("general", "shellStyle", "Neon:bad")
    settle()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(100, 30)
    local s = DUI.Style.Shell(f, {})
    settle()
    DUI.Style.LayoutShell(s)
    T.truthy(s.border.TOP:IsShown(), "Daylight's outline")
    T.eq(chatWith("shell style stopped working"), 1, "one chat line")
    T.truthy(#stub.errors >= 1 and string.find(stub.errors[1], "Neon", 1, true), "the error names the addon")
end)

T.test("api shell: small icons' lean shells keep Daylight's edge unless the style asks for them", function()
    local DUI = stub.Load()
    local calls = {}
    hardStyle(DUI, calls)
    DUI:Set("general", "shellStyle", "Neon:hard")
    settle()
    local icon = CreateFrame("Frame", nil, UIParent)
    icon:SetSize(24, 24)
    local s = DUI.Style.Shell(icon, { lean = true })
    T.truthy(s.border.TOP:IsShown(), "a lean shell isn't the style's")
    hardStyle(DUI, calls, { lean = true })
    DUI.Style.LayoutShell(s)
    T.falsy(s.border.TOP:IsShown(), "unless it says lean = true")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api shell: a bad piece name or no layout is refused with a chat line", function()
    local DUI = stub.Load()
    local me = DUI.API.For("Neon")
    T.eq(me.AddShellStyle("x", { label = "X" }), false)
    T.truthy(me.AddShellStyle("y", { label = "Y", hide = { "border", "sparkles" }, layout = function() end }))
    T.eq(chatWith("sparkles"), 1)
    local keys = {}
    for _, st in ipairs(DUI.API.ShellStyles()) do keys[#keys + 1] = st.key end
    T.deq(keys, { "daylight", "Neon:y" })
end)

-- ---------------------------------------------------------------------
-- Window motions
-- ---------------------------------------------------------------------

local function frames(n)
    for _ = 1, n or 1 do
        stub.RunTimers()
        local d = DaylightUI.Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end

local function swoop(DUI, log)
    return DUI.API.For("Neon").AddWindowMotion("swoop", { label = "Swoop",
        open = function(m, t) log[#log + 1] = { "open", t }; m:Alpha(t); m:Offset(-40 * (1 - t), 0) end,
        close = function(m, t) log[#log + 1] = { "close", t }; m:Alpha(1 - t); m:Offset(0, -20 * t) end })
end

T.test("api motion: a picked motion opens and closes a window, ending at its spot, and Escape still closes it", function()
    local DUI = stub.Load()
    local log = {}
    T.truthy(swoop(DUI, log))
    DUI:Set("general", "windowMotion", "Neon:swoop")
    local f = DUI.Win.New({ name = "TestMotionWindow" })
    local _, _, _, x0, y0 = f:GetPoint(1)
    DUI.Win.Open(f)
    T.truthy(f:IsShown())
    frames(20)
    T.truthy(#log > 2, "the motion ran each frame")
    T.eq(log[1][1], "open")
    T.eq(log[#log][2], 1, "and ran to its end")
    T.near(f:GetAlpha(), 1, 0.001)
    local _, _, _, x1, y1 = f:GetPoint(1)
    T.near(x1, x0, 0.01, "back at its own spot"); T.near(y1, y0, 0.01)
    -- Escape: the game hides the stand-in.
    f.escapeStandIn:Hide()
    frames(20)
    T.falsy(f:IsShown(), "closed")
    T.eq(log[#log][1], "close")
    T.near(f:GetAlpha(), 1, 0.001, "reset for next time")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api motion: motion off snaps, and Glide is unchanged with no motion picked", function()
    local DUI = stub.Load()
    local log = {}
    swoop(DUI, log)
    DUI:Set("general", "windowMotion", "Neon:swoop")
    DUI:Set("general", "motion", false)
    local f = DUI.Win.New({ name = "TestMotionOff" })
    DUI.Win.Open(f)
    T.truthy(f:IsShown()); T.near(f:GetAlpha(), 1, 0.001)
    T.eq(#log, 0, "the motion never runs with motion off")
    T.eq(DUI:Get("general", "windowMotion"), "Neon:swoop", "the pick is kept")
    local g = stub.Load()
    T.eq(g:Get("general", "windowMotion"), "glide", "an existing profile glides as before")
    T.eq(#g.Motion.WINDOW_MOTION_ORDER, 1)
end)

T.test("api motion: reopened mid-close it opens again from where it was", function()
    local DUI = stub.Load()
    local log = {}
    swoop(DUI, log)
    DUI:Set("general", "windowMotion", "Neon:swoop")
    local f = DUI.Win.New({ name = "TestMotionReopen" })
    DUI.Win.Open(f); frames(20)
    DUI.Win.Close(f); frames(3)
    DUI.Win.Open(f)
    local first
    for i = #log, 1, -1 do if log[i][1] == "open" then first = log[i] end if log[i][1] == "close" then break end end
    T.truthy(first and first[2] > 0, "starts part way, not from nothing")
    frames(20)
    T.truthy(f:IsShown()); T.near(f:GetAlpha(), 1, 0.001)
end)

T.test("api motion: a window that only fades takes the motion's alpha but never moves", function()
    local DUI = stub.Load()
    local log = {}
    swoop(DUI, log)
    DUI:Set("general", "windowMotion", "Neon:swoop")
    local f = CreateFrame("Frame", "TestFadeOnly", UIParent)
    f:SetSize(100, 100)
    f:SetPoint("CENTER", UIParent, "CENTER", 10, 20)
    f:Hide()
    DUI.Motion.Window(f)
    f:Show()
    frames(3)
    local _, _, _, x, y = f:GetPoint(1)
    T.eq(x, 10); T.eq(y, 20)
    T.truthy(#log > 0, "the motion shapes its fade")
    frames(20)
    T.near(f:GetAlpha(), 1, 0.001)
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api motion: a motion that errors is said once and windows glide after", function()
    local DUI = stub.Load()
    DUI.API.For("Neon").AddWindowMotion("bad", { label = "Bad", open = function() error("boom-motion") end })
    DUI:Set("general", "windowMotion", "Neon:bad")
    local f = DUI.Win.New({ name = "TestMotionBad" })
    DUI.Win.Open(f); frames(20)
    T.truthy(f:IsShown()); T.near(f:GetAlpha(), 1, 0.001, "still opens fully")
    DUI.Win.Close(f); frames(20)
    DUI.Win.Open(f); frames(20)
    T.eq(chatWith("window motion stopped working"), 1)
    T.isnil(DUI.Motion.PickedWindowMotion(), "Glide from then on")
end)

-- ---------------------------------------------------------------------
-- Accents
-- ---------------------------------------------------------------------

T.test("api accent: a plugin's gradient accent paints like the custom one, and a gone one reads as the default", function()
    local DUI = stub.Load()
    local S = DUI.Style
    T.truthy(DUI.API.For("Neon").AddAccent("synth", { label = "Synth", stops = { { 1, 0, 0.8 }, { 0, 0.9, 1 } } }))
    local keys = {}
    for _, a in ipairs(DUI.API.Accents()) do keys[#keys + 1] = a.key end
    T.eq(keys[#keys], "Neon:synth", "listed after Daylight UI's")
    T.truthy(string.find(S.ACCENTS["Neon:synth"], "Neon", 1, true), "the menu names the addon")
    DUI:Set("general", "accent", "Neon:synth")
    settle()
    T.eq(S.AccentSweep(), "custom", "drawn as a gradient")
    T.rgb({ S.AccentAt(0) }, { 1, 0, 0.8 }, "starts at its first color")
    T.rgb({ S.AccentAt(1) }, { 0, 0.9, 1 }, "ends at its last")
    local text, colored = S.AccentText("Hi")
    T.truthy(colored and string.find(text, "|cffff00", 1, true), "text runs along it")
    T.rgb({ S.Accent() }, { 0.5, 0.45, 0.9 }, "its middle for text and small icons")
    DUI:Set("general", "accent", "Gone:x")
    settle()
    local d = stub.Load()
    d:Set("general", "accent", "classGradient")
    local want = { d.Style.Accent() }
    DUI = stub.Load()
    DUI:Set("general", "accent", "Gone:x")
    T.rgb({ DUI.Style.Accent() }, want, "an accent whose addon is gone is the default one")
    T.eq(DUI:Get("general", "accent"), "Gone:x", "and the pick is kept")
end)

T.test("api accent: one color is a plain accent; changing it repaints once, after the fight", function()
    local DUI = stub.Load()
    local me = DUI.API.For("Neon")
    me.AddAccent("mint", { label = "Mint", stops = { { 0.2, 1, 0.6 } } })
    DUI:Set("general", "accent", "Neon:mint")
    settle()
    T.isnil(DUI.Style.AccentSweep(), "a single color")
    T.rgb({ DUI.Style.Accent() }, { 0.2, 1, 0.6 })
    local repaints = 0
    DUI.On("RepaintCore", function() repaints = repaints + 1 end)
    stub.EnterCombat()
    me.AddAccent("mint", { label = "Mint", stops = { { 1, 1, 0 } } })
    settle()
    T.eq(repaints, 0, "not in a fight")
    stub.LeaveCombat()
    settle()
    T.eq(repaints, 1, "once after it")
    T.rgb({ DUI.Style.Accent() }, { 1, 1, 0 })
    T.eq(me.AddAccent("bad", { label = "Bad", stops = {} }), false)
end)

-- ---------------------------------------------------------------------
-- Sound sets
-- ---------------------------------------------------------------------

local function soundLogin()
    local played = {}
    local DUI = stub.Load({ before = function()
        _G.PlaySoundFile = function(file, channel) played[#played + 1] = file end
        _G.MuteSoundFile = function() end
        _G.UnmuteSoundFile = function() end
    end })
    settle()
    return DUI, played
end

T.test("api sound: a picked set plays its own sounds, and Daylight UI's for one it lacks", function()
    local DUI, played = soundLogin()
    T.truthy(DUI.API.For("Neon").AddSoundSet("synth", { label = "Synth",
        sounds = { open = "Interface/AddOns/Neon/open.ogg", click = 567890 } }))
    DUI:Set("general", "soundKinds.windows", "Neon:synth")
    DUI:Set("general", "soundKinds.clicks", "Neon:synth")
    stub.Advance(1)   -- past the login's own open sound (a sound plays at most once per Sound.GAP)
    DUI.Sound.Play("open")
    T.eq(played[#played], "Interface/AddOns/Neon/open.ogg", "its open sound")
    stub.Advance(1)
    DUI.Sound.Play("click")
    T.eq(played[#played], 567890, "a file id works too")
    stub.Advance(1)
    DUI.Sound.Play("close")
    T.eq(played[#played], DUI.Sound.FILES.close, "a sound it has none for is Daylight UI's")
    T.eq(DUI.Sound.Mode("open"), "soft", "the game's own stay muted, as with Soft")
    local values, order = nil, nil
    for _, s in ipairs(DUI.API.SoundSets()) do values = s end
    T.eq(values.key, "Neon:synth")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("api sound: a shared-media sound that isn't there plays Daylight UI's; no set picked changes nothing", function()
    local DUI, played = soundLogin()
    DUI.API.For("Neon").AddSoundSet("lsm", { label = "Shared", sounds = { open = "lsm:Nowhere" } })
    stub.Advance(1)
    DUI.Sound.Play("open")
    T.eq(played[#played], DUI.Sound.FILES.open, "Soft as before while no set is picked")
    stub.Advance(1)
    DUI:Set("general", "soundKinds.windows", "Neon:lsm")
    local before = #played
    DUI.Sound.Play("open")
    T.eq(#played, before + 1, "one sound, not two")
    T.eq(played[#played], DUI.Sound.FILES.open, "the soft one when shared media has no such sound")
    T.eq(DUI.API.For("Neon").AddSoundSet("bad", { label = "Bad" }), false)
end)
