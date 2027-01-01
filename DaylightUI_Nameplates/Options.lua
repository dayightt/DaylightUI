-- The nameplates' options, as data: one tab per page.

local _, ns = ...

local function off(key) return function(get) return get(key) ~= true end end
-- The guild and job lines sit under the name, so they go with it on enemy plates.
local function namesOff(get) return get("showName") == false end
local function lineOff(key) return function(get) return get(key) ~= true or namesOff(get) end end

-- Friendly plates take the power bar's look from the enemy rows.
local function noPower(get) return get("power") ~= true and get("friendly.power") ~= true end
-- The threat number painted in the threat color reads these colors too.
local function noThreatColors(get)
    return get("threat") ~= true and not (get("threatPct") == true and get("threatPctColor") == "threat")
end
local function execOff(get) return get("execute") == "off" end
-- The health bar's two end menus (Options.EndRows), each end straight or leaning
-- either way; the cast and power bars under it carry the lines on.
local healthEnds = DaylightUI.Options.EndRows({ name = "Health bar", since = "2.4.4",
    note = "The cast and power bars under it follow. Friendly plates stay square.",
    left = { on = "slantLeft", flip = "slantUnderLeft" }, right = { on = "slant", flip = "slantUnder" } })
-- Styles with no lit band: just the line, or the spell icon.
local function noBand(get) local s = get("executeStyle"); return s == "line" or s == "icon" end

-- Placement rows for a piece (Plate.PlaceSpots): its spot around or on the health
-- bar, an aura row's grow direction, and nudges. name is the label, k its keys
-- { spot, grow?, x, y }. outside limits it to spots around the bar (aura icons
-- are taller than the bar).
local Spots = DaylightUI.Spots
local OUT_LABELS, OUT_ORDER = {}, {}
for _, s in ipairs(ns.OUTSIDE_SPOTS) do
    OUT_LABELS[s], OUT_ORDER[#OUT_ORDER + 1] = Spots.LABELS[s], s
end
local SPOT_DESC = "Over, under, beside or on the health bar. Pieces sharing a spot line up outward from the bar. In Design mode on the preview, drag it there."
local ROW_DESC = "Over, under or beside the health bar. Rows sharing a spot line up outward from the bar. In Design mode on the preview, drag it there."

local function spotItems(name, k, outside, dis, desc)
    local items = {
        { type = "dropdown", key = k.spot, label = name .. " position", values = outside and OUT_LABELS or Spots.LABELS,
          order = outside and OUT_ORDER or Spots.ORDER, desc = desc or (outside and ROW_DESC or SPOT_DESC), disabled = dis },
    }
    if k.grow then
        items[#items + 1] = { type = "dropdown", key = k.grow, label = name .. " grow direction",
            values = Spots.GROW_LABELS, order = Spots.GROW_ORDER, disabled = dis,
            desc = "Which way the row adds its icons, starting from its position.",
            hidden = function(get) local s = get(k.spot); return Spots.CORNER[s] or s == "outleft" or s == "outright" end }
        items[#items + 1] = { type = "dropdown", key = (k.grow:gsub("Grow$", "CornerGrow")), label = name .. " grow direction",
            values = Spots.CORNER_GROW_LABELS, order = Spots.CORNER_GROW_ORDER, disabled = dis,
            desc = "Which way the row runs from its first icon at the corner.",
            hidden = function(get) return not Spots.CORNER[get(k.spot)] end }
    end
    items[#items + 1] = { type = "slider", key = k.x, label = name .. " left / right", min = -50, max = 50, step = 1,
        unit = "px", disabled = dis, desc = "Nudges it left or right from its position, in pixels." }
    items[#items + 1] = { type = "slider", key = k.y, label = name .. " up / down", min = -50, max = 50, step = 1,
        unit = "px", disabled = dis, desc = "Nudges it up or down from its position, in pixels." }
    return items
end

-- The friendly name's spot only means something around the health bar, but its
-- nudges also move the name of a plate shown without one.
local function friendlyNameItems()
    local items = spotItems("Friendly name", { spot = "friendly.namePos", x = "friendly.nameX", y = "friendly.nameY" },
        false, off("friendly.enabled"),
        "Over, under, beside or on a friendly plate's health bar. Without the health bar the name stays centered, and the nudges below still move it.")
    for i = 2, #items do items[i].disabled = nil end
    return items
end

-- items, each marked new in version.
local function since(version, items)
    for _, item in ipairs(items) do item.since = version end
    return items
end

-- Threat color rows: one color each, or a color pair (the same pairs as the
-- Gradients page) when Threat color style is Two-color gradient. The friendly
-- name pickers only show with Name color on Custom.
local function notCustomName(get) return get("friendly.nameColor") ~= "custom" end

local function isPair(get) return get("threatFill") == "pair" end
local function notPair(get) return get("threatFill") ~= "pair" end
local function threatPair(pair, label)
    local item = DaylightUI.Gradients.Item(pair, label)
    item.since = "1.5.2"
    item.hidden = notPair
    item.disabled = noThreatColors
    return item
end

-- items with more added at the end.
local function with(items, more)
    for _, item in ipairs(more) do items[#items + 1] = item end
    return items
end

-- Rows for what only WoW: Forever has, hidden on retail.
local function foreverOnly(items)
    for _, item in ipairs(items) do
        local was = item.hidden
        item.hidden = function(get) return DaylightUI.IS_RETAIL or (was ~= nil and was(get) == true) end
    end
    return items
end

-- A bar's custom gradient rows, shown while its color menu is on Custom gradient.
local function stopsRows(key, menu, what, bar, dis)
    return DaylightUI.Options.StopsRows(key, { what = what, bar = bar, disabled = dis, since = "2.2",
        shown = function(get) return get(menu) == "customGradient" end })
end

-- The cast bar's spell name and time, each with its own switch, size, spot,
-- nudge and color (the unit frames' cast bar text card).
local TEXT_SPOTS = { left = "Left", center = "Center", right = "Right" }
local TEXT_SPOT_ORDER = { "left", "center", "right" }
local function castTextCard()
    local items = {}
    local function rows(kind, name)
        local k = function(s) return kind .. "." .. s end
        local dis = off(k("show"))
        local lower = string.lower(name)
        items[#items + 1] = { type = "slider", key = k("size"), since = "2.7", label = name .. " text size", min = 0, max = 24, step = 1,
            desc = "The " .. lower .. " on every enemy's cast bar. 0 sizes it from the cast bar's height.", disabled = dis }
        items[#items + 1] = { type = "dropdown", key = k("pos"), since = "2.7", label = name .. " position",
            values = TEXT_SPOTS, order = TEXT_SPOT_ORDER, desc = "Where the " .. lower .. " sits on the cast bar.", disabled = dis }
        items[#items + 1] = { type = "slider", key = k("x"), since = "2.7", label = name .. " left / right", min = -100, max = 100, step = 1, unit = "px",
            desc = "Moves the " .. lower .. " sideways from its position.", disabled = dis }
        items[#items + 1] = { type = "slider", key = k("y"), since = "2.7", label = name .. " up / down", min = -40, max = 40, step = 1, unit = "px",
            desc = "Moves the " .. lower .. " up or down. It can sit outside the bar.", disabled = dis }
        items[#items + 1] = { type = "color", key = k("color"), since = "2.7", label = name .. " color",
            desc = "The " .. lower .. "'s color on the cast bar.", disabled = dis }
    end
    items[#items + 1] = { type = "toggle", key = "castSpell.show", since = "2.7", label = "Spell name",
        desc = "The spell's name on every enemy's cast bar." }
    rows("castSpell", "Spell name")
    items[#items + 1] = { type = "toggle", key = "castTime.show", since = "2.7", label = "Cast time",
        desc = "The time on every enemy's cast bar." }
    items[#items + 1] = { type = "dropdown", key = "castTime.format", since = "2.7", label = "Cast time format",
        values = { left = "Time left (1.2)", total = "Left / total (1.2 / 2.5)" }, order = { "left", "total" },
        desc = "What's left of the cast, or what's left out of the whole cast.", disabled = off("castTime.show") }
    rows("castTime", "Cast time")
    return { label = "Cast bar text", items = items }
end

-- The points under your target's plate: combo points, or on retail whatever your class has.
local POINTS = DaylightUI.ForGame("Combo points", "Class resource")
local POINT = DaylightUI.ForGame("Combo point", "Class resource")
local POINT_WHAT = DaylightUI.ForGame("the combo points on your target's nameplate", "the class resource on your target's nameplate")
local POINTS_CARD = DaylightUI.ForGame(
    "Rogues and druids in cat form: your combo points on your target's plate. Colors follow Unit frames › Combo Points & Range.",
    "Your class's points on your target's plate: Holy Power, combo points, runes, soul shards, chi, arcane charges or essence. Colors follow the Resources tab in Unit frames › Player.")
local POINTS_ROW = DaylightUI.ForGame(
    "Rogues and druids in cat form: your combo points on your target's health bar.",
    "Your class's points on your target's health bar.")

ns.OPTIONS = { pages = {
    { id = "plates", label = "General",
      desc = "Size, look and stacking of every plate.",
      groups = {
        { label = "Size and look", items = {
            { type = "slider", key = "scale", label = "Nameplate scale", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "Size of every plate, friendly and enemy. Plates keep this size at any distance." },
            { type = "slider", key = "offsetY", label = "Plates up / down", min = -50, max = 40, step = 1, unit = "px",
              desc = "Moves plates up or down from where the game puts them. Higher plates can end up where the game's damage numbers start, and those always draw behind plates." },
            { type = "slider", key = "range", label = "View distance", min = 20, max = 60, step = 1, unit = "yd",
              desc = "How far away plates show. All the way up is the most the game allows." },
            { type = "slider", key = "width", label = "Health bar width", min = 60, max = 300, step = 1, unit = "px",
              desc = "How wide each enemy plate's health bar is." },
            { type = "slider", key = "height", label = "Health bar height", min = 4, max = 36, step = 1, unit = "px",
              desc = "How tall each enemy plate's health bar is." },
            DaylightUI.Options.BarRow("media.health", "Health bar", "the health bar on every nameplate"),
            DaylightUI.Options.BackRow("media.health", "Health bar", "the health bar on every nameplate"),
            { type = "slider", key = "backAlpha", label = "Missing health opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "How solid the empty part of every plate's health and power bar is. Lower lets the world show through it, like the game's own plates." },
            { type = "dropdown", key = "backMode", since = "2.7", label = "Bar background color",
              values = { dim = "Dimmed bar color", custom = "One color" }, order = { "dim", "custom" },
              desc = "The empty part of every plate's health and power bar: a dimmed copy of the bar's own color, or one you pick." },
            { type = "color", key = "backColor", since = "2.7", label = "Custom bar background color",
              desc = "The empty part's color when Bar background color is One color.",
              disabled = function(get) return get("backMode") ~= "custom" end },
            { type = "slider", key = "backBrightness", since = "2.7", label = "Bar background brightness", min = 0, max = 1,
              step = 0.05, unit = "%", desc = "How much color the empty part of every plate's health and power bar keeps. Lower is darker.",
              disabled = function(get) return get("backMode") == "custom" end },
            { type = "slider", key = "castHeight", label = "Cast bar height", min = 4, max = 24, step = 1, unit = "px",
              desc = "How tall the cast bar under an enemy plate is." },
            { type = "toggle", key = "showName", label = "Names",
              desc = "Shows the name on enemy plates. Turn it off for bars only." },
            { type = "slider", key = "nameSize", label = "Name size", min = 8, max = 22, step = 1,
              desc = "Text size of the names on enemy plates." },
            DaylightUI.Options.FontRow("media.nameFont", "Name font", "Names on the nameplates, and the guild line under them"),
            healthEnds[1],
            healthEnds[2],
            { type = "slider", key = "slantAngle", label = "Slant angle", min = 0.05, max = 1, step = 0.01, unit = "%",
              desc = "How far the health bar's angled ends lean, as a share of the bar's height. The cast and power bars under it follow. 60% is the usual look.",
              disabled = function(get) return get("slant") == false and get("slantLeft") ~= true end },
            unpack(DaylightUI.Options.GlowPartRows("plateGlow.", "plates")),
        } },
        -- The same rows as General > Appearance, for the plates alone. Their Border
        -- glow is the row above and their backing is Missing health opacity.
        { label = "Borders and shadows",
          items = since("2.7", DaylightUI.Options.LookRows("frameStyle", nil, nil, nil, true)) },
        { label = "Clicking and stacking", items = {
            { type = "slider", key = "clickPad", label = "Click area", min = 0, max = 20, step = 1, unit = "px",
              desc = "How far past the name and bar a click still selects the unit." },
            { type = "dropdown", key = "stacking", label = "Overlapping plates",
              values = { game = "As the game has them", stack = "Stack (move apart)", overlap = "Overlap (bunch up)" },
              order = { "game", "stack", "overlap" },
              desc = "Stacked plates move up out of each other's way; overlapping ones stay over their units. This is a game setting; it changes once you leave combat." },
            { type = "toggle", key = "stackFriendly", label = "Stack friendly plates",
              desc = "Friendly plates move apart too. When off, only enemy plates stack.",
              disabled = function(get) return get("stacking") ~= "stack" end },
        } },
        { switch = "minions", label = "Enemy pets and totems", items = {
            { type = "toggle", key = "minions", label = "Pet and totem plates",
              desc = "Enemy pets and totems get a look of their own, totems in their element's color. In battlegrounds they're all red: the game hides which totem it is. When off, the game's setting for their plates is turned off too." },
            { type = "dropdown", key = "minionStyle", label = "Pet and totem look",
              values = { badge = "Round badge", bar = "Slim bar" }, order = { "badge", "bar" },
              desc = "A round badge with their portrait, or a slim bar with the portrait beside it and the name above.",
              disabled = off("minions") },
            { type = "slider", key = "minionSize", label = "Pet and totem badge size", min = 16, max = 60, step = 1, unit = "px",
              desc = "How big the round badge of an enemy pet or totem is.",
              disabled = function(get) return get("minions") ~= true or get("minionStyle") == "bar" end },
        } },
      } },
    { id = "target", label = "Target",
      desc = "How your target's plate stands out from the rest.",
      groups = {
        { label = "Target highlight", items = {
            { type = "dropdown", key = "targetStyle", label = "Target highlight",
              values = ns.Plate.TARGET_STYLES, order = ns.Plate.TARGET_STYLE_ORDER,
              desc = "An outline around its bar, a soft glow around it, or nothing." },
            { type = "toggle", key = "targetAccent", label = "Target highlight in accent color",
              desc = "The outline or glow in your accent color (Appearance), following it when it changes. When off, uses the colors below.",
              disabled = function(get) return get("targetStyle") == "none" end },
            { type = "dropdown", key = "targetLight", label = "Outline light",
              choices = function() return DaylightUI.Motion.GlowChoices("None") end,
              desc = "A soft animated light on the outline around your target, like on the main buttons of Daylight UI windows.",
              disabled = function(get) return get("targetStyle") ~= "outline" end },
            { type = "color", key = "targetOutline", label = "Outline color",
              desc = "The color of the outline around your target's bar.",
              disabled = function(get) return get("targetStyle") ~= "outline" or get("targetAccent") == true end },
            { type = "color", key = "targetGlow", label = "Glow color",
              desc = "The color of the glow around your target's bar.",
              disabled = function(get) return get("targetStyle") ~= "glow" or get("targetAccent") == true end },
            { type = "slider", key = "hoverLight", label = "Mouseover light", min = 0, max = 0.5, step = 0.05, unit = "%",
              desc = "How much a plate lights up while your mouse is over it. At 0% it doesn't light up." },
        } },
        { label = "Target arrows", items = {
            { type = "dropdown", key = "targetArrows", label = "Target arrows",
              values = ns.Plate.TARGET_ARROWS, order = ns.Plate.TARGET_ARROW_ORDER,
              desc = "Arrows pointing at your target's plate, on both sides of it or over it, so it's easy to find in a crowd." },
            { type = "dropdown", key = "targetArrowPaint", label = "Arrow color",
              values = { accent = "Accent color", custom = "One color" }, order = { "accent", "custom" },
              desc = "The arrows in your accent color, or one you pick below.",
              disabled = function(get) return get("targetArrows") == "none" end },
            { type = "color", key = "targetArrowColor", label = "Custom arrow color",
              desc = "The arrows' color when Arrow color is One color.",
              disabled = function(get) return get("targetArrows") == "none" or get("targetArrowPaint") ~= "custom" end },
            { type = "slider", key = "targetArrowSize", label = "Arrow size", min = 8, max = 40, step = 1, unit = "px",
              desc = "How big the arrows are.",
              disabled = function(get) return get("targetArrows") == "none" end },
            { type = "toggle", key = "groupFocus", since = "1.7.2", label = "Group focus mark",
              desc = "In a party or raid, a double arrow in your accent color over the enemy most of your group is targeting, so you can follow the kill target. Needs at least two of you on it. Battlegrounds and arenas hide who's targeting what, so it doesn't show there." },
        } },
        { switch = "dimOthers", label = "Other plates", items = {
            { type = "toggle", key = "dimOthers", label = "Fade other plates",
              desc = "While you have a target, every other plate fades so your target stands out. A plate that starts casting comes back to full." },
            { type = "slider", key = "dimAlpha", label = "Other plates opacity", min = 0.1, max = 0.9, step = 0.05, unit = "%",
              desc = "How see-through the other plates get while you have a target.", disabled = off("dimOthers") },
        } },
        { switch = "rangeFade", label = "Out of range", items = since("1.8.3", {
            { type = "toggle", key = "rangeFade", label = "Fade out of range enemies",
              desc = "Enemy plates fade while your class's attacks can't reach them: casters by their main spell, melee by their strikes, hunters by their shots and melee strikes. Your target and a plate that's casting stay full." },
            { type = "slider", key = "rangeAlpha", label = "Out of range opacity", min = 0.1, max = 0.9, step = 0.05, unit = "%",
              desc = "How see-through enemy plates get while they're out of range.", disabled = off("rangeFade") },
        }) },
        { switch = "dullIdle", label = "Not in the fight", items = since("3.4", {
            { type = "toggle", key = "dullIdle", label = "Dull mobs that aren't in the fight",
              desc = "While you're fighting, mobs nobody has pulled lose their color and fade, so you see which ones are on you. Your target, your focus and players stay as they are, and a mob that's casting shows in full." },
            { type = "slider", key = "dullAlpha", label = "Dull mob opacity", min = 0.1, max = 1, step = 0.05, unit = "%",
              desc = "How see-through those mobs get.", disabled = off("dullIdle") },
        }) },
        { switch = "focusLook", label = "Your focus", items = since("3.4", {
            { type = "toggle", key = "focusLook", label = "Mark your focus",
              desc = "Your focus stands out by the edge of its health bar. The bar keeps its own color, so threat still reads." },
            { type = "color", key = "focusColor", label = "Focus color", desc = "The edge and glow on your focus.", disabled = off("focusLook") },
            { type = "toggle", key = "focusStripes", label = "Focus stripes",
              desc = "Soft stripes over your focus's health.", disabled = off("focusLook") },
            { type = "toggle", key = "focusGlow", label = "Focus glow",
              desc = "A soft glow round your focus's health bar.", disabled = off("focusLook") },
        }) },
        { switch = "comboPoints", label = POINTS, desc = POINTS_CARD, items = {
            { type = "toggle", key = "comboPoints", label = POINTS,
              desc = POINTS_ROW },
            { type = "dropdown", key = "comboPosition", label = DaylightUI.ForGame("Combo point position", "Class resource position"),
              values = { below = "Below the health bar", above = "Above the health bar" }, order = { "below", "above" },
              desc = "Under the bar (the cast bar moves down) or over it (the name moves up).", disabled = off("comboPoints") },
            { type = "slider", key = "comboHeight", label = DaylightUI.ForGame("Combo point height", "Class resource height"), min = 3, max = 16, step = 1, unit = "px",
              desc = "Taller pips are easier to read at a glance.", disabled = off("comboPoints") },
            { type = "slider", key = "comboWidth", label = DaylightUI.ForGame("Combo point row width", "Class resource row width"), min = 0.3, max = 1, step = 0.05, unit = "%",
              desc = "How much of the health bar's width the row spans, centered.", disabled = off("comboPoints") },
            { type = "slider", key = "comboGap", label = DaylightUI.ForGame("Combo point spacing", "Class resource spacing"), min = 0, max = 8, step = 1, unit = "px",
              desc = DaylightUI.ForGame("The gap between combo points.", "The gap between points."), disabled = off("comboPoints") },
            { type = "slider", key = "comboBorder", label = DaylightUI.ForGame("Combo point outline", "Class resource outline"), min = 0, max = 3, step = 1, unit = "px",
              desc = "A thinner outline leaves more of each pip for the color. Set to 0 for none.", disabled = off("comboPoints") },
            { type = "toggle", key = "comboSlant", label = DaylightUI.ForGame("Combo point angled ends", "Class resource angled ends"),
              desc = "Each pip's end cut at an angle, like the health bar's.", disabled = off("comboPoints") },
            DaylightUI.Options.BarRow("media.combo", POINT, POINT_WHAT, off("comboPoints")),
            DaylightUI.Options.BackRow("media.combo", POINT, POINT_WHAT, off("comboPoints")),
        } },
        { switch = "targetScale", label = "Sizing", items = {
            { type = "toggle", key = "targetScale", label = "Size target separately",
              desc = "While you have a target, your target's plate and all other plates use the sizes below (relative to Health bar width, Health bar height and Nameplate scale)." },
            { type = "slider", key = "target.width", label = "Target: width", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "How wide your target's plate is, as a share of Health bar width.",
              disabled = off("targetScale") },
            { type = "slider", key = "target.height", label = "Target: height", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "How tall your target's health bar is, as a share of Health bar height.",
              disabled = off("targetScale") },
            { type = "slider", key = "target.scale", label = "Target: scale", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "Extra scale for your target's plate, on top of Nameplate scale.", disabled = off("targetScale") },
            { type = "slider", key = "target.nameSize", label = "Target: name size", min = 0, max = 30, step = 1, unit = "px",
              desc = "How big your target's name is. 0 keeps it the same as every plate's Name size.", disabled = off("targetScale") },
            { type = "slider", key = "others.width", label = "Other plates: width", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "How wide every other plate is while you have a target, as a share of Health bar width. Plate size by threat (Nameplates › Threat) wins while it's on.",
              disabled = off("targetScale") },
            { type = "slider", key = "others.height", label = "Other plates: height", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "How tall every other plate's health bar is while you have a target, as a share of Health bar height. Plate size by threat (Nameplates › Threat) wins while it's on.",
              disabled = off("targetScale") },
            { type = "slider", key = "others.scale", label = "Other plates: scale", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "Extra scale for every other plate while you have a target. Plate size by threat (Nameplates › Threat) wins while it's on.", disabled = off("targetScale") },
        } },
      } },
    { id = "bars", label = "Health & Names",
      desc = "What each enemy plate shows on and around its bar, and its colors.",
      groups = {
        { label = "Name", tab = "Text", items = with({
            DaylightUI.NameStyleOption("nameplates", "on nameplates"),
            { type = "dropdown", key = "nameColor", label = "Name color",
              values = { reaction = "Reaction", class = "Class and reaction", classGradient = "Class gradient", white = "White" },
              order = { "reaction", "class", "classGradient", "white" },
              desc = "Reaction: every enemy name in red, players too, so friend and foe tell apart at a glance. Or players in their class color, a class gradient, or plain white." },
            { type = "toggle", key = "shortNames", label = "Shorten long names", since = "2.0",
              desc = "Long names keep only their last word whole, the rest as initials (S. C. Commander), on enemy and friendly plates. A name on the bar that still doesn't fit is cut short so it never covers the health text." },
            { type = "toggle", key = "redEnemyPlayers", label = "Enemy players in Blizzard red", since = "2.5.6",
              desc = "Use Blizzard's unsoftened red for players you can attack in PvP, overriding Name color. Friendly and unflagged players keep their chosen name colors." },
            { type = "toggle", key = "factionIcon", label = "Other faction's crest",
              desc = "An Alliance or Horde crest by the names of players of the other faction, on enemy and friendly plates alike." },
            { type = "toggle", key = "pvpIcon", label = "PvP flag crest",
              desc = "The same Alliance or Horde crest by the name of anyone you could attack who's flagged for PvP, players and NPCs alike, so you can tell before you attack that it would flag you." },
            { type = "slider", key = "factionIconScale", label = "Crest size", since = "3.0.4", min = 0.5, max = 2.5, step = 0.05, unit = "%",
              desc = "How big both crests are next to the name. They grow and shrink with the name size.",
              disabled = function(get) return not (get("factionIcon") or get("pvpIcon")) end },
        }, spotItems("Name", { spot = "namePos", x = "nameX", y = "nameY" })) },
        { switch = "percent", label = "Health text", items = with({
            { type = "toggle", key = "percent", label = "Health text",
              desc = "The unit's health as text by the bar." },
            { type = "dropdown", key = "healthFormat", label = "Health text format", values = DaylightUI.Health.FORMATS,
              order = DaylightUI.Health.FORMAT_ORDER, disabled = off("percent"),
              desc = "How the health text reads: a percent, the health itself, health out of max, both, or what's missing." },
            { type = "toggle", key = "percentSign", label = "Health text % sign", since = "1.9.2",
              desc = "62% rather than 62, when the health text shows a percent.",
              disabled = function(get) return get("percent") ~= true or get("healthFormat") ~= "percent" end },
            { type = "slider", key = "healthSize", label = "Health text size", min = 0, max = 20, step = 1,
              desc = "How big the health text is. Set to 0 to match the bar height.", disabled = off("percent") },
            DaylightUI.Options.FontRow("media.healthFont", "Health text font", "The health numbers on the nameplates, and the level and threat % when they follow it", off("percent")),
        }, since("1.5.2", spotItems("Health text", { spot = "percentPos", x = "percentX", y = "percentY" }, false, off("percent")))) },
        { switch = "level", label = "Level", items = with(with({
            { type = "toggle", key = "level", label = "Level",
              desc = "The unit's level by the bar; ?? for one far above you, + for an elite." },
        }, since("1.6.5", {
            { type = "dropdown", key = "levelColor", label = "Level color",
              values = { difficulty = "By difficulty", white = "White", accent = "Accent color", custom = "One color" },
              order = { "difficulty", "white", "accent", "custom" },
              desc = "By difficulty: the game's gray, green, yellow, orange and red for how hard the enemy is for your level. Or always white, your accent color, or one color you pick. ?? stays red.",
              disabled = off("level") },
            { type = "color", key = "levelCustom", label = "Custom level color",
              desc = "The level's color when Level color is One color.",
              disabled = function(get) return get("level") ~= true or get("levelColor") ~= "custom" end },
            { type = "slider", key = "levelSize", label = "Level size", min = 0, max = 20, step = 1,
              desc = "How big the level is. Set to 0 to match the bar height.", disabled = off("level") },
            DaylightUI.Options.MediaPick("font", "media.levelFont", "Level font",
                "The level number on the nameplates. General uses the health text font.",
                { disabled = off("level"), follows = { slot = "plates.font.health", label = "Health text" } }),
        })), since("1.5.2", spotItems("Level", { spot = "levelPos", x = "levelX", y = "levelY" }, false, off("level")))) },
        { switch = "guild", label = "Guild names", items = with({
            { type = "toggle", key = "guild", label = "Guild names",
              desc = "A player's <guild> under their name, smaller.", disabled = namesOff },
        }, since("1.6.2", {
            { type = "dropdown", key = "guildColor", label = "Guild color",
              values = { class = "Class color", white = "White", custom = "One color" },
              order = { "class", "white", "custom" },
              desc = "Guild names in the player's class color, plain white, or one color.",
              disabled = lineOff("guild") },
            { type = "color", key = "guildCustom", label = "Custom guild color",
              desc = "The guild name's color when Guild color is One color.",
              disabled = function(get) return lineOff("guild")(get) or get("guildColor") ~= "custom" end },
            { type = "slider", key = "guildSize", label = "Guild size", min = 0, max = 24, step = 1,
              desc = "How big the guild line is. Set to 0 to follow the name size.",
              disabled = lineOff("guild") },
        })) },
        { switch = "role", label = "NPC jobs", items = with({
            { type = "toggle", key = "role", label = "NPC jobs",
              desc = "What an NPC does (Skinner, Flight Master...) under its name, smaller. Not inside instances.", disabled = namesOff },
        }, since("1.6.2", {
            { type = "dropdown", key = "roleColor", label = "Job color",
              values = { tan = "Tan", white = "White", custom = "One color" },
              order = { "tan", "white", "custom" },
              desc = "NPC jobs in soft tan, plain white, or one color.",
              disabled = lineOff("role") },
            { type = "color", key = "roleCustom", label = "Custom job color",
              desc = "The NPC job's color when Job color is One color.",
              disabled = function(get) return lineOff("role")(get) or get("roleColor") ~= "custom" end },
            { type = "slider", key = "roleSize", label = "Job size", min = 0, max = 24, step = 1,
              desc = "How big the NPC job line is. Set to 0 to follow the name size.",
              disabled = lineOff("role") },
        })) },
        { switch = "mobTarget", label = "Enemy's target", items = since("2.2.6", with({
            { type = "toggle", key = "mobTarget", label = "Enemy's target",
              desc = "The name of whoever each enemy is attacking, by its health bar, so you can see at a glance who every mob is on." },
            { type = "dropdown", key = "mobTargetColor", label = "Enemy's target color",
              values = { class = "Class color", white = "White", accent = "Accent color", custom = "One color" },
              order = { "class", "white", "accent", "custom" },
              desc = "Class color: players in their class color, pets and NPCs in white. Or always white, your accent color, or one color you pick.",
              disabled = off("mobTarget") },
            { type = "color", key = "mobTargetCustom", label = "Custom enemy's target color",
              desc = "The name's color when Enemy's target color is One color.",
              disabled = function(get) return get("mobTarget") ~= true or get("mobTargetColor") ~= "custom" end },
            { type = "slider", key = "mobTargetSize", label = "Enemy's target size", min = 0, max = 24, step = 1,
              desc = "How big the name is. Set to 0 to follow the name size, a little smaller.",
              disabled = off("mobTarget") },
            DaylightUI.Options.MediaPick("font", "media.mobTargetFont", "Enemy's target font",
                "The enemy's target's name on the nameplates. General uses the name font.",
                { disabled = off("mobTarget"), follows = { slot = "plates.font.name", label = "Name" } }),
        }, spotItems("Enemy's target", { spot = "mobTargetPos", x = "mobTargetX", y = "mobTargetY" }, false, off("mobTarget")))) },
        { switch = "quest", label = "Quest mark", tab = "Marks", items = with({
            { type = "toggle", key = "quest", label = "Quest mark",
              desc = "A mark by the bar of anything your quests still need. Not inside instances." },
            { type = "toggle", key = "questIcon", label = "Quest mark symbols",
              desc = "The mark shows what the quest wants from it, the way the map does: a sword to kill, a bag to loot, a cog to use, an eye to explore, in the quest's color. Needs the Quests module; without it, the mark is a !.",
              disabled = off("quest") },
            { type = "toggle", key = "questCount", label = "Quest count",
              desc = "How far along that quest objective is (4/10, or 45%), small, beside the quest mark.",
              disabled = off("quest") },
        }, spotItems("Quest mark", { spot = "questPos", x = "questX", y = "questY" }, false, off("quest"))) },
        { switch = "dotSkull", label = "DoT skull", items = foreverOnly(with({
            { type = "toggle", key = "dotSkull", label = "Skull when your DoTs will kill it",
              desc = "A small skull by the bar once your damage over time is enough to finish that enemy." },
        }, since("1.5.2", spotItems("DoT skull", { spot = "dotSkullPos", x = "dotSkullX", y = "dotSkullY" }, false, off("dotSkull"))))) },
        { label = "Raid marker", items = with({
            { type = "slider", key = "markerSize", label = "Raid marker size", min = 10, max = 48, step = 1, unit = "px",
              desc = "How big the skull, star and other raid markers by the bar are." },
        }, spotItems("Raid marker", { spot = "markerPos", x = "markerX", y = "markerY" })) },
        { label = "Health bar", tab = "Bar", items = with({
            { type = "toggle", key = "reverseFill", label = "Reverse health fill", since = "2.5.6",
              desc = "Fill nameplate health bars from right to left, so health drains toward the right. Heals, shields, DoT shading and the execute range follow the same direction." },
            { type = "dropdown", key = "healthColor", label = "Health bar color",
              values = { class = "Class and reaction", classGradient = "Class gradient", gradient = "By health (green to red)",
                         custom = "One color", customGradient = "Custom gradient" },
              order = { "class", "classGradient", "gradient", "custom", "customGradient" },
              desc = "The usual health bar color. Tapped mobs, Threat colors on the health bar and Special mobs paint over it." },
            { type = "color", key = "healthCustom", label = "Custom health bar color",
              desc = "The health bar's color when Health bar color is One color.",
              disabled = function(get) return get("healthColor") ~= "custom" end },
        }, with(stopsRows("healthGradient", "healthColor", "nameplate health", "the nameplates' health bars"), {
            { type = "toggle", key = "enemyPlayerBar", label = "Enemy players in their own color", since = "3.0.3",
              desc = "Health bars of players you can attack in the color below instead of their class color, so they stand out from mobs. Threat colors still show over it." },
            { type = "color", key = "enemyPlayerColor", label = "Enemy player color", since = "3.0.3", disabled = off("enemyPlayerBar"),
              desc = "The health bar's color on a player you can attack." },
            { type = "toggle", key = "eliteDragon", label = "Elite dragon",
              desc = "A dragon wrapped around the end of an elite's or boss's bar, in gold, or silver for a rare." },
            { type = "toggle", key = "predictHeals", label = "Incoming heals",
              desc = "A green sliver on the health bar for heals on their way, as the unit frames show them." },
            { type = "toggle", key = "predictAbsorbs", label = "Shields",
              desc = "A pale sliver on the health bar for an absorb shield, as the unit frames show them." },
            { type = "toggle", key = "dotTint", label = "DoT damage left",
              desc = "Your damage over time spells: the end of the health they will still take is shaded darker. The color is on Unit frames › Shared look.",
              hidden = function() return DaylightUI.IS_RETAIL end },
            { type = "toggle", key = "dotsDoesItDie", label = "Use Does It Die's numbers",
              desc = "With the Does It Die addon installed, it counts your DoTs' damage left for the shade and the skull, here and on the target frame.",
              since = "2.2.3", hidden = function() return DaylightUI.IS_RETAIL or not DaylightUI.Dots.Borrowable() end,
              disabled = function(get) return get("dotTint") == false and get("dotSkull") == false end },
        })) },
        { label = "Special mobs", items = with(since("1.6.5", {
            { type = "toggle", key = "bossBar", label = "Bosses in their own color",
              desc = "Boss health bars in the color below, so they stand out in a crowd. Threat colors still show over it." },
            { type = "color", key = "bossColor", label = "Boss color", disabled = off("bossBar"),
              desc = "The health bar's color on a boss." },
            { type = "toggle", key = "rareBar", label = "Rares in their own color",
              desc = "Rare and rare elite health bars in the color below. Threat colors still show over it." },
            { type = "color", key = "rareColor", label = "Rare color", disabled = off("rareBar"),
              desc = "The health bar's color on a rare." },
        }), with(since("1.7.1", {
            { type = "toggle", key = "questBar", label = "Quest mobs in their own color",
              desc = "Health bars of mobs your quests still need in the color below, so they're easy to pick out of a pack. A boss or rare keeps its own color. Threat colors still show over it. Not inside instances." },
            { type = "color", key = "questColor", label = "Quest mob color", disabled = off("questBar"),
              desc = "The health bar's color on a mob your quests still need." },
        }), since("1.6.5", {
            { type = "toggle", key = "casterBar", label = "Casters in their own color",
              desc = "Mobs that use mana in the color below: the ones to interrupt or pull out of line of sight. A boss, rare or quest mob keeps its own color. Threat colors still show over it." },
            { type = "color", key = "casterColor", label = "Caster color", disabled = off("casterBar"),
              desc = "The health bar's color on a mob that uses mana." },
        }))) },
        { label = "Execute range", items = {
            { type = "dropdown", key = "execute", label = "Execute range",
              values = { auto = "Your class", on = "Always", off = "Off" }, order = { "auto", "on", "off" },
              desc = "A line on enemy health bars where your finishing moves start to work. The bar's end up to it lights up in your accent color once the enemy is that low. Your class: warriors (Execute), paladins (Hammer of Wrath), and priests once they know Shadow Word: Death." },
            { type = "slider", key = "executePct", label = "Execute range health", min = 0.05, max = 0.5, step = 0.01, unit = "%",
              desc = "How low the enemy's health has to be.",
              disabled = execOff },
            { type = "dropdown", key = "executeStyle", label = "Execute range style",
              values = { band = "Band@@execute range", line = "Line only", bar = "Whole bar", pulse = "Band, breathing", icon = "Spell icon" },
              order = { "band", "line", "bar", "pulse", "icon" },
              desc = "Band: the bar's end up to the line lights up. Line only: just the line. Whole bar: the whole health bar lights up. Band, breathing: the band, gently pulsing. Spell icon: your finisher's icon shows by the bar, like the DoT skull.",
              disabled = execOff },
            { type = "toggle", key = "executeAccent", label = "Execute range: use accent color",
              desc = "In your accent color (Appearance), following it when it changes. When off, uses the color below.",
              disabled = execOff },
            { type = "color", key = "executeColor", label = "Execute range color",
              desc = "The color the execute range lights up in.",
              disabled = function(get) return execOff(get) or get("executeAccent") == true end },
            { type = "dropdown", key = "executeTexture", label = "Execute range texture",
              values = { flat = "Flat@@texture", bar = "Bar texture", fade = "Fade in", stripes = "Stripes", neon = "Neon" },
              order = { "flat", "fade", "stripes", "neon", "bar" },
              desc = "Flat: one even color. Fade in: faint at the bar's end, full at the line. Stripes: bold warning stripes. Neon: a glowing tube. Bar texture: any bar texture, picked below.",
              disabled = function(get) return execOff(get) or noBand(get) end },
            DaylightUI.Options.MediaPick("bar", "media.execute", "Execute range bar texture",
                "The bar texture the execute range uses with Bar texture picked above. General uses the bar texture on Look › Appearance.",
                { since = "2.2.5", disabled = function(get) return execOff(get) or noBand(get) or get("executeTexture") ~= "bar" end }),
            { type = "slider", key = "executeStrength", label = "Execute range brightness", min = 0.1, max = 1, step = 0.05, unit = "%",
              desc = "How strongly it lights up once the enemy is in range.",
              disabled = function(get) return execOff(get) or noBand(get) end },
            { type = "slider", key = "executeLineSize", label = "Execute range line", min = 0, max = 4, step = 1, unit = "px",
              desc = "The line where the range starts. 0 hides it.", disabled = execOff },
            { type = "toggle", key = "executeRest", label = "Execute range: faint band",
              desc = "Shows where the range is before the enemy gets there, faintly.",
              disabled = function(get) return execOff(get) or noBand(get) end },
            { type = "slider", key = "executeRestStrength", label = "Faint band brightness", min = 0.05, max = 1, step = 0.05, unit = "%", since = "2.2.5",
              desc = "How bright the band is before the enemy gets in range. Turn it all the way up to see the range clearly all the time.",
              disabled = function(get) return execOff(get) or noBand(get) or get("executeRest") == false end },
            { type = "toggle", key = "executeGlow", label = "Execute range: glow", since = "2.2.5",
              desc = "A soft glow around the whole health bar once the enemy is in range, so it stands out in a crowd.",
              disabled = execOff },
            { type = "toggle", key = "executeSpark", label = "Execute range: spark", since = "2.2.5",
              desc = "A bright spark on the line once the enemy is in range.",
              disabled = execOff },
        } },
        { label = "Execute icon", items = since("1.7.2", spotItems("Execute icon",
            { spot = "executeIconPos", x = "executeIconX", y = "executeIconY" }, false,
            function(get) return execOff(get) or get("executeStyle") ~= "icon" end)) },
        { switch = "power", label = "Power bar", items = with(since("1.6.6", {
            { type = "toggle", key = "power", label = "Power bar",
              desc = "Mana, rage or energy as a thin bar under the health bar: see a caster running dry, or a rogue saving up energy. The cast bar moves down under it." },
            { type = "dropdown", key = "powerShow", label = "Power bar on",
              values = ns.Power.SHOW, order = ns.Power.SHOW_ORDER,
              desc = "Players and mana users: every enemy player, and the mobs that cast. Everyone with power: warriors' rage and the like too. Your target only: just the one you have selected.",
              disabled = noPower },
            { type = "slider", key = "powerHeight", label = "Power bar height", min = 2, max = 12, step = 1, unit = "px",
              desc = "How tall the power bar is.", disabled = noPower },
            { type = "slider", key = "powerGap", label = "Power bar gap", min = 0, max = 8, step = 1, unit = "px",
              desc = "The space between the health bar and the power bar. Set to 0 to join them.", disabled = noPower },
            { type = "dropdown", key = "powerColor", label = "Power bar color",
              values = { type = "By power type", custom = "One color", customGradient = "Custom gradient" },
              order = { "type", "custom", "customGradient" },
              desc = "By power type: mana blue, rage red, energy yellow, each as its gradient from Look › Gradients. Or one color you pick, or a gradient in colors you pick.",
              disabled = noPower },
            { type = "color", key = "powerCustom", label = "Custom power bar color",
              desc = "The power bar's color when Power bar color is One color.",
              disabled = function(get) return noPower(get) or get("powerColor") ~= "custom" end },
            { type = "toggle", key = "powerText", label = "Power text", since = "2.0", disabled = noPower,
              desc = "The unit's mana, rage or energy written on the power bar. Raise Power bar height so it reads well." },
            { type = "dropdown", key = "powerFormat", label = "Power text format", since = "2.0",
              values = DaylightUI.Health.POWER_FORMATS, order = DaylightUI.Health.POWER_FORMAT_ORDER,
              disabled = function(get) return noPower(get) or get("powerText") ~= true end,
              desc = "How the power text reads: a percent, the power itself, power out of max, or both." },
            { type = "slider", key = "powerTextSize", label = "Power text size", since = "2.0", min = 0, max = 20, step = 1, unit = "px",
              disabled = function(get) return noPower(get) or get("powerText") ~= true end,
              desc = "Text size of the power text. At 0 it follows the power bar's height." },
            DaylightUI.Options.BarRow("media.power", "Power bar", "the power bar on the nameplates", noPower),
            DaylightUI.Options.BackRow("media.power", "Power bar", "the power bar on the nameplates", noPower),
        }), stopsRows("powerGradient", "powerColor", "nameplate power", "the nameplates' power bars", noPower)) },
        DaylightUI.Options.BarFxCard({ module = "Nameplates", choices = {
            { id = "health", label = "Health bar", base = "barFx.health.", kind = "health" },
            { id = "power", label = "Power bar", base = "barFx.power.", kind = "power",
              gate = function(get) return get("power") ~= true and get("friendly.power") ~= true end },
        } }),
      } },
    { id = "threat", label = "Threat",
      desc = "Warns you when a mob is about to change target, or has.",
      groups = {
        { switch = "threat", label = "Threat", items = {
            { type = "toggle", key = "threat", label = "Threat colors",
              desc = "In a group, colors a mob by who it's attacking; solo plates stay as they are unless you turn on the solo switch below. "
                  .. "Red while it's attacking you, yellow while it's attacking someone else, orange when it's about to switch." },
            { type = "toggle", key = "threatSolo", label = "Threat colors when solo",
              desc = "Solo, a mob attacking you turns red and the rest keep their normal color, like in a group.",
              disabled = off("threat") },
            { type = "toggle", key = "threatBar", label = "Threat: on the health bar",
              desc = "Colors the health bar. You can turn on any mix of these three.",
              disabled = off("threat") },
            { type = "toggle", key = "threatBorder", label = "Threat: on the border",
              desc = "Colors the plate's border.",
              disabled = off("threat") },
            { type = "toggle", key = "threatGlow", label = "Threat: as a glow",
              desc = "A soft glow in the threat color around the health bar.",
              disabled = off("threat") },
            { type = "toggle", key = "threatPulse", label = "Threat: breathing pulse",
              desc = "A mob that needs you slowly brightens and dims, quicker when it's about to switch. For a tank that's a mob you lost, for damage and healers one attacking you. Needs the health bar, border or glow above.",
              disabled = function(get)
                  return get("threat") ~= true or not (get("threatBar") or get("threatBorder") or get("threatGlow"))
              end },
        } },
        { switch = "threatPct", label = "Threat %", items = with(since("1.6.4", {
            { type = "toggle", key = "threatPct", label = "Threat %",
              desc = "Your threat on each enemy as a number by its health bar: at 100% it turns on you. Shows in a group or with a pet. Works with Threat colors on or off." },
            { type = "dropdown", key = "threatPctColor", label = "Threat % color",
              values = { threat = "By threat", white = "White", accent = "Accent color", custom = "One color" },
              order = { "threat", "white", "accent", "custom" },
              desc = "By threat: white, turning orange or red only when the enemy needs you, as with the breathing pulse. Or always white, your accent color, or one color you pick.",
              disabled = off("threatPct") },
            { type = "color", key = "threatPctCustom", label = "Custom threat % color",
              desc = "The number's color when Threat % color is One color.",
              disabled = function(get) return get("threatPct") ~= true or get("threatPctColor") ~= "custom" end },
            { type = "slider", key = "threatPctSize", label = "Threat % size", min = 0, max = 20, step = 1,
              desc = "How big the threat number is. Set to 0 to match the bar height.", disabled = off("threatPct") },
            DaylightUI.Options.MediaPick("font", "media.threatPctFont", "Threat % font",
                "The threat number on the nameplates. General uses the health text font.",
                { disabled = off("threatPct"), follows = { slot = "plates.font.health", label = "Health text" } }),
        }), since("1.6.4", spotItems("Threat %", { spot = "threatPctPos", x = "threatPctX", y = "threatPctY" }, false, off("threatPct")))) },
        { switch = "threatSize", label = "Plate size by threat", items = since("1.7.2", {
            { type = "toggle", key = "threatSize", label = "Plate size by threat",
              desc = "In a group, each enemy's plate takes the size of its threat state, so the mobs that need you stand out. Made for tanks: small while you hold a mob, big once it's on someone else. Your target keeps its own size. Works with Threat colors on or off." },
            { type = "slider", key = "threatSizeAggro", label = "Threat size: attacking you", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "The plate's size while the mob is attacking you.", disabled = off("threatSize") },
            { type = "slider", key = "threatSizeWarn", label = "Threat size: about to switch", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "The plate's size while the mob is about to switch targets.", disabled = off("threatSize") },
            { type = "slider", key = "threatSizeLost", label = "Threat size: not attacking you", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "The plate's size while the mob is in the fight but attacking someone else.", disabled = off("threatSize") },
        }) },
        { label = "Threat colors", items = {
            { type = "dropdown", key = "threatFill", since = "1.5.2", label = "Threat color style",
              values = { plain = "One color", pair = "Two-color gradient" }, order = { "plain", "pair" },
              desc = "One color for each threat state, or a gradient for each. The gradients are also on Look › Gradients.",
              disabled = noThreatColors },
            { type = "color", key = "threatAggro", label = "Threat: attacking you", disabled = noThreatColors, hidden = isPair,
              desc = "The mob is attacking you." },
            { type = "color", key = "threatWarn", label = "Threat: about to switch", disabled = noThreatColors, hidden = isPair,
              desc = "As a tank: you're about to lose the mob. As damage or healer: you're close to pulling it." },
            { type = "color", key = "threatLost", since = "1.5.2", label = "Threat: not attacking you", disabled = noThreatColors, hidden = isPair,
              desc = "The mob is in the fight, but attacking someone else." },
            { type = "color", key = "threatOffTank", since = "2.5.3", label = "Threat: another tank has it", disabled = noThreatColors, hidden = isPair,
              desc = "As a tank: another tank in your group is holding the mob, so it's fine to leave it." },
            threatPair("THREAT_ON", "Threat: attacking you gradient"),
            threatPair("THREAT_WARN", "Threat: about to switch gradient"),
            threatPair("THREAT_LOST", "Threat: not attacking you gradient"),
            threatPair("THREAT_OFFTANK", "Threat: another tank has it gradient"),
        } },
      } },
    { id = "cast", label = "Cast Bar",
      desc = "The spell an enemy is casting, under its health bar.",
      groups = {
        { label = "Cast bar", items = with(with({
            { type = "toggle", key = "castIcon", label = "Cast bar spell icon",
              desc = "The spell being cast, as a small icon by the cast bar." },
            { type = "dropdown", key = "castIconPos", since = "1.5.2", label = "Spell icon side",
              values = { outleft = "Left of the cast bar", outright = "Right of the cast bar" }, order = { "outleft", "outright" },
              desc = "Which end of the cast bar it sits at. In Design mode on the preview, drag it there.", disabled = off("castIcon") },
            { type = "slider", key = "castX", since = "1.5.2", label = "Cast bar left / right", min = -100, max = 100, step = 1, unit = "px",
              desc = "Nudges it left or right from under the health bar, in pixels. In Design mode on the preview, drag it there." },
            { type = "slider", key = "castY", since = "1.5.2", label = "Cast bar up / down", min = -100, max = 100, step = 1, unit = "px",
              desc = "Nudges it up or down from under the health bar, in pixels. In Design mode on the preview, drag it there." },
            { type = "dropdown", key = "castFill", label = "Cast bar fill style",
              values = { plain = "One color", daylight = "Daylight gradient", pair = "Cast and channel gradients",
                         customGradient = "Custom gradient" },
              order = { "plain", "daylight", "pair", "customGradient" },
              desc = "One color, the Daylight gradient, the Cast and Channel gradients from Look › Gradients, or a gradient in colors you pick." },
            { type = "color", key = "castColor", label = "Cast bar color",
              desc = "The cast bar's color when Cast bar fill style is One color.",
              disabled = function(get) return get("castFill") ~= "plain" end },
        }, stopsRows("castGradient", "castFill", "nameplate cast bar", "the nameplates' cast bars")), {
            DaylightUI.Options.BarRow("media.cast", "Cast bar", "the cast bar on every nameplate"),
            DaylightUI.Options.BackRow("media.cast", "Cast bar", "the cast bar on every nameplate"),
            DaylightUI.Options.FontRow("media.castFont", "Cast bar font", "The spell name and time on the cast bars"),
            { type = "toggle", key = "castTarget", label = "Cast target", since = "1.7.2",
              desc = "Who an enemy's spell is aimed at, in their class color, on the right of its cast bar. Spells with no one target (an area spell, a self heal) show none." },
            { type = "slider", key = "castTargetSize", label = "Cast target size", since = "3.4", min = 0, max = 24, step = 1,
              desc = "The name's text size. 0 sizes it from the cast bar's height.", disabled = off("castTarget") },
            { type = "slider", key = "castTargetX", label = "Cast target left / right", since = "3.4", min = -100, max = 100, step = 1, unit = "px",
              desc = "Moves the name sideways.", disabled = off("castTarget") },
            { type = "slider", key = "castTargetY", label = "Cast target up / down", since = "3.4", min = -40, max = 40, step = 1, unit = "px",
              desc = "Moves the name up or down. It can sit outside the bar.", disabled = off("castTarget") },
        }) },
        { label = "Casts that need you", items = since("3.4", {
            { type = "toggle", key = "importantGlow", label = "Important casts glow",
              desc = DaylightUI.ForGame("An enemy's cast bar glows while it casts a spell the game marks as important. Few spells on WoW: Forever may carry that mark.",
                  "An enemy's cast bar glows while it casts a spell the game marks as important, the ones to interrupt or avoid.") },
            { type = "color", key = "importantColor", label = "Important cast color", disabled = off("importantGlow"),
              desc = "The glow round an important cast." },
            { type = "toggle", key = "youGlow", label = "Casts at you glow",
              desc = "An enemy's cast bar glows while its spell is aimed at you. This color wins when the cast is important too." },
            { type = "color", key = "youColor", label = "Cast at you color", desc = "The glow round a cast aimed at you, and the word YOU.",
              disabled = function(get) return get("youGlow") ~= true and get("youText") ~= true end },
            { type = "toggle", key = "youText", label = "YOU beside the cast bar",
              desc = "Writes YOU to the right of a cast bar aimed at you, in place of your own name in the bar." },
            { type = "slider", key = "youTextSize", label = "YOU text size", min = 8, max = 24, step = 1, unit = "px",
              desc = "How big it is.", disabled = off("youText") },
        }) },
        castTextCard(),
        { label = "Interrupts", items = {
            { type = "toggle", key = "castKickColor", label = "Interrupt colors", since = "3.2",
              desc = DaylightUI.ForGame(
                  "Colors an enemy's cast bar by your interrupt. Its usual color: yours is ready. Blue: yours is on cooldown.",
                  "Colors an enemy's cast bar by your interrupt. Its usual color: yours is ready. Blue: yours is on cooldown. Gray: nobody can interrupt it.") },
            { type = "toggle", key = "castKickMark", label = "Interrupt ready mark", since = "1.7.2",
              desc = "While your interrupt is on cooldown, a thin line on an enemy's cast bar shows where it comes back. No line: it's ready now, or it won't be back before the cast ends." },
            { type = "dropdown", key = "kickStyle", label = "Interrupt animation",
              values = DaylightUI.Motion.KICK_NAMES, order = DaylightUI.Motion.KICKS,
              onPick = function() ns.Cast.PlaySample() end,
              hover = function(k) ns.Cast.PlaySample(k) end,
              desc = "What an interrupted cast bar does: Blade slices it in two, Shatter breaks it into shards, Snap cracks it in the middle, Burn out burns the fill away, Rewind whips it back to empty, Shockwave bursts light from it, Fizzle lets its light leak out. Your own interrupts light up in your accent color. Point at a choice to see it on the preview." },
            { type = "button", label = "Preview the interrupt", text = "Preview",
              desc = "Plays the interrupt on the preview plate above.",
              func = function() ns.Cast.PlaySample() end },
            { type = "toggle", key = "kickedBy", label = "Show who interrupted",
              desc = "\"Kicked by\" and the player's name in their class color, beside the cast bar for a moment." },
            { type = "dropdown", key = "kickedByPos", label = "Who interrupted position",
              desc = "Where the interrupter's name shows: right of the cast bar or under it.",
              values = { right = "Right of the cast bar", below = "Under the cast bar" }, order = { "right", "below" },
              disabled = off("kickedBy") },
        } },
        DaylightUI.Options.BarFxCard({ module = "Nameplates", choices = {
            { id = "cast", label = "Cast bar", base = "barFx.cast.", kind = "cast" },
        } }),
      } },
    { id = "auras", label = "Auras",
      desc = "Your debuffs, crowd control, big defensives and buffs you can remove, on enemy plates.",
      groups = {
        { switch = "debuffs", label = "Your debuffs", items = with({
            { type = "toggle", key = "debuffs", label = "Your debuffs", desc = "Your own debuffs on each enemy plate, in a row by the health bar." },
            { type = "slider", key = "debuffSize", label = "Debuff size", min = 12, max = 36, step = 1, unit = "px",
              desc = "How big your debuff icons are.",
              disabled = off("debuffs") },
            { type = "dropdown", key = "debuffFilter", label = "Debuff filter", since = "3.5.4",
              values = { mine = "Only mine", all = "Mine first, then others" }, order = { "mine", "all" },
              desc = "Only the debuffs you put on it, or yours first and then everyone else's.",
              disabled = off("debuffs") },
            { type = "slider", key = "maxDebuffs", label = "Max debuffs shown", min = 1, max = 10, step = 1,
              desc = "The most of your debuffs one plate shows.",
              disabled = off("debuffs") },
            { type = "slider", key = "maxOtherDebuffs", label = "Max debuffs from others", since = "3.5.4", min = 1, max = 10, step = 1,
              desc = "The most debuffs from other players, shown after yours. Only with Mine first, then others.",
              disabled = function(get) return get("debuffs") ~= true or get("debuffFilter") ~= "all" end },
            { type = "toggle", key = "refreshGlow", label = "Refresh light", since = "3.4",
              desc = "A debuff of yours glows once you can cast it again without wasting any of its time.",
              disabled = off("debuffs") },
            { type = "color", key = "refreshColor", label = "Refresh light color", since = "3.4",
              desc = "The glow on a debuff that's ready to refresh.",
              disabled = function(get) return get("debuffs") ~= true or get("refreshGlow") ~= true end },
            { type = "toggle", key = "debuffSwipe", label = "Debuff cooldown swipe", since = "2.4.4",
              desc = "Each icon darkens like a clock as its time runs out.",
              disabled = off("debuffs") },
        }, spotItems("Debuff row", { spot = "debuffSpot", grow = "debuffGrow", x = "debuffX", y = "debuffY" }, true,
            off("debuffs"))) },
        { switch = "cc", label = "Crowd control", items = with({
            { type = "toggle", key = "cc", label = "Crowd control",
              desc = "A stun, fear, polymorph and the like, as a bigger icon by the health bar." },
            { type = "slider", key = "ccSize", label = "Crowd control size", min = 16, max = 48, step = 1, unit = "px",
              desc = "How big the crowd control icon is.",
              disabled = off("cc") },
        }, spotItems("Crowd control", { spot = "ccSpot", x = "ccX", y = "ccY" }, true, off("cc"),
            "Over, under or beside the health bar. In Design mode on the preview, drag it there.")) },
        { switch = "defensives", label = "Big defensives", items = with({
            { type = "toggle", key = "defensives", label = "Big defensives", since = "1.8.0",
              desc = "Divine Shield, Ice Block and the like, as a bigger icon by the health bar, so you know not to waste your damage." },
            { type = "slider", key = "defensiveSize", label = "Big defensive size", since = "1.8.0", min = 16, max = 48, step = 1, unit = "px",
              desc = "How big the big defensive icon is.",
              disabled = off("defensives") },
            { type = "toggle", key = "defensivesShort", label = "Short buffs on enemy players", since = "3.0.4", search = "pvp bubble evasion divine shield",
              desc = "Enemy players' buffs of 20 seconds or less that can't be dispelled, like Divine Shield and Evasion. Sprint and similar buffs show there as well: the game doesn't tell addons which ones are defensives. When off, a big defensive rarely shows on an enemy player.",
              disabled = off("defensives") },
        }, spotItems("Big defensive", { spot = "defensiveSpot", x = "defensiveX", y = "defensiveY" }, true, off("defensives"),
            "Over, under or beside the health bar. In Design mode on the preview, drag it there.")) },
        { switch = "buffs", label = "Buffs", items = with({
            { type = "toggle", key = "buffs", label = "Buffs you can purge or steal", desc = "Buffs on an enemy that you can purge or steal, in a row by the health bar." },
            { type = "slider", key = "buffSize", label = "Buff size", min = 10, max = 30, step = 1, unit = "px",
              desc = "How big the icons of buffs you can purge or steal are.",
              disabled = off("buffs") },
            { type = "slider", key = "maxBuffs", label = "Max buffs shown", min = 1, max = 6, step = 1,
              desc = "The most buffs you can purge or steal one plate shows.",
              disabled = off("buffs") },
        }, spotItems("Buff row", { spot = "buffSpot", grow = "buffGrow", x = "buffX", y = "buffY" }, true, off("buffs"))) },
      } },
    { id = "friendly", label = "Friendly",
      desc = "Plates over friendly players and NPCs. By default they show only the name.",
      groups = {
        { label = "Friendly plates", items = {
            { type = "toggle", key = "friendly.hideInInstance", since = "1.6.5", label = "Hide friendly plates in instances",
              desc = "No plates over friendly players and NPCs in dungeons, raids, battlegrounds and arenas. They come back as you leave." },
            { type = "toggle", key = "friendly.groupOnly", since = "2.5.4", label = "Only my group's players",
              desc = "Friendly players get a plate only when they're in your party or raid. Everyone else shows none, so busy towns stay clear. Friendly NPCs keep theirs." },
            { type = "toggle", key = "friendly.totems", label = "Totems as badges", since = "1.8.0",
              desc = "A friendly totem shows as a small round badge with its picture, ringed in its element's color, instead of its long name." },
            { type = "slider", key = "friendly.totemSize", since = "2.2.4", label = "Totem badge size", min = 0, max = 60, step = 1, unit = "px",
              desc = "How big your group's totem badges are. 0 keeps the size of enemy pet and totem badges.",
              disabled = off("friendly.totems") },
            { type = "dropdown", key = "friendly.totemIcon", since = "2.2.4", label = "Totem picture",
              values = { portrait = "The totem", spell = "Its spell's icon", element = "Its element" },
              order = { "portrait", "spell", "element" },
              desc = "What the badge shows: the totem itself, the icon of the spell that put it down, so each totem is easy to tell apart, or one picture per element.",
              disabled = off("friendly.totems") },
            { type = "dropdown", key = "friendly.totemShape", since = "2.2.4", label = "Totem badge shape",
              values = { round = "Round", square = "Square" }, order = { "round", "square" },
              desc = "A round badge with a ring, or a square one with a thin edge.",
              disabled = off("friendly.totems") },
            { type = "toggle", key = "friendly.totemBorder", since = "2.2.4", label = "Totem badge border",
              desc = "The ring or edge in the totem's element color. When off, the picture alone shows.",
              disabled = off("friendly.totems") },
        } },
        { switch = "friendly.enabled", label = "Health bar", items = with({
            { type = "toggle", key = "friendly.enabled", label = "Friendly health bar",
              desc = "A thin bar under the name." },
            { type = "dropdown", key = "friendly.barWhen", since = "2.2.4", label = "Show the health bar",
              values = { always = "Always", combat = "In a fight", hurt = "In a fight or when hurt" },
              order = { "always", "combat", "hurt" },
              desc = "When friendly plates show their health bar. The rest of the time they show only the name, so towns stay calm.",
              disabled = off("friendly.enabled") },
            { type = "slider", key = "friendly.height", label = "Friendly health bar height", min = 2, max = 24, step = 1, unit = "px",
              desc = "How tall a friendly plate's health bar is.",
              disabled = off("friendly.enabled") },
            { type = "slider", key = "friendly.width", label = "Friendly health bar width", min = 60, max = 300, step = 5, unit = "px",
              desc = "How wide a friendly plate's health bar is.",
              disabled = off("friendly.enabled") },
            { type = "toggle", key = "friendly.percent", label = "Friendly health text",
              desc = "Their health as text by the bar.",
              disabled = off("friendly.enabled") },
            { type = "dropdown", key = "friendly.healthFormat", label = "Friendly health text format", values = DaylightUI.Health.FORMATS,
              desc = "How the health text on friendly plates reads: a percent, the health itself, health out of max, both, or what's missing.",
              order = DaylightUI.Health.FORMAT_ORDER,
              disabled = function(get) return not get("friendly.enabled") or not get("friendly.percent") end },
            { type = "toggle", key = "friendly.percentSign", label = "Friendly health text % sign", since = "1.9.2",
              desc = "62% rather than 62 on friendly plates, when their health text shows a percent.",
              disabled = function(get)
                  return not get("friendly.enabled") or not get("friendly.percent") or get("friendly.healthFormat") ~= "percent"
              end },
            { type = "slider", key = "friendly.healthSize", label = "Friendly health text size", min = 0, max = 20, step = 1,
              desc = "How big the health text on friendly plates is. Set to 0 to match the bar height.",
              disabled = function(get) return not get("friendly.enabled") or not get("friendly.percent") end },
            { type = "toggle", key = "friendly.level", label = "Friendly level", disabled = off("friendly.enabled"),
              desc = "Their level by the bar." },
            { type = "dropdown", key = "friendly.levelColor", label = "Friendly level color", since = "2.4.1",
              values = { class = "Class and reaction", white = "White", accent = "Accent color", custom = "One color" },
              order = { "class", "white", "accent", "custom" },
              desc = "Players' levels in their class color and NPCs' in their reaction color, like their names. Or always white, your accent color, or one color you pick.",
              disabled = function(get) return not get("friendly.enabled") or not get("friendly.level") end },
            { type = "color", key = "friendly.levelCustom", label = "Custom friendly level color", since = "2.4.1",
              desc = "The friendly level's color when Friendly level color is One color.",
              disabled = function(get)
                  return not get("friendly.enabled") or not get("friendly.level") or get("friendly.levelColor") ~= "custom"
              end },
            { type = "toggle", key = "friendly.power", label = "Friendly power bar", since = "1.6.6", disabled = off("friendly.enabled"),
              desc = "Their mana, rage or energy as a thin bar under the health bar: see a healer running low. Who gets one, its size and color follow Nameplates › Health & Names · Power bar." },
            { type = "toggle", key = "friendly.cast", label = "Friendly cast bar", since = "3.0.4", disabled = off("friendly.enabled"),
              desc = "Their casts and channels under the health bar, as on enemy plates: see who's healing. Its size, colors and texts follow Nameplates › Cast Bar." },
            { type = "dropdown", key = "friendly.castWhen", since = "3.0.4", label = "Show the cast bar",
              values = { always = "Always", combat = "In a fight", nocombat = "Out of a fight" },
              order = { "always", "combat", "nocombat" },
              desc = "When friendly plates show their cast bar: always, only while you're in a fight (who's healing), or only out of one (who's making a portal in town).",
              disabled = function(get) return not get("friendly.enabled") or not get("friendly.cast") end },
            { type = "dropdown", key = "friendly.healthColor", label = "Friendly health bar color",
              desc = "Friendly health bars in their class or reaction color, a class gradient, green to red by health, one color, or a gradient in colors you pick.",
              values = { class = "Class and reaction", classGradient = "Class gradient", gradient = "By health (green to red)",
                         custom = "One color", customGradient = "Custom gradient" },
              order = { "class", "classGradient", "gradient", "custom", "customGradient" }, disabled = off("friendly.enabled") },
            { type = "color", key = "friendly.healthCustom", label = "Custom friendly health bar color",
              desc = "The friendly health bar's color when Friendly health bar color is One color.",
              disabled = function(get) return not get("friendly.enabled") or get("friendly.healthColor") ~= "custom" end },
        }, with(stopsRows("friendly.healthGradient", "friendly.healthColor", "friendly health", "friendly health bars",
            off("friendly.enabled")), {
        })) },
        { label = "Health text", items = since("1.5.2", spotItems("Friendly health text",
            { spot = "friendly.percentPos", x = "friendly.percentX", y = "friendly.percentY" }, false,
            function(get) return not get("friendly.enabled") or not get("friendly.percent") end)) },
        { label = "Level", items = since("1.5.2", spotItems("Friendly level",
            { spot = "friendly.levelPos", x = "friendly.levelX", y = "friendly.levelY" }, false,
            function(get) return not get("friendly.enabled") or not get("friendly.level") end)) },
        { label = "Names", items = with({
            { type = "toggle", key = "friendly.showName", label = "Friendly names",
              desc = "Shows the name on friendly plates with a health bar. Plates that are just a name keep it." },
            { type = "slider", key = "friendly.nameSize", label = "Friendly name size", min = 8, max = 24, step = 1,
              desc = "Text size of the names on friendly plates." },
            { type = "dropdown", key = "friendly.nameColor", label = "Friendly name color",
              values = { reaction = "Reaction", class = "Class and reaction", classGradient = "Class gradient", white = "White", custom = "Custom colors" },
              order = { "reaction", "class", "classGradient", "white", "custom" },
              desc = "Names on friendly plates in their class or reaction color, a class gradient, or plain white. Reaction: players in green too. Custom colors: pick a color for players, NPCs and the other faction below." },
            { type = "color", key = "friendly.namePlayer", label = "Friendly player name color",
              desc = "Friendly players' names when Friendly name color is Custom colors.", disabled = notCustomName },
            { type = "color", key = "friendly.nameNpc", label = "Friendly NPC name color",
              desc = "Friendly NPCs' names when Friendly name color is Custom colors.", disabled = notCustomName },
            { type = "color", key = "friendly.nameOther", label = "Other faction name color",
              desc = "Names of the other faction's players you can't attack (not flagged for PvP) when Friendly name color is Custom colors.",
              disabled = notCustomName },
        }, with(since("1.6.4", {
            { type = "toggle", key = "friendly.partyName", label = "Group names",
              desc = "Names of the players in your party or raid in their own color." },
            { type = "dropdown", key = "friendly.partyMark", label = "Group mark",
              values = { none = "None", before = "Before name", around = "Both sides" }, order = { "none", "before", "around" },
              desc = "A small diamond by the names of the players in your party or raid, so they stand out in a crowd while their names keep their class color." },
            { type = "color", key = "friendly.partyCustom", label = "Group color",
              desc = "The color of your party and raid members' names (with Group names on) and of the Group mark.",
              disabled = function(get) return get("friendly.partyName") ~= true and get("friendly.partyMark") == "none" end },
        }), with(since("2.0", {
            { type = "dropdown", key = "friendly.classIcon", label = "Class icon",
              values = { none = "None", before = "Before name", after = "After name", above = "Above name" },
              order = { "none", "before", "after", "above" },
              desc = "A friendly player's class icon by their name, the one picked for that class under Unit frames › Portrait Icons, so you can spot the healer in a crowd. Above name needs the name over the bar (or no bar); on or under it, the icon goes before the name." },
            { type = "slider", key = "friendly.classIconScale", label = "Class icon size", min = 0.5, max = 2.5, step = 0.05, unit = "%",
              desc = "How big the class icon is next to the name. It grows and shrinks with the name size.",
              disabled = function(get) return get("friendly.classIcon") == "none" end },
        }), friendlyNameItems()))) },
        { switch = "friendly.guild", label = "Guild names", items = with({
            { type = "toggle", key = "friendly.guild", label = "Friendly guild names",
              desc = "A friendly player's <guild> under their name, smaller." },
        }, since("1.6.2", {
            { type = "dropdown", key = "friendly.guildColor", label = "Friendly guild color",
              values = { class = "Class color", white = "White", custom = "One color" },
              order = { "class", "white", "custom" },
              desc = "Guild names in the player's class color, plain white, or one color.",
              disabled = off("friendly.guild") },
            { type = "color", key = "friendly.guildCustom", label = "Custom friendly guild color",
              desc = "The guild name's color when Friendly guild color is One color.",
              disabled = function(get) return not get("friendly.guild") or get("friendly.guildColor") ~= "custom" end },
            { type = "slider", key = "friendly.guildSize", label = "Friendly guild size", min = 0, max = 24, step = 1,
              desc = "How big the guild line on friendly plates is. Set to 0 to follow the name size.",
              disabled = off("friendly.guild") },
        })) },
        { switch = "friendly.role", label = "NPC jobs", items = with({
            { type = "toggle", key = "friendly.role", label = "Friendly NPC jobs",
              desc = "What a friendly NPC does (Innkeeper, Flight Master...) under its name, smaller." },
        }, since("1.6.2", {
            { type = "dropdown", key = "friendly.roleColor", label = "Friendly job color",
              values = { tan = "Tan", white = "White", custom = "One color" },
              order = { "tan", "white", "custom" },
              desc = "NPC jobs in soft tan, plain white, or one color.",
              disabled = off("friendly.role") },
            { type = "color", key = "friendly.roleCustom", label = "Custom friendly job color",
              desc = "The NPC job's color when Friendly job color is One color.",
              disabled = function(get) return not get("friendly.role") or get("friendly.roleColor") ~= "custom" end },
            { type = "slider", key = "friendly.roleSize", label = "Friendly job size", min = 0, max = 24, step = 1,
              desc = "How big the NPC job line on friendly plates is. Set to 0 to follow the name size.",
              disabled = off("friendly.role") },
        })) },
        { switch = "friendly.myBuffs", label = "Your buffs", items = with({
            { type = "toggle", key = "friendly.myBuffs", label = "Your buffs",
              desc = "Your own buffs and heals over time on friendly plates, in a row." },
            { type = "slider", key = "friendly.myBuffSize", label = "Friendly buff size", min = 10, max = 30, step = 1, unit = "px",
              desc = "How big your buff icons on friendly plates are.",
              disabled = off("friendly.myBuffs") },
            { type = "slider", key = "friendly.maxMyBuffs", label = "Max friendly buffs shown", min = 1, max = 8, step = 1,
              desc = "The most of your buffs one friendly plate shows.",
              disabled = off("friendly.myBuffs") },
        }, spotItems("Your buffs", { spot = "friendly.myBuffSpot", grow = "friendly.myBuffGrow", x = "friendly.myBuffX",
            y = "friendly.myBuffY" }, true, off("friendly.myBuffs"))) },
      } },
} }
