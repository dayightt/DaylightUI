local stub = require("stub")
local BW = require("bossworld")

-- Boss warnings (BossWarnings.lua): the game's sentences on Daylight UI's panel.

local W
local function login(opts)
    opts = opts or {}
    stub.Load({ game = opts.game or "retail", before = function()
        BW.Install(opts.world)
        _G.GetPlayerInfoByGUID = function() return stub.Secret("Mage"), stub.Secret("MAGE") end
    end })
    stub.RunTimers()
    W = DaylightUI.BossWarnings
end
local function clean() T.eq(#stub.errors, 0, tostring(stub.errors[1])) end
local function run(p, s) if p:GetScript("OnUpdate") then stub.RunOnUpdate(p, s) end; BW.Frames() end

T.test("boss warnings: the sentence with who casts and on whom, the icon, the sound and the line running out", function()
    login()
    BW.Fight(true)
    BW.Warn{ time = 4, deadly = true }
    BW.Frames()
    local p = W.Stack()[1]
    T.truthy(p:IsShown())
    T.eq(stub.Text(p.text), "Shadow Crash is coming for |cffNavani|r!")
    T.eq(stub.Plain(p.glow:GetAlpha()), 1, "deadly")
    T.eq(BW.sounds[1], 2)
    local full = p.line:GetWidth()
    run(p, 2)
    T.near(p.line:GetWidth(), full / 2, 1)
    run(p, 2.1)
    T.falsy(p:IsShown()); T.eq(#W.Stack(), 0)
    clean()
end)

T.test("boss warnings: untouched, they start where the game's own do, and three clear a timeline laid flat", function()
    login()
    local BW2, BT = DaylightUI.BossWarnings, DaylightUI.BossTimeline
    -- The game's preset for its most important warnings: TOP, 0, -40.
    local a, _, b, x, y = DaylightUIBossWarnings:GetPoint(1)
    T.eq(a, "TOP"); T.eq(b, "TOP"); T.eq(x, 0); T.eq(y, -40)
    local c = DaylightUI:Get("general", "bossWarnings")
    local bottom = y - BW2.MAX * c.height - (BW2.MAX - 1) * BW2.GAP
    T.truthy(BT.HOME.horizontal[5] + 5 + BT.NAME_TALL <= bottom, "a flat track and its names start under them")
end)

T.test("boss warnings: three stack with the newest on top, a fourth pushes the oldest off", function()
    login()
    BW.Fight(true)
    for i = 1, 4 do BW.Warn{ text = "Warning " .. i } BW.Frames(3) end
    BW.Frames()
    local s = W.Stack()
    T.eq(#s, 3)
    T.eq(stub.Text(s[1].text), "Warning 4"); T.eq(stub.Text(s[3].text), "Warning 2")
    T.eq(select(5, s[1]:GetPoint(1)), 0); T.near(select(5, s[2]:GetPoint(1)), -44, 0.1)
    stub.FireEvent("CLEAR_BOSS_EMOTES")
    BW.Frames()
    T.eq(#s, 0)
    clean()
end)

T.test("boss warnings: one you point at stays until you leave, and shows its spell", function()
    login()
    BW.Fight(true)
    BW.Warn{ time = 1 }
    BW.Frames()
    local p = W.Stack()[1]
    p.__over = true
    p:GetScript("OnEnter")(p)
    T.truthy(GameTooltip:IsShown()); T.eq(GameTooltip.spell, 1234); T.eq(GameTooltip.ownAnchor, "ANCHOR_CURSOR_RIGHT")
    run(p, 1.2)
    T.truthy(p:IsShown())
    BW.Warn{ text = "Another" }
    p.__over = nil
    p:GetScript("OnLeave")(p)
    BW.Frames()
    T.falsy(p:IsShown()); T.eq(#W.Stack(), 1)
    clean()
end)

T.test("boss warnings: only the ones the player's game settings let through", function()
    login()
    BW.Fight(true)
    BW.Warn{ show = false }
    BW.cvars.encounterWarningsLevel = "2"
    BW.Warn{ severity = 1 }
    BW.cvars.encounterWarningsEnabled = "0"
    BW.Warn{ severity = 2 }
    T.eq(#W.Stack(), 0)
    BW.cvars.encounterWarningsEnabled = "1"
    BW.Warn{ severity = 2, sound = false }
    T.eq(#W.Stack(), 1); T.eq(#BW.sounds, 0)
    clean()
end)

T.test("boss warnings: the chat line comes once, hidden text and all", function()
    login()
    BW.Fight(true)
    local n, was = 0, DEFAULT_CHAT_FRAME.AddMessage
    DEFAULT_CHAT_FRAME.AddMessage = function() n = n + 1 end
    BW.Warn{ chat = true }
    DEFAULT_CHAT_FRAME.AddMessage = was
    T.eq(n, 1)
    clean()
end)

T.test("boss warnings: on Forever it's off and the game keeps its own", function()
    login({ game = "forever" })
    BW.Fight(true)
    BW.Warn{}
    T.eq(#W.Stack(), 0)
    T.truthy(CriticalEncounterWarnings:IsVisible())
    clean()
end)
