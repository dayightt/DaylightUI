local stub = require("stub")

-- The swing timers: a bar per hand, filled over each swing the client
-- reports, dimmed out of reach, recolored while an attack is queued.

-- Shown "In combat" unless asked (the layout tests want every bar up);
-- visibility = "default" keeps the default (while swinging).
local function login(before, visibility)
    local DUI, ns = stub.Load({ module = true, before = function()
        stub.units.player = { name = "Daylight", isPlayer = true, class = "WARRIOR", health = 50, maxHealth = 50 }
        if before then before() end
    end })
    stub.RunTimers()
    if visibility ~= "default" then
        DaylightUI:Set("UnitFrames", "swing.visibility", visibility or "combat")
        stub.RunTimers()
    end
    return DUI, ns
end

local function rows(h)
    local out = {}
    for _, r in ipairs(h.rows) do out[r.def.key] = r end
    return out
end

T.test("swing: a bar for the main hand under the cast bar, as wide as it; the game's own hidden", function()
    local _, ns = login()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local h = ns.swing
    T.truthy(h, "built")
    local r = rows(h)
    T.truthy(r.main:IsShown(), "the main hand")
    T.falsy(r.off:IsShown(), "no off hand without an off-hand weapon")
    T.falsy(r.ranged:IsShown(), "no ranged without a ranged weapon")
    local player = ns.frames.player
    local p, rel, rp = h:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, player); T.eq(rp, "BOTTOMLEFT", "no cast: hung under the frame itself")
    T.eq(h:GetWidth(), player:GetWidth(), "as wide as it")
    local sl = DaylightUI.Style.GetSlant(r.main)
    T.eq(sl.side, "right", "its angled end carried on")
    T.eq(sl.ref.frame, player, "on the frame's own line")
    local shallow = sl.cut
    local _, _, _, lx0 = r.main.label:GetPoint(1)
    T.eq(lx0, ns.CastBar.PAD, "the label 3px in from the bar's edge")
    local _, _, _, tx = r.main.time:GetPoint(1)
    -- The fill stops short of part of the angle, so the time is measured from
    -- the bar's border.
    T.truthy(r.main.trim.right > 0, "the fill stops short of the angle")
    T.near(tx - r.main.trim.right, -(ns.CastBar.PAD + sl.cut), 1e-6, "the time clear of its angled end")
    ns.playerCastbar:Show()                            -- a cast starts
    stub.RunOnUpdate(ns.playerCastbar.slide.driver, 1)  -- done sliding out
    local _, rel2 = h:GetPoint(1)
    T.eq(rel2, ns.playerCastbar, "hung under the cast bar while it shows")
    T.truthy(DaylightUI.Style.GetSlant(r.main).cut > shallow, "further down the same line")
    local _, _, _, lx = r.main.label:GetPoint(1)
    T.eq(lx, ns.CastBar.PAD, "still 3px in")
    ns.playerCastbar:Hide()
    local _, rel3 = h:GetPoint(1)
    T.eq(rel3, player, "back under the frame when the cast ends")
    T.falsy(SwingTimerMainHandFrame:IsShown(), "the game's own swing bar hidden")
    T.truthy(DaylightUI.Style.GetShell(r.main), "our border")
end)

T.test("swing: a cast slides out from under the frame, pushing the bars down; and back", function()
    local _, ns = login(nil, "always")
    local h, cb, CB = ns.swing, ns.playerCastbar, ns.CastBar
    local player = ns.frames.player
    local main = rows(h).main
    T.truthy(h:IsVisible())
    stub.RunOnUpdate(h.slide.driver, 1)                      -- slid out at login
    T.eq(cb:GetParent(), cb.clip, "in a clip under the frame")
    T.eq(h:GetParent(), h.clip, "the bars in their own clip")
    T.eq(h.clip:GetParent(), cb.clip, "inside the cast bar's")
    local shallow = DaylightUI.Style.GetSlant(main).cut
    cb:Show()                                          -- a cast starts
    local _, _, _, _, cy0 = cb:GetPoint(1)
    T.truthy(cy0 > 0, "starts tucked up behind the frame")
    local p, rel, rp = h:GetPoint(1)
    T.eq(rel, player); T.eq(rp, "TOPLEFT", "moving: measured from the frame's top")
    stub.RunOnUpdate(cb.slide.driver, CB.SLIDE / 2)
    local _, _, _, _, cy1 = cb:GetPoint(1)
    T.truthy(cy1 < cy0, "part way down")
    T.truthy(DaylightUI.Style.GetSlant(main).cut > shallow, "the bars pushed down, their angle on the line")
    T.truthy(cb:GetFrameLevel() < h:GetFrameLevel(), "the bars over it, so it comes out from under them")
    stub.RunOnUpdate(cb.slide.driver, 1)
    local _, rel2 = h:GetPoint(1)
    T.eq(rel2, cb, "settled: hung under the cast bar")
    local deep = DaylightUI.Style.GetSlant(main).cut
    -- The cast ends: it slides back under, the bars follow it up.
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.truthy(cb:IsShown(), "still there, sliding back")
    stub.RunOnUpdate(cb.slide.driver, CB.SLIDE / 2)
    T.truthy(DaylightUI.Style.GetSlant(main).cut < deep)
    stub.RunOnUpdate(cb.slide.driver, 1)
    T.falsy(cb:IsShown(), "hidden once under")
    local _, rel3, rp3 = h:GetPoint(1)
    T.eq(rel3, player); T.eq(rp3, "BOTTOMLEFT", "back under the frame")
    T.near(DaylightUI.Style.GetSlant(main).cut, shallow, 1e-6)
end)

T.test("swing: a swing ending mid-cast slides back up cut off at the cast bar's bottom, never over it", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 0, 0 } end, "default")
    local h, cb = ns.swing, ns.playerCastbar
    local main = rows(h).main
    stub.units.player.cast = { name = "X", notInterruptible = false, duration = stub.Duration(3) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(cb.slide.driver, 1)
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    stub.RunOnUpdate(h.slide.driver, 1)
    local _, rel = h:GetPoint(1)
    T.eq(rel, cb, "settled under the cast bar")
    T.truthy(h.clip.__clips, "in a clip")
    local _, crel = h.clip:GetPoint(1)
    T.eq(crel, cb.clip, "settled: the clip is the cast bar's whole clip")
    -- The swing lands, the grace runs out: back up under the cast bar.
    stub.Advance(2.7)
    stub.RunOnUpdate(main, 2.7)
    stub.Advance(ns.Swing.GRACE)
    stub.RunOnUpdate(main, ns.Swing.GRACE)
    T.eq(h.slide.goal, 0, "sliding back up")
    stub.RunOnUpdate(h.slide.driver, ns.Swing.SLIDE / 2)
    local p, rel2, rp, _, y = h.clip:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel2, cb, "the clip's top is the cast bar's")
    T.eq(rp, "BOTTOMLEFT", "at its bottom edge")
    T.truthy(y > 0, "up by the borders' overlap")
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(h:IsShown(), "gone under")
    T.truthy(cb:IsShown(), "the cast goes on")
    -- The next swing: out again from under it, cut off the same way.
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    stub.RunOnUpdate(h.slide.driver, ns.Swing.SLIDE / 2)
    local _, rel3 = h.clip:GetPoint(1)
    T.eq(rel3, cb, "sliding out: cut off at the cast bar too")
    stub.RunOnUpdate(h.slide.driver, 1)
    local _, rel4 = h.clip:GetPoint(1)
    T.eq(rel4, cb.clip, "settled again: the whole clip")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: a cast straight after the last turns the bar round, no blink", function()
    local _, ns = login(nil, "always")
    local cb, CB = ns.playerCastbar, ns.CastBar
    local cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) }
    stub.units.player.cast = cast
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.truthy(cb:IsShown())
    stub.RunOnUpdate(cb.slide.driver, 1)
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    stub.RunOnUpdate(cb.slide.driver, CB.SLIDE / 2)
    T.eq(cb.slide.goal, 0, "sliding back under")
    local _, _, _, _, y = cb:GetPoint(1)
    stub.units.player.cast = cast
    stub.FireEvent("UNIT_SPELLCAST_START", "player")   -- the next one
    T.eq(cb.slide.goal, 1, "out again")
    local _, _, _, _, y2 = cb:GetPoint(1)
    T.eq(y2, y, "from where it was")
    stub.RunOnUpdate(cb.slide.driver, 1)
    T.truthy(cb:IsShown())
    T.eq(cb.slide.p, 1)
end)

T.test("swing: an interrupt after the cast's stop still holds the bar under the frame", function()
    local _, ns = login(nil, "always")
    local cb, CB = ns.playerCastbar, ns.CastBar
    stub.units.player.cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(cb.slide.driver, 1)
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")      -- the stop first: sliding back
    T.eq(cb.slide.goal, 0)
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    T.eq(cb.slide.goal, 1, "out again for the hold")
    stub.RunOnUpdate(cb.slide.driver, 1)
    T.truthy(cb:IsShown(), "held")
    T.eq(cb.text.__text, INTERRUPTED or "Interrupted")
    stub.RunTimers()
    T.eq(cb.slide.goal, 0, "then it slides back under")
    stub.RunOnUpdate(cb.slide.driver, 1)
    T.falsy(cb:IsShown())
end)

T.test("swing: test mode straight after a cast keeps the sample cast bar up", function()
    local _, ns = login(nil, "always")
    local cb = ns.playerCastbar
    stub.units.player.cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(cb.slide.driver, 1)
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.eq(cb.slide.goal, 0)
    ns.CastBar.ShowSample(cb, ns.Test.CASTS.player)
    stub.RunOnUpdate(cb.slide.driver, 1)
    T.truthy(cb:IsShown(), "the sample stays")
    T.eq(cb.slide.p, 1)
end)

T.test("swing: hung under the frame, the bars slide out from under it and back", function()
    local _, ns = login()
    local h = ns.swing
    T.falsy(h:IsShown())
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.truthy(h:IsShown())
    T.eq(h.slide.p, 0, "starts tucked under")
    local _, rel, rp = h:GetPoint(1)
    T.eq(rel, ns.frames.player); T.eq(rp, "TOPLEFT")
    stub.RunOnUpdate(h.slide.driver, ns.Swing.SLIDE / 2)
    T.truthy(h.slide.p > 0 and h.slide.p < 1)
    stub.RunOnUpdate(h.slide.driver, 1)
    local _, rel2, rp2 = h:GetPoint(1)
    T.eq(rp2, "BOTTOMLEFT", "settled under the frame")
    stub.units.player.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    T.truthy(h:IsShown(), "sliding back")
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.eq(h.slide.goal, 1, "back in combat: turns round")
    stub.RunOnUpdate(h.slide.driver, 1)
    T.truthy(h:IsShown())
end)

T.test("swing: shown in combat or while a swing runs; filled over the swing, empty when it lands", function()
    local _, ns = login()
    local h = ns.swing
    local main = rows(h).main
    T.falsy(h:IsShown(), "hidden out of combat")
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    T.truthy(h:IsShown(), "shown while a swing runs")
    T.eq(main.time.__text, "2.0")
    stub.Advance(0.5)
    stub.RunOnUpdate(main, 0.5)
    T.near(main.bar:GetValue(), 0.25, 1e-6, "a quarter through")
    T.eq(main.time.__text, "1.5")
    stub.Advance(1.6)
    stub.RunOnUpdate(main, 1.6)
    T.eq(main.bar:GetValue(), 0, "landed: empty")
    T.truthy(h:IsShown(), "for a moment, in case the next swing's reported just after")
    stub.Advance(ns.Swing.GRACE)
    stub.RunOnUpdate(main, ns.Swing.GRACE)
    T.truthy(h:IsShown(), "sliding back under the frame")
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(h:IsShown(), "hidden again out of combat")
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.truthy(h:IsShown(), "shown in combat")
end)

-- The game's own swing bars are managed frames (BottomManagedFrameTemplate).
-- When UIParent comes back, the game's ManagedFrameSystem.lua sets every shown
-- managed frame's alpha to 1 (UI.TopLevelParentShown, AnimInManagedFrames),
-- after the frames' own OnShow: a player's screenshots showed the game's
-- "Main Hand 0.0" bar in the middle of the screen after Toggle User Interface.
T.test("swing: the game's own swing bar stays invisible after the whole UI is hidden and shown again", function()
    local _, ns = login(function()
        UIParent:SetScript("OnShow", function()
            for _, n in ipairs({ "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame" }) do
                local f = _G[n]
                if f:IsShown() then f:SetAlpha(1) end
            end
        end)
    end)
    T.truthy(ns.swing, "Daylight UI's swing timer is on")
    local game = SwingTimerMainHandFrame
    game:Show()                                       -- the game shows its bar (visibility Always)
    T.eq(game:GetAlpha(), 0, "shown by the game, but invisible")
    -- Toggle User Interface: the frames' own OnShow first, then UIParent's.
    UIParent:Hide()
    local onShow = UIParent:GetScript("OnShow")
    UIParent:SetScript("OnShow", nil)
    UIParent:Show()
    onShow(UIParent)
    UIParent:SetScript("OnShow", onShow)
    T.eq(game:GetAlpha(), 0, "still invisible once the UI is back")
end)

T.test("swing: hiding the whole UI while the bars slide away doesn't leave them up when it comes back", function()
    local _, ns = login()
    local h = ns.swing
    local main = rows(h).main
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    stub.RunOnUpdate(h.slide.driver, 1)
    stub.Advance(2.1)
    stub.RunOnUpdate(main, 2.1)
    stub.Advance(ns.Swing.GRACE)
    stub.RunOnUpdate(main, ns.Swing.GRACE)
    T.eq(h.slide.goal, 0, "sliding back under")
    stub.RunOnUpdate(h.slide.driver, ns.Swing.SLIDE / 2)
    UIParent:Hide()                                   -- Toggle User Interface
    UIParent:Show()                                   -- and back
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(h:IsShown(), "no fight, no swing: hidden")
    -- A fight that ends while the UI is hidden.
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.RunOnUpdate(h.slide.driver, 1)
    T.truthy(h:IsShown(), "up in the fight")
    UIParent:Hide()
    stub.units.player.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    UIParent:Show()
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(h:IsShown(), "the fight ended while hidden: hidden")
    -- And one still on when the UI comes back keeps its bars.
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.RunOnUpdate(h.slide.driver, 1)
    UIParent:Hide()
    UIParent:Show()
    stub.RunOnUpdate(h.slide.driver, 1)
    T.truthy(h:IsShown(), "still fighting: still up")
    T.eq(h.slide.p, 1, "and out")
end)

T.test("swing: an off hand and a ranged weapon each get a bar, stacked", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 1.8, 3.0 } end)
    local h = ns.swing
    local r = rows(h)
    T.truthy(r.off:IsShown()); T.truthy(r.ranged:IsShown())
    local _, _, _, _, y1 = r.main:GetPoint(1)
    local _, _, _, _, y2 = r.off:GetPoint(1)
    T.truthy(y2 < y1, "the off hand under the main hand")
    stub.FireEvent("PLAYER_SWING", 1.8, Enum.PlayerSwingType.OffHand)
    T.truthy(r.off.start, "the off hand's swing runs on its own bar")
    T.falsy(r.main.start)
    DaylightUI:Set("UnitFrames", "swing.ranged", false)
    stub.RunTimers()
    T.falsy(r.ranged:IsShown(), "ranged turned off")
end)

T.test("swing: out of the target's reach a bar dims and its time turns red", function()
    local _, ns = login()
    local main = rows(ns.swing).main
    T.truthy(stub.swing.checks[Enum.PlayerSwingType.MainHand], "the client asked about reach")
    local function run(n)
        local d = DaylightUI.Motion.Driver()
        for _ = 1, n do if d then stub.RunOnUpdate(d, 1 / 60) end end
    end
    stub.FireEvent("PLAYER_SWING_RANGE_UPDATE", Enum.PlayerSwingType.MainHand, false, true)
    T.eq(main.time.__textColor[1], ns.Swing.OUT_OF_RANGE_TEXT[1], "red time, at once")
    if main:IsShown() then
        run(3)
        T.truthy(main:GetAlpha() < 1 and main:GetAlpha() > ns.Swing.OUT_OF_RANGE_ALPHA, "dimming (FAST)")
    end
    run(30)
    T.eq(main:GetAlpha(), ns.Swing.OUT_OF_RANGE_ALPHA, "dimmed")
    stub.FireEvent("PLAYER_SWING_RANGE_UPDATE", Enum.PlayerSwingType.MainHand, false, false)
    run(30)
    T.eq(main:GetAlpha(), 1, "no check made: not out of reach")
    stub.swing.inRange[Enum.PlayerSwingType.MainHand] = false
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    run(30)
    T.eq(main:GetAlpha(), ns.Swing.OUT_OF_RANGE_ALPHA, "asked again on a new target")
end)

T.test("swing: a queued Heroic Strike recolors the melee bars and names itself", function()
    local _, ns = login()
    DaylightUI:Set("UnitFrames", "swing.fill", "plain")
    stub.RunTimers()
    local main = rows(ns.swing).main
    stub.swing.current["Heroic Strike"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.eq(main.label.__text, "Heroic Strike")
    T.near(main.bar.__barColor[1], ns.Swing.QUEUED[1], 1e-6, "the queued color")
    stub.swing.current["Heroic Strike"] = nil
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.eq(main.label.__text, main.def.label, "back when it's gone")
end)

T.test("swing: detached, its own width and mover; test mode shows sample swings", function()
    local DUI, ns = login()
    local h = ns.swing
    DaylightUI:Set("UnitFrames", "swing.attach", false)
    DaylightUI:Set("UnitFrames", "swing.width", 300)
    stub.RunTimers()
    T.near(h:GetWidth(), 300, 0.5, "its own width (pixel-snapped)")
    local _, rel = h:GetPoint(1)
    T.eq(rel, UIParent, "on its own mover")
    T.truthy(DUI.SetTestMode(true))
    T.truthy(h:IsShown(), "shown in test mode")
    T.near(rows(h).main.bar:GetValue(), ns.Swing.SAMPLE.main[1], 1e-6)
    DUI.SetTestMode(false)
    T.eq(h.slide.goal, 0, "slides back into its own box")
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(h:IsShown())
end)

T.test("swing: detached as a group, the bars slide out of their own box, cut at its edge only while they move", function()
    local _, ns = login(nil, "default")
    local h = ns.swing
    DaylightUI:Set("UnitFrames", "swing.attach", false)
    stub.RunTimers()
    T.truthy(h.together)
    T.falsy(h:IsShown(), "nothing swinging yet")
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    T.truthy(h:IsShown())
    T.eq(h:GetParent(), h.boxClip, "in its box's clip")
    T.eq(h.slide.p, 0, "starts tucked in its box")
    T.truthy(h.boxClip.cut, "cut at the box's edge while sliding")
    stub.RunOnUpdate(h.slide.driver, ns.Swing.SLIDE / 2)
    local _, _, _, _, y = h.inner:GetPoint(1)
    T.truthy(y > 0 and y < h:GetHeight(), "halfway out: " .. tostring(y))
    stub.RunOnUpdate(h.slide.driver, 1)
    local _, _, _, _, y2 = h.inner:GetPoint(1)
    T.eq(y2, 0, "out")
    T.falsy(h.boxClip.cut, "whole, shadow and all, at rest")
end)

T.test("swing: detaching the cast bar leaves the swing bars hung under the player frame", function()
    local _, ns = login()
    local h = ns.swing
    DaylightUI:Set("UnitFrames", "playerCastbar.at", "free")
    stub.RunTimers()
    T.truthy(h.attached, "still hung")
    T.truthy(h.column, "in the frame's column")
    local _, rel = h:GetPoint(1)
    T.eq(rel, ns.frames.player, "under the frame itself")
    T.truthy(DaylightUI.Movers.Get("unitframes.swing").suspended, "no handle of its own")
    ns.playerCastbar:Show()                            -- a cast on the free bar
    local _, rel2 = h:GetPoint(1)
    T.eq(rel2, ns.frames.player, "the free cast bar doesn't take it along")
end)

T.test("swing: a bar detached on its own has its own piece, size and handle, and rises in as it fades in", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 1.8, 3.0 } end, "default")
    local h = ns.swing
    local r = rows(h)
    DaylightUI:Set("UnitFrames", "swing.bars.off.detach", true)
    DaylightUI:Set("UnitFrames", "swing.bars.off.width", 260)
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(r.off.alone)
    T.eq(r.off:GetParent(), r.off.pod, "in its own piece")
    T.near(r.off.pod:GetWidth(), 260, 0.5, "its own width")
    T.falsy(DaylightUI.Movers.Get("unitframes.swingOff").suspended, "its own handle")
    T.truthy(DaylightUI.Movers.Get("unitframes.swingMain").suspended, "the main hand stays in the group")
    T.truthy(h.attached, "the group stays hung under the frame")
    T.falsy(r.off.pod:IsShown(), "nothing swinging yet")
    stub.FireEvent("PLAYER_SWING", 1.8, Enum.PlayerSwingType.OffHand)
    T.truthy(r.off.pod:IsShown(), "comes in at once")
    T.falsy(h:IsShown(), "the group has no swing of its own")
    stub.RunOnUpdate(r.off.pop.driver, DaylightUI.Motion.NORMAL / 2)
    local a = r.off.pod:GetAlpha()
    T.truthy(a > 0 and a < 1, "fading in: " .. a)
    local _, _, _, _, y = r.off:GetPoint(1)
    T.truthy(y < 0 and y > -ns.Swing.RISE, "rising into place: " .. y)
    stub.RunOnUpdate(r.off.pop.driver, 1)
    local _, _, _, _, y2 = r.off:GetPoint(1)
    T.eq(y2, 0); T.eq(r.off.pod:GetAlpha(), 1)
    -- The swing lands: the bar fades away.
    stub.Advance(2)
    stub.RunOnUpdate(r.off, 2)
    stub.Advance(1)
    stub.RunOnUpdate(r.off, 1)
    T.eq(r.off.pop.goal, 0, "fading out")
    stub.RunOnUpdate(r.off.pop.driver, 1)
    T.falsy(r.off.pod:IsShown(), "gone")
    -- Back in the group.
    DaylightUI:Set("UnitFrames", "swing.bars.off.detach", false)
    stub.RunTimers()
    T.eq(r.off:GetParent(), h, "home")
    T.truthy(DaylightUI.Movers.Get("unitframes.swingOff").suspended)
end)

T.test("swing: the main hand bar can be switched off", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 0, 3.0 } end)
    local r = rows(ns.swing)
    T.truthy(r.main:IsShown())
    DaylightUI:Set("UnitFrames", "swing.mainHand", false)
    stub.RunTimers()
    T.falsy(r.main:IsShown(), "main hand off")
    T.truthy(r.ranged:IsShown(), "the ranged bar stays")
end)

T.test("swing: a client without the swing API gets no bars and no errors", function()
    local _, ns = login(function() _G.C_SwingTimer = nil end)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(ns.swing)
end)

T.test("swing: by default a bar shows only while its swing runs, and the stack closes up between swings", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 0, 3.0 } end, "default")
    local h = ns.swing
    local r = rows(h)
    T.eq(DaylightUI:Get("UnitFrames", "swing.visibility"), "swinging")
    T.falsy(h:IsShown(), "nothing before a swing")
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.falsy(h:IsShown(), "nor just for being in combat")
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    T.truthy(h:IsShown(), "a shot: shown")
    T.truthy(r.ranged:IsShown()); T.falsy(r.main:IsShown(), "only the bar that's swinging")
    local _, _, _, _, y = r.ranged:GetPoint(1)
    T.eq(y, 0, "at the top of the stack")
    stub.Advance(3.1)
    stub.RunOnUpdate(r.ranged, 3.1)
    T.truthy(r.ranged:IsShown(), "landed: kept a moment, not blinked off")
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    T.truthy(r.ranged.start, "the next shot in the grace: straight on")
    stub.Advance(3.1)
    stub.RunOnUpdate(r.ranged, 3.1)
    stub.Advance(ns.Swing.RANGED_GRACE)
    stub.RunOnUpdate(r.ranged, ns.Swing.RANGED_GRACE)
    T.truthy(r.ranged:IsShown(), "kept up while it slides back under the frame")
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(r.ranged:IsShown(), "gone once the (ranged) grace passes with no new shot")
    T.falsy(h:IsShown())
end)

T.test("swing timer: every hand in your class color when set", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "swing.classColor", true)
    stub.RunTimers()
    local _, token = UnitClass("player")
    local r = DaylightUI.Style.ClassColor(token)
    T.near(ns.Swing.COLORS.main[1], r, 1e-6)
    T.eq(ns.Swing.COLORS.off, ns.Swing.COLORS.main)
    DUI:Set("UnitFrames", "swing.classColor", false)
    stub.RunTimers()
    T.eq(ns.Swing.COLORS.main, DUI:Get("UnitFrames", "swing.colors.main"), "back to the set colors")
end)

T.test("swing timer: a ranged shot whose length comes secret still runs, on the ranged speed", function()
    local DUI, ns = login(nil, "swinging")
    local h = ns.swing
    stub.swing.speeds = { 2.6, 0, 3.0 }
    DUI:Set("UnitFrames", "swing.ranged", true)
    stub.RunTimers()
    local T_ = Enum.PlayerSwingType
    stub.FireEvent("PLAYER_SWING", stub.Secret(3.0), T_.Ranged)
    local row = h.byType[T_.Ranged]
    T.truthy(row.start, "running")
    T.eq(row.dur, 3.0, "the ranged speed")
end)

T.test("swing timer: the ranged bar shows even when the client hides the ranged speed", function()
    local DUI, ns = login(nil, "swinging")
    DUI:Set("UnitFrames", "swing.ranged", true)
    stub.RunTimers()
    stub.swing.speeds = { 2.6, 0, stub.Secret(3.0) }
    stub.FireEvent("PLAYER_SWING", 2.9, Enum.PlayerSwingType.Ranged)
    T.truthy(ns.swing.byType[Enum.PlayerSwingType.Ranged].start, "the shot shows")
end)

-- What's in your hands, as the client says it: slot -> { link, classID }.
local function gear(slots)
    local link, instant = _G.GetInventoryItemLink, C_Item and C_Item.GetItemInfoInstant
    _G.GetInventoryItemLink = function(_, slot) return slots[slot] and slots[slot][1] end
    _G.C_Item = _G.C_Item or {}
    C_Item.GetItemInfoInstant = function(l)
        for _, s in pairs(slots) do
            if s[1] == l then return 1, "", "", "", 0, s[2], 0 end
        end
    end
    return function() _G.GetInventoryItemLink = link; C_Item.GetItemInfoInstant = instant end
end

T.test("swing timer: in a fight the hidden speeds don't invent a ranged bar for an empty slot or a relic", function()
    for _, slots in ipairs({ {}, { [18] = { "idol", 4 } } }) do
        local undo = gear(slots)
        local _, ns = login(nil, "combat")
        local r = rows(ns.swing)
        stub.swing.speeds = { stub.Secret(2.6), nil, stub.Secret(0) }     -- what combat reads
        stub.FireEvent("PLAYER_REGEN_DISABLED")
        stub.FireEvent("UNIT_ATTACK_SPEED", "player")
        stub.RunTimers()
        T.truthy(r.main:IsShown(), "the main hand")
        T.falsy(r.ranged:IsShown(), "nothing to shoot with")
        undo()
    end
end)

T.test("swing timer: a real bow keeps its bar in a fight, and it goes when the bow comes off", function()
    local slots = { [18] = { "bow", 2 } }
    local undo = gear(slots)
    local _, ns = login(nil, "combat")
    local r = rows(ns.swing)
    stub.swing.speeds = { stub.Secret(2.6), nil, stub.Secret(3.0) }
    stub.FireEvent("UNIT_ATTACK_SPEED", "player")
    stub.RunTimers()
    T.truthy(r.ranged:IsShown(), "the bow's bar")
    slots[18] = nil
    stub.FireEvent("WEAPON_SLOT_CHANGED")
    stub.RunTimers()
    T.falsy(r.ranged:IsShown(), "gone with the bow")
    undo()
end)

T.test("swing timer: with the Gradients page's pairs, Heroic Strike and Cleave each get their own pair", function()
    local DUI, ns = login()
    DaylightUI:Set("UnitFrames", "swing.fill", "pair")
    stub.RunTimers()
    local main = rows(ns.swing).main
    local function lo() return main.bar:GetStatusBarTexture().__gradient[2].r end
    local function g() return main.bar:GetStatusBarTexture().__gradient[2].g end
    T.near(lo(), (DUI.Gradients.Colors("SWING_MAIN")).r, 1e-6, "the main hand's pair")
    for _, case in ipairs({ { "Heroic Strike", "SWING_QUEUED" }, { "Cleave", "SWING_CLEAVE" } }) do
        stub.swing.current[case[1]] = true
        stub.FireEvent("ACTIONBAR_UPDATE_STATE")
        T.near(lo(), (DUI.Gradients.Colors(case[2])).r, 1e-6, case[1] .. ": its pair")
        T.near(g(), (DUI.Gradients.Colors(case[2])).g, 1e-6, case[1] .. ": its pair")
        stub.swing.current[case[1]] = nil
        stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    end
    T.near(lo(), (DUI.Gradients.Colors("SWING_MAIN")).r, 1e-6, "back when it's gone")
    -- Swapped straight from one to the other without a swing between.
    stub.swing.current["Heroic Strike"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    stub.swing.current["Heroic Strike"] = nil
    stub.swing.current["Cleave"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.near(g(), (DUI.Gradients.Colors("SWING_CLEAVE")).g, 1e-6, "Heroic Strike swapped for Cleave")
    stub.swing.current["Cleave"] = nil
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
end)

T.test("swing timer: one color fill, Cleave is green and Heroic Strike keeps its color", function()
    local _, ns = login()
    DaylightUI:Set("UnitFrames", "swing.fill", "plain")
    stub.RunTimers()
    local main = rows(ns.swing).main
    local function color() return main.bar.__barColor end
    stub.swing.current["Heroic Strike"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    local hs = color()
    T.near(hs[1], 0.86, 1e-3, "Heroic Strike: the queued color")
    stub.swing.current["Heroic Strike"] = nil
    stub.swing.current["Cleave"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    local cl = color()
    T.truthy(cl[2] > cl[1] and cl[2] > cl[3], "Cleave: green")
    T.eq(main.label:GetText(), "Cleave", "its name on the bar")
    stub.swing.current["Cleave"] = nil
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
end)

T.test("swing timer: a profile from before Cleave had its own color keeps the shared one", function()
    local DUI, ns = login(nil, "default")
    local p = { modules = { UnitFrames = { groupFrames = 28 } }, positions = {}, general = {} }
    ns.UpgradeGroupFrames(p)
    T.eq(p.modules.UnitFrames.swing and p.modules.UnitFrames.swing.cleaveOwn, false, "pinned to the shared color")
    local fresh = { modules = {}, positions = {}, general = {} }
    ns.UpgradeGroupFrames(fresh)
    local s = fresh.modules.UnitFrames.swing
    T.truthy(s == nil or s.cleaveOwn == nil, "a new profile gets the default")
    T.eq(ns.DEFAULTS.swing.cleaveOwn, true, "own color by default")
    -- And painted: with the pin, Cleave takes the queued pair.
    DaylightUI:Set("UnitFrames", "swing.cleaveOwn", false)
    DaylightUI:Set("UnitFrames", "swing.fill", "pair")
    stub.RunTimers()
    local main = rows(ns.swing).main
    stub.swing.current["Cleave"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.near(main.bar:GetStatusBarTexture().__gradient[2].g, (DUI.Gradients.Colors("SWING_QUEUED")).g, 1e-6, "the shared pair")
    DaylightUI:Set("UnitFrames", "swing.fill", "plain")
    stub.RunTimers()
    local r = main.bar.__barColor
    T.near(r[1], 0.86, 1e-3, "the shared flat color")
    stub.swing.current["Cleave"] = nil
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing timer options: one color shows the swatches, two-color an Edit button to the Gradients page", function()
    local DUI = login()
    DaylightUI:Set("UnitFrames", "swing.fill", "plain")
    local O = DUI.Options
    local page = O.GetPage("UnitFrames.swing")
    local byLabel = {}
    for _, group in ipairs(page.groups) do
        for _, item in ipairs(group.items) do
            if type(item.label) == "string" then byLabel[item.type .. ":" .. item.label] = item end
        end
        for _, item in ipairs(group.items) do T.truthy(item.type ~= "gradient", "pairs live only on the Gradients page") end
    end
    local swatch, edit = byLabel["color:Main hand color"], byLabel["button:Swing timer gradients"]
    T.truthy(swatch); T.truthy(edit)
    T.falsy(O.IsHidden(page, swatch))
    T.truthy(O.IsHidden(page, edit))
    DaylightUI:Set("UnitFrames", "swing.fill", "pair")
    T.truthy(O.IsHidden(page, swatch))
    T.falsy(O.IsHidden(page, edit))
    local errors = O.ValidatePage(page)
    T.eq(#errors, 0, errors[1])
end)

local function detach(extra)
    DaylightUI:Set("UnitFrames", "swing.attach", false)
    for k, v in pairs(extra or {}) do DaylightUI:Set("UnitFrames", "swing." .. k, v) end
    stub.RunTimers()
end

T.test("swing: detached, fill right to left; attached ignores it", function()
    local _, ns = login()
    local r = rows(ns.swing)
    detach({ reverseFill = true })
    T.eq(r.main.bar.__reverse, true)
    DaylightUI:Set("UnitFrames", "swing.attach", true)
    stub.RunTimers()
    T.eq(r.main.bar.__reverse, false)
end)

T.test("swing: its own text size; attached, no taller than a row fits", function()
    local _, ns = login()
    local r = rows(ns.swing)
    detach({ textSize = 15 })
    T.eq(select(2, r.main.label:GetFont()), 15)
    DaylightUI:Set("UnitFrames", "swing.textSize", 8)
    DaylightUI:Set("UnitFrames", "swing.attach", true)
    stub.RunTimers()
    T.eq(select(2, r.main.label:GetFont()), 8, "attached: the same size while it fits")
    DaylightUI:Set("UnitFrames", "swing.textSize", 24)
    stub.RunTimers()
    T.truthy(select(2, r.main.label:GetFont()) < 24, "attached: capped by the row")
end)

T.test("swing: the border goes around the bar, never into it (any screen)", function()
    local DUI, ns = login()
    local h, r = ns.swing, rows(ns.swing)
    local Pixel = DUI.Pixel
    local border = Pixel.Px(h, DUI.DB.General().borderPx)
    T.near(h.rowHeight - 2 * border, DUI:Get("UnitFrames", "swing.height"), Pixel.Unit(h) * 2, "the bar keeps its own height")
    -- A smaller screen makes the 8 px border twice as thick in UI units: the
    -- bar keeps its height and its text keeps its size.
    local before = h.rowHeight
    DUI.DB.General().borderPx = 16
    ns.Swing.Layout(h, h.cfg, h.castbar)
    T.truthy(h.rowHeight > before, "a thicker border makes the row taller")
    T.eq(select(2, r.main.label:GetFont()), 12, "the text keeps its size")
end)

T.test("swing: a height set before the border went around the bar keeps its look on 4K", function()
    local _, ns = login()
    local up = ns.UPGRADE_STEPS[15]
    local uf = { swing = { height = 30 } }
    up(uf)
    T.eq(uf.swing.height, 22, "loses what the border took")
    uf.swing.height = 22
    up(uf)
    T.eq(uf.swing.height, 14, "the old default lands on the new one")
    uf.swing.height = 14
    up(uf)
    T.eq(uf.swing.height, 14, "a new profile's default is left alone")
    uf.swing.height = 10
    up(uf)
    T.eq(uf.swing.height, 10, "a small one stays: only taller now, never thinner")
end)

T.test("swing: detached spacing and stacking upward", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 1.8, 0 } end)
    local h, r = ns.swing, rows(ns.swing)
    detach({ spacing = 4 })
    local _, _, _, _, y = r.off:GetPoint(1)
    local gap = -y - h.rowHeight
    T.truthy(gap > 0, "a gap between the bars")
    T.near(h:GetHeight(), 2 * h.rowHeight + gap, 1e-6)
    detach({ growUp = true })
    T.eq(r.main:GetPoint(1), "BOTTOMLEFT")
end)

T.test("swing: detached, the box keeps its size between swings; attached shrinks", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 1.8, 0 } end, "default")
    local h, r = ns.swing, rows(ns.swing)
    detach()
    local full = h:GetHeight()
    T.truthy(full > h.rowHeight, "two bars' worth with none swinging")
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    T.eq(h:GetHeight(), full, "one swinging")
    DaylightUI:Set("UnitFrames", "swing.attach", true)
    stub.RunTimers()
    T.truthy(h:GetHeight() < full, "attached: only the shown bar")
end)

T.test("swing: detached weapon icon and angled end", function()
    local _, ns = login()
    local r = rows(ns.swing)
    detach({ showIcon = true, slant = true })
    T.truthy(r.main.icon:IsShown())
    T.eq(r.main.icon.__texture, "tex:16")
    T.truthy(r.main.endCut > 0)
    detach({ slant = false })
    T.eq(r.main.endCut, 0)
    DaylightUI:Set("UnitFrames", "swing.attach", true)
    stub.RunTimers()
    T.falsy(r.main.icon:IsShown())
end)

T.test("swing: detached bars can angle their left end, their right end, or both", function()
    local _, ns = login()
    local Style = DaylightUI.Style
    local r = rows(ns.swing)
    detach({ showIcon = true, slantLeft = true })
    local sl = Style.GetSlant(r.main)
    T.eq(sl.side, "left", "the left end alone")
    T.eq(r.main.endCut, 0, "the time needs no room at the right")
    local _, _, _, x = r.main.icon:GetPoint(1)
    T.truthy(x >= sl.cut, "the icon starts past the angle")
    detach({ slant = true })
    T.eq(Style.GetSlant(r.main).side, "both")
    T.truthy(r.main.endCut > 0 and r.main.leftCut > 0)
    DaylightUI:Set("UnitFrames", "swing.bars.main.detach", true)
    DaylightUI:Set("UnitFrames", "swing.bars.main.slantLeft", true)
    stub.RunTimers()
    T.eq(Style.GetSlant(r.main).side, "left", "a bar on its own has its own switches")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: detached bars can flip each end and set their own angle; attached ignores both", function()
    local _, ns = login()
    local Style = DaylightUI.Style
    local r = rows(ns.swing)
    detach({ slantLeft = true })
    T.isnil(Style.GetSlant(r.main).under, "leaning out by default")
    local shared = Style.GetSlant(r.main).cut
    detach({ slantUnder = true })
    T.isnil(Style.GetSlant(r.main).under, "the right end's flip, with only the left end angled")
    detach({ slantUnderLeft = true })
    T.eq(Style.GetSlant(r.main).under, "left", "the left end leans under")
    detach({ slant = true })
    T.eq(Style.GetSlant(r.main).under, "both", "both ends lean under")
    detach({ slantUnderLeft = false })
    T.eq(Style.GetSlant(r.main).under, "right", "each end on its own")
    detach({ lean = 0.6 })
    T.eq(Style.GetSlant(r.main).cut, shared, "an angle without its switch is ignored")
    detach({ ownAngle = true })
    T.truthy(Style.GetSlant(r.main).cut > shared, "its own angle cuts deeper than the shared one")
    detach({ ownAngle = false })
    T.eq(Style.GetSlant(r.main).cut, shared, "switched off, the shared angle")
    DaylightUI:Set("UnitFrames", "swing.bars.main.detach", true)
    DaylightUI:Set("UnitFrames", "swing.bars.main.slant", true)
    DaylightUI:Set("UnitFrames", "swing.bars.main.slantUnder", true)
    DaylightUI:Set("UnitFrames", "swing.bars.main.ownAngle", true)
    DaylightUI:Set("UnitFrames", "swing.bars.main.lean", 0.6)
    stub.RunTimers()
    T.eq(Style.GetSlant(r.main).under, "right", "a bar on its own flips with its own switch")
    T.truthy(Style.GetSlant(r.main).cut > shared, "and takes its own angle")
    DaylightUI:Set("UnitFrames", "swing.bars.main.detach", false)
    DaylightUI:Set("UnitFrames", "swing.attach", true)
    stub.RunTimers()
    T.isnil(Style.GetSlant(r.main).under, "attached, it follows the frame's line")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Hunters: Auto Shot's wind-up line and "Stop moving"; the range readout.
local function hunter(extra)
    return login(function()
        stub.units.player.class = "HUNTER"
        stub.swing.speeds = { 2.6, 0, 3.0 }
        if extra then extra() end
    end, "default")
end

T.test("swing: the stop-moving line and the range readout are off by default", function()
    local DUI, ns = hunter()
    T.eq(DUI:Get("UnitFrames", "swing.stopCue"), false)
    T.eq(DUI:Get("UnitFrames", "swing.rangeText"), false)
    local r = rows(ns.swing).ranged
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    T.falsy(r.windLine.on, "no line")
    T.eq(r.label:GetText(), r.def.label, "the bar's own name")
    stub.FireEvent("PLAYER_STARTED_MOVING")
    stub.Advance(3.1)
    stub.RunOnUpdate(r, 3.1)
    T.falsy(r.held, "nothing held back")
    T.eq(r.label:GetText(), r.def.label)
end)

T.test("swing: a hunter's Auto Shot line; moving in the wind-up says Stop moving and holds the bar full", function()
    local DUI, ns = hunter()
    DUI:Set("UnitFrames", "swing.stopCue", true)
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local h, r = ns.swing, rows(ns.swing).ranged
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    T.truthy(r.windLine.on, "the line shows")
    local block = ns.Swing.Windup(3.0)
    T.near(r.block, block, 1e-6)
    T.truthy(block > 0.5 and block < 1, "the wind-up and a ping: " .. block)
    local _, _, _, x = r.windLine:GetPoint(1)
    local w = h:GetWidth() - 2 * DaylightUI.Pixel.Px(r, DaylightUI.DB.General().borderPx)
    T.near(x, w * (1 - block / 3.0), 1, "where the wind-up starts")
    -- Standing still: nothing to say.
    stub.Advance(3.0 - block + 0.05)
    stub.RunOnUpdate(r, 0.05)
    T.eq(r.label:GetText(), r.def.label, "standing: the bar's name")
    stub.FireEvent("PLAYER_STARTED_MOVING")
    stub.RunOnUpdate(r, 0.01)
    T.eq(r.label:GetText(), "Stop moving", "moving in the wind-up")
    stub.Advance(1)
    stub.RunOnUpdate(r, 1)
    T.truthy(r.held, "past the end, moving: held")
    T.eq(r.bar:GetValue(), 1, "full")
    T.truthy(r:IsShown(), "still up")
    stub.Advance(2)
    stub.RunOnUpdate(r, 2)
    T.truthy(r:IsShown(), "held as long as you move")
    stub.FireEvent("PLAYER_STOPPED_MOVING")
    stub.RunOnUpdate(r, 0.01)
    T.falsy(r.held)
    T.eq(r.label:GetText(), r.def.label, "standing again")
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    T.truthy(r.start, "the shot: the next reload runs")
    T.eq(r.bar:GetValue(), 0)
    T.truthy(r.windLine.on, "the line stays, no blink")
end)

T.test("swing: no Auto Shot line for a class without Auto Shot", function()
    local DUI, ns = login(function() stub.swing.speeds = { 2.6, 0, 3.0 } end, "default")
    DUI:Set("UnitFrames", "swing.stopCue", true)
    stub.RunTimers()
    local r = rows(ns.swing).ranged
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    T.falsy(r.windLine.on)
    T.falsy(r.block)
end)

T.test("swing: the range readout names how far the target is", function()
    local inRange = {}
    local DUI, ns = hunter(function()
        stub.units.target = { name = "Boar", hostile = true, health = 10, maxHealth = 10 }
        _G.UnitCanAttack = function(_, u) local x = stub.units[u]; return x ~= nil and x.hostile == true end
        _G.C_Item.IsItemInRange = function(id) return inRange[id] end
    end)
    DUI:Set("UnitFrames", "swing.rangeText", true)
    stub.RunTimers()
    local r = rows(ns.swing).ranged
    local T_ = Enum.PlayerSwingType
    stub.FireEvent("PLAYER_SWING", 3.0, T_.Ranged)
    local function poll() stub.RunOnUpdate(r.ranger, 1) end
    stub.swing.inRange[T_.MainHand] = true
    poll()
    T.eq(r.label:GetText(), "Melee")
    stub.swing.inRange[T_.MainHand], stub.swing.inRange[T_.Ranged] = false, false
    inRange[17626] = true
    poll()
    T.eq(r.label:GetText(), "Dead zone", "too close to shoot")
    stub.swing.inRange[T_.Ranged] = true
    inRange[17626], inRange[7734] = false, true
    poll()
    T.eq(r.label:GetText(), "30 yd")
    DaylightUI:Set("general", "distance", "meters")
    stub.RunTimers()
    poll()
    T.eq(r.label:GetText(), "27 m", "in meters when picked")
    DaylightUI:Set("general", "distance", "yards")
    stub.RunTimers()
    inRange[7734] = false
    poll()
    T.eq(r.label:GetText(), "Max range", "only Auto Shot reaches")
    stub.swing.inRange[T_.Ranged] = false
    poll()
    T.eq(r.label:GetText(), "Out of range")
    -- The game won't say (secret): back to the bar's name, no error.
    stub.swing.inRange[T_.MainHand] = stub.Secret(true)
    stub.swing.inRange[T_.Ranged] = stub.Secret(true)
    for k in pairs(inRange) do inRange[k] = stub.Secret(true) end
    poll()
    T.eq(r.label:GetText(), r.def.label)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.units.target = nil
    poll()
    T.eq(r.label:GetText(), r.def.label, "no target: the bar's name")
    _G.UnitCanAttack, _G.C_Item.IsItemInRange = nil, nil
end)

T.test("swing: test mode shows the line and a sample range when they're on", function()
    local DUI, ns = hunter()
    DUI:Set("UnitFrames", "swing.stopCue", true)
    DUI:Set("UnitFrames", "swing.rangeText", true)
    stub.RunTimers()
    local h, r = ns.swing, rows(ns.swing).ranged
    ns.Swing.ShowSample(h)
    T.truthy(r.windLine.on)
    T.eq(r.label:GetText(), "30 yd")
    ns.Swing.HideSample(h)
    T.eq(r.label:GetText(), r.def.label)
end)

T.test("swing: a bar detached on its own hides its name and time when switched off", function()
    local _, ns = login()
    local r = rows(ns.swing)
    DaylightUI:Set("UnitFrames", "swing.bars.main.detach", true)
    stub.RunTimers()
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    T.truthy(r.main.label:IsShown(), "name on by default")
    DaylightUI:Set("UnitFrames", "swing.bars.main.showName", false)
    DaylightUI:Set("UnitFrames", "swing.bars.main.showTime", false)
    stub.RunTimers()
    stub.RunOnUpdate(r.main, 0.5)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(r.main.label:IsShown(), "no name")
    T.falsy(r.main.time:IsShown(), "no time")
end)

T.test("swing: attached, a bar's own name and time switches hide its text; the group's switch still turns all off", function()
    local _, ns = login()
    local r = rows(ns.swing)
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    T.falsy(r.main.alone, "attached")
    T.truthy(r.main.label:IsShown()); T.truthy(r.main.time:IsShown())
    DaylightUI:Set("UnitFrames", "swing.bars.main.showName", false)
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(r.main.label:IsShown(), "no name")
    T.truthy(r.main.time:IsShown(), "time stays")
    DaylightUI:Set("UnitFrames", "swing.bars.main.showTime", false)
    stub.RunTimers()
    T.falsy(r.main.time:IsShown(), "no time")
    DaylightUI:Set("UnitFrames", "swing.bars.main.showName", true)
    DaylightUI:Set("UnitFrames", "swing.bars.main.showTime", true)
    DaylightUI:Set("UnitFrames", "swing.showText", false)
    stub.RunTimers()
    T.falsy(r.main.label:IsShown(), "group switch off: no name")
    T.falsy(r.main.time:IsShown(), "group switch off: no time")
end)

T.test("cast bar between the frames: a trapezoid wider at the bottom, the swing bars fanning out under it, each wider", function()
    local _, ns = login()
    DaylightUI:Set("UnitFrames", "playerCastbar.at", "middle")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    local cb, h = ns.playerCastbar, ns.swing
    local Style = DaylightUI.Style
    local p1, rel1, rp1 = cb:GetPoint(1)
    T.eq(p1, "TOPLEFT"); T.eq(rel1, ns.frames.player); T.eq(rp1, "TOPRIGHT", "starts at your frame's end")
    local p2, rel2, rp2 = cb:GetPoint(2)
    T.eq(p2, "TOPRIGHT"); T.eq(rel2, ns.frames.target); T.eq(rp2, "TOPLEFT", "ends at the target frame's")
    local sl = Style.GetSlant(cb)
    T.eq(sl.side, "both", "both ends angled"); T.eq(sl.under, "both", "both leaning under: wider at the bottom")
    T.truthy(cb.middle, "between the frames")
    T.truthy(h.fan, "the swing bars fan out under it")
    T.falsy(h.attached, "not hung under the player frame")
    T.eq(h:GetParent(), h.fanClip, "in the clip they fold out of")
    ns.Swing.ShowSample(h)
    stub.RunTimers()
    local r = rows(h)
    T.truthy(r.main:IsShown() and r.off:IsShown() and r.ranged:IsShown(), "every bar in test mode")
    local rs = Style.GetSlant(r.main)
    T.eq(rs.side, "both"); T.eq(rs.under, "both", "each bar carries the angle down")
    T.truthy(r.off:GetWidth() > r.main:GetWidth() and r.ranged:GetWidth() > r.off:GetWidth(), "each a little wider")
    local _, _, rp = r.main:GetPoint(1)
    T.eq(rp, "TOP", "centered under it")
    -- No cast up: the first bar sits in the cast bar's own spot.
    T.eq(h.room.p, 0, "no cast: raised into the cast bar's spot")
    local _, _, _, _, yIdle = h:GetPoint(1)
    local wIdle = r.main:GetWidth()
    -- A cast starts: they scoot down under it, FAST.
    ns.CastBar.ShowSample(cb, { value = 0.5, text = "Fireball" })
    T.eq(h.room.goal, 1, "a cast up: heading under it")
    stub.RunOnUpdate(h.room.driver, 1)
    T.eq(h.room.p, 1)
    local _, _, _, _, yCast = h:GetPoint(1)
    T.truthy(yCast < yIdle, "lower with a cast up")
    T.truthy(r.main:GetWidth() > wIdle, "wider further down, the angle kept")
    -- The cast ends: back up into its spot.
    ns.CastBar.Stop(cb, true)
    T.eq(h.room.goal, 0, "cast over: rising back")
    stub.RunOnUpdate(h.room.driver, 1)
    local _, _, _, _, yBack = h:GetPoint(1)
    T.eq(yBack, yIdle, "back in the cast bar's spot")
    -- Back under the frame: hung again.
    DaylightUI:Set("UnitFrames", "playerCastbar.at", "below")
    stub.RunTimers()
    T.falsy(h.fan, "no fan")
    T.truthy(h.attached, "hung under the player frame again")
    T.falsy(cb.middle)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: shown always, the bars leave with the unit frames at a campfire and come back after", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 1.8, 3.0 } end, "always")
    local F = DaylightUI.Fade
    local h = ns.swing
    local r = rows(h)
    DaylightUI:Set("UnitFrames", "swing.bars.off.detach", true)
    DaylightUI:Set("UnitFrames", "swing.bars.off.visibility", "always")
    stub.RunTimers()
    T.truthy(h:IsShown(), "the group is up out of combat")
    stub.RunOnUpdate(r.off.pop.driver, 1)
    T.truthy(r.off.pod:IsShown(), "the bar on its own too")
    local function settle(secs)
        for _ = 1, 30 do
            F.Step()
            stub.RunOnUpdate(F.driver, secs / 30)
            stub.Advance(secs / 30)
        end
    end
    F.Hush("campfire", { "ActionBars.", "UnitFrames." })
    settle(4)
    T.eq(h:GetAlpha(), 0, "the group fades with the frames")
    T.eq(r.off.pod:GetAlpha(), 0, "the bar on its own too")
    F.Unhush("campfire")
    settle(2)
    T.eq(h:GetAlpha(), 1, "back")
    T.eq(r.off.pod:GetAlpha(), 1, "back")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing timer: a custom gradient on every hand; a queued attack keeps its own color", function()
    local DUI, ns = login()
    DaylightUI:Set("UnitFrames", "swing.fill", "customGradient")
    stub.RunTimers()
    local main = rows(ns.swing).main
    local tex = main.bar:GetStatusBarTexture()
    T.eq(#DUI.Style.FillStops(tex), 3, "every color of the gradient")
    stub.swing.current["Heroic Strike"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.isnil(DUI.Style.FillStops(tex), "queued: its own color")
    stub.swing.current["Heroic Strike"] = nil
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.eq(#DUI.Style.FillStops(tex), 3, "and back")
end)

T.test("swing: an Opacity & fade card of its own, and the bars fade by it", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 1.8, 3.0 } end, "always")
    local DUI = DaylightUI
    local found
    for id, page in DUI.Options.Pages() do
        if id == "UnitFrames.swing" then
            for _, g in ipairs(page.groups) do
                for _, it in ipairs(g.items or {}) do if it.key == "swing.fade.mode" then found = it end end
            end
        end
    end
    T.truthy(found, "the Visible row on the Swing Timer page")
    T.isnil(found and found.values.float, "no Only when something changes")
    T.eq(DUI:Get("UnitFrames", "swing.fade.mode"), "never", "untouched, nothing changes")
    local h = ns.swing
    local r = rows(h)
    DUI:Set("UnitFrames", "swing.bars.off.detach", true)
    DUI:Set("UnitFrames", "swing.bars.off.visibility", "always")
    DUI:Set("UnitFrames", "swing.fade.mode", "always")
    DUI:Set("UnitFrames", "swing.fade.mouseover", false)
    DUI:Set("UnitFrames", "swing.fade.alpha", 0.25)
    DUI:Set("UnitFrames", "swing.fade.delay", 1)
    stub.RunTimers()
    stub.RunOnUpdate(r.off.pop.driver, 1)
    local F = DUI.Fade
    for _ = 1, 30 do
        F.Step()
        stub.RunOnUpdate(F.driver, 3 / 30)
        stub.Advance(3 / 30)
    end
    T.near(h:GetAlpha(), 0.25, 0.001, "the group faded")
    T.near(r.off.pod:GetAlpha(), 0.25, 0.001, "the bar on its own too")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Under a cast bar given its own angle, the swing bars take its shape, each a
-- box of its own; following, they carry the frame's line on.
T.test("swing: under a cast bar of its own shape, the bars take that shape", function()
    local _, ns = login()
    local Style = DaylightUI.Style
    local function set(k, v) DaylightUI:Set("UnitFrames", k, v); stub.RunTimers() end
    local r = rows(ns.swing)
    T.truthy(Style.GetSlant(r.main).ref, "following: on the frame's own line")
    set("playerCastbar.slantLeft", true)
    set("playerCastbar.slantUnderLeft", true)
    set("playerCastbar.lean", 0.6)
    set("playerCastbar.ownAngle", true)
    local sl = Style.GetSlant(r.main)
    T.eq(sl.side, "both", "the cast bar's two ends")
    T.eq(sl.under, "left", "its flipped left end")
    T.eq(sl.cut, DaylightUI.Pixel.Snap(r.main, r.main:GetHeight() * 0.6), "at its angle, over the bar's own height")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: auto-attack on, a late swing (out of reach, turned away) keeps the bar up, full, until the attack stops", function()
    local _, ns = login(function() stub.swing.speeds = { 2.0, 0, 0 } end, "default")
    local h = ns.swing
    local main = rows(h).main
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.FireEvent("PLAYER_ENTER_COMBAT")
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.truthy(main:IsShown(), "swinging: shown")
    -- The target steps out of reach as the swing lands: no next swing for 3 s.
    stub.FireEvent("PLAYER_SWING_RANGE_UPDATE", Enum.PlayerSwingType.MainHand, false, true)
    for _ = 1, 30 do
        stub.Advance(0.1)
        stub.RunOnUpdate(main, 0.1)
        stub.RunOnUpdate(h.slide.driver, 0.1)
    end
    T.truthy(h:IsShown() and main:IsShown(), "still auto-attacking: the bar stays")
    T.eq(h.slide.goal, 1, "not sliding away")
    T.near(main.bar:GetValue(), 1, 1e-6, "held full: the swing is ready, waiting on reach")
    T.eq(main.time:GetText(), "", "no time while waiting")
    -- Back in reach: the next swing runs on as usual.
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    T.truthy(main.start, "the next swing starts")
    T.near(main.bar:GetValue(), 0, 1e-6, "from empty")
    -- The attack stops (target dead, attack toggled off) while a swing is
    -- waiting: the bar goes.
    stub.Advance(2.1)
    stub.RunOnUpdate(main, 2.1)
    stub.FireEvent("PLAYER_LEAVE_COMBAT")
    stub.Advance(ns.Swing.GRACE)
    stub.RunOnUpdate(main, ns.Swing.GRACE)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(h:IsShown(), "attack off: gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: out of combat the bar sat full with no swing coming, because
-- the attack's stop never reached it. Leaving combat lets a waiting bar go, and
-- out of combat a late swing never waits.
T.test("swing: leaving combat lets a bar waiting on a late swing go, even with no attack-stop event", function()
    local _, ns = login(function() stub.swing.speeds = { 2.0, 0, 0 } end, "default")
    local h = ns.swing
    local main = rows(h).main
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.FireEvent("PLAYER_ENTER_COMBAT")
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    stub.Advance(2.5)
    stub.RunOnUpdate(main, 2.5)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.truthy(main.waiting, "late swing in a fight: waiting full")
    -- The fight ends; PLAYER_LEAVE_COMBAT never comes.
    stub.units.player.combat = false
    stub.FireEvent("PLAYER_REGEN_ENABLED")
    stub.Advance(ns.Swing.GRACE)
    stub.RunOnUpdate(main, ns.Swing.GRACE)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(main.waiting, "no longer waiting")
    T.falsy(h:IsShown(), "out of combat: gone")
    -- Out of combat with the attack flag still on, a swing that runs out
    -- leaves instead of waiting.
    stub.FireEvent("PLAYER_ENTER_COMBAT")
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    stub.Advance(2.5)
    stub.RunOnUpdate(main, 2.5)
    stub.Advance(ns.Swing.GRACE)
    stub.RunOnUpdate(main, ns.Swing.GRACE)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(main.waiting, "out of combat: never waits")
    T.falsy(h:IsShown(), "and goes")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: a reload while auto-attacking still holds a late swing", function()
    local _, ns = login(function()
        stub.swing.speeds = { 2.0, 0, 0 }
        stub.swing.current[6603] = true
        stub.units.player.combat = true
    end, "default")
    local h = ns.swing
    local main = rows(h).main
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    stub.Advance(2.5)
    stub.RunOnUpdate(main, 2.5)
    stub.Advance(ns.Swing.GRACE)
    stub.RunOnUpdate(main, ns.Swing.GRACE)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.truthy(h:IsShown() and main:IsShown(), "the attack was already on: kept")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: Auto Shot on, a late shot keeps the ranged bar up until it stops", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 0, 3.0 } end, "default")
    local h = ns.swing
    local r = rows(h)
    stub.units.player.combat = true
    stub.FireEvent("START_AUTOREPEAT_SPELL")
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    stub.Advance(3.0 + ns.Swing.RANGED_GRACE + 1)
    stub.RunOnUpdate(r.ranged, 3.0 + ns.Swing.RANGED_GRACE + 1)
    stub.Advance(ns.Swing.RANGED_GRACE)
    stub.RunOnUpdate(r.ranged, ns.Swing.RANGED_GRACE)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.truthy(r.ranged:IsShown(), "still shooting: kept")
    stub.FireEvent("STOP_AUTOREPEAT_SPELL")
    stub.Advance(ns.Swing.RANGED_GRACE)
    stub.RunOnUpdate(r.ranged, ns.Swing.RANGED_GRACE)
    stub.RunOnUpdate(h.slide.driver, 1)
    T.falsy(r.ranged:IsShown(), "stopped: gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game: swing, cast a spell, and the bar sat full long after the cast.
-- A cast holds the swing back, so the bar's timing is off and "ready, waiting"
-- is no longer true.
local function fight(speeds)
    local _, ns = login(function() stub.swing.speeds = speeds or { 2.0, 0, 0 } end, "default")
    stub.units.player.combat = true
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    stub.FireEvent("PLAYER_ENTER_COMBAT")
    return ns, ns.swing, rows(ns.swing)
end

local function pass(h, row, seconds)
    for _ = 1, math.floor(seconds / 0.1 + 0.5) do
        stub.Advance(0.1)
        stub.RunOnUpdate(row, 0.1)
        stub.RunOnUpdate(h.slide.driver, 0.1)
    end
end

T.test("swing: a cast during a swing lets the bar go when it runs out, instead of sitting full", function()
    local _, h, r = fight()
    local main = r.main
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    -- A short cast right after the swing, over before the swing is due.
    pass(h, main, 0.3)
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-1", 1464)
    T.truthy(main.start, "the bar runs on through the cast")
    pass(h, main, 1.0)
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player", "Cast-1", 1464)
    pass(h, main, 1.5)
    T.falsy(main.waiting, "not waiting full: the cast pushed the swing back")
    T.falsy(h:IsShown(), "gone until the next swing")
    -- The next swing runs as usual, and with no cast a late one waits again.
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    T.truthy(h:IsShown() and main.start, "the next swing shows")
    pass(h, main, 2.5)
    T.truthy(main.waiting, "no cast this time: a late swing waits full")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: a cast that outlasts the swing, and a channel, never leave the bar full", function()
    local _, h, r = fight()
    local main = r.main
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    pass(h, main, 0.5)
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-1", 2060)
    pass(h, main, 3.0)
    T.falsy(main.waiting, "due mid-cast: not waiting full")
    T.falsy(h:IsShown(), "gone")
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player", "Cast-1", 2060)
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    pass(h, main, 0.5)
    stub.FireEvent("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-2", 740)
    pass(h, main, 3.0)
    T.falsy(main.waiting, "a channel counts too")
    T.falsy(h:IsShown(), "gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: a cast started while the bar waits full lets it go", function()
    local _, h, r = fight()
    local main = r.main
    stub.FireEvent("PLAYER_SWING", 2.0, Enum.PlayerSwingType.MainHand)
    pass(h, main, 2.5)
    T.truthy(main.waiting, "out of reach: waiting full")
    -- Someone else's cast changes nothing.
    stub.FireEvent("UNIT_SPELLCAST_START", "target", "Cast-9", 133)
    pass(h, main, 0.5)
    T.truthy(main.waiting, "the target's cast: still waiting")
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-1", 2060)
    pass(h, main, 0.5)
    T.falsy(main.waiting, "your own cast: no longer waiting")
    T.falsy(h:IsShown(), "gone")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing: a cast during a shot lets the ranged bar go, Auto Shot's own cast doesn't", function()
    local ns, h, r = fight({ 2.6, 0, 3.0 })
    local ranged = r.ranged
    local late = 3.0 + 2 * ns.Swing.RANGED_GRACE
    stub.FireEvent("START_AUTOREPEAT_SPELL")
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    pass(h, ranged, 1.0)
    -- Auto Shot and a wand's Shoot are the swing itself, not a cast over it.
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-1", 75)
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-2", 5019)
    pass(h, ranged, late)
    T.truthy(ranged.waiting, "Auto Shot's own cast: a late shot still waits full")
    stub.FireEvent("PLAYER_SWING", 3.0, Enum.PlayerSwingType.Ranged)
    pass(h, ranged, 1.0)
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-3", 19434)
    pass(h, ranged, late)
    T.falsy(ranged.waiting, "a cast held the shot back: not waiting full")
    T.falsy(ranged:IsShown(), "gone until the next shot")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game on the cast bar above it: hung under the player frame each bar's
-- angled end carries on the frame's slope, well inside the bar this far down,
-- and a fill run to the bar's border looked full before the swing landed.
T.test("swing: a full hung bar ends at its angled edge", function()
    local _, ns = login()
    local Style = DaylightUI.Style
    local h, r = ns.swing, rows(ns.swing)
    T.truthy(h.column and r.main:IsShown(), "hung, the main hand showing")
    local sl = Style.GetSlant(r.main)
    T.truthy(sl and sl.ref and (sl.side == "right" or sl.side == "both"), "its right end is angled")
    local k = sl.cut / sl.ref.height
    local B = h.column.T
    local top = sl.ref.height - r.main:GetHeight() + B
    local want = B * math.sqrt(1 + k * k) + k * top
    T.truthy(want - B > 2, "the edge is well inside the bar")
    local _, _, _, x = r.main.bar:GetPoint(2)
    T.near(-x, want, 0.01, "a full fill ends at the edge, not behind it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The swing timer inside the cast bar (swing.inCast): one bar in the cast
-- bar's spot. The main hand fills it, an off hand splits it in two, a shot
-- takes all of it and a cast covers it.
local function merged(before, visibility)
    local DUI, ns = login(before, visibility)
    DaylightUI:Set("UnitFrames", "swing.inCast", true)
    stub.RunTimers()
    return DUI, ns
end

local function settle(h)
    stub.RunOnUpdate(h.slide.driver, 1)
    stub.RunOnUpdate(h.split.driver, 1)
    stub.RunOnUpdate(h.cover.driver, 1)
end

T.test("swing in the cast bar: off by default; on, one bar in the cast bar's spot and size", function()
    local _, ns = login()
    local h, cb, player = ns.swing, ns.playerCastbar, ns.frames.player
    local Style, Pixel = DaylightUI.Style, DaylightUI.Pixel
    T.eq(DaylightUI:Get("UnitFrames", "swing.inCast"), false, "off unless picked")
    T.truthy(h.attached and not h.merge, "a profile that never picked it: the hung stack as before")
    local r = rows(h)
    local was = { r.main:GetHeight(), select(2, h:GetPoint(1)) }
    DaylightUI:Set("UnitFrames", "swing.inCast", true)
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.eq(h.merge, "hung", "in the hung cast bar's spot")
    T.falsy(h.attached); T.falsy(h.fan); T.falsy(h.together)
    T.eq(r.main:GetParent(), h.inner, "its bars on the piece a cast fades")
    settle(h)
    local f, inL, lift, W, H = ns.CastBar.BoxOut(cb)
    T.eq(f, player)
    local p, rel, rp, x, y = h:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, player); T.eq(rp, "BOTTOMLEFT")
    T.near(x, inL, 1e-6); T.near(y, lift, 1e-6, "where the cast bar sits when it is out")
    T.near(h:GetWidth(), W, 1e-6, "as wide as it")
    T.near(r.main:GetHeight(), H, 1e-6, "as tall as it")
    T.near(r.main:GetWidth(), W, 1e-6, "one hand: the whole bar")
    T.truthy(DaylightUI.Movers.Get("unitframes.swing").suspended, "no handle of its own")
    T.eq(h:GetScale(), cb:GetScale(), "the cast bar's scale")
    T.eq(h:GetFrameStrata(), cb:GetFrameStrata(), "its layer")
    -- Its angled end is the frame's own line, as a box of its own.
    local sl = Style.GetSlant(r.main)
    T.eq(sl.side, "right"); T.falsy(sl.ref, "a box of its own")
    local fH = player:GetHeight()
    local k = (player.endCut or player.cut) / fH
    T.near(sl.cut, Pixel.Snap(r.main, H * k), 1e-6, "at the frame's angle")
    local _, inR = ns.CastBar.EdgeInset(player, cb.column.fH - cb.column.lift)
    T.near(player:GetWidth() - (inL + W), inR, 1e-6, "its top corner on the frame's edge line")
    T.falsy(r.off:IsShown()); T.falsy(r.ranged:IsShown())
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    T.truthy(r.main.start, "the main hand's swing fills it")
    -- Off again: exactly the hung stack.
    DaylightUI:Set("UnitFrames", "swing.inCast", false)
    stub.RunTimers()
    T.falsy(h.merge); T.truthy(h.attached and h.column, "hung under the frame again")
    T.eq(r.main:GetParent(), h); T.eq(h.inner:GetAlpha(), 1)
    T.truthy(Style.GetSlant(r.main).ref, "on the frame's line again")
    T.eq(r.main:GetHeight(), was[1], "its own height again")
    T.eq(select(2, h:GetPoint(1)), was[2], "hung from the same piece")
    T.falsy(h.mergeBox:IsShown()); T.falsy(h.mergeSeam:IsShown())
    T.falsy(Style.GetShell(r.main).opts.noBorder, "its own border again")
    -- The cast bar switched off: nothing to sit in.
    DaylightUI:Set("UnitFrames", "swing.inCast", true)
    DaylightUI:Set("UnitFrames", "playerCastbar.enabled", false)
    stub.RunTimers()
    T.falsy(h.merge, "no cast bar: its own bars")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: one handle, the cast bar's, in every cast bar spot", function()
    for _, at in ipairs({ "above", "middle", "free" }) do
        local _, ns = merged()
        DaylightUI:Set("UnitFrames", "playerCastbar.at", at)
        if at == "free" then
            DaylightUI:Set("UnitFrames", "playerCastbar.slant", true)
            DaylightUI:Set("UnitFrames", "playerCastbar.slantUnder", true)
        end
        stub.RunTimers()
        local h, cb = ns.swing, ns.playerCastbar
        local Style = DaylightUI.Style
        T.eq(h.merge, "box", at)
        local _, rel = h:GetPoint(1)
        T.eq(rel, cb, at .. ": laid on the cast bar's own box")
        T.eq(h:GetNumPoints(), 2, at)
        T.eq(h:GetFrameStrata(), cb:GetFrameStrata(), at .. ": its layer")
        T.eq(h:GetScale(), cb:GetScale(), at .. ": its scale")
        T.near(rows(h).main:GetHeight(), cb:GetHeight(), 1e-6, at .. ": its height")
        T.truthy(DaylightUI.Movers.Get("unitframes.swing").suspended, at .. ": no handle of its own")
        local sl, cs = Style.GetSlant(rows(h).main), Style.GetSlant(cb)
        T.eq(sl and sl.side, cs and cs.side, at .. ": its ends")
        T.eq(sl and sl.under, cs and cs.under, at .. ": leaning its way")
        if at ~= "above" then T.truthy(sl and sl.side, at .. ": angled") end
        T.eq(h:GetParent(), h.boxClip, at .. ": it comes out of its own box")
        T.falsy(ns.UF.BarUnder(ns.frames.player), at .. ": nothing hangs under the player frame for its icons to clear")
        T.eq(#stub.errors, 0, at .. ": " .. tostring(stub.errors[1]))
    end
end)

T.test("swing in the cast bar: an off hand splits it in two at the bar's angle, borders overlapping", function()
    local _, ns = merged(function() stub.swing.speeds = { 2.6, 1.8, 0 } end)
    local h = ns.swing
    local r = rows(h)
    local Style, Pixel = DaylightUI.Style, DaylightUI.Pixel
    T.truthy(r.main:IsShown() and r.off:IsShown(), "both hands")
    T.falsy(r.ranged:IsShown())
    settle(h)
    T.eq(h.split.p, 1, "split")
    local W, H = h:GetWidth(), r.main:GetHeight()
    local B = Pixel.Px(h, ns.Swing.BorderOf(h))
    local sm, so = Style.GetSlant(r.main), Style.GetSlant(r.off)
    local cut = sm.cut
    T.truthy(cut > 0, "an angled seam")
    T.near(cut, Pixel.Snap(h, H * (ns.frames.player.endCut or ns.frames.player.cut) / ns.frames.player:GetHeight()), 1e-6, "at the bar's angle")
    local _, _, _, offLeft = r.off:GetPoint(1)
    local mainRight = r.main:GetWidth()
    T.near(mainRight - offLeft, cut + B, 1, "the two slanted borders lie on each other")
    T.near((mainRight + offLeft) / 2, W / 2, 1, "the seam in the middle")
    T.near(offLeft + r.off:GetWidth(), W, 1e-6, "the off hand runs to the bar's end")
    T.eq(sm.side, "right"); T.falsy(sm.under, "the main hand ends in the seam")
    T.eq(so.side, "both"); T.eq(so.under, "left", "the off hand starts parallel to it and ends as the bar does")
    T.eq(so.cut, cut, "one angle")
    T.falsy(sm.ref); T.falsy(so.ref)
    -- One frame draws the whole bar's border, back, glow and shadow, as the
    -- cast bar draws its own. The halves are only their fills.
    local box, cbShell = h.mergeBox, Style.GetShell(ns.playerCastbar)
    T.truthy(box and box:IsShown(), "one border for the whole bar")
    T.near(box:GetWidth(), W, 1e-6); T.near(box:GetHeight(), H, 1e-6)
    local bs = Style.GetShell(box)
    T.falsy(bs.opts.noBorder); T.falsy(bs.opts.noBackground)
    T.truthy(type(cbShell.opts.glowFrom) == "table", "the cast bar names its glow part")
    T.eq(bs.opts.glowFrom, cbShell.opts.glowFrom, "the cast bar's own border glow")
    T.eq(bs.opts.borderPx, cbShell.opts.borderPx); T.eq(bs.opts.shadowPx, cbShell.opts.shadowPx)
    T.eq(Style.GetSlant(box).side, "right", "shaped like the whole bar")
    T.near(Style.GetSlant(box).cut, cut, 1e-6)
    T.truthy(box:GetFrameLevel() < r.main:GetFrameLevel(), "under the fills")
    for _, row in ipairs({ r.main, r.off }) do
        local o = Style.GetShell(row).opts
        T.truthy(o.noBorder and o.noBackground and o.glowOff, row.def.key .. ": a fill, no border or glow of its own")
        T.eq(o.shadowPx, 0, row.def.key .. ": no shadow over its neighbor")
    end
    -- The seam: one border wide, where the two fills' edges lie on each other.
    local seam = h.mergeSeam
    T.truthy(seam and seam:IsShown(), "a seam between them")
    local _, _, _, seamX = seam:GetPoint(1)
    T.near(seamX, offLeft, 1e-6); T.near(seam:GetWidth(), cut + B, 1e-6, "its two edges are one line")
    local ss = Style.GetSlant(seam)
    T.eq(ss.side, "both"); T.eq(ss.under, "left"); T.near(ss.cut, cut, 1e-6, "leaning like the bar's end")
    local so2 = Style.GetShell(seam).opts
    T.truthy(so2.noBackground and so2.noLit and so2.glowOff, "only its border shows")
    -- Cut off at the bar's own border: it never crosses the top or bottom band.
    local cut2 = seam:GetParent()
    T.truthy(cut2 ~= h.inner and rawget(cut2, "__clips"), "inside a piece that cuts it")
    local one = Pixel.Px(h, 1)
    local _, _, _, _, top = cut2:GetPoint(1)
    T.near(-top, B - one, 1e-6, "from the top border's inner line")
    T.near(cut2:GetHeight(), H - 2 * (B - one), 1e-6, "to the bottom border's")
    T.eq(so2.shadowPx, 0)
    T.truthy(r.main.label:IsShown() and r.off.label:IsShown() and r.off.time:IsShown(), "a name and a time in each half")
    T.eq(r.main.label:GetNumPoints(), 2, "the name ends before the time")
    T.truthy(r.off.textOn ~= false, "the off hand's text is up")
    stub.FireEvent("PLAYER_SWING", 1.8, Enum.PlayerSwingType.OffHand)
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    T.truthy(r.main.start and r.off.start, "each swing on its own half")
    -- A queued attack and reach still show on the halves.
    stub.swing.current["Heroic Strike"] = true
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    T.eq(r.main.label:GetText(), "Heroic Strike")
    stub.swing.current["Heroic Strike"] = nil
    stub.FireEvent("ACTIONBAR_UPDATE_STATE")
    stub.FireEvent("PLAYER_SWING_RANGE_UPDATE", Enum.PlayerSwingType.OffHand, false, true)
    T.truthy(r.off.outOfRange, "out of reach on its half")
    T.falsy(r.main.outOfRange)
    -- A bar on its own with a flipped right end: the seam leans with it.
    DaylightUI:Set("UnitFrames", "playerCastbar.at", "free")
    DaylightUI:Set("UnitFrames", "playerCastbar.slant", true)
    DaylightUI:Set("UnitFrames", "playerCastbar.slantUnder", true)
    stub.RunTimers()
    settle(h)
    sm, so = Style.GetSlant(r.main), Style.GetSlant(r.off)
    T.eq(sm.side, "right"); T.eq(sm.under, "right", "the main hand's end leans under like the bar's")
    T.eq(so.side, "both"); T.eq(so.under, "right", "the off hand: a normal left end, the bar's flipped right end")
    -- No angles anywhere: a straight seam, one border wide.
    DaylightUI:Set("UnitFrames", "playerCastbar.slant", false)
    DaylightUI:Set("UnitFrames", "look.slant", 0)
    stub.RunTimers()
    settle(h)
    T.isnil(Style.GetSlant(r.main).side, "straight")
    local _, _, _, ox = r.off:GetPoint(1)
    T.near(r.main:GetWidth() - ox, Pixel.Px(h, ns.Swing.BorderOf(h)), 1, "overlapping by the border")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: the off half grows in from the right and closes again, fast", function()
    local _, ns = merged(function() stub.swing.speeds = { 2.6, 1.8, 0 } end, "default")
    local h = ns.swing
    local r = rows(h)
    local M = DaylightUI.Motion
    local T_ = Enum.PlayerSwingType
    stub.FireEvent("PLAYER_SWING", 2.6, T_.MainHand)
    settle(h)
    T.truthy(h:IsShown() and r.main:IsShown()); T.falsy(r.off:IsShown())
    T.eq(h.split.p, 0); T.near(r.main:GetWidth(), h:GetWidth(), 1e-6, "one hand: the whole bar")
    T.falsy(h.mergeSeam:IsShown(), "no seam on one bar")
    stub.FireEvent("PLAYER_SWING", 1.8, T_.OffHand)
    T.truthy(r.off:IsShown())
    T.truthy(h.mergeSeam:IsShown(), "the seam comes in with the off hand")
    T.eq(h.split.goal, 1, "heading apart at once")
    T.eq(h.split.dur, M.FAST, "fast: a fight never waits")
    stub.RunOnUpdate(h.split.driver, M.FAST / 2)
    local w = r.off:GetWidth()
    T.truthy(w > 0 and w < h:GetWidth() / 2, "partway: " .. tostring(w))
    T.eq(r.off.textOn, false, "no text on a sliver")
    stub.RunOnUpdate(h.split.driver, 1)
    T.eq(r.off.textOn, true, "its name and time once there's room")
    T.falsy(h.split.driver:IsShown(), "nothing runs once it has settled")
    -- The off-hand weapon comes off mid-swing: the bar closes over it.
    stub.swing.speeds = { 2.6, 0, 0 }
    stub.FireEvent("WEAPON_SLOT_CHANGED")
    T.eq(h.split.goal, 0, "closing")
    T.truthy(r.off:IsShown(), "still there while it closes")
    T.falsy(r.off.start, "its swing is over")
    stub.RunOnUpdate(h.split.driver, 1)
    T.falsy(r.off:IsShown(), "gone")
    T.falsy(h.mergeSeam:IsShown(), "and the seam with it")
    T.near(r.main:GetWidth(), h:GetWidth(), 1e-6, "the main hand has the bar")
    T.truthy(r.main.start, "its swing kept running")
    -- Motion off: no slide.
    stub.swing.speeds = { 2.6, 1.8, 0 }
    DaylightUI:Set("general", "motion", false)
    stub.RunTimers()
    stub.FireEvent("WEAPON_SLOT_CHANGED")
    stub.FireEvent("PLAYER_SWING", 1.8, T_.OffHand)
    T.eq(h.split.p, 1, "snapped apart")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: in a PvP match both swings land in one frame, off hand first, speeds hidden", function()
    -- Real weapons in both hands: in a match the speeds are hidden, so the slots decide.
    local undo = gear({ [16] = { "sword", 2 }, [17] = { "dagger", 2 } })
    local _, ns = merged(nil, "default")
    local h = ns.swing
    local r = rows(h)
    stub.SetRestriction("PvPMatch", true)
    stub.EnterCombat()
    stub.swing.speeds = { stub.Secret(2.6), stub.Secret(1.8), stub.Secret(0) }
    stub.FireEvent("UNIT_ATTACK_SPEED", "player")
    stub.FireEvent("PLAYER_SWING", 1.8, Enum.PlayerSwingType.OffHand)
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    settle(h)
    undo()
    stub.SetRestriction("PvPMatch", false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.truthy(r.main:IsShown() and r.off:IsShown(), "both halves")
    T.truthy(r.main.start and r.off.start, "both running")
    T.eq(h.split.p, 1)
    local _, _, _, ox = r.off:GetPoint(1)
    T.truthy(ox > 0 and ox < r.main:GetWidth(), "the main hand on the left, whichever swung first")
end)

T.test("swing in the cast bar: a shot takes the whole bar, a melee swing takes it back", function()
    local _, ns = merged(function()
        stub.units.player.class = "HUNTER"
        stub.swing.speeds = { 2.6, 1.8, 3.0 }
    end)
    DaylightUI:Set("UnitFrames", "swing.stopCue", true)
    stub.RunTimers()
    local h = ns.swing
    local r = rows(h)
    local T_ = Enum.PlayerSwingType
    settle(h)
    T.truthy(r.main:IsShown() and r.off:IsShown(), "melee until a shot is fired")
    T.falsy(r.ranged:IsShown())
    stub.FireEvent("PLAYER_SWING", 3.0, T_.Ranged)
    settle(h)
    T.truthy(r.ranged:IsShown()); T.falsy(r.main:IsShown()); T.falsy(r.off:IsShown())
    T.near(r.ranged:GetWidth(), h:GetWidth(), 1e-6, "the whole bar")
    T.eq(h.split.p, 0, "one bar")
    T.truthy(r.ranged.start, "the shot runs")
    T.truthy(r.ranged.windLine.on, "its Auto Shot line across the whole bar")
    stub.FireEvent("PLAYER_SWING", 2.6, T_.MainHand)
    settle(h)
    T.truthy(r.main:IsShown() and r.main.start, "the newest swing's side")
    T.falsy(r.ranged:IsShown())
    stub.FireEvent("PLAYER_SWING", 3.0, T_.Ranged)
    settle(h)
    T.truthy(r.ranged:IsShown() and r.ranged.start, "and back")
    T.falsy(r.main:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: a cast covers it in place and it comes back; an interrupt's hold keeps it covered", function()
    local _, ns = merged(nil, "always")
    local h, cb = ns.swing, ns.playerCastbar
    local M = DaylightUI.Motion
    settle(h)
    T.truthy(h:IsShown(), "up")
    local _, _, _, x0, y0 = h:GetPoint(1)
    local cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) }
    stub.units.player.cast = cast
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.truthy(cb:IsShown())
    T.eq(cb.slide.p, 1, "out at once: no slide across the swings")
    T.eq(h.cover.goal, 1, "the swings give way")
    T.eq(h.cover.dur, M.FAST)
    stub.RunOnUpdate(h.cover.driver, 1)
    T.eq(h.inner:GetAlpha(), 0, "faded under the cast")
    local _, _, _, x1, y1 = h:GetPoint(1)
    T.eq(x1, x0); T.eq(y1, y0, "never pushed down")
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.eq(cb.slide.goal, 1, "the cast bar goes in place, not back across them")
    T.eq(h.cover.goal, 0)
    stub.RunOnUpdate(h.cover.driver, 1)
    T.eq(h.inner:GetAlpha(), 1, "the swings are back")
    -- Interrupted: the red hold stays over them, a swing landing meanwhile too.
    stub.units.player.cast = cast
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    stub.RunOnUpdate(h.cover.driver, 1)
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
    T.truthy(cb.holding, "held")
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    T.eq(h.cover.goal, 1, "still covered")
    T.eq(h.inner:GetAlpha(), 0)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: a cast with no swing up slides out from under the frame as before", function()
    local _, ns = merged(nil, "default")
    local h, cb = ns.swing, ns.playerCastbar
    T.falsy(h:IsShown(), "nothing swinging")
    stub.units.player.cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.truthy(cb:IsShown())
    T.eq(cb.slide.goal, 1); T.truthy(cb.slide.p < 1, "sliding out")
    stub.RunOnUpdate(cb.slide.driver, 1)
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.eq(cb.slide.goal, 0, "and back under")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: test mode shows the two halves and the sample cast steps aside", function()
    local DUI, ns = merged(function() stub.swing.speeds = { 2.6, 1.8, 3.0 } end, "default")
    local h, cb = ns.swing, ns.playerCastbar
    local r = rows(h)
    T.truthy(DUI.SetTestMode(true))
    T.truthy(h:IsShown(), "up in test mode")
    T.truthy(r.main:IsShown() and r.off:IsShown(), "both hands")
    T.falsy(r.ranged:IsShown(), "melee has the bar")
    T.eq(h.split.goal, 1, "split")
    T.near(r.main.bar:GetValue(), ns.Swing.SAMPLE.main[1], 1e-6)
    T.near(r.off.bar:GetValue(), ns.Swing.SAMPLE.off[1], 1e-6)
    T.falsy(cb.test, "no sample cast over it")
    T.eq(h.inner:GetAlpha(), 1, "not covered")
    DUI.SetTestMode(false)
    T.falsy(r.main.start)
    -- Out of the cast bar the sample cast is back.
    DaylightUI:Set("UnitFrames", "swing.inCast", false)
    stub.RunTimers()
    T.truthy(DUI.SetTestMode(true))
    T.truthy(cb.test, "the sample cast as before")
    T.truthy(r.ranged:IsShown(), "and every bar in the stack")
    DUI.SetTestMode(false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- An instant that starts the global cooldown (Forever's spell 29515). Returns
-- a function that puts the game's own calls back.
local function instants()
    local saved = { C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration, C_Spell.IsAutoRepeatSpell,
                    C_Spell.GetSpellTexture, stub.spells }
    stub.spells = { [2136] = { name = "Fire Blast" } }
    C_Spell.GetSpellCooldown = function(id)
        local on = id == 29515
        return { isActive = on, isEnabled = true, startTime = on and GetTime() or 0, duration = on and 1.5 or 0 }
    end
    C_Spell.GetSpellCooldownDuration = function(id)
        if id ~= 29515 then return nil end
        local d = C_DurationUtil.CreateDuration()
        d:SetTimeSpan(GetTime(), GetTime() + 1.5)
        return d
    end
    C_Spell.IsAutoRepeatSpell = function() return false end
    C_Spell.GetSpellTexture = function(id) return 1000 + id end
    stub.units.player.cast, stub.units.player.channel = nil, nil
    return function()
        C_Spell.GetSpellCooldown, C_Spell.GetSpellCooldownDuration, C_Spell.IsAutoRepeatSpell = saved[1], saved[2], saved[3]
        C_Spell.GetSpellTexture, stub.spells = saved[4], saved[5]
    end
end

T.test("swing in the cast bar: a swing on the bar keeps an instant off it", function()
    local _, ns = merged(nil, "always")
    local h, cb = ns.swing, ns.playerCastbar
    DaylightUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    settle(h)
    local undo = instants()
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 2136)
    local shown, instant, cover = cb:IsShown(), cb.instant, h.cover.goal
    -- Out of the cast bar the same press shows, as before.
    DaylightUI:Set("UnitFrames", "swing.inCast", false)
    stub.RunTimers()
    stub.Advance(1)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 2136)
    local outside = cb.instant
    undo()
    T.isnil(instant, "no instant over the swings")
    T.falsy(shown, "the cast bar stays away")
    T.eq(cover, 0, "the swings stay up")
    T.truthy(outside, "with its own bars the instant shows as before")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: an instant shows while the bar is empty, and a swing takes the bar back", function()
    local _, ns = merged(nil, "default")
    local h, cb = ns.swing, ns.playerCastbar
    DaylightUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    settle(h)
    T.falsy(h:IsShown(), "nothing swinging: the bar is empty")
    local undo = instants()
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 2136)
    local shown, instant = cb:IsShown(), cb.instant
    -- The first swing lands in the middle of the global cooldown.
    stub.Advance(0.4)
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    local after, up, cover, swings = cb.instant, cb.up, h.cover.goal, h:IsShown()
    -- A failed press while it swings must not bring the instant back.
    stub.FireEvent("UNIT_SPELLCAST_FAILED", "player", "Cast-9", 2136)
    local again = cb.instant
    -- And the next instant, pressed mid-swing, stays off the bar.
    stub.Advance(1)
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 2136)
    local second = cb.instant
    undo()
    T.truthy(instant, "the instant has the empty bar")
    T.truthy(shown, "the cast bar is out for it")
    T.isnil(after, "the swing took the bar")
    T.falsy(up, "the cast bar is leaving")
    T.eq(cover, 0, "nothing covers the swing")
    T.truthy(swings, "the swing is up")
    T.isnil(again, "a failed press doesn't bring it back")
    T.isnil(second, "nor does the next instant, mid-swing")
    stub.RunOnUpdate(h.cover.driver, 1)
    T.eq(h.inner:GetAlpha(), 1, "the swing at full")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: hands detached on their own join the one bar, and go back when it is switched off", function()
    local _, ns = login(function() stub.swing.speeds = { 2.6, 1.8, 0 } end, "default")
    local h, cb = ns.swing, ns.playerCastbar
    local r = rows(h)
    local Movers = DaylightUI.Movers
    -- Both hands on handles of their own, sized by hand, and instants on.
    DaylightUI:Set("UnitFrames", "swing.bars.main.detach", true)
    DaylightUI:Set("UnitFrames", "swing.bars.main.width", 200)
    DaylightUI:Set("UnitFrames", "swing.bars.off.detach", true)
    DaylightUI:Set("UnitFrames", "swing.bars.off.width", 110)
    DaylightUI:Set("UnitFrames", "casts.instant", true)
    stub.RunTimers()
    T.truthy(r.main.alone and r.off.alone, "on their own to start with")
    T.eq(r.main:GetParent(), r.main.pod)
    DaylightUI:Set("UnitFrames", "swing.inCast", true)
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    T.falsy(r.main.alone, "the main hand is in the one bar"); T.falsy(r.off.alone, "and the off hand")
    T.eq(r.main:GetParent(), h.inner); T.eq(r.off:GetParent(), h.inner)
    T.falsy(r.main.pod:IsShown()); T.falsy(r.off.pod:IsShown(), "their own pieces are away")
    T.truthy(Movers.Get(ns.Swing.MOVERS.main).suspended, "no handle of its own while inside")
    T.truthy(Movers.Get(ns.Swing.MOVERS.off).suspended)
    -- Mid swing with both hands: the bar is theirs, split in two.
    stub.FireEvent("PLAYER_SWING", 2.6, Enum.PlayerSwingType.MainHand)
    stub.FireEvent("PLAYER_SWING", 1.8, Enum.PlayerSwingType.OffHand)
    settle(h)
    T.truthy(h:IsShown(), "the one bar is up")
    T.truthy(r.main:IsShown() and r.off:IsShown(), "both halves")
    T.eq(h.split.p, 1, "split")
    T.near(r.main:GetHeight(), select(5, ns.CastBar.BoxOut(cb)), 1e-6, "at the cast bar's height, not its own")
    T.truthy(DaylightUI.Style.GetShell(r.main).opts.noBorder, "a fill inside the box's one border")
    -- An instant pressed mid swing stays off the bar.
    local undo = instants()
    stub.FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 2136)
    local instant, cover = cb.instant, h.cover.goal
    undo()
    T.isnil(instant, "no instant over the swings")
    T.eq(cover, 0, "the swings stay up")
    -- Switched off: each hand is back on its own handle, as it was set.
    DaylightUI:Set("UnitFrames", "swing.inCast", false)
    stub.RunTimers()
    T.eq(DaylightUI:Get("UnitFrames", "swing.bars.main.detach"), true, "its detach switch was never touched")
    T.truthy(r.main.alone and r.off.alone, "on their own again")
    T.eq(r.main:GetParent(), r.main.pod); T.eq(r.off:GetParent(), r.off.pod)
    T.near(r.main.pod:GetWidth(), 200, 1, "its own width"); T.near(r.off.pod:GetWidth(), 110, 1)
    T.isnil(DaylightUI.Style.GetShell(r.main).opts.noBorder, "its own border again")
    T.falsy(Movers.Get(ns.Swing.MOVERS.main).suspended, "and its handle")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Which end a bar's moving fill edge is angled at ("left", "right" or nil).
local function fillEdge(bar)
    local tex = bar:GetStatusBarTexture()
    for i = 1, tex:GetNumMaskTextures() do
        local m = tex:GetMaskTexture(i)
        if m.cutting and m.added and m.side then return m.side end
    end
end

T.test("swing in the cast bar: the weapon icon and fill right to left work in the one bar", function()
    local _, ns = merged(function() stub.swing.speeds = { 2.6, 1.8, 0 } end)
    local h = ns.swing
    local r = rows(h)
    local Pixel = DaylightUI.Pixel
    settle(h)
    T.eq(h.split.p, 1, "two hands share the bar")
    -- Hung under the frame on its own bars, neither applies. Inside the cast bar both do.
    T.falsy(r.main.icon:IsShown(), "no icon until it is switched on")
    T.eq(r.main.bar.__reverse, false)
    T.eq(fillEdge(r.main.bar), "right", "the main hand's fill runs toward the seam")
    DaylightUI:Set("UnitFrames", "swing.showIcon", true)
    stub.RunTimers()
    settle(h)
    local B = Pixel.Px(h, ns.Swing.BorderOf(h))
    local H = r.main:GetHeight()
    T.truthy(r.main.icon:IsShown(), "the main hand's weapon"); T.truthy(r.off.icon:IsShown(), "and the off hand's")
    T.eq(r.main.icon.__texture, "tex:16"); T.eq(r.off.icon.__texture, "tex:17")
    T.near(r.main.icon:GetWidth(), H - 2 * B, 1e-6, "as tall as the fill"); T.near(r.main.icon:GetHeight(), H - 2 * B, 1e-6)
    local p, rel, rp, x, y = r.main.icon:GetPoint(1)
    T.eq(p, "TOPLEFT"); T.eq(rel, r.main); T.eq(rp, "TOPLEFT")
    T.near(x, B + (r.main.leftCut or 0), 1e-6, "at the start of its half"); T.near(y, -B, 1e-6)
    -- The off hand's half starts at the seam: its icon stands past the seam's angle.
    local seam = DaylightUI.Style.GetSlant(r.off).cut
    T.truthy(seam > 0 and r.off.leftCut == seam, "the off hand's left end is the seam")
    local _, orel, _, ox = r.off.icon:GetPoint(1)
    T.eq(orel, r.off); T.near(ox, B + seam, 1e-6, "past the seam")
    -- Each name starts past its icon.
    local _, _, _, lx = r.off.label:GetPoint(1)
    T.near(lx, ns.CastBar.PAD + r.off.iconLead + seam, 1e-6, "the name clears the icon")
    T.near(r.off.iconLead, H - 2 * B, 1e-6)
    -- Right to left: both halves fill from their right, the moving edge at the left end's angle.
    DaylightUI:Set("UnitFrames", "swing.reverseFill", true)
    stub.RunTimers()
    settle(h)
    T.eq(r.main.bar.__reverse, true); T.eq(r.off.bar.__reverse, true)
    T.eq(fillEdge(r.off.bar), "left", "the off hand's fill runs toward the seam")
    local ml = DaylightUI.Style.GetSlant(r.main)
    local mainLeft = ml and (ml.side == "left" or ml.side == "both")
    T.eq(fillEdge(r.main.bar), mainLeft and "left" or nil, "the main hand's toward the bar's own left end")
    -- One hand alone, and a shot: the same switches on the whole bar.
    stub.swing.speeds = { 2.6, 0, 0 }
    stub.FireEvent("UNIT_ATTACK_SPEED", "player")
    stub.RunTimers()
    settle(h)
    T.truthy(r.main.icon:IsShown()); T.eq(r.main.bar.__reverse, true)
    -- Out of the cast bar, hung under the frame: neither applies, as before.
    DaylightUI:Set("UnitFrames", "swing.inCast", false)
    stub.RunTimers()
    T.falsy(r.main.icon:IsShown(), "hung on its own bars: no icon, as before")
    T.eq(r.main.bar.__reverse, false, "and left to right, as before")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: the cast bar leaves at its fast fade, and the next cast is up at once", function()
    local _, ns = merged(nil, "always")
    local h, cb = ns.swing, ns.playerCastbar
    local function run(n)
        local d = DaylightUI.Motion.Driver()
        for _ = 1, n do if d then stub.RunOnUpdate(d, 1 / 60) end end
    end
    settle(h)
    local cast = { name = "X", notInterruptible = false, duration = stub.Duration(1) }
    stub.units.player.cast = cast
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.eq(cb:GetAlpha(), 1, "up at once")
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    T.truthy(cb:IsShown(), "still going")
    run(3)
    T.truthy(cb:GetAlpha() > 0 and cb:GetAlpha() < 1, "fading where it stands: " .. tostring(cb:GetAlpha()))
    T.eq(cb.slide.p, 1, "never sliding back across the swings")
    stub.units.player.cast = cast
    stub.FireEvent("UNIT_SPELLCAST_START", "player")
    T.eq(cb:GetAlpha(), 1, "the next cast: at once, at full")
    T.eq(h.cover.goal, 1)
    run(30)
    T.truthy(cb:IsShown()); T.eq(cb:GetAlpha(), 1, "the old fade doesn't finish it off")
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player")
    run(30)
    stub.RunOnUpdate(h.cover.driver, 1)
    T.falsy(cb:IsShown(), "gone")
    T.eq(h.inner:GetAlpha(), 1, "and the swings have the bar again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing in the cast bar: settings saved before it existed keep their own swing bars", function()
    local DUI, ns = stub.Load({ module = true, before = function()
        stub.units.player = { name = "Daylight", isPlayer = true, class = "WARRIOR", health = 50, maxHealth = 50 }
        DaylightUIDB = { version = 1, general = {}, positions = {},
                         modules = { UnitFrames = { swing = { visibility = "combat", height = 12 } } } }
    end })
    stub.RunTimers()
    local h = ns.swing
    T.eq(DUI:Get("UnitFrames", "swing.inCast"), false, "never switched on for them")
    T.falsy(h.merge)
    T.truthy(h.attached and h.column, "hung under the frame as before")
    T.eq(rows(h).main:GetParent(), h)
    T.falsy(ns.playerCastbar.covers, "the cast bar slides and shows instants as before")
    T.falsy(DaylightUI.Movers.Get("unitframes.swing").suspended ~= true and h.attached, "no handle while hung, as before")
    stub.FireEvent("PLAYER_LOGOUT")
    local saved
    for _, p in pairs(DaylightUIDB.profileData or {}) do
        local s = p.modules and p.modules.UnitFrames and p.modules.UnitFrames.swing
        if s then saved = s end
    end
    T.truthy(saved, "their swing settings are still there")
    T.eq(saved.height, 12); T.isnil(saved.inCast, "nothing written for them")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("swing timer options: inside the cast bar grays the rows it replaces; Show instant casts stays live", function()
    local DUI = login()
    local O = DUI.Options
    local function row(key)
        local r = O.FindRow("UnitFrames", key)
        T.truthy(r, key .. ": a row")
        return r
    end
    local function gray(key)
        local r = row(key)
        return O.IsDisabled(r.page, r.item)
    end
    local sw = row("swing.inCast").item
    T.eq(sw.type, "toggle"); T.eq(sw.label, "Swing timer inside the cast bar")
    T.truthy(type(sw.desc) == "string" and sw.desc:find("cast bar", 1, true), "it says what it does")
    local items = O.GetPage("UnitFrames.swing").groups[1].items
    for i, item in ipairs(items) do
        if item.key == "swing.visibility" then T.eq(items[i + 1].key, "swing.inCast", "right under the visibility menu") end
    end
    T.falsy(gray("swing.inCast"))
    -- Detached as a group with angled ends and a border of its own: every row of its own is live.
    DUI:Set("UnitFrames", "swing.attach", false)
    DUI:Set("UnitFrames", "swing.slant", true)
    DUI:Set("UnitFrames", "swing.shell.own", true)
    DUI:Set("UnitFrames", "casts.instant", true)
    local replaced = { "swing.attach", "swing.width", "swing.height", "swing.spacing", "swing.growUp", "swing.slantLeft",
                       "swing.slant", "swing.ownAngle", "swing.strata",
                       "swing.shell.own", "swing.shell.borderPx", "swing.shell.shadowPx" }
    local kept = { "swing.visibility", "swing.textSize", "swing.media.bar", "swing.media.font", "swing.fill",
                   "swing.mainHand", "swing.offHand", "swing.ranged", "swing.showText", "swing.queue",
                   "swing.showIcon", "swing.reverseFill" }
    for _, key in ipairs(replaced) do T.falsy(gray(key), key .. ": live with the swing timer on its own") end
    DUI:Set("UnitFrames", "swing.inCast", true)
    for _, key in ipairs(replaced) do T.truthy(gray(key), key .. ": the cast bar decides it now") end
    for _, key in ipairs(kept) do T.falsy(gray(key), key .. ": still the swing timer's own") end
    T.falsy(gray("casts.instant"), "instants still show while the bar is empty")
    -- The icon and fill direction rest while the bars hang under the frame, and work inside the cast bar.
    DUI:Set("UnitFrames", "swing.attach", true)
    T.falsy(gray("swing.showIcon"), "the weapon icon works in the one bar"); T.falsy(gray("swing.reverseFill"))
    T.truthy(row("swing.showIcon").item.desc:find("inside the cast bar", 1, true), "and its row says so")
    T.truthy(row("swing.reverseFill").item.desc:find("inside the cast bar", 1, true))
    DUI:Set("UnitFrames", "swing.inCast", false)
    T.truthy(gray("swing.showIcon"), "hung under the frame: no icon, as before"); T.truthy(gray("swing.reverseFill"))
    DUI:Set("UnitFrames", "swing.inCast", true)
    DUI:Set("UnitFrames", "swing.attach", false)
    T.truthy(row("casts.instant").item.desc:find("no swing is on it", 1, true), "Show instant casts says when")
    T.truthy(gray("personal.swing"), "nothing of its own to follow the personal display")
    -- A hand detached on its own is in the one bar too: its detach row rests,
    -- its own size rows hide, and its name and time switches stay.
    T.truthy(gray("swing.bars.off.detach"), "every hand is in the one bar")
    T.truthy(row("swing.bars.off.detach").item.desc:find("inside the cast bar", 1, true), "and the row says why")
    DUI:Set("UnitFrames", "swing.inCast", false)
    DUI:Set("UnitFrames", "swing.bars.off.detach", true)
    DUI:Set("UnitFrames", "swing.bars.main.detach", true)
    -- The card shows the main hand's rows.
    local wide = row("swing.bars.main.width")
    T.falsy(O.IsHidden(wide.page, wide.item), "detached: its own width row shows")
    DUI:Set("UnitFrames", "swing.inCast", true)
    T.truthy(O.IsHidden(wide.page, wide.item), "inside the cast bar it has no size of its own")
    T.truthy(gray("swing.shell.own")); T.truthy(gray("swing.shell.borderPx")); T.truthy(gray("swing.strata"))
    T.falsy(gray("swing.bars.off.showName"), "its name switch still applies")
    T.truthy(row("swing.inCast").item.desc:find("detached", 1, true), "the switch says detached bars join it")
    DUI:Set("UnitFrames", "swing.bars.off.detach", false)
    DUI:Set("UnitFrames", "swing.bars.main.detach", false)
    -- Nothing to sit in, or nothing to put there.
    DUI:Set("UnitFrames", "playerCastbar.enabled", false)
    T.truthy(gray("swing.inCast"), "no cast bar")
    T.falsy(gray("swing.width"), "so the swing timer's own rows are back")
    DUI:Set("UnitFrames", "playerCastbar.enabled", true)
    DUI:Set("UnitFrames", "swing.enabled", false)
    T.truthy(gray("swing.inCast"), "no swing timer")
    for _, id in ipairs({ "UnitFrames.swing", "UnitFrames.castbars" }) do
        local page = O.GetPage(id)
        if page then
            local errors = O.ValidatePage(page)
            T.eq(#errors, 0, errors[1])
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- The latency zone with the swing timer inside the cast bar: the cast takes the
-- bar's spot and carries the zone at its far end; the swing bars never do.
T.test("swing in the cast bar: your cast still shows its latency zone", function()
    local _, ns = merged()
    DaylightUI:Set("UnitFrames", "casts.latency", true)
    stub.RunTimers()
    local cb = ns.playerCastbar
    stub.FireEvent("UNIT_SPELLCAST_SENT", "player", "", "Cast-1", 133)
    stub.Advance(0.25)
    local now = GetTime() * 1000
    stub.units.player.cast = { name = "Fireball", from = now, to = now + 2500, duration = stub.Duration(2.5) }
    stub.FireEvent("UNIT_SPELLCAST_START", "player", "Cast-1", 133)
    local z = cb.lagZone
    T.truthy(z and z:IsShown(), "on the cast")
    T.near(z:GetValue(), 0.1, 1e-6)
    T.eq(z:GetParent(), cb.bar, "on the cast bar, not the swing bars")
    stub.units.player.cast = nil
    stub.FireEvent("UNIT_SPELLCAST_STOP", "player", "Cast-1", 133)
    T.truthy(z:IsVisible(), "it slides back under with the bar")
    stub.RunOnUpdate(cb.slide.driver, 1)
    T.falsy(z:IsVisible(), "gone with the bar, so the swings come back clean")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
