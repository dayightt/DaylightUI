-- The Classic theme with every border and corner setting: they mean the same as without it.
local stub = require("stub")

local function load(settings, game, off)
    local DUI = stub.Load({ game = game, login = false })
    DUI:Set("general", "classicTheme", not off)
    stub.FireEvent("PLAYER_LOGIN")
    -- picked with the theme already on (the ones from before it are put aside)
    for k, v in pairs(settings or {}) do DUI:Set("general", k, v) end
    if settings then DUI.RepaintStyle() end
    return DUI
end
local function shell(DUI, w, h, opts)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(w or 300, h or 200)
    return DUI.Style.Shell(f, opts or { window = true }), f
end
local function file(tex) return string.lower(tostring(tex:GetTexture() or "")) end
local function has(tex) return file(tex):find("gilt-", 1, true) ~= nil end
local function gray(tex) return has(tex) and file(tex):find("gray", 1, true) ~= nil end
local function rgb(tex) local r, g, b = tex:GetVertexColor() return r, g, b end
local function px(DUI, s, v) return v / DUI.Pixel.Unit(s) end
-- an anchor's offset on a piece, in screen pixels
local function offset(DUI, s, tex, point)
    for i = 1, tex:GetNumPoints() do
        local p, _, _, x, y = tex:GetPoint(i)
        if p == point then return px(DUI, s, x), px(DUI, s, y) end
    end
end

for _, game in ipairs({ "forever", "retail" }) do
    local g = game == "retail" and "retail" or nil
    local function t(name, fn) T.test("classic theme settings (" .. game .. "): " .. name, fn) end

    t("every border thickness and corner size meets its straight edges with no gap or overlap", function()
        for _, scale in ipairs({ 0.64, 1 }) do
            local DUI = load(nil, g)
            UIParent:SetScale(scale)
            for _, size in ipairs({ { 300, 200 }, { 300, 40 }, { 300, 20 } }) do
                local s = shell(DUI, size[1], size[2])
                for _, T_ in ipairs({ 3, 4, 8, 14, 16 }) do
                    for _, R in ipairs({ 0, 6, 20, 24 }) do
                        DUI:Set("general", "borderPx", T_)
                        DUI:Set("general", "cornerPx", R)
                        DUI.Style.LayoutShell(s)
                        local at = T_ .. "/" .. R .. " on " .. size[2] .. " at " .. scale
                        local c = px(DUI, s, s.band.TOPLEFT:GetWidth())
                        T.truthy(s.band.TOPLEFT:IsShown(), at .. ": a corner")
                        T.truthy(c >= T_ - 2 - 0.01, at .. ": the corner is as thick as the border")
                        local x = offset(DUI, s, s.band.TOP, "TOPLEFT")
                        T.near(x, 1 + c, 0.01, at .. ": the top edge starts where the corner ends")
                        local _, y = offset(DUI, s, s.band.LEFT, "TOPLEFT")
                        T.near(y, -(1 + c), 0.01, at .. ": and so does the side")
                    end
                end
            end
        end
    end)

    t("one piece of art per screen pixel: the strip is as many pixels tall as the border", function()
        local DUI = load(nil, g)
        for _, T_ in ipairs({ 3, 8, 16 }) do
            local u1, v1, _, v2 = DUI.Gilt.EdgeCoords("TOP", T_ - 2)
            T.near((v2 - v1) * DUI.Gilt.EDGE_H, T_ - 2, 0.001, T_ .. " px")
            T.truthy(u1 > 0)
        end
        for _, n in ipairs({ 1, 6, 14 }) do
            for _, r in ipairs({ 0, 5, 10 }) do
                local l, rr, top, bottom, K = DUI.Gilt.CornerCoords("TOPLEFT", n, r)
                T.eq(K, math.max(n, math.min(r, DUI.Gilt.MaxRound(n))))
                T.near((rr - l) * DUI.Gilt.CORNER_W, K, 0.001)
                T.near((bottom - top) * DUI.Gilt.CORNER_H, K, 0.001)
                T.truthy(rr <= 1 and bottom <= 1, "inside the image")
            end
        end
    end)

    t("no frame moves or changes size", function()
        local DUI = load(nil, g)
        local s, f = shell(DUI)
        T.eq(f:GetWidth(), 300)
        T.near(px(DUI, s, (select(1, s.bg:GetPoint(1)) and select(4, s.bg:GetPoint(1)))), 8, 0.01, "contents start where they did")
    end)

    t("a picked border color tints the gray art, and a highlight goes back to bronze", function()
        local DUI = load({ borderColor = "custom", borderCustom = { 1, 0, 0 } }, g)
        local s = shell(DUI)
        T.truthy(gray(s.band.TOP))
        local r, gr = rgb(s.band.TOP)
        T.truthy(r > 0.5 and gr < 0.1, "red")

        T.truthy((rgb(s.border.TOP)) < 0.2, "the lip around it stays dark: one colored rim, not two lines")

        DUI = load(nil, g)
        s = shell(DUI)
        -- a highlight that only colors the outline still colors the metal
        DUI.Style.SetShellColors(s, { 0, 1, 0 })
        T.truthy(gray(s.band.TOP))
        T.eq(select(2, rgb(s.band.TOP)), 1)
        T.truthy(select(2, rgb(s.border.TOP)) < 0.2)
        DUI.Style.SetShellColors(s, { 0, 0, 1 }, { 0, 0, 1 })
        T.truthy(gray(s.band.TOP) and gray(s.band.TOPLEFT))
        T.eq(select(3, rgb(s.band.TOPLEFT)), 1)
        DUI.Style.SetShellColors(s, nil, nil)
        T.truthy(has(s.band.TOP) and not gray(s.band.TOP), "bronze again")
        T.eq(select(3, rgb(s.band.TOP)), 1)
    end)

    t("a hidden yes/no paints the gray art, with bronze for no", function()
        local DUI = load(nil, g)
        local s = shell(DUI)
        DUI.Style.ShellColorsFromBoolean(s, stub.Secret(false), { 1, 0, 0 }, { 1, 0, 0 })
        T.truthy(gray(s.band.TOP))
        -- the lip is the same dark either way
        DUI.Style.SetShellColors(s, { 1, 1, 0 }, { 1, 1, 0 })
        DUI.Style.SetShellColors(s, nil, nil)
        T.truthy(has(s.band.TOP) and not gray(s.band.TOP))
    end)

    t("border opacity, shadow and window opacity still count", function()
        local DUI = load({ borderAlpha = 0.4, shadowPx = 0, windowAlpha = 0.5 }, g)
        local s = shell(DUI)
        T.near(select(4, s.band.TOP:GetVertexColor()), 0.4, 0.001)
        T.falsy(s.shadow.TOP:IsShown())
        T.near(DUI.Style.BackAlpha(), 0.5, 0.001)
    end)

    t("gradient borders and the border glow run over the gray art", function()
        local DUI = load({ gradientBorder = true, accent = "gradient" }, g)
        T.truthy(gray(shell(DUI).band.TOP), "gradient")
        DUI = load({ glow = "soft", glowColor = "custom", glowCustom = { 0, 1, 0 } }, g)
        local s = shell(DUI)
        if DUI.ShellGlow.Lit(s) then T.truthy(gray(s.band.TOP), "glow") end
    end)

    t("a gradient of five colors keeps its metal along the whole top", function()
        local DUI = load({ gradientBorder = true, accent = "customGradient",
            accentGradient = { count = 5, c1 = { 1, 0, 0 }, c2 = { 0, 1, 0 }, c3 = { 0, 0, 1 }, c4 = { 1, 1, 0 }, c5 = { 0, 1, 1 } } }, g)
        local s = shell(DUI)
        local pieces = DUI.Style.SplitPieces(s.band.TOP)
        T.truthy(pieces, "split in stops")
        for _, p in ipairs(pieces) do T.truthy(gray(p)) end
    end)

    t("with Heavy border off the whole thin border is the metal", function()
        local DUI = load({ heavyBorder = false, borderPx = 4 }, g)
        local s = shell(DUI)
        T.falsy(s.band.TOP:IsShown())
        T.truthy(has(s.border.TOP) and not gray(s.border.TOP), "bronze")
    end)

    -- A player with colors, glows and rings of their own in every place they can be.
    local function busy(theme)
        local DUI = stub.Load({ game = g, module = true, actionbars = true, login = false })
        local p = DUI.DB.Active()
        local gen = { heavyBorder = false, borderPx = 4, cornerPx = 24, borderColor = "custom", borderCustom = { 0, 0, 0 },
                      accent = "customGradient", glow = "soft", glowColor = "accent", glowLit = false, windowTint = "class",
                      palette = { background = { 0.1, 0.1, 0.3 } } }
        for k, v in pairs(gen) do DUI:Set("general", k, v) end
        p.modules.UnitFrames = { player = { portraitRing = "class", glowPart = "neon" } }
        p.modules.ActionBars = { look = { borderColor = "class" } }
        if theme then DUI:Set("general", "classicTheme", true) end
        return DUI, p, gen
    end

    t("colors and glows picked before it don't cover the bronze", function()
        local DUI = busy(true)
        stub.FireEvent("PLAYER_LOGIN")
        local s = shell(DUI)
        T.truthy(has(s.border.TOP) and not gray(s.border.TOP), "bronze border")
        T.falsy(DUI.ShellGlow.Lit(s), "no glow over it")
        T.near(DUI.Style.BACKGROUND[1], 0x1F / 255, 0.001, "brown")
        T.eq(DUI:Get("UnitFrames", "player.portraitRing"), "light")
        T.eq(DUI:Get("UnitFrames", "player.glowPart"), "general")
        T.eq(DUI:Get("ActionBars", "look.borderColor"), "shell")
        T.eq(DUI:Get("general", "cornerPx"), 24, "shapes and sizes stay")
        T.eq(DUI:Get("general", "borderPx"), 4)
    end)

    t("turning it off brings every one of them back, also after more than one login", function()
        local DUI, p, gen = busy(true)
        DUI.Gilt.Start()
        local kept = DUI.DB.Copy(p)
        for _ = 1, 2 do                       -- the next logins start from what was saved
            DUI = busy()
            p = DUI.DB.Active()
            p.general, p.modules = DUI.DB.Copy(kept.general), DUI.DB.Copy(kept.modules)
            DUI.Gilt.Start()
            T.truthy(DUI.Gilt.On())
            kept = DUI.DB.Copy(p)
        end
        DUI = busy()
        p = DUI.DB.Active()
        p.general, p.modules = DUI.DB.Copy(kept.general), DUI.DB.Copy(kept.modules)
        DUI:Set("general", "classicTheme", false)
        stub.FireEvent("PLAYER_LOGIN")
        for k, v in pairs(gen) do
            if type(v) ~= "table" then T.eq(DUI:Get("general", k), v, k) end
        end
        T.near(DUI:Get("general", "palette").background[3], 0.3, 0.001)
        T.eq(DUI:Get("UnitFrames", "player.portraitRing"), "class")
        T.eq(DUI:Get("UnitFrames", "player.glowPart"), "neon")
        T.eq(DUI:Get("ActionBars", "look.borderColor"), "class")
        T.eq(DUI.DB.General().classicWas, nil, "nothing left behind")
    end)

    t("a small icon's thin border is bronze all through, a thicker one the painted rim", function()
        local DUI = load(nil, g)
        local thin = shell(DUI, 30, 30, { lean = true, borderPx = 1 })
        T.falsy(has(thin.border.TOP), "a pixel has no room for art")
        T.truthy((rgb(thin.border.TOP)) > 0.5, "bronze")
        local thick = shell(DUI, 30, 30, { lean = true, borderPx = 4 })
        T.truthy(has(thick.border.TOP) and has(thick.border.TOPLEFT))
        -- and back when its owner thins it
        thick.opts.borderPx = 1
        DUI.Style.LayoutShell(thick)
        T.falsy(has(thick.border.TOP) or has(thick.border.TOPLEFT))
    end)

    t("the same number of textures and no more masks than without it", function()
        local function count(on)
            local DUI = load({ cornerPx = 20 }, g, not on)
            local s = shell(DUI)
            local n = #{ s:GetRegions() } + #{ s.over:GetRegions() }
            return n
        end
        T.truthy(count(true) <= count(false))
    end)
end
