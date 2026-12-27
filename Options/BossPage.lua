-- Options page for the boss timeline and warnings (BossTimeline.lua,
-- BossWarnings.lua). Not there in a game that has no timeline.

local _, DUI = ...
local Options, BT, BW = DUI.Options, DUI.BossTimeline, DUI.BossWarnings

local function noTrack(get) return get("bossTimeline.enabled") ~= true end
local function noWarn(get) return get("bossWarnings.enabled") ~= true end
local function rows(off, items)
    for _, item in ipairs(items) do
        local own = item.disabled
        item.since = "3.4"
        if item.key:sub(-8) ~= ".enabled" then
            item.disabled = own and function(get) return off(get) or own(get) end or off
        end
    end
    return items
end

local TIPS = { default = "Usual place", cursor = "At the cursor", off = "No tooltip" }
local TIP_ORDER = { "default", "cursor", "off" }

-- The preview: the track with its five samples and a warning under it.
local HEIGHT = 170
local function sample(parent)
    local s = {}
    local f = CreateFrame("Frame", nil, parent)
    s.frame = f
    -- Everything at its real size, on a track cut to the strip's room.
    local room = 400
    local fitted = setmetatable({}, { __index = function(_, k)
        local c = DUI:Get("general", "bossTimeline")
        if k == "length" then return math.min(c.length, room) end
        return c[k]
    end })
    local view = BT.New(f, nil, fitted)
    local panel = BW.NewPanel(f)
    BW.Dress(panel)
    BW.Fill(panel, BW.SAMPLE)
    local stood
    function s.Refresh(width, maxHeight)
        local h = math.min(HEIGHT, maxHeight or HEIGHT)
        local c, w = DUI:Get("general", "bossTimeline"), DUI:Get("general", "bossWarnings")
        local up = c.dir == "vertical"
        room = up and h - 24 or width - 60
        view:Layout()
        view.frame:ClearAllPoints()
        if up then view.frame:SetPoint("CENTER", f, "CENTER", -width * 0.26, 0)
        else view.frame:SetPoint("TOP", f, "TOP", 0, -46) end
        view.frame:SetAlpha(c.enabled and c.alpha or 0.3)
        if stood ~= c.marks then stood = c.marks; view:Samples() end
        BW.Dress(panel)
        BW.Fill(panel, BW.SAMPLE)
        panel.line:SetWidth(panel.room * 0.7)
        local fit = math.min(1, (up and width * 0.55 or width - 60) / w.width)
        panel:SetScale(fit)
        panel:ClearAllPoints()
        if up then panel:SetPoint("CENTER", f, "CENTER", width * 0.16 / fit, 0)
        else panel:SetPoint("BOTTOM", f, "BOTTOM", 0, 12 / fit) end
        panel:SetAlpha(w.enabled and w.alpha or 0.3)
        f:SetSize(width, h)
        return h
    end
    function s.Parts()
        return {
            { region = view.frame, label = DUI.L["Boss timeline"], keys = { "bossTimeline.enabled", "bossTimeline.dir", "bossTimeline.length" } },
            { region = panel, label = DUI.L["Boss warnings"], keys = { "bossWarnings.enabled", "bossWarnings.width" } },
        }
    end
    s.view, s.panel = view, panel
    return s
end

local function upright(get) return get("bossTimeline.dir") == "vertical" end

Options.RegisterPage({
    id = "bosstimeline", section = "core", label = "Boss timeline", scope = "general", defaults = DUI.DB.GENERAL_DEFAULTS,
    desc = "What a boss does next, and the game's warnings, in Daylight UI's look. No boss addon needed.",
    hidden = function() return not BT.Available() end,
    sample = sample,
    groups = {
        { switch = "bossTimeline.enabled", label = "Timeline", items = rows(noTrack, {
            { type = "toggle", key = "bossTimeline.enabled", label = "Show the boss timeline",
              desc = "Icons slide along a track to its bright end, where they land. In the last seconds one lights up, grows and says its name. When off, the game's own timeline is back." },
            { type = "dropdown", key = "bossTimeline.dir", label = "Timeline direction", values = { horizontal = "Side to side", vertical = "Up and down" },
              order = { "horizontal", "vertical" }, desc = "Whether the track lies flat or stands up." },
            { type = "dropdown", key = "bossTimeline.land", label = "Abilities land at", values = { start = "Left or bottom", ["end"] = "Right or top" },
              order = { "start", "end" }, desc = "The bright end: left or right on a flat track, bottom or top on a standing one." },
            { type = "dropdown", key = "bossTimeline.nameSide", label = "Names on the side", values = { left = "Left", right = "Right" }, order = { "left", "right" },
              desc = "Which side of a standing track the names are on.", disabled = function(get) return not upright(get) or get("bossTimeline.names") == false end },
            { type = "slider", key = "bossTimeline.length", label = "Timeline length", min = 200, max = 1200, step = 10, unit = "px", desc = "How long the track is." },
            { type = "slider", key = "bossTimeline.thick", label = "Timeline thickness", min = 8, max = 60, step = 1, unit = "px", desc = "How thick the track is." },
            { type = "slider", key = "bossTimeline.icon", label = "Timeline icon size", min = 14, max = 64, step = 1, unit = "px",
              desc = "How big an ability's icon is. It grows by half as it lands." },
            { type = "toggle", key = "bossTimeline.names", label = "Spell names",
              desc = "Names an ability as it lands. A standing track names them all." },
            { type = "toggle", key = "bossTimeline.seconds", label = "Seconds on the icons", desc = "How long until each ability." },
            { type = "toggle", key = "bossTimeline.marks", label = "Role and danger icons",
              desc = "Small icons on an ability for tanks, healers or damage dealers, for deadly ones, and for what to dispel. Which kinds show is up to the game's own Combat Warnings settings." },
            { type = "slider", key = "bossTimeline.lane", label = "Track opacity", min = 0, max = 1, step = 0.05, unit = "%",
              desc = "The track behind the icons. At 0 only the icons are left." },
            { type = "slider", key = "bossTimeline.alpha", label = "Timeline opacity", min = 0.1, max = 1, step = 0.05, unit = "%", desc = "The whole timeline." },
            { type = "dropdown", key = "bossTimeline.show", label = "Show the timeline", values = { boss = "In boss fights", always = "Always" }, order = { "boss", "always" },
              desc = "In boss fights also covers anything else on it, like a respawn timer." },
            { type = "dropdown", key = "bossTimeline.tip", label = "Timeline tooltips", values = TIPS, order = TIP_ORDER, desc = "The spell's tooltip when you point at an icon." },
        }) },
        { switch = "bossWarnings.enabled", label = "Warnings", items = rows(noWarn, {
            { type = "toggle", key = "bossWarnings.enabled", label = "Show boss warnings",
              desc = "What a boss is doing right now, in a sentence. Up to three stack, the newest on top. Which ones show is up to the game's own Combat Warnings settings. When off, the game's own warnings are back." },
            { type = "slider", key = "bossWarnings.width", label = "Warning width", min = 200, max = 800, step = 10, unit = "px", desc = "How wide a warning is." },
            { type = "slider", key = "bossWarnings.height", label = "Warning height", min = 24, max = 80, step = 1, unit = "px", desc = "How tall a warning is." },
            { type = "slider", key = "bossWarnings.textSize", label = "Warning text size", min = 10, max = 32, step = 1, unit = "px", desc = "A long sentence takes two lines." },
            { type = "toggle", key = "bossWarnings.icon", label = "Warning icon", desc = "The ability's icon. It glows red when the ability is deadly." },
            { type = "toggle", key = "bossWarnings.drain", label = "Time line on warnings", desc = "The line along the bottom that runs out with the warning." },
            { type = "slider", key = "bossWarnings.alpha", label = "Warning opacity", min = 0.1, max = 1, step = 0.05, unit = "%", desc = "How see-through warnings are." },
            { type = "dropdown", key = "bossWarnings.tip", label = "Warning tooltips", values = TIPS, order = TIP_ORDER,
              desc = "The spell's tooltip when you point at a warning. A warning stays while you point at it." },
        }) },
    },
})
