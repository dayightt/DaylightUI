local stub = require("stub")

T.test("players get their class pair, others their reaction's", function()
    local DUI = stub.Load()
    stub.SetUnits({
        player = { isPlayer = true, class = "MAGE" },
        target = { isPlayer = false, reaction = 2 },
        focus = { isPlayer = false, reaction = 4 },
        pet = { isPlayer = false, reaction = 5 },
        mouseover = { isPlayer = false, reaction = 2, tapped = true },
    })
    local G = DUI.Gradients
    T.eq(G.KeyFor("player"), "MAGE")
    T.eq(G.KeyFor("target"), "HOSTILE")
    T.eq(G.KeyFor("focus"), "NEUTRAL")
    T.eq(G.KeyFor("pet"), "FRIENDLY")
    T.eq(G.KeyFor("mouseover"), "TAPPED")
end)

T.test("secret, unknown or missing answers fall back", function()
    local DUI = stub.Load()
    stub.SetUnits({
        player = { isPlayer = true, class = stub.Secret("MAGE") },
        target = { isPlayer = false, reaction = stub.Secret(2) },
        focus = { isPlayer = true, class = "NOPE" },
        pet = { isPlayer = stub.Secret(true) },
    })
    local G = DUI.Gradients
    T.eq(G.KeyFor("player"), "FALLBACK", "secret class")
    T.eq(G.KeyFor("target"), "FALLBACK", "secret reaction")
    T.eq(G.KeyFor("focus"), "FALLBACK", "unknown class")
    T.eq(G.KeyFor("pet"), "FALLBACK", "secret player check")
    T.eq(G.KeyFor(nil), "FALLBACK", "no unit")
end)

T.test("your colors replace one end of a pair", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    local lo, hi = G.RGB("ROGUE")
    DUI:Set("general", "gradients.colors.ROGUE.hi", { 0, 0, 1 })
    local lo2, hi2 = G.RGB("ROGUE")
    T.deq(lo2, lo, "untouched end keeps the default")
    T.deq(hi2, { 0, 0, 1 })
    T.truthy(hi ~= hi2)
    local _, c = G.Colors("ROGUE")
    T.rgb({ c.r, c.g, c.b }, { DUI.Style.Soften(0, 0, 1) }, "the cache follows the change")
end)

T.test("invert swaps the pair; orientation defaults to horizontal", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    local a, b = G.Colors("DRUID")
    DUI:Set("general", "gradients.invert", true)
    local c, d = G.Colors("DRUID")
    T.deq(c, b); T.deq(d, a)
    T.eq(G.Orientation(), "HORIZONTAL")
    DUI:Set("general", "gradients.orientation", "BOGUS")
    T.eq(G.Orientation(), "HORIZONTAL", "an unknown value is ignored")
end)

T.test("Paint puts the gradient on the fill after the bar's color", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    local bar = DUI.Style.Bar(UIParent)
    local backed
    G.Paint(bar, "WARRIOR", function(_, r, g, b) backed = { r, g, b } end)
    T.rgb(backed, { G.Mid("WARRIOR") }, "the empty part in the pair's middle")
    local grad = bar:GetStatusBarTexture().__gradient
    T.truthy(grad, "gradient set")
    local lo, hi = G.Colors("WARRIOR")
    T.eq(grad[1], "HORIZONTAL"); T.eq(grad[2], lo); T.eq(grad[3], hi)
end)

T.test("new kinds register into their own group", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    G.Register("INTERRUPTIBLE", { group = "sample", label = "Interruptible", lo = { 0, 0, 0.5 }, hi = { 0, 0.5, 1 } })
    T.deq(G.Keys("sample"), { "INTERRUPTIBLE" })
    T.truthy(#G.Keys("class") >= 9)
    T.eq(G.Label("INTERRUPTIBLE"), "Interruptible")
end)

T.test("SetPair keeps only the ends you changed", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    local d = G.Default("MAGE")
    G.SetPair("MAGE", d.lo, { 1, 0, 0 })
    local saved = DUI:Get("general", "gradients.colors.MAGE")
    T.falsy(saved.lo, "the untouched end isn't stored")
    T.deq(saved.hi, { 1, 0, 0 })
    T.truthy(G.AnyChanged())
    G.SetPair("MAGE", d.lo, d.hi)
    T.eq(DUI:Get("general", "gradients.colors.MAGE"), nil, "back to default leaves nothing")
    T.falsy(G.AnyChanged())
end)

local function gradientRow(pf, label)
    for _, card in ipairs(pf.cards) do
        for _, row in ipairs(card.rows) do
            if row.item.type == "gradient" and row.item.label == label then return row end
        end
    end
end

T.test("the Gradients page: a row per pair, swatches, resets", function()
    local DUI = stub.Load()
    local G, O = DUI.Gradients, DUI.Options
    local page = O.GetPage("gradients")
    T.truthy(page, "page registered")
    T.eq(#O.ValidatePage(page), 0)
    T.eq(#page.groups, 1 + #G.GROUPS, "settings card, then one per group")
    T.eq(#page.groups[2].items, #G.Keys("class") - 4, "not the four classes this client has not got")

    local picked
    _G.ColorPickerFrame = { IsShown = function() return picked ~= nil end, SetupColorPickerAndShow = function(_, info) picked = info end,
                            GetColorRGB = function() return 0.1, 0.2, 0.3 end }
    DUI.OptionsPanel.Show("gradients")
    local row = gradientRow(DUI.OptionsPanel.PageFrame(), "Rogue")
    T.truthy(row, "a Rogue row")
    T.falsy(row.reset:IsShown(), "no reset arrow at default")
    row.control.hi:GetScript("OnClick")()
    picked.swatchFunc()
    local lo, hi = G.RGB("ROGUE")
    T.deq(hi, { 0.1, 0.2, 0.3 }, "the light end is the picked color")
    T.deq(lo, G.Default("ROGUE").lo, "the dark end is untouched")
    row.Refresh()
    T.truthy(row.reset:IsShown(), "reset arrow once changed")
    T.truthy(row.control.preview.__gradient, "the preview is painted")

    -- Dragged round the wheel, each move only paints the swatch. Saving a General
    -- setting repaints the whole UI, so doing it once a frame during the drag caused
    -- big frame drops. The pick is saved once, on release.
    local W, oldDown, held = DUI.Widgets, _G.IsMouseButtonDown, true
    _G.IsMouseButtonDown = function() return held end
    local saves = 0
    DUI.On("SettingChanged", function(_, path) if path:find("ROGUE", 1, true) then saves = saves + 1 end end)
    row.control.hi:GetScript("OnClick")()
    _G.ColorPickerFrame.GetColorRGB = function() return 0.4, 0.5, 0.6 end
    picked.swatchFunc(); picked.swatchFunc(); picked.swatchFunc()
    T.eq(saves, 0, "nothing saved while the wheel is held")
    T.deq({ row.control.hi.fill:GetVertexColor() }, { 0.4, 0.5, 0.6, 1 }, "the swatch follows the drag")
    stub.RunOnUpdate(W.colorWait, 0.016)
    T.eq(saves, 0, "still held: still not saved")
    held = false
    stub.RunOnUpdate(W.colorWait, 0.016)
    T.eq(saves, 1, "saved once, on release")
    T.deq(select(2, G.RGB("ROGUE")), { 0.4, 0.5, 0.6 }, "the dragged color")
    T.falsy(W.colorWait:GetScript("OnUpdate"), "the wait stops once saved")
    -- Escape mid-drag puts the starting color back; the release then saves nothing.
    held = true
    row.control.hi:GetScript("OnClick")()
    _G.ColorPickerFrame.GetColorRGB = function() return 0.9, 0.9, 0.9 end
    picked.swatchFunc()
    picked.cancelFunc()
    held = false
    stub.RunOnUpdate(W.colorWait, 0.016)
    T.deq(select(2, G.RGB("ROGUE")), { 0.4, 0.5, 0.6 }, "cancel kept the color it opened on")
    _G.IsMouseButtonDown = oldDown
    _G.ColorPickerFrame.GetColorRGB = function() return 0.1, 0.2, 0.3 end

    O.ResetItem(page, row.item)
    T.eq(DUI:Get("general", "gradients.colors.ROGUE"), nil, "reset one")

    G.SetPair("DRUID", { 0, 0, 0 }, { 1, 1, 1 })
    DUI:Set("general", "gradients.invert", true)
    local palette = page.groups[1].items[2]
    T.eq(palette.key, "gradients.palette", "the palette dropdown comes after the switch")
    T.eq(palette.values.classcolor, "Game class colors")
    local resetAll = page.groups[1].items[5]
    T.falsy(resetAll.disabled())
    resetAll.func()
    T.falsy(G.AnyChanged(), "reset all colors")
    T.truthy(DUI:Get("general", "gradients.invert"), "invert stays")
    T.truthy(resetAll.disabled(), "nothing left to reset")

    G.SetPair("DRUID", { 0, 0, 0 }, { 1, 1, 1 })
    O.ResetPage(page)
    T.falsy(G.AnyChanged(), "page reset clears the pairs")
    T.falsy(DUI:Get("general", "gradients.invert"), "and the painting settings")
    DUI:Set("general", "gradients.palette", "soft")
    O.ResetPage(page)
    T.eq(G.Palette(), "daylight", "page reset puts the palette back")
    T.eq(#stub.errors, 0)
end)

-- Saving a pair repaints the whole UI, a big hitch each time. The game's picker
-- calls the save on open and on Okay as well as on each move, so an unchanged
-- color must not be saved again.
T.test("a pair picked in the game's color picker repaints the UI once", function()
    local DUI = stub.Load({ nameplates = true })
    stub.RunTimers()
    DUI:Set("Nameplates", "threat", true)
    DUI:Set("Nameplates", "threatFill", "pair")
    stub.RunTimers()
    local cp = stub.ColorPicker()
    DUI.OptionsPanel.Show("Nameplates.threat")
    stub.RunTimers()
    local row
    for _, card in ipairs(DUI.OptionsPanel.PageFrame().cards) do
        for _, r in ipairs(card.rows) do
            if not row and r.item.type == "gradient" then row = r end
        end
    end
    T.truthy(row, "a threat pair row")
    local repaints = 0
    DUI.On("RepaintCore", function() repaints = repaints + 1 end)
    local held, oldDown = false, _G.IsMouseButtonDown
    _G.IsMouseButtonDown = function() return held end
    local W = DUI.Widgets
    local function release()
        held = false
        if W.colorWait:GetScript("OnUpdate") then stub.RunOnUpdate(W.colorWait, 0.016) end
        stub.RunTimers()
    end
    local startHi = row.item.get().hi

    row.control.hi:GetScript("OnClick")()
    stub.RunTimers()
    T.eq(repaints, 0, "opening the picker saves nothing")
    held = true
    cp:Move(0.2, 0.4, 0.6); cp:Move(0.3, 0.5, 0.7)
    release()
    T.eq(repaints, 1, "the drag is saved once, on release")
    T.deq(row.item.get().hi, { 0.3, 0.5, 0.7 }, "the dragged color")
    cp:Okay()
    stub.RunTimers()
    T.eq(repaints, 1, "Okay on the same color saves nothing more")

    -- A drag then Cancel: the color it opened on stays, nothing is saved, and
    -- the swatch shows that color again.
    row.control.hi:GetScript("OnClick")()
    held = true
    cp:Move(0.9, 0.9, 0.9)
    cp:Cancel()
    release()
    T.eq(repaints, 1, "a cancelled drag saves nothing")
    T.deq(row.item.get().hi, { 0.3, 0.5, 0.7 }, "cancel kept the color it opened on")
    T.near(row.control.hi.fill.__vertex[1], 0.3, 1e-6, "the swatch shows it again")

    -- Cancel after a saved change puts the old color back.
    row.control.hi:GetScript("OnClick")()
    cp:Move(0.1, 0.1, 0.1)
    stub.RunTimers()
    T.eq(repaints, 2, "a click on the wheel saves")
    cp:Cancel()
    stub.RunTimers()
    T.eq(repaints, 3, "cancel puts the old color back")
    T.deq(row.item.get().hi, { 0.3, 0.5, 0.7 })
    T.truthy(startHi, "the pair had a color to start")
    _G.IsMouseButtonDown = oldDown
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("power types get their own pair; secret or unknown ones mana's", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    T.eq(G.PowerKey("RAGE"), "RAGE")
    T.eq(G.PowerKey("FOCUS"), "FOCUS")
    T.eq(G.PowerKey("RUNIC_POWER"), "MANA", "no pair for it")
    T.eq(G.PowerKey("WARRIOR"), "MANA", "a class isn't a power")
    T.eq(G.PowerKey(stub.Secret("RAGE")), "MANA", "secret")
    T.eq(G.PowerKey(nil), "MANA")
    T.eq(#G.Keys("power"), 4)
end)

T.test("palettes: daylight by default, unknown ids ignored", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    T.eq(G.Palette(), "daylight")
    T.deq(G.PALETTE_ORDER, { "daylight", "classcolor", "soft" })
    T.eq(G.PaletteValues().soft, "Soft@@palette")
    DUI:Set("general", "gradients.palette", "BOGUS")
    T.eq(G.Palette(), "daylight", "an unknown palette is ignored")
    T.deq(G.Default("ROGUE").lo, { 0.70, 0.40, 0.00 }, "daylight is the shipped pairs")
end)

T.test("the game class colors palette builds class pairs from RAID_CLASS_COLORS", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    DUI:Set("general", "gradients.palette", "classcolor")
    local lo, hi = G.RGB("MAGE")
    T.rgb(lo, { 0.1125, 0.351, 0.414 }, "dark end")
    T.rgb(hi, { 0.4375, 0.835, 0.94 }, "light end")
    T.deq((G.RGB("WARRIOR")), { 0.35, 0.16, 0.08 }, "no game color: shipped pair")
    T.deq((G.RGB("HOSTILE")), { 0.42, 0.04, 0.04 }, "not a class: shipped pair")
end)

T.test("the soft palette washes every pair out, and the cache follows it", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    G.Colors("ROGUE")
    DUI:Set("general", "gradients.palette", "soft")
    local lo, hi = G.RGB("ROGUE")
    T.rgb(lo, { 0.64, 0.43, 0.15 })
    T.rgb(hi, { 1, 0.9675, 0.6425 })
    local _, c = G.Colors("ROGUE")
    T.rgb({ c.r, c.g, c.b }, { DUI.Style.Soften(1, 0.9675, 0.6425) }, "cache rebuilt")
end)

T.test("a palette's own set wins; your changes sit on top and survive a switch", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    G.RegisterPalette("test", { label = "Test", set = { MAGE = { lo = { 0, 0, 0 }, hi = { 1, 1, 1 } } } })
    DUI:Set("general", "gradients.palette", "test")
    local lo, hi = G.RGB("MAGE")
    T.deq(lo, { 0, 0, 0 }); T.deq(hi, { 1, 1, 1 })
    T.deq(G.Default("MAGE").hi, { 1, 1, 1 }, "reset goes to the palette's pair")
    G.SetPair("MAGE", { 0, 0, 0 }, { 1, 0, 0 })
    local saved = DUI:Get("general", "gradients.colors.MAGE")
    T.falsy(saved.lo, "same as the palette: not stored")
    T.deq(saved.hi, { 1, 0, 0 })
    DUI:Set("general", "gradients.palette", "daylight")
    lo, hi = G.RGB("MAGE")
    T.deq(hi, { 1, 0, 0 }, "your change survives the switch")
    T.deq(lo, { 0.02, 0.22, 0.50 }, "the other end is daylight's")
end)

T.test("swing and cast pairs: a queued attack and an interrupt have their own", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    T.deq(G.Keys("swing"), { "SWING_MAIN", "SWING_OFF", "SWING_RANGED", "SWING_QUEUED", "SWING_CLEAVE" })
    T.deq(G.Keys("cast"), { "CAST", "CHANNEL", "CAST_INTERRUPTED", "CAST_WAIT", "CAST_LOCKED", "CAST_SHIELDED" })
end)

T.test("every palette has its own swing and cast pairs", function()
    local DUI = stub.Load()
    local G = DUI.Gradients
    local keys = { "SWING_MAIN", "SWING_OFF", "SWING_RANGED", "SWING_QUEUED", "SWING_CLEAVE", "CAST", "CHANNEL", "CAST_INTERRUPTED", "CAST_LOCKED" }
    local daylight = {}
    for _, key in ipairs(keys) do daylight[key] = G.Default(key) end
    for _, id in ipairs({ "classcolor", "soft" }) do
        DUI:Set("general", "gradients.palette", id)
        for _, key in ipairs(keys) do
            local p = G.Default(key)
            T.truthy(p.lo[1] ~= daylight[key].lo[1] or p.hi[1] ~= daylight[key].hi[1]
                  or p.lo[2] ~= daylight[key].lo[2] or p.hi[3] ~= daylight[key].hi[3], id .. " " .. key)
        end
    end
end)

T.test("raw pairs: made from a color, painted softened in the chosen direction", function()
    local DUI = stub.Load()
    local G, Style = DUI.Gradients, DUI.Style
    local lo, hi = G.PairFrom({ 0.8, 0.4, 0.2 })
    T.near(lo[1], 0.8 * G.FROM_DIM, 1e-9); T.near(lo[3], 0.2 * G.FROM_DIM, 1e-9)
    T.near(hi[1], 0.8, 1e-9); T.near(hi[2], 0.4, 1e-9)

    local lr = Style.Soften(lo[1], lo[2], lo[3])
    local hr = Style.Soften(hi[1], hi[2], hi[3])
    local mr = G.MidOf(lo, hi)
    T.near(mr, (lr + hr) / 2, 1e-9, "the softened middle")

    local tex = CreateFrame("Frame"):CreateTexture()
    G.PaintPair(tex, lo, hi)
    T.deq(tex.__vertex, { 1, 1, 1, 1 }, "white under the gradient")
    T.eq(tex.__gradient[1], G.Orientation())
    T.near(tex.__gradient[2].r, lr, 1e-9, "dark end first")
    T.near(tex.__gradient[3].r, hr, 1e-9)

    DUI:Set("general", "gradients.invert", true)
    local a, b = G.PaintRGBOf(lo, hi)
    T.near(a[1], hr, 1e-9, "invert: light end first"); T.near(b[1], lr, 1e-9)
    G.PaintPair(tex, lo, hi)
    T.near(tex.__gradient[2].r, hr, 1e-9)
end)

T.test("gradients off: every pair, the accent and the bar sweep paint one flat color", function()
    local DUI = stub.Load()
    stub.SetUnits({ player = { isPlayer = true, class = "MAGE" } })
    local G, Style = DUI.Gradients, DUI.Style
    DUI:Set("general", "accent", "classGradient")
    local rawLo, rawHi = G.RGB("DRUID")
    T.truthy(Style.AccentSweep(), "on: the class gradient accent sweeps")

    DUI:Set("general", "gradients.off", true)
    T.truthy(G.Flat())
    local a, b = G.Colors("DRUID")
    T.deq({ a.r, a.g, a.b }, { b.r, b.g, b.b }, "a pair's two ends are one color")
    local mr, mg, mb = G.Mid("DRUID")
    T.rgb({ a.r, a.g, a.b }, { mr, mg, mb }, "its middle")
    T.deq({ G.RGB("DRUID") }, { rawLo, rawHi }, "the saved pair itself is kept")

    local lo, hi = G.PairFrom({ 0.8, 0.4, 0.2 })
    T.deq(lo, { 0.8, 0.4, 0.2 }); T.deq(hi, { 0.8, 0.4, 0.2 }, "one color stays itself")
    local p, q = G.PaintRGBOf({ 0, 0, 0 }, { 1, 1, 1 })
    T.deq(p, q, "a raw pair paints its middle")

    T.eq(Style.AccentSweep(), nil, "the accent is one color")
    T.eq(Style.AccentPair(), nil)
    T.rgb({ Style.AccentAt(0) }, { Style.Accent() }, "a list runs in the one accent")

    local bar = Style.Bar(CreateFrame("Frame"))
    T.eq(Style.SetBarGradient(bar, true), false, "no Daylight sweep")
    T.rgb(bar.__barColor, { Style.FlatSweep() }, "the bar is the sweep's middle, not white")

    DUI:Set("general", "gradients.off", false)
    T.eq(Style.SetBarGradient(bar, true), true, "back on")
    T.truthy(Style.AccentSweep())
end)

T.test("gradients off: the Gradients page's switch, the rows that stop mattering dimmed", function()
    local DUI = stub.Load()
    local page = DUI.Options.GetPage("gradients")
    local items = page.groups[1].items
    T.eq(items[1].key, "gradients.off")
    T.eq(items[1].invert, true, "shown as Gradients on")
    T.eq(DUI.Options.Get(page, items[1]), true)
    DUI:Set("general", "gradients.off", true)
    T.eq(DUI.Options.Get(page, items[1]), false)
    for _, it in ipairs(items) do
        if it.key == "gradients.orientation" or it.key == "gradients.invert" then
            T.eq(it.disabled(), true, it.key)
        end
    end
end)

-- A bar's own custom gradient (Gradients.PaintStops, Style.PaintBarStops).
local function stopPieces(bar)
    local out = {}
    local fill = bar:GetStatusBarTexture()
    for _, r in ipairs({ bar:GetRegions() }) do
        if r ~= fill and r.__gradient and r:GetTexture() == fill:GetTexture() then
            out[#out + 1] = r
        end
    end
    return out
end

local function ends(t)
    local g = t.__gradient
    local a, b = g[2], g[3]
    return string.format("%.2f,%.2f,%.2f>%.2f,%.2f,%.2f", a.r, a.g, a.b, b.r, b.g, b.b)
end

T.test("three or more colors lay a piece per quarter of the fill, two use the fill's own gradient", function()
    local DUI = stub.Load()
    DUI:Set("general", "softness", 0)
    DUI:Set("general", "brightness", 1)
    local bar = DUI.Style.Bar(UIParent)
    bar:SetSize(200, 20)
    local cfg = { count = 3, c1 = { 1, 0, 0 }, c2 = { 0, 1, 0 }, c3 = { 0, 0, 1 },
                  c4 = { 1, 1, 1 }, c5 = { 1, 1, 1 } }
    DUI.Gradients.PaintStops(bar, cfg)
    local pieces = stopPieces(bar)
    T.eq(#pieces, 4)
    T.eq(ends(pieces[1]), "1.00,0.00,0.00>0.50,0.50,0.00")
    T.eq(ends(pieces[2]), "0.50,0.50,0.00>0.00,1.00,0.00", "the middle color lands exactly on the half")
    T.eq(ends(pieces[4]), "0.00,0.50,0.50>0.00,0.00,1.00")
    for _, t in ipairs(pieces) do T.truthy(t:IsShown()) end
    local fill = bar:GetStatusBarTexture()
    T.deq(bar.__barColor, { 1, 1, 1, 1 }, "the fill is white under them, so they color it")
    local _, sub = fill:GetDrawLayer()
    local _, psub = pieces[1]:GetDrawLayer()
    T.eq(psub, sub + 1, "just over the fill")
    T.eq(#DUI.Style.FillStops(fill), 3, "Flow is handed every color")

    DUI.Gradients.PaintStops(bar, cfg, nil, true)
    T.eq(ends(pieces[1]), "0.00,0.00,1.00>0.00,0.50,0.50", "mirrored, it runs the other way")

    cfg.count = 2
    DUI.Gradients.PaintStops(bar, cfg)
    for _, t in ipairs(pieces) do T.falsy(t:IsShown(), "two colors need no pieces") end
    T.truthy(fill.__gradient, "the fill's own gradient")

    cfg.count = 5
    DUI.Gradients.PaintStops(bar, cfg)
    T.truthy(pieces[1]:IsShown())
    DUI.Gradients.Paint(bar, "MAGE")
    for _, t in ipairs(pieces) do T.falsy(t:IsShown(), "another paint takes them off") end
    DUI.Gradients.PaintStops(bar, cfg)
    DUI.Style.SetBarColor(bar, 1, 0, 0)
    for _, t in ipairs(pieces) do T.falsy(t:IsShown(), "a plain color too") end

    DUI:Set("general", "gradients.off", true)
    DUI.Gradients.PaintStops(bar, cfg)
    for _, t in ipairs(pieces) do T.falsy(t:IsShown(), "gradients off paints it flat") end
    T.deq(bar.__barColor, { 0, 0, 1, 1 }, "at its middle (the third of five)")
end)

-- The client ignores masks on a MOD texture: on an angled bar the last piece
-- ran past the angled end, tinting the world there (a cast bar near its end,
-- from a player's screenshot). The pieces are drawn in a normal blend, in the
-- fill's own texture, and carry every mask the fill has.
T.test("the pieces stay inside an angled bar's ends", function()
    local DUI = stub.Load()
    local Style = DUI.Style
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(200, 20)
    Style.Shell(holder)
    Style.Slant(holder, "right", 8)
    local bar = Style.Bar(holder)
    bar:SetAllPoints(holder)
    Style.Clip(holder, bar:GetStatusBarTexture(), "inner")
    Style.AngleFill(bar, "right", 8)
    DUI.Gradients.PaintStops(bar, { count = 3, c1 = { 1, 0, 0 }, c2 = { 0, 1, 0 }, c3 = { 0, 0, 1 } })
    local fill = bar:GetStatusBarTexture()
    local pieces = {}
    for _, r in ipairs({ bar:GetRegions() }) do
        if r ~= fill and r.__gradient and r:IsShown() then pieces[#pieces + 1] = r end
    end
    T.eq(#pieces, 4)
    T.truthy(fill:GetNumMaskTextures() > 0, "the fill is cut to the bar's ends")
    for _, t in ipairs(pieces) do
        T.eq(t:GetBlendMode(), "BLEND", "a MOD texture would ignore the masks")
        T.eq(t:GetTexture(), fill:GetTexture(), "the fill's own texture, so its shading stays")
        for i = 1, fill:GetNumMaskTextures() do
            local m, has = fill:GetMaskTexture(i), false
            for j = 1, t:GetNumMaskTextures() do if t:GetMaskTexture(j) == m then has = true end end
            T.truthy(has, "the piece wears the fill's mask " .. i)
        end
    end
end)

-- The pieces draw in a normal blend, so they fade with their bar by themselves:
-- their colors stay put whatever the bar's alpha (eased toward white, they
-- washed the bar out as it faded).
T.test("the pieces keep their colors while their bar fades", function()
    local DUI = stub.Load()
    DUI:Set("general", "softness", 0)
    DUI:Set("general", "brightness", 1)
    local holder = CreateFrame("Frame", nil, UIParent)
    local bar = DUI.Style.Bar(holder)
    bar:SetSize(200, 20)
    DUI.Gradients.PaintStops(bar, { count = 3, c1 = { 1, 0, 0 }, c2 = { 0, 1, 0 }, c3 = { 0, 0, 1 } })
    local pieces = stopPieces(bar)
    holder:SetAlpha(0.5)
    DUI.Style.FollowMods()
    T.eq(ends(pieces[1]), "1.00,0.00,0.00>0.50,0.50,0.00", "half faded")
    holder:SetAlphaFromBoolean(stub.Secret(true), 0, 0)
    DUI.Style.AlphaCap(holder, 0)
    DUI.Style.FollowMods()
    T.eq(ends(pieces[1]), "1.00,0.00,0.00>0.50,0.50,0.00", "behind a secret alpha")
end)

T.test("a picked bar texture's shading over a gradient goes while its bar is mostly faded", function()
    local DUI = stub.Load()
    local holder = CreateFrame("Frame", nil, UIParent)
    local bar = DUI.Widgets.Bar(holder)
    local t = bar:CreateTexture()
    DUI.Style.ShowModShading(t, bar, true)
    T.truthy(t:IsShown())
    holder:SetAlpha(0.2)
    DUI.Style.FollowMods()
    T.falsy(t:IsShown(), "faded")
    holder:SetAlpha(1)
    DUI.Style.FollowMods()
    T.truthy(t:IsShown(), "back")
    DUI.Style.ShowModShading(t, bar, false)
    DUI.Style.FollowMods()
    T.falsy(t:IsShown(), "its painter's off stays off")
end)

-- Each piece wears the fill's own texture. Shown whole, every piece had the
-- texture's darker ends, so a dark line ran across the bar at each join (on a
-- cast bar it looked like a channel's ticks, seen in game). Each piece shows
-- only its own stretch of the texture, so the joins meet seamlessly.
T.test("each piece shows only its own stretch of the texture, so no line shows at a join", function()
    for _, vertical in ipairs({ false, true }) do
        local DUI = stub.Load()
        if vertical then DUI:Set("general", "gradients.orientation", "VERTICAL") end
        local bar = DUI.Style.Bar(UIParent)
        bar:SetSize(193, 22)
        DUI.Gradients.PaintStops(bar, { count = 4, c1 = { 1, 0, 0 }, c2 = { 0, 1, 0 },
                                        c3 = { 0, 0, 1 }, c4 = { 1, 1, 1 } })
        local pieces = stopPieces(bar)
        T.eq(#pieces, 4)
        local want = vertical
            and { "0,1,0.75,1", "0,1,0.5,0.75", "0,1,0.25,0.5", "0,1,0,0.25" }
            or { "0,0.25,0,1", "0.25,0.5,0,1", "0.5,0.75,0,1", "0.75,1,0,1" }
        for i, t in ipairs(pieces) do
            T.eq(table.concat({ t:GetTexCoord() }, ","), want[i],
                (vertical and "up" or "across") .. ", piece " .. i .. "'s part of the texture")
        end
        -- A new bar texture (a repaint) keeps each piece on its own stretch.
        DUI.Style.LayBarStops(bar)
        T.eq(table.concat({ pieces[2]:GetTexCoord() }, ","), want[2], "after the pieces are laid again")
    end
end)

T.test("a vertical gradient stacks the pieces up the fill", function()
    local DUI = stub.Load()
    DUI:Set("general", "gradients.orientation", "VERTICAL")
    local bar = DUI.Style.Bar(UIParent)
    DUI.Gradients.PaintStops(bar, { count = 3, c1 = { 1, 0, 0 }, c2 = { 0, 1, 0 }, c3 = { 0, 0, 1 } })
    local pieces = stopPieces(bar)
    T.eq(pieces[1].__gradient[1], "VERTICAL")
    local _, rel, rp = pieces[1]:GetPoint(3)
    T.eq(rel, bar:GetStatusBarTexture())
    T.eq(rp, "BOTTOM", "the first starts at the bottom")
end)

T.test("Flow covering the bar hides the pieces, and they come back when it stops", function()
    local DUI = stub.Load()
    local bar = DUI.Style.Bar(UIParent)
    bar:SetSize(200, 20)
    local cfg = { count = 4, c1 = { 1, 0, 0 }, c2 = { 0, 1, 0 }, c3 = { 0, 0, 1 }, c4 = { 1, 1, 0 } }
    local fx = { style = "flow" }
    DUI.Gradients.PaintStops(bar, cfg)
    DUI.BarFx.Track(bar, "health", nil, "player", nil, DUI.BarFx.Reader(function() return fx end))
    local pieces = stopPieces(bar)
    T.truthy(DUI.BarFx.FlowShown(bar))
    for _, t in ipairs(pieces) do T.falsy(t:IsShown(), "under Flow") end
    fx.style = "none"
    DUI.BarFx.Apply(bar)
    for _, t in ipairs(pieces) do T.truthy(t:IsShown(), "back when Flow stops") end
end)

T.test("the accent's custom gradient fills a bar with every color too", function()
    local DUI = stub.Load()
    DUI:Set("general", "accent", "customGradient")
    DUI:Set("general", "accentGradient.count", 3)
    local bar = DUI.Style.Bar(UIParent)
    DUI.Style.PaintAccentBar(bar)
    T.eq(#stopPieces(bar), 4)
    T.truthy(stopPieces(bar)[2]:IsShown())
    DUI:Set("general", "accent", "class")
    DUI.Style.PaintAccentBar(bar)
    T.falsy(stopPieces(bar)[2]:IsShown())
end)
