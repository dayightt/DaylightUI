-- Flight timer: while on a flight path, a banner floats near the top of the
-- screen with the destination, the route as a line with a dot for each stop,
-- a light gliding along it and the time left.
--
-- The time: your own last flight of that route when you have one (saved per
-- account), else the game's own path lengths (FlightPaths.lua, and retail's in
-- FlightPathsRetail.lua) added up over
-- the stops the flight master's map says the flight makes. A route neither
-- covers is timed on the way and learned on landing.
-- The destination comes from a post-hook on the global TakeTaxiNode, or for a
-- flight started by talking to the flight master, from Flight.TALKED.

local _, ns = ...
local DUI = DaylightUI
local L = DUI.L
local Style, Motion = DUI.Style, DUI.Motion

local Flight = {
    WIDTH = 320,
    NAME = 22,          -- the destination's size: display text, like the level-up's
    LINE = 3,           -- the route line's thickness
    DOT = 7,            -- a stop on the line
    STOP_HIT = 16,      -- the room around a stop's dot that names it on hover
    SPARK = 26,         -- the light at the front of the fill
    HEIGHT = 74,        -- from the top of "Flying to" to under the time
    PAD_X = 18,         -- room inside the box at the sides
    PAD_Y = 12,         -- and at the top and bottom
    RISE = 10,          -- px it glides down as it comes in
    -- The welcome on landing.
    WELCOME_Y = -250,   -- its middle from the screen's top, under the flight timer
    WELCOME_NAME = 30,
    WELCOME_W = 380,    -- its line at full spread
    WELCOME_RISE = 18,  -- px it slides up as it comes in
    WELCOME_HOLD = 2.6, -- seconds it stays
    WELCOME_DRIFT = 8,  -- px it rises as it fades
    TICK = 0.1,         -- seconds between updates while flying
    START_WAIT = 10,    -- seconds after picking a flight point to wait for take-off
    MIN_LEARN = 5,      -- a shorter "flight" is a hiccup, not a route: not learned
    TRUST = 0.25,       -- a learned time this far (a share) from the game's path length is wrong
    AGREE = 2,          -- whole flights that must agree before a time far over the map's route is used
    RESUME_MAX = 3600,  -- a saved flight older than this is stale (after a /reload)
    RESUME_WAIT = 10,   -- seconds after entering the world to wait for the taxi flag with a saved flight
    SOON = 10,          -- seconds left under which the time turns amber
    LEAVE_INSET = 5,    -- the land-early button's room from the box's top right corner
    GLOW = DUI.MEDIA .. "char-glow.png",
    CIRCLE = DUI.MEDIA .. "shape-circle.png",
    MOVER = "qol.flight",
    WELCOME_MOVER = "qol.welcome",
    FONT = "qol.flight.font",   -- its font's Media slot (flightFont)
    GRADIENT = "TIMER_FLIGHT",
    TEST_PART = "flight",
    -- The test-mode sample.
    SAMPLE = { name = L["Stormwind"], from = L["Ironforge"], total = 102, elapsed = 41, stops = { 0.55 },
               names = { L["Thelsamar"] } },
    -- Flights a flight master starts from his words instead of his map, so the
    -- game never calls TakeTaxiNode: the druids' flights out of Nighthaven.
    -- By the map you leave from, then your faction: the two flight points'
    -- node ids (as in FlightPaths.lua) and their names.
    TALKED = {
        [1450] = {   -- Moonglade
            Horde = { from = 63, to = 22, fromName = L["Nighthaven, Moonglade"], name = L["Thunder Bluff, Mulgore"] },
            Alliance = { from = 62, to = 27, fromName = L["Nighthaven, Moonglade"],
                         name = L["Rut'theran Village, Teldrassil"] },
        },
    },
}
-- Retail numbers its Moonglade map differently.
if DUI.IS_RETAIL then Flight.TALKED = { [80] = Flight.TALKED[1450] } end
ns.Flight = Flight
ns.features[#ns.features + 1] = Flight

-- Its color pair, on General > Gradients with the breath bar's.
if DUI.Gradients then
    DUI.Gradients.Register(Flight.GRADIENT, { group = "timer", label = "Flight",
        lo = { 0.40, 0.30, 0.55 }, hi = { 1.00, 0.78, 0.55 } })
end

DUI.Media.RegisterSlot(Flight.FONT, "QoL", "flightFont", "font")

local mod, wired, holder
local nodes, here = {}, nil   -- the open taxi map's points: slot -> { name, id }; where you are
local pending                  -- { key, back, name, from, guess, sure, stops, at }: picked, not in the air yet
local flight                   -- { key, name, from, start, total?, guess, sure, stops, early? }: in the air
local resume                   -- { by, login }: a saved flight waiting for the taxi flag after entering the world
local seenAt                   -- the last time() written into the saved flight
local vis = 0                  -- 0 hidden .. 1 fully in
local welcome                  -- the landing splash
local welcomeRun = 0           -- each splash's id: a newer one stops the older one's timers
local welcomeSample = false    -- the welcome is up as the unlock / test mode sample

local function db(key) return mod and mod.db and mod.db[key] end
-- A piece's switch: on unless it was turned off.
local function on(key) return db(key) ~= false end
local function width() return tonumber(db("flightWidth")) or Flight.WIDTH end

local function enabled() return mod ~= nil and mod.db ~= nil and mod.db.flightTimer == true end

local function onTaxi()
    return type(UnitOnTaxi) == "function" and UnitOnTaxi("player") == true
end

-- Learned route times (seconds), per account.
function Flight.Routes()
    local root = DUI.DB.Root()
    if type(root.flightTimes) ~= "table" then root.flightTimes = {} end
    return root.flightTimes
end

-- Whole flights that ran far over the map's own route, per account:
-- "<from>><to>" -> { t = seconds of the newest, n = how many in a row agreed }.
-- Kept apart so one odd flight never replaces a good time.
function Flight.Doubts()
    local root = DUI.DB.Root()
    if type(root.flightDoubts) ~= "table" then root.flightDoubts = {} end
    return root.flightDoubts
end

-- The flight in the air, kept per character so a /reload mid-flight resumes it.
local function saved(v)
    local c = DUI.DB.Character()
    if v == nil then return c.flight end
    c.flight = v ~= false and v or nil
end

-- "Stormwind, Elwynn" -> "Stormwind".
function Flight.ShortName(name)
    if type(name) ~= "string" then return "" end
    return (name:match("^([^,]+)") or name)
end

-- A route's key: the two points' ids when the client gives them (the same
-- in every language), else their names.
function Flight.Key(from, to)
    if not (from and to) then return nil end
    local a = from.id or from.name
    local b = to.id or to.name
    if a == nil or b == nil then return nil end
    return tostring(a) .. ">" .. tostring(b)
end

function Flight.FormatTime(s)
    return DUI.FormatClock(math.max(0, math.floor((s or 0) + 0.5)))
end

-- Khaz Algar's flight master achievement (retail) makes its flights 25% faster,
-- and its path times are with it: without it they take this much longer.
local KHAZ_ALGAR_FLIGHTS = 40430
local function pace(from)
    if not (ns.FlightKhazAlgar and ns.FlightKhazAlgar[from]) then return 1 end
    if type(GetAchievementInfo) ~= "function" then return 1 end
    local _, _, _, done = GetAchievementInfo(KHAZ_ALGAR_FLIGHTS)
    return done and 1 or 1.25
end

-- What a flight from this point loses to its slow start and landing (retail).
local function slowStart(from)
    return (ns.FlightTakeOff and ns.FlightTakeOff[from] or 0) * pace(from)
end

-- One leg's time from the game's path table; a leg listed only the other way
-- flies the same line back.
local function leg(a, b)
    local P = ns.FlightPaths
    if not (P and a and b) then return nil end
    local s = P[a .. ">" .. b] or P[b .. ">" .. a]
    return s and s * pace(a)
end

-- The legs the game will fly to a slot, as node ids: the flight master's map
-- gives each hop's two slots. Nil when the map doesn't say.
function Flight.Hops(slot)
    if type(GetNumRoutes) ~= "function" or type(TaxiGetNodeSlot) ~= "function" then return nil end
    local n = GetNumRoutes(slot)
    if type(n) ~= "number" or n < 1 then return nil end
    local hops = {}
    for i = 1, n do
        local a = nodes[TaxiGetNodeSlot(slot, i, true)]
        local b = nodes[TaxiGetNodeSlot(slot, i, false)]
        if not (a and a.id and b and b.id) then return nil end
        hops[i] = { a.id, b.id, b.name }
    end
    return hops
end

-- The time players measured for this whole flight (retail), or nil. The game can
-- fly another way than theirs when you know fewer points, so it has to be close
-- to the path length when there is one.
local function near(a, b) return math.abs(a - b) <= b * Flight.TRUST end
local function measured(from, to, length)
    local row = ns.FlightMeasured and ns.FlightMeasured[from]
    local s = row and row[to]
    if not s then return nil end
    s = s * pace(from)
    if not length or near(s, length) then return s end
end

-- The quickest way from one point to another over the game's paths, in
-- seconds, or nil when no paths join them. The game flies over the points you
-- know, so a real flight can take longer, never much less.
local quickest = {}
local function shortest(a, b)
    local P = ns.FlightPaths
    if not (P and a and b) then return nil end
    if quickest.paths ~= P then quickest = { paths = P } end
    local key = a .. ">" .. b
    if quickest[key] ~= nil then return quickest[key] or nil end
    local near = {}
    for k, s in pairs(P) do
        local x, y = k:match("^(%d+)>(%d+)$")
        x, y = tonumber(x), tonumber(y)
        if x and y then
            near[x] = near[x] or {}
            near[y] = near[y] or {}
            near[x][y] = math.min(near[x][y] or s, s)
            near[y][x] = math.min(near[y][x] or s, s)
        end
    end
    local dist, done = { [a] = 0 }, {}
    while true do
        local u, best
        for n, d in pairs(dist) do
            if not done[n] and (not best or d < best) then u, best = n, d end
        end
        if not u or u == b then break end
        done[u] = true
        for n, s in pairs(near[u] or {}) do
            if not dist[n] or best + s < dist[n] then dist[n] = best + s end
        end
    end
    quickest[key] = dist[b] or false
    return dist[b]
end

-- The guessed time over those legs, where each stop falls along the way
-- (0..1), and whether it's sure. Legs from the map are the very route the
-- game flies, so a whole flight lands close to their time. Without them, the
-- quickest way over the game's paths, with no stops: only a floor, since the
-- game flies over the points you know and can take the long way round.
function Flight.Guess(from, to, hops)
    if not hops then
        if not (from and to and from.id and to.id) then return nil end
        local s = leg(from.id, to.id)
        if not s then
            s = shortest(from.id, to.id)
            s = s and s > 0 and s * pace(from.id) or nil
        end
        s = s and s + slowStart(from.id)
        s = measured(from.id, to.id, s) or s
        if s then return s, {}, false end
        return nil
    end
    local first, last = hops[1] and hops[1][1], hops[#hops] and hops[#hops][2]
    local total, at = hops[1] and slowStart(hops[1][1]) or 0, {}
    for i, h in ipairs(hops) do
        local s = leg(h[1], h[2])
        -- A leg without a length: where the stops fall isn't known either.
        if not s then return measured(first, last), nil, false end
        total = total + s
        if i < #hops then at[i] = total end
    end
    if total <= 0 then return nil end
    for i = 1, #at do at[i] = at[i] / total end
    return measured(first, last, total) or total, at, true
end

-- Each stop's name along the way, in order (the last hop's end is the
-- destination, not a stop).
local function stopNames(hops)
    if not hops then return nil end
    local names = {}
    for i = 1, #hops - 1 do names[i] = hops[i][3] or false end
    return names
end

-- The first stop still ahead at p (0..1): its place and its number, or nil
-- when none is left.
local function nextStop(p, stops)
    if not stops then return nil end
    for i, at in ipairs(stops) do
        if at > p + 0.005 then return at, i end
    end
end

-- ---------------------------------------------------------------------
-- The banner
-- ---------------------------------------------------------------------

local function dot(parent, size)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(Flight.CIRCLE)
    t:SetSize(size, size)
    return t
end

-- A long flight moves the line well under a pixel a frame: snapped to the
-- pixel grid, the fill, its gradient layer, its edge masks and the light
-- would hop a pixel at a time. Done after every paint, which can make new layers.
local function free(t)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    if t.GetNumMaskTextures then
        for i = 1, t:GetNumMaskTextures() do
            local m = t:GetMaskTexture(i)
            if m then free(m) end
        end
    end
end

local function unsnap(f)
    for _, r in ipairs({ f.bar:GetRegions() }) do free(r) end
    free(f.bar:GetStatusBarTexture())
    free(f.spark)
    free(f.head)
end

local function paint()
    if not holder then return end
    local G = DUI.Gradients
    if G then G.Paint(holder.f.bar, G.Has(Flight.GRADIENT) and Flight.GRADIENT or "FALLBACK") end
    local f = holder.f
    unsnap(f)
    f.spark:SetVertexColor(Style.SplashAt(0.85))
    Style.PaintAccent(f.box.topLine, 0.7)
    Style.PaintAccentText(f.label, Style.Upper(L["Flying to"]))
end

-- Where the box's border, shadow and background come from (Style.LookOf).
local LOOK = { "QoL", "flightFrame" }

-- Its border at rest: the shell paints its look's Border color itself.
local function paintBorder(s)
    Style.SetShellColors(s, nil)
end

-- Lays the banner out from its settings: what shows, the sizes, the width,
-- the background and border. Each piece turned off gives its room back.
local function layout()
    if not holder then return end
    local f, w = holder.f, width()
    local nameSize = tonumber(db("flightNameSize")) or Flight.NAME
    local textSize = tonumber(db("flightTextSize")) or Style.SIZE.small
    local timeSize = tonumber(db("flightTimeSize")) or Style.SIZE.head
    Style.SetTextSize(f.label, textSize)
    Style.SetTextSize(f.name, nameSize)
    Style.SetTextSize(f.from, textSize)
    Style.SetTextSize(f.time, timeSize)

    local y = 0
    f.label:ClearAllPoints()
    f.label:SetShown(on("flightLabel"))
    if on("flightLabel") then
        f.label:SetPoint("TOP", f, "TOP", 0, 0)
        y = textSize + 3
    end
    f.name:ClearAllPoints()
    f.name:SetPoint("TOP", f, "TOP", 0, -y)
    f.name:SetWidth(w)
    y = y + nameSize + 8

    local line = on("flightLine")
    holder.lineOn = line
    f.bar:SetShown(line)
    f.start:SetShown(line)
    f.finish:SetShown(line)
    if line then
        y = y + 4
        f.bar:ClearAllPoints()
        f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
        f.bar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -y)
        y = y + Flight.LINE + 7
    end

    local from, time = on("flightFrom"), on("flightTime")
    f.from:SetShown(from)
    f.time:SetShown(time)
    f.from:ClearAllPoints()
    f.from:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(y + 2))
    f.from:SetPoint("RIGHT", f, "CENTER", -8, 0)
    f.time:ClearAllPoints()
    f.time:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -y)
    if from or time then y = y + math.max(from and textSize + 2 or 0, time and timeSize or 0) end

    holder:SetSize(w, y)
    f:SetSize(w, y)
    local back, border = on("flightBack"), Style.LookOf(LOOK).borderAlpha ~= 0
    f.box.shell = Style.Shell(f.box, { look = LOOK, noBackground = not back, noBevel = not back,
        shadowAlpha = (not back and not border) and 0 or nil })
    paintBorder(f.box.shell)
    f.box.topLine:SetShown(on("flightAccentLine"))
end

local function build()
    if holder then return end
    holder = CreateFrame("Frame", "DaylightUIFlightTimer", UIParent)
    holder:SetSize(Flight.WIDTH, Flight.HEIGHT)
    holder:EnableMouse(false)
    holder:Hide()
    local f = CreateFrame("Frame", nil, holder)
    holder.f = f
    f:SetSize(Flight.WIDTH, Flight.HEIGHT)
    f:SetPoint("TOP", holder, "TOP", 0, 0)

    -- The box behind it all, so it reads over bright ground: the window shell
    -- with the windows' accent line along its top.
    f.box = CreateFrame("Frame", nil, f)
    f.box:SetFrameLevel(f:GetFrameLevel())
    f.box:SetPoint("TOPLEFT", f, "TOPLEFT", -Flight.PAD_X, Flight.PAD_Y)
    f.box:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", Flight.PAD_X, -Flight.PAD_Y)
    f.box.shell = Style.Shell(f.box)
    DUI.Win.Lines(f.box)

    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints(f)
    over:SetFrameLevel(f:GetFrameLevel() + 8)
    f.over = over

    f.label = Style.Text(over, Style.SIZE.small, "CENTER", Flight.FONT)
    f.name = Style.Text(over, Flight.NAME, "CENTER", Flight.FONT)
    f.name:SetWordWrap(false)
    Style.InkText(f.name, "TITLE")

    f.bar = Style.Bar(f)
    f.bar:SetFrameLevel(f:GetFrameLevel() + 4)
    f.bar:SetHeight(Flight.LINE)

    f.start = dot(over, Flight.DOT)
    f.start:SetPoint("CENTER", f.bar, "LEFT", 0, 0)
    f.finish = dot(over, Flight.DOT + 3)
    f.finish:SetPoint("CENTER", f.bar, "RIGHT", 0, 0)
    f.stops = {}
    f.spark = over:CreateTexture(nil, "ARTWORK")
    f.spark:SetTexture(Flight.GLOW)
    f.spark:SetBlendMode("ADD")
    f.spark:SetSize(Flight.SPARK, Flight.SPARK)
    f.spark:SetPoint("CENTER", f.bar, "LEFT", 0, 0)
    f.head = dot(over, Flight.DOT)
    f.head:SetPoint("CENTER", f.bar, "LEFT", 0, 0)
    f.head:SetVertexColor(1, 1, 1, 1)

    f.from = Style.Text(over, Style.SIZE.small, "LEFT", Flight.FONT)
    f.from:SetWordWrap(false)
    Style.InkText(f.from, "LABEL")
    f.time = Style.Text(over, Style.SIZE.head, "RIGHT", Flight.FONT)
    f.time.tone = nil

    -- Land at the next stop: the game's own early landing, the one its
    -- leave-vehicle button asks for in flight, with the game's own words.
    f.leave = DUI.Widgets.IconButton(f.box, "ui-leave.png", Flight.LeaveTip,
        function() Flight.LandEarly() end)
    f.leave:SetFrameLevel(f:GetFrameLevel() + 10)
    f.leave:SetPoint("TOPRIGHT", f.box, "TOPRIGHT", -Flight.LEAVE_INSET, -Flight.LEAVE_INSET)
    f.leave.vis = 0
    f.leave:SetAlpha(0)
    f.leave:Hide()
    layout()
    paint()
    DUI.Movers.Register(holder, Flight.MOVER, "Flight timer", { "TOP", nil, "TOP", 0, -88 },
        { active = enabled })
end

-- Text only on a change: this runs ten times a second in flight.
local function setText(fs, text)
    if fs.flightText == text then return end
    fs.flightText = text
    fs:SetText(text)
end

local function tone(fs, role)
    if fs.tone == role then return end
    fs.tone = role
    Style.InkText(fs, role)
end

-- Pointing at a stop's dot names it above the dot, and the dot swells a little.
-- The hover area is a bit bigger than the dot, which is only a few pixels.
local function stopHover(d)
    local hit = CreateFrame("Frame", nil, holder.f.over)
    hit:SetSize(Flight.STOP_HIT, Flight.STOP_HIT)
    hit:SetPoint("CENTER", d, "CENTER", 0, 0)
    hit:EnableMouse(true)
    d.size = Flight.DOT - 1
    local function grow(big)
        Motion.Tween(d, d.size, big and Flight.DOT + 2 or Flight.DOT - 1, Motion.FAST, function(v)
            d.size = v
            d:SetSize(v, v)
        end)
    end
    hit:SetScript("OnEnter", function(self)
        if type(d.stopName) ~= "string" or d.stopName == "" then return end
        grow(true)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        DUI.Tips.Clear()
        DUI.Tips.Title(d.stopName)
        DUI.Tips.Flush()
        GameTooltip:Show()
    end)
    hit:SetScript("OnLeave", function(self)
        grow(false)
        if GameTooltip and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    -- Only the hover: a click still reaches the world, to turn the camera. After
    -- the scripts: setting them turns clicks back on.
    if hit.SetMouseClickEnabled then hit:SetMouseClickEnabled(false) end
    d.hit = hit
end

-- A dot for each stop between, lit once you're past it, named on hover.
local function placeStops(stops, p, names)
    local f = holder.f
    stops = stops or {}
    for i = 1, math.max(#stops, #f.stops) do
        local at = stops[i]
        local d = f.stops[i]
        if at then
            if not d then
                d = dot(f.over, Flight.DOT - 1)
                f.stops[i] = d
                stopHover(d)
            end
            d:ClearAllPoints()
            -- The fixed width, not GetWidth: the line may not be laid out yet on its first show.
            d:SetPoint("CENTER", f.bar, "LEFT", at * width(), 0)
            d:Show()
            local name = names and names[i]
            d.stopName = type(name) == "string" and Flight.ShortName(name) or nil
            d.hit:SetShown(d.stopName ~= nil)
        elseif d then
            d:Hide()
            d.hit:Hide()
        end
    end
    local lr, lg, lb = Style.SplashAt(0.85)
    local dim = Style.INK.LABEL
    local function light(t, passed)
        if passed then t:SetVertexColor(lr, lg, lb, 1) else DUI.Palette.Paint(t, "SetVertexColor", dim, 0.9) end
    end
    light(f.start, true)
    for i, at in ipairs(stops) do light(f.stops[i], p >= at) end
    light(f.finish, p >= 1)
end

-- The front of the line at p (0..1). The fill's own edge is hard, so on screen
-- it can only step a whole pixel at a time; the soft light and dot over it are
-- placed at the exact spot every frame and glide between pixels.
local function setFront(p)
    local f = holder.f
    f.bar:SetValue(p)
    local x = p * width()
    f.spark:SetPoint("CENTER", f.bar, "LEFT", x, 0)
    f.head:SetPoint("CENTER", f.bar, "LEFT", x, 0)
end

-- The land-early button eases in while there's a stop ahead to land at, and
-- out once asked (or past the last stop).
local function showLeave(want)
    local b = holder.f.leave
    if b.want == want then return end
    b.want = want
    if want then b:Show() end
    Motion.Tween("qol:flightLeave", b.vis, want and 1 or 0, Motion.FAST, function(v)
        b.vis = v
        b:SetAlpha(v)
    end, function() if not want then b:Hide() end end)
end

-- What the banner shows: where to, from where, how far along, the time.
-- landAt: asked to land early, at that stop's place along the line.
local function show(name, from, elapsed, total, stops, landAt, canLeave, names)
    local f = holder.f
    setText(f.name, Flight.ShortName(name))
    setText(f.from, Flight.ShortName(from))
    local p
    if total and total > 0 then
        p = math.min(1, elapsed / total)
        local left = (landAt or 1) * total - elapsed
        setText(f.time, left > 0 and Flight.FormatTime(left) or L["Almost there@@landing"])
        tone(f.time, (left > 0 and left < Flight.SOON) and "WARN" or "pop")
        f.spark:SetShown(holder.lineOn == true)
        f.head:SetShown(holder.lineOn == true)
    else
        -- No time to count down from: the clock counts up, the line waits empty.
        p = 0
        setText(f.time, Flight.FormatTime(elapsed))
        tone(f.time, "VALUE")
        f.spark:Hide()
        f.head:Hide()
    end
    f.bar:SetMinMaxValues(0, 1)
    setFront(p)
    placeStops((holder.lineOn and on("flightStops")) and stops or nil, p, names)
    -- A direct flight has no stop to land at; without the map's stops it may.
    showLeave(canLeave == true and (stops == nil or nextStop(p, stops) ~= nil))
end

-- The glide: alpha and a short drop from above, from wherever it is.
local function place(p)
    vis = p
    holder.f:SetAlpha(p)
    holder.f:ClearAllPoints()
    holder.f:SetPoint("TOP", holder, "TOP", 0, Flight.RISE * (1 - p))
end

local function glide(on)
    local goal = on and 1 or 0
    if on and not holder:IsShown() then
        holder:Show()
        place(0)
    end
    if not holder:IsShown() then return end
    Motion.Tween("qol:flight", vis, goal, on and Motion.SLOW or Motion.CLOSE, place, function()
        if not on then holder:Hide() end
    end)
end

local function sampleWanted()
    if DUI.testMode and DUI.TestPartShown(Flight.TEST_PART) then return true end
    return DUI.Movers and DUI.Movers.unlocked == true
end

-- Shows or hides the banner for what's going on now, and fills it in.
function Flight.Update()
    if not enabled() then
        if holder and holder:IsShown() then glide(false) end
        return
    end
    build()
    if flight then
        show(flight.name, flight.from, GetTime() - flight.start, flight.total, flight.stops,
            flight.landAt, not flight.early, flight.names)
    elseif sampleWanted() then
        local s = Flight.SAMPLE
        show(s.name, s.from, s.elapsed, s.total, s.stops, nil, true, s.names)
    else
        glide(false)
        Flight.WelcomeSample(false)
        return
    end
    glide(true)
    Flight.WelcomeSample(sampleWanted() and on("flightWelcome"))
end

-- ---------------------------------------------------------------------
-- The welcome on landing
-- ---------------------------------------------------------------------

local function buildWelcome()
    if welcome then return welcome end
    -- The holder stays put for the unlock handle; the splash drifts inside it.
    local wh = CreateFrame("Frame", "DaylightUIFlightWelcomeHolder", UIParent)
    wh:SetSize(Flight.WELCOME_W, 80)
    wh:EnableMouse(false)
    local w = CreateFrame("Frame", "DaylightUIFlightWelcome", wh)
    w.holder = wh
    w:SetSize(Flight.WELCOME_W, 1)
    w:SetFrameStrata("HIGH")
    w:EnableMouse(false)
    w:Hide()
    -- The top is free again: a zone or reputation change that waited plays now.
    w:SetScript("OnHide", function()
        if ns.ZoneTitle then ns.ZoneTitle.Resume() end
        if ns.RepBanner then ns.RepBanner.Resume() end
    end)
    w.haze = w:CreateTexture(nil, "BACKGROUND")
    w.haze:SetTexture(Flight.GLOW)
    w.haze:SetBlendMode("ADD")
    w.haze:SetPoint("CENTER", w, "CENTER", 0, 10)
    w.haze:SetSize(Flight.WELCOME_W * 1.1, 90)
    -- The line: two halves from the middle out, gone at the ends.
    w.left = w:CreateTexture(nil, "ARTWORK")
    w.left:SetColorTexture(1, 1, 1, 1)
    w.left:SetPoint("RIGHT", w, "CENTER", 0, 0)
    w.left:SetHeight(1)
    w.right = w:CreateTexture(nil, "ARTWORK")
    w.right:SetColorTexture(1, 1, 1, 1)
    w.right:SetPoint("LEFT", w, "CENTER", 0, 0)
    w.right:SetHeight(1)
    w.body = CreateFrame("Frame", nil, w)
    w.body:SetSize(Flight.WELCOME_W, 80)
    w.label = Style.Text(w.body, Style.SIZE.body, "CENTER", Flight.FONT)
    w.name = Style.Text(w.body, Flight.WELCOME_NAME, "CENTER", Flight.FONT)
    w.name:SetPoint("BOTTOM", w.body, "BOTTOM", 0, 6)
    w.name:SetWidth(Flight.WELCOME_W)
    w.name:SetWordWrap(false)
    Style.InkText(w.name, "TITLE")
    welcome = w
    DUI.Movers.Register(wh, Flight.WELCOME_MOVER, "Flight welcome", { "TOP", nil, "TOP", 0, Flight.WELCOME_Y + 40 },
        { active = function() return enabled() and on("flightWelcome") end })
    return w
end

-- Its text size from the setting; the label sits just above the name.
local function sizeWelcome(w)
    local size = tonumber(db("flightWelcomeSize")) or Flight.WELCOME_NAME
    Style.SetTextSize(w.name, size)
    w.label:ClearAllPoints()
    w.label:SetPoint("BOTTOM", w.body, "BOTTOM", 0, size + 10)
end

local function paintWelcome(w)
    local r1, g1, b1 = Style.SplashAt(0)
    local rm, gm, bm = Style.SplashAt(0.5)
    local r2, g2, b2 = Style.SplashAt(1)
    w.left:SetGradient("HORIZONTAL", CreateColor(r1, g1, b1, 0), CreateColor(rm, gm, bm, 1))
    w.right:SetGradient("HORIZONTAL", CreateColor(rm, gm, bm, 1), CreateColor(r2, g2, b2, 0))
    w.haze:SetVertexColor(Style.SplashAt(0.85))
    Style.PaintAccentText(w.label, Style.Upper(L["Welcome to"]))
end

-- p 0..1: in from below, the line drawing out from the middle.
local function welcomeIn(w, p)
    w.body:ClearAllPoints()
    w.body:SetPoint("BOTTOM", w, "CENTER", 0, -Flight.WELCOME_RISE * (1 - p))
    w.body:SetAlpha(p)
    local half = math.max(0.5, Flight.WELCOME_W * p / 2)
    w.left:SetWidth(half)
    w.right:SetWidth(half)
    w.haze:SetAlpha(0.35 * p)
end

local function welcomePlace(w, drift)
    w:ClearAllPoints()
    w:SetPoint("CENTER", w.holder, "CENTER", 0, drift)
end

-- "Welcome to Stormwind": slides gently up into place, holds, and fades away
-- rising. It takes no clicks and steps aside for a level-up.
function Flight.Welcome(name)
    name = Flight.ShortName(name)
    if not on("flightWelcome") then return end
    if name == "" or (ns.LevelUp and ns.LevelUp.Showing()) then return end
    if ns.ZoneTitle then ns.ZoneTitle.Stop() end
    if ns.RepBanner then ns.RepBanner.Stop() end
    local w = buildWelcome()
    paintWelcome(w)
    sizeWelcome(w)
    welcomeSample = false
    welcomeRun = welcomeRun + 1
    local id = welcomeRun
    w.name:SetText(name)
    welcomePlace(w, 0)
    welcomeIn(w, 0)
    w:SetAlpha(1)
    w:Show()
    Motion.Tween("qol:welcome", 0, 1, Motion.SLOW, function(p)
        if id == welcomeRun then welcomeIn(w, p) end
    end)
    C_Timer.After(Motion.SLOW + Flight.WELCOME_HOLD, function()
        if id ~= welcomeRun then return end
        Motion.Tween("qol:welcome", 0, 1, Motion.SLOW, function(p)
            if id ~= welcomeRun then return end
            welcomePlace(w, Flight.WELCOME_DRIFT * p)
            w:SetAlpha(1 - p)
        end, function() if id == welcomeRun then w:Hide() end end)
    end)
end

-- Up on screen (the zone title and reputation banner wait for it). The
-- sample in unlock or test mode doesn't hold them up.
function Flight.Welcoming() return welcome ~= nil and welcome:IsShown() and not welcomeSample end

-- The welcome standing still as a sample while unlock or test mode wants it.
function Flight.WelcomeSample(want)
    want = want == true and enabled()
    if want then
        if Flight.Welcoming() then return end
        local w = buildWelcome()
        paintWelcome(w)
        sizeWelcome(w)
        welcomeSample = true
        welcomeRun = welcomeRun + 1
        w.name:SetText(Flight.ShortName(Flight.SAMPLE.name))
        welcomePlace(w, 0)
        welcomeIn(w, 1)
        w:SetAlpha(1)
        w:Show()
    elseif welcomeSample and welcome then
        welcomeSample = false
        welcomeRun = welcomeRun + 1
        welcome:Hide()
    end
end

-- Steps aside at once (a level-up takes the spot, or it was switched off).
function Flight.StopWelcome()
    if not Flight.Welcoming() then return end
    welcomeRun = welcomeRun + 1
    local id, w = welcomeRun, welcome
    Motion.Tween("qol:welcome", 0, 1, Motion.FAST, function(p)
        if id == welcomeRun then w:SetAlpha(1 - p) end
    end, function() if id == welcomeRun then w:Hide() end end)
end

function Flight.PreviewWelcome() Flight.Welcome(L["Stormwind"]) end

-- ---------------------------------------------------------------------
-- Following a flight
-- ---------------------------------------------------------------------

local driver, acc = nil, 0

-- Every frame in the air, the line alone moves on; the text waits for the tick.
local function moveLine()
    if not (flight and flight.total and flight.total > 0 and holder and holder:IsShown()) then return end
    setFront(math.min(1, (GetTime() - flight.start) / flight.total))
end

local function stopDriver() if driver then driver:Hide() end end

-- Whether a flown time fits the game's own path length for the route. A
-- flight far shorter was cut short some way the timer didn't see. Against
-- the map's own legs (sure), a far longer one doesn't fit either: the time
-- was learned when the game flew another way, before a new point gave it a
-- shorter one. Without the legs the guess is only a floor.
local function fits(t, guess, sure)
    if not guess then return true end
    if sure then return near(t, guess) end
    return t >= guess * (1 - Flight.TRUST)
end

-- A doubt measured over the same route as now (the same guess), or nil: a
-- new point that changes the route makes it worthless.
local function doubtFor(key, guess)
    local d = key and Flight.Doubts()[key]
    if type(d) == "table" and type(d.t) == "number" and type(d.n) == "number"
        and type(guess) == "number" and d.g == math.floor(guess + 0.5) then
        return d
    end
end

-- A whole flight's time: kept when it fits the path. One far over the map's
-- route waits in the doubts until AGREE flights in a row over that route say
-- the same (the path table is off for it); a far shorter one never counts.
local function learn(f, took)
    local key, doubts = f.key, Flight.Doubts()
    took = math.floor(took + 0.5)
    if fits(took, f.guess, f.sure) then
        Flight.Routes()[key] = took
        doubts[key] = nil
    elseif f.sure and took > f.guess then
        local d = doubtFor(key, f.guess)
        local n = (d and near(took, d.t)) and d.n + 1 or 1
        doubts[key] = { t = took, n = n, g = math.floor(f.guess + 0.5) }
    end
end

local function land()
    local f = flight
    flight = nil
    saved(false)
    stopDriver()
    local took = GetTime() - f.start
    if f.key and not f.early and took >= Flight.MIN_LEARN then learn(f, took) end
    Flight.Update()
    if not f.early then Flight.Welcome(f.name) end
end

-- Flights over this same route that agreed against the path table first
-- (always newer than the route's kept time: a fitting flight clears them);
-- then your own last flight of the route; then the game's paths; then the
-- way back's flight, close enough to count down from. A learned time far
-- from the path length (saved before it was checked, or over a way the game
-- no longer flies) gives way to the path length.
local function knownTime(key, back, guess, sure)
    local routes = Flight.Routes()
    local d = sure and doubtFor(key, guess)
    if d and d.n >= Flight.AGREE then return d.t end
    local own = key and routes[key]
    if type(own) == "number" and fits(own, guess, sure) then return own end
    return guess or (back and routes[back]) or nil
end

local function remember()
    saved({ key = flight.key, back = flight.back, name = flight.name, from = flight.from,
            guess = flight.guess, sure = flight.sure or nil, stops = flight.stops, early = flight.early or nil,
            names = flight.names, landAt = flight.landAt, wall = time() - (GetTime() - flight.start),
            seen = time() })
    seenAt = time()
end

-- The last moment the flight was seen in the air, kept once a second: after a
-- logout the flight carries on from there.
local function markSeen()
    local now = time()
    if now == seenAt then return end
    seenAt = now
    local s = saved()
    if type(s) == "table" then s.seen = now end
end

local function takeOff(p, start)
    local sure = p.sure == true and type(p.guess) == "number" or nil
    flight = { key = p.key, back = p.back, name = p.name, from = p.from, guess = p.guess, sure = sure,
               stops = p.stops, names = p.names, landAt = p.landAt,
               start = start or GetTime(), early = p.early }
    flight.total = knownTime(p.key, p.back, p.guess, sure)
    pending = nil
    remember()
    Flight.Update()
end

function Flight.Tick()
    if flight then
        if not onTaxi() then
            -- After a loading screen on the way the taxi flag can come a moment
            -- late. If it never does, the flight ended somewhere else.
            if flight.loadedBy then
                if GetTime() < flight.loadedBy then return end
                flight.early = true
            end
            land()
            return
        end
        flight.loadedBy = nil
        markSeen()
        -- Still in the air past the time counted down from: the game's path
        -- length takes over while it's longer, rather than "Almost there".
        local took = GetTime() - flight.start
        if not flight.early and flight.total and flight.guess and took > flight.total
            and flight.guess > took then
            flight.total = flight.guess
        end
        if holder and holder:IsShown() then
            show(flight.name, flight.from, GetTime() - flight.start, flight.total, flight.stops,
                flight.landAt, not flight.early, flight.names)
        end
    elseif pending then
        if onTaxi() then takeOff(pending)
        elseif GetTime() - pending.at > Flight.START_WAIT then pending = nil stopDriver() end
    elseif resume then
        if onTaxi() then Flight.Resume(resume.login)
        elseif GetTime() > resume.by then
            resume = nil
            saved(false)
            stopDriver()
        end
    else
        stopDriver()
    end
end

-- One frame in the air: the line every frame, the rest on the tick.
function Flight.Step(dt)
    moveLine()
    acc = acc + (dt or 0)
    if acc < Flight.TICK then return end
    acc = 0
    Flight.Tick()
end

-- A parentless frame, so it keeps watching with the interface hidden (Alt-Z):
-- the landing must be seen on time or the learned time would be too long.
local function startDriver()
    if not driver then
        driver = CreateFrame("Frame")
        driver:Hide()
        driver:SetScript("OnUpdate", function(_, dt) Flight.Step(dt) end)
    end
    acc = 0
    driver:Show()
end

-- One map's points from the client's flight point list, with their ids.
local function readPoints(mapID)
    local C = C_TaxiMap
    if C and type(C.GetAllTaxiNodes) == "function" and type(mapID) == "number" then
        local ok, list = pcall(C.GetAllTaxiNodes, mapID)
        if ok and type(list) == "table" then
            local current = Enum and Enum.FlightPathState and Enum.FlightPathState.Current or 0
            for _, info in ipairs(list) do
                if type(info) == "table" and type(info.slotIndex) == "number" then
                    local n = nodes[info.slotIndex]
                    if not n then
                        n = { name = info.name, id = info.nodeID }
                        nodes[info.slotIndex] = n
                    end
                    if info.state == current then here = n end
                end
            end
        end
    end
end

-- The open taxi map's points. The client's flight point list first (ids),
-- then the plain functions for anything it didn't give.
function Flight.ReadMap()
    nodes, here = {}, nil
    local mapID = type(GetTaxiMapID) == "function" and GetTaxiMapID() or nil
    readPoints(mapID)
    -- Retail's flight map can be switched to a second map, like Zaralek Cavern
    -- from the Dragon Isles. The client still answers with the first one's id.
    local map = DUI.IS_RETAIL and FlightMapFrame
    if map and map:IsShown() and map:GetMapID() ~= mapID then readPoints(map:GetMapID()) end
    if type(NumTaxiNodes) == "function" and type(TaxiNodeName) == "function" then
        for i = 1, NumTaxiNodes() or 0 do
            local n = nodes[i] or {}
            nodes[i] = n
            n.name = n.name or TaxiNodeName(i)
            if not here and type(TaxiNodeGetType) == "function" and TaxiNodeGetType(i) == "CURRENT" then here = n end
        end
    end
end

-- The player picked a flight point (after the game took it).
function Flight.OnTake(slot)
    if not enabled() or type(slot) ~= "number" then return end
    -- The map can open before the client has its points: read it again now,
    -- while it's still open, or the route would have no start and never be learned.
    if not (here and nodes[slot]) then Flight.ReadMap() end
    local to = nodes[slot]
    if not (to and to.name) and type(TaxiNodeName) == "function" then
        to = { name = TaxiNodeName(slot) }
    end
    if not (to and type(to.name) == "string" and to.name ~= "") then return end
    -- A new pick wins over a saved flight still waiting to be resumed.
    resume = nil
    local hops = Flight.Hops(slot)
    local guess, stops, sure = Flight.Guess(here, to, hops)
    pending = { key = Flight.Key(here, to), back = Flight.Key(to, here), name = to.name,
                from = here and here.name or nil, guess = guess, sure = sure, stops = stops,
                names = stopNames(hops), at = GetTime() }
    startDriver()
end

-- How long a flight to a slot on the open map would take, in seconds, or nil:
-- the same time the flight timer would count down from.
function Flight.TimeTo(slot)
    if type(slot) ~= "number" then return nil end
    if not (here and nodes[slot]) then Flight.ReadMap() end
    local to = nodes[slot]
    if not (here and to) or to == here then return nil end
    local guess, _, sure = Flight.Guess(here, to, Flight.Hops(slot))
    sure = sure == true and type(guess) == "number" or nil
    local t = knownTime(Flight.Key(here, to), Flight.Key(to, here), guess, sure)
    if type(t) == "number" and t > 0 then return t end
end

-- The flight map's tooltip over a point you can fly to: its flight time
-- under the game's own lines (the name and the price), in Daylight UI's
-- label ink with the time itself in the accent.
local function addTime(slot)
    if not (mod and mod.db and mod.db.flightMapTime ~= false) then return end
    if not (GameTooltip and GameTooltip.AddLine) then return end
    local t = Flight.TimeTo(slot)
    if not t then return end
    local took = DUI.Win.Parts.Hex({ Style.Pop() }) .. Flight.FormatTime(t) .. "|r"
    local ink = Style.INK.LABEL
    GameTooltip:AddLine(L["Flight time: %s"]:format(took), ink[1], ink[2], ink[3])
    GameTooltip:Show()
end

function Flight.OnNodeEnter(button)
    if not (button and button.GetID) then return end
    local slot = button:GetID()
    if type(TaxiNodeGetType) == "function" and TaxiNodeGetType(slot) ~= "REACHABLE" then return end
    addTime(slot)
end

-- A pin on retail's flight map.
function Flight.OnPinEnter(pin)
    local info = pin.taxiNodeData
    local reachable = Enum and Enum.FlightPathState and Enum.FlightPathState.Reachable or 1
    if type(info) == "table" and info.state == reachable and not info.isMapLayerTransition then
        addTime(info.slotIndex)
    end
end

-- Retail has no shared handler for pointing at a flight point: each pin or
-- button is hooked once, and the game keeps reusing them.
local hooked, readFor = {}, nil
local function hookOnce(f, fn)
    if not f or hooked[f] then return end
    hooked[f] = true
    f:HookScript("OnEnter", fn)
end

-- Runs only while the flight map is up. Opening it or switching its map makes
-- new pins and lists other points.
local function watchPins(map)
    local id = map:GetMapID()
    if id == readFor then return end
    readFor = id
    for pin in map:EnumeratePinsByTemplate("FlightMap_FlightPointPinTemplate") do
        hookOnce(pin, Flight.OnPinEnter)
    end
    if enabled() or (mod and mod.db and mod.db.flightMapTime ~= false) then Flight.ReadMap() end
end

-- The game builds its flight map in the same event this answers, so a moment later.
local function hookRetailMaps()
    readFor = nil
    C_Timer.After(0, function()
        local map = FlightMapFrame
        if map and not hooked[map] then
            hooked[map] = true
            map:HookScript("OnUpdate", watchPins)
        end
        for i = 1, tonumber(NUM_TAXI_BUTTONS) or 0 do
            hookOnce(_G["TaxiButton" .. i], Flight.OnNodeEnter)
        end
    end)
end

-- The game's handler for pointing at a flight map point, once it exists.
local mapHooked
local function hookMap()
    if mapHooked or type(TaxiNodeOnButtonEnter) ~= "function" then return end
    mapHooked = true
    hooksecurefunc("TaxiNodeOnButtonEnter", function(button) Flight.OnNodeEnter(button) end)
end

-- The flight a flight master's words would start where you stand, or nil.
function Flight.TalkedRoute()
    local maps = C_Map
    if type(maps) ~= "table" or type(maps.GetBestMapForUnit) ~= "function" then return nil end
    local byFaction = Flight.TALKED[maps.GetBestMapForUnit("player")]
    if not byFaction or type(UnitFactionGroup) ~= "function" then return nil end
    return byFaction[UnitFactionGroup("player")]
end

-- The talk closing or control going away where a talked flight starts: watch
-- for the taxi as after a pick on the map. The taxi flag can come a moment
-- after either, and a stun or a closed talk with no flight is dropped after
-- START_WAIT like an unused pick. A pick on the map is never overwritten.
function Flight.OnTalked()
    if not enabled() or flight or pending or resume then return end
    local r = Flight.TalkedRoute()
    if not r then return end
    local from, to = { id = r.from, name = r.fromName }, { id = r.to, name = r.name }
    pending = { key = Flight.Key(from, to), back = Flight.Key(to, from), name = to.name,
                from = from.name, guess = Flight.Guess(from, to), at = GetTime() }
    startDriver()
    -- Already in the air when the event came: take off now, not a tick later.
    if onTaxi() then takeOff(pending) end
end

-- After a /reload or a login mid-flight: carry on from the saved take-off.
-- A /reload counts from the take-off by the clock. After a login the flight
-- carries on from where it was last seen, so the time logged out doesn't
-- count, and that flight isn't learned. The taxi flag can come a moment after
-- entering the world, so the saved flight waits RESUME_WAIT for it before
-- it's dropped.
function Flight.Resume(login)
    if flight or not enabled() then return end
    login = login or (resume and resume.login) or nil
    local s = saved()
    if type(s) ~= "table" then resume = nil return end
    local wall, now = s.wall, time()
    local seen = type(s.seen) == "number" and s.seen or nil
    local ago
    if type(wall) == "number" then
        -- A flight saved by an older release has no `seen`: counted by the clock.
        if login and seen and seen >= wall and seen <= now then ago = seen - wall
        else ago = now - wall end
    end
    -- Long unseen is stale, unless a login can count from where it was seen.
    local stale = ago and now - (seen or wall) > Flight.RESUME_MAX and not (login and seen)
    if not ago or ago < 0 or stale then
        resume = nil
        saved(false)
        return
    end
    if not onTaxi() then
        if not resume then resume = { by = GetTime() + Flight.RESUME_WAIT } end
        resume.login = login
        startDriver()
        return
    end
    resume = nil
    -- A flight saved by an older release has no `sure`: its guess counts as a floor.
    takeOff({ key = s.key, back = s.back, name = s.name, from = s.from,
              guess = type(s.guess) == "number" and s.guess or nil, sure = s.sure == true,
              stops = type(s.stops) == "table" and s.stops or nil,
              names = type(s.names) == "table" and s.names or nil,
              landAt = type(s.landAt) == "number" and s.landAt or nil,
              early = s.early or login or nil },
            GetTime() - ago)
    startDriver()
end

-- Asked to land early (the banner's button or the game's own): that flight's
-- time isn't the route's. The banner now heads for the next stop when the
-- map said where it is: its name and the time left to it.
function Flight.OnEarly()
    if not flight or flight.early then return end
    flight.early = true
    if flight.total and flight.total > 0 then
        local at, i = nextStop((GetTime() - flight.start) / flight.total, flight.stops)
        if at then
            flight.landAt = at
            local name = flight.names and flight.names[i]
            if type(name) == "string" and name ~= "" then flight.name = name end
        end
    end
    remember()
    Flight.Update()
end

-- The name of the stop an early landing would set you down at, or nil when
-- the map didn't say (no stops known, no time to place them, none left).
function Flight.NextStopName()
    if not (flight and flight.total and flight.total > 0) then return nil end
    local _, i = nextStop((GetTime() - flight.start) / flight.total, flight.stops)
    local name = i and flight.names and flight.names[i]
    if type(name) == "string" and name ~= "" then return Flight.ShortName(name) end
end

-- The land-early button's tooltip: where you'd get off, when that's known.
function Flight.LeaveTip()
    local name = Flight.NextStopName()
    if name then return L["Get off at %s"]:format(name), false end
    return TAXI_CANCEL or L["Exit flight"], TAXI_CANCEL_DESCRIPTION or L["You will land at the next flight point."]
end

-- The banner's button.
function Flight.LandEarly()
    if not (flight and onTaxi()) or flight.early then return end
    if type(TaxiRequestEarlyLanding) == "function" then TaxiRequestEarlyLanding() end
end

-- ---------------------------------------------------------------------
-- Feature hooks
-- ---------------------------------------------------------------------

function Flight.Enable(m)
    mod = m
    if not wired then
        wired = true
        if type(TakeTaxiNode) == "function" then
            hooksecurefunc("TakeTaxiNode", function(slot) Flight.OnTake(slot) end)
        end
        -- Asking to land early: that flight's time isn't the route's.
        if type(TaxiRequestEarlyLanding) == "function" then
            hooksecurefunc("TaxiRequestEarlyLanding", function() Flight.OnEarly() end)
        end
        hookMap()
        -- (Read for the map's flight times too, so they never come from another flight master.)
        DUI.RegisterEvent("TAXIMAP_OPENED", function()
            hookMap()
            if DUI.IS_RETAIL then hookRetailMaps() end
            if enabled() or (mod and mod.db and mod.db.flightMapTime ~= false) then Flight.ReadMap() end
        end)
        DUI.RegisterEvent("GOSSIP_CLOSED", Flight.OnTalked)
        DUI.RegisterEvent("PLAYER_CONTROL_LOST", Flight.OnTalked)
        -- Entering the world says whether it's a login: a flight already
        -- resumed (switched on just before) is read back again as one.
        DUI.RegisterEvent("PLAYER_ENTERING_WORLD", function(_, isLogin)
            if isLogin == true and flight then
                flight = nil
                stopDriver()
            end
            if flight and DUI.IS_RETAIL then flight.loadedBy = GetTime() + Flight.RESUME_WAIT end
            Flight.Resume(isLogin == true)
        end)
        DUI.RegisterTestPart(Flight.TEST_PART, "Flight timer", 95, enabled)
        DUI.RegisterCommand("landing", Flight.PreviewWelcome, L["/dui landing - preview the welcome on landing"])
        DUI.On("TestModeChanged", Flight.Update)
        DUI.On("TestPartChanged", function(key) if key == Flight.TEST_PART then Flight.Update() end end)
        DUI.On("UnlockChanged", Flight.Update)
        local function restyle() layout() paint() end
        DUI.On("StyleChanged", restyle)
        DUI.On("SettingChanged", function(scope) if scope == "general" then restyle() end end)
    end
    if enabled() then build() end
    -- No resume here: PLAYER_ENTERING_WORLD comes next and says whether
    -- this is a login or a /reload.
end

function Flight.Refresh(m)
    mod = m
    if not enabled() then
        pending, resume = nil, nil
        if flight then flight = nil stopDriver() end
        Flight.StopWelcome()
    else
        Flight.Resume()
    end
    if not on("flightWelcome") then Flight.StopWelcome() Flight.WelcomeSample(false) end
    layout()
    paint()
    Flight.Update()
end
