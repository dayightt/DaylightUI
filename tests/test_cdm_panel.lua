local stub = require("stub")
local LW = require("cdmlayoutworld")
local H = require("helpers")
local rowsWorld, layoutFrame, settledPass, lead = LW.rowsWorld, LW.layoutFrame, LW.settledPass, LW.lead
local garbageMadeBy = H.garbageMadeBy

-- A background panel behind a Cooldown Manager group (CdmRows.lua, the group's card).

local function panelFrame(g, root) return _G["DaylightUICdmPanel" .. g .. "_" .. tostring(root)] end

local function test(name, run)
    T.test(name, function()
        run()
        T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    end)
end

-- Three 36 px icons in a row, 4 px apart, their top-left at 50, -20 from the screen's
-- center: 50 to 166 across, -20 down to -56.
local function world(options)
    options = options or {}
    local DUI, AB, ess = rowsWorld(options.buffIcons)
    local w = { DUI = DUI, AB = AB, D = AB.CdmData, Ed = AB.CdmEditor, ess = ess }
    w.set = w.D.Current()
    w.D.AddChain(w.set, { 11, 12, 13 }, "icon", 50, -20)
    if options.panel ~= false then T.truthy(w.D.SetChainValue(w.set, 11, "panel", true), "the setting is taken") end
    settledPass(AB)
    return w
end

local function expectRect(f, x, y, width, height, context)
    local point, _, _, offsetX, offsetY = f:GetPoint(1)
    T.eq(point, "TOPLEFT", context)
    T.near(offsetX, x, nil, context .. ": left")
    T.near(offsetY, y, nil, context .. ": top")
    T.near(f:GetWidth(), width, nil, context .. ": width")
    T.near(f:GetHeight(), height, nil, context .. ": height")
end

test("cdm panel: off unless asked for, so a layout made before it looks the same", function()
    local w = world({ panel = false })
    T.eq(w.D.ChainValue(w.set, 11, "panel"), false)
    local f = panelFrame(1, 11)
    T.truthy(f == nil or not f:IsShown(), "no panel")
    T.isnil(w.set.chains[11] and w.set.chains[11].panel, "nothing saved")
end)

test("cdm panel: on, it sits behind the whole group with its padding", function()
    local w = world()
    local f = panelFrame(1, 11)
    T.truthy(f and f:IsShown(), "the panel shows")
    T.eq(select(2, f:GetPoint(1)), layoutFrame(1), "placed off the layout, as the pieces are")
    expectRect(f, 46, -16, 124, 44, "4 px past the icons")
    T.eq(f:GetFrameStrata(), "BACKGROUND", "under the icons")
    T.falsy(f:IsMouseEnabled(), "clicks pass through")
    T.eq(f:GetAlpha(), 1)
    -- Hooked the other way too: a spell under the first widens the box downward.
    w.D.AddPiece(w.set, 21, "icon", 0, 0)
    w.D.Hook(w.set, 21, 11, "down")
    settledPass(w.AB)
    expectRect(f, 46, -16, 124, 84, "an L-shaped group: one box around all of it")
end)

test("cdm panel: color, border and padding are the group's own", function()
    local w = world()
    local D, set = w.D, w.set
    local f = panelFrame(1, 11)
    T.eq(f.opts.bgAlpha, 0.6, "the bar background's own default color")
    T.falsy(f.opts.noBorder, "a border by default")
    T.truthy(D.SetChainValue(set, 12, "panelColor", { 0.2, 0.4, 0.6, 0.5 }), "set from any spell in the group")
    T.truthy(D.SetChainValue(set, 11, "panelStyle", "none"))
    T.truthy(D.SetChainValue(set, 11, "panelPad", 10))
    settledPass(w.AB)
    T.near(f.opts.bgColor[2], 0.4); T.eq(f.opts.bgAlpha, 0.5)
    T.eq(f.opts.noBorder, true); T.eq(f.opts.shadowAlpha, 0, "no border: a plain fill, no shadow")
    expectRect(f, 40, -10, 136, 56, "10 px padding")
    T.truthy(D.SetChainValue(set, 11, "panelPad", 99)); T.eq(D.ChainValue(set, 11, "panelPad"), 16, "kept in range")
    T.falsy(D.SetChainValue(set, 11, "panelColor", "red"), "a bad color is refused")
    -- A second group keeps its own.
    D.AddChain(set, { 21, 22 }, "icon", 0, -200)
    settledPass(w.AB)
    T.truthy(panelFrame(1, 21) == nil or not panelFrame(1, 21):IsShown(), "the other group has none")
    T.truthy(D.SetChainValue(set, 11, "panel", false))
    settledPass(w.AB)
    T.falsy(f:IsShown(), "switched off: gone")
end)

test("cdm panel: shrinks to the spells still showing, and goes when none are", function()
    local w = world()
    local f = panelFrame(1, 11)
    w.ess[3]:Hide()
    settledPass(w.AB)
    T.truthy(f:IsShown())
    expectRect(f, 46, -16, 84, 44, "two icons left")
    w.ess[1]:Hide(); w.ess[2]:Hide()
    settledPass(w.AB)
    T.falsy(f:IsShown(), "nothing in the group shows: no empty panel")
    w.ess[1]:Show(); w.ess[2]:Show(); w.ess[3]:Show()
    settledPass(w.AB)
    T.truthy(f:IsShown())
    expectRect(f, 46, -16, 124, 44, "all back")
end)

test("cdm panel: a group hidden by its show rules takes its panel along, in a fight too", function()
    local w = world()
    local f = panelFrame(1, 11)
    T.truthy(w.D.SetChainValue(w.set, 11, "target", true))
    local hadTarget = stub.units.target
    stub.units.target = nil
    stub.EnterCombat(); stub.RunTimers()
    settledPass(w.AB)
    T.eq(w.ess[1]:GetAlpha(), 0, "no target: the icons are away")
    T.eq(f:GetAlpha(), 0, "and so is the panel")
    stub.units.target = { name = "Boar", reaction = 2 }
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(w.ess[1]:GetAlpha(), 1, "a target: back at once")
    T.eq(f:GetAlpha(), 1, "the panel with them")
    stub.units.target = nil
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    T.eq(f:GetAlpha(), 0, "and away again, with no layout pass")
    stub.LeaveCombat()
    stub.units.target = hadTarget
end)

test("cdm panel: fades with the Cooldown Manager and only the layout in use shows one", function()
    local w = world()
    local f = panelFrame(1, 11)
    T.eq(f:GetParent(), layoutFrame(1), "inside the layout frame, so its fade carries the panel")
    local listed = false
    for _, x in ipairs(w.AB.CdmRows.FadeFrames()) do if x == f then listed = true end end
    T.truthy(listed, "the mouse over the panel's padding wakes a faded group")
    T.truthy(w.AB.CdmRows.IsCdmFrame(f), "never offered as a frame to attach a group to")
    LW.changeSpecTo(w.DUI, 2)
    stub.RunTimers()
    settledPass(w.AB)
    T.falsy(f:IsShown() and layoutFrame(1):IsShown(), "another talent set's layout: not on screen")
end)

test("cdm panel: an attached group's panel rides its lead with the icons", function()
    UIParent.__w, UIParent.__h = 1920, 1080
    local w = world()
    local leadFrame = lead("test.lead", 860, 500, 200, 40)
    leadFrame:ClearAllPoints()
    leadFrame:SetPoint("TOP", UIParent, "BOTTOM", 0, 540)
    w.D.SetChainValue(w.set, 11, "tether", "test.lead")
    w.D.SetChainValue(w.set, 11, "tetherAt", "TOP")
    w.AB.CdmTether.Stale()
    settledPass(w.AB)
    local f, tether = panelFrame(1, 11), _G["DaylightUICdmTether1_11"]
    T.truthy(tether and tether:IsShown(), "the group is attached")
    T.eq(select(2, f:GetPoint(1)), tether, "placed off what the icons are placed off")
    expectRect(f, -4, 4, 124, 44, "around the group, wherever the lead takes it")
end)

test("cdm panel: the editor shows it around the previews while the live one steps aside", function()
    local w = world()
    local f = panelFrame(1, 11)
    T.truthy(w.Ed.Open(), "the editor opens")
    settledPass(w.AB)
    T.eq(f:GetAlpha(), 0, "the live panel is away with the live icons")
    local preview = w.Ed.Panels()[11]
    T.truthy(preview and preview:IsShown(), "a panel behind the previews")
    expectRect(preview, 46, -16, 124, 44, "around the previews")
    T.eq(preview.opts.bgAlpha, 0.6)
    w.D.SetChainValue(w.set, 11, "panelPad", 0)
    w.Ed.Changed()
    expectRect(preview, 50, -20, 116, 36, "a change in the card shows at once")
    w.D.SetChainValue(w.set, 11, "panel", false)
    w.Ed.Changed()
    T.falsy(preview:IsShown(), "switched off in the card: gone at once")
    w.D.SetChainValue(w.set, 11, "panel", true)
    w.Ed.Changed()
    w.Ed.Close()
    settledPass(w.AB)
    T.eq(f:GetAlpha(), 1, "closed: the live panel is back")
    expectRect(f, 50, -20, 116, 36, "with what the editor set")
end)

test("cdm panel: the group's card has its rows, the details only while it's on", function()
    local w = world({ panel = false })
    T.truthy(w.Ed.Open())
    w.Ed.Select(11)
    local rows = {}
    for _, row in ipairs(w.AB.CdmCard.ROWS.chain) do
        if row.item and row.item.key then rows[row.item.key] = row end
    end
    local p = w.set.pieces[11]
    local show = rows["cdm.card.chain.panel"]
    T.truthy(show, "the switch is on the Group tab")
    T.eq(show.item.get(), false, "off")
    local function shows(key) return rows["cdm.card.chain." .. key].show(w.set, 11, p) end
    local ALL = { "panelColor", "panelPad", "panelStyle", "panelBorderPx", "panelCorners", "panelShadow",
        "panelBorderColor", "panelBorderCustom", "panelGlow", "panelGlowColor", "panelGlowCustom", "panelGlowCustom2",
        "panelGlowPx", "panelGlowAlpha" }
    for _, key in ipairs(ALL) do
        T.truthy(rows["cdm.card.chain." .. key], key .. " has a row")
        T.falsy(shows(key), key .. " hides while the panel is off")
    end
    show.item.set(true)
    T.eq(w.D.ChainValue(w.set, 11, "panel"), true)
    for _, key in ipairs({ "panelColor", "panelPad", "panelStyle", "panelBorderPx", "panelCorners", "panelShadow",
        "panelBorderColor", "panelGlow" }) do
        T.truthy(shows(key), key .. " shows once it's on")
    end
    -- The detail rows wait for the pick that needs them.
    T.falsy(shows("panelBorderCustom"), "no custom border color until One color is picked")
    rows["cdm.card.chain.panelBorderColor"].item.set("custom")
    T.truthy(shows("panelBorderCustom"))
    for _, key in ipairs({ "panelGlowColor", "panelGlowCustom", "panelGlowCustom2", "panelGlowPx", "panelGlowAlpha" }) do
        T.falsy(shows(key), key .. " waits for a glow of its own")
    end
    rows["cdm.card.chain.panelGlow"].item.set("neon")
    T.eq(w.D.ChainValue(w.set, 11, "panelGlowPx"), w.DUI.ShellGlow.PRESETS.neon.px, "Neon brings its own size")
    T.near(w.D.ChainValue(w.set, 11, "panelGlowAlpha"), w.DUI.ShellGlow.PRESETS.neon.a, nil, "and strength")
    T.truthy(shows("panelGlowColor")); T.truthy(shows("panelGlowPx")); T.truthy(shows("panelGlowAlpha"))
    T.falsy(shows("panelGlowCustom"), "the glow's own color waits for One color")
    rows["cdm.card.chain.panelGlowColor"].item.set("custom2")
    T.truthy(shows("panelGlowCustom")); T.truthy(shows("panelGlowCustom2"))
    -- No border: nothing about a border is left to set.
    rows["cdm.card.chain.panelStyle"].item.set("none")
    for _, key in ipairs({ "panelBorderPx", "panelShadow", "panelBorderColor", "panelBorderCustom", "panelGlow",
        "panelGlowColor", "panelGlowPx" }) do
        T.falsy(shows(key), key .. " hides with no border")
    end
    T.truthy(shows("panelCorners"), "the fill still has corners")
    T.truthy(rows["cdm.card.chain.panelBorderPx"].item.get() >= 1, "thickness reads General's until set")
    -- The color row hands out a copy, so a pick never writes into the shared default.
    local c = rows["cdm.card.chain.panelColor"].item.get()
    c[1] = 1
    T.near(w.D.CHAIN.panelColor[1], 0.06)
    rows["cdm.card.chain.panelColor"].item.set({ 1, 0, 0, 1 })
    T.eq(w.D.ChainValue(w.set, 11, "panelColor")[1], 1)
    w.Ed.Close()
end)

test("cdm panel: an unchanged layout pass makes no more garbage with a panel", function()
    local function grown(panel)
        local w = world({ panel = panel })
        stub.EnterCombat(); stub.RunTimers()
        settledPass(w.AB)
        local kb = garbageMadeBy(w.AB.CdmRows.Update, 200)
        stub.LeaveCombat()
        return kb
    end
    local without, with = grown(false), grown(true)
    T.truthy(with - without < 1, string.format("200 passes: %.2f KB with a panel, %.2f KB without", with, without))
end)

test("cdm panel: border style, thickness, corners, shadow and color are the group's own", function()
    local w = world()
    local D, set, Style = w.D, w.set, w.DUI.Style
    local f = panelFrame(1, 11)
    local o = f.opts
    T.eq(D.PanelStyle(set, 11), "daylight")
    T.isnil(o.flat); T.isnil(o.borderPx, "General's thickness until set"); T.isnil(o.cornerPx); T.isnil(o.shadowAlpha)
    T.isnil(o.borderColor, "the shell's own border color")
    local function set1(key, value)
        T.truthy(D.SetChainValue(set, 11, key, value), key)
        settledPass(w.AB)
    end
    set1("panelStyle", "flat"); T.eq(o.flat, true, "a plain outline"); T.falsy(o.noBorder)
    set1("panelBorderPx", 5); T.eq(o.borderPx, 5)
    set1("panelCorners", "square"); T.eq(o.cornerPx, 0)
    set1("panelShadow", false); T.eq(o.shadowAlpha, 0)
    set1("panelBorderColor", "custom"); set1("panelBorderCustom", { 0.1, 0.9, 0.3 })
    T.near(o.borderColor[2], 0.9, nil, "one color"); T.near(o.bandColor[2], 0.9 * Style.BAND_K, nil, "its band a shade darker")
    set1("panelBorderColor", "class")
    local r = Style.ClassColor(select(2, UnitClass("player")))
    T.near(o.borderColor[1], r, nil, "your class color")
    set1("panelBorderColor", "shell"); T.isnil(o.borderColor, "back to the shell's own")
    set1("panelStyle", "none")
    T.eq(o.noBorder, true); T.eq(o.borderPx, 0); T.eq(o.shadowAlpha, 0, "no border: a plain fill")
    T.falsy(D.SetChainValue(set, 11, "panelStyle", "dotted"), "a bad style is refused")
    -- A layout saved with the first version's Border switch off still has no border.
    set.chains[11].panelStyle = nil
    set.chains[11].panelBorder = false
    T.eq(D.PanelStyle(set, 11), "none")
end)

test("cdm panel: an accent border follows the accent when it changes", function()
    local w = world()
    local f = panelFrame(1, 11)
    w.DUI:Set("general", "accent", "custom")
    w.DUI:Set("general", "accentColor", { 0.2, 0.4, 0.8 })
    T.truthy(w.D.SetChainValue(w.set, 11, "panelBorderColor", "accent"))
    stub.RunTimers(); settledPass(w.AB); settledPass(w.AB)
    local r, g = w.DUI.Style.Accent()
    T.near(f.opts.borderColor[1], r, nil, "painted in the accent"); T.near(f.opts.borderColor[2], g)
    w.DUI:Set("general", "accent", "daylight")
    stub.RunTimers(); settledPass(w.AB); settledPass(w.AB)
    local r2 = w.DUI.Style.Accent()
    T.truthy(math.abs(r2 - r) > 0.01, "the accent did change")
    T.near(f.opts.borderColor[1], r2, nil, "repainted, not kept from before")
end)

test("cdm panel: its border glow is its own part, following General until set", function()
    local w = world()
    local D, set = w.D, w.set
    local f = panelFrame(1, 11)
    local part = f.opts.glowFrom
    T.eq(type(part), "table", "a named part, so a window's rule never switches it off")
    T.eq(part.glowPart, "general"); T.eq(part.glowColor, "border")
    T.truthy(D.SetChainValue(set, 11, "panelGlow", "neon"))
    T.truthy(D.SetChainValue(set, 11, "panelGlowColor", "custom2"))
    T.truthy(D.SetChainValue(set, 11, "panelGlowCustom", { 1, 0, 0 }))
    T.truthy(D.SetChainValue(set, 11, "panelGlowCustom2", { 0, 0, 1 }))
    T.truthy(D.SetChainValue(set, 11, "panelGlowPx", 20))
    T.truthy(D.SetChainValue(set, 11, "panelGlowAlpha", 0.35))
    settledPass(w.AB)
    T.eq(part.glowPart, "neon"); T.eq(part.glowColor, "custom2")
    T.eq(part.glowCustom[1], 1); T.eq(part.glowCustom2[3], 1); T.eq(part.glowPx, 20)
    T.near(part.glowAlpha, 0.35, nil, "a strength between the steps is kept, not rounded to 0 or 1")
    local spec = w.DUI.ShellGlow.Of(f.shell)
    T.truthy(spec, "the shell glows")
    T.truthy(D.SetChainValue(set, 11, "panelGlowAlpha", 5)); T.eq(D.ChainValue(set, 11, "panelGlowAlpha"), 1, "kept in range")
    T.truthy(D.SetChainValue(set, 11, "panelGlow", "off"))
    settledPass(w.AB)
    T.isnil(w.DUI.ShellGlow.Of(f.shell), "off: plain")
    -- The other group's panel keeps following General.
    D.AddChain(set, { 21, 22 }, "icon", 0, -200)
    D.SetChainValue(set, 21, "panel", true)
    settledPass(w.AB)
    T.eq(panelFrame(1, 21).opts.glowFrom.glowPart, "general")
end)
