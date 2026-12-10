local stub = require("stub")

-- The Border glow's options: General > Appearance > Border glow, every
-- part's own menu (a section, a unit frame's body, power bar, portrait and
-- icons, an info bar, each action bar, the nameplates).

local GLOW = { "glow", "glowColor", "glowCustom", "glowCustom2", "glowPx", "glowAlpha", "glowBlend",
               "glowLit", "glowShadow", "glowCore", "glowTight" }

local function generalPage(DUI)
    for _, pg in DUI.Options.Pages() do
        if pg.scope == "general" then
            for i, g in ipairs(pg.groups or {}) do
                if g.label == "Border glow" then return pg, g, i end
            end
        end
    end
end

local function byKey(items)
    local out = {}
    for _, item in ipairs(items) do if item.key then out[item.key] = item end end
    return out
end

local function rgbOf(tex)
    local r, g, b, a = tex:GetVertexColor()
    return { r, g, b }, a
end

T.test("glow options: General's Border glow group has every row, in order, right after Borders and shadows", function()
    local DUI = stub.Load()
    local pg, g, i = generalPage(DUI)
    T.truthy(g, "the group")
    T.eq(pg.groups[i - 1].label, "Borders and shadows")
    local keys = {}
    for _, item in ipairs(g.items) do keys[#keys + 1] = item.key end
    T.deq(keys, GLOW)
    local labels = {}
    for _, item in ipairs(g.items) do labels[#labels + 1] = item.label end
    T.deq(labels, { "Border glow", "Glow color", "Custom glow color", "Second glow color", "Glow size", "Glow strength",
                    "Glow blend", "Light the border", "Drop shadow under the glow", "Neon core line", "Neon edge light" })
    for _, item in ipairs(g.items) do
        T.eq(item.since, item.key == "glowLit" and "2.8" or "2.7.0", item.key)
        T.truthy(type(item.desc) == "string" and #item.desc > 20, item.key .. ": a description")
        T.isnil(item.hidden, "General shows every row: " .. item.key)
    end
end)

T.test("glow options: rows disable by the table", function()
    local DUI = stub.Load()
    local rows = byKey(DUI.Options.GlowRows("", "general"))
    local vals = { glow = "off", glowColor = "border" }
    local get = function(k) return vals[k] end
    T.falsy(rows.glow.disabled, "the style is always open")
    for _, k in ipairs(GLOW) do
        if k ~= "glow" then T.truthy(rows[k].disabled(get), "off: " .. k) end
    end
    vals.glow = "soft"
    for _, k in ipairs({ "glowColor", "glowPx", "glowAlpha", "glowBlend", "glowLit", "glowShadow" }) do
        T.falsy(rows[k].disabled(get), "soft: " .. k)
    end
    T.truthy(rows.glowCustom.disabled(get), "the picker waits for One color")
    T.truthy(rows.glowCustom2.disabled(get))
    T.truthy(rows.glowCore.disabled(get), "Neon only")
    T.truthy(rows.glowTight.disabled(get), "Neon only")
    vals.glowColor = "custom"
    T.falsy(rows.glowCustom.disabled(get)); T.truthy(rows.glowCustom2.disabled(get))
    vals.glowColor = "custom2"
    T.falsy(rows.glowCustom.disabled(get), "the left end of Two colors"); T.falsy(rows.glowCustom2.disabled(get))
    vals.glow = "neon"
    T.falsy(rows.glowCore.disabled(get)); T.falsy(rows.glowTight.disabled(get))
end)

local PART = { "glowPart", "glowColor", "glowCustom", "glowCustom2", "glowPx", "glowAlpha" }

T.test("glow options: every section's own look has its Border glow menu, shown whatever its global style", function()
    local DUI = stub.Load()
    local rows = DUI.Options.LookRows("frameStyle")
    local found, order = byKey(rows), {}
    for _, item in ipairs(rows) do order[#order + 1] = item.key end
    local at
    for i, k in ipairs(order) do if k == "frameStyle.shadowCustom" then at = i end end
    for j, k in ipairs(PART) do
        T.eq(order[at + j], "frameStyle." .. k, "after Custom shadow color")
    end
    local style = found["frameStyle.glowPart"]
    T.eq(style.label, "Border glow")
    T.deq(style.order, { "general", "off", "soft", "neon" })
    T.eq(style.values.general, "Same as General")
    T.isnil(style.hidden, "the menu shows while the section wears the global style")
    local vals = { ["frameStyle.global"] = true, ["frameStyle.glowPart"] = "general" }
    local get = function(k) return vals[k] end
    for i = 2, #PART do T.truthy(found["frameStyle." .. PART[i]].hidden(get), "Same as General: folded " .. PART[i]) end
    vals["frameStyle.glowPart"] = "off"
    for i = 2, #PART do T.truthy(found["frameStyle." .. PART[i]].hidden(get), "Off: folded " .. PART[i]) end
    for _, pick in ipairs({ "soft", "neon" }) do
        vals["frameStyle.glowPart"] = pick
        for i = 2, #PART do T.falsy(found["frameStyle." .. PART[i]].hidden(get), pick .. ": its own " .. PART[i]) end
    end
    -- Every section with its own look (Bags here) wears it.
    local DUI2 = stub.Load({ bags = true })
    local bags = 0
    for _, pg in DUI2.Options.Pages() do
        if pg.scope == "Bags" then
            for _, g in ipairs(pg.groups or {}) do
                for _, item in ipairs(g.items or {}) do
                    if item.key == "frameStyle.glowPart" then bags = bags + 1 end
                end
            end
        end
    end
    T.eq(bags, 1, "the Bags page has it")
end)

T.test("glow options: every unit frame's and info bar's border card has the menu, whichever border it wears", function()
    local DUI = stub.Load({ module = true, infopanel = true })
    local cards = { UnitFrames = 0, InfoPanel = 0 }
    for _, pg in DUI.Options.Pages() do
        for _, g in ipairs(pg.groups or {}) do
            local items = byKey(g.items or {})
            for key in pairs(items) do
                local prefix = key:match("^(.*%.shell%.)own$")
                if prefix and cards[pg.scope] then
                    cards[pg.scope] = cards[pg.scope] + 1
                    for _, k in ipairs(PART) do T.truthy(items[prefix .. k], pg.scope .. " " .. prefix .. k) end
                    -- The swing timer kept apart: inside the cast bar it has no border of its own.
                    local vals = { [prefix .. "own"] = false, [prefix .. "glowPart"] = "general", ["swing.inCast"] = false }
                    local get = function(k) if vals[k] ~= nil then return vals[k] end return true end
                    local style = items[prefix .. "glowPart"]
                    T.isnil(style.hidden, "the menu always shows")
                    -- (A cast bar inside its frame has no border of its own: its card waits.)
                    if not prefix:find("Castbar") then
                        T.falsy(style.disabled and style.disabled(get), "open with the frame's own border off: " .. prefix)
                    end
                    T.truthy(items[prefix .. "glowColor"].hidden(get), "Same as General: folded")
                    vals[prefix .. "glowPart"] = "neon"
                    T.falsy(items[prefix .. "glowColor"].hidden(get), "Neon: its own rows")
                    T.falsy(items[prefix .. "glowPx"].hidden(get))
                end
            end
        end
    end
    T.truthy(cards.UnitFrames >= 7, "every unit frame card, got " .. cards.UnitFrames)
    T.truthy(cards.InfoPanel >= 2, "the XP and reputation bars, got " .. cards.InfoPanel)
end)

T.test("glow options: a unit frame's power bar, portrait and icons each have their own menu", function()
    local DUI = stub.Load({ module = true })
    local all = {}
    for _, pg in DUI.Options.Pages() do
        if pg.scope == "UnitFrames" then
            for _, g in ipairs(pg.groups or {}) do
                for _, item in ipairs(g.items or {}) do
                    if item.key then all[item.key] = { item = item, card = g.label } end
                end
            end
        end
    end
    for _, id in ipairs({ "player", "target", "party" }) do
        local power = all[id .. ".glowPower.glowPart"]
        T.truthy(power, id .. ": the power bar's menu")
        T.eq(power.item.label, "Power bar border glow")
        T.truthy(all[id .. ".glowPower.glowPx"], id .. ": its size")
        local ring = all[id .. ".glowPortrait.glowPart"]
        T.truthy(ring, id .. ": the portrait's menu")
        T.eq(ring.item.label, "Portrait border glow")
        T.eq(ring.card, "Portrait", "on the Portrait card")
        T.eq(all[id .. ".glowPortrait.glowAlpha"].item.label, "Portrait glow strength")
    end
    local icons
    for key, e in pairs(all) do
        if key == "targetAuras.iconBorder.glowPart" then icons = e; icons.key = key end
    end
    T.truthy(icons, "the target's icon borders have the menu")
    T.eq(icons.item.label, "Icon border glow")
    T.eq(icons.card, "Icon borders")
    local base = icons.key:gsub("glowPart$", "")
    T.truthy(all[base .. "glowColor"], "with a color of their own")
    T.isnil(all[base .. "glowPx"], "and no size: a small icon has no light around it")
    -- Each piece is a table of its own in the defaults.
    for _, k in ipairs({ "player.shell.glowPart", "player.glowPower.glowPart", "player.glowPortrait.glowPart",
                         "playerCastbar.shell.glowPart", "raid.shell.glowPart" }) do
        T.eq(DUI:Get("UnitFrames", k), "general", k .. " follows General until picked")
    end
end)

T.test("glow options: a frame's own glow lights only that frame", function()
    local DUI, ns = stub.Load({ module = true })
    local S = DUI.Style
    DUI:Set("UnitFrames", "target.shell.glowPart", "soft")
    stub.RunTimers()
    local s = S.GetShell(ns.frames.target)
    T.truthy(s.glow and s.glow.wide.TOP:IsShown(), "the target glows, with General's glow off and no own border")
    local p = S.GetShell(ns.frames.player)
    T.falsy(p.glow and p.glow.on, "the player doesn't")
    -- And the other way: General on, this frame Off.
    DUI:Set("general", "glow", "soft")
    DUI:Set("UnitFrames", "target.shell.glowPart", "off")
    stub.RunTimers()
    T.falsy(s.glow.wide.TOP:IsShown(), "Off keeps the target plain")
    T.truthy(p.glow and p.glow.wide.TOP:IsShown(), "while the player follows General")
end)

T.test("glow options: picking a style writes its size and strength; Off writes nothing", function()
    local DUI = stub.Load()
    local pg, g = generalPage(DUI)
    local rows = byKey(g.items)
    local function pick(k)
        DUI.Options.Set(pg, rows.glow, k)
        rows.glow.onPick(k, pg)
        stub.RunTimers()
    end
    pick("neon")
    T.eq(DUI:Get("general", "glowPx"), 16); T.near(DUI:Get("general", "glowAlpha"), 0.6, 1e-9)
    pick("soft")
    T.eq(DUI:Get("general", "glowPx"), 8); T.near(DUI:Get("general", "glowAlpha"), 0.5, 1e-9)
    DUI:Set("general", "glowPx", 14)
    pick("off")
    T.eq(DUI:Get("general", "glowPx"), 14, "Off keeps the sliders")
    -- A part takes it in its own table.
    local DUI2 = stub.Load({ bags = true })
    for _, page in DUI2.Options.Pages() do
        if page.scope == "Bags" then
            for _, grp in ipairs(page.groups or {}) do
                local items = byKey(grp.items or {})
                local style = items["frameStyle.glowPart"]
                if style then
                    DUI2.Options.Set(page, style, "neon")
                    style.onPick("neon", page)
                    DUI2.Options.Set(page, style, "general")
                    style.onPick("general", page)
                end
            end
        end
    end
    T.eq(DUI2:Get("Bags", "frameStyle.glowPx"), 16, "the part's own size, kept when it goes back to General")
    T.eq(DUI2:Get("general", "glowPx"), 8, "General's untouched")
end)

T.test("glow options: each row changes what is drawn", function()
    local DUI = stub.Load()
    local pg, g = generalPage(DUI)
    local rows = byKey(g.items)
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(200, 40); f:SetPoint("CENTER")
    local s = DUI.Style.Shell(f)
    local function set(k, v) DUI.Options.Set(pg, rows[k], v); stub.RunTimers() end
    set("glow", "neon")
    T.truthy(s.glow.wide.TOP:IsShown(), "Border glow")
    set("glowPx", 16)
    local _, _, _, _, y = s.glow.wide.TOP:GetPoint(2)
    T.near(y, DUI.Pixel.Px(s, 16), 1e-6, "Glow size")
    set("glowAlpha", 0.5)
    T.near(select(2, rgbOf(s.glow.wide.LEFT)), 0.5, 1e-6, "Glow strength")
    set("glowColor", "custom")
    set("glowCustom", { 0.1, 0.9, 0.2 })
    T.rgb(rgbOf(s.glow.wide.LEFT), { 0.1, 0.9, 0.2 }, "Glow color and Custom glow color")
    set("glowColor", "custom2")
    set("glowCustom2", { 0.9, 0.1, 0.3 })
    T.rgb(rgbOf(s.glow.wide.RIGHT), { 0.9, 0.1, 0.3 }, "Second glow color: the right end")
    set("glowBlend", "bright")
    T.eq(s.glow.wide.LEFT:GetBlendMode(), "ADD", "Glow blend")
    T.rgb(rgbOf(s.border.RIGHT), { 0.9, 0.1, 0.3 }, "the border is the light")
    set("glowLit", false)
    T.rgb(rgbOf(s.border.RIGHT), DUI.Style.BORDER, "Light the border, off: Daylight UI's own outline")
    T.rgb(rgbOf(s.glow.wide.RIGHT), { 0.9, 0.1, 0.3 }, "with the glow still lit around it")
    set("glowLit", true)
    T.rgb(rgbOf(s.border.RIGHT), { 0.9, 0.1, 0.3 }, "Light the border, on")
    T.falsy(s.shadow.TOP:IsShown())
    set("glowShadow", true)
    T.truthy(s.shadow.TOP:IsShown(), "Drop shadow under the glow")
    set("glowCore", 0.4)
    T.near(select(2, rgbOf(s.glow.core.TOP)), 0.4, 1e-6, "Neon core line")
    set("glowTight", 0.25)
    T.near(select(2, rgbOf(s.glow.tight.LEFT)), 0.25, 1e-6, "Neon edge light")
end)

T.test("glow options: each action bar's look card has its Border glow menu under Button shadow", function()
    local ABW = require("abworld")
    local DUI = stub.Load({ actionbars = true, before = function() ABW.world() end })
    local found, after
    for _, pg in DUI.Options.Pages() do
        if pg.scope == "ActionBars" then
            for _, g in ipairs(pg.groups or {}) do
                -- The look rows are found by their setting's name (they read
                -- and write the bar picked in Settings for).
                local function name(item) return item.key or (item.alsoKeys and item.alsoKeys[1]) end
                for i, item in ipairs(g.items or {}) do
                    if name(item) == "look.glowPart" then
                        found = item
                        T.eq(name(g.items[i - 1]), "look.shadow", "under Button shadow")
                        after = {}
                        for j = 1, 5 do after[j] = name(g.items[i + j]) end
                    end
                end
            end
        end
    end
    T.truthy(found, "the row")
    T.eq(found.label, "Border glow")
    T.deq(after, { "look.glowColor", "look.glowCustom", "look.glowCustom2", "look.glowPx", "look.glowAlpha" })
    T.falsy(found.disabled, "open whatever General's glow is")
    T.eq(found.get(), "general", "follows General until picked")
    found.set("neon")
    found.onPick("neon", nil)
    stub.RunTimers()
    T.eq(DUI:Get("ActionBars", "look.glowPart"), "neon", "All bars: written to the shared look")
end)

T.test("glow options: the Nameplates page has the plates' own Border glow menu", function()
    local DUI = stub.Load({ nameplates = true })
    local found = {}
    for _, pg in DUI.Options.Pages() do
        if pg.scope == "Nameplates" then
            for _, g in ipairs(pg.groups or {}) do
                for _, item in ipairs(g.items or {}) do
                    if type(item.key) == "string" and item.key:match("^plateGlow%.") then found[item.key] = item end
                end
            end
        end
    end
    for _, k in ipairs(PART) do T.truthy(found["plateGlow." .. k], k) end
    T.eq(found["plateGlow.glowPart"].label, "Border glow")
    T.eq(DUI:Get("Nameplates", "plateGlow.glowPart"), "general", "follows General until picked")
    T.falsy(found["plateGlow.glowPart"].disabled, "open whatever General's glow is")
end)

T.test("glow options: a profile that never picked one saves nothing new", function()
    local DUI = stub.Load({ module = true, nameplates = true })
    DUI.Profiles.AddPreset("DPS/Tank")
    DUI:Set("general", "softness", 0.5)
    stub.RunTimers()
    stub.FireEvent("PLAYER_LOGOUT")
    local p = DaylightUIDB.profileData[DUI.DB.DEFAULT]
    for _, k in ipairs(GLOW) do T.isnil(p.general[k], k) end
    local uf = p.modules and p.modules.UnitFrames
    local shell = uf and uf.target and uf.target.shell
    for _, k in ipairs(PART) do T.isnil(shell and shell[k], "the target's own border: " .. k) end
    T.isnil(uf and uf.target and uf.target.glowPower, "the target's power bar")
    T.isnil(uf and uf.target and uf.target.glowPortrait, "the target's portrait")
    local np = p.modules and p.modules.Nameplates
    T.isnil(np and np.plateGlow, "the plates' own")
end)

T.test("glow options: only a unit frame's body and portrait offer the unit's class or reaction", function()
    local DUI = stub.Load({ module = true, nameplates = true, actionbars = true })
    local with, without = {}, {}
    for _, pg in DUI.Options.Pages() do
        for _, g in ipairs(pg.groups or {}) do
            for _, item in ipairs(g.items or {}) do
                if type(item.key) == "string" and item.key:match("glowColor$") and type(item.values) == "table" then
                    local into = item.values.unit and with or without
                    into[pg.scope .. ":" .. item.key] = item
                end
            end
        end
    end
    for _, key in ipairs({ "UnitFrames:target.shell.glowColor", "UnitFrames:target.glowPortrait.glowColor",
                           "UnitFrames:player.shell.glowColor", "UnitFrames:raid.shell.glowColor" }) do
        local item = with[key]
        T.truthy(item, key .. " offers it")
        if item then
            T.eq(item.values.unit, "The unit's class or reaction")
            local listed = false
            for _, k in ipairs(item.order) do listed = listed or k == "unit" end
            T.truthy(listed, key .. ": in the menu's order")
        end
    end
    for _, key in ipairs({ "general:glowColor", "UnitFrames:personal.shell.glowColor", "UnitFrames:targetCastbar.shell.glowColor",
                           "UnitFrames:target.glowPower.glowColor", "UnitFrames:targetAuras.iconBorder.glowColor",
                           "Nameplates:plateGlow.glowColor" }) do
        T.truthy(without[key], key .. " is there, without it")
    end
    -- One menu's choice never leaks into another's (each builds its own table).
    T.falsy(without["general:glowColor"].values.unit)
end)
