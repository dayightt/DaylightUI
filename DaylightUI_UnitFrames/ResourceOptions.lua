-- The Player page's Resources tab (retail): one card per resource your class has,
-- each holding everything the player's power bar has on its own page. Added to
-- the module's pages only on retail, and only for a class with a resource.

local _, ns = ...
local DUI = DaylightUI
if not DUI.IS_RETAIL then return end

local R = ns.OptionRows
local K, Res = DaylightUI.ResourceKinds, ns.Resources
local Options = DUI.Options

local COLORS = { type = "Resource color", color = "One color", blend = "Color to full color", class = "Class color",
                 gradient = "One gradient", points = "A gradient per point", customGradient = "Custom gradient" }
local BACK_COLORS = { global = "Same as Shared look", dim = "Dimmed bar color", custom = "One color" }
local FORMATS = { value = "Amount", valuemax = "Amount / most" }
local STAGGER_FORMATS = { value = "Amount", valuemax = "Amount / your health", percent = "Percent of your health" }

local function card(kind)
    local id, name = kind.id, kind.label
    local what = string.lower(name)
    local pips = kind.pips
    local p = Res.Path(id) .. "."
    local function k(s) return p .. s end
    local function gone(get) return get(k("enabled")) ~= true end
    local function isFree(get) return get(k("anchor")) == "free" end
    local function onFrame(get) return not isFree(get) end
    local function any(...)
        local fns = { ... }
        return function(get)
            for _, fn in ipairs(fns) do if fn(get) then return true end end
            return false
        end
    end
    local function is(key, ...)
        local want = { ... }
        return function(get)
            local v = get(k(key))
            for _, w in ipairs(want) do if v == w then return false end end
            return true
        end
    end
    local function lacks(key) return Res.Lacks(kind, key) ~= nil end
    local items = {}
    local function add(item)
        -- A row this resource has no use for is left out (Res.Lacks says why).
        local key = item.key and string.sub(item.key, #p + 1)
        if key and lacks(key) then return end
        if item.disabled == nil then item.disabled = gone end
        items[#items + 1] = item
    end
    local function addAll(list) for _, item in ipairs(list) do add(item) end end

    items[1] = { type = "toggle", key = k("enabled"), label = "Show " .. what,
        desc = "Draws your " .. what .. " in Daylight UI's look, in place of the game's own on its player frame." }

    -- Where it sits.
    add({ type = "dropdown", key = k("anchor"), label = name .. " position", fallback = "player",
        choices = function()
            local values, order = { player = "On the player frame", free = "On its own" }, { "player" }
            local display = DUI:Get("UnitFrames", "personal.enabled") == true
            if display then
                values.personal = "On the personal display"
                order[#order + 1] = "personal"
            elseif DUI:Get("UnitFrames", k("anchor")) == "personal" then
                values.personal = "On the personal display (off)"
                order[#order + 1] = "personal"
            end
            order[#order + 1] = "free"
            return values, order
        end,
        desc = "On your player frame, on the personal display under your character while that is on, or on its own: then you move it anywhere in unlock mode, and a Cooldown Manager group can attach to it. With the personal display off, a row set to it stays on the player frame." })
    add({ type = "dropdown", key = k("side"), label = name .. " side",
        values = { above = "Above the frame", below = "Below the power bar" }, order = { "above", "below" },
        desc = "Over the frame, clear of the name, or under it: below the power bar, wherever that is.", hidden = isFree })
    add({ type = "toggle", key = k("stretch"), label = name .. " matches frame width",
        desc = "As wide as the frame it sits on, less a little at each end. Off, it takes the width below.", hidden = isFree })
    add({ type = "dropdown", key = k("align"), label = name .. " alignment",
        values = { inner = "Inner end", center = "Centered", outer = "Outer end" }, order = { "inner", "center", "outer" },
        desc = "Where along the frame it sits when it doesn't match the frame's width.",
        disabled = any(gone, function(get) return get(k("stretch")) ~= false end), hidden = isFree })
    add({ type = "slider", key = k("width"), label = name .. " width", min = 40, max = 500, step = 1, unit = "px",
        desc = pips and "How wide the whole row is. The points share it." or "How wide the bar is.",
        disabled = any(gone, function(get) return onFrame(get) and get(k("stretch")) ~= false end) })
    add({ type = "slider", key = k("height"), label = name .. " height", min = 2, max = 40, step = 1, unit = "px",
        desc = pips and "How tall each point is." or "How tall the bar is." })
    add({ type = "slider", key = k("gap"), label = name .. " spacing", min = 0, max = 12, step = 1, unit = "px",
        desc = "The gap between two points." })
    add({ type = "slider", key = k("x"), label = name .. " left / right", min = -100, max = 100, step = 1, unit = "px",
        desc = "Nudges it sideways from its place on the frame.", hidden = isFree })
    add({ type = "slider", key = k("y"), label = name .. " up / down", min = -100, max = 100, step = 1, unit = "px",
        desc = "Nudges it up or down from its place on the frame.", hidden = isFree })

    -- Texture and colors.
    addAll(R.barRows(k("media.bar"), "your " .. what, name, gone))
    local order = pips and { "type", "color", "blend", "class", "gradient", "points", "customGradient" }
        or { "type", "color", "class", "gradient", "customGradient" }
    local values = {}
    for _, mode in ipairs(order) do values[mode] = COLORS[mode] end
    add({ type = "dropdown", key = k("colorMode"), label = name .. " color", values = values, order = order,
        desc = "Resource color is the color the game gives it. One color is yours to pick; Class color follows your class; One gradient is its pair on the Gradients page (Class resources); Custom gradient runs your own colors along it."
            .. (pips and " Color to full color shades from your color to Full color along the row, and A gradient per point gives each point its own pair (Combo points on the Gradients page)." or "") })
    addAll(R.stopsRows(k("customGradient"), k("colorMode"), what, "your " .. what, gone))
    add({ type = "color", key = k("color"), label = "Custom " .. what .. " color",
        desc = "Its color with One color" .. (pips and ", or the color it starts from with Color to full color." or "."),
        hidden = is("colorMode", "color", "blend") })
    add({ type = "button", label = name .. " gradients", text = "Edit",
        desc = "Opens the Gradients page, where its pair is.", hidden = is("colorMode", "gradient", "points"),
        func = function() DUI.OptionsPanel.Show("gradients") end })
    if kind.shape == "pips" then
        add({ type = "toggle", key = k("fullRed"), label = "Last " .. what .. " point in full color",
            desc = "The last point fills in Full color, so a full row stands out at a glance." })
        add({ type = "toggle", key = k("fullAll"), label = "Whole " .. what .. " row in full color at most points",
            desc = "At your most points every one turns Full color, not just the last.",
            disabled = any(gone, function(get) return get(k("fullRed")) ~= true end) })
        add({ type = "color", key = k("fullColor"), label = name .. " full color",
            desc = "The color of the last point, or the whole row at most points, and the end of Color to full color.",
            disabled = any(gone, function(get) return get(k("fullRed")) ~= true and get(k("colorMode")) ~= "blend" end) })
    end
    if kind.charged then
        add({ type = "color", key = k("chargedColor"), label = "Charged point color",
            desc = "A rogue's charged combo points wear this color, dimmer while empty." })
    end
    add({ type = "dropdown", key = k("back"), label = name .. " background color", values = BACK_COLORS,
        order = { "global", "dim", "custom" },
        desc = "The empty part, behind the fill: a darker copy of its color, or one you pick. Same as Shared look follows the look every unit frame shares." })
    add({ type = "slider", key = k("backBright"), label = name .. " background brightness", min = 0, max = 1, step = 0.05, unit = "%",
        desc = "How much of its color the empty part keeps. Lower is darker.", hidden = is("back", "dim") })
    add({ type = "color", key = k("backColor"), label = "Custom " .. what .. " background color",
        desc = "The empty part's color when its background color is One color.", hidden = is("back", "custom") })
    add({ type = "slider", key = k("backAlpha"), label = name .. " background opacity", min = 0, max = 1, step = 0.05, unit = "%",
        desc = "How solid the empty part is. Lower lets the world show through it.", hidden = is("back", "dim", "custom") })

    -- Border, shadow and glow, then the two ends and their angle.
    local one = string.gsub(what, "s$", "")
    for _, item in ipairs(R.shellCard(Res.Path(id), k("enabled"), true).items) do
        -- The glow rows are also found by "rune glow" or "class resource glow":
        -- their names say border glow.
        if item.key and string.find(item.key, ".shell.glow", 1, true) then
            local row = item.key == k("shell.glowPart") and "glow" or string.lower(item.label)
            item.search = table.concat({ item.search or "", what .. " " .. row, one .. " " .. row,
                "class resource " .. row, "class resources " .. row }, "\n")
        end
        item.label = type(item.label) == "string" and (name .. " " .. string.lower(string.sub(item.label, 1, 1)) .. string.sub(item.label, 2))
            or item.label
        items[#items + 1] = item
    end
    addAll(Options.EndRows({ name = name, disabled = gone,
        left = { on = k("slantOuter"), flip = k("slantUnderOuter") }, right = { on = k("slant"), flip = k("slantUnder") },
        note = pips and "Every point takes the same ends." or nil }))
    addAll(R.angleRows({ own = k("ownAngle"), lean = k("lean"), name = name, what = "your " .. what .. "'s",
        disabled = any(gone, function(get) return get(k("slant")) == false and get(k("slantOuter")) ~= true end) }))

    -- Text, where the game's own bar has a number or a time.
    local noText = any(gone, function(get) return get(k("showText")) ~= true end)
    add({ type = "toggle", key = k("showText"), label = name .. " text",
        desc = kind.shape == "aura" and "The time left, on the bar." or "The amount, on the bar." })
    -- Stagger alone gets a percent: the others have the power bar's own.
    local percent = id == "stagger"
    add({ type = "dropdown", key = k("textFormat"), label = name .. " text format",
        values = percent and STAGGER_FORMATS or FORMATS, order = percent and { "value", "valuemax", "percent" } or { "value", "valuemax" },
        desc = percent and "The amount alone, with your health beside it, or as a percent of your health. In a fight the percent can read as the amount."
            or "The amount alone, or with the most it can reach.", disabled = noText })
    add({ type = "toggle", key = k("textHideFull"), invert = true, label = "Show " .. what .. " text at full",
        desc = "The text shows while the bar is full too. When off, it disappears at full.", disabled = noText })
    add({ type = "dropdown", key = k("textPos"), label = name .. " text position",
        values = ns.UF.POWER_TEXT_POS, order = ns.UF.POWER_TEXT_POS_ORDER,
        desc = "Where along the bar the text sits.", disabled = noText })
    -- The seconds until a rune or a point is back, counted down on it.
    local timed = K.Timed(kind)
    local noTime = any(gone, function(get) return get(k("showTime")) ~= true end)
    if timed then
        add({ type = "toggle", key = k("showTime"), label = name .. " recharge time",
            desc = "Counts down the seconds until each one is back, on the point itself." })
        add({ type = "slider", key = k("timeSize"), label = name .. " time size", min = 0, max = 24, step = 1,
            desc = "How big the seconds are. 0 fits them to the point.", disabled = noTime })
        add({ type = "slider", key = k("timeX"), label = name .. " time left / right", min = -50, max = 50, step = 1, unit = "px",
            desc = "Nudges the seconds sideways from the middle of the point.", disabled = noTime })
        add({ type = "slider", key = k("timeY"), label = name .. " time up / down", min = -50, max = 50, step = 1, unit = "px",
            desc = "Nudges the seconds up or down from the middle of the point.", disabled = noTime })
    end
    if not lacks("media.font") then
        local font = pips and R.fontRow(k("media.font"), name .. " time font", "Its seconds", noTime)
            or R.fontRow(k("media.font"), name .. " text font", "Its text", noText)
        items[#items + 1] = font
    end
    add({ type = "slider", key = k("textSize"), label = name .. " text size", min = 0, max = 24, step = 1,
        desc = "How big the text is. 0 fits it to the bar.", disabled = noText })
    add({ type = "slider", key = k("textX"), label = name .. " text left / right", min = -50, max = 50, step = 1, unit = "px",
        desc = "Nudges the text sideways from its place.", disabled = noText })
    add({ type = "slider", key = k("textY"), label = name .. " text up / down", min = -50, max = 50, step = 1, unit = "px",
        desc = "Nudges the text up or down from its place.", disabled = noText })

    -- Its own fade, while it stands on its own.
    local extra = {}
    if not lacks("fade.empty") then
        extra = {
            { type = "toggle", key = k("fade.empty"), label = "Fade " .. what .. " when empty",
              desc = "Fades it while you have none, whatever Visible says, and brings it back as soon as you gain some. Uses the faded opacity and delay above." },
            { type = "toggle", key = k("fade.full"), label = "Fade " .. what .. " when full",
              desc = "Fades it while it is full, whatever Visible says, and brings it back as soon as you spend some. Uses the faded opacity and delay above." },
        }
    end
    local fade = DUI.Fade.Items(k("fade."), extra, function(get) return gone(get) or onFrame(get) end, name,
        { noFloat = true, noTarget = true,
          alsoFades = function(get) return get(k("fade.empty")) == true or get(k("fade.full")) == true end,
          own = { type = "toggle", key = k("ownFade"), label = name .. " has its own fade", groupAlone = true,
                  desc = "When off, it fades with the player frame. When on, it follows the settings here, so it can stay while the frame fades or fade while the frame stays. Put in a fade group (Look › Fade), it fades with the group either way." } })
    for _, item in ipairs(fade) do
        local hide = item.hidden
        item.hidden = hide and function(get) return onFrame(get) or hide(get) == true end or onFrame
        items[#items + 1] = item
    end

    -- Bar animation.
    local fx = Options.BarFxCard({ module = "UnitFrames",
        choices = { { id = "res" .. id, label = name, base = k("barFx."), kind = "power", gate = gone } } })
    for _, item in ipairs(fx.items) do items[#items + 1] = item end

    return { label = name, tab = "Resources", switch = k("enabled"), items = items,
        desc = "Your " .. what .. ": where it sits, its size, colors, border, ends, fade and animation." }
end

-- The class is known when the addon loads; without one there is nothing to list.
local _, class = UnitClass("player")
local groups = {}
for _, kind in ipairs(K.LIST) do
    if type(class) == "string" and K.ForClass(kind, class) then groups[#groups + 1] = card(kind) end
end

local pages = ns.OPTIONS.pages
-- Forever's combo points sit on the target; retail's are a class resource here.
for _, page in ipairs(pages) do
    if page.id == "extras" then
        table.remove(page.groups, 1)
        page.label, page.desc = "Range Fade", "How frames fade out of range."
    end
end
-- The cards go on the Player page as a tab of their own, right after its bars.
for _, page in ipairs(pages) do
    if page.id == "player" then
        local at = 0
        for i, group in ipairs(page.groups) do if group.tab == "Bars" then at = i end end
        for n, group in ipairs(groups) do table.insert(page.groups, at + n, group) end
    end
end
