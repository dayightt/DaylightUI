local stub = require("stub")

-- The palette: every built-in color a theme can replace (General `palette`),
-- written into the shared color tables so everything repaints with it.

local function settle()
    stub.RunTimers()
    stub.RunTimers()
end

local function near(a, b) return math.abs(a - b) < 0.002 end
local function sameColor(r, g, b, c) return near(r, c[1]) and near(g, c[2]) and near(b, c[3]) end
-- obj[method]()'s color is c (a call's values only all pass on as the last argument).
local function shows(obj, method, c)
    local r, g, b = obj[method](obj)
    return type(r) == "number" and sameColor(r, g, b, c)
end
local function is(t, c) return sameColor(t[1], t[2], t[3], c) end

local RED, GREEN, BLUE = { 0.9, 0.1, 0.1 }, { 0.1, 0.8, 0.2 }, { 0.2, 0.3, 0.9 }

T.test("palette: an untouched profile has every role at its built-in color", function()
    local DUI = stub.Load()
    settle()
    T.truthy(#DUI.Palette.List() > 20, "the roles are registered")
    T.eq(DUI.Style.BORDER[1], 0.024)
    T.eq(DUI.Style.INK.LABEL[1], 0.76)
    T.eq(DUI.Style.BACKGROUND[3], 0.090)
    for _, r in ipairs(DUI.Palette.List()) do
        T.truthy(DUI.Palette.Known(r.id), r.id)
    end
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("palette: shells take the border, band and background, shown and hidden ones", function()
    local DUI = stub.Load()
    settle()
    local shown = CreateFrame("Frame", nil, UIParent)
    shown:SetSize(100, 50)
    DUI.Style.Shell(shown, { window = true })
    local hidden = CreateFrame("Frame", nil, UIParent)
    hidden:SetSize(100, 50)
    DUI.Style.Shell(hidden, { window = true })
    hidden:Hide()
    DUI:Set("general", "palette", { border = RED, band = GREEN, background = BLUE })
    settle()
    hidden:Show()
    settle()
    for _, f in ipairs({ shown, hidden }) do
        local s = DUI.Style.GetShell(f)
        local _, tex = next(s.border)
        T.truthy(shows(tex, "GetVertexColor", RED), "the border")
        T.truthy(type(s.bg.__color) == "table" and is(s.bg.__color, BLUE), "the background (the fake game keeps SetColorTexture's color)")
    end
    T.truthy(sameColor(DUI.Style.BAND[1], DUI.Style.BAND[2], DUI.Style.BAND[3], GREEN), "the band table itself")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("palette: ink and meaning colors are roles, and aliases of them follow", function()
    local DUI = stub.Load()
    settle()
    for _, id in ipairs({ "ink.good", "ink.bad", "ink.warn", "ink.damage", "ink.label", "ink.text",
                          "reaction.hostile", "reaction.friendly", "cast.normal", "power.mana" }) do
        T.truthy(DUI.Palette.Known(id), id)
    end
    DUI:Set("general", "palette", { ["ink.text"] = RED, ["ink.good"] = GREEN, ["reaction.hostile"] = BLUE })
    settle()
    T.truthy(sameColor(DUI.Style.INK.TEXT[1], DUI.Style.INK.TEXT[2], DUI.Style.INK.TEXT[3], RED))
    local c = DUI.OptionsTheme.COLORS.text
    T.truthy(sameColor(c[1], c[2], c[3], RED), "the options window's text color is the same table")
    local fs = UIParent:CreateFontString()
    DUI.Style.InkText(fs, "GOOD")
    T.truthy(shows(fs, "GetTextColor", GREEN), "paint-time ink")
    T.truthy(is(DUI.Style.REACTION.hostile, BLUE))
    -- Back to Daylight's own.
    DUI:Set("general", "palette", {})
    settle()
    T.eq(DUI.Style.INK.TEXT[1], 0.949)
    T.eq(DUI.Style.INK.GOOD[2], 0.85)
end)

T.test("palette: an unknown role or a bad color is ignored, the rest applies", function()
    local DUI = stub.Load()
    settle()
    DUI:Set("general", "palette", { nope = RED, border = { 2, 0, 0 }, band = "red", ["ink.label"] = GREEN })
    settle()
    T.eq(DUI.Style.BORDER[1], 0.024, "out of range")
    T.eq(DUI.Style.BAND[1], 0.10, "not a color")
    T.truthy(sameColor(DUI.Style.INK.LABEL[1], DUI.Style.INK.LABEL[2], DUI.Style.INK.LABEL[3], GREEN))
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

T.test("palette: a color set once at creation through Palette.Paint follows a change", function()
    local DUI = stub.Load()
    settle()
    local fs = UIParent:CreateFontString()
    DUI.Palette.Paint(fs, "SetTextColor", DUI.Style.INK.LABEL)
    DUI:Set("general", "palette", { ["ink.label"] = RED })
    settle()
    T.truthy(shows(fs, "GetTextColor", RED))
end)

T.test("palette: in a fight nothing changes until it ends, then once", function()
    local DUI = stub.Load()
    settle()
    local changes = 0
    DUI.On("PaletteChanged", function() changes = changes + 1 end)
    stub.EnterCombat()
    DUI:Set("general", "palette", { border = RED })
    settle()
    T.eq(changes, 0)
    T.eq(DUI.Style.BORDER[1], 0.024)
    stub.LeaveCombat()
    settle()
    T.eq(changes, 1)
    T.truthy(near(DUI.Style.BORDER[1], 0.9))
end)

-- Between fights in a PvP match the client's aura buttons stay locked: a text on
-- one refuses every call, reading its color too.
T.test("palette: a text on a locked aura button waits for the lock, and takes no other text down with it", function()
    local DUI = stub.Load()
    settle()
    local f = CreateFrame("Frame", nil, UIParent)
    local texts = {}
    for i = 1, 6 do
        texts[i] = f:CreateFontString()
        DUI.Palette.Paint(texts[i], "SetTextColor", DUI.Style.INK.LABEL)
    end
    local read = texts[3].GetTextColor
    texts[3].GetTextColor = function(self)
        if DUI.Restricted() then error("calling 'GetTextColor' on bad self") end
        return read(self)
    end
    stub.SetRestriction("PvPMatch", true)
    DUI:Set("general", "palette", { ["ink.label"] = RED })
    settle()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
    stub.SetRestriction("PvPMatch", false)
    settle()
    for i = 1, 6 do T.truthy(shows(texts[i], "GetTextColor", RED), "text " .. i) end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("palette: a saved profile's palette is there from the first paint after a reload", function()
    local DUI = stub.Load()
    settle()
    DUI:Set("general", "palette", { background = BLUE })
    settle()
    local saved = _G.DaylightUIDB
    DUI = stub.Load({ before = function() _G.DaylightUIDB = saved end })
    T.truthy(sameColor(DUI.Style.BACKGROUND[1], DUI.Style.BACKGROUND[2], DUI.Style.BACKGROUND[3], BLUE),
        "before any repaint")
    T.eq(#stub.errors, 0, table.concat(stub.errors, "\n"))
end)

-- ---------------------------------------------------------------------
-- Live repaint: colors set when something was made
-- ---------------------------------------------------------------------

local MARK = { 0.123, 0.456, 0.789 }

-- Every role painted MARK.
local function everyRole(DUI)
    local pal = {}
    for _, r in ipairs(DUI.Palette.List()) do pal[r.id] = MARK end
    return pal
end

-- Each built-in role color, but white and black: a texture's own vertex color is
-- white, and plenty of art is tinted black on purpose.
local function builtins(DUI)
    local out = {}
    for _, r in ipairs(DUI.Palette.List()) do
        local c = r.color
        local plain = (c[1] == 1 and c[2] == 1 and c[3] == 1) or (c[1] == 0 and c[2] == 0 and c[3] == 0)
        -- The Daylight sweep's stops are drawn by the accent, not the palette; the
        -- options sections share some of them.
        for _, stop in ipairs(DUI.Style.SWEEP) do if sameColor(c[1], c[2], c[3], stop) then plain = true end end
        if not plain then out[#out + 1] = r end
    end
    return out
end

-- The shown regions under root still showing a built-in role color: { "<role> on <what>" }.
local function stale(DUI, root)
    local olds, found = builtins(DUI), {}
    local function check(obj, r, g, b, what)
        if type(r) ~= "number" or issecretvalue and issecretvalue(r) then return end
        for _, role in ipairs(olds) do
            if sameColor(r, g, b, role.color) then
                local p, key = obj:GetParent(), "?"
                if p then for k, v in pairs(p) do if v == obj then key = tostring(k) end end end
                local pp = p and p:GetParent()
                local pkey = "?"
                if pp then for k, v in pairs(pp) do if v == p then pkey = tostring(k) end end end
                local file = obj.GetTexture and tostring(obj:GetTexture()) or tostring(obj.GetText and obj:GetText())
                found[#found + 1] = role.id .. " on " .. what .. " " .. pkey .. "." .. key .. " " .. file
                return
            end
        end
    end
    local function walk(f)
        if not f:IsShown() then return end
        for _, reg in ipairs({ f:GetRegions() }) do
            -- Invisible pieces (a hover edge at rest) repaint when they light up.
            local c4 = rawget(reg, "__vertex") or rawget(reg, "__color")
            local seen = reg:GetAlpha() > 0 and not (c4 and c4[4] == 0)
            -- A color swatch shows a setting's own color, which may match a built-in one.
            local swatch = reg == f.fill and f.edge and f.Refresh
            -- A spec's name keeps the spec's own color (Fire's is the fire school's too).
            local specName = f.spec and reg == f.name
            if reg:IsShown() and seen and not swatch and not specName then
                if reg.GetTextColor and reg.GetText and reg:GetText() and reg:GetText() ~= "" then
                    local r, g, b = reg:GetTextColor()
                    check(reg, r, g, b, "text")
                elseif rawget(reg, "__color") then
                    local c = reg.__color
                    check(reg, c[1], c[2], c[3], "color texture")
                elseif rawget(reg, "__vertex") then
                    local c = reg.__vertex
                    check(reg, c[1], c[2], c[3], "texture")
                end
            end
        end
        for _, child in ipairs({ f:GetChildren() }) do walk(child) end
    end
    walk(root)
    return found
end

T.test("palette: the options window open during an apply repaints every color, without closing", function()
    local DUI = stub.Load()
    settle()
    DUI.OptionsPanel.Show("appearance")
    settle()
    local win = _G.DaylightUIOptions
    T.truthy(win and win:IsShown())
    DUI:Set("general", "palette", everyRole(DUI))
    settle()
    T.truthy(win:IsShown(), "still open")
    local left = stale(DUI, win)
    T.eq(#left, 0, table.concat(left, "\n", 1, math.min(#left, 40)))
end)

T.test("palette: every options page, every module on, repaints every color", function()
    local DUI = stub.Load({ module = true, actionbars = true, auctionhouse = true, bags = true, buffs = true, chat = true,
        infopanel = true, nameplates = true, procs = true, qol = true, quests = true, skins = true, tooltip = true })
    settle()
    local P = DUI.OptionsPanel
    -- Each page and, on a page with tabs, each tab in turn: a tab's cards are
    -- only made the first time it shows.
    local function everyTab(fn)
        for id in DUI.Options.Pages() do
            P.Show(id)
            settle()
            local pf = P.PageFrame()
            if pf and pf.tabs then
                for _, tab in ipairs(pf.tabs) do
                    P.SetTab(tab)
                    settle()
                    fn(id .. " (" .. tab .. ")")
                end
            else
                fn(id)
            end
        end
    end
    -- Every page and tab built first, with Daylight UI's own colors.
    local tabs = 0
    everyTab(function() tabs = tabs + 1 end)
    DUI:Set("general", "palette", everyRole(DUI))
    settle()
    local left, pages = {}, 0
    everyTab(function(where)
        pages = pages + 1
        for _, line in ipairs(stale(DUI, _G.DaylightUIOptions)) do left[#left + 1] = where .. ": " .. line end
    end)
    T.truthy(pages > 40, "every page and tab was walked")
    T.eq(#left, 0, table.concat(left, "\n", 1, math.min(#left, 60)))
    -- Not checking stub.errors: with every module at once the fake game lacks a
    -- few of the bags' and XP bar's game calls (their own tests load their worlds).
end)

