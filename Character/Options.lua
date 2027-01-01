-- The character window's options, as data.

local _, DUI = ...
DUI.Char = DUI.Char or {}   -- the character window's own namespace
local ns = DUI.Char

local lookRows = DUI.Options.LookRows("frameStyle", nil)

local MODES = { accent = "Accent color", class = "Class color", gradient = "Class gradient", custom = "One color" }
local HEAD_MODES = { group = "Each its own", accent = "Accent color", class = "Class color", gradient = "Class gradient",
                     custom = "One color" }
local LINE_MODES = { tab = "Like the tab underline", accent = "Accent color", class = "Class color", gradient = "Class gradient",
                     custom = "One color" }

local function mode(key, label, values, order, desc)
    return { type = "dropdown", key = "colors." .. key .. "Mode", label = label, values = values, order = order, desc = desc }
end
-- Color swatches only show while their menu is on "One color", or "Each its own"
-- for the group colors.
local function color(key, label, when, desc)
    return { type = "color", key = "colors." .. key, label = label, desc = desc,
             hidden = function(get) return get("colors." .. when.key .. "Mode") ~= when.mode end }
end
-- game: "forever" or "retail" when the group is only on that sheet.
local function groupColor(key, label, game)
    local c = color(key, label, { key = "head", mode = "group" },
                    "This group's header. The other pages use the six colors in turn.")
    local hidden = c.hidden
    c.hidden = function(get)
        if game and (game == "retail") ~= (DaylightUI.IS_RETAIL == true) then return true end
        return hidden(get)
    end
    return c
end

-- Retail's gear rows. A preset is only a shortcut that sets the rows below it,
-- so it's read back from them, and "custom" when they match none.
local GEAR = "Gear display"
local function forever() return DaylightUI.IS_RETAIL ~= true end
local PRESETS = {
    original = { names = true, level = "long", track = "off", enchant = "full", gems = "off",
                 warnEnchant = false, warnEmpty = false, warnSocket = false },
    compact = { names = true, level = "short", track = "full", enchant = "stats", gems = "inline",
                warnEnchant = true, warnEmpty = true, warnSocket = true },
    minimal = { names = false, level = "number", track = "rank", enchant = "stats", gems = "icon",
                warnEnchant = true, warnEmpty = true, warnSocket = true },
}
local SIZES = {
    small = { name = 12, level = 12, enchant = 12, alert = 12 },
    balanced = { name = 14, level = 14, enchant = 14, alert = 13 },
    large = { name = 17, level = 16, enchant = 16, alert = 15 },
}
local function matching(sets, path)
    for name, set in pairs(sets) do
        local same = true
        for k, v in pairs(set) do same = same and DaylightUI:Get("Character", path .. k) == v end
        if same then return name end
    end
    return "custom"
end
local function shortcut(label, desc, sets, path, start, values, order)
    return { type = "dropdown", label = label, desc = desc, values = values, order = order, hidden = forever, since = "3.4",
             shownAs = function(v) return v == "custom" and DUI.L["Custom"] or nil end,
             get = function() return matching(sets, path) end,
             set = function(name)
                 for k, v in pairs(sets[name] or {}) do DaylightUI:Set("Character", path .. k, v) end
             end,
             default = function() return start end }
end
local function gearRow(kind, key, label, desc, more)
    local row = { type = kind, key = "gear." .. key, label = label, desc = desc, hidden = forever, since = "3.4" }
    for k, v in pairs(more or {}) do row[k] = v end
    return row
end
local function gearSize(key, label)
    return gearRow("slider", "size." .. key, label, "How big this line is.", { min = 11, max = 17, step = 1 })
end

ns.OPTIONS = { pages = {
    { id = "window", label = "Character window",
      desc = "Your character window: gear, model, stats and the other pages. It opens with C, as always.",
      groups = {
        { label = "Window", tab = "Window", items = {
            { type = "toggle", key = "enabled", label = "Daylight UI style character window",
              desc = "Pressing C opens Daylight UI's character window. Turn it off to use the game's own, in Daylight UI's look. Each window also has a button to switch to the other." },
            { type = "slider", key = "scale", label = "Character window scale", min = 0.7, max = 1.3, step = 0.05, unit = "x",
              desc = "How big the window is. Other windows still open beside it when they fit." },
            { type = "dropdown", key = "statsOpen", label = "Open stat groups", values = { auto = "By class and spec", all = "All" },
              order = { "auto", "all" },
              desc = "Which stat groups start open. By class and spec: Attributes and the one that matters for you. Groups you open or fold yourself are remembered for each character.",
              hidden = function() return DaylightUI.IS_RETAIL end },   -- retail's two groups both start open
        } },
        { label = "Borders and background", items = lookRows },
        { label = "Look", items = {
            DUI.NameStyleOption("character", "at the top of the window"),
            { type = "toggle", key = "names", label = DUI.ForGame("Item names beside icons", "Text beside icons"),
              desc = "Each item's name and item level next to its icon. When off, only the icons show, with the item level in each corner and more room for the model." },
            { type = "toggle", key = "itemLevel", label = "Item level line",
              desc = "The dim line under each item's name. Repair warnings still show when it's off." },
            { type = "toggle", key = "levelInIcon", label = "Item level in the icon",
              desc = "The item level in the icon's corner instead of a line under the name, so long names have the room." },
            { type = "toggle", key = "missingEnchants", since = "2.2.4", label = "Missing enchants",
              desc = "A soft No enchant line under gear that could carry an enchant but has none. Enchants themselves show in your accent color.",
              hidden = function() return DaylightUI.IS_RETAIL end },   -- retail has its own, under Gear display
            { type = "slider", key = "repairAt", label = "Repair warning at", min = 0.05, max = 0.5, step = 0.05, unit = "%",
              desc = "A slot at or under this much durability gets an amber dot and says Repair soon." },
        } },
        { label = "Colors", items = {
            mode("head", "Header colors", HEAD_MODES, { "accent", "group", "class", "gradient", "custom" },
                 "The stat group headers and the headers on the other pages. Each its own: a color per stat group, used in turn on the other pages."),
            groupColor("attributes", "Attributes"),
            groupColor("attack", "Attack", "forever"),
            groupColor("attack", "Enhancements", "retail"),   -- retail's second group borrows Attack's color
            groupColor("ranged", "Ranged", "forever"),
            groupColor("spell", "Spell@@stats", "forever"),
            groupColor("defense", "Defense", "forever"),
            groupColor("resistances", "Resistances", "forever"),
            color("head", "Custom header color", { key = "head", mode = "custom" }, "Every header in this color, when Header colors is One color."),
            mode("line", "Header lines", LINE_MODES, { "tab", "accent", "class", "gradient", "custom" },
                 "The thin line under each header. Like the tab underline: whatever Tab underline below is set to. Class gradient uses your class's colors from the Gradients page."),
            color("line", "Custom header line color", { key = "line", mode = "custom" }, "The lines under the headers in this color, when Header lines is One color."),
            { type = "toggle", key = "glow", label = "Glow behind your character",
              desc = "The soft light behind the model on the Character page. When off, only the window's background shows." },
            mode("glow", "Glow color", MODES, { "accent", "class", "gradient", "custom" },
                 "The soft light behind the model on the Character page."),
            color("glow", "Custom glow color", { key = "glow", mode = "custom" }, "The glow behind your character in this color, when Glow color is One color."),
            mode("tab", "Tab underline", MODES, { "accent", "gradient", "class", "custom" },
                 "The line under the open tab at the top (Character, Reputation, Skills...)."),
            color("tab", "Custom tab underline color", { key = "tab", mode = "custom" }, "The line under the open tab in this color, when Tab underline is One color."),
            { type = "toggle", key = "gradient", label = "Gradient bars",
              desc = "Reputation bars in their colors from the Gradients page, skill, PvP and currency bars in the accent's. When off, they're plain fills. Needs Gradients on (Look › Gradients).",
              disabled = function() return DUI.Gradients.Flat() end },
            { type = "toggle", key = "zebra", label = "Striped rows",
              desc = "Every other row on a faint stripe, in the stats and the long lists, so lines are easier to follow." },
            { type = "toggle", key = "footColors", label = "Colored item level and durability",
              desc = "The item level at the bottom in your gear's quality color, durability green to yellow to red. When off, both are plain white." },
        } },
        { label = "Gear lines", tab = GEAR, items = {
            shortcut("Preset", "Sets the lines, sockets and alerts on this page in one go. Text sizes and badges stay as they are.",
                PRESETS, "gear.", "compact", { original = "Original", compact = "Compact", minimal = "Minimal" },
                { "original", "compact", "minimal" }),
            gearRow("toggle", "names", "Item names", "Each item's name, in its quality color."),
            gearRow("dropdown", "level", "Item level reads", "How the item level is written.",
                { values = { long = "Item level 321", short = "ilvl 321", number = "321" }, order = { "long", "short", "number" } }),
            gearRow("dropdown", "track", "Upgrade track", "The item's upgrade track and how far it is upgraded.",
                { values = { full = "Hero 6/6", rank = "6/6", off = "Off" }, order = { "full", "rank", "off" } }),
            gearRow("dropdown", "enchant", "Enchants",
                "Stats shows the numbers when the game lists them, and the enchant's short name when it doesn't.",
                { values = { full = "Full name", short = "Short name", stats = "Stats", off = "Off" }, order = { "full", "short", "stats", "off" } }),
            gearRow("dropdown", "gems", "Gem sockets", "Where an item's gems and empty sockets show.",
                { values = { inline = "Beside the item level", icon = "On the icon", off = "Off" }, order = { "inline", "icon", "off" } }),
        } },
        { label = "Gear alerts", items = {
            gearRow("toggle", "warnEnchant", "Missing enchant", "A red glow and a line on gear that could carry an enchant but has none. Only at the highest level."),
            gearRow("toggle", "warnEmpty", "Empty socket", "An amber glow and a line on gear with an empty gem socket. Only at the highest level."),
            gearRow("toggle", "warnSocket", "Socket can be added", "An amber glow and a line on a helm, bracers or belt that could get a gem socket. Only at the highest level."),
        } },
        { label = "Text size", items = {
            shortcut("All lines", "Sets the four sizes below in one go.", SIZES, "gear.size.", "balanced",
                { small = "Small", balanced = "Balanced", large = "Large" }, { "small", "balanced", "large" }),
            gearSize("name", "Item name size"),
            gearSize("level", "Item level and track size"),
            gearSize("enchant", "Enchant size"),
            gearSize("alert", "Gear alert size"),
            gearRow("toggle", "fit", "Shrink long lines to fit", "A line too long for its room gets smaller before it is cut."),
        } },
        { label = "Item badges", items = {
            gearRow("toggle", "badgeCrafted", "Crafted", "A small hammer on crafted gear."),
            gearRow("toggle", "badgeVenom", "Ascendant Venomforged", "A small green gem on gear upgraded with an Ascendant Venomstone.",
                { search = "venomstone" }),
        } },
    } },
} }
