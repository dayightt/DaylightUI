-- Options window navigation: the rail down the window's left side. On top the
-- wordmark, the version, the Discord link, the bug report and search; then one
-- scrolling column of groups (Options.GROUPS) whose open group unfolds its
-- pages under it, plugins under their own heading; then Profiles, What's new
-- and Supporters pinned at the bottom, never scrolling; Unlock frames last.
-- Panel.lua decides what to show and calls nav.Layout(state). Clicks go to
-- the handlers from Nav.New.

local _, DUI = ...
local W, Theme = DUI.Widgets, DUI.OptionsTheme
local Style = DUI.Style
local SIZE, INK = Style.SIZE, Style.INK
local C = W.COLORS
local L = DUI.L
local T = DUI.Options.Text
local Options = DUI.Options
local M = DUI.Motion

local Nav = {}
DUI.OptionsNav = Nav

Nav.RAIL_W = 158            -- the rail's width, its 1 px edge included
Nav.ROW_W = Nav.RAIL_W - 1  -- rows stop at the edge line
-- Brazilian Portuguese words run long, so its rail grows and the labels keep
-- their ends instead of clipping. Only while Daylight UI's own text is ptBR
-- (picked on Home): a Brazilian client on Automatic still shows English, so
-- it keeps the narrow rail.
local function ptBRInUse() return DUI.LOCALE == "ptBR" and rawget(L, "Width") ~= nil end
function Nav.RailWidth() return ptBRInUse() and 208 or Nav.RAIL_W end
function Nav.RowWidth() return Nav.RailWidth() - 1 end
Nav.TOP = 16                -- space over the wordmark
Nav.WORDMARK = 16           -- the wordmark's text size
Nav.VERSION_Y = 36          -- the version line's top
Nav.VERSION_H = 14
Nav.SEARCH_Y = 60           -- the search box's top
Nav.SEARCH_H, Nav.SEARCH_SIDE = 26, 12
Nav.LIST_Y = 96             -- where the scrolling list starts
Nav.SIDE = 16               -- a row's words from its edges
Nav.GROUP_H = 28
Nav.PAGE_H = 24
Nav.PAGE_IN = 28            -- a page row's words from the rail's left edge
Nav.HEAD_H, Nav.HEAD_UNDER = 25, 5
Nav.BAR_W = 2               -- the pick bar on the rail's left edge
Nav.WASH = 0.04             -- the white wash on a picked or hovered row
Nav.DIAMOND, Nav.DIAMOND_GAP = 7, 8
Nav.DOT_IN = 16             -- a module dot's right edge from the row's
Nav.RIGHT_ROOM = 40         -- a row's words stop short of a dot, count or tag
-- Spaced capitals (headings, the plaque, More below, NEW) share one size, so
-- it is one line to change.
Nav.CAPS = 11
Nav.PINNED_PAD_TOP, Nav.PINNED_PAD_BOTTOM = 4, 6
Nav.BUTTON_H, Nav.BUTTON_SIDE, Nav.BUTTON_BOTTOM, Nav.BUTTON_GAP = 24, 12, 10, 6
Nav.BUG = 18
Nav.FADE_BELOW, Nav.FADE_ABOVE = 40, 36
Nav.FADE_SOLID = 0.62       -- the fade reaches the rail's fill this far in
Nav.HINT_BELOW_Y, Nav.HINT_ABOVE_Y = 4, 3
Nav.CHEVRON, Nav.CHEVRON_GAP = 6, 6
Nav.THUMB_W, Nav.THUMB_IN = 2, 2
Nav.WHEEL_STEP = 40

-- Profiles, What's new and Supporters: pinned under the list.
local PINNED = { profiles = true, plugins = true, news = true, supporters = true }
local WHITE = { 1, 1, 1 }
local WHITE8 = "Interface\\Buttons\\WHITE8X8"

-- ---------------------------------------------------------------------
-- What the rail lists
-- ---------------------------------------------------------------------

-- Pages named in Options.GROUPS, so a page left out of every list can be
-- found and listed where Options.GroupOf puts it.
local named
local function namedPages()
    if named then return named end
    named = {}
    for _, g in ipairs(Options.GROUPS) do
        for _, id in ipairs(g.pages) do named[id] = true end
    end
    return named
end

-- The module that made a page, from its id ("Chat.chat" -> Chat), when it is
-- one of Daylight UI's own addons.
local function moduleOf(pageId)
    local name = string.match(pageId, "^([^%.]+)%.")
    local Pages = DUI.InstallerPages
    return name and Pages and Pages.Module(name) and name or nil
end

-- Bags is switched by its own setting while it is loaded (it can stay loaded
-- and leave the game's bags alone); every other module by the AddOns list.
local OWN_SWITCH = { Bags = "enabled" }

-- "on", "off" (installed, switched off for this character, or set to be after
-- the next reload) or "missing". A module that is off loaded none of its
-- code, so this reads the AddOns list, never the module.
function Options.ModuleState(name)
    local Pages = DUI.InstallerPages
    local m = Pages and Pages.Module(name)
    if not m then return nil end
    local key = OWN_SWITCH[name]
    if key and DUI:GetModule(name) then return DUI:Get(name, key) == true and "on" or "off" end
    local on = Pages.EnabledFor(m.addon)
    if on == nil then on = DUI:GetModule(name) ~= nil end
    if on then return "on" end
    if DUI:GetModule(name) or Pages.AddonInstalled(m.addon) then return "off" end
    return "missing"
end
Nav.ModuleState = Options.ModuleState

local function applyModule(name, on)
    local Pages = DUI.InstallerPages
    local m = Pages.Module(name)
    local key = OWN_SWITCH[name]
    if key and DUI:GetModule(name) then
        DUI:Set(name, key, on)
    else
        local api, me = C_AddOns, Pages.Character()
        if not (api and api.EnableAddOn and api.DisableAddOn and me) then return false end
        if on then api.EnableAddOn(m.addon, me) else api.DisableAddOn(m.addon, me) end
    end
    return true
end

-- Turns a module on or off for this character: asks first, switches it once
-- no fight is on (the AddOns list can't change in one), then offers the
-- reload that applies it. No, or closing the question, changes nothing.
-- done() runs after the switch.
function Options.SetModule(name, on, done)
    local Pages = DUI.InstallerPages
    local m = Pages and Pages.Module(name)
    if not m then return end
    if InCombatLockdown() then
        DUI.AfterCombat(function() Options.SetModule(name, on, done) end, "module:" .. name)
        return
    end
    local label = T(m.label or name)
    W.Ask({ key = "module",
        text = string.format(on and L["Turn on %s for this character?"] or L["Turn off %s for this character?"], label),
        onYes = function()
            DUI.AfterCombat(function()
                if not applyModule(name, on) then return end
                if done then done() end
                DUI.EditMode.AskReload(string.format(L["%s needs a reload to take effect. Reload now?"], label))
            end, "module:" .. name)
        end })
end

-- Whether a group also lists pages that its own module doesn't switch.
local function hasOthers(pages, module)
    for _, id in ipairs(pages) do
        if moduleOf(id) ~= module then return true end
    end
    return false
end

-- Everything the rail lists right now: groups in order (each { key, label,
-- heading, pages, module, plugin }), the pinned ones, which entry each page
-- sits in, and the sections by id.
local function collect()
    local list, pinned, keyOf, sections = {}, {}, {}, {}
    local loose = {}
    for id, page in Options.Pages() do
        if not namedPages()[id] then loose[#loose + 1] = page end
    end
    for _, g in ipairs(Options.GROUPS) do
        local pages = {}
        for _, id in ipairs(g.pages) do
            -- Another addon's page by this id stays in that addon's section.
            local page = Options.GetPage(id)
            if page and not page.owner then pages[#pages + 1] = id end
        end
        for _, page in ipairs(loose) do
            if Options.GroupOf(page.id) == g then pages[#pages + 1] = page.id end
        end
        local mods = g.modules or {}
        local one = #mods == 1 and mods[1] or nil
        local e = { key = g.id, label = g.label, heading = g.heading, pages = pages, module = one,
            several = #mods > 1 and mods or nil, group = g }
        -- A group whose module is switched off keeps its row so it can be found.
        e.shown = #pages > 0 or (one ~= nil and Options.ModuleState(one) == "off")
        for _, id in ipairs(pages) do keyOf[id] = g.id end
        if PINNED[g.id] then pinned[#pinned + 1] = e else list[#list + 1] = e end
    end
    -- Plugins keep their own sections, listed after Daylight UI's groups.
    for _, s in ipairs(Options.Sections()) do
        sections[s.id] = s
        local pages = {}
        for _, p in ipairs(s.pages) do
            if not Options.GroupOf(p.id) then pages[#pages + 1] = p.id end
        end
        if #pages > 0 then
            local e = { key = s.id, label = s.label, pages = pages, plugin = true, shown = true,
                heading = #list > 0 and not list[#list].plugin and "Plugins" or nil }
            for _, id in ipairs(pages) do keyOf[id] = s.id end
            list[#list + 1] = e
        end
    end
    return list, pinned, keyOf, sections
end

-- The entry a page is listed in: a group id or a plugin's section id.
function Nav.KeyOf(pageId)
    local g = Options.GroupOf(pageId)
    if g then return g.id end
    local page = Options.GetPage(pageId)
    return page and page.section
end

-- The pages an entry lists right now, in order.
function Nav.PagesOf(key)
    local list, pinned = collect()
    for _, e in ipairs(list) do if e.key == key then return e.pages end end
    for _, e in ipairs(pinned) do if e.key == key then return e.pages end end
    return {}
end

-- The label an entry is shown under (English, translated when drawn).
function Nav.LabelOf(pageId)
    local g = Options.GroupOf(pageId)
    if g then return g.label end
    local page = Options.GetPage(pageId)
    local s = page and Options.Section(page.section)
    return s and s.label or ""
end

-- ---------------------------------------------------------------------
-- Rows
-- ---------------------------------------------------------------------

-- Pulses a texture or text between full alpha and Nav.PULSE_LOW. Stepped with
-- Motion.Tween rather than an alpha animation group, and only while the owner
-- is visible so a closed window runs nothing. Stop() returns it to full.
Nav.PULSE_LOW = 0.35
function Nav.Pulse(owner, tex)
    local p = { playing = false }
    local function set(a) tex:SetAlpha(a) end
    local function leg(from, to)
        p.resting = false
        M.Tween(tex, from, to, 2 * M.SLOW, set, function()
            -- With motion off a tween ends at once, inside this call, so the
            -- next leg would start the next one forever: rest at full instead.
            if p.playing and M.On() and owner:IsVisible() then
                leg(to, from)
            else
                p.resting = p.playing
                if not M.On() then set(1) end
            end
        end)
    end
    function p:Play()
        if self.playing then return end
        self.playing = true
        if M.On() and owner:IsVisible() then leg(1, Nav.PULSE_LOW) else self.resting = true end
    end
    function p:Stop()
        self.playing, self.resting = false, false
        M.Tween(tex, 1, 1, 0, set)   -- cancels a running leg
    end
    function p:IsPlaying() return self.playing end
    owner:HookScript("OnShow", function()
        if p.playing and p.resting and M.On() then leg(1, Nav.PULSE_LOW) end
    end)
    return p
end

local function setWash(b, v)
    b.washV = v
    W.Tint(b.wash, WHITE, Nav.WASH * v)
    b.wash:SetShown(v > 0)
end

-- The wash eases in its tint, never SetAlpha: in game a texture's SetAlpha
-- replaces its tint's alpha, which turned a faint wash solid white.
local function paintWash(b)
    local to = (b.on or b.hover) and 1 or 0
    if b.washTo == to then return end
    b.washTo = to
    if b:IsVisible() and M.On() then
        M.Tween(b.washKey, b.washV or 0, to, M.FAST, function(v) setWash(b, v) end)
    else
        M.Tween(b.washKey, to, to, 0)
        setWash(b, to)
    end
end

local function paintRow(b)
    local ink
    if b.on or b.open or b.hover then ink = INK.TITLE
    elseif b.off or b.empty then ink = INK.OFF
    else ink = INK.LABEL end
    M.InkTo(b.text, ink)
    paintWash(b)
    -- The pick bar stretches over from the row picked before.
    DUI.Win.Parts.PickWash(b, b.bar, b.on == true, b.key, nil, b.barSlot)
end

local function paintBar(bar)
    local a, z = Style.GRADIENT_SHAPE[1], Style.GRADIENT_SHAPE[2]
    if bar.SetGradient and CreateColor then
        bar:SetVertexColor(1, 1, 1, 1)
        Style.Gradient(bar, "VERTICAL", z[1], z[2], z[3], 1, a[1], a[2], a[3], 1)
    else
        W.Tint(bar, Style.GRADIENT_MID, 1)
    end
end

-- Whether a row's name is cut short at the end of its room.
local function nameCut(b)
    if b.text:IsTruncated() == true then return true end
    local full = b.text.GetUnboundedStringWidth and b.text:GetUnboundedStringWidth()
    if type(full) ~= "number" then full = b.text:GetStringWidth() end
    local room = Nav.RowWidth() - (b.textX or Nav.SIDE) - (b.textRight or Nav.SIDE)
    return type(full) == "number" and full > room + 0.5
end

-- The whole name in a tooltip while the mouse or the D-pad is on a row whose
-- name is cut; nothing for one that fits.
local function nameTip(b, on)
    if on and nameCut(b) then
        W.NameTip(b, b.text:GetText())
        b.tipOn = true
    elseif b.tipOn then
        b.tipOn = nil
        W.HideTooltip()
    end
end

-- A row of the rail: a group (height GROUP_H, words SIDE in) or one of the
-- open group's pages (PAGE_H, words PAGE_IN in). b.key is who it is.
local function row(nav, parent, key, height, textX)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(Nav.RowWidth(), height)
    b.key, b.nav = key, nav
    b.washKey = {}
    b.wash = b:CreateTexture(nil, "BACKGROUND")
    b.wash:SetTexture(WHITE8)
    b.wash:SetAllPoints(b)
    setWash(b, 0)
    -- The pick bar's own spot: the shared pick motion rests a texture on the
    -- whole of its home, so its home is this 2 px strip, not the row.
    b.barSlot = CreateFrame("Frame", nil, b)
    b.barSlot:SetWidth(Nav.BAR_W)
    b.barSlot:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.barSlot:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetTexture(WHITE8)
    b.bar:SetWidth(Nav.BAR_W)
    b.bar:SetPoint("TOPLEFT", b.barSlot, "TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMLEFT", b.barSlot, "BOTTOMLEFT", 0, 0)
    paintBar(b.bar)
    b.bar:Hide()
    b.text = W.Font(b, W.BODY, SIZE.body, INK.LABEL)
    b.textX = textX
    b.text:SetPoint("LEFT", b, "LEFT", textX, 0)
    b.text:SetPoint("RIGHT", b, "RIGHT", -Nav.SIDE, 0)
    -- Matches while searching.
    b.count = W.Font(b, W.BODY, SIZE.small, INK.OFF, "RIGHT")
    b.count:SetPoint("RIGHT", b, "RIGHT", -Nav.SIDE, 0)
    b:SetScript("OnEnter", function(self) self.hover = true; paintRow(self); nameTip(self, true) end)
    b:SetScript("OnLeave", function(self) self.hover = false; paintRow(self); nameTip(self, false) end)
    b.OnSmartNavDeselect = function()
        b.hover = b:IsMouseOver() == true
        paintRow(b)
        nameTip(b, false)
    end
    b:SetScript("OnHide", function(self)
        nameTip(self, false)
        self.hover = false
        M.Tween(self.washKey, 0, 0, 0)
        self.washTo = nil
        setWash(self, (self.on and 1) or 0)
    end)
    return b
end

-- The D-pad on a row lights it as the mouse does and keeps it in view; it
-- opens nothing, so moving up and down the list stays quick and calm. A opens.
-- Right goes into the page that shows.
local function padLight(nav, b)
    b.hover = true
    paintRow(b)
    nav.ScrollTo(b)
    DUI.OptionsPanel.PadAimList(b)
    nameTip(b, true)
end

-- A group's row. A click opens the group on the page last shown in it.
local function groupRow(nav, parent, e)
    local b = row(nav, parent, e.key, Nav.GROUP_H, Nav.SIDE)
    b:SetScript("OnClick", function() DUI.Sound.Play("click"); nav.on.Group(b.key) end)
    b.OnSmartNavSelect = function() padLight(nav, b) end
    -- A on a one-page group shows and enters its page; on a group of several
    -- it folds or unfolds, as a click does.
    b.OnSmartNavClick = function()
        if b.multi then
            DUI.Sound.Play("click")
            nav.on.Group(b.key)
            return
        end
        if not b.on then
            DUI.Sound.Play("click")
            nav.on.Group(b.key)
        end
        DUI.OptionsPanel.PadEnter()
    end
    if e.plugin then
        b.diamond = b:CreateTexture(nil, "ARTWORK")
        b.diamond:SetTexture(WHITE8)
        b.diamond:SetSize(Nav.DIAMOND, Nav.DIAMOND)
        b.diamond:SetRotation(math.pi / 4)
        b.diamond:SetPoint("LEFT", b, "LEFT", Nav.SIDE, 0)
        W.Tint(b.diamond, Theme.Section(e.key).color)
        b.textX = Nav.SIDE + Nav.DIAMOND + Nav.DIAMOND_GAP
        b.text:SetPoint("LEFT", b, "LEFT", b.textX, 0)
    end
    return b
end

local function pageRow(nav, parent, id)
    local b = row(nav, parent, id, Nav.PAGE_H, Nav.PAGE_IN)
    b.pageId, b.page = id, Options.GetPage(id)
    b:SetScript("OnClick", function() DUI.Sound.Play("click"); nav.on.Page(id) end)
    b.OnSmartNavSelect = function() padLight(nav, b) end
    -- A shows the page and goes into it.
    b.OnSmartNavClick = function()
        if DUI.OptionsPanel.Current() ~= id then
            DUI.Sound.Play("click")
            nav.on.Page(id)
        end
        DUI.OptionsPanel.PadEnter()
    end
    return b
end

-- A module's dot on a row. Its tooltip names the module, not the row: the dot
-- switches everything the module does.
local function setDot(b, name)
    if not name then
        if b.dot then b.dot.Set("missing") end
        return false
    end
    if not b.dot then
        b.dot = W.ModuleDot(b)
        b.dot:SetPoint("CENTER", b, "RIGHT", -(Nav.DOT_IN + W.DOT / 2), 0)
        local d = b.dot
        d.onClick = function(state) b.nav.on.Module(d.module, state ~= "on") end
    end
    b.dot.name = T(DUI.InstallerPages.Module(name).label or name)
    b.dot.module = name
    local state = Options.ModuleState(name)
    b.dot.Set(state)
    return state == "on" or state == "off", state
end

-- The words stop short of whatever sits at the row's right end; a count
-- sits left of a dot.
local function fitText(b, room)
    b.textRight = room and Nav.RIGHT_ROOM or Nav.SIDE
    b.text:SetPoint("RIGHT", b, "RIGHT", -b.textRight, 0)
    local dot = b.dot ~= nil and b.dot:IsShown()
    b.count:SetPoint("RIGHT", b, "RIGHT", dot and -(Nav.DOT_IN + W.DOT + Nav.BAR_W * 3) or -Nav.SIDE, 0)
end

-- "ON SCREEN", "WINDOWS", "PLUGINS": a small title over a run of groups.
local function heading(nav, name)
    local h = nav.headings[name]
    if h then return h end
    h = CreateFrame("Frame", nil, nav.railChild)
    h:SetSize(Nav.RowWidth(), Nav.HEAD_H)
    h.text = W.Font(h, W.BODY, Nav.CAPS, INK.OFF)
    h.text:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", Nav.SIDE, Nav.HEAD_UNDER)
    h.text:SetText(DUI.InstallerChrome.Spaced(T(name)))
    nav.headings[name] = h
    return h
end

-- ---------------------------------------------------------------------
-- Scrolling: the hints and keeping a row in view
-- ---------------------------------------------------------------------

-- A chevron of two 1 px lines, pointing down (or up).
local function chevron(parent, up)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(Nav.CHEVRON, Nav.CHEVRON / 2)
    for i, side in ipairs({ -1, 1 }) do
        local t = c:CreateTexture(nil, "OVERLAY")
        t:SetTexture(WHITE8)
        t:SetSize(1, math.floor(Nav.CHEVRON * 0.7 + 0.5))
        t:SetRotation((up and -side or side) * math.pi / 4)
        t:SetPoint("CENTER", c, "CENTER", side * Nav.CHEVRON / 4, 0)
        W.Tint(t, INK.OFF, 1)
        c[i] = t
    end
    return c
end

-- A fade over one end of the list, from clear to the rail's fill, with words
-- and a chevron saying there is more that way.
local function hint(nav, below)
    local f = CreateFrame("Frame", nil, nav.rail)
    f:SetSize(Nav.RowWidth(), below and Nav.FADE_BELOW or Nav.FADE_ABOVE)
    f:SetFrameLevel(nav.railScroll:GetFrameLevel() + 10)
    local h = f:GetHeight()
    local solid = math.floor(h * (1 - Nav.FADE_SOLID) + 0.5)
    local fade = f:CreateTexture(nil, "BACKGROUND")
    fade:SetTexture(WHITE8)
    fade:SetPoint("LEFT", f, "LEFT", 0, 0)
    fade:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    fade:SetHeight(h - solid)
    local fill = f:CreateTexture(nil, "BACKGROUND")
    fill:SetTexture(WHITE8)
    fill:SetPoint("LEFT", f, "LEFT", 0, 0)
    fill:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    fill:SetHeight(solid)
    local c = C.window
    if below then
        fill:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
        fade:SetPoint("BOTTOM", fill, "TOP", 0, 0)
    else
        fill:SetPoint("TOP", f, "TOP", 0, 0)
        fade:SetPoint("TOP", fill, "BOTTOM", 0, 0)
    end
    W.Tint(fill, c, 1)
    if fade.SetGradient and CreateColor then
        fade:SetVertexColor(1, 1, 1, 1)
        if below then
            Style.Gradient(fade, "VERTICAL", c[1], c[2], c[3], 1, c[1], c[2], c[3], 0)
        else
            Style.Gradient(fade, "VERTICAL", c[1], c[2], c[3], 0, c[1], c[2], c[3], 1)
        end
    else
        W.Tint(fade, c, 0.6)
    end
    f.text = W.Font(f, W.BODY, Nav.CAPS, INK.OFF, "CENTER")
    f.text:SetText(below and L["More below"] or L["More above"])
    local half = (Nav.CHEVRON + Nav.CHEVRON_GAP) / 2
    if below then
        f.text:SetPoint("BOTTOM", f, "BOTTOM", -half, Nav.HINT_BELOW_Y)
    else
        f.text:SetPoint("TOP", f, "TOP", -half, -Nav.HINT_ABOVE_Y)
    end
    f.chevron = chevron(f, not below)
    f.chevron:SetPoint("LEFT", f.text, "RIGHT", Nav.CHEVRON_GAP, 0)
    f:SetAlpha(0)
    f:Hide()
    return f
end

local function showHint(f, on)
    if f.want == on then return end
    f.want = on
    if on then M.AlphaTo(f, 1, M.FAST) else M.AlphaTo(f, 0, M.FAST, true) end
end

-- ---------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------

local function buildTop(nav, rail)
    -- The wordmark in words: DAYLIGHT in white, UI in the Daylight colors.
    local word = W.Font(rail, W.TITLE, Nav.WORDMARK, INK.TITLE)
    local name = "DAYLIGHT"
    word:SetText(name)
    word:SetPoint("TOPLEFT", rail, "TOPLEFT", Nav.SIDE, -Nav.TOP)
    local ui = W.Font(rail, W.TITLE, Nav.WORDMARK, INK.TITLE)
    ui:SetText(DUI.GradientText("UI"))
    ui:SetPoint("LEFT", word, "RIGHT", 1, 0)
    -- The name is a brand, the same in every language.
    word.english, ui.english = true, true
    nav.wordmark, nav.wordmarkUI = word, ui

    nav.version = W.Font(rail, W.BODY, SIZE.small, INK.OFF)
    nav.version:SetPoint("TOPLEFT", rail, "TOPLEFT", Nav.SIDE, -Nav.VERSION_Y)
    nav.version:SetHeight(Nav.VERSION_H)
    nav.version:SetText("v" .. tostring(DUI.VERSION))   -- kept short so the Discord link fits
    -- Discord link. The game can't open a browser, so a click shows the
    -- invite to copy.
    local discord = W.Link(rail, SIZE.small, { own = true })
    discord.SetLabel("·  " .. DUI.GradientText("Discord"))
    discord:SetHeight(Nav.VERSION_H + 2)
    discord:SetPoint("LEFT", nav.version, "RIGHT", 4, 0)
    discord:HookScript("OnEnter", function(self)
        W.Tooltip(self, L["DaylightUI Discord"], L["Click to copy the invite link."])
    end)
    discord:HookScript("OnLeave", W.HideTooltip)
    discord:SetScript("OnClick", function() nav.on.Discord() end)
    nav.discord = discord

    -- Report a bug, at the end of the version line.
    nav.bug = W.IconButton(rail, "ui-bug.png", L["Report a bug"], function() nav.on.Bug() end, Nav.BUG)
    nav.bug.icon:SetSize(Nav.BUG - 4, Nav.BUG - 4)
    nav.bug:SetPoint("RIGHT", rail, "TOPRIGHT", -Nav.SEARCH_SIDE, -(Nav.VERSION_Y + Nav.VERSION_H / 2))

    local box = W.Input(rail, { height = Nav.SEARCH_H, search = true, hint = SEARCH or L["Search"],
        onChange = function(text) nav.on.Search(text) end })
    box:SetPoint("TOPLEFT", rail, "TOPLEFT", Nav.SEARCH_SIDE, -Nav.SEARCH_Y)
    box:SetPoint("TOPRIGHT", rail, "TOPRIGHT", -Nav.SEARCH_SIDE, -Nav.SEARCH_Y)
    nav.searchBox = box
end

local function buildBottom(nav, rail)
    nav.unlock = W.Button(rail, L["Unlock frames"], Nav.BUTTON_H)
    nav.unlock:SetPoint("BOTTOMLEFT", rail, "BOTTOMLEFT", Nav.BUTTON_SIDE, Nav.BUTTON_BOTTOM)
    nav.unlock:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", -(Nav.BUTTON_SIDE + 1), Nav.BUTTON_BOTTOM)
    nav.unlock:SetScript("OnClick", function() nav.on.Unlock() end)

    -- Shown while the setup guide is unfinished (DB.Unsaved), because changes
    -- aren't saved until then. A click opens the guide.
    nav.setup = W.Button(rail, L["Finish setup"], Nav.BUTTON_H)
    nav.setup:SetPoint("BOTTOMLEFT", nav.unlock, "TOPLEFT", 0, Nav.BUTTON_GAP)
    nav.setup:SetPoint("BOTTOMRIGHT", nav.unlock, "TOPRIGHT", 0, Nav.BUTTON_GAP)
    nav.setup.SetActive(true)
    nav.setup:HookScript("OnEnter", function(self) DUI.Installer.UnsavedTip(self) end)
    nav.setup:HookScript("OnLeave", W.HideTooltip)
    nav.setup:SetScript("OnClick", function() DUI.Installer.OpenToSave() end)
    nav.setup:Hide()
    function nav.SyncSetup()
        local show = DUI.DB.Unsaved()
        if nav.setupOn == show then return end
        nav.setupOn = show
        if show then
            nav.setup:SetAlpha(1)
            nav.setup:Show()
        elseif nav.setup:IsShown() then
            M.AlphaTo(nav.setup, 0, M.FAST, true)
        end
        nav.Fit()
    end

    -- The pinned cluster sits on the buttons, with a line over it.
    local pinned = CreateFrame("Frame", nil, rail)
    pinned:SetWidth(Nav.RowWidth())
    pinned.line = pinned:CreateTexture(nil, "ARTWORK")
    pinned.line:SetTexture(WHITE8)
    pinned.line:SetHeight(1)
    pinned.line:SetPoint("TOPLEFT", pinned, "TOPLEFT", 0, 0)
    pinned.line:SetPoint("TOPRIGHT", pinned, "TOPRIGHT", 0, 0)
    W.Tint(pinned.line, C.line, C.line[4])
    nav.pinned = pinned
end

local function buildRail(nav, frame)
    local rail = CreateFrame("Frame", nil, frame)
    rail:SetWidth(Nav.RailWidth())
    rail.bg = rail:CreateTexture(nil, "BACKGROUND")
    rail.bg:SetAllPoints(rail)
    DUI.Palette.Paint(rail.bg, "SetColorTexture", C.window, 1)
    rail.edge = rail:CreateTexture(nil, "BORDER")
    rail.edge:SetTexture(WHITE8)
    rail.edge:SetWidth(1)
    rail.edge:SetPoint("TOPRIGHT", rail, "TOPRIGHT", 0, 0)
    rail.edge:SetPoint("BOTTOMRIGHT", rail, "BOTTOMRIGHT", 0, 0)
    W.Tint(rail.edge, C.line, C.line[4])
    nav.rail = rail
    buildTop(nav, rail)

    local sf = CreateFrame("ScrollFrame", nil, rail)
    sf:SetPoint("TOPLEFT", rail, "TOPLEFT", 0, -Nav.LIST_Y)
    sf:SetWidth(Nav.RowWidth())
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(Nav.RowWidth(), 1)
    sf:SetScrollChild(child)
    nav.railScroll, nav.railChild = sf, child
    -- The thumb rides just inside the rail's edge, no track.
    sf.bar = W.Scroll(sf, { x = -(Nav.THUMB_W + Nav.THUMB_IN - 1), parent = rail, step = Nav.WHEEL_STEP,
        width = Nav.THUMB_W, track = false, onScroll = function(v) nav.DrawHints(v) end })
    nav.moreBelow = hint(nav, true)
    nav.moreBelow:SetPoint("BOTTOMLEFT", sf, "BOTTOMLEFT", 0, 0)
    nav.moreAbove = hint(nav, false)
    nav.moreAbove:SetPoint("TOPLEFT", sf, "TOPLEFT", 0, 0)
    buildBottom(nav, rail)
end

-- Builds the rail on frame. on holds the handlers
-- { Group(key), Page(id), Module(name, on), Search(text), Unlock(), Discord(), Bug() }.
function Nav.New(frame, on)
    local nav = { on = on, groupButtons = {}, pageButtons = {}, headings = {}, railH = 0 }
    buildRail(nav, frame)

    local function bottomRoom()
        local h = Nav.BUTTON_BOTTOM + Nav.BUTTON_H + Nav.BUTTON_GAP + 2
        if nav.setupOn then h = h + Nav.BUTTON_H + Nav.BUTTON_GAP end
        return h
    end

    local function most()
        return math.max(0, (nav.railChild:GetHeight() or 0) - (nav.railScroll:GetHeight() or 0))
    end

    -- A hint at each end of the list that has more past it, scrolled to at.
    function nav.DrawHints(at)
        showHint(nav.moreBelow, at < most() - 0.5)
        showHint(nav.moreAbove, at > 0.5)
    end

    -- Keeps the scroll inside what the list holds now, then draws the hints.
    function nav.UpdateHints()
        local sf, max = nav.railScroll, most()
        local at = sf:GetVerticalScroll() or 0
        if at > max then
            sf.bar.Stop()
            sf:SetVerticalScroll(max)
            at = max
        end
        nav.DrawHints(at)
        sf.bar.Update()
    end

    -- Sizes the list to the room between search and the pinned cluster. The
    -- list's room is set, not only anchored, so the scroll knows it at once.
    function nav.Fit()
        local pinnedH = nav.pinned:GetHeight() or 0
        local under = bottomRoom()
        nav.pinned:ClearAllPoints()
        nav.pinned:SetPoint("BOTTOMLEFT", nav.rail, "BOTTOMLEFT", 0, under)
        local room = math.max(0, nav.railH - Nav.LIST_Y - pinnedH - under)
        nav.railScroll:SetHeight(room)
        nav.UpdateHints()
    end

    -- The rail's height inside the window's border.
    function nav.SetHeight(h)
        nav.railH = h
        nav.Fit()
    end

    -- Scrolls just enough to show b whole.
    function nav.ScrollTo(b, glide)
        local sf = nav.railScroll
        if not (b and b.railY) or b:GetParent() ~= nav.railChild then return end
        local room, at = sf:GetHeight() or 0, sf:GetVerticalScroll() or 0
        local top, h = b.railY, b:GetHeight()
        local to = at
        if top < at then to = top elseif top + h > at + room then to = top + h - room end
        if to ~= at then sf.bar.To(to, glide ~= false and sf:IsVisible()) end
    end

    -- Draws a row at y down its list.
    local function draw(b, y)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", b.layParent, "TOPLEFT", 0, -y)
        b.drawnY, b.drawnParent = y, b.layParent
    end

    -- Takes every row from where it is drawn to where Layout put it. Rows that
    -- stay glide, an unfolding group's pages slide out from under its row and
    -- fade in one after another, a folding group's slide back up and fade.
    -- listH: the list's height once everything lands.
    nav.moveKey = {}
    function nav.Move(listH)
        local Feel = DUI.Win.Feel
        local child = nav.railChild
        local animate = M.On() and nav.rail:IsVisible() and nav.laidOnce == true
        nav.laidOnce = true
        nav.moveToken = (nav.moveToken or 0) + 1
        M.Tween(nav.moveKey, 0, 0, 0)   -- ends a move still running
        local plan, entering = {}, 0
        for _, b in ipairs(nav.moves) do
            local it = { b = b, to = b.atY }
            local stays = b:IsShown() and b.drawnParent == b.layParent and b.drawnY ~= nil
            if stays and not b.entering then
                it.from = b.drawnY
            else
                entering = entering + 1
                it.fade, it.lead = true, Feel.STEP * math.min(entering - 1, Feel.STEPS)
                it.from = stays and b.drawnY or (b.owner and b.owner.atY) or b.atY
                b.entering = true
            end
            plan[#plan + 1] = it
        end
        for b in pairs(nav.leaving) do
            local o = b.owner
            local to = (o and o.used and o:IsShown() and o.layParent == b.layParent and o.atY) or b.drawnY or 0
            plan[#plan + 1] = { b = b, from = b.drawnY or to, to = to, out = true }
        end
        local function finish()
            for _, it in ipairs(plan) do
                local b = it.b
                if it.out then
                    if b.leaving then
                        b.leaving = nil
                        nav.leaving[b] = nil
                        b:Hide()
                        b:SetAlpha(1)
                    end
                elseif not b.leaving then
                    draw(b, it.to)
                    b.entering = nil
                    b:SetAlpha(1)
                end
            end
            child:SetHeight(listH)
            nav.UpdateHints()
        end
        local moving = false
        for _, it in ipairs(plan) do
            if it.fade or it.out or math.abs(it.from - it.to) > 0.5 then moving = true; break end
        end
        for _, it in ipairs(plan) do if not it.out then it.b:Show() end end
        if not (animate and moving) then
            finish()
            return
        end
        local dur = M.NORMAL
        local function step(t)
            local e = M.Out(math.min(1, t / dur))
            for _, it in ipairs(plan) do
                local b = it.b
                draw(b, it.from + (it.to - it.from) * e)
                if it.out then
                    b:SetAlpha(1 - math.min(1, t / M.FAST))
                elseif it.fade then
                    b:SetAlpha(math.max(0, math.min(1, (t - it.lead) / M.FAST)))
                end
            end
        end
        -- The list keeps room for the longer of before and after until the
        -- rows land; a scroll past the new end glides back up meanwhile.
        child:SetHeight(math.max(listH, child:GetHeight() or 0))
        step(0)
        local sf = nav.railScroll
        local max = math.max(0, listH - (sf:GetHeight() or 0))
        if (sf:GetVerticalScroll() or 0) > max then sf.bar.To(max, true) end
        -- Started next frame: the frame that opened a page also built it, and
        -- that long frame's time would otherwise end the move in one step.
        local token = nav.moveToken
        C_Timer.After(0, function()
            if token ~= nav.moveToken then return end
            M.Clock(nav.moveKey, dur, function(sec) step(sec) end, finish)
        end)
    end

    -- The row a page is picked on: its own, or its one-page group's.
    function nav.RowOf(pageId)
        local b = nav.pageButtons[pageId]
        if b and b:IsShown() and not b.leaving then return b end
        local key = nav.keyOf and nav.keyOf[pageId]
        return key and nav.groupButtons[key] or nil
    end

    -- The page rows of the group in view, top to bottom.
    function nav.OpenPages()
        return nav.openRows or {}
    end

    -- state = { page, pageCounts }: the page on show, and while searching the
    -- matches per page (nil otherwise).
    function nav.Layout(state)
        local list, pinned, keyOf, sections = collect()
        nav.keyOf = keyOf
        local curKey = keyOf[state.page]
        local counts = state.pageCounts
        local pageOn = {}
        nav.openRows = {}
        nav.moves, nav.leaving = {}, nav.leaving or {}

        -- Where a row goes now. owner: the group row a page row unfolds from.
        local function put(b, parent, y, owner)
            b.layParent, b.atY, b.owner = parent, y, owner
            b.railY = parent == nav.railChild and y or nil
            if b.leaving then
                b.leaving = nil
                nav.leaving[b] = nil
            end
            nav.moves[#nav.moves + 1] = b
        end
        -- A page row of a group that folded: it slides up into its group's
        -- row and fades, then hides.
        local function leave(b)
            b.leaving = true
            nav.leaving[b] = true
        end

        local function groupCount(e)
            if not counts then return nil end
            local n = 0
            for _, id in ipairs(e.pages) do n = n + (counts[id] or 0) end
            return n
        end

        local function fillGroup(e, parent)
            local b = nav.groupButtons[e.key]
            if not b then
                b = groupRow(nav, parent, e)
                nav.groupButtons[e.key] = b
            end
            b.text:SetText(T(e.label))
            local here = e.key == curKey
            -- A group of several pages folded by the player reads as picked itself.
            b.multi = #e.pages > 1
            b.open = here and b.multi and nav.folded ~= e.key
            b.on = here and not b.open
            local dotted, st = setDot(b, e.module)
            b.off = st == "off" and not hasOthers(e.pages, e.module)
            local n = groupCount(e)
            b.count:SetText(n and n > 0 and not b.open and tostring(n) or "")
            b.empty = n == 0
            -- What's new says NEW until its page is read.
            local page = e.pages[1] and Options.GetPage(e.pages[1])
            local section = page and sections[page.section]
            local news = section ~= nil and section.badge ~= nil and not b.on and section.badge() == true
            if news and not b.tag then
                b.tag = W.Font(b, W.BODY, Nav.CAPS, INK.LABEL, "RIGHT")
                b.tag:SetPoint("RIGHT", b, "RIGHT", -Nav.SIDE, 0)
                b.tag:SetText(L["NEW"])
                W.TextDaylight(b.tag)
                b.pulse = Nav.Pulse(b, b.tag)
            end
            if b.tag then
                local show = news and counts == nil
                b.tag:SetShown(show)
                if show then b.pulse:Play() else b.pulse:Stop() end
            end
            fitText(b, dotted or (b.tag and b.tag:IsShown()) or (n and n > 0))
            return b
        end

        local function fillPage(e, id, parent, y, owner)
            local b = nav.pageButtons[id]
            if not b then
                b = pageRow(nav, parent, id)
                nav.pageButtons[id] = b
            elseif b:GetParent() ~= parent then
                b:SetParent(parent)
            end
            b.text:SetText(T(Options.PageLabel(id) or id))
            b.on = id == state.page
            -- A group of several modules: each module's first page carries its dot.
            local mod = e.several and moduleOf(id) or nil
            local first = mod and tContains(e.several, mod) and not e.dotted[mod]
            if first then e.dotted[mod] = true end
            local dotted, st = setDot(b, first and mod or nil)
            b.off = st == "off"
            local n = counts and (counts[id] or 0)
            b.count:SetText(n and n > 0 and tostring(n) or "")
            b.empty = n == 0
            fitText(b, dotted or (n and n > 0))
            put(b, parent, y, owner)
            pageOn[id] = true
            nav.openRows[#nav.openRows + 1] = b
            return Nav.PAGE_H
        end

        local y, headed = 0, {}
        for _, h in pairs(nav.headings) do h.used = false end
        for _, b in pairs(nav.groupButtons) do b.used = false end
        local pendingHead
        for _, e in ipairs(list) do
            if e.heading then pendingHead = e.heading end
            if e.shown then
                if pendingHead and not headed[pendingHead] then
                    local h = heading(nav, pendingHead)
                    put(h, nav.railChild, y)
                    h.used = true
                    headed[pendingHead] = true
                    y = y + Nav.HEAD_H
                end
                pendingHead = nil
                local b = fillGroup(e, nav.railChild)
                b.used = true
                put(b, nav.railChild, y)
                y = y + Nav.GROUP_H
                if b.open then
                    e.dotted = {}
                    for _, id in ipairs(e.pages) do y = y + fillPage(e, id, nav.railChild, y, b) end
                end
            end
        end
        for _, h in pairs(nav.headings) do if not h.used then h:Hide() end end
        local listH = math.max(1, y)

        -- The pinned cluster: its rows, and the open one's pages, never scroll.
        local py = 1 + Nav.PINNED_PAD_TOP
        for _, e in ipairs(pinned) do
            if e.shown then
                local b = fillGroup(e, nav.pinned)
                b.used = true
                put(b, nav.pinned, py)
                py = py + Nav.GROUP_H
                if b.open then
                    e.dotted = {}
                    for _, id in ipairs(e.pages) do py = py + fillPage(e, id, nav.pinned, py, b) end
                end
            end
        end
        nav.pinned:SetHeight(py + Nav.PINNED_PAD_BOTTOM)

        -- Rows that went away fold into their group's row, the rest drop out.
        for id, b in pairs(nav.pageButtons) do
            if not pageOn[id] then
                b.on = false
                if b:IsShown() and not b.leaving then leave(b) elseif not b.leaving then b:Hide() end
            end
        end
        for _, b in pairs(nav.groupButtons) do
            if not b.used then
                b.on, b.open = false, false
                paintRow(b)
                b:Hide()
            end
        end
        for _, b in pairs(nav.groupButtons) do if b.used then paintRow(b) end end
        for id, b in pairs(nav.pageButtons) do paintRow(b) end

        local openKey = #nav.openRows > 0 and curKey or nil
        local unfolded = openKey ~= nil and openKey ~= nav.openKey
        nav.openKey = openKey
        nav.Move(listH)
        nav.Fit()
        -- A new page on show: its row comes into view; a group that just
        -- unfolded keeps its own row in view above its pages.
        if state.page ~= nav.laidPage then
            nav.laidPage = state.page
            nav.ScrollTo(nav.RowOf(state.page))
        end
        if unfolded then nav.ScrollTo(nav.groupButtons[openKey]) end
    end
    return nav
end
