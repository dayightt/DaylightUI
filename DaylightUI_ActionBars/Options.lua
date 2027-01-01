-- The action bars' option pages, as data: the buttons' look and each bar's shape,
-- both applied live (a shape change re-lays the bars via Bars.LayoutBar).

local _, ns = ...

-- Effects that need General > Appearance > Motion effects on.
local function motionOff() return DaylightUI:Get("general", "motion") == false end

local function unless(key, value)
    return function(get) return get(key) ~= value end
end

local SHOW = { hidden = "Hidden", shown = "Shown" }
local SHOW_ORDER = { "hidden", "shown" }
-- The bag bar or micro menu size. It's the game's Edit Mode setting, stored in its
-- layout (Hide.SetSize), not in Daylight UI's.
local function menuSize(key, label)
    local s = ns.Hide.SIZE[key]
    return { type = "slider", label = label, min = s.min / 100, max = s.max / 100, step = s.step / 100, unit = "%",
             desc = "How big it is, as a percent of its normal size. This is Edit Mode's own size setting, kept in your Edit Mode layout.",
             get = function() return ns.Hide.GetSize(key) end,
             set = function(v) ns.Hide.SetSize(key, v) end,
             default = function() return 1 end,
             disabled = unless(key, "shown") }
end
local ACCENT = { accent = "Accent color", custom = "One color" }
local ACCENT_ORDER = { "accent", "custom" }

-- The look rows apply to one target: every bar (db.look), one bar, or the Cooldown
-- Manager (db.barLooks[key], only what differs from the all-bars look). On the
-- Button look page "Settings for" picks it; the Cooldown Manager page has its own
-- copy of the rows marked cdm, fixed on "cdm".
local DUI = DaylightUI
local lookFor = "all"
local function targets()
    local values, order = { all = "All bars" }, { "all" }
    for _, def in ipairs(ns.Bars.DEFS) do
        values[def.key] = def.label
        order[#order + 1] = def.key
    end
    return values, order
end
local function copyOf(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = x end
    return t
end
local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
-- What a target has with no change of its own: the all-bars value, but the
-- wheels stay round when the bars' buttons are square.
local function lookBase(field, target)
    local v = DUI:Get("ActionBars", "look." .. field)
    if target == "padWheel" and field == "shape" then
        return ns.Skin.ShapeOf({ shape = v }) or "circle"
    end
    return v
end
-- A look setting of a target: its own if set, else the all-bars value.
local function lookGet(field, target)
    if target ~= "all" then
        local v = DUI:Get("ActionBars", "barLooks." .. target .. "." .. field)
        if v ~= nil then return v end
    end
    return lookBase(field, target)
end
local function lookSet(field, v, target)
    if target == "all" then return DUI:Set("ActionBars", "look." .. field, v) end
    -- Same as the all-bars value means no override of its own (it follows them again).
    if same(v, lookBase(field, target)) then v = nil end
    DUI:Set("ActionBars", "barLooks." .. target .. "." .. field, copyOf(v))
end
-- get(key) for a row's disabled/hidden: "look.x" reads the target. The Cooldown
-- Manager shows keys by its own switch, not the bars'.
local function lookGetter(get, target)
    return function(key)
        if key == "look.keybind" and target == "cdm" then return get("cdmKeybinds") end
        local field = type(key) == "string" and string.match(key, "^look%.(.+)$")
        if field then return lookGet(field, target) end
        return get(key)
    end
end
local function costsOff(get) return get("look.costs") ~= true end
local function keysOff(get) return get("look.keybind") ~= true end
-- The rows the wheels take: their buttons carry no keybind, count or proc glow.
local WHEEL_FIELDS = { shape = true, borderStyle = true, border = true, corners = true, shadow = true,
    borderColor = true, borderCustom = true, zoom = true, swipeColor = true, cooldownAlpha = true,
    edge = true, edgeColor = true, cooldownNumbers = true, cooldownSize = true, cooldownTextColor = true,
    countSize = true, countColor = true }
-- fixed: the one target these rows set ("cdm", "padWheel"), else the page's Settings for pick.
-- With a fixed target only its look rows (cdm = true) are kept, keyed by its own setting
-- so a search finds them on its page.
local function perLook(group, fixed)
    local function target() return fixed or lookFor end
    local items = {}
    for _, item in ipairs(group.items) do
        local cdm = item.cdm
        item.cdm = nil
        local field = type(item.key) == "string" and string.match(item.key, "^look%.(.+)$")
        -- Shared rows (the button font) stay on the Button look page only.
        if not fixed or (cdm and field and (fixed ~= "padWheel" or WHEEL_FIELDS[field])) then
            items[#items + 1] = item
            if field then
                item.key = nil
                -- Still found by its setting's name, so the setup guide's "Change it
                -- later" and other jumps land on the row.
                item.alsoKeys = { fixed and ("barLooks." .. fixed .. "." .. field) or ("look." .. field) }
                item.get = function() return lookGet(field, target()) end
                item.set = function(v) lookSet(field, v, target()) end
                item.default = function()
                    if target() == "all" then return copyOf(ns.DEFAULTS.look[field]) end
                    return copyOf(lookBase(field, target()))
                end
            end
            local function wrap(fn)
                if not fn then return nil end
                return function(get) return fn(lookGetter(get, target())) end
            end
            item.disabled = wrap(item.disabled)
            item.hidden = wrap(item.hidden)
        end
    end
    group.items = items
    return group
end

-- Copy look from...: copies another bar's own changes (or none, from All bars) onto
-- the target.
local copyFrom = {}
local function copyRows(fixed, hidden)
    local function target() return fixed or lookFor end
    local key = fixed or "page"
    return { type = "dropdown", label = "Copy look from", noSearch = not fixed,
          desc = fixed and "A bar whose look to copy onto the Cooldown Manager's icons."
              or "Another bar whose look to copy onto the one picked in Settings for.",
          choices = function()
              local values, order = targets()
              local v, o = {}, {}
              for _, k in ipairs(order) do
                  if k ~= target() then v[k] = values[k]; o[#o + 1] = k end
              end
              return v, o
          end,
          hidden = hidden,
          get = function() return copyFrom[key] end,
          set = function(k) copyFrom[key] = k end },
        { type = "button", label = "Copy the look", text = "Copy", confirm = true, noSearch = not fixed,
          desc = fixed and "Replaces the Cooldown Manager's look with a copy of the bar above's."
              or "Replaces the picked bar's look with a copy of the one above.",
          hidden = hidden,
          disabled = function() return copyFrom[key] == nil end,
          func = function()
              local from, to = copyFrom[key], target()
              if to == "all" or from == nil then return end
              local own = from ~= "all" and DUI:Get("ActionBars", "barLooks." .. from)
              local t = {}
              if type(own) == "table" then for k, v in pairs(own) do t[k] = copyOf(v) end end
              DUI:Set("ActionBars", "barLooks." .. to, t)
              copyFrom[key] = nil
          end }
end
local function refreshPanel()
    local P = DUI.OptionsPanel
    if P and P.IsShown() then P.Refresh() end
end
local notAll = function() return lookFor == "all" end
-- The page starts back on All bars, so its later tabs never edit a bar picked
-- earlier and out of sight.
local function lookShown()
    lookFor, copyFrom.page = "all", nil
end
local custom = function(key) return function(get) return get(key) ~= "custom" end end
local COLOR_MODE = { shell = "Default", accent = "Accent color", class = "Class color", custom = "One color" }
local COLOR_MODE_ORDER = { "shell", "accent", "class", "custom" }
local LIT = { accent = "Accent color", class = "Class color", custom = "One color" }
local LIT_ORDER = { "accent", "class", "custom" }
local EDGE = { off = "None", accent = "Accent color", class = "Class color", custom = "One color" }
local EDGE_ORDER = { "off", "accent", "class", "custom" }
-- The micro menu's own look rows do nothing without its Daylight UI style.
local function microLook(get) return get("skinMenus") ~= true or get("microMenu") ~= "shown" end
local MICRO_LIT = { accent = "Accent color", class = "Class color", custom = "One color", each = "Each its own" }
local MICRO_LIT_ORDER = { "accent", "class", "custom", "each" }
local OPEN_MARK = { border = "Lit border", line = "Line under it", both = "Both" }
local OPEN_MARK_ORDER = { "border", "line", "both" }
-- One color row per micro menu icon, shown only when each icon has its own color,
-- then a button putting them all back. They go in right after the One color row.
local MICRO_ICON_NAMES = {
    { "character", "Character" }, { "spellbook", "Spellbook" }, { "talents", "Talents" },
    { "professions", "Professions" }, { "achievements", "Achievements" }, { "quests", "Quest log" },
    { "guild", "Guild" }, { "finder", "Group finder" }, { "collections", "Collections" },
    { "journal", "Adventure guide" }, { "legacy", "Legacy" }, { "housing", "Housing" },
    { "help", "Help" }, { "shop", "Shop" }, { "menu", "Game menu" },
}
local function withMicroColors(items)
    local function notEach(get) return get("microIconColor") ~= "each" end
    local rows = {}
    for _, pair in ipairs(MICRO_ICON_NAMES) do
        rows[#rows + 1] = { type = "color", key = "microColors." .. pair[1],
            label = pair[2] .. " micro menu icon color",
            desc = "This icon's color when Micro menu icon color is Each its own.",
            hidden = notEach, disabled = microLook }
    end
    rows[#rows + 1] = { type = "button", label = "Reset micro menu icon colors", text = "Reset", confirm = true,
        desc = "Puts every micro menu icon back to its own starting color.",
        hidden = notEach, disabled = microLook,
        func = function() ns.Menus.ResetColors() end }
    local out = {}
    for _, it in ipairs(items) do
        out[#out + 1] = it
        if it.key == "microIconCustom" then
            for _, r in ipairs(rows) do out[#out + 1] = r end
        end
    end
    return out
end

-- A text's offset in px from its spot. cdm = the Cooldown Manager has it too.
local function nudge(field, label, cdm, show)
    return { type = "slider", key = "look." .. field, label = label, min = -20, max = 20, step = 1, unit = "px", cdm = cdm,
             desc = "Nudges this text away from its spot on the button, in pixels.",
             disabled = show and function(get) return get(show) ~= true end or nil }
end

-- The look cards, made fresh for each page they're on: the Button look page (fixed nil,
-- the Settings for pick) and the Cooldown Manager page (fixed "cdm").
local function lookCards(fixed)
    local glow = DUI.Options.GlowPartRows("look.", "buttons")
    for i = 1, 6 do glow[i].cdm = true end
    local list = {}
    local function card(group)
        group = perLook(group, fixed)
        if #group.items > 0 then list[#list + 1] = group end
    end
    card({ label = "Look", desc = "Pick All bars to change every bar at once, or one bar to give it a look of its own.", items = {
        { type = "dropdown", key = "look.shape", label = "Button shape", cdm = true,
          values = { square = "Square", circle = "Circle", diamond = "Diamond", hexagon = "Hexagon", octagon = "Octagon", shield = "Shield" },
          order = { "square", "circle", "diamond", "hexagon", "octagon", "shield" },
          desc = "The outline every button is cut to. The icon, border and cooldown shade all follow it." },
        { type = "dropdown", key = "look.borderStyle", label = "Border style", cdm = true,
          values = { daylight = "Daylight", flat = "Flat", none = "None" }, order = { "daylight", "flat", "none" },
          desc = "Daylight is the warm band inside a dark outline, Flat a plain outline. With None the icon fills the whole button." },
        { type = "slider", key = "look.border", label = "Border thickness", min = 1, max = 6, step = 1, unit = "px", cdm = true,
          desc = "How thick the border around each button is.",
          disabled = function(get) return get("look.borderStyle") == "none" end },
        { type = "dropdown", key = "look.corners", label = "Corners", cdm = true,
          hidden = function(get) return get("look.shape") ~= "square" end,
          values = { round = "Rounded", square = "Square" }, order = { "round", "square" },
          desc = "Rounded follows the corner size on Look › Appearance." },
        { type = "toggle", key = "look.shadow", label = "Button shadow", cdm = true,
          desc = "A soft shadow round each button." },
        glow[1], glow[2], glow[3], glow[4], glow[5], glow[6],
        { type = "dropdown", key = "look.borderColor", label = "Border color", values = COLOR_MODE, order = COLOR_MODE_ORDER,
          cdm = true, desc = "The edge around each button." },
        { type = "color", key = "look.borderCustom", label = "Custom border color", cdm = true,
          desc = "The border color when Border color is One color.",
          hidden = custom("look.borderColor") },
        { type = "slider", key = "look.zoom", label = "Icon zoom", min = 0, max = 0.4, step = 0.02, unit = "%", cdm = true,
          desc = "Crops into the spell's icon so its art fills more of the button." },
    } })
    card({ label = "Keybinds", tab = "Text", items = {
        { type = "button", label = "Quick keybind", text = "Bind keys",
          desc = "Hover a button and press a key to bind it, or Escape to clear it. Click Okay when you're done. Out of combat only.",
          disabled = function() return InCombatLockdown() end,
          func = function() ns.Keys.OpenQuick() end },
        { type = "toggle", key = "look.keybind", label = "Show keybinds",
          desc = "Shows each button's key on the button. When off, the keys still work, you just don't see them." },
        { type = "slider", key = "look.keybindSize", label = "Keybind size", min = 6, max = 18, step = 1,
          desc = "Text size of the key shown on each button.",
          disabled = function(get) return get("look.keybind") ~= true end },
        { type = "color", key = "look.keybindColor", label = "Keybind color", cdm = true,
          desc = "Color of the key shown on each button.", disabled = keysOff },
        { type = "dropdown", key = "look.keybindPos", label = "Keybind position",
          values = { topright = "Top right", topleft = "Top left", bottom = "Bottom" }, order = { "topright", "topleft", "bottom" },
          desc = "Where on the button its key shows.",
          disabled = function(get) return get("look.keybind") ~= true end },
        nudge("keybindX", "Keybind X offset", nil, "look.keybind"), nudge("keybindY", "Keybind Y offset", nil, "look.keybind"),
        { type = "toggle", key = "look.shortKeys", label = "Short keybinds", cdm = true,
          desc = "Shift, Ctrl and Alt as S, C and A; mouse buttons as M4, M5; the number pad as N1...",
          disabled = keysOff },
    } })
    card({ label = "Text", items = {
        DaylightUI.Options.FontRow("media.font", "Button font", "Keybinds, stack counts, macro names, spell costs and cooldown numbers on every bar, the Cooldown Manager and totems",
            nil, { cdm = true }),
        { type = "slider", key = "look.countSize", label = "Stack count size", min = 6, max = 20, step = 1, cdm = true,
          desc = "Text size of the count on a button, like charges or how many of an item you carry." },
        { type = "color", key = "look.countColor", label = "Stack count color", cdm = true,
          desc = "Color of the count on a button, like charges or how many of an item you carry." },
        { type = "dropdown", key = "look.countPos", label = "Stack count position",
          values = { bottomright = "Bottom right", bottomleft = "Bottom left" }, order = { "bottomright", "bottomleft" },
          desc = "Which corner of the button its count shows in." },
        nudge("countX", "Stack count X offset"), nudge("countY", "Stack count Y offset"),
        { type = "toggle", key = "look.macroNames", label = "Show macro names",
          desc = "Shows a macro's name on its button. When off, macros show their icon only." },
        { type = "slider", key = "look.macroSize", label = "Macro name size", min = 6, max = 16, step = 1,
          desc = "Text size of the macro names on buttons.",
          disabled = function(get) return get("look.macroNames") ~= true end },
        { type = "color", key = "look.macroColor", label = "Macro name color",
          desc = "Color of the macro names on buttons.",
          disabled = function(get) return get("look.macroNames") ~= true end },
        nudge("macroX", "Macro name X offset", nil, "look.macroNames"), nudge("macroY", "Macro name Y offset", nil, "look.macroNames"),
        { type = "toggle", key = "look.cooldownNumbers", label = "Show cooldown numbers", cdm = true,
          desc = "Shows the game's countdown on buttons that are on cooldown." },
        { type = "slider", key = "look.cooldownSize", label = "Cooldown number size", min = 8, max = 28, step = 1, cdm = true,
          desc = "Text size of the countdown on a button that's on cooldown.",
          disabled = function(get) return get("look.cooldownNumbers") ~= true end },
        { type = "color", key = "look.cooldownTextColor", label = "Cooldown number color", cdm = true,
          desc = "Color of the countdown on a button that's on cooldown.",
          disabled = function(get) return get("look.cooldownNumbers") ~= true end },
        nudge("cooldownX", "Cooldown number X offset", true, "look.cooldownNumbers"),
        nudge("cooldownY", "Cooldown number Y offset", true, "look.cooldownNumbers"),
        { type = "dropdown", key = "look.tooltips", label = "Button tooltips",
          values = { always = "Always", nocombat = "Out of combat only", never = "Never" },
          order = { "always", "nocombat", "never" },
          desc = "When hovering a button shows its spell or item tooltip." },
    } })
    card({ label = "Spell costs", tab = "Text", items = {
        { type = "toggle", key = "look.costs", label = "Show spell costs",
          desc = "Shows how much mana, rage or energy each spell costs, right on its button. Turns red while you don't have enough." },
        { type = "slider", key = "look.costSize", label = "Spell cost size", min = 6, max = 20, step = 1,
          desc = "Text size of the cost on each button.", disabled = costsOff },
        { type = "dropdown", key = "look.costPos", label = "Spell cost position",
          values = { bottomleft = "Bottom left", topleft = "Top left", bottom = "Bottom" }, order = { "bottomleft", "topleft", "bottom" },
          desc = "Where on the button its cost shows.", disabled = costsOff },
        { type = "dropdown", key = "look.costColor", label = "Spell cost color",
          values = { power = "Power color", custom = "One color" }, order = { "power", "custom" },
          desc = "Power color shows mana in blue, rage in red and energy in yellow. It turns red either way while you're short.",
          disabled = costsOff },
        { type = "color", key = "look.costCustom", label = "Custom spell cost color",
          desc = "The cost's color when Spell cost color is One color.",
          hidden = custom("look.costColor"), disabled = costsOff },
        nudge("costX", "Spell cost X offset", nil, "look.costs"), nudge("costY", "Spell cost Y offset", nil, "look.costs"),
    } })
    card({ label = "Bar background", tab = "Extras", desc = "A panel behind the whole bar.", items = {
        { type = "toggle", key = "look.back", label = "Bar background",
          desc = "A panel behind the whole bar, so its buttons sit on one strip." },
        { type = "color", key = "look.backColor", label = "Bar background color", alpha = true,
          desc = "Color and opacity of the panel behind the bar.",
          disabled = function(get) return get("look.back") ~= true end },
        { type = "toggle", key = "look.backBorder", label = "Bar background border",
          desc = "A border and shadow around the panel behind the bar. When off, the panel is a plain fill.",
          disabled = function(get) return get("look.back") ~= true end },
        { type = "slider", key = "look.backPad", label = "Bar background padding", min = 0, max = 16, step = 1, unit = "px",
          desc = "How far the panel reaches past the buttons on every side.",
          disabled = function(get) return get("look.back") ~= true end },
    } })
    card({ label = "Press and mouseover", items = {
        { type = "color", key = "look.pressed", label = "Pressed color", desc = "A color over the icon while you press it." },
        { type = "toggle", key = "look.pressBorder", label = "Light the border when pressed",
          desc = "The button's border lights up while you press it." },
        { type = "dropdown", key = "look.pressBorderMode", label = "Pressed border color", values = LIT, order = LIT_ORDER,
          desc = "The color the border lights up in while you press a button.",
          disabled = function(get) return get("look.pressBorder") ~= true end },
        { type = "color", key = "look.pressBorderColor", label = "Custom pressed border color",
          desc = "The pressed border's color when Pressed border color is One color.",
          hidden = custom("look.pressBorderMode") },
        { type = "slider", key = "look.pressedAlpha", label = "Pressed opacity", min = 0, max = 1, step = 0.05,
          unit = "%", desc = "How strong the pressed color over the icon is." },
        { type = "toggle", key = "look.dip", label = "Shrink icon when pressed",
          desc = "A pressed button's icon sinks in a little and springs back as you let go." },
        { type = "color", key = "look.highlight", label = "Mouseover color",
          desc = "A color over the icon while the mouse is over it." },
        { type = "toggle", key = "look.hoverBorder", label = "Light the border on mouseover",
          desc = "The button's border lights up while the mouse is over it." },
        { type = "dropdown", key = "look.hoverBorderMode", label = "Mouseover border color", values = LIT, order = LIT_ORDER,
          desc = "The color the border lights up in while the mouse is over a button.",
          disabled = function(get) return get("look.hoverBorder") ~= true end },
        { type = "color", key = "look.hoverBorderColor", label = "Custom mouseover border color",
          desc = "The mouseover border's color when Mouseover border color is One color.",
          hidden = custom("look.hoverBorderMode") },
        { type = "slider", key = "look.highlightAlpha", label = "Mouseover opacity", min = 0, max = 1, step = 0.05,
          unit = "%", desc = "How strong the mouseover color over the icon is." },
    } })
    card({ label = "Active spell", items = {
        { type = "dropdown", key = "look.checked", label = "Active spell color", values = ACCENT, order = ACCENT_ORDER,
          desc = "Highlights a spell that is active (an aura, auto attack, a stance) or being cast." },
        { type = "color", key = "look.checkedColor", label = "Custom active spell color", disabled = unless("look.checked", "custom"),
          desc = "The highlight's color when Active spell color is One color." },
        { type = "slider", key = "look.checkedAlpha", label = "Active spell opacity", min = 0, max = 1, step = 0.05,
          unit = "%", desc = "How strong the highlight on an active spell is." },
        { type = "toggle", key = "look.checkedBorder", label = "Light the border on an active spell",
          desc = "The button's border lights up while its spell is queued, like Heroic Strike waiting for your next swing, or being cast." },
        { type = "toggle", key = "look.checkedGlow", label = "Glow on an active spell",
          desc = "A moving glow around the button while its spell is queued or being cast." },
        { type = "dropdown", key = "look.checkedBorderMode", label = "Active border and glow color", values = LIT, order = LIT_ORDER,
          desc = "The color of the lit border and the glow on an active spell.",
          disabled = function(get) return get("look.checkedBorder") ~= true and get("look.checkedGlow") ~= true end },
        { type = "color", key = "look.checkedBorderColor", label = "Custom active border and glow color",
          desc = "Their color when Active border and glow color is One color.",
          hidden = custom("look.checkedBorderMode") },
    } })
    card({ label = "Range and cooldown", items = {
        { type = "dropdown", key = "look.range", label = "Out of range", values = { fade = "Fade the icon", color = "Tint the icon" },
          order = { "fade", "color" }, desc = "What a button does while your target is out of range. Not enough mana, rage or energy does the same (blue when tinted)." },
        { type = "color", key = "look.rangeColor", label = "Out of range color", disabled = unless("look.range", "color"),
          desc = "The tint on a button while your target is out of range, when Out of range is set to Tint the icon." },
        { type = "color", key = "look.swipeColor", label = "Cooldown shade color", cdm = true,
          desc = "The shade that sweeps over a button while it's on cooldown." },
        { type = "slider", key = "look.cooldownAlpha", label = "Cooldown shade opacity", min = 0, max = 1, step = 0.05,
          unit = "%", cdm = true, desc = "How dark the shade that sweeps over a button on cooldown is." },
        { type = "toggle", key = "look.cdGray", label = "Gray out on cooldown",
          desc = "A spell's icon turns gray while it's on cooldown. The global cooldown doesn't count." },
        { type = "slider", key = "look.cdAlpha", label = "Icon opacity on cooldown", min = 0.1, max = 1, step = 0.05, unit = "%",
          desc = "How see-through a spell's icon is while it's on cooldown. The global cooldown doesn't count." },
        { type = "dropdown", key = "look.edge", label = "Cooldown edge", values = EDGE, order = EDGE_ORDER, cdm = true,
          desc = "A bright line along the cooldown shade's moving edge." },
        { type = "color", key = "look.edgeColor", label = "Custom cooldown edge color", cdm = true,
          desc = "The cooldown edge's color when Cooldown edge is One color.",
          hidden = custom("look.edge") },
    } })
    -- The Button look page picks its bar first; the Cooldown Manager page can copy a bar's look.
    local first = list[1].items
    if fixed == "padWheel" then
        -- One card: the few cooldown rows join the look's.
        local one = list[1]
        for i = 2, #list do
            for _, it in ipairs(list[i].items) do one.items[#one.items + 1] = it end
            list[i] = nil
        end
        one.label = "Wheel look"
        one.desc = "The buttons on every wheel: the menu wheel, the game's spell and pet wheels and your own. Anything you leave alone follows All bars on Action bars › Button look."
        one.tab = nil
    elseif fixed then
        local from, copy = copyRows(fixed)
        table.insert(first, from); table.insert(first, copy)
        -- One page without tabs there: its few keybind rows join the text card.
        local byLabel = {}
        for _, g in ipairs(list) do byLabel[g.label] = g; g.tab = nil end
        local keys, text = byLabel.Keybinds, byLabel.Text
        for i = #keys.items, 1, -1 do table.insert(text.items, 1, keys.items[i]) end
        local out = {}
        for _, g in ipairs(list) do if g ~= keys then out[#out + 1] = g end end
        list = out
        byLabel.Look.label, byLabel.Look.desc = "Icon look", "The Cooldown Manager's icons. Anything you leave alone follows All bars on Action bars › Button look."
        text.label = "Icon text"
        byLabel["Range and cooldown"].label = "Cooldown shade"
    else
        local from, copy = copyRows(nil, notAll)
        table.insert(first, 1, copy); table.insert(first, 1, from)
        table.insert(first, 1, { type = "dropdown", label = "Settings for", noSearch = true,
            desc = "Which buttons the look rows on this page change. A bar keeps what you change for it; the rest follows All bars.",
            choices = targets,
            get = function() return lookFor end,
            set = function(k) lookFor = k; copyFrom.page = nil; refreshPanel() end })
    end
    return list
end

local look = {
    { label = "Buttons", tab = "Basics", items = {
        { type = "toggle", key = "hideEmpty", invert = true, label = "Show empty buttons",
          desc = "Slots with nothing on them show as empty frames. When off, they disappear and show again while you drag a spell or item. Not the pet bar: the game hides its empty slots itself." },
        { type = "toggle", key = "readyPing", label = "Ping when ready", disabled = motionOff,
          desc = "A spell's icon pops and lights up once when it comes off a real cooldown (never for the global cooldown). Needs Motion effects (Look › Appearance)." },
        { type = "toggle", key = "rankUp", label = "New ranks on your bars", hidden = function() return DaylightUI.IS_RETAIL end,
          desc = "When you learn a new rank of a spell, it takes the place of the rank before it on your bars. A lower rank you keep on purpose, like rank 1 to save mana, stays. Not macros." },
        { type = "button", label = "Reset bar positions", text = "Reset", confirm = true,
          desc = "Puts every bar back in the default arrangement.",
          func = function()
              ns.Bars.ResetPositions()
          end },
    } },
}
for _, g in ipairs(lookCards()) do look[#look + 1] = g end
-- The bag bar and micro menu's own page.
local menus = {
    { label = "Bag bar and micro menu", desc = "Their keybinds work even when hidden. Move them in unlock mode.", items = {
        { type = "dropdown", key = "bagBar", label = "Bag bar", values = SHOW, order = SHOW_ORDER,
          desc = "Shows or hides the row of bag buttons. Your bag keys still open your bags when it's hidden." },
        menuSize("bagBar", "Bag bar size"),
        { type = "toggle", label = "Free bag slots on the backpack",
          desc = "The game's own setting: how many empty slots you have left, written on the backpack button, so you can see your bag space without opening your bags.",
          get = function() return type(GetCVar) == "function" and GetCVar("displayFreeBagSlots") == "1" end,
          set = function(v)
              -- A game setting, so it's written out of a fight only.
              DUI.AfterCombat(function()
                  if type(SetCVar) == "function" then DUI.SafeCall(SetCVar, "displayFreeBagSlots", v and "1" or "0") end
                  -- Not one of Daylight UI's settings, so tell the options window directly.
                  DUI.Fire("SettingChanged", "ActionBars", "displayFreeBagSlots", v)
              end, "actionbars:freeslots")
          end,
          disabled = function(get) return get("bagBar") == "hidden" end },
        { type = "toggle", label = "Show every bag slot",
          desc = "The game's own setting: shows each of your bags next to the backpack instead of folding them away behind the arrow.",
          get = function() return type(GetCVarBool) == "function" and GetCVarBool("expandBagBar") == true end,
          set = function(v)
              -- The game shows and hides its bag buttons on this change, so out of a fight only.
              DUI.AfterCombat(function()
                  if type(SetCVar) == "function" then DUI.SafeCall(SetCVar, "expandBagBar", v and "1" or "0") end
              end, "actionbars:expandbags")
          end,
          disabled = function(get) return get("bagBar") == "hidden" end },
        { type = "dropdown", key = "microMenu", label = "Micro menu", values = SHOW, order = SHOW_ORDER,
          desc = "Shows or hides the row of small buttons that open your character, spellbook, talents and other windows. Their keys still work when it's hidden." },
        menuSize("microMenu", "Micro menu size"),
        { type = "toggle", key = "skinMenus", label = "Daylight UI style bag bar and micro menu", reload = true,
          desc = "Gives the micro menu and bag bar the Daylight UI look: square frames in your action button border style." },
    } },
    { label = "Micro menu look", desc = "How the micro menu's buttons look in the Daylight UI style.", items = withMicroColors({
        { type = "dropdown", key = "microIconColor", label = "Micro menu icon color", values = MICRO_LIT, order = MICRO_LIT_ORDER,
          desc = "The color of the micro menu's icons. Accent color runs your accent along the row, gradient and all. Each its own gives every icon a color of its own, which you can change below.",
          disabled = microLook },
        { type = "color", key = "microIconCustom", label = "Custom micro menu icon color",
          desc = "The micro menu's icon color when Micro menu icon color is One color.",
          hidden = custom("microIconColor"), disabled = microLook },
        { type = "slider", key = "microIconSize", label = "Micro menu icon size", min = 12, max = 26, step = 1, unit = "px",
          desc = "How big the icons are inside their buttons.",
          disabled = microLook },
        { type = "slider", key = "microRestAlpha", label = "Micro menu icon opacity", min = 0.3, max = 1, step = 0.05, unit = "%",
          desc = "How bright the icons are when the mouse isn't on them. Lower it for a quieter menu that lights up as you point at it.",
          disabled = microLook },
        { type = "toggle", key = "microBackgrounds", label = "Micro menu button backgrounds",
          desc = "The dark square behind each micro menu icon. When off, the icons sit on their own.",
          disabled = microLook },
        { type = "slider", key = "microGap", label = "Micro menu spacing", min = 0, max = 8, step = 1, unit = "px",
          desc = "The space around each button's background. Higher leaves more room between them.",
          disabled = function(get) return microLook(get) or get("microBackgrounds") == false end },
        { type = "toggle", key = "microHoverGrow", label = "Grow micro menu icons on hover",
          desc = "The icon under your mouse swells a little and settles back when you move away. Needs Motion effects (Look › Appearance).",
          disabled = function(get) return microLook(get) or motionOff() end },
        { type = "dropdown", key = "microOpenMark", label = "Micro menu open marker", values = OPEN_MARK, order = OPEN_MARK_ORDER,
          desc = "How a button shows that its window is open: a lit border, a line under the icon in its own color, or both.",
          disabled = microLook },
    }) },
    { label = "Bag bar fade", desc = "When the shown bag bar fades and how far.",
      items = DaylightUI.Fade.Items("bagBarFade.", nil, unless("bagBar", "shown"), "Bag bar") },
    { label = "Micro menu fade", desc = "When the shown micro menu fades and how far.",
      items = DaylightUI.Fade.Items("microMenuFade.", nil, unless("microMenu", "shown"), "Micro menu") },
}

-- Controller > Action Bars and Controller > HUD: pages of their own, listed
-- only while the game's controller mode is on.
local function noPad() return not DaylightUI.Pad.On() end
local function padOff(get) return get("padBars.enabled") == false end

-- One set's rows on the "Controller bar sets" card, keyed padBars.sets.<set>.<key>.
local PAD_VISIBLE = { always = "Always", held = "While held", hidden = "Hidden" }
local PAD_VISIBLE_ORDER = { "always", "held", "hidden" }
local PAD_SHAPE = { cross = "Cross", row = "One row" }
local PAD_SHAPE_ORDER = { "cross", "row" }
local PAD_GLYPHS = { held = "While held", all = "Always", none = "Off" }
local PAD_GLYPHS_ORDER = { "held", "all", "none" }
-- The button prompt's corner is saved as the game's anchor point name.
local PAD_CORNERS = { TOPRIGHT = "Top right", TOPLEFT = "Top left", BOTTOMRIGHT = "Bottom right", BOTTOMLEFT = "Bottom left" }
local PAD_CORNER_ORDER = { "TOPRIGHT", "TOPLEFT", "BOTTOMRIGHT", "BOTTOMLEFT" }

local function padSetItems(set)
    local k = function(s) return "padBars.sets." .. set .. "." .. s end
    -- A hidden set's options wait until it shows again, as a hidden bar's do.
    local function gone(get) return get(k("visible")) == "hidden" end
    -- A set shown only while held has no look at rest.
    local function noRest(get) return get(k("visible")) ~= "always" end
    local function unlessOn(key, offValue)
        return function(get) return gone(get) or get(k(key)) == offValue end
    end
    local items = {
        { type = "dropdown", key = k("visible"), label = "Visible", since = "2.9.0",
          values = PAD_VISIBLE, order = PAD_VISIBLE_ORDER, search = "controller crossbar trigger show hide",
          desc = set == "top"
              and "When this set shows. While held, it shows only while you hold no trigger. Hidden takes it off the screen; its buttons still work from the controller."
              or "When this set shows. While held, it shows only while you hold its trigger. Hidden takes it off the screen; its buttons still work from the controller." },
        { type = "slider", key = k("heldSize"), label = "Size while held", min = 100, max = 200, step = 5, since = "2.9.0",
          search = "controller crossbar trigger scale",
          desc = "How big this set's buttons grow while you hold it, as a percent of a button's normal size.",
          disabled = gone },
        { type = "slider", key = k("restSize"), label = "Size at rest", min = 50, max = 100, step = 5, since = "2.9.0",
          search = "controller crossbar trigger scale",
          desc = "How big this set's buttons are while you hold another set, as a percent of a button's normal size. Needs Visible set to Always.",
          disabled = noRest },
        { type = "slider", key = k("restAlpha"), label = "Opacity at rest", min = 0, max = 100, step = 5, since = "2.9.0",
          search = "controller crossbar trigger alpha fade transparency",
          desc = "How visible this set stays while you hold another set, as a percent: 100 is fully visible. Needs Visible set to Always.",
          disabled = noRest },
        { type = "slider", key = k("spacing"), label = "Button spacing", min = 50, max = 200, step = 5, since = "2.9.0",
          search = "controller crossbar gap padding",
          desc = "How far apart this set's buttons sit, as a percent of the game's own spacing: 100 is the game's.",
          disabled = gone },
        { type = "dropdown", key = k("shape"), label = "Button layout", since = "2.9.0",
          values = PAD_SHAPE, order = PAD_SHAPE_ORDER, search = "controller crossbar shape cross row",
          desc = "Cross lays the buttons out like the controller: the D-pad on the left, the face buttons on the right. One row puts all eight side by side.",
          disabled = gone },
        { type = "toggle", key = k("empty"), label = "Show empty buttons", since = "2.9.0",
          search = "controller crossbar empty slots",
          desc = "Slots with nothing on them show as empty frames. When off, they're left out and the rest keep their places.",
          disabled = gone },
        { type = "dropdown", key = k("glyphs"), label = "Button prompts", since = "2.9.0",
          values = PAD_GLYPHS, order = PAD_GLYPHS_ORDER, search = "controller glyph button icon prompt picture",
          desc = "The small prompt of the controller button on each slot of this set: only while you hold the set, always, or never.",
          disabled = gone },
        { type = "slider", key = k("glyphSize"), label = "Button prompt size", min = 8, max = 24, step = 1, unit = "px", since = "2.9.0",
          search = "controller glyph button icon prompt picture",
          desc = "How big the controller button prompts on this set are.",
          disabled = unlessOn("glyphs", "none") },
        { type = "dropdown", key = k("glyphCorner"), label = "Button prompt position", since = "2.9.0",
          values = PAD_CORNERS, order = PAD_CORNER_ORDER, search = "controller glyph button icon prompt corner picture",
          desc = "Which corner of each slot the controller button prompt sits in.",
          disabled = unlessOn("glyphs", "none") },
    }
    if set == "top" then
        items[#items + 1] = { type = "toggle", key = k("marks"), label = "Shoulder button markers", since = "2.9.0",
            search = "controller L1 R1 LB RB shoulder friend enemy",
            desc = "The L and R above this set, which show which shoulder button targets friends and which targets enemies. When off, they're hidden; the buttons work the same.",
            disabled = gone }
        items[#items + 1] = { type = "slider", key = k("markSize"), label = "Shoulder button marker size", min = 16, max = 48, step = 1, unit = "px", since = "2.9.0",
            search = "controller L1 R1 LB RB shoulder",
            desc = "How big the targeting markers above this set are.",
            disabled = unlessOn("marks", false) }
    else
        items[#items + 1] = { type = "toggle", key = k("hint"), label = "Trigger label", since = "2.9.0",
            search = "controller trigger hint L2 R2 LT RT",
            desc = "The name of the trigger that brings this set up, like L2 or LT, shown with the set. When off, it's hidden; the trigger works the same.",
            disabled = gone }
        items[#items + 1] = { type = "slider", key = k("hintSize"), label = "Trigger label size", min = 8, max = 24, step = 1, unit = "px", since = "2.9.0",
            search = "controller trigger hint L2 R2 LT RT",
            desc = "Text size of the trigger's name shown with this set.",
            disabled = unlessOn("hint", false) }
    end
    local mover = ns.PadBars.MOVERS[set]
    items[#items + 1] = { type = "button", label = "Reset position", text = "Reset", confirm = true, since = "2.9.0",
        search = "controller crossbar move place",
        desc = "Puts this set back in its starting place. Move a set in unlock mode.",
        -- The handle is made with the bars, in controller mode only.
        disabled = function() return DUI.Movers.Get(mover) == nil end,
        func = function() DUI.Movers.Reset(mover) end }
    for _, item in ipairs(items) do item.hidden = padOff end
    return items
end

-- "All sets": each set's rows once, changing every set that has them at the same
-- time (the top set has no trigger label). A row shows a value only while every
-- set agrees, counts as changed while any set is off its own default, and grays
-- out when it would on every set. The per-set rows stay the real ones, for
-- search, jumps and Reset page; these are left out of search.
local PAD_ALL_DESC = {
    visible = "When every set shows. While held, the top set shows only while you hold no trigger, and each trigger's set only while you hold its trigger. Hidden takes the sets off the screen; their buttons still work from the controller.",
    heldSize = "How big every set's buttons grow while you hold it, as a percent of a button's normal size.",
    restSize = "How big every set's buttons are while you hold another set, as a percent of a button's normal size. Only sets with Visible set to Always show at rest.",
    restAlpha = "How visible every set stays while you hold another set, as a percent: 100 is fully visible. Only sets with Visible set to Always show at rest.",
    spacing = "How far apart every set's buttons sit, as a percent of the game's own spacing: 100 is the game's.",
    shape = "Cross lays out every set's buttons like the controller: the D-pad on the left, the face buttons on the right. One row puts all eight side by side.",
    empty = "Slots with nothing on them show as empty frames on every set. When off, they're left out and the rest keep their places.",
    glyphs = "The small prompt of the controller button on each slot of every set: only while you hold the set, always, or never.",
    glyphSize = "How big the controller button prompts on every set are.",
    glyphCorner = "Which corner of each slot the controller button prompt sits in, on every set.",
    hint = "The name of the trigger that brings each trigger's set up, like L2 or LT, shown with the set. When off, they're hidden; the triggers work the same.",
    hintSize = "Text size of the trigger's name shown with each trigger's set.",
}
local function padAllItems()
    local items = {}
    for _, src in ipairs(padSetItems("left")) do
        local s = type(src.key) == "string" and string.match(src.key, "^padBars%.sets%.left%.(.+)$")
        if s and src.type ~= "button" then
            -- The sets that have this row, and each one's own row.
            local which, rows = {}, {}
            for _, set in ipairs(ns.PadBars.SETS) do
                for _, row in ipairs(padSetItems(set)) do
                    if row.key == "padBars.sets." .. set .. "." .. s then
                        which[#which + 1] = set
                        rows[#rows + 1] = row
                        break
                    end
                end
            end
            local function own(set) return ns.DEFAULTS.padBars.sets[set][s] end
            local row = { type = src.type, label = src.label, desc = PAD_ALL_DESC[s], since = "3.0.5",
                values = src.values, order = src.order, min = src.min, max = src.max, step = src.step, unit = src.unit,
                noSearch = true, hidden = padOff, reset = true,
                get = function()
                    local v = ns.PadBars.Opt(which[1], s)
                    for i = 2, #which do
                        if ns.PadBars.Opt(which[i], s) ~= v then return nil end
                    end
                    return v
                end,
                isSet = function()
                    for _, set in ipairs(which) do
                        if ns.PadBars.Opt(set, s) ~= own(set) then return true end
                    end
                    return false
                end,
                -- nil (the row's reset) puts each set back to its own default.
                set = function(v)
                    DUI.Batch(function()
                        for _, set in ipairs(which) do
                            local to = v
                            if to == nil then to = own(set) end
                            DUI:Set("ActionBars", "padBars.sets." .. set .. "." .. s, to)
                        end
                    end)
                end }
            -- Sets that disagree: the row says so, whatever control it is.
            row.shownAs = function(v) if v == nil then return "Varies" end end
            if src.disabled then
                row.disabled = function(get)
                    for _, r in ipairs(rows) do
                        if not (r.disabled and r.disabled(get)) then return false end
                    end
                    return true
                end
            end
            items[#items + 1] = row
        end
    end
    return items
end

-- The sets in order, All sets last; the card opens on All sets.
local padSetChoices = {}
for _, set in ipairs(ns.PadBars.SETS) do
    padSetChoices[#padSetChoices + 1] = { id = set, label = ns.PadBars.LABELS[set], items = padSetItems(set) }
end
padSetChoices[#padSetChoices + 1] = { id = "all", label = "All sets", items = padAllItems() }

local padGroups = {
    { switch = "padBars.enabled", label = "Daylight UI controller bars", desc = "Daylight UI's own drawing of the controller bars. The game's buttons still take every press.", items = {
        { type = "toggle", key = "padBars.enabled", label = "Daylight UI controller bars", since = "2.9.0",
          desc = "Daylight UI draws the four sets of controller buttons itself, so the set you hold can open up and the others step back. When off, the game's own controller bars show in the Daylight UI look.",
          search = "controller gamepad crossbar trigger" },
        { type = "toggle", key = "padBars.flash", label = "Flash when held", since = "2.9.0",
          desc = "The buttons of a set light up for a moment as you hold its trigger.", hidden = padOff },
        { type = "toggle", key = "padBars.ripple", label = "Ripple when held", since = "2.9.0",
          desc = "A soft ring of light spreads from a set as you hold its trigger.", hidden = padOff },
        { type = "toggle", key = "padBars.tight", label = "Tight layout", since = "3.0.5",
          search = "controller crossbar tight compact one row small low",
          desc = "The left trigger's set, the top set and the right trigger's set side by side in one row, with both triggers' set under the top one and the class buttons beside it: the bars sit lower, leaving more room above them. Each set keeps its own size, spacing and layout, and stays clear of its neighbors as it grows. A set you moved stays where you put it; Reset position brings it into the layout. When off, the sets sit where the game puts them.",
          hidden = padOff },
        { type = "toggle", key = "padBars.extra", label = "Extra buttons", since = "3.5",
          search = "controller L3 R3 LB RB stick trigger shoulder more buttons autorun ping",
          desc = "Gives every set two more buttons, pressing the left and right sticks (L3 and R3), and with a trigger held LB and RB too. With no trigger, L3 autoruns and R3 opens the ping wheel until you put something there; an empty LB or RB does what the game does with it, and an empty L3 or R3 on a trigger's set does nothing. Put an action on one from a spell's or item's Bind, pressing the extra button (holding the triggers for its set), or drop it on its picture; right-click a picture to empty it.",
          hidden = padOff },
        { type = "toggle", key = "padBars.classButtons", label = "Game's class buttons", since = "3.5.2",
          search = "controller class button aura form stance pet flyout wheel LB RB",
          desc = "The game's round class buttons (paladin auras, druid forms, warrior stances, hunter and warlock pets), opened with LB and LT or RB and RT. When off they are hidden, and LB and RB become extra buttons with every trigger. The game can bring one back in a fight (after learning a new one); it goes again once the fight ends.",
          hidden = function(get) return padOff(get) or get("padBars.extra") ~= true end },
        { type = "button", label = "Autorun", text = "Put on a button", since = "3.5.2",
          search = "controller L3 R3 LB RB extra autorun run",
          desc = "Puts the game's autorun on an extra button: press the one you want (holding the triggers for its set). With no trigger L3 autoruns until something else is put there.",
          hidden = function(get) return padOff(get) or get("padBars.extra") ~= true end,
          func = function() ns.PadExtra.BindCommand("TOGGLEAUTORUN") end },
        { type = "button", label = "Ping", text = "Put on a button", since = "3.5.2",
          search = "controller L3 R3 LB RB extra ping wheel",
          desc = "Puts the game's ping wheel on an extra button: press the one you want (holding the triggers for its set). With no trigger R3 pings until something else is put there.",
          hidden = function(get) return padOff(get) or get("padBars.extra") ~= true end,
          func = function() ns.PadExtra.BindCommand("TOGGLEPINGSYSTEM") end },
        { type = "button", label = "Reset extra buttons", text = "Reset", confirm = true, since = "3.5",
          search = "controller L3 R3 extra",
          desc = "Puts this character's extra buttons back to how they start, for the talents in use.",
          hidden = function(get) return padOff(get) or get("padBars.extra") ~= true end,
          func = function() ns.PadExtra.Reset() end },
        { type = "slider", key = "padBars.groupY", label = "Bars height", since = "3.0.6",
          min = ns.PadBars.SHIFT_RANGE.y[1], max = ns.PadBars.SHIFT_RANGE.y[2], step = 1, unit = "px",
          search = "controller crossbar position lower higher move group offset",
          desc = "Moves all the controller bars up or down together, from where the game puts them: every set you haven't moved by hand, the class buttons and their hints. Frames that start above the bars move with them.",
          hidden = padOff },
        { type = "slider", key = "padBars.groupX", label = "Bars sideways", since = "3.0.6",
          min = ns.PadBars.SHIFT_RANGE.x[1], max = ns.PadBars.SHIFT_RANGE.x[2], step = 1, unit = "px",
          search = "controller crossbar position left right move group offset",
          desc = "Moves all the controller bars left or right together, the same way.",
          hidden = padOff },
    } },
    -- Each set on its own, picked with Settings for.
    DaylightUI.Options.PickCard({ label = "Controller bar sets",
        desc = "Each set's size, layout and when it shows. Pick the set with Settings for, or All sets to change every one at once.",
        pickDesc = "Which controller bar set the rows below change. All sets changes every set at once.",
        pickHidden = padOff,
        choices = padSetChoices,
        start = "all",
        copy = { label = "Copy from", desc = "Another controller bar set whose settings to copy onto the one picked in Settings for.",
                 button = "Copy the set", buttonDesc = "Replaces the picked set's settings with the one above's. Where it sits stays.",
                 -- Nothing to copy while Daylight UI's controller bars are off, so the rows go with the rest.
                 -- Not onto All sets, which has no settings of its own.
                 can = function(id) return id ~= "all" and DUI:Get("ActionBars", "padBars.enabled") ~= false end,
                 fn = function(from, to) ns.PadBars.CopySet(from, to) end } }),
    { label = "The game's controller bars", desc = "The game's own controller bars.", items = {
        { type = "toggle", key = "padTargetMarks", label = "Targeting markers",
          desc = "The green L and red R above the controller bars, which show which shoulder button targets friends and which targets enemies. When off, they're hidden for a cleaner look; the buttons work the same.",
          hidden = function() return not DaylightUI.Pad.On() end },
        { type = "toggle", key = "padTriggerHints", label = "Trigger hints",
          desc = "The LT, RT and LT+RT under the left, right and bottom controller bars, which show the triggers that bring each bar up. When off, they're hidden for a cleaner look; the triggers work the same.",
          hidden = function() return not DaylightUI.Pad.On() end },
        { type = "toggle", key = "padClassHints", label = "Class button hints",
          desc = "The LB+LT and RB+RT under the round class buttons beside the bottom bar: paladin, druid and warrior spells, hunter and warlock pets. When off, they're hidden for a cleaner look; the buttons work the same.",
          hidden = function() return not DaylightUI.Pad.On() end },
        -- With Daylight UI's controller bars or the game's: it shapes both.
        { type = "dropdown", key = "padShape", label = "Button shapes", since = "3.0.5",
          values = { mixed = "Mixed", square = "All square", circle = "All round", diamond = "All diamond",
                     hexagon = "All hexagon", octagon = "All octagon", shield = "All shield" },
          order = { "mixed", "square", "circle", "diamond", "hexagon", "octagon", "shield" },
          search = "controller crossbar button shape square round circle diamond hexagon octagon shield",
          desc = "The outline the controller buttons are cut to, on Daylight UI's controller bars and the game's own. Mixed follows the shape picked for all bars, and with none picked is the game's: round face buttons, square D-pad buttons. Or one shape for every button, with the face buttons then the same size and spacing as the D-pad's. The menu wheel stays round.",
          hidden = function() return not DaylightUI.Pad.On() end },
    } },
    { label = "The game's controller bars fade", desc = "When the game's controller bars fade and how far, with its controller mode on.",
      items = (function()
          -- Off for a mouse player, so General's Fade page leaves it out too.
          local items = DaylightUI.Fade.Items("padBarsFade.", nil, noPad, "The game's controller bars")
          for _, item in ipairs(items) do
              item.since = "2.2.4"
              local own = item.hidden   -- kept: a bar in a fade group shows a line instead of its rows
              item.hidden = function(get) return noPad() or (own ~= nil and own(get) == true) end
          end
          return items
      end)() },
}
local hudGroups = {
    { label = "Daylight UI controller HUD", desc = "Daylight UI's look on the rest of the controller's screen. The game still takes every press.", items = {
        { type = "toggle", key = "padHud.enabled", label = "Daylight UI controller HUD", since = "2.9.0",
          desc = "Daylight UI draws the controller's menu wheel, spell wheels, button legend, swing ring, page marks and loot rolls in its own look. When off, they keep the game's look.",
          search = "controller gamepad radial wheel legend reticle" },
        { type = "toggle", key = "padHud.wheelNames", label = "Menu wheel names", since = "3.0.4",
          search = "controller gamepad radial wheel label name text",
          desc = "Every entry on the menu wheel shows its name under it. When off, only the entry you point at is named, in the middle.",
          hidden = function(get) return get("padHud.enabled") == false end },
        { type = "toggle", key = "padHud.panels", label = "Panel behind the game's controller pop-ups", since = "3.0.6",
          search = "controller gamepad flyout wheel blessings pet roll loot background panel disc",
          desc = "A panel in your windows' look sits behind the spell and pet wheels (class buttons, pet menus) and the loot roll list, so they read over any ground. When off, their buttons and cards float over the world.",
          hidden = function(get) return get("padHud.enabled") == false end },
    } },
}
-- A bar's single Visible row combines its fade choices (bars.<bar>.fade.mode) and its
-- hiding ones (bars.<bar>.visible; a hidden bar can't be clicked, unlike a faded
-- one) in one list. It's keyed on the visible setting so a search jump finds it, and
-- it reads and writes both. In a fade group the group's fade wins, so the row
-- only shows or hides the bar and leaves the bar's own fade as it was, but for
-- "Always": that takes the bar out of its group and keeps it on screen.
local visibleRow, pagingItems
local HIDES = { hidden = "Hidden", nocombat = "Hidden in combat", combat = "Hidden out of combat" }
local HIDE_ORDER = { "nocombat", "combat", "hidden" }
visibleRow = function(def, k)
    local caps = ns.Bars.KINDS[def.kind].Caps
    local show = ns.Bars.CHOICES[caps.show]
    local Fade = DaylightUI.Fade
    local values, order = {}, {}
    for _, m in ipairs(Fade.MODE_ORDER) do
        values[m] = m == "never" and show.values.always or Fade.MODES[m]
        order[#order + 1] = m
    end
    for _, v in ipairs(HIDE_ORDER) do
        if show.values[v] then values["hide:" .. v] = HIDES[v]; order[#order + 1] = "hide:" .. v end
    end
    local fadePath = "bars." .. def.key .. ".fade"
    local function grouped() return Fade.GroupOf("ActionBars", fadePath) ~= nil end
    local groupValues, groupOrder = { never = values.never }, { "never" }
    -- "Always" would be wrong for a bar that fades with its group: that's "Shown",
    -- and Always is the way out of the group.
    if caps.show == "action" then
        groupValues.never, groupValues.leave = "Shown", values.never
        groupOrder[2] = "leave"
    end
    for _, v in ipairs(order) do
        if string.find(v, "^hide:") then
            groupValues[v] = values[v]
            groupOrder[#groupOrder + 1] = v
        end
    end
    local function pick(visible, mode)
        if visible ~= nil and visible ~= "always" and values["hide:" .. visible] then return "hide:" .. visible end
        if grouped() then return "never" end
        return values[mode or "never"] and mode or "never"
    end
    return { type = "dropdown", key = k("visible"), alsoKeys = { k("fade.mode") }, label = "Visible", values = values, order = order,
        choices = function()
            if grouped() then return groupValues, groupOrder end
            return values, order
        end,
        desc = Fade.MODE_DESC .. " Hidden (in combat, out of combat or always): gone, and its buttons can't be clicked.",
        get = function() return pick(DUI:Get("ActionBars", k("visible")), DUI:Get("ActionBars", k("fade.mode"))) end,
        set = function(v)
            if v == "leave" then
                local g = Fade.GroupOf("ActionBars", fadePath)
                DUI.Batch(function()
                    DUI:Set("ActionBars", k("visible"), "always")
                    DUI:Set("ActionBars", k("fade.mode"), "never")
                    if g then Fade.LeaveGroup(g.id, "ActionBars:" .. fadePath) end
                end)
                return
            end
            local hide = string.match(v, "^hide:(.+)$")
            DUI:Set("ActionBars", k("visible"), hide or "always")
            if not grouped() then DUI:Set("ActionBars", k("fade.mode"), hide and "never" or v) end
        end,
        default = function()
            local d = ns.DEFAULTS.bars[def.key]
            return pick(d.visible, d.fade and d.fade.mode)
        end }
end

-- Bars 2-8 paging (Paging.lua): one page choice per stance, form, held modifier or target
-- the player has. Each page is named by the bar that shows it, pages 7-10 by the
-- form that shows them on bar 1. The menu lists the bars by their own number, then
-- the forms' pages, then the spare ones: the game's page numbers jump around.
local function pageChoices()
    local L, Paging = DaylightUI.L, ns.Paging
    local values, order, named = { [0] = L["No change"] }, { 0 }, {}
    local function add(page, name)
        if named[page] then return end
        named[page] = true
        values[page] = name
        order[#order + 1] = page
    end
    for _, def in ipairs(ns.Bars.DEFS) do
        if def.kind == "action" and def.page then add(def.page, L[def.label]) end
    end
    for _, state in ipairs(Paging.STATES) do
        local n = tonumber(string.match(state.cond, "^%[bonusbar:(%d)%]$"))
        if n and Paging.Has(state) then add(6 + n, string.format(L["Action Bar 1 in %s"], L[state.name])) end
    end
    for _, state in ipairs(Paging.STATES) do
        if state.ownPage and Paging.Has(state) and Paging.ProwlBar() then add(state.ownPage, string.format(L["Action Bar 1 in %s"], L[state.name])) end
    end
    for page = 1, Paging.PAGES do add(page, string.format(L["Spare page %d"], page)) end
    return values, order
end

pagingItems = function(def, k, hidden)
    local Paging = ns.Paging
    local intro = def.paged
        and "This bar can show another page of buttons while you hold a key, or when your target is friendly or an enemy. Your stances and forms change it too, unless you switch that off below. Pick a spare page to fill it with spells of its own."
        or "This bar can show another page of buttons while you're in a stance or form, while you hold a key, or when your target is friendly or an enemy. Pick a spare page to fill it with spells of its own."
    local items = { { type = "text", label = intro, hidden = hidden } }
    if def.paged then
        items[#items + 1] = { type = "toggle", key = k("autoPage"), label = "Change with forms and stances", search = "Paging",
            desc = "Your stances, forms, stealth and the page keys swap this bar's buttons, as in the game. When off, it always shows its own buttons. Vehicles still take it over.",
            disabled = hidden }
        items[#items + 1] = { type = "toggle", key = k("prowlBar"), label = "Own bar while prowling", search = "Paging Prowl",
            desc = "While you prowl, this bar shows a page of its own instead of your Cat Form buttons, like the game's Prowl bar. Fill it with the spells you open with.",
            hidden = function(get)
                if type(hidden) == "function" and hidden(get) then return true end
                return hidden == true or Paging.Class() ~= "DRUID"
            end,
            disabled = function(get) return get(k("autoPage")) == false end }
        items[#items + 1] = { type = "text", label = "Powershifting: the game takes a moment to confirm a new form, and shows your caster bar until it does. Put /click DaylightUICat (or DaylightUIBear, DaylightUIMoonkin) at the top of your shift macro and this bar swaps the moment you press it.",
            hidden = function(get)
                if type(hidden) == "function" and hidden(get) then return true end
                return hidden == true or Paging.Class() ~= "DRUID"
            end }
    end
    for _, state in ipairs(Paging.STATES) do
        if state.held or not def.paged then   -- bar 1's forms already page it
            items[#items + 1] = { type = "dropdown", key = k("paging." .. state.id), label = state.name .. " page", search = "Paging",
                desc = "Which page of buttons this bar shows " .. state.when .. ". Your keybinds cast what the bar shows. No change keeps the bar's own buttons."
                    .. ((state.id == "help" or state.id == "harm") and " A held key's page comes first, then this one, then your stance or form." or ""),
                choices = pageChoices,
                hidden = function(get) return not Paging.Has(state) end,
                disabled = hidden }
        end
    end
    return items
end

local CORNERS = { topleft = "Top left", topright = "Top right", bottomleft = "Bottom left", bottomright = "Bottom right" }
local CORNER_ORDER = { "topleft", "topright", "bottomleft", "bottomright" }

-- One bar's cards, from Bars.DEFS and each kind's Caps: its shape, when it
-- shows and how it fades, and its paging. Returns them and its Visible row.
local function barCards(def)
    local caps = ns.Bars.KINDS[def.kind].Caps
    local R = ns.Shape.RANGES
    local k = function(s) return "bars." .. def.key .. "." .. s end
    -- A hidden bar's shape and fade options wait until it shows again.
    local hidden = function(get) return get(k("visible")) == "hidden" end
    local items = {}
    if caps.icons then
        items[#items + 1] = { type = "slider", key = k("icons"), label = "Buttons", min = caps.icons[1], max = caps.icons[2], step = 1,
                              desc = "How many buttons this bar shows.",
                              disabled = hidden }
    end
    if caps.rows then
        items[#items + 1] = { type = "slider", key = k("rows"), label = "Rows", min = R.rows[1], max = R.rows[2], step = 1,
                              desc = "How many rows the buttons wrap into (columns when the bar is vertical).", disabled = hidden }
    end
    items[#items + 1] = { type = "slider", key = k("size"), label = "Button size", min = R.size[1], max = R.size[2],
                          step = R.size[3], desc = "Size as a percent of the button's normal size: 100 is the game's own button size.", disabled = hidden }
    if caps.height then
        items[#items + 1] = { type = "slider", key = k("height"), label = "Button height", min = R.height[1], max = R.height[2],
                              step = R.height[3], disabled = hidden,
                              desc = "Each button's height as a percent of its width. 100 is square; lower makes wide, flat buttons. The icon is cropped to fit, never stretched." }
    end
    items[#items + 1] = { type = "slider", key = k("pad"), label = "Button spacing", min = R.pad[1], max = R.pad[2], step = 1, unit = "px",
                              desc = "The gap between this bar's buttons.",
                          disabled = hidden }
    items[#items + 1] = { type = "toggle", key = k("vertical"), label = "Vertical bar",
                          desc = "Buttons run top to bottom instead of left to right.", disabled = hidden }
    if def.kind == "totem" then
        items[#items + 1] = { type = "toggle", key = k("sets"), label = "Show every totem set",
                              desc = "A bar for each Call spell you know, each with its own call button and totems. Right-click a totem to pick another.",
                              hidden = function() return not ns.Totems.IsShaman() end, disabled = hidden }
    end
    if caps.rows then
        -- No saved pick follows the bar's own way (Bars.Corner), so the row reads it.
        items[#items + 1] = { type = "dropdown", key = k("corner"), label = "Start corner",
                              values = CORNERS, order = CORNER_ORDER, disabled = hidden,
                              desc = "The corner the first button sits in. The buttons fill away from it, row by row (column by column on a vertical bar). Bottom left with 3 buttons a row puts 1, 2, 3 along the bottom, like a side-button mouse.",
                              get = function() return ns.Bars.Corner(def) end,
                              set = function(v) DUI:Set("ActionBars", k("corner"), v) end,
                              default = function() return ns.Bars.Corner(def, ns.DEFAULTS.bars[def.key]) end }
    end
    local when, vis = {}, nil
    for _, item in ipairs(DaylightUI.Fade.Items("bars." .. def.key .. ".fade.", nil, hidden, def.label)) do
        -- The fade's Visible row is replaced by the bar's own, which can also hide it (visibleRow).
        if item.key == k("fade.mode") then
            vis = visibleRow(def, k)
            when[#when + 1] = vis
        else
            when[#when + 1] = item
        end
    end
    local cards = { { label = "Shape", items = items }, { label = "When it shows", items = when } }
    if def.kind == "action" and def.page then
        cards[#cards + 1] = { label = "Paging", items = pagingItems(def, k, hidden) }
    end
    return cards, vis
end

-- Every bar in a list, its switch beside its name; the picked bar's settings
-- in cards beside it. An action bar can copy another's shape and fade.
local SHAPE_FIELDS = { "icons", "rows", "size", "height", "pad", "vertical", "corner", "visible" }
-- The size given to a bar with the mouse wheel in unlock mode.
local function copyScale(from, to)
    local keys = {}
    for _, def in ipairs(ns.Bars.DEFS) do keys[def.key] = ns.Bars.MoverKey(def) end
    local Movers = DaylightUI.Movers
    Movers.SetPieceScale(keys[to], Movers.PieceScale(keys[from]))
end
local function isAction(key)
    for _, def in ipairs(ns.Bars.DEFS) do
        if def.key == key then return def.kind == "action" end
    end
    return false
end
-- The totem timers aren't a bar, but they sit with the totem bar.
local timersOff = function(get) return get("totemTimers") ~= true end
local timerItems = {
    { type = "toggle", key = "totemTimers", label = "Show totem timers",
      desc = DaylightUI.IS_RETAIL and "A countdown icon for each totem, guardian or other summon you have out."
          or "A countdown icon for each totem you have down." },
    { type = "slider", key = "totemTimersSize", label = "Size", min = 50, max = 200, step = 5,
      desc = "How big the totem timers are, in percent.", disabled = timersOff },
    { type = "slider", key = "totemTimersGap", label = "Spacing", min = 0, max = 20, step = 1,
      desc = "The space between two totem timers.", disabled = timersOff },
    { type = "toggle", key = "totemTimersElements", label = "Color by element",
      desc = "Each timer's edge in its element's color: fire, earth, water or air. Off, they share the usual border color.",
      hidden = function() return DaylightUI.IS_RETAIL end,
      disabled = timersOff },
    { type = "toggle", key = "totemTimersSwipe", label = "Show the sweep",
      desc = "A dark sweep across each icon as its totem runs out.", disabled = timersOff },
    { type = "toggle", key = "totemTimersShowTime", label = "Show time left",
      desc = "How long each totem has left, on its icon.", disabled = timersOff },
    { type = "dropdown", key = "totemTimersTimePos", label = "Time left position",
      values = { top = "Top", middle = "Middle", bottom = "Bottom" }, order = { "top", "middle", "bottom" },
      desc = "Where the time sits: on the icon's top edge, across its middle, or on its bottom edge.",
      disabled = function(get) return timersOff(get) or get("totemTimersShowTime") ~= true end },
    { type = "slider", key = "totemTimersTimeSize", label = "Time left text size", min = 8, max = 20, step = 1,
      desc = "Text size of the time left on each totem timer.",
      disabled = function(get) return timersOff(get) or get("totemTimersShowTime") ~= true end },
}
for _, item in ipairs(DaylightUI.Fade.Items("totemTimersFade.", nil, timersOff)) do timerItems[#timerItems + 1] = item end
-- What each bar showed before its switch went off this session, so switching
-- it on again brings that back (Hidden in combat stays Hidden in combat).
local shownAs = {}
local barChoices = {}
for _, def in ipairs(ns.Bars.DEFS) do
    local cards, vis = barCards(def)
    if def.key == "totem" then
        -- Right under the bar's own cards: it belongs with them.
        cards[#cards + 1] = { label = "Totem timers", items = timerItems, stack = true,
            desc = DUI.IS_RETAIL and "The countdown icons for your totems, guardians and other summons, above the player frame. Move them in unlock mode. They need Daylight UI's player frame: the game's own shows them itself."
                or "The countdown icons for your totems, above the player frame. Move them in unlock mode." }
    end
    local key = "bars." .. def.key .. ".visible"
    local function on()
        local v = DUI:Get("ActionBars", key)
        if v ~= "hidden" and v ~= nil then shownAs[def.key] = v end
        return v ~= "hidden"
    end
    barChoices[#barChoices + 1] = { id = def.key, label = def.label, cards = cards, on = on,
        -- Only the bar's own Visible setting: a bar that fades keeps fading.
        setOn = function(want)
            if want == on() then return end
            DUI:Set("ActionBars", key, want and (shownAs[def.key] or "always") or "hidden")
        end,
        note = function() return (vis.choices())[vis.get()] end }
end
local layoutGroups = DaylightUI.Widgets.PickList({ label = "Your bars", page = "ActionBars.barlayout",
    desc = "Pick a bar to set it up. The switch shows or hides it.",
    rowDesc = "Click the name to set this bar up. The switch shows or hides it.",
    pickHint = "Click to set this bar up.",
    onHint = "Click to show this bar.",
    offHint = "Click to hide this bar.",
    choices = barChoices,
    copy = { label = "Copy from", row = "Another bar", none = "Pick a bar",
             desc = "Another action bar whose shape and fade to copy onto the picked one.",
             button = "Copy the bar", buttonDesc = "Replaces the picked bar's size, shape and fade with the one above's. Where it sits stays.",
             can = isAction,
             fn = function(from, to)
                 local function copy(field)
                     local v = DUI:Get("ActionBars", "bars." .. from .. "." .. field)
                     -- An unset corner follows the bar's own way, so it's copied unset too.
                     if v ~= nil or field == "corner" then DUI:Set("ActionBars", "bars." .. to .. "." .. field, v) end
                 end
                 for _, f in ipairs(SHAPE_FIELDS) do copy(f) end
                 for _, f in ipairs(DaylightUI.Fade.FIELDS) do copy("fade." .. f) end
                 copyScale(from, to)
             end } })
local layoutDesc = "Switch bars on and off, and set each one's size and shape."

-- The Cooldown Manager gets its own section next to Action Bars: one page with its
-- per-character toggles (the layout itself is built on screen).
local Data = ns.CdmData
-- Profiles: named layouts for your class, one picked per talent set. New, Copy,
-- Rename and Delete act on the profile of the talent set in use.
local function inUse() return Data.Active() end
local function refreshAll()
    ns.CdmRows.Refresh()
    local Panel = DaylightUI.OptionsPanel
    if Panel and Panel.Refresh then Panel.Refresh() end
end
local function profileChoices(g)
    local values, order = { none = DaylightUI.L["None"] }, { "none" }
    for _, p in ipairs(Data.Profiles(nil, g)) do values[p.id] = p.name; order[#order + 1] = p.id end
    return values, order
end
local function setRow(g)
    -- Retail picks a layout per spec, and no class has every row's spec.
    local retail = DaylightUI.IS_RETAIL
    return { type = "dropdown", key = "cdm.use" .. g,
        label = string.format(retail and "Spec %d cooldown layout" or "Talent set %d cooldown layout", g),
        desc = retail and "Which cooldown layout this spec uses. The spec's own layouts show here, from every character of this class."
            or "Which cooldown layout this talent set uses. Your class's layouts show here, from every character of this class.",
        hidden = retail and function() return g > Data.Count() end or nil,
        disabled = function(get) return get("cooldowns") ~= true end,
        choices = function() return profileChoices(g) end,
        get = function() return Data.Use(g) or "none" end,
        set = function(id) Data.Assign(g, id ~= "none" and id or nil); refreshAll() end }
end
local function current() return Data.Use(inUse()) end
local function currentName()
    local p = Data.Profile(current())
    return p and tostring(p.name) or ""
end
-- Retail has a row per spec; the ones past the class's own are hidden. Added after
-- the first two once the page is built (addSpecRows).
local function addSpecRows(pages)
    if not DaylightUI.IS_RETAIL then return pages end
    for _, g in ipairs(pages[1].groups) do
        if g.label == "Profiles" then
            for n = 3, Data.MAX_SPECS do table.insert(g.items, n, setRow(n)) end
        end
    end
    return pages
end

-- Everything below the master switch does nothing while it's off.
local cdmOff = function(get) return get("cooldowns") ~= true end
local noProfile = function(get) return cdmOff(get) or current() == nil end
local cdmPages = {
    { id = "cdm.layout", label = "Cooldown layout",
      desc = DaylightUI.IS_RETAIL
          and "Your own cooldown layout: every spell the Cooldown Manager tracks as an icon or a bar, placed where you like and snapped together. Layouts are profiles: each spec has its own, as many as you like."
          or "Your own cooldown layout: every spell the Cooldown Manager tracks as an icon or a bar, placed where you like and snapped together. Layouts are profiles: as many per class as you like, one for each talent set.",
      groups = {
          { switch = "cooldowns", label = "Cooldown Manager", items = {
              { type = "toggle", key = "cooldowns", label = "Use Daylight UI's Cooldown Manager", reload = true,
                desc = "Daylight UI style layout and look for the game's Cooldown Manager. When off, it's left exactly as the game draws it and /cdm opens the game's own settings." },
              { type = "button", label = "Edit layout", text = "Edit on screen",
                desc = "Opens the layout editor right on your screen, on the profile your talent set uses: pull spells up from the tray, drag them where you want them, hook them together, click one to change it. Type /cdm to open it any time. Out of combat only.",
                disabled = cdmOff,
                func = function() ns.CdmEditor.Open(inUse()) end },
          } },
          { label = "Profiles", items = {
              setRow(1),
              setRow(2),
              { type = "text", label = function()
                    local L = DaylightUI.L
                    local name = currentName()
                    if DaylightUI.IS_RETAIL then
                        if name == "" then
                            return string.format(L["You're in %s, which has no profile. New and Import make one for it."], Data.SetName(inUse()))
                        end
                        return string.format(L["You're in %s. The buttons below work on its profile, %s."], Data.SetName(inUse()), name)
                    end
                    if name == "" then
                        return string.format(L["You're on talent set %d, which has no profile. New and Import make one for it."], inUse())
                    end
                    return string.format(L["You're on talent set %d. The buttons below work on its profile, %s."], inUse(), name)
                end },
              { type = "button", key = "cdm.new", label = "New cooldown layout", text = "New",
                desc = "An empty cooldown layout, used by the talent set you're in.",
                disabled = cdmOff,
                func = function()
                    DaylightUI.Widgets.Prompt(DaylightUI.L["Name for the new profile:"], "", function(name)
                        Data.Assign(inUse(), Data.NewProfile(name, nil, nil, inUse()))
                        refreshAll()
                    end)
                end },
              { type = "button", key = "cdm.copy", label = "Copy cooldown layout", text = function() local n = currentName(); return n ~= "" and string.format(DaylightUI.L["Copy %s"], n) or DaylightUI.L["Copy"] end,
                desc = "A copy of the cooldown layout you're using, used by the talent set you're in from now on.",
                disabled = noProfile,
                func = function()
                    local id = current()
                    DaylightUI.Widgets.Prompt(DaylightUI.L["Name for the copy:"], currentName(), function(name)
                        local new = Data.CopyProfile(id, name)
                        if new then Data.Assign(inUse(), new) end
                        refreshAll()
                    end)
                end },
              { type = "button", key = "cdm.rename", label = "Rename cooldown layout", text = function() local n = currentName(); return n ~= "" and string.format(DaylightUI.L["Rename %s"], n) or DaylightUI.L["Rename"] end,
                desc = "A new name for the cooldown layout you're using.",
                disabled = noProfile,
                func = function()
                    local id = current()
                    DaylightUI.Widgets.Prompt(string.format(DaylightUI.L["Rename %s:"], currentName()), currentName(), function(name)
                        Data.RenameProfile(id, name)
                        refreshAll()
                    end)
                end },
              { type = "button", key = "cdm.delete", label = "Delete cooldown layout", text = function() local n = currentName(); return n ~= "" and string.format(DaylightUI.L["Delete %s"], n) or DaylightUI.L["Delete"] end, confirm = true,
                desc = "Deletes the cooldown layout you're using, for every character of this class. Talent sets that used it have none.",
                disabled = noProfile,
                func = function()
                    Data.DeleteProfile(current())
                    refreshAll()
                end },
              { type = "button", key = "cdm.export", label = "Export cooldown layout", text = "Copy as text",
                desc = "The cooldown layout you're using as text to share: every spell with its options, the groups and the Cooldown Manager's look.",
                disabled = noProfile,
                func = function() ns.CdmImport.ShowExport(current()) end },
              { type = "button", key = "cdm.import", label = "Import a layout", text = "Paste a string",
                desc = "A layout from Daylight UI's Export, the game's own Cooldown Manager, a guide or another UI. It becomes a new cooldown layout, used by the talent set you're in.",
                disabled = cdmOff,
                func = function() ns.CdmImport.Open(inUse(), refreshAll) end },
          } },
          { label = "Look", items = {
              DaylightUI.Options.BarRow("media.cdm", "Cooldown bar", "the Cooldown Manager's bars", cdmOff),
              DaylightUI.Options.BackRow("media.cdm", "Cooldown bar", "the Cooldown Manager's bars", cdmOff),
              { type = "toggle", key = "cdm.on", label = "Use my layout on this character",
                desc = "Your own layout on this character. When off, this character's spells show where the game puts them, still in Daylight UI's look, for both talent sets, and your picks above wait until you turn it back on. Picking None for a talent set does the same for that set alone. Saved for this character.",
                disabled = cdmOff,
                get = function() return Data.Switch("on") end,
                set = function(v) Data.SetSwitch("on", v); ns.CdmRows.Refresh() end },
              { type = "toggle", key = "cdmKeybinds", since = "1.5.2", label = "Show keybinds on icons",
                desc = "The key that casts each spell, on its icon. It reads your action bars, so a spell on no bar shows none. Any icon can change this in the layout editor.",
                disabled = cdmOff },
          } },
          DaylightUI.Options.BarFxCard({ module = "ActionBars", gate = cdmOff,
              desc = "How every Cooldown Manager bar moves. A bar's own card in the layout editor can give it its own.", choices = {
              { id = "cdm", label = "Cooldown bar", base = "cdmBarFx.", kind = "cooldown" } } }),
          DaylightUI.Fade.Card("cdmFade.", nil, cdmOff, "Cooldown Manager"),
      } },
}

-- The Cooldown Manager's own icon look, after its Look card. Off with the
-- Cooldown Manager.
do
    addSpecRows(cdmPages)
    local groups = cdmPages[1].groups
    local at = #groups
    for i, g in ipairs(groups) do if g.label == "Look" then at = i end end
    for _, g in ipairs(lookCards("cdm")) do
        for _, item in ipairs(g.items) do
            local own = item.disabled
            item.disabled = function(get) return cdmOff(get) or (own ~= nil and own(get) == true) end
        end
        at = at + 1
        table.insert(groups, at, g)
    end
end

do
    local Options = DaylightUI.Options
    local abOrder = 110
    Options.RegisterSection("CooldownManager", "Cooldown Manager", abOrder + 1)
    for i, p in ipairs(cdmPages) do
        Options.RegisterPage({
            id = p.id, section = "CooldownManager", label = p.label, desc = p.desc, order = i * 10,
            scope = "ActionBars", defaults = ns.DEFAULTS, groups = p.groups,
        })
    end
end

-- Controller > Wheels: the player's own wheels, made and put on an extra button
-- here, filled from a spell's or item's Bind.
local wheelPicked     -- the wheel the rows below the list are about
local function wheels() return ns.PadExtra.Wheels() end
local function picked()
    local list = wheels()
    for _, w in ipairs(list) do
        if w.id == wheelPicked then return w.id end
    end
    return list[1] and list[1].id or nil
end
local function noExtras(get) return padOff(get) or get("padBars.extra") ~= true end
local function noWheel(get) return noExtras(get) or picked() == nil end
-- The rows shown change with the wheels made: the page drawn again.
local function refreshPage()
    local P = DUI.OptionsPanel
    if P and P.IsShown and P.IsShown() and P.Refresh then P.Refresh() end
end
local function bindWheel(id)
    local a = id and ns.PadExtra.WheelAction(id)
    if a then
        DUI.Pad.BindAction({ action = a, icon = ns.PadExtra.Look(a), name = ns.PadExtra.WheelName(id) })
    end
end
local wheelItems = {
    { type = "text", label = "Turn on Extra buttons (Action Bars, under Controller bar sets) first: a wheel opens from one of them.",
      hidden = function(get) return not noExtras(get) end },
    { type = "text", label = "Press the wheel's button, then point the right stick at a place and let it go back: that place is used, as on the game's own wheels. Or hold the button, point and let go of it. Pressing the button again puts the wheel away. Fill a place from a spell's or item's Bind: press the wheel's button and pick the place the same way.",
      hidden = noExtras },
}
-- One row per wheel: its own button to put it on an extra button, which also
-- says where it is now.
for i = 1, ns.PadExtra.WHEEL_MAX do
    local function id() local w = wheels()[i]; return w and w.id end
    wheelItems[#wheelItems + 1] = { type = "button", label = string.format(DUI.L["Wheel %d"], i), noSearch = true,
        text = function()
            local where = id() and ns.PadExtra.WheelPlace(id())
            return where or DUI.L["Put on a button"]
        end,
        desc = "Puts this wheel on an extra button: press the one you want (holding the triggers for its set). It moves from the one it was on.",
        hidden = function(get) return noExtras(get) or id() == nil end,
        func = function() bindWheel(id()) end }
    -- Its picture on the extra button: its first place's, another place's, or one of a few.
    wheelItems[#wheelItems + 1] = { type = "dropdown", label = "Picture", noSearch = true,
        desc = "What the wheel's extra button shows.",
        choices = function()
            local PE = ns.PadExtra
            local v, o = { first = DUI.L["Its first place"] }, { "first" }
            local wid = id()
            for n = 1, PE.WHEEL_SLOTS do
                local a = wid and PE.WheelSlot(wid, n)
                local tex = a and PE.Look(a)
                if tex then
                    local name = a.kind == "spell" and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(a.id)
                        or (a.kind == "item" or a.kind == "toy") and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(a.id)
                        or a.name or string.format(DUI.L["Place %d"], n)
                    v["p" .. n] = "|T" .. tex .. ":16:16|t " .. tostring(name)
                    o[#o + 1] = "p" .. n
                end
            end
            for _, c in ipairs(PE.WHEEL_ICONS) do
                v[c.key] = "|T" .. c.icon .. ":16:16|t " .. DUI.L[c.name]
                o[#o + 1] = c.key
            end
            return v, o
        end,
        hidden = function(get) return noExtras(get) or id() == nil end,
        get = function()
            local w = wheels()[i]
            return w and w.icon or "first"
        end,
        set = function(k) if id() then ns.PadExtra.SetWheelIcon(id(), k) end end }
end
wheelItems[#wheelItems + 1] = (
    { type = "button", label = "New wheel", text = "Create", since = "3.6",
      search = "controller wheel radial ring custom create add",
      desc = "Makes a new empty wheel, listed below. Put it on a button there, then fill its places.",
      hidden = noExtras,
      disabled = function() return #wheels() >= ns.PadExtra.WHEEL_MAX end,
      func = function()
          wheelPicked = ns.PadExtra.NewWheel()
          if wheelPicked and DUI.Sound then DUI.Sound.Play("snap") end
          DUI.Fire("OptionsChanged")
          refreshPage()
      end })
local removeItems = {}
removeItems[#removeItems + 1] = { type = "dropdown", label = "Wheel to remove", noSearch = true,
    desc = "The wheel Remove wheel deletes.",
    choices = function()
        local v, o = {}, {}
        for _, w in ipairs(wheels()) do
            local k = tostring(w.id)
            v[k] = ns.PadExtra.WheelName(w.id)
            o[#o + 1] = k
        end
        return v, o
    end,
    hidden = noWheel,
    get = function() local id = picked(); return id and tostring(id) or nil end,
    set = function(k) wheelPicked = tonumber(k) end }
removeItems[#removeItems + 1] = { type = "button", label = "Remove wheel", text = "Remove", confirm = true, since = "3.6",
    search = "controller wheel radial delete remove",
    desc = "Deletes the wheel picked above, and takes it off the button it's on.",
    hidden = noWheel,
    func = function()
        local id = picked()
        if id then ns.PadExtra.RemoveWheel(id) end
        wheelPicked = nil
        DUI.Fire("OptionsChanged")
        refreshPage()
    end }
local wheelGroups = {
    { label = "Wheels", desc = "Your own wheels: eight places each, opened from the extra button you put one on.", items = wheelItems },
    { label = "Remove a wheel", desc = "Deletes one of your wheels.", items = removeItems,
      hidden = function() return #wheels() == 0 end },
}
-- How every wheel looks, after the wheels' own cards.
do
    local cards = lookCards("padWheel")
    local g = cards[1]
    if g then
        table.insert(g.items, 1, { type = "slider", key = "padHud.wheelEmpty", label = "Empty places", since = "3.6",
            min = 0, max = 1, step = 0.05, unit = "%",
            search = "controller wheel radial empty slot place spell pet flyout",
            desc = "How much an empty place shows on the game's spell and pet wheels. 0 hides them. Your own wheels always show theirs, so you can see which places are free." })
        table.insert(g.items, 2, { type = "button", label = "Reset the wheel look", text = "Reset", confirm = true, since = "3.6",
            desc = "The wheels follow All bars' button look again (round unless every button is another shape).",
            func = function()
                DUI:Set("ActionBars", "barLooks.padWheel", {})
                refreshPanel()
            end })
        wheelGroups[#wheelGroups + 1] = g
    end
end

-- The game's arrow by the backpack flips the same setting, so keep the switch in step with it.
DUI.RegisterEvent("EXPAND_BAG_BAR_CHANGED", function(_, on)
    DUI.Fire("SettingChanged", "ActionBars", "expandBagBar", on)
end)

ns.OPTIONS = { pages = {
    -- The rail lists them Bars, Button look, Bag bar and menu (Options/Groups.lua).
    { id = "bars", label = "Button look", desc = "How the buttons look, on every bar or on one bar of your choice.",
      groups = look, onShow = lookShown },
    { id = "menus", label = "Bag bar and menu", desc = "The bag buttons and the row of small buttons that open your windows.",
      groups = menus },
    { id = "barlayout", label = "Bars",
      desc = layoutDesc,
      groups = layoutGroups },
    -- Its fade stays one of the Action Bars card's parts on General's Fade page.
    { id = "controller", section = "Controller", order = 10, label = "Action Bars", hidden = noPad, fadeSection = "ActionBars",
      desc = "The controller's action bars: Daylight UI's own, the game's button hints and how they fade.",
      groups = padGroups },
    { id = "controllerwheels", section = "Controller", order = 15, label = "Wheels", hidden = noPad,
      desc = "Your own wheels of spells and items, opened from an extra button.",
      groups = wheelGroups },
    { id = "controllerhud", section = "Controller", order = 20, label = "HUD", hidden = noPad,
      desc = "The menu wheel, spell wheels, button legend and the rest of the controller's screen.",
      groups = hudGroups },
} }
