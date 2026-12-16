-- The options window's rail and header: one column of groups (Options.GROUPS)
-- whose picked group unfolds its pages under it, Profiles, What's new and
-- Supporters pinned at the bottom, plugins under their own heading, module
-- dots, a list that scrolls with a hint, and a header made of the guide's
-- plaque, a large title, its rule and the X over the page's description and
-- its controls. Every way into a page (Panel.Show, JumpTo, /dui, the setup
-- guide, a plugin) must land on it with its group unfolded and picked.
local stub = require("stub")

local ALL = { "module", "actionbars", "buffs", "skins", "bags", "nameplates", "tooltip", "procs", "qol",
              "auctionhouse", "chat", "infopanel", "quests" }

-- The game's controller mode, as tests/test_options_groups.lua fakes it.
local function controller(on)
    _G.GamepadMode = { FrameControlsManager = { FrameShown = function() end, FrameHidden = function() end } }
    _G.InputUtil = { IsGamepadUIEnabled = function() return on end }
end

local function done()
    _G.GamepadMode, _G.InputUtil = nil, nil
    _G.IsControlKeyDown = nil
end

-- Every test clears the controller fake even when it fails, so the next file
-- in a plain run never starts in controller mode.
local function test(name, fn)
    T.test(name, function()
        local ok, err = pcall(fn)
        done()
        if not ok then error(err, 0) end
    end)
end

-- A plugin with one page, as tests/test_plugins.lua makes one.
local function barsModule()
    return { plugin = "MyPlugin", label = "Bars", defaults = { size = 4 },
        options = { pages = { { id = "main", label = "Bars", desc = "The plugin's bars.",
            groups = { { label = "Size", items = { { type = "slider", key = "size", label = "Bar size",
                min = 1, max = 10, step = 1, desc = "How big the bars are." } } } } } } } }
end

-- The core and the modules asked for (every one by default), logged in.
-- opts.pad: controller mode on. opts.plugin: a plugin with a page.
-- opts.only: these modules only. opts.without: every module but these.
-- opts.locale: a function given the translation table (tests/test_options_pieces.lua).
local function load(opts)
    opts = opts or {}
    local spec = { login = false, locale = opts.locale, before = function() controller(opts.pad == true) end }
    local skip = {}
    for _, name in ipairs(opts.without or {}) do skip[name] = true end
    for _, name in ipairs(opts.only or ALL) do
        if not skip[name] then spec[name] = true end
    end
    local DUI = stub.Load(spec)
    -- The game says a loaded addon is loaded; the fake game's load leaves
    -- the modules out of that list, so mark the ones that loaded.
    for _, m in ipairs(DUI.InstallerPages.MODULES) do
        if DUI:GetModule(m.name) then stub.loadedAddOns[m.addon] = true end
    end
    if opts.plugin then
        DaylightUI:RegisterPlugin("MyPlugin", { title = "My Plugin", author = "Ann", needs = { 1, 0 },
            icon = "Interface\\AddOns\\MyPlugin\\icon.png", color = "66cc99", short = "Mine" })
        DaylightUI:RegisterModule("MyBars", barsModule())
    end
    stub.FireEvent("PLAYER_LOGIN")
    DUI.Fade.SkipIntro()
    stub.RunTimers()
    return DUI, DUI.OptionsPanel
end

local function settle(DUI)
    stub.RunTimers()
    for _ = 1, 80 do
        local d = DUI.Motion.Driver()
        if not d then return end
        stub.RunOnUpdate(d, 0.05)
    end
end

-- The new rail must exist before anything else here means anything.
local function rail(P)
    T.eq(type(P.GroupButton), "function", "the rail has a row per group (Panel.GroupButton(groupId))")
    local nav = P.Nav()
    T.truthy(type(nav.groupButtons) == "table", "nav.groupButtons, the group rows by group id")
    T.truthy(type(nav.pageButtons) == "table", "nav.pageButtons, the unfolded page rows by page id")
    T.truthy(nav.railScroll and nav.railChild, "the groups sit in a scrolling list (nav.railScroll, nav.railChild)")
    T.truthy(nav.pinned, "Profiles, What's new and Supporters sit in a pinned cluster (nav.pinned)")
    return nav
end

local function shown(f) return f ~= nil and f:IsVisible() == true end

-- On screen for a player: shown, under a shown parent, not faded out.
local function seenNow(f) return shown(f) and (f:GetAlpha() or 1) > 0.01 end

local function isUnder(f, a)
    local p = f
    while p do
        if p == a then return true end
        p = p:GetParent()
    end
    return false
end

local function fontSize(fs) return fs and fs.__font and fs.__font[2] end

-- A texture's tint, or the first end of its gradient.
local function tintOf(tex)
    if tex.__gradient then
        local a = tex.__gradient[2]
        return { a.r, a.g, a.b, a.a }
    end
    return tex.__vertex or tex.__color or { 1, 1, 1, 1 }
end

local function washAlpha(tex)
    local c = tex.__vertex or tex.__color
    return c and c[4]
end

-- Where an anchor point sits on a frame, from its top or its left edge.
local function vOff(point, h)
    point = point or "TOPLEFT"
    if point:find("TOP") then return 0 elseif point:find("BOTTOM") then return -h end
    return -h / 2
end
local function hOff(point, w)
    point = point or "TOPLEFT"
    if point:find("LEFT") then return 0 elseif point:find("RIGHT") then return w end
    return w / 2
end

-- The point of f to follow: the first one, or for a horizontal reading the
-- first one on f's left side (a text anchored LEFT and RIGHT).
local function pointOf(f, side)
    if side then
        for i = 1, f:GetNumPoints() do
            local p, rel, rp, x, y = f:GetPoint(i)
            if p and p:find(side) then return p, rel, rp, x, y end
        end
    end
    return f:GetPoint(1)
end

-- f's top edge in px from root's top (0 at the top, negative below), following
-- f's anchors up to root. The fake game lays nothing out, so this reads the
-- anchors the window set. nil when f doesn't hang off root.
local function topIn(f, root)
    local y, cur = 0, f
    for _ = 1, 40 do
        if cur == root then return y end
        local p, rel, rp, _, oy = pointOf(cur)
        if not p then return nil end
        if type(rel) == "string" then rel = _G[rel] end
        rel = rel or cur:GetParent()
        if not rel then return nil end
        y = y + vOff(rp, rel:GetHeight()) + (oy or 0) - vOff(p, cur:GetHeight())
        cur = rel
    end
end

-- f's left edge in px from root's left, the same way.
local function leftIn(f, root)
    local x, cur, side = 0, f, "LEFT"
    for _ = 1, 40 do
        if cur == root then return x end
        local p, rel, rp, ox = pointOf(cur, side)
        side = nil
        if not p then return nil end
        if type(rel) == "string" then rel = _G[rel] end
        rel = rel or cur:GetParent()
        if not rel then return nil end
        x = x + hOff(rp, rel:GetWidth()) + (ox or 0) - hOff(p, cur:GetWidth())
        cur = rel
    end
end

local function groupOf(DUI, gid)
    for _, g in ipairs(DUI.Options.GROUPS or {}) do
        if g.id == gid then return g end
    end
end

-- A group's pages a player sees listed, in the group's order.
local function listed(DUI, gid)
    local out = {}
    local g = groupOf(DUI, gid)
    for _, id in ipairs(g and g.pages or {}) do
        local page = DUI.Options.GetPage(id)
        -- A page's hidden rule reads its settings through a getter, as the registry calls it.
        if page and not (page.hidden and page.hidden(DUI.Options.Getter(page)) == true) then out[#out + 1] = id end
    end
    return out
end

-- Every shown row and heading of the scrolling list, top to bottom.
-- Each entry: { key = group id, page id or heading name, b = the frame, y }.
local function listRows(P, withHeadings)
    local nav = P.Nav()
    local out = {}
    local function add(key, b, heading)
        if shown(b) and isUnder(b, nav.railChild) then
            local y = topIn(b, nav.railChild)
            T.truthy(y ~= nil, tostring(key) .. " is placed in the rail's list")
            out[#out + 1] = { key = key, b = b, y = y, heading = heading }
        end
    end
    for gid, b in pairs(nav.groupButtons) do add(gid, b) end
    for pid, b in pairs(nav.pageButtons) do add(pid, b) end
    if withHeadings then
        for name, h in pairs(nav.headings or {}) do add(name, h, true) end
    end
    table.sort(out, function(a, b) return a.y > b.y end)
    return out
end

local function keys(rows)
    local out = {}
    for i, r in ipairs(rows) do out[i] = r.key end
    return table.concat(out, ", ")
end

local function shownPageRows(P)
    local n = 0
    for _, b in pairs(P.Nav().pageButtons) do
        if shown(b) then n = n + 1 end
    end
    return n
end

local function dotShown(b) return b ~= nil and b.dot ~= nil and b.dot:IsShown() == true end

-- Lines our tooltip shows while fn runs, through a stand-in GameTooltip.
local function tipLines(fn)
    local lines, shown, saved = {}, false, rawget(_G, "GameTooltip")
    _G.GameTooltip = {
        SetOwner = function() end, Show = function() shown = true end, Hide = function() shown = false end,
        AddLine = function(_, text) lines[#lines + 1] = text end, AddDoubleLine = function() end,
        IsShown = function() return shown end, IsOwned = function() return false end,
        ClearLines = function() lines = {} end, NumLines = function() return #lines end,
    }
    local ok, err = pcall(fn)
    _G.GameTooltip = saved
    if not ok then error(err, 0) end
    return shown and lines or {}
end

-- The middle of a row's module dot, in px from the row's right edge and from
-- the row's middle (0, 0 = centered on the row's right edge).
local function dotCenter(d, row)
    local x, y = leftIn(d, row), topIn(d, row)
    if not (x and y) then return nil end
    return x + d:GetWidth() / 2 - row:GetWidth(), y - d:GetHeight() / 2 + row:GetHeight() / 2
end

-- Escape as the game does it: hides the motion kit's stand-in.
local function escape(P)
    for _, n in ipairs(UISpecialFrames) do
        local fr = _G[n]
        if fr and fr:IsShown() then fr:Hide() end
    end
end

-- The page with the most tabs, counted from its cards' tab names.
local function mostTabs(DUI)
    local best, most = nil, 0
    for id, page in DUI.Options.Pages() do
        local seen, n = {}, 0
        for _, g in ipairs(page.groups or {}) do
            if g.tab and not seen[g.tab] then seen[g.tab] = true; n = n + 1 end
        end
        if n > most or (n == most and best and id < best) then best, most = id, n end
    end
    return best, most
end

local function hasTabs(page)
    for _, g in ipairs(page.groups or {}) do
        if g.tab then return true end
    end
    return false
end

local function scrollToEnd(DUI, sf)
    for _ = 1, 80 do sf:GetScript("OnMouseWheel")(sf, -1) end
    settle(DUI)
end

-- The lowest row of the list sits inside the list's room once scrolled.
local function lastRowInView(P, msg)
    local nav = P.Nav()
    local rows = listRows(P)
    local last = rows[#rows]
    T.truthy(last, "the list has rows")
    local room, at = nav.railScroll:GetHeight(), nav.railScroll:GetVerticalScroll()
    local top = -last.y
    T.truthy(top >= at - 0.5 and top + last.b:GetHeight() <= at + room + 0.5,
        (msg or "") .. ": the last row (" .. last.key .. ") is in view: top " .. top .. ", height "
            .. last.b:GetHeight() .. ", scrolled " .. at .. ", room " .. room)
    return last
end

-- ---------------------------------------------------------------------
-- The groups, their headings and the pinned cluster
-- ---------------------------------------------------------------------

test("the rail lists the groups in order under their headings, with Profiles, What's new and Supporters pinned at the bottom", function()
    local DUI, P = load()
    local Tx, Spaced = DUI.Options.Text, DUI.InstallerChrome.Spaced
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    T.eq(keys(listRows(P, true)), "home, look, On screen, unitframes, actionbars, nameplates, alerts, info, quests, "
        .. "chat, tooltips, Windows, bags, windows, automations", "the list, top to bottom")
    for _, gid in ipairs({ "home", "look", "unitframes", "info", "tooltips", "bags", "automations" }) do
        local b = P.GroupButton(gid)
        T.eq(b.text:GetText(), Tx(groupOf(DUI, gid).label), gid .. "'s name")
        T.eq(b:GetObjectType(), "Button", gid .. " is clickable")
    end
    for _, name in ipairs({ "On screen", "Windows" }) do
        local h = nav.headings[name]
        T.eq(stub.Text(h.text), Spaced(Tx(name)), name .. " in spaced capitals")
        T.falsy(h:IsMouseEnabled(), name .. " is a heading, not a button")
    end
    T.falsy(shown(P.GroupButton("controller")), "no Controller group for a mouse player")
    T.truthy(nav.headings.Plugins == nil or not nav.headings.Plugins:IsShown(), "no Plugins heading without a plugin")

    local pinned = {}
    for _, gid in ipairs({ "profiles", "news", "supporters" }) do
        local b = P.GroupButton(gid)
        T.truthy(shown(b), gid .. " shows")
        T.truthy(isUnder(b, nav.pinned), gid .. " sits in the pinned cluster")
        T.falsy(isUnder(b, nav.railScroll), gid .. " never scrolls with the groups")
        T.eq(b.text:GetText(), Tx(groupOf(DUI, gid).label), gid .. "'s name")
        pinned[#pinned + 1] = topIn(b, nav.pinned)
    end
    T.truthy(pinned[1] > pinned[2] and pinned[2] > pinned[3], "Profiles, then What's new, then Supporters")
    local onBottom = false
    for i = 1, nav.pinned:GetNumPoints() do
        local _, rel, rp = nav.pinned:GetPoint(i)
        if rel == nav.rail and rp and rp:find("BOTTOM") then onBottom = true end
    end
    T.truthy(onBottom, "the cluster hangs off the rail's bottom")
end)

test("clicking a group opens its first page and unfolds its pages under it; another group folds them away", function()
    local DUI, P = load()
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    local uf = P.GroupButton("unitframes")
    uf:Click()
    settle(DUI)
    local pages = listed(DUI, "unitframes")
    T.truthy(#pages > 20, "Unit frames lists its pages (" .. #pages .. ")")
    T.eq(P.Current(), pages[1], "a group opens on its first page")
    T.truthy(uf.open, "the group is open")
    local last = topIn(uf, nav.railChild)
    for _, id in ipairs(pages) do
        local b = P.PageButton(id)
        T.truthy(shown(b), id .. " unfolds under the group")
        local y = topIn(b, nav.railChild)
        T.truthy(y and y < last, id .. " sits under the one before")
        last = y
    end
    T.truthy(topIn(P.GroupButton("actionbars"), nav.railChild) < last, "the next group moves down under the pages")

    P.PageButton("UnitFrames.raid"):Click()
    settle(DUI)
    T.eq(P.Current(), "UnitFrames.raid", "a page row opens its page")
    T.truthy(uf.open, "its group stays open")

    P.GroupButton("nameplates"):Click()
    settle(DUI)
    T.eq(P.Current(), listed(DUI, "nameplates")[1], "the other group opens on its first page")
    for _, id in ipairs(pages) do
        T.falsy(shown(P.PageButton(id)), id .. " folded away")
    end
    T.falsy(uf.open, "Unit frames closed")
    local open = 0
    for _, b in pairs(nav.groupButtons) do
        if shown(b) and (b.open or b.on) then open = open + 1 end
    end
    T.eq(open, 1, "one group open at a time")
end)

test("a group with one page unfolds nothing: its own row is the picked one", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    rail(P)
    for _, case in ipairs({ { "chat", "Chat.chat" }, { "tooltips", "Tooltip.tooltip" }, { "home", "home" },
                            { "supporters", "donators" } }) do
        local b = P.GroupButton(case[1])
        b:Click()
        settle(DUI)
        T.eq(P.Current(), case[2], case[1] .. " opens its page")
        T.truthy(b.on, case[1] .. "'s own row is picked")
        T.eq(shownPageRows(P), 0, case[1] .. ": no page rows unfold")
    end
end)

test("the unfolded rows show each page under the name it is listed as", function()
    local DUI, P = load()
    local O, Tx = DUI.Options, DUI.Options.Text
    P.Show("UnitFrames.colors")
    settle(DUI)
    rail(P)
    for _, id in ipairs(listed(DUI, "unitframes")) do
        T.eq(P.PageButton(id).text:GetText(), Tx(O.PageLabel(id)), id .. "'s row")
    end
    T.eq(P.PageButton("UnitFrames.colors").text:GetText(), "Shared look")
    P.Show("InfoPanel.panel")
    settle(DUI)
    T.eq(P.PageButton("InfoPanel.panel").text:GetText(), "Info panel")
    P.Show("Procs.general")
    settle(DUI)
    T.eq(P.PageButton("Procs.general").text:GetText(), "Every alert")
end)

test("the picked page and its group look picked; a group at rest is tan and lights under the mouse", function()
    local DUI, P = load()
    local INK = DUI.Style.INK
    P.Show("InfoPanel.map")
    settle(DUI)
    rail(P)
    local g = P.GroupButton("info")
    T.truthy(g.open and not g.on, "the group of the page on show is open, not itself picked")
    T.rgb(g.text.__textColor, INK.TITLE, "an open group reads white")
    T.falsy(shown(g.wash), "an open group has no wash")
    T.falsy(shown(g.bar), "nor the pick bar")
    local pb = P.PageButton("InfoPanel.map")
    T.truthy(pb.on, "the page row is picked")
    T.rgb(pb.text.__textColor, INK.TITLE, "picked: white")
    T.truthy(shown(pb.wash), "picked: the wash")
    T.near(washAlpha(pb.wash), 0.04, 0.006, "a 4% white wash")
    T.truthy(shown(pb.bar), "picked: the Daylight bar on the rail's edge")
    local other = P.PageButton("InfoPanel.xp")
    T.rgb(other.text.__textColor, INK.LABEL, "another page row at rest: tan")
    T.falsy(shown(other.wash))
    local rest = P.GroupButton("quests")
    T.rgb(rest.text.__textColor, INK.LABEL, "a group at rest: tan")
    T.falsy(shown(rest.wash))
    rest:GetScript("OnEnter")(rest)
    settle(DUI)
    T.rgb(rest.text.__textColor, INK.TITLE, "under the mouse: white")
    T.truthy(shown(rest.wash), "with the wash")
    rest:GetScript("OnLeave")(rest)
    settle(DUI)
    T.rgb(rest.text.__textColor, INK.LABEL, "tan again")

    P.Show("Chat.chat")
    settle(DUI)
    local chat = P.GroupButton("chat")
    T.truthy(chat.on, "a one-page group picked itself")
    T.rgb(chat.text.__textColor, INK.TITLE)
    T.truthy(shown(chat.wash) and shown(chat.bar), "with the wash and the bar")
    T.rgb(g.text.__textColor, INK.LABEL, "the group left behind rests")
    T.falsy(g.open)
end)

test("a plugin's section lists after Daylight UI's groups under Plugins, with a diamond in its color", function()
    local DUI, P = load({ plugin = true })
    local Tx, Spaced = DUI.Options.Text, DUI.InstallerChrome.Spaced
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    local head = nav.headings and nav.headings.Plugins
    T.truthy(shown(head), "the Plugins heading")
    T.eq(stub.Text(head.text), Spaced(Tx("Plugins")))
    local sections = DUI.Options.Sections()
    local section = sections[#sections]
    T.eq(section.id, "plugin:MyPlugin")
    local b = P.GroupButton("plugin:MyPlugin")
    T.truthy(shown(b), "the plugin's row")
    T.eq(b.text:GetText(), Tx(section.label), "its name")
    local rows = listRows(P, true)
    T.eq(rows[#rows].key, "plugin:MyPlugin", "last in the list")
    T.eq(rows[#rows - 1].key, "Plugins", "right under its heading")
    T.eq(rows[#rows - 2].key, "automations", "after Daylight UI's groups")
    T.truthy(shown(b.diamond), "a diamond before its name")
    T.eq(b.diamond:GetWidth(), 7, "7 px")
    T.rgb(tintOf(b.diamond), DUI.OptionsTheme.Section("plugin:MyPlugin").color, "in the plugin's own color")
    b:Click()
    settle(DUI)
    T.eq(P.Current(), "MyBars.main", "opens its page")
    T.truthy(b.on, "and is picked")
    T.eq(shownPageRows(P), 0, "one page: nothing unfolds")
    T.eq(stub.Text(P.Header().plaque.text), Spaced(Tx(section.label)), "the plaque names the plugin")
end)

test("What's new in the pinned cluster says NEW until its page is opened", function()
    local DUI, P = load()
    DUI.DB.Root().notesSeen = "0.0.1"
    P.Show("home")
    settle(DUI)
    rail(P)
    local news = P.GroupButton("news")
    T.truthy(shown(news.tag), "NEW on the row")
    T.eq(stub.Text(news.tag), DUI.Options.Text("NEW"))
    news:Click()
    settle(DUI)
    T.eq(P.Current(), "patchnotes")
    T.truthy(news.on, "picked")
    T.falsy(shown(news.tag), "read: no NEW")
end)

-- ---------------------------------------------------------------------
-- Module dots (showing the state only; switching is its own step)
-- ---------------------------------------------------------------------

-- A new character opens the setup guide at login, and while it is open every
-- reload question waits for it (Installer.HoldReload). These tests are about
-- the window, so the guide is put away.
local function noGuide(DUI)
    local g = DUI.InstallerUI.Frame()
    if g then g:Hide() end
end

test("a module's dot sits on its group's row, or on each module's first page in a group of several; Daylight UI's own groups have none", function()
    local DUI, P = load()
    P.Show("InfoPanel.map")
    settle(DUI)
    rail(P)
    for _, gid in ipairs({ "unitframes", "nameplates", "chat", "tooltips", "bags", "automations", "info", "quests" }) do
        local b = P.GroupButton(gid)
        T.truthy(dotShown(b), gid .. " has a dot")
        T.eq(b.dot.state, "on", gid .. "'s module is on")
        local x, y = dotCenter(b.dot, b)
        T.truthy(x, gid .. "'s dot hangs off its row")
        T.near(x, -(16 + 3.5), 0.6, gid .. ": the dot's right edge 16 px in")
        T.near(y, 0, 0.6, gid .. ": centered on its row")
    end
    for _, gid in ipairs({ "home", "look", "alerts", "profiles", "news", "supporters" }) do
        T.falsy(dotShown(P.GroupButton(gid)), gid .. ": no dot on the group row")
    end
    -- Minimap and Loot feed have switches of their own: a dot there would read
    -- as theirs while it turns off all of Info Panel or Quality of Life.
    for _, id in ipairs({ "InfoPanel.map", "QoL.loot", "InfoPanel.panel", "InfoPanel.xp", "QoL.zone", "QoL.flight" }) do
        T.falsy(dotShown(P.PageButton(id)), id .. ": no dot")
    end
    P.Show("Buffs.buffs")
    settle(DUI)
    for _, id in ipairs({ "Buffs.buffs", "Procs.alerts" }) do
        local b = P.PageButton(id)
        T.truthy(dotShown(b), id .. ": a module's first page carries its dot")
        T.eq(b.dot.state, "on")
        local x, y = dotCenter(b.dot, b)
        T.near(x, -(16 + 3.5), 0.6, id .. ": 16 px in")
        T.near(y, 0, 0.6, id .. ": centered on the 24 px row")
    end
    for _, id in ipairs({ "Buffs.debuffs", "Procs.general", "combattext", "damage" }) do
        T.falsy(dotShown(P.PageButton(id)), id .. ": no dot")
    end
end)

test("a module switched off for this character in the AddOns list keeps its group in the rail, dimmed, its dot a ring", function()
    local DUI, P = load({ without = { "chat" } })
    stub.installedAddOns["DaylightUI_Chat"] = true
    C_AddOns.DisableAddOn("DaylightUI_Chat", UnitGUID("player"))
    P.Show("home")
    settle(DUI)
    rail(P)
    local b = P.GroupButton("chat")
    T.truthy(shown(b), "Chat still listed")
    T.truthy(dotShown(b), "with its dot")
    T.eq(b.dot.state, "off", "off")
    T.rgb(b.text.__textColor, DUI.Style.INK.OFF, "its name dimmed")
    T.eq(P.GroupButton("tooltips").dot.state, "on", "a module left on stays on")
end)

test("every module has one dot in the rail, and its tooltip names the module the click switches", function()
    controller(true)
    local DUI, P = load()
    noGuide(DUI)
    local W, L = DUI.Widgets, DUI.L
    local seen = {}
    local function check(b, where)
        if not (shown(b) and dotShown(b)) then return end
        local d = b.dot
        if seen[d.module] == b then return end
        T.eq(seen[d.module], nil, d.module .. " has a second dot: " .. where)
        seen[d.module] = b
        local name = DUI.Options.Text(DUI.InstallerPages.Module(d.module).label)
        local lines = tipLines(function() d:GetScript("OnEnter")(d) end)
        d:GetScript("OnLeave")(d)
        T.eq(lines[1], string.format(L["%s is on"], name), where)
        d:Click()
        T.eq(W.Asking().text, string.format(L["Turn off %s for this character?"], name), where)
        W.Answer(false)
    end
    for _, g in ipairs(DUI.Options.GROUPS) do
        local first
        for _, id in ipairs(g.pages) do
            if DUI.Options.GetPage(id) then first = id; break end
        end
        if first then
            P.Show(first)
            settle(DUI)
            check(P.GroupButton(g.id), g.id)
            for _, id in ipairs(g.pages) do
                local b = P.PageButton(id)
                if b then check(b, id) end
            end
        end
    end
    for _, m in ipairs(DUI.InstallerPages.MODULES) do
        T.truthy(seen[m.name], m.name .. " has a dot")
    end
end)

test("Info Panel switched off keeps its dot, and the other pages of its group stay lit", function()
    local DUI, P = load({ without = { "infopanel" } })
    stub.installedAddOns["DaylightUI_InfoPanel"] = true
    C_AddOns.DisableAddOn("DaylightUI_InfoPanel", UnitGUID("player"))
    P.Show("home")
    settle(DUI)
    local b = P.GroupButton("info")
    T.truthy(dotShown(b), "its dot is there to turn it back on")
    T.eq(b.dot.state, "off")
    T.rgb(b.text.__textColor, DUI.Style.INK.LABEL, "Loot feed and the rest still work, so the group isn't dimmed")
end)

test("a module that isn't installed shows no dot", function()
    local DUI, P = load({ without = { "chat" } })
    P.Show("home")
    settle(DUI)
    rail(P)
    T.falsy(dotShown(P.GroupButton("chat")), "no dot for Chat")
    T.truthy(dotShown(P.GroupButton("tooltips")), "an installed module keeps its dot")
end)

-- Switching a module from its dot: asks first, applies for this character
-- through the AddOns list, then offers the reload. Never in a fight.

local function addonOn(name) return C_AddOns.GetAddOnEnableState(name, UnitGUID("player")) > 0 end

test("the dot asks, then turns the module off for this character and offers the reload", function()
    local DUI, P = load()
    noGuide(DUI)
    local W, L = DUI.Widgets, DUI.L
    P.Show("home")
    settle(DUI)
    rail(P)
    local b = P.GroupButton("chat")
    b.dot:Click()
    local ask = W.Asking()
    T.truthy(ask, "a question first")
    T.eq(ask.text, string.format(L["Turn off %s for this character?"], "Chat"))
    T.truthy(not ask.reload, "the question itself reloads nothing")
    T.truthy(addonOn("DaylightUI_Chat"), "nothing changed yet")
    W.Answer(true)
    T.falsy(addonOn("DaylightUI_Chat"), "off for this character in the AddOns list")
    ask = W.Asking()
    T.truthy(ask and ask.reload, "then the reload is offered")
    T.eq(ask.text, string.format(L["%s needs a reload to take effect. Reload now?"], "Chat"))
    W.Answer(false)
    settle(DUI)
    T.eq(b.dot.state, "off", "the dot reads off")
    T.rgb(b.text.__textColor, DUI.Style.INK.OFF, "its name dimmed")
    T.truthy(shown(b), "the group stays listed")
    -- And back on.
    b.dot:Click()
    T.eq(W.Asking().text, string.format(L["Turn on %s for this character?"], "Chat"))
    W.Answer(true)
    T.truthy(addonOn("DaylightUI_Chat"), "on again")
    W.Answer(false)
    settle(DUI)
    T.eq(b.dot.state, "on")
end)

test("No or Escape on the dot's question changes nothing and offers no reload", function()
    local DUI, P = load()
    noGuide(DUI)
    local W = DUI.Widgets
    P.Show("home")
    settle(DUI)
    local b = P.GroupButton("tooltips")
    for _, answer in ipairs({ function() W.Answer(false) end, function() W.CloseAsk() end }) do
        b.dot:Click()
        T.truthy(W.Asking(), "asked")
        answer()
        T.isnil(W.Asking(), "no reload question")
        T.truthy(addonOn("DaylightUI_Tooltip"), "still on")
        T.eq(b.dot.state, "on")
    end
end)

test("in a fight the dot's question waits, a yes given as a fight starts applies after it", function()
    local DUI, P = load()
    noGuide(DUI)
    local W = DUI.Widgets
    P.Show("home")
    settle(DUI)
    local b = P.GroupButton("chat")
    stub.EnterCombat()
    b.dot:Click()
    T.isnil(W.Asking(), "no question in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(W.Asking(), "asked once it ends")
    stub.EnterCombat()
    W.Answer(true)
    T.truthy(addonOn("DaylightUI_Chat"), "not switched in the fight")
    T.isnil(W.Asking(), "the reload waits out the fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.falsy(addonOn("DaylightUI_Chat"), "switched once it ended")
    T.truthy(W.Asking() and W.Asking().reload, "then the reload is offered")
    W.Answer(false)
    -- Only the window's own errors: the fake game leaves out the bags' game
    -- calls, which the end of a fight wakes.
    for _, e in ipairs(stub.errors) do T.falsy(tostring(e):find("Options/"), tostring(e)) end
end)

test("a module switched off in the AddOns list is turned on from its dot", function()
    local DUI, P = load({ without = { "chat" } })
    noGuide(DUI)
    local W, L = DUI.Widgets, DUI.L
    stub.installedAddOns["DaylightUI_Chat"] = true
    C_AddOns.DisableAddOn("DaylightUI_Chat", UnitGUID("player"))
    P.Show("home")
    settle(DUI)
    local b = P.GroupButton("chat")
    T.eq(b.dot.state, "off")
    b.dot:Click()
    T.eq(W.Asking().text, string.format(L["Turn on %s for this character?"], "Chat"))
    W.Answer(true)
    T.truthy(addonOn("DaylightUI_Chat"), "on for this character")
    T.truthy(W.Asking() and W.Asking().reload, "the reload loads it")
    W.Answer(false)
end)

test("Bags' dot flips its own Replace the game's bags setting, not the AddOns list", function()
    local DUI, P = load()
    noGuide(DUI)
    local W, L = DUI.Widgets, DUI.L
    P.Show("home")
    settle(DUI)
    local b = P.GroupButton("bags")
    T.eq(b.dot.state, "on")
    b.dot:Click()
    T.eq(W.Asking().text, string.format(L["Turn off %s for this character?"], "Bags"))
    W.Answer(true)
    T.eq(DUI:Get("Bags", "enabled"), false, "the setting is off")
    T.truthy(addonOn("DaylightUI_Bags"), "the addon itself stays on")
    T.truthy(W.Asking() and W.Asking().reload, "the reload is offered")
    W.Answer(false)
    settle(DUI)
    T.eq(b.dot.state, "off")
end)

test("the dot's tooltip names the module's state and says what a click does", function()
    local DUI, P = load()
    local L = DUI.L
    P.Show("home")
    settle(DUI)
    local d = P.GroupButton("chat").dot
    local lines = tipLines(function() d:GetScript("OnEnter")(d) end)
    T.eq(lines[1], string.format(L["%s is on"], "Chat"))
    T.eq(lines[2], L["Click to turn it off for this character. It asks first, then offers a reload."])
    d:GetScript("OnLeave")(d)
end)

-- A bleed page (Home) has no header, sample or tabs: its scroll area fills the
-- whole content area and its page sits in a holder that wide, at the usual margin.

local function anchorOf(f, which)
    for i = 1, f:GetNumPoints() do
        local p, rel, rp, x, y = f:GetPoint(i)
        if p == which then return rel, rp, x, y end
    end
end

local function checkBleed(DUI, P, id, why)
    local f, sf, h, pf = P.Frame(), P.Scroll(), P.Header(), P.PageFrame()
    local Tb = DUI.Pixel.Px(f, P.OUTLINE)
    local Nav = DUI.OptionsNav
    T.eq(P.Current(), id, why)
    T.falsy(shown(h), why .. ": no header (title, Reset page, switches, X, support buttons)")
    T.falsy(shown(P.Strip()), why .. ": no sample")
    T.falsy(shown(P.Tabs()), why .. ": no tabs")
    T.eq(P.HeaderExtra(), 0, why .. ": the header's support row takes no room")
    local rel, rp, x, y = anchorOf(sf, "TOPLEFT")
    T.eq(rel, f); T.eq(rp, "TOPLEFT")
    T.eq(x, Tb + Nav.RAIL_W, why .. ": flush with the rail")
    T.eq(y, -Tb, why .. ": flush with the top border")
    rel, rp, x, y = anchorOf(sf, "BOTTOMRIGHT")
    T.eq(rel, f); T.eq(rp, "BOTTOMRIGHT")
    T.eq(x, -Tb, why .. ": flush with the right border"); T.eq(y, Tb)
    local holder = sf:GetScrollChild()
    T.truthy(holder and holder ~= pf, why .. ": the scroll child is a holder")
    T.eq(pf:GetParent(), holder, why .. ": the page inside it")
    T.eq(holder:GetWidth(), f:GetWidth() - 2 * Tb - Nav.RAIL_W, why .. ": the holder as wide as the area")
    rel, rp, x = anchorOf(pf, "TOPLEFT")
    T.eq(rel, holder); T.eq(x, P.CONTENT_LEFT, why .. ": the page at the usual margin")
    T.eq(pf:GetWidth(), P.ContentWidth(), why .. ": and the usual width")
    T.eq(holder:GetHeight(), pf:GetHeight() - DUI.Widgets.CARD_GAP,
        why .. ": the holder as tall as the page without the gap under its last card, so it scrolls to its end and no further")
end

local function checkNormal(DUI, P, id, why)
    local f, sf, pf = P.Frame(), P.Scroll(), P.PageFrame()
    local Tb = DUI.Pixel.Px(f, P.OUTLINE)
    T.eq(P.Current(), id, why)
    T.truthy(shown(P.Header()), why .. ": the header is back")
    T.truthy(shown(P.Header().close), why .. ": with its X")
    T.eq(sf:GetScrollChild(), pf, why .. ": the page scrolls by itself again")
    T.eq(pf:GetParent(), sf)
    local _, _, x, y = anchorOf(sf, "TOPLEFT")
    T.eq(x, Tb + DUI.OptionsNav.RAIL_W + P.CONTENT_LEFT, why .. ": at the margin again")
    T.truthy(y < -(Tb + P.TOP), why .. ": under the header")
    _, _, x = anchorOf(sf, "BOTTOMRIGHT")
    T.eq(x, -(Tb + P.CONTENT_RIGHT))
end

test("a bleed page fills the content area with no header; other pages get theirs back exactly, either way round", function()
    for _, first in ipairs({ "home", "UnitFrames.player" }) do
        local DUI, P = load()
        DUI.Options.GetPage("home").bleed = true
        P.Show(first)
        settle(DUI)
        local why = "opened on " .. first
        if first == "home" then
            checkBleed(DUI, P, "home", why)
            P.Show("UnitFrames.player")
            settle(DUI)
            checkNormal(DUI, P, "UnitFrames.player", why .. ", then Player")
            T.truthy(shown(P.Tabs()), "Player's tabs show")
            T.truthy(shown(P.Strip()), "and its sample")
        else
            checkNormal(DUI, P, first, why)
        end
        P.Show("home")
        settle(DUI)
        checkBleed(DUI, P, "home", why .. ", then Home")
        T.falsy(shown(P.Header().vip), "Home's support buttons live on its own slab")
        P.Show("Chat.chat")
        settle(DUI)
        checkNormal(DUI, P, "Chat.chat", why .. ", then Chat")
        -- A window resized while on Home keeps the holder as wide as the area.
        P.Show("home")
        P.Frame():SetWidth(P.Frame():GetWidth() + 120)
        P.Frame():GetScript("OnSizeChanged")(P.Frame())
        checkBleed(DUI, P, "home", why .. ", resized")
        -- Escape still closes it, and it reopens on Home without a header.
        escape(P)
        settle(DUI)
        T.falsy(P.IsShown(), "Escape closes it from Home")
        P.Show()
        settle(DUI)
        checkBleed(DUI, P, "home", why .. ", reopened")
        T.truthy(P.Frame():GetScript("OnDragStart"), "the window still drags")
    end
end)

test("on a bleed page the controller still reaches the rail", function()
    local DUI, P = load({ pad = true })
    DUI.Options.GetPage("home").bleed = true
    P.Show("home")
    settle(DUI)
    local f = P.Frame()
    T.eq(f.padFirst(), P.RailRow("home"), "the D-pad starts on Home's row in the rail")
    T.truthy(shown(P.RailRow("home")))
    P.Show("Chat.chat")
    settle(DUI)
    T.eq(P.Scroll():GetScrollChild(), P.PageFrame(), "the page comes back to the scroll area")
end)

-- ---------------------------------------------------------------------
-- The header
-- ---------------------------------------------------------------------

test("the header shows the group's plaque, the page's title, the rule and the X, then the description on one line", function()
    local DUI, P = load()
    local O, Tx, Spaced, INK = DUI.Options, DUI.Options.Text, DUI.InstallerChrome.Spaced, DUI.Style.INK
    local Chrome = DUI.InstallerChrome
    local made = {}
    local plaque = Chrome.Plaque
    Chrome.Plaque = function(parent, height, slant, pad)
        local p = plaque(parent, height, slant, pad)
        made[p] = { height = height, slant = slant, pad = pad }
        return p
    end
    local ok, err = pcall(function()
        P.Show("InfoPanel.map")
        settle(DUI)
        rail(P)
        local h = P.Header()
        T.truthy(h.plaque, "a plaque (header.plaque)")
        local args = made[h.plaque]
        T.truthy(args, "the setup guide's plaque (Chrome.Plaque)")
        T.eq(args.height, 26, "26 tall")
        T.eq(args.slant, 10, "10 px slant")
        T.eq(h.plaque:GetHeight(), 26)
        T.eq(stub.Text(h.plaque.text), Spaced(Tx("Minimap and info")), "the group's name in spaced capitals")
        T.eq(fontSize(h.plaque.text), 11, "11 px")
        T.rgb(h.plaque.text.__textColor, INK.LABEL, "tan")
        T.eq(h.plaque:GetWidth(), math.ceil(h.plaque.text:GetStringWidth()) + 44, "22 px each side of its words")
        T.eq(h.title:GetText(), Tx(O.PageLabel("InfoPanel.map")), "the page's name")
        T.eq(fontSize(h.title), 26, "26 px")
        T.rgb(h.title.__textColor, INK.TITLE)
        T.truthy(shown(h.rule), "the rule")
        T.truthy(shown(h.close), "the X (header.close)")
        T.eq(h.desc:GetText(), Tx(O.GetPage("InfoPanel.map").desc), "the page's description")
        T.eq(fontSize(h.desc), 12)
        T.rgb(h.desc.__textColor, INK.LABEL)
        T.truthy(h.desc:GetMaxLines() == 1 or h.desc.__wordWrap == false, "one line, cut where it meets the controls")
        T.truthy(h.section == nil or not h.section:IsShown() or (h.section:GetText() or "") == "",
            "no section name beside the title")

        P.Show("UnitFrames.colors")
        settle(DUI)
        T.eq(stub.Text(h.plaque.text), Spaced(Tx("Unit frames")))
        T.eq(h.title:GetText(), Tx(O.PageLabel("UnitFrames.colors")), "the name it is listed as")
        P.Show("Chat.chat")
        settle(DUI)
        T.eq(stub.Text(h.plaque.text), Spaced(Tx("Chat")))
        T.eq(h.title:GetText(), Tx(O.PageLabel("Chat.chat")))
        P.Show("patchnotes")
        settle(DUI)
        T.eq(stub.Text(h.plaque.text), Spaced(Tx("What's new")))
    end)
    Chrome.Plaque = plaque
    if not ok then error(err, 0) end
end)

test("Reset page, Test frame and Design mode sit on the description's row, only where the page has them", function()
    local DUI, P = load()
    -- Target: a live sample and a test frame (the player's page has no test
    -- frame, its frame is always on screen).
    P.Show("UnitFrames.target")
    settle(DUI)
    rail(P)
    local h = P.Header()
    T.eq(type(P.HeaderControls), "function", "Panel.HeaderControls() lists the shown header controls")
    T.truthy(h.controls, "the description's row holds them (header.controls)")
    local list = P.HeaderControls()
    local at = {}
    for i, c in ipairs(list) do
        at[c] = i
        T.truthy(isUnder(c, h.controls), "control " .. i .. " sits on the description's row")
    end
    local reset, testSw, design = P.ResetButton(), P.TestSwitch(), P.DesignSwitch()
    T.truthy(at[reset] and at[testSw] and at[design], "a page with a live sample has all three")
    T.truthy(at[reset] < at[testSw] and at[testSw] < at[design], "Reset page, Test frame, Design mode")
    T.eq(reset:GetHeight(), 24, "Reset page is 24 tall")

    P.Show("Chat.chat")
    settle(DUI)
    list = P.HeaderControls()
    T.eq(#list, 1, "a page without a sample: Reset page only")
    T.eq(list[1], reset)
    T.falsy(shown(testSw) or shown(design))
    for _, id in ipairs({ "donators", "patchnotes" }) do
        P.Show(id)
        settle(DUI)
        T.eq(#P.HeaderControls(), 0, id .. ": none")
    end
end)

-- A long description must stop short of the controls on its row, never run
-- under them: its right edge hangs off the controls' left, and every control
-- sits inside that row's own width.
test("a long description ends left of Reset page, Test frame and Design mode", function()
    local DUI, P = load()
    P.Show("UnitFrames.raid")
    settle(DUI)
    local h = P.Header()
    local list = P.HeaderControls()
    T.eq(#list, 3, "Raid 10 has all three")
    T.truthy(#(h.desc:GetText() or "") > 120, "a long description")
    local p, rel, rp, ox = pointOf(h.desc, "RIGHT")
    T.eq(p, "RIGHT", "the description's right edge is set")
    T.eq(rel, h.controls, "by the controls' row")
    T.eq(rp, "LEFT", "at its left")
    T.truthy(ox <= -16, "16 px short of it")
    T.truthy(h.desc:GetMaxLines() == 1 or h.desc.__wordWrap == false, "cut, not wrapped under them")
    local width = h.controls:GetWidth()
    for i, c in ipairs(list) do
        local x = leftIn(c, h.controls)
        T.truthy(x and x >= -0.5 and x + c:GetWidth() <= width + 0.5,
            "control " .. i .. " inside the row (" .. tostring(x) .. " + " .. c:GetWidth() .. " of " .. width .. ")")
    end
    T.near(leftIn(list[1], h.controls), 0, 0.5, "Reset page starts the row, so nothing left of it is covered")
end)

test("one way to move around: the rail, its pages and the page's tabs, no chips and no page list column", function()
    local DUI, P = load()
    for _, id in ipairs({ "home", "UnitFrames.colors", "Chat.chat", "InfoPanel.map" }) do
        P.Show(id)
        settle(DUI)
        local nav = rail(P)
        local chips = P.Chips and P.Chips()
        T.truthy(chips == nil or not chips:IsShown(), id .. ": no chips")
        T.truthy(nav.list == nil or not nav.list:IsShown(), id .. ": no page list column")
        T.near(P.ContentWidth(), 796, 1, id .. ": the page gets 1000 - 2 - 158 - 44 px")
    end
end)

-- ---------------------------------------------------------------------
-- Every way into a page
-- ---------------------------------------------------------------------

test("opening a page from outside the rail unfolds its group and picks it", function()
    local DUI, P = load()
    local cases = {
        { "QoL.zone", "info" }, { "appearance", "look" }, { "UnitFrames.leader", "unitframes" },
        { "InfoPanel.tracker", "quests" }, { "combattext", "alerts" }, { "Skins.rolls", "windows" },
        { "QoL.scenes", "automations" }, { "Chat.chat", "chat", true }, { "donators", "supporters", true },
        { "home", "home", true },
    }
    for _, case in ipairs(cases) do
        local id, gid, one = case[1], case[2], case[3]
        P.Show(id)
        settle(DUI)
        rail(P)
        T.eq(P.Current(), id)
        local g = P.GroupButton(gid)
        if one then
            T.truthy(g.on, id .. ": its group's own row picked")
        else
            T.truthy(g.open, id .. ": " .. gid .. " unfolded")
            T.truthy(shown(P.PageButton(id)) and P.PageButton(id).on, id .. ": its row picked")
        end
    end
    -- A plugin or the setup guide: API.OpenOptions(page, setting) on a closed window.
    P.Toggle()
    DUI.Motion.SettleFade(P.Frame())
    T.falsy(P.IsShown())
    T.eq(DUI.API.OpenOptions("QoL.zone", "zoneTitle"), true)
    settle(DUI)
    T.truthy(P.IsShown())
    T.eq(P.Current(), "QoL.zone")
    T.truthy(P.GroupButton("info").open and P.PageButton("QoL.zone").on, "unfolded and picked")
    -- A jump to a setting on another page of the module (the live sample's clicks).
    P.Show("UnitFrames.player")
    P.JumpTo({ "raid.width" })
    settle(DUI)
    T.eq(P.Current(), "UnitFrames.raid")
    T.truthy(P.PageButton("UnitFrames.raid").on, "the jump picks its row")
    T.falsy(P.PageButton("UnitFrames.player").on)
end)

test("/dui notes opens What's new picked, and /dui after Escape reopens where the window was left", function()
    local DUI, P = load()
    SlashCmdList.DAYLIGHTUI("notes")
    settle(DUI)
    rail(P)
    T.eq(P.Current(), "patchnotes")
    T.truthy(P.GroupButton("news").on, "What's new picked")
    P.Show("QoL.zone")
    settle(DUI)
    escape(P)
    DUI.Motion.SettleFade(P.Frame())
    T.falsy(P.IsShown(), "Escape closes it")
    SlashCmdList.DAYLIGHTUI("")
    settle(DUI)
    T.truthy(P.IsShown(), "/dui opens it")
    T.eq(P.Current(), "QoL.zone", "where it was left")
    T.truthy(P.GroupButton("info").open and P.PageButton("QoL.zone").on, "its group unfolded, its row picked")
end)

test("the rail's search box opens results; a group clicked while searching ends the search and opens", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    local nav = rail(P)
    local box = P.SearchBox()
    T.truthy(box and isUnder(box, nav.rail), "the search box sits in the rail")
    T.eq(box:GetHeight(), 26, "26 tall")
    box:SetText("width")
    stub.RunTimers()
    T.truthy(P.Results():IsShown(), "typing shows the results")
    P.GroupButton("nameplates"):Click()
    settle(DUI)
    T.eq(P.Current(), listed(DUI, "nameplates")[1])
    T.falsy(P.Results():IsShown(), "the search is over")
    T.eq(box:GetText(), "", "its box empty")
end)

-- ---------------------------------------------------------------------
-- Scrolling, sizes and screens
-- ---------------------------------------------------------------------

test("when the groups run past the rail's room a hint says More below, the wheel reaches the end and More above shows", function()
    local DUI, P = load()
    local Tx = DUI.Options.Text
    P.Show("UnitFrames.player")
    settle(DUI)
    local nav = rail(P)
    local sf, child = nav.railScroll, nav.railChild
    local room = sf:GetHeight()
    T.truthy(room > 0, "the list knows its room (sized from the window, not only anchored)")
    local total = child:GetHeight()
    T.truthy(total > room, "Unit frames' pages run past the room (" .. total .. " > " .. room .. ")")
    T.truthy(nav.moreBelow and nav.moreAbove, "the two hints (nav.moreBelow, nav.moreAbove)")
    T.truthy(seenNow(nav.moreBelow), "More below shows")
    T.eq(stub.Text(nav.moreBelow.text), Tx("More below"))
    T.falsy(seenNow(nav.moreAbove), "at the top: nothing above")
    scrollToEnd(DUI, sf)
    T.near(sf:GetVerticalScroll(), total - room, 0.5, "the wheel reaches the end")
    T.falsy(seenNow(nav.moreBelow), "at the end: no More below")
    T.truthy(seenNow(nav.moreAbove), "More above shows")
    T.eq(stub.Text(nav.moreAbove.text), Tx("More above"))
    lastRowInView(P, "scrolled to the end")
    T.truthy(shown(P.GroupButton("profiles")), "the pinned cluster never scrolls away")

    P.Show("home")
    settle(DUI)
    T.truthy(child:GetHeight() <= sf:GetHeight(), "with every group closed the list fits a 680 tall window")
    T.eq(sf:GetVerticalScroll(), 0, "back to the top")
    T.falsy(seenNow(nav.moreBelow) or seenNow(nav.moreAbove), "no hints when nothing is cut off")
end)

-- The game can still give a scroll frame's old spot right after it was set, for
-- as long as its new layout waits. The setter also runs OnVerticalScroll.
local function lateScroll(sf)
    local held = sf:GetVerticalScroll()
    local want = held
    sf.GetVerticalScroll = function() return held end
    sf.SetVerticalScroll = function(self, v)
        want = v
        local fn = self:GetScript("OnVerticalScroll")
        if fn then fn(self, v) end
    end
    return function() held = want end
end

for _, pad in ipairs({ false, true }) do
    test("a scrolled list folding to fit settles when the game answers with its old spot" .. (pad and ", on a controller" or ""), function()
        local DUI, P = load({ pad = pad })
        P.Show("UnitFrames.player")
        settle(DUI)
        local nav = rail(P)
        local sf = nav.railScroll
        scrollToEnd(DUI, sf)
        T.truthy(sf:GetVerticalScroll() > 0, "scrolled down")
        local before = #stub.errors
        local land = lateScroll(sf)
        P.Show("home")
        settle(DUI)
        T.eq(#stub.errors, before, tostring(stub.errors[before + 1]))
        land()
        settle(DUI)
        -- The Controller group is one row more: the list then ends a little lower.
        local most = math.max(0, nav.railChild:GetHeight() - sf:GetHeight())
        if not pad then T.eq(most, 0, "the folded list fits") end
        T.near(sf:GetVerticalScroll(), most, 0.01, "inside what the list holds")
        T.falsy(seenNow(nav.moreBelow), "nothing more below")
        T.eq(seenNow(nav.moreAbove) and true or false, most > 0.5, "More above only when there is")
        T.eq(#stub.errors, before, tostring(stub.errors[before + 1]))
    end)
end

test("a saved 860 x 560 window at scale 0.7 shows the whole rail or its scroll hint, and its biggest tab row fits", function()
    local DUI, P = load()
    DUI.DB.Root().optionsWindow = { w = 860, h = 560, scale = 0.7 }
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    local f = P.Frame()
    T.eq(f:GetWidth(), 860, "the saved size is kept")
    T.eq(f:GetHeight(), 560)
    T.near(f:GetScale(), 0.7, 1e-6, "and its scale")
    local sf, child = nav.railScroll, nav.railChild
    T.truthy(sf:GetHeight() > 0, "the list knows its room")
    if child:GetHeight() > sf:GetHeight() then
        T.truthy(seenNow(nav.moreBelow), "cut off: the hint says so")
        scrollToEnd(DUI, sf)
    end
    lastRowInView(P, "860 x 560")
    local id, n = mostTabs(DUI)
    T.truthy(n >= 2, "a page with tabs")
    P.Show(id)
    settle(DUI)
    local row = P.Tabs()
    local cw = P.ContentWidth()
    local count = 0
    for _, b in ipairs(row.buttons) do
        if shown(b) then
            count = count + 1
            local x = leftIn(b, row)
            T.truthy(x and x >= -0.5 and x + b:GetWidth() <= cw + 0.5,
                id .. ": tab " .. tostring(b.tab) .. " fits the page's width (" .. tostring(x) .. " + " .. b:GetWidth() .. " of " .. cw .. ")")
        end
    end
    T.eq(count, n, "every tab shows")
end)

test("on a 1280 x 720 screen at UI scale 1 and 0.64 the rail's last row is reachable", function()
    for _, k in ipairs({ 1, 0.64 }) do
        local DUI, P = load()
        stub.SetScreen(1280, 720, k)
        stub.RunTimers()
        P.Show("UnitFrames.player")
        settle(DUI)
        local nav = rail(P)
        local f = P.Frame()
        T.truthy(f:GetHeight() * f:GetScale() <= UIParent:GetHeight() + 1, k .. ": the window fits the screen")
        scrollToEnd(DUI, nav.railScroll)
        lastRowInView(P, "UI scale " .. k)
    end
end)

test("the rail's sizes match the drawing", function()
    local DUI, P = load()
    local INK = DUI.Style.INK
    P.Show("InfoPanel.map")
    settle(DUI)
    local nav = rail(P)
    T.eq(DUI.OptionsNav.RAIL_W, 158, "Nav.RAIL_W")
    T.eq(nav.rail:GetWidth(), 158, "the rail is 158 wide")
    local g = P.GroupButton("quests")
    T.eq(g:GetHeight(), 28, "a group row is 28 tall")
    T.eq(leftIn(g.text, g), 16, "its name 16 px in")
    T.eq(fontSize(g.text), 13)
    local pb = P.PageButton("InfoPanel.map")
    T.eq(pb:GetHeight(), 24, "a page row is 24 tall")
    T.eq(leftIn(pb.text, pb), 28, "its name 12 px further in")
    T.eq(fontSize(pb.text), 13)
    T.eq(pb.bar:GetWidth(), 2, "the pick bar is 2 px")
    T.eq(leftIn(pb.bar, pb), 0, "on the row's left edge, not indented")
    T.eq(leftIn(pb, nav.railChild), 0, "and the row starts at the rail's left edge")
    local head = nav.headings["On screen"]
    T.eq(head:GetHeight(), 25, "a heading row is 25 tall")
    T.eq(fontSize(head.text), 11)
    T.rgb(head.text.__textColor, INK.OFF)
    T.eq(nav.pinned:GetHeight(), 95, "the pinned cluster is 95 tall")
    T.eq(P.GroupButton("news"):GetHeight(), 28)
    T.eq(nav.railScroll.bar:GetWidth(), 2, "the thumb is 2 px")
    T.eq(nav.moreBelow:GetHeight(), 40, "the bottom fade is 40 tall")
    T.eq(nav.moreAbove:GetHeight(), 36, "the top fade is 36 tall")
    T.near(P.ContentWidth(), 796, 1, "the page's width at 1000 wide")
end)

-- ---------------------------------------------------------------------
-- Folding the open group, and the rail's motion
-- ---------------------------------------------------------------------

-- Where a row is drawn down its list right now (0 at the top).
local function drawnY(b) return -(select(5, b:GetPoint(1)) or 0) end

-- One step of the shared motion driver, after the timers that start a move.
local function tick(DUI, dt)
    stub.RunTimers()
    local d = DUI.Motion.Driver()
    if d then stub.RunOnUpdate(d, dt) end
end

local function saved(DUI)
    local out = {}
    for k, v in pairs(DUI.DB.Root()) do out[k] = tostring(v) end
    return out
end

test("clicking the open group folds its pages away, the page stays and the group row reads picked; again unfolds it", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    local nav = rail(P)
    local uf, player = P.GroupButton("unitframes"), P.PageButton("UnitFrames.player")
    T.truthy(uf.open and player.on, "open, Player picked")
    local before = saved(DUI)
    uf:Click()
    settle(DUI)
    T.eq(P.Current(), "UnitFrames.player", "the page stays shown")
    T.falsy(shown(player), "its pages folded away")
    T.eq(shownPageRows(P), 0, "every one")
    T.falsy(uf.open, "the group is folded")
    T.truthy(uf.on, "its row is the picked one now")
    T.truthy(shown(uf.bar), "with the pick bar")
    T.near(washAlpha(uf.wash), DUI.OptionsNav.WASH, 0.001, "and the wash")
    T.eq(topIn(P.GroupButton("actionbars"), nav.railChild), topIn(uf, nav.railChild) - 28,
        "the next group sits right under it again")
    uf:Click()
    settle(DUI)
    T.truthy(uf.open, "unfolded again")
    T.falsy(uf.on)
    T.truthy(shown(player) and player.on, "with the picked page row lit")
    T.truthy(shown(player.bar))
    uf:Click()
    settle(DUI)
    P.GroupButton("nameplates"):Click()
    settle(DUI)
    T.truthy(P.GroupButton("nameplates").open, "another group still opens")
    T.falsy(uf.open or uf.on, "and this one is let go")
    for k, v in pairs(saved(DUI)) do T.eq(before[k], v, k .. ": nothing saved") end
end)

-- Folding is the rail's business only: Unit frames' page holds over a thousand
-- frames, and re-reading every setting and redrawing the live sample on each
-- fold or unfold was a hitch on every click. Coming back to a group built
-- before makes no new rows either.
test("folding or unfolding the group you are in leaves the page alone, and its rows are made once", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    local pf, strip = P.PageFrame(), P.Strip()
    local work = { refresh = 0, layout = 0, redraw = 0, frames = 0 }
    local refresh, layout, redraw, create = pf.Refresh, pf.Layout, strip.Redraw, _G.CreateFrame
    pf.Refresh = function(...) work.refresh = work.refresh + 1; return refresh(...) end
    pf.Layout = function(...) work.layout = work.layout + 1; return layout(...) end
    strip.Redraw = function(...) work.redraw = work.redraw + 1; return redraw(...) end
    _G.CreateFrame = function(...) work.frames = work.frames + 1; return create(...) end
    local ok, err = pcall(function()
        local uf = P.GroupButton("unitframes")
        for _, what in ipairs({ "fold", "unfold" }) do
            uf:Click()
            settle(DUI)
            T.eq(work.refresh, 0, what .. ": the page's settings are not read again")
            T.eq(work.layout, 0, what .. ": the page is not laid out again")
            T.eq(work.redraw, 0, what .. ": the live sample is not redrawn")
            T.eq(work.frames, 0, what .. ": nothing new is made")
        end
        T.truthy(uf.open and P.PageButton("UnitFrames.player").on, "unfolded, Player picked")
        P.GroupButton("chat"):Click()
        settle(DUI)
        local made = work.frames
        uf:Click()
        settle(DUI)
        T.eq(work.frames, made, "back to Unit frames: its rows and page are reused, nothing new is made")
        T.truthy(uf.open and P.PageButton("UnitFrames.player").on, "open again on its last page")
    end)
    pf.Refresh, pf.Layout, strip.Redraw, _G.CreateFrame = refresh, layout, redraw, create
    if not ok then error(err, 0) end
end)

test("a folded group unfolds again when its page is opened from anywhere", function()
    local DUI, P = load()
    local function fold()
        P.Show("UnitFrames.player")
        settle(DUI)
        P.GroupButton("unitframes"):Click()
        settle(DUI)
        T.falsy(P.GroupButton("unitframes").open, "folded")
    end
    fold()
    P.Show("UnitFrames.raid")
    settle(DUI)
    T.truthy(P.GroupButton("unitframes").open and P.PageButton("UnitFrames.raid").on, "Panel.Show")
    fold()
    P.Show("UnitFrames.player")
    settle(DUI)
    T.truthy(P.GroupButton("unitframes").open, "Panel.Show of the same page")
    fold()
    P.JumpTo({ "raid.width" })
    settle(DUI)
    T.truthy(P.GroupButton("unitframes").open, "JumpTo")
    fold()
    DUI.API.OpenOptions("UnitFrames.target")
    settle(DUI)
    T.truthy(P.GroupButton("unitframes").open and P.PageButton("UnitFrames.target").on, "the API, the setup guide, /dui words")
end)

test("unfolding eases: the rows below glide down, the pages slide out and fade in one after another, nothing runs once landed", function()
    local DUI, P = load()
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    local ab, uf = P.GroupButton("actionbars"), P.GroupButton("unitframes")
    local from = drawnY(ab)
    uf:Click()
    tick(DUI, 0.05)
    local to = ab.atY
    T.truthy(to > from + 100, "Action bars has far to go (" .. from .. " to " .. tostring(to) .. ")")
    local mid = drawnY(ab)
    T.truthy(mid > from + 0.5 and mid < to - 0.5, "part way down after 0.05 s (" .. mid .. ")")
    local first, later = P.PageButton("UnitFrames.player"), P.PageButton("UnitFrames.raid")
    T.truthy(shown(first), "the pages are out")
    local a1, a2 = first:GetAlpha(), later:GetAlpha()
    T.truthy(a1 > 0 and a1 < 1, "the first page part way in (" .. a1 .. ")")
    T.truthy(a2 < a1, "a later one behind it (" .. a2 .. ")")
    T.truthy(drawnY(first) < first.atY, "sliding out from under the group's row")
    settle(DUI)
    T.eq(drawnY(ab), to, "lands exactly")
    T.eq(drawnY(first), first.atY)
    T.eq(first:GetAlpha(), 1)
    T.eq(later:GetAlpha(), 1)
    T.isnil(DUI.Motion.Driver().__scripts.OnUpdate, "then no Lua runs")
end)

test("folding eases back: the rows below glide up while the pages slide into the group's row and fade, then hide", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    local ab, uf = P.GroupButton("actionbars"), P.GroupButton("unitframes")
    local from = drawnY(ab)
    local raid = P.PageButton("UnitFrames.raid")
    uf:Click()
    tick(DUI, 0.05)
    local to = ab.atY
    local mid = drawnY(ab)
    T.truthy(mid < from - 0.5 and mid > to + 0.5, "part way up (" .. from .. " > " .. mid .. " > " .. to .. ")")
    T.truthy(shown(raid) and raid:GetAlpha() < 1 and raid:GetAlpha() > 0, "a page row still fading out")
    settle(DUI)
    T.eq(drawnY(ab), to, "lands exactly")
    T.falsy(shown(raid), "then hides")
    T.eq(raid:GetAlpha(), 1, "ready to come back whole")
    T.isnil(DUI.Motion.Driver().__scripts.OnUpdate, "then no Lua runs")
end)

test("with motion off the rail unfolds and folds at once", function()
    local DUI, P = load()
    DUI:Set("general", "motion", false)
    P.Show("home")
    settle(DUI)
    local ab, uf = P.GroupButton("actionbars"), P.GroupButton("unitframes")
    uf:Click()
    stub.RunTimers()
    T.eq(drawnY(ab), ab.atY, "landed with no frame run")
    T.eq(P.PageButton("UnitFrames.player"):GetAlpha(), 1)
    uf:Click()
    stub.RunTimers()
    T.eq(drawnY(ab), ab.atY)
    T.falsy(shown(P.PageButton("UnitFrames.player")), "folded at once")
end)

test("after an unfold the clicked group's row stays in view; after a fold the list is not scrolled past its end", function()
    local DUI, P = load()
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    local sf = nav.railScroll
    local q = P.GroupButton("quests")
    q:Click()
    settle(DUI)
    P.GroupButton("unitframes"):Click()
    settle(DUI)
    P.PageButton("UnitFrames.druidbars"):Click()
    settle(DUI)
    scrollToEnd(DUI, sf)
    T.truthy(sf:GetVerticalScroll() > 100, "scrolled well down")
    local uf = P.GroupButton("unitframes")
    uf:Click()
    settle(DUI)
    local max = math.max(0, nav.railChild:GetHeight() - sf:GetHeight())
    T.truthy(sf:GetVerticalScroll() <= max + 0.5, "folded: not past the end (" .. sf:GetVerticalScroll() .. " of " .. max .. ")")
    sf:SetVerticalScroll(max)
    uf:Click()
    settle(DUI)
    local top, at = uf.railY, sf:GetVerticalScroll()
    T.truthy(top >= at - 0.5 and top + uf:GetHeight() <= at + sf:GetHeight() + 0.5,
        "unfolded: its row in view (top " .. top .. ", scrolled " .. at .. ")")
end)

test("A on the open group's row folds it, and the D-pad then skips the folded rows", function()
    local DUI, P = load({ pad = true })
    P.Show("UnitFrames.player")
    settle(DUI)
    local uf = P.GroupButton("unitframes")
    uf.OnSmartNavClick()
    settle(DUI)
    T.falsy(uf.open, "folded")
    T.eq(P.Current(), "UnitFrames.player", "the page stays")
    T.eq(shownPageRows(P), 0, "no page row left to land on")
    T.eq(P.Frame().padFirst(), uf, "the D-pad's spot is the group's row")
    uf.OnSmartNavClick()
    settle(DUI)
    T.truthy(uf.open, "A unfolds it again")
end)

test("the pick bar stays a 2 px bar at the row's left whichever row it moves to", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    local target = P.PageButton("UnitFrames.target")
    target:Click()
    tick(DUI, 0.02)
    settle(DUI)
    local bar = target.bar
    T.truthy(shown(bar), "on the picked row")
    for i = 1, bar:GetNumPoints() do
        local p, rel = bar:GetPoint(i)
        T.truthy(rel ~= target, "never stretched over the whole row (" .. tostring(p) .. ")")
    end
    T.eq(target.barSlot:GetWidth(), 2, "its spot is 2 px")
    T.eq(leftIn(target.barSlot, target), 0, "at the row's left edge")
    local uf = P.GroupButton("unitframes")
    uf:Click()
    settle(DUI)
    for i = 1, uf.bar:GetNumPoints() do
        local _, rel = uf.bar:GetPoint(i)
        T.truthy(rel ~= uf, "the folded group's bar too")
    end
end)

-- ---------------------------------------------------------------------
-- Names cut short
-- ---------------------------------------------------------------------

test("a group or page row whose name is cut shows the whole name on hover and on the D-pad; one that fits shows none", function()
    local DUI, P = load({ pad = true })
    local Tx = DUI.Options.Text
    local long = { [Tx("Minimap and info")] = true, [Tx(DUI.Options.PageLabel("InfoPanel.databar"))] = true }
    stub.measure = function(fs)
        local text = fs.__text
        if type(text) ~= "string" then return 0 end
        return long[text] and 400 or #text * 7
    end
    local ok, err = pcall(function()
        P.Show("InfoPanel.map")
        settle(DUI)
        local g, pb = P.GroupButton("info"), P.PageButton("InfoPanel.databar")
        local fits, fitsPage = P.GroupButton("quests"), P.PageButton("InfoPanel.map")
        for _, case in ipairs({ { g, "Minimap and info" }, { pb, DUI.Options.PageLabel("InfoPanel.databar") } }) do
            local b, name = case[1], Tx(case[2])
            local lines = tipLines(function() b:GetScript("OnEnter")(b) end)
            T.eq(lines[1], name, name .. ": the whole name on hover")
            T.eq(#lines, 1, name .. ": the name alone")
            lines = tipLines(function() b.OnSmartNavSelect(b) end)
            T.eq(lines[1], name, name .. ": and when the D-pad lands on it")
            b:GetScript("OnLeave")(b)
        end
        for _, b in ipairs({ fits, fitsPage }) do
            local lines = tipLines(function() b:GetScript("OnEnter")(b) end)
            T.eq(#lines, 0, b.text:GetText() .. " fits: no tooltip")
        end
    end)
    stub.measure = nil
    if not ok then error(err, 0) end
end)

-- ---------------------------------------------------------------------
-- Controller
-- ---------------------------------------------------------------------

test("the D-pad walks the rail in order: groups, the open group's pages under it, then the pinned rows; only A opens", function()
    local DUI, P = load({ pad = true })
    local Tx = DUI.Options.Text
    P.Show("InfoPanel.map")
    settle(DUI)
    local nav = rail(P)
    local f = P.Frame()
    T.eq(f.padFirst(), P.PageButton("InfoPanel.map"), "the D-pad starts on the page on show")
    local want = { "home", "look", "unitframes", "actionbars", "nameplates", "alerts", "info" }
    for _, id in ipairs(listed(DUI, "info")) do want[#want + 1] = id end
    for _, gid in ipairs({ "quests", "chat", "tooltips", "bags", "windows", "automations", "controller" }) do
        want[#want + 1] = gid
    end
    local rows = listRows(P)
    T.eq(keys(rows), table.concat(want, ", "), "top to bottom")
    for _, gid in ipairs({ "profiles", "news", "supporters" }) do
        rows[#rows + 1] = { key = gid, b = P.GroupButton(gid) }
    end
    for _, r in ipairs(rows) do
        T.eq(r.b:GetObjectType(), "Button", r.key .. " is a stop")
        T.truthy(r.b:IsMouseEnabled(), r.key .. " takes the cursor")
        T.eq(type(r.b.OnSmartNavSelect), "function", r.key .. " answers the D-pad")
    end
    -- Landing on a row lights it and opens nothing, a press at a time or
    -- held (the game repeats the select), down the whole rail and back up.
    local function state() return P.Current() .. "|" .. tostring(P.GroupButton("info").open) end
    local was = state()
    local walk = {}
    for _, r in ipairs(rows) do walk[#walk + 1] = r.b end
    for i = #rows, 1, -1 do walk[#walk + 1] = rows[i].b end
    for _, b in ipairs(walk) do
        b.OnSmartNavSelect(b)
        T.eq(state(), was, "landing on " .. tostring(b.key) .. " opens nothing")
        T.truthy(b.hover and b.washTo == 1, tostring(b.key) .. " is lit under the D-pad")
        b.OnSmartNavDeselect(b)
        T.falsy(b.hover, tostring(b.key) .. " goes dark as the D-pad leaves")
    end
    settle(DUI)
    T.eq(state(), was, "nothing opened after the moves settle either")
    -- A opens: a group of several unfolds, a page row shows its page.
    local chat = P.GroupButton("chat")
    chat.OnSmartNavClick(chat)
    settle(DUI)
    T.eq(P.Current(), "Chat.chat", "A on a one-page group opens it")
    local info = P.GroupButton("info")
    info.OnSmartNavClick(info)
    settle(DUI)
    T.truthy(info.open, "A on a group of several unfolds its pages")
    local plain
    for _, id in ipairs(listed(DUI, "info")) do
        if id ~= P.Current() and not hasTabs(DUI.Options.GetPage(id)) then plain = id; break end
    end
    T.truthy(plain, "a page without tabs")
    local pb = P.PageButton(plain)
    local showing = P.Current()
    pb.OnSmartNavSelect(pb)
    settle(DUI)
    T.eq(P.Current(), showing, "landing on a page row shows nothing new")
    pb.OnSmartNavClick(pb)
    settle(DUI)
    T.eq(P.Current(), plain, "A on a page row shows it")
    local list, at = f.padTabs()
    T.eq(#list, #listed(DUI, "info"), "LB and RB step through the open group's pages")
    T.eq(list[at], pb, "from the one on show")
    T.eq(f.padTabsLabel, Tx("Pages"))
end)

test("the Controller group shows only in controller mode, right after Automations", function()
    local DUI, P = load()
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    T.falsy(shown(P.GroupButton("controller")), "a mouse player has none")
    controller(true)
    DUI.Fire("PadChanged")
    settle(DUI)
    local c = P.GroupButton("controller")
    T.truthy(shown(c), "it shows once the controller is on")
    local rows = listRows(P, true)
    T.eq(rows[#rows].key, "controller", "last of Daylight UI's groups")
    T.eq(rows[#rows - 1].key, "automations", "after Automations")
    c:Click()
    settle(DUI)
    T.eq(P.Current(), listed(DUI, "controller")[1], "opens its first page")
    T.truthy(c.open, "and unfolds")
    controller(false)
    DUI.Fire("PadChanged")
    settle(DUI)
    T.eq(P.Current(), "home", "its page went away: Home")
    T.falsy(shown(P.GroupButton("controller")), "the group goes too")
    T.falsy(shown(nav.headings.Plugins))
end)

-- ---------------------------------------------------------------------
-- Language, state and the worst cases
-- ---------------------------------------------------------------------

test("the rail's rows and the header's plaque go through the translation table", function()
    local DUI, P = load({ locale = function(L)
        setmetatable(L, { __index = function(_, k) return "«" .. tostring(k) .. "»" end })
    end })
    P.Show("UnitFrames.colors")
    settle(DUI)
    local nav = rail(P)
    T.eq(P.GroupButton("unitframes").text:GetText(), "«Unit frames»")
    T.eq(P.PageButton("UnitFrames.colors").text:GetText(), "«Shared look»")
    T.eq(P.GroupButton("profiles").text:GetText(), "«Profiles»")
    T.truthy((stub.Text(nav.headings["On screen"].text) or ""):find("«", 1, true), "the heading")
    T.truthy((stub.Text(P.Header().plaque.text) or ""):find("«", 1, true), "the plaque")
end)

test("Unlock then Lock brings back the group, page, tab and scroll", function()
    local DUI, P = load()
    P.Show("UnitFrames.party")
    settle(DUI)
    rail(P)
    local pf = P.PageFrame()
    T.truthy(pf.tabs and #pf.tabs >= 2, "Party has tabs")
    local tab = pf.tabs[2]
    P.SetTab(tab)
    local scroll = pf:GetParent()
    scroll:SetVerticalScroll(42)
    DUI.Movers.Unlock()
    settle(DUI)
    DUI.Movers.Lock()
    settle(DUI)
    T.eq(P.Current(), "UnitFrames.party")
    T.eq(P.PageFrame().tab, tab, "the tab it was left on")
    T.eq(scroll:GetVerticalScroll(), 42, "the scroll spot")
    T.truthy(P.GroupButton("unitframes").open, "the group unfolded")
    T.truthy(P.PageButton("UnitFrames.party").on, "the page picked")
end)

test("in a fight the window opens, its rail unfolds and its groups open pages, with no error", function()
    local DUI, P = load()
    local before = #stub.errors
    stub.EnterCombat()
    P.Show("Nameplates.cast")
    settle(DUI)
    rail(P)
    T.truthy(P.GroupButton("nameplates").open and P.PageButton("Nameplates.cast").on, "unfolded and picked")
    P.GroupButton("chat"):Click()
    settle(DUI)
    T.eq(P.Current(), "Chat.chat")
    stub.LeaveCombat()
    settle(DUI)
    T.eq(#stub.errors, before, tostring(stub.errors[before + 1]))
end)

-- A profile switch reloads the UI (Profiles.SwitchNow); what changes in
-- place is a General change repainting every open window.
test("a style repaint while the window is open keeps the open group, the page and the rail's scroll", function()
    local DUI, P = load()
    P.Show("UnitFrames.player")
    settle(DUI)
    local nav = rail(P)
    local sf = nav.railScroll
    sf:GetScript("OnMouseWheel")(sf, -1)
    sf:GetScript("OnMouseWheel")(sf, -1)
    settle(DUI)
    local at = sf:GetVerticalScroll()
    T.truthy(at > 0, "scrolled down")
    DUI:Set("general", "accent", DUI:Get("general", "accent") == "daylight" and "class" or "daylight")
    settle(DUI)
    T.eq(P.Current(), "UnitFrames.player")
    T.truthy(P.GroupButton("unitframes").open and P.PageButton("UnitFrames.player").on, "still unfolded and picked")
    T.eq(sf:GetVerticalScroll(), at, "the rail stays where it was scrolled")
end)

test("with every module off the rail still opens, and each group it lists opens one of its own pages", function()
    local DUI, P = load({ only = {} })
    local before = #stub.errors
    P.Show("home")
    settle(DUI)
    local nav = rail(P)
    for _, gid in ipairs({ "home", "look", "alerts", "windows", "profiles", "news", "supporters" }) do
        T.truthy(shown(P.GroupButton(gid)), gid .. " is listed (Daylight UI's own pages)")
    end
    for gid, b in pairs(nav.groupButtons) do
        if shown(b) and #listed(DUI, gid) > 0 then
            b:Click()
            settle(DUI)
            local page = DUI.Options.GetPage(P.Current())
            T.truthy(page, gid .. " opens a page that exists")
            local g = DUI.Options.GroupOf(P.Current())
            T.eq(g and g.id, gid, gid .. " opens one of its own pages")
        end
    end
    T.eq(#stub.errors, before, tostring(stub.errors[before + 1]))
end)
