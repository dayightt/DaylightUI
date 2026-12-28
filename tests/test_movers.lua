local stub = require("stub")

local function demo(DUI, default, key)
    local f = CreateFrame("Frame", key and ("DemoFrame_" .. key) or "DemoFrame", UIParent)
    DUI.Movers.Register(f, key or "demo", "Demo", default or { "BOTTOM", nil, "BOTTOM", -200, 240 })
    return f
end

T.test("Register applies the default point", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(rel, UIParent); T.eq(rp, "BOTTOM"); T.eq(x, -200); T.eq(y, 240)
end)

T.test("a default can be relative to another frame by global name", function()
    local DUI = stub.Load()
    local anchor = CreateFrame("Frame", "AnchorFrame", UIParent)
    local f = demo(DUI, { "LEFT", "AnchorFrame", "RIGHT", 8, 0 })
    local _, rel = f:GetPoint(1)
    T.eq(rel, anchor)
end)

T.test("a saved position wins over the default", function()
    local DUI = stub.Load({ before = function() DaylightUIDB = { positions = { demo = { 100, 50 } } } end })
    local f = demo(DUI)
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER"); T.eq(x, 100); T.eq(y, 50)
end)

T.test("Save stores center offsets snapped to the grid", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { halfW + 100, halfH + 100 }
    DUI.Movers.Save("demo")
    local snapped = DUI.Pixel.Snap(UIParent, 96)
    T.eq(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo[1], snapped)
    T.eq(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo[2], snapped)
    local _, _, _, x = f:GetPoint(1)
    T.eq(x, snapped)
end)

T.test("Save without grid snaps to physical pixels", function()
    local DUI = stub.Load()
    DUI:Set("general", "gridSnap", false)
    local f = demo(DUI)
    f.__center = { UIParent:GetWidth() / 2 + 100, UIParent:GetHeight() / 2 }
    DUI.Movers.Save("demo")
    T.near(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo[1], DUI.Pixel.Snap(UIParent, 100))
end)

T.test("Reset returns to the default", function()
    local DUI = stub.Load({ before = function() DaylightUIDB = { positions = { demo = { 1, 2 } } } end })
    local f = demo(DUI)
    DUI.Movers.Reset("demo")
    T.isnil(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo)
    T.eq((f:GetPoint(1)), "BOTTOM")
end)

T.test("positions apply after combat when changed in combat", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    stub.EnterCombat()
    DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo = { 5, 5 }
    DUI.Movers.Apply("demo")
    T.eq((f:GetPoint(1)), "BOTTOM", "unchanged in combat")
    stub.LeaveCombat()
    T.eq((f:GetPoint(1)), "CENTER")
end)

T.test("Unlock is refused in combat", function()
    local DUI = stub.Load()
    demo(DUI)
    stub.EnterCombat()
    T.falsy(DUI.Movers.Unlock())
    T.truthy(stub.ChatContains("combat"))
end)

T.test("entering combat locks again", function()
    local DUI = stub.Load()
    demo(DUI)
    T.truthy(DUI.Movers.Unlock())
    T.truthy(DUI.Movers.unlocked)
    stub.EnterCombat()
    T.falsy(DUI.Movers.unlocked)
end)

T.test("/dui unlock and /dui lock toggle unlock mode", function()
    local DUI = stub.Load()
    demo(DUI)
    SlashCmdList.DAYLIGHTUI("unlock")
    T.truthy(DUI.Movers.unlocked)
    SlashCmdList.DAYLIGHTUI("lock")
    T.falsy(DUI.Movers.unlocked)
end)

T.test("unlocking shows a Lock button; locking (however it happens) hides it again", function()
    local DUI = stub.Load()
    demo(DUI)
    T.isnil(DUI.Movers.LockButton())
    DUI.Movers.Unlock()
    local btn = DUI.Movers.LockButton()
    T.truthy(btn:IsShown())
    T.eq(btn.text:GetText(), "Lock")
    btn:Click()
    T.falsy(DUI.Movers.unlocked, "clicking it locks")
    T.falsy(btn:IsShown())
    -- The same button is reused (not rebuilt) next time.
    DUI.Movers.Unlock()
    T.eq(DUI.Movers.LockButton(), btn)
    T.truthy(btn:IsShown())
end)

T.test("the Snap to grid button beside Lock flips the setting and shows its state", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI:Set("general", "gridSnap", true)
    DUI.Movers.Unlock()
    local snap = DUI.Movers.SnapButton()
    T.truthy(snap:IsShown())
    T.truthy(snap.active, "lit while snapping is on")
    snap:Click()
    T.falsy(DUI.DB.General().gridSnap, "clicking turns snapping off")
    T.falsy(snap.active)
    snap:Click()
    T.truthy(DUI.DB.General().gridSnap)
    T.truthy(snap.active)
    DUI.Movers.Lock()
    T.falsy(snap:IsShown(), "hidden again once locked")
end)

T.test("the Snap to frames button beside Snap to grid flips the magnet and shows its state", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.Unlock()
    local mag = DUI.Movers.MagnetButton()
    T.truthy(mag:IsShown())
    T.truthy(mag.active, "lit: on by default")
    mag:Click()
    T.falsy(DUI.DB.General().magnet, "clicking turns it off")
    T.falsy(mag.active)
    mag:Click()
    T.truthy(DUI.DB.General().magnet)
    DUI.Movers.Lock()
    T.falsy(mag:IsShown(), "hidden again once locked")
end)

T.test("the Lock bar and the area box drag the bar, and its spot is kept", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.DB.Root().unlockBarSpot = { 120, -60 }
    DUI.Movers.Unlock()
    local bar = DUI.Movers.LockButton().bar
    local _, _, _, x, y = bar:GetPoint(1)
    T.eq(x, 120, "placed at the kept spot")
    T.eq(y, -60)
    DUI.DB.Root().unlockBarSpot = nil
    DUI.TestBox.Unlock.Layout()
    local box = DUI.TestBox.Unlock.frame
    box:GetScript("OnDragStart")(box)
    T.truthy(bar.dragging, "dragging the box moves the bar")
    -- Where the fake game says the bar was let go.
    bar.GetLeft, bar.GetTop = function() return 300 end, function() return 500 end
    box:GetScript("OnDragStop")(box)
    T.falsy(bar.dragging)
    local spot = DUI.DB.Root().unlockBarSpot
    T.eq(type(spot), "table", "the new spot is saved")
    T.eq(spot[2], 500 - UIParent:GetHeight(), "kept as an offset from the top")
    -- Hide slides it up into the tab, Show back down to the dragged spot.
    DUI.Movers.SetBarHidden(true)
    DUI.Movers.SetBarHidden(false)
    for _ = 1, 30 do
        local d = DUI.Motion.Driver()
        if d then stub.RunOnUpdate(d, 0.05) end
    end
    _, _, _, x, y = bar:GetPoint(1)
    T.eq(y, spot[2], "back at its spot after folding and opening")
    T.isnil(bar.slideY)
    DUI.Movers.Lock()
end)

T.test("a mover whose frame isn't in use (active says no) gets no handle when unlocked", function()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", nil, UIParent)
    local inUse = false
    DUI.Movers.Register(f, "maybe", "Maybe", nil, { proxy = true, active = function() return inUse end })
    DUI.Movers.Unlock()
    T.isnil(DUI.Movers.Handle("maybe"))
    DUI.Movers.Lock()
    inUse = true
    DUI.Movers.Unlock()
    T.truthy(DUI.Movers.Handle("maybe"):IsShown(), "turned on: it gets one next time")
end)

T.test("/dui unlock with no options open just shows the Lock button", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.Unlock()
    T.falsy(DUI.OptionsPanel.IsShown())
    T.truthy(DUI.Movers.LockButton():IsShown())
end)

T.test("unlocking repeatedly does not create a second grid frame or leak its lines", function()
    local DUI = stub.Load()
    demo(DUI)
    -- The grid is the only Frame child of UIParent with a big pile of line
    -- textures, so a leak would show up as a second one.
    local function gridCandidates()
        local out = {}
        for _, w in ipairs(stub.Children(UIParent)) do
            if w:GetObjectType() == "Frame" and #stub.Children(w) > 50 then
                out[#out + 1] = w
            end
        end
        return out
    end
    DUI.Movers.Unlock()
    local c1 = gridCandidates()
    T.eq(#c1, 1, "exactly one grid frame after first unlock")
    local lines1 = #stub.Children(c1[1])
    DUI.Movers.Lock()
    DUI.Movers.Unlock()
    local c2 = gridCandidates()
    T.eq(#c2, 1, "still exactly one grid frame, not a second one")
    T.eq(c2[1], c1[1], "same grid frame reused")
    T.eq(#stub.Children(c2[1]), lines1, "line count did not grow")
    DUI.NotifyStyleChanged()
    local c3 = gridCandidates()
    T.eq(#c3, 1, "still exactly one grid frame after a style change")
    T.eq(c3[1], c1[1], "same grid frame after rebuild")
    T.eq(#stub.Children(c3[1]), lines1, "lines pooled, not duplicated, on rebuild")
end)

T.test("save and apply agree when the frame has its own scale", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    DUI.Movers.SetPieceScale("demo", 2)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { (halfW + 100) / 2, (halfH + 100) / 2 }
    DUI.Movers.Save("demo")
    T.eq(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo[1], 96)
    local _, _, _, x, y = f:GetPoint(1)
    T.eq(x, 48); T.eq(y, 48)
end)

T.test("a piece's size: master Scale times its own, saved, reset by right-click", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    T.eq(f:GetScale(), 1)
    DUI:Set("general", "scale", 1.2)
    DUI.Movers.ApplyAll()
    T.near(f:GetScale(), 1.2)
    DUI.Movers.SetPieceScale("demo", 1.5)
    T.near(f:GetScale(), 1.8)
    T.near(DUI.DB.General().frameScales.demo, 1.5)
    DUI.Movers.SetPieceScale("demo", 9)
    T.near(DUI.Movers.PieceScale("demo"), DUI.Movers.MAX, 1e-6, "kept within the range")
    DUI.Movers.SetPieceScale("demo", 1)
    T.isnil(DUI.DB.General().frameScales.demo, "1 is stored as nothing")
    DUI.Movers.SetPieceScale("demo", 0.8)
    DUI.Movers.Reset("demo")
    T.isnil(DUI.DB.General().frameScales.demo, "reset puts the size back too")
    T.near(f:GetScale(), 1.2)
end)

T.test("a saved spot stays put whatever the piece's size", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    DUI.DB.Positions().demo = { 100, 50 }
    DUI.Movers.SetPieceScale("demo", 2)
    local _, _, _, x, y = f:GetPoint(1)
    T.eq(x, 50); T.eq(y, 25)

end)

T.test("the wheel over a handle sizes the piece; proxies and opted-out pieces take none", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local g = CreateFrame("Frame", "DemoFixed", UIParent)
    DUI.Movers.Register(g, "fixed", "Fixed", { "CENTER", nil, "CENTER", 0, 0 }, { scale = false })
    local got
    local o = CreateFrame("Frame", "DemoOwn", UIParent)
    DUI.Movers.Register(o, "own", "Own", { "CENTER", nil, "CENTER", 0, 0 }, { scale = function(s) got = s end })
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("demo")
    h:GetScript("OnMouseWheel")(h, 1)
    h:GetScript("OnMouseWheel")(h, 1)
    T.near(f:GetScale(), 1.1)
    h:GetScript("OnMouseWheel")(h, -1)
    T.near(f:GetScale(), 1.05)
    T.isnil(DUI.Movers.Handle("fixed"):GetScript("OnMouseWheel"), "scale = false: no wheel")
    g:SetScale(0.7)
    DUI.Movers.ApplyAll()
    T.near(g:GetScale(), 0.7, 1e-6, "scale = false: never touched")
    local oh = DUI.Movers.Handle("own")
    oh:GetScript("OnMouseWheel")(oh, -1)
    T.near(got, 0.95, 1e-6, "an area that sizes itself is handed the size")
    T.near(o:GetScale(), 1, 1e-6, "and its frame left alone")
    DUI.Movers.Lock()
end)

-- ---------------------------------------------------------------------
-- The mover editor: click to open, nudge, type an exact X/Y
-- ---------------------------------------------------------------------

T.test("Position reads the mover's current CENTER offset", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { halfW + 30, halfH - 20 }
    local x, y = DUI.Movers.Position("demo")
    T.near(x, 30, 1e-6); T.near(y, -20, 1e-6)
end)

-- Nudge and SetExact both end with Movers.Save, which re-anchors a real
-- frame from the saved position right away, so a test would only see
-- Save's CENTER/CENTER anchor. Swapping Save out while they're called
-- isolates their own anchor math. A separate test below checks the real
-- Save still runs.
local function withoutSave(DUI, fn)
    local real = DUI.Movers.Save
    DUI.Movers.Save = function() end
    fn()
    DUI.Movers.Save = real
end

T.test("Nudge moves the anchor by exactly one physical pixel, each direction", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local px = DUI.Pixel.Px(f, 1)
    local function at(dx, dy)
        f.__center = { halfW, halfH }
        local x, y
        withoutSave(DUI, function()
            DUI.Movers.Nudge("demo", dx, dy)
            local _, rel, relPoint
            _, rel, relPoint, x, y = f:GetPoint(1)
            T.eq(rel, UIParent); T.eq(relPoint, "BOTTOMLEFT")
        end)
        return x, y
    end
    local x, y = at(0, 1); T.near(x, halfW, 1e-6); T.near(y, halfH + px, 1e-6, "up")
    x, y = at(0, -1); T.near(y, halfH - px, 1e-6, "down")
    x, y = at(-1, 0); T.near(x, halfW - px, 1e-6, "left")
    x, y = at(1, 0); T.near(x, halfW + px, 1e-6, "right")
end)

T.test("with grid snap on, a nudge still moves: it saves off the grid", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    DUI:Set("general", "gridSnap", true)
    f.__center = { UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 }
    local saved
    local real = DUI.Movers.Save
    DUI.Movers.Save = function(key, exact) saved = exact end
    DUI.Movers.Nudge("demo", 1, 0)
    DUI.Movers.Save = real
    T.eq(saved, true, "no snapping back to the grid")
end)

T.test("Nudge saves through Movers.Save, same as dragging", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { halfW, halfH }
    T.isnil(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo)
    DUI.Movers.Nudge("demo", 1, 0)
    T.truthy(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo)
end)

T.test("SetExact sets the position directly", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    withoutSave(DUI, function() DUI.Movers.SetExact("demo", 123, -45) end)
    local p, rel, relPoint, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(relPoint, "CENTER")
    T.eq(x, 123); T.eq(y, -45)
end)

T.test("SetExact saves through Movers.Save, same as dragging", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { halfW, halfH }
    T.isnil(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo)
    DUI.Movers.SetExact("demo", 123, -45)
    T.truthy(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo)
end)

T.test("clicking a handle (no drag) opens the editor for that frame", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("demo")
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnMouseUp")(h, "LeftButton")
    local editor = DUI.Movers.Editor()
    T.truthy(editor:IsShown())
    T.eq(editor.key, "demo")
    T.eq(editor.title:GetText(), "Demo")
    T.isnil(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo, "a click alone doesn't save a position")
end)

T.test("the editor's Move together button says what it does on hover", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.OpenEditor("demo")
    local lines = {}
    local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent)
    _G.GameTooltip = tip
    function tip:AddLine(t) lines[#lines + 1] = tostring(t) end
    function tip:AddDoubleLine(l, r) lines[#lines + 1] = tostring(l) .. " " .. tostring(r) end
    local group = DUI.Movers.Editor().group
    group:GetScript("OnEnter")(group)
    _G.GameTooltip = nil
    local text = table.concat(lines, "\n")
    T.truthy(text:find(DUI.L["Move together"], 1, true), text)
    T.truthy(text:find(DUI.L["another frame adds it to this group, or takes it out"], 1, true), text)
end)

T.test("the editor opens below a frame, or above it when the frame is near the bottom", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("demo")
    h.GetBottom = function() return 500 end
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    T.eq(select(1, editor:GetPoint()), "TOP", "room below: hangs under the frame")
    h.GetBottom = function() return 10 end
    DUI.Movers.OpenEditor("demo")
    T.eq(select(1, editor:GetPoint()), "BOTTOM", "no room below: sits on top of the frame")
end)

T.test("a real drag still saves, and does not open the editor", function()
    local DUI = stub.Load()
    DUI.DB.General().magnet = false     -- the grid path (the drop sits on the screen's center line)
    local f = demo(DUI)
    DUI.Movers.Unlock()
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { halfW, halfH }
    local h = DUI.Movers.Handle("demo")
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    f.__center = { halfW + 50, halfH }
    h:GetScript("OnDragStop")(h)
    h:GetScript("OnMouseUp")(h, "LeftButton")
    T.falsy(DUI.Movers.Editor() and DUI.Movers.Editor():IsShown())
    T.truthy(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.demo)
end)

T.test("the editor's nudge buttons move the frame the same way Nudge does", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { halfW, halfH }
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    T.eq(editor.x:GetText(), "0")
    withoutSave(DUI, function() editor.up:Click() end)
    local _, _, _, x, y = f:GetPoint(1)
    T.near(y, halfH + DUI.Pixel.Px(f, 1), 1e-6)
end)

T.test("typing an exact X/Y and pressing enter sets the position", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    editor.x:SetText("55")
    editor.y:SetText("-10")
    withoutSave(DUI, function() editor.x:GetScript("OnEnterPressed")(editor.x) end)
    local _, _, _, x, y = f:GetPoint(1)
    T.eq(x, 55); T.eq(y, -10)
end)

-- Two bars both reading "517" sat 2-3 pixels apart in game because the
-- boxes cut the decimals off (517.9 read 517). Same number, same spot.
T.test("the editor's X/Y never show two spots as the same number", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    f.__center = { halfW + 12, halfH + 517.9 }
    DUI.Movers.RefreshEditor()
    local high = editor.y:GetText()
    f.__center = { halfW + 12, halfH + 517.1 }
    DUI.Movers.RefreshEditor()
    T.truthy(high ~= editor.y:GetText(), "517.9 and 517.1 read " .. high .. " and " .. editor.y:GetText())
    T.eq(editor.x:GetText(), "12", "a whole number stays whole")
    f.__center = { halfW - 0.02, halfH + 517 }
    DUI.Movers.RefreshEditor()
    T.eq(editor.y:GetText(), "517")
    T.eq(editor.x:GetText(), "0", "never -0")
end)

T.test("locking closes the editor", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    T.truthy(DUI.Movers.Editor():IsShown())
    DUI.Movers.Lock()
    T.falsy(DUI.Motion.Shown(DUI.Movers.Editor()), "fading out")
    stub.FinishFade(DUI.Movers.Editor())
    T.falsy(DUI.Movers.Editor():IsShown())
end)

-- Proxies: frames the game places (action bars, pop-ups). The handle moves
-- on its own, and with opts.follow the real frame goes along.
local function proxy(DUI, opts)
    local f = CreateFrame("Frame", "ProxyFrame", UIParent)
    f:SetSize(200, 40)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    f.__center = { halfW, halfH - 300 }
    f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 20)
    opts = opts or {}
    opts.proxy = true
    DUI.Movers.Register(f, "px", "Proxy", nil, opts)
    return f, halfW, halfH
end

local function dragHandle(h, toX, toY)
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    h.__center = { toX, toY }
    local tick = h:GetScript("OnUpdate")
    if tick then tick(h, 0.016) end
    h:GetScript("OnDragStop")(h)
    h:GetScript("OnMouseUp")(h, "LeftButton")
end

T.test("a proxy's handle lands on the grid spot it saved, like every other frame", function()
    local DUI = stub.Load()
    DUI.DB.General().magnet = false     -- the grid path (the drop sits on the screen's center line)
    proxy(DUI)
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("px")
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    dragHandle(h, halfW + 100, halfH + 100)
    local saved = DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.px
    local p, rel, rp, x, y = h:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.eq(x, saved[1]); T.eq(y, saved[2])
    T.eq(saved[1], DUI.Pixel.Snap(UIParent, 96))
end)

T.test("a plain proxy's frame is never touched", function()
    local DUI = stub.Load()
    local f = proxy(DUI)
    DUI.Movers.Unlock()
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    dragHandle(DUI.Movers.Handle("px"), halfW + 100, halfH + 100)
    local p, _, _, _, y = f:GetPoint(1)
    T.eq(p, "BOTTOM"); T.eq(y, 20)
end)

T.test("a following proxy's frame moves with its handle while dragging", function()
    local DUI = stub.Load()
    local f, halfW, halfH = proxy(DUI, { follow = true })
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("px")
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    h.__center = { halfW + 37, halfH + 11 }
    h:GetScript("OnUpdate")(h, 0.016)
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.near(x, 37, 1e-6); T.near(y, 11, 1e-6)
    h:GetScript("OnDragStop")(h)
    T.isnil(h:GetScript("OnUpdate"), "stops following once dropped")
end)

T.test("a following proxy's frame ends on the saved (snapped) spot", function()
    local DUI = stub.Load()
    DUI.DB.General().magnet = false     -- the grid path (the drop sits on the screen's center line)
    local f, halfW, halfH = proxy(DUI, { follow = true })
    DUI.Movers.Unlock()
    dragHandle(DUI.Movers.Handle("px"), halfW + 100, halfH + 100)
    local saved = DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.px
    local p, _, _, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(x, saved[1]); T.eq(y, saved[2])
end)

T.test("a following proxy's frame isn't moved in combat", function()
    local DUI = stub.Load()
    local f, halfW, halfH = proxy(DUI, { follow = true })
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("px")
    stub.combat = true
    h.__center = { halfW + 100, halfH + 100 }
    DUI.Movers.Save("px")
    stub.combat = false
    T.eq((f:GetPoint(1)), "BOTTOM")
end)

T.test("resetting a following proxy puts handle and frame at its home", function()
    local DUI = stub.Load({ before = function() DaylightUIDB = { positions = { px = { 300, 200 } } } end })
    local f = proxy(DUI, { follow = true, home = function() return -40, -250 end })
    DUI.Movers.Unlock()
    DUI.Movers.Reset("px")
    T.isnil(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.px)
    local _, _, _, hx, hy = DUI.Movers.Handle("px"):GetPoint(1)
    T.eq(hx, -40); T.eq(hy, -250)
    local p, _, _, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(x, -40); T.eq(y, -250)
end)

T.test("moving a following proxy leaves the other following frames where they are", function()
    local DUI = stub.Load()
    local f, halfW, halfH = proxy(DUI, { follow = true })
    -- The game hangs some bars off others. This one sits on top of f.
    local g = CreateFrame("Frame", "ProxyFrame2", UIParent)
    g:SetSize(200, 40)
    g.__center = { halfW, halfH - 250 }
    g:SetPoint("BOTTOM", f, "TOP", 0, 10)
    DUI.Movers.Register(g, "px2", "Proxy 2", nil, { proxy = true, follow = true })
    DUI.Movers.Unlock()
    dragHandle(DUI.Movers.Handle("px"), halfW + 100, halfH + 100)
    local p, rel, rp, x, y = g:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.near(x, 0, 1e-6); T.near(y, -250, 1e-6)
end)

-- ---------------------------------------------------------------------
-- Magnet: edges and centers line up with other frames
-- ---------------------------------------------------------------------

local function R(l, b, w, h) return { l = l, r = l + w, b = b, t = b + h } end

T.test("magnet: aligned and flush snaps within 8, nothing at 9", function()
    local M = stub.Load().Movers
    local other = R(300, 300, 100, 50)
    local dx, dy, gx = M.Magnet(R(205, 100, 90, 20), { other })   -- right edge 295, 5 short of their left
    T.eq(dx, 5); T.eq(gx, 300); T.isnil(dy)
    dx = M.Magnet(R(303, 100, 40, 20), { other })                 -- left edges 3 apart
    T.eq(dx, -3)
    dx = M.Magnet(R(200, 100, 91, 20), { other })                 -- right edge 291: 9 short
    T.isnil(dx)
    local _, dy2, _, gy = M.Magnet(R(0, 357, 40, 20), { other })  -- bottom 7 over their top (350)
    T.eq(dy2, -7); T.eq(gy, 350)
end)

T.test("magnet: flush beats aligned on a tie, then the nearer frame", function()
    local M = stub.Load().Movers
    -- dragged 100 wide at l=96: its right (196) is 4 short of A's left (200, flush),
    -- its left (96) is 4 past B's left (100, aligned)
    local A, B = R(200, 0, 50, 50), R(100, 500, 50, 50)
    local dx, _, gx = M.Magnet(R(96, 0, 100, 50), { B, A })
    T.eq(dx, 4); T.eq(gx, 200, "flush wins")
    -- two aligned at the same distance: the nearer frame wins
    local near, far = R(100, 60, 50, 50), R(100, 900, 50, 50)
    dx, _, gx = M.Magnet(R(104, 0, 50, 50), { far, near })
    T.eq(dx, -4); T.eq(gx, 100)
end)

T.test("magnet: the screen's center lines count", function()
    local M = stub.Load().Movers
    local cx, cy = 500, 400
    local centre = { l = cx, r = cx, b = cy, t = cy }
    local dx, dy = M.Magnet(R(cx - 26, cy - 23, 50, 50), { centre })   -- its center 1 left, 2 down
    T.eq(dx, 1); T.eq(dy, -2)
end)

-- Another frame, off the grid on purpose: px (200 x 40) dropped at
-- (48, 80) from the center is 5 short of its left edge and 3 above its
-- center line. The grid alone would land it on (48, 80).
local function besideOther(DUI)
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local other = CreateFrame("Frame", "OtherFrame", UIParent)
    other:SetSize(100, 40)
    DUI.Movers.Register(other, "other", "Other", { "CENTER", nil, "CENTER", 0, 0 })
    other.__center = { halfW + 203, halfH + 77 }
    proxy(DUI)
    DUI.Movers.Unlock()
    return DUI.Movers.Handle("px"), halfW, halfH
end
local function savedPx(DUI) return DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.px end

T.test("magnet: a drop near another frame lands flush and level, exactly, off the grid", function()
    local DUI = stub.Load()
    DUI.DB.General().motion = false
    local h, halfW, halfH = besideOther(DUI)
    dragHandle(h, halfW + 48, halfH + 80)
    T.near(savedPx(DUI)[1], DUI.Pixel.Snap(UIParent, 53), 1e-6, "flush against its left edge")
    T.near(savedPx(DUI)[2], DUI.Pixel.Snap(UIParent, 77), 1e-6, "level with it, not grid-rounded")
end)

-- The quest list's box reaches 8 past the list on each side. Snapped by the list, the
-- box stuck out past the minimap's edge.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("magnet: a piece with a box around it lines up by its box, in " .. game, function()
        local DUI = stub.Load({ game = game == "retail" and "retail" or nil })
        DUI.DB.General().motion = false
        local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
        local other = CreateFrame("Frame", "OtherFrame", UIParent)
        other:SetSize(216, 40)
        DUI.Movers.Register(other, "other", "Other", { "CENTER", nil, "CENTER", 0, 0 })
        other.__center = { halfW + 153, halfH + 177 }
        local list, box = CreateFrame("Frame", "ListFrame", UIParent), CreateFrame("Frame", "ListBox", UIParent)
        list:SetSize(100, 40)
        box:SetSize(116, 56)
        DUI.Movers.Register(list, "list", "List", { "CENTER", nil, "CENTER", 0, 0 }, { seen = function() return box end })
        -- The box is drawn around the list, wherever that is.
        list.__center, box.__center = { halfW, halfH }, { halfW, halfH }
        hooksecurefunc(list, "SetPoint", function() list.__center, box.__center = { halfW, halfH }, { halfW, halfH } end)
        DUI.Movers.Unlock()
        -- The box's right edge comes 3 short of the other's.
        DUI.Movers.Handle("list"):SetSize(100, 40)   -- over its frame
        dragHandle(DUI.Movers.Handle("list"), halfW + 200, halfH + 60)
        local saved = DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.list
        T.near(saved[1], DUI.Pixel.Snap(UIParent, 203), 1e-6, "the box's right edge is on the other's")
    end)
end

T.test("magnet: Shift or the setting off drops on the grid as before", function()
    local DUI = stub.Load()
    DUI.DB.General().motion = false
    local h, halfW, halfH = besideOther(DUI)
    _G.IsShiftKeyDown = function() return true end
    dragHandle(h, halfW + 48, halfH + 80)
    T.near(savedPx(DUI)[1], DUI.Pixel.Snap(UIParent, 48), 1e-6, "Shift: the grid")
    _G.IsShiftKeyDown = nil
    DUI.DB.General().magnet = false
    dragHandle(h, halfW + 48, halfH + 80)
    T.near(savedPx(DUI)[1], DUI.Pixel.Snap(UIParent, 48), 1e-6, "off: the grid")
end)

T.test("magnet: with motion on, it glides there, then saves and ticks", function()
    local played = {}
    local DUI = stub.Load({ before = function()
        _G.PlaySoundFile = function(f) played[#played + 1] = f end
    end })
    local h, halfW, halfH = besideOther(DUI)
    dragHandle(h, halfW + 48, halfH + 80)
    local d = DUI.Motion.Driver()
    T.truthy(d and d:GetScript("OnUpdate"), "gliding")
    for _ = 1, 30 do if d:GetScript("OnUpdate") then stub.RunOnUpdate(d, 1 / 60) end end
    T.near(savedPx(DUI)[1], DUI.Pixel.Snap(UIParent, 53), 1e-6)
    T.eq(played[#played], DUI.Sound.FILES.snap, "a soft tick")
end)

T.test("magnet: guide lines show while dragging and hide on drop", function()
    local DUI = stub.Load()
    DUI.DB.General().motion = false
    local h, halfW, halfH = besideOther(DUI)
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    h.__center = { halfW + 48, halfH + 80 }
    h:GetScript("OnUpdate")(h, 0.016)
    local v, hz = DUI.Movers.Guides()
    T.truthy(v:IsShown(), "a vertical line"); T.truthy(hz:IsShown(), "and a level one")
    h:GetScript("OnDragStop")(h)
    T.falsy(v:IsShown()); T.falsy(hz:IsShown())
end)

T.test("unlock handles take the accent picked since they were made", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.Unlock()
    DUI.Movers.Lock()
    DUI:Set("general", "accent", "custom")
    DUI:Set("general", "accentColor", { 0.1, 0.8, 0.3 })
    stub.RunTimers()
    DUI.Movers.Unlock()
    local v = DUI.Movers.Handle("demo").tint.__vertex
    local r, g, b = DUI.Style.Accent()
    T.near(v[1], r, 1e-6); T.near(v[2], g, 1e-6); T.near(v[3], b, 1e-6)
    T.near(v[4], 0.25, 1e-6)
end)

T.test("a damaged saved position falls back to the default spot instead of erroring", function()
    for _, bad in ipairs({ "x", { 1 }, { "a", 2 }, { 1, 0 / 0 }, { math.huge, 2 } }) do
        local DUI = stub.Load({ before = function() DaylightUIDB = { positions = { demo = bad } } end })
        local f
        T.noerror(function() f = demo(DUI) end, "applied without error")
        local p, rel, rp, x, y = f:GetPoint(1)
        T.eq(p, "BOTTOM"); T.eq(rel, UIParent); T.eq(rp, "BOTTOM"); T.eq(x, -200); T.eq(y, 240)
        T.noerror(function() DUI.Movers.Unlock() end, "its handle places too")
    end
end)

T.test("a fight starting mid-drag drops the handle: saved, no follow left running", function()
    local DUI = stub.Load()
    local _, halfW, halfH = proxy(DUI, { follow = true })
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("px")
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    h.__center = { halfW + 40, halfH + 20 }
    stub.FireEvent("PLAYER_REGEN_DISABLED")
    T.isnil(h:GetScript("OnUpdate"), "follow stopped")
    T.truthy(DaylightUIDB.profileData[DUI.DB.DEFAULT].positions.px, "the drop was saved")
    T.falsy(DUI.Movers.unlocked)
end)

T.test("a suspended piece (attached to another frame) still follows the master Scale, its spot left alone", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    DUI.Movers.Suspend("demo", true)
    local host = CreateFrame("Frame", "DemoHost", UIParent)
    f:ClearAllPoints()
    f:SetPoint("TOP", host, "BOTTOM", 0, -4)
    DUI:Set("general", "scale", 1.3)
    stub.RunTimers()
    T.near(f:GetScale(), 1.3)
    local _, rel = f:GetPoint(1)
    T.eq(rel, host, "still hung where its area put it")
end)

T.test("a frame with no handle (a pop-up, a banner) follows the master Scale", function()
    local DUI = stub.Load()
    local f = CreateFrame("Frame", "DemoPopup", UIParent)
    DUI:Set("general", "scale", 1.2)
    stub.RunTimers()
    DUI.Movers.FollowScale(f)
    T.near(f:GetScale(), 1.2, 1e-6, "at once")
    DUI:Set("general", "scale", 0.8)
    stub.RunTimers()
    T.near(f:GetScale(), 0.8, 1e-6, "and on a change")
    local g = CreateFrame("Frame", "DemoOwnSize", UIParent)
    DUI.Movers.FollowScale(g, function() return 1.5 end)
    T.near(g:GetScale(), 1.2, 1e-6, "its own size on top")
end)

-- The editor's Options button: a piece with an options page opens it at
-- its settings.
T.test("movers: the editor's Options button opens the piece's options at its rows", function()
    local DUI = stub.Load({ module = true, actionbars = true })
    local M = DUI.Movers
    T.eq(M.OptionsOf("unitframes.party"), "UnitFrames.party")
    local page, jump = M.OptionsOf("actionbars.bar5")
    T.eq(page, "ActionBars.barlayout"); T.eq(jump, "bars.bar5.visible")
    T.isnil(M.OptionsOf("nothing.here"))
    M.Unlock()
    M.OpenEditor("actionbars.bar5")
    local ed = M.Editor()
    T.truthy(ed.options:IsShown())
    ed.options:Click()
    local P = DUI.OptionsPanel
    T.truthy(P.IsShown(), "the options window")
    T.eq(P.Current(), "ActionBars.barlayout")
    local card = P.PageFrame().Find("bars.bar5.visible")
    T.eq(card.group.Picked(), "bar5", "Settings for picked the bar")
    M.Lock()
end)

T.test("an anchor pins that point: the frame stays put, then grows away from it", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    f:SetSize(100, 60)
    f.__center = { UIParent:GetWidth() / 2 + 200, UIParent:GetHeight() / 2 - 100 }
    T.eq(DUI.Movers.Corner("demo"), "CENTER")
    DUI.Movers.SetCorner("demo", "BOTTOMRIGHT")
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "BOTTOMRIGHT"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.near(x, 250, 1); T.near(y, -130, 1)
    local saved = DUI.DB.Positions().demo
    T.near(saved[1], 200, 1, "the center stays what every reader expects")
    T.near(saved[2], -100, 1)
    DUI.Movers.Reset("demo")
    T.eq(DUI.Movers.Corner("demo"), "CENTER", "put back: the anchor too")
end)

T.test("a proxy can't take an anchor unless it places itself", function()
    local DUI = stub.Load()
    local a, b = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
    local told
    DUI.Movers.Register(a, "plain", "Plain", nil, { proxy = true })
    DUI.Movers.Register(b, "own", "Own", nil, { proxy = true, corner = "TOPLEFT", onCorner = function(k) told = k end })
    T.falsy(DUI.Movers.Cornerable("plain"))
    DUI.Movers.SetCorner("plain", "TOP")
    T.eq(DUI.Movers.Corner("plain"), "CENTER")
    DUI.Movers.SetCorner("own", "BOTTOMRIGHT")
    T.eq(told, "own")
    T.eq(DUI.Movers.Corner("own"), "BOTTOMRIGHT")
end)

T.test("the editor offers the anchor and keeps its word", function()
    local DUI = stub.Load()
    demo(DUI):SetSize(50, 50)
    DUI.Movers.SetExact("demo", 0, 0)
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    T.truthy(editor.corner:IsShown())
    T.eq(editor.corner.text:GetText(), "Anchor: Center")
    DUI.Movers.SetCorner("demo", "TOPLEFT")
    DUI.Movers.RefreshEditor()
    T.eq(editor.corner.text:GetText(), "Anchor: Top left")
end)

local function two(DUI)
    local a, b = demo(DUI), CreateFrame("Frame", nil, UIParent)
    DUI.Movers.Register(b, "demo2", "Demo 2", { "CENTER", nil, "CENTER", 0, 0 })
    local cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    a.__center, b.__center = { cx + 100, cy }, { cx + 300, cy }
    return a, b
end

T.test("a group moves as one: a drag carries the others the same distance", function()
    local DUI = stub.Load()
    local a, b = two(DUI)
    DUI:Set("general", "gridSnap", false)
    DUI:Set("general", "magnet", false)
    DUI.Movers.SetGroup("demo", 1)
    DUI.Movers.SetGroup("demo2", 1)
    DUI.Movers.Unlock()
    local h = DUI.Movers.Handle("demo")
    h:GetScript("OnDragStart")(h)
    a.__center = { UIParent:GetWidth() / 2 + 90, UIParent:GetHeight() / 2 + 20 }
    h:GetScript("OnDragStop")(h)
    local pos = DUI.DB.Positions()
    T.near(pos.demo[1], 90, 1)
    T.near(pos.demo2[1], 290, 1, "the same 10 left")
    T.near(pos.demo2[2], 20, 1, "and 20 up")
end)

T.test("out of a group a frame moves alone", function()
    local DUI = stub.Load()
    two(DUI)
    DUI.Movers.SetGroup("demo", 1)
    DUI.Movers.SetExact("demo", 90, 20)
    T.isnil(DUI.DB.Positions().demo2, "demo2 isn't in it")
end)

T.test("a group left with one frame is no group", function()
    local DUI = stub.Load()
    two(DUI)
    DUI.Movers.ToggleInGroup("demo", "demo2")
    T.eq(DUI.Movers.GroupOf("demo"), DUI.Movers.GroupOf("demo2"))
    T.truthy(DUI.Movers.GroupOf("demo"), "Ctrl-click starts one")
    DUI.Movers.ToggleInGroup("demo", "demo2")
    T.isnil(DUI.Movers.GroupOf("demo2"), "and takes it out")
    T.isnil(DUI.Movers.GroupOf("demo"))
    T.eq(#DUI.Movers.Groups(), 0)
end)

T.test("the arrow keys nudge the clicked frame, Shift a grid step, and others pass on", function()
    local DUI = stub.Load()
    local a = demo(DUI)
    a.__center = { UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 }
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    local seen = {}
    local nudge = DUI.Movers.Nudge
    DUI.Movers.Nudge = function(key, dx, dy) seen[#seen + 1] = dx .. "," .. dy end
    editor:GetScript("OnKeyDown")(editor, "LEFT")
    T.eq(seen[1], "-1,0")
    local was = _G.IsShiftKeyDown
    _G.IsShiftKeyDown = function() return true end
    editor:GetScript("OnKeyDown")(editor, "UP")
    _G.IsShiftKeyDown = was
    T.eq(seen[2], "0," .. DUI.Movers.GRID)
    editor:GetScript("OnKeyDown")(editor, "A")
    T.eq(#seen, 2, "any other key is the game's")
    DUI.Movers.Nudge = nudge
end)

-- Steps the shared hold-to-repeat driver (DUI.Repeat) by dt seconds.
local function tick(DUI, dt)
    stub.RunOnUpdate(DUI.RepeatDriver(), dt)
end

local function holding(DUI)
    local d = DUI.RepeatDriver()
    return d ~= nil and d:IsShown()
end

T.test("a held arrow key keeps nudging after a wait, and stops when let go", function()
    local DUI = stub.Load()
    local a = demo(DUI)
    a.__center = { UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 }
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    local seen = 0
    local nudge = DUI.Movers.Nudge
    DUI.Movers.Nudge = function() seen = seen + 1 end
    stub.keysDown.LEFT = true
    editor:GetScript("OnKeyDown")(editor, "LEFT")
    T.eq(seen, 1, "one step at once")
    T.truthy(holding(DUI), "the driver runs while held")
    tick(DUI, DUI.Movers.HOLD_WAIT / 2)
    T.eq(seen, 1, "nothing more before the wait")
    tick(DUI, DUI.Movers.HOLD_WAIT)
    T.eq(seen, 2, "then it repeats")
    tick(DUI, DUI.Movers.HOLD_BEAT)
    T.eq(seen, 3, "each beat")
    stub.keysDown.LEFT = nil
    editor:GetScript("OnKeyUp")(editor, "LEFT")
    T.falsy(holding(DUI), "let go: nothing runs while idle")
    tick(DUI, 1)
    T.eq(seen, 3)
    -- A release the editor never hears (over a typing box) still ends it.
    stub.keysDown.UP = true
    editor:GetScript("OnKeyDown")(editor, "UP")
    stub.keysDown.UP = nil
    tick(DUI, 1)
    T.eq(seen, 4)
    T.falsy(holding(DUI))
    DUI.Movers.Nudge = nudge
end)

T.test("a held nudge button keeps nudging, and its click isn't counted twice", function()
    local DUI = stub.Load()
    local a = demo(DUI)
    a.__center = { UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 }
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    local seen = {}
    local nudge = DUI.Movers.Nudge
    DUI.Movers.Nudge = function(_, dx, dy) seen[#seen + 1] = dx .. "," .. dy end
    local wasDown = _G.IsMouseButtonDown
    local down = true
    _G.IsMouseButtonDown = function() return down end
    stub.MouseEnter(editor.right)
    editor.right:GetScript("OnMouseDown")(editor.right, "LeftButton")
    T.eq(#seen, 1, "one step on the press")
    tick(DUI, DUI.Movers.HOLD_WAIT + 0.01)
    T.eq(#seen, 2)
    T.eq(seen[2], "1,0", "buttons step one pixel, Shift or not")
    down = false
    editor.right:GetScript("OnMouseUp")(editor.right, "LeftButton")
    editor.right:Click()
    T.eq(#seen, 2, "the click that ends a press is already counted")
    T.falsy(holding(DUI))
    editor.right:Click()
    T.eq(#seen, 3, "a click with no press (the gamepad's) nudges once")
    _G.IsMouseButtonDown = wasDown
    DUI.Movers.Nudge = nudge
end)

-- The fake game's frames don't follow their points, so the real Nudge (which
-- moves a frame from its center) gets the frame's new center here. moved()
-- then says how far the saved spot went since it last looked.
local function follow(DUI, f)
    local set, last = f.SetPoint, nil
    f.SetPoint = function(self, p, rel, rp, x, y, ...)
        if p == "CENTER" and rel == UIParent and rp == "BOTTOMLEFT" then self.__center = { x, y } end
        return set(self, p, rel, rp, x, y, ...)
    end
    return function()
        local at = DUI.DB.Positions().demo
        local x, y = at and at[1] or 0, at and at[2] or 0
        local dx, dy = x - (last and last[1] or x), y - (last and last[2] or y)
        last = { x, y }
        return dx, dy
    end
end

-- Holds an arrow key on the demo frame with the real Nudge, past the wait.
local function heldReal(DUI, key)
    local a = demo(DUI)
    a.__center = { UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 }
    local moved = follow(DUI, a)
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    stub.keysDown[key] = true
    editor:GetScript("OnKeyDown")(editor, key)
    moved()
    tick(DUI, DUI.Movers.HOLD_WAIT + 0.01)
    return moved, editor
end

T.test("a held nudge moves the frame for real, and a fight starting ends it", function()
    local DUI = stub.Load()
    local moved = heldReal(DUI, "RIGHT")
    T.truthy(moved() > 0, "the repeat moved it right")
    tick(DUI, DUI.Movers.HOLD_BEAT)
    T.truthy(moved() > 0, "and again each beat")
    stub.EnterCombat()
    tick(DUI, 1)
    T.eq(moved(), 0, "no step after the fight starts")
    T.falsy(holding(DUI), "and nothing left running")
    stub.LeaveCombat()
    tick(DUI, 1)
    T.eq(moved(), 0, "the fight ending doesn't start it again")
end)

T.test("a held nudge ends when the editor moves to another frame", function()
    local DUI = stub.Load()
    local b = CreateFrame("Frame", nil, UIParent)
    DUI.Movers.Register(b, "demo2", "Demo 2", { "CENTER", nil, "CENTER", 0, 0 })
    b.__center = { UIParent:GetWidth() / 2 + 300, UIParent:GetHeight() / 2 }
    local moved = heldReal(DUI, "RIGHT")
    moved()
    DUI.Movers.OpenEditor("demo2")
    tick(DUI, 1)
    tick(DUI, 1)
    T.eq(moved(), 0, "the first frame stops")
    T.isnil(DUI.DB.Positions().demo2, "and the held key doesn't move the new one")
    T.falsy(holding(DUI))
end)

T.test("a held nudge ends when the editor closes", function()
    local DUI = stub.Load()
    local moved = heldReal(DUI, "UP")
    local _, dy = moved()
    T.truthy(dy > 0, "moving up while held")
    DUI.Movers.CloseEditor()
    T.falsy(holding(DUI), "closing ends it at once, before the fade")
    tick(DUI, 1)
    _, dy = moved()
    T.eq(dy, 0)
end)

T.test("a held nudge button pauses while the cursor is off it", function()
    local DUI = stub.Load()
    local a = demo(DUI)
    a.__center = { UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 }
    local moved = follow(DUI, a)
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    local wasDown = _G.IsMouseButtonDown
    _G.IsMouseButtonDown = function() return true end
    stub.MouseEnter(editor.right)
    editor.right:GetScript("OnMouseDown")(editor.right, "LeftButton")
    moved()
    tick(DUI, DUI.Movers.HOLD_WAIT + 0.01)
    T.truthy(moved() > 0, "held on the button: moving")
    stub.MouseLeave(editor.right)
    tick(DUI, DUI.Movers.HOLD_BEAT)
    tick(DUI, DUI.Movers.HOLD_BEAT)
    T.eq(moved(), 0, "off the button: no steps")
    T.truthy(holding(DUI), "but still held")
    stub.MouseEnter(editor.right)
    tick(DUI, DUI.Movers.HOLD_BEAT)
    T.truthy(moved() > 0, "back on it: moving again")
    _G.IsMouseButtonDown = wasDown
end)

T.test("a held nudge button clears its press when the editor closes, so a controller click still works", function()
    local DUI = stub.Load()
    local a = demo(DUI)
    a.__center = { UIParent:GetWidth() / 2, UIParent:GetHeight() / 2 }
    local moved = follow(DUI, a)
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local editor = DUI.Movers.Editor()
    local wasDown = _G.IsMouseButtonDown
    _G.IsMouseButtonDown = function() return true end
    stub.MouseEnter(editor.right)
    editor.right:GetScript("OnMouseDown")(editor.right, "LeftButton")
    moved()
    DUI.Movers.CloseEditor()
    T.falsy(editor.right.pressed, "closing clears pressed")
    _G.IsMouseButtonDown = wasDown
    -- A later controller click (OnClick with no OnMouseDown) still nudges.
    DUI.Movers.OpenEditor("demo")
    editor.right:Click()
    T.truthy(moved() > 0, "the next controller click nudges")
end)

T.test("Options leaves unlock mode for the frame's settings", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.OPTIONS.demo = { "General.layout" }
    local opened
    local panel = DUI.OptionsPanel
    local show = panel.Show
    panel.Show = function(page) opened = page; T.falsy(DUI.Movers.unlocked, "locked first") end
    local get = DUI.Options.GetPage
    DUI.Options.GetPage = function() return {} end
    DUI.Movers.Unlock()
    DUI.Movers.OpenOptions("demo")
    panel.Show, DUI.Options.GetPage = show, get
    T.eq(opened, "General.layout")
end)

T.test("a locked piece can't be nudged, typed or reset, and its handle goes under the others", function()
    local DUI = stub.Load()
    local f = demo(DUI)
    f:SetSize(100, 40)
    local g = CreateFrame("Frame", "UnderFrame", UIParent)
    g:SetSize(100, 40)
    DUI.Movers.Register(g, "under", "Under", { "BOTTOM", nil, "BOTTOM", -200, 240 })
    DUI.Movers.Unlock()
    f.__center = { UIParent:GetWidth() / 2 + 64, UIParent:GetHeight() / 2 }
    DUI.Movers.Save("demo")
    T.truthy(DUI.DB.Positions().demo, "a spot saved")
    local x0, y0 = DUI.Movers.Position("demo")
    DUI.Movers.SetLocked("demo", true)
    T.truthy(DUI.Movers.Locked("demo"))
    DUI.Movers.Nudge("demo", 10, 0)
    DUI.Movers.SetExact("demo", 300, 300)
    local x, y = DUI.Movers.Position("demo")
    T.eq(x, x0); T.eq(y, y0, "stays put")
    local h = DUI.Movers.Handle("demo")
    h:GetScript("OnMouseUp")(h, "RightButton")
    T.truthy(DUI.DB.Positions().demo, "right-click does not reset it")
    T.truthy(h.lock:IsShown(), "the lock mark shows")
    -- The fake game doesn't work out edges from anchors: give both handles a box.
    local function box(hh, l, b)
        function hh.GetLeft() return l end
        function hh.GetRight() return l + 100 end
        function hh.GetBottom() return b end
        function hh.GetTop() return b + 40 end
    end
    box(h, 100, 100)
    box(DUI.Movers.Handle("under"), 150, 120)
    T.eq(DUI.Movers.Overlapping("demo")[1], "under", "the handle beneath it is listed")
    DUI.Movers.OpenEditor("demo")
    T.truthy(DUI.Movers.Editor().under:IsShown(), "the editor offers it")
    DUI.Movers.SetLocked("demo", false)
    T.falsy(h.lock:IsShown() and h.lock:GetAlpha() > 0.99, "the mark goes")
    h:GetScript("OnMouseUp")(h, "RightButton")
    T.isnil(DUI.DB.Positions().demo, "unlocked: right-click resets it again")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Pieces stacked in one spot (the QoL banners near the top middle) must each
-- be reachable: Alt-click goes down the pile, and around again.
T.test("Alt-click on stacked handles brings up each one under the mouse in turn", function()
    local DUI = stub.Load()
    DUI:Set("general", "motion", false)
    local keys = { "pa", "pb", "pc" }
    for _, k in ipairs(keys) do
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(100, 40)
        DUI.Movers.Register(f, k, k, { "TOP", nil, "TOP", 0, -100 })
    end
    local far = CreateFrame("Frame", nil, UIParent)
    far:SetSize(100, 40)
    DUI.Movers.Register(far, "far", "far", { "BOTTOM", nil, "BOTTOM", 0, 100 })
    DUI.Movers.Unlock()
    local H = {}
    for _, k in ipairs(keys) do H[k] = DUI.Movers.Handle(k); H[k].__over = true end
    H.pa:Raise()
    local function top()
        local best, lv
        for _, k in ipairs(keys) do
            if not lv or H[k]:GetFrameLevel() > lv then best, lv = k, H[k]:GetFrameLevel() end
        end
        return best
    end
    T.eq(top(), "pa")
    stub.alt = true
    local seen = {}
    for i = 1, 3 do
        local was = top()
        H[was]:GetScript("OnMouseUp")(H[was], "LeftButton")
        local now = top()
        T.truthy(now ~= was, "click " .. i .. ": another handle came up")
        T.eq(DUI.Movers.Editor().key, now, "its editor opens")
        seen[now] = true
    end
    stub.alt = false
    T.truthy(seen.pa and seen.pb and seen.pc, "every handle in the pile was reached")
    T.eq(top(), "pa", "around again")
    for _, k in ipairs(keys) do H[k].__over = false end
    T.isnil(DUI.Movers.CycleUnder("far"), "a handle with nothing under it stays")
    T.isnil(DUI.DB.Positions().pa, "nothing moved")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("Keys lists every registered key in registration order, as a copy the caller can't change", function()
    local DUI = stub.Load()
    local expected = DUI.Movers.Keys()
    demo(DUI, nil, "a"); demo(DUI, nil, "b")
    expected[#expected + 1] = "a"; expected[#expected + 1] = "b"
    local keys = DUI.Movers.Keys()
    T.deq(keys, expected)
    keys[1], keys[#keys + 1] = "overwritten", "intruder"
    T.deq(DUI.Movers.Keys(), expected, "the caller's edits never reach the registry")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Controller mode: the game's controller bars across the bottom middle.
local function padOn(on)
    local m = { shownFrames = {}, FrameShown = function() end, FrameHidden = function() end }
    _G.GamepadMode = on and { FrameControlsManager = m } or nil
    _G.InputUtil = on and { IsGamepadUIEnabled = function() return true end } or nil
    local w = UIParent:GetWidth()
    local bars = _G.GamepadMainActionBarFrame or CreateFrame("Frame", "GamepadMainActionBarFrame", UIParent)
    function bars:GetLeft() return w / 2 - 328 end
    function bars:GetRight() return w / 2 + 328 end
    function bars:GetBottom() return 0 end
    function bars:GetTop() return 202 end
    bars:SetShown(on)
end

local function sized(DUI, key, default, w, h)
    local f = demo(DUI, default, key)
    f:SetSize(w, h)
    DUI.Movers.Apply(key)
    return f
end

local function y(f) return select(5, f:GetPoint(1)) end

T.test("controller mode: pieces never moved start above the game's controller bars, and come back without them", function()
    local DUI = stub.Load({ before = function()
        DaylightUIDB = { positions = { placed = { 0, -UIParent:GetHeight() / 2 + 60 } } }
    end })
    local low = sized(DUI, "low", { "BOTTOM", nil, "BOTTOM", 0, 100 }, 200, 40)
    local onTop = sized(DUI, "onTop", { "BOTTOM", nil, "BOTTOM", 0, 230 }, 100, 30)
    local aside = sized(DUI, "aside", { "BOTTOMRIGHT", nil, "BOTTOMRIGHT", -10, 10 }, 100, 40)
    local wide = sized(DUI, "wide", { "BOTTOM", nil, "BOTTOM", 0, 0 }, UIParent:GetWidth(), 20)
    local placed = sized(DUI, "placed", nil, 100, 30)
    local bar = CreateFrame("Frame", "DemoBar", UIParent)
    bar:SetSize(400, 40)
    DUI.Movers.Register(bar, "actionbars.bar1", "Bar", { "BOTTOM", nil, "BOTTOM", 0, 40 }, { padHidden = true })
    local totems = sized(DUI, "actionbars.totembar2", { "BOTTOM", nil, "BOTTOM", 300, 100 }, 100, 30)
    local before = select(5, placed:GetPoint(1))

    padOn(true)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    -- The lowest piece on the bars clears their top (202) by the gap: up 110.
    T.eq(y(low), 210, "clears the bars")
    T.eq(y(onTop), 340, "what it lands on goes up with it, by the same amount")
    T.eq(y(aside), 10, "a piece beside the bars stays")
    T.eq(y(wide), 0, "a piece along the whole edge stays")
    T.eq(select(5, placed:GetPoint(1)), before, "a piece placed by hand stays")
    T.eq(y(bar), 40, "a piece that hides in controller mode stays")
    T.eq(y(totems), 210, "another piece of the action bars' is lifted like the rest")
    local _, _, ay = DUI.Movers.DefaultSpot("low")
    T.eq(ay - (-UIParent:GetHeight() / 2), 210, "its default spot says where it starts")

    padOn(false)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    T.eq(y(low), 100, "back without the controller")
    T.eq(y(onTop), 230)
    _G.GamepadMainActionBarFrame:Hide()
end)

T.test("controller mode: a piece reset by hand goes back above the bars", function()
    local DUI = stub.Load()
    local low = sized(DUI, "low", { "BOTTOM", nil, "BOTTOM", 0, 100 }, 200, 40)
    padOn(true)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    T.eq(y(low), 210)
    DUI.Movers.MoveTo("low", 0, 0)
    T.eq(y(low), 0, "placed by hand")
    DUI.Movers.Reset("low")
    stub.RunTimers()
    T.eq(y(low), 210)
    padOn(false)
    _G.GamepadMainActionBarFrame:Hide()
end)

T.test("controller mode: the unit frames' fixed spots are lifted with the rest", function()
    local DUI = stub.Load()
    local f = sized(DUI, "unitframes.player", nil, 200, 50)
    local was = select(5, f:GetPoint(1))
    padOn(true)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    T.truthy(select(5, f:GetPoint(1)) > was, "the player frame starts higher")
    padOn(false)
    _G.GamepadMainActionBarFrame:Hide()
end)

T.test("controller mode: the pet frame and the player cast bar go up with the player frame", function()
    local DUI = stub.Load()
    local player = sized(DUI, "unitframes.player", nil, 200, 50)
    local pet = sized(DUI, "unitframes.pet", nil, 120, 30)
    local cast = sized(DUI, "unitframes.playerCastbar", { "BOTTOM", nil, "BOTTOM", 0, 180 }, 240, 20)
    local gap = y(player) - y(pet)
    local castWas = y(cast)
    padOn(true)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    T.truthy(y(pet) > -352.22, "the pet starts higher")
    T.eq(y(player) - y(pet), gap, "and stays as far from the player frame as without the controller")
    T.truthy(y(cast) > castWas, "the player cast bar starts higher")
    T.truthy(y(cast) >= 202, "clear of the bars (their top is 202 up)")
    padOn(false)
    _G.GamepadMainActionBarFrame:Hide()
end)

-- No profile flag: the game's controller mode alone lifts the pieces, and
-- turning it off puts them back.
T.test("controller mode: turning the controller on and off lifts the pieces and puts them back, in any profile", function()
    local DUI = stub.Load()
    local low = sized(DUI, "low", { "BOTTOM", nil, "BOTTOM", 0, 100 }, 200, 40)
    T.falsy(DUI.DB.General().padFeatures, "a profile without the flag")
    padOn(true)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    T.eq(y(low), 210, "above the bars")
    padOn(false)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    T.eq(y(low), 100, "controller off: back")
    _G.GamepadMainActionBarFrame:Hide()
end)

T.test("controller mode: a piece whose default is a center offset or an anchored spot is lifted the same way", function()
    local DUI = stub.Load()
    local h = UIParent:GetHeight()
    DUI.Movers.DEFAULTS.byPair = { 0, -h / 2 + 120 }
    DUI.Movers.DEFAULTS.byAt = { at = "CENTER", ax = 0, ay = -h / 2 + 120 }
    local pair = sized(DUI, "byPair", { "BOTTOM", nil, "BOTTOM", 0, 100 }, 200, 40)
    local at = sized(DUI, "byAt", { "BOTTOM", nil, "BOTTOM", 0, 100 }, 200, 40)
    local y0p, y0a = y(pair), y(at)
    padOn(true)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    local up = y(pair) - y0p
    T.truthy(up > 0, "the {x, y} default goes up")
    T.eq(y(at) - y0a, up, "the anchored default goes up by the same amount")
    padOn(false)
    DUI.Fire("PadChanged")
    stub.RunTimers()
    T.eq(y(pair), y0p); T.eq(y(at), y0a)
    DUI.Movers.DEFAULTS.byPair, DUI.Movers.DEFAULTS.byAt = nil, nil
    _G.GamepadMode, _G.InputUtil = nil, nil
end)

-- A player's report: in unlock mode the player frame vanished, with its handle,
-- the moment it was dragged (after its editor had been opened and closed), and
-- stayed gone. The game's own StartMoving had been moving the frame. Now the
-- mouse moves the handle, the frame is put under it with a plain SetPoint, and a
-- drop with no spot to read puts the frame back where it was saved.
T.test("dragging the player frame moves its handle, the frame follows, and a drop never leaves it lost", function()
    local DUI, ns = stub.Load({ module = true })
    local M = DUI.Movers
    local f = ns.frames.player
    local key = "unitframes.player"
    local halfW, halfH = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    local d = M.DEFAULTS[key]
    DUI.DB.General().magnet = false     -- the grid path: the drop's spot is exact
    M.Unlock()
    local h = M.Handle(key)
    T.truthy(h and h:IsShown(), "the player frame has its handle")
    M.OpenEditor(key)
    M.Editor().close:Click()
    -- The fake game has no layout: the handle and the frame are told where they are.
    f.__center = { halfW + d[1], halfH + d[2] }
    h.__center = { halfW + d[1], halfH + d[2] }
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    T.falsy(f.__moving, "the frame itself is never handed to the game's StartMoving")
    T.truthy(h.__moving, "the handle is what the mouse moves")
    T.eq(select(2, h:GetPoint(1)), UIParent, "the handle stands on its own while dragged")
    h.__center = { halfW - 100, halfH - 140 }
    h:GetScript("OnUpdate")(h, 0.016)
    local r = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, UIParent); T.eq(rp, "CENTER")
    T.near(x, -100 / r, 1e-6); T.near(y, -140 / r, 1e-6, "the frame is under the handle each frame")
    h:GetScript("OnDragStop")(h)
    h:GetScript("OnMouseUp")(h, "LeftButton")
    T.falsy(h.__moving)
    T.isnil(h:GetScript("OnUpdate"), "nothing runs once dropped")
    local saved = DUI.DB.Positions()[key]
    T.truthy(saved, "the drop is saved")
    T.near(saved[1], DUI.Pixel.Snap(UIParent, M.OnGrid(-100)), 1e-6, "where the handle was let go")
    T.near(saved[2], DUI.Pixel.Snap(UIParent, M.OnGrid(-140)), 1e-6)
    p, rel, rp, x, y = f:GetPoint(1)
    T.eq(rel, UIParent); T.near(x, saved[1] / r, 1e-6); T.near(y, saved[2] / r, 1e-6, "the frame sits on its saved spot")
    T.eq(select(2, h:GetPoint(1)), f, "the handle hangs over its frame again")
    -- The worst case: the game loses the frame mid-drag and neither it nor the
    -- handle can say where they are. The drop puts it back on its saved spot.
    DUI.DB.General().magnet = true
    h:GetScript("OnMouseDown")(h, "LeftButton")
    h:GetScript("OnDragStart")(h)
    f:ClearAllPoints()
    f.__center, h.__center = nil, nil
    h:GetScript("OnUpdate")(h, 0.016)
    T.noerror(function() h:GetScript("OnDragStop")(h) end, "a drop with nothing to read")
    p, rel, rp, x, y = f:GetPoint(1)
    T.eq(p, "CENTER", "the frame is placed again, not left lost"); T.eq(rel, UIParent)
    T.near(x, saved[1] / r, 1e-6); T.near(y, saved[2] / r, 1e-6, "back on its saved spot")
    T.eq(select(2, h:GetPoint(1)), f, "its handle over it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    M.Lock()
end)

-- The editor hangs off the handle, so it stays open and goes along while you drag.
for _, game in ipairs({ "forever", "retail" }) do
    T.test("editor: X and Y follow a drag, a drop and a reset (" .. game .. ")", function()
        local DUI = stub.Load({ game = game })
        DUI:Set("general", "gridSnap", false)
        DUI:Set("general", "magnet", false)
        local w, hh = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
        for _, proxy in ipairs({ false, true }) do
            local key = proxy and "stand" or "demo"
            local f = CreateFrame("Frame", nil, UIParent)
            f:SetSize(40, 40)
            local function measured(o)
                o.GetCenter = function(self)
                    local p, _, _, x, y = self:GetPoint(1)
                    if p == "CENTER" then return w + (x or 0), hh + (y or 0) end
                    return w, hh
                end
            end
            measured(f)
            DUI.Movers.Register(f, key, "Demo", { "CENTER", nil, "CENTER", 0, 0 },
                proxy and { proxy = true, home = function() return 0, 0 end } or nil)
            DUI.Movers.Unlock()
            DUI.Movers.OpenEditor(key)
            local ed, h = DUI.Movers.Editor(), DUI.Movers.Handle(key)
            local function mouse(x, y) h:ClearAllPoints(); h:SetPoint("CENTER", UIParent, "CENTER", x, y) end
            measured(h)
            h:GetScript("OnDragStart")(h)
            mouse(120, -30)
            h:GetScript("OnUpdate")(h, 0.02)
            T.eq(ed.x:GetText(), "120", key .. " while dragging"); T.eq(ed.y:GetText(), "-30")
            mouse(200, 60)
            h:GetScript("OnDragStop")(h)
            stub.RunTimers()
            local saved = DUI.DB.Positions()[key]
            local x, y = ed.x:GetText(), ed.y:GetText()
            T.near(tonumber(x), saved[1], 0.1, key .. " dropped"); T.near(tonumber(y), saved[2], 0.1)
            DUI:Set("general", "motion", false)
            DUI.Movers.Reset(key)
            T.eq(ed.x:GetText(), "0", key .. " reset"); T.eq(ed.y:GetText(), "0")
            DUI:Set("general", "motion", true)
            DUI.Movers.CloseEditor()
            DUI.Movers.Lock()
            stub.RunTimers()
        end
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

T.test("editor: a number being typed isn't replaced while its group moves", function()
    local DUI = stub.Load()
    demo(DUI)
    DUI.Movers.Unlock()
    DUI.Movers.OpenEditor("demo")
    local ed = DUI.Movers.Editor()
    ed.x.HasFocus = function() return true end
    ed.x:SetText("12")
    DUI.Movers.ShowSpot()
    T.eq(ed.x:GetText(), "12")
end)
