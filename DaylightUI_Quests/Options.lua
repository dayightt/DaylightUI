-- Quest tracker options, as data.

local _, ns = ...

local function isOn(key) return function(get) return get(key) == true end end
local function off(key) return function(get) return get(key) ~= true end end

local SIDES = { left = "Left", right = "Right" }
local CLICK_ACTIONS = { map = "Show on map", details = "Quest details", priority = "Make it your priority",
                        fold = "Fold it", untrack = "Stop tracking",
                        link = "Link in chat", none = "Nothing" }
local CLICK_ORDER = { "map", "details", "priority", "fold", "untrack", "link", "none" }
local function clickPick(key, label, desc)
    return { type = "dropdown", key = "clicks." .. key, label = label, values = CLICK_ACTIONS, order = CLICK_ORDER, desc = desc }
end
local FILTERS = { all = "All tracked quests", zone = "This zone only", log = "Every quest in your log" }
local SORTS = { recent = "Most recent progress", zone = "Zone order", level = "Level", levelAll = "Level, across zones",
                near = "Nearest first", ready = "Ready first" }
local INSTANCE_MODES = { zone = "This zone only", fold = "Fold to the header", hide = "Hide", none = "Leave as it is" }
local JOURNAL_SORTS = { log = "Quest log order", level = "Level", ready = "Ready first", watched = "Tracked first" }
local TIP_KINDS = { short = "Objectives", details = "Full quest details" }
local TITLE_MODES ={ difficulty = "By difficulty", one = "One color" }
local BAR_MODES = { accent = "Accent color", class = "Class color", custom = "One color" }
local PROGRESS_MODES = { accent = "Accent color", class = "Class color", custom = "One color", customGradient = "Custom gradient" }
local MARKER_LOOKS = { beacon = "Beacon", pillar = "Light pillar", minimal = "Minimal" }
local FOCUS_MODES ={ accent = "Accent color", daylight = "Daylight gradient", gradient = "Class gradient", class = "Class color", custom = "One color" }

local function size(key, label, desc)
    return { type = "slider", key = "sizes." .. key, label = label, min = 8, max = 20, desc = desc }
end
local function color(key, label, desc, disabled)
    return { type = "color", key = "colors." .. key, label = label, desc = desc, disabled = disabled }
end

-- Paint mode menu (custom / accent / class color / class gradient) plus its custom color.
local PAINT_MODES = { custom = "One color", accent = "Accent color", class = "Class color", gradient = "Class gradient" }
local function paintMode(key, label)
    return { type = "dropdown", key = "colors." .. key .. "Mode", label = label, values = PAINT_MODES,
             order = { "custom", "accent", "class", "gradient" },
             desc = "One color you pick, the accent color, your class color, or your class's two colors as a gradient (from the Gradients page)." }
end
local function paintColor(key, label, modeLabel)
    return { type = "color", key = "colors." .. key, label = label,
             desc = "The color used while " .. modeLabel .. " is set to One color.",
             hidden = function(get) return get("colors." .. key .. "Mode") ~= "custom" end }
end

-- Use Daylight UI's quest tracker off (the game's or Questie's shows instead):
-- the tracker rows have nothing to change.
local function questieTracker(get)
    return get("tracker") == false
end

-- Quest box background opacity: the general window opacity or its own.
local lookRows = DaylightUI.Options.LookRows("frameStyle", function(get) return get("box") ~= true end)
ns.OPTIONS = { pages = {
    { id = "tracker", label = "Tracker",
      desc = "Your watched quests, under the info panel. Move it in unlock mode.",
      groups = {
        { label = "Layout", items = {
            { type = "toggle", key = "matchMap", label = "Match the minimap's width",
              desc = "As wide as the minimap above it, so their edges line up. When off, it uses the width below." },
            { type = "slider", key = "width", label = "Quest tracker width", min = 160, max = 600, unit = "px",
              desc = "How wide the list is.", disabled = isOn("matchMap") },
            { type = "slider", key = "maxHeight", label = "Quest tracker height limit", min = 200, max = 1200, step = 10, unit = "px",
              desc = "How tall the quest tracker can grow. Past this, the list scrolls with the mouse wheel." },
            { type = "toggle", key = "growUp", label = "Quest tracker grows upward",
              desc = "The list grows up from its handle instead of down. For a tracker placed low on the screen." },
            { type = "toggle", key = "zoneNames", label = "Zone names in the tracker",
              desc = "A small zone name over each group of quests, the zone you're in first." },
            { type = "toggle", key = "compact", label = "Compact quest tracker",
              desc = "Less room between quests. Fits more on a small screen." },
            { type = "dropdown", key = "itemSide", label = "Quest item button side", values = SIDES, order = { "left", "right" },
              desc = "Which side of the list the quest item buttons sit on." },
            { type = "toggle", key = "box", label = "Quest tracker background",
              desc = "The panel's framed box behind the list, as tall as what's shown." },
        } },
        { label = "Borders and background", items = lookRows },
        { label = "Text", items = {
            DaylightUI.Options.FontRow("media.font", "Quest tracker font", "Every text in the quest tracker"),
            size("header", "Section header text size", "The Quests and Achievements headings."),
            size("title", "Quest title text size", "Each quest's title in the tracker."),
            size("objective", "Objective text size", "Objectives, counts, hand-in lines and timers."),
            size("zone", "Zone name text size", "The small zone names over each group of quests."),
            { type = "toggle", key = "capsTitles", label = "Titles in capitals",
              desc = "Quest titles in capitals, like the Daylight UI unit frame names. Objectives stay as they are." },
            { type = "toggle", key = "questLevels", label = "Quest levels in the tracker",
              desc = "Each quest's level in front of its title, like [15]." },
            { type = "toggle", key = "questTags", label = "Quest tags",
              desc = "A small tag after an elite, dungeon, raid or PvP quest's title, here and in the quest log on the map." },
            { type = "toggle", key = "tagLetter", label = "Short quest tags",
              desc = "The tracker's tags show only their first letter, so long titles keep their room. The quest log on the map keeps the whole word.",
              disabled = off("questTags") },
            { type = "toggle", key = "questParty", label = "Party members on a quest",
              desc = "A small icon and count at the end of a quest's line when others in your party have it too, here and in the quest log on the map." },
            { type = "toggle", key = "hideDone", invert = true, label = "Show done objectives",
              desc = "A done objective stays, dimmed with a tick. When off, it disappears once it's done." },
        } },
        { label = "Behavior", items = {
            { type = "toggle", key = "tracker", label = "Use Daylight UI's quest tracker",
              desc = "When off, the game's own quest tracker shows instead (Questie's, with Questie on) and the tracker rows on this page do nothing. Daylight UI's journal, marker and arrow stay either way. Without Questie the change shows after a reload." },
            { type = "dropdown", key = "filter", label = "Quests to show", values = FILTERS, order = { "all", "zone", "log" },
              desc = "Every tracked quest, only the zone you're in, or every quest in your log without tracking them. The controls over the list pick All or This zone. With every quest in your log, This zone narrows the list to your zone and All brings the rest back." },
            { type = "toggle", key = "filterRow", label = "Filter under the title",
              desc = "Shows All and This zone as words under the Quests title, always there, instead of buttons on its line that appear when you hover the list. The tracker grows by one line." },
            { type = "dropdown", key = "sort", label = "Quest order", values = SORTS, order = { "recent", "zone", "level", "levelAll", "near", "ready" },
              desc = "The order of the quests within each zone. Most recent progress moves a quest and its zone to the top when a kill, item or objective counts. Level, across zones also puts the zone with the lowest quest first, and with zone names off makes one list by level. Nearest first looks again every few seconds as you move, never in a fight or a dungeon. Nothing moves in a fight. Drag a zone's name to put the zones in your own order, or right-click Quests to sort them A to Z or by level: your order then wins over this one." },
            { type = "toggle", key = "hereFirst", label = "Zone you're in at the top",
              desc = "The quests of the zone you're in stay at the top of the list, whatever the order, and the list follows you as you travel. Nothing moves in a fight." },
            { type = "toggle", key = "foldReady", label = "Fold ready quests",
              desc = "A quest ready to hand in shows its title alone. A timed quest never folds." },
            { type = "toggle", key = "readyLast", label = "Ready quests at the bottom",
              desc = "Quests ready to hand in leave their zones and gather in a Ready to turn in section under the rest, so the quests still to do stay on top. Nothing moves in a fight." },
            { type = "toggle", key = "fightFocus", label = "Only the priority quest in a fight",
              desc = "When a fight starts the list folds down to your priority quest and opens again once it ends. Quests with an item button stay, since their buttons can't move in a fight." },
            { type = "dropdown", key = "instances", label = "Tracker in dungeons and raids", values = INSTANCE_MODES, order = { "zone", "fold", "hide", "none" },
              desc = "What the tracker does when you enter a dungeon, raid or battleground. It comes back as you leave. This zone only keeps the quests for where you are; the All button over the list shows the rest until you leave." },
            { type = "toggle", key = "keyDetails", hidden = function() return not DaylightUI.IS_RETAIL end, since = "3.2", label = "Detailed Mythic+ timer",
              search = "keystone upgrade boss times enemy forces percent pull",
              desc = "A key's timer also shows how long each upgrade is still possible, when each boss died, enemy forces with decimals and what your current pull will add. Past the end, the clock counts on." },
            { type = "toggle", key = "hoverDim", label = "Dim other quests on hover",
              desc = "The quest under the mouse stays bright, the others ease dimmer." },
            { type = "toggle", key = "rowTips", label = "Show quest tooltips",
              desc = "A quest under the mouse shows its objectives and clicks beside the tracker. When off, nothing shows and clicks work the same." },
            { type = "dropdown", key = "rowTipKind", label = "Quest tooltip detail", values = TIP_KINDS, order = { "short", "details" },
              desc = "What a quest's tooltip shows. Objectives keeps it short; Full quest details adds the quest's story and every reward, like Quest details from its menu.",
              disabled = off("rowTips") },
            { type = "toggle", key = "emptyHeader", label = "Show the header with no quests",
              desc = "The Quests header stays when nothing is tracked, so you can see where the tracker is." },
            clickPick("click", "Click on a quest", "What a click on a quest in the tracker does. Clicking its icon always makes it your priority, and right-click opens its menu."),
            clickPick("shift", "Shift-click on a quest", "What Shift-click on a quest does. With chat open it links the quest first."),
            clickPick("ctrl", "Ctrl-click on a quest", "What Ctrl-click on a quest does. Your priority quest is the one the marker and arrow lead to."),
            clickPick("alt", "Alt-click on a quest", "What Alt-click on a quest in the tracker does."),
            { type = "toggle", label = "Track new quests automatically",
              desc = "The game's own setting: a quest you accept goes straight into the tracker.",
              get = function() return type(GetCVarBool) == "function" and GetCVarBool("autoQuestWatch") == true end,
              -- A game setting, so it's written out of a fight only.
              set = function(v)
                  DaylightUI.AfterCombat(function()
                      if type(SetCVar) == "function" then DaylightUI.SafeCall(SetCVar, "autoQuestWatch", v and "1" or "0") end
                  end, "quests:autowatch")
              end,
              default = function() return true end },
        } },
        { label = "Quest progress pop-up", items = {
            { type = "toggle", key = "progress", label = "Quest progress pop-up",
              desc = "A kill or item for a quest shows for a moment at the top of the screen, small, with a progress bar. Turn it off to see the game's yellow line instead. Move it in unlock mode." },
            { type = "slider", key = "progressScale", label = "Quest pop-up scale", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "The whole pop-up, text and bar together.",
              disabled = off("progress") },
            { type = "slider", key = "progressHold", label = "Quest pop-up time", min = 1, max = 8, step = 0.1,
              desc = "How many seconds a line stays on screen before it fades away.",
              disabled = off("progress") },
            DaylightUI.Options.BarRow("media.progress", "Progress bar", "the progress bars in the tracker and the pop-up"),
            DaylightUI.Options.BackRow("media.progress", "Progress bar", "the progress bars in the tracker and the pop-up"),
        } },
        DaylightUI.Fade.Card("fade.", nil, function(get) return questieTracker(get) end, "Quest tracker"),
      } },
    { id = "navigation", label = "Navigation",
      desc = "The marker in the world that leads you to your quest.",
      groups = {
        { label = "Quest marker", items = {
            { type = "toggle", key = "nav.marker", label = "Daylight UI style quest marker",
              desc = "The marker over the spot of the quest you picked (click its icon in the tracker) in Daylight UI style, with the distance. It fades away once you're in the quest's area on the map. Turn it off to see the game's own marker." },
            { type = "dropdown", key = "nav.style", label = "Marker look", values = MARKER_LOOKS,
              order = { "beacon", "pillar", "minimal" }, disabled = off("nav.marker"),
              desc = "Beacon: a diamond with a soft light. Light pillar: a beam standing on the spot, easy to see from far away. Minimal: a small arrow and the distance." },
            { type = "slider", key = "nav.scale", label = "Marker scale", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "How big the quest marker is in the world, distance text included.",
              disabled = off("nav.marker") },
            { type = "toggle", key = "nav.distance", label = "Marker distance",
              desc = "How many yards away it is, under the marker.", disabled = off("nav.marker") },
            { type = "toggle", key = "nav.trail", label = "Breadcrumbs on the ground",
              desc = "A trail of small diamonds from your feet to the marker, drifting toward it. Like the marker, it fades away once you're in the quest's area on the map.",
              disabled = off("nav.marker") },
            { type = "toggle", key = "nav.fightFade", label = "Fade the marker and arrow in a fight",
              desc = "The marker and the arrow fade back while you're in combat, so they're never in the way." },
        } },
        { label = "Quest arrow", items = {
            { type = "toggle", key = "nav.arrow", label = "Arrow to the nearest objective",
              desc = "An arrow on your screen that points to the nearest mob or object you still need for the quest you picked, then to the quest giver once it's ready, with the yards under it. Nothing goes on the map. Needs the QuestieDB addon." },
            { type = "slider", key = "nav.arrowScale", label = "Arrow scale", min = 0.5, max = 2, step = 0.05, unit = "x",
              desc = "How big the arrow is on your screen, yards text included.",
              disabled = off("nav.arrow") },
            { type = "dropdown", key = "nav.arrowColorMode", label = "Arrow color", values = BAR_MODES,
              order = { "accent", "class", "custom" }, disabled = off("nav.arrow"),
              desc = "Accent color follows the accent on Look › Appearance, gradient and all." },
            { type = "color", key = "nav.arrowColor", label = "Custom arrow color",
              desc = "The arrow's color while Arrow color is set to One color.",
              hidden = function(get) return get("nav.arrowColorMode") ~= "custom" end, disabled = off("nav.arrow") },
            { type = "toggle", key = "nav.arrowGlow", label = "Arrow glow",
              desc = "A soft light behind the arrow, in its color.", disabled = off("nav.arrow") },
            { type = "slider", key = "nav.arrowGlowAlpha", label = "Arrow glow strength", min = 0.1, max = 1, step = 0.05, unit = "%",
              desc = "How bright the light behind the arrow is.",
              disabled = function(get) return get("nav.arrow") ~= true or get("nav.arrowGlow") ~= true end },
            { type = "toggle", key = "nav.arrowDistance", label = "Arrow distance",
              desc = "How many yards away the spot is, under the arrow.", disabled = off("nav.arrow") },
            { type = "toggle", key = "nav.arrowNodes", label = "Arrow to nearby gathering nodes",
              desc = "When GatherMate2 knows a node within 100 yards, the arrow points there first, with its name under the yards, then goes back to your quest once you reach it. Which nodes count follows GatherMate2's own settings: the kinds it shows on your map and its node filter. Needs the GatherMate2 addon.",
              disabled = function(get) return get("nav.arrow") ~= true or not (ns.Gather and ns.Gather.Loaded()) end },
            { type = "text", label = function()
                if ns.Spots and ns.Spots.Ready() then
                    return DaylightUI.L["QuestieDB found: the arrow is ready."]
                end
                return DaylightUI.L["QuestieDB isn't installed: the arrow needs it to know where each mob and quest giver is."]
              end },
        } },
      } },
    { id = "map", label = "Map",
      desc = "The quest log on the world map.",
      groups = {
        { label = "Quest log", items = {
            { type = "toggle", key = "journal", label = "Daylight UI style quest log on the map",
              desc = "The world map's quest list and quest pages in Daylight UI style, with Track, Share and Abandon on each quest. Turn it off to use the game's own." },
            { type = "toggle", key = "journalTipBeside", label = "Quest tooltips beside the log",
              desc = "Hovering a quest in the quest log shows its tooltip beside the log, as the game's own log does. When off, it shows at the mouse.",
              disabled = off("journal") },
            { type = "toggle", key = "journalHoverIcons", label = "Spotlight a quest's map icons on hover",
              desc = "Hovering a Questie icon on the map or minimap, or a quest in the quest log, makes that quest's icons a little bigger and fades the other quests' icons. Needs the Questie addon.",
              disabled = function() return not (ns.Bridge and ns.Bridge.Loaded()) end },
        } },
        { label = "Quest list", items = {
            { type = "dropdown", key = "journalSort", label = "Quest log sort order", values = JOURNAL_SORTS,
              order = { "log", "level", "ready", "watched" }, disabled = off("journal"),
              desc = "The order of the quests inside each zone in the quest log on the map." },
            { type = "toggle", key = "journalHereFirst", label = "Current zone first in the quest log",
              desc = "Puts the zone you're in at the top of the quest log. When off, zones stay in the game's order.",
              disabled = off("journal") },
            { type = "slider", key = "journalTextSize", label = "Quest log text size", min = 10, max = 18,
              desc = "Size of the quest names in the quest log on the map. Zone names, levels and progress follow it.",
              disabled = off("journal") },
            { type = "slider", key = "journalPageSize", label = "Quest page text size", min = 10, max = 18,
              desc = "Size of the text on the page a quest opens in the quest log: its story, objectives and rewards. The title and small lines follow it.",
              disabled = off("journal") },
            { type = "slider", key = "journalRowHeight", label = "Quest log row height", min = 18, max = 36, unit = "px",
              desc = "How tall each quest's row is in the quest log. Larger text keeps enough room however low this is set.",
              disabled = off("journal") },
            { type = "slider", key = "journalOpacity", label = "Quest log background opacity", min = 0.5, max = 1, step = 0.01, unit = "%",
              desc = "How solid the quest log's background is. Lower lets the world show through behind the list.",
              disabled = off("journal") },
            { type = "toggle", key = "journalLevels", label = "Show quest levels in the quest log",
              desc = "The level in front of each quest name.", disabled = off("journal") },
            { type = "toggle", key = "journalProgress", label = "Show progress in the quest log",
              desc = "Counts like 0/6, and Ready, at the end of each quest's row.", disabled = off("journal") },
            { type = "toggle", key = "journalDots", label = "Mark tracked quests in the quest log",
              desc = "A small dot in front of each quest you're tracking.", disabled = off("journal") },
            { type = "toggle", key = "journalZoneCaps", label = "Zone names in capitals in the quest log",
              desc = "Writes zone names in capital letters. When off, they're written as the game writes them.",
              disabled = off("journal") },
        } },
      } },
    { id = "colors", label = "Colors",
      desc = "Every color in the quest tracker.",
      groups = {
        { label = "Headers", items = {
            paintMode("header", "Section header color"),
            paintColor("header", "Custom section header color", "Section header color"),
            paintMode("headerLine", "Header line color"),
            paintColor("headerLine", "Custom header line color", "Header line color"),
            paintMode("zone", "Zone name color"),
            paintColor("zone", "Custom zone name color", "Zone name color"),
        } },
        { label = "Quests", items = {
            { type = "dropdown", key = "colors.titleMode", label = "Quest title color", values = TITLE_MODES,
              order = { "difficulty", "one" }, desc = "By the quest's difficulty for your level, or one color for all. The quest log on the map uses the same colors." },
            { type = "color", key = "colors.title", label = "Custom quest title color",
              desc = "Every quest title's color while Quest title color is set to One color.",
              hidden = function(get) return get("colors.titleMode") ~= "one" end },
            { type = "dropdown", key = "objColors", label = "Objective progress color",
              values = { plain = "The colors below", done = "Green once done", count = "Red to green as it fills" },
              order = { "plain", "done", "count" },
              desc = "How objective lines show their progress: in the colors below, green once done, or shading from red to green as the count fills." },
            color("objective", "Objective color", "Each objective line under a quest. With Red to green as it fills, lines with a count shade instead."),
            color("count", "Count color", "The numbers in objectives, like 3/8."),
            color("done", "Done objective color", "An objective you've finished, while Objective progress color is The colors below.",
                function(get) return (get("objColors") or "plain") ~= "plain" end),
            color("tick", "Done tick color", "The tick next to a finished objective."),
            color("ready", "Hand-in color", "The '?' and the hand-in line."),
            color("elite", "Elite tag color", "The tag after an elite quest's title."),
            color("dungeon", "Dungeon tag color", "The tag after a dungeon quest's title."),
            color("raid", "Raid tag color", "The tag after a raid quest's title."),
            color("pvp", "PvP tag color", "The tag after a PvP quest's title."),
            color("failed", "Failed quest color", "A quest you've failed, like a timed one that ran out."),
            color("timer", "Timer color", "The time left on a timed quest."),
            color("timerUrgent", "Timer color, last minute", "The time left on a timed quest once it's under a minute."),
            { type = "dropdown", key = "colors.focusMode", label = "Priority quest color", values = FOCUS_MODES,
              order = { "accent", "daylight", "gradient", "class", "custom" },
              desc = "The icon of the quest the minimap arrow points to (click a quest's icon to pick it), and the light behind an icon under the mouse." },
            { type = "color", key = "colors.focus", label = "Custom priority quest color",
              desc = "The priority quest's color while Priority quest color is set to One color.",
              hidden = function(get) return get("colors.focusMode") ~= "custom" end },
            { type = "toggle", key = "colors.focusTitle", label = "Priority quest title in its color",
              desc = "The priority quest's title takes the Priority quest color too, so it stands out in the tracker and the quest log." },
        } },
        { label = "Progress bars", items = DaylightUI.Options.Join({
            { type = "dropdown", key = "colors.barMode", label = "Progress bar color", values = PROGRESS_MODES,
              order = { "accent", "class", "custom", "customGradient" },
              desc = "Accent color follows the accent on Look › Appearance, including the Daylight gradient. Custom gradient runs through colors you pick." },
            { type = "color", key = "colors.bar", label = "Custom progress bar color",
              desc = "The progress bars' color while Progress bar color is set to One color.",
              hidden = function(get) return get("colors.barMode") ~= "custom" end },
        }, DaylightUI.Options.StopsRows("colors.barGradient", { what = "progress bar", bar = "the progress bars", since = "2.2",
            shown = function(get) return get("colors.barMode") == "customGradient" end })) },
      } },
} }

-- Rows that only change Daylight UI's tracker gray out while Questie's shows.
-- Quest tags and party marks also show in the quest log on the map.
do
    local keep = { tracker = true, questTags = true, questParty = true }
    for _, group in ipairs(ns.OPTIONS.pages[1].groups) do
        if group.label == "Layout" or group.label == "Text" or group.label == "Behavior" then
            for _, item in ipairs(group.items) do
                if item.key and not keep[item.key] then
                    local was = item.disabled
                    item.disabled = function(get) return questieTracker(get) or (was ~= nil and was(get) == true) end
                end
            end
        end
    end
end
