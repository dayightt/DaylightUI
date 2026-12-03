local stub = require("stub")
local HW = require("hekiliworld")

-- The Hekili skin (DaylightUI_Skins/Packs/Addons/Hekili.lua): Hekili's icons in
-- the action bar look, dressed again after every build Hekili makes.

local function login(styles, opts)
    opts = opts or {}
    stub.Load({ skins = true, actionbars = opts.actionbars ~= false, before = function()
        _G.DaylightUIDB = { modules = { NPC = { enabled = false }, Professions = { enabled = false },
            Social = { enabled = false }, Skins = opts.skins } }
        HW.Install(styles)
    end })
    stub.RunTimers()
    return stub.skins.HekiliSkin
end

local function inset(region, b)
    local p, rel, _, x, y = region:GetPoint(1)
    return p == "TOPLEFT" and rel == b and x > 0 and y < 0, x
end

local function lookPx(b)
    local A = DaylightUI.ActionButtonLook
    return DaylightUI.Pixel.Px(b, A.BorderPx(A.Look()))
end

T.test("hekili: classic icons wear the action bar look after each build", function()
    local HS = login({ main = "classic" })
    local b = _G.Hekili_main_B1
    T.truthy(HS.buttons[b], "dressed at load")
    T.truthy(HS.buttons[b].back, "a Daylight shell")
    -- A rebuild (an option change) makes Hekili show its border again.
    _G.Hekili:CreateDisplay("main")
    T.eq(b.Backdrop:GetAlpha(), 0, "its border hidden again after the rebuild")
    T.truthy(HS.buttons[_G.Hekili_main_B4], "every icon")
end)

T.test("hekili: the icon sits inside the look's border, Hekili's own border gone", function()
    login({ main = "classic" })
    local b = _G.Hekili_main_B1
    local ok, x = inset(b.Texture, b)
    T.truthy(ok, "the icon inset inside the button")
    T.eq(x, lookPx(b), "by the look's border size")
    T.truthy(inset(b.Cooldown, b), "the cooldown sweep over the icon only")
    T.eq(b.Backdrop:GetAlpha(), 0, "Hekili's border hidden")
    local _, size = b.Keybinding:GetFont()
    T.eq(size, DaylightUI.ActionButtonLook.Look().keybindSize, "the keybind in the action bars' size")
    local _, capSize = b.Caption:GetFont()
    T.eq(capSize, 12, "a caption keeps Hekili's size")
end)

T.test("hekili: a rebuild in combat dresses again", function()
    local HS = login({ main = "classic" })
    stub.EnterCombat()
    local before = HS.buttons[_G.Hekili_main_B1].back
    _G.Hekili:CreateDisplay("main")
    T.eq(_G.Hekili_main_B1.Backdrop:GetAlpha(), 0, "hidden again in the fight")
    T.eq(HS.buttons[_G.Hekili_main_B1].back, before, "the same shell, not a second one")
    T.falsy(stub.ChatContains("couldn't skin"), "no error")
    stub.LeaveCombat()
end)

T.test("hekili: an action bar look change repaints every display", function()
    local HS = login({ main = "classic", aoe = "classic" })
    DaylightUI:Set("ActionBars", "look.border", 5)
    stub.RunTimers()
    local b = _G.Hekili_aoe_B2
    local _, x = inset(b.Texture, b)
    T.eq(x, DaylightUI.Pixel.Px(b, 5), "the second display follows the new border at once")
    T.truthy(HS.buttons[b], "dressed")
end)

T.test("hekili: with the action bars off it uses their default look", function()
    local HS = login({ main = "classic" }, { actionbars = false })
    local b = _G.Hekili_main_B1
    T.truthy(HS.buttons[b], "dressed")
    local _, x = inset(b.Texture, b)
    T.eq(x, DaylightUI.Pixel.Px(b, 3), "the action bars' default border")
end)

T.test("hekili: its switch off leaves Hekili as it is", function()
    local HS = login({ main = "classic" }, { skins = { addonSkins = { hekili = false } } })
    local b = _G.Hekili_main_B1
    T.falsy(HS.buttons[b], "not dressed")
    T.eq(b.Backdrop:GetAlpha(), 1, "its border kept")
end)

T.test("hekili: timeline cells and lane panel in the look", function()
    local HS = login({ tl = "timeline" })
    local d = _G.HekiliDisplaytl
    local T0 = d.styleFrames.timeline
    local now, nxt, lane3 = T0.cells[1], T0.cells[2], T0.cells[3]
    T.truthy(HS.buttons[now] and HS.buttons[now].shape == "circle", "the now cell in the circle shape")
    T.eq(now.Border:GetAlpha(), 0, "its plain border hidden")
    T.truthy(now.Ring:GetAlpha() == 1, "the focus ring stays Hekili's")
    T.truthy(HS.buttons[nxt] and HS.buttons[nxt].back, "the next box framed")
    T.truthy(HS.buttons[lane3] and HS.buttons[lane3].opts.lean, "lane cells get the thin outline")
    local ds = HS.displays[d]
    T.truthy(ds.lane and ds.lane:IsShown(), "the lane panel")
    T.eq(ds.lane:GetWidth(), 240 + 20 + 4 + 18, "the lane's 10 s, an icon and the ends")
    T.eq(ds.lane:GetHeight(), 56, "the lane's height")
    local c, ink = T0.base.__color, DaylightUI.Style.INK.LABEL
    T.eq(c[1], ink[1], "the ruler in the label color")
    T.eq(T0.ticks[5].__color[2], ink[2], "its ticks too")
end)

T.test("hekili: switching style leaves no lane panel on classic", function()
    local HS = login({ main = "timeline" })
    local d = _G.HekiliDisplaymain
    T.truthy(HS.displays[d].lane:IsShown(), "timeline: panel shown")
    _G.Hekili.DB.profile.displays.main.style = "classic"
    _G.Hekili:CreateDisplay("main")
    T.falsy(HS.displays[d].lane:IsShown(), "classic: no panel")
    T.truthy(HS.buttons[_G.Hekili_main_B1], "the classic icons dressed")
end)

T.test("hekili: the lane panel follows Hekili clearing the timeline", function()
    local HS = login({ tl = "timeline" })
    local d = _G.HekiliDisplaytl
    local ds = HS.displays[d]
    HW.Clear("tl")
    stub.RunOnUpdate(ds.watch, 0.1)
    T.falsy(ds.lane:IsShown(), "nothing to show: no empty panel")
    HW.Publish("tl", 132355)
    stub.RunOnUpdate(ds.watch, 0.1)
    T.truthy(ds.lane:IsShown(), "back with the picks")
end)

T.test("hekili: a new top pick sweeps once; the same pick doesn't", function()
    local HS = login({ main = "classic" })
    local d = _G.HekiliDisplaymain
    local ds, st = HS.displays[d], HS.buttons[_G.Hekili_main_B1]
    stub.RunOnUpdate(ds.watch, 0.1)
    T.falsy(st.light:IsShown(), "nothing new yet")
    HW.Publish("main", 132355)
    stub.RunOnUpdate(ds.watch, 0.1)
    T.truthy(st.light:IsShown(), "a new pick: the light crosses it")
    stub.RunTimers()
    for _ = 1, 30 do stub.RunOnUpdate(ds.watch, 0.1) end
    st.light:Hide()
    HW.Publish("main", 132355)
    stub.RunOnUpdate(ds.watch, 0.1)
    T.falsy(st.light:IsShown(), "the same pick again: no sweep")
end)

T.test("hekili: a secret icon texture doesn't sweep or error", function()
    local HS = login({ main = "classic" })
    local d = _G.HekiliDisplaymain
    local ds, st = HS.displays[d], HS.buttons[_G.Hekili_main_B1]
    stub.RunOnUpdate(ds.watch, 0.1)
    HW.Publish("main", stub.Secret(132355))
    stub.RunOnUpdate(ds.watch, 0.1)
    T.falsy(st.light:IsShown(), "no sweep on a secret")
    T.falsy(stub.ChatContains("couldn't skin"), "no error")
end)

T.test("hekili: motion off, no sweep", function()
    local HS = login({ main = "classic" })
    DaylightUI:Set("general", "motion", false)
    stub.RunTimers()
    local ds, st = HS.displays[_G.HekiliDisplaymain], HS.buttons[_G.Hekili_main_B1]
    stub.RunOnUpdate(ds.watch, 0.1)
    HW.Publish("main", 132355)
    stub.RunOnUpdate(ds.watch, 0.1)
    T.falsy(st.light:IsShown(), "motion off")
end)

T.test("hekili: the notification text wears the Daylight font", function()
    login({ main = "classic" })
    local file = _G.HekiliNotificationText:GetFont()
    T.eq(file, DaylightUI.Style.FONT, "Daylight font")
    _G.Hekili:BuildUI()
    T.eq(_G.HekiliNotificationText:GetFont(), DaylightUI.Style.FONT, "again after Hekili's BuildUI")
end)
