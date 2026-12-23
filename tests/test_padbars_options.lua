local stub = require("stub")
local Fake = require("fake_padbars")
local ABW = require("abworld")

-- Controller > Action Bars: the options for each of Daylight UI's four controller
-- bar sets, one set at a time on a "Settings for" card, like the bars on Bar Layout.

local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function setup(opts)
    opts = opts or {}
    local DUI = stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ ab = opts.ab or {}, slots = {} })
        DaylightUIDB.general = { padFeatures = true }
        Fake.Install()
        Fake.GamePad()
        controller(true)
        _G.InputIconTextureState = { Normal = "normal" }
        _G.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { normal = "glyph-" .. key } end }
    end })
    stub.RunTimers()
    return DUI
end

local function done()
    _G.GamepadMode, _G.InputUtil, _G.GamepadActionBarStyleUtil, _G.GamepadMainActionBarFrame = nil, nil, nil, nil
    _G.InputIconTextureState, _G.InputIconTextureSetUtility, _G.C_GamePad = nil, nil, nil
end

local AB = function() return stub.actionbars end
local SETS = { "top", "left", "right", "bottom" }
local CARD = "Controller bar sets"

-- Every per-set key, what kind of row it is and its range or values.
local SPEC = {
    visible = { type = "dropdown", values = { "always", "held", "hidden" } },
    heldSize = { type = "slider", min = 100, max = 200, step = 5 },
    restSize = { type = "slider", min = 50, max = 100, step = 5 },
    restAlpha = { type = "slider", min = 0, max = 100, step = 5 },
    spacing = { type = "slider", min = 50, max = 200, step = 5 },
    shape = { type = "dropdown", values = { "cross", "row" } },
    empty = { type = "toggle" },
    glyphs = { type = "dropdown", values = { "held", "all", "none" } },
    glyphSize = { type = "slider", min = 8, max = 24, step = 1 },
    glyphCorner = { type = "dropdown", values = { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT" } },
    hint = { type = "toggle", notTop = true },
    hintSize = { type = "slider", min = 8, max = 24, step = 1, notTop = true },
    marks = { type = "toggle", topOnly = true },
    markSize = { type = "slider", min = 16, max = 48, step = 1, topOnly = true },
}
local function applies(spec, set)
    if spec.topOnly then return set == "top" end
    if spec.notTop then return set ~= "top" end
    return true
end
local function key(set, k) return "padBars.sets." .. set .. "." .. k end

local function page(DUI) return DUI.Options.GetPage("ActionBars.controller") end
local function card(DUI)
    for _, g in ipairs(page(DUI).groups) do if g.label == CARD then return g end end
end
local function itemBy(DUI, field, value)
    local out = {}
    for _, g in ipairs(page(DUI).groups) do
        for _, item in ipairs(g.items) do if item[field] == value then out[#out + 1] = item end end
    end
    return out
end
local function row(DUI, k)
    local list = itemBy(DUI, "key", k)
    return list[1], #list
end
local function picker(DUI) return itemBy(DUI, "label", "Settings for")[1] end
-- Each set's Reset position row: the card holds one per set, in the sets' order.
local function resetRow(DUI, set)
    local list = itemBy(DUI, "label", "Reset position")
    for i, s in ipairs(SETS) do if s == set then return list[i] end end
end

T.test("padbars options: Controller > Action Bars has its cards in order", function()
    local DUI = setup()
    local labels = {}
    for _, g in ipairs(page(DUI).groups) do labels[#labels + 1] = g.label end
    T.deq(labels, { "Daylight UI controller bars", CARD, "The game's controller bars", "The game's controller bars fade" })
    T.deq(DUI.Options.ValidatePage(page(DUI)), {}, "every row has a good default")
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars options: the old shared size, opacity and picture rows are gone from every page", function()
    local DUI = setup()
    for _, k in ipairs({ "padBars.heldSize", "padBars.restSize", "padBars.restAlpha", "padBars.glyphs", "padBars.glyphSize" }) do
        T.isnil(DUI.Options.FindRow("ActionBars", k), k)
    end
    -- The switches that stay shared are still on the first card.
    for _, k in ipairs({ "padBars.enabled", "padBars.flash", "padBars.ripple", "padBars.tight" }) do
        local r, n = row(DUI, k)
        T.truthy(r, k)
        T.eq(n, 1, k)
    end
    done()
end)

T.test("padbars options: each set has one row per key, with the right kind, range and default", function()
    local DUI = setup()
    local defaults = AB().DEFAULTS.padBars.sets
    for _, set in ipairs(SETS) do
        T.truthy(defaults[set], "defaults for " .. set)
        for k, spec in pairs(SPEC) do
            local r, n = row(DUI, key(set, k))
            if applies(spec, set) then
                T.eq(n, 1, key(set, k) .. " has one row")
                T.eq(r.type, spec.type, key(set, k))
                T.eq(r.since, "2.9.0", key(set, k))
                if spec.type == "slider" then
                    T.eq(r.min, spec.min, key(set, k) .. " min")
                    T.eq(r.max, spec.max, key(set, k) .. " max")
                    T.eq(r.step, spec.step, key(set, k) .. " step")
                elseif spec.type == "dropdown" then
                    T.deq(r.order, spec.values, key(set, k) .. " values in order")
                    local count = 0
                    for _ in pairs(r.values) do count = count + 1 end
                    T.eq(count, #spec.values, key(set, k) .. " no other values")
                end
                T.truthy(defaults[set][k] ~= nil, key(set, k) .. " has a default")
                T.eq(DUI.Options.Default(page(DUI), r), defaults[set][k], key(set, k) .. " default")
            else
                T.eq(n, 0, key(set, k) .. " has no row")
            end
        end
    end
    done()
end)

T.test("padbars options: trigger labels on the trigger sets only, targeting markers on the top set only", function()
    local DUI = setup()
    T.isnil(row(DUI, key("top", "hint")))
    T.isnil(row(DUI, key("top", "hintSize")))
    T.truthy(row(DUI, key("top", "marks")))
    T.truthy(row(DUI, key("top", "markSize")))
    for _, set in ipairs({ "left", "right", "bottom" }) do
        T.truthy(row(DUI, key(set, "hint")), set)
        T.truthy(row(DUI, key(set, "hintSize")), set)
        T.isnil(row(DUI, key(set, "marks")), set)
        T.isnil(row(DUI, key(set, "markSize")), set)
    end
    done()
end)

T.test("padbars options: Settings for shows the picked set's rows and hides the others'", function()
    local DUI = setup()
    local p, O = picker(DUI), DUI.Options
    T.truthy(p, "a Settings for row")
    local labels = AB().PadBars.LABELS
    local values = p.values
    for _, set in ipairs(SETS) do T.eq(values[set], labels[set], set .. "'s name") end
    T.eq(values.all, "All sets")
    local order = {}
    for _, set in ipairs(SETS) do order[#order + 1] = set end
    order[#order + 1] = "all"
    T.deq(p.order, order, "the sets in order, then All sets")
    for _, picked in ipairs(SETS) do
        p.set(picked)
        T.eq(p.get(), picked)
        for _, set in ipairs(SETS) do
            local r = row(DUI, key(set, "heldSize"))
            T.eq(O.IsHidden(page(DUI), r), set ~= picked, set .. " while " .. picked .. " is picked")
            T.eq(O.IsHidden(page(DUI), resetRow(DUI, set)), set ~= picked, set .. "'s Reset position while " .. picked .. " is picked")
        end
    end
    -- A jump to a set's row picks that set.
    p.set("top")
    T.truthy(card(DUI).reveal(key("bottom", "hintSize")))
    T.eq(p.get(), "bottom")
    done()
end)

T.test("padbars options: everything is off with the controller bars off, and the follow-on rows follow theirs", function()
    local DUI = setup()
    local O, pg = DUI.Options, page(DUI)
    local function set(k, v) DUI:Set("ActionBars", k, v) end
    for _, s in ipairs(SETS) do
        picker(DUI).set(s)
        for k in pairs(SPEC) do
            local r = row(DUI, key(s, k))
            if r then T.falsy(O.IsHidden(pg, r), key(s, k) .. " shows with the bars on") end
        end
    end
    set("padBars.enabled", false)
    for _, item in ipairs(card(DUI).items) do
        T.truthy(O.IsHidden(pg, item), tostring(item.key or item.label) .. " hidden with the bars off")
    end
    for _, k in ipairs({ "padBars.flash", "padBars.ripple" }) do T.truthy(O.IsHidden(pg, (row(DUI, k))), k) end
    T.falsy(O.IsHidden(pg, (row(DUI, "padBars.enabled"))), "the switch itself stays")
    set("padBars.enabled", true)

    picker(DUI).set("left")
    local function dis(s, k) return O.IsDisabled(pg, (row(DUI, key(s, k)))) end
    T.falsy(dis("left", "glyphSize")); T.falsy(dis("left", "glyphCorner"))
    set(key("left", "glyphs"), "none")
    T.truthy(dis("left", "glyphSize"), "picture size with pictures off")
    T.truthy(dis("left", "glyphCorner"), "picture position with pictures off")
    T.falsy(dis("right", "glyphSize"), "another set's pictures stay")
    T.falsy(dis("left", "hintSize"))
    set(key("left", "hint"), false)
    T.truthy(dis("left", "hintSize"), "label size with the label off")
    T.falsy(dis("top", "markSize"))
    set(key("top", "marks"), false)
    T.truthy(dis("top", "markSize"), "marker size with markers off")
    -- At rest rows mean nothing for a set shown only while held.
    T.falsy(dis("left", "restSize")); T.falsy(dis("left", "restAlpha"))
    set(key("left", "visible"), "held")
    T.truthy(dis("left", "restSize")); T.truthy(dis("left", "restAlpha"))
    T.falsy(dis("left", "heldSize"))
    -- A hidden set's options wait until it shows again.
    set(key("left", "visible"), "hidden")
    for _, k in ipairs({ "heldSize", "spacing", "shape", "empty", "glyphs", "hint" }) do
        T.truthy(dis("left", k), k .. " with the set hidden")
    end
    T.falsy(dis("left", "visible"), "Visible stays")
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars options: a row writes its own set's setting and nothing else, and its reset puts the default back", function()
    local DUI = setup()
    local O, pg = DUI.Options, page(DUI)
    local defaults = AB().DEFAULTS.padBars.sets
    local function snapshot()
        local t = {}
        for _, s in ipairs(SETS) do
            for k in pairs(defaults[s]) do t[key(s, k)] = DUI:Get("ActionBars", key(s, k)) end
        end
        for _, k in ipairs({ "padBars.enabled", "padBars.flash", "padBars.ripple" }) do t[k] = DUI:Get("ActionBars", k) end
        return t
    end
    for _, s in ipairs(SETS) do
        for k, spec in pairs(SPEC) do
            if applies(spec, s) then
                local r = row(DUI, key(s, k))
                local d = defaults[s][k]
                local v
                if spec.type == "toggle" then v = not d
                elseif spec.type == "slider" then v = (d == spec.max) and spec.min or spec.max
                else for _, x in ipairs(spec.values) do if x ~= d then v = x; break end end end
                local before = snapshot()
                T.truthy(O.IsDefault(pg, r), key(s, k) .. " starts at its default")
                O.Set(pg, r, v)
                local after = snapshot()
                T.eq(DUI:Get("ActionBars", key(s, k)), v, key(s, k) .. " written")
                for path, was in pairs(before) do
                    if path ~= key(s, k) then T.eq(after[path], was, path .. " untouched by " .. key(s, k)) end
                end
                T.falsy(O.IsDefault(pg, r), key(s, k) .. " shows its reset arrow")
                O.ResetItem(pg, r)
                T.eq(DUI:Get("ActionBars", key(s, k)), d, key(s, k) .. " back to its default")
                T.truthy(O.IsDefault(pg, r))
            end
        end
    end
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars options: Copy from lists the other three sets and copies onto the picked one", function()
    local DUI = setup()
    local PB = AB().PadBars
    -- Stands in for PadBars' own copy, so the test sees what the card asks for.
    local calls = {}
    PB.CopySet = function(from, to) calls[#calls + 1] = { from, to } end
    local O, pg = DUI.Options, page(DUI)
    local from = itemBy(DUI, "label", "Copy from")[1]
    local button = itemBy(DUI, "label", "Copy the set")[1]
    T.truthy(from and button, "the copy rows")
    picker(DUI).set("right")
    local values, order = from.choices()
    T.deq(order, { "top", "left", "bottom" }, "the other three, in order")
    T.isnil(values.right, "not the picked set")
    T.truthy(O.IsDisabled(pg, button), "nothing to copy yet")
    from.set("left")
    T.falsy(O.IsDisabled(pg, button))
    button.func()
    T.deq(calls, { { "left", "right" } })
    T.isnil(from.get(), "the pick clears after copying")
    -- With the controller bars off the copy rows go with the rest of the card.
    DUI:Set("ActionBars", "padBars.enabled", false)
    T.truthy(O.IsHidden(pg, from)); T.truthy(O.IsHidden(pg, button))
    done()
end)

T.test("padbars options: Reset position puts back only the picked set's spot", function()
    local DUI = setup()
    local PB = AB().PadBars
    local pos = DUI.DB.Positions()
    for i, s in ipairs(SETS) do
        T.truthy(DUI.Movers.Get(PB.MOVERS[s]), s .. " has a handle")
        pos[PB.MOVERS[s]] = { 10 * i, 20 * i }
    end
    local r = resetRow(DUI, "left")
    T.truthy(r, "a Reset position row")
    T.eq(r.type, "button"); T.truthy(r.confirm, "asks first")
    T.falsy(DUI.Options.IsDisabled(page(DUI), r))
    r.func()
    T.isnil(pos[PB.MOVERS.left], "left reset")
    for i, s in ipairs(SETS) do
        if s ~= "left" then T.deq(pos[PB.MOVERS[s]], { 10 * i, 20 * i }, s .. " stays") end
    end
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars options: every row has a label and a description, and one set's labels are all different", function()
    local DUI = setup()
    for _, g in ipairs(page(DUI).groups) do
        for _, item in ipairs(g.items) do
            if item.type ~= "text" then
                T.truthy(type(item.label) == "string" and item.label ~= "", "a label on " .. tostring(item.key))
                T.truthy(type(item.desc) == "string" and item.desc ~= "", "a desc on " .. tostring(item.key or item.label))
            end
        end
    end
    local c = card(DUI)
    for _, s in ipairs(SETS) do
        picker(DUI).set(s)
        local seen = {}
        for _, item in ipairs(c.items) do
            if not DUI.Options.IsHidden(page(DUI), item) then
                T.isnil(seen[item.label], s .. ": " .. item.label .. " twice")
                seen[item.label] = true
            end
        end
        T.truthy(seen["Reset position"], s .. " has Reset position")
    end
    done()
end)

T.test("padbars options: Tight layout is one switch on the first card, off by default, hidden with the bars off", function()
    local DUI = setup()
    local O, pg = DUI.Options, page(DUI)
    local r, n = row(DUI, "padBars.tight")
    T.eq(n, 1)
    T.eq(r.type, "toggle")
    T.eq(r.label, "Tight layout")
    T.truthy(type(r.desc) == "string" and #r.desc > 0)
    local first = page(DUI).groups[1]
    local on = false
    for _, item in ipairs(first.items) do if item == r then on = true end end
    T.truthy(on, "on the Daylight UI controller bars card")
    T.falsy(DUI:Get("ActionBars", "padBars.tight"))
    T.falsy(O.IsHidden(pg, r))
    DUI:Set("ActionBars", "padBars.enabled", false)
    T.truthy(O.IsHidden(pg, r), "hidden with Daylight UI's bars off")
    DUI:Set("ActionBars", "padBars.enabled", true)
    DUI:Set("ActionBars", "padBars.tight", true)
    stub.RunTimers()
    T.truthy(AB().PadBars.Tight())
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars options: Button shapes is one dropdown on the game's bars' card, Mixed by default, shown with Daylight UI's bars off too", function()
    local DUI = setup()
    local O, pg = DUI.Options, page(DUI)
    local r, n = row(DUI, "padShape")
    T.eq(n, 1)
    T.eq(r.type, "dropdown")
    T.eq(r.label, "Button shapes")
    T.deq(r.order, { "mixed", "square", "circle", "diamond", "hexagon", "octagon", "shield" })
    local on = false
    for _, item in ipairs(page(DUI).groups[3].items) do if item == r then on = true end end
    T.truthy(on, "on the game's controller bars card")
    T.eq(DUI:Get("ActionBars", "padShape"), "mixed")
    T.falsy(O.IsHidden(pg, r))
    -- It shapes the game's own bars then, so it stays to be changed back.
    DUI:Set("ActionBars", "padBars.enabled", false)
    T.falsy(O.IsHidden(pg, r), "still there with Daylight UI's bars off")
    DUI:Set("ActionBars", "padShape", "diamond")
    T.eq(O.Get(pg, r), "diamond")
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars options: All sets changes every set at once, only those with the row, and resets them", function()
    local DUI = setup()
    local O, pg = DUI.Options, page(DUI)
    local p = picker(DUI)
    T.eq(p.get(), "all", "the card opens on All sets")
    p.set("all")
    -- The All sets rows: shown now, not the sets' own, and left out of search.
    local function allRow(label)
        for _, item in ipairs(card(DUI).items) do
            if item.label == label and item.inPick and item.key == nil and not O.IsHidden(pg, item) then return item end
        end
    end
    local pics, hint = allRow("Button prompts"), allRow("Trigger label")
    T.truthy(pics and hint, "the rows")
    T.truthy(pics.noSearch, "search finds each set's own row")
    T.isnil(allRow("Reset position"), "where each set sits stays its own")
    T.isnil(allRow("Shoulder button markers"), "the top set's own rows stay its own")
    T.truthy(O.IsHidden(pg, row(DUI, key("top", "glyphs"))), "the sets' own rows wait")
    O.Set(pg, pics, "none")
    for _, set in ipairs(SETS) do T.eq(DUI:Get("ActionBars", key(set, "glyphs")), "none", set) end
    T.eq(O.Get(pg, pics), "none")
    O.Set(pg, hint, false)
    for _, set in ipairs({ "left", "right", "bottom" }) do T.eq(DUI:Get("ActionBars", key(set, "hint")), false, set) end
    T.eq(DUI:Get("ActionBars", key("top", "hint")), true, "the top set has no trigger label: left alone")
    T.eq(O.Get(pg, hint), false)
    local size = allRow("Size while held")
    O.Set(pg, size, 150)
    for _, set in ipairs(SETS) do T.eq(DUI:Get("ActionBars", key(set, "heldSize")), 150, set) end
    -- Reset puts every set back to its own default.
    T.falsy(O.IsDefault(pg, pics))
    O.ResetItem(pg, pics)
    for _, set in ipairs(SETS) do T.eq(AB().PadBars.Opt(set, "glyphs"), AB().DEFAULTS.padBars.sets[set].glyphs, set) end
    T.truthy(O.IsDefault(pg, pics))
    -- One set changed on its own: no value shown, and the row counts as changed.
    DUI:Set("ActionBars", key("left", "glyphs"), "all")
    T.isnil(O.Get(pg, pics), "the sets disagree")
    T.eq(pics.shownAs(nil), "Varies")
    T.falsy(O.IsDefault(pg, pics), "changed while any set is")
    O.ResetItem(pg, pics)
    T.eq(AB().PadBars.Opt("left", "glyphs"), AB().DEFAULTS.padBars.sets.left.glyphs)
    -- Grayed out only when it would be on every set.
    local glyphSize = allRow("Button prompt size")
    local function off(item) return item.disabled(function(k) return DUI:Get("ActionBars", k) end) end
    DUI:Set("ActionBars", key("top", "glyphs"), "none")
    T.falsy(off(glyphSize), "the other sets still show their prompts")
    O.Set(pg, pics, "none")
    T.truthy(off(glyphSize), "no set shows them")
    O.ResetItem(pg, pics)
    T.truthy(type(allRow("Opacity at rest").desc) == "string" and string.find(allRow("Opacity at rest").desc, "every set", 1, true), "its own sentence")
    local vis = allRow("Visible")
    O.Set(pg, vis, "held")
    T.truthy(off(allRow("Opacity at rest")), "no set shows at rest")
    O.ResetItem(pg, vis)
    -- One change is one save.
    local mod = DUI:GetModule("ActionBars")
    local told, real = 0, mod.OnSettingsChanged
    mod.OnSettingsChanged = function(...) told = told + 1; return real(...) end
    O.Set(pg, size, 160)
    stub.RunTimers()
    mod.OnSettingsChanged = real
    T.eq(told, 1, "the four sets in one batch")
    -- Nothing to copy onto All sets.
    T.truthy(O.IsHidden(pg, itemBy(DUI, "label", "Copy from")[1]))
    -- Picking one set shows its own rows again.
    p.set("left")
    T.isnil(allRow("Button prompts"))
    T.falsy(O.IsHidden(pg, row(DUI, key("left", "glyphs"))))
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)

T.test("padbars options: the window draws All sets while the sets disagree", function()
    local DUI = setup()
    picker(DUI).set("all")
    DUI:Set("ActionBars", key("left", "heldSize"), 170)
    DUI:Set("ActionBars", key("left", "glyphs"), "all")
    DUI:Set("ActionBars", key("left", "empty"), false)
    DUI.OptionsPanel.Show("ActionBars.controller")
    stub.RunTimers()
    DUI:Set("ActionBars", key("right", "spacing"), 120)
    stub.RunTimers()
    -- The disagreeing dropdown reads Varies.
    local found = false
    local function walk(f, depth)
        if found or depth > 12 then return end
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetText and stub.Text(r) == "Varies" and r:IsVisible() then found = true end
        end
        for _, c in ipairs({ f:GetChildren() }) do walk(c, depth + 1) end
    end
    walk(UIParent, 0)
    T.truthy(found, "Varies shows")
    -- The slider (Size while held) and the switch (Show empty buttons) say so too:
    -- the slider's box reads Varies with no knob, the switch's knob waits midway.
    local rows = {}
    local function label(f)
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetText and r:IsVisible() then
                local t = stub.Text(r)
                if t == "Size while held" or t == "Show empty buttons" then return t end
            end
        end
    end
    local function find(f, depth)
        if depth > 14 then return end
        if f.control and f:IsVisible() then
            local t = label(f)
            if t then rows[t] = f end
        end
        for _, c in ipairs({ f:GetChildren() }) do find(c, depth + 1) end
    end
    find(UIParent, 0)
    local slider, switch = rows["Size while held"], rows["Show empty buttons"]
    T.truthy(slider and switch, "both rows drawn")
    T.eq(slider.control.box:GetText(), "Varies", "the slider's box")
    DUI.L["Varies"] = "Verschieden"
    slider.control.Refresh()
    T.eq(slider.control.box:GetText(), "Verschieden", "in the player's language")
    DUI.L["Varies"] = nil
    T.truthy(slider.control.varies, "no knob")
    T.truthy(switch.control.varies, "the switch between on and off")
    -- Picking a value shows it on every set's behalf again.
    DUI:Set("ActionBars", key("left", "heldSize"), AB().PadBars.Opt("top", "heldSize"))
    stub.RunTimers()
    T.eq(slider.control.box:GetText() ~= "Varies", true, "a value again")
    T.falsy(slider.control.varies, "the knob back")
    T.deq(stub.errors, {}, "nothing errored")
    done()
end)
