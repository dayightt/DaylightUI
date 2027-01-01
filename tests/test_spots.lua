local stub = require("stub")

local function spots()
    local _, ns = stub.Load({ module = true, login = false })
    return ns.Spots
end

local BOX = { w = 100, h = 30, padX = 2, padY = 3, cutL = 0, cutR = 0, topInset = 0, bottomInset = 0 }

local function box(over)
    local b = {}
    for k, v in pairs(BOX) do b[k] = v end
    for k, v in pairs(over or {}) do b[k] = v end
    return b
end

T.test("a spot inside: the row's start pinned to that corner, growing the chosen way", function()
    local S = spots()
    local L = S.Layout("bottomleft", "right", box(), {})
    T.eq(L.point, "BOTTOMLEFT"); T.eq(L.relPoint, "BOTTOMLEFT")
    T.eq(L.x, 2); T.eq(L.y, 3)
    T.eq(L.flowAnchor, "BOTTOMLEFT"); T.eq(L.hDir, "Right"); T.eq(L.vDir, "Up")
    L = S.Layout("topright", "left", box(), {})
    T.eq(L.point, "TOPRIGHT"); T.eq(L.relPoint, "TOPRIGHT")
    T.eq(L.x, -2); T.eq(L.y, -3)
    T.eq(L.flowAnchor, "TOPRIGHT"); T.eq(L.hDir, "Left"); T.eq(L.vDir, "Down")
end)

T.test("grow from the middle pins the row's middle (the game's resize keeps it centered)", function()
    local S = spots()
    local L = S.Layout("top", "center", box(), {})
    T.eq(L.point, "TOP"); T.eq(L.relPoint, "TOP"); T.eq(L.x, 0)
    L = S.Layout("center", "center", box(), {})
    T.eq(L.point, "CENTER"); T.eq(L.relPoint, "CENTER"); T.eq(L.x, 0); T.eq(L.y, 0)
    L = S.Layout("above", "center", box(), {})
    T.eq(L.point, "BOTTOM"); T.eq(L.relPoint, "TOP"); T.eq(L.y, S.GAP)
end)

T.test("outside spots sit off the frame's edge", function()
    local S = spots()
    local L = S.Layout("above", "right", box(), {})
    T.eq(L.point, "BOTTOMLEFT"); T.eq(L.relPoint, "TOPLEFT"); T.eq(L.x, 0); T.eq(L.y, S.GAP); T.eq(L.vDir, "Up")
    L = S.Layout("below", "left", box(), {})
    T.eq(L.point, "TOPRIGHT"); T.eq(L.relPoint, "BOTTOMRIGHT"); T.eq(L.y, -S.GAP); T.eq(L.vDir, "Down")
    L = S.Layout("outleft", "right", box(), { line = 40 })
    T.eq(L.point, "RIGHT"); T.eq(L.relPoint, "LEFT"); T.eq(L.x, -S.GAP); T.eq(L.y, 0); T.eq(L.hDir, "Left")
    T.eq(L.line, 40)
    L = S.Layout("outright", "left", box(), { line = 40 })
    T.eq(L.point, "LEFT"); T.eq(L.relPoint, "RIGHT"); T.eq(L.x, S.GAP); T.eq(L.hDir, "Right")
end)

T.test("outside corners: a row of icons can turn back over the frame, its first icon staying put", function()
    local S = spots()
    local function at(spot, grow) return S.Layout(spot, "right", box(), { line = 62, icon = 20, cornerGrow = grow }) end
    -- The first icon's outer edges, off the frame's corner.
    local function first(L)
        if L.point:find("LEFT") then return L.x, L.x + 20 elseif L.point:find("RIGHT") then return L.x - 20, L.x end
        return L.x - 10, L.x + 10
    end
    for spot, side in pairs({ outtopleft = "Left", outtopright = "Right", outbottomleft = "Left", outbottomright = "Right" }) do
        local out = at(spot, "out")
        local a, b = first(out)
        T.eq(out.hDir, side, spot)
        for _, grow in ipairs({ "in", "center" }) do
            local L = at(spot, grow)
            local c, d = first(L)
            T.eq(c, a, spot .. " " .. grow); T.eq(d, b); T.eq(L.y, out.y); T.eq(L.relPoint, out.relPoint)
            T.eq(L.vDir, out.vDir)
        end
        T.eq(at(spot, "in").hDir, side == "Left" and "Right" or "Left", spot .. " turns back")
        T.eq(at(spot, "center").point, spot:find("top") and "BOTTOM" or "TOP")
        local plain = S.Layout(spot, "left", box(), { line = 62 })
        T.eq(plain.point, out.point, "a single piece there is where it was"); T.eq(plain.x, out.x)
    end
    T.eq(S.Out("outtopright", "out", 62, 20), 62); T.eq(S.Out("outtopright", "in", 62, 20), 20)
    T.eq(S.Out("outtopright", "center", 62, 20), 41); T.eq(S.Out("outright", "in", 62, 20), 62)
end)

T.test("outside corners: the piece sits off the frame's corner, growing away from it", function()
    local S = spots()
    local L = S.Layout("outtopleft", "right", box(), {})
    T.eq(L.point, "BOTTOMRIGHT"); T.eq(L.relPoint, "TOPLEFT"); T.eq(L.x, -S.GAP); T.eq(L.y, S.GAP)
    T.eq(L.hDir, "Left"); T.eq(L.vDir, "Up")
    L = S.Layout("outtopright", "left", box(), {})
    T.eq(L.point, "BOTTOMLEFT"); T.eq(L.relPoint, "TOPRIGHT"); T.eq(L.x, S.GAP); T.eq(L.hDir, "Right")
    L = S.Layout("outbottomleft", "right", box({ below = 5 }), {})
    T.eq(L.point, "TOPRIGHT"); T.eq(L.relPoint, "BOTTOMLEFT"); T.eq(L.y, -(S.GAP + 5)); T.eq(L.vDir, "Down")
    L = S.Layout("outbottomright", "right", box(), {})
    T.eq(L.point, "TOPLEFT"); T.eq(L.relPoint, "BOTTOMRIGHT")
    local dots = S.Dots(box())
    T.eq(#dots, 17, "9 on the frame, 8 round it")
    T.eq(S.Nearest(dots, -10, -10), "outtopleft")
    T.eq(S.Nearest(dots, 110, 40), "outbottomright")
    T.eq(S.Nearest(dots, -10, 15), "outleft")
end)

T.test("the angled end is kept clear: spots on that side move in, inside rows get shorter", function()
    local S = spots()
    local L = S.Layout("bottomright", "left", box({ cutR = 9 }), { line = 500 })
    T.eq(L.x, -(2 + 9))
    T.eq(L.line, 100 - 2 * 2 - 9, "capped at the room left of the cut")
    L = S.Layout("topleft", "right", box({ cutL = 7 }), {})
    T.eq(L.x, 2 + 7)
    L = S.Layout("bottomleft", "right", box({ cutR = 9 }), {})
    T.eq(L.x, 2, "the other side keeps its pad")
end)

T.test("the power bar, a corner icon and a name tab push spots clear", function()
    local S = spots()
    T.eq(S.Layout("bottom", "center", box({ bottomInset = 4 }), {}).y, 3 + 4)
    T.eq(S.Layout("top", "center", box({ topInset = 5 }), {}).y, -(3 + 5))
    T.eq(S.Layout("topleft", "right", box({ topReserve = 12 }), {}).line, 100 - 4 - 12)
    T.eq(S.Layout("above", "right", box({ above = 16 }), {}).y, S.GAP + 16)
    T.eq(S.Layout("below", "right", box({ below = 5 }), {}).y, -(S.GAP + 5))
end)

-- A level badge is about as tall as the frame. Hung from the edge like a row
-- of icons, Bottom ended up above Top and a corner hung half off the side.
T.test("one piece sits with its middle on the spot's dot: Top above Middle above Bottom at any size", function()
    local S = spots()
    local b = box({ h = 43, padX = 9, padY = 9, cutR = 9, bottomInset = 12, topInset = 3 })
    local dots = {}
    for _, d in ipairs(S.Dots(b)) do dots[d.spot] = d end
    local COL = { LEFT = 0, RIGHT = b.w }
    local ROW = { TOP = 0, BOTTOM = b.h }
    for _, spot in ipairs({ "topleft", "top", "topright", "left", "center", "right", "bottomleft", "bottom", "bottomright" }) do
        local L = S.Layout(spot, "center", b, { piece = true })
        T.eq(L.point, "CENTER", spot .. ": held by its middle")
        local x, y = b.w / 2, b.h / 2
        for word, at in pairs(COL) do if L.relPoint:find(word) then x = at end end
        for word, at in pairs(ROW) do if L.relPoint:find(word) then y = at end end
        T.eq(x + L.x, dots[spot].x, spot .. ": on its dot, across")
        T.eq(y - L.y, dots[spot].y, spot .. ": on its dot, down")
    end
    local top = S.Layout("top", "center", b, { piece = true })
    local bottom = S.Layout("bottom", "center", b, { piece = true })
    T.truthy(0 - top.y < b.h / 2, "Top is above the middle")
    T.truthy(b.h - bottom.y > b.h / 2, "Bottom is below it")
    local L = S.Layout("topright", "center", b, { piece = true, x = 4, y = -2 })
    T.eq(L.x, -(9 + 9) + 4); T.eq(L.y, -9 - 2, "the nudge adds on")
    -- A row is laid out as before, and so is a piece outside the frame.
    L = S.Layout("bottom", "center", b, {})
    T.eq(L.point, "BOTTOM"); T.eq(L.y, 9 + 12)
    local out, same = S.Layout("outtopleft", "center", b, { piece = true }), S.Layout("outtopleft", "center", b, {})
    T.eq(out.point, same.point); T.eq(out.x, same.x); T.eq(out.y, same.y)
end)

T.test("nudges add on; unknown spots and grows fall back to the middle, growing right", function()
    local S = spots()
    local L = S.Layout("center", "center", box(), { x = 5, y = -4 })
    T.eq(L.x, 5); T.eq(L.y, -4)
    L = S.Layout("nowhere", "sideways", box(), {})
    T.eq(L.relPoint, "CENTER"); T.eq(L.point, "LEFT"); T.eq(L.hDir, "Right")
end)

T.test("every spot has a label and a dot; the nearest dot wins", function()
    local S = spots()
    for _, s in ipairs(S.ORDER) do T.truthy(S.LABELS[s], s) end
    local dots = S.Dots(box({ cutR = 9 }))
    T.eq(#dots, #S.ORDER)
    T.eq(S.Nearest(dots, 1, 1), "topleft")
    T.eq(S.Nearest(dots, 50, 15), "center")
    T.eq(S.Nearest(dots, 50, -20), "above")
    local tr
    for _, d in ipairs(dots) do if d.spot == "topright" then tr = d end end
    T.eq(tr.x, 100 - 2 - 9, "the slanted side's dots sit in from the cut")
end)

T.test("a drop near a dot snaps onto it; anywhere else keeps the offset as a nudge", function()
    local S = spots()
    local dots = S.Dots(box())
    local spot, x, y = S.Drop(dots, 52, 17)
    T.eq(spot, "center"); T.eq(x, 0); T.eq(y, 0)
    spot, x, y = S.Drop(dots, 50 + 20, 15 + 1)
    T.eq(spot, "center"); T.eq(x, 20); T.eq(y, -1, "y up, as SetPoint takes it")
end)

T.test("a corner icon pushes a row in that corner past it, and shortens it", function()
    local S = spots()
    local L = S.Layout("bottomright", "left", box({ corners = { bottomright = 12 } }), {})
    T.eq(L.x, -(2 + 12))
    T.eq(L.line, 100 - 4 - 12)
    L = S.Layout("bottomleft", "right", box({ corners = { bottomright = 12 } }), {})
    T.eq(L.x, 2, "another corner's icon changes nothing")
end)

T.test("a resize is clamped and rounded to the step", function()
    local S = spots()
    T.eq(S.Resize(14, 3.4, 10, 32, 1), 17)
    T.eq(S.Resize(14, -10, 10, 32, 1), 10)
    T.eq(S.Resize(30, 9, 10, 32, 1), 32)
    T.eq(S.Resize(100, 7, 40, 160, 5), 105)
end)

T.test("a portrait ring past the outer end: beside spots clear it, rows over and under start past it", function()
    local S = spots()
    local b = box({ outL = 30, aboveInL = 22, belowInL = 14 })
    local L = S.Layout("outleft", "left", b, {})
    T.eq(L.x, -(S.GAP + 30), "beside the frame, past the ring")
    T.eq(S.Layout("outtopleft", "left", b, {}).x, -(S.GAP + 30))
    T.eq(S.Layout("outright", "right", b, {}).x, S.GAP, "the other side has no ring")
    T.eq(S.Layout("below", "right", b, {}).x, 14, "under the frame, from past the ring")
    T.eq(S.Layout("above", "right", b, {}).x, 22, "over the frame, from past the name tab's start")
    T.eq(S.Layout("below", "left", b, {}).x, 0, "pinned at the other end: nothing in the way")
    T.eq(S.Layout("below", "center", b, {}).x, 0)
    local R = S.Layout("below", "left", box({ belowInR = 9 }), {})
    T.eq(R.x, -9, "a ring on the right end")
    local dots = S.Dots(b)
    for _, d in ipairs(dots) do
        if d.spot == "outleft" then T.eq(d.x, -S.DOT_OUT - 30, "its dot past the ring too") end
    end
end)

-- On the unit frames: the level badge, elite crest and resting Zzz are single pieces.
local function login(before)
    local DUI, ns = stub.Load({ module = true, before = before })
    return DUI, ns
end

T.test("the level badge on Top, Middle and Bottom sits in that row, a corner inside its corner", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    DUI:Set("UnitFrames", "player.showLevel", true)
    stub.RunTimers()
    local f = ns.frames.player
    local level = f.status.icons.level
    local function at(spot)
        DUI:Set("UnitFrames", "player.levelPos", spot)
        stub.RunTimers()
        ns.UF.UpdateAll(f, true)
        local point, rel, relPoint, x, y = level:GetPoint(1)
        T.eq(rel, f, spot .. ": on the frame")
        T.eq(point, "CENTER", spot .. ": held by its middle")
        return relPoint, x, y
    end
    local relPoint, _, y = at("top")
    T.eq(relPoint, "TOP"); T.truthy(y < 0 and -y < f:GetHeight() / 2, "Top: in the top half")
    relPoint, _, y = at("center")
    T.eq(relPoint, "CENTER"); T.eq(y, 0, "Middle: the middle")
    relPoint, _, y = at("bottom")
    T.eq(relPoint, "BOTTOM"); T.truthy(y > 0 and y < f:GetHeight() / 2, "Bottom: in the bottom half, below Top")
    local x
    relPoint, x, y = at("topright")
    T.eq(relPoint, "TOPRIGHT"); T.truthy(x < 0 and y < 0, "Top right: its middle inside the corner")
    T.isnil(DUI:Get("UnitFrames", "player.levelSpotOld"), "a new profile has nothing kept from before")
end)

T.test("a profile from before keeps its level badge, crest and Zzz where they were until a spot is picked", function()
    local _, ns = login()
    local p = { modules = { UnitFrames = { groupFrames = 32,
        target = { levelPos = "bottom", crestPos = "topright" },
        player = { restPos = "top", levelPos = "center" },
        focus = { levelPos = "outleft" },
        party = { levelPos = "topleft" } } }, positions = {}, general = {} }
    ns.UpgradeGroupFrames(p)
    local uf = p.modules.UnitFrames
    T.eq(uf.target.levelSpotOld, true, "an inside spot keeps the old placement")
    T.eq(uf.target.crestSpotOld, true)
    T.eq(uf.player.restSpotOld, true)
    T.eq(uf.party.levelSpotOld, true)
    T.isnil(uf.player.levelSpotOld, "Middle never moved")
    T.isnil(uf.focus.levelSpotOld, "nor did a spot outside the frame")
    local fresh = { modules = { UnitFrames = { target = { levelPos = "bottom" } } }, positions = {}, general = {} }
    ns.UpgradeGroupFrames(fresh)
    T.isnil(fresh.modules.UnitFrames.target.levelSpotOld, "a new profile gets the fixed spots")
end)

T.test("a kept level badge spot draws as before, and picking a spot again puts it on the dot", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Me", isPlayer = true, class = "PALADIN", level = 8 }
    end)
    DUI:Set("UnitFrames", "player.showLevel", true)
    DUI:Set("UnitFrames", "player.levelPos", "bottom")
    DUI:Set("UnitFrames", "player.levelSpotOld", true)
    stub.RunTimers()
    local f = ns.frames.player
    local level = f.status.icons.level
    ns.UF.UpdateAll(f, true)
    local point, _, relPoint = level:GetPoint(1)
    T.eq(point, "BOTTOM", "hung from the edge, as it was")
    T.eq(relPoint, "BOTTOM")
    -- A nudge is not a new pick.
    DUI:Set("UnitFrames", "player.levelY", 3)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.eq(DUI:Get("UnitFrames", "player.levelSpotOld"), true, "a nudge leaves it")
    T.eq((level:GetPoint(1)), "BOTTOM")
    -- Design mode drops the spot and its nudge together.
    DUI.Batch(function()
        DUI:Set("UnitFrames", "player.levelPos", "bottom")
        DUI:Set("UnitFrames", "player.levelX", 0)
        DUI:Set("UnitFrames", "player.levelY", 0)
    end)
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.isnil(DUI:Get("UnitFrames", "player.levelSpotOld"), "a picked spot lets go of the old placement")
    T.eq((level:GetPoint(1)), "CENTER", "now on the spot's dot")
end)

-- The real rows, in both games: an update moves nobody's icons, though the plain grow
-- direction saved with the corner never did anything, and picking one turns the row.
local Check = require("release_check")
for _, game in ipairs({ "forever", "retail" }) do
    T.test("outside corners, " .. game .. ": saved rows stay, and a picked direction turns them", function()
        local sv = Check.Copy(require(game == "retail" and "release_data_retail" or "release_data").saved)
        for _, p in pairs(sv.profileData) do
            p.modules.UnitFrames.targetAuras = { buffSpot = "outtopright", buffGrow = "left" }
            p.modules.UnitFrames.party = { auras = { buffs = { show = true, which = "all", spot = "outtopright", grow = "left" } } }
            p.modules.Nameplates = { buffs = true, buffSpot = "outtopright", buffGrow = "left" }
        end
        local DUI, ns = Check.Load(sv, game)
        local NP = stub.nameplates
        stub.units.party1 = { name = "Jaina", class = "MAGE", isPlayer = true }
        local h = ns.Party.header
        local b = CreateFrame("Button", "DaylightUIPartyHeaderUnitButton1", h)
        b:SetAttribute("unit", "party1")
        h.initialConfigFunction(h, b:GetName())
        stub.FireEvent("NAME_PLATE_UNIT_ADDED", "nameplate1")
        stub.RunTimers()
        local function row(which)
            if which == "target" then return ns.auras.buffs end
            if which == "plate" then return NP.Manager.byUnit.nameplate1.auras.buffs end
            for _, c in ns.AuraGroups.Containers(b.auraSet) do
                local rec = ns.AuraGroups.Placed(c)
                if rec and rec.def.key == "buffs" then return c end
            end
        end
        local KEYS = { target = { "UnitFrames", "targetAuras.buffCornerGrow" }, plate = { "Nameplates", "buffCornerGrow" },
                       party = { "UnitFrames", "party.auras.buffs.cornerGrow" } }
        for which, key in pairs(KEYS) do
            local p, _, rp, x = row(which):GetPoint(1)
            T.eq(p .. " " .. rp, "BOTTOMLEFT TOPRIGHT", which .. " stays where it was")
            DUI:Set(key[1], key[2], "in")
            stub.RunTimers()
            local p2, _, rp2, x2 = row(which):GetPoint(1)
            T.eq(p2 .. " " .. rp2, "BOTTOMRIGHT TOPRIGHT", which .. " turns back over the frame")
            T.truthy(x2 > x + 8, which .. ": its first icon still past the corner")
        end
        -- This loader leaves out game parts the bags need, so only these two count.
        for _, e in ipairs(stub.errors) do
            T.falsy(tostring(e):find("UnitFrames", 1, true) or tostring(e):find("Nameplates", 1, true) or tostring(e):find("Spots", 1, true), tostring(e))
        end
    end)
end
