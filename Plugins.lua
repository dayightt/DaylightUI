-- Plugins are other people's addons built on top of DaylightUI, like ElvUI
-- plugins (whole feature suites welcome). A plugin registers once with
-- DaylightUI.RegisterPlugin and then adds one or more modules
-- (DaylightUI:RegisterModule with plugin = its name). Their settings are saved
-- in profiles and share strings like the built-in ones, and their pages go in
-- the plugin's own section of the options window, under a Plugins heading in
-- the sidebar with its own icon and color. General > Plugins lists every
-- plugin and profile pack, credited to its author.
--
-- DUI.API is the version promise to plugin authors: minor goes up when
-- something is added, major only when something promised changes or is
-- removed. A plugin states what it needs (needs = { 1, 0 }). One that needs
-- a newer version, or was made for another major, stays off with one line in
-- chat instead of an error.
--
-- DaylightUI:RegisterPlugin("MyPlugin", {
--     -- title, author, version, website, desc default to the .toc fields
--     -- (Title, Author, Version, X-Website, Notes). addon = its folder,
--     -- when that differs from the plugin's name. The .toc Title must read
--     -- "My Plugin (DaylightUI Plugin)" (Plugins.TAG).
--     needs = { 1, 0 },
--     icon = "Interface\\AddOns\\MyPlugin\\icon.png",   -- white on transparent, tinted with color
--     color = { 0.4, 0.8, 0.6 },                         -- or "66cc99"
--     short = "Mine",                                    -- its one-word name in the sidebar
--     blurb = "One line for the sidebar tooltip.",
-- })
-- DaylightUI:RegisterModule("MyPluginBars", { plugin = "MyPlugin", label = "Bars", options = ..., OnEnable = ... })

local ADDON_NAME, DUI = ...
local L = DUI.L

local Plugins = {}
DUI.Plugins = Plugins

DUI.API = { major = 1, minor = 33 }

Plugins.ORDER = 2000 -- plugin sections go after all built-in ones (News is 1000), under their heading
Plugins.list, Plugins.order = {}, {}

local function str(v) return type(v) == "string" and v ~= "" and v or nil end

-- A mistake by a plugin author: raise an error naming the call, pointing at their file.
local function pluginError(text) error("DaylightUI.RegisterPlugin: " .. text, 3) end

-- A .toc field with color codes stripped (titles often have them).
local function meta(addon, field)
    local get = C_AddOns and C_AddOns.GetAddOnMetadata
    local ok, v = pcall(get or error, addon, field)
    if not ok or type(v) ~= "string" then return nil end
    v = string.gsub(string.gsub(v, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
    return str(strtrim(v))
end

-- needs: a major number, { major, minor }, or "major.minor". Missing means
-- the first API (1.0), so a plugin that never said turns off once major moves.
function Plugins.ParseNeeds(needs)
    if type(needs) == "number" then return { math.floor(needs), 0 } end
    if type(needs) == "string" then
        local a, b = string.match(needs, "^(%d+)%.?(%d*)$")
        if a then return { tonumber(a), tonumber(b) or 0 } end
    end
    if type(needs) == "table" and type(needs[1]) == "number" then
        return { math.floor(needs[1]), type(needs[2]) == "number" and math.floor(needs[2]) or 0 }
    end
    return { 1, 0 }
end

-- Whether a plugin needing { major, minor } runs on this version. Returns
-- true, or false and a reason for the player.
function Plugins.Fits(needs, title)
    local api = DUI.API
    if needs[1] == api.major and needs[2] <= api.minor then return true end
    if needs[1] > api.major or (needs[1] == api.major and needs[2] > api.minor) then
        return false, string.format(L["%s needs a newer DaylightUI: update DaylightUI to use it."], title)
    end
    return false, string.format(L["%s was made for an older DaylightUI and is off: look for an update of it."], title)
end

-- Every plugin's .toc Title reads "Name (DaylightUI Plugin)", so players can tell
-- in the AddOns list and on download sites what needs Daylight UI. Inside
-- Daylight UI the tag is left off: its section already sits under Plugins.
Plugins.TAG = "(DaylightUI Plugin)"

-- Every plugin's .toc also says "## Category: DaylightUI Plugins" and names its own
-- folder as its Group. The AddOns list only reads Category from the addon at the top
-- of a group, and the game may file an addon that depends on DaylightUI under
-- DaylightUI's row by itself, where the heading is lost.
Plugins.CATEGORY = "DaylightUI Plugins"

-- The title without the tag, and whether the tag was there.
function Plugins.SplitTitle(title)
    local bare = string.match(title, "^(.-)%s*%(%s*[Dd]aylight%s?[Uu][Ii]%s+[Pp]lugin%s*%)$")
    if bare and bare ~= "" then return bare, true end
    return title, false
end

-- Only real plugins run. An addon that requires Daylight UI is a plugin, and its
-- name in the AddOns list must carry the tag; the DaylightUI_ folder names belong
-- to Daylight UI alone, so nothing else can pass for part of it. A refused addon
-- still loads (the client loads it before Daylight UI can say no), but what it
-- asks of Daylight UI does nothing, with one line in chat. Addons that only use
-- Daylight UI when it's there aren't plugins and aren't held to the name.

-- The folders Daylight UI ships (the core and its modules, as .pkgmeta packs
-- them) and the developer's own.
Plugins.OWN = { DaylightUI = true, DaylightUI_Dev = true,
    DaylightUI_UnitFrames = true, DaylightUI_ActionBars = true, DaylightUI_InfoPanel = true,
    DaylightUI_Buffs = true, DaylightUI_Tooltip = true, DaylightUI_QoL = true, DaylightUI_Nameplates = true,
    DaylightUI_Skins = true, DaylightUI_Chat = true, DaylightUI_Bags = true, DaylightUI_Quests = true,
    DaylightUI_AuctionHouse = true, DaylightUI_Procs = true, DaylightUI_Languages = true }

function Plugins.Own(folder) return Plugins.OWN[folder] == true end

-- The addon folder a call into Daylight UI came from: the first one on the
-- stack that isn't Daylight UI's own (a plugin's function run by Daylight UI's
-- code is still the plugin). Nil when the stack can't be read.
function Plugins.Caller()
    if type(debugstack) ~= "function" then return nil end
    local stack = debugstack(2, 40, 0)
    if type(stack) ~= "string" or DUI.IsSecret(stack) then return nil end
    for folder in string.gmatch(stack, "[Aa][Dd][Dd][Oo][Nn][Ss][/\\]([^/\\\"%]]+)[/\\]") do
        if not Plugins.Own(folder) then return folder end
    end
    return nil
end

-- How many of Daylight UI's functions are running inside a plugin's wrap right
-- now. The hooks count it, so Plugins.Starter can tell a wrap passing a call
-- along from a plugin making the call.
Plugins.passing = 0

-- Reads a stack, innermost call first, for the addon folder that started the
-- call; second, whether it called Daylight UI directly. loading: one of Daylight
-- UI's own files being loaded counts as Daylight UI, whoever had it loaded.
local function startedBy(stack, loading)
    if type(stack) ~= "string" or DUI.IsSecret(stack) then return nil end
    local passes, direct = Plugins.passing, true
    local fromHooks, passing = false, false
    for line in string.gmatch(stack, "[^\n]+") do
        local folder, file = string.match(line, "[Aa][Dd][Dd][Oo][Nn][Ss][/\\]([^/\\\"%]]+)[/\\]([^\"%]:]+)")
        if folder then
            if Plugins.Own(folder) then
                if loading and string.find(line, "in main chunk", 1, true) then return nil end
                fromHooks = folder == ADDON_NAME and file == "API.lua"
                passing = false
                if not fromHooks then direct = false end
            elseif not passing then
                if not (fromHooks and passes > 0) then return folder, direct end
                passes = passes - 1
                passing = true
            end
        end
    end
    return nil
end

-- The addon folder that started the call being made, or nil when Daylight UI
-- or the player did. A plugin's wrap around one of Daylight UI's functions is
-- on the stack whenever that function runs, whoever called it, so a wrap that
-- only passes the call along isn't the one that started it. Read innermost
-- first: plugin frames reached straight from the hooks, one run for each
-- wrapped function still running, are wraps. Any other plugin frame started it.
function Plugins.Starter()
    if type(debugstack) ~= "function" then return nil end
    return (startedBy(debugstack(2, 60, 0)))
end

-- The addon folder whose code makes an options page or a module, and whether it
-- made the call itself rather than through one of Daylight UI's functions. Nil
-- for Daylight UI, also when a plugin only made the game load one of its modules.
function Plugins.Maker()
    if type(debugstack) ~= "function" then return nil end
    return startedBy(debugstack(3, 60, 0), true)
end

local told = {} -- folder -> true once its line was said

-- A saved profile is the player's: a plugin can add one, never replace or
-- delete one. Nil when Daylight UI or the player is making the change, else why
-- not, with one line in chat for each plugin.
function Plugins.KeepsProfiles()
    local folder = Plugins.Starter()
    if not folder then return nil end
    if not told[folder] then
        told[folder] = true
        local bare = Plugins.SplitTitle(meta(folder, "Title") or folder)
        DUI.Print(string.format(L["%s tried to change or remove a saved profile. A plugin can add a profile, never replace or delete one, so nothing was changed."], bare))
    end
    return L["a plugin can add a profile, never replace or delete one"]
end

-- Whether an addon lists Daylight UI among the addons it can't run without. The
-- client's docs give one string back, older clients one per addon: both are read.
local function requiresUs(folder)
    local get = C_AddOns and C_AddOns.GetAddOnDependencies
    if type(get) ~= "function" then return false end
    local got = { DUI.SafeReturn(get, folder) }
    if not got[1] then return false end
    for i = 2, table.maxn(got) do
        local v = got[i]
        if type(v) == "string" then
            for name in string.gmatch(v, "[^,%s]+") do
                if name == ADDON_NAME then return true end
            end
        end
    end
    return false
end

local judged = {} -- folder -> false (runs) or the line said in chat

-- Why the addon at folder is refused, or nil when it runs.
function Plugins.WhyRefused(folder)
    if not folder or Plugins.Own(folder) then return nil end
    local why = judged[folder]
    if why == nil then
        local title = meta(folder, "Title")
        local bare, tagged = Plugins.SplitTitle(title or folder)
        why = false
        if string.lower(string.sub(folder, 1, #ADDON_NAME + 1)) == string.lower(ADDON_NAME) .. "_" then
            why = string.format(L["%s is in a folder named like Daylight UI's own (%s), so Daylight UI doesn't run it."],
                bare, folder)
        elseif not tagged and requiresUs(folder) then
            why = string.format(L["%s isn't named as a Daylight UI plugin, so Daylight UI doesn't run it. Its name in the AddOns list should read \"%s %s\"."],
                bare, bare, Plugins.TAG)
        end
        judged[folder] = why
        if why then DUI.Print(why) end
    end
    return why or nil
end

-- Why the addon calling right now is refused, or nil.
function Plugins.Refused()
    return Plugins.WhyRefused(Plugins.Caller())
end

local function color(v)
    if type(v) == "table" and type(v[1]) == "number" and type(v[2]) == "number" and type(v[3]) == "number" then
        return { v[1], v[2], v[3] }
    end
    local hex = type(v) == "string" and string.match(v, "^#?(%x%x%x%x%x%x)$")
    if hex then
        return { tonumber(string.sub(hex, 1, 2), 16) / 255, tonumber(string.sub(hex, 3, 4), 16) / 255,
                 tonumber(string.sub(hex, 5, 6), 16) / 255 }
    end
end

-- Called as DaylightUI.RegisterPlugin(name, spec) or
-- DaylightUI:RegisterPlugin(name, spec), like RegisterModule. Returns the plugin.
function Plugins.Register(name, spec, extra)
    if name == DUI then name, spec = spec, extra end
    if not str(name) then pluginError("the plugin needs a name (a string)") end
    if Plugins.list[name] then pluginError(string.format("there's a plugin called %s already", name)) end
    if spec ~= nil and type(spec) ~= "table" then pluginError("the second argument is a table of what it is") end
    spec = spec or {}
    local addon = str(spec.addon) or name
    local tocTitle, tagged = meta(addon, "Title"), false
    if tocTitle then tocTitle, tagged = Plugins.SplitTitle(tocTitle) end
    local p = {
        name = name, addon = addon,
        title = Plugins.SplitTitle(str(spec.title) or tocTitle or name),
        -- Only judged when the .toc can be read: that's the name players see.
        untagged = tocTitle ~= nil and not tagged,
        unfiled = tocTitle ~= nil and (meta(addon, "Category") ~= Plugins.CATEGORY
            or (meta(addon, "Group") or addon) ~= addon),
        author = str(spec.author) or meta(addon, "Author"),
        version = spec.version ~= nil and tostring(spec.version) or meta(addon, "Version"),
        website = str(spec.website) or meta(addon, "X-Website"),
        desc = str(spec.desc) or meta(addon, "Notes"),
        needs = Plugins.ParseNeeds(spec.needs),
        -- 1.23: the names it went by before, so the spots saved under them carry over.
        formerly = type(spec.formerly) == "string" and { spec.formerly }
            or type(spec.formerly) == "table" and spec.formerly or nil,
        section = "plugin:" .. name,
        modules = {},
    }
    local refused = Plugins.Refused()
    local ok, why = Plugins.Fits(p.needs, p.title)
    if refused then
        p.off, p.why = true, refused
    elseif not ok then
        p.off, p.why = true, why
        DUI.Print(why)
    else
        local O = DUI.Options
        local s = O.RegisterSection(p.section, p.title, Plugins.ORDER + #Plugins.order)
        -- It may be there already, made by something the plugin added before this.
        s.plugin, s.label, s.order = name, p.title, Plugins.ORDER + #Plugins.order
        local Theme = DUI.OptionsTheme
        local c = color(spec.color) or Theme.GradientAt(#Plugins.order / 6)
        Theme.SECTIONS[p.section] = { color = c, icon = spec.icon or Theme.FALLBACK_ICON,
            short = str(spec.short) or p.title, blurb = str(spec.blurb) or p.desc or p.title }
    end
    Plugins.list[name] = p
    Plugins.order[#Plugins.order + 1] = name
    if DUI.loggedIn then Plugins.MoveFormerSpots(p) end
    DUI.Fire("PluginsChanged", name)
    return p
end

-- A renamed plugin (formerly = its old name or names): every mover spot saved
-- under an old name ("plugin.<old>.<key>") is copied to the new name, once,
-- where the new name has none yet. The old ones stay, so going back to an
-- older version of the plugin still finds them. Runs at login before any
-- module starts, and for a plugin registering later as it registers.
function Plugins.MoveFormerSpots(only)
    local spots = DUI.DB.Positions()
    if type(spots) ~= "table" then return end
    for _, p in ipairs(only and { only } or Plugins.All()) do
        for _, old in ipairs(p.formerly or {}) do
            if type(old) == "string" and old ~= p.name then
                local from = "plugin." .. old .. "."
                local moved = {}
                for k, v in pairs(spots) do
                    if type(k) == "string" and string.sub(k, 1, #from) == from then
                        local key = "plugin." .. p.name .. "." .. string.sub(k, #from + 1)
                        if spots[key] == nil then moved[key] = v end
                    end
                end
                for k, v in pairs(moved) do
                    spots[k] = type(v) == "table" and { unpack(v) } or v
                    if type(v) == "table" then for f, x in pairs(v) do spots[k][f] = x end end
                end
            end
        end
    end
end
DUI.RegisterPlugin = Plugins.Register

-- Called as a plugin's module is enabled (Core.lua EnableModule). Returns
-- true to go on, false while its plugin is off. Its pages go in the plugin's
-- section, one module after another.
function Plugins.Adopt(mod)
    local p = Plugins.list[mod.plugin]
    if not p then
        DUI.Print(string.format(L["%s says it's part of the plugin %s, which hasn't registered (DaylightUI.RegisterPlugin); it's shown on its own."],
            mod.label or mod.name, tostring(mod.plugin)))
        return true
    end
    if p.off then return false end
    mod.pluginTitle = p.title
    mod.pageOrder = mod.pageOrder or #p.modules * 100
    p.modules[#p.modules + 1] = mod.name
    return true
end

-- The plugin called name, or whose addon folder it is, or nil.
function Plugins.Find(name)
    if Plugins.list[name] then return Plugins.list[name] end
    for _, p in pairs(Plugins.list) do
        if p.addon == name then return p end
    end
end

-- Every plugin, in the order they registered.
function Plugins.All()
    local out = {}
    for i, name in ipairs(Plugins.order) do out[i] = Plugins.list[name] end
    return out
end

-- The first options page of a plugin's section, or nil.
function Plugins.FirstPage(p)
    for _, s in ipairs(DUI.Options.Sections()) do
        if s.id == p.section and s.pages[1] then return s.pages[1].id end
    end
end

-- General > Plugins: every plugin and profile pack, credited

local function credit(author, version)
    local by = author and string.format(L["By %s."], author)
    local v = version and string.format(L["Version %s."], tostring(version))
    return by and v and (by .. " " .. v) or by or v
end

local function join(...)
    local out = {}
    for i = 1, select("#", ...) do
        local s = select(i, ...)
        if s then out[#out + 1] = s end
    end
    return #out > 0 and table.concat(out, " ") or nil
end

-- How each kind of frame reads in a sentence ("Paints cast bars.").
Plugins.KIND_WORDS = { castbar = "cast bars", unit = "unit frames", party = "party frames", raid = "raid frames",
    partypet = "party pets", nameplate = "nameplates", actionbutton = "action buttons", shoptile = "the vendor's items",
    craftrow = "recipes", questrow = "the quest tracker", bagslot = "bag slots", meterrow = "the damage meters",
    auctionrow = "auctions", mailrow = "letters", mailitem = "items in letters", senditem = "items to send",
    questitem = "quest items", craftresult = "the picked recipe" }
Plugins.KIND_ORDER = { "unit", "party", "raid", "partypet", "castbar", "nameplate", "actionbutton", "questrow",
    "bagslot", "shoptile", "craftrow", "meterrow", "auctionrow", "mailrow", "mailitem", "senditem", "questitem", "craftresult" }

local function listed(words)
    if #words == 1 then return words[1] end
    return string.format(L["%s and %s"], table.concat(words, ", ", 1, #words - 1), words[#words])
end

-- One line on what an addon changes through DaylightUI.API (what it paints,
-- the texts and settings it adds, the functions it hooks), or nil.
function Plugins.ChangesLine(name)
    local c = DUI.APIReport.Changes(name)
    if not c then return nil end
    local out = {}
    local kinds = {}
    for _, kind in ipairs(Plugins.KIND_ORDER) do
        if (c.paints[kind] or 0) > 0 then kinds[#kinds + 1] = L[Plugins.KIND_WORDS[kind]] end
    end
    if #kinds > 0 then out[#out + 1] = string.format(L["Paints %s."], listed(kinds)) end
    if c.texts > 0 then
        out[#out + 1] = string.format(c.texts == 1 and L["Adds %d text."] or L["Adds %d texts."], c.texts)
    end
    local function more(n, one, many)
        if (n or 0) > 0 then out[#out + 1] = string.format(n == 1 and L[one] or L[many], n) end
    end
    more(c.tooltips, "Adds tooltip lines (%d).", "Adds tooltip lines (%d).")
    more(c.steps, "Adds %d setup guide page.", "Adds %d setup guide pages.")
    more(c.guides, "Adds its own setup guide.", "Adds its own setup guide.")
    more(c.baggroups, "Adds %d bag group.", "Adds %d bag groups.")
    more(c.questmenu, "Adds %d quest menu row.", "Adds %d quest menu rows.")
    more(c.questslots, "Adds %d mark to quest titles.", "Adds %d marks to quest titles.")
    more(c.buffcats, "Adds %d buff category.", "Adds %d buff categories.")
    more(c.buffreminders, "Adds %d missing buff.", "Adds %d missing buffs.")
    more(c.aurafilters, "Adds %d aura filter.", "Adds %d aura filters.")
    more(c.framestyles, "Adds %d frame style.", "Adds %d frame styles.")
    more(c.glowstyles, "Adds %d glow style.", "Adds %d glow styles.")
    more(c.barmotions, "Adds %d bar animation.", "Adds %d bar animations.")
    more(c.classicons, "Adds %d set of class icons.", "Adds %d sets of class icons.")
    more(c.npcportraits, "Adds %d set of NPC portraits.", "Adds %d sets of NPC portraits.")
    more(c.chat, "Changes chat lines.", "Changes chat lines.")
    more(c.filters, "Filters the vendor's items.", "Filters the vendor's items.")
    local dt, dp = c.datatexts or 0, c.datapanels or 0
    if dt > 0 then
        out[#out + 1] = string.format(dt == 1 and L["Adds %d data text."] or L["Adds %d data texts."], dt)
    end
    if dp > 0 then
        out[#out + 1] = string.format(dp == 1 and L["Adds %d data panel."] or L["Adds %d data panels."], dp)
    end
    if c.defaults > 0 then
        out[#out + 1] = string.format(c.defaults == 1 and L["Adds %d group of settings."] or L["Adds %d groups of settings."], c.defaults)
    end
    if c.hooks > 0 then
        out[#out + 1] = string.format(c.hooks == 1 and L["Hooks %d function."] or L["Hooks %d functions."], c.hooks)
    end
    if #out == 0 then return nil end
    return table.concat(out, " ")
end

-- On or off for this character, as the AddOns list sets it (needs a reload).
local function addonSwitch(addon)
    local P = DUI.InstallerPages
    return { type = "toggle", label = "On for this character", reload = true,
        desc = "Off, the addon stays installed but doesn't load on this character after a reload.",
        hidden = function() return not P.AddonInstalled(addon) end,
        get = function() return P.AddonOn(addon) end,
        set = function(v)
            local api, me = C_AddOns, P.Character()
            if not (api and me) then return end
            if v then api.EnableAddOn(addon, me) else api.DisableAddOn(addon, me) end
        end,
        default = function() return true end }
end

local function changesRow(name)
    return { type = "text", label = function() return Plugins.ChangesLine(name) or "" end,
        hidden = function() return Plugins.ChangesLine(name) == nil end }
end

local function pluginGroup(p)
    local items = {}
    if p.off then
        items[#items + 1] = { type = "text", label = function() return p.why end }
    else
        items[#items + 1] = { type = "button", label = p.title, text = "Open",
            desc = "Its own section in the list on the left, under Plugins.",
            hidden = function() return Plugins.FirstPage(p) == nil end,
            func = function() DUI.OptionsPanel.Show(Plugins.FirstPage(p)) end }
        items[#items + 1] = { type = "button", label = "Setup guide", text = "Open",
            desc = "Its own setup guide, shown once after Daylight UI's. Run it again any time.",
            hidden = function() return not DUI.InstallerPlugins.Has(p.name) end,
            func = function()
                local O = DUI.OptionsPanel
                if O and O.IsShown() then DUI.Motion.Vanish(O.Frame()) end
                DUI.InstallerPlugins.Show(p.name)
            end }
    end
    if p.website then
        items[#items + 1] = { type = "text", label = function() return string.format(L["Website: %s"], p.website) end }
    end
    if p.untagged then
        items[#items + 1] = { type = "text", label = function()
            return string.format(L["Its name in the AddOns list should read \"%s %s\": every plugin's does."], p.title, Plugins.TAG)
        end }
    end
    if p.unfiled then
        items[#items + 1] = { type = "text", label = function()
            return string.format(L["Its .toc should say \"## Category: %s\" and \"## Group: %s\", so it sits under the plugins' heading in the AddOns list."],
                Plugins.CATEGORY, p.addon)
        end }
    end
    items[#items + 1] = changesRow(p.name)
    items[#items + 1] = addonSwitch(p.addon)
    return { label = p.title, desc = join(credit(p.author, p.version), p.desc), items = items }
end

-- An addon that uses DaylightUI.API without registering as a plugin. Listed
-- under the name it gave, with a switch if that name is an addon.
local function looseGroup(name)
    return { label = name, desc = L["Uses Daylight UI's API without registering as a plugin."],
        items = { changesRow(name), addonSwitch(name) } }
end

local function packGroup(pack)
    local n = #DUI.Profiles.PackProfiles(pack)
    return { label = pack.label, desc = join(credit(pack.author, pack.version), pack.desc), items = {
        { type = "button", label = pack.label, text = "Profiles",
          desc = "Its ready-made profiles are on the Profiles page and in the setup guide.",
          func = function() DUI.OptionsPanel.Show("profiles") end },
        { type = "text", label = function()
              return string.format(n == 1 and L["%d ready-made profile"] or L["%d ready-made profiles"], n)
          end },
    } }
end

local function groups()
    local out = {}
    for _, p in ipairs(Plugins.All()) do out[#out + 1] = pluginGroup(p) end
    for _, name in ipairs(DUI.APIReport and DUI.APIReport.Changers() or {}) do
        if not Plugins.list[name] then out[#out + 1] = looseGroup(name) end
    end
    for _, id in ipairs(DUI.Profiles.PACK_ORDER) do out[#out + 1] = packGroup(DUI.Profiles.PACKS[id]) end
    return out
end

-- Built with the first plugin or pack (no page if none are installed) and
-- rebuilt as each one registers. Their addons load after Daylight UI but before the
-- window first draws the page, same as the Profiles page's pack cards.
local page
local function rebuild()
    if page then
        page.groups = groups()
        DUI.Options.Seal(page)
        return
    end
    page = DUI.Options.RegisterPage({
        id = "plugins", section = "core", label = "Plugins", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
        order = 900,
        desc = "Addons made by other people on top of DaylightUI: plugins with features of their own, and profile packs with ready-made setups.",
        groups = groups(),
    })
end
DUI.On("PluginsChanged", rebuild)
DUI.On("PacksChanged", rebuild)

-- /dui plugintime: how long each plugin takes, measured for a while. Two
-- numbers per plugin: the client's own addon profiler (everything its code
-- runs, sampled once a second) and the calls Daylight UI makes into it
-- (its settings reacting, its event handlers, Paint, rows on Daylight UI's
-- pages), which show which part is slow. Nothing is timed between runs.
local PT = { DEFAULT = 30, MAX = 300 }
DUI.PluginTime = PT

local function profiler()
    local P, E = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if type(P) ~= "table" or type(E) ~= "table" or type(P.GetAddOnMetric) ~= "function" or not E.RecentAverageTime then
        return nil
    end
    if type(P.IsEnabled) == "function" and not P.IsEnabled() then return nil end
    return P, E
end

-- The plugin a call's label names: its name, or its title.
local function pluginOf(label)
    if Plugins.list[label] then return label end
    for name, p in pairs(Plugins.list) do
        if p.title == label then return name end
    end
    return nil
end

local function finish(run)
    DUI.callClock = nil
    PT.running, PT.last = nil, run
    local rows = {}
    for name, t in pairs(run.plugins) do
        local avg = t.samples > 0 and t.frameSum / t.samples or nil
        rows[#rows + 1] = { name = name, t = t, avg = avg, weight = (avg or 0) * 1000 + t.ms }
    end
    table.sort(rows, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.name < b.name
    end)
    if #rows == 0 then
        DUI.Print(L["No plugins are loaded."])
        return
    end
    DUI.Print(string.format(L["Plugin times over %d seconds:"], run.seconds))
    for _, r in ipairs(rows) do
        local p = Plugins.list[r.name]
        local title = p and p.title or r.name
        local calls = string.format(L["%d calls from Daylight UI, %.1f ms in all, slowest %.1f ms"],
            r.t.calls, r.t.ms, r.t.worst)
        if r.avg then
            DUI.Print(string.format(L["%s: %.2f ms a frame (peak %.2f); %s"], title, r.avg, r.t.peak, calls))
        else
            DUI.Print(string.format("%s: %s", title, calls))
        end
    end
end

-- Starts a run of seconds (PT.DEFAULT when not given). False while one runs.
function PT.Start(seconds)
    if PT.running then return false end
    seconds = math.max(1, math.min(PT.MAX, math.floor(tonumber(seconds) or PT.DEFAULT)))
    local run = { seconds = seconds, plugins = {} }
    for name in pairs(Plugins.list) do
        run.plugins[name] = { calls = 0, ms = 0, worst = 0, samples = 0, frameSum = 0, peak = 0 }
    end
    PT.running = run
    DUI.callClock = function(label, ms)
        local name = pluginOf(label)
        local t = name and run.plugins[name]
        if not t then return end
        t.calls, t.ms = t.calls + 1, t.ms + ms
        if ms > t.worst then t.worst = ms end
    end
    local P, E = profiler()
    local left = seconds
    local function tick()
        if PT.running ~= run then return end
        if P then
            for name, t in pairs(run.plugins) do
                local p = Plugins.list[name]
                local ok, v = DUI.SafeReturn(P.GetAddOnMetric, p and p.addon or name, E.RecentAverageTime)
                if ok and type(v) == "number" then
                    t.samples, t.frameSum = t.samples + 1, t.frameSum + v
                    if v > t.peak then t.peak = v end
                end
            end
        end
        left = left - 1
        if left <= 0 then finish(run) else C_Timer.After(1, tick) end
    end
    C_Timer.After(1, tick)
    DUI.Print(string.format(L["Timing every plugin for %d seconds. Play as usual."], seconds))
    return true
end

DUI.RegisterCommand("plugintime", function(rest)
    if not PT.Start(rest) then DUI.Print(L["Already timing the plugins."]) end
end, function() return L["/dui plugintime [seconds] - how long each plugin takes, measured while you play"] end)
