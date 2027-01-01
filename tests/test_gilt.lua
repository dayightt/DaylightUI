-- The Classic theme: one switch that draws every frame in painted bronze on plain dark brown.
local stub = require("stub")

local BOTH = { "forever", "retail" }

local function load(game, settings)
    local DUI = stub.Load({ game = game == "retail" and "retail" or nil, login = false })
    -- saved before login, the way a /reload finds it
    for k, v in pairs(settings or {}) do DUI:Set("general", k, v) end
    stub.FireEvent("PLAYER_LOGIN")
    return DUI
end

local function shell(DUI, w, h, opts)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(w or 300, h or 200)
    return DUI.Style.Shell(f, opts or { window = true }), f
end

local function file(tex) return string.lower(tostring(tex:GetTexture() or "")) end
local function bronze(tex) return file(tex):find("gilt-", 1, true) ~= nil and not file(tex):find("gray", 1, true) end
local function white(tex)
    local r, g, b = tex:GetVertexColor()
    return r == 1 and g == 1 and b == 1
end

for _, game in ipairs(BOTH) do
    local function t(name, fn) T.test("classic theme (" .. game .. "): " .. name, fn) end

    t("off for a new profile, and nothing is drawn differently", function()
        local DUI = load(game)
        T.eq(DUI:Get("general", "classicTheme"), false)
        T.falsy(DUI.Gilt.On())
        local s = shell(DUI)
        for _, tex in pairs(s.band) do T.falsy(file(tex):find("gilt", 1, true)) end
        T.truthy(s.lit:IsShown(), "the lit line is there")
        T.near(DUI.Style.BACKGROUND[1], 0.078, 0.001)
    end)

    t("its switch is on the Appearance page and asks for a reload", function()
        local DUI = load(game)
        local page, item = DUI.Options.GetPage("appearance"), nil
        for _, g in ipairs(page.groups) do
            for _, i in ipairs(g.items) do if i.key == "classicTheme" then item = i end end
        end
        T.truthy(item, "the row")
        T.eq(item.label, "Classic theme")
        T.eq(item.reload, true)
        local asked
        DUI.EditMode.AskReload = function(text) asked = text end
        DUI.Options.Set(page, item, true)
        T.truthy(asked and asked:find("Classic theme", 1, true), "asks for a reload")
        -- until then everything stays as it was drawn at login
        T.falsy(DUI.Gilt.On())
        DUI.RepaintStyle()
        T.falsy(bronze(shell(DUI).band.TOP))
    end)

    t("on after the reload: bronze border, brown back, no lit line", function()
        local DUI = load(game, { classicTheme = true })
        T.truthy(DUI.Gilt.On())
        local s = shell(DUI)
        for key, tex in pairs(s.band) do
            T.truthy(bronze(tex), key .. " is bronze")
            T.truthy(white(tex), key .. " shows the art's own color")
        end
        T.falsy(s.lit:IsShown())
        T.near(DUI.Style.BACKGROUND[1], 0x1F / 255, 0.001)
        T.near(DUI.Style.BACKGROUND[3], 0x12 / 255, 0.001)
    end)

    t("a window's rim has nothing lying over it", function()
        local DUI = load(game, { classicTheme = true })
        local f = DUI.Win.New("DaylightUIGiltTest", { w = 300, h = 300 })
        DUI.RepaintStyle()
        T.eq(select(4, f.topLine:GetVertexColor()), 0, "the accent line")
        DUI = load(game)
        f = DUI.Win.New("DaylightUIGiltTest2", { w = 300, h = 300 })
        T.near(select(4, f.topLine:GetVertexColor()), 0.7, 0.001, "still there without the theme")
    end)

    t("off again: the saved settings and every piece are what they were", function()
        local DUI = load(game)
        local plain = shell(DUI)
        local was = {}
        for key, tex in pairs(plain.band) do was[key] = { file(tex), tex:GetSize() } end
        DUI:Set("general", "classicTheme", true)
        DUI:Set("general", "classicTheme", false)
        T.eq(rawget(DUI.DB.General(), "classicTheme") or false, false)
        DUI.RepaintStyle()
        for key, tex in pairs(plain.band) do T.eq(file(tex), was[key][1], key) end
    end)

    t("a switch flipped in a fight waits: nothing is repainted bronze until the reload", function()
        local DUI = load(game)
        local s = shell(DUI)
        stub.EnterCombat()
        DUI:Set("general", "classicTheme", true)
        stub.LeaveCombat()
        stub.RunTimers()
        DUI.RepaintStyle()
        T.falsy(bronze(s.band.TOP))
        T.near(DUI.Style.BACKGROUND[1], 0.078, 0.001)
    end)

    t("a theme's own colors lie over the brown", function()
        local DUI = load(game, { classicTheme = true })
        DUI:Set("general", "palette", { background = { 0.3, 0.1, 0.2 } })
        DUI.Palette.Apply()
        T.near(DUI.Style.BACKGROUND[1], 0.3, 0.001)
        DUI:Set("general", "palette", {})
        DUI.Palette.Apply()
        T.near(DUI.Style.BACKGROUND[1], 0x1F / 255, 0.001)
    end)
end
