local stub = require("stub")
local Fake = require("fake_padbars")
local ABW = require("abworld")

-- Daylight UI's own controller bars (PadBars.lua): pictures of the game's
-- controller buttons, which keep the keys and the presses.

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local SLOTS = { [181] = { texture = "face1", spellID = 181 }, [197] = { texture = "rt5", spellID = 197 }, [185] = { texture = "lt1", spellID = 185 },
                [192] = { texture = "lt8", spellID = 192 }, [193] = { texture = "rt1", spellID = 193 } }

local function setup(opts)
    opts = opts or {}
    local main
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ ab = opts.ab, slots = opts.slots or SLOTS })
        DaylightUIDB.general = { padFeatures = opts.features ~= false }
        if opts.motion == false then DaylightUIDB.general.motion = false end
        main = Fake.Install()
        Fake.GamePad()
        controller(opts.pad ~= false)
        -- The game's pictures of the controller's buttons (InputIconTexture.lua).
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key)
            if opts.glyphs ~= false then return { normal = "glyph-" .. key } end
        end }
    end })
    stub.RunTimers()
    return DUI, main
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
end

local function PB() return stub.actionbars.PadBars end
local function copy(set, i) return PB().Copy(set, i) end

-- One look at the triggers, then the motion kit's tweens for this long.
local function look() stub.RunOnUpdate(PB().poller, PB().POLL) end
local function run(seconds)
    local d = DaylightUI.Motion.Driver()
    local left = seconds
    while left > 0 and d and d:GetScript("OnUpdate") do
        stub.RunOnUpdate(d, math.min(left, 1 / 120))
        left = left - 1 / 120
    end
end
local function settle() run(2) end

T.test("padbars: a mouse player gets no frames from this", function()
    setup({ pad = false })
    T.falsy(PB().On())
    T.isnil(PB().holder, "nothing is made")
    done()
end)

-- Seen in game: a player's own controller profile isn't a copy of the Gamepad
-- one, and the bars and their switch never showed there.
T.test("padbars: a player's own controller profile gets the bars and the switch too", function()
    local DUI, main = setup({ features = false })
    T.truthy(PB().On())
    T.eq(main.PageUnit.actionBars.leftBar.actionButtons[1]:GetAlpha(), 0)
    local row
    for _, group in ipairs(DUI.Options.GetPage("ActionBars.bars").groups) do
        for _, item in ipairs(group.items or {}) do if item.key == "padBars.enabled" then row = item end end
    end
    T.truthy(row, "the switch is on a page")
    T.falsy(row.hidden(function(k) return DUI:Get("ActionBars", k) end), "and shows")
    done()
end)

T.test("padbars: a profile from before keeps the game's skinned bars after the update", function()
    local DUI, main = setup({ ab = { barsUpgrade = 2 } })
    T.eq(DUI:Get("ActionBars", "padBars.enabled"), false, "pinned off for an existing profile")
    T.falsy(PB().On())
    T.isnil(PB().holder)
    local b = main.PageUnit.actionBars.leftBar.actionButtons[1]
    T.eq(b:GetAlpha(), 1, "the game's button shows")
    T.truthy(stub.actionbars.Skin.IsSkinned(b), "in the look it had")
    done()
end)

T.test("padbars: a new profile starts on Cross at the mock-up's spots", function()
    local DUI = setup()
    T.truthy(PB().On())
    T.truthy(PB().holder:IsShown())
    local _, _, _, x, y = PB().Set("left"):GetPoint(1)
    T.eq(x, -205); T.eq(y, 0)
    _, _, _, x, y = PB().Set("top"):GetPoint(1)
    T.eq(x, 0); T.eq(y, 141)
    T.near(copy("top", 1):GetWidth(), 40, 0.01, "no trigger: its set is the held one, at 125%")
    T.near(copy("left", 1):GetWidth(), 28.8, 0.01, "the others at 90%")
    T.near(copy("left", 1):GetAlpha(), 0.45, 0.001)
    T.eq(copy("top", 1):GetAlpha(), 1)
    done()
end)

T.test("padbars: each copy shows its slot's icon, an empty one shows none", function()
    setup()
    T.eq(copy("left", 1).icon:GetTexture(), "lt1")
    T.eq(copy("left", 8).icon:GetTexture(), "lt8")
    T.eq(copy("top", 1).icon:GetTexture(), "face1", "the top set's D-pad holds slots")
    T.eq(copy("right", 1).icon:GetTexture(), "rt1")
    T.falsy(copy("left", 2).icon:IsShown(), "nothing on that slot")
    T.isnil(copy("top", 5):GetAttribute("action"), "the game's own Interact holds no slot")
    done()
end)

T.test("padbars: Interact, Inspect, Back and Jump wear the game's own pictures, and follow them", function()
    local _, main = setup()
    T.eq(copy("top", 5).specialIcon:GetTexture(), "special1")
    T.truthy(copy("top", 5).specialIcon:IsShown())
    -- Seen in game: Jump is a named piece of a sheet, and by file the whole sheet showed.
    T.eq(copy("top", 8).specialIcon:GetAtlas(), "gamepad-ability-icon-jump")
    -- Seen in game: Inspect, Back and Jump are pieces of a sheet, and the whole sheet showed.
    T.deq({ copy("top", 6).specialIcon:GetTexCoord() },
        { main.PageUnit.actionBars.topBar.actionButtons[6].SpecialActionIcon:GetTexCoord() }, "a cell's corners come along")
    T.truthy(select(1, copy("top", 6).specialIcon:GetTexCoord()) == 0.25, "not the whole sheet")
    T.falsy(copy("left", 1).specialIcon:IsShown(), "a slot's button shows its icon only")
    -- Something to loot in front of you: the game swaps Interact's picture, with no event.
    main.PageUnit.actionBars.topBar.actionButtons[5].SpecialActionIcon:SetTexture("loot")
    for _ = 1, 10 do look() end
    T.eq(copy("top", 5).specialIcon:GetTexture(), "loot")
    done()
end)

-- Seen in game: on a plain Frame the look's calls failed (no button methods) and
-- the round buttons drew nothing.
T.test("padbars: every copy is fully dressed in the bars' look, round ones too", function()
    setup()
    T.deq(stub.errors, {}, "nothing errored building them")
    for _, set in ipairs(PB().SETS) do
        for i = 1, 8 do
            T.truthy(stub.actionbars.Skin.IsSkinned(copy(set, i)), set .. i)
        end
    end
    T.truthy(copy("right", 5).icon:IsShown(), "a round button's icon shows")
    done()
end)

T.test("padbars: a slot that changes shows on its copy", function()
    setup()
    stub.slots[186] = { texture = "new", spellID = 186 }
    stub.FireEvent("ACTIONBAR_SLOT_CHANGED", 186)
    stub.RunTimers()
    T.eq(copy("left", 2).icon:GetTexture(), "new")
    T.truthy(copy("left", 2).icon:IsShown())
    done()
end)

T.test("padbars: a press still lands on the game's own button: no binding, no secure frame of ours", function()
    setup()
    T.isnil(next(stub.overrides or {}), "no override binding")
    for _, set in ipairs(PB().SETS) do
        for i = 1, 8 do
            local f = copy(set, i)
            T.falsy(f.__template, "no secure template")
            T.falsy(stub.ProtectedTree(f), "not protected: free to move in a fight")
            T.falsy(f:IsMouseEnabled(), "takes no mouse")
        end
    end
    done()
end)

T.test("padbars: the game's bars are see-through, never hidden, moved or resized", function()
    local _, main = setup()
    local bar = main.PageUnit.actionBars.leftBar
    local b = bar.actionButtons[3]
    local w, pt = b:GetWidth(), { b:GetPoint(1) }
    T.eq(bar:GetAlpha(), 0); T.eq(b:GetAlpha(), 0)
    T.truthy(bar:IsShown()); T.truthy(b:IsShown())
    T.eq(main.PageUnit.actionBars.stanceBar:GetAlpha(), 0, "the stance bar laid over a set too")
    T.eq(main:GetAlpha(), 1, "the rest of the game's controller HUD shows")
    Fake.Hold(main, true)       -- the game shows the held bar's buttons again
    T.eq(b:GetAlpha(), 0, "put back the moment the game sets it")
    T.eq(b:GetWidth(), 40, "the game's own grow is left alone")
    Fake.Hold(main)
    T.eq(b:GetWidth(), w)
    local now = { b:GetPoint(1) }
    T.eq(now[4], pt[4]); T.eq(now[5], pt[5])
    done()
end)

T.test("padbars: after targeting the game's buttons are still see-through", function()
    local _, main = setup()
    Fake.Target(main, true)
    T.eq(main.PageUnit.actionBars.rightBar:GetAlpha(), 0)
    Fake.Target(main, false)
    T.eq(main.PageUnit.actionBars.rightBar:GetAlpha(), 0, "the game's restore to 1 doesn't bring it back")
    done()
end)

T.test("padbars: the held set is lit on the very frame the trigger goes down", function()
    local _, main = setup()
    Fake.Hold(main, true)
    look()
    T.eq(PB().Held(), "left")
    for i = 1, 8 do T.eq(copy("left", i):GetAlpha(), 1, "button " .. i .. " is at full alpha at once") end
    done()
end)

T.test("padbars: holding LT blooms its set: all eight spring open together, a soft flash and ripple, the rest dim and pull in", function()
    local _, main = setup()
    Fake.Hold(main, true)
    look()
    run(0.05)
    T.truthy(copy("left", 1):GetWidth() > 32, "the first button is on its way")
    T.near(copy("left", 8):GetWidth(), copy("left", 1):GetWidth(), 0.01, "the last moves with the first: no sweep across the set")
    T.truthy(select(4, copy("left", 1).flash:GetVertexColor()) <= 0.3, "the flash stays soft")
    T.truthy(PB().ripple:GetAlpha() <= 0.12, "so does the ripple")
    T.truthy(copy("left", 1).flash:IsShown(), "the flash")
    T.truthy(PB().ripple:IsShown(), "the ripple")
    T.truthy(copy("top", 1):GetAlpha() < 1 and copy("top", 1):GetAlpha() > 0.45, "the set let go eases down")
    run(0.1)
    T.truthy(copy("left", 1):GetWidth() >= 40, "sprung past or at its size")
    T.truthy(copy("left", 1).flash:IsShown(), "the flash cools for 0.4 s")
    settle()
    for i = 1, 8 do
        T.near(copy("left", i):GetWidth(), 40, 0.01)
        T.near(copy("top", i):GetWidth(), 28.8, 0.01)
        T.near(copy("top", i):GetAlpha(), 0.45, 0.001)
        T.falsy(copy("left", i).flash:IsShown())
    end
    T.falsy(PB().ripple:IsShown())
    local n = 0
    local d = DaylightUI.Motion.Driver()
    while d:GetScript("OnUpdate") and n < 5000 do stub.RunOnUpdate(d, 1 / 60); n = n + 1 end
    T.falsy(d:GetScript("OnUpdate"), "nothing runs once settled (" .. n .. " more frames)")
    done()
end)

T.test("padbars: letting go springs back with no flash and no ripple", function()
    local _, main = setup()
    Fake.Hold(main, true); look(); settle()
    Fake.Hold(main); look()
    run(0.03)
    T.falsy(copy("top", 1).flash:IsShown())
    T.falsy(PB().ripple:IsShown())
    settle()
    T.near(copy("top", 1):GetWidth(), 40, 0.01)
    T.near(copy("left", 1):GetWidth(), 28.8, 0.01)
    done()
end)

T.test("padbars: fast trigger changes never leave the wrong set lit", function()
    local _, main = setup()
    Fake.Hold(main, true); look(); run(0.02)
    Fake.Hold(main, true, true); look(); run(0.02)
    Fake.Hold(main, nil, true); look()
    T.eq(PB().Held(), "right")
    T.eq(copy("right", 1):GetAlpha(), 1)
    settle()
    for _, set in ipairs({ "top", "left", "bottom" }) do
        T.near(copy(set, 4):GetWidth(), 28.8, 0.01, set)
        T.near(copy(set, 4):GetAlpha(), 0.45, 0.001, set)
    end
    T.near(copy("right", 4):GetWidth(), 40, 0.01)
    done()
end)

T.test("padbars: motion off snaps", function()
    local _, main = setup({ motion = false })
    Fake.Hold(main, true)
    look()
    T.near(copy("left", 8):GetWidth(), 40, 0.01)
    T.near(copy("top", 8):GetAlpha(), 0.45, 0.001)
    T.falsy(copy("left", 1).flash:IsShown())
    T.falsy(PB().ripple:IsShown())
    done()
end)

T.test("padbars: the button pictures show on the held set only", function()
    local _, main = setup()
    T.truthy(copy("top", 5).glyph:IsShown())
    T.falsy(copy("left", 5).glyph:IsShown())
    Fake.Hold(main, true); look()
    T.truthy(copy("left", 5).glyph:IsShown())
    T.falsy(copy("top", 5).glyph:IsShown())
    T.truthy(string.find(copy("left", 5).glyph:GetText(), "glyph-PAD3", 1, true), "the game's picture for that button")
    done()
end)

T.test("padbars: a controller the game has no pictures for shows none, never a key's name in words", function()
    setup({ glyphs = false })
    T.falsy(copy("top", 5).glyph:IsShown())
    done()
end)

-- Seen in game: with a target the game's targeting bar showed in the game's spot
-- beside Daylight UI's top set, which went on showing the set it had replaced.
T.test("padbars: a bar that takes the top set's place shows on Daylight UI's top set, never beside it", function()
    local _, main = setup()
    local bars = main.PageUnit.actionBars
    for _, name in ipairs(Fake.OVERRIDES) do
        T.eq(bars[name]:GetAlpha(), 0, name .. " is see-through before it ever shows")
        T.eq(bars[name].actionButtons[6]:GetAlpha(), 0, name .. "'s buttons too")
    end
    stub.units.targettarget = stub.units.targettarget or { name = "Mob" }
    Fake.Override(main, "hostileTargetingBar", true, Fake.Hostile)
    look()
    T.eq(PB().BarOf("top"), bars.hostileTargetingBar)
    T.eq(bars.hostileTargetingBar.actionButtons[1]:GetAlpha(), 0, "the game's dimming of a switched-off button doesn't bring it back")
    T.isnil(copy("top", 1):GetAttribute("action"), "the D-pad's slots are gone with the set")
    T.falsy(copy("top", 1).icon:IsShown())
    T.near(copy("top", 1):GetAlpha(), 0.3, 0.001, "a button the game switched off is dimmed")
    T.eq(copy("top", 6).specialIcon:GetTexture(), "Interface\\TargetingFrame\\UI-RaidTargetingIcons", "the raid mark")
    T.eq(select(1, copy("top", 6).specialIcon:GetTexCoord()), 0.75, "its cell, not the sheet")
    T.eq(copy("top", 7).specialIcon.__portraitUnit, "targettarget", "a unit's portrait is drawn from the unit, not copied by file")
    T.eq(copy("top", 7).specialOver:GetAtlas(), "gamepad-targeting-overlay", "with the game's ring")
    T.truthy(copy("top", 7).specialOver:IsShown())
    T.eq(copy("top", 8).specialIcon:GetAtlas(), "gamepad-targeting-last-hostile")
    T.eq(copy("top", 7):GetAlpha(), 1)
    Fake.Override(main, "hostileTargetingBar", false)
    look()
    T.eq(PB().BarOf("top"), bars.topBar)
    T.eq(copy("top", 1).icon:GetTexture(), "face1", "the set is back")
    T.eq(copy("top", 1):GetAlpha(), 1)
    T.falsy(copy("top", 7).specialOver:IsShown())
    T.eq(copy("top", 8).specialIcon:GetAtlas(), "gamepad-ability-icon-jump")
    done()
end)

T.test("padbars: switching off hands every game bar back at the alpha the game wanted", function()
    local DUI, main = setup()
    local bars = main.PageUnit.actionBars
    Fake.Override(main, "hostileTargetingBar", true, Fake.Hostile)
    look()
    DUI:Set("ActionBars", "padBars.enabled", false); stub.RunTimers()
    T.eq(bars.hostileTargetingBar:GetAlpha(), 1)
    T.near(bars.hostileTargetingBar.actionButtons[1]:GetAlpha(), 0.3, 0.001, "the game's own dimmed button, not full")
    T.eq(bars.hostileTargetingBar.actionButtons[7]:GetAlpha(), 1)
    done()
end)

T.test("padbars: its own trigger pictures under the sets, lit under the held one; the game's make way", function()
    local _, main = setup()
    T.truthy(string.find(PB().Hint("left"):GetText(), "glyph-PADLTRIGGER", 1, true))
    T.truthy(string.find(PB().Hint("right"):GetText(), "glyph-PADRTRIGGER", 1, true))
    local both = PB().Hint("bottom"):GetText()
    T.truthy(string.find(both, "glyph-PADLTRIGGER", 1, true) and string.find(both, " + ", 1, true)
        and string.find(both, "glyph-PADRTRIGGER", 1, true), both)
    T.truthy(PB().Hint("left"):GetAlpha() < 1)
    Fake.Hold(main, true); look()
    T.eq(PB().Hint("left"):GetAlpha(), 1, "lit under the held set")
    for _, k in ipairs(stub.actionbars.PadSkin.HINTS) do T.eq(main.PageUnit[k]:GetAlpha(), 0, k) end
    done()
end)

T.test("padbars: its own targeting markers beside the top set, lit while the shoulder button is down; the game's make way", function()
    local DUI, main = setup()
    main.PageUnit.LeftShoulderIcon:SetAtlas("gamepad-targeting-friendly")
    DUI.Fire("PadChanged"); stub.RunTimers()
    local m = PB().Mark("left")
    T.eq(m.icon:GetAtlas(), "gamepad-targeting-friendly", "the game's picture for what it targets")
    T.truthy(string.find(m.glyph:GetText(), "glyph-PADLSHOULDER", 1, true))
    for _, k in ipairs(stub.actionbars.PadSkin.MARKS) do T.eq(main.PageUnit[k]:GetAlpha(), 0, k) end
    look()
    T.near(m:GetAlpha(), 0.7, 0.001)
    stub.keysDown.PADLSHOULDER = true; look()
    T.eq(m:GetAlpha(), 1)
    stub.keysDown.PADLSHOULDER = nil
    DUI:Set("ActionBars", "padBars.enabled", false); stub.RunTimers()
    T.eq(main.PageUnit.LeftShoulderIcon:GetAlpha(), 1, "switched off: the game's markers are back")
    done()
end)

T.test("padbars: a press shades the copy", function()
    local _, main = setup()
    local parts = stub.actionbars.Skin.GetParts(copy("left", 1))
    Fake.Hold(main, true); look()
    Fake.Press(main, "leftBar", 1, true); look()
    T.truthy(parts.keyDown, "down")
    T.falsy(stub.actionbars.Skin.GetParts(copy("right", 1)).keyDown, "only in the held set")
    Fake.Press(main, "leftBar", 1, false); look()
    T.falsy(parts.keyDown, "up")
    done()
end)

T.test("padbars: switching the bars off gives the game's bars back exactly, and on again takes them", function()
    local DUI, main = setup()
    local bar = main.PageUnit.actionBars.leftBar
    DUI:Set("ActionBars", "padBars.enabled", false)
    stub.RunTimers()
    T.falsy(PB().holder:IsShown())
    T.eq(bar:GetAlpha(), 1); T.eq(bar.actionButtons[1]:GetAlpha(), 1)
    T.falsy(PB().poller:GetScript("OnUpdate"), "no look at the triggers while off")
    Fake.Hold(main, true)
    T.eq(bar.actionButtons[1]:GetAlpha(), 1, "the game's own alpha is left alone while off")
    Fake.Hold(main)
    DUI:Set("ActionBars", "padBars.enabled", true)
    stub.RunTimers()
    T.truthy(PB().holder:IsShown())
    T.eq(bar.actionButtons[1]:GetAlpha(), 0)
    done()
end)

T.test("padbars: in a fight the copies still move and nothing is blocked", function()
    local _, main = setup()
    stub.EnterCombat()
    Fake.Hold(main, true); look(); settle()
    T.near(copy("left", 1):GetWidth(), 40, 0.01)
    for _, e in ipairs(stub.errors) do T.falsy(string.find(e, "BLOCKED", 1, true), e) end
    done()
end)
