-- Options registry. Sections and pages are plain data, validated against the
-- defaults they edit. The window draws whatever is registered, so a module
-- can add its own pages without touching window code. Where a page is listed
-- in the rail is Options.GROUPS (Groups.lua): a new page goes in one there.
--
-- Page:  { id, section, label, desc?, scope, defaults, groups, hidden? }
--        hidden(get) returning true unlists the page entirely.
-- Group: a card { label, desc?, tab?, switch?, wide?, bare?, stack?, items }.
--        tab starts a new tab on long pages; later cards belong to it until
--        the next tab, earlier ones join the first. A tab's cards are made the
--        first time it shows, so code never assumes every card exists.
--        switch = key of a toggle on the card: it sits on the title line and
--        the card closes to its title while it is off.
--        wide spans every column (a visible custom row without fits, or a
--        gradient row, does too). bare: rows only, no title or background.
--        stack: placed under the card before it, in its column.
-- Items:
--   toggle   { key, label }
--   slider   { key, label, min, max, step?, unit? ("%", "px", "x", "s", "c", or "yd": yards, shown in meters when picked) }
--   dropdown { key, label, values = { key = text }, order? }   or choices() returning values, order;
--                                               fallback (key shown when the saved one is gone), onPick(k),
--                                               preview ("font"/"bar") with fetch(k) giving the file
--   button   { label, text?, func, confirm? }   text may be a function
--   text     { label }                          label may be a function
--   color    { key, label, alpha? }             the value is { r, g, b(, a) }; a swatch opens the color picker
--   custom   { label, build(row), update?(row), height?(row), fits? }   draws its own row; searched
--                                               only by its search words
--   gradient { label, get, set, default? }      the value is { lo = rgb, hi = rgb }: a preview and two swatches;
--                                               preview() may give the preview's two ends instead
-- Toggles may set invert = true to show the value flipped.
-- Any item may have:
--   desc           hover text
--   disabled(get), hidden(get)   get(key) reads another setting in the scope
--   reload = true  a change prompts for a reload
--   restart = "sentence"   shown with only an Okay, for things the game reads at startup
--   noSearch = true   leave it out of search (e.g. a row duplicated on another page)
--   search = "words"   more words search finds it by
--   since = "<version>"   the NEW tag while that version is new to the player
--   onSet(v)   runs after the row saves a value, also the same one again
--   alsoKeys = { keys }   other settings a get/set row also writes, for jumps
--   undo = true/false     true: a get/set menu with no default that is a setting all the same, so
--                         Undo lists it; false: its set does more than its get tells, so it's left out
-- Value items can use get()/set(v) instead of a key, plus default() to
-- support reset. A page's resetAll() runs first on Reset page. Its
-- reveal(path) picks what the page edits (one meter window) before a jump there.

local _, DUI = ...
local L = DUI.L

local Options = {}
DUI.Options = Options

-- Item tables hold English text and get translated only when drawn, since
-- one table can sit on two pages and code reads `values` directly.
function Options.Text(s)
    if type(s) == "string" then return L[s] end
    return s
end

local sections, pages = {}, {}

local KNOWN = { toggle = true, slider = true, dropdown = true, button = true, text = true, custom = true, color = true, gradient = true }
local VALUE = { toggle = true, slider = true, dropdown = true, color = true, gradient = true }
-- s = seconds, c = copper.
local UNITS = { ["%"] = true, px = true, x = true, s = true, c = true, yd = true }
Options.VALUE = VALUE

-- Runs on every page at login, so it allocates nothing for valid items.
local failErrors, failWhere, failAt
local function fail(msg) failErrors[#failErrors + 1] = failWhere .. "[" .. failAt .. "]: " .. msg end

function Options.Validate(items, defaults, errors, where)
    errors = errors or {}
    where = where or "options"
    failErrors, failWhere = errors, where
    for i, item in ipairs(items) do
        failAt = i
        local labelOk = type(item.label) == "string" or (item.type == "text" and type(item.label) == "function")
        if not KNOWN[item.type] then
            fail("unknown type " .. tostring(item.type))
        elseif not labelOk then
            fail("missing label")
        elseif item.desc ~= nil and type(item.desc) ~= "string" then
            fail("desc is not a string")
        elseif item.disabled ~= nil and type(item.disabled) ~= "function" then
            fail("disabled is not a function")
        elseif item.hidden ~= nil and type(item.hidden) ~= "function" then
            fail("hidden is not a function")
        elseif item.type == "button" then
            if type(item.func) ~= "function" then fail("button without func") end
        elseif item.type == "custom" then
            if type(item.build) ~= "function" then fail("custom without build") end
        elseif item.ends ~= nil then
            -- A bar end's menu (Options.EndRows): two switches behind one dropdown.
            local e = item.ends
            if item.type ~= "dropdown" or type(e) ~= "table" or (e.side ~= "left" and e.side ~= "right") then
                fail("ends needs a dropdown and a side")
            elseif item.key ~= e.on then
                fail("ends: key is not its angled switch")
            elseif type(DUI.DB.GetPath(defaults, e.on)) ~= "boolean" or type(DUI.DB.GetPath(defaults, e.flip or "")) ~= "boolean" then
                fail("ends: " .. tostring(e.on) .. " or " .. tostring(e.flip) .. " has no true/false default")
            end
        elseif VALUE[item.type] and (item.get or item.set) then
            if type(item.get) ~= "function" or type(item.set) ~= "function" then fail("get without set")
            elseif item.default ~= nil and type(item.default) ~= "function" then fail("default is not a function") end
        elseif item.type == "gradient" then
            fail("gradient without get and set")
        elseif VALUE[item.type] then
            local d = type(item.key) == "string" and DUI.DB.GetPath(defaults, item.key)
            if type(item.key) ~= "string" then
                fail("missing key")
            elseif d == nil then
                fail("no default for " .. item.key)
            elseif item.type == "toggle" and type(d) ~= "boolean" then
                fail(item.key .. " default is not a boolean")
            elseif item.type == "slider" then
                if type(item.min) ~= "number" or type(item.max) ~= "number" or item.min >= item.max then
                    fail(item.key .. " has a bad range")
                elseif item.step ~= nil and (type(item.step) ~= "number" or item.step <= 0) then
                    fail(item.key .. " has a bad step")
                elseif item.unit ~= nil and not UNITS[item.unit] then
                    fail(item.key .. " has an unknown unit")
                elseif type(d) ~= "number" or d < item.min or d > item.max then
                    fail(item.key .. " default is outside the range")
                end
            elseif item.type == "dropdown" then
                local values = item.values
                if item.choices then values = item.choices() end
                if type(values) ~= "table" or values[d] == nil then
                    fail(item.key .. " default is not one of the values")
                end
            elseif item.type == "color" then
                if type(d) ~= "table" or type(d[1]) ~= "number" or type(d[2]) ~= "number" or type(d[3]) ~= "number" then
                    fail(item.key .. " default is not an { r, g, b } color")
                end
            end
        end
    end
    return errors
end

function Options.ValidatePage(page, errors)
    errors = errors or {}
    if page.hidden ~= nil and type(page.hidden) ~= "function" then
        errors[#errors + 1] = tostring(page.id) .. ": hidden is not a function"
    end
    if type(page.groups) ~= "table" or #page.groups == 0 then
        errors[#errors + 1] = tostring(page.id) .. ": no groups"
        return errors
    end
    for g, group in ipairs(page.groups) do
        local at = page.id .. ".groups[" .. g .. "]"
        if type(group.label) ~= "string" then errors[#errors + 1] = at .. ": missing label" end
        if group.tab ~= nil and (type(group.tab) ~= "string" or group.tab == "") then errors[#errors + 1] = at .. ": tab is not a name" end
        Options.Validate(group.items or {}, page.defaults or {}, errors, at)
    end
    return errors
end

-- ---------------------------------------------------------------------
-- Sections and pages
-- ---------------------------------------------------------------------

-- Another addon's pages, cards and rows stay in its own section under Plugins,
-- whatever section, page or window card it asks for. page.owner is the name its
-- section goes by, nil on Daylight UI's pages.

-- The addon making the call that reached one of the functions below, or nil for
-- Daylight UI. Registering a plugin makes Daylight UI redraw a page of its own,
-- so with Daylight UI's code in between, a page it lists (id) is still its own.
local function outsider(folder, direct, id)
    if folder and (direct or not Options.IsListed(id)) then return folder end
end

-- The section of the plugin (or plain addon) called name, made when missing.
function Options.PluginSection(name)
    local P = DUI.Plugins
    local mod = DUI:GetModule(name)
    local p = P.Find(name) or mod and mod.plugin and P.Find(mod.plugin)
    local id = p and p.section or "plugin:" .. name
    local s = sections[id]
    if not s then
        s = { id = id, label = p and p.title or mod and mod.label or name, order = P.ORDER + 900, pages = {} }
        sections[id] = s
    end
    s.plugin = s.plugin or name
    return s
end

local function addSection(id, label, order)
    if not sections[id] then
        sections[id] = { id = id, label = label, order = order or 100, pages = {} }
    end
    return sections[id]
end

function Options.RegisterSection(id, label, order)
    local folder, direct
    if DUI.Plugins then folder, direct = DUI.Plugins.Maker() end
    if folder and direct then return Options.PluginSection(folder) end
    return addSection(id, label, order)
end

-- What each of Daylight UI's pages was given to show: its list of cards, and
-- each card's rows. Options.Sweep puts a page back to it, so a card another
-- addon slips into those lists never shows. Code of Daylight UI's that changes
-- a page's cards or rows later calls Options.Seal after.
local seals = {}

local function copyList(t)
    local out = {}
    for i, v in ipairs(t or {}) do out[i] = v end
    return out
end

-- A button's settings make one step for Undo. Its func is wrapped where it's
-- registered, since pages run it from more than one place.
local wrapped = setmetatable({}, { __mode = "k" })
local function wrapButtons(page)
    for _, g in ipairs(page.groups) do
        for _, item in ipairs(g.items or {}) do
            local func = item.func
            if item.type == "button" and type(func) == "function" and not wrapped[func] then
                item.func = function(...) return Options.Undo.Run(page, item, "button", func, ...) end
                wrapped[item.func] = true
            end
        end
    end
end

function Options.Seal(page)
    if page.owner then return end
    wrapButtons(page)
    local seal = { groups = page.groups, cards = copyList(page.groups), rows = {}, lists = {} }
    for _, g in ipairs(seal.cards) do
        seal.lists[g], seal.rows[g] = g.items, copyList(g.items)
    end
    seals[page] = seal
end

-- Makes list hold exactly what want does. Returns how many places were off.
local function restore(list, want)
    local off = 0
    for i = 1, math.max(#list, #want) do
        if list[i] ~= want[i] then off = off + 1 end
    end
    if off > 0 then
        for i = math.max(#list, #want), 1, -1 do list[i] = want[i] end
    end
    return off
end

-- Puts one page (every page when none is given) back to its seal. Returns how
-- many changes were undone.
function Options.Sweep(only)
    local off = 0
    for page, seal in pairs(only and { [only] = seals[only] } or seals) do
        if page.groups ~= seal.groups then page.groups, off = seal.groups, off + 1 end
        off = off + restore(page.groups, seal.cards)
        for g, rows in pairs(seal.rows) do
            if g.items ~= seal.lists[g] then g.items, off = seal.lists[g], off + 1 end
            if g.items then off = off + restore(g.items, rows) end
        end
    end
    if off > 0 then DUI.Fire("OptionsChanged") end
    return off
end

local function addPage(page, owner)
    page.owner = owner
    if owner then page.section = Options.PluginSection(owner).id end
    assert(not pages[page.id], "options page already registered: " .. tostring(page.id))
    local section = assert(sections[page.section], "unknown options section: " .. tostring(page.section))
    -- An addon's page is checked for mistakes. The pages shipped here are checked by the
    -- tests, not at every login.
    if owner then
        for _, e in ipairs(Options.ValidatePage(page)) do DUI.Print(string.format(L["Options (%s): %s"], page.id, e)) end
    end
    page.order = page.order or (#section.pages + 1) * 10
    pages[page.id] = page
    section.pages[#section.pages + 1] = page
    table.sort(section.pages, function(a, b) return a.order < b.order end)
    Options.Seal(page)
    DUI.Fire("OptionsChanged")
    return page
end

function Options.RegisterPage(page)
    local owner
    if DUI.Plugins then
        local folder, direct = DUI.Plugins.Maker()
        owner = outsider(folder, direct, page.id)
    end
    return addPage(page, owner)
end

-- A card an addon asked to put on one of Daylight UI's pages, on a Settings page
-- at the end of the addon's own section instead. Returns the page.
function Options.AddPluginCard(name, card, scope)
    local id = Options.PluginSection(name).id:gsub("^plugin:", "") .. ".added"
    local page = pages[id]
    if page then
        page.groups[#page.groups + 1] = card
        DUI.Fire("OptionsChanged")
        return page
    end
    return addPage({ id = id, label = "Settings", order = 100000, scope = scope or "general", defaults = {},
        groups = { card } }, name)
end

local function pageShown(page)
    return page.hidden == nil or page.hidden(Options.Getter(page)) ~= true
end

-- Returns nil for a hidden page so it can't be opened.
function Options.GetPage(id)
    local page = pages[id]
    if page and pageShown(page) then return page end
end

-- Sections in window order, each holding its shown pages in order.
function Options.Sections()
    local list = {}
    for _, s in pairs(sections) do
        local shown = {}
        for _, p in ipairs(s.pages) do
            if pageShown(p) then shown[#shown + 1] = p end
        end
        list[#list + 1] = setmetatable({ pages = shown }, { __index = s })
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    return list
end

-- A visible section by id, with its visible pages in order, or nil.
function Options.Section(id)
    for _, s in ipairs(Options.Sections()) do
        if s.id == id then return s end
    end
end

-- Every page, in window order.
function Options.Pages()
    local list = {}
    for _, s in ipairs(Options.Sections()) do
        for _, p in ipairs(s.pages) do list[#list + 1] = p end
    end
    local i = 0
    return function()
        i = i + 1
        local p = list[i]
        if p then return p.id, p end
    end
end

-- A module's options: { pages = { { id, label, desc?, preview?, groups } } }.
-- They get a section named after the module, with the module as scope.
-- preview lists the test parts the "Test frame" switch shows.
-- sample(parent) builds the live sample (Options/SampleStrip.lua).
-- mod.section files the pages under another section, ordered by
-- mod.pageOrder. Skins and the extra windows share the QoL section this way;
-- where the rail lists a page is Options.GROUPS (Groups.lua), not its section.
-- One page can do the same on its own with p.section and p.order. Only Daylight
-- UI's modules can: another addon's pages always go in its own section.
-- A plugin's custom row: build, update and height run under its name, so an
-- error is reported and leaves the row empty instead of breaking the page.
-- Returns a copy; the plugin's own table is left as it was.
function Options.GuardCustom(item, name)
    if type(item) ~= "table" or item.type ~= "custom" then return item end
    local copy = {}
    for k, v in pairs(item) do copy[k] = v end
    local build, update, height = item.build, item.update, item.height
    if type(build) == "function" then copy.build = function(row) DUI.SafeCallAs(name, build, row) end end
    if type(update) == "function" then copy.update = function(row) DUI.SafeCallAs(name, update, row) end end
    if type(height) == "function" then
        copy.height = function(row)
            local h
            DUI.SafeCallAs(name, function() h = height(row) end)
            return type(h) == "number" and h or nil
        end
    end
    return copy
end

-- A plugin page's sample (the live preview at the top of the page). The strip
-- needs frame, Refresh(width, room) -> height and Parts(); a plugin's may give
-- only the first two. An error, or a sample without a frame, shows no strip.
function Options.GuardSample(sample, name)
    if type(sample) ~= "function" then return nil end
    return function(parent)
        local got
        DUI.SafeCallAs(name, function() got = sample(parent) end)
        if type(got) ~= "table" or type(got.frame) ~= "table" or type(got.Refresh) ~= "function" then
            return { frame = CreateFrame("Frame", nil, parent), Refresh = function() return 0 end,
                Parts = function() return {} end }
        end
        local s = {}
        for k, v in pairs(got) do s[k] = v end
        s.Refresh = function(width, room)
            local h
            DUI.SafeCallAs(name, function() h = got.Refresh(width, room) end)
            return type(h) == "number" and h or 0
        end
        s.Parts = function()
            if type(got.Parts) ~= "function" then return {} end
            local list
            DUI.SafeCallAs(name, function() list = got.Parts() end)
            return type(list) == "table" and list or {}
        end
        return s
    end
end

function Options.RegisterModule(mod)
    local folder, direct
    if DUI.Plugins then folder, direct = DUI.Plugins.Maker() end
    local owner = mod.plugin and DUI.Plugins.Find(mod.plugin) and mod.plugin
        or (mod.plugin or mod.madeBy) and mod.name or direct and folder or nil
    if mod.windowCard and not owner then return Options.AddWindowCard(mod) end
    local section = mod.section or mod.name
    if not owner and not mod.section then addSection(mod.name, mod.label or mod.name, mod.order or 100) end
    local plugin = mod.pluginTitle or owner
    for i, p in ipairs(mod.options.pages or {}) do
        local groups, sample = p.groups, p.sample
        if plugin then
            sample = Options.GuardSample(sample, plugin)
            groups = {}
            for g, group in ipairs(p.groups or {}) do
                local copy = {}
                for k, v in pairs(group) do copy[k] = v end
                copy.items = {}
                for j, item in ipairs(type(group.items) == "table" and group.items or {}) do
                    copy.items[j] = Options.GuardCustom(item, plugin)
                end
                groups[g] = copy
            end
        end
        addPage({
            id = mod.name .. "." .. tostring(p.id), section = p.section or section, label = p.label, desc = p.desc,
            order = p.order or (mod.pageOrder or 0) + i * 10, scope = mod.name, defaults = mod.defaults or {}, groups = groups,
            preview = p.preview, sample = sample, hidden = p.hidden, fadeSection = p.fadeSection, mapKey = p.mapKey, locked = p.locked, within = p.within,
            reveal = p.reveal, onShow = p.onShow, hideLocked = p.hideLocked, resetAll = p.resetAll,
        }, owner)
    end
end

-- Smaller windows (mod.windowCard: spellbook, inspect, professions, group
-- finder, mail, social, Legacy, achievements) share one More windows page with a card
-- each, rather than a near-empty page each. Rows still read and write their
-- own module's settings through get/set/default.
Options.WINDOWS_PAGE = "windows"
local windowsPage
function Options.AddWindowCard(mod)
    local folder, direct
    if DUI.Plugins then folder, direct = DUI.Plugins.Maker() end
    if mod.plugin or mod.madeBy or (folder and direct) then
        mod.madeBy = mod.madeBy or folder
        return Options.RegisterModule(mod)
    end
    local defaults = mod.defaults or {}
    local function get(key) return DUI:Get(mod.name, key) end
    for _, p in ipairs(mod.options.pages or {}) do
        local items = {}
        for _, group in ipairs(p.groups or {}) do
            for _, e in ipairs(Options.Validate(group.items, defaults, nil, mod.name .. "." .. tostring(p.id))) do
                DUI.Print(string.format(L["Options (%s): %s"], Options.WINDOWS_PAGE, e))
            end
            for _, src in ipairs(group.items) do
                local item = {}
                for k, v in pairs(src) do item[k] = v end
                if VALUE[src.type] and not src.get then
                    item.get = function() return DUI:Get(mod.name, src.key) end
                    item.set = function(v) DUI:Set(mod.name, src.key, v) end
                    item.default = function() return DUI.DB.GetPath(defaults, src.key) end
                    item.saves = { mod.name, src.key }
                end
                if src.disabled then item.disabled = function() return src.disabled(get) end end
                if src.hidden then item.hidden = function() return src.hidden(get) end end
                items[#items + 1] = item
            end
        end
        local card = { label = p.label, desc = p.desc, items = items }
        if windowsPage then
            windowsPage.groups[#windowsPage.groups + 1] = card
            Options.Seal(windowsPage)
            DUI.Fire("OptionsChanged")
        else
            windowsPage = Options.RegisterPage({ id = Options.WINDOWS_PAGE, section = mod.section, label = "More windows",
                desc = DUI.ForGame("Spellbook, inspect, professions, group finder, mailbox, social and Legacy: each window's switch, its size and its own extras.",
                    "Spellbook, inspect, professions, group finder, mailbox, social and achievements: each window's switch, its size and its own extras."),
                order = (mod.pageOrder or 0) + 10, scope = "general", defaults = {}, groups = { card } })
        end
    end
end

-- ---------------------------------------------------------------------
-- Values, defaults, state
-- ---------------------------------------------------------------------

-- page.mapKey(key) redirects rows to other settings, e.g. the Raid page
-- editing the 10, 20 or 40 player setup. page.locked(key, item) grays a
-- row out and keeps Reset page away from it.
function Options.Key(page, key)
    if page and page.mapKey and type(key) == "string" then return page.mapKey(key) or key end
    return key
end

-- page may be nil for a standalone switch with its own get/set (Test frame).
-- A row with no setting of its own (a preview) locks with item.lockWith's.
function Options.Locked(page, item)
    return page ~= nil and page.locked ~= nil and page.locked(item.key or item.lockWith, item) == true
end

-- One cached reader per page. A fresh closure on every IsHidden/IsDisabled
-- call made garbage on each refresh and keystroke.
local getters = setmetatable({}, { __mode = "k" })
function Options.Getter(page)
    local g = getters[page]
    if not g then
        g = function(key) return DUI:Get(page.scope, Options.Key(page, key)) end
        getters[page] = g
    end
    return g
end

-- item.invert shows a switch flipped, so a "Hide X" setting can read
-- "Show X" without changing anyone's saved value.
local function saved(page, item)
    if item.get then return item.get() end
    local e = item.ends
    if e then
        return DUI.Style.EndGlyph(e.side, DUI:Get(page.scope, Options.Key(page, e.on)),
            DUI:Get(page.scope, Options.Key(page, e.flip)))
    end
    return DUI:Get(page.scope, Options.Key(page, item.key))
end

-- The choices of every bar end's menu, in order.
Options.END_VALUES = { straight = "Straight", slash = "Leans /", backslash = "Leans \\" }
Options.END_ORDER = { "straight", "slash", "backslash" }

-- A bar's two end menus, one per end, each read from and written to two
-- switches: whether that end is angled, and whether it's flipped (its bottom
-- corner out). o.name names the bar in both labels ("Cast bar"), o.left and
-- o.right are { on = key, flip = key } plus their own optional disabled,
-- hidden and note; o.disabled, o.hidden, o.note and o.since apply to both.
-- Returns the two rows, left first.
function Options.EndRows(o)
    local rows = {}
    for _, side in ipairs({ "left", "right" }) do
        local e = o[side]
        local note = (e.note and (" " .. e.note) or "") .. (o.note and (" " .. o.note) or "")
        local own, all = e.disabled, o.disabled
        local ownH, allH = e.hidden, o.hidden
        rows[#rows + 1] = {
            type = "dropdown", key = e.on, alsoKeys = { e.flip },
            ends = { side = side, on = e.on, flip = e.flip },
            label = o.name .. " " .. side .. " end", since = o.since,
            values = Options.END_VALUES, order = Options.END_ORDER,
            desc = "Straight, or angled either way. On the right end / puts the top corner out and \\ the bottom one; on the left end it's the other way round. Each end is set on its own." .. note,
            disabled = (own or all) and function(get) return (all and all(get)) or (own and own(get)) or false end or nil,
            hidden = (ownH or allH) and function(get) return (allH and allH(get)) or (ownH and ownH(get)) or false end or nil,
        }
    end
    return rows
end

function Options.Get(page, item)
    local v = saved(page, item)
    if item.invert then return v ~= true end
    return v
end

-- item.reload: some game frames are only built at login and addon code
-- can't redo that, so prompt for a reload with the core's usual prompt.
local function askReload(item)
    if DUI.EditMode and DUI.EditMode.AskReload then
        DUI.EditMode.AskReload(string.format(L["%s needs a reload to take effect. Reload now?"], Options.Label(item) or L["This setting"]))
    end
end

-- item.restart: the game only reads this at startup. Show the sentence
-- with just an Okay so it can't be missed.
local function tellRestart(item)
    DUI.Widgets.Ask({ key = "restart", text = L[item.restart], yes = OKAY or L["Okay"], no = false })
end

-- After an undo of such a row.
function Options.AskAgain(item)
    if item.reload then askReload(item) end
    if item.restart then tellRestart(item) end
end

local setRow
-- A row's change is the player's (SettingChanged's source), unless a plugin
-- writing through it already said it's its own.
local function saveRow(page, item, value)
    if DUI.WithSource then return DUI.WithSource("player", setRow, page, item, value) end
    return setRow(page, item, value)
end
function Options.Set(page, item, value)
    return Options.Undo.Run(page, item, nil, saveRow, page, item, value)
end

setRow = function(page, item, value)
    if Options.Locked(page, item) then return false end
    if item.invert then value = value ~= true end
    -- `value` is the saved value here, not the displayed (inverted) one.
    local before = (item.reload or item.restart) and saved(page, item)
    local ok
    if item.set then
        ok = item.set(value) ~= false   -- only an explicit false means refused
    elseif item.ends then
        -- Straight clears the flip too, so nothing is left saved for that end.
        local e = item.ends
        local on, flip = DUI.Style.EndFromGlyph(e.side, value)
        ok = DUI:Set(page.scope, Options.Key(page, e.flip), flip)
        ok = DUI:Set(page.scope, Options.Key(page, e.on), on) and ok
    else
        ok = DUI:Set(page.scope, Options.Key(page, item.key), value)
    end
    if ok and item.onSet then item.onSet(value) end
    if ok and before ~= value and not Options.Undo.busy then   -- an undo asks once, at its end
        if item.reload then askReload(item) end
        if item.restart then tellRestart(item) end
    end
    return ok
end

-- While a slider is dragged on a page with a preview (Options.previewer),
-- write the value quietly so only the preview redraws. The caller Sets it
-- on release. Returns false when there's no preview: Set as usual.
-- item.onRelease: a slider whose every step would be costly (the UI scale
-- resizes the whole interface) is set once, when it's let go.
function Options.Preview(page, item, value)
    if item.onRelease then return not Options.Locked(page, item) end
    if item.set or item.reload or not Options.previewer or Options.Locked(page, item) then return false end
    return Options.previewer(page, item, value) == true
end

function Options.Default(page, item)
    local d
    if item.get then
        d = item.default and item.default()
    elseif item.ends then
        local e, defaults = item.ends, page.defaults or {}
        d = DUI.Style.EndGlyph(e.side, DUI.DB.GetPath(defaults, Options.Key(page, e.on)),
            DUI.DB.GetPath(defaults, Options.Key(page, e.flip)))
    else
        d = DUI.DB.GetPath(page.defaults or {}, Options.Key(page, item.key))
    end
    if item.invert and d ~= nil then return d ~= true end
    return d
end

local function sameRGB(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for i = 1, 3 do
        if type(a[i]) ~= "number" or type(b[i]) ~= "number" or math.abs(a[i] - b[i]) > 1e-3 then return false end
    end
    return true
end

local function copyRGB(c) return { c[1], c[2], c[3] } end

-- A row with its own get and item.reset (no default) is changed while
-- item.isSet() says it holds a value. Its reset clears it to nil.
function Options.IsDefault(page, item)
    if not VALUE[item.type] then return true end
    if item.get and item.reset and item.isSet then return not item.isSet() end
    if item.get and not item.default then return true end
    local v, d = Options.Get(page, item), Options.Default(page, item)
    if type(v) == "number" and type(d) == "number" then return math.abs(v - d) < 1e-6 end
    if item.type == "gradient" and type(v) == "table" and type(d) == "table" then
        return sameRGB(v.lo, d.lo) and sameRGB(v.hi, d.hi)
    end
    if type(v) == "table" and type(d) == "table" then return sameRGB(v, d) end
    return v == d
end

local function resetItem(page, item)
    if item.get and item.reset and not item.default then
        Options.Set(page, item, nil)
        return
    end
    local d = Options.Default(page, item)
    -- Copy colors so the setting never shares the default's table.
    if item.type == "gradient" and type(d) == "table" then
        d = { lo = copyRGB(d.lo), hi = copyRGB(d.hi) }
    elseif type(d) == "table" then
        d = copyRGB(d)
    end
    Options.Set(page, item, d)
end

function Options.ResetItem(page, item)
    if Options.Locked(page, item) or Options.IsDefault(page, item) then return end
    Options.Undo.Run(page, item, "reset", resetItem, page, item)
end

local function resetPage(page)
    if page.resetAll then page.resetAll() end
    for _, group in ipairs(page.groups) do
        for _, item in ipairs(group.items) do Options.ResetItem(page, item) end
    end
end
function Options.ResetPage(page) Options.Undo.Run(page, nil, "reset", resetPage, page) end

-- ---------------------------------------------------------------------
-- Undo: the last changes made in the options window, newest first
-- ---------------------------------------------------------------------

-- While the window is open a copy of the profile's settings is kept beside it.
-- Every announced change (SettingChanged) is held against that copy, so what a
-- setting held before is known exactly: never set at all included, and with a
-- slider's quiet preview steps left out. A step is one action of the player's:
--   changes  settings saved through DUI:Set, put back the same way
--   raw      what the same action wrote straight into the same settings
--            (a frame style swaps in its own sizes), put back first
--   rows     settings kept elsewhere (one of the game's, the UI scale), put
--            back through the row's own set
-- An action that also wrote something else isn't listed: half an undo is worse
-- than none.
do
local Undo = { MAX = 20, REST = 0.5 }   -- steps kept; seconds between nudges of one row that still make one step
Options.Undo = Undo

local steps = {}          -- oldest first
local shadow              -- the copy: { general, modules, positions }, nil while the window is closed
local home                -- the live tables the list is about
local op                  -- the player's action running now
local quiet = {}          -- "scope\1path" -> a setting previewed without being saved yet, with its old value
local atLoad = {}         -- item -> the value this session started with, for rows that need a reload
local spoiled             -- when an action that can't be undone ran: the rest of it isn't listed either

local function deep(v) return DUI.DB.Copy(v) end

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) == "number" then return a == b or math.abs(a - b) < 1e-6 end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function liveOf(scope)
    if scope == "general" then return DUI.DB.General() end
    local mod = DUI:GetModule(scope)
    return mod and mod.enabled and mod.db or nil
end

local function copyOf(scope)
    if not shadow then return nil end
    if scope == "general" then return shadow.general end
    return shadow.modules[scope]
end

-- Makes copy hold what live does. out, when given, gets every place that
-- differed: { at = its keys, old, new }.
local trail = {}
local function differs(out, depth, k, old, new)
    if not out then return end
    local at = {}
    for i = 1, depth - 1 do at[i] = trail[i] end
    at[depth] = k
    out[#out + 1] = { at = at, old = old, new = deep(new) }
end
local function mirror(copy, live, out, depth)
    for k, v in pairs(live) do
        local c = copy[k]
        if type(v) == "table" and type(c) == "table" then
            trail[depth] = k
            mirror(c, v, out, depth + 1)
        elseif c ~= v then
            copy[k] = deep(v)
            differs(out, depth, k, c, v)
        end
    end
    for k, c in pairs(copy) do
        if live[k] == nil then
            copy[k] = nil
            differs(out, depth, k, c, nil)
        end
    end
end

-- How many of path's keys were there already.
local function known(t, path)
    local n = 0
    for key in string.gmatch(path, "[^%.]+") do
        if type(t) ~= "table" or t[key] == nil then break end
        t, n = t[key], n + 1
    end
    return n
end

-- Takes away the empty tables a setting's path made on its way down, past the
-- first keep keys.
local function tidy(t, path, keep)
    local at, keys = { t }, {}
    for key in string.gmatch(path, "[^%.]+") do
        local up = at[#at]
        keys[#keys + 1] = key
        at[#at + 1] = type(up) == "table" and up[key] or false
    end
    for i = #keys - 1, keep + 1, -1 do
        if type(at[i + 1]) ~= "table" or next(at[i + 1]) ~= nil then return end
        at[i][keys[i]] = nil
    end
end

local function follow(t, at, n)
    for i = 1, n do t = type(t) == "table" and t[at[i]] or nil end
    return t
end

local function overlaps(a, b)
    return a == b or a:sub(1, #b + 1) == b .. "." or b:sub(1, #a + 1) == a .. "."
end

local function previewed(scope, path)
    for _, q in pairs(quiet) do
        if q.scope == scope and overlaps(path, q.path) then return true end
    end
    return false
end

-- Undo.onChange is the window's: the button comes, goes or gets another name.
local function changed() if Undo.onChange then DUI.SafeCall(Undo.onChange) end end

local function takeCopy()
    local p = DUI.DB.Active()
    shadow = { general = deep(p.general or {}), modules = deep(p.modules or {}), positions = deep(p.positions or {}) }
    quiet = {}
end

-- Another profile, or one brought into this: nothing on the list is about it.
local function sameHome()
    local p = DUI.DB.Active()
    if home and home[1] == p.general and home[2] == p.modules then return true end
    local had = #steps > 0
    home = { p.general, p.modules }
    steps, atLoad = {}, {}
    if op then op.gone = true end
    if shadow then takeCopy() end
    if had then changed() end
    return false
end

-- Brings the copy up to date with what was written without a word. out gets
-- the differences, each with its scope ("positions" for the frames' spots).
local function sync(out)
    if not sameHome() then return end
    local p = DUI.DB.Active()
    local function part(scope, copy, live)
        local from = out and #out or 0
        mirror(copy, live, out, 1)
        for i = from + 1, out and #out or 0 do out[i].scope = scope end
    end
    part("general", shadow.general, p.general or {})
    for name, live in pairs(p.modules or {}) do
        if type(live) == "table" then
            shadow.modules[name] = shadow.modules[name] or {}
            part(name, shadow.modules[name], live)
        end
    end
    part("positions", shadow.positions, p.positions or {})
    -- A previewed setting isn't saved yet: the copy keeps what it was.
    for _, q in pairs(quiet) do
        local copy = copyOf(q.scope)
        if copy then DUI.DB.SetPath(copy, q.path, deep(q.old)) end
    end
    for i = out and #out or 0, 1, -1 do
        if previewed(out[i].scope, table.concat(out[i].at, ".")) then table.remove(out, i) end
    end
end

-- The setup guide's own preview, and a plugin saving settings, aren't the
-- player changing something here.
local function foreign()
    local D = DUI.InstallerDraft
    if D and D.Active and D.Active() then return true end
    local R = DUI.APIReport
    local source = R and R.Source and R.Source()
    return source ~= nil and source ~= "player"
end

local function newStep(page, item, kind)
    return { page = page, item = item, kind = kind, changes = {}, raw = {}, rows = {}, asks = {}, scopes = {}, wrote = {} }
end

local function pickerOpen() return ColorPickerFrame ~= nil and ColorPickerFrame:IsShown() end

local function changeOf(list, c)
    for _, was in ipairs(list) do
        if was.scope == c.scope and was.path == c.path then return was end
    end
end
local function rowOf(list, item)
    for _, r in ipairs(list) do if r.item == item then return r end end
end

-- Whether what was just done belongs to the last step.
local function joins(top, new)
    if not top or top.closed then return false end
    if top.at == GetTime() then return true end
    if new.kind == "reset" or top.kind == "reset" or new.kind == "button" or top.kind == "button" then return false end
    if top.live == "slider" and (new.item == top.item or (new.item == nil and Options.sliderHeld)) then return true end
    if top.item ~= new.item then return false end
    for _, c in ipairs(new.changes) do if not changeOf(top.changes, c) then return false end end
    for _, r in ipairs(new.rows) do if not rowOf(top.rows, r.item) then return false end end
    if top.live == "picker" then return true end
    -- Held arrow keys, or the D-pad on a slider: many small steps, one change.
    local fine = new.kind == "move" or (new.item ~= nil and new.item.type == "slider")
    return fine and not top.live and GetTime() - top.at <= Undo.REST
end

local function merge(top, new)
    for _, c in ipairs(new.changes) do
        local was = changeOf(top.changes, c)
        if was then was.new = c.new else top.changes[#top.changes + 1] = c end
    end
    for _, r in ipairs(new.raw) do
        local was
        for _, x in ipairs(top.raw) do
            if x.scope == r.scope and table.concat(x.at, "\1") == table.concat(r.at, "\1") then was = x end
        end
        if was then was.new = r.new else top.raw[#top.raw + 1] = r end
    end
    for _, r in ipairs(new.rows) do
        local was = rowOf(top.rows, r.item)
        if was then was.new, was.held = r.new, r.held else top.rows[#top.rows + 1] = r end
    end
    for item, page in pairs(new.asks) do top.asks[item] = page end
end

-- Dragged back, or the color picker canceled: nothing is left to undo.
local function nothing(s)
    for _, c in ipairs(s.changes) do if not same(c.new, c.old) then return false end end
    for _, r in ipairs(s.raw) do if not same(r.new, r.old) then return false end end
    for _, r in ipairs(s.rows) do if not same(r.new, r.old) then return false end end
    return true
end

-- The row a step is named after and the page showing it: the one the player
-- used, else the one saving what changed.
local function describe(s)
    s.row, s.shows, s.count = s.item, s.page, 0
    if s.item or s.kind == "reset" then return end
    local seen = {}
    for _, c in ipairs(s.changes) do
        local hit = Options.FindRow(c.scope, c.path)
        if hit and not seen[hit.item] then
            seen[hit.item] = true
            s.count = s.count + 1
            if not s.row then s.row, s.shows = hit.item, hit.page end
        end
    end
end

-- Runs only while a slider is held or the color picker is open. Once it's let
-- go that step is done, and the next drag is a new one.
local watch = CreateFrame("Frame")
Undo.watch = watch
local function watching()
    local top = steps[#steps]
    if top and top.live == "slider" and Options.sliderHeld then return end
    if top and top.live == "picker" and pickerOpen() then return end
    watch:SetScript("OnUpdate", nil)
    for i = #steps, 1, -1 do
        local s = steps[i]
        if s.live then
            s.live, s.closed = nil, true
            if nothing(s) then table.remove(steps, i) end
        end
    end
    changed()
end

local function commit(s)
    if s.gone then return end
    if s.dead then
        -- The rest of the same action, listed already, goes too.
        spoiled = GetTime()
        local top = steps[#steps]
        if top and top.at == spoiled then steps[#steps] = nil end
        return changed()
    end
    if (#s.changes == 0 and #s.rows == 0) or spoiled == GetTime() then return end
    local top = steps[#steps]
    if joins(top, s) then
        merge(top, s)
        if not top.item and s.item then top.item, top.page, top.kind = s.item, s.page, s.kind end
        s = top
    else
        steps[#steps + 1] = s
        if #steps > Undo.MAX then table.remove(steps, 1) end
    end
    s.at = GetTime()
    describe(s)
    local color = s.item == nil or s.item.type == "color" or s.item.type == "gradient"
    if Options.sliderHeld then s.live = "slider"
    elseif s.kind == nil and color and pickerOpen() then s.live = "picker" end
    if s.live then
        watch:SetScript("OnUpdate", watching)
    elseif nothing(s) then
        steps[#steps] = nil
    end
    changed()
end

-- Every announced change while the window is open.
local function heard(scope, path)
    if not shadow or type(scope) ~= "string" or type(path) ~= "string" or not sameHome() then return end
    local live = liveOf(scope)
    if not live then return end
    local copy = copyOf(scope)
    if not copy then
        shadow.modules[scope] = deep(live)
        return
    end
    local key = scope .. "\1" .. path
    local q = quiet[key]
    quiet[key] = nil
    local old, new = DUI.DB.GetPath(copy, path), DUI.DB.GetPath(live, path)
    -- The same value again, or one of the game's settings announced under a
    -- name that isn't in the profile.
    if same(old, new) then return end
    local c = { scope = scope, path = path, old = old, new = deep(new), keep = q and q.keep or known(copy, path) }
    DUI.DB.SetPath(copy, path, deep(new))
    if Undo.busy then return end
    if op then
        op.changes[#op.changes + 1] = c
        op.scopes[scope] = true
        return
    end
    -- From a list, an editor or a pop-up of a page's own.
    local P = DUI.OptionsPanel
    local page = P and P.Current and Options.GetPage(P.Current())
    if not page or foreign() then return end
    local hit = Options.FindRow(scope, path)
    if page.scope ~= scope and not (hit and P.Frame() and P.Frame():IsMouseOver()) then return end
    local s = newStep(page)
    s.changes[1] = c
    -- What it wrote beside the setting without a word (a meter window made
    -- along with its place in the list) can't be told from the rest.
    local above = string.match(path, "^(.*)%.[^%.]+$")
    local a, b = above and DUI.DB.GetPath(copy, above), above and DUI.DB.GetPath(live, above)
    if type(a) == "table" and type(b) == "table" then
        local out = {}
        mirror(a, b, out, 1)
        for _, r in ipairs(out) do
            if not previewed(scope, above .. "." .. table.concat(r.at, ".")) then s.dead = true end
        end
    end
    if hit and (hit.item.reload or hit.item.restart) then s.asks[hit.item] = hit.page end
    commit(s)
end
DUI.On("SettingChanged", heard)

-- Whether a row whose value isn't in the profile can be put back by its own
-- set. A menu with nothing to reset to only picks what the page shows (its
-- "Settings for"), unless undo = true says it is a setting.
local function returns(item)
    if item.undo ~= nil then return item.undo == true end
    return item.type ~= "dropdown" or item.default ~= nil
end

-- The end of Undo.Run: works out what fn (ok, ... are its results) changed.
local function finish(outer, page, item, kind, look, mark, before, want, ok, ...)
    local s = op
    local grew, listed = #s.changes > mark, false
    if item and kind == nil then
        if item.reload or item.restart then
            s.asks[item] = page
            if atLoad[item] == nil then atLoad[item] = { v = before } end
        end
        if ok and not grew and (...) == true and before ~= nil and returns(item) then
            local after = deep(Options.Get(page, item))
            -- Held until the fight ends: it will be what was asked for.
            local held = InCombatLockdown() and same(after, before)
            if held then after = deep(want) end
            if not same(before, after) then
                listed = true
                s.rows[#s.rows + 1] = { page = page, item = item, old = before, new = after, held = held }
            end
        end
    end
    if look and not s.gone then sync(not listed and s.wrote or nil) end
    if outer then
        if ok then return ... end
        return nil
    end
    op = nil
    for _, r in ipairs(s.wrote) do
        if s.scopes[r.scope] then s.raw[#s.raw + 1] = r else s.dead = true end
    end
    -- Only things written without a word, or a row that only picks what the
    -- page shows: nothing of the settings announced, so nothing to list.
    if #s.changes == 0 and #s.rows == 0 then s.dead = nil end
    if item and item.undo == false and grew then s.dead = true end
    DUI.SafeCall(commit, s)
    if ok then return ... end
end

-- Runs fn(...) as one action of the player's and lists what it changed. kind:
-- nil a row's own set (fn's arguments are page, item, value), "button",
-- "reset" or "move" (a piece dragged on the preview).
function Undo.Run(page, item, kind, fn, ...)
    if not shadow or Undo.busy then return fn(...) end
    if not op and (not page or Options.GetPage(page.id) ~= page or foreign()) then return fn(...) end
    local outer = op
    if not outer then op = newStep(page, item, kind) end
    -- A row with its own set, or a button, may write past DUI:Set.
    local look = kind == "button" or (kind == "reset" and page.resetAll ~= nil)
        or (kind == nil and item ~= nil and item.set ~= nil
            and (op.kind == "reset" or item.type == "toggle" or item.type == "dropdown"))
    local top = steps[#steps]
    if outer then
        if look and not op.gone then sync(op.wrote) end
    elseif not (Options.sliderHeld and top and top.live) then
        sync()
    end
    local before, want
    if item and kind == nil then before, want = deep(Options.Get(page, item)), (select(3, ...)) end
    return finish(outer, page, item, kind, look, #op.changes, before, want, DUI.SafeReturn(fn, ...))
end

-- A preview is about to write scope's path without saving it: what it holds
-- now is what an undo goes back to.
function Undo.Quiet(scope, path)
    if not shadow or Undo.busy then return end
    local key = scope .. "\1" .. path
    if quiet[key] then return end
    sync()
    local copy = copyOf(scope)
    if not copy then return end
    quiet[key] = { scope = scope, path = path, old = deep(DUI.DB.GetPath(copy, path)), keep = known(copy, path) }
end

-- The window opened, or closed: the list stays for the next time, the copy goes.
function Undo.Open()
    if shadow then return end
    sameHome()
    takeCopy()
end
function Undo.Close() shadow, quiet = nil, {} end

-- Everything a step wrote still holds what it wrote. Changed somewhere else
-- since (another command, the game's own options), the value before it is no
-- longer the one to go back to.
local function fresh(s)
    for _, c in ipairs(s.changes) do
        local copy = copyOf(c.scope)
        if not copy or not same(DUI.DB.GetPath(copy, c.path), c.new) then return false end
    end
    for _, r in ipairs(s.raw) do
        if not same(follow(copyOf(r.scope), r.at, #r.at), r.new) then return false end
    end
    for _, r in ipairs(s.rows) do
        local now = Options.Get(r.page, r.item)
        if same(now, r.new) then r.held = nil
        elseif not r.held and not InCombatLockdown() then return false end
    end
    return true
end

-- The step an undo would take back now, or nil.
function Undo.Peek()
    sameHome()
    if not shadow or Options.sliderHeld then return steps[#steps] end
    if #steps > 0 then sync() end
    while #steps > 0 and not fresh(steps[#steps]) do steps[#steps] = nil end
    return steps[#steps]
end

function Undo.Count() return #steps end

-- "Frame width", "Font and 12 more", "Reset page".
function Undo.Label(s)
    if s.kind == "reset" and not s.item then return L["Reset page"] end
    local name = s.row and Options.Label(s.row)
    if type(name) ~= "string" or name == "" then
        return s.page and Options.Text(Options.PageLabel(s.page.id) or s.page.label) or ""
    end
    if s.count > 1 then return string.format(L["%s and %d more"], name, s.count - 1) end
    return name
end

-- Takes back the last step and returns it. The modules hear about it as about
-- any other change, each once, when everything is back.
function Undo.Back()
    local s = Undo.Peek()
    if not s or not shadow or Options.sliderHeld then return nil end
    steps[#steps] = nil
    if steps[#steps] then steps[#steps].closed = true end
    Undo.busy = true
    local function putBack()
        for _, r in ipairs(s.rows) do Options.Set(r.page, r.item, deep(r.old)) end
        for i = #s.raw, 1, -1 do
            local r = s.raw[i]
            local t = follow(liveOf(r.scope), r.at, #r.at - 1)
            if type(t) == "table" then t[r.at[#r.at]] = deep(r.old) end
        end
        -- Twice at most: a setting that sets others as it changes could write
        -- over one already back.
        for pass = 1, 2 do
            for i = #s.changes, 1, -1 do
                local c = s.changes[i]
                local live = liveOf(c.scope)
                if live and (pass == 1 or not same(DUI.DB.GetPath(live, c.path), c.old)) then
                    DUI:Set(c.scope, c.path, deep(c.old))
                    if c.old == nil then tidy(live, c.path, c.keep) end
                end
            end
        end
    end
    local function batch() DUI.Batch(putBack) end
    if DUI.WithSource then DUI.WithSource("player", batch) else batch() end
    Undo.busy = false
    sync()
    -- Back to what the session started with needs no reload.
    for item, page in pairs(s.asks) do
        local was = atLoad[item]
        if not was or not same(Options.Get(page, item), was.v) then Options.AskAgain(item) end
    end
    changed()
    return s
end
end

-- ---------------------------------------------------------------------
-- Rows by the setting they save (DaylightUI.API's settings rows)
-- ---------------------------------------------------------------------

-- Every page in window order, hidden ones too.
local function allPages()
    local list = {}
    for _, s in pairs(sections) do list[#list + 1] = s end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.id < b.id
    end)
    local out = {}
    for _, s in ipairs(list) do
        for _, p in ipairs(s.pages) do out[#out + 1] = p end
    end
    return out
end

-- A page can file its fade rows under another section's card on General's Fade
-- page (page.fadeSection), listed there even while the page itself is hidden.
-- Another addon's pages are left out: their fades stay on their own pages.
function Options.FadePages(sectionId)
    local out = {}
    for _, p in ipairs(allPages()) do
        local own = p.section == sectionId
        if p.owner then -- not on Daylight UI's Fade page
        elseif p.fadeSection == sectionId or (own and not p.fadeSection and pageShown(p)) then out[#out + 1] = p end
    end
    return out
end

-- The setting a row saves: scope and path, and for a bar end menu its flip
-- switch third. Nil for a row that saves no one setting of its own. A row
-- with its own get and set names it with item.saves = { scope, path }.
function Options.Saves(page, item)
    if item.saves then return item.saves[1], item.saves[2] end
    if not VALUE[item.type] or item.get or type(item.key) ~= "string" then return nil end
    if item.ends then return page.scope, Options.Key(page, item.ends.on), Options.Key(page, item.ends.flip) end
    return page.scope, Options.Key(page, item.key)
end

-- page.within(path, fn): a page whose rows edit one of several things at a
-- time (the Meters page, one window) runs fn with the one path belongs to
-- picked, and puts its own pick back after. Every read and write of a found
-- row goes through here.
function Options.Within(row, fn)
    if row.page.within then return row.page.within(row.path, fn) end
    return fn()
end

local function saves(page, item, scope, path)
    local s, p, flip = Options.Saves(page, item)
    return s == scope and (p == path or flip == path)
end

-- scope .. "\1" .. path -> { page, item, group }. Built when first asked,
-- dropped when pages change. A page's keys can follow saved settings (Raid
-- 20 while it follows Raid 10), so every hit is checked again, and a miss
-- builds it again once.
local rowIndex
DUI.On("OptionsChanged", function() rowIndex = nil end)

local function buildIndex()
    rowIndex = {}
    local function put(scope, path, entry)
        if not path then return end
        local key = scope .. "\1" .. path
        local had = rowIndex[key]
        if not had or (had.item.noSearch and not entry.item.noSearch) then rowIndex[key] = entry end
    end
    for _, page in ipairs(allPages()) do
        for _, group in ipairs(page.groups or {}) do
            for _, item in ipairs(group.items or {}) do
                -- A within page's own rows change with its pick: found by asking it.
                if not page.within or item.saves then
                    local scope, path, flip = Options.Saves(page, item)
                    if scope then
                        local entry = { page = page, item = item, group = group }
                        put(scope, path, entry)
                        put(scope, flip, entry)
                    end
                end
            end
        end
    end
end

local function rowAt(scope, path, page, item, group)
    return { page = page, item = item, group = group, scope = scope, path = path }
end

local function scanWithin(page, scope, path)
    return page.within(path, function()
        for _, group in ipairs(page.groups or {}) do
            for _, item in ipairs(group.items or {}) do
                if not item.saves and saves(page, item, scope, path) then return rowAt(scope, path, page, item, group) end
            end
        end
    end)
end

-- The row that saves scope's path, as { page, item, group, scope, path }, or nil.
function Options.FindRow(scope, path)
    if type(scope) ~= "string" or type(path) ~= "string" then return nil end
    local key = scope .. "\1" .. path
    if not rowIndex then buildIndex() end
    local e = rowIndex[key]
    if e and saves(e.page, e.item, scope, path) then return rowAt(scope, path, e.page, e.item, e.group) end
    for _, page in ipairs(allPages()) do
        if page.within and page.scope == scope then
            local row = scanWithin(page, scope, path)
            if row then return row end
        end
    end
    buildIndex()
    e = rowIndex[key]
    if e and saves(e.page, e.item, scope, path) then return rowAt(scope, path, e.page, e.item, e.group) end
end

-- Every row saving one of scope's settings, in window order, one per
-- setting. target: a path picking what a within page edits (a meter window's
-- settings), else what it edits now.
function Options.Rows(scope, target)
    local out, at = {}, {}
    for _, page in ipairs(allPages()) do
        local function collect()
            for _, group in ipairs(page.groups or {}) do
                for _, item in ipairs(group.items or {}) do
                    local s, p = Options.Saves(page, item)
                    if s == scope then
                        local i = at[p]
                        if not i then
                            out[#out + 1] = rowAt(s, p, page, item, group)
                            at[p] = #out
                        elseif out[i].item.noSearch and not item.noSearch then
                            out[i] = rowAt(s, p, page, item, group)
                        end
                    end
                end
            end
        end
        if page.within and target then page.within(target, collect) else collect() end
    end
    return out
end

function Options.HasValues(page)
    if page.resetAll then return true end
    for _, group in ipairs(page.groups) do
        for _, item in ipairs(group.items) do
            if VALUE[item.type] then return true end
        end
    end
    return false
end

function Options.IsDisabled(page, item)
    if Options.Locked(page, item) then return true end
    return item.disabled ~= nil and item.disabled(Options.Getter(page)) == true
end

-- page.hideLocked hides locked rows instead of graying them (Raid 20 and 40
-- while they follow Raid 10).
function Options.IsHidden(page, item)
    if page.hideLocked and Options.Locked(page, item) then return true end
    return item.hidden ~= nil and item.hidden(Options.Getter(page)) == true
end

-- An item's displayed label, resolving label functions.
-- A row's tooltip text, with a line when a plugin holds its setting for now
-- (DaylightUI.API's Override): changing it there would seem not to stick.
function Options.Desc(page, item)
    local desc = Options.Text(item.desc)
    local R = DUI.APIReport
    local key = type(item.key) == "string" and item.key or nil
    local who = page and page.scope and key and R and R.HeldBy and R.HeldBy(page.scope, Options.Key(page, key))
    if not who then return desc end
    local line = string.format(L["%s sets this for now. Changing it here takes it back from %s."], who, who)
    if type(desc) == "string" and desc ~= "" then return desc .. "\n\n" .. line end
    return line
end

function Options.Label(item)
    if type(item.label) == "function" then return Options.Text(item.label()) end
    return Options.Text(item.label)
end

-- ---------------------------------------------------------------------
-- Search
-- ---------------------------------------------------------------------

-- Matches both the translated text and the English, since support and most
-- guides use English.
-- Each text is made lowercase once: a search goes through thousands of them on
-- every letter typed.
local low = {}
-- The English without a context ("Move up@@distance"): players never see that part.
local function english(text) return (string.gsub(text, "@@.*$", "")) end
local function both(text)
    local s = low[text]
    if not s then
        local plain, shown = english(text), L[text]
        s = string.lower(plain)
        if shown ~= plain then s = s .. "\n" .. string.lower(shown) end
        low[text] = s
    end
    return s
end

local function has(text, query)
    return type(text) == "string" and string.find(both(text), query, 1, true) ~= nil
end

-- Matches an item's label, description, button text, card title or its
-- search words (the name players know a setting by when the row doesn't
-- print it, like "paging" for the bars' page rows). Text items never match;
-- a custom item only when it names its own search words.
-- query is lowercase already.
local function matches(group, item, query)
    if item.type == "text" or (item.type == "custom" and not item.search) or item.noSearch then return false end
    return has(item.label, query) or has(item.desc, query) or has(item.text, query) or has(group.label, query)
        or has(item.search, query) or Options.MatchesPick(item, query)
end
function Options.Matches(group, item, query)
    if query == nil or query == "" then return true end
    return matches(group, item, string.lower(query))
end

local picked = setmetatable({}, { __mode = "k" })
-- A row of one thing in a pick list (W.PickList) is also found by that
-- thing's name before its own ("Action Bar 5 rows").
function Options.MatchesPick(item, query)
    local pick, label = item.pickLabel, item.label
    if type(pick) ~= "string" or type(label) ~= "string" then return false end
    local was = picked[item]
    if not was or was.pick ~= pick or was.label ~= label then
        was = { pick = pick, label = label,
            low = string.lower(english(pick) .. " " .. english(label) .. "\n" .. L[pick] .. " " .. L[label]) }
        picked[item] = was
    end
    return string.find(was.low, query, 1, true) ~= nil
end

-- ---------------------------------------------------------------------
-- NEW tags. A row with since = "<version>" is tagged while that version is
-- newer than the player's baseline: the version they updated from
-- (Options.NoteVersion), or an older one picked on Appearance. Fresh characters
-- get no tags. Searching "new" lists them all.
-- ---------------------------------------------------------------------

Options.NEW_START = "1.5.0"   -- baseline for players from before NEW tags existed

function Options.NewSince()
    local db = DUI.DB
    return db.Root().newSince or (not db.Unsaved() and Options.NEW_START or nil)
end

function Options.IsNew(item)
    local base = Options.NewSince()
    return type(item.since) == "string" and base ~= nil and DUI.IsNewerVersion(item.since, base)
end

-- If the version changed since last login, count from the old one.
function Options.NoteVersion()
    local root = DUI.DB.Root()
    local was = root.lastVersion
    if type(was) == "string" and was ~= DUI.VERSION and DUI.IsNewerVersion(DUI.VERSION, was) then root.newSince = was end
    root.lastVersion = DUI.VERSION
end
DUI.On("Login", Options.NoteVersion)

-- Every version in the patch notes, newest first, for the Home row.
function Options.NewSinceChoices()
    local values, order = { none = L["Nothing, hide the tags"] }, {}
    for _, v in ipairs(DUI.PatchNotes or {}) do
        if v.version ~= "Unreleased" then
            values[v.version] = v.version
            order[#order + 1] = v.version
        end
    end
    order[#order + 1] = "none"
    return values, order
end

-- The languages Daylight UI's text comes in, each named in its own words,
-- after Automatic (the game's language).
function Options.LanguageChoices()
    local names = {}
    for _, lang in ipairs(DUI.LANGUAGES) do names[lang[1]] = lang[2] end
    local file = DUI.LANGUAGE_FILE[DUI.CLIENT_LOCALE] or DUI.CLIENT_LOCALE
    local client = names[DUI.ShownOnAutomatic(DUI.DB.Root(), file) and file or "enUS"]
    local values = { auto = client and string.format(L["Automatic (%s)"], client) or L["Automatic"] }
    local order = { "auto" }
    for _, lang in ipairs(DUI.LANGUAGES) do
        values[lang[1]] = lang[2]
        order[#order + 1] = lang[1]
    end
    return values, order
end

-- A language's name drawn in a font that has its letters: the options' own
-- font may have no Russian, Korean or Chinese ones.
function Options.LanguageFont(locale)
    local body = DUI.Widgets.BODY
    local alphabet = DUI.OptionsTheme.ALPHABET[locale]
    if not alphabet or locale == DUI.CLIENT_LOCALE then return body end
    if alphabet == "russian" and DUI.Style.HasCyrillic(body) then return body end
    return DUI.Style.ALPHABET_FONTS[alphabet]
end

-- Typing "new" (any case, stray spaces too) also lists every row tagged NEW.
local function asksForNew(query)
    return string.lower(query):match("^%s*(.-)%s*$") == string.lower(L["NEW"])
end

-- Shared by results and counts: not a text item, matches, not hidden now. Words
-- first: asking a row whether it's hidden runs its own code.
local function found(page, group, item, query, new)
    if item.type == "text" then return false end
    if not (matches(group, item, query) or (new and Options.IsNew(item))) then return false end
    -- A pick list's rows are found whichever thing is picked, by their own rule.
    if item.pickSearch then
        return item.baseHidden == nil or item.baseHidden(Options.Getter(page)) ~= true
    end
    return not Options.IsHidden(page, item)
end

-- Old place names and the words players use for a thing, each to where it
-- lives now: a page id (every row on it), or "pageId|key" (one row). Typing
-- the start of one, three letters or more, finds those too. Keys are lower
-- case, with ">" read as a space ("General > Fade").
Options.ALIASES = {
    ["extras"] = { "QoL.qol", "QoL.scenes", "UnitFrames.extras" },
    ["quality of life"] = { "QoL.qol", "QoL.scenes" },
    ["qol"] = { "QoL.qol", "QoL.scenes" },
    ["info panel"] = { "InfoPanel.panel", "InfoPanel.map", "InfoPanel.xp", "InfoPanel.meter", "InfoPanel.data",
        "InfoPanel.databar" },
    ["general fade"] = { "fade" },
    ["general look"] = { "appearance" },
    ["general size"] = { "appearance" },
    ["general gradients"] = { "gradients" },
    ["frames"] = { "UnitFrames.player", "UnitFrames.target", "UnitFrames.party", "UnitFrames.raid" },
    ["plates"] = { "Nameplates.plates" },
    ["cdm"] = { "cdm.layout" },
    ["cooldowns"] = { "cdm.layout" },
    ["gamepad"] = { "ActionBars.controller", "ActionBars.controllerhud", "controllerlayout" },
    ["skins"] = { "Skins.skins" },
    ["gear display"] = { "Character.window|gear.names", "Character.window|gear.level", "Character.window|gear.track",
        "Character.window|gear.enchant", "Character.window|gear.gems" },
    ["colors"] = { "UnitFrames.colors" },
    ["orbs"] = { "InfoPanel.xp|xpGain" },
    ["overheal"] = { "UnitFrames.colors|colors.overheal" },
    ["personal resource"] = { "UnitFrames.personal" },
    ["combo points"] = { "UnitFrames.extras" },
    ["range"] = { "UnitFrames.extras" },
}

local function aliasText(query)
    query = string.lower(query):gsub("[>›]", " "):gsub("%s+", " ")
    return (query:match("^%s*(.-)%s*$"))
end

-- A row an alias for its page brings up: anything search could find there.
local function listable(page, group, item)
    if item.type == "text" or item.noSearch or (item.type == "custom" and not item.search) then return false end
    return not Options.IsHidden(page, item)
end

-- What the aliases the text starts point at: { [pageId] = { all = true } or
-- { [key] = true } }, or nil for none.
local function aliasTargets(query)
    local q = aliasText(query)
    if #q < 3 then return nil end
    local wanted, any = {}, false
    for name, targets in pairs(Options.ALIASES) do
        if name:sub(1, #q) == q then
            for _, t in ipairs(targets) do
                local id, key = t:match("^(.-)|(.+)$")
                id = id or t
                wanted[id] = wanted[id] or {}
                if key then wanted[id][key] = true else wanted[id].all = true end
                any = true
            end
        end
    end
    return any and wanted or nil
end

local function aliased(w, page, group, item)
    return w and (w.all or (item.key ~= nil and w[item.key])) and listable(page, group, item) or false
end

-- The aliases' rows for query, after the ones already found.
local function aliasHits(query, out)
    local wanted = aliasTargets(query)
    if not wanted then return end
    local had = {}
    for _, hit in ipairs(out) do had[hit.item] = hit.page end
    for _, page in Options.Pages() do
        local w = wanted[page.id]
        if w then
            for _, group in ipairs(page.groups) do
                for _, item in ipairs(group.items) do
                    if had[item] ~= page and aliased(w, page, group, item) then
                        had[item] = page
                        out[#out + 1] = { page = page, group = group, item = item }
                    end
                end
            end
        end
    end
end

-- Every visible setting matching query, in window order, as
-- { page, group, item }; then the rows an alias points at.
function Options.Search(query)
    local out = {}
    if query == nil or query == "" then return out end
    Options.Sweep()
    query = string.lower(query)
    local new = asksForNew(query)
    for _, page in Options.Pages() do
        for _, group in ipairs(page.groups) do
            for _, item in ipairs(group.items) do
                if found(page, group, item, query, new) then
                    out[#out + 1] = { page = page, group = group, item = item }
                end
            end
        end
    end
    aliasHits(query, out)
    return out
end

-- How well a row's name fits the text: 1 starts with it, 2 a word in it
-- starts with it, 3 holds it, 4 found some other way. Either the English
-- name or the translated one counts.
local function fit(item, q)
    local best = 4
    local label = type(item.label) == "string" and item.label or nil
    if not label then return best end
    for _, name in ipairs({ english(label), L[label] }) do
        local low = string.lower(name)
        local at = string.find(low, q, 1, true)
        if at == 1 then return 1 end
        if at then
            local word = string.find(" " .. low, "[^%w]" .. q:gsub("%p", "%%%0"))
            best = math.min(best, word and 2 or 3)
        end
    end
    return best
end

-- A new list of the same hits, best names first: one starting with the text,
-- then a word in it starting with it, then holding it, then the rest. Equal
-- fits keep their order.
function Options.Rank(hits, query)
    local q = string.lower(query or ""):match("^%s*(.-)%s*$")
    local tiers = { {}, {}, {}, {} }
    for _, hit in ipairs(hits) do
        local t = q ~= "" and fit(hit.item, q) or 4
        tiers[t][#tiers[t] + 1] = hit
    end
    local out = {}
    for _, tier in ipairs(tiers) do
        for _, hit in ipairs(tier) do out[#out + 1] = hit end
    end
    return out
end

-- Where a row lives, translated: "Group › Page · Card". The page is left out
-- when it has the group's name, the card when the hit has none. A plugin's
-- page, in no group, is under its section's name.
function Options.Path(hit)
    local page = hit.page
    local pageName = Options.Text(Options.PageLabel(page.id) or page.label or "")
    local g = Options.GroupOf and Options.GroupOf(page.id)
    local top
    if g then top = Options.Text(g.label)
    else
        for _, s in ipairs(Options.Sections()) do
            if s.id == page.section then top = Options.Text(s.label) end
        end
    end
    local path = (not top or top == "" or top == pageName) and pageName or (top .. " › " .. pageName)
    if hit.item and type(hit.item.pickLabel) == "string" then
        path = path .. " · " .. Options.Text(hit.item.pickLabel)
    end
    local card = hit.group
    if card and not card.bare and type(card.label) == "string" and card.label ~= "" then
        path = path .. " · " .. Options.Text(card.label)
    end
    return path
end

function Options.CountMatches(page, query)
    local n = 0
    local w = query ~= nil and query ~= "" and aliasTargets(query)
    w = w and w[page.id]
    local q = string.lower(query or "")
    local new = asksForNew(q)
    for _, group in ipairs(page.groups) do
        for _, item in ipairs(group.items) do
            if found(page, group, item, q, new) or aliased(w, page, group, item) then n = n + 1 end
        end
    end
    return n
end

-- ---------------------------------------------------------------------
-- Picker cards: one card for several similar things (heal indicators, bars)
-- with a "Settings for" row choosing which one the rows edit. Every choice's
-- rows stay in the card with real keys, hidden unless picked, so search,
-- Reset page, the setup guide and jumps still work. group.reveal(key)
-- selects the choice a key belongs to.
-- spec: { label, desc?, tab?, lead? (rows above the picker, shared),
--   pickDesc, pickHidden(get)?, choices = { { id, label, items } }, start? (the choice
--   it opens on; the first by default), disabled(get)?, copy = { label, desc, button, buttonDesc, fn(fromId, toId), can(id)? }? }
-- ---------------------------------------------------------------------

local function refreshPanel()
    local P = DUI.OptionsPanel
    if P and P.IsShown and P.IsShown() then P.Refresh() end
end

function Options.PickCard(spec)
    local state = { pick = spec.start or spec.choices[1].id }
    local values, order = {}, {}
    for _, c in ipairs(spec.choices) do values[c.id] = c.label; order[#order + 1] = c.id end
    local items = {}
    for _, item in ipairs(spec.lead or {}) do items[#items + 1] = item end
    local pickHidden = spec.pickHidden
    items[#items + 1] =
        { type = "dropdown", label = "Settings for", desc = spec.pickDesc, values = values, order = order,
          hidden = pickHidden,
          disabled = spec.disabled,
          get = function() return state.pick end,
          set = function(id) state.pick = id; state.from = nil; refreshPanel() end }
    local copy = spec.copy
    if copy then
        local function can(id) return copy.can == nil or copy.can(id) == true end
        items[#items + 1] = { type = "dropdown", label = copy.label, desc = copy.desc, noSearch = true,
            choices = function()
                local v, o = {}, {}
                for _, id in ipairs(order) do
                    if id ~= state.pick and can(id) then v[id] = values[id]; o[#o + 1] = id end
                end
                return v, o
            end,
            hidden = function() return not can(state.pick) end,
            disabled = spec.disabled,
            get = function() return state.from end,
            set = function(id) state.from = id; refreshPanel() end }   -- enables the Copy button
        items[#items + 1] = { type = "button", label = copy.button, text = "Copy", confirm = true, noSearch = true,
            desc = copy.buttonDesc,
            hidden = function() return not can(state.pick) end,
            disabled = function(get) return state.from == nil or (spec.disabled ~= nil and spec.disabled(get) == true) end,
            func = function()
                if state.from == nil or state.from == state.pick then return end
                copy.fn(state.from, state.pick)
                state.from = nil
            end }
    end
    local owner = {}
    for _, c in ipairs(spec.choices) do
        for _, item in ipairs(c.items) do
            local own = item.hidden
            -- Keep the original hidden() as baseHidden, the Fade page copies these rows.
            item.inPick, item.baseHidden = true, own
            item.hidden = function(get) return state.pick ~= c.id or (own ~= nil and own(get) == true) end
            if item.key then owner[item.key] = c.id end
            for _, also in ipairs(item.alsoKeys or {}) do owner[also] = c.id end
            items[#items + 1] = item
        end
    end
    local group = { label = spec.label, desc = spec.desc, tab = spec.tab, switch = spec.switch, items = items }
    -- Selects the choice a key belongs to and returns true, else does nothing.
    function group.reveal(key)
        local id = owner[key]
        if id == nil then return false end
        if state.pick ~= id then state.pick = id; state.from = nil end
        return true
    end
    function group.Picked() return state.pick end
    return group
end

-- ---------------------------------------------------------------------
-- Core pages
-- ---------------------------------------------------------------------

local function movers() return DUI.Movers end

local function moduleList()
    local names = {}
    for _, mod in DUI.Modules() do
        if mod.enabled then names[#names + 1] = L[mod.label or mod.name] end
    end
    if #names == 0 then return L["No modules loaded yet. Turn on Daylight UI modules in the AddOns list."] end
    return string.format(L["Loaded modules: %s."], table.concat(names, ", "))
end

local UNLOCK = { type = "button", label = "Move frames",
    text = function() return movers().unlocked and L["Lock"] or L["Unlock"] end,
    desc = "Shows a handle on every frame. Drag to move it; right-click a handle to reset that frame.",
    func = function()
        if movers().unlocked then movers().Lock() else movers().Unlock() end
    end }

local PREVIEW = { type = "button", label = "Preview frames",
    text = function() return DUI.testMode and L["Hide"] or L["Show"] end,
    desc = "Shows target, focus, pet, target of target and the party with sample units, and both cast bars mid-cast, "
        .. "so you can style and move them without a real target. Ends when combat starts.",
    func = function() DUI.SetTestMode(not DUI.testMode) end }

local RESET_POSITIONS = { type = "button", label = "Reset all positions", text = "Reset", confirm = true,
    desc = "Puts every frame back where it started.",
    func = function() movers().ResetAll() end }

local SETUP = { type = "button", label = "Setup guide", text = "Open",
    desc = "The guide that set this character up, to run again: a quick setup, every step page by page, or another profile.",
    func = function()
        if DUI.OptionsPanel and DUI.OptionsPanel.IsShown() then DUI.OptionsPanel.Toggle() end
        if DUI.Installer then DUI.Installer.Show() end
    end }

local TOUR = { type = "button", since = "1.6.9", label = "Take the tour", text = "Start@@action",
    desc = "A one-minute walk past what Daylight UI adds: the damage meter, buff and bag groups, moving frames and these options.",
    func = function() if DUI.Tour then DUI.Tour.Start() end end }

-- Font dropdown: ours plus shared fonts from other addons, sorted by name.
-- Built each time it opens since addons register fonts as they load.
local GENERAL_PICK = "General"

-- withGeneral (true, or the "general" choice's text) lists "General" first.
local function fontChoices(withGeneral)
    local values, order = {}, {}
    if withGeneral then
        values[DUI.Media.GENERAL] = type(withGeneral) == "string" and withGeneral or GENERAL_PICK
        order[1] = DUI.Media.GENERAL
    end
    local own, sorted = {}, {}
    for _, key in ipairs(DUI.Style.FONT_ORDER) do
        local f, drawn = DUI.Style.FONTS[key], DUI.Style.FontEntry(key)
        -- A font with no letters for this client's language says which one draws for it.
        values[key] = drawn ~= f and string.format(L["%s (in Russian: %s)"], f.label, L[drawn.label]) or f.label
        sorted[#sorted + 1] = key
        own[f.label] = true
    end
    local shared, sharedOrder = DUI.Media.List("font", own)
    for _, key in ipairs(sharedOrder) do
        values[key] = shared[key]
        sorted[#sorted + 1] = key
    end
    table.sort(sorted, function(a, b) return string.lower(values[a]) < string.lower(values[b]) end)
    for _, key in ipairs(sorted) do order[#order + 1] = key end
    return values, order
end

-- Bar texture dropdown: ours, then shared ones.
local function barChoices(withGeneral)
    local values, order = { daylight = "DaylightUI" }, { "daylight" }
    if withGeneral then
        values[DUI.Media.GENERAL] = type(withGeneral) == "string" and withGeneral or GENERAL_PICK
        table.insert(order, 1, DUI.Media.GENERAL)
    end
    local skip = DUI.Media.OwnBars(values, order)
    local shared, sharedOrder = DUI.Media.List("statusbar", skip)
    for _, key in ipairs(sharedOrder) do
        values[key] = shared[key]
        order[#order + 1] = key
    end
    return values, order
end

-- The actual name behind the General pick, e.g. "Expressway" rather than
-- "General".
local function pickName(kind, key)
    local shared = DUI.Media.SharedName(key)
    if shared then return shared end
    if kind == "font" then
        local f = DUI.Style.FONTS[key] or DUI.Style.FONTS.expressway
        return f.label
    end
    for _, b in ipairs(DUI.Media.BARS) do
        if b.key == key then return b.label end
    end
    return "DaylightUI"
end
local GENERAL_KEY = { font = "font", bar = "barTexture", back = "barBack" }

-- The rows of a custom gradient, the colors a bar (or the accent) runs through:
-- how many, then each color, a row per color shown only while counted. key is
-- the saved { count, c1 to c5 } table's path. spec: shown(get) (true while
-- its color menu is on Custom gradient), what ("health": the labels' word),
-- bar ("the health bar": the descriptions'), disabled(get), since, and
-- countLabel / colorLabels / countDesc / colorDescs to word them otherwise
-- (the accent's).
local ORDINAL = { "First", "Second", "Third", "Fourth", "Fifth" }

-- A menu of looks other addons add beside Daylight UI's own (shell styles,
-- window motions): each plugin's shows its addon's name after its label.
function Options.PluginChoices(styles, order)
    local values, keys = {}, {}
    for _, k in ipairs(order) do
        local st = styles[k]
        local label = type(st) == "table" and st.label or tostring(st)
        local owner = type(st) == "table" and st.owner
        values[k] = owner and string.format("%s (%s)", label, owner) or label
        keys[#keys + 1] = k
    end
    return values, keys
end

-- Lists of rows one after another, for a group that takes in a helper's rows.
function Options.Join(...)
    local out = {}
    for i = 1, select("#", ...) do
        for _, item in ipairs((select(i, ...))) do out[#out + 1] = item end
    end
    return out
end

function Options.StopsRows(key, spec)
    local shown = spec.shown or function() return true end
    local title = spec.what and (string.upper(string.sub(spec.what, 1, 1)) .. string.sub(spec.what, 2))
    local rows = {}
    rows[1] = { type = "slider", key = key .. ".count", min = 2, max = DUI.Style.CUSTOM_STOPS_MAX, step = 1,
        label = spec.countLabel or (title .. " gradient colors"),
        desc = spec.countDesc or ("How many colors " .. spec.bar .. " runs through, left to right, when its color is Custom gradient."),
        since = spec.since, disabled = spec.disabled,
        hidden = function(get) return shown(get) ~= true end }
    for i = 1, DUI.Style.CUSTOM_STOPS_MAX do
        rows[#rows + 1] = { type = "color", key = key .. ".c" .. i, since = spec.since, disabled = spec.disabled,
            label = spec.colorLabels and spec.colorLabels[i]
                or (title .. " gradient " .. string.lower(ORDINAL[i]) .. " color"),
            desc = spec.colorDescs and spec.colorDescs[i]
                or i == 1 and ("Where the custom gradient of " .. spec.bar .. " starts.")
                or ("The next color along the custom gradient of " .. spec.bar .. "."),
            hidden = function(get)
                return shown(get) ~= true or (i > 2 and (get(key .. ".count") or 0) < i)
            end }
    end
    return rows
end

-- Per-area media dropdown. When following General, the box shows the
-- General pick's name, and the list leads with "Expressway (General)".
-- kind: "font" | "bar" | "back". extra: more item fields.
-- extra.follows = { slot, label } for a slot with a parent
-- (Media.RegisterSlot): "General" then means the parent's pick.
function Options.MediaPick(kind, key, label, desc, extra)
    local item = { type = "dropdown", key = key, label = label, desc = desc, fallback = DUI.Media.GENERAL }
    local follows = extra and extra.follows
    local function inherited() return follows and DUI.DB.sv and DUI.Media.Pick(follows.slot) or nil end
    -- Pages are validated at file load, before settings exist. Reading them
    -- now would create the saved table too early (before Profiles.lua has
    -- migrated old profiles), so use the default.
    local function generalName()
        local k = GENERAL_KEY[kind]
        return pickName(kind, inherited() or DUI.DB.sv and DUI:Get("general", k) or DUI.DB.GENERAL_DEFAULTS[k])
    end
    item.shownAs = function(v)
        if v == DUI.Media.GENERAL then return generalName() end
    end
    local function listed() return generalName() .. " (" .. (inherited() and follows.label or GENERAL_PICK) .. ")" end
    if kind == "font" then
        item.choices = function() return fontChoices(listed()) end
        item.preview = "font"
        item.fetch = function(k)
            if k == DUI.Media.GENERAL then
                local own = inherited()
                if not own then return DUI.Style.FONT end
                k = own
            end
            return DUI.Style.FontFileOf(k)
        end
    else
        item.choices = function() return barChoices(listed()) end
        item.preview = "bar"
        item.fetch = function(k)
            if k == DUI.Media.GENERAL then k = inherited() or DUI:Get("general", GENERAL_KEY[kind]) end
            return DUI.Media.Fetch("statusbar", k) or (kind == "back" and DUI.Style.BAR.back or DUI.Style.BAR.fill)
        end
    end
    for k, v in pairs(extra or {}) do item[k] = v end
    return item
end

-- Media rows placed next to their setting, like a bar's texture under its
-- size. key is the setting (key .. "Back" for the background), what is
-- "the health bar" etc.
function Options.BarRow(key, label, what, dis)
    local item = Options.MediaPick("bar", key, label .. " texture",
        "The fill of " .. what .. ". General uses the bar texture on Look › Appearance.")
    item.disabled = dis
    return item
end
function Options.BackRow(key, label, what, dis)
    local item = Options.MediaPick("back", key .. "Back", label .. " background",
        "The empty part of " .. what .. ", behind the fill. General uses the bar background on Look › Appearance.")
    item.disabled = dis
    return item
end
-- A window's or panel's look: "Use Daylight UI global style" (path .. ".global"),
-- and under it, while it's off, the same rows General > Appearance has for
-- borders, shadows and the background, in the same order and words, saved in
-- the section's own look table (Style.LookOf). Switching it off starts the
-- section from General's values (Style.lua). extra: more rows that belong to
-- the section's own look (a border color), shown only while it's off too.
-- borderOnly: just the border and shadow rows, for a piece with no window
-- background and a Border glow menu elsewhere (nameplates).
local function lookOff(path) return function(get) return get(path .. ".global") ~= false end end

-- The Border color and Shadow color rows, each with its One color picker under
-- it. prefix: "" for General, else a look path and a dot. kind: whose border
-- the descriptions speak of (BORDER_WORDS). dis: an extra disabled rule (a
-- piece's own look switched off). Fresh tables each call, so a section can add
-- a choice of its own (the loot feed's quality color).
Options.BORDER_COLORS_SINCE = "2.4.5"
local BORDER_WORDS = {
    general = { "The color of every Daylight UI border, on frames, windows and panels: Daylight UI's own dark outline, your accent color, your class color, or a color you pick. A heavy border's band takes a darker shade of it.",
                "The color of the soft shadow around Daylight UI's frames and windows: black, your accent color, your class color, or a color you pick. A light color glows instead of shading." },
    section = { "The color of its border: Daylight UI's own dark outline, your accent color, your class color, or a color you pick. A heavy border's band takes a darker shade of it.",
                "The color of the soft shadow around it: black, your accent color, your class color, or a color you pick. A light color glows instead of shading." },
    frame = { "The color of this frame's border: Daylight UI's own dark outline, your accent color, your class color, or a color you pick. A heavy border's band takes a darker shade of it.",
              "The color of this frame's shadow: black, your accent color, your class color, or a color you pick. A light color glows instead of shading." },
    bar = { "The color of this bar's border: Daylight UI's own dark outline, your accent color, your class color, or a color you pick. A heavy border's band takes a darker shade of it.",
            "The color of this bar's shadow: black, your accent color, your class color, or a color you pick. A light color glows instead of shading." },
}
local function pickOnChoose(key, fallback)
    return function(k)
        if k ~= "custom" or not DUI.Widgets then return end
        local c = DUI:Get("general", key) or { fallback[1], fallback[2], fallback[3] }
        DUI.Widgets.PickCustom(c, function(col) DUI:Set("general", key, col) end)
    end
end
function Options.BorderColorRows(prefix, kind, dis)
    local since, words = Options.BORDER_COLORS_SINCE, BORDER_WORDS[kind] or BORDER_WORDS.section
    local function gate(own)
        if not dis then return own end
        return function(get) return dis(get) == true or (own ~= nil and own(get) == true) end
    end
    local border = { type = "dropdown", key = prefix .. "borderColor", label = "Border color", since = since,
        values = { shell = "Daylight UI", accent = "Accent color", class = "Class color", custom = "One color" },
        order = { "shell", "accent", "class", "custom" }, desc = words[1] }
    local borderCustom = { type = "color", key = prefix .. "borderCustom", label = "Custom border color", since = since,
        desc = "The border, when Border color is One color.",
        disabled = gate(function(get) return get(prefix .. "borderColor") ~= "custom" end) }
    local shadow = { type = "dropdown", key = prefix .. "shadowColor", label = "Shadow color", since = since,
        values = { black = "Black", accent = "Accent color", class = "Class color", custom = "One color" },
        order = { "black", "accent", "class", "custom" }, desc = words[2] }
    local shadowCustom = { type = "color", key = prefix .. "shadowCustom", label = "Custom shadow color", since = since,
        desc = "The shadow, when Shadow color is One color.",
        disabled = gate(function(get) return get(prefix .. "shadowColor") ~= "custom" end) }
    border.disabled, shadow.disabled = gate(nil), gate(nil)
    if kind == "general" then
        border.onPick = pickOnChoose("borderCustom", DUI.DB.GENERAL_DEFAULTS.borderCustom)
        shadow.onPick = pickOnChoose("shadowCustom", DUI.DB.GENERAL_DEFAULTS.shadowCustom)
    end
    return border, borderCustom, shadow, shadowCustom
end

-- General's Border glow rows (General > Appearance > Border glow). prefix,
-- kind and dis as in Options.BorderColorRows. collapse: the rows under Border
-- glow hide while it is Off, so a card grows by one row until a style is picked.
Options.GLOW_SINCE = "2.7.0"
Options.GLOW_LIT_SINCE = "2.8"
local GLOW_WORDS = {
    general = "Lights up the border of every Daylight UI frame and window, with a soft light around it in place of the shadow.",
}
function Options.GlowRows(prefix, kind, dis, collapse)
    local since = Options.GLOW_SINCE
    local function key(k) return prefix .. k end
    local function gate(own)
        return function(get)
            if dis and dis(get) == true then return true end
            if get(key("glow")) == "off" then return true end
            return own ~= nil and own(get) == true
        end
    end
    local function neonOff(get) return get(key("glow")) ~= "neon" end
    local hidden = collapse and function(get) return get(key("glow")) == "off" end or nil
    local size = { type = "slider", key = key("glowPx"), label = "Glow size", min = 2, max = 32, step = 1, unit = "px", since = since,
        desc = "How far the glow reaches past the border, in screen pixels.", disabled = gate(nil) }
    local strength = { type = "slider", key = key("glowAlpha"), label = "Glow strength", min = 0.05, max = 1, step = 0.05, unit = "%",
        since = since, desc = "How bright the glow is at the border's edge.", disabled = gate(nil) }
    local style = { type = "dropdown", key = key("glow"), label = "Border glow", since = since, search = "halo neon",
        values = { off = "Off", soft = "Soft@@glow", neon = "Neon" }, order = { "off", "soft", "neon" },
        desc = (GLOW_WORDS[kind] or GLOW_WORDS.general) .. " Soft is the lit border with a tight light around it; Neon is brighter and wider. "
            .. "Picking a style sets Glow size and Glow strength to that style's own. Each part can pick its own under its Border glow.",
        disabled = dis,
        -- A style's own size and strength go into the two sliders.
        onPick = function(k, page)
            local preset = DUI.ShellGlow and DUI.ShellGlow.PRESETS[k]
            if not (preset and page) then return end
            Options.Set(page, size, preset.px)
            Options.Set(page, strength, preset.a)
        end }
    local color = { type = "dropdown", key = key("glowColor"), label = "Glow color", since = since,
        values = { border = "Match the border", accent = "Accent color", class = "Class color", classGradient = "Class gradient",
                   daylight = "Daylight gradient", custom = "One color", custom2 = "Two colors" },
        order = { "border", "accent", "class", "classGradient", "daylight", "custom", "custom2" },
        desc = "What the border and its glow are lit in. Match the border follows the border's color and its gradient, and turns with it when a frame lights up (a hover, aggro). "
            .. "On Daylight UI's own dark outline it uses your accent.",
        disabled = gate(nil) }
    local custom = { type = "color", key = key("glowCustom"), label = "Custom glow color", since = since,
        desc = "The glow, when Glow color is One color, and the left end of Two colors.",
        disabled = gate(function(get) local c = get(key("glowColor")); return c ~= "custom" and c ~= "custom2" end) }
    local custom2 = { type = "color", key = key("glowCustom2"), label = "Second glow color", since = since,
        desc = "The right end of the glow, when Glow color is Two colors.",
        disabled = gate(function(get) return get(key("glowColor")) ~= "custom2" end) }
    local blend = { type = "dropdown", key = key("glowBlend"), label = "Glow blend", since = since,
        values = { normal = "Normal@@blend", bright = "Bright" }, order = { "normal", "bright" },
        desc = "Normal lays the color over what's behind it, so it shows on any scene. Bright adds its light instead: stronger on dark scenes, faint on snow and sky.",
        disabled = gate(nil) }
    local lit = { type = "toggle", key = key("glowLit"), label = "Light the border", since = Options.GLOW_LIT_SINCE,
        search = "glow lit border color",
        desc = "The border itself lights up in the glow's color. When off, the border keeps its own Border color and opacity, and only the glow around it is lit.",
        disabled = gate(nil) }
    local shadow = { type = "toggle", key = key("glowShadow"), label = "Drop shadow under the glow", since = since,
        desc = "Keeps the dark shadow under the glow, which helps frames stand out on bright scenes. When off, the glow takes the shadow's place.",
        disabled = gate(nil) }
    local core = { type = "slider", key = key("glowCore"), label = "Neon core line", min = 0, max = 1, step = 0.05, unit = "%", since = since,
        desc = "A thin white line along the middle of the border in the Neon style. At 0 there is none.", disabled = gate(neonOff) }
    local tight = { type = "slider", key = key("glowTight"), label = "Neon edge light", min = 0, max = 1, step = 0.05, unit = "%", since = since,
        desc = "The bright light hugging the border in the Neon style, inside the wide glow. At 0 there is none.", disabled = gate(neonOff) }
    if kind == "general" then
        color.onPick = pickOnChoose("glowCustom", DUI.DB.GENERAL_DEFAULTS.glowCustom)
    end
    local rows = { style, color, custom, custom2, size, strength, blend, lit, shadow, core, tight }
    for i = 2, #rows do rows[i].hidden = hidden end
    return rows
end

-- One part's own Border glow rows (a unit frame's body, power bar or portrait,
-- a bar, a window section): Same as General, Off, Soft or Neon, and with Soft
-- or Neon the part's own color, size and strength. prefix and dis as above.
-- kind words the first row's description and, for a piece that shares its
-- page with others (a frame's power bar, portrait and icons), names the piece
-- in every label. hide: the whole set is hidden while it says so (a power bar
-- inside its frame has no border of its own).
local GLOW_PART_WORDS = {
    section = "The border glow here.",
    frame = "The border glow on this frame.",
    bar = "The border glow on this bar.",
    power = "The border glow on the power bar, when it has a border of its own: under the frame or on its own.",
    portrait = "The border glow on the portrait's ring.",
    icons = "The lit border on this frame's buff and debuff icons. Small icons get the lit line only, with no light around it, and a debuff keeps its type's color.",
    buttons = "The border glow on this bar's buttons, or on its background when that has a border.",
    plates = "The border glow on nameplates.",
}
local GLOW_PART_LABELS = {
    power = { "Power bar border glow", "Power bar glow color", "Power bar custom glow color", "Power bar second glow color",
              "Power bar glow size", "Power bar glow strength" },
    portrait = { "Portrait border glow", "Portrait glow color", "Portrait custom glow color", "Portrait second glow color",
                 "Portrait glow size", "Portrait glow strength" },
    icons = { "Icon border glow", "Icon glow color", "Icon custom glow color", "Icon second glow color" },
}
-- unit: the part belongs to a unit frame that knows its unit's colors, so its
-- Glow color menu also offers them.
function Options.GlowPartRows(prefix, kind, dis, hide, unit)
    local since = Options.GLOW_SINCE
    local function key(k) return prefix .. k end
    local function plain(get)
        if hide and hide(get) == true then return true end
        local v = get(key("glowPart"))
        return v ~= "soft" and v ~= "neon"
    end
    local function gate(own)
        return function(get)
            if dis and dis(get) == true then return true end
            return own ~= nil and own(get) == true
        end
    end
    local size = { type = "slider", key = key("glowPx"), label = "Glow size", min = 2, max = 32, step = 1, unit = "px", since = since,
        desc = "How far the glow reaches past the border, in screen pixels.", disabled = dis, hidden = plain }
    local strength = { type = "slider", key = key("glowAlpha"), label = "Glow strength", min = 0.05, max = 1, step = 0.05, unit = "%",
        since = since, desc = "How bright the glow is at the border's edge.", disabled = dis, hidden = plain }
    local style = { type = "dropdown", key = key("glowPart"), label = "Border glow", since = since, search = "halo neon",
        values = { general = "Same as General", off = "Off", soft = "Soft@@glow", neon = "Neon" },
        order = { "general", "off", "soft", "neon" },
        desc = (GLOW_PART_WORDS[kind] or GLOW_PART_WORDS.section) .. " Same as General follows Look › Appearance · Border glow, and Off keeps it plain. "
            .. "Soft or Neon gives it a glow of its own, with its own color, size and strength in the rows below.",
        disabled = dis,
        -- A style's own size and strength go into the two sliders.
        onPick = function(k, page)
            local preset = DUI.ShellGlow and DUI.ShellGlow.PRESETS[k]
            if not (preset and page) then return end
            Options.Set(page, size, preset.px)
            Options.Set(page, strength, preset.a)
        end }
    local color = { type = "dropdown", key = key("glowColor"), label = "Glow color", since = since,
        values = { border = "Match the border", accent = "Accent color", class = "Class color", classGradient = "Class gradient",
                   daylight = "Daylight gradient", custom = "One color", custom2 = "Two colors" },
        order = { "border", "accent", "class", "classGradient", "daylight", "custom", "custom2" },
        desc = "What the border and its glow are lit in. Match the border follows the border's color and its gradient, and turns with it when it lights up (a hover, aggro). "
            .. "On Daylight UI's own dark outline it uses your accent.",
        disabled = dis, hidden = plain }
    if unit then
        color.values.unit = "The unit's class or reaction"
        table.insert(color.order, 5, "unit")
        color.desc = color.desc .. " The unit's class or reaction: a player's class gradient, others in friendly, neutral or hostile. "
            .. "Class color and Class gradient are your own class."
    end
    local custom = { type = "color", key = key("glowCustom"), label = "Custom glow color", since = since,
        desc = "The glow, when Glow color is One color, and the left end of Two colors.", hidden = plain,
        disabled = gate(function(get) local c = get(key("glowColor")); return c ~= "custom" and c ~= "custom2" end) }
    local custom2 = { type = "color", key = key("glowCustom2"), label = "Second glow color", since = since,
        desc = "The right end of the glow, when Glow color is Two colors.", hidden = plain,
        disabled = gate(function(get) return get(key("glowColor")) ~= "custom2" end) }
    style.hidden = hide
    local rows = { style, color, custom, custom2, size, strength }
    local names = GLOW_PART_LABELS[kind]
    if names then
        -- Small icons have no light around them, so no size or strength.
        for i = #rows, #names + 1, -1 do rows[i] = nil end
        for i, row in ipairs(rows) do row.label = names[i] end
        if #names < 5 then style.onPick = nil end
    end
    return rows
end

function Options.LookRows(path, dis, since, extra, borderOnly)
    local off = lookOff(path)
    local colors = { Options.BorderColorRows(path .. ".", "section") }
    local function row(item)
        item.since = item.since or since
        local own = item.disabled
        item.disabled = own and function(get) return (dis and dis(get) == true) or own(get) == true end or dis
        local hide = item.hidden
        item.hidden = hide and function(get) return off(get) or hide(get) == true end or off
        return item
    end
    local rows = {
        { type = "toggle", key = path .. ".global", label = "Use Daylight UI global style", since = "2.2", disabled = dis,
          desc = borderOnly and "When on, this wears the borders and shadows set on Look › Appearance. Turn it off to give it its own in the rows below."
              or "When on, this wears the borders, shadows and background set on Look › Appearance, like every Daylight UI window. Turn it off to give it its own in the rows below." },
        row({ type = "toggle", key = path .. ".heavyBorder", label = "Heavy border",
              desc = "Adds a warm band inside the black outline, lit along the top. When off, the border is a plain dark line." }),
        row({ type = "toggle", key = path .. ".gradientBorder", label = "Accent gradient border",
              desc = "When the accent color is a gradient (Daylight's, your class's or your own), the border runs along it. Needs Gradients on (Look › Gradients).",
              disabled = function()
                  local a = DUI:Get("general", "accent")
                  return (a ~= "gradient" and a ~= "classGradient" and a ~= "customGradient") or DUI.Gradients.Flat()
              end }),
        row({ type = "slider", key = path .. ".borderPx", label = "Border thickness", min = 1, max = 16, step = 1, unit = "px",
              desc = "In screen pixels, so it stays sharp at any UI scale. Heavy border needs 3 or more." }),
        row({ type = "slider", key = path .. ".cornerPx", label = "Corner rounding", min = 0, max = 24, step = 1, unit = "px",
              desc = "Rounds the corners, up to about three times the border thickness." }),
        row({ type = "slider", key = path .. ".borderAlpha", label = "Border opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "How solid the border is: at 0 it's fully see-through." }),
        row(colors[1]), row(colors[2]),
        row({ type = "slider", key = path .. ".shadowPx", label = "Shadow size", min = 0, max = 12, step = 1, unit = "px",
              desc = "How far the soft shadow around it reaches." }),
        row({ type = "slider", key = path .. ".shadowAlpha", label = "Shadow opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "How dark the shadow around it is." }),
        row(colors[3]), row(colors[4]),
    }
    if borderOnly then
        for _, item in ipairs(extra or {}) do rows[#rows + 1] = row(item) end
        return rows
    end
    -- Its own Border glow, whether or not it wears the global style.
    for _, item in ipairs(Options.GlowPartRows(path .. ".", "section", dis)) do rows[#rows + 1] = item end
    for _, item in ipairs({
        row({ type = "slider", key = path .. ".windowAlpha", label = "Background opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "How solid its background is: at 0 it's fully see-through." }),
        row({ type = "dropdown", key = path .. ".windowTint", label = "Background color",
              values = { daylight = "Daylight", class = "Class tint", custom = "One color" },
              order = { "daylight", "class", "custom" },
              desc = "The color behind it: Daylight's own dark tone, a dark tint of your class color, or a color you pick." }),
        row({ type = "color", key = path .. ".windowTintColor", label = "Custom background color",
              desc = "The background, when Background color is One color. Dark colors keep text easy to read.",
              disabled = function(get) return get(path .. ".windowTint") ~= "custom" end }),
    }) do rows[#rows + 1] = item end
    for _, item in ipairs(extra or {}) do rows[#rows + 1] = row(item) end
    return rows
end

-- Turns every section's global style back on, so every window and panel
-- matches General again. Disabled modules keep theirs, like Media.ApplyToAll.
function Options.ApplyGlobalStyle()
    for _, b in ipairs(DUI.DB.LOOKS) do
        if DUI:Get(b[1], b[2] .. ".global") == false then DUI:Set(b[1], b[2] .. ".global", true) end
    end
    -- Sections made at runtime (meter windows) aren't on the fixed list, so
    -- their owners listen for this and reset themselves.
    DUI.Fire("GlobalStyleApplied")
end
-- extra: optional fields for the row (e.g. the action bars' cdm = true).
function Options.FontRow(key, label, what, dis, extra)
    local item = Options.MediaPick("font", key, label, what .. ". General uses the font on Look › Appearance.", extra)
    item.disabled = dis
    return item
end

-- Resets every area's own pick of a kind back to General. Always enabled,
-- because a dimmed button looked broken when nothing had its own pick.
local function resetPicks(kinds, label, desc)
    return { type = "button", label = label, text = "Apply", confirm = true, desc = desc,
             func = function() for _, k in ipairs(kinds) do DUI.Media.ApplyToAll(k) end end }
end

-- A UI sound picker (Sound.KINDS): ours, the game's, or none. Picking plays
-- it once. noGame: the game has no sound for this kind.
local SOUND_VALUES = { soft = "Soft", game = "The game's own", none = "None" }
local SOUND_SOFT = { soft = "Soft", none = "None" }
local function soundKind(kind, label, desc, noGame)
    return { type = "dropdown", key = "soundKinds." .. kind, label = label, desc = desc,
             -- Then the sound sets other addons add (Sound.SETS).
             choices = function()
                 local values, order = {}, noGame and { "soft", "none" } or { "soft", "game", "none" }
                 for k, v in pairs(noGame and SOUND_SOFT or SOUND_VALUES) do values[k] = v end
                 local S = DUI.Sound
                 for _, k in ipairs(S and S.SET_ORDER or {}) do
                     local set = S.SETS[k]
                     values[k] = string.format("%s (%s)", set.label, set.owner or "?")
                     order[#order + 1] = k
                 end
                 return values, order
             end,
             fallback = "soft",
             onPick = function() if DUI.Sound then DUI.Sound.Sample(kind) end end,
             disabled = function(get) return get("sounds") == false end }
end

Options.RegisterSection("core", "General", 0)
-- The Extras section lives here rather than in QoL because skins and the
-- character, NPC and spellbook windows use it even with QoL disabled.
Options.RegisterSection("QoL", "Extras", 150)
-- Every controller setting, from the core and the modules alike. Each of its
-- pages is hidden while the game's controller mode is off, so a mouse player
-- never sees the section.
Options.RegisterSection("Controller", "Controller", 112)

-- The sunrise banner (1024 x 512, cropped to a band), assembled from
-- layers (tools/make_logo.py --layers) so it can animate a sunrise: horizon
-- lines slide in, the sun rises with a glow, then the wordmark and tagline
-- fade in and a light sweeps across. With motion off it's just shown.
Options.BANNER_W, Options.BANNER_H = 1024, 512
-- Layer boxes in banner px (x0, y0, x1, y1), as printed by make_logo.py.
Options.BANNER_LAYERS = {
    sun = { 119, 170, 345, 320 }, glow = { 60, 109, 404, 384 },
    line1 = { 121, 266, 343, 335 }, line2 = { 156, 284, 308, 349 }, line3 = { 188, 304, 276, 360 },
    title = { 417, 206, 875, 278 }, tagline = { 417, 308, 766, 333 },
}
Options.BANNER_FILES = {
    sun = "logo-sun.png", glow = "logo-sun-glow.png", line1 = "logo-line1.png", line2 = "logo-line2.png",
    line3 = "logo-line3.png", title = "logo-title.png", tagline = "logo-tagline.png",
}
Options.BANNER_HORIZON = 297   -- top of the horizon line, the sun hides below it
-- Start times in seconds. Each piece takes Motion.SLOW, the sun twice that.
Options.SUNRISE = { line3 = 0, line2 = 0.1, line1 = 0.2, sun = 0.25, glow = 0.6, title = 0.85, tagline = 1.1 }
Options.SUNRISE_SLIDE = 36            -- line slide distance, alternating sides
Options.SUNRISE_RISE = 6              -- how far the words rise while fading in
Options.SUNRISE_GLOW = { 0.85, 0.35 } -- glow peak, then resting alpha
Options.HOME_SHINE = 0.3              -- light sweep peak alpha
Options.HOME_SHINE_DUR = 1.2          -- one slow pass at the end

local function sunriseLength()
    local M = DUI.Motion
    return Options.SUNRISE.tagline + M.SLOW
end

-- Eased-out progress at time t for a piece starting at `at` lasting `dur`.
local function phase(t, at, dur)
    local p = math.max(0, math.min(1, (t - at) / dur))
    return 1 - (1 - p) ^ 3
end

-- Places every layer as it is t seconds into the sunrise.
local function placeSunrise(sr, t)
    local M = DUI.Motion
    local w = sr:GetWidth()
    if type(w) ~= "number" or w <= 0 then w = (DUI.OptionsPanel and DUI.OptionsPanel.CONTENT_WIDTH) or 600 end
    local s = w / Options.BANNER_W
    local top = sr.crop[1] * Options.BANNER_H
    local L, S = Options.BANNER_LAYERS, Options.SUNRISE
    local function lay(tex, box, dx, dy, k)
        k = k or 1
        local cx, cy = (box[1] + box[3]) / 2 + dx, (box[2] + box[4]) / 2 + dy
        local bw, bh = (box[3] - box[1]) * k, (box[4] - box[2]) * k
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", sr, "TOPLEFT", (cx - bw / 2) * s, -(cy - bh / 2 - top) * s)
        tex:SetSize(bw * s, bh * s)
    end
    sr.clip:SetHeight((Options.BANNER_HORIZON - top) * s)
    for i, key in ipairs({ "line1", "line2", "line3" }) do
        local p = phase(t, S[key], M.SLOW)
        local from = (i % 2 == 0 and 1 or -1) * Options.SUNRISE_SLIDE
        lay(sr.pieces[key], L[key], from * (1 - p), 0)
        sr.pieces[key]:SetAlpha(p)
    end
    local rise = phase(t, S.sun, 2 * M.SLOW)
    lay(sr.pieces.sun, L.sun, 0, (Options.BANNER_HORIZON - L.sun[2]) * (1 - rise))
    local up, down = phase(t, S.glow, M.SLOW), phase(t, S.glow + M.SLOW, M.NORMAL)
    local peak, rest = Options.SUNRISE_GLOW[1], Options.SUNRISE_GLOW[2]
    lay(sr.pieces.glow, L.glow, 0, 0, 0.7 + 0.3 * up)
    sr.pieces.glow:SetAlpha(peak * up + (rest - peak) * down)
    for _, key in ipairs({ "title", "tagline" }) do
        local p = phase(t, S[key], M.SLOW)
        lay(sr.pieces[key], L[key], 0, Options.SUNRISE_RISE * (1 - p))
        sr.pieces[key]:SetAlpha(p)
    end
    sr.t = t
end

-- Sunrise banner frame showing the crop band ({ top, bottom } fractions).
-- Height = width / 2 * band. sr.Play() runs it from the start, sr.Place(t)
-- jumps to t seconds. The setup guide's welcome shows it; Home reuses its art.
function Options.NewSunrise(parent, crop)
    local M = DUI.Motion
    local sr = CreateFrame("Frame", nil, parent)
    sr.crop = crop
    sr.sky = sr:CreateTexture(nil, "BACKGROUND")
    sr.sky:SetTexture(DUI.MEDIA .. "logo-sky.png")
    sr.sky:SetTexCoord(0, 1, crop[1], crop[2])
    sr.sky:SetAllPoints(sr)
    sr.pieces = {}
    local function piece(key, owner, layer, blend)
        local tex = owner:CreateTexture(nil, layer)
        tex:SetTexture(DUI.MEDIA .. Options.BANNER_FILES[key])
        if blend then tex:SetBlendMode(blend) end
        sr.pieces[key] = tex
    end
    piece("glow", sr, "BORDER", "ADD")
    -- The sun's frame is clipped at the horizon so it rises from behind it.
    sr.clip = CreateFrame("Frame", nil, sr)
    sr.clip:SetPoint("TOPLEFT", sr, "TOPLEFT", 0, 0)
    sr.clip:SetPoint("TOPRIGHT", sr, "TOPRIGHT", 0, 0)
    sr.clip:SetClipsChildren(true)
    piece("sun", sr.clip, "ARTWORK")
    sr.front = CreateFrame("Frame", nil, sr)
    sr.front:SetAllPoints(sr)
    for _, key in ipairs({ "line1", "line2", "line3", "title", "tagline" }) do piece(key, sr.front, "ARTWORK") end
    sr.shine = sr.front:CreateTexture(nil, "OVERLAY")
    sr.shine:SetTexture(DUI.MEDIA .. "glow.png")
    sr.shine:SetBlendMode("ADD")
    sr.shine:Hide()
    sr.key = {}
    function sr.Place(t) placeSunrise(sr, t or sr.t or sunriseLength()) end
    -- Start from an empty sky, otherwise the finished banner flashes first.
    -- Begin one frame later so a slow window-opening frame can't eat the
    -- start. Repeated calls before then only start it once.
    function sr.Play()
        local length = sunriseLength()
        if not M.On() then return placeSunrise(sr, length) end
        M.Tween(sr.key, 0, 0, 0)
        placeSunrise(sr, 0)
        if sr.waiting then return end
        sr.waiting = true
        C_Timer.After(0, function()
            sr.waiting = nil
            if sr:IsVisible() then sr.Run() else placeSunrise(sr, length) end
        end)
    end
    function sr.Run()
        local length = sunriseLength()
        -- Tween hands over eased values (out cubic). Undo that here so each
        -- piece can time itself in plain seconds.
        M.Tween(sr.key, 0, length, length, function(v)
            placeSunrise(sr, length * (1 - (1 - v / length) ^ (1 / 3)))
        end, function()
            sr.shine:SetHeight(sr:GetHeight() or 200)
            M.Sweep(sr.shine, sr, { width = (sr:GetWidth() or 600) * 0.3, dur = Options.HOME_SHINE_DUR,
                alpha = Options.HOME_SHINE, key = sr.shine })
        end)
    end
    sr:SetScript("OnSizeChanged", function() sr.Place() end)
    sr.Place(M.On() and 0 or sunriseLength())
    return sr
end

-- Home's quick actions, run from its first slab exactly as these buttons run.
-- Copies with a key of their own, so search finds them on Home and a jump
-- lights them there; Home's slab draws them, never a card (drawnBy).
local function homeQuick(item, key)
    local copy = {}
    for k, v in pairs(item) do copy[k] = v end
    copy.key, copy.drawnBy = key, "home"
    return copy
end
Options.HOME_QUICK = { homeQuick(PREVIEW, "quick.preview"), homeQuick(UNLOCK, "quick.unlock"),
    homeQuick(RESET_POSITIONS, "quick.reset"), homeQuick(SETUP, "quick.setup"), homeQuick(TOUR, "quick.tour") }
Options.ModuleList = moduleList

-- Home's whole first screen (Options/Home.lua), stretched past the page's
-- margins to the content area's edges; Language and New options follow below.
local HOME_SCENE = {
    type = "custom", label = "",
    build = function(row)
        row.home = Options.NewHome(row)
        row.home:SetPoint("TOPLEFT", row, "TOPLEFT", -DUI.OptionsPanel.CONTENT_LEFT, 0)
    end,
    update = function(row) row.home.Paint() end,
    height = function(row)
        local P = DUI.OptionsPanel
        local card = row:GetParent()
        local w = card and card:GetWidth()
        if type(w) ~= "number" or w <= 0 then w = P.ContentWidth() end
        local f = P.Frame()
        local h = f and f:GetHeight()
        if type(h) ~= "number" or h <= 0 then h = P.SIZE[2] end
        row.home.Fit(w + P.CONTENT_LEFT + P.CONTENT_RIGHT, h - 2 * P.OUTLINE)
        return row.home:GetHeight()
    end,
}

Options.RegisterPage({
    id = "home", section = "core", label = "Home", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "A soft, minimal interface.", bleed = true,
    groups = {
        { label = "", bare = true, items = { HOME_SCENE } },
        { label = "Quick actions", items = Options.HOME_QUICK },
    },
})

local generalColors = { Options.BorderColorRows("", "general") }
-- Themes other addons add (API.lua's me.AddTheme): Daylight's own card, then
-- one card each, drawn in its look. A click asks first, then applies it. The
-- row is hidden until an addon adds one.
Options.THEME_CARD_H = 100   -- a card: its picture (62), the gap and the name row
Options.THEME_COLS = 3

local function themeKeys()
    local keys = { "daylight" }
    for _, t in ipairs(DUI.APIReport and DUI.APIReport.Themes() or {}) do keys[#keys + 1] = t.key end
    return keys
end

local function themeEntry(key)
    for _, t in ipairs(DUI.APIReport and DUI.APIReport.Themes() or {}) do if t.key == key then return t end end
end

local function askTheme(key)
    local W, L = DUI.Widgets, DUI.L
    local t = themeEntry(key)
    local text = t and string.format(L["Use the %s look? It changes your accent, fonts, bar textures, borders, shadows and sounds. You can change any of them after."], t.label)
        or L["Put Daylight UI's own look back? Your accent, fonts, bar textures, borders, shadows and sounds go back to how they came."]
    W.Ask({ key = "theme", text = text, yes = L["Apply"], onYes = function() DUI.API.ApplyTheme(key) end })
end

local THEMES = {
    type = "custom", label = "", noSearch = true, since = "2.5.6",
    hidden = function() return #themeKeys() <= 1 end,
    build = function(row) row.themeSig = nil end,
    update = function(row)
        local keys = themeKeys()
        local width = row:GetWidth()
        if type(width) ~= "number" or width <= 0 then width = (DUI.OptionsPanel and DUI.OptionsPanel.CONTENT_WIDTH) or 600 end
        width = width - 2 * DUI.Widgets.PAD
        local sig = math.floor(width) .. ":" .. table.concat(keys, ",")
        if row.themeSig ~= sig then
            row.themeSig = sig
            if row.picker then row.picker:Hide() end
            local Cards = DUI.InstallerCards
            row.picker = Cards.Picker(row, {
                keys = keys, cols = Options.THEME_COLS, height = Options.THEME_CARD_H, width = width,
                label = function(k) local t = themeEntry(k); return t and t.label or "Daylight" end,
                maker = function(k)
                    local t = themeEntry(k)
                    return t and string.format(DUI.L["by %s"], t.owner) or DUI.L["built in"]
                end,
                draw = function(c, k, w, h) Cards.Draw.theme(c, k, w, h) end,
                get = function()
                    for _, k in ipairs(keys) do if DUI.APIReport.ThemeInUse(k) then return k end end
                end,
                set = function(k) askTheme(k) end,
            })
            row.picker:SetPoint("TOPLEFT", row, "TOPLEFT", DUI.Widgets.PAD, -6)
            for k, c in pairs(row.picker.cards) do
                local t = themeEntry(k)
                if t and t.desc then c.tooltip = { t.label, t.desc } end
            end
        end
        row.picker.Refresh()
    end,
    height = function(row) return (row.picker and row.picker.height or Options.THEME_CARD_H) + 12 end,
}

Options.RegisterPage({
    id = "appearance", section = "core", label = "Appearance", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "The look shared by everything Daylight UI draws.",
    groups = {
        { label = "Themes", wide = true, items = { THEMES } },
        { label = "Classic theme", items = {
            { type = "toggle", key = "classicTheme", label = "Classic theme", reload = true, since = "3.6.0",
              search = "classic fantasy bronze metal brown old school theme",
              desc = "Painted bronze borders on plain dark brown, in place of Daylight UI's own dark frames. "
                  .. "Border and accent colors and glows you picked before are put aside while it's on, and come back when you turn it off. Shows after a /reload." },
        } },
        { label = "Language", items = {
            { type = "dropdown", label = "Daylight UI's language", since = "2.2.5", reload = true, undo = true,
              search = "Language Translation",
              desc = "The language of Daylight UI's own text: these options, the setup guide and its frames. "
                  .. "The game's own text, such as spell and item names, stays in your game's language. Shows after a /reload.",
              choices = Options.LanguageChoices, preview = "font", fetch = Options.LanguageFont,
              get = function() return DUI.DB.Root().language or "auto" end,
              set = function(v)
                  local root = DUI.DB.Root()
                  root.language = v ~= "auto" and v or nil
                  DUI.AllowAutomatic(root)
              end },
        } },
        { label = "Font", items = {
            { type = "dropdown", key = "font", label = "Font", choices = fontChoices, fallback = "expressway",
              preview = "font", fetch = function(key)
                  return DUI.Media.Fetch("font", key) or (DUI.Style.FontEntry(key) and DUI.Style.FontEntry(key).file)
              end,
              desc = "Used by all Daylight UI text, except where a frame's own page picks another font. Game font is the client's own, "
                  .. "including a font you've replaced it with. Fonts other addons share (SharedMedia) are listed with them, A to Z." },
            resetPicks({ "font" }, "Use this font everywhere",
                "The font above shows everywhere at once, except where a frame's own page or the window font below picks another. "
                    .. "This puts every one of those back on the font above."),
            Options.MediaPick("font", "windowFont", "Window font",
                "The text in Daylight UI's windows (character, spellbook, professions, bags, quest journal) "
                    .. "and the game's windows it restyles. General uses the font above."),
            { type = "toggle", key = "localFont", label = "Use my language's font",
              hidden = function() return not DUI.DB.NonLatinClient() end,
              desc = "Uses the game's own font in place of Daylight UI's fonts, which only have Latin letters. "
                  .. "The options window changes after /reload." },
            { type = "toggle", key = "gameText", label = "Use this font for the game's text", reload = true,
              hidden = function(get) return get("font") == "game" or DUI.DB.UseLocalFont() end,
              desc = "Puts this font on the game's own text as well: menus, tooltips, quest text, popups, nameplate names. "
                  .. "Sizes and outlines stay the game's. It's put on once as you log in, so a change here, "
                  .. "or a new font above, shows on the game's text after a /reload." },
            { type = "dropdown", key = "textOutline", label = "Text outline",
              values = { OUTLINE = "Thin", THICKOUTLINE = "Thick", [""] = "None" }, order = { "OUTLINE", "THICKOUTLINE", "" },
              desc = "A dark edge around the letters on Daylight UI's frames, so text stays readable over a busy world. Combat text has its own (Buffs and alerts › Combat text)." },
            { type = "toggle", key = "textShadow", label = "Text shadow", desc = "A small soft drop shadow under text. Combat text has its own (Buffs and alerts › Combat text)." },
            { type = "dropdown", key = "numbers", label = "Health and power numbers",
              values = DUI.Health.NUMBERS, order = DUI.Health.NUMBER_ORDER,
              desc = "How health and power numbers are written on unit frames, extra texts and nameplates. "
                  .. "Percents stay as they are." },
            { type = "dropdown", key = "distance", label = "Distances",
              values = { yards = "Yards", meters = "Meters@@distance" }, order = { "yards", "meters" },
              desc = "How far things are, in yards (the game's own unit) or meters: the quest marker and arrow, "
                  .. "the ranged bar, the nameplate view distance and spell ranges and descriptions in tooltips." },
        } },
        { label = "Names", items = {
            { type = "toggle", key = "rpNames", label = "Roleplay names", since = "1.6.5",
              hidden = function() return type(AddOn_TotalRP3) ~= "table" end,
              desc = "Players with a Total RP 3 profile show by their roleplay name on unit frames, nameplates, the threat meter "
                  .. "and windows. Each frame's First and last names switch still picks first name or full name." },
        } },
        { label = "Bars", items = {
            { type = "dropdown", key = "barTexture", label = "Bar texture", choices = barChoices, fallback = "daylight",
              preview = "bar", fetch = function(key) return DUI.Media.Fetch("statusbar", key) or DUI.Style.BAR.fill end,
              desc = "The fill of every bar: health, power, cast bars, swing timers, experience, the damage meter, nameplates and more, "
                  .. "except where a frame's own page picks another. Textures other addons share (SharedMedia) are listed after ours." },
            { type = "dropdown", key = "barBack", label = "Bar background", choices = barChoices, fallback = "daylight",
              preview = "bar", fetch = function(key) return DUI.Media.Fetch("statusbar", key) or DUI.Style.BAR.back end,
              desc = "The empty part behind every bar's fill, tinted in the bar's color, except where a frame's own page picks another." },
            resetPicks({ "bar", "back" }, "Use these textures everywhere",
                "The textures above show on every bar at once, except where a frame's own page or the window bars below pick another. "
                    .. "This puts every one of those back on the textures above."),
            Options.MediaPick("bar", "windowBar", "Window bar texture",
                "The fill of the bars in Daylight UI's windows: reputation, skills, professions, pet experience, quest objectives. "
                    .. "They keep their round shape. General uses the bar texture above."),
            Options.MediaPick("back", "windowBack", "Window bar background",
                "The empty part behind the bars in Daylight UI's windows. General uses the bar background above."),
        } },
        { label = "Size", items = {
            { type = "slider", label = "UI scale", min = DUI.Pixel.SCALE_MIN, max = DUI.Pixel.SCALE_MAX, step = 0.01,
              unit = "x", free = true, snapTo = function() return DUI.Pixel.perfect end, since = "1.7.4", onRelease = true,
              get = function() return DUI.Pixel.UIScale() or UIParent:GetScale() end,
              set = function(v) DUI.Pixel.SetUIScale(v) end,
              default = function() return DUI.Pixel.GameScale() or UIParent:GetScale() end,
              desc = "The size of the whole interface, the game's windows too. Daylight UI keeps it the same when the game "
                  .. "changes its own (a new resolution, another monitor), so your frames stay where you put them. "
                  .. "It takes the place of the game's UI scale setting, for every character on this account." },
            { type = "dropdown", label = "Play area", since = "2.4.5", undo = false,   -- it may bring frames in too
              choices = function() return DUI.Movers.PlayAreaChoices() end,
              get = function() return DUI.Movers.PlayAreaShape() end,
              set = function(v) DUI.Movers.SetPlayArea(v) end,
              default = function() return "full" end,
              hidden = function()
                  local _, keys = DUI.Movers.PlayAreaChoices()
                  return #keys <= 1
              end,
              desc = "On a very wide screen, keeps every Daylight UI frame, window and ready-made layout inside a narrower part "
                  .. "of it, in the middle, so nothing ends up at the far edges. Full screen uses the whole width. "
                  .. "It's for every character on this account." },
            { type = "slider", key = "scale", label = "Daylight UI scale", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "Makes every Daylight UI frame and window bigger or smaller. To size one frame alone, unlock the frames and scroll over it." },
            { type = "slider", key = "fontScale", label = "Text scale", min = 0.7, max = 1.6, step = 0.05, unit = "x",
              desc = "Makes all text on Daylight UI's frames bigger or smaller, on top of each frame's own text size." },
        } },
        { label = "Color", items = Options.Join({
            { type = "dropdown", key = "accent", label = "Accent color", values = DUI.Style.ACCENTS,
              order = DUI.Style.ACCENT_ORDER,
              desc = "The highlight color: Daylight's own quiet tone, the Daylight gradient, your class's color or its gradient (from the Gradients page), or one of your own.",
              onPick = function(k)
                  if k ~= "custom" or not DUI.Widgets then return end
                  local c = DUI:Get("general", "accentColor") or { DUI.Style.ACCENT[1], DUI.Style.ACCENT[2], DUI.Style.ACCENT[3] }
                  DUI.Widgets.PickCustom(c, function(col) DUI:Set("general", "accentColor", col) end)
              end },
            { type = "color", key = "accentColor", label = "Custom accent color",
              desc = "Your own accent, when Accent color is Custom color.",
              hidden = function(get) return get("accent") == "customGradient" end,
              disabled = function(get) return get("accent") ~= "custom" end },
        }, Options.StopsRows("accentGradient", { since = "1.9.2",
                shown = function(get) return get("accent") == "customGradient" end,
                countLabel = "Gradient colors", countDesc = "How many colors your custom gradient runs through, left to right.",
                colorLabels = { "First color", "Second color", "Third color", "Fourth color", "Fifth color" },
                colorDescs = { "Where your custom gradient starts.", "The next color along your custom gradient.",
                    "The next color along your custom gradient.", "The next color along your custom gradient.",
                    "The next color along your custom gradient." } }), {
            { type = "slider", key = "accentSoftness", label = "Color softness", min = 0, max = 0.8, step = 0.05, unit = "%",
              desc = "Eases your accent color toward gray for a gentler look." },
            { type = "slider", key = "brightness", label = "Bar brightness", min = 0.4, max = 1, step = 0.05, unit = "%",
              desc = "Dims every bar color." },
        }) },
        { label = "Borders and shadows", items = {
            { type = "dropdown", key = "shellStyle", label = "Shell style", since = "2.5.6",
              choices = function() return Options.PluginChoices(DUI.Style.SHELL_STYLES, DUI.Style.SHELL_STYLE_ORDER) end,
              fallback = "daylight",
              hidden = function() return #DUI.Style.SHELL_STYLE_ORDER <= 1 end,
              desc = "How the border, corners and shadow of every Daylight UI frame and window are drawn. "
                  .. "Styles other than Daylight come from addons you have installed." },
            { type = "toggle", key = "heavyBorder", label = "Heavy border",
              desc = "Adds a warm band inside the black outline, lit along the top. When off, the border is a plain dark line." },
            { type = "toggle", key = "gradientBorder", label = "Gradient window borders",
              desc = "When the accent color is a gradient (Daylight's, your class's or your own), every Daylight UI border runs along it: windows, panels, frames and nameplates. Needs Gradients on (Look › Gradients).",
              disabled = function(get)
                  local a = get("accent")
                  local plugin = DUI.Style.PLUGIN_ACCENTS[a]
                  return (a ~= "gradient" and a ~= "classGradient" and a ~= "customGradient" and not (plugin and not plugin.one))
                      or DUI.Gradients.Flat()
              end },
            { type = "slider", key = "borderPx", label = "Border thickness", min = 1, max = 16, step = 1, unit = "px",
              desc = "In screen pixels, so it stays sharp at any UI scale. Heavy border needs 3 or more." },
            { type = "slider", key = "cornerPx", label = "Corner rounding", min = 0, max = 24, step = 1, unit = "px",
              desc = "Rounds the corners, up to about three times the border thickness." },
            { type = "slider", key = "borderAlpha", label = "Border opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "How solid the borders around Daylight UI's frames and windows are: at 0 they're fully see-through." },
            generalColors[1], generalColors[2],
            { type = "slider", key = "shadowPx", label = "Shadow size", min = 0, max = 12, step = 1, unit = "px",
              desc = "How far the soft shadow around Daylight UI's frames and windows reaches." },
            { type = "slider", key = "shadowAlpha", label = "Shadow opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "How dark the shadow around Daylight UI's frames and windows is." },
            generalColors[3], generalColors[4],
        } },
        { label = "Border glow", items = Options.GlowRows("", "general") },
        { label = "Windows", items = {
            { type = "slider", key = "windowAlpha", label = "Window background opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "How solid every window and panel is: bags, character, spellbook, NPC, group finder, the game's windows Daylight UI restyles, "
                  .. "chat, the info panel, the quest box and the buff bars. At 0 they're fully see-through. One with Use Daylight UI global style off keeps its own." },
            { type = "dropdown", key = "windowTint", label = "Window background color", since = "1.8.4",
              values = { daylight = "Daylight", class = "Class tint", custom = "One color" },
              order = { "daylight", "class", "custom" },
              desc = "The color behind every window and panel: Daylight's own dark tone, a dark tint of your class color, or a color you pick.",
              onPick = function(k)
                  if k ~= "custom" or not DUI.Widgets then return end
                  local c = DUI:Get("general", "windowTintColor") or { DUI.Style.BACKGROUND[1], DUI.Style.BACKGROUND[2], DUI.Style.BACKGROUND[3] }
                  DUI.Widgets.PickCustom(c, function(col) DUI:Set("general", "windowTintColor", col) end)
              end },
            { type = "color", key = "windowTintColor", label = "Custom window background color", since = "1.8.4",
              desc = "The window background, when Window background color is One color. Dark colors keep text easy to read.",
              disabled = function(get) return get("windowTint") ~= "custom" end },
            { type = "button", since = "2.2", label = "Apply global style everywhere", text = "Apply", confirm = true,
              desc = "Turns Use Daylight UI global style back on for every window and panel, so they all match the borders, shadows and background here.",
              func = function() Options.ApplyGlobalStyle() end },
        } },
        { switch = "motion", label = "Motion", items = {
            { type = "toggle", key = "motion", label = "Motion effects",
              desc = "Windows glide in and out, tooltips fade in, a spell's icon pops when it's ready, gold and XP count up. When off, everything snaps into place." },
            { type = "dropdown", key = "windowMotion", label = "Window motion", since = "2.5.6",
              choices = function() return Options.PluginChoices(DUI.Motion.WINDOW_MOTIONS, DUI.Motion.WINDOW_MOTION_ORDER) end,
              fallback = "glide",
              hidden = function() return #DUI.Motion.WINDOW_MOTION_ORDER <= 1 end,
              disabled = function(get) return get("motion") == false end,
              desc = "How Daylight UI's windows move as they open and close. Motions other than Glide come from addons "
                  .. "you have installed. Needs Motion effects (Look › Appearance)." },
            { type = "dropdown", key = "buttonGlow", label = "Main button glow",
              choices = function() return DUI.Motion.GlowChoices("Off") end,
              disabled = function(get) return get("motion") == false end,
              desc = "The soft light moving round the main button of a Daylight UI window (Accept, Complete, Send...), in the style you pick, or Off for none. Needs Motion effects (Look › Appearance)." },
            { type = "toggle", key = "portraitFlare", label = "Window icon flare", since = "1.8.3",
              disabled = function(get) return get("motion") == false end,
              desc = "A halo and a ring of embers light the round icon at the top of a window as it opens. Needs Motion effects (Look › Appearance)." },
            { type = "toggle", key = "smoothBars", label = "Smooth bars",
              disabled = function(get) return get("motion") == false end,
              desc = "Bars glide to their new value instead of jumping. Needs Motion effects (Look › Appearance)." },
        } },
        { switch = "sounds", label = "Sound", items = {
            { type = "toggle", key = "sounds", label = "Soft UI sounds",
              desc = "Quiet, soft clicks for windows, menus and toggles, in place of the game's own. When off, you hear the game's own sounds everywhere." },
            soundKind("windows", "Windows open & close",
                "Opening and closing windows: bags, character, spellbook, quest log, the game menu and Daylight UI's own windows."),
            soundKind("clicks", "Menu & tab clicks",
                "Clicking menu buttons, tabs and pages, in the game's windows and in /dui."),
            soundKind("toggles", "Option toggles",
                "Switching an option on or off in /dui."),
            soundKind("snaps", "Snap when placing frames",
                "A frame dropped in unlock mode, a spell placed in the Cooldown Manager editor, a click-cast bound. The game has no sound of its own for these.",
                true),
            soundKind("confirms", "Confirmations",
                "A soft chime when talents are applied, a talent set is switched, a spell is learned at a trainer or a letter is sent.",
                true),
            -- Saved on the quest tracker (Quests.sound), which plays it.
            { type = "toggle", label = "Quest ready chime",
              desc = "A soft, warm chime when a tracked quest is ready to hand in.",
              get = function() return DUI:Get("Quests", "sound") ~= false end,
              set = function(v) DUI:Set("Quests", "sound", v == true) end,
              default = function() return true end,
              hidden = function() local m = DUI:GetModule("Quests") return not (m and m.enabled) end,
              disabled = function(get) return get("sounds") == false end },
        } },
        { label = "New options", items = {
            { type = "dropdown", label = "Show NEW on options added since", noSearch = true,
              desc = "Rows added after this version carry a NEW tag as you go through the pages. Search for new to list them all.",
              choices = Options.NewSinceChoices,
              get = function() return Options.NewSince() or "none" end,
              set = function(v)
                  DUI.DB.Root().newSince = v
                  local P = DUI.OptionsPanel
                  if P and P.IsShown and P.IsShown() then P.Refresh() end
              end },
        } },
    },
})

-- Bar animation (BarFx.lua): one card for the bars a page owns, each bar's
-- settings in its own module. spec = { module, choices = { { id, label, base,
-- kind, gate } } (only a health bar reacts to hits and heals), gate = fn(get) (true = the bar is off; a choice's own gate
-- wins), read = fn(key)
-- (where a preview reads; the module's own settings when nil), pickHidden
-- (hides the "Settings for" pick), tab, desc (the card's own line) }. One
-- choice is a plain card, more get a "Settings for" pick. Each choice starts
-- with a sample bar wearing its settings.
local BARFX_PREVIEW_H = 14
local function barFxItems(spec, c)
    local base, gate = c.base, c.gate or spec.gate
    local function off(get) return DUI:Get("general", "motion") == false or (gate ~= nil and gate(get) == true) end
    local function none(get) return off(get) or get(base .. "style") == "none" end
    local read = spec.read or function(key) return DUI:Get(spec.module, key) end
    local cfg = function(key) return read(base .. key) end
    return {
        { type = "custom", label = "", noSearch = true, fits = true, lockWith = base .. "style",
          build = function(row)
              row.sample = DUI.BarFx.Sample(row, { c.kind }, { bare = true, height = BARFX_PREVIEW_H, cfg = function() return cfg end })
              -- Spans the row by its anchors, so it fits any width.
              local f, bar = row.sample.frame, row.sample.bars[1]
              f:ClearAllPoints()
              f:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -8)
              f:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -8)
              f:SetHeight(BARFX_PREVIEW_H)
              bar:ClearAllPoints()
              bar:SetAllPoints(f)
          end,
          update = function(row) row.sample.Apply() end,
          height = function() return BARFX_PREVIEW_H + 16 end },
        { type = "dropdown", key = base .. "style", label = c.label .. " animation", since = "1.8.5",
          choices = function() return DUI.BarFx.Choices(c.kind == "power") end, fallback = "none",
          disabled = off,
          desc = "How the bar moves. Flow rolls the bar's colors along it; Tide swells softly through it and surges with every heal and hit." ..
                 (c.kind == "power" and " By power type picks one that suits mana, rage or energy." or "") ..
                 " Needs Motion effects (Look › Appearance)." },
        { type = "slider", key = base .. "speed", label = "Animation speed", min = 0.25, max = 3, step = 0.05, unit = "x", since = "1.8.5",
          disabled = none, desc = "How fast the animation moves. 1x is its usual pace." },
        { type = "toggle", key = base .. "flip", label = "Flip direction", since = "2.4.3",
          disabled = none, desc = "Mirrors the animation end to end, as it looks on a bar that fills the other way." },
        { type = "slider", key = base .. "strength", label = "Animation strength", min = 0.1, max = 1, step = 0.05, unit = "%", since = "1.8.5",
          disabled = none, desc = "How strongly the animation shows over the bar's own fill. Lower blends it in softly." },
        { type = "dropdown", key = base .. "colors", label = "Animation colors", since = "1.8.5",
          values = { bar = "The bar's own", accent = "Accent color", class = "Class colors", custom = "Custom colors" },
          order = { "bar", "accent", "class", "custom" },
          disabled = none, desc = "The colors the animation moves: the ones the bar already has, your accent, your class's pair, or two of your own." },
        { type = "color", key = base .. "colorA", label = "First color", since = "1.8.5",
          hidden = function(get) return get(base .. "colors") ~= "custom" end, disabled = none,
          desc = "One end of the custom pair." },
        { type = "color", key = base .. "colorB", label = "Second color", since = "1.8.5",
          hidden = function(get) return get(base .. "colors") ~= "custom" end, disabled = none,
          desc = "The other end of the custom pair." },
        { type = "toggle", key = base .. "react", label = "React to hits and heals", since = "1.8.5",
          hidden = function() return c.kind ~= "health" end, disabled = none, desc = "Animations that react (Tide, Daybreak) move with every heal and hit. When off, they keep their steady pace." },
        { type = "slider", key = base .. "reactSize", label = "Reaction size", min = 0.25, max = 2, step = 0.05, unit = "x", since = "1.8.5",
          hidden = function() return c.kind ~= "health" end, disabled = function(get) return none(get) or get(base .. "react") == false end,
          desc = "How big a reaction is. The game doesn't say how big a hit or heal was, so every one moves the same." },
    }
end

function Options.BarFxCard(spec)
    local label, desc = "Bar animation", spec.desc or "Bars that move: their colors roll along them and react to the fight."
    if #spec.choices == 1 then
        return { label = label, desc = desc, tab = spec.tab, items = barFxItems(spec, spec.choices[1]) }
    end
    local choices = {}
    for i, c in ipairs(spec.choices) do choices[i] = { id = c.id, label = c.label, items = barFxItems(spec, c) } end
    return Options.PickCard({ label = label, desc = desc, tab = spec.tab, since = "1.8.5", choices = choices,
        pickDesc = "Which of this page's bars the rows below set.", pickHidden = spec.pickHidden })
end

-- Fade page: global switches, then each module's fade rows (Fade.HubGroups,
-- copies sharing the same settings), added once module pages exist.
local fadePage = Options.RegisterPage({
    id = DUI.Fade.HUB_PAGE, section = "core", label = "Fade", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "Every part's fade in one place. Each is the same setting as on that part's own page.",
    resetAll = function() DUI.Fade.ResetAll() end,
    groups = {
        DUI.Fade.GroupsCard(),
        { label = "Everywhere", items = {
            -- Sets every part to "Only when something changes". Reads on only if all are.
            { type = "toggle", label = "Show everything only when something changes",
              desc = "Sets Visible to Only when something changes on every part that has it: gone out of a fight, back in one, and back for a moment when it changes. Turned off, each goes back to what it was before. Each part's own Visible on its page still works on its own.",
              get = function() return DUI.Fade.AllFloat() end,
              set = function(v) DUI.Fade.SetAllFloat(v == true) end,
              default = function() return false end },
            { type = "toggle", key = "fadeIn", label = "Fade in on login",
              desc = "After a login or /reload the UI starts invisible and glides in. Anything set to fade ends faded." },
            -- Sets every card's own switch below. Reads on only if all are.
            { type = "toggle", key = "fadeOpenWorldOnly", label = "Fade only in the open world",
              desc = "In dungeons, raids, battlegrounds and arenas, everything set to fade stays shown, as if its fade were Never. It fades again once you're back outside. Each card below has its own switch, to keep some parts fading in there.",
              get = function() return DUI.Fade.AllOpenWorldOnly() end,
              set = function(v) DUI.Fade.SetAllOpenWorldOnly(v == true) end,
              default = function() return false end },
            { type = "toggle", key = "fadeOnFlight", since = "2.2.1", label = "Fade everything on a flight path",
              desc = "While a flight master flies you somewhere, the whole UI slowly fades away so you can watch the world go by. Point at a part to see it. It all comes back as you land; the flight timer stays." },
        } },
    },
})
DUI.On("Login", function()
    for _, group in ipairs(DUI.Fade.HubGroups()) do fadePage.groups[#fadePage.groups + 1] = group end
    Options.Seal(fadePage)
end)

-- Damage numbers page: the game's own floating numbers (DamageText.lua).
local DT = DUI.DamageText

local function damageFontChoices()
    local values, order = fontChoices()
    values.auto = "Automatic"
    table.insert(order, 1, "auto")
    return values, order
end

Options.DamageFontChoices = damageFontChoices

local PRESETS = { game = "Game default", soft = "Soft", punchy = "Punchy", clean = "Clean", custom = "Custom" }

local function motion(key, label, min, max, desc, disabled)
    return { type = "slider", key = "damage." .. key, label = label, min = min, max = max, step = 0.1,
             desc = desc, disabled = disabled, hidden = function() return DT.Has(key) ~= true end }
end

local function show(what, label, desc)
    return { type = "toggle", label = label, desc = desc,
             get = function() return DT.Shown(what) == true end,
             set = function(v) DT.SetShown(what, v) end,
             default = function() return DT.ShownDefault(what) end,
             hidden = function() return DT.Shown(what) == nil end }
end

Options.RegisterPage({
    id = "damage", section = "core", label = "Damage numbers", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "The game's numbers that pop off what you hit and heal. Hits and heals on you: Buffs and alerts › Combat text.",
    sample = function(parent) return DT.Sample(parent) end,
    groups = {
        { label = "Style", items = {
            { type = "dropdown", label = "Damage number preset", values = PRESETS, order = DT.PRESET_ORDER,
              get = function() return DT.Preset() end,
              set = function(v) DT.SetPreset(v) end,
              default = function() return "game" end,
              hidden = function() return DT.Has("spread") ~= true end,
              desc = DUI.ForGame("Game default sends the numbers straight up. Soft drifts them out to the sides, Punchy flings them wide off the target, "
                  .. "Clean keeps them tight and close, out of the way in a raid. Moving a slider below makes it Custom.",
                  "Game default drifts the numbers out to the sides. Punchy flings them wide off the target, "
                  .. "Clean keeps them tight and close, out of the way in a raid. Moving a slider below makes it Custom.") },
            { type = "dropdown", key = "damage.font", label = "Damage number font", choices = damageFontChoices, fallback = "auto",
              preview = "font", fetch = function(key)
                  if key == "auto" then return DUI.GameFonts.DamageWanted() or DUI.GameFonts.ClientFont() end
                  return DUI.Media.Fetch("font", key) or (DUI.Style.FontEntry(key) and DUI.Style.FontEntry(key).file)
              end,
              restart = "You must restart the game for the new damage numbers font to take effect.",
              desc = "Automatic is your Appearance font. "
                  .. "The sample above shows it at once; the numbers in the world change after you restart the game." },
            motion("size", "Damage number size", 0.5, 2.5, "How big the numbers are. 1 is the game's own size."),
        } },
        { label = "Motion", desc = "The game's own settings for how the numbers leave the target.", items = {
            motion("spread", "Damage number spread", 0, 5, DUI.ForGame("How far the numbers fly out to the sides. At 0 they go straight up, the game's own way.",
                "How far the numbers fly out to the sides. 1 is the game's own way, at 0 they go straight up.")),
            -- The game moves only numbers that fly out sideways: at spread 0 it
            -- ignores the start distance.
            motion("height", "Damage number start distance", 0, 5,
                "How far from the target the numbers start. Needs a spread above 0: numbers going straight up always start at the target.",
                function()
                    local spread = DUI:Get("general", "damage.spread")
                    return type(spread) == "number" and spread <= 0
                end),
        } },
        { label = "Which numbers", desc = "The game's own switches.", items = {
            show("damage", "Damage you deal", "The numbers over what you hit."),
            show("healing", "Healing you do", "The green numbers over who you heal."),
            show("pet", "Your pet's damage", "The numbers over what your pet or totems hit."),
        } },
    },
})

Options.RegisterPage(DUI.CombatText.Page(Options))

-- Gradients page: paint options, then a card per group with a row per pair.
-- Rebuilt when a module registers a pair later. Classes this client doesn't
-- have get no rows.
local NO_SUCH_CLASS = DUI.IS_RETAIL and {} or { DEATHKNIGHT = true, DEMONHUNTER = true, MONK = true, EVOKER = true }

local function gradientGroups()
    local G = DUI.Gradients
    local flat = function() return G.Flat() end
    local groups = { { label = "Gradient settings", items = {
        { type = "toggle", key = "gradients.off", invert = true, label = "Gradients",
          desc = "When off, every bar, border and highlight uses one flat color instead of two blended ones. The colors below still pick that color: the middle of each pair." },
        { type = "dropdown", key = "gradients.palette", label = "Gradient palette",
          values = G.PaletteValues(), order = G.PALETTE_ORDER,
          desc = "Picks a whole set of colors at once. Colors you changed yourself are kept; a row's reset button sets it back to the palette." },
        { type = "dropdown", key = "gradients.orientation", label = "Gradient direction", disabled = flat,
          values = G.ORIENTATIONS, order = G.ORIENTATION_ORDER,
          desc = "Which way the color runs along a bar." },
        { type = "toggle", key = "gradients.invert", label = "Invert gradients", disabled = flat,
          desc = "Swaps the ends: light to dark instead of dark to light." },
        { type = "button", label = "Reset all colors", text = "Reset", confirm = true,
          desc = "Sets every pair back to the palette's colors. Gradient direction and Invert gradients are kept.",
          disabled = function() return not G.AnyChanged() end, func = G.ResetAll },
    } } }
    for _, group in ipairs(G.GROUPS) do
        local items = {}
        for _, key in ipairs(G.Keys(group.id)) do
            if not NO_SUCH_CLASS[key] then
                items[#items + 1] = G.Item(key)
            end
        end
        if #items > 0 then groups[#groups + 1] = { label = group.label, desc = group.desc, items = items } end
    end
    return groups
end

local gradientPage = Options.RegisterPage({
    id = "gradients", section = "core", label = "Gradients", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "The two-color pairs behind the gradient accent, bars, cast bars, reputation and more, wherever a gradient is picked.",
    groups = gradientGroups(),
})
DUI.On("GradientsRegistered", function()
    gradientPage.groups = gradientGroups()
    Options.Seal(gradientPage)
end)

Options.RegisterPage({
    id = "layout", section = "core", label = "Layout", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "Where things sit on your screen.",
    groups = {
        { label = "Moving frames", items = {
            PREVIEW,
            UNLOCK,
            { type = "toggle", key = "gridSnap", label = "Snap to grid",
              desc = "Shows a grid while frames are unlocked, and snaps them to it." },
            { type = "toggle", key = "magnet", label = "Snap to other frames",
              desc = "While moving frames, edges and centers line up with other frames. Hold Shift to drop anywhere." },
            RESET_POSITIONS,
        } },
        { label = "Beta", items = {
            { type = "toggle", key = "hidePTRButton", invert = true, label = "Show the issue reporter",
              hidden = function() return not (DUI.PTRButton and DUI.PTRButton.Available()) end,
              desc = "Blizzard's bug-report button and the quest feedback box that test clients show. When off, they're hidden. Only on beta and PTR." },
        } },
    },
})

-- Controller > Layout. Only in the game's controller mode, where the loot
-- window moves.
Options.RegisterPage({
    id = "controllerlayout", section = "Controller", label = "Layout", order = 30,
    scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "Where the loot window opens while you play with a controller.",
    hidden = function() return not DUI.Pad.Features() end,
    groups = {
        { label = "Loot window", items = {
            { type = "toggle", key = "padLootHigh", label = "Loot window in the upper middle", since = "2.8.3",
              desc = "Opens the loot window in the upper middle of the screen, clear of the controller bars, or where you moved its handle in unlock mode. When off, the game opens it at the hidden mouse pointer." },
        } },
    },
})
