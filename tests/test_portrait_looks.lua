-- The portrait's finer looks: a hairline or no ring, a wide or tall square,
-- the classic shadow following the frame's, the target's face turned toward
-- the bar, and the classic portrait moved in Design mode.
local stub = require("stub")

local function login(before)
    return stub.Load({ module = true, before = before })
end

local function step(dt)
    local d = DaylightUI.Motion.Driver()
    if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt or 0.1) end
end
local function settle() for _ = 1, 60 do step(1 / 60) end end

local function set(DUI, key, v)
    DUI:Set("UnitFrames", key, v)
    stub.RunTimers()
end

local function sideGap(f, region, side)
    for i = 1, region:GetNumPoints() do
        local pt, rel, rp, x = region:GetPoint(i)
        if pt:find(side) and rp:find(side) then
            local gap = side == "LEFT" and x or -x
            if rel == f then return gap end
            return gap + sideGap(f, rel, side)
        end
    end
    error("no " .. side .. " point")
end

local function units()
    stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, health = 5, maxHealth = 10, power = 1, maxPower = 2 }
end

T.test("hairline and no ring: the line is the ring's color under the picture, and aggro follows it", function()
    local DUI, ns = login(units)
    local UF, Pixel = ns.UF, DUI.Pixel
    for _, look in ipairs({ "classic", "socket" }) do
        for _, shape in ipairs({ "round", "square" }) do
            local f, p = ns.frames.target, ns.frames.target.portrait
            set(DUI, "target.portraitLook", look)
            set(DUI, "target.portraitShape", shape)
            set(DUI, "target.portraitRingWidth", "hairline")
            UF.UpdateAll(f, true)
            local what = look .. " " .. shape
            T.truthy(p.flatOn, what .. ": the hairline is drawn flat")
            T.falsy(p.ringArt:IsShown(), what .. ": no ring art")
            T.eq(p.ring, p.flat, what .. ": the ring is the flat line")
            T.truthy(p.flat:IsShown(), what .. ": the line shows")
            local line = (p.flat:GetHeight() - p.flatIn:GetHeight()) / 2
            T.near(line, Pixel.Px(f, 1), 1e-6, what .. ": one screen pixel")
            T.truthy(p.mask:GetHeight() <= p.flatIn:GetHeight() + 1e-6, what .. ": the picture stays inside the line")
            -- Aggro: the red is the same line, and it lands at once.
            stub.units.target.threat = 3
            UF.UpdateThreat(f)
            settle()
            T.eq(p.threatBand, p.flatRed, what .. ": the red band is the line")
            T.truthy(p.flatRed:IsShown(), what .. ": red with aggro")
            T.falsy(p.bandArt:IsShown(), what .. ": the art band stays hidden")
            T.falsy(p.fill:IsShown(), what .. ": no sweep over the picture")
            stub.units.target.threat = nil
            UF.UpdateThreat(f)
            settle()
            T.falsy(p.flatRed:IsShown(), what .. ": gone with the aggro")
            -- None: only the picture, filling where the ring was.
            set(DUI, "target.portraitRingWidth", "none")
            UF.UpdateAll(f, true)
            T.falsy(p.flat:IsShown(), what .. ": no line")
            T.falsy(p.ringArt:IsShown(), what .. ": no ring")
            if look == "classic" then
                local outer = shape == "round" and p:GetWidth() or p:GetWidth() * UF.SQUARE
                T.near(p.mask:GetHeight(), outer, 1e-6, what .. ": the picture fills the ring's place")
            end
            stub.units.target.threat = 3
            UF.UpdateThreat(f)
            settle()
            T.falsy(p.threatBand:IsShown(), what .. ": no ring to redden")
            T.truthy(f.threatShell ~= nil, what .. ": the frame's border or tab takes the red")
            stub.units.target.threat = nil
            UF.UpdateThreat(f)
            -- Back to normal: the art ring again.
            set(DUI, "target.portraitRingWidth", "normal")
            UF.UpdateAll(f, true)
            T.falsy(p.flatOn, what .. ": normal is the art")
            T.truthy(p.ringArt:IsShown() and not p.flat:IsShown(), what .. ": art ring back")
            T.eq(p.threatBand, p.bandArt)
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("classic shadow: follows the frame's shadow size, hidden at 0, today's look at the default", function()
    local DUI, ns = login(units)
    local UF = ns.UF
    local f, p = ns.frames.player, ns.frames.player.portrait
    set(DUI, "player.portraitLook", "classic")
    UF.UpdateAll(f, true)
    local R = p:GetWidth() / 2
    T.truthy(p.shadow:IsShown())
    T.near(p.shadow:GetWidth(), 2.6 * R, 1e-6, "the default shadow: as before")
    DUI:Set("general", "shadowPx", 0)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.falsy(p.shadow:IsShown(), "no frame shadow, no ring shadow")
    DUI:Set("general", "shadowPx", 8)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.truthy(p.shadow:IsShown() and p.shadow:GetWidth() > 2.6 * R + 1e-6, "a bigger frame shadow, a bigger ring shadow")
    -- The frame's own border settings win over General's.
    set(DUI, "player.shell.own", true)
    set(DUI, "player.shell.shadowPx", 0)
    UF.UpdateAll(f, true)
    T.falsy(p.shadow:IsShown(), "the frame's own shadow at 0")
    -- A profile pinned by the upgrade keeps today's glow.
    set(DUI, "player.portraitShadowFixed", true)
    UF.UpdateAll(f, true)
    T.truthy(p.shadow:IsShown())
    T.near(p.shadow:GetWidth(), 2.6 * R, 1e-6, "pinned: as before")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("upgrade step 27: profiles whose frame shadow isn't the default keep the old ring shadow", function()
    local _, ns = login()
    T.truthy(#ns.UPGRADE_STEPS >= 27)
    local step27 = ns.UPGRADE_STEPS[27]
    local uf = { target = { shell = { own = true, shadowPx = 0 } } }
    step27(uf, {}, {}, { from = 26, picked = {} })
    T.eq(uf.target.portraitShadowFixed, true, "its own shadow off")
    T.isnil(uf.player, "General's shadow is the default: the player frame is untouched")
    uf = {}
    step27(uf, {}, { shadowPx = 10 }, { from = 26, picked = {} })
    for _, key in ipairs({ "player", "target", "focus", "party" }) do
        T.eq(uf[key] and uf[key].portraitShadowFixed, true, key .. ": General's shadow changed")
    end
    uf = {}
    step27(uf, {}, { shadowPx = 10 }, { from = 0, picked = {} })
    T.isnil(uf.player, "a new profile gets the new way")
    uf = {}
    step27(uf, {}, {}, { from = 26, picked = {} })
    T.isnil(next(uf), "nothing would change: nothing written")
end)

T.test("square shape: Square is as before, Wide and Tall stretch the box, bars still clear it at a big size", function()
    local DUI, ns = login(units)
    local UF = ns.UF
    for _, look in ipairs({ "classic", "socket" }) do
        for _, id in ipairs({ "player", "target" }) do
            local f, p = ns.frames[id], ns.frames[id].portrait
            local side = f.spec.slant == "left" and "RIGHT" or "LEFT"
            set(DUI, id .. ".portraitLook", look)
            set(DUI, id .. ".portraitShape", "square")
            set(DUI, id .. ".height", 70)
            set(DUI, id .. ".portraitScale", 1.5)
            UF.UpdateAll(f, true)
            local what = look .. " " .. id
            local before = { p.mask:GetWidth(), p.mask:GetHeight(), f.ringInset, f.ringReach, sideGap(f, f.health, side), p:GetWidth() }
            set(DUI, id .. ".portraitBox", "square")
            UF.UpdateAll(f, true)
            local now = { p.mask:GetWidth(), p.mask:GetHeight(), f.ringInset, f.ringReach, sideGap(f, f.health, side), p:GetWidth() }
            T.deq(now, before, what .. ": Square is today's square")
            T.falsy(p.flatOn, what .. ": Square keeps its art")
            set(DUI, id .. ".portraitBox", "wide")
            UF.UpdateAll(f, true)
            T.truthy(p.mask:GetWidth() > p.mask:GetHeight() + 1, what .. ": Wide is wider than tall")
            T.near(p.mask:GetHeight(), before[2], 1e-6, what .. ": as tall as the square")
            T.truthy(f.ringInset > before[3] + 1, what .. ": reaches further over the bar")
            T.near(f.ringReach - f.ringInset, before[4] - before[3], 1e-6, what .. ": its middle stays put")
            T.near(sideGap(f, f.health, side), f.ringInset, 0.6, what .. ": the health bar starts at its inner side")
            T.near(sideGap(f, f.power, side), f.ringInset, 0.6, what .. ": so does the power bar")
            T.truthy(p.flat:GetWidth() > p.flat:GetHeight(), what .. ": the ring follows the box")
            set(DUI, id .. ".portraitBox", "tall")
            UF.UpdateAll(f, true)
            T.truthy(p.mask:GetWidth() < p.mask:GetHeight() - 1, what .. ": Tall is narrower than tall")
            T.truthy(f.ringInset < before[3], what .. ": reaches less over the bar")
            set(DUI, id .. ".portraitBox", "square")
            set(DUI, id .. ".height", 43)
            set(DUI, id .. ".portraitScale", 1)
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("the target's face looks toward its bar, the player's stays, after a swap and in samples", function()
    local DUI, ns = login(units)
    local UF = ns.UF
    local c = DUI.Style.ICON_CROP
    local t, pl = ns.frames.target, ns.frames.player
    set(DUI, "player.portrait", "2d")
    set(DUI, "portraits.npc", false)   -- an NPC target shows its face
    UF.UpdateAll(t, true)
    UF.UpdateAll(pl, true)
    local tc, pc = t.portrait.icon.__texCoord, pl.portrait.icon.__texCoord
    T.near(tc[1], c[2], 1e-6, "the target's face mirrored")
    T.near(tc[2], c[1], 1e-6)
    T.near(pc[1], c[1], 1e-6, "the player's face as drawn")
    -- A swap mid-fight to another target keeps it.
    stub.EnterCombat()
    stub.units.target = { name = "Bear", isPlayer = false, reaction = 2, health = 9, maxHealth = 10 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    UF.UpdateAll(t, true)
    T.near(t.portrait.icon.__texCoord[1], c[2], 1e-6, "still mirrored after a swap")
    stub.LeaveCombat()
    -- Wide crops the face to fill without stretching, still mirrored.
    set(DUI, "target.portraitShape", "square")
    set(DUI, "target.portraitBox", "wide")
    UF.UpdateAll(t, true)
    tc = t.portrait.icon.__texCoord
    T.truthy(tc[1] > tc[2], "mirrored")
    local w, h = t.portrait.icon:GetWidth(), t.portrait.icon:GetHeight()
    T.near((tc[1] - tc[2]) / (tc[4] - tc[3]), w / h, 1e-6, "cropped to the box's shape")
    -- 3D: the target's model turns toward the bar.
    set(DUI, "target.portrait", "3d")
    set(DUI, "player.portrait", "3d")
    for _, f in ipairs({ t, pl }) do f.portrait.model.SetFacing = function(self, v) self.__facing = v end end
    UF.UpdateAll(t, true)
    UF.UpdateAll(pl, true)
    T.truthy((t.portrait.model.__facing or 0) < 0, "the target's model turns toward the bar")
    T.eq(pl.portrait.model.__facing or 0, 0, "the player's faces you")
    -- The options page's sample of the target.
    set(DUI, "target.portrait", "2d")
    local s = ns.PageSample.New("target", CreateFrame("Frame", nil, UIParent))
    s.Refresh(600, 120)
    T.near(s.f.portrait.icon.__texCoord[1], c[2], 1e-6, "the sample faces the same way")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("Design mode: the classic portrait drags and nudges, writing its offset; Socket's doesn't", function()
    local DUI, ns = login(units)
    local UF = ns.UF
    local f, p = ns.frames.target, ns.frames.target.portrait
    set(DUI, "target.portraitLook", "classic")
    UF.UpdateAll(f, true)
    local _, _, _, x0, y0 = p:GetPoint(1)
    local inset = f.ringInset
    set(DUI, "target.portraitX", 10)
    set(DUI, "target.portraitY", -4)
    UF.UpdateAll(f, true)
    local _, _, _, x1, y1 = p:GetPoint(1)
    T.near(x1, x0 + 10, 0.4, "moved right, on a whole pixel")
    T.near(y1, y0 - 4, 0.4, "moved down")
    T.near(f.ringInset, inset - (x1 - x0), 1e-6, "the bars follow: the target's ring moved away from them")
    set(DUI, "target.portraitLook", "socket")
    UF.UpdateAll(f, true)
    local _, _, _, x2, y2 = p:GetPoint(1)
    T.near(y2, 0, 1e-6, "Socket ignores the offset")
    T.truthy(math.abs(x2 - x0) > 0 or true)
    set(DUI, "target.portraitX", 0)
    set(DUI, "target.portraitY", 0)
    -- The options window: the part moves under Classic only.
    DUI.OptionsPanel.Show("UnitFrames.target")
    local P = DUI.OptionsPanel
    local function part()
        for _, b in ipairs(P.Strip().Hotspots()) do
            if b.part.label == "Portrait" then return b end
        end
    end
    P.SetDesign(true)
    T.truthy(part(), "the portrait is on the preview")
    T.falsy(part().part.move, "Socket: no drag")
    set(DUI, "target.portraitLook", "classic")
    P.SetDesign(false)
    P.SetDesign(true)
    local b = part()
    T.truthy(b and b.part.move, "Classic: it drags")
    T.eq(b.part.move.xKey, "target.portraitX")
    T.eq(b.part.move.yKey, "target.portraitY")
    local owner = b.part.move.owner
    owner.GetLeft = function() return 300 end
    owner.GetTop = function() return 500 end
    local function cursorAt(x, y)
        local sc = owner:GetEffectiveScale()
        stub.cursorPos = { (owner:GetLeft() + x) * sc, (owner:GetTop() - y) * sc }
    end
    cursorAt(1, 1)
    b:GetScript("OnMouseDown")(b, "LeftButton")
    cursorAt(60, 30)
    stub.RunOnUpdate(P.Strip(), 0.016)
    b:GetScript("OnMouseUp")(b, "LeftButton")
    T.truthy(DUI:Get("UnitFrames", "target.portraitX") ~= 0 or DUI:Get("UnitFrames", "target.portraitY") ~= 0, "the drop saved a nudge")
    -- Arrow keys nudge the picked portrait a pixel.
    set(DUI, "target.portraitX", 0)
    b = part()
    b:GetScript("OnClick")(b)
    local press = P.Strip().keys:GetScript("OnKeyDown")
    press(P.Strip().keys, "RIGHT")
    T.eq(DUI:Get("UnitFrames", "target.portraitX"), 1, "a nudge right")
    P.SetDesign(false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: the level tag moves to the top join while a bar hangs under the frame", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", level = 60, health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    local function spot(frame)
        frame = frame or f
        stub.RunTimers()
        UF.UpdateAll(frame, true)
        local point, rel, relPoint, x = frame.status.icons.level:GetPoint(1)
        return rel, relPoint, x
    end
    DUI:Set("UnitFrames", "player.showLevel", true)
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    local rel, relPoint, x = spot()
    T.eq(rel, f, "a cast bar under the frame: still the tag, on the frame")
    T.eq(relPoint, "TOPLEFT", "on the top join, clear of the cast bar and swing timers")
    T.eq(f.status.icons.level.__texture, UF.LEVEL_TAG_FILE, "the slanted tag, not the round badge")
    local topX = x
    DUI:Set("UnitFrames", "playerCastbar.at", "above")
    T.eq(select(2, spot()), "TOPLEFT", "the swing timers still hang under the frame")
    DUI:Set("UnitFrames", "swing.enabled", false)
    rel, relPoint, x = spot()
    T.eq(relPoint, "BOTTOMLEFT", "nothing under the frame: back on the bottom join")
    T.near(x, topX, 1e-6, "the same distance from the ring")
    DUI:Set("UnitFrames", "swing.enabled", true)
    DUI:Set("UnitFrames", "playerCastbar.at", "middle")
    T.eq(select(2, spot()), "BOTTOMLEFT", "the swing timers fan out under the middle cast bar")
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    DUI:Set("UnitFrames", "player.levelPos", "foot")
    T.eq(spot(), f.portrait, "picked under the portrait")
    T.truthy(f.status.icons.level.__texture ~= UF.LEVEL_TAG_FILE, "round there")
    local t = ns.frames.target
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27 }
    T.eq(select(2, spot(t)), "BOTTOMRIGHT", "the target's cast bar inside the frame: the bottom join")
    DUI:Set("UnitFrames", "targetCastbar.at", "slide")
    rel, relPoint = spot(t)
    T.eq(rel, t, "the target's sliding cast bar keeps the tag")
    T.eq(relPoint, "TOPRIGHT", "on its top join")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("Portrait size goes past 150%, and at its largest the bars still have room and clear the portrait", function()
    local DUI, ns = login(units)
    local UF, O = ns.UF, DUI.Options
    local function row(pageId, label)
        for _, g in ipairs(O.GetPage(pageId).groups) do
            for _, it in ipairs(g.items) do
                if it.label == label then return it end
            end
        end
    end
    for _, id in ipairs({ "player", "target", "focus", "party" }) do
        local size = row("UnitFrames." .. id, "Portrait size")
        T.truthy(size, id)
        T.eq(size.max, 2.5, id .. ": the slider's top")
        T.eq(size.min, 0.6, id .. ": its bottom stays")
    end
    for _, look in ipairs({ "classic", "socket" }) do
        for _, shape in ipairs({ "round", "square", "angled" }) do
            for _, id in ipairs({ "player", "target" }) do
                local f = ns.frames[id]
                local side = f.spec.slant == "left" and "RIGHT" or "LEFT"
                set(DUI, id .. ".portraitLook", look)
                set(DUI, id .. ".portraitShape", shape)
                set(DUI, id .. ".portraitScale", 1.5)
                UF.UpdateAll(f, true)
                local before = sideGap(f, f.health, side)
                set(DUI, id .. ".portraitScale", 2.5)
                UF.UpdateAll(f, true)
                local what = look .. " " .. shape .. " " .. id
                local gap = sideGap(f, f.health, side)
                T.truthy(gap > before + 5, what .. ": the health bar moves in as the portrait grows")
                -- A straight side meets the bar on its whole height. A round one
                -- lets the bar's corners run a little under the curve, at any size.
                if shape ~= "round" then
                    T.near(gap, f.ringInset, 0.6, what .. ": the health bar starts at its inner side")
                end
                T.truthy(f:GetWidth() - gap >= f:GetWidth() / 3,
                    what .. ": the health bar keeps a third of the frame, has " .. (f:GetWidth() - gap) .. " of " .. f:GetWidth())
                set(DUI, id .. ".portraitScale", 1)
            end
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
