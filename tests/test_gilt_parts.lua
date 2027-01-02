-- The Classic theme on everything that isn't a plain border: angled ends, portrait rings,
-- level badges, icon shapes, the round map, nameplates, tooltips and controls. Then a walk
-- over the whole UI for anything still in the usual look's own dark colors.
local stub = require("stub")

local function load(game, parts, off, before)
    local o = { game = game == "retail" and "retail" or nil, login = false, before = before }
    for _, k in ipairs(parts or {}) do o[k] = true end
    local DUI, UF = stub.Load(o)
    if not off then DUI:Set("general", "classicTheme", true) end
    stub.FireEvent("PLAYER_LOGIN")
    if DUI.Fade then DUI.Fade.SkipIntro() end
    return DUI, UF
end
local function file(tex) return string.lower(tostring(tex:GetTexture() or "")) end
local function has(tex, name) return file(tex):find("gilt-" .. name, 1, true) ~= nil end
local function frame(w, h)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(w, h)
    return f
end

for _, game in ipairs({ "forever", "retail" }) do
    local function t(name, fn) T.test("classic theme parts (" .. game .. "): " .. name, fn) end

    t("an angled end wears the metal, sheared along the cut, and its gray twin under a color", function()
        local DUI = load(game)
        for _, side in ipairs({ "left", "right" }) do
            local f = frame(300, 50)
            local s = DUI.Style.Shell(f, {})
            DUI.Style.Slant(f, side, 20)
            local tex = s.bandSlant[side]
            T.truthy(has(tex, "side"), side)
            local c = tex.__texCoord
            T.eq(#c, 8)
            T.truthy(math.abs(tex.__vertexOffsets[side == "left" and 2 or 4][1]) > 15, side .. ": leans with the cut")
            DUI.Style.SetShellColors(s, { 1, 0, 0 }, { 1, 0, 0 })
            T.truthy(has(tex, "side-gray"), side .. ": colored")
            DUI.Style.SetShellColors(s, nil, nil)
            T.truthy(has(tex, "side.png"), side .. ": bronze again")
        end
    end)

    t("an angled end's metal is cut from corner to corner, so it meets the top and bottom with no gap", function()
        local DUI = load(game)
        local seen = 0
        for _, px in ipairs({ 2, 4, 8, 14 }) do
            for _, c in ipairs({ { "left" }, { "right" }, { "left", "left" }, { "right", "right" }, { "both" } }) do
                DUI:Set("general", "borderPx", px)
                local f = frame(300, 50)
                local s = DUI.Style.Shell(f, {})
                DUI.Style.Slant(f, c[1], 20, nil, c[2])
                local off = s.giltLevel == "rim" and DUI.Pixel.Px(s, 1) or 0
                local list = s.giltLevel == "rim" and s.bandSlant or s.slantFill
                local T_ = s.geo.T
                for side, tex in pairs(list) do
                    if (c[1] == side or c[1] == "both") and (s.giltLevel == "rim" or s.giltLevel == "line") then
                        seen = seen + 1
                        local v, wide = tex.__vertexOffsets, 20 + 3 * T_
                        local out, inn = side == "left" and { 1, 2 } or { 3, 4 }, side == "left" and { 3, 4 } or { 1, 2 }
                        local sign = side == "left" and 1 or -1
                        local slope, lean = math.sqrt(50 * 50 + 20 * 20) / 50, c[2] == side and -20 / 50 or 20 / 50
                        for row = 1, 2 do
                            local ox = sign * v[out[row]][1]
                            local ix, iy = sign * v[inn[row]][1] + wide, math.abs(v[inn[row]][2])
                            local what = side .. " " .. px .. " " .. row
                            T.truthy(iy >= T_ - 2 * off - 1e-6, what .. ": reaches the border's inner edge")
                            -- On the inner corner: as deep into the side as into the top or bottom.
                            local k = slope + (row == 1 and lean or -lean)
                            T.truthy(math.abs((ix - ox) - iy * k) < 1e-6, what .. ": on the diagonal")
                        end
                    end
                end
            end
        end
        T.truthy(seen >= 18, seen)
    end)

    t("with the theme off an angled end keeps its square piece", function()
        local DUI = load(game, nil, true)
        local f = frame(300, 50)
        local s = DUI.Style.Shell(f, {})
        DUI.Style.Slant(f, "right", 20)
        for _, v in pairs(s.bandSlant.right.__vertexOffsets or {}) do T.truthy(v[1] == 0 and v[2] == 0) end
    end)

    t("a portrait: painted ring and four rubies; aggro turns only the ring, and back", function()
        local DUI, UF = load(game, { "module" })
        local f = UF.frames and UF.frames.player or _G.DaylightUIPlayerFrame
        for _, x in pairs(stub.frames) do
            if not (f and f.socketOn) and type(x) == "table" and rawget(x, "socketOn") and rawget(x, "portrait") then f = x end
        end
        T.truthy(f and f.socketOn, "a frame with its portrait set in")
        local join = UF.Socket.Join(f)
        T.truthy(has(join.band, "ring-round"))
        T.eq(#f.portrait.rubies, 4)
        for _, r in ipairs(f.portrait.rubies) do T.truthy(r:IsShown()) end
        UF.Socket.Threat(f, { 1, 0, 0 })
        T.truthy(file(join.band):find("gray", 1, true), "red over gray")
        T.eq((join.band:GetVertexColor()), 1)
        UF.Socket.Threat(f, nil, stub.Secret(true))
        T.truthy(file(join.band):find("gray", 1, true), "a hidden answer too")
        UF.Socket.Threat(f, nil)
        T.falsy(file(join.band):find("gray", 1, true), "bronze again")
    end)

    t("no shadow on, under or around a portrait; the usual look keeps its own", function()
        for _, off in ipairs({ false, true }) do
            local _, UF = load(game, { "module" }, off)
            local f
            for _, x in pairs(stub.frames) do
                if type(x) == "table" and rawget(x, "socketOn") and rawget(x, "portrait") then f = x end
            end
            T.eq(UF.Socket.Join(f).shadow:IsShown(), off, "around it")
            T.eq(f.portrait.vignette:IsShown(), off, "on the picture")
            T.eq(select(4, f.socket.cast:GetVertexColor()) > 0, off, "on the bar")
        end
    end)

    t("a shaped icon's border, its highlight, and back", function()
        local DUI = load(game)
        local G = DUI.Gilt
        for _, name in ipairs({ "circle", "diamond", "hexagon", "octagon", "shield" }) do
            local f = frame(40, 40)
            local outer, band = f:CreateTexture(), f:CreateTexture()
            G.PaintShape(outer, band, name)
            T.truthy(has(band, "shape-" .. name .. ".png"), name)
            T.falsy(has(outer, "shape"), name .. ": its lip stays dark")
            G.PaintShape(outer, band, name, { 0, 1, 0 })
            T.truthy(has(band, "shape-" .. name .. "-gray"), name .. " lit")
            band:Hide()
            G.PaintShape(outer, band, name)
            T.truthy(has(outer, "shape-" .. name .. ".png"), name .. " with no band")
        end
    end)

    -- How far a texture reaches past the map on each side.
    local function past(tex)
        local p, _, _, x, y = tex:GetPoint(1)
        if p ~= "TOPLEFT" then return 0 end
        local q, _, _, x2, y2 = tex:GetPoint(2)
        T.eq(q, "BOTTOMRIGHT")
        T.truthy(x == -y and x == -x2 and x == y2, "the same on every side")
        return -x
    end

    t("a round map: the painted ring's metal lies on the map's edge, at every map size", function()
        local DUI = load(game, { "module", "infopanel" }, nil, require("panelworld").world)
        local Map = stub.infopanel.Minimap
        DUI:Set("InfoPanel", "map.shape", "round")
        for _, size in ipairs({ 140, 200, 300 }) do
            DUI:Set("InfoPanel", "map.size", size)
            stub.RunTimers()
            local tex, half = Map.ring.tex, Minimap:GetWidth() / 2
            T.truthy(has(tex, "map-ring"), "the painted ring")
            -- In gilt-map-ring.png the metal ends 245 of 256 pixels out; the rest is for the rubies.
            local metal = (half + past(tex)) * 245 / 256
            T.truthy(math.abs(metal - half) < 0.5, "size " .. size .. ": metal ends at " .. metal .. ", the map at " .. half)
            local _, _, _, _, ny = Map.ring.north:GetPoint(1)
            T.truthy(ny > half * 222 / 245 and ny < half, "size " .. size .. ": the N on the metal, at " .. ny)
        end
    end)

    t("a round map with the theme off keeps its thin ring on the map's edge", function()
        local DUI = load(game, { "module", "infopanel" }, true, require("panelworld").world)
        DUI:Set("InfoPanel", "map.shape", "round")
        stub.RunTimers()
        local Map = stub.infopanel.Minimap
        T.eq(past(Map.ring.tex), 0)
        local _, _, _, _, ny = Map.ring.north:GetPoint(1)
        T.near(ny, Minimap:GetWidth() / 2 - Map.NORTH_INSET, 0.01)
    end)

    t("every picture it can ask for is there", function()
        local DUI = load(game)
        local names = { "knob", "ruby", "map-ring", "tag", "badge", "edge", "side", "corner" }
        local gray = { "badge-gray", "edge-gray", "side-gray", "corner-gray" }
        for _, shape in ipairs({ "round", "square", "angled-l", "angled-r", "wide", "tall" }) do
            for i = 1, #DUI.Gilt.RINGS do
                names[#names + 1] = "ring-" .. shape .. "-" .. i
                gray[#gray + 1] = "ring-" .. shape .. "-" .. i .. "-gray"
            end
        end
        for _, shape in ipairs({ "", "square-", "angled-l-", "angled-r-" }) do
            for _, w in ipairs({ "thin", "normal", "thick" }) do gray[#gray + 1] = "band-" .. shape .. w .. "-gray" end
        end
        for _, shape in ipairs({ "circle", "diamond", "hexagon", "octagon", "shield" }) do
            names[#names + 1] = "shape-" .. shape
            gray[#gray + 1] = "shape-" .. shape .. "-gray"
        end
        for i = 1, 16 do names[#names + 1] = "tip-" .. i end
        for _, list in ipairs({ names, gray }) do
            for _, n in ipairs(list) do
                local fh = io.open("Media/gilt-" .. n .. ".png", "rb")
                T.truthy(fh, n)
                if fh then fh:close() end
            end
        end
    end)

    t("buttons: one smooth dark color with a quiet edge, and the words stay easy to read", function()
        local DUI = load(game)
        local b = DUI.Widgets.Button(UIParent, "Apply", 24)
        T.truthy(file(b.fill):find("white8x8", 1, true), "no texture on it")
        local function lum(c)
            local function f(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
            return 0.2126 * f(c[1]) + 0.7152 * f(c[2]) + 0.0722 * f(c[3])
        end
        local function contrast(a, c) local x, y = lum(a), lum(c) if x < y then x, y = y, x end return (x + 0.05) / (y + 0.05) end
        local INK, brown = DUI.Style.INK, DUI.Style.BACKGROUND
        local red = DUI.Widgets.BUTTON.fillTop
        T.truthy(contrast(INK.TEXT, red) >= 4.5, "on a button")
        for _, k in ipairs({ "TITLE", "VALUE", "TEXT", "LABEL" }) do T.truthy(contrast(INK[k], brown) >= 4.5, k .. " on brown") end
        -- pressed and off still paint
        b.down = true; b.Paint()
        b.down, b.off = false, true; b.Paint()
    end)

    t("with it off none of this is drawn", function()
        local DUI = load(game, { "module", "actionbars", "nameplates", "infopanel", "tooltip" }, true)
        DUI.Widgets.Button(UIParent, "x", 24)
        for _, f in pairs(stub.frames) do
            for _, r in ipairs(type(f) == "table" and f.GetRegions and { f:GetRegions() } or {}) do
                if r.GetTexture then T.falsy(file(r):find("gilt-", 1, true), file(r)) end
            end
        end
    end)

    t("a switch: bronze rim and pill, dark when off; a window's title is gold", function()
        local DUI = load(game)
        local s = DUI.Widgets.Switch(UIParent)
        s.SetOn(true)
        T.truthy(s.rim:IsShown() and has(s.knob, "knob"))
        T.eq((s.track:GetVertexColor()), DUI.Gilt.PILL_ON[1])
        s.SetOn(false)
        T.truthy((s.track:GetVertexColor()) < 0.1, "off")
        s.off = true; s.SetOn(false)
        T.truthy(s.rim:GetAlpha() < 1, "blocked: dimmed")
        local f = DUI.Win.New("GiltTestWindow", { width = 300, height = 200 })
        DUI.Win.Header(f, {})
        DUI.Win.SetTitle(f, "Bags")
        T.eq((select(3, f.title:GetTextColor())), DUI.Style.INK.TITLE[3])
        local plain = load(game, nil, true).Widgets.Switch(UIParent)
        plain.SetOn(true)
        T.falsy(plain.rim)
    end)

    t("the options window's own colors are gold: the name, the section tags, the sweep", function()
        local DUI = load(game)
        T.truthy(DUI.GradientText("UI"):find("|cfff2c87c", 1, true), "the name")
        for id, s in pairs(DUI.OptionsTheme.SECTIONS) do
            T.truthy(s.color[1] > s.color[3] + 0.2, id)
        end
        T.truthy(DUI.Style.BRAND_SHAPE[1][1] > DUI.Style.BRAND_SHAPE[1][3], "the sweep starts gold")
        local off = load(game, nil, true)
        T.falsy(off.GradientText("UI"):find("|cfff2c87c", 1, true), "off: its own colors")
        T.eq(off.Style.BRAND_SHAPE, off.Style.GRADIENT_SHAPE)
    end)

    t("nothing anywhere still in the usual look's own dark colors", function()
        local OLD = { band = { 0.10, 0.09, 0.065 }, background = { 0.078, 0.078, 0.090 }, buttonBand = { 0.10, 0.09, 0.063 },
                      buttonFill = { 0.11, 0.1, 0.086 }, card = { 0.106, 0.106, 0.122 }, cardEdge = { 0.165, 0.165, 0.188 },
                      control = { 0.133, 0.133, 0.153 }, neutral = { 0.42, 0.42, 0.44 }, bandLit = { 0.20, 0.18, 0.14 } }
        local DUI = load(game, { "module", "actionbars", "buffs", "skins", "bags", "nameplates", "tooltip", "procs", "qol", "chat",
                                 "infopanel", "quests", "auctionhouse" })
        DUI.SetTestMode(true)
        stub.RunTimers()
        for _, p in ipairs({ "appearance", "home" }) do DUI.SafeCall(DUI.OptionsPanel.Show, p) end
        DUI.Npc.Window.Sample()
        stub.RunTimers()
        local left, seen = {}, 0
        for _, f in pairs(stub.frames) do
            for _, r in ipairs(type(f) == "table" and f.GetRegions and { f:GetRegions() } or {}) do
                -- A color button shows the color it holds, whatever that is.
                local swatch = r == rawget(f, "fill") and f:GetObjectType() == "Button"
                if r.GetVertexColor and not swatch then
                    seen = seen + 1
                    local a, b, c = r:GetVertexColor()
                    if type(a) == "number" and type(b) == "number" and type(c) == "number" then
                        for name, o in pairs(OLD) do
                            if math.abs(a - o[1]) < 0.002 and math.abs(b - o[2]) < 0.002 and math.abs(c - o[3]) < 0.002 then
                                local at = name .. " on " .. tostring(f:GetName() or file(r))
                                left[at] = (left[at] or 0) + 1
                            end
                        end
                    end
                end
            end
        end
        T.truthy(seen > 1000, "looked at the whole UI")
        local list = {}
        for k, n in pairs(left) do list[#list + 1] = k .. " x" .. n end
        table.sort(list)
        T.eq(table.concat(list, "; "), "")
    end)
end

T.test("classic theme parts: a nameplate's border is lit from above, in metal and under a color, with no more pieces", function()
    local function pieces(off)
        local DUI = load("forever", { "nameplates" }, off)
        local Body = stub.nameplates.Body
        local f = frame(140, 16)
        local b = Body.New(f, {})
        Body.Layout(b)
        Body.Paint(b)
        return DUI, b, #{ f:GetRegions() }, Body
    end
    local _, _, plain = pieces(true)
    local DUI, b, n, Body = pieces()
    T.eq(n, plain)
    local top = { b.layers.band.TOPLEFT:GetVertexColor() }
    local low = { b.layers.band.BOTTOMLEFT:GetVertexColor() }
    if not b.geo.heavy then
        top, low = { b.layers.outline.TOPLEFT:GetVertexColor() }, { b.layers.outline.BOTTOMLEFT:GetVertexColor() }
    end
    T.truthy(top[1] > low[1] and top[1] > 0.5, "bronze, lighter on top")
    b.borderColor, b.bandColor = { 1, 0, 0 }, { 1, 0, 0 }
    Body.Paint(b)
    local L = b.geo.heavy and b.layers.band or b.layers.outline
    T.eq((L.TOPLEFT:GetVertexColor()), 1)
    T.eq((select(2, L.TOPLEFT:GetVertexColor())), 0)
end)
